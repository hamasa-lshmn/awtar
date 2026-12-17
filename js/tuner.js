import { detectPitch, freqToNote } from './dsp/pitch.js';
import { TUNINGS } from './tab.js';

export class Tuner {
  constructor(onUpdate, onState) {
    this.onUpdate = onUpdate;
    this.onState = onState;
    this.ctx = null;
    this.stream = null;
    this.raf = null;
    this.history = [];
    this.running = false;
    this.refA = 440;
  }
  get tuning() { return TUNINGS[this.tuningId] ?? TUNINGS.guitar; }
  setTuning(id) { this.tuningId = id; this.history = []; }

  async start() {
    if (this.running) return;
    this.onState('starting');
    try {
      this.stream = await navigator.mediaDevices.getUserMedia({
        audio: { echoCancellation: false, noiseSuppression: false, autoGainControl: false },
      });
    } catch (err) {
      this.onState(err && err.name === 'NotAllowedError' ? 'denied' : 'unavailable');
      return;
    }
    this.ctx = new (window.AudioContext || window.webkitAudioContext)();
    await this.ctx.resume();
    const src = this.ctx.createMediaStreamSource(this.stream);
    const analyser = this.ctx.createAnalyser();
    analyser.fftSize = 8192;
    analyser.smoothingTimeConstant = 0;
    src.connect(analyser);
    this.analyser = analyser;
    this.buf = new Float32Array(analyser.fftSize);
    this.running = true;
    this.onState('listening');
    const loop = () => {
      if (!this.running) return;
      this.analyser.getFloatTimeDomainData(this.buf);
      const { freq, clarity, rms } = detectPitch(this.buf, this.ctx.sampleRate, { minF: 60, maxF: 1300 });
      if (freq && clarity > 0.8) {
        this.history.push(freq);
        if (this.history.length > 7) this.history.shift();
        const sorted = [...this.history].sort((a, b) => a - b);
        const stable = sorted[Math.floor(sorted.length / 2)];
        const note = freqToNote(stable, this.refA || 440);
        const tuning = this.tuning;
        // nearest open string of the selected instrument
        let best = null, bestDist = Infinity;
        tuning.strings.forEach((open, i) => {
          const d = Math.abs(note.midi - open);
          if (d < bestDist) { bestDist = d; best = { index: i, open, distance: d }; }
        });
        this.onUpdate({ note, clarity, rms, string: best, tuning });
      } else {
        this.onUpdate({ note: null, clarity, rms });
      }
      this.raf = requestAnimationFrame(loop);
    };
    loop();
  }

  stop() {
    this.running = false;
    if (this.raf) cancelAnimationFrame(this.raf);
    if (this.stream) for (const tr of this.stream.getTracks()) tr.stop();
    if (this.ctx) this.ctx.close();
    this.ctx = null;
    this.stream = null;
    this.onState('stopped');
  }
}
