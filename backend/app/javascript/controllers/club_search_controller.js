import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// Clubs page search-as-you-type. Without JavaScript the form is a plain GET
// that reloads the page. With it, typing (debounced) or submitting refetches the
// first page of clubs as a turbo-stream and renders it in place, so the field
// keeps focus; the URL is replaced so reload and back keep the search. An
// in-flight request is aborted when a newer query starts, so a slow response
// can never overwrite fresher results.
export default class extends Controller {
  static targets = ["input", "skeleton", "status"]
  static values = { url: String, filter: String, searching: String }

  connect() {
    this.lastQuery = this.inputTarget.value.trim()
  }

  disconnect() {
    clearTimeout(this.timeout)
    this.request?.abort()
  }

  perform() {
    clearTimeout(this.timeout)
    this.timeout = setTimeout(() => this.search(), 300)
  }

  submit(event) {
    event.preventDefault()
    clearTimeout(this.timeout)
    this.search()
  }

  async search() {
    const query = this.inputTarget.value.trim()
    if (query === this.lastQuery) return
    this.lastQuery = query

    // The base path can already carry a query string (e.g. ?locale=am), so
    // build URLs with URL/searchParams rather than string concatenation.
    const pageUrl = new URL(this.urlValue, window.location.origin)
    pageUrl.searchParams.set("filter", this.filterValue)
    if (query) pageUrl.searchParams.set("q", query)
    else pageUrl.searchParams.delete("q")

    const streamUrl = new URL(pageUrl)
    streamUrl.pathname += ".turbo_stream"
    streamUrl.searchParams.set("page", "1")

    history.replaceState(history.state, "", pageUrl.pathname + pageUrl.search)
    this.syncFilterLinks(query)
    this.showLoading()

    this.request?.abort()
    const request = (this.request = new AbortController())

    try {
      const response = await fetch(streamUrl, {
        headers: { Accept: "text/vnd.turbo-stream.html", "Turbo-Frame": "book_clubs_page_1" },
        signal: request.signal,
      })
      if (!response.ok) throw new Error(`HTTP ${response.status}`)
      Turbo.renderStreamMessage(await response.text())
    } catch (error) {
      if (error.name !== "AbortError") window.location.assign(pageUrl)
    }
  }

  // Skeletons are the loading state. Dropping the old lazy next-page frame
  // stops it appending clubs from the previous query.
  showLoading() {
    this.statusTarget.textContent = this.searchingValue
    document.getElementById("book_clubs_list")?.replaceChildren()
    const placeholder = document.getElementById("pagination_placeholder")
    placeholder?.replaceChildren(this.skeletonTarget.content.cloneNode(true))
  }

  // Filter chips keep the current query when followed.
  syncFilterLinks(query) {
    this.element.querySelectorAll("[data-club-filter-link]").forEach((link) => {
      const url = new URL(link.href)
      if (query) url.searchParams.set("q", query)
      else url.searchParams.delete("q")
      link.href = url.toString()
    })
  }
}
