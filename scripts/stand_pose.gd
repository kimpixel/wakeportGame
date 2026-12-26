class_name StandPose
extends RefCounted
## Natürliches Stehen mit Leerlauf-Bewegungen für alle MakeHuman-Figuren (Fahrer am Strand, Vorschau, Strand-Figuren).
## Schultern, Arme und Hände kommen aus dem Mittel des Geh-Clips (BeachWalk), darum fallen die Schultern beim Loslaufen nicht mehr
## herunter: Das Modell selbst ist mit abgespreizten Armen und dadurch hochgezogenen Schultern gebaut.
## Dazu: atmen, Gewicht von einem Bein aufs andere verlagern, umschauen und ab und zu eine Geste.

const ARMS := ["clavicle", "upperarm", "lowerarm", "hand"]
const FINGERS := ["index", "middle", "ring", "pinky"]
const SHIFT := 7.0                   # s: so lange steht man etwa auf einem Bein
const ACT := 9.0                     # s: alle so viele Sekunden eine Geste
enum {LOOK, HIP, ROLL, WRIST, STRETCH}

static var _mean := {}               # Knochen -> mittlere Drehung gegenüber der Brust (Ruhelage = Einheit)


## Mittlere Haltung des Oberkörpers beim Gehen, links und rechts gleich gemacht.
static func _load() -> bool:
	if not _mean.is_empty():
		return true
	if not BeachWalk._load_gait():
		return false
	var frames: Array = BeachWalk._gait_data["gehen"]["frames"]
	var raw := {}
	for bone: String in frames[0][1]:
		if not (bone.ends_with("_l") or bone.ends_with("_r")) or bone.begins_with("thigh") or bone.begins_with("calf") \
				or bone.begins_with("foot") or bone.begins_with("ball"):
			continue
		var sum := Vector4.ZERO
		for f: Array in frames:
			var q: Quaternion = (f[1]["spine_03"] as Quaternion).inverse() * (f[1][bone] as Quaternion)
			var v := Vector4(q.x, q.y, q.z, q.w)
			sum += v if v.dot(sum) >= 0.0 else -v
		sum = sum.normalized()
		raw[bone] = Quaternion(sum.x, sum.y, sum.z, sum.w)
	for bone: String in raw:
		var other: Quaternion = raw[bone.left(-1) + ("r" if bone.ends_with("l") else "l")]
		_mean[bone] = (raw[bone] as Quaternion).slerp(Quaternion(other.x, -other.y, -other.z, other.w), 0.5)
	return true


## Oberkörper-Haltung (Schultern bis Finger) auf die aktuelle Brust setzen.
static func relax_arms(rig: HumanRig, extra := {}) -> void:
	if not _load():
		return
	var chest := (rig.global_pose("spine_03").basis * rig.rest_global("spine_03").basis.inverse()).orthonormalized().get_rotation_quaternion()
	for side: String in ["l", "r"]:
		for b: String in ARMS:
			var bone := b + "_" + side
			if not _mean.has(bone) or rig.idx(bone) < 0:
				continue
			var q: Quaternion = chest * (extra.get(bone, Quaternion.IDENTITY) as Quaternion) * (_mean[bone] as Quaternion)
			rig.set_global(bone, Transform3D(Basis(q) * rig.rest_global(bone).basis, rig.global_pose(bone).origin))
		soft_hand(rig, side)


## Hand locker: Handfläche mehr zum Körper gedreht, Finger leicht gebeugt (im Clip und im Modell sind sie gespreizt gestreckt).
static func soft_hand(rig: HumanRig, side: String, w := 1.0) -> void:
	var sx := 1.0 if side == "l" else -1.0
	var hand := "hand_" + side
	var h := rig.global_pose(hand).origin
	var dir := (rig.global_pose("middle_01_" + side).origin - h).normalized()
	var across := rig.global_pose("index_01_" + side).origin - rig.global_pose("pinky_01_" + side).origin
	var palm := dir.cross(across).normalized() * sx
	var chest := (rig.global_pose("spine_03").basis * rig.rest_global("spine_03").basis.inverse()).orthonormalized()
	var want := chest * Vector3(-sx, 0.0, -0.25)
	want = want - dir * want.dot(dir)
	if want.length() > 0.2:
		var roll := clampf(palm.signed_angle_to(want.normalized(), dir) * 0.75, -0.8, 0.8) * w
		rig.rotate_global("lowerarm_" + side, Quaternion((h - rig.global_pose("lowerarm_" + side).origin).normalized(), roll * 0.4))
		rig.rotate_global(hand, Quaternion(dir, roll * 0.6))
		dir = (rig.global_pose("middle_01_" + side).origin - rig.global_pose(hand).origin).normalized()
		across = rig.global_pose("index_01_" + side).origin - rig.global_pose("pinky_01_" + side).origin
		palm = dir.cross(across).normalized() * sx
	var axis := dir.cross(palm).normalized()
	for i in FINGERS.size():
		for k in 3:
			rig.rotate_global("%s_0%d_%s" % [FINGERS[i], k + 1, side], Quaternion(axis, (0.26 + 0.05 * i) * w))
	rig.rotate_global("thumb_01_" + side, Quaternion(dir, -sx * 0.15 * w))


## Zufallszahl 0..1 je Abschnitt n einer Figur.
static func _rnd(n: int, salt: float) -> float:
	return fposmod(sin(n * 12.9898 + salt * 78.233) * 43758.5453, 1.0)


## Ganze Haltung nach rig.begin(). t = Zeit der Figur, seed = je Figur anders, gestures = auch Gesten der Arme.
## foot_x: Stand gegenüber der Ruhelage enger/weiter. Die Füße stehen fest auf dem Boden.
static func apply(rig: HumanRig, t: float, seed := 0.0, gestures := true, foot_x := 0.78) -> void:
	var hip := rig.rest_global("pelvis").origin
	var k := hip.y / 1.0
	# Gewicht: -1 rechtes Bein, +1 linkes Bein
	var part := t / SHIFT + seed
	var n := int(floorf(part))
	var side_now := 1.0 if n % 2 == 0 else -1.0
	var w := lerpf(side_now, -side_now, smoothstep(0.80 + 0.08 * _rnd(n, seed), 1.0, part - n))
	var breath := sin(t * 1.55)
	var slow := sin(t * 0.43 + seed)
	rig.set_pelvis(hip + Vector3(w * 0.038 + slow * 0.006, -0.022 - 0.004 * slow, 0.012) * k,
		Basis(Vector3.UP, w * 0.07) * Basis(Vector3.BACK, w * 0.055) * Basis(Vector3.RIGHT, 0.02))
	# Geste dieses Abschnitts
	var ap := t / ACT + seed * 1.7
	var an := int(floorf(ap))
	var as_ := (ap - an) * ACT
	var act := int(_rnd(an, seed + 3.0) * 5.0)
	var amount := smoothstep(0.6, 1.7, as_) * (1.0 - smoothstep(ACT - 3.2, ACT - 2.0, as_))
	if not gestures:
		act = LOOK
	# Rücken gleicht das gekippte Becken wieder aus, die Brust hebt sich beim Atmen
	var stretch := amount if act == STRETCH else 0.0
	rig.bend_spine(Quaternion(Vector3.BACK, -w * 0.085) * Quaternion(Vector3.UP, -w * 0.05 + slow * 0.03)
		* Quaternion(Vector3.RIGHT, 0.045 - 0.012 * breath - 0.13 * stretch))
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		var free := maxf(-w * sx, 0.0)          # unbelastetes Bein: Knie locker, Fuß etwas vor und nach außen
		var foot := rig.rest_global("foot_" + side).origin
		foot.x *= foot_x
		foot.z += 0.02 * sx * k
		rig.leg(side, foot, foot + Vector3(sx * (0.16 + 0.12 * free), 0.5, 1.0))
		var yaw := sx * 0.13
		rig.set_end_basis("foot_" + side, Basis(Vector3.UP, yaw) * rig.rest_global("foot_" + side).basis)
	# Arme hängen locker, pendeln ganz leicht nach
	var extra := {}
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		var roll := amount * sin((as_ - 1.0) * 2.6) if act == ROLL else 0.0
		var up := 0.018 * breath + 0.16 * roll
		extra["clavicle_" + side] = Quaternion(Vector3.BACK, sx * up) * Quaternion(Vector3.UP, sx * (0.12 * roll + 0.16 * stretch))
		var swing := Quaternion(Vector3.RIGHT, 0.03 * sin(t * 0.8 + sx + seed)) * Quaternion(Vector3.BACK, sx * (-0.07 + 0.012 * breath + maxf(-w * sx, 0.0) * 0.03))
		for b: String in ["upperarm_", "lowerarm_", "hand_"]:
			extra[b + side] = swing
	relax_arms(rig, extra)
	if amount > 0.001 and act == HIP:
		hand_on_hip(rig, "l" if _rnd(an, seed + 9.0) < 0.5 else "r", amount)
	elif amount > 0.001 and act == WRIST:
		_look_at_hand(rig, amount)
	# Blick: langsam umherschauen
	var head := rig.global_pose("head").origin
	var ln := t / 3.4 + seed
	var li := int(floorf(ln))
	var turn := smoothstep(0.0, 0.22, ln - li)
	var yaw_a := (_rnd(li - 1, seed) - 0.5) * 1.1
	var yaw_b := (_rnd(li, seed) - 0.5) * 1.1
	var yaw := lerpf(yaw_a, yaw_b, turn) * (1.0 if act != WRIST else 1.0 - amount)
	var down := 0.03 + (0.45 * amount if act == WRIST else 0.0)
	rig.look_at(head + Vector3(sin(yaw), -down, cos(yaw)) * 3.0, 0.9)


## Hand locker in die Hüfte, w = Anteil.
static func hand_on_hip(rig: HumanRig, side: String, w: float) -> void:
	var from := rig.snapshot()
	var sx := 1.0 if side == "l" else -1.0
	var k := rig.rest_global("pelvis").origin.y
	var sh := rig.global_pose("upperarm_" + side).origin
	rig.arm(side, rig.global_pose("pelvis").origin + Vector3(sx * 0.195, 0.085, 0.0) * k, sh + Vector3(sx * 0.8, -0.3, -0.35))
	_turn_hand(rig, side, Vector3(-sx * 0.25, -0.55, 0.65))
	rig.blend_from(from, 1.0 - w)


## Finger der Hand in Richtung dir zeigen lassen.
static func _turn_hand(rig: HumanRig, side: String, dir: Vector3) -> void:
	var h := rig.global_pose("hand_" + side).origin
	var now := rig.global_pose("middle_01_" + side).origin - h
	rig.rotate_global("hand_" + side, HumanRig._limited_arc(now, dir, 1.2))


## Auf den linken Unterarm schauen (wie auf die Uhr).
static func _look_at_hand(rig: HumanRig, w: float) -> void:
	var from := rig.snapshot()
	var k := rig.rest_global("pelvis").origin.y
	var sh := rig.global_pose("upperarm_l").origin
	rig.arm("l", sh + Vector3(-0.10, -0.24, 0.31) * k, sh + Vector3(0.35, -0.6, -0.1))
	rig.blend_from(from, 1.0 - w)
