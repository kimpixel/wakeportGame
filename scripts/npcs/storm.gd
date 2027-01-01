class_name Storm
extends Node3D
## Gewitter (Szenario "Gewitter – YOLO"): alle 1–5 s schlägt ein Blitz ganz in der Nähe ein, rundum
## (vorne, hinten, links, rechts), dazu ab und zu einer in der Ferne (See, Wald). Ganz selten trifft es den
## Fahrer selbst: Sturz "Vom Blitz getroffen!" und der geheime Erfolg "Blitzableiter" (struck). Riskantes Spiel – YOLO.
## Im Strand-Modus dasselbe um die Figur zu Fuß: meist in den offenen Sand (Fontäne, Krater: BeachWeather), nie auf sie selbst.
## Licht: Weather.flash, Donner: Sfx.thunder (kommt mit Schallgeschwindigkeit).

signal struck                        # Fahrer wurde getroffen

const EVERY := Vector2(1.0, 5.0)     # s zwischen zwei nahen Einschlägen
const NEAR := Vector2(6.0, 32.0)     # m Abstand zum Fahrer
const BEACH_EVERY := Vector2(2.5, 7.0)   # Strand-Modus: s zwischen zwei nahen Einschlägen
const BEACH_SAND := 0.7              # Anteil davon in den Sand, sonst irgendwo rundum (Wasser, Bäume, Dächer)
const MAST_EVERY := Vector2(9.0, 16.0)   # s zwischen zwei Blitzen in einen der vier Seilbahn-Masten (MastStrike, nur Optik) – nur in einen, den man gerade sieht
const MAST_WAIT := 14.0              # s: so lange auf einen sichtbaren warten, dann irgendeiner
const MISS := 9.0                    # m: näher = fast getroffen, die eigene Figur schreit (Sfx.near_miss)
const FAR_EVERY := Vector2(4.0, 10.0)   # s zwischen zwei fernen Blitzen
const HIT_CHANCE := 0.0075           # Anteil Volltreffer der nahen (im Schnitt etwa alle 7–8 Minuten)
const HIT_MIN_GAP := 90.0            # s: frühestens so lange nach Spielbeginn bzw. dem letzten Treffer
const SHAKE := 0.35                  # s: Kamera wackelt beim nahen Einschlag kurz

var weather: Weather
var sfx: Sfx
var water: Water
var player: Rider
var walk: BeachWalk                  # Strand-Modus: active = Gewitter um die Figur zu Fuß
var cables: Array[CableSystem] = []  # T2, T1
var active := false
var auto := true                     # Test --blitz-at: keine zufälligen Blitze dazwischen

var _next := 3.0
var _next_far := 6.0
var _next_mast := 6.0
var _quiet := 0.0                    # s seit dem letzten Blitz (nie zwei Lichtblitze dicht hintereinander)
var _since_hit := 0.0
var _masts: Array[MastStrike] = []
var _fx: Array[StrikeFx] = []        # abwechselnd benutzt
var _shake := 0.0                    # s Rest
var _shake_amp := 0.0
var _warm_in := -1.0                 # s bis zum unsichtbaren Vorab-Zeichnen (Shader)


func _ready() -> void:
	for k in 6:
		var f := StrikeFx.new()
		add_child(f)
		_fx.append(f)
	for k in 2:
		var m := MastStrike.new()
		add_child(m)
		_masts.append(m)


## Weather.changed: nur im Gewitter.
func apply_season(w: Weather) -> void:
	if w.storm > 0.0 and not active:
		_warm_in = 0.5
	active = w.storm > 0.0
	_since_hit = 0.0


func _process(delta: float) -> void:
	for f in _fx:
		f.step(delta)
	for m in _masts:
		m.step(delta)
	_step_shake(delta)
	if _warm_in >= 0.0:
		_warm_in -= delta
		var cam := get_viewport().get_camera_3d()
		if _warm_in < 0.0 and cam:
			for f in _fx:
				f.warm_up(cam.global_position - cam.global_basis.z * 20.0)
	if not active or not auto or player == null:
		return
	_since_hit += delta
	_quiet += delta
	_next -= delta
	_next_far -= delta
	_next_mast -= delta
	if _next_mast <= 0.0 and _quiet > 0.9:
		var m := _mast_in_view()
		if m < 0 and _next_mast < -MAST_WAIT:
			m = randi() % 4
		if m >= 0:
			_next_mast = randf_range(MAST_EVERY.x, MAST_EVERY.y)
			_next = maxf(_next, 1.6)                         # kurz wirken lassen
			strike_mast(m)
			return
	var pp := _here()
	if _next <= 0.0 and _quiet > 0.9:
		if _on_foot():
			_next = randf_range(BEACH_EVERY.x, BEACH_EVERY.y)
			var spot := walk.fx.pick_spot() if randf() < BEACH_SAND else Vector3.INF
			if spot != Vector3.INF:
				strike(spot, false)
			else:
				strike_ahead(randf_range(NEAR.x + 2.0, NEAR.y), randf() * TAU)
			return
		_next = randf_range(EVERY.x, EVERY.y)
		var on_lake := player.mode in [Rider.Mode.WATER, Rider.Mode.AIR] and player.attached
		if on_lake and _since_hit > HIT_MIN_GAP and randf() < HIT_CHANCE:
			_since_hit = 0.0
			strike(Vector3(pp.x, pp.y + 1.6, pp.z), true)
			player.crash(tr("Vom Blitz getroffen!"))
			struck.emit()
		else:
			strike_ahead(randf_range(NEAR.x, NEAR.y), randf() * TAU)
	elif _next_far <= 0.0 and _quiet > 0.9 and _next > 0.9:
		_next_far = randf_range(FAR_EVERY.x, FAR_EVERY.y)
		var a := randf() * TAU
		var d := randf_range(80.0, 600.0)
		var x := pp.x + cos(a) * d
		var z := pp.z + sin(a) * d
		var y := maxf(Geo.height(x, z) + Geo.canopy(x, z), 0.0) if Geo.in_area(x, z) else 0.0
		strike(Vector3(x, y, z), false)


func _on_foot() -> bool:
	return walk != null and walk.active and walk.fx != null


## Um wen sich das Gewitter dreht.
func _here() -> Vector3:
	return walk._body.position if _on_foot() else player.pos


## Einschlag beim Fahrer: Abstand in m, Winkel zur Fahrtrichtung in rad (0 = voraus; auch Test --blitz-at).
func strike_ahead(dist: float, angle := 0.0) -> void:
	if _on_foot():
		strike(_here() + Vector3(sin(walk._yaw), 0.0, cos(walk._yaw)).rotated(Vector3.UP, angle) * dist, false)
		return
	var dir := Vector3(player.vel.x, 0.0, player.vel.z)
	dir = dir.normalized() if dir.length() > 1.0 else Vector3(-sin(player.yaw), 0.0, -cos(player.yaw))
	strike(player.pos + dir.rotated(Vector3.UP, angle) * dist, false)


## Spitze eines Masts (Rollenmitte).
func _mast_top(i: int) -> Vector3:
	var c := cables[i / 2]
	return c.to_global(Vector3(0.0, c.shore_y, c.mast_a_z + c.shore_back) if i % 2 == 0 else Vector3(0.0, Lake.CABLE_Y, c.mast_b_z))


## Ein Mast, den die Kamera gerade zeigt (nicht ganz am Rand, zu Fuß auch nicht hinter einem Gebäude); nahe öfter. -1 = keiner.
func _mast_in_view() -> int:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return -1
	var size := get_viewport().get_visible_rect().size
	var best := -1
	var best_v := 0.0
	for i in cables.size() * 2:
		var top := _mast_top(i)
		if cam.is_position_behind(top) or not Rect2(Vector2.ZERO, size).grow(-size.x * 0.04).has_point(cam.unproject_position(top)):
			continue
		var from := cam.global_position
		if _on_foot():
			var to := top + (from - top).normalized() * 2.5
			if not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, BeachWalk.LAYER)).is_empty():
				continue
		var v := randf() / (30.0 + from.distance_to(top))
		if v > best_v:
			best_v = v
			best = i
	return best


## Blitz in einen Mast: 0 T2 Ufer, 1 T2 See, 2 T1 Ufer, 3 T1 See (auch Test --blitz-mast).
func strike_mast(i: int) -> void:
	if cables.size() <= i / 2:
		return
	var a := _mast_top(i)
	var here := _here()
	var dist := Vector2(a.x - here.x, a.z - here.z).length()
	_fire(a + Vector3.UP * 0.35, dist, false, -9.0)
	var m := _masts[0] if not _masts[0].busy() else _masts[1]
	if i % 2 == 0:
		m.start(a, _mast_top(i ^ 1), maxf(Geo.height(a.x, a.z), 0.4), dist)
	else:                                    # Endmast: schlank und nach vorne geneigt, der Fuß steht hinter der Rolle
		var c := cables[i / 2]
		m.start(a, _mast_top(i ^ 1), 0.4, dist, c.to_global(Vector3(0.0, 0.4, c.mast_b_z + CableSystem.END_MAST_FOOT)), 0.45)
	if _on_foot() and i % 2 == 0:
		walk.shock(a)
	print("MASTBLITZ %d dist %.1f" % [i, dist])


## Test --bolt-at (Video): Blitz d m neben dem Fahrer (rechts mit Blick in Fahrtrichtung, negativ links),
## nie ein Treffer. Der nächste Zufallsblitz kommt frühestens 2 s danach (sonst stört er die Szene).
func strike_beside(d: float) -> void:
	if player == null:
		return
	var p := player.pos + player.right() * d
	strike(Vector3(p.x, 0.0, p.z), false)
	_next = maxf(_next, 2.0)


## Ein Blitz an der Stelle (Boden/Wasser bzw. Fahrer): Optik StrikeFx, Himmel, Wasser, Donner, Kamera-Wackler.
func strike(at: Vector3, hit: bool) -> void:
	_quiet = 0.0
	var here := _here() if player else Vector3.ZERO
	var dist := Vector2(at.x - here.x, at.z - here.z).length() if player else 100.0
	var on_water := Geo.in_area(at.x, at.z) and Geo.height(at.x, at.z) < -0.1
	if on_water and not hit:
		if water.features and dist < 200.0:
			at = water.features.push_out(at, 1.5)         # neben ein Feature, nicht hinein
		at.y = water.visible_height_at(at.x, at.z)
	elif not hit and dist < 60.0:
		at.y = maxf(Geo.height(at.x, at.z), 0.0)
		if _on_foot():
			at.y = walk.fx.top_at(at.x, at.z)             # auch Dach, Mast, Steg
	_fire(at, dist, on_water)
	if on_water and dist < 220.0:
		water.strike(at, 1.0)
	elif not on_water and _on_foot() and dist < 60.0:
		walk.fx.strike(at)
	print("BLITZ dist %.1f wasser %s bei %.1f/%.1f/%.1f" % [dist, on_water, at.x, at.y, at.z])


## Kanal, Himmel, Donner, Kamera-Wackler, Schreck der Leute.
func _fire(at: Vector3, dist: float, on_water: bool, thunder_db := 0.0) -> void:
	_quiet = 0.0
	var f := _fx[0]                                       # der am längsten unbenutzte steht vorne
	for g in _fx:
		if not g.busy():
			f = g
			break
	_fx.erase(f)
	_fx.append(f)
	f.start(at, dist, on_water)
	if _on_foot():
		walk.fx.bolt(at)
	var cam := get_viewport().get_camera_3d()
	if weather:
		var from := cam.global_position if cam else _here()
		weather.flash(clampf(1.1 - dist / 600.0, 0.25, 1.0), (at + Vector3.UP * StrikeFx.CLOUD_Y * 0.6 - from).normalized())
	if sfx:
		sfx.thunder(dist, thunder_db)
		if dist > 0.5 and dist < MISS:                      # 0 = Volltreffer, da ruft schon der Steuermann
			sfx.near_miss()
	if dist < 45.0:
		_shake = SHAKE
		_shake_amp = 0.16 * (1.0 - dist / 60.0)


## Kurzer Wackler über den Bildversatz der Kamera (Lage und Blickrichtung bleiben).
func _step_shake(delta: float) -> void:
	if _shake <= 0.0:
		return
	_shake = maxf(_shake - delta, 0.0)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var k := _shake_amp * pow(_shake / SHAKE, 2.0)
	cam.h_offset = sin(_shake * 61.0) * k
	cam.v_offset = sin(_shake * 83.0 + 1.0) * k
