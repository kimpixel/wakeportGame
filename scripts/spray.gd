class_name Spray
extends RefCounted
## "Tropfen": Optik aller Spritz-Partikel (Kante, Landung, Sturz, Drift-Press, Hecht, Boot), nach Fotos und Video des
## Nutzers in zwei Lagen:
## - Tropfen: viele kleine Wassertropfen, in Flugrichtung gestreckt (shaders/tropfen.gdshader), die meisten winzig,
##   wenige dick, einzelne blitzen in der Sonne auf. Sie wachsen nicht und werden keine Wolke.
## - Schleier: wenige große, weiche, fast durchsichtige Sprites dazwischen (feiner Sprühnebel um dichte Gischt), die
##   langsamer fliegen und länger in der Luft hängen. Ein eigener Emitter als Kind des Tropfen-Emitters, der ihm folgt.
## Der zusammenhängende Gischt-Vorhang ist SpraySheet, was auf dem Wasser liegen bleibt WakeTrail.
##
## Die Tropfen rechnet die Grafikkarte (Drops, ein GPUParticles3D als Kind): gemessen kosteten 50-mal so viele auf dem
## Prozessor 5 ms je Bild, 100-mal so viele 10 ms. Der Emitter, den das Spiel steuert (CPUParticles3D), zeichnet dann
## selbst nichts mehr und gibt nur Richtung, Tempo, Größe und An/Aus vor. Im Browser bleiben sie auf dem Prozessor,
## mit höchstens CPU_DROPS.

const DROP_SHADER := preload("res://shaders/tropfen.gdshader")
const MIST_NAME := "Schleier"
const DROPS_NAME := "Tropfen"
const CPU_DROPS := 4.0            # Browser: höchstens so viele (dort rechnet sie der Prozessor)

## Regler (F4, Bereich „Tropfen“)
static var DROPS := 50.0          # Menge der Tropfen (1 = so viele wie früher Wölkchen)
static var DROP_SIZE := 0.022     # m Breite eines mittleren Tropfens
static var STRETCH := 2.0         # so viel länger als breit (Bewegungsunschärfe)
static var GLINT := 1.0           # Aufblitzen einzelner Tropfen in der Sonne
static var MIST := 0.35           # Deckkraft des Schleiers (0 = aus)
static var MIST_SIZE := 1.0       # Größe des Schleiers

static var _drop_mat: ShaderMaterial
static var _mist_mat: StandardMaterial3D
static var _tex: ImageTexture             # auch für StrikeFx (Wassersäulen, Dampf) und BeachRain
static var _light := 1.0
static var _sun := Color(1.0, 0.95, 0.85)
## Grafikstufe (Niedrig, Mittel, Hoch): Anteil der Tropfen, gesetzt in main.gd _apply_quality
static var quality := 2
const AMOUNT_Q := [0.35, 0.6, 1.0]
static var _emitters: Array[WeakRef] = []


## Tropfen auf der Grafikkarte: Kind des Emitters, den das Spiel steuert, übernimmt je Bild dessen Werte.
class Drops:
	extends GPUParticles3D
	var _was := false

	func _process(_delta: float) -> void:
		var s := get_parent() as CPUParticles3D
		var pm := process_material as ParticleProcessMaterial
		if not s or not pm:
			return
		pm.direction = s.direction
		pm.spread = s.spread
		pm.initial_velocity_min = s.initial_velocity_min
		pm.initial_velocity_max = s.initial_velocity_max
		pm.scale_min = s.scale_amount_min
		pm.scale_max = s.scale_amount_max
		if s.emission_shape == CPUParticles3D.EMISSION_SHAPE_RING:
			pm.emission_ring_radius = s.emission_ring_radius
			pm.emission_ring_inner_radius = s.emission_ring_inner_radius
		var on := s.emitting
		if one_shot:
			if on and not _was:
				restart()
		elif emitting != on:
			emitting = on
		_was = on


## Schleier-Emitter: Kind eines Tropfen-Emitters, übernimmt je Bild dessen Richtung, Tempo und An/Aus.
class Mist:
	extends CPUParticles3D
	var _was := false

	func _process(_delta: float) -> void:
		var s := get_parent() as CPUParticles3D
		if not s:
			return
		direction = s.direction
		spread = minf(s.spread + 12.0, 180.0)
		initial_velocity_min = s.initial_velocity_min * 0.45
		initial_velocity_max = s.initial_velocity_max * 0.7
		var k := (s.scale_amount_min + s.scale_amount_max) * 0.5 * Spray.MIST_SIZE
		scale_amount_min = k * 0.7
		scale_amount_max = k * 1.3
		var on := s.emitting and Spray.MIST > 0.01
		if one_shot:
			if on and not _was:
				restart()
		elif emitting != on:
			emitting = on
		_was = on


## Grafikstufe 0..2: weniger Tropfen; das weiche Ausblenden des Schleiers am Wasser
## (Proximity Fade) braucht die Szenentiefe – im Browser eine zusätzliche Tiefenkopie je Bild, darum nur auf Hoch.
static func set_quality(q: int) -> void:
	quality = clampi(q, 0, 2)
	if _mist_mat:
		_mat_quality()
	var alive: Array[WeakRef] = []
	for w: WeakRef in _emitters:
		var p := w.get_ref() as CPUParticles3D
		if p:
			_set_amount(p)
			alive.append(w)
	_emitters = alive


## F4-Panel: geänderte Regler in Materialien und Mengen übertragen.
static func debug_changed() -> void:
	_apply_look()
	set_quality(quality)


## Alles, was noch in der Luft ist, sofort weg (Neustart) – auch Tropfen und Schleier, die eigene Emitter sind.
static func clear(p: CPUParticles3D) -> void:
	p.restart()
	p.emitting = false
	var m := p.get_node_or_null(MIST_NAME) as Mist
	if m:
		m.restart()
		m.emitting = false
		m._was = false
	var d := p.get_node_or_null(DROPS_NAME) as Drops
	if d:
		d.restart()
		d.emitting = false
		d._was = false


## Tropfen auf der Grafikkarte? Nicht im Browser-Renderer.
static func on_gpu() -> bool:
	return RenderingServer.get_current_rendering_method() != "gl_compatibility"


static func _set_amount(p: CPUParticles3D) -> void:
	var full := int(p.get_meta("spray_amount"))
	var d := p.get_node_or_null(DROPS_NAME) as GPUParticles3D
	var n := maxi(int(round(full * AMOUNT_Q[quality] * (DROPS if d else minf(DROPS, CPU_DROPS)))), 4)
	if d:
		if d.amount != n:
			d.amount = n
		n = 1                                   # der gesteuerte Emitter zeichnet nichts, er gibt nur die Werte vor
	if p.amount != n:
		p.amount = n
	var m := p.get_node_or_null(MIST_NAME) as CPUParticles3D
	if m:
		var k := maxi(int(round(full * AMOUNT_Q[quality] * 0.22)), 3)
		if m.amount != k:
			m.amount = k


## Emitter auf die Tropfen-Optik umstellen (einmal je Emitter; seine Menge = volle Menge der alten Wölkchen, die
## Tropfen sind DROPS-mal so viele). Größe, Richtung und Tempo setzt weiter, wem der Emitter gehört.
static func register(p: CPUParticles3D) -> void:
	# Kopie eines schon umgestellten Emitters (zeichnet nichts mehr, Menge 1): dessen volle Menge gilt weiter
	if not (p.has_meta("spray_amount") and p.amount <= 1):
		p.set_meta("spray_amount", p.amount)
	_emitters.append(weakref(p))
	var r := 0.05
	if p.mesh is SphereMesh:
		r = (p.mesh as SphereMesh).radius
	elif p.has_meta("spray_r"):
		r = float(p.get_meta("spray_r"))        # schon umgestellt (Kopie eines Emitters)
	p.set_meta("spray_r", r)
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	q.material = _drop_material()
	p.mesh = q
	p.material_override = null
	p.set_particle_flag(CPUParticles3D.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
	p.angle_min = 0.0
	p.angle_max = 0.0
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
	g.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	g.add_point(0.06, Color(1.0, 1.0, 1.0, 1.0))
	g.add_point(0.7, Color(1.0, 1.0, 1.0, 0.9))
	p.color_ramp = g
	var c := Curve.new()
	c.add_point(Vector2(0.0, 1.0))
	c.add_point(Vector2(1.0, 0.65))        # zerstäubt im Flug etwas, wächst nie
	p.scale_amount_curve = c
	# Kopien eines schon umgestellten Emitters bringen Tropfen und Schleier mit, die werden ersetzt
	for nm: String in [MIST_NAME, DROPS_NAME]:
		var old := p.get_node_or_null(nm)
		if old:
			p.remove_child(old)
			old.free()
	if on_gpu():
		p.mesh = null
		var d := Drops.new()
		d.name = DROPS_NAME
		d.one_shot = p.one_shot
		d.explosiveness = p.explosiveness
		d.emitting = false
		d.local_coords = false
		d.lifetime = p.lifetime
		d.fixed_fps = 0                         # jedes Bild rechnen: der Emitter fährt schnell, sonst entstehen Klumpen
		d.interpolate = false
		d.visibility_aabb = AABB(Vector3(-25.0, -6.0, -25.0), Vector3(50.0, 20.0, 50.0))
		d.draw_pass_1 = q
		var pm := ParticleProcessMaterial.new()
		pm.particle_flag_align_y = true
		pm.gravity = p.gravity
		pm.emission_shape = p.emission_shape as ParticleProcessMaterial.EmissionShape   # gleiche Reihenfolge
		pm.emission_box_extents = p.emission_box_extents
		pm.emission_sphere_radius = p.emission_sphere_radius
		pm.emission_ring_axis = p.emission_ring_axis
		pm.emission_ring_radius = p.emission_ring_radius
		pm.emission_ring_inner_radius = p.emission_ring_inner_radius
		pm.emission_ring_height = p.emission_ring_height
		var gt := GradientTexture1D.new()
		gt.gradient = g
		pm.color_ramp = gt
		var ct := CurveTexture.new()
		ct.curve = c
		pm.scale_curve = ct
		d.process_material = pm
		p.add_child(d)
	var m := Mist.new()
	m.name = MIST_NAME
	m.one_shot = p.one_shot
	m.explosiveness = p.explosiveness
	m.emitting = false
	m.local_coords = false
	m.lifetime = p.lifetime * 1.35
	m.emission_shape = p.emission_shape
	m.emission_box_extents = p.emission_box_extents
	m.emission_sphere_radius = p.emission_sphere_radius
	m.emission_ring_axis = p.emission_ring_axis
	m.emission_ring_radius = p.emission_ring_radius
	m.emission_ring_inner_radius = p.emission_ring_inner_radius
	m.emission_ring_height = p.emission_ring_height
	m.gravity = p.gravity * 0.4            # feiner Nebel fällt langsam
	m.damping_min = 1.2
	m.damping_max = 2.2
	m.angle_min = 0.0
	m.angle_max = 360.0
	var mq := QuadMesh.new()
	mq.size = Vector2.ONE * r * 5.0
	mq.material = _mist_material()
	m.mesh = mq
	var mg := Gradient.new()
	mg.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
	mg.set_color(1, Color(0.8, 0.86, 0.92, 0.0))
	mg.add_point(0.15, Color(1.0, 1.0, 1.0, 0.3))
	mg.add_point(0.55, Color(0.92, 0.95, 0.98, 0.16))
	m.color_ramp = mg
	var mc := Curve.new()
	mc.max_value = 3.0
	mc.add_point(Vector2(0.0, 0.5))
	mc.add_point(Vector2(1.0, 2.4))
	m.scale_amount_curve = mc
	p.add_child(m)
	_set_amount(p)


static func _drop_material() -> ShaderMaterial:
	if _drop_mat:
		return _drop_mat
	_drop_mat = ShaderMaterial.new()
	_drop_mat.shader = DROP_SHADER
	_drop_mat.render_priority = 10             # nach dem (transparenten) Wasser zeichnen, sonst deckt es die Tropfen zu
	_apply_look()
	return _drop_mat


static func _mist_material() -> StandardMaterial3D:
	if _mist_mat:
		return _mist_mat
	_mist_mat = StandardMaterial3D.new()
	_mist_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mist_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_mist_mat.billboard_keep_scale = true
	_mist_mat.vertex_color_use_as_albedo = true
	_mist_mat.albedo_texture = texture()
	_mist_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mist_mat.render_priority = 9
	# unbeleuchtet wie die Tropfen (beleuchtet wurden die Wolken im Abendlicht rosa): Helligkeit vom Tageslicht
	_mist_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# weiches Ausblenden, wo das Sprite die Wasseroberfläche oder ein Feature schneidet (nur Hoch, set_quality)
	_mist_mat.proximity_fade_distance = 0.3
	_mat_quality()
	_apply_look()
	return _mist_mat


static func _apply_look() -> void:
	if _drop_mat:
		_drop_mat.set_shader_parameter("size", DROP_SIZE)
		_drop_mat.set_shader_parameter("stretch", STRETCH)
		_drop_mat.set_shader_parameter("glint", GLINT)
		_drop_mat.set_shader_parameter("light", _light)
		_drop_mat.set_shader_parameter("sun_tint", _sun)
	if _mist_mat:
		var c := Color(0.86 * _light, 0.91 * _light, 0.96 * _light).lerp(Color(0.5, 0.12, 0.03), _lava).lerp(Color(0.5, 0.33, 0.23) * _light, _schoko).lerp(Color(0.1, 0.24, 0.55), _weltall)      # Lava: glühender Qualm, Schoko-See: Kakao
		_mist_mat.albedo_color = Color(c, clampf(MIST, 0.0, 1.0))


## Helligkeit mit dem Tageslicht (sonst leuchten die Tropfen nachts) und Farbe der Sonne, aus Weather.apply.
static var _lava := 0.0
static var _schoko := 0.0
static var _weltall := 0.0


static func set_light(l: float, sun := Color(1.0, 0.95, 0.85), lava := 0.0, schoko := 0.0, weltall := 0.0) -> void:
	_light = l
	_lava = lava
	_schoko = schoko
	_weltall = weltall
	_sun = sun
	_apply_look()


static func _mat_quality() -> void:
	_mist_mat.proximity_fade_enabled = quality >= 2


## Textur: runder weicher Fleck, durch Rauschen wolkig ausgefranst.
static func texture() -> ImageTexture:
	if _tex:
		return _tex
	var size := 64
	var nz := FastNoiseLite.new()
	nz.noise_type = FastNoiseLite.TYPE_SIMPLEX
	nz.frequency = 0.05
	nz.fractal_octaves = 3
	nz.seed = 19
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var d := Vector2(x - size * 0.5 + 0.5, y - size * 0.5 + 0.5).length() / (size * 0.5)
			var n := nz.get_noise_2d(x, y) * 0.5 + 0.5
			var a := clampf((1.0 - smoothstep(0.2, 1.0, d)) * (0.35 + 0.65 * n), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	img.generate_mipmaps()
	_tex = ImageTexture.create_from_image(img)
	return _tex
