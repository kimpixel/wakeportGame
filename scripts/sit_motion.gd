class_name SitMotion
extends RefCounted
## Hinsetzen, Hinlegen, Hinknien und wieder Aufstehen der eigenen Figur am Strand (BeachActions) als Bewegungsablauf statt Überblendung:
## Füße stehen fest und machen einzelne Schritte, das Becken läuft auf einer Bahn dazwischen, der Oberkörper geht als Gegengewicht vor
## („Nase über die Zehen“), die Hände stützen sich ab. Alle Maße in m im Raum des Sitzes: Ursprung = Sitzpunkt am Boden, +z = Blickrichtung,
## +x = links. Anfang und Ende gehen weich in Stehen bzw. die Sitzhaltung (BeachGuest) über, darum passt es an jeden Sitz.
## Arten: stuhl (Stuhl, Bank), bank (Picknickbank: von hinten übersteigen), kante (Stegkante), liegt (Handtuch), kniet (Hund),
## boden (sitzt im Sand, Gäste), bauch (liegt auf dem Bauch, Kopf nach +z, Gäste).

const TIME := {"stuhl": [1.35, 1.25], "bank": [2.7, 2.6], "kante": [2.4, 2.3], "liegt": [3.0, 2.9], "kniet": [1.35, 1.25], "boden": [2.3, 2.2], "bauch": [3.0, 2.9]}      # s runter, hoch

var kind := "stuhl"
var stand := Vector3.ZERO            # hier steht man davor bzw. danach
var up := false                      # aufstehen
var _g: BeachGuest
var _u := 0.9                        # Beckenhöhe im Stand
var _p := Vector3.ZERO               # Becken im Sitzen
var _f := {}                         # Füße im Sitzen: Transform3D im Skelettraum
var _h := {}                         # Hände im Sitzen
var _body: Array = []                # [t, Becken, Neigung Becken, Neigung Rücken]
var _steps := {"l": [], "r": []}     # [t0, t1, nach, Hub, seitlich hinaus]
var _hands: Array = []               # [Seite, t0, t1, t2, t3, Punkt oder "knie", Finger]


func time() -> float:
	var t: float = TIME[kind][1 if up else 0]
	return t + (0.6 if kind == "stuhl" and absf(stand.x) > 0.2 else 0.0)


static func _soft(a: float, b: float, x: float) -> float:
	var k := clampf((x - a) / (b - a), 0.0, 1.0)
	return k * k * k * (k * (k * 6.0 - 15.0) + 10.0)


func _sx(side: String) -> float:
	return 1.0 if side == "l" else -1.0


## Fuß im Stand am Platz p
func _foot(side: String, p: Vector3) -> Vector3:
	return p + Vector3(_sx(side) * 0.10, 0.085, 0.0)


## Bahn aufstellen. rig trägt gerade die fertige Sitzhaltung.
func prepare(guest: BeachGuest) -> void:
	_g = guest
	var rig := guest.rig
	var s := guest._s
	_u = guest._u * s
	_p = rig.global_pose("pelvis").origin * s
	for side: String in ["l", "r"]:
		_f[side] = rig.global_pose("foot_" + side)
		_h[side] = rig.global_pose("hand_" + side)
	_body.clear()
	_hands.clear()
	_steps = {"l": [], "r": []}
	var y := stand.y
	var top := Vector3(stand.x, y + _u, stand.z - 0.02)
	match kind:
		"stuhl":
			var aside := absf(stand.x) > 0.2
			var feet_z := (((_f["l"] as Transform3D).origin.z + (_f["r"] as Transform3D).origin.z) * 0.5) * s
			if not up:
				var t := 0.22 if aside else 0.0      # erst zur Seite vor den Stuhl treten
				_body = [[0.0, top, 0.0, 0.0]]
				if aside:
					_body.append([0.24, Vector3(stand.x * 0.45, y + _u * 0.93, lerpf(stand.z, 0.18, 0.5)), 0.22, 0.20])
				_body.append_array([[0.30 + t, Vector3(stand.x * 0.08, y + _u * 0.86, minf(stand.z, feet_z) - 0.17), 0.36, 0.28],
					[0.58 + t * 0.6, Vector3(0.0, _p.y + 0.13, lerpf(_p.z, feet_z, 0.20)), 0.52, 0.34],
					[0.74 + t * 0.35, _p + Vector3(0.0, 0.006, 0.02), 0.36, 0.24], [1.0, _p, 0.0, 0.0]])
				_step_in(0.02, 0.24, 0.22, 0.46)
				var to := "sitz" if _g.d.has("platte") else "knie"       # am Tisch gleich auf die Platte
				_hands = [["l", 0.22 + t, 0.48 + t, 2.0, 3.0, to], ["r", 0.26 + t, 0.52 + t, 2.0, 3.0, to]]
			else:
				_body = [[0.0, _p, 0.0, 0.0], [0.24, _p + Vector3(0.0, 0.004, 0.05), 0.42, 0.40],
					[0.46, Vector3(0.0, _p.y + 0.15, lerpf(_p.z, feet_z, 0.42)), 0.60, 0.40],
					[0.72, Vector3(stand.x * 0.35, y + _u * 0.88, lerpf(feet_z, stand.z, 0.4) - 0.07), 0.24, 0.20], [1.0, top, 0.0, 0.0]]
				_step_out(0.46, 0.72, 0.68, 0.94)
				var to := "sitz" if _g.d.has("platte") else "knie"
				_hands = [["l", -2.0, -1.0, 0.42, 0.66, to], ["r", -2.0, -1.0, 0.46, 0.70, to]]
		"bank":
			var over := _p.y + 0.02                  # so hoch muss der Fuß über die Bank
			var fr := (_f["r"] as Transform3D).origin * s
			var fl := (_f["l"] as Transform3D).origin * s
			var h: float = (_g.d["platte"] as Dictionary)["h"] if _g.d.has("platte") else 0.75
			var tl := Vector3(0.24, h + 0.035, float((_g.d["platte"] as Dictionary)["l"]) + 0.10) if _g.d.has("platte") and (_g.d["platte"] as Dictionary)["l"] < INF else Vector3(0.24, h, 0.4)
			var tr := Vector3(-0.24, tl.y, tl.z)
			var tip := Vector3(-0.05, y + _u * 0.96, -0.12)
			var low := Vector3(-0.07, y + _u * 0.80, -0.04)      # halb gehockt über der Bank, bis das zweite Bein drüber ist
			if not up:
				_body = [[0.0, top, 0.0, 0.0], [0.16, top + Vector3(0.07, -0.02, 0.02), 0.05, 0.05], [0.40, tip, 0.22, 0.22],
					[0.54, low, 0.38, 0.30], [0.72, low + Vector3(-0.03, -0.03, 0.0), 0.36, 0.32], [0.88, _p + Vector3(0.0, 0.02, -0.01), 0.24, 0.20], [1.0, _p, 0.0, 0.0]]
				_steps["r"] = [[0.08, 0.40, fr, over, 0.06]]
				_steps["l"] = [[0.44, 0.76, fl, over, 0.20]]
				_hands = [["l", 0.22, 0.42, 2.0, 3.0, tl], ["r", 0.26, 0.46, 2.0, 3.0, tr]]
			else:
				_body = [[0.0, _p, 0.0, 0.0], [0.13, _p + Vector3(0.0, 0.02, 0.0), 0.28, 0.26], [0.28, low + Vector3(-0.03, -0.03, 0.0), 0.38, 0.32], [0.46, low, 0.38, 0.30],
					[0.62, tip, 0.24, 0.24], [0.86, top + Vector3(0.05, -0.02, 0.0), 0.05, 0.05], [1.0, top, 0.0, 0.0]]
				_steps["l"] = [[0.24, 0.56, _foot("l", stand), over, 0.20]]
				_steps["r"] = [[0.60, 0.92, _foot("r", stand), over, 0.06]]
				_hands = [["l", -2.0, -1.0, 0.60, 0.78, tl], ["r", -2.0, -1.0, 0.60, 0.80, tr]]
		"kante":
			var back := Vector3(0.0, 0.03, -0.44)
			if not up:
				_body = [[0.0, top, 0.0, 0.0], [0.26, Vector3(0.0, y + _u * 0.55, stand.z - 0.22), 0.42, 0.36],
					[0.42, Vector3(0.0, _p.y + 0.08, _p.z - 0.27), 0.06, 0.26], [0.52, _p + Vector3(0.0, 0.0, -0.27), -0.18, 0.24],
					[0.78, _p + Vector3(0.0, 0.02, -0.12), -0.14, 0.16], [0.92, _p + Vector3(0.0, 0.005, -0.01), -0.04, 0.06], [1.0, _p, 0.0, 0.0]]
				_steps["r"] = [[0.48, 0.78, (_f["r"] as Transform3D).origin * s, 0.07, 0.03]]
				_steps["l"] = [[0.58, 0.88, (_f["l"] as Transform3D).origin * s, 0.07, 0.03]]
				_hands = [["l", 0.18, 0.38, 2.0, 3.0, back + Vector3(0.27, 0, 0)], ["r", 0.22, 0.42, 2.0, 3.0, back + Vector3(-0.27, 0, 0)]]
			else:
				_body = [[0.0, _p, 0.0, 0.0], [0.18, _p + Vector3(0.0, 0.02, -0.12), -0.18, 0.16], [0.36, _p + Vector3(0.0, 0.01, -0.27), -0.12, 0.30], [0.46, _p + Vector3(0.0, 0.03, -0.24), 0.12, 0.40],
					[0.60, Vector3(0.0, _p.y + 0.24, _p.z - 0.18), 0.50, 0.44], [0.76, Vector3(0.0, y + _u * 0.66, stand.z - 0.16), 0.46, 0.34], [1.0, top, 0.0, 0.0]]
				_steps["l"] = [[0.08, 0.36, _foot("l", stand), 0.07, 0.03]]
				_steps["r"] = [[0.16, 0.44, _foot("r", stand), 0.07, 0.03]]
				_hands = [["l", -2.0, -1.0, 0.50, 0.64, back + Vector3(0.27, 0, 0)], ["r", -2.0, -1.0, 0.53, 0.67, back + Vector3(-0.27, 0, 0)]]
		"liegt":
			var back := Vector3(0.0, 0.03, -0.30)
			var flat := -PI * 0.5
			if not up:
				_body = [[0.0, top, 0.0, 0.0], [0.17, Vector3(0.0, y + _u * 0.55, stand.z - 0.20), 0.46, 0.36], [0.31, Vector3(0.0, 0.20, 0.06), 0.02, 0.26],
					[0.39, Vector3(0.0, 0.115, 0.01), -0.16, 0.22], [0.60, Vector3(0.0, 0.115, 0.0), -0.45, 0.20], [0.76, Vector3(0.0, 0.115, 0.0), -1.02, 0.30],
					[0.92, _p, flat, 0.10], [1.0, _p, flat, 0.06]]
				_steps["r"] = [[0.40, 0.60, (_f["r"] as Transform3D).origin * s, 0.03, 0.0]]
				_steps["l"] = [[0.47, 0.67, (_f["l"] as Transform3D).origin * s, 0.03, 0.0]]
				_hands = [["l", 0.14, 0.29, 0.72, 0.90, back + Vector3(0.28, 0, 0)], ["r", 0.17, 0.32, 0.70, 0.88, back + Vector3(-0.28, 0, 0)]]
			else:
				_body = [[0.0, _p, flat, 0.06], [0.10, _p, -1.42, 0.24], [0.28, Vector3(0.0, 0.115, 0.0), -0.60, 0.40], [0.42, Vector3(0.0, 0.115, 0.02), -0.05, 0.36],
					[0.56, Vector3(0.0, 0.14, 0.08), 0.28, 0.48], [0.70, Vector3(0.0, 0.36, 0.20), 0.62, 0.46], [0.84, Vector3(0.0, y + _u * 0.72, stand.z - 0.15), 0.46, 0.32], [1.0, top, 0.0, 0.0]]
				_steps["r"] = [[0.28, 0.46, _foot("r", stand), 0.05, 0.0]]
				_steps["l"] = [[0.34, 0.52, _foot("l", stand), 0.05, 0.0]]
				_hands = [["l", 0.06, 0.22, 0.60, 0.74, back + Vector3(0.28, 0, 0)], ["r", 0.04, 0.20, 0.64, 0.78, back + Vector3(-0.28, 0, 0)]]
		"kniet":
			var half := Vector3(0.0, y + 0.50, stand.z - 0.06)
			if not up:                               # rechtes Knie zuerst, dann das linke
				_body = [[0.0, top, 0.0, 0.0], [0.24, top + Vector3(0.03, -0.12, -0.05), 0.12, 0.10], [0.52, half, 0.12, 0.14], [0.80, _p + Vector3(0.0, 0.07, 0.03), 0.18, 0.18], [1.0, _p, 0.15, 0.10]]
				_steps["r"] = [[0.02, 0.36, (_f["r"] as Transform3D).origin * s, 0.05, 0.0]]
				_steps["l"] = [[0.52, 0.82, (_f["l"] as Transform3D).origin * s, 0.03, 0.02]]
				_hands = [["l", 0.20, 0.42, 2.0, 3.0, "knie"]]
			else:
				_body = [[0.0, _p, 0.15, 0.10], [0.22, _p + Vector3(0.0, 0.10, 0.03), 0.20, 0.18], [0.46, half, 0.20, 0.22], [0.74, top + Vector3(0.02, -0.14, -0.05), 0.22, 0.18], [1.0, top, 0.0, 0.0]]
				_steps["l"] = [[0.14, 0.42, _foot("l", stand), 0.06, 0.03]]
				_steps["r"] = [[0.58, 0.88, _foot("r", stand), 0.05, 0.0]]
				_hands = [["l", 0.32, 0.48, 0.66, 0.84, "knie"]]
		"boden":                                     # in die Hocke, Hände hinter sich in den Sand, Gesäß ab, Beine vor (und umgekehrt)
			var back := Vector3(0.0, 0.03, -0.28)
			if not up:
				_body = [[0.0, top, 0.0, 0.0], [0.24, Vector3(0.0, y + _u * 0.55, stand.z - 0.20), 0.46, 0.36], [0.46, Vector3(0.0, 0.24, 0.10), 0.08, 0.30],
					[0.62, Vector3(0.0, _p.y + 0.02, 0.03), -0.16, 0.22], [0.88, _p + Vector3(0.0, 0.005, 0.0), -0.14, 0.12], [1.0, _p, -0.12, 0.06]]
				_steps["r"] = [[0.58, 0.82, (_f["r"] as Transform3D).origin * s, 0.03, 0.0]]
				_steps["l"] = [[0.66, 0.90, (_f["l"] as Transform3D).origin * s, 0.03, 0.0]]
				_hands = [["l", 0.26, 0.44, 0.78, 0.94, back + Vector3(0.27, 0, 0)], ["r", 0.29, 0.47, 0.76, 0.92, back + Vector3(-0.27, 0, 0)]]
			else:
				_body = [[0.0, _p, -0.12, 0.06], [0.14, _p + Vector3(0.0, 0.01, 0.02), -0.10, 0.30], [0.38, Vector3(0.0, _p.y + 0.05, 0.08), 0.25, 0.46],
					[0.58, Vector3(0.0, 0.36, 0.20), 0.60, 0.46], [0.80, Vector3(0.0, y + _u * 0.72, stand.z - 0.15), 0.46, 0.32], [1.0, top, 0.0, 0.0]]
				_steps["r"] = [[0.10, 0.34, _foot("r", stand), 0.05, 0.0]]
				_steps["l"] = [[0.18, 0.42, _foot("l", stand), 0.05, 0.0]]
				_hands = [["l", 0.04, 0.20, 0.52, 0.68, back + Vector3(0.27, 0, 0)], ["r", 0.02, 0.18, 0.56, 0.72, back + Vector3(-0.27, 0, 0)]]
		"bauch":                                     # hinknien, Hände vor sich in den Sand, auf den Bauch (und umgekehrt: hochdrücken, Knie unter den Körper)
			var flat := PI * 0.5
			var front := Vector3(0.0, 0.03, 0.44)
			if not up:
				_body = [[0.0, top, 0.0, 0.0], [0.20, Vector3(0.0, y + _u * 0.60, stand.z - 0.04), 0.50, 0.36], [0.40, Vector3(0.0, 0.40, stand.z + 0.06), 0.80, 0.20],
					[0.60, Vector3(0.0, 0.30, -0.08), 1.20, -0.20], [0.84, _p + Vector3(0.0, 0.03, 0.0), 1.45, -0.50], [1.0, _p, flat, -0.60]]
				_steps["r"] = [[0.26, 0.52, (_f["r"] as Transform3D).origin * s, 0.04, 0.0]]
				_steps["l"] = [[0.40, 0.66, (_f["l"] as Transform3D).origin * s, 0.04, 0.0]]
				_hands = [["l", 0.28, 0.44, 0.84, 0.96, front + Vector3(0.24, 0, 0)], ["r", 0.31, 0.47, 0.82, 0.94, front + Vector3(-0.24, 0, 0)]]
			else:
				_body = [[0.0, _p, flat, -0.60], [0.16, _p + Vector3(0.0, 0.03, 0.0), 1.45, -0.50], [0.36, Vector3(0.0, 0.30, -0.10), 1.15, -0.20],
					[0.56, Vector3(0.0, 0.40, stand.z + 0.08), 0.75, 0.25], [0.76, Vector3(0.0, y + _u * 0.62, stand.z - 0.05), 0.50, 0.36], [1.0, top, 0.0, 0.0]]
				_steps["r"] = [[0.32, 0.58, _foot("r", stand), 0.06, 0.0]]
				_steps["l"] = [[0.46, 0.72, _foot("l", stand), 0.06, 0.0]]
				_hands = [["l", 0.02, 0.16, 0.54, 0.70, front + Vector3(0.24, 0, 0)], ["r", 0.04, 0.18, 0.56, 0.72, front + Vector3(-0.24, 0, 0)]]


## Seitlich vor den Stuhl treten: der Fuß auf der Stuhlseite zuerst. Von vorn sind es nur kleine Korrekturen im Stand.
func _step_in(a0: float, a1: float, b0: float, b1: float) -> void:
	var first := "r" if stand.x > 0.0 else "l"
	var wide := absf(stand.x) > 0.2
	for side: String in ["l", "r"]:
		var to := (_f[side] as Transform3D).origin * _g._s
		_steps[side] = [[a0 if side == first else b0, a1 if side == first else b1, to, 0.07 if wide else 0.025, 0.0]]


func _step_out(a0: float, a1: float, b0: float, b1: float) -> void:
	var first := "l" if stand.x > 0.0 else "r"
	var wide := absf(stand.x) > 0.2
	for side: String in ["l", "r"]:
		_steps[side] = [[a0 if side == first else b0, a1 if side == first else b1, _foot(side, stand), 0.07 if wide else 0.025, 0.0]]


## Glatte Bahn durch die Stützpunkte: [Becken, (Neigung Becken, Neigung Rücken)]
func _track(k: float) -> Array:
	var i := 0
	while i < _body.size() - 2 and k > float(_body[i + 1][0]):
		i += 1
	var a: Array = _body[i]
	var b: Array = _body[i + 1]
	var ta: float = a[0]
	var span := float(b[0]) - ta
	var w := clampf((k - ta) / span, 0.0, 1.0)
	var pre: Array = _body[i - 1] if i > 0 else a
	var post: Array = _body[i + 2] if i + 2 < _body.size() else b
	var t_pre := float(pre[0]) - ta if i > 0 else -span
	var t_post := float(post[0]) - ta if i + 2 < _body.size() else span * 2.0
	var p := (a[1] as Vector3).cubic_interpolate_in_time(b[1], pre[1], post[1], w, span, t_pre, t_post)
	var q := Vector2(a[2], a[3]).cubic_interpolate_in_time(Vector2(b[2], b[3]), Vector2(pre[2], pre[3]), Vector2(post[2], post[3]), w, span, t_pre, t_post)
	return [p, q]


## Haltung bei k (0..1). Das Skelett ist in Ruhe (rig.begin()); Punkte im Raum des Sitzes.
func apply(k: float) -> void:
	var rig := _g.rig
	var s := _g._s
	var b := _track(k)
	var ang: Vector2 = b[1]
	rig.set_pelvis((b[0] as Vector3) / s, Basis(Vector3.RIGHT, ang.x))
	rig.bend_spine(Quaternion(Vector3.RIGHT, ang.y))
	StandPose.relax_arms(rig)
	var hang := Quaternion(Vector3.RIGHT, -0.9 * maxf(ang.x + ang.y, 0.0))      # beim Vorbeugen hängen die Arme senkrecht, nicht nach hinten
	for side: String in ["l", "r"]:
		rig.rotate_global("upperarm_" + side, hang)
		var sx := _sx(side)
		var sit: Transform3D = _f[side]
		var from := sit.origin * s if up else _foot(side, stand)
		var at := from
		var w := 0.0
		var wide := 0.0
		for st: Array in _steps[side]:
			w = _soft(st[0], st[1], k)
			var bow := sin(PI * w)
			var high := maxf(from.y, (st[2] as Vector3).y) + float(st[3]) if float(st[3]) > 0.15 else 0.0
			at = from.lerp(st[2], w)
			if kind == "kante":                      # erst über die Kante hinaus, dann hinunter (und umgekehrt)
				at.y = lerpf(from.y, (st[2] as Vector3).y, _soft(0.0, 0.6, w) if up else _soft(0.4, 1.0, w))
			wide = float(st[4]) * bow * (3.0 if high > 0.0 else 0.0)
			if high > 0.0:                           # hoch über Bank oder Kante: erst heben, dann hinüber
				at.y = lerpf(at.y, maxf(high, at.y), pow(bow, 0.7))
			else:
				at.y += float(st[3]) * bow
			at.x += sx * float(st[4]) * bow
		var hip := rig.global_pose("thigh_" + side).origin
		var foot := at / s
		# Knie zeigen nach vorn; liegt der Fuß weit vorn, nach oben
		var pole := (hip + foot) * 0.5 + Vector3(sx * (0.10 + wide), 0.9 if foot.z > hip.z + 0.1 else 0.25, 0.9)
		rig.leg(side, foot, pole)
		var flat := (Basis(Vector3.UP, sx * 0.14) * rig.rest_global("foot_" + side).basis).get_rotation_quaternion()
		var last := sit.basis.orthonormalized().get_rotation_quaternion()
		rig.set_end_basis("foot_" + side, Basis(last.slerp(flat, w) if up else flat.slerp(last, w)))
	for h: Array in _hands:
		var w := _soft(h[1], h[2], k) * (1.0 - _soft(h[3], h[4], k))
		if w <= 0.001:
			continue
		var side: String = h[0]
		var sx := _sx(side)
		var snap := rig.snapshot()
		var sh := rig.global_pose("upperarm_" + side).origin
		if h[5] is String and h[5] == "sitz":        # gleich dorthin, wo sie im Sitzen liegt
			rig.arm(side, (_h[side] as Transform3D).origin, sh + Vector3(sx * 0.55, -0.6, -0.1))
			rig.rest_hand(side, Vector3(-sx * 0.5, -0.04, 1.0), Vector3.DOWN, 0.07)
		elif h[5] is String:                         # aufs Knie stützen
			var hip := rig.global_pose("thigh_" + side).origin
			var knee := rig.global_pose("calf_" + side).origin
			var along := (knee - hip).normalized()
			var out := (Vector3(0.0, 0.7, 0.7) - along * along.dot(Vector3(0.0, 0.7, 0.7))).normalized()
			rig.arm(side, hip.lerp(knee, 0.80) + out * 0.095 - along * 0.07, sh + Vector3(sx * 0.7, -0.3, -0.4))
			rig.rest_hand(side, along + Vector3(-sx * 0.2, -0.1, 0.0), -out, 0.22, 1.1)
		else:
			var at := (h[5] as Vector3) / s
			var behind := at.z < 0.0
			rig.arm(side, at + Vector3(0.0, 0.03, 0.0), sh + (Vector3(sx * 0.5, -0.2, -0.8) if behind else Vector3(sx * 0.6, -0.5, -0.1)))
			rig.rest_hand(side, Vector3(sx * 0.75, 0.0, -0.45) if behind else Vector3(-sx * 0.3, 0.0, 1.0), Vector3.DOWN, 0.06, 1.35)
		rig.blend_from(snap, 1.0 - w)
	var head := rig.global_pose("head").origin       # schaut kurz, wohin er sich setzt bzw. tritt
	var look := sin(PI * clampf(k * 1.25, 0.0, 1.0))
	if kind != "liegt" or (k < 0.45 if not up else k > 0.5):
		rig.look_at(head + Vector3(0.0, -0.45 * look, 1.0), 1.0)


## Anteil der Haltung vorher bzw. nachher (BeachActions mischt).
func blend_start(k: float) -> float:
	return 1.0 - _soft(0.0, 0.16, k)


func blend_end(k: float) -> float:
	return _soft(0.80, 1.0, k)
