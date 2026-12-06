import { Controller } from "@hotwired/stimulus";

// Story-style player for the club Wrapped (club_wrapped/show).
// - Tap the right two-thirds (or →, Space) for the next slide, the left third
//   (or ←) for the previous one; swipe left/right does the same; Esc closes.
// - Slides auto-advance after `duration` ms and stop on the last one.
// - Press and hold anywhere to pause; the release doesn't count as a tap.
// - With prefers-reduced-motion there's no auto-advance.
// - The story pauses while the tab or app is in the background.
const HOLD_MS = 220;
const SWIPE_PX = 50;

export default class extends Controller {
  static targets = ["slide", "bar", "zone"];
  static values = { duration: { type: Number, default: 7000 }, closeUrl: String };

  connect() {
    this.autoplay = !window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    this.index = 0;
    this.elapsed = 0;
    this.paused = false;

    this.onKey = this.key.bind(this);
    this.onVisibility = () => (this.paused = document.hidden);
    window.addEventListener("keydown", this.onKey);
    document.addEventListener("visibilitychange", this.onVisibility);

    this.zoneTargets.forEach((zone) => {
      zone.addEventListener("pointerdown", (e) => this.press(e));
      zone.addEventListener("pointerup", (e) => this.release(e));
      zone.addEventListener("pointercancel", (e) => this.release(e));
      zone.addEventListener("pointerleave", (e) => this.release(e));
    });

    this.show(0);
    this.last = performance.now();
    this.frame = requestAnimationFrame((t) => this.tick(t));
  }

  disconnect() {
    cancelAnimationFrame(this.frame);
    clearTimeout(this.holdTimer);
    window.removeEventListener("keydown", this.onKey);
    document.removeEventListener("visibilitychange", this.onVisibility);
  }

  // ---- navigation ----------------------------------------------------------

  // Zone clicks; a click that ends a hold or swipe is ignored.
  next() {
    if (!this.consumeGesture()) this.forward();
  }

  previous() {
    if (!this.consumeGesture()) this.back();
  }

  forward() {
    if (this.index < this.slideTargets.length - 1) this.show(this.index + 1);
  }

  back() {
    this.show(Math.max(0, this.index - 1));
  }

  replay() {
    this.show(0);
  }

  close() {
    if (!this.closeUrlValue) return;
    window.Turbo ? window.Turbo.visit(this.closeUrlValue) : (window.location.href = this.closeUrlValue);
  }

  show(index) {
    this.index = index;
    this.elapsed = 0;
    this.slideTargets.forEach((slide, i) => (slide.hidden = i !== index));
    this.barTargets.forEach((bar, i) => {
      bar.style.width = i < index ? "100%" : "0%";
    });
    // Without auto-advance the current bar is simply "here".
    if (!this.autoplay) this.barTargets[index].style.width = "100%";
  }

  key(event) {
    if (event.target.closest?.("input, textarea")) return;

    const actions = {
      ArrowRight: () => this.forward(),
      " ": () => this.forward(),
      ArrowLeft: () => this.back(),
      Escape: () => this.close(),
    };
    const action = actions[event.key];
    if (!action) return;

    // Space and arrows on a focused zone button would also click it.
    event.preventDefault();
    action();
  }

  // ---- timing --------------------------------------------------------------

  tick(now) {
    const dt = now - this.last;
    this.last = now;

    const lastSlide = this.index === this.slideTargets.length - 1;
    if (this.autoplay && !this.paused && this.elapsed < this.durationValue) {
      this.elapsed = Math.min(this.durationValue, this.elapsed + dt);
      this.barTargets[this.index].style.width = `${(this.elapsed / this.durationValue) * 100}%`;
      if (this.elapsed >= this.durationValue && !lastSlide) this.show(this.index + 1);
    }
    this.frame = requestAnimationFrame((t) => this.tick(t));
  }

  // ---- hold to pause, swipe --------------------------------------------------

  press(event) {
    this.pressOrigin = { x: event.clientX, y: event.clientY };
    this.held = false;
    clearTimeout(this.holdTimer);
    this.holdTimer = setTimeout(() => {
      this.paused = true;
      this.held = true;
    }, HOLD_MS);
  }

  release(event) {
    clearTimeout(this.holdTimer);
    if (!this.pressOrigin) return;

    const dx = event.clientX - this.pressOrigin.x;
    const dy = event.clientY - this.pressOrigin.y;
    this.pressOrigin = null;
    if (this.held) {
      this.paused = document.hidden;
      this.suppressClick();
    }

    if (event.type === "pointerup" && Math.abs(dx) > SWIPE_PX && Math.abs(dx) > Math.abs(dy)) {
      this.suppressClick();
      dx < 0 ? this.forward() : this.back();
    }
  }

  // A hold or a mouse swipe ends in a click on the zone, which shouldn't also
  // navigate. Touch swipes fire no click, so the suppression expires quickly.
  suppressClick() {
    this.suppressUntil = performance.now() + 400;
  }

  consumeGesture() {
    const suppressed = performance.now() < (this.suppressUntil || 0);
    this.suppressUntil = 0;
    return suppressed;
  }
}
