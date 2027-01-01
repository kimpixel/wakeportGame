// Web-Version lokal ansehen: node tools/web/server.mjs  ->  http://localhost:8793 (läuft im Leitstand: node tools/leitstand/server.js web-version)
// Zeigt build/web, gebaut mit node tools/web/bauen.mjs (beim Start von selbst, wenn noch nichts da ist).
//   http://localhost:8793/?kalt   wie beim allerersten Besuch: der Browser kennt keinen Shader (Messung)
// Auch von aufnahme.mjs und messen.mjs benutzt (starte, browser).
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const TYP = {'.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.json': 'application/json', '.wasm': 'application/wasm', '.png': 'image/png', '.txt': 'text/plain; charset=utf-8'};

// web: Ordner; port 0 = irgendein freier; post(name, text): was die Seite zurückschickt (Aufnahme)
export function starte(web, port, post) {
  return new Promise((ok, fehler) => {
    const s = http.createServer((q, a) => {
      const name = decodeURIComponent(new URL(q.url, 'http://x').pathname).replace(/^\/$/, '/index.html');
      if (q.method === 'POST' && post) {
        const teile = [];
        q.on('data', d => teile.push(d)).on('end', () => { a.end(); post(name.slice(1), Buffer.concat(teile).toString('utf8')); });
        return;
      }
      const f = path.join(web, path.normalize(name)), st = f.startsWith(web) && fs.statSync(f, {throwIfNoEntry: false});
      if (!st || !st.isFile()) { a.writeHead(404); return a.end(); }
      a.writeHead(200, {'content-length': st.size, 'cache-control': 'no-store', 'content-type': TYP[path.extname(f)] ?? 'application/octet-stream'});
      fs.createReadStream(f).pipe(a);
    });
    s.on('error', fehler);
    s.listen(port, 'localhost', () => ok(s));
  });
}

// Chrome oder Edge für aufnahme.mjs und messen.mjs
export function browser() {
  const b = [process.env.CHROME, '/usr/bin/google-chrome', '/usr/bin/chromium', 'C:/Program Files/Google/Chrome/Application/chrome.exe',
    'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe', '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'].find(f => f && fs.existsSync(f));
  if (!b) { console.error('Weder Chrome noch Edge gefunden (Pfad in CHROME angeben)'); process.exit(1); }
  return b;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const web = path.join(ROOT, 'build/web');
  if (!fs.existsSync(path.join(web, 'index.html'))) await import('./bauen.mjs');
  await starte(web, 8793);
  console.log('Web-Version: http://localhost:8793');
}
