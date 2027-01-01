class_name BeachProps
extends RefCounted
## Einzelne Strand-Objekte aus Blender (Holzstühle, Palmen, Plastikstühle, Ufermasten, Mülltonnen, Picknicktische,
## Grillhütte): Modelle DIR/NAME.glb, Standorte DIR/NAME.json (Spielkoordinaten).
## Vorlage ist der Blender-Master (blender/master/strand_master.blend), übernommen mit tools/export_strand.ps1.
## Je Art wird alles zu einem Netz je Material zusammengefasst (kostet beim Fahren nur wenige Zeichenaufrufe);
## Teile mit "far_model" bzw. "MODELL_fern" im glb bekommen in der Ferne ein grobes Netz.

const DIR := "res://assets/buildings/strand/"

## Sichtweiten beim FAHREN (im Strand-Modus gelten sie nicht, siehe set_walk). Gemessen wird bis zur Mitte des gemeinsamen Netzes
## einer Art, nicht bis zum einzelnen Teil: weit verstreute Teile einer Art darum in eigene Netze (wie die Palmen am Zugang).
## near = ab hier das grobe Netz (nur mit fern-Modell), range = ab hier unsichtbar (0 = immer sichtbar),
## tilt = mit dem Hang neigen
const LOUNGER_RANGE := 50.0
const KINDS := {
	"mast": {"near": 60.0},
	"grillhuette": {},                  # Wimpel- und Lichterketten bewegt der Wind (_build_garlands)
	"starthaus_t2": {},
	"schwimmsteg": {},
	"startsteg": {},
	"holzsteg": {},
	"brettstaender": {},
	"palme": {"near": COARSE},          # Krone bewegt der Wind (_build_palms)
	"holzstuhl": {"range": 130.0, "tilt": true},
	"picknicktisch": {"range": 130.0, "tilt": true},
	"plastikstuhl": {"range": 100.0},
	"muelltonne": {"range": 100.0},
	"fahne": {},                        # Tuch und Beachflags bewegt der Wind (_build_flags)
	"zelt": {},                         # Plane bewegt der Wind (_build_tarp)
	"sonnenschirm": {"range": 50.0},   # gilt für Gestell und Hülse (dünner als ein Bildpunkt); Tuch bewegt der Wind (_build_parasol)
	"kreidetafel": {"range": 50.0},
	"zaun": {"near": COARSE, "range": 130.0},     # Seile bewegt der Wind (_build_ropes)
	"flechtzaun": {"range": 130.0},
	"stromkasten": {"range": 130.0},
	"pipiboxen": {"range": 60.0},      # Lichterkette bewegt der Wind (_build_bar)
	"tor": {"range": 60.0},            # Geländetor mit Bannern, Sichtzaun, blaue Fässer
	"zugang": {"range": WAY_RANGE},    # Weg vom blauen Tor zum Strand (build_zugang.py); Planen bewegt der Wind (_build_bar)
	"tischpflanze": {"range": 30.0},   # Topfpflanzen auf den Tischen vor dem Shop (build_tischpflanze.py), nur im Strand-Modus; Halme und Blüten im Wind (_build_bar)
	"lampe": {"range": 160.0},         # Strahler, Leuchten und Fluter; das Licht dazu macht BeachLamps
	"dusche": {"range": 40.0},         # Duschen neben dem Shop; Pflanze im Wind (_build_bar)
	"sup": {},                          # Leih-SUPs am Schwimmsteg, schaukeln einzeln (BeachSups)
	"bojenleine": {},                   # gelbe Leine zum Badebereich, ca. 270 m (_build_buoys)
	"dock_dinge": {"range": 40.0},      # Eimer und lose Handles am Startdock
	"schirm_schwarz": {"range": 50.0},  # gilt für das Gestell; Tuch bewegt der Wind (_build_parasol)
	"stehtisch": {"range": 40.0},
	"tonnentisch": {"range": 50.0},
	"ebike": {"near": COARSE, "range": 45.0},     # E-Bikes am Radständer und vor T1 (build_ebike.py), nur im Strand-Modus (WALK_ONLY)
	"sitzbank": {"range": 40.0},        # links und rechts neben der Shoptür
	"liegestuhl": {"range": LOUNGER_RANGE},     # Tuch bewegt der Wind (_build_lounger)
	"wasserpark": {},                   # aufblasbarer Park auf dem Badesee, nur im Sommer (WaterPark)
	"aussenbar": {},                    # Wimpel, Lichterketten und Pflanzen bewegt der Wind (_build_bar)
}
const GAME_MODELS := ["wakeboard", "helm", "weste", "leihweste", "shop_innen", "feier"]    # stellt Beach._boards_and_helmets hin (Leihwesten: Modell aus dem glb, pendeln einzeln), shop_innen: ShopInside, feier: BeachParty, beide nur im Strand-Modus
const COARSE := 0.01               # near: beim Fahren immer das grobe Netz, das feine nur im Strand-Modus
const NEAR_FILES := ["zaun"]       # feine Netze in ART_nah.glb: erst beim Betreten des Strands gebaut (build_near), im Browser im Strand-Paket (tools/glb_teilen.py)
const WALK_ONLY := ["ebike", "zugang", "tischpflanze"]       # gibt es nur im Strand-Modus (Nutzervorgabe), auch erst dort geladen und gebaut
const TILT_MAX := 0.2              # höchstens so stark neigen (rad)
const FAR := "fern"                # Meta: grobes Netz, keine Kollision im Strand-Modus
const NO_COLLIDE := "ohne_kollision"
const COLLIDE := "kollision"       # Meta: grobes Netz, das trotzdem für die Kollision im Strand-Modus zählt
const ROPE_MAT := "Absperrung_Seil"
const TRUNK_R := 0.16
const BANNER := preload("res://shaders/banner.gdshader")
const PARASOL := preload("res://shaders/parasol.gdshader")
const BULB := preload("res://shaders/birne.gdshader")
const ROPE := preload("res://shaders/seil.gdshader")
const LOUNGER := preload("res://shaders/liege.gdshader")
const SUP_ROPE := preload("res://shaders/sup_leine.gdshader")

## Palmenstämme (Fußpunkt) für die Kollision im Strand-Modus: gegen die Wedel soll man nicht laufen.
static var trunks: Array[Vector3] = []
static var _plain := {}                    # Teile ohne Textur, Farbe je Eckpunkt: matt (true) bzw. glatt (false)


static func build(parent: Node3D) -> void:
	trunks.clear()
	var flags := not _exporting()          # für Blender bleiben die Fahnen feste Netze
	for kind in _kinds():
		if not kind in WALK_ONLY:
			_build_kind(parent, kind, flags)
			await SoftStart.atem()
	if not flags:                         # Blender-Referenz: alles auf einmal
		await build_near(parent)


static func _build_kind(parent: Node3D, kind: String, flags: bool) -> void:
	if kind == WaterPark.KIND and flags:   # baut sich selbst zu einem Netz zusammen
		parent.add_child(WaterPark.new())
		return
	if kind == "schwimmsteg" and not FloatDock.docks.is_empty():      # schaukeln einzeln, schon gebaut (FloatDock)
		return
	var opt: Dictionary = KINDS.get(kind, {"range": 130.0})
	var meshes := load_meshes(kind)
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + kind + ".json"))
	if meshes.is_empty() or not data is Dictionary:
		push_error("Strand-Objekt fehlt: " + kind)
		return
	if kind == "sup" and flags:
		_build_sups(parent, data["items"], meshes)
		return
	if kind == "bojenleine" and flags:
		_build_buoys(parent, data["items"], meshes)
		return
	var near := {}                     # Material -> SurfaceTool
	var far := {}
	var way := {}                      # Lampen am Zugang: nur im Strand-Modus
	var afloat := {}                   # Startdock -> Material -> SurfaceTool: was darauf steht, schaukelt mit
	for it: Dictionary in data["items"]:
		var model: String = it["model"]
		if model == "mast_rolle":
			continue                   # dreht sich: baut CableSystem
		var rough: Mesh = meshes.get(model + "_fern", meshes.get(model))
		if rough == null:
			push_error("Strand-Modell fehlt: " + model)
			continue
		var xf := place(it, opt.get("tilt", false))
		if model == "grillhuette" and flags:
			_add(near, _build_garlands(parent, meshes[model], xf), xf)
			continue
		if _base(model) in ["aussenbar", "pipiboxen", "gelaendetor", "tor_blau", "werbung_sandbox", "werbung_liquid", "dusche"] and flags or kind == "tischpflanze" and flags:
			_add(near, _build_bar(parent, meshes[model], xf, model), xf)
			continue
		if model == "partyzelt" and flags:
			_add(near, _build_tarp(parent, meshes[model], xf), xf)
			continue
		if _base(model) in ["sonnenschirm", "schirm_schwarz"] and flags:
			_add(near, _build_parasol(parent, meshes[model], xf), xf)
			continue
		if model == "liegestuhl" and flags:
			var under := FloatDock.of(xf.origin)      # der auf dem Holzsteg schaukelt mit
			if under and not afloat.has(under):
				afloat[under] = {}
			_add(afloat[under] if under else near, _build_lounger(under if under else parent, meshes[model], xf), xf)
			continue
		if kind == "holzsteg" and not FloatDock.docks.is_empty():      # schaukelt, der Steg selbst ist schon gebaut (FloatDock)
			if model == "trittbrett":
				_build_plank(meshes[model], xf)
			continue
		var dock := FloatDock.of(xf.origin + Vector3.UP * (Lake.DOCK_Y if kind == "startsteg" else 0.0)) if not opt.has("near") else null
		if dock:
			if not afloat.has(dock):
				afloat[dock] = {}
			_add(afloat[dock], meshes[model], xf)
			continue
		if kind == "lampe" and flags and at_way(it):
			_add(way, meshes[model], xf)
			continue
		if not kind in NEAR_FILES:
			_add(near, meshes[model], xf, flags and kind == "fahne")
		_add(far, rough, xf)
		if kind == "palme":
			trunks.append(xf.origin)
	var switch_at: float = opt.get("near", 0.0)
	var sway := kind == "palme" and flags
	var rows: Array = data["items"]
	if sway:                           # die Palmen am Zugang stehen 60 m weiter: eigenes Netz, nur im Strand-Modus
		for mi in _build_palms(walk_node(parent), rows.filter(at_way), meshes, ""):
			mi.name = "Strand_palme_zugang"
			mi.visibility_range_end = WAY_RANGE
			mi.set_meta(NO_COLLIDE, true)
		rows = rows.filter(func(it: Dictionary) -> bool: return not at_way(it))
	for mi in _build_palms(parent, rows, meshes, "") if sway else _commit(parent, near, kind):
		mi.visibility_range_end = switch_at if switch_at > 0.0 else float(opt.get("range", 0.0))
		if kind == "palme":
			mi.set_meta(NO_COLLIDE, true)
	if kind == "fahne" and flags:
		_build_flags(parent, data["items"], meshes)
	if switch_at > 0.0:
		for mi in _build_palms(parent, rows, meshes, "_fern") if sway else _commit(parent, far, kind + "_fern"):
			mi.visibility_range_begin = switch_at
			mi.visibility_range_end = float(opt.get("range", 0.0))
			mi.set_meta(FAR, true)
			if kind == "zaun" and (mi.material_override as Material).resource_name == ROPE_MAT:
				mi.set_meta(COLLIDE, true)       # gegen die feinen Seile (161000 Dreiecke) rechnet die Kollision nicht
	if not way.is_empty():
		_commit(walk_node(parent), way, kind + "_zugang")
	for dock: FloatDock in afloat:
		for mi in _commit(dock, afloat[dock], kind, false):
			mi.visibility_range_end = float(opt.get("range", 0.0))


## Trittbrett zwischen Holzsteg und T2-Startdock: jedes Ende geht mit dem mit, worauf es liegt.
static func _build_plank(mesh: Mesh, xf: Transform3D) -> void:
	var dock := FloatDock.docks[0]
	var groups := {}
	_add(groups, mesh, xf)
	_commit(dock.add_plank(xf * Vector3(-0.94, Lake.DOCK_Y, 0.0), xf * Vector3(0.94, Lake.DOCK_Y, 0.0)), groups, "trittbrett", false)


## Steht am Zugang (Weg vom blauen Tor)? Den gibt es nur im Strand-Modus.
static func at_way(it: Dictionary) -> bool:
	return BeachWalk.WAY.has_point(Vector2(it["x"], it["z"]))


## Knoten für alles, was es nur im Strand-Modus gibt (sichtbar schaltet set_walk).
const WALK_NODE := "NurZuFuss"

static func walk_node(beach: Node3D) -> Node3D:
	if beach.has_node(WALK_NODE):
		return beach.get_node(WALK_NODE)
	var n := Node3D.new()
	n.name = WALK_NODE
	n.visible = _exporting()
	beach.add_child(n)
	return n


const NEAR_BUILT := "nah_gebaut"

## Was es nur zu Fuß gibt: feine Seile und Pfosten aus zaun_nah.glb, der Zugang und die E-Bikes. Beim Betreten des Strands gebaut, danach bleibt es
## (beim Fahren unsichtbar). Die Seile nehmen die Materialien vom groben Netz (gleicher Name), so gelten Relief und Farben für beide.
static func build_near(beach: Node3D) -> void:      # mit await rufen (SoftStart)
	if beach.has_meta(NEAR_BUILT):
		return
	beach.set_meta(NEAR_BUILT, true)
	for kind: String in NEAR_FILES:
		await SoftStart.atem()
		var fine := load_meshes(kind + "_nah")
		if fine.is_empty():
			push_error("Strand-Objekt fehlt: " + kind + "_nah")
			continue
		var coarse := load_meshes(kind)
		var mats := {}
		for m: Mesh in coarse.values():
			for s in m.get_surface_count():
				mats[m.surface_get_material(s).resource_name] = m.surface_get_material(s)
		var groups := {}
		for it: Dictionary in items(kind):
			var mesh: Mesh = fine.get(it["model"], coarse.get(it["model"]))
			if mesh == null:
				continue
			for s in mesh.get_surface_count():
				mesh.surface_set_material(s, mats[mesh.surface_get_material(s).resource_name])
			_add(groups, mesh, place(it, KINDS[kind].get("tilt", false)))
		for mi in _commit(beach, groups, kind):
			mi.visibility_range_end = KINDS[kind]["near"]
			if not _exporting():
				_build_ropes(mi)
	await SoftStart.atem()
	_build_kind(walk_node(beach), "zugang", not _exporting())
	_build_kind(walk_node(beach), "tischpflanze", not _exporting())
	await SoftStart.atem()
	_build_bikes(beach)


## E-Bikes: eigener Knoten, wer wann da ist, regelt BeachGuests (show_bikes). Zu sehen ist das feine Netz, gegen das grobe rechnet
## die Kollision.
static func _build_bikes(beach: Node3D) -> void:
	var into := Node3D.new()
	into.name = BIKES
	into.visible = _exporting()
	beach.add_child(into)
	var meshes := load_meshes("ebike")
	var near := {}
	var far := {}
	for it: Dictionary in items("ebike"):
		if not meshes.has(it["model"]):
			push_error("Strand-Modell fehlt: " + it["model"])
			continue
		_add(near, meshes[it["model"]], place(it))
		_add(far, meshes.get(it["model"] + "_fern_001", meshes[it["model"]]), place(it))     # so heißt es im glb (Blender: …_fern.001)
	for mi in _commit(into, near, "ebike"):
		mi.set_meta(NO_COLLIDE, true)
		mi.visibility_range_end = COARSE
	for mi in _commit(into, far, "ebike_fern"):
		mi.visibility_range_begin = COARSE
		mi.set_meta(FAR, true)
		mi.set_meta(COLLIDE, true)


## Zeilen (Modell, x, z, rot …) einer Art, z. B. für Hindernisse auf dem Wasser.
const BIKES := "Ebikes"


## E-Bikes samt Kollision zeigen. Nur im Strand-Modus (BeachGuests: bei Regen, Gewitter, Schnee, nachts und Early Bird keine), beim Fahren nie.
static func show_bikes(beach: Node3D, on: bool) -> void:
	if not beach.has_node(BIKES):
		return
	(beach.get_node(BIKES) as Node3D).visible = on
	for col in beach.get_tree().get_nodes_in_group(BIKES):
		(col as CollisionShape3D).set_deferred("disabled", not on)


static func items(kind: String) -> Array:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + kind + ".json"))
	return data["items"] if data is Dictionary else []


## Modellname ohne die Zählnummer aus Blender: ein im Master umgebautes Modell heißt dort z. B. "tor_blau_001".
static func _base(model: String) -> String:
	return model.left(-4) if model.length() > 4 and model[-4] == "_" and model.right(3).is_valid_int() else model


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
		Wood.dress(mi.mesh)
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
		if (mesh.surface_get_material(s) as StandardMaterial3D).emission_enabled:
			var ball := _round(v, n, l[1])
			n = ball[0]
			l[1] = ball[1]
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
		if src.emission_enabled:
			m.shader = BULB
			m.set_shader_parameter("leuchten", src.emission * src.emission_energy_multiplier)
			Weather.lamp(m)
		else:
			m.shader = preload("res://shaders/garland.gdshader")
			m.set_shader_parameter("mit_bild", src.albedo_texture != null)
			if src.albedo_texture:
				m.set_shader_parameter("bild", src.albedo_texture)
			m.set_shader_parameter("farbe", src.albedo_color)
			m.set_shader_parameter("rau", src.roughness)
		var mi := MeshInstance3D.new()
		mi.name = "Strand_ketten"
		mi.mesh = (tools[s] as SurfaceTool).commit()
		mi.material_override = m
		if src.emission_enabled:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 0.5
		mi.set_meta(NO_COLLIDE, true)
		parent.add_child(mi)
	return rest


## Birnen rund machen: Normalen von der Mitte jeder Birne nach außen (birne.gdshader rechnet Rand und Glühfaden daraus), Dreiecke mit der
## Vorderseite nach außen (die der Feier zeigen nach innen). Ändert n, zurück kommen die Eckpunkt-Nummern.
static func _round(v: PackedVector3Array, n: PackedVector3Array, idx: PackedInt32Array) -> Array:
	var out := PackedInt32Array()
	for part: PackedInt32Array in _parts(v, idx):
		var box := AABB(v[part[0]], Vector3.ZERO)
		for i in part:
			box = box.expand(v[i])
		var mid := box.get_center()
		for i in part:
			n[i] = (v[i] - mid).normalized()
		for t in range(0, part.size(), 3):
			var a := v[part[t]]
			var b := v[part[t + 1]]
			var c := v[part[t + 2]]
			if (c - a).cross(b - a).dot((a + b + c) / 3.0 - mid) < 0.0:      # Godot: Vorderseite im Uhrzeigersinn
				var k := part[t + 1]
				part[t + 1] = part[t + 2]
				part[t + 2] = k
		out.append_array(part)
	return [n, out]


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


const BAR_RANGE := 130.0           # m: bis hier sieht man Ketten und Pflanzen der Außenbar
const WAY_RANGE := 50.0            # m: Zugang; vom Wasser aus verdecken ihn die Bäume, beim Fahren kostet er so nichts

## Außenbar (tools/strand/build_aussenbar.py): Materialien "Kette_…" (Schnur und Wimpel, Birnen) schwingen mit garland.gdshader,
## "Halme" (Kräuter, Schilfbündel) biegt bar_plant.gdshader. Die zweite UV-Ebene aus Blender sagt, welche Kette und wo auf ihr
## (0..1) bzw. wie biegsam. Zurück kommt das Netz der festen Bar. Gilt auch für die Pipi-Boxen
## (Lichterkette, Papier, Blume) und die Banner am Tor.
static func _build_bar(parent: Node3D, mesh: Mesh, xf: Transform3D, model: String) -> Mesh:
	var rest := ArrayMesh.new()
	var ends := {}                         # Kette -> [Anfang, Ende]
	for s in mesh.get_surface_count():
		if not mesh.surface_get_material(s).resource_name.begins_with("Kette_Schnur"):
			continue
		var arr := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var pos: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
		for i in v.size():
			var k := roundi(pos[i].x)
			var t := 1.0 - pos[i].y
			if not ends.has(k):
				ends[k] = [Vector3.ZERO, Vector3.ZERO]
			if t < 0.001:
				ends[k][0] = v[i]
			elif t > 0.999:
				ends[k][1] = v[i]
	var tools := {}                        # "kette" / "licht" / "halme" -> SurfaceTool
	var tex: Texture2D
	var glow := Color.BLACK
	for s in mesh.get_surface_count():
		var mat := mesh.surface_get_material(s) as StandardMaterial3D
		var arr := mesh.surface_get_arrays(s)
		var plant := mat.resource_name.begins_with("Halme")
		if mat.resource_name.begins_with("Stoff_"):
			_add_banner(parent, arr, mat, xf, model)
			continue
		if not plant and not mat.resource_name.begins_with("Kette_"):
			rest.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			rest.surface_set_material(rest.get_surface_count() - 1, mat)
			continue
		var key := "halme" if plant else ("licht" if mat.emission_enabled else "kette")
		if mat.emission_enabled:
			glow = mat.emission * mat.emission_energy_multiplier
		else:
			tex = mat.albedo_texture
		if not tools.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
			st.set_custom_format(1, SurfaceTool.CUSTOM_RGBA_FLOAT)
			tools[key] = st
		var tool: SurfaceTool = tools[key]
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var pos: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		if key == "licht":
			var ball := _round(v, n, idx)
			n = ball[0]
			idx = ball[1]
		var pennant := mat.resource_name == "Kette_Wimpel"
		for j in idx.size():
			var i := idx[j]
			tool.set_normal((xf.basis * n[i]).normalized())
			tool.set_uv(uv[i] if uv.size() > i else Vector2.ZERO)
			if plant:
				tool.set_custom(0, Color(1.0 - pos[i].y, 0.0, 0.0, 0.0))
				tool.set_custom(1, Color(0.0, 0.0, 0.0, 0.0))
			else:
				var e: Array = ends[roundi(pos[i].x)]
				var w := xf * (e[0] as Vector3).lerp(e[1], 1.0 - pos[i].y)
				var ax := (xf.basis * ((e[1] as Vector3) - (e[0] as Vector3))).normalized()
				var down := 0.0
				if pennant:                    # Oberkante des Dreiecks − Punkt
					var f := j - j % 3
					down = maxf(v[idx[f]].y, maxf(v[idx[f + 1]].y, v[idx[f + 2]].y)) - v[i].y
				tool.set_custom(0, Color(w.x, w.y, w.z, down if down > 0.1 else 0.0))
				tool.set_custom(1, Color(ax.x, ax.y, ax.z, 0.0))
			tool.add_vertex(xf * v[i])
	for key: String in tools:
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/bar_plant.gdshader") if key == "halme" else (BULB if key == "licht" else preload("res://shaders/garland.gdshader"))
		if key == "licht":
			m.set_shader_parameter("leuchten", glow)
			Weather.lamp(m)
		else:
			m.set_shader_parameter("mit_bild", true)
			m.set_shader_parameter("bild", tex)
		var tool: SurfaceTool = tools[key]
		tool.index()
		var mi := MeshInstance3D.new()
		mi.name = "Strand_%s_%s" % [model, key]
		mi.mesh = tool.commit()
		mi.material_override = m
		mi.extra_cull_margin = 0.5
		if key == "licht":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = BAR_RANGE if model in ["aussenbar", "pipiboxen", "gelaendetor"] else WAY_RANGE
		mi.set_meta(NO_COLLIDE, true)
		parent.add_child(mi)
	return rest


## Textilbanner (tools/strand/build_torbanner.py): Falten im Netz, der Wind bewegt es zwischen den Ösen (banner.gdshader),
## das Gewebe kommt im Strand-Modus dazu (_raise).
static func _add_banner(parent: Node3D, arr: Array, mat: StandardMaterial3D, xf: Transform3D, model: String) -> void:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var free: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
	var out := Vector3.ZERO
	for i in n.size():
		out += xf.basis * n[i]
	out = Vector3(out.x, 0.0, out.z).normalized()
	var along := Vector3.UP.cross(out).normalized()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	for i: int in arr[Mesh.ARRAY_INDEX]:
		var w := xf * v[i]
		st.set_normal((xf.basis * n[i]).normalized())
		st.set_uv(uv[i])
		st.set_custom(0, Color(1.0 - free[i].y, (w - xf.origin).dot(along), w.y - xf.origin.y, 0.0))
		st.add_vertex(w)
	st.index()
	var m := ShaderMaterial.new()
	m.shader = BANNER
	m.set_shader_parameter("bild", mat.albedo_texture)
	m.set_shader_parameter("aussen", out)
	var mi := MeshInstance3D.new()
	mi.name = "Strand_%s_banner" % model
	mi.mesh = st.commit()
	mi.material_override = m
	mi.extra_cull_margin = 0.3
	mi.visibility_range_end = WAY_RANGE
	mi.set_meta(NO_COLLIDE, true)
	parent.add_child(mi)


const PRINT_HEM := 0.25            # m: Höhe des Volants am schwarzen Schirm (tools/strand/build_schirm_schwarz.py)
const TARP_FIELD := 2.0            # m: Abstand der Pfosten und Sparren (BAHN in tools/strand/build_partyzelt.py)
const TARP_WALL := 2.2             # m: Traufhöhe
const TARP_ROOF := Vector2(1.2, 3.0)   # m: Höhe und Tiefe einer Dachhälfte

## Partyzelt: alles aus Plane (Materialien "Plane_…") als zwei Netze (Plane, durchsichtige Fenster), zwischen den Pfosten bewegt sie
## tarp.gdshaderinc. Lage auf der Fläche in Metern = zweite UV-Ebene aus Blender. Zurück kommt das feste Gestänge.
static func _build_tarp(parent: Node3D, mesh: Mesh, xf: Transform3D) -> Mesh:
	var rest := ArrayMesh.new()
	var tools := {}                        # Fenster? -> SurfaceTool
	var tex: Texture2D
	for s in mesh.get_surface_count():
		var mat := mesh.surface_get_material(s) as StandardMaterial3D
		var arr := mesh.surface_get_arrays(s)
		if not mat.resource_name.begins_with("Plane_"):
			rest.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			rest.surface_set_material(rest.get_surface_count() - 1, mat)
			continue
		tex = mat.albedo_texture
		var window := mat.resource_name.begins_with("Plane_Fenster")
		var roof := mat.resource_name.begins_with("Plane_Dach")
		var kind := 1.0 if roof else (2.0 if mat.resource_name.begins_with("Plane_Volant") else 0.0)
		if not tools.has(window):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
			st.set_custom_format(1, SurfaceTool.CUSTOM_RGBA_FLOAT)
			tools[window] = st
		var tool: SurfaceTool = tools[window]
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var pos: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
		for i: int in arr[Mesh.ARRAY_INDEX]:
			# ebene Normale der Zeltseite: Fenster und Plane müssen am Rand genau gleich ausweichen
			var flat := Vector3(0.0, 0.0, signf(n[i].z)) if roof or absf(n[i].z) > absf(n[i].x) else Vector3(signf(n[i].x), 0.0, 0.0)
			var along := (xf.basis * Vector3.UP.cross(flat)).normalized()
			tool.set_normal((xf.basis * n[i]).normalized())
			tool.set_uv(uv[i])
			tool.set_custom(0, Color(pos[i].x, 1.0 - pos[i].y, TARP_FIELD, TARP_ROOF.length() if roof else TARP_WALL))
			tool.set_custom(1, Color(along.x, along.y, along.z, kind))
			tool.add_vertex(xf * v[i])
	for window: bool in tools:
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/tarp_window.gdshader") if window else preload("res://shaders/tarp.gdshader")
		m.set_shader_parameter("bild", tex)
		m.set_shader_parameter("dach", TARP_ROOF.normalized())
		var tool: SurfaceTool = tools[window]
		tool.index()
		var mi := MeshInstance3D.new()
		mi.name = "Strand_zelt_fenster" if window else "Strand_zelt"
		mi.mesh = tool.commit()
		mi.material_override = m
		mi.extra_cull_margin = 0.5
		if window:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF     # Licht fällt durch die Folie
		parent.add_child(mi)
	return rest


## Sonnenschirme vor dem Shop: das Tuch (Material "Plane_…", bedruckt "Stoff_…") als eigenes Netz, zwischen den Streben bewegt es parasol.gdshader.
## Zurück kommt das feste Gestell mit Bodenhülse.
static func _build_parasol(parent: Node3D, mesh: Mesh, xf: Transform3D) -> Mesh:
	var rest := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var mat := mesh.surface_get_material(s) as StandardMaterial3D
		var arr := mesh.surface_get_arrays(s)
		var printed := mat.resource_name.begins_with("Stoff_")
		if not printed and not mat.resource_name.begins_with("Plane_"):
			rest.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			rest.surface_set_material(rest.get_surface_count() - 1, mat)
			continue
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var wide := 0.0                    # halbe Breite (Ecken)
		var top_y := -INF
		var rim_y := INF
		for p in v:
			wide = maxf(wide, minf(absf(p.x), absf(p.z)))
			top_y = maxf(top_y, p.y)
			rim_y = minf(rim_y, p.y)
		var hem_y := rim_y + (PRINT_HEM if printed else 0.0)     # Traufe
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
		tool.set_custom_format(1, SurfaceTool.CUSTOM_RGBA_FLOAT)
		for j in range(0, idx.size(), 3):
			# Schirmseite aus der Mitte des Dreiecks: an den Graten gehört jeder Punkt zu seiner Seite
			var c := (v[idx[j]] + v[idx[j + 1]] + v[idx[j + 2]]) / 3.0
			var side := Vector3(signf(c.x), 0.0, 0.0) if absf(c.x) > absf(c.z) else Vector3(0.0, 0.0, signf(c.z))
			var out := (xf.basis * side).normalized()
			# Saum: senkrechte Fläche, nur die Unterkante hängt frei
			var hem := absf((v[idx[j + 1]] - v[idx[j]]).cross(v[idx[j + 2]] - v[idx[j]]).normalized().y) < 0.2
			var top := maxf(v[idx[j]].y, maxf(v[idx[j + 1]].y, v[idx[j + 2]].y))
			for k in 3:
				var i := idx[j + k]
				var hang := top - v[i].y if hem and top - v[i].y > 0.03 else 0.0
				if printed:                      # hoher Volant: halber Ausschlag, an den Ecken stoßen zwei zusammen und bleiben fest
					hang = clampf(hem_y - v[i].y, 0.0, 0.3) * 0.5 if hem else 0.0
					hang *= smoothstep(0.0, 0.5, wide - minf(absf(v[i].x), absf(v[i].z)))
				tool.set_normal((xf.basis * n[i]).normalized())
				tool.set_uv(uv[i] if uv.size() > i else Vector2.ZERO)
				tool.set_custom(0, Color(v[i].x, v[i].z, wide, hang))
				tool.set_custom(1, Color(out.x, out.y, out.z, 0.0))
				tool.add_vertex(xf * v[i])
		tool.index()
		var m := ShaderMaterial.new()
		m.shader = PARASOL
		m.set_shader_parameter("farbe", mat.albedo_color)
		m.set_shader_parameter("neigung", Vector2(top_y - hem_y, wide).normalized())
		if printed:
			m.set_shader_parameter("mit_bild", true)
			m.set_shader_parameter("bild", mat.albedo_texture)
		var mi := MeshInstance3D.new()
		mi.name = "Strand_schirm_schwarz_tuch" if printed else "Strand_sonnenschirm_tuch"
		mi.mesh = tool.commit()
		mi.material_override = m
		mi.extra_cull_margin = 0.3
		mi.set_meta(NO_COLLIDE, true)
		parent.add_child(mi)
	return rest


static var _lounger: ArrayMesh          # Tuch, ein Netz für alle Liegen

## Liegestuhl (tools/strand/build_liegestuhl.py): das Tuch (Material "Stoff_Liege") als eigenes Netz, der Wind bewegt es zwischen den
## Stangen (liege.gdshader). Zurück kommt das feste Gestell. In Ruhelage zählt das Tuch auch für die Kollision.
static func _build_lounger(parent: Node3D, mesh: Mesh, xf: Transform3D) -> Mesh:
	var rest := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var mat := mesh.surface_get_material(s) as StandardMaterial3D
		var arr := mesh.surface_get_arrays(s)
		if not mat.resource_name.begins_with("Stoff_"):
			rest.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			rest.surface_set_material(rest.get_surface_count() - 1, mat)
			continue
		if _lounger == null:
			var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var free: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			tool.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
			for i: int in arr[Mesh.ARRAY_INDEX]:
				var up := n[i] if n[i].y > 0.0 else -n[i]
				tool.set_normal(n[i])
				tool.set_uv(arr[Mesh.ARRAY_TEX_UV][i])
				tool.set_custom(0, Color(up.x, up.y, up.z, 1.0 - free[i].y))
				tool.add_vertex(arr[Mesh.ARRAY_VERTEX][i])
			tool.index()
			tool.generate_tangents()
			var m := ShaderMaterial.new()
			m.shader = LOUNGER
			m.set_shader_parameter("bild", mat.albedo_texture)
			tool.set_material(m)
			_lounger = tool.commit()
		var mi := MeshInstance3D.new()
		mi.name = "Strand_liegestuhl_tuch"
		mi.mesh = _lounger
		mi.transform = xf
		mi.extra_cull_margin = 0.1
		mi.visibility_range_end = LOUNGER_RANGE
		parent.add_child(mi)
	return rest


## Seil-Absperrung (tools/strand/absperrung.py): das feine Seilnetz pendelt mit seil.gdshader; beim Fahren sieht man nur das grobe, das still hängt.
static func _build_ropes(mi: MeshInstance3D) -> void:
	var src := mi.material_override as StandardMaterial3D
	if src == null or src.resource_name != ROPE_MAT:
		return
	var m := ShaderMaterial.new()
	m.shader = ROPE
	m.set_shader_parameter("bild", src.albedo_texture)
	mi.material_override = m
	mi.extra_cull_margin = 0.5
	mi.set_meta(NO_COLLIDE, true)


static func _build_sups(parent: Node3D, rows: Array, meshes: Dictionary) -> void:
	var sups := BeachSups.new()
	sups.name = "Strand_sups"
	parent.add_child(sups)
	for line: bool in [false, true]:       # erst die Bretter, dann die Festmacher dazu
		for it: Dictionary in rows:
			if (_base(it["model"]) == "sup_leine") == line:
				if line:
					sups.add_line(meshes[it["model"]], place(it))
				else:
					sups.add(meshes[it["model"]], place(it))


## Gelbe Bojenleine zum Badebereich: von überall zu sehen (Signalfarbe, leuchtet nachts), jede Boje schaukelt einzeln (BuoyLine).
static func _build_buoys(parent: Node3D, rows: Array, meshes: Dictionary) -> void:
	var mats := {}
	for s in (meshes[rows[0]["model"]] as Mesh).get_surface_count():
		var m := (meshes[rows[0]["model"]] as Mesh).surface_get_material(s)
		mats[m.resource_name] = m.duplicate()
	Weather.glow_at_night(mats["Boje_Gelb"])
	rows = rows.duplicate()                # der Reihe nach vom Ufer weg, damit die Ketten passen
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["z"]) > float(b["z"]))
	var tubes := BuoyLine.split(rows, meshes, "Boje_Gelb")
	var line := BuoyLine.new()
	line.name = "Strand_bojenleine"
	line.setup(tubes[0], tubes[1], mats["Boje_Gelb"], BuoyLine.split(rows, meshes, "Boje_Kette")[1], mats["Boje_Kette"])
	parent.add_child(line)


## Fächer in der Palmentextur (512 px, tools/strand/build_palme.py): Blattansatz x, y und Feldbreite
const PALM_FANS := [Vector3(160.0, 182.4, 320.0), Vector3(416.0, 109.4, 192.0), Vector3(416.0, 301.4, 192.0)]

## Alle Palmen als ein Netz; je Eckpunkt stehen Kronenansatz und Lage im Blatt dabei, die Krone bewegt palm.gdshader.
static func _build_palms(parent: Node3D, rows: Array, meshes: Dictionary, suffix: String) -> Array[MeshInstance3D]:
	var pos := PackedVector3Array()
	var nor := PackedVector3Array()
	var uvs := PackedVector2Array()
	var tan := PackedFloat32Array()        # nur für das Relief des Stamms (set_relief)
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
		var ta: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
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
			var t := (xf.basis * Vector3(ta[i * 4], ta[i * 4 + 1], ta[i * 4 + 2])).normalized()
			tan.append_array([t.x, t.y, t.z, ta[i * 4 + 3]])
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
	all[Mesh.ARRAY_TANGENT] = tan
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
		if mat.albedo_texture == null and not mat.emission_enabled and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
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


static func _commit(parent: Node3D, groups: Dictionary, label: String, lamp_shadow := true) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for mat: StandardMaterial3D in groups:
		var mi := MeshInstance3D.new()
		mi.name = "Strand_" + label
		mi.mesh = (groups[mat] as SurfaceTool).commit()
		mi.material_override = mat
		if lamp_shadow and not label.begins_with("lampe") and mat.resource_name != ROPE_MAT:
			mi.layers |= BeachLamps.CASTER       # Schatten im Lampenlicht, auch für später Gebautes (vor dem Einhängen: siehe ShopInside.set_layers)
		parent.add_child(mi, label.begins_with("lampe"))      # lesbare Namen: BeachLamps sucht Strand_lampe*, sonst heißt nur das erste Netz so
		out.append(mi)
	return out


# ---------------------------------------------------------------- Sichtweiten im Strand-Modus

const WALK_DECO := 2.5             # Leihbretter, Bindungen, Helme, Westen: so viel weiter sichtbar als beim Fahren
static var _ride := {}             # Netz -> [ab, bis]: Sichtweiten beim Fahren

## Zu Fuß ist man mitten drin: alle Strand-Objekte immer sichtbar und fein, nur Bretter und Helme (viele Zeichenaufrufe) mit Grenze.
## Beim Fahren gelten wieder die engen Werte aus KINDS, BAR_RANGE, WAY_RANGE und Beach.BOARD_RANGE/BOOT_RANGE.
static func set_walk(beach: Node, on: bool) -> void:
	walk_node(beach).visible = on
	for mi: Variant in _ride:
		if is_instance_valid(mi):
			mi.visibility_range_begin = _ride[mi][0]
			mi.visibility_range_end = _ride[mi][1]
			if mi.has_meta(FAR):
				mi.visible = true
	if not _ride.is_empty():
		print("SICHTWEITE Fahren: %d Netze zurück" % _ride.size())
	_ride.clear()
	if not on:
		return
	for mi: MeshInstance3D in beach.find_children("*", "MeshInstance3D", true, false):
		if mi.visibility_range_end <= 0.0 and not mi.has_meta(FAR):
			continue
		_ride[mi] = [mi.visibility_range_begin, mi.visibility_range_end]
		if mi.has_meta(FAR):
			mi.visible = false
		else:
			mi.visibility_range_end = 0.0 if mi.get_parent() == beach or mi.get_parent().name in [BIKES, WALK_NODE] else mi.visibility_range_end * WALK_DECO
	print("SICHTWEITE Strand: %d Netze" % _ride.size())


# ---------------------------------------------------------------- Relief (nur Strand-Modus)

const RELIEF := "res://assets/buildings/relief/"     # aus tools/strand/build_relief.py, NAME = Dateiname des Farbbilds
const CONCRETE := "Ufer_Beton"                       # Röhren und Steine: Poren nach der Lage in der Welt
const CONCRETE_TILE := 1.0                           # m
const ZINC := "mast_mast_textur"                     # Masten: Zinkblumen aus der Nähe (tools/strand/build_zink.py) ...
const ZINC_TILE := 0.5                               # ... m je Kachel (KACHEL dort)
static var ZINC_METAL := 0.3                         # Metallglanz der verzinkten Teile

const BOARD_DEPTH := 1.34                            # Heightmap der Shop-Wand: Prozent der Kachel (2,16 m), also 2,9 cm
const DEPTHS := {"mast_ankerblock_beton": 0.6}       # andere Bilder mit Heightmap: Löcher und Risse im Beton, ca. 1,5 cm
const AO_LIGHT := 0.6                                # so stark wirkt der Umgebungsschatten (NAME_ao.jpg) auch in der Sonne

const DECKING := "strand_gebaeude_shop_riffel"         # Riffeldielen: die Kopien in den Strand-Modellen nutzen dasselbe Relief
static var _raised := {}                             # Material -> [Rauheit, Texturfilter, Metall] ohne Relief


## Maserung, Fugen und Poren auf Holz, Beton, Masten und Palmenstämmen, die auf das Licht reagieren. Nur aus der Nähe zu sehen,
## darum nur im Strand-Modus und nur am Desktop: beim Fahren sind die Materialien wie immer, im Web-Paket fehlen die Bilder.
## Zum Vergleich ohne: --ohne-relief
static var RELIEF_ON := true            # Relief auf Holz, Beton und Palmenstämmen (Strand-Modus)


## F4-Panel: Schalter gleich anwenden.
static func debug_changed() -> void:
	(Engine.get_main_loop() as SceneTree).call_group("strand_modus", "refresh_relief")


static func set_relief(beach: Node, on: bool) -> void:
	for m: Material in _raised:
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("relief_an", false)
			(m as ShaderMaterial).set_shader_parameter("relief", null)
			(m as ShaderMaterial).set_shader_parameter("rau", null)
			continue
		var sm := m as StandardMaterial3D
		sm.normal_enabled = false
		sm.normal_texture = null
		sm.roughness_texture = null
		sm.roughness = _raised[m][0]
		sm.texture_filter = _raised[m][1]
		sm.heightmap_enabled = false
		sm.heightmap_texture = null
		sm.ao_enabled = false
		sm.ao_texture = null
		sm.detail_enabled = false
		sm.detail_albedo = null
		sm.detail_normal = null
		sm.detail_mask = null
		sm.metallic = _raised[m][2]
		sm.metallic_texture = null
		sm.uv2_triplanar = false
		sm.uv2_world_triplanar = false
	_raised.clear()
	beach.get_tree().call_group(WaterPark.KIND, "set_relief", false)
	if not on or OS.has_feature("web") or RenderingServer.get_current_rendering_method() == "gl_compatibility" \
			or "--ohne-relief" in OS.get_cmdline_user_args():
		return
	for mi: MeshInstance3D in beach.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.has_meta(FAR):
			continue
		for s in mi.mesh.get_surface_count():
			_raise(mi.get_active_material(s))
	beach.get_tree().call_group(WaterPark.KIND, "set_relief", true)
	print("RELIEF an: %d Materialien" % _raised.size())


static func _raise(m: Material) -> void:
	if m == null or _raised.has(m):
		return
	if m is ShaderMaterial:
		var sh := m as ShaderMaterial
		if sh.shader == BANNER or (sh.shader == PARASOL and sh.get_shader_parameter("mit_bild") == true):
			_raised[m] = []
			sh.set_shader_parameter("relief", load(Fabric.DIR + "gewebe.png"))
			sh.set_shader_parameter("relief_an", true)
			return
		if not sh.shader in [preload("res://shaders/palm.gdshader"), ROPE, SUP_ROPE, LOUNGER]:
			return
		var bark := _maps(sh.get_shader_parameter("bild"))
		if not bark.is_empty():
			_raised[m] = []
			sh.set_shader_parameter("relief", bark[0])
			sh.set_shader_parameter("rau", bark[1])
			sh.set_shader_parameter("relief_an", true)
		return
	var sm := m as StandardMaterial3D
	if sm == null or sm.albedo_texture == null:
		return
	if sm.albedo_texture.resource_path.get_file().get_basename().ends_with(CONCRETE):
		if not ResourceLoader.exists(RELIEF + "beton_fein_relief.jpg"):
			return
		_raised[m] = [sm.roughness, sm.texture_filter, sm.metallic]
		sm.normal_enabled = true
		sm.detail_enabled = true
		sm.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
		sm.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
		sm.detail_albedo = load(RELIEF + "beton_fein_farbe.jpg")
		sm.detail_normal = load(RELIEF + "beton_fein_relief.jpg")
		sm.uv2_triplanar = true
		sm.uv2_world_triplanar = true
		sm.uv2_scale = Vector3.ONE / CONCRETE_TILE
		return
	var maps := _maps(sm.albedo_texture)
	if maps.is_empty():
		return
	_raised[m] = [sm.roughness, sm.texture_filter, sm.metallic]
	# Rillen und Fugen der Dielen bleiben auch flach gesehen scharf
	sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	sm.normal_enabled = true
	sm.normal_texture = maps[0]
	sm.roughness = 1.0
	sm.roughness_texture = maps[1]
	if sm.albedo_texture.resource_path.get_file().get_basename() == ZINC and ResourceLoader.exists(RELIEF + "zink_maske.png"):
		var zinc: Texture2D = load(RELIEF + "zink_maske.png")
		sm.metallic = ZINC_METAL
		sm.metallic_texture = zinc
		sm.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		sm.detail_enabled = true
		sm.detail_mask = zinc
		sm.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
		sm.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
		sm.detail_albedo = load(RELIEF + "zink_farbe.jpg")
		sm.detail_normal = load(RELIEF + "zink_relief.jpg")
		sm.uv2_triplanar = true
		sm.uv2_world_triplanar = true
		sm.uv2_scale = Vector3.ONE / ZINC_TILE
	# Shop-Wand: glatte Fläche, die hinteren Bretter liegen nur durch die Heightmap tiefer
	var file := sm.albedo_texture.resource_path.get_file().get_basename()
	var height := RELIEF + Wood.height_name(file) + ".jpg"
	if ResourceLoader.exists(height):
		sm.heightmap_enabled = true
		sm.heightmap_deep_parallax = true
		sm.heightmap_min_layers = 8
		sm.heightmap_max_layers = 32
		sm.heightmap_scale = DEPTHS.get(height.get_file().trim_suffix("_hoehe.jpg"), BOARD_DEPTH)
		sm.heightmap_texture = load(height)
	var shade := RELIEF + file + "_ao.jpg"
	if ResourceLoader.exists(shade):
		sm.ao_enabled = true
		sm.ao_texture = load(shade)
		sm.ao_light_affect = AO_LIGHT


## [Normalen, Rauheit] zu einem Farbbild, leer wenn es keine gibt.
static func _maps(color: Texture2D) -> Array:
	var file := color.resource_path.get_file().get_basename() if color else ""
	if file.ends_with(DECKING):
		file = DECKING
	var base := RELIEF + file if color else ""
	if base.is_empty() or not ResourceLoader.exists(base + "_relief.jpg"):
		return []
	return [load(base + "_relief.jpg"), load(base + "_rau.jpg")]
