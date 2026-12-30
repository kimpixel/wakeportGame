// Animations-Katalog: Tricks aus dem Spiel aufnehmen (headless). Aufruf aus dem Projektordner:
//   node tools/animation/aufnehmen.js                 alle
//   node tools/animation/aufnehmen.js sbend raley     nur diese
//   … --regular / --goofy                           nur eine Seite (sonst beide)
//   node tools/animation/aufnehmen.js --stand=vorher sbend   als benannter Stand daneben ablegen (Vergleich vorher/nachher)
const fs = require('fs'), path = require('path'), os = require('os'), { spawn } = require('child_process');
const HERE = __dirname, ROOT = path.resolve(HERE, '../..'), OUT = path.join(HERE, 'aufnahmen');
const EXE = 'Godot_v4.7.2-stable_win64_console.exe';
// Godot liegt nur im Haupt-Checkout; ein Worktree steckt darunter (.claude/worktrees/NAME)
function godot() {
  for (let d = ROOT; ; d = path.dirname(d)) {
    if (fs.existsSync(path.join(d, EXE))) return path.join(d, EXE);
    if (d === path.dirname(d)) throw new Error(EXE + ' nicht gefunden');
  }
}
const args = process.argv.slice(2);
const stand = (args.find(a => a.startsWith('--stand=')) || '').slice(8);
if (stand && !/^[\w-]+$/.test(stand)) throw new Error('--stand nur mit Buchstaben, Ziffern, - und _');
const seiten = args.includes('--goofy') ? [true] : args.includes('--regular') ? [false] : [false, true];
const ids = args.filter(a => !a.startsWith('--'));
const katalog = path.join(HERE, 'katalog.json');
const alle = JSON.parse(fs.readFileSync(katalog, 'utf8')).animationen;
for (const i of ids) if (!alle.some(e => e.id === i)) throw new Error('Nicht im Katalog: ' + i);
const todo = alle.filter(e => !ids.length || ids.includes(e.id));
fs.mkdirSync(OUT, { recursive: true });
const exe = godot(), fehler = [];
// Der Katalog beschreibt Regular mit Heelside-Anfahrt; Goofy fährt dasselbe gespiegelt auf der anderen Seite des Seils
const spiegeln = a => a.replace(/steer_(left|right)/g, (_, s) => 'steer_' + (s === 'left' ? 'right' : 'left')).replace(/^(--(?:lane|hop)=)(-?)/, (_, n, m) => n + (m ? '' : '-'));
function eine(e, goofy) {
  return new Promise(fertig => {
    const ziel = path.join(OUT, e.id + (goofy ? '-goofy' : '') + (stand ? '@' + stand : '') + '.json'), tmp = ziel + '.neu';
    const p = spawn(exe, ['--headless', '--path', ROOT, '--fixed-fps', '120', '--', '--autotest', '--set=music=false', '--set=film=3', '--set=goofy=' + goofy, '--quit=30', ...(e.args || []).map(a => goofy ? spiegeln(a) : a),
      `--anim-record=${katalog.replace(/\\/g, '/')},${e.id},${tmp.replace(/\\/g, '/')}`]);
    let log = '';
    p.stdout.on('data', d => log += d); p.stderr.on('data', d => log += d);
    const uhr = setTimeout(() => p.kill(), 45000);
    p.on('close', () => {
      clearTimeout(uhr);
      const zeile = (log.match(/^ANIM .*$/m) || [])[0];
      if (fs.existsSync(tmp)) { fs.renameSync(tmp, ziel); console.log((goofy ? 'Goofy   ' : 'Regular ') + zeile); }
      else { fehler.push(e.id + (goofy ? '-goofy' : '')); console.log('FEHLER ' + e.id + (goofy ? ' Goofy' : '') + ': ' + (zeile || (log.match(/^.*(SCRIPT ERROR|Parse Error).*$/m) || ['keine Aufnahme'])[0])); }
      fertig();
    });
  });
}
(async () => {
  const warte = todo.flatMap(e => seiten.map(g => [e, g])), n = Math.max(1, Math.min(8, Math.floor(os.cpus().length / 3)));
  await Promise.all(Array.from({ length: n }, async () => { while (warte.length) await eine(...warte.shift()); }));
  console.log(`${todo.length * seiten.length - fehler.length} von ${todo.length * seiten.length} aufgenommen` + (fehler.length ? ', Fehler: ' + fehler.join(', ') : ''));
  process.exit(fehler.length ? 1 : 0);
})();
