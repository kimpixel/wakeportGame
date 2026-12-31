extends SceneTree
## Schreibt die Pflanzen-Netze des Spiels (scripts/terrain.gd) für Blender heraus, damit die Vorlagen im Master aussehen
## wie im Spiel:  Godot --headless --path . --script tools/strand/pflanzen_vorlagen.gd -- ZIELORDNER
## Danach in Blender tools/strand/pflanzen_vorlagen.py ausführen.

func _init() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var t := Terrain.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 5
	ball.rings = 2
	for needles: bool in [true, false]:
		var img := t._foliage_texture(needles).get_image()
		img.get_region(Rect2i(0, 0, img.get_width(), img.get_width())).save_png(out + ("/nadel.png" if needles else "/blatt.png"))
	var pine: Mesh = t._pine_mesh(rng, ball)[0]
	var leafy: Mesh = t._leafy_mesh(rng, ball)[0]
	rng.seed = 41
	t._reed_texture(rng).get_image().save_png(out + "/schilf.png")
	rng.seed = 41
	t._dry_reed_texture(rng).get_image().save_png(out + "/schilf_braun.png")
	var data := {"kiefer": _dump(pine), "laub": _dump(leafy), "schilf": _dump(t._reed_mesh()), "gras": _dump(t._grass_mesh())}
	var f := FileAccess.open(out + "/pflanzen.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	t.free()
	print("PFLANZEN geschrieben")
	quit()


func _dump(m: Mesh) -> Array:
	var res := []
	for s in m.get_surface_count():
		var a: Array = m.surface_get_arrays(s)
		var v := []
		for p: Vector3 in a[Mesh.ARRAY_VERTEX]:
			v.append([p.x, -p.z, p.y])
		var uv := []
		for p: Vector2 in a[Mesh.ARRAY_TEX_UV]:
			uv.append([p.x, 1.0 - p.y])
		var ao := []
		if a[Mesh.ARRAY_TEX_UV2] != null:
			for p: Vector2 in a[Mesh.ARRAY_TEX_UV2]:
				ao.append(p.x)
		res.append({"v": v, "uv": uv, "ao": ao, "i": Array(a[Mesh.ARRAY_INDEX])})
	return res
