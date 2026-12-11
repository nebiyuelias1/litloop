import { Controller } from "@hotwired/stimulus"

// Settings profile photo. A picked file opens the crop editor (photo-crop
// outlet) to frame the square the avatar shows; the framed preview then
// stands over the current avatar until the profile is saved. A saved photo
// can be reframed the same way, without uploading it again.
//
// The frame travels in the crop fields, which stay disabled (so aren't sent)
// until something is framed: saving only the name keeps the saved frame.
//
// It turns away the wrong type or size up front too (the server checks the
// same; this just saves a wasted upload).
export default class extends Controller {
  static targets = ["input", "preview", "previewImage", "label", "hint", "error", "remove", "adjust", "cropField"]
  static values = {
    maxBytes: Number, types: String, typeError: String, sizeError: String,
    // The saved photo, whole, and its frame; empty without an uploaded photo.
    savedSrc: String, savedCrop: Object
  }
  static outlets = ["photo-crop"]

  disconnect() {
    this.revoke()
  }

  // Reframing needs the editor, so the button waits for it.
  photoCropOutletConnected() {
    if (!this.url && !this.crop) this.reset()
  }

  async pick() {
    const file = this.inputTarget.files[0]
    this.revoke()
    this.crop = null
    if (!file) return this.reset()

    const types = this.typesValue.split(",")
    if (!types.includes(file.type)) return this.reject(this.typeErrorValue)
    if (file.size > this.maxBytesValue) return this.reject(this.sizeErrorValue)

    this.showError(null)
    this.url = URL.createObjectURL(file)
    if (!this.hasPhotoCropOutlet) return this.show(null)

    const crop = await this.photoCropOutlet.edit(this.url, null)
    // Closing the editor without applying drops the picked photo.
    if (!crop) return this.discard()
    this.show(crop)
  }

  // Reframes the picked photo, or the saved one when none is picked.
  async adjust() {
    const src = this.url || this.savedSrcValue
    if (!src || !this.hasPhotoCropOutlet) return

    const current = this.crop || (this.url ? null : this.savedCropOrNull())
    const crop = await this.photoCropOutlet.edit(src, current)
    if (crop) this.show(crop, src)
  }

  // Shows the photo as framed over the avatar, and readies the frame to send.
  show(crop, src = this.url) {
    this.crop = crop
    const image = this.previewImageTarget
    image.src = src
    // The frame's square fills the preview; the rest of the photo hangs
    // outside it, clipped.
    Object.assign(image.style, crop ? {
      width: `${100 / crop.width}%`, height: `${100 / crop.height}%`,
      left: `${(-100 * crop.x) / crop.width}%`, top: `${(-100 * crop.y) / crop.height}%`
    } : { width: "100%", height: "100%", left: "0", top: "0" })
    this.previewTarget.classList.remove("hidden")

    this.cropFieldTargets.forEach((field) => {
      field.value = crop ? crop[field.dataset.key] : ""
      field.disabled = !crop
    })

    if (this.url) this.swapText(this.labelTarget, "pickedLabel")
    this.swapText(this.hintTarget, "pendingLabel")
    // Removing makes no sense while a new photo or frame waits to be saved.
    if (this.hasRemoveTarget) this.removeTarget.hidden = true
    if (this.hasAdjustTarget) this.adjustTarget.hidden = !this.hasPhotoCropOutlet
  }

  discard() {
    this.inputTarget.value = ""
    this.revoke()
    this.reset()
  }

  reject(message) {
    this.discard()
    this.showError(message)
  }

  reset() {
    this.crop = null
    this.previewTarget.classList.add("hidden")
    this.previewImageTarget.removeAttribute("src")
    this.cropFieldTargets.forEach((field) => {
      field.value = ""
      field.disabled = true
    })
    this.restoreText(this.labelTarget)
    this.restoreText(this.hintTarget)
    if (this.hasRemoveTarget) this.removeTarget.hidden = false
    if (this.hasAdjustTarget) this.adjustTarget.hidden = !(this.savedSrcValue && this.hasPhotoCropOutlet)
  }

  savedCropOrNull() {
    return Object.keys(this.savedCropValue).length ? this.savedCropValue : null
  }

  swapText(element, key) {
    element.dataset.originalLabel ??= element.textContent
    element.textContent = element.dataset[key]
  }

  restoreText(element) {
    if (element.dataset.originalLabel) element.textContent = element.dataset.originalLabel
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
