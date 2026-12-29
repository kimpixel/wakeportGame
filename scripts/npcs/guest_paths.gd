class_name GuestPaths
extends RefCounted
## Wege der Badegäste über den Strand und den Zugang bis zum blauen Tor (GuestFlow): ein Raster der freien Stellen aus der Kollision,
## einmal nach dem Betreten des Strands gebaut (über viele Bilder verteilt, build()), darauf sucht route() den Weg um alles Feste herum.
## Gäste stoßen selbst an nichts an, darum führt jeder Weg über dieses Raster. Test: --strand-raster=DATEI schreibt es als Text.

const CELL := 0.5
const FROM := Vector2(-6.0, -50.0)   # Spiel-x/z der Ecke
const SIZE := Vector2i(200, 168)     # bis x 93,5, z 34: Strand, Shop, Zugang
const RADIUS := 0.32                 # so breit ist ein Gast
const DRY := 0.35                    # tiefer liegt das Ufer: dort läuft niemand
const MITTE := Vector2(19.5, 20.0)   # freier Sand vor der Terrasse

var ready := false
var ms := 0.0                        # so lange hat der Aufbau gedauert
var tueren: Array = []               # schmale Türen [von, bis]: dort ist der Weg frei (vor dem Aufbau eintragen)
var _walk: BeachWalk
var _grid := AStarGrid2D.new()
var _q := PhysicsShapeQueryParameters3D.new()
var _n := 0
var _main := PackedByteArray()      # 1 = von der Strandmitte aus erreichbar (keine Nische zwischen Möbeln)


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
	ready = _n >= SIZE.x * SIZE.y
	if ready:
		for t: Array in tueren:
			open(t[0], t[1])
		_flood(_cell(MITTE))
	ms += (Time.get_ticks_usec() - t0) * 0.001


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


## Weg von a nach b um alles Feste herum: Eckpunkte, der erste ist a, der letzte b. Leer = kein Weg.
func route(a: Vector2, b: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var ca := _near(a)
	var cb := _near(b)
	if not ready or ca.x < 0 or cb.x < 0:
		return out
	var path := _grid.get_point_path(ca, cb)
	if path.is_empty():
		return out
	var pts: Array[Vector2] = [a]
	for i in path.size():                            # nur die Ecken
		if i == 0 or i == path.size() - 1 or not (path[i] - path[i - 1]).is_equal_approx(path[i + 1] - path[i]):
			pts.append(path[i])
	if path[path.size() - 1].distance_to(b) > 0.02:
		pts.append(b)
	out.append(a)
	var k := 0
	while k < pts.size() - 1:                        # so weit voraus, wie es geradeaus geht: keine Treppchen
		var n := k + 1
		for j in range(mini(k + 8, pts.size() - 1), k + 1, -1):
			if clear(pts[k], pts[j]):
				n = j
				break
		out.append(pts[n])
		k = n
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
			else:
				row += ":" if roofed(FROM + Vector2(c) * CELL) else "."
		rows.append(row)
	return "\n".join(rows)
