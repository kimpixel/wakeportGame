class_name GuestBike
extends RefCounted
## E-Bike eines Gasts im Strand-Modus (BeachGuests baut je Zeile aus ebike.json eines, das feste Netz der Räder ist dann ausgeblendet).
## Geparkt steht es genau wie das feste Modell: auf dem Ständer geneigt, Lenker eingeschlagen. Sein Besitzer (GuestFlow, "rad": Modell in
## BeachGuests._list()) fasst es an den Griffen, rangiert es aus der Lücke (rückwärts im Bogen oder auf der Stelle herumgehoben), schiebt
## an, steigt auf und fährt den Weg der Gäste zum Tor; zurück fährt er bis vor seinen Platz, steigt ab, schiebt es in die Lücke und
## stellt es auf den Ständer.
##
## Wie bei GuestFlow kein Ablauf, der vor- oder zurückgespielt wird: Tatsachen sind Ort, Richtung und phase (PARKT, FASST, SCHIEBT,
## STEIGT, FAEHRT), step() bekommt in jedem Bild nur, wohin es gehen soll (heim oder fort), und plant von dort, wo das Rad gerade ist.
## Nur Anfassen/Abstellen und Auf-/Absteigen laufen bei einem Abbruch dieselbe Bahn zurück (_k).
## Netze: assets/characters/gaeste_dinge_raeder.glb aus tools/strand/build_ebike.py (Aufruf „teile"), je Rad acht bewegliche Teile;
## Maße und Drehpunkte in TYP sind dessen Ausgabe „RAD …" (Blender x, y, z -> hier x, z, -y: Fahrtrichtung +x, links -z).

enum {PARKT, FASST, SCHIEBT, STEIGT, FAEHRT}
const PATH := "res://assets/characters/gaeste_dinge_raeder.glb"
const TEILE := ["rahmen", "hinterrad", "kurbel", "pedal_l", "pedal_r", "staender", "lenkung", "vorderrad"]
const TYP := {
	"berg": {"R": 0.372, "hinten": -0.585, "vorn": 0.605, "tret": Vector3(-0.145, 0.345, 0.0), "kurbel": 0.168, "kopf": Vector3(0.3023, 0.9436, 0.0),
		"achse": Vector3(-0.407, 0.914, 0.0), "lenker": 14.0, "griff": Vector3(0.2941, 1.0122, 0.311), "sattel": Vector3(-0.389, 1.036, 0.0),
		"staender": Vector3(-0.445, 0.345, -0.085), "vor": 0.38, "ruecken": 0.42},
	"stadt": {"R": 0.262, "hinten": -0.505, "vorn": 0.505, "tret": Vector3(-0.075, 0.300, 0.0), "kurbel": 0.160, "kopf": Vector3(0.296, 0.7341, 0.0),
		"achse": Vector3(-0.342, 0.940, 0.0), "lenker": 10.0, "griff": Vector3(0.1324, 1.048, 0.2404), "sattel": Vector3(-0.306, 1.011, 0.0),
		"staender": Vector3(-0.345, 0.265, -0.085), "vor": 0.10, "ruecken": 0.14}}
const PEDAL := 0.148                 # m: Pedalmitte neben der Radmitte
const KURBEL0 := -0.35               # rad: so steht die rechte Kurbel im Modell
const NEIGUNG := 0.0873              # rad: so lehnt es auf dem Ständer (5 Grad nach links)
const SCHIEB := 0.17                 # rad: so lehnt es beim Schieben zu ihm hin (sonst reicht der rechte Arm nicht an den Griff)
const SEITE := 0.40                  # m: so weit links neben dem Rad geht er
const HAND_VOR := 0.16               # m: so weit hinter den Griffen
const HAND := 0.085                  # m: so viel weiter als der Arm reicht der Griff in der Hand
const SITZ := 0.075                  # m: Becken über dem Sattel
const NAH := 3.2                     # m: so weit vor seinem Platz steigt er ab

static var FAHRT: Array[float] = [3.4, 4.4, 6.6]             # m/s: gemütlich, zügig, Flucht
static var test_halt := -1.0                                 # nur Test (--rad-halt=K): das grüne Rad bleibt beim Aufsteigen bei K stehen
static var _netze := {}

var n: Node3D
var model := ""
var t: Dictionary                    # Maße (TYP)
var wer: GuestFlow                   # Besitzer
var phase := PARKT
var fort := false                    # mit dem Besitzer weggefahren
var da := true                       # zu sehen (als bewegliches Rad oder, wenn alle ruhen, im festen Netz: BeachGuests._raeder_fest)
var p := Vector2.ZERO                # Ort (x, z): Mitte zwischen den Rädern am Boden
var y := 0.0
var h := 0.0                         # Fahrtrichtung wie bei den Figuren: (sin h, cos h)
var v := 0.0
var roll := NEIGUNG                  # Neigung nach links
var pitch := 0.0
var steer := 0.0                     # Lenker, + = links
var stand := 1.0                     # Ständer: 1 = unten
var spin := 0.0
var tritt := 0.0
var heim_p := Vector2.ZERO
var heim_h := 0.0
var heim_y := 0.0
var _b: BeachGuests
var _teil := {}
var _col: CollisionShape3D
var _k := 0.0                        # Anfassen (0 = steht geparkt, 1 = in der Hand) bzw. Aufsteigen (0 = steht daneben, 1 = sitzt)
var _stufe := ""                     # Schritt beim Rangieren
var _war_heim := false
var _route: Array[Vector2] = []
var _i := 0
var _weit := 0.0
var _r := 0.0                        # in diese Richtung will er losfahren
var _q := Vector2.ZERO               # Punkt vor der Lücke
var _takt := 0
var _yr := INF
var _yf := 0.0
var _yp := INF                       # Boden unter ihm
var _ys := 0.0
var _grenze := 99.0
var _eng := Vector2.ZERO
var _geduld := 0.0                   # s: so lange wartet er schon vor seinem Platz auf das Nachbarrad
var _ton: AudioStreamPlayer3D        # Rollen und Freilauf
var _rollt := false                  # … läuft gerade (eigener Zustand: playing stimmt im Browser nicht)
var _kling := 0.0                    # s bis zur nächsten Klingel


## Netze der Teile nach Name (MODELL__TEIL); leer, wenn die Datei fehlt.
static func netze() -> Dictionary:
	if _netze.is_empty() and ResourceLoader.exists(PATH):
		var scene := (load(PATH) as PackedScene).instantiate()
		for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			_netze[str(mi.name)] = mi.mesh
		scene.free()
	return _netze


static func leeren() -> void:
	_netze.clear()


func _init(guests: BeachGuests, it: Dictionary, mat: Material) -> void:
	_b = guests
	model = it["model"]
	t = TYP["berg" if model.contains("berg") else "stadt"]
	var xf := BeachProps.place(it)
	heim_p = Vector2(xf.origin.x, xf.origin.z)
	heim_y = xf.origin.y
	heim_h = deg_to_rad(it.get("rot", 0.0)) + PI * 0.5
	n = Node3D.new()
	n.name = "Rad_" + model
	var lenkung := Node3D.new()
	n.add_child(lenkung)
	_teil["lenkung_n"] = lenkung
	var m := netze()
	for teil: String in TEILE:
		var mi := MeshInstance3D.new()
		mi.mesh = m.get(model + "__" + teil)
		mi.material_override = mat
		if teil == "vorderrad" or teil == "lenkung":
			lenkung.add_child(mi)
		else:
			n.add_child(mi)
		_teil[teil] = mi
	var body := StaticBody3D.new()
	body.collision_layer = BeachWalk.LAYER
	body.collision_mask = 0
	_col = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.75, 1.0, 0.42)
	_col.shape = box
	_col.position = Vector3(0.0, 0.5, -0.05)
	body.add_child(_col)
	n.add_child(body)
	_teil["body"] = body
	_ton = AudioStreamPlayer3D.new()
	_ton.stream = guests.ton_stream("fahrt", true)
	_ton.bus = Sfx.BUS_FX
	_ton.unit_size = 2.5
	_ton.max_distance = 40.0
	_ton.position = Vector3(0.0, 0.4, 0.0)
	n.add_child(_ton)
	guests.add_child(n)
	parke()


func material(mat: Material) -> void:
	for teil: String in TEILE:
		(_teil[teil] as MeshInstance3D).material_override = mat


func koerper() -> RID:
	return (_teil["body"] as StaticBody3D).get_rid()


## Steht wieder an seinem Platz wie am Anfang.
func parke() -> void:
	phase = PARKT
	fort = false
	p = heim_p
	y = heim_y
	h = heim_h
	v = 0.0
	roll = NEIGUNG
	pitch = 0.0
	steer = deg_to_rad(t["lenker"])
	stand = 1.0
	_k = 0.0
	_geduld = 0.0
	_route = []
	zeige(true)
	_zeige()


func zeige(on: bool) -> void:
	da = on
	n.visible = on and not _b.raeder_fest
	if not on:
		_rolle(0.0)
	_col.set_deferred("disabled", not on or phase != PARKT)


## Mit dem Besitzer fort.
func weg() -> void:
	fort = true
	phase = FAEHRT
	v = 0.0
	_route = []
	zeige(false)


## Kommt mit dem Besitzer im Sattel bei at wieder herein.
func kommt(at: Vector2) -> void:
	fort = false
	phase = FAEHRT
	_k = 1.0
	p = at
	_war_heim = true
	_route = _b.paths.route(p, heim_p)
	_i = 0
	h = atan2(-1.0, 0.3)
	if _route.size() > 1:
		h = atan2(_route[1].x - p.x, _route[1].y - p.y)
	v = 2.5
	roll = 0.0
	steer = 0.0
	stand = 0.0
	_yr = INF
	_boden(1.0)
	_yp = INF
	wer._g.rad = self
	_b.raeder_los()
	zeige(true)
	_figur(1.0)
	_zeige()


## Hier steht er, wenn er es anfasst: links neben dem Lenker.
func griffplatz() -> Vector2:
	var w := Basis(Vector3.UP, heim_h - PI * 0.5) * Vector3((t["griff"] as Vector3).x - HAND_VOR, 0.0, -SEITE)
	return heim_p + Vector2(w.x, w.z)


## Er steht am Griffplatz und greift zu.
func fass() -> void:
	phase = FASST
	_k = 0.0
	_stufe = ""
	_yp = INF
	wer._g.rad = self
	_b.raeder_los()
	_col.set_deferred("disabled", true)


## Test: wie weit steht es neben seinem Platz? (m, geparkt)
func daneben() -> float:
	return p.distance_to(heim_p) + absf(angle_difference(h, heim_h)) if phase == PARKT and not fort else 0.0


# ---------------------------------------------------------------- Ablauf

## Ein Bild weiter. heim = es soll an seinen Platz, sonst fort. Ergebnis: "" läuft, "frei" = steht geparkt und er hat losgelassen,
## "fort" = aus dem Bild gefahren, "kein_weg" = es gibt keinen Weg.
func step(delta: float, me: Vector3, heim: bool, eile: int) -> String:
	_takt += 1
	var out := ""
	var war := phase
	var alt := _stufe
	match phase:
		FASST:
			out = _fassen(delta, heim, eile)
		SCHIEBT:
			out = _schieben(delta, heim, eile)
		STEIGT:
			out = _steigen(delta, heim, eile)
		FAEHRT:
			out = _fahren(delta, me, heim, eile)
	if out == "":
		_figur(delta)
	_zeige()
	_kling -= delta
	_rolle(absf(v) if phase != PARKT else 0.0)
	if (war != phase or alt != _stufe or out != "") and _b.walk.game._quit_after > 0.0:      # Test: Log RAD
		print("RAD t=%.1f %s %s %s %s bei %s" % [_b.walk.game._elapsed, model.substr(6), ["parkt", "fasst", "schiebt", "steigt", "faehrt"][phase], _stufe if phase == SCHIEBT else "", out, p.snappedf(0.1)])
	return out


## Rollgeräusch nach dem Tempo: Schleife an, solange es rollt.
func _rolle(tempo: float) -> void:
	var an := tempo > 0.6 and n.visible and _ton.stream != null
	if an != _rollt:
		_rollt = an
		if an:
			_ton.play(Sfx.loop_start(_ton.stream.get_length()))
		else:
			_ton.stop()
	if an:
		_ton.volume_db = lerpf(-22.0, -6.0, clampf(tempo / 5.0, 0.0, 1.0)) + GuestFlow.LAUT
		_ton.pitch_scale = 0.75 + 0.07 * minf(tempo, 7.0)


func _klingelt() -> void:
	if _kling > 0.0:
		return
	_kling = 14.0
	_b.ton("klingel", n.position + Vector3(0.0, 1.0, 0.0), -3.0)


## Anfassen: aufrichten, Lenker gerade, Ständer hoch. Zurück: abstellen.
func _fassen(delta: float, heim: bool, eile: int) -> String:
	var unten := stand > 0.5
	_k = clampf(_k + (-1.0 if heim else 1.0) * delta * GuestFlow.FLINK[eile] / 1.5, 0.0, 1.0)
	var s := smoothstep(0.0, 1.0, _k)
	p = heim_p
	h = heim_h
	y = heim_y
	pitch = 0.0
	v = 0.0
	roll = lerpf(NEIGUNG, SCHIEB, s)
	steer = deg_to_rad(t["lenker"]) * (1.0 - smoothstep(0.2, 0.9, _k))
	stand = 1.0 - smoothstep(0.5, 0.85, _k)
	if unten != (stand > 0.5):
		_b.ton("staender", n.position + Vector3(0.0, 0.3, 0.0), -5.0)
	wer._g.speed = 0.0
	if _k >= 1.0:
		phase = SCHIEBT
		_stufe = ""
		_war_heim = heim
	elif _k <= 0.0:
		phase = PARKT
		_col.set_deferred("disabled", false)
		_figur(delta)
		return "frei"
	return ""


## Zu Fuß mit dem Rad: aus der Lücke rangieren und anschieben bzw. in die Lücke stellen.
func _schieben(delta: float, heim: bool, eile: int) -> String:
	if heim != _war_heim:
		_war_heim = heim
		_stufe = ""
	var f: float = GuestFlow.FLINK[eile] * GuestFlow.SCHNELL
	roll = lerpf(roll, SCHIEB, 1.0 - exp(-6.0 * delta))
	stand = move_toward(stand, 0.0, delta * 3.0)
	if heim:
		return _einparken(delta, f)
	match _stufe:
		"":
			if not _b.weg_frei():
				return ""
			_route = _b.paths.route(p, GuestFlow.AUSGANG)
			_i = 0
			if _route.size() < 2:
				return "kein_weg"
			var to := _voraus(2.5) - p
			_r = atan2(to.x, to.y)
			_weit = 0.0
			var back := -_vor()
			if absf(angle_difference(h, _r)) < 0.6:
				_stufe = "vor"
			elif _b.paths.frei(p + back * 0.8) and _b.paths.frei(p + back * 1.6):
				_stufe = "zurueck"
			else:
				_stufe = "dreh"
		"zurueck":                                   # rückwärts im Bogen aus der Lücke
			var err := angle_difference(h, _r)
			_frei(delta, -0.75 * f, signf(err) * minf(0.85 * f, absf(err) * 3.0))
			_weit += 0.75 * f * delta
			if absf(err) < 0.3:
				_stufe = "vor"
				_weit = 0.0
			elif _weit > 2.2 or not _b.paths.frei(p - _vor() * 0.9):
				_stufe = "dreh"
		"dreh":                                      # kein Platz: auf der Stelle herumheben
			var err := angle_difference(h, _r)
			_frei(delta, 0.0, signf(err) * minf(1.3 * f, absf(err) * 4.0 + 0.2))
			if absf(err) < 0.2:
				_stufe = "vor"
				_weit = 0.0
		"vor":                                       # ein paar Schritte anschieben, dann aufsteigen
			var to := _voraus(1.5) - p
			var err := angle_difference(h, atan2(to.x, to.y))
			var vel := (2.6 if eile == 2 else 1.25) * GuestFlow.SCHNELL * (1.0 - 0.6 * smoothstep(0.4, 1.2, absf(err)))
			_frei(delta, move_toward(v, vel, delta * 4.0), clampf(err * 3.0, -1.6, 1.6))
			_weit += v * delta
			if _weit > (1.8 if eile == 2 else 1.0) and absf(err) < 0.5:
				phase = STEIGT
				_k = 0.0
	return ""


## An seinen Platz: zum Punkt vor der Lücke, dort ausrichten, gerade hinein.
func _einparken(delta: float, f: float) -> String:
	var vor := Vector2(sin(heim_h), cos(heim_h))
	match _stufe:
		"":
			if p.distance_to(heim_p) < 0.05 and absf(angle_difference(h, heim_h)) < 0.05:
				_stufe = "rein"
				return ""
			if _geduld < 14.0 and _b.rad_vorrang(self):      # das Nachbarrad muss zuerst hinein: sonst stünde seins dem anderen im Weg
				_geduld += delta
				v = 0.0
				wer._g.speed = move_toward(wer._g.speed, 0.0, delta * 4.0)
				_boden(delta)
				return ""
			_q = heim_p - vor * 1.0                      # vorwärts hinein, wenn dahinter Platz ist, sonst rückwärts von vorn
			if not _b.paths.frei(_q):
				_q = heim_p + vor * 1.0
				if not _b.paths.frei(_q):
					_q = heim_p
			_route = []
			if p.distance_to(_q) > 1.2:
				if not _b.weg_frei():
					return ""
				_route = _b.paths.route(p, _q)
			if _route.size() < 2:
				_route.assign([p, _q])
			_i = 0
			_stufe = "hin"
		"hin":
			var d := p.distance_to(_q)
			if d < 0.12:
				_stufe = "dreh"
				return ""
			var to := (_voraus(1.0) if d > 1.0 else _q) - p
			var back := d < 1.6 and to.dot(_vor()) < 0.0        # das letzte Stück auch rückwärts
			var err := angle_difference(h, atan2(to.x, to.y) + (PI if back else 0.0))
			var vel := minf(1.2 * f, d * 1.8 + 0.25) * (1.0 - 0.7 * smoothstep(0.4, 1.2, absf(err)))
			_frei(delta, -vel if back else vel, clampf(err * 3.0, -1.6, 1.6))
		"dreh":
			var err := angle_difference(h, heim_h)
			_frei(delta, 0.0, signf(err) * minf(1.4 * f, absf(err) * 4.0 + 0.15))
			if absf(err) < 0.03:
				h = heim_h
				_stufe = "rein"
		"rein":
			var to := heim_p - p
			var d := to.length()
			if d < 0.03:
				p = heim_p
				h = heim_h
				v = 0.0
				phase = FASST
				_k = 1.0
				return ""
			var vel := minf(0.7 * f, d * 2.0 + 0.12)
			var step_ := minf(vel * delta, d)
			p += to / d * step_
			h = lerp_angle(h, heim_h, 1.0 - exp(-8.0 * delta))
			var dir := 1.0 if to.dot(vor) >= 0.0 else -1.0
			spin += dir * step_ / float(t["R"])
			v = dir * vel
			steer = lerpf(steer, 0.0, 1.0 - exp(-8.0 * delta))
			y = lerpf(y, heim_y, 1.0 - exp(-6.0 * delta))
			pitch = lerpf(pitch, 0.0, 1.0 - exp(-6.0 * delta))
			_geht(delta, v, 0.0)
	return ""


## Aufsteigen (und dieselbe Bewegung zurück: absteigen). Bis kurz vor Schluss steht das Rad.
func _steigen(delta: float, heim: bool, eile: int) -> String:
	var faehrt := not heim or p.distance_to(heim_p) > NAH + 1.8
	var weg := _weg(heim)
	if weg != "":
		return "" if weg == "warte" else weg
	_k = clampf(_k + (1.0 if faehrt else -1.0) * delta * GuestFlow.FLINK[eile] / 1.9, 0.0, 1.0)
	if test_halt >= 0.0 and model == "ebike_berg_gruen":
		_k = minf(_k, test_halt)
	roll = SCHIEB * (1.0 - smoothstep(0.8, 1.0, _k)) + 0.10 * smoothstep(0.3, 0.5, _k) * (1.0 - smoothstep(0.75, 1.0, _k))
	stand = move_toward(stand, 0.0, delta * 3.0)
	wer._g.speed = 0.0
	if _k > 0.8 and faehrt:                          # stößt sich ab und rollt an
		_lenkt(delta, 1.6, 2.0, 99.0)
	else:
		v = move_toward(v, 0.0, delta * 4.0)
		p += _vor() * v * delta
		spin += v * delta / float(t["R"])
		steer = lerpf(steer, 0.0, 1.0 - exp(-5.0 * delta))
	_boden(delta)
	if _k >= 1.0:
		phase = FAEHRT
		if faehrt and not heim and randf() < 0.35:       # los geht's
			_klingelt()
	elif _k <= 0.0:
		phase = SCHIEBT
		_stufe = ""
		v = 0.0
	return ""


## Weg zum Ziel, neu wenn das Ziel gewechselt hat: "" = da, "warte" = in diesem Bild kommt keiner mehr dran, "kein_weg".
func _weg(heim: bool) -> String:
	if _route.size() >= 2 and heim == _war_heim:
		return ""
	if not _b.weg_frei():
		return "" if _route.size() >= 2 else "warte"     # so lange noch den alten Weg weiter
	_war_heim = heim
	_route = _b.paths.route(p, heim_p if heim else GuestFlow.AUSGANG)
	_i = 0
	return "" if _route.size() >= 2 else "kein_weg"


func _fahren(delta: float, me: Vector3, heim: bool, eile: int) -> String:
	var weg := _weg(heim)
	if weg != "":
		return "" if weg == "warte" else weg
	var rest := _rest()
	var vmax: float = FAHRT[eile] * GuestFlow.SCHNELL
	var an := false
	if heim:
		var d := minf(rest, p.distance_to(heim_p)) - NAH
		an = d <= 0.0
		vmax = 0.0 if an else minf(vmax, sqrt(2.0 * 2.0 * d) + 0.6)
	vmax = minf(vmax, _leute(me))
	if vmax < v - 0.8 and v > 2.0 and not (heim and an):     # jemand im Weg
		_klingelt()
	_lenkt(delta, vmax, 2.8 if eile == 2 else 1.7, 3.5)
	var omega := v * tan(steer) / (float(t["vorn"]) - float(t["hinten"]))
	roll = lerpf(roll, atan(v * omega / 9.81), 1.0 - exp(-6.0 * delta))
	if v > 0.5 and vmax > v - 0.4:                   # tritt mit, beim Bremsen rollt er
		tritt += delta * TAU * clampf(v / 4.6, 0.45, 1.3)
	_boden(delta)
	if an and v < 0.25:
		phase = STEIGT
		_k = 1.0
	elif not heim and ((p.x > GuestFlow.SICHT.x and not _b.sieht(n.position)) or rest < 0.8):
		return "fort"
	return ""


## Dem Weg nach: lenken und Tempo.
func _lenkt(delta: float, vmax: float, gas: float, bremse: float) -> void:
	var lang: float = float(t["vorn"]) - float(t["hinten"])
	var to := _voraus(clampf(v * 0.7, 1.4, 3.2)) + _eng - p
	var err := angle_difference(h, atan2(to.x, to.y))
	var most := minf(0.75, atan(lang * 4.5 / maxf(v * v, 0.5)))
	steer = move_toward(steer, clampf(err * 1.6, -most, most), delta * 3.0)
	var want := vmax * (1.0 - 0.6 * smoothstep(0.35, 1.3, absf(err)))
	v = move_toward(v, want, delta * (bremse if want < v else gas))
	h += v * tan(steer) / lang * delta
	p += _vor() * v * delta
	spin += v * delta / float(t["R"])


## Frei bewegt (geschoben, gezogen, herumgehoben): Tempo und Drehung, der Lenker zeigt, wohin es geht.
func _frei(delta: float, vel: float, omega: float) -> void:
	v = vel
	h += omega * delta
	p += _vor() * vel * delta
	spin += vel * delta / float(t["R"])
	var lang: float = float(t["vorn"]) - float(t["hinten"])
	var want := clampf(atan2(omega * lang, maxf(absf(vel), 0.4)) * (1.0 if vel >= 0.0 else -1.0), -0.6, 0.6)
	steer = lerpf(steer, want, 1.0 - exp(-8.0 * delta))
	_boden(delta)
	_geht(delta, vel, omega)


## Schritte des Schiebenden.
func _geht(delta: float, vel: float, omega: float) -> void:
	var g := wer._g
	var s := vel + (omega * SEITE if absf(vel) > 0.05 else absf(omega) * SEITE)      # er geht außen bzw. innen herum
	g.speed = lerpf(g.speed, absf(s), 1.0 - exp(-8.0 * delta))
	g.add_way(s * delta)


func _vor() -> Vector2:
	return Vector2(sin(h), cos(h))


## Punkt auf dem Weg, weit m voraus.
func _voraus(weit: float) -> Vector2:
	var last := _route.size() - 1
	while _i < last - 1 and (p - _route[_i]).dot(_route[_i + 1] - _route[_i]) >= (_route[_i + 1] - _route[_i]).length_squared():
		_i += 1
	var q := Geometry2D.get_closest_point_to_segment(p, _route[_i], _route[_i + 1])
	var j := _i
	while true:
		var e := _route[j + 1]
		var d := q.distance_to(e)
		if d >= weit or j + 1 >= last:
			return q.move_toward(e, weit)
		weit -= d
		q = e
		j += 1
	return q


## Weg bis zum Ende (m).
func _rest() -> float:
	var last := _route.size() - 1
	var j := mini(_i, last - 1)
	var m := Geometry2D.get_closest_point_to_segment(p, _route[j], _route[j + 1]).distance_to(_route[j + 1])
	for k in range(j + 1, last):
		m += _route[k].distance_to(_route[k + 1])
	return m


## Leute vor dem Rad: so schnell darf er höchstens, und auf welcher Seite er vorbei will (_eng). Nur in jedem dritten Bild.
func _leute(me: Vector3) -> float:
	if _takt % 3 != 0:
		return _grenze
	_grenze = 99.0
	var eng := 0.0
	var f := _vor()
	var links := Vector2(f.y, -f.x)
	var wen: Array[Vector3] = []                     # x, z, Tempo in Fahrtrichtung
	if absf(me.y - y) < 1.5:
		wen.append(Vector3(me.x, me.z, 0.0))
	for o: Dictionary in _b._all:
		var og: BeachGuest = o["g"]
		if og == wer._g or not og.visible or absf(og.position.x - p.x) > 5.0 or absf(og.position.z - p.y) > 5.0:
			continue
		var mit := (og.rad.v if og.rad != null else og.speed) * maxf(Vector2(sin(og.rotation.y), cos(og.rotation.y)).dot(f), 0.0)
		wen.append(Vector3(og.position.x, og.position.z, mit))
	for e in wen:
		var rel := Vector2(e.x, e.y) - p
		var vor := rel.dot(f)
		var quer := rel.dot(links)
		if vor < 0.4 or vor > 4.5 or absf(quer) > 0.95:
			continue
		_grenze = minf(_grenze, maxf(maxf(vor - 1.4, 0.0) * 1.4 + e.z, 0.9))
		eng += (-1.0 if quer > 0.0 else 1.0) * (1.0 - vor / 4.5)
	var want := links * clampf(eng, -1.0, 1.0) * 0.95
	if want != Vector2.ZERO and not _b.paths.frei(p + f * 1.5 + want):
		want = Vector2.ZERO
	_eng = want
	return _grenze


## Höhe und Steigung aus dem Boden unter beiden Rädern.
func _boden(delta: float) -> void:
	var hi: float = t["hinten"]
	var vo: float = t["vorn"]
	if _takt % 3 == 0 or _yr == INF:
		var a := p + _vor() * hi
		var b := p + _vor() * vo
		var neu := _yr == INF
		_yr = _b._ground(a.x, a.y)
		_yf = _b._ground(b.x, b.y)
		if neu:
			y = lerpf(_yr, _yf, -hi / (vo - hi))
			pitch = atan2(_yf - _yr, vo - hi)
	var w := 1.0 - exp(-10.0 * delta)
	y = lerpf(y, lerpf(_yr, _yf, -hi / (vo - hi)), w)
	pitch = lerpf(pitch, atan2(_yf - _yr, vo - hi), w)


## 0 = er steht links daneben, 1 = er sitzt im Sattel.
func _sitzt() -> float:
	return smoothstep(0.25, 0.85, _k) if phase == STEIGT else (1.0 if phase == FAEHRT else 0.0)


## Stellt die Figur ans Rad bzw. in den Sattel.
func _figur(delta: float) -> void:
	var g := wer._g
	var a := _sitzt()
	var auf := Basis(Vector3.UP, h - PI * 0.5)
	var gx: float = (t["griff"] as Vector3).x - HAND_VOR
	var sx: float = (t["sattel"] as Vector3).x
	var neben := Vector3(p.x, 0.0, p.y) + auf * Vector3(gx, 0.0, -SEITE)
	if _takt % 3 == 1 or _yp == INF:
		var neu := _yp == INF
		_yp = _b._ground(neben.x, neben.z)
		if neu:
			_ys = _yp
	_ys = lerpf(_ys, _yp, 1.0 - exp(-12.0 * delta))
	neben.y = _ys
	var drauf := n.transform * Vector3(sx, 0.0, 0.0)
	g.transform = Transform3D(Basis(Vector3.UP, h).slerp((n.basis * Basis(Vector3.UP, PI * 0.5)).orthonormalized(), a), neben.lerp(drauf, a))


## Teile an ihre Stelle.
func _zeige() -> void:
	n.transform = Transform3D(Basis(Vector3.UP, h - PI * 0.5) * Basis(Vector3.BACK, pitch) * Basis(Vector3.RIGHT, -roll), Vector3(p.x, y, p.y))
	var r: float = t["R"]
	(_teil["lenkung_n"] as Node3D).transform = _um(t["kopf"], Basis((t["achse"] as Vector3).normalized(), steer))
	(_teil["vorderrad"] as Node3D).transform = _um(Vector3(t["vorn"], r, 0.0), Basis(Vector3.BACK, -spin))
	(_teil["hinterrad"] as Node3D).transform = _um(Vector3(t["hinten"], r, 0.0), Basis(Vector3.BACK, -spin))
	(_teil["kurbel"] as Node3D).transform = _um(t["tret"], Basis(Vector3.BACK, -tritt))
	(_teil["staender"] as Node3D).transform = _um(t["staender"], Basis(Vector3.BACK, -1.45 * (1.0 - stand)))
	for z: float in [-1.0, 1.0]:
		(_teil["pedal_l" if z < 0.0 else "pedal_r"] as Node3D).position = _arm(z, tritt) - _arm(z, 0.0)


static func _um(o: Vector3, b: Basis) -> Transform3D:
	return Transform3D(b, o - b * o)


## Kurbelarm (ab dem Tretlager) der Seite z (-1 links, 1 rechts) bei diesem Tritt.
func _arm(z: float, w: float) -> Vector3:
	return Basis(Vector3.BACK, -w) * Vector3(cos(KURBEL0), sin(KURBEL0), 0.0) * (float(t["kurbel"]) * z)


## Mitte des Pedals (Raum des Rads)
func _pedal(z: float) -> Vector3:
	return (t["tret"] as Vector3) + _arm(z, tritt) + Vector3(0.0, 0.0, z * PEDAL)


# ---------------------------------------------------------------- Haltung des Besitzers (BeachGuest.pose)

func haltung(g: BeachGuest) -> void:
	var rig := g.rig
	var xf := n.global_transform
	var lenk := xf * (_teil["lenkung_n"] as Node3D).transform
	var gr: Vector3 = t["griff"]
	var hl := lenk * Vector3(gr.x, gr.y, -gr.z)
	var hr := lenk * gr
	var from := rig.snapshot()
	if phase == FASST or phase == SCHIEBT or phase == PARKT:      # steht bzw. geht daneben: nur die Hände an die Griffe
		rig.bend_spine(Quaternion(Vector3.RIGHT, 0.10))
		_beuge(g, hl, hr, Vector3.BACK, 0.06, 4)         # zum Rad hinüber, bis die rechte Hand am Griff ist
		_hand(g, "l", hl)
		_hand(g, "r", hr)
		rig.look_at(rig.to_skel(xf * Vector3(4.0, 0.9, 0.3)), 0.6)
		rig.blend_from(from, 1.0 - (smoothstep(0.0, 0.55, _k) if phase != SCHIEBT else 1.0))
		return
	var k := _k if phase == STEIGT else 1.0
	var s := g._s
	var sat: Vector3 = t["sattel"]
	var tp := smoothstep(0.45, 1.0, k)
	rig.begin()
	var becken := Vector3(0.0, g._u, 0.0).lerp(rig.to_skel(xf * (sat + Vector3(0.03, SITZ * s, 0.0))), tp)
	rig.set_pelvis(becken, Basis(Vector3.RIGHT, lerpf(0.10, t["vor"], tp)))
	rig.bend_spine(Quaternion(Vector3.RIGHT, lerpf(0.12, t["ruecken"], tp)))
	_beuge(g, hl, hr, Vector3.RIGHT, 0.10, 5)            # vorbeugen, bis beide Hände an den Griffen sind
	var hoch := 0.085 * s + g._sole
	var auf := Transform3D(Basis(Vector3.UP, h - PI * 0.5), Vector3(p.x, _ys, p.y))
	var gx := gr.x - HAND_VOR
	for side: String in ["l", "r"]:
		var z := -1.0 if side == "l" else 1.0
		var sx := -z
		var pedal := rig.to_skel(xf * (_pedal(z) + Vector3(-0.07, hoch + 0.012, 0.0)))
		var at := Vector3.ZERO
		var pole := Vector3.ZERO
		if side == "l":                              # Standbein: bleibt am Boden, bis er sich abstößt
			var steht := rig.to_skel(auf * Vector3(gx, hoch + 0.05 * smoothstep(0.4, 0.78, k), -SEITE - 0.10))
			at = steht.lerp(pedal, smoothstep(0.78, 1.0, k))
			pole = becken + Vector3(sx * 0.14, 0.25, 1.0)
		else:                                        # schwingt hinten über den Sattel
			var steht := rig.to_skel(auf * Vector3(gx, hoch, -SEITE + 0.10))
			var ueber := rig.to_skel(xf * Vector3(sat.x - 0.34, sat.y + 0.20, -0.12))
			var tr := smoothstep(0.12, 0.72, k)
			at = steht.lerp(ueber, tr).lerp(ueber.lerp(pedal, tr), tr)
			pole = becken + Vector3(-0.50, 0.10, -0.25).lerp(Vector3(sx * 0.14, 0.25, 1.0), smoothstep(0.45, 0.8, k))
		rig.leg(side, at, pole)
		g._flat_foot(side, sx * 0.06)
	_hand(g, "l", hl)
	_hand(g, "r", hr)
	rig.look_at(rig.to_skel(xf * Vector3(6.0, 1.35, 0.0)), 0.9)
	rig.blend_from(from, 1.0 - smoothstep(0.0, 0.2, k))


## Hand an den Griff (Welt); reicht der Arm nicht, so weit er kommt.
func _hand(g: BeachGuest, side: String, welt: Vector3) -> void:
	var rig := g.rig
	var at := rig.to_skel(welt)
	var sh := rig.global_pose("upperarm_" + side).origin
	if sh.distance_to(at) > (g._a + HAND) * 0.99:
		at = sh + (at - sh).normalized() * (g._a + HAND) * 0.99
	rig.grip(side, at, Vector3(-1.0 if side == "l" else 1.0, 0.0, 0.0), g._elbow(side))


## Oberkörper um diese Achse neigen (je Schritt um rad), bis beide Griffe (Welt) in Reichweite sind.
func _beuge(g: BeachGuest, hl: Vector3, hr: Vector3, achse: Vector3, schritt: float, oft: int) -> void:
	var rig := g.rig
	for _n in oft:
		var weit := maxf(rig.global_pose("upperarm_l").origin.distance_to(rig.to_skel(hl)), rig.global_pose("upperarm_r").origin.distance_to(rig.to_skel(hr)))
		var fehlt := weit - (g._a + HAND) * 0.97
		if fehlt <= 0.0:
			return
		rig.bend_spine(Quaternion(achse, schritt * clampf(fehlt / 0.04, 0.3, 1.0)))
