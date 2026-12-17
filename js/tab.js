// Note -> tablature assignment and plain-text rendering in the band's format.
export const TUNINGS = {
  guitar: { id: 'guitar', nameEn: 'Guitar (standard)', nameAr: 'جيتار (ستاندرد)', strings: [64, 59, 55, 50, 45, 40], labels: ['e', 'B', 'G', 'D', 'A', 'E'], maxFret: 15 },
  dropd: { id: 'dropd', nameEn: 'Guitar (drop D)', nameAr: 'جيتار (دروب D)', strings: [64, 59, 55, 50, 45, 38], labels: ['e', 'B', 'G', 'D', 'A', 'D'], maxFret: 15 },
  bass: { id: 'bass', nameEn: 'Bass (4 strings)', nameAr: 'باص (٤ أوتار)', strings: [43, 38, 33, 28], labels: ['G', 'D', 'A', 'E'], maxFret: 17 },
  oud: { id: 'oud', nameEn: 'Oud (Arabic)', nameAr: 'عود (عربي)', strings: [60, 55, 50, 45, 41, 36], labels: ['C', 'G', 'D', 'A', 'F', 'C'], maxFret: 15, fretless: true },
};

function positionsFor(midi, tuning) {
  const out = [];
  tuning.strings.forEach((open, s) => {
    const fret = midi - open;
    if (fret >= 0 && fret <= tuning.maxFret) out.push({ s, fret });
  });
  return out;
}

// Assign every note in a slice (sorted high->low pitch) to a distinct string.
function assignSlice(notes, tuning, handPos) {
  const used = new Set();
  const out = [];
  const sorted = [...notes].sort((a, b) => b.midi - a.midi);
  for (const n of sorted) {
    const cands = positionsFor(n.midi, tuning).filter((p) => !used.has(p.s));
    if (!cands.length) return null;
    let best = null, bestCost = Infinity;
    for (const c of cands) {
      let cost = c.fret * 0.06 + c.s * 0.02;
      if (c.fret > 0 && c.fret <= 4) cost -= 0.15;
      if (handPos != null) cost += Math.abs(c.fret - handPos) * 0.22;
      if (best === null || cost < bestCost) { best = c; bestCost = cost; }
    }
    used.add(best.s);
    out.push({ ...n, s: best.s, fret: best.fret });
  }
  return out;
}

// notes: [{start, dur, midi}] seconds. grid: {beat, bpm, subdivision}
export function buildTab(notes, tuningId, opts = {}) {
  const tuning = TUNINGS[tuningId] ?? TUNINGS.guitar;
  const subdivision = opts.subdivision ?? 4; // 16th notes per beat
  const beatsPerBar = opts.beatsPerBar ?? 4;
  const bpm = opts.bpm ?? 100;
  const beat = 60 / bpm;
  const slot = beat / subdivision;
  const startOffset = opts.startOffset ?? 0;
  const cols = subdivision * beatsPerBar;
  const unplaced = [];
  // group notes into slots
  const slots = new Map();
  for (const n of notes) {
    if (n.midi < Math.min(...tuning.strings) || n.midi > Math.max(...tuning.strings) + tuning.maxFret) { unplaced.push(n); continue; }
    const t = (n.start - startOffset) / slot;
    const k = Math.round(t);
    if (k < 0) { unplaced.push(n); continue; }
    if (!slots.has(k)) slots.set(k, []);
    slots.get(k).push(n);
  }
  const keys = [...slots.keys()].sort((a, b) => a - b);
  const totalSlots = keys.length ? Math.max(...keys) + 1 : 0;
  const bars = Math.ceil(totalSlots / cols);
  const grid = Array.from({ length: bars * cols }, () => null);
  let handPos = null;
  let lastMidi = null;
  for (const k of keys) {
    const slice = slots.get(k);
    // spread simultaneous notes that are really the same pitch
    const uniq = [];
    for (const n of slice) if (!uniq.some((u) => u.midi === n.midi)) uniq.push(n);
    const assigned = assignSlice(uniq, tuning, handPos);
    if (!assigned) { unplaced.push(...uniq); continue; }
    const fretted = assigned.filter((a) => a.fret > 0);
    if (fretted.length) handPos = Math.round(fretted.reduce((s, a) => s + a.fret, 0) / fretted.length);
    const held = assigned.map((a) => ({
      s: a.s, fret: a.fret, midi: a.midi,
      length: Math.max(1, Math.round(a.dur / slot)),
    }));
    grid[k] = held;
    lastMidi = assigned[0].midi;
  }
  return { tuning, grid, bars, cols, slot, beat, unplaced, startOffset, bpm, beatsPerBar, subdivision };
}

export function renderTabText(tab, opts = {}) {
  const { tuning, grid, bars, cols } = tab;
  const lines = [];
  // bar number ruler
  let ruler = '     ';
  for (let b = 0; b < bars; b++) {
    const num = 'M' + String(b + 1);
    ruler += '|' + num + ' '.repeat(Math.max(0, cols * 3 - num.length - 1));
  }
  lines.push(ruler + '|');
  for (let s = 0; s < tuning.strings.length; s++) {
    let line = (tuning.labels[s] + ' ').padEnd(4, ' ') + '|';
    for (let c = 0; c < bars * cols; c++) {
      const cell = grid[c] || [];
      const note = cell.find((h) => h.s === s && h.fret !== null && !h.hold);
      const hold = cell.find((h) => h.s === s && h.hold);
      let cellText = '---';
      if (note) {
        cellText = note.fret === 0 ? '0--' : String(note.fret).padStart(2, ' ') + ' ';
        for (let k = 1; k < note.length && c + k < bars * cols; k++) {
          const cc = c + k;
          const occupied = grid[cc]?.some((h) => h.s === s && !h.hold);
          if (occupied) break;
          if (!grid[cc]) grid[cc] = [];
          if (!grid[cc].some((h) => h.s === s && h.hold)) grid[cc].push({ s, fret: null, hold: true });
        }
      } else if (hold) {
        cellText = '~~~';
      }
      line += cellText;
      if ((c + 1) % cols === 0) line += '|';
    }
    lines.push(line);
  }
  return lines.join('\n');
}
