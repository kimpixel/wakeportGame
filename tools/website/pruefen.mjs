// Prüft die Park-Daten der Webseite: gültiges JSON, Pflichtfelder, beide Sprachen, alle genannten Dateien vorhanden.
//   node tools/website/pruefen.mjs              meldet auch, wenn in der gemeinsamen Ablage neuere Videos liegen
//   node tools/website/pruefen.mjs --videos     holt die Videos der Webseite vorher von dort nach parks/ID/video (zum Veröffentlichen)
import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {webVideos} from '../playback/ablage.mjs';

const parks = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../website/parks');
const fehler = [], holen = process.argv.includes('--videos'), alt = [];
const lies = f => { try { return JSON.parse(fs.readFileSync(f, 'utf8')); } catch (e) { fehler.push(`${path.relative(parks, f)}: ${e.message}`); return null; } };

for (const id of lies(path.join(parks, 'index.json'))?.parks ?? []) {
  const ordner = path.join(parks, id), p = lies(path.join(ordner, 'park.json'));
  if (!p) continue;
  const melde = t => fehler.push(`${id}: ${t}`);
  const datei = f => { if (!fs.existsSync(path.join(ordner, f))) melde(`Datei fehlt: ${f}`); };
  for (const k of ['id', 'name', 'ort', 'status']) if (!p[k]) melde(`Feld fehlt: ${k}`);
  if (p.id !== id) melde(`id „${p.id}“ passt nicht zum Ordner`);
  Object.values(p.modell ?? {}).forEach(datei);
  for (const s of p.setups ?? []) datei(`setups/${s.id}.glb`);
  const film = [...(p.setups ?? []).filter(s => s.video), ...(p.filme ?? []).map(id => ({id})), ...(p.tricks ?? []), ...(p.szenarien ?? []), ...(p.strand_videos ?? []), ...(p.versteckt ?? [])].map(x => x.video ?? x.id);
  for (const v of new Set(film)) for (const e of ['mp4', 'jpg', 'fahrt.json']) {
    const von = path.join(webVideos(path.resolve(parks, '../..'), id), `${v}.${e}`), nach = path.join(ordner, `video/${v}.${e}`);
    if (!fs.existsSync(von) || fs.existsSync(nach) && fs.readFileSync(von).equals(fs.readFileSync(nach))) continue;
    if (!holen) { alt.push(`${v}.${e}`); continue; }
    fs.mkdirSync(path.dirname(nach), {recursive: true});
    fs.copyFileSync(von, nach);
  }
  for (const v of new Set(film)) for (const e of ['mp4', 'jpg']) {
    datei(`video/${v}.${e}`);
    const f = path.join(ordner, `video/${v}.${e}`);
    if (e === 'mp4' && fs.existsSync(f) && fs.statSync(f).size < 1e5) melde(`Video ist leer: ${v}`);
  }
  // Texte: entweder ein Wort für alle Sprachen oder {de, en}
  (function suche(x, wo) {
    if (!x || typeof x !== 'object') return;
    if ('de' in x && !x.en) melde(`Englisch fehlt: ${wo}`);
    for (const k in x) suche(x[k], `${wo}.${k}`);
  })(p, 'park');
}
// Spendenliste: Name, beide Sprachen, Link mit https
for (const x of lies(path.join(parks, '../entwickler.json'))?.leute ?? []) {
  if (!x.name || !x.was?.de || !x.was?.en || !/^https:\/\//.test(x.spende ?? '')) fehler.push(`entwickler.json: Eintrag unvollständig (${x.name ?? 'ohne Name'})`);
}
if (alt.length) console.log('In der gemeinsamen Ablage liegen andere Videos, holen mit --videos:', alt.join(', '));
if (fehler.length) { console.error(fehler.join('\n')); process.exit(1); }
console.log('Parks in Ordnung');
