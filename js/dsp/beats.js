// Tempo + beat tracking from a spectral-flux onset envelope.
// Method: autocorrelation tempo estimate with a tempo prior, then a
// dynamic-programming beat tracker (Ellis 2007 style).

function autocorr(env, minLag, maxLag) {
  const out = new Float64Array(maxLag - minLag + 1);
  for (let lag = minLag; lag <= maxLag; lag++) {
    let s = 0;
    for (let i = lag; i < env.length; i++) s += env[i] * env[i - lag];
    out[lag - minLag] = s / (env.length - lag);
  }
  return out;
}

export function normaliseOnsets(flux, sr, hop) {
  // subtract a slow moving average (removes overall loudness trend)
  const env = new Float64Array(flux.length);
  const w = Math.max(3, Math.round((0.4 * sr) / hop));
  let acc = 0;
  const q = [];
  for (let i = 0; i < flux.length; i++) {
    acc += flux[i]; q.push(flux[i]);
    if (q.length > w) acc -= q.shift();
    const mean = acc / q.length;
    env[i] = Math.max(0, flux[i] - mean);
  }
  // normalise to unit max
  let mx = 0;
  for (const v of env) mx = Math.max(mx, v);
  if (mx > 0) for (let i = 0; i < env.length; i++) env[i] /= mx;
  return env;
}

export function estimateTempo(env, sr, hop, opts = {}) {
  const minBpm = opts.minBpm ?? 45, maxBpm = opts.maxBpm ?? 210;
  const minLag = Math.max(2, Math.round((60 * sr) / (hop * maxBpm)));
  const maxLag = Math.round((60 * sr) / (hop * minBpm));
  if (env.length < maxLag * 2) return null;
  const ac = autocorr(env, minLag, maxLag);
  // tempo prior: log-gaussian around 110 BPM
  const centre = Math.log2(110);
  let best = -Infinity, bestIdx = 0;
  for (let i = 0; i < ac.length; i++) {
    const lag = minLag + i;
    const bpm = (60 * sr) / (hop * lag);
    const prior = Math.exp(-0.5 * ((Math.log2(bpm) - centre) / 0.85) ** 2);
    const v = ac[i] * prior;
    if (v > best) { best = v; bestIdx = i; }
  }
  // parabolic refinement
  let lag = minLag + bestIdx;
  if (bestIdx > 0 && bestIdx < ac.length - 1) {
    const a = ac[bestIdx - 1], b = ac[bestIdx], c = ac[bestIdx + 1];
    const d = a - 2 * b + c;
    if (Math.abs(d) > 1e-12) lag += (0.5 * (a - c)) / d;
  }
  const bpm = (60 * sr) / (hop * lag);
  // periodicity confidence: peak vs mean of the autocorrelation curve
  let mean = 0; for (const v of ac) mean += v; mean /= ac.length;
  const conf = mean > 0 ? Math.min(1, (ac[bestIdx] - mean) / (ac[bestIdx] + mean + 1e-9)) : 0;
  return { bpm, periodFrames: lag, confidence: conf, ac };
}

export function trackBeats(env, periodFrames, opts = {}) {
  const tightness = opts.tightness ?? 100;
  const n = env.length;
  if (n < 4) return { beats: [], score: 0 };
  const backlink = new Int32Array(n).fill(-1);
  const cum = new Float64Array(n);
  const lo = Math.max(2, Math.round(periodFrames * 0.5));
  const hi = Math.max(lo + 1, Math.round(periodFrames * 2));
  for (let t = 0; t < n; t++) {
    let best = -Infinity, bestIdx = -1;
    for (let tau = lo; tau <= hi; tau++) {
      const p = t - tau;
      if (p < 0) break;
      const penalty = -tightness * Math.log(tau / periodFrames) ** 2;
      const v = cum[p] + penalty;
      if (v > best) { best = v; bestIdx = p; }
    }
    if (bestIdx < 0) { cum[t] = env[t]; backlink[t] = -1; }
    else { cum[t] = env[t] + best; backlink[t] = bestIdx; }
  }
  // start from the strongest late frame
  let end = -1, endVal = -Infinity;
  const tailStart = Math.max(0, n - Math.round(periodFrames * 4));
  for (let t = tailStart; t < n; t++) if (cum[t] > endVal) { endVal = cum[t]; end = t; }
  const beats = [];
  for (let t = end; t >= 0; t = backlink[t]) { beats.push(t); if (backlink[t] < 0) break; }
  beats.reverse();
  return { beats, score: endVal };
}

export function analyseBeats(flux, sr, hop) {
  const env = normaliseOnsets(flux, sr, hop);
  const tempo = estimateTempo(env, sr, hop);
  if (!tempo) return { bpm: null, beats: [], confidence: 0, stable: false, env };
  const { beats } = trackBeats(env, tempo.periodFrames);
  // snap each beat to the nearest onset peak (removes the analysis-window lag)
  const win = Math.max(1, Math.round(tempo.periodFrames * 0.12));
  const snapped = beats.map((b) => {
    let best = b, bestV = -1;
    for (let k = b - win; k <= b + win; k++) {
      if (k < 0 || k >= env.length) continue;
      if (env[k] > bestV) { bestV = env[k]; best = k; }
    }
    return best;
  });
  const times = snapped.map((b) => (b * hop) / sr);
  const iois = [];
  for (let i = 1; i < times.length; i++) iois.push(times[i] - times[i - 1]);
  const period = 60 / tempo.bpm;
  const med = iois.length ? iois.slice().sort((a, b) => a - b)[Math.floor(iois.length / 2)] : period;
  const dev = iois.length ? iois.reduce((s, v) => s + Math.abs(v - med), 0) / iois.length : 0;
  const jitter = period > 0 ? dev / period : 1;
  // downbeat phase for an assumed 4/4 bar: which beat position carries the most onset energy
  let bestPhase = 0, bestE = -1;
  for (let phase = 0; phase < 4; phase++) {
    let e = 0;
    for (let i = phase; i < snapped.length; i += 4) e += env[snapped[i]] ?? 0;
    if (e > bestE) { bestE = e; bestPhase = phase; }
  }
  const stable = jitter < 0.08 && tempo.confidence > 0.25;
  return {
    bpm: tempo.bpm,
    periodFrames: tempo.periodFrames,
    beatTimes: times,
    beats: snapped,
    confidence: tempo.confidence,
    jitter,
    stable,
    downbeatPhase: bestPhase,
    env,
  };
}
