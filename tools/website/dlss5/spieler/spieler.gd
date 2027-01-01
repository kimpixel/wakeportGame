extends TextureRect
## Zeigt die Bilder eines Ordners nacheinander, ReShade (DLSS 5) filtert das Fenster, und je Bild wird ein Bildschirmfoto ausgelöst.
## Godot selbst sieht den Filter nicht: er kommt erst nach dem Zeichnen dazu. Darum speichert ReShade, hier wird nur umbenannt.
##   -- EIN AUS FOTOS HALTEN   Ordner mit Bildern, Zielordner, Ordner der Bildschirmfotos, Bilder je Foto

const WARM := 40                 # so oft steht das erste Bild, bis sich der Filter eingeschwungen hat
const CUT := 12                  # Bilder nach einem Schnitt (anderer Teil = anderer Name vor dem „-“), sonst bleibt das alte Bild als Schleier stehen
const READY_MAX := 900.0         # s: der Shader wird je Bildgröße einmal übersetzt, das dauert einige Minuten
const SHOT_MAX := 8.0

var _in := ""
var _out := ""
var _shots := ""
var _hold := 3
var _key: Dictionary


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	_in = a[0]
	_out = a[1]
	_shots = a[2]
	_hold = maxi(1, a[3].to_int())
	_run()


func _run() -> void:
	var files: Array[String] = []
	for f in DirAccess.get_files_at(_in):
		if f.get_extension().to_lower() in ["jpg", "png"]:
			files.append(f)
	files.sort()
	var first := Image.load_from_file(_in.path_join(files[0]))
	get_window().size = first.get_size()
	size = first.get_size()
	texture = ImageTexture.create_from_image(first)
	_key = OS.execute_with_pipe("powershell", ["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", ProjectSettings.globalize_path("res://taste.ps1")], false)
	print("SPIELER %s, %d Bilder" % [first.get_size(), files.size()])
	# dlss5.mjs liest das Protokoll des Filters und legt diese Datei an, sobald er läuft
	var t := Time.get_ticks_msec()
	while not FileAccess.file_exists(_shots.path_join("bereit")):
		if Time.get_ticks_msec() - t > READY_MAX * 1000.0:
			return _fail("Der Filter ist nicht angelaufen")
		await get_tree().create_timer(0.2).timeout
	for i in WARM:
		await get_tree().process_frame
	for i in files.size():
		if i > 0:
			(texture as ImageTexture).update(Image.load_from_file(_in.path_join(files[i])))
		for _n in CUT if i > 0 and files[i].get_slice("-", 0) != files[i - 1].get_slice("-", 0) else _hold:
			await RenderingServer.frame_post_draw
		if not await _shoot(files[i]):
			return _fail("Kein Bildschirmfoto von " + files[i])
		print("BILD %d %d" % [i + 1, files.size()])
	get_tree().quit()


func _fail(why: String) -> void:
	print("FEHLER " + why)
	get_tree().quit(1)


func _shoot(file: String) -> bool:
	var t := Time.get_ticks_msec()
	_press(true)
	while Time.get_ticks_msec() - t < SHOT_MAX * 1000.0:
		await RenderingServer.frame_post_draw
		for f in DirAccess.get_files_at(_shots):
			if f.get_extension() != "jpg":
				continue
			var b := FileAccess.get_file_as_bytes(_shots.path_join(f))      # noch im Schreiben: Ende (FF D9) fehlt
			if b.size() > 100 and b[-2] == 0xFF and b[-1] == 0xD9:
				_press(false)                    # ReShade fragt die Tasten nur einmal je Bild ab: so lange gedrückt halten
				for _n in 2:
					await RenderingServer.frame_post_draw
				return DirAccess.rename_absolute(_shots.path_join(f), _out.path_join(file.get_basename() + ".jpg")) == OK
	print("TASTE ", (_key["stdio"] as FileAccess).get_buffer(400).get_string_from_utf8(), (_key["stderr"] as FileAccess).get_buffer(400).get_string_from_utf8())
	return false


## F11 (KeyScreenshot in dlss5.mjs) an das eigene Fenster: + gedrückt, − losgelassen
func _press(down: bool) -> void:
	var h := DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE)
	(_key["stdio"] as FileAccess).store_line(str(h if down else -h))
	(_key["stdio"] as FileAccess).flush()
