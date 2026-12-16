package et.netale.litloop.components

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

class ShareComponentTest {
    @get:Rule
    val tempFolder = TemporaryFolder()

    @Test
    fun deleteStaleSharesKeepsRecentSharesAndRemovesOldOnes() {
        val sharedDir = tempFolder.newFolder("shared")
        val now = 10 * ShareComponent.SHARE_MAX_AGE_MS
        val recent = File(sharedDir, "recent").apply { mkdirs() }
        File(recent, "flyer.png").writeBytes(byteArrayOf(1))
        recent.setLastModified(now - 1_000)
        val stale = File(sharedDir, "stale").apply { mkdirs() }
        File(stale, "flyer.png").writeBytes(byteArrayOf(1))
        stale.setLastModified(now - ShareComponent.SHARE_MAX_AGE_MS - 1_000)

        ShareComponent.deleteStaleShares(sharedDir, now)

        assertTrue(File(recent, "flyer.png").exists())
        assertFalse(stale.exists())
    }

    @Test
    fun deleteStaleSharesIgnoresMissingDirectory() {
        ShareComponent.deleteStaleShares(File(tempFolder.root, "missing"), System.currentTimeMillis())
    }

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
