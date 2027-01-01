class_name Wakeboard
extends Node3D
## Twin-Tip-Cable-Wakeboard mit zwei Bindungsschuhen.
## Brettkoordinaten: Länge entlang Z (Nose = -Z, dort steht der vordere Fuß), quer X, oben +Y.
## Unterkante der Brettmitte liegt bei y = 0.
##  * Umriss: fast parallele Kanten, eckige Spitzen mit runden Ecken
##  * durchgehender Rocker (Aufbiegung zu den Spitzen), Kanten dünner als die Mitte
##  * Grafik per Shader (Oberseite schwarz mit Zeitungscollage, Unterseite creme)
##  * Bindungen: hohe Schuhe aus assets/board/boot.glb (tools/board/build_boot.py)

const LENGTH := 1.49           # 149er Board
const HALF_W := 0.22           # halbe Breite in der Mitte (Seitenverhältnis wie auf dem Foto)
# Umriss, gemessen am Produktfoto: (Abstand vom Brettende, halbe Breite), Bezugsmaß 1.42 × 0.43 m;
# wird auf LENGTH/HALF_W skaliert. Das Brett wird zu den Spitzen schmaler und endet in einem flachen Bogen.
const OUTLINE_LEN := 1.42
const OUTLINE_HALF_W := 0.215
const OUTLINE := [
	[0.0, 0.0235], [0.003, 0.042], [0.007, 0.063], [0.014, 0.0865], [0.021, 0.1025],
	[0.028, 0.1167], [0.042, 0.1377], [0.055, 0.1428], [0.083, 0.1503], [0.111, 0.1579],
	[0.139, 0.1638], [0.208, 0.1772], [0.277, 0.1881], [0.416, 0.2041], [0.555, 0.2125],
	[0.71, 0.215],
]
# Foto-Texturen von Ober- und Unterseite (tools/board/make_texture.gd). Foto/Logo © Slingshot,
# nicht unter MIT. Fehlen sie, zeichnet der Shader ein eigenes Design.
const BOTTOM_TEX := "res://assets/board/bottom.png"
const TOP_TEX := "res://assets/board/top.png"
const ROCKER := 0.068          # Aufbiegung an den Spitzen
const THICK := 0.016           # Dicke in der Mitte
const STANCE := 0.27           # halber Abstand der Bindungen
const DUCK := 0.157            # Bindungswinkel ±9° (Zehen leicht nach außen)
const ANKLE := 0.12            # Knöchel über der Unterkante der Bindung
const BOOT_CENTER := 0.063     # Schuhmitte liegt so weit vor dem Knöchel (Schuh 35 cm lang)
const BOOT_PATH := "res://assets/board/boot.glb"
## Bindungen zur Auswahl (Einstellung „boots“): 0 = gebauter Schuh in Brettfarben (BOOT_PATH), 1 = KI-Modell schwarz
## (Rodin, tools/character/prep_ki_teile.py; gleiche Achsen und gleicher Ursprung wie BOOT_PATH, eigene Textur)
const BOOTS := [BOOT_PATH, "res://assets/board/boot_ki.glb"]
## Schaftmitte: jedes Schuh-Modell wird beim Laden so verschoben, dass die Mitte seiner Schaft-Öffnung (Querschnitt
## SHAFT_TOP_FROM..SHAFT_TOP_TO unter dem oberen Rand) genau um das Schienbein steht – egal wie das Modell gebaut ist,
## gilt automatisch für jede neue Bindung in BOOTS. Nur Optik, Füße/Knöchel bleiben.
const SHAFT_TOP_FROM := 0.06
const SHAFT_TO_TOP := 0.02
## Lage des Schienbeins am Schaftrand gegenüber dem Ursprung (Knöchel), Modellraum (+Z = zur Ferse); vom Nutzer per
## Auge eingestellt (gebauter Schuh 2 cm nach hinten, KI-Schuh 2,5 cm nach vorne und 1 cm zur Seite = beide mittig)
const SHIN_AT_RIM := Vector3(0.0, 0.0, 0.017)
static var _shaft_cache := {}           # Pfad -> Versatz im Modellraum

const NZ := 120
const NX := 20


static func half_width(z: float) -> float:
	var d := (LENGTH * 0.5 - absf(z)) * OUTLINE_LEN / LENGTH
	var sw := HALF_W / OUTLINE_HALF_W
	for k in range(1, OUTLINE.size()):
		var b: Array = OUTLINE[k]
		if d <= b[0]:
			var a: Array = OUTLINE[k - 1]
			return lerpf(a[1], b[1], (d - a[0]) / (b[0] - a[0])) * sw
	return HALF_W


static func rocker(z: float) -> float:
	return ROCKER * pow(absf(z) / (LENGTH * 0.5), 2.2)


## Oberseite: zu den Kanten und Spitzen hin dünner.
static func top_y(x: float, z: float) -> float:
	var e := absf(x) / maxf(half_width(z), 0.01)
	var a := absf(z) / (LENGTH * 0.5)
	return rocker(z) + THICK * (1.0 - 0.6 * pow(e, 6.0)) * (1.0 - 0.45 * pow(a, 4.0))


## Schuhrichtung (Zehen) auf dem Brett: zur Brust des Fahrers (+X), gedreht um den Duck-Winkel.
static func toe_dir(front: bool) -> Vector3:
	return Basis(Vector3.UP, foot_yaw(front)) * Vector3.RIGHT


## Unterkante der Bindung unter dem Knöchel (Brettkoordinaten). Der Schuh ist auf dem Brett
## zentriert, damit er vorne und hinten nicht übersteht (je gut 3 cm Luft zur Kante).
static func boot_origin(front: bool) -> Vector3:
	var s := -STANCE if front else STANCE
	var o := Vector3(0.0, 0.0, s) - toe_dir(front) * BOOT_CENTER
	o.y = top_y(o.x, o.z)
	return o


## Knöchel des vorderen/hinteren Fußes (Brettkoordinaten).
static func ankle_local(front: bool) -> Vector3:
	return boot_origin(front) + Vector3(0.0, ANKLE, 0.0)


## Fußdrehung auf dem Brett relativ zur Fahrerausrichtung (Duck-Stance).
static func foot_yaw(front: bool) -> float:
	return DUCK if front else -DUCK


## Durchbiegung beim Press (nur Optik): das Brett ist zwischen den Bindungen steif, gebogen wird nur die Flex-Zone zwischen
## Bindung und gedrücktem Ende (FLEX_FROM..FLEX_TO, Abstand von der Mitte), dahinter läuft das Ende gerade aus.
## bend = (Winkel des Endes gegen die Mitte in rad, +1/-1 = gedrücktes Ende bei +Z/-Z). Gleiche Rechnung in wakeboard.gdshader.
const FLEX_FROM := 0.33
const FLEX_TO := 0.6


## Höhe der Unterseite im Abstand s von der Mitte zum gedrückten Ende.
static func bent_bottom(angle: float, s: float) -> float:
	var d := maxf(s - FLEX_FROM, 0.0)
	var l := FLEX_TO - FLEX_FROM
	return rocker(s) + tan(angle) * (d * d / (2.0 * l) if d < l else d - l * 0.5)


var _board_mat: ShaderMaterial

func set_bend(bend: Vector2) -> void:
	_board_mat.set_shader_parameter("bend", Vector2(tan(bend.x), bend.y))


var _boots: Array[Dictionary] = []    # je Schuh: Knoten, vorne?, Meshes (für flex)
const FLEX_MAX := 0.6                 # rad: weiter knickt der Schaft nicht

static var _mesh_cache: ArrayMesh      # Form ist bei allen Brettern gleich -> ein Mesh für alle


## design: Eintrag aus BoardLibrary (Muster und Farben); leer = Design 0.
func _init(design: Dictionary = {}) -> void:
	if design.is_empty():
		design = BoardLibrary.design(0)
	var mi := MeshInstance3D.new()
	if _mesh_cache == null:
		_mesh_cache = _build_mesh()
	mi.mesh = _mesh_cache
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/wakeboard.gdshader")
	mat.set_shader_parameter("half_len", LENGTH * 0.5)
	mat.set_shader_parameter("half_w", HALF_W)
	for side: String in ["top", "bottom"]:
		var style: int = design.get(side + "_style", 0)
		mat.set_shader_parameter(side + "_style", style)
		for k: String in ["a", "b", "c"]:
			if design.has(side + "_" + k):
				mat.set_shader_parameter(side + "_" + k, design[side + "_" + k])
		# Foto-Texturen gehören zum Zeitungs-Design (Stil 0)
		var path := BOTTOM_TEX if side == "bottom" else TOP_TEX
		if style == 0 and ResourceLoader.exists(path):
			mat.set_shader_parameter(side + "_tex", load(path))
			mat.set_shader_parameter("use_" + side + "_tex", true)
	mi.material_override = mat
	mat.set_shader_parameter("flex_zone", Vector2(FLEX_FROM, FLEX_TO))
	_board_mat = mat
	add_child(mi)
	var boot_id := clampi(int(design.get("boots", 0)), 0, BOOTS.size() - 1)
	var boot_path: String = BOOTS[boot_id]
	if ResourceLoader.exists(boot_path):
		var scene: PackedScene = load(boot_path)
		var panel: Material
		if design.has("boot_panel"):
			panel = _boot_mat(design["boot_panel"], 0.75)
		else:
			panel = _camo_mat(design.get("camo", []))
		var upper: Material = _boot_mat(design["boot_upper"], 0.7) if design.has("boot_upper") else null
		var accent: Material = _boot_mat(design["boot_accent"], 0.55) if design.has("boot_accent") else null
		var shaft := _shaft_offset(boot_path, scene)
		for front: bool in [true, false]:
			var boot: Node3D = scene.instantiate()
			# Schuh-Zehen zeigen im Modell nach -Z; hier zur Brust des Fahrers (+X), plus Duck-Winkel
			boot.transform = Transform3D(Basis(Vector3.UP, -PI * 0.5 + foot_yaw(front)), boot_origin(front)) \
				* Transform3D(Basis.IDENTITY, -shaft)
			add_child(boot)
			_style_boot(boot, {"camo": panel, "olive": upper, "orange": accent})
			var parts: Array[MeshInstance3D] = []
			_flexible(boot, parts)
			_boots.append({"node": boot, "front": front, "meshes": parts})


## Mitte des Schafts eines Schuh-Modells (waagrecht, Modellraum; Ursprung = unter dem Knöchel), je Modell einmal
## gemessen: Mitte der Ausdehnung aller Punkte im Band unter dem oberen Schaftrand, minus SHIN_AT_RIM.
static func _shaft_offset(path: String, scene: PackedScene) -> Vector3:
	if _shaft_cache.has(path):
		return _shaft_cache[path]
	var root: Node3D = scene.instantiate()
	var pts := PackedVector3Array()
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var e: Array = stack.pop_back()
		var n: Node = e[0]
		var xf: Transform3D = e[1]
		if n is Node3D and n != root:
			xf = xf * (n as Node3D).transform
		if n is MeshInstance3D and (n as MeshInstance3D).mesh:
			var m := (n as MeshInstance3D).mesh
			for si in m.get_surface_count():
				for v: Vector3 in m.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]:
					pts.append(xf * v)
		for c in n.get_children():
			stack.append([c, xf])
	root.free()
	var top := -INF
	for p in pts:
		top = maxf(top, p.y)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in pts:
		if p.y >= top - SHAFT_TOP_FROM and p.y <= top - SHAFT_TO_TOP:
			lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.z))
			hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.z))
	var off := Vector3.ZERO
	if lo.x <= hi.x:
		var c := (lo + hi) * 0.5
		off = Vector3(c.x, 0.0, c.y) - SHIN_AT_RIM
	print("BINDUNG Schaftmitte %s: %.3f / %.3f" % [path.get_file(), off.x, off.z])
	_shaft_cache[path] = off
	return off


## Materialien der Bindungen, gemeinsam für alle Bretter: gleiche Schuhe mit gleichem Material zeichnet Godot am Desktop von selbst in einem
## Aufruf (Instancing). Der Knick am Knöchel steht je Schuh in Instanz-Werten, darum nie an diesen Materialien etwas je Brett ändern.
static var _mats := {}


## Schuh-Material: beidseitig (man sieht oben in den Schaft hinein).
static func _boot_mat(color: Color, rough: float) -> StandardMaterial3D:
	var key := [color, rough]
	if not _mats.has(key):
		var m := Util.mat(color, rough)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats[key] = m
	return _mats[key]


static func _camo_mat(colors: Array) -> ShaderMaterial:
	var key := ["camo", colors]
	if not _mats.has(key):
		var camo := ShaderMaterial.new()
		camo.shader = load("res://shaders/camo.gdshader")
		for i in colors.size():
			camo.set_shader_parameter("c%d" % (i + 1), colors[i])
		_mats[key] = camo
	return _mats[key]


## Bindungsfarben: Materialien des Schuh-Modells nach Namen ersetzen (null = Original lassen).
func _style_boot(n: Node, by_name: Dictionary) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m == null:
				continue
			for prefix: String in by_name:
				if m.resource_name.begins_with(prefix) and by_name[prefix] != null:
					mi.set_surface_override_material(i, by_name[prefix])
	for c in n.get_children():
		_style_boot(c, by_name)


## Alle Schuh-Materialien gegen Varianten mit Knöchel-Knick tauschen (boot.gdshader / camo).
func _flexible(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		out.append(mi)
		for i in mi.mesh.get_surface_count():
			var m := mi.get_surface_override_material(i)
			if m == null:
				m = mi.mesh.surface_get_material(i)
			if m is BaseMaterial3D:      # gebauter Schuh: StandardMaterial3D, KI-Bindung (glTF mit ORM): ORMMaterial3D
				if not _mats.has(m):
					var bm := m as BaseMaterial3D
					var sm := ShaderMaterial.new()
					sm.shader = load("res://shaders/boot.gdshader")
					sm.set_shader_parameter("albedo", bm.albedo_color)
					if bm.albedo_texture:
						sm.set_shader_parameter("albedo_tex", bm.albedo_texture)
					sm.set_shader_parameter("roughness", bm.roughness)
					sm.set_shader_parameter("metallic", bm.metallic)
					if bm.normal_enabled and bm.normal_texture:
						sm.set_shader_parameter("normal_tex", bm.normal_texture)
						sm.set_shader_parameter("use_normal", true)
					if m is ORMMaterial3D and (m as ORMMaterial3D).orm_texture:
						sm.set_shader_parameter("orm_tex", (m as ORMMaterial3D).orm_texture)
						sm.set_shader_parameter("use_orm", true)
					_mats[m] = sm
				mi.set_surface_override_material(i, _mats[m])
	for c in n.get_children():
		_flexible(c, out)


## Schäfte der Bindungen folgen den Schienbeinen: Richtung Knöchel -> Knie (Welt) für
## vorderen und hinteren Fuß. Die Sohle bleibt flach auf dem Brett, geknickt wird am Knöchel.
func flex(shin_front: Vector3, shin_back: Vector3) -> void:
	for b: Dictionary in _boots:
		var shin: Vector3 = shin_front if b["front"] else shin_back
		var ankle := global_transform * ankle_local(b["front"])
		var up := global_basis.y.normalized()
		var dir := shin.normalized()
		var axis := up.cross(dir)
		var ang := minf(asin(clampf(axis.length(), 0.0, 1.0)), FLEX_MAX) if up.dot(dir) > 0.0 else FLEX_MAX
		for mi: MeshInstance3D in b["meshes"]:
			var inv := mi.global_transform.affine_inverse()
			var ax := (inv.basis * axis).normalized() if axis.length() > 0.001 else Vector3.RIGHT
			mi.set_instance_shader_parameter("flex_pivot", inv * ankle)
			mi.set_instance_shader_parameter("flex_up", (inv.basis * up).normalized())
			mi.set_instance_shader_parameter("flex_rot", Vector4(ax.x, ax.y, ax.z, ang if axis.length() > 0.001 else 0.0))


# ---------------------------------------------------------------- Mesh

func _build_mesh() -> ArrayMesh:
	var top: Array[PackedVector3Array] = []
	var bot: Array[PackedVector3Array] = []
	for i in NZ:
		# an den Spitzen dichter (runder Abschluss)
		var z := LENGTH * 0.5 * sin(lerpf(-PI * 0.5, PI * 0.5, float(i) / (NZ - 1)))
		var w := half_width(z)
		var rt := PackedVector3Array()
		var rb := PackedVector3Array()
		for j in NX:
			var x := lerpf(-w, w, float(j) / (NX - 1))
			rt.append(Vector3(x, top_y(x, z), z))
			rb.append(Vector3(x, rocker(z), z))
		top.append(rt)
		bot.append(rb)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_grid(st, top, true, 0.0)
	_grid(st, bot, false, 1.0)
	# Kante rundherum (Umfang: Nose-Ende, rechte Kante, Tail-Ende, linke Kante)
	var ring: Array[Vector2i] = []
	for j in NX:
		ring.append(Vector2i(0, j))
	for i in range(1, NZ):
		ring.append(Vector2i(i, NX - 1))
	for j in range(NX - 2, -1, -1):
		ring.append(Vector2i(NZ - 1, j))
	for i in range(NZ - 2, 0, -1):
		ring.append(Vector2i(i, 0))
	st.set_color(Color(0.5, 0, 0))
	for k in ring.size():
		var a := ring[k]
		var b := ring[(k + 1) % ring.size()]
		var ta := top[a.x][a.y]
		var tb := top[b.x][b.y]
		var ba := bot[a.x][a.y]
		var bb := bot[b.x][b.y]
		var t := tb - ta
		var n := Vector3(t.z, 0.0, -t.x).normalized()
		if n.dot(Vector3(ta.x, 0.0, ta.z)) < 0.0:
			n = -n
		_quad(st, ta, tb, bb, ba, n, n)
	return st.commit()


## Fläche aus einem Gitter; Normalen aus den Nachbarpunkten (glatt).
func _grid(st: SurfaceTool, g: Array[PackedVector3Array], up: bool, part: float) -> void:
	st.set_color(Color(part, 0, 0))
	var normals: Array[PackedVector3Array] = []
	for i in NZ:
		var row := PackedVector3Array()
		for j in NX:
			var dx := g[i][mini(j + 1, NX - 1)] - g[i][maxi(j - 1, 0)]
			var dz := g[mini(i + 1, NZ - 1)][j] - g[maxi(i - 1, 0)][j]
			var n := dz.cross(dx).normalized()
			row.append(n if up else -n)
		normals.append(row)
	for i in NZ - 1:
		for j in NX - 1:
			_quad(st, g[i][j], g[i][j + 1], g[i + 1][j + 1], g[i + 1][j],
				normals[i][j], normals[i + 1][j + 1], [normals[i][j], normals[i][j + 1], normals[i + 1][j + 1], normals[i + 1][j]])


## Viereck als zwei Dreiecke, Windung passend zur gewünschten Normalen (Godot: Vorderseite im Uhrzeigersinn).
func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n_ref: Vector3, _n2: Vector3, ns: Array = []) -> void:
	var pts := [a, b, c, d]
	var nrm: Array = ns if ns.size() == 4 else [n_ref, n_ref, n_ref, n_ref]
	var order := [0, 1, 2, 0, 2, 3]
	if (b - a).cross(c - a).dot(n_ref) > 0.0:
		order = [0, 2, 1, 0, 3, 2]
	for k: int in order:
		st.set_normal(nrm[k])
		st.add_vertex(pts[k])
