class_name GuestFlow
extends RefCounted
## Kommen und Gehen eines Badegasts nach dem Wetter (BeachGuests legt je Gast einen an). Statt zu verschwinden, steht er auf, geht
## (Regen: zügig, Gewitter: rennt) zum blauen Tor am Zugang und kommt bei besserem Wetter von dort zurück an seinen Platz.
## Boarder stellen sich im Gewitter unter ein Dach (BeachGuests.DAECHER).
##
## Kein fester Ablauf, der vor- oder zurückgespielt wird: das Wetter gibt nur das Soll vor (soll: platz / weg / schutz, eile 0..2),
## der Zustand besteht aus Tatsachen (ist, wo er steht, was er trägt), und _weiter() plant daraus den nächsten Schritt. Ändert sich das
## Soll, gilt das an jeder Stelle: wer geht, dreht um; wer gerade aufsteht, setzt sich wieder; wer fort ist, kommt vom Tor herein.
## Nur die kleinen Bewegungen (Aufstehen, Hinsetzen, Bücken) laufen bei einem Abbruch dieselbe Bahn zurück.
## dinge = was er mitnimmt und wieder hinlegt (bisher: das Baby auf dem Arm).
## Test: --wetter-folge=S:ID;S:ID…, Log GÄSTE (BeachGuests._report).

enum {DAHEIM, AUF, NIEDER, GEHT, HOCKT, FORT, SCHUTZ}
const NAMEN := ["daheim", "auf", "nieder", "geht", "hockt", "fort", "schutz"]
const BLEIBT := ["brett", "helm", "schieben"]        # das behält er auch im Gehen in der Hand
const AUSGANG := Vector2(92.0, -32.0)                # hinter dem blauen Tor
const SICHT := Vector2(63.0, -24.5)                  # am Zugang hinter der Biegung: sieht ihn dort niemand, ist er weg bzw. kommt er von hier
const ARTEN := {"stuhl": "stuhl", "boden": "boden", "kniet": "kniet", "ruecken": "liegt", "bauch": "bauch"}      # Haltung -> SitMotion.kind
## Wo er nach dem Aufstehen steht (Raum des Platzes), der Reihe nach probiert
const STAND := {"stuhl": [Vector3(0.0, 0.0, 0.40), Vector3(0.52, 0.0, 0.20), Vector3(-0.52, 0.0, 0.20)], "bank": [Vector3(0.0, 0.0, -0.44)],
	"liegt": [Vector3(0.0, 0.0, 0.42)], "boden": [Vector3(0.0, 0.0, 0.36)], "bauch": [Vector3(0.0, 0.0, -0.34)], "kniet": [Vector3(0.0, 0.0, 0.06)]}

static var TEMPO: Array[float] = [1.25, 1.85, 3.7]                # m/s: gemütlich, zügig, Flucht
static var WARTEN: Array[float] = [12.0, 4.5, 1.6]                # s: so lange dauert es höchstens, bis er reagiert
static var KOMMEN := 14.0                            # s: über diese Zeit verteilt kommen sie wieder herein
static var SCHNELL := 1.0                            # Gehtempo aller Gäste (Faktor)
static var ZOEGERN := 1.0                            # wie lange sie brauchen, bis sie reagieren (Faktor)
static var FLINK: Array[float] = [1.0, 1.25, 1.7]                 # so viel schneller steht er auf, wenn es eilt

var ist := DAHEIM
var soll := "platz"
var eile := 0
var dinge: Array[Dictionary] = []    # {art, s (Gast) / node, heim: Transform3D, hat}
var dach := Vector2.INF              # sein Unterstand im Gewitter (Boarder)
var ohne_weg := false                # kein Weg gefunden: er wechselt wie früher einfach
var _b: BeachGuests
var _s: Dictionary
var _g: BeachGuest
var _heim: Transform3D
var _pose := "steht"
var _act := ""
var _ding: Variant
var _art := ""                       # SitMotion.kind, "" = steht oder läuft
var _yaw := 0.0
var _auf := Basis.IDENTITY           # aufrecht am Platz (der Platz selbst ist am Hang geneigt: _schraeg)
var _schraeg := Basis.IDENTITY
var _stand := Vector3.INF            # hier steht er neben seinem Platz (Welt)
var _tempo := 1.0                    # eigenes Tempo
var _lauf := 3.7                     # schneller rennt er nicht
var _warte := 0.0
var _route: Array[Vector2] = []
var _i := 0
var _dann := ""                      # am Ende des Wegs: nieder / fort / schutz / hock
var _plan := false                   # wartet auf einen Weg
var _dir := 1.0
var _t := 0.0
var _k := 0.0                        # Bücken 0..1
var _hock: Dictionary = {}           # dieses Ding hebt er auf bzw. legt er hin
var _getan := false
var _takt := randi() % 3              # verteilt die teuren Abfragen der Laufenden auf verschiedene Bilder
var _weg := Vector2.ZERO             # Ausweichen vor den anderen (gemerkt)
var _hoch := INF                     # Boden unter ihm (gemerkt)


func _init(guests: BeachGuests, s: Dictionary) -> void:
	_b = guests
	_s = s
	_g = s["g"]
	var d: Dictionary = s["d"]
	_heim = _g.transform
	_pose = d.get("pose", "steht")
	_act = d.get("act", "")
	_ding = d.get("ding", null)
	_art = ARTEN.get(_pose, "")
	if _art == "stuhl" and d.has("auf") and d["auf"][0] == "picknicktisch":
		_art = "bank"
	var f := _heim.basis.z
	_yaw = atan2(f.x, f.z)
	_auf = Basis(Vector3.UP, _yaw)
	_schraeg = _heim.basis.orthonormalized()
	var who := str(d["who"])
	_tempo = randf_range(0.92, 1.08) * ({"oma": 0.8, "opa": 0.8, "kind_f": 0.85, "kind_m": 0.85, "kleinkind": 0.6} as Dictionary).get(who, 1.0)
	_lauf = ({"oma": 2.3, "opa": 2.4, "kleinkind": 1.9, "kind_f": 3.0, "kind_m": 3.0} as Dictionary).get(who, randf_range(3.4, 4.0))
	if d.get("wagen", false):
		_lauf = 2.4


## Gleich beim Aufstellen: so, wie es zum Wetter passt, ohne Ablauf.
func start(wie: String, e: int) -> void:
	if wie == "schutz" and dach == Vector2.INF:
		wie = "weg"
	soll = wie
	eile = e
	_route = []
	_plan = false
	_g.hocke = 0.0
	match wie:
		"platz":
			_b._sichtbar(_g, true)
			for ding: Dictionary in dinge:
				ding["hat"] = false
				_ablegen(ding)
			_daheim()
			_warte = 0.0
		"schutz" when dach != Vector2.INF:
			_steht_bei(dach)
			_g.rotation.y = _zum_see(dach)
			ist = SCHUTZ
		_:
			_fort()


## Ein Kind, das er auf den Arm nimmt, wenn er geht (BeachGuests): s = dessen Eintrag.
func nimmt_kind(s: Dictionary) -> void:
	var k: BeachGuest = s["g"]
	var pose := {}
	for key: String in ["pose", "seat", "lean", "feet", "boden"]:
		if k.d.has(key):
			pose[key] = k.d[key]
	dinge.append({"art": "kind", "s": s, "heim": k.transform, "pose": pose, "hat": ist == FORT})
	if ist == FORT:
		_b._sichtbar(k, false)


## Das Wetter will ihn woanders haben.
func ziel(wie: String, e: int) -> void:
	eile = e
	if wie == "schutz" and dach == Vector2.INF:
		wie = "weg"
	if wie == soll:
		return
	soll = wie
	if ohne_weg:
		start(wie, e)
		return
	match ist:
		DAHEIM:
			_warte = randf_range(0.2, WARTEN[e]) * ZOEGERN
		FORT:
			_warte = randf_range(0.0, KOMMEN * (0.4 if e > 0 else 1.0))
		SCHUTZ:
			_warte = randf_range(0.4, 3.5)
		GEHT:
			_plan = true


## Liegen seine Sachen noch an seinem Platz? (Handtuch, Schirm, Kühlbox …)
func lager() -> bool:
	return ist == DAHEIM or ist == AUF or ist == NIEDER


## Braucht er gerade einen eigenen Schritt? Sonst macht BeachGuests wie immer weiter (Runde laufen, Ball spielen).
func aktiv() -> bool:
	return ist != DAHEIM or soll != "platz"


func step(delta: float, me: Vector3) -> void:
	_g.beschaeftigt = ist != DAHEIM and ist != SCHUTZ
	match ist:
		DAHEIM:
			_warte -= delta
			if soll != "platz" and _warte <= 0.0 and _b.paths_ready():
				_los()
		AUF:
			_auf_nieder(delta, true)
		NIEDER:
			_auf_nieder(delta, false)
		GEHT:
			_gehen(delta, me)
		HOCKT:
			_hocken(delta)
		FORT:
			_warte -= delta
			if soll != "weg" and _warte <= 0.0 and _b.paths_ready():
				_kommt()
		SCHUTZ:
			_g.speed = move_toward(_g.speed, 0.0, delta * 5.0)
			if FistBump.held(_g):
				_b._turn_to(_g, FistBump.yaw_to_me(_g), delta)
			else:
				_b._turn_to(_g, _zum_see(dach), delta)
			_warte -= delta
			if soll != "schutz" and _warte <= 0.0 and _b.paths_ready():
				_weiter()
	_tragen()


# ---------------------------------------------------------------- Schritte

## Bricht vom Platz auf.
func _los() -> void:
	if not _g.d.get("act", "") in BLEIBT:
		_g._switch("", null)
	if _stand == Vector3.INF:
		_stand = _find_stand()
	if _art != "":
		ist = AUF
		_t = 0.35                                    # erst legt er weg, was er in der Hand hat
	else:
		_weiter()


func _auf_nieder(delta: float, auf: bool) -> void:
	if _g.move == null:
		_t -= delta
		if _t > 0.0:
			if auf and soll == "platz":              # hat es sich anders überlegt, bevor er sich rührt
				_daheim()
			return
		if auf:
			_g.erhebt_sich(_art, _auf.inverse() * (_stand - _heim.origin))
		else:
			_g.laesst_sich_nieder(_art, _heim, {"pose": _pose}, _auf.inverse() * (_g.position - _heim.origin))
	_dir = 1.0 if (soll != "platz") == auf else -1.0
	var k := _g.weit()
	_g.basis = _schraeg.slerp(_auf, smoothstep(0.1, 0.9, k if auf else 1.0 - k))     # am Hang: vom geneigten Platz in den aufrechten Stand
	if not _g.bewegt(delta * FLINK[eile], _dir):
		return
	if auf == (_dir > 0.0):                          # steht
		_g.basis = Basis(Vector3.UP, _yaw)
		_weiter()
	else:
		_daheim()


## Wieder am Platz wie am Anfang.
func _daheim() -> void:
	ist = DAHEIM
	_warte = randf_range(0.2, WARTEN[eile])
	_g.move = null
	_g.speed = 0.0
	_g.turn = 0.0
	_g.beschaeftigt = false
	var d := _g.d
	if d.has("way"):                                 # läuft seine Runde ab dem nächsten Punkt weiter
		d["pose"] = "geht"
		_s["wait"] = 0.0
		return
	_g.transform = _heim
	d["pose"] = _pose
	_g._fig.position.y = _g._sole if _art == "" else 0.0
	if d.get("act", "") != _act or d.get("ding", null) != _ding:
		_g._switch(_act, _ding)


## Steht irgendwo: was ist als Nächstes zu tun?
func _weiter() -> void:
	ist = GEHT
	_plan = false
	_g.d["pose"] = "geht"
	_g._fig.position.y = _g._sole
	if not _b.paths_ready():
		_plan = true
		return
	var heim := soll == "platz"
	for ding: Dictionary in dinge:                   # erst die Sachen: aufheben bzw. hinlegen
		if ding["hat"] == heim:
			var at: Vector3 = (ding["heim"] as Transform3D).origin
			var by := Vector2(at.x, at.z) + (Vector2(_g.position.x - at.x, _g.position.z - at.z).normalized() if not heim else Vector2(sin(_yaw), cos(_yaw))) * 0.55
			_hock = ding
			_nach(by, "hock")
			return
	if heim:
		var d := _g.d
		if d.has("way"):
			var way: Array = d["way"]
			var best := 0
			for i in way.size():
				if (way[i] as Vector2).distance_to(_pos()) < (way[best] as Vector2).distance_to(_pos()):
					best = i
			_s["next"] = (best + 1) % way.size()
			_nach(way[best], "nieder")
		else:
			if _stand == Vector3.INF:
				_stand = _find_stand()
			_nach(Vector2(_stand.x, _stand.z), "nieder")
	elif soll == "schutz":
		_nach(dach, "schutz")
	else:
		_nach(AUSGANG, "fort")


func _nach(p: Vector2, dann: String) -> void:
	_dann = dann
	_hoch = INF
	_i = 0
	if _pos().distance_to(p) < 1.6:                  # die paar Schritte im eigenen Lager gerade hin
		_route.assign([_pos(), p])
	else:
		_route = _b.paths.route(_pos(), p)
	if _route.is_empty():                            # kein Weg: wie früher einfach wechseln
		ohne_weg = true
		print("GAST ohne Weg: %s von %s nach %s" % [_g.d["who"], _pos().snappedf(0.1), p.snappedf(0.1)])
		start(soll, eile)


func _gehen(delta: float, me: Vector3) -> void:
	if _plan:
		_weiter()
		if ist != GEHT or _plan:
			return
	if _dann == "fort" and _g.position.x > SICHT.x and not _b.sieht(_g.position):
		_fort()
		return
	if not _walk(delta, me):
		return
	match _dann:
		"fort":
			_fort()
		"schutz":
			ist = SCHUTZ
			_warte = 0.0
		"hock":
			ist = HOCKT
			_k = 0.0
			_getan = false
		"nieder":
			var yaw := _yaw
			if _g.d.has("way"):
				_daheim()
				return
			_b._turn_to(_g, yaw, delta)
			if absf(angle_difference(_g.rotation.y, yaw)) > 0.08 or _g.speed > 0.05:
				return
			if _art == "":
				_daheim()
			else:
				ist = NIEDER
				_t = 0.0


## Bückt sich zu einem Ding: unten wechselt es die Hand bzw. den Platz. Vorher abgebrochen, richtet er sich einfach wieder auf.
func _hocken(delta: float) -> void:
	var heim := soll == "platz"
	_g.speed = move_toward(_g.speed, 0.0, delta * 6.0)
	var at: Vector3 = (_hock["heim"] as Transform3D).origin
	_b._turn_to(_g, atan2(at.x - _g.position.x, at.z - _g.position.z), delta)
	var will: bool = _hock["hat"] == heim           # ist noch etwas zu tun?
	_k = clampf(_k + (1.0 if will or _getan else -1.0) * delta * FLINK[eile] / 1.7, 0.0, 1.0)
	_g.hocke = sin(PI * _k)
	_g.hocke_ziel = at + Vector3(0.0, 0.25, 0.0)
	if will and not _getan and _k >= 0.5:
		_getan = true
		_hock["hat"] = not heim
		if heim:
			_ablegen(_hock)
	if _k >= 1.0 or _k <= 0.0:
		_g.hocke = 0.0
		_weiter()


func _ablegen(ding: Dictionary) -> void:
	if ding["art"] == "kind":
		var k: BeachGuest = (ding["s"] as Dictionary)["g"]
		k.transform = ding["heim"]
		k.d.merge(ding["pose"], true)
		k.lange_her()


## Was er trägt, geht mit.
func _tragen() -> void:
	var arm := false
	for ding: Dictionary in dinge:
		if ding["art"] != "kind":
			continue
		var k: BeachGuest = (ding["s"] as Dictionary)["g"]
		if not ding["hat"] or not _g.visible:
			continue
		arm = true
		k.d.merge({"pose": "stuhl", "seat": 0.03, "lean": 0.30, "feet": 0.20, "boden": 0.0}, true)
		var xf := _g.transform * Transform3D(Basis(Vector3.UP, -0.55), Vector3(0.17, 0.80 * _g._u * _g._s + _g._fig.position.y, 0.15))
		if ist == HOCKT and is_same(_hock, ding):           # beim Bücken geht es mit hinunter bis auf seinen Platz
			xf = xf.interpolate_with(ding["heim"], smoothstep(0.0, 1.0, _g.hocke))
		k.transform = xf
	_g.traegt = arm


func _fort() -> void:
	ist = FORT
	_warte = 0.0
	_g.speed = 0.0
	_g.move = null
	_g.hocke = 0.0
	_g.traegt = false
	_b._sichtbar(_g, false)
	for ding: Dictionary in dinge:
		ding["hat"] = true
		if ding["art"] == "kind":
			_b._sichtbar((ding["s"] as Dictionary)["g"], false)


## Kommt wieder: dort, wo ihn niemand auftauchen sieht.
func _kommt() -> void:
	var at := SICHT
	if _b.sieht(Vector3(at.x, _b._ground(at.x, at.y) + 1.0, at.y)):
		at = AUSGANG
	_steht_bei(at + Vector2(randf_range(-0.6, 0.6), randf_range(-0.6, 0.6)))
	_g.rotation.y = atan2(-1.0, 0.3)
	_g.lange_her()
	if not _g.d.get("act", "") in BLEIBT:
		_g._switch("", null)
	_weiter()


func _steht_bei(p: Vector2) -> void:
	_g.move = null
	_g.d["pose"] = "geht"
	_g._fig.position.y = _g._sole
	_g.basis = Basis(Vector3.UP, _g.rotation.y)
	_g.position = Vector3(p.x, _b._ground(p.x, p.y), p.y)
	_g.speed = 0.0
	_b._sichtbar(_g, true)
	for ding: Dictionary in dinge:
		if ding["art"] == "kind":
			_b._sichtbar((ding["s"] as Dictionary)["g"], true)


func _pos() -> Vector2:
	return Vector2(_g.position.x, _g.position.z)


static func _zum_see(p: Vector2) -> float:
	return atan2(BeachGuests.LAKE.x - p.x, BeachGuests.LAKE.z - p.y)


func _v() -> float:
	return minf(TEMPO[eile] * _tempo, _lauf) * SCHNELL


## Ein Stück den Weg entlang, um den Spieler und andere herum; true = angekommen.
func _walk(delta: float, me: Vector3) -> bool:
	var here := _pos()
	while _i < _route.size() - 1 and here.distance_to(_route[_i]) < 0.5:
		_i += 1
	var goal: Vector2 = _route[_i]
	var last := _i == _route.size() - 1
	var to := goal - here
	var v := _v()
	_g.turn = 0.0
	if last and to.length() < 0.06:
		_g.speed = move_toward(_g.speed, 0.0, delta * 6.0)
		return true
	if last and to.length() < 0.6:                   # die letzten Schritte genau hin
		_g.speed = move_toward(_g.speed, clampf(to.length() * 2.2, 0.25, v), delta * 4.0)
		_g.rotation.y = lerp_angle(_g.rotation.y, atan2(to.x, to.y), 1.0 - exp(-6.0 * delta))
		_setze(here.move_toward(goal, _g.speed * delta), here, delta)
		return false
	var dir := to.normalized()
	var push := Vector2.ZERO
	var you := Vector2(me.x, me.z) - here
	var nah := you.length() < 1.1 and absf(me.y - _g.position.y) < 1.2
	if nah:                                          # um den Spieler herum, auf der Seite, auf der er schon ist
		var side := signf(you.cross(dir))
		push += dir.rotated((1.0 if side == 0.0 else side) * PI * 0.5) * (1.1 - you.length()) * 2.2 - you.normalized() * 0.4
	_takt += 1
	if _takt % 3 == 0:                               # die anderen nur in jedem dritten Bild: 40 Gäste gegen 40 Gäste kostet sonst Millisekunden
		_weg = Vector2.ZERO
		for o: Dictionary in _b._all:
			var og: BeachGuest = o["g"]
			var gx := here.x - og.position.x
			var gz := here.y - og.position.z
			if absf(gx) > 0.8 or absf(gz) > 0.8 or og == _g or not og.visible:
				continue
			var f: GuestFlow = o.get("flow")
			var r := 0.6 if f != null and f.ist == GEHT else 0.8
			var l := sqrt(gx * gx + gz * gz)
			if l < r and l > 0.01 and not _eigen(o):
				_weg += Vector2(gx, gz) / l * (r - l) / r
	push += _weg
	if push != Vector2.ZERO:
		dir = (dir + push * 1.3).normalized()
	var yaw := atan2(dir.x, dir.y)
	var off := absf(angle_difference(_g.rotation.y, yaw))
	if off > 1.7 and _g.speed < 0.5:                 # erst auf der Stelle umdrehen
		_b._turn_to(_g, yaw, delta)
		return false
	_g.speed = move_toward(_g.speed, v * (1.0 - 0.75 * smoothstep(0.5, 1.7, off)), delta * (5.0 if eile == 2 else 2.5))
	_g.rotation.y = lerp_angle(_g.rotation.y, yaw, 1.0 - exp(-(6.0 if eile == 2 else 4.0) * delta))
	var p := here + Vector2(sin(_g.rotation.y), cos(_g.rotation.y)) * _g.speed * delta
	if push != Vector2.ZERO and not _b.paths.frei(p) and _b.paths.frei(here):                 # nicht in etwas Festes geschoben
		p = here + to.normalized() * _g.speed * delta
	if nah and p.distance_to(here + you) < 0.45:     # nicht in den Spieler hinein
		return false
	_setze(p, here, delta)
	return false


func _eigen(o: Dictionary) -> bool:
	for ding: Dictionary in dinge:
		if ding["art"] == "kind" and is_same(ding["s"], o):
			return true
	return false


func _setze(p: Vector2, from: Vector2, delta: float) -> void:
	if _takt % 3 == 1 or _hoch == INF:               # die Geländehöhe ist teuer: nur in jedem dritten Bild, dazwischen gleitet er hin
		_hoch = _b._ground(p.x, p.y)
	_g.position = Vector3(p.x, lerpf(_g.position.y, _hoch, 1.0 - exp(-12.0 * delta)), p.y)
	_g.add_way(p.distance_to(from))


## Wo steht er nach dem Aufstehen? Die erste Stelle, an der ein Mensch Platz hat.
func _find_stand() -> Vector3:
	var at: Array = STAND.get(_art, [Vector3.ZERO])
	if _art == "stuhl":
		at = at.duplicate()
		at[0] = Vector3(0.0, 0.0, float(_g.d.get("feet", 0.42)) - 0.02)
	var cap := CapsuleShape3D.new()
	cap.radius = 0.15
	cap.height = 0.95
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = BeachWalk.LAYER
	q.exclude = _b._own_bodies(_g)
	var space := _b.get_world_3d().direct_space_state
	var first := Vector3.INF
	for o: Vector3 in at:
		var w := _heim.origin + _auf * o
		w.y = _b._ground(w.x, w.z)
		if first == Vector3.INF:
			first = w
		q.transform.origin = w + Vector3.UP * 1.04
		if space.intersect_shape(q, 1).is_empty():
			return w
	return first


## Sein Platz (Welt)
func heim() -> Vector3:
	return _heim.origin


## Kurz für das Protokoll
func text() -> String:
	return "%s %s->%s" % [NAMEN[ist], _g.d["who"], soll]


## Abstand zum Platz (m), wenn er daheim ist.
func daneben() -> float:
	return _g.position.distance_to(_heim.origin) if ist == DAHEIM and not _g.d.has("way") and not _g.d.has("ball") else 0.0
