class_name ShopService
extends Node3D
## Grundlage für alle, die im Shop arbeiten (Ava: AvaService, Romy: RomyService), nur im Strand-Modus: gehen, ausweichen, Höhe des Bodens.
## BeachPeople ruft je Bild step() (Ablauf) und pose() (Haltung, nach StandPose und Gang) auf, FistBump fragt freie_hand().

const PLATZ := 0.75                  # m Abstand zu anderen beim Vorbeigehen

var people: BeachPeople
var s: Dictionary                    # Zustand der Figur in BeachPeople
var guests: BeachGuests
var _t := 0.0
var _way: Array[Vector2] = []
var _i := 0
var _carry := 0.0                    # 0..1 Tragehaltung
var _seite := 1.0                    # auf dieser Seite weicht sie gerade aus
var _stuck := 0.0
var _vorher := {}                    # Figur -> Ort im letzten Bild (Tempo)


func setup(p: BeachPeople, state: Dictionary) -> void:
	people = p
	s = state


func step(_delta: float, _me: Vector3) -> void:
	pass


func pose(_rig: HumanRig) -> void:
	pass


## Wohin sie bei der Arbeit schaut (Welt), Vector3.INF = nirgends besonders.
func blick() -> Vector3:
	return Vector3.INF


## Hand für einen Fistbump, "" = keine frei.
func freie_hand() -> String:
	return ""


func _ist_tablett() -> bool:
	return false


## Gehtempo in m/s, wo Platz ist.
func _tempo() -> float:
	return 1.3


func _find_guests() -> void:
	if guests == null:
		for c in people.walk.get_children():
			if c is BeachGuests:
				guests = c


func _stand(delta: float) -> void:
	s["v"] = move_toward(s["v"], 0.0, delta * 5.0)


static func _yaw_to(from: Vector3, to: Vector3) -> float:
	return atan2(to.x - from.x, to.z - from.z)


func _ray(x: float, z: float, from_y: float, other: float) -> float:
	var ex: Array[RID] = [(s["fig"] as AnimatableBody3D).get_rid(), people.walk._body.get_rid()]
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z), Vector3(x, from_y - 2.4, z), BeachWalk.LAYER, ex)
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	return other if r.is_empty() else float(r.position.y)


func _sk(rig: HumanRig, world: Vector3) -> Vector3:
	return rig.to_skel(world)


func _dir(rig: HumanRig, g: Transform3D, d: Vector3) -> Vector3:
	return (rig.skeleton.global_basis.orthonormalized().inverse() * (g.basis * d)).normalized()


# ---------------------------------------------------------------- Gehen

## Enge Stellen (Tür, T2-Eingang, T1-Treppe): nicht ausweichen, nur warten.
static func _eng(p: Vector2) -> bool:
	return (p.x > 28.0 and p.y > 23.0) or (p.x < 9.0 and p.y < 0.6) or (p.x > 28.0 and p.y < -5.0)


## Einen Schritt auf dem Weg; true = am Ende angekommen.
func _walk(delta: float, me: Vector3) -> bool:
	var fig: Node3D = s["fig"]
	var here := Vector2(fig.position.x, fig.position.z)
	while _i < _way.size() and here.distance_to(_way[_i]) < (0.16 if _i == _way.size() - 1 else 0.38):
		_i += 1
	if _i >= _way.size():
		return true
	var to := _way[_i] - here
	var eng := _eng(here)
	var want := 1.0 if eng else _tempo()
	if _i == _way.size() - 1:
		want = minf(want, 0.25 + to.length() * 1.2)
	var rate := 5.0
	var dir := to.normalized()
	var ahead := Vector2(sin(fig.rotation.y), cos(fig.rotation.y))
	var nah: Array[Vector2] = []
	for o: Vector3 in _andere(me):
		var gap := Vector2(o.x, o.z) - here
		if absf(o.y - fig.position.y) > 1.2 or gap.length() > 2.4:
			continue
		if not eng:
			nah.append(gap)
		elif gap.dot(dir) > 0.0 and gap.length() < 0.85 and absf(gap.cross(dir)) < 0.45:
			want = 0.0                                     # in der Enge warten
	if not nah.is_empty():                                 # wer im Weg ist: in der nächsten freien Richtung vorbei
		var weit := minf(1.5, to.length())
		if _frei(nah, dir, weit) < PLATZ:
			to = freie_richtung(nah, dir, weit, _seite)
			_seite = signf(dir.cross(to))
			rate = 7.0
	want *= _vorlassen(here, ahead, delta)
	_stuck = _stuck + delta if want == 0.0 else 0.0
	if _stuck > 6.0:                                       # jemand steht dauerhaft in der Enge: vorbeidrücken
		want = 0.5
	want *= clampf(0.15 + to.normalized().dot(ahead) * 1.1, 0.1, 1.0)
	s["v"] = move_toward(s["v"], want, delta * (2.5 if want > float(s["v"]) else 5.0))
	fig.rotation.y = lerp_angle(fig.rotation.y, atan2(to.x, to.y), 1.0 - exp(-rate * delta))
	ahead = Vector2(sin(fig.rotation.y), cos(fig.rotation.y))
	var p := here + ahead * float(s["v"]) * delta
	var you := Vector2(me.x, me.z)
	if p.distance_to(you) < 0.45 and absf(me.y - fig.position.y) < 1.5 and p.distance_to(you) < here.distance_to(you):
		return false
	# Höhe: Boden, Terrasse, Stege, Treppenstufen (kurz vorausgetastet, damit der Fuß nicht in der Stufe steckt)
	var y := fig.position.y
	var best := -INF
	for k: float in [0.0, 0.16, -0.10]:
		var h := _ray(p.x + ahead.x * k, p.y + ahead.y * k, y + 0.7, y)
		if absf(h - y) < 0.55:
			best = maxf(best, h)
	fig.position = Vector3(p.x, y if best == -INF else lerpf(y, best, 1.0 - exp(-12.0 * delta)), p.y)
	return false


## Nächste Richtung neben dir, in der man an allen vorbeikommt (nah = Lage der anderen von hier aus, seite = bisherige Seite).
static func freie_richtung(nah: Array[Vector2], dir: Vector2, weit: float, seite: float) -> Vector2:
	var best := -INF
	var wahl := dir
	for a: float in [0.35, 0.7, 1.05, 1.4, 1.75, 2.1, 2.5]:
		for si: float in [seite, -seite]:
			var r := dir.rotated(a * si)
			var c := minf(_frei(nah, r, weit), PLATZ) - a * 0.02 - (0.05 if si != seite else 0.0)
			if c > best + 0.001:
				best = c
				wahl = r
	return wahl


## Kleinster Abstand zu anderen auf dem nächsten Stück in Richtung dir.
static func _frei(nah: Array[Vector2], dir: Vector2, weit: float) -> float:
	var out := INF
	for p in nah:
		out = minf(out, (p - dir * clampf(p.dot(dir), 0.25, maxf(weit, 0.25))).length())
	return out


## Wer schnell quer kommt (Schnelli rennt): 0 = stehen bleiben und vorbeilassen, wenn das reicht, sonst 1 = zügig weiter.
func _vorlassen(here: Vector2, ahead: Vector2, delta: float) -> float:
	var out := 1.0
	var wer: Array[Node3D] = []
	for o: Dictionary in people._all:
		if o != s:
			wer.append(o["fig"])
	if guests:
		for e: Dictionary in guests._all:
			if (e["g"] as BeachGuest).visible and (e["d"].has("way") or e["d"].has("folgt")):
				wer.append(e["g"])
	for o in wer:
		var p := Vector2(o.position.x, o.position.z)
		var v := (p - (_vorher.get(o, p) as Vector2)) / maxf(delta, 0.001)
		_vorher[o] = p
		if v.length() < 0.6 or v.length() > 8.0 or p.distance_to(here) > 6.0:
			continue
		if _naechste(p - here, v - ahead * 1.1) < 0.9 and _naechste(p - here, v) > 0.55:
			out = 0.0
	return out


## Kleinster Abstand in den nächsten 1,6 s bei Lage p und Tempo v zueinander.
static func _naechste(p: Vector2, v: Vector2) -> float:
	return (p + v * clampf(-p.dot(v) / maxf(v.length_squared(), 0.01), 0.0, 1.6)).length()


func _andere(me: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = [me]
	for o: Dictionary in people._all:
		if o != s:
			out.append((o["fig"] as Node3D).position)
	if guests:
		for e: Dictionary in guests._all:
			var g: BeachGuest = e["g"]
			if g.visible and (e["d"].has("way") or e["d"].has("folgt") or e["d"].has("ball")):
				out.append(g.position)
				if e["d"].get("wagen", false):
					out.append(g.position + g.basis.z * 0.95)
	return out
