class_name BuoyLine
extends Node3D
## Gelbe Bojenleine: lange Schwimmkörper, dazwischen Kettenglieder. Jede Boje liegt mit beiden Enden auf der sichtbaren Wasserfläche und
## schaukelt so einzeln (nur Optik, nie Fahrphysik). Zwei MultiMeshes = zwei Zeichenaufrufe für die ganze Leine.
## Nah an der Kamera zählen auch Heckwellen, Bootswelle und Blitzwellen, weiter weg nur Grundwelle und Wind (billig).

const FULL := 28.0                 # m: bis hierher mit allen Kreiswellen
const NEAR := 90.0                 # m: bis hierher in jedem Bild, dahinter reihum
const DIVE := 0.36                 # m: so tief drückt das eigene SUP eine Boje unter sich
const FAR_STEP := 6                # weiter weg jede Boje nur in jedem n-ten Bild

## Das SUP oder Boot, mit dem der Spieler gerade fährt (LakeRide): Bug und Heck (x, z); leer = keins. Bojen darunter tauchen weg.
static var sup := PackedVector2Array()
static var wide := 0.0             # m: um so viel breiter als ein SUP

var _rest: Array[Transform3D] = []      # Lage bei glattem Wasser, Länge entlang lokal z
var _half := 1.95
var _tubes := MultiMesh.new()
var _links := MultiMesh.new()
var _joint: Array[int] = []             # Kettenglied hinter dieser Boje (oder -1)
var _frame := 0


## rest = Lagen der Bojen der Reihe nach, tube/link = Netze um die Mitte, Länge entlang z.
func setup(rest: Array[Transform3D], tube: Mesh, tube_mat: Material, link: Mesh, link_mat: Material) -> void:
	_rest = rest
	_half = tube.get_aabb().size.z * 0.5
	var joints := 0
	for i in rest.size():
		var gap := INF if i + 1 >= rest.size() else _end(rest[i], 1.0).distance_to(_end(rest[i + 1], -1.0))
		if gap > 0.6 and i + 1 < rest.size():      # Teile können auch andersherum liegen
			gap = INF
		_joint.append(joints if gap < INF else -1)
		joints += 1 if gap < INF else 0
	var box := AABB(rest[0].origin, Vector3.ZERO)
	for x in rest:
		box = box.expand(x.origin)
	for e: Array in [[_tubes, tube, tube_mat, rest.size()], [_links, link, link_mat, joints]]:
		var mm: MultiMesh = e[0]
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = e[1]
		mm.instance_count = e[3]
		var mi := MultiMeshInstance3D.new()
		mi.name = "Bojen" if mm == _tubes else "Ketten"
		mi.multimesh = mm
		mi.material_override = e[2]
		mi.custom_aabb = box.grow(3.0)
		if mm == _links:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta(BeachProps.NO_COLLIDE, true)
		add_child(mi)
	for i in rest.size():
		_place(i, 0.0, 0.0)


func _end(x: Transform3D, s: float) -> Vector3:
	return x.origin + x.basis.z * _half * s


func _place(i: int, front: float, back: float) -> void:
	var a := _end(_rest[i], 1.0) + Vector3.UP * front
	var b := _end(_rest[i], -1.0) + Vector3.UP * back
	var z := (a - b).normalized()
	var x := Vector3.UP.cross(z).normalized()
	_tubes.set_instance_transform(i, Transform3D(Basis(x, z.cross(x), z), (a + b) * 0.5))
	if _joint[i] >= 0:
		_links.set_instance_transform(_joint[i], Transform3D(Basis(x, z.cross(x), z), a + z * 0.05))


func _process(_delta: float) -> void:
	var water := BeachSups.water
	var cam := get_viewport().get_camera_3d()
	if water == null or cam == null or not is_visible_in_tree():
		return
	_frame += 1
	var at := cam.global_position
	for i in _rest.size():
		var p := _rest[i].origin
		var dist := Vector2(p.x - at.x, p.z - at.z).length()
		if dist > NEAR and (i + _frame) % FAR_STEP != 0:
			continue
		var a := _end(_rest[i], 1.0)
		var b := _end(_rest[i], -1.0)
		if dist < FULL:
			var down := _pressed(a, b)
			_place(i, water.visible_height_at(a.x, a.z) - down.x, water.visible_height_at(b.x, b.z) - down.y)
		else:
			_place(i, Water.ambient(a.x, a.z, water.sim_time) + water.wave_lift(a.x, a.z), Water.ambient(b.x, b.z, water.sim_time) + water.wave_lift(b.x, b.z))


## So weit drückt das SUP bzw. Boot die beiden Enden unter Wasser: an der Stelle, über die es fährt, DIVE.
static func _pressed(a: Vector3, b: Vector3) -> Vector2:
	if sup.size() < 2:
		return Vector2.ZERO
	var p := Vector2(a.x, a.z)
	var q := Vector2(b.x, b.z)
	var near := Geometry2D.get_closest_points_between_segments(sup[0], sup[1], p, q)
	var d := DIVE * (1.0 - smoothstep(0.45, 0.85, near[0].distance_to(near[1]) - wide))
	if d <= 0.0:
		return Vector2.ZERO
	var t := near[1].distance_to(q) / p.distance_to(q)       # 1 = Ende a
	return Vector2(t, 1.0 - t) * d / (t * t + (1.0 - t) * (1.0 - t))


## Zerlegt fertige Netze (Abschnitte aus dem Blender-Master) in ihre einzelnen Bojen: [Lagen, Netz einer Boje um ihre Mitte].
static func split(rows: Array, meshes: Dictionary, material_name: String) -> Array:
	var rest: Array[Transform3D] = []
	var one: ArrayMesh = null
	for it: Dictionary in rows:
		var mesh: Mesh = meshes[it["model"]]
		var xf := BeachProps.place(it)
		for s in mesh.get_surface_count():
			if mesh.surface_get_material(s).resource_name != material_name:
				continue
			var arr := mesh.surface_get_arrays(s)
			for part in _bodies(arr[Mesh.ARRAY_VERTEX], arr[Mesh.ARRAY_INDEX]):
				var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var mid := Vector3.ZERO
				var seen := {}
				for k: int in part:
					var key := pos[k].snapped(Vector3.ONE * 0.002)
					if not seen.has(key):
						seen[key] = true
						mid += pos[k]
				mid /= seen.size()
				var far := Vector3.ZERO
				for k: int in part:                    # Mitte einer Stirnfläche: Schwerpunkt der entfernteren Hälfte
					if (pos[k] - mid).length() > far.length():
						far = pos[k] - mid
				var axis := Vector3.ZERO
				for key: Vector3 in seen:
					if (key - mid).dot(far) > 0.0:
						axis += key - mid
				axis = Vector3(axis.x, 0.0, axis.z).normalized()
				var here := Transform3D(Basis(Vector3.UP.cross(axis), Vector3.UP, axis), mid)
				rest.append(xf * here)
				if one == null:
					var st := SurfaceTool.new()
					st.begin(Mesh.PRIMITIVE_TRIANGLES)
					var inv := here.affine_inverse()
					var nor: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
					for k: int in part:
						st.set_normal(inv.basis * nor[k])
						st.add_vertex(inv * pos[k])
					st.index()
					one = st.commit()
	return [rest, one]


## Dreiecke nach zusammenhängenden Körpern (gleiche Punkte = verbunden), in Reihenfolge des Netzes.
static func _bodies(pos: PackedVector3Array, idx: PackedInt32Array) -> Array:
	var ids := {}
	var id_of := PackedInt32Array()
	for p in pos:
		var key := p.snapped(Vector3.ONE * 0.002)
		if not ids.has(key):
			ids[key] = ids.size()
		id_of.append(ids[key])
	var up := PackedInt32Array(range(ids.size()))
	var root := func(k: int) -> int:
		while up[k] != k:
			k = up[k]
		return k
	for t in range(0, idx.size(), 3):
		var a: int = root.call(id_of[idx[t]])
		for q in [1, 2]:
			var b: int = root.call(id_of[idx[t + q]])
			if a != b:
				up[maxi(a, b)] = mini(a, b)
				a = mini(a, b)
	var out := {}
	for t in range(0, idx.size(), 3):
		var a: int = root.call(id_of[idx[t]])
		if not out.has(a):
			out[a] = []
		(out[a] as Array).append_array([idx[t], idx[t + 1], idx[t + 2]])
	return out.values()


## Zylinder (steht aufrecht) der Länge nach auf z legen.
static func along_z(mesh: PrimitiveMesh) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.append_from(mesh, 0, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
	return st.commit()
