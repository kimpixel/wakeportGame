// Instagram-Reel rendern: jede Szene aus video/film/scenes.json in einem eigenen Godot-Lauf (Movie Maker),
// dann mit video/compose.ps1 (Windows-Bordmittel) schneiden, Musik darunter, MP4.
//
//   node video/film.mjs                 alle Szenen rendern und zusammensetzen
//   node video/film.mjs render 01 07    nur diese Szenen (Anfang der id) neu rendern
//   node video/film.mjs compose         nur zusammensetzen
//   node video/film.mjs shot 07 6.5     Standbild der Szene bei Spielzeit 6.5 (zur Kontrolle)
//
// Ausgabe in video/film/out/ (nicht im Repo): sNN.avi, sNN.log, reel.mp4.
import { spawnSync } from 'node:child_process'
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import mitschrift from '../tools/mitschrift.js'

const here = path.dirname(fileURLToPath(import.meta.url))
const project = path.resolve(here, '..')
const filmDir = path.join(here, 'film')
const outDir = path.join(filmDir, 'out')
const plan = JSON.parse(fs.readFileSync(path.join(filmDir, 'scenes.json'), 'utf8'))
const EXE = 'Godot_v4.8-stable_win64_console.exe'
// Godot liegt im Haupt-Checkout (bei einem Worktree drei Ebenen höher)
const godot = [path.join(project, EXE), path.resolve(project, '../../..', EXE)].find(p => fs.existsSync(p))
const BASE = ['--film', '--autotest', '--set=music=false', '--set=quality=2']
const OVERRIDE = '[display]\n\nwindow/size/viewport_width=1080\nwindow/size/viewport_height=1920\nwindow/stretch/mode="viewport"\n\n[editor]\n\nmovie_writer/mjpeg_quality=0.92\n'

fs.mkdirSync(outDir, { recursive: true })

// Hochformat nur für diese Läufe: override.cfg im Projekt (danach wieder weg)
function withPortrait(fn) {
  const ov = path.join(project, 'override.cfg')
  fs.writeFileSync(ov, OVERRIDE)
  try { return fn() } finally { fs.rmSync(ov, { force: true }) }
}

function endTime(sc) {
  if (sc.parts) return 20
  return sc.from + sc.len + 0.6
}

function run(args, log) {
  // direkt in die Datei, damit der Leitstand mitlesen kann
  const f = fs.openSync(log, 'w'), m = mitschrift.beginne({ programm: godot, args, ordner: project, datei: log })
  m.laeuft()
  const r = spawnSync(godot, args, { cwd: project, stdio: ['ignore', f, f], timeout: 30 * 60 * 1000 })
  fs.closeSync(f)
  m.ende(r.status)
  return fs.readFileSync(log, 'utf8')
}

function render(sc) {
  const avi = path.join(outDir, sc.id + '.avi')
  const t0 = Date.now()
  const text = run(['--path', project, '--write-movie', avi, '--fixed-fps', '60', '--',
    ...BASE, ...sc.args, `--quit=${endTime(sc)}`], path.join(outDir, sc.id + '.log'))
  const ok = /Done recording movie/.test(text)
  console.log(`${sc.id}: ${ok ? 'gerendert' : 'FEHLER'} in ${((Date.now() - t0) / 1000).toFixed(0)} s` +
    (text.match(/^(TRICK|CRASH|CHALLENGE|BLITZ).*$/gm) ?? []).filter(l => !l.includes('NPC')).map(l => '\n   ' + l).join(''))
  if (!ok) console.log(text.split('\n').filter(l => /ERROR|SCRIPT/.test(l)).slice(0, 10).join('\n'))
}

// Spielzeit -> Filmzeit aus den "FILM versatz"-Zeilen des Logs
function cuts(sc) {
  const log = fs.readFileSync(path.join(outDir, sc.id + '.log'), 'utf8')
  const offs = [...log.matchAll(/FILM versatz ([\d.-]+) \(Filmzeit [\d.]+ = Spielzeit ([\d.]+)\)/g)].map(m => [Number(m[2]), Number(m[1])])
  const pauses = [...log.matchAll(/FILM pause Filmzeit ([\d.]+)/g)].map(m => Number(m[1]))
  const film = g => { let o = 0; for (const [gt, off] of offs) if (gt <= g + 1e-6) o = off; return g + o }
  const parts = sc.parts ?? [{ game: sc.from, len: sc.len }]
  return parts.map(p => {
    let trim
    if (p.game !== undefined) trim = film(p.game)
    else if (p.film !== undefined) trim = p.film
    else trim = (p.pause === 'last' ? pauses.at(-1) : pauses[0]) + (p.offset ?? 0)
    return { file: path.join(outDir, sc.id + '.avi'), trim: Number(trim.toFixed(3)), length: p.len }
  })
}

function compose() {
  const clips = plan.scenes.flatMap(cuts)
  const p = { out: path.join(outDir, 'reel.mp4'), width: 1080, height: 1920, clips,
    music: path.resolve(filmDir, plan.music), musicVolume: plan.musicVolume }
  fs.writeFileSync(path.join(outDir, 'plan.json'), JSON.stringify(p, null, 2))
  const r = spawnSync('powershell', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', path.join(here, 'compose.ps1'),
    '-Plan', path.join(outDir, 'plan.json')], { encoding: 'utf8' })
  console.log(r.stdout, r.stderr)
}

const [cmd, ...rest] = process.argv.slice(2)
const pick = ids => ids.length ? plan.scenes.filter(s => ids.some(i => s.id.startsWith(i))) : plan.scenes
if (cmd === 'shot') {
  const sc = pick([rest[0]])[0]
  const png = path.join(outDir, `${sc.id}_${rest[1]}.png`)
  withPortrait(() => run(['--path', project, '--fixed-fps', '60', '--', ...BASE, ...sc.args,
    `--shot=${png}`, `--shot-time=${rest[1]}`], path.join(outDir, sc.id + '_shot.log')))
  console.log(png)
} else if (cmd === 'compose') {
  compose()
} else {
  withPortrait(() => pick(cmd === 'render' ? rest : []).forEach(render))
  if (cmd !== 'render') compose()
}
