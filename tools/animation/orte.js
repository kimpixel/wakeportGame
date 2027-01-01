// Wo die Aufnahmen des Animations-Katalogs liegen: ein Ordner für alle Branches (Nutzervorgabe), im Haupt-Checkout unter tools/animation/aufnahmen/.
//   aufnahmen/ID.json        neueste Aufnahme, egal aus welchem Branch; "von" darin nennt ihn
//   aufnahmen/ID@STAND.json  Vergleichsstand: von Hand (--stand=vorher) oder die letzte Aufnahme eines anderen Branches (STAND = Branch, siehe ablegen)
// Nichts hängt an einem Worktree: wird er gelöscht, bleiben seine Aufnahmen.
const fs = require('fs'), path = require('path'), { execFileSync } = require('child_process');
const ROOT = path.resolve(__dirname, '../..'), UNTER = 'tools/animation/aufnahmen';

// Alle Checkouts: [{name, ordner, branch}], der Haupt-Checkout zuerst und immer als „main“
function checkouts() {
  let t = '';
  try { t = execFileSync('git', ['-C', ROOT, 'worktree', 'list', '--porcelain'], { encoding: 'utf8', windowsHide: true }); } catch { /* ohne Git nur dieser Ordner */ }
  const l = t.split(/\r?\n\r?\n/).filter(Boolean).map((b, i) => {
    const ordner = path.resolve((b.match(/^worktree (.+)$/m) || [])[1] || '');
    return { name: i ? path.basename(ordner) : 'main', ordner, branch: ((b.match(/^branch refs\/heads\/(.+)$/m) || [])[1] || '').replace(/^claude\//, '') };
  });
  return l.length ? l : [{ name: 'main', ordner: ROOT, branch: '' }];
}

const gleich = (a, b) => path.resolve(a).toLowerCase() === path.resolve(b).toLowerCase();
const alle = checkouts(), HIER = alle.find(c => gleich(c.ordner, ROOT)) || alle[0];
const BASIS = path.join(alle[0].ordner, UNTER);
// Ordner, in den Checkouts mit älterem aufnehmen.js noch ablegen
const eigener = c => path.join(BASIS, c.name);
// Name eines Branches als Stand
const standVon = c => c.name === 'main' ? 'main' : (c.branch || c.name).replace(/[^\w-]/g, '-');
const MARKE = /,"von":"([\w-]+)"\}\s*$/;
const herkunft = f => { try { return (fs.readFileSync(f, 'utf8').match(MARKE) || [])[1] || 'main'; } catch { return ''; } };
const beschrifte = (f, von) => fs.writeFileSync(f, fs.readFileSync(f, 'utf8').replace(MARKE, '}').replace(/\}\s*$/, `,"von":"${von}"}`));

// Fertige Aufnahme tmp als k (ID[-goofy]) ablegen. Stammt die bisherige aus einem anderen Branch, bleibt sie als Stand mit dessen Namen daneben.
function ablegen(tmp, k, von) {
  const ziel = path.join(BASIS, k + '.json'), alt = herkunft(ziel);
  beschrifte(tmp, von);
  if (alt && alt !== von) fs.renameSync(ziel, path.join(BASIS, `${k}@${alt}.json`));
  fs.renameSync(tmp, ziel);
  fs.rmSync(path.join(BASIS, `${k}@${von}.json`), { force: true });
}

// Nach dem Merge in main: die Aufnahmen eines Branches gelten ab jetzt als Stand von main. Gibt die Anzahl zurück.
function uebernehmen(von, ids) {
  const namen = fs.readdirSync(BASIS).filter(f => /^[\w-]+(@[\w-]+)?\.json$/.test(f)).map(f => f.slice(0, -5));
  const pfad = k => path.join(BASIS, k + '.json');
  let n = 0;
  for (const k of new Set(namen.map(x => x.split('@')[0]))) {
    if (ids.length && !ids.includes(k.replace(/-goofy$/, ''))) continue;
    if (herkunft(pfad(k)) === von) { beschrifte(pfad(k), 'main'); fs.rmSync(pfad(k + '@main'), { force: true }); n++; }
    else if (namen.includes(k + '@' + von)) { beschrifte(pfad(k + '@' + von), 'main'); fs.renameSync(pfad(k + '@' + von), pfad(k + '@main')); n++; }   // vorne steht schon ein anderer Branch
  }
  return n;
}

// Korrekturen aus dem Katalog („Korrigieren“): korrekturen/ID.json, dazu die verstellte Aufnahme als Stand „korrektur“. Leere Liste = beides weg.
const korrektur = id => path.join(alle[0].ordner, 'tools/animation/korrekturen', id + '.json');
function korrekturAblegen(id, d) {
  if (!/^[\w-]+$/.test(id) || !Array.isArray(d.liste)) throw Error('unvollständig');
  const f = korrektur(id), namen = [id, id + '-goofy'];
  for (const n of namen) fs.rmSync(path.join(BASIS, n + '@korrektur.json'), { force: true });
  if (!d.liste.length) return fs.rmSync(f, { force: true });
  fs.mkdirSync(path.dirname(f), { recursive: true });
  fs.writeFileSync(f, JSON.stringify({ id, liste: d.liste }, null, 1) + '\n');
  for (const n of namen) if (Array.isArray(d.aufnahmen?.[n]?.bilder)) fs.writeFileSync(path.join(BASIS, n + '@korrektur.json'), JSON.stringify(d.aufnahmen[n]));
}

// Was ein Checkout zeigt: {ID[-goofy][@STAND]: Datei}, für alle dasselbe.
function dateien(c) {
  const lies = dir => { try { return Object.fromEntries(fs.readdirSync(dir).filter(f => f.endsWith('.json')).map(f => [f.slice(0, -5), path.join(dir, f)])); } catch { return {}; } };
  const r = lies(BASIS);
  if (c.name === 'main') return r;
  // Checkouts mit älterem aufnehmen.js legen noch in eigene Ordner ab: dort zeigen, solange die Aufnahme neuer ist
  const zeit = f => fs.statSync(f, { throwIfNoEntry: false })?.mtimeMs || 0;
  for (const dir of [eigener(c), path.join(c.ordner, UNTER)])
    for (const [k, f] of Object.entries(lies(dir))) if (zeit(f) > zeit(r[k] || '')) { if (r[k] && !k.includes('@')) r[k + '@main'] ??= r[k]; r[k] = f; }
  return r;
}

module.exports = { ROOT, BASIS, UNTER, HIER, checkouts, standVon, ablegen, uebernehmen, dateien, korrektur, korrekturAblegen };
