package et.netale.litloop.components

import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import et.netale.litloop.activities.MainActivity
import android.util.Log
import org.json.JSONObject

// Session changes (bridge--session):
//   "changed"  the first page after a sign-in or sign-out; every tab drops
//              the pages from before it (and their Back buttons) and reloads.
class SessionComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    override fun onReceive(message: Message) {
        if (message.event != "changed") return
        val url = runCatching { JSONObject(message.jsonData).optString("url") }
            .getOrNull()?.takeIf { it.isNotBlank() }
        val activity = bridgeDelegate.destination.fragment.activity as? MainActivity
        if (activity == null) {
            Log.w("SessionComponent", "Session changed, but no MainActivity to reset")
            return
        }
        // Not while the page that sent this is still handling the message.
        activity.window.decorView.post { activity.resetNavigation(url) }
    }
}
