class_name SpraySheet
extends MeshInstance3D
## "Wasserwand": Gischt-Vorhang beim Schneiden (nach Fotos vom Wakeport): kein Partikelhaufen, sondern eine
## zusammenhängende, dünne Wasserwand. Die Kante gibt laufend Wasser ab ("Scheiben"); jede Scheibe
## bleibt, wo sie die Kante verlassen hat, und fliegt ballistisch: flach von der Kante weg, im Bogen
## hoch, weit hinter dem Fahrer zurück ins Wasser. Jedes Bild wird aus allen Scheiben ein Band
## aufgespannt (Zeilen = flache bis steilste Flugbahn). Wie es aussieht, macht shaders/wasserwand.gdshader: an der
## Kante ein dünner, klarer Wasserfilm, der im Flug weiß wird und zerreißt (Löcher, Finger in Flugrichtung, am Ende
## Fetzen). Wo das Wasser wieder aufkommt, endet die Wand: was dort liegen bleibt, zeichnet die Spurkarte (WakeTrail).
## Höhe und Weite kommen vom Kantendruck (strength 0..1).

const SHADER := preload("res://shaders/wasserwand.gdshader")

const LIFE := 1.25              # s, so lange fliegt das Wasser (Länge des Vorhangs)
## je Grafikstufe (Niedrig, Mittel, Hoch): s zwischen zwei Scheiben, Zeilen von der flachsten zur steilsten Flugbahn
const EMIT_Q := [0.05, 0.035, 0.025]
const ROWS_Q := [5, 7, 9]
static var quality := 2         # Grafikstufe, gesetzt in main.gd _apply_quality
## Form (live regelbar im Debug-Overlay F4, Reiter "Wasserwand")
static var WALL_BASE := 1.1        # m: so lang ist der Ansatz an der Kante (Teil des Bretts im Wasser)
static var WALL_SPEED_MIN := 0.0   # m/s Abwurf bei wenig Kantendruck
static var WALL_SPEED_MAX := 12.068   # m/s bei voller Stärke
static var WALL_ANG_LOW := 0.22    # rad: flachste Bahn (weit zur Seite)
static var WALL_ANG_HIGH := 0.716  # rad: steilste Bahn (hoch, kippt über wie eine Tube)
## Stärke der Wasserwand (berechnet in Rider._update_spray, steuert auch die Tropfen), 0..1:
## Summe der Anteile Seilzug + Tempo + Winkel + Sprung-Ladung, je mit Gewicht (auch bei durchhängendem Seil
## spritzt es, wenn man mit Tempo auf der Kante fährt).
static var WALL_ROPE_MIN := 51.0    # N Seilzug, ab dem die Wasserwand wächst
static var WALL_ROPE_FULL := 823.2  # N Seilzug: voller Seilzug-Anteil
static var WALL_TEMPO_FULL := 11.0  # m/s Fahrtempo für vollen Tempo-Anteil (ca. 40 km/h)
static var WALL_W_ROPE := 0.5       # Gewicht Seilzug
static var WALL_W_TEMPO := 0.1      # Gewicht Tempo
static var WALL_W_ANGLE := 0.25     # Gewicht Winkel (Seil quer zur Fahrtrichtung = Kante voll belastet)
static var WALL_W_JUMP := 0.3       # Gewicht Sprung-Ladung (in die Knie = mehr Druck auf die Kante)
## Aussehen (F4, Reiter "Wasserwand")
static var WALL_TEAR := 1.0         # wie stark die Wand im Flug zerreißt (0 = geschlossenes Tuch)
static var WALL_GLASS := 1.0        # wie klar der Wasserfilm direkt an der Kante ist
static var WALL_DENSE := 1.0        # Deckkraft der Wand
static var _light := 1.0
static var _sun := Vector3(0.3, 0.8, 0.3)
const GRAVITY := 9.8

var water: Water
var _slices: Array = []         # [Startpunkt, Seite, Brettachse, Abwurf, Zeit, Stärke, Abschnitt]
var _seg := 0                   # Abschnitt: neu nach Pause oder Kantenwechsel (Wand wird nicht darüber verbunden)
var _was_active := false
var _t := 0.0
var _emit_acc := 0.0
var _mesh := ArrayMesh.new()
static var _mat: ShaderMaterial
static var _noise: NoiseTexture2D


func _ready() -> void:
	top_level = true
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 20.0


## Jedes Bild: Kantenmitte (Welt), Seite, zu der das Wasser fliegt, Brettachse (entlang der Kante),
## Stärke 0..1, aktiv?
func feed(at: Vector3, side: Vector3, strength: float, active: bool, delta: float, axis := Vector3.ZERO) -> void:
	_t += delta
	if active:
		# Kantenwechsel (Seite dreht sich um) oder Neubeginn: neuer Abschnitt, sonst würde die Wand quer
		# über das Brett zur alten Seite gespannt (sah kurz aus wie in die falsche Richtung)
		if not _was_active or (not _slices.is_empty() and (_slices[-1][1] as Vector3).dot(side) < 0.5):
			_seg += 1
		_emit_acc += delta
		var dt: float = EMIT_Q[quality]
		while _emit_acc >= dt:
			_emit_acc -= dt
			var speed := lerpf(WALL_SPEED_MIN, WALL_SPEED_MAX, strength)
			_slices.append([at, side, axis, speed, _t, strength, _seg])
	else:
		_emit_acc = 0.0
	_was_active = active
	while not _slices.is_empty() and _t - float(_slices[0][4]) > LIFE:
		_slices.pop_front()
	_build()


func clear() -> void:
	_slices.clear()
	_mesh.clear_surfaces()


func _point(s: Array, f: float, age: float) -> Vector3:
	# Ansatz über die ganze Kante verteilt (unten breit), Abwurf als Fächer von flach-seitlich bis steil:
	# gleich schnell in alle Winkel -> die Wand bildet einen runden Bogen, der überkippt (wie eine Tube)
	var side: Vector3 = s[1]
	var p0: Vector3 = s[0] + (s[2] as Vector3) * (f - 0.5) * WALL_BASE
	var ang := lerpf(WALL_ANG_LOW, WALL_ANG_HIGH, f)
	var v := (side * cos(ang) + Vector3.UP * sin(ang)) * float(s[3])
	var p := p0 + v * age + Vector3.DOWN * 0.5 * GRAVITY * age * age
	# nur die Grundwellen (billig): die volle Höhe mit allen Heckwellen-Ringen je Punkt und Bild
	# machte das Spiel am Handy sehr langsam
	var wy := Water.ambient(p.x, p.z, water.sim_time) if water else 0.0
	if water:
		wy += _strike_y
		var pl := water.pool_level(p.x, p.z)
		if pl > FeaturePart.NONE:
			wy += pl                                          # im Pool: dessen Wasserspiegel
	_above = p.y - wy                                         # unter 0: das Wasser ist hier schon wieder aufgekommen
	p.y = maxf(p.y, wy + 0.02)
	return p


var _above := 0.0        # Höhe des zuletzt gerechneten Punkts über dem Wasser (vor dem Begrenzen)


var _strike_y := 0.0     # Wind- und Blitzwelle am Brett: einmal je Bild, nicht je Punkt


func _build() -> void:
	_mesh.clear_surfaces()
	var n := _slices.size()
	if n < 2:
		return
	var last: Vector3 = _slices[n - 1][0]
	_strike_y = water.wave_lift(last.x, last.z) if water else 0.0
	# jeden Punkt (Scheibe × Zeile) nur einmal rechnen, benachbarte Vierecke teilen ihn
	var rows: int = ROWS_Q[quality]
	var pts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var cols := PackedColorArray()
	pts.resize(n * rows)
	uvs.resize(n * rows)
	uv2.resize(n * rows)
	cols.resize(n * rows)
	for i in n:
		var s: Array = _slices[i]
		var age := _t - float(s[4])
		for r in rows:
			var f := float(r) / (rows - 1)
			var k := i * rows + r
			pts[k] = _point(s, f, age)
			uvs[k] = Vector2(float(s[4]) * 1.3, f)
			uv2[k] = Vector2(age / (LIFE * (0.35 + 0.65 * float(s[5]))), float(s[5]))
			# aufgekommen = weg (kein weißes Tuch auf dem Wasser); ganz am Anfang liegt die Wand noch an der Kante
			var up := clampf(_above / 0.12, 0.0, 1.0) if age > 0.12 else 1.0
			cols[k] = Color(1.0, 1.0, 1.0, _alpha(s, age, f) * up)
	var idx := PackedInt32Array()
	for i in n - 1:
		if int(_slices[i][6]) != int(_slices[i + 1][6]):
			continue                     # nicht über einen Kantenwechsel/eine Pause verbinden
		for r in rows - 1:
			var a := i * rows + r
			var b := a + rows
			idx.append(a)
			idx.append(b)
			idx.append(b + 1)
			idx.append(a)
			idx.append(b + 1)
			idx.append(a + 1)
	if idx.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_mesh.surface_set_material(0, _material())


## Grafikstufe 0..2: Zeilen und Takt der Scheiben.
static func set_quality(q: int) -> void:
	quality = clampi(q, 0, 2)


## Helligkeit (unbeleuchtet, sonst leuchtet die Gischt nachts) und Richtung zur Sonne, aus Weather.apply.
static func set_light(l: float, sun := Vector3(0.3, 0.8, 0.3)) -> void:
	_light = l
	_sun = sun
	_apply_look()


## F4-Panel: geänderte Regler ins Material übertragen.
static func debug_changed() -> void:
	_apply_look()


static func _apply_look() -> void:
	if not _mat:
		return
	_mat.set_shader_parameter("light", _light)
	_mat.set_shader_parameter("sun_dir", _sun)
	_mat.set_shader_parameter("tear", WALL_TEAR)
	_mat.set_shader_parameter("glass", WALL_GLASS)


## Deckkraft des Körpers: an der Kante setzt die Wand weich an, zum Ende und zur höchsten Bahn hin wird sie dünner.
## Das Zerreißen selbst macht der Shader.
func _alpha(s: Array, age: float, f: float) -> float:
	var life := age / (LIFE * (0.35 + 0.65 * float(s[5])))   # wenig Druck: kurzer Vorhang
	var start := smoothstep(0.0, 0.06, life)
	var fade := 1.0 - smoothstep(0.8, 1.0, life)
	var top := 1.0 - smoothstep(0.8, 1.0, f) * 0.6
	return clampf(start * fade * top * (0.25 + 0.75 * float(s[5])) * WALL_DENSE, 0.0, 1.0)


static func _material() -> ShaderMaterial:
	if _mat:
		return _mat
	_noise = NoiseTexture2D.new()
	_noise.width = 256
	_noise.height = 256
	_noise.seamless = true
	_noise.generate_mipmaps = true
	var nz := FastNoiseLite.new()
	nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nz.frequency = 0.02
	nz.fractal_octaves = 3
	nz.seed = 41
	_noise.noise = nz
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.render_priority = 10
	_mat.set_shader_parameter("streaks", _texture())
	_mat.set_shader_parameter("noise", _noise)
	_light = Weather.lum
	_apply_look()
	return _mat


## Textur: feine Streifen in Flugrichtung (u), oben ausgefranst, dazwischen feine Tröpfchen.
static func _texture() -> ImageTexture:
	var w := 256
	var h := 64
	var nz := FastNoiseLite.new()
	nz.noise_type = FastNoiseLite.TYPE_SIMPLEX
	nz.fractal_octaves = 3
	nz.seed = 5
	var sp := FastNoiseLite.new()
	sp.noise_type = FastNoiseLite.TYPE_CELLULAR
	sp.frequency = 0.25
	sp.seed = 9
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var v := float(y) / (h - 1)
		for x in w:
			# Streifen: langsam entlang u, schnell quer dazu (nahtlos über u durch Kreis-Abtastung)
			var ang := TAU * x / w
			var streak := nz.get_noise_3d(cos(ang) * 30.0, sin(ang) * 30.0, y * 5.0) * 0.5 + 0.5
			var drops := 1.0 - (sp.get_noise_2d(x, y * 0.6) * 0.5 + 0.5)
			var a := 0.38 + smoothstep(0.38, 0.68, streak) * 0.6   # milchiger Grund + Streifen + smoothstep(0.85, 0.97, drops) * 0.6
			a *= lerpf(1.0, 0.55, v)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(a, 0.0, 1.0)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
