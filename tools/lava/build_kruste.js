// Kruste der Lava (Szenario „Der Boden ist Lava“): eigene, nahtlose Karten für shaders/water.gdshaderinc (lava_see).
//   node tools/lava/build_kruste.js     (ca. 1 min, danach node tools/godot.js --headless --import)
// Ergebnis: assets/water/kruste_hoehe.jpg  Höhe 0 (Grund der Spalte) … 1 (oberste Scholle)
//           assets/water/kruste_relief.jpg R, G = Neigung in x, z, B = Umgebungsschatten (1 = frei)
// Alles gerechnet, nichts aus fremden Texturen: geborstene Schollen (Voronoi mit echtem Abstand zum Rand), jede mit eigener Höhe
// und Schräglage, darin feinere Brüche, Wülste wie bei Stricklava, Poren und Geröll in den Spalten.
const fs = require('fs'), path = require('path'), zlib = require('zlib'), { execFileSync } = require('child_process'), os = require('os');
const N = +(process.argv[2] || 2048);
const KACHEL = 14.0;      // m, gleich in water.gdshaderinc (KRUSTE_M)
const DICKE = 0.45;       // m Höhe 0 … 1, gleich in water.gdshaderinc (KRUSTE_H)

function hash(x, y, s) {
	let h = Math.imul(x, 374761393) ^ Math.imul(y, 668265263) ^ Math.imul(s, 1274126177);
	h = Math.imul(h ^ (h >>> 13), 1274126177);
	h = Math.imul(h ^ (h >>> 15), 2246822519);
	return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
}
const mod = (a, n) => ((a % n) + n) % n;
const clamp = (x, a = 0, b = 1) => x < a ? a : x > b ? b : x;
const ss = (a, b, x) => { x = clamp((x - a) / (b - a)); return x * x * (3 - 2 * x); };
const mix = (a, b, t) => a + (b - a) * t;

// Gitter-Rauschen mit Periode n (u, v 0..1)
function noise(u, v, n, s) {
	const x = u * n, y = v * n, ix = Math.floor(x), iy = Math.floor(y);
	let fx = x - ix, fy = y - iy;
	fx = fx * fx * fx * (fx * (fx * 6 - 15) + 10); fy = fy * fy * fy * (fy * (fy * 6 - 15) + 10);
	const x0 = mod(ix, n), x1 = mod(ix + 1, n), y0 = mod(iy, n), y1 = mod(iy + 1, n);
	return mix(mix(hash(x0, y0, s), hash(x1, y0, s), fx), mix(hash(x0, y1, s), hash(x1, y1, s), fx), fy);
}
function fbm(u, v, n, s, o) {
	let a = 0.5, r = 0, g = 0;
	for (let i = 0; i < o; i++) { r += a * noise(u, v, n, s + i); g += a; a *= 0.5; n *= 2; }
	return r / g;
}
// Voronoi mit Periode n: Abstand zum Rand der Zelle (in Zellen), Nummer der Zelle, Lage zur Zellmitte
const V = { rand: 0, cx: 0, cy: 0, dx: 0, dy: 0 };
function voronoi(u, v, n, s, jit) {
	const x = u * n, y = v * n, ix = Math.floor(x), iy = Math.floor(y), fx = x - ix, fy = y - iy;
	let best = 9, mx = 0, my = 0, mgx = 0, mgy = 0;
	for (let j = -1; j <= 1; j++) for (let i = -1; i <= 1; i++) {
		const cx = mod(ix + i, n), cy = mod(iy + j, n);
		const rx = i + 0.5 + (hash(cx, cy, s) - 0.5) * jit - fx, ry = j + 0.5 + (hash(cx, cy, s + 1) - 0.5) * jit - fy;
		const d = rx * rx + ry * ry;
		if (d < best) { best = d; mx = rx; my = ry; mgx = i; mgy = j; }
	}
	let rand = 9;
	for (let j = -2; j <= 2; j++) for (let i = -2; i <= 2; i++) {
		const gx = mgx + i, gy = mgy + j;
		const cx = mod(ix + gx, n), cy = mod(iy + gy, n);
		const rx = gx + 0.5 + (hash(cx, cy, s) - 0.5) * jit - fx, ry = gy + 0.5 + (hash(cx, cy, s + 1) - 0.5) * jit - fy;
		const ex = rx - mx, ey = ry - my, l = ex * ex + ey * ey;
		if (l > 1e-5) rand = Math.min(rand, (0.5 * (mx + rx) * ex + 0.5 * (my + ry) * ey) / Math.sqrt(l));
	}
	V.rand = rand; V.cx = mod(ix + mgx, n); V.cy = mod(iy + mgy, n); V.dx = -mx; V.dy = -my;
}

const H = new Float32Array(N * N);
for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) {
	const u = i / N, v = j / N;
	// Ränder zackig: grob verbogen, fein ausgebrochen
	const wu = u + (fbm(u, v, 14, 11, 3) - 0.5) * 0.05 + (fbm(u, v, 90, 17, 3) - 0.5) * 0.012;
	const wv = v + (fbm(u, v, 14, 21, 3) - 0.5) * 0.05 + (fbm(u, v, 90, 27, 3) - 0.5) * 0.012;
	voronoi(wu, wv, 8, 1, 0.95);
	const e1 = V.rand, id = hash(V.cx, V.cy, 5), id2 = hash(V.cx, V.cy, 6), lx = V.dx, ly = V.dy, ang = hash(V.cx, V.cy, 7) * 6.2832;
	voronoi(wu + 0.013, wv + 0.037, 23, 31, 1.0);
	const e2 = V.rand, kid = hash(V.cx, V.cy, 35), kx = V.dx, ky = V.dy, kang = hash(V.cx, V.cy, 36) * 6.2832;
	voronoi(wu + 0.3, wv + 0.1, 74, 51, 1.0);
	const e3 = V.rand, gid = hash(V.cx, V.cy, 55);
	const spalt = 0.03 + 0.075 * ss(0.3, 0.75, fbm(u, v, 5, 61, 2));
	const wand = ss(spalt * 0.45, spalt + 0.05, e1);             // steile Bruchkante
	const buckel = 1 - (1 - clamp(e1 / 0.42)) ** 2;
	let platte = 0.52 + 0.24 * id + 0.12 * buckel + 0.2 * (lx * Math.cos(ang) + ly * Math.sin(ang));
	// feinere Brüche: je Scholle verschieden stark zersprungen, die Stücke leicht verkippt
	const bruch = 0.25 + 0.75 * ss(0.25, 0.8, id2);
	const riss2 = ss(0.0, 0.1 + 0.05 * kid, e2);
	platte += bruch * (0.13 * (kid - 0.5) + 0.14 * (kx * Math.cos(kang) + ky * Math.sin(kang)));
	platte -= bruch * 0.34 * (1 - riss2);
	// Stricklava: Wülste quer zur Fließrichtung auf glatten Schollen
	const quer = (lx * Math.cos(ang) + ly * Math.sin(ang)) * 34 + fbm(u, v, 20, 71, 3) * 13;
	platte += (1 - bruch) * 0.05 * (1 - Math.abs(Math.sin(quer))) * riss2;
	// raue Oberfläche, Poren
	const rau = fbm(u, v, 60, 81, 5) - 0.5;
	const por = noise(u, v, 420, 91);
	platte += rau * 0.17 - 0.05 * ss(0.72, 0.95, por) - 0.035 * (1 - ss(0.0, 0.12, e3)) * bruch;
	// Geröll in den Spalten
	const geroell = gid > 0.62 ? 0.26 * ss(0.03, 0.3, e3) * (0.4 + 0.6 * gid) : 0;
	const grund = 0.03 + geroell + 0.05 * rau;
	H[j * N + i] = clamp(mix(grund, platte, wand));
}

// Umgebungsschatten: wie tief liegt der Punkt unter seiner Umgebung, in mehreren Umkreisen
function weich(src, r) {
	const t = new Float32Array(N * N), o = new Float32Array(N * N), k = 2 * r + 1;
	for (let p = 0; p < 2; p++) {
		const a = p ? o : src;
		for (let j = 0; j < N; j++) { let s = 0; for (let i = -r; i <= r; i++) s += a[j * N + mod(i, N)];
			for (let i = 0; i < N; i++) { t[j * N + i] = s / k; s += a[j * N + mod(i + r + 1, N)] - a[j * N + mod(i - r, N)]; } }
		for (let i = 0; i < N; i++) { let s = 0; for (let j = -r; j <= r; j++) s += t[mod(j, N) * N + i];
			for (let j = 0; j < N; j++) { o[j * N + i] = s / k; s += t[mod(j + r + 1, N) * N + i] - t[mod(j - r, N) * N + i]; } }
	}
	return o;
}
const AO = new Float32Array(N * N).fill(1), px = N / KACHEL;
for (const [m, kraft] of [[0.025, 3.0], [0.08, 2.2], [0.25, 1.5]]) {
	const w = weich(H, Math.max(1, Math.round(m * px)));
	for (let k = 0; k < H.length; k++) AO[k] *= clamp(1 - kraft * Math.max(0, w[k] - H[k] + 0.01));
}
const hoehe = Buffer.alloc(N * N * 3), relief = Buffer.alloc(N * N * 3), f = DICKE * px / 2;
for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) {
	const k = j * N + i;
	const gx = (H[j * N + mod(i + 1, N)] - H[j * N + mod(i - 1, N)]) * f, gy = (H[mod(j + 1, N) * N + i] - H[mod(j - 1, N) * N + i]) * f;
	const l = Math.sqrt(gx * gx + gy * gy + 1);
	hoehe[k * 3] = hoehe[k * 3 + 1] = hoehe[k * 3 + 2] = Math.round(H[k] * 255);
	relief[k * 3] = Math.round((0.5 - 0.5 * gx / l) * 255);
	relief[k * 3 + 1] = Math.round((0.5 - 0.5 * gy / l) * 255);
	relief[k * 3 + 2] = Math.round(clamp(AO[k], 0.06) * 255);
}

function png(file, rgb) {
	const roh = Buffer.alloc(N * (N * 3 + 1));
	for (let j = 0; j < N; j++) rgb.copy(roh, j * (N * 3 + 1) + 1, j * N * 3, (j + 1) * N * 3);
	const teil = (typ, d) => { const b = Buffer.alloc(12 + d.length); b.writeUInt32BE(d.length, 0); b.write(typ, 4, 'latin1'); d.copy(b, 8);
		b.writeUInt32BE(zlib.crc32(b.subarray(4, 8 + d.length)) >>> 0, 8 + d.length); return b; };
	const kopf = Buffer.alloc(13); kopf.writeUInt32BE(N, 0); kopf.writeUInt32BE(N, 4); kopf[8] = 8; kopf[9] = 2;
	fs.writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), teil('IHDR', kopf), teil('IDAT', zlib.deflateSync(roh, { level: 1 })), teil('IEND', Buffer.alloc(0))]));
}
// als JPG ablegen (Windows-Bordmittel), sonst wären es zusammen über 10 MB
const ziel = path.join(__dirname, '..', '..', 'assets', 'water');
for (const [name, bild] of [['kruste_hoehe', hoehe], ['kruste_relief', relief]]) {
	const tmp = path.join(os.tmpdir(), name + '.png'), jpg = path.join(ziel, name + '.jpg');
	png(tmp, bild);
	execFileSync('powershell', ['-NoProfile', '-Command', `Add-Type -AssemblyName System.Drawing; $b=[Drawing.Image]::FromFile('${tmp}'); $c=[Drawing.Imaging.ImageCodecInfo]::GetImageEncoders()|?{$_.MimeType -eq 'image/jpeg'}; $p=New-Object Drawing.Imaging.EncoderParameters 1; $p.Param[0]=New-Object Drawing.Imaging.EncoderParameter ([Drawing.Imaging.Encoder]::Quality),93L; $b.Save('${jpg}',$c,$p); $b.Dispose()`]);
	fs.unlinkSync(tmp);
	console.log(name, Math.round(fs.statSync(jpg).size / 1024) + ' KB');
}
