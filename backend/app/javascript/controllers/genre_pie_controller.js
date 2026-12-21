import { Controller } from "@hotwired/stimulus";

// Ties the genre pie on the club Insights tab (book_clubs/_genre_pie) to the
// list beside it: clicking a slice opens or closes its row, and the open row's
// slice is highlighted. Slices and rows are in the same order.
export default class extends Controller {
  static targets = ["slice", "row"];

  connect() {
    this.sync();
  }

  toggle(event) {
    const opened = this.rowTargets[this.sliceTargets.indexOf(event.currentTarget)];
    const open = !opened.open;
    // Browsers without exclusive <details> would leave the others open.
    this.rowTargets.forEach((row) => (row.open = open && row === opened));
    // On a phone the list is below the pie and its row can be off screen.
    if (open) opened.scrollIntoView({ block: "nearest" });
  }

  sync() {
    this.sliceTargets.forEach((slice, index) => {
      slice.toggleAttribute("data-selected", this.rowTargets[index].open);
    });
  }
}
