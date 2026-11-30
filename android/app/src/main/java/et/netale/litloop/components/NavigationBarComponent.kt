package et.netale.litloop.components

import android.view.View
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.isVisible
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination

// Toolbar visibility per page (bridge--navigation-bar):
//   "show"  normal pages
//   "hide"  the onboarding tour, unless it was pushed: then it keeps the back arrow
// The toolbar belongs to this screen, which can show a new page (refresh,
// pull-to-refresh), so "show" undoes an earlier "hide".
class NavigationBarComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    /** The app bar's minimum height before we hid the toolbar; null while it's shown. */
    private var savedMinimumHeight: Int? = null

    override fun onReceive(message: Message) {
        when (message.event) {
            "hide" -> if (bridgeDelegate.destination.navigator.isAtStartDestination()) hideToolbar()
            "show" -> showToolbar()
        }
    }

    private fun hideToolbar() {
        val toolbar = bridgeDelegate.destination.toolbarForNavigation() ?: return
        toolbar.isVisible = false

        // Keep the app bar at status-bar height; empty, it would collapse.
        val appBar = toolbar.parent as? View ?: return
        if (savedMinimumHeight == null) savedMinimumHeight = appBar.minimumHeight
        val statusBar = ViewCompat.getRootWindowInsets(appBar)
            ?.getInsets(WindowInsetsCompat.Type.statusBars())?.top ?: 0
        appBar.minimumHeight = statusBar
    }

    private fun showToolbar() {
        val minimumHeight = savedMinimumHeight ?: return
        val toolbar = bridgeDelegate.destination.toolbarForNavigation() ?: return
        toolbar.isVisible = true
        (toolbar.parent as? View)?.minimumHeight = minimumHeight
        savedMinimumHeight = null
    }
}
