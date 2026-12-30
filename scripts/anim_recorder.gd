class_name AnimRecorder
extends Node
## Animations-Katalog (tools/animation/ANLEITUNG.md): nimmt einen Trick aus dem laufenden Spiel auf – Knochen des Fahrers, Brett, Handle,
## Seil, Tempo, Seilzug und ab wann welche Eingabe zählt – und schreibt ihn als JSON für die Ansicht im Browser. Nur im Test
## (--anim-record=KATALOG.json,ID,ZIEL.json), im Spiel entsteht der Knoten nie.
##
## Eintrag im Katalog: "start" löst die Aufnahme aus (absprung, slide, press, zeit), "eingaben" [[Aktion, von, bis], …] in Sekunden danach.
## Einträge beschreiben Regular mit Anfahrt auf der Ferse (Seil rechts); mit --set=goofy=true wird alles gespiegelt: Spur, Features, Tasten.

const FPS := 60.0
const LIMIT := 20.0                 # s: bis dahin muss der Auslöser gekommen sein

var rider: Rider

var _entry := {}
var _out := ""
var _t := 0.0                       # s seit Spielstart (ohne Pause)
var _next := 0.0
var _t0 := INF                      # Auslöser
var _frames: Array = []             # [Zeit, Werte…], siehe _sample
var _events: Array = []
var _bones: PackedStringArray = []
var _popped := false
var _placed := false
var _place_t := 0.0                 # s, seit wann der Fahrer gesetzt ist (Zeit 0 der "anfahrt")
var _mode := -1
var _was_free := true


func _init(arg: String) -> void:
	var a := arg.split(",")
	_out = a[2]
	for e: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(a[0]))["animationen"]:
		if e["id"] == a[1]:
			_entry = e
	process_priority = 1000         # erst messen, wenn die Figur fertig steht
	process_physics_priority = -1000


func _ready() -> void:
	if _entry.is_empty():
		_fail("Eintrag fehlt im Katalog")
		return
	var script: Script = rider.get_script()
	for k: String in _entry.get("set", {}):
		script.set(k, _entry["set"][k])
	var skel := rider._rig.skeleton
	for i in skel.get_bone_count():
		_bones.append(skel.get_bone_name(i))
	rider.jumped.connect(func(i: Dictionary) -> void: _event("absprung", "Absprung", {"vy": i["vy"], "raley": i["raley"]}))
	rider.touched_down.connect(func(fall: float) -> void: _event("landung", "Landung", {"fall": fall}))
	rider.trick_landed.connect(func(n: String, p: int) -> void: _event("trick", n, {"punkte": p}))
	rider.crashed.connect(func(r: String) -> void: _event("sturz", r, {}))
	rider.slide_ended.connect(func(i: Dictionary) -> void: _event("slide_ende", "Slide zu Ende", {"meter": i.get("dist", 0.0)}))


func _event(kind: String, text: String, more: Dictionary) -> void:
	more["art"] = kind
	more["text"] = text
	more["t"] = _t
	_events.append(more)


func _physics_process(delta: float) -> void:
	if _entry.is_empty():
		return
	_t += delta
	var s := rider
	# mit Spielmodus: Fahrer kurz vor das Feature setzen (s, x wie in den Aufgaben), damit er es sicher trifft
	if _entry.has("setzen") and not _placed and _t > 0.3:
		_placed = true
		_place_t = _t
		var ch: Challenge = get_parent().challenge
		ch.task = ch.task.duplicate(true)
		var at: Dictionary = _entry.get("setzen_goofy" if s.goofy else "setzen", _entry["setzen"]).duplicate()
		if s.goofy:
			at["x"] = -float(at.get("x", 0.0))
		if s.goofy != bool(_entry.get("spiegeln", false)):       # Features stehen in der Datei auf der anderen Seite
			_mirror_setup(ch)
		ch.task["start"] = at
		ch._place()
		if at.get("switch", false):          # rückwärts auf dem Brett
			s.yaw += PI
			s._prev_yaw = s.yaw
		if not _entry.get("autopilot", false):
			s.auto_lane = NAN
		s.autopilot = _entry.get("autopilot", false)
	if _entry.has("sprung_ab_hoehe") and not _popped and s.mode == Rider.Mode.WATER and s.pos.y > float(_entry["sprung_ab_hoehe"]):
		_popped = true
		s.test_jump()
	# Anfahrt: gilt bis zum Auslöser (mit "weiter" auch danach)
	if _placed and (_t0 == INF or _entry.get("weiter", false)):
		_press(_entry.get("anfahrt", []), _t - _place_t, delta, s.goofy)
	if _t0 == INF:
		if (_t - _place_t > 0.6 if _placed else not _entry.has("setzen")) and _triggered():   # nach dem Setzen erst einpendeln
			_t0 = _t
			if not _entry.get("weiter", false):
				for e: Array in _entry.get("anfahrt", []):
					Input.action_release(_key(e[0], s.goofy))
			if _entry.get("manuell", true):
				s.autopilot = false             # ab hier zählen nur die Eingaben des Eintrags
		elif _t > LIMIT:
			_fail("Auslöser kam nicht")
		return
	_press(_entry.get("eingaben", []), _t - _t0, delta, _swap_keys())


func _press(keys: Array, now: float, delta: float, swap: bool) -> void:
	for e: Array in keys:
		var key := _key(e[0], swap)
		if now >= e[1] and now < e[2]:
			Input.action_press(key, e[3] if e.size() > 3 else 1.0)       # 4. Wert: wie fest (sanfte Kante)
		elif now >= e[2] and now - delta < e[2]:
			Input.action_release(key)


static func _key(key: String, swap: bool) -> String:
	if swap and key.begins_with("steer_"):
		return "steer_right" if key == "steer_left" else "steer_left"
	return key


func _swap_keys() -> bool:
	return rider.goofy


## Dieselben Features auf der anderen Seite des Seils.
func _mirror_setup(ch: Challenge) -> void:
	var setup: Dictionary = ch.game.features._read_json(ch.task["setup"])
	for terminal in ["T1", "T2"]:
		for row: Dictionary in setup.get(terminal, []):
			row["x"] = -float(row.get("x", 0.0))
			row["yaw"] = -float(row.get("yaw", 0.0))
	ch.game.features.load_data(setup, {"T1": ch.game.cable_t1, "T2": ch.game.cable}, ch.game._s_offset())


func _triggered() -> bool:
	match String(_entry.get("start", "absprung")):
		"absprung":
			return rider.mode == Rider.Mode.AIR and _t > float(_entry.get("ab", 0.0))
		"slide":
			return rider._slide_part != null and rider.mode == Rider.Mode.WATER
		"press":
			return absf(rider._dpress_vis) > 0.02
	return _t - _place_t >= float(_entry.get("ab", 5.0))


func _process(_delta: float) -> void:
	if _entry.is_empty() or _t < _next:
		return
	_next = _t + 1.0 / FPS - 0.001
	_track_states()
	_sample()
	if _t0 == INF:
		while _frames.size() > 0 and _frames[0][0] < _t - float(_entry.get("vorlauf", 1.1)):
			_frames.pop_front()
	elif _t > _t0 + float(_entry.get("dauer", 2.6)):
		_write()


## Übergänge, für die es kein Signal gibt.
func _track_states() -> void:
	if rider.mode != _mode:
		if rider.mode == Rider.Mode.AIR and (_events.is_empty() or _events[-1]["art"] != "absprung" or _t - _events[-1]["t"] > 0.1):
			_event("absprung", "Abheben", {"vy": rider.vel.y, "raley": false})
		_mode = rider.mode
		_was_free = true
	if rider.mode == Rider.Mode.AIR:
		var free: bool = rider.spin_free
		if free and not _was_free:
			_event("frei", "Drehen frei", {})
		_was_free = free


static func _r(v: float, step := 0.0001) -> float:
	return snappedf(v, step)


static func _xf(t: Transform3D) -> Array:
	var q := t.basis.orthonormalized().get_rotation_quaternion()
	return [_r(t.origin.x), _r(t.origin.y), _r(t.origin.z), _r(q.x), _r(q.y), _r(q.z), _r(q.w)]


func _sample() -> void:
	var r := rider
	var skel := r._rig.skeleton
	var pose: Array = []
	for i in skel.get_bone_count():
		var q := skel.get_bone_pose_rotation(i)
		pose.append_array([_r(q.x), _r(q.y), _r(q.z), _r(q.w)])
	var hips := skel.find_bone("pelvis")
	var hp := skel.get_bone_pose_position(hips)
	var bar := r._handle.global_transform
	var air := r.mode == Rider.Mode.AIR
	var phase := r._air_phase() if air else 0.0
	var keys: Array = []
	for e: Array in _entry.get("eingaben", []):
		if _t0 != INF and _t - _t0 >= e[1] and _t - _t0 < e[2]:
			keys.append(_key(e[0], _swap_keys()))
	for e: Array in _entry.get("anfahrt", []):
		var k := _key(e[0], r.goofy)
		if _placed and (_t0 == INF or _entry.get("weiter", false)) and _t - _place_t >= e[1] and _t - _place_t < e[2] and k not in keys:
			keys.append(k)
	var state := {"p": _r(phase), "luft": air, "h": _r(r.pos.y, 0.001), "hs": _r(r.position.y, 0.001), "v": _r(r.horizontal_speed() * 3.6, 0.1), "vy": _r(r.vel.y, 0.01),
		"zug": roundi(r.tension_smooth), "yaw": _r(r.yaw), "flip": _r(r._flip), "tasten": keys,
		"frei": r.spin_free if air else false, "abbruch": air and r._raley and r.cut_free,
		"wahl": air and r._raley and r._invert == "" and phase < Rider.INVERT_PICK,
		"slide": r._slide_part.display_name if r._slide_part and not air else "", "press": _r(r._press_vis if absf(r._press_vis) > 0.01 else r._dpress_vis, 0.01),
		"drift": r.drifting, "eine": r._one > 0.5, "bieg": [_r(r._bend.x), r._bend.y]}
	_frames.append([_t, _xf(skel.global_transform), [_r(hp.x), _r(hp.y), _r(hp.z)], pose, _xf(r._board_pivot.global_transform),
		_grip(bar), _vec(r.cable.get_anchor_visual()), state])


static func _vec(v: Vector3) -> Array:
	return [_r(v.x, 0.001), _r(v.y, 0.001), _r(v.z, 0.001)]


## Enden der Griffstange (Util.place_beam: Mesh entlang der längsten Achse).
func _grip(bar: Transform3D) -> Array:
	var box := rider._handle.get_aabb()
	var axis := bar.basis[box.get_longest_axis_index()] * box.get_longest_axis_size() * 0.5
	var mid := bar * box.get_center()
	# gleiche Enden wie im letzten Bild: die Stange ist symmetrisch, die Ansicht blendet sonst quer durch ihre Mitte
	if not _frames.is_empty():
		var was: Array = _frames[-1][5]
		if axis.dot(Vector3(was[3] - was[0], was[4] - was[1], was[5] - was[2])) < 0.0:
			axis = -axis
	return _vec(mid - axis) + _vec(mid + axis)


## Höhen der Features um den gefahrenen Weg (Raster 12 cm), damit Kicker und Slider in der Ansicht stehen.
func _ground() -> Dictionary:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for f: Array in _frames:
		lo = lo.min(Vector2(f[4][0], f[4][2]))
		hi = hi.max(Vector2(f[4][0], f[4][2]))
	lo -= Vector2(2.5, 2.5)
	hi += Vector2(2.5, 2.5)
	var step := 0.12
	var nx := int((hi.x - lo.x) / step) + 1
	var nz := int((hi.y - lo.y) / step) + 1
	var h: Array = []
	var any := false
	for j in nz:
		for i in nx:
			var y := rider._obstacle_height(lo.x + i * step, lo.y + j * step)
			any = any or y > 0.02
			h.append(_r(y, 0.01) if y > 0.02 else 0)
	return {"x": _r(lo.x), "z": _r(lo.y), "schritt": step, "nx": nx, "nz": nz, "h": h} if any else {}


func _write() -> void:
	var t_first: float = _frames[0][0]
	var values := {}
	var script: Script = rider.get_script()
	var consts := script.get_script_constant_map()
	for k: String in ["SPIN_RATE", "QUICK_SPIN_RATE", "FLIP_RATE", "FLIP_LAND_TOL"] + _entry.get("werte", []):
		var v: Variant = consts[k] if consts.has(k) else script.get(k)
		if v != null:
			values[k] = v
	for f: Array in _frames:
		f[0] = _r(f[0] - _t0)
	var events := _events.filter(func(e: Dictionary) -> bool: return e["t"] >= t_first)
	for e: Dictionary in events:
		e["t"] = _r(e["t"] - _t0)
	var file := FileAccess.open(_out, FileAccess.WRITE)
	file.store_string(JSON.stringify({"id": _entry["id"], "goofy": rider.goofy, "knochen": _bones, "bilder": _frames, "ereignisse": events,
		"werte": values, "boden": _ground()}))
	file.close()
	print("ANIM %s: %d Bilder ab %.2f s, %s" % [_entry["id"], _frames.size(), Engine.get_process_frames() / 120.0 - float(_frames[-1][0]), ", ".join(events.map(func(e: Dictionary) -> String: return "%s %.2f" % [e["text"], e["t"]]))])
	_entry = {}
	get_tree().quit()


func _fail(why: String) -> void:
	printerr("ANIM FEHLER %s: %s" % [_entry.get("id", "?"), why])
	_entry = {}
	get_tree().quit(1)
