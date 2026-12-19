"""A guitar-shaped corpus: strummed progressions whose chords are known because we wrote them.

The Lieder corpus is piano and voice, which is not what the app is for. This one is what the app is
for: a guitar, strummed, one chord to a bar, in keys and tempos a learner actually plays. The labels
are exact by construction — they are the progression the audio was built from.

Usage:
    python3 tools/guitar_corpus.py /tmp/guitar

Writes <id>.wav and <id>.json in the same shape as tools/render_corpus.py, so
`dart run tools/real_corpus.dart /tmp/guitar` measures it.
"""
import json
import math
import os
import sys
import wave

import numpy as np

SR = 22050
NAMES = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B']

# open strings, low to high, as MIDI notes (standard tuning)
OPEN = [40, 45, 50, 55, 59, 64]

# a few shapes per chord: string -> fret (None = muted)
SHAPES = {
    'C': [None, 3, 2, 0, 1, 0], 'Cmaj7': [None, 3, 2, 0, 0, 0], 'C7': [None, 3, 2, 3, 1, 0],
    'D': [None, None, 0, 2, 3, 2], 'Dm': [None, None, 0, 2, 3, 1], 'D7': [None, None, 0, 2, 1, 2],
    'Dm7': [None, None, 0, 2, 1, 1], 'Dmaj7': [None, None, 0, 2, 2, 2],
    'E': [0, 2, 2, 1, 0, 0], 'Em': [0, 2, 2, 0, 0, 0], 'E7': [0, 2, 0, 1, 0, 0],
    'Em7': [0, 2, 0, 0, 0, 0], 'Emaj7': [0, 2, 1, 1, 0, 0],
    'F': [1, 3, 3, 2, 1, 1], 'Fm': [1, 3, 3, 1, 1, 1], 'F7': [1, 3, 1, 2, 1, 1],
    'Fmaj7': [None, None, 3, 2, 1, 0], 'Fm7': [1, 3, 1, 1, 1, 1],
    'G': [3, 2, 0, 0, 0, 3], 'Gm': [3, 5, 5, 3, 3, 3], 'G7': [3, 2, 0, 0, 0, 1],
    'Gmaj7': [3, 2, 0, 0, 0, 2], 'Gm7': [3, 5, 3, 3, 3, 3],
    'A': [None, 0, 2, 2, 2, 0], 'Am': [None, 0, 2, 2, 1, 0], 'A7': [None, 0, 2, 0, 2, 0],
    'Am7': [None, 0, 2, 0, 1, 0], 'Amaj7': [None, 0, 2, 1, 2, 0],
    'B': [None, 2, 4, 4, 4, 2], 'Bm': [None, 2, 4, 4, 3, 2], 'B7': [None, 2, 1, 2, 0, 2],
    'Bm7': [None, 2, 0, 2, 0, 2], 'Bmaj7': [None, 2, 4, 3, 4, 2],
    'Bb': [None, 1, 3, 3, 3, 1], 'Bbm': [None, 1, 3, 3, 2, 1], 'Bb7': [None, 1, 3, 1, 3, 1],
    'Eb': [None, 6, 5, 3, 4, 3], 'Ebm': [None, 6, 5, 3, 4, 2], 'Ab': [4, 6, 6, 5, 4, 4],
    'Abm': [4, 6, 6, 4, 4, 4], 'Db': [None, 4, 6, 6, 6, 4], 'Dbm': [None, 4, 6, 6, 5, 4],
    'Gb': [2, 4, 4, 3, 2, 2], 'F#m': [2, 4, 4, 2, 2, 2], 'C#m': [None, 4, 6, 6, 5, 4],
    'Bbdim': [None, 1, 2, 3, 2, None], 'Cdim': [None, 3, 4, 5, 4, None],
    'Fdim': [None, None, 3, 4, 2, None], 'Gdim': [None, None, 5, 6, 4, None],
    'Adim': [None, 0, 1, 2, 1, None], 'Ddim': [None, None, 0, 1, 3, 1],
    # the chords the wide-vocabulary experiment needs: a corpus cannot reward a sus or an add9
    # unless it contains one
    'Asus2': [None, 0, 2, 2, 0, 0], 'Asus4': [None, 0, 2, 2, 3, 0],
    'Dsus2': [None, None, 0, 2, 3, 0], 'Dsus4': [None, None, 0, 2, 3, 3],
    'Esus4': [0, 2, 2, 2, 0, 0], 'Gsus4': [3, 3, 0, 0, 1, 3],
    'Csus2': [None, 3, 0, 0, 1, 3], 'A6': [None, 0, 2, 2, 2, 2],
    'C6': [None, 3, 2, 2, 1, 0], 'G6': [3, 2, 0, 0, 0, 0],
    'E6': [0, 2, 2, 1, 2, 0], 'D6': [None, None, 0, 2, 0, 2],
    'Cadd9': [None, 3, 2, 0, 3, 0], 'Dadd9': [None, None, 0, 2, 3, 0],
    'Gadd9': [3, 2, 0, 2, 0, 3], 'Aadd9': [None, 0, 2, 4, 2, 0],
    'Emadd9': [0, 2, 2, 0, 0, 2], 'Amadd9': [None, 0, 2, 2, 1, 0],
}

# progressions that use the chords a wide vocabulary is supposed to name
EXTENDED = {
    'sus_vamp': ['A', 'Asus4', 'A', 'Asus4', 'A', 'Asus2', 'A', 'Asus4'],
    'sus_folk': ['D', 'Dsus4', 'D', 'Dsus2', 'G', 'Gsus4', 'D', 'Dsus4'],
    'sus_pop': ['E', 'Esus4', 'A', 'Asus2', 'C', 'Csus2', 'G', 'Gsus4'],
    'sixth_swing': ['A6', 'D6', 'A6', 'E6', 'A6', 'D6', 'A6', 'E6'],
    'sixth_pop': ['C6', 'A6', 'G6', 'E6', 'C6', 'A6', 'D6', 'G6'],
    'add9_pop': ['Cadd9', 'G', 'Aadd9', 'E', 'Dadd9', 'A', 'Cadd9', 'G'],
    'add9_ballad': ['Gadd9', 'Dadd9', 'Emadd9', 'Cadd9', 'Gadd9', 'Dadd9', 'Cadd9', 'D'],
}

# progressions, as scale degrees of the key: (major, [degrees])
PROGRESSIONS = {
    'pop_i_v_vi_iv': [('I', 0), ('V', 0), ('vi', 0), ('IV', 0)],
    'doo_wop': [('I', 0), ('vi', 0), ('IV', 0), ('V', 0)],
    'fifties': [('I', 0), ('vi', 0), ('ii', 0), ('V', 0)],
    'blues12': [('I7', 0), ('I7', 0), ('I7', 0), ('I7', 0), ('IV7', 0), ('IV7', 0),
                ('I7', 0), ('I7', 0), ('V7', 0), ('IV7', 0), ('I7', 0), ('V7', 0)],
    'minor_loop': [('i', 1), ('VI', 1), ('III', 1), ('VII', 1)],
    'andalusian': [('i', 1), ('VII', 1), ('VI', 1), ('V', 1)],
    'jazz_251': [('ii7', 0), ('V7', 0), ('Imaj7', 0), ('Imaj7', 0)],
    'folk_modal': [('I', 0), ('bVII', 0), ('IV', 0), ('I', 0)],
    'descending': [('I', 0), ('V', 0), ('vi', 0), ('iii', 0), ('IV', 0), ('I', 0), ('IV', 0), ('V', 0)],
}

# progressions that change chord inside the bar: (chord, bar, start beat, end beat)
SPLIT = {
    'half_bar_pop': [
        ('C', 0, 0, 2), ('G', 0, 2, 4), ('Am', 1, 0, 2), ('F', 1, 2, 4),
        ('C', 2, 0, 2), ('G', 2, 2, 4), ('F', 3, 0, 2), ('G', 3, 2, 4),
        ('Am', 4, 0, 2), ('Em', 4, 2, 4), ('F', 5, 0, 2), ('C', 5, 2, 4),
        ('Dm', 6, 0, 2), ('G', 6, 2, 4), ('C', 7, 0, 2), ('C', 7, 2, 4),
    ],
    'half_bar_blues': [
        ('A7', 0, 0, 2), ('D7', 0, 2, 4), ('A7', 1, 0, 2), ('A7', 1, 2, 4),
        ('D7', 2, 0, 2), ('D7', 2, 2, 4), ('A7', 3, 0, 2), ('A7', 3, 2, 4),
        ('E7', 4, 0, 2), ('D7', 4, 2, 4), ('A7', 5, 0, 2), ('E7', 5, 2, 4),
    ],
    'quarter_bar_pop': [
        ('C', 0, 0, 1), ('G', 0, 1, 2), ('Am', 0, 2, 3), ('F', 0, 3, 4),
        ('C', 1, 0, 1), ('G', 1, 1, 2), ('Am', 1, 2, 3), ('F', 1, 3, 4),
        ('Dm', 2, 0, 1), ('G', 2, 1, 2), ('C', 2, 2, 3), ('C', 2, 3, 4),
    ],
}

MAJOR_DEGREES = {'I': 0, 'ii': 2, 'iii': 4, 'IV': 5, 'V': 7, 'vi': 9, 'vii': 11, 'bVII': 10,
                 'I7': 0, 'IV7': 5, 'V7': 7, 'ii7': 2, 'Imaj7': 0}
MINOR_DEGREES = {'i': 0, 'III': 3, 'iv': 5, 'v': 7, 'VI': 8, 'VII': 10, 'V': 7, 'ii': 2}

QUALITY = {'I': '', 'ii': 'm', 'iii': 'm', 'IV': '', 'V': '', 'vi': 'm', 'vii': 'dim',
           'bVII': '', 'I7': '7', 'IV7': '7', 'V7': '7', 'ii7': 'm7', 'Imaj7': 'maj7',
           'i': 'm', 'III': '', 'iv': 'm', 'v': 'm', 'VI': '', 'VII': ''}


def chord_name(degree, root_pc, minor):
    offset = (MINOR_DEGREES if minor else MAJOR_DEGREES)[degree]
    pc = (root_pc + offset) % 12
    return NAMES[pc] + QUALITY[degree]


def pluck(midi, seconds, amp, sr=SR):
    f0 = 440.0 * 2 ** ((midi - 69) / 12.0)
    n = int(seconds * sr)
    if n <= 0:
        return np.zeros(0, dtype=np.float32)
    t = np.arange(n, dtype=np.float32) / sr
    env = np.exp(-3.4 * t) * np.minimum(1.0, t / 0.006)
    voice = np.zeros(n, dtype=np.float32)
    for h, hw in enumerate([1.0, 0.55, 0.36, 0.2, 0.12, 0.07], start=1):
        if f0 * h > sr / 2 - 300:
            break
        voice += (amp * hw) * np.sin(2 * np.pi * f0 * h * t)
    return voice * env


def strum(buf, at, shape, spread=0.022, down=True, amp=0.16):
    strings = [i for i, f in enumerate(shape) if f is not None]
    order = strings if down else list(reversed(strings))
    for k, s in enumerate(order):
        midi = OPEN[s] + shape[s]
        start = int((at + k * spread) * SR)
        v = pluck(midi, 1.9, amp)
        if start >= len(buf):
            continue
        count = min(len(v), len(buf) - start)
        buf[start:start + count] += v[:count]


def render(spec, path):
    bpm = spec['bpm']
    beat = 60.0 / bpm
    chords = spec['chords']
    bars = len(chords)
    total = bars * 4 * beat + 1.0
    buf = np.zeros(int(total * SR), dtype=np.float32)
    for bar, name in enumerate(chords):
        shape = SHAPES.get(name)
        if shape is None:
            continue
        t0 = bar * 4 * beat
        pattern = spec['pattern']
        # pattern: list of (beat offset, down?)
        for offset, down in pattern:
            at = t0 + offset * beat
            if at >= t0 + 4 * beat:
                continue
            strum(buf, at, shape, down=down, amp=0.16 if down else 0.12)
    peak = float(np.max(np.abs(buf))) or 1.0
    pcm = np.clip(buf * (0.9 / peak), -1.0, 1.0)
    with wave.open(path, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((pcm * 32767).astype('<i2').tobytes())


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else '/tmp/guitar'
    os.makedirs(out, exist_ok=True)
    keys = [(0, False), (7, False), (9, False), (5, False), (2, False), (10, False), (3, False),
            (9, True), (4, True), (2, True), (7, True), (11, True)]
    patterns = [
        [(0, True), (1, True), (1.5, False), (2.5, False), (3, True), (3.5, False)],
        [(0, True), (2, True), (3, False)],
        [(0, True), (1, False), (2, True), (3, False)],
        [(0, True), (1.5, True), (2, True), (3.5, False)],
    ]
    tempos = [72, 84, 92, 100, 108, 120, 132]
    manifest = []
    i = 0
    for pname, prog in PROGRESSIONS.items():
        for (root, minor) in keys:
            table = MINOR_DEGREES if minor else MAJOR_DEGREES
            if any(degree not in table for degree, _ in prog):
                continue
            name = f'{pname}_{NAMES[root].replace("#", "s")}{"m" if minor else ""}'
            chords = [chord_name(d, root, minor) for d, _ in prog]
            if any(c not in SHAPES for c in chords):
                continue
            # repeat the progression so a piece is a few bars long
            reps = 2 if len(chords) < 8 else 1
            chords = chords * reps
            spec = {
                'id': name,
                'bpm': tempos[i % len(tempos)],
                'chords': chords,
                'pattern': patterns[i % len(patterns)],
                'key': {'root': root, 'mode': 'minor' if minor else 'major',
                        'label': NAMES[root] + (' minor' if minor else ' major')},
            }
            render(spec, os.path.join(out, name + '.wav'))
            beat = 60.0 / spec['bpm']
            bars = [{'bar': b + 1, 'start': b * 4.0, 'end': (b + 1) * 4.0, 'chord': c, 'score': 1.0}
                    for b, c in enumerate(chords)]
            meta = {
                'id': name,
                'source': 'written for this corpus (tools/guitar_corpus.py)',
                'licence': 'same as the repository',
                'tempo': spec['bpm'],
                'barQuarters': 4.0,
                'beats': 4,
                'beatType': 4,
                'key': spec['key'],
                'timbre': 'strummed guitar',
                'bars': bars,
                'coverage': 1.0,
                'progression': prog,
            }
            with open(os.path.join(out, name + '.json'), 'w') as f:
                json.dump(meta, f, indent=1)
            manifest.append({'id': name, 'key': spec['key']['label'], 'bpm': spec['bpm'],
                             'bars': len(bars), 'progression': pname})
            i += 1
    # chords that change inside the bar
    split_dir = os.path.join(out, '..', 'guitar_split')
    os.makedirs(split_dir, exist_ok=True)
    split_manifest = []
    k = 0
    for name, events in SPLIT.items():
        if any(c not in SHAPES for c, _, _, _ in events):
            continue
        bpm = tempos[(k + 4) % len(tempos)]
        beat = 60.0 / bpm
        bars_used = max(b for _, b, _, _ in events) + 1
        buf = np.zeros(int((bars_used * 4 * beat + 1.0) * SR), dtype=np.float32)
        for chord, bar, s0, s1 in events:
            at = (bar * 4 + s0) * beat
            strum(buf, at, SHAPES[chord], down=True, amp=0.16)
            if s1 - s0 >= 2:
                strum(buf, at + beat, SHAPES[chord], down=False, amp=0.12)
        peak = float(np.max(np.abs(buf))) or 1.0
        pcm = np.clip(buf * (0.9 / peak), -1.0, 1.0)
        with wave.open(os.path.join(split_dir, name + '.wav'), 'wb') as w:
            w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
            w.writeframes((pcm * 32767).astype('<i2').tobytes())
        labels = [{'bar': bar + 1, 'start': bar * 4.0 + s0, 'end': bar * 4.0 + s1,
                   'chord': chord, 'score': 1.0} for chord, bar, s0, s1 in events]
        meta = {'id': name, 'source': 'written for this corpus (tools/guitar_corpus.py)',
                'licence': 'same as the repository', 'tempo': bpm, 'barQuarters': 4.0,
                'beats': 4, 'beatType': 4,
                'key': {'root': 0, 'mode': 'major', 'label': 'as written'},
                'timbre': 'strummed guitar', 'bars': labels, 'coverage': 1.0}
        with open(os.path.join(split_dir, name + '.json'), 'w') as f:
            json.dump(meta, f, indent=1)
        split_manifest.append({'id': name, 'bpm': bpm, 'items': len(labels)})
        k += 1
    print(f'{len(split_manifest)} split-bar pieces in {split_dir}')

    # the extended-vocabulary subset, written out as chord names rather than degrees
    ext_dir = os.path.join(out, '..', 'guitar_ext')
    os.makedirs(ext_dir, exist_ok=True)
    ext_manifest = []
    j = 0
    for name, chords in EXTENDED.items():
        if any(c not in SHAPES for c in chords):
            continue
        spec = {
            'id': name,
            'bpm': tempos[(j + 2) % len(tempos)],
            'chords': chords,
            'pattern': patterns[j % len(patterns)],
            'key': {'root': 0, 'mode': 'major', 'label': 'as written'},
        }
        render(spec, os.path.join(ext_dir, name + '.wav'))
        bars = [{'bar': b + 1, 'start': b * 4.0, 'end': (b + 1) * 4.0, 'chord': c, 'score': 1.0}
                for b, c in enumerate(chords)]
        meta = {
            'id': name, 'source': 'written for this corpus (tools/guitar_corpus.py)',
            'licence': 'same as the repository', 'tempo': spec['bpm'], 'barQuarters': 4.0,
            'beats': 4, 'beatType': 4, 'key': spec['key'], 'timbre': 'strummed guitar',
            'bars': bars, 'coverage': 1.0,
        }
        with open(os.path.join(ext_dir, name + '.json'), 'w') as f:
            json.dump(meta, f, indent=1)
        ext_manifest.append({'id': name, 'bpm': spec['bpm'], 'bars': len(bars)})
        j += 1
    print(f'{len(ext_manifest)} extended-vocabulary pieces in {ext_dir}')

    with open(os.path.join(out, 'manifest.json'), 'w') as f:
        json.dump(manifest, f, indent=1)
    print(f'{len(manifest)} guitar pieces in {out}')


if __name__ == '__main__':
    main()
