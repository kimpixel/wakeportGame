// 3D-Material der Webseite: Rohexporte aus dem Spiel verkleinern und packen (Meshopt, WebP).
//   npm i --prefix ORDNER @gltf-transform/core @gltf-transform/extensions @gltf-transform/functions meshoptimizer sharp
//   node tools/website/modelle.mjs ORDNER [welt[:anlage]|setups|strand|wald|zufahrt|raley|teile|park:ID:GEOORDNER …]
// ORDNER enthält node_modules und die Rohdateien welt.glb (--export-glb), strand_bau.glb und strand_leute.glb (--teil), raley.glb/.json (tools/website/export_web.gd).
import fs from 'node:fs';
import path from 'node:path';
import {createRequire} from 'node:module';
import {pathToFileURL, fileURLToPath} from 'node:url';

const raw = path.resolve(process.argv[2]);
const req = createRequire(path.join(raw, 'package.json'));
const mod = async n => import(pathToFileURL(req.resolve(n)));
const {NodeIO, Document} = await mod('@gltf-transform/core');
const {ALL_EXTENSIONS} = await mod('@gltf-transform/extensions');
const F = await mod('@gltf-transform/functions');
const {MeshoptEncoder, MeshoptDecoder, MeshoptSimplifier} = await mod('meshoptimizer');
const sharp = (await mod('sharp')).default;
await Promise.all([MeshoptEncoder.ready, MeshoptDecoder.ready, MeshoptSimplifier.ready]);
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS).registerDependencies({'meshopt.encoder': MeshoptEncoder, 'meshopt.decoder': MeshoptDecoder});
const site = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../website');

const tris = m => m.listPrimitives().reduce((a, p) => a + (p.getIndices() ?? p.getAttribute('POSITION')).getCount() / 3, 0);
const total = d => d.getRoot().listNodes().reduce((a, n) => a + (n.getMesh() ? tris(n.getMesh()) : 0), 0) | 0;

function shrink(mesh, target, error = 0.02) {
  const ratio = Math.min(1, target / tris(mesh));
  if (ratio > 0.95) return;
  for (const p of mesh.listPrimitives()) F.simplifyPrimitive(p, {ratio, error, simplifier: MeshoptSimplifier});
}

async function save(d, file, {tex = 512, klein, quality = 78, flat = true, bits = 14} = {}) {
  for (const m of d.getRoot().listMaterials()) if (/^(pool_water|water_depth)/.test(m.getName())) m.setBaseColorFactor([.03, .42, .47, 1]);   // im Spiel ein Shader
  const steps = [F.dedup(), F.prune()];
  if (flat) steps.push(F.flatten(), F.join({keepNamed: false}), F.prune());
  if (klein) steps.push(F.textureCompress({encoder: sharp, targetFormat: 'webp', resize: [tex / 2, tex / 2], quality, pattern: klein}));
  steps.push(F.textureCompress({encoder: sharp, targetFormat: 'webp', resize: [tex, tex], quality}), F.meshopt({encoder: MeshoptEncoder, level: 'high', quantizePosition: bits}));
  await d.transform(...steps);
  fs.mkdirSync(path.dirname(file), {recursive: true});
  await io.write(file, d);
  console.log(path.relative(site, file), total(d), 'Dreiecke', (fs.statSync(file).size / 1e6).toFixed(2), 'MB');
}

const drop = n => { n.listChildren().forEach(drop); n.dispose(); };

// Strand mit Leuten: Figuren stark vereinfacht (man sieht sie aus einigen Metern)
async function strand() {
  const [d, leute] = await Promise.all(['strand_bau.glb', 'strand_leute.glb'].map(f => io.read(path.join(raw, f))));
  F.mergeDocuments(d, leute);
  const [oben, dazu] = d.getRoot().listScenes();
  dazu.listChildren().forEach(n => oben.addChild(n));
  dazu.dispose();
  await d.transform(F.unpartition());
  // Bilder der Leute kleiner als die der Bauten
  for (const n of d.getRoot().listNodes()) if (n.getName().startsWith('Gast')) n.getMesh()?.listPrimitives().forEach(p => p.getMaterial()?.getBaseColorTexture()?.setName('gast'));
  await d.transform(F.weld());
  const seen = new Set();
  // Birnen der Lichterketten: eigenes Material, die Seite lässt sie abends leuchten (szene_see.js)
  const birnen = d.createMaterial('Birnen').setBaseColorFactor([1, .82, .55, 1]).setRoughnessFactor(1).setMetallicFactor(0);
  for (const n of d.getRoot().listNodes()) {
    const m = n.getMesh();
    if (!m) continue;
    const t = tris(m), name = n.getName();
    if (/Strand_\w+_licht/.test(name)) { console.log('Birnen', name, t); m.listPrimitives().forEach(p => p.setMaterial(birnen)); continue; }
    if (/Wasserpark/.test(name)) {      // eigene Rauheit: bleibt ein eigenes Netz (das Parkmodell blendet ihn aus)
      shrink(m, 24000, 0.01);
      m.listPrimitives().forEach(p => p.getMaterial().setRoughnessFactor(.7));
      continue;
    }
    if (/^(Zaun|Fahne)_/.test(name)) continue;      // Seil-Absperrung (grobes Netz) und Fahnen bleiben, wie sie sind
    if (t > 100000 || /eyelash|eyebrow|_auge|low-poly|Riemen|werbung/i.test(name)) { n.dispose(); continue; }   // Seile der Absperrung, Augen, Werbeplanen
    if (seen.has(m)) continue;
    seen.add(m);
    if (name.startsWith('Gast')) shrink(m, Math.max(60, t * .2), 0.03);
    else if (/vest|boot|Helm|MeshInstance3D\d+$/.test(name) && t > 3000) shrink(m, Math.max(300, t * 0.08), 0.05);
    else if (t > 6000) shrink(m, t * 0.4, 0.01);
  }
  await save(d, path.join(site, 'parks/wakeport/strand.glb'), {tex: 1024, klein: /^gast$/, quality: 72, bits: 15});
}

// Drähte der Zäune (5 mm) wären im Browser dünner als ein Bildpunkt: lange, schmale Dreiecke auf jeder Seite um `mehr` verbreitern
function dicker(a, b, c, mehr) {
  const sub = (p, q) => p.map((v, i) => v - q[i]), dot = (p, q) => p[0] * q[0] + p[1] * q[1] + p[2] * q[2], len = p => Math.sqrt(dot(p, p));
  for (const [p, q, r] of [[a, b, c], [b, c, a], [c, a, b]]) {
    const kurz = sub(q, p), k = len(kurz);
    if (k < 1e-5 || k > 0.012 || len(sub(r, p)) < 0.12) continue;
    const u = kurz.map(v => v / k), seite = Math.abs(dot(sub(r, p), u)) < Math.abs(dot(sub(r, q), u)) ? -1 : 1;
    for (let i = 0; i < 3; i++) { p[i] -= u[i] * mehr; q[i] += u[i] * mehr; r[i] += u[i] * mehr * seite; }
    return true;
  }
}

// Zufahrt vom Tor bis zum Strand (export_web.gd mit --nur=zugang,tor_blau), kommt erst mit dem Strand auf die Seite
async function zufahrt() {
  const d = await io.read(path.join(raw, 'zufahrt_roh.glb'));
  // Werbetafeln fremder Marken und das Foto vor dem Tor bleiben auf der Webseite weg
  const tafeln = JSON.parse(fs.readFileSync(path.resolve(site, '../assets/buildings/strand/zugang.json'))).items.filter(i => /^(werbung|foto_tafel)/.test(i.model));
  await d.transform(F.unweld());
  for (const n of d.getRoot().listNodes()) {
    const m = n.getMesh(), w = n.getWorldMatrix();
    for (const p of m?.listPrimitives() ?? []) {
      const pos = p.getAttribute('POSITION'), bleibt = [], v = [];
      for (let i = 0; i < pos.getCount(); i += 3) {
        let x = 0, z = 0;
        const ecken = [0, 1, 2].map(k => pos.getElement(i + k, []));
        if (dicker(...ecken, 0.004)) ecken.forEach((e, k) => pos.setElement(i + k, e));
        for (let k = 0; k < 3; k++) { pos.getElement(i + k, v); x += (w[0] * v[0] + w[4] * v[1] + w[8] * v[2] + w[12]) / 3; z += (w[2] * v[0] + w[6] * v[1] + w[10] * v[2] + w[14]) / 3; }
        if (!tafeln.some(t => { const r = -t.rot * Math.PI / 180, a = x - t.x, b = z - t.z; return Math.abs(a * Math.cos(r) + b * Math.sin(r)) < 2.3 && Math.abs(-a * Math.sin(r) + b * Math.cos(r)) < 1; })) bleibt.push(i, i + 1, i + 2);
      }
      p.setIndices(d.createAccessor().setType('SCALAR').setArray(new Uint32Array(bleibt)).setBuffer(d.getRoot().listBuffers()[0]));
    }
  }
  await d.transform(F.weld());
  await save(d, path.join(site, 'parks/wakeport/zufahrt.glb'), {tex: 1024, quality: 72, bits: 15});
}

// Gelände, Anlagen, Features: je Schicht eine Datei (die Seite zeigt sie auch einzeln)
const LAYERS = {gelaende: /^Gelaende/, anlage: /^(Anlage|Bojen)/, features: /^Features/};
async function welt(nur) {      // nur = eine Schicht, die anderen bleiben
  const geo = path.resolve(site, '../assets/geo');
  const kern = nur && nur !== 'gelaende' ? null : await sandbild(geo);
  await Promise.all(Object.entries(LAYERS).filter(([l]) => !nur || l === nur).map(async ([layer, re]) => {
    const d = await io.read(path.join(raw, 'welt.glb'));
    const top = d.getRoot().listScenes()[0].listChildren()[0];
    for (const g of top.listChildren()) if (!re.test(g.getName())) drop(g);
    await d.transform(F.prune({keepAttributes: true}), F.weld());
    // Der Export lässt die Bilder weg: Endmasten und Rollen bekommen Zink, Sockel Beton (wie CableSystem.END_MAST_IMAGES)
    const stoff = {};
    const bild = (datei, rauh) => stoff[datei] ??= d.createMaterial(datei).setRoughnessFactor(rauh).setMetallicFactor(0).setBaseColorTexture(
      d.createTexture(datei).setImage(fs.readFileSync(path.resolve(site, '../assets/buildings/strand', datei + '.jpg'))).setMimeType('image/jpeg'));
    for (const n of layer === 'anlage' ? d.getRoot().listNodes() : []) for (const p of n.getMesh()?.listPrimitives() ?? []) {
      if (/^endmast_sockel/.test(n.getName())) p.setMaterial(bild('mast_ankerblock_beton', .9));
      else if (/^endmast(?!_)/.test(n.getName()) || p.getMaterial()?.getName() === 'Mast') p.setMaterial(bild('mast_mast_textur', .55));
    }
    for (const n of d.getRoot().listNodes()) {
      const m = n.getMesh();
      if (!m) continue;
      const name = n.getName();
      if (layer === 'gelaende') {
        const core = name.endsWith('Kern'), img = core ? 'dop_core.jpg' : 'dop_wide.jpg';
        shrink(m, core ? 26000 : 34000, 0.002);
        const t = d.createTexture(img).setImage(core ? kern : fs.readFileSync(path.join(geo, img))).setMimeType('image/jpeg');
        m.listPrimitives().forEach(p => p.getMaterial().setBaseColorTexture(t).setBaseColorFactor([1, 1, 1, 1]));
      } else if (tris(m) > 3000 && !/^endmast/.test(name)) shrink(m, tris(m) * 0.15, 0.02);
    }
    await save(d, path.join(site, 'parks/wakeport', layer + '.glb'), {tex: layer === 'anlage' ? 512 : 2048, quality: 72, bits: 16});
  }));
}

// Alle Feature-Setups, je eines eine Datei (setups.glb aus --export-glb mit --export-setups=all), beide Bahnen; auf die Webseite nur, was in park.json steht
async function setups() {
  const eins = await io.read(path.join(raw, 'setups.glb')), oben = d => d.getRoot().listScenes()[0].listChildren()[0].listChildren();
  const auf = JSON.parse(fs.readFileSync(path.join(site, 'parks/wakeport/park.json'))).setups.map(s => 'Features_' + s.id.replaceAll('-', '_'));
  const namen = oben(eins).map(g => g.getName()).filter(n => auf.includes(n));
  const packen = await io.writeBinary((() => { oben(eins).filter(g => !g.getName().startsWith('Features_')).forEach(drop); return eins; })());
  await Promise.all(namen.map(async name => {
    const d = await io.readBinary(packen);
    for (const g of oben(d)) if (g.getName() !== name) drop(g);
    await d.transform(F.prune(), F.weld());
    for (const n of d.getRoot().listNodes()) if (n.getMesh() && tris(n.getMesh()) > 1500) shrink(n.getMesh(), tris(n.getMesh()) * 0.3, 0.01);
    await save(d, path.join(site, 'parks/wakeport/setups', name.slice(9).replaceAll('_', '-') + '.glb'), {bits: 16});
  }));
}

// Luftbild am Strand: gemalter Sand (sand_maske.png, rot) in der Sandfarbe des Spiels, Schatten und Spuren des Luftbilds bleiben zart
async function sandbild(geo) {
  const S = 2048, lese = (n, blur) => { let b = sharp(path.join(geo, n)).removeAlpha().resize(S, S); if (blur) b = b.blur(blur); return b.raw().toBuffer(); };
  const [foto, maske, korn] = await Promise.all([lese('dop_core.jpg'), lese('sand_maske.png', 1.5), sharp(path.join(geo, 'sand.jpg')).resize(512, 512).greyscale().raw().toBuffer()]);
  const FARBE = [226, 208, 176];
  for (let i = 0; i < S * S; i++) {
    const m = maske[i * 3] / 255 * (1 - maske[i * 3 + 2] / 255 * 0.7), x = i % S, y = (i / S) | 0;
    const licht = 0.9 + ((foto[i * 3] + foto[i * 3 + 1] + foto[i * 3 + 2]) / 765 - 0.5) * 0.35 + (korn[(y % 512) * 512 + x % 512] / 255 - 0.6) * 0.35;
    for (let k = 0; k < 3; k++) foto[i * 3 + k] = Math.max(0, Math.min(255, foto[i * 3 + k] * (1 - m) + FARBE[k] * licht * m));
  }
  return sharp(foto, {raw: {width: S, height: S, channels: 3}}).jpeg({quality: 92}).toBuffer();
}

// Der Trick: Skelett und Animation bleiben erhalten
async function raley() {
  const d = await io.read(path.join(raw, 'raley.glb'));
  await d.transform(F.weld());
  for (const n of d.getRoot().listNodes()) {
    const m = n.getMesh();
    if (m?.listPrimitives().some(p => p.getMaterial()?.getName() === 'wasserwand')) { n.dispose(); continue; }   // Gischt zeichnet die Seite selbst
    if (m && tris(m) > 5000) shrink(m, n.getName() === 'Haut_vest' ? 9000 : 6500, 0.004);
  }
  await d.transform(F.resample());
  await save(d, path.join(site, 'modelle/raley.glb'), {tex: 1024, quality: 80, flat: false});
  fs.copyFileSync(path.join(raw, 'raley.json'), path.join(site, 'modelle/raley.json'));
}

// Einzelne Features für den Baukasten (aus dem Utopia-Setup, Knoten nach Bauteil benannt über die Reihenfolge der Datei)
async function teile() {
  const d = await io.read(path.join(raw, 'welt.glb'));
  const top = d.getRoot().listScenes()[0].listChildren()[0];
  const groups = top.listChildren();
  const feat = groups.find(g => g.getName().startsWith('Features'));
  const want = {Node3D422: 'kicker_m', Node3D432: 'kicker_l', Node3D462: 'port_plaza', Node3D51: 'pyramid', Node3D522: 'a_frame', Node3D542: 'pool', Node3D67: 'transition_rail', Node3D68: 'down_ledge', Node3D732: 'pro_rail', Node3D75: 'pipe_long'};
  for (const g of groups) if (g !== feat) drop(g);
  for (const n of feat.listChildren()) {
    const w = want[n.getName()];
    if (!w) { drop(n); continue; }
    n.setName(w).setTranslation([0, 0, 0]);
  }
  await d.transform(F.prune(), F.weld());
  await save(d, path.join(site, 'modelle/features.glb'), {flat: false});
}

// Kronen des Waldes (export_web.gd --wald=ORDNER/wald.bin): Blattbilder des Spiels dazu, vom Laub nur die belaubte obere Hälfte
async function wald() {
  const d = await io.read(path.join(raw, 'wald_kronen.glb')), bilder = {};
  for (const [art, datei] of [['Laub', 'laub.png'], ['Nadel', 'nadeln.png']]) {
    const b = await sharp(path.resolve(site, '../assets/baeume', datei)).extract({left: 0, top: 0, width: 512, height: 512}).png().toBuffer();
    bilder[art] = d.createTexture(art).setImage(b).setMimeType('image/png');
  }
  for (const m of d.getRoot().listMaterials()) m.setBaseColorTexture(bilder[m.getName().split('_')[0]]).setAlphaMode('MASK').setDoubleSided(true).setRoughnessFactor(m.getName().includes('karten') ? .9 : 1);   // verschieden, sonst fasst dedup sie zusammen
  await save(d, path.join(site, 'parks/wakeport/kronen.glb'), {flat: false, quality: 82});
  for (const n of ['wald.bin', 'pflanzen.bin']) fs.copyFileSync(path.join(raw, n), path.join(site, 'parks/wakeport', n));
  // Gras, Schilf, trockenes Schilf nebeneinander in einem Bild
  const T = 256, kacheln = await Promise.all([0, 1, 2].map(k => sharp(path.join(raw, `pflanzen_${k}.png`)).resize(T, T, {fit: 'fill'}).png().toBuffer()));
  await sharp({create: {width: T * 3, height: T, channels: 4, background: {r: 90, g: 110, b: 60, alpha: 0}}}).composite(kacheln.map((input, k) => ({input, left: k * T, top: 0})))
    .webp({quality: 86, alphaQuality: 90, exact: true}).toFile(path.join(site, 'parks/wakeport/pflanzen.webp'));
}

// Gelände eines weiteren Parks direkt aus seinem Geo-Ordner (geo.json, terrain.bin = Höhe in mm + 20 m, dop_wide.jpg)
async function park(id, dir) {
  const g = JSON.parse(fs.readFileSync(path.join(dir, 'geo.json')));
  const {w, h, e0, n0} = g.area, buf = fs.readFileSync(path.join(dir, 'terrain.bin'));
  const o = Object.values(g.masts)[0], S = 5, nx = Math.floor((w - 1) / S), ny = Math.floor((h - 1) / S);
  const pos = [], uv = [], idx = [];
  const at = (x, y) => HEIGHT(buf, w, h, x, y);
  for (let j = 0; j <= ny; j++) for (let i = 0; i <= nx; i++) {
    pos.push(e0 + i * S - o[0], at(i * S, j * S), -(n0 + h - j * S - o[1]));
    uv.push(i * S / w, j * S / h);
  }
  for (let j = 0; j < ny; j++) for (let i = 0; i < nx; i++) {
    const a = j * (nx + 1) + i, b = a + 1, c = a + nx + 1;
    idx.push(a, c + 1, b, a, c, c + 1);
  }
  const d = new Document(), b = d.createBuffer();
  const acc = (t, arr) => d.createAccessor().setType(t).setArray(arr).setBuffer(b);
  const tex = d.createTexture('luftbild').setImage(fs.readFileSync(path.join(dir, 'dop_wide.jpg'))).setMimeType('image/jpeg');
  const prim = d.createPrimitive().setAttribute('POSITION', acc('VEC3', new Float32Array(pos))).setAttribute('TEXCOORD_0', acc('VEC2', new Float32Array(uv)))
    .setIndices(acc('SCALAR', new Uint32Array(idx))).setMaterial(d.createMaterial('Luftbild').setBaseColorTexture(tex).setRoughnessFactor(1).setMetallicFactor(0));
  const m = d.createMesh('Gelaende').addPrimitive(prim);
  d.createScene().addChild(d.createNode('Gelaende').setMesh(m));
  await d.transform(F.normals({overwrite: true}), F.weld());
  shrink(m, 40000, 0.002);
  await save(d, path.join(site, 'parks', id, 'gelaende.glb'), {tex: 1536, quality: 74, bits: 16});
  const mast = Object.fromEntries(Object.entries(g.masts).map(([k, v]) => [k, [+(v[0] - o[0]).toFixed(1), +(-(v[1] - o[1])).toFixed(1)]]));
  console.log('Masten für park.json:', JSON.stringify(mast));
}
// Höhen: uint16, zeilenweise von Norden nach Süden (siehe scripts/geo.gd)
function HEIGHT(buf, w, h, x, y) {
  return buf.readUInt16LE((y * w + x) * 2) * 0.001 - 20;
}

const jobs = process.argv.slice(3);
await Promise.all((jobs.length ? jobs : ['welt', 'strand', 'raley', 'teile']).map(j => {
  const [k, id, ...dir] = j.split(':');
  return k === 'park' ? park(id, dir.join(':')) : ({welt, setups, strand, wald, zufahrt, raley, teile})[k](id);
}));
