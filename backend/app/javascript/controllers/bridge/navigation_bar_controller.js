import { BridgeComponent } from "@hotwired/hotwire-native-bridge"

// Tells the apps whether to show their title bar: "show", or "hide" on the
// onboarding tour (see NavigationBarComponent). Every page sends one, so a
// reused screen (refresh, pull-to-refresh) gets its bar back. Only loads in the apps.
export default class extends BridgeComponent {
  static component = "navigation-bar"
  static values = { event: { type: String, default: "show" } }

  connect() {
    super.connect()
    this.send(this.eventValue)
  }
}
