# Animations-Katalog

Alle Tricks und das Fahren (Fahren, Invert, Kicker & Luft, Slider, Drift, Sprung-Start) im Browser ansehen: von jeder Seite, in Zeitlupe, Bild für Bild, zwei
Aufnahmen nebeneinander, dazu ab wann der nächste Trick geht. **Gezeigt wird immer das echte Spiel**: jeder Trick wird headless gefahren und
aufgenommen (Knochen, Brett, Handle, Seil, Features), nichts ist nachgebaut.

## Ansehen

`node tools/animation/server.js` → http://localhost:8791 (in Claude: `preview_start` mit `animations-katalog` aus `.claude/launch.json`).
Die offene Seite aktualisiert sich selbst (auch in Chrome): neue Aufnahmen, `katalog.json` und `katalog.html` erscheinen ohne Neuladen, Trick, Zeit und
Kamera bleiben stehen. Nur nach Änderungen an `server.js` den Server neu starten.
Direkt zu einem Trick: `#sbend`, mit Vergleich `#sbend~sbend@vorher`. Ziehen = drehen, Mausrad = Zoom, Leertaste = Pause, ← / → = ein Bild.
Bildfolge zum Prüfen (Browser-Konsole): `dbg.folge('raley_toe','vorne',[0,.2,.4,.8],4,2)`, `dbg.folge()` schließt sie.
three.js kommt aus dem Netz (jsdelivr), Modelle und Aufnahmen vom eigenen Rechner.

**Regular / Goofy**: Knopf unten. **Angefahren wird immer heelside** (Nutzervorgabe; Ausnahme: Einträge, die „toeside“ heißen): Brust zum Seil, auf der Ferse nach außen gekantet, also
Regular mit dem Seil rechts, Goofy mit dem Seil links. Jeder Trick wird für beide getrennt im Spiel gefahren, Goofy gespiegelt auf der anderen
Seite des Seils (Spur, Features, Lenktasten). Rechts steht unter „Anfahrt“ die gemessene Seite. Ausnahme Sprung-Start: der Steg steht fest.

## Standard-Ablauf für Animationen

1. **Vorher festhalten**: `node tools/animation/aufnehmen.js --stand=vorher ID`
2. Haltung/Animation im Spiel ändern (nur Optik, Physik nie ohne Rückfrage).
3. **Neu aufnehmen**: `node tools/animation/aufnehmen.js ID` (oder im Katalog „Neu aus dem Spiel aufnehmen“).
4. Im Katalog neben „vorher“ zeigen. Die Kennwerte (Flugzeit, Höhe, Weite, „Drehen frei ab“) müssen gleich sein, sonst hat sich die
   Mechanik geändert.
5. Nutzer prüft dort und im Spiel, nach „passt so“ committen.

Neue Bewegung aus einem Video: Phasen ablesen, gleich als Haltungstabelle bauen (Vorlage `scripts/sbend_pose.gd`), aufnehmen, zeigen.
Ohne ID nimmt `aufnehmen.js` alle auf (beide Stances, ca. 100 s; `--regular` / `--goofy` nur eine). Regular schwankt von Lauf zu Lauf
zwischen zwei minimal verschiedenen Flügen (Landung 2,07 / 2,10 s) – das ist keine Änderung der Mechanik. Aufnahmen liegen in `aufnahmen/` und sind nicht im Git: in einem neuen Checkout einmal
alle aufnehmen.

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

Dateien: `scripts/anim_recorder.gd` (Aufnahme, nur mit `--anim-record`), `aufnehmen.js`, `server.js`, `katalog.html`.
