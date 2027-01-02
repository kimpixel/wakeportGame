class_name SoftStart
extends RefCounted
## Start im Browser in Häppchen. Der Browser hat nur einen Faden: solange das Spiel in _ready die Welt baut, steht die ganze Seite, und nach
## ein paar Sekunden meldet er „Seite antwortet nicht“. Darum atmet der Aufbau dort zwischendurch durch (schritt, atem) und meldet den
## Fortschritt an die Ladeseite (wthLaden in tools/web/huelle.html). Sie liegt über dem Spiel, bis das erste Bild fertig ist.
## Am Desktop passiert nichts davon: kein await greift, _ready läuft wie immer in einem Zug durch.
##  * Neuer großer Brocken beim Start: eigener schritt() in main.gd, lange Schleifen mit „await SoftStart.atem()“.
##  * „Strand erkunden“ genauso: strand_beginne/strand_fertig um main._enter_beach, die Schritte stehen in BeachWalk.enter, auf derselben
##    Ladeseite (seite…; den Download davor macht BeachPack).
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
static var _strand := false


static func beginne(game: Node) -> void:
	_web = OS.has_feature("web")
	if _web:      # der Schrift von Godot fehlen Pfeile und Zeichen (→ ▲ ♪ …), am Desktop springt Windows ein, im Browser niemand
		ThemeDB.fallback_font.fallbacks = [load("res://assets/fonts/inter.woff2")]
	an = _web or "--softstart" in OS.get_cmdline_user_args()
	if not an:
		return
	_seit = Time.get_ticks_msec()
	_luft = _seit
	_ruhe(game, true)
	game.get_viewport().set_disable_input(true)


## Halb aufgebaut darf noch nichts laufen, auf Tasten reagieren oder gezeichnet werden.
static func _ruhe(game: Node, on: bool) -> void:
	game.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	game.get_viewport().disable_3d = on


## „Strand erkunden“ gewählt: seine Shader übersetzen lassen, schon während strand.pck lädt.
static func strand_shader(weather: Weather, settings: GameSettings) -> void:
	if OS.has_feature("web"):
		_brauche("strand:" + weather.scenario, settings)


static func strand_beginne(game: Node) -> void:
	if an or not (_web or "--softstart" in OS.get_cmdline_user_args()):
		return                               # Desktop, oder der Start selbst läuft noch (--strand)
	an = true
	_strand = true
	_seit = Time.get_ticks_msec()
	seite(game, Loc.t("Strand wird geladen"))
	_ruhe(game, true)
	await _bild()


static func strand_fertig(game: Node, weather: Weather, settings: GameSettings) -> void:
	if not _strand:
		return
	_log("Strand-Grafik")
	if _web:
		await _shader("strand:" + weather.scenario, settings)
	_melde(0.97)
	await _bild()
	_ruhe(game, false)
	for i in 3:
		await _bild()
	_log("")
	_strand = false
	an = false
	seite_weg(game)
	if _web:
		print("SHADER Strand ", JavaScriptBridge.eval("window.wthShader ? wthShader.bericht() : 'aus'", true))


## Nächster Abschnitt: anteil = Fortschritt der Ladeseite (0..1) an seinem Beginn, text leer = der alte bleibt stehen.
## log = eigene Zeile LADEN im Log, ohne dass der Spieler etwas davon liest.
static func schritt(anteil: float, text := "", log := "") -> void:
	if not an:
		return
	_melde(anteil, text)
	if text != "" or log != "":
		_log(log if log != "" else text)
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
		_ruhe(game, false)
		await _aufnahme(game, weather, settings, features)
		return
	var q := clampi(int(settings.values["quality"]), 0, 2)
	if _web:
		await _shader(weather.scenario, settings)
	_melde(0.97)
	await _bild()
	_ruhe(game, false)
	features.reflections = q >= 1            # die Spiegelungen brauchen eigene Shader: erst jetzt aufnehmen
	features.update_reflections()
	for i in 3:
		await _bild()
	vp.set_disable_input(false)
	_log("")
	an = false
	if _web:
		print("SHADER ", JavaScriptBridge.eval("window.wthShader ? wthShader.bericht() : 'aus'", true))
		_js("wthLaden.weg()")


static func _brauche(scenario: String, settings: GameSettings) -> void:
	JavaScriptBridge.eval("window.wthShader && wthShader.brauche('%s', %d)" % [scenario, clampi(int(settings.values["quality"]), 0, 2)], true)


static func _shader(scenario: String, settings: GameSettings) -> void:
	_brauche(scenario, settings)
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
	for s: Dictionary in Weather.SCENARIOS.filter(func(x: Dictionary) -> bool: return not x.has("special") or x["id"] == "nikolaus"):      # der kommt ohne Blende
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
	await _aufnahme_strand(game, weather, settings, ids)
	var alle := ids.duplicate()
	for id in ids:
		alle.append("strand:" + id)
	JavaScriptBridge.eval("wthShader.fertig('%s')" % ",".join(alle), true)


## Dasselbe zu Fuß am Strand: von jedem Startpunkt einmal rundum. Jede Grafikstufe betritt ihn neu (Shop und Gäste richten sich danach).
static func _aufnahme_strand(game: Node, weather: Weather, settings: GameSettings, ids: PackedStringArray) -> void:
	var da := [false]
	(game.get("beach_pack") as BeachPack).fetch(func() -> void: da[0] = true)
	while not da[0]:
		await _bild()
	var walk: BeachWalk = game.get("walk")
	Engine.time_scale = 8.0                          # Shop und Lampen richten sich nur alle 0,1 s nach der Kamera
	for q in 3:
		settings.set_quality(q)
		weather.set_scenario(ids[0])
		JavaScriptBridge.eval("wthShader.marke('strand:*/%d')" % q, true)
		_ruhe(game, true)
		await game.call("_enter_beach")
		_ruhe(game, false)
		for i in 90:                                 # Gäste und Dinge kommen nach und nach
			await _bild()
		for id in ids:
			weather.set_scenario(id)
			JavaScriptBridge.eval("wthShader.marke('strand:%s/%d')" % [id, q], true)
			for n: int in [0, 1, 2, 4]:                   # beim Betreten kommen die Spiegelungen des Shops nacheinander dazu
				walk.shop.show_probes(n)
				for i in 3:
					await _bild()
			for platz in walk.spawn_count():
				walk.show_spawn(platz)
				for richtung in 4:
					walk.turn(PI / 2)
					for i in 3:
						await _bild()
		print("AUFNAHME Strand, Grafikstufe %d" % q)


## Ladeseite noch einmal über das Spiel legen (BeachPack, strand_beginne). Darunter reagiert nichts mehr auf Tasten.
static func seite(node: Node, text: String, zurueck := "") -> void:
	node.get_viewport().set_disable_input(true)
	_js("wthLaden.zeige(%s, %s)" % [JSON.stringify(text), JSON.stringify(zurueck)])


static func seite_stand(anteil: float, text: String) -> void:
	_js("wthLaden.stand(%f, %s)" % [anteil, JSON.stringify(text)])


static func seite_fehler(text: String, nochmal: String, zurueck: String) -> void:
	_js("wthLaden.fehler(%s, %s, %s)" % [JSON.stringify(text), JSON.stringify(nochmal), JSON.stringify(zurueck)])


## Gedrückter Knopf der Ladeseite: "nochmal", "zurueck" oder leer.
static func seite_wunsch() -> String:
	return str(_js("wthLaden.wunsch()")) if OS.has_feature("web") else ""


static func seite_weg(node: Node) -> void:
	node.get_viewport().set_disable_input(false)
	_js("wthLaden.weg()")


static func _js(code: String) -> Variant:
	return JavaScriptBridge.eval("window.wthLaden && " + code, true) if OS.has_feature("web") else null


static func _bild() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	_luft = Time.get_ticks_msec()


static func _melde(anteil: float, text := "") -> void:
	seite_stand(anteil, text)


static func _log(text: String) -> void:
	var jetzt := Time.get_ticks_msec()
	if _name != "":
		print("LADEN %s: %d ms" % [_name, jetzt - _seit])
	_name = text
	_seit = jetzt
