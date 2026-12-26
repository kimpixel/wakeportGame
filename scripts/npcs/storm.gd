class_name Storm
extends Node3D
## Gewitter (Szenario "Gewitter – YOLO", nie gewürfelt): alle 1–5 s schlägt ein Blitz ganz in der Nähe ein, rundum
## (vorne, hinten, links, rechts), dazu ab und zu einer in der Ferne (See, Wald). Ganz selten trifft es den
## Fahrer selbst: Sturz "Vom Blitz getroffen!" und der geheime Erfolg "Blitzableiter" (struck). Riskantes Spiel – YOLO.
## Licht: Weather.flash, Donner: Sfx.thunder (kommt mit Schallgeschwindigkeit).

signal struck                        # Fahrer wurde getroffen

const EVERY := Vector2(1.0, 5.0)     # s zwischen zwei nahen Einschlägen
const NEAR := Vector2(6.0, 32.0)     # m Abstand zum Fahrer
const FAR_EVERY := Vector2(4.0, 10.0)   # s zwischen zwei fernen Blitzen
const HIT_CHANCE := 0.0075           # Anteil Volltreffer der nahen (im Schnitt etwa alle 7–8 Minuten)
const HIT_MIN_GAP := 90.0            # s: frühestens so lange nach Spielbeginn bzw. dem letzten Treffer
const SHAKE := 0.35                  # s: Kamera wackelt beim nahen Einschlag kurz

var weather: Weather
var sfx: Sfx
var water: Water
var player: Rider
var active := false
var auto := true                     # Test --blitz-at: keine zufälligen Blitze dazwischen

var _next := 3.0
var _next_far := 6.0
var _quiet := 0.0                    # s seit dem letzten Blitz (nie zwei Lichtblitze dicht hintereinander)
var _since_hit := 0.0
var _fx: Array[StrikeFx] = []        # abwechselnd benutzt
var _shake := 0.0                    # s Rest
var _shake_amp := 0.0
var _warm_in := -1.0                 # s bis zum unsichtbaren Vorab-Zeichnen (Shader)


func _ready() -> void:
	for k in 6:
		var f := StrikeFx.new()
		add_child(f)
		_fx.append(f)


## Weather.changed: nur im Gewitter.
func apply_season(w: Weather) -> void:
	if w.storm > 0.0 and not active:
		_warm_in = 0.5
	active = w.storm > 0.0
	_since_hit = 0.0


func _process(delta: float) -> void:
	for f in _fx:
		f.step(delta)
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
	var pp := player.pos
	if _next <= 0.0 and _quiet > 0.9:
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


## Einschlag beim Fahrer: Abstand in m, Winkel zur Fahrtrichtung in rad (0 = voraus; auch Test --blitz-at).
func strike_ahead(dist: float, angle := 0.0) -> void:
	var dir := Vector3(player.vel.x, 0.0, player.vel.z)
	dir = dir.normalized() if dir.length() > 1.0 else Vector3(-sin(player.yaw), 0.0, -cos(player.yaw))
	strike(player.pos + dir.rotated(Vector3.UP, angle) * dist, false)


## Ein Blitz an der Stelle (Boden/Wasser bzw. Fahrer): Optik StrikeFx, Himmel, Wasser, Donner, Kamera-Wackler.
func strike(at: Vector3, hit: bool) -> void:
	_quiet = 0.0
	var dist := Vector2(at.x - player.pos.x, at.z - player.pos.z).length() if player else 100.0
	var on_water := Geo.in_area(at.x, at.z) and Geo.height(at.x, at.z) < -0.1
	if on_water and not hit:
		if water.features and dist < 200.0:
			at = water.features.push_out(at, 1.5)         # neben ein Feature, nicht hinein
		at.y = water.ambient(at.x, at.z, water.sim_time)
	elif not hit and dist < 60.0:
		at.y = maxf(Geo.height(at.x, at.z), 0.0)
	var f := _fx[0]                                       # der am längsten unbenutzte steht vorne
	for g in _fx:
		if not g.busy():
			f = g
			break
	_fx.erase(f)
	_fx.append(f)
	f.start(at, dist, on_water)
	if on_water and dist < 220.0:
		water.strike(at, 1.0)
	var cam := get_viewport().get_camera_3d()
	if weather:
		var from := cam.global_position if cam else player.pos
		weather.flash(clampf(1.1 - dist / 600.0, 0.25, 1.0), (at + Vector3.UP * StrikeFx.CLOUD_Y * 0.6 - from).normalized())
	if sfx:
		sfx.thunder(dist)
	if dist < 45.0:
		_shake = SHAKE
		_shake_amp = 0.16 * (1.0 - dist / 60.0)
	print("BLITZ dist %.1f wasser %s bei %.1f/%.1f/%.1f" % [dist, on_water, at.x, at.y, at.z])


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
