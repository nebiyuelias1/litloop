import { Controller } from "@hotwired/stimulus"

// Catalogue search-as-you-type. Results load into a turbo-frame dropdown that
// closes on Escape, a click outside, or tabbing away; reopens when the field
// is focused or clicked again; and supports ArrowUp/ArrowDown between the
// input and the results.
export default class extends Controller {
  static targets = ["input", "results", "spinner"]
  static values = { errorMessage: String }

  connect() {
    this.onFrameLoad = () => {
      this.toggleSpinner(false)
      // A request can't be cancelled once sent, so a slow response may land
      // after the query was cleared: drop it rather than keep stale results.
      if (!this.queryIsSearchable) {
        this.clearResults()
        return
      }
      // Only pop the panel if the user is still in the search component.
      if (this.element.contains(document.activeElement)) this.open()
    }

    // A network failure fires fetch-request-error; an HTTP error (500) renders
    // no matching frame and fires frame-missing instead. Either way, stop the
    // spinner and show a readable error rather than Turbo's "Content missing".
    this.onRequestFailed = (event) => {
      if (event.type === "turbo:frame-missing") event.preventDefault()
      this.toggleSpinner(false)
      this.showError()
    }

    this.resultsTarget.addEventListener("turbo:frame-load", this.onFrameLoad)
    this.resultsTarget.addEventListener("turbo:fetch-request-error", this.onRequestFailed)
    this.resultsTarget.addEventListener("turbo:frame-missing", this.onRequestFailed)
  }

  disconnect() {
    clearTimeout(this.timeout)
    this.resultsTarget.removeEventListener("turbo:frame-load", this.onFrameLoad)
    this.resultsTarget.removeEventListener("turbo:fetch-request-error", this.onRequestFailed)
    this.resultsTarget.removeEventListener("turbo:frame-missing", this.onRequestFailed)
  }

  perform() {
    clearTimeout(this.timeout)
    this.timeout = setTimeout(() => this.search(), 300)
  }

  search() {
    if (!this.queryIsSearchable) {
      this.clearResults()
      return
    }

    this.toggleSpinner(true)
    this.resultsTarget.src = `/books/search?query=${encodeURIComponent(this.query)}`
  }

  open() {
    if (this.suppressOpen || !this.queryIsSearchable || !this.hasResults) return
    this.resultsTarget.hidden = false
  }

  close() {
    this.resultsTarget.hidden = true
  }

  closeOnOutsideClick(event) {
    if (!this.element.contains(event.target)) this.close()
  }

  // Tabbing past the last result (or Shift+Tab out of the field) closes the
  // panel. relatedTarget is null when a click lands on a non-focusable spot,
  // which closeOnOutsideClick already covers, so ignore that case here.
  closeOnFocusOut(event) {
    const next = event.relatedTarget
    if (next && !this.element.contains(next)) this.close()
  }

  closeAndFocus(event) {
    if (this.resultsTarget.hidden) return
    // Without this, Escape in a type="search" field also clears the query.
    event.preventDefault()
    this.close()
    // focus() fires focus->search#open synchronously; don't let it reopen.
    this.suppressOpen = true
    this.inputTarget.focus()
    this.suppressOpen = false
  }

  focusFirstResult() {
    this.open()
    if (!this.resultsTarget.hidden) this.items[0]?.focus()
  }

  navigate(event) {
    if (event.key !== "ArrowDown" && event.key !== "ArrowUp") return
    event.preventDefault()

    const items = this.items
    const index = items.indexOf(document.activeElement)
    const next = event.key === "ArrowDown" ? index + 1 : index - 1

    if (next < 0) this.inputTarget.focus()
    else items[Math.min(next, items.length - 1)]?.focus()
  }

  clearResults() {
    this.resultsTarget.removeAttribute("src")
    this.resultsTarget.innerHTML = ""
    this.toggleSpinner(false)
    this.close()
  }

  showError() {
    const panel = document.createElement("div")
    panel.className = "rounded-box border border-border bg-surface px-3 py-6 text-center text-sm text-content-subtle shadow-xl"
    panel.setAttribute("role", "alert")
    panel.textContent = this.errorMessageValue
    this.resultsTarget.replaceChildren(panel)
    if (this.element.contains(document.activeElement)) this.open()
  }

  toggleSpinner(visible) {
    this.spinnerTarget.hidden = !visible
  }

  get query() {
    return this.inputTarget.value.trim()
  }

  get queryIsSearchable() {
    return this.query.length >= 2
  }

  get items() {
    return Array.from(this.resultsTarget.querySelectorAll("[data-search-result]"))
  }

  get hasResults() {
    return this.resultsTarget.innerHTML.trim().length > 0
  }
}
