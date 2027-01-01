---
paths:
  - "scripts/features/**"
  - "scripts/{lake,cable_system,turn_buoys}.gd"
  - "shaders/{feature*,pool_water}.gdshader*"
  - "setups/{parts,index}.json"
  - "setups/{setup,training}_*.json"
  - "tools/strand/build_endmast.py"
  - "tools/entwurf/endmast.html"
---

# Features, Hacks und Setups

## `scripts/features/feature_raft.gd` (`FeatureRaft`)

**Schwimmende Features, echte Fahrphysik** (Nutzerentscheidung vom 31.12.2026: überall, auch im Web, mit Wertung): Teile bis `JOIN` 0,35 m Abstand sind ein starres Floß (Hacks, Module, Spine; **Kicker nebeneinander schwimmen einzeln**, Nutzervorgabe, `_beside`), das sich mit den sichtbaren Wellen hebt und neigt (dazu Heckwelle der Fahrer, Aufprall und Bootswelle: `Water.rings_near`/`ring_height`, nur nahe am Fahrer); Höhe, Fangzonen, Pool-Wasser und Ragdoll-Kollision rechnen mit derselben Lage (senkrechte Verschiebung, Grundriss bleibt), beim Absprung zählt die Bewegung mit (`rise`). Lage eines Teils immer über `FeaturePart.rest`/`raft`, nie `global_transform` für Höhen. Schalter und Stärke F4 „Features schwimmen“, Vergleich `--features-fest`. **Ranglisten dafür bewusst nicht neu begonnen** (Nutzer). Im Browser seltener gemessen (`WEB`, Test `--floss-web`)

## `shaders/feature.gdshader`, `feature_rail.gdshader`, `feature_common.gdshaderinc`

(Features aus Eis in der Nikolaus-Session: `feature_eis.gdshaderinc`, aus Basalt im Lava-Szenario: `feature_lava.gdshaderinc`, aus Waffel im Schoko-See: `feature_schoko.gdshaderinc`, als Raumstation im Weltraum: `feature_weltall.gdshaderinc`, Beschreibung in `wetter-wasser.md`. Alle brauchen in `_quad` die UV der Wände: x = 1, y = Abstand zur Oberkante.)

Optik der Features: weißer Kunststoff, **nass glänzend** (Wasserfilm: Klarlack, nass dunkler, Fresnel wie der See; Kratzer und Dreck matt; regelbar im F4-Panel Reiter „Features“: `FeaturePart.WET_DARK`, `WET_FRESNEL`, `WET_ROUGH`, `WET_COAT`, `REFLECT`) und **spiegelt die Umgebung** über Reflection Probes (`FeatureSet.update_reflections`, nahe Teile teilen sich eine – `PROBE_GAP` 3 m, sonst über 60 Probes; UPDATE_ONCE, unsichtbar aufgenommen und danach weich eingeblendet, sonst flackern die Features beim Start; Log `SPIEGELUNG ein`; nur auf die Features über `REFLECT_LAYER`, ab Grafik Mittel, nur im Spiel), mit Kratzern (je Teil eigener Zufall `seed` aus Lage + Bauteil, `FeaturePart._seed`), schwarzes Rail matt mit Längskratzern (`FeaturePart._rail_mat`; graues Pro Rail bleibt Stahl), Verschmutzung vom Wasser aus (`water_dirt`: bis ca. 8 cm über Wasser braun/gelblich, darüber ca. 30 cm grau-fleckiger Verlauf). **Kanten scharf** (`_build_heightfield`): Gitterlinien liegen genau auf den Knickstellen (`_grid_lines`: Auffahrt-Enden, Profilpunkte, seitliche Auffahrt, Bump-Plateau), Maschen werden entlang der passenden Diagonale geteilt, Normalen nur bis `CREASE` 10° geglättet – sonst sahen Kanten rund und am Handy verschwommen aus

## Endmast im See: `tools/strand/build_endmast.py`, `assets/buildings/endmast.glb`, `tools/entwurf/endmast.html`

**Endmast im See** (beide Anlagen gleich; nach unscharfen Fotos und der Beschreibung des Nutzers, Maße geschätzt): einzelner schlanker Gittermast, **12° nach vorne** zum Startmast geneigt (Nutzer), zwei Stützseile nach hinten und je eins zur Seite, die im Wasser verschwinden (der See ist dort 8 bis 12 m tief), Betonsockel. Erst im Entwurf mit Reglern zeigen (`tools/entwurf/endmast.html`, 3D im Browser, ohne Blender), dann die Werte ins Bauskript (`blender -b --factory-startup --python tools/strand/build_endmast.py -- [VORSCHAU]`), `--import`. Bilder stecken nicht im glb: `CableSystem._mast_material` nimmt die der Ufermasten (UV-Spalten `COL` wie in `build_mast.py`; Normalen und Rauheit nur am Desktop). Gesperrt: Rollenmitte bei x = z = 0 auf `Lake.CABLE_Y` (Seil, Fahrphysik). Der Fuß steht `CableSystem.END_MAST_FOOT` hinter der Rolle (gleich `FOOT_Z` im Bauskript; daran läuft der Strom beim Mast-Blitz hinunter, `Storm.strike_mast`). Sturzbereich `Lake.MAST_B_RADIUS` 3 m ist unverändert (Physik)

## Features unter dem Seil

**Features unter dem Seil** (manche Setups): Operator bringt die Handle nie dorthin, Skip (Strg) setzt einen nicht dort ab, sondern davor oder dahinter (`FeatureSet.cable_free_z`: Streifen ±1,6 m, 1 m Abstand, Lücken unter 3 m zählen nicht; Seite wechselt erst, wenn die andere 4 m näher ist). Der Operator fährt gleich dorthin, wo der Fahrer nach dem Sturz zur Ruhe kommt (`Rider.rest_pos`); **sobald man schwimmen kann (`Rider.settled`), steht sein Ziel fest** (`main.gd _fetch_lock`) – folgte es dem Schwimmer, erreichte der Carrier nie HOLD (greifen geht nur dann) und man kreiste um die Handle. Geschwommen wird zur Stelle, wo die Handle liegen wird (`Rider._handle_goal`, nicht hinter der wandernden Handle her); nah am Ziel dreht der Schwimmer enger als `SWIM_TURN` (sonst Wendekreis > `GRAB_DIST`).

## Features/Setups

Features/Setups:
- **Hack** = mehrere Features, die zusammenstehen (≤ 0,8 m). Gängige Kombinationen heißen **nicht**
  „Hack“: Module aus mehreren Teilen (`group_name`, z. B. Pyramid Series, Spine Kicker, Port
  Plaza), Ollie Box + Ollie Box Ledge, Kicker nebeneinander.
- Zwei Cheese Wedges zusammen stehen immer **Rücken an Rücken** (zweiter mit `dir` andersherum).
- Down Ledge: 20 m, Profil `[[0,-0.1],[1.0,0.5],[5.5,1.9],[19.5,0.8],[20,-0.15]]` (kleine Safety
  vorne, steil hoch, lang abfallend, hintere Safety bis ins Wasser). Kein Add-on-Rail.
- A-Frame Rail (Pyramid Series): 0,6 m breit, oben ganz schwarzes Halbrund-Rail, gerade hoch / flache Mitte / gerade runter,
  vorne/hinten steile gerade Safety, die ins Halbrund schneidet (`top_rail`, `safety_slope`); Oberkante 1,5 m.
  Pyramid: 5 Flächen (`FeaturePart._build_pyramid`) – Transitions vorne/hinten (`ramp_curve` 1,6) und seitlich auf der Seilseite (`side_curve` 1,1), alle beginnen unter Wasser; jede ist eine eigene, verlängerte Fläche, ineinandergeschoben (Minimum in `height_local`) – die Schnittlinie ist der scharfe, geschwungene Grat; Top mit klaren Kanten; hinten senkrechte Wand.
- Pop auf Rampen/Kickern nie schwächer als ein Ollie (`Rider._pop`).
- **Pipe** (`FeaturePart._build_pipe`, Form nach vier Fotos, vom Nutzer als 3D abgenommen; **Maße bewusst die alten**: Rohr 1,2 m dick, Oberkante 1,05 m, der Hersteller nennt 93 cm). Rund bis an die Auffahrt; die ist eine **ebene Platte**
  (2,2 m, ca. 28°), schneidet das Rohr schräg ab (ovale Kante) und bleibt ab der halben Rohrhöhe gerade und so breit wie das Rohr – dahinter ist unten links und rechts eine kleine Lücke, gewollt. Physik dazu `_pipe_plate`/`_pipe_tube`.
  Die Umstellung aller Features auf Herstellermaße (UNIT) ist zurückgestellt, nur auf Ansage des Nutzers.
- **Port Plaza** = ein Modul (kein eigener Plaza Kicker), Slider mit halbrunder Oberkante (0,9 → 1,55 m), vorne/hinten
  steile gerade Safety ins Halbrund (wie A-Frame Rail), hinten breiter Teil aus Safety 1,2 m + Kicker-Schräge 2,35 m auf 1,1 m; dahinter meist ein normaler Cheese Wedge (1,1 m, keine eigene Höhe) – Plaza + Wedge ist kein Hack.
  Interne Teile `_plaza_*` (mit `_` = nicht im Editor).
- Uprail 7,5 m. Transition Rail: 4 m breit, Körper 1,235 m, flacher Abschluss 36 cm (`TR_FLAT`), darauf ein dickes schwarzes Rail (46 cm, `TR_RAIL_R`): steht
  außen ca. 5 cm über, zur Transition nur 1,5 cm (`TR_TUCK`), nur das untere Viertel steckt im Körper (Oberkante 1,58 m). Seitlich von der Transition ohne Sprung aufs Rail: Fahrphysik hat dort eine weiche Auffahrt (`_tr_lip`, ab `TR_LIP` 0,3 m vor dem Transitions-Ende), sonst wäre die Stufe ein Sturz. Setup-Positionen beziehen sich auf die alte Breite 3,2 m (`FeatureSet.TR_REF_WIDTH`):
  breiter wird es nur zur Seilseite, Rail und Rückwand bleiben, wo Nachbarn anschließen. Rampen vorne/hinten gerade, von allen Seiten befahrbar, löst keinen Sturz aus.
  Grafik aus genau seinen Flächen (`FeaturePart._build_transition_body` / `_build_transition_rail`): Rampen als Ebenen bis exakt auf die Schnittkante (von vorne = Querschnitt), Transition läuft unter dem Überstand weiter, Rail-Rohr von der Rampenebene abgeschnitten (verschmilzt mit der Rampe, setzt sich zur Transition mit der Rundung ab); ohne Rampe hinten (1/2) Wand mit Querschnitt.
- **6-Stair Pool** (UNIT 6SP001, `stair_pool_6`, Utopia, Pool Party, Challenge Pool): Rampe 5 m auf den Rand 1,35 m, Becken 15 × 3,8 m mit **echtem
  Wasser** auf 1,1 m (Typ `pool`: `Water.height_at` liefert im Becken dessen Spiegel + Grundwellen + eigene Kreiswellen
  `_pool_points` (Heckwelle, Landung, Sturz nur im Becken), `FeatureSet.pool_level`, `water.features`; Wasserfläche mit dem
  **See-Shader** (`Water._pool_material`, gleiche Farbe/Effekte; Editor/Vorschau Ersatz `pool_water.gdshader`); Fahren, Landen,
  Einsinken, Gischt, Ragdoll wie auf dem See; Boden nur als Kollision), Rand = Ledge `_pool_coping`. Slider der Ausgänge
  **40 cm höher als der Rand** (1,75 m), vorne eine steile Safety ab Randhöhe (`safety_h` 1,35, `safety_slope`), beim Rail schneidet
  sie ins Halbrund wie beim A-Frame; hinten senkrecht. Am Ende zwei
  Ausgänge (verschachtelte Gruppen `_6sp_*` mit `"pool_exit"`, `@left`/`@right`, Zeile `exit_left`/`exit_right`, `mirror_x`), je Treppe
  innen (Typ `stairs`, 6 Stufen, Physik = Linie über die Stufenkanten) + Ledge/Rail außen. **Treppe nur im Drift** (Strg), hoch wie
  runter, dann glatt wie die Ollie Box; ohne Drift Sturz „Treppe nur im Drift!“ (nur Spieler). Sturz im Becken: schwimmt zur Treppe
  und darüber hinaus (`pool_zone_at`, `pool_exit`, dort kein `push_out`). Maße teils aus Renderbildern geschätzt (Nutzer festgelegt:
  Wasser nicht bündig mit dem Rand, Rest unter Wasser, beide Richtungen befahrbar).
- **Pool-Tricks** (`Rider._pool_jump`, `_track_stairs`, Konstanten `POOL_*`/`STAIR_*`/`COPING_LINK_*`, Signal `pool_trick` mit id/name/points/
  height/width/speed/dist): Pool Drop +100, Pool Gap +400 (Landung hinter dem Becken; bei 30 km/h kaum zu schaffen), Stair Gap +200
  (Landung hinter der Treppe, `FeatureSet.pool_stairs_end`), Stair Drift 150 / Stair Climb 250 (beim Verlassen der Treppe auf der
  anderen Seite), Pool Coping to … +150 (Ausgang beginnt bis `COPING_LINK_GAP` 1,5 s nach dem Rand-Slide). Alle in der Kombination.
- Pools stehen in **Utopia** (T2 s 87,3 rechts; T1 s 99,5 x 11,5 mit Donkey Rail / Double Kinked Ledge), im Setup **Pool Party** (T2 zwei,
  einer zum Steg mit Double Kinked Rail / Flat Down Ledge; T1 einer mit Low to High Rail / Flat Down Ledge) und im Challenge-Setup
  `training_pool.json` (Pool A rechts s 65, Pool B rechts s 120, Pool C links s 65). Challenge-Modus **Pool** (`kind: "pool"`, `trick`
  = gemessener Pool-Trick, `special` mit `need` = Punkte; Messwert `speed` in km/h), dazu Ausgangs-Serie als `kind: "slide"`.
- Schwimmen: liegt die Handle im Sicherheitsabstand eines Features, plant der Weg mit 0,35 m drum herum; Ecken werden erst abgehakt und
  der Zielpunkt voraus nur angepeilt, wenn der Weg dorthin frei ist (`FeatureSet.swim_clear`) – sonst schwamm man gegen dünne Teile.
- Positionen kommen aus den Plan-Fotos (`fotos/`); die Pläne sind nicht maßstäblich, Maße aus
  dem Katalog. Beim Nachstellen von Hacks: vorne/hinten und Seiten genau mit dem Foto abgleichen.
- T1-Steg ist 5 cm höher als T2 (`Lake.DOCK_T1_Y`).
