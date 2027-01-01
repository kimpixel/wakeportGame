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
| `tools/web/huelle.html` | Seite der Web-Version (`html/custom_html_shell`) mit der Ladeanzeige (`wthLaden`), **dieselbe für Start und „Strand erkunden“, im Stil der Projekt-Webseite** (`website/css/seite.css`: Himmel, Schriftzug im Wasser, Archivo, Seilgelb; Nutzervorgabe). Liegt über dem Spiel, bis das erste Bild fertig ist; Knöpfe (Zurück, Nochmal versuchen) holt `BeachPack` mit `wunsch()` ab. Schrift in `tools/web/schrift/`. Hält den Bildtakt auch im verdeckten Tab am Laufen |
| `scripts/soft_start.gd` (`SoftStart`) | Aufbau der Welt in Häppchen: `schritt()` je Abschnitt in `main.gd`, `atem()` in langen Schleifen, `fertig()` wartet auf die Shader und nimmt die Anzeige weg. Strand genauso: `strand_beginne`/`strand_fertig` um `main._enter_beach`, Schritte in `BeachWalk.enter`. **Am Desktop passiert nichts davon**, `_ready` läuft in einem Zug durch |
| `tools/web/shader.js` (`wthShader`) | übersetzt die Shader schon während des Downloads nebeneinander im Hintergrund, nur die für Szenario und Grafikstufe nötigen, die teuersten zuerst. Was Godot nur vorsorglich anlegt (zwei Drittel der großen), ruht, bis wirklich damit gezeichnet wird |
| `tools/web/aufnahme.mjs` | schreibt die Liste dafür (`shader.json`): spielt das fertige Spiel unsichtbar in Chrome durch alle Szenarien und Grafikstufen, beim Fahren und am Strand von jedem Startpunkt aus (`SoftStart._aufnahme`, `_aufnahme_strand`; in der Liste `strand:SZENARIO`). Läuft bei jedem Build in `web.yml`, **von Hand ist nach Shader-Änderungen nichts zu tun**. Fehlt die Liste, läuft das Spiel trotzdem, hängt aber wieder |
| `tools/web/bauen.mjs`, `server.mjs` | Web-Version lokal bauen und ansehen (Leitstand: `web-version`, Port 8793), ohne Export-Vorlagen |
| `tools/web/messen.mjs` | Ladezeit und Stillstand messen, eigener unsichtbarer Browser mit echter Grafikkarte |

Regeln:
- **Nach Änderungen an Start, Shadern oder Szenarien messen**: `node tools/web/bauen.mjs` (ca. 3 min), dann `node tools/web/messen.mjs` (erster Besuch) und `--warm`.
  Am Ende muss `OK` stehen. `--bilder` misst die Bildrate (zwei Stände vergleichen). `FEHLT … false/false` = ein Shader, den die Aufnahme nicht gesehen hat (dann fehlt dort ein Zustand, z. B. die erst nach 300 Bildern
  eingeschalteten Spiegelungen), `ZU SPÄT` = in der Liste, aber falsch zugeordnet, `TEUER` = was am längsten braucht. „eigen“ (Partikel, Skelett) ist normal.
- **Nicht im Browser der Claude-App messen**: die Shader legen deren Grafikprozess lahm.
- Neuer großer Brocken beim Start: eigener `schritt()`, lange Schleifen mit `await SoftStart.atem()`. `Terrain.build()` und `Beach.build()` baut `main.gd` mit `await` (kein `_ready`).
- **Schleifen in `sky.gdshader` im Browser mit Uniform als Grenze** (`fuenf`, `bahnen`): sonst rollt der Übersetzer von Windows sie aus und braucht 17 statt 7 s. Bringt nur bei verschachteltem
  Rauschen etwas (bei Features und Wasser gemessen: nichts).
- `RenderingServer.get_rendering_device()` nur über `call()`: im Browser gibt es die Methode nicht, das Skript lädt sonst gar nicht.
- **Strand messen**: `messen.mjs --klick=627,521,25` (auch mehrere Klicks und Tasten, siehe Kopf), Wetter mit `--args="--scenario=regen"`.
- **Fläche im Browser schwarz** („Two textures of different types use the same sampler location“, `messen.mjs --log=PFAD`): WebGL hat 16 Textur-Plätze, Godot legt
  Spiegelungs-Proben auf Platz 7 und 8. Ein Shader mit mehr als 7 eigenen Texturen (der Boden hat 10) darf im Browser keine `ReflectionProbe` abbekommen:
  `reflection_mask` der Probe eng halten (Beispiel `ShopInside._probe`).
- **`limits/opengl/…` in `project.godot` stehen im Text aller Shader**: nach einer Änderung passt die Liste nicht mehr, der Start hängt bis zur neuen Aufnahme
  (`bauen.mjs` ohne `--ohne-shader`). `max_lights_per_object` 48, weil ein Netz am Strand bis zu 47 Lampen trifft (`BeachLamps`; kostete am PC keine Bildrate).
- Test ohne Browser: `--softstart` (auch headless), Log `LADEN <Abschnitt>: ms`.
