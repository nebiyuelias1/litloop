import { Controller } from "@hotwired/stimulus";

// Year graph of club meetups. Days with meetups are buttons; choosing one lists
// that day's meetups under the graph. On narrow screens the graph scrolls
// sideways, so it opens scrolled to the chosen day (or to the end of the year).
export default class extends Controller {
  static targets = ["day", "agenda", "scroller"];
  static values = { selected: String };

  connect() {
    this.show(this.selectedValue);
    if (!this.hasScrollerTarget) return;

    // A calendar in a hidden tab has no width yet; scroll once it is shown.
    this.observer = new ResizeObserver(() => {
      if (this.scrollerTarget.clientWidth === 0) return;
      this.reveal(this.selectedValue);
      this.observer.disconnect();
    });
    this.observer.observe(this.scrollerTarget);
  }

  disconnect() {
    this.observer?.disconnect();
  }

  reveal(date) {
    const scroller = this.scrollerTarget;
    const day = this.dayTargets.find((target) => target.dataset.date === date);
    if (!day) {
      scroller.scrollLeft = scroller.scrollWidth;
      return;
    }
    // Position within the scroller, whatever it sits inside.
    const offset = day.getBoundingClientRect().left - scroller.getBoundingClientRect().left + scroller.scrollLeft;
    scroller.scrollLeft = offset - scroller.clientWidth / 2;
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
