import { Controller } from "@hotwired/stimulus"

// Live "n / max" under a text field. The field's maxlength does the limiting;
// this only shows how much room is left, and turns oxblood near the end.
export default class extends Controller {
  static targets = ["input", "count"]
  static values = { max: Number }

  connect() {
    this.update()
  }

  update() {
    // Count a line break once, as the server does (browsers submit it as \r\n).
    const length = this.inputTarget.value.length
    this.countTarget.textContent = `${length} / ${this.maxValue}`
    this.countTarget.classList.toggle("text-accent", length >= this.maxValue * 0.9)
  }
}
