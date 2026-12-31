extends SceneTree
## Paddel-Haltung auf dem SUP prüfen (SupStroke): alle Stellen im Zug nebeneinander, dazu Abstand von Armen und Händen zu Rumpf und Kopf.
##   Godot --headless --path . -s tools/animation/sup_haltung.gd                  nur messen (Abstand unter 0 = im Körper)
##   Godot --path . --resolution 1600x900 -s tools/animation/sup_haltung.gd -- ORDNER       dazu Bilder von vorne, der Seite und oben

const ROWS := [[1.0, 0.0], [1.0, 1.0], [0.0, 0.0]]      # [Paddelseite, weiter Bogen]; Seite 0 = Zeile mit dem Seitenwechsel
const N := 10


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var worst := INF
	for row in ROWS.size():
		for i in N:
			var c := float(i) / N
			var sw: float = ROWS[row][0]
			if sw == 0.0:
				c = SupStroke.GLIDE
				sw = lerpf(-1.0, 1.0, float(i) / (N - 1))
			var fig: Node3D = (load("res://assets/characters/rider.glb") as PackedScene).instantiate()
			root.add_child(fig)
			fig.position = Vector3(i * 1.9, 0.0, 0.0) + Vector3(0.0, -2.9 * row, 0.0)
			var look := RiderLook.new()
			look.vest = 0
			look.top = row                        # auch in dicker Kleidung
			look.dress(fig)
			var paddle := MeshInstance3D.new()
			paddle.mesh = SupStroke.paddle_mesh()
			paddle.material_override = SupStroke.material(i)
			root.add_child(paddle)
			var board := MeshInstance3D.new()
			board.mesh = SupStroke.board_mesh()
			board.material_override = SupStroke.material(i)
			board.rotation.y = PI
			board.position = fig.position - Vector3(0.0, SupStroke.DECK, 0.0)
			root.add_child(board)
			var rig := HumanRig.new(HumanRig.find_skeleton(fig))
			rig.begin()
			var fr := SupStroke.frame(c, 1.0, 0.0, ROWS[row][1], sw)
			SupStroke.pose_body(rig, fr[2], sw, 1.0, 0.0)
			rig.look_at(rig.global_pose("head").origin + Vector3(0.0, 0.0, 4.0), 1.2)
			SupStroke.hold(rig, paddle, fr[0], fr[1], sw)
			var gaps := _gaps(rig)
			var line := ""
			for k: String in gaps:
				worst = minf(worst, gaps[k])
				line += "%s %+.0f  " % [k, gaps[k] * 100.0]
			var reach := ""
			for side: String in ["l", "r"]:
				var up: float = (sw + 1.0) * 0.5 if side == "r" else (1.0 - sw) * 0.5
				var at: Vector3 = fr[0] + (fr[1] as Vector3) * lerpf(SupStroke.LOW, SupStroke.LENGTH, smoothstep(0.0, 1.0, up))
				if absf(sw) == 1.0:
					reach += " %.0f" % (rig.held_point(side).distance_to(at) * 100.0)
			print("Zeile %d Stelle %.2f Seite %+.1f  Abstand cm: %s Hand neben dem Griff cm:%s" % [row, c, sw, line, reach])
	print("KLEINSTER ABSTAND %.1f cm" % (worst * 100.0))
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		await _shots(args[0])
	quit()


## Kleinster Abstand der Armknochen (Dicke abgezogen) zu Rumpf (Ellipse um die Wirbelsäule) und Kopf (Kugel).
static func _gaps(rig: HumanRig) -> Dictionary:
	var out := {}
	var fit := SupStroke.fit_of(rig)             # kleinere Leute: schmaler Rumpf, dünnere Arme (Kopf fast gleich groß)
	var pelvis := rig.global_pose("pelvis").origin
	var neck := rig.global_pose("neck_01").origin
	var head := rig.global_pose("head").origin + Vector3(0.0, 0.09, 0.03)
	var side := (rig.global_pose("upperarm_l").origin - rig.global_pose("upperarm_r").origin).normalized()
	var axis := neck - pelvis
	var chest := side.cross(axis.normalized()).normalized()
	for s: String in ["l", "r"]:
		var sh := rig.global_pose("upperarm_" + s).origin
		var el := rig.global_pose("lowerarm_" + s).origin
		var ha := rig.global_pose("hand_" + s).origin
		var fi := rig.global_pose("middle_01_" + s).origin
		var body := INF
		var skull := INF
		for part: Array in [[sh, el, 0.055, 0.55], [el, ha, 0.045, 0.0], [ha, fi, 0.04, 0.0]]:
			for i in 9:
				var p := (part[0] as Vector3).lerp(part[1], lerpf(part[3], 1.0, i / 8.0))
				skull = minf(skull, p.distance_to(head) - 0.115 - float(part[2]) * fit)
				var t := (p - pelvis).dot(axis) / axis.length_squared()
				if t > -0.1 and t < 1.0:
					var d := p - (pelvis + axis * t)
					var e := Vector2(d.dot(chest) / (0.13 * fit), d.dot(side) / (0.18 * fit)).length()
					body = minf(body, d.length() * (1.0 - 1.0 / maxf(e, 0.001)) - float(part[2]) * fit)
		out[s + "-Rumpf"] = body
		out[s + "-Kopf"] = skull
	return out


func _shots(dir: String) -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.5, 0.0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.65, 0.72)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.6
	root.add_child(env)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 9.0
	root.add_child(cam)
	cam.make_current()
	var mid := Vector3(1.9 * (N - 1) * 0.5, 0.9 - 2.9, 0.0)
	for v: Array in [["vorne", Vector3(0.0, 1.5, 12.0)], ["schraeg", Vector3(9.0, 2.5, 9.0)], ["hinten", Vector3(-5.0, 2.0, -11.0)]]:
		cam.size = 9.0 if v[0] == "vorne" else 9.5
		cam.look_at_from_position(mid + (v[1] as Vector3), mid)
		for i in 6:
			await process_frame
		root.get_texture().get_image().save_png(dir + "/sup_%s.png" % v[0])
