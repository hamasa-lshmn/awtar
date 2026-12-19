import json, glob, os, wave
import numpy as np

SR = 22050

def note(midi, dur):
    f = 440.0 * 2 ** ((midi - 69) / 12)
    n = max(1, int(dur * SR))
    t = np.arange(n) / SR
    out = np.zeros(n)
    for k in range(1, 9):
        if f * k > SR / 2 - 200:
            break
        amp = 1.0 / (k ** 1.25)
        decay = 2.6 + 1.7 * k
        out += amp * np.exp(-decay * t) * np.sin(2 * np.pi * f * k * t)
    att = min(n, int(0.006 * SR))
    if att > 0:
        out[:att] *= np.linspace(0, 1, att)
    return out * 0.22

made = 0
for path in sorted(glob.glob('/tmp/mono/*.json')):
    spec = json.load(open(path))
    notes = spec['notes']
    if not notes:
        continue
    end = max(n['start'] + n['dur'] for n in notes) + 0.4
    buf = np.zeros(int(end * SR) + SR // 2)
    for n in notes:
        s = int(n['start'] * SR)
        sig = note(n['midi'], n['dur'] + 0.25)
        buf[s:s + len(sig)] += sig
    peak = np.max(np.abs(buf)) or 1.0
    buf = buf / peak * 0.85
    pcm = (buf * 32767).astype('<i2')
    out = path.replace('/tmp/mono/', '/tmp/mono_wav/').replace('.json', '.wav')
    with wave.open(out, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    made += 1
print('rendered', made)
