import { BridgeComponent } from "@hotwired/hotwire-native-bridge"

// Rendered once after a sign-in or sign-out: tells the apps to rebuild every
// tab's stack, so pages from before it aren't left behind a Back button, then
// open `url` (default: this page). Only loads in the apps.
export default class extends BridgeComponent {
  static component = "session"
  static values = { url: String }

  connect() {
    super.connect()
    const url = new URL(this.urlValue || window.location.href, window.location.origin)
    this.send("changed", { url: url.href })
    // Keep it out of Turbo's snapshot, so restoring this page doesn't resend.
    this.element.remove()
  }
}
