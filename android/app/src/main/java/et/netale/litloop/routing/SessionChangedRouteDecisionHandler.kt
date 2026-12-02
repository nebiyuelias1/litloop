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
        // Not ours to handle: let the page load and send the reset itself.
        val mainActivity = activity as? MainActivity ?: return Router.Decision.NAVIGATE
        val landing = Uri.parse(location).getQueryParameter("to")
            ?.takeIf { LOCAL_PATH.matches(it) }
            ?.let { baseURL.trimEnd('/') + it }
        // After the navigator has finished deciding on this location.
        mainActivity.window.decorView.post { mainActivity.resetNavigation(landing) }
        return Router.Decision.CANCEL
    }

    private companion object {
        const val PATH = "/session_changed"

        // As SessionChangedController#local_path: a path on this site, not
        // "//host" or "/\host", and no whitespace or control characters.
        val LOCAL_PATH = Regex("""^/(?![/\\])[^\s\x00-\x1f\x7f]*$""")
    }
}
