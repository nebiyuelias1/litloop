import { Controller } from "@hotwired/stimulus"

// Settings profile photo: previews the picked file over the current avatar
// before it is saved, and turns away the wrong type or size up front (the
// server checks the same, this just saves a wasted upload).
export default class extends Controller {
  static targets = ["input", "preview", "label", "error", "remove"]
  static values = { maxBytes: Number, types: String, typeError: String, sizeError: String }

  disconnect() {
    this.revoke()
  }

  pick() {
    const file = this.inputTarget.files[0]
    this.revoke()
    if (!file) return this.reset()

    const types = this.typesValue.split(",")
    if (!types.includes(file.type)) return this.reject(this.typeErrorValue)
    if (file.size > this.maxBytesValue) return this.reject(this.sizeErrorValue)

    this.url = URL.createObjectURL(file)
    this.previewTarget.src = this.url
    this.previewTarget.classList.remove("hidden")
    this.showError(null)
    this.labelTarget.dataset.originalLabel ??= this.labelTarget.textContent
    this.labelTarget.textContent = this.labelTarget.dataset.pickedLabel
    // Removing makes no sense while a new photo waits to be saved.
    if (this.hasRemoveTarget) this.removeTarget.hidden = true
  }

  reject(message) {
    this.inputTarget.value = ""
    this.reset()
    this.showError(message)
  }

  reset() {
    this.previewTarget.classList.add("hidden")
    this.previewTarget.removeAttribute("src")
    if (this.labelTarget.dataset.originalLabel) this.labelTarget.textContent = this.labelTarget.dataset.originalLabel
    if (this.hasRemoveTarget) this.removeTarget.hidden = false
  }

  showError(message) {
    this.errorTarget.textContent = message || ""
    this.errorTarget.classList.toggle("hidden", !message)
  }

  revoke() {
    if (this.url) URL.revokeObjectURL(this.url)
    this.url = null
  }
}
