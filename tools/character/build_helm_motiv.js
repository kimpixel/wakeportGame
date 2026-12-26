// Motiv „Roter Hecht“ für den Helm (eigene Zeichnung): node tools/character/build_helm_motiv.js -> assets/characters/helm_hecht.svg
// oben 1024x512: Seite (rechts = vorne), darunter 1024x256: Schriftzug; Buchstaben als Flächen, damit keine Schrift nötig ist
const fs = require('fs');
const RED = '#d8101f', YEL = '#ffc80a', WHITE = '#ffffff', DARK = '#7c0712';
const f = n => n.toFixed(1);
// Körper: Mittellinie (Schwanz oben hinten -> Maul unten vorne) und halbe Dicke
const C = [[205, 118], [270, 150], [345, 168], [430, 178], [520, 196], [605, 232], [680, 288], [742, 352], [790, 412]];
const W = [21, 32, 58, 80, 90, 88, 76, 52, 22];
const cat = (P, n) => { const r = []; for (let i = 0; i < P.length - 1; i++) for (let q = 0; q < n; q++) { const t = q / n, g = k => [].concat(P[Math.max(0, Math.min(P.length - 1, k))]), [a, b, c, d] = [g(i - 1), g(i), g(i + 1), g(i + 2)];
	r.push(b.map((_, k) => b[k] + .5 * t * ((c[k] - a[k]) + t * ((2 * a[k] - 5 * b[k] + 4 * c[k] - d[k]) + t * (3 * (b[k] - c[k]) + d[k] - a[k]))))); } r.push([].concat(P[P.length - 1])); return r; };
const L = cat(C, 10), H = cat(W, 10).map(a => a[0]), N = L.length;
const nor = i => { const a = L[Math.max(0, i - 1)], b = L[Math.min(N - 1, i + 1)], l = Math.hypot(b[0] - a[0], b[1] - a[1]); return [(b[1] - a[1]) / l, -(b[0] - a[0]) / l]; };   // zum Rücken
const at = (t, s, e = 0) => { const i = Math.max(0, Math.min(N - 1, Math.round(t * (N - 1)))), n = nor(i); return [L[i][0] + n[0] * (H[i] * s + e), L[i][1] + n[1] * (H[i] * s + e)]; };
const poly = P => 'M' + P.map(p => p.map(f).join(' ')).join('L') + 'Z', line = P => 'M' + P.map(p => p.map(f).join(' ')).join('L');
const T = [...Array(N).keys()].map(i => i / (N - 1));
const body = poly([...T.map(t => at(t, 1)), ...T.slice().reverse().map(t => at(t, -1))]);
const smooth = P => poly(cat([...P, P[0]], 8));
const fins = [
	poly(cat([[222, 104], [170, 70], [120, 22], [96, 28], [112, 82], [128, 118], [98, 160], [80, 214], [104, 222], [160, 176], [222, 146]], 6)),  // Schwanzflosse
	poly(cat([at(.13, .6), at(.10, 1, 34), at(.13, 1, 62), at(.22, 1, 58), at(.31, 1, 22), at(.36, .7)], 6)),                                 // Rückenflosse (Hecht: weit hinten)
	poly(cat([at(.16, -.6), at(.12, -1, -32), at(.16, -1, -54), at(.25, -1, -44), at(.33, -.7)], 6)),                                         // Afterflosse
	poly(cat([at(.46, -.7), at(.41, -1, -40), at(.44, -1, -62), at(.52, -1, -44), at(.56, -.7)], 6)),
	poly(cat([at(.70, -.5), at(.62, -1, -34), at(.63, -1, -62), at(.71, -1, -50), at(.77, -.6)], 6))];
const all = [...fins, body].join('');
const jaw = [.985, .95, .91, .87, .84].map((t, i) => at(t, [-.1, -.2, -.3, -.42, -.5][i]));
const gill = [.95, .5, 0, -.5, -.92].map((s, i) => at(.735 - [0, .02, .028, .02, 0][i], s));
const eye = at(.835, .38);
const flecken = [[.24, .25], [.31, -.25], [.37, .35], [.43, -.2], [.49, .4], [.55, -.15], [.61, .35], [.66, -.3]].map(([t, s]) => { const a = at(t - .018, s), b = at(t + .018, s); return line([a, b]); }).join('');
const side = `<circle cx="742" cy="330" r="196" fill="${YEL}" stroke="${WHITE}" stroke-width="16"/>
<path d="${all}" fill="${WHITE}" stroke="${WHITE}" stroke-width="26" stroke-linejoin="round"/>
<path d="${all}" fill="${RED}"/>
<path d="${flecken}" stroke="${WHITE}" stroke-width="16" stroke-linecap="round" fill="none"/>
<path d="${line(cat(gill, 6))}${line(cat(jaw, 6))}" stroke="${WHITE}" stroke-width="8" stroke-linecap="round" fill="none"/>
<circle cx="${f(eye[0])}" cy="${f(eye[1])}" r="15" fill="${WHITE}"/><circle cx="${f(eye[0] + 2)}" cy="${f(eye[1] + 2)}" r="8" fill="${DARK}"/>`;
// Buchstaben im Feld 100x140 (y nach unten)
const G = {
	W: ['0 0,26 0,33 88,46 30,64 30,77 88,84 0,110 0,94 140,66 140,55 86,44 140,16 140', 110],
	A: ['30 0,70 0,100 140,71 140,67 114,33 114,29 140,0 140', 100, '39 88,61 88,50 32'],
	K: ['0 0,28 0,28 50,62 0,96 0,56 62,100 140,67 140,37 86,28 98,28 140,0 140', 100],
	E: ['0 0,80 0,80 27,28 27,28 56,72 56,72 82,28 82,28 113,82 113,82 140,0 140', 82],
	H: ['0 0,28 0,28 54,64 54,64 0,92 0,92 140,64 140,64 82,28 82,28 140,0 140', 92],
	C: ['24 0,72 0,94 22,94 48,66 48,66 34,60 27,36 27,28 36,28 104,36 113,60 113,66 106,66 92,94 92,94 118,72 140,24 140,0 116,0 24', 94]};
const word = (w, x0, s) => { let x = 0, d = ''; for (const c of w) { const [o, b, hole] = G[c]; for (const q of [o, hole]) if (q) d += poly(q.split(',').map(p => { const [a, y] = p.split(' ').map(Number); return [x0 + (x + a) * s + (140 - y) * s * .14, 640 - 70 * s + y * s]; })); x += b + 12; } return [d, x * s]; };
const s = 1.0, wl = word('WAKE', 0, s)[1], a = word('WAKE', 512 - 14 - wl, s)[0], b = word('HACK', 512 + 14, s)[0];
const text = `<path d="${a}${b}" fill="${WHITE}" stroke="${WHITE}" stroke-width="22" stroke-linejoin="round"/><path d="${a}${b}" fill="${RED}" fill-rule="evenodd"/>`;
fs.writeFileSync(__dirname + '/../../assets/characters/helm_hecht.svg', `<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="768" viewBox="0 0 1024 768">\n${side}\n${text}\n</svg>\n`);
