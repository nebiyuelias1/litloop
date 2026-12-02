import { BridgeComponent } from "@hotwired/hotwire-native-bridge"

// Rendered once after a sign-in or sign-out: tells the apps to rebuild every
// tab's stack, so pages from before it aren't left behind a Back button, then
// open `url` (default: this page). Only loads in the apps.
//
// The element stays in the page: on a full page load the native side may not
// be listening yet, so the message waits in the bridge's queue, and removing
// the element would drop it from there. data-turbo-temporary keeps it out of
// Turbo's snapshots instead, and `sent` stops a native:restore resending it.
export default class extends BridgeComponent {
  static component = "session"
  static values = { url: String }

  connect() {
    super.connect()
    if (this.sent) return

    this.sent = true
    this.send("changed", { url: this.landingUrl })
  }

  // Only pages on this site; anything else opens the home page.
  get landingUrl() {
    const url = new URL(this.urlValue || window.location.href, window.location.origin)
    return url.origin === window.location.origin ? url.href : new URL("/", window.location.origin).href
  }
}
