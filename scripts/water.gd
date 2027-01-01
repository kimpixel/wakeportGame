class_name Water
extends Node3D
## Wasseroberfläche: ruhige Grundwellen + Heckwelle des Fahrers.
## Die Heckwelle entsteht aus Kreiswellen, die entlang der Fahrspur ausgesendet werden
## (überlagert ergibt das den typischen V-förmigen Wake). Die Höhenfunktion existiert
## identisch hier (für die Physik) und in shaders/water.gdshader (für die Grafik).

const FLAT_SHADER := preload("res://shaders/water.gdshader")
const DEPTH_SHADER := preload("res://shaders/water_depth.gdshader")
const WAKE_COUNT := 96   # reicht für zwei Fahrer (Spieler + NPC auf T1)
const WAKE_INTERVAL := 0.1
const WAKE_SPEED := 2.6
const WAKE_WIDTH := 0.9
const WAKE_K := 3.0
const WAKE_AMP := 0.2
const WAKE_DECAY := 0.55
const WAKE_LIFE := 5.6
## Bootswelle: eigene, viel größere Kreiswellen (längere Welle, breiter, lebt länger) – entlang der
## Fahrt ausgesendet ergibt das die große V-Welle hinter dem Boot. Gleiche Werte im Shader (BOAT_*).
const BOAT_COUNT := 32
const BOAT_INTERVAL := 0.25
const BOAT_SPEED := 3.2
const BOAT_WIDTH := 2.5
const BOAT_K := 1.25
const BOAT_AMP := 0.32
const BOAT_DECAY := 0.25
const BOAT_LIFE := 8.0
# Welle eines Blitzeinschlags: nur sichtbar (visible_height_at), nicht in height_at – gleiche Formel im Shader
const STRIKE_SPEED := 5.0
const STRIKE_WIDTH := 1.9
const STRIKE_K := 1.15
const STRIKE_DECAY := 0.3
const STRIKE_LIFE := 7.0
const STRIKE_RINGS := [0.5, 0.36, 0.24]   # m Höhe der drei Wellen, die nacheinander loslaufen
const STRIKE_GAP := 1.0                  # s dazwischen

# Windwellen wie im Shader (SEA, erste drei): Richtung gegen den Wind, Länge (m), Höhenanteil, Phase
const SEA := [[0.1, 8.5, 0.36, 0.0], [0.9, 5.7, 0.36, 1.7], [-0.55, 4.1, 0.28, 4.1]]
const SEA_NEAR := 58.0
const SEA_FAR := 76.0

## See je nach Wind, nur Optik (visible_height_at): die Physik rechnet immer mit derselben ruhigen Grundwelle (height_at),
## sonst wären die Ranglisten je Szenario verschieden.
static var WAVES := 1.0          # Faktor auf die Höhe der Windwellen
static var MIRROR := 1.0         # Stärke der Spiegelbilder im See
static var ROPES := 1.0          # Spiegelbild von Stahlseil und Zugleine aus ihrer wirklichen Lage (0 = wie früher aus dem Bild)

var swell := 1.0                 # sichtbarer Anteil der Grundwelle: 0 spiegelglatt … 1
var sea := 0.0                   # m Höhe der Windwellen
var _sea_k := PackedVector4Array()   # je Welle: Wellenzahl x, z, Kreisfrequenz, Phase
var _color_idx := 2
var _look := []                  # zuletzt gesetzte Werte
var sim_time := 0.0

## Wasser-Effekte (Einstellungen -> Wasser), je an/aus. Schlüssel = Shader-Schalter fx_*.
const FX_KEYS := ["detail", "fresnel", "glitter", "crest", "foam", "sharp", "clear", "ssr"]
## Spitze Wellenkämme: gleiche Formel in Physik (ambient) und Shader (wave)
static var sharp := true
var fx := {}                      # Schlüssel -> an/aus
var sun: DirectionalLight3D       # für Glitzern und Licht durch die Kämme
var env: Environment              # Himmelsfarbe für die Spiegelung
var _tex_a: NoiseTexture2D
var _tex_b: NoiseTexture2D
var _tex_foam: NoiseTexture2D

var _points := PackedVector4Array()
var _next := 0
var _emit_timers := {}   # pro Fahrer ein eigener Takt
var _boat_points := PackedVector4Array()
var _live := PackedVector4Array()    # laufende Kreiswellen in diesem Schritt (rings_near)
var _live_t := -1.0
var _boat_next := 0
## Pool-Becken (6-Stair Pool): eigene Kreiswellen (Heckwelle, Landung, Sturz im Becken), nur dort sichtbar und
## wirksam; das Wasser im Becken nutzt denselben Shader wie der See (_pool_material).
var _pool_points := PackedVector4Array()
var _pool_next := 0
var _no_boat := PackedVector4Array()
var _strikes := PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO])   # Blitzeinschläge (strike)
var _strike_next := 0
var _strike_count := 0
var _boat_timer := 0.0
const PATCH_SIZE := 160.0          # feines Gitter rund um den Fahrer
const LAKE_RECT := Rect2(-490.0, -635.0, 595.0, 720.0)   # ganzer See in Spielkoordinaten
const COARSE_CELL := 4.0            # m Rasterweite des groben Gitters

## Boote (FilmCrew.finish): in ihrem Rumpf wird kein Wasser gezeichnet (Cut). Zu sehen ist immer höchstens eins.
static var hulls: Array = []
const CUT_RANGE := 120.0

## Dem folgt das feine Wassergitter (normalerweise der Fahrer).
var follow: Node3D
## Features (für das Wasser in den Pool-Becken, FeatureSet.pool_level)
var features: FeatureSet

var _material: ShaderMaterial
var _coarse_material: ShaderMaterial
var _pool_material: ShaderMaterial
var _patch: MeshInstance3D
var _cell := 0.5
## Spurkarte hinter den Brettern (null ohne Desktop-Renderer bzw. ohne Bild): nur Optik
var trail: WakeTrail


func _ready() -> void:
	add_to_group("wasser")
	var wd := Weather.STORM_WIND
	var wa := atan2(wd.z, wd.x)
	for s: Array in SEA:
		var k: float = TAU / float(s[1])
		_sea_k.append(Vector4(cos(wa + s[0]) * k, sin(wa + s[0]) * k, sqrt(9.81 * k), s[3]))
	_points.resize(WAKE_COUNT)
	for i in WAKE_COUNT:
		_points[i] = Vector4(0.0, 0.0, -1000.0, 0.0)
	_boat_points.resize(BOAT_COUNT)
	_no_boat.resize(BOAT_COUNT)
	for i in BOAT_COUNT:
		_boat_points[i] = Vector4(0.0, 0.0, -1000.0, 0.0)
		_no_boat[i] = Vector4(0.0, 0.0, -1000.0, 0.0)
	_pool_points.resize(WAKE_COUNT)
	for i in WAKE_COUNT:
		_pool_points[i] = Vector4(0.0, 0.0, -1000.0, 0.0)

	var compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	for k: String in FX_KEYS:
		fx[k] = true
	_tex_a = _noise_tex(256, 0.012, true, 11)
	_tex_b = _noise_tex(256, 0.02, true, 23)
	_tex_foam = _noise_tex(256, 0.03, false, 37)
	_material = _make_material(compat)
	_coarse_material = _make_material(compat)
	_coarse_material.set_shader_parameter("use_wake", false)
	# Das grobe Gitter sinkt zwischen zwei Punkten (4 m) ab: das muss ganz unter dem feinen geschehen. Sonst klafft an dessen Kante eine
	# Lücke, die als heller Strich mit dem Fahrer über den See wandert
	_coarse_material.set_shader_parameter("hole_half", PATCH_SIZE * 0.5 - COARSE_CELL - 2.0)
	_pool_material = _make_material(compat)
	_pool_material.set_shader_parameter("boat_points", _no_boat)
	_pool_material.set_shader_parameter("strike_waves", false)
	var cells := _cell_tex()
	for m: ShaderMaterial in [_material, _coarse_material, _pool_material]:
		m.set_shader_parameter("storm_wind", Vector2(cos(wa), sin(wa)))
		m.set_shader_parameter("foam_cells", cells)          # Schaumnetz der Spur und Schollen der Lava
	if WakeTrail.supported():
		# Spurkarte (Schaum, Rinne, Glätte hinter den Brettern): nur Optik, gelesen vom feinen Gitter und den Pool-Becken
		trail = WakeTrail.new()
		trail.water = self
		add_child(trail)
		for m: ShaderMaterial in [_material, _pool_material]:
			m.set_shader_parameter("trail_foam", trail.foam_texture())
			m.set_shader_parameter("trail_shape", trail.shape_texture())

	var cut := Cut.new()
	cut.water = self
	add_child(cut)

	# Feines Gitter (Wellen + Heckwelle), folgt dem Fahrer in ganzen Gitterschritten.
	# Im Browser gröber, damit es auch auf schwächeren Rechnern flüssig läuft.
	_cell = 1.0 if OS.has_feature("web") else 0.5
	var fine := PlaneMesh.new()
	fine.size = Vector2(PATCH_SIZE, PATCH_SIZE)
	fine.subdivide_width = int(PATCH_SIZE / _cell) - 1
	fine.subdivide_depth = int(PATCH_SIZE / _cell) - 1
	fine.material = _material
	_patch = MeshInstance3D.new()
	_patch.mesh = fine
	_patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_patch.extra_cull_margin = 2.0
	add_child(_patch)

	# Grobes Gitter für den restlichen See; unter dem feinen Gitter abgesenkt.
	var coarse := PlaneMesh.new()
	coarse.size = LAKE_RECT.size
	coarse.subdivide_width = int(LAKE_RECT.size.x / COARSE_CELL)
	coarse.subdivide_depth = int(LAKE_RECT.size.y / COARSE_CELL)
	coarse.material = _coarse_material
	var cm := MeshInstance3D.new()
	cm.mesh = coarse
	cm.position = Vector3(LAKE_RECT.get_center().x, 0.0, LAKE_RECT.get_center().y)
	cm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cm.extra_cull_margin = 2.0
	add_child(cm)


func _make_material(compat: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FLAT_SHADER
	m.set_shader_parameter("detail_a", _tex_a)
	m.set_shader_parameter("detail_b", _tex_b)
	m.set_shader_parameter("foam_noise", _tex_foam)
	m.set_shader_parameter("sea_waves", preload("res://assets/water/wellen.png"))
	return m


## Nahtlos kachelnde Rauschtextur (als Normal-Map für die Oberflächenstruktur oder als Graustufen).
func _noise_tex(size: int, freq: float, normal: bool, seed_: int) -> NoiseTexture2D:
	var nz := FastNoiseLite.new()
	nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nz.frequency = freq
	nz.fractal_octaves = 4
	nz.seed = seed_
	var tex := NoiseTexture2D.new()
	tex.width = size
	tex.height = size
	tex.seamless = true
	tex.generate_mipmaps = true
	tex.noise = nz
	if normal:
		tex.as_normal_map = true
		tex.bump_strength = 6.0
	return tex


## Zellen-Rauschen für alten Schaum: hell auf den Zellgrenzen, so reißt er zu einem Netz auf statt zu Flecken.
func _cell_tex() -> NoiseTexture2D:
	var nz := FastNoiseLite.new()
	nz.noise_type = FastNoiseLite.TYPE_CELLULAR
	nz.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	nz.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	nz.cellular_jitter = 1.0
	nz.frequency = 0.045
	nz.fractal_type = FastNoiseLite.FRACTAL_NONE
	nz.seed = 53
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.generate_mipmaps = true
	tex.invert = true                  # 1 = Zellgrenze
	tex.noise = nz
	return tex


## Meldet dem Shader, wo das Boot gerade liegt: innen im Rumpf (Form wie FilmCrew._section) lässt er das Wasser weg, sonst schwappt es
## sichtbar durch den Boden. Läuft als Letztes im Bild, wenn das Boot schon an seinem neuen Platz ist (sonst hinkt das Loch hinterher).
class Cut extends Node:
	var water: Water
	var _on := false

	func _ready() -> void:
		process_priority = 1000

	func _process(_delta: float) -> void:
		var cam := get_viewport().get_camera_3d()
		var boat: Node3D = null
		for b: Variant in Water.hulls:
			if is_instance_valid(b) and (b as Node3D).is_visible_in_tree():
				boat = b
		var on := boat != null and cam != null and cam.global_position.distance_to(boat.global_position) < CUT_RANGE
		if on != _on:
			_on = on
			for m: ShaderMaterial in [water._material, water._coarse_material, water._pool_material]:
				m.set_shader_parameter("boat_on", on)
		if on:
			var inv := Projection(boat.global_transform.affine_inverse())
			for m: ShaderMaterial in [water._material, water._coarse_material, water._pool_material]:
				m.set_shader_parameter("boat_inv", inv)


## Aus WakeTrail, je Bild: Spurkarte an/aus und ihr Fenster (x, z der Ecke, 1 / Kantenlänge, m je Bildpunkt).
func set_trail(on: bool, rect: Vector4) -> void:
	for m: ShaderMaterial in [_material, _pool_material]:
		m.set_shader_parameter("trail_on", on)
		if on:
			m.set_shader_parameter("trail_rect", rect)
			m.set_shader_parameter("trail_look", Vector4(WakeTrail.FOAM, WakeTrail.LACE, WakeTrail.AIR, WakeTrail.RELIEF))
			m.set_shader_parameter("trail_calm", Vector2(WakeTrail.CALM, WakeTrail.ROUGH))


## Wasserfarbe: 0 Türkis (bisher, wie eine Meeresbucht), 1 Seeblau, 2 je nach Szenario (Weather.WATER_COLORS).
## Der Browser-Renderer belichtet heller.
func set_color(idx: int) -> void:
	_color_idx = idx
	_look = []
	if idx == 2:
		return                     # setzt _step_look
	var compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var deep: Color
	var shallow: Color
	if idx == 0:
		deep = Color(0.0, 0.27, 0.29) if compat else Color(0.0, 0.26, 0.29)
		shallow = Color(0.06, 0.46, 0.44) if compat else Color(0.08, 0.52, 0.5)
	else:
		deep = Color(0.02, 0.11, 0.2) if compat else Color(0.03, 0.13, 0.24)
		shallow = Color(0.08, 0.22, 0.34) if compat else Color(0.1, 0.26, 0.4)
	for m: ShaderMaterial in [_material, _coarse_material, _pool_material]:
		m.set_shader_parameter("deep_color", deep)
		m.set_shader_parameter("shallow_color", shallow)


## See nach Wetter: Wellen, Kräuselung und Spiegelung aus dem mittleren Wind, Farbe aus dem Szenario. Läuft im Übergang mit.
func _step_look() -> void:
	var w := Weather.wind_mean * Weather.WIND_SCALE
	var now := [w, Weather.rain_look, Weather.water_deep, Weather.water_shallow, WAVES, MIRROR]
	if now == _look:
		return
	_look = now
	swell = lerpf(0.05, 1.0, smoothstep(0.6, 3.0, w))
	sea = 0.36 * pow(clampf((w - 2.0) / 13.0, 0.0, 1.0), 0.65) * WAVES
	var ripple := lerpf(0.03, 1.0, smoothstep(0.4, 3.5, w)) + 0.8 * smoothstep(4.0, 15.0, w)
	var light := smoothstep(0.7, 1.3, w) * (1.0 - smoothstep(2.5, 5.0, w))      # Kräuselung in Feldern
	var glass := 1.0 - smoothstep(0.7, 2.6, w)
	var mirror := lerpf(1.0, 0.35, smoothstep(3.5, 9.0, w)) * MIRROR
	var hell := 0.85 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 1.0
	for m: ShaderMaterial in [_material, _coarse_material, _pool_material]:
		var pool := m == _pool_material               # Becken: windgeschützt, Höhe wie in der Physik
		m.set_shader_parameter("swell", 1.0 if pool else swell)
		m.set_shader_parameter("sea", 0.0 if pool else sea)
		m.set_shader_parameter("ripple_amt", clampf(ripple, 0.4, 1.0) if pool else ripple)
		m.set_shader_parameter("patchy", 0.0 if pool else light)
		m.set_shader_parameter("glass", 0.0 if pool else glass)
		m.set_shader_parameter("mirror", mirror)
		m.set_shader_parameter("whitecaps", 0.0 if pool else smoothstep(5.0, 13.0, w) * 0.8)
		m.set_shader_parameter("rain_amt", Weather.rain_look)
		if _color_idx == 2:
			m.set_shader_parameter("deep_color", Weather.water_deep * hell)
			m.set_shader_parameter("shallow_color", Weather.water_shallow * hell)


var _pool_clear := false
var _cable_a := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _cable_b := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _tow_a := PackedVector4Array([Vector4.ZERO, Vector4.ZERO])
var _tow_b := PackedVector4Array([Vector4.ZERO, Vector4.ZERO])

## Rauschbild für Schaum und Böen (Weather._step_gusts: Gischt genau über den Schaumstreifen).
func foam_picture() -> Texture2D:
	return _tex_foam


## Klares Poolwasser (DemoLook): braucht den Shader mit Szenentiefe, auch wenn die Durchsicht im See aus ist.
func set_pool_clear(on: bool) -> void:
	if on == _pool_clear:
		return
	_pool_clear = on
	_pool_material.set_shader_parameter("klar", 1.0 if on else 0.0)
	set_fx("clear", fx["clear"])


## Stahlseil einer Anlage (i = 0 T2, 1 T1) für das Spiegelbild, Mitte zwischen den Strängen. Im Browser ohne Wirkung.
func set_cable(i: int, a: Vector3, b: Vector3) -> void:
	_cable_a[i] = a
	_cable_b[i] = b
	for m: ShaderMaterial in [_material, _coarse_material, _pool_material]:
		m.set_shader_parameter("seil_a", _cable_a)
		m.set_shader_parameter("seil_b", _cable_b)
		m.set_shader_parameter("seile_an", ROPES)


## Zugleine eines Fahrers (i = 0 Spieler, 1 NPC), je Bild: Griff, Aufhängung, Durchhang (Rider._rope_at).
func set_tow(i: int, a: Vector3, b: Vector3, sag: float, color: Color) -> void:
	_tow_a[i] = Vector4(a.x, a.y, a.z, 0.0)
	_tow_b[i] = Vector4(b.x, b.y, b.z, sag)
	var c := color.srgb_to_linear()
	for m: ShaderMaterial in [_material, _coarse_material, _pool_material]:
		m.set_shader_parameter("leine_a", _tow_a)
		m.set_shader_parameter("leine_b", _tow_b)
		m.set_shader_parameter("leine_farbe", Vector3(c.r, c.g, c.b))
		m.set_shader_parameter("seile_an", ROPES)


## Szenario „Lava“ (LavaFx): Risse, glühende Spur, Blasen, Helligkeit.
## Die Karten der Kruste kommen erst dazu, wenn das Szenario zum ersten Mal läuft.
func set_lava_look(v: Vector4, tiefe: float) -> void:
	for m: ShaderMaterial in [_material, _coarse_material, _pool_material]:
		m.set_shader_parameter("lava_look", v)
		m.set_shader_parameter("lava_tiefe", tiefe)
		m.set_shader_parameter("kruste_hoehe", load("res://assets/water/kruste_hoehe.jpg"))
		m.set_shader_parameter("kruste_relief", load("res://assets/water/kruste_relief.jpg"))


## Schoko-See (SchokoFx): Marmor, Sahne in der Spur, Streusel, Falten.
func set_schoko_look(v: Vector4) -> void:
	for m: ShaderMaterial in [_material, _coarse_material, _pool_material]:
		m.set_shader_parameter("schoko_look", v)


## Weltraum (WeltraumFx): Spiegelbild, Tiefe, Sternenstaub, Spur; dazu die Nebelkarte (im Browser auf dem gemeinsamen Platz, siehe unten).
func set_weltall_look(v: Vector4, karte: Texture2D) -> void:
	var compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	for m: ShaderMaterial in [_material, _coarse_material, _pool_material]:
		m.set_shader_parameter("all_look", v)
		m.set_shader_parameter("kruste_hoehe" if compat else "all_karte", karte)


## Nikolaus-Session (EisFx): Bedeckung, Schnee, Rinne, Splitter. Im Browser teilen sich Eis und Lava einen Platz für ihre Karte (dort sind nur
## 16 Bilder je Shader erlaubt), darum setzt jedes Szenario seine beim Start neu.
func set_eis_look(v: Vector4) -> void:
	var compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	for m: ShaderMaterial in [_material, _coarse_material, _pool_material]:
		m.set_shader_parameter("eis_look", v)
		m.set_shader_parameter("kruste_hoehe" if compat else "eis_karte", load("res://assets/water/eis.png"))


## Einen Wasser-Effekt an/aus. Durchsicht und Spiegelbilder (nur Desktop) brauchen die Szenentiefe und gehen zusammen: dann
## läuft das feine Gitter mit dem (transparenten) Tiefen-Shader, sonst mit dem schnellen.
func set_fx(key: String, on: bool) -> void:
	fx[key] = on
	if key == "sharp":
		sharp = on
	var depth: bool = fx["clear"] or (fx["ssr"] and RenderingServer.get_current_rendering_method() != "gl_compatibility")
	for m: ShaderMaterial in [_material, _coarse_material, _pool_material]:
		var sh: Shader = DEPTH_SHADER if depth or (_pool_clear and m == _pool_material) else FLAT_SHADER
		if m.shader != sh:
			m.shader = sh
		for k: String in FX_KEYS:
			m.set_shader_parameter("fx_" + k, fx[k])


func step(delta: float) -> void:
	sim_time += delta


## Wird vom Fahrer jeden Physikschritt aufgerufen, solange das Brett im Wasser ist.
## Aufprall (Landung): eine einzelne, starke Kreiswelle an dieser Stelle.
func impact(pos: Vector3, strength: float) -> void:
	_add_point(pos, strength)
	if trail:
		trail.stamp(pos, strength)      # Schaumkranz in der Spurkarte, nur Optik


## Blitzeinschlag: Kreiswellen, leuchtender Ring und Schaumteppich. Nur gezeichnet: height_at bleibt, die Physik merkt
## nichts; Fahrer, Bojen, SUPs und Boote heben sich sichtbar mit (visible_height_at).
func strike(pos: Vector3, strength: float) -> void:
	_strikes[_strike_next] = Vector4(pos.x, pos.z, sim_time, strength)
	_strike_next = (_strike_next + 1) % _strikes.size()


func _update_strikes() -> void:
	var n := 0
	for i in _strikes.size():
		if _strikes[i].w > 0.0 and sim_time - _strikes[i].z < 10.0:
			n = i + 1
	if n == 0 and _strike_count == 0:
		return
	_strike_count = n
	for m: ShaderMaterial in [_material, _coarse_material, _pool_material]:
		m.set_shader_parameter("strike_count", n)
		m.set_shader_parameter("strikes", _strikes)


## Neue Kreiswelle: im Pool-Becken in dessen eigene Liste, sonst in die des Sees.
func _add_point(pos: Vector3, strength: float) -> void:
	if pool_level(pos.x, pos.z) > FeaturePart.NONE:
		_pool_points[_pool_next] = Vector4(pos.x, pos.z, sim_time, strength)
		_pool_next = (_pool_next + 1) % WAKE_COUNT
		return
	_points[_next] = Vector4(pos.x, pos.z, sim_time, strength)
	_next = (_next + 1) % WAKE_COUNT


func emit_wake(pos: Vector3, strength: float, delta: float, emitter := 0) -> void:
	var t: float = _emit_timers.get(emitter, 0.0) - delta
	_emit_timers[emitter] = t
	if t > 0.0:
		return
	_emit_timers[emitter] = WAKE_INTERVAL
	_add_point(pos, strength)


## Bootswelle: jeden Physikschritt vom fahrenden Boot (Heck). Stärke aus dem Bootstempo: langsam klein,
## ab ca. 7 m/s richtig groß (Kamm bis ca. 0,6 m über dem See).
func emit_boat_wake(pos: Vector3, speed: float, delta: float) -> void:
	_boat_timer -= delta
	if _boat_timer > 0.0:
		return
	_boat_timer = BOAT_INTERVAL
	if speed < 1.5:
		return
	var s := 1.4 * smoothstep(1.5, 9.0, speed)
	_boat_points[_boat_next] = Vector4(pos.x, pos.z, sim_time, s)
	_boat_next = (_boat_next + 1) % BOAT_COUNT


## Das Boot platscht nach einem Sprung ins Wasser: eine Bootswelle und ein Schaumkranz.
func boat_splash(pos: Vector3, strength: float) -> void:
	_boat_points[_boat_next] = Vector4(pos.x, pos.z, sim_time, strength)
	_boat_next = (_boat_next + 1) % BOAT_COUNT
	if trail:
		trail.stamp(pos, strength * 2.0)


## Nur die Bootswellen weg (das Boot vom Strand fährt nicht mehr, gleich beginnt vielleicht eine Runde).
func clear_boat_wake() -> void:
	for i in BOAT_COUNT:
		_boat_points[i] = Vector4(0.0, 0.0, -1000.0, 0.0)


func clear_wake() -> void:
	for i in WAKE_COUNT:
		_points[i] = Vector4(0.0, 0.0, -1000.0, 0.0)
		_pool_points[i] = Vector4(0.0, 0.0, -1000.0, 0.0)
	clear_boat_wake()
	if trail:
		trail.clear()


## Wasserhöhe an (x, z). min_age blendet ganz frische Wellen aus
## (damit der Fahrer nicht von seiner eigenen Bugwelle geschoben wird).
func height_at(x: float, z: float, min_age := 0.0) -> float:
	var pl := pool_level(x, z)
	if pl > FeaturePart.NONE:
		# im Pool: eigener Wasserspiegel mit denselben Grundwellen und den Kreiswellen aus dem Becken
		return pl + ambient(x, z, sim_time) + _rings(_pool_points, x, z, min_age)
	var h := ambient(x, z, sim_time) + _rings(_points, x, z, min_age)
	for p: Vector4 in _boat_points:
		var age := sim_time - p.z
		if age < 0.0 or age > BOAT_LIFE:
			continue
		var dx := x - p.x
		var dz := z - p.y
		h += boat_ring(sqrt(dx * dx + dz * dz), age, p.w)
	return h


## Für schwimmende Features (FeatureRaft): Kreiswellen (Heckwelle, Aufprall) und Bootswellen, die gerade höchstens reach m um mid
## herum ankommen, damit nicht jeder Messpunkt alle durchrechnet. Dazu passend ring_height.
func rings_near(mid: Vector2, reach: float) -> Array[PackedVector4Array]:
	if _live_t != sim_time:                    # je Schritt einmal: was überhaupt noch läuft
		_live_t = sim_time
		_live.clear()
		for p: Vector4 in _points:
			if sim_time - p.z <= WAKE_LIFE:
				_live.append(p)
	var wake := PackedVector4Array()
	var most := reach + WAKE_WIDTH * 2.0
	for p: Vector4 in _live:
		var age := sim_time - p.z
		if age >= 0.0 and absf(Vector2(p.x, p.y).distance_to(mid) - WAKE_SPEED * age - 0.3) < most:
			wake.append(p)
	var boat := PackedVector4Array()
	for p: Vector4 in _boat_points:
		var age := sim_time - p.z
		if age >= 0.0 and age <= BOAT_LIFE and absf(Vector2(p.x, p.y).distance_to(mid) - BOAT_SPEED * age - 0.5) < reach + BOAT_WIDTH * 2.0:
			boat.append(p)
	return [wake, boat]


func ring_height(near: Array[PackedVector4Array], x: float, z: float) -> float:
	var h := 0.0
	for p: Vector4 in near[0]:
		h += ring(sqrt((x - p.x) * (x - p.x) + (z - p.y) * (z - p.y)), sim_time - p.z, p.w)
	for p: Vector4 in near[1]:
		h += boat_ring(sqrt((x - p.x) * (x - p.x) + (z - p.y) * (z - p.y)), sim_time - p.z, p.w)
	return h


## Wasserhöhe, wie man sie sieht: height_at plus wave_lift (Wind, Blitzeinschläge). Nur für die Optik (Lage von Figuren,
## Bojen, Gischt), nie für Fahrphysik oder Wertung.
func visible_height_at(x: float, z: float) -> float:
	return height_at(x, z) + wave_lift(x, z)


## Unterschied zwischen sichtbarer Fläche und Physik: Windwellen bzw. geglättete Grundwelle, dazu Blitzwellen. 0 im Pool-Becken.
func wave_lift(x: float, z: float) -> float:
	if (swell == 1.0 and sea == 0.0 and _strike_count == 0) or pool_level(x, z) > FeaturePart.NONE:
		return 0.0
	var h := strike_wave(x, z)
	if swell != 1.0:
		h += ambient(x, z, sim_time) * (swell - 1.0)
	if sea > 0.0 and _patch:
		var far := Vector2(x - _patch.position.x, z - _patch.position.z).length()
		if far < SEA_FAR:
			var w := 0.0
			for i in 3:
				var k := _sea_k[i]
				w += float(SEA[i][2]) * (exp(sin(k.x * x + k.y * z - k.z * sim_time + k.w)) - 1.2661) * 0.69
			var group := 0.72 + 0.28 * sin(x * 0.047 - z * 0.071 + sim_time * 0.21) * sin(x * 0.083 + z * 0.039 - sim_time * 0.13)
			h += w * sea * group * (1.0 - smoothstep(SEA_NEAR, SEA_FAR, far))
	return h


## Sichtbare Wellen für Schwimmendes, das sich im Shader bewegt (wasserpark.gdshader): dieselben Werte wie im Wasser.
func float_params(m: ShaderMaterial) -> void:
	m.set_shader_parameter("sim_time", sim_time)
	m.set_shader_parameter("spitz", sharp)
	m.set_shader_parameter("swell", swell)
	m.set_shader_parameter("sea", sea)
	m.set_shader_parameter("sea_k", _sea_k)
	m.set_shader_parameter("hole_center", Vector2(_patch.position.x, _patch.position.z))
	m.set_shader_parameter("strike_count", _strike_count)
	m.set_shader_parameter("strikes", _strikes)


## Wellen der Blitzeinschläge an (x, z), 0 ohne Gewitter und im Pool-Becken.
func strike_wave(x: float, z: float) -> float:
	if _strike_count == 0 or pool_level(x, z) > FeaturePart.NONE:
		return 0.0
	var h := 0.0
	for s: Vector4 in _strikes:
		var age := sim_time - s.z
		if s.w <= 0.0 or age < 0.0 or age > STRIKE_LIFE + 2.0 * STRIKE_GAP:
			continue
		var r := sqrt((x - s.x) * (x - s.x) + (z - s.y) * (z - s.y))
		for k in 3:
			h += strike_ring(r, age - k * STRIKE_GAP, s.w * float(STRIKE_RINGS[k]))
	return h


static func strike_ring(r: float, age: float, strength: float) -> float:
	if age < 0.0 or age > STRIKE_LIFE:
		return 0.0
	var front := STRIKE_SPEED * age
	var d := r - front
	var env := exp(-d * d / (STRIKE_WIDTH * STRIKE_WIDTH))
	var decay := (1.0 - exp(-age * 5.0)) * exp(-age * STRIKE_DECAY) / sqrt(1.0 + 0.12 * front) \
		* (1.0 - smoothstep(STRIKE_LIFE - 2.0, STRIKE_LIFE, age))
	return strength * env * decay * cos(d * STRIKE_K)


## Summe der Kreiswellen (Heckwelle, Aufprall) an (x, z).
func _rings(points: PackedVector4Array, x: float, z: float, min_age: float) -> float:
	var h := 0.0
	for p: Vector4 in points:
		var age := sim_time - p.z
		if age < min_age or age > WAKE_LIFE:
			continue
		var dx := x - p.x
		var dz := z - p.y
		h += ring(sqrt(dx * dx + dz * dz), age, p.w)
	return h


## Wasserspiegel eines Pool-Beckens (6-Stair Pool) an (x, z) oder FeaturePart.NONE (dort gilt der See).
func pool_level(x: float, z: float) -> float:
	return features.pool_level(x, z) if features and not features.pools.is_empty() else FeaturePart.NONE


static func ambient(x: float, z: float, t: float) -> float:
	return 0.045 * _wave(x * 0.31 + z * 0.17 + t * 1.15) \
		+ 0.03 * _wave(-x * 0.23 + z * 0.47 + t * 1.6) \
		+ 0.018 * _wave(x * 0.71 - z * 0.53 + t * 2.3)


## Grundwelle wie im Shader: Sinus oder spitz (exp(sin): spitze Kämme, flache Täler).
static func _wave(a: float) -> float:
	return (exp(sin(a)) - 1.2661) * 0.69 if sharp else sin(a)


static func ring(r: float, age: float, strength: float) -> float:
	var front := WAKE_SPEED * age + 0.3
	var d := r - front
	var env := exp(-d * d / (WAKE_WIDTH * WAKE_WIDTH))
	var decay := (1.0 - exp(-age * 3.0)) * exp(-age * WAKE_DECAY) / sqrt(1.0 + 0.35 * front)
	return strength * WAKE_AMP * env * decay * cos(d * WAKE_K)


static func boat_ring(r: float, age: float, strength: float) -> float:
	var front := BOAT_SPEED * age + 0.5
	var d := r - front
	var env := exp(-d * d / (BOAT_WIDTH * BOAT_WIDTH))
	var decay := (1.0 - exp(-age * 2.0)) * exp(-age * BOAT_DECAY) / sqrt(1.0 + 0.15 * front)
	return strength * BOAT_AMP * env * decay * cos(d * BOAT_K)


func _process(_delta: float) -> void:
	_step_look()
	if follow:
		var c := follow.global_position
		var step := _cell * 2.0
		var at := Vector3(roundf(c.x / step) * step, 0.0, roundf(c.z / step) * step)
		if at != _patch.position:
			_patch.position = at
			RenderingServer.instance_teleport(_patch.get_instance())      # nur das Gitter rückt nach, das Wasser nicht (Bewegungsunschärfe)
	var hole := Vector2(_patch.position.x, _patch.position.z)
	for m: ShaderMaterial in [_material, _coarse_material, _pool_material]:
		m.set_shader_parameter("sim_time", sim_time)
		m.set_shader_parameter("hole_center", hole)
	_update_strikes()
	_material.set_shader_parameter("wake_points", _points)
	_material.set_shader_parameter("boat_points", _boat_points)
	_pool_material.set_shader_parameter("wake_points", _pool_points)
	if features:
		for p in features.pools:
			if p.water_mesh and p.water_mesh.material_override != _pool_material:
				p.water_mesh.material_override = _pool_material   # Wasser im Becken wie der See
	if sun:
		var to_sun := sun.global_transform.basis.z.normalized()
		for m: ShaderMaterial in [_material, _coarse_material, _pool_material]:
			m.set_shader_parameter("sun_dir", to_sun)
			m.set_shader_parameter("sun_color", sun.light_color)
			m.set_shader_parameter("sun_energy", sun.light_energy if sun.visible else 0.0)
			if env:
				m.set_shader_parameter("sky_color", env.fog_light_color)
