import { Controller } from "@hotwired/stimulus";

// Swaps a server-rendered English country name for the page language's name
// (e.g. "Ethiopia" -> "ኢትዮጵያ" on an Amharic page) using Intl.DisplayNames.
// Leaves the English name in place where the browser can't translate it.
export default class extends Controller {
  static values = { code: String };

  connect() {
    const name = regionName(this.codeValue);
    if (name) this.element.textContent = name;
  }
}

const cache = new Map();

export function regionName(code, lang = document.documentElement.lang) {
  if (!code || typeof Intl === "undefined" || !Intl.DisplayNames) return null;

  try {
    if (!cache.has(lang)) {
      cache.set(lang, new Intl.DisplayNames([lang, "en"], { type: "region", fallback: "none" }));
    }
    return cache.get(lang).of(code) || null;
  } catch {
    return null;
  }
}
