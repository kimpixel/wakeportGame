class_name MastStrike
extends Node3D
## Blitz in einen Seilbahn-Mast (Storm): der Strom kriecht am Mast hinunter, Funken regnen vom Gitter, und zwei Lichtbögen laufen an den
## Strängen des Stahlseils bis zum anderen Mast und werfen Funken ab. Nur Optik – Seil, Carrier und Fahrer merken davon nichts.
## Ton räumlich zur Position: Einschlag am Mast, Teslaspulen-Knistern läuft mit dem Bogen am Seil mit (Doppler), Entladung am Ende.
## Die Helligkeit klingt gleichmäßig ab, kein Flackern (lichtempfindliche Spieler); die Bögen ändern nur ihre Form.

const SPEED := 120.0                 # m/s am Seil entlang
const TAIL := 22.0                   # m leuchtendes Stück
const LIFE := 5.0
const RESHAPE := 0.07                # s, dann zappelt der Bogen in neuer Form

const SOUNDS := "res://assets/sounds/mast/"
const ROPE_DB := 1.0                 # Knistern am Seil

var _age := 99.0
var _a := Vector3.ZERO               # getroffener Mast, Rollenmitte
var _b := Vector3.ZERO               # anderer Mast
var _len := 1.0
var _foot := 0.0
var _base := Vector3.ZERO      # Mitte des Mastfußes
var _spread := 1.4             # so weit stehen die Beine am Fuß auseinander
var _shape_t := 0.0
var _hit_end := false
var _rope: MeshInstance3D
var _climb: MeshInstance3D
var _ball: MeshInstance3D
var _mat_rope: ShaderMaterial
var _mat_climb: ShaderMaterial
var _mat_ball: ShaderMaterial
var _trail: CPUParticles3D           # Funken unter dem laufenden Bogen
var _rain: CPUParticles3D            # Funkenregen vom Mast
var _burst: CPUParticles3D           # Ankunft am anderen Mast
var _buzz: AudioStreamPlayer3D       # Knistern, sitzt am Kopf des Bogens


func _ready() -> void:
	top_level = true
	_mat_rope = StrikeFx._bolt_mat(0.0)
	_mat_climb = StrikeFx._bolt_mat(0.0)
	_mat_ball = StrikeFx._flare_mat(0.0)
	_mat_ball.set_shader_parameter("tint", Color(1.0, 0.72, 0.42))
	_rope = _node(_mat_rope)
	_climb = _node(_mat_climb)
	_ball = _node(_mat_ball)
	_ball.mesh = QuadMesh.new()
	_ball.scale = Vector3.ONE * 7.0
	_trail = _sparks(260, 1.3, 75.0, Vector2(0.5, 4.0))
	_trail.emission_box_extents = Vector3(0.05, 0.25, 1.2)
	_trail.direction = Vector3.DOWN
	_rain = _sparks(190, 1.9, 80.0, Vector2(0.5, 5.0))
	_rain.one_shot = true
	_rain.explosiveness = 0.55
	_burst = _sparks(70, 1.5, 180.0, Vector2(2.0, 8.0))
	_burst.one_shot = true
	_burst.explosiveness = 0.95
	_burst.emission_box_extents = Vector3.ONE * 0.2
	visible = false


func busy() -> bool:
	return _age < LIFE


## a = getroffener Mast (Rollenmitte), b = anderer Mast, foot = Höhe des Mastfußes, dist = Abstand zum
## Spieler: aus der Ferne sind Lichtball und Funken größer, sonst sähe man sie nicht.
## base = Mitte des Mastfußes, wenn er nicht senkrecht unter der Rolle steht (geneigter Endmast), spread = Breite am Fuß.
func start(a: Vector3, b: Vector3, foot: float, dist := 0.0, base := Vector3.INF, spread := 1.4) -> void:
	_base = Vector3(a.x, foot, a.z) if base == Vector3.INF else base
	_spread = spread
	var far := clampf(dist / 45.0, 1.0, 4.0)
	_ball.scale = Vector3.ONE * 7.0 * lerpf(1.0, far, 0.6)
	_age = 0.0
	_a = a
	_b = b
	_len = a.distance_to(b)
	_foot = foot
	_shape_t = 0.0
	_hit_end = false
	visible = true
	var n: float = StrikeFx.AMOUNT_Q[StrikeFx.quality]
	for p: CPUParticles3D in [_trail, _rain, _burst]:
		var want := maxi(int(int(p.get_meta("full")) * n), 8)
		if p.amount != want:
			p.amount = want
		p.scale_amount_min = 0.6 * far
		p.scale_amount_max = 1.3 * far
	_rain.position = (a + _base) * 0.5 + Vector3.UP * 0.5
	_rain.emission_box_extents = Vector3(0.7, maxf((a.y - foot) * 0.5, 0.5), 0.7)
	_rain.restart()
	_trail.position = a
	_trail.basis = Basis.looking_at((b - a) / _len)
	_trail.emitting = true
	_sound("einschlag", a, -1.0, 70.0)
	if is_instance_valid(_buzz):
		_buzz.queue_free()
	_buzz = _sound("seil", a, ROPE_DB, 24.0)
	_buzz.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_IDLE_STEP
	step(0.0)


func step(delta: float) -> void:
	if _age >= LIFE:
		return
	_age += delta
	if _age >= LIFE:
		visible = false
		_trail.emitting = false
		return
	var way := _age * SPEED
	var head := minf(way, _len)
	var fade := 1.0 - smoothstep(_len, _len + TAIL, way)          # Bogen verschwindet im anderen Mast
	var strong := lerpf(1.0, 0.55, head / _len)
	var at := _a.lerp(_b, head / _len)
	_shape_t -= delta
	if fade > 0.0:
		_trail.position = at
		_ball.position = at
		if _shape_t <= 0.0:
			_shape_t = RESHAPE
			_build_rope(maxf(way - TAIL, 0.0), head)
	_trail.emitting = way < _len
	if is_instance_valid(_buzz):
		_buzz.global_position = at
		_buzz.volume_db = ROPE_DB + linear_to_db(maxf(fade, 0.001))
		if fade <= 0.0:
			_buzz.queue_free()
	_mat_rope.set_shader_parameter("power", 0.9 * strong * fade)
	_mat_ball.set_shader_parameter("power", 0.8 * strong * fade)
	_rope.visible = fade > 0.0
	_ball.visible = fade > 0.0
	if way >= _len and not _hit_end:
		_hit_end = true
		_burst.position = _b
		_burst.restart()
		_sound("ende", _b, 0.0, 60.0)
		print("MASTBLITZ Ende nach %.2f s" % _age)
	# Strom am Mast hinunter
	var down := 1.0 - smoothstep(0.25, 0.8, _age)
	_mat_climb.set_shader_parameter("power", down)
	_climb.visible = down > 0.0
	if down > 0.0 and _shape_t == RESHAPE:
		_build_climb()


## Neuer Player je Ton (nicht versetzt: der Sprung zählte sonst beim Doppler als Tempo). reach = bis hier volle Lautstärke.
func _sound(file: String, at: Vector3, db: float, reach: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = load(SOUNDS + file + ".ogg") as AudioStream
	p.bus = Sfx.BUS_FX
	p.volume_db = db
	p.max_db = 0.0                                        # direkt am Mast nicht übersteuern
	p.unit_size = reach
	p.panning_strength = 2.0                              # links/rechts deutlich
	p.attenuation_filter_cutoff_hz = 20500.0              # Knistern bleibt auch von weitem hell
	p.position = at
	p.add_to_group("sfx_oneshot")
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
	return p


func _build_rope(from: float, to: float) -> void:
	if to - from < 0.5:
		_rope.mesh = null
		return
	var dir := (_b - _a) / _len
	var side := dir.cross(Vector3.UP).normalized()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for strand: float in [-1.0, 1.0]:
		var pts := PackedVector3Array()
		var n := maxi(int((to - from) / 0.7), 2)
		for i in n + 1:
			var l := lerpf(from, to, float(i) / n)
			var wild := 0.16 * sin(PI * float(i) / n)
			pts.append(_a + dir * l + Vector3.UP * (strand * CableSystem.STRAND + randf_range(-wild, wild)) + side * randf_range(-wild, wild))
		StrikeFx._ribbon(st, pts, 0.03, 0.2, 1.0)
	_rope.mesh = st.commit()


func _build_climb() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var a := TAU * k / 3.0 + randf()
		var end := _base + Vector3(cos(a), 0.0, sin(a)) * _spread
		StrikeFx._ribbon(st, StrikeFx._path(_a, end, 0.1), 0.2, 0.09, 0.9)
	_climb.mesh = st.commit()


func _node(m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 20.0
	add_child(mi)
	return mi


func _sparks(amount: int, life: float, spread: float, v: Vector2) -> CPUParticles3D:
	var m := StrikeFx._sprite_mat(13)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(2.6, 0.62, 0.08) if RenderingServer.get_current_rendering_method() == "gl_compatibility" else Color(1.9, 1.1, 0.35)
	var p := CPUParticles3D.new()
	p.set_meta("full", amount)
	p.amount = amount
	p.lifetime = life
	p.emitting = false
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.direction = Vector3.UP
	p.spread = spread
	p.initial_velocity_min = v.x
	p.initial_velocity_max = v.y
	p.gravity = Vector3(0.0, -9.8, 0.0)
	p.particle_flag_align_y = true
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	p.color_ramp = StrikeFx._ramp(1.0, 0.9)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var q := QuadMesh.new()
	q.size = Vector2(0.06, 0.26)
	q.material = m
	p.mesh = q
	add_child(p)
	return p
