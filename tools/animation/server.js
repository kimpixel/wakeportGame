// Animations-Katalog im Browser: node tools/animation/server.js  ->  http://localhost:8791
// Liefert nur die Ansicht, die Aufnahmen und die paar Spiel-Modelle, die sie braucht (nur dieser Rechner).
const http = require('http'), fs = require('fs'), path = require('path'), { spawn } = require('child_process');
const HERE = __dirname, ROOT = path.resolve(HERE, '../..'), OUT = path.join(HERE, 'aufnahmen'), PORT = 8791;
const DATEIEN = {
  '/': [path.join(HERE, 'katalog.html'), 'text/html; charset=utf-8'],
  '/haende': [path.join(HERE, 'haende.html'), 'text/html; charset=utf-8'],
  '/haende.json': [path.join(ROOT, 'assets/poses/haende.json'), 'application/json'],
  '/katalog.json': [path.join(HERE, 'katalog.json'), 'application/json'],
  ...Object.fromEntries(['characters/rider.glb', 'characters/helmet.glb', 'board/boot.glb'].map(f => ['/modelle/' + path.basename(f), [path.join(ROOT, 'assets', f), 'model/gltf-binary']])),
};
const zeit = f => fs.statSync(f, { throwIfNoEntry: false })?.mtimeMs || 0;
const aufnahmen = () => !fs.existsSync(OUT) ? {} : Object.fromEntries(fs.readdirSync(OUT).filter(f => f.endsWith('.json')).map(f => [f.slice(0, -5), zeit(path.join(OUT, f))]));
// Offene Seiten aktualisieren sich selbst: /live schickt den Stand aller Dateien beim Verbinden und bei jeder Änderung
const offen = new Set();
const stand = () => 'data: ' + JSON.stringify({ seite: Object.keys(DATEIEN).filter(k => !['/katalog.json', '/haende', '/haende.json'].includes(k)).map(k => zeit(DATEIEN[k][0])).join(), katalog: zeit(DATEIEN['/katalog.json'][0]), aufnahmen: aufnahmen() }) + '\n\n';
let warte;
const melden = () => { clearTimeout(warte); warte = setTimeout(() => { const s = stand(); for (const r of offen) r.write(s); }, 300); };
fs.mkdirSync(OUT, { recursive: true });
for (const d of new Set([HERE, OUT, ...Object.values(DATEIEN).map(x => path.dirname(x[0]))])) fs.watch(d, melden);
let laeuft = false;
http.createServer((q, r) => {
  const url = new URL(q.url, 'http://localhost'), json = (o, c = 200) => { r.writeHead(c, { 'content-type': 'application/json' }); r.end(JSON.stringify(o)); };
  if (!/^(localhost|127\.0\.0\.1)(:|$)/.test(q.headers.host || '')) return json({ fehler: 'nur lokal' }, 403);
  r.setHeader('cache-control', 'no-store');
  const pfad = decodeURIComponent(url.pathname);
  if (pfad === '/aufnahmen') return json(aufnahmen());
  if (pfad === '/live') {
    r.writeHead(200, { 'content-type': 'text/event-stream' });
    r.write('retry: 2000\n' + stand());
    offen.add(r);
    return q.on('close', () => offen.delete(r));
  }
  if (pfad === '/neu' && q.method === 'POST' && q.headers['x-katalog']) {     // eigene Kopfzeile: fremde Seiten können das nicht auslösen
    const id = url.searchParams.get('id') || '';
    if (!/^[\w-]+$/.test(id)) return json({ fehler: 'id' }, 400);
    if (laeuft) return json({ fehler: 'Es läuft schon eine Aufnahme.' }, 409);
    laeuft = true;
    const p = spawn(process.execPath, [path.join(HERE, 'aufnehmen.js'), id]);
    let log = '';
    p.stdout.on('data', d => log += d); p.stderr.on('data', d => log += d);
    return p.on('close', c => { laeuft = false; json({ ok: c === 0, log }); });
  }
  if (pfad === '/haende.json' && q.method === 'POST' && q.headers['x-katalog']) {     // Hand-Werkstatt speichert die Vorlagen
    let t = '';
    q.on('data', d => { t += d; if (t.length > 1e5) q.destroy(); });
    return q.on('end', () => {
      try {
        const d = JSON.parse(t), zahl = a => Array.isArray(a) && a.every(Number.isFinite);
        if (!Object.values(d.posen).every(p => Object.keys(d.finger).every(g => zahl(p[g])))) throw Error('unvollständig');
        // je Pose und Finger eine Zeile, damit Änderungen im Git lesbar bleiben
        fs.writeFileSync(DATEIEN[pfad][0], JSON.stringify(d, null, 2).replace(/\[[^\[\]{}]*\]/g, a => JSON.stringify(JSON.parse(a)).replace(/,/g, ', ')) + '\n');
        json({ ok: true });
      } catch (e) { json({ fehler: e.message }, 400); }
    });
  }
  const m = pfad.match(/^\/aufnahmen\/([\w-]+(?:@[\w-]+)?)\.json$/);
  const d = m ? [path.join(OUT, m[1] + '.json'), 'application/json'] : DATEIEN[pfad];
  if (!d || !fs.existsSync(d[0])) return json({ fehler: 'nicht da' }, 404);
  r.writeHead(200, { 'content-type': d[1] });
  fs.createReadStream(d[0]).pipe(r);
}).listen(PORT, '127.0.0.1', () => console.log('Animations-Katalog: http://localhost:' + PORT));
