package et.netale.litloop.components

import android.view.View
import androidx.core.view.isVisible
import com.google.android.material.bottomnavigation.BottomNavigationView
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import et.netale.litloop.R
import et.netale.litloop.models.TabTitles
import org.json.JSONObject

// Tab bar visibility per page (bridge--tab-bar):
//   "show"              normal pages
//   "hide"              the onboarding tour
//   "hide-when-pushed"  account pages, unless first in their tab (a guest's
//                       Library/Profile tab starts on sign in)
// Hidden at launch; restored when a hiding page stops.
//
// Each message also names the tabs in the page's language (`titles`, see
// TabTitles), so the tab bar follows the language the pages are in.
class TabBarComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    /** The latest visibility event sent by the page now in this screen. */
    private var latestEvent: String? = null

    /** Whether this page hid the bar and hasn't restored it. */
    private var hidTabBar = false

    override fun onReceive(message: Message) {
        latestEvent = message.event
        // Every tab loads at launch; only the visible one counts.
        if (!isInSelectedTab()) return
        pageDecided = true

        // A root account page shows the bar (it may be hidden from launch).
        setTabBarVisible(!shouldHide())

        val titles = titlesIn(message)
        if (titles.isNotEmpty() && TabTitles.update(titles)) applyTitles()
    }

    // Back to this page, e.g. from sign up.
    override fun onStart() {
        if (isInSelectedTab() && shouldHide()) setTabBarVisible(false)
    }

    // Not shouldHide(): on Back the stack has already popped this page.
    override fun onStop() {
        if (hidTabBar) setTabBarVisible(true)
    }

    private val fragment get() = bridgeDelegate.destination.fragment

    private fun shouldHide(): Boolean = when (latestEvent) {
        "hide" -> true
        "hide-when-pushed" -> !bridgeDelegate.destination.navigator.isAtStartDestination()
        else -> false
    }

    private fun isInSelectedTab(): Boolean = fragment.view?.isShown == true

    private fun titlesIn(message: Message): Map<String, String> {
        val titles = runCatching { JSONObject(message.jsonData).optJSONObject("titles") }.getOrNull()
            ?: return emptyMap()
        return titles.keys().asSequence()
            .mapNotNull { key -> titles.optString(key).takeIf { it.isNotBlank() }?.let { key to it } }
            .toMap()
    }

    private fun applyTitles() {
        val bar = fragment.activity?.findViewById<BottomNavigationView>(R.id.bottom_nav) ?: return
        TabTitles.apply(bar.menu)
    }

    private fun setTabBarVisible(visible: Boolean) {
        // The wrapper: Hotwire re-shows bottom_nav on every insets change.
        val activity = fragment.activity ?: return
        val bar = activity.findViewById<View>(R.id.bottom_bar) ?: return
        bar.isVisible = visible
        hidTabBar = !visible
    }

    companion object {
        /** Whether a visible page has sent a message yet. */
        private var pageDecided = false

        /** Hides the bar at launch; shows it after [fallbackMillis] if no page says (e.g. offline). */
        fun hideWhileLoading(bottomBar: View, fallbackMillis: Long = 10_000) {
            pageDecided = false
            bottomBar.isVisible = false
            bottomBar.postDelayed({ if (!pageDecided) bottomBar.isVisible = true }, fallbackMillis)
        }
    }
}
