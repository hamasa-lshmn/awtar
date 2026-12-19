"""Render public-domain scores to audio, with the chords labelled from the notes themselves.

The point of this file: the app's chord stage has only ever been measured against signals it was
tuned on. This builds material it was not tuned on — real music, public domain, with labels taken
from the score's own notes rather than from a chart someone typed.

Source: OpenScore Lieder (https://github.com/OpenScore/Lieder), CC0 1.0. The music is public domain;
the encodings are CC0. Each output folder records the source path and licence.

Usage:
    python3 tools/render_corpus.py <scores-dir> <out-dir> [--limit N]

Writes, per piece:
    <out>/<id>.wav           mono 22050 Hz
    <out>/<id>.json          tempo, key, bar length, and one chord label per bar
    <out>/manifest.json      every piece with its source, licence, timbre and tempo
"""
import json
import math
import os
import sys
import wave
import xml.etree.ElementTree as ET

SR = 22050

# A bar is a label only if one chord explains most of its notes. Below this the bar is chromatic
# passing motion or an arpeggio with no chord, and no chart could be right about it.
MIN_CONFIDENCE = 0.55

STEPS = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11}
NAMES = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B']

# chord templates: pitch-class offsets from the root
TEMPLATES = {
    '': [0, 4, 7],
    'm': [0, 3, 7],
    'dim': [0, 3, 6],
    'aug': [0, 4, 8],
    '7': [0, 4, 7, 10],
    'maj7': [0, 4, 7, 11],
    'm7': [0, 3, 7, 10],
}
# the seventh is worth less than the triad: a passing note is not a chord tone
WEIGHTS = {'': [1, 1, 1], 'm': [1, 1, 1], 'dim': [1, 1, 1], 'aug': [1, 1, 1],
           '7': [1, 1, 0.8, 0.55], 'maj7': [1, 1, 0.8, 0.55], 'm7': [1, 1, 0.8, 0.55]}


def tag(e):
    return e.tag.split('}')[-1]


def text(e, name, default=None):
    found = e.find(name)
    return found.text if found is not None and found.text is not None else default


def parse_score(path):
    """Notes of every part, in quarter-note time from the start of the piece."""
    root = ET.parse(path).getroot()
    parts = [p for p in root if tag(p) == 'part']
    notes = []
    tempos = []
    fifths = None
    mode = None
    beats = 4
    beat_type = 4
    transpose = 0

    for part in parts:
        div = 1
        pos = 0.0          # in divisions, from the start of the part
        last_onset = 0.0
        open_ties = {}
        for measure in part:
            if tag(measure) != 'measure':
                continue
            measure_start = pos
            for el in measure:
                t = tag(el)
                if t == 'attributes':
                    d = text(el, 'divisions')
                    if d:
                        div = int(d)
                    key = el.find('key')
                    if key is not None:
                        f = text(key, 'fifths')
                        if f is not None:
                            fifths = int(f)
                        m = text(key, 'mode')
                        if m:
                            mode = m
                    time = el.find('time')
                    if time is not None:
                        b = text(time, 'beats')
                        bt = text(time, 'beat-type')
                        if b and bt:
                            beats, beat_type = int(b), int(bt)
                    tr = el.find('transpose')
                    if tr is not None:
                        c = text(tr, 'chromatic')
                        if c:
                            transpose = int(c)
                elif t == 'sound':
                    if el.get('tempo'):
                        tempos.append(float(el.get('tempo')))
                elif t == 'direction':
                    snd = el.find('.//sound')
                    if snd is not None and snd.get('tempo'):
                        tempos.append(float(snd.get('tempo')))
                    met = el.find('.//metronome')
                    if met is not None:
                        per = text(met, 'per-minute')
                        unit = met.find('beat-unit')
                        if per and unit is not None:
                            base = {'whole': 4, 'half': 2, 'quarter': 1,
                                    'eighth': 0.5, '16th': 0.25}.get(tag(unit), 1)
                            try:
                                tempos.append(float(per) * base)
                            except ValueError:
                                pass
                elif t == 'backup':
                    d = text(el, 'duration')
                    if d:
                        pos -= int(d)
                elif t == 'forward':
                    d = text(el, 'duration')
                    if d:
                        pos += int(d)
                elif t == 'note':
                    dur = int(text(el, 'duration', '0') or 0)
                    is_chord = el.find('chord') is not None
                    is_rest = el.find('rest') is not None
                    is_grace = el.find('grace') is not None
                    onset = last_onset if is_chord else pos
                    if not is_chord:
                        last_onset = pos
                        pos += dur
                    if is_grace or is_rest or dur <= 0:
                        continue
                    pitch = el.find('pitch')
                    if pitch is None:
                        continue
                    step = text(pitch, 'step', 'C')
                    alter = int(text(pitch, 'alter', '0') or 0)
                    octave = int(text(pitch, 'octave', '4'))
                    midi = 12 * (octave + 1) + STEPS[step] + alter + transpose
                    start = onset / div
                    length = dur / div
                    tie = el.find('tie')
                    if tie is not None and tie.get('type') == 'stop':
                        # a tied continuation: extend the note it continues
                        key = (midi, part.get('id'))
                        if key in open_ties:
                            n = open_ties.pop(key)
                            n['dur'] += length
                            if tie.get('type') == 'stop':
                                pass
                            continue
                    if tie is not None and tie.get('type') == 'start':
                        n = {'start': start, 'dur': length, 'midi': midi, 'part': part.get('id')}
                        open_ties[(midi, part.get('id'))] = n
                        notes.append(n)
                        continue
                    notes.append({'start': start, 'dur': length, 'midi': midi, 'part': part.get('id')})
            if pos < measure_start:   # a malformed backup: keep the timeline moving forward
                pos = measure_start
    tempo = tempos[0] if tempos else 100.0
    bar_quarters = beats * 4.0 / beat_type
    return {
        'notes': notes,
        'tempo': tempo,
        'fifths': fifths if fifths is not None else 0,
        'mode': mode,
        'bar_quarters': bar_quarters,
        'beats': beats,
        'beat_type': beat_type,
        'length_quarters': max((n['start'] + n['dur'] for n in notes), default=0),
    }


def chord_of(pcs, bass_pc):
    """The chord a set of sounding pitch classes spells, with the bass deciding ties."""
    best = None
    for root in range(12):
        for quality, offsets in TEMPLATES.items():
            template = [(root + o) % 12 for o in offsets]
            weights = WEIGHTS[quality]
            score = 0.0
            for pc, w in zip(template, weights):
                score += pcs.get(pc, 0.0) * w
            # notes that are not in the chord cost something: they are passing tones, not harmony
            outside = sum(v for pc, v in pcs.items() if pc not in template)
            total = sum(pcs.values()) or 1.0
            score = score / total - 0.55 * (outside / total)
            if root == bass_pc:
                score += 0.18      # the bass is the root far more often than not
            if best is None or score > best[0]:
                best = (score, root, quality)
    return best[1], best[2], best[0]


def label_bars(parsed):
    notes = parsed['notes']
    bq = parsed['bar_quarters']
    bars = int(math.ceil(parsed['length_quarters'] / bq - 1e-6))
    labels = []
    for b in range(bars):
        t0, t1 = b * bq, (b + 1) * bq
        pcs = {}
        bass = None
        bass_time = -1.0
        for n in notes:
            overlap = min(t1, n['start'] + n['dur']) - max(t0, n['start'])
            if overlap <= 0:
                continue
            pc = n['midi'] % 12
            pcs[pc] = pcs.get(pc, 0.0) + overlap
            if bass is None or n['midi'] < bass:
                bass = n['midi']
                bass_time = n['start']
        if not pcs or bass is None:
            labels.append(None)
            continue
        root, quality, score = chord_of(pcs, bass % 12)
        # only bars whose harmony is actually a chord are labels: a bar of chromatic passing motion
        # has no chord to be right or wrong about, and counting it would be measuring noise
        if score < MIN_CONFIDENCE:
            labels.append(None)
            continue
        labels.append({'bar': b + 1, 'start': t0, 'end': t0 + bq,
                       'chord': NAMES[root] + quality, 'score': round(score, 3)})
    return labels


MAJOR_BY_FIFTHS = {0: 'C', 1: 'G', 2: 'D', 3: 'A', 4: 'E', 5: 'B', 6: 'F#', 7: 'C#',
                   -1: 'F', -2: 'Bb', -3: 'Eb', -4: 'Ab', -5: 'Db', -6: 'Gb', -7: 'Cb'}
MINOR_BY_FIFTHS = {0: 'A', 1: 'E', 2: 'B', 3: 'F#', 4: 'C#', 5: 'G#', 6: 'D#', 7: 'A#',
                   -1: 'D', -2: 'G', -3: 'C', -4: 'F', -5: 'Bb', -6: 'Eb', -7: 'Ab'}


def key_of(parsed, labels):
    """The key the piece is in: the signature, with major/minor decided by the notes."""
    fifths = parsed['fifths']
    major_pc = (fifths * 7) % 12
    counts = {}
    for lab in labels:
        if not lab:
            continue
        root = NAMES.index(''.join(c for c in lab['chord'] if c in 'ABCDEFG#'))
        counts[root] = counts.get(root, 0) + 1
    minor_pc = (major_pc + 9) % 12
    # a piece is minor if its tonic minor chord is used and its major third is rare
    minor_score = counts.get(minor_pc, 0)
    major_score = counts.get(major_pc, 0)
    is_minor = minor_score > major_score
    tonic = minor_pc if is_minor else major_pc
    table = MINOR_BY_FIFTHS if is_minor else MAJOR_BY_FIFTHS
    name = table.get(fifths, NAMES[tonic])
    return {'root': tonic, 'mode': 'minor' if is_minor else 'major',
            'label': name + (' minor' if is_minor else ' major')}


def render(parsed, timbre, path):
    """Additive render of every note. Numpy, because a pure-Python loop over samples takes minutes
    per piece and this has to run for a couple of dozen of them."""
    import numpy as np
    sec_per_quarter = 60.0 / parsed['tempo']
    total_q = parsed['length_quarters'] + 4
    n = int(total_q * sec_per_quarter * SR) + SR // 2
    buf = np.zeros(n, dtype=np.float32)

    for note in parsed['notes']:
        midi = note['midi']
        if midi < 21 or midi > 108:
            continue
        f0 = 440.0 * 2 ** ((midi - 69) / 12.0)
        start = int(note['start'] * sec_per_quarter * SR)
        dur = max(0.06, note['dur'] * sec_per_quarter)
        if timbre == 'piano':
            length, decay = min(dur * 2.2, 4.0), 2.6
            harmonics = [1.0, 0.42, 0.24, 0.14, 0.08, 0.05]
        elif timbre == 'guitar':
            length, decay = min(dur * 1.6, 2.6), 3.6
            harmonics = [1.0, 0.5, 0.34, 0.18, 0.11, 0.07]
        elif timbre == 'organ':
            length, decay = dur * 1.05, 0.35
            harmonics = [1.0, 0.0, 0.55, 0.0, 0.3, 0.0]
        else:
            length, decay = dur * 1.15, 0.5
            harmonics = [1.0, 0.55, 0.38, 0.22, 0.14, 0.08]
        count = min(int(length * SR), n - start)
        if count <= 0 or start >= n:
            continue
        t = np.arange(count, dtype=np.float32) / SR
        attack = 0.012 if timbre != 'strings' else 0.09
        env = np.exp(-decay * t) * np.minimum(1.0, t / attack)
        voice = np.zeros(count, dtype=np.float32)
        for h, hw in enumerate(harmonics, start=1):
            if hw <= 0 or f0 * h > SR / 2 - 200:
                continue
            voice += (0.16 * hw) * np.sin(2 * np.pi * f0 * h * t)
        buf[start:start + count] += voice * env
    peak = float(np.max(np.abs(buf))) or 1.0
    pcm = np.clip(buf * (0.9 / peak), -1.0, 1.0)
    frames = (pcm * 32767).astype('<i2').tobytes()
    with wave.open(path, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(frames)


def main():
    scores_dir = sys.argv[1]
    out_dir = sys.argv[2]
    limit = None
    if '--limit' in sys.argv:
        limit = int(sys.argv[sys.argv.index('--limit') + 1])
    os.makedirs(out_dir, exist_ok=True)
    files = sorted(f for f in os.listdir(scores_dir) if f.endswith(('.xml', '.musicxml')))
    if limit:
        files = files[:limit]
    manifest = []
    timbres = ['piano', 'guitar', 'strings', 'organ']
    for i, name in enumerate(files):
        path = os.path.join(scores_dir, name)
        pid = os.path.splitext(name)[0]
        try:
            parsed = parse_score(path)
        except Exception as e:                      # a score this renderer cannot read
            print(f'{pid}: skipped ({e})')
            continue
        if parsed['length_quarters'] < 20:
            print(f'{pid}: skipped (too short)')
            continue
        labels = label_bars(parsed)
        if sum(1 for l in labels if l) < 6:
            print(f'{pid}: skipped (no harmony found)')
            continue
        coverage = sum(1 for l in labels if l) / max(1, len(labels))
        timbre = timbres[i % len(timbres)]
        wav = os.path.join(out_dir, pid + '.wav')
        render(parsed, timbre, wav)
        key = key_of(parsed, labels)
        meta = {
            'id': pid,
            'source': f'OpenScore/Lieder scores/{name}',
            'licence': 'CC0-1.0 (OpenScore Lieder encoding; the music is public domain)',
            'tempo': round(parsed['tempo'], 1),
            'barQuarters': parsed['bar_quarters'],
            'beats': parsed['beats'],
            'beatType': parsed['beat_type'],
            'key': key,
            'timbre': timbre,
            'bars': [l for l in labels if l],
            'coverage': round(coverage, 3),
        }
        with open(os.path.join(out_dir, pid + '.json'), 'w') as f:
            json.dump(meta, f, indent=1)
        manifest.append({'id': pid, 'timbre': timbre, 'bpm': meta['tempo'], 'key': key['label'],
                         'bars': len(meta['bars']), 'coverage': meta['coverage'],
                         'source': meta['source'], 'licence': meta['licence']})
        print(f'{pid}: {key["label"]}, {meta["tempo"]:.0f} BPM, {len(meta["bars"])} labelled bars '
              f'of {len(labels)} ({100 * coverage:.0f}%), {timbre}')
    with open(os.path.join(out_dir, 'manifest.json'), 'w') as f:
        json.dump(manifest, f, indent=1)
    print(f'\n{len(manifest)} pieces rendered')


if __name__ == '__main__':
    main()
