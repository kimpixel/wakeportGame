class_name BeachActions
extends Node
## Aktionen zu Fuß am Strand (nur Strand-Modus, BeachWalk baut es in enter() und ruft step/move/pose auf). Taste Alt, Gamepad Dreieck,
## Handy AKTION – die Aktion „use“. Was gerade möglich ist, steht unten im Bild; genommen wird, was nah ist und wohin die Figur schaut:
##  * setzen auf freie Stühle, Bänke, Picknicktische (Möbel aus dem Blender-Master), die Bänke an T1 und T2 (BENCHES) und die Toiletten;
##    Blick nach vorn, Kamera nah dahinter; aufstehen mit derselben Taste oder einfach loslaufen
##  * Türen der Toiletten und des Pissoirs auf und zu (BeachDoors)
##  * Leihbrett nehmen, unter dem Arm tragen, irgendwo ablegen oder zurückstellen; beim Verlassen des Strands liegt alles wieder am Platz
##  * mit dem Brett auf einem Startsteg: Runde an diesem Terminal starten, mit Brett, Helm und Weste, die man gerade hat
##  * im Sitzen bei Ava bestellen (MENU, ←/→ wählen): feste Plätze AvaService.ZIELE, sonst sucht _route ihr einen Weg zum Stuhl
##  * an die Kante der Stege setzen (_edge findet jede Kante über Wasser), auf ein freies Handtuch legen (dort und auf der Toilette: BeachDream), den Hund streicheln
##  * Helme und Westen, die am Strand liegen, anziehen; in der Umkleide im Shop (CABIN) die eigene Ausrüstung an- und ausziehen
##  * Duschen neben dem Shop
##  * auf ein Leih-SUP steigen und über den See paddeln (BeachSupRide), mit dem roten Boot fahren (BeachBoatRide)
## Die Haltungen kommen von den Badegästen (BeachGuest: _sit_chair, _act("brett")). Test: --hold=use@3-3.2, --strand-sitze (Liste).

const REACH := 1.25                  # m bis zum Sitz
const REACH_DOOR := 1.35
const REACH_BOARD := 1.45
const WALK_IN := 1.5                 # m/s auf dem kurzen Weg zum Sitz
const TURN := 6.0                    # rad/s umdrehen vor dem Sitz
const CAM := 1.5                     # m Kamera-Abstand im Sitzen
const CAM_MIN := 1.0
const EYE := 0.92                    # Blickpunkt der Kamera über der Sitzfläche (knapp über dem Kopf)

## Feste Bänke (Teil der Hütten): Hütte, Wandlinie von/bis (a, d), Richtung in den Raum. Zahlen wie bank(…) in build_starthaus_t2.py bzw. build_t1.py
const BENCHES := [
	["T2", Vector2(1.38, 2.18), Vector2(4.62, 2.18), Vector2(0, -1)], ["T2", Vector2(1.33, 2.26), Vector2(1.33, 5.26), Vector2(-1, 0)],
	["T2", Vector2(1.46, 2.25), Vector2(4.50, 2.25), Vector2(0, 1)], ["T2", Vector2(1.40, 2.78), Vector2(1.40, 4.73), Vector2(1, 0)],
	["T2", Vector2(1.46, 5.26), Vector2(4.80, 5.26), Vector2(0, -1)],
	["T1", Vector2(0.95, 3.90), Vector2(4.30, 3.94), Vector2(0, -1)], ["T1", Vector2(4.39, 4.01), Vector2(5.16, 2.65), Vector2(-0.870, -0.493)],
	["T1", Vector2(0.54, 2.58), Vector2(0.70, 3.87), Vector2(0.99, -0.11)], ["T1", Vector2(1.75, 1.33), Vector2(4.50, 1.36), Vector2(0, 1)],
	["T1", Vector2(0.75, 1.20), Vector2(3.60, 1.22), Vector2(0, -1)]]
## Karte bei Ava: Name, Art (AvaService._make), Getränk
const MENU := [["Pizza", "pizza", ""], ["Flammkuchen", "flammkuchen", ""], ["Bier", "tablett", "bier"], ["Limo", "tablett", "limo"], ["Spritz", "tablett", "spritz"], ["Hugo", "tablett", "hugo"]]  # i18n
const CABIN := Vector2(6.95, 3.35)              # Umkleide im Shop (Hauskoordinaten, build_shop_innen.py rechts())
const SHOWER_X := [-1.0, 0.62]                  # Duschsäulen (build_zugang.py dusche())
const SHOWER_TIME := 25.0                       # s, dann geht sie von selbst aus
const T1_HOUSE := [29.50, 5.75, 36.6, 4.0]      # HAUS und Bodenhöhe F in build_t1.py

enum {FREE, GO, SIT, UP}

var state := FREE
var board: Wakeboard                 # wird gerade getragen (das Original, unsichtbar)
var _walk: BeachWalk
var _doors: BeachDoors
var _seats: Array[Dictionary] = []   # {pos, yaw, seat, feet, lean, boden, tisch}
var _poser: BeachGuest
var _home_in := {}                   # Wakeboard -> Knoten, an dem es da hängt
var _home := {}                      # Wakeboard -> Platz am Anfang
var _shapes := {}                    # Wakeboard -> Kollision
var _pick := {}                      # was die Taste gerade täte: {kind, text, …}
var _look_t := 0.0
var _armed := false
var _pad_used := false
var _panel: PanelContainer
var _key: Label
var _text: Label
var _seat := {}                      # Sitz, auf dem man sitzt
var _t := 0.0
var _w := 0.0                        # Anteil der Sitzhaltung
var _wb := 0.0                       # Anteil „Brett unterm Arm“
var _from := Vector3.ZERO            # dort stand man (sicher frei)
var _path: Array[Vector3] = []       # Weg vom Platz, an dem man stand, bis vor den Sitz (rückwärts beim Aufstehen)
var _way: Array[Vector3] = []        # derselbe Weg, bleibt für den Rückweg
var _turned := false                 # steht vor dem Sitz, Rücken dazu
var _move: SitMotion
var _k := 0.0                        # Fortschritt der Bewegung (0..1)
var _ready := false                  # Bahn der Bewegung ist aufgestellt
var _dist0 := 0.0                    # Kamera-Abstand vorher
var _neutral := false                # Stick war seit dem Setzen einmal losgelassen
var _check := 0.0
var _worn := {}                      # "helm"/"weste" -> geliehenes Teil, das man gerade trägt (am Platz unsichtbar)
var _menu := -1                      # Karte offen: gewählter Eintrag
var _order := {}                     # Ziel für Ava an diesem Platz, {} = hier bringt sie nichts
var _waiting := false                # bestellt, noch nicht da
var _snack := {}                     # was man gerade isst oder trinkt: {act, ding, t}
var _orders := 0
var _service: AvaService
var _showers: Array[Dictionary] = [] # {head, stand, water, drops, sound, t}
var _wash := 0.0
var _fade: ColorRect
var _hinted := false
var sup: BeachSupRide
var boat: BeachBoatRide
var dream: BeachDream


func setup(walk: BeachWalk, doors: BeachDoors, shapes: Dictionary) -> void:
	_walk = walk
	_doors = doors
	_shapes = shapes
	_poser = BeachGuest.new()
	add_child(_poser)
	for root: Node in [walk.game.beach, walk] + FloatDock.docks:
		for c in root.get_children():
			if c is Wakeboard:
				_home[c] = (c as Wakeboard).transform
				_home_in[c] = root
	sup = BeachSupRide.new()
	add_child(sup)
	sup.setup(walk)
	boat = BeachBoatRide.new()
	add_child(boat)
	boat.setup(walk)
	_collect_seats()
	for it: Dictionary in BeachProps.items("dusche"):
		var xf := BeachProps.place(it)
		for x: float in SHOWER_X:
			_showers.append({"head": xf * Vector3(x, 2.60, 0.60), "stand": xf * Vector3(x, 0.44, 0.70), "t": 0.0})
	_build_panel()
	dream = BeachDream.new()                         # nach _build_panel: die Augenlider liegen über allem
	add_child(dream)
	dream.setup(walk)
	if "--strand-sitze" in OS.get_cmdline_user_args():
		_test_seats.call_deferred()


## Strand verlassen: alle Bretter wieder an ihren Platz.
func restore() -> void:
	dream.reset()
	sup.reset()
	boat.reset()
	for b: Variant in _home:
		if is_instance_valid(b):
			_set_board(b, _home[b])
			(b as Wakeboard).visible = true
	board = null
	for k: String in _worn:
		if is_instance_valid(_worn[k]):
			(_worn[k] as Node3D).visible = true
	_worn.clear()
	if _walk.game.touch_pad:
		(_walk.game.touch_pad as TouchPad).set_use(false)


## Sitzt man oder ist auf dem Weg dahin bzw. davon weg? Dann steht die normale Bewegung still.
func busy() -> bool:
	return state != FREE or sup.active() or boat.active()


## Sofort wieder normal stehen (R).
func cancel() -> void:
	dream.reset()
	sup.reset()
	boat.reset()
	if state != FREE:
		_walk._dist = _dist0
		_leave_seat()
	state = FREE
	_w = 0.0
	if _walk._fig:
		_walk._fig.rotation.x = 0.0


## Blickpunkt der Kamera über den Füßen.
func eye() -> float:
	if boat.active():
		return boat.eye()
	return lerpf(BeachWalk.EYE, float(_seat.get("eye", float(_seat.get("seat", 0.44)) + EYE)), smoothstep(0.0, 1.0, _w)) if _w > 0.0 else BeachWalk.EYE


func cam_min() -> float:
	return CAM_MIN if state == SIT else BeachWalk.CAM_MIN


# ---------------------------------------------------------------- Sitzplätze

func _collect_seats() -> void:
	var guests := _walk.guests
	if guests:
		for kind: String in ["holzstuhl", "picknicktisch", "plastikstuhl", "sitzbank", "feier"]:
			for it: Dictionary in BeachProps.items(kind):
				var model := str(it["model"])
				var places: Array = [[0.0, 1]]
				if model == "picknicktisch":
					places = [[-0.37, 1], [0.37, 1], [-0.37, -1], [0.37, -1]]
				elif kind == "feier":
					if not model.begins_with("festbank"):
						continue
					places = [[-0.62, 1], [0.0, 1], [0.62, 1]]
				elif kind == "sitzbank":
					places = [[-0.24, 1], [0.24, 1]]
				elif model.begins_with("Bank_"):
					places = [[-0.33, 1], [0.33, 1]]
				elif not model.begins_with("Stuhl") and not model.begins_with("plastikstuhl"):
					continue
				for p: Array in places:
					var d := {"auf": [kind, it["x"], it["z"], p[0], p[1]]}
					var xf := guests._seat(d)
					d.erase("auf")
					d.merge({"pos": xf.origin, "yaw": xf.basis.get_euler().y, "tisch": model == "picknicktisch"})
					_seats.append(d)
	var hut := {}
	for it: Dictionary in BeachProps.items("starthaus_t2"):
		if it["model"] == "starthaus_t2":
			hut = it
	for b: Array in BENCHES:
		var p: Vector2 = b[1]
		var q: Vector2 = b[2]
		var out: Vector2 = (b[3] as Vector2).normalized()
		var n := maxi(1, floori((p.distance_to(q) - 0.2) / 0.62))
		for i in n:
			var c := p.lerp(q, (i + 0.5) / n) + out * 0.27
			var at := Vector3.ZERO
			var dir := Vector3.ZERO
			if b[0] == "T2":
				if hut.is_empty():
					continue
				var xf := BeachProps.place(hut)
				at = xf * Vector3(c.x - 3.8, 1.34, c.y - 3.5)
				dir = xf.basis * Vector3(out.x, 0.0, out.y)
			else:
				var cw := cos(deg_to_rad(T1_HOUSE[2]))
				var sw := sin(deg_to_rad(T1_HOUSE[2]))
				at = Vector3(T1_HOUSE[0] + c.x * cw + c.y * sw, T1_HOUSE[3], -(T1_HOUSE[1] + c.x * sw - c.y * cw))
				dir = Vector3(out.x * cw + out.y * sw, 0.0, -(out.x * sw - out.y * cw))
			_seats.append({"pos": at, "yaw": atan2(dir.x, dir.z), "seat": 0.455, "feet": 0.44, "lean": 0.08, "boden": 0.0})
	if _doors:
		for s in _doors.seats():
			s["wc"] = true                             # hierhin bringt Ava nichts
			_seats.append(s)


static func _dir(s: Dictionary) -> Vector3:
	return Vector3(sin(s["yaw"]), 0.0, cos(s["yaw"]))


## Sitzt dort jemand oder liegt etwas darauf?
func _taken(s: Dictionary) -> bool:
	var pos: Vector3 = s["pos"]
	for c in (_walk.game.ambient as Node).get_children():
		if c is Person and (c as Person).is_visible_in_tree() and (c as Person).global_position.distance_to(pos) < 0.55:
			return true
	if _walk.guests:
		if _walk.guests.vergeben(pos):                 # der Gast ist nur kurz weg bzw. kommt gerade wieder
			return true
		for g: Dictionary in _walk.guests._all:
			var n: Node3D = g["g"]
			if n.visible and Vector2(n.global_position.x - pos.x, n.global_position.z - pos.z).length() < 0.42:
				return true
	var ball := SphereShape3D.new()
	ball.radius = 0.08
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform.origin = pos + Vector3.UP * (float(s["seat"]) + 0.17) + _dir(s) * 0.06
	q.collision_mask = BeachWalk.LAYER
	return not _walk.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Freier Blick zwischen Figur und Ziel in Brusthöhe? Wände trennen, Möbel nicht.
func _open_way(to: Vector3) -> bool:
	var a := _walk._body.global_position + Vector3.UP * 1.2
	var q := PhysicsRayQueryParameters3D.create(a, Vector3(to.x, a.y, to.z), BeachWalk.LAYER)
	return _walk.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# ---------------------------------------------------------------- Auswahl

## Je näher und je mehr in Blickrichtung der Figur, desto kleiner.
func _rank(p: Vector3) -> float:
	var d := p - _walk._body.global_position
	d.y = 0.0
	var f := Vector3(sin(_walk._fig.rotation.y), 0.0, cos(_walk._fig.rotation.y))
	return d.length() + (1.0 - f.dot(d.normalized())) * 0.7 if d.length() > 0.15 else d.length()


func _find() -> Dictionary:
	if state == SIT:
		if _menu >= 0:
			return {"kind": "karte", "text": tr("Bestellen: %s") % ("←  " + tr(MENU[_menu][0]) + "  →")}
		if not _order.is_empty() and not _waiting and _snack.is_empty() and _ava() and _ava().offen():
			return {"kind": "bestellen", "text": tr("Bei Ava bestellen")}
		return {"kind": "auf", "text": tr("Aufstehen")}
	if sup.active():
		return {"kind": "absteigen", "text": tr("Absteigen")} if sup.can_land() else {}
	if boat.active():
		return {"kind": "aussteigen", "text": tr("Aussteigen")} if boat.can_land() else {}
	if state != FREE or _walk._air > 0.0 or _walk._prep >= 0.0:
		return {}
	var me := _walk._body.global_position
	var best := {}
	var rank := INF
	if _doors:
		for d in _doors.doors:
			var p: Vector3 = d["at"]
			if Vector2(p.x - me.x, p.z - me.z).length() < REACH_DOOR and absf(p.y - 1.0 - me.y) < 0.8 and _rank(p) < rank:
				rank = _rank(p)
				best = {"kind": "tuer", "tuer": d, "text": tr("Tür schließen") if d["open"] else tr("Tür öffnen")}
	for s in _showers:
		if _flat(s["stand"], me) < 0.75 and absf((s["stand"] as Vector3).y - me.y) < 0.4 and _flat(s["stand"], me) + 0.3 < rank:
			rank = _flat(s["stand"], me) + 0.3
			best = {"kind": "dusche", "dusche": s, "text": tr("Dusche abstellen") if float(s["t"]) > 0.0 else tr("Duschen")}
	if board:
		if not best.is_empty():
			return best
		var dock := _on_dock(me)
		if dock != "":
			return {"kind": "fahren", "dock": dock, "text": tr("Losfahren")}
		var home: Transform3D = _home[board]
		if home.origin.distance_to(me + Vector3.UP * 0.9) < 1.9:
			return {"kind": "zurueck", "text": tr("Brett zurückstellen")}
		return {"kind": "ablegen", "text": tr("Brett ablegen")}
	for s in _seats:
		var p: Vector3 = s["pos"]
		var to := me - p
		if absf(to.y) > 0.6 or Vector2(to.x, to.z).length() > REACH:
			continue
		var side := Vector3(to.x, 0.0, to.z).normalized().dot(_dir(s))
		var loose: bool = s.has("platte") and not s.get("tisch", false)      # Stuhl am Tisch: auch von hinten, die Figur geht außen herum
		if side > 0.4 if s.get("tisch", false) else (side < -0.2 and not loose):       # nicht durch Lehne, Wand oder Tisch
			continue
		var r := _rank(p)
		if r < rank and (loose or _open_way(p)) and not _taken(s):
			rank = r
			best = {"kind": "sitz", "sitz": s, "text": tr("Hinsetzen")}
	if _walk.guests:
		for s in _walk.guests._dogs:
			var n: Node3D = s["n"]
			if n.visible and _flat(n.position, me) < 1.3 and _rank(n.position) < rank:
				rank = _rank(n.position)
				best = {"kind": "sitz", "sitz": _by_dog(s, me), "text": tr("Hund streicheln")}
		for n in _walk.guests.towels:
			if n.visible and _flat(n.position, me) < 1.2 and _rank(n.position) < rank:
				rank = _rank(n.position)
				best = {"kind": "sitz", "sitz": _on_towel(n), "text": tr("Hinlegen")}
	var cabin := BeachWalk.house(CABIN.x, CABIN.y)
	if Vector2(me.x, me.z).distance_to(cabin) < 0.95 and absf(me.y - BeachWalk.DECK_Y) < 0.4 and rank > 0.9:
		rank = 0.9
		best = {"kind": "umziehen", "text": tr("Umziehen")}
	for kind: String in ["helm", "weste"]:
		for n: Node3D in get_tree().get_nodes_in_group("strand_" + kind):
			var p := n.global_position
			var mine: bool = _worn.get(kind) == n
			if _flat(p, me) > REACH or p.y < me.y - 0.4 or p.y > me.y + 2.1 or not (n.visible or mine):
				continue
			var r := _rank(p)
			if r < rank and _open_way(p.lerp(me, 0.3)):
				rank = r
				var text := ""
				if kind == "helm":
					text = tr("Helm zurücklegen") if mine else tr("Helm aufsetzen")
				else:
					text = tr("Weste zurücklegen") if mine else tr("Weste anziehen")
				best = {"kind": kind, "teil": n, "text": text}
	var view := Vector3(sin(_walk._yaw) * cos(_walk._pitch), sin(_walk._pitch), cos(_walk._yaw) * cos(_walk._pitch))
	var head := me + Vector3.UP * BeachWalk.EYE
	for b: Wakeboard in _home:
		var p := b.global_position
		if b.global_basis.z.y > 0.7 or b.global_basis.z.y < -0.7:
			p.y = me.y + 0.9                         # steht aufrecht
		if Vector2(p.x - me.x, p.z - me.z).length() > REACH_BOARD or p.y < me.y - 0.4 or p.y > me.y + 2.0:
			continue
		var r := _rank(p) + (1.0 - view.dot((p - head).normalized())) * 0.4      # am Ständer: das, wohin die Kamera schaut
		if r < rank and _open_way(p.lerp(me, 0.3)):
			rank = r
			best = {"kind": "brett", "brett": b, "text": tr("Brett nehmen")}
	if best.is_empty():
		var s := sup.near(me)
		if not s.is_empty():
			best = {"kind": "sup", "sup": s, "text": tr("SUP fahren")}
	if best.is_empty() and boat.near(me):
		best = {"kind": "boot", "text": tr("Boot fahren")}
	if best.is_empty():
		var s := _edge(me)
		if not s.is_empty() and not _taken(s):
			best = {"kind": "sitz", "sitz": s, "text": tr("An die Kante setzen")}
	return best


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _ava() -> AvaService:
	if _service == null and _walk.people:
		for p: Dictionary in _walk.people._all:
			if p.get("service") is AvaService:
				_service = p["service"]
	return _service


## Steht man auf einem der Startstege? "T1", "T2" oder "".
func _on_dock(me: Vector3) -> String:
	for t: String in _walk.game._start:
		var st: Dictionary = _walk.game._start[t]
		if (st["dock"] as Rect2).grow(0.2).has_point(Vector2(me.x, me.z)) and absf((st["pos"] as Vector3).y - me.y) < 0.35:
			return t
	return ""


## Platz neben dem Hund, auf der Seite, von der man kommt.
func _by_dog(s: Dictionary, me: Vector3) -> Dictionary:
	var dog: Vector3 = (s["n"] as Node3D).position
	var out := Vector3(me.x - dog.x, 0.0, me.z - dog.z).normalized()
	var p := dog + out * 0.62
	p.y = _walk._floor_at(p.x, p.z)
	return {"pos": p, "yaw": atan2(-out.x, -out.z), "hund": s, "eye": 1.15, "cam": 1.9}


## Auf dem Handtuch, Füße zum See, mit dem Hang geneigt.
func _on_towel(n: Node3D) -> Dictionary:
	var f := Vector3(sin(n.rotation.y), 0.0, cos(n.rotation.y))
	var a := n.position - f * 0.8
	var b := n.position + f * 0.8
	var slope := atan2(_walk._floor_at(a.x, a.z) - _walk._floor_at(b.x, b.z), 1.6)
	return {"pos": n.position + Vector3.UP * 0.01, "yaw": n.rotation.y, "liegt": true, "neigung": slope, "eye": 0.75, "cam": 2.3}


## Boden unter p auf der Höhe y? (Steg, nicht der Seegrund)
func _deck(p: Vector3, y: float) -> bool:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, y + 0.3, p.z), Vector3(p.x, y - 0.22, p.z), BeachWalk.LAYER)
	return not _walk.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Wie weit ist es von p in Richtung dir bis zur Kante? INF = keine bis 0,9 m.
func _to_edge(p: Vector3, dir: Vector3) -> float:
	var r := 0.05
	while r < 0.9:
		if not _deck(p + dir * r, p.y):
			var lo := r - 0.1
			for i in 4:
				var m := (lo + r) * 0.5
				if _deck(p + dir * m, p.y):
					lo = m
				else:
					r = m
			return maxf(lo, 0.0)
		r += 0.1
	return INF


## Kante eines Stegs vor der Figur, unter der Wasser ist: Sitzplatz mit den Beinen zum See, sonst {}.
func _edge(me: Vector3) -> Dictionary:
	if me.y > 0.75 or Geo.height(me.x, me.z) > 0.3 or not _deck(me, me.y):
		return {}
	var best := INF
	var dir := Vector3.ZERO
	for i in range(-3, 4):
		var a := _walk._fig.rotation.y + i * 0.35
		var d := Vector3(sin(a), 0.0, cos(a))
		var r := _to_edge(me, d)
		if r < best:
			best = r
			dir = d
	if best == INF:
		return {}
	var side := Vector3(dir.z, 0.0, -dir.x)          # senkrecht zur Kante ausrichten
	var r1 := _to_edge(me + side * 0.15, dir)
	var r2 := _to_edge(me - side * 0.15, dir)
	if r1 == INF or r2 == INF:
		return {}
	var along := (side * 0.3 + dir * (r1 - r2)).normalized()
	dir = Vector3(-along.z, 0.0, along.x)
	best = _to_edge(me, dir)
	if best == INF:
		return {}
	var edge := me + dir * best
	for k: float in [0.15, 0.35, 0.55]:              # davor frei und Wasser (keine Fuge zum nächsten Steg)
		var p := edge + dir * k
		if _deck(p, me.y) or Geo.height(p.x, p.z) > -0.1:
			return {}
	for k: float in [-0.3, 0.3]:
		if not _deck(edge - dir * 0.2 + along * k, me.y):
			return {}
	var at := edge - dir * 0.20
	return {"pos": at, "yaw": atan2(dir.x, dir.z), "seat": 0.0, "feet": 0.38, "lean": 0.06, "boden": -0.42, "kante": true, "eye": 0.95, "cam": 1.8}


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_armed = false                               # Alt+Tab ist keine Aktion


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5):
		_pad_used = true
	elif event is InputEventKey or event is InputEventMouseButton:
		_pad_used = false


## Einmal je Bild, vor der Haltung. Ausgelöst wird beim Loslassen, damit Alt+Tab nichts tut.
func step(delta: float) -> void:
	sup.step(delta)
	boat.step(delta)
	var traum := ""
	if state == SIT:
		traum = "tuch" if _seat.has("liegt") else "wc" if _seat.has("wc") else ""
	elif _walk.park() and _walk.park().at_gate(boat.position_on_lake()):
		traum = "boot"
	dream.step(delta, traum)
	_look_t -= delta
	if _look_t <= 0.0:
		_look_t = 0.1
		_pick = _find()
	if _use_edge(true):
		_armed = true
	if _use_edge(false) and _armed:
		_armed = false
		_pick = _find()
		_do(_pick)
		_look_t = 0.0
	_show()
	if state == GO or state == UP:                   # Kamera heran bzw. zurück
		_walk._dist = lerpf(_walk._dist, float(_seat.get("cam", CAM)) if state == GO else _dist0, 1.0 - exp(-5.0 * delta))
	if state == GO and _walk._idle > 0.3:
		_walk._yaw = lerp_angle(_walk._yaw, _seat["yaw"], 1.0 - exp(-4.0 * delta))
		_walk._pitch = lerpf(_walk._pitch, -0.10, 1.0 - exp(-4.0 * delta))
	if _menu >= 0:
		var by := int(Input.is_action_just_pressed("steer_right")) - int(Input.is_action_just_pressed("steer_left"))
		if by != 0:
			_menu = posmod(_menu + by, MENU.size())
			_look_t = 0.0
	if not _snack.is_empty():
		_snack["t"] = float(_snack["t"]) - delta
		if float(_snack["t"]) <= 0.0:
			_end_snack()
	_step_showers(delta)
	_wb = move_toward(_wb, 1.0 if board else 0.0, delta / 0.3)


func _use_edge(down: bool) -> bool:
	var rep: Replay = _walk.game.replay
	if rep.active():
		return rep.use_edge(down)
	return Input.is_action_just_pressed("use") if down else Input.is_action_just_released("use")


func _do(a: Dictionary) -> void:
	if a.is_empty():
		return
	if _walk.game._quit_after > 0.0:
		print("AKTION ", a["kind"], " ", a["text"], " bei ", _walk._body.global_position.snappedf(0.01))
	match a["kind"]:
		"sitz":
			_sit_down(a["sitz"])
		"auf":
			_get_up()
		"tuer":
			_doors.toggle(a["tuer"])
		"brett":
			_take(a["brett"])
		"zurueck":
			_put(_home[board])
		"ablegen":
			_lay_down()
		"bestellen":
			_menu = 0
		"karte":
			var m: Array = MENU[_menu]
			_menu = -1
			if _ava() and _ava().offen():
				_waiting = true
				_ava().bestellen(_order, m[1], m[2])
				_walk._say(tr("Bestellt: %s. Ava kommt gleich.") % tr(m[0]), 4.0)
		"fahren":
			_ride.call_deferred(a["dock"])
		"helm", "weste":
			if not _walk.game.costume_locked():
				_put_on(a["kind"], a["teil"])
		"sup":
			sup.mount(a["sup"])
		"absteigen":
			sup.dismount()
		"boot":
			boat.mount()
		"aussteigen":
			boat.dismount()
		"umziehen":
			if not _walk.game.costume_locked():
				_change()
		"dusche":
			var s: Dictionary = a["dusche"]
			s["t"] = 0.0 if float(s["t"]) > 0.0 else SHOWER_TIME
			_walk.tap(1.3, -20.0, 8, 0.1)


# ---------------------------------------------------------------- Sitzen

func _sit_down(s: Dictionary) -> void:
	_seat = s
	state = GO
	_t = 0.0
	_k = 0.0
	_ready = false
	_turned = false
	_from = _walk._body.global_position
	_dist0 = _walk._dist
	_neutral = false
	_order = {}
	_waiting = false
	_move = SitMotion.new()
	_move.kind = "liegt" if s.has("liegt") else "kniet" if s.has("hund") else "kante" if s.has("kante") else "bank" if s.get("tisch", false) else "stuhl"
	_place_stand()
	_way = _path.duplicate()
	_walk._idle = 9.0


## Wo man vor dem Hinsetzen steht: vor dem Stuhl; steht dort ein Tisch, seitlich davor; hinter der Picknickbank; an der Stegkante.
func _place_stand() -> void:
	var pos: Vector3 = _seat["pos"]
	var at: Array[Vector3] = []
	match _move.kind:
		"stuhl":
			at = [Vector3(0.0, 0.0, float(_seat.get("feet", 0.42)) - 0.02), Vector3(0.52, 0.0, 0.20), Vector3(-0.52, 0.0, 0.20)]
		"bank":
			at = [Vector3(0.0, 0.0, -0.44)]
		"kante":
			at = [Vector3(0.0, 0.0, 0.07)]
		"liegt":
			at = [Vector3(0.0, 0.0, 0.42)]
		_:
			at = [Vector3(0.0, 0.0, 0.06)]
	var b := Basis(Vector3.UP, _seat["yaw"])
	var best := INF
	for i in at.size():
		var w := pos + b * at[i]
		w.y = _ground(w, pos.y, _from.y)
		var way := _way_to(w)
		var len := 0.0
		for j in range(1, way.size()):
			len += way[j - 1].distance_to(way[j])
		if not _slim(w):
			len += 50.0
		elif i > 0:
			len += 1.0                                   # lieber von vorn
		if len < best:
			best = len
			_path = way
			_move.stand = at[i] + Vector3(0.0, w.y - pos.y, 0.0)


## Passt man schlank dort hin? Sitzflächen (unter 0,55 m) stören nicht, Tische und Wände schon.
func _slim(p: Vector3) -> bool:
	var cap := CapsuleShape3D.new()
	cap.radius = 0.15
	cap.height = 0.95
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.transform.origin = p + Vector3.UP * 1.04
	q.collision_mask = BeachWalk.LAYER
	return _walk.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _clear(a: Vector3, b: Vector3) -> bool:
	var n := maxi(1, ceili(a.distance_to(b) / 0.2))
	for i in range(1, n):
		if not _slim(a.lerp(b, float(i) / n)):
			return false
	return true


## Die letzten Schritte bis zum Punkt w, wenn nötig um Stuhl oder Tisch herum.
func _way_to(w: Vector3) -> Array[Vector3]:
	var pos: Vector3 = _seat["pos"]
	var b := Basis(Vector3.UP, _seat["yaw"])
	var straight: Array[Vector3] = [_from, w]
	var chair := _move.kind == "stuhl"
	if _clear(_from, w) and not (chair and _crosses(_from, w, pos)):
		return straight
	var best := INF
	for x: float in [-1.55, -0.95, -0.7, 0.7, 0.95, 1.55]:
		for z: float in [-0.7, 0.0, 0.6]:
			var m := pos + b * Vector3(x, 0.0, z)
			m.y = _ground(m, pos.y, _from.y)
			var len := _from.distance_to(m) + m.distance_to(w)
			if len < best and _slim(m) and _clear(_from, m) and _clear(m, w) and not (chair and (_crosses(_from, m, pos) or _crosses(m, w, pos))):
				best = len
				straight = [_from, m, w]
	return straight


## Führt die Strecke über die Sitzfläche?
func _crosses(a: Vector3, b: Vector3, pos: Vector3) -> bool:
	var p := Geometry2D.get_closest_point_to_segment(Vector2(pos.x, pos.z), Vector2(a.x, a.z), Vector2(b.x, b.z))
	return p.distance_to(Vector2(pos.x, pos.z)) < 0.34


## Höhe des Bodens an einer Stelle zwischen Sitz und Figur.
func _ground(p: Vector3, a: float, b: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, maxf(a, b) + 0.4, p.z), Vector3(p.x, minf(a, b) - 0.4, p.z), BeachWalk.LAYER)
	var hit := _walk.get_world_3d().direct_space_state.intersect_ray(q)
	return lerpf(a, b, 0.5) if hit.is_empty() else (hit["position"] as Vector3).y


func _get_up() -> void:
	if state != SIT:
		return
	state = UP
	_t = 0.0
	_k = 0.0
	_ready = false
	_turned = false
	_leave_seat()
	_move.up = true


func _leave_seat() -> void:
	_menu = -1
	_order = {}
	_waiting = false
	_end_snack()
	if _seat.has("hund"):
		(_seat["hund"] as Dictionary)["lieb"] = false


## Passt die Figur dort hin, ohne in etwas zu stecken?
func _fits(p: Vector3) -> bool:
	var cap := CapsuleShape3D.new()
	cap.radius = BeachWalk.RADIUS
	cap.height = BeachWalk.TALL - 0.1
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.transform.origin = p + Vector3.UP * (BeachWalk.TALL * 0.5 + 0.06)
	q.collision_mask = _walk._body.collision_mask
	return _walk.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Statt der normalen Bewegung (Physik-Schritt), solange busy().
func move(delta: float, stick: Vector2) -> void:
	var body := _walk._body
	if sup.active() or boat.active():                # Brett und Boot bewegen sich in step(), je Bild
		body.velocity = Vector3.ZERO
		return
	var fig := _walk._fig
	var pos: Vector3 = _seat["pos"]
	_t += delta
	body.velocity = Vector3.ZERO
	_walk._speed = 0.0
	match state:
		GO:
			if _path.size() > 1 and not _turned:     # die letzten Schritte zum Sitz
				_step_path(delta)
				return
			if not _turned:                          # umdrehen
				_walk._speed = 0.6
				fig.rotation.y = rotate_toward(fig.rotation.y, _seat["yaw"], TURN * delta)
				if absf(angle_difference(fig.rotation.y, _seat["yaw"])) < 0.02:
					_turned = true
				return
			_k = minf(_k + delta / _move.time(), 1.0)
			_w = _k
			body.global_position = _stand_point().lerp(pos, SitMotion._soft(0.1, 0.8, _k))
			fig.rotation.y = _seat["yaw"]
			fig.rotation.x = float(_seat.get("neigung", 0.0)) * SitMotion._soft(0.4, 1.0, _k)
			if _k >= 1.0:
				state = SIT
				_check = 0.0
				if _walk.game._quit_after > 0.0:
					print("AKTION sitzt (", _move.kind, ") nach %.1f s" % _t)
				if _seat.has("hund"):
					(_seat["hund"] as Dictionary)["lieb"] = true
				_order = _target(_seat)
				_walk.tap(0.6, -24.0, 0, 0.0)
		SIT:
			body.global_position = pos
			fig.rotation.y = _seat["yaw"]
			_w = 1.0
			if stick.length() < 0.3 and not Input.is_action_pressed("jump"):
				_neutral = true
			elif _menu >= 0:                         # Karte offen: ←/→ blättert, vor/zurück und Springen schließen sie
				if absf(stick.y) > 0.5 or Input.is_action_pressed("jump"):
					_menu = -1
					_neutral = false
			elif _neutral and not (_seat.get("tisch", false) and stick.y < -absf(stick.x)):     # nach vorn steht der Tisch
				_get_up()
			_check -= delta
			if _check <= 0.0:                        # das Wetter wechselt, und der Platz gehört plötzlich einem Gast
				_check = 0.5
				if _guest_on(pos):
					_get_up()
		UP:
			if _k < 1.0:
				_k = minf(_k + delta / _move.time(), 1.0)
				_w = 1.0 - _k
				body.global_position = pos.lerp(_stand_point(), SitMotion._soft(0.2, 0.9, _k))
				fig.rotation.x = float(_seat.get("neigung", 0.0)) * (1.0 - SitMotion._soft(0.0, 0.6, _k))
				if _k >= 1.0:                        # zurück auf dem Weg, auf dem man kam, bis man frei steht
					_path = [_stand_point(), _from]
					if _way.size() > 2:
						_path = [_stand_point(), _way[1], _from]
				return
			if _fits(body.global_position) or _path.size() < 2:
				body.global_position += Vector3.UP * 0.02
				state = FREE
				if _walk.game._quit_after > 0.0:
					print("AKTION steht wieder bei ", body.global_position.snappedf(0.01), " nach %.1f s" % _t)
				_w = 0.0
				_walk._dist = _dist0
				return
			_step_path(delta)


func _stand_point() -> Vector3:
	return (_seat["pos"] as Vector3) + Basis(Vector3.UP, _seat["yaw"]) * _move.stand


## Ein Stück auf _path weiter; was erledigt ist, fällt vorne weg.
func _step_path(delta: float) -> void:
	var body := _walk._body
	var to := _path[1] - body.global_position
	var flat := Vector2(to.x, to.z)
	var go := WALK_IN * delta
	_walk._speed = WALK_IN
	if flat.length() <= go:
		body.global_position = _path[1]
		_path.remove_at(0)
		return
	body.global_position += to * (go / flat.length())
	_walk._fig.rotation.y = lerp_angle(_walk._fig.rotation.y, atan2(to.x, to.z), 1.0 - exp(-10.0 * delta))


func _guest_on(pos: Vector3) -> bool:
	if _walk.guests:
		for g: Dictionary in _walk.guests._all:
			var n: Node3D = g["g"]
			if n.visible and n.global_position.distance_to(pos) < 0.35:
				return true
	return false


# ---------------------------------------------------------------- Bestellen

## Wohin Ava für diesen Platz etwas bringt: ein fester Tisch in der Nähe (AvaService.ZIELE) oder neben den Stuhl.
func _target(s: Dictionary) -> Dictionary:
	if s.has("wc") or s.has("hund") or s.has("liegt") or _ava() == null:
		return {}
	var p: Vector3 = s["pos"]
	var q := Vector2(p.x, p.z)
	var best := {}
	var near := INF
	for z: Dictionary in AvaService.ZIELE:
		var d := q.distance_to(z["at"])
		if d < (2.4 if z["id"] in ["T1", "T2"] else 1.35) and d < near:
			near = d
			best = z
	if not best.is_empty():
		return best
	return _route(s)


## Weg für Ava vom Shop zum Stuhl über ein Raster aus freien Stellen (einmal beim Hinsetzen, wenige ms).
func _route(s: Dictionary) -> Dictionary:
	const CELL := 0.5
	const FROM := Vector2(6.0, -2.0)
	const SIZE := Vector2i(58, 66)
	var pos: Vector3 = s["pos"]
	if not Rect2(FROM, Vector2(SIZE) * CELL).has_point(Vector2(pos.x, pos.z)) or absf(_walk._floor_at(pos.x, pos.z) - pos.y) > 0.5:
		return {}
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(Vector2i.ZERO, SIZE)
	grid.cell_size = Vector2(CELL, CELL)
	grid.offset = FROM
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.32
	cyl.height = 0.9
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cyl
	q.collision_mask = BeachWalk.LAYER
	if AvaService.ava is CollisionObject3D:
		q.exclude = [(AvaService.ava as CollisionObject3D).get_rid()]
	var space := _walk.get_world_3d().direct_space_state
	for ix in SIZE.x:
		for iz in SIZE.y:
			var p := FROM + Vector2(ix, iz) * CELL
			q.transform.origin = Vector3(p.x, _walk._floor_at(p.x, p.y) + 0.73, p.y)
			if not space.intersect_shape(q, 1).is_empty():
				grid.set_point_solid(Vector2i(ix, iz))
	var start := Vector2i(((AvaService.VOR - FROM) / CELL).round())
	if grid.is_point_solid(start):
		return {}
	var f := _dir(s)
	var right := Vector3(-f.z, 0.0, f.x)
	var best := PackedVector2Array()
	var at := Vector2.ZERO
	for side: float in [1.0, -1.0]:
		var item := pos + right * side * 0.68 + f * 0.20
		var stand := item + right * side * 0.62 + f * 0.25
		var c := Vector2i(((Vector2(stand.x, stand.z) - FROM) / CELL).round())
		if not grid.is_in_boundsv(c) or grid.is_point_solid(c):
			continue
		var path := grid.get_point_path(start, c)
		if path.size() > 1 and (best.is_empty() or path.size() < best.size()):
			best = path
			at = Vector2(item.x, item.z)
	if best.is_empty():
		return {}
	var way: Array[Vector2] = []
	for i in range(1, best.size()):                  # nur die Ecken
		if i == best.size() - 1 or not (best[i] - best[i - 1]).is_equal_approx(best[i + 1] - best[i]):
			way.append(best[i])
	_orders += 1
	return {"id": "ich%d" % _orders, "way": way, "at": at}


## Ava hat hingestellt, was bestellt war (w = ihre Ware): die Figur nimmt sich etwas davon.
func serve(ziel: Dictionary, w: Dictionary) -> void:
	if state != SIT or _order.get("id", "") != ziel["id"] or w.is_empty():
		return
	_waiting = false
	var teile: Array[Node3D] = w["teile"]
	if teile.is_empty():
		return
	var t: Node3D = teile.pop_back()
	if w["art"] == "tablett":
		_snack = {"act": "trinken", "ding": t.get_meta("id"), "t": 80.0}
	else:
		_snack = {"act": "essen", "ding": "pizzastueck" if w["art"] == "pizza" else "flammstueck", "t": 45.0}
	t.queue_free()
	if teile.is_empty():                             # ein einzelnes Glas: nichts mehr abzuräumen
		(w["node"] as Node3D).queue_free()
		_ava()._da.erase(ziel["id"])
	if _walk.game._quit_after > 0.0:
		print("AKTION serviert ", _snack["ding"])


func _end_snack() -> void:
	if _snack.is_empty():
		return
	var n: Variant = _poser._props.get(_snack["ding"])
	if n != null and is_instance_valid(n):
		(n as Node3D).hide()
	_snack = {}


# ---------------------------------------------------------------- Losfahren, Umziehen, Duschen

## Mit Brett, Helm und Weste, die man gerade geliehen hat, aufs Wasser; was fehlt, kommt aus den eigenen Einstellungen.
func _ride(t: String) -> void:
	if board == null:
		return
	var look := {"board": _design(board)}
	if _worn.has("helm"):
		look["helmet"] = _walk.wear["helmet"]
	if _worn.has("weste"):
		look["vest"] = _walk.wear["vest"]
		look["top"] = _walk.wear["top"]
	_walk.game.ride_from_beach(t, look)


## Helm bzw. Weste vom Strand anziehen oder zurücklegen.
func _put_on(kind: String, n: Node3D) -> void:
	var mine: bool = _worn.get(kind) == n
	if _worn.has(kind):
		(_worn[kind] as Node3D).visible = true
		_worn.erase(kind)
	if not mine:
		_worn[kind] = n
		n.visible = false
	var wear := _walk.wear
	if kind == "helm":
		wear["helmet"] = -1 if mine else (n as Helmet).design
	else:
		var helmet: int = wear["helmet"]
		var top := int(_walk.game.settings.get_v("top"))
		_walk.wear_casual()
		_walk.wear["helmet"] = helmet
		if not mine:
			_walk.wear["vest"] = n.get_meta("design")
			_walk.wear["top"] = top if top == 0 or RiderLook.TOPS[top].get("under_vest", false) else 0
	_walk.rebuild_look()
	_walk.tap(0.8, -22.0, 10, 0.1)


## Umkleide: ganze eigene Ausrüstung an bzw. alles wieder aus; Geliehenes geht zurück. Kurz dunkel wie hinter dem Vorhang.
func _change() -> void:
	var geared := int(_walk.wear["helmet"]) >= 0 or int(_walk.wear["vest"]) >= 0
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.25)
	tw.tween_callback(func() -> void:
		for k: String in _worn:
			(_worn[k] as Node3D).visible = true
		_worn.clear()
		if geared:
			_walk.wear_casual()
		else:
			_walk.wear_own()
		_walk.rebuild_look())
	tw.tween_interval(0.25)
	tw.tween_property(_fade, "color:a", 0.0, 0.35)


func _step_showers(delta: float) -> void:
	var under := false
	for s in _showers:
		var on := float(s["t"]) > 0.0
		if on:
			s["t"] = float(s["t"]) - delta
			if _flat(s["stand"], _walk._body.global_position) > 6.0:
				s["t"] = 0.0
			if not s.has("water"):
				_build_water(s)
			under = under or _flat(s["stand"], _walk._body.global_position) < 0.4
		if s.has("water") and (s["water"] as CPUParticles3D).emitting != on:
			(s["water"] as CPUParticles3D).emitting = on
			(s["drops"] as CPUParticles3D).emitting = on
			var snd: AudioStreamPlayer3D = s["sound"]
			if on:
				snd.play(Sfx.loop_start(snd.stream.get_length()))
			else:
				snd.stop()
	_wash = move_toward(_wash, 1.0 if under and state == FREE and _walk._speed < 0.15 and board == null else 0.0, delta * 1.8)


func _build_water(s: Dictionary) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.86, 0.94, 1.0, 0.42) * Color(Weather.lum, Weather.lum, Weather.lum, 1.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	for kind: String in ["water", "drops"]:
		var rain := kind == "water"
		var p := CPUParticles3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(0.006, 0.13) if rain else Vector2(0.012, 0.012)
		quad.material = mat
		p.mesh = quad
		p.amount = 130 if rain else 50
		p.lifetime = 0.55 if rain else 0.35
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(0.05, 0.0, 0.05) if rain else Vector3(0.2, 0.0, 0.2)
		p.direction = Vector3.DOWN if rain else Vector3.UP
		p.spread = 5.0 if rain else 55.0
		p.initial_velocity_min = 1.8 if rain else 0.7
		p.initial_velocity_max = 2.3 if rain else 1.5
		p.gravity = Vector3(0.0, -7.0, 0.0)
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.emitting = false
		_walk.add_child(p)
		p.global_position = s["head"] if rain else (s["stand"] as Vector3) + Vector3.UP * 0.02
		s[kind] = p
	var snd := AudioStreamPlayer3D.new()
	snd.stream = (_walk.game.sfx as Sfx)._water.stream
	snd.bus = Sfx.BUS_FX
	snd.unit_size = 1.6
	snd.max_distance = 14.0
	_walk.add_child(snd)
	snd.global_position = s["head"]
	s["sound"] = snd


## Beide Hände in den Haaren.
func _pose_wash(rig: HumanRig) -> void:
	var from := rig.snapshot()
	var t := _poser._t
	var head := rig.global_pose("head").origin
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		var at := head + Vector3(sx * (0.12 + 0.015 * sin(t * 9.0 + sx)), 0.13 + 0.03 * sin(t * 7.0 + sx), 0.0 + 0.04 * cos(t * 7.0 + sx))
		rig.arm(side, at + Vector3(sx * 0.05, -0.05, 0.02), head + Vector3(sx * 0.8, -0.1, 0.35))
		rig.lay_hand(side, Vector3(-sx * 0.6, 0.8, -0.2), Vector3(-sx, -0.5, 0.0), 0.35)
	rig.blend_from(from, 1.0 - smoothstep(0.0, 1.0, _wash))


# ---------------------------------------------------------------- Brett

func _solid(b: Wakeboard, on: bool) -> void:
	if _shapes.has(b):
		var col: CollisionShape3D = _shapes[b][0]
		col.global_transform = b.transform * (_shapes[b][1] as Transform3D)
		col.set_deferred("disabled", not on)


func _take(b: Wakeboard) -> void:
	board = b
	b.visible = false
	_solid(b, false)
	_poser._props.erase("brett")
	_wb = 0.0
	_walk.tap(1.0, -20.0, 12, 0.15)
	if not _hinted:
		_hinted = true
		_walk._say(tr("Mit dem Brett zum Startsteg gehen und losfahren."), 6.0)


## Brett an diese Stelle (Ruhelage): auf einem Startdock hängt es am Dock und schaukelt mit.
func _set_board(b: Wakeboard, xf: Transform3D) -> void:
	var to: Node = FloatDock.of(xf.origin)
	if to == null:
		to = _home_in[b] if not _home_in[b] is FloatDock else _walk.game.beach
	if b.get_parent() != to:
		b.reparent(to, false)
	b.transform = xf


func _put(xf: Transform3D) -> void:
	var b := board
	board = null
	_set_board(b, xf)
	b.visible = true
	_solid(b, true)
	if _poser._props.has("brett") and is_instance_valid(_poser._props["brett"]):
		(_poser._props["brett"] as Node).queue_free()
	_poser._props.erase("brett")
	_wb = 0.0
	_walk.tap(0.6, -14.0, 15, 0.2)


## Flach auf den Boden, Bindungen nach oben: vor einem, sonst daneben oder dahinter, wo Platz und fester Grund ist.
func _lay_down() -> void:
	var me := _walk._body.global_position
	var space := _walk.get_world_3d().direct_space_state
	for turn: float in [0.0, 0.8, -0.8, 1.6, -1.6, PI]:
		var yaw := _walk._fig.rotation.y + turn
		var ahead := Vector3(sin(yaw), 0.0, cos(yaw))
		var along := ahead.cross(Vector3.UP)
		var hits: Array[Vector3] = []
		for o: Vector3 in [Vector3.ZERO, along * 0.6, along * -0.6]:
			var p := me + ahead * 0.65 + o
			var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.7, p + Vector3.DOWN * 0.5, BeachWalk.LAYER)
			var hit := space.intersect_ray(q)
			if not hit.is_empty() and absf((hit["position"] as Vector3).y - me.y) < 0.4:
				hits.append(hit["position"])
		if hits.size() < 3 or absf((hits[1].y + hits[2].y) * 0.5 - hits[0].y) > 0.08 or hits[0].y < BeachWalk.SHORE:
			continue
		var z := (hits[1] - hits[2]).normalized()
		var x := Vector3.UP.cross(z).normalized()
		var basis := Basis(x, z.cross(x), z)
		var box := BoxShape3D.new()
		box.size = Vector3(0.42, 0.24, 1.4)
		var bq := PhysicsShapeQueryParameters3D.new()
		bq.shape = box
		bq.transform = Transform3D(basis, hits[0] + basis.y * 0.22)
		bq.collision_mask = BeachWalk.LAYER | ShopInside.SOFT
		if not space.intersect_shape(bq, 1).is_empty() or not _open_way(hits[0]):
			continue
		var up := maxf(0.0, (hits[1].y + hits[2].y) * 0.5 - hits[0].y)
		_put(Transform3D(basis, hits[0] + Vector3.UP * (up + 0.012)))
		return
	_walk._say(tr("Hier ist kein Platz für das Brett."), 2.0)


# ---------------------------------------------------------------- Haltung

## Am Ende der Haltung der eigenen Figur (Skelett in Ruhe + Gehen/Springen ist schon gesetzt).
func pose(delta: float) -> void:
	var rig := _walk._rig
	if _poser.rig != rig:                            # Figur neu gebaut (Outfit)
		_poser.rig = rig
		_poser._props.clear()
		_poser._s = BeachWalk.BODY
		_poser._u = rig.rest_global("pelvis").origin.y
		_poser._a = rig.rest_global("upperarm_l").origin.distance_to(rig.rest_global("lowerarm_l").origin) \
			+ rig.rest_global("lowerarm_l").origin.distance_to(rig.rest_global("hand_l").origin)
	if sup.active():
		sup.pose(rig, delta)
		return
	if boat.active():
		boat.pose(rig, delta)
		return
	if _w <= 0.0 and _wb <= 0.0 and _wash <= 0.0:
		return
	var relax := rig.relax
	rig.relax = 0.6
	_poser._t += delta
	_poser._cycle = _walk._cycle
	if _wash > 0.0:
		_pose_wash(rig)
	if _w > 0.0:
		if state == SIT:
			rig.begin()
			_pose_seat(rig, delta)
		else:
			_pose_move(rig)
	if board and _wb > 0.0:
		var from := rig.snapshot()
		_poser.d = {"hand": "l", "board": _design(board)}
		_poser._act("brett", delta)
		rig.blend_from(from, 1.0 - smoothstep(0.0, 1.0, _wb))
	rig.relax = relax


## Hinsetzen, aufstehen: gerechnet im Raum des Sitzes, danach dorthin gerückt, wo der Körper gerade steht.
func _pose_move(rig: HumanRig) -> void:
	var walk := rig.snapshot()
	rig.begin()
	_pose_seat(rig, 0.0)
	var seat := rig.snapshot()
	if not _ready:
		_ready = true
		_move.prepare(_poser)
	rig.begin()
	_move.apply(_k)
	var walk_w := _move.blend_end(_k) if _move.up else _move.blend_start(_k)
	rig.blend_from(seat, _move.blend_start(_k) if _move.up else _move.blend_end(_k))
	var g := rig.global_pose("pelvis")
	var off := (_seat["pos"] as Vector3) - _walk._body.global_position
	g.origin += rig.skeleton.global_transform.basis.inverse() * off
	rig.set_global("pelvis", g)
	rig.blend_from(walk, walk_w)


func _pose_seat(rig: HumanRig, delta: float) -> void:
	var breath := sin(_poser._t * 1.5)
	if _seat.has("liegt"):
		_poser.d = {"pose": "ruecken"}
		_poser._lie_back(breath)
		return
	if _seat.has("hund"):                            # kniet daneben, eine Hand streicht über den Kopf
		_poser.d = {"act": "buddeln"}
		_poser._kneel(breath)
		var head: Node3D = (_seat["hund"] as Dictionary)["head"]
		var stroke := sin(_poser._t * 3.2)
		var top := rig.to_skel(head.global_position + Vector3(0.0, 0.13, 0.0))
		rig.look_at(top, 1.0)
		var palm := top + Vector3(0.02 * stroke, 0.035 - 0.012 * stroke * stroke, -0.09 + 0.05 * stroke)
		rig.arm("r", palm, rig.global_pose("upperarm_r").origin + Vector3(-0.5, -0.3, -0.1))
		rig.lay_hand("r", Vector3(0.15, -0.1, 1.0), Vector3.DOWN, 0.25)
		return
	_poser.d = _seat.duplicate()
	if _seat.has("kante"):                           # Füße baumeln im Wasser
		_poser.d["feet"] = float(_seat["feet"]) + 0.05 * sin(_poser._t * 1.7)
	var eats := not _snack.is_empty() and state == SIT
	if eats:
		_poser.d.merge({"pose": "stuhl", "ding": _snack["ding"], "hand": "r", "takt": 8.0}, true)
	_poser._plan(_snack["act"] if eats else "")
	_poser._sit_chair(breath)
	var w := _poser._w * 0.75                        # Kopf folgt dem Blick der Kamera, beim Essen und Trinken schaut er eher nach vorn
	var off := clampf(angle_difference(_walk._fig.rotation.y, _walk._yaw), -1.1, 1.1) * (1.0 - w)
	var up := clampf(sin(_walk._pitch) + 0.06, -0.5, 0.4) * (1.0 - w) + _poser._tilt
	rig.look_at(rig.global_pose("head").origin + Vector3(sin(off), up, cos(off)) * 3.0, 1.2)
	if eats:
		_poser._act(_snack["act"], delta)


func _design(b: Wakeboard) -> int:
	return b.get_meta("design", 1)


# ---------------------------------------------------------------- Anzeige

func _build_panel() -> void:
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Hud.PANEL
	sb.set_corner_radius_all(10)
	sb.border_width_bottom = 3
	sb.border_color = Hud.ACCENT
	sb.content_margin_left = 14.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.7
	_panel.anchor_bottom = 0.7
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_panel.add_child(row)
	_key = Label.new()
	var cap := StyleBoxFlat.new()
	cap.bg_color = Color(1, 1, 1, 0.92)
	cap.set_corner_radius_all(6)
	cap.content_margin_left = 9.0
	cap.content_margin_right = 9.0
	_key.add_theme_stylebox_override("normal", cap)
	_key.add_theme_color_override("font_color", Color(0.08, 0.1, 0.12))
	_text = Label.new()
	for l: Label in [_key, _text]:
		l.add_theme_font_size_override("font_size", 22)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(l)
	_panel.visible = false
	_walk._ui.add_child(_panel)
	_fade = ColorRect.new()
	_fade.color = Color(0.0, 0.0, 0.0, 0.0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_walk._ui.add_child(_fade)
	if _touch():                                     # Tasten liegen unten
		_panel.anchor_top = 0.6
		_panel.anchor_bottom = 0.6


func _touch() -> bool:
	return _walk.mobile != null and _walk.mobile.active


func _show() -> void:
	var on := not _pick.is_empty() and state != GO and state != UP
	if _touch():
		(_walk.game.touch_pad as TouchPad).set_use(on)
	if on and (state == SIT and _menu < 0 and _walk._idle > 3.0 and _t > 4.0 or _pick["kind"] == "ablegen" and _walk._speed > 0.4):
		on = false                                   # im Sitzen und beim Tragen nicht dauernd im Bild
	_panel.visible = on
	if on:
		_text.text = _pick["text"]
		_key.visible = not _touch()
		_key.text = tr("Dreieck") if _pad_used else "Alt"


# ---------------------------------------------------------------- Test

## --strand-sitze: jeden Platz mit gemessener Höhe der Sitzfläche ausgeben (Soll = seat) und ob er frei ist.
func _test_seats() -> void:
	await get_tree().create_timer(3.0).timeout
	var space := _walk.get_world_3d().direct_space_state
	for s in _seats:
		var p: Vector3 = s["pos"]
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * (float(s["seat"]) + 0.25), p, BeachWalk.LAYER))
		print("SITZ x=%.2f y=%.2f z=%.2f yaw=%.0f soll=%.2f ist=%s %s" % [p.x, p.y, p.z, rad_to_deg(s["yaw"]), s["seat"],
			"–" if hit.is_empty() else "%.2f" % ((hit["position"] as Vector3).y - p.y), "besetzt" if _taken(s) else "frei"])
