extends "res://tools/website/film.gd"
## Standbilder vom Kopf einer Strand-Figur (BeachPeople) im laufenden Spiel, zum Beurteilen von Haut, Haar und Mimik. Am Spiel ändert das nichts.
##   node tools/godot.js --resolution 1920x1080 --fixed-fps 30 -s tools/character/npc/nahbild.gd -- --bg --strand --scenario=afterhour
##     --set=quality=4 --alles --allein --ziel=ORDNER --nah=ID,NAME[,wert=ZAHL…];…
## Die Figur steht still, schaut in die Kamera und hat die Sonne schräg von vorn. Werte je Bild:
##   grad   Kamera seitlich um die Figur (0 = genau von vorn)      sonne  Winkel zwischen Blick und Sonne (Standard 50)
##   weit   m bis zum Kopf (1.1)     fov  Bildwinkel (20)          blende Radius der Öffnung in cm (0.6, 0 = alles scharf)
##   u, w   Platz in Hauskoordinaten des Shops (freier Sand in der Sonne)
##   haut   Haut-Effekt (Licht dringt ein), 0 = aus                lachen, zwinkern_l, zwinkern_r  Mimik 0..1
##   ruhe   s bis zum Bild (1.6), kurz für Bildfolgen: mit --mimik=… des Spiels sieht man so den Ablauf
## --formen=ORDNER  Gesichter mit Mimik aus ORDNER/ID.glb (Probelauf von mimik.mjs --ziel), nur für diese Aufnahme

const RUHE := 1.6                    # s je Bild: Stoff, Blick und Global Illumination kommen zur Ruhe
const SPIELER := 3.4                 # m vor der Figur: weit genug weg, damit sie keine Faust hinhält (FistBump.SEE)

var _shots: Array = []
var _dir := ""
var _faces := ""
var _next := 2.5
var _now: Array = []
var _who: Dictionary = {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--nah="):
			for s in a.substr(6).split(";", false):
				var p := s.split(",")
				var w := {"grad": 0.0, "sonne": 50.0, "weit": 1.1, "fov": 20.0, "blende": 0.6, "haut": 0.3, "u": 1.0, "w": -11.5, "ruhe": RUHE}
				for i in range(2, p.size()):
					w[p[i].get_slice("=", 0)] = p[i].get_slice("=", 1).to_float()
				_shots.append([p[0], p[1], w])
		elif a.begins_with("--ziel="):
			_dir = a.substr(7)
		elif a.begins_with("--formen="):
			_faces = a.substr(9)
	super()


func _process(delta: float) -> bool:
	super(delta)
	var g := current_scene
	if g == null or not _ready_done or g.walk.people == null:
		return false
	if _now.is_empty():
		if _shots.is_empty():
			quit()
			return false
		_now = _shots.pop_front()
		_next = _t + float(_now[2]["ruhe"])
		_stage(g)
	_look(g)
	if _t >= _next:
		_open = _now[2]["blende"] * 0.01
		var img := _through_lens() if _open > 0.0 else root.get_texture().get_image()
		img.save_png(_dir.path_join("%s.png" % _now[1]))
		print("NAHBILD ", _now[1])
		_now = []
	return false


func _stage(g: Node) -> void:
	g.walk._fig.visible = false
	for s: Dictionary in g.walk.people._all:
		if s["d"]["id"] != _now[0]:
			continue
		_who = s
		s["service"] = null                  # keine Bedienung, keine Gesten: ruhig stehen
		s["d"] = {"id": _now[0], "scale": s["d"]["scale"], "face": Vector2.ZERO}
		var p := BeachWalk.house(_now[2]["u"], _now[2]["w"])
		var fig: Node3D = s["fig"]
		fig.position = Vector3(p.x, g.walk._floor_at(p.x, p.y), p.y)
		var sun: Vector3 = g.weather.sun.global_basis.z
		s["yaw"] = atan2(sun.x, sun.z) + deg_to_rad(_now[2]["sonne"])
		fig.rotation.y = s["yaw"]
		for o: Dictionary in g.walk.people._all:       # die anderen aus dem Bild
			(o["fig"] as Node3D).visible = o == s
		_skin_light(s["fig"], _now[2]["haut"])
		_face(s)


func _face(s: Dictionary) -> void:
	var id: String = s["d"]["id"]
	if _faces == "" and not (_now[2].has("lachen") or _now[2].has("zwinkern_l") or _now[2].has("zwinkern_r")):
		return                               # Ablauf des Spiels zeigen (--mimik)
	for mi: MeshInstance3D in (s["fig"] as Node3D).find_children("haut*", "MeshInstance3D", true, false):
		if _faces != "" and not mi.has_meta("gesicht"):
			mi.set_meta("gesicht", true)
			var doc := GLTFDocument.new()
			var state := GLTFState.new()
			if doc.append_from_file(_faces.path_join(id + ".glb"), state) == OK:
				var scene := doc.generate_scene(state)
				for neu: MeshInstance3D in scene.find_children("haut*", "MeshInstance3D", true, false):
					mi.mesh = neu.mesh
					mi.skin = neu.skin
				scene.free()
		for n: String in ["lachen", "zwinkern_l", "zwinkern_r"]:
			var i := mi.find_blend_shape_by_name(n)
			if i >= 0:
				mi.set_blend_shape_value(i, _now[2].get(n, 0.0))
			elif _now[2].has(n):
				print("NAHBILD Form fehlt: ", id, " ", n)


func _look(g: Node) -> void:
	var fig: Node3D = _who["fig"]
	var sk: Skeleton3D = (_who["rig"] as HumanRig).skeleton
	var head: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("head")).origin + Vector3.UP * 0.05
	var d := Vector3(sin(fig.rotation.y), 0.0, cos(fig.rotation.y))
	var to := d.rotated(Vector3.UP, deg_to_rad(_now[2]["grad"]))
	g.walk._body.position = fig.position + d * SPIELER
	if _cam == null:
		_cam = Camera3D.new()
		_cam.far = 4000.0
		g.add_child(_cam)
	_cam.current = true
	_cam.fov = _now[2]["fov"]
	_cam.global_position = head + to * float(_now[2]["weit"])
	_cam.look_at(head, Vector3.UP)
	_sharp = float(_now[2]["weit"]) - 0.09       # auf die Augen


## Der Haut-Effekt fehlt dem Stoff-Shader, den diese Figuren tragen (ClothSim): hier nur fürs Bild eine Fassung mit ihm.
func _skin_light(fig: Node3D, power: float) -> void:
	for mi: MeshInstance3D in fig.find_children("*", "MeshInstance3D", true, false):
		var m := mi.get_surface_override_material(0) as ShaderMaterial
		if m == null or not m.shader or not "sampler2D weg" in m.shader.code:
			continue
		if not mi.has_meta("ohne"):
			mi.set_meta("ohne", m.shader)
		var sh := Shader.new()
		sh.code = (mi.get_meta("ohne") as Shader).code
		if power > 0.0:
			sh.code = sh.code.replace("render_mode cull_back;", "render_mode cull_back, sss_mode_skin;").replace("\tSPECULAR = 0.5;", "\tSPECULAR = 0.5;\n\tSSS_STRENGTH = %.3f;" % power)
		m.shader = sh
