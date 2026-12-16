package et.netale.litloop.routing

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class InlineUriRouteDecisionHandlerTest {
    @Test
    fun matchesDataAndBlobUrisCaseInsensitively() {
        assertTrue(InlineUriRouteDecisionHandler.isInlineUri("data:image/png;base64,iVBORw0KGgo="))
        assertTrue(InlineUriRouteDecisionHandler.isInlineUri("DATA:image/png;base64,abc"))
        assertTrue(InlineUriRouteDecisionHandler.isInlineUri("  data:text/plain,hello"))
        assertTrue(InlineUriRouteDecisionHandler.isInlineUri("blob:https://litloop.club/1234"))
        assertTrue(InlineUriRouteDecisionHandler.isInlineUri("BLOB:https://litloop.club/1234"))
    }

    @Test
    fun ignoresStandardAndCustomAppSchemes() {
        assertFalse(InlineUriRouteDecisionHandler.isInlineUri("https://litloop.club/book_clubs/1"))
        assertFalse(InlineUriRouteDecisionHandler.isInlineUri("http://10.0.2.2:3000/"))
        assertFalse(InlineUriRouteDecisionHandler.isInlineUri("litloop://google-login?nonce=abc"))
        assertFalse(InlineUriRouteDecisionHandler.isInlineUri("mailto:hello@litloop.club"))
    }
}
