class_name BeachProps
extends RefCounted
## Einzelne Strand-Objekte aus Blender (Holzstühle, Palmen, Plastikstühle, Ufermasten, Mülltonnen, Picknicktische,
## Grillhütte): Modelle DIR/NAME.glb, Standorte DIR/NAME.json (Spielkoordinaten).
## Vorlage ist der Blender-Master (blender/master/strand_master.blend), übernommen mit tools/export_strand.ps1.
## Je Art wird alles zu einem Netz je Material zusammengefasst (kostet beim Fahren nur wenige Zeichenaufrufe);
## Teile mit "far_model" bzw. "MODELL_fern" im glb bekommen in der Ferne ein grobes Netz.

const DIR := "res://assets/buildings/strand/"

## near = ab hier das grobe Netz (nur mit fern-Modell), range = ab hier unsichtbar (0 = immer sichtbar),
## tilt = mit dem Hang neigen
const KINDS := {
	"mast": {"near": 60.0},
	"grillhuette": {},
	"starthaus_t2": {},
	"schwimmsteg": {},
	"startsteg": {},
	"holzsteg": {},
	"brettstaender": {},
	"palme": {"near": 45.0},
	"holzstuhl": {"range": 130.0, "tilt": true},
	"picknicktisch": {"range": 130.0, "tilt": true},
	"plastikstuhl": {"range": 100.0},
	"muelltonne": {"range": 100.0},
	"fahne": {},
	"zelt": {},
	"zaun": {"range": 130.0},
}
const GAME_MODELS := ["wakeboard", "helm", "weste"]    # nur Lage aus Blender, das Modell baut das Spiel (Beach._boards_and_helmets)
const TILT_MAX := 0.2              # höchstens so stark neigen (rad)
const FAR := "fern"                # Meta: grobes Netz, keine Kollision im Strand-Modus
const NO_COLLIDE := "ohne_kollision"
const TRUNK_R := 0.16

## Palmenstämme (Fußpunkt) für die Kollision im Strand-Modus: gegen die Wedel soll man nicht laufen.
static var trunks: Array[Vector3] = []
static var _plain := {}                    # Teile ohne Textur, Farbe je Eckpunkt: matt (true) bzw. glatt (false)


static func build(parent: Node3D) -> void:
	trunks.clear()
	for kind in _kinds():
		var opt: Dictionary = KINDS.get(kind, {"range": 130.0})
		var meshes := load_meshes(kind)
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + kind + ".json"))
		if meshes.is_empty() or not data is Dictionary:
			push_error("Strand-Objekt fehlt: " + kind)
			continue
		var near := {}                     # Material -> SurfaceTool
		var far := {}
		for it: Dictionary in data["items"]:
			var model: String = it["model"]
			if model == "mast_rolle":
				continue                   # dreht sich: baut CableSystem
			if not meshes.has(model):
				push_error("Strand-Modell fehlt: " + model)
				continue
			var xf := place(it, opt.get("tilt", false))
			_add(near, meshes[model], xf)
			_add(far, meshes.get(model + "_fern", meshes[model]), xf)
			if kind == "palme":
				trunks.append(xf.origin)
		var switch_at: float = opt.get("near", 0.0)
		for mi in _commit(parent, near, kind):
			mi.visibility_range_end = switch_at if switch_at > 0.0 else float(opt.get("range", 0.0))
			if kind == "palme":
				mi.set_meta(NO_COLLIDE, true)
		if switch_at > 0.0:
			for mi in _commit(parent, far, kind + "_fern"):
				mi.visibility_range_begin = switch_at
				mi.set_meta(FAR, true)


## Zeilen (Modell, x, z, rot …) einer Art, z. B. für Hindernisse auf dem Wasser.
static func items(kind: String) -> Array:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + kind + ".json"))
	return data["items"] if data is Dictionary else []


## Bekannte Arten und alles, was im Blender-Master neu dazukam.
static func _kinds() -> Array[String]:
	var out: Array[String] = []
	out.assign(KINDS.keys())
	for f in DirAccess.get_files_at(DIR):
		if f.ends_with(".json") and not f.get_basename() in out and not f.get_basename() in GAME_MODELS:
			out.append(f.get_basename())
	return out


## Netze eines glb nach Objektname.
static func load_meshes(kind: String) -> Dictionary:
	var out := {}
	var path := DIR + kind + ".glb"
	if not ResourceLoader.exists(path):
		return out
	var scene := (load(path) as PackedScene).instantiate()
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		out[str(mi.name)] = mi.mesh
	scene.free()
	return out


## Lage aus der JSON-Zeile: ohne "y" auf dem Boden, auf Wunsch mit dem Hang geneigt.
static func place(it: Dictionary, tilt := false) -> Transform3D:
	var x: float = it["x"]
	var z: float = it["z"]
	var basis := Basis(Vector3.UP, deg_to_rad(it.get("rot", 0.0)))
	if it.has("q"):                       # im Master von Hand gekippt
		var q: Array = it["q"]
		basis = Basis(Quaternion(q[0], q[1], q[2], q[3]).normalized())
	elif tilt and not it.has("y"):
		var n := Vector3(Geo.height(x - 0.7, z) - Geo.height(x + 0.7, z), 1.4,
			Geo.height(x, z - 0.7) - Geo.height(x, z + 0.7)).normalized()
		var axis := Vector3.UP.cross(n)
		if axis.length() > 0.001:
			basis = Basis(axis.normalized(), minf(Vector3.UP.angle_to(n), TILT_MAX)) * basis
	var s: float = it.get("scale", 1.0)
	return Transform3D(basis.scaled_local(Vector3.ONE * s), Vector3(x, it.get("y", Geo.height(x, z)), z))


static func _add(groups: Dictionary, mesh: Mesh, xf: Transform3D) -> void:
	for s in mesh.get_surface_count():
		var mat := mesh.surface_get_material(s) as StandardMaterial3D
		var src := mesh
		var idx := s
		var key := mat
		if mat.albedo_texture == null and not mat.emission_enabled:
			# einfarbig: Farbe in die Eckpunkte, ein gemeinsames Material
			var arr := mesh.surface_get_arrays(s)
			var col := PackedColorArray()
			col.resize((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
			col.fill(mat.albedo_color)
			arr[Mesh.ARRAY_COLOR] = col
			arr[Mesh.ARRAY_TANGENT] = null
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			src = am
			idx = 0
			key = _plain_mat(mat.roughness > 0.65)
		if not groups.has(key):
			groups[key] = SurfaceTool.new()
		(groups[key] as SurfaceTool).append_from(src, idx, xf)


static func _plain_mat(matt: bool) -> StandardMaterial3D:
	if not _plain.has(matt):
		var m := Util.mat(Color.WHITE, 0.85 if matt else 0.55)
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED     # Stuhlschalen sind dünne Flächen
		_plain[matt] = m
	return _plain[matt]


static func _commit(parent: Node3D, groups: Dictionary, label: String) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for mat: StandardMaterial3D in groups:
		var mi := MeshInstance3D.new()
		mi.name = "Strand_" + label
		mi.mesh = (groups[mat] as SurfaceTool).commit()
		mi.material_override = mat
		parent.add_child(mi)
		out.append(mi)
	return out
