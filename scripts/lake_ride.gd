class_name LakeRide
extends Node3D
## Gemeinsame Grundlage fürs Fahren auf dem See im Strand-Modus (BeachSupRide, BeachBoatRide): Lage, Tempo und Richtung auf dem Wasser,
## Anstoßen an allem Festen (Stege, Ufer, Features, Masten, andere Bretter, Leute) und fester Boden zum Aussteigen.
## Nichts davon berührt die Fahrphysik der Wakeboarder.

var state := 0                       # 0 = niemand fährt
var _walk: BeachWalk
var _sups: BeachSups
var _pos := Vector2.ZERO             # Mitte (x, z)
var _yaw := 0.0                      # Richtung des Bugs
var _vel := Vector2.ZERO
var _spin := 0.0                     # rad/s
var _xf := Transform3D.IDENTITY      # Lage auf dem Wasser, Bug nach lokal -Z
var _tip := Vector2.ZERO             # nicken, rollen zusätzlich zum Wasser
var _tip_v := Vector2.ZERO
var _half := Vector2(0.40, 1.50)     # m: halbe Breite und Länge (Kollision)
var _shallow := -0.14                # m: flacher als das kommt man nicht
var _probe := [1.45, 0.75, 0.0, -0.75, -1.45]      # Stellen längs, an denen Ufer und Masten geprüft werden
var _box := Vector2(0.17, 0.30)      # Kollision: Mitte über dem Wasser, Höhe
var _bounce := 0.15                  # so viel vom Stoß federt zurück
var _own := {}                       # eigenes SUP (Eintrag in BeachSups): kein Hindernis
var _off: Array[RID] = []            # Körper, an die man nicht stößt


func setup(walk: BeachWalk) -> void:
	_walk = walk
	_sups = walk.game.beach.get_node_or_null("Strand_sups") as BeachSups


func active() -> bool:
	return state != 0


## Wiedergabe (Replay): sanft auf dem aufgenommenen Kurs halten.
func follow(at: Vector2, yaw: float) -> void:
	var off := at - _pos
	_pos += off if off.length() > 1.0 else off * 0.25
	_yaw = lerp_angle(_yaw, yaw, 0.25)


func _ahead() -> Vector2:
	return Vector2(sin(_yaw), cos(_yaw))


func _rest() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, _yaw + PI), Vector3(_pos.x, 0.0, _pos.y))


## Oberkante des festen Bodens bei p, NAN = Wasser oder zu steil.
func _solid(space: PhysicsDirectSpaceState3D, p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 0.85, p.z), Vector3(p.x, BeachWalk.SHORE, p.z), BeachWalk.LAYER)
	var hit := space.intersect_ray(q)
	return NAN if hit.is_empty() or (hit["normal"] as Vector3).y < 0.7 else (hit["position"] as Vector3).y


## Kann man bei p stehen, auch ein Stück davor und dahinter (Richtung out)? Nicht nur eine schmale Kante. Höhe oder NAN.
func _firm(space: PhysicsDirectSpaceState3D, p: Vector3, out: Vector3) -> float:
	if not _walk._allowed(p.x, p.z):
		return NAN
	var y := _solid(space, p)
	if is_nan(y):
		return NAN
	for q: Vector3 in [p + out * 0.22, p - out * 0.12]:
		var h := _solid(space, q)
		if is_nan(h) or absf(h - y) > 0.15:
			return NAN
	return y


func _face(yaw: float, delta: float, rate: float) -> void:
	var y := lerp_angle(_walk._fig.rotation.y, yaw, 1.0 - exp(-rate * delta))
	_walk._fig.basis = Basis(Vector3.UP, y).scaled(Vector3.ONE * BeachWalk.BODY)


## Ein Stück weiter; an Stegen, Ufer, Hindernissen und Leuten stößt man an und gleitet daran entlang.
func _drift(delta: float) -> void:
	if _vel.length() < 0.002 and absf(_spin) < 0.002:
		return
	_pos += _vel * delta
	_yaw = wrapf(_yaw + _spin * delta, -PI, PI)
	for i in 3:
		var hit := _contact()
		if hit.is_empty():
			break
		var n: Vector2 = hit["push"]
		var at: Vector2 = hit["at"]
		if n.length() < 0.0005:
			break
		_pos += n
		var out := n.normalized()
		var arm := (at - _pos).cross(out)                    # > 0: gegen den Uhrzeigersinn in (x, z)
		_yaw -= clampf(arm * n.length() * 0.6, -0.04, 0.04)
		var into := _vel.dot(out)
		if into < 0.0:
			if into < -0.35:                                 # nur der erste Stoß
				_bumped(-into, at)
			_vel -= out * into * (1.0 + _bounce)
			_spin *= 0.7


## Angestoßen mit speed m/s bei at.
func _bumped(_speed: float, _at: Vector2) -> void:
	pass


## Tiefste Berührung: {push = so weit muss man weg, at = Stelle}, {} = frei.
func _contact() -> Dictionary:
	var f := _ahead()
	var best := {}
	var deep := 0.0
	# Ufer und Flachwasser, Endmasten
	for s: float in _probe:
		var p := _pos + f * s
		var push := Vector2.ZERO
		var h := Geo.height(p.x, p.y)
		if h > _shallow:
			var g := Vector2(Geo.height(p.x + 0.5, p.y) - Geo.height(p.x - 0.5, p.y), Geo.height(p.x, p.y + 0.5) - Geo.height(p.x, p.y - 0.5))
			push = -g / maxf(g.length_squared(), 0.0025) * (h - _shallow)
			push = push.limit_length(0.25)
		var free := Lake.MAST_B_RADIUS + _half.x * 0.75
		for t: String in _walk.game._start:
			var m: Vector3 = _walk.game._start[t]["mast_b"]
			var d := p - Vector2(m.x, m.z)
			if d.length() < free:
				push = d.normalized() * (free - d.length())
		if push.length() > deep:
			deep = push.length()
			best = {"push": push, "at": p}
	# andere Bretter und die Leute auf dem Wasser
	var core := _half.y - _half.x + 0.02
	var a := _pos - f * core
	var b := _pos + f * core
	for o in _others():
		var q: Vector2 = o[0]
		var of: Vector2 = o[1] * float(o[2])
		if q.distance_to(_pos) > 2.5 + _half.y:
			continue
		var pts := Geometry2D.get_closest_points_between_segments(a, b, q - of, q + of)
		var d := pts[0] - pts[1]
		var gap := _half.x + float(o[3]) - d.length()
		if gap > deep:
			deep = gap
			best = {"push": (d if d.length() > 0.01 else _pos - q).normalized() * gap, "at": pts[0]}
	# alles Feste: Stege, Pfosten, Steine, Boot, Features
	var box := BoxShape3D.new()
	box.size = Vector3(_half.x * 2.0, _box.y, _half.y * 2.0)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.exclude = [_walk._body.get_rid()] + _off
	for s: Array in _solids():
		query.transform = s[0]
		query.collision_mask = s[1]
		var pairs := _walk.get_world_3d().direct_space_state.collide_shape(query, 8)
		for i in range(0, pairs.size() - 1, 2):
			var d := pairs[i + 1] - pairs[i]
			var push := Vector2(d.x, d.z)
			if push.length() > deep:
				deep = push.length()
				best = {"push": push.limit_length(0.25), "at": Vector2(pairs[i].x, pairs[i].z)}
	return best


## Wo der Kasten (_half, _box) woran anstößt: [Lage, Physik-Ebenen].
func _solids() -> Array:
	return [[Transform3D(Basis(Vector3.UP, _yaw), Vector3(_pos.x, _box.x, _pos.y)), BeachWalk.LAYER | FeaturePart.LAYER_COLLIDE]]


## Was sonst noch auf dem Wasser ist: [Mitte, Richtung, halbe Länge des Kerns, Radius].
func _others() -> Array:
	var out := []
	for s in _sups.all() if _sups else []:
		if s != _own:
			var x: Transform3D = s["rest"]
			out.append([Vector2(x.origin.x, x.origin.z), Vector2(-x.basis.z.x, -x.basis.z.z), 1.12, 0.40])
	var ambient := _walk.game.ambient as Ambient
	var people: Array = ambient.sup_nodes()
	if _walk.guests:
		for n in _walk.guests.get_children():
			if n is SupPaddler:
				people.append(n)
	for n: Node3D in people:
		if n.is_visible_in_tree():
			var z := n.global_basis.z
			out.append([Vector2(n.global_position.x, n.global_position.z), Vector2(z.x, z.z).normalized(), 1.12, 0.40])
	for n: Node3D in (_walk.game.bathers as Bathers).floating():
		out.append([Vector2(n.global_position.x, n.global_position.z), Vector2.RIGHT, 0.0, 0.75])
	for r: Rider in [_walk.game.npc, _walk.game.beach_npc]:
		if r and r.is_visible_in_tree() and r.pos.y < 0.8:
			out.append([Vector2(r.pos.x, r.pos.z), Vector2.RIGHT, 0.0, 0.45])
	return out
