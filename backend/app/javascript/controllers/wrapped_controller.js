import { Controller } from "@hotwired/stimulus";
import WrappedAudio from "controllers/wrapped_audio";

// Story-style player for the club Wrapped (club_wrapped/show).
// - Tap the right two-thirds (or →, Space) for the next slide, the left third
//   (or ←) for the previous one; swipe left/right does the same; Esc closes.
// - Slides auto-advance after `duration` ms and stop on the last one.
// - Press and hold anywhere to pause; the release doesn't count as a tap.
// - Music (WrappedAudio) starts with the first tap or key, grows slide by
//   slide and can be muted; the choice is remembered. Visuals pulse with it
//   through the --pulse custom property.
// - Numbers marked data-count-to count up when their slide appears, from
//   data-count-from (default 0); data-count-plain is for years (no separators).
// - With prefers-reduced-motion there's no auto-advance, count-up or pulse.
// - The story pauses (and the music stops) while the tab is in the background.
const HOLD_MS = 220;
const SWIPE_PX = 50;
const COUNT_MS = 1200;
const MUTED_KEY = "wrapped-muted";

export default class extends Controller {
  static targets = ["slide", "bar", "zone", "sound"];
  static values = {
    duration: { type: Number, default: 7000 },
    closeUrl: String,
  };

  connect() {
    this.reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    this.autoplay = !this.reducedMotion;
    this.index = 0;
    this.elapsed = 0;
    this.paused = false;
    this.pulse = 0;
    this.muted = this.storedMuted();
    this.audio = WrappedAudio.supported() ? new WrappedAudio() : null;
    if (!this.audio && this.hasSoundTarget) this.soundTarget.hidden = true;
    this.renderSound();

    this.onKey = this.key.bind(this);
    this.onVisibility = this.visibility.bind(this);
    window.addEventListener("keydown", this.onKey);
    document.addEventListener("visibilitychange", this.onVisibility);

    this.zoneTargets.forEach((zone) => {
      zone.addEventListener("pointerdown", (e) => this.press(e));
      zone.addEventListener("pointerup", (e) => this.release(e));
      zone.addEventListener("pointercancel", (e) => this.release(e));
      zone.addEventListener("pointerleave", (e) => this.release(e));
    });

    this.show(0);
    this.resize = new ResizeObserver(() => this.fit(this.slideTargets[this.index]));
    this.resize.observe(this.element);
    this.last = performance.now();
    this.frame = requestAnimationFrame((t) => this.tick(t));
  }

  disconnect() {
    cancelAnimationFrame(this.frame);
    clearTimeout(this.holdTimer);
    this.resize.disconnect();
    window.removeEventListener("keydown", this.onKey);
    document.removeEventListener("visibilitychange", this.onVisibility);
    this.audio?.stop();
  }

  // ---- navigation ----------------------------------------------------------

  // Zone clicks; a click that ends a hold or swipe is ignored.
  next(event) {
    this.startSound();
    if (!this.endsGesture(event)) this.forward();
  }

  previous(event) {
    this.startSound();
    if (!this.endsGesture(event)) this.back();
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
    const changed = index !== this.index;
    this.index = index;
    this.elapsed = 0;
    this.slideTargets.forEach((slide, i) => (slide.hidden = i !== index));
    this.barTargets.forEach((bar, i) => {
      bar.style.width = i < index ? "100%" : "0%";
    });
    // Without auto-advance the current bar is simply "here".
    if (!this.autoplay) this.barTargets[index].style.width = "100%";

    this.fit(this.slideTargets[index]);
    this.countUp(this.slideTargets[index]);

    const last = index === this.slideTargets.length - 1;
    this.audio?.setLevel(last ? 4 : Math.min(3, index));
    if (changed) last ? this.audio?.chime() : this.audio?.whoosh();
  }

  // Shrinks a slide's content until it fits: slides don't scroll (the tap zones
  // cover them), so on short screens the top and bottom would be cut off.
  fit(slide) {
    const content = slide.querySelector("[data-wrapped-content]");
    const { paddingTop, paddingBottom } = getComputedStyle(slide);
    const room = slide.clientHeight - parseFloat(paddingTop) - parseFloat(paddingBottom);
    // Measured on the parent, which isn't zoomed itself. Zooming rewraps the
    // text, so step down rather than compute the ratio.
    for (let percent = 100; percent >= 40; percent -= 5) {
      content.style.zoom = percent / 100;
      if (content.parentElement.offsetHeight <= room) break;
    }
  }

  key(event) {
    if (event.target.closest?.("input, textarea")) return;
    // Space presses the focused button (sound, share, ...) or link.
    const control = event.target.closest?.("button, a");
    if (event.key === " " && control && !this.zoneTargets.includes(control)) return;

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
    this.startSound();
    action();
  }

  // ---- sound -----------------------------------------------------------------

  // Called from taps and keys: browsers only allow sound to start from one. For
  // touch that means lifting the finger or the click, not pointerdown.
  startSound() {
    if (!this.audio || this.muted || document.hidden) return;
    this.audio.start().catch(() => {});
  }

  toggleSound() {
    this.muted = !this.muted;
    try {
      localStorage.setItem(MUTED_KEY, this.muted ? "1" : "0");
    } catch {
      // Private mode: the choice just isn't remembered.
    }
    if (this.muted) {
      this.audio?.setMuted(true);
    } else {
      this.startSound();
      this.audio?.setMuted(false);
    }
    this.renderSound();
  }

  renderSound() {
    if (!this.hasSoundTarget) return;
    this.soundTarget.setAttribute("aria-pressed", String(!this.muted));
  }

  storedMuted() {
    try {
      return localStorage.getItem(MUTED_KEY) === "1";
    } catch {
      return false;
    }
  }

  visibility() {
    this.paused = document.hidden;
    // Frames stop while hidden; that time doesn't count toward the slide.
    this.last = performance.now();
    document.hidden ? this.audio?.suspend() : this.audio?.resume();
  }

  // ---- timing --------------------------------------------------------------

  tick(now) {
    const dt = Math.max(0, now - this.last);
    this.last = now;

    const lastSlide = this.index === this.slideTargets.length - 1;
    if (this.autoplay && !this.paused && this.elapsed < this.durationValue) {
      this.elapsed = Math.min(this.durationValue, this.elapsed + dt);
      this.barTargets[this.index].style.width = `${(this.elapsed / this.durationValue) * 100}%`;
      if (this.elapsed >= this.durationValue && !lastSlide) this.show(this.index + 1);
    }

    // Shapes breathe with the music: rise fast, fall slowly.
    if (!this.reducedMotion && this.audio) {
      const level = this.muted ? 0 : this.audio.level();
      this.pulse = level > this.pulse ? level : this.pulse * 0.92;
      this.element.style.setProperty("--pulse", this.pulse.toFixed(3));
    }
    this.frame = requestAnimationFrame((t) => this.tick(t));
  }

  // Numbers roll to the final value, which the server renders.
  countUp(slide) {
    if (this.reducedMotion) return;

    const format = new Intl.NumberFormat(document.documentElement.lang || undefined);
    slide.querySelectorAll("[data-count-to]").forEach((el) => {
      const target = Number(el.dataset.countTo);
      if (!Number.isFinite(target) || target <= 0) return;

      const delay = Number(el.dataset.countDelay || 300);
      const from = Number(el.dataset.countFrom || 0);
      const duration = Number(el.dataset.countDuration || COUNT_MS);
      const text = (n) => ("countPlain" in el.dataset ? String(n) : format.format(n));
      const start = performance.now() + delay;
      el.textContent = text(from);
      const step = (now) => {
        if (slide.hidden) return (el.textContent = text(target));
        const progress = Math.min(1, Math.max(0, (now - start) / duration));
        const eased = 1 - (1 - progress) ** 3;
        el.textContent = text(Math.round(from + (target - from) * eased));
        if (progress < 1) requestAnimationFrame(step);
      };
      requestAnimationFrame(step);
    });
  }

  // ---- hold to pause, swipe --------------------------------------------------

  // Only the first finger counts (isPrimary): a second one touching the screen
  // must not undo the hold's state.
  press(event) {
    if (!event.isPrimary) return;
    this.gestureEnded = false;
    // Keep the gesture when the pointer crosses into the other zone.
    event.currentTarget.setPointerCapture(event.pointerId);
    this.pressOrigin = { x: event.clientX, y: event.clientY };
    this.held = false;
    clearTimeout(this.holdTimer);
    this.holdTimer = setTimeout(() => {
      this.paused = true;
      this.held = true;
      this.audio?.duck(true);
    }, HOLD_MS);
  }

  release(event) {
    if (!event.isPrimary) return;
    if (event.type === "pointerup") this.startSound();
    clearTimeout(this.holdTimer);
    if (!this.pressOrigin) return;

    const dx = event.clientX - this.pressOrigin.x;
    const dy = event.clientY - this.pressOrigin.y;
    this.pressOrigin = null;
    if (this.held) {
      this.paused = document.hidden;
      this.audio?.duck(false);
      this.gestureEnded = true;
    }

    if (event.type === "pointerup" && Math.abs(dx) > SWIPE_PX && Math.abs(dx) > Math.abs(dy)) {
      this.gestureEnded = true;
      dx < 0 ? this.forward() : this.back();
    }
  }

  // A hold or a mouse swipe ends in a click on the zone, which shouldn't also
  // navigate, however late a slow device sends it. Touch swipes send no click;
  // the next press clears the flag. Clicks from the keyboard or a screen reader
  // (detail 0) come without a press and always count.
  endsGesture(click) {
    return click.detail > 0 && this.gestureEnded;
  }
}
