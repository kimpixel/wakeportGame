// Treibeis (Nikolaus-Session): nahtlose Karte für shaders/water.gdshaderinc (eis_see).
//   node tools/eis/build_eis.js     (wenige Sekunden, Import macht tools/godot.js)
// Ergebnis: assets/water/eis.png  R = Abstand zum Rand der Scholle (0 Mitte der Fuge … 1 ab RAND_M im Inneren)
//                                 G = Eissplitter (Abstand zum Rand des Stücks, 0 = kein Stück), B = Nummer der Scholle (Zufall 0..1)
// Alles gerechnet: Bruchplatten (Voronoi mit echtem Randabstand), ein Teil davon noch einmal in kleinere Stücke zersprungen.
const fs = require('fs'), path = require('path'), zlib = require('zlib');
const N = +(process.argv[2] || 1024);
const KACHEL = 22.0;      // m, gleich in water.gdshaderinc (EIS_M)
const RAND_M = 0.6;       // m, gleich in water.gdshaderinc (EIS_RAND)

function hash(x, y, s) {
	let h = Math.imul(x, 374761393) ^ Math.imul(y, 668265263) ^ Math.imul(s, 1274126177);
	h = Math.imul(h ^ (h >>> 13), 1274126177);
	h = Math.imul(h ^ (h >>> 15), 2246822519);
	return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
}
const mod = (a, n) => ((a % n) + n) % n;
const clamp = (x, a = 0, b = 1) => x < a ? a : x > b ? b : x;
const mix = (a, b, t) => a + (b - a) * t;
function noise(u, v, n, s) {
	const x = u * n, y = v * n, ix = Math.floor(x), iy = Math.floor(y);
	let fx = x - ix, fy = y - iy;
	fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy);
	const x0 = mod(ix, n), x1 = mod(ix + 1, n), y0 = mod(iy, n), y1 = mod(iy + 1, n);
	return mix(mix(hash(x0, y0, s), hash(x1, y0, s), fx), mix(hash(x0, y1, s), hash(x1, y1, s), fx), fy);
}
const fbm = (u, v, n, s) => noise(u, v, n, s) * 0.55 + noise(u, v, n * 2, s + 1) * 0.3 + noise(u, v, n * 4, s + 2) * 0.15;
// Voronoi mit Periode n: Abstand zum Rand (in Zellen) und Zufall der Zelle
function voronoi(u, v, n, s, jit) {
	const x = u * n, y = v * n, ix = Math.floor(x), iy = Math.floor(y), fx = x - ix, fy = y - iy;
	const pt = (i, j) => { const cx = mod(ix + i, n), cy = mod(iy + j, n);
		return [i + 0.5 + (hash(cx, cy, s) - 0.5) * jit - fx, j + 0.5 + (hash(cx, cy, s + 1) - 0.5) * jit - fy]; };
	let best = 9, m, gi = 0, gj = 0;
	for (let j = -1; j <= 1; j++) for (let i = -1; i <= 1; i++) {
		const r = pt(i, j), d = r[0] * r[0] + r[1] * r[1];
		if (d < best) { best = d; m = r; gi = i; gj = j; }
	}
	let rand = 9;
	for (let j = -2; j <= 2; j++) for (let i = -2; i <= 2; i++) {
		const r = pt(gi + i, gj + j), ex = r[0] - m[0], ey = r[1] - m[1], l = ex * ex + ey * ey;
		if (l > 1e-5) rand = Math.min(rand, (0.5 * (m[0] + r[0]) * ex + 0.5 * (m[1] + r[1]) * ey) / Math.sqrt(l));
	}
	return [rand, hash(mod(ix + gi, n), mod(iy + gj, n), s + 5)];
}

const roh = Buffer.alloc(N * (N * 3 + 1));
for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) {
	const u = i / N, v = j / N;
	const wu = u + (fbm(u, v, 12, 11) - 0.5) * 0.03 + (noise(u, v, 41, 17) - 0.5) * 0.005;
	const wv = v + (fbm(u, v, 12, 21) - 0.5) * 0.03 + (noise(u, v, 41, 27) - 0.5) * 0.005;
	const [e1, id1] = voronoi(wu, wv, 8, 1, 0.95);
	const [e2, id2] = voronoi(wu + 0.11, wv + 0.07, 21, 31, 1.0);
	let m = e1 * KACHEL / 8, id = id1;
	if (id1 > 0.45) {                                         // zersprungen: schmalere Risse zwischen den Stücken
		m = Math.min(m, e2 * KACHEL / 21 * 1.3 + 0.05 * (1 - id1));
		id = mod(id1 + id2 * 0.6, 1);
	}
	const [e3, id3] = voronoi(wu + 0.3, wv + 0.1, 90, 51, 1.0);
	const stueck = id3 > 0.42 ? clamp(e3 * KACHEL / 90 / 0.09) * (0.5 + 0.5 * id3) : 0;
	const k = j * (N * 3 + 1) + 1 + i * 3;
	roh[k] = Math.round(clamp(m / RAND_M) * 255);
	roh[k + 1] = Math.round(stueck * 255);
	roh[k + 2] = Math.round(id * 255);
}
const teil = (typ, d) => { const b = Buffer.alloc(12 + d.length); b.writeUInt32BE(d.length, 0); b.write(typ, 4, 'latin1'); d.copy(b, 8);
	b.writeUInt32BE(zlib.crc32(b.subarray(4, 8 + d.length)) >>> 0, 8 + d.length); return b; };
const kopf = Buffer.alloc(13); kopf.writeUInt32BE(N, 0); kopf.writeUInt32BE(N, 4); kopf[8] = 8; kopf[9] = 2;
const ziel = path.join(__dirname, '..', '..', 'assets', 'water', 'eis.png');
fs.writeFileSync(ziel, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), teil('IHDR', kopf), teil('IDAT', zlib.deflateSync(roh, { level: 9 })), teil('IEND', Buffer.alloc(0))]));
console.log('eis.png', Math.round(fs.statSync(ziel).size / 1024) + ' KB');
