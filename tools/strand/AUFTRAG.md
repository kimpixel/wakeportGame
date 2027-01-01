# Strand-Objekte: gemeinsame Regeln für die Einzelsessions

> **Seit 25.12.2026 ist `blender/master/strand_master.blend` (Haupt-Checkout) die Vorlage.** Fertige Objekte werden dort
> verschoben und umgebaut und mit `tools/export_strand.ps1` übernommen. Ablauf: `BLENDER.md`. Die Regeln hier gelten nur noch für ganz neue Modelle
> aus einer eigenen Session; die Steuer-Session setzt sie danach in den Master ein.

Jede Session baut **ein** Objekt (NAME steht in ihrem Auftrag) und legt seine Positionen fest. Die Steuer-Session baut die
Ergebnisse ins Spiel ein. Projektregeln: `CLAUDE.md` und `.claude/rules/strand.md`. Sprache: Deutsch.

## Arbeiten im gemeinsamen Ordner der Haupt-Session (gilt vor allem Folgenden)

Teilt sich die Session den Ordner mit der Haupt-Session und anderen Objekt-Sessions, gilt statt der Punkte unten:

1. **Erst sichten, dann warten:** passende Fotos und den heutigen Stand (Master, Bauskript) ansehen, dem Nutzer kurz sagen, was zu sehen
   ist, was sich daraus ergibt und was fehlt (Foto, Maß, Ort, was genau stört). Erst nach seiner Antwort bauen. Nichts dazuerfinden.
2. **Bauen im Hintergrund**, nur die im Auftrag genannten Dateien ändern. Keine Änderung an `scripts/beach_props.gd`, `build_relief.py`,
   `CLAUDE.md`, `README.md`; keine Physik. Vollständiges PBR auf allen Seiten, Bewegliches mit eigenem Material für den Wind (`BLENDER.md`).
   Kein Stück Netz ohne Nutzen: der Strand darf beim Fahren kaum kosten.
3. **Im offenen Master zeigen** (Blender-MCP ist hier erlaubt), nach `BLENDER.md` „Ändern im offenen Master“ und „Mehrere Sessions
   gleichzeitig“: kurz, nur eigene Objekte, nichts zurücksetzen. Freie Stelle und Laufwege (Ava, Schnelli) frisch prüfen.
4. **Abnahme:** dem Nutzer sagen, wo es steht, und warten. Seine Wünsche einarbeiten, bis er „passt so“ sagt.
5. **Übergabe:** danach `C:/projecte/wakeportGame/blender/modelle/strand_neu/NAME.md` schreiben: Objekte und Collection im Master, geänderte
   Dateien, was die Haupt-Session noch eintragen muss (`KINDS`, Relief, Wind, Kollision, `.claude/rules/strand.md`), Unsicheres.
6. **Nicht:** `export_strand.ps1`, Godot `--import` oder Tests, commit, push, Branch wechseln, `git stash`/`checkout`/`restore`. Das macht die
   Haupt-Session einmal für alle, wenn alle Objekte abgenommen sind.

## Ablauf
1. Vorhandene Fotos sichten, dem Nutzer kurz sagen: was ist zu sehen, welche Varianten, was fehlt (Ansichten, Maße, Positionen).
2. **Warten**: Der Nutzer füttert die Session selbst mit weiteren Bildern und Angaben. Erst danach bauen.
3. Bauen, mit den Fotos vergleichen, Positionen festlegen, kurz berichten (absoluter Pfad des Worktrees, Dreiecke je Modell,
   Anzahl, Unsicheres). Änderungswünsche des Nutzers dort einarbeiten.

## Ausgabe (nur diese neuen Dateien, im eigenen Worktree)
- `tools/strand/build_NAME.py`: Blender-Bauskript, erzeugt das glb komplett neu (Vorbild `tools/container/build_container.py`).
- `assets/buildings/strand/NAME.glb`: ein Objekt je Variante, Ursprung am Boden in der Mitte, Vorderseite im Spiel (glTF, Y oben)
  nach −Z, echte Maße in Metern, 1–2 Materialien, Texturen scharf (Richtwert ab 5 Pixel je cm) mit Relief und Rauheit, auch hinten und unten (PBR, siehe `BLENDER.md`), selbst erzeugt (keine fremden Assets, keine
  Bezahl-Dienste).
- `assets/buildings/strand/NAME.json`: `{"items": [{"model": "OBJEKTNAME", "x": 0.0, "z": 0.0, "rot": 0.0, "scale": 1.0,
  "note": "Quelle, sicher/geschätzt"}]}` in Spielkoordinaten, `rot` in Grad um Y wie in Godot. Das Spiel setzt die Höhe auf den
  Boden; steht etwas auf einer Terrasse o. Ä., zusätzlich `"y"`.

Keine anderen Dateien ändern (vor allem nicht `scripts/`, CLAUDE.md, README). **Nicht committen, nicht pushen, kein PR**: Dateien
liegen lassen, die Steuer-Session holt sie ab. Nur bauen, was auf Fotos zu sehen ist oder der Nutzer sagt, nichts dazuerfinden;
Geschätztes in `note` kennzeichnen. Physik nie ändern.

## Blender
`C:/Program Files/Blender Foundation/Blender 5.2/blender.exe` im Hintergrund (`-b --factory-startup --python …`). **Nicht das
Blender-MCP** benutzen, außer der Nutzer verlangt es in der Session: es steuert seine eine offene Szene, sechs Sessions würden sich
überschreiben. Referenz-Szene zum Positionieren: `C:/projecte/wakeportGame/blender/referenz/referenz_szene.blend` – nur lesen oder
Kopie im Scratchpad, nie dorthin speichern; `tools/export_reference.ps1` nicht ausführen. Mehrere Sessions rechnen gleichzeitig:
kleine Kontrollbilder, wenige Samples.

## Fotos
Nicht im Git, nur im Haupt-Checkout (nur lesen): `C:/projecte/wakeportGame/fotos/wakeport/` und dort `beach/`, `beach/shop/`.

## Koordinaten
Spiel x/z in Metern, Ursprung = T2-Startmast (0,0), Seil läuft nach −z in den See, +x rechts mit Blick zum See-Endmast; Land liegt
bei den Startmasten Richtung +z und +x. Blender-Referenz: X = Spiel-x, +Y = Spiel −z, Z = Höhe.

Shop-Hauskoordinaten: u = rechts mit Blick vom Strand auf die Front, w = nach hinten:
`x = 29.36 − u·sin 14° + w·cos 14°`, `z = 20.16 + u·cos 14° + w·sin 14°`.
Terrasse: Oberkante y = 4.78, u −5.45..9.5 / w −3.55..0. Erdgeschoss u 0..7.5 / w 0..7.2, Türöffnung u 3.34..4.22 frei lassen.
Tor-Pfosten u 5.30 / 6.54 / 7.76, w ca. −3.4. Sand vor der Terrasse: w unter −4. Anderes Vorhandenes (Zelt/Grillhütte, Palmen,
Stege) steht in `scripts/beach.gd` und in der Referenz-Szene. Nichts in vorhandene Objekte, Seilweg, Startstege oder Laufwege
stellen (der Strand wird zu Fuß begehbar).
