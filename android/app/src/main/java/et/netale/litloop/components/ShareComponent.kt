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

// Native share sheet (bridge--share):
//   "link"   opens the Android Sharesheet for a web URL ({ url, title?, text? })
//   "image"  opens the Android Sharesheet for a PNG image ({ image, filename?, title?, text? })
class ShareComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    override fun onReceive(message: Message) {
        val data = runCatching { JSONObject(message.jsonData) }.getOrNull() ?: return
        when (message.event) {
            "link" -> shareLink(data)
            "image" -> shareImage(data)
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

    private fun shareImage(data: JSONObject) {
        val activity = bridgeDelegate.destination.fragment.activity ?: return
        val rawImage = data.optNonBlankString("image") ?: return
        val base64 = rawImage.substringAfter("base64,", rawImage)
        val title = data.optNonBlankString("title")
        val text = data.optNonBlankString("text")
        val safeFilename = sanitizeFilename(data.optNonBlankString("filename"))
        val appContext = activity.applicationContext

        Thread {
            val contentUri = writeSharedImage(appContext, base64, safeFilename) ?: return@Thread
            activity.runOnUiThread {
                if (activity.isFinishing || activity.isDestroyed) return@runOnUiThread
                val sendIntent = Intent(Intent.ACTION_SEND).apply {
                    type = "image/png"
                    putExtra(Intent.EXTRA_STREAM, contentUri)
                    if (title != null) {
                        putExtra(Intent.EXTRA_TITLE, title)
                        putExtra(Intent.EXTRA_SUBJECT, title)
                    }
                    if (text != null) {
                        putExtra(Intent.EXTRA_TEXT, text)
                    }
                    clipData = ClipData.newRawUri(title ?: safeFilename, contentUri)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }

                val chooser = Intent.createChooser(sendIntent, title).apply {
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                runCatching { activity.startActivity(chooser) }
                    .onFailure { Log.e(TAG, "Failed to share image", it) }
            }
        }.start()
    }

    private fun writeSharedImage(context: Context, base64: String, filename: String): Uri? {
        val bytes = runCatching { Base64.decode(base64, Base64.DEFAULT) }
            .onFailure { Log.e(TAG, "Invalid base64 image data", it) }
            .getOrNull()
            ?.takeIf { it.isNotEmpty() }
            ?: return null

        return synchronized(fileLock) {
            val sharedDir = File(context.cacheDir, "shared").apply { mkdirs() }
            sharedDir.listFiles()?.forEach { it.delete() }
            val imageFile = File(sharedDir, filename)
            runCatching {
                imageFile.writeBytes(bytes)
                FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", imageFile)
            }.onFailure {
                Log.e(TAG, "Failed to prepare shared image", it)
            }.getOrNull()
        }
    }

    private fun JSONObject.optNonBlankString(key: String): String? {
        if (isNull(key)) return null
        return optString(key).trim().takeIf { it.isNotEmpty() }
    }

    companion object {
        private const val TAG = "ShareComponent"
        private val fileLock = Any()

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
