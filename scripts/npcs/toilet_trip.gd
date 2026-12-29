class_name ToiletTrip
extends RefCounted
## Runde eines Boarders (BeachGuests, "runde": true): sitzt in der T1-Hütte auf der Bank, geht hinter dem Strand entlang zur vorderen
## Komposttoilette (BeachDoors), Tür auf, hinein, Tür zu, setzt sich (SITZT), Tür auf, hinaus, Tür zu und zurück auf die Bank.
## Draußen läuft er mit BeachGuests._go (weicht aus), in Hütte und Toilette auf festen Punkten (_to). Nach einem Umbau von T1 oder den
## Pipi-Boxen mit --strand-wege prüfen (HUETTE, ZUR_SPUR). Test: --runde (steht gleich vor der Toilette, sitzt nur kurz), --runde=zurueck (kurz vor T1), Log RUNDE.

const T1_SIT := Vector2(32.70, -3.60)            # Platz auf der Bank an der Landseite, Blick zum See
const HUETTE := [Vector2(31.75, -4.45), Vector2(30.94, -4.49), Vector2(29.85, -3.65)]      # Bank -> durch die Tür -> Sand
## Von der Hütte rechts an den Picknicktischen vorbei zur Autospur
const ZUR_SPUR := [Vector2(30.6, -2.8), Vector2(30.75, -1.6), Vector2(30.4, 1.0), Vector2(29.8, 3.5), Vector2(28.95, 5.5)]
## Der Autospur nach (Nutzervorgabe): ungefähre Stellen, hin() legt jede genau auf die nächste Autospur aus dem Blender-Master.
const SPUR := [Vector2(28.06, 7.19), Vector2(26.73, 8.69), Vector2(25.49, 10.27), Vector2(24.38, 11.94), Vector2(23.3, 13.62), Vector2(22.55, 15.48),
	Vector2(22.4, 17.46), Vector2(22.92, 19.4), Vector2(23.0, 21.0), Vector2(22.05, 23.0), Vector2(21.95, 24.8), Vector2(21.85, 26.0), Vector2(21.45, 27.15), Vector2(20.72, 29.02),
	Vector2(20.35, 31.6), Vector2(19.8, 33.27), Vector2(19.5, 36.2), Vector2(18.24, 37.6), Vector2(17.12, 39.27), Vector2(16.11, 41.01), Vector2(15.19, 42.8),
	Vector2(14.27, 44.59), Vector2(13.37, 46.39), Vector2(12.48, 48.19), Vector2(11.62, 50.01), Vector2(10.77, 51.83), Vector2(9.92, 53.66)]
## Hier einen halben Meter neben der Spur zum See hin: Cliff und Flippy stehen darauf
const NEBEN := [Vector2(22.05, 23.0), Vector2(21.95, 24.8)]
const VON_SPUR := [Vector2(9.75, 55.3)]
const SPUR_DATEI := "res://assets/geo/strand_spuren.json"
const WC_X := 2.65                               # linke Ecke der Toilette (BeachDoors.WC[0])
const SITZT := 60.0                              # s auf der Toilette (Nutzervorgabe)
const T1_WARTET := Vector2(45, 70)               # s auf der Bank
const GRIFF := Vector3(-0.655, 1.08, 0.02)       # Türgriff ab der Türachse

var _b: BeachGuests
var _s: Dictionary
var _g: BeachGuest
var _doors: BeachDoors
var _door: Dictionary
var _todo: Array = []
var _t := 0.0                                    # s im laufenden Schritt
var _dauer := -1.0
var _seat := {}
var _own: Array[RID] = []
var _test := false


static var _hin: Array = []


static var _spuren: Array = []
static var _gelesen := false


## Linien der Spuren im Sand aus dem Blender-Master ({art, p = [x, z, x, z, …]}); die Datei ist groß, darum nur einmal gelesen
## (auch GuestPaths nimmt sie von hier).
static func spuren() -> Array:
	if not _gelesen:
		_gelesen = true
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SPUR_DATEI))
		if data is Dictionary:
			_spuren = (data as Dictionary).get("lines", [])
	return _spuren


## Laufweg T1 -> Toilette.
static func hin() -> Array:
	if not _hin.is_empty():
		return _hin
	var lines := spuren()
	_hin = ZUR_SPUR.duplicate()
	for a: Vector2 in SPUR:
		var best := a
		var far := 0.0 if a in NEBEN else 1.5
		for l: Dictionary in lines:
			if l["art"] != "auto":
				continue
			var p: Array = l["p"]
			for i in range(0, p.size() - 1, 2):
				var q := Vector2(p[i], p[i + 1])
				if q.distance_to(a) < far:
					far = q.distance_to(a)
					best = q
		_hin.append(best)
	_hin.append_array(VON_SPUR)
	return _hin


func _init(guests: BeachGuests, s: Dictionary) -> void:
	_b = guests
	_s = s
	_g = s["g"]


## Gleich beim Aufstellen: sitzt auf der Bank (im Test: steht vor der Toilette).
func start() -> bool:
	_doors = _b.walk._doors
	var bank := _find(T1_SIT)
	if _doors == null or _doors.doors.is_empty() or bank.is_empty():
		push_error("Runde zur Toilette: Bank oder Tür nicht gefunden")
		return false
	_door = _doors.doors[0]
	_own = _b._own_bodies(_g)
	var args := OS.get_cmdline_user_args()
	_test = "--runde" in args
	if _test:
		var p := _wc(0.1, -1.6)
		_g.position = Vector3(p.x, _floor(p, _door["at"].y), p.y)
		_plan_wc()
	elif "--runde=zurueck" in args:
		_g.position = Vector3(hin()[6].x, _b._ground(hin()[6].x, hin()[6].y), hin()[6].y)
		_plan_back(6)
	else:
		_sit_t1(bank, randf_range(5.0, T1_WARTET.y))
	return true


func _sit_t1(bank: Dictionary, wait: float) -> void:
	_seat = bank
	_g.sitzt(bank)
	_todo = [["sitzen", wait]]
	_plan_t1()


## Das Wetter hat ihn weggeschickt: Tür zu, und wenn er wiederkommt, sitzt er in T1.
func hidden() -> void:
	if _g.griff_w == 0.0 and _g.move == null and _todo[0][0] == "sitzen" and not _seat.has("wc"):
		return
	if _door["open"]:
		_doors.toggle(_door, true)
	_g.griff_w = 0.0
	_g.move = null
	_t = 0.0
	_dauer = -1.0
	_sit_t1(_find(T1_SIT), T1_WARTET.x)
	if _b.walk.game._quit_after > 0.0:
		print("RUNDE ausgeblendet, sitzt in T1 bei %s, Tür %s" % [_g.global_position.snappedf(0.01), "offen" if _door["open"] else "zu"])


## Platz aus der Liste der Sitze (BeachActions), der at am nächsten ist.
func _find(at: Vector2) -> Dictionary:
	var best := {}
	var far := 0.6
	for s in _b.walk.acts._seats:
		var p: Vector3 = s["pos"]
		if Vector2(p.x, p.z).distance_to(at) < far:
			far = Vector2(p.x, p.z).distance_to(at)
			best = s
	return best


## Stelle an der Toilette (Koordinaten des Bauskripts ab ihrer linken Ecke: x rechts, y hinein).
func _wc(x: float, y: float) -> Vector2:
	var p := _doors.at(WC_X + x, y, 0.0)
	return Vector2(p.x, p.z)


## Ablauf ab dem Aufstehen in T1 bis vor die Toilette.
func _plan_t1() -> void:
	_todo.append(["auf"])
	for p: Vector2 in HUETTE:
		_todo.append(["geh", p])
	_todo.append(["weg", hin()])
	_plan_wc()


func _plan_wc() -> void:
	var into := _wc(0.44, 1.0) - _wc(0.44, 0.0)
	var yaw := atan2(into.x, into.y)              # Blick zur Tür
	_todo.append_array([
		["frei"], ["geh", _wc(-0.02, -0.75)], ["geh", _wc(-0.02, -0.52)], ["dreh", yaw + 0.0], ["tuer", true],
		["geh", _wc(0.38, -0.72)], ["geh", _wc(0.46, -0.30)], ["geh", _wc(0.56, 0.42)], ["dreh", yaw + PI], ["tuer", false],
		["setz", _doors.seats()[0].merged({"wc": true})], ["sitzen", 6.0 if _test else SITZT], ["auf"], ["tuer", true],
		["geh", _wc(0.46, -0.30)], ["geh", _wc(0.40, -0.95)], ["geh", _wc(0.20, -0.84)], ["dreh", yaw - 0.35], ["tuer", false]])
	_plan_back(hin().size())


## Zurück über die ersten n Punkte von hin() in die Hütte.
func _plan_back(n: int) -> void:
	var back := hin().slice(0, n)
	back.reverse()
	_todo.append(["weg", back])
	for i in range(HUETTE.size() - 1, -1, -1):
		_todo.append(["geh", HUETTE[i]])
	_todo.append(["bank"])


## Steht er frei draußen? Sonst kein Hindrehen zum Fistbump.
func unterwegs() -> bool:
	return not _todo.is_empty() and _todo[0][0] == "weg"


func step(delta: float, me: Vector3) -> void:
	_t += delta
	_g.turn = 0.0
	_g.beschaeftigt = _todo[0][0] not in ["weg", "sitzen"] or (_todo[0][0] == "sitzen" and _seat.has("wc"))
	var a: Array = _todo[0]
	match a[0]:
		"sitzen":
			if _t >= a[1]:
				_next()
		"auf":
			if _g.move == null:
				_g.steht_auf()
			elif _g.bewegt(delta):
				_seat = {}
				_next()
		"setz":
			if _g.move == null:
				_seat = a[1]
				_g.setzt_sich(_seat)
			elif _g.bewegt(delta):
				_next()
		"bank":                                    # sitzt dort jemand (der Spieler), nimmt er den nächsten Platz
			for d: Vector2 in [Vector2.ZERO, Vector2(1.08, -0.78), Vector2(2.17, -1.57)]:
				var s := _find(T1_SIT + d)
				if s.is_empty() or (s["pos"] as Vector3).distance_to(me) < 0.6:
					continue
				var p: Vector3 = s["pos"] + BeachActions._dir(s) * 0.42
				_next()
				_todo = [["geh", Vector2(p.x, p.z)], ["dreh", s["yaw"]], ["setz", s], ["sitzen", randf_range(T1_WARTET.x, T1_WARTET.y)]]
				_plan_t1()
				break
		"frei":                                    # die Toilette ist besetzt: davor warten
			var p := _doors._xf.affine_inverse() * me
			var there := p.x > WC_X - 0.1 and p.x < WC_X + 1.2 and p.z < 0.9 and p.z > -1.3
			_g.speed = move_toward(_g.speed, 0.0, delta * 3.0)
			if not there:
				_next()
		"weg":
			if _dauer < 0.0:
				_s["d"]["way"] = a[1]
				_s["next"] = 0
				_s["wait"] = 0.0
				_dauer = 0.0
			var was := int(_s["next"])
			_b._go(_s, delta, me)
			if was > 0 and int(_s["next"]) == 0:
				_next()
		"geh":
			if _to(a[1], delta, me):
				_next()
		"dreh":
			_b._turn_to(_g, a[1], delta)
			if absf(angle_difference(_g.rotation.y, a[1])) < 0.06 and _g.speed < 0.05:
				_next()
		"tuer":
			_use_door(a[1], delta)


func _next() -> void:
	if _b.walk.game._quit_after > 0.0:
		print("RUNDE t=%.1f %s fertig nach %.1f s bei %s Tür %s" % [_b.walk.game._elapsed, str(_todo[0]).left(40), _t, _g.global_position.snappedf(0.01), "offen" if _door["open"] else "zu"])
	_todo.pop_front()
	_t = 0.0
	_dauer = -1.0


## Hand an den Griff, dann geht die Tür; die Hand bleibt daran, solange er hinkommt (BeachGuest._greift).
func _use_door(open: bool, delta: float) -> void:
	_g.speed = move_toward(_g.speed, 0.0, delta * 3.0)
	var leaf: Dictionary = _door["leaves"][0]
	var node: Node3D = leaf["node"]
	_g.griff = node.global_transform * GRIFF
	var done: bool = _door["open"] == open and _door["k"] == (1.0 if open else 0.0)
	if done:
		_g.griff_w = move_toward(_g.griff_w, 0.0, delta / 0.35)
		if _g.griff_w <= 0.0:
			_next()
		return
	_g.griff_w = move_toward(_g.griff_w, 1.0, delta / 0.45)
	if _door["open"] != open and _g.griff_w >= 1.0:
		_doors.toggle(_door, true)


## Gerade und genau zu einer Stelle (enge Räume); steht der Spieler davor, wartet er.
func _to(p: Vector2, delta: float, me: Vector3) -> bool:
	var here := Vector2(_g.position.x, _g.position.z)
	var to := p - here
	if to.length() < 0.03:
		return true
	var yaw := atan2(to.x, to.y)
	var off := absf(angle_difference(_g.rotation.y, yaw))
	var you := Vector2(me.x, me.z) - here
	var want := 0.9 if _todo.size() > 1 and _todo[1][0] in ["geh", "weg"] and to.length() > 0.3 else 0.6
	if you.length() < 0.8 and you.normalized().dot(to.normalized()) > 0.3 and absf(me.y - _g.position.y) < 1.0:
		want = 0.0
	if off > 0.9:                                  # erst auf der Stelle umdrehen
		_b._turn_to(_g, yaw, delta)
		return false
	_g.speed = move_toward(_g.speed, want, delta * 2.5)
	_g.rotation.y = lerp_angle(_g.rotation.y, yaw, 1.0 - exp(-7.0 * delta))
	var go := minf(_g.speed * delta, to.length())
	here += to.normalized() * go
	_g.position = Vector3(here.x, lerpf(_g.position.y, _floor(here, _g.position.y), 1.0 - exp(-14.0 * delta)), here.y)
	_g.add_way(go)
	return false


## Boden unter einer Stelle, auch auf Dielen unter einem Dach.
func _floor(p: Vector2, y: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, y + 0.6, p.y), Vector3(p.x, y - 1.2, p.y), BeachWalk.LAYER, _own)
	var hit := _b.get_world_3d().direct_space_state.intersect_ray(q)
	return y if hit.is_empty() else (hit["position"] as Vector3).y
