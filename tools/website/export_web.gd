extends SceneTree
## 3D-Material für die Webseite aus dem laufenden Spiel (mit Fenster starten, headless fehlen die Bilder):
##   --trick=T0,T1,PFAD.glb   Fahrer mit Brett und Handle als Animation (30 Bilder/s) von T0 bis T1 s, dazu PFAD.json (Seil, Bindungen)
##                            Heelside-Raley der Startseite: --set=goofy=false --set=film=3 --set=vest=5 --set=top=0 --set=pants=0
##                            --set=helmet=0 --autotest --mode=raley:1 --go=0.5 --mode-auto --jump-at=9.2 --trick=8,14,PFAD.glb,4.4
##                            (Goofy wäre Toeside). Der letzte Wert ersetzt nur für diese Aufnahme Rider.RALEY_ROPE: der Autopilot
##                            zieht schwächer als ein Spieler, ohne ihn wäre der Sprung flach. Bild des höchsten Punkts in szene_start.js
##   --strand-glb=PFAD.glb    Strand mit Farbbildern und den Leuten in ihrer Haltung (zusammen mit --strand)
##   --teil=bau|leute         mit --strand-glb: nur Bauten bzw. nur Leute und Feier (zwei Läufe gleichzeitig, modelle.mjs fügt sie zusammen)
##   --nur=NAME,NAME          mit --strand-glb: nur diese Bereiche, auch sonst ausgelassene (zugang,tor_blau = Zufahrt mit Banner am Tor)
##   --wald=PFAD.bin           alle Bäume (Aufbau in website/js/wald.js), daneben PFAD_kronen.glb mit den Kronen des Spiels (nah und fern)
##                            dazu pflanzen.bin und pflanzen_0..2.png (Gras, Schilf, trockenes Schilf; Aufbau in website/js/pflanzen.js)
## Weiter mit tools/website/modelle.mjs (verkleinern, packen).

const FPS := 30.0
const SKIP := ["Strand_zugang", "tor_blau", "werbung"]      # Zufahrt hat eine eigene Datei, Werbetafeln fremder Marken bleiben weg

var _t := 0.0
var _t0 := -1.0
var _t1 := 0.0
var _path := ""
var _beach := ""
var _only: PackedStringArray = []
var _forest := ""
var _half := ""
var _frames: Array = []
var _json: Array = []
var _parts: Array = []           # [Quelle, Kopie]
var _root: Node3D
var _skel: Skeleton3D
var _skel2: Skeleton3D
var _base: Transform3D
var _mats := {}
var _done := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--trick="):
			var p := a.substr(8).split(",")
			_t0 = p[0].to_float()
			_t1 = p[1].to_float()
			_path = p[2]
			if p.size() > 3:
				Rider.RALEY_ROPE = p[3].to_float()
		elif a.begins_with("--wald="):
			_forest = a.substr(7)
		elif a.begins_with("--strand-glb="):
			_beach = a.substr(13)
		elif a.begins_with("--teil="):
			_half = a.substr(7)
		elif a.begins_with("--nur="):
			_only = a.substr(6).split(",")
	change_scene_to_file("res://main.tscn")


func _process(delta: float) -> bool:
	var g := current_scene
	if g == null or g.get("rider") == null or _done:
		return false
	_t += delta
	if _forest != "" and _t > 2.0:
		_done = true
		_export_forest(g.terrain)
		_export_plants(g.terrain)
		quit()
	elif _path != "" and _t >= _t0:
		if _root == null:
			_begin(g.rider)
		_record(g.rider)
		if _t >= _t1:
			_done = true
			_finish()
			quit()
	elif _beach != "" and _t > 6.0:
		_done = true
		_export_beach(g)
		quit()
	return false


# ---------------------------------------------------------------- Trick

func _begin(r: Node3D) -> void:
	_root = Node3D.new()
	_root.name = "Trick"
	_skel = r._rig.skeleton
	_base = Transform3D(Basis(Vector3.UP, r.yaw), r.pos)
	_base.origin.y = 0.0
	_skel2 = Skeleton3D.new()
	_skel2.name = "Skelett"
	_root.add_child(_skel2)
	for i in _skel.get_bone_count():
		_skel2.add_bone(_skel.get_bone_name(i))
	for i in _skel.get_bone_count():
		_skel2.set_bone_parent(i, _skel.get_bone_parent(i))
		_skel2.set_bone_rest(i, _skel.get_bone_rest(i))
	for mi: MeshInstance3D in r.find_children("*", "MeshInstance3D", true, false):
		if not mi.is_visible_in_tree() or mi.mesh == null or mi.mesh is ImmediateMesh or mi.mesh.get_surface_count() == 0:
			continue
		var c := MeshInstance3D.new()
		c.mesh = _mesh(mi, mi.skin != null)
		if c.mesh.get_surface_count() == 0:
			c.free()
			continue
		var nm := String(mi.name).validate_node_name().replace("@", "")
		if mi.skin:
			c.name = "Haut_" + nm
			_skel2.add_child(c, true)
			c.skin = mi.skin
			c.skeleton = NodePath("..")
		else:
			c.name = "Teil_" + nm
			_root.add_child(c, true)
			_parts.append([mi, c])
	print("TRICK %d feste Teile, %d Knochen" % [_parts.size(), _skel.get_bone_count()])


func _record(r: Node3D) -> void:
	var inv := _base.affine_inverse()
	var f := {"skel": inv * _skel.global_transform, "bones": [], "parts": []}
	for i in _skel.get_bone_count():
		f["bones"].append(_skel.get_bone_pose(i))
	var flex := {}
	for p: Array in _parts:
		var mi: MeshInstance3D = p[0]
		f["parts"].append(inv * mi.global_transform)
		var rot: Variant = mi.get_instance_shader_parameter("flex_rot")
		if rot != null:
			var pv: Vector3 = mi.get_instance_shader_parameter("flex_pivot")
			var up: Vector3 = mi.get_instance_shader_parameter("flex_up")
			flex[String(p[1].name)] = [pv.x, pv.y, pv.z, up.x, up.y, up.z, rot.x, rot.y, rot.z, rot.w]
	_frames.append(f)
	var c: Vector3 = inv * (r.cable.carrier_position() if r.cable.has_method("carrier_position") else r.cable._carrier.global_position)
	var h: Vector3 = inv * r._handle.global_position
	var v: Vector3 = inv * r.visual_position()
	_json.append({"carrier": [c.x, c.y, c.z], "handle": [h.x, h.y, h.z], "rider": [v.x, v.y, v.z], "flex": flex})


func _finish() -> void:
	var an := Animation.new()
	an.length = (_frames.size() - 1) / FPS
	var add := func(path: String, get_xf: Callable) -> void:
		var tp := an.add_track(Animation.TYPE_POSITION_3D)
		var tr := an.add_track(Animation.TYPE_ROTATION_3D)
		var ts := an.add_track(Animation.TYPE_SCALE_3D)
		for tk: int in [tp, tr, ts]:
			an.track_set_path(tk, path)
		for i in _frames.size():
			var x: Transform3D = get_xf.call(_frames[i])
			an.position_track_insert_key(tp, i / FPS, x.origin)
			an.rotation_track_insert_key(tr, i / FPS, x.basis.get_rotation_quaternion())
			an.scale_track_insert_key(ts, i / FPS, x.basis.get_scale())
	for b in _skel.get_bone_count():
		# Der glTF-Export kennt den Skelett-Knoten nicht: seine Lage steckt darum in den obersten Knochen
		var top := _skel.get_bone_parent(b) < 0
		add.call("Skelett:" + _skel.get_bone_name(b), func(f: Dictionary) -> Transform3D: return f["skel"] * f["bones"][b] if top else f["bones"][b])
	for p in _parts.size():
		add.call(String(_parts[p][1].name), func(f: Dictionary) -> Transform3D: return f["parts"][p])
	var lib := AnimationLibrary.new()
	lib.add_animation("trick", an)
	var ap := AnimationPlayer.new()
	ap.name = "Film"
	_root.add_child(ap)
	ap.add_animation_library("", lib)
	for n in _root.find_children("*", "", true, false):
		n.owner = _root
	_write(_root, _path)
	var fa := FileAccess.open(_path.get_basename() + ".json", FileAccess.WRITE)
	fa.store_string(JSON.stringify({"fps": FPS, "frames": _json}))
	print("TRICK %d Bilder" % _frames.size())


# ---------------------------------------------------------------- Wald

const CROWN_SCALE := 1.6      # Farbe je Punkt geteilt, damit sie unter 1 bleibt (wald.js multipliziert zurück)

## Lage, Größe, Farbe und Kronenart jedes Baums, dazu die Kronen selbst. Nur mit Fenster: headless kennt Godot die Instanzen nicht.
func _export_forest(terrain: Node) -> void:
	var kinds: Array[Mesh] = []          # nahe Krone je Art (Reihenfolge wie sie im Gelände vorkommen)
	var out := Node3D.new()
	out.name = "Kronen"
	var head := StreamPeerBuffer.new()
	var trees := StreamPeerBuffer.new()
	var n := 0
	for t: int in terrain._tree_near.size():
		var mm: MultiMesh = terrain._tree_near[t].multimesh
		var kind := kinds.find(mm.mesh)
		if kind < 0:
			kind = kinds.size()
			kinds.append(mm.mesh)
			var stages := {"nah": mm.mesh, "fern": terrain._tree_far[t].multimesh.mesh, "weit": terrain._tree_vfar[t].multimesh.mesh}
			for k: String in stages:
				var mi := MeshInstance3D.new()
				mi.name = "K%d_%s" % [kind, k]
				mi.mesh = _crown(stages[k])
				out.add_child(mi)
			var blob: Mesh = terrain._tree_vfar[t].multimesh.mesh
			var box := AABB()
			for v: Vector3 in blob.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				box = AABB(v, Vector3.ZERO) if box == AABB() else box.expand(v)
			for v: float in [box.get_center().y, maxf(box.size.x, box.size.z) * 0.5, box.size.y * 0.5]:
				head.put_16(roundi(v * 1000.0))
		for i in mm.instance_count:
			var x: Transform3D = terrain._tree_near[t].global_transform * mm.get_instance_transform(i)
			for v: float in [x.origin.x * 32.0, x.origin.y * 100.0, x.origin.z * 32.0]:
				trees.put_16(clampi(roundi(v), -32767, 32767))
			for v: float in [x.basis.x.length(), x.basis.y.length()]:
				trees.put_u16(clampi(roundi(v * 100.0), 0, 65535))
			var c := mm.get_instance_color(i)
			trees.put_u16(clampi(roundi(c.r * 31.0), 0, 31) << 11 | clampi(roundi(c.g * 63.0), 0, 63) << 5 | clampi(roundi(c.b * 31.0), 0, 31))
			trees.put_u8(roundi(fposmod(atan2(-x.basis.x.z, x.basis.x.x), TAU) / TAU * 256.0) % 256)
			trees.put_u8(kind)
			n += 1
	var fa := FileAccess.open(_forest, FileAccess.WRITE)
	fa.store_16(kinds.size())
	fa.store_buffer(head.data_array)
	fa.store_buffer(trees.data_array)
	_write(out, _forest.get_basename() + "_kronen.glb")
	print("WALD %d Bäume, %d Kronenarten" % [n, kinds.size()])


## Krone mit Verschattung und Farbton je Punkt als Farbe (rechnet im Spiel foliage.gdshader)
func _crown(src: ArrayMesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var arr := src.surface_get_arrays(s)
		var leaf: Texture2D = (src.surface_get_material(s) as ShaderMaterial).get_shader_parameter("leaf_tex")
		var clean := []
		clean.resize(Mesh.ARRAY_MAX)
		for k: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]:
			clean[k] = arr[k]
		var col := PackedColorArray()
		for ao: Vector2 in arr[Mesh.ARRAY_TEX_UV2]:
			var c := lerpf(0.2, 1.2, ao.x) / CROWN_SCALE
			col.append(Color(lerpf(0.84, 1.3, ao.y) * c, lerpf(0.9, 1.05, ao.y) * c, lerpf(1.0, 0.85, ao.y) * c))
		clean[Mesh.ARRAY_COLOR] = col
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, clean)
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.resource_name = ("Nadel_" if "nadeln" in leaf.resource_path else "Laub_") + ("huelle" if s == 0 else "karten")
		out.surface_set_material(s, m)
	return out


## Gras und Schilf (grass.gdshader): je Büschel Fuß, Breite, Höhe, Farbe, Drehung, Art
func _export_plants(terrain: Node) -> void:
	var out := StreamPeerBuffer.new()
	var count := [0, 0, 0]
	for mmi: MultiMeshInstance3D in terrain.find_children("*", "MultiMeshInstance3D", true, false):
		var m := mmi.multimesh.mesh.surface_get_material(0) as ShaderMaterial
		if m == null or m.shader.resource_path.get_file() != "grass.gdshader":
			continue
		var boost: Variant = m.get_shader_parameter("alpha_boost")
		var kind := 0 if boost == null else (1 if boost > 0.3 else 2)
		if count[kind] == 0:
			var img := (m.get_shader_parameter("texture_albedo") as Texture2D).get_image()
			if img.is_compressed():
				img.decompress()
			img.save_png(_forest.get_base_dir() + "/pflanzen_%d.png" % kind)
		var mm := mmi.multimesh
		for i in mm.instance_count:
			var x: Transform3D = mmi.global_transform * mm.get_instance_transform(i)
			for v: float in [x.origin.x * 32.0, x.origin.y * 100.0, x.origin.z * 32.0]:
				out.put_16(clampi(roundi(v), -32767, 32767))
			for v: float in [x.basis.x.length(), x.basis.y.length()]:
				out.put_u16(clampi(roundi(v * 100.0), 0, 65535))
			var c := mm.get_instance_color(i) / 1.4
			out.put_u16(clampi(roundi(c.r * 31.0), 0, 31) << 11 | clampi(roundi(c.g * 63.0), 0, 63) << 5 | clampi(roundi(c.b * 31.0), 0, 31))
			out.put_u8(roundi(fposmod(atan2(-x.basis.x.z, x.basis.x.x), TAU) / TAU * 256.0) % 256)
			out.put_u8(kind)
			count[kind] += 1
	FileAccess.open(_forest.get_base_dir() + "/pflanzen.bin", FileAccess.WRITE).store_buffer(out.data_array)
	print("PFLANZEN ", count)


# ---------------------------------------------------------------- Strand

func _export_beach(g: Node) -> void:
	var out := Node3D.new()
	out.name = "Strand"
	if _half != "leute":
		_copy(out, g.beach, "Bau")
	if _half == "bau":
		_write(out, _beach)
		return
	if g.walk.guests and _only.is_empty():
		_copy(out, g.walk.guests, "Gast")
	if g.walk.people and _only.is_empty():
		_copy(out, g.walk.people, "Gast")
	if g.walk.get("party") and _only.is_empty():      # Feier an der Außenbar: Tische, Bänke, Lichterketten
		_copy(out, g.walk.party, "Feier")
	_write(out, _beach)


func _copy(out: Node3D, src: Node, kind: String) -> void:
	# Bojenleine zum Badebereich: im Spiel viele Kopien eines Netzes (die Leine am Startfeld steckt in der Schicht anlage)
	for mmi: Node in src.find_children("*", "MultiMeshInstance3D", true, false):
		if not "Strand_bojenleine" in String(src.get_path_to(mmi)) or not _only.is_empty():
			continue
		var mm := (mmi as MultiMeshInstance3D).multimesh
		var st := SurfaceTool.new()
		for i in mm.instance_count:
			st.append_from(mm.mesh, 0, mm.get_instance_transform(i))
		var line := MeshInstance3D.new()
		line.name = "Bojenleine_" + mmi.name
		line.mesh = st.commit()
		var mat: Material = mmi.material_override if mmi.material_override else mm.mesh.surface_get_material(0)
		line.mesh.surface_set_material(0, _mat(mat, ""))
		out.add_child(line, true)
		line.transform = mmi.global_transform
	for mi: Node in src.find_children("*", "GeometryInstance3D", true, false):
		var park := String(mi.name) == "Wasserpark_fern"      # Wasserpark: das grobe Netz, auch wenn das Spiel gerade das feine zeigt
		# Seil-Absperrung: das grobe Netz (Seile und Pfosten; zu Fuß blendet das Spiel es aus), sonst nirgends die groben
		var look := (mi as GeometryInstance3D).material_override
		var fence: bool = look != null and look.resource_name.begins_with("Absperrung_") and mi.has_meta(BeachProps.FAR)
		if not (mi is MeshInstance3D) or not (park or fence or (mi as MeshInstance3D).is_visible_in_tree()) or mi.mesh == null or mi.mesh is ImmediateMesh:
			continue
		if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		var path := String(src.get_path_to(mi))
		var kind_name := kind
		if ("_fern" in path and not park and not "Strand_zaun_fern" in path) or "Wasserpark_nah" in path or (SKIP.any(func(s: String) -> bool: return s in path) if _only.is_empty() else not Array(_only).any(func(s: String) -> bool: return s in path)):
			continue
		if mi.has_meta(BeachProps.FAR) != fence and not park or look != null and look.resource_name.begins_with("Absperrung_") and not fence or look is ShaderMaterial and (look as ShaderMaterial).shader.resource_path.get_file() == "seil.gdshader":
			continue
		var c := MeshInstance3D.new()
		c.mesh = _mesh(mi, false)
		if c.mesh.get_surface_count() == 0:
			c.free()
			continue
		if fence:
			kind_name = "Zaun"
		elif look is ShaderMaterial and (look as ShaderMaterial).shader.resource_path.get_file() == "flag.gdshader":
			kind_name = "Fahne"
		c.name = (kind_name + "_" + path).replace("/", "_").replace("@", "").validate_node_name()
		out.add_child(c, true)
		c.transform = mi.global_transform


# ---------------------------------------------------------------- Netze und Materialien

func _mesh(mi: MeshInstance3D, keep_skin: bool) -> ArrayMesh:
	var src := mi.mesh
	if mi.skin and not keep_skin:
		src = mi.bake_mesh_from_current_skeleton_pose()
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var arr := src.surface_get_arrays(s)
		if arr.is_empty() or arr[Mesh.ARRAY_VERTEX] == null:
			continue
		if src is ArrayMesh and (src as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var m: Material = mi.material_override
		if m == null:
			m = mi.get_surface_override_material(s)
		if m == null:
			m = mi.mesh.surface_get_material(s)
		var clean := []
		clean.resize(Mesh.ARRAY_MAX)
		var keep := [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX, Mesh.ARRAY_COLOR]
		if keep_skin:
			keep.append_array([Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS])
		for k: int in keep:
			clean[k] = arr[k]
		var flags := 0
		if keep_skin and arr[Mesh.ARRAY_BONES] != null and arr[Mesh.ARRAY_BONES].size() == arr[Mesh.ARRAY_VERTEX].size() * 8:
			flags = Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		var file := (m as ShaderMaterial).shader.resource_path.get_file().get_basename() if m is ShaderMaterial else ""
		if file == "wakeboard":
			_board(out, clean, m)
			continue
		if file == "vest":
			clean[Mesh.ARRAY_COLOR] = _vest(arr, m)
		elif file == "helmet":
			clean[Mesh.ARRAY_COLOR] = _helmet(arr, m)
		elif file == "wasserpark":
			clean[Mesh.ARRAY_COLOR] = _park(arr)
		elif file == "flag":
			_flag(out, arr, m)
			continue
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, clean, [], {}, flags)
		out.surface_set_material(out.get_surface_count() - 1, _mat(m, file))
	return out


## Brett: Ober- und Unterseite als eigene Fläche mit Bild (im Spiel rechnet der Shader die Lage)
func _board(out: ArrayMesh, arr: Array, m: ShaderMaterial) -> void:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var col: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
	var uv := PackedVector2Array()
	for p in v:
		uv.append(Vector2(p.x / (2.0 * Wakeboard.HALF_W) + 0.5, p.z / Wakeboard.LENGTH + 0.5))
	for side in 3:                 # oben, Kante, unten
		var tri := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			var part := (col[idx[t]].r + col[idx[t + 1]].r + col[idx[t + 2]].r) / 3.0
			if (0 if part < 0.25 else (1 if part < 0.75 else 2)) == side:
				tri.append_array([idx[t], idx[t + 1], idx[t + 2]])
		if tri.is_empty():
			continue
		var a := arr.duplicate()
		a[Mesh.ARRAY_COLOR] = null
		a[Mesh.ARRAY_INDEX] = tri
		var u := uv.duplicate()
		if side == 2:
			for i in u.size():
				u[i].x = 1.0 - u[i].x
		a[Mesh.ARRAY_TEX_UV] = u
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		var sm := StandardMaterial3D.new()
		sm.resource_name = ["Brett_oben", "Brett_Kante", "Brett_unten"][side]
		sm.roughness = 0.35
		sm.albedo_color = Color(0.05, 0.05, 0.06) if side == 1 else Color.WHITE
		if side != 1:
			sm.albedo_texture = _image(m.get_shader_parameter("top_tex" if side == 0 else "bottom_tex"))
		out.surface_set_material(out.get_surface_count() - 1, sm)


## Fahnen: Tuch steht wie bei frischem Wind (Formel aus flag.gdshader). Alpha = 0,5 ± halbe Beweglichkeit (Vorzeichen: Seite des
## Tuchs), damit flattert es auf der Webseite. Fahnen fremder Marken bekommen dort den Aufdruck der Wakeport-Fahne.
const FLAG_WIND := Vector2(5.2, -1.8)

func _flag(out: ArrayMesh, arr: Array, m: ShaderMaterial) -> void:
	var c0: PackedFloat32Array = arr[Mesh.ARRAY_CUSTOM0]
	var c1: PackedFloat32Array = arr[Mesh.ARRAY_CUSTOM1]
	var col: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var tex := m.get_shader_parameter("druck") as Texture2D if m.get_shader_parameter("bedruckt") else null
	var sets := {}                  # Aufdruck -> Punkte, Normalen, UV, Farben
	for t in range(0, uv.size(), 3):
		var mid := (uv[t] + uv[t + 1] + uv[t + 2]) / 3.0
		var part := "" if tex == null else ("wakeport" if mid.x < 0.5 else "australien")
		if not sets.has(part):
			sets[part] = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedColorArray()]
		for i: int in [t, t + 1, t + 2]:
			var kind := c1[i * 4 + 3]
			var p := Vector3(c0[i * 4], c0[i * 4 + 1], c0[i * 4 + 2])
			var seed := c1[i * 4] * 1.7 + c1[i * 4 + 2] * 0.9
			var n: Vector3 = arr[Mesh.ARRAY_NORMAL][i]
			var side := -1.0 if col[i].a < 0.25 else 1.0
			var free := 0.0
			if kind != 0.0:
				var tu := _cloth(p + Vector3(0.03, 0, 0), kind, seed) - _cloth(p - Vector3(0.03, 0, 0), kind, seed)
				var tv := _cloth(p + Vector3(0, 0.03, 0), kind, seed) - _cloth(p - Vector3(0, 0.03, 0), kind, seed)
				n = tu.cross(tv).normalized()
				free = clampf(p.x / kind, 0.0, 1.0) if kind > 0.0 else clampf(p.x / 0.6, 0.0, 1.0) * smoothstep(0.05, 1.1, -kind - p.y)
				p = _cloth(p, kind, seed) + n * side * 0.004
				n *= side
			if kind <= 0.0:
				var h := clampf(p.y / 4.4, 0.0, 1.0)
				p.x += 0.1 * h * h
			var turn := Basis(Vector3.UP, atan2(-FLAG_WIND.y, FLAG_WIND.x) + 0.12 * sin(seed))
			sets[part][0].append(Vector3(c1[i * 4], c1[i * 4 + 1], c1[i * 4 + 2]) + turn * p)
			sets[part][1].append((turn * n).normalized())
			sets[part][2].append(Vector2(uv[i].x * 8.0 - floorf(mid.x * 8.0), uv[i].y) if part == "wakeport" else Vector2(uv[i].x * 2.0 - 1.0, uv[i].y * 2.0))
			var c := Color.WHITE if tex else col[i]
			c.a = 0.5 + 0.5 * free * side
			sets[part][3].append(c)
	for part: String in sets:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = sets[part][0]
		a[Mesh.ARRAY_NORMAL] = sets[part][1]
		a[Mesh.ARRAY_TEX_UV] = sets[part][2]
		a[Mesh.ARRAY_COLOR] = sets[part][3]
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		var sm := StandardMaterial3D.new()
		sm.resource_name = "Fahne_" + part
		sm.roughness = 0.82
		sm.vertex_color_use_as_albedo = true
		if tex:
			var img := tex.get_image()
			if img.is_compressed():
				img.decompress()
			var s := img.get_size()
			sm.albedo_texture = ImageTexture.create_from_image(img.get_region(Rect2i(s.x * 3 / 8, 0, s.x / 8, s.y) if part == "wakeport" else Rect2i(s.x / 2, 0, s.x / 2, s.y / 2)))
		else:
			sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		out.surface_set_material(out.get_surface_count() - 1, sm)


## cloth() aus flag.gdshader
func _cloth(q: Vector3, kind: float, seed: float) -> Vector3:
	var speed := FLAG_WIND.length()
	var u := maxf(q.x, 0.0)
	var power := smoothstep(0.3, 14.0, speed)
	if kind > 0.0:
		var lift := smoothstep(0.0, 7.0, speed)
		var droop := lerpf(1.22, 0.07, lift) + 0.05 * sin(seed * 0.31)
		var size := sqrt(kind)
		var a := 0.21 * size * pow(clampf(u / kind, 0.0, 1.0), 0.7) * power
		var z := sin(u * 6.5 / size - seed + q.y * 0.9) * a + sin(u * 14.0 / size - seed * 1.7 + q.y * 2.1) * a * 0.35
		z += sin(u * 12.0 / size + q.y * 1.4) * 0.07 * (1.0 - lift) * smoothstep(0.0, 0.25, u)
		return Vector3(u * cos(droop), q.y - u * sin(droop) + sin(u * 5.0 - seed * 1.3) * a * 0.25, z)
	var w := clampf(u / 0.6, 0.0, 1.3) * smoothstep(0.05, 1.1, -kind - q.y)
	return Vector3(q.x, q.y, (sin(u * 6.0 - seed * 1.2 + q.y * 2.2) * 0.15 + sin(u * 11.0 - seed * 2.1 - q.y * 3.5) * 0.06) * power * w)


## Helm: linke und rechte Hälfte in den beiden Farben des Designs
func _helmet(arr: Array, m: ShaderMaterial) -> PackedColorArray:
	var left := _col(m.get_shader_parameter("color_a"), Color(0.95, 0.76, 0.05))
	var right := _col(m.get_shader_parameter("color_b"), Color(0.1, 0.42, 0.16))
	var out := PackedColorArray()
	for p: Vector3 in arr[Mesh.ARRAY_VERTEX]:
		out.append((left if p.x > 0.0 else right).srgb_to_linear())
	return out


## Wasserpark: Farbe der Plane je Punkt (a: 0 Plane, 0,5 Trittmatte, 1 Motive, siehe wasserpark.gdshader)
func _park(arr: Array) -> PackedColorArray:
	var out := PackedColorArray()
	for c: Color in arr[Mesh.ARRAY_COLOR]:
		var k := c if c.a < 0.25 else (Color(0.45, 0.47, 0.5) if c.a < 0.75 else Color(0.9, 0.9, 0.885))
		out.append(Color(k, 1.0).srgb_to_linear())
	return out


## Weste: Farben des Designs je Punkt (Passe, Seitenteile), Steppkammern leicht dunkler
func _vest(arr: Array, m: ShaderMaterial) -> PackedColorArray:
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var body: Color = _col(m.get_shader_parameter("body_color"), Color(1.0, 0.45, 0.05))
	var yoke: Color = _col(m.get_shader_parameter("yoke_color"), Color(0.08, 0.08, 0.08))
	var from: Variant = m.get_shader_parameter("yoke_from")
	var out := PackedColorArray()
	for p in uv:
		var h := 1.0 - p.y           # glTF speichert V gespiegelt
		var c := yoke if h > (float(from) if from != null else 0.4) else body
		var q := absf(fposmod(h / 0.075, 1.0) - 0.5) * 2.0
		out.append((c * (1.0 - 0.35 * smoothstep(0.75, 1.0, q))).srgb_to_linear())
	return out


func _col(v: Variant, d: Color) -> Color:
	if v is Color:
		return v
	if v is Vector3:
		return Color(v.x, v.y, v.z)
	return d


func _image(t: Variant) -> Texture2D:
	if not t is Texture2D:
		return null
	if _mats.has(t):
		return _mats[t]
	var img := (t as Texture2D).get_image()
	if img == null:
		return null
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	var big := maxi(img.get_width(), img.get_height())
	if big > 1024:
		img.resize(img.get_width() * 1024 / big, img.get_height() * 1024 / big, Image.INTERPOLATE_LANCZOS)
	_mats[t] = ImageTexture.create_from_image(img)
	return _mats[t]


func _mat(m: Material, file: String) -> StandardMaterial3D:
	if _mats.has(m):
		return _mats[m]
	var o := StandardMaterial3D.new()
	o.roughness = 0.8
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		o.albedo_color = b.albedo_color
		o.roughness = b.roughness
		o.metallic = b.metallic
		o.cull_mode = b.cull_mode
		o.vertex_color_use_as_albedo = b.vertex_color_use_as_albedo
		o.albedo_texture = _image(b.albedo_texture)
		if b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			o.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR if b.albedo_texture else BaseMaterial3D.TRANSPARENCY_ALPHA
		o.resource_name = b.resource_name
	elif m is ShaderMaterial:
		var sm := m as ShaderMaterial
		o.resource_name = file
		o.cull_mode = BaseMaterial3D.CULL_DISABLED
		for k: String in ["bild", "druck", "farbe", "albedo_tex", "tex", "farbbild", "haut", "map", "diffuse"]:
			var im := _image(sm.get_shader_parameter(k))
			if im:
				o.albedo_texture = im
				break
		if o.albedo_texture == null and file != "helmet":
			for k: String in ["albedo", "farbe", "base_color", "color_a", "color", "c1"]:
				var v: Variant = sm.get_shader_parameter(k)
				if v is Color or v is Vector3:
					o.albedo_color = _col(v, Color.WHITE)
					break
		if file in ["palm", "garland", "flag"]:
			o.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		o.vertex_color_use_as_albedo = file in ["vest", "helmet", "wasserpark"]
		var names := sm.shader.get_shader_uniform_list().map(func(u: Dictionary) -> String: return u["name"])
		if o.albedo_texture == null and o.albedo_color == Color.WHITE and not file in ["vest", "helmet", "wasserpark"]:
			print("OHNE FARBE ", file, " ", names)
	_mats[m] = o
	return o


func _write(n: Node3D, path: String) -> void:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	root.add_child(n)
	var err := doc.append_from_scene(n, st)
	if err == OK:
		err = doc.write_to_filesystem(st, path)
	print("GLB ", path, " ", error_string(err))
