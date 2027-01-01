class_name StrikeFx
extends Node3D
## Ein Blitzeinschlag, nur Optik (keine Wellen in der Physik): gezackter Kanal mit Ästen und Nebenblitzen,
## Lichtball, Licht auf Wasser/Features/Fahrer, Wassersäulen, Funken, Dampf; Ring und Schaumteppich zeichnet der
## Wasser-Shader (Water.strike). Vorlage: fotorealistisches KI-Video des Nutzers aus einer Spielszene.
## Wiederverwendbar: Storm hält sechs davon. Helligkeit = eine weiche Kurve mit höchstens einem Nachblitz
## (pulse) – bewusst kein schnelles Flackern (lichtempfindliche Spieler).

const LIFE := 7.5                    # s, dann ist auch der Dampf weg (ferne Einschläge LIFE_FAR)
const LIFE_FAR := 3.5
const CLOUD_Y := 260.0
const AMOUNT_Q := [0.4, 0.65, 1.0]   # Partikel je Grafikstufe

static var quality := 2

var _age := 99.0
var _life := LIFE
var _near := 1.0                     # 1 = direkt vor dem Fahrer, 0 = fern
var _on_water := false
var _main: MeshInstance3D
var _halo: MeshInstance3D
var _side: MeshInstance3D
var _mat_main: ShaderMaterial
var _mat_halo: ShaderMaterial
var _mat_side: ShaderMaterial
var _ball: MeshInstance3D
var _glow: MeshInstance3D
var _mat_ball: ShaderMaterial
var _mat_glow: ShaderMaterial
var _light: OmniLight3D
var _jet: CPUParticles3D             # hohe Säule in der Mitte
var _crown: CPUParticles3D           # Kranz schräg nach außen
var _drops: CPUParticles3D           # feine Tropfen
var _sparks: CPUParticles3D
var _steam: CPUParticles3D
var _mat_water: ShaderMaterial
var _mat_drops: StandardMaterial3D
var _mat_steam: ShaderMaterial
var _compat := false                 # Browser-Renderer
var _warm := 0                       # Bilder, in denen alles unsichtbar mitgezeichnet wird (Shader vorab übersetzen)


## Helligkeit über die Zeit: Hauptblitz, kurzes Abklingen, ein schwächerer Nachblitz, aus.
static func pulse(t: float) -> float:
	if t < 0.0 or t > 1.1:
		return 0.0
	var first := minf(t / 0.02, 1.0) * exp(-maxf(t - 0.09, 0.0) * 9.0)
	var second := 0.55 * smoothstep(0.36, 0.40, t) * exp(-maxf(t - 0.46, 0.0) * 8.0)
	return maxf(first, second) * (1.0 - smoothstep(0.9, 1.1, t))


func _ready() -> void:
	top_level = true
	_mat_main = _bolt_mat(0.0)
	_mat_halo = _bolt_mat(1.0)
	_mat_side = _bolt_mat(0.0)
	_main = _mesh_node(_mat_main)
	_halo = _mesh_node(_mat_halo)
	_side = _mesh_node(_mat_side)
	_mat_ball = _flare_mat(1.0)
	_mat_glow = _flare_mat(0.0)
	_ball = _quad_node(_mat_ball)
	_glow = _quad_node(_mat_glow)
	_light = OmniLight3D.new()
	_light.shadow_contact_shadows_allow = false
	_light.light_color = Color(0.75, 0.83, 1.0)
	_light.omni_range = 90.0
	_light.omni_attenuation = 1.1
	_light.light_energy = 0.0
	_light.light_specular = 1.5
	_light.shadow_enabled = false
	_light.light_volumetric_fog_energy = 1.3             # Desktop: der Dunst um den Einschlag leuchtet mit
	add_child(_light)

	_mat_water = puff_mat(12, 0.8)
	_mat_steam = puff_mat(11, 2.0)
	_mat_drops = _sprite_mat(12)
	_mat_drops.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	var spark := _sprite_mat(13)
	spark.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	spark.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_compat = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	spark.albedo_color = Color(2.6, 0.62, 0.08) if _compat else Color(1.5, 0.92, 0.3)

	_jet = _emitter(110, 3.0, _mat_water, Vector2(2.0, 3.4))
	_jet.spread = 9.0
	_jet.initial_velocity_min = 8.0
	_jet.initial_velocity_max = 23.0
	_jet.scale_amount_curve = _curve(0.5, 1.6)
	_jet.color_ramp = _ramp(0.85, 0.6)
	_crown = _emitter(150, 2.5, _mat_water, Vector2(1.6, 2.4))
	_crown.spread = 52.0
	_crown.initial_velocity_min = 7.0
	_crown.initial_velocity_max = 17.0
	_crown.scale_amount_curve = _curve(0.45, 1.9)
	_crown.color_ramp = _ramp(0.75, 0.5)
	_drops = _emitter(220, 2.6, _mat_drops, Vector2(0.1, 0.5))
	_drops.spread = 48.0
	_drops.particle_flag_align_y = true
	_drops.initial_velocity_min = 8.0
	_drops.initial_velocity_max = 20.0
	_drops.color_ramp = _ramp(0.9, 0.8)
	_sparks = _emitter(70, 2.3, spark, Vector2(0.09, 0.42))
	_sparks.spread = 62.0
	_sparks.particle_flag_align_y = true
	_sparks.initial_velocity_min = 12.0
	_sparks.initial_velocity_max = 30.0
	_sparks.gravity = Vector3(0.0, -11.0, 0.0)
	_sparks.color_ramp = _ramp(1.0, 0.9)
	_steam = _emitter(26, 6.5, _mat_steam, Vector2(3.2, 3.2))
	_steam.explosiveness = 0.7
	_steam.spread = 80.0
	_steam.initial_velocity_min = 1.0
	_steam.initial_velocity_max = 5.0
	_steam.damping_min = 0.8
	_steam.damping_max = 1.4
	_steam.gravity = Vector3(0.35, 0.25, 0.1)     # steigt und treibt langsam ab
	_steam.scale_amount_curve = _curve(0.6, 3.0)
	_steam.color_ramp = _ramp(0.3, 0.2)
	visible = false


## Einmal unsichtbar ins Bild stellen: Shader werden beim Start des Gewitters übersetzt statt beim ersten Einschlag.
func warm_up(at: Vector3) -> void:
	if _age < _life:
		return
	_build(at, 1.0)
	_place(at, 1.0)
	for p: CPUParticles3D in [_jet, _crown, _drops, _sparks, _steam]:
		p.restart()
	_warm = 6
	_set_power(0.0)
	_light.light_energy = 0.001 if quality > 0 else 0.0
	_light.visible = quality > 0
	_tint_particles(0.0, 0.0)
	_sparks.color = Color(0.0, 0.0, 0.0, 0.0)            # sonst flogen beim Wechsel ins Gewitter kurz Funken
	visible = true


## Einschlag an der Stelle (Wasseroberfläche, Boden oder Fahrer). dist = Abstand zum Fahrer.
func start(at: Vector3, dist: float, on_water: bool) -> void:
	_age = 0.0
	_sparks.color = Color.WHITE
	_life = LIFE if dist < 260.0 else LIFE_FAR
	_warm = 0
	_near = 1.0 - smoothstep(30.0, 140.0, dist)
	_on_water = on_water
	var size := clampf(dist / 40.0, 1.0, 3.0)            # fern größer, sonst nur ein Punkt
	_build(at, _near)
	_place(at, size)
	_side.visible = _near > 0.3
	_light.visible = quality > 0 and _near > 0.0
	var n: float = AMOUNT_Q[quality] * (1.0 if _near > 0.3 else 0.5)
	for p: CPUParticles3D in [_jet, _crown, _drops, _sparks, _steam]:
		var wet := p != _sparks
		p.visible = dist < 260.0 and (on_water or not wet) and (_near > 0.0 or (p != _drops and p != _sparks))
		if p.visible:
			var want := maxi(int(int(p.get_meta("full")) * n), 6)
			if p.amount != want:
				p.amount = want
			p.restart()
		else:
			p.emitting = false
	visible = true
	step(0.0)


func busy() -> bool:
	return _age < _life


func step(delta: float) -> void:
	if _warm > 0:
		_warm -= 1
		if _warm == 0:
			visible = false
		return
	if _age >= _life:
		return
	_age += delta
	if _age >= _life:
		visible = false
		_light.light_energy = 0.0
		return
	var k := pulse(_age)
	_set_power(k)
	_tint_particles(k, 1.0)


func _set_power(k: float) -> void:
	var late := _age > 0.3
	_mat_main.set_shader_parameter("power", minf(k * 1.6, 1.2))
	_mat_main.set_shader_parameter("thin", 0.45 if late else 1.0)
	_mat_halo.set_shader_parameter("power", k * (0.6 if late else 1.0))
	_mat_side.set_shader_parameter("power", 0.0 if late else k)
	var ball := exp(-_age * 7.0) if _age < 1.0 else 0.0
	_mat_ball.set_shader_parameter("power", ball * 1.4 if _warm == 0 else 0.0)
	_mat_glow.set_shader_parameter("power", k * lerpf(0.35, 0.5, _near))
	_light.light_energy = k * 26.0 * _near if quality > 0 else 0.0
	_light.visible = _light.light_energy > 0.05          # auch mit Energie 0 würde es je Bildpunkt mitgerechnet
	_main.visible = k > 0.003 or _warm > 0
	_halo.visible = _main.visible
	_ball.visible = ball > 0.01 or _warm > 0
	_glow.visible = _main.visible


## Unbeleuchtete Wolken: Tageslicht plus der Schein des Blitzes.
func _tint_particles(k: float, alpha: float) -> void:
	var l := Weather.lum
	var w := minf(0.8 * l + 0.9 * k, 1.0)
	_mat_drops.albedo_color = Color(w * 0.95, w * 0.98, w, alpha)
	_mat_water.set_shader_parameter("albedo", _mat_drops.albedo_color)
	var s := minf(0.5 * l + 0.6 * k, 1.0)
	_mat_steam.set_shader_parameter("albedo", Color(s * 0.8, s * 0.92, s, alpha))


func _place(at: Vector3, size: float) -> void:
	_ball.position = at + Vector3(0.0, 1.5 * size, 0.0)
	_ball.scale = Vector3.ONE * 14.0 * minf(size, 1.6)
	_mat_ball.set_shader_parameter("seed", randf() * TAU)
	_glow.position = at + Vector3(0.0, 14.0 * size, 0.0)
	_glow.scale = Vector3.ONE * 75.0 * size
	_light.position = at + Vector3(0.0, 5.0, 0.0)
	for p: CPUParticles3D in [_jet, _crown, _drops, _sparks, _steam]:
		p.position = at + Vector3(0.0, 0.2, 0.0)
		p.scale = Vector3.ONE * minf(size, 1.6)


# --- Blitzkanal ---------------------------------------------------------------------------------

func _build(at: Vector3, near: float) -> void:
	var top := at + Vector3(randf_range(-45.0, 45.0), CLOUD_Y, randf_range(-45.0, 45.0))
	var path := _path(top, at, 0.17)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ribbon(st, path, 1.1, 0.75, 1.0)
	# Äste zweigen schräg nach unten ab und enden in der Luft
	for b in randi_range(4, 6):
		var i := int(path.size() * randf_range(0.15, 0.8))
		var from := path[i]
		var h := from.y - at.y
		var a := randf() * TAU
		var out := h * randf_range(0.25, 0.6)
		var to := from + Vector3(cos(a) * out, -h * randf_range(0.3, 0.75), sin(a) * out)
		var twig := _path(from, to, 0.2)
		_ribbon(st, twig, 0.35, 0.05, 0.6)
		if randf() < 0.6:
			var from2 := twig[twig.size() / 2]
			_ribbon(st, _path(from2, from2 + (to - from2).rotated(Vector3.UP, randf_range(-1.2, 1.2)) * 0.7, 0.2), 0.2, 0.04, 0.4)
	_main.mesh = st.commit()
	var coarse := PackedVector3Array()                   # Lichtschein folgt nur dem groben Verlauf
	for i in range(0, path.size(), maxi(path.size() / 14, 1)):
		coarse.append(path[i])
	coarse.append(at)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ribbon(st, coarse, 16.0, 4.0, 0.7)
	_halo.mesh = st.commit()
	if near > 0.3:                                       # dünne Nebenblitze, die weiter weg einschlagen
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for b in 3:
			var a := TAU * (b + randf_range(-0.3, 0.3)) / 3.0
			var end := at + Vector3(cos(a), 0.0, sin(a)) * randf_range(45.0, 110.0)
			var side := _path(path[int(path.size() * randf_range(0.05, 0.25))], end, 0.2)
			_ribbon(st, side, 0.4, 0.22, 0.8)
			var from := side[int(side.size() * randf_range(0.4, 0.6))]
			_ribbon(st, _path(from, from + (end - from).rotated(Vector3.UP, randf_range(-1.0, 1.0)) * 0.6, 0.2), 0.22, 0.05, 0.5)
		_side.mesh = st.commit()


## Gezackter Weg durch wiederholtes Verschieben der Mitte; nahe am Einschlag (dort schaut man hin) feiner.
static func _path(a: Vector3, b: Vector3, rough: float) -> PackedVector3Array:
	var out := PackedVector3Array([a])
	_divide(out, a, b, rough, b.y, 0)
	return out


static func _divide(out: PackedVector3Array, a: Vector3, b: Vector3, rough: float, y0: float, depth: int) -> void:
	var l := a.distance_to(b)
	if depth >= 9 or l < maxf(0.8, (minf(a.y, b.y) - y0) * 0.035):
		out.append(b)
		return
	var axis := (b - a) / l
	var x := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.8 else Vector3.UP).normalized()
	var ang := randf() * TAU
	var mid := (a + b) * 0.5 + (x * cos(ang) + axis.cross(x) * sin(ang)) * l * rough * randf_range(0.3, 1.0)
	_divide(out, a, mid, rough, y0, depth + 1)
	_divide(out, mid, b, rough, y0, depth + 1)


## Band entlang des Wegs (Breite in m oben/unten); die Drehung zur Kamera macht der Shader.
static func _ribbon(st: SurfaceTool, p: PackedVector3Array, w0: float, w1: float, bright: float) -> void:
	var n := p.size()
	if n < 2:
		return
	for i in n - 1:
		var t0 := (p[mini(i + 1, n - 1)] - p[maxi(i - 1, 0)]).normalized()
		var t1 := (p[mini(i + 2, n - 1)] - p[i]).normalized()
		var v0 := float(i) / (n - 1)
		var v1 := float(i + 1) / (n - 1)
		var quad := [[p[i], t0, -1.0, v0], [p[i], t0, 1.0, v0], [p[i + 1], t1, 1.0, v1],
			[p[i], t0, -1.0, v0], [p[i + 1], t1, 1.0, v1], [p[i + 1], t1, -1.0, v1]]
		for q: Array in quad:
			st.set_normal(q[1])
			st.set_uv(Vector2(q[2], q[3]))
			st.set_uv2(Vector2(lerpf(w0, w1, q[3]) * 0.5, bright))
			st.add_vertex(q[0])


# --- Bausteine ----------------------------------------------------------------------------------

static func _bolt_mat(halo: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/bolt.gdshader")
	m.set_shader_parameter("halo", halo)
	m.render_priority = 14
	return m


static func _flare_mat(core: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/flare.gdshader")
	m.set_shader_parameter("core", core)
	m.render_priority = 14
	return m


func _mesh_node(m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 20.0
	add_child(mi)
	return mi


func _quad_node(m: Material) -> MeshInstance3D:
	var mi := _mesh_node(m)
	mi.mesh = QuadMesh.new()
	return mi


## Weiche Wolke, die zum Wasser hin ausblendet (auch für die Sturmwehen in Weather).
static func puff_mat(priority: int, soft: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/puff.gdshader")
	m.set_shader_parameter("tex", Spray.texture())
	m.set_shader_parameter("soft", soft)
	m.render_priority = priority
	return m


static func _sprite_mat(priority: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = Spray.texture()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.render_priority = priority
	return m


func _emitter(amount: int, life: float, m: Material, size: Vector2) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.set_meta("full", amount)
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 0.93
	p.direction = Vector3.UP
	p.gravity = Vector3(0.0, -11.0, 0.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.7
	p.angle_min = 0.0
	p.angle_max = 360.0 if m != _mat_drops else 0.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var q := QuadMesh.new()
	q.size = size
	q.material = m
	p.mesh = q
	add_child(p)
	return p


static func _curve(from: float, to: float) -> Curve:
	var c := Curve.new()
	c.max_value = 4.0
	c.add_point(Vector2(0.0, from))
	c.add_point(Vector2(1.0, to))
	return c


## Deckkraft über das Leben: Anfang, Mitte, dann weich weg.
static func _ramp(a: float, mid: float) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, a))
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.5, Color(1, 1, 1, mid))
	return g
