class_name Helmet
extends Node3D
## Wakeboard-Helm (Skate-Form): eine Form für alle (assets/characters/helmet.glb aus tools/character/build_helm.py: Schale mit
## Lüftungslöchern, Polster, Nieten, Kinnriemen am Kinn anliegend). Designs = nur Farben und Muster (shaders/helmet.gdshader).
## Koordinaten wie das Skelett in Ruhepose: +Y oben, +Z vorne (Gesicht), +X links vom Fahrer. Ursprung = Kopf-Knochen.

const MODEL := "res://assets/characters/helmet.glb"
const TOP_DROP := 0.013        # Schale ist oben so viel flacher als die alte Form, für die Lagen am Strand gelten
## "left"/"right" = Farbfeld in der Auswahl, "colors" = Farben a–d des Musters.
const DESIGNS := [
	{"pattern": 1, "left": Color(0.95, 0.76, 0.05), "right": Color(0.1, 0.42, 0.16), "gloss": 0.3,
		"colors": [Color(0.95, 0.76, 0.05), Color(0.1, 0.42, 0.16), Color(0.04, 0.04, 0.05)]},
	{"pattern": 2, "left": Color(0.9, 0.9, 0.88), "right": Color(0.85, 0.12, 0.1), "gloss": 0.28,
		"colors": [Color(0.9, 0.9, 0.88), Color(0.85, 0.12, 0.1), Color(0.08, 0.1, 0.2)]},
	{"pattern": 4, "left": Color(0.05, 0.12, 0.3), "right": Color(0.2, 0.75, 0.8), "gloss": 0.35,
		"colors": [Color(0.05, 0.12, 0.3), Color(0.06, 0.38, 0.62), Color(0.2, 0.75, 0.8), Color(0.92, 0.96, 0.95)]},
	{"pattern": 3, "left": Color(0.04, 0.09, 0.4), "right": Color(0.7, 0.72, 0.74), "gloss": 0.27, "metal": 0.45,
		"motif": "res://assets/characters/helm_hecht.svg", "colors": [Color(0.04, 0.09, 0.4), Color(0.7, 0.72, 0.74)]},
	{"pattern": 7, "left": Color(0.09, 0.11, 0.13), "right": Color(0.4, 0.9, 0.75), "gloss": 0.5,
		"colors": [Color(0.09, 0.11, 0.13), Color(0.4, 0.9, 0.75), Color(1.0, 0.45, 0.2)]},
	{"pattern": 6, "left": Color(0.93, 0.93, 0.91), "right": Color(0.95, 0.2, 0.5), "gloss": 0.3,
		"colors": [Color(0.93, 0.93, 0.91), Color(0.95, 0.2, 0.5), Color(0.1, 0.7, 0.8), Color(1.0, 0.8, 0.1)]},
	{"pattern": 5, "left": Color(0.36, 0.4, 0.24), "right": Color(0.62, 0.56, 0.38), "gloss": 0.6,
		"colors": [Color(0.36, 0.4, 0.24), Color(0.2, 0.25, 0.15), Color(0.62, 0.56, 0.38), Color(0.1, 0.1, 0.08)]},
	{"pattern": 0, "left": Color(0.07, 0.07, 0.075), "right": Color(0.07, 0.07, 0.075), "gloss": 0.42,
		"colors": [Color(0.07, 0.07, 0.075)]},
]

## Kinnriemen: am Kopf (Standard), abgelegt = offen und schlaff (Helm liegt auf der Oberseite), aufgehängt = geschlossen
## nach unten straff, der Helm hängt mit der Oberseite nach unten daran.
enum Strap { WORN, LOOSE, HANGING }

var design := 0
const SANTA_HAT := 100         # kein Design: Zipfelmütze des Nikolaus-Kostüms (SantaHat)


## Kopfbedeckung der eigenen Figur: Helm oder die Mütze zum Kostüm.
static func worn(id: int) -> Node3D:
	return SantaHat.new() if id == SANTA_HAT else Helmet.new(id)


## Helm am Strand nach Modellname aus dem Blender-Master: "helm_3" abgelegt, "helm_3_haengend" aufgehängt.
static func for_beach(model: String) -> Helmet:
	return Helmet.new(int(model.get_slice("_", 1)), Strap.HANGING if model.ends_with("_haengend") else Strap.LOOSE)


func _init(design_id := 0, strap := Strap.WORN) -> void:
	design = posmod(design_id, DESIGNS.size())
	if strap != Strap.WORN:
		_soft_strap(strap)
	var fig := (load(MODEL) as PackedScene).instantiate()
	add_child(fig)
	for mi: MeshInstance3D in fig.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name).begins_with("Riemen"):
			mi.visible = strap == Strap.WORN
			continue
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(s).resource_name.begins_with("helm_schale"):
				mi.set_surface_override_material(s, _shell_mat(design))
	if strap == Strap.LOOSE:         # liegt auf der Oberseite
		for c: Node3D in get_children():
			c.position.y += TOP_DROP


## Material je Design, einmal gebaut und geteilt.
static var _mats := {}

static func _shell_mat(id: int) -> ShaderMaterial:
	if _mats.has(id):
		return _mats[id]
	var d: Dictionary = DESIGNS[id]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/helmet.gdshader")
	m.set_shader_parameter("pattern", d["pattern"])
	m.set_shader_parameter("gloss", d["gloss"])
	m.set_shader_parameter("metal", d.get("metal", 0.0))
	if d.has("motif"):
		m.set_shader_parameter("motif", load(d["motif"]))
	var cols: Array = d["colors"]
	for i in cols.size():
		m.set_shader_parameter("color_" + "abcd"[i], cols[i])
	_mats[id] = m
	return m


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
		_band(st, [Vector3(-0.094, 0.0, 0.03), Vector3(-0.1, -0.045, 0.034), Vector3(-0.106, -0.052, 0.038), Vector3(-0.112, -0.033, 0.043),
			Vector3(-0.1115, 0.02, 0.05), Vector3(-0.1115, 0.06, 0.058), Vector3(-0.110, 0.085, 0.064)], Vector3.BACK)
		_buckle(st, Vector3(-0.110, 0.088, 0.065), Vector3(0.1, 1.0, 0.2))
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
