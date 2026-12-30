class_name HumanRig
extends RefCounted
## Prozedurale Posen für die MakeHuman-Figuren (Skelett "game_engine", Unreal-Namen).
## Kein Animationsmaterial nötig: Becken, Wirbelsäule und Kopf werden direkt gesetzt,
## Arme und Beine per Zwei-Knochen-IK an Zielpunkte (Griff, Bindungen, Bank …) gelegt.
##
## Ablauf pro Frame:  begin() -> set_pelvis() -> bend_spine() -> leg()/arm() -> look_at()

var skeleton: Skeleton3D
var _bones := {}
var _rest_global := {}       # Knochenname -> Ruhepose im Skelettraum
var _hands := {}             # Seite -> Hand-Vorlagen für dieses Skelett (HandPose.build)
## Schultern locker: Schlüsselbeine so weit nach unten (rad). Das Modell ist mit abgespreizten Armen gebaut, die Schultern sitzen
## dort zu hoch; mit den Armen am Körper oder am Griff sah der Fahrer dadurch steif aus. Nur Optik, die Hände bleiben am Ziel.
static var SHOULDERS := 0.24
var relax := 0.0             # Anteil 0..1 (über Kopf greifen = 0)


func _init(skel: Skeleton3D) -> void:
	skeleton = skel
	for i in skel.get_bone_count():
		_bones[skel.get_bone_name(i)] = i
	skel.reset_bone_poses()
	for bone_name: String in _bones:
		_rest_global[bone_name] = skel.get_bone_global_pose(_bones[bone_name])


static func find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var s := find_skeleton(c)
		if s:
			return s
	return null


func idx(bone_name: String) -> int:
	return _bones.get(bone_name, -1)


func rest_global(bone_name: String) -> Transform3D:
	return _rest_global[bone_name]


func begin() -> void:
	skeleton.reset_bone_poses()
	if relax > 0.001:
		for s: float in [1.0, -1.0]:
			rotate_global("clavicle_" + ("l" if s > 0.0 else "r"), Quaternion(Vector3.BACK, -s * SHOULDERS * relax))


## Momentaufnahme aller Knochen (lokale Pose), z. B. zum Überblenden zweier Haltungen.
## Merkt sich die Lage des Skeletts in der Welt dazu.
func snapshot() -> Array:
	var ps := PackedVector3Array()
	var rs: Array[Quaternion] = []
	for i in skeleton.get_bone_count():
		ps.append(skeleton.get_bone_pose_position(i))
		rs.append(skeleton.get_bone_pose_rotation(i))
	return [ps, rs, skeleton.global_transform]


## Aktuelle Pose mit einer Momentaufnahme mischen (w = Anteil der Momentaufnahme).
## Die Momentaufnahme bleibt in der Welt stehen: hat sich das Skelett seitdem bewegt oder gedreht
## (Figur dreht zum Seil, Körper hebt aus dem Wasser), werden die Wurzelknochen umgerechnet.
func blend_from(snap: Array, w: float) -> void:
	if snap.is_empty() or w <= 0.0:
		return
	var ps: PackedVector3Array = snap[0]
	var rs: Array = snap[1]
	var fix := Transform3D.IDENTITY
	if snap.size() > 2:
		fix = skeleton.global_transform.affine_inverse() * (snap[2] as Transform3D)
	for i in mini(skeleton.get_bone_count(), ps.size()):
		var p: Vector3 = ps[i]
		var r: Quaternion = rs[i]
		if skeleton.get_bone_parent(i) < 0:
			p = fix * p
			r = fix.basis.orthonormalized().get_rotation_quaternion() * r
		skeleton.set_bone_pose_position(i, skeleton.get_bone_pose_position(i).lerp(p, w))
		skeleton.set_bone_pose_rotation(i, skeleton.get_bone_pose_rotation(i).slerp(r, w))


## Weltpunkt -> Skelettraum
func to_skel(world: Vector3) -> Vector3:
	return skeleton.global_transform.affine_inverse() * world


func global_pose(bone_name: String) -> Transform3D:
	return skeleton.get_bone_global_pose(_bones[bone_name])


## Setzt die globale (Skelettraum-)Transformation eines Knochens.
func set_global(bone_name: String, t: Transform3D) -> void:
	var i: int = _bones[bone_name]
	var parent := skeleton.get_bone_parent(i)
	var parent_t := skeleton.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
	var local := parent_t.affine_inverse() * t
	skeleton.set_bone_pose_position(i, local.origin)
	skeleton.set_bone_pose_rotation(i, local.basis.get_rotation_quaternion())


## Dreht einen Knochen zusätzlich um q (Skelettraum, um seinen eigenen Ursprung).
func rotate_global(bone_name: String, q: Quaternion) -> void:
	var g := global_pose(bone_name)
	set_global(bone_name, Transform3D(Basis(q) * g.basis, g.origin))


## Becken an Position (Skelettraum) mit Drehung relativ zur Ruhepose.
func set_pelvis(pos: Vector3, rot: Basis) -> void:
	var rest := rest_global("pelvis")
	set_global("pelvis", Transform3D(rot * rest.basis, pos))


## Wirbelsäule biegen: Drehung q gleichmäßig auf spine_01..03 verteilt.
func bend_spine(q: Quaternion) -> void:
	var part := Quaternion.IDENTITY.slerp(q, 1.0 / 3.0)
	for b: String in ["spine_01", "spine_02", "spine_03"]:
		rotate_global(b, part)


## Nur Arme und Hände Gelenk für Gelenk mit einer früheren Haltung (snapshot) mischen: 0 = jetzige, 1 = frühere.
## side "l"/"r" = nur dieser Arm.
func blend_arms_from(from: Array, w: float, side := "") -> void:
	if w <= 0.0:
		return
	for i in skeleton.get_bone_count():
		if side != "" and not skeleton.get_bone_name(i).ends_with("_" + side):
			continue
		var part := skeleton.get_bone_name(i).get_slice("_", 0)
		if part in ["upperarm", "lowerarm", "hand", "index", "middle", "ring", "pinky", "thumb"]:
			skeleton.set_bone_pose_rotation(i, skeleton.get_bone_pose_rotation(i).slerp((from[1] as Array)[i], w))


## Wo die geschlossene Hand die Stange hält (Skelettraum, Umkehrung von grip).
func held_point(side: String) -> Vector3:
	var hand := global_pose("hand_" + side).origin
	var f := (global_pose("middle_01_" + side).origin - hand).normalized()
	var a := global_pose("index_01_" + side).origin - global_pose("pinky_01_" + side).origin
	a = (a - f * a.dot(f)).normalized()
	return hand + f * GRIP_ALONG + f.cross(a) * (1.0 if side == "l" else -1.0) * GRIP_PALM


## Kopf (und etwas der Hals) Richtung Zielpunkt drehen, begrenzt.
func look_at(target: Vector3, max_angle := 1.1) -> void:
	for b: String in ["neck_01", "head"]:
		var g := global_pose(b)
		var fwd := (g.basis * _local_forward(b)).normalized()
		var want := (target - g.origin).normalized()
		var q := _limited_arc(fwd, want, max_angle * 0.5)
		rotate_global(b, q)


## Kopf aufrecht: Gesicht nach fwd, Scheitel nach up (Skelettraum, fwd quer zu up); der Hals geht den halben Weg mit. w = Anteil.
func level_head(fwd: Vector3, up: Vector3, w: float) -> void:
	var turn := _frame_rot(Vector3.UP, Vector3.BACK, up, fwd)
	for b: String in ["neck_01", "head"]:
		var now := global_pose(b).basis.get_rotation_quaternion()
		var want := (turn * rest_global(b).basis).orthonormalized().get_rotation_quaternion()
		set_end_basis(b, Basis(now.slerp(want, w * (0.5 if b == "neck_01" else 1.0))))


## Zwei-Knochen-IK: upper -> lower -> end, Endpunkt auf target, Gelenk (Knie/Ellbogen)
## zeigt Richtung pole. rest_joint_dir: wohin das Gelenk in der Ruhepose zeigt (Skelettraum,
## Figur schaut nach +Z): Ellbogen nach hinten (-Z), Knie nach vorne (+Z).
## Die Knochen werden als ganzes Koordinatensystem gedreht (Richtung + Gelenkachse) –
## so knicken Ellbogen und Knie nur in ihre natürliche Richtung und nichts verdreht sich.
func two_bone(upper: String, lower: String, end: String, target: Vector3, pole: Vector3, rest_joint_dir: Vector3) -> void:
	var a := global_pose(upper).origin
	var l1 := rest_global(upper).origin.distance_to(rest_global(lower).origin)
	var l2 := rest_global(lower).origin.distance_to(rest_global(end).origin)
	var to_t := target - a
	var d := clampf(to_t.length(), 0.01, (l1 + l2) * 0.999)
	var dir := to_t.normalized()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var joint_dir := (pole - a) - dir * (pole - a).dot(dir)
	if joint_dir.length() < 0.001:
		joint_dir = dir.cross(Vector3.RIGHT)
	joint_dir = joint_dir.normalized()
	var b_new := a + (dir * cos_a + joint_dir * sqrt(1.0 - cos_a * cos_a)) * l1
	var c_new := a + dir * d
	# Ruhe-Koordinatensysteme der beiden Glieder
	var ra := rest_global(upper)
	var rb := rest_global(lower)
	var rc := rest_global(end)
	var up_rest := (rb.origin - ra.origin).normalized()
	var lo_rest := (rc.origin - rb.origin).normalized()
	var up_new := (b_new - a).normalized()
	var lo_new := (c_new - b_new).normalized()
	# Gelenkachse: Gliedrichtung x Gelenk-Zeigerichtung (in Ruhe und im Ziel gleich definiert)
	var axis_rest := up_rest.cross(rest_joint_dir).normalized()
	var axis_new := up_new.cross(joint_dir).normalized()
	var q_up := _frame_rot(up_rest, axis_rest, up_new, axis_new)
	var q_lo := _frame_rot(lo_rest, axis_rest, lo_new, axis_new)
	set_global(upper, Transform3D(q_up * ra.basis, a))
	set_global(lower, Transform3D(q_lo * rb.basis, b_new))
	set_global(end, Transform3D(q_lo * rc.basis, c_new))


## Drehung, die (Richtung d0, Achse h0) auf (d1, h1) abbildet.
static func _frame_rot(d0: Vector3, h0: Vector3, d1: Vector3, h1: Vector3) -> Basis:
	var h0o := (h0 - d0 * h0.dot(d0)).normalized()
	var h1o := (h1 - d1 * h1.dot(d1)).normalized()
	var b0 := Basis(d0, h0o, d0.cross(h0o))
	var b1 := Basis(d1, h1o, d1.cross(h1o))
	return b1 * b0.inverse()


## Endknochen (Fuß/Hand) auf eine globale Ausrichtung setzen (Basis im Skelettraum).
func set_end_basis(end: String, basis: Basis) -> void:
	var g := global_pose(end)
	set_global(end, Transform3D(basis, g.origin))


func leg(side: String, foot_target: Vector3, knee_pole: Vector3) -> void:
	two_bone("thigh_" + side, "calf_" + side, "foot_" + side, foot_target, knee_pole, Vector3(0, 0, 1))


func arm(side: String, hand_target: Vector3, elbow_pole: Vector3) -> void:
	two_bone("upperarm_" + side, "lowerarm_" + side, "hand_" + side, hand_target, elbow_pole, Vector3(0, 0, -1))


## Hand umschließt eine Stange (Ristgriff): Arm per IK so, dass die Stange in der Handfläche
## liegt, Handrücken nach oben/vorne, Daumen zur Mitte, Finger nach der Vorlage "griff" (HandPose).
## grip_point: Stelle auf der Stange, toward_center: Stangenrichtung zur anderen Hand (beides Skelettraum).
const GRIP_ALONG := 0.10      # Stange so weit vom Handgelenk Richtung Fingerknöchel ...
const GRIP_PALM := 0.0395     # ... und so weit vor den Handknochen (2,5 cm Handfläche + Stangenradius 1,7 cm, etwas eingedrückt); gleich in tools/animation/haende.html

## straight 0..1: Hand in einer Linie mit dem Unterarm statt flach (Handgelenk nicht hochgeknickt).
func grip(side: String, grip_point: Vector3, toward_center: Vector3, elbow_pole: Vector3, straight := 0.0) -> void:
	var s := 1.0 if side == "l" else -1.0     # Spiegelung: linke und rechte Hand sind Spiegelbilder
	var hand := "hand_" + side
	var rh := rest_global(hand)
	var f_rest := (rest_global("middle_01_" + side).origin - rh.origin).normalized()
	var a_rest := rest_global("index_01_" + side).origin - rest_global("pinky_01_" + side).origin
	a_rest = (a_rest - f_rest * a_rest.dot(f_rest)).normalized()
	var bar := toward_center.normalized()
	var shoulder := global_pose("upperarm_" + side).origin
	# Fingerrichtung: quer zur Stange, etwa von der Schulter weg, aber flacher (Handgelenk leicht gebeugt)
	var d := grip_point - shoulder
	d.y *= 0.4
	var f_new := (d - bar * d.dot(bar)).normalized()
	var palm := f_new.cross(bar) * s
	arm(side, grip_point - f_new * GRIP_ALONG - palm * GRIP_PALM, elbow_pole)
	straight *= smoothstep(0.3, 0.45, shoulder.distance_to(grip_point))      # eng gefalteter Arm: Unterarm-Richtung zu unruhig
	if straight > 0.0:                    # der Unterarm hängt selbst von der Handlage ab: ein paar Schritte annähern
		var flat := f_new
		for i in 4:
			var fore := forearm(side)
			fore = (fore - bar * fore.dot(bar) * 0.45).normalized()          # darf die Stange etwas schräg fassen
			f_new = flat.slerp(fore, straight).normalized()
			palm = f_new.cross(bar).normalized() * s
			arm(side, grip_point - f_new * GRIP_ALONG - palm * GRIP_PALM, elbow_pole)
	set_end_basis(hand, _frame_rot(f_rest, a_rest, f_new, (bar - f_new * bar.dot(f_new)).normalized()) * rh.basis)
	hand_pose(side, "griff")


## Fingerhaltung aus den Hand-Vorlagen (HandPose): "offen", "bereit", "griff". Nur die Finger, die Hand bleibt, wie sie ist.
func hand_pose(side: String, pose: String) -> void:
	var fingers: Dictionary = _hand(side)[pose]
	for g: String in fingers:
		for k in 3:
			skeleton.set_bone_pose_rotation(_bones["%s_0%d_%s" % [g, k + 1, side]], fingers[g][k])


## Dasselbe mitten in einer Bewegung: "greifen", "loslassen" bei x = 0..1.
func hand_move(side: String, anim: String, x: float) -> void:
	var poses := _hand(side)
	for g: String in HandPose.FINGERS:
		var st := HandPose.step(anim, g, x)
		for k in 3:
			var q: Quaternion = poses[st[0]][g][k]
			skeleton.set_bone_pose_rotation(_bones["%s_0%d_%s" % [g, k + 1, side]], q.slerp(poses[st[1]][g][k], st[2]))


## Hand auf kürzestem Weg so drehen, dass eine Stange mit der Richtung bar (Skelettraum) quer in ihr liegt; Arm bleibt.
func turn_to_bar(side: String, bar: Vector3) -> void:
	var hand := "hand_" + side
	var across := global_pose("index_01_" + side).origin - global_pose("pinky_01_" + side).origin
	var f := (global_pose("middle_01_" + side).origin - global_pose(hand).origin).normalized()
	across = (across - f * across.dot(f)).normalized()
	rotate_global(hand, _arc(across, bar.normalized() * (1.0 if across.dot(bar) >= 0.0 else -1.0)))


func _hand(side: String) -> Dictionary:
	if not _hands.has(side):
		_hands[side] = HandPose.build(self, side)
	return _hands[side]


## Hand ausrichten (nach arm()): Finger in Richtung fingers, Handfläche nach palm; curl = Finger gebeugt (rad je Glied).
func lay_hand(side: String, fingers: Vector3, palm: Vector3, curl := 0.2) -> void:
	var s := 1.0 if side == "l" else -1.0
	var hand := "hand_" + side
	var rh := rest_global(hand)
	var f_rest := (rest_global("middle_01_" + side).origin - rh.origin).normalized()
	var a_rest := rest_global("index_01_" + side).origin - rest_global("pinky_01_" + side).origin
	var f_new := fingers.normalized()
	var p_new := (palm - f_new * palm.dot(f_new)).normalized()
	set_end_basis(hand, _frame_rot(f_rest, a_rest, f_new, p_new.cross(f_new) * s) * rh.basis)
	var axis := f_new.cross(p_new).normalized()
	for finger: String in ["index", "middle", "ring", "pinky"]:
		for k in 3:
			rotate_global("%s_0%d_%s" % [finger, k + 1, side], Quaternion(axis, curl))


# ---------------------------------------------------------------- Hände: greifen und ablegen

const PALM := 0.088                  # Handgelenk bis Mitte der Handfläche
const TIP := 0.023                   # letztes Fingergelenk bis Fingerkuppe


func forearm(side: String) -> Vector3:
	return (global_pose("hand_" + side).origin - global_pose("lowerarm_" + side).origin).normalized()


## Hand drehen: Finger nach f, Handfläche nach palm (beides senkrecht zueinander, Skelettraum).
func _aim_hand(side: String, f: Vector3, palm: Vector3) -> void:
	var s := 1.0 if side == "l" else -1.0
	var rh := rest_global("hand_" + side)
	var f_rest := (rest_global("middle_01_" + side).origin - rh.origin).normalized()
	var a_rest := rest_global("index_01_" + side).origin - rest_global("pinky_01_" + side).origin
	set_end_basis("hand_" + side, _frame_rot(f_rest, a_rest, f, palm.cross(f) * s) * rh.basis)


## Finger zusammen (im Modell sind sie gespreizt), Glied k um curl[k] zur Handfläche gebeugt, zum kleinen Finger hin um more stärker.
func _bend_fingers(side: String, f: Vector3, palm: Vector3, curl: Array, more := 0.0) -> void:
	var axis := f.cross(palm).normalized()
	var fingers := ["index", "middle", "ring", "pinky"]
	for i in 4:
		var b := "%s_01_%s" % [fingers[i], side]
		var d := global_pose(b).basis.y.normalized()
		d = (d - palm * d.dot(palm)).normalized()
		rotate_global(b, Quaternion(palm, d.signed_angle_to(f, palm) * 0.75))
		for k in 3:
			rotate_global("%s_0%d_%s" % [fingers[i], k + 1, side], Quaternion(axis, float(curl[k]) + more * i))


## Daumenkuppe Richtung Punkt to, die vorderen Glieder leicht gebeugt.
func _thumb_to(side: String, to: Vector3) -> void:
	for step in 2:
		var g := global_pose("thumb_01_" + side)
		var t3 := global_pose("thumb_03_" + side)
		rotate_global("thumb_01_" + side, _limited_arc(t3.origin + t3.basis.y.normalized() * TIP - g.origin, to - g.origin, 0.9))
		g = global_pose("thumb_02_" + side)
		t3 = global_pose("thumb_03_" + side)
		rotate_global("thumb_02_" + side, _limited_arc(t3.origin + t3.basis.y.normalized() * TIP - g.origin, to - g.origin, 0.35))


## Glas, Dose, Flasche: Hand um einen Zylinder (Mitte at, Achse axis, zeigt zur Daumenseite). Das Handgelenk bleibt möglichst gerade,
## die Finger liegen am Umfang an, der Daumen auf der anderen Seite. prefer = wohin die Finger sonst zeigen sollen.
func grasp(side: String, at: Vector3, axis: Vector3, radius: float, prefer: Vector3, pole: Vector3) -> void:
	var s := 1.0 if side == "l" else -1.0
	var u := axis.normalized()
	var f := (prefer - u * prefer.dot(u)).normalized()
	var palm := f.cross(u) * s
	arm(side, at - f * PALM - palm * (radius + 0.012), pole)
	for i in 3:
		var want := forearm(side) + prefer * 0.5
		want -= u * want.dot(u)
		if want.length() > 0.12:
			f = f.slerp(want.normalized(), 0.7).normalized() if f.dot(want.normalized()) > -0.9 else f
		palm = f.cross(u) * s
		arm(side, at - f * PALM - palm * (radius + 0.012), pole)
	_aim_hand(side, f, palm)
	var r := radius + 0.010
	var a := atan(0.022 / r)
	var b := atan(0.014 / r)
	_bend_fingers(side, f, palm, [a, a + b, b + atan(0.011 / r)])
	_thumb_to(side, at + (palm * 0.8 - f * 0.6) * (radius + 0.008) + u * 0.018)


## Brot, Pizzastück: vorne zwischen Fingerkuppen (Seite n) und Daumen. at = Mitte der gegriffenen Stelle, tip = vom Griff weg zum
## freien Ende des Stücks, n = seine Oberseite, thick = Dicke.
func pinch(side: String, at: Vector3, tip: Vector3, n: Vector3, thick: float, pole: Vector3) -> void:
	var t := tip.normalized()
	n = (n - t * n.dot(t)).normalized()
	var phi := 0.8
	var f := t * cos(phi) + n * sin(phi)
	var palm := t * sin(phi) - n * cos(phi)
	arm(side, at - f * 0.15 - palm * 0.03, pole)
	for i in 3:                              # Finger so weit gebeugt, wie es das Handgelenk am wenigsten knickt
		var fore := forearm(side)
		phi = lerpf(phi, clampf(atan2(fore.dot(n), fore.dot(t)), 0.55, 1.45), 0.7)
		f = t * cos(phi) + n * sin(phi)
		palm = t * sin(phi) - n * cos(phi)
		arm(side, at - f * 0.15 - palm * 0.03, pole)
	_aim_hand(side, f, palm)
	_bend_fingers(side, f, palm, [phi * 0.48, phi * 0.36, phi * 0.16], 0.05)
	var tips := Vector3.ZERO
	for b: String in ["index_03_", "middle_03_"]:
		var g := global_pose(b + side)
		tips += (g.origin + g.basis.y.normalized() * TIP) * 0.5
	var basis := global_pose("hand_" + side).basis
	arm(side, global_pose("hand_" + side).origin + at + n * (thick * 0.5 + 0.008) - tips, pole)
	set_end_basis("hand_" + side, basis)
	_thumb_to(side, at - n * (thick * 0.5 + 0.009))


const FIST := [1.45, 3.05, 4.3]      # Richtung der drei Fingerglieder in der Faust: Winkel von "gerade nach vorn" über die Handfläche (rad)
const KNUCKLE := 0.002               # Haut vor den Fingerknochen


## Geschlossene Faust, z. B. Fistbump: Knöchel vorn bei at, sie zeigen nach dir, Handfläche nach palm (Skelettraum). Das Handgelenk bleibt
## fast gerade. Die Fingerglieder bekommen feste Richtungen (die Ruhehaltung ist schon gebeugt und gespreizt), der Daumen liegt quer davor.
func fist(side: String, at: Vector3, dir: Vector3, palm: Vector3, pole: Vector3) -> void:
	var f := dir.normalized()
	var p := (palm - f * palm.dot(f)).normalized()
	var front := f * 0.105
	for i in 3:
		arm(side, at - front, pole)
		f = _limited_arc(forearm(side), dir.normalized(), 0.3) * forearm(side)
		p = (palm - f * palm.dot(f)).normalized()
		_aim_hand(side, f, p)
		for finger: String in ["index", "middle", "ring", "pinky"]:
			for k in 3:
				var b := "%s_0%d_%s" % [finger, k + 1, side]
				rotate_global(b, _arc(global_pose(b).basis.y.normalized(), f * cos(FIST[k]) + p * sin(FIST[k])))
		var mid := Vector3.ZERO                  # Mitte der vorderen Fingerglieder = Fläche, mit der man trifft
		for b: String in ["index_01_", "index_02_", "middle_01_", "middle_02_"]:
			mid += global_pose(b + side).origin * 0.25
		var row := (global_pose("index_01_" + side).origin + global_pose("pinky_01_" + side).origin) * 0.5      # seitlich die Mitte der ganzen Faust
		var wide := f.cross(p)
		front = mid + wide * (row - mid).dot(wide) + f * KNUCKLE - global_pose("hand_" + side).origin
	var across := f.cross(p) * (1.0 if side == "l" else -1.0)      # vom Zeige- zum kleinen Finger
	var thumb := [f * 0.66 + p * 0.80 - across * 0.10, f * 0.62 + p * 0.55 + across * 0.55, f * 0.12 - p * 0.05 + across]
	for k in 3:
		var b := "thumb_0%d_%s" % [k + 1, side]
		rotate_global(b, _arc(global_pose(b).basis.y.normalized(), (thumb[k] as Vector3).normalized()))


## Entspannte Hand (nach arm()): Finger etwa nach fingers, Handfläche nach palm, zum kleinen Finger hin stärker gebeugt; das Handgelenk
## knickt höchstens um bend.
func rest_hand(side: String, fingers: Vector3, palm: Vector3, curl := 0.2, bend := 0.8) -> void:
	var f := fingers.normalized()
	var fore := forearm(side)
	var ang := fore.angle_to(f)
	if ang > bend and ang < 3.1:
		f = fore.slerp(f, bend / ang).normalized()
	var p := (palm - f * palm.dot(f)).normalized()
	_aim_hand(side, f, p)
	_bend_fingers(side, f, p, [curl * 0.8, curl * 1.15, curl * 0.9], curl * 0.16)
	var g := global_pose("thumb_01_" + side)
	rotate_global("thumb_01_" + side, _limited_arc(g.basis.y.normalized(), (g.basis.y.normalized() + f * 0.9 + p * 0.25).normalized(), 0.35))


## Vorwärtsrichtung des Kopfes in Knochen-Koordinaten (aus der Ruhepose: Figur schaut nach +Z).
func _local_forward(bone_name: String) -> Vector3:
	return rest_global(bone_name).basis.inverse() * Vector3(0, 0, 1)


static func _arc(from: Vector3, to: Vector3) -> Quaternion:
	if from.length() < 1e-6 or to.length() < 1e-6:
		return Quaternion.IDENTITY
	return Quaternion(from.normalized(), to.normalized())


static func _limited_arc(from: Vector3, to: Vector3, max_angle: float) -> Quaternion:
	var q := _arc(from, to)
	var angle := q.get_angle()
	if angle > max_angle:
		q = Quaternion.IDENTITY.slerp(q, max_angle / angle)
	return q
