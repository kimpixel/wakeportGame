class_name BeachDream
extends Node
## Versteckte Zugänge zu den verrückten Szenarien (Nutzervorgabe: die stehen in keiner Auswahl). Zwei Arten, je nachdem, wo man ruhig bleibt:
##  * "tuch": im Hochsommer auf ein freies Handtuch legen. Die Augen fallen zu, beim Öffnen liegt man am Schoko-See.
##  * "wc":   auf eine der beiden Toiletten setzen, bei jedem Wetter. Die Kabine rumpelt und hebt ab, draußen ist dann Weltraum.
## Aufstehen beendet nichts: man kann herumlaufen und mit einem Brett losfahren. Zurück geht es auf demselben Weg (wieder hinlegen bzw.
## hinsetzen), mit Z oder über die Startseite. Neuer Zugang: Art in BeachActions melden, hier in _target() und ABLAUF eintragen. Log TRAUM.

const WAIT := 4.0                    # s ruhig liegen oder sitzen, bis es losgeht; vorher passiert nichts Auffälliges
## Art: [Farbe der Blende, s vor der Blende, s zublenden, s ganz zu (dort wechselt das Szenario, auch der erste Aufbau bleibt unsichtbar), s aufblenden]
const ABLAUF := {"tuch": [Color.BLACK, 0.0, 1.5, 1.7, 2.2], "wc": [Color(0.93, 0.96, 1.0), 2.4, 0.9, 1.7, 1.8]}
const QUAKE := 0.022                 # m, so weit wackelt die Kamera beim Abheben höchstens

var _walk: BeachWalk
var _lid: ColorRect
var _still := 0.0                    # s, die man schon ruhig ist, < 0 = erst wieder nach dem Aufstehen
var _t := -1.0                       # Ablauf, < 0 = wach
var _art := ""
var _to := ""
var _roar: AudioStreamPlayer


func setup(walk: BeachWalk) -> void:
	_walk = walk
	_lid = ColorRect.new()
	_lid.color = Color(0.0, 0.0, 0.0, 0.0)
	_lid.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	walk._ui.add_child(_lid)


func reset() -> void:
	_still = 0.0
	_t = -1.0
	_lid.color.a = 0.0
	_walk.quake = Vector3.ZERO
	if _roar:
		_roar.stop()


## Wohin es von hier geht, "" = nirgends.
func _target(art: String) -> String:
	var w: Weather = _walk.game.weather
	match art:
		"tuch":
			return str({"hochsommer": "schoko", "schoko": "hochsommer"}.get(w.scenario, ""))
		"wc":
			return w.regular_before() if w.scenario == "weltraum" else "weltraum"
	return ""


## art = wo man gerade ruhig liegt oder sitzt ("tuch", "wc"), sonst ""
func step(delta: float, art: String) -> void:
	if _t < 0.0:
		if art == "":
			_still = 0.0
		elif _still >= 0.0:
			_still += delta
			if _still >= WAIT:
				_still = -1.0
				_to = _target(art)
				if _to != "":
					_start(art)
		return
	var a: Array = ABLAUF[_art]
	var shut: float = a[1] + a[2]
	var open: float = shut + a[3]
	if _t < shut and art == "":                      # vorher aufgestanden: alles wieder ruhig
		_lid.color.a = move_toward(_lid.color.a, 0.0, delta / 0.4)
		_walk.quake = Vector3.ZERO
		if _roar:
			_roar.volume_db = move_toward(_roar.volume_db, -60.0, 90.0 * delta)
		if _lid.color.a <= 0.0 and (_roar == null or _roar.volume_db <= -60.0):
			reset()
		return
	var before := _t
	_t += delta
	if before < shut and _t >= shut:
		_walk.game.weather.set_scenario(_to)         # nur das Wetter: die gewählte Einstellung bleibt, wie sie ist
		print("TRAUM ", _art, " ", _to)
	if before < open and _t >= open:
		_walk.show_title(tr(_walk.game.weather.scenario_name()))
	_lid.color.a = smoothstep(a[1], shut, _t) * (1.0 - smoothstep(open, open + a[4], _t))
	if _art == "wc":
		var k := smoothstep(0.0, shut, _t) * (1.0 - smoothstep(open - 0.5, open + a[4], _t))
		_walk.quake = Vector3(sin(_t * 41.0) + sin(_t * 67.0), sin(_t * 53.0) + sin(_t * 31.0), sin(_t * 47.0)) * QUAKE * 0.5 * k
		if int(_t * 5.0) != int(before * 5.0) and k > 0.1:
			_walk.tap(0.5, -60.0, int(30 + 60 * k), 0.5 * k)           # Handy und Gamepad vibrieren mit
	if _t >= open + a[4]:
		reset()
		_still = -1.0


func _start(art: String) -> void:
	_art = art
	_t = 0.0
	_lid.color = Color(ABLAUF[art][0], 0.0)
	if art == "wc":
		if _roar == null:
			_roar = AudioStreamPlayer.new()
			_roar.bus = Sfx.BUS_FX
			_roar.stream = (_walk.game.sfx as Sfx).make_lift_off()
			add_child(_roar)
		_roar.volume_db = -7.0
		_roar.play()
