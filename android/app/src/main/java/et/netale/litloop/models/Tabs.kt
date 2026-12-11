package et.netale.litloop.models

import android.view.Menu
import dev.hotwire.navigation.navigator.NavigatorConfiguration
import dev.hotwire.navigation.tabs.HotwireBottomTab
import et.netale.litloop.R
import et.netale.litloop.activities.baseURL

private val home = HotwireBottomTab(
    title = "Home",
    iconResId = R.drawable.ic_tab_home,
    configuration = NavigatorConfiguration(
        name = "home",
        navigatorHostId = R.id.home_nav_host,
        startLocation = baseURL
    )
)

private val library = HotwireBottomTab(
    title = "Library",
    iconResId = R.drawable.ic_tab_library,
    configuration = NavigatorConfiguration(
        name = "library",
        navigatorHostId = R.id.library_nav_host,
        startLocation = "${baseURL}library"
    )
)

private val clubs = HotwireBottomTab(
    title = "Clubs",
    iconResId = R.drawable.ic_tab_clubs,
    configuration = NavigatorConfiguration(
        name = "clubs",
        navigatorHostId = R.id.clubs_nav_host,
        startLocation = "${baseURL}book_clubs"
    )
)

private val profile = HotwireBottomTab(
    title = "Profile",
    iconResId = R.drawable.ic_tab_profile,
    configuration = NavigatorConfiguration(
        name = "profile",
        navigatorHostId = R.id.profile_nav_host,
        startLocation = "${baseURL}profile"
    )
)

val mainTabs = listOf(
    home,
    library,
    clubs,
    profile,
)

/**
 * What the bottom bar calls its tabs. The app carries no translations of its own:
 * every page sends the tab names in its language with its tab-bar message
 * ([et.netale.litloop.components.TabBarComponent]), the same strings the website's
 * menu shows, so a language change reaches the tab bar the way it reaches the pages.
 * The English names above stand in until the first page has loaded, or if none does
 * (e.g. offline).
 *
 * The names are keyed by the tab's navigator name ("home", "library", ...), as the
 * server's message is (ApplicationHelper#main_navigation_items).
 */
object TabTitles {
    private val fallback: Map<String, String> =
        mainTabs.associate { it.configuration.name to it.title }

    /** The latest names, kept for when the activity (and its bar) is recreated. */
    var current: Map<String, String> = fallback
        private set

    /**
     * Takes the names the server sent, ignoring any it left out or sent blank.
     * Returns whether any title changed.
     */
    fun update(titles: Map<String, String>): Boolean {
        val updated = current.toMutableMap()
        for (key in fallback.keys) {
            val title = titles[key]?.trim()
            if (!title.isNullOrEmpty()) updated[key] = title
        }
        if (updated == current) return false
        current = updated
        return true
    }

    /** Relabels the tabs in the bottom bar's [menu]; a tab's item id is its index in [mainTabs]. */
    fun apply(menu: Menu) {
        mainTabs.forEachIndexed { index, tab ->
            current[tab.configuration.name]?.let { title -> menu.findItem(index)?.title = title }
        }
    }
}
