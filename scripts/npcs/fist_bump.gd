class_name FistBump
extends Node
## Fistbump am Strand (nur Strand-Modus, BeachWalk baut ihn in enter() und ruft step() auf): Schnelli, Ava, Romy, Cliff, Flippy, die Boarder in
## Ausrüstung, beide Steuermänner und die wartenden Fahrer an den Stegen halten einem die Faust hin, sobald man in die Nähe kommt.
## Ist man auf Armlänge dran, erwidert die eigene Figur von selbst; danach macht dieselbe Person erst nach PAUSE Sekunden wieder mit.
## Immer nur einer gleichzeitig. Die Figuren fragen held() (stehen bleiben, zum Spieler drehen) und rufen am Ende ihrer Haltung reach() auf –
## beim Fahren gibt es keine Instanz, dann kostet das nichts.
## Mimik (FaceMimik, nur die benannten Figuren aus BeachPeople): leichtes Lächeln beim Hinhalten, volles beim Treffen; wer in PEOPLE "zwinkert": N
## hat (Schnelli), zwinkert zuerst beim zweiten, dann nach jeweils 2 bis N weiteren Fistbumps.

const PAUSE := 60.0                  # s, bis dieselbe Person wieder die Faust reicht
const RETRY := 10.0                  # s, wenn man sie hat stehen lassen
const SEE := 2.4                     # m: so nah wird die Faust hingehalten
const LOSE := 3.2                    # m: so weit weg, und sie geben auf
const WAIT := 7.0                    # s halten sie die Faust höchstens hin
const REACH := 1.36                  # m von Schulter zu Schulter: so weit reichen beide zusammen
const HIT := 0.38                    # s nach dem Erwidern treffen sich die Fäuste
const DEEP := 0.23                  # m: Treffpunkt so weit unter der Schulterhöhe (Unterarm etwa waagrecht)
const SMILE := 0.45                  # Lächeln, solange die Faust hingehalten wird (1 = voll, beim Treffen)

static var now: FistBump

var walk: BeachWalk
var count := 0                       # Test: gelungene Fistbumps
var _all: Array[Dictionary] = []     # {node, rig, side: Callable -> "l"/"r"/"" (keine Hand frei), fix: dreht sich nicht mit}
var _free := {}                      # Knoten-Id -> ab wann wieder (s)
var _t := 0.0
var _list_t := 0.0
var _who := {}
var _side := "r"
var _phase := ""                     # reicht, stoss, zurueck
var _pt := 0.0
var _hit := false
var _w := 0.0                        # Arm der anderen Figur 0..1
var _w_me := 0.0                     # eigener Arm 0..1
var _dir := Vector3.FORWARD          # von der anderen Figur zum Spieler, waagrecht
var _at := Vector3.ZERO              # Treffpunkt der Fäuste
var _offer := Vector3.ZERO
var _wink := {}                      # Name -> Fistbumps bis zum nächsten Zwinkern
var _rng := RandomNumberGenerator.new()      # eigener Zufall, damit --zufall bei den Gästen gleich bleibt


func setup(w: BeachWalk) -> void:
	walk = w
	now = self


func _exit_tree() -> void:
	if now == self:
		now = null


## Bleibt die Figur gerade für den Spieler stehen?
static func held(node: Node3D) -> bool:
	if now == null or now._phase == "" or now._who["node"] != node:
		return false
	return now._phase != "zurueck" or (now._hit and now._pause(now._who) <= 0.0)      # ohne Pause bleibt er gleich für den nächsten stehen


## Drehung zum Spieler hin (Welt-yaw), für Figuren mit held().
static func yaw_to_me(node: Node3D) -> float:
	var d := now.walk._body.global_position - node.global_position
	return atan2(d.x, d.z)


## Will die eigene Figur sich gerade zur anderen drehen? NAN = nein.
func my_yaw() -> float:
	return atan2(-_dir.x, -_dir.z) if _phase == "stoss" else NAN


## Am Ende der Haltung einer Figur: Arm mit der Faust, Schulter vor, Blick zum Spieler.
static func reach(node: Node3D, rig: HumanRig) -> void:
	if now == null or now._phase == "" or now._w <= 0.0 or now._who["node"] != node:
		return
	var k := smoothstep(0.0, 0.26, now._pt) if now._phase == "stoss" else (1.0 if now._phase == "zurueck" and now._hit else 0.0)
	var head := now.walk._body.global_position + Vector3(0.0, 1.55, 0.0)
	_arm(rig, now._side, now._offer.lerp(now._at - now._dir * now._gap(), k), now._dir, head, smoothstep(0.0, 1.0, now._w), now._nod())


## Dasselbe für die eigene Figur (ruft BeachWalk am Ende seiner Haltung auf).
func reach_me(rig: HumanRig) -> void:
	if _w_me <= 0.0:
		return
	var other: HumanRig = _who["rig"]
	var head := other.skeleton.global_transform * other.global_pose("head").origin
	_arm(rig, "r", _at + _dir * _gap(), -_dir, head, smoothstep(0.0, 1.0, _w_me), _nod())


## Halber Abstand der Fäuste: ausholen, treffen, abprallen.
func _gap() -> float:
	if _phase == "reicht":
		return 0.16
	if _phase == "zurueck":
		return 0.12
	return lerpf(0.15, 0.0, pow(smoothstep(HIT - 0.14, HIT, _pt), 1.5)) + 0.10 * smoothstep(HIT + 0.10, HIT + 0.26, _pt)


## Kurzes Nicken beim Treffen (rad)
func _nod() -> float:
	return 0.16 * smoothstep(HIT - 0.1, HIT + 0.08, _pt) * (1.0 - smoothstep(HIT + 0.1, HIT + 0.3, _pt)) if _phase == "stoss" else 0.0


## Faust nach at (Welt), Knöchel in Richtung dir; w = Anteil gegenüber der bisherigen Haltung.
static func _arm(rig: HumanRig, side: String, at: Vector3, dir: Vector3, eye: Vector3, w: float, nod: float) -> void:
	var from := rig.snapshot()
	var inv := rig.skeleton.global_basis.orthonormalized().inverse()
	var d := inv * dir
	var sx := 1.0 if side == "l" else -1.0
	# Schulter der Faust nach vorn, dazu zur anderen Figur gedreht und etwas vorgebeugt
	var chest := (rig.global_pose("spine_03").basis * rig.rest_global("spine_03").basis.inverse()).orthonormalized()
	var f := chest.z
	var off := wrapf(atan2(d.x, d.z) - atan2(f.x, f.z), -PI, PI)
	var low := rig.global_pose("upperarm_" + side).origin.y - rig.to_skel(at).y      # die andere Figur sitzt: weiter hinunterbeugen
	var lean := 0.10 + clampf((low - 0.32) * 1.7, 0.0, 0.85)
	rig.bend_spine(Quaternion(Vector3.UP, clampf(off * 0.6, -0.7, 0.7) - sx * 0.30) * Quaternion(Vector3.UP.cross(d).normalized(), lean))
	var head := rig.global_pose("head").origin
	var look := (rig.to_skel(eye) - head).normalized()
	rig.look_at(head + (look + Vector3(0.0, -nod, 0.0)) * 2.0, 1.4)
	var sh := rig.global_pose("upperarm_" + side).origin
	var out := Vector3.UP.cross(d) * sx
	rig.fist(side, rig.to_skel(at), d, Vector3.DOWN - out * 0.35, sh + out * 0.45 + Vector3(0.0, -0.17, 0.0) - d * 0.25)      # Ellenbogen leicht angehoben, nicht am Körper
	rig.blend_from(from, 1.0 - w)


# ---------------------------------------------------------------- Ablauf

## Einmal je Bild, vor den Haltungen.
func step(delta: float) -> void:
	_t += delta
	_pt += delta
	_list_t -= delta
	if _list_t <= 0.0:
		_list_t = 1.0
		_collect()
	if _phase != "" and not is_instance_valid(_who["node"]):
		_phase = ""
		_w = 0.0
		_w_me = 0.0
	match _phase:
		"":
			_find()
		"reicht":
			_w = move_toward(_w, 1.0, delta / 0.45)
			_aim()
			var gone: bool = _dist(_who) > LOSE or walk.acts.busy() or (_who["side"] as Callable).call() != _side
			if gone or _pt > WAIT:
				_end(3.0 if gone else RETRY)
			elif _w > 0.55 and walk._air <= 0.0 and _shoulders() < REACH and _in_front():
				_go("stoss")
		"stoss":
			_w = move_toward(_w, 1.0, delta / 0.45)
			_w_me = move_toward(_w_me, 1.0, delta / 0.28)
			_aim()
			if not _hit and _shoulders() > REACH + 0.3:
				_end(2.0)                                # vorher weggelaufen: zählt nicht
			elif not _hit and _pt >= HIT:
				_hit = true
				count += 1
				_free[_id(_who)] = _t + _pause(_who)
				walk.tap(1.55, -9.0, 25, 0.35)
				_smile(1.6, 1.0)
				if walk.game._quit_after > 0.0:
					print("FISTBUMP ", _name(_who), " Nr. ", count, " t=%.1f" % _t, " Schultern %.2f m" % _shoulders())
			elif _pt >= HIT + 0.32:
				_maybe_wink()
				_go("zurueck")
		"zurueck":
			_w = move_toward(_w, 0.0, delta / 0.5)
			_w_me = move_toward(_w_me, 0.0, delta / 0.45)
			if _w <= 0.0 and _w_me <= 0.0:
				_phase = ""
				_who = {}


func _go(phase: String) -> void:
	_phase = phase
	_pt = 0.0


func _end(again: float) -> void:
	_free[_id(_who)] = _t + again
	_hit = _w_me > 0.0                               # Arm geht von dort zurück, wo er ist
	_smile(0.0, SMILE * 0.6)                         # klingt aus
	_go("zurueck")


## Nur wer Gesichtsformen hat (benannte Figuren), sonst nichts.
func _smile(dauer: float, kraft: float) -> void:
	var m: FaceMimik = _who.get("mimik")
	if m:
		m.lachen(dauer, kraft)


## Nach dem Treffen: ab und zu ein Zwinkern, nie zweimal hintereinander.
func _maybe_wink() -> void:
	var every: int = _who.get("zwinkert", 0)
	var m: FaceMimik = _who.get("mimik")
	if every <= 0 or m == null:
		return
	var left: int = _wink.get(_name(_who), 2) - 1
	if left <= 0:
		left = _rng.randi_range(2, maxi(every, 2))
		m.zwinkern("l" if _rng.randf() < 0.5 else "r")
		if walk.game._quit_after > 0.0:
			print("FISTBUMP ", _name(_who), " zwinkert")
	_wink[_name(_who)] = left


## Treffpunkt: mitten zwischen den Schultern, etwas tiefer.
func _aim() -> void:
	var rig: HumanRig = _who["rig"]
	var a := rig.skeleton.global_transform * rig.global_pose("upperarm_" + _side).origin
	var b := walk._rig.skeleton.global_transform * walk._rig.global_pose("upperarm_r").origin
	var d := b - a if (_who["fix"] as bool) else walk._body.global_position - (_who["node"] as Node3D).global_position
	d.y = 0.0
	if d.length() > 0.05:
		_dir = d.normalized()
	_at = (a + b) * 0.5 + Vector3(0.0, -DEEP, 0.0)
	if _who.has("tablett") and (_who["tablett"] as Callable).call():      # am Tablett vor ihrer linken Schulter vorbei
		var weg := _dir.cross(Vector3.UP) * 0.17
		_at += weg
		a += weg * 0.5
	_offer = a + _dir * minf(0.44, maxf(d.length() * 0.5 - 0.1, 0.2)) + Vector3(0.0, -DEEP, 0.0)


func _shoulders() -> float:
	var rig: HumanRig = _who["rig"]
	return (rig.skeleton.global_transform * rig.global_pose("upperarm_" + _side).origin).distance_to(
		walk._rig.skeleton.global_transform * walk._rig.global_pose("upperarm_r").origin)


## Im Laufen nur, was nicht hinter einem liegt; im Stehen dreht sich die Figur hin.
func _in_front() -> bool:
	return walk._speed < 0.5 or absf(angle_difference(walk._fig.rotation.y, atan2(-_dir.x, -_dir.z))) < 1.5


func _dist(c: Dictionary) -> float:
	var d := walk._body.global_position - (c["node"] as Node3D).global_position
	return Vector2(d.x, d.z).length()


func _id(c: Dictionary) -> int:
	return (c["node"] as Node3D).get_instance_id()


## s bis zum nächsten Mal
func _pause(c: Dictionary) -> float:
	return c.get("pause", PAUSE)


func _name(c: Dictionary) -> String:
	return c["name"]


func _find() -> void:
	if walk._air > 0.0 or walk.acts.busy():
		return
	var best := SEE * 2.0
	var pick := {}
	for c in _all:
		var n: Variant = c["node"]
		if not is_instance_valid(n) or not (n as Node3D).is_visible_in_tree() or float(_free.get(_id(c), 0.0)) > _t:
			continue
		var d := _dist(c)
		var rank := d + (SEE if _pause(c) <= 0.0 else 0.0)      # wer immer will, lässt den anderen den Vortritt
		if d >= SEE or rank >= best or absf(walk._body.global_position.y - (n as Node3D).global_position.y) > 0.75:
			continue
		var side: String = (c["side"] as Callable).call()
		if side == "" or (c["fix"] and not _turnable(n, side)) or not _sight(n):
			continue
		best = rank
		pick = c
	if not pick.is_empty():
		_who = pick
		_side = (pick["side"] as Callable).call()
		_hit = false
		_w_me = 0.0
		_smile(WAIT, SMILE)
		_go("reicht")


## Wer sitzt oder ein Brett hält, dreht nur den Oberkörper: nach vorn und zur Seite der freien Hand.
func _turnable(n: Node3D, side: String) -> bool:
	var a := wrapf(yaw_to_me(n) - n.global_rotation.y, -PI, PI) * (1.0 if side == "l" else -1.0)
	return a > -0.9 and a < 2.0


func _sight(n: Node3D) -> bool:
	var not_these: Array[RID] = []
	if n is CollisionObject3D:
		not_these.append((n as CollisionObject3D).get_rid())
	var up := Vector3(0.0, 1.25, 0.0)
	var q := PhysicsRayQueryParameters3D.create(n.global_position + up, walk._body.global_position + up, BeachWalk.LAYER, not_these)
	return walk.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Wer macht mit (jede Sekunde neu: die Gäste werden nach und nach aufgestellt).
func _collect() -> void:
	_all.clear()
	for c in walk.get_children():
		if c is BeachPeople:
			for s: Dictionary in (c as BeachPeople)._all:
				var service: ShopService = s["service"]
				_all.append({"node": s["fig"], "rig": s["rig"], "fix": false, "name": s["d"]["id"], "pause": s["d"].get("bump", PAUSE),
					"mimik": s["mimik"], "zwinkert": s["d"].get("zwinkert", 0),
					"side": func() -> String: return service.freie_hand() if service else ("" if s.has("flee") and not s["safe"] else "r")})      # auf der Flucht vor dem Gewitter nicht
				if service:
					_all[-1]["tablett"] = service._ist_tablett
		elif c is BeachGuests:
			for s: Dictionary in (c as BeachGuests)._all:
				if s["d"]["who"] == "rider":
					var g: BeachGuest = s["g"]
					_all.append({"node": g, "rig": g.rig, "fix": g.d.get("pose", "steht") == "stuhl", "name": "boarder", "side": g.freie_hand})
	for c in (walk.game.ambient as Node).get_children():
		if c is Person and (c as Person)._rig and (c as Person).kind in ["operator", "wait_stand", "wait_sit"]:
			var p: Person = c
			var side := "l" if p.kind == "wait_stand" else "r"      # die andere hält das Brett
			_all.append({"node": p, "rig": p._rig, "fix": p.kind != "operator", "name": p.kind, "side": func() -> String: return side})
