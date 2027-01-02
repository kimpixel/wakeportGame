// Mit welchem Stand des Spiels wurde ein Video erzeugt, und was hat sich seitdem sichtbar geändert?
// stand.json in der gemeinsamen Ablage (ablage.mjs): {ID: {web|insta: {commit, offen, schnitt, zeit}}}, geschrieben von tools/website/film.mjs nach jedem fertigen Video.
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import {ablage, anlegen} from './ablage.mjs';
import {clipsVon} from './filmliste.mjs';

const datei = root => path.join(ablage(root), 'stand.json');
// Alles, was man im Bild sehen kann. Lieber einmal zu viel melden als eine sichtbare Änderung übersehen
const WO = ['scripts', 'shaders', 'assets', 'setups', 'main.tscn', 'project.godot',
  ...['*.import', '*.uid', 'assets/sounds', 'assets/music', 'scripts/replay.gd', 'scripts/leaderboard.gd', 'scripts/analytics.gd', 'scripts/sfx.gd',
    'scripts/music.gd', 'scripts/test_run.gd', 'scripts/anim_recorder.gd', 'scripts/scene_export.gd'].map(p => ':(exclude,glob)' + (p.includes('*') ? '**/' + p : p.endsWith('.gd') ? p : p + '/**'))];
const git = (root, ...a) => execFileSync('git', a, {cwd: root, encoding: 'utf8', maxBuffer: 1 << 28, stdio: ['ignore', 'pipe', 'ignore']});
const kurz = x => createHash('sha1').update(x).digest('hex').slice(0, 12);

// Stand des Checkouts: letzter Commit und Prüfsumme der sichtbaren Änderungen, die noch nicht committet sind ('' = keine)
export function spielstand(root) {
  const neu = git(root, 'ls-files', '-o', '--exclude-standard', '-z', '--', ...WO).split('\0').filter(Boolean);
  const offen = git(root, 'diff', 'HEAD', '--ignore-space-at-eol', '--', ...WO) + neu.map(f => f + kurz(fs.readFileSync(path.join(root, f)))).join();
  return {commit: git(root, 'rev-parse', 'HEAD').trim(), offen: offen ? kurz(offen) : ''};
}

// Was hat eine Datei mit dem Bild zu tun? Erster Treffer gilt. Die Seite schätzt daraus, ob man es in einem Clip sieht (editor.html, SICHT)
const BEREICHE = [
  ['Anzeigen', /^scripts\/(ui\/|hud|loc|touch|mobile|achieve|challenge|training|key_once)/],
  ['Wasser', /water|wake_trail|wake_stamp|spray|wasserwand|tropfen|assets\/water|lichtstrahlen_wasser/],
  ['Wetter und Himmel', /weather|sun_calc|sky|wolken|mist|lichtstrahl|storm|strike|bolt|flare|precip|rain|puff/],
  ['Strand', /beach|shop|strand|npcs\/(ava|romy|guest|sup|toilet|fist|cloth|shop)|parasol|flag|banner|tarp|garland|palm|kappe|seil\.|towel|fabric|schuh|gaeste|zugang|feier|gast_|characters\/npc|scripts\/shoes/],
  ['Haltung und Tricks', /^scripts\/(rider\.gd|.*_pose|human_rig|ragdoll|sit_motion|poses)|assets\/poses/],
  ['Ausrüstung und Figuren', /rider_look|wakeboard|board|boot|helm|helmet|vest|cloth|santa|pelz|nikolaus|characters|person|build_leute|beard/],
  ['Features', /features?\/|feature|^setups\/(setup|parts|training|index)/],
  ['Anlage und Masten', /cable|carrier|mast|lake\.gd/],
  ['Kamera', /chase_camera|camera/],
  ['Ufer und Wald', /terrain|geo|plants|foliage|bark|grass|setups\/plants/],
  ['Leben am See', /npcs\/|buoy|airplane|wildlife|film_crew/],
  ['Spielablauf', /main\.(gd|tscn)|project\.godot|game_settings|scripts\/[^/]+\.gd$/],
];
const bereich = f => BEREICHE.find(b => b[1].test(f))?.[0] ?? 'Sonstiges';
// "12\t3\tpfad"-Zeilen -> Bereiche, der mit den meisten geänderten Zeilen zuerst (Bilder und Modelle zählen wie 60 Zeilen)
function bereiche(zeilen) {
  const n = {};
  for (const z of zeilen) {
    const [a, b, f] = z.split('\t');
    if (f) n[bereich(f)] = (n[bereich(f)] ?? 0) + (a === '-' ? 60 : +a + +b);
  }
  return Object.entries(n).sort((a, b) => b[1] - a[1]).map(x => x[0]);
}
// Sichtbare Änderungen zwischen zwei Ständen, die neuesten zuerst: [{was, datum, text, bereiche}]; [] = keine, null = Commit gibt es hier nicht
export function seit(root, alt, jetzt) {
  let out = [];
  try {
    if (alt.commit !== jetzt.commit && git(root, 'diff', '--name-only', alt.commit, jetzt.commit, '--', ...WO).trim()) {
      out = git(root, 'log', '--no-merges', '--numstat', '--format=%x01%cs%x02%s%x02%b%x02', `${alt.commit}..${jetzt.commit}`, '--', ...WO).split('\x01').slice(1).map(c => {
        const [datum, was, text, dateien] = c.split('\x02');
        return {was, datum, text: text.split('\n').filter(z => !/^(Co-Authored-By|Claude-Session|Signed-off-by)/i.test(z)).join('\n').trim().slice(0, 700), bereiche: bereiche(dateien.split('\n'))};
      });
      if (!out.length) out = [{was: 'Das Video entstand auf einem anderen Zweig', bereiche: bereiche(git(root, 'diff', '--numstat', alt.commit, jetzt.commit, '--', ...WO).split('\n'))}];
    }
  } catch { return null; }
  if (alt.offen !== jetzt.offen) {
    if (!jetzt.offen) out.unshift({was: 'Mit Änderungen gedreht, die es so nicht mehr gibt', text: 'Damals waren Dateien geändert, die nie committet wurden.', bereiche: ['Sonstiges']});
    else {
      const z = [...git(root, 'diff', 'HEAD', '--numstat', '--ignore-space-at-eol', '--', ...WO).split('\n').filter(x => x && !x.startsWith('0\t0\t')),
        ...git(root, 'ls-files', '-o', '--exclude-standard', '--', ...WO).split('\n').filter(Boolean).map(f => '60\t0\t' + f)];
      const d = z.map(x => x.split('\t')[2]);
      out.unshift({was: 'Noch nicht committete Änderungen', text: d.slice(0, 12).join('\n') + (d.length > 12 ? `\nund ${d.length - 12} weitere` : ''), bereiche: bereiche(z)});
    }
  }
  return out;
}

export const dateisumme = f => fs.existsSync(f) ? kurz(fs.readFileSync(f)) : '';
export const GRAFIK = 4;       // Grafikstufe der Videos ohne eigene Angabe: Max
// Prüfsumme des Schnitts samt der Clips (ohne Titel und Ziel, die ändern kein Bild)
export function schnitt(root, s) {
  const {titel, ziel, grafik = GRAFIK, ...rest} = s;
  return kurz(JSON.stringify(rest) + `grafik ${grafik}` + clipsVon(s).map(c => dateisumme(path.join(root, 'video/clips', c + '.json'))).join());
}

export const lies = root => { try { return JSON.parse(fs.readFileSync(datei(root), 'utf8')); } catch { return {}; } };
export function merke(root, id, ziel, eintrag) {
  const d = lies(root);
  if (eintrag) (d[id] ??= {})[ziel] = {...d[id][ziel], ...eintrag};
  else delete d[id];
  const zeilen = Object.keys(d).sort().map(k => `  ${JSON.stringify(k)}: ${JSON.stringify(d[k])}`);
  anlegen(root);
  fs.writeFileSync(datei(root), `{\n${zeilen.join(',\n')}\n}\n`);
}
