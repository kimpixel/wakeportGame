extends SceneTree
## Schreibt Bretter (mit Bindungen), Helme und Westen des Spiels für Blender heraus, damit die Vorlagen im Master aussehen wie im Spiel:
##   Godot --path . --position -4000,-4000 --script tools/strand/wear_vorlagen.gd -- ZIELORDNER     (mit Fenster: fotografiert die Muster)
## Danach in Blender tools/strand/wear_vorlagen.py ausführen. Neues Design in BoardLibrary/Helmet/RiderLook: beides noch einmal.

const W := 256
const H := 768
const FIELD := 1.6            # m, Höhe des Bildausschnitts (Breite = ein Drittel)
const VEST_FIELD := 0.66      # Westen: Bild W2 x H, Breite = zwei Drittel
const W2 := 512


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var data := {}
	var view := SubViewport.new()
	view.size = Vector2i(W, H)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.5, 0.5, 0.5)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	view.add_child(env)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = FIELD
	view.add_child(cam)
	for id in BoardLibrary.count():
		var bd := BoardLibrary.make(id)
		view.add_child(bd)
		data["brett_%d" % id] = _dump(bd)
		for mi: MeshInstance3D in bd.find_children("*", "MeshInstance3D", true, false):
			mi.visible = mi.get_parent() == bd
		for side: String in ["oben", "unten"]:
			var s := 1.0 if side == "oben" else -1.0
			cam.transform = Transform3D(Basis(Vector3(s, 0, 0), Vector3(0, 0, -1), Vector3(0, s, 0)), Vector3(0, s, 0))
			for k in 4:
				await process_frame
			view.get_texture().get_image().save_png(out + "/brett_%d_%s.png" % [id, side])
		bd.free()
	for id in Helmet.DESIGNS.size():
		for model: String in ["helm_%d" % id, "helm_%d_haengend" % id]:
			var he := Helmet.for_beach(model)
			view.add_child(he)
			data[model] = _dump(he)
			var d: Dictionary = Helmet.DESIGNS[id]
			data[model].append({"links": _rgb(d["left"]), "rechts": _rgb(d["right"])})
			he.free()
	view.size = Vector2i(W2, H)
	cam.size = VEST_FIELD
	for id in RiderLook.VEST_DESIGNS.size():
		var ve := RiderLook.make_vest(id)
		view.add_child(ve)
		data["weste_%d" % id] = _dump(ve)
		for side: String in ["vorn", "hinten"]:
			var s := 1.0 if side == "vorn" else -1.0
			cam.transform = Transform3D(Basis(Vector3(s, 0, 0), Vector3.UP, Vector3(0, 0, s)), Vector3(0, VEST_FIELD * 0.5, s))
			for k in 4:
				await process_frame
			view.get_texture().get_image().save_png(out + "/weste_%d_%s.png" % [id, side])
		ve.free()
	var f := FileAccess.open(out + "/wear.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	print("WEAR geschrieben ", data.keys())
	quit()


func _rgb(c: Color) -> Array:
	return [c.r, c.g, c.b]


## Flächen im Raum des Bretts/Helms, schon in Blender-Achsen; art: brett (Muster vom Foto), schale (Helm, links/rechts), weste (Muster vom Foto), farbe
func _dump(n: Node3D) -> Array:
	var res := []
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		if not mi.visible:           # fester Kinnriemen bei abgelegten Helmen
			continue
		var xf := n.global_transform.affine_inverse() * mi.global_transform
		for s in mi.mesh.get_surface_count():
			var a: Array = mi.mesh.surface_get_arrays(s)
			var v := []
			for p: Vector3 in a[Mesh.ARRAY_VERTEX]:
				var q := xf * p
				v.append([snappedf(q.x, 0.0001), snappedf(-q.z, 0.0001), snappedf(q.y, 0.0001)])
			var mat := mi.get_active_material(s)
			var kind := "farbe"
			var col := Color(0.1, 0.1, 0.1)
			if mat is BaseMaterial3D:
				col = (mat as BaseMaterial3D).albedo_color
				if (mat as BaseMaterial3D).albedo_texture:
					col = Color(0.07, 0.07, 0.075)
			elif mat is ShaderMaterial:
				var path: String = (mat as ShaderMaterial).shader.resource_path.get_file()
				if path == "wakeboard.gdshader":
					kind = "brett"
				elif path == "helmet.gdshader":
					kind = "schale"
				elif path == "vest.gdshader":
					kind = "weste"
				else:
					for key: String in ["albedo", "c2", "c1"]:
						var w: Variant = (mat as ShaderMaterial).get_shader_parameter(key)
						if w is Color:
							col = w
							break
			var idx: Variant = a[Mesh.ARRAY_INDEX]
			res.append({"v": v, "i": Array(idx) if idx else range(v.size()), "art": kind, "farbe": _rgb(col)})
	return res
