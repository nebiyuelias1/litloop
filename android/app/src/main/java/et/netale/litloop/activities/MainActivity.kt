package et.netale.litloop.activities

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.view.View
import androidx.activity.enableEdgeToEdge
import androidx.appcompat.app.AppCompatDelegate
import com.google.android.material.bottomnavigation.BottomNavigationView
import dev.hotwire.core.config.Hotwire
import dev.hotwire.core.turbo.config.PathConfiguration
import dev.hotwire.navigation.activities.HotwireActivity
import dev.hotwire.navigation.navigator.Navigator
import dev.hotwire.navigation.tabs.HotwireBottomNavigationController
import dev.hotwire.navigation.tabs.navigatorConfigurations
import dev.hotwire.navigation.util.applyDefaultImeWindowInsets
import et.netale.litloop.BuildConfig
import et.netale.litloop.R
import et.netale.litloop.components.TabBarComponent
import et.netale.litloop.models.TabTitles
import et.netale.litloop.models.mainTabs
import android.os.CancellationSignal
import android.util.Log
import androidx.core.content.ContextCompat
import androidx.credentials.CredentialManager
import androidx.credentials.CredentialManagerCallback
import androidx.credentials.CustomCredential
import androidx.credentials.GetCredentialRequest
import androidx.credentials.GetCredentialResponse
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import com.google.android.libraries.identity.googleid.GoogleIdTokenParsingException
import com.linecorp.linesdk.Scope
import com.linecorp.linesdk.auth.LineAuthenticationParams
import com.linecorp.linesdk.auth.LineLoginApi
import org.telegram.login.TelegramLogin

const val baseURL = BuildConfig.BASE_URL

// Telegram Login SDK (https://core.telegram.org/bots/telegram-login#native-sdks).
// The button on the web login page triggers litloop://telegram-login, which the
// OS hands back to this activity; the SDK then opens the Telegram app for
// consent and delivers the id_token back through the same custom scheme.
const val telegramLoginRedirectUri = "litloop://telegram-login"

// LINE Login SDK (https://developers.line.biz/en/docs/line-login-sdks/android-sdk/).
// Same hand-off pattern via litloop://line-login; the SDK opens the LINE app
// (or an in-app login screen) and returns the access token through onActivityResult.
const val lineLoginRedirectTrigger = "litloop://line-login"
private const val LINE_LOGIN_REQUEST_CODE = 6094

// Google Sign-In via Credential Manager
// (https://developer.android.com/identity/sign-in/credential-manager-siwg).
// Google blocks OAuth inside WebViews, so the web button triggers
// litloop://google-login?nonce=… and the native account picker returns an
// id_token carrying that session nonce, which the server checks.
const val googleLoginRedirectTrigger = "litloop://google-login"

class MainActivity : HotwireActivity() {
    private lateinit var bottomNavigationController: HotwireBottomNavigationController
    private var pendingDeepLink: DeepLink? = null

    private data class DeepLink(val url: String, val tabIndex: Int)

    override fun navigatorConfigurations() = mainTabs.navigatorConfigurations

    override fun onCreate(savedInstanceState: Bundle?) {
        AppCompatDelegate.setDefaultNightMode(AppCompatDelegate.MODE_NIGHT_NO)
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContentView(R.layout.activity_main)
        findViewById<View>(R.id.main).applyDefaultImeWindowInsets()
        initializeBottomTabs()
        Hotwire.loadPathConfiguration(
            context = this,
            location = PathConfiguration.Location(
                remoteFileUrl = "$baseURL/configurations/android_v1.json"
            )
        )

        if (BuildConfig.TELEGRAM_LOGIN_CLIENT_ID.isNotBlank()) {
            TelegramLogin.init(
                clientId = BuildConfig.TELEGRAM_LOGIN_CLIENT_ID,
                redirectUri = telegramLoginRedirectUri,
                scopes = listOf("profile")
            )
        }
        if (savedInstanceState == null) {
            queueDeepLink(intent)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)

        val uri = intent.data ?: return queueDeepLink(intent)
        when {
            isSocialLoginTrigger(uri, "telegram-login") -> startTelegramLogin()
            isSocialLoginTrigger(uri, "line-login") -> startLineLogin()
            isGoogleLoginTrigger(uri) -> startGoogleLogin(uri.getQueryParameter("nonce"))
            isTelegramLoginResponse(uri) -> handleTelegramLoginResponse(uri)
            else -> queueDeepLink(intent)
        }
    }

    override fun onNavigatorReady(navigator: Navigator) {
        super.onNavigatorReady(navigator)
        val pending = pendingDeepLink ?: return
        val targetTab = mainTabs.getOrNull(pending.tabIndex) ?: return
        if (navigator.configuration.name != targetTab.configuration.name) return

        selectTabIfNeeded(pending.tabIndex)
        routeDeepLinkWhenReady(navigator, pending)
    }

    private fun queueDeepLink(intent: Intent?) {
        val uri = intent?.data ?: return
        val targetUrl = resolveTargetUrl(uri) ?: return
        val pending = DeepLink(targetUrl, findTargetTabIndex(targetUrl))
        pendingDeepLink = pending

        routeDeepLinkIfReady(pending)
    }

    private fun routeDeepLinkIfReady(pending: DeepLink) {
        if (!::bottomNavigationController.isInitialized) return

        selectTabIfNeeded(pending.tabIndex)

        val targetTab = mainTabs.getOrNull(pending.tabIndex) ?: return
        val navigator = delegate.findNavigatorHost(targetTab.configuration.navigatorHostId)
            ?.takeIf { it.isReady() }
            ?.navigator
            ?: return

        routeDeepLinkWhenReady(navigator, pending)
    }

    private fun routeDeepLinkWhenReady(navigator: Navigator, pending: DeepLink) {
        val hostView = navigator.host.view ?: window.decorView

        hostView.post {
            if (pendingDeepLink != pending || isFinishing || isDestroyed) return@post

            selectTabIfNeeded(pending.tabIndex)
            pendingDeepLink = null
            navigator.route(pending.url)
        }
    }

    private fun selectTabIfNeeded(tabIndex: Int) {
        if (bottomNavigationController.view.selectedItemId != tabIndex) {
            bottomNavigationController.selectTab(tabIndex)
        }
    }

    private fun resolveTargetUrl(uri: Uri): String? {
        return when (uri.scheme?.lowercase()) {
            "litloop" -> {
                val path = (uri.host ?: "") + (uri.encodedPath ?: "")
                val query = uri.encodedQuery?.let { "?$it" } ?: ""
                val fragment = uri.encodedFragment?.let { "#$it" } ?: ""
                "${baseURL.trimEnd('/')}/${path.trimStart('/')}$query$fragment"
            }
            "http", "https" -> uri.toString()
            else -> null
        }
    }

    private fun isTelegramLoginTrigger(uri: Uri): Boolean {
        return isSocialLoginTrigger(uri, "telegram-login")
    }

    private fun isSocialLoginTrigger(uri: Uri, provider: String): Boolean {
        return uri.scheme?.lowercase() == "litloop" &&
            uri.host == provider &&
            uri.query.isNullOrBlank()
    }

    private fun isGoogleLoginTrigger(uri: Uri): Boolean {
        return uri.scheme?.lowercase() == "litloop" && uri.host == "google-login"
    }

    private fun isTelegramLoginResponse(uri: Uri): Boolean {
        return uri.scheme?.lowercase() == "litloop" &&
            uri.host == "telegram-login" &&
            !uri.query.isNullOrBlank()
    }

    private fun startTelegramLogin() {
        if (BuildConfig.TELEGRAM_LOGIN_CLIENT_ID.isBlank()) {
            Log.w("TelegramLogin", "TELEGRAM_LOGIN_CLIENT_ID is not configured")
            return
        }

        try {
            TelegramLogin.startLogin(this)
        } catch (e: Exception) {
            Log.e("TelegramLogin", "startLogin failed", e)
        }
    }

    private fun handleTelegramLoginResponse(uri: Uri) {
        TelegramLogin.handleLoginResponse(
            uri,
            onSuccess = { loginData ->
                // Complete the sign-in inside the app's own WebView, so the
                // session cookie lands in the app.
                routeAfterTelegramLogin(loginData.idToken)
            },
            onError = { error ->
                Log.e("TelegramLogin", "Login failed: ${error.message}")
            }
        )
    }

    private fun routeAfterTelegramLogin(idToken: String) {
        routeNativeSignIn("telegram_login/oidc", "id_token", idToken)
    }

    // Completes a native sign-in inside the app's own WebView, so the session
    // cookie lands in the app. The server verifies the token with the provider.
    private fun routeNativeSignIn(path: String, param: String, token: String) {
        val url = Uri.parse("${baseURL.trimEnd('/')}/$path").buildUpon()
            .appendQueryParameter(param, token)
            .build()
        val targetUrl = resolveTargetUrl(url) ?: return
        // Finish in the tab the person signed in from (e.g. Profile), so that
        // tab replaces its sign-in page; the URL path itself matches no tab.
        val currentTab = bottomNavigationController.view.selectedItemId
            .takeIf { it in mainTabs.indices } ?: findTargetTabIndex(targetUrl)
        val pending = DeepLink(targetUrl, currentTab)
        pendingDeepLink = pending
        routeDeepLinkIfReady(pending)
    }

    // The endpoint answers a request without a token by redirecting to the
    // sign-in page with its (translated) "Google sign-in failed" message.
    private fun showGoogleLoginFailed() {
        routeNativeSignIn("google_login/oidc", "error", "sdk")
    }

    private fun startGoogleLogin(nonce: String?) {
        if (BuildConfig.GOOGLE_WEB_CLIENT_ID.isBlank()) {
            Log.w("GoogleLogin", "GOOGLE_WEB_CLIENT_ID is not configured")
            return
        }
        if (nonce.isNullOrBlank()) {
            Log.w("GoogleLogin", "Missing sign-in nonce")
            return
        }

        val googleOption = GetSignInWithGoogleOption.Builder(BuildConfig.GOOGLE_WEB_CLIENT_ID)
            .setNonce(nonce)
            .build()
        val request = GetCredentialRequest.Builder()
            .addCredentialOption(googleOption)
            .build()

        CredentialManager.create(this).getCredentialAsync(
            this,
            request,
            CancellationSignal(),
            ContextCompat.getMainExecutor(this),
            object : CredentialManagerCallback<GetCredentialResponse, GetCredentialException> {
                override fun onResult(result: GetCredentialResponse) {
                    val credential = result.credential
                    if (credential is CustomCredential &&
                        credential.type == GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL
                    ) {
                        try {
                            val idToken = GoogleIdTokenCredential.createFrom(credential.data).idToken
                            routeNativeSignIn("google_login/oidc", "id_token", idToken)
                        } catch (e: GoogleIdTokenParsingException) {
                            Log.e("GoogleLogin", "Invalid Google ID token response", e)
                            showGoogleLoginFailed()
                        }
                    } else {
                        Log.e("GoogleLogin", "Unexpected credential type: ${credential.type}")
                        showGoogleLoginFailed()
                    }
                }

                override fun onError(e: GetCredentialException) {
                    if (e !is GetCredentialCancellationException) {
                        Log.e("GoogleLogin", "Login failed", e)
                        showGoogleLoginFailed()
                    }
                }
            }
        )
    }

    private fun startLineLogin() {
        if (BuildConfig.LINE_CHANNEL_ID.isBlank()) {
            Log.w("LineLogin", "LINE_CHANNEL_ID is not configured")
            return
        }

        try {
            val intent = LineLoginApi.getLoginIntent(
                this,
                BuildConfig.LINE_CHANNEL_ID,
                LineAuthenticationParams.Builder().scopes(listOf(Scope.PROFILE)).build()
            )
            startActivityForResult(intent, LINE_LOGIN_REQUEST_CODE)
        } catch (e: Exception) {
            Log.e("LineLogin", "startLogin failed", e)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != LINE_LOGIN_REQUEST_CODE) return

        val result = LineLoginApi.getLoginResultFromIntent(data)
        val accessToken = result.lineCredential?.accessToken?.tokenString
        if (!result.isSuccess || accessToken == null) {
            Log.e("LineLogin", "Login failed: ${result.errorData?.message ?: "unknown error"}")
            return
        }

        routeNativeSignIn("line_login/native", "access_token", accessToken)
    }

    // After a sign-in or sign-out every tab still holds pages from before it,
    // behind Back buttons (the sign-in page, or the signed-out profile).
    // Rebuild each tab from its start location, then show the page the change
    // landed on in the tab that owns it.
    fun resetNavigation(url: String?) {
        if (isFinishing || isDestroyed) return
        // Only pages on this site; the message comes from web content.
        val landingUrl = url?.takeIf { isOnThisSite(it) }
        val targetIndex = landingUrl?.let { findTargetTabIndex(it) }
            ?: bottomNavigationController.view.selectedItemId.takeIf { it in mainTabs.indices }
            ?: 0
        pendingDeepLink = null
        // First, so the tab bar follows the target tab's (non-modal) pages as
        // the stacks rebuild, e.g. after deleting the account in a modal.
        selectTabIfNeeded(targetIndex)

        mainTabs.forEachIndexed { index, tab ->
            val landing = landingUrl?.takeIf {
                index == targetIndex && !isSamePage(it, tab.configuration.startLocation)
            }
            val navigator = delegate.findNavigatorHost(tab.configuration.navigatorHostId)?.navigator
            when {
                navigator != null -> navigator.reset { landing?.let { navigator.route(it) } }
                // Never opened: it starts fresh; route once it's ready.
                landing != null -> pendingDeepLink = DeepLink(landing, index)
            }
        }
    }

    private fun isOnThisSite(url: String): Boolean {
        val uri = Uri.parse(url)
        val base = Uri.parse(baseURL)
        return uri.scheme == base.scheme && uri.host == base.host && uri.port == base.port
    }

    // By path alone: the server adds ?locale=xx outside English, and a tab's
    // start page reloaded as itself beats a second copy behind a Back button.
    // (Like every tab at launch, it then shows the default language.)
    private fun isSamePage(a: String, b: String): Boolean {
        fun pathOf(url: String) = (Uri.parse(url).path ?: "").trimEnd('/').lowercase()
        return pathOf(a) == pathOf(b)
    }

    private fun findTargetTabIndex(url: String): Int {
        val path = Uri.parse(url).path ?: return 0
        return when {
            path.startsWith("/library") || path.startsWith("/books") -> 1
            path.startsWith("/book_clubs") -> 2
            path.startsWith("/profile") || path.startsWith("/users") -> 3
            else -> 0
        }
    }

    private fun initializeBottomTabs() {
        val bottomNavigationView =
            findViewById<BottomNavigationView>(R.id.bottom_nav)

        bottomNavigationController =
            HotwireBottomNavigationController(this, bottomNavigationView)
        bottomNavigationController.load(mainTabs, 0)
        // The names the pages last sent, if this is a recreated activity.
        TabTitles.apply(bottomNavigationView.menu)

        // Hidden until the first page asks for it (TabBarComponent).
        TabBarComponent.hideWhileLoading(findViewById(R.id.bottom_bar))
    }
}
