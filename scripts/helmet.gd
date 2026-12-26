class_name Helmet
extends Node3D
## Wakeboard-Helm (Skate-Form): Schale mit Innenpolster und Rand, Ohrpolster, Kinnriemen.
## Zweifarbig, in der Mitte von vorne nach hinten geteilt: links gelb, rechts grün.
## Grafik (Teilung, Logo-Felder ohne Schrift, Lüftungslöcher, Nieten) aus shaders/helmet.gdshader.
## Koordinaten wie das Skelett in Ruhepose: +Y oben, +Z vorne (Gesicht), +X links vom Fahrer.
## Ursprung = Kopf-Knochen; die Schale sitzt etwas darüber (CENTER).

const CENTER := Vector3(0.0, 0.07, 0.015)
const OUTER := Vector3(0.116, 0.125, 0.138)    # Halbachsen außen (quer, hoch, längs)
const SHELL := 0.012                           # Dicke der Schale inkl. Polster
const N_AZ := 64                               # Unterteilung rundherum (Vielfaches von 4: Teilung exakt)
const N_EL := 18                               # Unterteilung Scheitel -> Rand


## Helm-Designs: nur Farben/Muster unterscheiden sich, die Form ist immer gleich.
## Design 0 = der gelb/grün geteilte Helm des Spielers.
const DESIGNS := [
	{"left": Color(0.93, 0.78, 0.08), "right": Color(0.18, 0.47, 0.12), "accent": Color(0.93, 0.78, 0.08), "pattern": 0},
	{"left": Color(0.92, 0.92, 0.9), "right": Color(0.1, 0.1, 0.11), "accent": Color(0.85, 0.12, 0.1), "pattern": 1},
	{"left": Color(0.08, 0.16, 0.42), "right": Color(0.08, 0.16, 0.42), "accent": Color(0.95, 0.95, 0.92), "pattern": 2},
	{"left": Color(0.95, 0.45, 0.1), "right": Color(0.95, 0.45, 0.1), "accent": Color(0.1, 0.1, 0.1), "pattern": 3},
	{"left": Color(0.1, 0.1, 0.11), "right": Color(0.1, 0.1, 0.11), "accent": Color(0.4, 0.4, 0.42), "pattern": 4, "gloss": 0.85},
	{"left": Color(0.85, 0.2, 0.45), "right": Color(0.2, 0.75, 0.85), "accent": Color(0.95, 0.95, 0.92), "pattern": 0},
	{"left": Color(0.35, 0.42, 0.2), "right": Color(0.35, 0.42, 0.2), "accent": Color(0.9, 0.82, 0.55), "pattern": 1, "gloss": 0.8},
	# KI-Modell (Rodin, aufbereitet mit tools/character/prep_ki_teile.py): fertiges Modell statt gebauter Schale
	{"left": Color(0.07, 0.07, 0.075), "right": Color(0.07, 0.07, 0.075), "model": "res://assets/characters/helmet_ki.glb"},
]

## Kinnriemen: am Kopf (Standard), abgelegt = offen und schlaff (Helm liegt auf der Oberseite), aufgehängt = geschlossen
## nach unten straff, der Helm hängt mit der Oberseite nach unten daran.
enum Strap { WORN, LOOSE, HANGING }

var design := 0


## Helm am Strand nach Modellname aus dem Blender-Master: "helm_3" abgelegt, "helm_3_haengend" aufgehängt.
static func for_beach(model: String) -> Helmet:
	return Helmet.new(int(model.get_slice("_", 1)), Strap.HANGING if model.ends_with("_haengend") else Strap.LOOSE)


func _init(design_id := 0, strap := Strap.WORN) -> void:
	design = posmod(design_id, DESIGNS.size())
	if strap != Strap.WORN:
		_soft_strap(strap)
	var model: String = DESIGNS[design].get("model", "")
	if model != "" and ResourceLoader.exists(model):
		add_child((load(model) as PackedScene).instantiate())   # schon in Kopf-Knochen-Achsen (Ursprung = Knochen)
		return
	var shell := MeshInstance3D.new()
	shell.mesh = _build_shell()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/helmet.gdshader")
	mat.set_shader_parameter("center", CENTER)
	mat.set_shader_parameter("radii", OUTER)
	var d: Dictionary = DESIGNS[design]
	mat.set_shader_parameter("color_left", d["left"])
	mat.set_shader_parameter("color_right", d["right"])
	mat.set_shader_parameter("color_accent", d["accent"])
	mat.set_shader_parameter("pattern", d["pattern"])
	mat.set_shader_parameter("gloss", d.get("gloss", 0.55))
	shell.material_override = mat
	add_child(shell)
	var black := Util.mat(Color(0.05, 0.05, 0.055), 0.8)
	# Ohrpolster: weiche schwarze Klappen unter dem seitlichen Rand
	for side: float in [-1.0, 1.0]:
		var pad := MeshInstance3D.new()
		var m := SphereMesh.new()
		m.radius = 0.5
		m.height = 1.0
		pad.mesh = m
		pad.material_override = black
		pad.position = CENTER + Vector3(side * 0.098, -0.085, -0.005)
		pad.rotation = Vector3(0.25, 0.0, side * 0.12)
		pad.scale = Vector3(0.022, 0.085, 0.075)
		add_child(pad)
		if strap != Strap.WORN:
			continue
		# Kinnriemen: vom Ohrpolster unter das Kinn
		var a := CENTER + Vector3(side * 0.09, -0.12, 0.01)
		var chin := Vector3(side * 0.02, -0.085, 0.105)
		Util.beam(self, a, chin, 0.006, black)
	if strap == Strap.WORN:
		Util.beam(self, Vector3(0.02, -0.085, 0.105), Vector3(-0.02, -0.085, 0.105), 0.007, black)


## Weiches Gurtband. Der Helm steht dabei auf dem Kopf, Schwerkraft zeigt also zur Oberseite (+Y).
func _soft_strap(strap: Strap) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if strap == Strap.HANGING:
		_band(st, [Vector3(0.094, 0.0, 0.03), Vector3(0.09, -0.06, 0.032), Vector3(0.066, -0.135, 0.035), Vector3(0.05, -0.152, 0.035),
			Vector3(0.0, -0.155, 0.035), Vector3(-0.05, -0.152, 0.035), Vector3(-0.066, -0.135, 0.035), Vector3(-0.09, -0.06, 0.032),
			Vector3(-0.094, 0.0, 0.03)], Vector3.BACK)
		_buckle(st, Vector3(0.079, -0.098, 0.034), Vector3(-0.3, -1.0, 0.0))
	else:
		# eine Seite fällt in den Helm und liegt innen auf, die andere hängt außen über den Rand
		_band(st, [Vector3(0.094, 0.0, 0.03), Vector3(0.09, -0.045, 0.032), Vector3(0.076, -0.058, 0.036), Vector3(0.064, -0.03, 0.04),
			Vector3(0.07, 0.04, 0.046), Vector3(0.072, 0.1, 0.05), Vector3(0.05, 0.142, 0.056), Vector3(0.018, 0.158, 0.05)], Vector3.BACK)
		_buckle(st, Vector3(0.018, 0.156, 0.05), Vector3(-1.0, 0.15, -0.2))
		_band(st, [Vector3(-0.094, 0.0, 0.03), Vector3(-0.1, -0.045, 0.034), Vector3(-0.112, -0.058, 0.038), Vector3(-0.123, -0.035, 0.043),
			Vector3(-0.124, 0.02, 0.05), Vector3(-0.123, 0.06, 0.058), Vector3(-0.119, 0.085, 0.064)], Vector3.BACK)
		_buckle(st, Vector3(-0.119, 0.088, 0.065), Vector3(0.1, 1.0, 0.2))
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Util.mat(Color(0.05, 0.05, 0.055), 0.8)
	add_child(mi)


## Flaches Band (18 mm breit in Richtung wide, 2 mm dick) weich durch die Punkte.
static func _band(st: SurfaceTool, pts: Array[Vector3], wide: Vector3) -> void:
	var line: Array[Vector3] = []
	for i in pts.size() - 1:
		for k in 5:
			line.append(pts[i].cubic_interpolate(pts[i + 1], pts[maxi(i - 1, 0)], pts[mini(i + 2, pts.size() - 1)], k / 5.0))
	line.append(pts[-1])
	var rings: Array[PackedVector3Array] = []
	for i in line.size():
		var t := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
		var n := t.cross(wide).normalized()
		var w := n.cross(t).normalized() * 0.009
		n *= 0.001
		rings.append(PackedVector3Array([line[i] - w - n, line[i] + w - n, line[i] + w + n, line[i] - w + n]))
	_tube(st, rings)


static func _buckle(st: SurfaceTool, at: Vector3, along: Vector3) -> void:
	var t := along.normalized()
	var n := t.cross(Vector3.BACK).normalized()
	var w := n.cross(t).normalized() * 0.012
	n *= 0.004
	var rings: Array[PackedVector3Array] = []
	for d: float in [-0.018, 0.018]:
		var p := at + t * d
		rings.append(PackedVector3Array([p - w - n, p + w - n, p + w + n, p - w + n]))
	_tube(st, rings)


static func _tube(st: SurfaceTool, rings: Array[PackedVector3Array]) -> void:
	st.set_smooth_group(-1)
	for i in rings.size() - 1:
		for k in 4:
			var a := rings[i][k]
			var b := rings[i][(k + 1) % 4]
			var c := rings[i + 1][(k + 1) % 4]
			var d := rings[i + 1][k]
			for p: Vector3 in [a, c, b, a, d, c]:
				st.add_vertex(p)
	for e: PackedVector3Array in [rings[0], PackedVector3Array([rings[-1][3], rings[-1][2], rings[-1][1], rings[-1][0]])]:
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(e[k])


## Rand der Schale (y relativ zu CENTER) abhängig vom Winkel rundherum (0 = vorne):
## vorne über der Stirn, an den Seiten über den Ohren tiefer, hinten am tiefsten.
static func rim_y(az: float) -> float:
	var c := cos(az)
	var s := sin(az)
	return lerpf(-0.012, -0.068, (1.0 - c) * 0.5) - 0.014 * s * s


static func _point(radii: Vector3, az: float, polar: float) -> Vector3:
	return CENTER + Vector3(radii.x * sin(polar) * sin(az), radii.y * cos(polar), radii.z * sin(polar) * cos(az))


func _build_shell() -> ArrayMesh:
	var inner_r := OUTER - Vector3.ONE * SHELL
	var outer: Array[PackedVector3Array] = []
	var inner: Array[PackedVector3Array] = []
	for i in N_AZ + 1:
		var az := TAU * float(i) / N_AZ
		var ro := PackedVector3Array()
		var ri := PackedVector3Array()
		var pr_o := acos(clampf(rim_y(az) / OUTER.y, -1.0, 1.0))
		var pr_i := acos(clampf(rim_y(az) / inner_r.y, -1.0, 1.0))
		for j in N_EL + 1:
			var t := float(j) / N_EL
			ro.append(_point(OUTER, az, t * pr_o))
			ri.append(_point(inner_r, az, t * pr_i))
		outer.append(ro)
		inner.append(ri)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_surface(st, outer, OUTER, 0.0, false)
	_surface(st, inner, inner_r, 1.0, true)
	# Rand: Außen- und Innenkante verbinden
	st.set_color(Color(0.5, 0, 0))
	for i in N_AZ:
		var a := outer[i][N_EL]
		var b := outer[i + 1][N_EL]
		var c := inner[i + 1][N_EL]
		var d := inner[i][N_EL]
		_tri(st, a, b, c, Vector3.DOWN)
		_tri(st, a, c, d, Vector3.DOWN)
	return st.commit()


func _surface(st: SurfaceTool, g: Array[PackedVector3Array], radii: Vector3, part: float, flip: bool) -> void:
	st.set_color(Color(part, 0, 0))
	for i in N_AZ:
		for j in N_EL:
			var q := [g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1]]
			for tri: Array in [[0, 1, 2], [0, 2, 3]]:
				var pts: Array[Vector3] = []
				for k: int in tri:
					pts.append(q[k])
				var n_ref := _normal(pts[0] + pts[1] + pts[2], radii)
				if flip:
					n_ref = -n_ref
				_tri(st, pts[0], pts[1], pts[2], n_ref, radii, flip)


## Ellipsoid-Normale an einem Punkt (glatte Schattierung).
static func _normal(p_sum: Vector3, radii: Vector3) -> Vector3:
	var p := p_sum / 3.0 - CENTER
	return Vector3(p.x / (radii.x * radii.x), p.y / (radii.y * radii.y), p.z / (radii.z * radii.z)).normalized()


## Dreieck mit Windung passend zur Normalen (Godot: Vorderseite im Uhrzeigersinn).
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n_ref: Vector3, radii := Vector3.ZERO, flip := false) -> void:
	var pts := [a, b, c]
	if (b - a).cross(c - a).dot(n_ref) > 0.0:
		pts = [a, c, b]
	for p: Vector3 in pts:
		var n := n_ref
		if radii != Vector3.ZERO:
			var q := p - CENTER
			n = Vector3(q.x / (radii.x * radii.x), q.y / (radii.y * radii.y), q.z / (radii.z * radii.z)).normalized()
			if flip:
				n = -n
		st.set_normal(n)
		st.add_vertex(p)
