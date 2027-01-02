extends SceneTree
## Vorschau-Videos für die Webseite: startet das normale Spiel, blendet alle Anzeigen aus und fährt eine eigene Kamera.
## Am Spiel selbst ändert das nichts. Aufruf über tools/website/film.mjs (Szenen in film.json), einzeln:
##   godot --path . --write-movie X.avi --fixed-fps 30 --resolution 1280x720 -s tools/website/film.gd -- --autotest --kamera=…
##   --kamera=T@P>L[@FOV];…   Keyframes, weich dazwischen. P/L: w(x,y,z) Welt oder r(x,y,z) relativ zum Fahrer
##                            (x rechts, y hoch, z hinten). Ohne: Kamera des Spiels
##                            Ab drei Punkten fährt die Kamera in einem Zug durch, ohne an jedem anzuhalten
##   --kurven=T@X,X,…[@GRAD] ab T lenkt der Fahrer voll links und rechts (wie die Tasten): Umkehr, sobald er so viele Meter neben
##                            dem Seil ist (+ rechts mit Blick zum Endmast). Kleine Werte = kurz wedeln, große = lang kreuzen;
##                            GRAD = wie quer er zum Seil fährt (Standard 50)
##   --wechsel=S              so lange verwandelt sich bei --wetter ein Szenario ins nächste (im Spiel 2,8 s)
##   --nachziehen=S           Kamera folgt seitlich um etwa S Sekunden verzögert, sonst sieht man das Kreuzen kaum
##   --hud                    Anzeigen des Spiels sichtbar lassen
##   --style=N                Ausrüstung vor der Aufnahme würfeln (wie Taste K), N = Zahl für den Zufall: gleiche Zahl, gleicher Style
##   --outfits=T0,ABSTAND     ab T0 alle ABSTAND Sekunden neue Ausrüstung (wie Taste K)
##   --wetter=T@ID;…          Szenario wechseln (wie Taste Z), z. B. 8@regen;14@strahlen
##   --autopilot              der Autopilot fährt in einer echten Runde (Uhr läuft; --autotest hat keine Uhr)
##   --editor=T@BEFEHL;…      Vorführung im Setup-Editor (mit --hud --screen=@editor:t2): leer | teil=ID,S,X[,in] (einsetzen) |
##                            schieb=DS,DX,DAUER | dreh=GRAD,DAUER | blick=S,X,BREITE,DAUER | 3d | seite=N
##   --voll                   beste Grafik für Vorführungen: Wolken in voller Auflösung (sehr langsam, nur für Aufnahmen)
##   --alles                  der ganze Strand wie zu Fuß (Badegäste, Feier, Zufahrt, E-Bikes, Relief, feine Seile) auch beim Fahren, keine
##                            Sichtweiten und groben Fern-Netze, volle Bäume, feinere Schatten. Nur Optik, die Fahrt bleibt gleich
##   --bild=S,PFAD            Standbild zur Kontrolle
##   --bilder=ORDNER,VON,BIS  lange Aufnahmen (Strand): statt Movie Maker nur die Bilder zwischen VON und BIS (Filmzeit) als JPG 00000.jpg …
##                            schreiben; das AVI des Movie Makers fängt immer bei 0 an und darf nur 4 GB groß werden
##   Ton (tools/website/ton.mjs): mit --mit-ton steht er im AVI, darum laufen auch --bilder und --vorschau mit --write-movie
##   --vorschau=DATEI,JEDES   Vorschau für den Playback Editor (tools/playback) statt Movie Maker: nur jedes N-te Bild wird gezeichnet und
##                            als JPG angehängt (je Bild 4 Byte Länge, dann das JPG); die Fahrt rechnet weiter jedes Bild

var _keys: Array = []
var _hud := false
var _cam: Camera3D
var _track_at := 0.0
var _t := 0.0
var _smooth := Vector3.INF       # Fahrer geglättet, sonst zittert die Kamera mit den Wellen
var _yaw := 0.0
var _shot := -1.0
var _outfit := Vector2(INF, 1.0)
var _weather: Array = []
var _full := false
var _all := false
var _auto := false
var _ready_done := false
var _style := -1
var _editor: Array = []         # [Zeit, Befehl, Werte]
var _slides: Array = []         # laufende Bewegungen im Editor [Art, Rest s, Tempo]
var _shot_path := ""
const CURVE_LEAD := 0.6
var _curve_at := INF
var _curves: Array = []         # Umkehrpunkte in m neben dem Seil
var _curve_ang := 50.0
var _curve_log := 0.0
var _lag := 0.0                 # seitlicher Nachlauf der Kamera in s
var _lag_x := NAN
var _pre: FileAccess             # --vorschau: Zieldatei
var _pre_every := 4
var _pre_n := 0
var _pics := ""                  # --bilder: Zielordner
var _pics_t := Vector2.ZERO
var _pics_n := 0
var _early := 0                  # Bilder vor dem Aufbau der Szene
var _wait := 0                   # Bilder bis zum Laden der Szene
var _shift := NAN                # Filmzeit − Spielzeit der Aufnahme
var _mode := -1                  # Zustand des Fahrers im letzten Bild (Marken im Playback Editor)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--kamera="):
			for k in a.substr(9).split(";", false):
				var p := k.split("@")
				var pl := p[1].split(">")
				_keys.append([p[0].to_float(), _vec(pl[0]), _vec(pl[1]), p[2].to_float() if p.size() > 2 else 60.0])
		elif a.begins_with("--style="):
			_style = a.substr(8).to_int()
		elif a.begins_with("--outfits="):
			_outfit = Vector2(a.substr(10).get_slice(",", 0).to_float(), a.get_slice(",", 1).to_float())
		elif a.begins_with("--wetter="):
			for w in a.substr(9).split(";", false):
				_weather.append([w.get_slice("@", 0).to_float(), w.get_slice("@", 1)])
		elif a.begins_with("--wechsel="):
			load("res://scripts/weather.gd").set("BLEND_TIME", a.substr(10).to_float())
		elif a.begins_with("--kurven="):
			_curve_at = a.substr(9).get_slice("@", 0).to_float()
			_curves = Array(a.get_slice("@", 1).split_floats(","))
			if a.get_slice_count("@") > 2:
				_curve_ang = a.get_slice("@", 2).to_float()
		elif a.begins_with("--nachziehen="):
			_lag = a.substr(13).to_float()
		elif a == "--autopilot":
			_auto = true
		elif a.begins_with("--editor="):
			for w in a.substr(9).split(";", false):
				var c := w.get_slice("@", 1)
				_editor.append([w.get_slice("@", 0).to_float(), c.get_slice("=", 0), c.get_slice("=", 1).split(",") if "=" in c else PackedStringArray()])
		elif a == "--alles":
			_all = true
		elif a == "--voll":
			_full = true
		elif a == "--hud":
			_hud = true
		elif a.begins_with("--vorschau="):
			_pre = FileAccess.open(a.substr(11).get_slice(",", 0), FileAccess.WRITE)
			_pre_every = maxi(1, a.get_slice(",", 1).to_int())
			root.size = Vector2i(960, 540)           # --resolution wirkt mit --write-movie nicht
			RenderingServer.render_loop_enabled = false       # gezeichnet wird nur in _preview
		elif a.begins_with("--bilder="):
			var v := a.substr(9).rsplit(",", true, 2)
			_pics = v[0]
			_pics_t = Vector2(v[1].to_float(), v[2].to_float())
			RenderingServer.render_loop_enabled = false
		elif a.begins_with("--bild="):
			_shot = a.substr(7).get_slice(",", 0).to_float()
			_shot_path = a.get_slice(",", 1)
	print("FILM BEREIT %s" % root.get_visible_rect().size)
	# Wiedergabe: die Szene am Ende des zweiten Bildes laden (_process). Hier geladen, begänne sie zwischen zwei Physik-Schritten eines
	# Bildes statt wie das Spiel am Bildanfang, und die Aufnahme liefe um einen Schritt versetzt
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--replay="):
			_wait = 2
			Engine.physics_jitter_fix = 0.0          # wie in Replay.early_seed
	if _wait == 0:
		change_scene_to_file("res://main.tscn")


func _vec(s: String) -> Array:
	var v := s.substr(2, s.length() - 3).split_floats(",")
	return [s.begins_with("r"), Vector3(v[0], v[1], v[2])]


func _world(v: Array) -> Vector3:
	return _smooth + Basis(Vector3.UP, _yaw) * (v[1] as Vector3) if v[0] else v[1]


func _process(delta: float) -> bool:
	if _wait > 0:
		_wait -= 1
		if _wait == 0:
			change_scene_to_file("res://main.tscn")
		return false
	if _pre:
		_preview(delta)
	if _pics != "":
		_picture(delta)
	var g := current_scene
	if g == null or g.get("rider") == null:
		return false
	_t += delta
	if not _ready_done and g.is_node_ready():
		_ready_done = true
		_no_secrets(g)
		if _all:
			_everything(g)
		AudioServer.set_bus_mute(AudioServer.get_bus_index("Musik"), true)       # legt packen.py darunter: in Zeitlupe und über Schnitte hinweg läuft sie normal weiter
		print("FILM TON %.4f %s" % [Engine.get_process_frames() * delta - _t, g.music.current if g.settings.values["music"] else ""])
		if _style >= 0:
			_dress(g)
		g.rider.trick_landed.connect(func(trick: String, points: int) -> void: print("FILM TRICK %.2f s: %s +%d" % [_t, trick, points]))
	if _ready_done and g.rider.mode != _mode:       # Filmzeit, Spielzeit der Aufnahme (--takeover), Zustand
		_mode = g.rider.mode
		print("FILM MODUS %.3f %.3f %s" % [_t, g.replay.tick / float(Engine.physics_ticks_per_second) if g.get("replay") else _t, g.rider.Mode.keys()[_mode]])
	if _ready_done and g.get("replay") and g.replay.replay_path != "":     # wegen Countdown und Fenstern läuft der Film länger als die Aufnahme
		var s: float = _t - g.replay.tick / float(Engine.physics_ticks_per_second)
		if is_nan(_shift) or absf(s - _shift) > 0.03:
			_shift = s
			print("FILM VERSATZ %.3f %.3f" % [_t, s])
	if _auto:
		g.rider.autopilot = true
	if _t >= _curve_at:
		_curve(g, delta)
	if _full and _t < 1.0:
		load("res://scripts/weather.gd").set("VOL_HALF", false)
	if _t >= _outfit.x:
		_outfit.x += _outfit.y
		g._shuffle_outfit()
		if g.settings.values["board"] == 0:
			g.settings.set_many({"board": 1 + randi() % (BoardLibrary.count() - 1)})
	while not _weather.is_empty() and _t >= _weather[0][0]:
		g._next_id = _weather.pop_front()[1]
		g._next_at = 0.0
	if not _editor.is_empty() or not _slides.is_empty():
		_edit(g, delta)
	if Engine.get_process_frames() % 30 == 5 or _t < 0.1:
		if _all:
			_no_limits(g)
		_flags(g)
	if _all and is_instance_valid(g.walk.guests):
		for s: Dictionary in g.walk.guests._all:      # Haltungen nicht nach Entfernung drosseln
			s["due"] = 0.0
	if _hud:
		g.hud._debug.modulate.a = 0.0
		g.hud._help_hint.modulate.a = 0.0
		for c in g.get_children():            # Branch-Name bzw. Version unten rechts
			if c is CanvasLayer and c.get_script() and (c.get_script() as Script).resource_path.ends_with("/branch_label.gd"):
				(c as CanvasLayer).visible = false
	else:
		_hide(g)
	if not _keys.is_empty():
		_move(g, delta)
	elif _ready_done and g.get_viewport().get_camera_3d() != null:
		_track(g, g.get_viewport().get_camera_3d(), 0.05)      # Kamera des Spiels, im Flug schnell unterwegs
	if _shot >= 0.0 and _t >= _shot:
		_shot = -1.0
		_grab()
	return false


## Ein Bild zeichnen und anhängen. Tropfen und Wasser laufen dabei um die ausgelassenen Bilder weiter (frame_step).
func _preview(delta: float) -> void:
	_pre_n += 1
	if (_pre_n - 1) % _pre_every != 0:
		return
	if not _ready_done:                      # noch keine Kamera: das nächste Bild steht dafür doppelt da
		_early += 1
		return
	RenderingServer.force_draw(false, delta * _pre_every)
	var jpg := root.get_texture().get_image().save_jpg_to_buffer(0.8)
	for _i in 1 + _early:
		_pre.store_32(jpg.size())
		_pre.store_buffer(jpg)
	_early = 0
	var rep: Node = current_scene.replay if current_scene else null
	if rep and rep.replay_path != "" and _ready_done and not rep._playing:   # Aufnahme zu Ende
		_pre.close()
		_pre = null
		quit()


## --bilder: vor VON nur kurz zeichnen (Spur im Wasser, Tropfen und Schatten sollen schon da sein), dann jedes Bild speichern.
func _picture(delta: float) -> void:
	var at := _t                             # Zeit des Bildes, das gerade fertig ist
	if at < _pics_t.x - 1.5:
		return
	if not _ready_done:                      # wie in _preview
		_early += 1
		return
	RenderingServer.force_draw(false, delta)
	if at < _pics_t.x - 0.0001:
		return
	var img := root.get_texture().get_image()
	for _i in 1 + (_early if _pics_t.x < 0.0001 else 0):
		img.save_jpg(_pics.path_join("%05d.jpg" % _pics_n), 0.93)
		_pics_n += 1
	_early = 0
	if at >= _pics_t.y:
		print("FILM BILDER %d" % _pics_n)
		_pics = ""
		quit()


## Lenken wie mit den Tasten, der Autopilot ist dabei aus. Nach dem letzten Umkehrpunkt gerade weiter.
func _curve(g: Node, delta: float) -> void:
	var r: Node3D = g.rider
	r.autopilot = false
	var local: Vector3 = r.cable.transform.affine_inverse() * r.pos
	var dir := -signf(r.cable.local_vz(r.vel))         # +1 Richtung Endmast
	if not _curves.is_empty() and (local.x - _curves[0]) * signf(_curves[0]) >= 0.0:
		_curves.pop_front()
	# voll einlenken, bis das Brett im Winkel zum Seil steht, dann die Kante halten
	var side := 0.0 if _curves.is_empty() else signf(_curves[0])
	var ang := deg_to_rad(_curve_ang) * side
	var d: Vector3 = r.cable.transform.basis * Vector3(sin(ang), 0, -dir * cos(ang))
	var goal := atan2(-d.x, -d.z)
	if r.horizontal_speed() > 3.0:                     # höchstens so weit vor der Fahrtrichtung, sonst bremst das Brett quer und das Seil reißt
		var way := atan2(-r.vel.x, -r.vel.z)
		goal = way + clampf(wrapf(goal - way, -PI, PI), -CURVE_LEAD, CURVE_LEAD)
	var steer := clampf(wrapf(r.yaw - r._aligned_yaw(goal), -PI, PI) * 5.0, -1.0, 1.0)
	Input.action_release("steer_left" if steer >= 0.0 else "steer_right")
	Input.action_press("steer_right" if steer >= 0.0 else "steer_left", absf(steer))
	_curve_log += delta
	if _curve_log > 0.24:
		_curve_log = 0.0
		print("KURVE t=%.2f s=%.0f x=%+.1f lenkt=%+.0f v=%.1f T=%.0f sink=%.2f %s" % [_t, r.cable.mast_a_z - local.z, local.x, side, r.horizontal_speed(), r.tension_smooth, r.sink_level, r.Mode.keys()[r.mode]])


func _edit(g: Node, delta: float) -> void:
	var e: Node = g.start_screen._editor
	if e == null or not e.visible:
		return
	while not _editor.is_empty() and _t >= _editor[0][0]:
		var c: Array = _editor.pop_front()
		var v: PackedStringArray = c[2]
		match c[1]:
			"leer":
				e._data["name"] = "Mein Setup"
				e._name_edit.text = "Mein Setup"
				e._begin()
				e._rows().clear()
				e._sel.clear()
				e._rebuild()
			"teil":
				e._add_part(v[0])
				var row: Dictionary = e._rows().back()
				row["s"] = v[1].to_float()
				row["x"] = v[2].to_float()
				if v.size() > 3:
					row["dir"] = v[3]
				e._rebuild()
			"schieb":
				_slides.append(["schieb", v[2].to_float(), Vector2(v[0].to_float(), v[1].to_float()) / v[2].to_float()])
			"dreh":
				_slides.append(["dreh", v[1].to_float(), v[0].to_float() / v[1].to_float()])
			"blick":
				var d := v[3].to_float()
				_slides.append(["blick", d, [d, e._center, e._span, Vector2(v[0].to_float(), v[1].to_float()), v[2].to_float()]])
			"3d":
				e._btn_3d.button_pressed = true
			"seite":
				e._show_page(v[0].to_int())
	for s: Array in _slides:
		var dt := minf(delta, s[1])
		s[1] -= dt
		match s[0]:
			"schieb":
				e._move_sel(s[2] * dt)
			"dreh":
				e._rotate_sel(s[2] * dt)
			"blick":
				var f := smoothstep(0.0, 1.0, 1.0 - s[1] / s[2][0])
				e._center = (s[2][1] as Vector2).lerp(s[2][3], f)
				e._span = lerpf(s[2][2], s[2][4], f)
				e._update_cam()
	_slides = _slides.filter(func(s: Array) -> bool: return s[1] > 0.0001)


## Was das Spiel beim Fahren weglässt, damit es flüssig läuft: für Aufnahmen ist Zeit genug.
func _everything(g: Node) -> void:
	var weather: GDScript = load("res://scripts/weather.gd")
	weather.set("NEAR_SHADOW_DIST", 200.0)            # feine Schatten so weit wie beim Fahren, dafür eine größere Schattenkarte (mehr sprengt 8 GB Grafikspeicher)
	RenderingServer.directional_shadow_atlas_set_size(8192, false)
	root.msaa_3d = Viewport.MSAA_4X
	root.mesh_lod_threshold = 0.0
	root.anisotropic_filtering_level = Viewport.ANISOTROPY_16X
	if not g.walk.active:
		# Lichtstimmung auf dem Wasser wie im Spiel, aus der Nähe-Einstellung nur Kontaktschatten, Ausstrahlen und Lampen
		weather.set("NEAR_SUN", 1.0)
		weather.set("NEAR_AMBIENT", 1.0)
		weather.set("NEAR_BEAMS", 0.0)
		var cam: Camera3D = g.get_viewport().get_camera_3d()
		g.walk.enter()
		g.walk.active = false                          # Eingabe, Kamera und Ablauf bleiben beim Fahrer
		g.walk._fig.visible = false
		g.walk._body.position = Vector3(0, -60, 300)
		if cam:
			cam.current = true
	else:
		g.weather.apply()
	for c: CanvasLayer in g.walk.find_children("*", "CanvasLayer", true, false):
		if not g.walk.active:
			c.visible = false
	_no_limits(g)
	print("FILM ALLES, Grafikstufe %s, Demo-Bild %s" % [g.settings.values["quality"], DemoLook.ON])


## Immer das feine Netz, egal wie weit weg. Gäste stellt das Spiel nach und nach auf, darum mehrmals.
func _no_limits(g: Node) -> void:
	for m: GeometryInstance3D in g.find_children("*", "GeometryInstance3D", true, false):
		if m.visibility_range_begin > 0.0:
			m.visible = false
		elif m.visibility_range_end > 0.0:
			m.visibility_range_end = 0.0
			if m is MultiMeshInstance3D and (m as MultiMeshInstance3D).multimesh.mesh:       # Gras und Schilf schrumpfen im Shader weg
				var mesh := (m as MultiMeshInstance3D).multimesh.mesh
				for i in mesh.get_surface_count():
					var mat := mesh.surface_get_material(i) as ShaderMaterial
					if mat and mat.get_shader_parameter("fade_end") != null:
						mat.set_shader_parameter("fade_begin", 3000.0)
						mat.set_shader_parameter("fade_end", 4000.0)


## Eigener Zufall: der des Spiels bleibt unberührt, sonst liefen selbst gefahrene Clips anders ab
func _dress(g: Node) -> void:
	var z := RandomNumberGenerator.new()
	z.seed = _style
	var o := {"helmet": z.randi() % Helmet.DESIGNS.size(), "top": z.randi() % GameSettings.TOPS,
		"vest": z.randi() % RiderLook.VEST_DESIGNS.size(), "pants": z.randi() % GameSettings.PANTS}
	# nie Brett 0 (Zeitung): darauf sind Bilder einer fremden Marke, die gehören nicht auf die Webseite
	o["board"] = 1 + z.randi() % (BoardLibrary.count() - 1)
	o["boots"] = z.randi() % Wakeboard.BOOTS.size()
	g.settings.set_many(o)
	g.rider.set_outfit(o["helmet"], o["vest"], o["pants"], o["top"])
	g.rider.set_board(o["board"], o["boots"])
	print("FILM STYLE %d %s" % [_style, o])


func _grab() -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_shot_path)
	quit()


## Geheime Erfolge bleiben geheim: in Aufnahmen löst keiner aus (Meldung und Text im Bild)
func _no_secrets(g: Node) -> void:
	for s: Signal in [g.wildlife.grebe_sneaked, g.wildlife.swans_love, g.storm.struck, g.bathers.splashed, g.ambient.pike_hit,
			g.ambient.sup_splashed, g.ambient.insect_eaten, g.rider.pool_bomb, g.rider.landed_on_dock]:
		for c: Dictionary in s.get_connections():
			if (c["callable"] as Callable).get_object() == g:
				s.disconnect(c["callable"])


## Anzeigen liegen auch tiefer im Baum (Tastenhilfe am Strand), der Balance-Bogen im Drift ist ein eigener Knoten
func _hide(g: Node) -> void:
	for c: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	for c in g.get_children():
		if c is Control:
			(c as Control).visible = false
	if g.get("drift_debug"):
		g.drift_debug.visible = false


## Fahnen fremder Marken tragen auf der Webseite den Wakeport-Aufdruck (wie im 3D-Modell, export_web.gd): im Bild liegen acht
## Streifen nebeneinander, die ersten drei sind die Marken, der vierte ist Wakeport
func _flags(g: Node) -> void:
	for m: GeometryInstance3D in g.find_children("*", "GeometryInstance3D", true, false):
		var mat := _flag_mat(m)
		if mat == null or mat.has_meta("wakeport"):
			continue
		mat.set_meta("wakeport", true)
		var tex := mat.get_shader_parameter("druck") as Texture2D
		if tex == null:
			continue
		var img := tex.get_image()
		if img.is_compressed():
			img.decompress()
		img.clear_mipmaps()
		var w := img.get_width() / 8
		for k in 3:
			img.blit_rect(img, Rect2i(w * 3, 0, w, img.get_height()), Vector2i(w * k, 0))
		img.generate_mipmaps()
		mat.set_shader_parameter("druck", ImageTexture.create_from_image(img))


func _flag_mat(m: GeometryInstance3D) -> ShaderMaterial:
	var mats: Array = [m.material_override]
	if m is MeshInstance3D and (m as MeshInstance3D).mesh:
		for i in (m as MeshInstance3D).mesh.get_surface_count():
			mats.append((m as MeshInstance3D).get_active_material(i))
	for x in mats:
		if x is ShaderMaterial and x.shader and x.shader.resource_path.ends_with("/flag.gdshader"):
			return x
	return null


## Versatz der Kamera zur Seite, um die sie dem Fahrer hinterherhinkt (nur bei Kameras relativ zum Fahrer)
func _late(v: Array) -> Vector3:
	return Vector3(_lag_x - _smooth.x, 0, 0) if v[0] else Vector3.ZERO


func _move(g: Node, delta: float) -> void:
	var r: Node3D = g.rider
	var p: Vector3 = r.visual_position()
	if _smooth == Vector3.INF or _smooth.distance_to(p) > 6.0:
		_smooth = p
		_yaw = r.yaw
	_smooth = Vector3(p.x, lerpf(_smooth.y, p.y, minf(delta * 5.0, 1.0)), p.z)
	_lag_x = p.x if is_nan(_lag_x) or _lag <= 0.0 or _t < _curve_at else lerpf(_lag_x, p.x, 1.0 - exp(-delta / _lag))
	if _cam == null:
		_cam = Camera3D.new()
		_cam.far = 4000.0
		g.add_child(_cam)
	_cam.current = true
	var i := 0
	while i < _keys.size() - 1 and _keys[i + 1][0] <= _t:
		i += 1
	var a: Array = _keys[i]
	var b: Array = _keys[mini(i + 1, _keys.size() - 1)]
	var f := 0.0
	if b[0] > a[0]:
		f = smoothstep(0.0, 1.0, clampf((_t - a[0]) / (b[0] - a[0]), 0.0, 1.0))
	if _keys.size() > 2 and b[0] > a[0]:
		f = clampf((_t - a[0]) / (b[0] - a[0]), 0.0, 1.0)
		var v: Array = _keys[maxi(i - 1, 0)]
		var n: Array = _keys[mini(i + 2, _keys.size() - 1)]
		_cam.global_position = _world(a[1]).cubic_interpolate(_world(b[1]), _world(v[1]), _world(n[1]), f) + _late(a[1])
		_cam.look_at(_world(a[2]).cubic_interpolate(_world(b[2]), _world(v[2]), _world(n[2]), f), Vector3.UP)
	else:
		_cam.global_position = _world(a[1]).lerp(_world(b[1]), f) + _late(a[1])
		_cam.look_at(_world(a[2]).lerp(_world(b[2]), f), Vector3.UP)
	_cam.fov = lerpf(a[3], b[3], f)
	_track(g, _cam, 0.2)


# Spur der Kamera für die Webseite (film.mjs macht daraus ID.fahrt.json): Ort, Blickrichtung, Bildwinkel, Richtung zur Sonne.
# Die 3D-Szene hinter dem Video fährt damit genau dieselbe Fahrt
func _track(g: Node, cam: Camera3D, step: float) -> void:
	if _t < _track_at:
		return
	_track_at = _t + step - 0.001
	var o := cam.global_position
	var d := -cam.global_basis.z
	var l: Vector3 = g.weather.sun.global_basis.z
	print("FAHRT [%.3f,%.3f,%.3f,%.3f,%.4f,%.4f,%.4f,%.2f,%.3f,%.3f,%.3f]" % [_t, o.x, o.y, o.z, d.x, d.y, d.z, cam.fov, l.x, l.y, l.z])
