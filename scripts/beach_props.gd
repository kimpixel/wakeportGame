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
	"grillhuette": {},                  # Wimpel- und Lichterketten bewegt der Wind (_build_garlands)
	"starthaus_t2": {},
	"schwimmsteg": {},
	"startsteg": {},
	"holzsteg": {},
	"brettstaender": {},
	"palme": {"near": 45.0},            # Krone bewegt der Wind (_build_palms)
	"holzstuhl": {"range": 130.0, "tilt": true},
	"picknicktisch": {"range": 130.0, "tilt": true},
	"plastikstuhl": {"range": 100.0},
	"muelltonne": {"range": 100.0},
	"fahne": {},                        # Tuch und Beachflags bewegt der Wind (_build_flags)
	"zelt": {},                         # Plane bewegt der Wind (_build_tarp)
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
	var flags := not _exporting()          # für Blender bleiben die Fahnen feste Netze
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
			if model == "grillhuette" and flags:
				_add(near, _build_garlands(parent, meshes[model], xf), xf)
				continue
			if model == "partyzelt" and flags:
				_build_tarp(parent, meshes[model], xf)
				continue
			_add(near, meshes[model], xf, flags and kind == "fahne")
			_add(far, meshes.get(model + "_fern", meshes[model]), xf)
			if kind == "palme":
				trunks.append(xf.origin)
		var switch_at: float = opt.get("near", 0.0)
		var sway := kind == "palme" and flags
		for mi in _build_palms(parent, data["items"], meshes, "") if sway else _commit(parent, near, kind):
			mi.visibility_range_end = switch_at if switch_at > 0.0 else float(opt.get("range", 0.0))
			if kind == "palme":
				mi.set_meta(NO_COLLIDE, true)
		if kind == "fahne" and flags:
			_build_flags(parent, data["items"], meshes)
		if switch_at > 0.0:
			for mi in _build_palms(parent, data["items"], meshes, "_fern") if sway else _commit(parent, far, kind + "_fern"):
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


static func _exporting() -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--export-glb"):
			return true
	return false


## Alles an den Fahnen, was der Wind bewegt (Tuch, Stangen der Beachflags): zwei Netze (bedruckt / einfarbig) für alle Fahnen
## zusammen, die Bewegung rechnet flag.gdshader aus der Lage im Tuch und dem Fußpunkt. Feste Masten bleiben in _add.
static func _build_flags(parent: Node3D, rows: Array, meshes: Dictionary) -> void:
	var sets := {}                         # Textur (oder null) -> Arrays
	for it: Dictionary in rows:
		var mesh: Mesh = meshes.get(it["model"])
		if mesh == null:
			continue
		var xf := place(it)
		var size := xf.basis.get_scale().x
		var yaw := atan2(-xf.basis.x.z, xf.basis.x.x)
		var feather := false
		for s in mesh.get_surface_count():
			feather = feather or mesh.surface_get_material(s).resource_name == "Flagge_Stange"
		for s in mesh.get_surface_count():
			var mat := mesh.surface_get_material(s) as StandardMaterial3D
			if mat.resource_name == "Flagge_Mast":
				continue
			var arr := mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
			var top := 0.0
			var wide := 0.0
			for p in v:
				top = maxf(top, p.y * size)
				wide = maxf(wide, p.x * size)
			var rod := mat.resource_name == "Flagge_Stange"
			var kind := 0.0 if rod else (-top if feather else wide)
			var tex := mat.albedo_texture
			if not sets.has(tex):
				sets[tex] = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedColorArray(), PackedFloat32Array(), PackedFloat32Array()]
			var o: Array = sets[tex]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			for i in range(0, idx.size(), 3):
				# Tuch feiner teilen (jedes Dreieck in vier), sonst sind die Wellen eckig
				var a := [idx[i], idx[i + 1], idx[i + 2]]
				var tris := [[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)]]
				if not rod:
					var ab := Vector3(0.5, 0.5, 0)
					var bc := Vector3(0, 0.5, 0.5)
					var ca := Vector3(0.5, 0, 0.5)
					tris = [[Vector3(1, 0, 0), ab, ca], [ab, Vector3(0, 1, 0), bc], [ca, bc, Vector3(0, 0, 1)], [ab, bc, ca]]
				for tri: Array in tris:
					for w: Vector3 in tri:
						var p: Vector3 = (v[a[0]] * w.x + v[a[1]] * w.y + v[a[2]] * w.z) * size
						var nn: Vector3 = n[a[0]] * w.x + n[a[1]] * w.y + n[a[2]] * w.z
						o[0].append(xf.origin + Basis(Vector3.UP, yaw) * p)
						o[1].append(nn.normalized())
						o[2].append(uv[a[0]] * w.x + uv[a[1]] * w.y + uv[a[2]] * w.z)
						var c := mat.albedo_color.srgb_to_linear()
						c.a = 0.5 if tex == null else (1.0 if nn.z > 0.0 else 0.0)
						o[3].append(c)
						o[4].append_array([p.x, p.y, p.z, yaw])
						o[5].append_array([xf.origin.x, xf.origin.y, xf.origin.z, kind])
	for tex: Texture2D in sets:
		var o: Array = sets[tex]
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = o[0]
		arr[Mesh.ARRAY_NORMAL] = o[1]
		arr[Mesh.ARRAY_TEX_UV] = o[2]
		arr[Mesh.ARRAY_COLOR] = o[3]
		arr[Mesh.ARRAY_CUSTOM0] = o[4]
		arr[Mesh.ARRAY_CUSTOM1] = o[5]
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {},
			(Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/flag.gdshader")
		m.set_shader_parameter("bedruckt", tex != null)
		if tex:
			m.set_shader_parameter("druck", tex)
		var mi := MeshInstance3D.new()
		mi.name = "Strand_fahne_wind"
		mi.mesh = am
		mi.material_override = m
		mi.extra_cull_margin = 2.0
		mi.set_meta(NO_COLLIDE, true)
		parent.add_child(mi)


## Grillhütte: Wimpelketten und Lichterkette aus dem Netz lösen und als eigene Netze bauen, garland.gdshader lässt sie schwingen.
## Gefunden werden sie an der Form der zusammenhängenden Teile: dünne Schnurstücke und Wimpel über 2 m Höhe; Birnen haben ein
## leuchtendes Material. Schnurstücke in einer Linie sind eine Kette. Zurück kommt das Netz der festen Hütte ohne sie.
static func _build_garlands(parent: Node3D, mesh: Mesh, xf: Transform3D) -> Mesh:
	var rest := ArrayMesh.new()
	var chains := {}                       # [läuft entlang x?, Lage quer] -> [erster, letzter Punkt]
	var loose: Array = []                  # [Fläche, Eckpunkt-Nummern (Dreiecke), Kasten, Wimpel?]
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var glow := (mesh.surface_get_material(s) as StandardMaterial3D).emission_enabled
		var keep := PackedInt32Array()
		for part: PackedInt32Array in _parts(v, arr[Mesh.ARRAY_INDEX]):
			var box := AABB(v[part[0]], Vector3.ZERO)
			for i in part:
				box = box.expand(v[i])
			var thin := minf(box.size.x, box.size.z)
			var long := maxf(box.size.x, box.size.z)
			var high := box.position.y > 2.0 and thin < 0.025
			var pennant := high and part.size() <= 6 and long < 0.3 and box.size.y > 0.1
			if high and not pennant and long > 0.25 and box.size.y < 0.16:
				var along := box.size.x > box.size.z
				var key := [along, snappedf(box.get_center().z if along else box.get_center().x, 0.04)]
				for i in part:
					var e: Array = chains.get(key, [v[i], v[i]])
					var r := v[i].x if along else v[i].z
					if r < ((e[0] as Vector3).x if along else (e[0] as Vector3).z):
						e[0] = v[i]
					if r > ((e[1] as Vector3).x if along else (e[1] as Vector3).z):
						e[1] = v[i]
					chains[key] = e
				loose.append([s, part, box, false])
			elif pennant or glow:
				loose.append([s, part, box, pennant])
			else:
				keep.append_array(part)
		if not keep.is_empty():
			arr[Mesh.ARRAY_INDEX] = keep
			rest.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			rest.surface_set_material(rest.get_surface_count() - 1, mesh.surface_get_material(s))
	var tools := {}                        # Fläche -> SurfaceTool
	for l: Array in loose:
		var s: int = l[0]
		var box: AABB = l[2]
		var mid := box.get_center()
		# nächste Kette; Teile sitzen auf ihrer Linie
		var best: Array = []
		var best_d := 0.12
		for key: Array in chains:
			var e: Array = chains[key]
			var a := Vector2(e[0].x, e[0].z)
			var b := Vector2(e[1].x, e[1].z)
			var d := Geometry2D.get_closest_point_to_segment(Vector2(mid.x, mid.z), a, b).distance_to(Vector2(mid.x, mid.z))
			if key[0] != (box.size.x > box.size.z) and absf(box.size.x - box.size.z) > 0.05:
				continue                       # anderer Verlauf (Ecke)
			if d < best_d:
				best_d = d
				best = e
		var arr := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		if not tools.has(s):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
			st.set_custom_format(1, SurfaceTool.CUSTOM_RGBA_FLOAT)
			tools[s] = st
		var tool: SurfaceTool = tools[s]
		for i: int in l[1]:
			var hook := v[i]                   # ohne Kette: fest
			var axis := Vector3.RIGHT
			if not best.is_empty():
				var a: Vector3 = best[0]
				var b: Vector3 = best[1]
				axis = (b - a).normalized()
				hook = a + axis * (v[i] - a).dot(axis)
			var w := xf * hook
			var ax := (xf.basis * axis).normalized()
			tool.set_normal((xf.basis * n[i]).normalized())
			tool.set_uv(uv[i] if uv.size() > i else Vector2.ZERO)
			tool.set_custom(0, Color(w.x, w.y, w.z, box.end.y - v[i].y if l[3] else 0.0))
			tool.set_custom(1, Color(ax.x, ax.y, ax.z, 0.0))
			tool.add_vertex(xf * v[i])
	for s: int in tools:
		var src := mesh.surface_get_material(s) as StandardMaterial3D
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/garland.gdshader")
		m.set_shader_parameter("mit_bild", src.albedo_texture != null)
		if src.albedo_texture:
			m.set_shader_parameter("bild", src.albedo_texture)
		m.set_shader_parameter("farbe", src.albedo_color)
		m.set_shader_parameter("rau", src.roughness)
		if src.emission_enabled:
			m.set_shader_parameter("leuchten", src.emission * src.emission_energy_multiplier)
		var mi := MeshInstance3D.new()
		mi.name = "Strand_ketten"
		mi.mesh = (tools[s] as SurfaceTool).commit()
		mi.material_override = m
		mi.extra_cull_margin = 0.5
		mi.set_meta(NO_COLLIDE, true)
		parent.add_child(mi)
	return rest


## Zusammenhängende Teile eines Netzes (über gleiche Lage der Eckpunkte), je Teil die Eckpunkt-Nummern seiner Dreiecke.
static func _parts(v: PackedVector3Array, idx: PackedInt32Array) -> Array:
	var same := {}
	var up := PackedInt32Array()
	up.resize(v.size())
	for i in v.size():
		var k := v[i].snapped(Vector3.ONE * 0.001)
		if not same.has(k):
			same[k] = i
		up[i] = same[k]
	var root := func(i: int) -> int:
		while up[i] != i:
			i = up[i]
		return i
	for t in range(0, idx.size(), 3):
		var a: int = root.call(idx[t])
		for k: int in [1, 2]:
			var b: int = root.call(idx[t + k])
			if a != b:
				up[b] = a
	var out := {}
	for t in range(0, idx.size(), 3):
		var r: int = root.call(idx[t])
		if not out.has(r):
			out[r] = PackedInt32Array()
		out[r].append_array([idx[t], idx[t + 1], idx[t + 2]])
	return out.values()


const TARP_CELL := 0.5             # m: so fein wird die Zeltplane geteilt
const TARP_POST := 2.8             # m: ungefährer Abstand der Pfosten und Dachsparren

## Partyzelt: die großen Flächen aus dem Blender-Master fein geteilt, zwischen den Pfosten bewegt sie tarp.gdshader.
## Wände laufen von Boden bis Traufe, Dachflächen von Traufe bis First; Boden, Zwischendecke und Giebel bleiben fest.
static func _build_tarp(parent: Node3D, mesh: Mesh, xf: Transform3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	st.set_custom_format(1, SurfaceTool.CUSTOM_RGBA_FLOAT)
	var arr := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nor: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	# Ausdehnung je Ebene (Normale + Abstand): zwei Dreiecke bilden zusammen eine Fläche
	var planes := {}
	for i in range(0, idx.size(), 3):
		var a := v[idx[i]]
		var n := (v[idx[i + 1]] - a).cross(v[idx[i + 2]] - a).normalized()
		n = n if n.dot(nor[idx[i]]) > 0.0 else -n
		var u := Vector3.UP.cross(n).normalized() if absf(n.y) < 0.99 else Vector3.RIGHT
		var w := n.cross(u)
		var key := [n.snapped(Vector3.ONE * 0.01), snappedf(n.dot(a), 0.01)]
		if not planes.has(key):
			planes[key] = {"n": n, "u": u, "w": w, "lo": Vector2.INF, "hi": -Vector2.INF, "tris": []}
		var pl: Dictionary = planes[key]
		pl["tris"].append(i)
		for k in 3:
			var q := Vector2(v[idx[i + k]].dot(pl["u"]), v[idx[i + k]].dot(pl["w"]))
			pl["lo"] = (pl["lo"] as Vector2).min(q)
			pl["hi"] = (pl["hi"] as Vector2).max(q)
	for pl: Dictionary in planes.values():
		var n: Vector3 = pl["n"]
		var u: Vector3 = pl["u"]
		var w: Vector3 = pl["w"]
		var lo: Vector2 = pl["lo"]
		var size: Vector2 = pl["hi"] - lo
		# beweglich: rechteckige Wände und Dachflächen (zwei Dreiecke), nicht waagrecht
		var moves := absf(n.y) < 0.99 and (pl["tris"] as Array).size() == 2
		var post := size.x / maxf(roundf(size.x / TARP_POST), 1.0) if moves else 0.0
		var c1 := xf.basis.orthonormalized() * u
		var kind := 1.0 if n.y > 0.3 else 0.0
		var put := func(p: Vector3) -> void:
			st.set_normal((xf.basis * n).normalized())
			st.set_custom(0, Color(p.dot(u) - lo.x, p.dot(w) - lo.y, post, size.y))
			st.set_custom(1, Color(c1.x, c1.y, c1.z, kind))
			st.add_vertex(xf * p)
		if not moves:
			for i: int in pl["tris"]:
				for k in 3:
					put.call(v[idx[i + k]])
			continue
		var base := v[idx[pl["tris"][0]]]
		var origin := base + u * (lo.x - base.dot(u)) + w * (lo.y - base.dot(w))
		var nx := ceili(size.x / TARP_CELL)
		var ny := ceili(size.y / TARP_CELL)
		for y in ny:
			for x in nx:
				var a := origin + u * (size.x * x / nx) + w * (size.y * y / ny)
				var b := a + u * (size.x / nx)
				var d := a + w * (size.y / ny)
				for p: Vector3 in [a, d, b, b, d, b + d - a]:
					put.call(p)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/tarp.gdshader")
	m.set_shader_parameter("farbe", (mesh.surface_get_material(0) as StandardMaterial3D).albedo_color)
	st.index()
	var mi := MeshInstance3D.new()
	mi.name = "Strand_zelt"
	mi.mesh = st.commit()
	mi.material_override = m
	mi.extra_cull_margin = 0.5
	parent.add_child(mi)


## Fächer in der Palmentextur (512 px, tools/strand/build_palme.py): Blattansatz x, y und Feldbreite
const PALM_FANS := [Vector3(160.0, 182.4, 320.0), Vector3(416.0, 109.4, 192.0), Vector3(416.0, 301.4, 192.0)]

## Alle Palmen als ein Netz; je Eckpunkt stehen Kronenansatz und Lage im Blatt dabei, die Krone bewegt palm.gdshader.
static func _build_palms(parent: Node3D, rows: Array, meshes: Dictionary, suffix: String) -> Array[MeshInstance3D]:
	var pos := PackedVector3Array()
	var nor := PackedVector3Array()
	var uvs := PackedVector2Array()
	var data := PackedFloat32Array()
	var ids := PackedInt32Array()
	var tex: Texture2D
	for it: Dictionary in rows:
		var mesh: Mesh = meshes.get(it["model"] + suffix, meshes.get(it["model"]))
		if mesh == null:
			continue
		var xf := place(it)
		var arr := mesh.surface_get_arrays(0)
		tex = (mesh.surface_get_material(0) as StandardMaterial3D).albedo_texture
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		# Kronenansatz = Mitte des obersten Stammrings (Rinde: Feld links unten in der Textur)
		var high := 0.0
		for i in v.size():
			if uv[i].x < 0.62 and uv[i].y > 0.63:
				high = maxf(high, v[i].y)
		var top := Vector3.ZERO
		var count := 0
		for i in v.size():
			if uv[i].x < 0.62 and uv[i].y > 0.63 and v[i].y > high - 0.02:
				top += v[i]
				count += 1
		top = xf * (top / maxi(count, 1))
		var first := pos.size()
		for i in v.size():
			var px := uv[i] * 512.0
			var rel := -1.0
			if px.y < 319.0 or (px.x > 321.0 and px.y < 383.0):
				var fan: Vector3 = PALM_FANS[0] if px.x < 320.0 else (PALM_FANS[1] if px.y < 192.0 else PALM_FANS[2])
				rel = clampf(px.distance_to(Vector2(fan.x, fan.y)) / (0.52 * fan.z), 0.0, 1.0)
			elif px.x > 321.0 and px.x < 415.0 and px.y > 465.0:
				rel = 0.0                          # Blattstiel
			pos.append(xf * v[i])
			nor.append((xf.basis * n[i]).normalized())
			uvs.append(uv[i])
			data.append_array([top.x, top.y, top.z, rel])
		for i: int in arr[Mesh.ARRAY_INDEX]:
			ids.append(first + i)
	var out: Array[MeshInstance3D] = []
	if pos.is_empty():
		return out
	var all := []
	all.resize(Mesh.ARRAY_MAX)
	all[Mesh.ARRAY_VERTEX] = pos
	all[Mesh.ARRAY_NORMAL] = nor
	all[Mesh.ARRAY_TEX_UV] = uvs
	all[Mesh.ARRAY_CUSTOM0] = data
	all[Mesh.ARRAY_INDEX] = ids
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/palm.gdshader")
	m.set_shader_parameter("bild", tex)
	var mi := MeshInstance3D.new()
	mi.name = "Strand_palme" + suffix
	mi.mesh = am
	mi.material_override = m
	mi.extra_cull_margin = 1.0
	parent.add_child(mi)
	out.append(mi)
	return out


static func _add(groups: Dictionary, mesh: Mesh, xf: Transform3D, masts_only := false) -> void:
	for s in mesh.get_surface_count():
		var mat := mesh.surface_get_material(s) as StandardMaterial3D
		if masts_only and mat.resource_name != "Flagge_Mast":
			continue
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
