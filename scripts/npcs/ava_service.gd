class_name AvaService
extends Node3D
## Ava ist die Bedienung im Shop (nur im Strand-Modus, gehört zu BeachPeople): holt im Shop am Tresen Flammkuchen, Pizza auf dem Brett
## oder Bier, Limo und Cocktails auf dem Tablett, bringt sie zu den Startstegen T1/T2 oder zu Gästen am Strand und räumt später
## das leere Brett bzw. die Gläser wieder ab. Speisen: tools/strand/build_gaeste_dinge.py. Alles in Spielkoordinaten (x, z).
##  * Neues Ziel = eine Zeile in ZIELE: way = Weg ab der Shop-Tür (rückwärts geht es zurück), at = wo das Essen hinkommt (Höhe misst
##    das Spiel: Tisch, Bank oder Sand), gaeste = wer dort sitzt (ungefähre Plätze); ohne gaeste kommt sie bei jedem Wetter
##  * Gegessen wird nach und nach: Viertel um Viertel, volle Gläser werden leer; ein Gast am Ziel nimmt sich etwas davon

const TUER := Vector2(30.93, 24.41)  # im Shop vor dem Tresen (Haus u 3,75 / w 2,55), die Tür bleibt frei
const VOR := Vector2(28.1, 23.75)
const T1_WEG := [Vector2(27.5, 22.6), Vector2(27.5, 20.2), Vector2(28.75, 18.75), Vector2(29.5, 15.5), Vector2(30.9, 13.1), Vector2(31.3, 11.25), Vector2(33.2, -3.0), Vector2(31.5, -1.6),
	Vector2(30.3, -3.3), Vector2(30.1, -4.3), Vector2(30.07, -5.74), Vector2(32.1, -7.28), Vector2(34.45, -8.99), Vector2(34.86, -10.1), Vector2(34.0, -11.46), Vector2(32.31, -13.75), Vector2(33.3, -15.31), Vector2(33.46, -17.6),
	Vector2(32.6, -18.6), Vector2(30.7, -18.9), Vector2(29.35, -19.15)]
const ZIELE := [
	{"id": "terrasse", "way": [Vector2(27.5, 22.6), Vector2(27.5, 20.2), Vector2(28.75, 18.75), Vector2(28.45, 16.25)], "at": Vector2(28.16, 15.54),
		"gaeste": [Vector2(27.42, 15.24), Vector2(28.7, 15.53)]},
	{"id": "terrasse2", "way": [Vector2(26.6, 19.1)], "at": Vector2(27.2, 18.42), "gaeste": [Vector2(27.93, 18.46), Vector2(26.67, 18.16)]},
	{"id": "tisch1", "way": [Vector2(27.5, 22.8), Vector2(25.5, 17.75), Vector2(25.0, 4.75), Vector2(22.75, 2.45)], "at": Vector2(23.05, 1.6),
		"gaeste": [Vector2(22.6, 1.4), Vector2(23.8, 1.0), Vector2(23.1, 1.2)]},
	{"id": "tisch2", "way": [Vector2(27.5, 22.8), Vector2(25.5, 17.75), Vector2(25.95, 1.85)], "at": Vector2(25.7, 0.92), "gaeste": [Vector2(26.3, 0.4), Vector2(24.9, 0.6)]},
	{"id": "tisch3", "way": [Vector2(27.5, 22.8), Vector2(25.5, 17.75), Vector2(28.45, 1.15)], "at": Vector2(28.2, 0.22), "gaeste": [Vector2(28.8, -0.2), Vector2(27.4, -0.2)]},
	{"id": "kumpels", "way": [Vector2(21.5, 18.75), Vector2(15.3, 15.3), Vector2(10.25, 9.0), Vector2(8.75, 6.0), Vector2(7.7, 5.35)], "at": Vector2(7.05, 5.85),
		"gaeste": [Vector2(7.9, 6.9), Vector2(5.5, 7.6), Vector2(6.6, 4.9)]},
	{"id": "freundinnen", "way": [Vector2(21.5, 18.75), Vector2(13.5, 14.5), Vector2(11.0, 14.6)], "at": Vector2(11.45, 15.15), "gaeste": [Vector2(12.4, 16.6), Vector2(13.4, 15.9)], "nur": "tablett"},
	{"id": "familie", "way": [Vector2(21.5, 18.75), Vector2(15.3, 15.3), Vector2(11.75, 11.0), Vector2(9.5, 11.0), Vector2(8.8, 11.75)], "at": Vector2(8.85, 12.5), "gaeste": [Vector2(9.0, 14.1)]},
	{"id": "T2", "way": [Vector2(24.0, 18.75), Vector2(18.0, 11.0), Vector2(12.8, 9.4), Vector2(12.1, 5.0), Vector2(9.4, 2.9), Vector2(6.25, 0.1), Vector2(5.9, -1.5), Vector2(5.0, -2.3), Vector2(2.4, -2.95), Vector2(1.8, -3.45)], "at": Vector2(1.9, -4.22)},
	{"id": "T1", "way": T1_WEG, "at": Vector2(28.95, -19.95)},
]
const TRINKEN := ["bier", "spritz", "hugo", "limo"]
const HALTEN := {"bier": 0.10, "limo": 0.09, "spritz": 0.045, "hugo": 0.07}      # Griffhöhe am Glas
const SLOTS := [Vector2(0.075, 0.05), Vector2(-0.08, 0.045), Vector2(0.0, -0.09)]
const ARM := 0.50                    # m Schulter bis Platz: so weit reichen die Arme bequem
const PLATZ := 0.75                  # m Abstand zu anderen beim Vorbeigehen
const PUT := 1.7                     # s: Brett hinstellen
const GLASS := 1.5                   # s je Glas
const BISS := Vector2(16, 28)        # s je Viertel
const LEER := Vector2(70, 120)       # s, bis die Gläser leer sind

static var ava: Node3D               # damit laufende Gäste ihr ausweichen
static var test_ziel := ""           # nur Test (--ava=ID): immer dieses Ziel

var people: BeachPeople
var s: Dictionary                    # Avas Zustand in BeachPeople
var guests: BeachGuests
var phase := "holen"
var _t := 0.0
var _ziel: Dictionary = {}
var _raeumen := false
var _way: Array[Vector2] = []
var _i := 0
var _ware: Dictionary = {}           # was sie trägt: {node, art, teile, slots}
var _da := {}                        # Ziel-id -> abgestellte Ware {…, t, voll}
var _letzte: Array[String] = []
var _carry := 0.0                    # 0..1 Tragehaltung
var _down := 0.0                     # 0..1 bücken/hocken
var _leer_tablett: Node3D            # unter dem Arm auf dem Rückweg
var _arm_t := 0.0
var _glas := -1                      # welches Glas gerade umgesetzt wird
var _seite := 1.0                    # auf dieser Seite weicht sie gerade aus
var _stuck := 0.0
var _vorher := {}                    # Figur -> Ort im letzten Bild (Tempo)
var _beuge := 0.0                    # rad: so weit beugt sie sich zum Platz
var _wunsch := {}                    # Bestellung der eigenen Figur: {ziel, art, trinken}
var _fuer_mich := false              # sie bringt gerade diese Bestellung
var _extra: Array[Dictionary] = []   # Plätze außerhalb von ZIELE, an denen noch etwas von der eigenen Figur steht
var _steht := Vector3.INF            # wo das Brett bzw. die Gläser gerade hinkommen


func setup(p: BeachPeople, state: Dictionary) -> void:
	people = p
	s = state
	var fig: Node3D = s["fig"]
	AvaService.ava = fig
	fig.position = Vector3(TUER.x, BeachWalk.DECK_Y, TUER.y)
	fig.rotation.y = PI * 0.5
	_t = randf_range(1.0, 4.0)


# ---------------------------------------------------------------- Waren

static func _getraenk(id: String) -> Node3D:
	var n := Node3D.new()
	n.set_meta("id", id)
	var inhalt := BeachGuests.ding(id)
	inhalt.name = "inhalt"
	n.add_child(inhalt)
	if id in ["spritz", "hugo"]:
		n.add_child(BeachGuests.ding(id + "_glas"))
	return n


func _make(art: String, trinken := "") -> Dictionary:
	var node := Node3D.new()
	add_child(node)
	var teile: Array[Node3D] = []
	if art == "tablett":
		node.add_child(BeachGuests.ding("tablett"))
		var ids := TRINKEN.duplicate()
		ids.shuffle()
		if randf() < 0.45:
			ids[1] = ids[0]                    # gern zweimal dasselbe
		if trinken != "":
			ids[0] = trinken
		for i in 1 if trinken != "" else 2 + randi() % 2:
			var g := _getraenk(ids[i])
			node.add_child(g)
			g.position = Vector3(SLOTS[i].x, 0.004, SLOTS[i].y)
			teile.append(g)
	else:
		node.add_child(BeachGuests.ding("pizzabrett"))
		for q in 4:
			var st := BeachGuests.ding("%s_%d" % [art, q + 1])
			st.position.y = 0.0145
			node.add_child(st)
			teile.append(st)
	return {"node": node, "art": art, "teile": teile}


## Gäste am Ziel, die gerade da sind.
func _leute(z: Dictionary) -> Array[BeachGuest]:
	var out: Array[BeachGuest] = []
	if guests == null:
		return out
	for p: Vector2 in z.get("gaeste", []):
		for e: Dictionary in guests._all:
			var g: BeachGuest = e["g"]
			if g.visible and not g in out and not e["d"].has("way") and Vector2(g.position.x, g.position.z).distance_to(p) < 0.8:
				out.append(g)
				break
	return out


## Nimmt sie gerade Bestellungen an? (Gewitter, Schnee, Nacht: nein)
func offen() -> bool:
	return guests != null and guests._level >= 1.0


## Bestellung der eigenen Figur (BeachActions): ziel wie in ZIELE, art = pizza/flammkuchen/tablett, trinken = Getränk. Kommt als Nächstes dran.
func bestellen(ziel: Dictionary, art: String, trinken := "") -> void:
	_wunsch = {"ziel": ziel, "art": art, "trinken": trinken}


func _annehmen() -> void:
	_ziel = _wunsch["ziel"]
	_raeumen = false
	_fuer_mich = true
	if _da.has(_ziel["id"]):                               # was dort noch steht, macht Platz
		(_da[_ziel["id"]]["node"] as Node3D).queue_free()
		_da.erase(_ziel["id"])
	_extra.assign(_extra.filter(func(z: Dictionary) -> bool: return _da.has(z["id"])))
	if not ZIELE.has(_ziel):
		_extra.append(_ziel)
	_ware = _make(_wunsch["art"], _wunsch["trinken"])
	_wunsch = {}
	_t = 1.2


func _pick() -> bool:
	if guests == null or guests._level < 1.0:                # Gewitter, Schnee, Nacht: niemand bestellt
		return false
	var leer: Array = []
	var frei: Array = []
	for z: Dictionary in ZIELE + _extra:
		if test_ziel != "" and z["id"] != test_ziel:
			continue
		if _da.has(z["id"]):
			if _da[z["id"]]["leer"]:
				leer.append(z)
		elif not z in _extra and (test_ziel != "" or not z["id"] in _letzte) and (not z.has("gaeste") or not _leute(z).is_empty()):
			frei.append(z)
	_raeumen = not leer.is_empty() and (frei.is_empty() or randf() < 0.45)
	var aus := leer if _raeumen else frei
	if aus.is_empty():
		return false
	_ziel = aus.pick_random()
	_letzte.append(_ziel["id"])
	if _letzte.size() > 3:
		_letzte.pop_front()
	return true


# ---------------------------------------------------------------- Ablauf

func step(delta: float, me: Vector3) -> void:
	if guests == null:
		for c in people.walk.get_children():
			if c is BeachGuests:
				guests = c
	var fig: Node3D = s["fig"]
	_t -= delta
	_essen(delta)
	match phase:
		"holen":                              # steht im Shop am Tresen, Rücken zur Tür, und nimmt die Bestellung entgegen
			_stand(delta)
			fig.rotation.y = lerp_angle(fig.rotation.y, _yaw_to(fig.position, Vector3(TUER.x + 1.0, 0.0, TUER.y + 0.2)), 1.0 - exp(-4.0 * delta))
			if not _wunsch.is_empty() and _ziel.is_empty():
				_annehmen()
			elif _t < 1.2 and _ziel.is_empty():
				if not _pick():
					_t = 6.0
				elif not _raeumen:
					var arten := ["flammkuchen", "pizza", "tablett", "tablett"]
					_ware = _make(_ziel.get("nur", arten.pick_random()))
				elif _da[_ziel["id"]]["art"] == "tablett":
					_ware = {"node": Node3D.new(), "art": "tablett", "teile": [] as Array[Node3D]}
					add_child(_ware["node"])
					(_ware["node"] as Node3D).add_child(BeachGuests.ding("tablett"))
			if _t <= 0.0 and not _ziel.is_empty():
				_way.assign([VOR] + (_ziel["way"] as Array))
				_i = 0
				phase = "hin"
				print("AVA ", "räumt ab: " if _raeumen else "bringt %s: " % _ware["art"], _ziel["id"])
		"hin":
			if _walk(delta, me):
				phase = "geben"
				_t = 0.0
				_arm_t = 0.0
				_glas = -1
				_steht = Vector3.INF
		"geben":
			_stand(delta)
			var at := _platz()
			fig.rotation.y = lerp_angle(fig.rotation.y, _yaw_to(fig.position, at), 1.0 - exp(-5.0 * delta))
			_arm_t += delta
			if _umsetzen():
				phase = "plausch"
				print("AVA stellt hin: ", _ziel["id"])
				_t = randf_range(1.8, 3.5)
				for g in _leute(_ziel):
					g.watch = fig.position + Vector3(0.0, 1.55, 0.0)
		"plausch":
			_stand(delta)
			var wer := _leute(_ziel)
			if not wer.is_empty():
				fig.rotation.y = lerp_angle(fig.rotation.y, _yaw_to(fig.position, wer[0].position), 1.0 - exp(-3.0 * delta))
			elif _fuer_mich:
				fig.rotation.y = lerp_angle(fig.rotation.y, _yaw_to(fig.position, me), 1.0 - exp(-3.0 * delta))
			if _t <= 0.0:
				for g in wer:
					g.watch = Vector3.INF
				if _fuer_mich:
					_fuer_mich = false
					people.walk.acts.serve(_ziel, _da.get(_ziel["id"], {}))
				if not _raeumen:
					_nehmen(wer)
				_way.reverse()
				_way.append(TUER)
				_i = 1
				phase = "zurueck"
		"zurueck":
			if _walk(delta, me):
				phase = "holen"
				_t = randf_range(4.0, 8.0)
				_ziel = {}
				if not _ware.is_empty():
					(_ware["node"] as Node3D).queue_free()
					_ware = {}
				if _leer_tablett:
					_leer_tablett.queue_free()
					_leer_tablett = null
	_carry = move_toward(_carry, 1.0 if not _ware.is_empty() else 0.0, delta * 2.2)


func _stand(delta: float) -> void:
	s["v"] = move_toward(s["v"], 0.0, delta * 5.0)


static func _yaw_to(from: Vector3, to: Vector3) -> float:
	return atan2(to.x - from.x, to.z - from.z)


## Wo das Essen steht: Höhe aus den Netzen (Tischplatte, Bank, Steg, Sand).
## Beim Bringen so nah an der Kante, wie Brett und Tablett es zulassen, damit die Hände hinkommen; beim Abräumen dort, wo es steht.
func _platz() -> Vector3:
	if _steht != Vector3.INF:
		return _steht
	if _raeumen and _da.has(_ziel["id"]):
		_steht = _da[_ziel["id"]]["at"]
		return _steht
	var at: Vector2 = _ziel["at"]
	var here: Vector3 = (s["fig"] as Node3D).position
	var h := _ray(at.x, at.y, here.y + 1.25, here.y)
	var from := Vector2(here.x, here.z)
	var dist := from.distance_to(at)
	var dir := (at - from) / dist
	var best := dist
	var least := 0.60 if h - here.y < 0.2 else 0.45
	while best - 0.03 > least:
		var p := from + dir * (best - 0.03 - 0.23)
		if absf(_ray(p.x, p.y, here.y + 1.25, here.y) - h) > 0.05:
			break
		best -= 0.03
	var q := from + dir * best
	_steht = Vector3(q.x, _ray(q.x, q.y, here.y + 1.25, here.y), q.y)
	return _steht


func _ray(x: float, z: float, from_y: float, other: float) -> float:
	var ex: Array[RID] = [(s["fig"] as AnimatableBody3D).get_rid(), people.walk._body.get_rid()]
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z), Vector3(x, from_y - 2.4, z), BeachWalk.LAYER, ex)
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	return other if r.is_empty() else float(r.position.y)


## Bücken bzw. Hocken, je nachdem wie tief der Platz liegt (0 Tisch … 1 Boden).
func _tief() -> float:
	return clampf(1.0 - (_platz().y - (s["fig"] as Node3D).position.y) / 0.7, 0.0, 1.0)


## Brett hinstellen / Gläser einzeln vom Tablett nehmen, beim Abräumen umgekehrt. true = fertig
func _umsetzen() -> bool:
	var id: String = _ziel["id"]
	var ganz := PUT
	if _ist_tablett():
		if _ziel_gl.is_empty():
			_ziel_gl.assign((_da[id] if _raeumen else _ware)["teile"])
		ganz = GLASS * _ziel_gl.size()
		_glas = clampi(int((_arm_t - 0.5) / GLASS), 0, _ziel_gl.size() - 1)
		var u := clampf((_arm_t - 0.5) / GLASS - _glas, 0.0, 1.0)
		var node: Node3D = _ware["node"]
		for i in _ziel_gl.size():
			var g := _ziel_gl[i]
			var dort := Transform3D(Basis(Vector3.UP, i * 1.3), _platz() + _slot_welt(i))
			var hier := node.global_transform * Transform3D(Basis.IDENTITY, Vector3(SLOTS[i].x, 0.004, SLOTS[i].y))
			hier.basis = Basis(Vector3.UP, (s["fig"] as Node3D).rotation.y)
			var a := dort if _raeumen else hier
			var b := hier if _raeumen else dort
			var k := 1.0 if i < _glas or _arm_t > ganz + 0.5 else (smoothstep(0.22, 0.74, u) if i == _glas and _arm_t > 0.5 else 0.0)
			var xf := a.interpolate_with(b, k)
			xf.origin.y += 0.14 * sin(PI * k)
			g.global_transform = xf
		_down = move_toward(_down, _tief() if _arm_t < ganz + 0.5 else 0.0, get_process_delta_time() * 1.8)
		if _arm_t < ganz + 1.2:
			return false
		if _raeumen:
			for i in _ziel_gl.size():
				var g := _ziel_gl[i]
				g.reparent(node)
				g.position = Vector3(SLOTS[i].x, 0.004, SLOTS[i].y)
			(_da[id]["node"] as Node3D).queue_free()
			_da.erase(id)
		else:
			var halter := Node3D.new()
			add_child(halter)
			for g in _ziel_gl:
				g.reparent(halter)
			_da[id] = {"node": halter, "art": "tablett", "teile": _ziel_gl.duplicate(), "leer": false, "at": _platz(), "t": randf_range(LEER.x, LEER.y)}
			_leer_tablett = node                          # leeres Tablett unter den Arm
			_ware = {}
		_ziel_gl.clear()
		return true
	# Brett
	if _raeumen and _da.has(id) and _arm_t > ganz * 0.55:                 # zugreifen
		_ware = _da[id]
		_da.erase(id)
		_ab_brett = (_ware["node"] as Node3D).global_transform
	elif not _raeumen and not _ware.is_empty() and _arm_t > ganz * 0.62:  # loslassen
		_ware["leer"] = false
		_ware["at"] = _platz()
		_ware["t"] = randf_range(BISS.x, BISS.y)
		_da[id] = _ware
		_ware = {}
	_down = move_toward(_down, _tief() if _arm_t < ganz * (0.72 if _raeumen else 0.64) else 0.0, get_process_delta_time() * 1.8)
	return _arm_t > ganz + 0.9


var _ziel_gl: Array[Node3D] = []
var _ab_brett := Transform3D.IDENTITY


func _slot_welt(i: int) -> Vector3:
	var p: Vector2 = SLOTS[i] * 1.15
	return Vector3(p.x, 0.0, p.y)


## Ein Gast nimmt sich ein Stück bzw. ein Glas.
func _nehmen(wer: Array[BeachGuest]) -> void:
	if wer.is_empty() or not _da.has(_ziel["id"]):
		return
	var w: Dictionary = _da[_ziel["id"]]
	var teile: Array[Node3D] = w["teile"]
	for g in wer:
		if teile.size() < 2 or not g.kann_nehmen():
			continue
		var t: Node3D = teile.pop_back()
		if w["art"] == "tablett":
			g.nimm("trinken", t.get_meta("id"), 75.0)
		else:
			g.nimm("essen", "pizzastueck" if w["art"] == "pizza" else "flammstueck", 40.0)
		t.queue_free()


## Was abgestellt ist, wird nach und nach weniger; geht der Gast (Wetter), ist es gleich leer.
func _essen(delta: float) -> void:
	for id: String in _da:
		var w: Dictionary = _da[id]
		if w["leer"]:
			continue
		w["t"] = float(w["t"]) - delta
		if float(w["t"]) > 0.0:
			continue
		var teile: Array[Node3D] = w["teile"]
		if w["art"] == "tablett":
			for g in teile:
				if g.has_node("inhalt") and g.get_child_count() > 1:
					g.get_node("inhalt").hide()
			w["leer"] = true
		else:
			if not teile.is_empty():
				(teile.pop_back() as Node3D).queue_free()
			w["t"] = randf_range(BISS.x, BISS.y)
			w["leer"] = teile.is_empty()


# ---------------------------------------------------------------- Gehen

## Enge Stellen (Tür, T2-Eingang, T1-Treppe): nicht ausweichen, nur warten.
static func _eng(p: Vector2) -> bool:
	return (p.x > 28.0 and p.y > 23.0) or (p.x < 9.0 and p.y < 0.6) or (p.x > 28.0 and p.y < -5.0)


## Einen Schritt auf dem Weg; true = am Ende angekommen.
func _walk(delta: float, me: Vector3) -> bool:
	var fig: Node3D = s["fig"]
	var here := Vector2(fig.position.x, fig.position.z)
	while _i < _way.size() and here.distance_to(_way[_i]) < (0.16 if _i == _way.size() - 1 else 0.38):
		_i += 1
	if _i >= _way.size():
		return true
	var to := _way[_i] - here
	var eng := _eng(here)
	var want := 1.0 if eng or not _ware.is_empty() and _ware["art"] == "tablett" else 1.3
	if _i == _way.size() - 1:
		want = minf(want, 0.25 + to.length() * 1.2)
	var rate := 5.0
	var dir := to.normalized()
	var ahead := Vector2(sin(fig.rotation.y), cos(fig.rotation.y))
	var nah: Array[Vector2] = []
	for o: Vector3 in _andere(me):
		var gap := Vector2(o.x, o.z) - here
		if absf(o.y - fig.position.y) > 1.2 or gap.length() > 2.4:
			continue
		if not eng:
			nah.append(gap)
		elif gap.dot(dir) > 0.0 and gap.length() < 0.85 and absf(gap.cross(dir)) < 0.45:
			want = 0.0                                     # in der Enge warten
	if not nah.is_empty():                                 # wer im Weg ist: in der nächsten freien Richtung vorbei
		var weit := minf(1.5, to.length())
		if _frei(nah, dir, weit) < PLATZ:
			to = freie_richtung(nah, dir, weit, _seite)
			_seite = signf(dir.cross(to))
			rate = 7.0
	want *= _vorlassen(here, ahead, delta)
	_stuck = _stuck + delta if want == 0.0 else 0.0
	if _stuck > 6.0:                                       # jemand steht dauerhaft in der Enge: vorbeidrücken
		want = 0.5
	want *= clampf(0.15 + to.normalized().dot(ahead) * 1.1, 0.1, 1.0)
	s["v"] = move_toward(s["v"], want, delta * (2.5 if want > float(s["v"]) else 5.0))
	fig.rotation.y = lerp_angle(fig.rotation.y, atan2(to.x, to.y), 1.0 - exp(-rate * delta))
	ahead = Vector2(sin(fig.rotation.y), cos(fig.rotation.y))
	var p := here + ahead * float(s["v"]) * delta
	var you := Vector2(me.x, me.z)
	if p.distance_to(you) < 0.45 and absf(me.y - fig.position.y) < 1.5 and p.distance_to(you) < here.distance_to(you):
		return false
	# Höhe: Boden, Terrasse, Stege, Treppenstufen (kurz vorausgetastet, damit der Fuß nicht in der Stufe steckt)
	var y := fig.position.y
	var best := -INF
	for k: float in [0.0, 0.16, -0.10]:
		var h := _ray(p.x + ahead.x * k, p.y + ahead.y * k, y + 0.7, y)
		if absf(h - y) < 0.55:
			best = maxf(best, h)
	fig.position = Vector3(p.x, y if best == -INF else lerpf(y, best, 1.0 - exp(-12.0 * delta)), p.y)
	return false


## Nächste Richtung neben dir, in der man an allen vorbeikommt (nah = Lage der anderen von hier aus, seite = bisherige Seite).
static func freie_richtung(nah: Array[Vector2], dir: Vector2, weit: float, seite: float) -> Vector2:
	var best := -INF
	var wahl := dir
	for a: float in [0.35, 0.7, 1.05, 1.4, 1.75, 2.1, 2.5]:
		for si: float in [seite, -seite]:
			var r := dir.rotated(a * si)
			var c := minf(_frei(nah, r, weit), PLATZ) - a * 0.02 - (0.05 if si != seite else 0.0)
			if c > best + 0.001:
				best = c
				wahl = r
	return wahl


## Kleinster Abstand zu anderen auf dem nächsten Stück in Richtung dir.
static func _frei(nah: Array[Vector2], dir: Vector2, weit: float) -> float:
	var out := INF
	for p in nah:
		out = minf(out, (p - dir * clampf(p.dot(dir), 0.25, maxf(weit, 0.25))).length())
	return out


## Wer schnell quer kommt (Schnelli rennt): 0 = stehen bleiben und vorbeilassen, wenn das reicht, sonst 1 = zügig weiter.
func _vorlassen(here: Vector2, ahead: Vector2, delta: float) -> float:
	var out := 1.0
	var wer: Array[Node3D] = []
	for o: Dictionary in people._all:
		if o != s:
			wer.append(o["fig"])
	if guests:
		for e: Dictionary in guests._all:
			if (e["g"] as BeachGuest).visible and (e["d"].has("way") or e["d"].has("folgt")):
				wer.append(e["g"])
	for o in wer:
		var p := Vector2(o.position.x, o.position.z)
		var v := (p - (_vorher.get(o, p) as Vector2)) / maxf(delta, 0.001)
		_vorher[o] = p
		if v.length() < 0.6 or v.length() > 8.0 or p.distance_to(here) > 6.0:
			continue
		if _naechste(p - here, v - ahead * 1.1) < 0.9 and _naechste(p - here, v) > 0.55:
			out = 0.0
	return out


## Kleinster Abstand in den nächsten 1,6 s bei Lage p und Tempo v zueinander.
static func _naechste(p: Vector2, v: Vector2) -> float:
	return (p + v * clampf(-p.dot(v) / maxf(v.length_squared(), 0.01), 0.0, 1.6)).length()


func _andere(me: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = [me]
	for o: Dictionary in people._all:
		if o != s:
			out.append((o["fig"] as Node3D).position)
	if guests:
		for e: Dictionary in guests._all:
			var g: BeachGuest = e["g"]
			if g.visible and (e["d"].has("way") or e["d"].has("folgt") or e["d"].has("ball")):
				out.append(g.position)
				if e["d"].get("wagen", false):
					out.append(g.position + g.basis.z * 0.95)
	return out


# ---------------------------------------------------------------- Haltung

## Nach StandPose und Gang: bücken, Brett bzw. Tablett in die Hände.
func pose(rig: HumanRig) -> void:
	var fig: Node3D = s["fig"]
	var g := fig.global_transform.orthonormalized()
	if _down > 0.0:
		_bend(rig, smoothstep(0.0, 1.0, _down))
	if phase == "geben":                                   # vorbeugen, bis die Arme hinreichen
		var ende := PUT * 0.75 if not _ist_tablett() else 0.5 + GLASS * _ziel_gl.size()
		var w := smoothstep(0.1, 0.8, _arm_t) * (1.0 - smoothstep(ende, ende + 0.8, _arm_t))
		var snap := rig.snapshot()
		var ziel := _sk(rig, _platz() + Vector3(0.0, 0.09, 0.0))
		var need := 0.0 if _tief() > 0.6 else 0.2
		while need < (0.45 if _tief() > 0.6 else 1.1):
			rig.bend_spine(Quaternion(Vector3.RIGHT, need))
			var weit := rig.global_pose("upperarm_r").origin.distance_to(ziel)
			rig.blend_from(snap, 1.0)
			if weit < ARM:
				break
			need += 0.08
		_beuge = need if _arm_t < 0.1 else move_toward(_beuge, need, get_process_delta_time() * 1.5)
		rig.bend_spine(Quaternion(Vector3.RIGHT, _beuge * w))
	var mid := (rig.global_pose("upperarm_l").origin + rig.global_pose("upperarm_r").origin) * 0.5
	var chest := g.affine_inverse() * (rig.skeleton.global_transform * mid)
	if _leer_tablett:                                      # leeres Tablett hängt links am Körper
		var hand := chest + Vector3(0.265, -0.50, 0.02)
		_leer_tablett.global_transform = g * Transform3D(Basis(Vector3.BACK, PI * 0.5 - 0.10), hand + Vector3(0.0, -0.02, 0.0))
		rig.arm("l", _sk(rig, g * (hand + Vector3(0.045, 0.07, 0.0))), _sk(rig, g * (chest + Vector3(0.8, -0.3, -0.6))))
		rig.lay_hand("l", _dir(rig, g, Vector3(-0.1, -1.0, 0.1)), _dir(rig, g, Vector3(-1.0, 0.0, 0.0)), 0.3)
	var gehen_brett := phase == "geben" and not _ist_tablett()
	if _carry <= 0.0 and not gehen_brett:
		return
	if _ist_tablett():
		_pose_tray(rig, g, chest)
	else:
		_pose_board(rig, g, chest)


## Hand für einen Fistbump: rechts, solange sie nichts hinstellt und kein Holzbrett trägt (das braucht beide Hände); sonst "".
func freie_hand() -> String:
	return "r" if phase not in ["geben", "plausch"] and (_ware.is_empty() or _ist_tablett()) and _down <= 0.0 else ""


func _ist_tablett() -> bool:
	if not _ware.is_empty():
		return _ware["art"] == "tablett"
	return _raeumen and not _ziel.is_empty() and _da.has(_ziel["id"]) and _da[_ziel["id"]]["art"] == "tablett"


func _sk(rig: HumanRig, world: Vector3) -> Vector3:
	return rig.to_skel(world)


func _dir(rig: HumanRig, g: Transform3D, d: Vector3) -> Vector3:
	return (rig.skeleton.global_basis.orthonormalized().inverse() * (g.basis * d)).normalized()


## In die Hocke: Füße bleiben stehen, ein Knie tiefer, Rücken nach vorn.
func _bend(rig: HumanRig, w: float) -> void:
	var feet := {}
	for side: String in ["l", "r"]:
		feet[side] = rig.global_pose("foot_" + side)
	var pel := rig.global_pose("pelvis").origin
	var rest := rig.rest_global("pelvis").origin.y
	rig.set_pelvis(Vector3(pel.x, lerpf(pel.y, rest * 0.42, w), pel.z - 0.12 * w), Basis(Vector3.RIGHT, 0.30 * w))
	rig.bend_spine(Quaternion(Vector3.RIGHT, 0.50 * w))
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		var f: Transform3D = feet[side]
		var at := f.origin + Vector3(sx * 0.03, 0.05 if side == "r" else 0.0, 0.10 if side == "l" else -0.14) * w
		rig.leg(side, at, Vector3(sx * 0.35, 0.55, 2.0))
		rig.set_end_basis("foot_" + side, Basis(Vector3.RIGHT, 0.55 * w if side == "r" else 0.0) * f.basis)


## Brett: rechte Hand am Griff, linke Hand flach darunter.
func _pose_board(rig: HumanRig, g: Transform3D, chest: Vector3) -> void:
	var tragen := g * Transform3D(Basis(Vector3.UP, -PI * 0.5 - 0.25), chest + Vector3(0.10, -0.30, 0.40))
	var xf := tragen
	var hands := smoothstep(0.0, 1.0, _carry)
	if phase == "geben":
		var u := _arm_t / PUT
		var platz := Transform3D(tragen.basis, _platz() + Vector3(0.0, 0.004, 0.0))
		if _raeumen:
			if not _ware.is_empty():
				xf = _ab_brett.interpolate_with(tragen, smoothstep(0.60, 1.30, u))
			else:
				xf = (_da[_ziel["id"]]["node"] as Node3D).global_transform if _da.has(_ziel["id"]) else platz
			hands = smoothstep(0.1, 0.5, u)
		else:
			xf = tragen.interpolate_with(platz, smoothstep(0.12, 0.60, u))
			hands = 1.0 - smoothstep(0.62, 1.0, u)
			if _ware.is_empty() and _da.has(_ziel["id"]):
				xf = (_da[_ziel["id"]]["node"] as Node3D).global_transform
	if not _ware.is_empty():
		(_ware["node"] as Node3D).global_transform = xf
	if hands <= 0.0:
		return
	var from := rig.snapshot()
	var pole_y := -0.6
	var stiel := (xf.basis * Vector3(0.0, 0.0, 1.0)).normalized()
	rig.grip("r", _sk(rig, xf * Vector3(0.0, 0.004, 0.262)), _dir(rig, Transform3D.IDENTITY, stiel) * -1.0, _sk(rig, g * (chest + Vector3(-0.55, pole_y, -0.25))))
	rig.arm("l", _sk(rig, xf * Vector3(0.0, 0.0, -0.10) + g.basis * Vector3(0.03, -0.066, -0.09)), _sk(rig, g * (chest + Vector3(0.55, pole_y, -0.15))))
	rig.lay_hand("l", _dir(rig, g, Vector3(-0.35, -0.10, 1.0)), _dir(rig, g, Vector3(0.0, 1.0, 0.1)), 0.0)
	rig.blend_from(from, 1.0 - hands)


## Tablett auf der linken Hand neben der Schulter, rechts wird umgesetzt.
func _pose_tray(rig: HumanRig, g: Transform3D, chest: Vector3) -> void:
	if _ware.is_empty():
		return
	var node: Node3D = _ware["node"]
	var at := chest + Vector3(0.24, -0.17, 0.33)
	node.global_transform = g * Transform3D(Basis.IDENTITY, at)
	var from := rig.snapshot()
	rig.arm("l", _sk(rig, g * (at + Vector3(0.03, -0.070, -0.085))), _sk(rig, g * (chest + Vector3(0.55, -0.9, -0.1))))
	rig.lay_hand("l", _dir(rig, g, Vector3(-0.15, -0.10, 1.0)), _dir(rig, g, Vector3(0.0, 1.0, 0.1)), 0.0)
	rig.blend_from(from, 1.0 - smoothstep(0.0, 1.0, _carry))
	if phase != "geben" or _glas < 0 or _ziel_gl.is_empty():
		return
	var ende := 0.5 + GLASS * _ziel_gl.size()
	var w := smoothstep(0.15, 0.6, _arm_t) * (1.0 - smoothstep(ende - 0.15, ende + 0.4, _arm_t))
	if w <= 0.0:
		return
	# Hand: am Glas, solange es wandert; danach hinüber zum nächsten
	var u := clampf((_arm_t - 0.5) / GLASS - _glas, 0.0, 1.0)
	var here := _griff(_glas)
	var goal := here
	if _glas + 1 < _ziel_gl.size():
		goal = here.lerp(_griff(_glas + 1), smoothstep(0.80, 1.0, u))
	from = rig.snapshot()
	rig.grip("r", _sk(rig, goal), _dir(rig, g, Vector3.UP), _sk(rig, g * (chest + Vector3(-0.6, -0.7, -0.2))))
	rig.blend_from(from, 1.0 - w)


func _griff(i: int) -> Vector3:
	var gl := _ziel_gl[i]
	return gl.global_position + Vector3(0.0, HALTEN[gl.get_meta("id")], 0.0)


## Wohin sie beim Hinstellen schaut (Welt) oder INF.
func blick() -> Vector3:
	return _platz() + Vector3(0.0, 0.1, 0.0) if phase == "geben" else Vector3.INF
