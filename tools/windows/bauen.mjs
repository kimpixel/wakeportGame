// Windows-Version als ZIP bauen: node tools/windows/bauen.mjs [--probe] [--version=TEXT]
//   Ergebnis: build/windows/NAME-windows.zip, darin ein Ordner NAME mit NAME.exe, NAME.pck, musik/, LIESMICH.txt und LICENSE.txt.
//   NAME = config/name aus project.godot (ohne Leer- und Sonderzeichen).
//   --probe         ohne Export-Vorlagen, nur zum Testen und ohne ZIP: dasselbe Spielpaket, als NAME.exe liegt eine Kopie des Godot-Editors daneben
//   --version=TEXT  Anzeige unten rechts im Spiel (sonst „lokal · COMMIT“)
// Braucht die Export-Vorlagen von Godot (Editor -> Exportvorlagen verwalten). Auf GitHub baut .github/workflows/windows.yml damit nach jedem Push
// auf main; dort zeigt die Umgebungsvariable GODOT auf die Linux-Version.
// Spiel-Musik: assets/music hat ein .gdignore und steckt nicht im Spielpaket, darum liegt sie als Ordner musik/ daneben (scripts/music.gd).
import fs from 'node:fs';
import path from 'node:path';
import {execFileSync} from 'node:child_process';
import {createRequire} from 'node:module';
import {fileURLToPath} from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..'), AUS = path.join(ROOT, 'build/windows');
const PROBE = process.argv.includes('--probe'), WIN = process.platform === 'win32';
const NAME = fs.readFileSync(path.join(ROOT, 'project.godot'), 'utf8').match(/^config\/name="(.+)"/m)[1].replace(/[^A-Za-z0-9_-]/g, '');
const ORDNER = path.join(AUS, NAME), ZIP = path.join(AUS, NAME + '-windows.zip');
const arg = k => process.argv.find(a => a.startsWith(`--${k}=`))?.slice(k.length + 3);
const version = arg('version') ?? 'lokal · ' + execFileSync('git', ['rev-parse', '--short', 'HEAD'], {cwd: ROOT, encoding: 'utf8'}).trim();

fs.rmSync(ORDNER, {recursive: true, force: true});
fs.rmSync(ZIP, {force: true});
fs.mkdirSync(ORDNER, {recursive: true});

// version.txt nur für die Dauer des Exports: sonst zeigt das lokale Spiel sie statt des Branches
const vdatei = path.join(ROOT, 'version.txt'), vorher = fs.existsSync(vdatei) ? fs.readFileSync(vdatei) : null;
fs.writeFileSync(vdatei, version + '\n');
try {
  const ziel = path.join(ORDNER, NAME + (PROBE ? '.pck' : '.exe')), args = ['--headless', PROBE ? '--export-pack' : '--export-release', 'Windows', ziel];
  const [exe, vorne] = process.env.GODOT ? [process.env.GODOT, ['--path', ROOT]] : [process.execPath, ['tools/godot.js']];
  execFileSync(exe, [...vorne, ...args], {cwd: ROOT, stdio: 'inherit'});
} finally {
  if (vorher) fs.writeFileSync(vdatei, vorher); else fs.rmSync(vdatei);
}

// das eigentliche Godot, nicht die Konsolen-Version: die startet nur die Datei daneben
if (PROBE) fs.copyFileSync(createRequire(import.meta.url)('../godot.js').godot().replace('_console', ''), path.join(ORDNER, NAME + '.exe'));
for (const e of ['.exe', '.pck']) {        // Godot meldet fehlende Vorlagen nicht immer über den Exit-Code
  if (!fs.existsSync(path.join(ORDNER, NAME + e))) throw new Error(`${NAME}${e} fehlt, Export fehlgeschlagen (Export-Vorlagen installiert?)`);
}

fs.cpSync(path.join(ROOT, 'assets/music'), path.join(ORDNER, 'musik'), {recursive: true, filter: d => !d.endsWith('.gdignore')});
// Windows-Zeilenenden und BOM, damit auch ein alter Editor die Umlaute richtig zeigt
const text = t => '\ufeff' + t.replace(/\r?\n/g, '\r\n');
fs.writeFileSync(path.join(ORDNER, 'LICENSE.txt'), text(fs.readFileSync(path.join(ROOT, 'LICENSE'), 'utf8')));
fs.writeFileSync(path.join(ORDNER, 'LIESMICH.txt'), text(fs.readFileSync(path.join(ROOT, 'tools/windows/LIESMICH.txt'), 'utf8')
  .replaceAll('{NAME}', NAME).replaceAll('{VERSION}', version)));

const mb = d => (fs.statSync(d).size / 1e6).toFixed(0) + ' MB';
for (const f of fs.readdirSync(ORDNER)) console.log(`  ${f}  ${fs.statSync(path.join(ORDNER, f)).isDirectory() ? '' : mb(path.join(ORDNER, f))}`);
if (PROBE) console.log('Probe gebaut (nicht weitergeben): ' + ORDNER);
else {
  // tar.exe gehört zu Windows und schreibt auch ZIP; auf Linux zip
  if (WIN) execFileSync(path.join(process.env.SystemRoot, 'System32/tar.exe'), ['-a', '-c', '-f', ZIP, '-C', AUS, NAME], {stdio: 'inherit'});
  else execFileSync('zip', ['-q', '-r', ZIP, NAME], {cwd: AUS, stdio: 'inherit'});
  console.log(`Windows-Version gebaut: ${ZIP}  ${mb(ZIP)}`);
}
