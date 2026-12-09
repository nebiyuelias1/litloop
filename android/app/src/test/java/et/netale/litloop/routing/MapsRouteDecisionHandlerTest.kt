package et.netale.litloop.routing

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class MapsRouteDecisionHandlerTest {
    @Test
    fun matchesGoogleAndAppleMapLinks() {
        assertTrue(MapsRouteDecisionHandler.isMapUrl("https://www.google.com/maps/search/?api=1&query=Cafe&query_place_id=ChIJ123"))
        assertTrue(MapsRouteDecisionHandler.isMapUrl("https://google.com/maps"))
        assertTrue(MapsRouteDecisionHandler.isMapUrl("https://maps.google.com/?q=Cafe"))
        assertTrue(MapsRouteDecisionHandler.isMapUrl("https://maps.apple.com/?q=Cafe"))
        assertTrue(MapsRouteDecisionHandler.isMapUrl("HTTPS://WWW.GOOGLE.COM/maps/place/x"))
    }

    @Test
    fun ignoresOtherLinks() {
        assertFalse(MapsRouteDecisionHandler.isMapUrl("https://www.google.com/search?q=maps"))
        assertFalse(MapsRouteDecisionHandler.isMapUrl("https://www.google.com/mapsfake"))
        assertFalse(MapsRouteDecisionHandler.isMapUrl("https://litloop.club/maps/1"))
        assertFalse(MapsRouteDecisionHandler.isMapUrl("https://evil.com/?r=https://maps.apple.com"))
        assertFalse(MapsRouteDecisionHandler.isMapUrl("data:text/plain,maps.apple.com"))
    }
}
