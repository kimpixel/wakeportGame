class_name SceneExport
extends RefCounted
## Referenz-Export der Spielwelt als glTF (.glb) für Blender (Test-Argument --export-glb=PFAD).
##
## Exportiert in Spielkoordinaten (Meter, Ursprung = T2-Startmast, −z entlang des T2-Seils); Blender
## dreht beim Import Y-oben nach Z-oben (Blender +Y = entlang T2, +X = rechts davon).
## Oberste Knoten = Gruppen (das Blender-Skript tools/import_reference.py macht daraus Collections):
##   Gelaende         Höhenmodell, UVs fürs Luftbild (Material Luftbild_Gesamt / Luftbild_Kern, Bilder setzt Blender)
##   Wasser           Wasserspiegel y = 0 über dem Datengebiet
##   Wald             je Baum eine einfache Krone (Doppelpyramide, Farbe aus dem Luftbild als Vertex-Farbe)
##   Strand           Hütten, Stege, Palmen, Strand- und Wasser-Objekte (Beach)
##   Anlage_T1/_T2    Masten, Seil, Carrier
##   Bojen            Wendebojen und Bojenleinen
##   Features_<ID>    Features eines Setups (mit --export-setups=all alle Setups)
## Shader-Materialien gehen über glTF nicht: sie werden durch einfache Farben ersetzt. Figuren (Skelette),
## Gras, Schilf, Fahrer und UI fehlen absichtlich.

const TERRAIN_STEP := 2.0     # Raster des Geländes (m), im hochaufgelösten Kern halb so fein
const MERGE_LIMIT := 0        # MultiMeshes immer zu einem Mesh zusammenfassen

static var _mat_cache := {}


## Baut die Export-Szene aus dem laufenden Spiel und schreibt die Datei. Gibt OK oder einen Fehlercode zurück.
static func run(main: Node, path: String, setups: Array) -> int:
	_mat_cache.clear()
	var t0 := Time.get_ticks_msec()
	var root := Node3D.new()
	root.name = "Wakeport"
	_group(root, "Gelaende").add_child(_terrain_node())
	_group(root, "Wasser").add_child(_water_node())
	_group(root, "Wald").add_child(_forest_node(main.terrain))
	_copy_into(_group(root, "Strand"), main.beach)
	_copy_into(_group(root, "Anlage_T2"), main.cable)
	_copy_into(_group(root, "Anlage_T1"), main.cable_t1)
	_copy_into(_group(root, "Bojen"), main.buoys)
	for s: Dictionary in setups:
		var fs: Node3D = s["node"]
		_copy_into(_group(root, "Features_" + _clean(str(s["id"]))), fs)
	_marker_nodes(_group(root, "Marker"), main)

	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(root, state)
	if err == OK:
		err = doc.write_to_filesystem(state, path)
	print("EXPORT %s: %s, %d ms" % [path, "OK" if err == OK else "Fehler %d" % err, Time.get_ticks_msec() - t0])
	root.free()
	return err


static func _group(root: Node3D, name: String) -> Node3D:
	var g := Node3D.new()
	g.name = name
	root.add_child(g)
	return g


static func _clean(s: String) -> String:
	var out := ""
	for ch in s:
		out += ch if (ch.is_valid_identifier() or ch.is_valid_int()) else "_"
	return out


# ---------------------------------------------------------------- Gelände und Wasser

## Gelände: Raster in UTM-Richtung (passt zum Luftbild), außen grob mit dop_wide, im Kern fein mit dop_core.
static func _terrain_node() -> Node3D:
	var node := Node3D.new()
	node.name = "Gelaende_Mesh"
	var core := Geo.core
	var wide := _grid_mesh(Geo.area, TERRAIN_STEP, core, Geo.area, "Luftbild_Gesamt")
	var mi := MeshInstance3D.new()
	mi.name = "Gelaende_Gesamt"
	mi.mesh = wide
	node.add_child(mi)
	var fine := _grid_mesh(core, TERRAIN_STEP * 0.5, Rect2(), core, "Luftbild_Kern")
	var mc := MeshInstance3D.new()
	mc.name = "Gelaende_Kern"
	mc.mesh = fine
	node.add_child(mc)
	return node


## Raster über rect (relativ zum Ursprung, dE/dN), Zellen in hole ausgelassen; UV über uv_rect (Bild oben = Norden).
static func _grid_mesh(rect: Rect2, step: float, hole: Rect2, uv_rect: Rect2, mat_name: String) -> ArrayMesh:
	var nx := int(round(rect.size.x / step))
	var ny := int(round(rect.size.y / step))
	var idx := PackedInt32Array()
	idx.resize((nx + 1) * (ny + 1))
	idx.fill(-1)
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var tris := PackedInt32Array()
	for j in ny:
		for i in nx:
			var e := rect.position.x + (i + 0.5) * step
			var n := rect.position.y + (j + 0.5) * step
			if hole.has_area() and hole.has_point(Vector2(e, n)):
				continue
			var q: Array[int] = []
			for c: Vector2i in [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]:
				var k := c.y * (nx + 1) + c.x
				if idx[k] < 0:
					var de := rect.position.x + c.x * step
					var dn := rect.position.y + c.y * step
					var g := Geo.rel_to_game(de, dn)
					idx[k] = verts.size()
					verts.append(Vector3(g.x, Geo.height(g.x, g.y), g.y))
					uvs.append(Vector2((de - uv_rect.position.x) / uv_rect.size.x, (uv_rect.end.y - dn) / uv_rect.size.y))
				q.append(idx[k])
			# Spielraum ist gegenüber UTM gespiegelt (rechtshändig, Y oben): Reihenfolge so, dass die Normale nach oben zeigt
			tris.append_array([q[0], q[2], q[1], q[0], q[3], q[2]])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in verts.size():
		st.set_uv(uvs[v])
		st.add_vertex(verts[v])
	for t in tris:
		st.add_index(t)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.resource_name = mat_name
	mat.roughness = 1.0
	st.set_material(mat)
	var mesh := st.commit()
	# Normalen prüfen (Wicklung): zeigt die erste nach unten, Dreiecke umdrehen
	var arr := mesh.surface_get_arrays(0)
	var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	if nrm.size() > 0 and nrm[0].y < 0.0:
		var ind: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for t in range(0, ind.size(), 3):
			var tmp := ind[t + 1]
			ind[t + 1] = ind[t + 2]
			ind[t + 2] = tmp
		for v in nrm.size():
			nrm[v] = -nrm[v]
		arr[Mesh.ARRAY_INDEX] = ind
		arr[Mesh.ARRAY_NORMAL] = nrm
		mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(0, mat)
	return mesh


static func _water_node() -> MeshInstance3D:
	var a := Geo.area
	var pts: Array[Vector3] = []
	for c: Vector2 in [a.position, Vector2(a.end.x, a.position.y), a.end, Vector2(a.position.x, a.end.y)]:
		var g := Geo.rel_to_game(c.x, c.y)
		pts.append(Vector3(g.x, 0.0, g.y))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for p in pts:
		st.add_vertex(p)
	for t: int in [0, 2, 1, 0, 3, 2]:
		st.add_index(t)
	var mat := StandardMaterial3D.new()
	mat.resource_name = "Wasser"
	mat.albedo_color = Color(0.15, 0.35, 0.5, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.1
	st.set_material(mat)
	var mesh := st.commit()
	if mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() > 0:
		# Wicklung wie beim Gelände sicherstellen: Normale nach oben
		var arr := mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ind: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		if (v[ind[1]] - v[ind[0]]).cross(v[ind[2]] - v[ind[0]]).y < 0.0:
			for t in range(0, ind.size(), 3):
				var tmp := ind[t + 1]
				ind[t + 1] = ind[t + 2]
				ind[t + 2] = tmp
			arr[Mesh.ARRAY_INDEX] = ind
			mesh = ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = "Wasserspiegel"
	mi.mesh = mesh
	return mi


# ---------------------------------------------------------------- Wald

## Je Baum eine Doppelpyramide in der Größe seiner (sehr fernen) Krone, Farbe aus dem Luftbild.
static func _forest_node(terrain: Terrain) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 0
	for mmi: MultiMeshInstance3D in terrain._tree_vfar:
		var mm := mmi.multimesh
		var box := mm.mesh.get_aabb()
		var c := box.get_center()
		var h := box.size * 0.5
		var tip := [Vector3(c.x, c.y + h.y, c.z), Vector3(c.x, c.y - h.y, c.z)]
		var ring := [Vector3(c.x + h.x, c.y, c.z), Vector3(c.x, c.y, c.z + h.z),
			Vector3(c.x - h.x, c.y, c.z), Vector3(c.x, c.y, c.z - h.z)]
		for i in mm.instance_count:
			var t := mmi.global_transform * mm.get_instance_transform(i)
			st.set_color(mm.get_instance_color(i))
			for k in 4:
				var a: Vector3 = t * ring[k]
				var b: Vector3 = t * ring[(k + 1) % 4]
				for top in 2:
					var p: Vector3 = t * tip[top]
					if top == 0:
						st.add_vertex(p)
						st.add_vertex(b)
						st.add_vertex(a)
					else:
						st.add_vertex(p)
						st.add_vertex(a)
						st.add_vertex(b)
			n += 1
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.resource_name = "Wald"
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	st.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.name = "Baumkronen"
	mi.mesh = st.commit()
	print("EXPORT Wald: %d Bäume" % n)
	return mi


# ---------------------------------------------------------------- Objekte kopieren

## Kopiert die sichtbaren Meshes unter src (mit Hierarchie, ohne Figuren) nach dst.
static func _copy_into(dst: Node3D, src: Node3D) -> void:
	dst.transform = src.global_transform
	_copy_children(dst, src)


static func _copy_children(dst: Node3D, src: Node) -> void:
	for child in src.get_children():
		if child is Skeleton3D or not child is Node3D:
			continue
		var n3 := child as Node3D
		if not n3.visible:
			continue
		var out: Node3D = null
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			if mi.mesh != null and mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
				var m := MeshInstance3D.new()
				m.mesh = _convert_mesh(mi.mesh, mi)
				out = m
		elif child is MultiMeshInstance3D:
			var mmi := child as MultiMeshInstance3D
			if mmi.multimesh != null and mmi.multimesh.mesh != null and mmi.multimesh.instance_count > 0 \
					and mmi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
				var m := MeshInstance3D.new()
				m.mesh = _merge_multimesh(mmi)
				out = m
		if out == null:
			out = Node3D.new()
		out.transform = n3.transform
		var nm := String(child.name)
		out.name = nm if not nm.begins_with("@") else child.get_class().replace("Instance3D", "")
		dst.add_child(out, true)
		_copy_children(out, child)
		# leere Hilfsknoten weglassen
		if out.get_class() == "Node3D" and out.get_child_count() == 0:
			dst.remove_child(out)
			out.free()


static func _surface_mat(mesh: Mesh, s: int, gi: GeometryInstance3D) -> Material:
	if gi.material_override:
		return gi.material_override
	if gi is MeshInstance3D and (gi as MeshInstance3D).get_surface_override_material(s):
		return (gi as MeshInstance3D).get_surface_override_material(s)
	if mesh is PrimitiveMesh and (mesh as PrimitiveMesh).material:
		return (mesh as PrimitiveMesh).material
	return mesh.surface_get_material(s)


static func _convert_mesh(mesh: Mesh, gi: GeometryInstance3D) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		if arr.is_empty() or arr[Mesh.ARRAY_VERTEX] == null:
			continue
		var prim := Mesh.PRIMITIVE_TRIANGLES
		if mesh is ArrayMesh:
			prim = (mesh as ArrayMesh).surface_get_primitive_type(s)
		# nur Position, Normale, UV, Farbe, Index (Tangenten/Knochen/Zusatzdaten weg)
		var clean := []
		clean.resize(Mesh.ARRAY_MAX)
		for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_COLOR, Mesh.ARRAY_INDEX]:
			clean[k] = arr[k]
		out.add_surface_from_arrays(prim, clean)
		out.surface_set_material(out.get_surface_count() - 1, _convert_mat(_surface_mat(mesh, s, gi), arr[Mesh.ARRAY_COLOR] != null))
	return out


static func _merge_multimesh(mmi: MultiMeshInstance3D) -> ArrayMesh:
	var mm := mmi.multimesh
	var src := _convert_mesh(mm.mesh, mmi)
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in mm.instance_count:
			st.append_from(src, s, mm.get_instance_transform(i))
		st.set_material(src.surface_get_material(s))
		st.commit(out)
	return out


## Shader- und andere Materialien -> einfaches StandardMaterial3D (gleiche Quelle = gleiches Material).
static func _convert_mat(m: Material, has_colors: bool) -> StandardMaterial3D:
	var key: Variant = m if m != null else "none"
	if _mat_cache.has(key):
		return _mat_cache[key]
	var out := StandardMaterial3D.new()
	out.roughness = 0.8
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		out.albedo_color = b.albedo_color
		out.roughness = b.roughness
		out.metallic = b.metallic
		out.vertex_color_use_as_albedo = b.vertex_color_use_as_albedo
		if b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			out.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if b.albedo_texture is ImageTexture:
			out.albedo_texture = b.albedo_texture
		out.resource_name = b.resource_name if b.resource_name != "" else "Farbe_" + b.albedo_color.to_html(false)
	elif m is ShaderMaterial:
		var sm := m as ShaderMaterial
		var file := sm.shader.resource_path.get_file().get_basename() if sm.shader else "shader"
		var col: Variant = sm.get_shader_parameter("base_color")
		if col == null:
			col = sm.get_shader_parameter("albedo")
		if col == null:
			col = {"feature": Color(0.93, 0.94, 0.93), "feature_rail": Color(0.06, 0.06, 0.07),
				"bark": Color(0.3, 0.22, 0.15), "foliage": Color(0.2, 0.33, 0.15), "canopy": Color(0.18, 0.3, 0.14),
				"grass": Color(0.3, 0.45, 0.2)}.get(file, Color(0.7, 0.7, 0.7))
		if col is Vector3:
			col = Color(col.x, col.y, col.z)
		out.albedo_color = col
		out.vertex_color_use_as_albedo = has_colors and file in ["foliage", "bark"]
		out.resource_name = file + "_" + (col as Color).to_html(false)
	else:
		out.albedo_color = Color(0.7, 0.7, 0.7)
		out.resource_name = "Grau"
	_mat_cache[key] = out
	return out


# ---------------------------------------------------------------- Marker

## Leere Punkte als Bezug: Masten, Wendepunkte, rote Bojen-Lage (in Blender Empties).
static func _marker_nodes(dst: Node3D, main: Node) -> void:
	for key: String in Geo.masts:
		var e := Node3D.new()
		e.name = "Mast_" + key
		e.position = Geo.masts[key]
		dst.add_child(e)
	var n := Node3D.new()
	n.name = "Norden"
	n.rotation.y = Geo.north_yaw()
	dst.add_child(n)
