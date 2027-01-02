---
paths:
  - "scripts/{training,challenge,achievements}.gd"
  - "scripts/ui/{task_panel,film_cam,trophy}.gd"
  - "scripts/{camera_lens,motion_blur}.gd"
  - "shaders/bewegung.glsl"
  - "scripts/npcs/film_crew.gd"
  - "setups/training_*.json"
---

# Spielmodi, Punkte, Szenarien, Erfolge

## Spielmodi

Spielmodi (`scripts/training.gd` Daten, `scripts/challenge.gd` Ablauf, `scripts/ui/task_panel.gd` Fenster):
- **Competition** = die Runde auf Zeit (alles unter „Spiel“). Daneben die **Community Challenge** (im Spiel kurz „Challenge“,
  nie „Training“/„Aufgabe“ schreiben; im Code heißen sie weiter Training/Task): **Wenden, Kicker, Slider, Invert Training**, je
  mehrere Aufgaben (leicht → schwer), jede misst einen Wert → **Bronze/Silber/Gold** (Schwellen in `Training.MODES`,
  vom Nutzer fein justiert). Bestwerte in user://settings.cfg [medaillen]; **Tests speichern nichts**.
- Modi: Wenden, Kicker, Slider, **Pool** (am 6-Stair Pool, siehe Features/Setups), **Invert Training** (id `raley`; je Aufgabe genau ein Trick: `trick` = Name wie im Spiel, `rank` = Zusätze; anderer Trick = fehlgeschlagen, mehr = „Junge mach mal langsam!“; Versuch endet spätestens, wenn die Anlage zur nächsten Wende bremst; Raley zweimal: Höhe (Gold 5 m) und Weite, Messwert `width` = waagrecht Absprung → Landung (Gold 26 m); `"lb": 1` = Ranglisten und eigene Bestwerte neu, Schlüssel `MODUS.ID@lbN`), **Sprung-Start** (Nolli, Raley Start vom Steg), **Driften**, **Transfer** (auf echten Setups, `terminal`/`setup` je Aufgabe, `via` = Start-Feature,
  `target` = Ziel, je per Anzeigename; zählt nur: auf dem Start-Feature fahren, abspringen, aus der Luft aufs Ziel; Klein/Groß/Special messen die Sprunghöhe im Flug Start-Feature → Ziel (`_xfer_h`), Special Press die Press-Sekunden). Nach gewertetem Versuch **1,4 s ausrollen** (`Challenge.OUTRO`), dann Fenster.
  Startseite im Querformat zweispaltig (links Modi, rechts Terminal/Setup bzw. Aufgaben; Handy quer: Start links).
- Aufgabe setzt Fahrer + Carrier **in voller Fahrt** kurz vor die Stelle (`Rider.place`, `CableSystem.place_running`),
  jeder Versuch wieder dort (auch Kamera). Sturz/Seil verloren/verpasst: **kein Bergungs- oder Ergebnis-Fenster** (nach Sturz/Seilverlust erst `Challenge.CRASH_WAIT` 1,2 s den Sturz zeigen),
  sofort neuer Versuch mit Countdown; Fenster nur bei gewertetem Versuch. Immer Terminal 2, 30 km/h, 16 m Seil. Eigene Setups
  `setups/training_*.json` (nicht in index.json): leer (Wenden/Raley), Kicker M+L wie Setup B, Slider-Park
  (rechts Full Pipe, Rail, A-Frame, Pipe; links 100 m Long Rail).
- **Jeder Start mit Countdown 3 – 2 – 1 – GO** (`Challenge.countdown`), dazu Ansage **englisch** „three, two, one, go“
  (`assets/sounds/countdown/`, Windows-Stimme Zira, Stille abgeschnitten; `Sfx.say_count`, spielt auch in der Pause): Competition fährt bei GO los (Szene läuft; auch nach R/☰ zurück zum Steg),
  Aufgaben stehen bis GO (SceneTree.paused).
- **Rail to Rail** (Modus id `r2r`, `kind: "r2r"`, `chain` = so viele Slider hintereinander, jeder per Transfer vom vorigen; Setup `setups/training_rail.json`): **Pipe to Pipe** (rechts außen kurz → innen lang) und **Pipe to Pipe to Pipe** (links drei versetzte Pipes zur Seilmitte); Messwert Meter auf dem letzten Slider (`slide_ended` mit `transfer`); zwischendurch Wasser = kein Wert. Test `--mode=r2r:1 --mode-auto --lane=8.5 --hop=-1,1` bzw. `--mode=r2r:2 --mode-auto --lane=-11.5 --hop=1,2` (Autopilot ca. 15,3 m bzw. 16,1 m).
- **Slider Special** und **Ollie in Boardslide Nosepress** (`kind: "special"`, `combo` je Slider; metric count = geschaffte Slider,
  sonst bester Messwert einer geschafften Station, z. B. Meter; fertig, sobald alle Stationen gewertet sind): Stationen = Slider-Gruppen (Full Pipe = 2 Teile) nach s; je
  Station Ollie on (Slide beginnt < 0,2 s nach Landung, nicht über die Auffahrt), Drehung on/out (halbe Drehungen), Stellung
  überwiegend, Press > halbe Slide-Zeit; Abgang wird gewertet, wenn das Brett wieder im Wasser ist. Test-Ausgabe `SPECIAL …`.
- **Filmteam** (`scripts/npcs/film_crew.gd`, Einstellung `film`: 0 Zufall, 1 Boot, 2 Drohne, 3 aus; pro Challenge gewählt): rotes
  **Kunststoffboot** von T2 (kein Schlauchboot; `FilmCrew.make_boat()`, auch am Liegeplatz in `beach.gd`) fährt auf der Spur
  x = −15 (Seeseite) 12 m vor dem Fahrer mit, bremst vor dem Spurende (15 m vor den Wendepunkten) und wartet, wendet immer
  über die Seeseite; Fahrer an der Pinne (`Person` "boat_driver"), Kamerafrau stehend ("filmer"). Motorgeräusch `Sfx.make_outboard_loop`
  (synthetisch, Zündstöße), Tonhöhe/Lautstärke nach Bootstempo. Oder **FPV-Drohne** vorne-seitlich
  über dem Fahrer, Pilot mit FPV-Brille und Funke an der vorderen Ecke des T2-Startstegs ("pilot"). Jeder Versuch setzt beides neu (`snap`). **Fotos** (`scripts/ui/film_cam.gd`, eigener SubViewport in derselben Welt, rendert nur mit Filmteam: Camcorder der Kamerafrau mit Auto-Zoom bzw. Action-Kamera der Drohne, kippt mit). **Kein Livebild während der Fahrt** (Nutzervorgabe vom 30.12.2026, war links oben). Fotos im Versuch: Absprung, höchster Punkt, Landung (nach > 0,45 s Flug), Slider (0,35 s drauf), kein Sturzfoto; gewerteter Versuch: letzte 3 im Ergebnisfenster (`TaskPanel.show_result`, ohne Foto eins beim Ende). Headless keine Fotos; Log `FOTO n`; Test `--fotos=ORDNER` speichert sie als PNG (sicher klappt `--set=film=1 --mode=slider:1 --mode-auto --go=0.5 --lane=6.9`).
- **Tiefen- und Bewegungsunschärfe** (`scripts/camera_lens.gd` `CameraLens`, `scripts/motion_blur.gd`, `shaders/bewegung.glsl`; nur Desktop-Renderer): **nur für die Fotos des
  Filmteams und für Filmaufnahmen der Webseite, nie beim Spielen** (Nutzervorgabe vom 1.1.2027: bringt dort nichts). Fotos: Hintergrund weich und mitgezogen, Fahrer scharf,
  Regler F4 „Fotos“ (`PHOTO_*`). Film: Startargument `--unschaerfe=TIEFE,BEWEGUNG[,AB]`, folgt der gerade sichtbaren Kamera; scharf ist die Figur, sonst die Bildmitte
  (`main.gd _film_focus`); für Videos mit 30 Bildern/s `1,2`, für Strandszenen früher weich, z. B. `3,2,1.5`. `motion_blur.gd` **ohne `class_name` und nur per `load()`** (die Klassen
  fehlen im Browser). Netze, die nachrücken, ohne dass sich etwas bewegt (Wassergitter), brauchen `RenderingServer.instance_teleport`.
- **Driften** (`kind` drift_spin / drift_turn / drift_after, `Rider.drifting`): 360er im Drift zwischen den roten Bojen (Brett-Yaw im Drift
  aufsummiert, je volle Umdrehung eine, links/rechts getrennt, höchstens `SPIN_EACH` 5 je Richtung; Drift lösen setzt zurück), Wende im Drift (Anteil vom Bremsen des Carriers bis das Seil wieder zieht,
  nur gleitend: Sinkpegel < `DRIFT_SINK` 0,15; ohne Schwung Silber, mit Rauskanten Gold), Drift nach Feature (T2 Juli & August, längster Drift,
  der bis 0,3 s nach Feature/Sprung beginnt), **Drift-Press** (**Nosepress vorübergehend aus**: `Rider.DPRESS_NOSE_ON` false, Challenges Nosepress/Press-Wechsel geparkt in `Training.NOSE_TASKS`; `kind: "dpress"`, `press` tail/nose/switch; immer T2 vor dem vorderen Wendepunkt, `turn: "a"`; voller Press ab `DPRESS_FULL` 0,6; **↓ drückt immer das in Fahrtrichtung hintere Ende** – switch (Tail voraus) ist alles gespiegelt (`Rider._dpress_lead`, beim Press-Beginn festgehalten; `_dpress_vis` relativ zur Fahrt, `_dpress_board()` am Brett für Pose/Kippung/Hände, Bezug +180°); im Press weiter Drift (Momentum bleibt), ←/→ dreht das Brett langsam (`DPRESS_TURN`), geht bei jedem Tempo; erlaubter Drift-Winkel zur **Fahrtrichtung** (`Rider._drift_angle`, **symmetrisch** links/rechts; Bezug `Rider.drift_ref_yaw`: das gedrückte Ende schleift hinten – Tailpress 0 = Nose in Fahrtrichtung, **Nosepress um `DPRESS_NOSE_REF` 90° versetzt** (0 = Brett quer, vorher eindrehen; Vorzeichen/Wert im F4 regelbar); ohne Press Nose oder Tail, was näher liegt) = unter `DPRESS_SPEED` nur bis zum Anfang des Sweet Spots (`DPRESS_FALL_ANG` − `DPRESS_SWEET`), ab `DPRESS_SPEED` bis `DPRESS_FALL_ANG` 86° (Übergang `DPRESS_SPEED_BAND` 1 m/s darunter) – `DPRESS_SPEED` ist also die Tempo-Schwelle für den Sweet Spot; darüber Sturz; **Sweet Spot**: fest (wandert nicht mit dem Tempo; zu langsam = erlaubter Winkel reicht nicht hinein) in den letzten `DPRESS_SWEET` 0,8 rad (ca. 46°) vor `DPRESS_FALL_ANG` bremst der Press nicht, darunter linear bis `DPRESS_DRAG` (längs voll); Bezug = geglättete Fahrtrichtung (`DPRESS_DIR_RATE`), unter `DPRESS_CRASH_MIN` 3 m/s kein Sturz (Seil dreht einen am Ende der Wende herum); Tail/Nose = **Anteil der Wende im vollen Press** (metric `press_share`, vom Bremsen des Carriers bis das Seil wieder zieht, nur gleitend Sinkpegel < 0,15, Absaufen = kein Wert; Gold 95 % – Technik: hart rauskanten, im Drift erst weit quer drehen, dann pressen), Wechsel = Nose↔Tail in einem Drift; Ende, wenn die Wende durch ist). Test ohne Autopilot (der driftet nicht): `--hold=release@1-40,steer_right@1-40`; Drift-Press: `--dpress-hold=GRAD` hält den Winkel automatisch (Ausgabe `DPRESS …`), z. B. `--mode=drift:4 --go=0.5 --dpress-hold=78 --hold=steer_right@3-3.5,steer_left@3.5-5.2,release@5.2-20,pitch_back@5.6-20` = 91 %.
- **Sauberer Neustart** (Nutzervorgabe: nichts von der Fahrt davor darf weiterlaufen): `Rider.reset()` stellt **alle** Variablen des Fahrers auf den
  Stand nach `_ready` zurück (`_fresh`, `run_state()`); nur was in `Rider.KEEP` steht, bleibt (Einstellungen, Aussehen, Startplatz, Punkte). **Neue Einstellung
  am Fahrer = in `KEEP` eintragen**, neuer Fahrzustand braucht nichts. Alles andere hängt am Signal `Rider.restarted` (Töne `Sfx.stop_all`, Vibration,
  `main.gd _forget_run` für angefangene Wende und Bergung) bzw. wird in `Challenge._place_and_freeze` geleert (`Hud.clear_run`, Heckwelle, Kamera
  `snap`); Gischt immer über `Spray.clear(emitter)` (Tropfen und Schleier sind eigene Emitter). Bis GO wirken keine Tasten (`Rider.input_locked`), eine
  gehaltene Sprungtaste zählt erst nach dem Loslassen. Der Fahrer wird auf die Welle gesetzt (`place`; auf Höhe 0 warf ihn ein Kamm gleich hoch) und
  nimmt seine Haltung vor dem Anhalten fertig ein (`settle_pose`). Ein überholter Countdown (R, Startseite) hört über `_run_id` auf. Jeder Testlauf mit
  `--autotest --passive --mode=…` prüft jeden Neustart, Log `NEUSTART Versuch N: sauber` oder was übrig blieb.
- Test: `--mode=kicker:2 --go=0.5` (Fenster bestätigen), `--mode-auto` (Autopilot fährt), `--lane=X` (Spur halten),
  `--jump-at=S`. Ausgabe `CHALLENGE …: Wert Medaille N`. Kalibrierung: Autopilot schafft Wenden mit Bronze (ca. 46 % eingesunken, seit schnellerem Einsinken `SINK_RATE` 0,9),
  Kicker M ohne Absprung 1,6 m, mit Absprung an der Kante ca. 2,6 m (L ca. 3,2 m; vor dem Schrägen-Umbau 3,0 / 3,8 m), Full Pipe 13 m.

## Geheime Erfolge

Geheime Erfolge (`scripts/achievements.gd`, Liste auf der Startseite Taste „Erfolge“, Meldung `AchievementToast` im HUD bzw. am Strand, dort ist das HUD aus; Aufruf `Hud.show_achievement`):
- Immer **15 Plätze** (`SLOTS`), nicht erreichte ausgegraut („Geheim“, ohne Text); neue Erfolge hinten an `LIST` hängen.
  Gespeichert in user://settings.cfg [erfolge] (Datum); **Tests speichern nichts** (jedes Kommandozeilen-Argument).
  Freischalten über `main.gd _unlock_achievement(id)` (nicht hinter der Startseite). Test: `--screen=@erfolge --erfolg=fisch`.
- **Fischkontakt** (`fisch`): mit dem springenden Hecht zusammenstoßen (`Ambient.pike_hit`). Damit er erreichbar ist,
  springt er in `PIKE_CLOSE` 15 % der Fälle knapp vor dem Fahrer (±2 m daneben, hinlenken). Test `--pike-at=S` (genau in der Spur).
- **Nass gespritzt** (`sup`): mit > 6 m/s (`SPRAY_SPEED`) bis 3 m an einem SUP vorbei (`Ambient.sup_splashed`, Paddler wackelt).
  **Zwischen den Bahnen fährt nie ein SUP (verboten).** Zwei im Badebereich, zwei in der Seemitte (`SUP_CENTER`); ab und zu
  kommt einer herüber bis x = −12,5 (`SUP_COME_X`, nur einer gleichzeitig). Ab x = −18 legt das **rote Boot** ab
  (`FilmCrew.chase`, Modus "patrol", nur ohne Challenge, nur der Fahrer an Bord): Spur x = −19, hält 4 m seeseitig neben ihm,
  er paddelt zurück (`Ambient.send_back`), Boot legt wieder an. Test `--sup-at=S` (Log `BOOT …`).
- **Steg-Landung** (`steg`): aus der Luft (> 0,3 s) auf dem eigenen Startsteg landen (`Rider.landed_on_dock`). Mit 16 m Seil
  unerreichbar (Ufer-Wende 28 m), erst mit langem Seil (ab ca. 20 m). Test `--drop-at=2` (Fahrer über den Steg in die Luft).
- **Insekten fressen** (`insekt`): Mückenschwärme (`INSECT_S`, 3 m vor dem Waldrand rechts neben T1, 8–20 m vom Seil, Kopfhöhe)
  durchfahren (`Ambient.insect_eaten`). Test `--terminal=T1 --drop-at=8,40.1,0.3,-25.6`.
- **Boot crash** (`boot`): ins rote Boot fahren (= Sturz „Ins Boot gefahren!“) oder beim Sturz als Ragdoll hineinfallen
  (`main.gd _check_boat`, `FilmCrew.in_boat`: Rumpf-Grundriss, fahrend +0,25 m; schwimmend zählt nicht). Gilt für das Filmteam-/Patrouillen-Boot
  und das Boot am Liegeplatz. Innenboden hat einen Kollisionskörper (`LAYER_COLLIDE`), die Ragdoll bleibt im Boot liegen. Test `--drop-at=4,boot`.
- **Was ein Frechdachs** (`frechdachs`): Haubentaucher taucht vor einem ab (liegt in der Fahrspur, ±2,5 m) und hinter einem auf der anderen
  Seite wieder auf (`Wildlife.grebe_sneaked`). Einer lebt nahe der T2-Spur.
- **Schwanenliebe** (`schwanenliebe`): das Schwanenpaar formt mit den Hälsen ein Herz (alle 45–90 s, 11 s lang), Fahrer bis `HEART_SEE` 20 m dran.
  **Keine Tier-Ärgern-Erfolge** (Nutzerwunsch: nichts Tierquälerisches, lieber was Süßes; Schwäne weichen aus).
- **Zugvogel** (`zugvogel`): Raley-Absprung, während der Kranichzug über dem See ist (`Wildlife.cranes_overhead`, Okt./Nov., Feb./März).
- **Badegast** (`badegast`): Hitzetag, Luftmatratze nass spritzen wie beim SUP; ein „Schläfer“ treibt ab und zu bis x = −13,5 an die Bahn.
- **Arschbombe** (`arschbombe`): aus der Luft gestürzt und ins Becken des 6-Stair Pools geklatscht (`Rider.pool_bomb`:
  Sturz im Flug, erster Platscher im Becken). Test `--erfolg=arschbombe`.
- **Süße Träume** (`schokotraum`), **Raketenklo** (`raketenklo`), **Höllenritt** (`hoellenritt`): über den versteckten Zugang am Strand ins verrückte
  Szenario gekommen (`BeachDream.ERFOLG`, nicht per Entwickler-Taste). Einzige Erfolge im Strand-Modus (`_unlock_achievement(id, true)`). Statistik wie alle
  als `erfolg/ID`, also einmal je Gerät. Neuer Zugang = neuer Erfolg.
- **Blitzableiter** (`blitz`): Szenario „Gewitter – YOLO“: Blitze alle 1–5 s knapp neben dem Fahrer (rundum), Volltreffer 0,75 %
  (frühestens 90 s nach Start/letztem Treffer) = Sturz „Vom Blitz getroffen!“ (`Storm`, Licht `Weather.flash`, Donner `Sfx.thunder`).
- **Ho ho ho!** (`nikolaus`): am 6. Dezember im Schnee eine Wende schaffen (`Weather.is_nikolaus`, in `_track_turn`). Das Szenario
  „Nikolaus-Session“ ist versteckt (siehe unten), auch am echten 6. Dezember nicht gewürfelt (Nutzervorgabe). Test `--scenario=nikolaus`.

## Spiel

Spiel (Competition):
- Runde **7:30** (Einstellung „Competition: Rundenlänge“), Start nach Countdown. Danach holt der Operator den Fahrer zum Start; man bleibt im Spiel, Ergebnis-Fenster (`main.gd round_panel`, `TaskPanel.show_round`): Punkte und Platz in der Rangliste groß, „Erneut spielen“ (Standard) / „Zurück“ (Startseite). Das HUD zeigt Punkte und 0:00 bis zum Neustart.
- **2-Mast-Prinzip: niemand muss zurück zum Start.** Seil verloren → kein Sturz, ausgleiten und
  einsinken. Nach Sturz bringt der Operator die Handle auf Höhe des Fahrers; schwimmen (Bauchlage,
  Kraulen, Brett hinten oben), greifen, **Deep-Water-Start** (liegen bleiben bis das Seil spannt,
  dann langsam aufstehen). Wasserstart immer Richtung des **weiter entfernten** Wendepunkts.
- Strafzeit: Strg nach Sturz −1:00 (sofort unter dem Seil weiter), R zurück zum Steg −2:00.
- Einsinken: Brett trägt nur mit Seilzug oder Tempo. Schlaffes Seil + langsam = absaufen (wie
  Wasserstart, keine Punkte für die Wende). Wende: 15 Punkte, außen um die weiße Boje 30.
- **Szenario** (`Weather.SCENARIOS`: Datum, Uhrzeit, Wetter, Extras `mist`/`rainbow`/`trails`; Name auf der Startseite unter
  „Wakeport Raunheim“): Auswahl **SZENARIO direkt im Startseiten-Menü** mit Weiter-Taste daneben (wie Z: **alle normalen Szenarien der Reihe nach, kein Zufall, keine Ausschlussliste** – Nutzervorgabe; `Weather.next_scenario`, stellt das Szenario fest ein; Symbol gezeichnet, `_draw_next`) – die wenigsten gehen in die Einstellungen, Einstellung `scenario`,
  Standard „Zufällig“ = nach jedem Spiel neu gewürfelt, sobald die Startseite aufgeht (`main.gd _roll_scenario`, nie dasselbe zweimal;
  R/Neustart/nächste Challenge würfeln nicht). „Zufällig“ zieht aus allen normalen, auch Nacht und Gewitter.
  Wetter/Datum/Uhrzeit von Hand (Einstellungen → Welt) bleiben bis zum Neustart. Vom Nutzer festgelegt: **After Hour Raley Session** (18. Aug.
  19:45 sonnig), **Early Bird Session** (8. Sep. 8:45 Dunst + Bodennebel), **Hochsommer. Was für eine Hitze** (6. Juli 12:00);
  dazu Regen, Nacht, Sonne hinter den Bäumen (Baumschatten halb über der Bahn), Nach dem Schauer (Regenbogen), Blaue Stunde,
  Goldener Oktober, Kondensstreifen, Gewitter, Wenn der Himmel aufreißt (Lichtstrahlen). **Verrückte Szenarien** (`special` in `SCENARIOS`: `nikolaus`, `lava`, `schoko`, `weltraum`) sind **versteckt** (Nutzervorgabe: die normalen simulieren Wetter und Jahreszeiten, die verrückten sind davon getrennt): nicht in der Auswahl, nie zufällig, nicht mit Z (`Weather.regular()`), nicht in README und Hilfe verraten. Sie werden nie als Einstellung gespeichert und gelten bis zur nächsten Startseite oder bis Z (weiter nach dem Szenario davor, `_before`); fahren kann man darin normal, auch mit Rangliste. Zugänge am Strand (`scripts/beach_dream.gd`, `BeachDream`): **Schoko-See** = im Hochsommer auf ein freies Handtuch legen (man träumt davon), **Weltraum** = auf die Toilette setzen (Kabine rumpelt und hebt ab), **Lava** = im Sommer mit dem Boot an den großen Rahmen im Wasserpark fahren (`wasserpark_019_rahmen_gross`, 2 m drumherum zählen mit, `WaterPark.at_gate`; nach einem Umbau des Parks im Master muss `park_rahmen_gross` bleiben); auf demselben Weg zurück. **Nikolaus** (Nutzervorgabe: auch verrückt) = Einstellungen → Welt, Datum auf den 6. Dezember stellen und `NIKOLAUS_WAIT` stehen lassen (`Weather.set_day`; stellt man weiter, kommt das Wetter von vorher zurück). Für Entwicklung und Demos aus dem Projekt gestartet (nicht im Browser, nicht in der Windows-Version) weiter per Taste: Umschalt + Ziffer, Ziffernblock −, *, / und Komma (`Weather.SCENARIO_KEYS_PAD`, keine mehr frei). Neue hinten anhängen. Tests nehmen fest `afterhour` (`--scenario=ID`).
  Wetter/Uhrzeit werden nicht gespeichert, „Jetzt“ nur auf Knopfdruck.
- Jubel (und beim Sturz ein enttäuschter Ruf aus `assets/sounds/negativ`, 0,4 s danach): nur vom **eigenen Operator**, immer nur **ein** Ruf (kein neuer, solange einer läuft + 3 s).
- Flugzeuge: Anflug Frankfurt (Betriebsrichtung 07) tief über dem See. Geräusch **ohne reine Töne**
  (Pfeifen klang am Handy wie Piepen).

## Punkte

Punkte (Konstanten oben in `rider.gd`):
- **Slides vor Drehungen** (sonst „spin to win“). Slide: 150 + 150/s, Boardslide +100, Press +100,
  Rail/Pipe ×1,5, Transition Rail ×1,3. Air: 50/s Flugzeit, 50 pro 180° (gezählt wird nur, was der Fahrer selbst dreht, gegenüber der Flugrichtung: `Rider._turn`; ab 100° eine 180, ab 280° eine 360). Raley +150,
  Front-/Backroll je 300.
- **Kombination nur auf Features** (`Rider._tick_combo`): 2. Trick ×2, 3. ×3 … solange man von Feature zu Feature kommt (Luft, Slider,
  Rail to Rail); ein Sprung aus dem Wasser aufs Feature (auch Invert) beginnt sie. **Normal aufs Wasser = vorbei** (der Trick, der dort
  landet, zählt noch mit), auf dem Wasser springen gibt nur Einzel-Tricks. **Ausnahme Drift**: vom Feature im Drift aufs Wasser (gelandet
  oder abgefahren) und ohne Absetzen weiterdriften bis zum nächsten Feature = läuft weiter. **Pool-Becken** zählt wie ein Feature (`water.pool_level`): dort läuft sie auch ohne Drift weiter, nächster Trick „Pool Ride to …“ (`_via_pool`). Sturz/Absaufen beendet.
  Keine Zeitgrenze. Punkte-Regeln der Competition: `Leaderboard.POINTS` (nur Competition-Ranglisten neu).
- **Jubel** nur bei hohen Punkten: ein Trick (mit Kombination) ab `Sfx.CHEER_MIN` 1000, großer Jubel ab `CHEER_BIG` 2000.
