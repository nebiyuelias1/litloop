import { Controller } from "@hotwired/stimulus";
import { saveCanvas, shareCanvas, shareOrCopyUrl } from "controllers/share_image";

// The club Wrapped summary as a 1080x1920 story image, to save or share.
// Colors are the brand tokens read from the page, so the image matches it.
const W = 1080;
const H = 1920;

export default class extends Controller {
  static values = {
    club: String,
    kicker: String,
    year: String,
    rows: Array, // [[value, label], ...]
    url: String,
    title: String,
    filename: String,
    failed: String,
    copied: String,
    saved: String,
  };

  async download() {
    try {
      const result = await saveCanvas(await this.draw(), this.filenameValue, { title: this.titleValue });
      // Browsers show their own download notice.
      if (result === "saved") this.notify(this.savedValue);
    } catch (error) {
      console.error("Failed to save the Wrapped image:", error);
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
    const primary = color("--color-primary", "#134e4a");
    const gold = "#e0a73a";
    const font = getComputedStyle(document.body).fontFamily || "sans-serif";

    const canvas = document.createElement("canvas");
    canvas.width = W;
    canvas.height = H;
    const ctx = canvas.getContext("2d");

    ctx.fillStyle = ground;
    ctx.fillRect(0, 0, W, H);
    this.glow(ctx, 980, 180, 620, accent, 0.75);
    this.glow(ctx, 80, 1500, 700, primary, 0.9);
    this.glow(ctx, 900, 1750, 380, gold, 0.35);
    this.rings(ctx, 960, 260, ink);
    this.watermark(ctx, this.yearValue, font, ink);
    this.confetti(ctx, [accent, gold, ink, primary]);

    const x = 96;
    let y = 300;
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

    ctx.fillStyle = gold;
    ctx.fillRect(x, y - 40, 120, 10);
    ctx.fillStyle = ink;

    y += 60;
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

    this.logo(ctx, x, H - 190, 100);

    return canvas;
  }

  // The logo from the page (club_wrapped/show), in the current fill color.
  logo(ctx, x, y, height) {
    const svg = document.querySelector("#wrapped_logo svg");
    const scale = height / svg.viewBox.baseVal.height;
    ctx.save();
    ctx.translate(x, y);
    ctx.scale(scale, scale);
    svg.querySelectorAll("path").forEach((path) => ctx.fill(new Path2D(path.getAttribute("d")), "evenodd"));
    ctx.restore();
  }

  // ---- decoration ------------------------------------------------------------

  glow(ctx, x, y, radius, color, alpha) {
    const gradient = ctx.createRadialGradient(x, y, 0, x, y, radius);
    gradient.addColorStop(0, color);
    gradient.addColorStop(1, "transparent");
    ctx.globalAlpha = alpha;
    ctx.fillStyle = gradient;
    ctx.fillRect(x - radius, y - radius, radius * 2, radius * 2);
    ctx.globalAlpha = 1;
  }

  rings(ctx, x, y, color) {
    ctx.strokeStyle = color;
    ctx.lineWidth = 3;
    [140, 230, 320, 420].forEach((r, n) => {
      ctx.globalAlpha = 0.2 - n * 0.04;
      ctx.beginPath();
      ctx.arc(x, y, r, 0, Math.PI * 2);
      ctx.stroke();
    });
    ctx.globalAlpha = 1;
  }

  watermark(ctx, text, font, color) {
    if (!text) return;
    ctx.save();
    ctx.translate(40, H - 300);
    ctx.rotate((-8 * Math.PI) / 180);
    ctx.font = `900 420px ${font}`;
    ctx.globalAlpha = 0.14;
    ctx.strokeStyle = color;
    ctx.lineWidth = 4;
    ctx.strokeText(text, 0, 0);
    ctx.restore();
  }

  // Fixed positions, so the same Wrapped always makes the same image.
  confetti(ctx, colors) {
    for (let i = 0; i < 34; i++) {
      const x = ((i * 373) % 1000) + 40;
      const y = ((i * 619) % 1800) + 40;
      if (x < 900 && y > 260 && y < 1500) continue; // keep the text clear
      ctx.save();
      ctx.translate(x, y);
      ctx.rotate(((i * 47) % 180) * (Math.PI / 180));
      ctx.globalAlpha = 0.85;
      ctx.fillStyle = colors[i % colors.length];
      ctx.fillRect(-9, -16, 18, 32);
      ctx.restore();
    }
  }

  wrap(ctx, text, width) {
    const words = String(text).split(/\s+/).flatMap((word) => this.breakWord(ctx, word, width));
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

  // Names without spaces (e.g. Chinese) are one long "word": split those that
  // don't fit a line, between whole characters.
  breakWord(ctx, word, width) {
    if (ctx.measureText(word).width <= width) return [word];

    const characters = Intl.Segmenter
      ? Array.from(new Intl.Segmenter().segment(word), ({ segment }) => segment)
      : Array.from(word);
    const parts = [""];
    for (const character of characters) {
      const candidate = parts.at(-1) + character;
      if (parts.at(-1) && ctx.measureText(candidate).width > width) parts.push(character);
      else parts[parts.length - 1] = candidate;
    }
    return parts;
  }

  notify(text, type = "success") {
    if (window.toast) window.toast(text, { type });
  }
}
