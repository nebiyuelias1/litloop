// Music and sound effects for the club Wrapped, made with the Web Audio API
// (no audio files). Not a Stimulus controller; wrapped_controller drives it.
//
// - A warm loop (pad, bass, plucked arpeggio, soft kick) that grows with the
//   story: setLevel(0) is just the pad, each level adds a layer.
// - whoosh() between slides, chime() for the summary.
// - duck() while the story is held, suspend() while the tab is hidden.
// - level() is the music's loudness right now (0-1), for visuals that pulse.
//
// Browsers only allow sound after a tap or key press, so start() must be
// called from one.

const BPM = 92;
const STEP = 60 / BPM / 4; // a sixteenth note, in seconds
const STEPS_PER_CHORD = 32; // two bars
const LOOKAHEAD = 0.15; // seconds scheduled ahead of the clock
const VOLUME = 0.55;

// Dmaj9 · Bm9 · Gmaj7(#11) · A6sus: as MIDI notes, root first.
const CHORDS = [
  [50, 57, 61, 64, 66],
  [47, 54, 57, 61, 62],
  [43, 50, 54, 57, 61],
  [45, 52, 54, 57, 59],
];
// Which chord tone (index into CHORDS[n], +12 per octave) each arp step plays.
const ARP = [1, 2, 3, 4, 3, 2, 4, 5, 1, 3, 2, 4, 3, 5, 4, 2];

const hz = (midi) => 440 * 2 ** ((midi - 69) / 12);

export default class WrappedAudio {
  static supported() {
    return Boolean(window.AudioContext || window.webkitAudioContext);
  }

  constructor() {
    this.layers = 0;
    this.step = 0;
    this.started = false;
  }

  start() {
    if (this.started) return this.ctx.resume();
    this.started = true;

    const Context = window.AudioContext || window.webkitAudioContext;
    const ctx = (this.ctx = new Context());

    // master -> analyser -> speakers; reverb and delay feed the master.
    this.master = ctx.createGain();
    this.master.gain.value = 0;
    this.master.gain.linearRampToValueAtTime(VOLUME, ctx.currentTime + 2.5);
    this.duckGain = ctx.createGain();
    this.analyser = ctx.createAnalyser();
    this.analyser.fftSize = 256;
    this.levels = new Uint8Array(this.analyser.frequencyBinCount);
    this.master.connect(this.duckGain).connect(this.analyser).connect(ctx.destination);

    this.reverb = ctx.createConvolver();
    this.reverb.buffer = this.impulse(2.8);
    const wet = ctx.createGain();
    wet.gain.value = 0.35;
    this.reverb.connect(wet).connect(this.master);

    this.delay = ctx.createDelay(1);
    this.delay.delayTime.value = STEP * 3;
    const feedback = ctx.createGain();
    feedback.gain.value = 0.32;
    const delayOut = ctx.createGain();
    delayOut.gain.value = 0.25;
    this.delay.connect(feedback).connect(this.delay);
    this.delay.connect(delayOut).connect(this.master);

    this.noise = this.noiseBuffer(1);
    this.nextTime = ctx.currentTime + 0.1;
    this.timer = setInterval(() => this.schedule(), 25);
    return Promise.resolve();
  }

  stop() {
    clearInterval(this.timer);
    if (!this.ctx) return;
    const ctx = this.ctx;
    this.master.gain.cancelScheduledValues(ctx.currentTime);
    this.master.gain.setTargetAtTime(0, ctx.currentTime, 0.1);
    setTimeout(() => ctx.close(), 400);
    this.ctx = null;
    this.started = false;
  }

  setMuted(muted) {
    if (!this.ctx) return;
    const t = this.ctx.currentTime;
    this.master.gain.cancelScheduledValues(t);
    this.master.gain.setTargetAtTime(muted ? 0 : VOLUME, t, 0.15);
  }

  setLevel(layers) {
    this.layers = layers;
  }

  duck(on) {
    if (!this.ctx) return;
    this.duckGain.gain.setTargetAtTime(on ? 0.3 : 1, this.ctx.currentTime, 0.12);
  }

  suspend() {
    this.ctx?.suspend();
  }

  resume() {
    this.ctx?.resume();
  }

  // Loudness of what's playing, 0-1.
  level() {
    if (!this.ctx || this.ctx.state !== "running") return 0;
    this.analyser.getByteTimeDomainData(this.levels);
    let peak = 0;
    for (const v of this.levels) peak = Math.max(peak, Math.abs(v - 128));
    return Math.min(1, peak / 64);
  }

  // ---- effects ---------------------------------------------------------------

  whoosh() {
    if (!this.ctx) return;
    const ctx = this.ctx;
    const t = ctx.currentTime;
    const source = ctx.createBufferSource();
    source.buffer = this.noise;
    const filter = ctx.createBiquadFilter();
    filter.type = "bandpass";
    filter.Q.value = 1.2;
    filter.frequency.setValueAtTime(300, t);
    filter.frequency.exponentialRampToValueAtTime(3200, t + 0.35);
    const gain = this.envelope(t, 0.06, 0.4, 0.09);
    source.connect(filter).connect(gain).connect(this.master);
    gain.connect(this.reverb);
    source.start(t);
    source.stop(t + 0.5);
  }

  chime() {
    if (!this.ctx) return;
    const t = this.ctx.currentTime + 0.05;
    [74, 78, 81, 86].forEach((note, i) => this.bell(hz(note), t + i * 0.11));
  }

  // ---- the loop --------------------------------------------------------------

  schedule() {
    if (!this.ctx) return;
    while (this.nextTime < this.ctx.currentTime + LOOKAHEAD) {
      this.playStep(this.step, this.nextTime);
      this.nextTime += STEP;
      this.step = (this.step + 1) % (STEPS_PER_CHORD * CHORDS.length);
    }
  }

  playStep(step, t) {
    const chord = CHORDS[Math.floor(step / STEPS_PER_CHORD)];
    const inChord = step % STEPS_PER_CHORD;
    const beat = step % 4 === 0;

    if (inChord === 0) this.pad(chord, t, STEPS_PER_CHORD * STEP);
    if (this.layers >= 1 && step % 2 === 0) {
      const index = ARP[(step / 2) % ARP.length];
      const note = chord[index % chord.length] + 12 * (1 + Math.floor(index / chord.length));
      this.pluck(hz(note), t, this.layers >= 3 ? 0.07 : 0.05);
    }
    if (this.layers >= 2 && (inChord % 8 === 0 || inChord % 16 === 6)) this.bass(hz(chord[0] - 12), t);
    if (this.layers >= 3 && beat) this.kick(t);
    if (this.layers >= 4 && step % 4 === 2) this.hat(t);
  }

  // ---- instruments -----------------------------------------------------------

  pad(chord, t, length) {
    const ctx = this.ctx;
    const filter = ctx.createBiquadFilter();
    filter.type = "lowpass";
    filter.frequency.setValueAtTime(700, t);
    filter.frequency.linearRampToValueAtTime(1400, t + length / 2);
    filter.frequency.linearRampToValueAtTime(700, t + length);
    const gain = this.envelope(t, 1.2, length + 1.5, 0.05);
    filter.connect(gain);
    gain.connect(this.master);
    gain.connect(this.reverb);

    chord.forEach((note) => {
      [-7, 7].forEach((detune) => {
        const osc = ctx.createOscillator();
        osc.type = "sawtooth";
        osc.frequency.value = hz(note);
        osc.detune.value = detune;
        osc.connect(filter);
        osc.start(t);
        osc.stop(t + length + 1.6);
      });
    });
  }

  pluck(freq, t, volume) {
    const ctx = this.ctx;
    const osc = ctx.createOscillator();
    osc.type = "triangle";
    osc.frequency.value = freq;
    const gain = this.envelope(t, 0.005, 0.35, volume);
    osc.connect(gain);
    gain.connect(this.master);
    gain.connect(this.delay);
    osc.start(t);
    osc.stop(t + 0.4);
  }

  bass(freq, t) {
    const ctx = this.ctx;
    const osc = ctx.createOscillator();
    osc.type = "sine";
    osc.frequency.value = freq;
    const gain = this.envelope(t, 0.01, STEP * 5, 0.22);
    osc.connect(gain).connect(this.master);
    osc.start(t);
    osc.stop(t + STEP * 5 + 0.05);
  }

  kick(t) {
    const ctx = this.ctx;
    const osc = ctx.createOscillator();
    osc.frequency.setValueAtTime(120, t);
    osc.frequency.exponentialRampToValueAtTime(42, t + 0.18);
    const gain = this.envelope(t, 0.002, 0.28, 0.32);
    osc.connect(gain).connect(this.master);
    osc.start(t);
    osc.stop(t + 0.3);
  }

  hat(t) {
    const ctx = this.ctx;
    const source = ctx.createBufferSource();
    source.buffer = this.noise;
    const filter = ctx.createBiquadFilter();
    filter.type = "highpass";
    filter.frequency.value = 7000;
    const gain = this.envelope(t, 0.001, 0.05, 0.05);
    source.connect(filter).connect(gain).connect(this.master);
    source.start(t);
    source.stop(t + 0.06);
  }

  bell(freq, t) {
    const ctx = this.ctx;
    [1, 2.76, 5.4].forEach((ratio, i) => {
      const osc = ctx.createOscillator();
      osc.type = "sine";
      osc.frequency.value = freq * ratio;
      const gain = this.envelope(t, 0.003, 1.6 / (i + 1), 0.08 / (i + 1));
      osc.connect(gain);
      gain.connect(this.master);
      gain.connect(this.reverb);
      osc.start(t);
      osc.stop(t + 1.7);
    });
  }

  // A gain node that rises to `peak` over `attack` and fades out by `length`.
  envelope(t, attack, length, peak) {
    const gain = this.ctx.createGain();
    gain.gain.setValueAtTime(0.0001, t);
    gain.gain.exponentialRampToValueAtTime(peak, t + attack);
    gain.gain.exponentialRampToValueAtTime(0.0001, t + length);
    return gain;
  }

  noiseBuffer(seconds) {
    const buffer = this.ctx.createBuffer(1, this.ctx.sampleRate * seconds, this.ctx.sampleRate);
    const data = buffer.getChannelData(0);
    for (let i = 0; i < data.length; i++) data[i] = Math.random() * 2 - 1;
    return buffer;
  }

  // Decaying stereo noise: a cheap, soft room.
  impulse(seconds) {
    const ctx = this.ctx;
    const length = ctx.sampleRate * seconds;
    const buffer = ctx.createBuffer(2, length, ctx.sampleRate);
    for (let channel = 0; channel < 2; channel++) {
      const data = buffer.getChannelData(channel);
      for (let i = 0; i < length; i++) data[i] = (Math.random() * 2 - 1) * (1 - i / length) ** 3;
    }
    return buffer;
  }
}
