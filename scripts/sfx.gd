class_name Sfx
extends Node
## Soundeffekte (bis auf den Jubel beim Start synthetisiert):
##  * Jubel bei Punkten – ruft nur der Steuermann der eigenen Anlage, räumlich
##    vom Startsteg aus zu hören. Aufnahmen aus assets/sounds/positiv/*.wav (einfach weitere
##    WAVs dazulegen); fehlt der Ordner, gibt es synthetische "Yeah!"/"Wooo!"-Rufe
##  * Ruf beim Sturz (enttäuscht) – ebenfalls vom eigenen Steuermann, Aufnahmen aus
##    assets/sounds/negativ/*.wav
##  * Whoosh beim Absprung, großer Platscher beim Sturz (synthetisch)
##  * Landung auf dem Wasser und Brett trifft Feature: Aufnahmen aus assets/sounds/landing
##    und assets/sounds/feature_hit (lauter je nach Wucht)
##  * Wasserrauschen abhängig vom Tempo
##  * Rutschen auf Features: Schleifen je Oberfläche aus assets/sounds/slide (_slide_sound)
##  * Vögel im Wald
## Taste M schaltet den Ton stumm.

const RATE := 22050
const CHEER_MIN := 1000     # ab so vielen Punkten (ein Trick, mit Kombination) jubelt der Startblock
const CHEER_BIG := 2000     # ab hier der große Jubel (nur ohne Aufnahmen)
const CHEER_PAUSE := 3.0    # Sekunden Ruhe nach einem Ruf
const CHEER_DIR := "res://assets/sounds/positiv"
const NEG_DIR := "res://assets/sounds/negativ"          # Ruf des Steuermanns beim Sturz (Aufnahmen)
const NEG_DELAY := 0.4      # s nach dem Sturz, dann ruft der Steuermann
const HIT_DIR := "res://assets/sounds/feature_hit"      # Brett trifft ein Feature (Aufnahmen)
const LANDING_DIR := "res://assets/sounds/landing"      # Brett landet auf dem Wasser (Aufnahmen)
const SLIDE_DIR := "res://assets/sounds/slide"         # Rutschen auf Features (tools/sounds/build_slide.js)
const COUNT_DIR := "res://assets/sounds/countdown"     # Countdown-Ansage (englisch): three, two, one, go
const TIMEOUT_SOUND := "res://assets/sounds/timeout/timeout.wav"   # Competition: Zeit um (Aufnahme)

var rider: Rider
var people: Array[Dictionary] = []   # aus Beach: Leute im Startblock
var _last_cheer := -100.0
var _last_miss := -100.0
const MISS_PAUSE := 8.0
static var _loop_rng := RandomNumberGenerator.new()
var _rng := RandomNumberGenerator.new()   # eigener Zufall: Töne verschieben den Zufall des Spiels nicht (Replay)
var operator: Node3D                 # Steuermann der eigenen Anlage (ruft den Jubel)
var haptics := false                 # Handy: bei Aufprall/Sturz kurz vibrieren (nur Touch-Geräte)
var haptics_off := Callable()        # main.gd: Startseite offen (dort fährt der Autopilot)? Dann nicht vibrieren

var _yeah: Array[AudioStreamWAV] = []
var _cheers: Array[AudioStream] = []     # aufgenommene Jubelrufe
var _negs: Array[AudioStream] = []       # aufgenommene Rufe beim Sturz
var _hits: Array[AudioStream] = []
var _landings: Array[AudioStream] = []
var _impact: AudioStreamPlayer
var _body: AudioStreamPlayer       # Sturz: Körper klatscht ins Wasser
var _prev_sliding := false
var _woo: AudioStreamWAV
var _whoosh: AudioStreamWAV
var _splash: AudioStreamWAV
var _thud: AudioStreamWAV
var _sand: AudioStreamWAV            # prasselnder Sand, erst beim ersten Einschlag am Strand gebaut
var _crash: AudioStreamWAV
var _chirps: Array[AudioStreamWAV] = []

var _voices: Array[AudioStreamPlayer3D] = []
var _fx: AudioStreamPlayer
var _water: AudioStreamPlayer
var _slides: Dictionary[String, AudioStreamPlayer] = {}   # box, rail, pipe (Oberfläche) und quer (Kante schabt im Boardslide)
var _slide_kick := 0.0               # Aufsetzen: kurz lauter, klingt ab
var _slide_t := 0.0                  # Zeit auf dem Feature (für die Schwankung)
var _since_hit := 1.0                # s seit dem letzten Aufschlag auf einem Feature
var _bird: AudioStreamPlayer3D

var _prev_mode := Rider.Mode.WATER
var _prev_vy := 0.0
var _bird_t := 3.0
var _muted := false
var _gen := 0                        # zählt Neustarts: verspätete Rufe vom letzten Versuch verwerfen


## Lautstärke-Kanäle (Einstellungen): Effekte, Jubel, Flugzeuge, Musik – alle laufen in den Master.
const BUS_FX := "Effekte"
const BUS_CHEER := "Jubel"
const BUS_PLANES := "Flugzeuge"
const BUS_MUSIC := "Musik"


## Die Kanäle stehen in default_bus_layout.tres. Im Browser dürfen sie nicht zur Laufzeit
## angelegt werden (Web-Audio spielt Kanäle, die erst später dazukommen, nicht ab – Ton weg).
static func setup_buses() -> void:
	if OS.has_feature("web"):
		return
	for n: String in [BUS_FX, BUS_CHEER, BUS_PLANES, BUS_MUSIC]:
		if AudioServer.get_bus_index(n) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, n)
			AudioServer.set_bus_send(i, "Master")


## Lautstärke eines Kanals (0..1).
static func set_volume(bus: String, v: float) -> void:
	setup_buses()
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		return
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
	AudioServer.set_bus_mute(i, v <= 0.001)


func _ready() -> void:
	setup_buses()
	_yeah = [_make_voice("yeah", 1.0), _make_voice("yeah", 1.12), _make_voice("yeah", 0.9)]
	_woo = _make_voice("woo", 1.05)
	_cheers = _load_dir(CHEER_DIR)
	_negs = _load_dir(NEG_DIR)
	_hits = _load_dir(HIT_DIR)
	_landings = _load_dir(LANDING_DIR)
	_whoosh = _make_whoosh()
	_splash = _make_splash(0.55, 0.5)
	_crash = _make_splash(1.4, 1.0)
	_thud = _make_thud()
	for i in 4:
		_chirps.append(_make_chirp(i))

	set_people(people)
	_fx = _player(-4.0)
	_impact = _player(-2.0)
	_body = _player(-4.0)
	_water = _player(-80.0)
	_water.stream = _make_water_loop()
	for n: String in ["box", "rail", "pipe", "quer"]:
		var loop := load(SLIDE_DIR.path_join(n + ".ogg")) as AudioStreamOggVorbis
		loop.loop = true
		_slides[n] = _player(-80.0)
		_slides[n].stream = loop           # Schleifen startet _keep_loop, sobald sie zu hören sind
	_bird = AudioStreamPlayer3D.new()
	_bird.bus = BUS_FX
	_bird.unit_size = 30.0
	_bird.volume_db = -14.0
	add_child(_bird)

	rider.trick_landed.connect(_on_trick)
	rider.restarted.connect(stop_all)
	# Platschen erst, wenn der Körper wirklich ins Wasser klatscht (Ragdoll), je nach Wucht;
	# am Feature ein dumpfer Schlag
	rider.body_splashed.connect(func(k: float) -> void:
		_body.volume_db = lerpf(-18.0, -1.0, k)
		_play(_body, _crash if k > 0.3 else _splash, _rng.randf_range(0.92, 1.08) * lerpf(1.25, 0.95, k))
		_buzz(int(lerpf(40.0, 250.0, k))))
	rider.body_hit.connect(func(k: float) -> void:
		_hit(_hits, _thud, k))
	# gegen ein Feature gefahren und abgefangen: Brett stößt gegen hartes Plastik
	rider.wall_bumped.connect(func(k: float) -> void:
		_hit(_hits, _thud, 0.4 + 0.6 * k))
	rider.crashed.connect(func(_r: String) -> void:
		var gen := _gen
		get_tree().create_timer(NEG_DELAY, false).timeout.connect(func() -> void:
			if gen == _gen:
				_on_crash_call()))
	# "Ups" über Boje/Steg: kurzes, helles Plopp
	rider.bumped.connect(func() -> void:
		_play(_fx, _thud, _rng.randf_range(1.6, 1.9))
		_buzz(20))


## Neustart (zurück zum Steg, neuer Versuch, Spielstart): laufende Effekte und Rufe sofort stoppen,
## Wasser- und Rutschgeräusch stumm – sonst läuft der letzte Sound (z. B. in der Pause bis GO) weiter.
func stop_all() -> void:
	_gen += 1
	_fx.stop()
	_impact.stop()
	_body.stop()
	for v in _voices:
		v.stop()
	if _timeout_player:
		_timeout_player.stop()             # Signal „Zeit um“ der letzten Runde
	if _count_player:
		_count_player.stop()               # Countdown eines abgebrochenen Starts
	for p in get_tree().get_nodes_in_group("sfx_oneshot"):
		p.queue_free()                     # Platscher (splash_at) der letzten Runde
	Music.duck_until = 0.0
	_slide_kick = 0.0
	var loops: Array[AudioStreamPlayer] = _slides.values()
	loops.append(_water)
	for p in loops:
		p.volume_db = -80.0
		p.stop()
		p.set_meta("loop_on", false)
	_last_cheer = -100.0                   # der Ruf davor ist abgebrochen: im neuen Versuch darf wieder gejubelt werden
	_prev_mode = Rider.Mode.WATER
	_prev_vy = 0.0
	_prev_sliding = false


## Leute im Startblock des Spieler-Terminals: pro Person eine Stimme
## (laut gerufen, trägt weit übers Wasser). Beim Terminalwechsel neu gesetzt.
func set_people(list: Array[Dictionary]) -> void:
	for v in _voices:
		v.queue_free()
	_voices.clear()
	people = list
	for person: Dictionary in people:
		var v := AudioStreamPlayer3D.new()
		v.bus = BUS_CHEER
		v.unit_size = 45.0
		v.volume_db = 4.0
		v.max_db = 6.0
		add_child(v)
		v.global_position = person["pos"]
		_voices.append(v)


## Alle WAV-Aufnahmen eines Ordners (weitere Dateien einfach dazulegen).
func _load_dir(dir: String) -> Array[AudioStream]:
	var out: Array[AudioStream] = []
	for f in ResourceLoader.list_directory(dir):
		if f.get_extension().to_lower() == "wav":
			var a := load(dir.path_join(f)) as AudioStream
			if a:
				out.append(a)
	return out


## Aufprall: Aufnahme mit leicht variierter Tonhöhe, Lautstärke nach Wucht (0..1).
func _hit(pool: Array[AudioStream], fallback: AudioStream, strength: float) -> void:
	_impact.stream = _pick(pool) if not pool.is_empty() else fallback
	_impact.pitch_scale = _rng.randf_range(0.9, 1.1)
	_impact.volume_db = lerpf(-14.0, -1.0, clampf(strength, 0.0, 1.0))
	_impact.play()
	_buzz(int(lerpf(15.0, 70.0, clampf(strength, 0.0, 1.0))))


## Handy vibrieren lassen (Browser: navigator.vibrate – geht auf Android, nicht auf dem iPhone).
func _buzz(ms: int) -> void:
	if haptics and not (haptics_off.is_valid() and haptics_off.call()):
		Input.vibrate_handheld(ms)


## Countdown-Ansage ("3", "2", "1", "GO") – spielt auch, während das Spiel steht (Spielmodi).
var _count_player: AudioStreamPlayer
const COUNT_WORDS := {"3": "three", "2": "two", "1": "one", "GO": "go"}

func say_count(text: String) -> void:
	if not COUNT_WORDS.has(text):
		return
	if _count_player == null:
		_count_player = _player(0.0)
		_count_player.process_mode = Node.PROCESS_MODE_ALWAYS
	var a := load(COUNT_DIR.path_join(COUNT_WORDS[text] + ".wav")) as AudioStream
	if a:
		_count_player.stream = a
		_count_player.play()
		Music.duck(a.get_length() + 0.3)


## Competition: Zeit um – Signal vom Start der eigenen Anlage (beim Operator, über den See hörbar; eigener Player,
## läuft auch nach Neustart/Pause weiter).
var _timeout_player: AudioStreamPlayer3D

func time_up() -> void:
	if _timeout_player == null:
		_timeout_player = AudioStreamPlayer3D.new()
		_timeout_player.bus = BUS_FX
		_timeout_player.volume_db = linear_to_db(0.7) + 6.0   # 30 % leiser als die Aufnahme, dazu Ausgleich für die Entfernung
		_timeout_player.max_db = 6.0
		_timeout_player.unit_size = 60.0                     # auch am Endmast (ca. 270 m) noch gut zu hören
		_timeout_player.process_mode = Node.PROCESS_MODE_ALWAYS
		_timeout_player.stream = load(TIMEOUT_SOUND) as AudioStream
		add_child(_timeout_player)
	if _timeout_player.stream:
		var at := operator.global_position if operator else rider.global_position
		_timeout_player.global_position = at + Vector3.UP * 1.6
		_timeout_player.play()
		Music.duck(_timeout_player.stream.get_length() + 0.3)


## Donner: Knall + Druckwelle + Grollen, gemischt mit tools/sounds/build_donner.py
const THUNDER_DIR := "res://assets/sounds/donner/"
const THUNDER_FAR := ["fern_2.ogg", "fern_3.ogg"]
var _last_near := 0


func _player(db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = BUS_FX
	p.volume_db = db
	add_child(p)
	return p


## Donner nach einem Blitz: kommt mit Schallgeschwindigkeit, nah mit scharfem Knall und Druckwelle, fern nur Grollen.
## db: leiser, wenn ein eigener Knall dazukommt (Mast), sonst übersteuert es.
func thunder(dist: float, db := 0.0) -> void:
	var p := _player(lerpf(5.0, -12.0, clampf(dist / 600.0, 0.0, 1.0)) + db)
	if dist < 80.0:
		_last_near = (_last_near + _rng.randi_range(1, 3)) % 4      # nie zweimal derselbe hintereinander
		p.stream = load(THUNDER_DIR + "nah_%d.ogg" % (_last_near + 1)) as AudioStream
	elif dist < 250.0:
		p.stream = load(THUNDER_DIR + "fern_1.ogg") as AudioStream
	else:
		p.stream = load(THUNDER_DIR + _pick(THUNDER_FAR)) as AudioStream
	p.pitch_scale = _rng.randf_range(0.92, 1.06)
	p.finished.connect(p.queue_free)
	get_tree().create_timer(maxf(dist / 343.0, 0.01), false).timeout.connect(p.play)
	if dist < 80.0:
		Music.duck(1.2)                                   # nur beim Knall: es kracht andauernd, sonst bliebe die Musik leise


# ---------------------------------------------------------------- Szenario „Lava“ (LavaFx)

var _lava := false                  # keine Vögel, dafür Feuer
var _fire: AudioStreamPlayer
var _sizzle: AudioStreamWAV


## Feuer rundherum: tiefes Grollen und Knistern als Schleife.
func set_lava(on: bool) -> void:
	_lava = on
	if on and _fire == null:
		_fire = _player(-15.0)
		_fire.stream = _make_fire()
		_sizzle = _make_sizzle()
	if _fire:
		if on and not _fire.get_meta("loop_on", false):
			_fire.play(loop_start(_fire.stream.get_length()))
		elif not on:
			_fire.stop()
		_fire.set_meta("loop_on", on)


## Der Fahrer klatscht in die Lava: es zischt, je nach Wucht.
func sizzle(k: float) -> void:
	if _sizzle == null:
		return
	var p := _player(lerpf(-14.0, -3.0, clampf(k, 0.0, 1.0)))
	p.stream = _sizzle
	p.pitch_scale = _rng.randf_range(0.85, 1.1)
	p.finished.connect(p.queue_free)
	p.play()


## Der Vulkan bricht wieder aus: fernes, dumpfes Grollen.
func eruption() -> void:
	var p := _player(-9.0)
	p.stream = load(THUNDER_DIR + THUNDER_FAR.pick_random()) as AudioStream
	p.pitch_scale = _rng.randf_range(0.5, 0.65)
	p.finished.connect(p.queue_free)
	p.play()


# ---------------------------------------------------------------- Nikolaus-Session: Treibeis (EisFx)

var _eis := false
var _crunch: AudioStreamPlayer
var _cracks: Array[AudioStreamWAV] = []
var _sings: Array[AudioStreamWAV] = []


func set_eis(on: bool) -> void:
	_eis = on
	if on and _crunch == null:
		_crunch = _player(-80.0)
		_crunch.stream = _make_crunch()
		for i in 5:
			_cracks.append(_make_crack(80 + i))
		for i in 2:
			_sings.append(_make_ice_sing(90 + i))
	if _crunch and not on:
		_crunch.volume_db = -80.0
		_keep_loop(_crunch, 0.0)


## Eine Scholle bricht (k = Wucht 0..1).
func ice_crack(k: float) -> void:
	if _cracks.is_empty():
		return
	var p := _player(lerpf(-17.0, -4.0, clampf(k, 0.0, 1.0)) + linear_to_db(maxf(EisFx.SOUND, 0.001)))
	p.stream = _cracks.pick_random()
	p.pitch_scale = _rng.randf_range(0.8, 1.25) * lerpf(1.1, 0.8, k)
	p.finished.connect(p.queue_free)
	p.play()


## Das Eis singt: fernes, fallendes Zirpen, wenn sich die Decke irgendwo auf dem See spannt.
func ice_sing() -> void:
	if _sings.is_empty():
		return
	var p := _player(-21.0 + linear_to_db(maxf(EisFx.SOUND, 0.001)))
	p.stream = _sings.pick_random()
	p.pitch_scale = _rng.randf_range(0.7, 1.15)
	p.finished.connect(p.queue_free)
	p.play()


## Brett bricht durchs Eis: dichte Folge kurzer Knackser über leisem Mahlen, nahtlose Schleife.
func _make_crunch() -> AudioStreamWAV:
	var n := RATE * 5
	var s := _lowpass(_noise(n, 77), 0.25)
	for i in n:
		s[i] *= 0.12
	var rng := RandomNumberGenerator.new()
	rng.seed = 78
	for k in 420:
		var at := rng.randi() % n
		var amp := 0.12 + 0.9 * pow(rng.randf(), 4.0)
		var len := int(rng.randf_range(0.006, 0.035) * RATE)
		var f := rng.randf_range(700.0, 3800.0) / RATE
		for i in len:
			var x := float(i) / len
			s[(at + i) % n] += amp * exp(-x * 6.0) * (sin(TAU * f * i) * 0.55 + rng.randf_range(-1.0, 1.0) * 0.45)
	return _to_wav(_normalize(s, 0.7), true)


## Ein Knacken: harter Anriss, danach zwei, drei Nachbrüche und ein dumpfer Schlag der Platte.
func _make_crack(seed_value: int) -> AudioStreamWAV:
	var n := int(0.55 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var at := 0.0
	var amp := 1.0
	for k in rng.randi_range(3, 6):
		var i0 := int(at * RATE)
		var f := rng.randf_range(900.0, 2600.0) / RATE
		var low := rng.randf_range(110.0, 210.0) / RATE
		for i in range(i0, n):
			var x := float(i - i0) / RATE
			s[i] += amp * (exp(-x * 190.0) * rng.randf_range(-1.0, 1.0) + 0.5 * exp(-x * 75.0) * sin(TAU * f * (i - i0)) + 0.45 * exp(-x * 24.0) * sin(TAU * low * (i - i0)))
		at += rng.randf_range(0.018, 0.09)
		amp *= rng.randf_range(0.4, 0.8)
	for i in range(n - 400, n):
		s[i] *= float(n - i) / 400.0
	return _to_wav(_normalize(s, 0.85))


func _make_ice_sing(seed_value: int) -> AudioStreamWAV:
	var n := int(1.3 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var hoch := rng.randf_range(1500.0, 2300.0)
	for echo in 3:
		var i0 := int(echo * 0.16 * RATE)
		var ph := 0.0
		for i in range(i0, n):
			var x := float(i - i0) / RATE
			ph += TAU * (140.0 + hoch * exp(-x * 13.0)) / RATE      # hohe Töne laufen im Eis schneller: der Knall kommt als fallendes Zirpen an
			s[i] += sin(ph) * exp(-x * 5.0) * smoothstep(0.0, 0.01, x) * pow(0.45, echo)
	for i in range(n - 800, n):
		s[i] *= float(n - i) / 800.0
	return _to_wav(_normalize(s, 0.6))


# ---------------------------------------------------------------- Schoko-See (SchokoFx)

var _blubbs: Array[AudioStreamWAV] = []
var _blubb_zufall := RandomNumberGenerator.new()      # eigener: der gemeinsame steuert auch den NPC-Fahrer


func set_schoko(on: bool) -> void:
	if on and _blubbs.is_empty():
		for i in 5:
			_blubbs.append(_make_blubb(120 + i))


## Dicke Schokolade blubbert (k = Wucht 0..1).
func blubb(k: float) -> void:
	if _blubbs.is_empty():
		return
	var p := _player(lerpf(-19.0, -5.0, clampf(k, 0.0, 1.0)) + linear_to_db(maxf(SchokoFx.SOUND, 0.001)))
	p.stream = _blubbs[_blubb_zufall.randi() % _blubbs.size()]
	p.pitch_scale = _blubb_zufall.randf_range(0.85, 1.25) * lerpf(1.15, 0.7, k)
	p.finished.connect(p.queue_free)
	p.play()


## Zwei bis vier Blasen: jeder Ton steigt schnell an (die Blase wird kleiner) und reißt weich ab.
func _make_blubb(seed_value: int) -> AudioStreamWAV:
	var n := int(0.7 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var at := 0.0
	for k in rng.randi_range(2, 4):
		var i0 := int(at * RATE)
		var f := rng.randf_range(95.0, 210.0)
		var dauer := rng.randf_range(0.09, 0.2)
		var ph := 0.0
		for i in range(i0, mini(n, i0 + int(dauer * RATE))):
			var x := float(i - i0) / RATE / dauer
			ph += TAU * f * (1.0 + 1.6 * x * x) / RATE
			s[i] += (sin(ph) + 0.25 * sin(2.0 * ph)) * smoothstep(0.0, 0.12, x) * smoothstep(1.0, 0.7, x) * (1.0 - 0.18 * k)
		at += dauer * rng.randf_range(0.7, 1.4)
	return _to_wav(_normalize(s, 0.8))


# ---------------------------------------------------------------- Weltraum (WeltraumFx)

var _weltall := false
var _teppich: AudioStreamPlayer
var _funk: Array[AudioStreamWAV] = []
var _klang: AudioStreamWAV
var _all_zufall := RandomNumberGenerator.new()


## Leiser Klangteppich als Schleife, keine Vögel.
func set_weltall(on: bool) -> void:
	_weltall = on
	if on and _teppich == null:
		_teppich = _player(-60.0)
		_teppich.stream = _make_teppich()
		_klang = _make_sternenklang()
		for i in 3:
			_funk.append(_make_funk(300 + i))
	if _teppich:
		if on and not _teppich.get_meta("loop_on", false):
			_teppich.volume_db = -21.0 + linear_to_db(maxf(WeltraumFx.SOUND, 0.001))
			_teppich.play(loop_start(_teppich.stream.get_length()))
		elif not on:
			_teppich.stop()
		_teppich.set_meta("loop_on", on)


## Funkspruch aus der Ferne: Piep, Rauschen, unverständliches Gemurmel, Piep.
func funk() -> void:
	_all_klang(_funk[_all_zufall.randi() % _funk.size()], -23.0, 1.0)


## Der Fahrer fällt in den Sternenstaub: es klingelt.
func sternenklang(k: float) -> void:
	_all_klang(_klang, lerpf(-16.0, -7.0, clampf(k, 0.0, 1.0)), _all_zufall.randf_range(0.9, 1.15))


func _all_klang(was: AudioStreamWAV, db: float, hoehe: float) -> void:
	if was == null:
		return
	var p := _player(db + linear_to_db(maxf(WeltraumFx.SOUND, 0.001)))
	p.stream = was
	p.pitch_scale = hoehe
	p.finished.connect(p.queue_free)
	p.play()


## Weiter, ruhiger Akkord, der langsam atmet. Alle Töne haben ganze Schwingungen je Schleife, sie ist darum nahtlos; gerechnet
## wird nur jeder vierte Wert, die Töne sind tief genug.
func _make_teppich() -> AudioStreamWAV:
	const LANG := 12
	const GROB := 4
	var m := LANG * RATE / GROB
	var grob := PackedFloat32Array()
	grob.resize(m + 1)
	for ton: Array in [[55.0, 1.0, 1], [82.5, 0.6, 2], [110.0, 0.45, 3], [123.5, 0.3, 2], [165.0, 0.28, 4], [247.0, 0.14, 3]]:
		var zyklen := roundf(float(ton[0]) * LANG)
		var w := TAU * zyklen / m
		var w2 := TAU * (zyklen + float(ton[2])) / m          # leicht verstimmt: schwebt
		var laut: float = ton[1]
		for i in m + 1:
			grob[i] += laut * (sin(w * i) + sin(w2 * i + 1.0))
	var s := PackedFloat32Array()
	s.resize(m * GROB)
	for i in m:
		for k in GROB:
			s[i * GROB + k] = lerpf(grob[i], grob[i + 1], float(k) / GROB)
	return _to_wav(_normalize(s, 0.7), true)


func _make_funk(seed_value: int) -> AudioStreamWAV:
	var n := int(2.6 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for p: Vector2 in [Vector2(0.0, 2525.0), Vector2(2.3, 2475.0)]:
		var i0 := int(p.x * RATE)
		var lang := int(0.22 * RATE)
		for i in lang:
			s[i0 + i] += 0.45 * sin(TAU * p.y * i / RATE) * minf(minf(i, lang - i) / 200.0, 1.0)
	var rausch := _noise(n, seed_value)
	var tief := _lowpass(rausch, 0.25)
	var ph := 0.0
	var silbe := 0.0
	var ziel := 0.0
	var f := 130.0
	var formant := 700.0
	for i in range(int(0.3 * RATE), int(2.2 * RATE)):
		if i % (RATE / 7) == 0:                       # Silben
			ziel = 0.0 if rng.randf() < 0.25 else rng.randf_range(0.5, 1.0)
			f = rng.randf_range(105.0, 165.0)
			formant = rng.randf_range(450.0, 1500.0)
		silbe = lerpf(silbe, ziel, 0.0012)
		ph = fmod(ph + f / RATE, 1.0)
		var stimme := exp(-ph * 7.0) * sin(TAU * formant * ph / f)
		s[i] += silbe * stimme * 0.9 + (rausch[i] - tief[i]) * 0.16
	return _to_wav(_normalize(s, 0.7))


func _make_sternenklang() -> AudioStreamWAV:
	var n := int(1.8 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var at := 0.0
	for f: float in [1760.0, 2217.0, 2637.0, 3322.0, 3520.0, 4435.0]:
		var i0 := int(at * RATE)
		for i in range(i0, n):
			var x := float(i - i0) / RATE
			s[i] += exp(-x * 5.0) * sin(TAU * f * x) * minf(x * 300.0, 1.0) + 0.3 * exp(-x * 9.0) * sin(TAU * f * 2.76 * x)
		at += 0.07
	for i in range(n - 1500, n):
		s[i] *= float(n - i) / 1500.0
	return _to_wav(_normalize(s, 0.6))


## Toilette hebt ab (BeachDream): Grollen schwillt 3,3 s an, steht und verklingt.
func make_lift_off() -> AudioStreamWAV:
	var n := int(6.6 * RATE)
	var raw := _noise(n, 911)
	var low := _lowpass(_lowpass(raw, 0.03), 0.06)
	var mid := _lowpass(raw, 0.3)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var x := float(i) / RATE
		var k := smoothstep(0.0, 3.3, x)
		s[i] = (low[i] * 3.2 * (1.0 + 0.35 * sin(TAU * 11.0 * x)) * k + (mid[i] - low[i]) * 0.4 * k * k) * (1.0 - smoothstep(4.2, 6.5, x))
	return _to_wav(_normalize(s, 0.9))


## Ufo: auf und ab singender Ton (ganze Schwingungen je Schleife).
func make_ufo_loop() -> AudioStreamWAV:
	var n := RATE * 3
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var x := float(i) / RATE
		var w := TAU * 220.0 * x + 14.0 * sin(TAU * 3.0 * x)
		s[i] = sin(w) * 0.6 + sin(w * 1.5) * 0.25 + sin(TAU * 73.0 * x) * 0.5 * (0.7 + 0.3 * sin(TAU * 6.0 * x))
	return _to_wav(_normalize(s, 0.5), true)


func _make_fire() -> AudioStreamWAV:
	var n := int(7.0 * RATE)
	var fade := int(0.5 * RATE)
	var s := _noise(n + fade, 61)
	var rng := RandomNumberGenerator.new()
	rng.seed = 67
	var low := 0.0
	var tief := 0.0
	var pop := 0.0
	for i in s.size():
		var x := s[i]
		low += (x - low) * 0.05
		tief += (low - tief) * 0.02
		if rng.randf() < 0.0006:
			pop = rng.randf_range(0.2, 1.0)
		pop *= 0.985
		s[i] = tief * 9.0 * (1.0 + 0.4 * sin(TAU * 3.0 * i / float(n))) + low * 0.5 + x * pop * 0.35
	for i in fade:                   # Ende in den Anfang überblenden, sonst knackt die Schleife
		s[i] = lerpf(s[n + i], s[i], float(i) / fade)
	s.resize(n)
	return _to_wav(_normalize(s, 0.6), true)


func _make_sizzle() -> AudioStreamWAV:
	var n := int(1.9 * RATE)
	var s := _noise(n, 71)
	var low := 0.0
	var flut := _lowpass(_noise(n, 73), 0.01)
	for i in n:
		var x := float(i) / n
		low += (s[i] - low) * 0.35
		s[i] = (s[i] - low) * smoothstep(0.0, 0.03, x) * exp(-x * 3.2) * (1.0 - x) * (0.8 + 6.0 * absf(flut[i]))
	return _to_wav(_normalize(s, 0.55))


## Hochgeschleuderter Sand prasselt nach dem Donner wieder herunter (Blitz am Strand).
func sand_rain(dist: float) -> void:
	if dist > 40.0:
		return
	if _sand == null:
		_sand = _make_sand_rain()
	var p := _player(lerpf(-5.0, -24.0, dist / 40.0))
	p.stream = _sand
	p.pitch_scale = _rng.randf_range(0.9, 1.1)
	p.finished.connect(p.queue_free)
	get_tree().create_timer(0.55, false).timeout.connect(p.play)


## Blitz knapp daneben: die eigene Figur schreit auf (kurz nach dem Knall), höchstens alle MISS_PAUSE s.
func near_miss() -> void:
	var now := TestRun.clock()
	if now - _last_miss < MISS_PAUSE:
		return
	_last_miss = now
	var p := _player(3.0)
	p.bus = BUS_CHEER
	p.stream = load(NEG_DIR + "/sturz_2.wav") as AudioStream
	p.add_to_group("sfx_oneshot")          # beim Neustart weg (stop_all)
	p.pitch_scale = _rng.randf_range(0.97, 1.04)
	p.finished.connect(p.queue_free)
	get_tree().create_timer(0.45, false).timeout.connect(p.play)
	print("FAST GETROFFEN")


## Kurzes Platschen an einer Stelle im See (z. B. Hecht taucht auf/ab).
func splash_at(pos: Vector3, pitch := 1.4, db := 0.0) -> void:
	var p := AudioStreamPlayer3D.new()
	p.volume_db = db
	p.bus = BUS_FX
	p.stream = _splash
	p.pitch_scale = pitch * _rng.randf_range(0.9, 1.1)
	p.unit_size = 8.0
	p.add_to_group("sfx_oneshot")
	add_child(p)
	p.global_position = pos
	p.play()
	p.finished.connect(p.queue_free)


## Kurzer dumpfer Stoß zu Fuß am Strand (Fäuste beim Fistbump, Landung nach dem Springen), leise.
func tap(pitch: float, db: float, ms := 0) -> void:
	var p := _player(db)
	p.stream = _thud
	p.pitch_scale = pitch * _rng.randf_range(0.95, 1.05)
	p.finished.connect(p.queue_free)
	p.play()
	if ms > 0:
		_buzz(ms)


func _play(p: AudioStreamPlayer, stream: AudioStream, pitch: float) -> void:
	p.stream = stream
	p.pitch_scale = pitch
	p.play()


## Dauerschleife (Wasser, Rutschen) nur laufen lassen, solange sie zu hören ist: bei Stille stoppen,
## beim Lauterwerden neu starten. Im Browser (Web-Audio, Sample-Wiedergabe) stirbt eine einmal
## gestartete Schleife sonst bei einer Unterbrechung (Sperrbildschirm, Benachrichtigung,
## App-Wechsel) und kam nie wieder – am Handy war mit der Zeit das Wasserrauschen weg.
## Eigener Zustand statt p.playing (meldet im Browser nicht zuverlässig – sonst Neustart in jedem
## Bild, klang wie ein Motor), Abstand zwischen Ein- und Ausschalten gegen Flattern.
func _keep_loop(p: AudioStreamPlayer, lin: float) -> void:
	var on: bool = p.get_meta("loop_on", false)
	if on and lin < LOOP_OFF:
		p.stop()
		p.set_meta("loop_on", false)
	elif not on and lin > LOOP_ON:
		p.play(loop_start(p.stream.get_length()))
		p.set_meta("loop_on", true)


## Startpunkt einer Schleife: am Desktop zufällig (mehrere gleiche Schleifen klingen nicht gleich),
## im Browser immer 0. Dort schleift Godot nicht selbst, sondern startet den Puffer bei jedem Ende
## neu ab diesem Startpunkt – mit Versatz wiederholte sich nur ein Bruchstück (Wasser stotterte).
static func loop_start(length: float) -> float:
	return 0.0 if OS.has_feature("web") else _loop_rng.randf() * length


const LOOP_OFF := 0.002   # linear: darunter wird eine Schleife gestoppt
const LOOP_ON := 0.006    # darüber wieder gestartet


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("mute"):
		_muted = not AudioServer.is_bus_mute(0)
		AudioServer.set_bus_mute(0, _muted)


# ---------------------------------------------------------------- Ereignisse

## Jubel: nur der Steuermann der eigenen Anlage ruft (Stimme folgt ihm, wenn er herumläuft).
func _on_trick(trick: String, points: int) -> void:
	# Jubel nur für richtig gute Aktionen (Wenden und kleine Tricks bleiben still)
	if _voices.is_empty() or points < CHEER_MIN:
		return
	# immer nur ein Ruf: nicht, solange einer läuft, und eine Weile danach auch nicht
	var now := TestRun.clock()
	if _voices[0].playing or now - _last_cheer < CHEER_PAUSE:
		return
	_last_cheer = now
	var big := points >= CHEER_BIG
	var v := _voices[0]
	if operator:
		v.global_position = operator.global_position + Vector3.UP * 1.6
	if not _cheers.is_empty():
		v.stream = _pick(_cheers)         # Aufnahme, Tonhöhe nur leicht variiert
		v.pitch_scale = _rng.randf_range(0.96, 1.04)
	else:
		v.stream = _woo if big else _pick(_yeah)
		v.pitch_scale = float(people[0]["pitch"]) * _rng.randf_range(0.96, 1.04)
	v.play()
	Music.duck(v.stream.get_length() / v.pitch_scale)


## Sturz: der Steuermann ruft enttäuscht (gleiche Regel wie beim Jubel: immer nur ein Ruf).
func _on_crash_call() -> void:
	if _voices.is_empty() or _negs.is_empty() or get_tree().paused:
		return
	var now := TestRun.clock()
	if _voices[0].playing or now - _last_cheer < CHEER_PAUSE:
		return
	_last_cheer = now
	var v := _voices[0]
	if operator:
		v.global_position = operator.global_position + Vector3.UP * 1.6
	v.stream = _pick(_negs)
	v.pitch_scale = _rng.randf_range(0.96, 1.04)
	v.play()
	Music.duck(v.stream.get_length() / v.pitch_scale)


func _process(delta: float) -> void:
	var mode := rider.mode
	var speed := rider.horizontal_speed()
	if mode == Rider.Mode.AIR and _prev_mode == Rider.Mode.WATER and rider.vel.y > 2.0:
		_play(_fx, _whoosh, _rng.randf_range(0.9, 1.15))
	if mode == Rider.Mode.WATER and _prev_mode == Rider.Mode.AIR and _prev_vy < -1.5:
		var wucht := clampf((-_prev_vy - 1.5) / 7.0, 0.0, 1.0)
		if rider.pos.y > 0.15:
			_hit(_hits, _thud, 0.5 + 0.5 * wucht)            # Landung auf einem Feature
			_since_hit = 0.0
			_slide_kick = 0.3 + 0.7 * wucht
		else:
			_hit(_landings, _splash, 0.35 + 0.65 * wucht)    # Landung auf dem Wasser
			if _eis:
				ice_crack(0.4 + 0.6 * wucht)
	_prev_mode = mode
	_prev_vy = rider.vel.y

	# Wasserrauschen nach Tempo, nur wenn das Brett im Wasser ist
	var on_water := mode == Rider.Mode.WATER and rider.pos.y < 0.2
	var target := clampf(speed / 9.0, 0.0, 1.0) * (1.0 if on_water else 0.0)
	var lin := lerpf(db_to_linear(_water.volume_db), target * 0.6, 1.0 - exp(-delta * 6.0))
	_water.volume_db = linear_to_db(maxf(lin, 0.0001))
	_water.pitch_scale = 0.8 + clampf(speed / 9.0, 0.0, 1.0) * 0.5
	_keep_loop(_water, lin)
	if _eis:
		var im_eis := 0.75 * clampf(speed / 8.0, 0.0, 1.0) * EisFx.SOUND if on_water else 0.0
		var laut := lerpf(db_to_linear(_crunch.volume_db), im_eis, 1.0 - exp(-delta * 8.0))
		_crunch.volume_db = linear_to_db(maxf(laut, 0.0001))
		_crunch.pitch_scale = 0.8 + clampf(speed / 9.0, 0.0, 1.0) * 0.35
		_keep_loop(_crunch, laut)

	# Aufrutschen auf Box/Rail/Pipe ohne Sprung: das Brett schlägt aufs Feature (nicht gleich nach der Landung noch einmal)
	var sliding := rider.is_sliding()
	_since_hit += delta
	if sliding and not _prev_sliding and _since_hit > 0.25:
		_hit(_hits, _thud, 0.35 + 0.4 * clampf(speed / 9.0, 0.0, 1.0))
		_since_hit = 0.0
		_slide_kick = maxf(_slide_kick, 0.4)
	_prev_sliding = sliding
	_slide_sound(delta, speed, sliding)

	# Vögel im Wald rundherum
	_bird_t -= delta
	if _bird_t <= 0.0 and not _lava and not _weltall:
		_bird_t = _rng.randf_range(2.5, 8.0)
		var cam := get_viewport().get_camera_3d()
		if cam:
			var ang := _rng.randf() * TAU
			_bird.global_position = cam.global_position + Vector3(cos(ang), 0.3, sin(ang)) * _rng.randf_range(25.0, 60.0)
			_bird.stream = _pick(_chirps)
			_bird.pitch_scale = _rng.randf_range(0.9, 1.2)
			_bird.play()


const SLIDE_VOL := 0.7       # Rutschen bei vollem Tempo (linear)
const SLIDE_FLAT := 0.55     # Auffahrt, Kicker, glatte Fläche: Brett liegt flach auf, leiser als auf dem Slider
const SLIDE_CROSS := 0.55    # Kante schabt quer (Boardslide), zusätzlich

## Rutschen auf einem Feature: je Oberfläche eine Schleife (weicher Wechsel, z. B. von der Box aufs Rail), im Boardslide schabt
## dazu die Kante. Tempo: vor allem lauter, kaum höher (der Körper des Features klingt immer gleich). Kleine Schwankung, damit
## man die Schleife nicht hört. Am Ende des Features sofort weg.
func _slide_sound(delta: float, speed: float, sliding: bool) -> void:
	var part := rider.feature_under()
	var surface := ""
	var vol := 0.0
	var cross := 0.0
	if part:
		surface = _slide_surface(part)
		var k := clampf(speed / 9.0, 0.0, 1.0)
		_slide_t += delta * (0.4 + k)
		var sway := 1.0 + 0.12 * sin(_slide_t * 5.1) * sin(_slide_t * 1.9 + 0.7) + 0.08 * sin(_slide_t * 12.7)
		vol = pow(k, 0.7) * smoothstep(0.2, 1.0, speed) * sway * (1.0 + 0.6 * _slide_kick) * (1.0 if sliding else SLIDE_FLAT)
		var way := Vector3(rider.vel.x, 0.0, rider.vel.z).normalized()
		cross = smoothstep(0.35, 0.95, 1.0 - absf(rider.forward().dot(way))) * vol if sliding else 0.0
	_slide_kick *= exp(-delta * 9.0)
	var press := absf(rider.press_shown()) if sliding else 0.0             # nur ein Brettende liegt auf: etwas höher, mehr Kante
	var pitch := 0.9 + 0.2 * clampf(speed / 9.0, 0.0, 1.0) + 0.07 * press + 0.02 * sin(_slide_t * 2.3)
	for n: String in _slides:
		var p := _slides[n]
		var target := cross * SLIDE_CROSS * (1.0 + 0.3 * press) if n == "quer" else (vol * SLIDE_VOL * (1.0 - 0.25 * press) if n == surface else 0.0)
		var now := db_to_linear(p.volume_db)
		var lin := lerpf(now, target, 1.0 - exp(-delta * (25.0 if target > now or part == null else 12.0)))
		p.volume_db = linear_to_db(maxf(lin, 0.0001))
		p.pitch_scale = pitch
		_keep_loop(p, lin)


## Welche Schleife zu einem Feature passt.
func _slide_surface(part: FeaturePart) -> String:
	if part.type == "pipe" or part.type == "ball":
		return "pipe"
	if part.type == "rail" or part.top_rail > 0.0 or (part.type == "transition" and not part.is_slick_at(rider.pos)):
		return "rail"
	return "box"


# ---------------------------------------------------------------- Synthese

func _to_wav(s: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	for i in s.size():
		data.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = s.size()
	return w


func _normalize(s: PackedFloat32Array, peak := 0.9) -> PackedFloat32Array:
	var m := 0.0001
	for v in s:
		m = maxf(m, absf(v))
	for i in s.size():
		s[i] *= peak / m
	return s


## Stimme per Formant-Synthese: Grundton + Obertöne, gewichtet mit Resonanzen des Vokaltrakts.
## "yeah" gleitet von /j/ über /e/ nach /a/, "woo" ist ein /u/ mit hochgezogener Tonhöhe.
func _make_voice(word: String, pitch: float) -> AudioStreamWAV:
	var dur := 0.62 if word == "yeah" else 0.75
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(pitch * 1000.0)
	for i in n:
		var t := float(i) / RATE
		var x := t / dur
		var f0: float
		var f1: float
		var f2: float
		var f3: float
		if word == "yeah":
			f0 = (175.0 + 70.0 * sin(clampf(x * 1.6, 0.0, 1.0) * PI * 0.8) - 25.0 * x) * pitch
			var a := smoothstep(0.08, 0.3, x)
			var b := smoothstep(0.3, 0.6, x)
			f1 = lerpf(lerpf(280.0, 560.0, a), 760.0, b)
			f2 = lerpf(lerpf(2250.0, 1850.0, a), 1250.0, b)
			f3 = 2650.0
		else:
			f0 = (200.0 + 140.0 * smoothstep(0.0, 0.5, x) - 40.0 * smoothstep(0.6, 1.0, x)) * pitch
			f1 = 320.0
			f2 = lerpf(900.0, 800.0, x)
			f3 = 2300.0
		f0 *= 1.0 + 0.02 * sin(t * 2.0 * PI * 5.5)   # Vibrato
		phase += f0 / RATE
		var sample := 0.0
		var k := 1
		while k * f0 < 4500.0:
			var hf := k * f0
			var amp := exp(-pow(hf - f1, 2.0) / (2.0 * 90.0 * 90.0)) * 1.0 \
				+ exp(-pow(hf - f2, 2.0) / (2.0 * 120.0 * 120.0)) * 0.6 \
				+ exp(-pow(hf - f3, 2.0) / (2.0 * 160.0 * 160.0)) * 0.3 \
				+ 0.02 / k
			sample += amp * sin(TAU * phase * k)
			k += 1
		sample += rng.randf_range(-0.04, 0.04)                     # Atemgeräusch
		var env := smoothstep(0.0, 0.06, x) * (1.0 - smoothstep(0.75, 1.0, x))
		out[i] = sample * env
	return _to_wav(_normalize(out, 0.8))


func _noise(n: int, seed_value: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		s[i] = rng.randf_range(-1.0, 1.0)
	return s


## Einfacher Tiefpass (k klein = dumpf).
func _lowpass(s: PackedFloat32Array, k: float) -> PackedFloat32Array:
	var y := 0.0
	for i in s.size():
		y += (s[i] - y) * k
		s[i] = y
	return s


func _make_whoosh() -> AudioStreamWAV:
	var n := int(0.45 * RATE)
	var s := _noise(n, 3)
	var y := 0.0
	for i in n:
		var x := float(i) / n
		var k := lerpf(0.05, 0.35, sin(x * PI))       # Filter öffnet und schließt
		y += (s[i] - y) * k
		s[i] = y * sin(x * PI)
	return _to_wav(_normalize(s, 0.6))


func _make_splash(dur: float, size: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var s := _noise(n, 7 + int(size * 10.0))
	var y := 0.0
	for i in n:
		var x := float(i) / n
		y += (s[i] - y) * lerpf(0.6, 0.08, x)
		var env := exp(-x * 5.0) * smoothstep(0.0, 0.01, x)
		# ein paar Tropfen-Plopps
		var drops := 0.0
		if size > 0.7:
			drops = sin(TAU * 80.0 * x * dur) * exp(-x * 12.0) * 0.6
		s[i] = y * env + drops
	return _to_wav(_normalize(s, 0.75 if size > 0.7 else 0.5))


## Viele einzelne Körner: kurze helle Klicks, erst dicht, dann immer weniger.
func _make_sand_rain() -> AudioStreamWAV:
	var n := int(1.8 * RATE)
	var s := _noise(n, 41)
	var rng := RandomNumberGenerator.new()
	rng.seed = 43
	var grain := 0.0
	var low := 0.0
	for i in n:
		var x := float(i) / n
		if rng.randf() < 0.05 * exp(-x * 3.5):
			grain = rng.randf_range(0.3, 1.0)
		grain *= 0.985
		low += (s[i] - low) * 0.25
		s[i] = (s[i] - low) * grain * smoothstep(0.0, 0.08, x) * (1.0 - x)
	return _to_wav(_normalize(s, 0.6))


func _make_thud() -> AudioStreamWAV:
	var n := int(0.3 * RATE)
	var s := _noise(n, 11)
	for i in n:
		var t := float(i) / RATE
		s[i] = sin(TAU * 85.0 * t) * exp(-t * 18.0) + s[i] * exp(-t * 60.0) * 0.4
	return _to_wav(_normalize(s, 0.7))


func _make_water_loop() -> AudioStreamWAV:
	# 6 s lang: im Browser entsteht bei jedem Schleifen-Neustart eine kleine Lücke (siehe loop_start)
	var n := RATE * 6
	var s := _lowpass(_noise(n, 21), 0.12)
	for i in n:
		var t := float(i) / RATE
		s[i] *= 0.75 + 0.25 * sin(TAU * t * 1.5) * sin(TAU * t * 3.5)   # ganze Perioden in 6 s
	# weiches Überblenden des Loop-Endes in den Anfang
	var fade := RATE / 10
	for i in fade:
		var a := float(i) / fade
		s[n - fade + i] = lerpf(s[n - fade + i], s[i], a)
	return _to_wav(_normalize(s, 0.7), true)


## Düsenjet im Landeanflug: tiefes Grollen, breites Rauschen und das Pfeifen der Triebwerke.
func make_jet_loop() -> AudioStreamWAV:
	var n := RATE * 3
	var raw := _noise(n, 57)
	var low := _lowpass(_lowpass(raw, 0.02), 0.05)
	var mid := _lowpass(raw, 0.25)
	var s := PackedFloat32Array()
	s.resize(n)
	# nur Rauschen: tiefes Grollen und etwas Rauschen in der Mitte. Keine reinen Töne (das
	# frühere Turbinen-Pfeifen bei 2,4/3,7 kHz klang über Handy-Lautsprecher wie Piepen)
	for i in n:
		s[i] = low[i] * 3.0 + (mid[i] - low[i]) * 0.35
	var fade := RATE / 5
	for i in fade:
		var k := float(i) / fade
		s[n - fade + i] = lerpf(s[n - fade + i], s[i], k)
	return _to_wav(_normalize(s, 0.85), true)


## Außenborder (rotes Boot, FilmCrew): Zündstöße als knatternde Pulskette (60 je Sekunde, im Spiel per
## pitch_scale je nach Gas), jeder Stoß ein kurzer Rauschstoß mit dumpfer Auspuff-Resonanz, dazu
## mechanisches Rauschen und Blubbern am Auspuff unter Wasser. Genau 1 s lang, damit die Schleife nahtlos ist.
func make_outboard_loop() -> AudioStreamWAV:
	const PULSES := 60
	var n := RATE
	var per := float(n) / PULSES
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	var amp := PackedFloat32Array()
	for k in PULSES:
		amp.append(rng.randf_range(0.7, 1.0) * (1.0 if k % 2 == 0 else 0.82))   # zwei Zylinder, ungleich
	var burst := _lowpass(_noise(n, 17), 0.35)
	var mech := _noise(n, 23)
	var mech_low := _lowpass(mech.duplicate(), 0.08)
	var bubble := _lowpass(_lowpass(_noise(n, 29), 0.01), 0.03)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var k := int(i / per)
		var ts := (i - k * per) / RATE                     # Zeit seit dem letzten Zündstoß
		var env := exp(-ts / 0.0045)
		var res := sin(TAU * 165.0 * ts) * exp(-ts / 0.009)
		s[i] = amp[k] * (burst[i] * env * 1.2 + res * 0.7) + (mech[i] - mech_low[i]) * 0.05 + bubble[i] * 4.0
	return _to_wav(_normalize(s, 0.8), true)


## Schleifen auf einem Feature, auch für das Boot vom Strand.
func grind_loop() -> AudioStream:
	return _slides["box"].stream


func _make_chirp(variant: int) -> AudioStreamWAV:
	var n := int(0.5 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	var notes := 2 + variant % 3
	for i in n:
		var x := float(i) / n
		var seg := fmod(x * notes, 1.0)
		var f := lerpf(3200.0 + variant * 300.0, 4800.0 - variant * 200.0, seg) if variant % 2 == 0 \
			else lerpf(5200.0, 3400.0, seg)
		phase += f / RATE
		var env := sin(clampf(seg / 0.7, 0.0, 1.0) * PI) * (1.0 - x * 0.5)
		s[i] = sin(TAU * phase) * env
	return _to_wav(_normalize(s, 0.5))


func _pick(a: Array) -> Variant:
	return a[_rng.randi() % a.size()]
