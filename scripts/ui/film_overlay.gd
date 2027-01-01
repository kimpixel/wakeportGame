class_name FilmOverlay
extends CanvasLayer
## Video (Instagram, video/film/scenes.json): Einblendungen und Kamera für eine Szene, gesteuert über die Kommandozeile.
## Zeit = Spielzeit (main._elapsed, wie --jump-at/--bolt-at; steht während Pause/Countdown). Für den Schnitt meldet
## das Log „FILM versatz F“: Filmzeit = Spielzeit + F (Filmzeit = Bilder × feste Bildlänge, läuft immer).
##
##   --film                nur Film-Modus: Statuszeile, „H Hilfe“ und Branch ausblenden (gilt bei jedem Film-Argument)
##   --film-text=T0-T1[:oben|mitte|unten|fuss]:Zeile 1|Zeile 2   Text einblenden (mehrfach möglich; erste Zeile groß)
##   --hud=off             HUD ausblenden (Kamerafahrten)
##   --cam=T@P>L[@FOV];…   Kamerafahrt aus Keyframes, weich dazwischen. P/L: w(x,y,z) Welt oder r(x,y,z) relativ
##                         zum Fahrer (x rechts, y hoch, z hinten), z. B. 0@r(3,1,6)>r(0,1,0);2@w(10,4,-40)>r(0,1,0)@50
##   --film-log            alle 0,25 s Spielzeit, Zustand, Lage, Tempo, Seilzug des Fahrers ins Log (zum Abstimmen)
##   --fingers             Handy: gehaltene Aktionen als Fingertipp auf den Touch-Tasten (auch ohne Replay)

const FADE := 0.25
const POS := {"oben": 0.16, "mitte": 0.42, "unten": 0.70, "fuss": 0.86}

var game: Node
var _t := 0.0                     # Spielzeit
var _mt := 0.0                    # Filmzeit
var _off := -1.0                  # zuletzt gemeldeter Versatz Filmzeit − Spielzeit
var _was_paused := false
var _texts: Array = []            # {t0, t1, y, lines, box}
var _keys: Array = []             # {t, p: [rel, Vector3], l: [rel, Vector3], fov}
var _hud_off := false
var _log := false
var _log_next := 0.0
var _font: Font
var _fov0 := 0.0                 # FOV der Spielkamera (Keys ohne FOV)


## Gibt es für diesen Lauf etwas zu tun?
static func wanted() -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--film-text=") or a == "--hud=off" or a.begins_with("--cam=") or a == "--fingers" or a == "--film-log" or a == "--film":
			return true
	return false


func _init() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100            # nach der Spielkamera


func _ready() -> void:
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Segoe UI Black", "Segoe UI", "Roboto", "Arial"])
	sf.font_weight = 900
	_font = sf
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--film-text="):
			_add_text(a.substr(12))
		elif a == "--hud=off":
			_hud_off = true
		elif a == "--film-log":
			_log = true
		elif a.begins_with("--cam="):
			for k in a.substr(6).split(";", false):
				_add_key(k)
		elif a == "--fingers" and game.touch_pad:
			game.touch_pad.show_held = true
	_keys.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["t"] < b["t"])
	print("FILM: %d Texte, %d Kamera-Keys, HUD %s" % [_texts.size(), _keys.size(), "aus" if _hud_off else "an"])


func _add_text(spec: String) -> void:
	var parts := spec.split(":", true, 2)
	var tt := parts[0].split("-")
	var y: float = POS["mitte"]
	var text := parts[1] if parts.size() == 2 else parts[2]
	if parts.size() == 3:
		y = POS.get(parts[1], y)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 6)
	box.modulate.a = 0.0
	add_child(box)
	var lines := text.split("|")
	for i in lines.size():
		var l := Label.new()
		l.text = lines[i]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_font_override("font", _font)
		l.add_theme_color_override("font_color", Color.WHITE if i == 0 else Hud.ACCENT.lightened(0.25))
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
		l.add_theme_constant_override("shadow_offset_y", 4)
		box.add_child(l)
	_texts.append({"t0": tt[0].to_float(), "t1": tt[1].to_float(), "y": y, "box": box})


func _vec(s: String) -> Array:
	var rel := s.begins_with("r")
	var v := s.substr(2, s.length() - 3).split_floats(",")
	return [rel, Vector3(v[0], v[1], v[2])]


func _add_key(spec: String) -> void:
	var a := spec.split("@")
	var pl := a[1].split(">")
	_keys.append({"t": a[0].to_float(), "p": _vec(pl[0]), "l": _vec(pl[1]),
		"fov": a[2].to_float() if a.size() > 2 else 0.0})


func _world(v: Array) -> Vector3:
	if not v[0]:
		return v[1]
	var r: Rider = game.rider
	var basis := Basis(Vector3.UP, r.yaw)
	return r.visual_position() + basis * v[1]


func _process(delta: float) -> void:
	_t = game._elapsed
	_mt += delta
	if get_tree().paused != _was_paused:
		_was_paused = get_tree().paused
		print("FILM %s Filmzeit %.3f" % ["pause" if _was_paused else "weiter", _mt])
	if absf(_mt - _t - _off) > 0.02 and not get_tree().paused:   # erst ab einer Pause (bei 240 fps wackelt es um einen Physik-Tick)
		_off = _mt - _t
		print("FILM versatz %.3f (Filmzeit %.3f = Spielzeit %.3f)" % [_off, _mt, _t])
	if _hud_off and game.hud:
		game.hud.visible = false
	if game.hud:
		game.hud._debug.visible = false        # Statuszeile unten rechts
		game.hud._help_hint.visible = false    # „H  Hilfe“
	_layout_texts()
	if _log and _t >= _log_next:
		_log_next = _t + 0.25
		var r: Rider = game.rider
		print("FL %6.2f %-7s pos=(%6.1f,%5.2f,%7.1f) %4.1f km/h T=%5.0f" % [_t, Rider.Mode.keys()[r.mode], r.pos.x, r.pos.y, r.pos.z, r.horizontal_speed() * 3.6, r.tension_smooth])
	if _keys.is_empty():
		return
	var cam: Camera3D = game.cam
	cam.set_process(false)
	if _fov0 == 0.0:
		_fov0 = cam.fov
	var i := 0
	while i < _keys.size() - 1 and _keys[i + 1]["t"] <= _t:
		i += 1
	var k0: Dictionary = _keys[i]
	var k1: Dictionary = _keys[mini(i + 1, _keys.size() - 1)]
	var f := 0.0
	if k1["t"] > k0["t"]:
		f = smoothstep(0.0, 1.0, clampf((_t - k0["t"]) / (k1["t"] - k0["t"]), 0.0, 1.0))
	var p := _world(k0["p"]).lerp(_world(k1["p"]), f)
	var l := _world(k0["l"]).lerp(_world(k1["l"]), f)
	cam.global_position = p
	if p.distance_to(l) > 0.01:
		cam.look_at(l, Vector3.UP)
	cam.fov = lerpf(k0["fov"] if k0["fov"] > 0.0 else _fov0, k1["fov"] if k1["fov"] > 0.0 else _fov0, f)


func _layout_texts() -> void:
	var vs := get_viewport().get_visible_rect().size
	for d: Dictionary in _texts:
		var box: VBoxContainer = d["box"]
		var a := clampf(minf((_t - d["t0"]) / FADE, (d["t1"] - _t) / FADE), 0.0, 1.0)
		box.modulate.a = a
		box.visible = a > 0.0
		if not box.visible:
			continue
		var big := int(vs.y * 0.05)
		for i in box.get_child_count():
			var l: Label = box.get_child(i)
			l.add_theme_font_size_override("font_size", big if i == 0 else int(big * 0.55))
			l.add_theme_constant_override("outline_size", int(big * (0.16 if i == 0 else 0.12)))
			l.custom_minimum_size.x = vs.x * 0.9
		box.size = Vector2(vs.x, 0.0)
		box.reset_size()
		box.position = Vector2((vs.x - box.size.x) * 0.5, vs.y * d["y"] - box.size.y * 0.5)
		box.scale = Vector2.ONE * lerpf(0.92, 1.0, a)
		box.pivot_offset = box.size * 0.5
