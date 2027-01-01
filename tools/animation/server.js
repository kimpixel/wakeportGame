// Animations-Katalog im Browser: node tools/animation/server.js  ->  http://localhost:8791
// Ein Server für alle Checkouts: /w/NAME/ zeigt Katalog, Seite, Modelle und Hand-Vorlagen aus diesem Worktree (Ordnername, Haupt-Checkout = main),
// die Aufnahmen liegen für alle an einem Ort (orte.js). Ohne /w/… geht es zum Checkout, aus dem der Server läuft.
// Liefert nur die Ansicht, die Aufnahmen und die paar Spiel-Modelle, die sie braucht (nur dieser Rechner).
const http = require('http'), fs = require('fs'), path = require('path'), { spawn } = require('child_process');
const orte = require('./orte.js'), PORT = +process.env.KATALOG_PORT || 8791;      // anderer Port nur zum Testen neben dem laufenden
const SEITEN = { '/': 'katalog.html', '/haende': 'haende.html' };
// Ältere Checkouts haben noch eine Seite ohne Checkout-Auswahl: dann die aus diesem hier
const hatAuswahl = f => { try { return fs.readFileSync(f, 'utf8').includes('id="von"'); } catch { return false; } };
const dateien = c => {
  const hier = path.join(c.ordner, 'tools/animation');
  return {
    ...Object.fromEntries(Object.entries(SEITEN).map(([k, f]) => [k, [path.join(f === 'katalog.html' && !hatAuswahl(path.join(hier, f)) ? __dirname : hier, f), 'text/html; charset=utf-8']])),
    '/haende.json': [path.join(c.ordner, 'assets/poses/haende.json'), 'application/json'],
    '/katalog.json': [path.join(hier, 'katalog.json'), 'application/json'],
    ...Object.fromEntries(['characters/rider.glb', 'characters/helmet.glb', 'board/boot.glb'].map(f => ['/modelle/' + path.basename(f), [path.join(c.ordner, 'assets', f), 'model/gltf-binary']])),
  };
};
const zeit = f => fs.statSync(f, { throwIfNoEntry: false })?.mtimeMs || 0;
const aufnahmen = c => Object.fromEntries(Object.entries(orte.dateien(c)).map(([k, f]) => [k, zeit(f)]));

let liste = [];
const finde = name => (liste.find(c => c.name === name) || (liste = orte.checkouts()).find(c => c.name === name));
// Die Seiten rufen alles ohne /w/NAME ab; der Checkout steht dann in der Adresse der Seite (Referer)
const praefix = p => (p.match(/^\/w\/([^/]+)(\/.*)$/) || []).slice(1);

// Offene Seiten aktualisieren sich selbst: /live schickt den Stand aller Dateien beim Verbinden und bei jeder Änderung
const offen = new Map();
const stand = c => {
  const d = dateien(c);
  return 'data: ' + JSON.stringify({ seite: Object.keys(d).filter(k => !['/katalog.json', '/haende', '/haende.json'].includes(k)).map(k => zeit(d[k][0])).join(), katalog: zeit(d['/katalog.json'][0]), aufnahmen: aufnahmen(c) }) + '\n\n';
};
let warte;
const melden = () => { clearTimeout(warte); warte = setTimeout(() => { for (const [r, c] of offen) r.write(stand(c)); }, 300); };
fs.mkdirSync(orte.BASIS, { recursive: true });
fs.watch(orte.BASIS, { recursive: true }, melden);
// Ordner eines Checkouts nur beobachten, solange eine Seite von ihm offen ist: sonst ließe er sich unter Windows nicht löschen
const beobachter = new Map();
function beobachte(c) {
  if (beobachter.has(c.name)) return;
  const ordner = new Set([path.join(c.ordner, orte.UNTER), ...Object.values(dateien(c)).map(x => path.dirname(x[0]))]);
  beobachter.set(c.name, [...ordner].filter(d => fs.existsSync(d)).map(d => fs.watch(d, melden).on('error', () => {})));
}
function vergiss(c) {
  if ([...offen.values()].some(x => x.name === c.name)) return;
  for (const w of beobachter.get(c.name) || []) w.close();
  beobachter.delete(c.name);
}

let laeuft = false;
http.createServer((q, r) => {
  const url = new URL(q.url, 'http://localhost'), json = (o, c = 200) => { r.writeHead(c, { 'content-type': 'application/json' }); r.end(JSON.stringify(o)); };
  if (!/^(localhost|127\.0\.0\.1)(:|$)/.test(q.headers.host || '')) return json({ fehler: 'nur lokal' }, 403);
  r.setHeader('cache-control', 'no-store');
  let pfad, von, direkt;
  try {
    const ganz = decodeURIComponent(url.pathname), teile = praefix(ganz);
    direkt = teile[0];
    pfad = teile[1] ?? ganz;
    von = direkt ?? (q.headers.referer ? praefix(decodeURIComponent(new URL(q.headers.referer).pathname))[0] : undefined) ?? orte.HIER.name;
  } catch { return json({ fehler: 'Adresse' }, 400); }
  const c = finde(von);
  if (!c) return json({ fehler: 'Checkout gibt es nicht: ' + von }, 404);
  if (SEITEN[pfad] && direkt === undefined) { r.writeHead(302, { location: '/w/' + encodeURIComponent(c.name) + pfad }); return r.end(); }
  const DATEIEN = dateien(c);
  if (pfad === '/checkouts') {       // alle: aus jedem Branch lässt sich aufnehmen
    liste = orte.checkouts();
    return json(liste.filter(x => fs.existsSync(path.join(x.ordner, 'tools/animation/katalog.json')))
      .map(x => ({ name: x.name, branch: x.branch, hier: x.name === c.name })));
  }
  if (pfad === '/aufnahmen') return json(aufnahmen(c));
  if (pfad === '/live') {
    beobachte(c);
    r.writeHead(200, { 'content-type': 'text/event-stream' });
    r.write('retry: 2000\n' + stand(c));
    offen.set(r, c);
    return q.on('close', () => { offen.delete(r); vergiss(c); });
  }
  if (pfad === '/neu' && q.method === 'POST' && q.headers['x-katalog']) {     // eigene Kopfzeile: fremde Seiten können das nicht auslösen
    const id = url.searchParams.get('id') || '';
    if (!/^[\w-]+$/.test(id)) return json({ fehler: 'id' }, 400);
    if (laeuft) return json({ fehler: 'Es läuft schon eine Aufnahme.' }, 409);
    laeuft = true;
    const p = spawn(process.execPath, [path.join(c.ordner, 'tools/animation/aufnehmen.js'), id], { windowsHide: true });
    let log = '';
    p.stdout.on('data', d => log += d); p.stderr.on('data', d => log += d);
    return p.on('close', k => { laeuft = false; json({ ok: k === 0, log }); });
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
  const ko = pfad.match(/^\/korrekturen\/([\w-]+)\.json$/);      // im Katalog verstellte Haltungen: für alle Branches an einem Ort, wie die Aufnahmen
  if (ko && q.method === 'POST' && q.headers['x-katalog']) {
    const teile = [];
    let n = 0;
    q.on('data', d => { n += d.length; if (n > 5e7) q.destroy(); else teile.push(d); });
    return q.on('end', () => {
      try { orte.korrekturAblegen(ko[1], JSON.parse(Buffer.concat(teile).toString('utf8'))); json({ ok: true }); } catch (e) { json({ fehler: e.message }, 400); }
    });
  }
  if (ko) {
    const f = orte.korrektur(ko[1]);
    if (!fs.existsSync(f)) return json({ liste: [] });
    r.writeHead(200, { 'content-type': 'application/json' });
    return fs.createReadStream(f).pipe(r);
  }
  const m = pfad.match(/^\/aufnahmen\/([\w-]+(?:@[\w-]+)?)\.json$/);
  const d = m ? [orte.dateien(c)[m[1]], 'application/json'] : DATEIEN[pfad];
  if (!d?.[0] || !fs.existsSync(d[0])) return json({ fehler: 'nicht da' }, 404);
  r.writeHead(200, { 'content-type': d[1] });
  fs.createReadStream(d[0]).on('error', () => r.destroy()).pipe(r);
}).listen(PORT, '127.0.0.1', () => console.log('Animations-Katalog: http://localhost:' + PORT));
