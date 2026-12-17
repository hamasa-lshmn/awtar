// Monophonic pitch detection (YIN) for the tuner. Own implementation.
// Returns the fundamental in Hz, a clarity/periodicity value and the RMS level.
export function detectPitch(buffer, sampleRate, opts = {}) {
  const n = buffer.length;
  const minF = opts.minF ?? 60;
  const maxF = opts.maxF ?? 1200;
  const minLag = Math.max(2, Math.floor(sampleRate / maxF));
  const maxLag = Math.min(n - 1, Math.ceil(sampleRate / minF));
  let rms = 0;
  for (let i = 0; i < n; i++) rms += buffer[i] * buffer[i];
  rms = Math.sqrt(rms / n);
  if (rms < (opts.minRms ?? 0.005)) return { freq: null, clarity: 0, rms };
  const d = new Float32Array(maxLag + 1);
  for (let tau = minLag; tau <= maxLag; tau++) {
    let sum = 0;
    const limit = n - tau;
    for (let i = 0; i < limit; i++) {
      const diff = buffer[i] - buffer[i + tau];
      sum += diff * diff;
    }
    d[tau] = sum;
  }
  // cumulative mean normalised difference
  const cmnd = new Float32Array(maxLag + 1);
  cmnd[minLag] = 1;
  let running = 0;
  for (let tau = minLag + 1; tau <= maxLag; tau++) {
    running += d[tau];
    cmnd[tau] = running === 0 ? 1 : (d[tau] * (tau - minLag + 1)) / running;
  }
  const threshold = opts.threshold ?? 0.15;
  let tauEstimate = -1;
  for (let tau = minLag + 1; tau < maxLag; tau++) {
    if (cmnd[tau] < threshold) {
      while (tau + 1 < maxLag && cmnd[tau + 1] < cmnd[tau]) tau++;
      tauEstimate = tau;
      break;
    }
  }
  if (tauEstimate < 0) {
    // fall back to the global minimum if it is still reasonably periodic
    let best = Infinity, bestTau = -1;
    for (let tau = minLag + 1; tau < maxLag; tau++) if (cmnd[tau] < best) { best = cmnd[tau]; bestTau = tau; }
    if (bestTau < 0 || best > 0.35) return { freq: null, clarity: 1 - best, rms };
    tauEstimate = bestTau;
  }
  // parabolic interpolation around the estimate
  let betterTau = tauEstimate;
  if (tauEstimate > minLag + 1 && tauEstimate < maxLag - 1) {
    const s0 = cmnd[tauEstimate - 1], s1 = cmnd[tauEstimate], s2 = cmnd[tauEstimate + 1];
    const denom = 2 * (2 * s1 - s2 - s0);
    if (denom !== 0) betterTau = tauEstimate + (s2 - s0) / denom;
  }
  return { freq: sampleRate / betterTau, clarity: Math.max(0, 1 - cmnd[tauEstimate]), rms };
}

export function freqToNote(freq, a4 = 440) {
  const midiFloat = 69 + 12 * Math.log2(freq / a4);
  const midi = Math.round(midiFloat);
  const cents = (midiFloat - midi) * 100;
  const names = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
  return { midi, name: names[((midi % 12) + 12) % 12], octave: Math.floor(midi / 12) - 1, cents, freq };
}
