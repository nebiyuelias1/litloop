import { Controller } from "@hotwired/stimulus";

export default class extends Controller {
  static targets = ["input", "hidden", "results"];
  static values = { url: String, emptyText: { type: String, default: "No books found." } };

  connect() {
    this.timeout = null;
    this.lastSelectedTitle = this.inputTarget.value;

    // Close dropdown when clicking outside
    this.boundDocumentClick = (e) => {
      if (!this.element.contains(e.target)) {
        this.hideResults();
      }
    };
    document.addEventListener("click", this.boundDocumentClick);
  }

  disconnect() {
    document.removeEventListener("click", this.boundDocumentClick);
  }
  performSearch(event) {
    clearTimeout(this.timeout);
    const query = this.inputTarget.value.trim();

    // If user types something different from what was selected, clear the hidden ID
    if (event.type === "keyup" && query !== this.lastSelectedTitle) {
      this.hiddenTarget.value = "";
      this.lastSelectedTitle = "";
    }

    // The field already shows the picked book (e.g. focus coming back after a
    // pick): nothing to search for until the host types something else.
    if (query.length < 2 || (this.hiddenTarget.value && query === this.lastSelectedTitle)) {
      this.hideResults();
      return;
    }

    this.timeout = setTimeout(() => {
      this.fetchResults(query);
    }, 300);
  }

  fetchResults(query) {
    const url = `${this.urlValue}?query=${encodeURIComponent(query)}`;

    fetch(url, {
      headers: {
        Accept: "application/json",
      },
    })
      .then((response) => response.json())
      .then((data) => {
        this.renderResults(data);
      });
  }

  // Built with textContent, never innerHTML: titles and authors come from
  // Google Books and members, so they're untrusted text.
  renderResults(books) {
    this.resultsTarget.replaceChildren();

    if (books.length === 0) {
      const empty = document.createElement("p");
      empty.className = "p-3 text-sm text-content-muted text-center";
      empty.textContent = this.emptyTextValue;
      this.resultsTarget.appendChild(empty);
    }

    books.forEach((book) => {
      const button = document.createElement("button");
      button.type = "button";
      button.className =
        "flex w-full items-center gap-3 px-3 py-2.5 text-left border-b border-border last:border-b-0 hover:bg-background focus:bg-background focus:outline-none cursor-pointer";

      if (book.cover_url) {
        const cover = document.createElement("img");
        cover.src = book.cover_url;
        cover.alt = "";
        cover.className = "w-8 h-12 object-cover rounded border border-border shrink-0";
        button.appendChild(cover);
      } else {
        const blank = document.createElement("span");
        blank.className = "w-8 h-12 rounded border border-border bg-background shrink-0";
        blank.setAttribute("aria-hidden", "true");
        button.appendChild(blank);
      }

      const text = document.createElement("span");
      text.className = "flex-1 min-w-0";
      const title = document.createElement("span");
      title.className = "block truncate text-sm font-semibold text-content";
      title.textContent = book.title;
      text.appendChild(title);
      if (book.author) {
        const author = document.createElement("span");
        author.className = "block truncate text-xs text-content-muted";
        author.textContent = book.author;
        text.appendChild(author);
      }
      button.appendChild(text);

      button.addEventListener("click", () => {
        if (book.persisted) {
          this.selectBook(book.id, book.title);
        } else {
          this.saveAndSelectBook(book);
        }
      });
      button.addEventListener("keydown", (event) => this.resultKeydown(event));
      this.resultsTarget.appendChild(button);
    });

    this.showResults();
  }

  keydown(event) {
    if (event.key === "Escape") {
      this.hideResults();
    } else if (event.key === "ArrowDown" && !this.resultsTarget.classList.contains("hidden")) {
      event.preventDefault();
      this.resultsTarget.querySelector("button")?.focus();
    }
  }

  resultKeydown(event) {
    const buttons = [...this.resultsTarget.querySelectorAll("button")];
    const index = buttons.indexOf(event.currentTarget);

    if (event.key === "ArrowDown") {
      event.preventDefault();
      buttons[index + 1]?.focus();
    } else if (event.key === "ArrowUp") {
      event.preventDefault();
      (buttons[index - 1] || this.inputTarget).focus();
    } else if (event.key === "Escape") {
      this.hideResults();
      this.inputTarget.focus();
    }
  }

  async saveAndSelectBook(bookData) {
    this.inputTarget.value = `Saving "${bookData.title}"...`;
    this.hideResults();

    const csrfToken = document.querySelector('meta[name="csrf-token"]').content;

    try {
      const response = await fetch("/books", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "X-CSRF-Token": csrfToken,
          Accept: "application/json",
        },
        body: JSON.stringify({ book: bookData.attributes }),
      });

      if (response.ok) {
        const savedBook = await response.json();
        this.selectBook(savedBook.id, savedBook.title);
      } else {
        console.error("Failed to save book");
        this.inputTarget.value = "";
      }
    } catch (error) {
      console.error("Error saving book:", error);
      this.inputTarget.value = "";
    }
  }

  selectBook(id, title) {
    this.hiddenTarget.value = id;
    this.inputTarget.value = title;
    this.lastSelectedTitle = title;
    this.hideResults();

    // The picked title now fills the field; focus returns there so the
    // keyboard path continues from where the search started.
    this.inputTarget.focus();
  }

  // Scroll just enough to show the list when it opens below the fold.
  showResults() {
    this.resultsTarget.classList.remove("hidden");
    const reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    this.resultsTarget.scrollIntoView({ block: "nearest", behavior: reducedMotion ? "auto" : "smooth" });
  }

  hideResults() {
    this.resultsTarget.classList.add("hidden");
  }
}
