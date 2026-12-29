class_name GuestFlow
extends RefCounted
## Kommen und Gehen eines Badegasts nach dem Wetter (BeachGuests legt je Gast einen an). Statt zu verschwinden, steht er auf, geht
## (Regen: zügig, Gewitter: rennt) zum blauen Tor am Zugang und kommt bei besserem Wetter von dort zurück an seinen Platz.
## Boarder stellen sich im Gewitter unter ein Dach (BeachGuests.DAECHER).
##
## Kein fester Ablauf, der vor- oder zurückgespielt wird: das Wetter gibt nur das Soll vor (soll: platz / weg / schutz, eile 0..2),
## der Zustand besteht aus Tatsachen (ist, wo er steht, was er trägt), und _weiter() plant daraus den nächsten Schritt. Ändert sich das
## Soll, gilt das an jeder Stelle: wer geht, dreht um; wer gerade aufsteht, setzt sich wieder; wer fort ist, kommt vom Tor herein.
## Nur die kleinen Bewegungen (Aufstehen, Hinsetzen, Bücken) laufen bei einem Abbruch dieselbe Bahn zurück.
## dinge = was er mitnimmt und wieder hinlegt. Wer mit dem E-Bike da ist (rad), geht zu seinem Rad und fährt (GuestBike, ist = RAD).
## Test: --wetter-folge=S:ID;S:ID…, Log GÄSTE (BeachGuests._report).

enum {DAHEIM, AUF, NIEDER, GEHT, HOCKT, FORT, SCHUTZ, RAD}
const NAMEN := ["daheim", "auf", "nieder", "geht", "hockt", "fort", "schutz", "rad"]
const BLEIBT := ["brett", "helm", "schieben"]        # das behält er auch im Gehen in der Hand
const AUSGANG := Vector2(92.0, -32.0)                # hinter dem blauen Tor
const SICHT := Vector2(63.0, -24.5)                  # am Zugang hinter der Biegung: sieht ihn dort niemand, ist er weg bzw. kommt er von hier
const PRIO := {"klein": 0, "eimer": 0, "ball": 0, "tasche": 1, "tuch": 2, "kind": 3, "schirm": 5, "box": 6}       # Reihenfolge beim Einpacken (Handtuch unter dem Baby: 4)
const SLOTS := {"box": "hand_r", "schirm": "hand_l", "tasche": "schulter", "tuch": "tuch", "eimer": "hand"}
const DAUER := {"schirm": 2.3, "tuch": 2.2}          # s für einen Griff (sonst 1,6)
const ARTEN := {"stuhl": "stuhl", "boden": "boden", "kniet": "kniet", "ruecken": "liegt", "bauch": "bauch"}      # Haltung -> SitMotion.kind
## Wo er nach dem Aufstehen steht (Raum des Platzes), der Reihe nach probiert
const STAND := {"stuhl": [Vector3(0.0, 0.0, 0.40), Vector3(0.52, 0.0, 0.20), Vector3(-0.52, 0.0, 0.20)], "bank": [Vector3(0.0, 0.0, -0.44)],
	"liegt": [Vector3(0.0, 0.0, 0.42)], "boden": [Vector3(0.0, 0.0, 0.36)], "bauch": [Vector3(0.0, 0.0, -0.34)], "kniet": [Vector3(0.0, 0.0, 0.06)]}

## Hauptschalter (Nutzervorgabe: Standard aus; F4 „Gäste“, Test --gaeste-reagieren). Aus: die Gäste wechseln wie früher sofort mit dem
## Wetter (sofort()), kein Wege-Raster, keine beweglichen Räder, keine Geräusche, kein Zucken beim Blitz. An: alles wie oben beschrieben.
static var REAGIEREN := false
static var TEMPO: Array[float] = [1.25, 1.85, 3.7]                # m/s: gemütlich, zügig, Flucht
static var WARTEN: Array[float] = [12.0, 4.5, 1.6]                # s: so lange dauert es höchstens, bis er reagiert
static var KOMMEN := 14.0                            # s: über diese Zeit verteilt kommen sie wieder herein
static var SCHNELL := 1.0                            # Gehtempo aller Gäste (Faktor)
static var ZOEGERN := 1.0                            # wie lange sie brauchen, bis sie reagieren (Faktor)
static var FLINK: Array[float] = [1.0, 1.25, 1.7]                 # so viel schneller steht er auf, wenn es eilt
static var SCHUETTELN := 0.75                        # Anteil der Handtücher, die ohne Eile ausgeschüttelt werden
static var test_tuch := -1.0                         # nur Test (--tuch-halt=K): jeder schüttelt aus und bleibt dabei bei K (0..1) stehen
static var LAUT := 0.0                               # dB: Geräusche der Gäste (Packen, Räder; BeachGuests.ton)
const TON := {"tuch": "tuch_kurz", "schirm": "schirm", "box": "box", "tasche": "tasche"}     # Ding -> Geräusch beim Aufheben und Hinlegen

var ist := DAHEIM
var soll := "platz"
var eile := 0
var dinge: Array[Dictionary] = []    # was er mitnimmt, in der Reihenfolge des Einpackens: {art, node, eltern, heim, hat, w, …} (nimmt_ding, nimmt_kind)
var plaetze := {}                    # belegte Trageplätze: hand_r (Kühlbox), hand_l (Schirm), schulter (Tasche), tuch (Anzahl), hand (Kind: Eimer)
var dach := Vector2.INF              # sein Unterstand im Gewitter (Boarder)
var ohne_weg := false                # kein Weg gefunden: er wechselt wie früher einfach
var rad: GuestBike                   # sein E-Bike (BeachGuests): damit kommt und fährt er
var gruppe := ""                      # gehört zu diesem Lager: sie warten aufeinander und bleiben unterwegs zusammen
var bereit := false                  # alles eingepackt, kann los
var _bereit_ab := 0
var _zusammen := 1.0                 # Tempo im Lager
var _seite := 0.0                    # m: so weit neben dem Weg geht er (+ = links), damit nicht alle auf einer Linie laufen
var _b: BeachGuests
var _s: Dictionary
var _g: BeachGuest
var _heim: Transform3D
var _pose := "steht"
var _act := ""
var _ding: Variant
var _art := ""                       # SitMotion.kind, "" = steht oder läuft
var _yaw := 0.0
var _auf := Basis.IDENTITY           # aufrecht am Platz (der Platz selbst ist am Hang geneigt: _schraeg)
var _schraeg := Basis.IDENTITY
var _stand := Vector3.INF            # hier steht er neben seinem Platz (Welt)
var _tempo := 1.0                    # eigenes Tempo
var _lauf := 3.7                     # schneller rennt er nicht
var _warte := 0.0
var _route: Array[Vector2] = []
var _i := 0
var _dann := ""                      # am Ende des Wegs: nieder / fort / schutz / hock
var _plan := false                   # wartet auf einen Weg
var _dir := 1.0
var _t := 0.0
var _k := 0.0                        # Bücken 0..1
var _hock: Dictionary = {}           # dieses Ding hebt er auf bzw. legt er hin
var _getan := false
var _laut := false                   # das Geräusch zu diesem Griff läuft schon
var _schuett := false                # schüttelt dieses Handtuch aus, bevor er es zusammenlegt (nur ohne Eile)
var _takt := randi() % 3              # verteilt die teuren Abfragen der Laufenden auf verschiedene Bilder
var _weg := Vector2.ZERO             # Ausweichen vor den anderen (gemerkt)
var _hoch := INF                     # Boden unter ihm (gemerkt)
var _me := Vector3.INF               # Spieler


func _init(guests: BeachGuests, s: Dictionary) -> void:
	_b = guests
	_s = s
	_g = s["g"]
	var d: Dictionary = s["d"]
	_heim = _g.transform
	_pose = d.get("pose", "steht")
	_act = d.get("act", "")
	_ding = d.get("ding", null)
	gruppe = d.get("lager", "")
	_art = ARTEN.get(_pose, "")
	if _art == "stuhl" and d.has("auf") and d["auf"][0] == "picknicktisch":
		_art = "bank"
	var f := _heim.basis.z
	_yaw = atan2(f.x, f.z)
	_auf = Basis(Vector3.UP, _yaw)
	_schraeg = _heim.basis.orthonormalized()
	var who := str(d["who"])
	_tempo = randf_range(0.92, 1.08) * ({"oma": 0.8, "opa": 0.8, "kind_f": 0.85, "kind_m": 0.85, "kleinkind": 0.6} as Dictionary).get(who, 1.0)
	_lauf = ({"oma": 2.3, "opa": 2.4, "kleinkind": 1.9, "kind_f": 3.0, "kind_m": 3.0} as Dictionary).get(who, randf_range(3.4, 4.0))
	if d.get("wagen", false):
		_lauf = 2.4
	_seite = randf_range(-1.7, 1.2)                  # eher rechts, wie auf jedem Weg
	if gruppe != "":                                 # ein Lager geht nebeneinander
		_seite = clampf(float(hash(gruppe) % 100) * 0.014 - 0.9 + randf_range(-0.75, 0.75), -1.7, 1.2)


## Gleich beim Aufstellen: so, wie es zum Wetter passt, ohne Ablauf.
func start(wie: String, e: int) -> void:
	if wie == "schutz" and dach == Vector2.INF:
		wie = "weg"
	soll = wie
	eile = e
	_route = []
	_plan = false
	_g.hocke = 0.0
	_g.tuch_w = 0.0
	_schuett = false
	for ding: Dictionary in dinge:                   # mitten im Ausschütteln abgebrochen: das Tuch ist wieder glatt
		if ding["art"] == "tuch":
			var mat := (ding["flat"] as MeshInstance3D).material_override as ShaderMaterial
			if mat:
				mat.set_shader_parameter("schwung", Vector4.ZERO)
	match wie:
		"platz":
			_b._sichtbar(_g, true)
			for ding: Dictionary in dinge:
				if ding["hat"]:
					_leg(ding)
				_ruhe(ding)
				if ding["art"] == "kind":
					_b._sichtbar((ding["s"] as Dictionary)["g"], true)
			if rad != null:
				rad.parke()
			_daheim()
			_warte = 0.0
		"schutz" when dach != Vector2.INF:
			_steht_bei(dach)
			_g.rotation.y = _zum_see(dach)
			ist = SCHUTZ
		_:
			_fort()


## Ohne Ablauf (REAGIEREN aus): er ist gleich dort, wo ihn das Wetter haben will. Auch mitten aus einer Bewegung (Schalter umgelegt).
func sofort(wie: String, e: int) -> void:
	if wie == "schutz" and dach == Vector2.INF:
		wie = "weg"
	if wie == soll and ist == ({"platz": DAHEIM, "schutz": SCHUTZ} as Dictionary).get(wie, FORT):
		eile = e
		return
	start(wie, e)


## Ein Kind, das er auf den Arm nimmt, wenn er geht (BeachGuests): s = dessen Eintrag.
func nimmt_kind(s: Dictionary) -> void:
	var k: BeachGuest = s["g"]
	var pose := {}
	for key: String in ["pose", "seat", "lean", "feet", "boden"]:
		if k.d.has(key):
			pose[key] = k.d[key]
	_einreihen({"art": "kind", "s": s, "eltern": _b, "heim": k.transform, "pose": pose, "hat": ist == FORT, "w": 0.0})
	if ist == FORT:
		_b._sichtbar(k, false)


## Ein Ding, das er mitnimmt und wieder hinlegt (BeachGuests._assign). art: tuch (flat = das Netz, lang = Länge, frei = Knoten eines freien
## Handtuchs), schirm (tuch = Bespannung, koerper = Kollision), box (Kühlbox), tasche, eimer (Kinder), klein (verschwindet in Hand oder Tasche).
## eltern/heim = Knoten und Lage, an die es zurückkommt.
func nimmt_ding(ding: Dictionary) -> void:
	ding["hat"] = false
	ding["w"] = 0.0
	if ding["art"] == "tuch":                        # das gefaltete Tuch gibt es von Anfang an, nur ausgeblendet
		ding["bund"] = _buendel(ding)
	var slot: String = SLOTS.get(ding["art"], "")
	if slot != "":
		plaetze[slot] = int(plaetze.get(slot, 0)) + 1
	_einreihen(ding)
	if ist == FORT:
		_nimm(ding)


## Hat er für so ein Ding noch einen Platz frei? runde 0: wer ein Kind trägt, nimmt nur Tasche und Handtücher; 1: jeder mit freiem Platz.
func frei_fuer(art: String, runde: int) -> bool:
	if BeachGuest.REAL.has(_g.d["who"]):             # Kinder tragen nur den Eimer
		return art == "eimer" and not plaetze.has("hand") and _g.d["who"] != "kleinkind"
	var slot: String = SLOTS.get(art, "")
	if art == "eimer" or slot == "":
		return art != "eimer" or runde > 0
	if runde == 0 and _hat_kind() and art in ["box", "schirm"]:
		return false
	return int(plaetze.get(slot, 0)) < (3 if art == "tuch" else 1)


## Ein Kind? (trägt höchstens den Eimer)
func ist_kind() -> bool:
	return BeachGuest.REAL.has(_g.d["who"])


func _hat_kind() -> bool:
	for ding: Dictionary in dinge:
		if ding["art"] == "kind":
			return true
	return false


func _einreihen(ding: Dictionary) -> void:
	ding["prio"] = int(PRIO[ding["art"]]) + (2 if ding.get("nach_kind", false) else 0)
	var i := 0
	while i < dinge.size() and int(dinge[i]["prio"]) <= int(ding["prio"]):
		i += 1
	dinge.insert(i, ding)


## Das Wetter will ihn woanders haben.
func ziel(wie: String, e: int) -> void:
	if e > eile and ist == DAHEIM and soll != "platz":       # es wird ernst (das Gewitter ist da): nicht mehr trödeln
		_warte = minf(_warte, randf_range(0.2, WARTEN[e]) * ZOEGERN)
	eile = e
	if wie == "schutz" and dach == Vector2.INF:
		wie = "weg"
	if wie == soll:
		return
	soll = wie
	bereit = false
	if ohne_weg:
		start(wie, e)
		return
	match ist:
		DAHEIM:
			_warte = randf_range(0.2, WARTEN[e]) * ZOEGERN
			if gruppe != "":
				_warte = _b.gemeinsam(gruppe, _warte) + randf() * 1.5
		FORT:
			_warte = randf_range(0.0, KOMMEN * (0.4 if e > 0 else 1.0))
			if gruppe != "":
				_warte = _b.gemeinsam(gruppe, _warte) + randf() * 1.2
		SCHUTZ:
			_warte = randf_range(0.4, 3.5)
		GEHT:
			_plan = true


## Liegen seine Sachen noch an seinem Platz? (Handtuch, Schirm, Kühlbox …)
func lager() -> bool:
	return ist == DAHEIM or ist == AUF or ist == NIEDER


## Braucht er gerade einen eigenen Schritt? Sonst macht BeachGuests wie immer weiter (Runde laufen, Ball spielen).
func aktiv() -> bool:
	return ist != DAHEIM or soll != "platz"


func step(delta: float, me: Vector3) -> void:
	_me = me
	_g.beschaeftigt = ist != DAHEIM and ist != SCHUTZ
	match ist:
		DAHEIM:
			_warte -= delta
			if soll != "platz" and _warte <= 0.0 and _b.paths_ready():
				_los()
		AUF:
			_auf_nieder(delta, true)
		NIEDER:
			_auf_nieder(delta, false)
		GEHT:
			_gehen(delta, me)
		HOCKT:
			_hocken(delta)
		FORT:
			_warte -= delta
			if soll != "weg" and _warte <= 0.0 and _b.paths_ready():
				_kommt()
		RAD:
			match rad.step(delta, me, soll == "platz", eile):
				"fort":
					_fort()
				"frei":                                  # abgestellt: zu Fuß an seinen Platz
					_g.rad = null
					_weiter()
				"kein_weg":
					ohne_weg = true
					print("GAST ohne Weg (Rad): %s bei %s" % [_g.d["who"], _pos().snappedf(0.1)])
					start(soll, eile)
		SCHUTZ:
			_g.speed = move_toward(_g.speed, 0.0, delta * 5.0)
			if FistBump.held(_g):
				_b._turn_to(_g, FistBump.yaw_to_me(_g), delta)
			else:
				_b._turn_to(_g, _zum_see(dach), delta)
			_warte -= delta
			if soll != "schutz" and _warte <= 0.0 and _b.paths_ready():
				_weiter()
	_tragen()


# ---------------------------------------------------------------- Schritte

## Bricht vom Platz auf.
func _los() -> void:
	if not _g.d.get("act", "") in BLEIBT:
		_g._switch("", null)
	if _stand == Vector3.INF:
		_stand = _find_stand()
	if _art != "":
		ist = AUF
		_t = 0.35                                    # erst legt er weg, was er in der Hand hat
	else:
		_weiter()


func _auf_nieder(delta: float, auf: bool) -> void:
	if _g.move == null:
		_t -= delta
		if _t > 0.0:
			if auf and soll == "platz":              # hat es sich anders überlegt, bevor er sich rührt
				_daheim()
			return
		if auf:
			_g.erhebt_sich(_art, _auf.inverse() * (_stand - _heim.origin))
		else:
			_g.laesst_sich_nieder(_art, _heim, {"pose": _pose}, _auf.inverse() * (_g.position - _heim.origin))
	_dir = 1.0 if (soll != "platz") == auf else -1.0
	var k := _g.weit()
	_g.basis = _schraeg.slerp(_auf, smoothstep(0.1, 0.9, k if auf else 1.0 - k))     # am Hang: vom geneigten Platz in den aufrechten Stand
	if not _g.bewegt(delta * FLINK[eile], _dir):
		return
	if auf == (_dir > 0.0):                          # steht
		_g.basis = Basis(Vector3.UP, _yaw)
		_weiter()
	else:
		_daheim()


## Wieder am Platz wie am Anfang.
func _daheim() -> void:
	ist = DAHEIM
	_warte = randf_range(0.2, WARTEN[eile])
	bereit = false
	_g.rad = null
	_g.move = null
	_g.speed = 0.0
	_g.turn = 0.0
	_g.beschaeftigt = false
	for ding: Dictionary in dinge:
		ding.erase("lass")
	var d := _g.d
	if d.has("way"):                                 # läuft seine Runde ab dem nächsten Punkt weiter
		d["pose"] = "geht"
		_s["wait"] = 0.0
		return
	_g.transform = _heim
	d["pose"] = _pose
	_g._fig.position.y = _g._sole if _art == "" else 0.0
	if d.get("act", "") != _act or d.get("ding", null) != _ding:
		_g._switch(_act, _ding)


## Steht irgendwo: was ist als Nächstes zu tun?
func _weiter() -> void:
	ist = GEHT
	_plan = false
	_g.d["pose"] = "geht"
	_g._fig.position.y = _g._sole
	if not _b.paths_ready():
		_plan = true
		return
	if rad != null and rad.phase != GuestBike.PARKT and not rad.fort:      # hat sein Rad in der Hand: damit weiter
		ist = RAD
		return
	var heim := soll == "platz"
	if _stand == Vector3.INF:
		_stand = _find_stand()
	var ding := _naechstes(heim)                     # erst die Sachen: aufheben bzw. hinlegen
	if not heim and ding.get("art", "") == "ball" and _b.ball_rollt():      # erst wenn der Ball liegt
		_plan = true
		return
	if not ding.is_empty():
		_hock = ding
		_nach(_bei(ding, heim), "hock")
		return
	if heim:
		var d := _g.d
		if d.has("way"):
			var way: Array = d["way"]
			var best := 0
			for i in way.size():
				if (way[i] as Vector2).distance_to(_pos()) < (way[best] as Vector2).distance_to(_pos()):
					best = i
			_s["next"] = (best + 1) % way.size()
			_nach(way[best], "nieder")
		else:
			if _stand == Vector3.INF:
				_stand = _find_stand()
			_nach(Vector2(_stand.x, _stand.z), "nieder")
	elif soll == "schutz":
		_nach(dach, "schutz")
	elif rad != null and not rad.fort:               # erst zu seinem Rad (steht das Nachbarrad noch im Weg: daneben warten)
		var w := _b.rad_wartet(rad)
		if w == Vector2.INF:
			_nach(rad.griffplatz(), "rad")
		else:
			_nach(w, "wart")
	else:
		if not bereit:
			bereit = true
			_bereit_ab = Time.get_ticks_msec()
		if gruppe != "" and not _b.alle_bereit(self) and Time.get_ticks_msec() - _bereit_ab < int(([18.0, 10.0, 4.0] as Array)[eile] * 1000.0):
			_plan = true                             # wartet auf die anderen aus seinem Lager
			return
		_nach(AUSGANG, "fort")


func _nach(p: Vector2, dann: String) -> void:
	_dann = dann
	_hoch = INF
	_i = 0
	if _pos().distance_to(p) < 1.6:                  # die paar Schritte im eigenen Lager gerade hin
		_route.assign([_pos(), p])
	elif not _b.weg_frei():                          # in diesem Bild suchen schon genug andere: im nächsten
		_route.assign([_pos()])
		_plan = true
		return
	else:
		_route = _b.paths.route(_pos(), p, _seite if dann != "hock" else 0.0)
	if _route.is_empty():                            # kein Weg: wie früher einfach wechseln
		ohne_weg = true
		print("GAST ohne Weg: %s von %s nach %s" % [_g.d["who"], _pos().snappedf(0.1), p.snappedf(0.1)])
		start(soll, eile)


func _gehen(delta: float, me: Vector3) -> void:
	if _plan:
		_weiter()
		if ist != GEHT or _plan:
			if ist == GEHT:                          # wartet (auf einen Weg, den Ball, die anderen)
				_g.speed = move_toward(_g.speed, 0.0, delta * 5.0)
				_g.turn = 0.0
			return
	if _dann == "fort" and _g.position.x > SICHT.x and not _b.sieht(_g.position):
		_fort()
		return
	if not _walk(delta, me):
		return
	match _dann:
		"fort":
			_fort()
		"schutz":
			ist = SCHUTZ
			_warte = 0.0
		"hock":
			ist = HOCKT
			_k = 0.0
			_getan = false
			_laut = false
			_schuett = soll != "platz" and _hock["art"] == "tuch" and not _hock["hat"] and eile == 0 and not ist_kind() and (test_tuch >= 0.0 or randf() < SCHUETTELN)
		"wart":                                      # das Nachbarrad muss erst weg
			_k -= delta
			if _k <= 0.0:
				_k = 0.4
				_weiter()
		"rad":                                       # steht neben dem Lenker: gleiche Richtung wie das Rad, dann zugreifen
			_b._turn_to(_g, rad.heim_h, delta)
			if absf(angle_difference(_g.rotation.y, rad.heim_h)) > 0.1 or _g.speed > 0.05:
				return
			ist = RAD
			rad.fass()
		"nieder":
			var yaw := _yaw
			if _g.d.has("way"):
				_daheim()
				return
			_b._turn_to(_g, yaw, delta)
			if absf(angle_difference(_g.rotation.y, yaw)) > 0.08 or _g.speed > 0.05:
				return
			if _art == "":
				_daheim()
			else:
				ist = NIEDER
				_t = 0.0


## Bückt sich zu einem Ding: unten wechselt es die Hand bzw. den Platz. Vorher abgebrochen, richtet er sich einfach wieder auf.
func _hocken(delta: float) -> void:
	var heim := soll == "platz"
	var art: String = _hock["art"]
	_g.speed = move_toward(_g.speed, 0.0, delta * 6.0)
	var at := _griff(_hock)
	_b._turn_to(_g, atan2(at.x - _g.position.x, at.z - _g.position.z), delta)
	var will: bool = _hock["hat"] == heim           # ist noch etwas zu tun?
	_k = clampf(_k + (1.0 if will or _getan else -1.0) * delta * FLINK[eile] / (4.4 if _schuett else float(DAUER.get(art, 1.6))), 0.0, 1.0)
	if _schuett and test_tuch >= 0.0:
		_k = minf(_k, test_tuch)
	_g.hocke = sin(PI * (minf(_k / 0.4, 1.0) if _schuett else _k))      # Ausschütteln: bis 0,4 bücken und aufrichten, danach steht er
	_g.hocke_ziel = at
	_g.hocke_hand = "l" if art == "schirm" or (_g.haelt("box") and art != "box") else "r"
	if will and not _getan and _k >= (0.8 if _schuett else 0.5):
		_getan = true
		if heim:
			_leg(_hock)
		else:
			if _schuett:                                 # das Bündel entsteht in seinen Händen
				_hock["von"] = (_g.tuch_l + _g.tuch_r) * 0.5
			_nimm(_hock)
			_hock.erase("von")
		_kleines(heim)
	if will and not _laut and TON.has(art) and _k >= (0.40 if _schuett else (0.12 if art == "schirm" and not heim else 0.45)):
		_laut = true
		_b.ton("tuch" if _schuett else TON[art], _g.position + Vector3(0.0, 1.0, 0.0) if _schuett else at, -4.0 if art == "tuch" and not _schuett else 0.0)
	if _schuett:
		_schuetteln()
	else:
		_form(_hock)
	if _k >= 1.0 or _k <= 0.0:
		_g.hocke = 0.0
		_g.tuch_w = 0.0
		_schuett = false
		_ruhe(_hock)
		_weiter()


## Handtuch ausschütteln (statt es am Boden zusammenzuraffen): am Ende gefasst richtet er sich auf, hält es mit beiden Händen an der
## kurzen Kante, schlägt es dreimal aus (Welle im Stoff: towel.gdshader, schwung), rafft es zusammen und legt es über die Schulter.
## Alles aus _k gerechnet: wird vorher abgebrochen, läuft dieselbe Bewegung zurück, bis es wieder glatt am Boden liegt.
func _schuetteln() -> void:
	var ding := _hock
	var flat: MeshInstance3D = ding["flat"]
	var mat := flat.material_override as ShaderMaterial
	if ding["hat"]:                                  # zusammengelegt: das Bündel wandert auf die Schulter, die Hände lassen los
		ding["w"] = 1.0 - smoothstep(0.8, 1.0, _k)
		_g.tuch_w = 1.0 - smoothstep(0.8, 0.92, _k)
		if mat:
			mat.set_shader_parameter("schwung", Vector4.ZERO)
		return
	ding["w"] = 0.0
	var s := _g._s
	var home: Transform3D = (flat.get_parent() as Node3D).global_transform * (ding["heim"] as Transform3D)
	var unten: Vector3 = ding.get("g", home.origin)
	var e := 1.0 if (home.affine_inverse() * unten).z >= 0.0 else -1.0      # an diesem Ende fasst er es
	var half := float(ding.get("lang", 1.95)) * 0.5
	var vor := Vector3(sin(_g.rotation.y), 0.0, cos(_g.rotation.y))
	var quer := Vector3(vor.z, 0.0, -vor.x)          # links von ihm
	var p := clampf((_k - 0.42) / 0.36, 0.0, 1.0)
	var fenster := sin(PI * p)                       # schwillt an und klingt ab
	var schlag := sin(p * 3.0 * TAU)
	var hoch := smoothstep(0.20, 0.40, _k)
	var oben := _g.position + vor * 0.42 * s + Vector3.UP * ((_g._u + 0.26) * s + _g._fig.position.y + 0.15 * schlag * fenster)
	var hand := unten.lerp(oben, hoch)
	_g.tuch_w = smoothstep(0.22, 0.38, _k)
	_g.tuch_l = hand + quer * 0.27 * s
	_g.tuch_r = hand - quer * 0.27 * s
	if _k <= 0.2:
		flat.transform = ding["heim"]
		if mat:
			mat.set_shader_parameter("schwung", Vector4.ZERO)
		return
	var eng := smoothstep(0.70, 0.80, _k)            # zum Schluss rafft er es zusammen
	var kurz := lerpf(1.0, 0.7, hoch) * lerpf(1.0, 0.22, eng)
	var lang := 2.0 * half * kurz
	var winkel := asin(clampf((hand.y - unten.y) / lang, 0.0, 1.0))      # so steil hängt es, solange das freie Ende am Boden schleift
	winkel = maxf(winkel - (0.60 + 0.25 * schlag) * fenster, 0.12 * hoch) # beim Ausschlagen fliegt es hoch
	var flach := (-(home.basis.z.normalized()) * e).lerp(vor, hoch)
	flach.y = 0.0
	flach = flach.normalized()
	var d := (flach * cos(winkel) + Vector3.DOWN * sin(winkel)).normalized()
	var y := (Vector3.UP - d * Vector3.UP.dot(d)).normalized()
	var z := -d * e
	var x := y.cross(z)
	flat.global_transform = Transform3D(Basis(x * lerpf(1.0, 0.45, eng), y, z * kurz), hand + d * half * kurz)
	if mat:
		mat.set_shader_parameter("schwung", Vector4(0.10 * fenster * (1.0 - eng), p * 3.0 * TAU + 1.2, 1.0 if e > 0.0 else 0.0, 0.0))


## Unterwegs zwischen Platz und Körper: Handtuch zusammenraffen bzw. ausrollen, Schirm zu- und aufklappen, alles andere wandert mit der Hand.
func _form(ding: Dictionary) -> void:
	var hat: bool = ding["hat"]
	ding["w"] = _g.hocke if hat else 0.0
	match ding["art"]:
		"tuch" when not hat:
			_raffen(ding, lerpf(1.0, 0.2, smoothstep(0.05, 0.5, _k)) if not _getan else lerpf(0.2, 1.0, smoothstep(0.5, 0.95, _k)))
		"schirm":
			_schirm_zu(ding, 1.0 if hat else (smoothstep(0.08, 0.45, _k) if not _getan else 1.0 - smoothstep(0.55, 0.95, _k)))


## Fertig: getragen bzw. genau an seinem Platz.
func _ruhe(ding: Dictionary) -> void:
	ding["w"] = 0.0
	if ding["hat"]:
		return
	match ding["art"]:
		"tuch":
			_raffen(ding, 1.0)
		"schirm":
			_schirm_zu(ding, 0.0)


## Lage eines Dings an seinem Platz (Welt)
func _welt(ding: Dictionary) -> Transform3D:
	if ding["art"] == "ball" and not ding["hat"] and soll != "platz":       # liegt, wo er gerade hingerollt ist
		return (ding["node"] as Node3D).global_transform
	return (ding["eltern"] as Node3D).global_transform * (ding["heim"] as Transform3D)


## Danach greift die Hand (Welt).
func _griff(ding: Dictionary) -> Vector3:
	var w := _welt(ding)
	match ding["art"]:
		"kind":
			return w.origin + Vector3(0.0, 0.25, 0.0)
		"tuch":
			return (ding.get("g", w.origin) as Vector3) + Vector3(0.0, 0.04, 0.0)
		"schirm":
			return w * Vector3(0.0, 1.15, 0.0)
		"box":
			return w * Vector3(0.0, 0.40, 0.0)
		"tasche":
			return w * Vector3(0.0, 0.44, 0.0)
		"eimer":
			return w * Vector3(0.0, 0.24, 0.0)
		"ball":
			return w.origin + Vector3(0.0, 0.12, 0.0)
	return w.origin + Vector3(0.0, 0.05, 0.0)


## Hier steht er, wenn er es aufhebt oder hinlegt. Handtuch: vor dem näheren Ende (dort greift er es, g). Liegt es auf einem Tisch,
## greift er von seinem Platz hinüber.
func _bei(ding: Dictionary, heim: bool) -> Vector2:
	var w := _welt(ding)
	var o := Vector2(w.origin.x, w.origin.z)
	var ref := Vector2(_stand.x, _stand.z) if heim else _pos()      # zurück legt er alles von seinem Platz aus hin
	if ding["art"] == "tuch":
		var half := float(ding.get("lang", 1.95)) * 0.5
		var a := w * Vector3(0.0, 0.0, half)
		var b := w * Vector3(0.0, 0.0, -half)
		var end := a if Vector2(a.x, a.z).distance_to(ref) < Vector2(b.x, b.z).distance_to(ref) else b
		ding["g"] = end
		return Vector2(end.x, end.z) + (Vector2(end.x, end.z) - o).normalized() * 0.36
	var dir := ref - o
	dir = dir.normalized() if dir.length() > 0.05 else Vector2(sin(_yaw), cos(_yaw))
	var by := o + dir * (0.45 if ding["art"] == "schirm" else 0.55)
	if not _b.paths.frei(by):
		by = ref if ref.distance_to(o) < 1.7 else _b.paths.nahe(by)
	return by


## Was als Nächstes dran ist: beim Gehen der Reihe nach einpacken, beim Kommen in umgekehrter Reihenfolge hinlegen.
func _naechstes(heim: bool) -> Dictionary:
	if heim:
		for i in range(dinge.size() - 1, -1, -1):
			if dinge[i]["hat"]:
				return dinge[i]
		return {}
	for ding: Dictionary in dinge:
		if ding["hat"] or ding.get("lass", false):
			continue
		if ding["art"] == "tuch" and _me != Vector3.INF and _welt(ding).origin.distance_to(_me) < 1.1:
			ding["lass"] = true                          # der Spieler liegt darauf: es bleibt liegen
			continue
		return ding
	return {}


## Mit einem Griff auch die Kleinigkeiten in der Nähe (Flasche, Dose, Schuhe): sie verschwinden in Hand oder Tasche bzw. stehen wieder da.
func _kleines(heim: bool) -> void:
	for ding: Dictionary in dinge:
		if ding["art"] == "klein" and ding["hat"] == heim and not ding.get("lass", false) and Vector2(_welt(ding).origin.x, _welt(ding).origin.z).distance_to(_pos()) < 1.8:
			if heim:
				_leg(ding)
			else:
				_nimm(ding)


func _nimm(ding: Dictionary) -> void:
	ding["hat"] = true
	match ding["art"]:
		"kind":
			pass
		"klein":
			(ding["node"] as Node3D).visible = false
			if ding.has("koerper"):
				(ding["koerper"] as CollisionShape3D).set_deferred("disabled", true)
		"tuch":
			(ding.get("frei", ding["flat"]) as Node3D).visible = false
			var g: Vector3 = ding.get("von", (ding.get("g", _welt(ding).origin) as Vector3) + Vector3(0.0, 0.05, 0.0))
			ding["node"] = ding["bund"]
			(ding["bund"] as Node3D).visible = _g.visible
			ding["heim_w"] = Transform3D(Basis(Vector3.UP, _g.rotation.y), g)
			(ding["bund"] as Node3D).global_transform = ding["heim_w"]
			_g.nimmt(ding)
		_:
			ding["heim_w"] = _welt(ding)
			_g.nimmt(ding)
			(ding["node"] as Node3D).visible = _g.visible
			if ding["art"] == "ball":                    # zurück legt er ihn an seinen Platz
				ding["heim"] = ding["ruhe"]
			if ding["art"] == "schirm":
				_schirm_zu(ding, 1.0)
				(ding["koerper"] as CollisionShape3D).set_deferred("disabled", true)


func _leg(ding: Dictionary) -> void:
	ding["hat"] = false
	ding["w"] = 0.0
	match ding["art"]:
		"kind":
			_ablegen(ding)
		"klein":
			(ding["node"] as Node3D).visible = true
			if ding.has("koerper"):
				(ding["koerper"] as CollisionShape3D).set_deferred("disabled", false)
		"tuch":
			_g.gibt(ding)
			(ding["bund"] as Node3D).visible = false
			ding.erase("node")
			(ding.get("frei", ding["flat"]) as Node3D).visible = true
			_raffen(ding, 0.2 if ist == HOCKT else 1.0)
		_:
			_g.gibt(ding)
			(ding["node"] as Node3D).visible = true
			if ding["art"] == "schirm":
				(ding["koerper"] as CollisionShape3D).set_deferred("disabled", false)
			elif ding["art"] == "ball":
				_b.ball_liegt()


## Handtuch zum Griffpunkt hin zusammenschieben (s = 1 liegt glatt, kleiner = gerafft und dicker).
func _raffen(ding: Dictionary, s: float) -> void:
	var flat: Node3D = ding["flat"]
	var home: Transform3D = ding["heim"]
	if s >= 0.999:
		flat.transform = home
		return
	var g: Vector3 = home.affine_inverse() * ((flat.get_parent() as Node3D).global_transform.affine_inverse() * (ding.get("g", _welt(ding).origin) as Vector3))
	var b := Basis.from_scale(Vector3(s, lerpf(0.35, 1.0, s), s))      # das Netz folgt dem Boden: zusammengeschoben flacher und etwas angehoben, sonst steckt es im Sand
	flat.transform = home * Transform3D(b, Vector3(g.x, 0.0, g.z) - b * Vector3(g.x, 0.0, g.z) + Vector3(0.0, 0.09 * (1.0 - s), 0.0))


## Gefaltetes Handtuch, das über der Schulter hängt: zwei Lagen aus seinem Stoff.
func _buendel(ding: Dictionary) -> Node3D:
	var n := Node3D.new()
	for sz: float in [1.0, -1.0]:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.21, 0.03, 0.30)
		mi.mesh = box
		mi.material_override = (ding["flat"] as MeshInstance3D).material_override
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.transform = Transform3D(Basis(Vector3.RIGHT, sz * 1.12), Vector3(0.0, -0.135, sz * 0.078))      # hängt vorn und hinten über die Schulter herab
		n.add_child(mi)
	n.visible = false
	_b.add_child(n)
	return n


## Sonnenschirm zu- und aufklappen (zu 0..1): die Bespannung legt sich an den Stock.
func _schirm_zu(ding: Dictionary, zu: float) -> void:
	(ding["tuch"] as Node3D).scale = Vector3(lerpf(1.0, 0.09, zu), lerpf(1.0, 1.9, zu), lerpf(1.0, 0.09, zu))


func _ablegen(ding: Dictionary) -> void:
	if ding["art"] == "kind":
		var k: BeachGuest = (ding["s"] as Dictionary)["g"]
		k.transform = ding["heim"]
		k.d.merge(ding["pose"], true)
		k.lange_her()


## Was er trägt, geht mit.
func _tragen() -> void:
	if not _g.last.is_empty() and _g.visible:
		var skel := _g.rig.skeleton.global_transform
		for e: Dictionary in _g.last:
			if e.has("lokal"):
				(e["node"] as Node3D).global_transform = skel * (e["lokal"] as Transform3D)
	var arm := false
	for ding: Dictionary in dinge:
		if ding["art"] != "kind":
			continue
		var k: BeachGuest = (ding["s"] as Dictionary)["g"]
		if not ding["hat"] or not _g.visible:
			continue
		arm = true
		k.d.merge({"pose": "stuhl", "seat": 0.03, "lean": 0.30, "feet": 0.20, "boden": 0.0}, true)
		var xf := _g.transform * Transform3D(Basis(Vector3.UP, -0.55), Vector3(0.17, 0.80 * _g._u * _g._s + _g._fig.position.y, 0.15))
		if ist == HOCKT and is_same(_hock, ding):           # beim Bücken geht es mit hinunter bis auf seinen Platz
			xf = xf.interpolate_with(ding["heim"], smoothstep(0.0, 1.0, _g.hocke))
		k.transform = xf
	_g.traegt = arm


func _fort() -> void:
	ist = FORT
	_warte = 0.0
	_g.speed = 0.0
	_g.move = null
	_g.hocke = 0.0
	_g.tuch_w = 0.0
	_g.traegt = false
	_g.rad = null
	_g.basis = Basis(Vector3.UP, _g.rotation.y)
	if rad != null:
		rad.weg()
	_b._sichtbar(_g, false)
	for ding: Dictionary in dinge:
		if ding.get("lass", false) and not ding["hat"]:             # liegen geblieben (der Spieler lag darauf): jetzt ist es auch weg
			(ding.get("frei", ding["flat"]) as Node3D).visible = false
		elif not ding["hat"]:
			_nimm(ding)
		if ding["art"] == "kind":
			_b._sichtbar((ding["s"] as Dictionary)["g"], false)
	for e: Dictionary in _g.last:                    # was er trägt, hängt nicht an ihm: mit ausblenden
		(e["node"] as Node3D).visible = false


## Kommt wieder: dort, wo ihn niemand auftauchen sieht.
func _kommt() -> void:
	var at := SICHT
	if _b.sieht(Vector3(at.x, _b._ground(at.x, at.y) + 1.0, at.y)):
		at = AUSGANG
	_steht_bei(at + Vector2(randf_range(-0.6, 0.6), randf_range(-0.6, 0.6)))
	_g.rotation.y = atan2(-1.0, 0.3)
	_g.lange_her()
	for ding: Dictionary in dinge:
		if ding.get("lass", false) and not ding["hat"]:
			(ding.get("frei", ding["flat"]) as Node3D).visible = true
			ding.erase("lass")
	if not _g.d.get("act", "") in BLEIBT:
		_g._switch("", null)
	if rad != null and rad.fort:                     # kommt im Sattel herein
		rad.kommt(at)
		ist = RAD
		return
	_weiter()


func _steht_bei(p: Vector2) -> void:
	_g.move = null
	_g.d["pose"] = "geht"
	_g._fig.position.y = _g._sole
	_g.basis = Basis(Vector3.UP, _g.rotation.y)
	_g.position = Vector3(p.x, _b._ground(p.x, p.y), p.y)
	_g.speed = 0.0
	_b._sichtbar(_g, true)
	for ding: Dictionary in dinge:
		if ding["art"] == "kind":
			_b._sichtbar((ding["s"] as Dictionary)["g"], true)
	for e: Dictionary in _g.last:
		(e["node"] as Node3D).visible = true


func _pos() -> Vector2:
	return Vector2(_g.position.x, _g.position.z)


static func _zum_see(p: Vector2) -> float:
	return atan2(BeachGuests.LAKE.x - p.x, BeachGuests.LAKE.z - p.y)


func _v() -> float:
	return minf(TEMPO[eile] * _tempo, _lauf) * SCHNELL * _zusammen


## Ein Stück den Weg entlang, um den Spieler und andere herum; true = angekommen.
func _walk(delta: float, me: Vector3) -> bool:
	var here := _pos()
	while _i < _route.size() - 1 and here.distance_to(_route[_i]) < 0.5:
		_i += 1
	var goal: Vector2 = _route[_i]
	var last := _i == _route.size() - 1
	var to := goal - here
	var v := _v()
	_g.turn = 0.0
	if last and to.length() < 0.06:
		_g.speed = move_toward(_g.speed, 0.0, delta * 6.0)
		return true
	if last and to.length() < 0.6:                   # die letzten Schritte genau hin
		_g.speed = move_toward(_g.speed, clampf(to.length() * 2.2, 0.25, v), delta * 4.0)
		_g.rotation.y = lerp_angle(_g.rotation.y, atan2(to.x, to.y), 1.0 - exp(-6.0 * delta))
		_setze(here.move_toward(goal, _g.speed * delta), here, delta)
		return false
	var dir := to.normalized()
	var push := Vector2.ZERO
	var you := Vector2(me.x, me.z) - here
	var nah := you.length() < 1.1 and absf(me.y - _g.position.y) < 1.2
	if nah:                                          # um den Spieler herum, auf der Seite, auf der er schon ist
		var side := signf(you.cross(dir))
		push += dir.rotated((1.0 if side == 0.0 else side) * PI * 0.5) * (1.1 - you.length()) * 2.2 - you.normalized() * 0.4
	_takt += 1
	if gruppe != "" and _takt % 15 == 0:
		_zusammen = _b.tempo_im_lager(self) if _dann in ["fort", "nieder"] else 1.0
	if _takt % 3 == 0:                               # die anderen nur in jedem dritten Bild: 40 Gäste gegen 40 Gäste kostet sonst Millisekunden
		_weg = Vector2.ZERO
		for o: Dictionary in _b._all:
			var og: BeachGuest = o["g"]
			var gx := here.x - og.position.x
			var gz := here.y - og.position.z
			if absf(gx) > 0.8 or absf(gz) > 0.8 or og == _g or not og.visible:
				continue
			var f: GuestFlow = o.get("flow")
			var r := 0.6 if f != null and f.ist == GEHT else 0.8
			var l := sqrt(gx * gx + gz * gz)
			if l < r and l > 0.01 and not _eigen(o):
				_weg += Vector2(gx, gz) / l * (r - l) / r
	push += _weg
	if push != Vector2.ZERO:
		dir = (dir + push * 1.3).normalized()
	var yaw := atan2(dir.x, dir.y)
	var off := absf(angle_difference(_g.rotation.y, yaw))
	if off > 1.7 and _g.speed < 0.5:                 # erst auf der Stelle umdrehen
		_b._turn_to(_g, yaw, delta)
		return false
	_g.speed = move_toward(_g.speed, v * (1.0 - 0.75 * smoothstep(0.5, 1.7, off)), delta * (5.0 if eile == 2 else 2.5))
	_g.rotation.y = lerp_angle(_g.rotation.y, yaw, 1.0 - exp(-(6.0 if eile == 2 else 4.0) * delta))
	var p := here + Vector2(sin(_g.rotation.y), cos(_g.rotation.y)) * _g.speed * delta
	if push != Vector2.ZERO and not _b.paths.frei(p) and _b.paths.frei(here):                 # nicht in etwas Festes geschoben
		p = here + to.normalized() * _g.speed * delta
	if nah and p.distance_to(here + you) < 0.45:     # nicht in den Spieler hinein
		return false
	_setze(p, here, delta)
	return false


func _eigen(o: Dictionary) -> bool:
	for ding: Dictionary in dinge:
		if ding["art"] == "kind" and is_same(ding["s"], o):
			return true
	return false


func _setze(p: Vector2, from: Vector2, delta: float) -> void:
	if _takt % 3 == 1 or _hoch == INF:               # die Geländehöhe ist teuer: nur in jedem dritten Bild, dazwischen gleitet er hin
		_hoch = _b._ground(p.x, p.y)
	_g.position = Vector3(p.x, lerpf(_g.position.y, _hoch, 1.0 - exp(-12.0 * delta)), p.y)
	_g.add_way(p.distance_to(from))


## Wo steht er nach dem Aufstehen? Die erste Stelle, an der ein Mensch Platz hat.
func _find_stand() -> Vector3:
	var at: Array = STAND.get(_art, [Vector3.ZERO])
	if _art == "stuhl":
		at = at.duplicate()
		at[0] = Vector3(0.0, 0.0, float(_g.d.get("feet", 0.42)) - 0.02)
	var cap := CapsuleShape3D.new()
	cap.radius = 0.15
	cap.height = 0.95
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = BeachWalk.LAYER
	q.exclude = _b._own_bodies(_g)
	var space := _b.get_world_3d().direct_space_state
	var first := Vector3.INF
	for o: Vector3 in at:
		var w := _heim.origin + _auf * o
		w.y = _b._ground(w.x, w.z)
		if first == Vector3.INF:
			first = w
		q.transform.origin = w + Vector3.UP * 1.04
		if space.intersect_shape(q, 1).is_empty():
			return w
	return first


## Test: liegt alles wieder genau an seinem Platz, wenn er daheim ist? Größte Abweichung in m (99 = noch in der Hand).
func dinge_daneben() -> float:
	var off := 0.0
	if ist != DAHEIM:
		return off
	if rad != null:
		off = 96.0 if rad.phase != GuestBike.PARKT else rad.daneben()
	for ding: Dictionary in dinge:
		if ding["hat"]:
			return 99.0
		match ding["art"]:
			"ball":                                      # rollt wieder
				pass
			"kind":
				off = maxf(off, ((ding["s"] as Dictionary)["g"] as Node3D).position.distance_to((ding["heim"] as Transform3D).origin))
			"tuch":
				var flat: Node3D = ding["flat"]
				off = maxf(off, flat.transform.origin.distance_to((ding["heim"] as Transform3D).origin) + absf(flat.scale.x - 1.0))
				if not (ding.get("frei", flat) as Node3D).visible:
					return 98.0
			_:
				var n: Node3D = ding["node"]
				if n.get_parent() != ding["eltern"] or not n.visible:
					return 97.0
				off = maxf(off, n.transform.origin.distance_to((ding["heim"] as Transform3D).origin))
	return off


## Sein Platz (Welt)
func heim() -> Vector3:
	return _heim.origin


## Kurz für das Protokoll
func text() -> String:
	return "%s %s->%s" % [NAMEN[ist], _g.d["who"], soll]


## Abstand zum Platz (m), wenn er daheim ist.
func daneben() -> float:
	return _g.position.distance_to(_heim.origin) if ist == DAHEIM and not _g.d.has("way") and not _g.d.has("ball") else 0.0
