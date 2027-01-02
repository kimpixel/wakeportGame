// Legt die Videos der Webseite online ab: nur im Branch gh-pages (projekt/parks/ID/video), nie im Quellcode, der bliebe sonst
// für immer so viel größer. Hoch kommen genau die Videos, die in park.json stehen, alte verschwinden dort.
//   node tools/website/videos_hoch.mjs            holt die neuesten aus der gemeinsamen Ablage, prüft und lädt hoch (= sofort live)
//   node tools/website/videos_hoch.mjs --zeigen   zeigt nur, was sich ändern würde
// Neues Video in park.json: zuerst dieses Skript, dann park.json nach main pushen. website.yml holt sich die Videos von gh-pages,
// fehlt dort eins, bricht es ab. Nicht starten, während website.yml läuft.
import {execFileSync} from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {parkVideos} from '../playback/ablage.mjs';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..'), parks = path.join(root, 'website/parks');
const zeigen = process.argv.includes('--zeigen');
const git = (cwd, ...a) => execFileSync('git', a, {cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'inherit'], maxBuffer: 1e8}).trim();
execFileSync(process.execPath, [path.join(root, 'tools/website/pruefen.mjs'), '--videos'], {stdio: 'inherit'});

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'wake-videos-')), ziel = path.join(tmp, 'seite');
try {
  // ohne die großen Spieldateien: nur der Ordner projekt/parks wird ausgecheckt
  git(root, 'clone', '-q', '--depth', '1', '--filter=blob:none', '--sparse', '--branch', 'gh-pages', git(root, 'remote', 'get-url', 'origin'), ziel);
  git(ziel, 'config', 'core.autocrlf', 'false');
  git(ziel, 'sparse-checkout', 'set', 'projekt/parks');
  for (const k of ['user.name', 'user.email']) git(ziel, 'config', k, git(root, 'config', k));
  for (const id of JSON.parse(fs.readFileSync(path.join(parks, 'index.json'), 'utf8')).parks) {
    const nach = path.join(ziel, 'projekt/parks', id, 'video');
    fs.rmSync(nach, {recursive: true, force: true});
    for (const v of parkVideos(JSON.parse(fs.readFileSync(path.join(parks, id, 'park.json'), 'utf8')))) for (const e of ['mp4', 'jpg', 'fahrt.json']) {
      const von = path.join(parks, id, 'video', `${v}.${e}`);
      if (!fs.existsSync(von)) continue;
      fs.mkdirSync(nach, {recursive: true});
      fs.copyFileSync(von, path.join(nach, `${v}.${e}`));
    }
  }
  git(ziel, 'add', '-A', 'projekt/parks');
  const neu = git(ziel, 'diff', '--cached', '--name-status');
  console.log(neu || 'Online liegen schon dieselben Videos');
  if (neu && !zeigen) {
    git(ziel, 'commit', '-q', '-m', 'Videos der Webseite');
    git(ziel, 'push', '-q', 'origin', 'HEAD:gh-pages');
    console.log('hochgeladen');
  }
} finally { fs.rmSync(tmp, {recursive: true, force: true}); }
