#!/usr/bin/env python3
"""Build a small, honest test corpus for the chord analyser.

Every case is synthesised here so the ground truth is exact: we know the chord of every bar
because we wrote it. That is the trade-off and it is stated plainly in the report: these are not
six commercial recordings, they are six controlled mixes that stress the parts of the pipeline that
usually break (a full band with drums, a minor key, slow harmonic rhythm, sevenths, a non-Western
scale, and a clean acoustic pass).

Drop real recordings with verified charts into test/corpus/ with a matching entry in
ground_truth.json and the same harness measures them.
"""
import json
import math
import os
import random
import struct

SR = 22050
OUT = '/tmp/awtar-build/site/flutter_app/test/corpus'

# chord name -> semitone offsets from the root, and the root's pitch class
CHORDS = {
    'C':  (0, [0, 4, 7]),
    'G':  (7, [0, 4, 7]),
    'Am': (9, [0, 3, 7]),
    'F':  (5, [0, 4, 7]),
    'Dm': (2, [0, 3, 7]),
    'Em': (4, [0, 3, 7]),
    'E7': (4, [0, 4, 7, 10]),
    'G7': (7, [0, 4, 7, 10]),
    'A7': (9, [0, 4, 7, 10]),
    'D':  (2, [0, 4, 7]),
    'E':  (4, [0, 4, 7]),
    'Bb': (10, [0, 4, 7]),
    'Fmaj7': (5, [0, 4, 7, 11]),
}
PC = {'C': 0, 'C#': 1, 'D': 2, 'Eb': 3, 'E': 4, 'F': 5, 'F#': 6, 'G': 7, 'Ab': 8, 'A': 9,
      'Bb': 10, 'B': 11}


def midi_hz(m):
    return 440.0 * (2 ** ((m - 69) / 12))


def pluck(buf, start, midi, dur, amp=0.25, harmonics=5, decay=4.0):
    f0 = midi_hz(midi)
    n = int(dur * SR)
    for k in range(n):
        i = start + k
        if i >= len(buf):
            break
        t = k / SR
        v = 0.0
        for h in range(1, harmonics + 1):
            v += math.sin(2 * math.pi * f0 * h * t) / (h * h)
        buf[i] += v * math.exp(-decay * t) * min(1.0, t / 0.004) * amp


def chord_midi(name, base=48):
    root = CHORDS[name][0]
    return [base + root + iv for iv in CHORDS[name][1]]


def add_drums(buf, bpm, bars, beats_per_bar=4, level=0.35):
    """Kick on 1 and 3, snare on 2 and 4, hats on eighths: the thing that wrecks chroma."""
    beat = 60.0 / bpm
    for bar in range(bars):
        for b in range(beats_per_bar):
            start = int((bar * beats_per_bar + b) * beat * SR)
            if b in (0, 2):
                for k in range(int(0.12 * SR)):
                    if start + k < len(buf):
                        t = k / SR
                        buf[start + k] += math.sin(2 * math.pi * (60 + 80 * math.exp(-30 * t)) * t) * \
                                          math.exp(-18 * t) * level * 1.6
            if b in (1, 3):
                rng = random.Random(bar * 10 + b)
                for k in range(int(0.12 * SR)):
                    if start + k < len(buf):
                        buf[start + k] += (rng.uniform(-1, 1) * math.exp(-22 * k / SR)) * level * 0.7
            for half in (0, 0.5):
                hs = int((bar * beats_per_bar + b + half) * beat * SR)
                rng = random.Random(hs)
                for k in range(int(0.03 * SR)):
                    if hs + k < len(buf):
                        buf[hs + k] += rng.uniform(-1, 1) * math.exp(-90 * k / SR) * level * 0.25


def add_bass(buf, bpm, progression, bars):
    beat = 60.0 / bpm
    for bar in range(bars):
        name = progression[bar % len(progression)]
        root = 36 + CHORDS[name][0]
        for b in (0, 2):
            start = int((bar * 4 + b) * beat * SR)
            pluck(buf, start, root, beat * 1.8, amp=0.3, harmonics=3, decay=3.0)


def render(progression, bpm, bars, *, drums=False, bass=False, noise=0.0, harmonics=5,
           decay=4.0, beats_per_bar=4, strum=True, base=48, label=''):
    beat = 60.0 / bpm
    total = int((bars * beats_per_bar * beat + 0.5) * SR)
    buf = [0.0] * total
    for bar in range(bars):
        name = progression[bar % len(progression)]
        notes = chord_midi(name, base)
        for b in range(beats_per_bar):
            start = int((bar * beats_per_bar + b) * beat * SR)
            for i, m in enumerate(notes):
                offset = int(i * 0.012 * SR) if strum else 0
                pluck(buf, start + offset, m, beat * 0.95, amp=0.22, harmonics=harmonics, decay=decay)
    if bass:
        add_bass(buf, bpm, progression, bars)
    if drums:
        add_drums(buf, bpm, bars, beats_per_bar)
    if noise > 0:
        rng = random.Random(7)
        for i in range(len(buf)):
            buf[i] += rng.uniform(-1, 1) * noise
    peak = max(1e-9, max(abs(v) for v in buf))
    scale = 0.85 / peak
    return [v * scale for v in buf]


def write_wav(path, samples):
    n = len(samples)
    with open(path, 'wb') as f:
        f.write(b'RIFF')
        f.write(struct.pack('<I', 36 + n * 2))
        f.write(b'WAVEfmt ')
        f.write(struct.pack('<IHHIIHH', 16, 1, 1, SR, SR * 2, 2, 16))
        f.write(b'data')
        f.write(struct.pack('<I', n * 2))
        f.write(struct.pack('<%dh' % n, *[int(max(-1, min(1, v)) * 32767) for v in samples]))


CASES = []


def case(name, description, progression, bpm, bars, **kw):
    samples = render(progression, bpm, bars, **kw)
    path = os.path.join(OUT, name + '.wav')
    write_wav(path, samples)
    beat = 60.0 / bpm
    truth = []
    for bar in range(bars):
        truth.append({
            'chord': progression[bar % len(progression)],
            'start': round(bar * 4 * beat, 3),
            'end': round((bar + 1) * 4 * beat, 3),
        })
    CASES.append({
        'file': name + '.wav',
        'description': description,
        'bpm': bpm,
        'bars': truth,
        'synthetic': True,
        'ground_truth_from': 'generated by tools/corpus.py in this repository: the chord of every '
                             'bar is the one used to synthesise it',
    })
    print('wrote', path, len(samples) / SR, 's')


def main():
    os.makedirs(OUT, exist_ok=True)
    case('clean_acoustic', 'clean strummed acoustic guitar, no drums, no bass',
         ['C', 'G', 'Am', 'F'], 92, 8, harmonics=6, decay=3.4)
    case('full_band', 'same progression with kick, snare, hats and a bass line',
         ['C', 'G', 'Am', 'F'], 104, 8, drums=True, bass=True, noise=0.004)
    case('minor_key', 'a minor progression with the relative major chords mixed in',
         ['Am', 'F', 'C', 'G'], 88, 8, drums=True, bass=True)
    case('slow_harmony', 'two bars per chord: slow harmonic rhythm, clean guitar',
         ['C', 'C', 'Am', 'Am', 'F', 'F', 'G', 'G'], 76, 8, harmonics=6, decay=3.2)
    case('sevenths', 'dominant and major sevenths in a full band mix',
         ['E7', 'A7', 'D', 'G7'], 112, 8, drums=True, bass=True)
    case('maqam_flavour', 'a hijaz-flavoured progression: E, F, G with a flat second',
         ['E', 'F', 'E', 'G'], 84, 8, harmonics=6, decay=3.6, drums=True, bass=True)

    with open(os.path.join(OUT, 'ground_truth.json'), 'w') as f:
        json.dump({'cases': CASES}, f, indent=1)
    print('ground truth for', len(CASES), 'cases')


if __name__ == '__main__':
    main()
