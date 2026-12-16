package et.netale.litloop.models

import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TabTitlesTest {
    private val english = mapOf(
        "home" to "Home",
        "library" to "Library",
        "clubs" to "Clubs",
        "profile" to "Profile"
    )
    private val amharic = mapOf(
        "home" to "መነሻ ገጽ",
        "library" to "ቤተ መፃህፍት",
        "clubs" to "ክለቦች",
        "profile" to "መገለጫ"
    )

    // TabTitles is shared state, as the bottom bar is.
    @After
    fun restoreEnglish() {
        TabTitles.update(english)
    }

    @Test
    fun tabsStartInEnglishUntilAPageNamesThem() {
        assertEquals(english, TabTitles.current)
        assertEquals(listOf("Home", "Library", "Clubs", "Profile"), mainTabs.map { it.title })
    }

    @Test
    fun updateReportsWhetherAnythingChanged() {
        assertFalse(TabTitles.update(english))
        assertTrue(TabTitles.update(amharic))
        assertFalse(TabTitles.update(amharic))
        assertEquals(amharic, TabTitles.current)
    }

    @Test
    fun missingOrBlankNamesKeepWhatTheTabHad() {
        TabTitles.update(amharic)

        TabTitles.update(mapOf("home" to "   ", "library" to "", "unknown" to "Elsewhere"))

        assertEquals(amharic, TabTitles.current)
    }

    @Test
    fun namesAreTrimmed() {
        TabTitles.update(mapOf("home" to "  መነሻ ገጽ "))

        assertEquals("መነሻ ገጽ", TabTitles.current["home"])
    }
}
