package et.netale.litloop.components

import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.util.Base64
import android.util.Log
import androidx.core.content.FileProvider
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import org.json.JSONObject
import java.io.File
import java.util.UUID

// Native share sheet (bridge--share):
//   "link"   opens the Android Sharesheet for a web URL ({ url, title?, text? })
//   "image"  opens the Android Sharesheet for a PNG image ({ image, filename?, title?, text? })
class ShareComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    override fun onReceive(message: Message) {
        when (message.event) {
            "link" -> runCatching { JSONObject(message.jsonData) }.getOrNull()?.let { shareLink(it) }
            // The image payload is a multi-megabyte base64 PNG, so it is parsed off the main thread.
            "image" -> shareImage(message)
        }
    }

    private fun shareLink(data: JSONObject) {
        val activity = bridgeDelegate.destination.fragment.activity ?: return
        val url = data.optNonBlankString("url")?.takeIf { isShareableHttpUrl(it) } ?: return
        val title = data.optNonBlankString("title")
        val text = data.optNonBlankString("text")

        val shareBody = buildShareBody(url, text)
        val sendIntent = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, shareBody)
            if (title != null) {
                putExtra(Intent.EXTRA_TITLE, title)
                putExtra(Intent.EXTRA_SUBJECT, title)
            }
        }

        val chooser = Intent.createChooser(sendIntent, title)
        runCatching { activity.startActivity(chooser) }
            .onFailure { Log.e(TAG, "Failed to share link", it) }
    }

    private fun shareImage(message: Message) {
        val activity = bridgeDelegate.destination.fragment.activity ?: run {
            replyStatus(message, STATUS_FAILED)
            return
        }
        val appContext = activity.applicationContext

        Thread {
            val prepared = prepareSharedImage(appContext, message.jsonData)
            activity.runOnUiThread {
                if (prepared == null || activity.isFinishing || activity.isDestroyed) {
                    replyStatus(message, STATUS_FAILED)
                    return@runOnUiThread
                }

                val sendIntent = Intent(Intent.ACTION_SEND).apply {
                    type = "image/png"
                    putExtra(Intent.EXTRA_STREAM, prepared.uri)
                    if (prepared.title != null) {
                        putExtra(Intent.EXTRA_TITLE, prepared.title)
                        putExtra(Intent.EXTRA_SUBJECT, prepared.title)
                    }
                    if (prepared.text != null) {
                        putExtra(Intent.EXTRA_TEXT, prepared.text)
                    }
                    clipData = ClipData.newRawUri(prepared.title ?: prepared.filename, prepared.uri)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }

                val chooser = Intent.createChooser(sendIntent, prepared.title).apply {
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                val started = runCatching { activity.startActivity(chooser) }
                    .onFailure { Log.e(TAG, "Failed to share image", it) }
                    .isSuccess
                replyStatus(message, if (started) STATUS_SHARED else STATUS_FAILED)
            }
        }.start()
    }

    // Tells the web side whether the share sheet opened, so it can show an error when it did not.
    // The reply replaces the (large) image payload with just the status. Must run on the main thread.
    private fun replyStatus(message: Message, status: String) {
        replyWith(message.replacing(jsonData = JSONObject().put("status", status).toString()))
    }

    private data class PreparedImage(
        val uri: Uri,
        val filename: String,
        val title: String?,
        val text: String?
    )

    private fun prepareSharedImage(context: Context, jsonData: String): PreparedImage? {
        val data = runCatching { JSONObject(jsonData) }
            .onFailure { Log.e(TAG, "Invalid image share payload", it) }
            .getOrNull() ?: return null
        val rawImage = data.optNonBlankString("image") ?: return null
        val filename = sanitizeFilename(data.optNonBlankString("filename"))
        val uri = writeSharedImage(context, rawImage.substringAfter("base64,", rawImage), filename)
            ?: return null
        return PreparedImage(uri, filename, data.optNonBlankString("title"), data.optNonBlankString("text"))
    }

    private fun writeSharedImage(context: Context, base64: String, filename: String): Uri? {
        val bytes = runCatching { Base64.decode(base64, Base64.DEFAULT) }
            .onFailure { Log.e(TAG, "Invalid base64 image data", it) }
            .getOrNull()
            ?.takeIf { it.isNotEmpty() }
            ?: return null

        val sharedDir = File(context.cacheDir, "shared")
        synchronized(fileLock) {
            deleteStaleShares(sharedDir, System.currentTimeMillis())
        }

        // Each share gets its own directory so the file keeps its name and a later share
        // never deletes or overwrites a file that a receiving app is still reading.
        val imageFile = File(File(sharedDir, UUID.randomUUID().toString()), filename)
        return runCatching {
            imageFile.parentFile?.mkdirs()
            imageFile.writeBytes(bytes)
            FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", imageFile)
        }.onFailure {
            Log.e(TAG, "Failed to prepare shared image", it)
        }.getOrNull()
    }

    private fun JSONObject.optNonBlankString(key: String): String? {
        if (isNull(key)) return null
        return optString(key).trim().takeIf { it.isNotEmpty() }
    }

    companion object {
        private const val TAG = "ShareComponent"
        private const val STATUS_SHARED = "shared"
        private const val STATUS_FAILED = "failed"
        internal const val SHARE_MAX_AGE_MS = 60 * 60 * 1000L
        private val fileLock = Any()

        // Deletes earlier shares once they are old enough that no receiving app should still be
        // reading them. Recent ones are kept, so a quick second share can't break the first.
        internal fun deleteStaleShares(sharedDir: File, nowMs: Long, maxAgeMs: Long = SHARE_MAX_AGE_MS) {
            sharedDir.listFiles()?.forEach { entry ->
                if (nowMs - entry.lastModified() > maxAgeMs) {
                    entry.deleteRecursively()
                }
            }
        }

        internal fun isShareableHttpUrl(url: String?): Boolean {
            if (url.isNullOrBlank()) return false
            val trimmed = url.trim()
            return trimmed.startsWith("https://", ignoreCase = true) ||
                trimmed.startsWith("http://", ignoreCase = true)
        }

        internal fun buildShareBody(url: String, text: String?): String =
            if (text.isNullOrBlank()) url else "$text\n$url"

        internal fun sanitizeFilename(raw: String?): String {
            if (raw.isNullOrBlank()) return "flyer.png"
            val leaf = raw.substringAfterLast('/').substringAfterLast('\\')
            val cleaned = leaf.replace(Regex("[^A-Za-z0-9._-]"), "").trimStart('.')
            if (cleaned.isEmpty()) return "flyer.png"
            return if (cleaned.endsWith(".png", ignoreCase = true)) cleaned else "$cleaned.png"
        }
    }
}
