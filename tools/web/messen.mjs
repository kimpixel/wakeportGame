// Start der Web-Version messen: node tools/web/messen.mjs [--warm] [--ohne-liste] [--max=SEK] [--bild=PFAD.png] [--url=http://…] [--klick=X,Y[,SEK][;…]]
// --ohne-liste: ohne shader.json, also so, wie Godot es von sich aus macht (Vergleich; steht minutenlang, --max=250)
// --log=PFAD: die ganze Konsole des Browsers dazu, in PFAD.fehlt.json die Shader, die nicht in der Liste stehen (Quelltexte zum Vergleichen)
// --bilder: Bilder je Sekunde am Ende, ohne Bildschirmtakt (nur im Vergleich zweier Stände aussagekräftig)
// --sperre=strand.pck: diese Datei ist nicht zu bekommen (Fehlerseite ansehen, mit --bild)
// --args="--scenario=regen …": Test-Argumente für das Spiel (main.gd)
// --klick: danach auf der Startseite klicken und SEK weiter messen (Spiel starten 277,521; Strand erkunden 627,521), mehrere mit ;
//          auch Tasten: --klick="627,521,25;Tab,3;627,521,10"
// Öffnet build/web unsichtbar in Chrome/Edge mit der echten Grafikkarte (eigener Browser, stört sonst nichts) und schreibt mit, was die Seite wann
// zeigt, wie lange sie am Stück steht (ab 300 ms) und ob die Shader-Liste passt. Ohne --warm wie beim ersten Besuch (?kalt).
// Exit-Code 1, wenn das Spiel nicht fertig lädt oder die Seite länger als 5 s am Stück steht (da meldet sich der Browser).
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import {spawn} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import {starte, browser} from './server.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const wert = n => process.argv.find(a => a.startsWith(`--${n}=`))?.slice(n.length + 3), warm = process.argv.includes('--warm');
const MAX = Number(wert('max') ?? 75), GRENZE = 5000;
const profil = path.join(os.tmpdir(), 'wth-messen');      // bleibt liegen: mit --warm zählt der Zwischenspeicher des letzten Laufs
const s = wert('url') ? null : await starte(path.join(ROOT, 'build/web'), 8794);
const url = wert('url') ?? `http://localhost:8794/?${warm ? 'warm' : 'kalt'}${wert('args') ? '&args=' + encodeURIComponent(wert('args')) : ''}`;
const p = spawn(browser(), ['--headless=new', ...(process.argv.includes('--bilder') ? ['--disable-frame-rate-limit', '--disable-gpu-vsync'] : []), '--use-angle=d3d11', '--ignore-gpu-blocklist', '--enable-gpu', '--mute-audio', '--no-first-run', '--window-size=1280,720',
  '--remote-debugging-port=0', `--user-data-dir=${profil}`, 'about:blank'], {stdio: ['ignore', 'ignore', 'pipe']});
const adresse = await new Promise((ok, nein) => {
  let t = '';
  p.stderr.on('data', d => { t += d; const m = t.match(/DevTools listening on ws:\/\/([^/]+)/); if (m) ok(m[1]); });
  p.on('exit', () => nein(new Error('Browser beendet: ' + t.slice(-500))));
});
const seite = (await (await fetch(`http://${adresse}/json`)).json()).find(t => t.type === 'page');
const ws = new WebSocket(seite.webSocketDebuggerUrl), wartet = new Map();
await new Promise(ok => ws.onopen = ok);
let nr = 0;
const zeilen = [];
ws.onmessage = e => {
  const m = JSON.parse(e.data);
  if (m.id) { wartet.get(m.id)?.(m.result); wartet.delete(m.id); }
  if (m.method === 'Runtime.consoleAPICalled') zeilen.push(m.params.args.map(a => a.value ?? a.description).join(' '));
  if (m.method === 'Log.entryAdded') zeilen.push(m.params.entry.text);          // Fehler von WebGL selbst
  if (m.method === 'Runtime.exceptionThrown') zeilen.push('FEHLER ' + JSON.stringify(m.params.exceptionDetails.exception?.description ?? m.params.exceptionDetails.exception ?? m.params.exceptionDetails.text));
};
const ruf = (method, params = {}) => new Promise(ok => { wartet.set(++nr, ok); ws.send(JSON.stringify({id: nr, method, params})); });
const js = async t => (await ruf('Runtime.evaluate', {expression: t, returnByValue: true}))?.result?.value;
const pause = ms => new Promise(r => setTimeout(r, ms));

await ruf('Runtime.enable');
await ruf('Page.enable');
await ruf('Log.enable');
const sperre = [process.argv.includes('--ohne-liste') && 'shader.json', wert('sperre')].filter(Boolean);
if (sperre.length) {
  await ruf('Network.enable');
  await ruf('Network.setBlockedURLs', {urls: sperre.map(x => `*${x}*`)});
}
await ruf('Page.addScriptToEvaluateOnNewDocument', {source: `
  window.__lang = [];
  new PerformanceObserver(l => l.getEntries().forEach(e => e.duration > 300 && __lang.push([Math.round(e.startTime), Math.round(e.duration)]))).observe({type: 'longtask', buffered: true});
  let war = '';
  setInterval(() => {
    const t = window.wthLaden?.offen !== false ? document.getElementById('text')?.textContent.replace(/ \\(.*/, '') : 'SPIEL';
    const z = t + (window.wthShader && wthShader.gesamt ? ' · Shader offen ' + Math.ceil(wthShader.offen / 25) * 25 + '/' + wthShader.gesamt : '');
    if (z !== war) console.log('STAND ' + (performance.now() / 1000).toFixed(1) + ' s ' + (document.getElementById('zahl')?.textContent ?? '') + ' ' + (war = z));
  }, 250);`});
const t0 = Date.now();
await ruf('Page.navigate', {url});
let fertig = false;
while (!fertig && Date.now() - t0 < MAX * 1000) {
  await pause(1000);
  fertig = await Promise.race([js(`window.wthLaden?.offen === false`), pause(3000)]) === true;
}
if (fertig) await pause(6000);                       // danach darf auch nichts mehr haken
for (const k of fertig ? (wert('klick') ?? '').split(';').filter(Boolean) : []) {
  const klick = k.split(','), taste = isNaN(klick[0]);
  zeilen.push(`STAND ${(await js('performance.now()') / 1000).toFixed(1)} s KLICK ${k}`);
  for (const type of taste ? ['keyDown', 'keyUp'] : []) {
    await ruf('Input.dispatchKeyEvent', {type, key: klick[0], code: klick[0], windowsVirtualKeyCode: {Tab: 9, Escape: 27, Enter: 13}[klick[0]]});
    await pause(120);
  }
  for (const type of taste ? [] : ['mouseMoved', 'mousePressed', 'mouseReleased']) {
    await ruf('Input.dispatchMouseEvent', {type, x: Number(klick[0]), y: Number(klick[1]), button: type === 'mouseMoved' ? 'none' : 'left', clickCount: 1});
    await pause(150);
  }
  await pause(Number(klick[taste ? 1 : 2] ?? 15) * 1000);
}
if (fertig && process.argv.includes('--bilder')) {
  await js('window.__n = 0; (function b() { __n++; requestAnimationFrame(b); })(); 1');
  await pause(6000);
  console.log('BILDER je s ' + Math.round(await js('__n') / 6));
}
const e = await Promise.race([js(`({lang: __lang, bericht: wthShader.bericht(), szenario: wthShader.gewaehlt(), spaet: wthShader.spaet.map(e => '#' + e.v + '|' + e.f), teuer: wthShader.teuer(25), fehlt: wthShader.fehlt.map(f => Math.round(f.ab) + ' ms ' + f.grund + ' ' + f.q.map(t => t.length + ' ' + [...new Set(t.match(/\\bm_\\w+|#define \\w+/g))].slice(0, 60).join(' ')).join(' | ')),
  karte: (c => c.getParameter(c.getExtension('WEBGL_debug_renderer_info').UNMASKED_RENDERER_WEBGL))(document.createElement('canvas').getContext('webgl2'))})`), pause(15000)]);
if (fertig && wert('bild')) fs.writeFileSync(wert('bild'), Buffer.from((await ruf('Page.captureScreenshot', {format: 'png'})).data, 'base64'));
for (const z of zeilen) if (/^(STAND|LADEN|SHADER|FEHLER|STRAND|SCRIPT ERROR|.*ERROR:|.*(link|sampler|texture units))/.test(z)) console.log(z.split('\n')[0].slice(0, 600));
if (wert('log')) {
  fs.writeFileSync(wert('log'), zeilen.join('\n'));
  fs.writeFileSync(wert('log') + '.fehlt.json', await js('JSON.stringify(wthShader.fehlt)') ?? '[]');
}
const doppelt = {};
for (const z of zeilen) if (/GL_|WebGL/.test(z)) { const k = z.replace(/0x\w+/g, '').slice(0, 160); doppelt[k] = (doppelt[k] ?? 0) + 1; }
for (const [k, n] of Object.entries(doppelt)) console.log(`${n}× ${k}`);
console.log(e ? `GRAFIK ${e.karte}\nSTEHT (Beginn:Dauer ms) ${e.lang.map(x => x.join(':')).join(' ') || 'nie über 300 ms'}\nSzenario ${e.szenario}: ${e.bericht}${e.spaet.length ? '\nZU SPÄT ' + e.spaet.join(' ') : ''}${e.fehlt.length ? '\nFEHLT ' + e.fehlt.join('\nFEHLT ') : ''}\nTEUER\n  ${e.teuer.join('\n  ')}` : 'SEITE ANTWORTET NICHT');
const ok = fertig && e && !zeilen.some(z => z.startsWith('FEHLER')) && e.lang.every(x => x[1] <= GRENZE);
console.log(ok ? 'OK' : 'FAIL');
p.kill();
s?.close();
process.exit(ok ? 0 : 1);
