import { applyStatic, setLang, getLang, t } from './i18n.js';
import { TUNINGS, buildTab, renderTabText } from './tab.js';
import { Tuner } from './tuner.js';
import { analyseAudio, decodeToMono, chordsText } from './analyze.js';
import { parseMusicXML, readMxl } from './musicxml.js';
import { transcribeAudio, parseMidiFile } from './transcribe.js';
import { loadMaqamat, rankMaqamat } from './maqam.js';
import { NOTE_NAMES } from './dsp/key.js';

const $ = (sel) => document.querySelector(sel);
const state = { station: 'tune', instrument: 'guitar', audio: null, analysis: null, sheet: null, tab: null, maqamat: [] };

init().catch((err) => console.error(err));

async function init() {
  const savedLang = localStorage.getItem('awtar-lang');
  if (savedLang === 'en') setLang('en');
  const savedInst = localStorage.getItem('awtar-instrument');
  if (savedInst && TUNINGS[savedInst]) state.instrument = savedInst;
  applyStatic();
  renderInstrumentSelect();
  renderStrings();
  wireNav();
  wireLang();
  wireTuner();
  wireAnalyze();
  wireTab();
  wireOffline();
  try {
    state.maqamat = await loadMaqamat();
    renderMaqamat();
  } catch (err) {
    $('#maqamList').innerHTML = `<p class="banner banner-error">${err.message}</p>`;
  }
}

function wireNav() {
  for (const btn of document.querySelectorAll('.rail-item')) btn.addEventListener('click', () => switchStation(btn.dataset.station));
}
function switchStation(id) {
  if (id === state.station) return;
  const apply = () => {
    state.station = id;
    for (const b of document.querySelectorAll('.rail-item')) {
      const on = b.dataset.station === id;
      b.classList.toggle('is-active', on);
      if (on) b.setAttribute('aria-current', 'page'); else b.removeAttribute('aria-current');
    }
    for (const p of document.querySelectorAll('.panel')) p.hidden = p.id !== `panel-${id}`;
  };
  if (document.startViewTransition) document.startViewTransition(apply);
  else apply();
}

function wireLang() {
  $('#langToggle').addEventListener('click', () => {
    const next = getLang() === 'ar' ? 'en' : 'ar';
    setLang(next);
    localStorage.setItem('awtar-lang', next);
    applyStatic();
    renderInstrumentSelect();
    renderStrings();
    renderMaqamat();
    if (state.analysis) renderAnalysis(state.analysis);
    if (state.tab) renderTabResult();
    $('#langToggle').textContent = next === 'ar' ? 'EN' : 'ع';
  });
  $('#langToggle').textContent = getLang() === 'ar' ? 'EN' : 'ع';
}

function renderInstrumentSelect() {
  const sel = $('#instrumentTop');
  sel.innerHTML = '';
  for (const tun of Object.values(TUNINGS)) {
    const o = document.createElement('option');
    o.value = tun.id;
    o.textContent = getLang() === 'ar' ? tun.nameAr : tun.nameEn;
    if (tun.id === state.instrument) o.selected = true;
    sel.appendChild(o);
  }
  sel.onchange = () => {
    state.instrument = sel.value;
    localStorage.setItem('awtar-instrument', sel.value);
    renderStrings();
    renderMaqamat();
  };
}

function renderStrings() {
  const tun = TUNINGS[state.instrument];
  const row = $('#stringRow');
  row.innerHTML = '';
  tun.strings.forEach((midi, i) => {
    const el = document.createElement('div');
    el.className = 'string-row';
    el.dataset.string = String(i);
    el.setAttribute('role', 'listitem');
    el.innerHTML = `<span class="string-label">${tun.labels[i]}</span>
      <span class="string-line"><i class="string-hit" style="inset-inline-start:50%"></i></span>
      <span class="string-target">${NOTE_NAMES[midi % 12]}${Math.floor(midi / 12) - 1}</span>`;
    row.appendChild(el);
  });
}

function wireTuner() {
  const btn = $('#micBtn');
  const tuner = new Tuner(onTunerUpdate, onTunerState);
  tuner.setTuning(state.instrument);
  let running = false;
  $('#instrumentTop').addEventListener('change', () => tuner.setTuning(state.instrument));
  tuner.refA = Number(localStorage.getItem('awtar-ref') || 440);
  document.addEventListener('awtar-ref', (e) => { tuner.refA = e.detail; });
  btn.addEventListener('click', async () => {
    if (running) { tuner.stop(); running = false; btn.textContent = t('startMic'); btn.classList.add('btn-primary'); return; }
    btn.disabled = true;
    await tuner.start();
    btn.disabled = false;
    if (tuner.running) { running = true; btn.textContent = t('stopMic'); btn.classList.remove('btn-primary'); }
  });

  function onTunerState(kind) {
    const s = $('#tunerStatus');
    if (kind === 'listening') { s.textContent = t('listening'); return; }
    if (kind === 'stopped') { s.textContent = t('tuneIdle'); resetGauge(); return; }
    if (kind === 'denied') { s.textContent = t('micDenied'); return; }
    if (kind === 'unavailable') { s.textContent = t('noMic'); return; }
  }
  function resetGauge() {
    $('#noteName').textContent = '—';
    $('#centsValue').textContent = '0¢';
    $('#centsValue').classList.remove('is-ok');
    $('#gaugeNeedle').style.transform = 'rotate(0deg)';
    for (const r of document.querySelectorAll('.string-row')) r.classList.remove('is-target');
  }
  function onTunerUpdate({ note, rms, string }) {
    const status = $('#tunerStatus');
    if (!note) { if (rms < 0.01) status.textContent = t('tooQuiet'); return; }
    status.textContent = t('listening');
    $('#noteName').textContent = note.name + note.octave;
    const cents = Math.max(-50, Math.min(50, note.cents));
    $('#centsValue').textContent = (cents > 0 ? '+' : '') + cents.toFixed(0) + '¢';
    const ok = Math.abs(cents) < 5;
    $('#centsValue').classList.toggle('is-ok', ok);
    status.textContent = ok ? t('inTune') : `${Math.abs(cents).toFixed(0)}¢ ${cents > 0 ? t('sharp') : t('flat')}`;
    $('#gaugeNeedle').style.transform = `rotate(${(cents / 50) * 45}deg)`;
    for (const r of document.querySelectorAll('.string-row')) r.classList.remove('is-target');
    if (string && string.distance <= 1) {
      const el = document.querySelector(`.string-row[data-string="${string.index}"]`);
      if (el) {
        el.classList.add('is-target');
        const hit = el.querySelector('.string-hit');
        if (hit) hit.style.insetInlineStart = `${50 + (cents / 50) * 45}%`;
      }
    }
  }
}

/* ---------------- analyse ---------------- */
function wireAnalyze() {
  const drop = $('#audioDrop');
  const input = $('#audioInput');
  drop.addEventListener('click', () => input.click());
  drop.addEventListener('keydown', (e) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); input.click(); } });
  input.addEventListener('change', () => { if (input.files[0]) handleAudioFile(input.files[0]); });
  for (const ev of ['dragenter', 'dragover']) drop.addEventListener(ev, (e) => { e.preventDefault(); drop.classList.add('is-drag'); });
  for (const ev of ['dragleave', 'drop']) drop.addEventListener(ev, (e) => { e.preventDefault(); drop.classList.remove('is-drag'); });
  drop.addEventListener('drop', (e) => { const f = e.dataTransfer.files[0]; if (f) handleAudioFile(f); });
  $('#recordBtn').addEventListener('click', startRecording);
  $('#recordStopBtn').addEventListener('click', stopRecording);
  $('#toTabBtn').addEventListener('click', () => { switchStation('tab'); setTabSource('audio'); });
  $('#exportTxtBtn').addEventListener('click', () => { if (state.analysis) download(`awtar-chords-${stamp()}.txt`, chordsText(state.analysis), 'text/plain'); });
  $('#exportJsonBtn').addEventListener('click', () => {
    if (!state.analysis) return;
    const a = state.analysis;
    const out = { duration: a.duration, tempo: a.beats.bpm, tempoStable: a.beats.stable, key: a.key.name, keyConfidence: a.key.confidence, bars: a.bars, chords: a.chords, sections: a.sections };
    download(`awtar-analysis-${stamp()}.json`, JSON.stringify(out, null, 2), 'application/json');
  });
}

let recorder = null, recordedChunks = [];
async function startRecording() {
  try {
    const stream = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: false, noiseSuppression: false, autoGainControl: false } });
    recorder = new MediaRecorder(stream);
    recordedChunks = [];
    recorder.ondataavailable = (e) => { if (e.data.size) recordedChunks.push(e.data); };
    recorder.onstop = async () => {
      for (const tr of stream.getTracks()) tr.stop();
      const blob = new Blob(recordedChunks, { type: recordedChunks[0]?.type || 'audio/webm' });
      await runAnalysis(await blob.arrayBuffer(), 'recording');
    };
    recorder.start();
    $('#recordBtn').hidden = true;
    $('#recordStopBtn').hidden = false;
    $('#recordHint').hidden = false;
  } catch (err) { showAnalyzeError(t('micDenied')); }
}
function stopRecording() {
  if (recorder && recorder.state !== 'inactive') recorder.stop();
  $('#recordBtn').hidden = false;
  $('#recordStopBtn').hidden = true;
  $('#recordHint').hidden = true;
}

async function handleAudioFile(file) { await runAnalysis(await file.arrayBuffer(), file.name); }

async function runAnalysis(arrayBuffer, name) {
  $('#analyzeError').hidden = true;
  const prog = $('#analyzeProgress');
  prog.hidden = false;
  setProgress(0.02, t('decoding'));
  try {
    const { samples, duration, originalRate } = await decodeToMono(arrayBuffer);
    if (duration < 1.2) throw new Error(getLang() === 'ar' ? 'التسجيل قصير جدًا' : 'That clip is too short');
    state.audio = { samples, duration, name, originalRate };
    $('#player').src = URL.createObjectURL(new Blob([arrayBuffer]));
    const analysis = await analyseAudio(samples, (p, stage) => setProgress(p, stage === 'chroma' ? t('reading') : t('working')));
    analysis.name = name;
    analysis.maqam = rankMaqamat(analysis.profile, state.maqamat);
    state.analysis = analysis;
    renderAnalysis(analysis);
    prog.hidden = true;
    $('#analyzeResult').hidden = false;
    orchestrateReveal();
  } catch (err) {
    prog.hidden = true;
    showAnalyzeError(`${t('analysisFailed')}: ${err.message}`);
  }
}

function setProgress(p, label) {
  $('#progressFill').style.width = `${Math.round(p * 100)}%`;
  if (label) $('#progressLabel').textContent = label;
}
function showAnalyzeError(msg) { const box = $('#analyzeError'); box.textContent = msg; box.hidden = false; }
function confClass(c) { return c >= 0.62 ? 'high' : c >= 0.42 ? 'mid' : 'low'; }

function renderAnalysis(a) {
  const bpm = a.beats.bpm;
  $('#bpmValue').textContent = bpm ? bpm.toFixed(0) : '—';
  const chip = $('#bpmChip');
  const tempoConf = a.beats.confidence ?? 0;
  chip.textContent = `${t('bpmConf')} ${(tempoConf * 100).toFixed(0)}%`;
  chip.className = 'chip ' + (tempoConf > 0.5 ? 'is-high' : tempoConf > 0.25 ? 'is-mid' : 'is-low');
  $('#keyValue').textContent = a.key.name;
  const kchip = $('#keyChip');
  kchip.textContent = a.key.confidence === 'high' ? t('confHigh') : a.key.confidence === 'medium' ? t('confMid') : t('confLow');
  kchip.className = 'chip ' + (a.key.confidence === 'high' ? 'is-high' : a.key.confidence === 'medium' ? 'is-mid' : 'is-low');
  $('#barsValue').textContent = String(a.bars.length);
  const mq = a.maqam && a.maqam[0];
  $('#maqamValue').textContent = mq ? `${mq.ar} (${mq.tonicName}) · ${t('approxMaqam')}` : '—';

  const grid = $('#barsGrid');
  grid.innerHTML = '';
  a.bars.forEach((b, i) => {
    const el = document.createElement('button');
    el.type = 'button';
    el.className = 'bar' + (b.confidence < 0.45 ? ' is-unsure' : '');
    el.dataset.conf = confClass(b.confidence);
    el.style.setProperty('--i', String(i % 24));
    el.innerHTML = `<span class="bar-num">${b.index}</span><span class="bar-chord">${b.chord}</span>
      <span class="bar-conf"><i style="width:${Math.round(b.confidence * 100)}%"></i></span>`;
    el.title = `${b.start.toFixed(1)}s – ${b.end.toFixed(1)}s · ${Math.round(b.confidence * 100)}%`;
    el.addEventListener('click', () => { const p = $('#player'); p.currentTime = Math.max(0, b.start); p.play(); });
    grid.appendChild(el);
  });

  const unsure = a.bars.filter((b) => b.confidence < 0.45).length;
  $('#tempoNote').textContent = `${a.beats.stable ? t('tempoStable') : t('tempoUnstable')} · ${unsure} ${t('lowConfBars')} · 4/4`;

  const strip = $('#sectionsStrip');
  strip.innerHTML = '';
  for (const s of a.sections) {
    const el = document.createElement('div');
    el.className = 'section-chip';
    el.innerHTML = `<b>${s.label}</b><span>${fmt(s.start)} – ${fmt(s.end)}</span>`;
    strip.appendChild(el);
  }
  if (!a.sections.length) strip.innerHTML = `<p class="hint">${getLang() === 'ar' ? 'مقاطع الأغنية مش واضحة في التسجيل ده.' : 'No clear sections in this recording.'}</p>`;

  const player = $('#player');
  player.ontimeupdate = () => {
    const cur = player.currentTime;
    const idx = a.bars.findIndex((b) => cur >= b.start && cur < b.end);
    [...grid.children].forEach((el, i) => el.classList.toggle('is-playing', i === idx));
  };
}

function orchestrateReveal() {
  const bars = [...document.querySelectorAll('#barsGrid .bar')];
  bars.forEach((el, i) => { el.style.animation = 'none'; void el.offsetWidth; el.style.animation = ''; el.style.setProperty('--i', String(Math.min(i, 16))); });
}

/* ---------------- tab ---------------- */
function wireTab() {
  for (const seg of document.querySelectorAll('.seg')) seg.addEventListener('click', () => setTabSource(seg.dataset.source));
  const drop = $('#sheetDrop');
  const input = $('#sheetInput');
  drop.addEventListener('click', () => input.click());
  drop.addEventListener('keydown', (e) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); input.click(); } });
  input.addEventListener('change', () => { if (input.files[0]) handleSheet(input.files[0]); });
  drop.addEventListener('dragover', (e) => { e.preventDefault(); drop.classList.add('is-drag'); });
  drop.addEventListener('dragleave', () => drop.classList.remove('is-drag'));
  drop.addEventListener('drop', (e) => { e.preventDefault(); drop.classList.remove('is-drag'); if (e.dataTransfer.files[0]) handleSheet(e.dataTransfer.files[0]); });
  $('#tabFromAudioBtn').addEventListener('click', buildTabFromAudio);
  $('#copyTabBtn').addEventListener('click', async () => {
    await navigator.clipboard.writeText($('#tabOutput').textContent);
    $('#copyTabBtn').textContent = t('copied');
    setTimeout(() => { $('#copyTabBtn').textContent = t('copyTab'); }, 1500);
  });
  $('#downloadTabBtn').addEventListener('click', () => { if (state.tab) download(`awtar-tab-${stamp()}.txt`, $('#tabOutput').textContent, 'text/plain'); });
  $('#partSelect').addEventListener('change', () => { if (state.sheet) buildTabFromSheet(state.sheet); });
}

function setTabSource(src) {
  for (const s of document.querySelectorAll('.seg')) {
    const on = s.dataset.source === src;
    s.classList.toggle('is-active', on);
    s.setAttribute('aria-selected', String(on));
  }
  $('#tabFromAudio').hidden = src !== 'audio';
  $('#tabFromSheet').hidden = src !== 'sheet';
}

async function handleSheet(file) {
  $('#tabError').hidden = true;
  try {
    let xml = null, midiBuf = null;
    if (/\.(mid|midi)$/i.test(file.name)) { await ensureMidiLib(); midiBuf = await file.arrayBuffer(); }
    else if (/\.mxl$/i.test(file.name)) { xml = await readMxl(await file.arrayBuffer()); }
    else { xml = await file.text(); }
    if (xml) {
      const parsed = parseMusicXML(xml);
      state.sheet = { ...parsed, name: file.name, kind: 'xml' };
    } else {
      const midi = await parseMidiFile(midiBuf);
      const tracks = midi.tracks.filter((tr) => tr.notes.length);
      if (!tracks.length) throw new Error(getLang() === 'ar' ? 'الملف مفيش فيه نوتات' : 'No notes in that MIDI file');
      const bpm = midi.header.tempos[0]?.bpm ?? 100;
      const beat = 60 / bpm;
      state.sheet = {
        name: file.name, kind: 'midi', bpm,
        parts: tracks.map((tr, i) => ({ id: String(i), name: tr.name || `Track ${i + 1}`, notes: tr.notes.map((n) => ({ startQ: n.time / beat, durQ: n.duration / beat, midi: n.midi })) })),
      };
    }
    const sel = $('#partSelect');
    sel.innerHTML = '';
    state.sheet.parts.forEach((p, i) => {
      const o = document.createElement('option');
      o.value = String(i);
      o.textContent = `${p.name} (${p.notes.length} ${t('notes')})`;
      sel.appendChild(o);
    });
    let best = 0;
    state.sheet.parts.forEach((p, i) => { if (p.notes.length > state.sheet.parts[best].notes.length) best = i; });
    sel.value = String(best);
    $('#partField').hidden = false;
    buildTabFromSheet(state.sheet);
  } catch (err) {
    const box = $('#tabError');
    box.textContent = err.message;
    box.hidden = false;
  }
}

async function ensureMidiLib() {
  if (window.MidiLib && window.MidiLib.Midi) return;
  await new Promise((resolve, reject) => {
    const s = document.createElement('script');
    s.src = 'js/lib/audio-notes.bundle.js';
    s.onload = resolve;
    s.onerror = () => reject(new Error('could not load the MIDI parser'));
    document.head.appendChild(s);
  });
}

function buildTabFromSheet(sheet) {
  const idx = parseInt($('#partSelect').value || '0', 10);
  const part = sheet.parts[idx];
  if (!part) return;
  const bpm = sheet.bpm || 100;
  const beat = 60 / bpm;
  const notes = part.notes.map((n) => ({ midi: n.midi, start: n.startQ * beat, dur: n.durQ * beat }));
  const tab = buildTab(notes, state.instrument, { bpm, startOffset: 0, subdivision: 4, beatsPerBar: 4 });
  state.tab = { ...tab, source: 'sheet', noteCount: notes.length, title: sheet.name };
  renderTabResult();
}

async function buildTabFromAudio() {
  const errBox = $('#tabError');
  errBox.hidden = true;
  if (!state.audio) {
    errBox.textContent = getLang() === 'ar' ? 'مفيش صوت محمّل. ابدأ من «تحليل».' : 'No audio loaded yet. Start in Analyse.';
    errBox.hidden = false;
    return;
  }
  const prog = $('#tabProgress');
  prog.hidden = false;
  $('#tabProgressLabel').textContent = t('transcribing');
  $('#tabProgressFill').style.width = '2%';
  try {
    const notes = await transcribeAudio(state.audio.samples, (p) => { $('#tabProgressFill').style.width = `${Math.round(p * 100)}%`; });
    const bpm = state.analysis?.beats.bpm || 100;
    const startOffset = state.analysis?.beats.beatTimes?.[0] ?? 0;
    const tab = buildTab(notes, state.instrument, { bpm, startOffset, subdivision: 4, beatsPerBar: 4 });
    state.tab = { ...tab, source: 'audio', noteCount: notes.length, title: state.audio.name, detected: notes.length };
    renderTabResult();
    prog.hidden = true;
  } catch (err) {
    prog.hidden = true;
    errBox.textContent = `${t('analysisFailed')}: ${err.message}`;
    errBox.hidden = false;
  }
}

function renderTabResult() {
  if (!state.tab) return;
  const tab = state.tab;
  $('#tabOutput').textContent = renderTabText(tab);
  $('#tabMeta').innerHTML = `
    <span><b>${tab.source === 'audio' ? t('tabFromAudio') : t('tabFromSheet')}</b></span>
    <span><b>${tab.tuning.nameEn}</b> · ${tab.tuning.labels.join(' ')}</span>
    <span><b>${tab.bars}</b> ${t('bars')}</span>
    <span><b>${tab.noteCount ?? 0}</b> ${t('notes')}</span>
    <span>${Math.round(tab.bpm)} BPM · 1/16</span>`;
  const warn = $('#tabWarnings');
  const msgs = [];
  if (tab.unplaced?.length) msgs.push(`${tab.unplaced.length} ${t('unplaced')}`);
  if (tab.source === 'audio') msgs.push(t('tabAudioLimit'));
  warn.hidden = !msgs.length;
  warn.textContent = msgs.join(' · ');
  $('#tabResult').hidden = false;
}

/* ---------------- maqam reference ---------------- */
function renderMaqamat() {
  const list = $('#maqamList');
  if (!list || !state.maqamat.length) return;
  const q = ($('#maqamSearch')?.value || '').trim().toLowerCase();
  list.innerHTML = '';
  const tun = TUNINGS[state.instrument];
  for (const m of state.maqamat) {
    if (q && !(m.ar.includes(q) || m.en.toLowerCase().includes(q) || m.id.includes(q))) continue;
    const pcs = m.degrees.map((d) => pcOf(d.note));
    const rootPc = pcs[0];
    const card = document.createElement('article');
    card.className = 'maqam-card';
    const notesHtml = m.degrees.map((d) => {
      const quarter = Math.abs(d.cents) > 30;
      const sign = d.cents > 0 ? '+' : '';
      return `<span class="note-pill${quarter ? ' is-quarter' : ''}">${d.note}<small>${sign}${Math.round(d.cents)}¢</small></span>`;
    }).join('');
    let fb = '<div class="fretboard">';
    tun.strings.forEach((open, si) => {
      fb += '<div class="fret-row">';
      fb += `<span class="fret-label">${tun.labels[si]}</span>`;
      for (let fret = 0; fret <= 12; fret++) {
        const pc = (open + fret) % 12;
        const inScale = pcs.includes(pc);
        const isRoot = pc === rootPc;
        fb += `<span class="fret-cell${isRoot ? ' is-root' : inScale ? ' in-scale' : ''}">${inScale ? fret : ''}</span>`;
      }
      fb += '</div>';
    });
    fb += '</div>';
    card.innerHTML = `
      <div class="maqam-head">
        <span class="maqam-ar">${m.ar}</span>
        <span class="maqam-en">${m.en}</span>
        <a class="maqam-en" href="${m.source}" target="_blank" rel="noopener">maqamworld ↗</a>
      </div>
      <div class="maqam-notes">${notesHtml}</div>
      ${fb}`;
    list.appendChild(card);
  }
  if (!list.children.length) list.innerHTML = `<p class="hint">${getLang() === 'ar' ? 'مفيش نتايج.' : 'No matches.'}</p>`;
}

function pcOf(note) {
  const map = { 'C': 0, 'C#': 1, 'D♭': 1, 'D': 2, 'D#': 3, 'E♭': 3, 'E': 4, 'F': 5, 'F#': 6, 'G♭': 6, 'G': 7, 'G#': 8, 'A♭': 8, 'A': 9, 'A#': 10, 'B♭': 10, 'B': 11 };
  return map[note] ?? 0;
}
document.addEventListener('input', (e) => { if (e.target.id === 'maqamSearch') renderMaqamat(); });

/* ---------------- misc ---------------- */
function wireOffline() {
  const banner = $('#offlineBanner');
  banner.hidden = true;
  window.addEventListener('offline', () => { banner.hidden = false; });
  window.addEventListener('online', () => { banner.hidden = true; });
  if (navigator.onLine === false) banner.hidden = false;
}
function fmt(sec) { const m = Math.floor(sec / 60), s = Math.floor(sec % 60); return `${m}:${String(s).padStart(2, '0')}`; }
function stamp() { return new Date().toISOString().slice(0, 16).replace(/[:T]/g, '-'); }
function download(name, text, type) {
  const blob = new Blob([text], { type: type + ';charset=utf-8' });
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = name;
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 4000);
}

/* ---------------- settings ---------------- */
function wireSettings() {
  const dlg = $('#settingsDialog');
  $('#settingsBtn').addEventListener('click', () => dlg.showModal());
  $('#settingsClose').addEventListener('click', () => dlg.close());

  const refSel = $('#refPitch');
  const savedRef = localStorage.getItem('awtar-ref') || '440';
  refSel.value = savedRef;
  refSel.addEventListener('change', () => {
    localStorage.setItem('awtar-ref', refSel.value);
    document.dispatchEvent(new CustomEvent('awtar-ref', { detail: Number(refSel.value) }));
  });

  const motion = $('#reducedMotion');
  const setMotion = (on) => {
    motion.setAttribute('aria-checked', String(on));
    document.documentElement.dataset.reduced = String(on);
    localStorage.setItem('awtar-reduced', String(on));
  };
  setMotion(localStorage.getItem('awtar-reduced') === 'true' || window.matchMedia('(prefers-reduced-motion: reduce)').matches);
  motion.addEventListener('click', () => setMotion(motion.getAttribute('aria-checked') !== 'true'));

  const theme = $('#themeToggle');
  const setTheme = (on) => {
    theme.setAttribute('aria-checked', String(on));
    if (on) document.documentElement.dataset.theme = 'light'; else delete document.documentElement.dataset.theme;
    localStorage.setItem('awtar-theme', on ? 'light' : 'dark');
  };
  setTheme(localStorage.getItem('awtar-theme') === 'light');
  theme.addEventListener('click', () => setTheme(theme.getAttribute('aria-checked') !== 'true'));
}

/* ---------------- library: IndexedDB, this device only ---------------- */
const DB_NAME = 'awtar-library';
function openDB() {
  return new Promise((resolve, reject) => {
    const req = indexedDB.open(DB_NAME, 1);
    req.onupgradeneeded = () => { if (!req.result.objectStoreNames.contains('songs')) req.result.createObjectStore('songs', { keyPath: 'id' }); };
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error);
  });
}
async function libPut(rec) {
  const db = await openDB();
  return new Promise((res, rej) => {
    const tx = db.transaction('songs', 'readwrite');
    tx.objectStore('songs').put(rec);
    tx.oncomplete = () => res();
    tx.onerror = () => rej(tx.error);
  });
}
async function libAll() {
  const db = await openDB();
  return new Promise((res, rej) => {
    const tx = db.transaction('songs', 'readonly');
    const req = tx.objectStore('songs').getAll();
    req.onsuccess = () => res(req.result || []);
    req.onerror = () => rej(req.error);
  });
}
async function libDelete(id) {
  const db = await openDB();
  return new Promise((res, rej) => {
    const tx = db.transaction('songs', 'readwrite');
    tx.objectStore('songs').delete(id);
    tx.oncomplete = () => res();
    tx.onerror = () => rej(tx.error);
  });
}

function wireLibrary() {
  $('#saveLibBtn').addEventListener('click', async () => {
    if (!state.audio || !state.analysis) return;
    const a = state.analysis;
    const rec = {
      id: `song-${Date.now()}`,
      name: state.audio.name || 'recording',
      date: new Date().toISOString(),
      bpm: a.beats.bpm, key: a.key.name,
      duration: a.duration,
      analysis: { bars: a.bars, chords: a.chords, beats: a.beats, key: a.key, sections: a.sections, profile: a.profile, duration: a.duration, maqam: a.maqam },
    };
    try {
      const res = await fetch($('#player').src);
      rec.blob = await res.blob();
      await libPut(rec);
      $('#saveLibBtn').textContent = t('saved');
      setTimeout(() => { $('#saveLibBtn').textContent = t('saveToLib'); }, 1600);
      renderLibrary();
    } catch (err) {
      showAnalyzeError(`${t('analysisFailed')}: ${err.message}`);
    }
  });
  renderLibrary();
}

async function renderLibrary() {
  const list = $('#libList');
  if (!list) return;
  const items = (await libAll()).sort((a, b) => (a.date < b.date ? 1 : -1));
  list.innerHTML = '';
  $('#libEmpty').hidden = items.length > 0;
  for (const it of items) {
    const el = document.createElement('div');
    el.className = 'lib-item';
    el.innerHTML = `<div><b>${it.name}</b><div class="lib-meta">${Math.round(it.bpm || 0)} BPM · ${it.key || '—'} · ${fmt(it.duration || 0)} · ${new Date(it.date).toLocaleDateString()}</div></div>
      <div class="row-actions" style="margin:0"><button class="btn" type="button">${t('open')}</button><button class="btn btn-danger" type="button">${t('del')}</button></div>`;
    const [openBtn, delBtn] = el.querySelectorAll('button');
    openBtn.addEventListener('click', async () => {
      try {
        const buf = await it.blob.arrayBuffer();
        const { samples } = await decodeToMono(buf);
        state.audio = { samples, duration: it.duration, name: it.name };
        state.analysis = it.analysis;
        $('#player').src = URL.createObjectURL(it.blob);
        renderAnalysis(it.analysis);
        $('#analyzeResult').hidden = false;
        switchStation('analyze');
      } catch (err) {
        showAnalyzeError(`${t('analysisFailed')}: ${err.message}`);
      }
    });
    delBtn.addEventListener('click', async () => { await libDelete(it.id); renderLibrary(); });
    list.appendChild(el);
  }
}
