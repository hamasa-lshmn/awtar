// Chord recognition from chroma frames: template matching + Viterbi smoothing.
export const QUALITIES = {
  maj: { intervals: [0, 4, 7], label: '' },
  min: { intervals: [0, 3, 7], label: 'm' },
  '7': { intervals: [0, 4, 7, 10], label: '7' },
  m7: { intervals: [0, 3, 7, 10], label: 'm7' },
  maj7: { intervals: [0, 4, 7, 11], label: 'maj7' },
  dim: { intervals: [0, 3, 6], label: 'dim' },
  sus4: { intervals: [0, 5, 7], label: 'sus4' },
};
const NAMES = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];

function spillVector(p) {
  // expected chroma from one note, harmonics 1..6, amplitude 1/h^p
  const v = new Float32Array(12);
  for (let h = 1; h <= 6; h++) {
    const semis = Math.round(12 * Math.log2(h)) % 12;
    v[semis] += 1 / Math.pow(h, p);
  }
  return v;
}
function buildTemplates(p = 1.1, rootGain = 1.0) {
  const spill = spillVector(p);
  const t = [];
  for (let root = 0; root < 12; root++) {
    for (const [q, def] of Object.entries(QUALITIES)) {
      const v = new Float32Array(12);
      for (const iv of def.intervals) {
        for (let k = 0; k < 12; k++) v[(root + iv + k) % 12] += spill[k] * (iv === 0 ? rootGain : 1);
      }
      let n = 0; for (const x of v) n += x * x;
      n = Math.sqrt(n);
      for (let i = 0; i < 12; i++) v[i] /= n;
      t.push({ root, quality: q, name: NAMES[root] + def.label, vec: v });
    }
  }
  return t;
}
export let TEMPLATES = buildTemplates();
export function setTemplateModel(p, rootGain) { TEMPLATES = buildTemplates(p, rootGain); return TEMPLATES; }

function cosine(a, off, b) {
  let s = 0;
  for (let i = 0; i < 12; i++) s += a[off + i] * b[i];
  return s;
}

// frame scores for every template
export function frameScores(chroma, frames) {
  const scores = new Float32Array(frames * TEMPLATES.length);
  for (let f = 0; f < frames; f++) {
    const off = f * 12;
    for (let t = 0; t < TEMPLATES.length; t++) scores[f * TEMPLATES.length + t] = cosine(chroma, off, TEMPLATES[t].vec);
  }
  return scores;
}

// Viterbi over template states with a switch penalty
export function viterbi(scores, frames, switchPenalty = 0.22) {
  const S = TEMPLATES.length;
  if (!frames) return { path: [], segments: [] };
  const dp = new Float32Array(frames * S);
  const back = new Int16Array(frames * S).fill(-1);
  for (let s = 0; s < S; s++) dp[s] = scores[s];
  for (let f = 1; f < frames; f++) {
    // best previous state
    let bestPrev = -Infinity, bestPrevIdx = 0;
    for (let s = 0; s < S; s++) if (dp[(f - 1) * S + s] > bestPrev) { bestPrev = dp[(f - 1) * S + s]; bestPrevIdx = s; }
    for (let s = 0; s < S; s++) {
      const stay = dp[(f - 1) * S + s];
      const sw = bestPrev - switchPenalty;
      if (stay >= sw) { dp[f * S + s] = stay + scores[f * S + s]; back[f * S + s] = s; }
      else { dp[f * S + s] = sw + scores[f * S + s]; back[f * S + s] = bestPrevIdx; }
    }
  }
  let last = 0, best = -Infinity;
  for (let s = 0; s < S; s++) if (dp[(frames - 1) * S + s] > best) { best = dp[(frames - 1) * S + s]; last = s; }
  const path = new Int16Array(frames);
  let cur = last;
  for (let f = frames - 1; f >= 0; f--) { path[f] = cur; cur = back[f * S + cur] < 0 ? cur : back[f * S + cur]; }
  return { path };
}

export function segmentsFromPath(path, hop, sr) {
  const segs = [];
  let start = 0;
  for (let f = 1; f <= path.length; f++) {
    if (f === path.length || path[f] !== path[start]) {
      segs.push({ startFrame: start, endFrame: f, template: path[start] });
      start = f;
    }
  }
  return segs.map((s) => ({ ...s, start: (s.startFrame * hop) / sr, end: (s.endFrame * hop) / sr }));
}

// Mean chroma per segment, re-pick the label, and measure confidence.
export function refineSegments(segs, chroma, frames, bass, minDur = 0.18) {
  const merged = [];
  for (const s of segs) {
    const last = merged[merged.length - 1];
    if (last && s.end - s.start < minDur) { last.endFrame = s.endFrame; last.end = s.end; }
    else merged.push({ ...s });
  }
  for (let i = 0; i < merged.length - 1; i++) {
    const s = merged[i];
    if (s.end - s.start < minDur) { merged[i + 1].startFrame = s.startFrame; merged[i + 1].start = s.start; merged.splice(i, 1); i--; }
  }
  const out = [];
  for (const s of merged) {
    const mean = new Float32Array(12), meanBass = new Float32Array(12);
    const n = Math.max(1, s.endFrame - s.startFrame);
    for (let f = s.startFrame; f < s.endFrame; f++) {
      for (let p = 0; p < 12; p++) { mean[p] += chroma[f * 12 + p] / n; meanBass[p] += (bass ? bass[f * 12 + p] : 0) / n; }
    }
    let nrm = 0; for (const v of mean) nrm += v * v; nrm = Math.sqrt(nrm) || 1;
    for (let p = 0; p < 12; p++) mean[p] /= nrm;
    const scored = TEMPLATES.map((t) => ({ t, sc: cosine(mean, 0, t.vec) }));
    // bass helps pick the root/inversion
    let bassPc = -1, bassMax = 0;
    for (let p = 0; p < 12; p++) if (meanBass[p] > bassMax) { bassMax = meanBass[p]; bassPc = p; }
    for (const s2 of scored) if (bassPc >= 0 && s2.t.root === bassPc) s2.sc += 0.04;
    scored.sort((a, b) => b.sc - a.sc);
    const top = scored[0], second = scored[1];
    const margin = top.sc > 0 ? (top.sc - second.sc) / top.sc : 0;
    // frame agreement inside the segment
    let agree = 0;
    for (let f = s.startFrame; f < s.endFrame; f++) {
      let b = -Infinity, bi = 0;
      for (let t = 0; t < TEMPLATES.length; t++) { const v = cosine(chroma, f * 12, TEMPLATES[t].vec); if (v > b) { b = v; bi = t; } }
      if (bi === scored[0].t.root * 7 + Object.keys(QUALITIES).indexOf(scored[0].t.quality)) agree++;
    }
    const frameAgree = n ? agree / n : 0;
    const confidence = Math.max(0, Math.min(1, 0.55 * Math.min(1, margin * 6) + 0.45 * frameAgree));
    out.push({
      start: s.start, end: s.end, chord: top.t.name, score: top.sc, second: second.t.name,
      margin, confidence,
      alternatives: scored.slice(1, 3).map((x) => x.t.name),
    });
  }
  return out;
}

function smoothChroma(chroma, frames, w) {
  if (w <= 0) return chroma;
  const out = new Float32Array(chroma.length);
  for (let f = 0; f < frames; f++) {
    const a = Math.max(0, f - w), b = Math.min(frames - 1, f + w);
    for (let p = 0; p < 12; p++) {
      let s = 0;
      for (let k = a; k <= b; k++) s += chroma[k * 12 + p];
      out[f * 12 + p] = s / (b - a + 1);
    }
    let n = 0; for (let p = 0; p < 12; p++) n += out[f * 12 + p] ** 2;
    n = Math.sqrt(n) || 1;
    for (let p = 0; p < 12; p++) out[f * 12 + p] /= n;
  }
  return out;
}

export function detectChords(chroma, bass, frames, hop, sr, opts = {}) {
  if (!frames) return { segments: [], frameLabels: [] };
  chroma = smoothChroma(chroma, frames, opts.smooth ?? 0);
  const scores = frameScores(chroma, frames);
  const { path } = viterbi(scores, frames);
  const raw = segmentsFromPath(path, hop, sr);
  const segments = refineSegments(raw, chroma, frames, bass);
  return { segments, frameLabels: Array.from(path) };
}
