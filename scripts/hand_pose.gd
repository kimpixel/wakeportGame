class_name HandPose
## Hand-Vorlagen fürs Wakeboarden: feste Fingerhaltungen (offen, bereit, griff) und die Bewegungen dazwischen (greifen, loslassen).
## Alle Haltungen und Tricks nehmen diese Vorlagen, nie eigene Fingerwinkel. Werte in assets/poses/haende.json, eingestellt in der
## Hand-Werkstatt (Animations-Katalog, http://localhost:8791/haende); tools/animation/haende.html rechnet genauso.
## Winkel in Grad, unabhängig vom Körper: Finger [Grundgelenk, Mittelgelenk, Endgelenk, Spreizen zur Daumenseite], 0 = gerade nach vorne;
## Daumen [Abspreizen, vor die Handfläche, Drehen, Mittelgelenk, Endgelenk].

const FILE := "res://assets/poses/haende.json"
const FINGERS := ["index", "middle", "ring", "pinky", "thumb"]

static var _data := {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return _data


## Dauer einer Bewegung ("greifen", "loslassen") in s.
static func duration(anim: String) -> float:
	return data()["animationen"][anim]["dauer"]


## Stelle in "greifen" (0..1), bis zu der die Hand offen bleibt: weiter geht es erst, wenn sie an der Stange liegt.
static func contact() -> float:
	return data()["animationen"]["greifen"]["kontakt"]


## Alle Posen für eine Hand dieses Skeletts: Pose -> Finger -> lokale Drehungen der drei Glieder.
static func build(rig: HumanRig, side: String) -> Dictionary:
	var hand := rig.rest_global("hand_" + side)
	var f := (rig.rest_global("middle_01_" + side).origin - hand.origin).normalized()                       # Fingerrichtung
	var a := rig.rest_global("index_01_" + side).origin - rig.rest_global("pinky_01_" + side).origin
	a = (a - f * a.dot(f)).normalized()                                                                       # zur Daumenseite
	var s := 1.0 if side == "l" else -1.0
	var p := f.cross(a) * s                                                                                   # Handfläche
	var out := {}
	for pose: String in data()["posen"]:
		var fingers := {}
		for g: String in FINGERS:
			var w: Array = (data()["posen"][pose][g] as Array).map(func(v: float) -> float: return deg_to_rad(v))
			var q: Array[Basis] = []
			var d: Array[Vector3] = []
			for k in 3:
				q.append(rig.rest_global("%s_0%d_%s" % [g, k + 1, side]).basis.orthonormalized())
				d.append(q[k].y)
			# Beugeachse aus der Ruhehaltung: das Modell hat leicht gebeugte, gespreizte Finger
			var x := (d[1] if g == "thumb" else d[0]).cross(d[2]).normalized()
			var glob: Array[Basis] = []
			if g == "thumb":
				var dir: Vector3 = (f * cos(w[0]) + a * sin(w[0])) * cos(w[1]) + p * sin(w[1])
				var turn := Basis(dir.normalized(), w[2] * s) * Basis(Quaternion(d[0], dir.normalized()))
				glob.append(turn * q[0])
				for k: int in [1, 2]:
					turn = Basis((turn * x).normalized(), w[2 + k]) * turn
					glob.append(turn * q[k])
			else:
				var d0: Vector3 = f * cos(w[3]) + a * sin(w[3])
				var axis := d0.cross(p).normalized()
				var bend := 0.0
				for k in 3:
					bend += w[k]
					glob.append(HumanRig._frame_rot(d[k], x, d0 * cos(bend) + p * sin(bend), axis) * q[k])
			var local: Array[Quaternion] = []
			for k in 3:
				var parent := hand.basis.orthonormalized() if k == 0 else glob[k - 1]
				local.append((parent.inverse() * glob[k]).get_rotation_quaternion())
			fingers[g] = local
		out[pose] = fingers
	return out


## Finger g bei x (0..1) einer Bewegung: [Pose vorher, Pose nachher, Anteil]. Jeder Finger beginnt um seinen Versatz später.
static func step(anim: String, g: String, x: float) -> Array:
	var an: Dictionary = data()["animationen"][anim]
	var late: Dictionary = an["versatz"]
	var y := clampf((x - float(late[g])) / (1.0 - float(late.values().max())), 0.0, 1.0)
	var keys: Array = an["ablauf"]
	var i := 0
	while i < keys.size() - 2 and y >= float(keys[i + 1][0]):
		i += 1
	return [keys[i][1], keys[i + 1][1], smoothstep(float(keys[i][0]), float(keys[i + 1][0]), y)]
