// Webseite lokal ansehen: node tools/website/server.mjs [PORT]  ->  http://localhost:8099
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {webVideos} from '../playback/ablage.mjs';

const wurzel = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../website'), port = +(process.argv[2] ?? 8099);
const ART = {html: 'text/html; charset=utf-8', js: 'text/javascript', css: 'text/css', json: 'application/json', svg: 'image/svg+xml', webp: 'image/webp', jpg: 'image/jpeg', png: 'image/png', mp4: 'video/mp4', woff2: 'font/woff2', glb: 'model/gltf-binary'};
// Eine Datei, die gerade neu geschrieben wird, darf den Server nicht beenden
const schicke = (strom, a) => strom.on('error', () => a.destroy()).pipe(a);
http.createServer((q, a) => {
  let f = path.join(wurzel, decodeURIComponent(new URL(q.url, 'http://x').pathname));
  if (!f.startsWith(wurzel)) return a.writeHead(403).end();
  const v = /^parks[\\/]([\w-]+)[\\/]video[\\/]([\w.-]+)$/.exec(path.relative(wurzel, f));       // Videos zuerst aus der gemeinsamen Ablage
  if (v) { const g = path.join(webVideos(path.dirname(wurzel), v[1]), v[2]); if (fs.existsSync(g)) f = g; }
  if (fs.existsSync(f) && fs.statSync(f).isDirectory()) f = path.join(f, 'index.html');
  if (!fs.existsSync(f)) return a.writeHead(404).end('fehlt');
  const n = fs.statSync(f).size, kopf = {'Content-Type': ART[path.extname(f).slice(1)] ?? 'application/octet-stream', 'Cache-Control': 'no-cache', 'Accept-Ranges': 'bytes'};
  const m = /bytes=(\d+)-(\d*)/.exec(q.headers.range ?? '');       // Videos holt der Browser stückweise
  if (m) {
    const von = +m[1], bis = m[2] ? Math.min(+m[2], n - 1) : n - 1;
    if (von > bis) return a.writeHead(416, {'Content-Range': `bytes */${n}`}).end();
    a.writeHead(206, {...kopf, 'Content-Range': `bytes ${von}-${bis}/${n}`, 'Content-Length': bis - von + 1});
    return schicke(fs.createReadStream(f, {start: von, end: bis}), a);
  }
  a.writeHead(200, {...kopf, 'Content-Length': n});
  schicke(fs.createReadStream(f), a);
}).listen(port, '127.0.0.1', () => console.log(`http://localhost:${port}`));
