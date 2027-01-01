// Web-Version lokal bauen (build/web), zum Testen vor dem Push: node tools/web/bauen.mjs [--nur-seite] [--ohne-shader]
//   --nur-seite    nur huelle.html, shader.js und Schrift neu (das Spiel selbst ist unverändert)
//   --ohne-shader  Shader-Liste nicht neu aufnehmen (aufnahme.mjs)
// Braucht keine Export-Vorlagen von Godot: das Spielpaket entsteht hier, die Engine (index.js, index.wasm; in jedem Build dieselbe) bindet die Seite im
// Browser von der veröffentlichten Version ein. Nach einem Wechsel der Godot-Version darum erst nach dem ersten Push wieder brauchbar.
// Danach ansehen: node tools/leitstand/server.js web-version  ->  http://localhost:8793
import fs from 'node:fs';
import path from 'node:path';
import {execFileSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..'), WEB = path.join(ROOT, 'build/web');
const ENGINE = 'https://kimpixel.github.io/wakeportGame/index', hat = a => process.argv.includes(a);
fs.mkdirSync(WEB, {recursive: true});
if (!hat('--nur-seite')) {
  execFileSync(process.execPath, ['tools/godot.js', '--headless', '--export-pack', 'Web', path.join(WEB, 'index.pck')], {cwd: ROOT, stdio: ['ignore', 'ignore', 'inherit']});
  // „Strand erkunden“ lädt dieses Paket nach
  execFileSync(process.execPath, ['tools/godot.js', '--headless', '-s', 'tools/build_strand_pack.gd', '--', path.join(WEB, 'strand.pck')], {cwd: ROOT, stdio: ['ignore', 'ignore', 'inherit']});
}

// wie der Web-Export von Godot: Platzhalter in der Seite ersetzen
const preset = fs.readFileSync(path.join(ROOT, 'export_presets.cfg'), 'utf8').replace(/\r\n/g, '\n');     // ältere Worktrees: CRLF
const config = {args: [], canvasResizePolicy: 2, emscriptenPoolSize: 8, ensureCrossOriginIsolationHeaders: true, executable: ENGINE, mainPack: 'index.pck', experimentalVK: false,
  fileSizes: {'index.pck': fs.statSync(path.join(WEB, 'index.pck')).size, [ENGINE + '.wasm']: 32012415}, focusCanvas: true, gdextensionLibs: [], godotPoolSize: 4};
const werte = {GODOT_PROJECT_NAME: 'WakeTheHack (lokal)', GODOT_HEAD_INCLUDE: preset.match(/html\/head_include="([\s\S]*?)"\nhtml\//)[1].replace(/\\"/g, '"'),
  GODOT_URL: ENGINE + '.js', GODOT_CONFIG: JSON.stringify(config), GODOT_THREADS_ENABLED: 'false'};
fs.writeFileSync(path.join(WEB, 'index.html'), fs.readFileSync(path.join(ROOT, 'tools/web/huelle.html'), 'utf8').replace(/\$(GODOT_[A-Z_]+)/g, (_, k) => werte[k]));
fs.copyFileSync(path.join(ROOT, 'tools/web/shader.js'), path.join(WEB, 'shader.js'));
fs.cpSync(path.join(ROOT, 'tools/web/schrift'), path.join(WEB, 'schrift'), {recursive: true, filter: d => !d.endsWith('.gdignore')});
if (!hat('--nur-seite') && !hat('--ohne-shader')) execFileSync(process.execPath, ['tools/web/aufnahme.mjs'], {cwd: ROOT, stdio: 'inherit'});
console.log('Web-Version gebaut: build/web');
