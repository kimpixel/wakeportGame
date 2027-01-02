// DLSS 5 (Neural Rendering) über fertige Einzelbilder legen, nur lokal auf diesem Rechner:
//   node tools/website/dlss5/dlss5.mjs EIN AUS [--halten=3]
// Liegen in AUS schon Bilder, werden nur die fehlenden gefiltert (Fortsetzen nach einem Abbruch).
// EIN = Ordner mit Bildern (alle gleich groß), AUS = Ordner für die gefilterten JPG mit gleichem Namen.
// Der Filter (ReShade, renodx-dlss5, Feeder, NVIDIA-Dateien) gehört nicht ins Repo: Ordner DLSS5 bzw. C:/projecte/dlss5-godot.
// Darin entsteht „video“ mit Verweisen auf diese Dateien und einer eigenen ReShade.ini, der Ordner zum Spielen bleibt unberührt.
// Die Programmdatei heißt dort immer gleich: ReShade merkt sich übersetzte Shader je Programmname und Bildgröße, das Übersetzen dauert Minuten.
import {spawn} from 'node:child_process';
import mitschrift from '../../mitschrift.js';
import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const HIER = path.dirname(fileURLToPath(import.meta.url)), SPIELER = path.join(HIER, 'spieler');
const QUELLE = process.env.DLSS5 ?? 'C:/projecte/dlss5-godot', ORT = path.join(QUELLE, 'video'), EXE = path.join(ORT, 'dlss5-video.exe');
const DATEIEN = ['dxgi.dll', 'nvngx_dlss.dll', 'nvngx_dlssnr.dll', 'renodx-dlss5.addon64', 'dlss5-feed.addon64'];
const GODOT = 'Godot_v4.8-stable_win64.exe';

export const vorhanden = () => [...DATEIEN, GODOT, 'ReShade.ini', 'ReShadePreset.ini', 'dlss5-feed.cfg', 'reshade-shaders'].every(f => fs.existsSync(path.join(QUELLE, f)));

function richteEin(fotos) {
  fs.mkdirSync(ORT, {recursive: true});
  for (const [von, nach] of [...DATEIEN.map(f => [f, f]), [GODOT, path.basename(EXE)]]) {
    const q = path.join(QUELLE, von), z = path.join(ORT, nach), a = fs.statSync(q), b = fs.statSync(z, {throwIfNoEntry: false});
    if (b && a.size === b.size && a.mtimeMs === b.mtimeMs) continue;
    fs.rmSync(z, {force: true});
    fs.linkSync(q, z);
  }
  fs.cpSync(path.join(QUELLE, 'reshade-shaders'), path.join(ORT, 'reshade-shaders'), {recursive: true});
  for (const f of ['ReShadePreset.ini', 'dlss5-feed.cfg']) fs.copyFileSync(path.join(QUELLE, f), path.join(ORT, f));
  const setze = {NeuralUplift: 1, NRPasses: 1, SavePath: fotos, FileFormat: 2, JPEGQuality: 97, FileNaming: '%Date% %Time%_%Count%', ClearAlpha: 1, SaveBeforeShot: 0, SaveOverlayShot: 0, SavePresetFile: 0,
    KeyScreenshot: '122,0,0,0', ShowFPS: 0, ShowFrameTime: 0, ShowClock: 0, ShowScreenshotMessage: 0, TutorialProgress: 4};
  let t = fs.readFileSync(path.join(QUELLE, 'ReShade.ini'), 'utf8');
  for (const [k, v] of Object.entries(setze)) t = t.replace(RegExp(`^${k}=.*$`, 'gm'), () => `${k}=${v}`);
  fs.writeFileSync(path.join(ORT, 'ReShade.ini'), t);
}

// melde(anteil 0..1, phase); gestartet(prozess) zum Abbrechen
export async function filtere(ein, aus, {halten = 3, melde = () => {}, gestartet = () => {}} = {}) {
  if (!vorhanden()) throw Error('DLSS 5 ist auf diesem Rechner nicht eingerichtet: ' + QUELLE);
  const namen = fs.readdirSync(ein).filter(f => /\.(jpg|png)$/i.test(f));
  if (!namen.length) throw Error('Keine Bilder in ' + ein);
  const fehlend = () => namen.filter(f => !fs.existsSync(path.join(aus, path.parse(f).name + '.jpg')));
  if (!fehlend().length) return {bilder: namen.length, sekunden: 0, text: ''};
  const fotos = path.join(ORT, 'fotos'), log = path.join(ORT, 'dlss5-feed.log');
  fs.rmSync(fotos, {recursive: true, force: true});
  fs.mkdirSync(fotos, {recursive: true});
  fs.mkdirSync(aus, {recursive: true});
  fs.rmSync(log, {force: true});
  richteEin(fotos);
  melde(0, 'DLSS 5 startet');
  const p = spawn(EXE, ['--path', SPIELER, '--rendering-driver', 'd3d12', '--position', '-4000,0', '--', path.resolve(ein), path.resolve(aus), fotos, String(halten)], {cwd: ORT});
  const mit = mitschrift.beginne({programm: 'DLSS 5', args: [path.resolve(ein)], ordner: process.cwd()});      // für den Leitstand
  mit.laeuft(p.pid);
  p.on('close', code => mit.ende(code));
  gestartet(p);
  let text = '', rest = '';
  const zeile = z => { const m = /^BILD (\d+) (\d+)/.exec(z); if (m) melde(m[1] / m[2], 'DLSS 5'); };
  p.stdout.on('data', d => { text += d; mit.schreib(d); const z = (rest + d).split(/\r?\n/); rest = z.pop(); z.forEach(zeile); });
  p.stderr.on('data', d => { text += d; mit.schreib(d); });
  const ab = Date.now(), uhr = setInterval(() => {
    let l = '';
    try { l = fs.readFileSync(log, 'utf8'); } catch { return; }
    if (/frame 3 delivered/.test(l)) { fs.writeFileSync(path.join(fotos, 'bereit'), ''); clearInterval(uhr); }
    else if (Date.now() - ab > 30000) melde(0, 'DLSS 5 übersetzt Shader (je Bildgröße einmal, ca. 5 min)');
  }, 300);
  const code = await new Promise((ok, nein) => p.on('close', ok).on('error', nein)).finally(() => clearInterval(uhr));
  const fehlt = fehlend();
  if (code || fehlt.length) throw Error(`DLSS 5: ${text.match(/FEHLER.*/)?.[0] ?? 'abgebrochen'} (${fehlt.length} von ${namen.length} Bildern fehlen)${process.env.LAUT ? "\n" + text : ""}`);
  return {bilder: namen.length, sekunden: (Date.now() - ab) / 1000, text};
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const [ein, aus] = process.argv.slice(2).filter(a => !a.startsWith('--')), h = process.argv.find(a => a.startsWith('--halten='));
  let war = '';
  filtere(ein, aus, {halten: h ? +h.slice(9) : 3, melde: (a, f) => { const z = `${f} ${Math.round(a * 20) * 5} %`; if (z !== war) console.log(war = z); }})
    .then(r => console.log(process.env.LAUT ? r.text : "", `${r.bilder} Bilder in ${r.sekunden.toFixed(1)} s`), e => { console.error(e.message); process.exitCode = 1; });
}
