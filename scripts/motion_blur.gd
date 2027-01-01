extends CompositorEffect
## Bewegungsunschärfe als Bild-Durchgang auf der Grafikkarte (shaders/bewegung.glsl), gebaut von CameraLens. Nur Forward+.
## Ohne class_name und nur per load() geholt: im Browser gibt es die Klassen dafür nicht, das Skript ließe sich dort nicht übersetzen.
## Zwei Effekte teilen sich die Daten: `vor` merkt sich vor dem durchsichtigen Wasser die Entfernung der festen Dinge, der Hauptteil
## läuft nach allem Durchsichtigen, vor Tiefenunschärfe, Glow und Tonwerten.

const KONTEXT := &"bewegung"
const CUT_DIST := 2.5             # m in einem Bild: Kamera ist gesprungen, dieses Bild bleibt scharf
const CUT_ANGLE := 0.5            # rad

var vor := false                  # dieser Effekt ist der Teil vor dem Wasser
var delta := 1.0 / 60.0           # s: Zeit des laufenden Bilds
var shutter := 0.5                # Belichtung in Bildern bei 60 Bildern je Sekunde
var limit := 0.05
var samples := 12
var figure := 1.0                 # Anteil der Belichtung für alles, was sich selbst bewegt (Fahrer)

var _rd: RenderingDevice
var _shader := {}                 # Version -> [Shader, Pipeline]
var _linear: RID
var _nearest: RID
var _last := Transform3D()
var _last_frame := -10


func setup(before_water: bool) -> void:
	vor = before_water
	if vor:
		effect_callback_type = EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT
		access_resolved_depth = true
	else:
		effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	needs_motion_vectors = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd:
		for s: Array in _shader.values():
			_rd.free_rid(s[0])               # die Pipeline geht mit
		for r: RID in [_linear, _nearest]:
			if r.is_valid():
				_rd.free_rid(r)


func _build() -> bool:
	if _rd:
		return not _shader.is_empty()
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		return false
	var file: RDShaderFile = load("res://shaders/bewegung.glsl")
	for v: StringName in ([&"tiefe"] if vor else [&"tempo", &"wischen", &"kopie"]):
		var s := _rd.shader_create_from_spirv(file.get_spirv(v))
		if not s.is_valid():
			_shader.clear()
			return false
		_shader[v] = [s, _rd.compute_pipeline_create(s)]
	var st := RDSamplerState.new()
	_nearest = _rd.sampler_create(st)
	st.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	st.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_linear = _rd.sampler_create(st)
	return true


func _render_callback(_type: int, data: RenderData) -> void:
	if not _build():
		return
	var buf := data.get_render_scene_buffers() as RenderSceneBuffersRD
	var scene := data.get_render_scene_data()
	if buf == null or scene == null:
		return
	var size := buf.get_internal_size()
	if size.x < 8 or size.y < 8:
		return
	var cam := scene.get_cam_transform()
	var proj := scene.get_cam_projection()
	var usage := RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
	if not buf.has_texture(KONTEXT, &"fest"):
		buf.create_texture(KONTEXT, &"fest", RenderingDevice.DATA_FORMAT_R32_SFLOAT, usage, RenderingDevice.TEXTURE_SAMPLES_1, size, 1, 1, true, false)
		buf.create_texture(KONTEXT, &"weg", RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT, usage, RenderingDevice.TEXTURE_SAMPLES_1, size, 1, 1, true, false)
		buf.create_texture(KONTEXT, &"bild", RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT, usage, RenderingDevice.TEXTURE_SAMPLES_1, size, 1, 1, true, false)
	var frame := Engine.get_frames_drawn()
	var rel := _last.affine_inverse() * cam          # Kamera jetzt -> Kamera davor
	var cut := frame - _last_frame > 1 or rel.origin.length() > CUT_DIST or rel.basis.get_rotation_quaternion().get_angle() > CUT_ANGLE
	_last = cam
	_last_frame = frame
	if cut and not vor:
		return
	# Die Matrix kommt schon für die Grafikkarte umgerechnet an (y nach unten, Tiefe 1 = nah, 0 = fern), get_z_near()/get_z_far() stimmen
	# damit nicht
	var near := proj.w.z / (1.0 + proj.z.z)
	var far := proj.w.z / maxf(proj.z.z, 1e-9)
	var b := rel.basis
	var o := rel.origin
	var push := PackedFloat32Array([
		b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z,
		size.x, size.y, absf(proj.x.x), absf(proj.y.y),
		near, far, shutter / 60.0 / maxf(delta, 0.001), limit,
		samples, figure, 0.0, 0.0]).to_byte_array()
	var fest := buf.get_texture(KONTEXT, &"fest")
	if vor:
		_run(&"tiefe", [[buf.get_depth_layer(0), _nearest]], fest, size, push)
		return
	var weg := buf.get_texture(KONTEXT, &"weg")
	var bild := buf.get_texture(KONTEXT, &"bild")
	var color := buf.get_color_layer(0)
	_run(&"tempo", [[buf.get_depth_layer(0), _nearest], [fest, _nearest], [buf.get_velocity_layer(0), _nearest]], weg, size, push)
	_run(&"wischen", [[color, _linear], [weg, _nearest]], bild, size, push)
	_run(&"kopie", [[bild, _nearest]], color, size, push)


func _run(version: StringName, sources: Array, target: RID, size: Vector2i, push: PackedByteArray) -> void:
	var list: Array[RDUniform] = []
	for s: Array in sources:
		var u := RDUniform.new()
		u.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
		u.binding = list.size()
		u.add_id(s[1])
		u.add_id(s[0])
		list.append(u)
	var t := RDUniform.new()
	t.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	t.binding = list.size()
	t.add_id(target)
	list.append(t)
	var uniforms := UniformSetCacheRD.get_cache(_shader[version][0], 0, list)
	var c := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(c, _shader[version][1])
	_rd.compute_list_bind_uniform_set(c, uniforms, 0)
	_rd.compute_list_set_push_constant(c, push, push.size())
	_rd.compute_list_dispatch(c, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
	_rd.compute_list_end()
