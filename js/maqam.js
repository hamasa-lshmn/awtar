import { estimateKey } from './dsp/key.js';

let cache = null;
export async function loadMaqamat() {
  if (cache) return cache;
  const res = await fetch('data/maqamat.json');
  if (!res.ok) throw new Error('maqamat.json missing');
  cache = await res.json();
  return cache;
}

// Compare a 12-bin pitch-class profile against each maqam, allowing any tonic.
export function rankMaqamat(profile, maqamat) {
  const out = [];
  for (const m of maqamat) {
    const tmpl = new Array(12).fill(0);
    for (const d of m.degrees) {
      const pc = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'].indexOf(d.note.replace('♭', '#').replace('D♭', 'C#').replace('E♭', 'D#').replace('G♭', 'F#').replace('A♭', 'G#').replace('B♭', 'A#'));
      if (pc >= 0) tmpl[pc] = (tmpl[pc] || 0) + 1;
    }
    let best = { score: -1, tonic: 0 };
    for (let r = 0; r < 12; r++) {
      let num = 0, da = 0, db = 0;
      for (let i = 0; i < 12; i++) {
        const a = tmpl[i];
        const b = profile[(i + r) % 12];
        num += a * b; da += a * a; db += b * b;
      }
      const score = num / Math.sqrt(da * db || 1);
      if (score > best.score) best = { score, tonic: r };
    }
    out.push({ id: m.id, ar: m.ar, en: m.en, score: best.score, tonic: best.tonic, degrees: m.degrees, source: m.source });
  }
  out.sort((a, b) => b.score - a.score);
  return out.slice(0, 3).map((m) => ({
    ...m,
    tonicName: ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'][m.tonic],
    score: +m.score.toFixed(2),
  }));
}

export { estimateKey };
