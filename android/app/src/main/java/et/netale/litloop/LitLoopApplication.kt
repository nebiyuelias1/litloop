package et.netale.litloop

import android.app.Application
import dev.hotwire.core.bridge.BridgeComponentFactory
import dev.hotwire.core.config.Hotwire
import dev.hotwire.navigation.config.registerBridgeComponents
import dev.hotwire.navigation.config.registerRouteDecisionHandlers
import dev.hotwire.navigation.routing.AppNavigationRouteDecisionHandler
import dev.hotwire.navigation.routing.BrowserTabRouteDecisionHandler
import dev.hotwire.navigation.routing.SystemNavigationRouteDecisionHandler
import et.netale.litloop.components.NavigationBarComponent
import et.netale.litloop.components.SessionComponent
import et.netale.litloop.components.ShareComponent
import et.netale.litloop.components.TabBarComponent
import et.netale.litloop.routing.InlineUriRouteDecisionHandler
import et.netale.litloop.routing.MapsRouteDecisionHandler
import et.netale.litloop.routing.SessionChangedRouteDecisionHandler
import io.sentry.android.core.SentryAndroid

class LitLoopApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        if (BuildConfig.SENTRY_DSN.isNotBlank()) {
            SentryAndroid.init(this) { options ->
                options.dsn = BuildConfig.SENTRY_DSN
                options.environment = if (BuildConfig.DEBUG) "development" else "production"
                options.release = "${BuildConfig.APPLICATION_ID}@${BuildConfig.VERSION_NAME}+${BuildConfig.VERSION_CODE}"
                options.isAttachStacktrace = true
                options.tracesSampleRate = 0.0
            }
        }
        // Tells the server which native features this build supports, so it only
        // shows buttons this build can handle (e.g. Google sign-in). Keep in sync
        // with NATIVE_GOOGLE_SIGN_IN_MARKER in the Rails ApplicationController.
        Hotwire.config.applicationUserAgentPrefix = "LitLoop google-sign-in;"
        // Before any web view exists, so the user agent lists them.
        Hotwire.registerBridgeComponents(
            BridgeComponentFactory("tab-bar", ::TabBarComponent),
            BridgeComponentFactory("navigation-bar", ::NavigationBarComponent),
            BridgeComponentFactory("session", ::SessionComponent),
            BridgeComponentFactory("share", ::ShareComponent)
        )
        // Hotwire's defaults, after ours.
        Hotwire.registerRouteDecisionHandlers(
            SessionChangedRouteDecisionHandler(),
            InlineUriRouteDecisionHandler(),
            AppNavigationRouteDecisionHandler(),
            MapsRouteDecisionHandler(),
            BrowserTabRouteDecisionHandler(),
            SystemNavigationRouteDecisionHandler()
        )
    }
}
