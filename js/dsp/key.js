// Key / scale estimate from a pitch-class profile (Krumhansl-Schmuckler style).
const MAJOR = [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88];
const MINOR = [6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17];
export const NOTE_NAMES = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
const AR = ['دو', 'دو♯', 'ري', 'ري♯', 'مي', 'فا', 'فا♯', 'صول', 'صول♯', 'لا', 'لا♯', 'سي'];

function corr(a, b) {
  const n = a.length;
  let ma = 0, mb = 0;
  for (let i = 0; i < n; i++) { ma += a[i]; mb += b[i]; }
  ma /= n; mb /= n;
  let num = 0, da = 0, db = 0;
  for (let i = 0; i < n; i++) {
    const x = a[i] - ma, y = b[i] - mb;
    num += x * y; da += x * x; db += y * y;
  }
  return num / Math.sqrt(da * db || 1);
}

export function profileFromChroma(chroma, frames) {
  const p = new Array(12).fill(0);
  if (!frames) return p;
  for (let f = 0; f < frames; f++) for (let i = 0; i < 12; i++) p[i] += chroma[f * 12 + i];
  const s = p.reduce((a, b) => a + b, 0) || 1;
  return p.map((v) => v / s);
}

export function estimateKey(profile) {
  const cands = [];
  for (let r = 0; r < 12; r++) {
    const rotated = profile.map((_, i) => profile[(i + r) % 12]);
    cands.push({ tonic: r, mode: 'major', score: corr(rotated, MAJOR) });
    cands.push({ tonic: r, mode: 'minor', score: corr(rotated, MINOR) });
  }
  cands.sort((a, b) => b.score - a.score);
  const top = cands[0], second = cands[1];
  const gap = top.score - second.score;
  const scale = (top.mode === 'major' ? [0, 2, 4, 5, 7, 9, 11] : [0, 2, 3, 5, 7, 8, 10]).map((x) => (x + top.tonic) % 12);
  return {
    tonic: top.tonic,
    mode: top.mode,
    name: NOTE_NAMES[top.tonic] + (top.mode === 'minor' ? ' minor' : ' major'),
    nameAr: AR[top.tonic] + (top.mode === 'minor' ? ' مينور' : ' ماجور'),
    confidence: gap > 0.12 ? 'high' : gap > 0.05 ? 'medium' : 'low',
    gap,
    second: NOTE_NAMES[second.tonic] + (second.mode === 'minor' ? ' minor' : ' major'),
    scaleNotes: scale.map((i) => NOTE_NAMES[i]),
    runnerUp: cands.slice(1, 4).map((c) => ({ name: NOTE_NAMES[c.tonic] + (c.mode === 'minor' ? ' minor' : ' major'), score: c.score })),
  };
}
