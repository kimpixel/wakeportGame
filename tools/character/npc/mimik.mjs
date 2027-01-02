// Mimik für die NPC-Figuren: schreibt die Gesichtsformen lachen, zwinkern_l, zwinkern_r (l/r = Seite der Figur) in die fertige GLB-Datei.
//   node tools/character/npc/mimik.mjs NAME… [--ziel=ORDNER]      (ohne --ziel: assets/characters/npc selbst; läuft nach „npc.sh fertig“)
// Alles andere in der Datei bleibt, wie es ist (Netz, Gewichte, UV, Bilder). Wiederholbar: alte Formen werden dabei ersetzt.
// Die Formen sind gerechnet, kein Modellieren je Figur: alle haben dasselbe MakeHuman-Gesicht, Mund, Nase und Augen liegen also an denselben
// Stellen der Textur (PUNKTE, in UV). Im Spiel steuert sie FaceMimik (scripts/npcs/face_mimik.gd).
//   Lid:     dreht sich um die Augenmitte nach unten, das Unterlid kommt ein Stück entgegen; der Abstand zum Auge bleibt dabei gleich
//   Lachen:  Mundwinkel nach außen, oben und hinten, Wangen hoch, Unterlider leicht; der Mund bleibt zu (die Figuren haben keine Zähne)
import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const ORT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../../assets/characters/npc');
const FORMEN = ['lachen', 'zwinkern_l', 'zwinkern_r'];
// Maße in m für Lachen = 1 (Gesicht von Ava, andere nach Mundbreite)
const ECKE = [.0050, .0062, -.0030], WANGE = [.0022, .0042, .0026], UNTERLID = .22;
const TREFF = .40;            // wo sich die Lider treffen: 0 = am Unterlid, 1 = am Oberlid
const UEBER = .05;           // rad: so weit überlappen sich die Lider, sonst bleibt zwischen zwei Netzpunkten ein Spalt
const ZWINKER_WANGE = .55, ZWINKER_ECKE = .30, BRAUE = -.0009;

const args = process.argv.slice(2), ziel = args.find(a => a.startsWith('--ziel='))?.slice(7) ?? ORT, zeig = args.includes('--zeig');
const sm = (a, b, x) => { const t = Math.min(Math.max((x - a) / (b - a), 0), 1); return t * t * (3 - 2 * t); };
const gauss = (...d) => Math.exp(-d.reduce((s, x) => s + x * x, 0));

function lies(datei) {
  const b = fs.readFileSync(datei), n = b.readUInt32LE(12), j = JSON.parse(b.subarray(20, 20 + n));
  const bin = Buffer.from(b.subarray(28 + n, 28 + n + b.readUInt32LE(20 + n)));
  return {j, bin};
}
function werte({j, bin}, i) {
  const a = j.accessors[i], v = j.bufferViews[a.bufferView], k = {SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4}[a.type];
  const [g, f] = {5126: [4, 'readFloatLE'], 5125: [4, 'readUInt32LE'], 5123: [2, 'readUInt16LE'], 5121: [1, 'readUInt8']}[a.componentType];
  const s = v.byteStride ?? g * k, o = (v.byteOffset ?? 0) + (a.byteOffset ?? 0), out = new Float64Array(a.count * k);
  for (let n = 0; n < a.count; n++) for (let c = 0; c < k; c++) out[n * k + c] = bin[f](o + n * s + c * g);
  return out;
}

// Auge: Kugel durch die Netzpunkte (kleinste Quadrate), dann der Lidrand je Spalte = nächste Hautkante vor dem Auge über und unter der Mitte
function auge(E, P, seite) {
  const p = []; for (let i = 0; i < E.length; i += 3) if (E[i] * seite > 0) p.push([E[i], E[i + 1], E[i + 2]]);
  const M = Array.from({length: 4}, () => [0, 0, 0, 0, 0]);
  for (const [x, y, z] of p) { const r = [2 * x, 2 * y, 2 * z, 1], q = x * x + y * y + z * z; for (let a = 0; a < 4; a++) { for (let b = 0; b < 4; b++) M[a][b] += r[a] * r[b]; M[a][4] += r[a] * q; } }
  for (let c = 0; c < 4; c++) {
    let t = c; for (let r = c; r < 4; r++) if (Math.abs(M[r][c]) > Math.abs(M[t][c])) t = r;
    [M[c], M[t]] = [M[t], M[c]];
    for (let r = 0; r < 4; r++) if (r !== c) { const f = M[r][c] / M[c][c]; for (let k = c; k < 5; k++) M[r][k] -= f * M[c][k]; }
  }
  const [cx, cy, cz, d] = M.map((r, i) => r[4] / r[i]), R = Math.sqrt(d + cx * cx + cy * cy + cz * cz);
  const mitte = p.reduce((s, q) => s + q[1], 0) / p.length, xs = p.map(q => q[0]), x0 = Math.min(...xs), x1 = Math.max(...xs);
  return {cx, cy, cz, R, mitte, x0, x1};
}

function baue(name) {
  const g = lies(path.join(ORT, name + '.glb')), {j} = g, knoten = n => j.nodes.find(x => x.name === n);
  const haut = j.meshes[knoten('haut').mesh], pr = haut.primitives[0];
  const P = werte(g, pr.attributes.POSITION), U = werte(g, pr.attributes.TEXCOORD_0), I = werte(g, pr.indices), n = P.length / 3;
  const E = werte(g, j.meshes[knoten('augen').mesh].primitives[0].attributes.POSITION);
  const augen = [1, -1].map(s => auge(E, P, s));
  if (zeig) { console.log(name, augen.map(a => Object.fromEntries(Object.entries(a).map(([k, v]) => [k, +v.toFixed(4)])))); }
  return {g, haut, pr, P, U, I, n, E, augen};
}
if (zeig) {
  // Hilfe zum Einmessen: Netzpunkte nahe (x, y) auf der Vorderseite mit ihrer Lage in der Textur
  const [, , name, ...rest] = process.argv, b = baue(name);
  for (const r of rest.filter(a => /^-?[\d.]+,[\d.]+$/.test(a))) {
    const [x, y] = r.split(',').map(Number); let best = [1];
    for (let i = 0; i < b.n; i++) { const d = Math.hypot(b.P[3 * i] - x, b.P[3 * i + 1] - y) + (b.P[3 * i + 2] < .08 ? 1 : 0); if (d < best[0]) best = [d, i]; }
    const i = best[1]; console.log(r, '->', [0, 1, 2].map(k => b.P[3 * i + k].toFixed(4)).join(' '), 'uv', b.U[2 * i].toFixed(5), b.U[2 * i + 1].toFixed(5));
  }
}

// Stellen des MakeHuman-Gesichts in der Textur (bei allen Figuren gleich), eingemessen mit --zeig
const MUND = [[.90897, .49538], [.90892, .53828]];
function punkt(b, uv) {
  let best = [1]; for (let i = 0; i < b.n; i++) { const d = Math.hypot(b.U[2 * i] - uv[0], b.U[2 * i + 1] - uv[1]); if (d < best[0]) best = [d, i]; }
  if (best[0] > .004) throw Error('Punkt fehlt in der Textur: ' + uv);
  return [0, 1, 2].map(k => b.P[3 * best[1] + k]);
}

// Lidspalte je Spalte x: Winkel um die waagrechte Achse durch die Augenmitte, [Oberlid, Unterlid]
function spalte(b, a) {
  const s = Math.sign(a.cx), N = 40, rand = [], innen = a.cx - s * .0135, aussen = a.cx + s * .0135;
  const vorn = i => { const [x, y, z] = [b.P[i] - a.cx, b.P[i + 1] - a.cy, b.P[i + 2] - a.cz], r = Math.hypot(x, y, z); return z > .003 && r > a.R - .0003 && r < a.R + .008; };
  const kanten = []; for (let t = 0; t < b.I.length; t++) { const p = b.I[t] * 3, q = b.I[t % 3 === 2 ? t - 2 : t + 1] * 3; if (vorn(p) && vorn(q)) kanten.push([p, q]); }
  const w = (x, y) => Math.atan2(y - a.cy, Math.sqrt(Math.max(a.R ** 2 - (x - a.cx) ** 2 - (y - a.cy) ** 2, 1e-6)));
  const luecke = (x, von, bis) => {             // Lücke zwischen zwei Netzkanten in dieser Spalte, die am weitesten in [von, bis] liegt
    const h = [];
    for (const [p, q] of kanten) {
      const f = (x - b.P[p]) / (b.P[q] - b.P[p]);
      if (f >= 0 && f <= 1) h.push(b.P[p + 1] + (b.P[q + 1] - b.P[p + 1]) * f);
    }
    h.sort((p, q) => p - q);
    let gut = null, viel = .0004;
    for (let i = 1; i < h.length; i++) { const d = Math.min(h[i], bis) - Math.max(h[i - 1], von); if (d > viel) [gut, viel] = [[h[i - 1], h[i]], d]; }
    return gut;
  };
  // von der Mitte des Auges nach außen und innen: die Öffnung hängt zusammen, am Augenwinkel ist Schluss
  for (const r of [1, -1]) {
    let g = [a.mitte - .003, a.mitte + .003], zu = false;
    for (let k = N / 2; k >= 0 && k <= N; k += r) {
      const x = innen + (aussen - innen) * k / N, n = zu ? null : luecke(x, ...g);
      if (n) g = n; else { zu = true; g = [(g[0] + g[1]) / 2, (g[0] + g[1]) / 2]; }
      rand[k] = [w(x, g[1]), w(x, g[0])];
    }
  }
  const glatt = rand.map((_, k) => [0, 1].map(c => { let q = 0, g = 0; for (let m = -4; m <= 4; m++) { const r = rand[k + m]; if (r) { const w = Math.exp(-m * m / 2.5); q += r[c] * w; g += w; } } return q / g; }));
  return {a, bei(x) {
    const t = (x - innen) / (aussen - innen) * N, k = Math.min(Math.max(Math.floor(t), 0), N - 1), f = Math.min(Math.max(t - k, 0), 1);
    const am = sm(-.10, .02, t / N) * (1 - sm(.99, 1.12, t / N));       // an den Augenwinkeln läuft es aus
    return [0, 1].map(c => glatt[k][c] * (1 - f) + glatt[k + 1][c] * f).concat(am);
  }};
}

// Verschiebung durch die Lider: oben, unten = wie weit sie zugehen (0..1)
function lid(sp, x, y, z, oben, unten) {
  const {a} = sp, dy = y - a.cy, dz = z - a.cz, r = Math.hypot(x - a.cx, dy, dz);
  if (Math.abs(x - a.cx) > .019 || dz < -.002 || r > .032) return [0, 0, 0];
  const [wo, wu, am] = sp.bei(x), w = Math.atan2(dy, dz), ziel = wu + (wo - wu) * TREFF, ober = w > (wo + wu) / 2, drin = r < a.R + .0004;
  const nah = 1 - sm(.020, .031, r);
  const k = ober ? (ziel - UEBER - wo) * oben * (drin ? 1 : Math.max(0, 1 - Math.max(0, w - wo) / .80) ** 1.5) : (ziel + UEBER * .5 - wu) * unten * (drin ? 1 : Math.max(0, 1 - Math.max(0, wu - w) / .80) ** 1.5);
  const d = k * am * nah, c = Math.cos(d), s = Math.sin(d);
  return [0, dz * s + dy * c - dy, dz * c - dy * s - dz];
}

function formen(b) {
  const [ml, mr] = MUND.map(q => punkt(b, q)), halb = (ml[0] - mr[0]) / 2, my = (ml[1] + mr[1]) / 2, k = halb / .0228;
  const sp = b.augen.map(a => spalte(b, a));
  console.log('MIMIK Mund', halb.toFixed(4), my.toFixed(4), 'Lidspalt mm', sp.map(s => ((s.bei(s.a.cx)[0] - s.bei(s.a.cx)[1]) * s.a.R * 1000).toFixed(1)).join(' '));
  const mund = (x, y, z, seite) => {          // Mundwinkel einer Seite
    const q = x * seite, dx = q - halb, dy = (y - my) / k;
    if (q < 0 || z < b.augen[0].cz - .06) return [0, 0, 0];
    const quer = dx < 0 ? (q / halb) ** 1.7 : gauss(dx / k / .0135), w = quer * gauss(dy / (dy > 0 ? .0165 : .0125));
    return [ECKE[0] * w * seite * k, ECKE[1] * w * k, ECKE[2] * w * k];
  };
  const wange = (x, y, z, seite) => {
    const q = x * seite; if (q < 0 || z < b.augen[0].cz - .06) return [0, 0, 0];
    const w = gauss((q / k - .0365) / .0150, ((y - my) / k - .0300) / .0135) * sm(0, .012, q);
    return [WANGE[0] * w * seite, WANGE[1] * w, WANGE[2] * w];
  };
  const braue = (x, y, z, a) => [0, z < a.cz ? 0 : BRAUE * gauss((x - a.cx) / .017, (y - a.cy - .017) / .008), 0];
  const plus = (...v) => v.reduce((s, q) => [s[0] + q[0], s[1] + q[1], s[2] + q[2]], [0, 0, 0]), mal = (v, f) => v.map(q => q * f);
  const auge = i => (x, y, z) => plus(lid(sp[i], x, y, z, 1, 1), mal(wange(x, y, z, i ? -1 : 1), ZWINKER_WANGE), mal(mund(x, y, z, i ? -1 : 1), ZWINKER_ECKE), braue(x, y, z, b.augen[i]));
  return {
    lachen: (x, y, z) => plus(mund(x, y, z, 1), mund(x, y, z, -1), wange(x, y, z, 1), wange(x, y, z, -1), lid(sp[0], x, y, z, .04, UNTERLID), lid(sp[1], x, y, z, .04, UNTERLID)),
    zwinkern_l: auge(0), zwinkern_r: auge(1),
  };
}

// Normalen wie ein glattes Netz (Punkte an Texturnähten zusammengefasst)
function normalen(P, I, gleich, m) {
  const N = new Float64Array(m * 3);
  for (let t = 0; t < I.length; t += 3) {
    const [a, b, c] = [I[t] * 3, I[t + 1] * 3, I[t + 2] * 3], u = [0, 1, 2].map(k => P[b + k] - P[a + k]), v = [0, 1, 2].map(k => P[c + k] - P[a + k]);
    const q = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]];
    for (const i of [I[t], I[t + 1], I[t + 2]]) for (let k = 0; k < 3; k++) N[gleich[i] * 3 + k] += q[k];
  }
  for (let i = 0; i < m; i++) { const l = Math.hypot(N[3 * i], N[3 * i + 1], N[3 * i + 2]) || 1; for (let k = 0; k < 3; k++) N[3 * i + k] /= l; }
  return N;
}

function schreibe(name) {
  const b = baue(name), {j} = b.g, alt = b.haut.extras?.mimik;
  let bin = b.g.bin;
  if (alt) { j.accessors.length = alt.accessors; j.bufferViews.length = alt.views; bin = bin.subarray(0, alt.bytes); }
  const merk = {accessors: j.accessors.length, views: j.bufferViews.length, bytes: bin.length}, teile = [bin]; let len = bin.length;
  const view = d => { const q = Buffer.from(d.buffer, d.byteOffset, d.byteLength); j.bufferViews.push({buffer: 0, byteOffset: len, byteLength: q.length}); const pad = Buffer.alloc((4 - q.length % 4) % 4); teile.push(q, pad); len += q.length + pad.length; return j.bufferViews.length - 1; };
  const orte = new Map(), gleich = new Int32Array(b.n);
  for (let i = 0; i < b.n; i++) { const s = [0, 1, 2].map(k => Math.round(b.P[3 * i + k] * 1e5)).join(); if (!orte.has(s)) orte.set(s, orte.size); gleich[i] = orte.get(s); }
  const N0 = normalen(b.P, b.I, gleich, orte.size), F = formen(b);
  const duenn = (ix, w, minmax) => {          // nur die bewegten Punkte speichern
    j.accessors.push({componentType: 5126, count: b.n, type: 'VEC3', ...minmax, sparse: {count: ix.length, indices: {bufferView: view(Uint16Array.from(ix)), componentType: 5123}, values: {bufferView: view(Float32Array.from(w))}}});
    return j.accessors.length - 1;
  };
  b.pr.targets = FORMEN.map(f => {
    const D = new Float64Array(b.n * 3), Q = Float64Array.from(b.P);
    for (let i = 0; i < b.n; i++) { const d = F[f](b.P[3 * i], b.P[3 * i + 1], b.P[3 * i + 2]); for (let k = 0; k < 3; k++) { D[3 * i + k] = d[k]; Q[3 * i + k] += d[k]; } }
    const N1 = normalen(Q, b.I, gleich, orte.size), ix = [], p = [], q = [];
    for (let i = 0; i < b.n; i++) {
      const d = [0, 1, 2].map(k => D[3 * i + k]), e = [0, 1, 2].map(k => N1[3 * gleich[i] + k] - N0[3 * gleich[i] + k]);
      if (Math.hypot(...d) > 2e-5 || Math.hypot(...e) > .004) { ix.push(i); p.push(...d); q.push(...e); }
    }
    const ach = k => p.filter((_, i) => i % 3 === k), mm = {min: [0, 1, 2].map(k => Math.fround(Math.min(0, ...ach(k)))), max: [0, 1, 2].map(k => Math.fround(Math.max(0, ...ach(k))))};
    console.log('MIMIK', name, f, ix.length, 'Punkte, größter Weg', (Math.max(...ix.map((_, i) => Math.hypot(p[3 * i], p[3 * i + 1], p[3 * i + 2]))) * 1000).toFixed(1), 'mm');
    return {POSITION: duenn(ix, p, mm), NORMAL: duenn(ix, q, {})};
  });
  b.haut.weights = FORMEN.map(() => 0);
  b.haut.extras = {...b.haut.extras, targetNames: FORMEN, mimik: merk};
  j.buffers[0].byteLength = len;
  let t = Buffer.from(JSON.stringify(j)); t = Buffer.concat([t, Buffer.alloc((4 - t.length % 4) % 4, 32)]);
  const k = Buffer.alloc(20), h = Buffer.alloc(8);
  k.write('glTF'); k.writeUInt32LE(2, 4); k.writeUInt32LE(28 + t.length + len, 8); k.writeUInt32LE(t.length, 12); k.write('JSON', 16);
  h.writeUInt32LE(len, 0); h.write('BIN\0', 4);
  fs.mkdirSync(ziel, {recursive: true});
  fs.writeFileSync(path.join(ziel, name + '.glb'), Buffer.concat([k, t, h, ...teile]));
}
if (!zeig) for (const name of args.filter(a => !a.startsWith('--'))) schreibe(name);
