import { Controller } from "@hotwired/stimulus"

// Submits the form it is attached to as soon as one of its fields changes, so
// a <select> filter doesn't need a separate "Apply" button.
export default class extends Controller {
  submit() {
    this.element.requestSubmit()
  }
}
