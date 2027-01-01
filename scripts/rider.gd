class_name Rider
extends Node3D
## Fahrer-Physik – komplett eigene Steuerung auf Basis des Zugseils.
##
## Kräfte auf den Fahrer:
##  * Zugseil: einseitige Feder (zieht nur, wenn gespannt) vom Griff zum Carrier
##  * Wasserwiderstand längs zum Brett (gering, solange das Brett gleitet)
##  * Kanten-Grip quer zum Brett (hoch) – lenkt den Seilzug in Fahrt entlang des Bretts um.
##    Dadurch kann man nach außen schwingen und schneller werden als der Carrier.
##  * In der Luft: Schwerkraft + Seilzug (zieht nach oben/vorne)

signal crashed(reason: String)
signal trick_landed(trick_name: String, points: int)
signal bumped                    # kleines "Ups": über eine Boje oder einen Steg gerumpelt
signal wall_bumped(strength: float)   # gegen ein Feature gefahren und abgefangen (0..1)
signal rope_lost(reason: String) # Handle verloren (kein Sturz): ausgleiten, absinken, schwimmen
signal grabbed                   # nach dem Schwimmen die Handle wieder gegriffen
signal sank                      # zu langsam geworden und abgesoffen: wie ein Wasserstart
signal landed_on_dock            # aus der Luft auf dem Startsteg gelandet (geheimer Erfolg)
signal touched_down(fall: float)  # aus der Luft gelandet (Wasser oder Feature), fall = Fallgeschwindigkeit m/s
signal restarted                 # Neustart (Steg/Versuch): Sounds stoppen
signal dock_yanked               # Sprung-Start: Seil reißt einen vom Steg
signal skipped                   #Abkürzung (Leertaste): Handle sofort da – kostet Strafzeit
signal body_splashed(strength: float)   # Sturz: Körper(teil) klatscht ins Wasser (0..1)
signal body_hit(strength: float)        # Sturz: Körper prallt hart an ein Feature (0..1)
## Für die Spielmodi (Challenge): Landung nach einem Sprung bzw. Ende eines Slides, mit Messwerten
signal jump_landed(info: Dictionary)   # raley, air_time, half_turns, rolls, popped, points
signal jumped(info: Dictionary)        # Absprung (Leertaste): raley, tension, speed, load, vy – für Test-Ausgaben
signal pool_trick(info: Dictionary)    # 6-Stair Pool: id drop/gap/stair_gap/stair_down/stair_up/coping_link, name, points, height, width, speed, dist
signal pool_bomb                         # aus der Luft ins Becken gestürzt (geheimer Erfolg „Arschbombe“)
signal slide_ended(info: Dictionary)   # part, time, dist, dist_5050, dist_bs, switches, press, press_nose, press_tail, bs_share

## Bergung nach Sturz/Seilverlust (2-Mast-Anlage: niemand muss zurück zum Start):
## der Operator bringt die Handle auf die Höhe des Fahrers, der schwimmt hin und greift sie.
static var SINK_SPEED := 1.0          # so langsam ohne Seil -> man sinkt ins Wasser
const SETTLE_TIME := 1.5         # so lange nach dem Sturz treibt man, bevor man schwimmen kann
const SWIM_LOOKAHEAD := 2.5      # m: so weit voraus auf dem Weg peilt der Schwimmer an (runde Bögen)
const SWIM_TURN := 1.2           # rad/s: so schnell dreht die Schwimmrichtung
const SWIM_MARGIN := 2.0         # m Abstand beim Schwimmen um Features herum
const SKIP_SLACK := 0.3           # m Durchhang nach Strg (sofort weiter): Seil spannt kurz nach dem Anfahren
static var SWIM_SPEED := 1.6          # Schwimmen mit Brett an den Füßen (m/s; nur Tempo, Kraul-Takt bleibt)
const GRAB_DIST := 1.0
const AUTO_TURN_START := 20.0     # Autopilot beginnt die Wende so weit vor dem Wendepunkt

## Einsinken: Das Brett trägt nur mit Tempo oder Seilzug. Hängt das Seil durch und wird man
## langsam (z. B. eine Wende ohne Druck), steigt der Sinkpegel; ist er voll, ist man abgesoffen
## und liegt im Wasser wie beim Wasserstart (keine Punkte für die Wende).
static var SINK_DEPTH := 0.45         # so tief sinkt man (m) kurz vor dem Absaufen
static var SINK_HOLD_SPEED := 5.5     # ohne Seilzug trägt erst so viel Tempo das Brett ganz (20 km/h)
static var SINK_HOLD_PULL := 110.0    # ab diesem Seilzug (N) trägt das Seil allein
static var SINK_RATE := 0.9           # Pegel pro Sekunde ohne Tempo und ohne Zug (ganz absaufen: gut 1 s)
static var SINK_RECOVER := 1.0        # nur echter Seilzug holt einen wieder hoch
var sink_level := 0.0            # 0 = gleitet, 1 = abgesoffen
var _sink_vis := 0.0

const UPS_TIME := 0.45
## Gegen ein Feature gefahren: bis zu diesem Tempo in die Wand hinein (m/s, Anteil senkrecht zur
## getroffenen Seite) fängt man sich ab, darüber Sturz. Flach streifend geht also auch volle Fahrt.
static var BUMP_SAVE_SPEED := 2.5
static var BUMP_BOUNCE := 0.3         # so viel vom Tempo in die Wand federt zurück
static var BUMP_LOSS := 0.15          # Tempoverlust entlang der Wand beim Abfangen
static var BUMP_WOBBLE := 0.7         # s Wackeln/Ausgleichen nach dem Abfangen
const BUMP_MIN := 0.3                 # darunter (m/s in die Wand) nur entlangschrammen, kein Wackler/Sound
var _bump := 0.0                      # Restzeit des Wacklers
var _bump_amt := 0.0                  # Stärke 0..1
var _bump_side := 0.0                 # +1: Wand rechts (lehnt nach links weg), −1: Wand links
var _ups := 0.0                  # Restzeit des "Ups"-Wacklers
static var AIR_KNEES := 1.5           # Sprung: am höchsten Punkt so tief in den Knien, zur Landung wieder gestreckt
static var LAND_TIME := 0.4           # Landung abfedern: so lange in die Knie und wieder hoch
var _absorb := 0.0               # Restzeit des Abfederns
var _absorb_amt := 0.0           # wie tief (nach Fallgeschwindigkeit)
var _launch_kind := ""           # Absprung von: water, kicker, safety, feature (für den Namen)
var _ground_kind := "water"      # zuletzt befahrene Fläche (wie _launch_kind)

enum Mode { WATER, AIR, CRASHED }

const MASS := 80.0
var spray_strength := 0.0            # zuletzt berechnete Stärke (Anzeige im Debug-Overlay)
const GRAVITY := 9.81
const ROPE_LENGTH := 16.0       # Zugseil Griff bis Carrier (Standard)
static var ROPE_STIFFNESS := 2600.0
static var ROPE_DAMPING := 250.0
const HANDLE_HEIGHT := 1.0
const BRIDLE_LEN := 0.3          # Dreieck am Griff: Leinen laufen nach 30 cm zum Seil zusammen
const BRIDLE_HALF := 0.19        # Leinen sitzen an den Griff-Enden (halbe Griffbreite)
const BRIDLE_SEGS := 6           # Glieder je Leine (zum Durchhängen)
const ROPE_COLOR := Color(1.0, 0.85, 0.1)   # gelbe Zugleine
static var CRASH_TENSION := 5400.0
static var AIR_MAX_TENSION := 1400.0      # in der Luft federn die Arme den Seilzug ab

static var DRAG_QUAD := 2.4          # Längswiderstand (gleitend) – klein, damit man in der Wende durchgleitet
static var DRAG_LIN := 6.0
static var PLOW_DRAG := 260.0        # Zusatzwiderstand, solange das Brett noch nicht gleitet
static var PLANE_SPEED := 2.3
static var GRIP_QUAD := 160.0        # Querwiderstand der Kante
static var GRIP_LIN := 180.0
static var TURN_RATE := 1.7
static var SPIN_RATE := 7.5
static var QUICK_SPIN_RATE := 12.0    # rad/s: Gamepad L1/R1 in der Luft, halbe Drehung am Stück (ca. 0,26 s)
static var AIR_ASSIST := 5.0         # Brett dreht in der Luft langsam zur Flugrichtung
const AIR_ASSIST_SLIDER := 8.0  # m: liegt ein Slider so weit voraus auf dem Flugweg, dreht nichts zurück
static var POP_BASE := 2.46
static var SLIDE_FRICTION := 0.1     # Reibung Brett auf Feature-Oberfläche
# Punkte: Slides sind mehr wert als Drehungen, Kombinationen am meisten (Kombination nur auf Features, siehe _tick_combo)
static var SLIDE_BASE := 150.0
static var SLIDE_PER_S := 150.0
static var BOARDSLIDE_BONUS := 100.0
const SLIDE_FACTOR := {"rail": 1.5, "pipe": 1.5, "transition": 1.3, "block": 1.0}
static var AIR_PER_S := 50.0
const SPIN_PER_180 := 50
static var POP_LOAD := 2.8
static var POP_ROPE := 0.8           # Ollie: Anteil aus dem Seilzug (der steigt mit dem Tempo) – klein, damit der Ollie kaum mit dem Tempo wächst
static var POP_SCALE := 0.93         # Sprunghöhe insgesamt (Ollie): Verhältnis Tempo/Höhe
static var POP_ON_RAMP := 0.35       # Absprung an der Rampe: Anteil des schwächeren Schubs
# Schrägen (Kicker, Wedge, Safety, Bump): ohne Sprung wirft die Kante proportional – Tempo × Steigung × RAMP_LAUNCH.
# Die Steigung wird über LIP_SPAN (ca. Brettlänge) vor der Kante gemittelt: kurze steile Safetys werfen so nicht übermäßig.
# Mit Sprung auf der Schräge addieren sich die Höhen: Wurfhöhe (anteilig, wie weit oben man abspringt) + POP_ON_KICK × Sprunghöhe.
static var LIP_SPAN := 2.0           # m: über diese Länge vor der Kante wird die Steigung gemittelt
static var POP_ON_KICK := 1.0        # Anteil der Sprunghöhe (Ollie mit Ladung + Tempo), der auf der Schräge zur Wurfhöhe dazukommt
static var KICK_MAX_VY := 8.0        # m/s Obergrenze des Wurfs von der Kante (ohne Sprung)
static var RAMP_LAUNCH := 1.1        # Abwurf von der Kante = Tempo × Steigung × RAMP_LAUNCH
static var LIFT_TOL := 1.5           # m/s: so viel schneller als die Fläche steigen, dann hebt man ab (Kante, Ende einer Schräge)
static var KICK_POP_SPEED := 8.33    # m/s (30 km/h): darüber wächst der Sprunganteil auf der Schräge mit dem Tempo
# Raley: wer beim Absprung viel Seilzug hat (hart gegen den Zug angeschnitten), schwingt mit gestrecktem
# Körper um den Griff nach hinten oben – Brett höher als der Kopf, Brust zum Wasser. Weniger Zug = Ollie.
static var RALEY_TENSION := 3358.0   # N Mindest-Seilzug beim Absprung (Marke RALEY in der Seilzug-Anzeige)
static var RALEY_LOAD := 0.8         # nur mit (fast) voll aufgeladenem Sprung (Leertaste lange halten)
static var RALEY_ROPE := 0.6         # m/s Steiggeschwindigkeit je 1000 N Seilzug über RALEY_TENSION
static var RALEY_PER_SPEED := 0.2    # m/s Steiggeschwindigkeit je m/s Fahrtempo (addiert)
static var RALEY_MAX_VY := 8.5       # m/s Obergrenze beim Raley-Absprung
static var RALEY_MAX := 2.8          # rad: so weit schwingen Beine und Brett um den Griff (≈160°, Brett über dem Kopf)
const RALEY_TORSO := 0.55       # Anteil davon für Becken/Oberkörper – der Rest wird Hohlkreuz
static var RALEY_POINTS := 150
# Inverts = alle Tricks aus dem Raley-Absprung. Ohne Taste: Raley; ↑ = S-Bend (eine Drehung um die
# Achse Handle -> Brett, Haltung aus SBendPose), ↓ = Backroll (Mocap-Clip ab dem Absprung, ohne Raley-Schwung; anders
# als die Backroll vom Kicker/Ollie). Wählbar nur ganz am Anfang; Drehen erst, wenn der Invert fast fertig ist.
const INVERT_PICK := 0.2            # bis zu diesem Anteil der Flugzeit lässt sich S-Bend/Backroll wählen
# S-Bend: nur für die Freigabe von ←/→ (Zeitplan der Drehung, unabhängig von der sichtbaren Haltung aus SBendPose)
const SBEND_FROM := 0.22            # Drehung um die Achse Handle -> Brett von ... (Anteil der Flugzeit)
const SBEND_TO := 0.72              # ... bis
static var SBEND_CUT := 0.62          # S-Bend: ab hier (Drehung um die Handle ca. 90 % fertig) bricht ←/→ ab, der Rest läuft beim Zurückschwingen
static var INVERT_SPIN_BACK := 0.7   # Invert-Backroll: drehen (←/→) ab diesem Anteil des Clips (kurz vor Ende der Rolle)
static var INVERT_SPIN_RALEY := 0.75  # Raley/S-Bend: drehen (180/360) erst, wenn der Körper halb zur Landung zurückgeschwungen ist (Anteil der Flugzeit)
# Invert-Backroll aus der Rokoko-Aufnahme (tools/retarget_mocap.py, blender/raley_backroll_mocap.fbx ab Sekunde 1):
# läuft immer gleich schnell, unabhängig von der Sprunghöhe – ist er vor der Landung durch, bleibt Zeit zum Drehen (←/→)
const BACKROLL_CLIP := "res://assets/poses/raley_backroll.json"
static var IBACK_SPEED := 2.0         # Abspieltempo des Backroll-Clips (1 = wie aufgenommen; am Boden war die Bewegung langsamer)
static var IBACK_FAST := 2.0          # erste Hälfte des Clips (rausreißen, hoch bis kopfüber) so viel schneller – geht am schnellsten
static var IBACK_LAND_OK := 0.93      # Landung erst ab diesem Anteil des Clips (Bild ca. 124 von 23–130; sonst noch in der Rolle = Sturz)
const SBEND_BLEND := 0.16           # s: S-Bend-Haltung ein-/ausblenden
static var SBEND_SWING := 1.0        # × Schwung des S-Bends (1 = wie Vorlage: Körper bis 126°, Brett über dem Kopf)
static var SBEND_HANDLE := 1.25      # m: Höhe der Handle über dem Fahrerpunkt, solange der Körper daran schwingt
const IBACK_BLEND := 0.15           # s: Clip ein-/ausblenden
# ←/→ nach der Streckung bricht den Raley-Schwung ab: der Körper schwingt schnell zurück, gedreht wird erst aufrecht
static var RALEY_STRETCH := 0.35     # ab diesem Anteil der Flugzeit ist der Körper gestreckt (Schwung ganz oben)
static var RALEY_CUT_RATE := 14.0    # so schnell schwingt der abgebrochene Raley zurück (1/s)
static var RALEY_SPIN_ANG := 0.7     # rad: unter diesem Schwungwinkel ist man aufrecht genug zum Drehen
static var INVERT_POINTS := 300
# ↑/↓ in der Luft: Frontroll/Backroll um die Brettlängsachse; auf dem Slider: Nose-/Tailpress
static var FLIP_RATE := 6.5          # rad/s Überschlag
static var FLIP_LAND_TOL := 0.7      # rad: so schief darf man nach einem Überschlag landen
const FLIP_PRESS_MAX := 1.2    # rad: so weit angefangene Rolle wird vor einem Slider noch zum Press (zurückgenommen)
# Press vormerken: führt der Flug auf einen Slider und reicht die restliche Flugzeit nicht mehr für die Rolle,
# heißt ↑/↓ in der Luft „gleich pressen“ (keine Rolle, Landung direkt im Press)
static var PREPRESS_MARGIN := 1.0    # × Zeit für den Rest der Rolle: darunter wird gepresst statt gerollt
static var PREPRESS_TILT := 0.5      # so weit kippt das Brett schon in der Luft (Anteil vom Press)
const PREPRESS_LOOK := 2.5     # s: so weit wird die Flugbahn vorausgerechnet
const PREPRESS_DT := 0.02      # s: Schrittweite der Vorausberechnung
const PREPRESS_EVERY := 0.1    # s: so oft wird neu gerechnet, solange ↑/↓ gehalten wird
static var FLIP_POINTS := 300
static var PRESS_ANG := 0.45         # rad: Brett beim Press gekippt (Fotos: ca. 25°, anderes Ende deutlich in der Luft)
## Körperhaltung beim Press kommt aus Blender (blender/nosepress.blend -> tools/export_pose.py)
static var PRESS_BEND := 0.75       # Durchbiegung beim Press auf dem Slider: so viel der Kippung nimmt die Flex-Zone am gedrückten Ende auf (0 = starr, 1 = Ende ganz flach)
const PRESS_POSE := "res://assets/poses/nosepress.json"
## Diese Knochen übernimmt die Blender-Pose (Becken, Rücken, Kopf, Arme); Beine bleiben per IK in
## den Bindungen, Hände/Finger halten weiter die Faust.
const POSE_BONES := ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head",
	"clavicle_l", "upperarm_l", "lowerarm_l", "clavicle_r", "upperarm_r", "lowerarm_r"]
static var _pose_cache := {}
static var PRESS_BONUS := 100.0
static var CATCH_SMOOTH := 0.2        # s: Fang: die Figur gleitet mindestens so lange sichtbar auf den Slider (größer = weicher; sonst so lange wie der Fall bis zur Oberkante) – der Slide läuft schon
static var CATCH_GLIDE := 5.0         # m/s höchstens seitlich in die Slide-Linie gleiten
static var CATCH_RISE := 3.0          # m/s höchstens nach oben auf die Oberkante gleiten
# Rail to Rail: auf dem Slider beim Laden ←/→ = seitlich abspringen (Hop) statt umspringen
static var HOP_SPEED := 1.2           # m/s seitlich, wenn auf der Seite kein Nachbar-Slider steht
static var HOP_MAX := 3.5             # m/s höchstens (Hop-Hilfe zielt auf die Linie des Nachbarn)
static var HOP_RANGE := 2.8           # m: so weit (Achse zu Achse) sucht der Hop einen Nachbar-Slider
static var HOP_LEAN := 0.55           # rad: so weit lehnt sich der Fahrer im Hop zur Seite (zur Landung wieder aufrecht)
static var HOP_LEAN_LOAD := 0.2       # rad: beim Laden auf dem Slider schon zur gewählten Seite
static var TRANSFER_BONUS := 100.0    # Punkte für den Slide nach einem Transfer (Slider -> Slider)
static var DRIFT_DRAG := 0.7          # Wasserwiderstand im Drift (Anteil): Brett liegt flach, leicht schneller
static var DRIFT_ROPE_GIVE := 6.0     # 1/s: so schnell fängt das Seil im Drift die Bewegung vom Carrier weg ab (kleiner = weicher)
static var DRIFT_ROPE_SETTLE := 0.0   # m/s: so schnell schrumpft im Drift der Karussell-Radius zurück auf die Seillänge (0 = nie aktiv reinziehen)
static var DRIFT_SPIN := 1.2          # im Drift dreht das flache Brett so viel schneller (Anteil; 5 + 5 360er zwischen den roten Bojen)
# Drift-Press: im Drift auf dem Wasser ↑ = Nosepress, ↓ = Tailpress (Brett kippt weit um das Ende,
# Oberkörper legt sich nach hinten, die freie Hand streift das Wasser – nach Fotoserie)
static var DPRESS_NOSE_ON := false   # TEMP: Drift-Nosepress abgeschaltet (Nutzerwunsch), nur Tailpress
static var DPRESS_SPEED := 12.0        # m/s: ab diesem Tempo kommt man im Drift-Press in den Sweet Spot (voller Winkel); darunter nur bis zu seinem Anfang (×3,6 = km/h)
static var DPRESS_SPEED_BAND := 1.0   # m/s: Übergang unter DPRESS_SPEED, in dem der erlaubte Winkel bis zur Grenze aufgeht
static var DPRESS_ANG := 0.85         # rad: so steil steht das Brett im vollen Drift-Press (Fotos: ca. 50°)
static var DPRESS_RISE := 2.5         # 1/s: so schnell baut sich der Drift-Press auf (Bewegung, kein Ruck)
static var DPRESS_END := 0.68         # m: Drehpunkt am Brett-Ende (Brett 1,49 m)
static var DPRESS_DIR_RATE := 10.0     # 1/s: so schnell folgt der Bezug (Fahrtrichtung) des Drift-Winkels – kleiner = ruhiger
static var DPRESS_CRASH_MIN := 3.0     # m/s: langsamer reißt es einen im Drift-Press nicht mehr um (Seil dreht einen am Ende der Wende herum)
static var DPRESS_NOSE_REF := PI * 0.5   # Nosepress: Bezug so weit (rad) gegen die Fahrtrichtung versetzt (+90° = Nose nach links; -PI/2 = rechts)
static var DPRESS_SWEET := 0.8     # Sweet Spot: die letzten so viel vor DPRESS_FALL_ANG (fest, nicht mit dem Tempo) bremst der Drift-Press nicht
static var DPRESS_DRAG := 2.56         # zusätzlicher Wasserwiderstand im vollen Drift-Press (Anteil): man verliert Tempo
static var DPRESS_TURN := 0.5         # im Drift-Press dreht das Brett so viel langsamer (Anteil) – zum feinen Justieren
static var DPRESS_FALL_ANG := 1.501   # rad (86°): Brett im Drift-Press weiter als so quer zur Fahrtrichtung (Drift-Winkel): Sturz
const SNAP_5050 := deg_to_rad(45.0)   # Einrasten in die nächste Stellung: bis hier 50-50, darüber Boardslide
static var SNAP_RATE := 9.0           # rad/s: so schnell dreht das Brett in die eingerastete Stellung
static var SWITCH_BONUS := 80.0       # Punkte je Wechsel Boardslide <-> 50-50 auf dem Slider
static var SLIDE_TURN := 4.5         # rad/s: so schnell dreht das Brett auf dem Slider
const LOCK_ANGLE := deg_to_rad(35.0)   # bis zu diesem Winkel zur Feature-Achse bleibt man eingeloggt
static var LOCK_RATE := 8.0          # 1/s: seitliches Wegrutschen wird so schnell abgebaut
static var LOCK_PULL := 4.0          # 1/s: Zug zur Slide-Spur
const BOARD_Y := 0.012          # Unterkante Brettmitte über der Fahrerposition
const ARM_REACH := 0.88         # Griff höchstens so weit weg (Anteil der Armlänge) – Arme leicht gebeugt
## Einhändig fahren (nur Optik): locker gefahren hält nur die Führhand die Handle – immer die in Fahrtrichtung vordere, heelside wie
## toeside (Regular links, Goofy rechts, switch umgekehrt). Beidhändig wird es ab ONE_PULL Seilzug; der Winkel Fahrtrichtung–Seil ist die Vorwarnung (er steigt vor dem Seilzug).
static var ONE_ON := true
static var ONE_PULL := 1200.0       # N: ab hier greift die zweite Hand zu (locker 200–350 N, Kanten ab 800, hart 1400–1700; Nutzer: lieber spät)
static var ONE_ANGLE := 60.0        # Grad: ab hier auch (locker 12–20°, Kanten ab ca. 45°)
const ONE_KEEP := 0.7               # erst unter diesem Anteil beider Schwellen lässt sie wieder los ...
const ONE_DELAY := 0.6              # ... und erst nach so vielen s Ruhe
const ONE_GRAB := 0.48              # s bis die zweite Hand am Griff und geschlossen ist
const TOE_GRIP := Vector3(0.56, -0.13, 0.04)   # toeside gekantet: Griff ab Becken – zum vorderen Brettende, zur Zehenkante, hoch (m)
const TWIST_RATE := 9.0           # rad/s: so schnell dreht der Oberkörper auf dem Wasser höchstens zum Seil
const TOE_LEAN := 0.85             # rad: weiter lehnt man sich toeside nicht hinaus, egal wie stark das Seil zieht
const TOE_LEGS := 0.84              # m: Becken dabei so weit über die Kante hinaus (größer = Beine gestreckter)
const TOE_KNEES := 0.8             # Knieabstand dabei im Verhältnis zu den Füßen
const TOE_EDGE := 0.75             # so weit kippt das Brett dabei mit dem Körper auf die Zehenkante (1 = genauso weit)
static var TOE_HIP := 45.0         # Grad: so weit dreht das Becken dabei höchstens mit zum Seil, den Rest macht die Wirbelsäule
## heelside gekantet (nach Foto): alles wächst stufenlos mit der Neigung bis HEEL_FULL
const HEEL_FULL := 1.0             # rad: ab dieser Neigung volle Haltung
const HEEL_LEAN := 1.35            # rad: weiter lehnt man sich nicht hinaus (sonst läge der Po im Wasser)
static var HEEL_EDGE := 0.95       # so weit stellt sich das Brett mit dem Körper auf die Fersenkante (1 = genauso weit)
## Sprung geladen (Raley, nach Video): man setzt sich wie auf einen Stuhl, Oberkörper fast senkrecht, Knie nach oben, Handle nah vor der Brust;
## beim Auslösen steht man explosiv auf, danach erst schwingt das Brett nach hinten
static var HEEL_FRONT := 135.0     # Grad: Kniewinkel vorne im Sitzen (180 = ganz gestreckt)
static var HEEL_REAR := 95.0       # Grad: hinten bleibt das Knie stärker gebeugt
static var HEEL_POP_FRONT := 165.0 # Grad: vorne nach dem Aufstehen
static var HEEL_POP_REAR := 158.0  # Grad: hinten nach dem Aufstehen
## Lösen beim Raley (nur Optik, nach Video, Haltung in ReleasePose): beim Absprung tritt man das Brett blitzschnell unter sich durch nach außen
## (weg vom Seil) und fliegt dabei schon hoch. Bewusst kurz (Nutzer): 0,5 s auf dem Wasser fühlten sich im Spiel träge an
static var REL_HOLD := 0.2         # s: bis das Brett außen ist; danach Übergang in den Raley-Schwung
static var REL_WATER := 0.06       # s: so lange bleibt die Kante dabei noch im Wasser
static var REL_UP := 0.4           # s: so lange gleitet die Hüfte vom Sitzen auf die Flugbahn der Physik
const REL_KNEE := 168.0            # Grad: weiter streckt sich dabei kein Knie
const HEEL_POP := 0.13             # Anteil der Flugzeit, bis man steht (ca. 0,2 s)
static var HEEL_SIT := 0.12        # Oberkörper lehnt im Sitzen nur noch diesen Anteil mit
static var HEEL_GRIP := Vector2(0.37, 0.12)      # m: Handle dabei vor der Schultermitte Richtung Seil / darunter
static var HEEL_TORSO := 0.6       # Oberkörper lehnt nur diesen Anteil mit, er bleibt aufrechter als die Beine
const TOE_ROUND := 225.0          # Grad (180 = Seil genau hinter dem Rücken): darüber wechselt der Griff zur anderen Hüfte
const TOE_BAR_TILT := 0.7          # rad: so weit kippt die Stange dabei höchstens (vorderes Ende hoch)
const TOE_ARM := 0.42              # m: so weit bleibt der Griff dabei mindestens von der vorderen Schulter weg
const HAND_NEAR := 0.07            # m: so nah an der Stange beginnt die Hand zuzugreifen
const HAND_TOUCH := 0.02           # m: Hand liegt auf der Stange, jetzt schließen
const HAND_SNAP := 0.045           # s: so schnell schließt die Hand bei der Berührung bzw. öffnet sie, bevor sie weggeht
const HAND_READY := 0.1            # s: so schnell macht sich die Hand auf dem Weg zur Übergabe bereit
const HAND_FREE := 0.7             # Fingerstellung, ab der die Hand von der Stange weg darf (1 = zu)
const BACK_RATE := 11.0            # rad/s: so schnell kommt die losgelassene Hand hinter dem Rücken auf ihre Seite zurück
const HAND_FIRM := 0.97            # … und ab der sie allein hält: vorher lässt die andere nicht los
const HAND_GAP := 0.045            # m: weiter weg = losgelassen ...
const HAND_OFF := 0.04             # s: ... wenn es so lange anhält
const ONE_WRIST_RATE := 14.0        # rad/s, so schnell dreht die freie Hand dabei höchstens
const ONE_TOUCH := 0.21             # Anteil davon, in dem die Hand schon/noch auf der Stange liegt und die Finger schließen/öffnen
const ONE_ABOVE := 0.36             # m: Weg zum Griff kommt von so weit oben (Handrücken-Seite) ...
const ONE_INSIDE := 0.16            # m: ... und so weit von innen (Körperseite)
const HANDLE_SPEED := 9.0           # m/s: schneller wandert der Griff auf dem Wasser nie um den Körper (sprang beim Drehen im Drift von vorne zur Seite)
const ONE_HAND_SPEED := 6.5         # m/s: schneller bewegt sich die Hand dabei nie
const ONE_LOOSE := 0.55             # s bis sie wieder locker hängt
const DRIFT_PASS_GAP := 0.09      # m: Drehen im Drift, so weit neben Hüfte und Rücken liegt der Griff (Hand passt dazwischen)
const PRESS_POSE_RATE := 10.0      # 1/s: so schnell geht der Körper in den Press im Boardslide und heraus
const PRESS_ARM_RATE := 11.0       # rad/s: dasselbe für den FS Nose-/Tailpress auf dem Slider
const DRIFT_ARM_RATE := 24.0       # rad/s: schneller dreht dabei kein Armgelenk
const DRIFT_CALM := 0.4           # s: so lange gilt das nach dem Drift noch
const DRIFT_PASS_UP := 0.1         # m über dem Becken (im Kreuz)
# Ablauf beim Drehen im Drift: kurz in die Knie, dann gerade und senkrecht, bei der Übergabe nur der Oberkörper vor, am Ende normal stehen
static var DRIFT_DIP := 0.12       # m: so tief geht das Becken zum Schwungholen
static var DRIFT_TALL := 0.04      # m: so viel höher als im normalen Stand streckt man sich danach
static var DRIFT_BOW := 0.65       # rad: Oberkörper nach vorne, solange die Handle hinter dem Rücken ist
const HPASS_RATE := 16.0        # Handle Pass: so schnell (1/s) bewegt sich eine Hand zum Griff bzw. von ihm weg
# Drehen in der Luft: umgegriffen wird nur, wenn der Arm nicht weiter kann. Winkel = Seil gegen die Brust des Oberkörpers, zur Seite der
# haltenden Hand gezählt (0 vor der Brust, 90 neben der eigenen Hüfte, 180 genau hinter dem Rücken, darüber auf der fremden Seite)
const AIR_PASS_FROM := 0.45        # rad: erst ab so viel Drehung nach dem Absprung (kleine Korrekturen bleiben beidhändig)
const AIR_FRONT := 25.0            # Grad: so weit greift eine Hand vor der Brust auf die andere Seite, dann lässt sie los
const AIR_BEHIND := 205.0          # Grad gegen die Fahrtrichtung: wer hier noch weiterdreht und genug Höhe für eine 360 hat, greift hinter dem Rücken um
const AIR_FULL := 300.0            # Grad: so weit muss die Drehung bis zur Landung noch kommen können, sonst bleibt es eine 180 und umgegriffen wird erst nach der Landung
const AIR_WRAP := 218.0            # Grad: so weit reicht der Arm hinter dem Rücken herum; eine 180 landet so und greift erst danach um
const AIR_SOON := 150.0            # Grad: wer hier noch weiterdreht und eine 360 schafft, führt die freie Hand schon hinter den Rücken
const ROLL_ARM := 0.62            # m Schulter -> Handle: so weit streckt sich der Arm in der zweiten Hälfte der Backroll wieder ...
const BACK_ARM_FROM := 3.9        # rad Überschlag: ... ab hier, sichtbar ab ca. 0,70 s nach dem Absprung
static var BACK_HEAD := 50.0       # Backroll: so weit geht der Kopf beim Absprung in den Nacken (Grad)
const BACK_HEAD_IN := 0.2          # s bis dahin ...
const BACK_HEAD_OUT := 0.35        # ... und ab der halben Drehung wieder zurück
const ROLL_LOOSE := 0.4            # ... und danach wieder weg ist
const AIR_REACH := 0.25            # s: einhändig abgesprungen kommt die freie Hand von weiter weg und greift vor der Brust entsprechend früher zu
static var AIR_GRAB := 0.16        # s vor der Landung: bis dahin balanciert die freie Hand locker vor dem Körper, dann geht sie zur Handle hinter dem Rücken
static var BACK_ACROSS := 0.27      # m
static var SLIDE_OPEN := 65.0      # Grad: im FS Boardslide (Rücken voran) dreht sich der Oberkörper so weit zum Seil auf, die vordere Hand hält neben der Hüfte
const SLIDE_HIP := 0.35            # davon macht das Becken so viel mit
static var SLIDE_KNEES := 0.05     # m: so viel tiefer steht man auf dem Slider in den Knien
static var SLIDE_LEAN := 6.0       # Grad: im Boardslide lehnt sich der Oberkörper gegen den Seilzug
static var SLIDE_SWING := 8.0      # Grad: so weit wippt der freie Arm auf dem Slider zum Ausbalancieren
static var SLIDE_SWING_RATE := 5.2 # rad/s: Takt dabei (5,2 = einmal auf und ab in 1,2 s)
const SLIDE_FRONT := Vector2(0.4, 0.27)      # m: Umgreifen vor der Brust (Slider), Handle so weit vor der Wirbelsäule und so hoch über dem Becken
const SLIDE_REACH := 0.55          # Tempo der übernehmenden Hand beim Umgreifen auf dem Slider (Anteil von HPASS_RATE)
const SLIDE_LOOSE := 0.3           # s, bis die zweite Hand auf dem Slider losgelassen hat (beidhändig angefahren)
const AIR_LAG := 0.45              # rad: dabei bleibt der Oberkörper so weit zum Seil zurück, nach dem Umgreifen läuft er vor
const AIR_ROLL_SPIN := 1.2         # rad: im Überschlag zwingt erst so viel Drehung zum Umgreifen, sonst bleiben beide Hände dran
const GLIDE_KINK := 0.006          # m je Bild: so stark darf sich der Weg der Handle von Bild zu Bild ändern, mehr gleitet nach
const GLIDE_RATE := 14.0           # 1/s: so schnell ist der Rest ausgeglichen
const AIR_WAIT := 0.4              # Anteil der Vorlage, solange die Handle nur hinter dem Rücken gehalten wird
const AIR_ONE := 0.7               # s: nach der Landung bleibt die Hand mindestens so lange allein, auch bei mehr Zug
const TORSO_DEPTH := 0.15       # Rumpf als Ellipse um die Wirbelsäule: halbe Tiefe (Brust–Rücken) …
const TORSO_WIDTH := 0.2        # … und halbe Breite; Hände und Griff bleiben außerhalb
const BOARD_HALF := 0.35
# Sprung-Start: auf dem Startsteg ↓ halten = gegen das anfahrende Seil stemmen. Der Seilzug lädt sich
# bis zur maximalen Seilspannung auf (Anteil der Seilzug-Grenze); ist sie erreicht, reißt das Seil
# einen nach vorne vom Steg -> normaler Sprung plus Auflade-Power. Vorher loslassen: ohne Sprung.
# Brett längs zum Seil (50-50) = Nolli, quer = Raley Start (Raley-Schwung).
static var DOCK_BRACE_MAX := 0.9
static var DOCK_YANK_LIFT := 2.6      # m/s zusätzliche Steiggeschwindigkeit bei voller Ladung
const DOCK_YANK_POINTS := 100
# 6-Stair Pool: Bonus für die Tricks am Pool (zur Flugzeit/Drehung dazu bzw. eigener Trick, zählen in der Kombination)
const POOL_DROP_POINTS := 100      # über die Rampe ins Becken
const POOL_GAP_POINTS := 400       # über das ganze Becken (Landung hinter dem Becken)
const STAIR_GAP_POINTS := 200      # aus dem Becken über die Treppe in den See
const STAIR_DRIFT_POINTS := 150    # Treppe im Drift hinunter
const STAIR_CLIMB_POINTS := 250    # Treppe im Drift hinauf ins Becken
const COPING_LINK_POINTS := 150    # vom Beckenrand ohne Absetzen auf den Ausgang
const COPING_LINK_GAP := 1.5       # s: so lange darf man zwischen Rand und Ausgang (Safety) unterwegs sein
const DOCK_QUER := deg_to_rad(45.0)   # Brett mehr als so weit quer zum Seil: Raley Start statt Nolli
static var NOLLI_ANG := 1.05         # rad: Nolli – Brett kippt um die Nose, Tail hoch (Fotos: ca. 60°)
const NOLLI_PELVIS := 0.35      # so viel vom Anheben der Brettmitte macht das Becken mit (Rest: Knie ran)
const RALEY_BAR := deg_to_rad(45.0)   # Raley-Schwung: so weit darf die Handle höchstens schräg zur Schulterlinie stehen
const DOCK_LOOSE_ANG := deg_to_rad(46.0)   # Raley Start: so weit zurückgeschwungen lässt die hintere Hand los ...
const DOCK_LOOSE := 0.28        # ... und hängt nach so vielen s locker
const DOCK_RALEY_PHASE := 0.6   # Raley Start: so lange (Anteil der Flugzeit) bleibt das Brett quer, dann dreht es zur Landung ein

const START_POS := Vector3(1.7, Lake.DOCK_Y, -9.1)   # auf dem Startsteg vor der T2-Hütte

var water: Water
var features: FeatureSet
var cable: CableSystem

var mode := Mode.WATER
var pos := START_POS
var vel := Vector3.ZERO
var yaw := 0.0
var attached := true
var tension := 0.0
var tension_smooth := 0.0
var _drift_len := -1.0          # Drift: Radius des Karussells (m), -1 = noch nicht gesetzt
var _tension_prev := 0.0         # Seilzug vor diesem Schritt (Drift: eigene Berechnung)
var rope_dir := Vector3.FORWARD
var autopilot := false
var _settling := false          # settle_pose läuft: nur die Haltung, keine Gischt, kein Stoff
var input_locked := false       # Neustart einer Challenge bis GO: Tasten wirken nicht (sonst lädt oder springt man schon davor)

## Pro Fahrer einstellbar (der NPC auf T1 bekommt eigene Werte, vor add_child setzen)
var start_pos := START_POS
var rope_length := ROPE_LENGTH  # einstellbar (Startseite, Einstellungen)
var crash_tension := CRASH_TENSION   # Seilzug-Grenze (Einstellungen)
var assist_lock := true         # Hilfe: auf dem Slider einloggen
var assist_flip := true         # Hilfe: Überschlag dreht losgelassen von selbst zu Ende
var trick_bonus := 1.0          # Profi-Bonus (Hilfen aus)
var goofy := false              # Stance: Goofy = rechter Fuß vorne
var start_yaw := 0.0
var dock_rect := Rect2(Lake.DOCK_MIN, Lake.DOCK_MAX - Lake.DOCK_MIN)
var dock_run := 0.0          # Sprung-Start: so weit (m) schießt man beim Losreißen über die Stegkante hinaus, siehe Lake.DOCK_RUN
var mast_b := Vector3(0.0, 0.0, Lake.MAST_B_Z)
var vest_color := Color(1.0, 0.45, 0.05)   # andere Figuren (NPC): T-Shirt in dieser Farbe
var vest_design := 8            # Westen-Design (RiderLook.VEST_DESIGNS)
## Realistisches Modell (MakeHuman, siehe tools/character). Leer = einfache Klötzchen-Figur.
var model_path := "res://assets/characters/rider.glb"
var shirt_color := Color(0.22, 0.24, 0.28)
var shorts_color := Color(0.15, 0.35, 0.7)
var pants := 0                  # Hose (GameSettings.PANTS, siehe RiderLook)
var top := 0                    # Oberteil (GameSettings.TOPS, RiderLook.TOPS): 0 nur Weste
var _look := RiderLook.new()    # Kleidung anziehen, Stoff-Shader (Fahrtwind, Schwerkraft)
var _cloth_vel := Vector3.ZERO  # Geschwindigkeit im letzten Bild (Beschleunigung für den Stoff)
var _cloth_acc := Vector3.ZERO  # geglättet
var board_design := 0             # Brett aus der BoardLibrary
var boots := 0                    # Bindung (Wakeboard.BOOTS)
var helmet_design := 0            # Helm aus Helmet.DESIGNS
var is_npc := false
## Test/Demo: Autopilot hält diese seitliche Spur (Meter neben dem Seil) und fährt Features direkt an
var auto_lane := NAN
var score := 0
var crash_reason := ""
var _swim_path: Array[Vector2] = []   # Wegpunkte zur Handle (um Features herum)
var _replan_t := 0.0
var _swim_heading := Vector2.ZERO    # aktuelle Schwimmrichtung (dreht allmählich)
var swimming := false            # schwimmt gerade zur Handle
var _crash_t := 0.0
var _getup := 1.0                # Deep-Water-Start: 0 = liegt im Wasser, 1 = steht
var _dw_handle := Vector3.ZERO   # Handle-Lage beim Liegen im Wasser
var _board_xf := Transform3D()   # Brettlage aus der Pose (Figur)
var _swim_from: Array = []       # Haltung beim Übergang ins Schwimmen
var _swim_board_from := Transform3D()
var _swim_blend := 1.0
var _swim_feet_from: Array = []
var _swim_phase := 0.0
var _grab_from: Array = []       # letzte Schwimmhaltung beim Greifen der Handle (weich ins Liegen)
var _grab_board_from := Transform3D()
var _grab_feet_from: Array = []
var _grab_blend := 1.0
var air_time := 0.0

var _steer := 0.0
var slip := 0.0                 # Quergeschwindigkeit des Bretts (m/s) – > 0 = rutscht nach rechts

var _edge := 0.0                # Kante belasten (nur Autopilot/NPC; Spieler: normaler Grip)
var _jump_block := false        # Sprungtaste startete gerade die Anlage -> zählt nicht als Sprung
var test_pitch := 0.0           # Test: ↑/↓ in der Luft bzw. auf dem Slider halten (auch mit Autopilot)
var _pitch_in := 0.0            # ↑ = +1 (Frontroll / Nosepress / schwimmen), ↓ = -1
var _catch_part: FeaturePart     # gleitet gerade in diese Slider-Fangzone
var _cv_off0 := Vector3.ZERO    # Hineingleiten (nur optisch): seitlicher Abstand der Figur zur Linie beim Fang
var _cv_v := Vector3.ZERO       # Hineingleiten: Seitwärtstempo beim Fang
var _cv_dy0 := 0.0              # Hineingleiten: Höhe über (+) / unter (-) der Oberkante beim Fang
var _cv_vy := 0.0               # Hineingleiten: Steig-/Falltempo beim Fang
var _cv_T := 0.2                # Hineingleiten: Dauer
var _cv_t := -1.0               # Hineingleiten: so lange schon (-1 = keins)
var _hop_side := 0.0            # Rail to Rail: beim Laden gewählte Seite (+1 rechts, -1 links in Fahrtrichtung)
var _hop_from: FeaturePart      # seitlich von diesem Slider abgesprungen (seine Fangzone zählt in diesem Flug nicht)
var _hop_dir := Vector3.ZERO    # Rail to Rail: Richtung des Hops (Welt, waagrecht) – der Fahrer lehnt sich dorthin
var _hop_steer_lock := false    # ←/→ vom Hop noch gedrückt: dreht in der Luft erst nach dem Loslassen
var _hop_landed := false        # aus dem Hop direkt auf einem anderen Slider gelandet
var _slide_hop := false         # laufender Slide begann mit einem Transfer
var _xfer_chain := 0            # so viele Slider hängen bis zum laufenden per Transfer aneinander (auch ganz kurze Slides)
var test_hop := 0.0             # Test (--hop=±1): Autopilot springt auf jedem Slider gleich seitlich ab (+1 rechts)
var test_hops := 99             # Test: so viele Hops je Versuch (--hop=±1,N)
var _test_hop_part: FeaturePart
var _test_hop_n := 0
var _on_slider := false         # Brett steht gerade auf einem Slider (Einrasten erledigt)
var _prev_on_feature := false   # im letzten Schritt noch auf dem Feature (Abgang ins Wasser erkennen)
var drifting := false            # Fahrer driftet gerade auf dem Wasser (Spielmodus Driften)
var last_exit_drift := false    # letzter Abgang vom Feature quer mit Drift (Spielmodus „Drift-Abgang“)
var _snap_yaw := 0.0            # Zielstellung des Bretts auf dem Slider
var _steer_armed := true        # ←/→ wieder losgelassen -> nächste Vierteldrehung möglich
var _slide_seq: Array[String] = []   # Stellungen während des Slides (Boardslide / 50-50)
var _bs_time := 0.0             # Zeit im Boardslide
var _slide_dist := 0.0          # gerutschte Meter (gesamt / im Boardslide) – für die Spielmodi
var _bs_dist := 0.0
var _flip := 0.0                # Überschlag im Sprung (rad, + = Frontroll)
var _flip_lock := false         # Sprung-Start: ↓ vom Gegenhalten am Steg noch gedrückt -> erst loslassen
var _prepress := false          # ↑/↓ in der Luft = Press vormerken (Flug endet gleich auf einem Slider)
var _prepress_t := 0.0          # Zeit bis zur nächsten Vorausberechnung
var _popped := false            # Sprung selbst abgesprungen (Ollie) statt vom Kicker
var _tuck := 0.0                # Frontroll: zusammengerollt (Knie zur Brust, Oberkörper vor)
var _press_vis := 0.0           # sichtbarer Press auf dem Slider (+ Nose, - Tail)
var _bend := Vector2(0.0, 1.0)  # Durchbiegung des Bretts beim Press (Wakeboard.set_bend)
var _tail_t := 0.0              # s: so lange liegt das Gewicht schon auf dem Tail (50-50-Tailpress, TailpressPose)
var _press_bs_vis := 0.0        # 1 = Press im Boardslide (Brett seitlich versetzt, Ende über dem Slider)
var dpress_angle := 0.0         # Drift-Press: Drift-Winkel zur Fahrtrichtung, links/rechts gleich (rad, 0 … PI/2)
var _travel_smooth := Vector3.ZERO   # geglättete Fahrtrichtung (Bezug des Drift-Winkels)
var dpress_drag_now := 0.0      # Drift-Press: gerade wirkende Zusatz-Bremse (Anteil, für die Anzeige)
var dpress_allowed := 0.0       # Drift-Press: so weit darf er bei diesem Tempo gerade sein (rad)
var _dpress_vis := 0.0          # Drift-Press relativ zur Fahrt (+ vorderes Ende, - hinteres; ↓ = immer hinten, auch switch)
var _dpress_lead := 1.0         # +1 normal (Nose voraus), -1 switch – beim Press-Beginn festgehalten (_update_travel_smooth)
var test_dpress := INF          # Test: Drift-Press fest auf diesen Wert (--dpress)
var test_dpress_hold := INF     # Test: im Drift-Press den Drift-Winkel automatisch auf diesem Wert halten (rad, --dpress-hold=GRAD)
var _dp_log_t := 0.0
var press_tip := Vector3.ZERO   # Welt: gedrücktes Brett-Ende beim Press (darauf zielt die Kamera)
var press_body := Vector3.ZERO  # Welt: Becken in der Press-Pose (Kamera)
var _press_lead := 1.0          # +1: Nose zeigt in Fahrtrichtung, -1: switch (bleibt im Boardslide stehen)
var _press_nose_t := 0.0
var _press_tail_t := 0.0
var _board_t := 0.0            # s: so lange liegt das Gewicht schon auf Nose bzw. Tail (Boardslide, BoardPressPose)
var _release := 0.0
var _edge_vis := 0.0
var _release_vis := 0.0
var _jump_held := false
var _load := 0.0
var _trig_load := 0.0              # Gamepad R2: tiefster Druck beim Aufladen
var _quick_spin := 0.0             # Gamepad L1/R1: noch zu drehender Rest der halben Drehung (rad)
var last_land_fall := 0.0          # Fallgeschwindigkeit bei der letzten Landung (m/s, Vibration)
var dock_charge := 0.0          # Sprung-Start: aufgeladener Seilzug (0..1), fürs HUD
var _brace := false             # stemmt sich auf dem Steg gegen das Seil (↓)
var _yanked := false            # Seil hat losgerissen: Absprung, sobald die Spannung raus ist
var _yank_t := 0.0
var _yank_kind := ""            # beim Losreißen: "nolli" (Brett längs zum Seil) oder "raley" (quer)
var _yank_fit := 1.0            # wie genau die Stellung war (1 = genau längs bzw. quer)
var _nolli_lead := 1.0          # Nolli: +1 Nose = lokal -Z (Ende Richtung Seil beim Riss), -1 andersherum
var _nolli_vis := 0.0           # sichtbarer Nolli-Kippwinkel des Bretts (rad)
var _jump_start := ""           # aktueller Sprung ist ein Sprung-Start: "nolli" / "raley" (Name, Bonus)
var _spin_accum := 0.0          # rad, um die sich das Brett seit dem Absprung gedreht hat (auch von selbst zur Flugrichtung)
var _turn := 0.0                # rad, die der Fahrer selbst gedreht hat, gegenüber der Flugrichtung: daraus Name und Punkte (180, 360 …)
var _turn_on := false           # er hat in diesem Flug schon selbst gedreht; vorher zählt nichts
var _turn_way := 0.0            # Flugrichtung im letzten Schritt
var _raley := false            # aktueller Sprung ist ein Raley
var _spin_lead := 1.0           # Absprung: +1 wie Regular (linker Fuß führt), -1 wie Goofy (auch Regular switch) – für die Tricknamen
var _raley_toe := false        # von der Zehenkante abgesprungen (Rücken zum Seil): Toeside Raley, eigene Haltung und eigener Name
var _raley_lead := 1.0         # dabei vorausfahrendes Brettende beim Absprung (+1 lokal -Z, -1 switch)
var _toeray_p := 0.0           # Toeside Raley: Stelle in der Bewegungstabelle (Anteil der Flugzeit)
var _toeray_vis := 0.0         # Gewicht dieser Haltung (weich ein/aus)
var _toeray_from: Array = []   # Haltung im letzten Bild vor dem Absprung: von dort blenden die Arme über
var _raley_side := -1.0        # Schwung zur Seite (lokal ±X), weg vom Seil
var _raley_ang := 0.0          # sichtbarer Schwungwinkel
var _raley_chest := Vector3.RIGHT   # Brustrichtung der Figur (Welt)
var _invert := ""              # Invert aus dem Raley: "" (Raley), "sbend", "backroll"
var _raley_cut := false        # Raley-Schwung per ←/→ abgebrochen (schnell zurück, dann drehen)
var _sbend_p := 0.0            # S-Bend: Stelle in der Bewegungstabelle (Anteil der Flugzeit)
var _sbend_vis := 0.0          # Gewicht der S-Bend-Haltung in der Pose (weich ein/aus)
# S-Bend: unsichtbarer Schwung-/Drehwinkel, nur für die Freigabe von ←/→ (Spielmechanik, nicht an die Haltung koppeln)
var _gate_swing := 0.0
var _gate_roll := 0.0
var spin_free := true           # in der Luft: ←/→ dreht gerade (Anzeige im Animations-Katalog)
var cut_free := false           # Invert: ←/→ bricht gerade den Schwung ab, um früher zu drehen (nur Anzeige)
var _iback_t := -1.0              # Invert-Backroll: Zeit im Clip (s, mit IBACK_SPEED), -1 = keiner
var _iback_vis := 0.0             # Gewicht des Clips in der Pose (weich ein/aus)
var _hpass_free := Vector2.ZERO   # Handle Pass: wie weit linke (x) / rechte (y) Hand vom Griff gelöst ist (zeitlich geglättet)
var _one := 0.0                   # einhändig (0 beide Hände … 1 nur die Führhand), linear über die Zeit; Pose mit smoothstep
var _one_hand := 0                # Führhand: 0 links, 1 rechts
var _toe := 0.0                   # toeside gekantet (Seil hinter der vorderen Schulter): Oberkörper weit zum Seil, beide Hände vor der vorderen Hüfte
var _toe_on := 0.0                # dasselbe ohne Rücksicht auf die Hände (auch einhändig): sperrt den Handle Pass
var _toe_end := 1.0               # dabei vorderes Brettende: 1 Nose, -1 Tail (beim Ankanten festgehalten)
var _toe_side := 1.0              # dasselbe weich (-1 … 1)
var _heel := 0.0                  # heelside gekantet (0 … 1, wächst mit der Neigung): Brett aufgestellt
var _heel_push := 0.0             # dabei Sprung gedrückt (0 … 1): statt in die Knie zu gehen, drückt sich das vordere Bein durch
var _rel_on := false              # Raley löst sich noch vom Wasser (nur Optik)
var _rel_mix := 0.0               # Anteil der Haltung beim Lösen (ReleasePose)
var _rel_cut := 0.0               # 1 = Schwung abgebrochen, Haltung beim Lösen schnell weg
var _rel_board := Transform3D()   # Brett ohne diese Haltung
var _rel_low := NAN               # m: so weit ist die Hüfte beim Absprung noch unter der Flugbahn (NAN = noch nicht gemessen)
var _rel_start := Vector3.ZERO    # Ort der Hüfte beim Absprung und ihr Tempo geradeaus
var _rel_go := Vector3.ZERO
var _hip_at := Vector3.ZERO       # Hüfte im letzten Bild (Welt)
var _hip_seat := Vector3.ZERO     # dieselbe auf dem Wasser vom Brett aus (im Fahrer)
var _rel_y := 0.0                 # m: Höhe der Figur über der Physik im letzten Bild
var _rel_from := Vector3.ZERO     # Weg der Figur ohne den Seilruck beim Abheben
var _rel_gap := Vector3.ZERO      # Abstand dieses Wegs zur Physik (waagrecht), letzter und voriger Physik-Schritt
var _rel_gap_prev := Vector3.ZERO
var _heel_hold := 0.0             # hinteres Knie bleibt gebeugt (0 … 1): wie `_heel_push`, beim Raley auch in der Luft bis zum Durchschwingen
var _heel_side := 1.0             # dabei vorderes Brettende: 1 Nose, -1 Tail (weich)
var _toe_wrist: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]   # Handgelenke im letzten Bild (links, rechts)
var _twist_vel := 0.0             # rad/s
var _glide_goal := Vector3.INF     # Handle beim Drehen in der Luft (Skelettraum): gewünschter Platz im letzten Bild …
var _glide_step := Vector3.ZERO    # … sein Weg je Bild …
var _glide_off := Vector3.ZERO     # … und der Abstand, der noch ausgeglichen wird
var _twist_vis := 0.0             # Rumpfdrehung zum Seil, auf dem Wasser zeitlich begrenzt
var _one_wrist := Quaternion.IDENTITY   # Handgelenk der freien Hand im letzten Bild
var _one_wrist_of := 0             # welche Hand das war
var _one_turn := 0.0              # s, in denen es noch begrenzt dreht
var _press_arm: Array[Quaternion] = []      # Arme im letzten Bild, Übergang vom Umgreifen in den FS-Press
var _board_w := 0.0             # 0..1: Haltung im Boardslide-Press (BoardPressPose)
var _board_end := 1.0           # … für dieses gedrückte Ende (Vorzeichen von _press_local)
var _press_calm := 0.0          # s, in denen sie noch begrenzt nachlaufen
var _mid_vis := 0.0             # 0..1: Handle zum Übergeben in der Rückenmitte (FS-Press)
var _press_back := 0.0          # 0 = BS Boardslide (Brust voran), 1 = FS (Rücken voran), geglättet: Haltung und Kippung im Press
var _press_hold := "l"             # Hand, die im Press die Handle hält
var _hand_x := Vector2.ONE         # Finger links/rechts: 0 offen … 1 um den Griff geschlossen
var _hand_shut := Vector2.ONE      # wohin sie gerade gehen (0 öffnen, 1 schließen)
var _hand_gap := Vector2.ZERO      # m, Abstand Handfläche–Stange im letzten Bild
var _hand_off := Vector2.ZERO      # s, seit wann die Hand weg ist
var _handle_was := Vector3.INF    # Griff im letzten Bild (Skelettraum), INF = noch keiner
var _reach_at := Vector3.INF      # freie Hand unterwegs zum/vom Griff: Ort im letzten Bild (Skelettraum), INF = nicht unterwegs
var _head_back := 0.0             # Backroll: Kopf im Nacken 0..1
var _roll_two := false            # Frontroll beidhändig angefahren: beide Hände bleiben bis zum Absprung dran
var _roll_free := 0.0              # Front-/Backroll 0..1: freier Arm geht zur Seite und wippt wie auf dem Slider, klingt nach der Landung aus
var _roll_arm: Array[Quaternion] = []      # Frontroll: Armhaltung beim Loslassen der hinteren Hand ...
var _roll_from := 0.0             # ... und _one in diesem Moment
var _one_air := 0.0               # einhändig in der Luft (Sprung ohne Raley) 0..1: freie Hand balanciert locker vor dem Körper
var _one_was := 0.0                # `_one` im letzten Bild
var _one_calm := 0.0              # s, seit das Seil locker genug für eine Hand ist
var _drift_vis := 0.0             # Drift-Haltung 0..1: Handle Pass eng hinter dem Rücken, Kopf waagrecht
var _drift_turn := 0.0            # 0 rutscht nur … 1 dreht im Drift (zeitlich geglättet)
var _drift_yaw := 0.0
var _spin_ang := 0.0              # rad, seit Beginn der Drehung im Drift gedreht (Vorzeichen = Drehsinn)
var _spin_rise := 0.0             # m, um die das Becken dabei tiefer (−) bzw. höher (+) ist
var _spin_bow := 0.0              # rad, Oberkörper nach vorne
var _pass_arm: Array[Quaternion] = []      # Arme im letzten Bild (Oberarm, Unterarm, Hand links, dann rechts)
var _dpress_arm: Array[Quaternion] = []    # dasselbe nach dem Drift-Press
var _pass_calm := 0.0             # s, in denen die Arme nach dem Drehen im Drift noch begrenzt nachlaufen
var _pass_w := 0.0                # davon für Griff und Arme
var _pass_psi := 0.0              # Seilrichtung zur Brust des Oberkörpers (rad, + = linke Körperseite, ±PI = genau hinten)
var _front_vis := 0.0             # 0..1: Umgreifen auf dem Slider vor der Brust, die Handle bleibt dort, bis die andere Hand fest zugegriffen hat
var _pass_thumb := Vector3.UP     # dahin zeigt der Daumen der haltenden Hand: seitlich nach vorne, im Kreuz nach oben
var _back_phi := Vector2.INF      # losgelassene Hand hinter dem Rücken: Winkel um den Rumpf (0 eigene Seite, -90° Rücken, -180° fremde Seite)
var _hand_go: Array[bool] = [false, false]    # Handle Pass: diese Hand soll loslassen
var _hand_take: Array[bool] = [false, false]  # … diese ist auf dem Weg zur Stange
var _toeray_arm: Array[Quaternion] = []      # Arme im letzten Bild des Toeside Raley
var _air_on := false              # Drehung in der Luft: Handle Pass mit fester haltender Hand
var _air_vis := 0.0               # davon sichtbar 0..1
var _air_spin := 0.0              # rad seit dem Absprung gedreht
var _air_roll := 0.0              # Überschlag ohne Drehung 0..1: beide Hände an der Handle, Oberkörper gerade
var _air_base := 0.0              # rad: so schräg zur Flugrichtung stand das Brett beim Absprung (Raley: fast quer)
var _air_yaw := 0.0
var _air_hold := -1               # haltende Hand: 0 links, 1 rechts, -1 beide (nur vor der Brust)
var _air_to := -1                 # Hand, die hinter dem Rücken gerade zugreift (-1 keine)
var _air_single := false        # einhändig abgesprungen
var _air_ready := false         # freie Hand soll schon hinter den Rücken (360 oder kurz vor der Landung)
var _air_own := 0.0               # rad: Seilwinkel zur Seite der haltenden Hand, läuft über 180 Grad stetig weiter
var _air_psi := 0.0
var _air_rate := 0.0              # rad/s, geglättet
var _air_down := 0.0              # s seit der Landung
var _wave := 0.0                  # freier Arm wippt auf dem Slider 0..1 (_step_balance) …
var _wave_t := 0.0                # … seit so vielen Sekunden
var _slide_vis := 0.0             # auf dem Slider 0..1 (Haltung)
var _one_keep := 0.0              # s, so lange bleibt es nach einer gedrehten Landung einhändig
var _hpass_on := 0.0              # Handle Pass erlaubt (0 bei Raley, Inverts, Wasserstart)
var _hpass_yaw := 0.0             # Körper-Gierwinkel im letzten Bild (Drehtempo für die Vorausschau)
var _hpass_back := 0.0            # Handle hinter dem Rücken (0 vorne/seitlich … 1 Rückenmitte)
var _auto_t := 0.0
var _prev_pos := START_POS
var _prev_yaw := 0.0
var _lean_roll := 0.0
var _lean_pitch := 0.0
var _crouch := 0.0
var _free_handle := Vector3.ZERO
var _rope_dist := 0.0
var _slide_time := 0.0
var _combo := 0                  # Tricks in der laufenden Kombination
var _clock := 0.0                 # s Fahrzeit (für kurze Zeitfenster, z. B. Coping -> Ausgang)
var _ground_feat: FeaturePart     # Teil unter dem Brett (zuletzt auf dem Wasser bzw. Feature)
var _launch_feat: FeaturePart     # Pool: Absprung von diesem Teil (Rampe)
var _launch_pool: FeaturePart     # Pool: Absprung aus dem Wasser dieses Beckens
var _launch_pos := Vector3.ZERO
var _air_top := 0.0               # höchster Punkt des laufenden Sprungs
var _stairs_part: FeaturePart     # Treppe, auf der man gerade driftet
var _stairs_from := ""            # dort draufgekommen: "top" (aus dem Becken) / "bottom" (aus dem See)
var _last_slide := {}             # zuletzt gewerteter Slide: part, dist, t (Coping -> Ausgang)
var _crash_air := false           # Sturz aus der Luft (für die Arschbombe)
var _bombed := false
var _combo_feat := false          # seit dem letzten Wasserkontakt auf einem Feature gewesen (Kombination darf im Drift weiterlaufen)
var _water_seen := 0             # dieser Schritt auf dem Wasser: 0 keiner, 1 auf einem Feature, 2 Wasser im Drift, 3 Wasser, 4 im Pool-Becken
var _via_pool := false           # Kombination lief durchs Pool-Becken: der nächste Trick heißt „Pool Ride to …“
var _slide_part: FeaturePart
var _line: FeaturePart          # Feature, das der Autopilot gerade anfährt
var _line_popped := false
var _line_skip: FeaturePart     # abgebrochenes Feature (nicht sofort wieder anfahren)
var _turn_end := 0.0            # Autopilot-Wende: +1 = am Endmast, -1 = am Ufer, 0 = keine
var _turn_side := 1.0
var _npc_jump_t := 6.0
var _npc_charge := 0.0
var _npc_spin := false

var _board_pivot: Node3D
var _body_pivot: Node3D
var _arm_l: MeshInstance3D
var _arm_r: MeshInstance3D
var _human: Node3D
var _ragdoll: Ragdoll
var _rig: HumanRig
var _helmet: Node3D
var _handle: MeshInstance3D
var _bridle: Array[MeshInstance3D] = []   # Dreieck: Glieder der zwei Leinen (Griff-Enden -> Spitze)
var _rope_mesh: ImmediateMesh
var _rope_mat: StandardMaterial3D
var _spray: CPUParticles3D
var _dspray: CPUParticles3D     # Drift-Press: große Gischt am Brett-Ende im Wasser
var _spray_main: CPUParticles3D # Hauptgischt: von der Kante zur Seilseite, hoch und weit (je nach Kantendruck)
var _sheet: SpraySheet          # Gischt-Vorhang der Hauptgischt (Wasserwand, siehe SpraySheet)
var _trail_ok := false          # Brett liegt auf dem See bzw. im Becken (nicht Steg, nicht Feature): hinterlässt eine Spur (WakeTrail)
var _wall_out := Vector3.ZERO   # dorthin fliegt die Wasserwand gerade (ZERO = keine), für die Spur
var _churn_spray: CPUParticles3D   # Tropfen, wenn das Brett quer durchs Wasser schiebt (Drift, Einsinken)
var _land_spray: CPUParticles3D # Spritzer-Kranz beim Landen im Wasser
var _body_sprays: Array[CPUParticles3D] = []   # Sturz: Körper klatscht ins Wasser
var _body_spray_i := 0
var _skid_spray: CPUParticles3D # Sturz: Körper rutscht schnell durchs Wasser


# ---------------------------------------------------------------- Aufbau

func _ready() -> void:
	var pants := Util.mat(Color(0.15, 0.18, 0.3))
	var vest := Util.mat(vest_color, 0.6)
	var skin := Util.mat(Color(0.9, 0.7, 0.55))
	var black := Util.mat(Color(0.05, 0.05, 0.05))

	_board_pivot = Node3D.new()
	_board_pivot.position = Vector3(0.0, BOARD_Y, 0.0)
	add_child(_board_pivot)
	# Twin-Tip-Board mit Bindungsschuhen (scripts/wakeboard.gd)
	_board_pivot.add_child(BoardLibrary.make(board_design, boots))

	# Fahrer steht seitlich auf dem Brett: Schultern entlang der Brettachse, Brust zeigt nach +X
	_body_pivot = Node3D.new()
	_body_pivot.position = Vector3(0.0, 0.06, 0.0)
	add_child(_body_pivot)
	Util.beam(_body_pivot, Vector3(0.0, 0.05, 0.26), Vector3(0.0, 0.86, 0.09), 0.075, pants)
	Util.beam(_body_pivot, Vector3(0.0, 0.05, -0.26), Vector3(0.0, 0.86, -0.09), 0.075, pants)
	Util.box(_body_pivot, Vector3(0.24, 0.62, 0.38), Vector3(0.0, 1.14, 0.0), vest)
	Util.sphere(_body_pivot, 0.13, Vector3(0.0, 1.6, 0.0), skin)

	_arm_l = Util.beam(self, Vector3.ZERO, Vector3.UP, 0.045, skin)
	_arm_r = Util.beam(self, Vector3.ZERO, Vector3.UP, 0.045, skin)
	_handle = Util.beam(self, Vector3.ZERO, Vector3.UP, 0.017, black)
	for i in BRIDLE_SEGS * 2:
		_bridle.append(Util.beam(self, Vector3.ZERO, Vector3.UP, 0.005, black))
		_bridle[i].top_level = true
	_load_model()
	for n: Node3D in [_arm_l, _arm_r, _handle]:
		n.top_level = true

	_rope_mesh = ImmediateMesh.new()
	_rope_mat = Util.mat(ROPE_COLOR, 1.0, true)
	var rope_mi := MeshInstance3D.new()
	rope_mi.mesh = _rope_mesh
	rope_mi.top_level = true
	rope_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rope_mi)

	# Gischt an der Kante, auf der gefahren wird (Lage/Richtung jedes Frame in _update_spray)
	_spray = CPUParticles3D.new()
	_spray.amount = 160
	_spray.lifetime = 0.9
	_spray.local_coords = false
	_spray.top_level = true
	_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_spray.emission_box_extents = Vector3(0.03, 0.02, 0.35)   # entlang der Kante
	_spray.direction = Vector3(1.0, 0.9, 0.0)
	_spray.spread = 18.0
	_spray.initial_velocity_min = 1.5
	_spray.initial_velocity_max = 3.5
	_spray.gravity = Vector3(0.0, -9.8, 0.0)
	_spray.scale_amount_min = 0.6
	_spray.scale_amount_max = 1.5
	var drop := SphereMesh.new()
	drop.radius = 0.05
	drop.height = 0.1
	drop.radial_segments = 6
	drop.rings = 3
	drop.material = Util.mat(Color(0.95, 0.97, 1.0), 0.3)
	_spray.mesh = drop
	_spray.emitting = false
	add_child(_spray)
	# Drift-Press: das gedrückte Ende pflügt durchs Wasser und wirft einen breiten Fächer auf
	_dspray = CPUParticles3D.new()
	_dspray.amount = 260
	_dspray.lifetime = 0.9
	_dspray.local_coords = false
	_dspray.top_level = true
	_dspray.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_dspray.emission_sphere_radius = 0.18
	_dspray.spread = 38.0
	_dspray.gravity = Vector3(0.0, -9.8, 0.0)
	_dspray.scale_amount_min = 0.8
	_dspray.scale_amount_max = 2.2
	_dspray.mesh = drop
	# Landung im Wasser: Spritzer-Kranz rundum (Stärke je nach Fallgeschwindigkeit, siehe _land_splash)
	_land_spray = CPUParticles3D.new()
	_land_spray.one_shot = true
	_land_spray.emitting = false
	_land_spray.explosiveness = 0.92
	_land_spray.amount = 110
	_land_spray.lifetime = 0.9
	_land_spray.local_coords = false
	_land_spray.top_level = true
	_land_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_land_spray.emission_ring_axis = Vector3.UP
	_land_spray.emission_ring_radius = 0.6
	_land_spray.emission_ring_inner_radius = 0.3
	_land_spray.emission_ring_height = 0.05
	_land_spray.direction = Vector3.UP
	_land_spray.spread = 55.0
	_land_spray.gravity = Vector3(0.0, -9.8, 0.0)
	_land_spray.mesh = drop
	# Sturz: Körper klatscht ins Wasser (zwei Kränze im Wechsel, Arm und Oberkörper kurz nacheinander)
	# und Gischt, solange er schnell durchs Wasser rutscht (siehe _body_splash, _crash_spray)
	for i in 2:
		var bs := _land_spray.duplicate() as CPUParticles3D
		bs.amount = 140
		add_child(bs)
		Spray.register(bs)
		_body_sprays.append(bs)
	_skid_spray = _land_spray.duplicate() as CPUParticles3D
	_skid_spray.one_shot = false
	_skid_spray.explosiveness = 0.0
	_skid_spray.amount = 90
	_skid_spray.lifetime = 0.7
	_skid_spray.emission_ring_radius = 0.35
	_skid_spray.emission_ring_inner_radius = 0.15
	_skid_spray.spread = 30.0
	add_child(_skid_spray)
	Spray.register(_skid_spray)
	add_child(_land_spray)
	Spray.register(_land_spray)
	_dspray.emitting = false
	add_child(_dspray)
	Spray.register(_spray)
	_spray_main = _spray.duplicate() as CPUParticles3D
	_spray_main.amount = 80        # nur noch Tropfen am Rand des Vorhangs
	_spray_main.lifetime = 1.0
	add_child(_spray_main)
	_sheet = SpraySheet.new()
	add_child(_sheet)
	Spray.register(_spray_main)
	Spray.register(_dspray)
	_churn_spray = _dspray.duplicate() as CPUParticles3D
	_churn_spray.amount = 110
	_churn_spray.lifetime = 0.8
	_churn_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_churn_spray.emission_box_extents = Vector3(0.08, 0.02, 0.6)   # über die Brettlänge
	_churn_spray.spread = 42.0
	add_child(_churn_spray)
	Spray.register(_churn_spray)
	_fresh = run_state()


## Was einen Neustart überlebt: Einstellungen, Anlage, Aussehen, Punkte und feste Knoten. **Alles andere** in diesem
## Skript gilt nur für die laufende Fahrt und steht nach reset() wieder auf dem Anfangswert (Variablen mit test_ und
## Verweise auf Knoten bleiben auch). Neue Einstellung = hier eintragen, neuer Fahrzustand = nichts zu tun.
const KEEP := ["start_pos", "start_yaw", "dock_rect", "dock_run", "mast_b", "rope_length", "crash_tension", "assist_lock",
	"assist_flip", "trick_bonus", "goofy", "vest_color", "vest_design", "model_path", "shirt_color", "shorts_color", "pants",
	"top", "board_design", "boots", "helmet_design", "is_npc", "autopilot", "auto_lane", "score", "input_locked",
	"_bridle", "_body_sprays", "_body_spray_i", "_fresh"]
var _fresh := {}                 # Fahrzustand direkt nach dem Aufbau


## Fahrzustand (alle Werte, die nicht in KEEP stehen): Name -> Wert.
func run_state() -> Dictionary:
	var out := {}
	for p: Dictionary in get_property_list():
		var n: String = p["name"]
		if not (int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE) or n in KEEP or n.begins_with("test_"):
			continue
		if int(p["type"]) == TYPE_OBJECT and p["class_name"] != &"FeaturePart":
			continue                     # Knoten, Wasser, Anlage …; Verweise auf Features gehören zur Fahrt
		var v: Variant = get(n)
		out[n] = v.duplicate() if v is Array or v is Dictionary else v
	return out


## Neustart: der ganze Fahrzustand zurück auf Anfang (Haltung, Sprung, Slide, Drift, Kombination, Eingabe …), damit nichts
## vom letzten Versuch weiterläuft oder sichtbar ausklingt. Was bleibt, steht in KEEP.
func reset() -> void:
	for n: String in _fresh:
		var v: Variant = _fresh[n]
		set(n, v.duplicate() if v is Array or v is Dictionary else v)
	pos = start_pos
	_prev_pos = pos
	yaw = start_yaw
	_prev_yaw = start_yaw
	_jump_block = true               # eine noch gehaltene Sprungtaste zählt erst nach dem Loslassen wieder
	# Gischt, Tropfen und Wasserwand sofort weg (nicht erst ausklingen lassen)
	for p: CPUParticles3D in [_spray, _spray_main, _dspray, _land_spray, _skid_spray, _churn_spray] + _body_sprays:
		if p:
			Spray.clear(p)
	if _sheet:
		_sheet.clear()
	if _ragdoll:
		_ragdoll.stop()
	_look.settle()
	_log("—— neuer Start ——")
	restarted.emit()


## Spielmodi: Fahrer mitten in der Fahrt absetzen (auf dem Wasser, gleitend, Seil am Carrier).
func place(p: Vector3, facing: float, velocity: Vector3) -> void:
	reset()
	pos = p
	yaw = facing
	pos.y = _board_surface()         # auf die Welle: unter einem Kamm abgesetzt, warf es ihn gleich hoch
	_prev_pos = pos
	_prev_yaw = facing
	vel = velocity
	_cloth_vel = velocity            # sonst reißt der Stoff im ersten Bild, als würde man aus dem Stand beschleunigt


# ---------------------------------------------------------------- Helfer

## Drift-Press gerade (+ Nose, - Tail; 0 ohne Drift), z. B. für die Challenge.
func drift_press() -> float:
	return _dpress_vis if drifting and mode == Mode.WATER else 0.0


func forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func right() -> Vector3:
	return Vector3(cos(yaw), 0.0, -sin(yaw))


func rope_slack() -> float:
	return maxf(rope_length - _rope_dist, 0.0) if attached else 0.0


## Fährt parallel zum Seil auf einer seitlichen Spur (lokales x der Anlage).
## outward_only: Testspur gilt nur Richtung Endmast, zurück wird ausgewichen.
func _lane_input(lane: float, outward_only: bool) -> void:
	if mode == Mode.AIR:
		_steer = 1.0 if _npc_spin and absf(_spin_accum) < PI * 0.92 else 0.0
		return
	var local := cable.transform.affine_inverse() * pos
	var dir := -signf(cable.local_vz(vel)) if horizontal_speed() > 1.0 else 1.0
	if outward_only and dir < 0.0:
		lane = 0.0   # Rückweg: Richtung Seillinie, an den Features vorbei
	var target := cable.transform * Vector3(lane, 0.0, local.z - dir * 14.0)
	var want := atan2(-(target.x - pos.x), -(target.z - pos.z))
	var diff: float
	if tension_smooth < 30.0 and mode == Mode.WATER and pos.y < 0.15:
		diff = wrapf(atan2(-rope_dir.x, -rope_dir.z) - yaw, -PI, PI)   # Wende: zum Carrier drehen
	else:
		diff = wrapf(_aligned_yaw(want) - yaw, -PI, PI)
	_steer = clampf(-diff * 2.5, -1.0, 1.0)
	_edge = 0.5
	_release = 1.0 if tension_smooth < 30.0 and horizontal_speed() > 3.0 and pos.y < 0.15 else 0.0


## Test (--hop): auf jedem neuen Slider kurz laden und seitlich abspringen (Rail to Rail).
func _test_hop_input(delta: float) -> void:
	if is_sliding() and _slide_part != _test_hop_part and _npc_charge <= 0.0 and _slide_time > 0.1 and _test_hop_n < test_hops:
		_test_hop_part = _slide_part
		_test_hop_n += 1
		_npc_charge = 0.2
	if _npc_charge > 0.0 and is_sliding():
		_npc_charge -= delta
		_hop_side = test_hop


## Wende wie ein guter Fahrer: sobald das Seil locker wird, außen um die weiße Boje
## carven (Tempo halten), dann driftend in die neue Richtung drehen. Gibt true zurück,
## solange die Wende läuft.
func _turn_input(speed: float) -> bool:
	if mode != Mode.WATER or pos.y > 0.15:
		return false
	var local := cable.transform.affine_inverse() * pos
	var s_now := cable.mast_a_z - local.z
	if _turn_end == 0.0:
		# Wende beginnt an der roten Boje: dort rauskanten, solange das Seil noch zieht
		var end := -signf(cable.local_vz(vel))
		var s_red := (cable.mast_a_z - (cable.turn_b_z if end > 0.0 else cable.turn_a_z)) - end * AUTO_TURN_START
		var at_red := (s_now - s_red) * end > -2.0 and (s_now - s_red) * end < 4.0 and cable.dir * -1.0 == end
		if not (at_red or cable.state == CableSystem.State.BRAKE) or speed < 3.0:
			return false
		_turn_end = end
		_turn_side = signf(local.x) if absf(local.x) > 0.5 else 1.0
	elif tension_smooth > 250.0 and cable.state == CableSystem.State.RUN:
		_turn_end = 0.0                                    # Seil zieht wieder: Wende vorbei
		return false
	var turn_z := cable.turn_b_z if _turn_end > 0.0 else cable.turn_a_z
	var s_white := (cable.mast_a_z - turn_z) - _turn_end * TurnBuoys.WHITE_BEFORE
	var target_local: Vector3
	if (s_now - s_white) * _turn_end < 0.0:
		# noch vor der Boje: kräftig nach außen rauskanten (Tempo aufbauen), weit an ihr vorbei
		target_local = Vector3(_turn_side * (TurnBuoys.WHITE_SIDE + 4.0), 0.0, cable.mast_a_z - s_white)
		if features and _feature_ahead():
			target_local.x = 0.0    # Feature im Weg (z. B. T1 nahe der Wende): nicht rauskanten
	else:
		# hinter der Boje: zurück in die neue Fahrtrichtung, Richtung Seillinie
		target_local = Vector3(_turn_side * 2.0, 0.0, cable.mast_a_z - (s_now - _turn_end * 15.0))
	var target := cable.transform * target_local
	var want := atan2(-(target.x - pos.x), -(target.z - pos.z))
	# Solange der Carrier noch nicht zurückzieht: quer zum Seil um ihn herum schwingen
	# (Pendel) statt gegen den Zug zu fahren – so bleibt das Tempo erhalten.
	var carrier_back := cable.v * _turn_end < -1.0
	if (s_now - s_white) * _turn_end >= 0.0 and not carrier_back and tension_smooth > 30.0:
		var rope_yaw := atan2(-rope_dir.x, -rope_dir.z)
		var vel_yaw := atan2(-vel.x, -vel.z)
		var t1 := rope_yaw + PI * 0.5
		var t2 := rope_yaw - PI * 0.5
		want = t1 if absf(wrapf(t1 - vel_yaw, -PI, PI)) < absf(wrapf(t2 - vel_yaw, -PI, PI)) else t2
	# Seil gespannt halten (sonst säuft man ab): solange der Carrier bremst oder steht, um ihn
	# herum pendeln – hängt das Seil durch, nach außen weg vom Carrier, bis es wieder zieht.
	var pendulum := not carrier_back and cable.state != CableSystem.State.RUN
	if pendulum:
		var anchor := cable.get_anchor()
		var to_c := Vector3(anchor.x - pos.x, 0.0, anchor.z - pos.z)
		var dz := anchor.y - pos.y - HANDLE_HEIGHT
		var reach := sqrt(maxf(rope_length * rope_length - dz * dz, 1.0))
		var c_yaw := atan2(-to_c.x, -to_c.z)                 # Blick zum Carrier
		var vel_yaw := atan2(-vel.x, -vel.z)
		var t1 := c_yaw + PI * 0.5
		var t2 := c_yaw - PI * 0.5
		var tangent := t1 if absf(wrapf(t1 - vel_yaw, -PI, PI)) < absf(wrapf(t2 - vel_yaw, -PI, PI)) else t2
		var slack := clampf((reach - to_c.length()) / 4.0, 0.0, 1.0)
		want = tangent + wrapf(c_yaw + PI - tangent, -PI, PI) * slack
	var diff := wrapf(want - yaw, -PI, PI)
	_steer = clampf(-diff * 2.5, -1.0, 1.0)
	_edge = 0.8 if absf(diff) < 0.6 or pendulum else 0.3
	_release = 1.0 if absf(diff) > 1.2 and not pendulum else 0.0   # zum Herumdrehen kurz driften
	return true


## Spur des Features, das gerade angefahren wird (oder auf dem man fährt), sonst NAN.
func _line_lane() -> float:
	var inv := cable.transform.affine_inverse()
	var local := inv * pos
	var s_now := cable.mast_a_z - local.z
	var travel := -signf(cable.local_vz(vel))          # +1 = Richtung Endmast
	# Auf einem Feature (auch einem nicht geplanten, z. B. Pipe hinter dem Wedge): Spur halten
	var under := features.part_at(pos.x, pos.z)
	if under and pos.y > 0.12:
		return under.lane_x()
	if _line:
		var exit_s := _line.s_center + travel * _line.length * 0.5
		var entry_now := (_line.s_center - travel * _line.length * 0.5 - s_now) * travel
		if (s_now - exit_s) * travel > 1.0:
			_line = null
		elif entry_now > 0.0 and (entry_now < 10.0 and absf(local.x - _line.lane_x()) > maxf(_line.width * 0.3, 0.15) or _feature_ahead(_line)):
			# nicht rechtzeitig auf Linie: abbrechen und ausweichen statt seitlich hineinzufahren
			_line_skip = _line
			_line = null
			return NAN
	if _line == null:
		var travel_world := cable.transform.basis * Vector3(0.0, 0.0, -travel)
		var best_d := INF
		for part in features.parts_of(cable):
			var info := part.ride_info(travel_world)
			if not info["rideable"] or absf(part.x_center) > 11.0:
				continue
			var entry_s := part.s_center - travel * part.length * 0.5
			var d := (entry_s - s_now) * travel
			# genug Anlauf zum Einschwenken; Teile hinter einem anderen (Combo) zählen nicht extra
			# genug Anlauf, um seitlich einzuschwenken (ca. 1 m quer auf 3 m Strecke)
			var lateral_ok := absf(part.lane_x() - local.x) < (d - 12.0) * 0.3
			var free := features.height_at_entry_free(part, travel_world) and features.inner_side_clear(part)
			if part != _line_skip and lateral_ok and d < 75.0 and d < best_d and free and _path_clear(part, s_now, travel):
				best_d = d
				_line = part
		_line_popped = false
		_npc_spin = is_npc and randf() < 0.3   # manchmal ein 180 vom Kicker
	return _line.lane_x() if _line else NAN


## Für Features ohne Auffahrt (Box, Ledge): rechtzeitig vor der Kante abspringen.
func _line_pop(delta: float, speed: float) -> void:
	if _npc_charge > 0.0:
		_npc_charge -= delta
		return
	if _line == null or _line_popped or mode != Mode.WATER or pos.y > 0.12:
		return
	var local := cable.transform.affine_inverse() * pos
	var travel := -signf(cable.local_vz(vel))
	var info := _line.ride_info(cable.transform.basis * Vector3(0.0, 0.0, -travel))
	var entry_s := _line.s_center - travel * _line.length * 0.5
	var d := (entry_s - (cable.mast_a_z - local.z)) * travel
	if info["needs_ollie"]:
		if d < speed * 1.0 and d > 0.0:
			_npc_charge = 0.5          # halten ... dann loslassen = Absprung kurz vor der Kante
			_line_popped = true
	else:
		_line_popped = d < 0.0
		if info["needs_ollie"]:
			_npc_spin = false


## Ist die Spur bis zum Einstieg des Teils frei von anderen Features?
func _path_clear(part: FeaturePart, s_now: float, travel: float) -> bool:
	var entry_s := part.s_center - travel * part.length * 0.5
	var lane := part.lane_x()
	var s := s_now + travel * 2.0
	while (entry_s - s) * travel > 1.0:
		for dx: float in [-1.6, 0.0, 1.6]:
			var p := cable.transform * Vector3(lane + dx, 0.0, cable.mast_a_z - s)
			var other := features.part_at(p.x, p.z)
			if other and other != part:
				return false
		s += travel * 2.0
	return true


func _feature_ahead(ignore: FeaturePart = null) -> bool:
	var vh := Vector3(vel.x, 0.0, vel.z)
	var side := Vector3(-vh.z, 0.0, vh.x).normalized() * 1.0   # auch etwas links/rechts der Spur prüfen
	for t: float in [0.3, 0.7, 1.1, 1.5, 1.9]:
		var p := pos + vh * t
		for q: Vector3 in [p, p + side, p - side]:
			var hit := features.part_at(q.x, q.z)
			if hit and hit != ignore:
				return true
	return false


## Steht (x, z) auf dem Startsteg der eigenen Anlage?
func in_dock(x: float, z: float) -> bool:
	return _in_dock(x, z)


func _in_dock(x: float, z: float) -> bool:
	if _yanked and dock_rect.grow_side(SIDE_TOP, dock_run).has_point(Vector2(x, z)):
		return true
	return dock_rect.has_point(Vector2(x, z))


func horizontal_speed() -> float:
	return Vector2(vel.x, vel.z).length()


func visual_position() -> Vector3:
	return _prev_pos.lerp(pos, Engine.get_physics_interpolation_fraction()) + _catch_offset() + _rel_offset() + Vector3.UP * _wave_lift


## Brett ist ein Twin-Tip: liefert target oder target+180°, je nachdem was näher liegt.
func _aligned_yaw(target: float) -> float:
	if absf(wrapf(target - yaw, -PI, PI)) > PI * 0.5:
		target += PI
	return target


func _obstacle_height(x: float, z: float, collision := false) -> float:
	var h := features.height_at(x, z, collision) if features else FeaturePart.NONE
	if _in_dock(x, z):
		h = maxf(h, start_pos.y)
	return h


func _surface_at(x: float, z: float) -> float:
	return maxf(water.height_at(x, z, 1.0), _obstacle_height(x, z))


## Mittelt die Höhe unter Nose und Tail – das Brett glättet kurze Wellen.
func _board_surface() -> float:
	var f := forward() * BOARD_HALF
	var h1 := _surface_at(pos.x + f.x, pos.z + f.z)
	var h2 := _surface_at(pos.x - f.x, pos.z - f.z)
	return maxf((h1 + h2) * 0.5, _obstacle_height(pos.x, pos.z))


# ---------------------------------------------------------------- Physik

func step(delta: float) -> void:
	_clock += delta
	if _cv_t >= 0.0:
		_cv_t = _cv_t + delta if _cv_t < _cv_T else -1.0
	_prev_pos = pos
	_prev_yaw = yaw
	_read_input(delta)
	if mode == Mode.CRASHED:
		_step_crashed(delta)
		_update_free_handle(delta)
		return
	var rope_force := _rope_force(delta)
	_step_dock_start(delta)
	# Deep-Water-Start: liegen bleiben, bis das Seil spannt, dann langsam aufstehen
	if attached and _getup < 1.0 and (tension_smooth > 250.0 or horizontal_speed() > 2.0):
		_getup = minf(_getup + delta / 1.6, 1.0)
	if mode == Mode.WATER and attached and tension_smooth > crash_tension:
		let_go(tr("Seil aus der Hand gerissen!"))
		rope_force = Vector3.ZERO
	if mode == Mode.WATER:
		_step_water(delta, rope_force)
	else:
		_step_air(delta, rope_force)
	if mode != Mode.CRASHED:
		_check_bounds()
	_check_sink(delta)
	_tick_combo()
	if not attached:
		# ohne Seil gleitet man aus und sinkt dann ins Wasser
		if mode == Mode.WATER and horizontal_speed() < SINK_SPEED:
			_sink()
		_update_free_handle(delta)


## Sprung-Start auf dem Startsteg: ↓ halten = gegen das anfahrende Seil stemmen (man bleibt stehen,
## der Seilzug steigt). Erreicht er die maximale Seilspannung, reißt das Seil los: die gedehnte
## Leine schleudert einen nach vorne, und sobald die Spannung raus ist (spätestens an der
## Stegkante), springt man ab – normaler voller Sprung plus Auflade-Power.
func _step_dock_start(delta: float) -> void:
	var on_dock := mode == Mode.WATER and attached and _in_dock(pos.x, pos.z) and pos.y > start_pos.y - 0.05
	if _yanked:
		_yank_t += delta
		if mode != Mode.WATER or not attached:
			_end_brace()
		elif not on_dock or tension < 0.3 * _brace_limit() or _yank_t > 0.5:
			# Stellung beim Losreißen: längs zum Seil (50-50) = Nolli, quer = Raley Start.
			# Je genauer die Stellung, desto mehr Auflade-Power (45° daneben: nur die Hälfte).
			var kind := _yank_kind
			var fit := _yank_fit
			_end_brace()
			_load = 1.0
			_pop()
			vel.y += DOCK_YANK_LIFT * fit * fit
			_load = 0.0
			_jump_start = kind
			_spin_lead = _lead_foot()
			_flip_lock = absf(_pitch_in) > 0.1   # ↓ vom Gegenhalten: keine Rolle/kein Invert, bis losgelassen
			if kind == "raley":
				_raley = true
				var side := rope_dir.dot(right())
				_raley_side = -signf(side) if absf(side) > 0.05 else -1.0
		return
	var want := on_dock and not autopilot and _pitch_in < -0.5 and cable.state != CableSystem.State.IDLE
	if want and not _brace and horizontal_speed() > 1.5:
		want = false                       # schon losgerutscht: zu spät zum Gegenhalten
	_brace = want
	dock_charge = clampf(tension_smooth / _brace_limit(), 0.0, 1.0) if _brace else 0.0
	if _brace and tension_smooth >= _brace_limit():
		_brace = false
		_yanked = true
		_yank_t = 0.0
		dock_charge = 1.0
		var rope_h := Vector3(rope_dir.x, 0.0, rope_dir.z).normalized()
		var along := absf(forward().dot(rope_h))
		_yank_kind = "nolli" if along >= cos(DOCK_QUER) else "raley"
		_yank_fit = along if _yank_kind == "nolli" else sqrt(maxf(1.0 - along * along, 0.0))
		_nolli_lead = 1.0 if forward().dot(rope_h) >= 0.0 else -1.0
		dock_yanked.emit()


func _brace_limit() -> float:
	return minf(crash_tension, CRASH_TENSION) * DOCK_BRACE_MAX


func _end_brace() -> void:
	_brace = false
	_yanked = false
	dock_charge = 0.0


## Sinkpegel: steigt, wenn weder Tempo noch Seilzug das Brett tragen. Voll = abgesoffen ->
## liegt im Wasser wie beim Wasserstart und steht erst wieder auf, wenn das Seil zieht.
func _check_sink(delta: float) -> void:
	var can := attached and mode == Mode.WATER and _getup >= 1.0 and not _in_dock(pos.x, pos.z) and pos.y < 0.2
	if not can:
		sink_level = move_toward(sink_level, 0.0, delta * 2.0)
		return
	var pull := clampf(tension_smooth / SINK_HOLD_PULL, 0.0, 1.0)
	var rise := SINK_RATE * (1.0 - clampf(horizontal_speed() / SINK_HOLD_SPEED, 0.0, 1.0)) * (1.0 - pull)
	sink_level = clampf(sink_level + (rise - SINK_RECOVER * pull) * delta, 0.0, 1.0)
	if sink_level >= 1.0:
		sink_level = 0.0
		_getup = 0.0
		_combo = 0
		sank.emit()


## Handle verloren (zu viel Zug): kein Sturz – man lässt los und gleitet aus.
func let_go(reason: String) -> void:
	if not attached:
		return
	attached = false
	tension = 0.0
	tension_smooth = 0.0
	crash_reason = reason
	_free_handle = pos + Vector3(0.0, HANDLE_HEIGHT, 0.0) + forward() * 0.3
	rope_lost.emit(reason)


## Ausgeglitten: ins Wasser sinken und in die Schwimmlage gehen.
func _sink() -> void:
	_clear_air_pose()
	mode = Mode.CRASHED
	_combo = 0
	_crash_t = SETTLE_TIME
	vel.y = 0.0


## Die lose Handle wird vom Carrier übers Wasser gezogen und landet neben der Seillinie,
## auf der Seite des Fahrers.
func _update_free_handle(delta: float) -> void:
	var anchor := cable.get_anchor()
	var side_x := (cable.transform.affine_inverse() * pos).x
	var side := cable.global_basis.x.normalized() * (1.2 if side_x >= 0.0 else -1.2)
	var target := Vector3(anchor.x, 0.0, anchor.z) + side
	var h := Vector3(_free_handle.x, 0.0, _free_handle.z)
	h = h.move_toward(target, maxf(3.0, absf(cable.v) + 1.0) * delta)
	_free_handle = Vector3(h.x, water.height_at(h.x, h.z) + 0.05, h.z)


## Nach dem Sturz zur Ruhe gekommen, ab jetzt kann man schwimmen (der Operator legt dann sein Ziel fest).
func settled() -> bool:
	return mode == Mode.CRASHED and _crash_t >= SETTLE_TIME


## Wohin geschwommen wird: solange der Operator die Handle noch bringt, gleich zu der Stelle, wo sie
## liegen wird (wie in _update_free_handle neben der Seillinie) – nicht hinter der wandernden Handle her
## (sie fährt erst mit dem bremsenden Carrier weiter und kommt dann zurück: man schwamm hin und her).
func _handle_goal() -> Vector3:
	if cable.state != CableSystem.State.FETCH:
		return _free_handle
	var side_x := (cable.transform.affine_inverse() * pos).x
	var p := cable.transform * Vector3(Lake.PULLEY_RADIUS + (1.2 if side_x >= 0.0 else -1.2), 0.0, cable.fetch_z)
	return Vector3(p.x, _free_handle.y, p.z)


## Schwimmweg zur Handle planen (um Features herum).
func _plan_swim() -> Array[Vector2]:
	var goal := _handle_goal()
	if features:
		return features.swim_path(pos, goal, SWIM_MARGIN)
	var out: Array[Vector2] = [Vector2(goal.x, goal.z)]
	return out


## Geschätzte Schwimmzeit bis zur Handle (s), für die Anzeige nach einem Sturz.
func swim_time() -> float:
	var d := 0.0
	var p := Vector2(pos.x, pos.z)
	var path := _swim_path
	if path.is_empty():
		path = _plan_swim()
	for q: Vector2 in path:
		d += p.distance_to(q)
		p = q
	return d / SWIM_SPEED + SETTLE_TIME


## Schwimmen zur Handle in Bauchlage (Autopilot/NPC von selbst, sonst W halten).
## Leertaste (bzw. Tippen): sofort weiterfahren – Handle ist direkt da.
## Liegt die Handle bereit und ist nah genug: greifen.
func _swim(delta: float) -> void:
	swimming = false
	if _crash_t < SETTLE_TIME or not Lake.in_lake(pos.x, pos.z, 0.0):
		return
	if _ragdoll and _ragdoll.active:
		if _rig:
			# Übergang beginnt in der Lage, die die Ragdoll zeigt (nicht in der Haltung vor dem Sturz)
			_swim_from = _ragdoll.pose_snapshot()
			_swim_board_from = _board_pivot.global_transform
			_swim_feet_from = []
			_swim_blend = 0.0
		_ragdoll.stop()                    # aus der Rückenlage in die Schwimmlage
	if not autopilot and Input.is_action_just_pressed("release"):
		# Strg (Handy: DRIFT): sofort weiter – direkt unter das Seil, Handle ist sofort da; steht dort
		# ein Feature unter dem Seil, davor oder dahinter
		var l := cable.transform.affine_inverse() * pos
		l.x = 0.0
		if features:
			l.z = features.cable_free_z(cable, l.z, cable.turn_b_z, cable.turn_a_z)
		pos = cable.transform * l
		pos.y = water.height_at(pos.x, pos.z)
		# Carrier steht schon fast eine Seillänge voraus: das Seil spannt gleich nach dem Anfahren
		var h := cable.cable_y(l.z) - CableSystem.CARRIER_HANG - HANDLE_HEIGHT     # Seilzug rechnet ab Griffhöhe
		cable.hold_ahead(l.z, maxf(sqrt(maxf(rope_length * rope_length - h * h, 0.0)) - SKIP_SLACK, 0.0))
		_free_handle = pos
		_grab()
		# direkt in der Wasserstart-Lage (kein Überblenden aus der Schwimmpose); Kamera springt mit (skipped)
		_grab_from = []
		_grab_blend = 1.0
		_swim_from = []
		_swim_blend = 1.0
		skipped.emit()
		return
	var to_handle := _free_handle - pos
	to_handle.y = 0.0
	if to_handle.length() < GRAB_DIST and cable.state == CableSystem.State.HOLD:
		_grab()
		return
	# Weg um die Features herum (großzügig), regelmäßig neu geplant – die Handle wandert ja noch
	_replan_t -= delta
	if _replan_t <= 0.0 or _swim_path.is_empty():
		_swim_path = _plan_swim()
		_replan_t = 0.4
	var here := Vector2(pos.x, pos.z)
	# Ecke erst abhaken, wenn der nächste Wegpunkt frei erreichbar ist (sonst schneidet man ein dünnes
	# Feature, z. B. den Ausgang des Pools, und schwimmt dagegen)
	while _swim_path.size() > 1 and here.distance_to(_swim_path[0]) < SWIM_LOOKAHEAD * 0.6 \
			and (features == null or features.swim_clear(here, _swim_path[1])):
		_swim_path.pop_front()
	# Wie ein Mensch: nicht Ecke für Ecke anschwimmen, sondern einen Punkt ein Stück voraus auf
	# dem Weg anpeilen und die Schwimmrichtung nur allmählich drehen -> runde Bögen um Features
	var g3 := _handle_goal()
	var goal := Vector2(g3.x, g3.z)
	var carrot := _swim_carrot(here, goal)
	var to2 := carrot - here
	var d := here.distance_to(goal) if _swim_path.size() <= 1 else to2.length()
	var want_dir := to2.normalized() if to2.length() > 0.01 else _swim_heading
	if _swim_heading == Vector2.ZERO:
		_swim_heading = want_dir
	else:
		# nah am Ziel enger drehen: mit SWIM_TURN allein ist der Wendekreis (ca. 1,3 m) größer als die
		# Greif-Entfernung – man umkreiste die Handle, statt sie zu greifen
		var turn := SWIM_TURN
		if _swim_path.size() <= 1:
			turn = maxf(turn, 1.5 * SWIM_SPEED / maxf(d, 0.4))
		var ang := _swim_heading.angle_to(want_dir)
		_swim_heading = _swim_heading.rotated(clampf(ang, -turn * delta, turn * delta)).normalized()
	if d > 0.3:
		yaw = lerp_angle(yaw, atan2(-_swim_heading.x, -_swim_heading.y), clampf(delta * 2.0, 0.0, 1.0))
	# Leertaste halten (Handy: Bildschirm halten) = schwimmen, ↑ geht auch
	var want := autopilot or Input.is_action_pressed("jump") or Input.is_action_pressed("swim") 		or Input.is_action_pressed("pitch_front")
	if not want or d < 0.3:
		return
	swimming = true
	var sv := _swim_heading * SWIM_SPEED
	vel.x = sv.x
	vel.z = sv.y


## Punkt SWIM_LOOKAHEAD Meter voraus auf dem geplanten Weg (bzw. das Ziel, wenn näher).
func _swim_carrot(from: Vector2, goal: Vector2) -> Vector2:
	var rest := SWIM_LOOKAHEAD
	var p := from
	var pts: Array[Vector2] = _swim_path.duplicate()
	if pts.is_empty():
		pts.append(goal)
	var c := p
	for q in pts:
		var seg := q - p
		var l := seg.length()
		if l >= rest:
			c = p + seg / l * rest
			break
		rest -= l
		p = q
		c = p
	# nicht durch ein Feature hindurch anpeilen: dann den nächsten Wegpunkt selbst
	if features and pts.size() > 0 and not features.swim_clear(from, c):
		return pts[0]
	return c


## Handle gegriffen: im Wasser sitzend (Deep-Water-Start) wieder ans Seil.
func _grab() -> void:
	_skid_spray.emitting = false
	if _ragdoll:
		_ragdoll.stop()
	if _rig and mode == Mode.CRASHED:
		# Schwimmhaltung merken: daraus weich in den Deep-Water-Start (sonst springt die Figur)
		_grab_from = _rig.snapshot()
		_grab_board_from = _board_xf
		_grab_feet_from = _feet_rel(_board_xf)
		_grab_blend = 0.0
	mode = Mode.WATER
	attached = true
	swimming = false
	_swim_path.clear()
	_swim_heading = Vector2.ZERO
	crash_reason = ""
	block_jump()                  # die zum Schwimmen gehaltene Leertaste ist kein Sprung
	vel = Vector3.ZERO
	pos.y = water.height_at(pos.x, pos.z)
	var a := cable.get_anchor() - pos
	yaw = _aligned_yaw(atan2(-a.x, -a.z))
	_prev_pos = pos
	_prev_yaw = yaw
	tension = 0.0
	tension_smooth = 0.0
	_rope_dist = 0.0
	_load = 0.0
	_getup = 0.0
	grabbed.emit()


func _read_input(delta: float) -> void:
	if input_locked:
		_steer = 0.0
		_pitch_in = 0.0
		_edge = 0.0
		_release = 0.0
		_load = 0.0
		_jump_held = false
		_jump_block = true
		return
	if autopilot:
		_pitch_in = test_pitch if (mode == Mode.AIR and air_time < 0.6) or _slide_part != null else 0.0   # Test: auch Press auf dem Slider
		_autopilot_input(delta)
	else:
		_steer = Input.get_axis("steer_left", "steer_right")
		if test_dpress_hold != INF and drifting and (absf(_dpress_vis) > 0.3 or (_release > 0.5 and absf(_pitch_in) > 0.3)):
			# Test: Winkel halten (Seite bleibt, wie man eingedreht hat), Ausgabe DPRESS …
			var a := drift_angle_signed()
			var goal := minf(test_dpress_hold, dpress_allowed - deg_to_rad(4.0))   # nie über den erlaubten Winkel
			_steer = clampf((a - signf(a if absf(a) > 0.02 else -1.0) * goal) * 6.0, -1.0, 1.0)
		if test_dpress_hold != INF:
			_dp_log_t += delta
			if _dp_log_t > 0.25 and mode == Mode.WATER and (absf(_dpress_vis) > 0.1 or drifting):
				_dp_log_t = 0.0
				print("DPRESS lead=%+.0f brett=%+.2f yaw=%.0f ref=%.0f vis=%.2f pin=%.1f %s winkel=%+.0f erlaubt=%.0f bremse=%.2f v=%.1f sink=%.2f T=%.0f press=%.2f drift=%s" % [_dpress_lead, _dpress_board(), rad_to_deg(yaw), rad_to_deg(drift_ref_yaw()), _dpress_vis, _pitch_in, cable.state_text(), rad_to_deg(drift_angle_signed()), rad_to_deg(dpress_allowed), dpress_drag_now, horizontal_speed(), sink_level, tension_smooth, _dpress_vis, drifting])
		_pitch_in = Input.get_axis("pitch_back", "pitch_front")
		_edge = 0.0
		_release = Input.get_action_strength("release")

	# Gamepad R2 (zusätzlich): Ladung folgt dem Druck, durchgedrückt sofort voll; loslassen = Absprung
	var trig := 0.0 if autopilot else Input.get_action_strength("jump_analog")
	if trig > 0.1 and mode == Mode.WATER and not _jump_block:
		_trig_load = maxf(_trig_load, trig)
	elif trig <= 0.1:
		_trig_load = 0.0
	var held := (Input.is_action_pressed("jump") and not autopilot) or _npc_charge > 0.0 or trig > 0.1
	# Leertaste hat gerade die Anlage gestartet: erst loslassen, bevor sie wieder lädt
	if _jump_block:
		if held:
			held = false
		else:
			_jump_block = false
	if held:
		if mode == Mode.WATER:
			if Input.is_action_pressed("jump") or autopilot or _npc_charge > 0.0:
				_load = minf(_load + delta / 0.5, 1.0)
			else:
				_load = _trig_load                     # nur R2: so tief wie gedrückt (höchster Wert)
			# Rail to Rail: auf dem Slider wählt ←/→ beim Laden die Seite für den Hop (kein Umspringen)
			if is_sliding() and not autopilot and absf(_steer) > 0.5:
				_hop_side = signf(_steer)
	else:
		if _jump_held and mode == Mode.WATER and _load > 0.0:
			var backroll := _backroll_wanted()
			_pop()
			if backroll and _raley:
				# Raley-Backroll: Absprung wie ein Raley (sofort, Schwung nach außen bleibt), der Clip beginnt bei der
				# Startpose – Brett durchs Wasser drücken und herausreißen läuft schnell am Anfang des Flugs
				_invert = "backroll"
				_iback_t = 0.0
		_load = 0.0
		_hop_side = 0.0
	_jump_held = held
	# Gamepad L1/R1 in der Luft: schnelle halbe Drehung (links/rechts), wird in _step_air ausgeführt
	if mode != Mode.AIR or autopilot:
		_quick_spin = 0.0
	else:
		if Input.is_action_just_pressed("spin_left"):
			_quick_spin += PI
		if Input.is_action_just_pressed("spin_right"):
			_quick_spin -= PI


func _autopilot_input(delta: float) -> void:
	_auto_t += delta
	if test_hop != 0.0:
		_test_hop_input(delta)
	var speed := horizontal_speed()
	var rope_yaw := atan2(-rope_dir.x, -rope_dir.z)
	var side := 1.0 if fmod(_auto_t, 9.0) < 4.5 else -1.0
	var carving := speed > 5.0 and tension_smooth > 50.0
	var offset := 0.35 * side if carving else 0.0
	if not is_nan(auto_lane):
		_lane_input(auto_lane, true)
		return
	if _turn_input(speed):
		return
	# Gummiball voraus: seitlich daran vorbeifahren
	var dodge := _ball_dodge_lane()
	if not is_nan(dodge):
		_line = null
		_lane_input(dodge, false)
		return
	# Features fahren: passendes Feature voraus suchen und auf dessen Spur einschwenken
	if features and (tension_smooth > 50.0 or mode == Mode.AIR):
		var lane := _line_lane()
		if not is_nan(lane):
			_lane_input(lane, false)
			_line_pop(delta, speed)
			return
	else:
		_line = null
	# Hindernisse voraus: nicht seitlich hineincarven, sondern Richtung Seillinie (Carrier) halten
	if features and _feature_ahead():
		offset = 0.0
	var target := rope_yaw + offset
	if carving:
		# Twin-Tip: während der Fahrt ist auch Switch (rückwärts) in Ordnung – nicht
		# mitten in der Fahrt das Brett quer drehen. In der Wende dagegen herumcarven.
		target = _aligned_yaw(target)
	var diff := wrapf(target - yaw, -PI, PI)
	_steer = clampf(-diff * 2.0, -1.0, 1.0)
	_edge = 0.6 if carving else 0.0
	# in der Wende (Seil locker) driften, um schneller herumzukommen
	_release = 1.0 if tension_smooth < 30.0 and speed > 3.0 else 0.0
	if is_npc:
		_npc_tricks(delta, speed)


## Autopilot/NPC: liegt ein Gummiball in den nächsten ~30 m nahe der eigenen Spur?
## Dann eine Spur neben dem Ball zurückgeben (auf der Seite, auf der man schon ist), sonst NAN.
func _ball_dodge_lane() -> float:
	if features == null:
		return NAN
	var local := cable.transform.affine_inverse() * pos
	var dir := -signf(cable.local_vz(vel)) if horizontal_speed() > 1.0 else 1.0
	var s_now := cable.mast_a_z - local.z
	for part in features.parts_of(cable):
		if part.type != "ball":
			continue
		var ahead := (part.s_center - s_now) * dir
		if ahead < -1.0 or ahead > 30.0 or absf(part.x_center - local.x) > 2.6:
			continue
		# bevorzugt die Seite, auf der man schon ist – aber nur, wenn dort kein anderes Teil im Weg steht
		var side := signf(local.x - part.x_center)
		if side == 0.0:
			side = -signf(part.x_center)
		for sd: float in [side, -side]:
			var lane := part.x_center + sd * 2.4
			if _lane_free(lane, s_now, part.s_center + dir * 12.0):
				return lane
		return part.x_center + side * 2.4
	return NAN


## Steht zwischen s_from und s_to auf Spur lane (seitlicher Abstand zum Seil) ein Feature?
func _lane_free(lane: float, s_from: float, s_to: float) -> bool:
	var n := maxi(int(absf(s_to - s_from) / 1.0), 1)
	for i in n + 1:
		var s := lerpf(s_from, s_to, float(i) / n)
		for dx: float in [-0.6, 0.0, 0.6]:
			var p := cable.transform * Vector3(lane + dx, 0.0, cable.mast_a_z - s)
			if features.height_at(p.x, p.z) > 0.0:
				return false
	return true


## Liegt in t_from..t_to Sekunden Fahrt ein Ball auf dem Weg?
func _ball_ahead(speed: float, t_from: float, t_to: float) -> bool:
	if features == null or speed < 1.0:
		return false
	var dir := Vector3(vel.x, 0.0, vel.z) / speed
	var t := t_from
	while t <= t_to + 0.001:
		var p := pos + dir * speed * t
		var part := features.part_at(p.x, p.z)
		if part and part.type == "ball":
			return true
		t += 0.15
	return false


## NPC: springt ab und zu ab (Leertaste "halten" und loslassen), manchmal mit 180.
func _npc_tricks(delta: float, speed: float) -> void:
	if mode == Mode.AIR:
		_steer = 1.0 if _npc_spin and absf(_spin_accum) < PI * 0.92 else 0.0
		return
	if _npc_charge > 0.0:
		_npc_charge -= delta
		return
	_npc_jump_t -= delta
	if _ball_ahead(speed, 0.2, 2.5):
		return                    # keine Spaßsprünge kurz vor dem Ball – dort wird gezielt gesprungen
	if _npc_jump_t <= 0.0 and mode == Mode.WATER and speed > 7.0 and tension_smooth > 150.0:
		_npc_charge = randf_range(0.3, 0.55)
		_npc_spin = randf() < 0.4
		_npc_jump_t = randf_range(5.0, 11.0)


func _rope_force(delta: float) -> Vector3:
	_tension_prev = tension_smooth
	tension = 0.0
	if not attached:
		tension_smooth = 0.0
		return Vector3.ZERO
	var anchor := cable.get_anchor()
	var d := anchor - (pos + Vector3(0.0, HANDLE_HEIGHT, 0.0))
	var dist := d.length()
	if dist < 0.001:
		return Vector3.ZERO
	rope_dir = d / dist
	_rope_dist = dist
	if drifting and mode == Mode.WATER:
		tension_smooth = _tension_prev      # im Drift: festes Seil statt Feder (_drift_rope)
		tension = _tension_prev
		return Vector3.ZERO
	var stretch := dist - rope_length
	if stretch > 0.0:
		var ext_rate := (cable.get_velocity() - vel).dot(rope_dir)
		tension = maxf(ROPE_STIFFNESS * stretch + ROPE_DAMPING * ext_rate, 0.0)
		if mode == Mode.AIR and tension > AIR_MAX_TENSION:
			# In der Luft federn die Arme den Zug ab (Fahrer hängt am Seil). Damit das Seil
			# dabei nicht beliebig weit gedehnt wird und bei der Landung zurückschnalzt,
			# hält es den Fahrer auf maximaler Dehnung fest.
			tension = AIR_MAX_TENSION
			var max_stretch := AIR_MAX_TENSION / ROPE_STIFFNESS
			if stretch > max_stretch:
				pos += rope_dir * (stretch - max_stretch)
			if ext_rate > 0.0:
				vel += rope_dir * ext_rate
	tension_smooth = lerpf(tension_smooth, tension, 1.0 - exp(-delta * 12.0))
	return rope_dir * tension


## Seil im Drift wie beim Kettenkarussell: keine Feder (die gedehnte Leine würde einen nach vorne
## schnalzen), sondern eine feste Länge. Gespannt nimmt sie nur die Bewegung vom Carrier weg; der
## Schwung quer dazu bleibt, man pendelt im Bogen um den Carrier. Seilzug = was das Seil dafür abfängt.
func _drift_rope(delta: float) -> void:
	# Radius des Karussells: beim Drift-Start die (gedehnte) Länge, danach nie länger; wird nur kürzer,
	# wenn man von selbst nach innen schwingt (kein aktives Reinziehen – das fraß den Schwung nach außen)
	if _drift_len < 0.0:
		_drift_len = maxf(rope_length, _rope_dist)
	_drift_len = move_toward(maxf(rope_length, minf(_drift_len, maxf(_rope_dist, rope_length))), rope_length, DRIFT_ROPE_SETTLE * delta)
	var rh := Vector3(rope_dir.x, 0.0, rope_dir.z)
	if rh.length() < 0.1 or _rope_dist < _drift_len:
		tension = 0.0
		tension_smooth = lerpf(_tension_prev, 0.0, 1.0 - exp(-delta * 12.0))
		return
	rh = rh.normalized()
	var cv := cable.get_velocity()
	var away := -(Vector3(vel.x - cv.x, 0.0, vel.z - cv.z)).dot(rh)    # > 0: entfernt sich vom Carrier
	var take := maxf(away, 0.0) * minf(DRIFT_ROPE_GIVE * delta, 1.0)   # weich abfangen, ohne Rückschlag
	vel.x += rh.x * take
	vel.z += rh.z * take
	# weiter als der Radius beim Drift-Start geht es nicht (Seil dehnt sich nicht weiter)
	if _rope_dist > _drift_len:
		pos += rh * (_rope_dist - _drift_len) * minf(10.0 * delta, 1.0)
	tension = MASS * take / delta
	tension_smooth = lerpf(_tension_prev, tension, 1.0 - exp(-delta * 12.0))


## Drift-Winkel mit Vorzeichen (+ = Brett nach links gedreht), für Anzeigen; 0 ohne Fahrt.
## Bezug im Drift-Press. Tailpress: 0 = Nose zeigt in Fahrtrichtung; Nosepress um DPRESS_NOSE_REF (90°)
## versetzt: 0 = Brett quer (vorher eindrehen). Ohne Press: Nose oder Tail, was näher liegt.
func drift_angle_signed() -> float:
	if horizontal_speed() < 0.5 or _travel_smooth.length() < 0.1:
		return 0.0
	return wrapf(yaw - drift_ref_yaw(), -PI, PI)


## Bezugsrichtung (Yaw) des Drift-Winkels, siehe drift_angle_signed.
## Switch (Tail voraus) ist alles spiegelverkehrt: der Bezug dreht um 180° mit.
func drift_ref_yaw() -> float:
	var ty := atan2(-_travel_smooth.x, -_travel_smooth.z) if _travel_smooth.length() > 0.1 else yaw
	var nose := _dpress_vis > 0.05 or (absf(_dpress_vis) <= 0.05 and _pitch_in > 0.3)
	var tail := _dpress_vis < -0.05 or (absf(_dpress_vis) <= 0.05 and _pitch_in < -0.3)
	var flip := 0.0 if _dpress_lead > 0.0 else PI
	if nose:
		return ty + DPRESS_NOSE_REF + flip
	if tail:
		return ty + flip
	return _aligned_yaw(ty)


## Drift-Press am Brett: + Brett-Nose, - Brett-Tail (switch gespiegelt). Für Pose, Kippung und Hände.
func _dpress_board() -> float:
	return _dpress_vis * _dpress_lead


## Drift-Winkel: Brett-Längsachse (Nose oder Tail, was näher liegt) gegen die Fahrtrichtung, 0 … PI/2.
## Symmetrisch – nach links wie nach rechts gleich (das Seil zieht nach vorne).
func _drift_angle() -> float:
	return absf(drift_angle_signed())


## Fahrtrichtung als Bezug für den Drift-Winkel, leicht geglättet: zieht das Seil bei wenig Tempo wieder
## an, knickt die Fahrtrichtung schlagartig – ohne Glätten spränge der Winkel über die Grenze.
func _update_travel_smooth(delta: float) -> void:
	var vh := Vector3(vel.x, 0.0, vel.z)
	if vh.length() < 0.3:
		return
	# Normal oder switch? Nur außerhalb des Press neu bestimmen – sonst spränge es beim Querdrehen um
	if absf(_dpress_vis) < 0.05:
		var d := vh.normalized().dot(forward())
		if absf(d) > 0.3:
			_dpress_lead = 1.0 if d > 0.0 else -1.0
	if not drifting or _travel_smooth.length() < 0.1:
		_travel_smooth = vh.normalized()
		return
	_travel_smooth = _travel_smooth.lerp(vh.normalized(), 1.0 - exp(-delta * DPRESS_DIR_RATE)).normalized()


func _step_water(delta: float, rope: Vector3) -> void:
	_ground_kind = _launch_surface()     # worauf man fährt: beim Abheben ist man oft schon über die Kante hinaus
	_ground_feat = features.part_at(pos.x, pos.z) if (features and pos.y > 0.05) else null
	var f := forward()
	var r := right()
	var vh := Vector3(vel.x, 0.0, vel.z)
	var speed := vh.length()
	var vl := vh.dot(f)
	var vs := vh.dot(r)
	var on_dock := _in_dock(pos.x, pos.z) and pos.y > start_pos.y - 0.05
	var feat_h := features.height_at(pos.x, pos.z) if features else FeaturePart.NONE
	var on_feature := feat_h > 0.05 and pos.y > feat_h - 0.1
	# Abgang vom Feature ins Wasser mit quer stehendem Brett (z. B. aus dem Boardslide): die Kante
	# hakt ein -> Sturz. Wer das Brett vorher gerade stellt oder dabei driftet (Strg), fährt weiter.
	if _prev_on_feature and not on_feature and not on_dock and speed > 2.0 and not autopilot \
			and absf(vh.normalized().dot(f)) < cos(deg_to_rad(50.0)):
		if _release > 0.5:
			last_exit_drift = true
		else:
			_prev_on_feature = false
			crash(tr("Quer abgefahren – Brett gerade stellen oder driften!"))
			return
	_prev_on_feature = on_feature

	var f_long: float
	var f_lat: float
	if on_feature:
		# Auf Box, Rail oder Pipe: das Brett rutscht in jede Richtung gleich leicht
		# (Boardslide quer zur Fahrtrichtung ist also möglich).
		# Mit belasteter Kante (W) hält das Brett quer besser – gegen den seitlichen Seilzug.
		var fr := SLIDE_FRICTION * MASS * GRAVITY
		f_long = -fr * vl / maxf(speed, 0.5)
		f_lat = -fr * (1.0 + 3.0 * _edge) * vs / maxf(absf(vs), 0.3)
	elif on_dock:
		# nasse Startrampe: rutschig längs, fest quer (beim Sprung-Start reißt das Seil einen auch quer weg)
		f_long = -40.0 * vl
		f_lat = (-40.0 if _yanked else -500.0) * vs
	else:
		var plow := (1.0 - clampf(speed / PLANE_SPEED, 0.0, 1.0)) * PLOW_DRAG
		f_long = -(DRAG_QUAD * vl * absf(vl) + (DRAG_LIN + plow) * vl)
		# Kante belasten (W): Brett hält quer fester. Kante lösen (S): Brett liegt flach
		# und rutscht quer weg = Driften.
		var grip_mult := 1.0 + 0.9 * _edge - 0.75 * _release
		f_lat = -(GRIP_QUAD * grip_mult * vs * absf(vs) + (GRIP_LIN * grip_mult + plow) * vs)
	slip = vs
	# ohne Seil: Brett verliert schnell den Auftrieb, man sinkt nach 2–3 s ein
	if not attached and not on_dock:
		f_long -= 0.9 * MASS * vl

	# Glattes Plastik (Pyramid oben, Transition): kein Slide, man rutscht in der bisherigen
	# Richtung weiter und kann nicht lenken
	var slick_part := features.part_at(pos.x, pos.z) if (features and on_feature) else null
	var slick := slick_part != null and slick_part.is_slick_at(pos)
	# Treppe (6-Stair Pool): nur im Drift (Strg) befahrbar, hoch wie runter – dann glatt wie die Ollie Box
	if slick_part and slick_part.type == "stairs" and not autopilot and _release <= 0.5:
		crash(tr("Treppe nur im Drift!"))
		return
	_track_stairs(slick_part)
	var dir_before := Vector3(vel.x, 0.0, vel.z).normalized()
	# Driften (Strg): die Kante ist gelöst – keine Kante greift, also ändert Lenken die Fahrt-
	# richtung nicht: man rutscht weiter, nur der Seilzug zieht einen (sonst würde das Seil
	# überdehnt und die Handle aus der Hand gerissen). Das Brett lässt sich frei drehen, und weil
	# es flach aufliegt, bremst das Wasser weniger (leicht schneller).
	var drift := _release > 0.5 and not autopilot and attached and not on_feature and not on_dock and speed > 2.0
	drifting = drift
	# das Becken eines Pools zählt wie ein Feature: dort läuft die Kombination auch ohne Drift weiter
	var in_pool := water.pool_level(pos.x, pos.z) > FeaturePart.NONE
	_water_seen = 1 if on_feature else (4 if in_pool else (2 if drift else 3))
	var force := Vector3(rope.x, 0.0, rope.z) + f * f_long + r * f_lat
	# Drift-Press: weiter Drift (Momentum bleibt), das Brett lässt sich drehen. Das Ende im Wasser
	# bremst (DPRESS_DRAG) – je weiter das Brett quer zur Fahrtrichtung steht (Drift-Winkel), desto weniger; ab
	# DPRESS_FALL_ANG reißt es einen um. Man muss also mit ←/→ den Winkel halten.
	_update_travel_smooth(delta)
	var dp_hold := smoothstep(0.2, 0.8, absf(_dpress_vis)) if drift else 0.0
	dpress_angle = _drift_angle() if dp_hold > 0.0 else 0.0
	# Erlaubter Winkel: unter DPRESS_SPEED nur bis zum Anfang des Sweet Spots (man kommt nicht hinein bzw. fällt
	# heraus = Sturz), ab DPRESS_SPEED bis zur Grenze; dazwischen ein schmaler Übergang
	var sweet_start := maxf(DPRESS_FALL_ANG - DPRESS_SWEET, 0.0)
	var band := maxf(DPRESS_SPEED_BAND, 0.01)
	dpress_allowed = lerpf(sweet_start, DPRESS_FALL_ANG, clampf((speed - (DPRESS_SPEED - band)) / band, 0.0, 1.0))
	if dp_hold > 0.5 and dpress_angle > dpress_allowed and speed > DPRESS_CRASH_MIN:   # langsam verkantet nichts
		crash(tr("Drift-Press zu quer gedriftet!"))
		return
	# Sweet Spot: fest die letzten DPRESS_SWEET vor der Grenze DPRESS_FALL_ANG – dort bremst der Press nicht,
	# darunter linear mehr. Er wandert nicht mit dem Tempo: wer zu langsam ist (erlaubt weniger), kommt nicht hinein.
	var dp_free := maxf(DPRESS_FALL_ANG - DPRESS_SWEET, 0.0)
	var dp_drag := DPRESS_DRAG * dp_hold * (clampf(1.0 - dpress_angle / dp_free, 0.0, 1.0) if dp_free > 0.01 else 0.0)
	dpress_drag_now = dp_drag
	if drift:
		var drag := (DRAG_QUAD * speed * speed + DRAG_LIN * speed) * (DRIFT_DRAG + dp_drag)
		force = -dir_before * drag
	vel.x += force.x / MASS * delta
	vel.z += force.z / MASS * delta
	if drift:
		_drift_rope(delta)
	else:
		_drift_len = -1.0
	if _brace:
		vel.x = 0.0                    # Sprung-Start: Fersen gegen den Steg gestemmt
		vel.z = 0.0
	if slick and not drift and dir_before != Vector3.ZERO:
		var keep := dir_before * maxf(Vector3(vel.x, 0.0, vel.z).dot(dir_before), 0.0)
		vel.x = keep.x
		vel.z = keep.z
	elif on_feature:
		_slide_lock(delta)

	# Lenken über die Kante (im Drift dreht sich damit nur das Brett, die Fahrtrichtung bleibt)
	# flaches (driftendes) Brett lässt sich schneller herumdrehen, belastete Kante zieht weite Bögen
	var turn := TURN_RATE * clampf(0.6 + speed / 7.0, 0.6, 1.4) * (1.0 + DRIFT_SPIN * _release * (1.0 - dp_hold) - 0.3 * _edge) * lerpf(1.0, DPRESS_TURN, dp_hold)   # im Press: langsam zum Justieren
	var rail := slick_part if slick_part else (features.part_at(pos.x, pos.z) if (features and on_feature) else null)
	var sliding := rail != null and rail.is_slide() and not slick and not rail.on_ramp(pos)
	if slick:
		turn = 0.0          # auf glattem Plastik greift keine Kante – lenken geht nicht
	elif sliding:
		turn = 0.0          # auf dem Slider rastet das Brett ein (_slide_orient)
		_slide_orient(rail, delta)
	elif on_feature:
		turn = SLIDE_TURN   # auf dem Feature dreht man das Brett frei und schnell
	if not sliding:
		_on_slider = false
	yaw -= _steer * turn * delta
	# Wasserstart: solange das Brett nicht gleitet, dreht es sich in Zugrichtung
	if speed < 2.5 and tension > 30.0 and not on_feature and not _brace and not _yanked:
		var target := _aligned_yaw(atan2(-rope_dir.x, -rope_dir.z))
		yaw = lerp_angle(yaw, target, (1.0 - speed / 2.5) * 2.0 * delta)

	var old_y := pos.y
	var old_pos := pos
	pos.x += vel.x * delta
	pos.z += vel.z * delta
	if _obstacle_height(pos.x, pos.z, true) > old_y + 0.15:
		if _in_dock(pos.x, pos.z):
			crash(tr("Gegen den Steg!"))
			return
		if not _wall_save(old_pos):
			crash(tr("Gegen %s gefahren!") % _part_name(pos.x, pos.z))
			return

	# Höhe folgt der Oberfläche – fällt sie schneller weg als die Schwerkraft zieht
	# (Kicker-Kante, Wellenkamm), hebt der Fahrer ab.
	var surf := _board_surface()
	var ay := -GRAVITY + rope.y / MASS
	var y_ball := old_y + vel.y * delta + 0.5 * ay * delta * delta
	# Abheben: Kante/Kamm wirft hoch, oder man rutscht über das Ende eines Features hinaus
	# Abheben, wenn man deutlich schneller steigt als die Fläche unter einem (LIFT_TOL) – nicht über einen festen
	# Abstand je Physik-Schritt: der hing von der Bildrate ab, und seitlich auf die runde Pipe kam man nie los
	var surf_vy := (surf - old_y) / delta
	if y_ball > surf + 0.005 and ((vel.y > 0.8 and vel.y - surf_vy > LIFT_TOL) or surf < old_y - 0.2):
		pos.y = y_ball
		vel.y += ay * delta
		var lip := _lip_slope(delta)
		if lip > 0.05:
			# über die Kante: die Schräge wirft proportional zu ihrer (gemittelten) Steigung und dem Tempo
			vel.y = _kick_vy(lip) + (_ground_feat.rise(pos) if _ground_feat else 0.0)
		elif vel.y > 0.0:
			vel.y *= 0.85                 # Rampe wirft etwas flacher ab
		_enter_air()
	else:
		# begrenzt, damit Kanten in der Oberfläche keine Katapult-Sprünge erzeugen
		vel.y = lerpf(vel.y, clampf((surf - old_y) / delta, -4.0, 4.0), 0.5)
		pos.y = surf

	_trail_ok = not on_dock and not on_feature
	if not on_dock and not on_feature:
		water.emit_wake(pos, clampf(speed / 8.0, 0.0, 1.2), delta, get_instance_id())
	_track_slide(delta, on_feature and not slick)


## Einloggen auf dem Slider: Solange die Fahrtrichtung nur wenig von der Längsachse des Features
## abweicht, richtet das System sie aus und zieht zur Slide-Spur (Auto-Rutschen). Erst bei
## großem Winkel (z. B. starker seitlicher Seilzug) rutscht man ab. Die Brettstellung (quer für
## den Boardslide) bleibt frei.
func _slide_lock(delta: float) -> void:
	if not assist_lock:
		return
	var part := features.part_at(pos.x, pos.z) if features else null
	if part == null or not part.is_slide() or part.on_ramp(pos):
		return
	var vh := Vector3(vel.x, 0.0, vel.z)
	var sp := vh.length()
	if sp < 0.5:
		return
	var ax := part.lock_axis()
	var along := vh.dot(ax)
	if absf(along) / sp < cos(LOCK_ANGLE):
		return
	var dir := ax * signf(along)
	var lateral := vh - dir * vh.dot(dir)
	vh -= lateral * minf(LOCK_RATE * delta, 1.0)
	vel.x = vh.x
	vel.z = vh.z
	var corr := part.lock_offset(pos) * minf(LOCK_PULL * delta, 1.0)
	pos.x += corr.x
	pos.z += corr.z


## Brettstellung auf dem Slider: beim Draufkommen in die nächste Stellung einrasten (eher quer ->
## Boardslide, eher längs -> 50-50), danach mit ←/→ (Handy: deutlich neigen) in 90°-Schritten
## umspringen (Boardslide <-> 50-50). Das Brett dreht zügig in die Zielstellung.
func _slide_orient(rail: FeaturePart, delta: float) -> void:
	var ax := rail.lock_axis()
	var axis_yaw := atan2(-ax.x, -ax.z)
	if not _on_slider:
		_on_slider = true
		_steer_armed = absf(_steer) < 0.3
		var a := absf(wrapf(yaw - axis_yaw, -PI, PI))
		if a > PI * 0.5:
			a = PI - a                    # Twin-Tip: vorwärts/rückwärts egal
		var base: Array = [axis_yaw, axis_yaw + PI] if a <= SNAP_5050 else [axis_yaw + PI * 0.5, axis_yaw - PI * 0.5]
		var b0: float = base[0]
		var b1: float = base[1]
		_snap_yaw = b0 if absf(wrapf(yaw - b0, -PI, PI)) <= absf(wrapf(yaw - b1, -PI, PI)) else b1
		_snap_yaw = yaw + wrapf(_snap_yaw - yaw, -PI, PI)
	elif not autopilot and not _jump_held:   # beim Laden wählt ←/→ den Hop (Rail to Rail)
		if _steer_armed and absf(_steer) > 0.5:
			_snap_yaw -= signf(_steer) * PI * 0.5      # eine Vierteldrehung weiter
			_steer_armed = false
		elif absf(_steer) < 0.3:
			_steer_armed = true
	yaw = move_toward(yaw, _snap_yaw, SNAP_RATE * delta)


## Steht das Brett gerade quer zur Längsachse des Sliders (Boardslide)?
func _is_boardslide(rail: FeaturePart) -> bool:
	var ax := rail.lock_axis()
	return absf(forward().dot(ax)) < 0.7


## Boardslide vorwärts (Brust voran) = "BS ", rückwärts (Rücken voran) = "FS ". Nur für den Namen, gezählt wird beides gleich.
func _boardslide_way() -> String:
	return "BS " if (global_basis.x * _facing()).dot(vel) > 0.0 else "FS "


## Punkte für Slides: wer eine Weile auf Box/Rail/Pipe rutscht, bekommt sie beim Verlassen.
func _track_slide(delta: float, on_feature: bool) -> void:
	var part := features.part_at(pos.x, pos.z) if (features and on_feature) else null
	if part and part.is_slide() and not part.on_ramp(pos):     # Safety/Auffahrt zählt nicht als Slide
		if _slide_part and not part.same_module(_slide_part):
			_finish_slide()                    # direkt auf einen anderen Slider (Transfer): eigener Slide
		if _slide_time == 0.0:
			_slide_hop = _hop_landed           # Slide beginnt: kam man per Hop von einem anderen Slider?
			_xfer_chain = _xfer_chain + 1 if _slide_hop else 1
			_log("Slide-Beginn %s%s, Kette %d" % [part.display_name, " (Transfer)" if _slide_hop else "", _xfer_chain])
			_hop_landed = false
		_slide_time += delta
		_slide_part = part
		# Stellungen in der Reihenfolge merken (Boardslide / 50-50), Boardslide-Zeit zählen
		var stance := "Boardslide" if _is_boardslide(part) else "50-50"
		if _slide_seq.is_empty() or not _slide_seq[-1].ends_with(stance):
			if _slide_seq.is_empty() or _slide_time > 0.25:
				_slide_seq.append(_boardslide_way() + stance if stance == "Boardslide" else stance)
			else:
				_slide_seq[-1] = _boardslide_way() + stance if stance == "Boardslide" else stance        # Einrasten am Anfang zählt nicht als Wechsel
		var step := horizontal_speed() * delta
		_slide_dist += step
		if stance == "Boardslide":
			_bs_time += delta
			_bs_dist += step
		# ↑/↓ auf dem Slider: Nose- bzw. Tailpress
		if _pitch_in > 0.3:
			_press_nose_t += delta
		elif _pitch_in < -0.3:
			_press_tail_t += delta
		return
	_finish_slide()


## Slide zu Ende (Abgang oder direkt auf den nächsten Slider): Name und Punkte vergeben, Werte melden.
func _finish_slide() -> void:
	if _slide_part and _slide_time > 0.3:
		if _slide_seq.is_empty():
			_slide_seq.append("50-50")
		# Name aus der Folge der Stellungen, z. B. "BS Boardslide to 50-50 to FS Boardslide"
		var shown := _slide_seq.slice(maxi(_slide_seq.size() - 4, 0))
		var trick := " to ".join(shown)
		var switches := _slide_seq.size() - 1
		var press := 0.0
		if _press_nose_t > _slide_time * 0.5:
			trick = "Nosepress " + trick
			press = PRESS_BONUS
		elif _press_tail_t > _slide_time * 0.5:
			trick = "Tailpress " + trick
			press = PRESS_BONUS
		var bs_share := clampf(_bs_time / maxf(_slide_time, 0.01), 0.0, 1.0)
		var pts := (SLIDE_BASE + _slide_time * SLIDE_PER_S + BOARDSLIDE_BONUS * bs_share + press \
			+ SWITCH_BONUS * switches) * float(SLIDE_FACTOR.get(_slide_part.type, 1.0))
		if _slide_hop:
			trick = "Transfer " + trick         # Rail to Rail: vom Nachbar-Slider herübergesprungen
			pts += TRANSFER_BONUS
		# Pool: vom Beckenrand über die Safety ohne Absetzen auf den Ausgang
		var prev: FeaturePart = _last_slide["part"] if not _last_slide.is_empty() and is_instance_valid(_last_slide["part"]) else null
		var link := prev != null and prev.part_id == "_pool_coping" and _slide_part.part_id.begins_with("_6sp_") \
			and prev.row_index == _slide_part.row_index and prev.cable == _slide_part.cable \
			and _clock - _slide_time - float(_last_slide["t"]) < COPING_LINK_GAP
		var where := ("Pool Coping to " if link else "") + _slide_part.display_name
		var scored := _score_trick(trick + " – " + where, int(pts) + (COPING_LINK_POINTS if link else 0))
		if link:
			pool_trick.emit({"id": "coping_link", "name": where, "points": scored, "dist": float(_last_slide["dist"]) + _slide_dist})
		_last_slide = {"part": _slide_part, "dist": _slide_dist, "t": _clock}
		slide_ended.emit({"part": _slide_part, "time": _slide_time, "dist": _slide_dist,
			"dist_bs": _bs_dist, "dist_5050": _slide_dist - _bs_dist, "switches": switches,
			"press": maxf(_press_nose_t, _press_tail_t), "press_nose": _press_nose_t,
			"press_tail": _press_tail_t, "bs_share": bs_share, "transfer": _slide_hop, "chain": _xfer_chain})
		_log("Slide-Ende %s %.2f s, %.1f m%s, Kette %d" % [_slide_part.display_name, _slide_time, _slide_dist,
			" (Transfer)" if _slide_hop else "", _xfer_chain])
	elif _slide_part:
		_log("Slide-Ende %s %.2f s – zu kurz für Punkte (zählt in der Kette %d)" % [_slide_part.display_name, _slide_time, _xfer_chain])
	_drop_slide()


## Slide verwerfen, ohne ihn zu werten (Sturz, Neustart) – sonst wurde er nach dem Weiterfahren
## nachträglich gewertet, mit Aufschlag-Sound und Jubel vom letzten Versuch.
func _drop_slide() -> void:
	_slide_seq.clear()
	_bs_time = 0.0
	_slide_dist = 0.0
	_bs_dist = 0.0
	_slide_time = 0.0
	_press_nose_t = 0.0
	_press_tail_t = 0.0
	_slide_part = null
	_slide_hop = false


## Punkte von außen vergeben (z. B. für eine saubere Wende) – löst auch den Jubel aus.
## Trick werten: innerhalb einer Kombination (siehe _tick_combo)
## zählt jeder Trick mehrfach – der 2. doppelt, der 3. dreifach …
func _score_trick(trick_name: String, base: int) -> int:
	_combo += 1
	var pts := roundi(base * _combo * trick_bonus)
	if _combo > 1:
		if _via_pool:
			trick_name = "Pool Ride to " + trick_name     # durchs Becken weiter in der Kombination
		trick_name += "   Combo x%d" % _combo
	_via_pool = false
	score += pts
	trick_landed.emit(trick_name, pts)
	return pts


# ---------------------------------------------------------------- 6-Stair Pool

func _pool_reset() -> void:
	_launch_feat = null
	_launch_pool = null
	_stairs_part = null
	_stairs_from = ""
	_last_slide = {}


## Treppe im Drift: von oben (Becken) nach unten (See) = Stair Drift, von unten ins Becken = Stair Climb.
## Gewertet beim Verlassen der Treppe auf der anderen Seite.
func _track_stairs(sp: FeaturePart) -> void:
	if sp and sp.type == "stairs":
		if _stairs_part == null:
			_stairs_part = sp
			_stairs_from = "top" if sp.to_uv(pos).x < 0.0 else "bottom"
		return
	if _stairs_part == null or not is_instance_valid(_stairs_part):
		_stairs_part = null
		return
	var in_pool := water.pool_level(pos.x, pos.z) > FeaturePart.NONE
	var to := "top" if in_pool else ("bottom" if _stairs_part.to_uv(pos).x > 0.0 else "")
	var from := _stairs_from
	_stairs_part = null
	_stairs_from = ""
	if to == "" or to == from:
		return
	var up := to == "top"
	var trick := "Stair Climb" if up else "Stair Drift"
	var pts := _score_trick(trick, STAIR_CLIMB_POINTS if up else STAIR_DRIFT_POINTS)
	pool_trick.emit({"id": "stair_up" if up else "stair_down", "name": trick, "points": pts, "speed": horizontal_speed() * 3.6})


## Sprung am Pool: "drop" (von der Rampe ins Becken), "gap" (von der Rampe über das ganze Becken),
## "stair_gap" (aus dem Becken über die Treppe in den See) oder "".
func _pool_jump(on_feature: bool) -> String:
	if features == null:
		return ""
	if _launch_feat and is_instance_valid(_launch_feat) and _launch_feat.part_id == "_pool_ramp":
		var pool := features.pool_of(_launch_feat)
		if pool == null:
			return ""
		if pool.contains(pos.x, pos.z):
			return "drop"
		var uv := pool.to_uv(pos)
		if uv.x > pool.length * 0.5 and absf(uv.y) < pool.width * 0.5 + 0.6:
			return "gap"
		return ""
	if _launch_pool and is_instance_valid(_launch_pool) and not on_feature and not _launch_pool.contains(pos.x, pos.z):
		if _launch_pool.to_uv(pos).x > features.pool_stairs_end(_launch_pool):
			return "stair_gap"
	return ""


## Kombination nur auf Features: sobald man normal aufs Wasser kommt, ist sie vorbei (der Trick davor ist
## schon gewertet, auch der Sprung vom Feature ins Wasser). Auf dem Wasser springen gibt also nur einzelne
## Tricks; ein Sprung aus dem Wasser auf ein Feature beginnt eine Kombination. Ausnahme: vom Feature im Drift
## aufs Wasser (gelandet oder abgefahren) – solange man ohne Absetzen weiterdriftet, läuft sie bis zum
## nächsten Feature weiter.
func _tick_combo() -> void:
	var seen := _water_seen
	_water_seen = 0
	if seen == 1:
		_combo_feat = true
	elif seen == 4:
		_combo_feat = true
		_via_pool = _combo > 0
	elif seen == 3 or (seen == 2 and (not _combo_feat or _combo == 0)):
		_combo_feat = false
		_via_pool = false
		if _slide_part == null:
			_combo = 0


func award(trick_name: String, points: int) -> void:
	score += points
	trick_landed.emit(trick_name, points)


## Rutscht der Fahrer gerade auf einem Slider (Auffahrt und glatte Flächen zählen nicht)?
func is_sliding() -> bool:
	return _slide_part != null and mode == Mode.WATER


## Feature unter dem Brett, auch Auffahrt, Kicker und glatte Flächen (nur für den Ton).
func feature_under() -> FeaturePart:
	return _ground_feat if mode == Mode.WATER and _prev_on_feature and is_instance_valid(_ground_feat) else null


## Sichtbarer Press auf dem Slider: + Nose, - Tail (nur für den Ton).
func press_shown() -> float:
	return _press_vis


func _part_name(x: float, z: float) -> String:
	var p := features.part_at(x, z) if features else null
	if p == null:
		return tr("das Hindernis")
	return (p.article + " " if Loc.is_de() else "") + tr(p.display_name)     # Artikel nur im Deutschen


## Die gerade gedrückte Sprungtaste (Leertaste/Finger) startete etwas anderes -> kein Sprung daraus.
func block_jump() -> void:
	_jump_block = true
	_load = 0.0


## Test: voll aufgeladen abspringen.
func test_jump() -> void:
	_load = 1.0
	_pop()
	_load = 0.0


func _pop() -> void:
	# Raley nur mit viel Seilzug, voll aufgeladen und kein Feature voraus
	# (wer schräg auf ein Feature springt, macht einen normalen Sprung)
	var fast := tension_smooth >= RALEY_TENSION and _load >= RALEY_LOAD and attached \
		and not (features and _feature_ahead())
	var lift := POP_BASE + POP_LOAD * _load + POP_ROPE * clampf((tension_smooth - 150.0) / 600.0, 0.0, 1.0)
	lift *= clampf(horizontal_speed() / 6.0, 0.3, 1.0) * POP_SCALE
	if fast:
		# Raley: Höhe aus dem Seilzug über der Schwelle, dazu das Tempo (auf den vollen Sprung obendrauf)
		lift = minf(lift + RALEY_ROPE * (tension_smooth - RALEY_TENSION) / 1000.0
			+ RALEY_PER_SPEED * horizontal_speed(), RALEY_MAX_VY)
	# Auf der Schräge (Kicker, Wedge, Safety, Bump): Höhen addieren – Wurfhöhe der Kante, anteilig wie weit
	# oben man abspringt (stufenlos: ganz vorne kaum, an der Kante voll), plus die Sprunghöhe (Ladung + Tempo)
	var lip := _ramp_lip() if _slope_here() > 0.05 else []
	var rise := _ground_feat.rise(pos) if is_instance_valid(_ground_feat) else 0.0      # das Feature schwimmt: steigt es gerade, wirft es mit
	if not lip.is_empty():
		var kick := _kick_vy(float(lip[1]))
		var part_up := clampf(pos.y / maxf(float(lip[0]), 0.1), 0.0, 1.0)
		var jump := POP_ON_KICK * lift * maxf(1.0, horizontal_speed() / KICK_POP_SPEED)
		# nie schwächer als ein Ollie
		vel.y = maxf(sqrt(part_up * kick * kick + jump * jump), lift) + rise
	else:
		var up := maxf(vel.y - rise, 0.0)
		vel.y = maxf(up, lift) + POP_ON_RAMP * minf(up, lift) + rise
	_enter_air()
	_popped = true
	_spin_lead = _lead_foot()
	_prepress = false                 # abgesprungen: ↑/↓ heißt wieder Rolle (oder Press vormerken, s. _step_air)
	if _hop_side != 0.0 and _slide_part != null and (not autopilot or test_hop != 0.0) and not fast:
		_hop(_hop_side)
	elif _slide_part != null:
		_log("Absprung vom Slide %s ohne Seite (←/→ beim Laden) = kein Hop" % _slide_part.display_name)
	else:
		_log("Absprung" + ((" von " + _launch_feat.display_name + " (nicht im Slide)") if _launch_feat else ""))
	if fast:
		_raley = true
		var side := rope_dir.dot(right())
		_raley_side = -signf(side) if absf(side) > 0.05 else -1.0
		_raley_toe = side * _facing() < -0.05
		_raley_lead = -1.0 if vel.dot(forward()) < 0.0 else 1.0
		_rel_on = not _raley_toe and _jump_start == "" and _launch_feat == null
		_rel_from = pos
		_rel_gap = Vector3.ZERO
		_rel_gap_prev = Vector3.ZERO
		_rel_cut = 0.0
		_rel_low = NAN
		_rel_y = 0.0
	jumped.emit({"raley": fast, "tension": tension_smooth, "speed": horizontal_speed(), "load": _load, "vy": vel.y})


## Welcher Fuß führt: +1 der linke (Regular), -1 der rechte (Goofy). Rückwärts (switch) führt der andere;
## steht das Brett quer (Raley Start vom Steg), zählt die Stance.
func _lead_foot() -> float:
	var vh := Vector3(vel.x, 0.0, vel.z)
	var sw := vh.length() > 0.5 and vh.normalized().dot(forward()) < -0.5
	return -_facing() if sw else _facing()


## Sprung-Haltung (Raley-Schwung, Überschlag, Press) sofort zurücksetzen – nach Sturz, Absaufen
## oder Neustart darf die Figur nicht verdreht bleiben.
func _clear_air_pose() -> void:
	_absorb = 0.0
	_raley = false
	_raley_ang = 0.0
	_invert = ""
	_iback_t = -1.0
	_iback_vis = 0.0
	_raley_cut = false
	_sbend_p = 0.0
	_sbend_vis = 0.0
	_raley_toe = false
	_toeray_p = 0.0
	_toeray_vis = 0.0
	_gate_swing = 0.0
	_gate_roll = 0.0
	_flip = 0.0
	_prepress = false
	_tuck = 0.0
	_head_back = 0.0
	_press_vis = 0.0
	_press_bs_vis = 0.0
	_tail_t = 0.0
	_board_t = 0.0
	_press_back = 0.0
	_board_w = 0.0
	_dpress_vis = 0.0
	_jump_start = ""
	_nolli_vis = 0.0


## Debug-Protokoll (F3, `TrickLog`), nur der Spieler.
func _log(text: String) -> void:
	if not is_npc:
		TrickLog.add(text)


## Rail to Rail: seitlicher Absprung vom Slider (←/→ beim Laden). Steht auf dieser Seite ein Nachbar-Slider,
## wird die Seitwärtsgeschwindigkeit so gewählt, dass man bei der Landung auf seiner Linie ankommt
## (Hop-Hilfe wie das Einloggen); sonst ein kleiner Hop. Die Fangzone des eigenen Sliders zählt in diesem Flug nicht.
func _hop(side: float) -> void:
	var vh := Vector3(vel.x, 0.0, vel.z)
	var travel := vh.normalized() if vh.length() > 0.5 else forward()
	var dir := travel.cross(Vector3.UP) * side          # rechts bzw. links in Fahrtrichtung
	var v := HOP_SPEED
	var target := _hop_target(_slide_part, travel, dir)
	if target != Vector3.INF:
		var d := (target - pos).dot(dir)
		var t := (vel.y + sqrt(maxf(vel.y * vel.y + 2.0 * GRAVITY * (pos.y - target.y), 0.0))) / GRAVITY
		v = clampf(d / maxf(t, 0.2), HOP_SPEED * 0.5, HOP_MAX)
	vel += dir * v
	_hop_dir = dir
	_hop_from = _slide_part
	_hop_steer_lock = true
	_log("Hop von %s nach %s, %s, quer %.1f m/s" % [_slide_part.display_name, "rechts" if side > 0.0 else "links",
		"Ziel-Slider gefunden" if target != Vector3.INF else "kein Ziel in Reichweite", v])


## Nächster Slider auf der Hop-Seite (Punkt auf seiner Slide-Linie etwa dort, wo man herunterkommt), sonst INF.
func _hop_target(from: FeaturePart, travel: Vector3, dir: Vector3) -> Vector3:
	if features == null:
		return Vector3.INF
	var ahead := pos + travel * horizontal_speed() * 0.45
	var best := Vector3.INF
	var best_d := HOP_RANGE
	for p: FeaturePart in features.parts:
		if not p.can_catch() or (from != null and p.same_module(from)):
			continue
		var q := p.line_point(ahead)
		if q == Vector3.INF:
			continue
		var d := (q - pos).dot(dir)
		if d > 0.3 and d < best_d and absf((q - ahead).dot(travel)) < 1.0:
			best_d = d
			best = q
	return best


func _enter_air() -> void:
	_launch_kind = _ground_kind
	_launch_feat = _ground_feat
	_launch_pool = features.pool_zone_at(pos.x, pos.z) if (features and water.pool_level(pos.x, pos.z) > FeaturePart.NONE) else null
	_launch_pos = pos
	_air_top = pos.y
	_stairs_part = null                # von der Treppe abgesprungen: zählt nicht als Stair Drift
	_prev_on_feature = false
	_on_slider = false          # Landung auf demselben Slider rastet neu ein (sonst dreht die Luft-Drehung zurück)
	mode = Mode.AIR
	air_time = 0.0
	_spin_accum = 0.0
	_turn = 0.0
	_turn_on = false
	_raley = false
	_rel_on = false
	_invert = ""
	_iback_t = -1.0
	_raley_cut = false
	_raley_toe = false
	_sbend_p = 0.0
	_toeray_p = 0.0
	_popped = false
	_catch_part = null
	_hop_from = null
	_hop_dir = Vector3.ZERO
	_hop_steer_lock = false
	_flip = 0.0
	_flip_lock = false              # ↑/↓ vom Press beim Abspringen gehalten: gleich Rolle (Sprung-Start sperrt selbst)
	# ohne Absprung übers Ende des Sliders gerutscht: der Press bleibt (keine Rolle, die nicht mehr fertig würde);
	# springt man ab, nimmt _pop() das zurück
	_prepress = absf(_pitch_in) > 0.1 and _ground_kind == "feature"
	_prepress_t = 0.0


func _step_air(delta: float, rope: Vector3) -> void:
	var drag := -vel * vel.length() * 0.3
	vel += (rope + drag) / MASS * delta
	vel.y -= GRAVITY * delta
	var old_obstacle := _obstacle_height(pos.x, pos.z, true)
	pos += vel * delta
	air_time += delta
	if _rel_on:
		_rel_from += vel * delta
		_rel_gap_prev = _rel_gap
		_rel_gap = Vector3(_rel_from.x - pos.x, 0.0, _rel_from.z - pos.z)
	_air_top = maxf(_air_top, pos.y)

	var old_yaw := yaw
	# Invert: ↑/↓ ganz am Anfang wählen S-Bend/Backroll (kein Überschlag); drehen erst, wenn fast fertig
	var phase := _air_phase() if _raley else 0.0
	# (wer ↑/↓ beim Abheben noch hält, z. B. ↓ vom Raley Start, muss erst loslassen)
	if _flip_lock and absf(_pitch_in) <= 0.1:
		_flip_lock = false
	if _raley and _invert == "" and phase < INVERT_PICK and absf(_pitch_in) > 0.1 and not _flip_lock:
		_invert = "sbend" if _pitch_in > 0.0 else "backroll"
		if _invert == "backroll":
			_iback_t = _iback_pop_t()          # erst in der Luft gewählt: Clip ab dem Absprung-Bild (kein Raley-Schwung)
	if _invert == "backroll" and _iback_t >= 0.0:
		_iback_t += delta * IBACK_SPEED * (IBACK_FAST if _iback_t < _iback_len() * 0.5 else 1.0)
	# ←/→ nach der Streckung (S-Bend: nach der Längsdrehung) bricht den Schwung ab, gedreht wird erst aufrecht
	var stretched := phase >= (SBEND_CUT if _invert == "sbend" else RALEY_STRETCH)
	if _raley and _invert != "backroll" and (absf(_steer) > 0.1 or _quick_spin != 0.0) and stretched:
		_raley_cut = true
	var upright := _gate_swing < RALEY_SPIN_ANG and (_invert != "sbend" or _gate_roll > TAU - 0.3)   # S-Bend erst ganz herumgedreht
	var can_spin := not _raley or phase >= INVERT_SPIN_RALEY or (_raley_cut and upright)
	if _invert == "backroll":
		can_spin = _iback_t >= _iback_len() * INVERT_SPIN_BACK
	spin_free = can_spin
	cut_free = _raley and _invert != "backroll" and stretched
	if _hop_steer_lock and absf(_steer) < 0.3:
		_hop_steer_lock = false             # ←/→ vom Hop losgelassen: ab jetzt dreht es wieder
	if _hop_steer_lock:
		can_spin = false
	var way := atan2(-vel.x, -vel.z) if Vector2(vel.x, vel.z).length() > 1.0 else _turn_way
	if not _turn_on and can_spin and (_quick_spin != 0.0 or absf(_steer) > 0.1):
		_turn_on = true
		_turn_way = way
	if _quick_spin != 0.0 and can_spin:
		# L1/R1: halbe Drehung am Stück; beim Invert nur normales Drehtempo (313 bleibt schwer)
		var rate := SPIN_RATE if _raley else QUICK_SPIN_RATE
		var step := signf(_quick_spin) * minf(absf(_quick_spin), rate * delta)
		yaw += step
		_quick_spin -= step
	elif absf(_steer) > 0.1 and can_spin:
		yaw -= _steer * SPIN_RATE * delta
	else:
		var vh := Vector3(vel.x, 0.0, vel.z)
		# Brett dreht zur Flugrichtung zurück – aber nicht, wenn man auf einen Slider zufliegt: dort
		# soll eine Vierteldrehung (Boardslide) stehen bleiben, das Einrasten macht die Landung
		# Raley Start: das Brett bleibt quer, solange der Körper um den Griff schwingt
		var raley_start := _jump_start == "raley" and _air_phase() < DOCK_RALEY_PHASE
		if vh.length() > 1.0 and not raley_start and (autopilot or not (features and features.slider_ahead(pos, vh, AIR_ASSIST_SLIDER))):
			yaw = rotate_toward(yaw, _aligned_yaw(atan2(-vh.x, -vh.z)), AIR_ASSIST * delta)
	_spin_accum += wrapf(yaw - old_yaw, -PI, PI)
	# Nur die eigene Drehung zählt: dass sich das Brett nach dem Absprung von selbst zur Flugrichtung ausrichtet und die Bahn
	# am Seil einen Bogen macht, hat früher mitgezählt und aus einer 360 eine 180 gemacht
	if _turn_on:
		_turn += wrapf(yaw - old_yaw, -PI, PI) - wrapf(way - _turn_way, -PI, PI)
		_turn_way = way
	# ↑/↓: Frontroll/Backroll (Überschlag um die Brettlängsachse). Losgelassen läuft die
	# Drehung zur nächsten ganzen Umdrehung aus (bzw. zurück, wenn kaum angefangen).
	if _flip_lock and absf(_pitch_in) <= 0.1:
		_flip_lock = false
	# Press vormerken: endet der Flug gleich auf einem Slider und reicht die Zeit nicht mehr für die
	# (restliche) Rolle, heißt ↑/↓ „gleich pressen“ – eine kaum angefangene Rolle wird zurückgenommen,
	# bis zum Loslassen gibt es keine. Fliegt man ins Wasser oder lange genug, bleibt es die Rolle.
	if absf(_pitch_in) <= 0.1:
		_prepress = false
		_prepress_t = 0.0
	elif not _raley and not _flip_lock and not _prepress and absf(_flip) < FLIP_PRESS_MAX and not autopilot:
		_prepress_t -= delta
		if _prepress_t <= 0.0:
			_prepress_t = PREPRESS_EVERY
			var t_land := _slider_landing_time(rope.y / MASS - GRAVITY)
			_prepress = t_land >= 0.0 and t_land < (TAU - FLIP_LAND_TOL - absf(_flip)) / FLIP_RATE * PREPRESS_MARGIN
	if _raley:
		pass                                   # Invert: ↑/↓ wählen oben die Variante, kein Überschlag
	elif _prepress:
		_flip = move_toward(_flip, 0.0, FLIP_RATE * 1.5 * delta)
	elif absf(_pitch_in) > 0.1 and not _flip_lock:
		_flip += _pitch_in * FLIP_RATE * delta
	elif assist_flip:
		_flip = move_toward(_flip, roundf(_flip / TAU) * TAU, FLIP_RATE * 0.7 * delta)

	# Fangzone eines Sliders: im Sinkflug neben/knapp unter dem Rail -> sanft auf die
	# Slide-Linie gleiten (seitlich und nach oben), dann wie eine Landung auf dem Feature
	if _catch_glide(delta):
		return

	# Seitlich gegen ein Feature geflogen? Nur wenn man von außen hineinfliegt –
	# wer schon darüber ist (z. B. seitlich vom Rail fällt), landet stattdessen.
	var obstacle := _obstacle_height(pos.x, pos.z, true)
	if obstacle > pos.y + 0.35 and old_obstacle < obstacle - 0.3:
		crash(tr("Gegen %s gefahren!") % _part_name(pos.x, pos.z))
		return
	var surf := _board_surface()
	if pos.y <= surf and vel.y <= 0.0:
		_land(surf)


## Steigung (dh/ds) der Rampe direkt hinter der Kante, über die man gerade abhebt; 0 wenn
## man nicht von einer Rampe/Auffahrt kommt (z. B. am Ende eines Sliders herunterfällt).
func _lip_slope(delta: float) -> float:
	var v := Vector3(vel.x, 0.0, vel.z)
	if v.length() < 1.0:
		return 0.0
	var dir := v.normalized()
	var p := pos - v * delta              # Stelle vor diesem Schritt (noch auf der Kante)
	var h0 := _obstacle_height(p.x - dir.x * 0.05, p.z - dir.z * 0.05)
	if h0 < 0.2:
		return 0.0
	return _mean_slope(p - dir * 0.05, dir, h0)


## Steigung über LIP_SPAN (ca. Brettlänge) bis zur Stelle edge mit Höhe h0, rückwärts gegen dir; Wasser zählt als 0.
func _mean_slope(edge: Vector3, dir: Vector3, h0: float) -> float:
	var b := edge - dir * LIP_SPAN
	var h1 := maxf(_obstacle_height(b.x, b.z), 0.0)
	return maxf((h0 - h1) / LIP_SPAN, 0.0)


## Kante der Schräge, auf der man gerade hochfährt: [Höhe, gemittelte Steigung davor]; [] wenn keine.
## Sucht in Fahrtrichtung, solange es weiter ansteigt (Kicker-Kante, Ende einer Safety, Bump-Oberseite).
func _ramp_lip() -> Array:
	var v := Vector3(vel.x, 0.0, vel.z)
	if v.length() < 1.0 or features == null:
		return []
	var dir := v.normalized()
	var p := pos
	var h := _obstacle_height(p.x, p.z)
	var k := 0.0
	while k < 10.0:
		var q := p + dir * 0.1
		var hq := _obstacle_height(q.x, q.z)
		if hq <= h + 0.002:
			break
		p = q
		h = hq
		k += 0.1
	if h < 0.2:
		return []
	return [h, _mean_slope(p, dir, h)]


## Wurf einer Kante (Steiggeschwindigkeit) aus ihrer (gemittelten) Steigung und dem Tempo – proportional. 0 = keine.
func _kick_vy(slope: float) -> float:
	if slope <= 0.05:
		return 0.0
	return clampf(horizontal_speed() * slope * RAMP_LAUNCH, 0.0, KICK_MAX_VY)


## Steigung der Rampe unter dem Brett in Fahrtrichtung (0 = keine/flach/abwärts).
func _slope_here() -> float:
	var v := Vector3(vel.x, 0.0, vel.z)
	if v.length() < 1.0 or features == null:
		return 0.0
	var dir := v.normalized()
	var a := pos + dir * 0.15
	var b := pos - dir * 0.15
	var h0 := _obstacle_height(a.x, a.z)
	var h1 := _obstacle_height(b.x, b.z)
	if h1 < 0.1 and h0 < 0.1:
		return 0.0
	return maxf((h0 - h1) / 0.3, 0.0)


## Wohin führt der Flug? Wurfbahn ab jetzt mit der jetzigen Steigbeschleunigung ay (Schwerkraft + Seil),
## waagrecht geradeaus, bis zum Aufsetzen.
## Zeit bis zur Landung auf einem Slider (Fangzone oder Slide-Fläche), -1 = landet woanders
## (Wasser, Kicker, Safety, glattes Plastik) oder erst später als PREPRESS_LOOK.
func _slider_landing_time(ay: float) -> float:
	if features == null:
		return -1.0
	if _catch_part != null:
		return 0.0                          # gleitet schon aufs Rail
	var p := pos
	var v := vel
	var t := 0.0
	while t <= PREPRESS_LOOK:
		if v.y < 0.5 and assist_lock and not features.catch_at(p, _hop_from).is_empty():
			return t
		var obstacle := _obstacle_height(p.x, p.z)
		if v.y <= 0.0 and p.y <= maxf(water.height_at(p.x, p.z, 1.0), obstacle):
			var part := features.part_at(p.x, p.z)
			if part and obstacle > p.y - 0.3 and part.is_slide() and not part.on_ramp(p) and not part.is_slick_at(p):
				return t
			return -1.0
		v.y += ay * PREPRESS_DT
		p += v * PREPRESS_DT
		t += PREPRESS_DT
	return -1.0


## Fangzone: sobald man hineinfällt, beginnt der Slide sofort (Physik steht auf der Slide-Linie: Sound, Punkte,
## Press, Umspringen, Absprung/Hop gehen gleich). Nur die Figur gleitet noch sichtbar hinein (_catch_offset):
## seitlich eine weiche Kurve aus dem eigenen Seitwärtstempo, in der Höhe aus dem Fall bzw. von unten hoch –
## so lange wie der Fall bis zur Oberkante, mindestens CATCH_SMOOTH. true = gefangen (dieses Bild erledigt).
func _catch_glide(_delta: float) -> bool:
	if features == null or not assist_lock:
		return false
	if vel.y > 0.5:                     # im Steigflug noch nicht fangen
		return false
	var hit := features.catch_at(pos, _hop_from)
	if hit.is_empty():
		return false
	var part: FeaturePart = hit[0]
	var t0: Vector3 = hit[1]
	_log("Fangzone %s%s" % [part.display_name, " (Auffahrt)" if part.on_ramp(pos) else ""])
	var ax := part.lock_axis()
	var lat := Vector3(vel.x, 0.0, vel.z)
	lat -= ax * lat.dot(ax)
	_cv_off0 = Vector3(pos.x - t0.x, 0.0, pos.z - t0.z)
	_cv_v = lat
	_cv_dy0 = pos.y - t0.y
	_cv_vy = vel.y if _cv_dy0 > 0.0 else maxf(vel.y, 0.0)
	var t_fall := 0.0
	if _cv_dy0 > 0.0:
		t_fall = (vel.y + sqrt(vel.y * vel.y + 2.0 * GRAVITY * _cv_dy0)) / GRAVITY
	else:
		t_fall = absf(_cv_dy0) * 1.5 / maxf(CATCH_RISE, 0.1)
	_cv_T = maxf(maxf(t_fall, CATCH_SMOOTH), _cv_off0.length() * 1.5 / maxf(CATCH_GLIDE, 0.1))
	_cv_t = 0.0
	vel.x -= lat.x                      # die Seitwärtsbewegung übernimmt jetzt die Figur (optisch)
	vel.z -= lat.z
	pos = t0
	_prev_pos = pos                     # kein Sprung in der Interpolation: den Weg zeigt _catch_offset
	_land(t0.y)
	return true


var _wave_lift := 0.0                # m: Figur hebt sich mit den sichtbaren Wellen (Wind, Blitzeinschläge) (nur Optik, pos bleibt)
var _dock_ride := FloatDock.Ride.new()     # auf dem schwimmenden Startdock hebt sich die Figur mit ihm
var _wave_on := 0.0                  # 0 in der Luft/auf Features … 1 auf dem Wasser


## Wind- und Blitzwellen (Water.wave_lift): die Figur schaukelt sichtbar mit, die Fahrphysik (pos, Seilzug, Absprung) merkt nichts davon.
func _step_wave_lift(delta: float) -> void:
	var on := mode != Mode.AIR and mode != Mode.CRASHED and not is_sliding() and not _in_dock(pos.x, pos.z) \
		and _obstacle_height(pos.x, pos.z) < pos.y - 0.05
	_wave_on = move_toward(_wave_on, 1.0 if on else 0.0, delta * 5.0)
	var h := 0.0
	if _wave_on > 0.0:
		# Mitte und beide Enden: das Brett liegt auf dem Kamm, statt hineinzuschneiden
		var f := forward() * 0.6
		h = water.wave_lift(pos.x, pos.z)
		if h != 0.0 and water.swell >= 1.0:
			h = maxf(h, maxf(water.wave_lift(pos.x + f.x, pos.z + f.z), water.wave_lift(pos.x - f.x, pos.z - f.z)))
	_wave_lift = h * smoothstep(0.0, 1.0, _wave_on) + _dock_ride.step(pos, mode != Mode.AIR and mode != Mode.CRASHED, delta)


## Zeit seit dem Absprung, wie sie gerade zu sehen ist.
func _rel_time() -> float:
	return maxf(air_time - (1.0 - Engine.get_physics_interpolation_fraction()) / float(Engine.physics_ticks_per_second), 0.0)


## Lösen beim Raley: 1 = die Figur ist noch auf dem Wasser, 0 = auf der Flugbahn der Physik.
func _rel_weight() -> float:
	if not _rel_on or mode != Mode.AIR:
		return 0.0
	var end := 1.0 - smoothstep(0.55, 0.75, _air_phase())         # kurzer Flug: zur Landung sicher auf der Flugbahn
	return end * (1.0 - smoothstep(0.0, 1.0, pow(clampf((_rel_time() - REL_WATER) / REL_UP, 0.0, 1.0), 0.5)))      # reißt gleich kräftig los, läuft weich aus


## Optischer Versatz beim Lösen (Welt): Höhe bis aufs Wasser zurück, waagrecht ohne den Seilruck beim Abheben.
func _rel_offset() -> Vector3:
	if not _rel_on or mode != Mode.AIR or _invert == "backroll":
		return Vector3.UP * _rel_y if mode != Mode.CRASHED else Vector3.ZERO
	var w := _rel_weight()
	var frac := Engine.get_physics_interpolation_fraction()
	var at := _prev_pos.lerp(pos, frac)
	var o := _rel_gap_prev.lerp(_rel_gap, frac) * w
	o.y = (water.height_at(at.x + o.x, at.z + o.z, 1.0) - at.y) * w      # ohne die eigene frische Heckwelle, wie in der Fahrphysik
	return o


## Optischer Versatz der Figur beim Hineingleiten (Welt), läuft zur Slide-Linie aus.
func _catch_offset() -> Vector3:
	if _cv_t < 0.0:
		return Vector3.ZERO
	var t := _cv_t - (1.0 - Engine.get_physics_interpolation_fraction()) / float(Engine.physics_ticks_per_second)
	var s := clampf(t / _cv_T, 0.0, 1.0)
	if s >= 1.0:
		return Vector3.ZERO
	var h0 := 2.0 * s * s * s - 3.0 * s * s + 1.0
	var h1 := (s * s * s - 2.0 * s * s + s) * _cv_T
	var o := _cv_off0 * h0 + _cv_v * h1
	o.y = _cv_dy0 * h0 + _cv_vy * h1
	return o


func _land(surf: float) -> void:
	var vh := Vector3(vel.x, 0.0, vel.z)
	# Auf einem Feature darf man quer landen (Boardslide), im Wasser nicht
	var on_feature := _obstacle_height(pos.x, pos.z) > 0.05 and _obstacle_height(pos.x, pos.z) >= surf - 0.02
	if not on_feature and vh.length() > 2.0 and absf(vh.normalized().dot(forward())) < cos(deg_to_rad(50.0)):
		if _release > 0.5 and not autopilot and attached:
			last_exit_drift = true          # quer gelandet, aber mit Drift: rutscht weiter
		else:
			crash(tr("Verkantet gelandet!"))
			return
	var landed_on := features.part_at(pos.x, pos.z) if (features and on_feature) else null
	if landed_on and landed_on.type == "ball":
		crash(tr("Auf dem Ball gelandet!"))      # auf dem runden Gummiball hält sich kein Brett
		return
	if vel.y < -11.0:
		crash(tr("Zu harte Landung!"))
		return
	if absf(wrapf(_flip, -PI, PI)) > FLIP_LAND_TOL:
		crash(tr("Überschlag nicht geschafft!"))
		return
	if _invert == "backroll" and _iback_t >= 0.0 and _iback_t < _iback_len() * IBACK_LAND_OK:
		crash(tr("Backroll nicht geschafft!"))      # noch mitten in der Rolle aufs Wasser
		return
	# Rail to Rail: aus dem Hop direkt auf einen anderen Slider = Transfer
	_hop_landed = _hop_from != null and landed_on != null and landed_on.is_slide() and not landed_on.on_ramp(pos) \
		and not landed_on.same_module(_hop_from)
	if landed_on:
		_log("Landung auf %s%s, %s" % [landed_on.display_name, " (Auffahrt)" if landed_on.on_ramp(pos) else "",
			"Transfer vorgemerkt" if _hop_landed else ("Hop vom selben Modul" if _hop_from else "kein Hop")])
	else:
		_log("Landung im Wasser" + (" – Hop ohne Ziel" if _hop_from else ""))
	_hop_from = null
	_hop_dir = Vector3.ZERO
	_hop_steer_lock = false
	if air_time > 0.25 and not on_feature:
		_land_splash(-vel.y, Vector3(vel.x, 0.0, vel.z))
	if air_time > 0.25:
		_absorb = LAND_TIME                  # Landung in den Knien abfedern, je härter, desto tiefer
		_absorb_amt = clampf(-vel.y / 6.0, 0.45, 0.9)
	pos.y = surf
	last_land_fall = -vel.y
	vel.y = 0.0
	vel.x *= 0.97
	vel.z *= 0.97
	mode = Mode.WATER
	if air_time > 0.25:
		touched_down.emit(last_land_fall)
	if air_time > 0.3 and _in_dock(pos.x, pos.z):
		landed_on_dock.emit()
	var half_turns := int(absf(_turn) / PI + 0.445)      # ab 100° eine 180, ab 280° eine 360: ein quer stehendes Brett gerade zu stellen ist keine Drehung
	var rolls := int(round(absf(_flip) / TAU))
	var flip_dir := signf(_flip)
	_flip = 0.0
	var jump_start := _jump_start
	_jump_start = ""
	var pool_id := _pool_jump(on_feature)
	_launch_feat = null
	_launch_pool = null
	if air_time > 0.5 or half_turns > 0 or rolls > 0 or jump_start != "" or pool_id != "":
		# Name aus den Teilen, z. B. "Raley 360", "Backroll", "Double Frontroll 180"
		var parts: Array[String] = []
		var pts := int(air_time * AIR_PER_S) + half_turns * SPIN_PER_180 + rolls * FLIP_POINTS
		var spin_named := false
		if _raley:
			pts += RALEY_POINTS
			match _invert:
				"sbend":
					# S-Bend mit halber Drehung backside (Regular rechts, Goofy links) landet blind: „S-Bend to Blind“
					if half_turns == 1 and _turn * _spin_lead < 0.0:
						parts.append("S-Bend to Blind")
						spin_named = true
					else:
						parts.append("S-Bend")
					pts += INVERT_POINTS
				"backroll":
					parts.append("Backroll")
					pts += INVERT_POINTS
				_:
					# Raley mit Drehung hat eigene Namen: Drehsinn vom Körper aus, Goofy spiegelverkehrt zu Regular
					# (offizielle Liste: tools/tricks/TRICKLISTE.md). Frontside = Brust dreht zuerst zum Seil: Regular links, Goofy rechts
					var fs := _turn * _spin_lead > 0.0
					if _raley_toe:
						parts.append("Toeside Raley")      # mit Drehung vorerst „Toeside Raley 180“ usw.
					elif half_turns == 1:
						parts.append("Krypt" if fs else "Blind Judge")
						spin_named = true
					elif half_turns == 2:
						parts.append("313" if fs else "BS 313")
						spin_named = true
					else:
						parts.append("Raley Start" if jump_start == "raley" else "Raley")
		elif jump_start == "nolli":
			parts.append("Nolli")
		if rolls > 0:
			var roll := "Frontroll" if flip_dir > 0.0 else "Backroll"
			parts.append(("Double " if rolls == 2 else ("%dx " % rolls if rolls > 2 else "")) + roll)
		if half_turns > 0 and not spin_named:
			parts.append(str(half_turns * 180))
		if pool_id != "":
			parts.append({"drop": "Pool Drop", "gap": "Pool Gap", "stair_gap": "Stair Gap"}[pool_id])
			pts += {"drop": POOL_DROP_POINTS, "gap": POOL_GAP_POINTS, "stair_gap": STAIR_GAP_POINTS}[pool_id]
		if parts.is_empty():
			match _launch_kind:
				"kicker":
					parts.append("Kicker Air")
				"safety":
					parts.append("Safety Air")
				_:
					parts.append("Ollie" if _popped else "Air")
		if jump_start != "":
			pts += DOCK_YANK_POINTS
		var scored := _score_trick(" ".join(parts), pts)
		if pool_id != "":
			pool_trick.emit({"id": pool_id, "name": " ".join(parts), "points": scored, "height": _air_top,
				"width": Vector2(pos.x - _launch_pos.x, pos.z - _launch_pos.z).length(), "half_turns": half_turns})
		jump_landed.emit({"raley": _raley, "invert": _invert, "air_time": air_time, "half_turns": half_turns,
			"rolls": rolls, "popped": _popped, "points": pts, "start": jump_start, "name": " ".join(parts)})


func crash(reason: String) -> void:
	if mode == Mode.CRASHED:
		return
	_crash_air = mode == Mode.AIR
	_bombed = false
	_pool_reset()
	_clear_air_pose()
	mode = Mode.CRASHED
	_crash_t = 0.0
	_combo = 0
	_drop_slide()
	_swim_path.clear()
	_swim_heading = Vector2.ZERO
	_replan_t = 0.0
	if attached:
		_free_handle = pos + Vector3(0.0, HANDLE_HEIGHT, 0.0)
	attached = false
	crash_reason = reason
	if _ragdoll:
		# Körper fliegt mit dem bisherigen Schwung weiter (begrenzt), dann bremst das Wasser
		_ragdoll.water = water
		_ragdoll.start(vel.limit_length(12.0))
	vel.y = 0.0
	crashed.emit(reason)


const CRASH_DRAG := 1.5          # nach dem Sturz: Tempo nimmt mit exp(−CRASH_DRAG·t) ab


## Wo der Fahrer nach dem Sturz zur Ruhe kommt (Restweg = Tempo / CRASH_DRAG) – dort holt der
## Operator ihn ab, nicht an der Stelle, an der er gerade noch treibt. Beim Schwimmen die eigene Lage
## (sonst läge das Ziel immer vor dem Schwimmer).
func rest_pos() -> Vector3:
	if mode != Mode.CRASHED or swimming:
		return pos
	return pos + Vector3(vel.x, 0.0, vel.z) / CRASH_DRAG


func _step_crashed(delta: float) -> void:
	_crash_t += delta
	_swim(delta)
	_crash_spray()
	if mode != Mode.CRASHED:
		return
	var k := exp(-CRASH_DRAG * delta)
	vel.x *= k
	vel.z *= k
	vel.y = 0.0
	pos.x += vel.x * delta
	pos.z += vel.z * delta
	if features and not (_ragdoll and _ragdoll.active):
		# nie durch ein Feature schwimmen; wer darauf liegt, rutscht zügig herunter (kein Sprung)
		var outside := features.push_out(pos, 0.3)
		pos = pos.move_toward(outside, 3.0 * delta) if pos.distance_to(outside) > 0.05 else outside
	if _ragdoll and _ragdoll.active:
		_ragdoll.step(delta)
		# Fahrerposition (Kamera, Brett) folgt dem treibenden Körper
		var c := _ragdoll.center()
		pos.x = c.x
		pos.z = c.z
	pos.y = water.height_at(pos.x, pos.z) - 0.25
	if features and features.pool_zone_at(pos.x, pos.z):
		pos.y = maxf(pos.y, features.height_at(pos.x, pos.z) - 0.1)   # aus dem Pool über die Treppe hinaus


func _check_bounds() -> void:
	if _in_dock(pos.x, pos.z):
		return
	if not Lake.in_lake(pos.x, pos.z, 0.5):
		crash(tr("Ab ans Ufer!"))
		return
	if Vector2(pos.x - mast_b.x, pos.z - mast_b.z).length() < Lake.MAST_B_RADIUS and pos.y < 6.0:
		crash(tr("Gegen den Mast!"))


# ---------------------------------------------------------------- Grafik

func _process(delta: float) -> void:
	var frac := Engine.get_physics_interpolation_fraction()
	_step_wave_lift(delta)
	var vpos := _prev_pos.lerp(pos, frac) + _catch_offset() + _rel_offset() + Vector3.UP * _wave_lift   # Fang: Figur gleitet noch sichtbar auf den Slider
	if _rel_on and mode == Mode.AIR and _invert != "backroll":
		_rel_y = _rel_offset().y
	else:
		_rel_y = move_toward(_rel_y, 0.0, 3.0 * delta) if mode != Mode.CRASHED else 0.0
	position = vpos
	basis = Basis(Vector3.UP, lerp_angle(_prev_yaw, yaw, frac))

	var speed := horizontal_speed()
	# Einsinken nach Sinkpegel (schlaffes Seil + wenig Tempo), etwas auch nur vom Tempo
	var sink_target := 0.0
	if mode == Mode.WATER and attached and _getup >= 1.0 and pos.y < 0.2 and not _in_dock(pos.x, pos.z):
		sink_target = maxf(sink_level, clampf(1.0 - speed / PLANE_SPEED, 0.0, 1.0) * 0.5)
	_sink_vis = lerpf(_sink_vis, sink_target, 1.0 - exp(-delta * 3.0))
	position.y -= SINK_DEPTH * _sink_vis
	var target_roll := 0.0
	var target_pitch := 0.0
	var target_crouch := 0.0
	match mode:
		Mode.CRASHED:
			target_roll = 1.45
		Mode.AIR:
			# gestreckt abspringen, am höchsten Punkt am tiefsten in den Knien, vor der Landung wieder strecken
			target_crouch = AIR_KNEES * sqrt(sin(PI * clampf(_air_phase() / 0.85, 0.0, 1.0)))   # über 1: Knie bis fast zur Brust
			if _jump_start == "nolli":
				# Nolli: Knie angezogen, Oberkörper nach vorne zum Griff, zur Landung wieder aufrichten
				var s := _air_phase()
				target_crouch = lerpf(0.85, 0.45, smoothstep(0.55, 0.95, s))
				target_pitch = -0.6 * _nolli_lead * (1.0 - smoothstep(0.5, 0.9, s))
			if _raley:
				# gestreckt durch die Luft, zur Landung wieder Knie ran
				# Knie gebeugt, damit das Brett flach über dem Kopf liegt; zur Landung wieder ran
				var s := _air_phase()
				target_crouch = lerpf(0.55, 0.5, smoothstep(0.7, 0.95, s)) * smoothstep(0.0, 0.25, s)
		Mode.WATER:
			# Körper lehnt sich gegen den Seilzug, beim Carven zusätzlich in die Kurve
			# Kante belastet: tiefer in die Knie, stärker gegen das Seil gelehnt.
			# Drift: aufrechter Körper, Brett liegt flach.
			var pull := rope_dir * tension_smooth
			target_roll = atan2(pull.dot(right()), MASS * GRAVITY) * (1.1 + 0.5 * _edge_vis) * (1.0 - 0.6 * _release_vis) \
				- _steer * clampf(speed / 8.0, 0.0, 1.0) * 0.35
			target_pitch = atan2(pull.dot(forward()), MASS * GRAVITY) * 0.5
			# Drehen im Drift: Körperachse senkrecht, sonst eiert man
			target_roll *= 1.0 - _drift_turn
			target_pitch *= 1.0 - _drift_turn
			# Sprung aufladen: stufenlos vom geraden Stand bis tief in die Knie
			target_crouch = minf(_load * 0.95 * (1.0 - _heel_push) + _edge_vis * 0.12, 1.0)
			if speed < 2.5 and not _in_dock(pos.x, pos.z):
				target_crouch = maxf(target_crouch, 0.3)
			if _brace or _yanked:
				# Sprung-Start: tief in die Knie, gegen das Seil gestemmt. Längs (Nolli) lehnt man
				# Richtung Tail zurück; quer (Raley Start) sitzt man tief auf der Kante, Brust zum Seil
				var quer := absf(forward().dot(Vector3(rope_dir.x, 0.0, rope_dir.z).normalized())) < cos(DOCK_QUER)
				if quer:
					target_roll = clampf(target_roll, -0.75, 0.75)
					target_pitch = clampf(target_pitch, -0.2, 0.2)
					target_crouch = maxf(target_crouch, 0.45 + 0.45 * dock_charge)
				else:
					target_roll = clampf(target_roll, -0.3, 0.3)
					target_crouch = maxf(target_crouch, 0.35 + 0.5 * dock_charge)
					if _yanked:
						# Nolli: das Seil reißt -> Oberkörper nach vorne Richtung Griff
						target_pitch = -0.6 * _nolli_lead
						target_crouch = 0.6
	# Rail to Rail: zur Hop-Seite lehnen statt seitlich zu schweben – beim Laden schon etwas, im Absprung
	# kräftig (Körper und Brett kippen mit), ab der Flugmitte wieder aufrecht zur Landung
	var hop_lean := Vector3.ZERO
	if mode == Mode.WATER and _hop_side != 0.0 and is_sliding():
		var vh := Vector3(vel.x, 0.0, vel.z)
		var tr := vh.normalized() if vh.length() > 0.5 else forward()
		hop_lean = tr.cross(Vector3.UP) * _hop_side * HOP_LEAN_LOAD
	elif mode == Mode.AIR and _hop_dir != Vector3.ZERO:
		hop_lean = _hop_dir * HOP_LEAN * (1.0 - smoothstep(0.3, 0.8, _air_phase()))
	target_roll -= hop_lean.dot(right())          # + Roll = nach links
	target_pitch -= hop_lean.dot(forward())       # - Pitch = nach vorne
	# Nolli: beim Riss kippt das Brett um die Nose (Tail hoch), in der Luft wird es wieder flach
	var nolli_target := 0.0
	if _yanked and _yank_kind == "nolli":
		nolli_target = NOLLI_ANG * clampf(_yank_t / 0.2, 0.0, 1.0)
	elif mode == Mode.AIR and _jump_start == "nolli":
		nolli_target = NOLLI_ANG * (1.0 - smoothstep(0.0, 0.45, _air_phase()))
	_nolli_vis = lerpf(_nolli_vis, nolli_target, 1.0 - exp(-delta * 14.0))
	# "Ups": kurz in die Knie und nach vorne geruckt (über Boje/Steg gerumpelt)
	if _ups > 0.0:
		_ups -= delta
		var w := sin(PI * clampf(1.0 - _ups / UPS_TIME, 0.0, 1.0))
		target_crouch = maxf(target_crouch, 0.38 * w)
		target_pitch += 0.3 * w
	# Gegen ein Feature gefahren und abgefangen: Stoß wirft einen von der Wand weg, dann abklingendes
	# Gegenpendeln; kurz tief in die Knie und nach vorne geruckt (die Arme gleichen aus, _pose_arms)
	if _bump > 0.0:
		_bump -= delta
		if mode != Mode.WATER:
			_bump = 0.0
		var t := clampf(1.0 - _bump / maxf(BUMP_WOBBLE, 0.01), 0.0, 1.0)
		var wob := sin(TAU * 1.5 * t) * (1.0 - t)
		target_roll += 0.8 * _bump_amt * wob * _bump_side
		target_pitch += 0.3 * _bump_amt * sin(PI * minf(t * 2.5, 1.0))
		target_crouch = maxf(target_crouch, (0.25 + 0.3 * _bump_amt) * sin(PI * minf(t * 1.8, 1.0)))
	if _absorb > 0.0:
		_absorb -= delta
		if mode == Mode.AIR or mode == Mode.CRASHED:
			_absorb = 0.0
		var wa := sin(PI * clampf(1.0 - _absorb / LAND_TIME, 0.0, 1.0))
		target_crouch = maxf(target_crouch, _absorb_amt * wa)
	var raley_target := 0.0
	var invert_target := 0.0
	if mode == Mode.AIR and _raley:
		var s := _air_phase()
		if _invert == "backroll":
			pass          # Invert-Backroll: kein Schwung um den Griff, der ganze Körper kommt aus dem Mocap-Clip
		else:
			raley_target = RALEY_MAX * smoothstep(0.0, 0.35, s) * (1.0 - smoothstep(0.6, 0.9, s))
			if _invert == "sbend":
				# gestreckt oben halten, bis die Drehung durch ist, dann zur Landung
				raley_target = RALEY_MAX * smoothstep(0.0, SBEND_FROM, s) * (1.0 - smoothstep(SBEND_TO, 0.95, s))
				invert_target = TAU * smoothstep(SBEND_FROM, SBEND_TO, s)
	else:
		_gate_roll = wrapf(_gate_roll, -PI, PI)   # ganze Drehung geschafft = wieder aufrecht
	if _raley_cut:
		raley_target = 0.0
		if _invert == "sbend" and mode == Mode.AIR:
			invert_target = TAU            # S-Bend abgebrochen: Drehung um die Handle zügig fertig
	_gate_swing = lerpf(_gate_swing, raley_target, 1.0 - exp(-delta * (RALEY_CUT_RATE if _raley_cut else 10.0)))
	_gate_roll = lerpf(_gate_roll, invert_target, 1.0 - exp(-delta * 14.0))
	_step_sbend(delta)
	_step_toe_raley(delta)
	# Raley: sichtbar = Schwungwinkel; S-Bend: sobald seine Haltung ganz übernimmt, steht der Körper darunter schon aufrecht
	# (genauso beim Toeside Raley)
	var own_pose := _invert == "sbend" or (_raley_toe and _invert == "")
	var own_vis := _sbend_vis if _invert == "sbend" else _toeray_vis
	var own_p := _sbend_p if _invert == "sbend" else _toeray_p
	_raley_ang = _gate_swing if not own_pose else (0.0 if own_vis >= 1.0 or mode != Mode.AIR else minf(_raley_ang, _gate_swing) if own_p > 0.5 else _gate_swing)
	# Lösen: der Körper kommt schon Richtung Seil, während das Brett noch außen im Wasser ist
	if _rel_on and mode == Mode.AIR and _invert != "backroll":
		var x := _rel_time() / REL_HOLD
		if _raley_cut:
			_rel_cut = move_toward(_rel_cut, 1.0, delta / 0.25)
		_rel_mix = maxf(smoothstep(0.0, 0.3, x), 0.001) * (1.0 - smoothstep(1.2, 2.5, x)) * (1.0 - smoothstep(0.0, 1.0, _rel_cut))
	else:
		_rel_mix = 0.0
	# Invert-Backroll: Clip ein- und ausblenden (aus, sobald er durch ist oder man nicht mehr fliegt)
	var clip_on := mode == Mode.AIR and _invert == "backroll" and _iback_t >= 0.0 and _iback_t < _iback_len()
	_iback_vis = move_toward(_iback_vis, 1.0 if clip_on else 0.0, delta / IBACK_BLEND)
	# Frontroll kompakt: während der Drehung eingerollt, kurz vor dem Ende wieder öffnen
	var tuck_target := 0.0
	if mode == Mode.AIR and _flip > 0.2:
		tuck_target = clampf(absf(wrapf(_flip, -PI, PI)) / 0.6, 0.0, 1.0)
	_tuck = lerpf(_tuck, tuck_target, 1.0 - exp(-delta * 14.0))
	# Backroll: Kopf beim Absprung in den Nacken (er zieht die Rolle an), ab der halben Drehung zurück
	var turned_back := fposmod(-_flip, TAU)
	var nape := mode == Mode.AIR and not _raley and _flip < -0.02 and turned_back < PI \
		and (-_flip < PI or turned_back > 0.5)      # nach der fertigen Rolle nicht noch einmal, erst bei einer zweiten
	_head_back = move_toward(_head_back, 1.0 if nape else 0.0, delta / (BACK_HEAD_IN if nape else BACK_HEAD_OUT))
	if _tuck > 0.01:
		target_crouch = maxf(target_crouch, _tuck)
		_crouch = maxf(_crouch, _tuck * 0.95)
	var press_target := _pitch_in if (mode == Mode.WATER and _slide_part != null) else 0.0
	if mode == Mode.AIR and _prepress:
		press_target = _pitch_in * PREPRESS_TILT       # vorgemerkter Press: Brett kippt schon im Anflug
	_press_vis = lerpf(_press_vis, press_target, 1.0 - exp(-delta * 10.0))
	var bs_target := 1.0 if (mode == Mode.WATER and _slide_part != null and _is_boardslide(_slide_part)) else 0.0
	_press_bs_vis = lerpf(_press_bs_vis, bs_target, 1.0 - exp(-delta * 10.0))
	if bs_target > 0.0:
		_press_back = move_toward(_press_back, 1.0 if absf(_slide_own(0)) > PI * 0.5 else 0.0, delta * 5.0)
	_board_t = minf(_board_t + delta, BoardPressPose.END) if absf(_press_vis) > 0.5 and press_target != 0.0 else maxf(_board_t - delta * 4.0, 0.0)
	_tail_t = minf(_tail_t + delta, TailpressPose.END) if _press_vis < -0.5 and press_target < 0.0 else maxf(_tail_t - delta * 4.0, 0.0)
	_bend = Vector2(PRESS_BEND * absf(_press_tilt()), 1.0 if _press_local() * _facing() < 0.0 else -1.0)
	var dp_in := _pitch_in if (DPRESS_NOSE_ON or _pitch_in < 0.0) else 0.0   # Nosepress vorerst abgeschaltet
	var dp_target := dp_in if (mode == Mode.WATER and drifting) else 0.0     # geht immer, das Tempo bestimmt den Winkel
	_dpress_vis = lerpf(_dpress_vis, dp_target, 1.0 - exp(-delta * DPRESS_RISE))
	if test_dpress != INF and mode == Mode.WATER:
		_dpress_vis = test_dpress
	var k := 1.0 - exp(-delta * 8.0)
	_edge_vis = lerpf(_edge_vis, _edge, k)
	_release_vis = lerpf(_release_vis, _release, k)
	# Regular und Goofy gleich weit: heelside bis HEEL_LEAN, toeside bis TOE_LEAN (weiter hinaus läge man flach auf dem Wasser)
	var out_max := lerpf(lerpf(1.5, HEEL_LEAN, _heel), TOE_LEAN, _toe_on)
	_lean_roll = lerpf(_lean_roll, clampf(target_roll * _facing(), -TOE_LEAN, out_max) * _facing(), k)
	_lean_pitch = lerpf(_lean_pitch, clampf(target_pitch, -0.6, 0.6), k)
	_crouch = lerpf(_crouch, target_crouch, k)

	_swim_blend = minf(_swim_blend + delta / 0.8, 1.0)
	_grab_blend = minf(_grab_blend + delta / 0.7, 1.0)
	_swim_phase += delta * TAU / 1.3 * (1.0 if swimming else 0.3)
	_slide_vis = move_toward(_slide_vis, 1.0 if _slide_one() else 0.0, delta * 6.0)
	_step_one_hand(delta)
	# Körper-Pivot vor der Pose setzen: die Pose rechnet in Weltkoordinaten über die Skelettlage
	# (sonst springt die Figur beim Wechsel Schwimmen -> Seil ein Bild lang um 36 cm)
	_body_pivot.rotation = Vector3(_lean_pitch, 0.0, _lean_roll)
	_body_pivot.scale = Vector3(1.0, 1.0 - 0.5 * minf(_crouch, 1.0) * (1.0 - _raley_ang / RALEY_MAX), 1.0)   # beim Raley nicht stauchen
	_body_pivot.position.y = -0.3 if mode == Mode.CRASHED else 0.06
	if _rel_on and mode == Mode.AIR and _rig and _invert != "backroll":
		# eine einzige Bewegung: die Hüfte startet, wo sie beim Loslassen ist, und gleitet weich auf die Flugbahn der Physik; das Brett folgt den Beinen
		# (bleibt dadurch von selbst noch einen Augenblick im Wasser). Eine Sekunde lang ausklingend, weil der Schwung um den Griff den Körper sonst ungleichmäßig hebt.
		var lt := _rel_time()
		var hip := 0.84 - 0.36 * _crouch
		var up := _pose_frame().basis.orthonormalized() * Vector3(0.0, hip, 0.0)
		var path := pos.y - vel.y * (air_time - lt) + hip + _wave_lift      # nicht zwischen den Schritten gemischt: beim Absprung hebt die Physik in einem Schritt um 0,5 m
		if is_nan(_rel_low):
			_rel_low = path - vel.y * lt - _hip_at.y
			_rel_go = Vector3(vel.x, 0.0, vel.z)
			_rel_start = _hip_at - _rel_go * lt
		var w := smoothstep(0.0, REL_UP, lt)
		var now := _rel_pelvis(_board_stand_xf(), up)
		var goal := (_rel_start + _rel_go * lt).lerp(now, w)       # seitlich zuerst geradeaus weiter
		goal.y = path - _rel_low * (1.0 - w)
		var add := goal - now
		add.y *= (1.0 - smoothstep(0.3, 1.0, lt)) * (1.0 - smoothstep(0.55, 0.75, _air_phase()))      # kurzer Flug: zur Landung sicher auf der Flugbahn
		add *= 1.0 - smoothstep(0.0, 1.0, own_vis)
		position += add
		vpos += add
	if _rig:
		_pose_human()
	if _ragdoll and _ragdoll.active:
		_board_on_feet()
	elif _rig:
		_board_pivot.global_transform = _board_xf
	else:
		_board_pivot.position = Vector3(0.0, BOARD_Y, 0.0)
		_board_pivot.rotation = Vector3(0.0, 0.0, 1.2 if mode == Mode.CRASHED \
			else _lean_roll * (0.35 + 0.45 * _edge_vis) * (1.0 - 0.85 * _release_vis))
	if _rig:
		_flex_boots()

	# Griff, Arme, Seil
	var anchor := cable.get_anchor_visual()
	var handle_pos: Vector3
	var to_anchor := Vector3.FORWARD
	_hpass_on = 0.0
	_hpass_back = 0.0
	if attached:
		var hand := vpos + Vector3(0.0, HANDLE_HEIGHT * (1.0 - minf(_crouch, 1.0) * 0.5), 0.0)
		to_anchor = (anchor - hand).normalized()
		handle_pos = hand + to_anchor * 0.35
		if _rig:
			# Realistischer Griff: vor der vorderen Hüfte, Arme fast gestreckt
			var rb := global_transform.basis.orthonormalized()
			# Handle Pass: die Handle bleibt beim Seil, der Körper dreht sich darunter weg. psi = Seilrichtung
			# zur Brust (+90° = Seite des vorderen Fußes, normales Fahren; −90° = switch). Brust voran gedreht
			# wandert sie vorne herum (beide Hände), mit dem Rücken voran hinter dem Rücken: dort hält sie nur
			# die Hand auf ihrer Seite, in der Mitte (±180°) wird sie an die andere Hand übergeben
			var chest_h := Vector3(rb.x.x, 0.0, rb.x.z).normalized() * _facing()
			var lead := -Vector3(rb.z.x, 0.0, rb.z.z).normalized()
			var a_h := Vector3(to_anchor.x, 0.0, to_anchor.z)
			a_h = a_h.normalized() if a_h.length() > 0.01 else lead
			var psi := atan2(a_h.dot(lead), a_h.dot(chest_h))
			var back := smoothstep(PI * 0.5, PI, absf(psi))
			handle_pos = vpos + rb * Vector3(0.0, 0.86 - 0.34 * minf(_crouch, 1.0), 0.0) + chest_h * 0.2 * (1.0 - back) \
				+ lead * 0.2 * sin(psi) + to_anchor * lerpf(0.6, 0.25, back)
			# welche Hand loslässt, entscheidet _pose_arms aus der Lage des Griffs zum Rumpf
			_hpass_on = 1.0
			_hpass_back = back
			if _getup < 1.0:
				handle_pos = _dw_handle.lerp(handle_pos, smoothstep(0.0, 1.0, _getup))
			if _raley_ang > 0.001:
				# Raley: Griff vor Brust/Kopf Richtung Seil, Arme angewinkelt
				var sk := _rig.skeleton.global_transform
				var chest := sk * _rig.global_pose("spine_03").origin
				var head := sk * _rig.global_pose("head").origin
				# vor dem Gesicht: über den Kopf hinaus (Körperachse) und zur Bauchseite, Arme angewinkelt
				var front := head + (head - chest).normalized() * 0.2 + _raley_chest * 0.3
				handle_pos = handle_pos.lerp(front, smoothstep(0.0, 0.5, _raley_ang / RALEY_MAX))
			# Raley, Inverts, Wasserstart: Griff mit beiden Händen vor dem Körper, kein Handle Pass
			var keep := smoothstep(0.0, 1.0, _getup) * (1.0 - smoothstep(0.0, 0.3, _raley_ang / RALEY_MAX)) \
				* (1.0 - _iback_vis) * (1.0 - _sbend_vis) * (1.0 - _toeray_vis)
			_hpass_on *= keep
			_hpass_back *= keep
	else:
		handle_pos = _free_handle
		to_anchor = (anchor - handle_pos).normalized()
	var bar_axis := to_anchor.cross(Vector3.UP)
	bar_axis = bar_axis.normalized() if bar_axis.length() > 0.01 else Vector3.RIGHT
	if _rig and attached and _raley and mode == Mode.AIR:
		# Raley-Schwung: dreht sich der Körper quer zum Seil (Raley Start), zeigte die Stange von der Brust weg statt quer davor, und beide Hände
		# klappten um. Sie dreht darum in den Händen mit und bleibt höchstens RALEY_BAR von der Schulterlinie weg
		var across := _rig.skeleton.global_basis * (_rig.global_pose("upperarm_r").origin - _rig.global_pose("upperarm_l").origin)
		var off := bar_axis.angle_to(across)
		var w := smoothstep(0.0, 0.3, _raley_ang / RALEY_MAX) * (1.0 - _iback_vis) * (1.0 - _sbend_vis) * (1.0 - _toeray_vis)
		if off > RALEY_BAR and w > 0.0:
			bar_axis = bar_axis.slerp(across.normalized().slerp(bar_axis, RALEY_BAR / off), w).normalized()
	if _toe > 0.001 and _hpass_on > 0.0:
		# hart toeside gekantet läge die Stange längs zum vorderen Unterarm (Handgelenk ganz geknickt): um die Seilachse
		# kippen, vorderes Ende hoch
		var ahead_h := -global_basis.z * _toe_side
		var hard := smoothstep(deg_to_rad(140.0), deg_to_rad(175.0), _toe_angle(global_basis.x * _facing(), to_anchor))
		var up_turn := signf(to_anchor.cross(bar_axis).y * bar_axis.dot(ahead_h))
		bar_axis = bar_axis.rotated(to_anchor, TOE_BAR_TILT * hard * absf(_toe_side) * _toe * _hpass_on * up_turn)
	if absf(_flip) > 0.001 and mode == Mode.AIR:
		# Frontroll/Backroll: Hand und Handle drehen sich mit dem Körper um die Seilachse (eingerollt ist der Oberkörper voraus)
		bar_axis = bar_axis.rotated(to_anchor, (_flip + _tuck * 0.8) * _facing() * (1.0 if vel.dot(forward()) >= 0.0 else -1.0))
	_arm_l.visible = attached and _rig == null
	_arm_r.visible = attached and _rig == null
	if _rig and attached and mode != Mode.CRASHED:
		# Die Hände bestimmen, wo der Griff ist: nie weiter weg, als die Arme reichen
		var pass_at := _drift_pass(handle_pos, bar_axis, to_anchor)
		handle_pos = pass_at[0]
		bar_axis = pass_at[1]
		handle_pos = _pose_arms(handle_pos, bar_axis)
		if absf(_dpress_vis) > 0.01:
			handle_pos = _pose_drift_press_arms(handle_pos, bar_axis)
		# beim Überblenden kippt das Handgelenk sonst in einem Bild auf den anderen Drehweg; die Handle bleibt in der haltenden Hand
		var at_bar := _held_points()
		var holds := 0 if at_bar[0].distance_to(handle_pos) < at_bar[1].distance_to(handle_pos) else 1
		_dpress_arm = _swing_arms(_dpress_arm, absf(_dpress_vis) > 0.01 and mode == Mode.WATER, delta)
		handle_pos += _held_points()[holds] - at_bar[holds]
		# Press: Körper aus der Blender-Pose, die Handle in der vorderen Hand
		var pw := smoothstep(0.1, 0.8, absf(_press_vis))
		# Boardslide-Press: von Tail auf Nose (oder zurück) geht der Körper erst aus der einen Haltung heraus, dann in die andere
		var end_now := signf(_press_local())
		if _board_w <= 0.0 and end_now != 0.0:
			_board_end = end_now
		_board_w = move_toward(_board_w, pw * smoothstep(0.0, 1.0, _press_bs_vis) if end_now == _board_end else 0.0, delta * PRESS_POSE_RATE)
		if pw > 0.001 or _board_w > 0.0:
			var was := _held_points()
			var arms := _rig.snapshot()
			var trunk := _rig.skeleton.global_transform * _rig.global_pose("spine_03")
			var with_arms := [handle_pos, bar_axis]
			var bw := smoothstep(0.0, 1.0, _press_bs_vis)              # Boardslide: eigene Haltungen für BS und FS
			if bw < 0.999:
				if _press_vis < 0.0:
					_apply_tailpress(pw, bar_axis, delta)
				else:
					_apply_press_pose(pw, bar_axis, delta)
			if _board_w > 0.0:
				var pressed := _apply_board_press(_board_w, bar_axis, delta)
				bar_axis = bar_axis.lerp(pressed, _board_w * (1.0 - smoothstep(0.0, 1.0, _air_vis))).normalized()
			pw = lerpf(pw, _board_w, bw)
			if _air_vis > 0.0:                 # beim Umgreifen auf dem Slider führen weiter die Arme aus _pose_arms
				_rig.blend_arms_from(arms, smoothstep(0.0, 1.0, _air_vis))
				if _air_on and _air_hold >= 0:
					_press_hold = "l" if _air_hold == 0 else "r"
			var j := 0 if _press_hold == "l" else 1
			handle_pos = _held_points()[j] + (handle_pos - was[j]) * (1.0 - pw)      # bleibt auch beim Überblenden in der Hand
			if _air_vis > 0.0 and _press_bs_vis > 0.0:
				# beim Umgreifen gehört die Stange zu den Armen: sie geht mit dem Oberkörper in die Press-Haltung mit, sonst läge sie neben der anderen Hand
				var moved := _rig.skeleton.global_transform * _rig.global_pose("spine_03") * trunk.affine_inverse()
				var carried := smoothstep(0.0, 1.0, _air_vis)
				handle_pos = handle_pos.lerp(moved * (with_arms[0] as Vector3), carried)
				var bar := (moved.basis * (with_arms[1] as Vector3)).normalized()
				bar_axis = bar_axis.slerp(bar if bar.dot(bar_axis) >= 0.0 else -bar, carried)      # Enden gleichwertig: immer auf dem kurzen Weg
				var held := _held_points()[j]
				handle_pos += held - (handle_pos + bar_axis * clampf((held - handle_pos).dot(bar_axis), -0.12, 0.12))
			_flex_boots()          # Beine stehen jetzt anders: Bindungsschäfte neu knicken
		else:
			_pose_t = 0.0
			press_body = Vector3.ZERO
		# FS-Press: die Arme schwingen hinein, beim Umgreifen und wieder heraus, die Ellbogen klappen nicht um; die Handle bleibt in der haltenden Hand
		_press_calm = 0.5 if absf(_press_vis) > 0.01 and is_sliding() and _press_bs_vis > 0.5 and _press_back > 0.5 else maxf(_press_calm - delta, 0.0)
		if _press_calm > 0.0 and mode == Mode.WATER:
			var j := _air_hold if _air_on and _air_hold >= 0 else _one_hand
			var was := _held_points()[j]
			_press_arm = _swing_arms(_press_arm, true, delta, PRESS_ARM_RATE / maxf(_press_calm * 2.0, 0.02) if _air_to < 0 else DRIFT_ARM_RATE)      # am Ende immer schneller: läuft aus, ohne zu springen
			handle_pos += _held_points()[j] - was
		else:
			_press_arm.clear()
		# Invert-Backroll: ganzer Körper aus dem Mocap-Clip, Brett an den Füßen, Handle zwischen den Händen
		if _iback_vis > 0.001:
			var cw := smoothstep(0.0, 1.0, _iback_vis)
			var grip := _apply_backroll_clip(cw, bar_axis)
			if grip != Vector3.INF:
				handle_pos = handle_pos.lerp(grip, cw)
				if cw < 1.0:                 # beim Überblenden bleibt die Handle in den Händen
					var held := _held_points()
					handle_pos = (held[0] + held[1]) * 0.5
				_flex_boots()
		# Toeside Raley: ganzer Körper aus der Bewegungstabelle
		if _toeray_vis > 0.001:
			var held := _apply_toe_raley(smoothstep(0.0, 1.0, _toeray_vis), bar_axis)
			handle_pos = held[0]
			bar_axis = held[1]
			# mit Drehung danach: Arme schwingen aus der Raley-Haltung in die Übergabe, die Handle bleibt in der haltenden Hand
			var was := _held_points()
			_toeray_arm = _swing_arms(_toeray_arm, true, delta)
			var j := _air_hold if _air_hold >= 0 else (0 if was[0].distance_to(handle_pos) < was[1].distance_to(handle_pos) else 1)
			handle_pos += _held_points()[j] - was[j]
			_pass_arm = _toeray_arm.duplicate()
			_flex_boots()
		else:
			_toeray_arm = _pass_arm.duplicate()
		# S-Bend: ganzer Körper aus der Bewegungstabelle, hängt an der Handle; der Griff dreht mit den Schultern mit
		if _sbend_vis > 0.001:
			var held := _apply_sbend(smoothstep(0.0, 1.0, _sbend_vis), handle_pos, bar_axis)
			handle_pos = held[0]
			bar_axis = held[1]
			_flex_boots()
	if _rig:
		_step_hands(delta, handle_pos, bar_axis)
		_step_balance(delta)
		if not _settling:
			_step_cloth(delta)             # erst nach den Armen: die Ärmel hängen daran
	Util.place_beam(_handle, handle_pos - bar_axis * 0.2, handle_pos + bar_axis * 0.2)
	if attached and _rig == null:     # Ersatzarme nur ohne Figur (place_beam macht sichtbar!)
		var body := _body_pivot.global_transform
		Util.place_beam(_arm_l, body * Vector3(0.0, 1.38, 0.17), handle_pos - bar_axis * 0.08)
		Util.place_beam(_arm_r, body * Vector3(0.0, 1.38, -0.17), handle_pos + bar_axis * 0.08)
	# Seil hängt nicht mittig am Griff: zwei Leinen von den Griff-Enden laufen nach ca. 30 cm zusammen (Dreieck)
	# Zugseil + Dreieck verhalten sich wie ein durchgehendes Seil: der Knoten liegt auf der Seilkurve ab Griffmitte
	var end_l := handle_pos - bar_axis * BRIDLE_HALF
	var end_r := handle_pos + bar_axis * BRIDLE_HALF
	var sag := _rope_sag(handle_pos, anchor)
	var t0 := _knot_t(handle_pos, anchor, sag)
	var knot := _rope_at(handle_pos, anchor, sag, t0)
	var side := Vector2(BRIDLE_LEN, BRIDLE_HALF).length()
	_draw_line_segs(0, end_l, knot, side)
	_draw_line_segs(BRIDLE_SEGS, end_r, knot, side)
	_draw_rope(handle_pos, anchor, sag, t0)
	if water:
		water.set_tow(1 if is_npc else 0, handle_pos, anchor, sag, _rope_mat.albedo_color)

	if not _settling:
		_update_spray(speed)
		_update_trail(speed)


## Haltung sofort fertig einnehmen (alle weichen Übergänge zu Ende rechnen), ohne dass sich der Fahrer bewegt: eine Challenge
## hält gleich nach dem Absetzen an, sonst steht die Figur den ganzen Countdown mit halb gehobenen Armen da.
func settle_pose() -> void:
	_settling = true
	for i in 40:
		_process(0.05)
	_settling = false
	_look.settle()


## Kurzer Zustandstext für das HUD.
## Gischt kommt aus der Kante, auf der gefahren wird: wer quer zum Seilzug nach links schneidet,
## fährt auf der rechten Kante – die Gischt spritzt nach rechts weg (und umgekehrt).
## Je schneller man seitlich schneidet, desto höher und weiter. Beim Driften (Kante gelöst)
## greift keine Kante – dann gibt es keine Gischt.
## Drift-Press: Gischt am gedrückten Ende – je schneller und je querer gedriftet, desto mehr und höher.
## Das Wasser wird in Fahrtrichtung vor dem Ende hergeschoben und spritzt nach oben weg.
func _update_dpress_spray(speed: float) -> void:
	var on := mode == Mode.WATER and absf(_dpress_vis) > 0.3 and speed > 2.0 and (drifting or test_dpress != INF)
	_dspray.emitting = on
	if not on:
		return
	var travel := Vector3(vel.x, 0.0, vel.z).normalized()
	var at := press_tip
	at.y = water.visible_height_at(at.x, at.z) + 0.03
	_dspray.global_transform = Transform3D(Basis.IDENTITY, at)
	var w := clampf(absf(_dpress_vis), 0.0, 1.0) * (0.5 + 0.5 * sin(absf(dpress_angle))) * clampf(speed / 8.0, 0.3, 1.5)
	_dspray.direction = (travel * 0.6 + Vector3.UP * 1.3).normalized()
	_dspray.initial_velocity_min = 2.0 + 2.5 * w
	_dspray.initial_velocity_max = 4.0 + 6.0 * w
	_dspray.scale_amount_min = 0.5 + 0.6 * w
	_dspray.scale_amount_max = 1.0 + 1.0 * w


func _update_spray(speed: float) -> void:
	_update_dpress_spray(speed)
	var on_water := mode == Mode.WATER and speed > 3.0 and not _in_dock(pos.x, pos.z) and pos.y < 0.2 or _rel_weight() > 0.6
	if not on_water or _release > 0.3:
		_spray.emitting = false
		_spray_main.emitting = false
		spray_strength = 0.0
		_wall_out = Vector3.ZERO
		_sheet.water = water
		_sheet.feed(Vector3.ZERO, Vector3.ZERO, 0.0, false, get_process_delta_time())
		return
	var v := Vector3(vel.x, 0.0, vel.z)
	var travel := v.normalized()
	# seitliche Geschwindigkeit quer zur Achse der Seilbahn (Linie des Carriers)
	var axis := cable.global_transform.basis.z
	axis = Vector3(axis.x, 0.0, axis.z).normalized()
	var lat := v - axis * v.dot(axis)
	var cut := lat.length()
	var side := -lat / cut if cut > 0.3 else travel.cross(Vector3.UP)
	# Gischtseite = Seite, auf die die belastete Brettkante zeigt (Wasserwand zur anderen Seite).
	# Aus der Neigung des Fahrers: wechselt sofort mit der Kante, auch bei durchhängendem Seil; unter Zug
	# lehnt man gegen das Seil, das ergibt dieselbe Seite wie die Seilrichtung.
	var rope_h := Vector3(rope_dir.x, 0.0, rope_dir.z).normalized()
	var board_r := Vector3(right().x, 0.0, right().z).normalized()
	var pull_side := rope_h.dot(board_r)
	if absf(_lean_roll) > 0.04:
		side = -signf(_lean_roll) * board_r
	elif absf(pull_side) > 0.15 and tension_smooth > 50.0:
		side = -signf(pull_side) * board_r
	# Stärke: Summe der gewichteten Anteile Seilzug, Tempo, Winkel, Sprung-Ladung (auch bei durchhängendem Seil)
	var f_rope := clampf((tension_smooth - SpraySheet.WALL_ROPE_MIN) / maxf(SpraySheet.WALL_ROPE_FULL - SpraySheet.WALL_ROPE_MIN, 1.0), 0.0, 1.0)
	var f_speed := clampf(speed / maxf(SpraySheet.WALL_TEMPO_FULL, 0.1), 0.0, 1.0)
	var f_angle := absf(rope_h.dot(travel.cross(Vector3.UP)))    # 0 = Seil in Fahrtrichtung, 1 = quer
	var w := clampf(SpraySheet.WALL_W_ROPE * f_rope + SpraySheet.WALL_W_TEMPO * f_speed
		+ SpraySheet.WALL_W_ANGLE * f_angle + SpraySheet.WALL_W_JUMP * _load, 0.0, 1.0)
	if _rel_weight() > 0.0:
		w = maxf(w, spray_strength * exp(-get_process_delta_time() * 2.0))      # beim Lösen drückt die Kante weiter, die Wand reißt nicht ab
	spray_strength = w
	# Lage: an der Kante auf der Gischtseite, etwas hinter der Brettmitte, knapp über dem Wasser
	var board := _board_pivot.global_position
	var at := board + side * 0.2 - travel * 0.25
	at.y = water.visible_height_at(at.x, at.z) + 0.03
	# Ausrichtung: lokales X = zur Gischtseite, Z = entlang der Kante
	var bx := side
	var bz := bx.cross(Vector3.UP).normalized()
	_spray.global_transform = Transform3D(Basis(bx, Vector3.UP, bz), at)
	# Hoher Bogen zur Kantenseite (ca. 50° steil, bei vollem Druck ca. 5,5 m/s -> bis 3 m seitlich);
	# das Wasser nimmt gut die Hälfte der Fahrt mit, sonst bliebe die Gischt hinten stehen
	var out := 1.2 + 4.3 * w
	var vel_w := side * out * 0.64 + Vector3.UP * out * 0.77 + travel * (speed * 0.15 - 1.5 - out * 0.4)   # Tropfen fliegen nach hinten weg
	_spray.direction = Basis(bx, Vector3.UP, bz).inverse() * vel_w.normalized()
	_spray.initial_velocity_min = vel_w.length() * 0.75
	_spray.initial_velocity_max = vel_w.length()
	_spray.scale_amount_min = 0.5 + 0.5 * w
	_spray.scale_amount_max = 1.0 + 2.0 * w
	_spray.emitting = w > 0.02
	# Hauptgischt: von der gegenüberliegenden Kante zur Seilseite, viel höher, weiter und dichter
	# (bei vollem Druck ca. 7 m/s unter 60° -> gut 4 m weit, fast 2 m hoch)
	var main_at := board - side * 0.2   # Kantenmitte; die Wand setzt über die ganze Kante an
	main_at.y = water.visible_height_at(main_at.x, main_at.z) + 0.03
	var mx := -side
	_wall_out = mx
	var mz := mx.cross(Vector3.UP).normalized()
	_spray_main.global_transform = Transform3D(Basis(mx, Vector3.UP, mz), main_at)
	var mout := 1.5 + 5.5 * w
	# je mehr Druck, desto flacher und stärker zur Seite; das Wasser nimmt fast die ganze Fahrt mit
	var mvel := mx * mout * (0.55 + 0.35 * w) + Vector3.UP * mout * (0.85 - 0.2 * w) + travel * (speed * 0.15 - 1.5 - mout * 0.3)   # Tropfen am Rand der Wasserwand: nach hinten
	_spray_main.direction = Basis(mx, Vector3.UP, mz).inverse() * mvel.normalized()
	_spray_main.initial_velocity_min = mvel.length() * 0.7
	_spray_main.initial_velocity_max = mvel.length()
	_spray_main.scale_amount_min = 0.6 + 0.8 * w
	_spray_main.scale_amount_max = 1.2 + 2.8 * w
	_spray_main.emitting = w > 0.05
	# Vorhang: das Wasser bleibt, wo es die Kante verlassen hat, und fliegt im Bogen nach hinten weg
	_sheet.water = water
	# Brettachse immer in Fahrtrichtung (auch switch), sonst kreuzen sich flache und steile Bahnen
	var edge_axis := Vector3(forward().x, 0.0, forward().z).normalized()
	if edge_axis.dot(travel) < 0.0:
		edge_axis = -edge_axis
	_sheet.feed(main_at, mx, w, w > 0.02, get_process_delta_time(), edge_axis)


## Spur auf dem Wasser (WakeTrail, nur Optik): je Bild melden, wo das Brett das Wasser verlässt und wie – Kantendruck und
## Seite kommen von der Wasserwand (das Gischtfeld liegt dort, wo sie zurückfällt), quer gestellt (Drift) oder beim
## Einsinken wühlt das Brett eine breite weiße Fläche auf.
func _update_trail(speed: float) -> void:
	if not water:
		return
	var id := get_instance_id()
	if mode != Mode.WATER or not _trail_ok or speed < 0.6:
		_churn_spray.emitting = false
		if water.trail:
			water.trail.feed(id, false)
		return
	var travel := Vector3(vel.x, 0.0, vel.z).normalized()
	var axis := Vector3(forward().x, 0.0, forward().z).normalized()
	var skew := absf(axis.cross(travel).y)               # 0 = Brett längs zur Fahrt, 1 = quer
	var loose := drifting or _release > 0.3              # keine Kante im Wasser: das Brett schiebt
	var churn := clampf(skew * (1.0 if loose else 0.6) + 0.6 * sink_level, 0.0, 1.0)
	# quer geschoben spritzt es über die ganze Brettlänge nach vorne oben weg
	var plow := churn > 0.25 and speed > 2.5
	_churn_spray.emitting = plow
	if plow:
		var bp := _board_pivot.global_position
		bp.y = water.visible_height_at(bp.x, bp.z) + 0.03
		var cb := Basis(Vector3.UP.cross(axis).normalized(), Vector3.UP, axis)
		_churn_spray.global_transform = Transform3D(cb, bp + travel * 0.15)
		_churn_spray.direction = cb.inverse() * (travel * 0.8 + Vector3.UP * 1.1).normalized()
		_churn_spray.initial_velocity_min = 0.8 + 0.3 * speed * churn
		_churn_spray.initial_velocity_max = 1.4 + 0.65 * speed * churn
		_churn_spray.scale_amount_min = 0.5 + 0.5 * churn
		_churn_spray.scale_amount_max = 1.0 + 1.4 * churn
	if not water.trail:
		return
	var edge := 0.0
	if _wall_out != Vector3.ZERO:
		edge = spray_strength * signf(_wall_out.dot(travel.cross(Vector3.UP)))
	var at := _board_pivot.global_position - travel * 0.15
	water.trail.feed(id, true, at, travel, edge, clampf(speed / 8.0, 0.0, 1.2), churn, lerpf(0.2, 0.62, skew))


## Auf dem Wasser gegen ein Feature gefahren: langsam genug in die Wand hinein (BUMP_SAVE_SPEED) =
## abgefangen – zurück vor die Wand, der Anteil in die Wand federt ein wenig zurück, entlang der Wand
## rutscht man mit etwas weniger Tempo weiter; dazu Wackler und Stoß-Geräusch. false = Sturz.
func _wall_save(from: Vector3) -> bool:
	if features == null or _obstacle_height(from.x, from.z, true) > from.y + 0.15:
		return false                       # stand schon vorher im Feature: kein Abfangen
	var n := features.wall_normal(Vector2(from.x, from.z), Vector2(pos.x, pos.z), from.y)
	if n == Vector2.ZERO:
		return false
	var vh := Vector2(vel.x, vel.z)
	var into := -vh.dot(n)
	if into > BUMP_SAVE_SPEED:
		return false
	pos.x = from.x
	pos.z = from.z
	var along := vh + n * maxf(into, 0.0)
	vh = along * (1.0 - BUMP_LOSS) + n * maxf(into, 0.0) * BUMP_BOUNCE
	vel.x = vh.x
	vel.z = vh.y
	if into > BUMP_MIN:
		var k := clampf(into / maxf(BUMP_SAVE_SPEED, 0.01), 0.0, 1.0)
		if _bump <= 0.0 or k > _bump_amt * (_bump / BUMP_WOBBLE):
			_bump = BUMP_WOBBLE
			_bump_amt = k
			_bump_side = signf(-Vector3(n.x, 0.0, n.y).dot(right()))   # Wand rechts: Normale zeigt nach links
			wall_bumped.emit(k)
	return true


## Über eine Boje oder einen Steg gerumpelt: kein Sturz, nur ein kleiner Wackler und etwas Tempo weg.
func ups() -> void:
	if mode != Mode.WATER or _ups > 0.0:
		return
	_ups = UPS_TIME
	vel.x *= 0.9
	vel.z *= 0.9
	bumped.emit()


## Nach einem Setup-Wechsel: gemerkte Features vergessen (die alten Teile gibt es nicht mehr).
func forget_features() -> void:
	_slide_part = null
	_line = null
	_line_skip = null


func board_state_text() -> String:
	if mode != Mode.WATER:
		return ""
	if absf(_dpress_vis) > 0.3 and drifting:
		return tr("%s – Drift-Winkel %d°  (erlaubt bis %d°)") % ["NOSEPRESS" if _dpress_vis > 0.0 else "TAILPRESS", roundi(rad_to_deg(dpress_angle)), roundi(rad_to_deg(dpress_allowed))]
	if _release > 0.3:
		return tr("DRIFT – Kante gelöst, Brett rutscht quer (%.1f m/s)") % absf(slip)
	return ""


# ---------------------------------------------------------------- Realistisches Modell

func _load_model() -> void:
	if model_path == "" or not ResourceLoader.exists(model_path):
		return
	var scene: PackedScene = load(model_path)
	_human = scene.instantiate()
	# Modell schaut nach +Z; der Fahrer steht seitlich: Brust zeigt nach +X (lokal)
	_human.rotation.y = _facing() * PI * 0.5
	_human.position.y = 0.06
	add_child(_human)
	var skel := HumanRig.find_skeleton(_human)
	if skel == null:
		_human.queue_free()
		_human = null
		return
	_rig = HumanRig.new(skel)
	_ragdoll = Ragdoll.new(skel, self)
	_ragdoll.splashed.connect(_body_splash)
	_ragdoll.hit_feature.connect(func(_at: Vector3, s: float) -> void: body_hit.emit(s))
	_body_pivot.visible = false
	_dress()
	# Helm am Kopf-Knochen
	_helmet = Helmet.worn(helmet_design)
	_attach_node("head", _helmet)


## Kleidung anziehen (Weste, Hose, Oberteil; andere Figuren: T-Shirt und Hose eingefärbt), siehe RiderLook.
func _dress() -> void:
	_look.vest_color = vest_color
	_look.vest = vest_design
	_look.shorts_color = shorts_color
	_look.pants = pants
	_look.top = top
	_look.hide_feet = true           # Füße stecken in den Bindungen
	_look.sim_rig = null if is_npc else _rig
	_look.dress(_human)


## Stoff je Bild: Fahrtwind = eigene Geschwindigkeit + Wetter-Wind (nur Optik), Beschleunigung geglättet
## (Absprung drückt den Stoff herunter, im Flug schwebt er), Körperachsen aus dem Skelett.
func _step_cloth(delta: float) -> void:
	if not _look.has_cloth() or delta <= 0.0:
		return
	var acc := (vel - _cloth_vel) / delta
	_cloth_vel = vel
	_cloth_acc = _cloth_acc.lerp(acc.limit_length(40.0), minf(delta * 6.0, 1.0))
	var axes := RiderLook.body_axes(_rig.skeleton)
	_look.update_cloth(ClothSim.air() - vel, _cloth_acc, axes[0], axes[1], delta)


## Hängt einen Knoten an einen Knochen; der Knoten ist in Skelett-Achsen der Ruhepose gebaut
## (Ursprung = Knochen, +Y oben, +Z vorne).
func _attach_node(bone: String, node: Node3D) -> void:
	var att := BoneAttachment3D.new()
	att.bone_name = bone
	_rig.skeleton.add_child(att)
	var rest := _rig.rest_global(bone).basis.orthonormalized()
	node.transform = Transform3D(rest.inverse(), Vector3.ZERO)
	att.add_child(node)


## Pose aus der Physik: Füße in den Bindungen, Becken/Oberkörper gegen den Seilzug,
## Knie federn je nach Belastung, Kopf schaut in Fahrtrichtung.
func _pose_human() -> void:
	if _ragdoll.active:
		_swim_from = []
		return
	_human.rotation = Vector3(0.0, _facing() * PI * 0.5, 0.0)
	_human.position = Vector3(0.0, 0.06, 0.0)
	# Schultern locker, außer wenn die Arme über Kopf gehen (Raley, Inverts, Schwimmen)
	_rig.relax = 0.0 if mode == Mode.CRASHED else (1.0 - clampf(absf(_raley_ang), 0.0, 1.0))
	if mode == Mode.CRASHED:
		# Schwimmen: aus der letzten Haltung weich in die Bauchlage übergehen
		if _swim_from.is_empty():
			_swim_from = _rig.snapshot()
			_swim_board_from = _board_pivot.global_transform
			_swim_feet_from = []
			_swim_blend = 0.0
		if _swim_feet_from.is_empty():
			# Fußhaltung der Ausgangslage (auch aus der Ragdoll, siehe _swim) im Brettraum
			_rig.begin()
			_rig.blend_from(_swim_from, 1.0)
			_swim_feet_from = _feet_rel(_swim_board_from)
		_rig.begin()
		_pose_swim()
		if _swim_blend < 1.0:
			var t := smoothstep(0.0, 1.0, _swim_blend)
			var feet := _feet_rel(_board_xf)
			_rig.blend_from(_swim_from, 1.0 - t)
			_board_xf = _swim_board_from.interpolate_with(_board_xf, t)
			_feet_into_board(_board_xf, _swim_feet_from, feet, t)
		return
	_swim_from = []
	if _getup < 1.0:
		# Deep-Water-Start: liegt im Wasser, bis das Seil spannt, dann langsam aufstehen
		_rig.begin()
		_pose_deep_water()
		if _getup > 0.0:
			var lie := _rig.snapshot()
			var lie_board := _board_xf
			var lie_feet := _feet_rel(lie_board)
			_rig.begin()
			_pose_stand()
			var t := smoothstep(0.0, 1.0, _getup)
			var feet := _feet_rel(_board_xf)
			_rig.blend_from(lie, 1.0 - t)
			_board_xf = lie_board.interpolate_with(_board_xf, t)
			_feet_into_board(_board_xf, lie_feet, feet, t)
		if _grab_blend < 1.0 and not _grab_from.is_empty():
			# eben noch geschwommen: aus der Bauchlage weich ins Liegen
			var g := smoothstep(0.0, 1.0, _grab_blend)
			var feet := _feet_rel(_board_xf)
			_rig.blend_from(_grab_from, 1.0 - g)
			_board_xf = _grab_board_from.interpolate_with(_board_xf, g)
			_feet_into_board(_board_xf, _grab_feet_from, feet, g)
		return
	_rig.begin()
	_pose_stand()
	if absf(_dpress_vis) > 0.01:
		_pose_drift_press()


## Ausrichtung beider Füße im Brettraum (zum Überblenden zweier Haltungen).
func _feet_rel(board: Transform3D) -> Array:
	var to_board := board.basis.orthonormalized().inverse() * _rig.skeleton.global_transform.basis.orthonormalized()
	var out: Array = []
	for side: String in ["l", "r"]:
		out.append((to_board * _rig.global_pose("foot_" + side).basis.orthonormalized()).get_rotation_quaternion())
	return out


## Nach dem Überblenden zweier Haltungen (Knochen einzeln gemischt) stehen die Füße irgendwo
## zwischen den beiden Brettlagen: zurück in die Bindungen des überblendeten Bretts.
## Die Knie knicken weiter dorthin, wo die Mischung sie hingelegt hat.
func _feet_into_board(board: Transform3D, rel_a: Array, rel_b: Array, t: float) -> void:
	if rel_a.size() < 2 or rel_b.size() < 2:
		return
	var skel := _rig.skeleton.global_transform
	var skel_inv := skel.affine_inverse()
	var to_skel := skel.basis.orthonormalized().inverse() * board.basis.orthonormalized()
	for i in 2:
		var side := "l" if i == 0 else "r"
		var hip := _rig.global_pose("thigh_" + side).origin
		var knee := _rig.global_pose("calf_" + side).origin
		var foot := skel_inv * (board * Wakeboard.ankle_local(i == 0))
		_rig.leg(side, foot, knee + (knee - (hip + foot) * 0.5))
		var q: Quaternion = (rel_a[i] as Quaternion).slerp(rel_b[i], t)
		_rig.set_end_basis("foot_" + side, to_skel * Basis(q))


## Fortschritt im Sprung 0..1: bisherige Flugzeit / (bisherige + geschätzte Restzeit bis zur Landung).
func _air_phase() -> float:
	var h := maxf(pos.y - maxf(_board_surface(), 0.0), 0.0)
	var rest := (vel.y + sqrt(vel.y * vel.y + 2.0 * GRAVITY * h)) / GRAVITY
	return clampf(air_time / maxf(air_time + rest, 0.01), 0.0, 1.0)


## Landung im Wasser: Spritzer-Kranz und kreisrunde Welle, je heftiger, je schneller man herunterkommt
## (Ollie ca. 4–5 m/s, großer Kicker bis 9 m/s).
func _land_splash(fall: float, vh: Vector3) -> void:
	var k := clampf((fall - 2.0) / 7.0, 0.0, 1.0)
	var at := Vector3(pos.x, water.visible_height_at(pos.x, pos.z) + 0.02, pos.z)
	_land_spray.global_position = at
	_land_spray.initial_velocity_min = 1.2 + 2.5 * k
	_land_spray.initial_velocity_max = 2.5 + 5.0 * k
	_land_spray.scale_amount_min = 0.7 + 0.6 * k
	_land_spray.scale_amount_max = 1.3 + 1.7 * k
	_land_spray.emission_ring_radius = 0.45 + 0.4 * k
	_land_spray.direction = (Vector3.UP * 2.0 + vh * 0.08).normalized()
	_land_spray.restart()
	water.impact(at, 0.8 + 2.4 * k)


## Sturz: ein Körperteil klatscht ins Wasser. Kranz nach oben, mit dem Schwung nach vorne geworfen,
## dazu Welle und Platschen (strength 0..1 aus Aufprall und Masse, siehe Ragdoll.step).
func _body_splash(at: Vector3, strength: float, vh: Vector3) -> void:
	var p := _body_sprays[_body_spray_i]
	_body_spray_i = (_body_spray_i + 1) % _body_sprays.size()
	var k := strength
	p.global_position = at + Vector3(0.0, 0.02, 0.0)
	p.initial_velocity_min = 1.0 + 3.0 * k
	p.initial_velocity_max = 2.5 + 6.5 * k
	p.scale_amount_min = 0.7 + 0.8 * k
	p.scale_amount_max = 1.4 + 2.2 * k
	p.emission_ring_radius = 0.3 + 0.5 * k
	p.emission_ring_inner_radius = 0.1 + 0.25 * k
	p.spread = 45.0 + 20.0 * k
	p.direction = (Vector3.UP * 2.0 + vh * 0.12).normalized()
	p.restart()
	water.impact(at, 0.4 + 1.4 * k)        # mehrere Körperteile kurz nacheinander: Wellen addieren sich
	if _crash_air and not _bombed and water.pool_level(at.x, at.z) > FeaturePart.NONE:
		_bombed = true
		pool_bomb.emit()                     # aus der Luft ins Becken: Arschbombe
	body_splashed.emit(k)


## Sturz: solange der Körper schnell durchs Wasser rutscht, spritzt es vorne weg.
func _crash_spray() -> void:
	var on := false
	if _ragdoll and _ragdoll.active:
		var c := _ragdoll.center()
		var wy := water.height_at(c.x, c.z)
		var v := _ragdoll.velocity()
		var vh := Vector3(v.x, 0.0, v.z)
		var k := clampf((vh.length() - 2.0) / 6.0, 0.0, 1.0)
		on = k > 0.0 and absf(c.y - wy) < 0.35
		if on:
			_skid_spray.global_position = Vector3(c.x, wy + 0.02, c.z) + vh.normalized() * 0.3
			_skid_spray.direction = (Vector3.UP * 1.5 + vh.normalized()).normalized()
			_skid_spray.initial_velocity_min = 0.6 * vh.length()
			_skid_spray.initial_velocity_max = 0.9 * vh.length()
			_skid_spray.scale_amount_min = 0.6 + 0.6 * k
			_skid_spray.scale_amount_max = 1.2 + 1.6 * k
	_skid_spray.emitting = on


## Wovon man abspringt (für den Trick-Namen): aus dem Wasser = Ollie, vom Kicker (auch Cheese Wedge,
## Bump-Seite, Transition Curb) oder von einer Safety/Auffahrt; sonst von einem Slider o. Ä.
func _launch_surface() -> String:
	var p: FeaturePart = features.part_at(pos.x, pos.z) if (features and pos.y > 0.05) else null
	if p == null:
		return "water"
	if (p.type == "ramp" and not p.part_id.contains("safety")) or p.kicker or (p.type == "bump" and p.on_ramp(pos)):
		return "kicker"
	if p.on_ramp(pos) or p.part_id.contains("safety"):
		return "safety"
	return "feature"


## Bezugsrahmen der Figur: normal der Fahrer selbst, beim Raley um den Griff geschwungen
## (Drehung um die Brettlängsachse, Füße weg vom Seil nach oben, Brust zum Wasser).
func _pose_frame() -> Transform3D:
	var xf := _swing_frame()
	if absf(_flip) > 0.001:
		# Überschlag um die Körpermitte; Frontroll = Brust voran (lokal +X)
		var c := Vector3(0.0, 0.9, 0.0)
		var f := Basis(Vector3.BACK, -_flip * _facing())
		xf *= Transform3D(f, c - f * c)
	return xf


## Becken beim Lösen (Welt): überblendet wird seine Lage zum Brett, sonst würden die Beine unterwegs zu lang. up = Knöchel -> Becken ohne diese Haltung.
func _rel_pelvis(board: Transform3D, up: Vector3) -> Vector3:
	var ankle := (Wakeboard.ankle_local(true) + Wakeboard.ankle_local(false)) * 0.5
	if _rel_mix <= 0.0:
		return board * ankle + up
	var rel := _rel_pose()
	var a := up + _rel_board.basis * (Basis(Vector3.UP, PI) * ankle if goofy else ankle)
	if _rel_time() < REL_HOLD:             # anfangs aus der Haltung heraus, in der man beim Laden saß
		a = global_transform.basis.orthonormalized() * _hip_seat
	var b: Vector3 = rel[1] - (rel[0] as Transform3D).origin
	return board.origin + a.normalized().slerp(b.normalized(), _rel_mix) * lerpf(a.length(), b.length(), _rel_mix)


## Kein Bein ganz durchgedrückt (sonst rastet das Knie ein und knickt danach hart ein): so weit rückt das Becken weich zum Brett hin.
func _soft_reach(board: Transform3D) -> Vector3:
	var skel := _rig.skeleton.global_transform
	var move := Vector3.ZERO
	for s: String in ["l", "r"]:
		var hip_at := _rig.global_pose("thigh_" + s).origin
		var knee_at := _rig.global_pose("calf_" + s).origin
		var a := hip_at.distance_to(knee_at)
		var b := knee_at.distance_to(_rig.global_pose("foot_" + s).origin)
		var most := sqrt(a * a + b * b - 2.0 * a * b * cos(deg_to_rad(REL_KNEE)))
		var d := board * Wakeboard.ankle_local(s == "l") - (skel * hip_at + move)
		move += d.normalized() * 0.015 * log(1.0 + exp((d.length() - most) / 0.015))
	return move


## Haltung beim Lösen aus ReleasePose (Welt): [Brett, Becken, Drehung des Oberkörpers].
func _rel_pose() -> Array:
	var x := _rel_time() / REL_HOLD
	var nose := forward() * _raley_lead
	nose = Vector3(nose.x, 0.0, nose.z).normalized()
	var out := nose.cross(Vector3.UP) * _raley_side * _raley_lead        # quer zum Brett wie der Raley-Schwung: am Seil ausgerichtet stellten sich Brett und Körper schräg
	var legs := deg_to_rad(SBendPose.at(ReleasePose.LEGS, x))
	var reach := SBendPose.at(ReleasePose.REACH, x)
	var down := (Vector3.DOWN * cos(legs) + out * sin(legs))             # Becken -> Brett
	var pelvis := global_position + out * SBendPose.at(ReleasePose.HIP, x) + Vector3.UP * (cos(legs) * reach + BOARD_Y)
	var lead := SBendPose.at(ReleasePose.AHEAD, x)
	var at := pelvis + down * sqrt(maxf(reach * reach - lead * lead, 0.01)) + nose * lead
	var z := -nose * _raley_lead
	var body := Basis(Vector3.UP.cross(-out), deg_to_rad(SBendPose.at(ReleasePose.TORSO, x)))
	return [Transform3D(Basis((-down).cross(z), -down, z), at), pelvis, body]      # Brett quer zu den Beinen


## Bezugsrahmen nur mit dem Raley-Schwung (ohne Überschlag).
func _swing_frame() -> Transform3D:
	var xf := global_transform
	if _raley_ang > 0.001:
		var p := Vector3(0.2 * _facing(), 0.86 - 0.34 * minf(_crouch, 1.0), -0.2)      # Griff vor der vorderen Hüfte
		var r := Basis(Vector3.BACK, _raley_side * _raley_ang)
		xf *= Transform3D(r, p - r * p)
	return xf


## Press bezogen auf das Brett-Ende in Fahrtrichtung: > 0 = vorderes Ende (lokal -Z) gedrückt,
## < 0 = hinteres. Fährt man switch (Twin-Tip rückwärts, z. B. 50-50 andersherum eingerastet),
## ist vorne lokal +Z – sonst wäre beim Nosepress alles seitenverkehrt.
## Im Boardslide steht das Brett quer zur Fahrt: dann bleibt die zuletzt klare Richtung (sonst
## springt der Press bei jedem kleinen Winkel zwischen Nose und Tail hin und her).
func _press_local() -> float:
	var vh := Vector3(vel.x, 0.0, vel.z)
	if vh.length() > 0.5:
		var d := vh.normalized().dot(forward())
		if absf(d) > 0.5:
			_press_lead = -1.0 if d < 0.0 else 1.0
	return _press_vis * _press_lead


## Kippung des Bretts beim Press (rad, + Nose, - Tail). 50-50-Tailpress: erst flach, dann steigt die Nose immer weiter.
func _press_tilt() -> float:
	var ang := PRESS_ANG * _press_vis
	if _press_vis < 0.0:
		ang *= lerpf(SBendPose.at(TailpressPose.TILT, _tail_t), 1.0, _press_bs_vis)
	return ang * lerpf(1.0, lerpf(BoardPressPose.TILT[0], BoardPressPose.TILT[1], _press_back), _press_bs_vis)


## So weit läge das gekippte, gebogene Brett unter (-) bzw. über (+) dem Slider, wenn man es um die Mitte dreht:
## längs berührt es mit dem tiefsten Punkt, im Boardslide liegt die Stelle 0,55 m vor der Mitte auf.
func _press_contact(ang: float) -> float:
	var low := 0.0
	for i in 16:
		var s := Wakeboard.LENGTH * 0.5 * i / 15.0
		low = minf(low, Wakeboard.bent_bottom(_bend.x, s) * cos(ang) - s * sin(ang))
	return lerpf(low, Wakeboard.bent_bottom(_bend.x, 0.55) * cos(ang) - 0.55 * sin(ang), _press_bs_vis)


## Brettlage im Stehen (Fahrerposition, gekippt mit der Kante).
func _board_stand_xf(nolli := true) -> Transform3D:
	var roll := _lean_roll * lerpf(lerpf(0.35 + 0.45 * _edge_vis, HEEL_EDGE, _heel), TOE_EDGE, _toe_on) * (1.0 - 0.85 * _release_vis)
	# gekantet steht das Brett deutlich auf der Kante; es kippt um die Kante im Wasser, darum etwas höher
	var lift := (_toe_on * 0.1 + _heel * 0.13) * absf(sin(roll))
	var xf := _pose_frame() * Transform3D(Basis.from_euler(Vector3(0.0, 0.0, roll)), Vector3(0.0, BOARD_Y + lift, 0.0))
	var pl := _press_local()
	if absf(pl) > 0.01:
		# Press: Brett kippt um die Nose (↑) bzw. das Tail (↓), das andere Ende hebt ab
		var pv := Vector3(0.0, 0.0, -0.55 * signf(pl))
		var ang := _press_tilt() * _press_lead
		var b := Basis(Vector3.RIGHT, -ang)
		# Boardslide: Fahrer und Brett rücken zur Seite, bis Nose bzw. Tail über dem Slider liegt
		var shift := -pv * _press_bs_vis * minf(absf(pl), 1.0)
		press_tip = xf * (pv + shift)          # Brett-Ende, mit dem geslidet wird (Kamera)
		var at := pv - b * pv + shift
		at.y = -_press_contact(absf(ang))      # das gebogene Ende liegt auf dem Slider auf
		xf *= Transform3D(b, at)
	if absf(_dpress_vis) > 0.001:
		# Drift-Press: Brett kippt um das Ende im Wasser (lokal -Z = vorderer Fuß, auch bei Goofy)
		var db := _dpress_board()
		var pv := Vector3(0.0, -0.03, DPRESS_END * signf(-db))
		var b := Basis(Vector3.RIGHT, -DPRESS_ANG * db)
		press_tip = xf * pv
		xf *= Transform3D(b, pv - b * pv)
	if nolli and _nolli_vis > 0.001:
		# Nolli: Brett kippt um die Nose (Ende Richtung Seil), das Tail hebt ab
		var nv := Vector3(0.0, 0.0, -0.62 * _nolli_lead)
		var nb := Basis(Vector3.RIGHT, -_nolli_vis * _nolli_lead)
		xf *= Transform3D(nb, nv - nb * nv)
	if _rel_mix > 0.0:
		_rel_board = Transform3D(xf.basis.orthonormalized(), xf.origin)
		xf = _rel_board.interpolate_with(_rel_pose()[0], _rel_mix)
	if goofy:
		# Goofy: rechter Fuß vorne – das Twin-Tip-Brett steht einfach andersherum unter dem Fahrer
		xf *= Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	return xf


## +1 Regular (Brust zeigt lokal +X, linker Fuß vorne), −1 Goofy.
func _facing() -> float:
	return -1.0 if goofy else 1.0


## Brett (Oberseite zeigt nach board_up, Länge quer = lateral) mit den Füßen darin;
## Becken an pelvis_world, Körper mit Kopf Richtung body_up und Brust Richtung face.
func _pose_body_with_board(pelvis_world: Vector3, body_up: Vector3, face: Vector3,
		board_center: Vector3, board_up: Vector3, lateral: Vector3, knee_pole: Vector3) -> void:
	var skel := _rig.skeleton.global_transform
	var skel_inv := skel.affine_inverse()
	var skel_b := skel.basis.orthonormalized()
	var to_skel := func(bw: Basis) -> Basis: return skel_b.inverse() * bw * skel_b
	var w := HumanRig._frame_rot(skel_b * Vector3.UP, skel_b * Vector3.BACK, body_up.normalized(), face.normalized())
	_rig.set_pelvis(skel_inv * pelvis_world, to_skel.call(w))
	# Brett: Längsachse quer zum Körper, linker (vorderer) Fuß auf der linken Körperseite
	var left := body_up.cross(face).normalized()
	var zb := lateral.normalized()
	if (zb.dot(left) > 0.0) != (Wakeboard.ankle_local(true).z > 0.0):
		zb = -zb
	var yb := (board_up - zb * board_up.dot(zb)).normalized()
	var b := Basis(yb.cross(zb), yb, zb)
	var ank := (Wakeboard.ankle_local(true) + Wakeboard.ankle_local(false)) * 0.5
	_board_xf = Transform3D(b, board_center - b * ank)
	var foot_front := _board_xf * Wakeboard.ankle_local(true)
	var foot_back := _board_xf * Wakeboard.ankle_local(false)
	_rig.leg("l", skel_inv * foot_front, skel_inv * (knee_pole + left * 0.12))
	_rig.leg("r", skel_inv * foot_back, skel_inv * (knee_pole - left * 0.12))
	var rb := global_transform.basis.orthonormalized()
	var board_rel := b * rb.inverse()
	if goofy:
		board_rel = board_rel * Basis(rb * Vector3.UP, PI)    # Ruhelage gilt zum ungedrehten Fahrer (wie _pose_legs)
	for front: bool in [true, false]:
		var fb := "foot_l" if front else "foot_r"
		var fw := board_rel * Basis(rb * Vector3.UP, Wakeboard.foot_yaw(front))
		_rig.set_end_basis(fb, skel_b.inverse() * fw * skel_b * _rig.rest_global(fb).basis)


## Schwimmen in Bauchlage (Kraulen), Knie gebeugt: das Brett an den Füßen hinten oben.
func _pose_swim() -> void:
	var f := forward()
	var wy := water.visible_height_at(pos.x, pos.z)
	var ph := _swim_phase
	var pelvis := Vector3(pos.x, wy - 0.1 + 0.02 * sin(ph * 2.0), pos.z)
	var body_up := f + Vector3.UP * 0.15                      # Kopf etwas aus dem Wasser
	var face := Vector3.DOWN + f * 0.15
	var left := body_up.normalized().cross(face.normalized()).normalized()
	_pose_body_with_board(pelvis, body_up, face,
		pelvis - f * 0.5 + Vector3.UP * 0.5, Vector3.DOWN + f * 0.25, left,
		pelvis - f * 0.45 + Vector3.DOWN * 0.6)
	var skel := _rig.skeleton.global_transform
	var skel_inv := skel.affine_inverse()
	# Kraularme: Zug unter Wasser nach hinten, Rückholen über Wasser mit hohem Ellbogen
	for side: String in ["l", "r"]:
		var lat := left if side == "l" else -left
		var t := fposmod(ph + (0.0 if side == "l" else PI), TAU) / TAU
		var sh := skel * _rig.global_pose("upperarm_" + side).origin
		var hand: Vector3
		var pole: Vector3
		if t < 0.5:
			var u := t / 0.5
			hand = sh + f * lerpf(0.62, -0.35, u) + Vector3.UP * (-0.12 - 0.28 * sin(PI * u)) + lat * 0.05
			pole = sh + lat * 0.5 + Vector3.UP * 0.1
		else:
			var u := (t - 0.5) / 0.5
			hand = sh + f * lerpf(-0.35, 0.62, u) + Vector3.UP * (0.12 + 0.18 * sin(PI * u)) + lat * 0.22
			pole = sh + Vector3.UP * 0.6 + lat * 0.3 - f * 0.1
		_rig.arm(side, skel_inv * hand, skel_inv * pole)
	_rig.look_at(skel_inv * (pelvis + f * 3.0 + Vector3.UP * 0.6))


## Deep-Water-Start: zurückgelehnt im Wasser, Knie an der Brust, Brett quer vor sich,
## Spitzen aus dem Wasser, Handle zwischen den Knien.
func _pose_deep_water() -> void:
	var f := Vector3(rope_dir.x, 0.0, rope_dir.z)
	f = f.normalized() if f.length() > 0.1 else forward()
	var wy := water.visible_height_at(pos.x, pos.z)
	var a := 1.0                                               # zurückgelehnt (rad)
	var body_up := Vector3.UP * cos(a) - f * sin(a)
	var face := f * cos(a) + Vector3.UP * sin(a)
	var pelvis := Vector3(pos.x, wy - 0.32, pos.z) - f * 0.1
	var left := Vector3.UP.cross(f).normalized()
	_pose_body_with_board(pelvis, body_up, face,
		pelvis + f * 0.8 + Vector3.UP * 0.34, -f + Vector3.UP * 1.2, left,
		pelvis + f * 0.4 + Vector3.UP * 0.9)
	_dw_handle = pelvis + f * 0.62 + Vector3.UP * 0.42
	var skel_inv := _rig.skeleton.global_transform.affine_inverse()
	_rig.look_at(skel_inv * (pelvis + f * 6.0 + Vector3.UP * 1.0))


## Stehen auf dem Brett.
func _pose_stand() -> void:
	var skel_inv := _rig.skeleton.global_transform.affine_inverse()
	var rb := _pose_frame().basis.orthonormalized()
	var board := _board_stand_xf()
	_board_xf = board
	var foot_front := board * Wakeboard.ankle_local(true)    # linker Fuß Richtung Nose
	var foot_back := board * Wakeboard.ankle_local(false)
	var mid := (foot_front + foot_back) * 0.5
	if _nolli_vis > 0.001:
		# Nolli: Becken hebt nur wenig mit, die Knie ziehen das Tail hoch
		var flat := _board_stand_xf(false)
		var mid0 := (flat * Wakeboard.ankle_local(true) + flat * Wakeboard.ankle_local(false)) * 0.5
		mid = mid0.lerp(mid, NOLLI_PELVIS)
	# Drift-Haltung; nach dem Drift erst wieder weg, wenn der Griff vor dem Körper ist
	var passing := mode == Mode.WATER and attached and (drifting or _drift_vis > 0.0 and absf(_pass_psi) > 1.2 and _toe_on < 0.05)
	_drift_vis = move_toward(_drift_vis, 1.0 if passing else 0.0, get_process_delta_time() * 6.0)
	var pdt := maxf(get_process_delta_time(), 0.0001)
	var yaw_v := global_basis.get_euler().y
	var dyaw := wrapf(yaw_v - _drift_yaw, -PI, PI)
	var spinning := smoothstep(1.0, 3.0, absf(dyaw) / pdt) * _drift_vis
	_drift_yaw = yaw_v
	_drift_turn = lerpf(_drift_turn, spinning, 1.0 - exp(-pdt * 8.0))
	_step_spin_body(dyaw, spinning, pdt)
	var hip_h := 0.84 - 0.36 * _crouch + _spin_rise - SLIDE_KNEES * _slide_vis * (1.0 - _crouch)            # tief in den Knien: Becken ~0,5 m über den Füßen
	var lean_local := Vector3(-sin(_lean_roll) * lerpf(0.55, TOE_LEGS, _toe_on), hip_h * cos(_lean_roll) * cos(_lean_pitch), sin(_lean_pitch) * 0.4)
	var pelvis_world := mid + rb * lean_local
	# Becken- und Oberkörperneigung (Welt -> Skelettraum)
	var skel_b := _rig.skeleton.global_transform.basis.orthonormalized()
	var rb0 := global_transform.basis.orthonormalized()
	# Raley: Becken/Oberkörper schwingen nur teilweise mit (Hohlkreuz, Kopf Richtung Griff)
	var torso_l := Basis(Vector3.BACK, RALEY_TORSO * _raley_side * _raley_ang - _flip * _facing())
	var rel := _rel_pose() if _rel_mix > 0.0 else []
	if _rel_mix > 0.0:
		torso_l = torso_l.slerp(rb0.inverse() * (rel[2] as Basis) * rb0, _rel_mix)
	var torso := rb0 * torso_l
	_raley_chest = torso * Vector3.RIGHT * _facing()    # Brust-/Bauchseite (für den Griff beim Raley)
	var upright := lerpf(lerpf(1.0, HEEL_TORSO, _heel), HEEL_SIT, _heel_hold)
	var stand := 1.0 - _rel_mix            # beim Lösen steht die Neigung schon in der Tabelle
	var lean_w := torso * Basis.from_euler(Vector3(_lean_pitch * 0.5, 0.0, _lean_roll * 0.6 * upright) * stand) * rb0.inverse()
	var to_skel := func(bw: Basis) -> Basis: return skel_b.inverse() * bw * skel_b
	# Oberkörper zum Seil drehen und etwas weiter zurücklehnen
	var rope_h := Vector3(rope_dir.x, 0.0, rope_dir.z)
	var chest := rb * Vector3.RIGHT * _facing()
	var twist := 0.0
	if rope_h.length() > 0.1 and attached:
		# einhändig bleibt der Oberkörper offen, kaum zum Seil verdreht
		var turn := lerpf(0.75, 0.22, smoothstep(0.0, 1.0, _one))
		var to_rope := chest.signed_angle_to(rope_h.normalized(), Vector3.UP)
		if _toe_on > 0.001:                # nicht über den Rücken auf die andere Seite kippen
			to_rope = _toe_angle(chest, rope_h) * signf(chest.signed_angle_to(rb * Vector3.FORWARD * _toe_end, Vector3.UP))
		twist = clampf(to_rope, -1.4 - 0.35 * _toe, 1.4 + 0.35 * _toe) * lerpf(turn, 0.97, _toe) * (1.0 - _raley_ang / RALEY_MAX)   # Raley/Invert: Körper gerade gestreckt
		# im Drift mit dem Rücken zum Seil steht der Oberkörper gerade über dem Brett (sonst schlägt er dort auf die andere Seite um)
		twist *= 1.0 - _drift_vis * smoothstep(deg_to_rad(lerpf(80.0, 0.0, _drift_turn)), deg_to_rad(155.0), absf(to_rope))
		if _air_vis > 0.0 and _air_hold >= 0:
			# Drehen in der Luft: der Oberkörper bleibt zur haltenden Hand gedreht, auch über den Rücken hinaus; erst nach dem Umgreifen dreht er vor
			var hs := 1.0 if _air_hold == 0 else -1.0
			var ob := hs * to_rope
			if ob < -1.05:
				ob += TAU
			var at_side := clampf(ob, -1.4, 1.4) * 0.4             # einhändig: Brust offener als mit beiden Händen
			var lag := AIR_LAG * (1.0 - smoothstep(0.1, 0.4, _air_down))
			twist = lerpf(twist, hs * lerpf(at_side, lag, smoothstep(PI * 0.5, PI, ob)), _air_vis)
		if _slide_vis > 0.0:
			# Slider: vor der Brust gerade, längs etwas offen, Rücken voran (FS Boardslide) weit zum Seil aufgedreht
			var hs := 1.0 if (_air_hold if _air_on and _air_hold >= 0 else _one_hand) == 0 else -1.0
			var ob := hs * to_rope
			if ob < deg_to_rad(-120.0):
				ob += TAU
			var open := lerpf(clampf(ob, -0.6, PI * 0.5) * 0.22, deg_to_rad(SLIDE_OPEN), smoothstep(PI * 0.5, PI * 0.95, ob))
			if _press_pass():
				open = 0.0                 # FS-Press: zum Übergeben beide Schultern gleich weit vom Seil, sonst reicht die andere Hand nicht hin
			twist = lerpf(twist, hs * open, _slide_vis)
	# auf dem Wasser dreht der Rumpf zügig, aber nie in einem Bild auf die andere Seite
	twist *= 1.0 - _air_roll
	var twist_soft := mode == Mode.WATER and (not is_sliding() or _slide_vis > 0.0) or _air_vis > 0.0 or _air_roll > 0.0 \
		or _raley and mode == Mode.AIR      # beim Raley kippt die Brustrichtung über das Seil: der Rumpf sprang sonst in einem Bild um 60°
	var twist_dt := maxf(get_process_delta_time(), 0.0001)
	if twist_soft and mode == Mode.AIR:
		# in der Luft mit Anlauf und Auslauf: der Rumpf ruckt nicht los, wenn eine Hand loslässt
		_twist_vel = lerpf(_twist_vel, clampf((twist - _twist_vis) * 16.0, -TWIST_RATE, TWIST_RATE), 1.0 - exp(-twist_dt * 30.0))
		_twist_vis += _twist_vel * twist_dt
	else:
		var twist_was := _twist_vis
		_twist_vis = move_toward(_twist_vis, twist, TWIST_RATE * twist_dt) if twist_soft else twist
		_twist_vel = clampf((_twist_vis - twist_was) / twist_dt, -TWIST_RATE, TWIST_RATE)
	twist = _twist_vis
	var spine_w := Basis(Vector3.UP, twist) * (rb * Basis.from_euler(Vector3(_lean_pitch * 0.4, 0.0, _lean_roll * 0.4 * upright - 1.4 * _tuck * _facing())) * rb.inverse())   # eingerollt: Brust zu den Knien
	if _slide_vis > 0.0 and _press_bs_vis > 0.0 and rope_h.length() > 0.1:
		spine_w = Basis(rope_h.cross(Vector3.UP).normalized(), deg_to_rad(SLIDE_LEAN) * _slide_vis * _press_bs_vis) * spine_w
	if _spin_bow > 0.001:
		# Übergabe hinter dem Rücken: nur der Oberkörper kippt nach vorne
		spine_w = Basis(Vector3.UP.cross(chest.rotated(Vector3.UP, twist)).normalized(), _spin_bow) * spine_w
	# toeside gekantet dreht das Becken mit (um die Körperachse), die Wirbelsäule entsprechend weniger: Schultern bleiben, wo sie sind
	var hip_turn := clampf(twist * 0.5, -deg_to_rad(TOE_HIP), deg_to_rad(TOE_HIP)) * _toe_on + twist * SLIDE_HIP * _slide_vis * (1.0 - _toe_on)
	var hip_w := Basis((lean_w * rb0 * Vector3.UP).normalized(), hip_turn)
	_rig.set_pelvis(skel_inv * pelvis_world, to_skel.call(hip_w * lean_w))
	if _heel_hold > 0.001:
		pelvis_world += _push_front_leg(board, rb)
		_rig.set_pelvis(skel_inv * pelvis_world, to_skel.call(hip_w * lean_w))
	if _rel_mix > 0.0:
		pelvis_world = _rel_pelvis(board, pelvis_world - mid)
		_rig.set_pelvis(skel_inv * pelvis_world, to_skel.call(hip_w * lean_w))
		pelvis_world += _soft_reach(board) * smoothstep(0.0, 0.3, _rel_mix)
		_rig.set_pelvis(skel_inv * pelvis_world, to_skel.call(hip_w * lean_w))
	_rig.bend_spine(to_skel.call(spine_w * hip_w.inverse()).get_rotation_quaternion())
	_pose_legs(board, pelvis_world)
	_hip_at = pelvis_world
	if mode == Mode.WATER:
		_hip_seat = global_transform.basis.orthonormalized().inverse() * (pelvis_world - board.origin)
	# Kopf: in Fahrtrichtung bzw. zum Seil
	var look_dir := Vector3(vel.x, 0.0, vel.z)
	if look_dir.length() < 1.0:
		look_dir = rope_h if rope_h.length() > 0.1 else forward()
	var level := smoothstep(0.0, 1.0, maxf(_drift_vis, _air_vis * (1.0 - _tuck) * smoothstep(PI, PI * 0.5, absf(wrapf(_flip, -PI, PI)) + PI * 0.4)))
	if level < 1.0:
		_rig.look_at(skel_inv * (pelvis_world + rb * Vector3.UP * 0.8 + look_dir.normalized() * 10.0))
	if level > 0.0:
		# im Drift und beim Drehen in der Luft: Kopf aufrecht, Blick waagrecht in Fahrtrichtung, soweit der Hals reicht; geht es hinter den Rücken, schaut er mit der Brust
		var c := _torso_frame()[2] as Vector3
		var off := c.signed_angle_to(look_dir.normalized(), Vector3.UP)
		off = clampf(off, -1.15, 1.15) * (1.0 - smoothstep(deg_to_rad(100.0), deg_to_rad(170.0), absf(off)))
		_rig.level_head(skel_b.inverse() * c.rotated(Vector3.UP, off), skel_b.inverse() * Vector3.UP, level)
	if _head_back > 0.0:
		# Backroll: Gesicht von der Brust Richtung Scheitel gekippt, vom Oberkörper aus gerechnet
		var at_l := _rig.global_pose("upperarm_l").origin
		var at_r := _rig.global_pose("upperarm_r").origin
		var tall := ((at_l + at_r) * 0.5 - _rig.global_pose("pelvis").origin).normalized()
		var front := (at_l - at_r).cross(tall).normalized()
		var tip := deg_to_rad(BACK_HEAD)
		_rig.level_head(front * cos(tip) + tall * sin(tip), tall * cos(tip) - front * sin(tip), smoothstep(0.0, 1.0, _head_back))


## Heelside gekantet und Sprung gedrückt (Raley): nur das vordere Bein drückt sich durch, das hintere bleibt gebeugt. Vorgegeben sind die
## Kniewinkel, das Becken rückt dafür zum hinteren Fuß (Schnitt zweier Kreise um die Knöchel). Gibt die Verschiebung des Beckens zurück.
func _push_front_leg(board: Transform3D, rb: Basis) -> Vector3:
	var skel := _rig.skeleton.global_transform
	var fwd := rb * Vector3.FORWARD * (1.0 if _heel_side >= 0.0 else -1.0)
	var up := rb * Vector3(-sin(_lean_roll), cos(_lean_roll), 0.0)          # vom Brett zum Becken
	var left_front := (board * Wakeboard.ankle_local(true) - board * Wakeboard.ankle_local(false)).dot(fwd) > 0.0
	var pop := smoothstep(0.0, HEEL_POP, _air_phase()) if mode == Mode.AIR else 0.0      # Auslösen: aufstehen
	var mid: Array[Vector2] = []           # [hinten, vorne]
	var reach: Array[float] = []
	for front: bool in [false, true]:
		var s := "l" if front == left_front else "r"
		var hip_at := _rig.global_pose("thigh_" + s).origin
		var knee_at := _rig.global_pose("calf_" + s).origin
		var a := hip_at.distance_to(knee_at)
		var b := knee_at.distance_to(_rig.global_pose("foot_" + s).origin)
		var d := board * Wakeboard.ankle_local(s == "l") - skel * hip_at
		var knee := deg_to_rad(lerpf(HEEL_FRONT, HEEL_POP_FRONT, pop) if front else lerpf(HEEL_REAR, HEEL_POP_REAR, pop))
		var want := sqrt(a * a + b * b - 2.0 * a * b * cos(knee))
		want = lerpf(d.length(), want, _heel_push if front else _heel_hold)
		var x := d.dot(fwd)
		var y := d.dot(up)
		mid.append(Vector2(x, y))
		reach.append(sqrt(maxf(want * want - (d.length_squared() - x * x - y * y), 0.01)))
	var span := mid[1] - mid[0]
	var along := (reach[0] * reach[0] - reach[1] * reach[1] + span.length_squared()) / (2.0 * span.length())
	var move := mid[0] + span.normalized() * along + Vector2(-span.y, span.x).normalized() * sqrt(maxf(reach[0] * reach[0] - along * along, 0.0))
	return fwd * move.x + up * move.y


## Körper beim Drehen im Drift (nur Haltung): zum Schwungholen einmal in die Knie, dann gestreckt drehen; der Oberkörper kippt nach vorne,
## solange die Handle hinter dem Rücken ist. Danach und beim Aufhören zurück in den normalen Stand.
func _step_spin_body(dyaw: float, spinning: float, dt: float) -> void:
	if spinning > 0.0:
		_spin_ang = dyaw if _spin_ang * dyaw < 0.0 else _spin_ang + dyaw      # andere Richtung = neu Schwung holen
	elif _drift_turn < 0.1:
		_spin_ang = 0.0
	var a := absf(_spin_ang)
	var dip := smoothstep(0.0, deg_to_rad(30.0), a) * (1.0 - smoothstep(deg_to_rad(45.0), deg_to_rad(110.0), a))
	var rise := lerpf(DRIFT_TALL * _drift_turn, -DRIFT_DIP, dip) * _drift_vis
	_spin_rise = lerpf(_spin_rise, rise, 1.0 - exp(-dt * 14.0))
	# in der Luft genauso; landet man mit der Handle hinter dem Rücken (180 backside), bis kurz vor der Landung nur leicht
	var bow_w := _drift_vis
	if _air_on and _drift_vis < 0.5:
		var passing := _air_to >= 0 or absf(_air_rate) > 2.5 or mode != Mode.AIR or _air_phase() > 0.85
		bow_w = maxf(bow_w, _air_vis * (1.0 - _air_roll) * (1.0 if passing else AIR_WAIT))
	var bow := DRIFT_BOW * bow_w * smoothstep(deg_to_rad(80.0), deg_to_rad(150.0), absf(_pass_psi)) * (1.0 - smoothstep(0.0, 0.5, absf(_dpress_vis)))
	_spin_bow = lerpf(_spin_bow, bow, 1.0 - exp(-dt * 20.0))


## Oberkörper in der Welt: [Becken, Schultermitte, Brustrichtung waagrecht, zur linken Seite waagrecht].
func _torso_frame() -> Array:
	var skel := _rig.skeleton.global_transform
	var l := skel * _rig.global_pose("upperarm_l").origin
	var r := skel * _rig.global_pose("upperarm_r").origin
	var side := Vector3(l.x - r.x, 0.0, l.z - r.z).normalized()
	return [skel * _rig.global_pose("pelvis").origin, (l + r) * 0.5, side.cross(Vector3.UP).normalized(), side]


## Drehen in der Luft: wer hält gerade? Vor der Brust wechselt die Handle von Hand zu Hand (kurz beide), hinter dem Rücken so spät wie
## möglich: beim Weiterdrehen gleich hinter der Wirbelsäule, ohne weitere Drehung erst bei der Landung. Gelandet wird einhändig.
func _step_air_pass(dt: float) -> void:
	dt = maxf(dt, 0.0001)
	var yaw_v := yaw                   # nicht aus der Lage im Raum: kopfüber kippt der Winkel um 180 Grad
	var air := mode == Mode.AIR
	if air and not _air_on and (_raley and not spin_free or (_raley or absf(_flip) > 0.05) and absf(_steer) < 0.1):
		_air_base += wrapf(yaw_v - _air_yaw, -PI, PI)      # der Raley dreht das Brett von selbst zurück, in der Rolle zieht das Seil es herum: keine Drehung des Fahrers
	elif air:
		_air_spin += wrapf(yaw_v - _air_yaw, -PI, PI)
	else:
		_air_spin = 0.0
		_air_base = wrapf(yaw_v - atan2(-vel.x, -vel.z), -PI * 0.5, PI * 0.5) if horizontal_speed() > 1.0 else 0.0
	_air_yaw = yaw_v
	var dpsi := wrapf(_pass_psi - _air_psi, -PI, PI)
	_air_psi = _pass_psi
	_air_rate = lerpf(_air_rate, dpsi / dt, 1.0 - exp(-dt * 25.0))
	var rolling := air and absf(_flip) > 0.05
	var from := AIR_ROLL_SPIN if rolling else AIR_PASS_FROM
	if _one > 0.5 and not rolling:
		# einhändig abgesprungen: dreht man selbst, muss die freie Hand früh los; dreht sich nur das Brett zur Flugrichtung zurück, bleibt die Hand
		from = 0.06 if absf(_steer) > 0.5 else AIR_ROLL_SPIN * 1.5
	_air_roll = move_toward(_air_roll, 1.0 if rolling and not _air_on else 0.0, dt * 9.0)
	var slide := _slide_one()
	if not _air_on:
		if air and absf(_air_spin) > from and _hpass_on > 0.5:
			_air_on = true
			_air_hold = -1
			_air_to = -1
			_air_single = _one > 0.5
			if _air_single:                    # einhändig abgesprungen: die vordere Hand hält weiter, die andere ist schon frei
				_air_hold = _one_hand
				_air_own = _pass_psi if _air_hold == 0 else -_pass_psi
				_hpass_free = Vector2(0.0, 1.0) if _one_hand == 0 else Vector2(1.0, 0.0)
				_back_phi[1 - _one_hand] = INF
		elif slide and _one > 0.5 and _hpass_on > 0.5 and _slide_swap(_one_hand):
			# auf dem Slider über den Boardslide hinaus weitergedreht: jetzt muss die andere Hand übernehmen
			_air_on = true
			_air_single = true
			_air_hold = _one_hand
			_air_to = -1
			_air_own = _pass_psi if _air_hold == 0 else -_pass_psi
			_air_own += TAU if _air_own < -PI * 0.75 else 0.0
			_air_down = 0.0
			_hpass_free = Vector2(0.0, 1.0) if _one_hand == 0 else Vector2(1.0, 0.0)
			_back_phi[1 - _one_hand] = INF
		else:
			_air_vis = move_toward(_air_vis, 0.0, dt * 6.0)
			return
	_air_down = 0.0 if air else _air_down + dt
	if not (air or mode == Mode.WATER) or drifting or is_sliding() and not slide or _hpass_on < 0.05:      # Sturz, Drift: eigene Regeln
		_air_on = false
		return
	if slide and _air_hold < 0:                # beidhändig auf dem Slider gelandet: die hintere Hand lässt gleich los (_step_one_hand)
		_air_on = false
		return
	var out_of_back := _air_hold < 0 or _back_phi[1 - _air_hold] == INF or _back_phi[1 - _air_hold] > -0.1
	var settle := slide and _air_hold >= 0 and _air_to < 0 and _air_down > 0.05 and not _slide_swap(_air_hold) and (out_of_back or _air_down > 0.8)
	if settle:                                 # Slider: fertig gedreht, weich zurück in die einhändige Haltung (_one läuft gegengleich)
		if _air_vis >= 1.0 or _one <= 0.0:
			_one_hand = _air_hold
		_air_vis = move_toward(_air_vis, 0.0, dt * 4.5)
	else:
		_air_vis = move_toward(_air_vis, 1.0, dt * (5.0 if _one > 0.0 and not slide or _press_pass() else 9.0))      # einhändig abgesprungen: weicher in die Haltung beim Drehen
	var front := deg_to_rad(AIR_FRONT)
	if _air_hold < 0:
		# beide vor der Brust: los lässt die Hand, von der sich das Seil wegdreht
		if _pass_psi > front and _air_rate > -1.0 or _pass_psi > 1.2:
			_air_hold = 0
		elif _pass_psi < -front and _air_rate < 1.0 or _pass_psi < -1.2:
			_air_hold = 1
		_air_own = _pass_psi if _air_hold == 0 else -_pass_psi
	else:
		var hs := 1.0 if _air_hold == 0 else -1.0
		_air_own += wrapf(hs * _pass_psi - _air_own, -PI, PI)
		var rate := hs * _air_rate
		var behind := _air_own > PI * 0.5
		var slow := absf(_air_rate) < 2.5
		var on_turn := air and absf(_steer) > 0.3 and not slow       # wer weiterdreht, muss hinter dem Rücken gleich umgreifen
		var spun := _air_spin + _air_base         # seit dem Absprung; die Fahrtrichtung dreht im Flug noch mit
		spun += wrapf(yaw - atan2(-vel.x, -vel.z) - spun, -PI * 0.5, PI * 0.5)
		var turned := fposmod(rad_to_deg(spun * signf(_air_spin)), 360.0)
		var rest := air_time * (1.0 / clampf(_air_phase(), 0.05, 1.0) - 1.0)
		var full := on_turn and turned + rad_to_deg(absf(_air_rate)) * rest > AIR_FULL      # wird noch eine 360
		_air_ready = not air or rest < AIR_GRAB or full and turned > AIR_SOON
		var to_slider := air and features != null and features.slider_ahead(pos, Vector3(vel.x, 0.0, vel.z), AIR_ASSIST_SLIDER)
		if slide:
			_air_ready = _slide_swap(_air_hold)
			if not _air_ready:
				_air_to = -1
			elif _air_to < 0:
				_air_to = 1 - _air_hold
		if _air_to >= 0:
			if _hand_x[_air_to] > HAND_FIRM and _hand_gap[_air_to] < HAND_TOUCH and _hpass_free[_air_to] < 0.12:          # die andere hat die Handle: jetzt erst loslassen
				_air_hold = _air_to
				_air_to = -1
				_air_own = TAU - _air_own if behind else -_air_own
			elif slide:
				pass
			elif _air_own > 1.2 and _air_own < deg_to_rad(140.0) \
					or behind and air and not on_turn and _hpass_free[_air_to] > 0.4 and _air_own < deg_to_rad(AIR_WRAP):
				_air_to = -1
		elif slide:
			pass
		elif behind:
			var most := AIR_WRAP
			if full and turned > AIR_BEHIND:
				most = 135.0
			if not air and _air_down > 0.05:
				most = 165.0                          # gelandet: jetzt übergeben
			if _air_own > deg_to_rad(most):
				_air_to = 1 - _air_hold
		elif rate < -1.0 and _air_own + (minf(rate, -6.0) if _air_single and turned < 150.0 and not to_slider else rate) * (AIR_REACH if _air_single and turned < 150.0 and not to_slider else 0.04) < (deg_to_rad(-60.0) if to_slider else -front):      # gleich auf dem Slider: im Boardslide hält dieselbe Hand weiter
			_air_to = 1 - _air_hold                   # dreht sich vor der Brust auf die andere Seite
		elif slow and (not air or _air_phase() > 0.7) and _air_hold != _lead_hand() and not to_slider:
			_air_to = 1 - _air_hold                   # zur Landung in die Hand über dem vorderen Fuß
	# gelandet und die Handle wieder vor bzw. neben dem Körper: weiter mit dem einhändigen Fahren
	# (erst wenn die losgelassene Hand hinter dem Rücken hervorgekommen ist)
	if slide:
		if settle and _air_vis <= 0.0:
			_air_on = false
			_one = 1.0
		return
	if not air and _air_down > 0.12 and _air_to < 0 and _air_own < deg_to_rad(125.0) and out_of_back or _air_down > 1.0:
		_air_on = false
		if _air_hold >= 0 and ONE_ON:
			_one_hand = _air_hold
			_one = 1.0
			_one_calm = ONE_DELAY * 2.0
			_one_keep = AIR_ONE


## Hand über dem in Fahrtrichtung vorderen Fuß: 0 links, 1 rechts.
func _lead_hand() -> int:
	return 1 if goofy != (vel.dot(-global_basis.z) < 0.0) else 0


## Drehen im Drift: die Handle bleibt immer auf der Seilseite des Oberkörpers. Vor dem Körper wie sonst, dann eng um die Hüfte und hinter
## den Rücken; dort steht die Stange aufrecht (Daumen oben, Handrücken am Kreuz) und wechselt die Hand. Gibt [Griff, Stangenrichtung] zurück.
func _drift_pass(handle_pos: Vector3, bar_axis: Vector3, to_anchor: Vector3) -> Array:
	var t := _torso_frame()
	var pelvis: Vector3 = t[0]
	var chest: Vector3 = t[2]
	var side: Vector3 = t[3]
	var rope := Vector3(to_anchor.x, 0.0, to_anchor.z).normalized()
	_pass_psi = atan2(rope.dot(side), rope.dot(chest))
	var hold_was := _air_hold
	var dt := get_process_delta_time()
	_step_air_pass(dt)
	# Slider, über die Brust weitergedreht: erst übergeben, dann nimmt die neue Hand die Handle mit zur Seite (sonst zöge das Seil sie
	# neben die Hüfte und der alte Arm ginge durch den Körper)
	var over_chest := _slide_one() and _air_on and _air_hold == hold_was and _air_to >= 0 and _air_own < 0.0
	_front_vis = move_toward(_front_vis, 1.0 if over_chest else 0.0, dt * (12.0 if over_chest else 4.5))
	var front := smoothstep(0.0, 1.0, _front_vis)
	_pass_psi = lerpf(_pass_psi, clampf(_pass_psi, -deg_to_rad(20.0), deg_to_rad(20.0)), front)
	# FS-Press: die Handle kommt zum Übergeben in die Rückenmitte, sonst müsste die andere Hand quer über den Rücken greifen
	_mid_vis = move_toward(_mid_vis, 1.0 if _press_pass() else 0.0, dt * 5.0)
	if _mid_vis > 0.0:
		var mid := smoothstep(0.0, 1.0, _mid_vis)
		_pass_psi = lerpf(_pass_psi, PI * signf(_pass_psi), mid)
		rope = rope.slerp(-chest, mid).normalized()
	_pass_w = smoothstep(0.0, 1.0, _drift_vis) * _hpass_on * (1.0 - smoothstep(0.0, 0.5, absf(_dpress_vis)))
	_pass_w = maxf(_pass_w, smoothstep(0.0, 1.0, _air_vis) * _hpass_on)
	if _pass_w <= 0.0:
		return [handle_pos, bar_axis]
	var ang := absf(_pass_psi)
	var behind := smoothstep(PI * 0.5, PI * 0.95, ang)
	_hpass_back = lerpf(_hpass_back, behind, _pass_w)
	# Griff auf dem Umriss des Rumpfs in Seilrichtung
	var out := 1.0 / sqrt(pow(cos(_pass_psi) / TORSO_DEPTH, 2.0) + pow(sin(_pass_psi) / TORSO_WIDTH, 2.0)) + DRIFT_PASS_GAP
	var at := _spine_at(pelvis + Vector3.UP * DRIFT_PASS_UP, pelvis, t[1]) + rope * out
	var w := _pass_w * smoothstep(deg_to_rad(50.0), deg_to_rad(105.0), ang)
	# Daumen quer zum Seil: seitlich nach vorne, hinten nach oben
	var thumb := chest * (1.0 - behind) + Vector3.UP * behind
	_pass_thumb = (thumb - to_anchor * thumb.dot(to_anchor)).normalized()
	# Vorzeichen der Stange bleibt (rechtes Ende rechts), sonst tauschen die Hände vorne die Enden
	handle_pos = handle_pos.lerp(at, w)
	bar_axis = bar_axis.lerp(_pass_thumb if bar_axis.dot(_pass_thumb) >= 0.0 else -_pass_thumb, w).normalized()
	if front > 0.0:
		var ahead := chest * cos(_pass_psi) + side * sin(_pass_psi)
		handle_pos = handle_pos.lerp(_spine_at(pelvis + Vector3.UP * SLIDE_FRONT.y, pelvis, t[1]) + ahead * SLIDE_FRONT.x, front)
		if bar_axis.dot(side) > 0.0:
			bar_axis = -bar_axis           # rechtes Ende rechts, sonst rutschen die Hände beim Loslassen über die Stange
		bar_axis = bar_axis.lerp(-side, front).normalized()
	return [handle_pos, bar_axis]


## Drift-Press (nach Fotoserie): Becken tief über dem gedrückten Ende, das Bein dort tief gebeugt,
## das andere gestreckt zum hochstehenden Ende; Oberkörper kippt zum gedrückten Ende und zur
## Fersenseite (Rücken Richtung Wasser). Arme danach in _pose_drift_press_arms.
func _pose_drift_press() -> void:
	var w := smoothstep(0.0, 1.0, absf(_dpress_vis))
	var before := _rig.snapshot()
	_rig.begin()
	var skel := _rig.skeleton.global_transform
	var skel_inv := skel.affine_inverse()
	var skel_b := skel.basis.orthonormalized()
	var to_skel := func(bw: Basis) -> Basis: return skel_b.inverse() * bw * skel_b
	var rb := _pose_frame().basis.orthonormalized()
	var up := rb * Vector3.UP
	var chest := rb * Vector3.RIGHT * _facing()
	var along := rb * Vector3.BACK * signf(-_dpress_board())       # zum gedrückten Ende
	var ff := _board_xf * Wakeboard.ankle_local(true)
	var fb := _board_xf * Wakeboard.ankle_local(false)
	var low := ff if (ff - fb).dot(along) > 0.0 else fb          # Fuß am gedrückten Ende
	var pelvis := low - chest * 0.3 + up * 0.38 + along * 0.12
	# Oberkörper: zum gedrückten Ende und nach hinten gekippt (ca. 70°), Brust bleibt offen
	var body_up := (up * 0.3 + along * 0.95 - chest * 0.4).normalized()
	var pel_up := (up * 1.2 + body_up).normalized()              # Becken kippt nur gut zur Hälfte mit
	var face := chest + up * 0.3
	face = (face - pel_up * face.dot(pel_up)).normalized()
	var pb := HumanRig._frame_rot(skel_b * Vector3.UP, skel_b * Vector3.BACK, pel_up, face)
	_rig.set_pelvis(skel_inv * pelvis, to_skel.call(pb))
	_rig.bend_spine(to_skel.call(Basis(Quaternion(pel_up, body_up))).get_rotation_quaternion())
	_pose_legs(_board_xf, pelvis)
	var look := Vector3(vel.x, 0.0, vel.z)
	look = look.normalized() if look.length() > 1.0 else forward()
	_rig.look_at(skel_inv * (pelvis + up * 0.9 + look * 6.0))
	_rig.blend_from(before, 1.0 - w)


## Arme im Drift-Press: die Hand auf der Seite des gedrückten Endes streift das Wasser,
## die andere hält die Handle angewinkelt neben dem Kopf. Gibt die Griffposition zurück.
func _pose_drift_press_arms(handle_pos: Vector3, bar_axis: Vector3) -> Vector3:
	var w := smoothstep(0.0, 1.0, absf(_dpress_vis))
	var skel := _rig.skeleton.global_transform
	var skel_inv := skel.affine_inverse()
	var rb := _pose_frame().basis.orthonormalized()
	var chest := rb * Vector3.RIGHT * _facing()
	var along := rb * Vector3.BACK * signf(-_dpress_board())
	var tail_hand := "l" if goofy else "r"                      # Hand über dem hinteren Fuß
	var drag := tail_hand if _dpress_board() < 0.0 else ("r" if tail_hand == "l" else "l")
	var hold := "r" if drag == "l" else "l"
	var before := _rig.snapshot()
	var was := skel * _rig.held_point(hold)
	var head := skel * _rig.global_pose("head").origin
	var pelvis := skel * _rig.global_pose("pelvis").origin
	var sh_hold := skel * _rig.global_pose("upperarm_" + hold).origin
	var sh_drag := skel * _rig.global_pose("upperarm_" + drag).origin
	# Handle: vor dem Gesicht etwas zur Brustseite, Ellbogen angewinkelt nach unten/außen
	var grip := head + chest * 0.3 - along * 0.12 + Vector3.DOWN * 0.05
	var to_c := bar_axis if (grip + bar_axis - sh_hold).length() > (grip - bar_axis - sh_hold).length() else -bar_axis
	_rig.grip(hold, skel_inv * grip, skel_inv.basis * to_c,
		skel_inv * (sh_hold + Vector3.DOWN * 0.5 - along * 0.3 + chest * 0.1))
	# freie Hand: hinter dem Becken am gedrückten Ende ins Wasser
	var wet := pelvis + along * 0.6 - chest * 0.2
	wet.y = water.visible_height_at(wet.x, wet.z) + 0.02
	_rig.arm(drag, skel_inv * wet, skel_inv * (sh_drag - chest * 0.6 + Vector3.UP * 0.2))
	_rig.blend_from(before, 1.0 - w)
	return skel * _rig.held_point(hold) + (handle_pos - was).lerp(to_c * 0.1, w)      # bleibt auch beim Überblenden in der Hand


## Pol für ein Knie, das vor dem Bein zur Brustseite zeigt (sitzend also nach oben), ohne Anteil zu den Brettenden (`along` = Brettlängsachse).
## Quer zum Bein gerechnet statt aus einer festen Richtung: beim Raley schwingt das Bein durch jede feste Richtung hindurch, das Knie klappte dort in einem Bild um.
func _knee_up(hip: Vector3, ankle: Vector3, along: Vector3) -> Vector3:
	return (hip + ankle) * 0.5 + (hip - ankle).cross(along).normalized() * _facing()


## Beine per IK in die Bindungen: Knie Richtung Brust/Zehen, leicht nach außen; Füße kippen mit
## dem Brett (Duck-Stance wie die Schuhe).
func _pose_legs(board: Transform3D, pelvis_world: Vector3, frame := Basis.IDENTITY) -> void:
	var skel_inv := _rig.skeleton.global_transform.affine_inverse()
	var skel_b := _rig.skeleton.global_transform.basis.orthonormalized()
	var rb := _pose_frame().basis.orthonormalized() if frame == Basis.IDENTITY else frame     # frame: Lage des Beckens (S-Bend)
	var rb0 := global_transform.basis.orthonormalized()
	var chest := rb * Vector3.RIGHT * _facing()
	var knee_dir := chest * 1.0 + rb * Vector3.UP * 0.3
	var sz := Wakeboard.STANCE * _facing()      # Goofy: linker Fuß hinten
	var ank_l := board * Wakeboard.ankle_local(true)
	var ank_r := board * Wakeboard.ankle_local(false)
	var pole_l := pelvis_world + knee_dir + rb * Vector3(0, 0, -sz)
	var pole_r := pelvis_world + knee_dir + rb * Vector3(0, 0, sz)
	var edged := maxf(_toe_on, _heel) if frame == Basis.IDENTITY else _toe_on
	if edged > 0.001:
		# gekantet: Knie nach vorne quer zum Bein und nah beieinander (sonst klappten sie zur O-Stellung auseinander)
		var foot_mid := (ank_l + ank_r) * 0.5
		var leg_dir := (pelvis_world - foot_mid).normalized()
		var fwd := (chest - leg_dir * chest.dot(leg_dir)).normalized()
		var knees := (pelvis_world + foot_mid) * 0.5 + fwd * 1.0
		pole_l = pole_l.lerp(knees + rb * Vector3(0, 0, -sz * TOE_KNEES), edged)
		pole_r = pole_r.lerp(knees + rb * Vector3(0, 0, sz * TOE_KNEES), edged)
	var own_side := maxf(_heel_hold, smoothstep(0.0, 0.6, _rel_mix))      # auch beim Lösen, bis der Körper im Raley-Schwung liegt
	if own_side > 0.001 and frame == Basis.IDENTITY:
		# Sprung gedrückt: das Becken sitzt weit hinten, jedes Knie zeigt von seinem eigenen Bein aus nach oben, nie zur Seite (Nutzervorgabe)
		var skel := _rig.skeleton.global_transform
		var hip_l := skel * _rig.global_pose("thigh_l").origin
		var hip_r := skel * _rig.global_pose("thigh_r").origin
		pole_l = pole_l.lerp(_knee_up(hip_l, ank_l, rb.z), own_side)
		pole_r = pole_r.lerp(_knee_up(hip_r, ank_r, rb.z), own_side)
	_rig.leg("l", skel_inv * ank_l, skel_inv * pole_l)
	_rig.leg("r", skel_inv * ank_r, skel_inv * pole_r)
	var bb := board.basis.orthonormalized()
	if goofy:
		bb = bb * Basis(Vector3.UP, PI)        # Brett steht gedreht, die Füße zeigen trotzdem zur Brust
	var board_rel := bb * rb0.inverse()     # Ruhelage gilt zum ungedrehten Fahrer
	for front: bool in [true, false]:
		var fb := "foot_l" if front else "foot_r"
		var w := board_rel * Basis(rb0 * Vector3.UP, Wakeboard.foot_yaw(front))
		_rig.set_end_basis(fb, skel_b.inverse() * w * skel_b * _rig.rest_global(fb).basis)


## Pose aus Blender laden (je Bild: Knochen-Drehung gegenüber der Ruhe im Modellraum, Becken im Brettraum).
static func _load_pose(path: String) -> Array:
	if _pose_cache.has(path):
		return _pose_cache[path]
	var frames: Array = []
	var f := FileAccess.open(path, FileAccess.READ)
	if f:
		var data: Variant = JSON.parse_string(f.get_as_text())
		if data is Dictionary:
			for fr: Dictionary in data.get("frames", []):
				var bones := {}
				for b: String in fr["bones"]:
					var q: Array = fr["bones"][b]
					bones[b] = Basis(Quaternion(q[0], q[1], q[2], q[3]))
				var p: Array = fr["pelvis"]
				var bq: Array = fr.get("board", [0.0, 0.0, 0.0, 1.0])
				frames.append({"bones": bones, "pelvis": Vector3(p[0], p[1], p[2]),
					"board": Quaternion(bq[0], bq[1], bq[2], bq[3]).normalized()})
			_pose_cache[path + ":fps"] = float(data.get("fps", 24))
			# Mocap-Clip (tools/retarget_mocap.py): so aufgenommen, Schwerpunkt, Absprung-Bild
			_pose_cache[path + ":goofy"] = data.get("stance", "regular") == "goofy"
			var pv: Array = data.get("pivot", [0.0, 0.9, 0.0])
			_pose_cache[path + ":pivot"] = Vector3(pv[0], pv[1], pv[2])
			_pose_cache[path + ":pop"] = int(data.get("pop", 0))
	_pose_cache[path] = frames
	return frames


## Press: Körper in die Blender-Pose überblenden (w 0..1). Die Posen gelten mit dem linken Fuß vorne
## (Goofy gespiegelt). Nosepress: nosepress.json; 50-50-Tailpress: _apply_tailpress; Boardslide-
## Tailpress die Nosepress gespiegelt (links <-> rechts, Nose <-> Tail).
## Switch = gespiegelt, nicht gedreht: der andere Fuß führt, also wie die andere Fußstellung
## (Regular switch = Goofy-Pose); Nose/Tail zählen in Fahrtrichtung.
## Liefert die Hand, die die Handle hält (Welt), oder INF ohne Pose.
var _pose_t := 0.0

func _apply_press_pose(w: float, bar_axis: Vector3, delta: float) -> Vector3:
	_press_local()                       # hält _press_lead (switch) aktuell
	var sw := _press_lead < 0.0
	var g := goofy != sw                 # rechter Fuß führt: Pose wie Goofy
	var pl := _press_vis                 # > 0 Nosepress, < 0 Tailpress (in Fahrtrichtung)
	var path := PRESS_POSE
	var frames := _load_pose(path)
	if frames.is_empty() or w <= 0.001:
		return Vector3.INF
	_pose_t += delta
	var fps: float = _pose_cache.get(path + ":fps", 24.0)
	var fr: Dictionary = frames[int(_pose_t * fps) % frames.size()]
	var mirror := (pl < 0.0) != g
	var before := _rig.snapshot()
	var skel := _rig.skeleton
	# Modellraum (Figur wie in der Vorlage) -> Skelettraum
	var s_b := (_human.global_transform.affine_inverse() * skel.global_transform).basis.orthonormalized()
	var m := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1))      # Spiegel an der Ebene x = 0
	var bones: Dictionary = fr["bones"]
	for bone: String in POSE_BONES:
		var src := bone
		if mirror and bone.ends_with("_l"):
			src = bone.trim_suffix("_l") + "_r"
		elif mirror and bone.ends_with("_r"):
			src = bone.trim_suffix("_r") + "_l"
		if not bones.has(src):
			continue
		var d: Basis = bones[src]
		if mirror:
			d = m * d * m
		var i := _rig.idx(bone)
		var want := s_b.inverse() * d * s_b * _rig.rest_global(bone).basis
		var parent := skel.get_bone_parent(i)
		var pb := skel.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
		skel.set_bone_pose_rotation(i, (pb.inverse() * want).get_rotation_quaternion())
	# Becken: Lage über dem Brett wie in Blender (Brettraum ohne Goofy-Drehung)
	var bx := _board_xf
	if goofy:
		bx = bx * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	var p: Vector3 = fr["pelvis"]
	var zs := (-1.0 if pl < 0.0 else 1.0) * (-1.0 if sw else 1.0)   # switch: entlang des Bretts gespiegelt
	var pelvis_world := bx * Vector3(p.x * _facing(), p.y, p.z * zs)
	var pel := _rig.idx("pelvis")
	var pp := skel.get_bone_parent(pel)
	var parent_t := skel.get_bone_global_pose(pp) if pp >= 0 else Transform3D.IDENTITY
	skel.set_bone_pose_position(pel, parent_t.affine_inverse() * (skel.global_transform.affine_inverse() * pelvis_world))
	press_body = pelvis_world
	_pose_legs(_board_xf, pelvis_world)
	_rig.blend_from(before, 1.0 - w)
	# Handle in der vorderen Hand der Pose: Hand zur Stange drehen, die Stange liegt in der Handfläche
	var hold := "r" if mirror else "l"
	_press_hold = hold
	_rig.turn_to_bar(hold, skel.global_transform.basis.orthonormalized().inverse() * bar_axis)
	return skel.global_transform * _rig.held_point(hold)


## 50-50-Tailpress nach der Bewegungstabelle TailpressPose (w 0..1 überblendet). Alles in Fahrtrichtung gerechnet, Goofy und switch
## ergeben sich daraus, welcher Fuß vorne steht. Liefert die Griffmitte (Welt).
func _apply_tailpress(w: float, bar_axis: Vector3, delta: float) -> Vector3:
	_press_local()
	var before := _rig.snapshot()
	var skel := _rig.skeleton
	var skel_inv := skel.global_transform.affine_inverse()
	var skel_b := skel.global_transform.basis.orthonormalized()
	var rb := global_transform.basis.orthonormalized()
	var fwd := -rb.z * _press_lead
	var chest := rb.x * _facing()
	var up := rb.y
	var t := _tail_t
	var front := "l" if (goofy == (_press_lead < 0.0)) else "r"      # vorderer Fuß und vordere Hand
	var rear := "r" if front == "l" else "l"
	var foot := _board_xf * Wakeboard.ankle_local(rear == "l")
	var sway := sin(_pose_t * 2.3) * 0.03                             # balancieren
	_pose_t += delta
	# Becken über dem Tail; Oberkörper lehnt zurück und öffnet sich etwas in Fahrtrichtung
	var pelvis := foot - fwd * 0.4 + up * 0.6 - chest * 0.2
	var lean := deg_to_rad(SBendPose.at(TailpressPose.LEAN, t)) + sway
	var back := up.cross(-fwd).normalized()
	var open := chest.cross(fwd).normalized()
	var hip := Basis(back, lean * 0.55) * Basis(open, 0.15)
	var torso := Basis(back, lean) * Basis(chest.cross(up).normalized(), -0.16) * Basis(open, 0.3)
	var to_skel := func(bw: Basis) -> Basis: return skel_b.inverse() * bw * skel_b
	_rig.relax = 1.0
	_rig.begin()
	_rig.set_pelvis(skel_inv * pelvis, to_skel.call(hip))
	# Lage des Beckens aus den beiden Kniewinkeln: Schnitt zweier Kreise um die Knöchel (Ebene Fahrtrichtung/oben)
	var mid: Array[Vector2] = []           # [hinten, vorne]: hier säße das Becken, wenn die Hüfte genau am Knöchel wäre
	var reach: Array[float] = []
	for s: String in [rear, front]:
		var hip_at := _rig.global_pose("thigh_" + s).origin
		var knee_at := _rig.global_pose("calf_" + s).origin
		var a := hip_at.distance_to(knee_at)
		var b := knee_at.distance_to(_rig.global_pose("foot_" + s).origin)
		var knee := deg_to_rad(SBendPose.at(TailpressPose.FRONT_KNEE if s == front else TailpressPose.REAR_KNEE, t))
		var d := _board_xf * Wakeboard.ankle_local(s == "l") - skel.global_transform * hip_at
		mid.append(Vector2(d.dot(fwd), d.dot(up)))
		reach.append(sqrt(maxf(a * a + b * b - 2.0 * a * b * cos(knee) - pow(d.dot(chest), 2.0), 0.01)))
	var span := mid[1] - mid[0]
	var along := (reach[0] * reach[0] - reach[1] * reach[1] + span.length_squared()) / (2.0 * span.length())
	var move := mid[0] + span.normalized() * along + Vector2(-span.y, span.x).normalized() * sqrt(maxf(reach[0] * reach[0] - along * along, 0.0))
	pelvis += fwd * move.x + up * move.y
	_rig.set_pelvis(skel_inv * pelvis, to_skel.call(hip))
	_rig.bend_spine((to_skel.call(torso * hip.inverse()) as Basis).get_rotation_quaternion())
	var head := skel.global_transform * _rig.global_pose("head").origin
	_rig.look_at(skel_inv * (head + fwd * 3.0 + chest * 2.0 - up * 0.9))
	# Handle hoch vor der Schulter, Ellbogen leicht angewinkelt
	var sh := skel.global_transform * _rig.global_pose("upperarm_" + front).origin
	var grip := sh + fwd * 0.42 + up * (0.17 + sway * 0.5) + chest * 0.14
	var other := bar_axis if (bar_axis.dot(-fwd - chest) > 0.0) else -bar_axis
	_press_hold = front
	_rig.grip(front, skel_inv * grip, skel_inv.basis * other, skel_inv * (sh + fwd * 0.5 - up * 0.45 + chest * 0.15))
	# hinterer Arm lang nach hinten
	var rs := skel.global_transform * _rig.global_pose("upperarm_" + rear).origin
	var hand := rs - fwd * 0.48 + up * (SBendPose.at(TailpressPose.REAR, t) - sway) + chest * 0.14
	_rig.arm(rear, skel_inv * hand, skel_inv * (rs - fwd * 0.2 - up * 0.5 - chest * 0.2))
	_rig.lay_hand(rear, skel_inv.basis * (hand - rs), skel_inv.basis * (-up), 0.45)
	_pose_legs(_board_xf, pelvis)
	_rig.blend_from(before, 1.0 - w)
	press_body = pelvis
	return grip


## Nose- und Tailpress im Boardslide nach BoardPressPose (w 0..1 überblendet), vorwärts (BS) wie rückwärts (FS). Gerechnet vom gedrückten zum
## hochstehenden Brettende; Goofy, switch, Nose und Tail ergeben sich daraus. Der Oberkörper ist zum Seil gedreht wie im Stand (_twist_vis),
## die Handle bleibt in der Hand, die sie hält. Gibt die Stangenrichtung zurück (FS: fast aufrecht neben der Hüfte).
func _apply_board_press(w: float, bar_axis: Vector3, delta: float) -> Vector3:
	var before := _rig.snapshot()
	var skel := _rig.skeleton
	var skel_inv := skel.global_transform.affine_inverse()
	var skel_b := skel.global_transform.basis.orthonormalized()
	var to_skel := func(bw: Basis) -> Basis: return skel_b.inverse() * bw * skel_b
	var rb := global_transform.basis.orthonormalized()
	var up := rb.y
	var chest := rb.x * _facing()
	var high_dir := rb.z * _board_end                                   # zum hochstehenden Ende
	var left_dir := -rb.z * _facing()                                   # zum linken Fuß
	var high := "l" if high_dir.dot(left_dir) > 0.0 else "r"
	var low := "r" if high == "l" else "l"
	var t := _board_t
	_pose_t += delta
	var sway := sin(_pose_t * 2.3) * 0.03
	var rope_h := Vector3(rope_dir.x, 0.0, rope_dir.z).normalized()
	var back := smoothstep(0.0, 1.0, _press_back)      # 0 = BS (Brust voran), 1 = FS (Rücken voran)
	var pick := func(v: Array) -> float: return lerpf(v[0], v[1], back)
	var curve := func(v: Array) -> float: return lerpf(SBendPose.at(v[0], t), SBendPose.at(v[1], t), back)
	# BS: zum Seil aufgedreht wie im Stand; FS: Schultern zum hohen Ende gedreht, der haltende Arm liegt hinter dem Rücken
	var open := lerpf(_twist_vis, deg_to_rad(BoardPressPose.TURN) * signf(chest.cross(high_dir).dot(up)), back)
	# Drehungen: zum gedrückten Ende geneigt, gegen den Seilzug gelehnt, zur Brust hin gebeugt, Oberkörper zum Seil offen
	var lean := Basis(up.cross(-high_dir).normalized(), deg_to_rad(curve.call(BoardPressPose.LEAN)) + sway)
	var hang := Basis(rope_h.cross(up).normalized(), deg_to_rad(pick.call(BoardPressPose.HANG)))
	var face := chest.rotated(up, open)
	var bow := Basis(up.cross(face).normalized(), deg_to_rad(curve.call(BoardPressPose.BOW)))
	var hip := Basis().slerp(hang * lean * bow, 0.4) * Basis(up, open * SLIDE_HIP)
	var torso := hang * lean * bow * Basis(up, open)
	_rig.relax = 1.0
	_rig.begin()
	var pelvis := _board_xf * Wakeboard.ankle_local(low == "l") + up * 0.6 - chest * float(pick.call(BoardPressPose.SEAT)) - rope_h * 0.06 * (1.0 - back)
	_rig.set_pelvis(skel_inv * pelvis, to_skel.call(hip))
	# Lage des Beckens aus den beiden Kniewinkeln: Schnitt zweier Kreise um die Knöchel (Ebene Brettlänge/oben)
	var mid: Array[Vector2] = []
	var reach: Array[float] = []
	for s: String in [low, high]:
		var hip_at := _rig.global_pose("thigh_" + s).origin
		var knee_at := _rig.global_pose("calf_" + s).origin
		var a := hip_at.distance_to(knee_at)
		var b := knee_at.distance_to(_rig.global_pose("foot_" + s).origin)
		var knee := deg_to_rad(curve.call(BoardPressPose.HIGH_KNEE if s == high else BoardPressPose.LOW_KNEE))
		var d := _board_xf * Wakeboard.ankle_local(s == "l") - skel.global_transform * hip_at
		mid.append(Vector2(d.dot(high_dir), d.dot(up)))
		reach.append(sqrt(maxf(a * a + b * b - 2.0 * a * b * cos(knee) - pow(d.dot(chest), 2.0), 0.01)))
	var span := mid[1] - mid[0]
	var along := (reach[0] * reach[0] - reach[1] * reach[1] + span.length_squared()) / (2.0 * span.length())
	var move := mid[0] + span.normalized() * along + Vector2(-span.y, span.x).normalized() * sqrt(maxf(reach[0] * reach[0] - along * along, 0.0))
	pelvis += high_dir * move.x + up * move.y
	_rig.set_pelvis(skel_inv * pelvis, to_skel.call(hip))
	_rig.bend_spine((to_skel.call(torso * hip.inverse()) as Basis).get_rotation_quaternion())
	var head := skel.global_transform * _rig.global_pose("head").origin
	# BS: zum Seil; FS: vor dem Brett hinunter
	_rig.look_at(skel_inv * (head + ((rope_h * 6.0 - up * 0.9).normalized()).lerp((chest * 0.75 + high_dir * 0.2 - up * 0.7).normalized(), back) * 6.0))
	# haltende Hand: Arm fast gestreckt zum Seil, Ellbogen nach unten; die andere balanciert zur Seite
	var sh_l := skel.global_transform * _rig.global_pose("upperarm_l").origin
	var sh_r := skel.global_transform * _rig.global_pose("upperarm_r").origin
	var mid_sh := (sh_l + sh_r) * 0.5
	var hold := "l" if (_air_hold if _air_on and _air_hold >= 0 else _one_hand) == 0 else "r"
	var free := "r" if hold == "l" else "l"
	var sh := sh_l if hold == "l" else sh_r
	var out := (sh - mid_sh).normalized()
	var grip := sh + rope_h * float(pick.call(BoardPressPose.REACH)) - up * (float(pick.call(BoardPressPose.DROP)) + sway * 0.5)
	var ends := bar_axis if bar_axis.dot(-out) > 0.0 else -bar_axis
	var pole := sh - up * 0.8 - out * 0.05
	if back > 0.0:
		# FS: hinten am unteren Rücken über dem gedrückten Ende, die Stange fast aufrecht, oberes Ende zum Körper
		var hip_side := pelvis - high_dir * float(BoardPressPose.HIP_GRIP[0]) + up * (float(BoardPressPose.HIP_GRIP[1]) - sway) + rope_h * float(BoardPressPose.HIP_GRIP[2])
		var own_side := back if hold == low else 0.0       # vor dem Umgreifen hält noch die andere Hand
		grip = grip.lerp(hip_side, own_side)
		pole = pole.lerp(sh - high_dir * 0.6 + rope_h * 0.35 - up * 0.1, own_side)      # Ellbogen nach außen hinten, der Arm geht am Rücken vorbei
		var thumb := up * 0.87 + high_dir * 0.5
		thumb = (thumb - rope_dir * thumb.dot(rope_dir)).normalized()
		ends = ends.lerp(thumb, own_side).normalized()
		bar_axis = bar_axis.lerp(thumb if bar_axis.dot(thumb) >= 0.0 else -thumb, own_side).normalized()
	_press_hold = hold
	_rig.grip(hold, skel_inv * grip, skel_inv.basis * ends * 0.1, skel_inv * pole, 1.0)
	var fs := sh_r if hold == "l" else sh_l
	var fo := (fs - mid_sh).normalized()
	var fc := fo.cross(up).normalized() * (1.0 if free == "l" else -1.0)       # Brustrichtung
	var hand := fs + fo * 0.46 + fc * 0.16 + up * ((0.06 if free == high else -0.1) - sway)
	var elbow := fs + fo * 0.2 - up * 0.5 - fc * 0.25
	if free == high:                       # FS: weit und hoch über dem hochstehenden Ende (gewippt wird in _step_balance)
		hand = hand.lerp(fs + high_dir * 0.54 + chest * 0.1 + up * (float(BoardPressPose.FREE_UP) - sway), back)
	_rig.arm(free, skel_inv * hand, skel_inv * elbow)
	_rig.lay_hand(free, skel_inv.basis * (hand - fs), skel_inv.basis * (-up), 0.4)
	_pose_legs(_board_xf, pelvis)
	_rig.blend_from(before, 1.0 - w)
	press_body = pelvis if press_body == Vector3.ZERO else press_body.lerp(pelvis, w)
	return bar_axis


## Freier Arm auf dem Slider, in allen Haltungen, und in Front- und Backroll: wippt locker aus der Schulter auf und ab und etwas vor und zurück, um die Balance zu halten;
## Unterarm und Hand laufen nach. Zwei ungleiche Takte, damit es nicht wie ein Pendel aussieht. Nah an der Handle (greifen, loslassen) ruhig.
func _step_balance(delta: float) -> void:
	var on := _slide_one() and mode == Mode.WATER and not _ragdoll.active and _air_to < 0      # beim Umgreifen ausschwingen
	var roll := _roll_free if attached and not _ragdoll.active and _air_to < 0 else 0.0
	_wave = move_toward(_wave, 1.0 if on else roll, delta * (2.5 if on or roll > _wave else 6.0))
	if _wave <= 0.0:
		_wave_t = 0.0
		return
	_wave_t += delta
	var skel := _rig.skeleton.global_transform
	var to_skel := skel.basis.orthonormalized().inverse()
	# im Überschlag ist „auf und ab“ vom Körper aus gemeint
	var over := smoothstep(0.0, 0.6, absf(_flip)) * (1.0 - smoothstep(TAU - 0.6, TAU, absf(_flip))) if mode == Mode.AIR else 0.0
	var up := Vector3.UP.lerp((skel.basis * (_rig.global_pose("neck_01").origin - _rig.global_pose("pelvis").origin)).normalized(), over).normalized()
	for j in 2:
		var k := smoothstep(0.0, 1.0, _wave) * smoothstep(0.1, 0.35, _hand_gap[j])
		if k <= 0.0:
			continue
		var part := "l" if j == 0 else "r"
		var arm := skel.basis * (_rig.global_pose("hand_" + part).origin - _rig.global_pose("upperarm_" + part).origin)
		var axis := (arm - up * arm.dot(up)).normalized().cross(up)
		var last := Vector2.ZERO
		for i in 3:
			var at := maxf(_wave_t - 0.11 * i, 0.0) * SLIDE_SWING_RATE
			var now := Vector2(sin(at) + 0.3 * sin(at * 0.46), 0.85 * (sin(at * 0.65) + 0.3 * sin(at * 1.1))) * deg_to_rad(SLIDE_SWING) * k
			var turn := now - last
			last = now
			_rig.rotate_global((["upperarm_", "lowerarm_", "hand_"][i] as String) + part,
				Quaternion(to_skel * axis, turn.x) * Quaternion(to_skel * up, turn.y))


## Raley-Backroll gewünscht: ↓ beim Loslassen eines Sprungs, der ein Raley würde (Seilzug, Ladung, kein Feature voraus).
func _backroll_wanted() -> bool:
	return not autopilot and not is_npc and _pitch_in < -0.1 and not _flip_lock and attached \
		and tension_smooth >= RALEY_TENSION and _load >= RALEY_LOAD and not (features and _feature_ahead()) \
		and not _load_pose(BACKROLL_CLIP).is_empty()


## Zeitpunkt im Backroll-Clip, an dem das Brett aus dem Wasser reißt (= Absprung).
func _iback_pop_t() -> float:
	_load_pose(BACKROLL_CLIP)
	return float(_pose_cache.get(BACKROLL_CLIP + ":pop", 0)) / float(_pose_cache.get(BACKROLL_CLIP + ":fps", 30.0))


## Länge des Backroll-Clips in Sekunden (Spielzeit bei IBACK_SPEED 1).
func _iback_len() -> float:
	var frames := _load_pose(BACKROLL_CLIP)
	return maxf(frames.size() - 1, 1) / float(_pose_cache.get(BACKROLL_CLIP + ":fps", 30.0))


## Invert-Backroll: Körper aus dem Mocap-Clip (w 0..1 überblendet). Der Schwerpunkt bleibt im Fahrer stehen
## (die Flugbahn macht die Physik). Das Brett dreht mit dem ganzen Körper ("board" des Clips) um den Schwerpunkt
## (die Füße der Aufnahme sind zu ungenau), die Füße sitzen in den Bindungen, die
## Knie zeigen wie in der Aufnahme; beide Hände bleiben an der Handle (bar_axis = Griffrichtung).
## Aufgenommen mit einem Fuß vorne (Stance im Clip); anders stehend oder switch = gespiegelt wie beim Press.
## Liefert die Griffmitte (Welt), oder INF ohne Clip.
func _apply_backroll_clip(w: float, bar_axis: Vector3) -> Vector3:
	var frames := _load_pose(BACKROLL_CLIP)
	if frames.is_empty():
		return Vector3.INF
	var fps: float = _pose_cache.get(BACKROLL_CLIP + ":fps", 30.0)
	var ft := clampf(maxf(_iback_t, 0.0) * fps, 0.0, frames.size() - 1.0)
	var i0 := int(ft)
	var i1 := mini(i0 + 1, frames.size() - 1)
	var k := ft - i0
	var a: Dictionary = frames[i0]
	var b: Dictionary = frames[i1]
	_press_local()                       # Fahrtrichtung beim Absprung (switch)
	var g := goofy != (_press_lead < 0.0)
	var mirror := g != bool(_pose_cache.get(BACKROLL_CLIP + ":goofy", false))
	var before := _rig.snapshot()
	var skel := _rig.skeleton
	var s_b := (_human.global_transform.affine_inverse() * skel.global_transform).basis.orthonormalized()
	var m := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1))      # Spiegel an der Ebene x = 0
	var ba: Dictionary = a["bones"]
	var bb: Dictionary = b["bones"]
	# Eltern vor Kindern: die Reihenfolge der Knochen im Skelett
	for i in skel.get_bone_count():
		var bone := skel.get_bone_name(i)
		var src := bone
		if mirror and bone.ends_with("_l"):
			src = bone.trim_suffix("_l") + "_r"
		elif mirror and bone.ends_with("_r"):
			src = bone.trim_suffix("_r") + "_l"
		if not ba.has(src):
			continue
		var d := Basis((ba[src] as Basis).get_rotation_quaternion().slerp((bb[src] as Basis).get_rotation_quaternion(), k))
		if mirror:
			d = m * d * m
		var want := s_b.inverse() * d * s_b * _rig.rest_global(bone).basis
		var parent := skel.get_bone_parent(i)
		var pb := skel.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
		skel.set_bone_pose_rotation(i, (pb.inverse() * want).get_rotation_quaternion())
	# Becken: im Modellraum (Schwerpunkt fest über der Stelle der Füße beim Absprung)
	var p: Vector3 = (a["pelvis"] as Vector3).lerp(b["pelvis"], k)
	if mirror:
		p.x = -p.x
	var pelvis_world := _human.global_transform * p
	var pel := _rig.idx("pelvis")
	var pp := skel.get_bone_parent(pel)
	var parent_t := skel.get_bone_global_pose(pp) if pp >= 0 else Transform3D.IDENTITY
	skel.set_bone_pose_position(pel, parent_t.affine_inverse() * (skel.global_transform.affine_inverse() * pelvis_world))
	# Brett: beim Startbild flach unter den Füßen (Modellraum: lokal -Z zum linken Fuß = Modell +X), dann dreht es
	# mit dem ganzen Körper der Aufnahme um den Schwerpunkt (schräge Achse: erst zur Seite, dann über Kopf)
	var r := Basis((a["board"] as Quaternion).slerp(b["board"], k))
	if mirror:
		r = m * r * m
	var piv: Vector3 = _pose_cache.get(BACKROLL_CLIP + ":pivot", Vector3(0.0, 0.5, 0.0))
	var b0 := Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0))
	var ank := (Wakeboard.ankle_local(true) + Wakeboard.ankle_local(false)) * 0.5
	var board_model := Transform3D(r, piv - r * piv) * Transform3D(b0, Vector3(0.0, 0.08, 0.0) - b0 * ank)
	_board_xf = _board_xf.interpolate_with(_human.global_transform * board_model, w)
	_board_pivot.global_transform = _board_xf
	# erst mischen, dann die Füße in die Bindungen des (gemischten) Bretts – sonst rutschen sie beim Ein-/Ausblenden heraus
	_rig.blend_from(before, 1.0 - w)
	# Knie zeigen wie in der Aufnahme (Pol = Knie, vom Bein weg verlängert), nicht wie im Stehen
	var xf := skel.global_transform
	var skel_inv := xf.affine_inverse()
	var bb_ := _board_xf.basis.orthonormalized()
	if goofy:
		bb_ = bb_ * Basis(Vector3.UP, PI)
	var rb0 := global_transform.basis.orthonormalized()
	var board_rel := bb_ * rb0.inverse()
	for side: String in ["l", "r"]:
		var hip := xf * _rig.global_pose("thigh_" + side).origin
		var knee := xf * _rig.global_pose("calf_" + side).origin
		var ankle := xf * _rig.global_pose("foot_" + side).origin
		var pole := knee + (knee - (hip + ankle) * 0.5) * 2.0
		_rig.leg(side, skel_inv * (_board_xf * Wakeboard.ankle_local(side == "l")), skel_inv * pole)
		var fw := board_rel * Basis(rb0 * Vector3.UP, Wakeboard.foot_yaw(side == "l"))
		_rig.set_end_basis("foot_" + side, xf.basis.orthonormalized().inverse() * fw * xf.basis.orthonormalized() * _rig.rest_global("foot_" + side).basis)
	# Hände: beide an die Handle (Mitte zwischen den Händen der Aufnahme), Ellbogen wie in der Aufnahme
	var hl := xf * _rig.global_pose("hand_l").origin
	var hr := xf * _rig.global_pose("hand_r").origin
	var grip := (hl + hr) * 0.5
	var ends := [grip - bar_axis * 0.1, grip + bar_axis * 0.1]
	if hl.distance_to(ends[0]) + hr.distance_to(ends[1]) > hl.distance_to(ends[1]) + hr.distance_to(ends[0]):
		ends.reverse()
	for j in 2:
		var s := "l" if j == 0 else "r"
		var sh := xf * _rig.global_pose("upperarm_" + s).origin
		var el := xf * _rig.global_pose("lowerarm_" + s).origin
		var hand: Vector3 = ends[j]
		var pole := el + (el - (sh + hand) * 0.5) * 2.0
		_rig.grip(s, skel_inv * hand, skel_inv.basis * (grip - hand), skel_inv * pole)
	return grip


## S-Bend: Stelle in der Bewegungstabelle und Gewicht der Haltung weiterführen.
func _step_sbend(delta: float) -> void:
	var on := mode == Mode.AIR and _raley and _invert == "sbend"
	if on:
		_sbend_p = maxf(_sbend_p, _air_phase())
		if _raley_cut:
			_sbend_p += delta * 1.6         # ←/→: zügig in die Landehaltung, dann dreht der aufrechte Körper
		on = _sbend_p < SBendPose.UPRIGHT
	# der Absprung ist derselbe wie beim Raley: die eigene Haltung beginnt erst, wenn das Brett nach außen gezogen ist
	var start := _rel_on and _sbend_vis < 1.0
	if start and _rel_time() < REL_HOLD * 0.8:
		on = false
	_sbend_vis = move_toward(_sbend_vis, 1.0 if on else 0.0, delta / (SBEND_BLEND * 1.9 if start else SBEND_BLEND))


## S-Bend: ganzer Körper aus SBendPose (w 0..1 überblendet). Er schwingt an der Handle vom Seil weg nach oben und dreht sich dabei
## um die Achse Handle -> Brett – Hüfte und Brett voraus, Schultern hinterher. Zum Ende steht das Brett wieder unter dem Fahrerpunkt.
## Goofy/Regular ergeben sich aus der Seilseite (_raley_side). Liefert [Griffmitte, Griffrichtung] (Welt).
func _apply_sbend(w: float, handle_pos: Vector3, bar_axis: Vector3) -> Array:
	var before := _rig.snapshot()
	var skel := _rig.skeleton
	# Griffrichtung zur rechten Hand, wie sie gerade gehalten wird
	var sh_across := skel.global_transform.basis * (_rig.global_pose("upperarm_r").origin - _rig.global_pose("upperarm_l").origin)
	var to_right := bar_axis if bar_axis.dot(sh_across) > 0.0 else -bar_axis
	var p := _sbend_p
	if _rel_on and p < 0.5:                # das Lösen dauert bis REL_HOLD: die Drehung beginnt erst danach und holt bis zur Flugmitte auf
		var from := REL_HOLD / maxf(air_time / maxf(_air_phase(), 0.01), REL_HOLD * 2.2)
		p = remap(maxf(p, from * 0.8), from * 0.8, 0.5, 0.1, 0.5)
	var rb := global_transform.basis.orthonormalized()
	var turn := rb * Vector3.BACK
	var swing := Basis(turn, _raley_side * deg_to_rad(SBendPose.at(SBendPose.SWING, p)) * SBEND_SWING) * rb
	var up := swing.y                                        # Brett -> Handle
	var hip := Basis(up, _raley_side * deg_to_rad(SBendPose.at(SBendPose.HIP, p))) * swing
	var torso := Basis(up, _raley_side * deg_to_rad(SBendPose.at(SBendPose.TORSO, p))) * swing
	var back := deg_to_rad(SBendPose.at(SBendPose.BACK, p))
	torso = Basis(torso.z, -_raley_side * back * 0.22) * torso       # Oberkörper leicht gegen die Beine
	var chest := torso.x * _facing()
	var to_rope := -torso.x * _raley_side                    # Seite des Rumpfs, die beim Fahren zum Seil zeigt
	# Rumpf erst am Fahrerpunkt aufbauen, dann alles an die Handle hängen
	_rig.relax = clampf((p - 0.55) / 0.2, 0.0, 1.0)
	_rig.begin()
	var skel_b := skel.global_transform.basis.orthonormalized()
	var to_skel := func(bw: Basis) -> Basis: return skel_b.inverse() * bw * skel_b
	var skel_inv := skel.global_transform.affine_inverse()
	var hip_rot: Basis = to_skel.call(hip * rb.inverse())
	var pelvis := global_position
	_rig.set_pelvis(skel_inv * pelvis, hip_rot)
	_rig.bend_spine((to_skel.call(torso * hip.inverse()) as Basis).get_rotation_quaternion())
	var mid_sh := skel.global_transform * ((_rig.global_pose("upperarm_l").origin + _rig.global_pose("upperarm_r").origin) * 0.5)
	var reach := _rig.rest_global("upperarm_l").origin.distance_to(_rig.rest_global("lowerarm_l").origin) \
		+ _rig.rest_global("lowerarm_l").origin.distance_to(_rig.rest_global("hand_l").origin) + HumanRig.GRIP_ALONG * 0.8
	var arm := deg_to_rad(SBendPose.at(SBendPose.ARM, p))
	var hand := mid_sh + (torso.y * cos(arm) + to_rope * sin(arm)) * reach * SBendPose.at(SBendPose.ELBOW, p)
	# Brett: Beine leicht hinter dem Körper, Brett-Normale zwischen Beinen und Körperachse
	var down := -up * cos(back) + hip.x * _raley_side * sin(back)
	var ankles := pelvis + down * 0.86 * SBendPose.at(SBendPose.LEG, p)
	var n := (-down).lerp(up, 0.45).normalized()
	var z := (hip.z - n * hip.z.dot(n)).normalized()
	var b := Basis(n.cross(z), n, z)
	if goofy:
		b = b * Basis(Vector3.UP, PI)
	var board := Transform3D(b, ankles - b * ((Wakeboard.ankle_local(true) + Wakeboard.ankle_local(false)) * 0.5))
	# oben hängt der Körper an der Handle, am Ende steht das Brett wieder unter dem Fahrerpunkt
	var hang := global_position + Vector3.UP * SBEND_HANDLE - rb.x * _raley_side * 0.2 - hand
	var stand := global_transform * Vector3(0.0, BOARD_Y, 0.0) - board.origin
	var shift := hang.lerp(stand, smoothstep(0.52, SBendPose.UPRIGHT, p))
	pelvis += shift
	hand += shift
	board.origin += shift
	_rig.set_pelvis(skel_inv * pelvis, hip_rot)
	var look := deg_to_rad(SBendPose.at(SBendPose.HEAD, p))
	_rig.look_at(skel_inv * (skel.global_transform * _rig.global_pose("head").origin + (chest * cos(look) - torso.z * sin(look)) * 10.0))
	var own := torso.z * _facing()                           # zur rechten Schulter
	# Ellbogen knicken nach unten zum Körper (vor die Brust), nicht seitlich weg
	var elbow := -torso.y * 0.6 + chest * 0.4
	var held := _hang_on_handle(w, before, board, hip, rb, handle_pos.lerp(hand, w), to_right, own, elbow, elbow)
	var ease := 1.0 - smoothstep(0.0, 0.45, w)
	if _rel_on and ease > 0.0:             # vom Lösen her gehen die Arme weich über, die Handle bleibt in den Händen
		_rig.blend_arms_from(before, ease)
		var at := _held_points()
		held[0] = (held[0] as Vector3).lerp((at[0] + at[1]) * 0.5, ease)
	# abgebrochen und weitergedreht: die Arme gehen gleich in die Übergabe über, die Handle bleibt in der Hand, die sie hält
	var spin := 1.0 - smoothstep(0.35, 1.0, w) if _raley_cut else 0.0
	if _raley_cut:
		_rig.blend_arms_from(before, spin)
		var at := _held_points()
		var both := 1.0 - _air_vis if _air_hold >= 0 else 1.0      # solange beide halten, liegt die Stange zwischen ihnen
		var axis: Vector3 = held[1]
		var line := (at[1] - at[0]).normalized()
		if line.dot(axis) > 0.0:
			axis = axis.slerp(line, spin * both).normalized()
		var gap := Vector3.ZERO
		for j in 2:
			var off := at[j] - (held[0] as Vector3)
			gap += (off - axis * clampf(off.dot(axis), -0.12, 0.12)) * (both * 0.5 + (1.0 - both if j == _air_hold else 0.0))
		held = [(held[0] as Vector3) + gap, axis]
	return held


## Letzter Schritt der Haltungen aus einer Bewegungstabelle (S-Bend, Toeside Raley): mit der bisherigen Haltung mischen, dann Füße ans
## Brett und beide Hände an den Griff. own = Griffrichtung zur rechten Hand, elbow_l/r = wohin die Ellbogen zeigen.
## arms_from: Haltung, aus der die Arme Gelenk für Gelenk überblenden; der Griff liegt dann, wo die Hände sind.
func _hang_on_handle(w: float, before: Array, board: Transform3D, hip: Basis, rb: Basis, grip: Vector3, to_right: Vector3, own: Vector3, elbow_l: Vector3, elbow_r: Vector3, arms_from: Array = []) -> Array:
	var skel := _rig.skeleton
	var skel_inv := skel.global_transform.affine_inverse()
	_board_xf = _board_xf.interpolate_with(board, w)
	_board_pivot.global_transform = _board_xf
	# erst mischen, dann Füße und Hände an das (gemischte) Brett und die Handle
	_rig.blend_from(before, 1.0 - w)
	var frame := Basis(rb.get_rotation_quaternion().slerp(hip.get_rotation_quaternion(), w))
	_pose_legs(_board_xf, skel.global_transform * _rig.global_pose("pelvis").origin, frame)
	var dir := to_right.slerp(own, w).normalized() if to_right.dot(own) > -0.98 else own
	var straight := 0.0
	var aim := w
	if not arms_from.is_empty():
		dir = own
		straight = 1.0
		aim = 1.0
	var loose := _rig.snapshot()
	var xf := skel.global_transform
	for side: String in ["l", "r"]:
		var sgn := -1.0 if side == "l" else 1.0
		var sh := xf * _rig.global_pose("upperarm_" + side).origin
		var at := grip + dir * 0.1 * sgn
		# beim Einblenden aus der bisherigen Lage
		var el := xf * _rig.global_pose("lowerarm_" + side).origin
		var mid := (sh + at) * 0.5
		var pole := (el + (el - mid) * 2.0).lerp(mid + (elbow_l if side == "l" else elbow_r) + own * 0.08 * sgn, aim)
		_rig.grip(side, skel_inv * at, skel_inv.basis * (-dir * sgn), skel_inv * pole, straight)
	if not arms_from.is_empty():
		_rig.blend_arms_from(arms_from, 1.0 - w)
		var at_l := xf * _rig.held_point("l")
		var at_r := xf * _rig.held_point("r")
		return [(at_l + at_r) * 0.5, (at_r - at_l).normalized()]
	_rig.blend_arms_from(loose, _hpass_free.x * (1.0 - w), "l")      # Handle Pass beim Weiterdrehen: nur die gelöste Hand nicht festhalten
	_rig.blend_arms_from(loose, _hpass_free.y * (1.0 - w), "r")
	return [grip, dir]


## Toeside Raley: Stelle in der Bewegungstabelle und Gewicht der Haltung weiterführen.
func _step_toe_raley(delta: float) -> void:
	var on := mode == Mode.AIR and _raley and _raley_toe and _invert == ""
	if on:
		_toeray_p = maxf(_toeray_p, _air_phase())
		if _raley_cut:
			_toeray_p += delta * 1.6        # ←/→: zügig in die Landehaltung, dann dreht der aufrechte Körper
		on = _toeray_p < ToeRaleyPose.UPRIGHT
	if on and _toeray_vis <= 0.0 and _rig:
		_toeray_from = _rig.snapshot()
	_toeray_vis = move_toward(_toeray_vis, 1.0 if on else 0.0, delta / SBEND_BLEND)


## Toeside Raley: ganzer Körper aus ToeRaleyPose (w 0..1 überblendet). Er schwingt an der Handle vom Seil weg nach oben und dreht sich
## dabei auf die Seite: Brust in Fahrtrichtung, Brett senkrecht, hinterer Fuß oben. Liefert [Griffmitte, Griffrichtung] (Welt).
func _apply_toe_raley(w: float, bar_axis: Vector3) -> Array:
	var before := _rig.snapshot()
	var skel := _rig.skeleton
	var sh_across := skel.global_transform.basis * (_rig.global_pose("upperarm_r").origin - _rig.global_pose("upperarm_l").origin)
	var to_right := bar_axis if bar_axis.dot(sh_across) > 0.0 else -bar_axis
	var p := _toeray_p
	var rb := global_transform.basis.orthonormalized()
	var out := rb.x * _raley_side                            # waagrecht vom Seil weg
	var spin := _raley_side * _raley_lead                    # Drehsinn, der die Brust in Fahrtrichtung bringt
	var tilted := func(swing: float, turn: float) -> Basis:
		var b := Basis(rb.z, _raley_side * deg_to_rad(swing)) * rb
		return Basis(b.y, spin * deg_to_rad(turn)) * b
	var legs_a := SBendPose.at(ToeRaleyPose.LEGS, p)
	var torso_a := SBendPose.at(ToeRaleyPose.TORSO, p)
	var turn := SBendPose.at(ToeRaleyPose.TURN, p)
	var legs: Basis = tilted.call(legs_a, turn)
	var hip: Basis = tilted.call(lerpf(torso_a, legs_a, 0.4), turn)
	var torso: Basis = tilted.call(torso_a, SBendPose.at(ToeRaleyPose.CHEST, p))
	var chest := torso.x * _facing()
	_rig.relax = clampf((p - 0.6) / 0.25, 0.0, 1.0)
	_rig.begin()
	var skel_b := skel.global_transform.basis.orthonormalized()
	var to_skel := func(bw: Basis) -> Basis: return skel_b.inverse() * bw * skel_b
	var skel_inv := skel.global_transform.affine_inverse()
	var hip_rot: Basis = to_skel.call(hip * rb.inverse())
	var pelvis := global_position
	_rig.set_pelvis(skel_inv * pelvis, hip_rot)
	_rig.bend_spine((to_skel.call(torso * hip.inverse()) as Basis).get_rotation_quaternion())
	var mid_sh := skel.global_transform * ((_rig.global_pose("upperarm_l").origin + _rig.global_pose("upperarm_r").origin) * 0.5)
	var hand := mid_sh - out * SBendPose.at(ToeRaleyPose.REACH, p) - rb.y * SBendPose.at(ToeRaleyPose.DROP, p) + chest * SBendPose.at(ToeRaleyPose.FRONT, p)
	# Brett: quer zu den Beinen, Oberseite zur Brust gekippt, hinteres Ende zum Kopf gezogen
	var belly := legs.x * _facing()
	var ankles := pelvis - legs.y * 0.86 * SBendPose.at(ToeRaleyPose.LEG, p) - belly * SBendPose.at(ToeRaleyPose.BEHIND, p)
	var rear := legs.z * _raley_lead
	var b := Basis(rear.cross(legs.y).normalized(), deg_to_rad(SBendPose.at(ToeRaleyPose.TIP, p))) \
		* Basis(legs.y.cross(belly).normalized(), deg_to_rad(SBendPose.at(ToeRaleyPose.TILT, p))) * legs
	if goofy:
		b = b * Basis(Vector3.UP, PI)
	var board := Transform3D(b, ankles - b * ((Wakeboard.ankle_local(true) + Wakeboard.ankle_local(false)) * 0.5))
	# oben hängt der Körper an der Handle, am Ende steht das Brett wieder unter dem Fahrerpunkt
	var hang := global_position + Vector3.UP * SBEND_HANDLE - out * 0.2 - hand
	var stand := global_transform * Vector3(0.0, BOARD_Y, 0.0) - board.origin
	var shift := hang.lerp(stand, smoothstep(0.56, ToeRaleyPose.UPRIGHT, p))
	hand += shift
	board.origin += shift
	_rig.set_pelvis(skel_inv * (pelvis + shift), hip_rot)
	# Blick zur Landung: in Fahrtrichtung, etwas zum Seil
	var ahead := -rb.z * _raley_lead - out * 0.45 - rb.y * 0.15
	_rig.look_at(skel_inv * (skel.global_transform * _rig.global_pose("head").origin + ahead * 10.0))
	# Stange zwischen Schulterlinie und Fahrtrichtung; Ellbogen zum Körper, der untere Arm hängt nach unten durch
	var right_sh := torso.z * _facing()
	var own := (right_sh * 0.8 + rb.z * _facing() * 0.3).normalized()
	# zur Landung hin dreht sie sich wieder schräg zum Seil, sonst knickt die Hand auf der Seilseite ab
	var down := smoothstep(0.5, 0.85, p)
	if to_right.dot(own) > -0.98:
		own = own.slerp(to_right, down * 0.5).normalized()
	var low := right_sh * 0.45
	var elbow := -torso.y * 0.35 + chest * 0.45
	var elbow_l := elbow - low * maxf(right_sh.y, 0.0)
	var elbow_r := elbow + low * maxf(-right_sh.y, 0.0)
	# am Ende wie in der normalen Flughaltung: nach unten, neben den Körper
	var beside := chest * 0.2 * signf(right_sh.dot(out))
	elbow_l = elbow_l.lerp(-torso.y * 0.6 - right_sh * 0.25 - beside, down)
	elbow_r = elbow_r.lerp(-torso.y * 0.6 + right_sh * 0.25 + beside, down)
	return _hang_on_handle(w, before, board, hip, rb, hand, to_right, own, elbow_l, elbow_r,
		_toeray_from if p < 0.5 else before)


## Brett-Design wechseln (Einstellungen).
func set_board(id: int, boot := boots) -> void:
	_rebuild_board(id, boot)


## Bindung wechseln (Einstellungen, Wakeboard.BOOTS).
func set_boots(id: int) -> void:
	_rebuild_board(board_design, id)


func _rebuild_board(id: int, boot: int) -> void:
	if id == board_design and boot == boots and _board_pivot and _board_pivot.get_child_count() > 0:
		return
	board_design = id
	boots = boot
	if _board_pivot == null:
		return
	for c in _board_pivot.get_children():
		c.queue_free()
	var b := BoardLibrary.make(id, boot)
	_board_pivot.add_child(b)
	_board_pivot.move_child(b, 0)


## Helm wechseln (Einstellungen).
func set_helmet(id: int) -> void:
	if id == helmet_design:
		return
	helmet_design = id
	if _helmet == null:
		return
	var parent := _helmet.get_parent()
	var xf := _helmet.transform
	_helmet.queue_free()
	_helmet = Helmet.worn(id)
	_helmet.transform = xf
	parent.add_child(_helmet)


## Hose wechseln (Einstellungen, GameSettings.PANTS).
func set_pants(id: int) -> void:
	if id == pants:
		return
	pants = id
	if _human:
		_dress()


## Oberteil wechseln (Einstellungen, GameSettings.TOPS).
func set_top(id: int) -> void:
	if id == top:
		return
	top = id
	if _human:
		_dress()


## Weste wechseln (Einstellungen): Farbe, sticker = Sticker-Collage auf dieser Grundfarbe.
func set_vest(id: int) -> void:
	if id == vest_design:
		return
	vest_design = id
	if _human:
		_dress()


## Ganzes Outfit auf einmal (Taste K): die Figur wird nur einmal neu angezogen.
func set_outfit(helmet: int, vest: int, trousers: int, shirt: int) -> void:
	set_helmet(helmet)
	if vest == vest_design and trousers == pants and shirt == top:
		return
	vest_design = vest
	pants = trousers
	top = shirt
	if _human:
		_dress()


## Bindungsschäfte knicken mit den Schienbeinen (links = vorderer Fuß, rechts = hinterer).
func _flex_boots() -> void:
	var board := _board_pivot.get_child(0) as Wakeboard
	if board == null:
		return
	board.set_bend(_bend)
	var xf := _rig.skeleton.global_transform
	var shin := func(side: String) -> Vector3:
		return xf * _rig.global_pose("calf_" + side).origin - xf * _rig.global_pose("foot_" + side).origin
	board.flex(shin.call("l"), shin.call("r"))


## Beim Sturz bleibt das Brett an den Füßen (Bindungen): Lage aus den Fuß-Knochen der Ragdoll.
func _board_on_feet() -> void:
	var skel_b := _rig.skeleton.global_transform.basis
	var gl := _ragdoll.child_world("calf_l", "foot_l")
	var gr := _ragdoll.child_world("calf_r", "foot_r")
	var front := gl.origin
	var back := gr.origin
	# Sohlen-Normale: in der Ruhepose zeigt sie nach oben
	var up_l := gl.basis * (_rig.rest_global("foot_l").basis.inverse() * (skel_b.inverse() * Vector3.UP))
	var up_r := gr.basis * (_rig.rest_global("foot_r").basis.inverse() * (skel_b.inverse() * Vector3.UP))
	var z := back - front
	z = z.normalized() if z.length() > 0.01 else global_basis.z
	var y := (up_l + up_r)
	y = (y - z * y.dot(z)).normalized() if (y - z * y.dot(z)).length() > 0.01 else Vector3.UP
	var b := Basis(y.cross(z), y, z)
	var ank := (Wakeboard.ankle_local(true) + Wakeboard.ankle_local(false)) * 0.5
	_board_pivot.global_transform = Transform3D(b, (front + back) * 0.5 - b * ank)


## Wo die Hände links und rechts die Stange halten (Welt).
func _held_points() -> Array[Vector3]:
	var skel := _rig.skeleton.global_transform
	return [skel * _rig.held_point("l"), skel * _rig.held_point("r")]


## Finger beider Hände, für alle Haltungen und Tricks: immer aus den Hand-Vorlagen (HandPose), nie eigene Winkel. Liegt die Hand an der
## Stange, ist sie geschlossen; kommt sie näher, greift sie zu; geht sie weg, lässt sie los. Am Seil bleibt die nähere Hand immer zu
## (beim Überblenden zweier Haltungen rutscht sie kurz ein paar cm von der Stange, das ist kein Loslassen). Beim Wechsel zwischen ein- und
## beidhändig laufen die Finger zusammen mit dem Arm (`_one`).
func _step_hands(delta: float, handle_pos: Vector3, bar_axis: Vector3) -> void:
	if _ragdoll.active:
		return
	var skel := _rig.skeleton.global_transform
	var gap := Vector2.ZERO
	for j in 2:
		var palm := skel * _rig.held_point("l" if j == 0 else "r")
		gap[j] = palm.distance_to(handle_pos + bar_axis * clampf((palm - handle_pos).dot(bar_axis), -0.2, 0.2))
	var speed := (gap - _hand_gap) / maxf(delta, 0.0001)          # > 0: die Hand geht weg
	_hand_gap = gap
	for j in 2:
		var side := "l" if j == 0 else "r"
		_hand_off[j] = _hand_off[j] + delta if gap[j] > HAND_GAP else 0.0
		var nearest: bool = attached and gap[j] <= gap[1 - j] and not _hand_take[j]
		if _hand_go[j]:
			_hand_shut[j] = 0.0
		elif _hand_take[j]:
			_hand_shut[j] = 1.0
		elif attached and j != _one_hand and _one > 0.0 and _one != _one_was and not _air_on:
			_hand_shut[j] = 0.0 if _one > _one_was else 1.0
		elif nearest or gap[j] < 0.012 and speed[j] < 0.1 or gap[j] < HAND_NEAR and speed[j] < -0.1:
			_hand_shut[j] = 1.0
		elif _hand_off[j] > HAND_OFF:
			_hand_shut[j] = 0.0
		var anim := "greifen" if _hand_shut[j] > 0.5 else "loslassen"
		var goal := _hand_shut[j]
		if goal > 0.5 and gap[j] > HAND_TOUCH and not nearest:
			goal = maxf(HandPose.contact(), _hand_x[j])      # unterwegs offen, geschlossen wird erst an der Stange
		var rate := 1.0 / HandPose.duration(anim)
		if goal > _hand_x[j] and gap[j] < HAND_TOUCH:
			rate = (1.0 - HandPose.contact()) / HAND_SNAP      # liegt an: sofort zu
		elif goal > _hand_x[j] and _hand_take[j]:
			rate = HandPose.contact() / HAND_READY
		elif goal < _hand_x[j] and _hand_x[j] > HAND_FREE - 0.05:
			rate = (1.0 - HAND_FREE) / HAND_SNAP * (4.0 if gap[j] > 0.012 or _back_phi[j] < -2.2 else 1.0)      # wird die Hand schon weggezogen: gleich auf
		var x := move_toward(_hand_x[j], goal, delta * rate)
		_hand_x[j] = x
		_rig.hand_move(side, anim, x if _hand_shut[j] > 0.5 else 1.0 - x)
	_one_was = _one


## Eine Hand oder beide am Griff? Entscheidet nur die Haltung, nichts an der Fahrt.
func _step_one_hand(delta: float) -> void:
	# Springen (Ollie, Kicker, Überschlag) bleibt einhändig, wenn man einhändig angefahren ist: abspringen, drehen und landen mit der vorderen Hand.
	# Nur Raley und Inverts brauchen beide Hände. Dreht man sich, entscheidet `_step_air_pass`, welche Hand hält.
	# Raley Start: ist der Körper fast zurückgeschwungen, lässt die hintere Hand los, der vordere Arm folgt locker der Handle
	var dock := _raley and _jump_start == "raley" and _air_phase() > 0.5 and _raley_ang < DOCK_LOOSE_ANG
	var jump := ONE_ON and mode == Mode.AIR and attached and (not _raley or dock) and not _yanked and not drifting
	_one_air = move_toward(_one_air, 1.0 if jump and not dock and _one > 0.5 else 0.0, delta * 5.0)
	# Frontroll (↑ schon beim Laden oder auf der Rampe gehalten): beidhändig angefahren bleiben beide Hände bis zum Absprung dran,
	# einhändig angefahren bleibt es bei der vorderen Hand
	if mode == Mode.WATER:
		_roll_two = attached and _pitch_in > 0.3 and _slide_part == null and not drifting and (_ground_feat != null or _load > 0.05) \
			and (_roll_two or _one < 0.5)
	elif not jump:
		_roll_two = false
	# Überschlag aus beidhändiger Anfahrt: die hintere Hand lässt gleich nach dem Absprung los, die vordere hält bis zur Landung
	var roll_go := jump and not _roll_two and not _air_on and absf(_flip) > 0.01
	if mode == Mode.WATER or not (_roll_two or roll_go):
		_roll_arm.clear()
	var rolls := jump and not _raley and not _air_on and absf(_flip) > 0.01
	_roll_free = move_toward(_roll_free, 1.0 if rolls else 0.0, delta * (4.0 if rolls or _air_on else 1.6))
	if jump and (_one > 0.5 or _air_on or _roll_two or roll_go or dock):
		_one_keep = AIR_ONE
		_one_calm = ONE_DELAY * 2.0
		_toe_on = lerpf(_toe_on, 0.0, 1.0 - exp(-delta * 9.0))
		_heel = lerpf(_heel, 0.0, 1.0 - exp(-delta * 9.0))
		_heel_push = lerpf(_heel_push, 0.0, 1.0 - exp(-delta * 12.0))
		_heel_hold = minf(_heel_hold, _heel_push)
		_toe = _toe_on * (1.0 - smoothstep(0.0, 1.0, _one))
		if _air_on:
			_one = minf(_one, 1.0 - _air_vis)
		else:
			if _one <= 0.0:
				_one_hand = _lead_hand()
			if (_roll_two or roll_go and _one < 1.0) and _roll_arm.is_empty() and _pass_arm.size() == 6:
				_roll_arm = _pass_arm.slice((1 - _one_hand) * 3, (1 - _one_hand) * 3 + 3)
				_roll_from = _one
			_one = minf(_one + delta / (ROLL_LOOSE if _roll_two or roll_go else DOCK_LOOSE if dock else ONE_LOOSE), 1.0)
		return
	if _slide_one():
		# Slider: alles mit einer Hand, die andere greift nur zu, wenn die Drehung dazu zwingt (_step_air_pass)
		_one_keep = AIR_ONE
		_one_calm = ONE_DELAY * 2.0
		_toe_on = lerpf(_toe_on, 0.0, 1.0 - exp(-delta * 9.0))
		_heel = lerpf(_heel, 0.0, 1.0 - exp(-delta * 9.0))
		_heel_push = lerpf(_heel_push, 0.0, 1.0 - exp(-delta * 12.0))
		_heel_hold = minf(_heel_hold, _heel_push)
		if _air_on:
			_one = 1.0 - _air_vis if _one_hand == _air_hold else minf(_one, 1.0 - _air_vis)
		else:
			if _one <= 0.0:                # beidhändig angefahren: es hält die Hand, auf deren Seite das Seil ist
				_one_hand = _slide_hand()
				_one_turn = 0.0
			_one = minf(_one + delta / SLIDE_LOOSE, 1.0)
		_toe = _toe_on * (1.0 - smoothstep(0.0, 1.0, _one))
		return
	_one_keep = maxf(_one_keep - delta, 0.0) if mode == Mode.WATER else 0.0
	var rope_h := Vector3(rope_dir.x, 0.0, rope_dir.z)
	var can := ONE_ON and mode == Mode.WATER and attached and _getup >= 1.0 and _slide_part == null and not drifting \
		and not _brace and not _yanked and not (_load > 0.05 and _heel > 0.4) and _bump <= 0.0 and rope_h.length() > 0.1 and horizontal_speed() > 4.0
	var toe := 0.0
	if ONE_ON and mode == Mode.WATER and attached and _getup >= 1.0 and not drifting and not is_sliding() and rope_h.length() > 0.1 \
			and horizontal_speed() > (0.3 if _toe_on > 0.3 else 2.0):      # in der Wende fast stehend nicht mitten im Zug abschalten
		# 90° = Seil genau voraus, 180° = genau hinter dem Rücken. Hart gekantet geht es darüber hinaus: die Seite vom
		# Ankanten gilt weiter, sonst kippte die Haltung bei viel Zug (eine Hand ließ los, Rumpf und Griff sprangen)
		# Läuft das Seil ganz herum (über `TOE_ROUND`), wechseln Griff und Rumpf weich vor dem Körper zur anderen Hüfte
		if _toe_on < 0.01:
			_toe_end = -1.0 if rope_h.dot(-global_basis.z) < 0.0 else 1.0
			_toe_side = _toe_end
		var away := rad_to_deg(_toe_angle(global_basis.x * _facing(), rope_h))
		if away > TOE_ROUND:
			_toe_end = -_toe_end
			away = 360.0 - away
		toe = smoothstep(96.0, 118.0, away)
	_toe_side = move_toward(_toe_side, _toe_end, delta * 5.0)
	_toe_on = lerpf(_toe_on, toe, 1.0 - exp(-delta * 9.0))
	var heel := 0.0
	if mode == Mode.WATER and attached and _getup >= 1.0 and not drifting and not is_sliding() and not _brace and not _yanked:
		heel = clampf(_lean_roll * _facing() / HEEL_FULL, 0.0, 1.0) * smoothstep(1.0, 4.0, horizontal_speed())
		if _heel < 0.01:
			_heel_side = 1.0 if vel.dot(-global_basis.z) >= 0.0 else -1.0
		else:
			_heel_side = move_toward(_heel_side, 1.0 if vel.dot(-global_basis.z) >= 0.0 else -1.0, delta * 5.0)
	_heel = lerpf(_heel, heel * (1.0 - _toe_on), 1.0 - exp(-delta * 9.0))
	# gestreckt, bevor die Ladung für den Raley reicht (RALEY_LOAD); nur leicht gekantet bleibt es beim In-die-Knie-Gehen
	var push := smoothstep(0.0, 0.7, _load) * smoothstep(0.5, 0.95, _heel) if mode == Mode.WATER else 0.0
	if mode == Mode.AIR and _rel_on and _invert != "backroll":
		var gone := 1.0 - smoothstep(0.9, 2.2, _rel_time() / REL_HOLD)      # die Handle bleibt vor der Brust, bis der Körper durchschwingt
		_heel_push = minf(_heel_push, gone)
		_heel_hold = minf(_heel_hold, gone)
	else:
		_heel_push = lerpf(_heel_push, push, 1.0 - exp(-delta * 12.0))
		_heel_hold = _heel_push if push > 0.0 else minf(_heel_hold, _heel_push)
	_toe = _toe_on * (1.0 - smoothstep(0.0, 1.0, _one))       # folgt dem Zugreifen direkt, nicht noch einmal verzögert
	var loose := false                 # locker genug, um loszulassen
	if _roll_two:
		can = false
	elif _ground_feat != null and _one > 0.3 and mode == Mode.WATER and attached and _slide_part == null and not drifting and _bump <= 0.0 \
			and tension_smooth < ONE_PULL:
		can = true                     # einhändig auf den Kicker gefahren: so bleibt es bis zum Absprung, auch wenn sich das Brett zum Seil verdreht
		loose = true
		_one_calm = ONE_DELAY * 2.0
	elif can:
		rope_h = rope_h.normalized()
		var rb := global_transform.basis.orthonormalized()
		var to_nose := rope_h.dot(-rb.z)
		var angle := rad_to_deg(Vector3(vel.x, 0.0, vel.z).angle_to(rope_h))
		can = (tension_smooth < ONE_PULL and angle < ONE_ANGLE or _one_keep > 0.0) and absf(to_nose) > (0.2 if _one_keep > 0.0 else 0.6)
		loose = can and tension_smooth < ONE_PULL * ONE_KEEP and angle < ONE_ANGLE * ONE_KEEP
		var lead := 1 if goofy != (to_nose < 0.0) else 0         # Hand über dem vorderen Fuß (switch: die andere)
		if can and lead != _one_hand:      # erst beidhändig greifen, dann lässt die andere Hand los
			if _one <= 0.0:
				_one_hand = lead
				_one_turn = 0.0            # Handgelenk-Glättung gehörte zur anderen Hand
			else:
				can = false
	_one_calm = _one_calm + (delta if _load < 0.05 else 0.0) if loose else (0.0 if not can else _one_calm)
	if can and (_one_calm > ONE_DELAY):
		_one = minf(_one + delta / ONE_LOOSE, 1.0)
	else:
		_one = maxf(_one - delta / ONE_GRAB, 0.0)


## Fährt gerade einhändig über einen Slider (Haltung)?
func _slide_one() -> bool:
	return ONE_ON and is_sliding() and attached and not drifting and _getup >= 1.0


## Seilwinkel zur Brust (rad) in der eingerasteten Stellung auf dem Slider, zur Seite der Hand gezählt (0 links, 1 rechts): 0 vor der Brust,
## 90° neben der eigenen Hüfte, 180° hinter dem Rücken, -90° auf der fremden Seite.
func _slide_own(hand: int) -> float:
	var chest := Vector3.RIGHT.rotated(Vector3.UP, _snap_yaw) * _facing()
	return chest.signed_angle_to(Vector3(rope_dir.x, 0.0, rope_dir.z), Vector3.UP) * (1.0 if hand == 0 else -1.0)


## Hand auf der Seilseite; im Boardslide die über dem zuletzt vorderen Fuß.
func _slide_hand() -> int:
	var own := _slide_own(0)
	if absf(sin(own)) > 0.7:
		return 0 if own > 0.0 else 1
	return 0 if goofy == (_press_lead < 0.0) else 1


## Muss auf dem Slider umgegriffen werden? Nur wenn das Seil nach der Drehung auf der fremden Seite der haltenden Hand liegt.
func _slide_swap(hand: int) -> bool:
	var own := _slide_own(hand)
	if absf(own) > deg_to_rad(140.0) and is_sliding() and absf(_press_vis) > 0.4:
		return hand != _press_hand()       # FS-Press: die Hand über dem gedrückten Ende hält neben der Hüfte, die andere balanciert über dem hohen Ende
	return own < deg_to_rad(-60.0) and own > deg_to_rad(-140.0)


## Wird gerade für den FS-Press hinter dem Rücken umgegriffen?
func _press_pass() -> bool:
	return _air_on and _air_to >= 0 and is_sliding() and absf(_press_vis) > 0.4 and _air_to == _press_hand() and absf(_slide_own(0)) > deg_to_rad(140.0)


## Hand über dem gedrückten Brettende (0 links, 1 rechts).
func _press_hand() -> int:
	return 0 if (_press_local() > 0.0) == (_facing() > 0.0) else 1


## Winkel Brust -> Seil (rad), gezählt über das vordere Brettende `_toe_end`: läuft über 180° stetig weiter (-90° … 270°).
func _toe_angle(chest: Vector3, rope_h: Vector3) -> float:
	var front := Vector3(chest.x, 0.0, chest.z).normalized()
	var ahead := Vector3(-global_basis.z.x, 0.0, -global_basis.z.z).normalized() * _toe_end
	var a := atan2(rope_h.dot(ahead), rope_h.dot(front))
	return a + TAU if a < -PI * 0.5 else a


## Arme an den Griff. Die Armlänge ist die Grenze: Liegt der Wunsch-Griffpunkt weiter weg,
## wird der Griff näher an den Körper geholt (Arme bleiben leicht gebeugt, nie überstreckt).
## Gibt die tatsächliche Griffposition zurück.
func _pose_arms(handle_pos: Vector3, bar_axis: Vector3) -> Vector3:
	var skel_inv := _rig.skeleton.global_transform.affine_inverse()
	var skel := _rig.skeleton.global_transform
	var sh_l := skel * _rig.global_pose("upperarm_l").origin
	var sh_r := skel * _rig.global_pose("upperarm_r").origin
	var reach := (_rig.rest_global("upperarm_l").origin.distance_to(_rig.rest_global("lowerarm_l").origin)
		+ _rig.rest_global("lowerarm_l").origin.distance_to(_rig.rest_global("hand_l").origin)) * lerpf(ARM_REACH, 0.95, _hpass_on) + HumanRig.GRIP_ALONG * 0.9
	# abwechselnd zu beiden Schultern ziehen (stetig): früher nur zur weiter entfernten – liegt der Griff mittig
	# vor dem Körper (Deep-Water-Start), kippte diese Wahl hin und her und die Handle zitterte um ~9 cm
	# Rumpf (Wirbelsäule Becken -> Schultermitte, Brust/Seite aus den Schultern): Griff und Hände bleiben außerhalb
	var mid_sh := (sh_l + sh_r) * 0.5
	var pelvis := skel * _rig.global_pose("pelvis").origin
	var side := (sh_l - sh_r).normalized()                 # zur linken Schulter
	var chest := side.cross((mid_sh - pelvis).normalized()).normalized()
	# einhändig: Griff vor der Schulter der Führhand Richtung Seil, Arm leicht angewinkelt; mit mehr Zug wird er länger
	var one := smoothstep(0.0, 1.0, _one) * _hpass_on
	var one_free := 1 - _one_hand
	# im Überschlag dreht „unten“ mit dem Körper mit
	var over_w := smoothstep(0.0, 0.6, absf(_flip)) * (1.0 - smoothstep(TAU - 0.6, TAU, absf(_flip)))
	var down := Vector3.DOWN.lerp((pelvis - mid_sh).normalized(), over_w).normalized()
	var apart := smoothstep(ONE_TOUCH, 1.0, _one) * _hpass_on      # freie Hand: 0 liegt auf der Stange … 1 hängt
	if one > 0.001:
		var sh_one: Vector3 = [sh_l, sh_r][_one_hand]
		var to_rope := Vector3(rope_dir.x, 0.0, rope_dir.z).normalized()
		var far := lerpf(0.53, 0.58, clampf(tension_smooth / ONE_PULL, 0.0, 1.0))
		var off_one := to_rope * far + down * 0.27 * (1.0 - _tuck)      # eingerollt höher, sonst stößt die Handle ans Brett
		# Backroll, Kopf schon wieder zum Seil: „unten“ zeigt vom Seil weg und zog die Handle an die Schulter; der Arm streckt sich ab hier wieder
		if _flip < 0.0:
			off_one = off_one.normalized() * lerpf(off_one.length(), maxf(off_one.length(), ROLL_ARM), smoothstep(BACK_ARM_FROM, BACK_ARM_FROM + 2.0, -_flip))
		handle_pos = handle_pos.lerp(sh_one + off_one, one)
	# toeside gekantet: Griff dicht vor der vorderen Hüfte (Brettraum: nach vorne und zur Zehenkante hin), nicht vor den Knien hängend
	if _toe > 0.001:
		var toes := Vector3(global_basis.x.x, 0.0, global_basis.x.z).normalized() * _facing()      # quer zum Brett, zur Zehenkante
		var ahead := Vector3(-global_basis.z.x, 0.0, -global_basis.z.z).normalized() * _toe_side      # zum vorderen Brettende (auch switch und Goofy)
		var hip := pelvis + ahead * TOE_GRIP.x + toes * lerpf(0.45, TOE_GRIP.y, _toe_side * _toe_side) + Vector3.UP * TOE_GRIP.z
		# weit hinausgelehnt kommt die vordere Schulter dem Griff zu nah (Arm eingeklemmt, Handgelenk geknickt): Abstand halten
		var sh_front := sh_l.lerp(sh_r, 0.5 + (0.5 if goofy else -0.5) * _toe_side)
		var gap := hip - sh_front
		hip += (gap.normalized() + ahead * 0.5).normalized() * maxf(TOE_ARM - gap.length(), 0.0)
		handle_pos = handle_pos.lerp(hip, _toe * _hpass_on)
	# Sprung geladen (Raley): Handle nah vor der Brust, Ellbogen gebeugt; beim Aufstehen bleibt sie dort, bis der Körper durchschwingt
	if _heel_hold > 0.001:
		var to_rope := Vector3(rope_dir.x, 0.0, rope_dir.z).normalized()
		var near := mid_sh + to_rope * HEEL_GRIP.x + Vector3.DOWN * (HEEL_GRIP.y - 0.14 * smoothstep(0.7, 1.2, _rel_time() / REL_HOLD) * _rel_mix)      # beim Lösen auf Schulterhöhe
		handle_pos = handle_pos.lerp(near, _heel_hold * (1.0 - smoothstep(0.0, 0.5, _raley_ang / RALEY_MAX)))
	# Handle Pass: eine gelöste Hand begrenzt den Griff nicht (stetig über die Reichweite)
	var reach_lr := [reach + _hpass_free.x * 1.5, reach + _hpass_free.y * 1.5]
	reach_lr[one_free] += apart * 1.5      # erst wenn die Hand weg ist, darf der Griff weiter hinaus
	reach_lr[_one_hand] += one * 0.02
	for i in 8:
		var moved := false
		for j in 2:
			var sh: Vector3 = [sh_l, sh_r][j]
			var end := handle_pos - bar_axis * 0.1 if sh.distance_to(handle_pos - bar_axis * 0.1) < sh.distance_to(handle_pos + bar_axis * 0.1) else handle_pos + bar_axis * 0.1
			if _heel_hold > 0.0 and mode == Mode.AIR:
				# Raley-Absprung: das Seil dreht sich zum Körper, bei gleichem Abstand wechselte das Griffende in einem Bild und die Handle ruckte
				var nearer := sh.distance_to(handle_pos + bar_axis * 0.1) - sh.distance_to(handle_pos - bar_axis * 0.1)
				end = handle_pos - bar_axis * 0.1 * clampf(nearer / 0.1, -1.0, 1.0)
			elif over_w > 0.0:
				# im Überschlag dreht die Stange mit: ebenso stetig von einem Griffende zum anderen
				var nearer := sh.distance_to(handle_pos + bar_axis * 0.1) - sh.distance_to(handle_pos - bar_axis * 0.1)
				end = end.lerp(handle_pos - bar_axis * 0.1 * clampf(nearer / 0.1, -1.0, 1.0), smoothstep(0.0, 0.5, over_w))
			var over := sh.distance_to(end) - float(reach_lr[j])
			if over > 0.0005:
				handle_pos += (sh - end).normalized() * over
				moved = true
		var outside := _torso_out(handle_pos, pelvis, mid_sh, chest, side, 0.04)
		if outside.distance_to(handle_pos) > 0.0005:
			handle_pos = outside
			moved = true
		if not moved:
			break
	# hinter dem Rücken gehalten: nicht zu weit auf die fremde Seite, sonst wird der Arm gerade und geht durch den Rücken statt mit dem Ellbogen außen vorbei
	if _air_vis > 0.0 and _air_hold >= 0:
		var sh_h: Vector3 = [sh_l, sh_r][_air_hold]
		handle_pos = handle_pos.lerp(_back_reach(handle_pos, sh_h, mid_sh, chest), _air_vis * smoothstep(deg_to_rad(130.0), deg_to_rad(165.0), _air_own))
	if mode == Mode.WATER and _hpass_on > 0.5 and _handle_was != Vector3.INF:
		var slow := (skel * _handle_was).move_toward(handle_pos, HANDLE_SPEED * get_process_delta_time())
		if slow.distance_to(handle_pos) > 0.001:
			handle_pos = _torso_out(slow, pelvis, mid_sh, chest, side, 0.04)      # um den Rumpf herum, nicht hindurch
	_handle_was = skel_inv * handle_pos if mode == Mode.WATER else Vector3.INF
	# Drehen in der Luft: springt der gewünschte Platz (eine Hand lässt los, der Griff darf weiter weg), gleitet die Handle dorthin
	if _air_vis > 0.0:
		var goal_at := skel_inv * handle_pos
		if _glide_goal != Vector3.INF:
			var step := goal_at - _glide_goal
			var jump := step - _glide_step
			var smooth := _glide_step + jump.limit_length(GLIDE_KINK)
			_glide_off += smooth - step
			_glide_step = smooth
		_glide_goal = goal_at
		_glide_off *= exp(-GLIDE_RATE * maxf(get_process_delta_time(), 0.0001))
		if _glide_off.length() > 0.001:
			handle_pos = _torso_out(skel * (goal_at + _glide_off), pelvis, mid_sh, chest, side, 0.04)
	else:
		_glide_goal = Vector3.INF
		_glide_step = Vector3.ZERO
		_glide_off = Vector3.ZERO
	var a := handle_pos - bar_axis * 0.1
	var b := handle_pos + bar_axis * 0.1
	# jede Hand an das Griffende, das näher an ihrer Schulter liegt (sonst überkreuzen die Arme); stetig: wird es
	# knapp, rutschen beide Hände zur Mitte statt die Enden zu tauschen (die Hände sprangen sonst)
	var diff := sh_l.distance_to(b) + sh_r.distance_to(a) - sh_l.distance_to(a) - sh_r.distance_to(b)
	var s := clampf(diff / 0.06, -1.0, 1.0)
	if _one > 0.0 or _toe > 0.05:          # Oberkörper offen: die Schultern stehen hintereinander, die Wahl kippte und mit ihr die Hand
		s = maxf(s, 0.4)
	var ends := [handle_pos - bar_axis * 0.1 * s, handle_pos + bar_axis * 0.1 * s]
	ends[_one_hand] = (ends[_one_hand] as Vector3).lerp(handle_pos, one * 0.8)     # eine Hand greift in der Mitte
	# Handle Pass: eine Hand lässt los, wenn ihr Griffende hinter der Brust auf der anderen Körperseite liegt
	# (dorthin käme sie nur durch den Rumpf) – also hinter dem Rücken auf der fremden Seite. In der Rückenmitte
	# greift sie wieder zu (Übergabe). Zeitlich geglättet: die Hand bewegt sich hin und weg, statt zu springen
	# vorausschauend: Lage der Griffenden nach der Zeit, die eine Hand braucht (Körper dreht sich weiter)
	var dt := maxf(get_process_delta_time(), 0.0001)
	var yaw_now := global_basis.get_euler().y
	var turn := -wrapf(yaw_now - _hpass_yaw, -PI, PI) / dt / HPASS_RATE
	_hpass_yaw = yaw_now
	var want := Vector2.ZERO
	for j in 2:
		var own := side if j == 0 else -side
		var d: Vector3 = (ends[j] - _spine_at(ends[j], pelvis, mid_sh)).rotated(Vector3.UP, clampf(turn, -1.0, 1.0))
		want[j] = (1.0 - smoothstep(0.02, 0.16, d.dot(chest))) * (1.0 - smoothstep(-0.14, 0.0, d.dot(own))) * _hpass_on
	# Anprall abgefangen: die Hand auf der Wandseite geht zum Ausgleich zur Seite hoch
	var balance := 0.0
	if _bump > 0.0:
		balance = _bump_amt * sin(PI * minf((1.0 - _bump / maxf(BUMP_WOBBLE, 0.01)) * 1.4, 1.0))
		var bj := 1 if _bump_side > 0.0 else 0
		want[bj] = maxf(want[bj], balance)
	# Drehen im Drift: gehalten wird mit der Hand auf der Seilseite; die andere lässt vorne los, geht um den Körper und übernimmt im Kreuz
	var behind_w := 0.0
	if _pass_w > 0.0:
		var soon := _pass_psi - clampf(turn, -0.6, 0.6)
		behind_w = _pass_w * smoothstep(deg_to_rad(50.0), deg_to_rad(105.0), absf(_pass_psi))
		for j in 2:
			var own := wrapf(soon if j == 0 else -soon, -PI, PI)         # > 0: Seil auf der eigenen Seite
			var off := smoothstep(deg_to_rad(40.0), deg_to_rad(80.0), -own) * (1.0 - smoothstep(deg_to_rad(125.0), deg_to_rad(165.0), -own))
			if _air_vis > 0.0 and not drifting:
				off = 0.0 if _air_hold < 0 or j == _air_hold or j == _air_to else 1.0
				if off > 0.5 and _air_own > deg_to_rad(115.0) and _air_ready and (_air_rate * (1.0 if _air_hold == 0 else -1.0) > 2.5 or _air_hold != _lead_hand()):
					off = 0.35                 # gleich wird übergeben: die freie Hand geht schon hinter den Rücken
			want[j] = lerpf(want[j], off, _pass_w)
			var up := smoothstep(deg_to_rad(120.0), deg_to_rad(175.0), absf(_pass_psi)) if j == 0 else 0.0      # im Kreuz links über rechts
			ends[j] = (ends[j] as Vector3).lerp(handle_pos + _pass_thumb * lerpf(-0.05, 0.05, up), behind_w)
	want[_one_hand] *= 1.0 - one
	if _air_on and one > 0.001:                   # gerade erst in die Drehung: die freie Hand bleibt frei, außer sie soll übernehmen
		want[one_free] = 0.0 if _air_to == one_free or _air_hold == one_free else 1.0
	want *= 1.0 - _air_roll
	want *= 1.0 - _toe_on * (1.0 - _air_vis)      # toeside gekantet gibt es keine Übergabe hinter dem Rücken, auch nicht einhändig
	if want.x > 0.5 and want.y > 0.5:             # nie beide los: die näher am Griff hält
		if want.x < want.y: want.x = 0.0
		else: want.y = 0.0
	# Übergabe: losgelassen wird erst, wenn die andere Hand fest zugegriffen hat; dann gehen die Finger auf und danach erst die Hand weg
	for j in 2:
		var bump_free := balance > 0.0 and j == (1 if _bump_side > 0.0 else 0)
		if bump_free or _hpass_on < 0.5 or one > 0.001 and not _air_on:
			_hand_go[j] = false
			_hand_take[j] = false
			continue
		_hand_go[j] = want[j] > 0.5 and (_hand_go[j] or _hpass_free[j] > 0.3 or _hand_x[1 - j] > HAND_FIRM and _hand_gap[1 - j] < HAND_TOUCH)
		if _pass_w > 0.5 and _hpass_free[j] < 0.3 and not _hand_take[j] and _hand_gap[j] > 0.012 and _hand_x[1 - j] > HAND_FIRM and _hand_gap[1 - j] < 0.006:
			_hand_go[j] = true               # der Arm kommt nicht mehr mit und die andere hält: gleich auf
		_hand_take[j] = not _hand_go[j] and want[j] <= 0.5 and (_hpass_free[j] > 0.02 or _hand_x[j] < 1.0)
		if want[j] > 0.5 and _hpass_free[j] < 0.3 and (not _hand_go[j] or _hand_x[j] > HAND_FREE):
			want[j] = 0.0
	# zugreifen etwas schneller als loslassen
	for j in 2:
		var rate := HPASS_RATE * (1.6 if want[j] < _hpass_free[j] else 1.0)
		if _air_on and j == _air_to and is_sliding():
			rate *= SLIDE_REACH              # Slider: nichts drängt, die Hand kommt ruhig zur Handle
		_hpass_free[j] = lerpf(_hpass_free[j], want[j], 1.0 - exp(-dt * rate))
	# Hände umschließen den Griff (Faust), Daumen zur Griffmitte. Hinter dem Rücken zeigt der Ellbogen
	# nach außen hinten; eine gelöste Hand geht zur Seite raus (Balance), um den Rumpf herum
	# einhändig: zuerst greift die Führhand, dann wird die Haltung der freien Hand gerechnet und mit ihrem Griff überblendet
	if apart <= 0.0 or one > 0.999:
		_reach_at = Vector3.INF
	var hang_pose: Array = []
	var hang_wrist := Quaternion.IDENTITY      # … und ihr Handgelenk gegenüber dem Unterarm
	var hang: Array = []               # hängende Hand: [Handgelenk, Ausrichtung, Ellbogen-Richtung] im Skelettraum
	var first := _air_hold if _air_vis > 0.0 and _air_hold >= 0 and one <= 0.001 else _one_hand
	for j: int in [first, 1 - first]:
		var sh: Vector3 = [sh_l, sh_r][j]
		var out := (sh - mid_sh).normalized()
		if j == one_free and one > 0.001:
			var held := _rig.snapshot()
			var sway := sin(Time.get_ticks_msec() * 0.0021) * 0.02
			var low := _torso_out(sh + out * 0.24 + down * (0.42 + sway - 0.12 * _one_air) + chest * lerpf(0.1, 0.33, _one_air), pelvis, mid_sh, chest, side, 0.06)
			low = low.lerp(_torso_out(sh + out * 0.4 + down * (0.27 + sway * 1.5) + chest * 0.16, pelvis, mid_sh, chest, side, 0.06), smoothstep(0.0, 1.0, maxf(_slide_vis, _roll_free)))      # Slider, Rollen: Arm seitlich zum Balancieren
			low = low.lerp(sh + out * 0.46 + down * 0.12 + chest * 0.22, smoothstep(0.0, 0.7, _tuck))      # Frontroll eingerollt: neben den Knien
			var fs := "l" if one_free == 0 else "r"
			var elbow := sh + down * 0.4 - chest * 0.35 + out * 0.15
			_rig.arm(fs, skel_inv * low, skel_inv * elbow)
			_rig.lay_hand(fs, skel_inv.basis * ((low - sh).normalized() + chest * 0.5), skel_inv.basis * (-out * 0.5 - chest * 0.8), 0.4)      # Handfläche nach hinten-innen
			if one > 0.999:
				break
			hang_pose = _rig.snapshot()
			hang = [skel_inv * low, _rig.global_pose("hand_" + fs).basis.orthonormalized(), elbow]
			hang_wrist = _rig.skeleton.get_bone_pose_rotation(_rig.skeleton.find_bone("hand_" + fs))
			_rig.blend_from(held, 1.0)
		var pole := sh + Vector3.DOWN * lerpf(0.6, 0.25, _hpass_back) + out * lerpf(0.25, 0.5, _hpass_back) \
			- chest * 0.3 * _hpass_back
		var at: Vector3 = ends[j]
		var dir := (handle_pos - at).normalized() * 0.1
		if behind_w > 0.0:
			# haltende Hand: Daumen wie _pass_thumb; auf der fremden Seite (sie lässt gerade los) bleibt der Daumen zur Griffmitte
			var own := _pass_psi if j == 0 else -_pass_psi
			var thumb := _pass_thumb * (-0.1 if own < 0.0 and own > -deg_to_rad(105.0) else 0.1)
			dir = thumb if dir.dot(thumb) < 0.0 else dir.lerp(thumb, behind_w)
		if _pass_w > 0.0:
			# Handle neben der Hüfte: Ellbogen der haltenden Hand nach oben hinten, sonst klappt er vor den Bauch
			var own := _pass_psi if j == 0 else -_pass_psi
			var wing := _pass_w * smoothstep(deg_to_rad(15.0), deg_to_rad(50.0), own) * (1.0 - smoothstep(deg_to_rad(125.0), deg_to_rad(180.0), own))
			pole = pole.lerp(sh - chest * 0.6 + Vector3.UP * 0.1 + out * 0.2, wing)
		var f: float = _hpass_free[j]
		# Lage der haltenden Hand um den Rumpf mitzählen (stetig, damit klar ist, ob sie vorne oder hinter dem Rücken herum auf die fremde Seite kam)
		# (greift sie vorne wieder zu, kommt sie erst ganz hinter dem Rücken hervor)
		if _pass_w <= 0.0 or _hand_take[j] and f > 0.3 and (_air_vis <= 0.0 or behind_w > 0.5 or _back_phi[j] > -0.2):
			_back_phi[j] = INF
		elif f < 0.3:
			var from := at - _spine_at(at, pelvis, mid_sh)
			var phi := atan2(from.dot(chest), from.dot(out))
			_back_phi[j] = phi if _back_phi[j] == INF else _back_phi[j] + wrapf(phi - _back_phi[j], -PI, PI)
			# über die Rückenmitte hinaus: Ellbogen nach hinten oben, sonst liegt der Arm im Rücken
			pole = pole.lerp(sh - chest * 0.8 + Vector3.UP * 0.35 + out * 0.3, behind_w * smoothstep(deg_to_rad(-80.0), deg_to_rad(-125.0), _back_phi[j]))
		var loose_w := 0.0
		# hinter dem Rücken losgelassen: die Hand geht dort zurück, wo sie herkam, um den Rücken herum auf ihre Seite – nie quer durch den Körper
		if f > 0.001 and _back_phi[j] < 0.3:
			if f >= 0.3:
				_back_phi[j] = move_toward(_back_phi[j], 0.299, BACK_RATE * dt)
			var phi := maxf(_back_phi[j], deg_to_rad(-125.0))
			# Ziel: locker hängend wie beim einhändigen Fahren; auf dem Weg dorthin eng um den Rumpf und tief, der Arm fast gestreckt (sonst verdreht er sich)
			var home := smoothstep(deg_to_rad(-70.0), 0.2, phi)
			var center := _spine_at(at, pelvis, mid_sh)
			center.y = lerpf(center.y, sh.y - 0.42, smoothstep(deg_to_rad(-120.0), deg_to_rad(-65.0), phi))
			var ell := 1.0 / sqrt(pow(cos(phi) / TORSO_WIDTH, 2.0) + pow(sin(phi) / TORSO_DEPTH, 2.0)) + 0.1
			var low := sh + out * 0.24 + Vector3.DOWN * 0.42 + chest * 0.1
			loose_w = smoothstep(0.0, 0.5, f)
			at = at.lerp((center + (out * cos(phi) + chest * sin(phi)) * ell).lerp(low, home), loose_w)
			at = at.lerp(_back_reach(at, sh, mid_sh, chest), smoothstep(deg_to_rad(-60.0), deg_to_rad(-95.0), phi) * _air_vis)
			pole = pole.lerp((sh - chest * 0.8 + Vector3.UP * 0.35 + out * 0.3).lerp(sh + Vector3.DOWN * 0.4 - chest * 0.35 + out * 0.15, smoothstep(deg_to_rad(-120.0), deg_to_rad(-75.0), phi)), loose_w)
		elif f > 0.001:
			var away := sh + out * lerpf(0.45, 0.6, balance) + Vector3.DOWN * lerpf(0.4, 0.05, balance) + chest * 0.15
			# Drehen in der Luft: locker angewinkelt vor dem Körper zum Ausbalancieren; von dort außen um die Hüfte zur Handle hinter dem Rücken
			away = away.lerp(sh + out * 0.24 + Vector3.DOWN * 0.3 + chest * 0.33, _air_vis * (1.0 - balance) * (behind_w if j == _air_to else 1.0))
			at = at.lerp(away, f) + out * (behind_w * _air_vis * f * (1.0 - f))
			if is_sliding() and j != _air_to:
				at += chest * (0.2 * (1.0 - behind_w) * _air_vis * f * (1.0 - f))      # Slider: losgelassen im Bogen vor dem Bauch zurück
			dir = dir.lerp(chest, f)
			pole = pole.lerp(sh + Vector3.DOWN * 0.5 - chest * 0.2 + out * 0.2, f)
		# Ellbogen nach unten, nah am Körper; toeside gekantet bei beiden Armen (nach außen gekippt verdrehte sich die Hand einmal ganz)
		pole = pole.lerp(sh + down * 0.8 - out * 0.05, maxf(one if j == _one_hand else 0.0, _toe * (1.0 - _air_vis)))
		at = _torso_out(at, pelvis, mid_sh, chest, side, 0.05)
		_rig.grip("l" if j == 0 else "r", skel_inv * at, skel_inv.basis * dir, skel_inv * pole, _hpass_on)
		if loose_w > 0.0:
			# freie Hand: in Verlängerung des Unterarms, Handfläche nach hinten-innen
			var fs := "l" if j == 0 else "r"
			var hold := _rig.snapshot()
			_rig.arm(fs, skel_inv * at, skel_inv * pole)
			_rig.lay_hand(fs, skel_inv.basis * ((at - sh).normalized() + chest * 0.5), skel_inv.basis * (-out * 0.5 - chest * 0.8), 0.4)
			_rig.blend_from(hold, 1.0 - loose_w)
		if _air_vis > 0.0 and j == _air_hold and one <= 0.001 and _pass_arm.size() == 6:
			# weit hinter dem Rücken kommt die haltende Hand nicht ganz an den gewünschten Platz: die andere greift dorthin, wo die Handle wirklich ist
			_swing_arm(j, _pass_arm, dt)
			var held := _held_points()[j]
			ends[1 - j] += held - (handle_pos + bar_axis * clampf((held - handle_pos).dot(bar_axis), -0.12, 0.12))
		if j == one_free and not hang.is_empty() and _air_on:      # beim Drehen bleibt sie frei: nur die Haltung überblenden
			_rig.blend_arms_from(hang_pose, one * _hpass_free[j], "l" if j == 0 else "r")
			if is_sliding():               # das Handgelenk gleich: über den Griff in der Luft drehte sich die Hand einmal um den Unterarm
				var wrist := _rig.skeleton.find_bone("hand_l" if j == 0 else "hand_r")
				var now := _rig.skeleton.get_bone_pose_rotation(wrist)
				_rig.skeleton.set_bone_pose_rotation(wrist, now.slerp(hang_wrist, smoothstep(0.0, 0.1, _hpass_free[j])))
		elif j == one_free and not hang.is_empty() and _roll_arm.size() == 3:
			# Frontroll: der Arm löst sich aus seiner Haltung beim Loslassen, der Körper dreht ihn mit weg (nicht der Stange nach)
			var part := "l" if j == 0 else "r"
			var off := smoothstep(_roll_from, _roll_from + 0.45, _one)      # die ersten Augenblicke noch mit der Stange mit
			for k in 3:
				var bone := _rig.skeleton.find_bone((["upperarm_", "lowerarm_", "hand_"][k] as String) + part)
				_rig.skeleton.set_bone_pose_rotation(bone, _rig.skeleton.get_bone_pose_rotation(bone).slerp(_roll_arm[k], off))
			_rig.blend_arms_from(hang_pose, smoothstep(_roll_from, 1.0, _one), part)
		elif j == one_free and not hang.is_empty() and apart > 0.0:
			_reach_for_bar("l" if j == 0 else "r", hang, apart, skel_inv * pole, skel_inv * (hang[2] as Vector3),
				func(p: Vector3) -> Vector3: return skel_inv * _torso_out(skel * p, pelvis, mid_sh, chest, side, 0.06), skel_inv.basis * chest)
	# freie Hand dreht sich beim Zugreifen/Loslassen zügig, aber nie in einem Bild um (Ristgriff und hängende Hand liegen weit auseinander)
	var hand := _rig.skeleton.find_bone("hand_l" if one_free == 0 else "hand_r")
	var goal := _rig.skeleton.get_bone_pose_rotation(hand)
	if _one_wrist_of != one_free:          # die Hände haben gewechselt: weiter mit der eigenen Lage aus dem letzten Bild, nicht mit der der anderen Hand
		_one_wrist_of = one_free
		if _pass_arm.size() == 6:
			_one_wrist = _pass_arm[one_free * 3 + 2]
	_one_turn = 0.25 if _one > 0.0 else maxf(_one_turn - dt, 0.0)
	if _one_turn > 0.0 and _one < 1.0 and _roll_arm.is_empty():
		# Verdrehung um den Unterarm im natürlichen Bereich halten (Handrücken oben/außen), sonst schwingt die Hand einmal herum
		var rest := _rig.skeleton.get_bone_rest(hand).basis.get_rotation_quaternion()
		var rel := goal * rest.inverse()
		var twist := Quaternion(0.0, rel.y, 0.0, rel.w).normalized()
		var roll := wrapf(2.0 * atan2(rel.y, rel.w), -PI, PI)
		var mirror := 1.0 if one_free == 0 else -1.0
		var natural := rel * twist.inverse() * Quaternion(Vector3.UP, clampf(roll * mirror, 0.8, 1.9) * mirror) * rest
		goal = goal.slerp(natural, smoothstep(0.0, 0.35, apart))      # auf der Stange liegend dreht sich die Hand nicht
		var left := _one_wrist.angle_to(goal)
		goal = _one_wrist.slerp(goal, minf(1.0, ONE_WRIST_RATE * 1.7 * dt / maxf(left, 0.001)))
		_rig.skeleton.set_bone_pose_rotation(hand, goal)
	_one_wrist = goal
	# Drehen im Drift: Arme schwingen, springen nie; die gelöste Hand ruhiger als die haltende
	var swing := (_raley or _air_roll > 0.0) and mode == Mode.AIR                 # Raley: beim Durchschwingen klappten die Ellbogen in einem Bild um
	_pass_calm = DRIFT_CALM if _pass_w > 0.01 or swing else maxf(_pass_calm - dt, 0.0)
	var calm := _pass_calm > 0.0 and (mode == Mode.WATER or _air_vis > 0.0 or swing)
	_pass_arm = _swing_arms(_pass_arm, calm, dt)
	if calm or _pass_calm > 0.0 and mode == Mode.AIR:      # die Handle bleibt in der Hand, die sie hält, auch wenn der Arm nachläuft
		var shift := Vector3.ZERO
		var sum := 0.0
		var points := _held_points()
		for j in 2:
			var held := points[j]
			var gap := held - (handle_pos + bar_axis * clampf((held - handle_pos).dot(bar_axis), -0.12, 0.12))
			var near := (0.000001 if _hand_go[j] else lerpf(0.000001, 1.0, smoothstep(0.6, 1.0, _hand_x[j]))) / (gap.length_squared() * gap.length_squared() + 0.000001)      # eine offene Hand hält nichts
			if _slide_vis > 0.0 and _air_on and _air_hold >= 0 and j != _air_hold:
				near *= 0.000001           # Übergabe auf dem Slider: bis die andere fest zugreift, bestimmt allein die haltende Hand, wo die Handle ist
			shift += gap * near
			sum += near
		shift *= smoothstep(0.0, 0.1, _pass_calm) / sum
		handle_pos += shift
		if swing:
			# Raley: die Ellbogen schwingen begrenzt nach, beide Hände bleiben dabei an der Stange
			for j in 2:
				var held := _held_points()[j]
				var on_bar := handle_pos + bar_axis * clampf((held - handle_pos).dot(bar_axis), -0.12, 0.12)
				if _hand_x[j] > HAND_FIRM and _air_vis < 0.3 and not _hand_go[j] and held.distance_to(on_bar) > 0.003:
					var part := "l" if j == 0 else "r"
					var elbow := _rig.global_pose("lowerarm_" + part).origin
					var end: Vector3 = ends[j] + shift
					_rig.grip(part, skel_inv * end, skel_inv.basis * ((handle_pos - end).normalized() * 0.1), elbow, _hpass_on)
	# toeside gekantet (Seitenwechsel in der Wende): beide Handgelenke drehen zügig mit, springen aber nie in einem Bild um
	var lagging := false
	for j in 2:
		var hb := _rig.skeleton.find_bone("hand_l" if j == 0 else "hand_r")
		var q := _rig.skeleton.get_bone_pose_rotation(hb)
		if _toe_on > 0.05 and mode == Mode.WATER:
			var gap_q: float = _toe_wrist[j].angle_to(q)
			q = _toe_wrist[j].slerp(q, minf(1.0, ONE_WRIST_RATE * dt / maxf(gap_q, 0.001)))
			_rig.skeleton.set_bone_pose_rotation(hb, q)
			lagging = lagging or gap_q > ONE_WRIST_RATE * dt
		_toe_wrist[j] = q
		_pass_arm[j * 3 + 2] = q            # beide Begrenzungen gehen vom gezeigten Bild aus
	if lagging:                        # Handgelenk läuft nach: die Handle bleibt fest in der näheren Hand
		var best := Vector3.INF
		for j in 2:
			var held := _held_points()[j]
			var off := held - (handle_pos + bar_axis * clampf((held - handle_pos).dot(bar_axis), -0.12, 0.12))
			if _hand_x[j] > HAND_FIRM and _hpass_free[j] < 0.05 and (j == _one_hand or best == Vector3.INF):
				best = off
		if best != Vector3.INF:
			handle_pos += best
	return handle_pos


## Arme höchstens mit DRIFT_ARM_RATE weiterdrehen (gelöste Hand ruhiger), ausgehend von der Haltung im letzten Bild (was); on aus = nur merken.
func _swing_arms(was: Array[Quaternion], on: bool, dt: float, rate := DRIFT_ARM_RATE) -> Array[Quaternion]:
	var arms: Array[Quaternion] = []
	for j in 2:
		if on and was.size() == 6:
			_swing_arm(j, was, dt, rate)
		for part: String in ["upperarm_", "lowerarm_", "hand_"]:
			arms.append(_rig.skeleton.get_bone_pose_rotation(_rig.skeleton.find_bone(part + ("l" if j == 0 else "r"))))
	return arms


func _swing_arm(j: int, was: Array[Quaternion], dt: float, rate := DRIFT_ARM_RATE) -> void:
	var most := lerpf(rate, rate * 0.6, 0.0 if j == _air_to and _air_vis > 0.0 else _hpass_free[j]) * dt
	for k in 3:
		var bone := _rig.skeleton.find_bone((["upperarm_", "lowerarm_", "hand_"][k] as String) + ("l" if j == 0 else "r"))
		var q := _rig.skeleton.get_bone_pose_rotation(bone)
		var before := was[j * 3 + k]
		_rig.skeleton.set_bone_pose_rotation(bone, before.slerp(q, minf(1.0, most / maxf(before.angle_to(q), 0.001))))


## Freie Hand unterwegs zwischen Hängen (apart 1) und Griff (0; die Hand liegt gerade fertig am Griff): vor dem Körper hoch und von innen
## oben auf die Stange, nie von unten hindurch. Loslassen läuft denselben Weg zurück. Alles im Skelettraum, free hält den Weg aus dem Rumpf.
func _reach_for_bar(side: String, hang: Array, apart: float, pole: Vector3, pole_hang: Vector3, free: Callable, chest: Vector3) -> void:
	var hand := "hand_" + side
	var end := _rig.global_pose(hand)
	var f := (_rig.global_pose("middle_01_" + side).origin - end.origin).normalized()
	var a := _rig.global_pose("index_01_" + side).origin - _rig.global_pose("pinky_01_" + side).origin
	var palm := f.cross(a - f * a.dot(f)).normalized() * (1.0 if side == "l" else -1.0)
	var from: Vector3 = hang[0]
	var above := end.origin - palm * ONE_ABOVE - f * ONE_INSIDE
	var t := 1.0 - apart
	var at := from.bezier_interpolate(from + chest.normalized() * 0.18, above, end.origin, t)
	at = at.lerp(free.call(at), smoothstep(0.0, 0.3, apart))
	# nicht zu dicht an der Schulter vorbei (Arm klappt sonst ein und schnellt wieder auf)
	var sh := _rig.global_pose("upperarm_" + side).origin
	var near := at.distance_to(sh)
	at = sh + (at - sh) * (maxf(near, lerpf(near, 0.34, smoothstep(0.42, 0.3, near))) / maxf(near, 0.001))
	if _reach_at != Vector3.INF:
		at = _reach_at.move_toward(at, ONE_HAND_SPEED * get_process_delta_time())
	_reach_at = at
	_rig.arm(side, at, pole_hang.lerp(pole, smoothstep(0.0, 0.8, t)))
	# Handfläche zeigt schon zur Stange, bevor die Hand dort ankommt
	var turn := (hang[1] as Basis).get_rotation_quaternion().slerp(end.basis.get_rotation_quaternion(), smoothstep(0.0, 0.5, t))
	_rig.set_end_basis(hand, Basis(turn))


## Punkt der Wirbelsäule (Becken -> Schultermitte) auf Höhe von p.
static func _spine_at(p: Vector3, pelvis: Vector3, neck: Vector3) -> Vector3:
	var axis := neck - pelvis
	return pelvis + axis * clampf((p - pelvis).dot(axis) / axis.length_squared(), 0.0, 1.0)


## Platz einer Hand hinter dem Rücken so begrenzt, dass der Arm angewinkelt bleibt: höchstens BACK_ACROSS von der
## eigenen Schulter zur fremden Seite, damit der Ellbogen nach hinten außen zeigen kann.
func _back_reach(p: Vector3, sh: Vector3, mid_sh: Vector3, chest: Vector3) -> Vector3:
	var out := sh - mid_sh
	out = Vector3(out.x, 0.0, out.z).normalized()
	var over := -(p - sh).dot(out) - BACK_ACROSS
	if over > 0.0:
		p += out * over
	return p


## p aus dem Rumpf schieben (Ellipse um die Wirbelsäule, TORSO_DEPTH/TORSO_WIDTH + Rand), seitlich vom Rücken
## bzw. der Brust weg – ein Weg quer durch den Körper wird so zu einem Bogen außen herum.
static func _torso_out(p: Vector3, pelvis: Vector3, neck: Vector3, chest: Vector3, side: Vector3, margin: float) -> Vector3:
	var axis := neck - pelvis
	var t := (p - pelvis).dot(axis) / axis.length_squared()
	if t < -0.15 or t > 1.05:
		return p                                  # unter dem Becken / über den Schultern: kein Rumpf
	var d := p - (pelvis + axis * clampf(t, 0.0, 1.0))
	var x := d.dot(chest)
	var y := d.dot(side)
	var e := pow(x / (TORSO_DEPTH + margin), 2.0) + pow(y / (TORSO_WIDTH + margin), 2.0)
	if e >= 1.0:
		return p
	if e < 0.000001:
		return p + chest * (TORSO_DEPTH + margin)
	var g := 1.0 / sqrt(e) - 1.0
	return p + (chest * x + side * y) * g


## Durchhang der Seilkurve Griffmitte -> Carrier: Parabel mit gleicher Bogenlänge wie das (lose) Seil.
func _rope_sag(a: Vector3, b: Vector3) -> float:
	var chord := a.distance_to(b)
	return sqrt(3.0 * chord * maxf(rope_length - chord, 0.0) / 8.0)


static func _rope_at(a: Vector3, b: Vector3, sag: float, t: float) -> Vector3:
	var p := a.lerp(b, t)
	p.y = maxf(p.y - 4.0 * sag * t * (1.0 - t), 0.05)
	return p


## Kurvenstelle des Knotens: BRIDLE_LEN entlang der Seilkurve ab der Griffmitte.
static func _knot_t(a: Vector3, b: Vector3, sag: float) -> float:
	var walked := 0.0
	var prev := a
	var t := 0.0
	while t < 0.5:
		var nt := t + 0.002
		var p := _rope_at(a, b, sag, nt)
		var d := prev.distance_to(p)
		if walked + d >= BRIDLE_LEN:
			return t + (nt - t) * (BRIDLE_LEN - walked) / maxf(d, 0.000001)
		walked += d
		prev = p
		t = nt
	return t


## Eine Leine aus Gliedern zeichnen, durchhängend je nach Spiel (Länge minus Abstand).
func _draw_line_segs(first: int, a: Vector3, b: Vector3, length: float) -> void:
	var chord := a.distance_to(b)
	var slack := maxf(length - chord, 0.0)
	var sag := maxf(sqrt(3.0 * chord * slack / 8.0), slack * 0.5)
	var prev := a
	for i in BRIDLE_SEGS:
		var t := float(i + 1) / BRIDLE_SEGS
		var p := a.lerp(b, t)
		p.y = maxf(p.y - 4.0 * sag * t * (1.0 - t), 0.03)
		Util.place_beam(_bridle[first + i], prev, p)
		prev = p


## Zugseil vom Knoten (Kurvenstelle t0) bis zum Carrier.
func _draw_rope(a: Vector3, b: Vector3, sag: float, t0: float) -> void:
	_rope_mesh.clear_surfaces()
	_rope_mat.albedo_color = ROPE_COLOR * Weather.lum     # unbeleuchtete Linie: nachts abdunkeln, sonst leuchtet sie
	_rope_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, _rope_mat)
	for i in 21:
		_rope_mesh.surface_add_vertex(_rope_at(a, b, sag, lerpf(t0, 1.0, i / 20.0)))
	_rope_mesh.surface_end()
