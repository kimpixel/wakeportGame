class_name FilmCam
extends Node
## Kamera des Filmteams in den Challenges (Boot: Camcorder der Kamerafrau, Drohne: Action-Kamera der
## FPV-Drohne). Während eines Versuchs drückt sie an den besten Stellen ab (Absprung, höchster Punkt,
## Landung, auf dem Slider); die Fotos eines gewerteten Versuchs zeigt das Ergebnisfenster.
## Kein Livebild während der Fahrt (Nutzervorgabe).
## Eigener SubViewport mit eigener Kamera in derselben Welt (rendert nur, solange das Filmteam da ist).

const RES := Vector2i(480, 270)  # Auflösung der Fotos
const PHOTO_GAP := 0.3           # s Mindestabstand zwischen zwei Fotos
const TAKEOFF_SHOT := 0.12       # s nach dem Absprung abdrücken
const LAND_SHOT := 0.12          # s nach der Landung abdrücken ...
const LAND_MIN_AIR := 0.45       # ... wenn man so lange in der Luft war
const MAX_PHOTOS := 3            # so viele Fotos zeigt das Ergebnis
const SLIDE_SHOT := 0.35         # s auf dem Slider, dann abdrücken
const FRAME := 2.6               # Bildhöhe (m) am Fahrer – Zoom passt sich der Entfernung an (Fahrer bildfüllend)

static var save_dir := ""        # Test: Fotos dort als PNG speichern (--fotos)

var crew: FilmCrew
var recording := false
var photos: Array[Texture2D] = []

var _vp: SubViewport
var _cam: Camera3D
var _live := false                # Filmteam da, Kamera läuft
var _t := 0.0
var _last_shot := -99.0
var _prev_vy := 0.0
var _slide_t := 0.0
var _air_t := 0.0
var _land_t := -1.0
var _look := Vector3.ZERO


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS     # Kamera folgt auch im Countdown (Pause)


func _ready() -> void:
	_vp = SubViewport.new()
	_vp.size = RES
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_vp.msaa_3d = get_viewport().msaa_3d
	add_child(_vp)
	_cam = Camera3D.new()
	_cam.near = 0.2
	_cam.far = 1500.0
	_cam.current = true
	_vp.add_child(_cam)
	CameraLens.for_photos(_cam, func(_c: Camera3D) -> Vector3: return crew.game.rider.visual_position() + Vector3.UP * 0.9)


func _set_live(on: bool) -> void:
	_live = on
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED


## Filmteam ist da (Boot oder Drohne) bzw. weg.
func set_source(mode: String) -> void:
	var on := mode == "boat" or mode == "drone"
	_set_live(on)
	if not on:
		recording = false
	else:
		_update_cam(0.0, true)


## Versuch läuft (nach GO): Fotos sammeln.
func begin() -> void:
	recording = _live
	photos.clear()
	_last_shot = -99.0
	_slide_t = 0.0
	_prev_vy = 0.0
	_air_t = 0.0
	_land_t = -1.0


## Versuch gewertet: Fotos fürs Ergebnis (gibt es noch keins, jetzt eins).
func finish() -> Array[Texture2D]:
	if recording and photos.is_empty():
		_shoot()
	recording = false
	return photos.slice(-MAX_PHOTOS)


func stop_recording() -> void:
	recording = false


func _process(delta: float) -> void:
	_t += delta
	if _live:
		_update_cam(delta, false)


func _physics_process(delta: float) -> void:
	if not recording or get_tree().paused:
		return
	var r: Rider = crew.game.rider
	if r.mode == Rider.Mode.CRASHED:
		return
	# Sprung als Serie: Absprung, höchster Punkt, Landung (Landung nur nach echtem Flug)
	if r.mode == Rider.Mode.AIR:
		_air_t += delta
		if _air_t - delta < TAKEOFF_SHOT and _air_t >= TAKEOFF_SHOT:
			_shoot()
		if _prev_vy > 0.0 and r.vel.y <= 0.0:          # höchster Punkt
			_shoot()
		_prev_vy = r.vel.y
	else:
		if _air_t > LAND_MIN_AIR:
			_land_t = LAND_SHOT
		_air_t = 0.0
		_prev_vy = 0.0
	if _land_t >= 0.0:
		_land_t -= delta
		if _land_t < 0.0:
			_shoot()
	if r.is_sliding():
		_slide_t += delta
		if _slide_t - delta < SLIDE_SHOT and _slide_t >= SLIDE_SHOT:
			_shoot()
	else:
		_slide_t = 0.0


## Abdrücken: aktuelles Bild der Filmkamera als Foto.
func _shoot() -> Texture2D:
	if _t - _last_shot < PHOTO_GAP:
		return null
	if DisplayServer.get_name() == "headless":       # ohne Grafik gibt es kein Bild
		return null
	var img := _vp.get_texture().get_image()
	if img == null or img.is_empty():
		return null
	_last_shot = _t
	var tex := ImageTexture.create_from_image(img)
	photos.append(tex)
	if save_dir != "":
		img.save_png(save_dir.path_join("foto_%d.png" % photos.size()))
	if crew.game._test_log:
		print("FOTO %d (%.1f s)" % [photos.size(), _t])
	return tex



## Kamera auf Boot bzw. Drohne setzen und weich auf den Fahrer richten.
func _update_cam(delta: float, snap: bool) -> void:
	var r: Rider = crew.game.rider
	var target := r.pos + Vector3(0, 0.9, 0)
	target.y = maxf(target.y, 0.6)
	var from := crew.camera_origin()
	# eng gezoomt: Blick fest auf dem Fahrer (nur die Höhe weich, sonst hängt das Bild hinterher)
	if snap:
		_look = target
	else:
		_look = Vector3(target.x, lerpf(_look.y, target.y, clampf(delta * 10.0, 0.0, 1.0)), target.z)
	if from.distance_to(_look) < 0.5:
		return
	_cam.global_transform = Transform3D(Basis.looking_at(_look - from, Vector3.UP), from)
	var d := from.distance_to(_look)
	_cam.fov = clampf(rad_to_deg(2.0 * atan(FRAME * 0.5 / d)), 6.0, 70.0)   # Fahrer füllt das Bild
	if crew.mode == "drone":
		_cam.rotate_object_local(Vector3.FORWARD, crew.drone_roll())   # FPV: Bild kippt mit der Drohne
