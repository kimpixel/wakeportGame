// Mischt die Sounds des Blitzes in den Mast (assets/sounds/mast: einschlag, seil, ende) aus erzeugten Rohaufnahmen
// (ElevenLabs Sound Effects v3 über fal, je 4 s, 44,1 kHz stereo; Rohdaten nicht im Git): r1 Einschlag, r4 Explosion,
// r6 gleichmäßige Teslaspule, r7 einzelne Funkenschläge, r9 Einschlag mit Knistern, r10 Explosion mit Knistern.
// Aufruf: node tools/sounds/build_mast.js ORDNER_ROHDATEN assets/sounds/mast [BLENDER_EXE]   (Blender wandelt nur in ogg um)
const fs = require('fs'), path = require('path'), os = require('os'), { execFileSync } = require('child_process');
const [src, out, blender = 'C:/Program Files/Blender Foundation/Blender 5.2/blender.exe'] = process.argv.slice(2);
const R = 44100;

function raw(n) {                                              // mono, Einsatz sofort, auf 1 ausgesteuert
  const b = fs.readFileSync(path.join(src, `r${n}.wav`)), o = b.indexOf('data') + 8, len = (b.length - o) >> 2;
  const x = new Float32Array(len);
  for (let j = 0; j < len; j++) x[j] = (b.readInt16LE(o + j * 4) + b.readInt16LE(o + j * 4 + 2)) / 65536;
  let peak = 0, a = 0;
  for (const v of x) peak = Math.max(peak, Math.abs(v));
  while (Math.abs(x[a]) < 0.1 * peak) a++;
  return x.slice(Math.max(a - 80, 0)).map(v => v / peak);
}
let seed = 5;
const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
const norm = x => { let p = 0; for (const v of x) p = Math.max(p, Math.abs(v)); return x.map(v => v / p); };
const highpass = (x, a) => { const y = new Float32Array(x.length); let l = 0; for (let i = 0; i < x.length; i++) { l += a * (x[i] - l); y[i] = x[i] - l; } return y; };
const add = (o, x, t, g, decay = 0) => { const k = t * R | 0; for (let i = 0; i < x.length && k + i < o.length; i++) o[k + i] += x[i] * g * (decay ? Math.exp(-i / R / decay) : 1); };

// Teslaspule: gleichmäßiges Prasseln, darauf viele einzelne harte Schnapper in vier Tonhöhen
function crackle(rate, gain) {
  const steady = raw(6).slice(R * 0.35 | 0, R * 3.6 | 0), x = raw(7), snaps = [];
  for (let i = 0; i < R * 0.8 && snaps.length < 14;) {
    if (Math.abs(x[i]) > 0.1) {
      const y = x.slice(Math.max(i - 40, 0), i + R * 0.045);
      snaps.push(y.map((v, j) => v * Math.min(1, (y.length - j) / 600)));
      i += R * 0.03 | 0;
    } else i++;
  }
  const n = snaps.length;
  for (let k = 0; k < n; k++) for (const p of [0.75, 1.3, 1.6]) {
    const y = new Float32Array(snaps[k].length / p | 0);
    for (let i = 0; i < y.length; i++) y[i] = snaps[k][i * p | 0];
    snaps.push(y);
  }
  for (let k = 0; k < snaps.length; k++) snaps[k] = norm(snaps[k]);
  const o = new Float32Array(steady.length);
  add(o, highpass(steady, 0.12), 0, 1);
  for (let t = 0.02; t < steady.length / R - 0.06; t += -Math.log(1 - rnd() * 0.98) / rate) add(o, snaps[rnd() * snaps.length | 0], t, gain * (0.35 + 0.65 * rnd()));
  return norm(o.map(v => Math.tanh(v * 1.6)));
}
const mix = (parts, dur, drive) => { const o = new Float32Array(dur * R | 0); parts.forEach(p => add(o, ...p)); return norm(o.map((v, i) => Math.tanh(v * drive) * Math.min(1, (o.length - i) / R * 2))); };

const rope = crackle(26, 0.7);
const files = {
  einschlag: mix([[raw(1), 0, 1], [raw(9), 0.01, 0.5], [rope, 0.12, 0.55, 0.75]], 4, 1.4),
  seil: rope.map((v, i) => v * Math.min(1, i / R / 0.03, (rope.length - i) / R / 0.05)),
  ende: mix([[raw(4), 0, 1], [raw(10), 0, 0.55], [rope.slice(R), 0.1, 0.6, 0.6]], 4, 1.4),
};
fs.mkdirSync(out, { recursive: true });
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'mast-'));
let py = 'import aud\n';
for (const [name, x] of Object.entries(files)) {
  const b = Buffer.alloc(44 + x.length * 2);
  b.write('RIFF', 0); b.writeUInt32LE(36 + x.length * 2, 4); b.write('WAVEfmt ', 8); b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20); b.writeUInt16LE(1, 22);
  b.writeUInt32LE(R, 24); b.writeUInt32LE(R * 2, 28); b.writeUInt16LE(2, 32); b.writeUInt16LE(16, 34); b.write('data', 36); b.writeUInt32LE(x.length * 2, 40);
  x.forEach((v, i) => b.writeInt16LE(Math.round(v * 30000), 44 + i * 2));
  const wav = path.join(tmp, name + '.wav');
  fs.writeFileSync(wav, b);
  py += `aud.Sound(${JSON.stringify(wav)}).write(${JSON.stringify(path.resolve(out, name + '.ogg'))}, ${R}, aud.CHANNELS_MONO, aud.FORMAT_S16, aud.CONTAINER_OGG, aud.CODEC_VORBIS, 128000)\n`;
}
execFileSync(blender, ['-b', '--factory-startup', '--python-exit-code', '1', '--python-expr', py], { stdio: 'inherit' });
fs.rmSync(tmp, { recursive: true });
