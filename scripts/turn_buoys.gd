class_name TurnBuoys
extends Node3D
## Wendebojen an jedem Wendepunkt einer Anlage:
##  * rote Boje mittig unter dem Seil = optimale Stelle zum Rauskanten für die Kurve
##  * zwei weiße Bojen links und rechts = um diese fährt man die ideale Kurve herum
## Die Positionen ergeben sich aus den Wendepunkten des Carriers (CableSystem.turn_*_z).

const RED_BEFORE := 27.0       # rote Boje so weit vor dem Wendepunkt des Carriers (hier nach außen ziehen)
const WHITE_BEFORE := 4.0      # weiße Bojen kurz vor dem Wendepunkt ...
const WHITE_SIDE := 7.0        # ... so weit links/rechts vom Seil
const SIZE := 0.75             # Bojengröße (1 = ursprüngliche Größe)
const HIT_HEIGHT := 0.6        # darüber springt man hinweg (keine Berührung)
const DUNK := 0.45             # so tief drückt das Brett die Boje unter Wasser

var water: Water

## Pro Wendepunkt: {"cable", "end" (+1 = Endmast, -1 = Ufer), "red": Vector3, "whites": [Vector3, Vector3]}
var turns: Array[Dictionary] = []
var _floats: Array[Node3D] = []
var _radius: Array[float] = []
var _dip: Array[float] = []        # wie tief die Boje gerade unter Wasser gedrückt ist
var _dip_v: Array[float] = []      # Geschwindigkeit dieser Auf-/Abbewegung (Feder)
var _touched := {}                 # "fahrer:boje" -> gerade berührt (nur einmal "Ups" je Überfahrt)
var _nasch: Array[Node3D] = []     # Schoko-See: Kirschen und Marshmallows an der Stelle der Bojen
var _sterne: Array[Node3D] = []    # Weltraum: rote Ringplaneten und Monde


func add_cable(cable: CableSystem) -> void:
	var red_mat := Util.mat(Color(0.9, 0.12, 0.1), 0.4)
	var white_mat := Util.mat(Color(0.95, 0.95, 0.93), 0.4)
	Weather.glow_at_night(red_mat)             # Signalfarben: auch in der Dämmerung und nachts gut zu sehen
	Weather.glow_at_night(white_mat)
	for end: float in [1.0, -1.0]:
		var turn_z := cable.turn_b_z if end > 0.0 else cable.turn_a_z
		# Abstand vom Startmast; die Bojen liegen auf der Seite, von der man anfährt
		var s_turn := cable.mast_a_z - turn_z
		var red := _place(cable, s_turn - end * RED_BEFORE, 0.0, red_mat, 0.32)
		var whites: Array[Vector3] = []
		for side: float in [-1.0, 1.0]:
			whites.append(_place(cable, s_turn - end * WHITE_BEFORE, side * WHITE_SIDE, white_mat, 0.3))
		turns.append({"cable": cable, "end": end, "s_turn": s_turn, "red": red, "whites": whites})


func _place(cable: CableSystem, s: float, x: float, mat: Material, r: float) -> Vector3:
	var p := cable.transform * Vector3(x, 0.0, cable.mast_a_z - s)
	var buoy := Node3D.new()
	buoy.position = p
	add_child(buoy)
	r *= SIZE
	Util.sphere(buoy, r, Vector3(0, 0.05 * SIZE, 0), mat)
	Util.beam(buoy, Vector3(0, r, 0), Vector3(0, r + 0.25 * SIZE, 0), 0.03 * SIZE, mat)   # kleiner Stab obendrauf
	_floats.append(buoy)
	_radius.append(r)
	_dip.append(0.0)
	_dip_v.append(0.0)
	return p


## Schoko-See: rote Bojen werden Kirschen, weiße Marshmallows (gleich groß, nur Optik).
func set_schoko(on: bool) -> void:
	if on and _nasch.is_empty():
		var rot := Util.mat(Color(0.72, 0.02, 0.06), 0.12)
		rot.clearcoat_enabled = true
		var gruen := Util.mat(Color(0.25, 0.4, 0.1), 0.6)
		var weiss := ShaderMaterial.new()
		weiss.shader = load("res://shaders/zuckerzeug.gdshader")
		weiss.set_shader_parameter("art", 2)
		for i in _floats.size():
			var n := Node3D.new()
			_floats[i].add_child(n)
			var r := _radius[i]
			if i % 3 == 0:                 # _place: erst die rote, dann zwei weiße
				Util.sphere(n, r * 1.05, Vector3(0, 0.05 * SIZE, 0), rot)
				Util.beam(n, Vector3(0, r, 0), Vector3(r * 0.3, r * 1.9, 0), 0.018, gruen)
				Util.beam(n, Vector3(r * 0.3, r * 1.9, 0), Vector3(r * 1.0, r * 2.6, 0), 0.018, gruen)
			else:
				var z := CylinderMesh.new()
				z.top_radius = r
				z.bottom_radius = r * 1.06
				z.height = r * 1.9
				var mi := MeshInstance3D.new()
				mi.mesh = z
				mi.material_override = weiss
				mi.position.y = r * 0.45
				mi.rotation = Vector3(0.12, i * 1.3, 0.1)
				n.add_child(mi)
			_nasch.append(n)
	_tausch(_nasch, on)


## Weltraum: rote Bojen werden Planeten mit Ring, weiße Monde (gleich groß, nur Optik).
func set_weltall(on: bool) -> void:
	if on and _sterne.is_empty():
		for i in _floats.size():
			var n := Node3D.new()
			_floats[i].add_child(n)
			var r := _radius[i]
			var rot := i % 3 == 0
			Util.sphere(n, r, Vector3.ZERO, WeltraumFx.material(2 if rot else 3, r))
			if rot:
				var ring := TorusMesh.new()
				ring.inner_radius = r * 1.3
				ring.outer_radius = r * 1.85
				ring.rings = 48
				ring.ring_segments = 6
				var mi := MeshInstance3D.new()
				mi.mesh = ring
				mi.material_override = WeltraumFx.material(4, r)
				mi.scale.y = 0.06
				mi.position.y = r * 0.35
				mi.rotation = Vector3(0.3, 0.0, 0.2)
				n.add_child(mi)
			_sterne.append(n)
	_tausch(_sterne, on)


## Ersatz statt der Bojen zeigen; beim Ausschalten nur, wenn er gerade zu sehen ist (sonst nähme ein Szenario dem nächsten seine Bojen weg).
func _tausch(ersatz: Array[Node3D], on: bool) -> void:
	if ersatz.is_empty() or (not on and not ersatz[0].visible):
		return
	for i in _floats.size():
		for c in _floats[i].get_children():
			(c as Node3D).visible = (c == ersatz[i]) if on else not (c in _nasch or c in _sterne)


## Fährt ein Fahrer (Brett-Radius r) über eine Boje? Dann wird sie unter Wasser gedrückt.
## Gibt true nur beim ersten Kontakt zurück (für das kleine "Ups" des Fahrers).
func run_over(p: Vector3, r: float, who: int) -> bool:
	var first := false
	for i in _floats.size():
		var b := _floats[i].position
		var on := p.y < b.y + _dip[i] + HIT_HEIGHT and Vector2(p.x - b.x, p.z - b.z).length() < _radius[i] + r
		if on:
			_dip_v[i] = minf(_dip_v[i], -3.0)            # nach unten weggedrückt
			if not _touched.get("%d:%d" % [who, i], false):
				first = true
		_touched["%d:%d" % [who, i]] = on
	return first


func _process(delta: float) -> void:
	if water == null:
		return
	for i in _floats.size():
		# gedämpfte Feder: Auftrieb holt die Boje wieder an die Oberfläche (leichtes Nachwippen)
		_dip_v[i] += (-60.0 * _dip[i] - 7.0 * _dip_v[i]) * delta
		_dip[i] = clampf(_dip[i] + _dip_v[i] * delta, -DUNK, 0.15)
		var b := _floats[i]
		b.position.y = water.visible_height_at(b.position.x, b.position.z) + _dip[i]
