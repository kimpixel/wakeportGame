class_name Geo
extends RefCounted
## Echte Geodaten des Raunheimer Waldsees (siehe tools/fetch_geodata.mjs).
##
## Spielkoordinaten: Ursprung = Startmast T2, -Z zeigt entlang des T2-Seils (fast genau Osten),
## +X zeigt rechts davon (fast genau Süden). y = Höhe über dem Wasserspiegel.

const DIR := "res://assets/geo/"

static var water_level := 0.0
static var origin := Vector2.ZERO        # UTM (E, N) des T2-Startmasts
static var dir_u := Vector2(1, 0)        # Einheitsvektor entlang T2 in UTM (E, N)
static var area := Rect2()               # Datengebiet relativ zum Ursprung (dE, dN), Position = Südwest-Ecke
static var core := Rect2()               # hochaufgelöstes Luftbild relativ zum Ursprung
static var masts := {}                   # Name -> Vector3 in Spielkoordinaten (y = 0)

static var _w := 0
static var _h := 0
static var _terrain := PackedByteArray()
static var _canopy := PackedByteArray()
static var _cw := 0
static var _ch := 0
static var _loaded := false
# Von Hand geformter Strandboden (Blender-Master, tools/strand/master.py): Unterschied zu den Geodaten in m, feines Raster
static var fix_rect := Rect2()           # relativ zum Ursprung (dE, dN), leer = nichts geformt
static var _fix := PackedFloat32Array()
static var _fix_w := 0
static var _fix_step := 0.5
# Trampelpfade und zertretene Stellen (in Blender gezeichnet) sind eingedellt; überlagerte Pfade zählen zusammen.
# Alpha in strand_spuren.png: 1 = eben, 0 = so tief wie DENT_LAYERS Pfade (LAGEN in strand_panel.py)
const DENT := 0.05                       # m, Tiefe eines Pfads bei voller Kraft (gleich in boden.py pfade_tief)
const DENT_LAYERS := 5.0
const DENT_RIM := 0.01                  # m, aufgeworfener Rand
static var _dent := PackedByteArray()
static var _dent_w := 0
static var _dent_h := 0
static var _dent_rect := Rect2()         # relativ zum Ursprung (dE, dN)


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "geo.json"))
	water_level = meta["water_level"]
	var m: Dictionary = meta["masts"]
	var a: Array = m["t2_start"]
	var b: Array = m["t2_end"]
	origin = Vector2(a[0], a[1])
	dir_u = (Vector2(b[0], b[1]) - origin).normalized()
	var ar: Dictionary = meta["area"]
	_w = int(ar["w"])
	_h = int(ar["h"])
	area = Rect2(float(ar["e0"]) - origin.x, float(ar["n0"]) - origin.y, _w, _h)
	var co: Dictionary = meta["core"]
	core = Rect2(float(co["e0"]) - origin.x, float(co["n0"]) - origin.y,
		float(co["e1"]) - float(co["e0"]), float(co["n1"]) - float(co["n0"]))
	var cm: Dictionary = meta["canopy"]
	_cw = int(cm["w"])
	_ch = int(cm["h"])
	for key: String in m:
		var p: Array = m[key]
		var g := utm_to_game(float(p[0]), float(p[1]))
		masts[key] = Vector3(g.x, 0.0, g.y)
	# Die Endmasten stehen weiter draußen als in den Daten (Bahnen sind länger, siehe Lake.END_EXTEND)
	for t: String in ["t1", "t2"]:
		var sa: Vector3 = masts[t + "_start"]
		var sb: Vector3 = masts[t + "_end"]
		masts[t + "_end"] = sb + (sb - sa).normalized() * Lake.END_EXTEND
	_terrain = FileAccess.get_file_as_bytes(DIR + "terrain.bin")
	_canopy = FileAccess.get_file_as_bytes(DIR + "canopy.bin")
	if FileAccess.file_exists(DIR + "strand_hoehe.json"):
		var f: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "strand_hoehe.json"))
		_fix_w = int(f["w"])
		_fix_step = f["raster"]
		for v: float in f["mm"]:
			_fix.append(v * 0.001)
		fix_rect = Rect2(core.position + Vector2(f["c0"], f["r0"]) * _fix_step, Vector2(_fix_w - 1, int(f["h"]) - 1) * _fix_step)
	_load_dents()


## Tiefe aus der Spurenkarte (nur der Ausschnitt mit Dellen).
static func _load_dents() -> void:
	if not FileAccess.file_exists(DIR + "strand_spuren.json"):
		return
	var im := (load(DIR + "strand_spuren.png") as Texture2D).get_image()
	if im == null or im.is_empty():      # ohne Grafik (--headless) gibt es kein Bild
		return
	if im.is_compressed():
		im.decompress()
	im.convert(Image.FORMAT_RGBA8)
	var full := im.get_size()
	var data := im.get_data()
	var used := Rect2i()
	for y in range(0, full.y, 4):                 # jeder vierte Bildpunkt reicht (Spuren sind breiter), spart Ladezeit
		for x in range(0, full.x, 4):
			if data[(y * full.x + x) * 4 + 3] < 254:
				used = Rect2i(x, y, 1, 1) if used.size == Vector2i.ZERO else used.expand(Vector2i(x, y))
	if used.size == Vector2i.ZERO:
		return
	used = used.grow(6).intersection(Rect2i(Vector2i.ZERO, full))
	_dent_w = used.size.x
	_dent_h = used.size.y
	_dent.resize(_dent_w * _dent_h)
	for y in _dent_h:
		for x in _dent_w:
			_dent[y * _dent_w + x] = 255 - data[((y + used.position.y) * full.x + x + used.position.x) * 4 + 3]
	var sr: Array = (JSON.parse_string(FileAccess.get_file_as_string(DIR + "strand_spuren.json")) as Dictionary)["rect"]
	var px := Vector2((float(sr[2]) - float(sr[0])) * core.size.x / full.x, (float(sr[3]) - float(sr[1])) * core.size.y / full.y)
	var corner := Vector2(core.position.x + float(sr[0]) * core.size.x, core.end.y - float(sr[1]) * core.size.y)    # Nordwest-Ecke des Bilds
	_dent_rect = Rect2(corner.x + used.position.x * px.x, corner.y - used.end.y * px.y, used.size.x * px.x, used.size.y * px.y)


## Wie stark ist der Sand hier zertreten (1 = ein Pfad, bis DENT_LAYERS)?
static func trodden(r: Vector2) -> float:
	if not _dent_rect.has_point(r):
		return 0.0
	var fx := (r.x - _dent_rect.position.x) / _dent_rect.size.x * _dent_w - 0.5
	var fy := (_dent_rect.end.y - r.y) / _dent_rect.size.y * _dent_h - 0.5
	var c := clampi(int(fx), 0, _dent_w - 2)
	var i := clampi(int(fy), 0, _dent_h - 2) * _dent_w + c
	var tx := clampf(fx - c, 0.0, 1.0)
	var ty := clampf(fy - int(fy), 0.0, 1.0)
	return lerpf(lerpf(_dent[i], _dent[i + 1], tx), lerpf(_dent[i + _dent_w], _dent[i + _dent_w + 1], tx), ty) * DENT_LAYERS / 255.0


## Eingedellt um so viel (m, negativ = tiefer), an den Rändern leicht aufgeworfen; am Wasser läuft es aus (Fahrphysik).
static func _dented(r: Vector2, h: float) -> float:
	var t := trodden(r)
	if t <= 0.0:
		return 0.0
	var uneven := 1.0 + 0.22 * sin(r.x * 1.9 + 1.3 * sin(r.y * 1.1)) * sin(r.y * 2.3 + 0.7)     # kein glatter Graben
	return (DENT_RIM * smoothstep(0.0, 0.1, t) * (1.0 - smoothstep(0.1, 0.4, t)) - DENT * t * uneven) * smoothstep(0.3, 0.8, h)


## Gibt es im Spiel-Rechteck (x, z, Kantenlänge) zertretenen Sand? Dort braucht das Netz ein feineres Raster.
static func has_dent(x: float, z: float, size: float) -> bool:
	if not _dent_rect.has_area() or not _dent_rect.grow(size).has_point(game_to_rel(x + size * 0.5, z + size * 0.5)):
		return false
	var n := maxi(1, ceili(size / 0.5))
	for j in n + 1:
		for i in n + 1:
			if trodden(game_to_rel(x + size * i / n, z + size * j / n)) > 0.01:
				return true
	return false


## UTM (absolut) -> Spiel (x, z)
static func utm_to_game(e: float, n: float) -> Vector2:
	return rel_to_game(e - origin.x, n - origin.y)


## relativ zum Ursprung (dE, dN) -> Spiel (x, z)
static func rel_to_game(de: float, dn: float) -> Vector2:
	return Vector2(de * dir_u.y - dn * dir_u.x, -(de * dir_u.x + dn * dir_u.y))


## Spiel (x, z) -> relativ zum Ursprung (dE, dN)
static func game_to_rel(x: float, z: float) -> Vector2:
	return Vector2(-z * dir_u.x + x * dir_u.y, -z * dir_u.y - x * dir_u.x)


## Spiel-Richtung (Yaw um +Y) einer Himmelsrichtung, z. B. für Gebäude-Ausrichtung im Luftbild.
static func north_yaw() -> float:
	var n := rel_to_game(0.0, 1.0)
	return atan2(-n.x, -n.y)


## Geländehöhe über dem Wasserspiegel (Seeboden ist negativ).
static func height(x: float, z: float) -> float:
	var r := game_to_rel(x, z)
	var fc := r.x - area.position.x - 0.5
	var fr := area.end.y - r.y - 0.5
	var h := _bilinear_u16(fc, fr)
	if fix_rect.has_point(r):
		h += _fixed(r)
	if _dent_rect.has_point(r):
		h += _dented(r, h)
	return h


## Unterschied durch den geformten Strandboden; Zeilen von Süden nach Norden.
static func _fixed(r: Vector2) -> float:
	var p := (r - fix_rect.position) / _fix_step
	var c := mini(int(p.x), _fix_w - 2)
	var i := int(p.y) * _fix_w + c
	if i + _fix_w + 1 >= _fix.size():
		return 0.0
	return lerpf(lerpf(_fix[i], _fix[i + 1], p.x - c), lerpf(_fix[i + _fix_w], _fix[i + _fix_w + 1], p.x - c), p.y - int(p.y))


## Vegetations-/Objekthöhe über dem Gelände (Meter).
static func canopy(x: float, z: float) -> float:
	var r := game_to_rel(x, z)
	var c := clampi(int((r.x - area.position.x) / 2.0), 0, _cw - 1)
	var row := clampi(int((area.end.y - r.y) / 2.0), 0, _ch - 1)
	return _canopy[row * _cw + c] * 0.2


static func _sample(c: int, r: int) -> float:
	c = clampi(c, 0, _w - 1)
	r = clampi(r, 0, _h - 1)
	return _terrain.decode_u16((r * _w + c) * 2) * 0.001 - 20.0


static func _bilinear_u16(fc: float, fr: float) -> float:
	var c0 := floori(fc)
	var r0 := floori(fr)
	var tx := fc - c0
	var ty := fr - r0
	var h00 := _sample(c0, r0)
	var h10 := _sample(c0 + 1, r0)
	var h01 := _sample(c0, r0 + 1)
	var h11 := _sample(c0 + 1, r0 + 1)
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), ty)


## Spiel-Rechteck (min/max x, z), das das ganze Datengebiet umschließt.
static func game_bounds() -> Rect2:
	var pts := [area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)]
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for p: Vector2 in pts:
		var g := rel_to_game(p.x, p.y)
		mn = mn.min(g)
		mx = mx.max(g)
	return Rect2(mn, mx - mn)


static func in_area(x: float, z: float) -> bool:
	return area.has_point(game_to_rel(x, z))
