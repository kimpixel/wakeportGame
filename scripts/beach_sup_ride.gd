class_name BeachSupRide
extends Node3D
## SUP fahren (nur Strand-Modus, gebaut von BeachActions): vom Steg auf eines der Leih-SUPs steigen und im Stehen über den See paddeln.
## ↑/↓ vorwärts und rückwärts, ←/→ drehen, Umschalt (RENNEN) kräftiger; absteigen geht überall, wo ein Steg oder flaches Ufer neben dem
## Brett liegt – dort bleibt es dann liegen und man kann wieder aufsteigen. R oder Strand verlassen: das Brett liegt wieder am Platz.
## Das Paddel ist einfach da. Später (Schritt 2): nur mit Weste und Paddel aus dem Shop (allowed()), und das rote Boot verjagt einen
## aus dem Wakeboard-Bereich (position_on_lake()).
## Nur Optik auf dem Wasser: das Brett folgt der sichtbaren Fläche wie die liegenden Bretter (BeachSups.float_on), macht keine Wellen in
## Water.height_at und berührt die Fahrphysik der Wakeboarder nicht.

const REACH := 1.15                  # m bis zur Mittellinie des Bretts
const DECK := SupStroke.DECK
const HALF := Vector2(0.40, 1.50)    # m: halbe Breite und Länge (Kollision)
const AXIS := 1.25                   # m: so weit vor und hinter der Mitte steigt man auf und ab
const STEP_SPEED := 1.15             # m/s zu Fuß aufs Brett und herunter
const SHALLOW := -0.14               # m: flacher als das kommt das Brett nicht
const CAM := 5.6                     # m Kamera-Abstand auf dem See
const TILT := Vector2(0.030, 0.10)   # rad je m Gewicht vor bzw. neben der Mitte

## Regler im F4-Panel „SUP“
static var SPEED := 1.9              # m/s ruhig gepaddelt
static var SPEED_FAST := 4.5         # m/s mit Umschalt
static var SPEED_BACK := 1.0
static var PUSH := 2.4               # so viel mehr Schub beim Losfahren als zum Halten des Tempos
static var DRAG := 0.10              # Bremsen des Wassers: Anteil mit dem Tempo …
static var DRAG_QUAD := 0.07         # … und mit dem Quadrat
static var TURN := 0.95              # rad/s
static var STROKE := 1.6             # s je Zug
static var FAST_BEAT := 1.9          # mit Umschalt so viel schnellere Züge

const CARRY := [Vector3(-0.34, 1.00, 0.24), Vector3(0.10, 0.50, 0.86)]          # zu Fuß in der rechten Hand: Griffstelle, Richtung zum Griff

enum {OFF, ON_BOARD, RIDE, OFF_BOARD}

var state := OFF
var _walk: BeachWalk
var _sups: BeachSups
var _s := {}                         # das Brett (Eintrag in BeachSups), auf dem man steht; bleibt nach dem Absteigen stehen (Paddel liegt darauf)
var _pos := Vector2.ZERO             # Mitte des Bretts (x, z)
var _yaw := 0.0                      # Richtung der Nase
var _vel := Vector2.ZERO
var _spin := 0.0                     # rad/s
var _xf := Transform3D.IDENTITY      # Lage des Bretts auf dem Wasser
var _tip := Vector2.ZERO             # Neigung durch das Gewicht: nicken, rollen
var _tip_v := Vector2.ZERO
var _path: Array[Vector3] = []       # zu Fuß aufs Brett bzw. herunter; beim Aufsteigen im Raum des Bretts
var _on := 0.0                       # 0 zu Fuß .. 1 Haltung auf dem Brett
var _dist0 := 0.0                    # Kamera-Abstand vorher
var _cycle := SupStroke.GLIDE                  # Stelle im Zug
var _work := 0.0                     # 0 Paddel ruht .. 1 paddelt
var _dir := 1.0                      # 1 vorwärts, -1 rückwärts
var _wide := 0.0                     # weiter Bogenschlag beim Drehen
var _side := -1.0                    # Paddelseite: -1 rechts, 1 links
var _sw := -1.0                      # dasselbe, weich (Paddel geht vor dem Körper herum)
var _strokes := 0
var _t := 0.0
var _log := 0.0
var _paddle: MeshInstance3D
var _drops: CPUParticles3D
var _glide: AudioStreamPlayer3D
var _landing := {}                   # hier kann man gerade absteigen


func setup(walk: BeachWalk) -> void:
	_walk = walk
	_sups = walk.game.beach.get_node_or_null("Strand_sups") as BeachSups


func active() -> bool:
	return state != OFF


## Schritt 2 (später): Weste an und Paddel dabei.
func allowed() -> bool:
	return true


## Wo man gerade auf dem See ist (x, z), für das rote Boot in Schritt 2; INF = nicht auf dem Wasser.
func position_on_lake() -> Vector2:
	return _pos if state == RIDE else Vector2.INF


## Wiedergabe (Replay): sanft auf dem aufgenommenen Kurs halten.
func follow(at: Vector2, yaw: float) -> void:
	var off := at - _pos
	_pos += off if off.length() > 1.0 else off * 0.25
	_yaw = lerp_angle(_yaw, yaw, 0.25)


func _ahead() -> Vector2:
	return Vector2(sin(_yaw), cos(_yaw))


# ---------------------------------------------------------------- Auf- und Absteigen

## Freies Brett neben der Figur, sonst {}.
func near(me: Vector3) -> Dictionary:
	if _sups == null or not allowed() or absf(me.y - DECK) > 0.6:
		return {}
	var best := {}
	var rank := INF
	for s in _sups.all():
		var rest: Transform3D = s["rest"]
		var l := rest.affine_inverse() * me
		var on := rest * Vector3(0.0, 0.0, clampf(l.z, -AXIS, AXIS))
		if BeachActions._flat(on, me) > REACH:
			continue
		var r := _walk.acts._rank(on)
		if r < rank:
			rank = r
			best = s
	return best


func mount(s: Dictionary) -> void:
	if _paddle == null:
		_build()
	_s = s
	_sups.take(s)
	var rest: Transform3D = s["rest"]
	_pos = Vector2(rest.origin.x, rest.origin.z)
	_yaw = atan2(-rest.basis.z.x, -rest.basis.z.z)
	_vel = Vector2.ZERO
	_spin = 0.0
	_tip = Vector2.ZERO
	_tip_v = Vector2.ZERO
	_side = -1.0
	_sw = -1.0
	_work = 0.0
	_wide = 0.0
	_cycle = SupStroke.GLIDE
	_strokes = 0
	_on = 0.0
	_t = 0.0
	_float()
	var l := _xf.affine_inverse() * _walk._body.global_position
	_path = [l, Vector3(0.0, DECK, clampf(l.z, -AXIS, AXIS)), Vector3(0.0, DECK, 0.0)]
	_dist0 = _walk._dist
	_paddle.visible = true
	state = ON_BOARD


func dismount() -> void:
	if state != RIDE or _landing.is_empty():
		return
	_side = -1.0                                     # Paddel in die rechte Hand
	_work = 0.0
	var to: Vector3 = _landing["at"]
	_path = [Vector3(0.0, DECK, 0.0), Vector3(0.0, DECK, _landing["z"]), _xf.affine_inverse() * to]
	_t = 0.0
	state = OFF_BOARD


## Sofort zu Ende (R, Strand verlassen): alle Bretter wieder an ihren Platz.
func reset() -> void:
	if state != OFF:
		_walk._dist = _dist0
		_walk._speed = 0.0
		if _walk._fig:
			_walk._fig.basis = Basis(Vector3.UP, _yaw).scaled(Vector3.ONE * BeachWalk.BODY)
	state = OFF
	_on = 0.0
	_s = {}
	if _sups:
		_sups.all_home()
	if _paddle:
		_paddle.visible = false
	_leave_water()


func _leave_water() -> void:
	var water: Water = _walk.game.water
	water.follow = _walk.game.rider
	BuoyLine.sup = PackedVector2Array()
	if water.trail:
		water.trail.feed(get_instance_id(), false)
	if _glide:
		_glide.stop()


func can_land() -> bool:
	if state != RIDE:
		return false                                 # beim Absteigen bleibt die Stelle stehen
	_landing = _find_landing()
	return not _landing.is_empty()


## Fester Grund neben dem Brett: {at, z = Stelle auf dem Brett, von der man absteigt}, sonst {}.
func _find_landing() -> Dictionary:
	if _vel.length() > 1.3 or not BeachWalk.AREA.grow(2.0).has_point(_pos) and not BeachWalk.WAY.grow(2.0).has_point(_pos):
		return {}
	var space := _walk.get_world_3d().direct_space_state
	var boat: Node3D = _walk.game.beach.boat
	for r: float in [0.65, 0.85, 1.05, 1.3, 1.55]:       # nächster Punkt zuerst
		for z: float in [0.0, AXIS, -AXIS]:
			var from := _xf * Vector3(0.0, DECK, z)
			for i in 12:
				var a := _yaw + TAU * i / 12.0
				var out := Vector3(sin(a), 0.0, cos(a))
				var p := from + out * r
				if not _walk._allowed(p.x, p.z) or boat and boat.is_visible_in_tree() and FilmCrew.in_boat(boat, p, 0.2):
					continue
				var y := _solid(space, p)
				if is_nan(y) or absf(_solid(space, p + out * 0.22) - y) > 0.15 or absf(_solid(space, p - out * 0.12) - y) > 0.15:
					continue                                 # auch dahinter Boden, nicht nur eine schmale Kante (NAN = keiner: Vergleich falsch)
				if is_nan(_solid(space, p + out * 0.22)) or is_nan(_solid(space, p - out * 0.12)):
					continue
				p.y = y + 0.02
				if _walk.acts._fits(p) and _walk.acts._open_way(p):
					return {"at": p, "z": z}
	return {}


func _solid(space: PhysicsDirectSpaceState3D, p: Vector3) -> float:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, 0.85, p.z), Vector3(p.x, BeachWalk.SHORE, p.z), BeachWalk.LAYER))
	return NAN if hit.is_empty() or (hit["normal"] as Vector3).y < 0.7 else (hit["position"] as Vector3).y


# ---------------------------------------------------------------- Bewegung (einmal je Bild, vor Kamera und Haltung)

func step(delta: float) -> void:
	if state == OFF:
		if not _s.is_empty() and _paddle and _paddle.visible:      # liegt auf dem abgestellten Brett
			_paddle.global_transform = (_s["node"] as Node3D).global_transform * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.12, DECK + 0.03, -0.95))
		return
	delta = minf(delta, 0.1)
	_t += delta
	var stick := Vector2.ZERO
	if state == RIDE:
		stick = Input.get_vector("steer_left", "steer_right", "pitch_front", "pitch_back")
	_paddle_on(stick, delta)
	_drift(delta)
	_balance(delta)
	_float()
	match state:
		ON_BOARD:
			if _follow_path(delta):
				_walk._speed = 0.0
				_on = minf(_on + delta / 0.7, 1.0)
				_face(_yaw, delta, 6.0)
				if _on >= 1.0:
					state = RIDE
					_landing = {}
					_walk.game.water.follow = _s["node"]
					_glide.play(Sfx.loop_start(_glide.stream.get_length()))
					if _walk.mobile and _walk.mobile.active:
						_walk._say(tr("Pfeile: paddeln und drehen     RENNEN: kräftiger     am Steg oder Ufer AKTION: absteigen"), 8.0)
					else:
						_walk._say(tr("↑ / ↓: paddeln     ← / →: drehen     Umschalt: kräftiger     am Steg oder Ufer Alt: absteigen"), 8.0)
					_print("faehrt los")
		RIDE:
			_place(Vector3(0.0, DECK, 0.0))
			_walk._fig.basis = (_xf.basis * Basis(Vector3.UP, PI)).orthonormalized().scaled(Vector3.ONE * BeachWalk.BODY)
			_camera(delta)
			_surface(delta)
		OFF_BOARD:
			if _on > 0.0:
				_on = maxf(_on - delta / 0.45, 0.0)
				_place(Vector3(0.0, DECK, 0.0))
				_face(_yaw, delta, 20.0)
			else:
				_path[-1] = _xf.affine_inverse() * (_landing["at"] as Vector3)      # der Boden steht fest, das Brett schaukelt
				if _follow_path(delta):
					_step_off()
	if state != OFF and state != OFF_BOARD:
		_walk._dist = lerpf(_walk._dist, CAM, 1.0 - exp(-2.0 * delta)) if state == ON_BOARD else _walk._dist
	elif state == OFF_BOARD:
		_walk._dist = lerpf(_walk._dist, _dist0, 1.0 - exp(-4.0 * delta))
	_log -= delta
	if _log <= 0.0 and state != OFF:
		_log = 1.0
		_print("%s x=%.2f z=%.2f %.0f° %.2f m/s" % [["", "steigt auf", "faehrt", "steigt ab"][state], _pos.x, _pos.y, rad_to_deg(_yaw), _vel.length()])


func _print(text: String) -> void:
	if _walk.game._quit_after > 0.0:
		print("SUP t=%.1f " % _walk._t, text)


func _step_off() -> void:
	state = OFF
	_walk._body.global_position = (_landing["at"] as Vector3) + Vector3.UP * 0.02
	_walk._speed = 0.0
	_walk._dist = _dist0
	_sups.park(_s, Transform3D(Basis(Vector3.UP, _yaw + PI), Vector3(_pos.x, 0.0, _pos.y)))
	_leave_water()
	_print("abgestiegen bei %s, Brett bei %.2f, %.2f" % [_walk._body.global_position.snappedf(0.01), _pos.x, _pos.y])


func _place(on: Vector3) -> void:
	_walk._body.global_position = _xf * on


func _face(yaw: float, delta: float, rate: float) -> void:
	var y := lerp_angle(_walk._fig.rotation.y, yaw, 1.0 - exp(-rate * delta))
	_walk._fig.basis = Basis(Vector3.UP, y).scaled(Vector3.ONE * BeachWalk.BODY)


## Zu Fuß auf _path (Raum des Bretts) weiter; true = angekommen.
func _follow_path(delta: float) -> bool:
	if _path.size() < 2:
		_place(_path[0])
		return true
	var to := _path[1] - _path[0]
	var len := Vector2(to.x, to.z).length()
	var go := STEP_SPEED * delta
	_walk._speed = STEP_SPEED
	if len <= go:
		_path.remove_at(0)
		if _path.size() == 2 and state == ON_BOARD or _path.size() == 1 and state == OFF_BOARD:
			_walk.tap(0.6, -20.0, 10, 0.12)
			_tip_v += Vector2(0.10, 0.25 * signf(to.x + 0.001))      # das Brett gibt nach
			_splash(_xf * Vector3(0.0, 0.0, _path[0].z), 0.6)
	else:
		_path[0] += to * (go / len)
	_place(_path[0])
	var dir := _xf.basis * to
	_face(atan2(dir.x, dir.z), delta, 8.0)
	return _path.size() < 2


## Paddeln: Takt, Schub und Drehen. ←/→ zieht auf der Gegenseite im weiten Bogen durch.
func _paddle_on(stick: Vector2, delta: float) -> void:
	var fast: bool = state == RIDE and _walk.wants_run()
	var f := _ahead()
	var v := _vel.dot(f)
	var want := maxf(absf(stick.x), absf(stick.y))
	var busy := want > 0.15
	if busy:
		_dir = -1.0 if stick.y > 0.3 else 1.0
	_wide = move_toward(_wide, absf(stick.x) if busy else 0.0, delta * 2.0)
	var old := _cycle
	# aufhören: erst den Zug aus dem Wasser holen
	var free := _cycle > 0.55 and _cycle < 0.95
	if busy or not free:
		_work = move_toward(_work, 1.0, delta * 4.0) if busy else _work
		var hold := absf(_sw - _side) > 0.5 and free       # Seitenwechsel: warten, bis das Paddel drüben ist
		if not hold and _work > 0.0:
			_cycle = fposmod(_cycle + _dir * delta / STROKE * (FAST_BEAT if fast else 1.0), 1.0)
	else:
		_work = move_toward(_work, 0.0, delta * 1.8)
	if absf(_cycle - old) > 0.5:                           # neuer Zug
		_strokes += 1
	# Seite: beim Drehen außen, sonst nach SupStroke.SWITCH Zügen
	if free and state == RIDE:
		var side := _side
		if absf(stick.x) > 0.3:
			side = signf(stick.x) * _dir
		elif _strokes >= SupStroke.SWITCH:
			side = -_side
		if side != _side:
			_side = side
			_strokes = 0
	_sw = move_toward(_sw, _side, delta * 2.0 / 0.5)
	# eintauchen und wieder heraus
	if _work > 0.6:
		if _crossed(old, _cycle, 0.04 if _dir > 0.0 else 0.50):
			_splash(_blade(), 0.55 if fast else 0.4)
		elif _crossed(old, _cycle, 0.54 if _dir > 0.0 else 0.02):
			_splash(_blade(), 0.25)
	var pull := maxf(sin(PI * (_cycle - 0.08) / 0.40), 0.0) * 4.0 if _cycle > 0.08 and _cycle < 0.48 else 0.0      # im Mittel 1
	pull = lerpf(1.0, pull, 0.55) * _work
	var push := 0.0
	if state == RIDE and absf(stick.y) > 0.15:
		var top := (SPEED_FAST if fast else SPEED) if stick.y < 0.0 else SPEED_BACK
		var hold_v := DRAG * top + DRAG_QUAD * top * top
		push = -signf(stick.y) * absf(stick.y) * hold_v * lerpf(PUSH, 1.0, clampf(v * -signf(stick.y) / top, 0.0, 1.0)) * pull
	_vel += f * (push - DRAG * v - DRAG_QUAD * v * absf(v)) * delta
	var r := Vector2(-f.y, f.x)
	var slip := _vel.dot(r)
	_vel -= r * slip * (1.0 - exp(-2.2 * delta))           # quer bremst das Brett stark
	var turn := -stick.x * TURN * lerpf(0.5, 1.0, minf(pull, 1.6) / 1.6) if state == RIDE else 0.0
	_spin = lerpf(_spin, turn, 1.0 - exp(-(3.0 if turn != 0.0 else 1.8) * delta))


func _crossed(a: float, b: float, at: float) -> bool:
	return absf(a - b) < 0.5 and minf(a, b) < at and maxf(a, b) >= at


## Ein Stück weiter; an Stegen, Ufer, Hindernissen und anderen Brettern stößt man an und gleitet daran entlang.
func _drift(delta: float) -> void:
	if state == OFF_BOARD or state == ON_BOARD:
		_vel *= exp(-3.0 * delta)
		_spin *= exp(-3.0 * delta)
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
				_walk.tap(0.55, lerpf(-22.0, -12.0, clampf(-into / 2.0, 0.0, 1.0)), 15, 0.2)
				_tip_v += Vector2(0.25, 0.1) * -into
				_print("stoesst an mit %.1f m/s bei %.1f, %.1f" % [-into, at.x, at.y])
			_vel -= out * into * 1.15
			_spin *= 0.7


## Tiefste Berührung: {push = so weit muss das Brett weg, at = Stelle}, {} = frei.
func _contact() -> Dictionary:
	var f := _ahead()
	var best := {}
	var deep := 0.0
	# Ufer und Flachwasser, Endmasten, Boot am Liegeplatz
	for s: float in [1.45, 0.75, 0.0, -0.75, -1.45]:
		var p := _pos + f * s
		var push := Vector2.ZERO
		var h := Geo.height(p.x, p.y)
		if h > SHALLOW:
			var g := Vector2(Geo.height(p.x + 0.5, p.y) - Geo.height(p.x - 0.5, p.y), Geo.height(p.x, p.y + 0.5) - Geo.height(p.x, p.y - 0.5))
			push = -g / maxf(g.length_squared(), 0.0025) * (h - SHALLOW)
			push = push.limit_length(0.25)
		for t: String in _walk.game._start:
			var m: Vector3 = _walk.game._start[t]["mast_b"]
			var d := p - Vector2(m.x, m.z)
			if d.length() < Lake.MAST_B_RADIUS + 0.3:
				push = d.normalized() * (Lake.MAST_B_RADIUS + 0.3 - d.length())
		if push.length() > deep:
			deep = push.length()
			best = {"push": push, "at": p}
	# andere Bretter und die Leute auf dem Wasser
	var a := _pos - f * 1.12
	var b := _pos + f * 1.12
	for o in _others():
		var q: Vector2 = o[0]
		var of: Vector2 = o[1]
		if q.distance_to(_pos) > 3.5:
			continue
		var pts := Geometry2D.get_closest_points_between_segments(a, b, q - of * 1.12, q + of * 1.12)
		var d := pts[0] - pts[1]
		var gap := 0.80 - d.length()
		if gap > deep:
			deep = gap
			best = {"push": (d if d.length() > 0.01 else _pos - q).normalized() * gap, "at": pts[0]}
	# alles Feste: Stege, Pfosten, Steine, Boot, Features
	var box := BoxShape3D.new()
	box.size = Vector3(HALF.x * 2.0, 0.30, HALF.y * 2.0)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = Transform3D(Basis(Vector3.UP, _yaw), Vector3(_pos.x, 0.17, _pos.y))
	query.collision_mask = BeachWalk.LAYER | FeaturePart.LAYER_COLLIDE
	query.exclude = [_walk._body.get_rid()]
	var pairs := _walk.get_world_3d().direct_space_state.collide_shape(query, 8)
	for i in range(0, pairs.size() - 1, 2):
		var d := pairs[i + 1] - pairs[i]
		var push := Vector2(d.x, d.z)
		if push.length() > deep:
			deep = push.length()
			best = {"push": push.limit_length(0.25), "at": Vector2(pairs[i].x, pairs[i].z)}
	return best


func _others() -> Array:
	var out := []
	for s in _sups.all():
		if s != _s:
			var x: Transform3D = s["rest"]
			out.append([Vector2(x.origin.x, x.origin.z), Vector2(-x.basis.z.x, -x.basis.z.z)])
	var people: Array = (_walk.game.ambient as Ambient).sup_nodes()
	if _walk.guests:
		for n in _walk.guests.get_children():
			if n is SupPaddler:
				people.append(n)
	for n: Node3D in people:
		if n.is_visible_in_tree():
			var z := n.global_basis.z
			out.append([Vector2(n.global_position.x, n.global_position.z), Vector2(z.x, z.z).normalized()])
	return out


## Das Brett gibt unter dem Gewicht nach, wippt beim Schieben und schwingt aus.
func _balance(delta: float) -> void:
	var goal := Vector2.ZERO
	if state == RIDE:
		var pull := sin(PI * clampf((_cycle - 0.05) / 0.45, 0.0, 1.0)) * _work
		goal = Vector2(0.012 * pull * _dir + 0.010 * _vel.dot(_ahead()), -0.020 * _sw * pull + 0.05 * _spin * _vel.dot(_ahead()) * 0.5)
	else:
		goal = Vector2(-_path[0].z * TILT.x, -_path[0].x * TILT.y).limit_length(0.05) if absf(_path[0].x) < HALF.x + 0.1 and absf(_path[0].z) < HALF.y + 0.2 else Vector2.ZERO
	_tip_v += ((goal - _tip) * 38.0 - _tip_v * 5.0) * delta
	_tip += _tip_v * delta
	_tip = _tip.limit_length(0.14)


func _float() -> void:
	var rest := Transform3D(Basis(Vector3.UP, _yaw + PI), Vector3(_pos.x, 0.0, _pos.y))
	_xf = BeachSups.float_on(rest) if BeachSups.water else rest
	_xf.basis = _xf.basis * Basis(Vector3.RIGHT, _tip.x) * Basis(Vector3.BACK, _tip.y)
	(_s["node"] as Node3D).global_transform = _xf
	BuoyLine.sup = PackedVector2Array([_pos + _ahead() * 1.4, _pos - _ahead() * 1.4])


## Die Kamera zieht hinter das Brett, solange man fährt und sich nicht umsieht.
func _camera(delta: float) -> void:
	if _walk._idle > BeachWalk.CAM_BACK and (_vel.length() > 0.3 or absf(_spin) > 0.1):
		_walk._yaw = lerp_angle(_walk._yaw, _yaw, 1.0 - exp(-1.6 * delta))


## Spur, Gleitgeräusch.
func _surface(_delta: float) -> void:
	var v := _vel.length()
	var trail: WakeTrail = _walk.game.water.trail
	if trail:
		var way := _vel.normalized() if v > 0.01 else _ahead()
		var tail := _pos - _ahead() * 1.35
		trail.feed(get_instance_id(), v > 0.35, Vector3(tail.x, 0.0, tail.y), Vector3(way.x, 0.0, way.y), 0.0, clampf((v - 0.3) / 12.0, 0.0, 0.25), 0.0, 0.3)
	_glide.global_position = _xf.origin + _xf.basis * Vector3(0.0, 0.0, -1.2)
	_glide.volume_db = lerpf(-60.0, -21.0, smoothstep(0.1, 2.4, v))
	_glide.pitch_scale = lerpf(0.9, 1.25, clampf(v / 3.0, 0.0, 1.0))


func _splash(at: Vector3, power: float) -> void:
	if BeachSups.water:
		at.y = BeachSups.water.visible_height_at(at.x, at.z)
	_drops.global_position = at
	_drops.initial_velocity_min = 0.5 * power
	_drops.initial_velocity_max = 2.4 * power
	_drops.restart()
	_drops.emitting = true
	(_walk.game.sfx as Sfx).splash_at(at, lerpf(2.3, 1.7, power), lerpf(-24.0, -12.0, power))


func _build() -> void:
	_paddle = MeshInstance3D.new()
	_paddle.mesh = SupStroke.paddle_mesh()
	_paddle.material_override = SupStroke.board_mesh().surface_get_material(0)      # dasselbe Bild wie das Brett
	_paddle.visible = false
	add_child(_paddle)
	_drops = CPUParticles3D.new()
	_drops.emitting = false
	_drops.one_shot = true
	_drops.amount = 14
	_drops.lifetime = 0.5
	_drops.explosiveness = 0.85
	_drops.direction = Vector3.UP
	_drops.spread = 50.0
	_drops.gravity = Vector3(0.0, -9.8, 0.0)
	var drop := SphereMesh.new()
	drop.radius = 0.02
	drop.height = 0.04
	_drops.mesh = drop
	add_child(_drops)
	Spray.register(_drops)
	_glide = AudioStreamPlayer3D.new()
	_glide.stream = (_walk.game.sfx as Sfx)._water.stream
	_glide.bus = Sfx.BUS_FX
	_glide.unit_size = 3.0
	_glide.volume_db = -60.0
	add_child(_glide)


# ---------------------------------------------------------------- Haltung

## Paddel und Körper jetzt: [Blattende, Richtung, Körper], im Raum der Figur, Seite eingerechnet.
func _frame() -> Array:
	return SupStroke.frame(_cycle, _work, 1.0 - smoothstep(0.35, 1.0, _vel.length()), _wide, _sw, BeachWalk.BODY)


## Wo das Blatt gerade ins Wasser taucht (Welt).
func _blade() -> Vector3:
	var fr := _frame()
	return _xf * (Basis(Vector3.UP, PI) * ((fr[0] as Vector3) * BeachWalk.BODY) + Vector3(0.0, DECK, 0.0))


## Am Ende der Haltung (Stehen bzw. Gehen ist schon gesetzt).
func pose(rig: HumanRig, _delta: float) -> void:
	var fr := _frame()
	var on := smoothstep(0.0, 1.0, _on)
	if on > 0.0:
		var walk := rig.snapshot()
		rig.begin()
		SupStroke.pose_body(rig, fr[2], _sw, _work, _t)
		var off := clampf(angle_difference(_yaw, _walk._yaw), -1.0, 1.0)
		rig.look_at(rig.global_pose("head").origin + Vector3(sin(off), clampf(sin(_walk._pitch), -0.35, 0.3) * 0.6 + 0.02, cos(off)) * 4.0, 1.2)
		rig.blend_from(walk, 1.0 - on)
	# Paddel: zu Fuß in der rechten Hand, auf dem Brett in beiden
	var dir := (CARRY[1] as Vector3).normalized().slerp(fr[1], on)
	var tip := ((CARRY[0] as Vector3) - (CARRY[1] as Vector3).normalized() * SupStroke.LOW / BeachWalk.BODY).lerp(fr[0], on)
	SupStroke.hold(rig, _paddle, tip, dir, _sw, on, BeachWalk.BODY)
