import { Controller } from "@hotwired/stimulus"

// Google Sign-In for the web, via Google Identity Services:
// https://developers.google.com/identity/gsi/web
// Renders Google's official button directly (GIS blocks clicks on opacity: 0
// cross-origin iframes as clickjacking protection). The returned id_token is
// posted to the server, which validates it (JWKS signature, issuer, audience,
// expiry, nonce, verified email) before signing the user in.
const GSI_SRC = "https://accounts.google.com/gsi/client"
let gsiLoaded

function loadGsi() {
  gsiLoaded ||= new Promise((resolve, reject) => {
    if (window.google?.accounts?.id) return resolve()
    const script = document.createElement("script")
    script.src = GSI_SRC
    script.async = true
    script.onload = () => resolve()
    script.onerror = () => {
      gsiLoaded = null
      reject(new Error("Could not load Google Identity Services"))
    }
    document.head.appendChild(script)
  })
  return gsiLoaded
}

export default class extends Controller {
  static targets = ["button", "fallback"]
  static values = {
    clientId: String,
    nonce: String,
    url: String,
    locale: { type: String, default: "" },
    failedMessage: { type: String, default: "Google sign-in failed." },
    sessionExpiredMessage: { type: String, default: "Your session expired. Reloading…" },
    networkErrorMessage: { type: String, default: "Network error, please try again." },
  }

  disconnect() {
    this.resizeObserver?.disconnect()
  }

  async connect() {
    try {
      await loadGsi()
    } catch {
      // Blocked or offline: show the fallback button so tapping it explains
      // the failure instead of leaving an empty slot.
      if (this.element.isConnected && this.hasButtonTarget && this.hasFallbackTarget) {
        this.buttonTarget.replaceChildren(this.fallbackTarget.content.cloneNode(true))
      }
      return
    }
    if (!this.element.isConnected || !this.hasButtonTarget) return

    google.accounts.id.initialize({
      client_id: this.clientIdValue,
      nonce: this.nonceValue,
      callback: (credentialResponse) => this.onCredential(credentialResponse),
      ux_mode: "popup",
    })
    this.renderButton()
    // Keep the button sized to the container when the viewport width changes.
    let lastWidth = this.targetButtonWidth()
    this.resizeObserver = new ResizeObserver(() => {
      const nextWidth = this.targetButtonWidth()
      if (nextWidth === lastWidth) return
      lastWidth = nextWidth
      this.renderButton()
    })
    this.resizeObserver.observe(this.element)
  }

  notifyUnavailable() {
    this.notify(this.failedMessageValue)
  }

  targetButtonWidth() {
    // GIS accepts widths between 200px and 400px.
    return Math.min(400, Math.max(200, Math.round(this.element.clientWidth)))
  }

  renderButton() {
    const container = this.buttonTarget
    container.replaceChildren()

    const options = {
      type: "standard",
      theme: "outline",
      size: "large",
      text: "continue_with",
      shape: "rectangular",
      logo_alignment: "center",
      width: this.targetButtonWidth(),
    }
    if (this.localeValue) options.locale = this.localeValue

    google.accounts.id.renderButton(container, options)
  }

  async onCredential(credentialResponse) {
    if (!credentialResponse?.credential) return

    const csrfToken = document.querySelector('meta[name="csrf-token"]')?.content
    const body = new URLSearchParams({
      id_token: credentialResponse.credential,
      authenticity_token: csrfToken,
    })

    let response
    try {
      response = await fetch(this.urlValue, {
        method: "POST",
        headers: { "content-type": "application/x-www-form-urlencoded", accept: "application/json" },
        body: body.toString(),
      })
    } catch {
      this.notify(this.networkErrorMessageValue)
      return
    }

    // A stale page (e.g. restored from cache after the session reset) carries
    // an outdated CSRF token and nonce; Rails answers 422. Reload for fresh ones.
    if (response.status === 422) {
      this.notify(this.sessionExpiredMessageValue)
      setTimeout(() => window.location.reload(), 1500)
      return
    }

    const isJson = (response.headers.get("content-type") || "").includes("application/json")
    const result = isJson ? await response.json().catch(() => ({})) : {}

    if (response.ok && result.status === "ok" && result.redirect_url) {
      window.location.href = result.redirect_url
    } else {
      this.notify(result.error || this.failedMessageValue)
    }
  }

  notify(text, type = "error") {
    if (window.toast) {
      window.toast(text, { type })
    } else {
      alert(text)
    }
  }
}
