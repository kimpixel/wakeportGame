class_name BeachWeather
extends Node3D
## Wetter zum Anfassen im Strand-Modus (BeachWalk baut es in enter() auf, leave() räumt es weg – beim Fahren kostet es nichts):
##  * Wind: Laub, Zweige, Servietten, Becher und Palmwedel treiben, rollen und bleiben an Wänden hängen; kleine Windhosen
##    wirbeln sie hoch. Menge und Kraft nur aus Weather.wind (Flaute: nichts, Goldener Oktober: Laub, Gewitter: alles fliegt).
##  * Gewitter: schlägt ein Blitz in den Sand ein, spritzt der hoch und es bleibt ein echter Krater mit glühend verglaster
##    Mitte (Blitzröhre, Fulgurit). Man kann hineinlaufen (_retile), der Regen spült ihn langsam wieder zu.
## Nichts davon wirkt auf die Fahrphysik.

enum {LEAF, TWIG, PAPER, CUP, FROND}

const RANGE := 15.0                  # m um den Blickpunkt, darin fliegt etwas herum
const AMOUNT_Q := [60, 130, 240]      # Teile je Grafikstufe bei Sturm
const WIND_MIN := 3.2                # m/s mittlerer Wind: darunter liegt alles still, dann gibt es auch nichts
# je Art: Tempo, mit dem sie dem Wind folgt (1/s, klein = schwer) | Wind am Boden, ab dem sie abhebt (m/s) | Höhe über dem Boden
const FOLLOW := [7.0, 2.4, 6.0, 3.0, 3.6]
const LOOSE := [1.6, 5.5, 1.9, 2.4, 4.0]
const REST := [0.012, 0.01, 0.015, 0.035, 0.02]

const CRATERS := 14                  # so viele gleichzeitig (Feld krater im Gelände-Shader: 16)
const STAY := 100.0                  # s unverändert, danach spült ihn der Regen in WASH s zu
const WASH := 60.0
const CLEAR := 3.0                   # s: so schnell ist er weg, sobald kein Gewitter mehr ist
const COOL := 9.0                    # s, bis die Mitte nicht mehr glüht
const SUNK := 0.8                    # m: so tief zieht der Shader das Gelände unter dem Krater-Netz weg (wie terrain.gdshaderinc)

static var DEBRIS := 1.0             # Menge der herumfliegenden Teile
static var CRATER_SIZE := 1.0        # Größe der Krater

var walk: BeachWalk
var weather: Weather
var _q := 2
var _compat := false
var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _took := 0                       # µs, längstes Bild seit der letzten Ausgabe (Test)

var _mm: Array[MultiMesh] = []       # je Art
var _n := 0
var _kind := PackedInt32Array()
var _slot := PackedInt32Array()      # Platz im MultiMesh der Art
var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _rot: Array[Quaternion] = []
var _spin := PackedVector3Array()
var _floor := PackedFloat32Array()   # Boden darunter (Gelände, Terrasse, Tisch …)
var _size := PackedFloat32Array()
var _fade := PackedFloat32Array()    # 0..1 eingeblendet
var _gone := PackedByteArray()       # 1 = verschwindet gerade (im Wasser), danach neu
var _frame := 0
var _whirls: Array[Dictionary] = []  # Windhosen
var _drift: CPUParticles3D           # Sandfahnen flach über dem Boden
var _drift_mat: ShaderMaterial

var _sand: Image                     # Bodenmaske aus Blender (rot = Sand), nur im Gewitter geladen
var _craters: Array[Dictionary] = []
var _seen := {}                      # Teil -> Ort bei der letzten Wand-Prüfung
var _wet: BeachRain
var _roof: BeachRoof
var _blasts: Array[Dictionary] = []  # Partikel-Sätze, abwechselnd benutzt
var _next_blast := 0


func setup(w: BeachWalk, quality: int) -> void:
	walk = w
	weather = w.game.weather
	_q = clampi(quality, 0, 2)                 # Ultra und Max wie Hoch
	_compat = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	_rng.seed = randi()                      # aus dem Spiel-Zufall (beim Replay fest)
	_build_drift()
	for k in 3:
		_whirls.append({"age": 99.0, "life": 1.0, "at": Vector3.ZERO, "r": 2.0, "turn": 1.0, "dust": _build_whirl_dust()})
	_wet = BeachRain.new()
	add_child(_wet)
	_wet.setup(self, _q)
	_roof = BeachRoof.new()
	add_child(_roof)
	_roof.setup(self)
	if weather.roof_ready:
		set_roof(weather.roof_tex, weather.roof_rect)
	weather.changed.connect(_season)
	_season()


func _exit_tree() -> void:
	if walk == null or (walk.fx != null and walk.fx != self):      # neu betreten: der Nachfolger hat schon alles gesetzt
		return
	_craters.clear()
	_send_craters()
	_set_wet(0.0)
	_wet_ist = -1.0


func _wind_mean() -> float:
	return Weather.wind_mean * Weather.WIND_SCALE


## Boden nass machen (0 trocken .. 1 Dauerregen mit Pfützen).
var _wet_ist := -1.0               # so nass sieht der Sand gerade aus; -1 = gerade erst hier, gleich richtig


## Sand wird langsam nass und trocknet langsam (Szenario-Übergang).
func _step_wet(delta: float) -> void:
	var ziel := smoothstep(0.0, 0.45, weather.wet_now)
	if _wet_ist != ziel:
		_wet_ist = move_toward(_wet_ist, ziel, delta / 2.0)
		_set_wet(_wet_ist)


func _set_wet(v: float) -> void:
	if not is_instance_valid(walk.game):
		return
	var list: Array = [(walk.game.terrain as Terrain)._material, walk._track_mat]
	for c in _craters:
		list.append(c["mat"])
	for m: ShaderMaterial in list:
		if m:
			m.set_shader_parameter("nass", v)
			m.set_shader_parameter("tropft", 1.0 if weather and weather.rain_now > 0.0 else 0.0)


## Dachkarte an Regen, Schnee und Boden geben (BeachRoof).
func set_roof(tex: Texture2D, rect: Rect2) -> void:
	weather.set_roof(tex, rect)
	weather.roof_params((walk.game.terrain as Terrain)._material)
	if walk._track_mat:
		weather.roof_params(walk._track_mat)


func _season() -> void:
	if weather.wet_now > 0.0 or weather.snow_now > 0.0:
		_roof.start.call_deferred()
	_wet.set_rain(weather.rain_now)
	if _wet_ist < 0.0 or Weather.BLEND_TIME <= 0.0:
		_wet_ist = smoothstep(0.0, 0.45, weather.wet_now)
	_set_wet(_wet_ist)
	var w := _wind_mean()
	var want := 0
	if w >= WIND_MIN and weather.snow_now < 0.1:
		want = int(AMOUNT_Q[_q] * DEBRIS * lerpf(0.15, 1.0, smoothstep(WIND_MIN, 9.0, w)))
		if weather.autumn > 0.4 and weather.bare < 0.5:
			want = maxi(want, int(AMOUNT_Q[_q] * DEBRIS * 0.7))      # Herbst: die Blätter fallen
	_build_debris(want)
	var dry := weather.rain_now < 0.2
	_drift.emitting = w >= 5.0 and (dry or weather.storm > 0.0) and _q > 0
	_drift.visible = _drift.emitting
	var c := (Terrain.SAND_COLOR if dry else Color(0.55, 0.58, 0.6)) * Weather.lum        # nass fliegt kein Sand, nur Gischt vom Regen
	_drift_mat.set_shader_parameter("albedo", Color(c.r, c.g, c.b, 0.16 if dry else 0.12))
	if weather.storm > 0.0 and _blasts.is_empty():
		for k in 3:
			_blasts.append(_build_blast())
		_warm_up.call_deferred()


# ---------------------------------------------------------------- Herumfliegendes

func _build_debris(want: int) -> void:
	for n in find_children("Wirbel*", "MultiMeshInstance3D", false, false):
		n.free()
	_mm.clear()
	_n = want
	for a: Variant in [_kind, _slot, _pos, _vel, _spin, _floor, _size, _fade, _gone, _rot]:
		a.clear()
	if want <= 0:
		return
	var w := _wind_mean()
	var used := [0, 0, 0, 0, 0]
	for i in want:
		var kind := LEAF
		var pick := _rng.randf()
		if w > 8.0 and pick < 0.10:
			kind = TWIG
		elif w > 10.0 and pick < 0.14:
			kind = FROND
		elif pick > 0.95:
			kind = CUP
		elif pick > 0.89:
			kind = PAPER
		_kind.append(kind)
		_slot.append(used[kind])
		used[kind] += 1
		_pos.append(Vector3.ZERO)
		_vel.append(Vector3.ZERO)
		_spin.append(Vector3.ZERO)
		_rot.append(Quaternion(Vector3.UP, _rng.randf() * TAU))
		_floor.append(0.0)
		_size.append(_rng.randf_range(0.9, 1.6) if kind == LEAF else _rng.randf_range(0.8, 1.25))
		_fade.append(0.0)
		_gone.append(0)
	var meshes := [_leaf_mesh(), _twig_mesh(), _paper_mesh(), _cup_mesh(), _frond_mesh()]
	for kind in 5:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = meshes[kind]
		mm.instance_count = used[kind]
		_mm.append(mm)
		if used[kind] == 0:
			continue
		var mi := MultiMeshInstance3D.new()
		mi.name = "Wirbel%d" % kind
		mi.multimesh = mm
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = not _compat
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 0.75 if kind != CUP else 0.45
		mi.material_override = m
		mi.custom_aabb = AABB(Vector3(-200, -20, -200), Vector3(400, 80, 400))
		add_child(mi)
	for i in want:
		_mm[_kind[i]].set_instance_color(_slot[i], _tint(_kind[i]))
		_mm[_kind[i]].set_instance_transform(_slot[i], Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -50, 0)))
		_respawn(i, true)


func _tint(kind: int) -> Color:
	var v := _rng.randf_range(0.8, 1.15)
	match kind:
		TWIG:
			return Color(0.30, 0.22, 0.15) * v
		PAPER:
			return Color(0.88, 0.86, 0.82) * minf(v, 1.05)
		CUP:
			return Color(0.86, 0.84, 0.80) if _rng.randf() < 0.6 else Color(0.72, 0.16, 0.12)
		FROND:
			return Color(0.42, 0.46, 0.20) * v
	if _rng.randf() < maxf(weather.autumn * 1.7, 0.22):
		return [Color(0.80, 0.58, 0.13), Color(0.76, 0.38, 0.10), Color(0.58, 0.20, 0.10), Color(0.46, 0.30, 0.15), Color(0.68, 0.50, 0.20)].pick_random() * v
	return Color(0.30, 0.42, 0.13) * v


## Mitte des Bereichs: ein Stück vor der Kamera.
func _center() -> Vector3:
	var cam := walk._cam
	if cam == null or not cam.is_inside_tree():
		return walk._body.position
	var f := -cam.global_basis.z
	return cam.global_position + Vector3(f.x, 0.0, f.z).normalized() * 7.0


func _respawn(i: int, anywhere := false) -> void:
	var c := _center()
	var dir := Weather.wind.normalized()
	var side := Vector3(-dir.z, 0.0, dir.x)
	var p := c - dir * RANGE * _rng.randf_range(0.5, 1.0) + side * RANGE * _rng.randf_range(-1.0, 1.0)
	if anywhere:
		var a := _rng.randf() * TAU
		p = c + Vector3(cos(a), 0.0, sin(a)) * RANGE * sqrt(_rng.randf())
	var ground := _ground(p.x, p.z, 14.0)
	_floor[i] = ground
	var up := 0.05 if anywhere and _rng.randf() < 0.6 else _rng.randf_range(0.2, 3.5)
	_pos[i] = Vector3(p.x, ground + up, p.z)
	_seen.erase(i)
	_vel[i] = Weather.wind * 0.5 if up > 0.1 else Vector3.ZERO
	_spin[i] = Vector3.ZERO
	_fade[i] = 0.0
	_gone[i] = 0


## Höchste Fläche an der Stelle, von from_up m über dem Gelände aus gesehen; Wasser zählt als 0.
func _ground(x: float, z: float, from_up: float) -> float:
	var h := maxf(Geo.height(x, z), 0.0)
	var from := Vector3(x, h + from_up, z)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, Vector3(x, h - 0.6, z), BeachWalk.LAYER | BeachWalk.ROOF))
	return maxf((hit["position"] as Vector3).y, 0.0) if not hit.is_empty() else h


func _process(delta: float) -> void:
	if walk == null or walk._body == null or not walk.active:
		return
	var t0 := Time.get_ticks_usec()
	delta = minf(delta, 0.05)
	_t += delta
	_frame += 1
	_step_wet(delta)
	_step_whirls(delta)
	if _n > 0:
		_step_debris(delta)
	if _drift.emitting:
		var c := _center() - Weather.wind.normalized() * 9.0
		var y := maxf(Geo.height(c.x, c.z), 0.0)
		_drift.global_position = Vector3(c.x, y + 0.3, c.z)
		_drift.direction = Weather.wind.normalized()
		_drift_mat.set_shader_parameter("along", Weather.wind.normalized())
	_step_craters(delta)
	_step_blasts(delta)
	_took = maxi(_took, Time.get_ticks_usec() - t0)
	if walk.game._quit_after > 0.0 and int(_t) != int(_t - delta):      # nur in Tests
		var up := 0
		for i in _n:
			up += int(_pos[i].y - _floor[i] > 0.15)
		print("WIRBEL %d Teile, %d in der Luft, Wind %.1f, höchstens %.2f ms, %d Krater" % [_n, up, Weather.wind.length(), _took / 1000.0, _craters.size()])
		_took = 0


func _step_debris(delta: float) -> void:
	var c := _center()
	var wind := Weather.wind
	var speed := wind.length()
	var me := walk._body.position
	var my_v := walk._body.velocity
	var kick := Vector2(my_v.x, my_v.z).length() > 1.0
	var space := get_world_3d().direct_space_state
	var out := RANGE * 1.3
	for i in _n:
		var kind := _kind[i]
		var p := _pos[i]
		var v := _vel[i]
		var off := Vector2(p.x - c.x, p.z - c.z)
		if off.length_squared() > out * out or (_gone[i] == 1 and _fade[i] <= 0.0):
			_respawn(i)
			continue
		# alle vier Bilder schauen, was darunter und was im Weg ist
		if (i + _frame) % 4 == 0:
			_floor[i] = _ground(p.x, p.z, clampf(p.y - Geo.height(p.x, p.z) + 0.25, 0.25, 30.0))
			if v.length_squared() > 0.2:
				var from: Vector3 = _seen.get(i, p) + Vector3.UP * 0.06          # ab der letzten Prüfung, sonst rutscht es durch Zeltwände
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, p + Vector3.UP * 0.06 + v * delta * 5.0 + v.normalized() * 0.08, BeachWalk.LAYER))
				if not hit.is_empty() and (hit["normal"] as Vector3).y < 0.6:
					p = from - Vector3.UP * 0.06
					var nrm: Vector3 = hit["normal"]
					if nrm.dot(v) > 0.0:
						nrm = -nrm
					v = v.slide(nrm) * 0.5 + nrm * _rng.randf_range(0.2, 0.9)       # streift an der Wand entlang, manches bleibt davor liegen
			_seen[i] = p
		var h: float = p.y - _floor[i] - REST[kind]
		var on_ground: bool = h <= 0.01
		# Wind an der Stelle: am Boden schwächer, unruhig, dazu die Windhosen
		var gust := sin(p.x * 0.55 + _t * 2.1) + sin(p.z * 0.7 - _t * 1.7 + i * 0.13)
		var w := wind * (clampf(0.5 + h * 0.3, 0.5, 1.0) * (1.0 + 0.22 * gust))
		w.y = (1.5 + speed * 0.2) * sin(p.x * 0.8 - p.z * 0.6 + _t * 2.6 + i * 0.21) * clampf(1.6 - h * 0.28, -1.0, 1.0)
		for s in _whirls:
			if s["age"] < s["life"]:
				w += _whirl_wind(s, p)
		if kick and p.distance_squared_to(me) < 0.6:                         # der eigene Schritt wirbelt es auf
			v += my_v * 0.25 + Vector3.UP * 0.8
			on_ground = false
		var blow := Vector2(w.x, w.z).length()
		if _floor[i] <= 0.01 and Geo.height(p.x, p.z) < -0.02 and on_ground:   # im Wasser gelandet: treibt kurz und ist weg
			_gone[i] = 1
			v = wind * 0.05
		elif on_ground and blow < LOOSE[kind] and w.y < 1.5:
			v = v.lerp(Vector3.ZERO, 1.0 - exp(-7.0 * delta))
			v.y = 0.0
			_spin[i] = _spin[i].lerp(Vector3.ZERO, 1.0 - exp(-9.0 * delta))
			_rot[i] = _rot[i].slerp(_lying(_rot[i], kind), 1.0 - exp(-8.0 * delta))
		else:
			var k := 1.0 - exp(-FOLLOW[kind] * delta * (0.45 if on_ground else 1.0))
			v += (w - v) * k
			v.y -= 9.8 * delta
			if on_ground:
				if _rng.randf() < delta * 5.0:                                # hüpft, statt nur zu schleifen
					v.y = _rng.randf_range(0.5, 1.3) + 0.16 * blow
				else:
					v.y = maxf(v.y, 0.0)
			var roll := Vector3(v.z, 0.0, -v.x)                               # rollt in Flugrichtung, taumelt dabei
			var want := roll * (2.6 if kind != TWIG else 1.2) + Vector3(sin(i * 1.7 + _t), cos(i * 2.3 + _t * 1.3), sin(i * 0.9)) * minf(speed, 9.0) * 0.8
			_spin[i] = _spin[i].lerp(want, 1.0 - exp(-4.0 * delta))
		p += v * delta
		if p.y < _floor[i] + REST[kind]:
			p.y = _floor[i] + REST[kind]
			v.y = maxf(v.y, 0.0)
		var sp := _spin[i].length()
		if sp > 0.05:
			_rot[i] = (Quaternion(_spin[i] / sp, minf(sp, 22.0) * delta) * _rot[i]).normalized()
		_pos[i] = p
		_vel[i] = v
		_fade[i] = clampf(_fade[i] + delta * (-0.7 if _gone[i] == 1 else 2.0), 0.0, 1.0)
		_mm[kind].set_instance_transform(_slot[i], Transform3D(Basis(_rot[i]).scaled(Vector3.ONE * maxf(_fade[i] * _size[i], 0.001)), p))


## Liegend: flach auf dem Boden (Becher auf der Seite), Richtung bleibt.
func _lying(q: Quaternion, kind: int) -> Quaternion:
	var b := Basis(q)
	if kind == CUP:
		var axis := Vector3(b.y.x, 0.0, b.y.z)
		axis = axis.normalized() if axis.length() > 0.1 else Vector3.RIGHT
		return Basis(axis.cross(Vector3.UP).normalized(), axis, Vector3.UP).orthonormalized().get_rotation_quaternion()
	var up := Vector3.UP if b.y.y >= 0.0 else Vector3.DOWN
	return (Quaternion(b.y.normalized(), up) * q).normalized() if absf(b.y.y) < 0.9999 else q


# ---------------------------------------------------------------- Windhosen

func _step_whirls(delta: float) -> void:
	var w := _wind_mean()
	for s in _whirls:
		s["age"] += delta
		var dust: CPUParticles3D = s["dust"]
		if s["age"] < s["life"]:
			var at: Vector3 = s["at"] + Weather.wind * 0.22 * delta
			at.y = lerpf(at.y, maxf(Geo.height(at.x, at.z), 0.0), 1.0 - exp(-6.0 * delta))
			s["at"] = at
			dust.global_position = at + Vector3.UP * 0.15
			dust.emitting = weather.rain_now < 0.2 and s["age"] < s["life"] - 1.0 and Geo.height(at.x, at.z) > 0.1
			continue
		dust.emitting = false
		if w < 4.0 or s["age"] < s["life"] + s.get("pause", 0.0):
			continue
		var c := _center()
		var a := _rng.randf() * TAU
		var p := c + Vector3(cos(a), 0.0, sin(a)) * _rng.randf_range(1.0, 9.0)
		if absf(_ground(p.x, p.z, 8.0) - Geo.height(p.x, p.z)) > 0.4:          # nur im Freien
			continue
		p.y = maxf(Geo.height(p.x, p.z), 0.0)
		s["at"] = p
		s["age"] = 0.0
		s["life"] = _rng.randf_range(4.0, 8.0)
		s["pause"] = _rng.randf_range(1.0, 7.0) * lerpf(1.6, 0.5, smoothstep(4.0, 12.0, w))
		s["r"] = _rng.randf_range(1.0, 1.9)
		s["turn"] = 1.0 if _rng.randf() < 0.5 else -1.0


## Wind in einer Windhose: im Kreis, nach innen und nach oben.
func _whirl_wind(s: Dictionary, p: Vector3) -> Vector3:
	var d: Vector3 = p - s["at"]
	var r: float = s["r"]
	var flat := Vector2(d.x, d.z)
	var l := flat.length()
	if l > r * 3.0 or d.y > 5.0:
		return Vector3.ZERO
	var x := l / r
	var power: float = (3.0 + 0.4 * _wind_mean()) * sin(PI * clampf(s["age"] / s["life"], 0.0, 1.0))
	var n := Vector3(d.x, 0.0, d.z) / maxf(l, 0.05)
	var around := Vector3(-n.z, 0.0, n.x) * float(s["turn"])
	var ring := x * exp(1.0 - x)
	return (around * ring + n * -0.45 * ring + Vector3.UP * 0.85 * exp(-x * x * 0.6) * clampf(1.0 - d.y / 4.5, 0.0, 1.0)) * power - Weather.wind * 0.5 * ring


func _build_whirl_dust() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 10 if _q == 0 else 22
	p.lifetime = 1.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 0.9
	p.emission_ring_inner_radius = 0.3
	p.emission_ring_height = 0.1
	p.direction = Vector3.UP
	p.spread = 25.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.7
	p.gravity = Vector3.ZERO
	p.tangential_accel_min = 1.5
	p.tangential_accel_max = 3.0
	p.scale_amount_curve = _curve(0.5, 1.7)
	p.color_ramp = _ramp(0.0, 1.0)
	p.local_coords = false
	p.emitting = false
	_puff(p, Vector2(0.9, 0.9), 0.15, Color(Terrain.SAND_COLOR, 0.13))
	return p


## Sandfahnen, die der Wind flach über den Strand treibt.
func _build_drift() -> void:
	_drift = CPUParticles3D.new()
	_drift.amount = [20, 40, 70][_q]
	_drift.lifetime = 2.2
	_drift.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_drift.emission_box_extents = Vector3(16.0, 0.5, 16.0)
	_drift.spread = 5.0
	_drift.flatness = 1.0
	_drift.initial_velocity_min = 5.0
	_drift.initial_velocity_max = 9.0
	_drift.gravity = Vector3.ZERO
	_drift.scale_amount_min = 0.6
	_drift.scale_amount_max = 1.5
	_drift.local_coords = false
	_drift.color_ramp = _ramp(0.0, 1.0)
	_drift.emitting = false
	_drift_mat = _puff(_drift, Vector2(3.4, 0.4), 0.1, Color.WHITE)


# ---------------------------------------------------------------- Einschlag im Sand

## Freie Sandstelle für einen Blitz, meist im Blickfeld; Vector3.INF, wenn gerade keine zu finden ist.
func pick_spot() -> Vector3:
	var me := walk._body.position
	for k in 16:
		var a := walk._yaw + (_rng.randf_range(-0.8, 0.8) if _rng.randf() < 0.65 else _rng.randf() * TAU)
		var d := _rng.randf_range(5.0, 24.0)
		var p := me + Vector3(sin(a), 0.0, cos(a)) * d
		if _open_sand(p.x, p.z):
			p.y = Geo.height(p.x, p.z)
			return p
	return Vector3.INF


## Offener Sand: gemalt, trocken, nichts darauf oder darüber, kein Krater und niemand direkt daneben.
func _open_sand(x: float, z: float, tol := 0.08) -> bool:
	var h := Geo.height(x, z)
	if h < 0.3 or _sand_at(x, z) < 0.6:
		return false
	for c in _craters:
		if (c["at"] as Vector3).distance_to(Vector3(x, h, z)) < 2.4:
			return false
	for k in 17:                                             # Mitte und zwei Ringe: flache Bretter, Möbel, Menschen (haben Kollisionskörper)
		var o := Vector2.from_angle(k * TAU / 8.0) * (0.0 if k == 16 else (0.8 if k < 8 else 1.6))
		if absf(_ground(x + o.x, z + o.y, 12.0) - Geo.height(x + o.x, z + o.y) - offset(x + o.x, z + o.y)) > tol:
			return false
	return true


## Gemalter Sand an der Stelle 0..1 (das Gelände gibt sein Bild nach dem Aufbau wieder frei).
func _sand_at(x: float, z: float) -> float:
	if _sand == null:
		_sand = (load(Geo.DIR + "sand_maske.png") as Texture2D).get_image()
		if _sand.is_compressed():
			_sand.decompress()
	var p := (Geo.game_to_rel(x, z) - Geo.core.position) / Geo.core.size
	if p.x < 0.0 or p.y < 0.0 or p.x >= 1.0 or p.y >= 1.0:
		return 0.0
	return _sand.get_pixel(int(p.x * _sand.get_width()), int((1.0 - p.y) * (_sand.get_height() - 1))).r


## Was trifft der Blitz an dieser Stelle? Höhe der obersten Fläche (Dach, Baumkrone, Boden).
func top_at(x: float, z: float) -> float:
	return _ground(x, z, 16.0)


## Blitz irgendwo in der Nähe (Storm, auch Wasser und Mast): die Leute am Strand erschrecken.
func bolt(at: Vector3) -> void:
	if walk.people:
		walk.people.scare(at)
	if walk.guests:
		walk.guests.scare(at)


## Blitz ist hier an Land eingeschlagen (Storm): im Sand Fontäne und Krater, dazu die Druckwelle.
func strike(at: Vector3) -> void:
	var on_sand := _open_sand(at.x, at.z, 0.08 if walk.game.storm.auto else 0.4) and at.y - Geo.height(at.x, at.z) < 0.3
	var dist := at.distance_to(walk._body.position)
	print("STRANDBLITZ sand %s dist %.1f krater %d" % [on_sand, dist, _craters.size() + int(on_sand)])
	if on_sand:
		var r := _rng.randf_range(0.8, 1.2) * CRATER_SIZE
		_add_crater(at, r)
		_blast(at, r)
		(walk.game.sfx as Sfx).sand_rain(dist)
	walk.shock(at)


func _build_blast() -> Dictionary:
	var sand := Terrain.SAND_COLOR
	var b := {"age": 99.0, "mats": [], "all": []}
	# Säule, Kranz, Körner, Brocken, Staub, Rauch aus dem Loch: [Anzahl, Leben, Streuung, Tempo, Größe, weich, Farbe, Wachsen]
	for d: Array in [
			[130, 1.9, 11.0, Vector2(3.0, 13.0), 1.0, 0.3, Color(sand * 0.95, 1.0), Vector2(0.55, 1.9)],
			[150, 1.4, 50.0, Vector2(2.5, 9.0), 0.8, 0.3, Color(sand * 1.0, 0.95), Vector2(0.5, 1.9)],
			[20, 5.5, 75.0, Vector2(0.8, 3.0), 1.9, 0.6, Color(sand * 1.05, 0.34), Vector2(0.7, 2.6)],
			[12, 4.5, 14.0, Vector2(0.5, 1.2), 0.5, 0.15, Color(0.62, 0.62, 0.64, 0.24), Vector2(0.5, 2.8)]]:
		var p := _burst(d[0], d[1], d[2], d[3])
		p.scale_amount_curve = _curve(d[7].x, d[7].y)
		p.color_ramp = _ramp(1.0, 0.85)
		b["mats"].append([_puff(p, Vector2.ONE * float(d[4]), d[5], d[6]), d[6]])
		b["all"].append(p)
	var dust: CPUParticles3D = b["all"][2]
	dust.damping_min = 0.8
	dust.damping_max = 1.6
	var smoke: CPUParticles3D = b["all"][3]
	smoke.explosiveness = 0.1
	var grains := _burst(420, 1.9, 38.0, Vector2(4.0, 13.0))
	grains.scale_amount_min = 0.5
	var box := BoxMesh.new()
	box.size = Vector3(0.013, 0.03, 0.013)
	box.material = _lit(sand * 0.7)
	grains.mesh = box
	grains.particle_flag_align_y = true
	b["all"].append(grains)
	var clods := _burst(26, 2.2, 34.0, Vector2(4.0, 10.0))
	clods.scale_amount_min = 0.35
	clods.angular_velocity_min = -400.0
	clods.angular_velocity_max = 400.0
	var lump := SphereMesh.new()                                         # grob = kantiger Brocken
	lump.radius = 0.075
	lump.height = 0.11
	lump.radial_segments = 5
	lump.rings = 2
	lump.material = _lit(sand * 0.7)
	clods.mesh = lump
	b["all"].append(clods)
	return b


func _burst(amount: int, life: float, spread: float, v: Vector2) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = maxi(int(amount * [0.4, 0.65, 1.0][_q]), 6)
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = spread
	p.initial_velocity_min = v.x
	p.initial_velocity_max = v.y
	p.gravity = Vector3(0.0, -9.8, 0.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.3
	p.scale_amount_max = 1.2
	p.angle_max = 360.0
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func _blast(at: Vector3, r: float) -> void:
	if _blasts.is_empty():
		return
	var b := _blasts[_next_blast]
	_next_blast = (_next_blast + 1) % _blasts.size()
	b["age"] = 0.0
	for p: CPUParticles3D in b["all"]:
		p.position = at + Vector3.UP * 0.1
		p.scale = Vector3.ONE * lerpf(0.8, 1.15, clampf((r - 0.8) / 0.4, 0.0, 1.0))
		p.restart()
	for m: Array in b["mats"]:
		(m[0] as ShaderMaterial).set_shader_parameter("base", at.y - 0.15)
	# Staub und Rauch nimmt der Wind mit
	(b["all"][2] as CPUParticles3D).gravity = Weather.wind * 0.12 + Vector3.UP * 0.15
	(b["all"][3] as CPUParticles3D).gravity = Weather.wind * 0.1 + Vector3.UP * 0.5
	_tint_blast(b)


func _step_blasts(delta: float) -> void:
	for b in _blasts:
		if b["age"] < 7.0:
			b["age"] += delta
			_tint_blast(b)


## Unbeleuchtete Wolken: Tageslicht plus der Schein des Blitzes.
func _tint_blast(b: Dictionary) -> void:
	var l := minf(0.72 * Weather.lum + 0.7 * StrikeFx.pulse(b["age"]), 1.3)
	for m: Array in b["mats"]:
		var c: Color = m[1]
		(m[0] as ShaderMaterial).set_shader_parameter("albedo", Color(c.r * l, c.g * l, c.b * l, c.a))


## Beim Betreten einmal unter dem Boden zeichnen: Shader werden jetzt übersetzt statt beim ersten Einschlag.
func _warm_up() -> void:
	if walk._cam == null:
		return
	var c := _center()
	_add_crater(Vector3(c.x, Geo.height(c.x, c.z) - 3.0, c.z), 0.2, true)
	_blast(Vector3(c.x, Geo.height(c.x, c.z) - 18.0, c.z), 0.6)


# ---------------------------------------------------------------- Krater

## Form: Mulde mit aufgeworfenem, unregelmäßigem Rand. Rückgabe Höhe gegenüber dem Boden (m) am Abstand l und Winkel a.
static func _profile(c: Dictionary, l: float, a: float) -> float:
	var s: float = c["seed"]
	var x := l / (float(c["r"]) * (1.0 + 0.09 * sin(3.0 * a + s) + 0.06 * sin(7.0 * a + s * 2.0)))
	if x > 2.2:
		return 0.0
	var rim := exp(-pow((x - 1.12) / 0.27, 2.0)) * 0.3 * (1.0 + 0.35 * sin(5.0 * a + s * 3.0) + 0.25 * sin(11.0 * a + s))
	return float(c["depth"]) * (rim - (1.0 - smoothstep(0.12, 1.08, x)))


## Höhenunterschied durch Krater (für Kollision und Figuren).
func offset(x: float, z: float) -> float:
	var sum := 0.0
	for c in _craters:
		var dx: float = x - c["at"].x
		var dz: float = z - c["at"].z
		var l := sqrt(dx * dx + dz * dz)
		if l < c["r"] * 2.6 and not c["test"]:
			sum += _profile(c, l, atan2(dz, dx)) * c["solid"]
	return sum


func _add_crater(at: Vector3, r: float, test := false) -> void:
	while _craters.size() >= CRATERS + 1:                    # sollte nie nötig sein: ältere werden vorher zugespült
		_drop_crater(_craters[0])
	var c := {"at": at, "r": r, "depth": r * _rng.randf_range(0.34, 0.42), "seed": _rng.randf() * TAU, "age": 0.0, "solid": 1.0,
		"rate": 1.0, "test": test}
	var outer := r * 2.4 + 0.6
	const RINGS := 26
	const SEG := 48
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in RINGS + 1:
		var l := outer * pow(float(j) / RINGS, 1.15)
		for i in SEG + 1:
			var a := TAU * i / SEG
			var x := at.x + cos(a) * l
			var z := at.z + sin(a) * l
			var h := Geo.height(x, z)
			var e := 0.25
			st.set_normal(Vector3(Geo.height(x - e, z) - Geo.height(x + e, z), 2.0 * e, Geo.height(x, z - e) - Geo.height(x, z + e)).normalized())
			st.set_uv(Vector2(l / r, a))
			st.set_uv2(Vector2(_profile(c, l, a), (_profile(c, l + 0.03, a) - _profile(c, maxf(l - 0.03, 0.0), a)) / (0.03 + minf(l, 0.03))))
			st.add_vertex(Vector3(x, h if not test else at.y, z))
	for j in RINGS:
		for i in SEG:
			var q := j * (SEG + 1) + i
			for k: int in [q, q + SEG + 1, q + 1, q + 1, q + SEG + 1, q + SEG + 2]:
				st.add_index(k)
	var m := (walk.game.terrain as Terrain).crater_material()
	m.set_shader_parameter("mitte", Vector2(at.x, at.z))
	m.set_shader_parameter("zufall", c["seed"])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.extra_cull_margin = 1.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	c["node"] = mi
	c["mat"] = m
	_craters.append(c)
	_look(c)
	_send_craters()
	if test:
		c["age"] = STAY + WASH - 0.3                         # gleich wieder weg
		return
	walk.retile(at, r * 2.3)
	# zu viele: der älteste wird schnell zugespült
	var live := _craters.filter(func(o: Dictionary) -> bool: return o["rate"] == 1.0)
	if live.size() > CRATERS - 2:
		live[0]["rate"] = WASH / 6.0
		live[0]["age"] = maxf(live[0]["age"], STAY)


func _drop_crater(c: Dictionary) -> void:
	_craters.erase(c)
	(c["node"] as Node).queue_free()
	_send_craters()
	if not c["test"]:
		walk.retile(c["at"], c["r"] * 2.3)


## Wie stark der Krater noch zu sehen ist (1 frisch, 0 zugespült).
static func _left(c: Dictionary) -> float:
	return 1.0 - smoothstep(STAY, STAY + WASH, c["age"])


func _look(c: Dictionary) -> void:
	var m: ShaderMaterial = c["mat"]
	m.set_shader_parameter("rest", _left(c))
	m.set_shader_parameter("glut", exp(-float(c["age"]) * 3.0 / COOL) if c["age"] < COOL * 2.0 else 0.0)


func _step_craters(delta: float) -> void:
	for c: Dictionary in _craters.duplicate():
		if weather.storm < 0.5 and not c["test"] and c["rate"] < WASH / CLEAR:      # Gewitter vorbei (anderes Szenario): Boden gleich wieder heil
			c["rate"] = WASH / CLEAR
			c["age"] = maxf(c["age"], STAY)
		c["age"] += delta * c["rate"]
		var left := _left(c)
		if c["age"] >= STAY + WASH:
			_drop_crater(c)
			continue
		if c["age"] < COOL * 2.0 + 1.0 or left < 1.0:
			_look(c)
		if c["solid"] - left > 0.2:                          # begehbarer Boden zieht in Stufen nach
			c["solid"] = left
			walk.retile(c["at"], c["r"] * 2.3)


## Dem Gelände sagen, wo es unter den Krater-Netzen zurückweichen soll.
func _send_craters() -> void:
	var list := PackedVector4Array()
	for c in _craters:
		if not c["test"]:
			list.append(Vector4(c["at"].x, c["at"].z, c["r"] * 1.5 + 0.15, 0.0))
	var n := mini(list.size(), 16)
	list.resize(16)
	if walk and is_instance_valid(walk.game):
		for m: ShaderMaterial in [(walk.game.terrain as Terrain)._material, walk._track_mat]:
			if m:
				m.set_shader_parameter("krater", list)
				m.set_shader_parameter("krater_n", n)


# ---------------------------------------------------------------- Bausteine

func _puff(p: CPUParticles3D, size: Vector2, soft: float, col: Color) -> ShaderMaterial:
	var m := StrikeFx.puff_mat(12, soft)
	m.set_shader_parameter("albedo", col)
	var q := QuadMesh.new()
	q.size = size
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if p.get_parent() == null:
		add_child(p)
	return m


func _lit(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c.r, c.g, c.b)
	m.roughness = 0.95
	return m


func _curve(from: float, to: float) -> Curve:
	var c := Curve.new()
	c.max_value = 4.0
	c.add_point(Vector2(0.0, from))
	c.add_point(Vector2(1.0, to))
	return c


func _ramp(a: float, mid: float) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, a))
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.45, Color(1, 1, 1, mid))
	return g


## Netz aus Dreiecken (Farbe je Punkt als Helligkeit).
func _tris(points: Array, faces: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f: Array in faces:
		var a: Vector3 = points[f[0]]
		var b: Vector3 = points[f[1]]
		var c: Vector3 = points[f[2]]
		var n := (c - a).cross(b - a).normalized()
		for v: Vector3 in [a, b, c]:
			st.set_normal(n)
			st.set_color(Color.WHITE)
			st.add_vertex(v)
	return st.commit()


## Blatt mit Mittelfalte und Stiel, ca. 9 cm.
func _leaf_mesh() -> ArrayMesh:
	var pts: Array = [Vector3(0, 0, -0.045), Vector3(0, 0.004, -0.015), Vector3(0, 0.002, 0.02), Vector3(0, -0.006, 0.05),
		Vector3(-0.024, 0.011, -0.02), Vector3(-0.029, 0.014, 0.005), Vector3(-0.015, 0.006, 0.032),
		Vector3(0.024, 0.011, -0.02), Vector3(0.029, 0.014, 0.005), Vector3(0.015, 0.006, 0.032),
		Vector3(-0.0015, 0.0, -0.045), Vector3(0.0015, 0.0, -0.045), Vector3(0.004, 0.008, -0.075)]
	return _tris(pts, [[0, 4, 1], [4, 5, 1], [1, 5, 2], [5, 6, 2], [2, 6, 3], [0, 1, 7], [7, 1, 8], [1, 2, 8], [8, 2, 9], [2, 3, 9], [10, 11, 12]])


## Dünner Zweig mit einer Gabel, ca. 28 cm.
func _twig_mesh() -> ArrayMesh:
	var pts: Array = []
	var faces: Array = []
	for s: Array in [[Vector3(0, 0, -0.14), Vector3(0.015, 0.006, 0.02), 0.005], [Vector3(0.015, 0.006, 0.02), Vector3(-0.01, 0, 0.14), 0.0035],
			[Vector3(0.015, 0.006, 0.02), Vector3(0.07, 0.012, 0.09), 0.0028]]:
		var o := pts.size()
		for e in 2:
			for k in 3:
				var a := TAU * k / 3.0
				pts.append((s[e] as Vector3) + Vector3(cos(a), sin(a), 0.0) * float(s[2]))
		for k in 3:
			var n := (k + 1) % 3
			faces.append_array([[o + k, o + n, o + 3 + k], [o + n, o + 3 + n, o + 3 + k]])
	return _tris(pts, faces)


## Zerknitterte Serviette, ca. 14 cm.
func _paper_mesh() -> ArrayMesh:
	var pts: Array = []
	var faces: Array = []
	for j in 4:
		for i in 4:
			pts.append(Vector3((i - 1.5) * 0.046, 0.016 * sin(i * 2.1 + j * 1.3) + 0.012 * cos(j * 2.7 - i), (j - 1.5) * 0.044 + 0.006 * sin(i * 3.0)))
	for j in 3:
		for i in 3:
			var q := j * 4 + i
			faces.append_array([[q, q + 1, q + 4], [q + 1, q + 5, q + 4]])
	return _tris(pts, faces)


## Pappbecher ohne Aufdruck, offen, 9 cm hoch.
func _cup_mesh() -> ArrayMesh:
	var pts: Array = [Vector3(0, -0.045, 0)]
	var faces: Array = []
	for i in 10:
		var a := TAU * i / 10.0
		pts.append(Vector3(cos(a) * 0.027, -0.045, sin(a) * 0.027))
		pts.append(Vector3(cos(a) * 0.038, 0.045, sin(a) * 0.038))
	for i in 10:
		var a := 1 + i * 2
		var b := 1 + ((i + 1) % 10) * 2
		faces.append_array([[0, a, b], [a, a + 1, b], [b, a + 1, b + 1]])
	return _tris(pts, faces)


## Abgerissenes Stück Palmwedel, ca. 60 cm.
func _frond_mesh() -> ArrayMesh:
	var pts: Array = []
	var faces: Array = []
	for i in 11:
		var z := -0.3 + i * 0.055
		var y := 0.05 * sin((z + 0.3) * 4.5)
		var l := 0.17 * sin(PI * clampf((i + 1.5) / 12.0, 0.0, 1.0))
		for s: float in [-1.0, 1.0]:
			var o := pts.size()
			pts.append_array([Vector3(0, y, z), Vector3(0, y, z + 0.022), Vector3(s * l, y - 0.03, z + 0.09)])
			faces.append([o, o + 1, o + 2])
	var o2 := pts.size()
	pts.append_array([Vector3(-0.006, 0, -0.36), Vector3(0.006, 0, -0.36), Vector3(0, 0.05, 0.05), Vector3(0, 0.02, 0.31)])
	faces.append_array([[o2, o2 + 1, o2 + 2], [o2, o2 + 2, o2 + 3]])
	return _tris(pts, faces)
