class_name MeshMerge
extends RefCounted
## Fasst feste Einzelteile (Bretter, Pfosten, Stangen …) zu wenigen Netzen zusammen: jedes MeshInstance3D kostet beim
## Zeichnen einen eigenen Aufruf (mit Schatten mehrere) – am Strand waren das über 700. Einfarbige Teile kommen in ein
## gemeinsames Netz mit Farbe je Eckpunkt, Teile mit besonderem Material (Metall, Folie, leuchtend) in eins je Material.
## Unverändert bleiben Teile mit Shader oder Textur, Figuren (Skelett), MultiMeshes und Unsichtbares.
## Nur für Teile, die sich danach nie mehr einzeln bewegen!

const ROUGH_SPLIT := 0.65         # darunter glatt (Kunststoff, Blech), darüber matt (Holz, Stoff)
const ROUGH_SMOOTH := 0.55
const ROUGH_MATT := 0.85
const SMALL_SPHERE := 0.15        # kleine Kugeln (m): grob statt mit 4000 Dreiecken

## Sammelt die Geometrie eines Materials (eigene Klasse: Packed-Arrays in Dictionaries würden beim Zugriff kopiert).
class Group:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()
	var plain := false

static var _plain := {}           # Rauheit -> gemeinsames Material mit Eckpunkt-Farben


## Teile unter nodes zusammenfassen, das Ergebnis hängt an root (Lage relativ zu root bleibt). Zweige in skip bleiben.
static func merge(root: Node3D, nodes: Array[Node], skip: Array[Node] = []) -> void:
	var parts: Array[MeshInstance3D] = []
	for n in nodes:
		_collect(n, skip, parts)
	var inv := root.global_transform.affine_inverse()
	var groups := {}                  # Material -> Group
	for mi in parts:
		var src := mi.material_override as StandardMaterial3D
		var plain := _is_plain(src)
		var mat := _plain_mat(src.roughness) if plain else src
		if not groups.has(mat):
			groups[mat] = Group.new()
			groups[mat].plain = plain
		_append(groups[mat], mi, inv * mi.global_transform, src.albedo_color)
	for mat: StandardMaterial3D in groups:
		var g: Group = groups[mat]
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = g.v
		arr[Mesh.ARRAY_NORMAL] = g.n
		if g.plain:
			arr[Mesh.ARRAY_COLOR] = g.c
		arr[Mesh.ARRAY_INDEX] = g.i
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var out := MeshInstance3D.new()
		out.name = "Zusammengefasst"
		out.mesh = mesh
		out.material_override = mat
		root.add_child(out)
	for mi in parts:
		mi.free()


static func _collect(n: Node, skip: Array[Node], out: Array[MeshInstance3D]) -> void:
	if n in skip or n is Skeleton3D or (n is Node3D and not (n as Node3D).visible):
		return
	for c in n.get_children():
		_collect(c, skip, out)
	var mi := n as MeshInstance3D
	if mi and mi.mesh and mi.get_child_count() == 0 and mi.material_override is StandardMaterial3D \
			and (mi.material_override as StandardMaterial3D).albedo_texture == null and mi.global_basis.determinant() > 0.0:
		out.append(mi)


## Einfach nur eine Farbe: darf ins gemeinsame Netz.
static func _is_plain(m: StandardMaterial3D) -> bool:
	return m.metallic == 0.0 and not m.emission_enabled and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED \
			and m.cull_mode == BaseMaterial3D.CULL_BACK and m.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL \
			and not m.clearcoat_enabled and not m.has_meta("base")


static func _plain_mat(roughness: float) -> StandardMaterial3D:
	var r := ROUGH_SMOOTH if roughness < ROUGH_SPLIT else ROUGH_MATT
	if not _plain.has(r):
		var m := Util.mat(Color.WHITE, r)
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		_plain[r] = m
	return _plain[r]


static func _append(g: Group, mi: MeshInstance3D, xf: Transform3D, color: Color) -> void:
	var mesh := mi.mesh
	if mesh is SphereMesh and (mesh as SphereMesh).radius < SMALL_SPHERE:
		(mesh as SphereMesh).radial_segments = 10
		(mesh as SphereMesh).rings = 5
	var normal_basis := xf.basis.inverse().transposed()    # Stäbe sind in der Länge skaliert
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		if arr.is_empty():
			continue
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var first: int = g.v.size()
		g.v.append_array(xf * v)
		for k in nrm.size():
			nrm[k] = (normal_basis * nrm[k]).normalized()
		g.n.append_array(nrm)
		var col := PackedColorArray()
		col.resize(v.size())
		col.fill(color)
		g.c.append_array(col)
		var idx := PackedInt32Array()
		if arr[Mesh.ARRAY_INDEX] != null:
			idx = arr[Mesh.ARRAY_INDEX]
		if idx.is_empty():
			idx = PackedInt32Array(range(v.size()))
		for k in idx.size():
			idx[k] += first
		g.i.append_array(idx)
