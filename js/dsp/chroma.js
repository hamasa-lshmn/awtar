// Harmonic pitch-class profile (HPCP): per-frame harmonic salience folded to 12 bins.
// Own implementation (FFT from ./fft.js); no third-party DSP dependency.
import { FFT, hann } from './fft.js';

export const FRAME = 4096;
export const HOP = 1024;
const MIN_MIDI = 36; // C2
const MAX_MIDI = 88; // E6


export class ChromaExtractor {
  constructor(sampleRate, opts = {}) {
    this.harmonics = opts.harmonics ?? 6;
    this.exp = opts.exp ?? 1.2;
    this.clamp = opts.clamp ?? 6;
    this.whiten = opts.whiten ?? false;
    this.sr = sampleRate;
    this.fft = new FFT(FRAME);
    this.win = hann(FRAME);
    this.buf = new Float64Array(FRAME);
    this.mag = new Float64Array(FRAME / 2);
    this.white = new Float64Array(FRAME / 2);
    this.sal = new Float64Array(MAX_MIDI - MIN_MIDI + 1);
    this.pitches = [];
    for (let m = MIN_MIDI; m <= MAX_MIDI; m++) {
      const f0 = 440 * 2 ** ((m - 69) / 12);
      const list = [];
      for (let h = 1; h <= this.harmonics; h++) {
        const f = f0 * h;
        if (f > (sampleRate / 2) * 0.95) break;
        const bin = Math.round((f * FRAME) / sampleRate);
        if (bin >= 1 && bin < FRAME / 2) list.push([bin, 1 / Math.pow(h, this.exp)]);
      }
      this.pitches.push({ pc: ((m % 12) + 12) % 12, list, low: m <= 52 });
    }
  }
  frameCount(n) { return n < FRAME ? 0 : Math.floor((n - FRAME) / HOP) + 1; }

  run(samples) {
    const frames = this.frameCount(samples.length);
    const chroma = new Float32Array(frames * 12);
    const bass = new Float32Array(frames * 12);
    const flux = new Float32Array(frames);
    const { buf, win, mag, white, sal, pitches, sr } = this;
    const prevLog = new Float32Array(FRAME / 2);
    const half = FRAME / 2;
    const pre = new Float64Array(half);
    const W = 16;
    for (let t = 0; t < frames; t++) {
      const off = t * HOP;
      for (let i = 0; i < FRAME; i++) buf[i] = samples[off + i] * win[i];
      this.fft.magnitude(buf, mag);
      pre[0] = 0;
      for (let k = 1; k < half; k++) pre[k] = pre[k - 1] + mag[k];
      let f = 0;
      for (let k = 1; k < half; k++) {
        const a = Math.max(1, k - W), b = Math.min(half - 1, k + W);
        const mean = (pre[b] - pre[a - 1]) / (b - a + 1);
        white[k] = this.whiten ? Math.min(mag[k] / (mean + 1e-9), this.clamp) : mag[k];
        const l = Math.log1p(20 * mag[k]);
        if (l > prevLog[k]) f += l - prevLog[k];
        prevLog[k] = l;
      }
      flux[t] = f;
      let salSum = 0;
      for (let i = 0; i < pitches.length; i++) {
        const { list } = pitches[i];
        let s = 0;
        for (let j = 0; j < list.length; j++) s += list[j][1] * white[list[j][0]];
        sal[i] = s;
        salSum += s;
      }
      const row = t * 12;
      if (salSum > 1e-6) {
        for (let i = 0; i < pitches.length; i++) {
          const { pc, low } = pitches[i];
          chroma[row + pc] += sal[i];
          if (low) bass[row + pc] += sal[i];
        }
      }
      let nc = 0, nb = 0;
      for (let p = 0; p < 12; p++) { nc += chroma[row + p] ** 2; nb += bass[row + p] ** 2; }
      nc = Math.sqrt(nc) || 1; nb = Math.sqrt(nb) || 1;
      const quiet = salSum <= 1e-6;
      for (let p = 0; p < 12; p++) {
        chroma[row + p] = quiet ? 0 : chroma[row + p] / nc;
        bass[row + p] = quiet ? 0 : bass[row + p] / nb;
      }
    }
    return { chroma, bass, flux, frames };
  }
}
