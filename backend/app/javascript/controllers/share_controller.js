import { Controller } from "@hotwired/stimulus";
import { sendNativeShare } from "controllers/bridge/share_controller";

export default class extends Controller {
  static targets = ["label"];
  static values = {
    url: String,
    title: String,
    text: String,
  };

  async share() {
    const url = this.resolvedUrl;
    const shareData = { url };
    if (this.hasTitleValue && this.titleValue) {
      shareData.title = this.titleValue;
    }
    if (this.hasTextValue && this.textValue) {
      shareData.text = this.textValue;
    }

    if (sendNativeShare("link", shareData)) {
      return;
    }

    if (navigator.share) {
      try {
        await navigator.share(shareData);
        this.notify("Shared");
        return;
      } catch (error) {
        if (error?.name === "AbortError") return;
      }
    }

    try {
      await navigator.clipboard.writeText(url);
      this.notify("Link copied");
    } catch (error) {
      this.notify("Copy failed", "error");
    }
  }

  get resolvedUrl() {
    return new URL(this.urlValue || window.location.href, window.location.origin).href;
  }

  notify(text, type = "success") {
    if (window.toast) {
      window.toast(text, { type });
      return;
    }

    if (!this.hasLabelTarget) return;

    const original = this.labelTarget.textContent;
    this.labelTarget.textContent = text;
    clearTimeout(this.flashTimeout);
    this.flashTimeout = setTimeout(() => {
      this.labelTarget.textContent = original;
    }, 2000);
  }
}
