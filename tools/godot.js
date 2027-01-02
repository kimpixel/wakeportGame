// Godot-Testläufe starten, ohne dass der PC langsam wird: niedrige Priorität (Prozessor und Grafikkarte) und eine gemeinsame Warteschlange für alle
// Claude-Sessions und Worktrees. Aufruf wie Godot selbst, aus jedem Ordner (--path wird ergänzt, die Version steht in project.godot):
//   node tools/godot.js --headless --fixed-fps 120 -- --autotest --quit=30
//   node tools/godot.js --fixed-fps 30 -- --autotest --shot=BILD.png --shot-time=12.4
//   node tools/godot.js --headless --import
// Eigene Optionen (vor dem „--“):
//   --status      zeigt, was gerade läuft, und startet nichts
//   --messen      wartet, bis kein anderer Test läuft, und startet allein mit normaler Priorität (bei --zeit von selbst)
//   --ohne-import kein Import von selbst (siehe unten)
//   --max=SEK     Abbruch nach so vielen Sekunden Laufzeit ohne Wartezeit, Exit-Code 124 (Standard: 120 + 4 × --quit bzw.
//                 --shot-time, sonst 900)
// Vor jedem Lauf wird geprüft, ob der Import noch stimmt (neuer Worktree, Merge, neue class_name, neue oder geänderte Bilder/Modelle/Töne);
// wenn nicht, läuft er zuerst von selbst (Zeile „IMPORT …“). Von Hand braucht man --import nur noch, wenn man den Import selbst sehen will.
// Lädt main.gd nicht (Parse-Fehler), bricht der Lauf sofort ab statt ewig zu hängen: Exit-Code 3.
// Plätze: headless HEADLESS gleichzeitig, mit Fenster FENSTER, Import IMPORT (nutzt kurz alle Kerne); wer keinen bekommt, wartet (Zeile „WARTET …“).
// Ein Platz ist eine Named Pipe: Windows gibt sie frei, sobald der Prozess endet, auch nach einem Absturz oder Abbruch.
const fs = require('fs'), net = require('net'), os = require('os'), path = require('path'), { spawn } = require('child_process');
const { beginne } = require('./mitschrift.js');

const HEADLESS = 6, FENSTER = 1, IMPORT = 1;   // Fenster: je Lauf ca. 3 GB Grafikspeicher (von 8), das Spiel des Nutzers braucht auch welchen
const TAKT = 400;          // ms zwischen zwei Versuchen, einen Platz zu bekommen
const ROOT = path.resolve(__dirname, '..');
const GODOT = { '4.7': 'Godot_v4.7.2-stable_win64_console.exe', '4.8': 'Godot_v4.8-stable_win64_console.exe' };
// Daran erkennt man einen Lauf mit Fenster, der von selbst endet (vgl. TestRun.SIGNS). Ohne das spielt jemand: kein Platz, volle Priorität.
const TEST = /^--(autotest|quit=|shot=|bg$|mode-auto|strand-weg=|hold=|export-glb=|zeit$)/;

const schlaf = ms => new Promise(r => setTimeout(r, ms));
const pipe = (art, i) => `\\\\.\\pipe\\wakeport-test-${art}-${i}`;
const anzahl = { headless: HEADLESS, fenster: FENSTER, import: IMPORT };

// Godot liegt nur im Haupt-Checkout; ein Worktree steckt darunter (.claude/worktrees/NAME)
function godot() {
  const v = (fs.readFileSync(path.join(ROOT, 'project.godot'), 'utf8').match(/config\/features=PackedStringArray\("(\d+\.\d+)"/) || [])[1];
  const exe = GODOT[v];
  if (!exe) throw new Error(`Godot-Version „${v}“ aus project.godot fehlt in tools/godot.js (GODOT)`);
  for (let d = ROOT; ; d = path.dirname(d)) {
    if (fs.existsSync(path.join(d, exe))) return path.join(d, exe);
    if (d === path.dirname(d)) throw new Error(exe + ' nicht gefunden');
  }
}

// Platz belegen: Server der Pipe oder null, wenn ihn schon jemand hat. Wer sich verbindet, erfährt, was dort läuft.
function belege(art, i, info) {
  return new Promise((ok, fehler) => {
    const s = net.createServer(c => { c.on('error', () => {}); c.end(JSON.stringify(info)); });
    s.once('error', e => e.code === 'EADDRINUSE' || e.code === 'EACCES' ? ok(null) : fehler(e));
    s.listen(pipe(art, i), () => ok(s));
  });
}

function frage(art, i) {
  return new Promise(ok => {
    let t = '';
    const c = net.connect(pipe(art, i));
    c.setTimeout(1000, () => { c.destroy(); ok(null); });
    c.on('data', d => t += d).on('error', () => ok(null)).on('end', () => { try { ok(JSON.parse(t)); } catch { ok(null); } });
  });
}

async function laufende(art) {
  return (await Promise.all(Array.from({ length: anzahl[art] }, (_, i) => frage(art, i)))).filter(Boolean);
}

const zeile = l => `${l.wo}, seit ${Math.round((Date.now() - l.seit) / 1000)} s: ${l.was}`;

// Stimmt der Import noch? Liefert den Grund, warum importiert werden muss, oder ''. Kostet ca. 50 ms.
const STAND = path.join(ROOT, '.godot', 'wakeport_import');   // geschrieben nach jedem gelungenen Import über dieses Skript
const IMPORTIERT = /\.(png|jpe?g|svg|webp|exr|hdr|glb|gltf|ogg|wav|mp3|ttf|otf|woff2?)$/i;

function importNoetig() {
  if (!fs.existsSync(path.join(ROOT, '.godot', 'imported'))) return 'noch nie importiert';
  let stand;
  try { stand = fs.statSync(STAND).mtimeMs; } catch { return 'Stand unbekannt'; }
  let klassen = '';
  try { klassen = fs.readFileSync(path.join(ROOT, '.godot', 'global_script_class_cache.cfg'), 'utf8'); } catch { return 'Klassenliste fehlt'; }
  const schau = dir => {
    const da = fs.readdirSync(dir, { withFileTypes: true });
    if (da.some(e => e.name === '.gdignore')) return '';
    for (const e of da) {
      const p = path.join(dir, e.name), res = path.relative(ROOT, p).replace(/\\/g, '/');
      if (e.isDirectory()) {
        if (e.name.startsWith('.') || e.name === 'node_modules') continue;
        const g = schau(p);
        if (g) return g;
      } else if (e.name.endsWith('.gd')) {
        const k = (fs.readFileSync(p, 'utf8').match(/^class_name\s+(\w+)/m) || [])[1];
        if (k && !(klassen.includes(`&"${k}"`) && klassen.includes(`"res://${res}"`))) return `neue class_name ${k}`;
      } else if ((IMPORTIERT.test(e.name) || e.name.endsWith('.import')) && fs.statSync(p).mtimeMs > stand) return `neu oder geändert: ${res}`;
    }
    return '';
  };
  return schau(ROOT);
}

async function warteAufPlatz(art, info, melde) {
  for (let n = 0; ; n++) {
    for (let i = 0; i < anzahl[art]; i++) {
      const s = await belege(art, i, info);
      if (s) return s;
    }
    if (n % 75 === 0) {      // gleich und dann alle 30 s
      const l = await laufende(art);
      melde(`WARTET auf einen Platz (${art}, ${anzahl[art]} gleichzeitig). Es läuft:` + l.map(x => '\n  ' + zeile(x)).join(''));
    }
    await schlaf(TAKT * (0.75 + Math.random() / 2));
  }
}

// Startet Godot, sobald ein Platz frei ist. opt: aus (Funktion für die Ausgabe, sonst stdout/stderr), melde, max (s), messen, ohneImport.
async function starte(args, opt = {}) {
  const trenner = args.indexOf('--'), motor = trenner < 0 ? args : args.slice(0, trenner), spiel = trenner < 0 ? [] : args.slice(trenner);
  let m;                     // Mitschrift für den Leitstand
  const melde = t => { m?.schreib(t + '\n'); (opt.melde || console.error)(t); };
  const skript = motor.some(a => ['-s', '--script', '--import', '--write-movie'].includes(a) || a.startsWith('--export-'));
  const art = motor.includes('--import') ? 'import' : motor.includes('--headless') ? 'headless' : 'fenster';
  if (art !== 'import' && !opt.ohneImport && importNoetig()) {
    const c = await starte(['--headless', '--import'], { melde, aus: () => {}, nurWennNoetig: true });
    if (c) melde(`IMPORT mit Exit-Code ${c} beendet; Meldungen ansehen: node tools/godot.js --headless --import`);
  }
  const vonHand = art === 'fenster' && !skript && !spiel.some(a => TEST.test(a));
  const messen = !vonHand && (opt.messen || spiel.includes('--zeit'));
  const info = { pid: process.pid, wo: path.basename(ROOT), seit: Date.now(), was: args.join(' ').slice(0, 160) };
  const ende = spiel.map(a => Number((a.match(/^--(?:quit|shot-time)=([\d.]+)$/) || [])[1]) || 0).reduce((a, b) => Math.max(a, b), 0);
  const plaetze = [];
  m = beginne({ programm: 'Godot', args: [...(motor.includes('--path') ? [] : ['--path', ROOT]), ...motor, ...spiel], ordner: ROOT });
  let code = null;
  try {
    if (!vonHand) m.wartet();
    if (messen) {            // erst der Fenster-Platz: davon gibt es nur einen, darum blockieren sich zwei Messungen nie gegenseitig
      for (const a of ['fenster', 'import', 'headless']) for (let i = 0; i < anzahl[a]; i++) plaetze.push(await warteAufPlatz(a, info, melde));
    } else if (!vonHand) plaetze.push(await warteAufPlatz(art, info, melde));
    if (opt.nurWennNoetig) {      // während des Wartens hat ihn vielleicht schon ein anderer Lauf aus diesem Ordner erledigt
      const grund = importNoetig();
      if (!grund) { m.verwirf(); m = null; return 0; }
      melde(`IMPORT läuft (${grund}) …`);
    }
    const gewartet = (Date.now() - info.seit) / 1000;
    if (gewartet > 1) melde(`PLATZ frei nach ${Math.round(gewartet)} s`);
    info.seit = Date.now();
    // Die Konsolen-Version startet das eigentliche Godot; es erbt eine niedrige Priorität von ihr und sie von uns
    os.setPriority(0, messen || vonHand ? os.constants.priority.PRIORITY_NORMAL : os.constants.priority.PRIORITY_BELOW_NORMAL);
    if (opt.vorStart) opt.vorStart();      // Platz ist da, Godot startet gleich
    const pfad = motor.includes('--path') ? [] : ['--path', ROOT];
    return code = await new Promise((ok, fehler) => {
      const p = spawn(godot(), [...pfad, ...motor, ...spiel], { stdio: ['ignore', 'pipe', 'pipe'] });
      m.laeuft(p.pid);
      if (art === 'fenster' && !messen && !vonHand) {
        spawn('powershell', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', path.join(__dirname, 'prio_niedrig.ps1'), '-Konsole', String(p.pid)], { stdio: 'ignore', windowsHide: true })
          .on('error', () => {}).on('exit', c => { if (c === 1 && p.exitCode === null) melde('Hinweis: Priorität ließ sich nicht senken'); }).unref();
      }
      const max = opt.max || (ende ? 120 + 4 * ende : 900);
      let zuLang = false, kaputt = false, rest = '';
      const lies = strom => d => {
        m.schreib(d);
        if (opt.aus) opt.aus(d); else strom.write(d);
        if (skript || kaputt) return;
        rest = (rest + d).slice(-2000);
        if (!rest.includes('Failed to load script "res://scripts/main.gd"')) return;
        kaputt = true;
        // kurz warten, damit die ganze Fehlermeldung noch im Log steht
        setTimeout(() => { melde('ABBRUCH: main.gd lädt nicht. Den ersten „Parse Error“ im Log beheben, die anderen folgen meist daraus'); p.kill(); }, 500);
      };
      p.stdout.on('data', lies(process.stdout)); p.stderr.on('data', lies(process.stderr));
      const uhr = vonHand ? null : setTimeout(() => { zuLang = true; melde(`ABBRUCH nach ${max} s (--max=SEK)`); p.kill(); }, max * 1000);
      p.on('error', fehler);
      p.on('close', code => {
        clearTimeout(uhr);
        if (art === 'import' && code === 0) try { fs.writeFileSync(STAND, ''); fs.utimesSync(STAND, new Date(), new Date()); } catch { /* .godot fehlt */ }
        ok(kaputt ? 3 : zuLang ? 124 : code ?? 1); });
    });
  } finally {
    for (const s of plaetze) s.close();
    m?.ende(code);
  }
}

module.exports = { starte, godot, HEADLESS, TAKT, ROOT };

if (require.main === module) (async () => {
  const alle = process.argv.slice(2), t = alle.indexOf('--'), motor = t < 0 ? alle : alle.slice(0, t), rest = t < 0 ? [] : alle.slice(t);
  if (motor.includes('--status')) {
    for (const art of Object.keys(anzahl)) {
      const l = await laufende(art);
      console.log(`${art}: ${l.length} von ${anzahl[art]} belegt` + l.map(x => '\n  ' + zeile(x)).join(''));
    }
    return;
  }
  const max = Number((motor.find(a => a.startsWith('--max=')) || '').slice(6)) || undefined;
  const args = [...motor.filter(a => a !== '--messen' && a !== '--ohne-import' && !a.startsWith('--max=')), ...rest];
  process.exitCode = await starte(args, { messen: motor.includes('--messen'), ohneImport: motor.includes('--ohne-import'), max });
})().catch(e => { console.error(e.message); process.exitCode = 1; });
