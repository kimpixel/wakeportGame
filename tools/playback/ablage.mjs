// Gemeinsame Ablage der fertigen Videos: HAUPT-CHECKOUT/build/videos (nicht im Git). Alle Worktrees lesen und schreiben dort,
// damit jede Session dieselben Videos sieht: web/PARK/ID.mp4, insta/ID.mp4 (je mit Standbild) und stand.json (stand.mjs).
// In website/parks/PARK/video liegt nur die Kopie zum Veröffentlichen: node tools/website/pruefen.mjs --videos
import {execFileSync} from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';

const orte = new Map();
export function ablage(root) {
  if (!orte.has(root)) {
    let haupt = root;
    try { haupt = path.dirname(execFileSync('git', ['rev-parse', '--path-format=absolute', '--git-common-dir'], {cwd: root, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], windowsHide: true}).trim()); } catch { /* kein Git: im Projekt selbst */ }
    orte.set(root, path.join(haupt, 'build/videos'));
  }
  return orte.get(root);
}
export const webVideos = (root, park) => path.join(ablage(root), 'web', park);
export const instaVideos = root => path.join(ablage(root), 'insta');
// Ordner anlegen; .gdignore, sonst importiert Godot die Standbilder
export function anlegen(root, ...ordner) {
  for (const o of [ablage(root), ...ordner]) fs.mkdirSync(o, {recursive: true});
  const g = path.join(ablage(root), '.gdignore');
  if (!fs.existsSync(g)) fs.writeFileSync(g, '');
}
// Alle Videos, die ein Park (Inhalt von park.json) auf der Webseite zeigt
export const parkVideos = p => [...new Set([...(p.setups ?? []).filter(s => s.video), ...(p.filme ?? []).map(id => ({id})), ...(p.tricks ?? []), ...(p.szenarien ?? []), ...(p.strand_videos ?? []), ...(p.versteckt ?? [])].map(x => x.video ?? x.id))];
