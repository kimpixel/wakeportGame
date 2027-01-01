// Tonspur für Videos und Vorschauen: das Spiel rechnet den Ton nur im Movie Maker passend zu den Bildern mit, und der schreibt ihn ins AVI.
// Auch Läufe, deren Bilder film.gd selbst speichert (--bilder, --vorschau), laufen darum mit --write-movie; vom AVI zählt dort nur der Ton.
// Ein eigener Lauf für den Ton ginge nicht: Blitze, Gäste usw. fallen jedes Mal etwas anders, der Donner käme zur falschen Zeit.
import fs from 'node:fs';
import path from 'node:path';

export const MUSIK = 'assets/music';
// Spiel-Argumente, damit im AVI Ton ist. music_src=0: eigene Titel gehören nicht in ein Video, und in einem Lauf mit Argumenten gibt es sie nicht
export const HOERBAR = ['--mit-ton', '--set=music_src=0'];
// Aufnahme mit ausgeschalteten Geräuschen: im Video sollen sie trotzdem da sein (dafür gibt es dort einen eigenen Schalter)
export const laut = clip => (clip?.args ?? []).filter(a => /^--set=vol_(fx|cheer|planes)=0$/.test(a)).map(a => a.slice(0, -1) + '1');
// "FILM TON VERSATZ TITEL" aus der Ausgabe: Bilder vor der Filmzeit 0 in s, Musik des Spiels
export function gemeldet(text) {
  const m = /^FILM TON (-?[\d.]+) ?(.*?)\r?$/m.exec(text);
  return {versatz: m ? +m[1] : 0, musik: m?.[2] ?? ''};
}
export const titel = root => fs.existsSync(path.join(root, MUSIK)) ? fs.readdirSync(path.join(root, MUSIK)).filter(f => /\.(mp3|ogg|wav)$/i.test(f)).sort() : [];

// Ton aus einem AVI des Movie Makers als WAV (16 Bit). Gibt die Länge in s zurück, 0 = kein Ton
export function wav(avi, ziel) {
  const f = fs.openSync(avi), ende = fs.fstatSync(f).size, k = Buffer.alloc(12);
  let rate = 0, kan = 0, bit = 0, art = '', menge = 0;
  const out = fs.openSync(ziel, 'w');
  fs.writeSync(out, Buffer.alloc(44));
  for (let o = 0; o + 8 <= ende;) {
    fs.readSync(f, k, 0, 12, o);
    const id = k.toString('latin1', 0, 4), n = k.readUInt32LE(4);
    if (id === 'RIFF' || id === 'LIST') { o += 12; continue; }          // hinein
    if (id === 'strh') { const b = Buffer.alloc(4); fs.readSync(f, b, 0, 4, o + 8); art = b.toString('latin1'); }
    if (id === 'strf' && art === 'auds') { const b = Buffer.alloc(16); fs.readSync(f, b, 0, 16, o + 8); kan = b.readUInt16LE(2); rate = b.readUInt32LE(4); bit = b.readUInt16LE(14); }
    if (/^\d\dwb$/.test(id) && n) {
      const b = Buffer.alloc(n), je = bit / 8 * kan;
      fs.readSync(f, b, 0, n, o + 8);
      const z = Math.floor(n / je), w = Buffer.alloc(z * 4);            // immer Stereo: die ersten beiden Kanäle
      for (let i = 0; i < z; i++) for (let c = 0; c < 2; c++) w.writeInt16LE(b.readInt16LE(i * je + Math.min(c, kan - 1) * bit / 8 + bit / 8 - 2), i * 4 + c * 2);
      fs.writeSync(out, w);
      menge += w.length;
    }
    o += 8 + n + n % 2;
  }
  const h = Buffer.alloc(44);
  h.write('RIFF'); h.writeUInt32LE(36 + menge, 4); h.write('WAVEfmt ', 8); h.writeUInt32LE(16, 16); h.writeUInt16LE(1, 20); h.writeUInt16LE(2, 22);
  h.writeUInt32LE(rate, 24); h.writeUInt32LE(rate * 4, 28); h.writeUInt16LE(4, 32); h.writeUInt16LE(16, 34); h.write('data', 36); h.writeUInt32LE(menge, 40);
  fs.writeSync(out, h, 0, 44, 0);
  fs.closeSync(out);
  fs.closeSync(f);
  return rate ? menge / 4 / rate : 0;
}
