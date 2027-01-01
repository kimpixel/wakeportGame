class_name SchokoFx
extends Node3D
## Schoko-See: Streusel, die am Brett hochfliegen, Lutscher am Waldrand, Donuts und Marshmallows am Ufer, Blubbern. Nur Optik und Ton,
## gefahren wird wie auf Wasser (keine Kollision, dieselben Ranglisten). Den Rest rechnen die Shader: See schoko.gdshaderinc, Features
## feature_schoko.gdshaderinc, Eisbecher eisbecher.gdshaderinc. Entsteht erst, wenn das Szenario zum ersten Mal läuft.

static var MARBLE := 1.0        # Marmor aus heller Schokolade und Sahne
static var CREAM := 1.0         # Sahne in der Spur
static var SPRINKLES := 1.0     # Streusel auf dem See
static var FOLDS := 1.0         # Falten der zähen Oberfläche
static var CHIPS := 1.0         # Streusel, die am Brett hochfliegen
static var DRIP := 1.0          # wie weit der Guss an den Features herunterläuft
static var SOUND := 1.0         # Blubbern

const BLUBB := Vector2(0.9, 3.2)      # s zwischen zwei Blasen beim Fahren
const AREA := Rect2(-170.0, -330.0, 300.0, 400.0)

var weather: Weather
var water: Water
var terrain: Terrain
var buoys: TurnBuoys
var sfx: Sfx
var riders: Array[Rider] = []

var active := false
var _deko: Node3D
var _chips: Array[CPUParticles3D] = []
var _chip_mat: StandardMaterial3D
var _next_blubb := 1.0
var _zufall := RandomNumberGenerator.new()     # eigener Zufall: der gemeinsame steuert auch den NPC-Fahrer
var _look := []


## F4-Panel: die Werte holt sich _process.
static func debug_changed() -> void:
	pass


## Weather.changed (im Übergang in der Mitte).
func apply_season(w: Weather) -> void:
	var on := w.schoko > 0.0
	if on and _deko == null:
		_build()
	if on != active:
		active = on
		buoys.set_schoko(on)
		sfx.set_schoko(on)
		_look = []
	if _deko == null:
		return
	_deko.visible = on
	for c in _chips:
		c.emitting = false
	_chip_mat.albedo_color = Color.WHITE * lerpf(0.25, 1.0, w.lum)


func _build() -> void:
	_deko = Node3D.new()
	add_child(_deko)
	var rng := RandomNumberGenerator.new()
	rng.seed = 707
	_build_lollis(rng)
	_build_ufer(rng)
	var stick := CapsuleMesh.new()
	stick.radius = 0.16
	stick.height = 1.0
	stick.radial_segments = 6
	stick.rings = 2
	_chip_mat = StandardMaterial3D.new()
	_chip_mat.vertex_color_use_as_albedo = true
	_chip_mat.vertex_color_is_srgb = true
	_chip_mat.roughness = 0.3
	stick.material = _chip_mat
	var bunt := Gradient.new()
	bunt.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	bunt.offsets = PackedFloat32Array([0.0, 0.17, 0.33, 0.5, 0.67, 0.83])
	bunt.colors = PackedColorArray([Color(0.93, 0.2, 0.3), Color(0.98, 0.72, 0.15), Color(0.3, 0.75, 0.4), Color(0.25, 0.58, 0.9), Color(0.95, 0.5, 0.75), Color(0.98, 0.96, 0.92)])
	for r in riders:
		var c := CPUParticles3D.new()
		c.mesh = stick
		c.amount = 70
		c.lifetime = 0.9
		c.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		c.emission_box_extents = Vector3(0.5, 0.02, 0.5)
		c.spread = 40.0
		c.gravity = Vector3(0.0, -9.8, 0.0)
		c.angle_max = 360.0
		c.particle_flag_rotate_y = true
		c.angular_velocity_min = -500.0
		c.angular_velocity_max = 500.0
		c.scale_amount_min = 0.03
		c.scale_amount_max = 0.055
		c.color_initial_ramp = bunt
		c.local_coords = false
		c.emitting = false
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(c)
		_chips.append(c)
		r.body_splashed.connect(func(k: float) -> void:
			if active and r.visible and not r.is_npc:
				sfx.blubb(0.5 + 0.5 * k))


func _mat(art: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/zuckerzeug.gdshader")
	m.set_shader_parameter("art", art)
	return m


func _streu(mesh: Mesh, art: int, pts: Array[Transform3D]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = pts.size()
	for i in pts.size():
		mm.set_instance_transform(i, pts[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _mat(art)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_deko.add_child(mi)


## Riesige Lutscher vor dem Waldrand, nicht am Strand.
func _build_lollis(rng: RandomNumberGenerator) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var kopf := SphereMesh.new()
	kopf.radius = 0.9
	kopf.height = 1.8
	kopf.radial_segments = 28
	kopf.rings = 10
	st.append_from(kopf, 0, Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.24)), Vector3(0.0, 3.0, 0.0)))
	var stiel := CylinderMesh.new()
	stiel.top_radius = 0.055
	stiel.bottom_radius = 0.055
	stiel.height = 3.0
	stiel.radial_segments = 8
	stiel.rings = 0
	st.append_from(stiel, 0, Transform3D(Basis(), Vector3(0.0, 0.7, 0.0)))
	var mesh := st.commit()
	var pts: Array[Transform3D] = []
	for k in 9000:
		if pts.size() >= 90:
			break
		var x := rng.randf_range(AREA.position.x, AREA.end.x)
		var z := rng.randf_range(AREA.position.y, AREA.end.y)
		if not Geo.in_area(x, z) or Geo.height(x, z) < 0.25 or terrain.at_beach(x, z):
			continue
		if not terrain.near_water(x, z, 6.0) or not terrain.forest_near(x, z):
			continue
		var g := rng.randf_range(0.9, 1.9)
		var b := Basis(Vector3.UP, atan2(0.0 - x, -130.0 - z) + rng.randf_range(-0.6, 0.6)) * Basis(Vector3.BACK, rng.randf_range(-0.16, 0.16))      # zum See gedreht
		pts.append(Transform3D(b * Basis.from_scale(Vector3.ONE * g), Vector3(x, Geo.height(x, z), z)))
	_streu(mesh, 0, pts)


## Donuts und Marshmallows im Uferstreifen, nie auf oder zwischen den Bahnen (wie die Eisschollen in Wildlife._build_ice).
func _build_ufer(rng: RandomNumberGenerator) -> void:
	var donut := TorusMesh.new()
	donut.inner_radius = 0.22
	donut.outer_radius = 0.72
	donut.rings = 28
	donut.ring_segments = 14
	var mallow := CylinderMesh.new()
	mallow.top_radius = 0.27
	mallow.bottom_radius = 0.3
	mallow.height = 0.46
	mallow.radial_segments = 18
	mallow.rings = 1
	var ringe: Array[Transform3D] = []
	var speck: Array[Transform3D] = []
	for k in 9000:
		if ringe.size() >= 55 and speck.size() >= 110:
			break
		var x := rng.randf_range(-140.0, 80.0)
		var z := rng.randf_range(-300.0, 40.0)
		if x > -18.0 and x < 52.0 and z < 10.0:
			continue
		if not Lake.in_lake(x, z, 0.5) or Lake.in_lake(x, z, 7.0) or terrain.at_beach(x, z):
			continue
		var dreh := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.14, 0.14))
		if k % 3 == 0 and ringe.size() < 55:
			ringe.append(Transform3D(dreh * Basis.from_scale(Vector3.ONE * rng.randf_range(0.8, 1.5)), Vector3(x, 0.07, z)))
		elif speck.size() < 110:
			speck.append(Transform3D(dreh * Basis(Vector3.BACK, PI * 0.5 if rng.randf() < 0.4 else 0.0) * Basis.from_scale(Vector3.ONE * rng.randf_range(0.8, 1.7)), Vector3(x, 0.08, z)))
	_streu(donut, 1, ringe)
	_streu(mallow, 2, speck)


func _process(delta: float) -> void:
	if not active:
		return
	var look := [MARBLE, CREAM, SPRINKLES, FOLDS, DRIP]
	if look != _look:
		_look = look
		water.set_schoko_look(Vector4(MARBLE, CREAM, SPRINKLES, FOLDS))
		FeaturePart.set_drip(DRIP)
	for i in riders.size():
		var r := riders[i]
		var tempo := r.horizontal_speed()
		# nur wo das Brett wirklich im See liegt, nicht auf Features oder im Becken
		var im_see := r.mode == Rider.Mode.WATER and r.pos.y < 0.2 and tempo > 2.5 and r.is_visible_in_tree() and CHIPS > 0.0
		var c := _chips[i]
		c.emitting = im_see
		if im_see:
			c.global_position = r.visual_position() + Vector3(0.0, 0.03, 0.0)
			var v := Vector3(r.vel.x, 0.0, r.vel.z)
			c.direction = (v.normalized() * 0.5 + Vector3.UP).normalized()
			c.initial_velocity_min = 0.5 + tempo * 0.08
			c.initial_velocity_max = (1.3 + tempo * 0.28) * lerpf(0.8, 1.5, clampf(r.spray_strength, 0.0, 1.0))
			c.scale_amount_max = 0.055 * CHIPS
			if not r.is_npc:
				_next_blubb -= delta * clampf(tempo / 8.0, 0.3, 1.3)
				if _next_blubb <= 0.0:
					_next_blubb = _zufall.randf_range(BLUBB.x, BLUBB.y)
					sfx.blubb(_zufall.randf_range(0.0, 0.4))
