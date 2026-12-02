package et.netale.litloop.routing

import android.net.Uri
import dev.hotwire.navigation.activities.HotwireActivity
import dev.hotwire.navigation.navigator.NavigatorConfiguration
import dev.hotwire.navigation.routing.Router
import et.netale.litloop.activities.MainActivity
import et.netale.litloop.activities.baseURL

// After a sign-in or sign-out the server sends the app to /session_changed?to=…
// Caught here before it loads: every tab is rebuilt, then `to` opens, so the
// landing page loads once. (If it loads anyway, its page asks for the same
// rebuild through SessionComponent.)
class SessionChangedRouteDecisionHandler : Router.RouteDecisionHandler {
    override val name = "session-changed"

    override fun matches(location: String, configuration: NavigatorConfiguration): Boolean {
        val uri = Uri.parse(location)
        val base = Uri.parse(baseURL)
        return uri.scheme == base.scheme &&
            uri.host == base.host &&
            uri.port == base.port &&
            uri.path?.trimEnd('/') == PATH
    }

    override fun handle(
        location: String,
        configuration: NavigatorConfiguration,
        activity: HotwireActivity
    ): Router.Decision {
        val landing = Uri.parse(location).getQueryParameter("to")
            ?.takeIf { it.startsWith("/") && !it.startsWith("//") }
            ?.let { baseURL.trimEnd('/') + it }
        val mainActivity = activity as? MainActivity
        // After the navigator has finished deciding on this location.
        mainActivity?.window?.decorView?.post { mainActivity.resetNavigation(landing) }
        return Router.Decision.CANCEL
    }

    private companion object {
        const val PATH = "/session_changed"
    }
}
