class_name DemoLook
extends RefCounted
## „Demo-Bild“: das beste Bild für Videos und Vorführungen, Leistung zweitrangig (Nutzervorgabe). Regler im F4-Panel „Demo-Bild“,
## Test --demo-bild[=NAME=WERT,…]. Nur Optik und nur am Desktop (Forward+). Aus (Standard) bleibt das Spiel genau, wie es ist.
## Im Spiel schaltet es die Grafikstufe: Ultra und Max (LEVELS), Strand und Fahren gleich.
## Weather.apply ruft am Ende apply() auf; hier steht alles, was das Demo-Bild an Umgebung, Sonne und Materialien ändert, und wie es
## wieder zurückgeht.

static var ON := false                  # Hauptschalter: alles darunter an/aus (Vorher-Nachher-Vergleich); setzt die Grafikstufe

# --- Farbe
static var TONE := 2                    # Tone Mapping: 0 Filmic (Spiel), 1 ACES (kräftig), 2 AgX (wie Film, helle Stellen bleiben weich)
static var EXPOSURE := 1.6             # Belichtung (AgX ist von sich aus dunkler als Filmic)
static var CONTRAST := 1.15             # Kontrast
static var POLAR := 0.7                 # Polfilter: tieferes Himmelsblau am Tag
static var SATURATION := 1.25           # Farbsättigung
static var WARMTH := 0.0                # Farbtemperatur: über 0 wärmer, unter 0 kühler
static var SPLIT := 0.25                # Film-Look: Schatten bläulich-türkis, Lichter warm

# --- Licht
static var RIDE_NEAR := true            # Strand-Licht auch beim Fahren: Kontaktschatten (SSAO), Glow, feine weiche Schatten
static var CONTACT := true              # feine Kontaktschatten (neu in Godot 4.8): Füße, Bindung, Kies, Fugen
static var RIDE_FOG := true             # beim Fahren Lichtstrahlen im Dunst wie am Strand
static var GI := true                   # Global Illumination: Licht prallt von Sand, Holz und Wiese ab
static var GI_POWER := 1.5              # Stärke der Global Illumination
static var GI_SHOP := 0.8               # Shop: so viel vom eingebackenen Licht (Lampen, Himmel) kommt zur Global Illumination dazu, 0 = sehr dunkel
static var GI_WARM := 1.0               # nimmt dem Himmelslicht das Blau (sonst wird Sand im Schatten bläulich)
static var HUTS := 0.5                  # Hütten an T1, T2 und Grill: Tageslicht durch die offenen Seiten, 0 = aus (mit Global Illumination fast schwarz)
static var SHOP_LAMPS := 0.85           # Shop: Helligkeit der Lampen (1 = wie im Spiel, mit der helleren Belichtung strahlt dann alles)
static var SSS := false                 # Haut: Licht dringt ein (Subsurface Scattering). Aus: gibt jeder Figur vor dem Wasser einen hellen Rand, nur für Nahaufnahmen an Land
static var SSS_POWER := 0.3             # Stärke bei der Haut

# --- Nebel, Wasser, Schärfe
static var EARLY_FOG := true            # Early Bird: echter Nebel im Raum, in dem Wald und Leute Schatten und Strahlen werfen
static var FOG_DENSITY := 0.688         # Menge des Nebels
static var FOG_HEIGHT := 0.811          # m: so hoch steigt er über dem Wasser
static var FOG_PATCHES := 0.516         # Schwaden: 0 = gleichmäßig, 1 = mit klaren Lücken
static var FOG_MOTION := 0.3            # Bewegung: Ziehen und Quellen des Dampfs, 0 = steht still, 1 = volles Windtempo
static var MORNING := 1.2               # Early Bird: kühler Dunst gegen goldene Sonne (0 = alles warm wie im Spiel)
static var EARLY_CLOUDS := 0.25         # Early Bird: Morgenwolken (0 = wolkenlos wie im Spiel, 1 = fast bedeckt)
static var POOL := true                 # Pool: klares Wasser und tanzende Lichtlinien am Boden (Kaustik)
static var POOL_POWER := 1.0            # Stärke der Lichtlinien
static var SHARP := 1.0                 # Bild größer rechnen und verkleinern: 1 = aus, 1.5 – 2 = sehr glatte Kanten, sehr teuer

## Was die Grafikstufen über Hoch einschalten; alles, was hier nicht steht (Farbe, Kontaktschatten, Pool, Dampf), haben beide
const LEVELS := {
	3: {"GI": false, "RIDE_FOG": false},
	4: {"GI": true, "RIDE_FOG": true},
}

const RIDE_SHADOW := 150.0              # m: Schattenkarte beim Fahren (Strand 90), näher = schärfer
const FOG_LENGTH := 120.0               # m: Reichweite des feinen Dunstes
const FOG_GRID := Vector2i(128, 96)     # sein Raster (Spiel: 64, 64)
const HUT_T1 := AABB(Vector3(0.0, 3.95, 0.0), Vector3(6.75, 2.6, 4.3))     # Hütten in ihren eigenen Achsen (build_t1.py DACH, build_starthaus_t2.py)
const HUT_T2 := AABB(Vector3(-3.15, 1.3, -2.5), Vector3(6.3, 2.6, 5.0))
const HUT_GRILL := AABB(Vector3(-1.95, -0.1, -5.2), Vector3(3.65, 3.0, 10.4))
const HUT_EDGE := 0.3                   # m: so weich läuft es nach außen aus
const LUT := 24                         # Stufen je Farbe der Farbtabelle

static var _skins: Array[WeakRef] = []
static var _lut: ImageTexture3D
static var _lut_key := []
static var _was := false                # zuletzt eingeschaltet: einmal alles zurückstellen
static var _by_hand := false            # --demo-bild: die Grafikstufe ändert nichts daran
static var _scale := 1.0                # Auflösung der Grafikstufe (main.gd _apply_quality)
static var _fog: FogVolume
static var _bank: MeshInstance3D
static var _bank_mat: ShaderMaterial
static var _huts: Array[ReflectionProbe] = []
static var _huts_day := -1.0             # Tageslicht bei der letzten Aufnahme ihrer Spiegelung
static var _drift := Vector2.ZERO        # m: Weg der Schwaden mit dem Wind
static var _time := 0.0
static var _pool_floor: ShaderMaterial


static func supported() -> bool:
	return RenderingServer.get_current_rendering_method() == "forward_plus"


static func on() -> bool:
	return ON and supported()


## F4-Panel: Werte gleich anwenden.
static func debug_changed() -> void:
	Weather.debug_changed()


## Grafikstufe gewählt (main.gd _apply_quality): setzt die Schalter, danach lassen sie sich im F4-Panel einzeln ändern.
static func set_level(q: int) -> void:
	if _by_hand or not supported():
		return
	ON = LEVELS.has(q)
	Weather.VOL_HALF = q < 4                            # Wolken in voller Auflösung
	var me: Script = load("res://scripts/demo_look.gd")
	for k: String in LEVELS.get(q, {}):
		me.set(k, LEVELS[q][k])


## --demo-bild=GI=0,TONE=1 …
static func parse(text: String) -> void:
	ON = true
	_by_hand = true
	var me: Script = load("res://scripts/demo_look.gd")
	for part in text.split(",", false):
		var kv := part.split("=")
		var old: Variant = me.get(kv[0])
		if kv.size() < 2 or old == null:
			push_warning("DemoLook: %s gibt es nicht" % part)
			continue
		if old is bool:
			me.set(kv[0], kv[1].to_float() > 0.5)
		elif old is int:
			me.set(kv[0], kv[1].to_int())
		else:
			me.set(kv[0], kv[1].to_float())


# ---------------------------------------------------------------- vor Weather: Fragen an das Demo-Bild

## Strand-Licht beim Fahren?
static func ride_near() -> bool:
	return on() and RIDE_NEAR


static func ride_fog() -> bool:
	return on() and RIDE_FOG


## Early Bird bekommt Morgenwolken: Bedeckung für die plastischen Wolken (0 = wie im Spiel).
static func morning_clouds(scenario: String) -> float:
	return EARLY_CLOUDS if on() and scenario == "earlybird" else 0.0


## Early Bird: dunkles Türkis zwischen den Schwaden (Foto des Nutzers) statt des milchigen Tons, der den Nebel im Spiel ersetzt.
static func morning_water(scenario: String, colors: Array) -> Array:
	return [Color(0.015, 0.17, 0.165), Color(0.07, 0.32, 0.29)] if on() and EARLY_FOG and scenario == "earlybird" else colors


# ---------------------------------------------------------------- Umgebung

## Am Ende von Weather.apply: v = Zustand des Wetters (Weather._target), up = Sonne über dem Horizont 0..1.
static func apply(w: Weather, v: Dictionary, up: float) -> void:
	if not supported():
		return
	var active := on()
	if not active and not _was:
		return
	_was = active
	var env := w.env
	var glut := w.lava_look()                               # Szenario „Lava“: eigene Farben, Kontrast und Sättigung machten Basalt und Glut knallrot
	env.tonemap_mode = [Environment.TONE_MAPPER_FILMIC, Environment.TONE_MAPPER_ACES, Environment.TONE_MAPPER_AGX][clampi(TONE, 0, 2)] if active and glut < 0.5 else Environment.TONE_MAPPER_FILMIC
	env.adjustment_enabled = active
	if active:
		var tag := w.daylight                               # nachts mehr Licht und weniger Kontrast, sonst säuft das Schwarz ab
		var hell := lerpf(EXPOSURE * _night_gain(tag), 1.0, glut)
		env.tonemap_exposure *= hell
		env.glow_hdr_threshold *= hell   # Glow misst nach der Belichtung: sonst strahlt jede helle Fläche aus
		env.glow_hdr_scale *= hell
		env.adjustment_brightness = 1.0
		env.adjustment_contrast = lerpf(1.0, CONTRAST, tag * (1.0 - glut))
		env.adjustment_saturation = lerpf(1.0, SATURATION, tag * (1.0 - glut))
		env.adjustment_color_correction = _table() if glut < 0.5 else null
	w.sky_polar(POLAR if active else 0.0)
	_apply_gi(w, active)
	_apply_huts(w, active and GI and GI_POWER > 0.0 and HUTS > 0.0)
	w.sun.shadow_contact_shadows_allow = active and CONTACT   # Projekteinstellung contact_shadow ist an, alle anderen Lichter lehnen ab
	_apply_fog(w, v, up, active and EARLY_FOG)
	_apply_skins(active and SSS)
	_apply_pools(w, active and POOL)
	_apply_scale(w)


## Global Illumination (SDFGI): Raster um die Kamera, feinste Zellen 20 cm. Der Himmel geht über die Spiegelungskarte ein, sein Blau
## nimmt GI_WARM dort heraus; mehr als vier Stufen brachten die Grafikkarte (8 GB) zum Stehen.
static func _apply_gi(w: Weather, active: bool) -> void:
	var on_now := active and GI and GI_POWER > 0.0
	var env := w.env
	if on_now:
		env.sdfgi_cascades = 4
		env.sdfgi_min_cell_size = 0.2
		env.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_75_PERCENT
		env.sdfgi_use_occlusion = true
		env.sdfgi_bounce_feedback = 0.4
		env.sdfgi_read_sky_light = true
		env.sdfgi_energy = GI_POWER
	if env.sdfgi_enabled != on_now:
		env.sdfgi_enabled = on_now
	RenderingServer.global_shader_parameter_set("gi_an", 1.0 if on_now else 0.0)     # Schoko-See: helle Kronen bekämen innen schwarze Löcher
	w.sky_tint(Color(1.0, 1.0, 1.0).lerp(Color(1.16, 1.0, 0.74), GI_WARM) if on_now else Color.WHITE)


## Anteil des eingebackenen Shop-Lichts neben der Global Illumination (ShopInside); ohne sie gilt es ganz, wie im Spiel.
static func shop_fill() -> float:
	return GI_SHOP if on() and GI and GI_POWER > 0.0 else 0.0


## Nachts wird heller belichtet (apply).
static func _night_gain(day: float) -> float:
	return lerpf(1.6, 1.0, day)


## Lampen im Shop: sie brennen Tag und Nacht gleich, dürfen die hellere Belichtung also nicht mitmachen.
static func shop_lamps(day: float) -> float:
	return SHOP_LAMPS / _night_gain(day) if on() else 1.0


## Offene Hütten an T1 und T2 und die Grillhütte: für das 20-cm-Raster der Global Illumination sind die Bretter und Pfosten lichtdicht, innen blieb es
## auch mittags fast schwarz. Je Hütte ein Kasten, in dem stattdessen ein gleichmäßiges Tageslicht nach Uhrzeit und Wetter gilt.
static func _apply_huts(w: Weather, active: bool) -> void:
	_huts = _huts.filter(func(p: Variant) -> bool: return is_instance_valid(p))
	if active and _huts.is_empty():
		var spots := [[Transform3D(Basis(Vector3.UP, Terrain.T1_YAW), Vector3(Terrain.T1_POS.x, 0.0, Terrain.T1_POS.y)), HUT_T1]]
		for kind: Array in [["starthaus_t2", HUT_T2], ["grillhuette", HUT_GRILL]]:
			for it: Dictionary in BeachProps.items(kind[0]):
				spots.append([BeachProps.place(it), kind[1]])
		for s: Array in spots:
			var box: AABB = (s[1] as AABB).grow(HUT_EDGE)
			var p := ReflectionProbe.new()
			p.size = box.size
			p.blend_distance = HUT_EDGE
			p.box_projection = true
			p.max_distance = 80.0
			p.ambient_mode = ReflectionProbe.AMBIENT_COLOR
			p.update_mode = ReflectionProbe.UPDATE_ONCE
			p.transform = (s[0] as Transform3D) * Transform3D(Basis(), box.get_center())
			w.add_child(p)
			_huts.append(p)
	var again := absf(w.daylight - _huts_day) > 0.15
	if active and again:
		_huts_day = w.daylight
	for p in _huts:
		p.visible = active
		if active:
			p.ambient_color = Color(0.55, 0.68, 1.0).lerp(Color(1.0, 0.97, 0.92), w.daylight)     # Himmel und heller Sand
			p.ambient_color_energy = w.env.ambient_light_energy * HUTS
			if again:
				p.position.y += 0.001                    # UPDATE_ONCE nimmt nur nach dem Verschieben neu auf


## Farbtabelle: Temperatur und getrennte Färbung von Schatten und Lichtern. Nur neu gerechnet, wenn sich ein Regler ändert.
static func _table() -> ImageTexture3D:
	var key := [WARMTH, SPLIT]
	if _lut and _lut_key == key:
		return _lut
	_lut_key = key
	var layers: Array[Image] = []
	var n := float(LUT - 1)
	for b in LUT:
		var bytes := PackedByteArray()
		bytes.resize(LUT * LUT * 3)
		var i := 0
		for g in LUT:
			for r in LUT:
				var c := grade(Color(r / n, g / n, b / n))
				bytes[i] = roundi(c.r * 255.0)
				bytes[i + 1] = roundi(c.g * 255.0)
				bytes[i + 2] = roundi(c.b * 255.0)
				i += 3
		layers.append(Image.create_from_data(LUT, LUT, false, Image.FORMAT_RGB8, bytes))
	_lut = ImageTexture3D.new()
	_lut.create(Image.FORMAT_RGB8, LUT, LUT, LUT, false, layers)
	return _lut


static func grade(c: Color) -> Color:
	var l := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
	var mid := 4.0 * l * (1.0 - l)                       # Schwarz und Weiß bleiben neutral
	var low := mid * (1.0 - smoothstep(0.1, 0.6, l)) * SPLIT
	var high := mid * smoothstep(0.35, 0.8, l) * SPLIT
	var t := WARMTH * 0.16 * mid
	return Color(c.r + t - 0.05 * low + 0.06 * high, c.g + t * 0.2 + 0.015 * low + 0.02 * high, c.b - t + 0.06 * low - 0.06 * high).clamp()


# ---------------------------------------------------------------- Early Bird: Nebel im Raum

## Zwei Lagen: Dampf dicht über dem Wasser (nebelbank.gdshader, je Bildpunkt gerechnet, statt mist.gdshader; Vorlage ist ein Foto des
## Nutzers) und sehr feiner Dunst im Volumennebel der Engine (FogVolume, folgt der Kamera) mit Schatten und Strahlen.
static func _apply_fog(w: Weather, v: Dictionary, up: float, on_now: bool) -> void:
	var mist: float = v["mist"]
	on_now = on_now and mist > 0.0 and float(v["storm"]) <= 0.0 and FOG_DENSITY > 0.0
	if _fog and not is_instance_valid(_fog):
		_fog = null
	if not on_now:
		if _fog and _fog.visible:
			_fog.visible = false
			_bank.visible = false
			RenderingServer.environment_set_volumetric_fog_volume_size(64, 64)
		return
	if _fog == null:
		_fog = FogVolume.new()
		_fog.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/morgennebel.gdshader")
		_fog.material = m
		_fog.visible = false
		w.add_child(_fog)
		_bank_mat = ShaderMaterial.new()
		_bank_mat.shader = load("res://shaders/nebelbank.gdshader")
		_bank_mat.render_priority = 9                  # nach dem (durchsichtigen) Wasser, wie der Bodennebel des Spiels
		_bank_mat.set_shader_parameter("rauschen", steam_noise())
		_bank = w.screen_quad(_bank_mat)
	if not _fog.visible:
		_fog.visible = true
		_bank.visible = true
		RenderingServer.environment_set_volumetric_fog_volume_size(FOG_GRID.x, FOG_GRID.y)
	w.cool_morning(MORNING * mist)
	w.sky_polar(minf(POLAR * 1.4, 1.0))
	var sun := w.sun.light_color * Color(1.0, 0.88, 0.62) * up       # goldener als die Sonne selbst
	var sky := w.env.fog_light_color * 0.5
	_bank_mat.set_shader_parameter("dichte", 0.4 * mist * FOG_DENSITY)
	_bank_mat.set_shader_parameter("hoehe", FOG_HEIGHT)
	_bank_mat.set_shader_parameter("schwaden", FOG_PATCHES)
	_bank_mat.set_shader_parameter("sonne_farbe", Vector3(sun.r, sun.g, sun.b))
	_bank_mat.set_shader_parameter("himmel_farbe", Vector3(sky.r, sky.g, sky.b))
	_bank_mat.set_shader_parameter("zur_sonne", w.sun.basis.z)
	_fog.size = Vector3(FOG_LENGTH * 2.0, 24.0, FOG_LENGTH * 2.0)
	var fm := _fog.material as ShaderMaterial
	fm.set_shader_parameter("dichte", 0.0018 * mist * FOG_DENSITY)
	fm.set_shader_parameter("hoehe", 5.0)
	var env := w.env
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0002 * mist * FOG_DENSITY
	env.volumetric_fog_albedo = Color(0.94, 0.97, 1.0)
	env.volumetric_fog_emission = env.fog_light_color
	env.volumetric_fog_emission_energy = 0.15
	env.volumetric_fog_anisotropy = 0.5
	env.volumetric_fog_length = FOG_LENGTH
	env.volumetric_fog_detail_spread = 2.0
	env.volumetric_fog_ambient_inject = 0.5
	env.volumetric_fog_gi_inject = 1.0
	env.volumetric_fog_sky_affect = 0.0
	env.volumetric_fog_temporal_reprojection_amount = 0.9
	w.sun.light_volumetric_fog_energy = 1.2 * up
	w.hide_mist()


## Rauschbild für die Fetzen (rechnet im Hintergrund): verwirbelte Fäden statt runder Flecken.
static func steam_noise() -> NoiseTexture3D:
	var nz := FastNoiseLite.new()
	nz.frequency = 0.035
	nz.fractal_octaves = 4
	nz.domain_warp_enabled = true
	nz.domain_warp_amplitude = 22.0
	nz.domain_warp_frequency = 0.03
	var tex := NoiseTexture3D.new()
	tex.width = 96
	tex.height = 48
	tex.depth = 96
	tex.seamless = true
	tex.noise = nz
	return tex


## Je Bild (Weather._process): der Dunst folgt der Kamera, der Dampf zieht mit dem Wind, langsam und ohne Böen (Nutzer: wenig Bewegung).
static func step(w: Weather, delta: float) -> void:
	if _fog == null or not is_instance_valid(_fog) or not _fog.visible:
		return
	_time += delta * FOG_MOTION
	_drift += (Vector2(Weather.wind.x, Weather.wind.z).normalized() * Weather.wind_mean * Weather.WIND_SCALE + Vector2(0.25, 0.1)) * delta * FOG_MOTION
	_bank_mat.set_shader_parameter("zug", _drift)
	_bank_mat.set_shader_parameter("zeit", _time)
	var cam := w.get_viewport().get_camera_3d()
	if cam:
		_fog.global_position = Vector3(cam.global_position.x, _fog.size.y * 0.5 - 0.6, cam.global_position.z)


# ---------------------------------------------------------------- Haut

## Hautmaterial anmelden (Fahrer, Gäste, NPCs).
static func skin(m: Material) -> void:
	var b := m as BaseMaterial3D
	if b == null:
		return
	for r in _skins:
		if r.get_ref() == b:
			return
	_skins.append(weakref(b))
	if on() and SSS:
		_set_skin(b, true)


static func _apply_skins(on_now: bool) -> void:
	if on_now:
		RenderingServer.sub_surface_scattering_set_quality(RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_HIGH)
	for r in _skins:
		var b := r.get_ref() as BaseMaterial3D
		if b:
			_set_skin(b, on_now)
	_skins = _skins.filter(func(r: WeakRef) -> bool: return r.get_ref() != null)


static func _set_skin(b: BaseMaterial3D, on_now: bool) -> void:
	b.subsurf_scatter_enabled = on_now
	if not on_now:
		return
	b.subsurf_scatter_skin_mode = true
	b.subsurf_scatter_strength = SSS_POWER


# ---------------------------------------------------------------- Pool

static func _apply_pools(w: Weather, on_now: bool) -> void:
	if not w.is_inside_tree():
		return
	for n in w.get_tree().get_nodes_in_group("pool_becken"):
		dress_pool(n as MeshInstance3D, on_now)
	w.get_tree().call_group("wasser", "set_pool_clear", on_now)


## Becken (Boden und Wände) mit Kaustik statt der einfachen Farbe; das alte Material merkt sich der Knoten.
static func dress_pool(mi: MeshInstance3D, on_now := on() and POOL) -> void:
	if FeaturePart.hot:
		return                                  # Szenario „Lava“: dort ist das Becken aus Fels (FeaturePart.set_hot)
	if not mi.has_meta("anstrich"):
		mi.set_meta("anstrich", mi.material_override)
	if not on_now:
		mi.material_override = mi.get_meta("anstrich")
		return
	if _pool_floor == null:
		_pool_floor = ShaderMaterial.new()
		_pool_floor.shader = load("res://shaders/pool_boden.gdshader")
	_pool_floor.set_shader_parameter("kraft", POOL_POWER)
	mi.material_override = _pool_floor


# ---------------------------------------------------------------- Schärfe

## Auflösung der Grafikstufe merken; das Demo-Bild rechnet darüber hinaus.
static func base_scale(s: float) -> void:
	_scale = s


static func _apply_scale(w: Weather) -> void:
	if not w.is_inside_tree():
		return
	var vp := w.get_viewport()
	var s := _scale * (clampf(SHARP, 1.0, 2.0) if on() else 1.0)
	if not is_equal_approx(vp.scaling_3d_scale, s):
		vp.scaling_3d_scale = s
