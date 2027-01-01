class_name EisFx
extends Node3D
## Nikolaus-Session: Treibeis auf dem See, Eissplitter am Brett, Eiszapfen an den Features, Knacken. Nur Optik und Ton, gefahren wird wie auf
## Wasser (keine Kollision, dieselben Ranglisten). Das Eis selbst rechnen die Shader: See eis.gdshaderinc, Features feature_eis.gdshaderinc.
## Entsteht erst, wenn das Szenario zum ersten Mal läuft, sonst kostet es nichts.

static var COVER := 1.0         # wie dicht das Treibeis liegt
static var SNOW := 1.0          # Schnee auf den Schollen
static var CHANNEL := 1.0       # wie weit das Brett die Rinne aufbricht
static var BRASH := 1.0         # Eissplitter im offenen Wasser
static var CHIPS := 1.0         # Splitter, die am Brett hochfliegen
static var SOUND := 1.0         # Knirschen und Knacken

const CRACK := Vector2(0.5, 2.2)      # s zwischen zwei Brüchen beim Fahren
const SING := Vector2(16.0, 40.0)     # s zwischen zwei fernen Spannungsrissen
const CHIP_N := 90

var weather: Weather
var water: Water
var sfx: Sfx
var riders: Array[Rider] = []

var active := false
var _chips: Array[CPUParticles3D] = []
var _chip_mat: StandardMaterial3D
var _next_crack := 1.0
var _next_sing := 8.0
var _look := []


## F4-Panel: die Werte holt sich _process.
static func debug_changed() -> void:
	pass


## Weather.changed (im Übergang in der Mitte).
func apply_season(w: Weather) -> void:
	var on := w.eis > 0.0
	if on and _chips.is_empty():
		_build()
	if on != active:
		active = on
		FeaturePart.set_icy(on)
		sfx.set_eis(on)
		_look = []
	if _chips.is_empty():
		return
	for c in _chips:
		c.emitting = false
	_chip_mat.albedo_color = Color(0.72, 0.84, 0.9) * lerpf(0.25, 1.0, w.lum)


func _build() -> void:
	# ein Splitter: flaches, schiefes Dreieck mit Dicke
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var o: Array[Vector3] = [Vector3(-0.5, 0.09, -0.3), Vector3(0.55, 0.05, -0.15), Vector3(-0.05, 0.1, 0.5)]
	var u: Array[Vector3] = [Vector3(-0.42, -0.08, -0.36), Vector3(0.48, -0.1, -0.1), Vector3(0.0, -0.07, 0.42)]
	st.set_smooth_group(0xFFFFFFFF)
	for k: Vector3 in [o[0], o[1], o[2], u[0], u[2], u[1]]:
		st.add_vertex(k)
	for i in 3:
		var j := (i + 1) % 3
		for k: Vector3 in [o[i], u[i], o[j], o[j], u[i], u[j]]:
			st.add_vertex(k)
	st.generate_normals()
	_chip_mat = StandardMaterial3D.new()
	_chip_mat.roughness = 0.12
	_chip_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh := st.commit()
	mesh.surface_set_material(0, _chip_mat)
	for r in riders:
		var c := CPUParticles3D.new()
		c.mesh = mesh
		c.amount = CHIP_N
		c.lifetime = 0.85
		c.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		c.emission_box_extents = Vector3(0.55, 0.02, 0.55)
		c.spread = 42.0
		c.gravity = Vector3(0.0, -9.8, 0.0)
		c.angle_max = 360.0
		c.particle_flag_rotate_y = true
		c.angular_velocity_min = -700.0
		c.angular_velocity_max = 700.0
		c.scale_amount_min = 0.018
		c.scale_amount_max = 0.085
		c.local_coords = false
		c.emitting = false
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(c)
		_chips.append(c)
		r.body_splashed.connect(func(k: float) -> void:
			if active and r.visible and not r.is_npc:
				sfx.ice_crack(0.5 + 0.5 * k))


func _process(delta: float) -> void:
	if _chips.is_empty():
		return
	var look := [COVER, SNOW, CHANNEL, BRASH]
	if active and look != _look:
		_look = look
		water.set_eis_look(Vector4(COVER, SNOW, CHANNEL, BRASH))
	if not active:
		return
	for i in riders.size():
		var r := riders[i]
		var tempo := r.horizontal_speed()
		# nur wo das Brett wirklich im See liegt, nicht auf Features oder im Becken
		var im_eis := r.mode == Rider.Mode.WATER and r.pos.y < 0.2 and tempo > 2.5 and r.is_visible_in_tree() and CHIPS > 0.0
		var c := _chips[i]
		c.emitting = im_eis
		if im_eis:
			c.global_position = r.visual_position() + Vector3(0.0, 0.03, 0.0)
			var v := Vector3(r.vel.x, 0.0, r.vel.z)
			c.direction = (v.normalized() * 0.55 + Vector3.UP).normalized()
			c.initial_velocity_min = 0.6 + tempo * 0.08
			c.initial_velocity_max = (1.4 + tempo * 0.3) * lerpf(0.8, 1.5, clampf(r.spray_strength, 0.0, 1.0))
			c.scale_amount_max = 0.085 * CHIPS
			if not r.is_npc:
				_next_crack -= delta * clampf(tempo / 8.0, 0.3, 1.3)
				if _next_crack <= 0.0:
					_next_crack = randf_range(CRACK.x, CRACK.y)
					sfx.ice_crack(randf_range(0.0, 0.45))
	_next_sing -= delta
	if _next_sing <= 0.0:
		_next_sing = randf_range(SING.x, SING.y)
		sfx.ice_sing()
