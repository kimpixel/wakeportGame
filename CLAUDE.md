# CLAUDE.md – openWake

**openWake** (Titel im Spiel „openWake“, darunter „Wakeport Raunheim“; hieß bis 29.12.2026 WakeTheHack. Speicherordner, Repo-Adresse und Ranglisten-Server behalten die alten Namen, sonst gehen Einstellungen, Medaillen und Ranglisten verloren: `custom_user_dir_name` in `project.godot` nie ändern): Wakeboard-Spiel in **Godot 4.8** (GDScript), das den **Wakeport Raunheim** nachbaut: Waldsee bei
Frankfurt mit zwei 2-Mast-Seilanlagen (T1, T2). Web-Version auf GitHub Pages:
https://kimpixel.github.io/wakeportGame/ (Repo `kimpixel/wakeportGame`, Build per
`.github/workflows/web.yml` bei jedem Push auf `main`, dauert ca. 10 min, davon 6 für die Shader-Liste).
Windows-Version als ZIP: Release `windows` auf GitHub (`.github/workflows/windows.yml`, auch bei jedem Push auf `main`; lokal `node tools/windows/bauen.mjs`, Ablauf im Kopf).

Spielerdoku: `README.md`. Feature-Setups und Bauteile: `setups/README.md`.

## Begriffe und Kurzformen des Nutzers (immer so verstehen)

Der Nutzer benutzt feste Begriffe (oft mit Erklärung in Klammern) und Kurzformen:

| Nutzer sagt | Bedeutung |
|---|---|
| **Terminal 1 (T1)**, **Terminal 2 (T2)** | die beiden Seilanlagen am See. Terminal = eine Anlage. T2: Strand mit großer Hütte (Standard, hier fährt man meist); T1: Lounge-Steg. Auf der jeweils anderen Anlage fährt ein NPC. **Im Spiel nur „Terminal 1“ / „Terminal 2“ schreiben** (keine Zusätze wie „Strand“/„Lounge-Steg“) |
| **Feature** | Terminus für ein **Hindernis** im Wasser (Kicker, Box, Rail, Pipe …) |
| **Feature Setup (Setup)** | Terminus für die **Aufstellung der Hindernisse** einer Saison/Zeit, z. B. „2026 September“, „Setup A“ … „Setup E“. Datum oft unbekannt → Platzhalter „?“ |
| **„T2 s D“, „t2 S D“, „T2 SE“** | Terminal 2, Setup D bzw. Setup E (so werden Stellen benannt: „auf t2 s D -> …“) |
| **T und S** (Auswahl) | Terminal- und Setup-Auswahl (auf der Startseite) |
| **Hack** | sobald **mehrere Features zusammenstehen**, ist das ein Hack (Kombination). Ausnahme: so gängige Kombinationen heißen nicht Hack – Ollie Box + Ledge, A-Frame + Pyramid Rail (Pyramid Series), zwei Kicker nebeneinander oder als Spine |
| **Feature/Hack** | ein auswählbares Element: einzelnes Feature oder Hack |
| **Startblock / Startdock** | Startsteg mit kleiner Holzhütte davor, dort startet man. Im Startblock sind immer mindestens der Steuermann und optional Gäste |
| **Steuermann (Hebler)** = **Operator** | bedient die Anlage mit einer kleinen gelben viereckigen Fernsteuerung (ca. 30 × 10 cm), bringt nach einem Sturz die Handle |
| **Handle** (geschrieben auch „Handel“) | Griffstange am Seil |
| **Seil verlieren** | Handle loslassen/aus der Hand gerissen → kein Sturz, nur einsinken |
| **Seilzug** | Spannung im Seil; wichtigste HUD-Anzeige, zeigt auch an, ob man gleich einsinkt |
| **Wendepunkt / Wende** | Umkehr am Ende der Bahn (Ufer-Wende am Start, Wende am Endmast) |
| **Rote Boje** | genau an der optimalen Stelle zum **Rauskanten** für die Kurve, mittig unter dem Seil, ein paar Meter vor den weißen |
| **Weiße Bojen** | zwei je Wendepunkt (links und rechts), um die man außen herumfährt |
| **Gelbe Bojenlinie** | lange gelbe Zylinder (ca. 2 m) aneinandergekettet |
| **Rauskanten** | vor der Wende nach außen kanten und um den Carrier pendeln |
| **Absinken / Einsinken / Absaufen** | bei schlaffem Seil und wenig Tempo ins Wasser sinken (wie Wasserstart, keine Punkte) |
| **Invert** (Mehrzahl **Inverts**) | Oberbegriff für alle Tricks aus dem Raley-Absprung (aufgeladener Sprung mit Seilzug und Tempo): Raley, S-Bend, Invert-Backroll, Blind Judge, Krypt, 313 … |
| **Kicker S / M / L** | Small / Medium / Large Kicker; **Spine** = zwei Kicker Rücken an Rücken |
| **Small-Pipe** | Pipe-Hälfte mit beiden Auffahrten |
| **Down Ledge (Rooftop)** | lange Ledge: kleine Safety vorne, steil hoch, lang abfallend, Safety hinten bis ins Wasser |
| **Safety** (geschrieben „Safty“) | flaches/abfallendes Endstück einer Ledge |
| **vorne / hinten** bei einem Feature | vorne = Anfahrtsseite, hinten = Ende/Abfahrt |
| **Auffahrt** | die Schräge vorne bzw. hinten an Box/Rail/Pipe (Rail beginnt und endet am Ende der Auffahrt) |
| **Bindung (Schuh)** | Bindung = hoher Schuh auf dem Board |
| **Einflugschneise** | der See liegt im Landeanflug auf Frankfurt: Flugzeuge tief, groß, laut |
| **Rolle am Mast** | Umlenkrolle (ca. 30 cm), um die das Stahlseil läuft |
| **Startseite / Startscreen** | Menü vor dem Spiel |
| **Hub** | gemeint ist das **HUD** |
| **„passt so“** | Freigabe → committen |

Häufige Schreibweisen: „rayley“ = Raley, „olli“ = Ollie, „triften“ = driften, „downledge“ = Down
Ledge, „cheesewedge“ = Cheese Wedge, „Transitionrail“ = Transition Rail.

## Zusammenarbeit

- Sprache mit dem Nutzer: **Deutsch**. Code-Kommentare und Doku ebenfalls Deutsch.
- **Physik nie selbständig ändern**: In diesem Stadium keine Änderung an der Spielphysik/Spielmechanik (Seilzug, Absprung, Flugbahn,
  Wasser, Abreißen, Sturzregeln, Timing auf dem Wasser …) ohne vorher zu fragen – auch nicht „nebenbei“, um eine Animation/Pose
  passend zu machen. Das hat immer Nebeneffekte (Beispiel: Raley-Backroll mit eigener Wasser-Phase vor dem Absprung → Seilzug bis zum
  Anschlag, Sprung in die falsche Richtung). Optik/Posen an die bestehende Physik anpassen; ist eine Physik-Änderung nötig, erst
  vorschlagen und auf Freigabe warten.
- **Committen und pushen erst nach Freigabe** des Nutzers, auch auf main: fertige Änderung → kurzer Smoke-Test → berichten → warten. „passt so“ / „commit“ = Commit im
  Branch; **nach main** (= sofort live) erst, wenn er es ausdrücklich sagt („merge in main“, „push“, „live“). Commit-Nachricht auf Deutsch, endet mit `Co-Authored-By: Claude …`.
- **Prüfung macht der Nutzer selbst** (visuell und funktional): er startet das Spiel über den Button
  „▶ Spiel starten“ im Band über dem Prompt (Claude-Mod `wakeport-start`, startet im Worktree der Session,
  sonst im Haupt-Checkout; nimmt die Godot-Version aus `config/features` in `project.godot`, neue Versionen im Mod in `GODOT` eintragen; importiert vorher, falls `.godot` fehlt; liegt außerhalb des Repos in
  `C:/Users/kim/.claude/mods/wakeport-start`, geladen in jeder Session über `CLAUDE_CODE_PLUGIN_DIRS` in
  `~/.claude/settings.json`, Band erscheint nur, wenn der Git-Remote `kimpixel/wakeportGame` ist). Deshalb:
  - **Keine Screenshots für den Nutzer** erstellen oder schicken.
  - **Headless arbeiten, wo es geht** (Smoke-Tests, Log-Ausgaben, `--import`).
  - Das Spiel mit Fenster **nur starten, wenn es für die eigene Selbstkontrolle nötig ist**
    (z. B. Optik/Animation, die headless nicht prüfbar ist) – nicht für den Nutzer.
- **Neue Objekte (Blender-Import): Wind immer mitbeachten** (Nutzervorgabe). Hat das Objekt etwas Bewegliches (Stoff, Plane, Fahne, Seil,
  Blätter, Schirm, Lampions …), gehört es gleich beim Import an den Wetter-Wind (`Weather.wind` / Shader-Parameter `wind_now`), nicht
  erst später: bei Flaute (Blaue Stunde) ruhig, im Gewitter kräftig. Starres (Holz, Beton, Masten) bleibt fest. Ablauf und Vorlagen:
  `tools/strand/BLENDER.md`, Abschnitt „Wind“.
- **Animationen immer über den Animations-Katalog** (Standard-Workflow, Nutzervorgabe; `tools/animation/ANLEITUNG.md` zuerst lesen): vorher
  aufnehmen (`node tools/animation/aufnehmen.js --stand=vorher ID`), ändern, neu aufnehmen, im Browser neben „vorher“ zeigen
  (Server über den Leitstand, siehe unten), auf Freigabe warten. Neuer Trick = neuer Eintrag in `tools/animation/katalog.json`; immer heelside angefahren (außer Tricks, die „Toeside …“ heißen), Regular und Goofy.
- **Lokale Server (Webseite, Katalog, Playback Editor, Rangliste) laufen im Leitstand, nie in der eigenen Session** (Windows-App des Nutzers, `tools/leitstand/bauen.ps1`):
  `node tools/leitstand/server.js NAME` startet ihn bei Bedarf und nennt die Adresse, die dann mit `preview_start` `{url}` öffnen (nicht `{name}`). Läuft er aus einem
  anderen Checkout (Exit-Code 2), vor `--wechseln` den Nutzer fragen. Neuer Server = Eintrag in `.claude/launch.json`.
- **Animations-Katalog, Webseite und Playback Editor: eine Datenbasis für alle Branches** (Nutzervorgabe). Aufnahmen, Clips, Vorschauen und Videos liegen im Haupt-Checkout,
  nie im Worktree: `tools/animation/aufnahmen/` (`orte.js`), `tools/playback/clips/` und `vorschau/` (`clips.mjs`), `build/videos/` (`ablage.mjs`); Pfade immer über diese Skripte. Nicht im Git,
  nur die Clips zusätzlich in `video/clips/` (mit committen). Neue erzeugte Dateien dieser Werkzeuge genauso ablegen.
- **Hände/Finger nie einzeln posieren** (Nutzervorgabe): alle Wakeboard-Animationen nehmen die Hand-Vorlagen `assets/poses/haende.json` (offene Hand, Hand am
  Griff, greifen, loslassen; `scripts/hand_pose.gd`, gesetzt von `Rider._step_hands` am Ende jeder Haltung). Einstellen in der Hand-Werkstatt des Katalogs
  (`/haende`), Regeln in `tools/animation/ANLEITUNG.md`, Abschnitt „Hände“.
- **Erst Blender, dann Abnahme** (Nutzervorgabe): Änderungen an Objekten, Texturen und Kleidung immer zuerst in Blender verbessern und dort vom
  Nutzer abnehmen lassen, erst danach ins Spiel übertragen und testen. Ablauf, auch für mehrere Sessions gleichzeitig: `tools/strand/BLENDER.md`.
- **Immer PBR** (Nutzervorgabe): Jedes neue oder geänderte Objekt bekommt ein vollständiges Material, das auch gut aussieht, wenn man direkt
  davorsteht: scharfes Farbbild (Richtwert ab 5 Pixel je cm, echte Maße in den UVs), dazu Normalen (Relief) und Rauheit. **Auch Rückseiten,
  Kanten, Beine und Unterseiten**, nie einfarbige Flächen als Ersatz für Holz, Beton, Stoff oder Metall. Karten: `tools/strand/build_relief.py`
  oder ein eigenes Bauskript (Vorlage `build_ankerblock.py`). Ablauf: `tools/strand/BLENDER.md`, Abschnitt „PBR“.
- README.md und die Hilfe (`scripts/ui/help_panel.gd`, `PAGES`) bei Steuerungs- und
  Regeländerungen mitpflegen.
- **Sprachen**: Das Spiel gibt es auf Deutsch, Englisch, Französisch, Spanisch, Niederländisch, Polnisch, Tschechisch
  und Portugiesisch (Brasilien) (`Loc.LANGS`). **Jeden neuen oder geänderten sichtbaren Text** mit `tr("…")` (in Nodes)
  bzw. `Loc.t("…")` (statisch) schreiben, Ausgangstext Deutsch, Werte per Platzhalter (`tr("Höhe %s") % …`, nie
  zusammenstückeln); Texte in `const`-Tabellen mit `# i18n` (Zeilenende) bzw. `# i18n-begin schlüssel,…` …
  `# i18n-end` markieren und beim Anzeigen übersetzen. Danach, **einmal am Ende der Arbeit**, in einem Aufruf
  `node tools/i18n.js extract && node tools/i18n.js missing` (ein JSON für alle Sprachen), ausfüllen, dann
  `node tools/i18n.js apply DATEI && node tools/i18n.js stats && node tools/i18n.js check`. `locale/` nie von Hand bearbeiten. Nicht übersetzt werden: Tricknamen und
  Fachbegriffe (Raley, Kicker, Boardslide …), Log-Ausgaben (`print`, Tests greifen darauf zu), Analytics-Pfade,
  ids/Schlüssel und alles, was verglichen oder in Wertungs-Versionen gehasht wird (Aufgaben-Texte sind `COSMETIC`).
- **Ranglisten-Reset immer ausdrücklich nennen** (gilt für jede Änderung, egal von wem): Setzt eine Änderung Ranglisten
  zurück (neue Wertungs-Version: `Leaderboard.RULES` erhöht, `"lb"` in einer Aufgabe, Aufgabe in `Training.MODES` außer
  Texten/Medaillen geändert, Features eines Setups oder benutzte Bauteile in `parts.json` geändert), das **vor dem Commit
  klar sagen** und **auflisten, welche Ranglisten betroffen sind** (z. B. „alle“, „Kicker: Kicker M mit Absprung“,
  „Competition Terminal 2 · Setup D, alle Rundenlängen“). Immer auch in die Commit-Nachricht („Rangliste neu: …“), damit es
  in der Git-Historie steht. Wird nichts zurückgesetzt, obwohl sich Physik/Punkte ändern, ebenfalls kurz erwähnen
  (alte Werte zählen weiter).

## Mergen von origin/main

- Vor der Arbeit und vor dem Push: `git fetch -q && git merge --no-edit origin/main`.
- **`locale/` gibt keine Konflikte mehr** (Merge-Treiber in `tools/i18n.js`, einmal je Rechner einrichten, siehe `.gitattributes`). Nach jedem Merge mit Änderungen in `locale/`:
  `node tools/i18n.js extract && node tools/i18n.js missing`. Meldet Git doch einen Konflikt dort, fehlt der Treiber (`git config merge.po.driver`): einrichten, `git merge --abort`, neu mergen.
- `CLAUDE.md` ist die zweithäufigste Konfliktstelle: beide Seiten behalten, nie eine ganze Datei nehmen.

## CLAUDE.md klein halten

Diese Datei wird in **jeder** Session bei **jedem** Schritt mitgelesen: nur Begriffe, allgemeine Regeln und der Wegweiser. **Neues gehört in die Themen-Datei**
(`.claude/rules/`), Ablauf, Maße und Regler eines Bauteils besser gleich in den Kopf seines Skripts. Keine Geschichte („früher …“), außer sie verhindert einen Fehler.
Bringt ein Merge aus einem älteren Branch Änderungen an Zeilen, die es hier nicht mehr gibt, diese Sätze in die passende Themen-Datei übertragen, nicht die alte Tabelle zurückholen.

## Testen

**Godot nie direkt starten, immer über `node tools/godot.js`** (Nutzervorgabe: der PC wurde langsam, viele Sessions testen gleichzeitig). Aufruf wie
Godot selbst, `--path` und die Godot-Version (liegt im Haupt-Checkout) ergänzt das Skript, geht auch im Worktree. Kein ffmpeg/python, aber node.
- Niedrige Priorität für Prozessor und Grafikkarte (`tools/prio_niedrig.ps1`), gemeinsame Warteschlange über alle Sessions: 6 Läufe headless,
  1 mit Fenster (Grafikspeicher), 1 Import gleichzeitig; sonst Zeile `WARTET …`, dann von selbst weiter. **Wartezeit einplanen**: `run_in_background` oder
  großes `timeout`, bei `WARTET` nicht abbrechen und nicht daran vorbei starten. Was läuft: `node tools/godot.js --status`.
- `--messen` (vor dem `--`; bei `--zeit` von selbst) wartet, bis kein anderer Test läuft, und startet allein mit normaler Priorität: für
  alle Leistungsmessungen. `--max=SEK` begrenzt die Laufzeit (Exit-Code 124). Lädt `main.gd` nicht, endet der Lauf sofort (Exit-Code 3), meist fehlt der Import.
- Eigene Skripte: `require('…/tools/godot.js').starte(args, opt)` (Vorlage `tools/animation/aufnehmen.js`). Startet ein Skript Godot oder
  Blender selbst, mit `tools/mitschrift.js` mitschreiben: nur dann sieht der Nutzer die Ausgabe im Leitstand („Läuft“). Neue Godot-Version: `GODOT` im Skript.

```bash
# Headless-Smoke-Test (Autopilot, Log mit TRICK:/CRASH:/t=… Zeilen)
node tools/godot.js --headless --fixed-fps 120 -- --autotest --quit=30
# Screenshot (mit Fenster, nur zur eigenen Selbstkontrolle; Fenster läuft automatisch unsichtbar im Hintergrund,
# außerhalb des Bildschirms ohne Fokus; --fg zeigt es), z. B. Nahaufnahme am Fahrer
node tools/godot.js --fixed-fps 120 -- --autotest --jump-at=12 --closeup=0,1.2,4.5,0,1.0,0 --shot=PFAD.png --shot-time=12.4
# Handy nachstellen
node tools/godot.js --resolution 540x1170 -- --mobile --tilt=0
```

Wichtige Test-Argumente (vollständig im Kopf von `scripts/main.gd`): `--autotest`, `--quit=S`,
`--shot=P --shot-time=S`, `--view=x,y,z,lx,ly,lz`, `--closeup=x,y,z[,lx,ly,lz]` (relativ zum Fahrer),
`--terminal=T1|T2`, `--setup=ID`, `--screen[=NAME|@liste|@einstellungen]`, `--no-screen`,
`--mobile --tilt=GRAD`, `--jump-at=S`, `--pitch=±1`, `--hold=AKTION@T0-T1`, `--crash-at=S`, `--letgo-at=S`,
`--game-time=S`, `--scenario=ID`, `--wetter-folge=S:ID;S:ID…`, `--weather=ID --hour=H --day=T`, `--plane=S`, `--passive`, `--export-glb=PFAD`
(`--export-setups=all|none`).
**Testläufe sind von selbst stumm und ohne Eingaben** (`scripts/test_run.gd` `TestRun`, Nutzervorgabe): sobald headless, `--autotest`,
`--quit`, `--shot`, `--hold`, `--mode-auto`, `--strand-weg`, `--bg`, `--export-glb` oder `--write-movie` dabei ist, sind Ton und Musik aus,
Tastatur, Maus und Gamepad wirken nicht (auch keine Vibration), das Fenster liegt im Hintergrund und VSync ist aus; Log `TESTLAUF: …`.
`--hold` und `--touch-at` gehen immer. **Nur wenn der Test es braucht**: `--mit-ton` (auch `--music=`), `--mit-eingabe`. Von Hand
gestartete Läufe („▶ Spiel starten“, `--mobile`, `--record`) bleiben normal. Neue Test-Argumente ohne `--quit` dort in `SIGNS` eintragen,
neue Gamepad-Abfragen über `TestRun.pads()`.
**Schnell testen** (gemessen, 10 s Spielzeit): der Start allein kostet ca. 9–12 s, also lieber mehrere Prüfungen in einen Lauf legen.
Headless 10,5 s, mit Fenster ca. 18 s (mit VSync 22 s). `--fixed-fps 60` statt 120 spart headless ca. 3 s, für Fahrphysik und Vergleiche
mit alten Werten aber bei 120 bleiben; für Bilder reicht `--fixed-fps 30`. Kleineres Fenster und niedrige Grafik bringen kaum etwas
und verfälschen das Bild.
Video zur Kontrolle (z. B. für den Nutzer Bild für Bild): `--write-movie PFAD.avi --fixed-fps 60` (MJPEG); Einzelbilder aus Videos
zieht Blender im Hintergrund (VSE-Filmstreifen rendern), auch aus MP4.

**Grafik-Aufwand messen**: jedes `--shot` schreibt `RENDER draw calls …, dreiecke …` ins Log; wie im Web mit
`--rendering-method gl_compatibility` und `--set=quality=0|1|2` vergleichen (Handy: Niedrig/Mittel).

**Tests speichern keine Einstellungen** (`GameSettings.no_save`, sobald Kommandozeilen-Argumente da sind) – so lassen, sonst überschreibt ein Test die des Nutzers.

Fallstricke:
- **Sonderzeichen fehlen in der Schrift von Godot** (am Desktop springt Windows ein, darum sieht man es lokal nicht). Im Browser kommen sie aus
  `assets/fonts/inter.woff2` (`SoftStart.beginne`): ← → ↑ ↓ ↔ ↕ ▲ ▼ ◀ ▶ ● ⎇ ↺ ♪ gehen dort, ☰ nicht. Andere Symbole (☰ ✕ ◆ ★) **nie als Text, sondern
  selbst zeichnen** (`draw_line`/`draw_colored_polygon`, z. B. `TouchPad.PadButton` ☰, `StartScreen._popup_frame` ✕, `MiniRank.Mark`, `Trophy`).
- **Import läuft von selbst**: `tools/godot.js` importiert vor einem Lauf, wenn etwas neu ist (frischer Worktree, Merge, neue `class_name`, neue Bilder/Modelle/Töne;
  Zeile `IMPORT …`, im frischen Worktree ein paar Minuten, darum den ersten Lauf mit `run_in_background`). Kein eigenes `--import` davor.
- **Zeilenenden sind überall LF** (`.gitattributes`): in Skripten nichts mit `\r\n` umrechnen. In älteren Worktrees liegen noch CRLF-Dateien, bis man sie neu
  auscheckt; zeigt Git dort nach einem Import hunderte `.import` als geändert, sind es nur Zeilenenden (`git diff --stat` ist leer): nicht einzeln untersuchen, nicht committen.
- **`:=` nur bei festem Typ** (häufigster Parse-Fehler „Cannot infer the type“): Werte aus Dictionary, Array ohne Typ, `load()`, `instantiate()`, Schleifen über solche und
  `min`/`max`/`clamp`/`abs`/`lerp` immer mit Typ (`var x: float = d["a"]`) oder `minf`/`maxf`/`clampf`/`absf`/`lerpf`. Vor einer neuen Variable prüfen, ob der Name in der
  Funktion schon vorkommt. Bei vielen Parse-Fehlern nur den ersten beheben, der Rest („Could not resolve class“) folgt daraus.
- **`layers` eines sichtbaren Netzes nie direkt ändern, immer über `ShopInside.set_layers(netz, ebenen)`** (Grund steht dort). Eingebaute Namen wie `free` oder `_set` nicht als eigene Funktionsnamen nehmen (Parse-Fehler).
- Screenshots mit Fenster brauchen bei `--fixed-fps 120` lange (Spielzeit wird voll gerendert).
  Früh testen: der Fahrer ist ab ca. 3 s auf dem Wasser, `--jump-at=12` reicht.
- Für einen Trick im Test temporär Grenzwerte ändern (z. B. `RALEY_TENSION := 0.0 #TMP`) und
  **vor dem Commit zurücksetzen**.
- Änderungen an Dateien mit Edit/Write, keine eigenen Ersetzungs-Skripte (heredoc, `node -e`): Anführungszeichen, `\\` am Zeilenende
  wird dort leicht zu einem wörtlichen `\n` oder verschluckt.
- **Reflection Probes dämpfen nur über `Util.probe_dim`** (Features: `FeatureSet.dim_probe`), nie über `intensity`: seit Godot 4.8 mischt
  `intensity` unter 1 den Himmel dazu und schwächt auch das Umgebungslicht (Metall im Shop blau, Features nachts schwarz).
- „ERROR: BUG: Unreferenced static string“ beim Beenden ist Engine-Rauschen.
- **Audio-Busse nur in `default_bus_layout.tres`** anlegen – zur Laufzeit angelegte Busse sind in der
  Web-Version stumm (Ton am Handy war komplett weg). Web-Probleme zeigen Headless-Tests nicht.
- **Schleifen-Sounds im Web**: Godot schleift dort nicht selbst, sondern startet den Puffer bei jedem Ende per
  JS neu – ab dem Startpunkt von `play(from)`, mit kurzer Lücke. Darum Schleifen mit `Sfx.loop_start()` starten
  (im Web 0, sonst wiederholt sich nur ein Bruchstück), Puffer lang machen, und `playing` nicht trauen
  (eigener Zustand, siehe `Sfx._keep_loop`).
- **Mobil-Code strikt isolieren**: nur Aktionen loslassen, die er selbst gedrückt hat, nichts
  global; Web-Audio-Hacks nur auf Touch-Geräten (früher hakte sonst die Desktop-Tastatur).

## Themen-Dateien: zuerst lesen

Alle Einzelheiten (Vorgaben des Nutzers, Abläufe, Testaufrufe) stehen in `.claude/rules/`. Sie laden von selbst, sobald man eine passende Datei mit Read/Edit öffnet, **aber nicht
bei Suche oder Änderung per Shell und nicht nach dem Kürzen des Gesprächs**. Darum: **vor der Arbeit an einem Thema die Datei lesen**, wenn sie noch nicht im Kontext steht.

| Datei | Themen |
|---|---|
| `.claude/rules/strand.md` | Strand, Shop, T1/T2-Gebäude, Schuppen, Stege, Lampen, Wasserpark, Holz, Blender-Master, Export, Strand-Paket fürs Web |
| `.claude/rules/strand-leute.md` | Badegäste, Ava, Romy, Schnelli …, Feier, E-Bikes, Schuhe, Aktionen (Setzen, Türen, Bestellen), SUP und Boot fahren, Fistbump |
| `.claude/rules/tricks.md` | Tricks, Haltungen, Raley/Inverts, Handle Pass, Press, Drehen, Sprunghöhe, Rail to Rail, Anprall, Sturz, Schwimmen, Kamera |
| `.claude/rules/wetter-wasser.md` | Grafikstufen Ultra und Max (Demo-Bild), Szenarien (Optik), Himmel, Wolken, Gewitter, Wind, Wasser, Spur, Gischt, Gelände, Bäume, Schilf, Tiere, Umgebungs-NPCs |
| `.claude/rules/spielmodi.md` | Challenges, Competition, Szenario-Auswahl, Filmteam, Neustart, Punkte, Kombination, Erfolge |
| `.claude/rules/features.md` | Kicker, Slider, Pipe, Pool, Hacks, Setups, schwimmende Features, Optik der Features |
| `.claude/rules/oberflaeche.md` | Startseite, HUD, Menüs, Tastatur/Gamepad/Handy, Einstellungen, F3/F4, Setup-Editor, Sprachen, Musik, Statistik |
| `.claude/rules/web.md` | Web-Version: Ladeanzeige, Aufbau in Häppchen, Shader im Hintergrund, lokal bauen und messen |
| `.claude/rules/rangliste.md` | Online-Rangliste, Wertungs-Version, Mini-Rangliste, Name |
| `.claude/rules/figuren.md` | Kleidung, Weste, Helm, Nikolaus-Kostüm |

Dazu Anleitungen: `tools/strand/BLENDER.md` (Blender-Master, PBR, Wind, Holz), `tools/animation/ANLEITUNG.md` (Animations-Katalog, Hände), `tools/character/npc/ANLEITUNG.md` (NPC-Figuren), `setups/README.md` (Setups), `server/README.md` (Rangliste).

## Architektur (Kern)

| Datei | Inhalt |
|---|---|
| `scripts/main.gd` | Szene aufbauen, Eingabe (`_setup_input`), Spielablauf (Runde, Strafzeiten, Wenden-Wertung), Startseite öffnen/schließen, Test-Argumente |
| `scripts/rider.gd` | Fahrer: Physik (Wasser, Luft, Slider), Seilzug, Tricks und Punkte, Posen (IK am Menschen-Rig), Raley/Überschlag/Press, Sturz/Schwimmen/Deep-Water-Start, Autopilot/NPC |
| `scripts/training.gd`, `scripts/challenge.gd`, `scripts/ui/task_panel.gd` | Spielmodi: Aufgaben/Medaillen (Daten), Ablauf eines Versuchs (Platzieren, Countdown, Messen), Aufgaben-Fenster |
| `scripts/cable_system.gd` | Carrier/Seilbahn einer Anlage (Zustände IDLE, START, RUN, BRAKE, PAUSE, FETCH, HOLD, DONE); Endmast im See: `.claude/rules/features.md` |
| `scripts/features/` | `feature_set.gd` (Setups laden), `feature_part.gd` (Form = Physik = Grafik), `hacks.gd` (Hack-Erkennung/-Namen) |
| `scripts/ui/start_screen.gd` | Startseite (responsiv, Popups Einstellungen / Features & Hacks / Detail) |
| `scripts/ui/feature_preview.gd` | drehbare 3D-Vorschau eines Features/Hacks (eigene Welt) |
| `scripts/ui/touch_pad.gd`, `scripts/mobile_input.gd` | Handy: virtuelle Tasten, Neigung, Touch |
| `scripts/leaderboard.gd`, `server/` | Online-Rangliste (Wertungs-Version, Senden/Abrufen) und Cloudflare Worker + D1 (`.claude/rules/rangliste.md`) |
| `scripts/hud.gd` | HUD (Zeit, Seilzug-Anzeige mit Marke RALEY aus `Rider.RALEY_TENSION`, **Tempo** mit Marke PRESS MAX aus `Rider.DPRESS_SPEED`, Punkte), Stil (`ACCENT` grün, `PANEL`) |
| `scripts/sfx.gd`, `assets/sounds/` | Sounds; `positiv/` (Jubel), `negativ/` (Ruf beim Sturz), `feature_hit/`, `landing/` aus Videoaufnahmen |
| `tools/playback/`, `scripts/replay.gd`, `tools/website/film.mjs`/`film.gd`/`film.json`, `video/` | **Playback Editor** (lokale Browserseite, Port 8792, Knopf „🎬 Playback Editor“ im Band oder `node tools/playback/server.mjs --auf`; Anleitung `video/README.md`): links immer offen die Aufnahme-Leiste (Runde, jede Challenge, Strand-Rundgänge; Optionen nur als Schalter, Nutzervorgabe), Clips aus dem Spiel aufnehmen (Eingaben, 240 Bilder/s, am Strand 60; `Replay` nimmt auch Wetter, K, Kamera, Aktionen und F4-Werte auf – **neue Tasten oder Aktionen im Spiel dort eintragen**), ansehen, umbenennen, löschen, schneiden und als Video für **Webseite** (quer) oder **Instagram** (hochkant) erzeugen. `film.json` ist der Katalog aller Filme (`titel`, `ziel: ["web","insta"]`; Clips oder Skript-Szenen), **Fertige Videos liegen für alle Worktrees gemeinsam in `build/videos` des Haupt-Checkouts** (`tools/playback/ablage.mjs`, nicht im Git; zum Veröffentlichen der Webseite `node tools/website/pruefen.mjs --videos`), `stand.json` dort merkt sich, mit welchem Stand des Spiels ein Video entstand: **nach sichtbaren Änderungen am Spiel zeigt der Editor „veraltet“**, im Tooltip die Commit-Texte mit Einschätzung, ob es im Clip zu sehen ist (`stand.mjs`, dort auch, welche Dateien nicht zählen). **Ton**: Geräusche rechnet der Movie Maker im selben Lauf wie die Bilder mit (nie in einem eigenen Lauf, Blitze und Gäste fallen jedes Mal etwas anders; `tools/website/ton.mjs`), Musik legt `packen.py` darunter; Zeitabstände bei Tönen im Spiel darum mit `TestRun.clock()` messen, nie mit `Time.get_ticks_msec`. Clips gelten nur für die Fahrphysik, mit der sie gefahren wurden, und laufen immer mit der Kamera des Spiels |
| `scripts/anim_recorder.gd`, `tools/animation/` | **Animations-Katalog** im Browser (Port 8791): alle Tricks als echte Aufnahmen aus dem Spiel (`--anim-record=KATALOG,ID,ZIEL`, entsteht nur im Test), Vergleich zweier Stände, Zeitleiste und Kennwerte (ab wann drehen/abbrechen, Restzeit, Flugzeit, Punkte). `Rider.spin_free`/`cut_free` sind nur Anzeige dafür |
| `website/`, `tools/website/`, `.github/workflows/website.yml` | **Projekt-Webseite** (HTML/JS mit three.js, kein Bauschritt; online unter `/wakeportGame/projekt/` neben dem Spiel): je Park ein Ordner `website/parks/ID/` mit `park.json`, beliebig viele Parks. Anleitung `website/README.md`; ansehen `node tools/website/server.mjs`, prüfen `node tools/website/pruefen.mjs`. Videos (`film.mjs`) und 3D-Modelle (`export_web.gd`, `modelle.mjs`) kommen aus dem laufenden Spiel, ohne es zu ändern; Fahnen fremder Marken bekommen dort den Wakeport-Aufdruck. **Was gedreht wird: `tools/website/DREHPLAN.md`**, neue Szenen erst mit `film.mjs ID --probe` |
| `scripts/wakeboard.gd`, `shaders/boot*.gdshader*` | Board + Bindungen (Schaft knickt per Shader mit dem Schienbein); Schuh-Materialien sind für alle Bretter gemeinsam (`_mats`), damit Godot gleiche Schuhe am Desktop in einem Aufruf zeichnet: nie je Brett ändern |
| `setups/parts.json`, `setups/setup_*.json`, `setups/index.json` | Bauteil-Katalog, Feature-Setups je Terminal |

**Seilhöhe**: 10 m (`Lake.CABLE_Y`), am **T1-Ufermast 11,17 m** (`Lake.CABLE_T1_RAISE`, Mast steht höher auf dem Gelände; vom Nutzer so gewollt, auch
in der Physik; Ranglisten von T1 dabei bewusst **nicht** neu begonnen), fällt gerade zum Endmast auf 10 m ab – immer `CableSystem.cable_y(z)` benutzen, nie `CABLE_Y` direkt.

Koordinaten: Ursprung = alter Mastpunkt aus den Geodaten, T2 entlang −z (z = 0). **T2-Ufermast und Betonblock stehen wirklich bei x 2,15 / z 1,10 und x 2,40 / z 10,20** (`Lake.MAST_T2`, gleich in `tools/strand/build_mast.py`; aus amtlichem Luftbild, Kameraschwenk und Foto, vom Nutzer freigegeben; das Google-Luftbild liegt dort gut 1 m daneben, nie danach messen): das Seil ist dafür ca. 0,5° um den Endmast gedreht (`CableSystem.place_from_end`), Features, Bojen und Wenden behalten ihren Abstand zu Endmast und Seil (`mast_a_z` = Bezugspunkt, `shore_back` = Mast weiter hinten; Ranglisten vom Nutzer gewollt **nicht** neu begonnen). `s` = Abstand vom Startmast entlang des
Seils, `x` = seitlich (+ rechts mit Blick zum Endmast). Lage: 50,0122 N, 8,4773 E. Seeseite der
Bahn = lokal −x der Anlage. Alle Features stehen im Spiel 10 m weiter draußen als in den
Setup-Dateien (`FEATURE_SHIFT`) plus Mittenausgleich je Anlage (`CENTER_SHIFT`: T1 10,5 m, T2 12,5 m – im
Schnitt gleich viel Platz vorne und hinten), Endmasten 35 m weiter (`END_EXTEND`), rote Bojen 27 m vor dem
Wendepunkt. Ufer-Wende T2 bei 28 m vom Startmast (`cable.turn_a_z` in main.gd).

## Weitere Fachbegriffe (Wakeboard)

| Begriff | Bedeutung |
|---|---|
| 2-Mast-Anlage | Seil zwischen zwei Masten, ein Carrier pendelt hin und her (kein Rundkurs) |
| Carrier | Wagen am Seil, an dem die Leine mit der Handle hängt |
| Deep-Water-Start | Start aus dem Wasser liegend, Brett vorne quer |
| Kante (Heel/Toe) | Brett auf die Kante stellen = Halt quer zum Zug; Kante lösen = Driften |
| Feature / Obstacle | Hindernis im Wasser |
| Cheese Wedge | keilförmiger Kicker/Abfahrt |
| Slider | alles zum Rutschen: Box, Rail, Pipe, Ledge, Curb, Transition Rail |
| Box / Ledge / Ollie Box | breite bzw. schmale Rutschfläche |
| Rail / Pipe | Stange bzw. dickes Rohr; A-Frame = Rail mit Auf- und Abfahrt |
| Transition | konkav geschwungene Auffahrt (Curb = kurzes Modul mit Transition) |
| Uprail | ansteigendes Rail |
| Ollie | einfacher Sprung aus dem Wasser |
| Raley | Sprung mit hohem Schwung nach hinten, Körper gestreckt, Brett über Kopf |
| 180 / 360 / … | Drehung um die Hochachse |
| Frontroll / Backroll | Überschlag um die Brettlängsachse (vorwärts / rückwärts) |
| 50-50 | längs über das Feature rutschen |
| Boardslide | quer zum Feature rutschen |
| Nosepress / Tailpress | auf dem Slider Gewicht auf Nose bzw. Tail, anderes Ende in der Luft |
| Nose / Tail | vorderes / hinteres Brettende (Twin-Tip: symmetrisch) |
| Rocker | Biegung des Bretts zu den Spitzen |
| Duck-Stance | beide Füße leicht nach außen gedreht |
| Combo | mehrere Tricks direkt hintereinander |
