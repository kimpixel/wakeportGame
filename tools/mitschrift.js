// Schreibt die Ausgabe von Testläufen, Importen, Katalog-Aufnahmen und Video-Renderings mit, damit der Leitstand (tools/leitstand, Reiter „Läuft“)
// sie live und nach dem Ende zeigen kann, egal welche Session sie gestartet hat. Ablage für alle Checkouts: build/leitstand/daten/laeufe im
// Haupt-Checkout, je Lauf ID.json (Stand) und ID.log (Ausgabe). Ohne eingerichteten Leitstand passiert nichts.
//   const m = beginne({ programm, args, ordner });  m.wartet();  m.laeuft(pid);  m.schreib(daten);  m.ende(code);
// datei: schreibt das Programm selbst in eine Datei, zeigt der Leitstand diese und behält am Ende eine Kopie.
// Bilder und Videos des Laufs (aus Argumenten und Ausgabe erkannt) kommen mit in den Stand; von Bildern bleibt eine Kopie (ID-N.png), weil dieselbe
// Datei beim nächsten Versuch meist überschrieben wird.
const fs = require('fs'), path = require('path');
const BEHALTEN = 100, STUNDEN = 24, MAX = 20e6, KOPIE = 15e6, MEDIEN = 12;
const ENDUNG = 'png|jpe?g|webp|gif|avi|mp4|webm|mov', MEDIUM = new RegExp(`\\.(${ENDUNG})$`, 'i'), VIDEO = /\.(avi|mp4|webm|mov)$/i;
// nur ganze Pfade mit Laufwerk, res:// und user:// nicht
const IM_TEXT = new RegExp(`(?<![A-Za-z])[A-Za-z]:[\\\\/][^"'<>|*?:\\r\\n]+?\\.(?:${ENDUNG})(?![A-Za-z0-9])`, 'gi');

const ABLAGE = (() => {
  for (let d = path.resolve(__dirname, '..'); ; d = path.dirname(d)) {
    if (fs.existsSync(path.join(d, 'build', 'leitstand', 'daten'))) return path.join(d, 'build', 'leitstand', 'daten', 'laeufe');
    if (d === path.dirname(d)) return '';
  }
})();
let nummer = 0;

function loesche(basis) {
  for (const f of fs.readdirSync(ABLAGE)) if (f.startsWith(path.basename(basis) + '.') || f.startsWith(path.basename(basis) + '-')) fs.rmSync(path.join(ABLAGE, f), { force: true });
}

// Was ein Lauf laut Argumenten bekommt (Eingang) und schreibt (Ergebnis)
function ausArgumenten(args) {
  const r = new Map();          // Pfad -> darf schon vorher da sein
  args.forEach((a, i) => {
    if (a.startsWith('--musik')) return;
    const ergebnis = a.startsWith('--shot=') || args[i - 1] === '--write-movie';
    for (const t of a.replace(/^--[\w-]+=/, '').split(/[,|]/)) if (MEDIUM.test(t)) r.set(t, !ergebnis);
    // packen.py bekommt sein Ziel ohne Endung
    if (/packen\.py$/.test(args[i - 3] || '') && args[i - 2] === '--') r.set(a + '.mp4', false);
  });
  return r;
}

function raeumeAuf() {
  const da = fs.readdirSync(ABLAGE).filter(f => f.endsWith('.json')).sort().reverse();       // der Name beginnt mit der Startzeit
  da.forEach((f, i) => {
    const p = path.join(ABLAGE, f);
    try {
      const alt = Date.now() - fs.statSync(p).mtimeMs > STUNDEN * 3600e3;
      if (!alt && (i < BEHALTEN || !JSON.parse(fs.readFileSync(p, 'utf8')).ende)) return;
      loesche(path.join(ABLAGE, f.slice(0, -5)));
    } catch { /* räumt gerade ein anderer Lauf auf oder der Leitstand liest noch */ }
  });
}

function beginne({ programm, args, ordner, datei }) {
  const nichts = () => {}, leer = { wartet: nichts, laeuft: nichts, schreib: nichts, ende: nichts, verwirf: nichts };
  if (!ABLAGE) return leer;
  const id = `${Date.now()}-${process.pid}-${nummer++}`, basis = path.join(ABLAGE, id), log = basis + '.log';
  const stand = {
    programm: path.basename(programm), befehl: args.map(a => /\s/.test(a) ? `"${a}"` : a).join(' '), ordner, log: datei || log, node: process.pid, pid: 0, medien: [],
    von: process.env.CLAUDECODE ? 'Claude' : '', wartet: false, beginn: Date.now(), start: 0, ende: 0, code: null,
  };
  let fd, menge = 0, rest = '', geprueft = 0;
  const namen = ausArgumenten(args), reihe = (args.find(a => a.startsWith('--bilder=')) || '').slice(9).split(',')[0];
  const suche = text => { for (const [t] of text.matchAll(IM_TEXT)) if (namen.size < 300 && !namen.has(t)) { namen.set(t, false); geprueft = 0; } };
  // Was davon gibt es? Ergebnisse zählen erst, wenn dieser Lauf sie geschrieben hat
  const sieh = () => {
    geprueft = Date.now();
    const neu = new Map(), dazu = (p, alt, mehr) => {
      try {
        const s = fs.statSync(p), eingang = s.mtimeMs < stand.start - 1000;
        if (s.isFile() && s.size && (alt || !eingang)) neu.set(path.normalize(p).toLowerCase(), { datei: path.normalize(p), kopie: '', video: VIDEO.test(p), eingang, groesse: s.size, zeit: Math.round(s.mtimeMs), anzahl: 1, ...mehr });
      } catch { /* (noch) nicht da */ }
    };
    for (const [p, alt] of namen) dazu(path.resolve(ordner, p), alt);
    if (reihe) try {            // Film als Einzelbilder: das vorletzte, am letzten wird vielleicht noch geschrieben
      const b = fs.readdirSync(reihe).filter(f => /\.(jpg|png)$/.test(f)).sort();
      if (b.length > 1) dazu(path.join(reihe, b[b.length - 2]), false, { anzahl: b.length });
    } catch { /* noch kein Ordner */ }
    const medien = [...neu.values()].sort((a, b) => a.eingang - b.eingang || b.zeit - a.zeit).slice(0, MEDIEN);
    if (JSON.stringify(medien) === JSON.stringify(stand.medien)) return false;
    stand.medien = medien;
    return true;
  };
  // erst daneben schreiben, dann umbenennen: der Leitstand soll nie eine halbe Datei lesen. Mitschreiben darf einen Test nie stören
  const merke = () => { try { fs.writeFileSync(basis + '.neu', JSON.stringify(stand)); fs.renameSync(basis + '.neu', basis + '.json'); } catch { /* dann ohne */ } };
  try { fs.mkdirSync(ABLAGE, { recursive: true }); raeumeAuf(); fd = fs.openSync(log, 'w'); } catch { return leer; }
  merke();
  const zu = () => { if (fd !== undefined) try { fs.closeSync(fd); } catch { /* schon zu */ } fd = undefined; };
  return {
    wartet() { stand.wartet = true; merke(); },
    laeuft(pid) { stand.wartet = false; stand.pid = pid || 0; stand.start = Date.now(); merke(); },
    schreib(d) {
      const t = rest + d;
      suche(t);
      rest = t.slice(-400);
      if (Date.now() - geprueft > 3000 && sieh()) merke();
      if (fd === undefined || menge > MAX) return;
      try { menge += fs.writeSync(fd, d); if (menge > MAX) fs.writeSync(fd, '\n… Rest nicht mitgeschrieben\n'); } catch { zu(); }
    },
    ende(code) {
      zu();
      if (datei) try { fs.copyFileSync(datei, log); stand.log = log; } catch { /* nichts geschrieben */ }
      if (datei) try { suche(fs.readFileSync(log, 'utf8')); } catch { /* keine Ausgabe */ }
      sieh();
      stand.medien.forEach((m, i) => {
        if (m.video || m.eingang || m.groesse > KOPIE) return;
        const k = `${basis}-${i}${path.extname(m.datei).toLowerCase()}`;
        try { fs.copyFileSync(m.datei, k); m.kopie = k; } catch { /* schon wieder weg */ }
      });
      stand.wartet = false; stand.ende = Date.now(); stand.code = code ?? null; merke();
    },
    verwirf() { zu(); loesche(basis); },
  };
}

module.exports = { beginne };
