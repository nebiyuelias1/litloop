import { Controller } from "@hotwired/stimulus";

// Year graph of club meetups. Days with meetups are buttons; choosing one lists
// that day's meetups under the graph. On narrow screens the graph scrolls
// sideways, so it opens scrolled to the chosen day (or to the end of the year).
export default class extends Controller {
  static targets = ["day", "agenda", "scroller"];
  static values = { selected: String };

  connect() {
    this.show(this.selectedValue);
    this.reveal(this.selectedValue);
  }

  reveal(date) {
    if (!this.hasScrollerTarget) return;

    const scroller = this.scrollerTarget;
    const day = this.dayTargets.find((target) => target.dataset.date === date);
    scroller.scrollLeft = day
      ? day.offsetLeft - scroller.clientWidth / 2
      : scroller.scrollWidth;
  }

  select(event) {
    this.show(event.currentTarget.dataset.date);
  }

  show(date) {
    this.dayTargets.forEach((day) => {
      day.setAttribute("aria-pressed", day.dataset.date === date ? "true" : "false");
    });
    this.agendaTargets.forEach((agenda) => {
      agenda.hidden = agenda.dataset.date !== date;
    });
  }
}
