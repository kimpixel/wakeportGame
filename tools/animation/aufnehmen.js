// Animations-Katalog: Tricks aus dem Spiel aufnehmen (headless). Aufruf aus dem Projektordner:
//   node tools/animation/aufnehmen.js                 alle
//   node tools/animation/aufnehmen.js sbend raley     nur diese
//   … --regular / --goofy                           nur eine Seite (sonst beide)
//   node tools/animation/aufnehmen.js --stand=vorher sbend   als benannter Stand daneben ablegen (Vergleich vorher/nachher)
//   node tools/animation/aufnehmen.js --uebernehmen [ID …]   nach dem Merge in main: eigene Aufnahmen werden der Grundstand für alle
// Ablage: für alle Checkouts an einem Ort, siehe orte.js
const fs = require('fs'), path = require('path'), { starte, HEADLESS, TAKT, ROOT } = require('../godot.js');
const orte = require('./orte.js');
const HERE = __dirname, OUT = orte.eigener(orte.HIER);
const args = process.argv.slice(2);
const stand = (args.find(a => a.startsWith('--stand=')) || '').slice(8);
if (stand && !/^[\w-]+$/.test(stand)) throw new Error('--stand nur mit Buchstaben, Ziffern, - und _');
const seiten = args.includes('--goofy') ? [true] : args.includes('--regular') ? [false] : [false, true];
const ids = args.filter(a => !a.startsWith('--'));
const katalog = path.join(HERE, 'katalog.json');
const alle = JSON.parse(fs.readFileSync(katalog, 'utf8')).animationen;
for (const i of ids) if (!alle.some(e => e.id === i)) throw new Error('Nicht im Katalog: ' + i);
if (args.includes('--uebernehmen')) {
  if (OUT === orte.BASIS) throw new Error('Das ist schon der Haupt-Checkout');
  const da = (fs.existsSync(OUT) ? fs.readdirSync(OUT) : []).filter(f => /^[\w-]+\.json$/.test(f) && (!ids.length || ids.includes(f.replace(/(-goofy)?\.json$/, ''))));
  for (const f of da) fs.renameSync(path.join(OUT, f), path.join(orte.BASIS, f));
  console.log(`${da.length} Aufnahmen sind jetzt der Grundstand`);
  process.exit(0);
}
const todo = alle.filter(e => !ids.length || ids.includes(e.id));
fs.mkdirSync(OUT, { recursive: true });
const fehler = [];
// Der Katalog beschreibt Regular mit Heelside-Anfahrt; Goofy fährt dasselbe gespiegelt auf der anderen Seite des Seils
const spiegeln = a => a.replace(/steer_(left|right)/g, (_, s) => 'steer_' + (s === 'left' ? 'right' : 'left')).replace(/^(--(?:lane|hop)=)(-?)/, (_, n, m) => n + (m ? '' : '-'));
async function eine(e, goofy) {
  const ziel = path.join(OUT, e.id + (goofy ? '-goofy' : '') + (stand ? '@' + stand : '') + '.json'), tmp = ziel + '.neu';
  let log = '';
  await starte(['--headless', '--path', ROOT, '--fixed-fps', '120', '--', '--autotest', '--set=music=false', '--set=film=3', '--set=goofy=' + goofy, '--quit=30', ...(e.args || []).map(a => goofy ? spiegeln(a) : a),
    `--anim-record=${katalog.replace(/\\/g, '/')},${e.id},${tmp.replace(/\\/g, '/')}`], { max: 90, aus: d => log += d, melde: t => log += t + '\n' });
  const zeile = (log.match(/^ANIM .*$/m) || [])[0];
  if (fs.existsSync(tmp)) { fs.renameSync(tmp, ziel); console.log((goofy ? 'Goofy   ' : 'Regular ') + zeile); }
  else { fehler.push(e.id + (goofy ? '-goofy' : '')); console.log('FEHLER ' + e.id + (goofy ? ' Goofy' : '') + ': ' + (zeile || (log.match(/^.*(SCRIPT ERROR|Parse Error|ABBRUCH).*$/m) || ['keine Aufnahme'])[0])); }
}
// Pause nach jeder Aufnahme, länger als der Takt der Warteschlange: so kommt eine wartende Session dazwischen dran
const schlaf = ms => new Promise(r => setTimeout(r, ms));
(async () => {
  const warte = todo.flatMap(e => seiten.map(g => [e, g])), n = HEADLESS - 2;   // zwei Plätze bleiben für die Tests anderer Sessions
  await Promise.all(Array.from({ length: n }, async () => { while (warte.length) { await eine(...warte.shift()); await schlaf(2 * TAKT); } }));
  console.log(`${todo.length * seiten.length - fehler.length} von ${todo.length * seiten.length} aufgenommen` + (fehler.length ? ', Fehler: ' + fehler.join(', ') : ''));
  process.exit(fehler.length ? 1 : 0);
})();
