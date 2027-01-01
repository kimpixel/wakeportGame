class_name Replay
extends Node
## Aufnahme und Wiedergabe der Eingaben (fürs Video): Tricks in Zeitlupe fahren, danach in
## normalem Tempo wiedergeben bzw. mit dem Movie Maker rendern.
##
## Das Spiel ist bei gleicher Eingabe nur dann gleich, wenn jedes Bild gleich lang ist: darum
## laufen Aufnahme und Wiedergabe immer mit --fixed-fps (Spielzeit je Bild fest, Standard 240).
## Zeitlupe = weniger echte Bilder pro Sekunde (Engine.max_fps), die Spielzeit je Bild bleibt.
##
##   --record=DATEI      Eingaben aufnehmen, beim Beenden speichern (relativ zum Projekt, z. B. video/clips/raley.json)
##   --slowmo=F          Zeitlupe bei der Aufnahme (0.25 = viertel Tempo)
##   --replay=DATEI      Aufnahme abspielen (Kommandozeile, Einstellungen und Zufall wie bei der Aufnahme)
##   --takeover=SEK      mit --replay und --record: bis SEK abspielen, dann selbst weiterfahren
##                       (bis 2 s davor im Schnelldurchlauf); jede Spieltaste übernimmt auch sofort
##
## Gespeichert je Physik-Tick (120 Hz) nur die Änderungen der Spieltasten, dazu Start/R als Ereignis, jede geänderte
## Einstellung (auch Outfit mit K), jeder im F4-Panel verstellte Wert, jeder Wetterwechsel (egal ob Z, Ziffern oder Einstellungen), die von Hand gedrehte
## Kamera, die Knöpfe im Challenge-Fenster und zur Kontrolle alle 0,5 s die Lage (Wiedergabe meldet Abweichungen).
## Am Strand zusätzlich der Weg der Figur und die Kamera: dort sind so viele Leute, Türen und Blätter unterwegs, dass die
## Eingaben allein nach Minuten nicht mehr genau an derselben Stelle ankämen. Pausen und Menüs sind nicht mit drauf.
## Zurück zur Startseite beendet die Aufnahme (gespeichert wird wie beim Schließen des Fensters).

## 3: Strand, Kamera, Einstellungen, Wetter, Challenges; Zufall alle 0,5 s neu festgelegt
## 2: Stärke nach der Totzone (1: Rohwert, auf 0,001 gerundet – wird umgerechnet)
const VERSION := 3
## Gehaltene Spieltasten (fragt der Fahrer je Tick ab), mit Stärke (Handy-Neigung, Gamepad)
const POLLED := ["steer_left", "steer_right", "pitch_front", "pitch_back", "release", "jump", "swim",
	"jump_analog", "spin_left", "spin_right", "use", "spawn_prev", "spawn_next"]
const RUN := "run"             # am Strand rennen (Umschalt oder Strg, BeachWalk.wants_run), steht bei den Eingaben
## Tasten, die als Ereignis wirken (main._unhandled_input): Start, R, nächstes Szenario, Outfit, Anlagen-Tempo
const EVENTS := ["start", "reset", "shuffle", "outfit", "speed_up", "speed_down"]
## Davon ab Version 3 aufgenommen (der Rest steckt in Einstellungen und Wetter), dazu Kamera, Autopilot
const REC_EVENTS := ["start", "reset", "camera", "autopilot"]
const SKIP_SETTINGS := ["scenario", "lang", "mode", "preset_ver"]     # Szenario kommt als Wetter; Sprache baute die Szene neu auf
const TRACK_EVERY := 3         # Ticks zwischen zwei Punkten von Weg und Kamera (dazwischen gerade Linie)
const PANEL_SHOW := 1.5        # s: so lange steht das Challenge-Fenster bei der Wiedergabe, dann geht es weiter
const SCENARIO := "scenario:"   # Szenario-Taste (1 – 0): gespeichert als scenario:ID
## Diese Argumente gehören zur Aufnahme selbst, nicht zur Szene (--hold steckt schon in den Eingaben)
const OWN_ARGS := ["--record=", "--replay=", "--slowmo=", "--takeover=", "--hold=", "--quit=", "--shot", "--go=", "--next-at=", "--wetter-folge="]
const CHECK_EVERY := 60        # Ticks zwischen zwei Lage-Kontrollen
const CHECK_TOL := 0.02        # m: ab hier gilt die Wiedergabe als abgewichen
const WALK_TOL := 1.0           # m zu Fuß: die Figur wird sanft auf dem aufgenommenen Weg gehalten, kleine Abweichungen sieht man nicht
const FF_BEFORE := 2.0         # s vor --takeover wieder Zeitlupe

var game: Node                 # main.gd (Fahrer, _unhandled_input)
var record_path := ""
var replay_path := ""
var slowmo := 1.0
var takeover_at := -1.0

var tick := 0                  # Physik-Ticks seit dem Start (nur ungepaust)
var fps := 0                   # --fixed-fps dieses Laufs
var clip := {}                 # geladene Aufnahme
var _rec := {"input": [], "events": [], "check": [], "walk": [], "cam": []}
var _last := {}                # Aktion -> zuletzt aufgenommene Stärke
var _in_i := 0                 # nächste abzuspielende Eingabe
var _ev_i := 0                 # nächstes abzuspielendes Ereignis
var _playing := false
var _held := {}                # von der Wiedergabe gedrückte Aktionen
var _max_dev := 0.0
var _warned := false
var _ff := false               # Schnelldurchlauf bis kurz vor --takeover
var _pad_events: Array = []     # während der Wiedergabe abgemeldete Gamepad-Belegung [Aktion, Ereignis]
const PAD_TAKEOVER := 0.5        # Stick-Ausschlag, ab dem man mit dem Controller übernimmt
var _frames := 0              # Bilder bis zur Erkennung der festen Bildrate (-1: keine)
var _same := 0
var _seed := 1
var _frame_us := 0             # µs je echtem Bild (0 = so schnell es geht)
var _next_us := 0
var _use := false               # Aktion „use“ (Strand), je Tick abgefragt
var _use_new: Array[bool] = []   # noch nicht abgeholte Wechsel (use_edge)
var _wetter: Array = []        # zuletzt aufgenommenes Wetter
var _queue: Array[String] = [] # Aufnahme: Ereignisse bis zum nächsten Tick (dort wirken sie auch bei der Wiedergabe)
var _feeding := false
var _reseed_from := INF        # ab diesem Tick alle 0,5 s den Zufall neu festlegen
var _wk_i := 0
var _cam_i := 0
var _panel_t := 0.0
var _t0 := 0                   # ms: Beginn (zeigt beim Speichern die echte Dauer)


## Kommandozeile der Aufnahme vor die aktuelle setzen (die aktuelle gewinnt, z. B. --set=quality=2).
static func merged_args(args: PackedStringArray) -> PackedStringArray:
	var out := PackedStringArray()
	for a in args:
		if a.begins_with("--replay="):
			var c := load_clip(a.substr(9))
			for b: String in c.get("args", []):
				out.append(b)
	out.append_array(args)
	return out


static func path_of(p: String) -> String:
	if p.is_absolute_path():
		return p
	return ProjectSettings.globalize_path("res://").path_join(p)


static func load_clip(p: String) -> Dictionary:
	var f := FileAccess.open(path_of(p), FileAccess.READ)
	if f == null:
		push_error("REPLAY: Datei nicht gefunden: " + path_of(p))
		return {}
	var d: Variant = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}


func active() -> bool:       # auch, bevor der Knoten in der Szene hängt
	return record_path != "" or replay_path != ""


func recording() -> bool:
	return record_path != ""


## Gleich nach den Argumenten (vor dem Aufbau der Szene): Zufall festlegen – Wiedergabe wie die Aufnahme.
func early_seed() -> void:
	if replay_path != "":
		clip = load_clip(replay_path)
	Engine.physics_jitter_fix = 0.0          # sonst sind die ersten Bilder ungleich lang, je nachdem, wann die Szene startet
	_seed = int(clip.get("seed", 1)) if replay_path != "" else randi() % 1000000
	seed(_seed)


## Einstellungen der Aufnahme übernehmen (vor --set, ohne zu speichern).
func apply_settings(settings: GameSettings) -> void:
	if replay_path == "":
		return
	for k: String in clip.get("settings", {}):
		if settings.values.has(k):
			settings.values[k] = type_convert(clip["settings"][k], typeof(GameSettings.DEFAULTS[k]))


## Am Ende von main._ready: Aufnahme vorbereiten (Bildrate und Zeitlupe kommen in _process).
func begin(settings: GameSettings) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_t0 = Time.get_ticks_msec()
	if record_path != "":
		var args := PackedStringArray()
		for a in OS.get_cmdline_user_args():
			if not OWN_ARGS.any(func(o: String) -> bool: return a.begins_with(o)):
				args.append(a)
		if replay_path != "":
			args = PackedStringArray(clip.get("args", []))   # Szene wie in der Vorlage
		elif game.weather.scenario != "" and not Array(args).any(func(a: String) -> bool: return a.begins_with("--scenario=")):
			args.append("--scenario=" + game.weather.scenario)   # Szenario der Aufnahme festhalten
		if replay_path == "":            # Anlage und Setup auch: sonst nähme die Wiedergabe die gerade eingestellten
			for x: Array in [["--terminal=", game.terminal], ["--setup=", game._setups[game._setup_idx]["id"]]]:
				if not Array(args).any(func(a: String) -> bool: return a.begins_with(x[0]) or a.begins_with("--mode=")):
					args.append(x[0] + str(x[1]))
		_rec["version"] = VERSION
		_rec["fps"] = 0                  # kommt mit der Erkennung in _process
		_rec["tick_rate"] = Engine.physics_ticks_per_second
		_rec["seed"] = _seed
		_rec["args"] = Array(args)
		_rec["settings"] = settings.values.duplicate()
		_wetter = _weather_now()
		settings.changed.connect(_on_setting)
		if game.debug_params:
			game.debug_params.param_changed.connect(_on_param)
		game.task_panel.go_pressed.connect(_on_panel.bind("go"))
		game.task_panel.next_pressed.connect(_on_panel.bind("next"))
	_playing = replay_path != "" and not clip.is_empty()
	if _playing:
		_strip_pad()
		if int(clip.get("version", 1)) >= 3:
			_reseed_from = float(clip.get("reseed", 0))
	else:
		_reseed_from = 0.0
	_ff = _playing and takeover_at > FF_BEFORE
	print("REPLAY bereit: %s%s Zeitlupe=%.2f" % [
		("Aufnahme " + record_path + " ") if record_path != "" else "",
		("Wiedergabe " + replay_path) if replay_path != "" else "", slowmo])


func _process(delta: float) -> void:
	if not active():
		return
	if fps == 0 and _frames >= 0:
		_detect_fps(delta)
	if _playing:
		_press_panel(delta)
	if _frame_us > 0:
		# Bremse: mit --fixed-fps wirkt Engine.max_fps nicht, also selbst warten (ohne Drift aufsummiert)
		var now := Time.get_ticks_usec()
		_next_us += _frame_us
		if now < _next_us:
			OS.delay_usec(_next_us - now)
		elif now > _next_us + 100000:
			_next_us = now                     # zu langsam gerendert: nicht nachholen


## --fixed-fps erkennen: dann ist jedes Bild genau 1/fps lang (die Engine verrät den Wert nicht).
func _detect_fps(delta: float) -> void:
	_frames += 1
	var n := roundi(1.0 / delta) if delta > 0.0 else 0
	if n in [30, 60, 120, 240] and absf(delta - 1.0 / n) < 1e-9:      # die ersten Bilder sind manchmal gleichmäßig länger
		_same += 1
	else:
		_same = 0
	if _same >= 3:
		fps = n
		_rec["fps"] = fps
		var want := int(clip.get("fps", fps)) if replay_path != "" else fps
		if want != fps:
			push_error("REPLAY: aufgenommen mit --fixed-fps %d, jetzt %d – die Wiedergabe weicht ab" % [want, fps])
		print("REPLAY Bildrate fest: %d fps" % fps)
		_set_speed()
	elif _frames > 30:
		_frames = -1
		push_error("REPLAY: ohne --fixed-fps 240 ist die Wiedergabe nicht gleich (Bildlänge schwankt)")


## Echte Bildrate: Zeitlupe bei der Aufnahme, Schnelldurchlauf bis kurz vor --takeover.
func _set_speed() -> void:
	if DisplayServer.get_name() == "headless" or fps == 0:
		return
	# Spielzeit je Bild ist fest (1/fps): echtes Tempo = echte Bilder pro Sekunde / fps. VSync würde bremsen.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_frame_us = 0 if _ff else roundi(1e6 / (fps * (slowmo if record_path != "" else 1.0)))
	_next_us = Time.get_ticks_usec()


## Zu Beginn jedes Physik-Ticks (vor dem Fahrer): Wiedergabe einspielen, dann aufnehmen.
func step() -> void:
	if _playing:
		_play_tick()
	if record_path != "":
		_record_events()
		var run := 1.0 if game.walk.active and game.walk.wants_run() else 0.0
		if run != _last.get(RUN, 0.0):
			_last[RUN] = run
			_rec["input"].append([tick, RUN, run])
		for a: String in POLLED:
			# Stärke nach der Totzone, ungerundet: genau das liest der Fahrer (Input.get_axis). Der Rohwert
			# (Version 1) ließ Stick-Wackeln unter der Totzone mitlenken – die Wiedergabe lief auseinander.
			var v := Input.get_action_strength(a)
			if v != _last.get(a, 0.0):
				_last[a] = v
				_rec["input"].append([tick, a, v])
	var use := Input.is_action_pressed("use")
	if use != _use:
		_use = use
		_use_new.append(use)
	if not game.walk.active:
		_use_new.clear()
	_step_tracks()
	if tick % CHECK_EVERY == 0:
		if tick >= _reseed_from:
			seed(_seed + tick)
		var p: Vector3 = game.walk.place() if game.walk.active else game.rider.pos
		if record_path != "":
			_rec["check"].append([tick, p.x, p.y, p.z])
		if _playing:
			_check(p)
	tick += 1


func _play_tick() -> void:
	var t := float(tick) / Engine.physics_ticks_per_second
	if _ff and t >= takeover_at - FF_BEFORE:
		_ff = false
		_set_speed()
	if takeover_at > 0.0 and t >= takeover_at:
		take_over("")
		return
	var inp: Array = clip.get("input", [])
	while _in_i < inp.size() and int(inp[_in_i][0]) <= tick:
		var e: Array = inp[_in_i]
		_in_i += 1
		var v := float(e[2])
		if e[1] == RUN:
			game.walk.run_held = v > 0.0
			continue
		if int(clip.get("version", 1)) < 2:
			v = _strength_v1(e[1], v)
		if v > 0.0:
			Input.action_press(e[1], v)
			_held[e[1]] = true
		else:
			Input.action_release(e[1])
			_held.erase(e[1])
	var evs: Array = clip.get("events", [])
	while _ev_i < evs.size() and int(evs[_ev_i][0]) <= tick:
		var what: String = evs[_ev_i][1]
		if what == "panel":
			break                              # Knopf im Challenge-Fenster: drückt _press_panel, sobald es offen ist
		_ev_i += 1
		if what.begins_with(SCENARIO):
			game._pick_scenario(what.trim_prefix(SCENARIO))
		elif what == "set":
			var key: String = evs[_ev_i - 1][2]
			if GameSettings.DEFAULTS.has(key):
				game.settings.set_v(key, type_convert(evs[_ev_i - 1][3], typeof(GameSettings.DEFAULTS[key])))
		elif what == "f4":
			var e: Array = evs[_ev_i - 1]
			if game.debug_params == null or not game.debug_params.put(e[2], e[3], e[4]):
				print("REPLAY F4-WERT fehlt: %s.%s" % [e[2], e[3]])
		elif what == "wetter":
			_set_weather(evs[_ev_i - 1][2])
		else:
			_exec(what)
	if tick >= int(clip.get("ticks", 0)) and (_in_i >= inp.size() and _ev_i >= evs.size() or tick >= int(clip.get("ticks", 0)) + 240):
		_finish_play()


func _finish_play() -> void:
	_playing = false
	_release_all("")
	_restore_pad()
	print("REPLAY ENDE t=%.2f max. Abweichung %.3f m" % [float(tick) / Engine.physics_ticks_per_second, _max_dev])


## Eine Ereignis-Taste ausführen und (bei der Aufnahme) festhalten – immer genau zu Beginn eines Ticks.
func _exec(what: String) -> void:
	if what == "help":                   # alte Aufnahmen: die Hilfe pausiert heute das Spiel
		return
	if record_path != "" and (what in REC_EVENTS or what == "again"):
		_rec["events"].append([tick, what])
	if what == "again":
		game._play_again()
		return
	var ev := InputEventAction.new()
	ev.action = what
	ev.pressed = true
	_feeding = true
	game._unhandled_input(ev)
	_feeding = false


## „Erneut spielen“ nach der Runde: bei der Aufnahme erst im nächsten Tick (true = übernommen).
func defer_again() -> bool:
	if record_path == "" or _playing:
		return false
	_queue.append("again")
	return true


func _record_events() -> void:
	for a in _queue:
		_exec(a)
	_queue.clear()
	var w := _weather_now()
	if w != _wetter:
		_wetter = w
		_rec["events"].append([tick, SCENARIO + str(w[0])] if w[0] != "" else [tick, "wetter", w])


## Szenario bzw. von Hand eingestelltes Wetter.
func _weather_now() -> Array:
	var w: Weather = game.weather
	return [w.scenario, w.preset, w.day, w.hour] if w.scenario == "" else [w.scenario]


func _set_weather(w: Array) -> void:
	var we: Weather = game.weather
	we.set_preset(int(w[1]))
	we.day = int(w[2])
	we.set_hour(float(w[3]))


func _on_setting(key: String) -> void:
	if record_path != "" and not key in SKIP_SETTINGS and not (key == "quality" or key.begins_with("w_") or key.begins_with("vol_") or key.begins_with("music")):     # Grafik und Ton bestimmt das Video
		_rec["events"].append([tick, "set", key, game.settings.get_v(key)])


## Wert im F4-Panel verstellt. Er wirkt ab dem nächsten Tick; beim Ziehen am Regler zählt je Tick nur der letzte.
func _on_param(file: String, param: String, value: Variant) -> void:
	if record_path == "":
		return
	var evs: Array = _rec["events"]
	for i in range(evs.size() - 1, -1, -1):
		if int(evs[i][0]) != tick:
			break
		if evs[i][1] == "f4" and evs[i][2] == file and evs[i][3] == param:
			evs[i][4] = value
			return
	evs.append([tick, "f4", file, param, value])


func _on_panel(which: String) -> void:
	if record_path != "":
		_rec["events"].append([tick, "panel", which])


## Challenge-Fenster (das Spiel steht, es gibt keine Ticks): kurz zeigen, dann denselben Knopf drücken wie bei der Aufnahme.
func _press_panel(delta: float) -> void:
	if not game.task_panel.is_open():
		_panel_t = 0.0
		return
	_panel_t += delta
	if _panel_t < (0.05 if _ff else PANEL_SHOW):
		return
	_panel_t = 0.0
	var evs: Array = clip.get("events", [])
	for i in range(_ev_i, evs.size()):
		if evs[i][1] == "panel":
			_ev_i = i + 1
			(game.task_panel.go_pressed if evs[i][2] == "go" else game.task_panel.next_pressed).emit()
			return
	if takeover_at > 0.0:
		take_over("")
	else:
		_finish_play()


## Weg am Strand und Kamera: aufnehmen (nur, wenn sich etwas ändert) bzw. einspielen.
func _step_tracks() -> void:
	var wa: BeachWalk = game.walk
	var ca: ChaseCamera = game.cam
	if record_path != "" and tick % TRACK_EVERY == 0:
		if wa.active:
			_track("walk", wa.track())
		else:
			_track("cam", [snappedf(ca._off_yaw, 0.0001), snappedf(ca._off_pitch, 0.0001), snappedf(ca.distance, 0.001)])
	if not _playing:
		return
	if wa.active:
		var l: Array = clip.get("walk", [])
		_wk_i = _seek(l, _wk_i)
		if _wk_i >= 0 and not l.is_empty() and int(l[_wk_i][0]) <= tick:
			var a: Array = l[_wk_i]
			var b: Array = l[mini(_wk_i + 1, l.size() - 1)]
			wa.follow(a, b, _between(a, b))
	else:
		var l: Array = clip.get("cam", [])
		_cam_i = _seek(l, _cam_i)
		if not l.is_empty() and int(l[_cam_i][0]) <= tick:
			var a: Array = l[_cam_i]
			var b: Array = l[mini(_cam_i + 1, l.size() - 1)]
			var k := _between(a, b)
			ca._off_yaw = lerp_angle(a[1], b[1], k)
			ca._off_pitch = lerpf(a[2], b[2], k)
			ca.distance = lerpf(a[3], b[3], k)


func _track(list: String, v: Array) -> void:
	if v != _last.get(list):
		_last[list] = v
		_rec[list].append([tick] + v)


func _seek(l: Array, i: int) -> int:
	while i + 1 < l.size() and int(l[i + 1][0]) <= tick:
		i += 1
	return i


## Stelle zwischen zwei Punkten 0..1; stand dazwischen alles still, erst kurz vor dem zweiten los.
func _between(a: Array, b: Array) -> float:
	var t1 := float(b[0])
	var t0 := maxf(float(a[0]), t1 - TRACK_EVERY)
	return clampf((tick - t0) / (t1 - t0), 0.0, 1.0) if t1 > t0 else 0.0


## Strand-Taste „use“ gerade gedrückt (down) bzw. losgelassen: genau zum Tick, sonst wirkte sie bei der Wiedergabe ein Bild später.
func use_edge(down: bool) -> bool:
	if _use_new.is_empty() or _use_new[0] != down:
		return false
	_use_new.pop_front()
	return true


## Start aus einem Fenster heraus: auf den nächsten Tick warten. Ein Knopf fällt mal vor, mal nach einem Tick, der Abstand bis zum
## Losfahren wäre bei der Wiedergabe sonst um einen Tick anders.
func align() -> void:
	if active():
		var tree: SceneTree = game.get_tree()
		while tick == 0 and not tree.paused:       # beim Filmen startet die Szene mitten in einem Bild: immer erst den ersten Tick abwarten
			await tree.physics_frame
		await tree.process_frame
		await tree.physics_frame


## Startseite während der Aufnahme: das war es. true = Spiel wird beendet.
func finish() -> bool:
	if record_path == "":
		return false
	save()
	get_tree().quit()
	return true


## Godot liest Gamepads auch ohne Fensterfokus: ein angeschlossener Controller (Stick-Rauschen) mischte sich in die
## eingespielten Eingaben, die Wiedergabe lief im Fenster jedes Mal anders. Darum während der Wiedergabe abmelden.
func _strip_pad() -> void:
	for action in InputMap.get_actions():
		for ev in InputMap.action_get_events(action):
			if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
				InputMap.action_erase_event(action, ev)
				_pad_events.append([action, ev])


func _restore_pad() -> void:
	for p: Array in _pad_events:
		if InputMap.has_action(p[0]):
			InputMap.action_add_event(p[0], p[1])
	_pad_events.clear()


## Aufnahme Version 1 enthielt den Rohwert (Stick-Ausschlag, gerundet): so rechnet ihn Godot in die Stärke um
## (unter der Totzone 0, darüber linear bis 1). Durch das Runden kann die Wiedergabe trotzdem leicht abweichen.
static func _strength_v1(action: String, raw: float) -> float:
	var dz := InputMap.action_get_deadzone(action) if InputMap.has_action(action) else 0.0
	if raw <= dz:
		return 0.0
	return clampf(inverse_lerp(dz, 1.0, raw), 0.0, 1.0)


func _check(p: Vector3) -> void:
	var ch: Array = clip.get("check", [])
	var i := tick / CHECK_EVERY
	if i >= ch.size() or int(ch[i][0]) != tick:
		return
	var d := p.distance_to(Vector3(ch[i][1], ch[i][2], ch[i][3]))
	_max_dev = maxf(_max_dev, d)
	if d > (WALK_TOL if game.walk.active else CHECK_TOL) and not _warned:
		_warned = true
		print("REPLAY ABWEICHUNG ab t=%.2f: %.3f m" % [float(tick) / Engine.physics_ticks_per_second, d])


## Ereignis-Taste (Start, R …) bei der Aufnahme: true = wirkt erst zu Beginn des nächsten Ticks (_exec), wie bei der Wiedergabe.
func on_event(event: InputEvent) -> bool:
	if record_path == "" or _feeding or _playing:
		return false
	for a: String in REC_EVENTS:
		if event.is_action_pressed(a):
			_queue.append(a)
			return true
	return false


## Echte Taste während der Wiedergabe (mit --record): selbst weiterfahren.
func on_input(event: InputEvent) -> void:
	if not _playing or record_path == "" or event is InputEventAction:
		return
	# Gamepad ist während der Wiedergabe abgemeldet (_strip_pad): jede Taste oder ein deutlicher Stick-Ausschlag übernimmt
	if (event is InputEventJoypadButton and event.is_pressed()) \
			or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > PAD_TAKEOVER):
		take_over("")
		return
	if not event.is_pressed() or event.is_echo():
		return
	var mine := ""
	for a: String in POLLED + EVENTS + REC_EVENTS:
		if event.is_action(a):
			mine = a
	if mine != "" or Weather.scenario_of_key(event) != "" or (game.walk.active and event is InputEventKey and event.physical_keycode == KEY_SHIFT):
		take_over(mine)


func take_over(keep: String) -> void:
	_playing = false
	_ff = false
	_reseed_from = minf(_reseed_from, tick)
	_release_all(keep)
	_restore_pad()
	_set_speed()
	print("REPLAY übernommen bei t=%.2f – jetzt selbst fahren" % (float(tick) / Engine.physics_ticks_per_second))


func _release_all(keep: String) -> void:
	for a: String in _held:
		if a != keep:
			Input.action_release(a)
	_held.clear()
	game.walk.run_held = false


func save() -> void:
	if record_path == "" or not _rec.has("version"):
		return
	_rec["ticks"] = tick
	_rec["reseed"] = 0 if _reseed_from == INF else int(_reseed_from)
	var p := path_of(record_path)
	DirAccess.make_dir_recursive_absolute(p.get_base_dir())
	var f := FileAccess.open(p, FileAccess.WRITE)
	if f == null:
		push_error("REPLAY: kann nicht speichern: " + p)
		return
	f.store_string(JSON.stringify(_rec))
	print("REPLAY gespeichert: %s (%.1f s, %d Eingaben, Echtzeit %.1f s)" % [p, float(tick) / Engine.physics_ticks_per_second, (_rec["input"] as Array).size(), (Time.get_ticks_msec() - _t0) / 1000.0])
	record_path = ""


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		save()


func _exit_tree() -> void:
	save()
