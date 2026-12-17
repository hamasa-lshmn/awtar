// Song-section detection: beat-synchronous self-similarity + novelty peaks, then clustering.
function meanVec(chroma, frames, a, b) {
  const v = new Float32Array(12);
  const n = Math.max(1, b - a);
  for (let f = a; f < b; f++) for (let p = 0; p < 12; p++) v[p] += chroma[f * 12 + p] / n;
  let s = 0; for (const x of v) s += x * x; s = Math.sqrt(s) || 1;
  for (let p = 0; p < 12; p++) v[p] /= s;
  return v;
}
function cos(a, b) { let s = 0; for (let i = 0; i < 12; i++) s += a[i] * b[i]; return s; }

export function detectSections(chroma, frames, beats, sr, hop) {
  if (!frames || !beats || beats.length < 8) return { sections: [], novelty: [] };
  const beatVecs = beats.map((b, i) => {
    const a = b, b2 = beats[i + 1] ?? frames;
    return meanVec(chroma, frames, a, Math.max(a + 1, b2));
  });
  const n = beatVecs.length;
  const S = [];
  for (let i = 0; i < n; i++) { S.push(new Float32Array(n)); for (let j = 0; j < n; j++) S[i][j] = cos(beatVecs[i], beatVecs[j]); }
  const K = Math.min(8, Math.floor(n / 4)); // checkerboard half-width in beats
  const novelty = new Float32Array(n);
  if (K >= 2) {
    for (let i = K; i < n - K; i++) {
      let sum = 0, wsum = 0;
      for (let a = -K; a < K; a++) for (let b = -K; b < K; b++) {
        const g = (a < 0 ? -1 : 1) * (b < 0 ? -1 : 1);
        sum += g * S[i + a][i + b];
        wsum += Math.abs(g);
      }
      novelty[i] = sum / (wsum || 1);
    }
  }
  // peak pick
  const bounds = [0];
  for (let i = K; i < n - K; i++) {
    let isMax = true;
    for (let k = -K; k <= K; k++) if (k !== 0 && novelty[i + k] > novelty[i]) { isMax = false; break; }
    if (isMax && novelty[i] > 0.08) bounds.push(i);
  }
  bounds.push(n);
  // drop segments shorter than 4 beats
  const clean = [bounds[0]];
  for (let i = 1; i < bounds.length; i++) if (bounds[i] - clean[clean.length - 1] >= 4) clean.push(bounds[i]);
  if (clean[clean.length - 1] !== n) clean.push(n);
  // cluster segment means into letter labels
  const means = [];
  for (let i = 0; i < clean.length - 1; i++) means.push(meanVec(chroma, frames, beats[clean[i]], Math.min(frames, beats[clean[i + 1]] ?? frames)));
  const labels = new Array(means.length).fill('A');
  let next = 1;
  for (let i = 0; i < means.length; i++) {
    if (labels[i] !== 'A') continue;
    labels[i] = String.fromCharCode(65);
    for (let j = i + 1; j < means.length; j++) if (cos(means[i], means[j]) > 0.9) labels[j] = labels[i];
  }
  for (let i = 0; i < means.length; i++) if (labels[i] === 'A' && i > 0) { labels[i] = String.fromCharCode(65 + next++); }
  const sections = [];
  for (let i = 0; i < clean.length - 1; i++) {
    const a = beats[clean[i]] ?? 0;
    const b = clean[i + 1] < beats.length ? beats[clean[i + 1]] : frames;
    sections.push({ label: labels[i], start: (a * hop) / sr, end: (b * hop) / sr, startBeat: clean[i], endBeat: clean[i + 1] });
  }
  return { sections, novelty: Array.from(novelty) };
}
