// Clips und Vorschauen des Playback Editors für alle Branches an einem Ort (Nutzervorgabe), wie die Videos (ablage.mjs) und die Aufnahmen des
// Animations-Katalogs (tools/animation/orte.js): im Haupt-Checkout unter tools/playback/clips und tools/playback/vorschau, nicht im Git.
// Ein Clip lässt sich nicht neu erzeugen. Darum legt der Editor jede Aufnahme zusätzlich in video/clips des Checkouts, aus dem er läuft (zum Committen).
// Gelesen wird immer zuerst die gemeinsame Ablage. Clips, die nur im Git liegen (frischer Rechner, Merge), holt abgleich() dorthin.
import {createHash} from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import {ablage} from './ablage.mjs';

const hier = root => path.join(path.resolve(ablage(root), '../..'), 'tools/playback');
export const ort = root => path.join(hier(root), 'clips');
export const vorschauen = root => path.join(hier(root), 'vorschau');
export const eigene = (root, name) => path.join(root, 'video/clips', name + '.json');
export const gemeinsam = (root, name) => path.join(ort(root), name + '.json');
export const datei = (root, name) => [gemeinsam(root, name), eigene(root, name)].find(f => fs.existsSync(f)) ?? gemeinsam(root, name);

export function anlegen(root) {
  for (const d of [ort(root), vorschauen(root)]) {
    fs.mkdirSync(d, {recursive: true});
    if (!fs.existsSync(path.join(d, '.gdignore'))) fs.writeFileSync(path.join(d, '.gdignore'), '');        // sonst importiert Godot die Töne
  }
}

// Gelöschte und umbenannte Clips {Name: [Prüfsummen]}: in anderen Branches liegen sie noch im Git und kämen sonst von dort zurück
const weg = root => path.join(ort(root), '_geloescht.json');
const geloescht = root => { try { return JSON.parse(fs.readFileSync(weg(root), 'utf8')); } catch { return {}; } };
const summe = f => createHash('sha1').update(fs.readFileSync(f)).digest('hex').slice(0, 12);
// Vor dem Löschen oder Umbenennen aufrufen
export function vergiss(root, name) {
  const d = geloescht(root);
  d[name] = [...new Set([...(d[name] ?? []), ...[gemeinsam(root, name), eigene(root, name)].filter(f => fs.existsSync(f)).map(summe)])];
  fs.writeFileSync(weg(root), JSON.stringify(d, null, 1) + '\n');
}

function kopiere(von, nach) {
  fs.mkdirSync(path.dirname(nach), {recursive: true});
  const t = fs.statSync(von);
  fs.copyFileSync(von, nach + '.tmp');
  fs.utimesSync(nach + '.tmp', t.atime, t.mtime);
  fs.renameSync(nach + '.tmp', nach);
}
// Clips, die es nur im Git dieses Checkouts gibt, in die gemeinsame Ablage holen
export function abgleich(root) {
  const d = path.join(root, 'video/clips');
  let alt;
  for (const f of fs.existsSync(d) ? fs.readdirSync(d) : []) {
    const name = f.slice(0, -5);
    if (!f.endsWith('.json') || f.startsWith('_') || fs.existsSync(gemeinsam(root, name))) continue;
    if (!(alt ??= geloescht(root))[name]?.includes(summe(path.join(d, f)))) kopiere(path.join(d, f), gemeinsam(root, name));
  }
}
// Clip in diesen Checkout legen, damit er mit dem Branch ins Git kommt (neue Aufnahme, oder ein Film benutzt ihn)
export function insGit(root, name) {
  const von = gemeinsam(root, name), nach = eigene(root, name);
  if (fs.existsSync(von) && !(fs.existsSync(nach) && summe(von) === summe(nach))) kopiere(von, nach);
}
// Szene aus film.json: "clip" zeigt auf die gemeinsame Ablage (Pfad ab root, so nehmen ihn Spiel und film.mjs)
export function mitOrt(root, s) {
  const pfad = c => path.relative(root, datei(root, path.basename(c, '.json'))).replaceAll('\\', '/');
  return {...s, ...(s.clip ? {clip: pfad(s.clip)} : {}), ...(s.teile ? {teile: s.teile.map(t => t.clip ? {...t, clip: pfad(t.clip)} : t)} : {})};
}
