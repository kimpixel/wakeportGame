// Start der Web-Version messen: node tools/web/messen.mjs [--warm] [--ohne-liste] [--max=SEK] [--bild=PFAD.png] [--url=http://…] [--klick=X,Y[,SEK]]
// --ohne-liste: ohne shader.json, also so, wie Godot es von sich aus macht (Vergleich; steht minutenlang, --max=250)
// --args="--scenario=regen …": Test-Argumente für das Spiel (main.gd)
// --klick: danach auf der Startseite klicken und SEK weiter messen (Spiel starten 277,521; Strand erkunden 627,521)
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
const p = spawn(browser(), ['--headless=new', '--use-angle=d3d11', '--ignore-gpu-blocklist', '--enable-gpu', '--mute-audio', '--no-first-run', '--window-size=1280,720',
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
  if (m.method === 'Runtime.exceptionThrown') zeilen.push('FEHLER ' + JSON.stringify(m.params.exceptionDetails.exception?.description ?? m.params.exceptionDetails.exception ?? m.params.exceptionDetails.text));
};
const ruf = (method, params = {}) => new Promise(ok => { wartet.set(++nr, ok); ws.send(JSON.stringify({id: nr, method, params})); });
const js = async t => (await ruf('Runtime.evaluate', {expression: t, returnByValue: true}))?.result?.value;
const pause = ms => new Promise(r => setTimeout(r, ms));

await ruf('Runtime.enable');
await ruf('Page.enable');
if (process.argv.includes('--ohne-liste')) {
  await ruf('Network.enable');
  await ruf('Network.setBlockedURLs', {urls: ['*shader.json*']});
}
await ruf('Page.addScriptToEvaluateOnNewDocument', {source: `
  window.__lang = [];
  new PerformanceObserver(l => l.getEntries().forEach(e => e.duration > 300 && __lang.push([Math.round(e.startTime), Math.round(e.duration)]))).observe({type: 'longtask', buffered: true});
  let war = '';
  setInterval(() => {
    const t = document.getElementById('laden') ? document.getElementById('text')?.textContent.replace(/ \\(.*/, '') : 'SPIEL';
    const z = t + (window.wthShader && wthShader.gesamt ? ' · Shader offen ' + Math.ceil(wthShader.offen / 25) * 25 + '/' + wthShader.gesamt : '');
    if (z !== war) console.log('STAND ' + (performance.now() / 1000).toFixed(1) + ' s ' + (document.getElementById('zahl')?.textContent ?? '') + ' ' + (war = z));
  }, 250);`});
const t0 = Date.now();
await ruf('Page.navigate', {url});
let fertig = false;
while (!fertig && Date.now() - t0 < MAX * 1000) {
  await pause(1000);
  fertig = await Promise.race([js(`!!document.body && !document.getElementById('laden') && !!window.wthLaden`), pause(3000)]) === true;
}
if (fertig) await pause(6000);                       // danach darf auch nichts mehr haken
const klick = wert('klick')?.split(',').map(Number);
if (fertig && klick) {
  zeilen.push(`STAND ${(await js('performance.now()') / 1000).toFixed(1)} s KLICK`);
  for (const type of ['mouseMoved', 'mousePressed', 'mouseReleased']) {
    await ruf('Input.dispatchMouseEvent', {type, x: klick[0], y: klick[1], button: type === 'mouseMoved' ? 'none' : 'left', clickCount: 1});
    await pause(150);
  }
  await pause((klick[2] ?? 15) * 1000);
}
const e = await Promise.race([js(`({lang: __lang, bericht: wthShader.bericht(), szenario: wthShader.gewaehlt(), spaet: wthShader.spaet.map(e => '#' + e.v + '|' + e.f), teuer: wthShader.teuer(25), fehlt: wthShader.fehlt.map(f => Math.round(f.ab) + ' ms ' + f.grund + ' ' + f.q.map(t => t.length + ' ' + [...new Set(t.match(/\\bm_\\w+|#define \\w+/g))].slice(0, 30).join(' ')).join(' | ')),
  karte: (c => c.getParameter(c.getExtension('WEBGL_debug_renderer_info').UNMASKED_RENDERER_WEBGL))(document.createElement('canvas').getContext('webgl2'))})`), pause(15000)]);
if (fertig && wert('bild')) fs.writeFileSync(wert('bild'), Buffer.from((await ruf('Page.captureScreenshot', {format: 'png'})).data, 'base64'));
for (const z of zeilen) if (/^(STAND|LADEN|SHADER|FEHLER|STRAND|SCRIPT ERROR|.*ERROR:|.*(link|sampler|texture units))/.test(z)) console.log(z.split('\n')[0].slice(0, 600));
const doppelt = {};
for (const z of zeilen) if (/GL_|WebGL/.test(z)) { const k = z.replace(/0x\w+/g, '').slice(0, 160); doppelt[k] = (doppelt[k] ?? 0) + 1; }
for (const [k, n] of Object.entries(doppelt)) console.log(`${n}× ${k}`);
console.log(e ? `GRAFIK ${e.karte}\nSTEHT (Beginn:Dauer ms) ${e.lang.map(x => x.join(':')).join(' ') || 'nie über 300 ms'}\nSzenario ${e.szenario}: ${e.bericht}${e.spaet.length ? '\nZU SPÄT ' + e.spaet.join(' ') : ''}${e.fehlt.length ? '\nFEHLT ' + e.fehlt.join('\nFEHLT ') : ''}\nTEUER\n  ${e.teuer.join('\n  ')}` : 'SEITE ANTWORTET NICHT');
const ok = fertig && e && !zeilen.some(z => z.startsWith('FEHLER')) && e.lang.every(x => x[1] <= GRENZE);
console.log(ok ? 'OK' : 'FAIL');
p.kill();
s?.close();
process.exit(ok ? 0 : 1);
