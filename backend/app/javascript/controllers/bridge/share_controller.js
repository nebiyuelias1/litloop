import { BridgeComponent } from "@hotwired/hotwire-native-bridge"

// Native share sheet & image save bridge (see ShareComponent on Android and iOS):
//   "link"   opens the device share sheet for a URL ({ url, title, text? })
//   "image"  opens the device share sheet for a PNG ({ image, filename, title?, text? })
//   "save"   saves a PNG directly to the device gallery/Photos ({ image, filename, title?, text? })
export function isHotwireNativeApp() {
  return document.documentElement.hasAttribute("data-hotwire-native")
}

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

// Like sendNativeShare, but waits for the app to say whether the action succeeded.
// Resolves to "shared", "saved", "failed" (the app reported an error or never answered), or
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
      callback: (message) => {
        const status = message?.data?.status
        finish(status === "shared" || status === "saved" ? status : "failed")
      },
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
