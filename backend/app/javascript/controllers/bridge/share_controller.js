import { BridgeComponent } from "@hotwired/hotwire-native-bridge"

// Native share sheet bridge (see ShareComponent on Android and iOS):
//   "link"   opens the device share sheet for a URL ({ url, title, text? })
//   "image"  opens the device share sheet for a PNG ({ image, filename, title?, text? })
export function supportsNativeShare() {
  return Boolean(window.HotwireNative?.web?.supportsComponent("share"))
}

export function sendNativeShare(event, data = {}) {
  if (!supportsNativeShare()) return false

  const messageId = window.HotwireNative.web.send({
    component: "share",
    event,
    data: {
      ...data,
      metadata: { url: window.location.href },
    },
  })

  return messageId !== null
}

export default class extends BridgeComponent {
  static component = "share"
}
