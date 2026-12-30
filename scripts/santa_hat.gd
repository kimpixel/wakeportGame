class_name SantaHat
extends Node3D
## Zipfelmütze des Nikolaus-Kostüms statt des Helms (assets/characters/nikolaus_muetze.glb aus tools/character/build_nikolaus.py).
## Hängt wie Helmet am Kopf-Knochen (Ursprung = Kopf-Knochen, +Y oben, +Z Gesicht). Der Zipfel ist eine Kette aus Punkten: Schwerkraft,
## Wetter-Wind, Fahrtwind und Trägheit bewegen ihn, Kopf und Nacken halten ihn draußen. Aufrecht und bei Windstille hat er genau
## die Form aus Blender. Nur Optik.

const MODEL := "res://assets/characters/nikolaus_muetze.glb"
const FUR := "res://assets/characters/nikolaus_pelz.png"
const FUR_SHADER := preload("res://shaders/pelz.gdshader")
const STEP := 1.0 / 60.0
const HOLD := 26.0             # 1/s²: Steifigkeit zurück in die geschnittene Form (am Ansatz mehr)
const DAMP := 0.955
const DRAG := 1.1              # 1/s: wie stark der Wind den Zipfel mitnimmt
const INERTIA := 0.35          # Anteil der Beschleunigung des Kopfs, den er spürt
const HEAD := Vector3(0.0, 0.075, 0.02)      # Mitte der Kopf-Kugel und Radius (mit Stoffdicke)
const HEAD_R := 0.118
const NECK := Vector3(0.0, -0.20, -0.03)     # Schulter-Nacken-Kugel, vom Oberkörper gerechnet
const NECK_R := 0.13

var _skel: Skeleton3D
var _bones := PackedInt32Array()
var _rest: Array[Transform3D] = []           # Ruhelage der Knochen (Raum der Mütze)
var _form := PackedVector3Array()            # Punkte in Ruhe: Ansatz … Bommel
var _p := PackedVector3Array()
var _q := PackedVector3Array()
var _at := Vector3.ZERO
var _vel := Vector3.ZERO
var _acc := Vector3.ZERO
var _left := 0.0
var _time := randf() * 20.0
var _live := false


func _init() -> void:
	var fig := (load(MODEL) as PackedScene).instantiate() as Node3D
	add_child(fig)
	_skel = HumanRig.find_skeleton(fig)
	fig.position = -_skel.get_bone_global_rest(_skel.find_bone("muetze")).origin
	for i in 9:
		var b := _skel.find_bone("zipfel_%d" % (i + 1))
		if b < 0:
			break
		_bones.append(b)
		_rest.append(_skel.get_bone_global_rest(b))
		_form.append(_rest[i].origin + fig.position)
	var n := _form.size()
	_form.append(_form[n - 1] * 2.0 - _form[n - 2])      # Ende des letzten Knochens: gleich lang wie der davor
	for mi: MeshInstance3D in fig.find_children("*", "MeshInstance3D", true, false):
		dress(mi)
		mi.extra_cull_margin = 0.3


## Stoff und Pelz (Oberflächen nach Materialnamen); die Bewegung kommt aus den Knochen.
static func dress(mi: MeshInstance3D) -> void:
	for s in mi.mesh.get_surface_count():
		var mname := mi.mesh.surface_get_material(s).resource_name
		if mname.begins_with("nikolaus_pelz"):
			mi.set_surface_override_material(s, fur())
		elif mname.begins_with("nikolaus_stoff"):
			var m := StandardMaterial3D.new()
			m.albedo_color = RiderLook.COSTUME_RED
			m.roughness = 0.9
			m.metallic_specular = 0.3
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			mi.set_surface_override_material(s, m)


static func fur() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FUR_SHADER
	m.set_shader_parameter("haar", load(FUR))
	return m


func _process(delta: float) -> void:
	if delta <= 0.0 or not is_visible_in_tree():
		_live = false
		return
	var xf := global_transform
	var size := xf.basis.get_scale().x
	var go := xf.origin - _at
	_at = xf.origin
	if not _live or go.length() > 3.0:           # neu oder umgesetzt
		_live = true
		_p = xf * _form
		_q = _p.duplicate()
		_vel = Vector3.ZERO
		_acc = Vector3.ZERO
		_left = 0.0
		return
	var v := go / delta
	_acc = _acc.lerp(((v - _vel) / delta).limit_length(40.0), minf(delta * 12.0, 1.0))
	_vel = v
	for i in _p.size():                          # fährt mit, nur Beschleunigung und Fahrtwind wirken
		_p[i] += go
		_q[i] += go
	_left = minf(_left + delta, STEP * 3.0)
	while _left >= STEP:
		_left -= STEP
		_time += STEP
		_step(xf, size)
	_pose()


func _step(xf: Transform3D, size: float) -> void:
	var goal := xf * _form
	var up := xf.basis.y.normalized()
	# Abweichung von der Ruhe (aufrecht, 1 g nach unten) wie beim Stoff
	var pull := (up - Vector3.UP) * 9.81 - _acc * INERTIA
	var air := (ClothSim.air() - _vel).limit_length(16.0)
	var gust := 1.0 + 0.35 * sin(_time * 7.3) * sin(_time * 3.1 + 1.0)
	var neck := _neck(xf)
	_p[0] = goal[0]
	_q[0] = goal[0]
	var n := _p.size()
	for i in range(1, n):
		var part := float(i) / (n - 1)
		var a := (goal[i] - _p[i]) * HOLD * lerpf(4.0, 1.0, part) + pull + air * (DRAG * gust * (0.6 + 0.8 * part))
		var move := (_p[i] - _q[i]) * DAMP
		_q[i] = _p[i]
		_p[i] += move + a * STEP * STEP
	for it in 3:
		for i in range(1, n):
			_p[i] = _out(_p[i], xf * HEAD, HEAD_R * size)
			_p[i] = _out(_p[i], neck, NECK_R * size)
			var d := _p[i] - _p[i - 1]
			_p[i] = _p[i - 1] + d.normalized() * _form[i].distance_to(_form[i - 1]) * size


static func _out(p: Vector3, mid: Vector3, r: float) -> Vector3:
	var d := p - mid
	return mid + d.normalized() * r if d.length() < r else p


## Nacken und Schultern des Trägers (Oberkörper, nicht Kopf); ohne Figur vom Kopf aus.
func _neck(xf: Transform3D) -> Vector3:
	var att := get_parent() as BoneAttachment3D
	var body := att.get_parent() as Skeleton3D if att else null
	var b := body.find_bone("spine_03") if body else -1
	if b < 0:
		return xf * NECK
	var turn := body.get_bone_global_pose(b) * body.get_bone_global_rest(b).affine_inverse()
	var head := body.get_bone_global_rest(body.find_bone("head")).origin
	return body.global_transform * (turn * (head + NECK))


func _pose() -> void:
	var back := _skel.global_transform.affine_inverse()
	var above := _skel.get_bone_global_rest(_skel.get_bone_parent(_bones[0]))
	for i in _bones.size():
		var was := (_form[i + 1] - _form[i]).normalized()
		var now := (back * _p[i + 1] - back * _p[i]).normalized()
		var g := Transform3D(Basis(Quaternion(was, now)) * _rest[i].basis, back * _p[i])
		var l := above.affine_inverse() * g
		_skel.set_bone_pose_position(_bones[i], l.origin)
		_skel.set_bone_pose_rotation(_bones[i], l.basis.get_rotation_quaternion())
		above = g
