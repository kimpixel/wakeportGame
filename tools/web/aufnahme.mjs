// Shader-Liste für die Web-Version schreiben: node tools/web/aufnahme.mjs [ORDNER=build/web]  ->  ORDNER/shader.json
// Startet das gebaute Spiel unsichtbar in Chrome/Edge (?aufnahme). Dort läuft es durch alle Szenarien und Grafikstufen (SoftStart._aufnahme),
// shader.js schreibt mit, welche Shader Godot verlangt, und übersetzt und zeichnet dabei nichts: geht ohne Grafikkarte, auch in web.yml.
// Fehlt die Liste, läuft das Spiel trotzdem, der erste Start hakt dann wie früher.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import {spawn} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import {starte, browser} from './server.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const web = path.resolve(process.argv[2] ?? path.join(ROOT, 'build/web')), MAX = 1200;      // s

const profil = fs.mkdtempSync(path.join(os.tmpdir(), 'wth-shader-')), t0 = Date.now();
let p, ausgabe = '', fertig;
const liste = new Promise(ok => fertig = ok);
const s = await starte(web, 0, (name, text) => name === 'shader.json' && fertig(text));
p = spawn(browser(), ['--headless=new', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--no-sandbox', '--mute-audio', '--no-first-run',
  '--enable-logging=stderr', '--window-size=1280,720', `--user-data-dir=${profil}`, `http://localhost:${s.address().port}/?aufnahme`], {stdio: ['ignore', 'ignore', 'pipe']});
p.stderr.on('data', d => ausgabe += d);
p.on('exit', () => fertig(''));
const uhr = setTimeout(() => fertig(''), MAX * 1000);
const text = await liste;
clearTimeout(uhr);
p.kill();
s.close();
s.closeAllConnections();
await new Promise(r => setTimeout(r, 500));
try { fs.rmSync(profil, {recursive: true, force: true, maxRetries: 5, retryDelay: 300}); } catch { /* der Browser räumt noch auf */ }
if (!text) {
  console.error(`Keine Liste nach ${Math.round((Date.now() - t0) / 1000)} s. Konsole des Browsers:\n` + ausgabe.split('\n').filter(z => /CONSOLE/.test(z)).slice(-40).join('\n'));
  process.exit(1);
}
const l = JSON.parse(text);
if (l.programme.length < 50) { console.error(`Nur ${l.programme.length} Shader aufgenommen, da stimmt etwas nicht`); process.exit(1); }
fs.writeFileSync(path.join(web, 'shader.json'), text);
console.log(`SHADER-LISTE ${l.programme.length} Programme, ${l.szenarien.length} Szenarien, ${Math.round(text.length / 1000)} KB, ${Math.round((Date.now() - t0) / 1000)} s`);
process.exit(0);
