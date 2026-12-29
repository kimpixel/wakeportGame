class_name GuestPaths
extends RefCounted
## Wege der Badegäste über den Strand und den Zugang bis zum blauen Tor (GuestFlow): ein Raster der freien Stellen aus der Kollision,
## einmal nach dem Betreten des Strands gebaut (über viele Bilder verteilt, build()), darauf sucht route() den Weg um alles Feste herum.
## Gäste stoßen selbst an nichts an, darum führt jeder Weg über dieses Raster. Test: --strand-raster=DATEI schreibt es als Text.
##
## Wo es langgeht, zeigen die Autospuren im Sand (Nutzervorgabe; strand_spuren.json aus dem Blender-Master, zieht also mit): auf und
## neben ihnen läuft es sich am billigsten (Kosten 1), abseits teurer (ABSEITS), dicht an Wänden und Zäunen am teuersten (RAND). So
## führt der Weg über die Fahrspur in der Mitte statt an der Kante entlang. Damit nicht alle im Gänsemarsch auf einer Linie gehen,
## bekommt jeder Weg einen seitlichen Versatz (route(a, b, versatz), GuestFlow: je Gast ein eigener).

const CELL := 0.5
const FROM := Vector2(-6.0, -50.0)   # Spiel-x/z der Ecke
const SIZE := Vector2i(200, 168)     # bis x 93,5, z 34: Strand, Shop, Zugang
const RADIUS := 0.32                 # so breit ist ein Gast
const DRY := 0.35                    # tiefer liegt das Ufer: dort läuft niemand
const MITTE := Vector2(19.5, 20.0)   # freier Sand vor der Terrasse
const SPUR_BREIT := 1.3              # m: so weit neben der Autospur kostet der Weg nichts extra
const SPUR_WEIT := 4.0               # m: bis hierhin zieht sie die Wege an

static var ABSEITS := 2.0            # Kosten je m abseits der Autospuren (auf ihnen 1)
static var RAND := 2.5               # Aufschlag direkt an etwas Festem (eine Zelle weiter: ein Drittel)

var ready := false
var ms := 0.0                        # so lange hat der Aufbau gedauert
var tueren: Array = []               # schmale Türen [von, bis]: dort ist der Weg frei (vor dem Aufbau eintragen)
var _walk: BeachWalk
var _grid := AStarGrid2D.new()
var _q := PhysicsShapeQueryParameters3D.new()
var _n := 0
var _main := PackedByteArray()      # 1 = von der Strandmitte aus erreichbar (keine Nische zwischen Möbeln)
var _phase := 0                     # Aufbau: 0 Raster, 1 Autospuren, 2 Ränder und Kosten
var _kost := PackedFloat32Array()   # Kosten je Zelle
var _spur: Array[Vector2i] = []     # Zellen, über die eine Autospur läuft


## exclude = Körper, die nicht als Hindernis zählen (alle, die selbst laufen).
func _init(walk: BeachWalk, exclude: Array[RID]) -> void:
	_walk = walk
	_grid.region = Rect2i(Vector2i.ZERO, SIZE)
	_grid.cell_size = Vector2(CELL, CELL)
	_grid.offset = FROM
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	var cyl := CylinderShape3D.new()
	cyl.radius = RADIUS
	cyl.height = 0.9
	_q.shape = cyl
	_q.collision_mask = BeachWalk.LAYER
	_q.exclude = exclude


## Die nächsten cells Stellen prüfen; nach der letzten ist das Raster fertig.
func build(cells: int) -> void:
	if ready:
		return
	var t0 := Time.get_ticks_usec()
	if _phase > 0:
		_kosten(cells)
		ms += (Time.get_ticks_usec() - t0) * 0.001
		return
	var space := _walk.get_world_3d().direct_space_state
	var area := BeachWalk.AREA.grow(-0.6)
	var way := BeachWalk.WAY.grow(-0.6)
	var end := mini(_n + cells, SIZE.x * SIZE.y)
	while _n < end:
		var c := Vector2i(_n % SIZE.x, _n / SIZE.x)
		_n += 1
		var p := FROM + Vector2(c) * CELL
		if not (area.has_point(p) or way.has_point(p)):
			_grid.set_point_solid(c)
			continue
		var y := _walk._floor_at(p.x, p.y)
		if y < DRY:
			_grid.set_point_solid(c)
			continue
		_q.transform.origin = Vector3(p.x, y + 0.73, p.y)
		if not space.intersect_shape(_q, 1).is_empty():
			_grid.set_point_solid(c)
	if _n >= SIZE.x * SIZE.y:
		for t: Array in tueren:
			open(t[0], t[1])
		_flood(_cell(MITTE))
		_phase = 1
		_n = 0
		_kost.resize(SIZE.x * SIZE.y)
		_kost.fill(ABSEITS)
		_spur = _spur_zellen()
	ms += (Time.get_ticks_usec() - t0) * 0.001


## Zellen unter den Autospuren (strand_spuren.json, Art "auto").
func _spur_zellen() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var seen := {}
	for l: Dictionary in ToiletTrip.spuren():
		if l.get("art", "") != "auto":
			continue
		var p: Array = l["p"]
		for i in range(0, p.size() - 1, 2):
			var c := _cell(Vector2(p[i], p[i + 1]))
			if _grid.is_in_boundsv(c) and not seen.has(c):
				seen[c] = true
				out.append(c)
	return out


## Kosten der Zellen, über mehrere Bilder: erst billig rund um die Autospuren, dann teuer an den Rändern.
func _kosten(cells: int) -> void:
	if _phase == 1:
		var r := ceili(SPUR_WEIT / CELL)
		var end := mini(_n + maxi(cells / 30, 1), _spur.size())
		while _n < end:
			var c := _spur[_n]
			_n += 1
			for iz in range(maxi(c.y - r, 0), mini(c.y + r, SIZE.y - 1) + 1):
				for ix in range(maxi(c.x - r, 0), mini(c.x + r, SIZE.x - 1) + 1):
					var d := Vector2(ix - c.x, iz - c.y).length() * CELL
					if d < SPUR_WEIT:
						var i := iz * SIZE.x + ix
						_kost[i] = minf(_kost[i], lerpf(1.0, ABSEITS, smoothstep(SPUR_BREIT, SPUR_WEIT, d)))
		if _n >= _spur.size():
			_phase = 2
			_n = 0
		return
	var end := mini(_n + cells * 3, SIZE.x * SIZE.y)
	while _n < end:
		var i := _n
		_n += 1
		if _main[i] == 0:
			continue
		var c := Vector2i(i % SIZE.x, i / SIZE.x)
		var nah := 3
		for o: Vector2i in RINGE:
			var q := c + o
			if not _grid.is_in_boundsv(q) or _grid.is_point_solid(q):
				nah = 1 if maxi(absi(o.x), absi(o.y)) == 1 else 2
				break
		if nah < 3:
			_kost[i] += RAND * (1.0 if nah == 1 else 0.33)
		_grid.set_point_weight_scale(c, _kost[i])
	ready = _n >= SIZE.x * SIZE.y


## Nachbarn bis zwei Zellen weit, die nächsten zuerst.
const RINGE: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
	Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2), Vector2i(2, 1), Vector2i(2, -1), Vector2i(-2, 1), Vector2i(-2, -1), Vector2i(1, 2), Vector2i(-1, 2),
	Vector2i(1, -2), Vector2i(-1, -2), Vector2i(2, 2), Vector2i(-2, 2), Vector2i(2, -2), Vector2i(-2, -2)]


## Welche freien Stellen hängen mit der Strandmitte zusammen? Nur dort beginnt und endet ein Weg.
func _flood(from: Vector2i) -> void:
	_main.resize(SIZE.x * SIZE.y)
	_main.fill(0)
	var todo: Array[int] = [from.y * SIZE.x + from.x]
	_main[todo[0]] = 1
	while not todo.is_empty():
		var i: int = todo.pop_back()
		var x := i % SIZE.x
		for o: int in [1, -1, SIZE.x, -SIZE.x]:
			var k := i + o
			if k < 0 or k >= _main.size() or _main[k] == 1 or (o == 1 and x == SIZE.x - 1) or (o == -1 and x == 0):
				continue
			if not _grid.is_point_solid(Vector2i(k % SIZE.x, k / SIZE.x)):
				_main[k] = 1
				todo.append(k)


func _cell(p: Vector2) -> Vector2i:
	return Vector2i(((p - FROM) / CELL).round())


func frei(p: Vector2) -> bool:
	var c := _cell(p)
	return _grid.is_in_boundsv(c) and not _grid.is_point_solid(c)


## Schmale Tür: die Stellen auf der Strecke gelten als frei (durch eine 90-cm-Tür passt das grobe Raster sonst nicht).
func open(a: Vector2, b: Vector2) -> void:
	var n := maxi(1, ceili(a.distance_to(b) / 0.2))
	for i in n + 1:
		var c := _cell(a.lerp(b, float(i) / n))
		if _grid.is_in_boundsv(c):
			_grid.set_point_solid(c, false)


## Nächste erreichbare Zelle bei p (bis weit Zellen entfernt), sonst (-1, -1).
func _near(p: Vector2, weit := 8) -> Vector2i:
	var c := _cell(p)
	if _grid.is_in_boundsv(c) and _main[c.y * SIZE.x + c.x] == 1:
		return c
	var best := Vector2i(-1, -1)
	var far := INF
	for ix in range(-weit, weit + 1):
		for iz in range(-weit, weit + 1):
			var o := c + Vector2i(ix, iz)
			if _grid.is_in_boundsv(o) and _main[o.y * SIZE.x + o.x] == 1:
				var e := (FROM + Vector2(o) * CELL).distance_to(p)
				if e < far:
					far = e
					best = o
	return best


## Nächste erreichbare Stelle bei p (p selbst, wenn es keine gibt).
func nahe(p: Vector2) -> Vector2:
	var c := _near(p)
	return p if c.x < 0 else FROM + Vector2(c) * CELL


## Ist die gerade Strecke frei?
func clear(a: Vector2, b: Vector2) -> bool:
	var n := maxi(1, ceili(a.distance_to(b) / 0.25))
	for i in range(1, n + 1):
		if not frei(a.lerp(b, float(i) / n)):
			return false
	return true


## Lohnt die gerade Strecke? Frei und nicht teurer als der gefundene Weg (sonst kürzte sie quer über den Rand ab).
func _lohnt(a: Vector2, b: Vector2, kosten: float) -> bool:
	var weit := a.distance_to(b)
	var n := maxi(1, ceili(weit / 0.25))
	var s := 0.0
	for i in range(1, n + 1):
		var c := _cell(a.lerp(b, float(i) / n))
		if not _grid.is_in_boundsv(c) or _grid.is_point_solid(c):
			return false
		s += _kost[c.y * SIZE.x + c.x]
	return s * weit / n <= kosten * 1.06 + 0.4


## Weg von a nach b um alles Feste herum, am liebsten den Autospuren nach: Eckpunkte, der erste ist a, der letzte b. Leer = kein Weg.
## versatz (m, + = links in Gehrichtung): so weit daneben, wo Platz ist; am Anfang und Ende läuft er auf den Weg zu.
func route(a: Vector2, b: Vector2, versatz := 0.0) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var ca := _near(a)
	var cb := _near(b)
	if not ready or ca.x < 0 or cb.x < 0:
		return out
	var ids := _grid.get_id_path(ca, cb)
	if ids.is_empty():
		return out
	var pts: Array[Vector2] = [a]
	var sum: Array[float] = [0.0]                    # Kosten bis zu dieser Ecke
	var kosten := 0.0
	var last := ids.size() - 1
	for i in ids.size():                             # nur die Ecken
		if i > 0:
			kosten += _kost[ids[i].y * SIZE.x + ids[i].x] * Vector2(ids[i] - ids[i - 1]).length() * CELL
		if i == 0 or i == last or ids[i] - ids[i - 1] != ids[i + 1] - ids[i]:
			pts.append(FROM + Vector2(ids[i]) * CELL)
			sum.append(kosten)
	if pts[pts.size() - 1].distance_to(b) > 0.02:
		pts.append(b)
		sum.append(kosten)
	out.append(a)
	var k := 0
	while k < pts.size() - 1:                        # so weit voraus, wie es geradeaus geht: keine Treppchen
		var n := k + 1
		for j in range(mini(k + 10, pts.size() - 1), k + 1, -1):
			if _lohnt(pts[k], pts[j], sum[j] - sum[k]):
				n = j
				break
		out.append(pts[n])
		k = n
	if versatz != 0.0 and length(out) > 9.0:
		out = _daneben(out, versatz)
	return out


## Derselbe Weg, seitlich versetzt: lange Strecken in Stücke, jeder Punkt so weit zur Seite, wie dort frei ist. Der Versatz schwankt
## unterwegs etwas (sonst gingen alle in gleich bleibenden Bahnen nebeneinander).
func _daneben(way: Array[Vector2], versatz: float) -> Array[Vector2]:
	var pts: Array[Vector2] = [way[0]]
	for i in range(1, way.size()):
		var n := maxi(1, ceili(way[i - 1].distance_to(way[i]) / 3.5))
		for j in range(1, n + 1):
			pts.append(way[i - 1].lerp(way[i], float(j) / n))
	var ganz := length(pts)
	var out: Array[Vector2] = [pts[0]]
	var s := 0.0
	for i in range(1, pts.size() - 1):
		s += pts[i - 1].distance_to(pts[i])
		var dir := (pts[i + 1] - pts[i - 1]).normalized()
		var off := Vector2(dir.y, -dir.x) * versatz * smoothstep(0.0, 5.0, minf(s, ganz - s)) * (0.7 + 0.3 * sin(s * 0.19 + versatz * 9.0))
		var q := pts[i]
		for f: float in [1.0, 0.6, 0.3]:
			var c := _cell(pts[i] + off * f)
			if _grid.is_in_boundsv(c) and _main[c.y * SIZE.x + c.x] == 1 and _kost[c.y * SIZE.x + c.x] < ABSEITS + RAND * 0.2 and clear(out[out.size() - 1], pts[i] + off * f):
				q = pts[i] + off * f
				break
		out.append(q)
	var b := pts[pts.size() - 1]
	if not clear(out[out.size() - 1], b):            # das letzte Stück auf dem ursprünglichen Weg
		out.append(pts[pts.size() - 2])
	out.append(b)
	return out


## Länge eines Wegs in m.
static func length(way: Array[Vector2]) -> float:
	var m := 0.0
	for i in range(1, way.size()):
		m += way[i - 1].distance_to(way[i])
	return m


## Steht über der Stelle ein Dach?
func roofed(p: Vector2) -> bool:
	var y := _walk._floor_at(p.x, p.y)
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, y + 9.0, p.y), Vector3(p.x, y + 1.9, p.y), BeachWalk.LAYER | BeachWalk.ROOF)
	return not _walk.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Raster als Text (Test): # fest, . frei, : frei unter einem Dach; marks = Stellen mit Buchstaben. Oben = kleines z, links = kleines x.
func dump(marks := {}) -> String:
	var rows := PackedStringArray()
	var head := "     "
	for ix in SIZE.x:
		head += str(int(absf(FROM.x + ix * CELL)) % 10) if ix % 2 == 0 else " "
	rows.append(head)
	for iz in SIZE.y:
		var row := "%5.1f" % (FROM.y + iz * CELL)
		for ix in SIZE.x:
			var c := Vector2i(ix, iz)
			if marks.has(c):
				row += str(marks[c])
			elif _grid.is_point_solid(c):
				row += "#"
			elif not _kost.is_empty() and _kost[iz * SIZE.x + ix] < 1.05:
				row += "="                               # auf der Autospur
			elif not _kost.is_empty() and _kost[iz * SIZE.x + ix] > ABSEITS + 0.1:
				row += ","                               # am Rand
			else:
				row += ":" if roofed(FROM + Vector2(c) * CELL) else "."
		rows.append(row)
	return "\n".join(rows)
