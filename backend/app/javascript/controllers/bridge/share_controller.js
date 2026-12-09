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

// Like sendNativeShare, but waits for the app to say whether the share sheet actually opened.
// Resolves to "shared", "failed" (the app reported an error or never answered) or
// "unsupported" (not running in an app that supports the share component).
export function requestNativeShare(event, data = {}, { timeout = 15000 } = {}) {
  if (!supportsNativeShare()) return Promise.resolve("unsupported")

  return new Promise((resolve) => {
    let messageId = null
    let timer = null
    let settled = false
    const finish = (status) => {
      if (settled) return
      settled = true
      clearTimeout(timer)
      if (messageId !== null) window.HotwireNative.web.removeCallbackFor(messageId)
      resolve(status)
    }

    messageId = window.HotwireNative.web.send({
      component: "share",
      event,
      data: {
        ...data,
        metadata: { url: window.location.href },
      },
      callback: (message) => finish(message?.data?.status === "shared" ? "shared" : "failed"),
    })

    if (messageId === null) {
      finish("unsupported")
    } else {
      timer = setTimeout(() => finish("failed"), timeout)
    }
  })
}

export default class extends BridgeComponent {
  static component = "share"
}
