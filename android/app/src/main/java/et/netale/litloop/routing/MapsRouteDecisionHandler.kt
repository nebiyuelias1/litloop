package et.netale.litloop.routing

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.util.Log
import dev.hotwire.navigation.activities.HotwireActivity
import dev.hotwire.navigation.navigator.NavigatorConfiguration
import dev.hotwire.navigation.routing.Router

// Opens map links (the meetup "Open in Maps" link) with an ACTION_VIEW intent
// instead of BrowserTabRouteDecisionHandler: the Google Maps app claims
// google.com/maps links, so the place opens there when it is installed, and in
// the default browser otherwise. A Custom Tab would only ever show the website.
class MapsRouteDecisionHandler : Router.RouteDecisionHandler {
    override val name = "maps"

    override fun matches(location: String, configuration: NavigatorConfiguration): Boolean =
        isMapUrl(location)

    override fun handle(
        location: String,
        configuration: NavigatorConfiguration,
        activity: HotwireActivity
    ): Router.Decision {
        try {
            activity.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(location)))
        } catch (e: ActivityNotFoundException) {
            Log.w("MapsRouteHandler", "No app can open $location", e)
        }
        return Router.Decision.CANCEL
    }

    internal companion object {
        private val URL_PATTERN = Regex("^https?://([^/?#:]+)(?::\\d+)?([^?#]*)", RegexOption.IGNORE_CASE)

        fun isMapUrl(location: String): Boolean {
            val match = URL_PATTERN.find(location.trim()) ?: return false
            val host = match.groupValues[1].lowercase()
            val path = match.groupValues[2]

            if (host == "maps.apple.com" || host == "maps.google.com") return true
            return (host == "google.com" || host == "www.google.com") &&
                (path == "/maps" || path.startsWith("/maps/"))
        }
    }
}
