class_name CameraLens
extends Node
## Objektiv mit Tiefen- und Bewegungsunschärfe, nur für Bilder zum Ansehen (Nutzervorgabe: beim Spielen sieht es nicht gut aus):
##  * Fotos des Filmteams (`for_photos`, Camcorder im Boot und Drohne, FilmCam): Regler im F4-Panel „Fotos“.
##  * Filmaufnahmen für die Webseite (`for_film`, nur mit --unschaerfe=TIEFE,BEWEGUNG): folgt der Kamera, die gerade zu sehen ist.
## Nur Optik und nur am Desktop (Forward+): der Browser-Renderer kann beides nicht, dort passiert nichts.
##  * Tiefe: scharf ist der Fahrer. Alle Entfernungen sind Vielfache des Abstands Kamera – Fahrer, wie bei einem echten Objektiv.
##  * Bewegung: scripts/motion_blur.gd, hängt nicht an der Bildrate.

static var PHOTO_BLUR := 0.25         # Tiefenunschärfe der Fotos (0 = aus)
static var PHOTO_FAR := 1.3           # ab so vielen Abständen Kamera – Fahrer wird der Hintergrund weich
static var PHOTO_SOFT := 4.0          # über so viele Abstände nimmt es zu (größer = sanfter)
static var PHOTO_SHUTTER := 3.0       # Belichtung der Fotos in 1/60 s: der Hintergrund zieht mit (0 = aus)
static var PHOTO_FIGURE := 0.25       # davon für den Fahrer selbst (0 = ganz scharf, 1 = verwischt wie der Rest)

const FILM := {"amount": 0.06, "far": 5.0, "soft": 16.0, "near": 0.45, "shutter": 0.5, "figure": 1.0}
const PHOTO_NEAR := 0.45              # näher als dieser Anteil des Abstands wird der Vordergrund weich
const LIMIT := 0.05                   # längster Wischer, Anteil der Bildhöhe
const SAMPLES := 16                   # Schritte je Bildpunkt
const FOCUS_MIN := 1.0                # m: näher stellt es nicht scharf

static var _factor := Vector2(-1.0, -1.0)   # --unschaerfe (-1 = nicht angegeben)
static var _film_far: float = FILM["far"]

var _camera: Camera3D
var _fixed: Camera3D                  # Foto: diese Kamera; Film: null = die gerade sichtbare
var _focus: Callable                  # (Camera3D) -> Vector3: Punkt, der scharf sein soll
var _photo := false
var _attr: CameraAttributesPractical
var _compositor: Compositor
var _effects: Array[CompositorEffect] = []
var _dist := -1.0


static func supported() -> bool:
	return RenderingServer.get_current_rendering_method() == "forward_plus" and RenderingServer.call(&"get_rendering_device") != null


## --unschaerfe=TIEFE,BEWEGUNG[,AB]: Faktoren für Film und Fotos (1,1 = Standard, 0,0 = aus), AB = ab so vielen Abständen wird es im
## Film weich (Standard 5, kleiner = früher). Ohne das Argument gibt es nur die Fotos.
static func set_factor(text: String) -> void:
	var v := text.split_floats(",")
	_factor = Vector2(v[0], v[1] if v.size() > 1 else v[0])
	if v.size() > 2:
		_film_far = maxf(v[2], 1.0)


static func for_photos(cam: Camera3D, focus: Callable) -> void:
	if supported():
		var l := CameraLens.new()
		l._photo = true
		l._fixed = cam
		l._focus = focus
		cam.add_child(l)


static func for_film(parent: Node, focus: Callable) -> void:
	if supported() and maxf(_factor.x, _factor.y) > 0.0:
		var l := CameraLens.new()
		l._focus = focus
		parent.add_child(l)


func _init() -> void:
	process_priority = 200               # erst wenn die Kamera in diesem Bild steht
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	RenderingServer.camera_attributes_set_dof_blur_quality(RenderingServer.DOF_BLUR_QUALITY_HIGH, true)
	RenderingServer.camera_attributes_set_dof_blur_bokeh_shape(RenderingServer.DOF_BOKEH_CIRCLE)
	_attr = CameraAttributesPractical.new()
	for before_water: bool in [true, false]:
		var e: CompositorEffect = load("res://scripts/motion_blur.gd").new()
		e.call("setup", before_water)
		_effects.append(e)
	_compositor = Compositor.new()
	_compositor.compositor_effects = _effects


func _process(delta: float) -> void:
	var cam := _fixed if _fixed else get_viewport().get_camera_3d()
	if cam != _camera:
		if is_instance_valid(_camera):
			_camera.compositor = null
			_camera.attributes = null
		_camera = cam
		_dist = -1.0                     # Schnitt: gleich scharf stellen
		if cam:
			cam.compositor = _compositor
	if cam == null:
		return
	var v := FILM.duplicate()
	v["far"] = _film_far
	v["soft"] *= _film_far / FILM["far"]
	if _photo:
		v = {"amount": PHOTO_BLUR, "far": PHOTO_FAR, "soft": PHOTO_SOFT, "near": PHOTO_NEAR, "shutter": PHOTO_SHUTTER, "figure": PHOTO_FIGURE}
	var f := Vector2(1.0 if _factor.x < 0.0 else _factor.x, 1.0 if _factor.y < 0.0 else _factor.y)
	for e in _effects:
		e.enabled = v["shutter"] * f.y > 0.0
		e.set("delta", delta)
		e.set("shutter", v["shutter"] * f.y)
		e.set("limit", LIMIT)
		e.set("samples", SAMPLES)
		e.set("figure", v["figure"])
	var amount: float = v["amount"] * f.x
	cam.attributes = _attr if amount > 0.0 else null
	if amount <= 0.0:
		return
	var to: Vector3 = _focus.call(cam) - cam.global_position
	var want := maxf(to.dot(-cam.global_basis.z), FOCUS_MIN)
	_dist = want if _dist < 0.0 or _photo else lerpf(_dist, want, 1.0 - exp(-delta * 5.0))
	var vp := cam.get_viewport()
	var high := (vp as Window).size.y if vp is Window else (vp as SubViewport).size.y
	_attr.dof_blur_amount = amount * high / 1080.0          # Godot rechnet in Bildpunkten
	_attr.dof_blur_far_enabled = true
	_attr.dof_blur_far_distance = _dist * v["far"]
	_attr.dof_blur_far_transition = _dist * v["soft"]
	_attr.dof_blur_near_enabled = true
	_attr.dof_blur_near_distance = _dist * v["near"]
	_attr.dof_blur_near_transition = _dist * v["near"] * 0.7
