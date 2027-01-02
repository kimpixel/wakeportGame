// Playback Editor im Browser: node tools/playback/server.mjs [--auf]   ->  http://localhost:8792
// Clips aufnehmen, ansehen, umbenennen, löschen; daraus Filme schneiden und für Webseite oder Instagram erzeugen (video/README.md).
//   --auf   Browser öffnen; läuft der Editor für diesen Checkout schon, nur dorthin. Beendet sich, wenn 10 min keine Seite offen ist.
// Quellen: video/clips/*.json (Aufnahmen), tools/website/film.json (Filme). Erzeugt: video/vorschau/ (nur lokal), Videos in die gemeinsame Ablage aller Worktrees (ablage.mjs). Nur dieser Rechner.
import {execFile, spawn} from 'node:child_process';
import mitschrift from '../mitschrift.js';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {ablage, anlegen, instaVideos, webVideos} from './ablage.mjs';
import * as liste from './filmliste.mjs';
import * as stand from './stand.mjs';
import * as ton from '../website/ton.mjs';
import * as dlss5 from '../website/dlss5/dlss5.mjs';
import * as ablageClips from './clips.mjs';

const HIER = path.dirname(fileURLToPath(import.meta.url)), ROOT = path.resolve(HIER, '../..');
const CLIPS = ablageClips.ort(ROOT), VOR = ablageClips.vorschauen(ROOT), AUF = process.argv.includes('--auf');
const EXE = v => [process.env.GODOT, path.join(ROOT, v), path.resolve(ROOT, '../../..', v)].find(f => f && fs.existsSync(f));
const {beginne} = mitschrift;
const GODOT = EXE('Godot_v4.8-stable_win64_console.exe'), GODOT_FENSTER = EXE('Godot_v4.8-stable_win64.exe') ?? GODOT;
const FPS = 240, VIDEO = {web: webVideos(ROOT, JSON.parse(liste.lies(ROOT)).park), insta: instaVideos(ROOT)};
anlegen(ROOT, VIDEO.web, VIDEO.insta);
// Mehr als 60 Bilder in der Sekunde schafft das Spielfenster nicht: je schneller gefahren wird, desto weniger Bilder je Spielsekunde.
// Viertel Tempo = 240 (weiche Zeitlupe im Video), echtes Tempo und Strand = 60
const fpsFuer = tempo => tempo >= 1 ? 60 : tempo >= .5 ? 120 : FPS;
const EINSTIEG = ['dock', 'start', 'start-in', 'mitte', 'mitte-in', 'ende-in'];
ablageClips.anlegen(ROOT);

// ---------- Daten ----------
const json = f => { try { return JSON.parse(fs.readFileSync(f, 'utf8')); } catch { return null; } };
const zeit = f => fs.statSync(f, {throwIfNoEntry: false})?.mtimeMs ?? 0;
const sauber = s => String(s ?? '').trim().replace(/\.json$/i, '').replace(/ä/g, 'ae').replace(/ö/g, 'oe').replace(/ü/g, 'ue').replace(/ß/g, 'ss')
  .replace(/[^A-Za-z0-9_-]+/g, '-').replace(/^[-_]+|-+$/g, '').slice(0, 60);
const frei = (name, da) => { let n = 2, x = name; while (da(x)) x = `${name}-${n++}`; return x; };
const clipDatei = n => path.join(CLIPS, n + '.json');
const vor = (key, e) => path.join(VOR, key + e);
const merk = new Map();         // Clip-Dateien nur neu lesen, wenn sie sich geändert haben
function clipInfo(name) {
  const f = clipDatei(name), z = zeit(f);
  if (merk.get(name)?.zeit !== z) {
    const c = json(f);
    if (!c) return null;
    const arg = a => c.args?.find(x => x.startsWith(a + '='))?.slice(a.length + 1) ?? '';
    merk.set(name, {name, zeit: z, dauer: c.ticks / c.tick_rate, fps: c.fps || FPS, strand: !!c.walk?.length, challenge: arg('--mode'), musik: !!c.args?.includes('--set=music=true'), wetter: [...new Set((c.events ?? []).filter(e => e[1].startsWith('scenario:')).map(e => e[1].slice(9)))], f4: [...new Map((c.events ?? []).filter(e => e[1] === 'f4').map(e => [e[3], e[4]]))], summe: stand.dateisumme(f), args: c.args ?? [], terminal: arg('--terminal'), setup: arg('--setup'),
      scenario: arg('--scenario'), entry: arg('--entry'), stance: c.settings?.goofy ? 'Goofy' : 'Regular'});
  }
  return merk.get(name);
}
let spiel = null, spielZeit = 0;
const seitMerk = new Map();
function jetzt() {
  if (!spiel || Date.now() - spielZeit > 3000) {
    const n = stand.spielstand(ROOT);
    if (JSON.stringify(n) !== JSON.stringify(spiel)) seitMerk.clear();
    spiel = n;
    spielZeit = Date.now();
  }
  return spiel;
}
// Schlüssel der Liste in daten().aenderungen (viele Clips haben denselben Stand); null = Commit gibt es hier nicht
function seit(alt) {
  const k = alt.commit.slice(0, 10) + alt.offen, j = jetzt();
  if (!seitMerk.has(k)) seitMerk.set(k, stand.seit(ROOT, alt, j));
  return seitMerk.get(k) && k;
}
function vorschau(key, summe) {
  const m = json(vor(key, '.json'));
  if (!m || !fs.existsSync(vor(key, '.bin'))) return null;
  const {index, ...rest} = m;
  return {...rest, neu: m.summe !== summe, seit: seit(m.spiel)};      // neu: Quelle hat sich seitdem geändert
}
const quelle = s => stand.dateisumme(path.join(ROOT, 'tools/website/film.gd')) + JSON.stringify([s.args ?? [], s.fps ?? 30]);   // Skript-Szene: was die Vorschau bestimmt
function namen(datei, von) {
  try {
    const t = fs.readFileSync(path.join(ROOT, datei), 'utf8'), ab = Math.max(0, t.indexOf(von));
    return [...t.slice(ab, t.indexOf('\n]', ab)).matchAll(/\{\s*"id": "([\w-]+)",\s*"name": "([^"]+)"/g)].map(m => [m[1], m[2]]);
  } catch { return []; }
}
// Musik für Filme; claim: laut QUELLEN.md bei Content ID angemeldet, Instagram oder YouTube können das Video melden
function musikListe() {
  let q = '';
  try { q = fs.readFileSync(path.join(ROOT, ton.MUSIK, 'QUELLEN.md'), 'utf8'); } catch { /* ohne Hinweis */ }
  return ton.titel(ROOT).map(f => ({datei: f, claim: q.split('\n').some(z => z.startsWith(`| ${f} `) && z.includes('¹'))}));
}
// Community Challenges aus scripts/training.gd: [{id, name, aufgaben: [Name, …]}]
function challenges() {
  try {
    const t = fs.readFileSync(path.join(ROOT, 'scripts/training.gd'), 'utf8'), ab = t.indexOf('const MODES'), out = [];
    for (const m of t.slice(ab, t.indexOf('\n]', ab)).matchAll(/\{"id": "([\w-]+)", "name": "([^"]+)", "(text|title)": /g)) if (m[3] === 'text') out.push({id: m[1], name: m[2], aufgaben: []}); else out.at(-1).aufgaben.push(m[2]);
    return out;
  } catch { return []; }
}
function daten() {
  const text = liste.lies(ROOT), alle = liste.szenen(text), st = stand.lies(ROOT);
  const filme = alle.map(({szene, liste: l}) => {
    const staende = {};
    for (const z of ['web', 'insta']) {
      const f = path.join(VIDEO[z], szene.id + '.mp4'), da = zeit(f), e = st[szene.id]?.[z];
      const aend = da && e?.commit ? seit(e) : null;
      staende[z] = {da, bekannt: !!e?.commit && aend !== null, schnittNeu: !!e && e.schnitt !== stand.schnitt(ROOT, szene), seit: aend ?? ''};
    }
    const skript = liste.teile(szene).some(t => !t.clip);
    return {szene, liste: l, stand: staende, skript, vorschau: skript ? vorschau('szene-' + szene.id, quelle(szene)) : null};
  });
  ablageClips.abgleich(ROOT);
  const clips = fs.readdirSync(CLIPS).filter(f => f.endsWith('.json') && !f.startsWith('_')).map(f => clipInfo(f.slice(0, -5))).filter(Boolean)
    .map(c => ({...c, vorschau: vorschau('clip-' + c.name, c.summe), filme: filme.filter(f => liste.clipsVon(f.szene).includes(c.name)).map(f => f.szene.id)}))
    .sort((a, b) => b.zeit - a.zeit);
  return {ordner: path.basename(ROOT), zweig: zweig(), clips, filme, auftraege: auftraege.map(kurz), aufnahme: aufnahme && {name: aufnahme.name},
    setups: namen('setups/index.json', '"setups"'), szenarien: namen('scripts/weather.gd', 'const SCENARIOS'), challenges: challenges(), musik: musikListe(), dlss5: dlss5.vorhanden(), plaetze: namen('scripts/beach_walk.gd', 'const PLACES'),
    aenderungen: Object.fromEntries([...seitMerk].filter(x => x[1]))};
}
function zweig() {
  try {
    const g = path.join(ROOT, '.git'), d = fs.statSync(g).isDirectory() ? g : path.resolve(ROOT, fs.readFileSync(g, 'utf8').slice(8).trim());
    return fs.readFileSync(path.join(d, 'HEAD'), 'utf8').trim().replace('ref: refs/heads/', '');
  } catch { return ''; }
}

// ---------- Live ----------
const offen = new Set();
const sende = (art, d) => { for (const r of offen) r.write(`event: ${art}\ndata: ${JSON.stringify(d)}\n\n`); };
let warte;
const geaendert = () => { clearTimeout(warte); warte = setTimeout(() => sende('daten', 0), 250); };
for (const d of [CLIPS, VOR, ablage(ROOT), VIDEO.web, VIDEO.insta, path.join(ROOT, 'tools/website')]) fs.watch(d, (_, f) => { if (!/\.(tmp|teil)$/.test(f ?? '')) geaendert(); });
let still = Date.now();
if (AUF) setInterval(() => {
  if (offen.size || laeuft || aufnahme || auftraege.some(a => a.status === 'wartet')) still = Date.now();
  if (Date.now() - still > 600000) process.exit();
}, 20000);

// ---------- Aufträge: einer nach dem anderen (film.mjs öffnet selbst zwei Fenster, mehr verträgt der Rechner nicht) ----------
const auftraege = [];
let laeuft = null, aufnahme = null, nummer = 0;
const kurz = ({id, art, key, ziel, probe, titel, status, fortschritt, phase, start, ende, meldung}) => ({id, art, key, ziel, probe, titel, status, fortschritt, phase, start, ende, meldung});
const melde = () => sende('auftraege', auftraege.map(kurz));
function auftrag(a) {
  const da = auftraege.find(x => x.status === 'wartet' && x.art === a.art && x.key === a.key && x.ziel === a.ziel && x.probe === a.probe);
  if (da) return da;
  a = {...a, id: ++nummer, status: 'wartet', fortschritt: 0};
  auftraege.push(a);
  while (auftraege.length > 60 && auftraege[0].status !== 'wartet' && auftraege[0].status !== 'läuft') auftraege.shift();
  weiter();
  return a;
}
async function weiter() {
  melde();
  if (laeuft || aufnahme) return;                 // solange jemand fährt, keine neuen Fenster
  const a = laeuft = auftraege.find(x => x.status === 'wartet');
  if (!a) return;
  a.status = 'läuft';
  a.start = Date.now();
  melde();
  try { await (a.art === 'vorschau' ? dreheVorschau(a) : dreheFilm(a)); a.status = 'fertig'; a.fortschritt = 1; }
  catch (e) { a.status = a.ab ? 'abgebrochen' : 'fehler'; a.meldung = a.ab ? '' : e.message; }
  a.ende = Date.now();
  a.proc = laeuft = null;
  geaendert();
  weiter();
}
function lauf(a, cmd, args, env, zeile) {
  return new Promise((ok, nein) => {
    const p = a.proc = spawn(cmd, args, {cwd: ROOT, env: {...process.env, ...env}});
    let text = '', rest = '', zuletzt = 0;
    const m = cmd === GODOT ? beginne({programm: cmd, args, ordner: ROOT}) : null;      // film.mjs schreibt selbst mit
    m?.laeuft(p.pid);
    p.stdout.on('data', d => {
      text += d;
      m?.schreib(d);
      const z = (rest + d).split(/\r?\n/);
      rest = z.pop();
      z.forEach(zeile);
      if (Date.now() - zuletzt > 400) { zuletzt = Date.now(); melde(); }
    });
    p.stderr.on('data', d => { text += d; m?.schreib(d); });
    p.on('error', nein);
    p.on('close', code => { m?.ende(code); a.ab ? nein(Error('abgebrochen')) : ok({code, text}); });
  });
}
async function importiert(a) {
  if (fs.existsSync(path.join(ROOT, '.godot/imported'))) return;
  a.phase = 'Spiel wird vorbereitet (einmalig)';
  await lauf(a, GODOT, ['--headless', '--path', ROOT, '--import'], {}, () => {});
}
async function dreheVorschau(a) {
  await importiert(a);
  const name = a.key.replace(/^(clip|szene)-/, ''), clip = a.key.startsWith('clip-') ? clipInfo(name) : null;
  const s = clip ? null : liste.szenen(liste.lies(ROOT)).find(x => x.szene.id === name)?.szene;
  if (!clip && !s) throw Error('gibt es nicht mehr');
  // lange Clips mit weniger Bildern je Sekunde, sonst wird die Vorschau für den Browser zu groß
  const fps = clip?.fps ?? s.fps ?? 30, jedes = clip ? fps / (clip.dauer > 90 ? 15 : clip.dauer > 40 ? 30 : 60) : 1, lang = clip ? clip.dauer : s.von + s.dauer + 3, spielJetzt = stand.spielstand(ROOT);
  const roh = vor(a.key, '.teil'), avi = vor(a.key, '-ton.avi'), summe = clip ? clip.summe : quelle(s);
  a.phase = 'Vorschau';
  const r = await lauf(a, GODOT, ['--path', ROOT, '--write-movie', avi, '--fixed-fps', String(fps), // vom AVI zählt nur der Ton (ton.mjs)
    '--quit-after', String(Math.ceil((clip ? lang * 2 + 120 : lang) * fps)),
    '-s', 'tools/website/film.gd', '--', '--bg', `--vorschau=${roh.replaceAll('\\', '/')},${jedes}`, ...(clip ? [`--replay=${clipDatei(name)}`] : []), ...ton.HOERBAR, '--set=quality=2', ...ton.laut(clip),
    ...(typeof s?.style === 'number' ? [`--style=${s.style}`] : []), ...(s?.args ?? [])], {}, z => {
    const m = /^FAHRT \[([\d.]+)/.exec(z);
    if (m) a.fortschritt = Math.min(+m[1] / lang, 1);
  });
  let sekunden = 0;
  try { sekunden = ton.wav(avi, vor(a.key, '.wav')); } catch { /* Vorschau ohne Ton */ }
  if (!sekunden) fs.rmSync(vor(a.key, '.wav'), {force: true});
  fs.rmSync(avi, {force: true});
  const index = [];
  if (fs.existsSync(roh)) {
    const f = fs.openSync(roh), g = fs.fstatSync(f).size, b = Buffer.alloc(4);
    for (let o = 0; o + 4 < g;) {
      fs.readSync(f, b, 0, 4, o);
      const n = b.readUInt32LE();
      if (!n || o + 4 + n > g) break;
      index.push([o + 4, n]);
      o += 4 + n;
    }
    fs.closeSync(f);
  }
  fs.writeFileSync(vor(a.key, '.log'), r.text);
  if (index.length < 10) throw Error('Keine Bilder. ' + (r.text.match(/(SCRIPT ERROR|ERROR: (?!Parameter "material")).*/)?.[0] ?? r.text.slice(-300)));
  const zahl = (re, n = 1) => { const m = re.exec(r.text); return m ? +m[n] : null; };
  fs.renameSync(roh, vor(a.key, '.bin'));
  fs.writeFileSync(vor(a.key, '.json'), JSON.stringify({rate: fps / jedes, dauer: index.length * jedes / fps, zeit: Date.now(), summe, spiel: spielJetzt, ton: sekunden > 0, musik: ton.gemeldet(r.text).musik,
    modi: [...r.text.matchAll(/^FILM MODUS ([\d.]+) ([\d.]+) (\w+)/gm)].map(m => [+m[1], +m[2], m[3]]),
    versatz: [...r.text.matchAll(/^FILM VERSATZ ([\d.]+) (-?[\d.]+)/gm)].map(m => [+m[1], +m[2]]),
    tricks: [...r.text.matchAll(/^FILM TRICK ([\d.]+) s: (.*) \+(-?\d+)/gm)].map(m => [+m[1], m[2], +m[3]]),
    abweichung: zahl(/max\. Abweichung ([\d.]+)/), abAb: zahl(/REPLAY ABWEICHUNG ab t=([\d.]+)/), index}));
}
async function dreheFilm(a) {
  await importiert(a);
  const s = liste.szenen(liste.lies(ROOT)).find(x => x.szene.id === a.key)?.szene;
  if (!s) throw Error('Film gibt es nicht mehr');
  const fehlt = liste.clipsVon(s).filter(c => !fs.existsSync(clipDatei(c)));
  if (fehlt.length) throw Error('Clip fehlt: ' + fehlt.join(', '));
  const anteil = {}, n = s.teile?.length ?? 1;
  a.phase = 'dreht';
  const r = await lauf(a, process.execPath, ['tools/website/film.mjs', a.key, ...(a.ziel === 'insta' ? ['--insta'] : []), ...(a.probe ? ['--probe'] : [])],
    {PLAYBACK: '1', WEBSITE_ROH: path.join(VOR, 'roh')}, z => {
      const f = /^DLSS5 \S+ ([\d.]+) (.+)/.exec(z);          // der Filter braucht viel länger als das Drehen
      if (f) { a.phase = f[2]; a.fortschritt = .3 + .65 * f[1]; return; }
      const m = /^(FORTSCHRITT|PACKT) (\S+) ?([\d.]*)/.exec(z);
      if (!m) return;
      if (m[1] === 'PACKT') { a.phase = 'packt das Video'; if (a.fortschritt > .9) return; } else { anteil[m[2]] = +m[3]; a.phase = 'dreht'; }
      a.fortschritt = Object.values(anteil).reduce((x, y) => x + y, 0) / n * (s.dlss5 ? .3 : .8);
    });
  aufraeumen();
  if (r.code) throw Error(r.text.split('\n').filter(z => !/^(FORTSCHRITT|PACKT|DLSS5)/.test(z)).join('\n').slice(-500));
  a.meldung = r.text.match(/.*REPLAY ABWEICHUNG.*/)?.[0] ?? '';
}
const beende = p => new Promise(ok => execFile('taskkill', ['/PID', String(p.pid), '/T', '/F'], () => { aufraeumen(); ok(); }));
// Bricht ein Dreh mitten im Start ab, bliebe sonst die Bildgröße der Aufnahme im Projekt liegen (film.mjs, groesse())
function aufraeumen() {
  const f = path.join(ROOT, 'override.cfg');
  if (fs.existsSync(f) && fs.readFileSync(f, 'utf8').startsWith('; Playback Editor')) fs.rmSync(f, {force: true});
  // Rohaufnahmen (AVI, Einzelbilder der Teile) sind groß und werden nach dem Packen nicht mehr gebraucht; Proben bleiben
  // abgebrochene Vorschauen
  for (const e of fs.readdirSync(VOR)) if (/-ton\.avi$|\.teil$/.test(e)) try { fs.rmSync(path.join(VOR, e), {force: true}); } catch { /* wird gerade geschrieben */ }
  const roh = path.join(VOR, 'roh');
  for (const d of [roh, path.join(roh, 'insta'), path.join(roh, 'probe'), path.join(roh, 'insta/probe')])
    for (const e of fs.existsSync(d) ? fs.readdirSync(d, {withFileTypes: true}) : [])
      if (e.isDirectory() ? !['insta', 'probe'].includes(e.name) : /\.avi$|-ton\.wav$/.test(e.name)) try { fs.rmSync(path.join(d, e.name), {recursive: true, force: true}); } catch { /* noch offen, beim nächsten Mal */ }
}
aufraeumen();

// ---------- Spiel mit Fenster: jemand fährt oder sieht zu ----------
async function starte(args, name, fps = FPS) {
  if (aufnahme) throw Error('Es läuft schon eine Aufnahme (Fenster schließen speichert).');
  if (!fs.existsSync(path.join(ROOT, '.godot/imported'))) await importiert({});
  const log = path.join(VOR, 'aufnahme.log'), f = fs.openSync(log, 'w');
  const p = spawn(GODOT_FENSTER, ['--path', ROOT, '--fixed-fps', String(fps), '--', ...args], {cwd: ROOT, stdio: ['ignore', f, f]});
  const m = beginne({programm: GODOT_FENSTER, args: ['--path', ROOT, ...args], ordner: ROOT, datei: log});
  m.laeuft(p.pid);
  p.on('close', code => m.ende(code));
  if (!name) { fs.closeSync(f); return p.on('error', () => {}); }
  aufnahme = {name};
  geaendert();
  const zu = fehler => {
    if (!aufnahme) return;
    aufnahme = null;
    fs.closeSync(f);
    const da = fs.existsSync(clipDatei(name));
    if (da) ablageClips.insGit(ROOT, name);
    sende('aufnahme', {name, da, meldung: da ? '' : fehler || fs.readFileSync(log, 'utf8').match(/(SCRIPT )?ERROR: (?!Parameter "material").*/)?.[0] || 'Nichts gespeichert.'});
    geaendert();
    if (da) auftrag({art: 'vorschau', key: 'clip-' + name, titel: name}); else weiter();
  };
  p.on('close', () => zu()).on('error', e => zu(e.message));
}

// ---------- Befehle der Seite ----------
const clipOk = n => { if (!/^[\w-]+$/.test(n ?? '') || !fs.existsSync(clipDatei(n))) throw Error('Clip gibt es nicht: ' + n); return n; };
const besetzt = key => { if (auftraege.some(a => (a.status === 'läuft') && (a.key === key || a.art === 'film'))) throw Error('Gerade wird etwas erzeugt, das kurz abwarten oder abbrechen.'); };
const papierkorb = f => new Promise((ok, nein) => execFile('powershell', ['-NoProfile', '-NonInteractive', '-Command',
  "Add-Type -AssemblyName Microsoft.VisualBasic; [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($env:WEG, 'OnlyErrorDialogs', 'SendToRecycleBin')"],
  {env: {...process.env, WEG: f}}, e => e ? nein(Error('Löschen fehlgeschlagen')) : ok()));
const zahl = (x, was) => { if (!Number.isFinite(x) || x < 0) throw Error(was + ' ist keine Zahl'); return +x.toFixed(3); };
function filmOk(s) {
  if (!/^[\w-]+$/.test(s?.id ?? '')) throw Error('id fehlt');
  const teil = t => {
    t.von = zahl(t.von, 'Anfang');
    t.dauer = zahl(t.dauer, 'Dauer');
    if (t.clip !== undefined && !/^video\/clips\/[\w-]+\.json$/.test(t.clip)) throw Error('Clip-Pfad ungültig');
    if (t.zeitlupe) t.zeitlupe = t.zeitlupe.map(x => zahl(x, 'Zeitlupe')); else delete t.zeitlupe;
  };
  if (s.teile) { if (!s.teile.length) throw Error('Ein Film braucht mindestens einen Teil'); s.teile.forEach(teil); } else teil(s);
  if (s.musik && !ton.titel(ROOT).includes(s.musik)) throw Error('Musiktitel gibt es nicht: ' + s.musik);
  if (s.musikLaut !== undefined) s.musikLaut = Math.min(1, zahl(s.musikLaut, 'Lautstärke'));
  if (s.grafik !== undefined && ![2, 3, 4].includes(s.grafik)) throw Error('Grafikstufe gibt es nicht: ' + s.grafik);
  if (s.args && !s.args.every(a => typeof a === 'string' && a.startsWith('--'))) throw Error('Jedes Spiel-Argument beginnt mit --');
  return s;
}
const befehle = {
  async aufnehmen(b) {
    const strand = b.basis ? clipInfo(clipOk(b.basis))?.strand : b.art === 'strand', tempo = strand ? 1 : Math.min(1, Math.max(.05, +b.zeitlupe || .25));
    const fps = b.basis ? clipInfo(b.basis).fps : fpsFuer(tempo), lupe = `--slowmo=${b.basis ? Math.min(tempo, 60 / fps) : tempo}`;
    const basis = b.basis ? clipOk(b.basis) : '';
    const name = frei(sauber(b.name) || basis || 'clip', x => fs.existsSync(clipDatei(x)));
    if (basis) await starte([`--replay=${clipDatei(basis)}`, `--record=${clipDatei(name)}`, lupe, ...(b.ab > 0 ? [`--takeover=${(+b.ab).toFixed(2)}`] : [])], name, fps);
    else {
      const wahl = (a, x) => x ? [`--${a}=${sauber(x)}`] : [], [modus, nr] = String(b.challenge ?? '').split(':');
      // Schalter der Leiste. Was der Nutzer dort sieht, gilt; nur „wie im Spiel“ lässt seine Einstellung stehen
      const an = x => x === true || x === 'on', stufe = (k, x, bis) => /^\d$/.test(x ?? '') && +x <= bis ? [`--set=${k}=${x}`] : [];
      const args = [`--set=music=${an(b.musik)}`, '--set=music_src=0', ...(an(b.ton) ? [] : ['--set=vol_fx=0', '--set=vol_cheer=0', '--set=vol_planes=0']), ...(an(b.hud) ? [] : ['--hud=off']),
        ...(an(b.autopilot) && !strand ? ['--autopilot'] : []), `--set=npc=${an(b.npc)}`, `--set=grip=${an(b.seil) ? 1 : 3}`, `--set=assist_lock=${an(b.hilfen)}`, `--set=assist_flip=${an(b.hilfen)}`,
        ...(b.stance === 'regular' || b.stance === 'goofy' ? [`--set=goofy=${b.stance === 'goofy'}`] : []), ...stufe('quality', b.grafik, 2), ...stufe('planes', b.flugzeuge, 2)];
      if (strand) args.push(`--strand=${namen('scripts/beach_walk.gd', 'const PLACES').some(p => p[0] === b.platz) ? b.platz : 'shop'}`);
      else if (b.art === 'challenge') {
        if (!(+nr >= 1 && +nr <= challenges().find(c => c.id === modus)?.aufgaben.length)) throw Error('Challenge fehlt');
        args.push(`--mode=${modus}:${+nr}`, ...stufe('film', b.film, 3));
      } else {
        if (!/^T[12]$/.test(b.terminal) || !EINSTIEG.includes(b.einstieg)) throw Error('Terminal oder Einstieg fehlt');
        args.push(`--terminal=${b.terminal}`, `--entry=${b.einstieg}`, ...wahl('setup', b.setup), ...(b.uhr === 'frei' ? ['--set=mode=0'] : []));
      }
      await starte(['--no-screen', `--record=${clipDatei(name)}`, lupe, ...wahl('scenario', b.szenario), ...args], name, fps);
    }
    return {name};
  },
  async abspielen(b) { await starte([`--replay=${clipDatei(clipOk(b.clip))}`], '', clipInfo(b.clip).fps); },
  umbenennen(b) {
    const alt = clipOk(b.clip), neu = sauber(b.neu);
    if (!neu) throw Error('Name fehlt');
    if (neu === alt) return {name: alt};
    if (fs.existsSync(clipDatei(neu)) && neu.toLowerCase() !== alt.toLowerCase()) throw Error(`„${neu}“ gibt es schon`);
    besetzt('clip-' + alt);
    // Filme zeigen auf den Dateinamen: zusammen ändern. Ihr Video bleibt aktuell, am Bild ändert sich nichts
    const text = liste.lies(ROOT), st = stand.lies(ROOT), betroffen = liste.szenen(text).map(x => x.szene).filter(s => liste.clipsVon(s).includes(alt));
    const passt = betroffen.flatMap(s => ['web', 'insta'].filter(z => st[s.id]?.[z]?.schnitt === stand.schnitt(ROOT, s)).map(z => [s.id, z]));
    ablageClips.vergiss(ROOT, alt);
    fs.renameSync(clipDatei(alt), clipDatei(neu));
    fs.rmSync(ablageClips.eigene(ROOT, alt), {force: true});
    ablageClips.insGit(ROOT, neu);
    liste.speicher(ROOT, text.replaceAll(`"video/clips/${alt}.json"`, `"video/clips/${neu}.json"`));
    for (const e of ['.bin', '.json', '.log', '.wav']) if (fs.existsSync(vor('clip-' + alt, e))) fs.renameSync(vor('clip-' + alt, e), vor('clip-' + neu, e));
    const nachher = liste.szenen(liste.lies(ROOT)).map(x => x.szene);
    for (const [id, z] of passt) stand.merke(ROOT, id, z, {schnitt: stand.schnitt(ROOT, nachher.find(s => s.id === id))});
    return {name: neu};
  },
  async loeschen(b) {
    const n = clipOk(b.clip), filme = liste.szenen(liste.lies(ROOT)).map(x => x.szene).filter(s => liste.clipsVon(s).includes(n)).map(s => s.titel ?? s.id);
    if (filme.length && !b.trotzdem) return {filme};
    besetzt('clip-' + n);
    ablageClips.vergiss(ROOT, n);
    await papierkorb(clipDatei(n));
    if (fs.existsSync(ablageClips.eigene(ROOT, n))) await papierkorb(ablageClips.eigene(ROOT, n));
    for (const e of ['.bin', '.json', '.log', '.wav']) fs.rmSync(vor('clip-' + n, e), {force: true});
    return {};
  },
  vorschau(b) {
    for (const key of b.keys) {
      if (!/^(clip|szene)-[\w-]+$/.test(key)) throw Error('Unbekannt: ' + key);
      auftrag({art: 'vorschau', key, titel: key.replace(/^\w+-/, '')});
    }
  },
  // Film speichern (neu: id aus dem Titel) oder löschen (szene: null)
  film(b) {
    const text = liste.lies(ROOT), da = liste.szenen(text).map(x => x.szene.id);
    if (!b.szene) {
      if (!da.includes(b.id)) throw Error('Film gibt es nicht');
      besetzt(b.id);
      liste.speicher(ROOT, liste.setze(text, b.id, null));
      stand.merke(ROOT, b.id);
      return {};
    }
    const s = b.szene;
    if (b.neu) s.id = frei(sauber(s.titel).toLowerCase() || 'film', x => da.includes(x));
    else if (!da.includes(s.id)) throw Error('Film gibt es nicht mehr');
    liste.speicher(ROOT, liste.setze(text, s.id, filmOk(s)));
    for (const c of liste.clipsVon(s)) ablageClips.insGit(ROOT, c);
    return {id: s.id};
  },
  rendern(b) {
    const alle = liste.szenen(liste.lies(ROOT)).map(x => x.szene);
    for (const [id, ziel] of b.liste) {
      const s = alle.find(x => x.id === id);
      if (!s || !['web', 'insta'].includes(ziel)) throw Error('Unbekannt: ' + id);
      auftrag({art: 'film', key: id, ziel, probe: !!b.probe, titel: s.titel ?? id});
    }
  },
  async abbrechen(b) {
    for (const a of auftraege.filter(x => b.alle ? ['wartet', 'läuft'].includes(x.status) : x.id === b.id)) {
      if (a.status === 'wartet') a.status = 'abgebrochen';
      else if (a.status === 'läuft') { a.ab = true; if (a.proc) await beende(a.proc); }
    }
    melde();
  },
  zeigen(b) {
    const f = path.join(VIDEO[b.ziel === 'insta' ? 'insta' : 'web'], sauber(b.id) + '.mp4');
    if (!fs.existsSync(f)) throw Error('Video gibt es noch nicht');
    spawn('explorer.exe', ['/select,', f], {detached: true, stdio: 'ignore'}).unref();
  },
};

// ---------- Netz ----------
function datei(q, r, f, typ) {
  const g = fs.statSync(f, {throwIfNoEntry: false})?.size;
  if (g === undefined) { r.writeHead(404); return r.end(); }
  const m = /^bytes=(\d+)-(\d*)$/.exec(q.headers.range ?? '');
  const von = m ? +m[1] : 0, bis = m?.[2] ? Math.min(+m[2], g - 1) : g - 1;
  if (von > bis && g) { r.writeHead(416); return r.end(); }
  r.writeHead(m ? 206 : 200, {'content-type': typ, 'content-length': bis - von + 1, 'accept-ranges': 'bytes', ...(m ? {'content-range': `bytes ${von}-${bis}/${g}`} : {})});
  fs.createReadStream(f, {start: von, end: Math.max(bis, 0)}).on('error', () => r.destroy()).pipe(r);
}
function anfrage(q, r) {
  const url = new URL(q.url, 'http://localhost'), antwort = (o, c = 200) => { r.writeHead(c, {'content-type': 'application/json'}); r.end(JSON.stringify(o ?? {})); };
  if (!/^(localhost|127\.0\.0\.1)(:|$)/.test(q.headers.host ?? '')) return antwort({fehler: 'nur lokal'}, 403);
  r.setHeader('cache-control', 'no-store');
  const p = decodeURIComponent(url.pathname);
  if (q.method === 'POST') {
    const b = befehle[p.slice(1)];
    if (!b || !Object.hasOwn(befehle, p.slice(1)) || !q.headers['x-playback']) return antwort({fehler: 'unbekannt'}, 404);      // eigene Kopfzeile: fremde Seiten können nichts auslösen
    let t = '';
    q.on('data', d => { t += d; if (t.length > 1e6) q.destroy(); });
    return q.on('end', async () => { try { const o = await b(JSON.parse(t || '{}')); geaendert(); antwort(o); } catch (e) { antwort({fehler: e.message}, 400); } });
  }
  if (p === '/') return datei(q, r, path.join(HIER, 'editor.html'), 'text/html; charset=utf-8');
  if (p === '/wer') return antwort({playback: ROOT});
  if (p === '/daten') return antwort(daten());
  if (p === '/live') {
    r.writeHead(200, {'content-type': 'text/event-stream'});
    r.write('retry: 1500\nevent: daten\ndata: 0\n\n');
    offen.add(r);
    return q.on('close', () => offen.delete(r));
  }
  let m = /^\/vorschau\/((?:clip|szene)-[\w-]+)\.(bin|json|jpg|wav)$/.exec(p);
  if (m) {
    if (m[2] !== 'jpg') return datei(q, r, vor(m[1], '.' + m[2]), m[2] === 'json' ? 'application/json' : m[2] === 'wav' ? 'audio/wav' : 'application/octet-stream');
    const d = json(vor(m[1], '.json')), i = d?.index[Math.min(d.index.length - 1, Math.max(0, Math.round((+url.searchParams.get('t') || 0) * d.rate)))];
    if (!i) { r.writeHead(404); return r.end(); }
    r.writeHead(200, {'content-type': 'image/jpeg', 'cache-control': 'max-age=86400'});       // die Adresse enthält den Stand der Vorschau
    return fs.createReadStream(vor(m[1], '.bin'), {start: i[0], end: i[0] + i[1] - 1}).on('error', () => r.destroy()).pipe(r);
  }
  m = /^\/musik\/([^/\\]+)$/.exec(p);
  if (m && ton.titel(ROOT).includes(m[1])) return datei(q, r, path.join(ROOT, ton.MUSIK, m[1]), m[1].endsWith('.mp3') ? 'audio/mpeg' : m[1].endsWith('.ogg') ? 'audio/ogg' : 'audio/wav');
  m = /^\/video\/(web|insta|probe-web|probe-insta)\/([\w-]+)\.(mp4|jpg)$/.exec(p);
  if (m) return datei(q, r, path.join(VIDEO[m[1]] ?? path.join(VOR, 'roh', m[1] === 'probe-insta' ? 'insta' : '', 'probe'), `${m[2]}.${m[3]}`), m[3] === 'mp4' ? 'video/mp4' : 'image/jpeg');
  antwort({fehler: 'nicht da'}, 404);
}

const START = 8792;
const auf = port => { console.log('Playback Editor: http://localhost:' + port); if (AUF) execFile('cmd', ['/c', 'start', '', 'http://localhost:' + port]); };
async function lausche(port) {
  const da = await fetch(`http://127.0.0.1:${port}/wer`, {signal: AbortSignal.timeout(800)}).then(r => r.json()).catch(() => null);
  if (AUF && da?.playback === ROOT) { auf(port); setTimeout(() => process.exit(), 500); return; }      // läuft schon
  const s = http.createServer((q, r) => { try { anfrage(q, r); } catch (e) { console.error(e); if (!r.headersSent) r.writeHead(500); r.end(JSON.stringify({fehler: e.message})); } });
  s.once('error', e => { if (e.code === 'EADDRINUSE' && port < START + 20) lausche(port + 1); else throw e; });
  s.listen(port, '127.0.0.1', () => auf(port));
}
lausche(+process.env.PORT || START);
