import { Controller } from "@hotwired/stimulus";

// Zoomable countries-read map on the club Insights tab
// (book_clubs/_countries_map). All zooming and panning changes the SVG
// viewBox, which keeps the map's aspect ratio.
//
// The map only takes a gesture when it's clearly meant for the map, so it
// never traps page scrolling:
// - Touch: one finger scrolls the page while the map is fully zoomed out;
//   two fingers pinch-zoom and pan; once zoomed in, one finger pans too.
// - Mouse/trackpad: a plain wheel scrolls the page (and briefly shows a
//   "Ctrl + scroll" hint); Ctrl/Cmd + wheel or a trackpad pinch zooms; drag
//   pans once zoomed in.
// - Everywhere: +/-/reset buttons, region buttons, double-click or
//   double-tap to zoom in, and +, -, 0 and the arrow keys when focused.
// A tap or click (under 8px of movement) on a shaded country selects it.
const MAX_SCALE = 8;
const TAP_SLOP = 8;
const DOUBLE_TAP_MS = 300;
// Small enough that Rwanda's dot leaves Uganda tappable on a phone.
const DOT_RADIUS_PX = 3.5;
const HIT_RADIUS_PX = 12;

export default class extends Controller {
  static targets = ["svg", "viewport", "region", "marker", "hit", "explored", "detail", "placeholder", "listItem", "hint"];
  static values = { places: Object, regions: Object, bounds: Array };

  connect() {
    // Not read from the viewBox: zooming changes it, and Turbo's page cache
    // brings the zoomed one back.
    const [x, y, w, h] = this.boundsValue;
    this.base = { x, y, w, h };
    this.aspect = w / h;
    this.view = { ...this.base };
    this.reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

    this.listen(this.svgTarget, "touchstart", this.touchStart, { passive: false });
    this.listen(this.svgTarget, "touchmove", this.touchMove, { passive: false });
    this.listen(this.svgTarget, "touchend", this.touchEnd, { passive: false });
    this.listen(this.svgTarget, "touchcancel", this.touchEnd);
    this.listen(this.svgTarget, "pointerdown", this.pointerDown);
    this.listen(this.svgTarget, "pointermove", this.pointerMove);
    this.listen(this.svgTarget, "pointerup", this.pointerUp);
    this.listen(this.svgTarget, "pointercancel", this.pointerUp);
    this.listen(this.svgTarget, "click", this.click);
    this.listen(this.svgTarget, "dblclick", this.dblClick);
    this.listen(this.svgTarget, "wheel", this.wheel, { passive: false });

    // The panel starts hidden (width 0); markers are sized once it shows.
    this.resizeObserver = new ResizeObserver(() => this.apply());
    this.resizeObserver.observe(this.svgTarget);
    this.markRegion("world");
    this.apply();
  }

  disconnect() {
    this.listeners?.forEach(([el, type, fn, opts]) => el.removeEventListener(type, fn, opts));
    this.resizeObserver?.disconnect();
    cancelAnimationFrame(this.frame);
    clearTimeout(this.hintTimer);
  }

  listen(el, type, method, opts) {
    const fn = method.bind(this);
    el.addEventListener(type, fn, opts);
    (this.listeners ||= []).push([el, type, fn, opts]);
  }

  // ---- buttons & keyboard --------------------------------------------------

  zoomIn() {
    this.zoomAtPoint(1 / 1.6, this.viewCenter(), { animate: true });
  }

  zoomOut() {
    this.zoomAtPoint(1.6, this.viewCenter(), { animate: true });
  }

  reset() {
    this.markRegion("world");
    this.animateTo({ ...this.base });
  }

  showRegion(event) {
    const key = event.currentTarget.dataset.region;
    this.markRegion(key);
    const box = this.regionsValue[key];
    this.animateTo(box ? this.fit(box, 0.04) : { ...this.base });
  }

  selectFromList(event) {
    const code = event.currentTarget.dataset.code;
    this.select(code);
    const box = this.placesValue[code];
    if (!box) return;

    // Frame the country with room around it; tiny ones keep regional context.
    const view = this.fit(box, 0.6);
    const minWidth = this.base.w / 4;
    if (view.w < minWidth) {
      const cx = view.x + view.w / 2;
      const cy = view.y + view.h / 2;
      this.animateTo(this.clamp({ x: cx - minWidth / 2, y: cy - minWidth / this.aspect / 2, w: minWidth, h: minWidth / this.aspect }));
    } else {
      this.animateTo(view);
    }
    this.markRegion(null);
  }

  keydown(event) {
    if (event.target !== this.viewportTarget) return;
    // Leave browser shortcuts (Ctrl/Cmd and +, Alt and Left) alone.
    if (event.ctrlKey || event.metaKey || event.altKey) return;
    // Nothing to pan when the whole map shows, so arrows scroll the page.
    if (event.key.startsWith("Arrow") && !this.zoomed()) return;

    const step = 0.15;
    const actions = {
      "+": () => this.zoomIn(),
      "=": () => this.zoomIn(),
      "-": () => this.zoomOut(),
      "0": () => this.reset(),
      ArrowLeft: () => this.panBy(-this.view.w * step, 0),
      ArrowRight: () => this.panBy(this.view.w * step, 0),
      ArrowUp: () => this.panBy(0, -this.view.h * step),
      ArrowDown: () => this.panBy(0, this.view.h * step),
    };
    const action = actions[event.key];
    if (!action) return;

    event.preventDefault();
    action();
  }

  // ---- selection -------------------------------------------------------------

  click(event) {
    if (this.suppressClick) return;

    const target = event.target.closest("[data-code]");
    if (target) this.select(target.dataset.code);
  }

  select(code) {
    this.selected = code;
    this.svgTarget.querySelectorAll("[data-code]").forEach((el) => {
      el.toggleAttribute("data-selected", el.dataset.code === code);
    });
    // Raise the selected shape so its outline isn't hidden under neighbours.
    const path = this.exploredTarget.querySelector(`path[data-code="${code}"]`);
    if (path) this.exploredTarget.appendChild(path);

    this.detailTargets.forEach((el) => (el.hidden = el.dataset.code !== code));
    this.placeholderTarget.hidden = true;
    this.listItemTargets.forEach((el) => el.setAttribute("aria-pressed", String(el.dataset.code === code)));
  }

  // ---- touch -----------------------------------------------------------------

  touchStart(event) {
    this.stopAnimation();
    const touches = event.touches;

    if (touches.length >= 2) {
      this.gesture = "pinch";
      this.pinch = this.pinchState(touches);
      this.markRegion(null);
      if (event.cancelable) event.preventDefault();
    } else if (touches.length === 1) {
      const t = touches[0];
      this.gesture = "pending";
      this.touchOrigin = { x: t.clientX, y: t.clientY };
      this.touchLast = { x: t.clientX, y: t.clientY };
    }
  }

  touchMove(event) {
    const touches = event.touches;

    if (touches.length >= 2) {
      if (!event.cancelable) return; // the browser already owns this gesture
      event.preventDefault();
      const next = this.pinchState(touches);
      if (this.pinch) {
        this.zoomAtPoint(this.pinch.distance / next.distance, this.svgPoint(next.mid));
        this.panByPixels(next.mid.x - this.pinch.mid.x, next.mid.y - this.pinch.mid.y);
      }
      this.gesture = "pinch";
      this.pinch = next;
      return;
    }

    if (touches.length !== 1 || !this.touchLast) return;
    const t = touches[0];
    const point = { x: t.clientX, y: t.clientY };

    if (this.gesture === "pending" && this.distance(point, this.touchOrigin) >= TAP_SLOP) {
      this.gesture = this.zoomed() ? "pan" : "scroll";
      if (this.gesture === "pan") this.markRegion(null);
    }

    if ((this.gesture === "pan" || this.gesture === "after-pinch") && this.zoomed()) {
      if (event.cancelable) event.preventDefault();
      this.panByPixels(point.x - this.touchLast.x, point.y - this.touchLast.y);
      this.gesture = "pan";
    }
    this.touchLast = point;
  }

  touchEnd(event) {
    const remaining = event.touches || [];

    if (remaining.length === 1) {
      // A pinch dropped to one finger: start panning from where that finger
      // is now, so the map doesn't jump to make up the difference.
      const t = remaining[0];
      this.touchLast = { x: t.clientX, y: t.clientY };
      this.touchOrigin = this.touchLast;
      this.pinch = null;
      this.gesture = "after-pinch";
      return;
    }
    if (remaining.length > 1) return;

    const wasTap = this.gesture === "pending";
    if (this.gesture !== "pending") this.suppressNextClick();
    this.gesture = null;
    this.pinch = null;
    if (!wasTap || event.type === "touchcancel") return;

    // Double-tap zooms in on that spot; the first tap already selected.
    const now = performance.now();
    const at = this.touchLast;
    if (this.lastTap && now - this.lastTap.time < DOUBLE_TAP_MS && this.distance(at, this.lastTap) < 30) {
      if (event.cancelable) event.preventDefault();
      this.lastTap = null;
      this.markRegion(null);
      this.zoomAtPoint(1 / 2, this.svgPoint({ clientX: at.x, clientY: at.y }), { animate: true });
    } else {
      this.lastTap = { ...at, time: now };
    }
  }

  pinchState(touches) {
    const [a, b] = [touches[0], touches[1]];
    return {
      distance: Math.max(1, Math.hypot(a.clientX - b.clientX, a.clientY - b.clientY)),
      mid: { x: (a.clientX + b.clientX) / 2, y: (a.clientY + b.clientY) / 2, clientX: (a.clientX + b.clientX) / 2, clientY: (a.clientY + b.clientY) / 2 },
    };
  }

  // ---- mouse & trackpad ------------------------------------------------------

  pointerDown(event) {
    if (event.pointerType !== "mouse" || event.button !== 0) return;

    this.stopAnimation();
    this.mouse = { id: event.pointerId, origin: { x: event.clientX, y: event.clientY }, last: { x: event.clientX, y: event.clientY }, dragging: false };
  }

  pointerMove(event) {
    const mouse = this.mouse;
    if (!mouse || event.pointerId !== mouse.id) return;
    // The button was released outside the map, so no pointerup arrived.
    if (!(event.buttons & 1)) return this.pointerUp(event);

    const point = { x: event.clientX, y: event.clientY };
    if (!mouse.dragging) {
      if (!this.zoomed() || this.distance(point, mouse.origin) < TAP_SLOP) return;
      // Capture only once it's a real drag, so plain clicks reach the country.
      mouse.dragging = true;
      this.svgTarget.setPointerCapture(event.pointerId);
      this.svgTarget.style.cursor = "grabbing";
      this.markRegion(null);
    }
    this.panByPixels(point.x - mouse.last.x, point.y - mouse.last.y);
    mouse.last = point;
  }

  pointerUp(event) {
    const mouse = this.mouse;
    if (!mouse || event.pointerId !== mouse.id) return;

    if (mouse.dragging) this.suppressNextClick();
    this.mouse = null;
    this.apply();
  }

  dblClick(event) {
    event.preventDefault();
    this.markRegion(null);
    this.zoomAtPoint(1 / 2, this.svgPoint(event), { animate: true });
  }

  wheel(event) {
    if (!(event.ctrlKey || event.metaKey)) {
      this.showHint();
      return; // let the page scroll
    }

    event.preventDefault();
    this.stopAnimation();
    this.markRegion(null);
    // A trackpad pinch arrives as ctrl + small deltas; a mouse wheel as big ones.
    const pixels = event.deltaY * (event.deltaMode === 1 ? 16 : 1);
    this.zoomAtPoint(Math.exp(pixels * 0.01), this.svgPoint(event));
  }

  showHint() {
    if (!this.hasHintTarget) return;

    const hint = this.hintTarget;
    if (!hint.textContent.trim()) {
      const mac = /Mac|iPhone|iPad/.test(navigator.platform || navigator.userAgent);
      hint.textContent = mac ? hint.dataset.hintCmd : hint.dataset.hintCtrl;
    }
    hint.style.opacity = "1";
    clearTimeout(this.hintTimer);
    this.hintTimer = setTimeout(() => (hint.style.opacity = "0"), 1200);
  }

  suppressNextClick() {
    this.suppressClick = true;
    setTimeout(() => (this.suppressClick = false), 0);
  }

  // ---- geometry --------------------------------------------------------------

  zoomed() {
    return this.view.w < this.base.w * 0.99;
  }

  viewCenter() {
    return { x: this.view.x + this.view.w / 2, y: this.view.y + this.view.h / 2 };
  }

  // Scale the view by factor (<1 zooms in) keeping point fixed on screen.
  zoomAtPoint(factor, point, { animate = false } = {}) {
    const from = this.target || this.view;
    const w = Math.min(this.base.w, Math.max(this.base.w / MAX_SCALE, from.w * factor));
    const ratio = w / from.w;
    const next = this.clamp({
      x: point.x - (point.x - from.x) * ratio,
      y: point.y - (point.y - from.y) * ratio,
      w,
      h: w / this.aspect,
    });
    animate ? this.animateTo(next) : this.setView(next);
  }

  panBy(dx, dy) {
    this.markRegion(null);
    this.animateTo(this.clamp({ ...this.view, x: this.view.x + dx, y: this.view.y + dy }));
  }

  panByPixels(dx, dy) {
    const rect = this.svgTarget.getBoundingClientRect();
    if (!rect.width) return;

    const unitsPerPixel = this.view.w / rect.width;
    this.setView(this.clamp({ ...this.view, x: this.view.x - dx * unitsPerPixel, y: this.view.y - dy * unitsPerPixel }));
  }

  // Client (pixel) coordinates -> map coordinates.
  svgPoint({ clientX, clientY }) {
    const rect = this.svgTarget.getBoundingClientRect();
    if (!rect.width) return this.viewCenter();

    return {
      x: this.view.x + ((clientX - rect.left) * this.view.w) / rect.width,
      y: this.view.y + ((clientY - rect.top) * this.view.h) / rect.height,
    };
  }

  // Expand [x, y, w, h] by padding and to the map's aspect ratio.
  fit([x, y, w, h], padding) {
    let width = w * (1 + 2 * padding);
    let height = h * (1 + 2 * padding);
    if (width / height < this.aspect) width = height * this.aspect;
    width = Math.min(this.base.w, Math.max(this.base.w / MAX_SCALE, width));
    height = width / this.aspect;
    return this.clamp({ x: x + w / 2 - width / 2, y: y + h / 2 - height / 2, w: width, h: height });
  }

  // Keep the view inside the map.
  clamp(view) {
    if (view.w >= this.base.w * 0.999) return { ...this.base };

    return {
      w: view.w,
      h: view.h,
      x: Math.min(this.base.x + this.base.w - view.w, Math.max(this.base.x, view.x)),
      y: Math.min(this.base.y + this.base.h - view.h, Math.max(this.base.y, view.y)),
    };
  }

  // ---- rendering -------------------------------------------------------------

  setView(view) {
    this.stopAnimation();
    this.view = view;
    this.apply();
  }

  animateTo(target) {
    this.stopAnimation();
    if (this.reducedMotion) return this.setView(target);

    const from = { ...this.view };
    const start = performance.now();
    const duration = 320;
    this.target = target;
    const step = (now) => {
      const t = Math.min(1, (now - start) / duration);
      const ease = 1 - Math.pow(1 - t, 3);
      this.view = {
        x: from.x + (target.x - from.x) * ease,
        y: from.y + (target.y - from.y) * ease,
        w: from.w + (target.w - from.w) * ease,
        h: from.h + (target.h - from.h) * ease,
      };
      this.apply();
      if (t < 1) {
        this.frame = requestAnimationFrame(step);
      } else {
        this.target = null;
      }
    };
    this.frame = requestAnimationFrame(step);
  }

  stopAnimation() {
    cancelAnimationFrame(this.frame);
    this.target = null;
  }

  apply() {
    const { x, y, w, h } = this.view;
    this.svgTarget.setAttribute("viewBox", `${x} ${y} ${w} ${h}`);

    const zoomed = this.zoomed();
    // Fully zoomed out, one finger scrolls the page; zoomed in, it pans.
    this.svgTarget.style.touchAction = zoomed ? "none" : "pan-x pan-y";
    // In the Android app, panning down mustn't pull to refresh.
    this.viewportTarget.toggleAttribute("data-native-prevent-pull-to-refresh", zoomed);
    if (!this.mouse?.dragging) this.svgTarget.style.cursor = zoomed ? "grab" : "";

    // Keep dots the same size on screen at every zoom.
    const width = this.svgTarget.getBoundingClientRect().width;
    if (!width) return;
    const unitsPerPixel = w / width;
    this.markerTargets.forEach((marker) => {
      marker.querySelector(".countries-map-dot")?.setAttribute("r", DOT_RADIUS_PX * unitsPerPixel);
    });
    this.hitTargets.forEach((hit) => hit.setAttribute("r", HIT_RADIUS_PX * unitsPerPixel));
  }

  markRegion(key) {
    this.regionTargets.forEach((el) => el.setAttribute("aria-pressed", String(el.dataset.region === key)));
  }

  distance(a, b) {
    return Math.hypot(a.x - b.x, a.y - b.y);
  }
}
