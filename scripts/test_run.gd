class_name TestRun
extends RefCounted
## Automatischer Testlauf (niemand sitzt davor): stumm, ohne echte Tastatur, Maus und Gamepad, ohne Vibration, ohne Warten auf den
## Bildschirm (VSync). Erkannt an den Argumenten unten, damit man es bei keinem Aufruf vergessen kann. Von Hand gestartete Läufe
## („▶ Spiel starten“, --mobile, Aufnahmen mit --record) bleiben normal. Braucht ein Test etwas davon: --mit-ton, --mit-eingabe.

const SIGNS: Array[String] = ["--autotest", "--quit=", "--shot=", "--bg", "--mode-auto", "--strand-weg=", "--hold=", "--export-glb="]

static var _auto := -1
static var _movie_fps := -1.0


static func active() -> bool:
	if _auto < 0:
		_auto = 1 if _detect() else 0
	return _auto == 1


static func _detect() -> bool:
	if OS.has_feature("web"):
		return false
	var user := OS.get_cmdline_user_args()
	for a in user:
		if a.begins_with("--record="):         # hier fährt jemand
			return false
	if DisplayServer.get_name() == "headless" or "--write-movie" in OS.get_cmdline_args():
		return true
	for a in user:
		for s in SIGNS:
			if a == s or (s.ends_with("=") and a.begins_with(s)):
				return true
	return false


static func silent() -> bool:
	if not active():
		return false
	for a in OS.get_cmdline_user_args():
		if a == "--mit-ton" or a.begins_with("--music="):
			return false
	return true


static func no_input() -> bool:
	return active() and not "--mit-eingabe" in OS.get_cmdline_user_args()


## Echtes Gerät (nicht --hold/--touch-at, die schicken Aktionen und Finger)?
static func is_device(e: InputEvent) -> bool:
	return e is InputEventKey or e is InputEventMouse or e is InputEventJoypadButton or e is InputEventJoypadMotion


## Uhr für Töne in s (Pausen zwischen Rufen, Musik leiser). Beim Filmen zählt die Filmzeit, der Rechner ist dann schneller oder langsamer.
static func clock() -> float:
	if _movie_fps < 0.0:
		var a := OS.get_cmdline_args()
		var i := a.find("--fixed-fps")
		_movie_fps = a[i + 1].to_float() if "--write-movie" in a and i >= 0 and i + 1 < a.size() else 0.0
	return Engine.get_process_frames() / _movie_fps if _movie_fps > 0.0 else Time.get_ticks_msec() / 1000.0


## Gamepads zum Vibrieren und Abfragen: im Test keine.
static func pads() -> Array[int]:
	var none: Array[int] = []
	return none if no_input() else Input.get_connected_joypads()


static func start() -> void:
	if not active():
		return
	if silent():
		AudioServer.set_bus_mute(0, true)
	if no_input():
		for action in InputMap.get_actions():
			for ev in InputMap.action_get_events(action):
				if is_device(ev):
					InputMap.action_erase_event(action, ev)
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	print("TESTLAUF: Ton %s, Tastatur/Maus/Gamepad %s" % ["aus" if silent() else "an", "aus" if no_input() else "an"])
