// tools/website/film.json lesen und einzelne Szenen darin ändern. Alles andere in der Datei bleibt Zeichen für Zeichen stehen
// (die Datei ist von Hand gepflegt: je Szene eine Zeile, dazu Kommentare als "_…").
import fs from 'node:fs';
import path from 'node:path';
import {isDeepStrictEqual} from 'node:util';

export const DATEI = 'tools/website/film.json';
export const lies = root => fs.readFileSync(path.join(root, DATEI), 'utf8');

// Stellen der Szenen einer Liste im Text: [{von, bis, szene}]
function stellen(text, liste) {
  const m = new RegExp(`"${liste}"\\s*:\\s*\\[`).exec(text), out = [];
  if (!m) return {out, ende: -1};
  let i = m.index + m[0].length, tiefe = 0, von = -1, str = false;
  for (; i < text.length; i++) {
    const c = text[i];
    if (str) { if (c === '\\') i++; else if (c === '"') str = false; continue; }
    if (c === '"') str = true;
    else if (c === '{' || c === '[') { if (tiefe++ === 0) von = i; }
    else if (c === '}' || (c === ']' && tiefe > 0)) { if (--tiefe === 0) out.push({von, bis: i + 1, szene: JSON.parse(text.slice(von, i + 1))}); }
    else if (c === ']') break;
  }
  return {out, ende: i};
}

// Listen, aus denen film.mjs dreht. "kurven" sind nur Ersatz-Einträge mit denselben ids und bleiben außen vor
export const szenen = text => ['szenen', 'drehplan'].flatMap(liste => stellen(text, liste).out.map(x => ({...x, liste})));

const zeile = o => JSON.stringify(o);
export function schreib(s) {
  if (!s.teile) return zeile(s);
  const {teile, ...rest} = s;
  return zeile(rest).slice(0, -1) + ',"teile":[\n      ' + teile.map(zeile).join(',\n      ') + '\n    ]}';
}

// Szene mit dieser id ersetzen (neu = null: löschen); gibt es sie nicht, kommt sie ans Ende von "szenen"
export function setze(text, id, neu) {
  const alle = szenen(text), hier = alle.find(x => x.szene.id === id);
  let out;
  if (hier && neu) out = text.slice(0, hier.von) + schreib(neu) + text.slice(hier.bis);
  else if (hier) {
    let {von, bis} = hier;
    const nach = /^\s*,/.exec(text.slice(bis));
    if (nach) { bis += nach[0].length; bis += /^\s*/.exec(text.slice(bis))[0].length; }
    else von = text.slice(0, von).replace(/,?\s*$/, '').length;
    out = text.slice(0, von) + text.slice(bis);
  } else if (neu) {
    const {out: da, ende} = stellen(text, 'szenen');
    const ab = da.length ? da.at(-1).bis : ende;
    out = text.slice(0, ab) + (da.length ? ',' : '') + '\n    ' + schreib(neu) + text.slice(ab);
  } else return text;
  // Gegenprobe: nur diese eine Szene darf anders sein
  const vorher = szenen(text).map(x => x.szene).filter(s => s.id !== id), nachher = szenen(out).map(x => x.szene);
  JSON.parse(out);
  if (!isDeepStrictEqual(vorher, nachher.filter(s => s.id !== id)) || !isDeepStrictEqual(nachher.find(s => s.id === id), neu ? JSON.parse(JSON.stringify(neu)) : undefined))
    throw Error('film.json: Änderung würde andere Szenen treffen');
  return out;
}
// Datei am Stück austauschen: wer sie gerade liest, sieht nie eine halbe
export function speicher(root, text) {
  const f = path.join(root, DATEI);
  fs.writeFileSync(f + '.tmp', text);
  fs.renameSync(f + '.tmp', f);
}

export const teile = s => s.teile ?? [{clip: s.clip, von: s.von, dauer: s.dauer, zeitlupe: s.zeitlupe}];
export const ziele = s => s.ziel ?? ['web'];
export const clipsVon = s => teile(s).map(t => t.clip).filter(Boolean).map(c => path.basename(c, '.json'));
