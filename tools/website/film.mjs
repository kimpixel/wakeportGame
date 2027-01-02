// Vorschau-Videos der Webseite: Szenen aus film.json im Spiel rendern (Movie Maker) und mit Blender als MP4 packen.
// Ziel ist die gemeinsame Ablage aller Worktrees (../playback/ablage.mjs); zum Veröffentlichen: pruefen.mjs --videos
//   node tools/website/film.mjs [id …]        alle bzw. nur diese Szenen; --nur-packen lässt das Rendern weg
//   --probe   schnell und klein (1280x720), Ergebnis nur im Rohdaten-Ordner, die Webseite bleibt, wie sie ist
//   --nur-spur   nur die Kameraspur (ID.fahrt.json) neu rechnen, ohne Bild; das Video bleibt
//   --neu     auch die vorgemerkten Szenen aus „drehplan“ (film.json), sonst nur mit ihrer id
// Szene mit "clip": eine von Hand gefahrene Aufnahme (video/clips/*.json aus dem Replay-Werkzeug, siehe DREHPLAN.md)
//   "bilder": 60 = flüssigeres Video, "zeitlupe": [VON, BIS, TEMPO] = langsamer in diesem Abschnitt (Spielzeit in s, wie "von")
//   "teile": [{clip, von, dauer, zeitlupe}, …] = mehrere Clips mit hartem Schnitt in einem Video (gleiche Felder wie eine Szene);
//   ID:N nimmt nur den Teil N neu auf (ab 1) und setzt dann alles neu zusammen, die Einzelbilder liegen im Rohdaten-Ordner
//   "style": N = feste Ausrüstung; ohne Angabe wird sie vor jedem Rendern neu gewürfelt (wie Taste K, die Zahl steht in der
//   Ausgabe, --style=N nimmt sie für diesen Lauf wieder), "style": false = nicht würfeln (Nikolaus-Kostüm)
//   --nur-dlss  Einzelbilder vom letzten Lauf nehmen, nur DLSS 5 und Packen (nach einem Abbruch; schon gefilterte bleiben)
//   --insta   Hochformat 1080x1920 (nicht für die Webseite)
//   "ton": false = ohne Geräusche. "musik": "Titel.mp3" aus assets/music, false = keine; ohne Angabe nur bei Clips, die mit Musik
//   aufgenommen wurden (dann der Titel des Spiels). "musikLaut": 0..1 (0.6). Musik läuft auch in der Zeitlupe und über Schnitte normal weiter
//   "dlss5": true = DLSS 5 (Neural Rendering) über jedes Bild des fertigen Schnitts legen, nur auf dem Rechner mit dem Filter (dlss5/dlss5.mjs).
//   Dauert gut eine halbe Sekunde je Bild, bei einer neuen Videogröße einmalig ca. 5 min dazu
//   "ziel": ["web", "insta"] = wofür der Film gedacht ist (ohne Angabe nur Webseite); ohne ids dreht jeder Lauf nur seine Filme
//   "grafik": 2 Hoch, 3 Ultra, 4 Max (GameSettings quality); ohne Angabe Max mit Demo-Bild (Nutzervorgabe für alle Videos)
//   Gedreht wird immer mit --alles (ganzer Strand wie zu Fuß, nichts vereinfacht), "alles": false schaltet das je Szene ab
//   --behalten   den Rohfilm (AVI, bis mehrere GB) nicht löschen; nur damit geht danach --nur-packen
// Bearbeiten im Browser: Playback Editor, node tools/playback/server.mjs (video/README.md)
// Blender: Umgebungsvariable BLENDER, sonst der übliche Ort. Rohdaten: Ordner WEBSITE_ROH bzw. Temp.
import {spawn} from 'node:child_process';
import {createRequire} from 'node:module';
import mitschrift from '../mitschrift.js';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {HOERBAR, MUSIK, gemeldet, laut, titel, wav} from './ton.mjs';
import {anlegen, instaVideos, webVideos} from '../playback/ablage.mjs';
import {GRAFIK, merke, schnitt, spielstand} from '../playback/stand.mjs';
import {filtere} from './dlss5/dlss5.mjs';
import {abgleich, mitOrt} from '../playback/clips.mjs';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const first = (...p) => p.find(f => f && fs.existsSync(f));
// Godot läuft über die gemeinsame Warteschlange aller Sessions (tools/godot.js): eine Aufnahme zur Zeit, niedrige Priorität
const {starte} = createRequire(import.meta.url)('../godot.js');
const blender = first(process.env.BLENDER, 'C:/Program Files/Blender Foundation/Blender 5.2/blender.exe') ?? 'blender';
const raw = path.join(process.env.WEBSITE_ROH ?? path.join(os.tmpdir(), 'wake-website'), process.argv.includes('--insta') ? 'insta' : '');
// SPIEL = anderer Checkout, aus dem gedreht wird (z. B. ein Worktree, der schon weiter ist)
const spiel = process.env.SPIEL ?? '.';
const probe = process.argv.includes('--probe'), insta = process.argv.includes('--insta');
// Aufnahme größer als das Video: beim Verkleinern werden die Kanten glatt
const FPS = 30, PARALLEL = 2, quer = (b, h) => insta ? `${h}x${b}` : `${b}x${h}`;
const GROSS = probe ? quer(1280, 720) : quer(2560, 1440), VIDEO = probe ? quer(1280, 720) : quer(1920, 1080);
const plan = JSON.parse(fs.readFileSync(path.join(root, 'tools/website/film.json'), 'utf8'));
const want = process.argv.slice(2).filter(a => !a.startsWith('--'));
const fest = process.argv.find(a => a.startsWith('--style='))?.slice(8);
const nurSpur = process.argv.includes('--nur-spur');
const onlyPack = process.argv.includes('--nur-packen');
const nurDlss = process.argv.includes('--nur-dlss');      // Einzelbilder vom letzten Lauf nehmen, nur filtern und packen (nach einem Abbruch von DLSS 5)
const out = probe ? path.join(raw, 'probe') : insta ? instaVideos(root) : webVideos(root, plan.park);
if (probe) fs.mkdirSync(out, {recursive: true}); else anlegen(root, out);
fs.mkdirSync(raw, {recursive: true});
const stand = spielstand(path.resolve(root, spiel));       // vor dem Drehen: dieser Stand ist im Bild

// Spielzeit (ab VON) -> Zeit im fertigen Video; Zeitlupe genau wie in packen.py
function takt(s) {
  const [von, bis, tempo] = s.zeitlupe ? [s.zeitlupe[0] - s.von, s.zeitlupe[1] - s.von, s.zeitlupe[2]] : [0, 0, 1], RAMPE = .3, bilder = s.bilder ?? FPS, orte = [];
  const weich = x => (x = Math.min(1, Math.max(0, x)), x * x * (3 - 2 * x));
  for (let t = 0; t < s.dauer + 1.5; t += (1 - (1 - tempo) * (weich((t - von) / RAMPE) - weich((t - bis + RAMPE) / RAMPE))) / bilder) orte.push(t);
  return {orte, bilder};
}
function videozeit(s) {
  if (!s.zeitlupe) return t => t;
  const {orte, bilder} = takt(s);
  return t => {
    if (t <= 0) return t;
    const i = Math.max(1, orte.findIndex(o => o >= t));
    return (i - 1 + (t - orte[i - 1]) / (orte[i] - orte[i - 1])) / bilder;
  };
}
// Kameraspur für den 3D-Hintergrund der Seite (Szenen mit "fahrt": true)
function spur(s, text, ziel = path.join(out, s.id + '.fahrt.json')) {
  const z = [...text.matchAll(/^FAHRT (\[.*\])/gm)].map(x => JSON.parse(x[1])).filter(x => x[0] > s.von - .5 && x[0] < s.von + s.dauer + .5);
  const zeit = videozeit(s);
  if (z.length) fs.writeFileSync(ziel, '[' + z.map(x => JSON.stringify([+zeit(x[0] - s.von).toFixed(3), ...x.slice(1)])).join(',\n') + ']\n');
}
// Teile hintereinander: jede Spur endet genau am Schnitt, sonst schwenkte die 3D-Szene dort von einer Stelle zur anderen
function fuege(s) {
  const alle = [];
  let ab = 0;
  s.teile.forEach((x, n) => {
    const z = JSON.parse(fs.readFileSync(path.join(raw, `${s.id}-${n + 1}.fahrt.json`), 'utf8')), lang = takt({...s, ...x}).orte.filter(t => t < x.dauer - 1e-6).length / (s.bilder ?? FPS);
    const bei = t => { const i = Math.max(1, z.findIndex(r => r[0] > t)), a = z[i - 1], b = z[i], m = (t - a[0]) / (b[0] - a[0]); return a.map((v, k) => +(v + (b[k] - v) * m).toFixed(4)); };
    for (const r of [bei(0), ...z.filter(r => r[0] > 0 && r[0] < lang - .001), bei(lang - .001)]) alle.push([+(ab + r[0]).toFixed(3), ...r.slice(1)]);
    console.log(`${s.id} Teil ${n + 1} ab ${ab.toFixed(2)} s (${lang.toFixed(2)} s)`);
    ab += lang;
  });
  fs.writeFileSync(path.join(out, s.id + '.fahrt.json'), '[' + alle.map(r => JSON.stringify(r)).join(',\n') + ']\n');
}
// Aufnahmegröße: der Movie Maker nimmt sie nur aus den Projekteinstellungen (--resolution wirkt nicht). Darum liegt für die
// Sekunden des Starts eine override.cfg im Projekt; stretch "viewport" = Bildgröße unabhängig vom Fenster (hochkant höher als der Bildschirm)
const GROESSE = path.join(path.resolve(root, spiel), 'override.cfg'), MARKE = '; Playback Editor, nur beim Start einer Aufnahme';
// klein: vom AVI zählt nur der Ton (die Bilder speichert film.gd), es soll schnell gehen und unter 4 GB bleiben
function groesse(an, klein) {
  if (!an) return fs.rmSync(GROESSE, {force: true});
  if (fs.existsSync(GROESSE) && !fs.readFileSync(GROESSE, 'utf8').startsWith(MARKE)) throw Error('Im Projekt liegt schon eine override.cfg: ' + GROESSE);
  const [b, h] = GROSS.split('x');
  fs.writeFileSync(GROESSE, `${MARKE}\n[display]\n\nwindow/size/viewport_width=${b}\nwindow/size/viewport_height=${h}\nwindow/stretch/mode="viewport"\n${klein ? '\n[editor]\n\nmovie_writer/video_quality=0.01\n' : ''}`);
}
const clipVon = s => s.clip ? JSON.parse(fs.readFileSync(path.join(root, s.clip), 'utf8')) : null;
const fpsVon = s => s.clip ? clipVon(s).fps || 240 : s.fps ?? FPS;
const run = (cmd, args) => new Promise(ok => {
  const p = spawn(cmd, args, {cwd: root});
  const m = mitschrift.beginne({programm: cmd, args, ordner: root});      // für den Leitstand
  m.laeuft(p.pid);
  let text = '';
  const aus = d => { text += d; m.schreib(d); };
  p.stdout.on('data', aus);
  p.stderr.on('data', aus);
  p.on('error', e => ok({code: 1, text: text + e.message}));
  p.on('close', code => { m.ende(code); ok({code, text}); });
});
// Die override.cfg entsteht erst, wenn die Aufnahme ihren Platz hat, und verschwindet, sobald Godot sie gelesen hat
const spielen = async (args, log, id, bis) => {
  const film = args.includes('--write-movie');
  let text = '', gemeldet = 0, liegt = false;
  const weg = () => { if (liegt) groesse(liegt = false); };
  const aus = d => {
    text += d;
    if (liegt && /recording movie in/.test(text)) weg();
    // Fortschritt für den Playback Editor aus der Kameraspur
    if (!process.env.PLAYBACK || !id) return;
    const t = +(text.slice(-400).match(/FAHRT \[([\d.]+)/g)?.at(-1).slice(7) ?? 0) / bis;
    if (t > gemeldet + .01) console.log('FORTSCHRITT', id, (gemeldet = Math.min(t, 1)).toFixed(3));
  };
  let code;
  try {
    code = await starte(args, {aus, melde: t => console.log(t.split('\n')[0]), max: 4 * 3600, vorStart: () => { if (film) { groesse(true, args.some(a => a.startsWith('--bilder='))); liegt = true; } }});
  } finally { weg(); }
  if (log) fs.writeFileSync(log, text);
  return {code, text};
};

// Musik unter dem Film: Titel für packen.py. spiel = was im Spiel gerade lief (danach kommen die anderen)
const mitMusik = s => (s.teile ?? [s]).some(t => clipVon(t)?.args?.includes('--set=music=true'));
function musik(s, imSpiel) {
  const alle = titel(root), wahl = s.musik ?? (mitMusik(s) ? imSpiel || true : false);
  if (!wahl || !alle.length) return [];
  const i = alle.findIndex(t => t === wahl || path.parse(t).name === wahl);
  if (i < 0 && s.musik) console.log(s.id, 'WARNUNG: Musiktitel gibt es nicht:', s.musik);
  const l = s.musik && i >= 0 ? [alle[i]] : [...alle.slice(Math.max(i, 0)), ...alle.slice(0, Math.max(i, 0))];
  return ['--musik=' + l.map(t => path.join(root, MUSIK, t)).join('|'), '--musik-laut=' + (s.musikLaut ?? .6)];
}
const lief = new Map();        // Film -> Titel, den das Spiel beim ersten Teil spielte
async function scene(s, teilVon = null) {
  const spurziel = teilVon ? path.join(raw, s.id + '.fahrt.json') : undefined;
  if (nurSpur) {
    if (!s.fahrt) return;
    const fps = fpsVon(s);
    const r = await spielen(['--headless', '--path', spiel, '--fixed-fps', String(fps), '--quit-after', String(Math.ceil((s.von + s.dauer + .6) * fps)), '-s', path.join(root, 'tools/website/film.gd'), '--', ...(s.clip ? [`--replay=${s.clip}`] : []), ...(s.args ?? [])]);
    console.log(s.id, r.text.match(/SCRIPT ERROR.*|.*FEHLER.*|FILM TRICK.*/g)?.join(' | ') ?? 'ok');
    return spur(s, r.text, spurziel);
  }
  // Clips brauchen genau die Bildlänge ihrer Aufnahme (am Strand 60). Lange Aufnahmen als Einzelbilder statt AVI (film.gd, --bilder)
  const fps = fpsVon(s), einzeln = s.clip && fps === 60;
  const avi = path.join(raw, probe && einzeln ? 'probe' : '', s.id + (einzeln ? '-bilder' : '.avi'));
  const tonAvi = path.join(raw, probe && einzeln ? 'probe' : '', s.id + '-ton.avi'), tonWav = avi.replace(/(-bilder|\.avi)$/, '-ton.wav'), args = [...(s.clip ? [`--replay=${s.clip}`] : []), `--set=quality=${s.grafik ?? GRAFIK}`, ...laut(clipVon(s))];
  let versatz = 0;
  if (einzeln && !onlyPack) { fs.rmSync(avi, {recursive: true, force: true}); fs.mkdirSync(avi, {recursive: true}); }
  if (!onlyPack) {
    const style = s.style === false || einzeln && typeof s.style !== 'number' ? null : fest ?? s.style ?? Math.floor(Math.random() * 1e6);
    if (style !== null) console.log(s.id, 'style', style);
    const end = s.von + s.dauer + 0.3;
    const r = await spielen(['--path', spiel, '--write-movie', einzeln ? tonAvi : avi, '--fixed-fps', String(fps),
      '--quit-after', String(Math.ceil(end * fps)), '-s', path.join(root, 'tools/website/film.gd'), '--', ...(einzeln ? ['--bg', `--bilder=${avi.replaceAll('\\', '/')},${s.von},${(s.von + s.dauer + .1).toFixed(3)}`] : []), ...HOERBAR, ...args, ...(style === null ? [] : [`--style=${style}`]), ...(s.alles === false ? [] : ['--alles']), ...(probe ? [] : ['--voll']), ...(s.args ?? [])], path.join(raw, s.id + '.log'), s.id, end);
    if (s.fahrt) spur(s, r.text, spurziel);
    const weg = r.text.match(/REPLAY ABWEICHUNG.*/);
    if (!r.text.includes(`recording movie in ${GROSS.replace('x', '×')}`)) console.log(s.id, 'WARNUNG: nicht in ' + GROSS + ' aufgenommen:', r.text.match(/recording movie in \S+/)?.[0]);
    if (weg) console.log(s.id, weg[0], '- der Clip passt nicht mehr zur Fahrphysik');
    if (!/Done recording movie/.test(r.text) || einzeln && !/FILM BILDER/.test(r.text)) {        // sonst würde das AVI vom letzten Mal gepackt
      console.log(s.id, 'FEHLER beim Aufnehmen\n' + r.text.slice(-600));
      process.exitCode = 1;
      return false;
    }
    if (/SCRIPT ERROR/.test(r.text)) console.log(s.id, r.text.match(/SCRIPT ERROR.*/)[0]);
    const g = gemeldet(r.text);
    if (g.musik && (!teilVon || s.id.endsWith('-1'))) lief.set(teilVon ?? s.id, g.musik);
    fs.rmSync(tonWav, {force: true});
    if (s.ton !== false) {
      if (einzeln) versatz = g.versatz;
      if (!wav(einzeln ? tonAvi : avi, tonWav)) {
        console.log(s.id, 'FEHLER: kein Ton in der Aufnahme');
        process.exitCode = 1;
        return false;
      }
    }
    if (einzeln) fs.rmSync(tonAvi, {force: true});
  }
  const pack = () => run(blender, ['-b', '--factory-startup', '--python', 'tools/website/packen.py', '--', avi,
    teilVon ? path.join(raw, probe ? 'probe' : '', teilVon) + '/' + s.id.slice(teilVon.length + 1) + '-' : path.join(out, s.id), String(einzeln ? 0 : Math.round(s.von * fps)), String(Math.round(s.dauer * fps)), String(fps), VIDEO, String(s.bilder ?? FPS), ...(s.zeitlupe ? [[s.zeitlupe[0] - s.von, s.zeitlupe[1] - s.von, s.zeitlupe[2]].map(v => v.toFixed(3)).join()] : []),
    ...(s.ton !== false && fs.existsSync(tonWav) ? [`--ton=${tonWav},${(s.von + versatz).toFixed(4)}`] : []), ...(teilVon ? [] : musik(s, lief.get(s.id)))]);
  if (process.env.PLAYBACK) console.log('PACKT', s.id);
  // Rohfilme sind mehrere GB groß: nach dem Packen weg
  const weg = () => { if (!process.argv.includes('--behalten')) fs.rmSync(avi, {recursive: true, force: true}); };
  if (teilVon) {
    const gut = (await pack()).code === 0;
    if (gut) weg();
    return gut;
  }
  const mp4 = path.join(out, s.id + '.mp4'), ab = Date.now();
  let r = await pack();
  // Manchmal packt Blender nur schwarze Bilder (Datei dann winzig): noch einmal
  if (!fs.existsSync(mp4) || fs.statSync(mp4).size < 1e5) r = await pack();
  fertig(s, mp4, ab, r);
  if (r.code === 0 && fs.existsSync(mp4) && fs.statSync(mp4).size > 1e5) weg();
}
// Neues Video da? Dann merken, mit welchem Stand des Spiels und welchem Schnitt es entstand (stand.json in der Ablage)
function fertig(s, mp4, ab, r, mehr = '') {
  const ok = fs.existsSync(mp4) && fs.statSync(mp4).mtimeMs >= ab - 2000;
  console.log(s.id, mehr, ok ? (fs.statSync(mp4).size / 1e6).toFixed(2) + ' MB' : 'FEHLER\n' + r.text.slice(-600));
  if (!ok) process.exitCode = 1;
  else if (!probe) merke(root, s.id, insta ? 'insta' : 'web', {...(onlyPack ? {} : stand), schnitt: schnitte.get(s.id), zeit: new Date().toISOString()});
}

// DLSS 5 über die Einzelbilder des Schnitts: gefilterte Bilder unter gleichem Namen in einen zweiten Ordner, der Ton daneben. Einer nach dem
// anderen, zwei Filter zugleich passen nicht in den Grafikspeicher
let filter = Promise.resolve();
function dlss5(s, ordner) {
  const ziel = ordner + '-dlss5';
  return filter = filter.catch(() => {}).then(async () => {
    if (!nurDlss) fs.rmSync(ziel, {recursive: true, force: true});
    let war = '';
    const r = await filtere(ordner, ziel, {melde: (a, phase) => {
      const z = `DLSS5 ${s.id} ${a.toFixed(3)} ${phase}`;
      if (process.env.PLAYBACK && z !== war) console.log(war = z);
    }});
    for (const f of fs.readdirSync(ordner)) if (f.endsWith('ton.wav')) fs.copyFileSync(path.join(ordner, f), path.join(ziel, f));
    console.log(s.id, `DLSS 5: ${r.bilder} Bilder in ${Math.round(r.sekunden)} s`);
    return ziel;
  });
}
async function mehrteilig(s) {
  const ordner = path.join(raw, probe ? 'probe' : '', s.id), nur = want.filter(w => w.startsWith(s.id + ':')).map(w => +w.split(':')[1]);
  fs.mkdirSync(ordner, {recursive: true});
  const da = nurDlss ? [] : await Promise.all(s.teile.map((x, n) => (!nur.length || nur.includes(n + 1)) && platz(() => scene({...s, ...x, id: `${s.id}-${n + 1}`}, s.id))));
  if (da.includes(false)) return console.log(s.id, 'FEHLER: ein Teil fehlt, das Video bleibt, wie es ist');
  if (s.fahrt) fuege(s);
  if (nurSpur) return;
  let quelle = ordner;
  if (s.dlss5) try { quelle = await dlss5(s, ordner); } catch (e) {
    console.log(s.id, 'FEHLER: das Video bleibt, wie es ist.', e.message);
    return void (process.exitCode = 1);
  }
  const ab = Date.now();
  if (s.dlss5 && process.env.PLAYBACK) console.log('PACKT', s.id);
  const r = await run(blender, ['-b', '--factory-startup', '--python', 'tools/website/packen.py', '--', quelle, path.join(out, s.id), '0', '0', String(s.bilder ?? FPS), VIDEO, String(s.bilder ?? FPS), ...(s.dlss5 ? ['--fein=1'] : []), ...musik(s, lief.get(s.id))]);
  const mp4 = path.join(out, s.id + '.mp4');
  fertig(s, mp4, ab, r, r.text.match(/^BILDER .*/m)?.[0]);
  if (r.text.includes('Traceback')) process.exitCode = 1, console.log(r.text.match(/Traceback[^]{0,600}/)[0]);
}
// höchstens PARALLEL Aufnahmen gleichzeitig
let frei = PARALLEL;
const warten = [];
async function platz(f) {
  if (frei > 0) frei--; else await new Promise(ok => warten.push(ok));
  try { return await f(); } finally { if (warten.length) warten.shift()(); else frei++; }
}

const alle = [...plan.szenen, ...(want.length || process.argv.includes('--neu') ? plan.drehplan ?? [] : [])];
const todo = alle.filter(s => want.length ? want.some(w => w.split(':')[0] === s.id) : (s.ziel ?? ['web']).includes(insta ? 'insta' : 'web')).map(s => insta ? {...s, fahrt: false} : s);
const schnitte = new Map(alle.map(s => [s.id, schnitt(root, s)]));
// DLSS 5 braucht die Einzelbilder des Schnitts: ein einzelner Ausschnitt läuft dafür als Film aus einem Teil
const alsTeil = s => {
  if (!s.dlss5 || s.teile || nurSpur) return s;
  const {clip, von, dauer, zeitlupe, ...rest} = s;
  return {...rest, teile: [JSON.parse(JSON.stringify({clip, von, dauer, zeitlupe}))]};
};
// Clips liegen für alle Branches an einem Ort (clips.mjs); ein anderes Spiel (SPIEL) nimmt seine eigenen
abgleich(root);
await Promise.all(todo.map(s => spiel === '.' ? mitOrt(root, s) : s).map(alsTeil).map(s => s.teile ? mehrteilig(s) : platz(() => scene(s))));
