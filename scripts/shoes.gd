class_name Shoes
extends RefCounted
## Schuhe für die Leute am Strand (tools/character/build_schuhe.py, assets/characters/schuhe.glb): je Figur eigene Netze, genau über ihren
## Fuß gebaut. Sie hängen am Skelett (Fuß, Zehen, Unterschenkel), der Schuh knickt also am Ballen mit. Farben: shaders/schuh.gdshader.
## Anziehen: Shoes.wear(Figur, Skelett, "guest_m", "sneaker" oder "schlappe", Farbe, Akzent) – die Figur danach um SOLE höher stellen.

const MODEL := "res://assets/characters/schuhe.glb"
const SOLE := 0.019                  # m Sohle unter dem Fuß (DICK im Bauskript)
const FAR := 7.0                     # m: ab hier das grobe Netz
static var _meshes := {}             # Name im glb -> Mesh
static var _built := {}              # Name -> Netz mit Knochengewichten
static var _mats := {}


## Zieht Schuhe an und gibt die Sohlenhöhe zurück (0 = für diese Figur gibt es keine).
static func wear(fig: Node3D, skel: Skeleton3D, who: String, art: String, farbe := Color.WHITE, akzent := Color(0.12, 0.13, 0.15), cut := false) -> float:
	if _meshes.is_empty() and ResourceLoader.exists(MODEL):
		var root: Node = (load(MODEL) as PackedScene).instantiate()
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			_meshes[String(mi.name)] = mi.mesh
		root.free()
	var id := art + "_" + who
	if not _meshes.has(id):
		return 0.0
	# Skelettraum: die Netze stehen im Modellraum der Figur
	var to := Transform3D.IDENTITY
	var n: Node = skel
	while n != fig and n is Node3D:
		to = (n as Node3D).transform * to
		n = n.get_parent()
	for far: bool in [false, true]:
		var mi := MeshInstance3D.new()
		mi.mesh = _bind(id + ("_fern" if far else ""), skel, to.affine_inverse())
		mi.skin = skel.create_skin_from_rest_transforms()
		mi.material_override = _mat(farbe, akzent)
		if far:
			mi.visibility_range_begin = FAR
			mi.visibility_range_end = 70.0
		else:
			mi.visibility_range_end = FAR
		skel.add_child(mi)
		mi.skeleton = NodePath("..")
	if cut and art == "sneaker":             # Zehen und Ferse stoßen sonst beim Abrollen durch; mit RiderLook angezogene Figuren: dort hide_feet
		var look := RiderLook.new()
		look.hide_feet = true
		for mi: MeshInstance3D in fig.find_children("*", "MeshInstance3D", true, false):
			if mi.skin and mi.get_parent() == skel and mi.mesh is ArrayMesh and not mi.material_override is ShaderMaterial:
				look._cut_skin(mi)
	return SOLE


static func _bind(id: String, skel: Skeleton3D, to: Transform3D) -> ArrayMesh:
	if _built.has(id):
		return _built[id]
	var arr := (_meshes[id] as Mesh).surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var w: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var idx := {}
	for b: String in ["foot_l", "ball_l", "calf_l", "foot_r", "ball_r", "calf_r"]:
		idx[b] = maxi(skel.find_bone(b), 0)
	for i in verts.size():
		var side := "_l" if verts[i].x > 0.0 else "_r"
		bones.append_array([idx["foot" + side], idx["ball" + side], idx["calf" + side], 0])
		var ball := clampf(w[i].x, 0.0, 1.0)
		var calf := clampf(w[i].y, 0.0, 1.0 - ball)
		weights.append_array([1.0 - ball - calf, ball, calf, 0.0])
		verts[i] = to * verts[i]
		normals[i] = (to.basis * normals[i]).normalized()
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TEX_UV2] = null
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = weights
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_built[id] = m
	return m


static func _mat(farbe: Color, akzent: Color) -> ShaderMaterial:
	var key := [farbe, akzent]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/schuh.gdshader")
		m.set_shader_parameter("bild", load("res://assets/characters/schuhe_farbe.jpg"))
		m.set_shader_parameter("relief", load("res://assets/characters/schuhe_relief.jpg"))
		m.set_shader_parameter("rau", load("res://assets/characters/schuhe_rau.jpg"))
		m.set_shader_parameter("farbe", farbe)
		m.set_shader_parameter("akzent", akzent)
		_mats[key] = m
	return _mats[key]
