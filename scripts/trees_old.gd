extends RefCounted
## Die früheren Bäume (Stand vor dem Umbau vom 31.12.2026): runde Kronen aus geschlossener Hülle und zur Laufzeit gemalten
## Blattbüscheln, Shader foliage_alt.gdshader. Umschaltbar gegen die neuen (Terrain.OLD_TREES: Einstellungen → Welt „Bäume“, F4 „Bäume“).
## Nur die Kronen-Netze; Standorte, Größen und Farben der Bäume sind in beiden Fassungen dieselben (Terrain._build_trees).

const VARIANTS := 3


## Kronen je Art (0 Kiefer, 1 Laubbaum, 2 Fichte) und Variante: [nah, fern, Schatten, sehr fern], Reihenfolge wie in Terrain._build_trees.
func build() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var shader := preload("res://shaders/foliage_alt.gdshader")
	var hull_mat := ShaderMaterial.new()
	hull_mat.shader = shader
	var leaf_mats: Array[ShaderMaterial] = []
	for needles in [true, false]:
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("cards", true)
		m.set_shader_parameter("leaf_tex", _foliage_texture(needles, rng))
		leaf_mats.append(m)
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 5
	ball.rings = 2
	var meshes := []
	for art in 3:
		for v in VARIANTS:
			var set4: Array
			match art:
				0: set4 = _pine_mesh(rng, ball)
				1: set4 = _leafy_mesh(rng, ball)
				_: set4 = _spruce_mesh(rng)
			for k in 4:
				(set4[k] as ArrayMesh).surface_set_material(0, hull_mat)
				if k != 2:
					(set4[k] as ArrayMesh).surface_set_material(1, leaf_mats[1] if art == 1 else leaf_mats[0])
			meshes.append(set4)
	return meshes


## Blatt- bzw. Nadeltextur (zur Laufzeit gemalt, keine Datei): 2 x 2 Kacheln mit je einem
## Büschel, hell/grau (die Baumfarbe kommt aus der Instanzfarbe), Alpha = Blatt.
func _foliage_texture(needles: bool, rng: RandomNumberGenerator) -> ImageTexture:
	const W := 256
	const T := 128
	var data := PackedByteArray()
	data.resize(W * W * 4)
	for i in W * W:
		data[i * 4] = 170
		data[i * 4 + 1] = 180
		data[i * 4 + 2] = 160
		data[i * 4 + 3] = 0
	for tile in 4:
		var ox := (tile % 2) * T + T / 2
		var oy := (tile / 2) * T + T / 2
		var count := 26 if needles else 85
		for k in count:
			var a := rng.randf() * TAU
			var r := sqrt(rng.randf()) * (T * 0.3)
			var cx := ox + cos(a) * r
			var cy := oy + sin(a) * r
			var bright := rng.randf_range(0.55, 1.0)
			if needles:
				# Nadelbüschel: Strahlen um den Zweig
				var dir0 := rng.randf() * TAU
				for nd in 16:
					var da := dir0 + nd * TAU / 16.0 + rng.randf_range(-0.15, 0.15)
					var ln := rng.randf_range(9.0, 17.0)
					var steps := int(ln * 1.5)
					for st in steps:
						var f := float(st) / steps
						var px := int(cx + cos(da) * ln * f)
						var py := int(cy + sin(da) * ln * f * 0.8)
						var sh := bright * (0.75 + 0.25 * f)
						for dx in 2:
							_paint(data, W, px + dx, py, sh)
			else:
				# Blatt: spitze Ellipse, zeigt vom Büschel weg, Mittelrippe etwas dunkler
				var ang := a + rng.randf_range(-0.6, 0.6)
				var ln := rng.randf_range(6.0, 10.0)
				var wd := ln * rng.randf_range(0.38, 0.5)
				var ca := cos(ang)
				var sa := sin(ang)
				var ext := int(ln) + 1
				for py in range(int(cy) - ext, int(cy) + ext + 1):
					for px in range(int(cx) - ext, int(cx) + ext + 1):
						var u := ((px - cx) * ca + (py - cy) * sa) / ln
						var v := (-(px - cx) * sa + (py - cy) * ca) / wd
						var lim := 1.0 - u * u
						if lim <= 0.0 or v * v > lim * lim:
							continue
						var sh := bright * (0.82 + 0.18 * u) * (0.8 if absf(v) < 0.12 else 1.0) * (1.0 - 0.25 * absf(v))
						_paint(data, W, px, py, sh)
	var img := Image.create_from_data(W, W, false, Image.FORMAT_RGBA8, data)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _paint(data: PackedByteArray, w: int, x: int, y: int, shade: float) -> void:
	if x < 0 or y < 0 or x >= w or y >= w:
		return
	var i := (y * w + x) * 4
	var v := int(clampf(shade, 0.0, 1.0) * 255.0)
	data[i] = v
	data[i + 1] = v
	data[i + 2] = int(v * 0.9)
	data[i + 3] = 255


## Krone (Einheitsgröße ca. 2 x 1 x 2): Fläche 0 = dunkle, geschlossene Hülle aus Kugeln/Kegeln
## (damit man nicht durch die Krone sieht), Fläche 1 = Blattkarten mit Blatt-/Nadeltextur.
## hull = [[Mesh, Transform3D], …], cards = [[Mitte, Richtung, Größe], …] (Einheitsraum).
## Normalen zeigen vom Kronenmittelpunkt weg (weiches Licht wie bei echtem Laub);
## UV2.x = Verschattung (innen und unten dunkel). stretch: Einheitsraum -> ungefähr echte Proportionen, hull_dark: Helligkeit der Hülle.
## Ergebnis [nah, fern, Schatten, sehr fern]: fern = grobe Hülle mit jeder zweiten (größeren) Blattkarte (ab FAR_RANGE),
## Schatten = nur die grobe Hülle (wirft den Schatten für alle Stufen), sehr fern = ein einziger Klumpen mit
## jeder vierten (noch größeren) Blattkarte (ab VFAR_RANGES; die fernen Kronen waren der größte Teil der Dreiecke).
func _crown_mesh(hull: Array, cards: Array, center: Vector3, rng: RandomNumberGenerator, stretch := Vector3(1.0, 2.2, 1.0), hull_dark := 0.45) -> Array:
	var extent := 0.01
	for c: Array in cards:
		extent = maxf(extent, (((c[0] as Vector3) - center) * stretch).length())
	var mesh := ArrayMesh.new()
	var far := ArrayMesh.new()
	var shadow := ArrayMesh.new()
	var vfar := ArrayMesh.new()
	# Klumpen für sehr fern: umschließt die Hülle (etwas kleiner, die Blattkarten stehen darüber hinaus)
	var box := AABB()
	for i in hull.size():
		var part_box: AABB = (hull[i][1] as Transform3D) * (hull[i][0] as Mesh).get_aabb()
		box = part_box if i == 0 else box.merge(part_box)
	var vrng := RandomNumberGenerator.new()   # eigener Zufall: nah/fern bleiben wie bisher
	vrng.seed = cards.size() * 7919 + hull.size()
	# 0 = Hülle, 1 = Blattkarten, 2 = grobe Hülle (Ferne, Schatten), 3 = halbe Blattkarten (Ferne),
	# 4 = Klumpen, 5 = Viertel der Blattkarten (sehr fern)
	for surface in 6:
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var uvs := PackedVector2Array()
		var indices := PackedInt32Array()
		if surface == 4:
			var src: Array = _vfar_blob().surface_get_arrays(0)
			var xf := Transform3D(Basis.from_scale(box.size * 0.45), box.get_center())
			for lv: Vector3 in src[Mesh.ARRAY_VERTEX]:
				var p := xf * lv
				verts.append(p)
				normals.append(((p - center) * stretch * stretch).normalized())
				uvs.append(Vector2.ZERO)
			indices.append_array(src[Mesh.ARRAY_INDEX])
		elif surface == 0 or surface == 2:
			for part: Array in hull:
				var src: Array = (part[0] if surface == 0 else _lowres(part[0])).surface_get_arrays(0)
				var xf: Transform3D = part[1]
				var base := verts.size()
				for lv: Vector3 in src[Mesh.ARRAY_VERTEX]:
					var p := xf * lv
					verts.append(p)
					normals.append(((p - center) * stretch * stretch).normalized())
					uvs.append(Vector2.ZERO)
				for idx: int in src[Mesh.ARRAY_INDEX]:
					indices.append(base + idx)
		else:
			for ci in cards.size():
				if (surface == 3 and ci % 2 == 1) or (surface == 5 and ci % 4 != 0):
					continue
				var r_card := vrng if surface == 5 else rng
				var c: Array = cards[ci]
				var pos: Vector3 = c[0]
				var n: Vector3 = (c[1] as Vector3).normalized()
				var size: float = c[2] * [1.0, 1.0, 1.0, 1.3, 1.0, 1.7][surface]
				var side := n.cross(Vector3.UP if absf(n.y) < 0.95 else Vector3.RIGHT).normalized()
				var up := side.cross(n)
				var roll := r_card.randf() * TAU
				var t := (side * cos(roll) + up * sin(roll)) * size
				var bt := (up * cos(roll) - side * sin(roll)) * size
				var q := pos * stretch
				var tile := Vector2(r_card.randi_range(0, 1), r_card.randi_range(0, 1)) * 0.5
				var base := verts.size()
				for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
					var p := (q + t * corner.x + bt * corner.y) / stretch
					verts.append(p)
					normals.append(((p - center) * stretch * stretch).normalized().lerp(n * stretch, 0.25).normalized())
					uvs.append(tile + (corner * 0.5 + Vector2(0.5, 0.5)) * 0.5)
				indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
		var ao := PackedVector2Array()
		for p: Vector3 in verts:
			var r := ((p - center) * stretch).length() / extent
			var h := clampf((p.y - center.y) * 1.2 + 0.5, 0.0, 1.0)
			var a := clampf(pow(r, 1.3) * 0.8 + h * 0.35, 0.1, 1.0)
			ao.append(Vector2(a * [hull_dark, 1.0, hull_dark, 1.0, hull_dark, 1.0][surface], 0.0))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TEX_UV2] = ao
		arrays[Mesh.ARRAY_INDEX] = indices
		([mesh, mesh, far, far, vfar, vfar][surface] as ArrayMesh).add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if surface == 2:
			shadow.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return [mesh, far, shadow, vfar]


var _blob: SphereMesh

## Klumpen der sehr fernen Krone: grobe Kugel (wenige Dreiecke).
func _vfar_blob() -> SphereMesh:
	if _blob == null:
		_blob = SphereMesh.new()
		_blob.radius = 1.0
		_blob.height = 2.0
		_blob.radial_segments = 6
		_blob.rings = 3
	return _blob


var _lowres_cache := {}

## Grobe Fassung eines Hüllen-Teils für die Fern-Krone (wenige Dreiecke).
func _lowres(mesh: Mesh) -> Mesh:
	if _lowres_cache.has(mesh):
		return _lowres_cache[mesh]
	var lo: PrimitiveMesh
	if mesh is CylinderMesh:
		var c := (mesh as CylinderMesh).duplicate() as CylinderMesh
		c.radial_segments = 5
		lo = c
	else:
		var sph := SphereMesh.new()
		sph.radius = 1.0
		sph.height = 2.0
		sph.radial_segments = 5
		sph.rings = 1
		lo = sph
	_lowres_cache[mesh] = lo
	return lo


## Zufällige Richtung auf der Kugel, nach oben/außen bevorzugt.
func _rand_dir(rng: RandomNumberGenerator, min_y: float) -> Vector3:
	return Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(min_y, 1.0), rng.randf_range(-1.0, 1.0)).normalized()


## Laubbaum: runde Wolke aus Blattbüscheln.
func _leafy_mesh(rng: RandomNumberGenerator, ball: Mesh) -> Array:
	var hull := []
	var cards := []
	for i in 9:
		var dir := _rand_dir(rng, -0.5)
		var rad := sqrt(rng.randf_range(0.2, 1.0))
		var s := rng.randf_range(0.38, 0.5) * (1.2 - rad * 0.3)
		var pos := dir * rad * Vector3(0.55, 0.26, 0.55)
		hull.append([ball, Transform3D(Basis.from_scale(Vector3(s, s * 0.45, s) * 0.72), pos)])
		for k in 9:
			var d := _rand_dir(rng, -0.6)
			cards.append([pos + d * Vector3(s, s * 0.45, s) * rng.randf_range(0.6, 0.95), d + dir * 0.6, rng.randf_range(0.3, 0.42)])
	return _crown_mesh(hull, cards, Vector3(0.0, -0.05, 0.0), rng)


## Waldkiefer: schirmartige, lockere Krone aus flachen Nadelbüscheln an Astenden, oben dichter.
func _pine_mesh(rng: RandomNumberGenerator, ball: Mesh) -> Array:
	var hull := []
	var cards := []
	var n := rng.randi_range(12, 15)
	for i in n:
		var y := rng.randf_range(-0.4, 0.32)
		var spread := 0.75 - (y + 0.4) * 0.45
		var a := float(i) / n * TAU + rng.randf_range(-0.4, 0.4)
		var r := spread * rng.randf_range(0.45, 1.0)
		var s := rng.randf_range(0.32, 0.46)
		var pos := Vector3(cos(a) * r, y, sin(a) * r)
		hull.append([ball, Transform3D(Basis.from_scale(Vector3(s, s * 0.4, s) * 0.8), pos)])
		for k in 5:
			var d := _rand_dir(rng, -0.2) + Vector3(cos(a), 0.0, sin(a)) * 0.3
			cards.append([pos + Vector3(d.x * s * 0.7, d.y * s * 0.25, d.z * s * 0.7), d + Vector3.UP * 0.8, rng.randf_range(0.3, 0.42)])
	hull.append([ball, Transform3D(Basis.from_scale(Vector3(0.36, 0.14, 0.36)), Vector3(0.0, 0.3, 0.0))])
	for k in 4:
		var d := _rand_dir(rng, 0.2)
		cards.append([Vector3(0.0, 0.33, 0.0) + d * Vector3(0.3, 0.1, 0.3), d + Vector3.UP, 0.4])
	return _crown_mesh(hull, cards, Vector3(0.0, -0.1, 0.0), rng)


## Fichte: Etagen aus Kegeln, am Rand leicht hängende Nadelkarten.
func _spruce_mesh(rng: RandomNumberGenerator) -> Array:
	var hull := []
	var cards := []
	var tiers := 6
	for t in tiers:
		var f := float(t) / (tiers - 1)
		var radius := lerpf(0.95, 0.4, f) * rng.randf_range(0.9, 1.05)
		var height := lerpf(0.4, 0.26, f)
		var y := lerpf(-0.32, 0.44, f)
		# Hülle kleiner als die Etage: die Nadelkarten bilden den Rand
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = radius * 0.7
		cone.height = height * 0.9
		cone.radial_segments = 7
		cone.rings = 1
		hull.append([cone, Transform3D(Basis.IDENTITY, Vector3(0.0, y, 0.0))])
		# Nadelkarten über die ganze Schräge der Etage, außen mehr
		var m := int(lerpf(20.0, 8.0, f))
		for k in m:
			var ang := (k + rng.randf()) / m * TAU
			var out := Vector3(cos(ang), 0.0, sin(ang))
			var g := sqrt(rng.randf_range(0.1, 1.0))
			var pos := out * radius * g + Vector3(0.0, y + height * 0.5 - g * height * 1.05, 0.0)
			cards.append([pos, out + Vector3.UP * lerpf(0.9, 0.3, g) + _rand_dir(rng, -1.0) * 0.35, lerpf(0.38, 0.22, f) * rng.randf_range(0.85, 1.15)])
	return _crown_mesh(hull, cards, Vector3(0.0, -0.6, 0.0), rng, Vector3(1.0, 4.5, 1.0), 0.55)
