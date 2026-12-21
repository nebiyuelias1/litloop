import { Controller } from "@hotwired/stimulus";

// Search-as-you-type for the meetup location. Picking a suggestion fills the
// visible field with the place name and stores its Google place ID and address
// in hidden fields. Typing anything else turns it back into a plain location
// (e.g. "My place" or "Zoom"), so a pick is never required.
export default class extends Controller {
  static targets = ["input", "placeId", "address", "results", "selected"];
  static values = { url: String, emptyText: String };

  connect() {
    this.timeout = null;
    this.abortController = null;
    this.selectedName = this.placeIdTarget.value ? this.inputTarget.value : null;
    this.boundDocumentClick = (event) => {
      if (!this.element.contains(event.target)) this.hideResults();
    };
    document.addEventListener("click", this.boundDocumentClick);
    this.renderSelected();
  }

  disconnect() {
    clearTimeout(this.timeout);
    this.abortController?.abort();
    document.removeEventListener("click", this.boundDocumentClick);
  }

  search() {
    const query = this.inputTarget.value.trim();

    if (this.selectedName !== null && this.inputTarget.value !== this.selectedName) {
      this.clearSelection();
    }

    clearTimeout(this.timeout);
    if (query.length < 3 || this.selectedName !== null) {
      this.hideResults();
      return;
    }

    this.timeout = setTimeout(() => this.fetchResults(query), 350);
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

  async fetchResults(query) {
    this.abortController?.abort();
    this.abortController = new AbortController();

    try {
      const url = `${this.urlValue}?query=${encodeURIComponent(query)}`;
      const response = await fetch(url, {
        headers: { Accept: "application/json" },
        signal: this.abortController.signal,
      });
      if (!response.ok) return this.hideResults();

      const places = await response.json();
      // Drop results that arrive after the host moved on.
      if (this.inputTarget.value.trim() !== query || this.selectedName !== null) return;
      this.renderResults(places);
    } catch (error) {
      if (error.name !== "AbortError") this.hideResults();
    }
  }

  renderResults(places) {
    this.resultsTarget.replaceChildren();

    if (places.length === 0) {
      const empty = document.createElement("p");
      empty.className = "p-3 text-sm text-content-muted text-center";
      empty.textContent = this.emptyTextValue;
      this.resultsTarget.appendChild(empty);
    }

    places.forEach((place) => {
      const button = document.createElement("button");
      button.type = "button";
      button.className =
        "flex w-full flex-col items-start gap-0.5 px-3 py-2.5 text-left border-b border-border last:border-b-0 hover:bg-background focus:bg-background focus:outline-none cursor-pointer";

      const name = document.createElement("span");
      name.className = "w-full truncate text-sm font-semibold text-content";
      name.textContent = place.name;
      button.appendChild(name);

      if (place.address) {
        const address = document.createElement("span");
        address.className = "w-full truncate text-xs text-content-muted";
        address.textContent = place.address;
        button.appendChild(address);
      }

      button.addEventListener("click", () => this.select(place));
      button.addEventListener("keydown", (event) => this.resultKeydown(event));
      this.resultsTarget.appendChild(button);
    });

    this.resultsTarget.classList.remove("hidden");
    revealBelowFold(this.resultsTarget);
  }

  select(place) {
    this.inputTarget.value = place.name;
    this.placeIdTarget.value = place.place_id;
    this.addressTarget.value = place.address || "";
    this.selectedName = place.name;
    this.hideResults();
    this.renderSelected();
    this.inputTarget.focus();
  }

  clearSelection() {
    this.placeIdTarget.value = "";
    this.addressTarget.value = "";
    this.selectedName = null;
    this.renderSelected();
  }

  // Shows the picked place's address under the field so the host can tell
  // apart two branches of the same café.
  renderSelected() {
    if (!this.hasSelectedTarget) return;

    const address = this.placeIdTarget.value ? this.addressTarget.value : "";
    this.selectedTarget.textContent = address;
    this.selectedTarget.classList.toggle("hidden", !address);
  }

  hideResults() {
    this.resultsTarget.classList.add("hidden");
  }
}

// The list opens under the field; near the bottom of the screen (or above a
// phone keyboard) it would open out of sight. Scroll just enough to show it.
function revealBelowFold(element) {
  const reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  element.scrollIntoView({ block: "nearest", behavior: reducedMotion ? "auto" : "smooth" });
}
