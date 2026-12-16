import { Controller } from "@hotwired/stimulus"

// The profile photo crop editor, on the box of shared/_dialog. The stage is
// the avatar's square: the photo is dragged (or moved with the arrow keys)
// to place it, and zoomed with a pinch, the wheel, the slider or +/-. At the
// lowest zoom the photo still fills the square, so there is never a gap.
//
// edit(src, crop) opens it on an image and resolves with the framed square
// as fractions of the photo's width and height ({ x, y, width, height }, as
// PhotoCrop keeps them), or null if the member closes it without applying.
//
// The frame is kept in the loaded image's pixels (left, top, side) and drawn
// as percentages of the stage, so the stage can be any size and reflow
// freely; only pointer and key moves need its size in screen pixels.
const MAX_ZOOM = 5
// Never zoom in past this many of the image's pixels across the frame, or
// the 256px avatar is a blur.
const MIN_SIDE = 128
const KEY_STEP = 10 // screen pixels per arrow press; Shift moves further
const ZOOM_STEP = 1.25

export default class extends Controller {
  static targets = ["stage", "image", "zoom", "zoomInButton", "zoomOutButton", "apply", "error"]

  connect() {
    this.pointers = new Map()
    this.dialog = this.element.closest("dialog")
    this.closed = () => this.finish(null)
    this.dialog.addEventListener("close", this.closed)
    // Wheel zoom has to stop the page scrolling, so it can't be passive (and a
    // data-action listener is).
    this.wheeled = (event) => this.wheel(event)
    this.stageTarget.addEventListener("wheel", this.wheeled, { passive: false })
  }

  disconnect() {
    this.dialog.removeEventListener("close", this.closed)
    this.stageTarget.removeEventListener("wheel", this.wheeled)
    this.finish(null)
  }

  edit(src, crop) {
    this.finish(null)
    this.showError(false)
    this.frame = null
    this.render()
    this.dialog.showModal()
    this.load(src).then(() => this.place(crop), () => this.showError(true))
    return new Promise((resolve) => (this.resolve = resolve))
  }

  apply() {
    if (!this.frame) return

    const { left, top, side } = this.frame
    const { width, height } = this.size
    this.finish({ x: left / width, y: top / height, width: side / width, height: side / height })
    this.dialog.close()
  }

  // --- Loading -----------------------------------------------------------

  load(src) {
    const image = this.imageTarget
    this.stageTarget.setAttribute("aria-busy", "true")
    return new Promise((resolve, reject) => {
      image.onload = () => resolve()
      image.onerror = () => reject()
      if (image.getAttribute("src") === src && image.complete && image.naturalWidth) resolve()
      else image.src = src
    }).finally(() => this.stageTarget.removeAttribute("aria-busy"))
  }

  // Puts the frame where it was saved, else on the centre at the lowest zoom.
  place(crop) {
    // Browsers report the size upright (EXIF orientation applied), as libvips
    // cuts it, so the fractions mean the same thing on both sides.
    const width = this.imageTarget.naturalWidth
    const height = this.imageTarget.naturalHeight
    this.size = { width, height }
    this.fullSide = Math.min(width, height)
    this.minSide = Math.min(this.fullSide, Math.max(this.fullSide / MAX_ZOOM, MIN_SIDE))

    this.zoomTarget.min = 1
    this.zoomTarget.max = this.fullSide / this.minSide
    this.zoomTarget.disabled = this.fullSide === this.minSide

    if (crop) {
      this.frame = {
        side: Math.min(crop.width * width, crop.height * height),
        left: crop.x * width,
        top: crop.y * height
      }
    } else {
      this.frame = { side: this.fullSide, left: (width - this.fullSide) / 2, top: (height - this.fullSide) / 2 }
    }
    this.clamp()
    this.render()
  }

  // --- Moving and zooming --------------------------------------------------

  grab(event) {
    if (!this.frame || (event.pointerType === "mouse" && event.button !== 0)) return

    this.stageTarget.setPointerCapture(event.pointerId)
    this.pointers.set(event.pointerId, { x: event.clientX, y: event.clientY })
    this.stageTarget.dataset.dragging = ""
  }

  drag(event) {
    const previous = this.pointers.get(event.pointerId)
    if (!previous) return

    const before = this.gesture()
    this.pointers.set(event.pointerId, { x: event.clientX, y: event.clientY })
    const after = this.gesture()

    // One finger (or the mouse) moves the photo; two also pinch-zoom, keeping
    // what was between them between them.
    if (after.spread && before.spread) this.zoomAt(before.x, before.y, after.spread / before.spread)
    this.moveBy(after.x - before.x, after.y - before.y)
  }

  release(event) {
    this.pointers.delete(event.pointerId)
    if (this.pointers.size === 0) delete this.stageTarget.dataset.dragging
  }

  wheel(event) {
    if (!this.frame) return

    event.preventDefault()
    // Line-mode wheels (Firefox) report rows, not pixels.
    const delta = event.deltaY * (event.deltaMode === 1 ? 16 : 1)
    const point = this.stagePoint(event.clientX, event.clientY)
    this.zoomAt(point.x, point.y, Math.exp(-delta * 0.002))
  }

  key(event) {
    if (!this.frame) return

    const step = event.shiftKey ? KEY_STEP * 4 : KEY_STEP
    const moves = { ArrowLeft: [ step, 0 ], ArrowRight: [ -step, 0 ], ArrowUp: [ 0, step ], ArrowDown: [ 0, -step ] }
    // The arrows say which way to look, so the photo slides the other way.
    if (moves[event.key]) this.moveBy(...moves[event.key])
    else if (event.key === "+" || event.key === "=") this.zoomCentre(ZOOM_STEP)
    else if (event.key === "-" || event.key === "_") this.zoomCentre(1 / ZOOM_STEP)
    else return

    event.preventDefault()
  }

  zoomIn() {
    this.zoomCentre(ZOOM_STEP)
  }

  zoomOut() {
    this.zoomCentre(1 / ZOOM_STEP)
  }

  // The slider sets the zoom outright: 1 is the whole short edge in frame.
  slide() {
    if (!this.frame) return

    const zoom = Number(this.zoomTarget.value)
    this.zoomCentre(this.frame.side / (this.fullSide / zoom))
  }

  zoomCentre(factor) {
    if (!this.frame) return

    const { width } = this.stageTarget.getBoundingClientRect()
    this.zoomAt(width / 2, width / 2, factor)
  }

  // Zooms by factor, keeping the photo still under (x, y) on the stage.
  zoomAt(x, y, factor) {
    const scale = this.scale()
    const frame = this.frame
    const pointX = frame.left + x / scale
    const pointY = frame.top + y / scale
    frame.side = Math.min(this.fullSide, Math.max(this.minSide, frame.side / factor))
    const newScale = this.scale()
    frame.left = pointX - x / newScale
    frame.top = pointY - y / newScale
    this.clamp()
    this.render()
  }

  // Moves the photo by (dx, dy) screen pixels.
  moveBy(dx, dy) {
    const scale = this.scale()
    this.frame.left -= dx / scale
    this.frame.top -= dy / scale
    this.clamp()
    this.render()
  }

  // --- Geometry ------------------------------------------------------------

  // Screen pixels per image pixel.
  scale() {
    return this.stageTarget.getBoundingClientRect().width / this.frame.side
  }

  stagePoint(clientX, clientY) {
    const rect = this.stageTarget.getBoundingClientRect()
    return { x: clientX - rect.left, y: clientY - rect.top }
  }

  // Where the pointers are, on the stage: their midpoint and, for two or more,
  // how far apart the first two are.
  gesture() {
    const points = [ ...this.pointers.values() ].map(({ x, y }) => this.stagePoint(x, y))
    const x = points.reduce((sum, p) => sum + p.x, 0) / points.length
    const y = points.reduce((sum, p) => sum + p.y, 0) / points.length
    const spread = points.length > 1 ? Math.hypot(points[0].x - points[1].x, points[0].y - points[1].y) : 0
    return { x, y, spread }
  }

  // Keeps the frame on the photo.
  clamp() {
    const frame = this.frame
    frame.side = Math.min(this.fullSide, Math.max(this.minSide, frame.side))
    frame.left = Math.min(this.size.width - frame.side, Math.max(0, frame.left))
    frame.top = Math.min(this.size.height - frame.side, Math.max(0, frame.top))
  }

  render() {
    const image = this.imageTarget
    this.applyTarget.disabled = !this.frame
    image.classList.toggle("invisible", !this.frame)
    this.zoomInButtonTarget.disabled = !this.frame || this.frame.side <= this.minSide
    this.zoomOutButtonTarget.disabled = !this.frame || this.frame.side >= this.fullSide
    if (!this.frame) return

    const { left, top, side } = this.frame
    const percent = (n) => `${(n / side) * 100}%`
    image.style.width = percent(this.size.width)
    image.style.height = percent(this.size.height)
    image.style.left = percent(-left)
    image.style.top = percent(-top)

    const zoom = this.fullSide / side
    this.zoomTarget.value = zoom
    this.zoomTarget.setAttribute("aria-valuetext", `${Math.round(zoom * 100)}%`)
  }

  // --- Ending --------------------------------------------------------------

  finish(crop) {
    const resolve = this.resolve
    this.resolve = null
    this.pointers?.clear()
    if (this.hasStageTarget) delete this.stageTarget.dataset.dragging
    resolve?.(crop)
  }

  showError(failed) {
    this.errorTarget.hidden = !failed
    if (failed) this.applyTarget.disabled = true
  }
}
