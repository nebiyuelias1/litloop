package et.netale.litloop.components

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ShareComponentTest {
    @Test
    fun isShareableHttpUrlAllowsOnlyHttpAndHttps() {
        assertTrue(ShareComponent.isShareableHttpUrl("https://litloop.club/book_clubs/1"))
        assertTrue(ShareComponent.isShareableHttpUrl("http://localhost:3000/book_clubs/1"))
        assertTrue(ShareComponent.isShareableHttpUrl("  HTTPS://litloop.club/books/2  "))

        assertFalse(ShareComponent.isShareableHttpUrl(null))
        assertFalse(ShareComponent.isShareableHttpUrl(""))
        assertFalse(ShareComponent.isShareableHttpUrl("   "))
        assertFalse(ShareComponent.isShareableHttpUrl("file:///etc/passwd"))
        assertFalse(ShareComponent.isShareableHttpUrl("javascript:alert(1)"))
        assertFalse(ShareComponent.isShareableHttpUrl("/book_clubs/1"))
    }

    @Test
    fun buildShareBodyOmitsTextWhenBlank() {
        assertEquals(
            "https://litloop.club/book_clubs/1",
            ShareComponent.buildShareBody("https://litloop.club/book_clubs/1", null)
        )
        assertEquals(
            "https://litloop.club/book_clubs/1",
            ShareComponent.buildShareBody("https://litloop.club/book_clubs/1", "   ")
        )
        assertEquals(
            "Join our club\nhttps://litloop.club/book_clubs/1",
            ShareComponent.buildShareBody("https://litloop.club/book_clubs/1", "Join our club")
        )
    }

    @Test
    fun sanitizeFilenamePreventsPathTraversalAndEnsuresPngExtension() {
        assertEquals(
            "meetup-story-flyer-42.png",
            ShareComponent.sanitizeFilename("meetup-story-flyer-42.png")
        )
        assertEquals(
            "evil.png",
            ShareComponent.sanitizeFilename("../../evil.png")
        )
        assertEquals(
            "poster.png",
            ShareComponent.sanitizeFilename("dir\\poster")
        )
        assertEquals(
            "flyer.png",
            ShareComponent.sanitizeFilename("...")
        )
        assertEquals(
            "flyer.png",
            ShareComponent.sanitizeFilename(null)
        )
    }
}
