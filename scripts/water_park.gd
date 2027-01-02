class_name WaterPark
extends Node3D
## Aufblasbarer Wasserpark auf dem Badesee nebenan (tools/strand/build_wasserpark.py, im Blender-Master Neu_wasserpark). Kulisse: keine
## Kollision (das Boot fährt hindurch), keine Leute. Am großen Rahmen ist der versteckte Zugang zur Lava (at_gate). Er liegt nur im Sommer auf dem See (SEASON, Nutzervorgabe). Wechselt die Jahreszeit, geht
## langsam die Luft raus: alles fällt zusammen, wird flach und versinkt, bzw. taucht auf und bläst sich auf. Jederzeit umkehrbar: der
## Zustand ist nur _stand (1 prall … 0 versunken), die Verformung rechnet shaders/wasserpark.gdshader.
## Der ganze Park ist ein Netz mit einem Material (ein Zeichenaufruf), aus der Ferne ein gröberes aus den LOD-Stufen des Imports.

const SEASON := Vector2i(152, 258)       # Tag im Jahr: 1. Juni bis 15. September
static var OUT_TIME := 20.0              # s, bis die Luft raus und alles versunken ist
static var IN_TIME := 17.0               # s zum Auftauchen und Aufblasen
const FAR := 70.0                        # m vom Rand des Parks: ab hier das grobe Netz
const FAR_EDGE := 0.13                  # m Abweichung des groben Netzes (LOD-Stufe)
const KIND := "wasserpark"
const TINT := {"Park_Rot": Color(0.80, 0.15, 0.085, 0.0), "Park_Weiss": Color(0.90, 0.90, 0.885, 0.0), "Park_Blau": Color(0.055, 0.175, 0.46, 0.0),
	"Park_Gelb": Color(0.88, 0.68, 0.07, 0.0), "Park_Deck": Color(1, 1, 1, 0.5), "Park_Motiv": Color(1, 1, 1, 1)}      # TON im Bauskript, a = Bild
const RELIEF := {"plane_relief": "wasserpark_plane_relief", "plane_rau": "wasserpark_plane_rau", "matte_relief": "wasserpark_matte_relief",
	"matte_rau": "wasserpark_matte_rau"}
const GATE := "park_rahmen_gross"        # dort geht es mit dem Boot in den Lava-See (BeachDream; im Master wasserpark_019_rahmen_gross)
const GATE_HALF := Vector2(2.3, 2.4)     # m, halbe Größe des Rahmens (build_wasserpark.py)
const GATE_ROUND := 2.0                  # m drumherum zählt mit (Nutzervorgabe)

var _mat := ShaderMaterial.new()
var _near: MeshInstance3D
var _far: MeshInstance3D
var _box := AABB()
var _want := -1.0                        # Ziel: 1 Sommer, 0 sonst, -1 noch nicht gesetzt
var _stand := 0.0
var _gate := Transform3D.IDENTITY        # Lage des großen Rahmens
var _has_gate := false


func _ready() -> void:
	name = "Strand_wasserpark"
	add_to_group(KIND)
	_mat.shader = preload("res://shaders/wasserpark.gdshader")
	visible = false
	set_process(false)


## Bei jedem Weather.changed: Sommer oder nicht. Beim Start steht der Park gleich fertig da, danach wechselt er sichtbar.
func apply_season(w: Weather) -> void:
	var want := 1.0 if w.day >= SEASON.x and w.day <= SEASON.y else 0.0
	if want == _want:
		return
	if _want < 0.0:
		_stand = want
	_want = want
	if _far == null:                     # immer schon beim Start: später würde der Aufbau (ca. 0,2 s) beim Fahren ruckeln
		_build()
	print("WASSERPARK %s (Tag %d)" % ["Sommer" if want > 0.0 else "Luft raus", w.day])
	_show()


## Steht der Park (Sommer) und ist noch Luft drin?
func stands() -> bool:
	return _stand > 0.5 and _want > 0.0


## Ist p (x, z) am großen Rahmen? Gilt auch, wenn der Park gerade versunken ist.
func at_gate(p: Vector2) -> bool:
	if not _has_gate or not p.is_finite():
		return false
	var l := _gate.affine_inverse() * Vector3(p.x, _gate.origin.y, p.y)
	return Vector2(maxf(absf(l.x) - GATE_HALF.x, 0.0), maxf(absf(l.z) - GATE_HALF.y, 0.0)).length() < GATE_ROUND


## Nahaufnahme-Bilder (Relief) nur im Strand-Modus am Desktop, wie BeachProps.set_relief.
func set_relief(on: bool) -> void:
	for key: String in RELIEF:
		var file: String = BeachProps.RELIEF + RELIEF[key] + ".jpg"
		_mat.set_shader_parameter(key, load(file) if on and ResourceLoader.exists(file) else null)
	_mat.set_shader_parameter("relief_an", on)


func _show() -> void:
	visible = _far != null and _stand > 0.0
	set_process(visible or _want > 0.0)
	_mat.set_shader_parameter("stand", _stand)


func _process(delta: float) -> void:
	if _stand != _want:
		_stand = move_toward(_stand, _want, delta / (IN_TIME if _want > 0.0 else OUT_TIME))
		_show()
		if _stand == _want:
			print("WASSERPARK %s" % ["steht" if _want > 0.0 else "versunken"])
	var cam := get_viewport().get_camera_3d()
	if cam == null or not visible:
		return
	var at := cam.global_position
	var close := at.distance_to(at.clamp(_box.position, _box.end)) < FAR
	if _near:
		_near.visible = close
		_far.visible = not close
	if BeachSups.water:
		BeachSups.water.float_params(_mat)


# ---------------------------------------------------------------- Netz

func _build() -> void:
	var t0 := Time.get_ticks_usec()
	var meshes := BeachProps.load_meshes(KIND)
	var items := BeachProps.items(KIND)
	if meshes.is_empty() or items.is_empty():
		push_error("Wasserpark fehlt")
		return
	var parts := {}                      # Modell -> [Abschnitte, Höhe]
	for it: Dictionary in items:
		var model: String = it["model"]
		if model == GATE:
			_gate = BeachProps.place(it)
			_has_gate = true
		if not parts.has(model):
			parts[model] = _part(meshes[model])
	_far = _merge(items, parts, 5, "fern")
	_box = _far.mesh.get_aabb()
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":      # im Browser reicht das grobe Netz
		_near = _merge(items, parts, 4, "nah")
	print("WASSERPARK %d Teile, %d Dreiecke (fern %d), gebaut in %d ms" % [items.size(), _triangles(_near if _near else _far), _triangles(_far),
		(Time.get_ticks_usec() - t0) / 1000])


## Abschnitte eines Teils: [Punkte, Normalen, UV, Farbe, Dreiecke fein, Dreiecke grob]; Bilder gleich ans gemeinsame Material.
func _part(mesh: Mesh) -> Array:
	var out := []
	for s in mesh.get_surface_count():
		var mat := mesh.surface_get_material(s) as StandardMaterial3D
		var key := mat.resource_name
		var arr := mesh.surface_get_arrays(s)
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var slot: String = {"Park_Weiss": "plane_bild", "Park_Deck": "matte_bild", "Park_Motiv": "motiv_bild"}.get(key, "")
		if slot != "":
			_mat.set_shader_parameter(slot, mat.albedo_texture)
		out.append([arr[Mesh.ARRAY_VERTEX], arr[Mesh.ARRAY_NORMAL], arr[Mesh.ARRAY_TEX_UV], TINT[key], idx, _coarse(mesh, s, idx)])
	return [out, maxf(mesh.get_aabb().end.y, 0.3)]


## Grobe Dreiecke aus den LOD-Stufen, die der Import gerechnet hat (dieselben Eckpunkte); headless gibt es keine.
func _coarse(mesh: Mesh, s: int, full: PackedInt32Array) -> PackedInt32Array:
	var out := full
	var data := RenderingServer.mesh_get_surface(mesh.get_rid(), s)
	for lod: Dictionary in data.get("lods", []):
		if float(lod["edge_length"]) > FAR_EDGE:
			break
		var raw: PackedByteArray = lod["index_data"]
		if int(data["vertex_count"]) > 65536:
			out = raw.to_int32_array()
		else:
			out = PackedInt32Array()
			out.resize(raw.size() / 2)
			for i in out.size():
				out[i] = raw.decode_u16(i * 2)
	return out


func _merge(items: Array, parts: Dictionary, which: int, label: String) -> MeshInstance3D:
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	var custom := PackedFloat32Array()
	var idx := PackedInt32Array()
	for it: Dictionary in items:
		var xf := BeachProps.place(it)
		var turn := Transform3D(xf.basis.orthonormalized(), Vector3.ZERO)
		var part: Array = parts[it["model"]]
		var head := PackedFloat32Array([xf.origin.x, xf.origin.z, deg_to_rad(it.get("rot", 0.0)), float(part[1])])
		for p: Array in part[0]:
			var from := pos.size()
			var n: int = (p[0] as PackedVector3Array).size()
			pos.append_array(xf * (p[0] as PackedVector3Array))
			nrm.append_array(turn * (p[1] as PackedVector3Array))
			uv.append_array(p[2])
			var c := PackedColorArray()
			c.resize(n)
			c.fill(p[3])
			col.append_array(c)
			var many := head.duplicate()
			while many.size() < n * 4:
				many.append_array(many)
			custom.append_array(many.slice(0, n * 4))
			var tri: PackedInt32Array = (p[which] as PackedInt32Array).duplicate()
			for i in tri.size():
				tri[i] += from
			idx.append_array(tri)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_CUSTOM0] = custom
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	var mi := MeshInstance3D.new()
	mi.name = "Wasserpark_" + label
	mi.mesh = mesh
	mi.material_override = _mat
	mi.extra_cull_margin = 2.0
	mi.set_meta(BeachProps.NO_COLLIDE, true)
	add_child(mi)
	return mi


func _triangles(mi: MeshInstance3D) -> int:
	return (mi.mesh as ArrayMesh).surface_get_array_index_len(0) / 3
