extends Node3D
## Baut die Szene auf (einfache Platzhalter-Grafik), richtet die Steuerung ein und
## führt die Simulation in fester Reihenfolge aus: Wasser → Seilbahn → Fahrer.
##
## Testoptionen (nach "--" auf der Kommandozeile):
##   --autotest        Autopilot + Autostart + Telemetrie im Log
##   --quit=SEK        nach SEK Sekunden Simulationszeit beenden
##   --next-at=SEK[,ID]  nächstes (wie Taste Z) bzw. dieses Szenario, zum Prüfen des Übergangs
##   --wetter-folge=SEK:ID;SEK:ID…  mehrere Szenario-Wechsel nacheinander (Strand: Gäste gehen und kommen, Log GÄSTE)
##   --wetter-zufall=N,BIS[,PAUSE]  Zufallstest: ab 4 s bis BIS s alle 1,5..PAUSE s (Standard 12) ein zufälliges Szenario, auch mitten
##                     in der Bewegung; am Ende Hochsommer. N = Startwert; Log WETTERFOLGE = dieselbe Folge für --wetter-folge
##   --gaeste-reagieren[=AN[,AUS]]  Strand: Gäste gehen und kommen mit dem Wetter (GuestFlow.REAGIEREN, sonst aus: sie wechseln sofort).
##                     Für alle Tests des Kommens und Gehens nötig (--wetter-folge, --wetter-zufall, --tuch-halt, --rad-halt,
##                     --strand-raster). Mit AN erst ab dieser Sekunde, ab AUS wieder aus (wie im F4-Panel umgelegt)
##   --tuch-halt=K     Strand: jeder schüttelt sein Handtuch aus und bleibt dabei bei K (0..1) stehen (Haltung ansehen)
##   --rad-halt=K      Strand: das grüne E-Bike bleibt beim Aufsteigen bei K (0..1) stehen (Haltung ansehen)
##   --zufall=N        fester Zufall: derselbe Lauf noch einmal (z. B. Bilder zu verschiedenen Zeiten desselben Ablaufs)
##   --shot=PFAD.png   Screenshot speichern (mit --shot-time=SEK) und beenden; Log „RENDER …“ = Draw Calls/Dreiecke des Bildes
##   --export-glb=PFAD Spielwelt als glTF für Blender exportieren und beenden (SceneExport, Features mit --setup=ID bzw.
##                     --export-setups=all|none; weiter mit tools/import_reference.py)
##   --bg / --fg       Fenster unsichtbar im Hintergrund (außerhalb des Bildschirms, ohne Fokus) bzw. sichtbar;
##                     --bg gilt automatisch bei jedem Testlauf (scripts/test_run.gd: --autotest, --quit, --shot, --write-movie …)
##   --mit-ton         Testläufe sind sonst stumm und ohne Musik
##   --mit-eingabe     Testläufe hören sonst nicht auf Tastatur, Maus und Gamepad (--hold und --touch-at gehen immer)
##   --cam=side|orbit  Kameramodus beim Start
##   --setup=ID        Feature-Setup aus setups/index.json (z. B. 2026-09, a, b)
##   --terminal=T1|T2  an welcher Anlage man fährt (der NPC fährt an der anderen)
##   --mobile          Handy-Steuerung erzwingen (mit --tilt=GRAD feste Neigung)
##   --touch-at=SEK,…  Test: Finger zu diesen Zeiten 0.4 s auf den Bildschirm
##   --screen[=NAME]   Startbildschirm erzwingen (NAME: Feature/Hack auswählen, z. B. "hack";
##                     @liste, @einstellungenN, @erfolge, @rangliste, @auswahl[2] = Modus- bzw. Challenge-Liste offen, @editor = Setup-Editor);
##                     normal beginnt das Spiel damit, außer bei --autotest/--shot/--view/--closeup
##   --letgo-at=SEK    Test: Seil zu dieser Zeit verlieren (ohne Sturz)
##   --jump-at=SEK     Test: zu dieser Zeit voll aufgeladen abspringen
##   --hold=AKT@T0-T1,…  Test: Eingabe-Aktion (z. B. release, steer_right) von T0 bis T1 s halten
##   --pitch=±1        Test: in der Luft ↑ (+1, Frontroll; Invert: S-Bend) bzw. ↓ (-1, Backroll) halten
##   --game-time=SEK   Test: Spielzeit (normal 450 s); im Autotest läuft dann eine Runde mit Zeit
##   --scenario=ID     Szenario (Weather.SCENARIOS, z. B. nacht, earlybird, regenbogen, nikolaus); ohne Argumente
##                     würfelt jeder Start eins aus, Tests nehmen sonst "afterhour" (18. August 19:45, sonnig)
##   --weather=ID      Wetter (sonnig, heiter, bewoelkt, bedeckt, schauer, regen, dunst, schnee)
##   --hour=H --day=T  Uhrzeit (deutsche Zeit) und Tag im Jahr
##   --plane=S[,nah|weit[,start|landung]] Test: sofort ein Jet, S m vor dem See (negativ) bzw. danach; nah = tief über dem See
##   --pike-at=SEK     Test: zu dieser Zeit springt der Hecht knapp vor dem Fahrer (Erfolg "fisch")
##   --blitz-at=S[,DIST[,GRAD]]  Test (mit --scenario=gewitter): Blitz schlägt DIST m voraus ein (Standard 20), GRAD zur Seite
##   --blitz-mast=S[,N]  Test: Blitz in einen Mast (0 T2 Ufer, 1 T2 See, 2 T1 Ufer, 3 T1 See)
##   --entry=ORT       Video/Test: Runde in voller Fahrt beginnen: dock, start, start-in, mitte, mitte-in, ende-in (-in = Richtung Steg)
##   --autopilot       Video: der Autopilot fährt (auch in Challenges), Taste I übernimmt; Ton und Tasten bleiben an
##   --bolt-at=S[@D],… Test/Video: Blitz zu dieser Zeit D m (Standard 6) rechts neben dem Fahrer, nie ein Treffer
##   --sup-at=SEK      Test: ein SUP aus der Seemitte kommt herüber, das rote Boot vertreibt ihn
##   --drop-at=S[,x,y,z[,vx,vy,vz]|,boot]  Test: Fahrer zu dieser Zeit in die Luft setzen (Standard: über den Startsteg, Erfolg "steg";
##                     boot = über das rote Boot am Liegeplatz, Erfolg "boot")
##   --ragdoll-at=S[,side|top|water[,TEMPO]]  Test: Sturz seitlich gegen das nächste Feature, von oben drauf oder ins
##                     Wasser (Standard side, 9 m/s); Log RAGDOLL (Ausdehnung/EXPLOSION, IM FEATURE), PLATSCH, TREFFER
##   --bump-at=S[,GRAD[,TEMPO]]  Test: Fahrer (ohne Seil) 1 m vor die Seitenwand des nächsten Features setzen,
##                     schräg dagegen (GRAD zur Wand, 90 = frontal, Standard 30°, 8 m/s); Log BUMP / CRASH
##   --erfolg=ID,…     Test: geheime Erfolge als erreicht zeigen (z. B. --screen=@erfolge --erfolg=fisch)
##   --lb-url=URL      Test: Rangliste über diesen Worker (z. B. lokal http://127.0.0.1:8787), --lb-name=NAME, --lb-id=32HEX
##   --dpress-hold=GRAD Test: im Drift-Press den Drift-Winkel automatisch halten, Ausgabe DPRESS …
##   --dpress=W        Test: Drift-Press fest zeigen (-1 Tailpress … +1 Nosepress), auch ohne Drift
##   --features-fest   Vergleich: Features schwimmen nicht (FeatureRaft); --docks-fest ebenso für Startdocks und Stege (FloatDock)
##   --passive         Test (mit --autotest): Fahrer ohne Autopilot und ohne Eingaben
##   --hop=±1[,N]      Test (mit --autotest): Autopilot springt auf jedem Slider gleich seitlich ab (Rail to Rail, +1 rechts; höchstens N-mal je Versuch)
##   --no-screen       ohne Startbildschirm direkt ins Spiel
##   --pause-at=SEK    Test: zu dieser Zeit pausieren (mit --shot: Bild der Pause)
##   --settings-at=SEK Test: zu dieser Zeit pausieren und die Einstellungen im Spiel öffnen (mit --shot: Bild davon)
##   --help-at=SEK[,REITER[,GERÄT]]  Test: ebenso die Hilfe (HelpPanel; Reiter 0 – 3, Gerät 0 Tastatur, 1 Gamepad)
##   --debug-params[=BEREICH]  Debug-Overlay (Parameter-Regler, im Spiel F4) gleich offen, z. B. =Strand-Licht
##   --anim-record=KATALOG.json,ID,ZIEL.json  Trick für den Animations-Katalog aufnehmen und beenden (AnimRecorder, tools/animation/ANLEITUNG.md)
##   --hitbox          Fangzonen der Slider zeigen (im Spiel: F3)
##   --zeit            Bildzeiten messen (ohne --fixed-fps starten): alle 2 s Log „ZEIT t=… Bild X ms (Y FPS), GPU Z ms“
##   --tropfen=N       Menge der Tropfen (Spray.DROPS), zum Messen
##   --spur=aus|karte  Spur auf dem Wasser (WakeTrail): ohne Spurkarte (alte Schaumspur, zum Vergleich) bzw. Karte unten links einblenden
##   --boeen=aus       Gewitter: frühere Fahnen aus Partikeln statt der räumlichen Sturmböen (Vergleich, Messen)
##   --unschaerfe=TIEFE,BEWEGUNG[,AB]  Filmaufnahmen mit Tiefen- und Bewegungsunschärfe (CameraLens; Faktoren, 1,1 = Standard, 0,0 = aus,
##                     gelten auch für die Fotos des Filmteams; AB = ab so vielen Abständen zur Figur weich, Standard 5)
##   --fotos=ORDNER    Test: Fotos des Filmteams dort als foto_N.png speichern
##   --set=NAME=WERT   Test: Einstellung setzen (ohne zu speichern), z. B. --set=goofy=true
##   --music=DATEI[,…] Test: Musik aus diesen Dateien (nichts kopiert; eigene Titel werden im Test nie gespielt)
##   --ohne-relief     Strand-Modus ohne Relief auf Holz und Beton (Vergleich); --view=… gilt mit --strand auch dort
##   --strand[=u,w]    Strand-Modus (BeachWalk) direkt starten, wahlweise an Hauskoordinaten des Shops; laufen mit --hold=pitch_front@1-3
##                     oder an einem benannten Platz (--strand=t1, BeachWalk.PLACES)
##   --strand-licht=STRAHLEN,DUNST,GLOW  Faktoren für das Licht im Strand-Modus (Weather.NEAR_*, Vergleich ohne: 0,0,0)
##   --demo-bild[=NAME=WERT,…]  Demo-Bild an (F4 „Demo-Bild“, scripts/demo_look.gd), wahlweise einzelne Werte, z. B. =GI=0,TONE=1
##   --romy=WARE       Romy zeigt im Shop immer dieses Teil und gleich (bindung, brett, helm; mit --strand)
##   --strand-paket=URL  Strand-Figuren von dort nachladen (Spiel ohne sie gestartet: --main-pack DATEI.pck, siehe scripts/beach_pack.gd)
##   --autopilot       Autopilot fährt von Anfang an (Taste I übernimmt)
##   --record=DATEI    Video: Eingaben aufnehmen (mit --fixed-fps 240, mit --strand 60, Zeitlupe --slowmo=0.25), siehe Replay
##   --replay=DATEI    Video: Aufnahme abspielen (--takeover=SEK: ab da mit --record selbst weiterfahren)
##   --mode=ID[:N]     Spielmodus (wende, kicker, slider, raley, sprungstart, drift, transfer) mit Aufgabe N (ab 1) direkt starten;
##                     mit --go=SEK: Aufgaben-Fenster zu dieser Zeit bestätigen; --mode-auto: Autopilot fährt

const RESET_DELAY := 3.0
var _lang := ""                 # verwendete Sprache (Loc), Wechsel baut die Szene neu auf
var _lang_req := ""             # Einstellung "lang" dazu ("" = automatisch)
var _lang_web := "-"            # Browser: Sprache aus dem localStorage ("-" = keine)
static var _lang_reload := false   # Szene wurde für einen Sprachwechsel neu aufgebaut: Einstellungen wieder öffnen

# Spielregeln: eine Runde dauert 7:30, es zählen die Punkte in dieser Zeit. Danach wird man
# nur noch zum Start gebracht. Abkürzungen kosten Zeit.
const GAME_TIME := 450.0
const SKIP_PENALTY := 60.0      # Strg nach Sturz: Schwimmen abbrechen, Handle sofort da
const RESET_PENALTY := 120.0    # R: zurück zum Startsteg
var _session := false           # Runde läuft (Zeit zählt)
var _game_time := GAME_TIME    # Test: --game-time=SEK
var _time_left := GAME_TIME
var _finishing := false         # Zeit um, Carrier bringt den Fahrer zum Start
var _final_score := 0
var _last_result := ""

var water: Water
var cable: CableSystem
var rider: Rider
var cam: ChaseCamera
var hud: Hud
var mobile: MobileInput
var pause_menu: PauseMenu
var help_panel: HelpPanel
var beach_pack: BeachPack        # Browser: Strand-Figuren erst bei „Strand erkunden“ laden
var drift_debug: DriftDebug     # Balance-Bogen im Drift-Press, F3: Winkel-Linien am Brett
var trick_log: TrickLog         # F3: Liveprotokoll der Tricks
var debug_params: DebugParams   # F4, nur lokal (null in der Web-Version)
var touch_pad: TouchPad         # nur am Handy
var _setups: Array = []          # aus setups/index.json
var _setup_idx := 0
var _setup_menu: OptionButton
var _setup_arg := ""
const SETTINGS := "user://settings.cfg"
# Einstellungen der Startseite (gespeichert, siehe GameSettings)
var settings := GameSettings.new()
var terrain: Terrain
var _free := false              # Freies Fahren: keine Zeit, keine Strafzeit
var _npc_on := true
var _grip_on := 1               # Seilzug-Grenze „An“ (GameSettings.GRIP_TENSION), zu der G zurückschaltet
var _swum := false              # seit dem Sturz schon geschwommen (Panel aus)
var _down_t := 0.0             # s seit dem Sturz bzw. Seilverlust (Sturz-Panel erst nach RECOVERY_DELAY)
const RECOVERY_DELAY := 5.0     # s: so lange sieht man erst den Sturz, bevor das Sturz-Panel weich einblendet
var _msaa_default := Viewport.MSAA_DISABLED
var _touch_started := false     # dieser Finger hat die Anlage gestartet (kein Sprung)
# Spielmodi (Training): Competition = Runde auf Zeit, sonst Aufgaben mit Medaillen (Challenge)
var walk := BeachWalk.new()              # Strand-Modus (zu Fuß), nur aktiv, wenn gewählt
var _strand_arg := Vector2.INF   # Test --strand[=u,w]: gleich in den Strand-Modus
var game_mode := Training.COMPETITION
var _task_idx := 0
var challenge: Challenge
var task_panel: TaskPanel
var round_panel: TaskPanel       # Competition: Ergebnis am Ende der Runde
var _comp_terminal := ""        # Terminal der Competition (Aufgaben laufen auf Terminal 2)
var _counting := false          # Countdown läuft (Competition)
var _round_over := false        # Runde zu Ende, Ergebnis-Fenster offen: kein neuer Countdown, HUD zeigt das Ergebnis
var _mode_arg := ""
var _go_at := -1.0
var mode_auto := false           # Test: im Spielmodus fährt der Autopilot (--mode-auto)

## Welche Anlage fährt der Spieler? Der NPC fährt immer an der anderen.
const TERMINALS := ["T1", "T2"]
const TERMINAL_NAMES := ["Terminal 1", "Terminal 2"]  # i18n
var terminal := "T2"
var pc: CableSystem              # Anlage des Spielers
var nc: CableSystem              # Anlage des NPC
var _terminal_menu: OptionButton
var _terminal_arg := ""
var _start := {}                 # "T1"/"T2" -> {pos, yaw, dock, mast_b}
var sfx: Sfx
var ambient: Ambient
var wildlife: Wildlife
var bathers: Bathers
var storm: Storm
var lava_fx: LavaFx
var eis_fx: EisFx
var schoko_fx: SchokoFx
var weltraum_fx: WeltraumFx
var film: FilmCrew                 # Filmteam der Challenges (rotes Boot oder FPV-Drohne)
var weather: Weather
var airplanes: Airplanes
var music: Music
var leaderboard: Leaderboard     # Online-Rangliste (Challenges, Competition)
var _plane_arg := NAN
var _plane_near := -1
var _plane_land := -1
var _load_arg := NAN
var _passive_arg := false       # Test: Fahrer ohne Autopilot, ohne Eingaben
var _hop_arg := 0.0             # Test: Autopilot springt auf jedem Slider seitlich ab (--hop=±1[,N], Rail to Rail)
var _hop_n := 99
var _weather_arg := ""
var _scenario_arg := ""
var _hour_arg := NAN
var _day_arg := 0
var start_screen: StartScreen
var _screen_arg := false
var _no_screen := false
var _screen_select := ""

var cable_t1: CableSystem
var features: FeatureSet
var npc: Rider
var _npc_crash_t := 0.0
var beach_npc: Rider             # Strand-Modus: fährt auf der eigenen Anlage, damit auf beiden Bahnen etwas los ist
var buoys: TurnBuoys
var beach: Beach

# Wende-Wertung: wer die Wende schafft, ohne abzusinken, bekommt Punkte
var _turn_active := false
var _turn_end := 1.0
var _turn_sank := false          # in der Wende abgesoffen -> keine Punkte
var _turn_around := false
var _crash_t := 0.0
var _max_tension := 0.0

var _test_log := false
var _quit_after := 0.0
var _shot_path := ""
var _export_path := ""           # --export-glb=PFAD: Spielwelt als glTF für Blender (SceneExport)
var _export_setups := ""         # --export-setups=all|none: Features aller bzw. keiner Setups (sonst das gewählte)
var _shot_time := 3.0
var _shot_taken := false
var _cam_arg := ""
var _view_arg := PackedFloat32Array()
var _lane_arg := NAN
var _crash_at := -1.0          # Test: Sturz zu dieser Zeit auslösen
var _pike_at := -1.0           # Test: Hecht springt zu dieser Zeit knapp vor dem Fahrer
var _blitz_mast := PackedFloat64Array() # Test: Zeit, Mast (Storm.strike_mast)
var _blitz_at := PackedFloat64Array()   # Test: Zeit, Abstand, Winkel (Storm.strike_ahead)
var _bolt_at: Array = []        # Test: [Zeit, Abstand] – Blitz neben dem Fahrer (--bolt-at)
var _autopilot_arg := false     # Video: Autopilot fährt von Anfang an (--autopilot; Taste I übernimmt)
var _entry := ""                # Video/Test: Einstieg in voller Fahrt (--entry, siehe _apply_entry)
const ENTRY_AFTER_TURN := 12.0  # m nach einer Wende (Einstieg start, ende-in)
const ENTRY_BEFORE_TURN := 50.0 # m vor der Ufer-Wende (Einstieg start-in)
var _sup_at := -1.0            # Test: ein SUP aus der Seemitte kommt zu dieser Zeit herüber
var _drop_at := -1.0           # Test: Fahrer zu dieser Zeit an _drop_pos in die Luft setzen
var _drop_vel := Vector3(0.0, 1.0, -3.0)   # Test: Geschwindigkeit dabei (4.–6. Wert nach der Lage)
var _drop_pos := Vector3.INF   # Test: wohin (INF = über den Startsteg)
var _in_boat := false          # Fahrer ist gerade im roten Boot (Erfolg "boot" nur beim Hineinkommen melden)
var _letgo_at := -1.0          # Test: Seil zu dieser Zeit verlieren
var _ragdoll_at := -1.0        # Test: Fahrer zu dieser Zeit gegen ein Feature bzw. ins Wasser werfen (Sturz)
var _bump_at := -1.0           # Test: Fahrer zu dieser Zeit schräg gegen die Seite eines Features fahren lassen
var _bump_angle := 30.0        # Grad zur Wand (90 = frontal)
var _bump_speed := 8.0         # m/s
var _ragdoll_kind := "side"    # side = seitlich gegen das nächste Feature, top = von oben drauf, water = ins Wasser
var _ragdoll_speed := 9.0
var _ragdoll_t := -1.0         # Test: Zeit seit dem Wurf (Log), -1 = aus
var _pause_at := -1.0           # Test: zu dieser Zeit pausieren (und Screenshot)
var _next_id := ""
var _wetter_folge: Array = []    # Test: [[SEK, ID], …]
var _next_at := NAN              # Test: Szenario-Wechsel (wie Z)
var _help_at := PackedStringArray()   # Test: [Zeit, Reiter, Gerät] der Hilfe
var _settings_at := -1.0        # Test: zu dieser Zeit die Einstellungen im Spiel öffnen
var _debug_page := ""
var _anim_record := ""          # Test: Trick für den Animations-Katalog aufnehmen (--anim-record)
var _debug_params_arg := false  # Test: Debug-Overlay gleich offen (--debug-params)
var _hitbox_arg := false        # Test: Fangzonen der Slider zeigen
var _zeit := false              # Test --zeit: Bildzeiten ins Log (ZEIT …)
var _zeit_t := 0                # µs: Beginn des Messfensters
var _zeit_n := 0
var _zeit_gpu := 0.0            # Summe der Rechenzeit der Grafikkarte (ms)
var _set_args: Array[String] = []   # Test: --set=NAME=WERT
var _music_args := PackedStringArray()   # Test: --music=DATEI[,DATEI]
const FILM_FOCUS := 25.0        # m: bis hier stellt eine Filmaufnahme auf die Figur scharf (--unschaerfe)
var _hold: Array = []           # Test: [Aktion, von, bis] (--hold)
var replay := Replay.new()      # Video: Eingaben aufnehmen/abspielen (--record, --replay)
var _jump_at := -1.0           # Test: zu dieser Zeit abspringen
var _peak_y := 0.0             # Test-Ausgabe: größte Höhe des laufenden Sprungs
var _test_dpress_hold := INF  # Test: Drift-Winkel im Press automatisch halten (--dpress-hold=GRAD)
var _test_dpress := INF       # Test: Drift-Press fest (--dpress)
var _test_pitch := 0.0         # Test: ↑/↓ in der Luft
var _touch_at: Array[float] = []   # Test: Finger auf den Bildschirm
var _closeup := Vector3.INF     # Testkamera relativ zum Fahrer
var _closeup_look := Vector3(0, 1.1, 0)   # Blickpunkt relativ zum Fahrer (optional 4.-6. Wert)
var _elapsed := 0.0
var _log_t := 0.0


## Im Browser in Häppchen mit Ladeseite (SoftStart), sonst in einem Zug.
func _ready() -> void:
	SoftStart.beginne(self)
	await _build_game()
	await SoftStart.fertig(self, weather, settings, features)


func _build_game() -> void:
	add_child(preload("res://scripts/key_once.gd").new(), false, Node.INTERNAL_MODE_BACK)
	_setup_input()
	_parse_args()
	replay.game = self
	if replay.active():
		replay.early_seed()                  # Video: Zufall wie bei der Aufnahme (Gäste, NPC, Hecht …)
	_lang = _initial_lang()
	_background_window()
	TestRun.start()
	Analytics.init()                        # Nutzungsstatistik (nur Web-Hauptversion)
	await SoftStart.schritt(0.02, tr("Gelände und Wald"))
	_build_environment()
	Geo.ensure_loaded()
	terrain = Terrain.new()
	add_child(terrain)
	await terrain.build()
	await SoftStart.schritt(0.35, tr("Strand"))
	beach = Beach.new()
	add_child(beach)
	await beach.build()

	await SoftStart.schritt(0.58, tr("Fahrer und Features"))
	water = Water.new()
	add_child(water)
	BeachSups.water = water
	water.sun = weather.sun
	water.env = weather.env
	cable = CableSystem.new()
	cable.place_from_end(Lake.MAST_T2, Vector3(0.0, 0.0, Lake.MAST_B_Z), -Lake.MAST_B_Z)
	add_child(cable)
	cable.turn_a_z = -28.0          # Ufer-Wende T2: 6 m weiter draußen (mehr Abstand zum Ufer)
	# Nachbaranlage T1 mit einem NPC-Fahrer (startet vom T1-Schwimmsteg)
	cable_t1 = CableSystem.new()
	cable_t1.place_between(Geo.masts["t1_start"], Geo.masts["t1_end"])
	cable_t1.shore_y = Lake.CABLE_Y + Lake.CABLE_T1_RAISE
	var dc := Geo.rel_to_game(21.9, -29.5)
	var npc_start := Vector3(dc.x + 1.5, Lake.DOCK_T1_Y, dc.y)
	var npc_local_z := (cable_t1.transform.affine_inverse() * npc_start).z
	cable_t1.start_z = npc_local_z - 9.0
	cable_t1.turn_a_z = npc_local_z - 16.0
	add_child(cable_t1)
	for i in 2:
		var c: CableSystem = [cable, cable_t1][i]
		water.set_cable(i, c.transform * Vector3(0.0, c.shore_y, c.mast_a_z + c.shore_back), c.transform * Vector3(0.0, Lake.CABLE_Y, c.mast_b_z))
	await SoftStart.schritt(0.6)
	rider = Rider.new()
	rider.test_pitch = _test_pitch
	rider.test_dpress = _test_dpress
	rider.test_dpress_hold = _test_dpress_hold
	rider.water = water
	rider.cable = cable
	add_child(rider)
	# Drift-Anzeigen: Balance-Bogen im Drift-Press, mit F3 Winkel-Linien am Brett
	drift_debug = DriftDebug.new()
	drift_debug.rider = rider
	add_child(drift_debug)
	trick_log = TrickLog.new()              # F3: Liveprotokoll der Tricks links in der Mitte
	add_child(trick_log)
	water.follow = rider

	# Hindernisse beider Terminals aus den Setup-Dateien (modular, siehe setups/)
	buoys = TurnBuoys.new()
	buoys.water = water
	add_child(buoys)
	buoys.add_cable(cable)
	buoys.add_cable(cable_t1)

	await SoftStart.schritt(0.64)
	features = FeatureSet.new()
	features.reflections = int(settings.values["quality"]) >= 1 and not SoftStart.an   # im Browser erst mit dem ersten Bild (SoftStart.fertig)
	features.floating = _export_path == ""
	add_child(features)
	_setups = FeatureSet.list_setups()
	_setup_idx = _initial_setup()
	features.load_setup(_setups[_setup_idx]["file"], {"T1": cable_t1, "T2": cable}, _s_offset())
	rider.features = features
	water.features = features

	await SoftStart.schritt(0.66)
	npc = Rider.new()
	npc.water = water
	npc.features = features
	npc.cable = cable_t1
	npc.is_npc = true
	npc.autopilot = true
	npc.vest_color = Color(0.15, 0.45, 0.95)
	npc.model_path = "res://assets/characters/guest_m.glb"
	npc.shirt_color = Color(0.85, 0.85, 0.82)
	npc.shorts_color = Color(0.1, 0.1, 0.12)
	npc.board_design = 4               # "Dots" aus der Brett-Bibliothek
	npc.helmet_design = 2
	add_child(npc)
	# Startplätze beider Anlagen (Startsteg, Blickrichtung, Steg-Fläche, Endmast)
	_start["T2"] = {"pos": Rider.START_POS, "yaw": 0.0, "dock": Rect2(Lake.DOCK_MIN, Lake.DOCK_MAX - Lake.DOCK_MIN), "run": Lake.DOCK_RUN,
		"mast_b": Vector3(0.0, 0.0, Lake.MAST_B_Z)}
	_start["T1"] = {"pos": npc_start, "yaw": cable_t1.rotation.y, "dock": Rect2(dc.x - 3.5, dc.y - 2.2, 7.0, 4.4),
		"mast_b": Geo.masts["t1_end"]}
	npc.grabbed.connect(func() -> void: nc.resume())
	npc.crashed.connect(func(reason: String) -> void:
		if _test_log:
			var l := nc.transform.affine_inverse() * npc.pos
			print("NPC CRASH: ", reason, " local x=%.2f s=%.2f y=%.2f" % [l.x, nc.mast_a_z - l.z, npc.pos.y]))
	npc.trick_landed.connect(func(trick: String, pts: int) -> void:
		if _test_log:
			print("NPC TRICK: ", trick, " +", pts))
	rider.jumped.connect(func(info: Dictionary) -> void:
		_peak_y = rider.pos.y
		if _test_log:
			print("ABSPRUNG %s: Seilzug %d N, %.1f km/h, Ladung %.2f, vy %.2f m/s" % [
				"RALEY" if info["raley"] else "Ollie", roundi(info["tension"]), info["speed"] * 3.6, info["load"], info["vy"]]))
	rider.jump_landed.connect(func(info: Dictionary) -> void:
		if _test_log:
			print("FLUG %s: %.2f s, Höhe %.2f m" % [info["name"], info["air_time"], _peak_y]))
	rider.crashed.connect(_on_crashed)
	rider.rope_lost.connect(_on_crashed)
	rider.body_splashed.connect(func(k: float) -> void:
		if _test_log:
			print("PLATSCH %.2f at %s" % [k, rider.pos.snapped(Vector3.ONE * 0.1)]))
	rider.body_hit.connect(func(k: float) -> void:
		if _test_log:
			print("TREFFER %.2f at %s" % [k, rider.pos.snapped(Vector3.ONE * 0.1)]))
	rider.grabbed.connect(func() -> void:
		pc.resume()
		if _test_log:
			print("HANDLE GEGRIFFEN at ", rider.pos.snapped(Vector3.ONE * 0.1)))
	rider.trick_landed.connect(_on_trick)
	rider.restarted.connect(_forget_run)
	rider.wall_bumped.connect(func(k: float) -> void:
		if _test_log:
			print("BUMP abgefangen %.2f at %s" % [k, rider.pos.snapped(Vector3.ONE * 0.1)]))
	rider.sank.connect(func() -> void:
		if _test_log:
			print("ABGESOFFEN at t=%.1f" % _elapsed)
		if _turn_active:
			_turn_sank = true
		hud.show_trick(tr("Abgesoffen!")))
	rider.skipped.connect(func() -> void:
		_penalty(SKIP_PENALTY)
		cam.snap())                      # Kamera springt mit dem Fahrer unters Seil, kein Schwenk

	cam = ChaseCamera.new()
	cam.far = 6000.0
	cam.rider = rider
	cam.water = water
	add_child(cam)
	cam.current = true
	CameraLens.for_film(self, _film_focus)
	# Zoom im Spiel = Einstellung „Kamera-Abstand“ (Mausrad, R3 + rechter Stick; R3 kurz = Standard)
	cam.zoom_changed.connect(func(d: float) -> void: _set_cam_dist(snappedf(d, ChaseCamera.DIST_STEP)))
	cam.zoom_reset.connect(func() -> void: _set_cam_dist(float(settings.default_of("cam_dist"))))
	if _cam_arg == "side":
		cam.cycle_mode()
		cam.cycle_mode()
	elif _cam_arg == "orbit":
		cam.cycle_mode()

	await SoftStart.schritt(0.67)
	hud = Hud.new()
	add_child(hud)
	_terminal_menu = hud.add_menu_choice("Terminal", TERMINAL_NAMES, 0, _on_terminal_menu)
	var names: Array = []
	for e: Dictionary in _setups:
		names.append(Loc.setup_name(str(e["name"])))
	_setup_menu = hud.add_menu_choice("Feature-Setup", names, _setup_idx, _select_setup)
	# Handy/Tablet: Tippen = Start bzw. Sprung, Neigen = lenken
	mobile = MobileInput.new()
	add_child(mobile)
	mobile.ui_blockers = [_setup_menu.get_parent(), _setup_menu.get_popup(), _terminal_menu.get_popup()]
	if mobile.active:
		hud.set_mobile()
		mobile.touch_down.connect(_on_touch_down)
		mobile.touch_up.connect(_on_touch_up)
		# virtuelle Tasten ▲ ▼ DRIFT und Menü ☰
		touch_pad = TouchPad.new()
		touch_pad.process_mode = Node.PROCESS_MODE_ALWAYS     # Menü bedienbar, auch während der Pause
		mobile.process_mode = Node.PROCESS_MODE_ALWAYS
		touch_pad.hud = hud
		add_child(touch_pad)
		mobile.pad = touch_pad
		touch_pad.menu_action.connect(_on_pad_menu)
		touch_pad.menu_toggled.connect(func(open: bool) -> void: get_tree().paused = open or challenge.counting)   # ☰ im Countdown zu: steht weiter bis GO
	await SoftStart.schritt(0.68, tr("Tiere und Gäste"))
	sfx = Sfx.new()
	sfx.rider = rider
	sfx.people = beach.people
	sfx.haptics = mobile.active
	sfx.haptics_off = func() -> bool: return start_screen != null and start_screen.visible
	add_child(sfx)
	# Leben am See: laufende Steuermänner, wartende Fahrer, SUPs, Hecht
	await SoftStart.schritt(0.72)
	ambient = Ambient.new()
	ambient.beach = beach
	ambient.water = water
	ambient.features = features
	ambient.sfx = sfx
	ambient.player = rider
	add_child(ambient)
	ambient.build()
	# Tiere je nach Jahreszeit und Badegäste an heißen Tagen (folgen dem Wetter/Szenario)
	await SoftStart.schritt(0.75)
	wildlife = Wildlife.new()
	wildlife.water = water
	wildlife.features = features
	wildlife.player = rider
	add_child(wildlife)
	wildlife.build()
	bathers = Bathers.new()
	bathers.water = water
	bathers.features = features
	bathers.player = rider
	add_child(bathers)
	storm = Storm.new()                       # Szenario Gewitter: Blitze (ganz selten ein Volltreffer)
	storm.weather = weather
	storm.sfx = sfx
	storm.water = water
	storm.player = rider
	storm.walk = walk
	storm.cables = [cable, cable_t1]
	add_child(storm)
	lava_fx = LavaFx.new()                    # Szenario Lava: Flammen, Glut, Qualm (entsteht erst bei Bedarf)
	lava_fx.weather = weather
	lava_fx.water = water
	lava_fx.terrain = terrain
	lava_fx.sfx = sfx
	lava_fx.riders = [rider, npc]
	add_child(lava_fx)
	eis_fx = EisFx.new()                      # Nikolaus-Session: Treibeis, Splitter, Eiszapfen (entsteht erst bei Bedarf)
	eis_fx.weather = weather
	eis_fx.water = water
	eis_fx.sfx = sfx
	eis_fx.riders = [rider, npc]
	add_child(eis_fx)
	schoko_fx = SchokoFx.new()                # Schoko-See: Streusel, Lutscher, Donuts (entsteht erst bei Bedarf)
	schoko_fx.weather = weather
	schoko_fx.water = water
	schoko_fx.terrain = terrain
	schoko_fx.buoys = buoys
	schoko_fx.sfx = sfx
	schoko_fx.riders = [rider, npc]
	add_child(schoko_fx)
	weltraum_fx = WeltraumFx.new()            # Weltraum: Glashelme, Kristalle, Felsbrocken, Ufos (entsteht erst bei Bedarf)
	weltraum_fx.weather = weather
	weltraum_fx.water = water
	weltraum_fx.terrain = terrain
	weltraum_fx.buoys = buoys
	weltraum_fx.sfx = sfx
	weltraum_fx.riders = [rider, npc]
	add_child(weltraum_fx)
	await SoftStart.schritt(0.76)
	var season := func() -> void:
		ambient.apply_season(weather)
		wildlife.apply_season(weather)
		bathers.apply_season(weather)
		storm.apply_season(weather)
		lava_fx.apply_season(weather)
		eis_fx.apply_season(weather)
		schoko_fx.apply_season(weather)
		if airplanes:                          # beim ersten Mal gibt es sie noch nicht, dann unten
			weltraum_fx.apply_season(weather)
		features.apply_season(weather)
		get_tree().call_group(WaterPark.KIND, "apply_season", weather)
	weather.changed.connect(season)
	weather.changed.connect(_update_costume)
	var lampen := BeachLamps.new()
	beach.add_child(lampen)
	lampen.setup(beach, weather)
	season.call()
	wildlife.grebe_sneaked.connect(func() -> void:
		hud.show_trick(tr("Was ein Frechdachs!"))
		_unlock_achievement("frechdachs"))
	wildlife.swans_love.connect(func() -> void:
		hud.show_trick(tr("Schwanenliebe"))
		_unlock_achievement("schwanenliebe"))
	storm.struck.connect(func() -> void:
		_unlock_achievement("blitz"))
	bathers.splashed.connect(func() -> void:
		hud.show_trick(tr("Badegast nass gespritzt!"))
		_unlock_achievement("badegast"))
	rider.jumped.connect(func(info: Dictionary) -> void:
		if info.get("raley", false) and wildlife.cranes_overhead():
			hud.show_trick(tr("Zugvogel!"))
			_unlock_achievement("zugvogel"))
	await SoftStart.schritt(0.78)
	film = FilmCrew.new()
	film.game = self
	add_child(film)
	film.build()
	# Einflugschneise Frankfurt: Jets im Landeanflug über dem See
	airplanes = Airplanes.new()
	airplanes.jet_sound = sfx.make_jet_loop()
	add_child(airplanes)
	weltraum_fx.airplanes = airplanes
	weltraum_fx.apply_season(weather)
	if not is_nan(_plane_arg):
		airplanes.spawn_at(_plane_arg, _plane_near, _plane_land)
	cam.doppler_tracking = Camera3D.DOPPLER_TRACKING_IDLE_STEP
	ambient.pike_hit.connect(func() -> void:
		hud.show_trick(tr("Hecht erwischt!"))
		_unlock_achievement("fisch"))
	# SUP aus der Seemitte zu nah an der Bahn: rotes Boot fährt raus und schickt ihn zurück
	ambient.sup_intruding.connect(film.chase)
	film.sup_chased.connect(ambient.send_back)
	ambient.sup_splashed.connect(func() -> void:
		hud.show_trick(tr("SUP nass gespritzt!"))
		_unlock_achievement("sup"))
	ambient.insect_eaten.connect(func() -> void:
		hud.show_trick(tr("Igitt – Insekt verschluckt!"))
		_unlock_achievement("insekt"))
	rider.pool_trick.connect(func(info: Dictionary) -> void:
		if _test_log:
			print("POOL %s" % info))
	rider.pool_bomb.connect(func() -> void:
		hud.show_trick(tr("Arschbombe!"))
		_unlock_achievement("arschbombe"))
	rider.landed_on_dock.connect(func() -> void:
		hud.show_trick(tr("Steg-Landung!"))
		_unlock_achievement("steg"))
	settings.no_save = not OS.get_cmdline_user_args().is_empty() or TestRun.active()
	if not _test_log:
		settings.load_file(mobile.active)     # Tests laufen immer mit Standardwerten
		if _lang_web != "-" and settings.values["lang"] != _lang_web:   # Browser: Sprache aus dem localStorage gilt
			settings.values["lang"] = _lang_web
			settings.save_file()
	Wood.set_look(int(settings.get_v("wood")))
	Terrain.OLD_TREES = int(settings.get_v("trees")) == 1
	Terrain.debug_changed()
	if Weather.is_special(str(settings.get_v("scenario"))):      # aus der Zeit, als sie noch in der Auswahl standen
		settings.set_v("scenario", "")
	if OS.get_cmdline_user_args().is_empty() and str(settings.get_v("scenario")) != "":
		weather.set_scenario(str(settings.get_v("scenario")))   # fest gewähltes Szenario
	# eigene Musik des Spielers (an/aus kommt mit den Einstellungen)
	music = Music.new()
	music.enabled = false
	music.no_save = settings.no_save   # Tests: keine eigenen Titel, nichts kopieren
	add_child(music)
	if not _music_args.is_empty():
		music.add_paths(_music_args)
	leaderboard = Leaderboard.new()
	add_child(leaderboard)
	_apply_terminal(_initial_terminal())
	walk.game = self
	walk.mobile = mobile
	add_child(walk)
	await SoftStart.schritt(0.79)
	_build_start_screen()
	# Pause (Esc): Spiel anhalten, Fenster mit Weiter / Hilfe / Startseite
	beach_pack = BeachPack.new()
	add_child(beach_pack)
	pause_menu = PauseMenu.new()
	pause_menu.music = music
	pause_menu.can_pause = func() -> bool: return not start_screen.visible and (hud.visible or walk.active) and not task_panel.is_open() and not round_panel.is_open() and not hud._count.visible
	help_panel = HelpPanel.new()
	help_panel.mobile = mobile.active
	help_panel.closed.connect(_close_settings_ingame)
	add_child(help_panel)
	pause_menu.help_pressed.connect(_open_help.bind("pause"))
	pause_menu.settings_pressed.connect(_open_settings_ingame.bind("pause"))
	start_screen.ingame_closed.connect(_close_settings_ingame)
	pause_menu.home_pressed.connect(_open_start_screen)
	add_child(pause_menu)
	if Fullscreen.available():
		add_child(Fullscreen.new())    # F11 / Alt+Enter: Vollbild
	# Debug-Overlay (F4, nur lokal): Parameter live mit Schiebereglern justieren
	if DebugParams.available():
		debug_params = DebugParams.new()
		debug_params.rider = rider
		debug_params.walk = walk
		add_child(debug_params)
		if _debug_params_arg:
			debug_params.toggle()
			if _debug_page != "":
				debug_params.open_page(_debug_page)
	# unten rechts: Build-Version (Web) bzw. Git-Branch (lokal) – welche Version/welcher Checkout läuft
	var branch_label: GDScript = preload("res://scripts/ui/branch_label.gd")
	if branch_label.available():
		add_child(branch_label.new())
		hud._debug.offset_bottom -= branch_label.HEIGHT
	await SoftStart.schritt(0.8)
	# Spielmodi: Aufgaben-Fenster und Ablauf
	task_panel = TaskPanel.new()
	task_panel.mobile = mobile.active
	task_panel.leaderboard = leaderboard
	task_panel.open_changed = func(open: bool) -> void:
		mobile.ui_mode = open or start_screen.visible
		if touch_pad:
			mobile.release_pad()
			touch_pad.visible = not open and not start_screen.visible
	add_child(task_panel)
	# Competition: Ergebnis am Ende der Runde (im Spiel, gleiches Fenster wie die Challenges)
	round_panel = TaskPanel.new()
	round_panel.mobile = mobile.active
	round_panel.leaderboard = leaderboard
	round_panel.open_changed = task_panel.open_changed
	round_panel.go_pressed.connect(func() -> void:
		if not replay.defer_again():
			_play_again())
	round_panel.home_pressed.connect(func() -> void:
		round_panel.close()
		_open_start_screen())
	add_child(round_panel)
	challenge = Challenge.new()
	challenge.game = self
	challenge.panel = task_panel
	challenge.home_requested.connect(_open_start_screen)
	add_child(challenge)
	# Menüs mit Tastatur/Gamepad bedienen (Fokus wandern, Knopf drücken)
	var nav := MenuNav.new()
	nav.touch = mobile.active
	add_child(nav)
	# Gamepad: Vibration und Lichtleiste (Farbe des Seilzugs)
	var pad_fx := PadFx.new()
	pad_fx.rider = rider
	pad_fx.active = func() -> bool: return not start_screen.visible and not walk.active and not get_tree().paused
	add_child(pad_fx)
	if _quit_after > 0.0 and _mode_arg != "":   # Spielmodi stehen im Ergebnis-Fenster: Zeit inkl. Pause
		get_tree().create_timer(_quit_after + 3.0, true).timeout.connect(get_tree().quit)
	if _shot_path != "" and _mode_arg != "" and not _screen_arg:   # Spielmodus steht im Fenster: Zeit inkl. Pause
		get_tree().create_timer(_shot_time, true).timeout.connect(_take_shot)
	if _go_at > 0.0:                         # Test: Aufgaben-Fenster bestätigen (läuft auch in der Pause)
		get_tree().create_timer(_go_at, true).timeout.connect(func() -> void:
			if task_panel.is_open():
				task_panel.go_pressed.emit())
	await SoftStart.schritt(0.8)
	_msaa_default = get_viewport().msaa_3d
	settings.changed.connect(_apply_setting)
	if _hitbox_arg:
		features.show_hitboxes = true
		drift_debug.show_lines = true
		trick_log.visible = true
	replay.apply_settings(settings)          # Wiedergabe: Einstellungen der Aufnahme (vor --set)
	if TestRun.silent():
		settings.values["music"] = false
	for a: String in _set_args:
		var kv := a.split("=", true, 1)
		if kv.size() == 2 and settings.values.has(kv[0]):
			var t := typeof(GameSettings.DEFAULTS[kv[0]])
			settings.values[kv[0]] = kv[1] if t == TYPE_STRING else type_convert(str_to_var(kv[1]), t)   # Text: wie geschrieben
	settings.emit_all()
	if start_screen and not _set_args.is_empty():
		start_screen.sync_settings()         # Menü zeigt auch die Werte aus --set
	if _view_arg.size() == 6:
		# Testansicht: feste Kamera (x,y,z -> Blickpunkt x,y,z)
		cam.set_process(false)
		cam.global_position = Vector3(_view_arg[0], _view_arg[1], _view_arg[2])
		cam.look_at(Vector3(_view_arg[3], _view_arg[4], _view_arg[5]), Vector3.UP)
		hud.visible = false
	_reset()

	if _test_log:
		rider.autopilot = not _passive_arg
		rider.test_hop = _hop_arg
		rider.test_hops = _hop_n
		rider.auto_lane = _lane_arg
		if _game_time != GAME_TIME:
			_start_run()
		else:
			pc.start()
	if _anim_record != "":
		var rec := AnimRecorder.new(_anim_record)
		rec.rider = rider
		add_child(rec)
	if _export_path != "":
		_export_scene.call_deferred()
		return
	if _strand_arg != Vector2.INF:
		if BeachPack.missing():
			beach_pack.fetch(_enter_beach.bind(_strand_arg))
		else:
			await _enter_beach(_strand_arg)
		_begin_replay()
		return
	# Das Spiel beginnt mit dem Startbildschirm (Testläufe gehen direkt ins Spiel)
	if not _screen_arg and not _no_screen and not _test_log and _shot_path == "" and _view_arg.is_empty() and _closeup == Vector3.INF and _mode_arg == "":
		_screen_arg = true
	if _mode_arg == "":
		_recall_game()                     # zuletzt gespieltes Spiel auf der Startseite vorauswählen
	if _mode_arg != "":
		var mi := _mode_arg.split(":")
		game_mode = mi[0]
		_task_idx = (mi[1].to_int() - 1) if mi.size() > 1 else 0
		if not _screen_arg:
			_enter_training()
	if _lang_reload:                         # nach Sprachwechsel: Startseite mit offenen Einstellungen
		_lang_reload = false
		_screen_arg = true
		_screen_select = "@einstellungen"
	if _screen_arg:
		_open_start_screen()
		if _screen_select != "":
			start_screen.select_by_name(_screen_select)
		if _shot_path != "":
			get_tree().create_timer(_shot_time, true).timeout.connect(_take_shot)
	_begin_replay()
	if _entry != "" and not _screen_arg:
		_apply_entry()                         # vor dem ersten Bild, sonst liefe am Steg schon der Countdown an


## Video: Aufnahme bzw. Wiedergabe und Einblendungen (nur mit den Argumenten dafür).
func _begin_replay() -> void:
	add_child(replay)
	if FilmOverlay.wanted():                 # Video: Texte, Kamerafahrt, HUD aus (--film-text, --cam, --hud=off)
		var fo := FilmOverlay.new()
		fo.game = self
		add_child(fo)
	if OS.get_cmdline_user_args().has("--dbg-parts"):
		for p: FeaturePart in features.parts:
			print("PART ", p.display_name, " ", p.part_id, " ", p.global_position.snapped(Vector3.ONE * 0.1), " len ", p.length, " yaw ", snappedf(p.global_rotation.y, 0.01))
	if replay.active():
		replay.begin(settings)
		if touch_pad and replay.replay_path != "":
			touch_pad.show_held = true          # Video am Handy: Fingertipps auf den Tasten zeigen
	if _autopilot_arg:
		mode_auto = true
		rider.autopilot = true


## Einstieg --entry (Video/Test): die Runde beginnt nicht am Steg, sondern in voller Fahrt an einer Stelle der Bahn.
## start = nach der Ufer-Wende Richtung Endmast, start-in = vor der Ufer-Wende Richtung Steg, mitte/mitte-in = Mitte der
## Bahn, ende-in = nach der Wende am Endmast Richtung Steg; dock = wie immer am Steg (mit Countdown).
func _apply_entry() -> void:
	if _entry == "dock" or challenge.active:
		return
	var a := pc.mast_a_z - pc.turn_a_z         # Ufer-Wende (Abstand vom Startmast)
	var b := pc.mast_a_z - pc.turn_b_z         # Wende am Endmast
	var m := (a + b) * 0.5
	var spots := {"start": [a + ENTRY_AFTER_TURN, true], "start-in": [a + ENTRY_BEFORE_TURN, false],
		"mitte": [m, true], "mitte-in": [m, false], "ende-in": [b - ENTRY_AFTER_TURN, false]}
	if not spots.has(_entry):
		push_warning("--entry: unbekannt '%s' (dock, start, start-in, mitte, mitte-in, ende-in)" % _entry)
		return
	var out: bool = spots[_entry][1]
	var s := _entry_free(spots[_entry][0], out)
	_start_run()
	Challenge.place_at(pc, rider, s, out, 0.0, pc.max_speed)
	water.clear_wake()
	cam.snap()
	film.snap()
	print("EINSTIEG %s bei s=%.1f m %s" % [_entry, s, "Richtung Endmast" if out else "Richtung Steg"])


## Steht am Einstieg ein Feature (Fahrer säße darin und stürzte sofort), die nächste freie Stelle daneben nehmen.
func _entry_free(s: float, out: bool) -> float:
	for i in 80:
		var t := s + (0.5 if i % 2 == 0 else -0.5) * ceilf(i * 0.5)
		var free := true
		for ahead: float in [-1.0, 0.0, 1.0, 2.0, 3.0, 4.0, 5.0]:
			for x: float in [-1.0, 0.0, 1.0]:
				var p := pc.transform * Vector3(x, 0.0, pc.mast_a_z - t - (ahead if out else -ahead))
				free = free and features.part_at(p.x, p.z) == null
		if free:
			return t
	return s


## --export-glb=PFAD: Spielwelt als glTF (Referenz für Blender, tools/import_reference.py), danach beenden.
## Features: das gewählte Setup (--setup=ID), mit --export-setups=all jedes Setup als eigene Gruppe, =none keine.
func _export_scene() -> void:
	for i in 3:
		await get_tree().process_frame
	var list: Array = []
	var extra: Array[FeatureSet] = []
	for k in _setups.size():
		var s: Dictionary = _setups[k]
		if s.get("user", false) or _export_setups == "none":
			continue
		if k == _setup_idx:
			list.append({"id": s.get("id", str(k)), "node": features})
		elif _export_setups == "all":
			var fs := FeatureSet.new()
			fs.reflections = false
			add_child(fs)
			fs.load_setup(s["file"], {"T1": cable_t1, "T2": cable}, _s_offset())
			extra.append(fs)
			list.append({"id": s.get("id", str(k)), "node": fs})
	await get_tree().process_frame
	var err := SceneExport.run(self, _export_path, list)
	for fs in extra:
		fs.queue_free()
	get_tree().quit(0 if err == OK else 1)


# ---------------------------------------------------------------- Startbildschirm

func _build_start_screen() -> void:
	start_screen = StartScreen.new()
	start_screen.features = features
	start_screen.weather = weather
	start_screen.cable_of = {"T1": cable_t1, "T2": cable}
	start_screen.s_offset = _s_offset()
	start_screen.mobile = mobile.active
	start_screen.settings = settings
	start_screen.music = music
	start_screen.leaderboard = leaderboard
	var names: Array = []
	for e: Dictionary in _setups:
		names.append(e["name"])
	start_screen.build(TERMINALS, TERMINAL_NAMES, names)
	start_screen.visible = false
	add_child(start_screen)
	start_screen.terminal_chosen.connect(func(t: String) -> void:
		_reset()
		_select_terminal(t)
		pc.start()
		start_screen.refresh(terminal, _setup_idx))
	start_screen.setup_chosen.connect(func(i: int) -> void:
		_reset()
		_select_setup(i)
		pc.start()
		start_screen.refresh(terminal, _setup_idx))
	start_screen.start_pressed.connect(_on_start_pressed)
	start_screen.beach_pressed.connect(_on_beach_pressed)
	start_screen.mode_chosen.connect(func(id: String) -> void:
		game_mode = id
		_task_idx = 0
		start_screen.refresh_mode(game_mode, _task_idx))
	start_screen.task_chosen.connect(func(i: int) -> void:
		_task_idx = i
		start_screen.refresh_mode(game_mode, _task_idx))
	start_screen.setups_changed.connect(_on_setups_changed)
	start_screen.plants_changed.connect(func() -> void: terrain.rebuild_vegetation())


## Setup-Editor hat ein eigenes Setup gespeichert (bzw. gelöscht): Listen neu laden, das
## gespeicherte Setup aufbauen; "Speichern & Fahren" startet gleich das Spiel.
func _on_setups_changed(id: String, play: bool) -> void:
	var cur: String = _setups[_setup_idx]["id"]
	_setups = FeatureSet.list_setups()
	var names: Array = []
	_setup_menu.clear()
	for e: Dictionary in _setups:
		names.append(e["name"])
		_setup_menu.add_item(Loc.setup_name(str(e["name"])))
	start_screen.set_setup_names(names)
	var idx := -1
	for want: String in [id, cur]:
		for i in _setups.size():
			if idx < 0 and _setups[i]["id"] == want:
				idx = i
	_reset()
	_select_setup(maxi(idx, 0), true)
	if play:
		_close_start_screen()
	else:
		pc.start()
		start_screen.refresh(terminal, _setup_idx)


## Startbildschirm zeigen. Die Bahn läuft live weiter: auf der eigenen Anlage fährt der
## Autopilot (wie der NPC auf der anderen), die Spielkamera wird so lange nicht gerendert.
var _autopilot_before := false

func _open_start_screen() -> void:
	if replay.finish():                      # Video: zurück zur Startseite beendet die Aufnahme
		return
	pause_menu.set_quick(false)
	get_tree().paused = false
	_leave_beach()
	_round_over = false
	round_panel.close()
	_leave_training()
	_session = false
	_finishing = false
	_reset()
	start_screen.set_result(_last_result)
	_roll_scenario()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.visible = false
	start_screen.activate()
	mobile.ui_mode = true        # Finger bedienen die Startseite (Tippen = Maus)
	_autopilot_before = rider.autopilot
	rider.autopilot = true
	pc.start()
	start_screen.visible = true
	start_screen.refresh(terminal, _setup_idx)
	start_screen.refresh_mode(game_mode, _task_idx)
	if touch_pad:
		mobile.release_pad()
		touch_pad.close_menu()
		touch_pad.visible = false


## Szenario "Zufällig" (Standard): nach jedem Spiel ein neues würfeln, sobald die Startseite aufgeht – so zeigt
## sie schon das nächste, und jeder Start (Competition/Challenge) sieht anders aus. R/Neustart würfelt nicht.
## Von Hand eingestelltes Wetter (weather.scenario leer) bleibt; Tests würfeln nie.
func _roll_scenario() -> void:
	if not OS.get_cmdline_user_args().is_empty() or weather.scenario == "":
		return
	var fixed := str(settings.get_v("scenario"))
	if fixed == "":
		weather.set_scenario(Weather.random_scenario(weather.scenario))
	elif fixed != weather.scenario:
		weather.set_scenario(fixed)


## Im Spiel das nächste Szenario (Z, Touchpad, ☰-Menü): alle der Reihe nach, bleibt wie von Hand gewählt eingestellt; zeigt den Namen.
func _next_scenario() -> void:
	_pick_scenario(weather.next_scenario())


## Szenario direkt wählen (1 – 9, 0, Taste links neben der 1, ß): bleibt gewählt wie in der Auswahl der Startseite. Ein verstecktes gilt nur
## bis zur nächsten Startseite.
func _pick_scenario(id: String) -> void:
	if not Weather.is_special(id):
		settings.set_v("scenario", id)
	weather.set_scenario(id)
	start_screen.sync_settings()
	var title := tr(weather.scenario_name())
	if walk.active:
		walk.show_title(title)               # am Strand ist das HUD aus
	else:
		hud.show_trick(title)
	print("SZENARIO ", title)


## Nikolaus-Szenario: die eigene Figur trägt das Kostüm, solange es läuft; danach wieder ihre Kleidung. Die Einstellungen bleiben unberührt
## (GameSettings.dressed). Einziger Ort, der das Kostüm an- und auszieht: bei jedem Wetterwechsel, egal auf welchem Weg.
func _update_costume() -> void:
	if not settings.set_costume(weather.is_nikolaus()):
		return
	_dress_rider()
	if walk.active:
		walk.rebuild_look()


func _dress_rider() -> void:
	var o := settings.outfit()
	rider.set_outfit(o["helmet"], o["vest"], o["pants"], o["top"])
	if _test_log:
		print("KLEIDUNG ", o, " Kostüm ", settings.costume, ", eingestellt ", GameSettings.WEAR.map(func(k: String) -> int: return settings.get_v(k)))


## Im Kostüm lässt sich die Kleidung nicht wechseln: dann true und ein kurzer Hinweis.
func costume_locked() -> bool:
	if not settings.costume:
		return false
	var text := tr("Ho ho ho! Das Kostüm bleibt an.")
	if walk.active:
		walk.show_title(text)
	else:
		hud.show_trick(text)
	if _quit_after > 0.0:
		print("KOSTÜM gesperrt")
	return true


## Outfit würfeln (K, Share): beim Fahren und am Strand, bleibt gespeichert wie von Hand gewählt.
func _shuffle_outfit() -> void:
	if costume_locked():
		return
	var o := settings.random_outfit()
	rider.set_outfit(o["helmet"], o["vest"], o["pants"], o["top"])
	rider.set_board(o["board"], o["boots"])
	settings.set_many(o)
	start_screen.sync_settings()
	if _test_log:
		print("OUTFIT ", o)


## "Spiel starten": Competition beginnt direkt mit Countdown, die Spielmodi mit ihrer Aufgabe.
func _on_start_pressed() -> void:
	if beach_pack.busy:                      # Strand wird gerade geladen
		return
	_remember_game()
	_count_start()
	_close_start_screen()
	if game_mode == Training.COMPETITION:
		_countdown_start()
	else:
		_enter_training()


## „Strand erkunden“ auf der Startseite; der gewählte Spielmodus bleibt für danach stehen.
func _on_beach_pressed() -> void:
	if beach_pack.busy:                      # Strand wird gerade geladen
		return
	SoftStart.strand_shader(weather, settings)
	if BeachPack.missing():
		beach_pack.fetch(_on_beach_pressed)
		return
	Analytics.count("start/strand")
	_close_start_screen()
	_enter_beach()


## Strand-Modus: zu Fuß am Shop (BeachWalk). Der eigene Fahrer verschwindet vom Steg, seine Anlage steht still; der NPC
## auf der anderen Anlage und das Leben am See laufen weiter. Im Browser in Häppchen hinter dem Ladefenster, sonst in einem Zug.
func _enter_beach(at := BeachWalk.AT_SPAWN) -> void:
	await SoftStart.strand_beginne(self)
	_session = false
	_finishing = false
	hud.visible = false
	rider.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if touch_pad:
		touch_pad.set_walk(true)
	await walk.enter(at)
	_add_beach_npc()
	await SoftStart.strand_fertig(self, weather, settings)


## Vom Strand aufs Wasser (BeachActions, mit dem Brett am Startsteg): Runde an diesem Terminal mit dem, was man trägt.
func ride_from_beach(t: String, look: Dictionary) -> void:
	if not walk.active or start_screen.visible:
		return
	_leave_beach()
	settings.set_many(look)
	start_screen.sync_settings()
	game_mode = Training.COMPETITION
	_task_idx = 0
	_round_over = false
	_reset()
	if t != terminal:
		if OS.get_cmdline_user_args().is_empty():
			_select_terminal(t)
		else:
			_apply_terminal(t)               # Tests speichern nichts
	_remember_game()
	_count_start()
	hud.visible = true
	cam.current = true
	_reset()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_countdown_start()


func _leave_beach() -> void:
	if not walk.active:
		return
	walk.leave()
	_remove_beach_npc()
	rider.visible = true
	if touch_pad:
		touch_pad.set_walk(false)
		_apply_setting("steer")


## Strand-Modus: zweiter NPC auf der Anlage des Spielers (der ist ja zu Fuß). Gibt es nur hier, beim Fahren kostet er nichts.
## Am Strand fahren immer beide, auch wenn „Fahrer auf der anderen Anlage“ aus ist (die Einstellung gilt nur beim Fahren).
func _add_beach_npc() -> void:
	if beach_npc:
		return
	_set_npc(true)
	beach_npc = Rider.new()
	beach_npc.water = water
	beach_npc.features = features
	beach_npc.cable = pc
	beach_npc.is_npc = true
	beach_npc.autopilot = true
	beach_npc.vest_color = Color(0.95, 0.42, 0.2)
	beach_npc.model_path = "res://assets/characters/guest_f.glb"
	beach_npc.shorts_color = Color(0.12, 0.3, 0.34)
	beach_npc.board_design = 2
	beach_npc.helmet_design = 4
	add_child(beach_npc)
	beach_npc.rope_length = Rider.ROPE_LENGTH
	beach_npc.grabbed.connect(func() -> void: pc.resume())
	beach_npc.crashed.connect(func(reason: String) -> void:
		if _test_log:
			print("STRAND-NPC CRASH: ", reason))
	_place_rider(beach_npc, pc, _start[terminal])
	pc.reset()
	pc.start()
	ambient.set_watch(beach_npc if terminal == "T2" else npc, beach_npc if terminal == "T1" else npc)
	if walk.shop.tv:
		walk.shop.tv.riders = [npc, beach_npc]
		walk.shop.tv.names = [TERMINAL_NAMES[TERMINALS.find("T1" if terminal == "T2" else "T2")], TERMINAL_NAMES[TERMINALS.find(terminal)]]


func _remove_beach_npc() -> void:
	if beach_npc == null:
		return
	var id := beach_npc.get_instance_id()
	for d: Dictionary in [_lost_t, _fetch_lock, _on_steg]:
		d.erase(id)
	if is_instance_valid(walk.shop) and walk.shop.tv:
		walk.shop.tv.riders = []
	beach_npc.queue_free()
	beach_npc = null
	pc.reset()
	_set_npc(bool(settings.get_v("npc")))
	ambient.set_watch(rider if terminal == "T2" else npc, rider if terminal == "T1" else npc)


## Competition: 3 – 2 – 1 – GO, dann fährt die Anlage los (Runde beginnt).
func _countdown_start() -> void:
	if _counting:
		return
	_counting = true
	await Challenge.countdown(hud, get_tree(), false, sfx)
	_counting = false
	if not start_screen.visible and not challenge.active and pc.state == CableSystem.State.IDLE 			and rider.mode != Rider.Mode.CRASHED and not _round_over and not _finishing:
		_start_run()
		rider.block_jump()


## R / ☰ „Zurück zum Steg“ (Competition): Strafzeit, zurück auf den Steg, dann wieder Countdown.
func _reset_to_dock() -> void:
	if _round_over:
		return                       # Ergebnis-Fenster offen: dort „Erneut spielen“ / „Zurück“
	_penalty(RESET_PENALTY)
	_reset()
	if _finishing:                   # Zeit um (auch durch die Strafzeit): Runde ist fertig, kein Countdown
		_end_session()
	else:
		_countdown_start()


## Spielmodus mit Aufgabe starten (immer Terminal 2).
func _enter_training() -> void:
	_session = false
	_finishing = false
	challenge.begin(game_mode, _task_idx)


## Spielmodus: Aufgabe läuft auf dieser Anlage (meist Terminal 2); die Wahl der Competition merken.
func _training_terminal(t: String) -> void:
	if t == terminal:
		return
	if _comp_terminal == "":
		_comp_terminal = terminal
	_apply_terminal(t)


## Zurück aus dem Spielmodus: Setup, Terminal, Seil und Tempo der Competition wiederherstellen.
func _leave_training() -> void:
	if not challenge.active:
		return
	_task_idx = challenge.task_idx
	_remember_game()                         # „Nächste Challenge“ zählt auch
	challenge.stop()
	if _comp_terminal != "":
		if _comp_terminal != terminal:
			_apply_terminal(_comp_terminal)
		_comp_terminal = ""
	features.load_setup(_setups[_setup_idx]["file"], {"T1": cable_t1, "T2": cable}, _s_offset())
	rider.forget_features()
	npc.forget_features()
	_apply_anlage()


func _close_start_screen() -> void:
	start_screen.visible = false
	hud.visible = true
	if touch_pad:
		touch_pad.visible = true
	mobile.ui_mode = false
	cam.current = true
	rider.autopilot = _autopilot_before
	_reset()
	cam.snap()


## Nutzungsstatistik: welches Spiel gestartet wurde (Competition mit Terminal/Setup/Rundenlänge, sonst die Challenge).
func _count_start() -> void:
	if game_mode == Training.COMPETITION:
		var st: Dictionary = _setups[_setup_idx]
		var setup: String = "eigenes" if st.get("user", false) else str(st.get("id", "?"))
		Analytics.count("start/competition/%s/%s/%s" % [terminal, setup, "frei" if _free else "runde"])
	else:
		var list := Training.tasks(game_mode)
		var id: String = list[clampi(_task_idx, 0, list.size() - 1)]["id"] if not list.is_empty() else "?"
		Analytics.count("start/challenge/%s/%s" % [game_mode, id])


# ---------------------------------------------------------------- Letztes Spiel

## Zuletzt gespieltes Spiel (Modus + Challenge) merken – in user://settings.cfg [game]. Tests speichern nichts.
func _remember_game() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		return
	var list := Training.tasks(game_mode)
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("game", "mode", game_mode)
	cfg.set_value("game", "task", list[clampi(_task_idx, 0, list.size() - 1)]["id"] if not list.is_empty() else "")
	cfg.save(SETTINGS)


## Beim Start: zuletzt gespieltes Spiel wieder auswählen (Challenge nach id, falls sich die Liste ändert).
func _recall_game() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) != OK:
		return
	var mode: String = cfg.get_value("game", "mode", Training.COMPETITION)
	if Training.MODES[Training.mode_index(mode)]["id"] != mode:
		return
	game_mode = mode
	_task_idx = 0
	var id: String = cfg.get_value("game", "task", "")
	var list := Training.tasks(mode)
	for i in list.size():
		if list[i]["id"] == id:
			_task_idx = i


# ---------------------------------------------------------------- Terminal

func _initial_terminal() -> String:
	var want := _terminal_arg
	if want == "":
		var cfg := ConfigFile.new()
		if cfg.load(SETTINGS) == OK:
			want = cfg.get_value("game", "terminal", "T2")
	return want if want in TERMINALS else "T2"


func _on_terminal_menu(idx: int) -> void:
	_select_terminal(TERMINALS[idx])


## Spieler an die andere Anlage (nur solange seine Anlage steht); der NPC wechselt mit.
func _select_terminal(t: String) -> void:
	if t == terminal or pc.state != CableSystem.State.IDLE or rider.mode == Rider.Mode.CRASHED:
		_terminal_menu.select(TERMINALS.find(terminal))
		return
	_apply_terminal(t)
	hud.show_trick(tr(TERMINAL_NAMES[TERMINALS.find(t)]) if t in TERMINALS else t)
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("game", "terminal", t)
	cfg.save(SETTINGS)


## Seillänge und Tempo gelten für die eigene Anlage; der NPC fährt mit Standardwerten.
func _apply_anlage() -> void:
	rider.rope_length = float(settings.get_v("rope"))
	pc.max_speed = float(settings.get_v("speed")) / 3.6
	npc.rope_length = Rider.ROPE_LENGTH
	nc.max_speed = 30.0 / 3.6


## Sprache vor dem Aufbau der Oberfläche: Test-Argument --set=lang=…, sonst gespeichert; Autotests sonst Deutsch
## (gleiche Log-Texte und Bilder auf jedem Rechner). Im Browser nach einem Sprachwechsel die Sprache aus dem
## sessionStorage (siehe _change_lang) – die gespeicherte Einstellung war beim Neuladen oft noch die alte.
func _initial_lang() -> String:
	var test := _test_log                     # wie settings.load_file: Autotests mit Standardwerten
	_lang_req = "" if test else str(GameSettings.peek("lang"))
	if OS.has_feature("web") and not test:
		# localStorage schreibt sofort und dauerhaft – user:// (IndexedDB) war beim Neuladen oft noch der alte Stand
		var v: Variant = JavaScriptBridge.eval("localStorage.getItem('wthLang') || ''", true)
		if v is String and (v as String) != "":
			_lang_req = "" if v == "auto" else str(v)
			_lang_web = _lang_req
		var o: Variant = JavaScriptBridge.eval("(function(){var v=sessionStorage.getItem('wthLangOpen');"
			+ "sessionStorage.removeItem('wthLangOpen');return v||''})()", true)
		if o is String and o == "1":
			_lang_reload = true               # nach Sprachwechsel: Startseite mit offenen Einstellungen
	for a: String in _set_args:
		if a.begins_with("lang="):
			_lang_req = a.substr(5)
	return Loc.apply("de" if test and _lang_req == "" else _lang_req)


## Sprache gewechselt: alle Texte entstehen beim Aufbau, darum die Szene neu aufbauen (Einstellungen sind
## schon gespeichert); danach gehen die Einstellungen wieder auf.
## Im Browser die ganze Seite neu laden: den Neuaufbau in der laufenden Seite (Gelände, Pflanzen, zweite Szene
## im Speicher) hielt der Browser nicht durch, das Spiel blieb hängen. Neu laden zeigt den Ladebalken.
func _change_lang(code: String) -> void:
	if code == _lang_req:
		return
	_lang_req = code
	if Loc.apply(code) == _lang:
		return
	if OS.has_feature("web"):
		# Sprache auch im localStorage (sofort gespeichert), Einstellungen nach dem Neuladen wieder öffnen
		JavaScriptBridge.eval("localStorage.setItem('wthLang', %s); sessionStorage.setItem('wthLangOpen', '1')"
			% JSON.stringify(code if code != "" else "auto"), true)
		await get_tree().create_timer(0.5, true).timeout
		JavaScriptBridge.eval("window.location.reload()", true)
		return
	_lang_reload = true
	get_tree().paused = false
	get_tree().reload_current_scene.call_deferred()


## Kamera-Abstand aus dem Zoom im Spiel übernehmen: Kamera, Einstellung (gespeichert) und Schieber im Menü.
func _set_cam_dist(d: float) -> void:
	d = clampf(d, ChaseCamera.DIST_MIN, ChaseCamera.DIST_MAX)
	cam.distance = d
	settings.set_v("cam_dist", d)
	if start_screen:
		start_screen.sync_settings()


## Eine Einstellung anwenden (beim Start alle, danach bei jeder Änderung).
func _apply_setting(key: String) -> void:
	if walk.active and key in GameSettings.WEAR:
		walk.refresh_look()
	var v: Variant = settings.get_v(key)
	match key:
		"lang":
			_change_lang(str(v))
		"mode":
			if not _test_log:           # Tests: --game-time bzw. Standard
				_free = int(v) == 0
				_game_time = float(v) if not _free else 0.0
				if not _session:
					_time_left = _game_time
		"board":
			rider.set_board(int(v))
		"boots":
			rider.set_boots(clampi(int(v), 0, Wakeboard.BOOTS.size() - 1))
		"goofy":
			rider.goofy = bool(v)
		"helmet", "vest", "pants", "top":
			_dress_rider()
		"assist_lock", "assist_flip":
			rider.assist_lock = bool(settings.get_v("assist_lock"))
			rider.assist_flip = bool(settings.get_v("assist_flip"))
			rider.trick_bonus = settings.trick_bonus()
		"grip":
			rider.crash_tension = GameSettings.GRIP_TENSION[clampi(int(v), 0, 3)]
		"rope", "speed":
			_apply_anlage()
		"planes":
			airplanes.rate = int(v)
		"npc":
			if not walk.active:                # am Strand fahren immer beide
				_set_npc(bool(v))
		"wood":
			Wood.set_look(int(v))
			walk.refresh_relief()
		"trees":
			Terrain.OLD_TREES = int(v) == 1
			Terrain.debug_changed()
		"vol_fx":
			Sfx.set_volume(Sfx.BUS_FX, float(v))
		"vol_cheer":
			Sfx.set_volume(Sfx.BUS_CHEER, float(v))
		"vol_planes":
			Sfx.set_volume(Sfx.BUS_PLANES, float(v))
		"vol_music":
			Sfx.set_volume(Sfx.BUS_MUSIC, float(v))
		"music_src":
			music.set_source(int(v))
		"music":
			music.set_enabled(bool(v))
		"quality":
			_apply_quality(int(v))
		"tilt":
			mobile.max_tilt = GameSettings.TILT_DEG[clampi(int(v), 0, 2)]
		"tilt_invert":
			mobile.invert = bool(v)
		"steer":
			mobile.use_tilt = int(v) == 0
			if touch_pad:
				touch_pad.set_steer_buttons(int(v) == 1)
		"cam_mode":
			cam.set_mode(int(v))
		"cam_dist":
			cam.distance = float(v)
		"w_color":
			water.set_color(int(v))
		"w_detail", "w_fresnel", "w_glitter", "w_crest", "w_foam", "w_sharp", "w_clear", "w_ssr":
			water.set_fx(key.substr(2), bool(v))


## Seil-Abreißen an/aus (Taste G, Handy-Menü): "Aus" bzw. zurück zur zuletzt gewählten Grenze.
func _toggle_rope_rip() -> void:
	var off := int(settings.get_v("grip")) == 3
	settings.set_v("grip", _grip_on if off else 3)
	start_screen.sync_settings()
	hud.show_trick(tr("Seil reißt ab: an") if not off else tr("Seil reißt ab: aus – keine Rangliste"))


## NPC auf der anderen Anlage an/aus.
func _set_npc(on: bool) -> void:
	if on == _npc_on:
		return
	_npc_on = on
	npc.visible = on
	if on:
		npc.reset()
		nc.reset()
		nc.start()
	else:
		nc.reset()


## Grafikqualität: Auflösung der 3D-Szene, Schatten, Baumdichte, Kantenglättung, Gischt.
## Die Wasser-Effekte setzt GameSettings.set_quality mit (eigene Schlüssel w_*).
func _apply_quality(q: int) -> void:
	DemoLook.set_level(q)
	q = clampi(q, 0, 2)                      # Ultra und Max: sonst wie Hoch
	Spray.set_quality(q)
	SpraySheet.set_quality(q)
	StrikeFx.quality = q
	if lava_fx:
		lava_fx.set_quality(q)
	var vp := get_viewport()
	vp.scaling_3d_scale = [0.6, 0.8, 1.0][q]
	DemoLook.base_scale([0.6, 0.8, 1.0][q])
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, _msaa_default][q]
	weather.shadow_distance = [0.0, 110.0, 200.0][q]
	weather.shadow_splits = [2, 2, 4][q]
	weather.volumetric = q >= 1
	if ambient:
		ambient.quality = q                   # Zusatz-Paddler und Badegäste an Hitzetagen
		bathers.quality = q
		ambient.apply_season(weather)
		bathers.apply_season(weather)
	weather.apply()
	if terrain:
		terrain.set_quality(q)
	if features and features.reflections != (q >= 1) and not SoftStart.an:
		features.reflections = q >= 1       # nasse Features spiegeln die Umgebung (Reflection Probes) ab Mittel
		features.update_reflections()


func _apply_terminal(t: String) -> void:
	terminal = t
	var other := "T1" if t == "T2" else "T2"
	pc = cable if t == "T2" else cable_t1
	nc = cable_t1 if t == "T2" else cable
	_place_rider(rider, pc, _start[t])
	_place_rider(npc, nc, _start[other])
	_apply_anlage()
	_terminal_menu.select(TERMINALS.find(t))
	# Jubel kommt aus dem Startblock der eigenen Anlage
	sfx.set_people(beach.people if t == "T2" else beach.people_t1)
	sfx.operator = ambient.operator(t)
	ambient.set_watch(rider if t == "T2" else npc, rider if t == "T1" else npc)
	pc.reset()
	nc.reset()
	nc.start()
	_npc_crash_t = 0.0
	_reset()
	cam.snap()


func _place_rider(r: Rider, c: CableSystem, s: Dictionary) -> void:
	r.cable = c
	r.start_pos = s["pos"]
	r.start_yaw = s["yaw"]
	r.dock_rect = s["dock"]
	r.dock_run = s.get("run", 0.0)
	r.mast_b = s["mast_b"]
	r.forget_features()
	r.reset()


# ---------------------------------------------------------------- Feature-Setups

## Alle Features stehen so viel weiter draußen als in den Setup-Dateien (mehr Platz zur Ufer-Wende).
const FEATURE_SHIFT := 10.0
## Zusätzlich je Anlage in die Mitte gerückt: im Schnitt aller Setups gleich viel Platz zwischen
## roter Boje und erstem bzw. letztem Feature (vorher vorne ~19 m, hinten ~42 m).
const CENTER_SHIFT := {"T1": 10.5, "T2": 12.5}

## Die Setups sind ab dem T2-Startsteg gemessen. Der T1-Steg liegt weiter draußen am Seil –
## dort rücken die Teile um den Unterschied nach hinten (gleicher Anlauf auf beiden Anlagen).
func _s_offset() -> Dictionary:
	return {"T2": FEATURE_SHIFT + float(CENTER_SHIFT["T2"]),
		"T1": FEATURE_SHIFT + float(CENTER_SHIFT["T1"]) + (cable.start_z - cable_t1.start_z) - (cable.mast_a_z - cable_t1.mast_a_z)}


## Start-Setup: --setup=ID, sonst das zuletzt gewählte, sonst das erste (aktuellste).
func _initial_setup() -> int:
	var want := _setup_arg
	if want == "":
		var cfg := ConfigFile.new()
		if cfg.load(SETTINGS) == OK:
			want = cfg.get_value("game", "setup", "")
	for i in _setups.size():
		if _setups[i]["id"] == want:
			return i
	return 0


## Anderes Feature-Setup aufbauen (nur solange die Anlage steht).
func _select_setup(idx: int, force := false) -> void:
	if pc.state != CableSystem.State.IDLE or (idx == _setup_idx and not force):
		_setup_menu.select(_setup_idx)
		return
	_setup_idx = idx
	features.load_setup(_setups[idx]["file"], {"T1": cable_t1, "T2": cable}, _s_offset())
	rider.forget_features()
	npc.forget_features()
	npc.reset()
	nc.reset()
	nc.start()
	_npc_crash_t = 0.0
	_setup_menu.select(idx)
	hud.show_trick(tr("Setup: %s") % Loc.setup_name(str(_setups[idx]["name"])))
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("game", "setup", _setups[idx]["id"])
	cfg.save(SETTINGS)


# ---------------------------------------------------------------- Ablauf

## Finger auf den Bildschirm: steht die Anlage, startet sie; nach einem Sturz heißt
## Halten schwimmen. Gesprungen wird am Handy nur mit der SPRUNG-Taste.
func _on_touch_down() -> void:
	if start_screen.visible or walk.active:
		return
	if challenge.active or _counting:
		return
	if pc.state == CableSystem.State.IDLE and rider.mode != Rider.Mode.CRASHED:
		_start_run()
		_touch_started = true
	elif not rider.attached:
		Input.action_press("swim")


## Menü der virtuellen Tasten (Handy).
## Einstellungen im laufenden Spiel (aus dem Pause-Fenster bzw. dem ☰-Menü): Spiel bleibt pausiert,
## nur das Einstellungs-Fenster der Startseite erscheint. Danach zurück, woher man kam.
var _settings_from := ""

func _open_settings_ingame(from: String) -> void:
	_ingame_window(from)
	start_screen.open_settings_ingame()


## Hilfe über dem pausierten Spiel, am Strand gleich mit dessen Reiter. Schließen wie die Einstellungen.
func _open_help(from: String, page := -1) -> void:
	_ingame_window(from)
	help_panel.open(page if page >= 0 else (HelpPanel.BEACH if walk.active else 0))


func _ingame_window(from: String) -> void:
	_settings_from = from
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	mobile.ui_mode = true        # Finger bedienen das Fenster
	if touch_pad:
		mobile.release_pad()
		touch_pad.visible = false
	pause_menu.hide_window()


func _close_settings_ingame() -> void:
	mobile.ui_mode = false
	if touch_pad:
		touch_pad.visible = true
	if _settings_from == "pad" and touch_pad:
		touch_pad.trigger("menu")             # ☰-Menü wieder auf (pausiert weiter)
	elif _settings_from == "direct":
		pause_menu.set_paused(false)          # Taste O / Options im Spiel: danach gleich weiter
	else:
		pause_menu.show_again()


func _on_pad_menu(id: String) -> void:
	match id:
		"settings":
			_open_settings_ingame("pad")
		"help":
			_open_help("pad")
		"reset":
			if walk.active:
				walk.respawn()
				return
			if challenge.active:
				challenge.start_attempt()
				return
			_reset_to_dock()
		"home":
			_open_start_screen()
		"mute":
			AudioServer.set_bus_mute(0, not AudioServer.is_bus_mute(0))
		"rope_rip":
			_toggle_rope_rip()
		"shuffle":
			_next_scenario()


## Finger weg: nicht mehr schwimmen.
func _on_touch_up() -> void:
	if start_screen.visible:
		return
	_touch_started = false
	Input.action_release("swim")


## Über Bojen und Stege fährt man einfach drüber: die Boje wird unter Wasser gedrückt,
## der Fahrer macht ein kleines "Ups" (kein Sturz).
var _on_steg := {}

func _check_buoy(r: Rider) -> void:
	if r.mode == Rider.Mode.CRASHED:
		return
	var id := r.get_instance_id()
	if buoys.run_over(r.pos, 0.25, id):
		r.ups()
	var on := beach.obstacle_hit(r.pos, 0.25) and not r.in_dock(r.pos.x, r.pos.z)
	if on and not _on_steg.get(id, false):
		r.ups()
	_on_steg[id] = on


## Test --zeit: mittlere Bildzeit über 2 s echte Zeit (ohne --fixed-fps starten; Testläufe haben kein VSync). Zum
## Vergleichen denselben Lauf mit und ohne das Gemessene nacheinander starten, nie zwei zugleich; die Werte schwanken
## von Lauf zu Lauf um ca. 0,5 ms.
func _step_zeit() -> void:
	var now := Time.get_ticks_usec()
	var vp := get_viewport().get_viewport_rid()
	if _zeit_t == 0:
		_zeit_t = now
		return
	_zeit_n += 1
	_zeit_gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	if now - _zeit_t < 2000000:
		return
	var ms := (now - _zeit_t) / 1000.0 / _zeit_n
	print("ZEIT t=%.0f Bild %.2f ms (%d FPS), GPU %.2f ms" % [_elapsed, ms, roundi(1000.0 / ms), _zeit_gpu / _zeit_n])
	_zeit_t = now
	_zeit_n = 0
	_zeit_gpu = 0.0
	RenderingServer.viewport_set_measure_render_time(vp, true)   # je Fenster: das F4-Overlay schaltet es beim Start ab


func _physics_process(delta: float) -> void:
	if replay.active():
		replay.step()                    # vor dem Fahrer: Eingaben einspielen bzw. aufnehmen
	water.step(delta)
	features.step_float(delta, water, rider.pos)
	if not walk.active:
		pc.step(delta, pc.local_vz(rider.vel) if rider.attached else 0.0, rider.rope_slack())
	if _npc_on:
		nc.step(delta, nc.local_vz(npc.vel) if npc.attached else 0.0, npc.rope_slack())
		npc.step(delta)
		_check_buoy(npc)
		_recover(npc, nc, delta)
	if beach_npc:
		pc.step(delta, pc.local_vz(beach_npc.vel) if beach_npc.attached else 0.0, beach_npc.rope_slack())
		beach_npc.step(delta)
		_check_buoy(beach_npc)
		_recover(beach_npc, pc, delta)
	if not walk.active:                    # Strand-Modus: der eigene Fahrer ist zu Fuß unterwegs
		rider.step(delta)
		if not is_nan(_load_arg):
			rider._load = _load_arg        # Test: Sprung so weit aufgeladen (nur Haltung)
		_check_buoy(rider)
		_check_boat()
		_track_turn()
		_recover(rider, pc, delta)

		_step_session(delta)
		_step_mini_rank(delta)
	_elapsed += delta
	for i in _touch_at.size():
		var t := _touch_at[i]
		if t > 0.0 and _elapsed >= t:
			_touch_at[i] = -(t + 0.4)
			_fake_touch(true)
		elif t < 0.0 and _elapsed >= -t:
			_touch_at[i] = 0.0
			_fake_touch(false)
	for h: Array in _hold:
		if _elapsed >= h[1] and _elapsed < h[2]:
			if h[0] in ["reset", "start", "outfit", "overview"] and _elapsed - delta < h[1]:
				# Tasten, die als Ereignis wirken (R, Start, K, Tab): einmal als Tastendruck schicken
				var ev := InputEventAction.new()
				ev.action = h[0]
				ev.pressed = true
				Input.parse_input_event(ev)
			Input.action_press(h[0])
		elif _elapsed >= h[2] and _elapsed - delta < h[2]:
			Input.action_release(h[0])
	if _crash_at > 0.0 and _elapsed >= _crash_at:
		_crash_at = -1.0
		rider.crash("Teststurz")
	if not _blitz_at.is_empty() or not _blitz_mast.is_empty():
		storm.auto = false
	if not _blitz_mast.is_empty() and _elapsed >= _blitz_mast[0]:
		storm.strike_mast(int(_blitz_mast[1]) if _blitz_mast.size() > 1 else 0)
		_blitz_mast = PackedFloat64Array()
		storm.auto = false
	if not _blitz_at.is_empty() and _elapsed >= _blitz_at[0]:
		storm.strike_ahead(_blitz_at[1] if _blitz_at.size() > 1 else 20.0, deg_to_rad(_blitz_at[2]) if _blitz_at.size() > 2 else 0.0)
		_blitz_at = PackedFloat64Array()
	for b: Array in _bolt_at:
		if b[0] > 0.0 and _elapsed >= b[0]:
			b[0] = -1.0
			storm.strike_beside(b[1])
			print("BLITZ neben dem Fahrer bei t=%.2f (%.1f m), Fahrer %s y=%.2f" % [_elapsed, b[1], Rider.Mode.keys()[rider.mode], rider.pos.y])
	if _pike_at > 0.0 and _elapsed >= _pike_at:
		_pike_at = -1.0
		ambient.pike_now()
	if _sup_at > 0.0 and _elapsed >= _sup_at:
		_sup_at = -1.0
		ambient.sup_come_now()
	if _drop_at > 0.0 and _elapsed >= _drop_at:
		_drop_at = -1.0
		_test_drop()
	if _ragdoll_at > 0.0 and _elapsed >= _ragdoll_at:
		_ragdoll_at = -1.0
		_test_ragdoll()
	if _bump_at > 0.0 and _elapsed >= _bump_at:
		_bump_at = -1.0
		_test_bump()
	_test_ragdoll_log(delta)
	if _letgo_at > 0.0 and _elapsed >= _letgo_at:
		_letgo_at = -1.0
		rider.let_go("Test: Seil verloren")
	if _jump_at > 0.0 and _elapsed >= _jump_at and rider.mode == Rider.Mode.WATER:
		_jump_at = -1.0
		rider.test_jump()
	_max_tension = maxf(_max_tension, rider.tension_smooth)
	if rider.mode == Rider.Mode.AIR:
		_peak_y = maxf(_peak_y, rider.pos.y)
	if _test_log:
		_log_t += delta
		if _log_t >= 1.0:
			_log_t = 0.0
			print("t=%5.1f carrier=%-17s s=%7.1f v=%5.2f | rider %-7s pos=(%6.1f,%5.2f,%7.1f) %5.1f km/h T=%5.0f N Tmax=%5.0f laps=%d score=%d | NPC %s %4.1f km/h NPC-Wenden %d" % [
				_elapsed, pc.state_text(), pc.s, pc.v, Rider.Mode.keys()[rider.mode],
				rider.pos.x, rider.pos.y, rider.pos.z, rider.horizontal_speed() * 3.6,
				rider.tension_smooth, _max_tension, pc.laps, rider.score,
				Rider.Mode.keys()[npc.mode], npc.horizontal_speed() * 3.6, nc.laps])
	if _quit_after > 0.0 and _elapsed >= _quit_after:
		get_tree().quit()


# ---------------------------------------------------------------- Spielzeit

## Start vom Steg: eine neue Runde beginnt (Punkte auf 0, volle Zeit).
func _start_run() -> void:
	if not _session:
		_session = true
		_finishing = false
		_time_left = _game_time
		rider.score = 0
	pc.start()


## Freies Fahren: die Uhr zählt hoch, es gibt kein Zeitende und keine Strafzeit.
func _free_ride() -> bool:
	return _free and not _test_log


func _step_session(delta: float) -> void:
	if not _session or start_screen.visible:
		return
	if _free_ride():
		pass                             # Freies Fahren: keine Uhr
	elif not _finishing:
		_time_left -= delta
		if _time_left <= 0.0:
			_time_up()
	elif pc.state == CableSystem.State.DONE or pc.state == CableSystem.State.IDLE:
		_end_session()


func _penalty(sec: float) -> void:
	if not _session or _finishing or _free_ride():
		return
	_time_left -= sec
	hud.show_trick(tr("Strafzeit −%d:%02d") % [int(sec) / 60, int(sec) % 60])
	if _time_left <= 0.0:
		_time_up()


## Zeit um: die Punkte stehen fest, der Operator bringt den Fahrer zum Start.
func _time_up() -> void:
	if _test_log:
		print("ZEIT UM at t=%.1f score=%d" % [_elapsed, rider.score])
	_time_left = 0.0
	_finishing = true
	_final_score = rider.score
	pc.finish()
	sfx.time_up()
	hud.show_trick(tr("Zeit um!  %d Punkte") % _final_score)


func _end_session() -> void:
	_round_over = true
	if _test_log:
		print("RUNDE ENDE at t=%.1f" % _elapsed)
	_session = false
	_finishing = false
	_last_result = tr("Letzte Runde: %d Punkte") % _final_score
	Analytics.count("runde/ende/" + Analytics.score_bucket(_final_score))
	# man bleibt im Spiel: Ergebnis groß im Fenster, Punkte im HUD bleiben bis zum Neustart stehen
	var st: Dictionary = _setups[_setup_idx]
	round_panel.show_round("COMPETITION   ·   %s   ·   %s   ·   %s" % [tr(TERMINAL_NAMES[TERMINALS.find(terminal)]),
		Loc.setup_name(str(st["name"]), true), _clock(_game_time)], _final_score, "")
	_submit_round(_final_score)

## Ergebnis-Fenster „Erneut spielen“: Punkte erst jetzt löschen, zurück auf den Steg, Countdown.
func _play_again() -> void:
	round_panel.close()
	_round_over = false
	_count_start()
	rider.score = 0
	_reset()
	_countdown_start()


## Rangliste: Punkte der Runde eintragen (nur mit Standard-Anlage, siehe Leaderboard.competition_blocked).
## Platz erscheint groß im Ergebnis-Fenster und unter dem Titel der Startseite.
func _submit_round(score: int) -> void:
	var sec := roundi(_game_time)
	var st: Dictionary = _setups[_setup_idx]
	if not leaderboard.participating():
		return
	var why := Leaderboard.competition_blocked(settings, sec, st)
	if why != "":
		_last_result += "   ·   " + why
		round_panel.set_rank(why)
		return
	round_panel.set_rank(tr("Rangliste …"))
	var b := leaderboard.competition_board(sec, terminal, st, TERMINAL_NAMES[TERMINALS.find(terminal)])
	var r := await leaderboard.submit(b, score)
	var rank := ""
	var placed: bool = r.get("ok", false)
	if placed:
		var place := tr("Platz %d von %d") % [int(r["rank"]), int(r["total"])]
		_last_result = tr("Letzte Runde: %d Punkte") % score + "   ·   " \
			+ (tr("Rangliste: %s") if r.get("improved", false) else tr("Dein Bestwert: %s")) % place
		rank = tr("PLATZ %d von %d") % [int(r["rank"]), int(r["total"])]
		if not r.get("improved", false):
			rank = tr("Dein Bestwert: %s") % rank
	elif str(r.get("error", "")) != "":
		_last_result += "   ·   " + tr("Rangliste: %s") % str(r["error"])
		rank = tr("Rangliste: %s") % str(r["error"])
	if _test_log:
		print("RUNDE RANGLISTE: ", rank)
	if round_panel.is_open():
		round_panel.set_rank(rank, placed)
	if start_screen.visible:
		start_screen.set_result(_last_result)
	_mini_key = ""                       # Mini-Rangliste neu laden (mit dem neuen Eintrag)


# ---------------------------------------------------------------- Mini-Rangliste im Spiel

var _mini_key := ""                  # Rangliste in der Mini-Anzeige ("board|ver")
var _mini_t := 0.0                   # bis zur nächsten Prüfung, ob die Rangliste wechselt
var _mini_age := 0.0                 # s seit dem letzten Laden (alle MINI_RELOAD neu)
var _mini_req := 0
const MINI_RELOAD := 60.0


## Welche Rangliste im Spiel gilt: [board, warum nicht] – die der Challenge bzw. der Competition (Rundenlänge,
## Terminal, Setup). board {} und warum ["", ""] = nichts zeigen; warum gesetzt = Hinweis statt Liste.
func _mini_board() -> Array:
	if start_screen.visible or not leaderboard.enabled():
		return [{}, ["", ""]]
	if challenge.active:
		var why := leaderboard.why_not(settings, true)
		return [{} if why[0] != "" else leaderboard.challenge_board(challenge.mode_id, challenge.task), why]
	var sec := 0 if _free else roundi(_game_time)
	var st: Dictionary = _setups[_setup_idx]
	var why := leaderboard.why_not(settings, false, sec, st)
	return [{} if why[0] != "" else leaderboard.competition_board(sec, terminal, st), why]


## Jedes Bild: Competition-Punkte live in die eigene Zeile; jede Sekunde prüfen, ob die Rangliste wechselt,
## sonst alle MINI_RELOAD s neu laden (andere Fahrer).
func _step_mini_rank(delta: float) -> void:
	var mr := hud.mini_rank
	mr.show_self = leaderboard.participating()
	var live := NAN
	if not challenge.active and leaderboard.participating():     # auch vor dem Start: DU mit 0 Punkten
		# nach dem Ende bleibt der Endstand stehen (wie im HUD), bis „Erneut spielen“ die Punkte löscht
		live = float(_final_score if _finishing or _round_over else (rider.score if _session else 0))
	mr.set_live(live)
	_mini_age += delta
	_mini_t -= delta
	if _mini_t > 0.0:
		return
	_mini_t = 1.0
	var a := _mini_board()
	var b: Dictionary = a[0]
	if b.is_empty():
		_mini_key = ""
		_mini_req += 1
		if a[1][0] != "":
			mr.set_blocked(a[1])            # Einstellung verhindert die Rangliste: sagen warum
		else:
			mr.clear()
		return
	var key := "%s|%s" % [b["board"], b["ver"]]
	if key == _mini_key and _mini_age < MINI_RELOAD:
		return
	_mini_key = key
	_mini_age = 0.0
	_mini_req += 1
	var req := _mini_req
	var r := await leaderboard.top(b, 50)
	if req == _mini_req:
		mr.set_data(b, r)


## Nach einem eigenen Eintrag (Challenge): Mini-Rangliste gleich neu laden.
func refresh_mini_rank() -> void:
	_mini_key = ""
	_mini_t = 0.0


static func _clock(sec: float) -> String:
	var s := maxi(ceili(sec), 0)
	return "%d:%02d" % [s / 60, s % 60]


## Bergung (2-Mast-Prinzip, niemand muss zurück zum Start): Wer die Handle verloren hat,
## bekommt sie vom Operator auf seine Höhe gebracht und schwimmt hin (siehe Rider._swim).
## Nur wer an Land oder im Steg gelandet ist (oder ewig nicht hinkommt), startet neu am Steg.
var _lost_t := {}
var _fetch_lock := {}          # je Fahrer: festes Ziel des Carriers (lokales z), sobald er schwimmen kann

func _recover(r: Rider, c: CableSystem, delta: float) -> void:
	var id := r.get_instance_id()
	if r.attached:
		_lost_t[id] = 0.0
		_fetch_lock.erase(id)
		return
	var t: float = _lost_t.get(id, 0.0) + delta
	_lost_t[id] = t
	var stranded := not Lake.in_lake(r.pos.x, r.pos.z, 0.0) or r.in_dock(r.pos.x, r.pos.z)
	if (stranded and t > RESET_DELAY) or t > 120.0:
		_lost_t[id] = 0.0
		_fetch_lock.erase(id)
		if r == rider:
			_reset()
			if _test_log or start_screen.visible:
				pc.start()
		else:
			r.reset()
			c.reset()
			c.start()
		return
	if not stranded:
		# Gleich dorthin, wo der Fahrer zur Ruhe kommt; nie zu einem Feature unter dem Seil, sondern
		# davor oder dahinter. Sobald er schwimmen kann, steht das Ziel fest: folgte es jedem Schwimmzug,
		# erreichte der Carrier nie HOLD (greifen geht erst dann) und der Schwimmer kreiste um die Handle.
		var z: float = _fetch_lock.get(id, NAN)
		if is_nan(z):
			z = (c.transform.affine_inverse() * r.rest_pos()).z
			if r.features:
				var was := c.fetch_z if c.state == CableSystem.State.FETCH else NAN
				z = r.features.cable_free_z(c, z, c.turn_b_z, c.turn_a_z, was)
			if r.settled():
				_fetch_lock[id] = z
		c.fetch(z)


func _fake_touch(pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.pressed = pressed
	e.position = Vector2(400, 300)
	Input.parse_input_event(e)
	print("TOUCH ", "down" if pressed else "up", " t=%.1f carrier=%s rider=%s pos=%s steer=%.2f" % [
		_elapsed, pc.state_text(), Rider.Mode.keys()[rider.mode], rider.pos.snapped(Vector3.ONE * 0.1),
		Input.get_axis("steer_left", "steer_right")])


func _process(_delta: float) -> void:
	if _zeit:
		_step_zeit()
	Analytics.tick(_delta)
	if _closeup != Vector3.INF:
		cam.set_process(false)
		hud.visible = false
		var rp := rider.visual_position()
		cam.look_at_from_position(rp + rider.global_basis * _closeup, rp + rider.global_basis * _closeup_look)
	var state := Hud.TimeState.IDLE
	if _finishing or _round_over:
		state = Hud.TimeState.OVER
	elif _session:
		state = Hud.TimeState.LOW if _time_left < 60.0 and not _free_ride() else Hud.TimeState.RUNNING
	var time_text := _clock(_time_left if _session or _round_over else _game_time)
	if challenge.active:
		time_text = str(maxi(challenge.attempt, 1))
		state = Hud.TimeState.RUNNING
	elif _free_ride():
		time_text = tr("FREI")              # Freies Fahren: keine Uhr
		state = Hud.TimeState.RUNNING
	hud.time_title = "VERSUCH" if challenge.active else ("MODUS" if _free_ride() else "ZEIT")  # i18n
	hud.set_stats(time_text, state,
		_final_score if _finishing or _round_over else rider.score, rider.tension_smooth, minf(rider.crash_tension, Rider.CRASH_TENSION))
	hud.set_speed(rider.horizontal_speed() * 3.6)
	hud.set_debug(tr("Fahrer %d km/h   ·   Anlage %s: %s (Tempo %d km/h)\nWenden %d   ·   Kamera: %s%s") % [
		roundi(rider.horizontal_speed() * 3.6), terminal, tr(pc.state_text()), roundi(pc.max_speed * 3.6),
		pc.laps, cam.mode_name(), "   ·   AUTOPILOT" if rider.autopilot else ""])
	hud.set_board(rider.board_state_text())
	if touch_pad:
		touch_pad.set_swim(rider.mode == Rider.Mode.CRASHED)     # im Wasser: SCHWIMMEN / SKIP
	# Terminal/Setup wählt man am Handy nur auf der Startseite
	hud.show_setup_menu(pc.state == CableSystem.State.IDLE and rider.mode != Rider.Mode.CRASHED and not mobile.active)
	if challenge.active or _counting:
		hud.show_recovery("", [])
		hud.set_center("")
	elif rider.attached:
		_swum = false
		_down_t = 0.0
	elif rider.swimming:
		_swum = true                # wer losschwimmt, braucht das Panel nicht mehr
	else:
		# Sturz-Panel erst nach RECOVERY_DELAY – vorher soll man den Sturz sehen; wer schon eine Taste
		# drückt (schwimmen, Strg, R …), weiß Bescheid und braucht es nicht
		_down_t += _delta
		for a: String in ["jump", "swim", "release", "reset", "pitch_front"]:
			if Input.is_action_pressed(a) and _down_t > 0.3:
				_swum = true
	if challenge.active or _counting:
		pass                        # Spielmodi/Countdown: kein Sturz-Panel, kein Starttext
	elif not rider.attached:
		hud.set_center("")
		if _swum or _down_t < RECOVERY_DELAY:
			hud.show_recovery("", [])
		elif pc.state == CableSystem.State.HOLD or pc.state == CableSystem.State.FETCH:
			var title := tr("STURZ  –  der Operator bringt dir die Handle") if pc.state == CableSystem.State.FETCH \
				else tr("STURZ  –  die Handle liegt bereit")
			var free := _free_ride() or not _session
			var swim := tr("ca. %d s") % roundi(rider.swim_time())
			if mobile.active:
				hud.show_recovery(title, [[tr("SCHWIMMEN halten"), tr("Zur Handle schwimmen"), swim, false],
					[tr("SKIP"), tr("Sofort weiterfahren"), tr("keine Strafzeit") if free else "−1:00", not free],
					["☰", tr("Zurück zum Steg"), tr("keine Strafzeit") if free else "−2:00", not free]])
			else:
				hud.show_recovery(title, [[tr("LEERTASTE halten"), tr("Zur Handle schwimmen"), swim, false],
					[tr("STRG"), tr("Sofort weiterfahren"), tr("keine Strafzeit") if free else "−1:00", not free],
					["R", tr("Zurück zum Steg"), tr("keine Strafzeit") if free else "−2:00", not free]])
		else:
			hud.show_recovery("", [])
	elif rider.mode != Rider.Mode.CRASHED:
		hud.show_recovery("", [])
		if pc.state == CableSystem.State.IDLE:
			hud.set_center("")
			# Competition: steht man auf dem Steg (z. B. nach Bergung), startet der Countdown von selbst
			if not _round_over and not _finishing and not start_screen.visible and hud.visible and not get_tree().paused:
				_countdown_start()
		elif mobile.active and mobile.use_tilt and not mobile.tilt_available:
			hud.set_center(tr("Neigungssensor nicht verfügbar –\nBewegungssensoren im Browser erlauben"))
		else:
			hud.set_center("")

	if rider.dock_charge > 0.0:
		hud.set_center(tr("SPRUNG-START  %d %%") % roundi(rider.dock_charge * 100.0))   # auch in den Challenges

	if _pause_at > 0.0 and _elapsed >= _pause_at:
		_pause_at = -1.0
		pause_menu.set_paused(true)
		if _shot_path != "":
			_take_shot()
	if _settings_at > 0.0 and _elapsed >= _settings_at:
		_settings_at = -1.0
		pause_menu.set_paused(true)
		_open_settings_ingame("pause")
		print("EINSTELLUNGEN im Spiel offen, pausiert: %s" % get_tree().paused)
		if _shot_path != "":
			_take_shot()
	if not _help_at.is_empty() and _elapsed >= _help_at[0].to_float():
		pause_menu.set_paused(true)
		_open_help("direct", _help_at[1].to_int() if _help_at.size() > 1 else -1)
		if _help_at.size() > 2:
			help_panel._set_device(_help_at[2].to_int())
		_help_at.clear()
		print("HILFE offen, pausiert: %s" % get_tree().paused)
		if _shot_path != "":
			_take_shot()
	if _elapsed >= _next_at:                 # NAN = nie
		_next_at = NAN
		if _next_id != "":
			_pick_scenario(_next_id)
		else:
			_next_scenario()
	while not _wetter_folge.is_empty() and _elapsed >= float(_wetter_folge[0][0]):
		print("WETTER t=%.1f %s" % [_elapsed, _wetter_folge[0][1]])
		_pick_scenario(_wetter_folge.pop_front()[1])
	if _shot_path != "" and not _shot_taken and _elapsed >= _shot_time:
		_take_shot()


## Worauf eine Filmaufnahme scharf stellt (--unschaerfe): auf die eigene Figur, solange sie groß genug im Bild ist, sonst auf das,
## was in der Bildmitte liegt.
func _film_focus(c: Camera3D) -> Vector3:
	var p := walk.focus_point() if walk.active else rider.visual_position() + Vector3.UP
	if c.is_position_in_frustum(p) and c.global_position.distance_to(p) < FILM_FOCUS:
		return p
	var from := c.global_position
	var dir := -c.global_basis.z
	var far := minf(-from.y / dir.y, 200.0) if dir.y < -0.001 else 200.0       # See
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * far, BeachWalk.LAYER | FeaturePart.LAYER_COLLIDE)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit["position"] if hit else from + dir * far


func _take_shot() -> void:
	if _shot_taken:
		return
	_shot_taken = true
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_shot_path)
	print("screenshot saved: ", _shot_path)
	# Aufwand des Bildes (zum Vergleichen von Grafik-Änderungen, z. B. Bäume/Pflanzen je Grafikstufe)
	var vp_rid := get_viewport().get_viewport_rid()
	print("RENDER draw calls %d, objekte %d, dreiecke %d" % [
		RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME),
		RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)])
	get_tree().quit()


func _input(event: InputEvent) -> void:
	if replay.active():
		replay.on_input(event)          # echte Taste während der Wiedergabe: selbst weiterfahren


func _unhandled_input(event: InputEvent) -> void:
	if replay.active() and replay.on_event(event):
		return
	if not start_screen.visible:                 # beim Fahren und am Strand
		var scene := Weather.scenario_of_key(event)
		if scene != "":
			_pick_scenario(scene)
			return
		if event.is_action_pressed("outfit"):
			_shuffle_outfit()
			return
	if walk.active and _beach_input(event):
		return
	if event.is_action_pressed("shuffle") and not start_screen.visible:
		_next_scenario()
	elif event.is_action_pressed("settings"):
		if pause_menu.can_pause.call():          # O / Options: Einstellungen direkt über dem pausierten Spiel
			pause_menu.set_paused(true)
			_open_settings_ingame("direct")
	elif event.is_action_pressed("start"):
		if start_screen.visible:
			return
		if pc.state == CableSystem.State.IDLE and rider.mode != Rider.Mode.CRASHED and not _counting and not challenge.active 				and not _round_over:
			_start_run()
			rider.block_jump()
	elif event.is_action_pressed("reset") and challenge.active:
		challenge.start_attempt()            # Spielmodus: neuer Versuch
	elif (event.is_action_pressed("speed_up") or event.is_action_pressed("speed_down")) and challenge.active:
		pass                                 # Spielmodus: festes Tempo
	elif event.is_action_pressed("reset"):
		_reset_to_dock()
	elif event.is_action_pressed("speed_up") or event.is_action_pressed("speed_down"):
		pc.change_speed(2.0 if event.is_action_pressed("speed_up") else -2.0)
		settings.set_v("speed", float(roundi(pc.max_speed * 3.6)))
		start_screen.sync_settings()
	elif event.is_action_pressed("camera"):
		cam.cycle_mode()
	elif event.is_action_pressed("autopilot"):
		rider.autopilot = not rider.autopilot
	elif event.is_action_pressed("rope_rip"):
		_toggle_rope_rip()
	elif event.is_action_pressed("hitbox"):
		features.show_hitboxes = not features.show_hitboxes
		drift_debug.show_lines = features.show_hitboxes
		trick_log.visible = features.show_hitboxes
		hud.show_trick(tr("Hitboxen an") if features.show_hitboxes else tr("Hitboxen aus"))
	elif event.is_action_pressed("help"):
		if pause_menu.can_pause.call():
			pause_menu.set_paused(true)
			_open_help("direct")
	elif event.is_action_pressed("overview"):
		_open_start_screen()


## Strand-Modus: nur R (Startpunkt) wirkt anders, Szenario/Einstellungen/Hilfe/Startseite wie sonst,
## alles, was zur Anlage oder zum Fahren gehört, gar nicht. true = erledigt.
func _beach_input(event: InputEvent) -> bool:
	if event.is_action_pressed("reset"):
		walk.respawn()
	for a: String in ["shuffle", "settings", "help", "overview"]:
		if event.is_action_pressed(a):
			return false
	return true


## Wertet eine Wende aus: beginnt, wenn der Carrier zur Wende bremst, endet, wenn er
## wieder auf Tempo geht. Punkte nur, wenn man nicht abgesoffen ist (Rider.sank);
## Bonus, wenn man außen um eine der weißen Bojen herumgefahren ist.
func _track_turn() -> void:
	if pc.state == CableSystem.State.BRAKE and not _turn_active and rider.attached and rider.mode != Rider.Mode.CRASHED:
		_turn_active = true
		_turn_end = 1.0 if pc.dir < 0.0 else -1.0
		_turn_sank = false
		_turn_around = false
	if not _turn_active:
		return
	if rider.mode == Rider.Mode.CRASHED or not rider.attached:
		_turn_active = false
		return
	var local := pc.transform.affine_inverse() * rider.pos
	var s := pc.mast_a_z - local.z
	var s_turn := pc.mast_a_z - (pc.turn_b_z if _turn_end > 0.0 else pc.turn_a_z)
	var s_white := s_turn - _turn_end * TurnBuoys.WHITE_BEFORE
	if (s - s_white) * _turn_end > 0.0 and absf(local.x) > TurnBuoys.WHITE_SIDE - 0.5:
		_turn_around = true
	if pc.state == CableSystem.State.RUN:
		_turn_active = false
		if not _turn_sank:
			rider.award(tr("Wende um die Boje") if _turn_around else tr("Saubere Wende"), 30 if _turn_around else 15)
			if weather.is_nikolaus():
				_unlock_achievement("nikolaus")
		elif _test_log:
			print("WENDE abgesoffen – keine Punkte")


## Neustart (Steg oder neuer Versuch einer Challenge, `Rider.restarted`): angefangene Wende und Bergung der letzten Fahrt
## vergessen – sonst gab es im neuen Versuch gleich Punkte für die alte Wende.
func _forget_run() -> void:
	_turn_active = false
	_turn_sank = false
	_turn_around = false
	var id := rider.get_instance_id()
	_lost_t.erase(id)
	_fetch_lock.erase(id)
	_on_steg.erase(id)
	_crash_t = 0.0


func _reset() -> void:
	rider.reset()
	pc.reset()
	water.clear_wake()
	cam.snap()                       # Kamera gleich am Steg, nicht vom letzten Ort herüberschwenken


func _on_crashed(reason: String) -> void:
	hud.show_trick(reason)
	TrickLog.add("STURZ: " + reason)
	if _test_log:
		print("CRASH: ", reason, " at ", rider.pos)


func _on_trick(trick_name: String, points: int) -> void:
	hud.show_trick("%s   +%d" % [trick_name, points])
	TrickLog.add("TRICK %s +%d" % [trick_name, points])
	if _test_log:
		print("TRICK: ", trick_name, " +", points)


# ---------------------------------------------------------------- Eingabe

func _setup_input() -> void:
	# Gamepad (Namen wie PS4): Kreuz = A, Kreis = B, Dreieck = Y, Options = START, Share = BACK, PS = GUIDE
	_bind("steer_left", [KEY_A, KEY_LEFT], [JOY_BUTTON_DPAD_LEFT], [[JOY_AXIS_LEFT_X, -1.0]])
	_bind("steer_right", [KEY_D, KEY_RIGHT], [JOY_BUTTON_DPAD_RIGHT], [[JOY_AXIS_LEFT_X, 1.0]])
	# ↑/↓: in der Luft Frontroll/Backroll, auf dem Slider Nose-/Tailpress, nach Sturz ↑ = schwimmen
	_bind("pitch_front", [KEY_UP, KEY_W], [JOY_BUTTON_DPAD_UP], [[JOY_AXIS_LEFT_Y, -1.0]])
	_bind("pitch_back", [KEY_DOWN, KEY_S], [JOY_BUTTON_DPAD_DOWN], [[JOY_AXIS_LEFT_Y, 1.0]])
	# Strg (zur Not Alt): Kante lösen = Driften (Gamepad: Kreis oder L2)
	_bind("release", [KEY_CTRL, KEY_ALT], [JOY_BUTTON_B], [[JOY_AXIS_TRIGGER_LEFT, 1.0]])
	_bind("use", [KEY_ALT], [JOY_BUTTON_Y], [])        # nur am Strand: setzen, Tür, Brett (BeachActions)
	_bind("jump", [KEY_SPACE], [JOY_BUTTON_A], [])
	_bind("swim", [], [], [])          # Handy: Bildschirm halten nach einem Sturz
	# Debug: Fangzonen der Slider zeigen; nicht in der Windows-Version (Nutzervorgabe)
	_bind("hitbox", [] if OS.has_feature("template") and not OS.has_feature("web") else [KEY_F3], [], [])
	_bind("rope_rip", [KEY_G], [], [])  # Seil-Abreißen an/aus
	_bind("start", [KEY_SPACE], [JOY_BUTTON_A], [])
	_bind("reset", [KEY_R], [], [])         # nur Tastatur (Handy: ☰)
	_bind("speed_up", [KEY_PAGEUP], [], [], [KEY_PLUS])        # Anlagen-Tempo nur Tastatur (Ziffernblock: Szenarien)
	_bind("speed_down", [KEY_PAGEDOWN], [], [], [KEY_MINUS])
	_bind("spawn_prev", [KEY_PAGEUP], [], [[JOY_AXIS_TRIGGER_LEFT, 1.0]])      # nur am Strand: Startpunkt wechseln (BeachWalk.SPAWN_FILE)
	_bind("spawn_next", [KEY_PAGEDOWN], [], [[JOY_AXIS_TRIGGER_RIGHT, 1.0]])
	_bind("jump_analog", [], [], [[JOY_AXIS_TRIGGER_RIGHT, 1.0]])   # R2: Sprung analog aufladen
	# L1/R1 in der Luft: schnelle halbe Drehung, im Menü Reiter wechseln
	_bind("spin_left", [], [JOY_BUTTON_LEFT_SHOULDER], [])
	_bind("spin_right", [], [JOY_BUTTON_RIGHT_SHOULDER], [])
	_bind("tab_prev", [], [JOY_BUTTON_LEFT_SHOULDER], [])
	_bind("tab_next", [], [JOY_BUTTON_RIGHT_SHOULDER], [])
	_bind("cam_zoom", [], [JOY_BUTTON_RIGHT_STICK], [])   # R3 halten: rechter Stick ↕ zoomt
	# Menüs (MenuNav): Enter / PS = Start, O / Options = Einstellungen, Esc / PS = Pause
	_bind("menu_start", [KEY_ENTER], [JOY_BUTTON_GUIDE], [])        # Enter auf dem Ziffernblock ist ein Szenario
	_bind("settings", [KEY_O], [JOY_BUTTON_START], [])
	_bind("shuffle", [], [JOY_BUTTON_TOUCHPAD], [], [KEY_Z])   # nächstes Szenario (Z, Touchpad drücken): Startseite und im Spiel
	_bind("outfit", [KEY_K], [JOY_BUTTON_BACK], [])   # Outfit würfeln (K wie Klamotten, Share): beim Fahren und am Strand
	_bind("pause", [KEY_ESCAPE], [JOY_BUTTON_GUIDE], [])
	# Godot-Menüaktionen: Leertaste / Kreuz drückt den Knopf mit Fokus (Enter startet, s. menu_start),
	# Esc / Kreis zurück, Steuerkreuz und linker Stick bewegen den Fokus
	for e: InputEvent in InputMap.action_get_events("ui_accept"):
		var ek := e as InputEventKey
		if ek and (ek.keycode in [KEY_ENTER, KEY_KP_ENTER] or ek.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]):
			InputMap.action_erase_event("ui_accept", e)
	_ui_joy("ui_accept", JOY_BUTTON_A)
	_ui_joy("ui_cancel", JOY_BUTTON_B)
	_ui_joy("ui_left", JOY_BUTTON_DPAD_LEFT, JOY_AXIS_LEFT_X, -1.0)
	_ui_joy("ui_right", JOY_BUTTON_DPAD_RIGHT, JOY_AXIS_LEFT_X, 1.0)
	_ui_joy("ui_up", JOY_BUTTON_DPAD_UP, JOY_AXIS_LEFT_Y, -1.0)
	_ui_joy("ui_down", JOY_BUTTON_DPAD_DOWN, JOY_AXIS_LEFT_Y, 1.0)
	_bind("camera", [KEY_C], [], [])          # nur Tastatur (Dreieck bleibt frei)
	_bind("autopilot", [KEY_I], [], [])
	_bind("quick_pause", [KEY_P], [], [])     # Spiel anhalten ohne Pause-Fenster (PauseMenu.set_quick)
	_bind("help", [KEY_H, KEY_F1], [], [])
	_bind("mute", [KEY_M], [], [])
	_bind("overview", [KEY_TAB], [], [])
	_bind("cam_left", [], [], [[JOY_AXIS_RIGHT_X, -1.0]])
	_bind("cam_right", [], [], [[JOY_AXIS_RIGHT_X, 1.0]])
	_bind("cam_up", [], [], [[JOY_AXIS_RIGHT_Y, -1.0]])
	_bind("cam_down", [], [], [[JOY_AXIS_RIGHT_Y, 1.0]])


## Gamepad-Taste (und Stick-Richtung) zu einer Godot-Menüaktion, falls noch nicht drin.
func _ui_joy(action: String, button: JoyButton, axis := JOY_AXIS_INVALID, value := 0.0) -> void:
	var has_b := false
	var has_a := axis == JOY_AXIS_INVALID
	for e: InputEvent in InputMap.action_get_events(action):
		if e is InputEventJoypadButton and (e as InputEventJoypadButton).button_index == button:
			has_b = true
		elif e is InputEventJoypadMotion and (e as InputEventJoypadMotion).axis == axis \
				and signf((e as InputEventJoypadMotion).axis_value) == signf(value):
			has_a = true
	if not has_b:
		var b := InputEventJoypadButton.new()
		b.button_index = button
		InputMap.action_add_event(action, b)
	if not has_a:
		var m := InputEventJoypadMotion.new()
		m.axis = axis
		m.axis_value = value
		InputMap.action_add_event(action, m)


## physical_keys: Tastenposition (WASD auf jedem Layout gleich), logical_keys: Zeichen (+/-).
func _bind(action: String, physical_keys: Array, buttons: Array, axes: Array, logical_keys: Array = []) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	for k: Key in physical_keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)
	for k: Key in logical_keys:
		var e := InputEventKey.new()
		e.keycode = k
		InputMap.action_add_event(action, e)
	for b: JoyButton in buttons:
		var e := InputEventJoypadButton.new()
		e.button_index = b
		InputMap.action_add_event(action, e)
	for a: Array in axes:
		var e := InputEventJoypadMotion.new()
		e.axis = a[0]
		e.axis_value = a[1]
		InputMap.action_add_event(action, e)


## Geheimen Erfolg freischalten (nur im Spiel, nicht hinter der Startseite) und melden. am_strand: die versteckten Zugänge
## (BeachDream); alle anderen zählen nur beim Fahren.
func _unlock_achievement(id: String, am_strand := false) -> void:
	if (start_screen and start_screen.visible) or walk.active != am_strand:
		return
	if Achievements.unlock(id):
		var title := tr(Achievements.get_def(id)["name"])
		if am_strand:
			walk.show_achievement(title)
		else:
			hud.show_achievement(title)
		Analytics.count("erfolg/" + id)
		print("ERFOLG ", id)


## Geheimer Erfolg "boot": ins rote Boot gefahren (Sturz) oder beim Sturz hineingefallen.
func _check_boat() -> void:
	if start_screen and start_screen.visible:
		return
	var crashed := rider.mode == Rider.Mode.CRASHED
	if crashed and not (rider._ragdoll and rider._ragdoll.active):
		return                                      # schwimmend zählt nicht
	var hit := false
	for b: Node3D in [film.boat, beach.boat]:
		if b == null or not b.is_visible_in_tree():
			continue
		# Das festgemachte Boot schaukelt nur zur Ansicht: es zählt die Ruhelage (der Liegeplatz)
		if FilmCrew.in_boat(b if b == film.boat else b.get_parent() as Node3D, rider.pos, 0.0 if crashed else 0.25):
			hit = true
	if hit and not _in_boat:
		if not crashed:
			rider.crash(tr("Ins Boot gefahren!"))
		hud.show_trick(tr("Boot crash!"))
		_unlock_achievement("boot")
	_in_boat = hit


## Test --drop-at: Fahrer mit etwas Tempo in die Luft setzen (z. B. über den Steg oder in einen Mückenschwarm).
func _test_drop() -> void:
	var p := _drop_pos
	if p == Vector3.ZERO and beach.boat:
		p = beach.boat.global_position + Vector3(0.0, 1.0, 0.0)
	elif p == Vector3.INF:
		var d := rider.dock_rect.get_center()
		p = Vector3(d.x, rider.start_pos.y + 1.2, d.y)
	rider.pos = p
	rider.vel = _drop_vel
	if _drop_vel.z != 0.0 or _drop_vel.x != 0.0:
		rider.yaw = atan2(-_drop_vel.x, -_drop_vel.z)   # Brett in Flugrichtung
	if _drop_pos == Vector3.ZERO:
		rider.let_go("Test: ins Boot")          # sonst zieht das Seil ihn vom Boot weg
		rider.vel = Vector3(0.0, 0.5, 0.0)
	rider.mode = Rider.Mode.AIR
	rider.air_time = 0.0
	print("DROP ", p)


## Test --ragdoll-at=S[,side|top|water[,TEMPO]]: Fahrer an eine Stelle setzen und mit Tempo stürzen lassen –
## seitlich gegen das nächste Feature, von oben drauf oder aus 2,5 m ins Wasser. Danach Log RAGDOLL (siehe _test_ragdoll_log).
func _test_ragdoll() -> void:
	var dir := Vector3(rider.vel.x, 0.0, rider.vel.z)
	dir = dir.normalized() if dir.length() > 0.5 else Vector3.FORWARD
	var p := rider.pos
	var v := dir * _ragdoll_speed
	if _ragdoll_kind != "water" and features:
		var best: FeaturePart = null
		for part in features.parts:
			if part.collide and (best == null or part.global_position.distance_to(rider.pos) < best.global_position.distance_to(rider.pos)):
				best = part
		if best:
			# höchste Stelle des Teils (Kicker: hinten an der Kante)
			var top := 0.3
			var u_top := 0.0
			for k in 21:
				var u := lerpf(-best.length * 0.5, best.length * 0.5, k / 20.0)
				var h := best.height_local(u, 0.0, true)
				if h > top:
					top = h
					u_top = u
			var c := best.global_position + best.forward_world() * u_top
			if _ragdoll_kind == "top":
				# von schräg oben in Längsrichtung auf die Oberseite
				var ax := best.forward_world()
				p = c - ax * _ragdoll_speed * 0.25 + Vector3(0.0, top + 0.3, 0.0)
				v = ax * _ragdoll_speed + Vector3(0.0, -1.0, 0.0)
			else:
				# quer gegen die Seitenwand, Becken (ca. 0,9 m über den Füßen) knapp unter der Oberkante
				var side := best.global_basis.x.normalized()
				p = c + side * (best.width * 0.5 + 1.2) + Vector3(0.0, maxf(top - 1.0, 0.1), 0.0)
				v = -side * _ragdoll_speed
			print("RAGDOLL ZIEL %s (%s) bei %s, Oberkante %.2f" % [best.display_name, best.type, c.snapped(Vector3.ONE * 0.1), top])
	else:
		p.y = water.height_at(p.x, p.z) + 2.5
		v.y = -1.0
	rider.let_go("Test: Ragdoll")
	rider.pos = p
	rider.position = p
	rider.vel = v
	rider.mode = Rider.Mode.AIR
	rider.crash("Teststurz")
	_ragdoll_t = 0.0
	print("RAGDOLL START %s v=%s" % [p.snapped(Vector3.ONE * 0.01), v.snapped(Vector3.ONE * 0.1)])


## Test --bump-at: schräg gegen die Seitenwand des nächsten Features (über 0,4 m hoch) fahren.
func _test_bump() -> void:
	var best: FeaturePart = null
	for part in features.parts:
		if part.collide and part.height_local(0.0, 0.0, true) > 0.4 \
				and (best == null or part.global_position.distance_to(rider.pos) < best.global_position.distance_to(rider.pos)):
			best = part
	if best == null:
		return
	var side := best.global_basis.x.normalized()
	var ax := best.forward_world()
	var c := best.global_position + side * (best.width * 0.5 + 1.0)
	var a := deg_to_rad(_bump_angle)
	var dir := (-side * sin(a) + ax * cos(a)).normalized()
	rider.let_go("Test: Anprall")
	rider.pos = Vector3(c.x, water.height_at(c.x, c.z), c.z) - dir * 0.5
	rider.vel = dir * _bump_speed
	rider.yaw = atan2(-dir.x, -dir.z)
	rider.mode = Rider.Mode.WATER
	print("BUMP START %s (%s) %.0f° %.1f m/s" % [best.display_name, best.type, _bump_angle, _bump_speed])


## Test: alle 0,25 s Lage der Ragdoll – Ausdehnung (Figur reißt auseinander?), tiefster Knochen,
## Becken im Feature (durchgefallen?), Tempo.
func _test_ragdoll_log(delta: float) -> void:
	if _ragdoll_t < 0.0:
		return
	var prev := _ragdoll_t
	_ragdoll_t += delta
	var rd: Ragdoll = rider._ragdoll
	if rd == null or not rd.active or _ragdoll_t > 6.0:
		print("RAGDOLL ENDE t=%.2f" % _ragdoll_t)
		_ragdoll_t = -1.0
		return
	if floori(_ragdoll_t / 0.25) == floori(prev / 0.25):
		return
	var d := rd.diag()
	var c := rd.center()
	var fh := features.height_at(c.x, c.z, true) if features else FeaturePart.NONE
	print("RAGDOLL t=%.2f weit=%.2f%s tief=%.2f becken=%s wasser=%.2f feature=%.2f%s v=%.1f" % [_ragdoll_t, d.x,
		" EXPLOSION" if d.x > 1.3 else "", d.y, c.snapped(Vector3.ONE * 0.01), water.height_at(c.x, c.z),
		fh, " IM FEATURE" if fh > FeaturePart.NONE + 1.0 and c.y < fh - 0.15 else "", rd.velocity().length()])


## Test: Fenster unsichtbar im Hintergrund (bei jedem automatischen Lauf, siehe TestRun; --fg schaltet ab).
## Es wird normal gerendert, liegt aber links außerhalb aller Bildschirme und nimmt keinen Fokus –
## minimiert ginge nicht (Godot zeichnet dann nicht), headless rendert gar nicht.
func _background_window() -> void:
	var user := OS.get_cmdline_user_args()
	if "--fg" in user or DisplayServer.get_name() == "headless" or OS.has_feature("web"):
		return
	if not TestRun.active():
		return
	var win := get_window()
	if win.mode != Window.MODE_WINDOWED:
		win.mode = Window.MODE_WINDOWED
	win.set_flag(Window.FLAG_NO_FOCUS, true)
	var left := 0
	for i in DisplayServer.get_screen_count():
		left = mini(left, DisplayServer.screen_get_position(i).x)
	win.position = Vector2i(left - win.size.x - 200, 0)
	print("FENSTER im Hintergrund: ", win.position)


func _parse_args() -> void:
	Achievements.no_save = not OS.get_cmdline_user_args().is_empty() or TestRun.active()   # Tests speichern keine Erfolge
	for arg in Replay.merged_args(OS.get_cmdline_user_args()):   # --replay: Szene wie bei der Aufnahme
		if arg == "--autotest":
			_test_log = true
		elif arg.begins_with("--quit="):
			_quit_after = arg.substr(7).to_float()
		elif arg.begins_with("--shot="):
			_shot_path = arg.substr(7)
		elif arg.begins_with("--export-glb="):
			_export_path = arg.substr(13)
		elif arg.begins_with("--export-setups="):
			_export_setups = arg.substr(16)
		elif arg.begins_with("--next-at="):
			_next_at = arg.substr(10).get_slice(",", 0).to_float()
			_next_id = arg.get_slice(",", 1) if "," in arg else ""
		elif arg.begins_with("--zufall="):
			seed(arg.substr(9).to_int())
		elif arg.begins_with("--wetter-zufall="):
			var zz := arg.substr(16).split_floats(",")
			var wuerfel := RandomNumberGenerator.new()
			wuerfel.seed = int(zz[0])
			var bis := zz[1] if zz.size() > 1 else 120.0
			var pause := zz[2] if zz.size() > 2 else 12.0
			var wann := 4.0
			var zuletzt := ""
			while wann < bis:
				var id: String = BeachGuests.SZENEN[wuerfel.randi() % BeachGuests.SZENEN.size()]
				if id != zuletzt:
					_wetter_folge.append([snappedf(wann, 0.1), id])
					zuletzt = id
				wann += wuerfel.randf_range(1.5, pause)
			_wetter_folge.append([bis, "hochsommer"])
			print("WETTERFOLGE ", ";".join(_wetter_folge.map(func(e: Array) -> String: return "%s:%s" % [e[0], e[1]])))
		elif arg.begins_with("--wetter-folge="):
			for part in arg.substr(15).split(";", false):
				_wetter_folge.append([part.get_slice(":", 0).to_float(), part.get_slice(":", 1)])
		elif arg.begins_with("--shot-time="):
			_shot_time = arg.substr(12).to_float()
		elif arg.begins_with("--record="):
			replay.record_path = arg.substr(9)
		elif arg.begins_with("--replay="):
			replay.replay_path = arg.substr(9)
		elif arg.begins_with("--slowmo="):
			replay.slowmo = clampf(arg.substr(9).to_float(), 0.05, 1.0)
		elif arg.begins_with("--takeover="):
			replay.takeover_at = arg.substr(11).to_float()
		elif arg.begins_with("--hold="):
			for h in arg.substr(7).split(","):
				var a := h.split("@")
				var tt := a[1].split("-")
				_hold.append([a[0], tt[0].to_float(), tt[1].to_float()])
		elif arg.begins_with("--dpress-hold="):
			_test_dpress_hold = deg_to_rad(arg.substr(14).to_float())
		elif arg.begins_with("--dpress="):
			_test_dpress = arg.substr(9).to_float()
		elif arg.begins_with("--pitch="):
			_test_pitch = arg.substr(8).to_float()
		elif arg.begins_with("--pause-at="):
			_pause_at = arg.substr(11).to_float()
		elif arg.begins_with("--settings-at="):
			_settings_at = arg.substr(14).to_float()
		elif arg.begins_with("--help-at="):
			_help_at = arg.substr(10).split(",")
		elif arg.begins_with("--mode="):
			_mode_arg = arg.substr(7)
		elif arg == "--mode-auto":
			mode_auto = true
		elif arg.begins_with("--go="):
			_go_at = arg.substr(5).to_float()
		elif arg == "--debug-params" or arg.begins_with("--debug-params="):
			_debug_params_arg = true
			_debug_page = arg.substr(15)
		elif arg.begins_with("--anim-record="):
			_anim_record = arg.substr(14)
		elif arg == "--zeit":
			_zeit = true
		elif arg.begins_with("--tropfen="):
			Spray.DROPS = arg.substr(10).to_float()
		elif arg.begins_with("--unschaerfe="):
			CameraLens.set_factor(arg.substr(13))
		elif arg.begins_with("--fotos="):
			FilmCam.save_dir = arg.substr(8)
		elif arg == "--boeen=aus":
			Weather.GUSTS_ON = false
		elif arg.begins_with("--spur"):
			# --spur=aus: ohne Spurkarte (Vergleich mit der alten Schaumspur); --spur=karte: Karte unten links einblenden
			WakeTrail.ON = not arg.ends_with("=aus")
			WakeTrail.SHOW = arg.ends_with("=karte")
		elif arg == "--hitbox":
			_hitbox_arg = true
		elif arg.begins_with("--set="):
			_set_args.append(arg.substr(6))
		elif arg.begins_with("--music="):
			_music_args = arg.substr(8).split(",")
		elif arg.begins_with("--jump-at="):
			_jump_at = arg.substr(10).to_float()
		elif arg.begins_with("--letgo-at="):
			_letgo_at = arg.substr(11).to_float()
		elif arg.begins_with("--crash-at="):
			_crash_at = arg.substr(11).to_float()
		elif arg.begins_with("--ragdoll-at="):
			var r := arg.substr(13).split(",")
			_ragdoll_at = r[0].to_float()
			if r.size() > 1:
				_ragdoll_kind = r[1]
			if r.size() > 2:
				_ragdoll_speed = r[2].to_float()
		elif arg.begins_with("--bump-at="):
			var b := arg.substr(10).split(",")
			_bump_at = b[0].to_float()
			if b.size() > 1:
				_bump_angle = b[1].to_float()
			if b.size() > 2:
				_bump_speed = b[2].to_float()
		elif arg.begins_with("--sup-at="):
			_sup_at = arg.substr(9).to_float()
		elif arg.begins_with("--drop-at="):
			var v := arg.substr(10).split_floats(",")
			_drop_at = v[0]
			if arg.ends_with(",boot"):
				_drop_pos = Vector3.ZERO
			elif v.size() >= 4:
				_drop_pos = Vector3(v[1], v[2], v[3])
			if v.size() >= 7:
				_drop_vel = Vector3(v[4], v[5], v[6])
		elif arg.begins_with("--blitz-at="):
			_blitz_at = arg.substr(11).split_floats(",")
		elif arg.begins_with("--blitz-mast="):
			_blitz_mast = arg.substr(13).split_floats(",")
		elif arg.begins_with("--pike-at="):
			_pike_at = arg.substr(10).to_float()
		elif arg == "--autopilot":
			_autopilot_arg = true
		elif arg.begins_with("--entry="):
			_entry = arg.substr(8)
		elif arg.begins_with("--bolt-at="):
			for b in arg.substr(10).split(","):
				var sd := b.split("@")
				_bolt_at.append([sd[0].to_float(), sd[1].to_float() if sd.size() > 1 else 6.0])
		elif arg.begins_with("--erfolg="):
			for id in arg.substr(9).split(","):
				Achievements.unlock(id)
		elif arg.begins_with("--terminal="):
			_terminal_arg = arg.substr(11).to_upper()
		elif arg.begins_with("--setup="):
			_setup_arg = arg.substr(8)
		elif arg.begins_with("--touch-at="):
			for v in arg.substr(11).split(","):
				_touch_at.append(v.to_float())
		elif arg.begins_with("--closeup="):
			var c := arg.substr(10).split(",")
			_closeup = Vector3(c[0].to_float(), c[1].to_float(), c[2].to_float())
			if c.size() >= 6:
				_closeup_look = Vector3(c[3].to_float(), c[4].to_float(), c[5].to_float())
		elif arg.begins_with("--lane="):
			_lane_arg = arg.substr(7).to_float()
		elif arg.begins_with("--view="):
			_view_arg = PackedFloat32Array(Array(arg.substr(7).split(",")).map(func(v: String) -> float: return v.to_float()))
			walk.test_view = _view_arg
		elif arg.begins_with("--game-time="):
			_game_time = arg.substr(12).to_float()
		elif arg.begins_with("--scenario="):
			_scenario_arg = arg.substr(11)
		elif arg.begins_with("--weather="):
			_weather_arg = arg.substr(10)
		elif arg.begins_with("--hour="):
			_hour_arg = arg.substr(7).to_float()
		elif arg.begins_with("--day="):
			_day_arg = arg.substr(6).to_int()
		elif arg.begins_with("--plane="):
			var pa := arg.substr(8).split(",")
			_plane_arg = pa[0].to_float()
			if pa.size() > 1:
				_plane_near = 1 if pa[1] == "nah" else 0
			if pa.size() > 2:
				_plane_land = 0 if pa[2] == "start" else 1
		elif arg.begins_with("--load="):
			_load_arg = arg.substr(7).to_float()
		elif arg.begins_with("--hop="):
			var ha := arg.substr(6).split(",")
			_hop_arg = ha[0].to_float()
			_hop_n = ha[1].to_int() if ha.size() > 1 else 99
		elif arg == "--passive":
			_passive_arg = true
		elif arg.begins_with("--strand=") and not "," in arg:
			_strand_arg = walk.start_place(arg.substr(9))
		elif arg == "--strand" or arg.begins_with("--strand="):
			var sa := arg.substr(9).split_floats(",") if arg.length() > 9 else PackedFloat64Array()
			_strand_arg = Vector2(sa[0], sa[1]) if sa.size() >= 2 else BeachWalk.AT_SPAWN
			if sa.size() > 2:
				walk.test_yaw = deg_to_rad(sa[2])
			if sa.size() > 3:
				walk.test_pitch = deg_to_rad(sa[3])
			if sa.size() > 4:
				walk.test_dist = sa[4]
		elif arg == "--demo-bild" or arg.begins_with("--demo-bild="):
			DemoLook.parse(arg.substr(12))
		elif arg.begins_with("--strand-licht="):
			var la := arg.substr(15).split_floats(",")
			Weather.NEAR_BEAMS = la[0]
			Weather.NEAR_BEAM_FOG = la[1]
			Weather.NEAR_GLOW = la[2]
		elif arg.begins_with("--strand-paket="):
			BeachPack.test_url = arg.substr(15)
		elif arg.begins_with("--strand-weg="):
			for part in arg.substr(13).split(";"):
				var wp := part.split_floats(",")
				walk.test_path.append(Vector2(wp[0], wp[1]))
			_strand_arg = BeachWalk.AT_SPAWN
		elif arg.begins_with("--ava="):
			AvaService.test_ziel = arg.substr(6)
		elif arg.begins_with("--ball="):
			for part in arg.substr(7).split(";"):
				var bv := part.split_floats(",")
				BeachGuests.test_ball.append(Vector2(bv[0], bv[1]))
		elif arg.begins_with("--romy="):
			RomyService.test_ware = arg.substr(7)
		elif arg == "--no-screen":
			_no_screen = true
		elif arg == "--screen" or arg.begins_with("--screen="):
			_screen_arg = true
			_screen_select = arg.substr(9) if arg.length() > 9 else ""
		elif arg.begins_with("--cam="):
			_cam_arg = arg.substr(6)


# ---------------------------------------------------------------- Welt

func _build_environment() -> void:
	# Wetter, Jahreszeit und Uhrzeit (Sonnenstand aus der echten Lage des Sees, siehe Weather)
	Geo.ensure_loaded()
	weather = Weather.new()
	add_child(weather)
	# Jeder Start würfelt ein Szenario (Datum, Uhrzeit, Wetter, Extras; Weather.SCENARIOS), am 6. Dezember immer
	# Nikolaus. Tests nehmen fest "afterhour". Änderungen in den Einstellungen gelten nur für diese Sitzung;
	# "Jetzt" holt bei Bedarf die echte Uhrzeit und das Wetter.
	var sc := _scenario_arg
	if sc == "":
		sc = Weather.random_scenario() if OS.get_cmdline_user_args().is_empty() else "afterhour"
	weather.set_scenario(sc)
	if _weather_arg != "" or not is_nan(_hour_arg) or _day_arg > 0:
		weather.scenario = ""
	if _weather_arg != "":
		weather.preset = weather.find_preset(_weather_arg)
	if not is_nan(_hour_arg):
		weather.hour = _hour_arg
		weather.live = false
	if _day_arg > 0:
		weather.day = _day_arg
		weather.live = false
	weather.apply()

