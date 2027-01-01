# Video-Aufnahmen (Replay)

Tricks in Zeitlupe fahren, die Eingaben aufnehmen und danach in normalem Tempo abspielen bzw. rendern.
Code: `scripts/replay.gd`. Für die Webseite: `tools/website/DREHPLAN.md`. Aufnahmen liegen in `video/clips/` (JSON).

Godot liegt im Haupt-Checkout (`C:\projecte\wakeportGame`). Die Befehle unten laufen dort in PowerShell.
In einem Worktree: `--path` auf den Worktree setzen.

## Playback Editor (der normale Weg)

Knopf **🎬 Playback Editor** im Band über dem Prompt, oder:

```powershell
node tools/playback/server.mjs --auf
```

Lokale Browserseite (Port 8792) für alles, was unten als Befehl steht:

- **Aufnehmen** (linke Leiste, immer offen, die Werte bleiben): **Runde** (Terminal, Setup, Einstieg, mit oder ohne Uhr), jede
  **Challenge** oder zu Fuß am **Strand** (Startplätze = `BeachWalk.PLACES`). Autopilot, Anzeigen, Musik, Geräusche, Seil, Hilfen, Stance,
  Grafik … sind Schalter. Musik und Geräusche gelten dort fürs Aufnehmen, für das Video stellt man sie am Film ein.
- **Am Strand** wird alles aufgenommen: Laufen, Rennen, Springen, Kamera, Aktionen (Alt), Wetter (Z, Ziffern), Outfit (K), auch das Losfahren
  mit dem Brett und die Fahrt danach. Strand-Clips laufen mit 60 statt 240 Bildern je Spielsekunde (echtes Tempo, lange Rundgänge möglich), ebenso Fahrten in
  echtem Tempo (halbes Tempo: 120). Weiche Zeitlupe im Video geht nur mit 240, also höchstens viertel Tempo beim Fahren;
  für das Video schreibt `film.gd --bilder` nur die Bilder des Ausschnitts.
- **F4-Panel**: Jeder dort verstellte Wert wird mit Zeitpunkt aufgenommen und wirkt in Vorschau und Video genauso (Marke „F4“ am Clip). Werte,
  die man danach im Code ändert, gelten für alle Clips, die sie nicht selbst verstellen.
- **Clips**: Vorschau, umbenennen (Filme ziehen mit), löschen
  (Papierkorb), ab einer Stelle selbst weiterfahren. Nach der Aufnahme entsteht die Vorschau von selbst.
- **Filme**: der Katalog aus `tools/website/film.json`. Ausschnitt, Zeitlupe und Reihenfolge der Clips auf der Zeitleiste ziehen,
  Ziele Webseite (1920 × 1080, `web/wakeport/ID.mp4`) und Instagram (1080 × 1920, `insta/ID.mp4`) wählen, beide in der gemeinsamen Ablage `build/videos` im Haupt-Checkout (alle Worktrees sehen dieselben Videos), Probe oder fertiges Video erzeugen.
  Änderungen speichert er sofort in `film.json`, Strg+Z nimmt zurück.
- **Ton**: Geräusche des Spiels, genau zum Bild, in der Zeitlupe langsamer und tiefer. Musik (Titel aus `assets/music`, Lautstärke, oder „wie beim Aufnehmen“)
  läuft auch in Zeitlupe und über Schnitte normal weiter und blendet am Ende aus. Der Movie Maker rechnet den Ton im selben Lauf wie die Bilder
  (`tools/website/ton.mjs`), gemischt wird in `packen.py`. Eigene Musiktitel des Spielers kommen nie in ein Video. Titel mit ¹ in `assets/music/QUELLEN.md`
  sind bei Content ID angemeldet, der Editor weist darauf hin. In `film.json`: `"ton": false`, `"musik": "Titel.mp3"` oder `false`, `"musikLaut": 0.6`.
- **Grafik** (am Film unter „Bild“, in `film.json`: `"grafik"`): Max (Vorgabe, steht nicht in der Datei), Ultra (3) oder Hoch (2). Max und Ultra sind das
  Demo-Bild des Spiels. Ein Video, das mit einer anderen Stufe entstand, zeigt der Editor als veraltet. Die Vorschau läuft immer mit Hoch.
- **DLSS 5** (Schalter am Film unter „Bild“, in `film.json`: `"dlss5": true`): legt NVIDIAs Neural Rendering über jedes Bild des fertigen Schnitts, für
  Webseite, Instagram und Probe. Der Schalter erscheint nur, wenn der Filter auf dem Rechner liegt (Ordner `C:/projecte/dlss5-godot` oder Umgebungsvariable
  `DLSS5`, gehört nicht ins Repo). Kostet gut eine halbe Sekunde je Bild; bei einer neuen Videogröße übersetzt ReShade einmalig ca. 5 min lang Shader. Code:
  `tools/website/dlss5/` (`dlss5.mjs` Ablauf, `spieler/` zeigt die Bilder in einem Fenster neben dem Bildschirm, ReShade fotografiert sie).
- **Was ist veraltet?** Beim Erzeugen merkt sich `build/videos/stand.json` den Stand des Spiels und den Schnitt. Ändert sich danach etwas Sichtbares am
  Spiel, steht am Film „veraltet“ bzw. am Clip „Spiel geändert“. Der Tooltip zeigt alle Änderungen aus dem Git mit Erklärung und schätzt aus den
  geänderten Dateien, ob man sie in diesem Clip sieht (`BEREICHE` in `stand.mjs`, `SICHT` in `editor.html`; neue Dateien dort zuordnen); „nicht aktuelle erzeugen“ dreht alle nach. Ein Clip mit „passt nicht mehr“
  wurde mit einer anderen Fahrphysik gefahren: neu aufnehmen.
- Dateien: `tools/playback/` (`server.mjs` Aufträge und Schnittstelle, `editor.html` Seite, `filmliste.mjs` ändert einzelne Szenen in
  `film.json`, `stand.mjs` was veraltet ist). `ablage.mjs` und `clips.mjs` wo alles liegt.
- **Eine Datenbasis für alle Branches** (Nutzervorgabe): Clips, Vorschauen und Videos liegen im Haupt-Checkout, egal aus welchem Worktree der Editor läuft:
  `tools/playback/clips/`, `tools/playback/vorschau/`, `build/videos/` (alle nicht im Git). Neue, umbenannte und in Filmen benutzte Clips legt der Editor
  zusätzlich nach `video/clips/` des eigenen Checkouts: das ist die Sicherung im Git, **mit committen**. Die Filmliste `film.json` gehört zum Branch.

## 1. Aufnehmen (Zeitlupe)

```powershell
.\Godot_v4.8-stable_win64_console.exe --path . --fixed-fps 240 -- --no-screen --record=video/clips/raley.json --slowmo=0.25
```

- Das Spiel läuft in viertel Tempo, du fährst ganz normal mit der Tastatur. Gespeichert wird beim Schließen des Fensters.
- **`--fixed-fps 240` ist Pflicht** (bei Aufnahme und Wiedergabe gleich): nur mit fester Bildlänge läuft die
  Wiedergabe exakt gleich ab.
- Szene wie bei jedem Test festlegen, z. B. `--terminal=T1`, `--setup=d`, `--weather=sonnig --hour=19.5`,
  `--mode=sprungstart:1` (Challenge; Los und Weiter in den Fenstern werden mit aufgenommen) oder `--strand=t1` mit `--fixed-fps 60`. Diese Argumente werden mitgespeichert.
- `--no-screen` (oder `--mode=…`) ist nötig: Klicks auf der Startseite werden nicht aufgenommen.
- Einstieg `--entry=dock|start|start-in|mitte|mitte-in|ende-in`: die Runde beginnt in voller Fahrt an dieser Stelle
  (`-in` = Richtung Steg; start = 12 m nach der Ufer-Wende, start-in = 50 m davor, ende-in = 12 m nach der Endmast-Wende).
- Deine Einstellungen (Seil, Tempo, Stance, Grafik …) werden mitgespeichert, ebenso das Szenario
  (`--scenario=gewitter` usw.; ohne Angabe `afterhour`). Z und 1 – 0 (Szenario), K (Outfit) und +/− (Tempo) während der Aufnahme
  werden mit aufgenommen, ebenso Änderungen im Einstellungs-Fenster (außer Grafik und Ton).
- Rendert der PC nicht schnell genug, läuft die Zeitlupe automatisch noch langsamer. Am Ergebnis ändert das nichts.

## 2. Abspielen

```powershell
.\Godot_v4.8-stable_win64_console.exe --path . --fixed-fps 240 -- --replay=video/clips/raley.json
```

- Szene, Einstellungen und Zufall (Gäste, NPC, Hecht …) sind wie bei der Aufnahme. Zusätzliche Argumente
  gelten obendrauf, z. B. `--set=quality=2` oder `--mobile`.
- Mit `--mobile` (Handy-Ansicht, z. B. `--mobile --set=quality=2 --resolution 1080x1920`) leuchten die Touch-Tasten,
  die die Aufnahme gerade hält, mit einem Fingerkreis.
- Blitz genau im richtigen Moment (Szenario Gewitter): `--bolt-at=12.5@6` = bei 12,5 s ein Blitz 6 m rechts neben
  dem Fahrer (negativ = links, mehrere mit Komma). Gehört zur Szene, also schon bei der Aufnahme unter „Weitere Spiel-Argumente“.
- Die Konsole meldet `REPLAY ABWEICHUNG`, falls die Wiedergabe von der Aufnahme abweicht (z. B. eine andere
  Grafikstufe, die die Wellen ändert).

## 3. Ab einer guten Stelle neu aufnehmen

Der Anfang war gut, der Trick danach nicht: Spiel die Aufnahme ab und übernimm selbst.

```powershell
.\Godot_v4.8-stable_win64_console.exe --path . --fixed-fps 240 -- --replay=video/clips/raley.json --record=video/clips/raley2.json --slowmo=0.25 --takeover=12
```

- Bis 2 s vor `--takeover` läuft es im Schnelldurchlauf, danach in Zeitlupe. Ab 12 s fährst du selbst.
- Ohne `--takeover`: Sobald du eine Spieltaste drückst (Lenken, Sprung, Strg, ↑/↓, R), übernimmst du.
- Die neue Datei enthält alles bis zur Übernahme plus deinen neuen Teil.

## 4. Den ganzen Film rendern

```powershell
node video/film.mjs                 # alle Szenen rendern, schneiden, Musik drunter -> video/film/out/reel.mp4
node video/film.mjs render 01 07    # nur diese Szenen neu rendern (Anfang der id)
node video/film.mjs compose         # nur neu zusammensetzen
node video/film.mjs shot 07 4.0     # Standbild einer Szene zur Kontrolle (Challenge-Szenen: Filmzeit)
```

- Szenen stehen in `video/film/scenes.json`: je Szene die Spiel-Argumente, Ausschnitt `from`/`len` in Spielzeit
  (oder `parts` mit Filmzeit bzw. `pause` = ab dem Ergebnisfenster).
- Jede Szene ist ein eigener Godot-Lauf mit dem **Movie Maker** (1080 × 1920, 60 fps; das Hochformat setzt eine
  `override.cfg`, die nur während des Laufs im Projekt liegt). Zusammengesetzt wird mit `video/compose.ps1`
  (Windows-Bordmittel MediaComposition, kein ffmpeg nötig). Musik: „Action Rock“ (Pixabay, ohne Content-ID).
- Einblendungen und Kamera (`scripts/ui/film_overlay.gd`): `--film-text=T0-T1:oben|mitte|unten|fuss:Zeile|Zeile`,
  `--cam=T@P>L[@FOV];…` (P/L als `w(x,y,z)` Welt oder `r(x,y,z)` relativ zum Fahrer), `--hud=off`, `--fingers`,
  `--film-log` (Fahrer-Werte zum Abstimmen). Tricks kommen aus den Challenges plus `--jump-at`, `--pitch`, `--hold`,
  `--drop-at=S,x,y,z,vx,vy,vz` (Fahrer mit Tempo auf einen Slider setzen), `--bolt-at`, `--plane`.
