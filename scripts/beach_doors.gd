class_name BeachDoors
extends Node3D
## Bewegliche Türen am Strand (nur Strand-Modus): die beiden Komposttoiletten und die Schwingtüren am Männer-Pissoir (pipiboxen).
## Im Blender-Master und beim Fahren sind die Boxen ein einziges Netz. Beim Betreten des Strands löst setup() die Türblätter nach ihrer
## Lage heraus (Maße wie toilette() und pissoir() in tools/strand/build_pipiboxen.py – dort geändert, hier nachziehen), restore()
## setzt das alte Netz wieder ein. Die vordere Toilette ist im Modell innen leer: sie bekommt die Einrichtung der hinteren, offenen.
## Koordinaten der Boxen wie im Bauskript: x nach rechts, y nach hinten, z hoch.

const KIND := "pipiboxen"
const WC := [2.65, 5.17]             # x der beiden Toiletten (die zweite steht im Modell offen)
const WC_W := 1.12
const HINGE := 0.80                  # Achse der Toilettentür ab linker Ecke
const WIDE := 97.0                   # Grad, so weit steht die Tür im Modell offen
const PIS_W := 1.15
const SWING := 82.0                  # Schwingtüren
const TIME := 0.75                   # s zum Öffnen und Schließen

var doors: Array[Dictionary] = []    # {at, open, k, leaves: [{node, angle, shape}]}
var _walk: BeachWalk
var _xf := Transform3D.IDENTITY
var _old: Array = []                 # [MeshInstance3D, altes Netz]


func setup(walk: BeachWalk) -> void:
	_walk = walk
	var rows := BeachProps.items(KIND)
	if rows.is_empty():
		return
	_xf = BeachProps.place(rows[0])
	# Türblätter: Achse (x, y), Grad offen, Punkte dieser Tür
	var sets: Array = [[], [], [], []]
	for mi: MeshInstance3D in walk.game.beach.find_children("Strand_pipiboxen*", "MeshInstance3D", true, false):
		if not mi.has_meta(BeachProps.NO_COLLIDE):
			_split(mi, sets)
	if _old.is_empty():
		push_error("Türen der Pipi-Boxen nicht gefunden")
		return
	var mat: Material = (_old[0][0] as MeshInstance3D).material_override
	for i in 2:
		var x: float = WC[i]
		_door(Vector3(x + 0.44, 0.0, 1.0), i == 1, [_leaf(sets[i], Vector2(x + HINGE, 0.010), WIDE, mat)])
	_door(Vector3(PIS_W * 0.5, 0.0, 1.0), false, [_leaf(sets[2], Vector2(0.085, 0.035), -SWING, mat), _leaf(sets[3], Vector2(PIS_W - 0.085, 0.035), SWING, mat)])


func restore() -> void:
	for o: Array in _old:
		if is_instance_valid(o[0]):
			(o[0] as MeshInstance3D).mesh = o[1]
	_old.clear()


## Punkt im Bauskript -> Welt.
func at(x: float, y: float, z: float) -> Vector3:
	return _xf * Vector3(x, z, -y)


## Sitzplätze auf den beiden Toiletten (für BeachActions).
func seats() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if doors.is_empty():
		return out
	var dir := _xf.basis.z
	for x: float in WC:
		out.append({"pos": at(x + WC_W * 0.5, 0.82, 0.16), "yaw": atan2(dir.x, dir.z), "seat": 0.467, "feet": 0.36, "lean": 0.02, "vor": 0.12, "boden": 0.0})
	return out


## gast: jemand anderes geht hindurch (ToiletTrip) – leiser, je weiter weg, und ohne Vibration
func toggle(d: Dictionary, gast := false) -> void:
	d["open"] = not d["open"]
	d["gast"] = gast
	_sound(d, 0.9 if d["open"] else 0.7, -20.0, 10, 0.1)


func _sound(d: Dictionary, pitch: float, db: float, ms: int, rumble: float) -> void:
	if not d.get("gast", false):
		_walk.tap(pitch, db, ms, rumble)
		return
	var far := _walk._body.global_position.distance_to(d["at"])
	if far < 25.0:
		(_walk.game.sfx as Sfx).tap(pitch, db - 20.0 * log(maxf(far / 1.5, 1.0)) / log(10.0))


func _process(delta: float) -> void:
	for d in doors:
		var goal := 1.0 if d["open"] else 0.0
		if d["k"] != goal:
			d["k"] = move_toward(d["k"], goal, delta / TIME)
			d["solid"] = false
			for l: Dictionary in d["leaves"]:
				(l["node"] as Node3D).rotation.y = deg_to_rad(l["angle"]) * smoothstep(0.0, 1.0, d["k"])
				(l["shape"] as CollisionShape3D).disabled = true
			if d["k"] == goal and goal == 0.0:
				_sound(d, 0.55, -13.0, 15, 0.2)          # fällt zu
		elif not d["solid"] and not _blocked(d):          # erst wieder fest, wenn man nicht mehr im Türblatt steht
			d["solid"] = true
			for l: Dictionary in d["leaves"]:
				(l["shape"] as CollisionShape3D).disabled = false


func _blocked(d: Dictionary) -> bool:
	for l: Dictionary in d["leaves"]:
		var p := (l["node"] as Node3D).to_local(_walk._body.global_position)
		var box: AABB = l["box"]
		if Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(BeachWalk.RADIUS + 0.03).has_point(Vector2(p.x, p.z)):
			return true
	return false


# ---------------------------------------------------------------- Netz zerlegen

func _door(p: Vector3, open: bool, leaves: Array) -> void:
	for l: Dictionary in leaves:
		(l["node"] as Node3D).rotation.y = deg_to_rad(l["angle"]) if open else 0.0
	doors.append({"at": at(p.x, p.y, p.z), "open": open, "k": 1.0 if open else 0.0, "solid": true, "leaves": leaves})


## Türblatt aus Dreiecken in Boxen-Koordinaten (Godot-Achsen: x, z = hoch, −y), geschlossen.
func _leaf(tris: Array, hinge: Vector2, angle: float, mat: Material) -> Dictionary:
	var axis := Node3D.new()
	axis.transform = _xf * Transform3D(Basis.IDENTITY, Vector3(hinge.x, 0.0, -hinge.y))
	add_child(axis)
	var node := Node3D.new()
	axis.add_child(node)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v: Array in tris:
		st.set_normal(v[1])
		st.set_uv(v[2])
		st.set_tangent(v[3])
		st.add_vertex((v[0] as Vector3) - Vector3(hinge.x, 0.0, -hinge.y))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	node.add_child(mi)
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	body.collision_layer = BeachWalk.LAYER
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := mi.mesh.create_trimesh_shape()
	shape.backface_collision = true
	col.shape = shape
	body.add_child(col)
	node.add_child(body)
	return {"node": node, "angle": angle, "shape": col, "box": mi.get_aabb()}


## Türen, Einrichtung und Rest trennen. sets: Eckpunkte [Lage, Normale, UV, Tangente] je Türblatt.
func _split(mi: MeshInstance3D, sets: Array) -> void:
	var arr := mi.mesh.surface_get_arrays(0)
	var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nor: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var tan := PackedFloat32Array()
	if arr[Mesh.ARRAY_TANGENT] != null:
		tan = arr[Mesh.ARRAY_TANGENT]
	var idx := PackedInt32Array()
	if arr[Mesh.ARRAY_INDEX] != null:
		idx = arr[Mesh.ARRAY_INDEX]
	if idx.is_empty():
		idx.resize(pos.size())
		for i in pos.size():
			idx[i] = i
	var inv := _xf.affine_inverse() * mi.global_transform
	var rest: Array = []
	var before := [sets[0].size(), sets[1].size(), sets[2].size(), sets[3].size()]
	for t in range(0, idx.size(), 3):
		var tri: Array = []
		for k in 3:
			var i := idx[t + k]
			var ta := Vector3(tan[i * 4], tan[i * 4 + 1], tan[i * 4 + 2]) if not tan.is_empty() else Vector3.RIGHT
			ta = inv.basis * ta
			tri.append([inv * pos[i], (inv.basis * nor[i]).normalized(), uvs[i], Plane(ta, tan[i * 4 + 3] if not tan.is_empty() else 1.0)])
		_sort(tri, rest, sets)
	if before == [sets[0].size(), sets[1].size(), sets[2].size(), sets[3].size()]:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var out := inv.affine_inverse()
	for v: Array in rest:
		var ta: Plane = v[3]
		st.set_normal((out.basis * (v[1] as Vector3)).normalized())
		st.set_uv(v[2])
		st.set_tangent(Plane(out.basis * ta.normal, ta.d))
		st.add_vertex(out * (v[0] as Vector3))
	st.index()
	_old.append([mi, mi.mesh])
	mi.mesh = st.commit()


## Liegen alle Ecken im Bereich (x0, x1, y0, y1, z0, z1; Koordinaten des Bauskripts)?
static func _within(tri: Array, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> bool:
	for v: Array in tri:
		var p: Vector3 = v[0]
		if p.x < x0 or p.x > x1 or -p.z < y0 or -p.z > y1 or p.y < z0 or p.y > z1:
			return false
	return true


static func _moved(tri: Array, xf: Transform3D) -> Array:
	return tri.map(func(v: Array) -> Array: return [xf * (v[0] as Vector3), xf.basis * (v[1] as Vector3), v[2], Plane(xf.basis * (v[3] as Plane).normal, (v[3] as Plane).d)])


## Rückseite zu einer Vorderfläche (im Modell fehlt sie, wo man sie nie sah).
static func _back(tri: Array, y: float) -> Array:
	var out: Array = []
	for k: int in [0, 2, 1]:
		var v: Array = tri[k]
		out.append([Vector3(v[0].x, v[0].y, -y), -(v[1] as Vector3), v[2], v[3]])
	return out


func _sort(tri: Array, rest: Array, sets: Array) -> void:
	# vordere Toilette: Tür zu
	var x: float = WC[0]
	if _within(tri, x + 0.08, x + 1.04, 0.0345, 0.0355, 0.0, 2.3) or _within(tri, x + 0.08, x + 1.04, 0.08, 1.16, 1.895, 1.905):
		return                                   # schwarze Fläche hinter der Tür und dunkle Decke: jetzt sieht man hinein
	var front := _within(tri, x + 0.08, x + 1.04, 0.0095, 0.0105, 0.17, 2.21)
	if _within(tri, x + 0.0695, x + 0.83, -0.03, 0.0345, 0.175, 2.21) and not _within(tri, x + 0.803, x + 0.83, -1.0, 1.0, 0.0, 3.0):
		sets[0].append_array(tri)
		if front:
			sets[0].append_array(_back(tri, 0.034))
		return
	if front:
		rest.append_array(_back(tri, 0.034))     # schmales festes Brett neben der Tür
	# hintere Toilette: Türblatt steht offen, zurückgedreht wird sortiert
	x = WC[1]
	var axis := Vector3(x + HINGE, 0.0, -0.010)
	var shut := Transform3D(Basis.IDENTITY, axis) * Transform3D(Basis(Vector3.UP, deg_to_rad(-WIDE)), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -axis)
	var turned := _moved(tri, shut)
	if _within(turned, x + 0.0695, x + 0.87, -0.03, 0.0765, 0.175, 2.21):
		sets[1].append_array(turned)
		return
	# ihre Einrichtung auch in die vordere (ohne die Seitenwände, die sind dort schon da)
	if _within(tri, x + 0.0499, x + WC_W - 0.0499, 0.089, 1.1505, 0.099, 2.21) \
			and not _within(tri, x + 0.049, x + 0.0505, -1.0, 3.0, 0.0, 3.0) and not _within(tri, x + WC_W - 0.0505, x + WC_W - 0.049, -1.0, 3.0, 0.0, 3.0):
		rest.append_array(_moved(tri, Transform3D(Basis.IDENTITY, Vector3(WC[0] - WC[1], 0.0, 0.0))))
	# Schwingtüren am Pissoir: das Schild geht über beide und wird in der Mitte geteilt; was am Pfosten sitzt, bleibt
	if _within(tri, 0.019, PIS_W - 0.019, -0.001, 0.0505, 0.5, 1.54) and not _within(tri, 0.0, 0.0885, -1.0, 1.0, 0.0, 3.0) \
			and not _within(tri, PIS_W - 0.0885, PIS_W, -1.0, 1.0, 0.0, 3.0):
		sets[2].append_array(_cut(tri, PIS_W * 0.5, -1.0))
		sets[3].append_array(_cut(tri, PIS_W * 0.5, 1.0))
		return
	rest.append_array(tri)


## Teil eines Dreiecks links (side −1) bzw. rechts (+1) von x = m, wieder als Dreiecke.
static func _cut(tri: Array, m: float, side: float) -> Array:
	var poly: Array = []
	for i in 3:
		var a: Array = tri[i]
		var b: Array = tri[(i + 1) % 3]
		var da := (float(a[0].x) - m) * side
		var db := (float(b[0].x) - m) * side
		if da >= 0.0:
			poly.append(a)
		if (da > 0.0 and db < 0.0) or (da < 0.0 and db > 0.0):
			var t := da / (da - db)
			poly.append([(a[0] as Vector3).lerp(b[0], t), a[1], (a[2] as Vector2).lerp(b[2], t), a[3]])
	var out: Array = []
	for i in range(1, poly.size() - 1):
		out.append_array([poly[0], poly[i], poly[i + 1]])
	return out
