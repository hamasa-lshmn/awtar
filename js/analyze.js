import { ChromaExtractor, HOP } from './dsp/chroma.js';
import { detectChords } from './dsp/chords.js';
import { analyseBeats } from './dsp/beats.js';
import { estimateKey, profileFromChroma } from './dsp/key.js';
import { detectSections } from './dsp/sections.js';
import { rankMaqamat } from './maqam.js';

export const ANALYSIS_SR = 22050;

export async function decodeToMono(arrayBuffer, targetSr = ANALYSIS_SR) {
  const Ctx = window.AudioContext || window.webkitAudioContext;
  const ctx = new Ctx();
  const decoded = await ctx.decodeAudioData(arrayBuffer.slice(0));
  const frames = Math.ceil(decoded.duration * targetSr);
  const off = new OfflineAudioContext(1, frames, targetSr);
  const src = off.createBufferSource();
  src.buffer = decoded;
  src.connect(off.destination);
  src.start();
  const rendered = await off.startRendering();
  const samples = rendered.getChannelData(0);
  ctx.close();
  return { samples, duration: decoded.duration, originalRate: decoded.sampleRate };
}

const yieldToUI = () => new Promise((r) => setTimeout(r, 0));

export async function analyseAudio(samples, onProgress = () => {}) {
  const sr = ANALYSIS_SR;
  onProgress(0.05, 'chroma');
  await yieldToUI();
  const extractor = new ChromaExtractor(sr);
  const { chroma, bass, flux, frames } = extractor.run(samples);
  if (!frames) throw new Error('empty audio');
  onProgress(0.45, 'chords');
  await yieldToUI();
  const { segments } = detectChords(chroma, bass, frames, HOP, sr, { smooth: 6 });
  onProgress(0.62, 'beats');
  await yieldToUI();
  const beats = analyseBeats(flux, sr, HOP);
  onProgress(0.75, 'key');
  await yieldToUI();
  const profile = profileFromChroma(chroma, frames);
  const key = estimateKey(profile);
  const sections = detectSections(chroma, frames, beats.beats, sr, HOP);
  onProgress(0.85, 'bars');
  await yieldToUI();
  const bars = buildBars(segments, beats, sr);
  onProgress(1, 'done');
  return {
    sr, duration: samples.length / sr, frames,
    chords: segments, beats, key, profile,
    sections: sections.sections,
    bars,
    lowConfidenceShare: bars.length ? bars.filter((b) => b.confidence < 0.45).length / bars.length : 0,
  };
}

export function buildBars(segments, beats, sr) {
  const beatTimes = beats.beatTimes || [];
  if (beatTimes.length < 4) return [];
  const phase = beats.downbeatPhase ?? 0;
  const bars = [];
  for (let i = phase; i + 4 <= beatTimes.length; i += 4) {
    const start = beatTimes[i];
    const end = beatTimes[i + 4] ?? beatTimes[beatTimes.length - 1] + (60 / (beats.bpm || 100));
    // the chord that covers most of the bar
    let best = null, bestCov = 0;
    for (const s of segments) {
      const cov = Math.min(end, s.end) - Math.max(start, s.start);
      if (cov > bestCov) { bestCov = cov; best = s; }
    }
    if (!best) continue;
    let wsum = 0, wconf = 0;
    for (const s of segments) {
      const cov = Math.min(end, s.end) - Math.max(start, s.start);
      if (cov <= 0) continue;
      wsum += cov; wconf += cov * (s.confidence ?? 0);
    }
    bars.push({
      index: bars.length + 1,
      start, end,
      chord: best.chord,
      confidence: wsum ? wconf / wsum : 0,
      coverage: wsum / (end - start),
    });
  }
  return bars;
}

export function chordsText(analysis) {
  const lines = [];
  lines.push(`# Awtar — chord chart`);
  lines.push(`Tempo: ${analysis.beats.bpm ? analysis.beats.bpm.toFixed(1) + ' BPM' : 'unknown'} (${analysis.beats.stable ? 'steady' : 'unsteady'})`);
  lines.push(`Key: ${analysis.key.name} (${analysis.key.confidence} confidence)`);
  lines.push(`Time signature: 4/4 assumed`);
  lines.push('');
  const perLine = 4;
  for (let i = 0; i < analysis.bars.length; i += perLine) {
    const chunk = analysis.bars.slice(i, i + perLine);
    lines.push(chunk.map((b) => `| ${b.chord}`.padEnd(9)).join('') + '|');
    lines.push(chunk.map((b) => `  bar ${b.index}`.padEnd(9)).join('') + ' ');
  }
  return lines.join('\n');
}
