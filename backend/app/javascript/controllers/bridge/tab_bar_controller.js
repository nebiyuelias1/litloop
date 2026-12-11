import { BridgeComponent } from "@hotwired/hotwire-native-bridge"

// Tells the apps whether to show their tab bar: "show", "hide" or
// "hide-when-pushed" (see TabBarComponent). Only loads in the apps.
//
// Also names the tabs, in the page's language ({ home: "Home", ... }). The
// apps have no translations of their own: they label their tab bar with what
// Rails renders, so a language change reaches it with the page.
export default class extends BridgeComponent {
  static component = "tab-bar"
  static values = {
    event: { type: String, default: "hide" },
    titles: Object
  }

  connect() {
    super.connect()
    this.send(this.eventValue, { titles: this.titlesValue })
  }
}
