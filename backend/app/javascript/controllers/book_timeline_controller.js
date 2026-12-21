import { Controller } from "@hotwired/stimulus";

// Names the tapped book on the Insights timeline (book_clubs/_book_timeline).
// Tapping it again clears the choice.
export default class extends Controller {
  static targets = ["book", "hint", "title", "author"];

  select({ currentTarget }) {
    const chosen = currentTarget.getAttribute("aria-pressed") === "true" ? null : currentTarget;
    this.bookTargets.forEach((book) => book.setAttribute("aria-pressed", String(book === chosen)));

    this.titleTarget.textContent = chosen?.dataset.title ?? "";
    this.authorTarget.textContent = chosen?.dataset.author ?? "";
    this.titleTarget.hidden = this.authorTarget.hidden = !chosen;
    this.hintTarget.hidden = Boolean(chosen);
  }
}
