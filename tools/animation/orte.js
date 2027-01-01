// Wo die Aufnahmen des Animations-Katalogs liegen: für alle Checkouts an einem Ort, im Haupt-Checkout unter tools/animation/aufnahmen/.
//   aufnahmen/ID.json           Grundstand = main
//   aufnahmen/WORKTREE/ID.json  eigene Aufnahmen eines Worktrees (Ordnername); was dort fehlt, kommt aus dem Grundstand
// Ein frischer Worktree zeigt so sofort alle Tricks, und zwei Sessions überschreiben sich nichts.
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
// Ordner, in den ein Checkout aufnimmt
const eigener = c => c.name === 'main' ? BASIS : path.join(BASIS, c.name);

// Was ein Checkout zeigt: {ID[-goofy][@STAND]: Datei}. Hat er eine eigene Aufnahme, steht die aus main als Stand „main“ daneben.
function dateien(c) {
  const lies = dir => { try { return Object.fromEntries(fs.readdirSync(dir).filter(f => f.endsWith('.json')).map(f => [f.slice(0, -5), path.join(dir, f)])); } catch { return {}; } };
  const r = lies(BASIS);
  if (c.name === 'main') return r;
  for (const k of Object.keys(r)) if (k.includes('@')) delete r[k];      // benannte Stände aus main gehören zu einer anderen Arbeit
  // Checkouts mit älterem aufnehmen.js legen noch bei sich selbst ab: je Aufnahme gilt die neuere
  const eigen = lies(eigener(c)), zeit = f => fs.statSync(f, { throwIfNoEntry: false })?.mtimeMs || 0;
  for (const [k, f] of Object.entries(lies(path.join(c.ordner, UNTER)))) if (!eigen[k] || zeit(f) > zeit(eigen[k])) eigen[k] = f;
  for (const k of Object.keys(eigen)) if (r[k]) r[k + '@main'] = r[k];
  return Object.assign(r, eigen);
}

module.exports = { ROOT, BASIS, UNTER, HIER, checkouts, eigener, dateien };
