class_name BeachRain
extends Node3D
## Regen am Strand aus der Nähe (gehört zu BeachWeather, nur im Strand-Modus): Tropfen zerplatzen auf Sand, Holz und Tischen, und von den
## Dachkanten tropft es herunter. Die Kanten sucht sich das Spiel selbst (_seek_edge: hohe Fläche, daneben geht es tief hinunter) –
## neue Gebäude und Dächer tropfen also von allein mit. Nassen Sand und Pfützen zeichnet der Boden-Shader (`nass`, terrain.gdshaderinc).

const NEAR := 15.0                   # m um die Kamera
const EDGES := 110                   # so viele Tropfstellen gleichzeitig
const SPLASH_Q := [50, 110, 190]     # Spritzer je Grafikstufe
const DROP_Q := [30, 70, 130]        # fallende Dachtropfen
const SPLASH_LIFE := 0.24            # s

var fx: BeachWeather
var _rain := 0.0
var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _splash: MultiMesh
var _drops: MultiMesh
var _s_at := PackedVector3Array()
var _s_age := PackedFloat32Array()
var _s_size := PackedFloat32Array()
var _s_next := 0
var _s_due := 0.0
var _d_at := PackedVector3Array()
var _d_v := PackedFloat32Array()     # Tempo nach unten, < 0 = frei
var _d_floor := PackedFloat32Array()
var _edges := {}                     # Raster-Zelle -> {at, floor, next}
var _mat_s: StandardMaterial3D
var _mat_d: StandardMaterial3D


func setup(f: BeachWeather, q: int) -> void:
	fx = f
	_mat_s = _mat(true)
	_mat_d = _mat(false)
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 0.7)
	_splash = _multi(quad, _mat_s, SPLASH_Q[q])
	var box := BoxMesh.new()
	box.size = Vector3(0.008, 1.0, 0.008)
	_drops = _multi(box, _mat_d, DROP_Q[q])
	for i in _splash.instance_count:
		_s_at.append(Vector3.ZERO)
		_s_age.append(9.0)
		_s_size.append(0.0)
	for i in _drops.instance_count:
		_d_at.append(Vector3.ZERO)
		_d_v.append(-1.0)
		_d_floor.append(0.0)


## Weather.changed
func set_rain(rain: float) -> void:
	_rain = rain
	visible = rain > 0.0
	set_process(rain > 0.0)
	var l := Weather.lum
	_mat_s.albedo_color = Color(0.80 * l, 0.86 * l, 0.92 * l, 0.75)
	_mat_d.albedo_color = Color(0.82 * l, 0.88 * l, 0.95 * l, 0.7)


func _process(delta: float) -> void:
	if fx.walk == null or fx.walk._cam == null or not fx.walk._cam.is_inside_tree():
		return
	delta = minf(delta, 0.05)
	_t += delta
	var c := fx._center()
	# Aufschläge rundum
	_s_due += delta * _splash.instance_count / SPLASH_LIFE * 0.55 * clampf(_rain * 1.4, 0.2, 1.0)
	var room := 12                                         # höchstens so viele neue je Bild
	while _s_due >= 1.0:
		_s_due -= 1.0
		room -= 1
		if room < 0:
			continue
		var a := _rng.randf() * TAU
		var r := 9.0 * sqrt(_rng.randf())
		var x := c.x + cos(a) * r
		var z := c.z + sin(a) * r
		var y := fx._ground(x, z, 14.0)
		var hard := y - Geo.height(x, z) > 0.05               # auf Holz und Tischen spritzt es höher als im Sand
		_add_splash(Vector3(x, y, z), _rng.randf_range(0.07, 0.12) if hard else _rng.randf_range(0.035, 0.07))
	for i in 5:
		_seek_edge(c)
	_step_edges(c)
	for i in _d_v.size():
		if _d_v[i] < 0.0:
			continue
		_d_v[i] += 9.8 * delta
		var p := _d_at[i]
		p.y -= _d_v[i] * delta
		_d_at[i] = p
		if p.y <= _d_floor[i]:
			_d_v[i] = -1.0
			_add_splash(Vector3(p.x, _d_floor[i], p.z), _rng.randf_range(0.10, 0.17))
			_drops.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -50, 0)))
		else:
			_drops.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(1.0, 0.025 + 0.022 * _d_v[i], 1.0)), p))
	for i in _s_age.size():
		if _s_age[i] > SPLASH_LIFE:
			continue
		_s_age[i] += delta
		var k := clampf(_s_age[i] / SPLASH_LIFE, 0.0, 1.0)
		var s := _s_size[i] * lerpf(0.4, 1.5, k)
		_splash.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * maxf(s, 0.001)), _s_at[i] + Vector3.UP * s * 0.3))
		_splash.set_instance_color(i, Color(1, 1, 1, 1.0 - k))


func _add_splash(at: Vector3, size: float) -> void:
	_s_at[_s_next] = at
	_s_age[_s_next] = 0.0
	_s_size[_s_next] = size
	_s_next = (_s_next + 1) % _s_age.size()


## Zufällig nach einer Dachkante tasten: hier Dach (mind. 1,9 m hoch, auch weiter innen), 25 cm daneben geht es über 1 m hinunter.
func _seek_edge(c: Vector3) -> void:
	if _edges.size() >= EDGES:
		return
	var a := _rng.randf() * TAU
	var r := NEAR * sqrt(_rng.randf())
	var p := Vector2(c.x + cos(a) * r, c.z + sin(a) * r)
	var g := Geo.height(p.x, p.y)
	var top := fx._ground(p.x, p.y, 9.0)
	if top - g < 1.9 or top - g > 7.5:
		return
	# in eine der vier Richtungen bis zum Rand gehen, dann halbieren
	var dir := Vector2.from_angle(_rng.randf() * TAU)
	var y := top
	var inside := p
	for k in 14:
		var q := inside + dir * 0.25
		var h := fx._ground(q.x, q.y, 9.0)
		if y - h > 1.0:
			var out := q
			for n in 4:
				var m := (inside + out) * 0.5
				if y - fx._ground(m.x, m.y, 9.0) > 1.0:
					out = m
				else:
					inside = m
			var back := inside - dir * 0.3                       # Stangen und Schilder sind keine Dächer
			if absf(fx._ground(back.x, back.y, 9.0) - y) > 0.35:
				return
			var drop := out + dir * 0.02
			var key := Vector2i((drop * 4.0).round())
			if not _edges.has(key):
				_edges[key] = {"at": Vector3(drop.x, y - 0.03, drop.y), "floor": fx._ground(drop.x, drop.y, 9.0), "next": _t + _rng.randf()}
			return
		if absf(h - y) > 0.4:
			return
		inside = q
		y = h


func _step_edges(c: Vector3) -> void:
	for key: Vector2i in _edges.keys():
		var e: Dictionary = _edges[key]
		var at: Vector3 = e["at"]
		if Vector2(at.x - c.x, at.z - c.z).length() > NEAR + 4.0:
			_edges.erase(key)
			continue
		if e["next"] > _t:
			continue
		e["next"] = _t + _rng.randf_range(0.25, 1.1) / clampf(_rain * 1.3, 0.25, 1.3)
		for i in _d_v.size():
			if _d_v[i] < 0.0:
				_d_at[i] = at + Vector3(_rng.randf_range(-0.05, 0.05), 0.0, _rng.randf_range(-0.05, 0.05))
				_d_floor[i] = e["floor"]
				_d_v[i] = 0.0
				break


func _mat(billboard: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if billboard:
		m.vertex_color_use_as_albedo = true
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.billboard_keep_scale = true
		m.albedo_texture = Spray.texture()
		m.render_priority = 5
	return m


func _multi(mesh: Mesh, m: Material, n: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = n
	for i in n:
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -50, 0)))
		mm.set_instance_color(i, Color.WHITE)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-200, -20, -200), Vector3(400, 80, 400))
	add_child(mi)
	return mm
