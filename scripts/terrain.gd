class_name Terrain
extends Node3D
## Gelände aus dem echten Höhenmodell (DGM1) mit Luftbild-Textur und Wald aus dem
## Oberflächenmodell (DOM1 - DGM1 = Baumhöhe). Nahe der Anlage fein (1 m), weiter weg gröber.

const CHUNK := 40.0
const TREE_SPACING := 4.2
const TREE_CHUNK := 160.0   # groß = wenige Draw Calls
const FAR_RANGE := 160.0    # ab hier (Kachel-Mitte) Kronen ohne Blattkarten
const FAR_RANGES := [80.0, 120.0, 160.0]   # dasselbe je Grafikstufe Niedrig/Mittel/Hoch (set_quality)
const VFAR_RANGES := [150.0, 220.0, 300.0]  # ab hier nur noch ein Klumpen je Krone (set_quality)
const FAR_OVERLAP := 5.0    # nah und fern überlappen um ± so viel (kein Loch beim Wechsel)
const GRASS_SPACING := 0.9   # Rasterabstand der Grasbüschel in m
const GRASS_CHUNK := 32.0
const GRASS_RANGE := 110.0   # Sichtweite der Gras-Kacheln (Shader lässt es vorher wegschrumpfen)
const VARIANTS := 3      # Kronen-Varianten je Baumart
const TRUNKS := 100      # Stämme: Schlüssel TRUNKS + Kronenart (gleiche Reihenfolge, Baumdichte passt)

const NEAR_DIR := "res://assets/buildings/relief/"     # nur am Desktop (nicht im Web-Paket)
const PLANT_CHUNK := 64.0    # Kacheln der Uferpflanzen (Schilf, Ufergras)
const SHORE_RANGE := {"schilf": 150.0, "ufergras": 110.0, "schilf_braun": 150.0}   # Sichtweite (Shader lässt es vorher wegschrumpfen)

const STAIN_COLOR := Color(0.93, 0.85, 0.74)      # Verfärbung im Sand (Faktor auf die Sandfarbe)
const HOLLOW_COLOR := Color(0.95, 0.90, 0.84)     # dunkle Mulden im Sand sind etwas wärmer
const SAND_COLOR := Color(0.83, 0.773, 0.676)   # wie sand_color im Gelände-Shader (sRGB)
const GRASS_COLOR := Color(0.36, 0.45, 0.2)       # gemaltes Gras: grün
const DRY_COLOR := Color(0.58, 0.55, 0.33)        # … und trocken
const EARTH_COLOR := Color(0.46, 0.36, 0.26)      # gemalte Erde
const GRAVEL_COLOR := Color(0.5, 0.49, 0.475)     # gemalter Schotter (Maske: Sand und Erde zugleich voll)

var _material: ShaderMaterial
var tracks := {}              # Spuren am Strand (strand_spuren.json): rect, lines = gezeichnete Linien für BeachWalk
var _dop_image: Image
var _dop_core: Image   # feines Luftbild um die Anlagen (für das Gras)
var _sand: Image       # gemalter Strandboden (Blender-Master), r = Sand (keine automatischen Pflanzen), g = Gras, b = Erde
var _veg: Array[MultiMeshInstance3D] = []        # alle Pflanzen-MultiMeshes (Neuaufbau)
var _density: Array[MultiMeshInstance3D] = []    # werden je Grafikstufe ausgedünnt
var _tree_near: Array[MultiMeshInstance3D] = []  # Kronen mit Blattkarten (bis FAR_RANGE)
static var OLD_TREES := false     # die früheren Bäume zeigen (Einstellung "trees")
var _crowns: Array = []           # [MultiMesh, Krone (Art * VARIANTS + Variante), Stufe] zum Umschalten
var _crowns_new: Array = []       # Kronen-Netze: neu / früher (erst beim ersten Umschalten gebaut)
var _crowns_old: Array = []
var _crowns_shown := false        # gerade sichtbar: die früheren?
var _bark: ShaderMaterial
var _tree_far: Array[MultiMeshInstance3D] = []   # Kronen fern (ab FAR_RANGE)
var _tree_vfar: Array[MultiMeshInstance3D] = []  # Kronen sehr fern (ab VFAR_RANGES)
var _quality := 2


## Nach add_child aufrufen und abwarten (im Browser in Häppchen, SoftStart).
func build() -> void:
	add_to_group("gelaende")          # Umschalten der Bäume (debug_changed)
	Geo.ensure_loaded()
	var compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	_material = ShaderMaterial.new()
	_material.shader = preload("res://shaders/terrain.gdshader")
	var wide: Texture2D = load(Geo.DIR + "dop_wide.jpg")
	_material.set_shader_parameter("dop_wide", wide)
	_material.set_shader_parameter("dop_core", load(Geo.DIR + "dop_core.jpg"))
	_material.set_shader_parameter("sand_mask", load(Geo.DIR + "sand_maske.png"))
	_material.set_shader_parameter("sand_tex", load(Geo.DIR + "sand.jpg"))
	_material.set_shader_parameter("tritt_tex", load(Geo.DIR + "sand_tritt.jpg"))
	if FileAccess.file_exists(Geo.DIR + "strand_spuren.json"):
		tracks = JSON.parse_string(FileAccess.get_file_as_string(Geo.DIR + "strand_spuren.json"))
		_material.set_shader_parameter("spur_karte", load(Geo.DIR + "strand_spuren.png"))
		var sr: Array = tracks["rect"]
		_material.set_shader_parameter("spur_rect", Vector4(sr[0], sr[1], sr[2], sr[3]))
	for k: Array in [["stain_color", STAIN_COLOR], ["hollow_color", HOLLOW_COLOR]]:
		var sc2: Color = k[1] if compat else (k[1] as Color).srgb_to_linear()
		_material.set_shader_parameter(k[0], Vector3(sc2.r, sc2.g, sc2.b))
	# Compatibility liefert das Luftbild nicht linear (daher auch brightness): Sand im selben Farbraum
	var sc := SAND_COLOR if compat else SAND_COLOR.srgb_to_linear()
	_material.set_shader_parameter("sand_color", Vector3(sc.r, sc.g, sc.b))
	_material.set_shader_parameter("meadow_tex", load(Geo.DIR + "wiese.jpg"))
	for k: Array in [["grass_color", GRASS_COLOR], ["dry_color", DRY_COLOR], ["earth_color", EARTH_COLOR], ["gravel_color", GRAVEL_COLOR]]:
		var c: Color = k[1] if compat else (k[1] as Color).srgb_to_linear()
		_material.set_shader_parameter(k[0], Vector3(c.r, c.g, c.b))
	_material.set_shader_parameter("area_rect", Vector4(Geo.area.position.x, Geo.area.position.y, Geo.area.end.x, Geo.area.end.y))
	_material.set_shader_parameter("core_rect", Vector4(Geo.core.position.x, Geo.core.position.y, Geo.core.end.x, Geo.core.end.y))
	_material.set_shader_parameter("dir_u", Geo.dir_u)
	_material.set_shader_parameter("brightness", 0.75 if compat else 1.0)

	_dop_image = wide.get_image()
	if _dop_image and _dop_image.is_compressed():
		_dop_image.decompress()

	var t0 := Time.get_ticks_msec()
	await SoftStart.atem()
	await _build_terrain()
	_build_far_ground(compat)
	await _build_vegetation()
	if "--autotest" in OS.get_cmdline_user_args():
		var n := 0
		for c in _veg:
			n += c.multimesh.instance_count
		print("Terrain gebaut in %d ms, %d Pflanzen-Instanzen (%d MultiMeshes)" % [Time.get_ticks_msec() - t0, n, _veg.size()])


static var SAND_DEPTH := 1.0         # Strand-Modus: Tiefe der Abdrücke (0 = flach wie beim Fahren; Regler F4 „Strand-Licht“)
var _near: Array[ShaderMaterial] = []     # Boden und seine Kopien (Spuren, Krater), solange der Strand-Modus läuft


## Strand-Modus am Desktop: Tiefe, Schatten und Körner im Sand. Beim Fahren und im Web aus (Bilder nicht geladen).
func set_near(on: bool) -> void:
	on = on and not OS.has_feature("web") and RenderingServer.get_current_rendering_method() != "gl_compatibility" \
		and not "--ohne-relief" in OS.get_cmdline_user_args()
	_near.clear()
	if on:
		_near.append(_material)
	_material.set_shader_parameter("sand_hoehe", load(NEAR_DIR + "sand_hoehe.png") if on else null)
	_material.set_shader_parameter("korn_tex", load(NEAR_DIR + "sand_korn.png") if on else null)
	_material.set_shader_parameter("tiefe", SAND_DEPTH if on else 0.0)


## Je Bild im Strand-Modus: woher die Sonne scheint (Schatten in den Mulden).
func near_sun(sun: DirectionalLight3D) -> void:
	var d := sun.global_basis.z
	var v := Vector4(d.x, d.y, d.z, clampf(sun.light_energy, 0.0, 1.0) * sun.shadow_opacity if sun.shadow_enabled else 0.0)
	for m in _near:
		m.set_shader_parameter("sonne", v)
		m.set_shader_parameter("tiefe", SAND_DEPTH)


## Boden-Material mit zusätzlichem Relief für Reifenprofil und Fußabdrücke (Strand-Modus, terrain_spur.gdshader).
func track_material() -> ShaderMaterial:
	var m: ShaderMaterial = _material.duplicate()
	m.shader = load("res://shaders/terrain_spur.gdshader")
	m.set_shader_parameter("spur_tex", load(Geo.DIR + "spuren.png"))
	if not _near.is_empty():
		_near.append(m)
	return m


## Boden-Material für einen Blitzkrater (Strand-Modus, terrain_krater.gdshader).
func crater_material() -> ShaderMaterial:
	var m: ShaderMaterial = _material.duplicate()
	m.shader = load("res://shaders/terrain_krater.gdshader")
	if not _near.is_empty():
		_near.append(m)
	return m


## Wald, Gras und Uferpflanzen (Automatik + von Hand gemalt, siehe Plants).
func _build_vegetation() -> void:
	Plants.ensure_loaded()
	_dop_core = (load(Geo.DIR + "dop_core.jpg") as Texture2D).get_image()
	if _dop_core and _dop_core.is_compressed():
		_dop_core.decompress()
	_sand = (load(Geo.DIR + "sand_maske.png") as Texture2D).get_image()
	if _sand and _sand.is_compressed():
		_sand.decompress()
	_tents = _load_tents()
	_way_sides.clear()
	for it: Dictionary in BeachProps.items("zugang"):
		if (it["model"] as String).begins_with("wildzaun_feld"):
			_way_sides.append(BeachProps.place(it).affine_inverse())
	await SoftStart.atem()
	await _build_trees()
	await _build_grass()
	await _build_shore()
	_dop_core = null
	_sand = null
	_water_cache.clear()


## Nach dem Speichern im Setup-Editor: Bepflanzung neu aufbauen (Gelände bleibt).
## Neue oder frühere Bäume (OLD_TREES): nur die Kronen-Netze und die Rinde wechseln, jeder Baum bleibt stehen, wo er ist.
func apply_trees() -> void:
	if _crowns_shown == OLD_TREES or _crowns.is_empty():
		return
	_crowns_shown = OLD_TREES
	if OLD_TREES and _crowns_old.is_empty():
		_crowns_old = preload("res://scripts/trees_old.gd").new().build()
	var from := _crowns_old if OLD_TREES else _crowns_new
	for c: Array in _crowns:
		(c[0] as MultiMesh).mesh = from[c[1]][c[2]]
	_bark.set_shader_parameter("alt", 1.0 if OLD_TREES else 0.0)
	print("BÄUME ", "früher" if OLD_TREES else "neu")


static func debug_changed() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for t: Terrain in tree.get_nodes_in_group("gelaende"):
		t.apply_trees()


func rebuild_vegetation() -> void:
	for c in _veg:
		c.queue_free()
	_veg.clear()
	_density.clear()
	_tree_near.clear()
	_crowns.clear()
	_crowns_shown = false
	_tree_far.clear()
	_tree_vfar.clear()
	await _build_vegetation()
	set_quality(_quality)
	apply_trees()


# ---------------------------------------------------------------- Gelände

func _build_terrain() -> void:
	var b := Geo.game_bounds()
	var cx := int(ceil(b.size.x / CHUNK))
	var cz := int(ceil(b.size.y / CHUNK))
	for i in cx:
		for j in cz:
			var x0 := b.position.x + i * CHUNK
			var z0 := b.position.y + j * CHUNK
			var center := Vector2(x0 + CHUNK * 0.5, z0 + CHUNK * 0.5)
			# Chunks, die komplett außerhalb des Datengebiets liegen, weglassen
			var any_inside := false
			for c: Vector2 in [Vector2(x0, z0), Vector2(x0 + CHUNK, z0), Vector2(x0, z0 + CHUNK), Vector2(x0 + CHUNK, z0 + CHUNK), center]:
				if Geo.in_area(c.x, c.y):
					any_inside = true
			if not any_inside:
				continue
			var d := center.length()
			var step := 1.0 if d < 130.0 else (2.0 if d < 320.0 else 4.0)
			if Geo.height(center.x, center.y) < -3.0 and d > 60.0:
				step = maxf(step, 4.0)   # tiefer Seegrund ist ohnehin verdeckt
			if _is_shaped(x0, z0):
				step = 0.5
			_build_chunk(x0, z0, step)
			await SoftStart.atem()


## Liegt hier von Hand geformter Strandboden (Geo.fix_rect)? Dort feineres Netz, sonst wird die Steilkante rund.
func _is_shaped(x0: float, z0: float) -> bool:
	if not Geo.fix_rect.has_area():
		return false
	var box := Rect2(x0, z0, CHUNK, CHUNK)
	var f := Geo.fix_rect
	for i in 5:
		for j in 5:
			var p := f.position + f.size * Vector2(i, j) / 4.0
			if box.has_point(Geo.rel_to_game(p.x, p.y)):
				return true
	return false


func _build_chunk(x0: float, z0: float, step: float) -> void:
	var n := int(CHUNK / step)
	var g := n + 3   # Höhen inkl. Rand für Normalen
	var hs := PackedFloat32Array()
	hs.resize(g * g)
	for j in g:
		for i in g:
			hs[j * g + i] = Geo.height(x0 + (i - 1) * step, z0 + (j - 1) * step)

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	verts.resize((n + 1) * (n + 1))
	normals.resize((n + 1) * (n + 1))
	for j in n + 1:
		for i in n + 1:
			var k := (j + 1) * g + (i + 1)
			var h := hs[k]
			verts[j * (n + 1) + i] = Vector3(x0 + i * step, h, z0 + j * step)
			normals[j * (n + 1) + i] = Vector3(hs[k - 1] - hs[k + 1], 2.0 * step, hs[k - g] - hs[k + g]).normalized()
	var fine := _dent_cells(x0, z0, step, n)
	for j in n:
		for i in n:
			var a := j * (n + 1) + i
			var b := a + 1
			var c := a + (n + 1)
			var d := c + 1
			if fine.has(Vector2i(i, j)):
				_fine_cell(verts, normals, indices, fine, Vector2i(i, j), [a, b, c, d])
				continue
			indices.append_array([a, b, d, a, d, c])

	# Schürzen an den Rändern verdecken Lücken zwischen unterschiedlich feinen Chunks
	var edges: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
	for t in n + 1:
		edges[0].append(t)
		edges[1].append(n * (n + 1) + t)
		edges[2].append(t * (n + 1))
		edges[3].append(t * (n + 1) + n)
	for e in edges:
		var base := verts.size()
		for idx in e:
			verts.append(verts[idx] - Vector3(0.0, step * 1.5, 0.0))
			normals.append(normals[idx])
		for t in e.size() - 1:
			indices.append_array([e[t], e[t + 1], base + t + 1, e[t], base + t + 1, base + t])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _material)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	add_child(mi)


const DENT_SPLIT := 3        # Zellen auf Trampelpfaden je Kante so oft geteilt


## Zellen der Kachel, in denen Trampelpfade liegen (Geo.trodden): nur sie werden fein, der Rest kostet nichts.
func _dent_cells(x0: float, z0: float, step: float, n: int) -> Dictionary:
	var out := {}
	if step > 0.5 or not Geo.has_dent(x0, z0, CHUNK):
		return out
	for j in n:
		for i in n:
			if Geo.has_dent(x0 + i * step, z0 + j * step, step):
				out[Vector2i(i, j)] = true
	return out


## Feine Zelle: Kanten zu groben Nachbarn bleiben gerade, sonst klaffen dort Ritzen. corner = Eckpunkte a, b, c, d.
func _fine_cell(verts: PackedVector3Array, normals: PackedVector3Array, indices: PackedInt32Array, fine: Dictionary, cell: Vector2i, corner: Array) -> void:
	const S := DENT_SPLIT
	var va := verts[corner[0]]
	var vb := verts[corner[1]]
	var vc := verts[corner[2]]
	var vd := verts[corner[3]]
	var first := verts.size()
	for j in S + 1:
		for i in S + 1:
			var u := float(i) / S
			var w := float(j) / S
			var x := lerpf(va.x, vb.x, u)
			var z := lerpf(va.z, vc.z, w)
			var flat := (i == 0 and not fine.has(cell + Vector2i.LEFT)) or (i == S and not fine.has(cell + Vector2i.RIGHT)) \
				or (j == 0 and not fine.has(cell + Vector2i.UP)) or (j == S and not fine.has(cell + Vector2i.DOWN))
			verts.append(Vector3(x, lerpf(lerpf(va.y, vb.y, u), lerpf(vc.y, vd.y, u), w) if flat else Geo.height(x, z), z))
			var e := 0.17
			normals.append(Vector3(Geo.height(x - e, z) - Geo.height(x + e, z), 2.0 * e, Geo.height(x, z - e) - Geo.height(x, z + e)).normalized())
	for j in S:
		for i in S:
			var a := first + j * (S + 1) + i
			indices.append_array([a, a + 1, a + S + 2, a, a + S + 2, a + S + 1])


## Flache Waldebene rund um das Datengebiet, damit der Horizont nicht leer ist.
## Sie liegt unter dem Rand des echten Geländes (dort ist überall Wald, > 2 m über dem See).
func _build_far_ground(compat: bool) -> void:
	var inner := Geo.game_bounds().grow(-80.0)
	var outer := inner.grow(2500.0)
	var mat := Util.mat(Color(0.12, 0.22, 0.1) if compat else Color(0.16, 0.3, 0.13))
	var pieces := [
		Rect2(outer.position.x, outer.position.y, outer.size.x, inner.position.y - outer.position.y),
		Rect2(outer.position.x, inner.end.y, outer.size.x, outer.end.y - inner.end.y),
		Rect2(outer.position.x, inner.position.y, inner.position.x - outer.position.x, inner.size.y),
		Rect2(inner.end.x, inner.position.y, outer.end.x - inner.end.x, inner.size.y),
	]
	for r: Rect2 in pieces:
		var pm := PlaneMesh.new()
		pm.size = r.size
		var mi := MeshInstance3D.new()
		mi.mesh = pm
		mi.material_override = mat
		mi.position = Vector3(r.get_center().x, 2.0, r.get_center().y)
		add_child(mi)

	# Kronendach außerhalb des Datengebiets, damit der Wald bis zum Horizont reicht
	var canopy_mat := ShaderMaterial.new()
	canopy_mat.shader = preload("res://shaders/canopy.gdshader")
	canopy_mat.set_shader_parameter("brightness", 0.8 if compat else 1.0)
	var data := Geo.game_bounds().grow(-10.0)
	var far := data.grow(2500.0)
	for r: Rect2 in [
		Rect2(far.position.x, far.position.y, far.size.x, data.position.y - far.position.y),
		Rect2(far.position.x, data.end.y, far.size.x, far.end.y - data.end.y),
		Rect2(far.position.x, data.position.y, data.position.x - far.position.x, data.size.y),
		Rect2(data.end.x, data.position.y, far.end.x - data.end.x, data.size.y),
	]:
		var pm := PlaneMesh.new()
		pm.size = r.size
		pm.subdivide_width = int(r.size.x / 25.0)
		pm.subdivide_depth = int(r.size.y / 25.0)
		var mi := MeshInstance3D.new()
		mi.mesh = pm
		mi.material_override = canopy_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 12.0
		mi.position = Vector3(r.get_center().x, 13.0, r.get_center().y)
		add_child(mi)


# ---------------------------------------------------------------- Wald

## Liegt hier gemalter Sand? Zählt wie Sand im Luftbild (kein Gras, keine Bäume). Am weichen Rand wechselt es von Stelle
## zu Stelle, damit einzelne Büschel in den Sand hineinwachsen.
func _on_sand(r: Vector2) -> bool:
	return _painted(r).r > 0.3 + 0.5 * fposmod(sin(r.x * 12.9898 + r.y * 78.233) * 4375.85, 1.0)


## Gemalter Boden an der Stelle: r = Sand, g = Gras, b = Erde (0..1, am Rand weich).
func _painted(r: Vector2) -> Color:
	if _sand == null or not Geo.core.has_point(r):
		return Color(0, 0, 0)
	var px := int((r.x - Geo.core.position.x) / Geo.core.size.x * _sand.get_width())
	var py := int((Geo.core.end.y - r.y) / Geo.core.size.y * _sand.get_height())
	return _sand.get_pixel(clampi(px, 0, _sand.get_width() - 1), clampi(py, 0, _sand.get_height() - 1))


## Farbe aus dem feinen Luftbild, außerhalb davon aus dem groben.
func _dop_color_fine(x: float, z: float) -> Color:
	var r := Geo.game_to_rel(x, z)
	if _on_sand(r):
		return SAND_COLOR
	var pt := _painted(r)
	if pt.g > 0.5 or pt.b > 0.5:
		return GRASS_COLOR if pt.g > pt.b else EARTH_COLOR
	if _dop_core == null or not Geo.core.has_point(r):
		return _dop_color(x, z)
	var px := int((r.x - Geo.core.position.x) / Geo.core.size.x * _dop_core.get_width())
	var py := int((Geo.core.end.y - r.y) / Geo.core.size.y * _dop_core.get_height())
	return _dop_core.get_pixel(clampi(px, 0, _dop_core.get_width() - 1), clampi(py, 0, _dop_core.get_height() - 1))


func _dop_color(x: float, z: float) -> Color:
	if _dop_image == null:
		return Color(0.25, 0.4, 0.2)
	var r := Geo.game_to_rel(x, z)
	if _on_sand(r):
		return SAND_COLOR
	var px := int((r.x - Geo.area.position.x) / Geo.area.size.x * _dop_image.get_width())
	var py := int((Geo.area.end.y - r.y) / Geo.area.size.y * _dop_image.get_height())
	return _dop_image.get_pixel(clampi(px, 0, _dop_image.get_width() - 1), clampi(py, 0, _dop_image.get_height() - 1))


## Blatt- bzw. Nadelbild (gerendert mit tools/baeume/build_laub.py): 2 x 2 Kacheln mit je einem Zweigbüschel, fast grau
## (die Baumfarbe kommt aus der Instanzfarbe), Alpha = Blatt. laub.png: darunter dieselbe Fläche mit kahlen Zweigen (Winter).
func _foliage_texture(needles: bool) -> Texture2D:
	return load("res://assets/baeume/nadeln.png" if needles else "res://assets/baeume/laub.png")


## Krone (Einheitsgröße ca. 2 x 1 x 2): Fläche 0 = dunkle, geschlossene Hülle aus Kugeln/Kegeln
## (damit man nicht durch die Krone sieht), Fläche 1 = Blattkarten mit Blatt-/Nadeltextur.
## hull = [[Mesh, Transform3D], …], cards = [[Mitte, Richtung, Größe, Mitte der Astpartie, Farbton 0..1], …] (Einheitsraum).
## Normalen zeigen halb vom Kronenmittelpunkt, halb von der Mitte der Astpartie weg: so hat jede Partie ihre Licht- und
## Schattenseite. UV2.x = Verschattung (innen, unten und unter jeder Partie dunkel), UV2.y = Farbton der Partie.
## stretch: Einheitsraum -> ungefähr echte Proportionen, hull_dark: Helligkeit der Hülle.
## Ergebnis [nah, fern, Schatten, sehr fern]: fern = jede dritte (größere) Blattkarte (ab FAR_RANGE), Schatten = nur die Hülle,
## etwas größer (wirft den Schatten für alle Stufen), sehr fern = ein einziger Klumpen mit jeder sechsten (noch größeren)
## Blattkarte (ab VFAR_RANGES; die fernen Kronen waren der größte Teil der Dreiecke). **Aufwand**: Anzahl und Fläche der Karten
## (Summe Größe²) bestimmen die Kosten; mehr Karten nur, wenn sie entsprechend kleiner werden.
## limit = Hüllmaß der Krone im Einheitsraum (Radius, Unterkante, Oberkante), gilt in allen Stufen: die Kronen dürfen nicht über
## Wege, Strand und Dächer hinauswachsen (Vorgabe des Nutzers).
func _crown_mesh(hull: Array, cards: Array, center: Vector3, rng: RandomNumberGenerator, limit: Vector3, stretch := Vector3(1.0, 2.2, 1.0), hull_dark := 0.3) -> Array:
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
	# 0 = Hülle, 1 = Blattkarten, 2 = Hülle (Ferne), 3 = ein Drittel der Blattkarten (Ferne),
	# 4 = Klumpen, 5 = ein Sechstel der Blattkarten (sehr fern), 6 = größere Hülle (Schatten)
	for surface in 7:
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var uvs := PackedVector2Array()
		var ao := PackedVector2Array()
		var indices := PackedInt32Array()
		var dark: float = 1.0 if surface in [1, 3, 5] else hull_dark
		if surface == 4:
			var src: Array = _vfar_blob().surface_get_arrays(0)
			var xf := Transform3D(Basis.from_scale(box.size * 0.45), box.get_center())
			uvs.append_array(src[Mesh.ARRAY_TEX_UV])
			for lv: Vector3 in src[Mesh.ARRAY_VERTEX]:
				var p := xf * lv
				verts.append(p)
				normals.append(((p - center) * stretch * stretch).normalized())
				ao.append(Vector2(_crown_ao(p, center, stretch, extent) * dark, 0.5))
			indices.append_array(src[Mesh.ARRAY_INDEX])
		elif surface in [0, 2, 6]:
			for part: Array in hull:
				var src: Array = _lowres(part[0]).surface_get_arrays(0)
				var xf: Transform3D = part[1]
				var base := verts.size()
				uvs.append_array(src[Mesh.ARRAY_TEX_UV])
				for lv: Vector3 in src[Mesh.ARRAY_VERTEX]:
					var p := xf * (lv * (SHADOW_GROW if surface == 6 else 1.0))
					verts.append(p)
					normals.append(((p - center) * stretch * stretch).normalized())
					ao.append(Vector2(_crown_ao(p, center, stretch, extent) * dark, 0.5))
				for idx: int in src[Mesh.ARRAY_INDEX]:
					indices.append(base + idx)
		else:
			for ci in cards.size():
				if (surface == 3 and ci % 3 != 0) or (surface == 5 and ci % 6 != 0):
					continue
				var r_card := vrng if surface == 5 else rng
				var c: Array = cards[ci]
				var pos: Vector3 = c[0]
				var n: Vector3 = (c[1] as Vector3).normalized()
				var size: float = c[2] * [1.0, 1.0, 1.0, 1.55, 1.0, 2.1][surface]
				var clump: Vector3 = c[3]
				# Karte so weit hereinrücken, dass sie im Hüllmaß bleibt
				var flat := Vector2(pos.x, pos.z).limit_length(maxf(limit.x - size * 0.75, 0.1))
				var margin := size * 0.65 / stretch.y
				pos = Vector3(flat.x, clampf(pos.y, limit.y + margin, limit.z - margin), flat.y)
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
					var from_crown := ((p - center) * stretch).normalized()
					var from_clump := ((p - clump) * stretch).normalized()
					normals.append(((from_crown + from_clump * 0.9 + n * 0.3) * stretch).normalized())
					# unter jeder Astpartie dunkel, oben hell
					var lift := clampf(from_clump.y * 0.5 + 0.55, 0.0, 1.0)
					ao.append(Vector2(_crown_ao(p, center, stretch, extent) * lerpf(0.45, 1.05, lift), c[4]))
					uvs.append(tile + (corner * 0.5 + Vector2(0.5, 0.5)) * 0.5)
				indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TEX_UV2] = ao
		arrays[Mesh.ARRAY_INDEX] = indices
		([mesh, mesh, far, far, vfar, vfar, shadow][surface] as ArrayMesh).add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return [mesh, far, shadow, vfar]


const SHADOW_GROW := 1.6    # Schatten-Hülle gegenüber der sichtbaren (die liegt tiefer im Laub)

## Verschattung an einer Stelle der Krone: innen und unten dunkel.
func _crown_ao(p: Vector3, center: Vector3, stretch: Vector3, extent: float) -> float:
	var r := ((p - center) * stretch).length() / extent
	var h := clampf((p.y - center.y) * 1.2 + 0.5, 0.0, 1.0)
	return clampf(pow(r, 1.3) * 0.8 + h * 0.35, 0.1, 1.0)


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

## Grobe Fassung eines Hüllen-Teils (wenige Dreiecke; man sieht die Hülle nur dunkel zwischen den Blättern).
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


## Laubbaum: einzelne Astpartien – eine Kuppe, ein breiter Ring darunter und ein tiefer, unregelmäßiger, der den Stamm verdeckt.
func _leafy_mesh(rng: RandomNumberGenerator, ball: Mesh) -> Array:
	var hull := []
	var cards := []
	var turn := rng.randf() * TAU
	for i in 9:
		var ring := 0 if i == 0 else (1 if i < 5 else 2)
		var a := turn + (i + rng.randf_range(-0.3, 0.3)) * TAU / 4.0 + (0.8 if ring == 2 else 0.0)
		var out: float = [rng.randf_range(0.0, 0.16), rng.randf_range(0.34, 0.52), rng.randf_range(0.32, 0.55)][ring]
		var y: float = [rng.randf_range(0.2, 0.27), rng.randf_range(0.02, 0.16), rng.randf_range(-0.18, -0.04)][ring]
		var s := rng.randf_range(0.36, 0.48)
		var pos := Vector3(cos(a) * out, y, sin(a) * out)
		var tone := rng.randf()
		hull.append([ball, Transform3D(Basis.from_scale(Vector3(s, s * 0.45, s) * 0.52), pos * 0.88)])
		for k in 14:
			var d := _rand_dir(rng, -0.6)
			var at := pos + d * Vector3(s, s * 0.45, s) * rng.randf_range(0.55, 0.95)
			cards.append([at, d + pos * 0.5 + _rand_dir(rng, -1.0) * 0.45, rng.randf_range(0.25, 0.325), pos, clampf(tone + rng.randf_range(-0.2, 0.2), 0.0, 1.0)])
	# gemischt, damit jede dritte bzw. sechste Karte (Ferne) gleichmäßig verteilt ist
	return _crown_mesh(hull, _mixed_cards(cards, rng), Vector3(0.0, -0.02, 0.0), rng, Vector3(0.96, -0.32, 0.42))


func _mixed_cards(cards: Array, rng: RandomNumberGenerator) -> Array:
	for i in range(cards.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var c: Array = cards[i]
		cards[i] = cards[j]
		cards[j] = c
	return cards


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
		hull.append([ball, Transform3D(Basis.from_scale(Vector3(s, s * 0.4, s) * 0.42), pos * Vector3(0.88, 1.0, 0.88))])
		var tone := rng.randf()
		for k in 7:
			var d := _rand_dir(rng, -0.2) + Vector3(cos(a), 0.0, sin(a)) * 0.3
			cards.append([pos + Vector3(d.x * s * 0.7, d.y * s * 0.25, d.z * s * 0.7), d + Vector3.UP * 0.6 + _rand_dir(rng, -1.0) * 0.4, rng.randf_range(0.26, 0.345), pos, tone])
	hull.append([ball, Transform3D(Basis.from_scale(Vector3(0.13, 0.05, 0.13)), Vector3(0.0, 0.3, 0.0))])
	for k in 5:
		var d := _rand_dir(rng, 0.2)
		cards.append([Vector3(0.0, 0.33, 0.0) + d * Vector3(0.3, 0.1, 0.3), d + Vector3.UP, 0.36, Vector3(0.0, 0.3, 0.0), 0.6])
	return _crown_mesh(hull, _mixed_cards(cards, rng), Vector3(0.0, -0.1, 0.0), rng, Vector3(1.15, -0.48, 0.48), Vector3(1.0, 2.2, 1.0), 0.5)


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
		cone.bottom_radius = radius * (0.7 if t < tiers - 1 else 0.35)   # Spitze: fast nur Nadeln
		cone.height = height * (0.9 if t < tiers - 1 else 0.5)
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
			cards.append([pos, out + Vector3.UP * lerpf(0.9, 0.3, g) + _rand_dir(rng, -1.0) * 0.35, lerpf(0.38, 0.22, f) * rng.randf_range(0.85, 1.15), Vector3(0.0, y - height * 0.3, 0.0), rng.randf()])
	return _crown_mesh(hull, _mixed_cards(cards, rng), Vector3(0.0, -0.6, 0.0), rng, Vector3(1.1, -0.6, 0.5), Vector3(1.0, 4.5, 1.0), 0.4)


func _build_trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var shader := preload("res://shaders/foliage.gdshader")
	var solid_mat := ShaderMaterial.new()   # geschlossen: Schatten und sehr ferne Klumpen
	solid_mat.shader = shader
	solid_mat.set_shader_parameter("solid", true)
	solid_mat.set_shader_parameter("leaf_tex", _foliage_texture(false))
	solid_mat.set_shader_parameter("rows", 2.0)
	var hull_mats: Array[ShaderMaterial] = []   # nah: Blattmuster mit Lücken, sonst sieht man dunkle Flächen im Laub
	var leaf_mats: Array[ShaderMaterial] = []
	var compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	for needles in [true, false]:
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("cards", true)
		# Instanzfarbe der Kiefern ist sehr dunkel (und muss es für is_decid bleiben); im Web wirkt sie von selbst heller
		m.set_shader_parameter("brightness", (1.1 if compat else 1.9) if needles else (0.8 if compat else 1.0))
		m.set_shader_parameter("leaf_tex", _foliage_texture(needles))
		m.set_shader_parameter("rows", 1.0 if needles else 2.0)
		leaf_mats.append(m)
		var h := ShaderMaterial.new()
		h.shader = shader
		h.set_shader_parameter("leaf_tex", _foliage_texture(needles))
		h.set_shader_parameter("rows", 1.0 if needles else 2.0)
		hull_mats.append(h)
	var bark_mat := ShaderMaterial.new()
	bark_mat.shader = preload("res://shaders/bark.gdshader")
	_bark = bark_mat
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 5
	ball.rings = 2
	# je Baumart VARIANTS verschiedene Kronen, damit sich der Wald nicht sichtbar wiederholt
	var meshes := []   # Index art * VARIANTS + Variante: [nah, fern, Schatten, sehr fern]
	for art in 3:
		for v in VARIANTS:
			var pair: Array
			match art:
				0: pair = _pine_mesh(rng, ball)
				1: pair = _leafy_mesh(rng, ball)
				_: pair = _spruce_mesh(rng)
			(pair[0] as ArrayMesh).surface_set_material(0, hull_mats[1] if art == 1 else hull_mats[0])
			(pair[0] as ArrayMesh).surface_set_material(1, leaf_mats[1] if art == 1 else leaf_mats[0])
			(pair[1] as ArrayMesh).surface_set_material(0, hull_mats[1] if art == 1 else hull_mats[0])
			(pair[1] as ArrayMesh).surface_set_material(1, leaf_mats[1] if art == 1 else leaf_mats[0])
			(pair[2] as ArrayMesh).surface_set_material(0, solid_mat)
			(pair[3] as ArrayMesh).surface_set_material(0, solid_mat)
			(pair[3] as ArrayMesh).surface_set_material(1, leaf_mats[1] if art == 1 else leaf_mats[0])
			meshes.append(pair)
			await SoftStart.atem()
	_crowns_new = meshes
	await SoftStart.atem()
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.7
	trunk.bottom_radius = 1.0
	trunk.height = 1.0
	trunk.radial_segments = 6
	trunk.rings = 1
	trunk.material = bark_mat

	var b := Geo.game_bounds()
	var chunks := {}   # Vector3i(cx, cz, Kronenart bzw. TRUNKS + Kronenart) -> [Transforms, Farben]
	# Jeder Rasterpunkt hat seinen eigenen Zufall: von Hand gepflegte Stellen (Plants) ändern den
	# übrigen Wald nicht
	var ix := 0
	var x := b.position.x
	while x < b.end.x:
		var iz := 0
		var z := b.position.y
		while z < b.end.y:
			rng.seed = Plants.mix(ix, iz, 7)
			var tx := x + rng.randf_range(-1.5, 1.5)
			var tz := z + rng.randf_range(-1.5, 1.5)
			z += TREE_SPACING
			iz += 1
			if not Geo.in_area(tx, tz) or Plants.is_managed("gehoelz", tx, tz) or _on_shop(tx, tz, 0.8) or _on_way(tx, tz):
				continue
			var ground := Geo.height(tx, tz)
			if ground < 0.2:
				continue
			var tree_h := Geo.canopy(tx, tz)
			var col := _dop_color(tx, tz)
			var shore := near_water(tx, tz, 14.0) and not at_beach(tx, tz)
			if tree_h < 3.5:
				# Das Oberflächenmodell ist am Ufer zu grob: der Waldrand reicht bis ans Wasser (Büsche, junge Bäume)
				if shore and _is_green(col) and forest_near(tx, tz):
					_add_tree(chunks, rng, tx, tz, ground, rng.randf_range(4.0, 8.0), col, 1, true)
				continue
			# Gebäude haben auch Höhe – Bäume nur dort, wo das Luftbild grün ist
			if not _is_green(col):
				continue
			tree_h = minf(tree_h, 30.0) * rng.randf_range(0.92, 1.05)
			# Baumart: dichter Mischwald, überwiegend Laubbäume und Kiefern, nur selten eine Fichte
			var leafy_chance := clampf((col.get_luminance() - 0.15) * 3.0, 0.55, 0.8)
			var roll := rng.randf()
			var art := 1 if roll < leafy_chance else (2 if roll < leafy_chance + 0.02 else 0)
			_add_tree(chunks, rng, tx, tz, ground, tree_h, col, art, shore)
			if shore:
				# Waldmantel: zwischen den Uferbäumen Büsche, damit vom See eine geschlossene grüne Wand steht
				for k in 1:
					var bx := tx + rng.randf_range(-2.2, 2.2)
					var bz := tz + rng.randf_range(-2.2, 2.2)
					var bg := Geo.height(bx, bz)
					if bg > 0.2 and not Plants.is_managed("gehoelz", bx, bz):
						_add_tree(chunks, rng, bx, bz, bg, rng.randf_range(3.0, 7.0), col, 1, true)
		x += TREE_SPACING
		ix += 1
		await SoftStart.atem()

	# Sträucher am Ufer (Automatik) und von Hand gemalte Gehölze: in denselben Kacheln wie der Wald
	# (keine zusätzlichen Draw Calls)
	for e: Array in Plants.auto_shore(_dop_color_fine):
		if e[0] == "strauch" and not Plants.is_managed("gehoelz", e[1], e[2]):
			rng.seed = Plants.mix(int(e[1] * 100.0), int(e[2] * 100.0), 5)
			_add_shrub(chunks, rng, e[1], e[2], Geo.height(e[1], e[2]), e[3], _dop_color(e[1], e[2]))
	for e: Array in Plants.placed():
		if Plants.layer_of(e[0]) != "gehoelz":
			continue
		rng.seed = Plants.mix(int(e[1] * 100.0), int(e[2] * 100.0), 5)
		var ground := Geo.height(e[1], e[2])
		var col := _dop_color(e[1], e[2])
		if not _is_green(col):
			col = Color(0.22, 0.36, 0.17)
		match e[0]:
			"strauch":
				_add_shrub(chunks, rng, e[1], e[2], ground, e[3], col)
			"busch":
				_add_bush(chunks, rng, e[1], e[2], ground, e[3], e[4])
			"kiefer":
				_add_tree(chunks, rng, e[1], e[2], ground, e[3], col, 0, near_water(e[1], e[2], 14.0))
			_:
				_add_tree(chunks, rng, e[1], e[2], ground, e[3], col, 1, near_water(e[1], e[2], 14.0))

	# Kronen: nah mit Blattkarten, ab FAR_RANGE nur die Hülle (Kachel-Mitte zählt, daher Rand)
	for key: Vector3i in chunks:
		await SoftStart.atem()
		var entry: Array = chunks[key]
		# gleiche Mischung für Krone und Stamm (gleiche Anzahl, gleicher Zufall): beim Ausdünnen
		# (Grafikstufe) fehlen gleichmäßig verteilte Bäume statt eines Streifens der Kachel
		_shuffle(entry, Plants.mix(key.x, key.y, key.z % TRUNKS))
		if key.z >= TRUNKS:
			_density.append(_add_multimesh(trunk, entry[0], entry[1]))
		else:
			# Schatten wirft nur die grobe Hülle (eigenes MultiMesh): die Blattkarten in allen
			# Schattenstufen mitzuzeichnen kostet viel, sieht man im Schatten aber kaum
			var near := _add_multimesh(meshes[key.z][0], entry[0], entry[1], 0.0, FAR_RANGE + FAR_OVERLAP)
			near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var far := _add_multimesh(meshes[key.z][1], entry[0], entry[1], FAR_RANGE - FAR_OVERLAP, VFAR_RANGES[2] + FAR_OVERLAP)
			far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var vfar := _add_multimesh(meshes[key.z][3], entry[0], entry[1], VFAR_RANGES[2] - FAR_OVERLAP, 0.0)
			vfar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var shadow := _add_multimesh(meshes[key.z][2], entry[0], entry[1])
			shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			_density.append_array([near, far, shadow, vfar])
			for k in 4:
				_crowns.append([([near, far, shadow, vfar][k] as MultiMeshInstance3D).multimesh, key.z, k])
			_tree_near.append(near)
			_tree_far.append(far)
			_tree_vfar.append(vfar)


## Transforms und Farben einer Kachel gleich mischen (fester Zufall).
func _shuffle(entry: Array, seed_value: int) -> void:
	var ts: Array = entry[0]
	var cs: Array = entry[1]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in range(ts.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: Variant = ts[i]
		ts[i] = ts[j]
		ts[j] = t
		var c: Variant = cs[i]
		cs[i] = cs[j]
		cs[j] = c


## Strauch: niedrige Laubkrone bis zum Boden, Stamm nur angedeutet (in der Krone).
func _add_shrub(chunks: Dictionary, rng: RandomNumberGenerator, x: float, z: float, ground: float, h: float, col: Color) -> void:
	var r := h * rng.randf_range(0.5, 0.7)
	var tint := Color(0.22, 0.36, 0.12).lerp(col * 1.2, 0.3) * rng.randf_range(0.8, 1.15)
	var basis := Basis.from_scale(Vector3(r, h, r)).rotated(Vector3.UP, rng.randf() * TAU)
	var kind := 1 * VARIANTS + rng.randi_range(0, VARIANTS - 1)
	var g := maxf(ground, 0.0)
	_chunk_add(chunks, x, z, kind, Transform3D(basis, Vector3(x, g + h * 0.45, z)), tint)
	_chunk_add(chunks, x, z, TRUNKS + kind, Transform3D(Basis.from_scale(Vector3(0.05, 0.4, 0.05)), Vector3(x, g + 0.2, z)), Color(0.3, 0.27, 0.22))


## Großer runder Busch (Weide am Ufer, Foto): gelbgrün, dicht bis zum Boden. Teile wie in tools/strand/pflanzen_vorlagen.py:
## Winkel, Abstand, Höhe der Mitte, Radius, Höhe (Anteile von h).
const BUSH_PARTS := [[0.0, 0.0, 0.54, 0.48, 0.92], [0.4, 0.27, 0.32, 0.36, 0.66], [2.5, 0.27, 0.34, 0.36, 0.7], [4.6, 0.25, 0.3, 0.38, 0.62]]


func _add_bush(chunks: Dictionary, rng: RandomNumberGenerator, x: float, z: float, ground: float, h: float, yaw: float) -> void:
	var tint := Color(0.4, 0.48, 0.11) * rng.randf_range(0.9, 1.1)
	var g := maxf(ground, -0.1)
	for p: Array in BUSH_PARTS:
		var a: float = p[0] + yaw
		var pos := Vector3(x + cos(a) * p[1] * h, g + p[2] * h, z - sin(a) * p[1] * h)
		var basis := Basis.from_scale(Vector3(p[3], p[4], p[3]) * h).rotated(Vector3.UP, a)
		var kind := VARIANTS + rng.randi_range(0, VARIANTS - 1)
		_chunk_add(chunks, x, z, kind, Transform3D(basis, pos), tint)
		_chunk_add(chunks, x, z, TRUNKS + kind, Transform3D(Basis.from_scale(Vector3(0.05, 0.4, 0.05)), Vector3(pos.x, g + 0.2, pos.z)), Color(0.3, 0.27, 0.22))


## Ein Baum: Krone (Art 0 Kiefer, 1 Laubbaum, 2 Fichte) und Stamm. edge = Waldrand am Wasser:
## Krone reicht fast bis zum Boden und ist breiter (wie ein Waldmantel, keine kahlen Stämme zum See).
func _add_tree(chunks: Dictionary, rng: RandomNumberGenerator, tx: float, tz: float, ground: float, tree_h: float,
		col: Color, art: int, edge: bool) -> void:
	var crown_h: float
	var crown_r: float
	var tint: Color
	var bark: Color
	match art:
		0:   # Kiefer: Krone über gut die Hälfte der Höhe (buschig wie im hiesigen Wald)
			crown_h = tree_h * (rng.randf_range(0.7, 0.8) if edge else rng.randf_range(0.48, 0.6))
			crown_r = clampf(tree_h * 0.25, 1.8, 5.2) * rng.randf_range(0.85, 1.2)
			tint = Color(0.11, 0.21, 0.1).lerp(col, 0.25) * rng.randf_range(0.85, 1.15)
			bark = Color(0.2, 0.17, 0.15) * rng.randf_range(0.85, 1.1)
		1:   # Laubbaum: Krone über drei Viertel der Höhe, breit
			crown_h = tree_h * (rng.randf_range(0.85, 0.92) if edge else rng.randf_range(0.68, 0.8))
			crown_r = clampf(tree_h * 0.36, 1.6, 7.0) * rng.randf_range(0.85, 1.15)
			tint = Color(0.24, 0.38, 0.13).lerp(col * 1.2, 0.35) * rng.randf_range(0.85, 1.15)
			bark = Color(0.31, 0.29, 0.24)
		_:   # Fichte: Kegel fast bis zum Boden
			crown_h = tree_h * 0.88
			crown_r = clampf(tree_h * 0.21, 1.6, 4.0)
			tint = Color(0.1, 0.2, 0.12) * rng.randf_range(0.85, 1.15)
			bark = Color(0.35, 0.27, 0.2)
	if edge:
		crown_r *= 1.15
	var crown_y := ground + tree_h - crown_h * 0.5
	var trunk_top := crown_y if art != 0 else crown_y + crown_h * 0.2
	var trunk_r := 0.12 + tree_h * 0.009
	# Kiefern stehen oft etwas schief, Krone leicht versetzt
	var lean := Vector3.ZERO
	if art == 0:
		lean = Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * crown_r * 0.18
	var basis := Basis.from_scale(Vector3(crown_r, crown_h, crown_r)).rotated(Vector3.UP, rng.randf() * TAU)
	var kind := art * VARIANTS + rng.randi_range(0, VARIANTS - 1)
	_chunk_add(chunks, tx, tz, kind, Transform3D(basis, Vector3(tx, crown_y, tz) + lean), tint)
	var up := Vector3(lean.x, maxf(trunk_top - ground, 0.5), lean.z)
	var tilt := Basis(Quaternion(Vector3.UP, up.normalized()))
	bark.a = 0.5 if art == 0 else 1.0   # Alpha < 1 = Kiefer (orange Rinde oben)
	_chunk_add(chunks, tx, tz, TRUNKS + kind, Transform3D(tilt * Basis.from_scale(Vector3(trunk_r, up.length(), trunk_r)), Vector3(tx, ground, tz) + up * 0.5), bark)


## Luftbild grün (Wald, Wiese) – auch Kronenschatten (bläulich dunkel); nicht grau (Dächer, Wege) oder Sand.
func _is_green(col: Color) -> bool:
	return col.g > col.r * 0.98 and col.g >= col.b * 0.8 and col.get_luminance() < 0.5


var _water_cache := {}   # 3-m-Rasterpunkt -> Wasser? (Nachbarbäume fragen dieselben Punkte ab)

## Liegt Wasser höchstens d Meter entfernt (8 Richtungen, zwei Abstände)?
func near_water(x: float, z: float, d: float) -> bool:
	for f: float in [1.0, 0.5]:
		for i in 8:
			var p := Vector2(x, z) + Vector2.from_angle(i * TAU / 8.0) * d * f
			var cell := Vector2i(roundi(p.x / 3.0), roundi(p.y / 3.0))
			var wet: Variant = _water_cache.get(cell)
			if wet == null:
				var c := Vector2(cell) * 3.0
				wet = Geo.in_area(c.x, c.y) and Geo.height(c.x, c.y) < 0.2
				_water_cache[cell] = wet
			if wet:
				return true
	return false


## Steht landeinwärts (bis 8 m) hoher Wald?
func forest_near(x: float, z: float) -> bool:
	for i in 8:
		var p := Vector2(x, z) + Vector2.from_angle(i * TAU / 8.0) * 8.0
		if Geo.in_area(p.x, p.y) and Geo.canopy(p.x, p.y) > 6.0:
			return true
	return false


## Nachgebauter Strand an den Startmasten (Sand, Hütten, Stege): kein Waldmantel, kein Gras.
func at_beach(x: float, z: float) -> bool:
	var p := Vector3(x, 0.0, z)
	return p.distance_to(Geo.masts["t1_start"]) < 18.0 or p.distance_to(Geo.masts["t2_start"]) < 18.0


## Grundriss des Shops mit Terrasse, Gastro-Reihe und Lagercontainern (Modell aus Blender, Beach._build_models),
## in Hauskoordinaten (x = nach rechts mit Blick auf die Front, y = nach hinten): dort wächst nichts durch den Boden.
const SHOP_CORNER := Vector2(29.36, 20.16)
const SHOP_YAW := deg_to_rad(14.0)
const SHOP_RECTS: Array[Rect2] = [Rect2(-5.5, -3.6, 15.1, 11.3), Rect2(-14.5, 3.5, 9.1, 2.8), Rect2(-7.6, 2.1, 2.2, 1.5),
	Rect2(9.6, 1.9, 5.1, 7.6), Rect2(-2.6, 7.6, 12.3, 2.42)]        # Umkleide, Lager hinter dem Shop


func _on_shop(x: float, z: float, margin: float) -> bool:
	var d := Vector2(x, z) - SHOP_CORNER
	var p := Vector2(d.dot(Vector2(-sin(SHOP_YAW), cos(SHOP_YAW))), d.dot(Vector2(cos(SHOP_YAW), sin(SHOP_YAW))))
	for r: Rect2 in SHOP_RECTS:
		if r.grow(margin).has_point(p):
			return true
	for spot: Array in _tents:
		var q := (spot[0] as Transform3D) * Vector3(x, 0.0, z)
		if (spot[1] as Rect2).grow(margin).has_point(Vector2(q.x, q.z)):
			return true
	return _hut_rect.grow(margin).has_point(Vector2(x - HUT_POS.x, z - HUT_POS.y).rotated(HUT_YAW))


## Grillhütte (assets/buildings/strand/grillhuette.json), Grundriss in ihren eigenen Achsen
const HUT_POS := Vector2(13.22, 36.57)
const HUT_YAW := deg_to_rad(-28.0)
const _hut_rect := Rect2(-1.97, -5.22, 3.69, 10.42)

## Partyzelt, Außenbar und Pipi-Boxen: Grundriss in eigenen Achsen (tools/strand/build_partyzelt.py, build_aussenbar.py), Lage aus dem Blender-Master
const TENT_RECT := Rect2(-5.0, -3.0, 10.0, 6.0)
const BAR_RECT := Rect2(-2.7, -4.3, 5.9, 4.3)
const BOX_RECT := Rect2(-2.5, -2.7, 10.1, 3.1)     # Pipi-Boxen mit Waschplatz
const LANE_RECT := Rect2(1.0, 4.0, 10.0, 3.4)      # Sichtzaun und Fässer gegenüber (Achsen der Pipi-Boxen)
const GATE_RECT := Rect2(-2.4, -0.6, 4.8, 2.2)     # Geländetor
const GATE_WAY := Rect2(-0.4, 1.6, 2.8, 2.6)       # Weg davor
## T1: Hütte mit Durchgang, Holzbox, Podest mit Treppe in den Achsen der Hütte (tools/strand/build_t1.py HAUS: a = x, d = z)
const T1_POS := Vector2(29.5, -5.75)
const T1_YAW := deg_to_rad(36.6)
const T1_RECTS: Array[Rect2] = [Rect2(-0.1, -0.35, 7.9, 4.6), Rect2(7.65, -1.6, 1.65, 2.65), Rect2(6.0, -6.3, 2.0, 6.0)]
## Zugang und Duschen: hier keine Bäume und kein Wiesengras, Modellname (Anfang) -> Grundriss in seinen Achsen (tools/strand/build_zugang.py)
const WAY_RECTS := {
	"tor_blau": Rect2(-3.0, -3.4, 10.4, 9.8),             # Tor, Häuschen und Platz davor
	"foto_tafel": Rect2(-2.0, -0.4, 4.0, 4.0),
	"holzzaun_feld": Rect2(0.0, -0.3, 1.8, 0.6),
	"gitterfeld": Rect2(0.0, -0.3, 2.5, 0.6),
	"bambusfeld": Rect2(0.0, -0.3, 2.0, 0.6),
	"schriftzug": Rect2(-1.8, -1.2, 3.6, 1.6),
	"dusche": Rect2(-4.4, -0.4, 8.0, 2.7),
}
## Wegseite des Wildzauns: keine Bäume der Automatik, Grasbüschel nur direkt am Zaun (Achsen des Zaunfelds, vorne = Weg)
const WAY_SIDE := Rect2(-0.5, -0.8, 4.2, 5.8)
var _way_sides: Array[Transform3D] = []
var _tents: Array = []                  # [Lage umgekehrt, Grundriss], erst in _ready: braucht die Geländehöhen


static func _load_tents() -> Array:
	var out := []
	var t1 := Transform3D(Basis(Vector3.UP, T1_YAW), Vector3(T1_POS.x, 0.0, T1_POS.y)).affine_inverse()
	for r in T1_RECTS:
		out.append([t1, r])
	for spot: Array in [["zelt", TENT_RECT], ["aussenbar", BAR_RECT], ["pipiboxen", BOX_RECT], ["pipiboxen", LANE_RECT], ["tor", GATE_RECT], ["tor", GATE_WAY]]:
		for it: Dictionary in BeachProps.items(spot[0]):
			if spot[0] == "tor" and it.get("model", "") != "gelaendetor":
				continue
			out.append([BeachProps.place(it).affine_inverse(), spot[1]])
	for it: Dictionary in BeachProps.items("zugang") + BeachProps.items("dusche"):
		for part: String in WAY_RECTS:
			if (it["model"] as String).begins_with(part):
				out.append([BeachProps.place(it).affine_inverse(), WAY_RECTS[part]])
	return out


func _on_way(x: float, z: float, ab := -0.8) -> bool:
	for t: Transform3D in _way_sides:
		var q := t * Vector3(x, 0.0, z)
		if q.z > ab and WAY_SIDE.has_point(Vector2(q.x, q.z)):
			return true
	return false


func _chunk_add(chunks: Dictionary, x: float, z: float, art: int, t: Transform3D, c: Color) -> void:
	var key := Vector3i(floori(x / TREE_CHUNK), floori(z / TREE_CHUNK), art)
	if not chunks.has(key):
		chunks[key] = [[], []]
	chunks[key][0].append(t)
	chunks[key][1].append(c)


## Grafikstufe 0..2: Dichte von Wald, Gras und Uferpflanzen (nur ein Teil wird gezeichnet).
func set_quality(q: int) -> void:
	_quality = clampi(q, 0, 2)
	var f: float = [0.35, 0.7, 1.0][_quality]
	for mmi in _density:
		var mm := mmi.multimesh
		mm.visible_instance_count = -1 if f >= 0.999 else int(mm.instance_count * f)
	# Blattkarten (Alpha-Schnitt, viel Überzeichnung) nur nah: am Handy (Niedrig/Mittel) früher auf die
	# grobe Krone wechseln
	var far: float = FAR_RANGES[_quality]
	for mmi in _tree_near:
		mmi.visibility_range_end = far + FAR_OVERLAP
	var vfar: float = VFAR_RANGES[_quality]
	for mmi in _tree_far:
		mmi.visibility_range_begin = far - FAR_OVERLAP
		mmi.visibility_range_end = vfar + FAR_OVERLAP
	for mmi in _tree_vfar:
		mmi.visibility_range_begin = vfar - FAR_OVERLAP


## Ein MultiMesh pro Kachel und Baumart (kachelweise Sichtbarkeitsprüfung der Kamera).
## Sichtweite von/bis (0 = unbegrenzt), ohne Hysterese-Rand: mit Rand behielt eine Kachel nach einem
## Kamerasprung (Startseite, Challenge, Test-Ansicht) im Rand-Bereich ihren alten Zustand – nah und fern
## waren dann beide aus (kahle Stämme). Nah/fern überlappen stattdessen um FAR_OVERLAP.
func _add_multimesh(mesh: Mesh, transforms: Array, colors: Array, vis_begin := 0.0, vis_end := 0.0) -> MultiMeshInstance3D:
	var center := Vector3.ZERO
	for t: Transform3D in transforms:
		center += t.origin
	center /= transforms.size()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		var t: Transform3D = transforms[i]
		t.origin -= center
		mm.set_instance_transform(i, t)
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.position = center
	mmi.visibility_range_begin = vis_begin
	mmi.visibility_range_end = vis_end
	add_child(mmi)
	_veg.append(mmi)
	return mmi


# ---------------------------------------------------------------- Gras

## Grasbüschel (aus SimpleGrassTextured, siehe assets/grass/README.md) am Ufer beider Anlagen: nur auf Land,
## das im Luftbild grün ist (kein Sand, keine Wege/Dächer), niedrig über dem See; im Wald lichter.
func _build_grass() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/grass.gdshader")
	mat.set_shader_parameter("texture_albedo", preload("res://assets/grass/grassbushcc008.png"))
	mat.set_shader_parameter("fade_end", GRASS_RANGE - 25.0)
	mat.set_shader_parameter("fade_begin", GRASS_RANGE - 55.0)
	var mesh := _grass_mesh()
	mesh.surface_set_material(0, mat)
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	var chunks := {}
	var done := {}   # Rasterpunkte, die schon geprüft sind (Bereiche beider Anlagen überlappen)
	for t: String in ["t1", "t2"]:
		var a: Vector3 = Geo.masts[t + "_start"]
		var e: Vector3 = Geo.masts[t + "_end"]
		var along := (e - a).normalized()
		var side := Vector3(-along.z, 0.0, along.x)
		var length := a.distance_to(e)
		var s := -60.0
		while s < length + 40.0:
			var q := -90.0
			while q < 90.0:
				var p := a + along * s + side * q
				q += GRASS_SPACING
				var cell := Vector2i(roundi(p.x / GRASS_SPACING), roundi(p.z / GRASS_SPACING))
				if done.has(cell):
					continue
				done[cell] = true
				rng.seed = Plants.mix(cell.x, cell.y, 23)   # eigener Zufall je Büschel (siehe _build_trees)
				var gx := cell.x * GRASS_SPACING + rng.randf_range(-0.45, 0.45)
				var gz := cell.y * GRASS_SPACING + rng.randf_range(-0.45, 0.45)
				if not Geo.in_area(gx, gz) or Plants.is_managed("boden", gx, gz):
					continue
				# auf gemaltem Gras wächst das Wiesengras auch am Strand
				if (at_beach(gx, gz) and _painted(Geo.game_to_rel(gx, gz)).g < 0.5) or _on_shop(gx, gz, 0.4) or _on_way(gx, gz, 0.1):
					continue
				var ground := Geo.height(gx, gz)
				if ground < 0.25 or ground > 9.0:
					continue
				var col := _dop_color_fine(gx, gz)
				if Geo.canopy(gx, gz) > 3.5:
					# Wald: das Luftbild zeigt nur Kronen und Schatten, der Boden ist lichter bewachsen
					# (helle Stellen = Sand, Dächer; Gebäude haben im Oberflächenmodell auch Höhe)
					if rng.randf() > 0.45 or col.get_luminance() > 0.42 or col.r > col.g * 1.05:
						continue
					col = Color(0.3, 0.42, 0.2)
				elif not (col.g > col.r * 0.95 and col.g >= col.b * 0.85 and col.get_luminance() < 0.6):
					continue
				elif minf(col.g, col.b) / maxf(col.r, 0.02) > 1.15 and col.b > 0.25:
					continue   # türkis = Ufersand/Wasser im Luftbild (wie im Gelände-Shader)
				var w := rng.randf_range(0.8, 1.3)
				var h := rng.randf_range(0.45, 0.8)
				var basis := Basis.from_scale(Vector3(w, h, w)).rotated(Vector3.UP, rng.randf() * TAU)
				var tint := Color(1, 1, 1).lerp(Color(col.r, col.g, col.b) * 2.2, 0.35) * rng.randf_range(0.6, 0.85)
				var key := Vector3i(floori(gx / GRASS_CHUNK), floori(gz / GRASS_CHUNK), 0)
				if not chunks.has(key):
					chunks[key] = [[], []]
				chunks[key][0].append(Transform3D(basis, Vector3(gx, ground - 0.05, gz)))
				chunks[key][1].append(tint)
			s += GRASS_SPACING
			await SoftStart.atem()
	# von Hand gemaltes Wiesengras
	for e: Array in Plants.placed():
		if e[0] != "gras":
			continue
		var gx: float = e[1]
		var gz: float = e[2]
		var col := _dop_color_fine(gx, gz)
		if not _is_green(col):
			col = Color(0.3, 0.42, 0.2)
		rng.seed = Plants.mix(int(gx * 100.0), int(gz * 100.0), 6)
		var w := rng.randf_range(0.8, 1.3)
		var basis := Basis.from_scale(Vector3(w, e[3], w)).rotated(Vector3.UP, e[4])
		var tint := Color(1, 1, 1).lerp(Color(col.r, col.g, col.b) * 2.2, 0.35) * rng.randf_range(0.6, 0.85)
		var key := Vector3i(floori(gx / GRASS_CHUNK), floori(gz / GRASS_CHUNK), 0)
		if not chunks.has(key):
			chunks[key] = [[], []]
		chunks[key][0].append(Transform3D(basis, Vector3(gx, Geo.height(gx, gz) - 0.05, gz)))
		chunks[key][1].append(tint)
	for key: Vector3i in chunks:
		await SoftStart.atem()
		_shuffle(chunks[key], Plants.mix(key.x, key.y, 1000 + key.z))
		var mmi := _add_multimesh(mesh, chunks[key][0], chunks[key][1], 0.0, GRASS_RANGE)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end_margin = 5.0
		_density.append(mmi)


## Schilf (im flachen Wasser) und Ufergras: Automatik am Ufer plus von Hand gemalt (Plants).
## Eigene Kacheln je Art (PLANT_CHUNK), Gras-Shader mit Wind und Wegschrumpfen in der Ferne.
func _build_shore() -> void:
	var rng := RandomNumberGenerator.new()
	var chunks := {}   # Vector3i(cx, cz, Nummer der Art in SHORE_RANGE) -> [Transforms, Farben]
	var kinds: Array = SHORE_RANGE.keys()
	var all := []
	for e: Array in Plants.auto_shore(_dop_color_fine):
		if SHORE_RANGE.has(e[0]) and not Plants.is_managed("boden", e[1], e[2]):
			all.append(e)
	for e: Array in Plants.placed():
		if SHORE_RANGE.has(e[0]):
			rng.seed = Plants.mix(int(e[1] * 100.0), int(e[2] * 100.0), 5)
			all.append([e[0], e[1], e[2], e[3], e[4], rng.randf_range(0.8, 1.1)])
	var used := {}
	for e: Array in all:
		used[e[0]] = true
	var meshes := {}
	for id: String in used:   # nur Arten, die es auch gibt
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/grass.gdshader")
		var range_m: float = SHORE_RANGE[id]
		mat.set_shader_parameter("fade_end", range_m - 20.0)
		mat.set_shader_parameter("fade_begin", range_m - 50.0)
		var mesh: ArrayMesh
		if id.begins_with("schilf"):
			rng.seed = 41
			mat.set_shader_parameter("texture_albedo", _dry_reed_texture(rng) if id == "schilf_braun" else _reed_texture(rng))
			mat.set_shader_parameter("wind_strength", 0.16)
			mat.set_shader_parameter("alpha_boost", 0.08 if id == "schilf_braun" else 0.6)   # das braune ist dichter
			mesh = _reed_mesh()
		else:
			mat.set_shader_parameter("texture_albedo", preload("res://assets/grass/grassbushcc008.png"))
			mesh = _grass_mesh()
		mesh.surface_set_material(0, mat)
		meshes[id] = mesh
	for e: Array in all:
		var x: float = e[1]
		var z: float = e[2]
		var ground := Geo.height(x, z)
		var h: float = e[3]
		var tint: Color
		var w: float
		if (e[0] as String).begins_with("schilf"):
			# im Wasser Fuß am Seegrund: sichtbare Höhe über dem Wasser bleibt h; an Land steht es auf dem Boden
			w = 0.45 + h * 0.1
			h -= minf(ground, 0.0)
			tint = (Color(1.18, 1.2, 1.06) if e[0] == "schilf_braun" else Color(0.85, 0.85, 0.8)) * float(e[5])
		else:
			w = h * 1.3
			tint = Color(0.62, 0.66, 0.42) * float(e[5])
		var basis := Basis.from_scale(Vector3(w, h, w)).rotated(Vector3.UP, e[4])
		var key := Vector3i(floori(x / PLANT_CHUNK), floori(z / PLANT_CHUNK), kinds.find(e[0]))
		if not chunks.has(key):
			chunks[key] = [[], []]
		chunks[key][0].append(Transform3D(basis, Vector3(x, ground - 0.05, z)))
		chunks[key][1].append(tint)
	for key: Vector3i in chunks:
		await SoftStart.atem()
		var id: String = kinds[key.z]
		_shuffle(chunks[key], Plants.mix(key.x, key.y, 1000 + key.z))
		var mmi := _add_multimesh(meshes[id], chunks[key][0], chunks[key][1], 0.0, SHORE_RANGE[id])
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end_margin = 5.0
		_density.append(mmi)


## Schilf: drei Flächen im Stern (60°), 1 m breit und hoch, Fuß bei y = 0.
func _reed_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for k in 3:
		var d := Vector3.RIGHT.rotated(Vector3.UP, k * PI / 3.0) * 0.5
		var base := verts.size()
		verts.append_array([-d + Vector3.UP, d, -d, d + Vector3.UP])
		uvs.append_array([Vector2(0, 0), Vector2(1, 1), Vector2(0, 1), Vector2(1, 0)])
		indices.append_array([base, base + 1, base + 2, base + 3, base + 1, base])
	var normals := PackedVector3Array()
	for i in verts.size():
		normals.append(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Schilf-Textur (zur Laufzeit gemalt): schmale, leicht gebogene Halme, oben spitz, ein Teil
## mit brauner Rispe; unten dichter. Farbe steckt in der Textur (Tönung nur hell/dunkel).
func _reed_texture(rng: RandomNumberGenerator) -> ImageTexture:
	const W := 128
	const H := 256
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.45, 0.5, 0.3, 0.0))
	for k in 26:
		var x0 := rng.randf_range(8.0, W - 8.0)
		var top := rng.randf_range(0.0, H * 0.7)
		var bend := rng.randf_range(-14.0, 14.0)
		var width := rng.randf_range(1.6, 2.8)
		var green := Color(0.3, 0.42, 0.17).lerp(Color(0.5, 0.52, 0.27), rng.randf() * rng.randf()) * rng.randf_range(0.8, 1.1)
		var plume := rng.randf() < 0.3
		var y := float(H - 1)
		while y >= top:
			var f := (H - 1 - y) / (H - 1 - top)          # 0 unten, 1 oben
			var cx := x0 + bend * f * f
			var hw := width * (1.0 - f * 0.85)
			var shade := 0.7 + 0.3 * f
			for px in range(int(cx - hw), int(cx + hw) + 1):
				if px >= 0 and px < W:
					img.set_pixel(px, int(y), Color(green.r * shade, green.g * shade, green.b * shade, 1.0))
			y -= 1.0
		if plume:
			# Rispe: kleine braune Wolke an der Spitze
			var cx := x0 + bend
			for n in 60:
				var a := rng.randf() * TAU
				var r := sqrt(rng.randf())
				var px := int(cx + cos(a) * r * 4.0)
				var py := int(top + 9.0 + sin(a) * r * 11.0)
				if px >= 0 and px < W and py >= 0 and py < H:
					var pc := Color(0.42, 0.3, 0.2) * rng.randf_range(0.8, 1.15)
					pc.a = 1.0
					img.set_pixel(px, py, pc)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Braunes, trockenes Schilf (Vorjahr): strohfarbene Halme mit hängenden dürren Blättern, die meisten mit buschiger, zur Seite
## hängender Rispe. Doppelt so fein wie das grüne, weil man am Strand davorsteht. Gleiches Netz, gleiche Kosten.
func _dry_reed_texture(rng: RandomNumberGenerator) -> ImageTexture:
	const W := 256
	const H := 512
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.55, 0.43, 0.27, 0.0))
	for k in 24:
		var x0 := rng.randf_range(26.0, W - 26.0)
		var top := rng.randf_range(14.0, H * 0.55) if k > 5 else rng.randf_range(14.0, H * 0.2)
		var bend := clampf(rng.randf_range(-34.0, 34.0), 22.0 - x0, W - 22.0 - x0)
		var width := rng.randf_range(1.6, 2.9)
		var straw := Color(0.5, 0.36, 0.21).lerp(Color(0.77, 0.64, 0.43), rng.randf()) * rng.randf_range(0.8, 1.08)
		var foot := H - 1.0 - rng.randf_range(0.0, 20.0)   # ungleich lang, sonst sieht man die Unterkante der Flächen
		# dürre Blätter: setzen am Halm an, steigen kurz und hängen dann schlaff über
		for b in rng.randi_range(2, 4):
			var f := rng.randf_range(0.2, 0.8)
			var from := Vector2(x0 + bend * f * f, lerpf(foot, top, f))
			var dir := -1.0 if rng.randf() < 0.5 else 1.0
			var length := rng.randf_range(34.0, 78.0)
			var rise := rng.randf_range(0.3, 1.1)
			var leaf := straw.lerp(Color(0.6, 0.47, 0.29), 0.5) * rng.randf_range(0.7, 1.05)
			for i in int(length * 1.6):
				var t := i / (length * 1.6)
				_dab(img, from + Vector2(dir * t * length * 0.62, (t * t * 1.5 - t * rise) * length), 2.3 * (1.0 - t) + 0.5, leaf * (0.8 + 0.25 * t))
		for y in range(int(top), int(foot) + 1):
			var f := (foot - y) / (foot - top)          # 0 unten, 1 oben
			var knot := 0.72 if absf(fposmod(f * 7.0 + x0, 1.0) - 0.5) < 0.025 else 1.0   # Knoten am Halm
			_dab(img, Vector2(x0 + bend * f * f, y), width * (1.0 - f * 0.6), straw * (0.62 + 0.38 * f) * knot)
		if rng.randf() < 0.75:
			# Rispe: viele feine Strähnen, die alle zur selben Seite überhängen
			var lean := signf(bend) if absf(bend) > 4.0 else 1.0
			var plume := Color(0.36, 0.24, 0.16).lerp(Color(0.56, 0.41, 0.28), rng.randf())
			var size := rng.randf_range(34.0, 54.0)
			for s in 34:
				var at := rng.randf()
				var p := Vector2(x0 + bend + lean * at * at * 9.0, top + size * (0.75 - at * 0.95))
				var out := (lean * rng.randf_range(0.1, 1.0) if rng.randf() < 0.8 else -lean * rng.randf_range(0.1, 0.5)) * (1.1 - at) * 15.0
				var fall := rng.randf_range(6.0, 19.0)
				var col := plume * rng.randf_range(0.72, 1.3)
				for i in 16:
					var t := i / 15.0
					_dab(img, p + Vector2(out * t, fall * t * t - 5.0 * t), 1.5 - 0.9 * t, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Kleiner Farbtupfer (waagrechter Strich der halben Breite r) in ein Pflanzenbild.
func _dab(img: Image, at: Vector2, r: float, color: Color) -> void:
	var y := int(at.y)
	if y < 0 or y >= img.get_height():
		return
	color.a = 1.0
	for x in range(maxi(int(at.x - r + 0.5), 0), mini(int(at.x + r + 0.5), img.get_width() - 1) + 1):
		img.set_pixel(x, y, color)


## Zwei gekreuzte Flächen, 1 m breit und hoch, Fuß bei y = 0 (wie das Standard-Mesh von SimpleGrassTextured).
func _grass_mesh() -> ArrayMesh:
	var verts := PackedVector3Array([
		Vector3(-0.5, 1, 0), Vector3(0.5, 0, 0), Vector3(-0.5, 0, 0), Vector3(0.5, 1, 0),
		Vector3(0, 1, -0.5), Vector3(0, 0, 0.5), Vector3(0, 0, -0.5), Vector3(0, 1, 0.5)])
	var uvs := PackedVector2Array([
		Vector2(0, 0), Vector2(1, 1), Vector2(0, 1), Vector2(1, 0),
		Vector2(0, 0), Vector2(1, 1), Vector2(0, 1), Vector2(1, 0)])
	var normals := PackedVector3Array()
	for i in 8:
		normals.append(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 3, 1, 0, 4, 5, 6, 7, 5, 4])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
