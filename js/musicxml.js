// MusicXML (.xml/.musicxml/.mxl) -> note lists. Own parser on the browser's DOMParser.
function text(el, tag) {
  const n = el.getElementsByTagName(tag)[0];
  return n ? n.textContent.trim() : '';
}
const STEP = { C: 0, D: 2, E: 4, F: 5, G: 7, A: 9, B: 11 };

export function parseMusicXML(xmlString) {
  const doc = new DOMParser().parseFromString(xmlString, 'application/xml');
  if (doc.getElementsByTagName('parsererror').length) throw new Error('MusicXML could not be parsed');
  const root = doc.documentElement;
  if (root.nodeName !== 'score-partwise') throw new Error('Only score-partwise MusicXML is supported (this file is ' + root.nodeName + ')');
  const partNames = {};
  for (const sp of Array.from(doc.getElementsByTagName('score-part'))) partNames[sp.getAttribute('id')] = text(sp, 'part-name') || sp.getAttribute('id');
  const parts = [];
  let tempo = null;
  for (const part of Array.from(doc.getElementsByTagName('part'))) {
    const id = part.getAttribute('id');
    let divisions = 1;
    let time = 0;
    const notes = [];
    let lastStart = 0;
    for (const measure of Array.from(part.children).filter((c) => c.nodeName === 'measure')) {
      for (const el of Array.from(measure.children)) {
        if (el.nodeName === 'attributes') {
          const d = text(el, 'divisions');
          if (d) divisions = parseInt(d, 10) || divisions;
        }
        if (el.nodeName === 'direction' || el.nodeName === 'sound') {
          const snd = el.getElementsByTagName('sound')[0] || (el.nodeName === 'sound' ? el : null);
          const t = snd && snd.getAttribute('tempo');
          if (t && !tempo) tempo = parseFloat(t);
        }
        if (el.nodeName !== 'note') continue;
        const durDiv = parseInt(text(el, 'duration') || '0', 10);
        const isChord = !!el.getElementsByTagName('chord')[0];
        const isRest = !!el.getElementsByTagName('rest')[0];
        const isGrace = !!el.getElementsByTagName('grace')[0];
        const startDiv = isChord ? lastStart : time;
        if (!isChord) { lastStart = time; time += durDiv; }
        if (isRest || isGrace) continue;
        const p = el.getElementsByTagName('pitch')[0];
        if (!p) continue;
        const step = text(p, 'step');
        const alter = parseFloat(text(p, 'alter') || '0');
        const octave = parseInt(text(p, 'octave') || '4', 10);
        const midi = (octave + 1) * 12 + (STEP[step] ?? 0) + alter;
        const voice = text(el, 'voice') || '1';
        const staff = text(el, 'staff') || '1';
        const tieEls = Array.from(el.getElementsByTagName('tie')).map((t) => t.getAttribute('type'));
        notes.push({ startDiv, durDiv, midi, voice, staff, tieStart: tieEls.includes('start'), tieStop: tieEls.includes('stop') });
      }
    }
    const merged = [];
    for (const n of notes) {
      const prev = merged.find((m) => m.midi === n.midi && m.voice === n.voice && m.staff === n.staff && n.tieStop && Math.abs(m.startDiv + m.durDiv - n.startDiv) <= 1);
      if (prev) { prev.durDiv += n.durDiv; prev.tieStart = n.tieStart; continue; }
      merged.push({ ...n });
    }
    parts.push({
      id, name: partNames[id] || id, divisions,
      notes: merged.map((n) => ({ startQ: n.startDiv / divisions, durQ: Math.max(0.05, n.durDiv / divisions), midi: n.midi, voice: n.voice, staff: n.staff })),
    });
  }
  if (!parts.length) throw new Error('No parts found in this MusicXML file');
  return { parts, tempo };
}

export async function readMxl(buffer) {
  const dv = new DataView(buffer);
  let eocd = -1;
  for (let i = buffer.byteLength - 22; i >= Math.max(0, buffer.byteLength - 66000); i--) {
    if (dv.getUint32(i, true) === 0x06054b50) { eocd = i; break; }
  }
  if (eocd < 0) throw new Error('Not a valid .mxl (zip) file');
  const count = dv.getUint16(eocd + 10, true);
  let off = dv.getUint32(eocd + 16, true);
  const entries = [];
  for (let i = 0; i < count; i++) {
    if (dv.getUint32(off, true) !== 0x02014b50) break;
    const method = dv.getUint16(off + 10, true);
    const compSize = dv.getUint32(off + 20, true);
    const nameLen = dv.getUint16(off + 28, true);
    const extraLen = dv.getUint16(off + 30, true);
    const commentLen = dv.getUint16(off + 32, true);
    const localOff = dv.getUint32(off + 42, true);
    const name = new TextDecoder().decode(new Uint8Array(buffer, off + 46, nameLen));
    entries.push({ name, method, compSize, localOff });
    off += 46 + nameLen + extraLen + commentLen;
  }
  const container = entries.find((e) => e.name === 'META-INF/container.xml');
  let target = null;
  if (container) {
    const xml = await extract(container);
    const m = /full-path="([^"]+)"/.exec(xml);
    if (m) target = entries.find((e) => e.name === m[1]);
  }
  if (!target) target = entries.find((e) => /\.(xml|musicxml)$/i.test(e.name) && !e.name.startsWith('META-INF'));
  if (!target) throw new Error('No score found inside the .mxl file');
  return await extract(target);

  async function extract(entry) {
    const local = entry.localOff;
    const nameLen = dv.getUint16(local + 26, true);
    const extraLen = dv.getUint16(local + 28, true);
    const dataStart = local + 30 + nameLen + extraLen;
    const bytes = new Uint8Array(buffer, dataStart, entry.compSize);
    if (entry.method === 0) return new TextDecoder().decode(bytes);
    if (typeof DecompressionStream === 'undefined') throw new Error('This browser cannot unzip .mxl files');
    const ds = new DecompressionStream('deflate-raw');
    const stream = new Blob([bytes]).stream().pipeThrough(ds);
    return await new Response(stream).text();
  }
}
