class_name FloatDock
extends Node3D
## Schwimmende Startdocks (T1, T2), weiße Schwimmstege (jedes Modul für sich) und Holzsteg an T2: liegt auf der sichtbaren Wasserfläche und schaukelt wie die gelben Bojen mit Wind, Heck- und Bootswellen,
## bei Flaute fast ruhig, im Gewitter kräftig (Nutzervorgabe). NUR OPTIK: Fahrphysik (Lake.DOCK_*, Rider.dock_rect) und Kollision im Strand-Modus
## bleiben, wo sie sind. Was darauf steht, hängt als Kind am Dock (Beach, BeachProps: alles, dessen Lage auf dem Dock ist, zieht von selbst mit);
## Figuren heben sich über Ride (Rider, Person, BeachWalk). Im Ruhezustand ist das Dock die Einheitslage, Kinder haben also Strand-Koordinaten.

const FULL := 28.0                 # m: bis hierher mit allen Kreiswellen (wie BuoyLine)
const RANGE := 130.0               # m: weiter weg liegt es still
const LAG := 5.0                   # 1/s: ein schweres Dock folgt den Wellen träge
const TILT_MAX := 0.09             # höchste Neigung
const NEAR_STEP := 0.08            # s zwischen zwei Messungen in der Nähe (dazwischen läuft es träge weiter)
const FAR_STEP := 0.2              # s dasselbe weiter weg
const OWN := "steg"                # Meta: Netz des Stegmoduls selbst (alle teilen sich eins, nicht zusammenfassen)
const LOW := 0.12                  # m unter bis …
const HIGH := 1.5                  # … m über der Oberkante: das steht darauf

static var docks: Array[FloatDock] = []

var top := 0.0                     # Oberkante über dem Wasser
var _mid := Vector3.ZERO
var _x := Vector3.RIGHT            # Richtungen der Kanten, waagrecht
var _z := Vector3.BACK
var _half := Vector2.ONE
var _across: Array[float] = [-1.0, 0.0, 1.0]      # Messreihen quer (ein schmaler Steg braucht nur zwei)
var _deep := PackedFloat32Array()  # je Messpunkt 0 (liegt auf Grund) … 1 (schwimmt frei); leer = überall frei
var _wait := 0.0                   # s bis zur nächsten Messung
var _aim := 0.0                    # zuletzt gemessen: Höhe …
var _aim_slope := Vector2.ZERO     # … und Neigung, darauf läuft das Dock träge zu
var _h := 0.0                      # Hebung in der Mitte
var _slope := Vector2.ZERO         # Steigung entlang _x, _z
var _plank: Node3D                 # Trittbrett: liegt mit einem Ende auf dem Dock, mit dem anderen auf dem Holzsteg
var _hinge := Vector3.ZERO
var _tip := Vector3.ZERO


## Beide Docks unter den Strand hängen (yaw_t1 = Richtung des T1-Docks). Für die Blender-Referenz (--export-glb) und mit --docks-fest (Vergleich) keine.
static func build(beach: Node3D, yaw_t1: float) -> void:
	docks.clear()
	if BeachProps._exporting() or "--docks-fest" in OS.get_cmdline_user_args():
		return
	var a := (Lake.DOCK_MIN + Lake.DOCK_MAX) * 0.5
	_add(beach, "Dock_T2", Vector3(a.x, 0.0, a.y), 0.0, (Lake.DOCK_MAX - Lake.DOCK_MIN) * 0.5, Lake.DOCK_Y)
	var b := Geo.rel_to_game(21.9, -29.5)
	_add(beach, "Dock_T1", Vector3(b.x, 0.0, b.y), yaw_t1, Vector2(3.5, 2.2), Lake.DOCK_T1_Y)
	_add_modules(beach, "schwimmsteg", [-1.0, 1.0])
	_add_modules(beach, "holzsteg", [-1.0, 0.0, 1.0])


## Stege aus dem Blender-Master (kind): ein Netz für alle gleichen Modelle (die Grafikkarte zeichnet sie zusammen), Lage je Stück.
## Wo ein Steg fast auf Grund liegt (Ufer), bewegt er sich nicht.
static func _add_modules(beach: Node3D, kind: String, across: Array[float]) -> void:
	var meshes := BeachProps.load_meshes(kind)
	var parts := {}                    # Modell -> Netze
	for it: Dictionary in BeachProps.items(kind):
		if it["model"] == "trittbrett":
			continue                   # liegt auf Dock und Holzsteg (add_plank)
		var mesh: Mesh = meshes.get(it["model"])
		if mesh == null:
			push_error("Strand-Modell fehlt: " + str(it["model"]))
			continue
		var xf := BeachProps.place(it)
		var box := mesh.get_aabb()
		var side := Vector3(xf.basis.x.x, 0.0, xf.basis.x.z).normalized()
		var d := _add(beach, kind.capitalize(), Vector3(xf.origin.x, 0.0, xf.origin.z), atan2(-side.z, side.x),
			Vector2(box.size.x, box.size.z) * 0.5 * xf.basis.get_scale().x, box.end.y + xf.origin.y)
		d._across = across
		for i in range(-1, 2):
			for k in d._across:
				var p := d._point(i, k)
				d._deep.append(smoothstep(0.0, 0.6, -Geo.height(p.x, p.z)))
		var first := not parts.has(it["model"])
		if first:
			var groups := {}
			BeachProps._add(groups, mesh, Transform3D.IDENTITY)
			parts[it["model"]] = BeachProps._commit(d, groups, kind, false)
		for mi: MeshInstance3D in parts[it["model"]]:
			var own := mi if first else mi.duplicate() as MeshInstance3D
			own.transform = xf
			own.set_meta(OWN, true)
			if not first:
				d.add_child(own)


static func _add(beach: Node3D, label: String, mid: Vector3, yaw: float, half: Vector2, y: float) -> FloatDock:
	var d := FloatDock.new()
	d.name = label
	d._mid = mid
	d._x = Basis(Vector3.UP, yaw).x
	d._z = Basis(Vector3.UP, yaw).z
	d._half = half
	d.top = y
	beach.add_child(d, true)
	docks.append(d)
	d._wait = 0.013 * docks.size()                           # reihum, nie alle im selben Bild
	return d


## Dock, auf dem p steht (Lage bei glattem Wasser), sonst null.
static func of(p: Vector3) -> FloatDock:
	for d in docks:
		if is_instance_valid(d) and p.y > d.top - LOW and p.y < d.top + HIGH and d.over(p.x, p.z):
			return d
	return null


## Hebung an einer Stelle (Lage bei glattem Wasser), 0 = steht auf keinem Dock.
static func lift_at(p: Vector3) -> float:
	var d := of(p)
	return d.lift(p.x, p.z) if d else 0.0


## Alle in Ruhelage (bevor die Kollision des Strands aus den Netzen gebaut wird).
static func still() -> void:
	for d in docks:
		if is_instance_valid(d):
			d._h = 0.0
			d._slope = Vector2.ZERO
			d._apply()


func over(x: float, z: float, more := 0.0) -> bool:
	var p := Vector3(x - _mid.x, 0.0, z - _mid.z)
	return absf(p.dot(_x)) <= _half.x + more and absf(p.dot(_z)) <= _half.y + more


## So weit ist das Deck an dieser Stelle gerade gehoben (m).
func lift(x: float, z: float) -> float:
	var p := Vector3(x - _mid.x, 0.0, z - _mid.z)
	return _h + _slope.x * p.dot(_x) + _slope.y * p.dot(_z)


## Trittbrett als kleine Brücke: tip = Ende auf dem Dock, hinge = Ende auf dem Holzsteg. Zurück kommt der Knoten für seine Netze.
func add_plank(tip: Vector3, hinge: Vector3) -> Node3D:
	_plank = Node3D.new()
	_plank.name = "Trittbrett"
	_tip = tip
	_hinge = hinge
	get_parent().add_child(_plank)
	return _plank


func _process(delta: float) -> void:
	var water := BeachSups.water
	var cam := get_viewport().get_camera_3d()
	if not is_instance_valid(water) or cam == null:
		return
	var far := cam.global_position.distance_to(_mid)
	if far > RANGE:
		return
	_wait -= delta
	if _wait <= 0.0:
		_measure(water, far < FULL)
		_wait = maxf(_wait + (NEAR_STEP if far < FULL else FAR_STEP), 0.0)
	var w := 1.0 - exp(-LAG * delta)
	_h = lerpf(_h, _aim, w)
	_slope = _slope.lerp(_aim_slope, w)
	_apply()


## Wasser unter dem Dock messen. Das kostet Rechenzeit (im Gewitter viele Wellenringe), darum nur alle NEAR_STEP bzw. FAR_STEP.
func _measure(water: Water, near: bool) -> void:
	# Ebene durch neun Punkte der Wasserfläche: so mitteln sich kurze Wellen unter dem Dock heraus
	var h := 0.0
	var s := Vector2.ZERO
	var n := 0
	for i in range(-1, 2):
		for k in _across:
			var p := _point(i, k)
			var y := water.visible_height_at(p.x, p.z) if near else Water.ambient(p.x, p.z, water.sim_time) + water.wave_lift(p.x, p.z)
			if not _deep.is_empty():
				y *= _deep[n]
			n += 1
			h += y
			s += Vector2(i, k) * y
	h /= n
	s /= Vector2(_half.x * _across.size() * 2.0, _half.y * 6.0) * 0.85
	_aim = h
	_aim_slope = s.limit_length(TILT_MAX)


func _point(i: float, k: float) -> Vector3:
	return _mid + _x * _half.x * 0.85 * i + _z * _half.y * 0.85 * k


func _apply() -> void:
	var n := (Vector3.UP - _x * _slope.x - _z * _slope.y).normalized()
	var axis := Vector3.UP.cross(n)
	var turn := Basis(axis.normalized(), Vector3.UP.angle_to(n)) if axis.length() > 0.00001 else Basis.IDENTITY
	transform = Transform3D(turn, _mid + Vector3.UP * _h - turn * _mid)
	if _plank:
		var arm := _tip - _hinge
		var flat := Vector3(arm.x, 0.0, arm.z)
		var up := lift_at(_hinge)
		var b := Basis(flat.cross(Vector3.UP).normalized(), atan2(lift(_tip.x, _tip.z) - up, flat.length()))
		_plank.transform = Transform3D(b, _hinge + Vector3.UP * up - b * _hinge)


## Hebung einer Figur, die ein Dock betritt und verlässt, weich.
class Ride:
	var _dock: FloatDock
	var _w := -1.0                 # noch nie gefragt: steht gleich richtig
	var _off := 0.0                # von einem Dock aufs nächste: der Unterschied läuft weich aus

	## p = Fußpunkt ohne Hebung, on = steht (nicht in der Luft).
	func step(p: Vector3, on: bool, delta: float) -> float:
		var d := FloatDock.of(p) if on else null
		if d and d != _dock:
			if is_instance_valid(_dock) and _w > 0.0:
				_off += _dock.lift(p.x, p.z) - d.lift(p.x, p.z)
			_dock = d
		_off *= exp(-9.0 * delta)
		var goal := 1.0 if d else 0.0
		_w = goal if _w < 0.0 else move_toward(_w, goal, delta * 4.0)
		if _w <= 0.0 or not is_instance_valid(_dock):
			_off = 0.0
			return 0.0
		return (_dock.lift(p.x, p.z) + _off) * smoothstep(0.0, 1.0, _w)
