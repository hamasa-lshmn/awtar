// Audio -> note events with Spotify Basic Pitch (Apache-2.0, runs in the browser via tfjs).
let libPromise = null;
function loadLib() {
  if (window.BasicPitchLib) return Promise.resolve(window.BasicPitchLib);
  if (libPromise) return libPromise;
  libPromise = new Promise((resolve, reject) => {
    const s = document.createElement('script');
    s.src = 'js/lib/audio-notes.bundle.js';
    s.async = true;
    s.onload = () => (window.BasicPitchLib ? resolve(window.BasicPitchLib) : reject(new Error('model bundle loaded but empty')));
    s.onerror = () => reject(new Error('could not load the note-detection model'));
    document.head.appendChild(s);
  });
  return libPromise;
}

export async function transcribeAudio(samples, onProgress = () => {}) {
  const lib = await loadLib();
  onProgress(0.02);
  const bp = new lib.BasicPitch('model/model.json');
  const frames = [], onsets = [], contours = [];
  await bp.evaluateModel(samples, (f, o, c) => {
    for (const row of f) frames.push(row);
    for (const row of o) onsets.push(row);
    for (const row of c) contours.push(row);
  }, (p) => onProgress(0.05 + p * 0.9));
  const raw = lib.outputToNotesPoly(frames, onsets, 0.6, 0.35, 7, true);
  const withBends = lib.addPitchBendsToNoteEvents(contours, raw);
  const notes = lib.noteFramesToTime(withBends).map((n) => ({
    midi: Math.round(n.pitchMidi),
    start: n.startTimeSeconds,
    dur: Math.max(0.05, n.durationSeconds),
    amp: n.amplitude,
  }));
  onProgress(1);
  return notes;
}

export async function parseMidiFile(arrayBuffer) {
  const Midi = window.MidiLib && window.MidiLib.Midi;
  if (!Midi) throw new Error('MIDI parser not loaded');
  return new Midi(arrayBuffer);
}
