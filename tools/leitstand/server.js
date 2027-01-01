// Lokalen Server über den Leitstand starten, statt ihn in der eigenen Claude-Session laufen zu lassen (dort endet er mit ihr):
//   node tools/leitstand/server.js animations-katalog            startet ihn aus diesem Checkout, falls er nicht schon läuft, und nennt die Adresse
//   node tools/leitstand/server.js webseite --wechseln           läuft er schon aus einem anderen Checkout: dort beenden und von hier starten
//   node tools/leitstand/server.js                               zeigt alle Server
//   node tools/leitstand/server.js animations-katalog --stoppen
// Namen = Einträge in .claude/launch.json. Die Adresse danach mit preview_start {url} öffnen, nicht mit {name}.
// Läuft der Leitstand nicht, wird er gestartet (nur Symbol im Infobereich). Exit-Code 2 = läuft aus einem anderen Checkout.
const net = require('net'), fs = require('fs'), path = require('path'), { execFileSync, spawn } = require('child_process');
const args = process.argv.slice(2), name = args.find(a => !a.startsWith('--')) || '';
const ROOT = path.resolve(__dirname, '../..');
const bitte = { tu: !name ? 'liste' : args.includes('--stoppen') ? 'stoppen' : 'starten', name, ordner: ROOT, wechseln: args.includes('--wechseln') };

const frage = () => new Promise((ok, nein) => {
  let t = '';
  const c = net.connect('\\\\.\\pipe\\wakeport-leitstand', () => c.write(JSON.stringify(bitte) + '\n'));
  c.setEncoding('utf8').on('data', d => t += d).on('error', nein).on('end', () => { try { ok(JSON.parse(t)); } catch { nein(new Error('Antwort unvollständig')); } });
});
const schlaf = ms => new Promise(r => setTimeout(r, ms));

(async () => {
  let gestartet = false;
  for (let i = 0; ; i++) {
    try {
      const a = await frage();
      console.log(a.text);
      process.exitCode = a.code;
      return;
    } catch (e) {
      if (e.code !== 'ENOENT' && e.code !== 'EBUSY') throw e;
      if (e.code === 'ENOENT' && !gestartet) {
        const haupt = path.dirname(execFileSync('git', ['-C', ROOT, 'rev-parse', '--path-format=absolute', '--git-common-dir'], { encoding: 'utf8', windowsHide: true }).trim());
        const link = path.join(haupt, 'build', 'leitstand', 'Leitstand leise.lnk');
        if (!fs.existsSync(link)) throw new Error('Leitstand ist nicht eingerichtet: tools\\leitstand\\bauen.ps1');
        // über den Explorer, damit er nicht zu dieser Session gehört
        spawn('explorer.exe', [link], { detached: true, stdio: 'ignore' }).unref();
        gestartet = true;
      }
      if (i > 60) throw new Error('Leitstand antwortet nicht');
      await schlaf(300);
    }
  }
})().catch(e => { console.error(e.message); process.exitCode = 1; });
