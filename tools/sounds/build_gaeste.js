// Geräusche der Badegäste beim Kommen und Gehen (assets/sounds/gaeste) aus erzeugten Rohaufnahmen (ElevenLabs Sound Effects v3
// über fal, 44,1 kHz stereo; Rohdaten nicht im Git): klingel, staender, fahrt, tuch, tuch_kurz, schirm, box, tasche.
// Je Aufnahme: mono, Stille vorn und hinten weg, kurze Blenden, ausgesteuert. fahrt: gleichmäßig laut und als Schleife überblendet.
// Aufruf: node tools/sounds/build_gaeste.js ORDNER_ROHDATEN assets/sounds/gaeste [BLENDER_EXE]   (Blender wandelt nur in ogg um)
const fs = require('fs'), path = require('path'), os = require('os'), { execFileSync } = require('child_process');
const [src, out, blender = 'C:/Program Files/Blender Foundation/Blender 5.2/blender.exe'] = process.argv.slice(2);
const R = 44100;

function raw(name) {                                           // mono
  const b = fs.readFileSync(path.join(src, name + '.wav')), o = b.indexOf('data') + 8, len = (b.length - o) >> 2;
  const x = new Float32Array(len);
  for (let j = 0; j < len; j++) x[j] = (b.readInt16LE(o + j * 4) + b.readInt16LE(o + j * 4 + 2)) / 65536;
  return x;
}
const peak = x => { let p = 0; for (const v of x) p = Math.max(p, Math.abs(v)); return p; };
const norm = (x, to = 1) => { const p = peak(x); return x.map(v => v / p * to); };

// Stille vorn und hinten weg (unter schwelle × Spitze), davor vor s und danach nach s stehen lassen, dann ein- und ausblenden
function trim(x, schwelle, vor, nach, aus = 0.08) {
  const p = peak(x) * schwelle;
  let a = 0, e = x.length - 1;
  while (a < x.length && Math.abs(x[a]) < p) a++;
  while (e > a && Math.abs(x[e]) < p) e--;
  a = Math.max(0, a - (vor * R | 0));
  e = Math.min(x.length, e + (nach * R | 0));
  const y = x.slice(a, e), fi = 0.004 * R | 0, fo = Math.min(aus * R | 0, y.length);
  for (let i = 0; i < fi; i++) y[i] *= i / fi;
  for (let i = 0; i < fo; i++) y[y.length - 1 - i] *= i / fo;
  return y;
}

// Gleichmäßig laut: je 0,25 s auf denselben Pegel ziehen (höchstens ×maxGain), weich dazwischen
function level(x, maxGain) {
  const w = 0.25 * R | 0, n = Math.ceil(x.length / w), g = [];
  let all = 0;
  for (const v of x) all += v * v;
  all = Math.sqrt(all / x.length);
  for (let k = 0; k < n; k++) {
    let e = 0, c = 0;
    for (let i = k * w; i < Math.min((k + 1) * w, x.length); i++) { e += x[i] * x[i]; c++; }
    g.push(Math.min(maxGain, all / (Math.sqrt(e / c) + 1e-6)));
  }
  return x.map((v, i) => { const f = i / w - 0.5, k = Math.max(0, Math.floor(f)), t = Math.min(1, Math.max(0, f - k)); return v * (g[Math.min(k, n - 1)] * (1 - t) + g[Math.min(k + 1, n - 1)] * t); });
}

// Schleife: das Ende blendet in den Anfang über (gleiche Leistung)
function loop(x, ueber) {
  const n = ueber * R | 0, y = x.slice(0, x.length - n);
  for (let i = 0; i < n; i++) { const t = i / n; y[i] = x[i] * Math.sqrt(t) + x[x.length - n + i] * Math.sqrt(1 - t); }
  return y;
}

const files = {
  klingel: norm(trim(raw('klingel'), 0.03, 0.005, 0.25, 0.25), 0.9),
  staender: norm(trim(raw('staender'), 0.03, 0.005, 0.12), 0.8),
  fahrt: norm(loop(level(raw('fahrt'), 4), 0.6), 0.7),
  tuch: norm(trim(raw('tuch'), 0.06, 0.02, 0.15), 0.9),
  tuch_kurz: norm(trim(raw('tuch_kurz'), 0.08, 0.02, 0.1), 0.6),
  schirm: norm(trim(raw('schirm'), 0.04, 0.02, 0.12), 0.85),
  box: norm(trim(raw('box'), 0.05, 0.02, 0.12), 0.8),
  tasche: norm(trim(raw('tasche'), 0.08, 0.01, 0.08), 0.7),
};
fs.mkdirSync(out, { recursive: true });
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'gaeste-'));
let py = 'import aud\n';
for (const [name, x] of Object.entries(files)) {
  const b = Buffer.alloc(44 + x.length * 2);
  b.write('RIFF', 0); b.writeUInt32LE(36 + x.length * 2, 4); b.write('WAVEfmt ', 8); b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20); b.writeUInt16LE(1, 22);
  b.writeUInt32LE(R, 24); b.writeUInt32LE(R * 2, 28); b.writeUInt16LE(2, 32); b.writeUInt16LE(16, 34); b.write('data', 36); b.writeUInt32LE(x.length * 2, 40);
  x.forEach((v, i) => b.writeInt16LE(Math.round(Math.max(-1, Math.min(1, v)) * 32000), 44 + i * 2));
  const wav = path.join(tmp, name + '.wav');
  fs.writeFileSync(wav, b);
  console.log(name.padEnd(10), (x.length / R).toFixed(2) + ' s');
  py += `aud.Sound(${JSON.stringify(wav)}).write(${JSON.stringify(path.resolve(out, name + '.ogg'))}, ${R}, aud.CHANNELS_MONO, aud.FORMAT_S16, aud.CONTAINER_OGG, aud.CODEC_VORBIS, 112000)\n`;
}
execFileSync(blender, ['-b', '--factory-startup', '--python-exit-code', '1', '--python-expr', py], { stdio: 'inherit' });
fs.rmSync(tmp, { recursive: true });
