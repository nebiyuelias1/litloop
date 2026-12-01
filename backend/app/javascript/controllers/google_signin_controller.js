import { Controller } from "@hotwired/stimulus"

// Google Sign-In for the web, via Google Identity Services:
// https://developers.google.com/identity/gsi/web
// GIS only issues id_tokens through its own button (an unstylable iframe), so
// it is rendered transparently into the overlay target and stretched over our
// styled button: the click lands on Google's button, people see ours.
// The returned id_token is posted to the server, which validates it (JWKS
// signature, issuer, audience, expiry, nonce, verified email) before signing
// the user in.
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
  static targets = ["overlay"]
  static values = { clientId: String, nonce: String, url: String }

  disconnect() {
    this.resizeObserver?.disconnect()
  }

  async connect() {
    try {
      await loadGsi()
    } catch {
      return
    }
    if (!this.element.isConnected || !this.hasOverlayTarget) return

    google.accounts.id.initialize({
      client_id: this.clientIdValue,
      nonce: this.nonceValue,
      callback: (response) => this.onCredential(response),
      ux_mode: "popup",
    })
    this.renderButton()
    // Keep covering our button when the layout width changes.
    let lastWidth = this.element.clientWidth
    this.resizeObserver = new ResizeObserver(() => {
      if (this.element.clientWidth === lastWidth) return
      lastWidth = this.element.clientWidth
      this.renderButton()
    })
    this.resizeObserver.observe(this.element)
  }

  renderButton() {
    const overlay = this.overlayTarget
    overlay.replaceChildren()
    const inner = document.createElement("div")
    inner.style.transformOrigin = "top left"
    // Shrink-wrap Google's button so its rendered size can be measured.
    inner.style.display = "inline-block"
    inner.style.verticalAlign = "top"
    overlay.appendChild(inner)

    google.accounts.id.renderButton(inner, {
      type: "standard",
      theme: "outline",
      size: "large",
      text: "continue_with",
      shape: "rectangular",
      // GIS caps the width at 400px; stretchOver scales the rest.
      width: Math.min(400, Math.max(200, Math.round(overlay.clientWidth))),
    })
    this.stretchOver(inner)
  }

  // Scales Google's rendered button (about 40px tall, at most 400px wide) to
  // exactly cover the overlay, so every pixel of our button is clickable.
  stretchOver(inner) {
    const fit = () => {
      const width = inner.offsetWidth
      const height = inner.offsetHeight
      if (!width || !height) return false
      const scaleX = this.overlayTarget.clientWidth / width
      const scaleY = this.overlayTarget.clientHeight / height
      inner.style.transform = `scale(${scaleX}, ${scaleY})`
      return true
    }
    // The iframe sizes itself asynchronously after renderButton.
    let attempts = 0
    const retry = () => {
      if (fit() || ++attempts > 20) return
      setTimeout(retry, 100)
    }
    retry()
  }

  async onCredential(response) {
    if (!response?.credential) return

    const csrfToken = document.querySelector('meta[name="csrf-token"]')?.content
    const body = new URLSearchParams({
      id_token: response.credential,
      authenticity_token: csrfToken,
    })

    try {
      const result = await fetch(this.urlValue, {
        method: "POST",
        headers: { "content-type": "application/x-www-form-urlencoded", accept: "application/json" },
        body: body.toString(),
      }).then((r) => r.json())

      if (result.status === "ok" && result.redirect_url) {
        window.location.href = result.redirect_url
      } else {
        this.notify(result.error || "Google sign-in failed.")
      }
    } catch {
      this.notify("Network error, please try again.")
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
