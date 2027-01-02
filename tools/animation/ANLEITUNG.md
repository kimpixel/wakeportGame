# Animations-Katalog

Alle Tricks und das Fahren (Fahren, Invert, Kicker & Luft, Slider, Drift, Sprung-Start) im Browser ansehen: von jeder Seite, in Zeitlupe, Bild für Bild, zwei
Aufnahmen nebeneinander, dazu ab wann der nächste Trick geht. **Gezeigt wird immer das echte Spiel**: jeder Trick wird headless gefahren und
aufgenommen (Knochen, Brett, Handle, Seil, Features), nichts ist nachgebaut.

## Ansehen

`node tools/leitstand/server.js animations-katalog` startet den Server im Leitstand und nennt die Adresse für diesen Checkout
(http://localhost:8791/w/WORKTREE/, main: `/w/main/`). **Ein Server zeigt alle Checkouts**, umschalten oben links; die Auswahl bestimmt, aus welchem
Branch Katalog-Einträge, Hand-Vorlagen und neue Aufnahmen kommen. Die Aufnahmen selbst sind für alle dieselben. Ohne Leitstand: `node tools/animation/server.js`.
Die offene Seite aktualisiert sich selbst (auch in Chrome): neue Aufnahmen, `katalog.json` und `katalog.html` erscheinen ohne Neuladen, Trick, Zeit und
Kamera bleiben stehen. Nur nach Änderungen an `server.js` den Server neu starten.
Direkt zu einem Trick: `#sbend`, mit Vergleich `#sbend~sbend@main` (Stand in main) oder `#sbend~sbend@vorher`. Ziehen = drehen, Mausrad = Zoom, Leertaste = Pause, ← / → = ein Bild. Unten in der Mitte
steht groß der Timecode (Sekunden ab dem Auslöser, davor negativ): die Zeit, die der Nutzer nennt, wenn an einer Stelle etwas nicht stimmt.
**Referenz für den Claude-Chat kopieren**: Klick auf ein Körperteil, die Handle oder ein Brettende (beim Zeigen grün, gewählt orange, Klick daneben hebt auf) oder auf den Timecode, z. B.
`[Katalog] Backroll (zweihändig angefahren) (backroll_beide), Regular, 0,70 s, Unterarm links (lowerarm_l)`: Katalog-id (mit `@STAND`, wenn rechts im Vergleich geklickt), Zeit wie in
der Aufnahme, in Klammern der Knochenname im Skelett. Links/rechts sind die Seiten des Fahrers. Wählbare Teile: `TEILE` in `katalog.html`.
Bildfolge zum Prüfen (Browser-Konsole): `dbg.folge('raley_toe','vorne',[0,.2,.4,.8],4,2)`, `dbg.folge()` schließt sie.
three.js kommt aus dem Netz (jsdelivr), Modelle und Aufnahmen vom eigenen Rechner.

**Regular / Goofy**: Knopf unten. **Angefahren wird immer heelside** (Nutzervorgabe; Ausnahme: Einträge, die „toeside“ heißen): Brust zum Seil, auf der Ferse nach außen gekantet, also
Regular mit dem Seil rechts, Goofy mit dem Seil links. Jeder Trick wird für beide getrennt im Spiel gefahren, Goofy gespiegelt auf der anderen
Seite des Seils (Spur, Features, Lenktasten). Rechts steht unter „Anfahrt“ die gemessene Seite. Ausnahme Sprung-Start: der Steg steht fest.

## Standard-Ablauf für Animationen

1. **Vorher**: ist die Aufnahme aus main, sie bleibt beim ersten Aufnehmen im Branch von selbst als Stand „main“ daneben. Nur wenn der eigene Zwischenstand verglichen werden soll (oder
   main inzwischen anders fährt): `node tools/animation/aufnehmen.js --stand=vorher ID`
2. Haltung/Animation im Spiel ändern (nur Optik, Physik nie ohne Rückfrage).
3. **Neu aufnehmen**: `node tools/animation/aufnehmen.js ID` (oder im Katalog „Neu aus dem Spiel aufnehmen“).
4. Im Katalog neben „main“ bzw. „vorher“ zeigen. Die Kennwerte (Flugzeit, Höhe, Weite, „Drehen frei ab“) müssen gleich sein, sonst hat sich die
   Mechanik geändert.
5. Nutzer prüft dort und im Spiel, nach „passt so“ committen.
6. Nach dem Merge in main: `node tools/animation/aufnehmen.js --uebernehmen` macht die Aufnahmen des Branches zum Stand „main“.

Neue Bewegung aus einem Video: Phasen ablesen, gleich als Haltungstabelle bauen (Vorlage `scripts/sbend_pose.gd`), aufnehmen, zeigen.
Ohne ID nimmt `aufnehmen.js` alle auf (beide Stances, ca. 4 min, vier gleichzeitig über die gemeinsame Warteschlange `tools/godot.js`; `--regular` / `--goofy` nur eine). Regular schwankt von Lauf zu Lauf
zwischen zwei minimal verschiedenen Flügen (Landung 2,07 / 2,10 s) – das ist keine Änderung der Mechanik. Aufgenommen wird immer ohne Filmteam (`--set=film=3`): die Bootswelle hob und senkte die Figur sonst zufällig, der Katalog zeigt aber glattes Wasser. Aufnahmen sind nicht im Git und liegen
**für alle Branches in einem Ordner** (Nutzervorgabe), im Haupt-Checkout unter `tools/animation/aufnahmen/` (`orte.js`): jeder Branch sieht und erneuert dieselben, und beim
Löschen eines Worktrees geht keine verloren. Jede merkt sich ihren Branch (rechts unter „Stand“). Nimmt ein anderer Branch denselben Trick auf, bleibt die bisherige als Stand mit dem Namen
ihres Branches zum Vergleichen stehen. Aufnehmen nur, was man ändert.

## Korrigieren: Gelenke und Handle selbst verstellen

Knopf „Korrigieren“ oben rechts im Bild. Der Nutzer stellt die Haltung zu einer Zeit so hin, wie sie sein soll; das ist eine **Vorlage**, das Spiel ändert sich dadurch nicht.
- **Ziehen**: Körperteil, Handle oder Brett anfassen. Freie Hand: Ellbogen geht mit. Hand an der Handle oder die Handle selbst: beides wandert zusammen, Arm folgt. Unterschenkel: Knie schwenkt,
  Fuß bleibt in der Bindung. Becken: beide Beine gehen mit. Fuß: schiebt das Brett, Nose/Tail kippt es. **Drehen** (Ringe) und **Verschieben** (Pfeile) für genaue Achsen. Strg+Z = zurück, Mausrad = näher heran.
- **Keyframes**: Zeile in der Zeitleiste und Bilder darüber. Sie kommen aus der Aufnahme (die Haltungen, zwischen denen sich die Bewegung auf 9 cm genau überblenden lässt, höchstens 18); orange = geändert. Was man an einem
  verstellt, blendet bis zu den Nachbarn weich aus; verstellt man dazwischen etwas, entsteht dort ein neuer. Raute ziehen = Haltung früher oder später. **Löschen** (Entf): dazwischen wird von Nachbar zu Nachbar überblendet,
  die leere Raute holt ihn zurück. „Auf vorigen/nächsten übertragen“ hält eine Änderung länger. Tasten Komma/Punkt springen. Flugbahn, Drehung und Wasserlage bleiben immer die der Aufnahme (Physik).
- **Hände**: je Hand eine Zeile, Balken = hält die Handle. Enden ziehen oder „Ab hier loslassen“ / „Ab hier greifen“. Der freie Arm kommt aus der Aufnahme (sonst gespiegelt vom anderen), reicht ein haltender Arm nicht, kommt die
  Handle mit. Rot = keine Hand hält (nie so lassen, Nutzervorgabe).
- Regular oder Goofy korrigieren, die andere Seite wird gespiegelt. Ungespeichertes bleibt als Entwurf im Browser.
- **Speichern** legt im Haupt-Checkout für alle Branches ab (nicht im Git): `tools/animation/korrekturen/ID.json` und die verstellte Aufnahme als Stand `ID@korrektur`, auch Goofy. Dazu wird der Satz
  „Korrekturen übernehmen: …“ für den Chat kopiert.

**„Korrekturen übernehmen“ (Claude)**: `korrekturen/ID.json` lesen, `liste[0]`: `keys` (`t` Zeit, `q` Zeit in der Aufnahme, beide verschieden = Haltung verschoben; `notiz`; `teile`), `weg` = gelöschte Keyframes, `haende.l/.r` = [[von, bis] …] wann die Hand hält
(fehlt = wie Aufnahme; alte Dateien haben `von`/`bis`/`blende`). `goofy` sagt, für welche Stance die Seiten gelten. Je Teil `r` = Drehvektor in Grad, `p` = Verschiebung in cm, Achsen vom Körper aus:
x zur linken Seite, y nach oben, z nach vorne; `griff` vom Brustkorb aus, `brett` vom Brett aus) und `ID` mit `ID@korrektur` vergleichen. Dann **die Berechnung der Haltung im Spiel ändern** (`rider.gd`, Haltungstabellen), nie eine
zweite Schicht aus Korrekturen darüberlegen, und keine Physik. Neu aufnehmen, `#ID~ID@korrektur` zeigen; nach der Freigabe die Korrektur im Katalog löschen und speichern (entfernt beide Dateien).
Ist die Aufnahme neuer als die Korrektur, wirkt diese im Katalog nicht mehr und wird als veraltet angezeigt.

## Hände: immer die Vorlagen

**Keine Animation bekommt eigene Fingerwinkel** (Nutzervorgabe). Es gibt feste Vorlagen in `assets/poses/haende.json`: Posen `offen` (freie Hand,
locker), `griff` (Hand an der Handle), `bereit` (offen kurz vor dem Griff, nur Zwischenstand) und die Bewegungen `greifen` und `loslassen`.

- **Ansehen und einstellen**: Hand-Werkstatt http://localhost:8791/haende (Link oben links im Katalog): Regler je Finger, „Speichern“ schreibt die Datei,
  das Spiel übernimmt sie beim nächsten Start. „Hände nah“ im Katalog zeigt die Hände in der echten Aufnahme.
- **Neue Animation**: nur Arme und Handgelenk vorgeben. Die Finger setzt `Rider._step_hands` am Ende jeder Haltung von selbst: Hand an der Stange =
  `griff`, sonst `offen`, dazwischen die Bewegung. Mit `HumanRig.grip` liegt die Stange richtig in der Handfläche; `HumanRig.held_point` sagt, wo die Hand
  sie hält. Wird eine Haltung überblendet, die Handle an diese Stelle mitnehmen, sonst schwebt sie kurz neben der Hand.
- **Greifen** (Nutzervorgabe): die Hand bleibt offen, kommt von innen oben auf die Stange (nie von unten hindurch) und schließt erst, wenn sie dort liegt, dann schnell;
  Loslassen denselben Weg zurück. Weg der zweiten Hand: `Rider._reach_for_bar` (`ONE_ABOVE`, `ONE_INSIDE`, `ONE_TOUCH`); `kontakt` in `greifen` = bis dahin bleibt die Hand offen.
- **Übergabe** (Nutzervorgabe): nie ein Bild ohne feste Hand an der Handle. Die greifende Hand schließt bei der Berührung, erst dann öffnet die andere und geht weg (`_hand_take`, `_hand_go` in `Rider._pose_arms`).
- Andere Figuren: `HumanRig.hand_pose(seite, "offen")` bzw. `hand_move(seite, "greifen", 0..1)`. Glas, Flasche, Brot, Faust haben eigene Griffe (`grasp`, `pinch`, `fist`).
- Rechnen: `scripts/hand_pose.gd` und `tools/animation/haende.html` müssen gleich bleiben, ebenso die Lage der Stange (`HumanRig.GRIP_ALONG`/`GRIP_PALM`).

## Neuer Trick = Eintrag in `katalog.json`

| Feld | Bedeutung |
|---|---|
| `id`, `gruppe`, `name`, `text`, `tasten` | Liste und Beschreibung |
| `args` | Test-Argumente des Spiels (`--jump-at`, `--mode=…`, siehe `scripts/main.gd`) |
| `setzen` | mit `--mode`: Fahrer hierhin setzen (`s`, `x`, `dir` wie bei den Aufgaben), schaltet den Autopilot aus. **Immer für Regular angeben** (hinaus `dir` 1: x negativ, zurück `dir` −1: x positiv = Seil rechts), Goofy wird gespiegelt; trifft Goofy nicht, eigene Lage in `setzen_goofy` (Vorzeichen wie Regular); `"switch": true` setzt ihn rückwärts aufs Brett (Heelside ist dann die andere Seite des Seils) |
| `anfahrt` | `[[Aktion, von, bis, Stärke 0–1], …]` in s nach dem Setzen, gilt bis zum Auslöser (`weiter: true` = auch danach). Heelside kanten = `steer_left` |
| `spiegeln` | Features stehen in der Setup-Datei auf der falschen Seite |
| `sprung_ab_hoehe` | auf der Schräge ab dieser Höhe (m) abspringen |
| `start` | Auslöser = Zeit 0: `absprung` (Standard), `slide`, `press`, `zeit` (mit `ab` in s) |
| `eingaben` | `[[Aktion, von, bis], …]` in s nach dem Auslöser |
| `manuell` | `false` = Autopilot bzw. `--hold` fährt weiter (Standard: ab dem Auslöser nur `eingaben`) |
| `vorlauf`, `dauer` | s vor und nach dem Auslöser |
| `null` | Zeit 0 in der Ansicht auf dieses Ereignis legen (z. B. `absprung`) |
| `set` | Werte aus `Rider` nur für die Aufnahme ändern; steht in der Ansicht dabei |
| `werte` | Konstanten aus `Rider`, die rechts angezeigt werden |
| `phasen` | `[[Anteil der Flugzeit, Name], …]` für den Bildstreifen, sonst 8 gleichmäßige Bilder |

## Was die Kennwerte bedeuten

Gemessen, nicht aus einer Liste: `Rider.spin_free` (←/→ dreht gerade), `Rider.cut_free` (←/→ bricht den Invert-Schwung ab), Trick-Wahl bis
`INVERT_PICK`. Prozent = Anteil der Flugzeit, wie das Spiel ihn rechnet (`_air_phase`). Sie gelten für die Höhe dieser Aufnahme: höher
gesprungen bleibt mehr Zeit. „Reicht noch für“ = Rest × `SPIN_RATE`, „Überschlag spätestens“ aus `FLIP_RATE` und `FLIP_LAND_TOL`.

Dateien: `scripts/anim_recorder.gd` (Aufnahme, nur mit `--anim-record`), `aufnehmen.js`, `orte.js` (Ablage), `server.js`, `katalog.html`, `haende.html`.
