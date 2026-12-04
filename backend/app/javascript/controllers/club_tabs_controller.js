import { Controller } from "@hotwired/stimulus";

// Client-side tab switcher for the club detail page.
// Tabs are buttons with role="tab" carrying data-tab; panels are siblings with
// data-tab and the [hidden] attribute for the inactive ones. The active tab is
// marked with aria-selected="true" so Tailwind's aria-selected variant styles it.
// Arrow keys, Home and End move between tabs (roving tabindex), per the ARIA
// tabs pattern; used by the club page and member profiles. With a urlParam
// value (e.g. "tab"), the open tab is mirrored into the query string so a
// refresh, Back, or a shared link reopens it.
export default class extends Controller {
  static targets = ["tab", "panel"];
  static values = {
    active: { type: String, default: "" },
    urlParam: { type: String, default: "" },
  };

  connect() {
    const initial =
      this.activeValue ||
      this.tabTargets.find((tab) => tab.getAttribute("aria-selected") === "true")
        ?.dataset.tab ||
      this.tabTargets[0]?.dataset.tab;

    if (initial) this.show(initial);
  }

  select(event) {
    event.preventDefault();
    this.show(event.currentTarget.dataset.tab);
    this.remember(event.currentTarget.dataset.tab);
  }

  remember(name) {
    if (!this.urlParamValue || !name) return;

    const url = new URL(window.location.href);
    url.searchParams.set(this.urlParamValue, name);
    window.history.replaceState(window.history.state, "", url);
  }

  keydown(event) {
    const tabs = this.tabTargets;
    const current = tabs.indexOf(event.currentTarget);
    const next = {
      ArrowRight: (current + 1) % tabs.length,
      ArrowLeft: (current - 1 + tabs.length) % tabs.length,
      Home: 0,
      End: tabs.length - 1,
    }[event.key];
    if (next === undefined) return;

    event.preventDefault();
    this.show(tabs[next].dataset.tab);
    this.remember(tabs[next].dataset.tab);
    tabs[next].focus();
  }

  show(name) {
    if (!name) return;

    this.tabTargets.forEach((tab) => {
      const selected = tab.dataset.tab === name;
      tab.setAttribute("aria-selected", selected ? "true" : "false");
      tab.setAttribute("tabindex", selected ? "0" : "-1");
    });

    this.panelTargets.forEach((panel) => {
      panel.hidden = panel.dataset.tab !== name;
    });
  }
}
