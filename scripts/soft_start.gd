class_name SoftStart
extends RefCounted
## Start im Browser in Häppchen. Der Browser hat nur einen Faden: solange das Spiel in _ready die Welt baut, steht die ganze Seite, und nach
## ein paar Sekunden meldet er „Seite antwortet nicht“. Darum atmet der Aufbau dort zwischendurch durch (schritt, atem) und meldet den
## Fortschritt an die Ladeseite (wthLaden in tools/web/huelle.html). Sie liegt über dem Spiel, bis das erste Bild fertig ist.
## Am Desktop passiert nichts davon: kein await greift, _ready läuft wie immer in einem Zug durch.
##  * Neuer großer Brocken beim Start: eigener schritt() in main.gd, lange Schleifen mit „await SoftStart.atem()“.
##  * Die Shader übersetzt der Browser nebenher (tools/web/shader.js); fertig() wartet, bis die für dieses Szenario fertig sind.
## Test: --softstart (auch headless, Zeiten als Log LADEN), im Browser node tools/web/bauen.mjs.

const HAPPEN := 40                   # ms am Stück, dann darf der Browser kurz ran
const SHADER_MAX := 90000            # ms: so lange höchstens auf die Shader warten, danach geht es ohne sie weiter
const AUFNAHME := "--shader-aufnahme"

static var an := false
static var _web := false
static var _seit := 0                # ms: Beginn des laufenden Schritts
static var _luft := 0                # ms: letztes Durchatmen
static var _name := ""


static func beginne(game: Node) -> void:
	_web = OS.has_feature("web")
	an = _web or "--softstart" in OS.get_cmdline_user_args()
	if not an:
		return
	_seit = Time.get_ticks_msec()
	_luft = _seit
	# Halb aufgebaut darf noch nichts laufen, auf Tasten reagieren oder gezeichnet werden
	game.process_mode = Node.PROCESS_MODE_DISABLED
	game.get_viewport().disable_3d = true
	game.get_viewport().set_disable_input(true)


## Nächster Abschnitt: anteil = Fortschritt der Ladeseite (0..1) an seinem Beginn, text leer = der alte bleibt stehen.
static func schritt(anteil: float, text := "") -> void:
	if not an:
		return
	_melde(anteil, text)
	if text != "":
		_log(text)
	await _bild()


## In langen Schleifen: lässt den Browser kurz ran, wenn das Häppchen lang genug war.
static func atem() -> void:
	if an and Time.get_ticks_msec() - _luft > HAPPEN:
		await _bild()


## Alles steht: auf die Shader warten, die ersten Bilder verdeckt zeichnen, dann die Ladeseite wegnehmen.
static func fertig(game: Node, weather: Weather, settings: GameSettings, features: FeatureSet) -> void:
	if not an:
		return
	_log("Grafik")
	var vp := game.get_viewport()
	if AUFNAHME in OS.get_cmdline_user_args():
		vp.disable_3d = false
		game.process_mode = Node.PROCESS_MODE_INHERIT
		await _aufnahme(game, weather, settings, features)
		return
	var q := clampi(int(settings.values["quality"]), 0, 2)
	if _web:
		await _shader(weather.scenario, q)
	_melde(0.97)
	await _bild()
	vp.disable_3d = false
	game.process_mode = Node.PROCESS_MODE_INHERIT
	features.reflections = q >= 1            # die Spiegelungen brauchen eigene Shader: erst jetzt aufnehmen
	features.update_reflections()
	for i in 3:
		await _bild()
	vp.set_disable_input(false)
	_log("")
	an = false
	if _web:
		print("SHADER ", JavaScriptBridge.eval("window.wthShader ? wthShader.bericht() : 'aus'", true))
		JavaScriptBridge.eval("window.wthLaden && wthLaden.weg()", true)


static func _shader(scenario: String, quality: int) -> void:
	JavaScriptBridge.eval("window.wthShader && wthShader.brauche('%s', %d)" % [scenario, quality], true)
	var text := Loc.t("Grafik wird vorbereitet")
	var bis := Time.get_ticks_msec() + SHADER_MAX
	while Time.get_ticks_msec() < bis:
		var offen := int(JavaScriptBridge.eval("window.wthShader ? wthShader.offen : 0", true))
		if offen == 0:
			return
		var gesamt := int(JavaScriptBridge.eval("wthShader.gesamt", true))
		_melde(lerpf(0.8, 0.97, 1.0 - float(offen) / gesamt), text)
		await _bild()


## Nur tools/web/aufnahme.mjs: alle Szenarien in allen Grafikstufen zeigen (Startseite und Blick des Fahrers von beiden Stegen);
## shader.js schreibt mit, was Godot dabei an Shadern verlangt.
static func _aufnahme(game: Node, weather: Weather, settings: GameSettings, features: FeatureSet) -> void:
	var ids := PackedStringArray()
	for s: Dictionary in Weather.regular():
		ids.append(s["id"])
	var start: Camera3D = game.get_viewport().get_camera_3d()
	weather.set_scenario(ids[0])
	for i in 20:                             # was es nur in den ersten Bildern braucht, gilt überall (marke "")
		await _bild()
	for q in 3:
		settings.set_quality(q)
		features.reflections = q >= 1
		# Zwei Durchgänge: Spiegelungen werden gerade aufgenommen (eigene Shader), dann mit eingeschalteten Spiegelungen auf den Features
		for mit_spiegelung: bool in [false, true]:
			if mit_spiegelung and q >= 1:
				weather.set_scenario(ids[0])         # erst heraus aus dem Eis (letztes Szenario): der Wechsel nähme sonst neu auf
				await features.update_reflections()
			for id in ids:
				weather.set_scenario(id)
				JavaScriptBridge.eval("wthShader.marke('%s/%d')" % [id, q], true)
				if not mit_spiegelung:
					features.update_reflections()
				for cam: Camera3D in [start, game.get("cam")]:
					cam.current = true
					for i in 8:
						await _bild()
		print("AUFNAHME Grafikstufe %d" % q)
	JavaScriptBridge.eval("wthShader.fertig('%s')" % ",".join(ids), true)


static func _bild() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	_luft = Time.get_ticks_msec()


static func _melde(anteil: float, text := "") -> void:
	if _web:
		JavaScriptBridge.eval("window.wthLaden && wthLaden.stand(%f, %s)" % [anteil, JSON.stringify(text)], true)


static func _log(text: String) -> void:
	var jetzt := Time.get_ticks_msec()
	if _name != "":
		print("LADEN %s: %d ms" % [_name, jetzt - _seit])
	_name = text
	_seit = jetzt
