package et.netale.litloop.routing

import android.util.Log
import dev.hotwire.navigation.activities.HotwireActivity
import dev.hotwire.navigation.navigator.NavigatorConfiguration
import dev.hotwire.navigation.routing.Router

// Blocks data: and blob: URIs from reaching SystemNavigationRouteDecisionHandler.
// SystemNavigationRouteDecisionHandler hands any non-site URL to startActivity
// via Intent(ACTION_VIEW, Uri.parse(location)): no app handles data:/blob: URIs,
// and large inline payloads (such as a canvas PNG data URL) exceed Android's
// Binder transaction limit and crash the app with an uncaught TransactionTooLargeException.
class InlineUriRouteDecisionHandler : Router.RouteDecisionHandler {
    override val name = "inline-uri"

    override fun matches(location: String, configuration: NavigatorConfiguration): Boolean =
        isInlineUri(location)

    override fun handle(
        location: String,
        configuration: NavigatorConfiguration,
        activity: HotwireActivity
    ): Router.Decision {
        val scheme = location.substringBefore(':').lowercase()
        Log.d("InlineUriHandler", "Cancelled navigation for $scheme: URI (${location.length} chars)")
        return Router.Decision.CANCEL
    }

    internal companion object {
        fun isInlineUri(location: String): Boolean {
            val trimmed = location.trimStart()
            return trimmed.startsWith("data:", ignoreCase = true) ||
                trimmed.startsWith("blob:", ignoreCase = true)
        }
    }
}
