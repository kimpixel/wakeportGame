class_name BeachGuests
extends Node3D
## Badegäste auf dem Strand (nur im Strand-Modus, wie BeachPeople: kostet beim Fahren nichts): Familien mit Kindern, Baby und
## Kinderwagen, Freundinnen, drei Kumpels mit Hund, Leute an den Picknicktischen, auf Holzstühlen und auf der Terrasse, Boarder in
## Ausrüstung. Figuren: BeachGuest. Lage in Spielkoordinaten (x, z).
##  * Sitzplätze folgen den Möbeln aus dem Blender-Master (_seat sucht das nächste Möbel), nichts davon steht hier als Höhe
##  * wann = wärmster Bedarf: "warm" nur an Sommertagen, "mild" auch im Frühling/Herbst, "immer" (Boarder) nur nicht bei Schnee/Gewitter
##  * stufe = ab dieser Grafikstufe dabei (0 Niedrig … 2 Hoch)
## Freihalten: Wege von Schnelli und Ava (BeachPeople.PEOPLE), ca. x 15–22 zwischen z 10 und 30.

const DINGE := "res://assets/characters/gaeste_dinge.glb"
const PER_FRAME := 1                 # so viele Figuren je Bild aufbauen (sonst ruckelt das Betreten); Modelle nicht in Threads laden: das Spiel stürzte dann in ca. jedem zehnten Start ab (40 ms je Modell)
const BUDGET := 6                    # höchstens so viele Haltungen je Bild außerhalb der Nähe
const LAKE := Vector3(-8.0, 1.5, -45.0)

static var _dinge := {}
static var _mats := {}
static var _glas: StandardMaterial3D

var walk: BeachWalk
var quality := 2
var _queue: Array[Dictionary] = []
var _all: Array[Dictionary] = []     # {g, d, due, next, wait, body, stoff}
var _sets: Array[Dictionary] = []    # Beiwerk {node, wann, stufe}
var _dogs: Array[Dictionary] = []     # {n, head, tail, yaw, pitch, lieb = wird gerade gestreichelt}
var towels: Array[Node3D] = []       # freie Handtücher zum Hinlegen (BeachActions), Füße nach +Z
var _level := 0.0
var _ball: Node3D
var _ball_v := Vector2.ZERO
var _ball_p := Vector2.ZERO          # Auflagepunkt (x, z)
var _ball_y := 0.0
var _turn := 0


## Ding aus gaeste_dinge.glb, Weiß darin wird col.
static func ding(ding_name: String, col := Color.WHITE, col2 := Color(0.93, 0.92, 0.88)) -> MeshInstance3D:
	if _dinge.is_empty():
		var sc := (load(DINGE) as PackedScene).instantiate()
		for mi: MeshInstance3D in sc.find_children("*", "MeshInstance3D", true, false):
			_dinge[String(mi.name)] = mi.mesh
		sc.free()
	if ding_name.ends_with("_glas"):
		if _glas == null:
			_glas = StandardMaterial3D.new()
			_glas.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_glas.albedo_color = Color(0.90, 0.95, 0.96, 0.09)
			_glas.roughness = 0.04
			_glas.metallic_specular = 0.8
			_glas.cull_mode = BaseMaterial3D.CULL_DISABLED
		var gl := MeshInstance3D.new()
		gl.mesh = _dinge.get(ding_name)
		gl.material_override = _glas
		gl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return gl
	var tuch := ding_name == "schirm_tuch"
	var key := [col, col2, tuch]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/gast_ding.gdshader")
		m.set_shader_parameter("farbe", col)
		m.set_shader_parameter("farbe2", col2)
		m.set_shader_parameter("tuch", tuch)
		_mats[key] = m
	var out := MeshInstance3D.new()
	out.mesh = _dinge.get(ding_name)
	out.material_override = _mats[key]
	return out


const WEISS := Color(0.90, 0.89, 0.85)
const SCHWARZ := Color(0.09, 0.09, 0.10)
const BLAU := Color(0.14, 0.28, 0.46)
const ROT := Color(0.66, 0.17, 0.14)
const GELB := Color(0.88, 0.67, 0.22)
const GRUEN := Color(0.24, 0.40, 0.29)
const TUERKIS := Color(0.22, 0.55, 0.58)
const ROSA := Color(0.85, 0.52, 0.52)
const SAND := Color(0.62, 0.53, 0.40)
const GRAU := Color(0.45, 0.46, 0.48)
const JEANS := Color(0.24, 0.32, 0.44)
const ORANGE := Color(0.88, 0.45, 0.17)
const FLIEDER := Color(0.60, 0.50, 0.70)


## Alle Gäste. at = Platz; face = Punkt, zu dem man schaut; auf = [Möbelart, ungefähre Lage x, z, Platz quer (m), Seite].
func _list() -> Array:
	var see := LAKE
	return [
		# Familie im Sand: Mama mit Baby unter dem Schirm, Papa liest, zwei Kinder bauen eine Burg
		{"who": "guest_f4", "at": Vector2(9.0, 14.1), "face": Vector2(6.9, 11.3), "pose": "boden", "beine": "lang", "stuetz": true, "tuch": [TUERKIS, WEISS],
			"shirt": WEISS, "muster": 1, "mfarbe": BLAU, "shorts": JEANS, "hat": "sonnenhut", "shades": true, "look": Vector3(7.0, 3.2, 11.0), "wann": "warm"},
		{"who": "baby", "at": Vector2(9.95, 12.95), "face": Vector2(7.8, 10.9), "pose": "boden", "beine": "lang", "act": "nuckeln", "shirt": GELB, "shorts": WEISS, "hat": "sonnenhut",
			"hcol": WEISS, "wann": "warm", "tuch": [ROSA, WEISS, 0.72, 0.95]},
		{"who": "guest_m4", "at": Vector2(11.2, 12.3), "face": Vector2(8.9, 9.2), "pose": "bauch", "act": "lesen", "tuch": [BLAU, Color(0.75, 0.80, 0.84)], "shirt": GRUEN,
			"shorts": SAND, "hat": "kappe", "hcol": BLAU, "wann": "warm", "stufe": 1},
		{"who": "kind_f", "at": Vector2(6.25, 11.35), "face": Vector2(7.0, 10.9), "pose": "kniet", "act": "bauen", "shirt": ROSA, "muster": 4, "shorts": TUERKIS, "wann": "warm", "look": Vector3(7.6, 3.0, 10.2)},
		{"who": "kleinkind", "at": Vector2(7.55, 10.35), "face": Vector2(7.0, 10.9), "pose": "kniet", "act": "buddeln", "shirt": ORANGE, "shorts": BLAU, "hat": "sonnenhut", "hcol": WEISS, "wann": "warm"},
		# zweite Familie spaziert mit dem Kinderwagen; ihr Junge schießt den Ball den Hang hoch (face = bergauf) und wartet, bis er zurückrollt
		{"who": "guest_f2", "way": [Vector2(24.7, 7.9), Vector2(20.5, 5.6), Vector2(16.0, 5.2), Vector2(11.4, 5.6), Vector2(8.6, 9.0), Vector2(11.4, 6.6), Vector2(16.0, 6.4), Vector2(20.4, 6.4)],
			"speed": 0.95, "every": 4, "pause": Vector2(3, 7), "wagen": true, "act": "schieben", "shirt": GELB, "shorts": WEISS, "shades": true, "wann": "mild"},
		{"who": "guest_m", "folgt": -1, "neben": 0.95, "shirt": WEISS, "muster": 2, "mfarbe": ROT, "shorts": SCHWARZ, "hat": "kappe", "hcol": SCHWARZ, "wann": "mild"},
		{"who": "kind_m", "ball": true, "at": Vector2(5.6, 16.8), "face": Vector2(9.6, 16.9), "pose": "geht", "shirt": BLAU, "muster": 1, "shorts": ROT, "wann": "mild"},
		# zwei Freundinnen auf Handtüchern
		{"who": "guest_f", "at": Vector2(12.4, 16.6), "face": Vector2(10.2, 13.4), "pose": "bauch", "act": "handy", "tuch": [ROSA, WEISS], "shirt": FLIEDER, "shorts": WEISS, "shades": true, "wann": "warm"},
		{"who": "guest_f3", "at": Vector2(13.4, 15.9), "face": Vector2(11.4, 13.0), "pose": "ruecken", "act": "lesen", "tuch": [GELB, WEISS], "shirt": SCHWARZ, "muster": 4, "shorts": ROT, "shades": true, "wann": "warm"},
		# drei Typen mit Hund, Kühlbox in der Mitte
		{"who": "guest_m2", "at": Vector2(5.5, 7.6), "face": Vector2(6.3, 6.4), "pose": "boden", "beine": "schneider", "act": "trinken_reden", "ding": "dose", "tuch": [GRAU, SCHWARZ], "shirt": ROT, "shorts": SCHWARZ,
			"hat": "kappe", "hcol": WEISS, "look": Vector3(7.0, 2.9, 5.6), "wann": "warm"},
		{"who": "guest_m3", "at": Vector2(7.9, 6.9), "face": Vector2(6.3, 6.3), "pose": "boden", "beine": "knie", "act": "trinken", "ding": "flasche", "tuch": [ORANGE, WEISS], "shirt": SCHWARZ, "muster": 2, "mfarbe": GRAU,
			"shorts": SAND, "shades": true, "look": Vector3(5.6, 2.9, 7.4), "wann": "warm"},
		{"who": "guest_m", "at": Vector2(6.6, 4.9), "face": Vector2(6.3, 6.4), "pose": "boden", "beine": "halb", "act": "essen", "ding": "brot", "tuch": [GRUEN, WEISS], "shirt": TUERKIS, "muster": 3, "mfarbe": WEISS,
			"shorts": BLAU, "look": Vector3(6.4, 2.9, 7.0), "wann": "warm", "stufe": 1},
		# Picknicktische
		{"who": "oma", "auf": ["picknicktisch", 23.1, 1.2, -0.38, 1], "act": "trinken", "ding": "becher", "shirt": FLIEDER, "shorts": SAND, "hat": "sonnenhut", "takt": 16.0, "wann": "mild"},
		{"who": "opa", "auf": ["picknicktisch", 23.1, 1.2, 0.36, 1], "act": "reden", "shirt": WEISS, "muster": 3, "mfarbe": BLAU, "shorts": SAND, "hat": "kappe", "hcol": SAND, "wann": "mild"},
		{"who": "kind_f", "auf": ["picknicktisch", 23.1, 1.2, 0.30, -1], "act": "essen", "ding": "eis", "takt": 5.0, "shirt": GELB, "shorts": JEANS, "wann": "mild", "tall": 1.22},
		{"who": "guest_f4", "auf": ["picknicktisch", 23.1, 1.2, -0.36, -1], "act": "essen", "ding": "brot", "shirt": GRUEN, "shorts": WEISS, "wann": "mild", "stufe": 1},
		{"who": "guest_m4", "auf": ["picknicktisch", 25.6, 0.5, -0.3, 1], "act": "essen", "ding": "brot", "shirt": GRAU, "shorts": SCHWARZ, "shades": true, "wann": "mild", "stufe": 1},
		{"who": "guest_m2", "auf": ["picknicktisch", 25.6, 0.5, 0.2, -1], "act": "handy", "shirt": BLAU, "shorts": SAND, "wann": "mild", "stufe": 2},
		{"who": "guest_f2", "auf": ["picknicktisch", 28.1, -0.2, 0.3, 1], "act": "trinken_reden", "ding": "flasche", "shirt": ORANGE, "shorts": JEANS, "wann": "mild", "stufe": 1},
		{"who": "guest_f", "auf": ["picknicktisch", 28.1, -0.2, 0.3, -1], "act": "trinken", "ding": "becher", "shirt": WEISS, "muster": 4, "mfarbe": ROT, "shorts": ROT, "wann": "mild", "stufe": 1},
		# Holzstühle und Bänke: zuschauen, lesen, tippen
		{"who": "opa", "auf": ["holzstuhl", 13.7, 24.1, 0.33, 1], "act": "zuschauen", "shirt": TUERKIS, "shorts": GRAU, "hat": "sonnenhut", "hcol": SAND, "wann": "mild", "stufe": 1},
		{"who": "oma", "auf": ["holzstuhl", 13.7, 24.1, -0.33, 1], "act": "lesen", "buch": BLAU, "vorn": 0.13, "shirt": ROT, "muster": 4, "shorts": SCHWARZ, "wann": "mild", "stufe": 1},
		{"who": "guest_f3", "auf": ["holzstuhl", 21.6, 20.1, 0.0, 1], "act": "lesen", "shirt": WEISS, "shorts": JEANS, "hat": "sonnenhut", "hcol": WEISS, "wann": "mild"},
		{"who": "guest_m3", "auf": ["holzstuhl", 20.7, 23.3, 0.0, 1], "act": "handy", "shirt": GELB, "shorts": SCHWARZ, "wann": "mild", "stufe": 1},
		{"who": "guest_f", "auf": ["holzstuhl", 18.5, 25.7, 0.33, 1], "act": "trinken_reden", "ding": "becher", "shirt": TUERKIS, "shorts": WEISS, "shades": true, "hat": "sonnenhut", "hcol": WEISS, "wann": "mild", "stufe": 2},
		{"who": "guest_m2", "auf": ["holzstuhl", 18.5, 25.7, -0.33, 1], "act": "zuschauen", "shirt": WEISS, "muster": 1, "mfarbe": SCHWARZ, "shorts": GRUEN, "shades": true, "hat": "kappe", "hcol": GRUEN, "wann": "mild", "stufe": 2},
		# Terrasse vor dem Shop
		{"who": "guest_f2", "auf": ["plastikstuhl", 27.42, 15.24, 0.0, 1], "act": "trinken", "ding": "becher", "shirt": ROSA, "shorts": SCHWARZ, "wann": "mild", "ueber": true},
		{"who": "guest_f4", "auf": ["plastikstuhl", 28.7, 15.53, 0.0, 1], "act": "reden", "shirt": BLAU, "muster": 4, "shorts": WEISS, "shades": true, "wann": "mild"},
		{"who": "guest_m", "auf": ["plastikstuhl", 27.93, 18.46, 0.0, 1], "act": "handy", "shirt": GRAU, "shorts": BLAU, "wann": "mild", "stufe": 1},
		{"who": "guest_m4", "auf": ["plastikstuhl", 26.67, 18.16, 0.0, 1], "act": "essen", "ding": "eis", "takt": 6.0, "shirt": SCHWARZ, "shorts": SAND, "hat": "kappe", "hcol": ROT, "wann": "mild", "stufe": 2},
		# Boarder: Schwätzchen vor dem Shop, einer an den Umkleiden, einer mit dem Brett zum T2-Steg und zurück, zwei machen Pause
		{"who": "rider", "at": Vector2(23.0, 25.9), "face": Vector2(24.2, 25.2), "act": "reden", "helmet": 1, "outfit": {"vest": 3, "pants": 1}, "wann": "immer"},
		{"who": "guest_f4", "at": Vector2(24.2, 25.0), "face": Vector2(23.0, 25.8), "act": "helm", "hdesign": 5, "vest": 7, "shirt": SCHWARZ, "shorts": BLAU, "wann": "immer"},
		{"who": "rider", "haus": Vector2(8.95, 5.2), "hface": Vector2(8.4, 1.0), "act": "trinken", "ding": "flasche", "outfit": {"top": 4, "vest": 6, "pants": 3}, "helmet": 4, "wann": "immer", "stufe": 1},
		{"who": "rider", "way": [Vector2(24.5, 21.4), Vector2(23.2, 17.4), Vector2(23.0, 12.4), Vector2(19.2, 9.0), Vector2(14.6, 6.9), Vector2(9.6, 4.6), Vector2(9.0, 3.6), Vector2(14.9, 6.2), Vector2(19.9, 8.6), Vector2(23.4, 12.0), Vector2(23.2, 16.6)], "speed": 1.3, "every": 6, "pause": Vector2(5, 9),
			"act": "brett", "board": 3, "helmet": 2, "outfit": {"top": 5, "pants": 0}, "wann": "immer"},
		{"who": "guest_m4", "auf": ["holzstuhl", 14.6, 3.0, 0.33, 1], "act": "zuschauen", "vest": 5, "helmet": 6, "shirt": SCHWARZ, "shorts": BLAU, "wann": "immer"},
		{"who": "rider", "auf": ["holzstuhl", 14.6, 3.0, -0.33, 1], "act": "trinken_reden", "ding": "flasche", "hand": "r", "outfit": {"top": 0, "vest": 0, "pants": 1}, "helmet": 7, "wann": "immer", "stufe": 1},
		# Kundschaft im Shop bei den Brettern: Romy berät sie (RomyService)
		{"who": "guest_f3", "haus": Vector2(1.70, 2.76), "hface": Vector2(0.4, 2.45), "act": "", "kunde": true, "shirt": GRUEN, "muster": 1, "shorts": SAND, "wann": "immer"},
		# zwei schauen am Ufer zu
		{"who": "guest_f3", "at": Vector2(0.6, 6.0), "face": Vector2(-3.5, -14.0), "act": "zeigen", "shirt": ORANGE, "shorts": JEANS, "look": see, "wann": "mild"},
		{"who": "guest_m3", "at": Vector2(1.6, 5.5), "face": Vector2(-3.0, -14.0), "act": "trinken", "ding": "dose", "shirt": WEISS, "shorts": GRAU, "hat": "kappe", "hcol": GRUEN, "look": see, "wann": "mild", "stufe": 1},
	]


func setup(w: BeachWalk, q: int) -> void:
	walk = w
	quality = q
	var last: Dictionary = {}
	for d: Dictionary in _list():
		if d.has("folgt"):
			d["folgt"] = last
		last = d
		if int(d.get("stufe", 0)) <= quality:
			_queue.append(d)
	_build_things()
	var weather: Weather = w.game.weather
	weather.changed.connect(_season)
	_season()


## Wer ist bei diesem Wetter da?
func _season() -> void:
	var w: Weather = walk.game.weather
	var dry := w.rain_now < 0.2
	_level = 0.0
	if w.storm < 0.5 and w.snow_now < 0.1 and w.daylight > 0.25:
		_level = 1.0
		if dry and w.warm > 0.4:
			_level = 2.0 if w.warm < 0.72 or w.daylight < 0.4 else 3.0
	for s in _all:
		_show(s["g"], s["d"])
	for s in _sets:
		_show(s["node"], s)


func _here(d: Dictionary) -> bool:
	return _level >= float({"immer": 1.0, "mild": 2.0, "warm": 3.0}[d.get("wann", "mild")])


func _show(n: Node3D, d: Dictionary) -> void:
	var on := _here(d)
	n.visible = on
	for c in n.find_children("*", "CollisionShape3D", true, false):
		(c as CollisionShape3D).set_deferred("disabled", not on)


# ---------------------------------------------------------------- Aufbau

func _ground(x: float, z: float) -> float:
	return walk._floor_at(x, z)


func _build_one(d: Dictionary) -> void:
	var g := BeachGuest.new()
	add_child(g)
	d["seed"] = fposmod(_all.size() * 7.31 + 1.7, 40.0)
	var pos := Vector3.ZERO
	var yaw := 0.0
	if d.has("auf"):
		d["pose"] = "stuhl"
		var xf := _seat(d)
		pos = xf.origin
		yaw = xf.basis.get_euler().y
		if not d.has("look") and d["act"] in ["zuschauen", "lesen", "trinken_reden"] and d["auf"][0] != "picknicktisch":
			d["look"] = LAKE
	else:
		var p := Vector2.ZERO
		var f := Vector2.ONE
		if d.has("haus"):
			p = BeachWalk.house(d["haus"].x, d["haus"].y)
			f = BeachWalk.house(d["hface"].x, d["hface"].y)
		elif d.has("way"):
			p = d["way"][0]
			f = d["way"][1]
			d["pose"] = "geht"
		elif d.has("folgt"):
			d["pose"] = "geht"
			p = d["folgt"]["way"][0] + Vector2(1.0, 0.0)
			f = d["folgt"]["way"][1]
		else:
			p = d["at"]
			f = d["face"]
		pos = Vector3(p.x, _ground(p.x, p.y), p.y)
		yaw = atan2(f.x - p.x, f.y - p.y)
	g.position = pos
	g.rotation.y = yaw
	if d.has("tuch"):
		_towel(g, d["tuch"])
		g.position.y += 0.012
	if not g.setup(d):
		g.queue_free()
		return
	if d.get("pose", "") in ["boden", "ruecken", "bauch", "kniet"]:       # am Hang mitneigen
		_tilt_to_ground(g, yaw)
	_solid(g, d)
	if d.get("wagen", false):
		_pram(g)
	var s := {"g": g, "d": d, "due": 0.0, "last": 0.0, "next": 1, "wait": 0.0, "side": 0.0}
	d["_g"] = g
	if d.get("kunde", false):
		g.add_to_group(ShopInside.FIGUR)
	s["yaw"] = g.rotation.y
	_all.append(s)
	_show(g, d)


func _tilt_to_ground(n: Node3D, yaw: float) -> void:
	var x := n.position.x
	var z := n.position.z
	var up := Vector3(_ground(x - 0.7, z) - _ground(x + 0.7, z), 1.4, _ground(x, z - 0.7) - _ground(x, z + 0.7)).normalized()
	var axis := Vector3.UP.cross(up)
	n.basis = Basis(Vector3.UP, yaw)
	if axis.length() > 0.001:
		n.basis = Basis(axis.normalized(), Vector3.UP.angle_to(up)) * n.basis


## Sitzplatz auf dem Möbel, das der angegebenen Lage am nächsten steht (alle drei Arten schauen nach lokal -Z).
func _seat(d: Dictionary) -> Transform3D:
	var a: Array = d["auf"]
	var best := {}
	var best_d := INF
	for it: Dictionary in BeachProps.items(a[0]):
		if a[0] == "plastikstuhl" and not str(it["model"]).begins_with("plastikstuhl") or it["model"] == "Holztisch":
			continue
		var e := Vector2(float(it["x"]) - float(a[1]), float(it["z"]) - float(a[2])).length()
		if e < best_d:
			best_d = e
			best = it
	var xf := BeachProps.place(best, a[0] != "plastikstuhl")
	var k := xf.basis.get_scale().x
	var side: float = a[4]
	var local := Vector3(float(a[3]) / k, 0.0, 0.0)
	match a[0]:
		"picknicktisch":
			local.z = 0.74 * side
			d["seat"] = 0.44
			d["feet"] = 0.36
			d["lean"] = -0.12
		"holzstuhl":
			local.z = -0.03 - float(d.get("vorn", 0.0)) / k
			d["seat"] = (0.31 if best["model"] == "Bank_4" else 0.25) * k
			d["feet"] = 0.60 - float(d.get("vorn", 0.0))
			d["lean"] = 0.38
		_:
			local.z = 0.06
			d["seat"] = 0.43
			d["lean"] = 0.16
	var p := xf * local
	var dir := (xf.basis * Vector3(0.0, 0.0, -1.0)) * side
	dir = Vector3(dir.x, 0.0, dir.z).normalized()
	match a[0]:
		"picknicktisch":
			d["platte"] = _table(xf, 0.75, Vector2(0.975, 0.45), p, dir)
		"plastikstuhl":
			for it: Dictionary in BeachProps.items("plastikstuhl"):
				if it["model"] == "glastisch" and Vector2(float(it["x"]) - p.x, float(it["z"]) - p.z).length() < 1.1:
					d["platte"] = _table(BeachProps.place(it), 0.72, Vector2(0.35, 0.35), p, dir)
	var toe := p + dir * (float(d["feet"]) if d.has("feet") else 0.42)      # am Hang liegt der Boden vor dem Möbel tiefer oder höher
	d["boden"] = clampf(_ground(toe.x, toe.z) - p.y, -0.25, 0.2)
	return Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.z)), p)


## Tischplatte vor einem Sitz, vom Sitz aus gesehen: h = Oberkante, l/r = Abstand der Kante vor der linken/rechten Hand (INF = dort keine).
static func _table(xf: Transform3D, top: float, half: Vector2, p: Vector3, dir: Vector3) -> Dictionary:
	var inv := xf.affine_inverse()
	var left := Vector3(dir.z, 0.0, -dir.x)
	var out := {"h": (xf * (inv * (p + dir * 0.4) * Vector3(1, 0, 1) + Vector3(0.0, top, 0.0))).y - p.y, "l": INF, "r": INF}
	for side: String in ["l", "r"]:
		var o := p + left * (0.16 if side == "l" else -0.16)
		for i in 60:
			var q := inv * (o + dir * i * 0.01)
			if absf(q.x) < half.x and absf(q.z) < half.y:
				out[side] = i * 0.01
				break
	return out


## Kollision für den Spieler: Stehende Kapsel, Sitzende Zylinder, Liegende Kasten.
func _solid(g: Node3D, d: Dictionary) -> void:
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	body.collision_layer = BeachWalk.LAYER
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var tall := 1.7 if not BeachGuest.REAL.has(d["who"]) else float(BeachGuest.REAL[d["who"]])
	if d.get("pose", "") in BeachGuest.LYING:
		var b := BoxShape3D.new()
		b.size = Vector3(0.55, 0.5, 1.7)
		col.shape = b
		col.position.y = 0.2
	else:
		var c := CylinderShape3D.new()
		var low: bool = d.get("pose", "steht") in ["boden", "kniet"]
		c.radius = 0.34 if low else 0.23
		c.height = tall * (0.55 if low else 0.95)
		col.shape = c
		col.position.y = c.height * 0.5
	body.add_child(col)
	g.add_child(body)


## Handtuch: folgt dem Boden, gut 1 cm dick, mit Falten (unter der Figur flacher). a = [Farbe, Streifen, Breite, Länge]
func _towel(g: Node3D, a: Array) -> void:
	var size := Vector2(float(a[2]) if a.size() > 2 else 0.95, float(a[3]) if a.size() > 3 else 1.95)
	var xf := Transform3D(Basis(Vector3.UP, g.rotation.y), g.position)
	var sd := g.position.x * 3.7 + g.position.z * 1.9
	# Boden nur grob abtasten (die Geländehöhe ist teuer), dazwischen geradlinig
	const GX := 6
	const GZ := 12
	var soil := PackedFloat32Array()
	for iz in GZ + 1:
		for ix in GX + 1:
			var w := xf * Vector3((ix / float(GX) - 0.5) * size.x, 0.0, (iz / float(GZ) - 0.5) * size.y)
			soil.append(_ground(w.x, w.z) - g.position.y)
	var nx := int(size.x / 0.025)
	var nz := int(size.y / 0.025)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# ein Ring mehr als das Tuch: die Kante fällt bis in den Sand
	for iz in range(-1, nz + 2):
		for ix in range(-1, nx + 2):
			var u := clampf(ix / float(nx), 0.0, 1.0)
			var v := clampf(iz / float(nz), 0.0, 1.0)
			var skirt := ix < 0 or iz < 0 or ix > nx or iz > nz
			var q := Vector3((u - 0.5) * size.x, 0.0, (v - 0.5) * size.y)
			var side := smoothstep(0.45, 1.0, maxf(absf(u * 2.0 - 1.0), absf(v * 2.0 - 1.0)))
			# Kanten nicht schnurgerade
			q.x += (0.014 * sin(v * 7.0 + sd) + 0.006 * sin(v * 19.0 + sd * 2.0)) * (u * 2.0 - 1.0)
			q.z += (0.012 * sin(u * 5.0 + sd * 1.3) + 0.005 * sin(u * 13.0 + sd)) * (v * 2.0 - 1.0)
			var h := 0.0
			for k in 5:          # Falten: schmale Wülste schräg über das Tuch, laufen aus
				var ang := sd * 1.7 + k * 1.25
				var along := Vector2(cos(ang), sin(ang))
				var c := Vector2(sin(sd + k * 2.4) * 0.42 * size.x, sin(sd * 0.7 + k * 4.1) * 0.42 * size.y)
				var p := Vector2(q.x, q.z) - c
				var d := p.dot(along.orthogonal()) + 0.03 * sin(p.dot(along) * 9.0 + k)
				h += exp(-pow(d / 0.022, 2.0) - pow(p.dot(along) / 0.30, 2.0)) * lerpf(0.007, 0.022, side)
			h += (0.003 + 0.004 * side) * (1.0 + sin(q.x * 17.0 + sd) * sin(q.z * 13.0 + sd * 0.6))
			var fx := minf(u * GX, GX - 0.001)
			var fz := minf(v * GZ, GZ - 0.001)
			var o := int(fz) * (GX + 1) + int(fx)
			var ground := lerpf(lerpf(soil[o], soil[o + 1], fposmod(fx, 1.0)), lerpf(soil[o + GX + 1], soil[o + GX + 2], fposmod(fx, 1.0)), fposmod(fz, 1.0))
			q.y = ground + (0.012 + minf(h, 0.03) if not skirt else -0.02)
			if skirt:
				q.x += 0.004 * signf(ix - nx * 0.5) * float(ix < 0 or ix > nx)
				q.z += 0.004 * signf(iz - nz * 0.5) * float(iz < 0 or iz > nz)
			st.set_uv(Vector2(u, v) * size)
			st.add_vertex(q)
	var row := nx + 3
	for iz in nz + 2:
		for ix in nx + 2:
			var i := iz * row + ix
			for k: int in [i, i + 1, i + row, i + 1, i + row + 1, i + row]:
				st.add_index(k)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Fabric.towel(a[0], a[1], size)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true                       # bleibt gerade, auch wenn die Figur mit dem Hang kippt
	g.add_child(mi)
	mi.global_transform = xf


func _pram(g: Node3D) -> void:
	var n := Node3D.new()
	n.position = Vector3(0.0, 0.0, 0.94)
	g.add_child(n)
	n.add_child(ding("kinderwagen"))
	var baby := BeachGuest.new()
	n.add_child(baby)
	baby.position = Vector3(0.0, 0.445, -0.09)
	if baby.setup({"who": "baby", "tall": 0.66, "pose": "stuhl", "seat": 0.03, "lean": 0.35, "feet": 0.24, "act": "nuckeln", "shirt": WEISS, "shorts": TUERKIS, "hat": "sonnenhut", "hcol": GELB}):
		g.set_meta("baby", baby)
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	body.collision_layer = BeachWalk.LAYER
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(0.55, 1.0, 0.95)
	col.shape = b
	col.position.y = 0.5
	body.add_child(col)
	n.add_child(body)


func _thing(ding_name: String, x: float, z: float, yaw := 0.0, col := Color.WHITE, wann := "warm", lift := 0.0) -> Node3D:
	var n := ding(ding_name, col)
	n.position = Vector3(x, _ground(x, z) + lift, z)
	n.rotation.y = yaw
	add_child(n)
	_sets.append({"node": n, "wann": wann})
	return n


## Handtuch ohne Gast, Füße zum See.
func _free_towel(x: float, z: float, col: Array) -> void:
	var n := Node3D.new()
	n.position = Vector3(x, _ground(x, z) + 0.012, z)
	n.rotation.y = atan2(LAKE.x - x, LAKE.z - z)
	add_child(n)
	_towel(n, col)
	towels.append(n)
	_sets.append({"node": n, "wann": "warm"})


func _umbrella(x: float, z: float, lean: Vector2, col: Color, wann := "warm") -> void:
	var n := Node3D.new()
	n.position = Vector3(x, _ground(x, z), z)
	n.basis = Basis(Vector3(lean.y, 0.0, -lean.x).normalized(), lean.length())
	n.add_child(ding("schirm_stock"))
	var t := ding("schirm_tuch", col)
	t.position.y = 2.04
	n.add_child(t)
	var body := StaticBody3D.new()
	body.collision_layer = BeachWalk.LAYER
	body.collision_mask = 0
	var c := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = 0.05
	cy.height = 2.0
	c.shape = cy
	c.position.y = 1.0
	body.add_child(c)
	n.add_child(body)
	add_child(n)
	_sets.append({"node": n, "wann": wann})


func _build_things() -> void:
	# Familie
	_umbrella(10.25, 13.75, Vector2(0.05, -0.10), TUERKIS)
	_thing("sandburg", 7.0, 10.9, 0.4)
	_thing("eimer", 6.55, 10.35, 0.0, ROT)
	_thing("kuehlbox", 9.85, 15.35, 0.7)
	_thing("tasche", 10.35, 14.75, 0.3, ORANGE)
	_thing("schuhe", 8.4, 14.6, -2.2, ROSA)
	_thing("schuhe", 12.2, 11.5, 1.2, BLAU)
	# Freundinnen
	_umbrella(13.75, 17.0, Vector2(-0.06, -0.08), ROSA)
	_thing("tasche", 14.35, 16.3, 1.1, TUERKIS)
	_thing("schuhe", 11.8, 17.7, 0.5, SCHWARZ)
	_thing("flasche", 12.95, 15.0, 0.0, Color.WHITE, "warm", 0.09)
	# Kumpels
	_thing("kuehlbox", 6.75, 6.45, 0.35)
	_thing("dose", 6.1, 6.75, 0.0, Color.WHITE, "warm", 0.055)
	_thing("dose", 7.2, 7.1, 0.0, Color.WHITE, "warm", 0.055)
	_thing("schuhe", 8.8, 7.5, 0.9, SAND)
	_dog(5.0, 6.0, atan2(1.2, 0.5))
	_free_towel(12.7, 20.2, [BLAU, WEISS])
	_free_towel(11.6, 21.4, [ORANGE, GELB])
	# auf den Tischen (die Mitte bleibt frei für das, was Ava bringt: AvaService.ZIELE)
	_on_table("picknicktisch", 23.1, 1.2, [["kuehlbox", 0.72, 0.0, 0.0]])
	_on_table("picknicktisch", 25.6, 0.5, [["pommes", 0.45, 0.15, 0.0], ["dose", 0.6, -0.2, 0.06]])
	_on_table("picknicktisch", 28.1, -0.2, [["tasche", 0.6, 0.0, 0.0]])


## Dinge auf einem Tisch: [Ding, x, z (Tischraum), halbe Höhe des Dings; -1 = flach hinlegen]
func _on_table(kind: String, x: float, z: float, things: Array) -> void:
	for it: Dictionary in BeachProps.items("plastikstuhl" if kind == "glastisch" else kind):
		if it["model"] != kind or Vector2(float(it["x"]) - x, float(it["z"]) - z).length() > 1.0:
			continue
		var xf := BeachProps.place(it, kind != "glastisch")
		for t: Array in things:
			var n := ding(t[0], ORANGE if t[0] == "tasche" else Color.WHITE)
			var flat := float(t[3]) < 0.0
			n.transform = xf * Transform3D(Basis(Vector3.UP, float(t[1]) * 9.0) * (Basis(Vector3.RIGHT, PI * 0.5) if flat else Basis.IDENTITY),
				Vector3(t[1], (0.75 if kind != "glastisch" else 0.722) + (0.006 if flat else float(t[3])), t[2]))
			add_child(n)
			_sets.append({"node": n, "wann": "mild"})
		return


# ---------------------------------------------------------------- Hund

func _dog(x: float, z: float, yaw: float) -> void:
	var n := Node3D.new()
	n.position = Vector3(x, _ground(x, z) - 0.005, z)
	n.rotation.y = yaw
	add_child(n)
	n.add_child(ding("hund"))
	var head := ding("hund_kopf")
	head.position = Vector3(0.0, 0.575, 0.115)
	n.add_child(head)
	var tail := ding("hund_schwanz")
	tail.position = Vector3(0.0, 0.055, -0.27)
	n.add_child(tail)
	_solid(n, {"who": "kleinkind", "pose": "boden"})
	_sets.append({"node": n, "wann": "warm"})
	_dogs.append({"n": n, "head": head, "tail": tail, "yaw": 0.0, "pitch": 0.0})


## Schaut umher, zum Spieler, wenn er kommt (dann wedelt er schneller), hechelt.
func _step_dog(s: Dictionary, delta: float, me: Vector3) -> void:
	var n: Node3D = s["n"]
	if not n.visible:
		return
	var t := Time.get_ticks_msec() * 0.001
	var to := n.to_local(me + Vector3(0.0, 1.4, 0.0)) - (s["head"] as Node3D).position
	var near := to.length() < 5.0
	var part := floorf(t / 4.0)
	var yaw := (StandPose._rnd(int(part), 3.0) - 0.5) * 1.6
	var pitch := (StandPose._rnd(int(part), 8.0) - 0.4) * 0.35
	if near and to.z > -0.3:
		yaw = clampf(atan2(to.x, to.z), -1.3, 1.3)
		pitch = clampf(-atan2(to.y, Vector2(to.x, to.z).length()), -0.7, 0.3)
	s["yaw"] = lerpf(s["yaw"], yaw, 1.0 - exp(-5.0 * delta))
	s["pitch"] = lerpf(s["pitch"], pitch, 1.0 - exp(-5.0 * delta))
	(s["head"] as Node3D).basis = Basis(Vector3.UP, s["yaw"]) * Basis(Vector3.RIGHT, float(s["pitch"]) + 0.012 * sin(t * 16.0)) \
		* Basis(Vector3.BACK, 0.18 * sin(t * 0.7) * (1.0 if near else 0.4))
	var lieb: bool = s.get("lieb", false)
	(s["tail"] as Node3D).rotation.y = (0.7 if lieb else (0.55 if near else 0.22)) * sin(t * (18.0 if lieb else (13.0 if near else 5.0)))


# ---------------------------------------------------------------- Ablauf

func _process(delta: float) -> void:
	if walk == null or walk._body == null:
		return
	for _i in PER_FRAME:
		if _queue.is_empty():
			break
		_build_one(_queue.pop_front())
	var me := walk._body.position
	var cam := get_viewport().get_camera_3d()
	var left := BUDGET
	var n := _all.size()
	for s in _all:                            # erst alle bewegen, immer in derselben Reihenfolge (sonst zittert, wer nebenher geht)
		if not (s["g"] as Node3D).visible:
			continue
		var g: BeachGuest = s["g"]
		if FistBump.held(g) and g.d.get("pose", "steht") != "stuhl":
			_turn_to(g, FistBump.yaw_to_me(g), delta)
			s["zurueck"] = not s["d"].has("way")
		elif s.get("zurueck", false):              # nach dem Fistbump wieder so stehen wie vorher
			_turn_to(g, s["yaw"], delta)
			s["zurueck"] = absf(angle_difference(g.rotation.y, s["yaw"])) > 0.02
		elif s["d"].has("way"):
			g.turn = 0.0
			_go(s, delta, me)
		elif s["d"].has("folgt"):
			_follow(s, delta)
		elif s["d"].has("ball"):
			_play(s, delta)
	for k in n:
		var s: Dictionary = _all[(k + _turn) % n]
		var g: BeachGuest = s["g"]
		if not g.visible:
			continue
		var d: Dictionary = s["d"]
		s["due"] = float(s["due"]) - delta
		s["last"] = float(s["last"]) + delta
		if cam == null or float(s["due"]) > 0.0:
			continue
		var dist := cam.global_position.distance_to(g.position)
		if dist > 3.0 and not (cam.is_position_in_frustum(g.position + Vector3(0, 0.3, 0)) or cam.is_position_in_frustum(g.position + Vector3(0, 1.6, 0))):
			continue
		var moves := d.has("way") or d.has("folgt") or d.has("ball")
		var near := dist < (16.0 if moves else 7.0) or FistBump.held(g)      # wer läuft, wird in jedem Bild gerechnet: sonst rutschen die Füße ruckweise
		if not near:
			if left <= 0:
				continue
			left -= 1
		var slow := 1.0 if moves else 2.0
		s["due"] = 0.0 if near else (0.022 if dist < 14.0 else (0.05 if dist < 25.0 else 0.11)) * slow
		g.me = me
		g.pose(minf(float(s["last"]), 0.25))
		if g.has_meta("baby") and dist < 14.0:
			(g.get_meta("baby") as BeachGuest).pose(minf(float(s["last"]), 0.25))
		s["last"] = 0.0
	_turn = (_turn + BUDGET) % maxi(n, 1)
	for s in _dogs:
		_step_dog(s, delta, me)
	if _ball != null:
		_ball.visible = _here({"wann": "mild"})


## Bleibt stehen und dreht sich mit kleinen Schritten zu yaw.
func _turn_to(g: BeachGuest, yaw: float, delta: float) -> void:
	g.speed = move_toward(g.speed, 0.0, delta * 4.0)
	var by := clampf(angle_difference(g.rotation.y, yaw) * (1.0 - exp(-6.0 * delta)), -3.0 * delta, 3.0 * delta)
	g.rotation.y += by
	g.turn = clampf(absf(by) / maxf(delta, 0.001) - 0.25, 0.0, 1.0) * 0.4
	g.add_way(absf(by) * 0.25)


## Weg im Kreis; steht der Spieler davor, warten sie kurz bzw. gehen außen herum.
func _go(s: Dictionary, delta: float, me: Vector3) -> void:
	var g: BeachGuest = s["g"]
	var d: Dictionary = s["d"]
	var way: Array = d["way"]
	var here := Vector2(g.position.x, g.position.z)
	var goal: Vector2 = way[s["next"]]
	var to := goal - here
	var want: float = d["speed"]
	s["wait"] = float(s["wait"]) - delta
	if float(s["wait"]) > 0.0:
		want = 0.0
	elif to.length() < 0.6:
		if int(s["next"]) % int(d["every"]) == 0:
			s["wait"] = randf_range(d["pause"].x, d["pause"].y)
		s["next"] = (int(s["next"]) + 1) % way.size()
		return
	var you := Vector2(me.x, me.z)
	var gap := you - here
	var ahead := Vector2(sin(g.rotation.y), cos(g.rotation.y))
	var ava: Node3D = AvaService.ava if is_instance_valid(AvaService.ava) else null
	if want > 0.0 and d.get("wagen", false):               # mit dem Kinderwagen: Ava mit dem Essen vorbeilassen
		if ava:
			var ag := Vector2(ava.position.x, ava.position.z) - here
			if ag.length() < 2.3 and ag.normalized().dot(ahead) > 0.35:
				want = 0.0
	elif want > 0.0:                                       # an anderen Laufenden, Kinderwagen und Ava vorbei
		var nah: Array[Vector2] = []
		if ava:
			nah.append(Vector2(ava.position.x, ava.position.z) - here)
		for o in _all:
			var og: BeachGuest = o["g"]
			if og == g or not og.visible or not (o["d"].has("way") or o["d"].has("folgt")):
				continue
			nah.append(Vector2(og.position.x, og.position.z) - here)
			if o["d"].get("wagen", false):
				var w := og.position + og.basis.z * 0.95
				nah.append(Vector2(w.x, w.z) - here)
		nah = nah.filter(func(p: Vector2) -> bool: return p.length() < 2.8)
		var dir := to.normalized()
		var weit := minf(2.0, to.length())
		if not nah.is_empty() and AvaService._frei(nah, dir, weit) < AvaService.PLATZ:
			to = AvaService.freie_richtung(nah, dir, weit, s.get("vorbei", 1.0))
			s["vorbei"] = signf(dir.cross(to))
	var room := 2.1 if d.get("wagen", false) else 1.2
	if want > 0.0 and gap.length() < room + 1.2 and gap.normalized().dot(ahead) > 0.2:
		var side := signf(gap.cross(ahead))
		if side == 0.0:
			side = 1.0
		if gap.length() < room:
			want = 0.0                             # erst einmal stehen bleiben
			to = to.normalized().rotated(side * 0.9) if not d.get("wagen", false) else to
			if not d.get("wagen", false):
				want = 0.5
		else:
			to = to.normalized().rotated(side * 0.6)
	g.speed = move_toward(g.speed, want, delta * 2.5)
	if g.speed > 0.02:
		g.rotation.y = lerp_angle(g.rotation.y, atan2(to.x, to.y), 1.0 - exp(-(2.0 if d.get("wagen", false) else 4.0) * delta))
		var p := here + Vector2(sin(g.rotation.y), cos(g.rotation.y)) * g.speed * delta
		if p.distance_to(you) < 0.45:
			return
		g.position = Vector3(p.x, lerpf(g.position.y, _ground(p.x, p.y), 1.0 - exp(-12.0 * delta)), p.y)
		g.add_way(g.speed * delta)


## Geht neben jemandem her: weiche Feder auf den Platz neben der Anführerin, Blick in ihre Richtung bzw. dorthin, wohin er wirklich geht.
func _follow(s: Dictionary, delta: float) -> void:
	var g: BeachGuest = s["g"]
	var d: Dictionary = s["d"]
	var lead: BeachGuest = (d["folgt"] as Dictionary).get("_g")
	if lead == null:
		return
	var rel := lead.transform.affine_inverse() * g.position
	var side: float = s.get("seite", 1.0)        # dreht sie um, geht er eben auf ihrer anderen Seite weiter statt um den Wagen herum
	if rel.x * side < -0.3:
		side = -side
	s["seite"] = side
	var goal3 := lead.position + lead.basis * Vector3(float(d["neben"]) * side, 0.0, 0.25)
	var goal := Vector2(goal3.x, goal3.z)
	var ahead := Vector2(sin(lead.rotation.y), cos(lead.rotation.y))
	var here := Vector2(g.position.x, g.position.z)
	var v: Vector2 = s.get("vel", Vector2.ZERO)
	var gap := goal - here
	var idle: bool = s.get("steht", false)       # steht sie, bleibt er auch stehen und zupft nicht nach
	idle = gap.length() < (0.45 if idle else 0.12) and lead.speed < 0.05
	s["steht"] = idle
	var want := Vector2.ZERO if idle else (ahead * lead.speed + gap * 1.3).limit_length(1.7)
	if rel.z > -0.4 and rel.z < 1.8 and rel.x * side < 0.65:          # Platz für den schwenkenden Wagen
		var out := lead.basis.x * side * (0.65 - rel.x * side) * 3.0
		want += Vector2(out.x, out.z)
	v = v.lerp(want, 1.0 - exp(-3.0 * delta))
	if idle:
		v = v.move_toward(Vector2.ZERO, delta * 0.4)
	s["vel"] = v
	g.speed = v.length()
	if g.speed > 0.02:
		var face := ahead.lerp(v.normalized(), smoothstep(0.35, 0.8, g.speed)) if v.dot(ahead) > 0.0 or g.speed > 0.4 else ahead
		g.rotation.y = lerp_angle(g.rotation.y, atan2(face.x, face.y), 1.0 - exp(-3.0 * delta))
		var p := here + v * delta
		g.position = Vector3(p.x, lerpf(g.position.y, _ground(p.x, p.y), 1.0 - exp(-12.0 * delta)), p.y)
		g.add_way(g.speed * delta)


# ---------------------------------------------------------------- Ballspiel am Hang

const BALL_R := 0.12
const BALL_ROLL := 7.0               # m/s² je Steigung: Hangabtrieb eines rollenden Balls (g · 5/7)
const BALL_BRAKE := 0.45             # m/s² Rollwiderstand auf Sand
const REACH := 0.50                  # so weit vor dem Jungen trifft der Fuß den Ball
const SWING := 0.24                  # s vom Ausholen bis zum Treffer

## Gefälle des Bodens (zeigt bergab), über 1 m gemittelt.
func _downhill(p: Vector2) -> Vector2:
	return Vector2(_ground(p.x - 0.5, p.y) - _ground(p.x + 0.5, p.y), _ground(p.x, p.y - 0.5) - _ground(p.x, p.y + 0.5))


func _roll(p: Vector2, v: Vector2, delta: float) -> Vector2:
	var pull := _downhill(p) * BALL_ROLL
	if v.length() < 0.05 and pull.length() < BALL_BRAKE:
		return Vector2.ZERO
	v += pull * delta
	return v.move_toward(Vector2.ZERO, (BALL_BRAKE + 0.05 * v.length_squared()) * delta)


## Der Junge steht unten am Hang, schießt den Ball hoch, wartet, bis er wieder herunterrollt, geht ihm die paar Schritte entgegen
## und schießt erneut: mal direkt, mal stoppt er ihn erst mit der Sohle. Der Ball folgt nur Hang, Rollwiderstand und Tritten.
func _play(s: Dictionary, delta: float) -> void:
	var g: BeachGuest = s["g"]
	var d: Dictionary = s["d"]
	var up := ((d["face"] as Vector2) - (d["at"] as Vector2)).normalized()
	var here := Vector2(g.position.x, g.position.z)
	if _ball == null:
		_ball = ding("ball", ROT)
		_ball.scale = Vector3.ONE * BALL_R / 0.15
		add_child(_ball)
		_ball_p = here + up * REACH
		_ball_v = Vector2.ZERO
		s["mode"] = "halt"
		s["wait"] = 1.0
	var hop: float = s.get("hop", 0.0)
	var mode: String = s["mode"]
	s["wait"] = float(s["wait"]) - delta
	var gap := _ball_p - here
	g.kick += delta
	match mode:
		"halt":                               # Ball liegt vor ihm, Fuß darauf; dann ausholen
			_ball_v = _ball_v.move_toward(Vector2.ZERO, delta * 14.0)
			g.foot = move_toward(g.foot, 1.0 if float(s["wait"]) > 0.35 else 0.0, delta * 6.0)
			if float(s["wait"]) <= 0.0:
				mode = "schuss"
				g.kick = -SWING
		"schuss":
			g.foot = move_toward(g.foot, 0.0, delta * 8.0)
			if g.kick >= 0.0:
				if gap.length() < REACH + 0.3:
					var aim := (d["at"] as Vector2) + up * 5.0 - _ball_p       # immer wieder den Hang hoch, nie genau gleich
					_ball_v = aim.normalized().rotated(randf_range(-0.13, 0.13)) * randf_range(3.1, 4.0)
					hop = randf_range(0.3, 1.3)
				mode = "warten"
				s["stopp"] = randf() < 0.45
				s["wait"] = 0.5                # ausschwingen lassen
	if mode == "warten":
		# wo kommt der Ball an? Flugbahn voraus rechnen, bis er auf der Höhe des Jungen ist oder liegen bleibt
		s["denk"] = float(s.get("denk", 0.0)) - delta
		if float(s["denk"]) <= 0.0:
			s["denk"] = 0.15
			var p := _ball_p
			var v := _ball_v
			var eta := 0.0
			while eta < 7.0:
				v = _roll(p, v, 0.08)
				p += v * 0.08
				eta += 0.08
				if v == Vector2.ZERO or v.dot(up) < 0.0 and (p - (d["at"] as Vector2)).dot(up) < REACH:
					break
			s["ziel"] = p - up * REACH
		var eta_hit := (gap.length() - REACH) / maxf(_ball_v.length(), 0.05)
		if gap.length() < 1.6 and gap.dot(up) > 0.0 and absf(gap.cross(up)) < 0.22 and _ball_v.dot(up) <= 0.0:
			if (_ball_v.length() < 0.15 and gap.length() < REACH + 0.12) or (bool(s["stopp"]) and eta_hit < 0.02):
				mode = "halt"
				s["wait"] = randf_range(0.9, 2.2)
			elif not bool(s["stopp"]) and _ball_v.length() > 0.3 and eta_hit < SWING:
				mode = "schuss"
				g.kick = -SWING
			elif bool(s["stopp"]) and eta_hit < 0.25:
				g.foot = move_toward(g.foot, 1.0, delta * 5.0)
	s["mode"] = mode
	# laufen: seitlich unter den Ball, Blick zum Ball
	var to: Vector2 = (s.get("ziel", here) as Vector2) - here if mode == "warten" and float(s["wait"]) <= 0.0 else Vector2.ZERO
	var go := (to * 2.2).limit_length(2.6 if to.length() > 1.2 else 1.3) if to.length() > (0.05 if g.speed > 0.05 else 0.14) else Vector2.ZERO
	var v_me: Vector2 = (s.get("vel", Vector2.ZERO) as Vector2).lerp(go, 1.0 - exp(-7.0 * delta))
	if go == Vector2.ZERO and v_me.length() < 0.06:
		v_me = Vector2.ZERO
	s["vel"] = v_me
	g.speed = v_me.length()
	var face := gap.normalized() if gap.length() > 0.2 else up
	if mode != "warten":
		face = up.lerp(face, 0.5)
	if g.speed > 0.7:
		face = v_me.normalized() if v_me.normalized().dot(face) > -0.3 else face
	g.rotation.y = lerp_angle(g.rotation.y, atan2(face.x, face.y), 1.0 - exp(-6.0 * delta))
	if g.speed > 0.0:
		var p := here + v_me * delta
		if p.distance_to(Vector2(walk._body.position.x, walk._body.position.z)) > 0.5:
			g.position = Vector3(p.x, lerpf(g.position.y, _ground(p.x, p.y), 1.0 - exp(-12.0 * delta)), p.y)
			g.add_way(g.speed * delta * (1.0 if v_me.dot(face) > -0.1 else -1.0))
	g.watch = Vector3(_ball_p.x, _ball_y + BALL_R, _ball_p.y)
	# der Spieler kann ihn anstoßen
	var you := walk._body.position
	var off := _ball_p - Vector2(you.x, you.z)
	if off.length() < 0.38 and absf(you.y - _ball_y) < 0.5:
		var push := Vector2(walk._body.velocity.x, walk._body.velocity.z)
		_ball_v = off.normalized() * maxf(push.length() + 0.9, 0.9) if push.length() > 0.3 else _ball_v.bounce(off.normalized()) * 0.4 if _ball_v.dot(off) < 0.0 else _ball_v
	if mode != "halt":
		_ball_v = _roll(_ball_p, _ball_v, delta)
		if _ground(_ball_p.x, _ball_p.y) < 0.35 and _ball_v.dot(up) < 0.0:      # nicht in den See
			_ball_v = _ball_v.move_toward(Vector2.ZERO, delta * 8.0)
	_ball_p += _ball_v * delta
	# Höhe: rollt auf dem Boden, nach dem Schuss ein kleiner Hüpfer
	var floor_y := _ground(_ball_p.x, _ball_p.y)
	_ball_y += hop * delta
	hop -= 9.8 * delta
	if _ball_y <= floor_y or _ball_y > floor_y + 1.0:
		_ball_y = floor_y
		hop = -hop * 0.35 if hop < -0.8 else 0.0
	elif hop <= 0.0 and _ball_y < floor_y + 0.02:
		_ball_y = floor_y
	s["hop"] = hop
	var axis := Vector3(_ball_v.y, 0.0, -_ball_v.x)
	var turn := _ball.basis.orthonormalized()
	if axis.length() > 0.02:
		turn = (Basis(axis.normalized(), axis.length() * delta / BALL_R) * turn).orthonormalized()
	_ball.basis = turn.scaled(Vector3.ONE * BALL_R / 0.15)
	_ball.position = Vector3(_ball_p.x, _ball_y + BALL_R, _ball_p.y) - _ball.basis * Vector3(0.0, 0.15, 0.0)
