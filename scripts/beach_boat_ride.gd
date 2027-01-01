class_name BeachBoatRide
extends LakeRide
## Boot fahren (nur Strand-Modus, gebaut von BeachActions): mit dem roten Boot über den See, viel schneller als mit dem SUP.
## Aktion am weißen Steg neben dem Boot: man zieht es heran, steigt über die Bordkante, setzt sich ans Heck und lenkt mit der Pinne.
## ↑ Gas, Umschalt (RENNEN) Vollgas, ↓ bremsen und rückwärts, ←/→ lenken. Aussteigen geht, wo neben dem Heck oder vor dem Bug ein Steg
## oder flaches Ufer ist (EXITS); dort bleibt es liegen, bis man wieder einsteigt. R oder Strand verlassen: es liegt wieder am Liegeplatz.
## Über Kicker, Boxen und Rails fährt und springt es hinweg (BoatHull).
## Das Boot am Liegeplatz (Beach.boat) ist ein festes Netz; gefahren wird eine Kopie mit beweglichem Außenborder, solange ist es unsichtbar.
## Dann legt auch die Patrouille nicht ab (FilmCrew.chase). Die Bootswelle ist dieselbe wie dort (Water.emit_boat_wake): sie schaukelt
## NPCs, SUPs und Bojen; die eigene Fahrt berührt keine Rangliste (Strand-Modus, und beim Verlassen ist sie weg).

const REACH := 1.9                   # m von der Bordkante
const PULL_GAP := 0.42               # m: so nah zieht man das Boot heran
const PULL_MAX := 1.75               # m: weiter weg geht es nicht
const STRIDE := 0.95                 # m: über so viel Abstand steigt man auch, wenn das Boot nicht näher kommt
const WALK := 1.15                   # m/s im Boot und auf den letzten Schritten davor
const CROSS := 1.5                   # s über die Bordkante
const CAM := 7.2
const EYE := 1.22                    # Blickpunkt der Kamera über dem Bootsboden
const SEAT_H := 0.235                # m Sitzfläche der Heckbank
const FEET := 0.46
const SEAT := Vector3(-0.40, 0.0, 1.47)      # links neben der Pinne, Punkt am Boden unter dem Sitz
const STAND := Vector3(-0.40, 0.0, 0.99)     # davor
const STEER := 0.36                  # rad Ausschlag des Außenborders
## Wo man ein- und aussteigt: Bordkante, Richtung nach außen, erste Stelle im Boot, Weg von dort bis vor den Sitz (Raum des Boots)
const EXITS := [
	[Vector3(-0.77, 0.32, 0.85), Vector3(-1, 0, 0), Vector3(-0.36, 0.0, 0.85), []],
	[Vector3(0.77, 0.32, 0.85), Vector3(1, 0, 0), Vector3(0.36, 0.0, 0.85), []],
	[Vector3(0.0, 0.50, -2.08), Vector3(0, 0, -1), Vector3(0.0, 0.29, -1.50),
		[Vector3(-0.12, 0.23, -1.05), Vector3(-0.40, 0.0, -0.62), Vector3(-0.40, 0.0, -0.25), Vector3(-0.38, 0.21, 0.10), Vector3(-0.38, 0.0, 0.48)]]]

## Regler im F4-Panel „Boot“
static var SPEED := 7.0              # m/s (25 km/h)
static var SPEED_FAST := 11.5        # m/s mit Umschalt (41 km/h, so schnell fährt auch das Filmteam)
static var SPEED_BACK := 1.8
static var ACC := 3.0                # m/s²
static var BRAKE := 3.6
static var TURN := 1.05              # rad/s
static var SLIP := 1.7               # so schnell hört es auf, quer zu rutschen (klein = driftet)
static var BOW_UP := 0.10            # rad: der Bug hebt sich beim Gasgeben
static var LEAN := 0.16              # rad Schräglage in der Kurve
static var CLIMB := 0.9              # m: auf niedrigere Kanten schiebt es sich hinauf, höhere Wände (Rückseite eines Kickers) halten es auf

enum {OFF, TO_BOAT, CROSS_IN, INSIDE, SIT, RIDE, UP, OUTSIDE, CROSS_OUT}

var _boat: Node3D                    # die fahrende Kopie
var _motor: Node3D
var _grip: Node3D
var _away := false                   # die Kopie ist da (unterwegs oder irgendwo abgestellt), der Liegeplatz leer
var _spot := {}                      # {exit, at} = hier steigt man ein bzw. aus
var _path: Array[Vector3] = []       # Weg im Boot (Raum des Boots) bzw. an Land (Welt)
var _k := 0.0                        # Fortschritt über die Bordkante bzw. beim Setzen
var _from := Transform3D.IDENTITY    # Füße vor und nach dem Schritt, Welt (Ort und Blickrichtung)
var _to := Transform3D.IDENTITY
var _turn_to := 0.0
var _wait := 0.0
var _bend := 0.0                     # bückt sich und zieht am Boot
var _move: SitMotion
var _ready_move := false
var _dist0 := 0.0
var _gas := 0.0                      # 0 Standgas .. 1 Vollgas (Ton, Gischt, Haltung)
var _steer := 0.0                    # Pinne -1..1
var _acc := 0.0                      # m/s² längs, weich
var _hold := 0.0                     # linke Hand an der Bordkante
var _swim := BoatFloat.Swim.new()    # Höhe, nicken, rollen der Wasserfläche, weich
var _hull := BoatHull.new()          # über Features: aufgleiten, abheben, landen
var _t := 0.0
var _log := 0.0
var _sound: AudioStreamPlayer3D
var _wall: CollisionShape3D          # hält die Figur vom abgestellten Boot weg (über die niedrige Bordkante liefe sie einfach hinein)
var _jet: CPUParticles3D
var _bow: Array[CPUParticles3D] = []
var _burst: Array[CPUParticles3D] = []       # Platscher beim Landen
var _scrape: AudioStreamPlayer3D     # schleift über ein Feature
var _test: Array = []                # nur Test (--boot-ueber): noch anzufahrende Features
var _test_t := 0.0
var _test_now := {}
var _test_us := 0                    # teuerster Schritt des Rumpfs


func _init() -> void:
	_half = Vector2(0.74, 1.98)
	_shallow = -0.24
	_probe = [1.75, 1.0, 0.0, -1.0, -1.8]
	_box = Vector2(0.19, 0.34)
	_bounce = 0.3


## Das Boot, das gerade irgendwo liegt (Liegeplatz oder abgestellt), sonst null.
static func lying(walk: BeachWalk) -> Node3D:
	var me := walk.acts.boat if walk.acts else null
	if me and me._away:
		return me._boat if me.state == OFF else null
	var home: Node3D = walk.game.beach.boat
	return home if home and home.is_visible_in_tree() else null


## Wo man gerade auf dem See ist (x, z); INF = nicht unterwegs.
func position_on_lake() -> Vector2:
	return _pos if state == RIDE else Vector2.INF


func eye() -> float:
	return lerpf(BeachWalk.EYE, EYE, _sitting())


func _sitting() -> float:
	return 1.0 if state == RIDE else smoothstep(0.0, 1.0, _k) if state == SIT else 1.0 - smoothstep(0.0, 1.0, _k) if state == UP else 0.0


# ---------------------------------------------------------------- Ein- und Aussteigen

func near(me: Vector3) -> bool:
	var b := lying(_walk)
	if b == null or absf(me.y - b.global_position.y) > 0.9:
		return false
	var l := b.global_transform.affine_inverse() * me
	if Vector2(maxf(absf(l.x) - 0.75, 0.0), maxf(absf(l.z) - 2.0, 0.0)).length() > REACH:
		return false
	return not _find_spot(b.global_transform, me).is_empty()


func mount() -> void:
	var b := lying(_walk)
	var me := _walk._body.global_position
	if b == null:
		return
	_spot = _find_spot(b.global_transform, me)
	if _spot.is_empty():
		return
	if _boat == null:
		_build()
	var x := b.global_transform
	_pos = Vector2(x.origin.x, x.origin.z)
	_yaw = atan2(-x.basis.z.x, -x.basis.z.z)
	_away = true
	_boat.visible = true
	_walk.game.beach.boat.visible = false
	_blocked(false)
	_off.clear()
	for old: Node3D in [_walk.game.beach.boat, _walk.game.film.boat]:      # unsichtbar, aber ihr Boden ist noch ein Körper
		if old:
			for c in old.find_children("*", "StaticBody3D", true, false):
				_off.append((c as StaticBody3D).get_rid())
	_vel = Vector2.ZERO
	_spin = 0.0
	_tip = Vector2.ZERO
	_tip_v = Vector2.ZERO
	_gas = 0.0
	_steer = 0.0
	_acc = 0.0
	_hold = 0.0
	_t = 0.0
	_wait = 0.0
	_k = 0.0
	_swim.restart()
	_hull.restart()
	_float(0.0)
	_dist0 = _walk._dist
	_path = [me, _spot["at"]]
	state = TO_BOAT
	_print("zieht das Boot heran, Abstand %.2f" % _gap())


func can_land() -> bool:
	if state != RIDE or _vel.length() > 1.6:
		return false
	if not BeachWalk.AREA.grow(3.0).has_point(_pos) and not BeachWalk.WAY.grow(3.0).has_point(_pos):
		return false
	_spot = _find_spot(_xf, Vector3.INF)
	return not _spot.is_empty()


func dismount() -> void:
	if state != RIDE or _spot.is_empty():
		return
	state = UP
	_k = 0.0
	_wait = 0.0
	_start_sit(true)


## Fester Boden neben einer der Stellen in EXITS: {exit, at}. me = von dort muss man geradeaus hinkommen (INF = egal).
func _find_spot(x: Transform3D, me: Vector3) -> Dictionary:
	var space := _walk.get_world_3d().direct_space_state
	var best := {}
	var rank := INF
	for i in EXITS.size():
		var e: Array = EXITS[i]
		var edge := x * (e[0] as Vector3)
		var out := x.basis * (e[1] as Vector3)
		out = Vector3(out.x, 0.0, out.z).normalized()
		for r: float in [0.28, 0.45, 0.65, 0.85, 1.05, 1.3, 1.55]:
			for a: float in [0.0, 0.4, -0.4, 0.8, -0.8]:
				var p := edge + out.rotated(Vector3.UP, a) * r
				var far := 0.0 if me == Vector3.INF else BeachActions._flat(p, me) * 0.5
				if r + far + absf(a) * 0.2 >= rank:
					continue
				var y := _firm(space, p, out)
				if is_nan(y):
					continue
				p.y = y + 0.02
				if me == Vector3.INF:
					if not _walk.acts._fits(p):
						continue
				elif not _way_clear(space, me, p):
					continue
				rank = r + far + absf(a) * 0.2
				best = {"exit": i, "at": p}
	return best


## Kommt man geradeaus von a nach b, ohne Wasser und ohne Wand?
func _way_clear(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> bool:
	if not _walk.acts._open_way(b):
		return false
	var n := ceili(BeachActions._flat(a, b) / 0.25)
	var y := a.y
	for i in range(1, n):
		var h := _solid(space, a.lerp(b, float(i) / n))
		if is_nan(h) or absf(h - y) > BeachWalk.STEP_UP:
			return false
		y = h
	return true


## Abstand von der Bordkante zu der Stelle, an der man steht bzw. aussteigt.
func _gap() -> float:
	return BeachActions._flat(_xf * (EXITS[_spot["exit"]][0] as Vector3), _spot["at"])


## Sofort zu Ende (R, Strand verlassen): das Boot liegt wieder am Liegeplatz.
func reset() -> void:
	if state != OFF:
		_walk._dist = _dist0
		_walk._speed = 0.0
		if _walk._cam:
			_walk._cam.fov = BeachWalk.FOV
		if _walk._fig:
			_walk._fig.basis = Basis(Vector3.UP, _yaw).scaled(Vector3.ONE * BeachWalk.BODY)
	state = OFF
	if not _away:
		return
	_away = false
	_boat.visible = false
	_walk.game.beach.boat.visible = true
	_blocked(true, (_walk.game.beach.boat.get_parent() as Node3D).global_transform)      # Ruhelage, das Boot selbst schaukelt
	_leave_water()
	(_walk.game.water as Water).clear_boat_wake()
	_print("wieder am Liegeplatz, frei zum Einsteigen: %s" % (lying(_walk) == _walk.game.beach.boat))


func _leave_water() -> void:
	var water: Water = _walk.game.water
	water.follow = _walk.game.rider
	BuoyLine.sup = PackedVector2Array()
	BuoyLine.wide = 0.0
	if water.trail:
		water.trail.feed(get_instance_id(), false)
	_sound.stop()
	_scrape.stop()
	_jet.emitting = false
	for p in _bow:
		p.emitting = false


## Kollision des liegenden Boots an bzw. aus; an = es liegt bei x.
func _blocked(on: bool, x := Transform3D.IDENTITY) -> void:
	for c in _walk.boat_shapes:
		if is_instance_valid(c):
			c.disabled = not on
			if on:
				c.global_transform = x
	_wall.disabled = not on or not _away
	_wall.global_transform = x * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.8, 0.0))


# ---------------------------------------------------------------- Bewegung (einmal je Bild, vor Kamera und Haltung)

func step(delta: float) -> void:
	delta = minf(delta, 0.1)
	if state == OFF:
		if _away:                                        # irgendwo abgestellt: schaukelt
			_tip = _tip.lerp(Vector2.ZERO, 1.0 - exp(-2.0 * delta))
			_hull.step(_walk.game.features, _pos, _rest().basis, Vector2.ZERO, delta)
			_float(delta)
		return
	_t += delta
	_walk._speed = 0.0
	var stick := Vector2.ZERO
	if state == RIDE:
		stick = Input.get_vector("steer_left", "steer_right", "pitch_front", "pitch_back")
		if not _test.is_empty() or not _test_now.is_empty():
			stick = _test_over(delta)
	_engine(stick, delta)
	if state == TO_BOAT or state >= UP:
		_pull()
	var n := clampi(ceili(_vel.length() * delta / 0.12), 1, 8)      # schnell: in kleinen Stücken, sonst springt es durch einen Steg
	for i in n:
		_drift(delta / n)
		var t0 := Time.get_ticks_usec()
		_vel = _hull.step(_walk.game.features, _pos, _rest().basis, _vel, delta / n)
		_test_us = maxi(_test_us, Time.get_ticks_usec() - t0)
	_balance(delta)
	_float(delta)
	_landing()
	match state:
		TO_BOAT:
			_to_boat(delta)
		CROSS_IN:
			if _cross(delta):
				var e: Array = EXITS[_spot["exit"]]
				_path = [e[2]]
				for p: Vector3 in e[3]:
					_path.append(p)
				_path.append(STAND)
				state = INSIDE
		INSIDE:
			if _walk_inside(delta) and _turn_inside(PI, delta):
				state = SIT
				_k = 0.0
				_start_sit(false)
		SIT:
			_k = minf(_k + delta / _move.time(), 1.0)
			_place_sit()
			if _k >= 1.0:
				_start_engine()
		RIDE:
			_k = 1.0
			_place_sit()
			_camera(delta)
			_surface()
		UP:
			_k = minf(_k + delta / _move.time(), 1.0)
			_place_sit()
			if _k >= 1.0:
				var e: Array = EXITS[_spot["exit"]]
				_path = [STAND]
				for i in range((e[3] as Array).size() - 1, -1, -1):
					_path.append(e[3][i])
				_path.append(e[2])
				state = OUTSIDE
		OUTSIDE:
			if _walk_inside(delta):
				var out: Vector3 = EXITS[_spot["exit"]][1]
				if _turn_inside(atan2(out.x, out.z), delta) and _close_enough(delta):
					_start_cross(false)
		CROSS_OUT:
			if _cross(delta):
				_step_off()
	if state >= TO_BOAT and state < RIDE:
		_walk._dist = lerpf(_walk._dist, CAM if state >= INSIDE else _dist0, 1.0 - exp(-1.6 * delta))
	elif state > RIDE:
		_walk._dist = lerpf(_walk._dist, _dist0, 1.0 - exp(-2.0 * delta))
	if _walk._cam:
		_walk._cam.fov = lerpf(_walk._cam.fov, BeachWalk.FOV + (9.0 * smoothstep(3.0, SPEED_FAST, _vel.length()) if state == RIDE else 0.0), 1.0 - exp(-2.5 * delta))
	_log -= delta
	if _log <= 0.0 and state != OFF:
		_log = 1.0
		_print("%s x=%.2f z=%.2f %.0f° %.2f m/s" % [["", "am Boot", "steigt ein", "im Boot", "setzt sich", "faehrt", "steht auf", "im Boot", "steigt aus"][state],
			_pos.x, _pos.y, rad_to_deg(_yaw), _vel.length()])


func _print(text: String) -> void:
	if _walk.game._quit_after > 0.0:
		print("BOOTFAHRT t=%.1f " % _walk._t, text)


## Das Boot zur Stelle am Ufer ziehen (_vel), bis man hinübersteigen kann.
func _pull() -> void:
	if state == CROSS_IN or state == CROSS_OUT:
		_vel *= 0.8
		return
	var d := (_spot["at"] as Vector3) - _xf * (EXITS[_spot["exit"]][0] as Vector3)
	var to := Vector2(d.x, d.z)
	if to.length() > PULL_GAP - 0.06:
		_vel = _vel.lerp(to.normalized() * clampf(to.length() * 1.2, 0.2, 0.65), 0.12)
	else:
		_vel *= 0.9


## Nah genug zum Übersteigen? Kommt es nicht näher, geht auch ein großer Schritt; sonst alles zurück.
func _close_enough(delta: float) -> bool:
	_wait += delta
	var gap := _gap()
	if gap < PULL_GAP or gap < STRIDE and _wait > 1.0:
		return true
	if _wait > 5.0:
		_print("kommt nicht heran, Abstand %.2f" % gap)
		if state == OUTSIDE:                             # wieder hinsetzen
			_path = [_path[0], STAND]
			state = INSIDE
		else:
			_park()
	return false


func _to_boat(delta: float) -> void:
	var body := _walk._body
	var there := true
	if _path.size() > 1:
		var to := _path[1] - _path[0]
		var len := Vector2(to.x, to.z).length()
		var go := WALK * delta
		if len > go:
			there = false
			_path[0] += to * (go / len)
			_walk._speed = WALK
			_face(atan2(to.x, to.z), delta, 9.0)
		else:
			_path.remove_at(0)
	body.global_position = _path[0]
	if not there:
		return
	var edge := _xf * (EXITS[_spot["exit"]][0] as Vector3) - _path[0]
	_face(atan2(edge.x, edge.z), delta, 7.0)
	var there_now := _close_enough(delta)
	if state != TO_BOAT:                                 # geht nicht
		return
	_bend = move_toward(_bend, 0.0 if there_now else 1.0, delta * 2.2)
	if there_now and _bend <= 0.0 and absf(angle_difference(_walk._fig.rotation.y, atan2(edge.x, edge.z))) < 0.15:
		_start_cross(true)


func _start_cross(goes_in: bool) -> void:
	var e: Array = EXITS[_spot["exit"]]
	var land: Vector3 = _spot["at"]
	var deck := _xf * (e[2] as Vector3)
	var dir := deck - land if goes_in else land - deck
	var b := Basis(Vector3.UP, atan2(dir.x, dir.z))
	_from = Transform3D(b, land if goes_in else deck)
	_to = Transform3D(b, deck if goes_in else land)
	_k = 0.0
	_bend = 0.0
	state = CROSS_IN if goes_in else CROSS_OUT


func _cross(delta: float) -> bool:
	var before := _k
	_k = minf(_k + delta / CROSS, 1.0)
	var deck := _xf * (EXITS[_spot["exit"]][2] as Vector3)      # das Boot schaukelt, der Boden steht fest
	if state == CROSS_IN:
		_to.origin = deck
	else:
		_from.origin = deck
	_walk._body.global_position = _from.origin.lerp(_to.origin, SitMotion._soft(0.08, 0.92, _k))
	_walk._fig.basis = _from.basis.scaled(Vector3.ONE * BeachWalk.BODY)
	for at: float in [0.48, 0.92]:                       # ein Fuß kommt auf
		if before < at and _k >= at:
			_walk.tap(0.6, -21.0, 10, 0.12)
			if state == CROSS_IN or at < 0.9:
				_tip_v += Vector2(0.03, -0.35 * signf((EXITS[_spot["exit"]][0] as Vector3).x))
	return _k >= 1.0


## Im Boot auf _path (Raum des Boots) weiter; true = da.
func _walk_inside(delta: float) -> bool:
	if _path.size() > 1:
		var to := _path[1] - _path[0]
		var len := Vector2(to.x, to.z).length()
		var go := WALK * delta
		_walk._speed = WALK
		if len <= maxf(go, 0.01):                        # 0.01: bei über 115 Bildern/s ist ein Schritt kürzer, sonst bleibt man stehen
			_path.remove_at(0)
		else:
			_path[0] += to * (go / len)
			_inside_yaw(atan2(to.x, to.z), delta, 9.0)
	_walk._body.global_position = _xf * _path[0]
	return _path.size() < 2


func _turn_inside(yaw: float, delta: float) -> bool:
	_inside_yaw(yaw, delta, 8.0)
	if absf(angle_difference(_turn_to, yaw)) < 0.06:
		return true
	_walk._speed = 0.5
	return false


func _inside_yaw(yaw: float, delta: float, rate: float) -> void:
	var now := _walk._fig.global_basis.orthonormalized().z
	var l := _xf.basis.inverse() * now
	_turn_to = lerp_angle(atan2(l.x, l.z), yaw, 1.0 - exp(-rate * delta))
	_walk._fig.basis = (_xf.basis * Basis(Vector3.UP, _turn_to)).orthonormalized().scaled(Vector3.ONE * BeachWalk.BODY)


func _start_sit(up: bool) -> void:
	_move = SitMotion.new()
	_move.kind = "stuhl"
	_move.up = up
	_move.stand = Vector3(0.0, 0.0, SEAT.z - STAND.z)
	_ready_move = false


func _place_sit() -> void:
	var down := SitMotion._soft(0.1, 0.8, _k) if state != UP else 1.0 - SitMotion._soft(0.2, 0.9, _k)
	_walk._body.global_position = _xf * STAND.lerp(SEAT, down)
	_walk._fig.basis = (_xf.basis * Basis(Vector3.UP, PI)).orthonormalized().scaled(Vector3.ONE * BeachWalk.BODY)


func _start_engine() -> void:
	state = RIDE
	_spot = {}
	_vel = Vector2.ZERO
	_walk.game.water.follow = _boat
	_sound.play(Sfx.loop_start(1.0))
	_walk.tap(0.45, -18.0, 40, 0.25)
	if _walk.mobile and _walk.mobile.active:
		_walk._say(tr("Pfeile: Gas geben, bremsen, lenken     RENNEN: Vollgas     am Steg oder Ufer AKTION: aussteigen"), 8.0)
	else:
		_walk._say(tr("↑: Gas     ↓: bremsen, rückwärts     ← / →: lenken     Umschalt: Vollgas     am Steg oder Ufer Alt: aussteigen"), 8.0)
	_print("faehrt los")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--boot-ueber="):
			_test = Array(a.trim_prefix("--boot-ueber=").split(";", false))


func _step_off() -> void:
	_walk._body.global_position = (_spot["at"] as Vector3) + Vector3.UP * 0.02
	_walk._fig.basis = _to.basis.scaled(Vector3.ONE * BeachWalk.BODY)
	_park()
	_print("ausgestiegen bei %s, Boot bei %.2f, %.2f" % [_walk._body.global_position.snappedf(0.01), _pos.x, _pos.y])


## Das Boot bleibt, wo es ist.
func _park() -> void:
	state = OFF
	_bend = 0.0
	_walk._speed = 0.0
	_walk._dist = _dist0
	_walk._cam.fov = BeachWalk.FOV
	_vel = Vector2.ZERO
	_spin = 0.0
	_leave_water()
	_blocked(true, Transform3D(_rest().basis, _rest().origin + Vector3.UP * 0.03))


## Gas, Bremse, Lenken.
func _engine(stick: Vector2, delta: float) -> void:
	var f := _ahead()
	var v := _vel.dot(f)
	var old := v
	# Schraube in der Luft: kein Schub; liegt es auf einem Feature, schiebt es sich langsam weiter (man bleibt nie hängen)
	var thrust := maxf(_hull.prop, 1.0 if _hull.on > 0.1 else 0.0)
	if _hull.on > 0.1:
		thrust *= 1.0 + 3.0 * clampf(f.dot(Vector2(-_xf.basis.y.x, -_xf.basis.y.z)), 0.0, 0.5)      # bergauf kräftiger
	var fast: bool = (Input.is_action_pressed("release") and not Input.is_physical_key_pressed(KEY_ALT)) or Input.is_physical_key_pressed(KEY_SHIFT) or _test_now.get("schnell", false)
	var gas := 0.0
	if state == RIDE:
		if stick.y < -0.1:
			var top := (SPEED_FAST if fast else SPEED) * -stick.y
			gas = -stick.y * (1.0 if fast else 0.62)
			if v < top:
				v = minf(v + ACC * (1.25 if fast else 1.0) * lerpf(1.0, 0.45, clampf(v / SPEED_FAST, 0.0, 1.0)) * thrust * delta, top)
			else:
				v = maxf(v - _drag(v) * _hull.wet * delta, top)
		elif stick.y > 0.1:
			gas = stick.y * (0.5 if v > 0.3 else 0.3)
			v = move_toward(v, -SPEED_BACK * stick.y, (BRAKE * maxf(_hull.wet, thrust * 0.4) if v > 0.0 else 1.6 * thrust) * delta)
		else:
			v = move_toward(v, 0.0, _drag(v) * _hull.wet * delta)
			if absf(stick.x) > 0.2:
				gas = 0.14                                   # im Stand drückt der Motor das Heck herum
		var r := Vector2(-f.y, f.x)
		var slip := _vel.dot(r) * exp(-SLIP * _hull.wet * delta)
		_vel = f * v + r * slip
		_steer = move_toward(_steer, stick.x, delta * 4.0)
		var rate := TURN * lerpf(0.38, 1.0, clampf(absf(v) / 3.0, 0.0, 1.0)) * lerpf(1.0, 0.6, clampf((absf(v) - 5.0) / 6.0, 0.0, 1.0))
		_spin = lerpf(_spin, -_steer * rate, 1.0 - exp(-3.0 * maxf(_hull.wet, thrust * 0.5) * delta))
	else:
		_spin *= exp(-3.0 * delta)
		_steer = move_toward(_steer, 0.0, delta * 2.0)
		if state > RIDE:
			_gas = 0.0
	_gas = lerpf(_gas, gas, 1.0 - exp(-4.0 * delta))
	_acc = lerpf(_acc, (v - old) / maxf(delta, 0.001), 1.0 - exp(-5.0 * delta))
	_motor.rotation.y = -_steer * STEER                      # Pinne geht zur anderen Seite
	_motor.rotation.x = lerpf(_motor.rotation.x, -0.3 * _hull.on, 1.0 - exp(-12.0 * delta))      # Schaft klappt über dem Feature nach hinten hoch


## Bremsen des Wassers ohne Gas.
func _drag(v: float) -> float:
	return 0.35 + 0.22 * absf(v) + 0.022 * v * v


func _bumped(speed: float, at: Vector2) -> void:
	if state != RIDE:
		return
	var k := clampf(speed / 6.0, 0.0, 1.0)
	_walk.tap(lerpf(0.5, 0.35, k), lerpf(-18.0, -4.0, k), int(lerpf(25.0, 160.0, k)), lerpf(0.25, 1.0, k))
	_tip_v += Vector2(-0.5, 0.3) * minf(speed, 5.0) * 0.4
	if not _test_now.is_empty():
		_test_now["stoss"] += 1
	_print("stoesst an mit %.1f m/s bei %.1f, %.1f" % [speed, at.x, at.y])


## Bug hoch beim Gasgeben, in der Kurve nach innen geneigt; schwingt nach.
func _balance(delta: float) -> void:
	var v := _vel.dot(_ahead())
	var goal := Vector2(BOW_UP * (0.55 * smoothstep(1.0, 4.0, v) * (1.0 - 0.55 * smoothstep(6.0, 11.0, v)) + 0.45 * clampf(_acc / 3.0, -0.9, 1.0)),
		LEAN * clampf(_spin * v / 7.0, -1.0, 1.0))
	if state > CROSS_IN and state < CROSS_OUT:               # Gewicht der Figur
		var l := _xf.affine_inverse() * _walk._body.global_position
		goal += Vector2(-0.008 * l.z, -0.05 * l.x)
	_tip_v += ((goal - _tip) * 30.0 - _tip_v * 6.0) * delta
	_tip += _tip_v * delta
	_tip = _tip.limit_length(0.28)


## Auf der sichtbaren Wasserfläche; je schneller, desto weicher (der Rumpf überspringt kleine Wellen).
func _float(delta: float) -> void:
	var rest := _rest()
	rest.origin.y = 0.04 + 0.06 * smoothstep(3.0, 9.0, _vel.length())      # gleitend liegt es höher
	var yaw_b := rest.basis
	_xf = _hull.pose(_swim.step(rest, delta, 9.0, _tip), yaw_b)
	_boat.global_transform = _xf
	if state != OFF:
		BuoyLine.wide = 0.38
		BuoyLine.sup = PackedVector2Array([_pos + _ahead() * 1.8, _pos - _ahead() * 1.8])


## Aufgelaufen bzw. nach einem Sprung gelandet: Stoß, Ton, Platscher.
func _landing() -> void:
	if _hull.touched:
		_hull.touched = false
		var k := clampf(_vel.length() / 9.0, 0.0, 1.0)
		_walk.tap(0.5, lerpf(-22.0, -9.0, k), int(lerpf(15.0, 60.0, k)), lerpf(0.15, 0.6, k))
	if _hull.landed <= 0.0:
		return
	var v := _hull.landed
	_hull.landed = 0.0
	var k := clampf(v / 5.0, 0.0, 1.0)
	_print("landet mit %.1f m/s %s" % [v, "im Wasser" if _hull.landed_wet else "auf einem Feature"])
	_walk.tap(lerpf(0.55, 0.35, k), lerpf(-16.0, -4.0, k), int(lerpf(25.0, 140.0, k)), lerpf(0.25, 1.0, k))
	if not _hull.landed_wet or v < 0.8:
		return
	(_walk.game.water as Water).boat_splash(Vector3(_pos.x, 0.0, _pos.y), 1.5 * k)
	(_walk.game.sfx as Sfx).splash_at(_xf.origin, lerpf(1.1, 0.7, k), lerpf(-10.0, 2.0, k))
	for p in _burst:
		p.initial_velocity_min = 1.0 + 1.5 * k
		p.initial_velocity_max = 2.0 + 4.0 * k
		p.restart()


## An Features hält der Rumpf erst dort an, wo sie CLIMB höher sind als sein Kiel; alles andere bleibt auch im Sprung ein Hindernis.
func _solids() -> Array:
	var b := Basis(Vector3.UP, _yaw)
	var at := _xf
	at.origin = Vector3(_pos.x, _hull.height(), _pos.y)
	return [[Transform3D(b, Vector3(_pos.x, _box.x, _pos.y)), BeachWalk.LAYER],
		[at * Transform3D(Basis.IDENTITY, Vector3(0.0, CLIMB - 0.17 + _box.y * 0.5, 0.0)), FeaturePart.LAYER_COLLIDE]]


## Test --boot-ueber=BAUTEIL[,GRAD[,TEMPO]];…: fährt die Features der Reihe nach an (GRAD 0 = in Befahrrichtung, 90 = quer, 180 = von
## hinten; BAUTEIL#2 = das zweite im Setup) und meldet, was dabei herauskam. Gas bleibt stehen, gelenkt wird nicht.
func _test_over(delta: float) -> Vector2:
	_test_t -= delta
	if _test_t <= 0.0:
		if not _test_now.is_empty():
			var d: Vector2 = _pos - _test_now["mitte"]
			print("BOOTSPRUNG %s: höchstens %.2f m, Nicken %.0f..%.0f°, Rollen %.0f°, Luft %.2f s, größter Ruck %.2f m, am Ende %.1f m dahinter, %.1f m daneben, %.1f m/s, Höhe %.2f, Aufsetzen %s, ANGESTOSSEN %d, Rechenzeit höchstens %d µs" % [_test_now["name"],
				_test_now["hoch"], rad_to_deg(_test_now["a0"]), rad_to_deg(_test_now["a1"]), rad_to_deg(_test_now["b"]), _test_now["luft"], _test_now["ruck"],
				d.dot(_test_now["weg"]), absf(d.cross(_test_now["weg"])), _vel.length(), _xf.origin.y, "ja" if _hull.on > 0.1 else "nein", _test_now["stoss"], _test_us])
			_test_now = {}
		if _test.is_empty():
			return Vector2.ZERO
		var a := (_test.pop_front() as String).split(",")
		_test_t = 5.0
		_test_us = 0
		var skip := maxi(a[0].get_slice("#", 1).to_int() - 1, 0) if "#" in a[0] else 0
		for p in (_walk.game.features as FeatureSet).parts:
			if p.part_id != a[0].get_slice("#", 0):
				continue
			skip -= 1
			if skip >= 0:
				continue
			var turn := deg_to_rad(float(a[1])) if a.size() > 1 else 0.0
			var way := -p.rest.basis.z.rotated(Vector3.UP, turn)
			var v := float(a[2]) if a.size() > 2 else SPEED
			var side := absf(sin(turn)) > 0.5
			_yaw = atan2(way.x, way.z)
			_pos = Vector2(p.rest.origin.x, p.rest.origin.z) - _ahead() * ((p.width if side else p.length) * 0.5 + 5.0)
			_vel = _ahead() * v
			_spin = 0.0
			_swim.restart()
			_hull.restart()
			_float(0.0)
			_test_now = {"name": ",".join(a), "mitte": Vector2(p.rest.origin.x, p.rest.origin.z), "weg": _ahead(), "schnell": v > SPEED,
				"hoch": 0.0, "a0": 0.0, "a1": 0.0, "b": 0.0, "luft": 0.0, "stoss": 0, "ruck": 0.0, "y": _xf.origin.y, "vy": 0.0}
			break
		if _test_now.is_empty():
			print("BOOTSPRUNG %s: kein solches Bauteil" % a[0])
			_test_t = 0.0
		return Vector2(0.0, -1.0)
	var e := _rest().basis.inverse() * _xf.basis
	var nick := atan2(-e.z.y, e.z.z)
	_test_now["hoch"] = maxf(_test_now["hoch"], _xf.origin.y)
	_test_now["a0"] = minf(_test_now["a0"], nick)
	_test_now["a1"] = maxf(_test_now["a1"], nick)
	_test_now["b"] = maxf(_test_now["b"], absf(asin(clampf(e.x.y, -1.0, 1.0))))
	_test_now["luft"] = maxf(_test_now["luft"], _hull.air)
	var dy: float = _xf.origin.y - _test_now["y"]
	_test_now["ruck"] = maxf(_test_now["ruck"], absf(dy - float(_test_now["vy"])))
	_test_now["y"] = _xf.origin.y
	_test_now["vy"] = dy
	return Vector2(0.0, -1.0)


## Die Kamera zieht hinter das Boot, solange man fährt und sich nicht umsieht.
func _camera(delta: float) -> void:
	if _walk._idle > BeachWalk.CAM_BACK and (_vel.length() > 0.3 or absf(_spin) > 0.1):
		_walk._yaw = lerp_angle(_walk._yaw, _yaw, 1.0 - exp(-lerpf(1.6, 2.6, clampf(_vel.length() / 8.0, 0.0, 1.0)) * delta))
		_walk._pitch = lerpf(_walk._pitch, -0.20, 1.0 - exp(-0.5 * delta))


## Bootswelle, Spur, Gischt, Motor.
func _surface() -> void:
	var delta := get_process_delta_time()
	var v := _vel.length() * smoothstep(0.1, 0.5, _hull.wet)       # nur, was im Wasser ist, macht Wellen und Gischt
	var water: Water = _walk.game.water
	var stern := _xf * Vector3(0.0, 0.0, FilmCrew.STERN_Z)
	water.emit_boat_wake(stern, v, delta)
	if water.trail:
		var way := _vel.normalized() if v > 0.1 else _ahead()
		water.trail.feed(get_instance_id(), v > 0.6, Vector3(stern.x, 0.0, stern.z), Vector3(way.x, 0.0, way.y), 0.0, clampf(v / 9.0, 0.0, 1.0), 0.25 * _gas, 0.5)
	_jet.emitting = v > 1.5 and _gas > 0.05 and _hull.prop > 0.5
	_jet.initial_velocity_max = 1.2 + 2.6 * _gas
	for i in 2:
		var p := _bow[i]
		p.emitting = v > 3.2
		p.initial_velocity_min = 0.16 * v
		p.initial_velocity_max = 0.42 * v
	_sound.pitch_scale = lerpf(0.45, 1.3, clampf(_gas * lerpf(1.0, 0.75, _hull.prop) + v / SPEED_FAST * 0.3, 0.0, 1.0))      # ohne Last dreht er hoch
	_sound.volume_db = lerpf(-14.0, -4.0, clampf(_gas * 1.1, 0.0, 1.0))
	var rub := _hull.on * clampf(_vel.length() / 5.0, 0.0, 1.0)
	_scrape.volume_db = lerpf(_scrape.volume_db, linear_to_db(maxf(rub * 0.7, 0.0005)), 1.0 - exp(-15.0 * delta))
	_scrape.pitch_scale = 0.7 + 0.25 * clampf(_vel.length() / 9.0, 0.0, 1.0)
	if rub > 0.02 and not _scrape.playing:
		_scrape.play(Sfx.loop_start(0.5))
	elif rub <= 0.02 and _scrape.volume_db < -50.0 and _scrape.playing:
		_scrape.stop()


func _build() -> void:
	_boat = FilmCrew.make_boat()
	_boat.name = "Boot_gefahren"
	for c in _boat.find_children("*", "StaticBody3D", true, false):
		c.free()
	add_child(_boat)
	var body := StaticBody3D.new()
	body.collision_layer = ShopInside.SOFT
	body.collision_mask = 0
	add_child(body)
	_wall = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.40, 1.8, 3.7)
	_wall.shape = box
	_wall.disabled = true
	body.add_child(_wall)
	FilmCrew.finish(_boat)
	_motor = _boat.get_node("motor")
	_grip = _motor.get_node("tiller_grip")
	_jet = _emitter(46, 0.7, Vector3(0.0, -0.02, FilmCrew.STERN_Z + 0.42), Vector3(0.0, 0.7, 1.0), 26.0)
	for sx: float in [-1.0, 1.0]:
		_bow.append(_emitter(30, 0.55, Vector3(sx * 0.62, 0.02, -0.75), Vector3(sx, 0.55, 0.25), 20.0))
	_sound = AudioStreamPlayer3D.new()
	_sound.stream = (_walk.game.sfx as Sfx).make_outboard_loop()
	_sound.bus = Sfx.BUS_FX
	_sound.unit_size = 9.0
	_sound.position = Vector3(0.0, 0.5, FilmCrew.STERN_Z + 0.25)
	_boat.add_child(_sound)
	for sx: float in [-1.0, 1.0]:
		var p := _emitter(70, 0.9, Vector3(sx * 0.7, 0.0, 0.1), Vector3(sx, 0.9, 0.0), 34.0)
		p.one_shot = true
		p.explosiveness = 0.9
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(0.1, 0.03, 1.5)
		_burst.append(p)
	_scrape = AudioStreamPlayer3D.new()
	_scrape.stream = (_walk.game.sfx as Sfx).grind_loop()
	_scrape.bus = Sfx.BUS_FX
	_scrape.unit_size = 7.0
	_scrape.volume_db = -60.0
	_boat.add_child(_scrape)


func _emitter(amount: int, life: float, at: Vector3, dir: Vector3, spread: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.emitting = false
	p.local_coords = false
	p.position = at
	p.direction = dir
	p.spread = spread
	p.gravity = Vector3(0.0, -9.0, 0.0)
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.1
	var dot := SphereMesh.new()
	dot.radius = 0.05
	dot.height = 0.1
	p.mesh = dot
	_boat.add_child(p)
	Spray.register(p)
	return p


# ---------------------------------------------------------------- Haltung

## Am Ende der Haltung (Stehen bzw. Gehen ist schon gesetzt).
func pose(rig: HumanRig, delta: float) -> void:
	match state:
		TO_BOAT:
			if _bend > 0.0:
				_pose_pull(rig)
		CROSS_IN, CROSS_OUT:
			_pose_cross(rig)
		SIT, RIDE, UP:
			_pose_sit(rig, delta)


## Vorgebeugt, die Hände an der Bordkante.
func _pose_pull(rig: HumanRig) -> void:
	var walk := rig.snapshot()
	rig.begin()
	var w := smoothstep(0.0, 1.0, _bend)
	var hip := rig.rest_global("pelvis").origin
	rig.set_pelvis(hip + Vector3(0.0, -0.20, -0.14), Basis(Vector3.RIGHT, 0.55))
	rig.bend_spine(Quaternion(Vector3.RIGHT, 0.55))
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		rig.leg(side, Vector3(sx * 0.13, 0.085, 0.14 if side == "l" else -0.16), Vector3(sx * 0.25, 0.6, 1.2))
		rig.set_end_basis("foot_" + side, Basis(Vector3.UP, sx * 0.2) * rig.rest_global("foot_" + side).basis)
		var sh := rig.global_pose("upperarm_" + side).origin
		var to := rig.to_skel(_xf * (EXITS[_spot["exit"]][0] as Vector3)) + Vector3(sx * 0.20, 0.04, -0.04)
		rig.arm(side, sh + (to - sh).limit_length(0.56), sh + Vector3(sx * 0.5, -0.4, -0.3))
		rig.rest_hand(side, Vector3(0.0, -0.25, 1.0), Vector3.DOWN, 0.35)
	rig.look_at(rig.to_skel(_xf * Vector3(0.0, 0.2, 0.5)), 0.8)
	rig.blend_from(walk, 1.0 - w)


## Ein Bein nach dem anderen über die Bordkante; der stehende Fuß bleibt genau, wo er ist.
func _pose_cross(rig: HumanRig) -> void:
	var walk := rig.snapshot()
	rig.begin()
	var base := _walk._fig.global_transform
	var edge := (_xf * (EXITS[_spot["exit"]][0] as Vector3)).y + 0.13
	var feet := {}
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		var w := SitMotion._soft(0.06, 0.48, _k) if side == "r" else SitMotion._soft(0.50, 0.92, _k)
		var off := _from.basis * Vector3(sx * 0.10, 0.0, 0.0)
		var p := (_from.origin + off).lerp(_to.origin + off, w)
		p.y = lerpf(p.y, maxf(p.y, edge), pow(sin(PI * w), 0.55))
		feet[side] = base.affine_inverse() * (p + Vector3.UP * 0.085)
	var mid: Vector3 = ((feet["l"] as Vector3) + (feet["r"] as Vector3)) * 0.5
	var hip := rig.rest_global("pelvis").origin
	var apart := Vector2((feet["l"] as Vector3).z - (feet["r"] as Vector3).z, 0.0).length()
	hip.y -= 0.05 + 0.16 * smoothstep(0.2, 0.9, apart)
	hip.z = lerpf(mid.z, 0.0, 0.5)
	hip.x = 0.06 * sin(TAU * _k)                             # Gewicht über das stehende Bein
	rig.set_pelvis(hip, Basis(Vector3.RIGHT, 0.16 * sin(PI * _k)))
	rig.bend_spine(Quaternion(Vector3.RIGHT, 0.22 * sin(PI * _k)))
	StandPose.relax_arms(rig)
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		var foot: Vector3 = feet[side]
		rig.leg(side, foot, foot + Vector3(sx * 0.12, 0.8, 1.2))
		rig.set_end_basis("foot_" + side, Basis(Vector3.UP, sx * 0.12) * rig.rest_global("foot_" + side).basis)
	var arms := rig.snapshot()
	for side: String in ["l", "r"]:                          # Arme halten das Gleichgewicht
		var sx := 1.0 if side == "l" else -1.0
		var sh := rig.global_pose("upperarm_" + side).origin
		rig.arm(side, sh + Vector3(sx * 0.36, -0.22, 0.20), sh + Vector3(sx * 0.5, -0.7, -0.4))
		rig.rest_hand(side, Vector3(sx * 0.5, -0.1, 0.8), Vector3.DOWN, 0.2)
	rig.blend_from(arms, 1.0 - 0.8 * sin(PI * _k))
	rig.look_at(rig.global_pose("head").origin + Vector3(0.0, -0.8 * sin(PI * _k), 1.6), 0.9)
	rig.blend_from(walk, 1.0 - SitMotion._soft(0.0, 0.08, _k) * (1.0 - SitMotion._soft(0.94, 1.0, _k)))


func _pose_sit(rig: HumanRig, delta: float) -> void:
	var guest := _walk.acts._poser
	var walk := rig.snapshot()
	var relax := rig.relax
	rig.relax = 0.6
	guest._t += delta
	rig.begin()
	var v := _vel.dot(_ahead())
	var drive := _k if state == SIT else 1.0 - _k if state == UP else 1.0
	guest.d = {"seat": SEAT_H, "feet": FEET, "lean": 0.02, "vor": 0.10 + 0.035 * clampf(_acc, -3.0, 3.0)}
	guest._sit_chair(sin(guest._t * 1.5))
	_pose_hands(rig, delta, v)
	if state != RIDE:
		var seat := rig.snapshot()
		if not _ready_move:
			_ready_move = true
			_move.prepare(guest)
		rig.begin()
		_move.apply(_k)
		var walk_w := _move.blend_end(_k) if _move.up else _move.blend_start(_k)
		rig.blend_from(seat, _move.blend_start(_k) if _move.up else _move.blend_end(_k))
		var g := rig.global_pose("pelvis")
		g.origin += rig.skeleton.global_transform.basis.inverse() * (_xf * SEAT - _walk._body.global_position)
		rig.set_global("pelvis", g)
		rig.blend_from(walk, walk_w)
	else:
		var back := v < -0.2                                 # rückwärts schaut man über die Schulter
		var off := clampf(angle_difference(_yaw, _walk._yaw), -1.2, 1.2) if not back else -1.2
		off = lerpf(off, off - _steer * 0.35, drive)
		rig.look_at(rig.global_pose("head").origin + Vector3(sin(off), clampf(sin(_walk._pitch), -0.3, 0.3) * 0.5 + 0.05, cos(off)) * 4.0, 1.25)
	rig.relax = relax


## Rechte Hand an der Pinne, die linke hält sich bei Fahrt an der Bordkante fest.
func _pose_hands(rig: HumanRig, delta: float, v: float) -> void:
	var g := rig.to_skel(_grip.global_position)
	var bar := (rig.to_skel(_grip.global_transform * Vector3(0.0, 0.0, -0.3)) - g).normalized()
	var sh := rig.global_pose("upperarm_r").origin
	rig.grip("r", g - bar * 0.05, bar, sh + Vector3(-0.5, -0.5, -0.5), 0.6)
	_hold = move_toward(_hold, 1.0 if v > 2.5 or absf(_spin) > 0.6 else 0.0, delta * 1.6)
	if _hold > 0.0:
		var snap := rig.snapshot()
		var at := rig.to_skel(_xf * Vector3(-0.72, 0.335, 1.22))
		sh = rig.global_pose("upperarm_l").origin
		rig.arm("l", at + Vector3(0.0, 0.055, -0.05), sh + Vector3(0.6, -0.3, -0.5))
		rig.rest_hand("l", Vector3(0.45, -0.25, 0.8), Vector3.DOWN, 0.45, 1.1)
		rig.blend_from(snap, 1.0 - smoothstep(0.0, 1.0, _hold))
