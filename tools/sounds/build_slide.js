// Rutschgeräusche auf den Features (assets/sounds/slide), berechnet, keine Aufnahme nötig: Reibung = Rauschen und viele kleine
// Stöße, die den Körper des Features anregen. Dessen Resonanzen (KOERPER) sind aus den echten Aufnahmen assets/sounds/feature_hit
// gemessen (Brett trifft ein Feature): hohler Kunststoff mit 92, 160, 190, 228, 266, 344, 410 Hz, darüber breites Schaben.
//   box  = Box, Ledge, Auffahrt, Kicker: dumpf und hohl, weiches Zischen
//   rail = Rail und Halbrund-Rail: schmale Auflage, heller und kratziger
//   pipe = dickes Rohr: tiefer, dröhnt am meisten
//   quer = Kante schabt quer (Boardslide): unregelmäßiges Rattern, läuft im Spiel zusätzlich zu einer der drei
// Keine reinen Töne: jede Resonanz wird von Rauschen angeregt (drei feste Sinustöne klangen vorher wie Piepen).
// Nahtlose Schleifen: alle Filter laufen im Kreis (erster Durchgang schwingt ein, der zweite zählt).
// Aufruf: node tools/sounds/build_slide.js assets/sounds/slide [BLENDER_EXE]   (Blender wandelt nur in ogg um)
const fs = require('fs'), path = require('path'), os = require('os'), { execFileSync } = require('child_process');
const [out, blender = 'C:/Program Files/Blender Foundation/Blender 5.2/blender.exe'] = process.argv.slice(2);
if (!out) { console.error('Aufruf: node tools/sounds/build_slide.js ZIELORDNER [BLENDER_EXE]'); process.exit(1); }
const R = 44100;
const RMS = 0.13;                                              // alle Schleifen gleich laut, den Rest macht das Spiel (Sfx)

function random(seed) {                                        // mulberry32: immer dasselbe Ergebnis
  return () => { seed = seed + 0x6D2B79F5 | 0; let t = Math.imul(seed ^ seed >>> 15, 1 | seed); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; };
}
const noise = (n, rnd) => Float32Array.from({ length: n }, () => Math.sqrt(-2 * Math.log(rnd() + 1e-12)) * Math.cos(2 * Math.PI * rnd()));
const rms = x => { let e = 0; for (const v of x) e += v * v; return Math.sqrt(e / x.length); };

// Biquad im Kreis
function biquad(x, b0, b1, b2, a1, a2) {
  const y = new Float32Array(x.length);
  let x1 = 0, x2 = 0, y1 = 0, y2 = 0;
  for (let pass = 0; pass < 2; pass++) for (let i = 0; i < x.length; i++) {
    const v = b0 * x[i] + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2;
    x2 = x1; x1 = x[i]; y2 = y1; y1 = v; y[i] = v;
  }
  return y;
}
function filter(x, art, f, q) {
  const w = 2 * Math.PI * f / R, c = Math.cos(w), al = Math.sin(w) / 2 / q, a0 = 1 + al;
  const b = art === 'lp' ? [(1 - c) / 2, 1 - c, (1 - c) / 2] : art === 'hp' ? [(1 + c) / 2, -1 - c, (1 + c) / 2] : [al, 0, -al];
  return biquad(x, b[0] / a0, b[1] / a0, b[2] / a0, -2 * c / a0, (1 - al) / a0);
}
// Resonanz mit Ausklingzeit tau (s)
function mode(x, f, tau) {
  const r = Math.exp(-1 / (tau * R));
  return biquad(x, 1, 0, 0, -2 * r * Math.cos(2 * Math.PI * f / R), r * r);
}
// Ebenen mischen: [Signal, Pegel in dB], jede zuerst auf gleiche Lautstärke
function mix(n, layers) {
  const y = new Float32Array(n);
  for (const [x, db] of layers) { const g = 10 ** (db / 20) / rms(x); for (let i = 0; i < n; i++) y[i] += x[i] * g; }
  return y;
}
// Oberfläche ist nie gleichmäßig: langsame, zufällige Schwankung um 1 (staerke 0.3 = ca. ±30 %)
function rough(n, rnd, hz, staerke) {
  const x = filter(filter(noise(n, rnd), 'lp', hz, 0.6), 'lp', hz, 0.6), g = staerke / rms(x);
  return x.map(v => Math.exp(v * g));
}
// Viele kleine Stöße (Kratzer, Nähte, Wassertropfen unter dem Brett): je Sekunde rate, meist schwach, selten kräftig
function grains(n, rnd, rate) {
  const x = new Float32Array(n);
  for (let k = 0; k < rate * n / R; k++) x[rnd() * n | 0] += (rnd() < 0.5 ? -1 : 1) * Math.min((rnd() + 0.02) ** -0.6, 6);
  return x;
}

function surface({ dauer, seed, modes, schaben, rate, unruhe, oben }) {
  const n = dauer * R | 0, rnd = random(seed);
  const env = rough(n, rnd, 9, unruhe), fine = rough(n, rnd, 45, unruhe * 0.8);
  const reib = noise(n, rnd).map((v, i) => v * env[i] * fine[i]);
  const korn = grains(n, rnd, rate);
  const anregung = mix(n, [[reib, 0], [korn, 1]]);
  const layers = modes.map(([f, db, tau]) => [mode(anregung, f, tau), db]);
  for (const [f, q, db] of schaben) layers.push([filter(mix(n, [[reib, 0], [korn, -4]]), 'bp', f, q), db]);
  return finish(mix(n, layers), oben);
}

// Boardslide: die Kante hakt kurz und löst sich wieder, unregelmäßig 30- bis 60-mal je Sekunde
function quer({ dauer, seed, modes, schaben }) {
  const n = dauer * R | 0, rnd = random(seed), env = new Float32Array(n).fill(0.45), hits = new Float32Array(n);
  for (let t = 0; t < n;) {
    const a = 0.25 + 0.9 * rnd() ** 2, tau = (0.006 + 0.012 * rnd()) * R;
    hits[t] += a * (rnd() < 0.5 ? -1 : 1);
    for (let i = 0; i < tau * 5; i++) env[(t + i) % n] += a * Math.min(i / (0.0012 * R), 1) * Math.exp(-i / tau);
    t += (0.016 + 0.018 * rnd()) * R | 0;
  }
  const reib = noise(n, rnd).map((v, i) => v * env[i]), slow = rough(n, rnd, 6, 0.25);
  const layers = modes.map(([f, db, tau]) => [mode(mix(n, [[hits, 0], [reib, -6]]), f, tau), db]);
  for (const [f, q, db] of schaben) layers.push([filter(reib, 'bp', f, q), db]);
  return finish(mix(n, layers).map((v, i) => v * slow[i]), 7000);
}

// Rumpeln unter 60 Hz und Spitzen oben weg, weich begrenzt, auf RMS gebracht
function finish(x, oben) {
  let y = filter(filter(x, 'hp', 60, 0.7), 'lp', oben, 0.7);
  const g = RMS / rms(y);
  y = y.map(v => Math.tanh(v * g * 1.15) / 1.15);
  const k = RMS / rms(y);
  return y.map(v => v * k);
}

// Resonanzen [Hz, dB, Ausklingzeit s; länger als ca. 0.035 brummt es], Schaben [Hz, Güte, dB], oben = Höhen ab hier weg (sonst zischt es wie Rauschen)
const KOERPER = [[92, -5, 0.03], [162, -5, 0.025], [188, -9, 0.022], [228, -5, 0.02], [266, -7, 0.018], [344, -9, 0.015], [410, -10, 0.013]];
const files = {
  box: surface({ dauer: 5, seed: 11, oben: 4200, rate: 500, unruhe: 0.28, modes: [...KOERPER, [640, -12, 0.01], [930, -13, 0.007]],
    schaben: [[1300, 0.5, -5], [2900, 0.6, -9], [5600, 0.7, -16]] }),
  rail: surface({ dauer: 5, seed: 23, oben: 7000, rate: 900, unruhe: 0.34, modes: [[162, -11, 0.025], [228, -10, 0.022], [344, -9, 0.018], [545, -9, 0.013], [870, -10, 0.009], [1420, -11, 0.006], [2350, -14, 0.004]],
    schaben: [[1900, 0.5, -4], [3900, 0.6, -6], [7000, 0.7, -13]] }),
  pipe: surface({ dauer: 5, seed: 37, oben: 3600, rate: 420, unruhe: 0.26, modes: [[74, -8, 0.035], [118, -3, 0.032], [176, -4, 0.026], [247, -4, 0.022], [352, -6, 0.018], [508, -8, 0.014], [735, -11, 0.01]],
    schaben: [[1100, 0.5, -7], [2500, 0.6, -11], [5000, 0.7, -18]] }),
  quer: quer({ dauer: 4, seed: 53, modes: [[228, -11, 0.03], [344, -10, 0.025], [620, -9, 0.014], [1050, -9, 0.01]],
    schaben: [[1500, 0.7, -3], [2700, 0.8, -5], [5200, 0.7, -13]] }),
};

fs.mkdirSync(out, { recursive: true });
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'slide-'));
let py = 'import aud\n';
for (const [name, x] of Object.entries(files)) {
  const b = Buffer.alloc(44 + x.length * 2);
  b.write('RIFF', 0); b.writeUInt32LE(36 + x.length * 2, 4); b.write('WAVEfmt ', 8); b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20); b.writeUInt16LE(1, 22);
  b.writeUInt32LE(R, 24); b.writeUInt32LE(R * 2, 28); b.writeUInt16LE(2, 32); b.writeUInt16LE(16, 34); b.write('data', 36); b.writeUInt32LE(x.length * 2, 40);
  x.forEach((v, i) => b.writeInt16LE(Math.round(Math.max(-1, Math.min(1, v)) * 32000), 44 + i * 2));
  const wav = path.join(process.env.SLIDE_WAV || tmp, name + '.wav');   // SLIDE_WAV=ORDNER: wav zum Anhören und Messen behalten
  fs.writeFileSync(wav, b);
  console.log(name.padEnd(5), (x.length / R).toFixed(2) + ' s, Spitze', x.reduce((p, v) => Math.max(p, Math.abs(v)), 0).toFixed(2));
  py += `aud.Sound(${JSON.stringify(wav)}).write(${JSON.stringify(path.resolve(out, name + '.ogg'))}, ${R}, aud.CHANNELS_MONO, aud.FORMAT_S16, aud.CONTAINER_OGG, aud.CODEC_VORBIS, 96000)\n`;
}
execFileSync(blender, ['-b', '--factory-startup', '--python-exit-code', '1', '--python-expr', py], { stdio: ['ignore', 'ignore', 'inherit'] });
fs.rmSync(tmp, { recursive: true });
