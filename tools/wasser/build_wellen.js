// Wellenbild für die Ferne (shaders/water.gdshaderinc, sea_far): kachelbarer Ausschnitt eines Windseegangs aus vielen hundert Wellen
// mit zufälliger Phase (Phillips-Spektrum, Wind entlang +x, Richtungen gestreut), Kämme angespitzt. Selbst gerechnet, keine Vorlage.
//   node tools/wasser/build_wellen.js [assets/water/wellen.png]     danach --import
//   node tools/wasser/build_wellen.js website/bilder/wellen.png 256          kleiner, für den See der Webseite (website/js/wasser.js)
// r, g = Neigung in x, y (Einheit: Streuung 1 über die ganze Fläche), b = Höhe (Streuung 1); Wert = (Bild − 0,5) × 8
const fs = require('fs'), zlib = require('zlib');
const N = +process.argv[3] || 512, KACHEL = 96;            // Bildpunkte, m
const LANG = 9, KURZ = 1.5;            // m: häufigste Wellenlänge, kürzeste
const STREU = 4;                       // Potenz cos²: höher = Wellen laufen gleichmäßiger in Windrichtung
const SPITZ = 0.45;                    // Kämme spitz, Täler flach
let saat = 20261230;
const zufall = () => { saat |= 0; saat = saat + 0x6D2B79F5 | 0; let t = Math.imul(saat ^ saat >>> 15, 1 | saat); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; };
const gauss = () => Math.sqrt(-2 * Math.log(1 - zufall())) * Math.cos(2 * Math.PI * zufall());

const M = Math.floor(KACHEL / KURZ), kp = KACHEL / LANG, h = new Float64Array(N * N);
const cos = Float64Array.from({length: N}, (_, i) => Math.cos(2 * Math.PI * i / N)), sin = Float64Array.from({length: N}, (_, i) => Math.sin(2 * Math.PI * i / N));
let wellen = 0;
for (let m = -M; m <= M; m++) {
  const re = new Float64Array(N), im = new Float64Array(N);
  for (let n = 1; n <= M; n++) {       // nur Wellen mit dem Wind
    const k = Math.hypot(n, m);
    if (k > M || k < kp * .45) continue;
    const a = Math.sqrt(Math.exp(-1.25 * (kp / k) ** 2)) / k ** 2 * (n / k) ** STREU, p = gauss() * a, q = gauss() * a;
    wellen++;
    for (let x = 0; x < N; x++) { const j = n * x % N; re[x] += p * cos[j] - q * sin[j]; im[x] += p * sin[j] + q * cos[j]; }
  }
  for (let y = 0; y < N; y++) { const j = ((m * y) % N + N) % N, c = cos[j], s = sin[j]; for (let x = 0; x < N; x++) h[y * N + x] += re[x] * c - im[x] * s; }
}
const norm = f => { let a = 0, b = 0; for (const v of f) a += v; a /= f.length; for (const v of f) b += (v - a) ** 2; b = Math.sqrt(b / f.length); return f.map(v => (v - a) / b); };
const hoch = norm(norm(h).map(v => Math.exp(SPITZ * v)));
const gx = new Float64Array(N * N), gy = new Float64Array(N * N);
for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) {
  gx[y * N + x] = hoch[y * N + (x + 1) % N] - hoch[y * N + (x + N - 1) % N];
  gy[y * N + x] = hoch[(y + 1) % N * N + x] - hoch[(y + N - 1) % N * N + x];
}
let s = 0; for (let i = 0; i < N * N; i++) s += gx[i] ** 2 + gy[i] ** 2; s = Math.sqrt(s / N / N);
const roh = Buffer.alloc(N * (N * 3 + 1)), byte = v => Math.max(0, Math.min(255, Math.round((v / 8 + .5) * 255)));
for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) { const i = y * N + x, o = y * (N * 3 + 1) + 1 + x * 3; roh[o] = byte(gx[i] / s); roh[o + 1] = byte(gy[i] / s); roh[o + 2] = byte(hoch[i]); }
const block = (t, d) => { const b = Buffer.concat([Buffer.from(t), d]), r = Buffer.alloc(b.length + 8); r.writeUInt32BE(d.length); b.copy(r, 4); r.writeUInt32BE(zlib.crc32(b) >>> 0, b.length + 4); return r; };
const kopf = Buffer.alloc(13); kopf.writeUInt32BE(N, 0); kopf.writeUInt32BE(N, 4); kopf.set([8, 2, 0, 0, 0], 8);
const ziel = process.argv[2] || 'assets/water/wellen.png';
fs.writeFileSync(ziel, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), block('IHDR', kopf), block('IDAT', zlib.deflateSync(roh, {level: 9})), block('IEND', Buffer.alloc(0))]));
console.log(ziel, wellen, 'Wellen', fs.statSync(ziel).size, 'Bytes');
