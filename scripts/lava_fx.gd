class_name LavaFx
extends Node3D
## Szenario „Lava“ („Der Boden ist Lava“): alles, was brennt, glüht und zischt. Nur Optik und Ton, gefahren wird wie auf Wasser.
## Den See selbst rechnet der Wasser-Shader (lava_see), Himmel und Vulkan sky.gdshader, Licht und Asche Weather. Hier: Flammen am
## Waldrand (ein MultiMesh, ein Zeichenaufruf), aufsteigende Glut, Qualm am gestürzten Fahrer, Zischen und das Grollen des Feuers.
## Entsteht erst, wenn das Szenario zum ersten Mal läuft, sonst kostet es nichts.

static var CRACKS := 1.0        # wie hoch die Schmelze in den Spalten steht
static var DEPTH := 0.5         # Tiefe der Spalten (Parallaxe, Schlagschatten)
static var TRAIL := 1.0         # Glut in der Spur hinter dem Brett
static var BUBBLES := 1.0       # platzende Blasen
static var BRIGHT := 1.0        # Helligkeit der Glut
static var GLOW := 1.0          # Ausstrahlen (Glow, Desktop ab Mittel)
static var LIGHT := 1.0         # Schein des Sees von unten auf Fahrer und Bäume
static var FLAMES := 1.0        # Helligkeit der Flammen
static var FLAME_SIZE := 1.0
static var SMOKE := 1.0         # Rauch über dem See, in dem Flammen und Sonne leuchten (volumetrisch, Desktop ab Mittel)
static var FIRELIGHT := 1.0     # Licht der Flammen auf Bäume, Wasser und Rauch

const FLAME_STEP := 5.0         # m Raster der Flammen am Waldrand
const FLAME_N := [90, 180, 300] # höchstens so viele je Grafikstufe
const AREA := Rect2(-75.0, -265.0, 190.0, 320.0)   # Spiel-x, z: rund um beide Bahnen
const SMOKE_AFTER := 5.0        # s qualmt man nach dem Aufstehen noch
const RUMBLE := Vector2(14.0, 32.0)   # s zwischen zwei Ausbrüchen, die man hört
const LIGHTS := 12              # Feuerstellen mit eigenem Licht (nur Desktop, ohne Schatten)
const LIGHT_GAP := 24.0         # m Abstand dazwischen

var weather: Weather
var water: Water
var terrain: Terrain
var sfx: Sfx
var riders: Array[Rider] = []

var active := false
var quality := 2
var _flames: MultiMeshInstance3D
var _flame_mat: ShaderMaterial
var _embers: CPUParticles3D
var _smoke: Array[CPUParticles3D] = []
var _hot: Array[float] = []
var _next_rumble := 6.0
var _look := []
var _lights: Array[OmniLight3D] = []
var _t := 0.0


## F4-Panel: Glow, Schein und Rauch stehen in Weather.
static func debug_changed() -> void:
	Weather.debug_changed()


## Weather.changed (im Übergang in der Mitte).
func apply_season(w: Weather) -> void:
	active = w.lava > 0.0
	FeaturePart.set_hot(active or w.schoko > 0.0 or w.weltall > 0.0)         # auch Schoko-See und Weltraum tauschen Ball, Pool-Anstrich und Stahl-Rail
	if active and _embers == null:
		_build()
	if _embers == null:
		return
	_embers.emitting = active
	if active:
		_flames.visible = true
		_look = []                                       # Karten neu setzen (im Browser teilt sie sich den Platz mit dem Eis)
	for l in _lights:
		l.visible = active
	sfx.set_lava(active)
	for i in _smoke.size():
		if not active:
			_hot[i] = 0.0
			_smoke[i].emitting = false


func set_quality(q: int) -> void:
	quality = clampi(q, 0, 2)
	if _flames:
		_flames.multimesh.visible_instance_count = mini(FLAME_N[quality], _flames.multimesh.instance_count)


func _build() -> void:
	var t0 := Time.get_ticks_msec()
	_build_flames()
	# Glut steigt aus der Lava auf und treibt mit dem Wind davon
	var compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	_embers = CPUParticles3D.new()
	_embers.amount = 90 if compat else 260
	_embers.lifetime = 4.5
	_embers.preprocess = 4.5
	_embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_embers.emission_box_extents = Vector3(22.0, 0.3, 22.0)
	_embers.direction = Vector3(0.35, 1.0, 0.15)
	_embers.spread = 35.0
	_embers.initial_velocity_min = 0.5
	_embers.initial_velocity_max = 1.9
	_embers.gravity = Vector3(0.25, 0.25, 0.1)
	_embers.scale_amount_min = 0.35
	_embers.scale_amount_max = 1.0
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.0))
	c.add_point(Vector2(0.1, 1.0))
	c.add_point(Vector2(1.0, 0.0))
	_embers.scale_amount_curve = c
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	g.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	_embers.color_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 0.07
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/funke.gdshader")
	m.render_priority = 11
	q.material = m
	_embers.mesh = q
	_embers.local_coords = false
	_embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_embers)
	for i in riders.size():
		var r := riders[i]
		var s := _smoke_emitter()
		add_child(s)
		_smoke.append(s)
		_hot.append(0.0)
		r.body_splashed.connect(func(k: float) -> void:
			if active and r.visible:
				_hot[i] = SMOKE_AFTER
				if not r.is_npc:
					sfx.sizzle(k))
	print("LAVA aufgebaut: %d Flammen, %d ms" % [_flames.multimesh.instance_count, Time.get_ticks_msec() - t0])


## Flammen stehen am Waldrand zum See hin, nicht am Strand der Startmasten. Fester Zufall: immer dieselben Stellen.
func _build_flames() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 79
	var places: Array[Transform3D] = []
	var x := AREA.position.x
	while x < AREA.end.x:
		var z := AREA.position.y
		while z < AREA.end.y:
			var p := Vector2(x + rng.randf_range(-2.0, 2.0), z + rng.randf_range(-2.0, 2.0))
			var w := rng.randf_range(2.6, 5.2)
			var h := rng.randf_range(6.0, 13.0)
			z += FLAME_STEP
			if not Geo.in_area(p.x, p.y) or Geo.height(p.x, p.y) < 0.15 or terrain.at_beach(p.x, p.y):
				continue
			if not terrain.near_water(p.x, p.y, 12.0) or not terrain.forest_near(p.x, p.y):
				continue
			places.append(Transform3D(Basis.from_scale(Vector3(w, h, w)), Vector3(p.x, Geo.height(p.x, p.y) - 0.2, p.y)))
		x += FLAME_STEP
	for i in range(places.size() - 1, 0, -1):            # gemischt: niedrige Grafikstufen lassen gleichmäßig welche weg
		var j := rng.randi_range(0, i)
		var t := places[i]
		places[i] = places[j]
		places[j] = t
	places.resize(mini(places.size(), FLAME_N[2]))
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		_build_lights(places)
	places = _palm_flames(rng) + places                  # vorne = auf jeder Grafikstufe
	var nz := FastNoiseLite.new()
	nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nz.frequency = 0.03
	nz.fractal_octaves = 3
	nz.seed = 5
	var tex := NoiseTexture2D.new()
	tex.width = 128
	tex.height = 128
	tex.seamless = true
	tex.generate_mipmaps = true
	tex.noise = nz
	_flame_mat = ShaderMaterial.new()
	_flame_mat.shader = preload("res://shaders/flamme.gdshader")
	_flame_mat.set_shader_parameter("rauschen", tex)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.center_offset = Vector3(0.0, 0.5, 0.0)
	quad.material = _flame_mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = places.size()
	for i in places.size():
		mm.set_instance_transform(i, places[i])
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf_range(0.75, 1.25), 0.0, 0.0))
	_flames = MultiMeshInstance3D.new()
	_flames.multimesh = mm
	_flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flames.extra_cull_margin = 14.0
	add_child(_flames)
	set_quality(quality)


## Die Palmen am Strand brennen wie Fackeln (Lage aus dem Blender-Master).
func _palm_flames(rng: RandomNumberGenerator) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var scene := (load("res://assets/buildings/strand/palme.glb") as PackedScene).instantiate()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/buildings/strand/palme.json"))
	for it: Dictionary in data["items"]:
		var mi := scene.find_child(it["model"], true, false) as MeshInstance3D
		if mi == null:
			continue
		var h := mi.mesh.get_aabb().end.y * float(it.get("scale", 1.0))
		var p := BeachProps.place(it).origin
		out.append(Transform3D(Basis.from_scale(Vector3(h * 0.5, h * 1.1, h * 0.5) * rng.randf_range(0.85, 1.1)), p + Vector3(0.0, h * 0.62, 0.0)))
	scene.free()
	return out


func _build_lights(places: Array[Transform3D]) -> void:
	for t in places:
		if _lights.size() >= LIGHTS:
			return
		var p := t.origin + Vector3(0.0, 4.0, 0.0)
		if _lights.any(func(o: OmniLight3D) -> bool: return o.position.distance_to(p) < LIGHT_GAP):
			continue
		var l := OmniLight3D.new()
		l.shadow_contact_shadows_allow = false
		l.position = p
		l.light_color = Color(1.0, 0.42, 0.12)
		l.omni_range = 24.0
		l.omni_attenuation = 1.3
		l.light_specular = 0.3
		l.light_volumetric_fog_energy = 5.0
		l.distance_fade_enabled = true
		l.distance_fade_begin = 110.0
		l.distance_fade_length = 40.0
		add_child(l)
		_lights.append(l)


## Qualm vom Fahrer, solange er in der Lava liegt und noch ein paar Sekunden danach.
func _smoke_emitter() -> CPUParticles3D:
	var s := CPUParticles3D.new()
	s.amount = 40
	s.lifetime = 2.2
	s.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	s.emission_sphere_radius = 0.28
	s.direction = Vector3(0.3, 1.0, 0.1)
	s.spread = 18.0
	s.gravity = Vector3(0.4, 0.5, 0.15)
	s.initial_velocity_min = 0.5
	s.initial_velocity_max = 1.1
	s.angle_max = 360.0
	s.angular_velocity_min = -40.0
	s.angular_velocity_max = 40.0
	s.scale_amount_min = 0.35
	s.scale_amount_max = 0.65
	var c := Curve.new()
	c.max_value = 3.0
	c.add_point(Vector2(0.0, 0.5))
	c.add_point(Vector2(1.0, 2.6))
	s.scale_amount_curve = c
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.45, 0.2, 0.0))
	g.set_color(1, Color(0.25, 0.22, 0.22, 0.0))
	g.add_point(0.1, Color(0.7, 0.4, 0.3, 0.55))
	g.add_point(0.4, Color(0.3, 0.26, 0.26, 0.4))
	s.color_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	q.material = StrikeFx.puff_mat(12, 0.3)
	s.mesh = q
	s.local_coords = false
	s.emitting = false
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return s


func _process(delta: float) -> void:
	if _embers == null:
		return
	var look := [DEPTH, CRACKS, TRAIL, BUBBLES, BRIGHT, FLAMES, FLAME_SIZE]
	if look != _look:
		_look = look
		water.set_lava_look(Vector4(CRACKS, TRAIL, BUBBLES, BRIGHT), DEPTH)
		_flame_mat.set_shader_parameter("staerke", FLAMES)
		_flame_mat.set_shader_parameter("masse", FLAME_SIZE)
	if not active:
		if _flames.visible and weather.lava_look() <= 0.0:
			_flames.visible = false
		return
	var cam := get_viewport().get_camera_3d()
	if cam:
		var v := -cam.global_basis.z
		_embers.global_position = Vector3(cam.global_position.x, 0.2, cam.global_position.z) + Vector3(v.x, 0.0, v.z).normalized() * 12.0
	for i in riders.size():
		var r := riders[i]
		# im See (nicht auf einem Feature oder Steg) liegen oder schwimmen = heiß, auch beim Einsinken und beim Wasserstart
		if r.mode == Rider.Mode.CRASHED and r.pos.y < 0.5:
			_hot[i] = SMOKE_AFTER
		_hot[i] = maxf(_hot[i] - delta, 0.0)
		_smoke[i].emitting = _hot[i] > 0.0 and r.is_visible_in_tree()
		if _smoke[i].emitting:
			_smoke[i].global_position = r.visual_position() + Vector3(0.0, 0.35 if r.mode == Rider.Mode.CRASHED else 0.8, 0.0)
	_t += delta
	for i in _lights.size():                             # flackert weich, kein Blitzen
		_lights[i].light_energy = (3.2 + 0.7 * sin(_t * 3.1 + i * 1.7) + 0.5 * sin(_t * 5.3 + i * 2.9)) * FIRELIGHT * weather.lava_look()
	_next_rumble -= delta
	if _next_rumble <= 0.0:
		_next_rumble = randf_range(RUMBLE.x, RUMBLE.y)
		sfx.eruption()
		weather.erupt()
