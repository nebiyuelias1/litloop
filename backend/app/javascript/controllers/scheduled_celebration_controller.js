import { Controller } from "@hotwired/stimulus"

// Opens the "it's on the calendar" sheet once, right after a read is
// scheduled, and hands off to the share-flyer dialog for the next step.
export default class extends Controller {
  connect() {
    this.dialog = this.element.querySelector("dialog")
    if (!this.dialog.open) this.dialog.showModal()
  }

  shareFlyer() {
    this.dialog.close()
    document.getElementById("share_flyer_dialog")?.showModal()
  }
}
