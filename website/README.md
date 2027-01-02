# Webseite von openWake

Reines HTML, CSS und JavaScript ohne Bauschritt. three.js und die Schrift liegen im Ordner, es wird nichts von
fremden Servern geladen.

- **Live**: https://kimpixel.github.io/wakeportGame/projekt/ (`.github/workflows/website.yml`, bei jedem Push auf
  `main`, der `website/` ändert). Das Spiel liegt weiter im Hauptordner.
- **Lokal**: `node tools/website/server.mjs`, dann http://localhost:8099 öffnen. Direkt als Datei geht nicht, der
  Browser lädt dann keine Module.
- **Prüfen**: `node tools/website/pruefen.mjs` (fehlende Dateien, fehlende Übersetzungen).

## Neuer Park

1. Ordner `parks/ID/` mit einer `park.json` anlegen (Vorlagen: `parks/hipnotics` = im Bau, `parks/wakeport` = fertig).
2. ID in `parks/index.json` eintragen.

Alles außer den ersten vier Feldern ist freiwillig. Was fehlt, lässt die Seite weg.

| Feld | Bedeutung |
|---|---|
| `id`, `name`, `ort` | Kennung (= Ordnername), Name, Ort `{de, en}` |
| `status` | `spielbar` oder `in_arbeit` |
| `spielen` | Adresse des Spiels |
| `modell` | 3D-Schichten: `gelaende`, `wald`, `pflanzen` (Gras und Schilf), `anlage`, `features`, `strand`, `zufahrt` |
| `seile` | Masten als Liste `[x, z]` in Metern, `"rund": true` für Rundanlagen (statt `modell.anlage`) |
| `mitte`, `flug` | Mitte der Platte, Kameraflug `{von, bis, blick}` über den See |
| `tricks` | `{video, name, text}`. Mit `"fenster": true` groß vor der 3D-Szene, die dieselbe Kamerafahrt macht (braucht `video/ID.fahrt.json` und `licht` = id des Szenarios), läuft als Schleife. Mehrere Tricks in einem Film: `"teile": [{ab, name, text}, …]`, `ab` = Sekunde, ab der dieser Trick läuft (`film.mjs` gibt sie aus), `name` darüber = Kategorie |
| `szenarien` | `{id, name, wann, text}`, Video `video/ID.mp4` + `.jpg`. Die Videos laufen als ein Film in einer Schleife durch, die Texte folgen. Die Leiste darunter springt zu einem Szenario, Scrollen führt einfach weiter zum nächsten Abschnitt. Mehrere Szenarien in einem Video: `video` = Name, `ab` = Sekunde, ab der es zu sehen ist. Liegt `video/ID.fahrt.json` daneben (Kameraspur, schreibt `film.mjs` bei Szenen mit `"fahrt": true`), fährt die 3D-Szene hinter dem Video dieselbe Fahrt mit denselben Farben; das Licht dazu steht in `js/licht.js` |
| `setups` | Feature-Setups `{id, name, video, special, text}`, Modell `setups/ID.glb` (beide Bahnen); ohne `special` gilt es als echtes Setup des Parks. `setup_flug` wie `flug`, `setup_flug_hoch` dasselbe fürs Hochformat |
| `filme` | Zusatzvideos, die schon da sind: `modus-competition`, `modus-challenge`, `modus-invert`, `modus-rail-to-rail`, `editor` (Unterseite `editor.html`, verlinkt bei den Setups). Der Platz auf der Seite erscheint erst, wenn das Video hier steht |
| `strand` | Stationen im 3D-Strand: `{titel, text, kamera: [x,y,z], blick: [x,y,z], licht}`. Ohne `titel` = Wegpunkt, den die Kamera in einem Zug durchfährt; `bogen` = Anflug in so vielen Metern Höhe |
| `versteckt` | `{video, name, name_en, text, licht}`: Szenarien, die im Spiel in keinem Menü stehen (Abschnitt „Versteckte Szenarien“). **Nie schreiben, wie man hineinkommt** |
| `strand_videos` | `{video, titel, text}` |
| `lampen` | Lampen `[x, y, z]`, die in der Dämmerung angehen |
| `quellen` | Quellenangabe der Geodaten für die Fußzeile |

Sobald ein Park Szenarien hat, hat er seine eigene Seite: `?park=ID`. Texte sind Deutsch und Englisch
(`{"de": "…", "en": "…"}`), Tricknamen bleiben, wie sie sind.

Bitte nur eigenes Material verwenden, fremde Logos nur mit Zustimmung der Marke, keine echten Personen. Wer einen Park einträgt, braucht
die Zustimmung des Betreibers.

## Spenden

Wer am Spiel mitbaut, darf sich in `entwickler.json` mit eigenem Spendenlink eintragen: `name`, `was` (Deutsch und
Englisch, ein kurzer Satz) und `spende` (Adresse mit https).

## Videos

**Was als Nächstes gedreht wird, steht in [`tools/website/DREHPLAN.md`](../tools/website/DREHPLAN.md).**

**Online bringen**: `node tools/website/videos_hoch.mjs`. Die Videos liegen nicht im Quellcode, nur auf `gh-pages`; neue Videos
deshalb zuerst hochladen, danach `park.json` nach `main`.

`node tools/website/film.mjs [ID …]` nimmt die Szenen aus `tools/website/film.json` im Spiel auf (Godot) und packt sie
mit Blender als MP4. Kamerafahrten stehen als Punkte im Aufruf, siehe Kopf von `tools/website/film.gd`. Gedreht wird mit
allem, was das Spiel beim Fahren weglässt (`--alles`). Fahnen fremder Marken bekommen den Wakeport-Aufdruck, alle Anzeigen
blendet das Skript aus.

## 3D-Modelle

Aus dem laufenden Spiel exportiert `tools/website/export_web.gd` Fahrer mit Trick, Strand, Wald samt Kronen (`wald.bin`,
`kronen.glb`) sowie Gras und Schilf (`pflanzen.bin`, `pflanzen.webp`). Das Gelände kommt aus `--export-glb`. Der Strand kommt
vollständig und im Detail auf die Seite, nichts nur als grobes Schema. Ausnahme: Werbetafeln fremder Marken bleiben weg, und
Fahnen fremder Marken tragen hier den Wakeport-Aufdruck. `tools/website/modelle.mjs` verkleinert alles für den Browser. Die genauen Aufrufe stehen in den
Köpfen der beiden Dateien.
