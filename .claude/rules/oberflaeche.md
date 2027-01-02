---
paths:
  - "scripts/ui/**"
  - "scripts/{hud,loc,music,game_settings,mobile_input,pad_fx,analytics,fullscreen,key_once}.gd"
  - "tools/i18n.js"
---

# Menüs, Steuerung, Einstellungen, Sprachen, Musik

## `scripts/ui/setup_editor.gd`

Setup-Editor (eigene Seite, Draufsicht/3D, Bauteile, Hacks, Auswahl, Speichern in `user://setups`, JSON); Reiter **Pflanzen**: auf dem Luftbild malen/radieren/Automatik zurückholen (Pinsel, Dichte, eigenes Rückgängig), speichert `setups/plants.json` (aus dem Projekt gestartet; exportiert `user://plants.json`), Spiel baut die Bepflanzung danach neu auf; Test `--screen=@editor:t2:sel=2:3d…`, Pflanzen `…:pflanzen:mitte=S,X:art=ID:malen=S,X,S2,X2:psave` (psave schreibt die Datei!)

## `scripts/ui/menu_nav.gd`

Menüs mit Tastatur/Gamepad: Menüs melden ihren Bereich an (`MenuNav.add_scope(root, stufe, erster)`; Startseite 0, Popups 10, Editor 15 passiv, Challenge-Fenster 20, Pause 30, Auswahlliste 50), Fokus wandert mit Pfeilen/Steuerkreuz/linkem Stick (Richtung, mit Wiederholung) und Tab, weißer Rahmen `focus_box()`. Leertaste/✕ = Knopf drücken (`ui_accept`, ohne Enter), Enter/PS = `menu_start`, Z/Touchpad (Druck; Godot meldet nur den Klick, keine Fingerposition) = `shuffle` (nächstes Szenario der Reihe nach, kein Zufall, Startseite und im Spiel, `main.gd _next_scenario`; Handy ☰ „Nächstes Szenario“); Ziffernreihe 1 – 9, 0, Taste links neben der 1 und ß (= rechts neben der 0; nicht auf Tastaturen mit − dort, das ist Anlagen-Tempo) = Szenario direkt, ab dem 13. mit Umschalt; Ziffernblock je Szenario eine Taste, auch Enter, +, −, * (darum dort kein Start und kein Anlagen-Tempo; `Weather.SCENARIO_KEYS`, `SCENARIO_KEYS_PAD`, Reihenfolge der Liste = nach Thema: Tag, Gewitter → Regen → Aufklaren → Nach dem Schauer, Abend → Nacht, Jahreszeiten; Nutzervorgabe, neue dort einsortieren und die Tasten in der README nachziehen), K/Share = Outfit würfeln (`outfit`, `main.gd _shuffle_outfit`: Helm, Oberteil, Weste, Hose, Brett, Bindung; Fahren und Strand, nicht auf der Startseite); R (`reset`, Steg/neuer Versuch) nur Tastatur, Esc/○ = `ui_cancel`, O/Options = `settings`, Esc/PS = `pause`. Im Spiel: ○ = Driften, Steuerkreuz = lenken/Rolle, L1/R1 = in der Luft schnelle 180 (`Rider._quick_spin`, `QUICK_SPIN_RATE`; Invert nur normales Drehtempo; Anlagen-Tempo nur Tastatur + / −, kollidierte sonst), R2 = Sprung analog (`_trig_load` = tiefster Druck), R3 + rechter Stick ↕ = Zoom (wie Mausrad = Einstellung `cam_dist`, `ChaseCamera.zoom_changed` → `main.gd _set_cam_dist`), R3 kurz tippen = Zoom auf Standard (`zoom_reset`); im Menü L1/R1 = Reiter. `scripts/pad_fx.gd`: Vibration (Landung `Rider.touched_down`, Sturz, Rumpeln, Sprung-Start, Slider, Seilzug ab 80 % der Grenze) und Lichtleiste in Seilzug-Farbe (`Input.set_joy_light`)

## `scripts/ui/help_panel.gd`

**Hilfe** (H, Pause-Fenster, Handy ☰): Fenster mit den Reitern Fahren, Tricks, Strand, Spiel; gezeichnete Tasten, ein Name, höchstens ein kurzer Satz (Nutzervorgabe: nie wieder Textblöcke; Debug-Tasten und Autopilot nur in der README). Spiel pausiert, am Strand gleich dessen Reiter (`main.gd _open_help`). Neue Taste im Spiel = Zeile in `PAGES` (Tastatur, Gamepad, Handy). Bedient sich selbst (`MenuNav` passiv). Test `--help-at=S[,REITER[,GERÄT]]`

## `scripts/ui/debug_params.gd`

Debug-Overlay **F4** (nur aus dem Projekt gestartet, nicht im Web und nicht in der Windows-Version: verstellt die Physik, Rangliste): kompaktes Panel oben rechts am Rand, feste Pixelgröße (360 px, wächst nicht mit dem Fenster), Bereich per Auswahlfeld, je Parameter eine Zeile mit Regler, Kommentar aus dem Quelltext im Tooltip, „Kopieren“ in die Zwischenablage, nichts gespeichert; Mausrad über dem Panel zoomt nicht die Kamera. Regelbare Werte sind `static var` statt `const` (z. B. `Rider.DPRESS_DRAG`); neue in `GROUPS` eintragen; `bool` wird ein Ein/Aus-Schalter (`[Skript, Name, Beschriftung]`), `debug_changed()` im Skript wendet Änderungen an. **FPS-Anzeige** unten links (FPS, ms, GPU-Zeit): bei offenem Panel immer, mit Häkchen auch danach. Test `--debug-params[=BEREICH]`

## `scripts/ui/branch_label.gd`

klein unten rechts in der Ecke: im Web die **Build-Version** (`res://version.txt`, schreibt `web.yml`, z. B. „v412 · 502fa0a“ – zeigt am Handy, ob die neue Version geladen ist), lokal am Desktop der Git-Branch (liest `.git/HEAD`, auch im Worktree). Web-Cache: `web.yml` benennt `index.pck` je Build um, `index.js?v=`, und `head_include` lädt die Seite einmal neu, wenn `build.txt` eine neuere Build-Nummer meldet

## `scripts/ui/drift_debug.gd`

Drift-Anzeigen: im Drift-Press immer ein **Balance-Bogen** über dem Fahrer (wie Tony Hawk: Nadel = Drift-Winkel, grün = bei diesem Tempo erlaubt, rot bis `DPRESS_FALL_ANG`, Bremse-Balken); mit **F3** (zusammen mit den Hitboxen) Linien am Brett auf dem Wasser: Fahrtrichtung = Bezug (weiß), Brettachse (gelb), erlaubt (grün), Grenze (rot), Seilzug (orange) + Werte

## `scripts/ui/trick_log.gd`

**F3** (nicht in der Windows-Version, Nutzervorgabe) auch: Liveprotokoll links in der Mitte am Rand (`TrickLog.add(text)`, statisch, schreibt immer, nur Spieler: Absprung, Hop, Fangzone, Landung, Slide-Beginn/-Ende mit Transfer und Kette `Rider._xfer_chain`, Tricks, Stürze, Challenge-Kette/-Fehlschlag), Debug-Text ohne Übersetzung

## `scripts/loc.gd`, `locale/`, `tools/i18n.js`

**Sprachen** (gettext, Ausgangstext = deutsche msgid): `Loc.LANGS`, `Loc.apply` (Einstellung `lang`, "" = System/Browser, sonst Englisch; Autotests Deutsch), `Loc.t`/`tn` (statisch), `Loc.dec` (Dezimalkomma), `Loc.thousands`, `Loc.is_de` (Artikel nur im Deutschen). `locale/messages.pot` + je Sprache `xx.po` (in project.godot `[internationalization]`, Fallback `de` = msgid). Sprachwechsel speichert und baut die Szene neu auf (`main.gd _change_lang`, `reload_current_scene`, danach Startseite mit offenen Einstellungen); Sprachzeile nur auf der Startseite. Datumsformate per `{tag}`/`{monat}` bzw. `{t}.{m}.{j}` (Reihenfolge je Sprache). Fehlertexte des Ranglisten-Servers (Deutsch) übersetzt der Client (`Leaderboard.SERVER_ERRORS`). Test `--set=lang=en`

## Steuerung Desktop

Steuerung Desktop (Mobil-Code darf Desktop-Eingabe nie beeinflussen, siehe CLAUDE.md, Fallstricke):
- ←/→ (A/D) lenken; in der Luft, beim Raley und auf dem Slider drehen (Slider dreht schnell).
- ↑/↓ (W/S): in der Luft **Frontroll/Backroll**; auf dem Slider **Nose-/Tailpress** (kippt entlang
  der Brettlänge, also quer bei quergestelltem Brett).
  **Press vormerken** (`Rider._prepress`, `_slider_landing_time`): bei ↑/↓ in der Luft wird die Flugbahn vorausgerechnet (Schwerkraft + Seil, alle `PREPRESS_EVERY` 0,1 s); endet sie auf einem Slider (Fangzone oder Slide-Fläche) und reicht die Zeit nicht mehr für die (restliche) Rolle (`(TAU − FLIP_LAND_TOL − |flip|) / FLIP_RATE × PREPRESS_MARGIN`), gibt es keine Rolle (bis `FLIP_PRESS_MAX` angefangene wird zurückgenommen), das Brett kippt schon in der Luft (`PREPRESS_TILT`), Landung direkt im Press. Sonst Rolle. **Keine Sperre beim Abspringen** vom Slider: ↑/↓ gehalten = gleich Rolle; nur ohne Absprung übers Ende gerutscht bleibt der Press. Sprung-Start sperrt weiter (`_flip_lock`, ↓ vom Gegenhalten).
- Leertaste: halten + loslassen = Sprung; startet auch die Anlage (dann ohne Sprung). Im Spiel kein Enter (Enter = Start nur in Menüs).
  **Nach Sturz: Leertaste halten = schwimmen, Strg = sofort weiter (−1:00), R = Steg (−2:00)** –
  angezeigt in einem Panel mit Zeitkosten (`Hud.show_recovery`) – erst nach `RECOVERY_DELAY` 5 s (main.gd, man soll den Sturz sehen) und nur, wenn man bis dahin weder schwimmt noch eine Taste drückt; weich eingeblendet (`Hud.fade_in`, auch das Challenge-Fenster)
- Strg (zur Not Alt): **Driften** – keine Kante greift: Lenken ändert die Fahrtrichtung nicht, nur der
  Seilzug zieht einen (nicht festnageln, sonst reißt das Seil); das Seil ist im Drift **keine Feder, sondern fest wie beim Kettenkarussell** (`Rider._drift_rope`: fängt nur die Bewegung vom Carrier weg weich ab, `DRIFT_ROPE_GIVE`; Radius = gedehnte Länge beim Drift-Start, wird nie länger und **zieht nie aktiv rein** (`DRIFT_ROPE_SETTLE` 0 – früheres Reinziehen fraß den Schwung nach außen); der Schwung nach außen geht über das Seil in Vorwärtsfahrt über, kein Schnalzen nach vorne), ←/→ drehen nur das Brett, Wasserwiderstand × `DRIFT_DRAG` 0.7 (leicht schneller), Brett dreht im Drift schneller (`DRIFT_SPIN`). Nur Spieler,
  Autopilot/NPC driften wie früher.
- **Esc = Pause** (`scripts/ui/pause_menu.gd`, SceneTree.paused; Fenster Weiter/Einstellungen/Hilfe/Startseite). **Einstellungen im Spiel**: Pause-Fenster bzw. ☰-Menü öffnet nur das Einstellungs-Fenster der Startseite (`StartScreen.open_settings_ingame`, ohne Menü/Kamera, Spiel bleibt pausiert, danach zurück ins Pause-Fenster bzw. ☰; `main.gd _open_settings_ingame`; Test `--settings-at=S`). Am Handy
  pausiert das offene ☰-Menü (TouchPad/MobileInput laufen mit PROCESS_MODE_ALWAYS). Test `--pause-at=S`.
- **Sprung-Start** (nur auf dem Startsteg, `Rider._step_dock_start`): ↓ halten (Handy ▼) = gegen das anfahrende Seil stemmen
  (Fahrer bleibt stehen, Seilzug steigt). Bei `DOCK_BRACE_MAX` 90 % der Seilzug-Grenze reißt das Seil los: die gedehnte Leine
  schleudert einen nach vorne, sobald die Spannung raus ist (spätestens an der Stegkante) Absprung = voller Sprung + `DOCK_YANK_LIFT`;
  +100. Vorher loslassen = ohne Sprung. Nur Spieler. **↓ ist immer der Auslöser, egal wie das Brett steht**: Stellung beim Riss
  längs zum Seil (bis 45°, `DOCK_QUER`) = **Nolli**, quer = **Raley Start** (Raley-Schwung, Brett bleibt quer bis `DOCK_RALEY_PHASE`,
  Haltung: tief auf der Kante, Brust zum Seil); Auflade-Power × Genauigkeit². Beim Gegenhalten dreht das Brett nicht zum Seil, beim Riss
  ist der Steg quer so rutschig wie längs. Challenge-Modus **Sprung-Start** (`kind: "dock"`, `jump`, `start: {dock: true}`: Steg, Anlage
  startet bei GO). Test: `--autotest --passive --hold=pitch_back@0-15[,steer_right@0-1.55]`, `--mode=sprungstart:N`.
  **Nolli-Animation** nach Fotoserie: beim Riss Oberkörper nach vorne zum Griff, Brett kippt um die Nose (Ende Richtung Seil,
  `_nolli_lead`) bis `NOLLI_ANG` ca. 60°, Tail hoch, Knie angezogen (Becken macht nur `NOLLI_PELVIS` mit); in der ersten
  Flughälfte wieder flach.
- R, + / −, C, I (Autopilot), H, M, Tab (Startseite) wie in der README. **P = Pause ohne Menü** (`PauseMenu.set_quick`, Aktion `quick_pause`): SceneTree.paused, nur „PAUSE“ oben, P weiter, Esc von dort ins Pause-Fenster; nicht, wenn das Spiel schon steht (Challenge-Countdown, Einstellungen). Terminal/Setup nur auf der Startseite.

## Steuerung Handy

Steuerung Handy: lenken mit ← / → (Standard `steer` 1 Tasten; Gyro = Neigen wählbar), Tippen = Start, **Springen nur mit der SPRUNG-Taste (links)**,
DRIFT links über SPRUNG (damit rechts gleichzeitig ▲ ▼ für den Drift-Press geht); nach Sturz Bildschirm halten = schwimmen, DRIFT = sofort weiter;
☰-Menü (Weiter, Einstellungen, Hilfe, Zurück zum Steg, Startseite, Ton, Nächstes Szenario); ☰ sitzt **links oben an der HUD-Leiste, nie darin** (`TouchPad._place_menu_button`: **links direkt unter der Leiste** (6 px Abstand), bündig mit ihrer linken Kante, keine feste Position; Aufgabenzeile, Brettzustand und Punkte-Zuwachs rücken rechts daneben (`Hud.left_right`, Aufgabenzeile bricht dann um)), Striche selbst gezeichnet (das Zeichen fehlt in der Web-Schrift). Terminal/Setup nur auf der Startseite.
**Handy hochkant** (es wird meist hochkant gespielt): HUD-Leiste **zweispaltig** (links Zeit über Punkte, rechts Seilzug über Tempo, `Hud._arrange_bar`), über die ganze Breite skaliert; Aufgabenzeile, Brettzustand und ☰ rücken unter die echte Unterkante (`Hud.bar_bottom`/`info_bottom`). Sturz-Panel hochkant zweispaltig (Taste | Aktion + Kosten darunter), Titel zweizeilig, volle Breite.

## Einstellungen

Einstellungen (`scripts/game_settings.gd`, Reiter Spiel/Fahrer/Welt/Technik/Wasser/Musik in `start_screen.gd`,
angewendet in `main.gd` `_apply_setting`): Spielmodus Runde 7:30 / 10:00 / 15:00 / Freies Fahren (keine Uhr, HUD zeigt „MODUS FREI“), Hilfen
(Einloggen, Überschlag ausdrehen; je aus +15 %), Seilzug-Grenze (nur An/Aus, damit die Rangliste fair ist; Taste G
und ☰-Menü schalten Abreißen an/aus), Brett, Stance Regular/Goofy, Helm,
Weste, Seillänge, Anlagen-Tempo, Flugzeuge, NPC, Grafik, Lautstärken (Busse Effekte/Jubel/Flugzeuge),
Kamera, Handy-Neigung. Gespeichert in user://settings.cfg [optionen]; Wetter/Uhrzeit **nicht**. **Nur Abweichungen vom Standard werden
gespeichert** (`save_file`). **Standardwert ändern**: Wert in `DEFAULTS` ändern und in `GameSettings.DEFAULT_CHANGES` eine
neue Version mit dem **alten** Wert anhängen (z. B. `2: {"cam_dist": 5.0}`) – ältere Dateien enthalten noch alle Werte; steht
dort noch der alte Standard, gilt der neue, bewusst anders eingestellte Werte bleiben (Version in [optionen] `ver`).
Test: `--set=NAME=WERT` (ohne Speichern), `--screen=@einstellungenN` (Reiter N).

## Nutzungsstatistik

**Nutzungsstatistik** (`scripts/analytics.gd`, GoatCounter-Seite `kimpixel`, Auswertung https://kimpixel.goatcounter.com): nur Web-Hauptversion (nicht lokal, PR-Vorschau, Tests), count.js wird per JavaScriptBridge geladen; Ereignisse als Pfade `Analytics.count("start/…")` (Start, `runde/ende/…`, `challenge/MODUS/ID/MEDAILLE`, `erfolg/ID`, `editor`, `geraet/…`, `spielzeit/Nmin`). Keine personenbezogenen Daten.

## Musik

**Musik** (`scripts/music.gd`, Reiter „Musik“, Kanal `Musik`): **nur lizenzfreie Spiel-Musik im Repo** (Pixabay, `assets/music/`, Quellen in `assets/music/QUELLEN.md` pflegen; bekannte Titel bräuchten Master- und Verlagsrechte). `assets/music/` hat ein `.gdignore` (nicht importiert, nicht im index.pck): lokal direkt aus dem Ordner gelesen, in der Windows-Version aus dem Ordner `musik/` neben der EXE (`Music.EXE_DIR`), im Web kopiert der Workflow die Dateien nach `music/` + `music/index.json`, das Spiel lädt per HTTPRequest nur laufenden + nächsten Titel. Dazu eigene MP3/OGG/WAV des Spielers (Desktop: nativer Dateidialog, Web: `<input type=file>` über JavaScriptBridge), Kopie nach `user://musik`. Einstellungen `music`, `music_src` (0 Spiel, 1 eigene, 2 beides), `vol_music`; gemischt abgespielt (`PROCESS_MODE_ALWAYS`), `Music.duck()` bei Jubel/Sturzruf/Countdown; Pausenmenü „Nächster Titel“; Link `Music.PLAYLIST_URL`. Tests spielen nie eigene Titel (Spiel-Musik schon): `--music=DATEI[,…]`.

## Startseite

Startseite merkt sich das **zuletzt gespielte Spiel** (Modus + Challenge-id in user://settings.cfg [game] `mode`/`task`, gespeichert bei Start und beim Verlassen der Challenge, Tests speichern nichts; `main.gd _remember_game`/`_recall_game`). Startseite: echte Szene im Hintergrund, Kamera schwenkt von der Seeseite; Menü im HUD-Stil
(Spielmodus, Terminal, Feature-Setup, Challenge und alle Einstellungen als **Auswahlboxen** `scripts/ui/select_box.gd` – Liste mit großen Zeilen direkt an der Box, am Handy per Finger scrollbar, Test `--screen=@auswahl[2]`; Einstellungen je Zeile Titel links, Auswahl/Schieber rechts; Medaillen als **Pokale** `scripts/ui/trophy.gd`; Einstellungen, Spiel starten), keine Tasten-Legende
(Enter/PS = Start, Leertaste/✕ drückt den Knopf mit Fokus, Esc/○ zurück, O/Options Einstellungen; `MenuNav`). Taste **Setup-Editor** öffnet den Editor (eigene Seite). Eigene Setups liegen in `user://setups/`
(`FeatureSet.save_user_setup`) und hängen hinten an `list_setups()`. Das Popup „Features & Hacks“ bleibt im Code, aber nicht im Menü.
Responsiv: Desktop Menü links, Handy quer breit/flach, Handy hoch unten.
