import { Controller } from "@hotwired/stimulus";
import { downloadCanvas, shareCanvas, shareOrCopyUrl } from "controllers/share_image";

// The club Wrapped summary as a 1080x1920 story image, to save or share.
// Colors are the brand tokens read from the page, so the image matches it.
const W = 1080;
const H = 1920;

export default class extends Controller {
  static values = {
    club: String,
    kicker: String,
    rows: Array, // [[value, label], ...]
    url: String,
    title: String,
    filename: String,
    failed: String,
    copied: String,
  };

  async download() {
    try {
      downloadCanvas(await this.draw(), this.filenameValue);
    } catch (error) {
      console.error("Failed to draw the Wrapped image:", error);
      this.notify(this.failedValue, "error");
    }
  }

  async share() {
    try {
      await shareCanvas(await this.draw(), this.filenameValue, { title: this.titleValue, text: this.urlValue });
    } catch (error) {
      console.error("Failed to share the Wrapped image:", error);
      await this.shareLink();
    }
  }

  async shareLink() {
    try {
      if ((await shareOrCopyUrl(this.urlValue, this.titleValue)) === "copied") this.notify(this.copiedValue);
    } catch (error) {
      console.error("Failed to share the Wrapped link:", error);
      this.notify(this.failedValue, "error");
    }
  }

  async draw() {
    await document.fonts?.ready;
    const css = getComputedStyle(document.documentElement);
    const color = (name, fallback) => css.getPropertyValue(name).trim() || fallback;
    const ink = color("--color-background", "#f6f1e7");
    const ground = color("--color-content", "#282219");
    const accent = color("--color-accent", "#8c3130");
    const font = getComputedStyle(document.body).fontFamily || "sans-serif";

    const canvas = document.createElement("canvas");
    canvas.width = W;
    canvas.height = H;
    const ctx = canvas.getContext("2d");

    ctx.fillStyle = ground;
    ctx.fillRect(0, 0, W, H);
    ctx.fillStyle = accent;
    ctx.fillRect(0, 0, W, 24);

    const x = 96;
    let y = 260;
    ctx.fillStyle = ink;
    ctx.textBaseline = "alphabetic";

    ctx.globalAlpha = 0.75;
    ctx.font = `600 40px ${font}`;
    ctx.fillText(this.kickerValue.toUpperCase(), x, y);
    ctx.globalAlpha = 1;

    y += 110;
    ctx.font = `900 96px ${font}`;
    for (const line of this.wrap(ctx, this.clubValue, W - x * 2).slice(0, 3)) {
      ctx.fillText(line, x, y);
      y += 110;
    }

    y += 80;
    const columnWidth = (W - x * 2) / 2;
    this.rowsValue.forEach(([value, label], i) => {
      const cx = x + (i % 2) * columnWidth;
      const cy = y + Math.floor(i / 2) * 260;
      ctx.font = `900 120px ${font}`;
      ctx.fillText(String(value), cx, cy + 110);
      ctx.globalAlpha = 0.8;
      ctx.font = `500 42px ${font}`;
      ctx.fillText(String(label), cx, cy + 170);
      ctx.globalAlpha = 1;
    });

    ctx.globalAlpha = 0.7;
    ctx.font = `600 40px ${font}`;
    ctx.fillText("LitLoop", x, H - 120);
    ctx.globalAlpha = 1;

    return canvas;
  }

  wrap(ctx, text, width) {
    const words = String(text).split(/\s+/);
    const lines = [];
    let line = "";
    for (const word of words) {
      const candidate = line ? `${line} ${word}` : word;
      if (ctx.measureText(candidate).width > width && line) {
        lines.push(line);
        line = word;
      } else {
        line = candidate;
      }
    }
    if (line) lines.push(line);
    return lines;
  }

  notify(text, type = "success") {
    if (window.toast) window.toast(text, { type });
  }
}
