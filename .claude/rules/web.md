---
paths:
  - "tools/web/**"
  - "scripts/soft_start.gd"
  - "export_presets.cfg"
  - ".github/workflows/web.yml"
---

# Web-Version: Laden in Häppchen

Nutzervorgabe: Der Browser darf beim Laden nie so lange stehen, dass er die Seite abbrechen will („Skript antwortet nicht“); Ladeanzeige, alles in
kleinen Häppchen. Vorher stand er beim ersten Besuch 99 s am Stück, nicht wegen des Downloads, sondern weil Godot beim ersten Bild alle Shader
nacheinander übersetzt und darauf wartet.

| Datei | Aufgabe |
|---|---|
| `tools/web/huelle.html` | Seite der Web-Version (`html/custom_html_shell`) mit der Ladeanzeige (`wthLaden`), liegt über dem Spiel, bis das erste Bild fertig ist. Hält den Bildtakt auch im verdeckten Tab am Laufen |
| `scripts/soft_start.gd` (`SoftStart`) | Aufbau der Welt in Häppchen: `schritt()` je Abschnitt in `main.gd`, `atem()` in langen Schleifen, `fertig()` wartet auf die Shader und nimmt die Anzeige weg. **Am Desktop passiert nichts davon**, `_ready` läuft in einem Zug durch |
| `tools/web/shader.js` (`wthShader`) | übersetzt die Shader schon während des Downloads nebeneinander im Hintergrund, nur die für Szenario und Grafikstufe nötigen, die teuersten zuerst. Was Godot nur vorsorglich anlegt (zwei Drittel der großen), ruht, bis wirklich damit gezeichnet wird |
| `tools/web/aufnahme.mjs` | schreibt die Liste dafür (`shader.json`): spielt das fertige Spiel unsichtbar in Chrome durch alle Szenarien und Grafikstufen (`SoftStart._aufnahme`). Läuft bei jedem Build in `web.yml`, **von Hand ist nach Shader-Änderungen nichts zu tun**. Fehlt die Liste, läuft das Spiel trotzdem, hängt aber wieder |
| `tools/web/bauen.mjs`, `server.mjs` | Web-Version lokal bauen und ansehen (Leitstand: `web-version`, Port 8793), ohne Export-Vorlagen |
| `tools/web/messen.mjs` | Ladezeit und Stillstand messen, eigener unsichtbarer Browser mit echter Grafikkarte |

Regeln:
- **Nach Änderungen an Start, Shadern oder Szenarien messen**: `node tools/web/bauen.mjs` (ca. 1 min), dann `node tools/web/messen.mjs` (erster Besuch) und `--warm`.
  Am Ende muss `OK` stehen. `FEHLT … false/false` = ein Shader, den die Aufnahme nicht gesehen hat (dann fehlt dort ein Zustand, z. B. die erst nach 300 Bildern
  eingeschalteten Spiegelungen), `ZU SPÄT` = in der Liste, aber falsch zugeordnet, `TEUER` = was am längsten braucht. „eigen“ (Partikel, Skelett) ist normal.
- **Nicht im Browser der Claude-App messen**: die Shader legen deren Grafikprozess lahm.
- Neuer großer Brocken beim Start: eigener `schritt()`, lange Schleifen mit `await SoftStart.atem()`. `Terrain.build()` und `Beach.build()` baut `main.gd` mit `await` (kein `_ready`).
- **Schleifen in `sky.gdshader` im Browser mit Uniform als Grenze** (`fuenf`, `bahnen`): sonst rollt der Übersetzer von Windows sie aus und braucht 17 statt 7 s. Bringt nur bei verschachteltem
  Rauschen etwas (bei Features und Wasser gemessen: nichts).
- `RenderingServer.get_rendering_device()` nur über `call()`: im Browser gibt es die Methode nicht, das Skript lädt sonst gar nicht.
- Bekannt und noch offen (war schon vorher so): „Strand erkunden“ steht beim Betreten ca. 30 s, weil die Aufnahme die Shader des Strand-Modus nicht kennt
  (`strand.pck`); bei Regen und im Oktober ist der Sandboden dort schwarz, auch ohne Shader-Liste.
- Test ohne Browser: `--softstart` (auch headless), Log `LADEN <Abschnitt>: ms`.
