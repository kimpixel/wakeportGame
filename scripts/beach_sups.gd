class_name BeachSups
extends Node3D
## Leih-SUPs am weißen Schwimmsteg (Neu_sup im Blender-Master, tools/strand/build_sup.py): jedes schaukelt einzeln auf dem Wasser
## (nur Optik, Water.visible_height_at), der Festmacher geht am Heck mit (sup_leine.gdshader). Gebaut von BeachProps.
## Zwei weitere sind mit Leuten unterwegs, siehe SupPaddler (nur im Strand-Modus). Dazu der Verlauf der gelben Bojenleine (Neu_bojenleine).

const RANGE := 130.0               # m: Sichtweite der Bretter beim Fahren
const LINE_RANGE := 25.0           # m: Festmacher
const BOB_RANGE := 70.0            # m: weiter weg liegen sie still
const STERN := Vector3(0.0, 0.14, 1.48)      # Ring am Heck, im Brett

static var water: Water
static var _buoys: Array[Vector2] = []

var _sups: Array[Dictionary] = []  # {node, rest, home, mat, line, taken}: rest = wo es liegt, home = Platz am Steg, taken = jemand fährt damit (BeachSupRide)


func add(mesh: Mesh, xf: Transform3D) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = xf
	mi.visibility_range_end = RANGE
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF     # auf dem Wasser nicht zu sehen, spart Zeichenaufrufe
	mi.set_meta(BeachProps.NO_COLLIDE, true)
	add_child(mi)
	_sups.append({"node": mi, "rest": xf, "home": xf, "mat": null, "line": null, "taken": false})


## Festmacher zum Brett an derselben Stelle.
func add_line(mesh: Mesh, xf: Transform3D) -> void:
	var src := mesh.surface_get_material(0) as StandardMaterial3D
	var m := ShaderMaterial.new()
	m.shader = BeachProps.SUP_ROPE
	m.set_shader_parameter("bild", src.albedo_texture)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = xf
	mi.material_override = m
	mi.visibility_range_end = LINE_RANGE
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta(BeachProps.NO_COLLIDE, true)
	add_child(mi)
	for s in _sups:
		if (s["rest"] as Transform3D).origin.distance_to(xf.origin) < 0.05:
			s["mat"] = m
			s["line"] = mi


func all() -> Array[Dictionary]:
	return _sups


## Losgemacht: ab jetzt setzt BeachSupRide die Lage.
func take(s: Dictionary) -> void:
	s["taken"] = true
	if s["line"]:
		(s["line"] as Node3D).visible = false


## Irgendwo abgestellt (Lage bei glattem Wasser), dort schaukelt es ohne Festmacher weiter.
func park(s: Dictionary, rest: Transform3D) -> void:
	s["rest"] = rest
	s["taken"] = false


## Alle wieder festgemacht am Steg.
func all_home() -> void:
	for s in _sups:
		s["rest"] = s["home"]
		s["taken"] = false
		(s["node"] as Node3D).transform = s["home"]
		if s["line"]:
			(s["line"] as Node3D).visible = true


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if water == null or cam == null or _sups.is_empty() \
			or cam.global_position.distance_to((_sups[0]["home"] as Transform3D).origin) > BOB_RANGE:
		return
	for s in _sups:
		if s["taken"]:
			continue
		var rest: Transform3D = s["rest"]
		var now := float_on(rest)
		(s["node"] as Node3D).transform = now
		if s["mat"]:
			(s["mat"] as ShaderMaterial).set_shader_parameter("versatz", rest.affine_inverse() * (now * STERN) - STERN)


## Lage eines Bretts, das auf der sichtbaren Wasserfläche schwimmt (rest = Lage bei glattem Wasser, Nase nach lokal -Z).
static func float_on(rest: Transform3D) -> Transform3D:
	var p := rest.origin
	var f := -rest.basis.z.normalized()
	var r := rest.basis.x.normalized()
	var h := func(q: Vector3) -> float: return water.visible_height_at(q.x, q.z)
	var bow: float = h.call(p + f * 1.1)
	var stern: float = h.call(p - f * 1.1)
	var right: float = h.call(p + r * 0.3)
	var left: float = h.call(p - r * 0.3)
	var pitch := clampf((bow - stern) / 2.2, -0.25, 0.25)
	var roll := clampf((right - left) / 0.6, -0.25, 0.25) * 0.6
	return Transform3D(Basis(r, pitch) * Basis(-f, -roll) * rest.basis, Vector3(p.x, p.y + (bow + stern) * 0.5, p.z))


# ---------------------------------------------------------------- Gelbe Bojenleine

## Auf welcher Seite der Leine zum Badebereich liegt p (x, z)? Negativ = Badebereich, positiv = Bahn; Betrag = Abstand quer (x) in m.
static func side(p: Vector2) -> float:
	if _buoys.is_empty():
		for it: Dictionary in BeachProps.items("bojenleine"):
			_buoys.append(Vector2(it["x"], it["z"]))
		_buoys.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)
	if _buoys.size() < 2:
		return INF
	var i := 0
	while i < _buoys.size() - 2 and p.y > _buoys[i + 1].y:
		i += 1
	var a := _buoys[i]
	var b := _buoys[i + 1]
	return p.x - lerpf(a.x, b.x, (p.y - a.y) / (b.y - a.y))


## Liegt p auf derselben Seite der Bojenleine wie c, mit etwas Abstand?
static func same_side(p: Vector2, c: Vector2) -> bool:
	var s := side(p)
	return absf(s) > 3.0 and signf(s) == signf(side(c))
