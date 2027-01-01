class_name Beach
extends Node3D
## Strandbereich des Wakeports, nachgebaut nach Fotos und Luftbild (DOP20).
## Positionen in Metern relativ zum T2-Startmast: dE = nach Osten, dN = nach Norden.
## Alles steht auf dem echten Gelände (Geo.height).

var _wood: StandardMaterial3D
var _wood_dark: StandardMaterial3D
var _roof: StandardMaterial3D
var _black: StandardMaterial3D
var _north_yaw := 0.0

## Leute im T2-Startblock (Steuermann/"Hebler" + Gäste). Von dort kommt der Jubel.
## Jeder Eintrag: {"pos": Vector3 (Kopfhöhe, Welt), "pitch": Stimmlage}
var people: Array[Dictionary] = []
## Wie people, für den T1-Startsteg (dort steht nur der Steuermann).
var people_t1: Array[Dictionary] = []
var boat: Node3D                    # rotes Boot am Liegeplatz (in Challenges mit Filmteam unterwegs)

## Laufwege der Steuermänner (Welt, als Kette begehbar) – die Figuren baut Ambient.
var operator_paths := {}            # "T1"/"T2" -> Array[Vector3]
## Plätze für wartende Fahrer: {"pos": Vector3 (Welt), "face": Vector3 (Blickrichtung), "kind": "wait_stand"/"wait_sit"}
var waiting_spots: Array[Dictionary] = []

## Feste Hindernisse auf dem Wasser (weißer Steg, Holzsteg): wer dagegen fährt, stürzt.
## Jeder Eintrag: {"a": Vector2, "b": Vector2 (Mittellinie, Spiel-x/z), "half_w": float, "top": float}
var obstacles: Array[Dictionary] = []


## Nach add_child aufrufen und abwarten (im Browser in Häppchen, SoftStart).
func build() -> void:
	Geo.ensure_loaded()
	_north_yaw = Geo.north_yaw()
	_wood = Util.mat(Color(0.66, 0.56, 0.44))
	_wood_dark = Util.mat(Color(0.42, 0.34, 0.27))
	_roof = Util.mat(Color(0.8, 0.8, 0.78), 0.7)
	_black = Util.mat(Color(0.08, 0.08, 0.09), 0.6)

	FloatDock.build(self, _north_yaw)
	# Bereich für Bereich bauen und gleich zusammenfassen (was nicht im Bild ist, fällt so weiter als Ganzes weg)
	await SoftStart.atem()
	_stage(_build_t2_start)
	await SoftStart.atem()
	_stage(_build_t1_start)
	await SoftStart.atem()
	for d in FloatDock.docks:
		MeshMerge.merge(d, d.get_children().filter(func(c: Node) -> bool: return not c.has_meta(FloatDock.OWN)))
	await SoftStart.atem()
	_build_models()                    # Blender-Modell: schon ein Netz je Material
	await SoftStart.atem()
	await BeachProps.build(self)             # aus dem Blender-Master: Starthaus T2, weiße Stege, Stühle, Palmen, Ufermasten, Grillhütte, Fahnen, Zelt …
	_stage(_build_water_items)
	_build_buoy_line()


## Einen Bereich bauen und seine festen Einzelteile zu wenigen Netzen zusammenfassen (MeshMerge): der Strand darf beim
## Fahren kaum Zeichenaufrufe kosten. Das Boot bekommt eigene Netze (schaukelt; wird ausgeblendet, wenn es unterwegs ist).
## Für die Blender-Referenz (--export-glb) bleiben die Teile einzeln.
func _stage(build: Callable) -> void:
	var before := get_child_count()
	build.call()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--export-glb") or arg == "--einzelteile":
			return
	var nodes := get_children().slice(before)
	if boat:
		FilmCrew.finish(boat)
	var skip: Array[Node] = []
	if boat:
		skip.append(boat)
	MeshMerge.merge(self, nodes, skip)


## Leihbretter (je ca. 17 Zeichenaufrufe, fast alles Bindungen) nur in der Nähe zeichnen; Bindungen ohne eigenen Schatten.
const BOARD_RANGE := 60.0
const BOOT_RANGE := 25.0

var _deco := []                      # ein Teil davon ist nach MeshMerge weg (steckt im gemeinsamen Netz)

## Schatten von Brettern, Helmen und Westen: nur im Strand-Modus, beim Fahren sieht man sie nicht und sie kosten Zeichenaufrufe.
func set_deco_shadows(on: bool) -> void:
	_deco = _deco.filter(func(mi: Variant) -> bool: return is_instance_valid(mi))
	for mi: MeshInstance3D in _deco:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _deco_board(parent: Node3D, bd: Wakeboard) -> void:
	parent.add_child(bd)
	for mi: MeshInstance3D in bd.find_children("*", "MeshInstance3D", true, false):
		var is_board := mi.get_parent() == bd
		mi.visibility_range_end = BOARD_RANGE if is_board else BOOT_RANGE
		_deco.append(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# ---------------------------------------------------------------- Helfer

## Höchster Geländepunkt unter einer Grundfläche (damit nichts im Hang versinkt).
func _ground(de: float, dn: float, se: float, sn: float) -> float:
	var h := -INF
	for ox: float in [-0.5, 0.0, 0.5]:
		for oy: float in [-0.5, 0.0, 0.5]:
			var g := Geo.rel_to_game(de + ox * se, dn + oy * sn)
			h = maxf(h, Geo.height(g.x, g.y))
	return maxf(h, 0.0)


## Nach Norden ausgerichteter Knoten (lokal: +X = Osten, -Z = Norden).
func _node(de: float, dn: float, y: float, yaw_deg := 0.0) -> Node3D:
	var n := Node3D.new()
	var g := Geo.rel_to_game(de, dn)
	n.position = Vector3(g.x, y, g.y)
	n.rotation.y = _north_yaw + deg_to_rad(yaw_deg)
	add_child(n)
	return n


## Box in lokalen Koordinaten (x = Ost, y = hoch, z = Süd).
func _b(parent: Node3D, size: Vector3, center: Vector3, mat: Material) -> MeshInstance3D:
	return Util.box(parent, size, center, mat)


func _post(parent: Node3D, x: float, z: float, y0: float, y1: float, mat: Material, r := 0.07) -> void:
	_b(parent, Vector3(r * 2, y1 - y0, r * 2), Vector3(x, (y0 + y1) * 0.5, z), mat)


# ---------------------------------------------------------------- T2-Start

## T2-Startblock: Starthaus (Hütte, Terrasse, Treppe), Startsteg, Holzsteg mit Trittbrett und weiße Schwimmstege kommen aus dem
## Blender-Master (BeachProps, Arten "starthaus_t2", "startsteg", "holzsteg", "schwimmsteg"). Hier nur, was beweglich ist oder
## zur Fahrphysik gehört: Laufweg des Steuermanns, Gäste, Hindernisse, dazu die Bretter und Helme. Der Startsteg entspricht Lake.DOCK_*.
const HUT_DECK_Y := 1.34         # Deck des Starthauses über dem Wasserspiegel
const BENCH_H := 0.44            # Sitzhöhe der Bank über dem Deck
const JETTY_Y := 0.42            # Holzsteg unter der Treppe (Oberkante)


func _build_t2_start() -> void:
	var hut := _node(3.9, -2.0, HUT_DECK_Y)       # Bezugspunkt für die Leute: lokal x = zum See, z = Richtung T1
	# Steuermann: läuft zwischen Raum, Tür, Terrasse, Treppe, Holzsteg und Startsteg, Blick immer auf dem Fahrer
	var hw := func(l: Vector3) -> Vector3: return hut.global_transform * l
	_operator("T2", [hw.call(Vector3(0.0, 0.0, 0.95)), hw.call(Vector3(1.65, 0.0, 0.95)), hw.call(Vector3(2.7, 0.0, 0.95)),
		hw.call(Vector3(2.75, 0.0, 1.47)), hw.call(Vector3(2.75, JETTY_Y - HUT_DECK_Y, 2.35)),
		Vector3(5.36, 0.49, -7.51), Vector3(3.71, 0.42, -8.15), Vector3(3.2, Lake.DOCK_Y, -8.75)], people)    # übers Trittbrett
	var east2 := Vector3(Geo.rel_to_game(1, 0).x - Geo.rel_to_game(0, 0).x, 0.0, Geo.rel_to_game(1, 0).y - Geo.rel_to_game(0, 0).y).normalized()
	waiting_spots.append({"pos": Vector3(0.1, Lake.DOCK_Y, -9.15), "face": east2, "kind": "wait_stand"})
	# Gäste auf der Bank vor dem Raum – je nach Session 0 bis 3
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()          # aus dem Spiel-Zufall (beim Replay fest)
	var guests := rng.randi_range(0, 3)
	for gi in guests:
		var gz := -0.45 - gi * 0.8
		waiting_spots.append({"pos": hw.call(Vector3(1.26, 0.0, gz)), "face": hut.global_basis.x, "kind": "bench", "seat": BENCH_H + 0.12,
			"talk": 0.0 if guests < 2 else (1.0 if gi == 0 else -1.0)})
		people.append({"pos": hut.global_transform * Vector3(1.36, 1.15, gz), "pitch": rng.randf_range(1.0, 1.35)})

	_boards_and_helmets()
	_dock_obstacles()
	# sitzende Fahrerin an der Seekante des weißen Stegs Richtung T1 (erstes Modul), Beine zum See
	waiting_spots.append({"pos": Vector3(7.24, 0.07, -10.32), "face": Vector3(-0.2313, 0.0, -0.9729), "kind": "wait_sit",
		"who": "f", "seat": 0.165, "feet_wet": true})      # der Steg ist gewölbt (Kante 7 cm, Mitte 16 cm hoch): sie sitzt etwas weiter innen


## Bretter (am Ständer, auf dem Holzsteg, auf der Bank im Starthaus) und Helme: Lage aus dem Blender-Master, hier stehen die
## echten Modelle des Spiels. Modellname = Design, z. B. "brett_2" (BoardLibrary), "helm_7" (Helmet), "weste_5" (RiderLook).
func _boards_and_helmets() -> void:
	for it: Dictionary in BeachProps.items("wakeboard"):
		var bd := BoardLibrary.make(int(str(it["model"]).get_slice("_", 1)))
		bd.transform = BeachProps.place(it, true)
		_deco_board(_under(bd), bd)
	for it: Dictionary in BeachProps.items("helm"):
		var helmet := Helmet.for_beach(str(it["model"]))
		helmet.transform = BeachProps.place(it, true)
		helmet.add_to_group("strand_helm")
		_deco_small(helmet)
	for it: Dictionary in BeachProps.items("weste"):
		var vest := RiderLook.make_vest(int(str(it["model"]).get_slice("_", 1)))
		vest.transform = BeachProps.place(it, true)
		vest.set_meta("design", int(str(it["model"]).get_slice("_", 1)))
		vest.add_to_group("strand_weste")
		_deco_small(vest)
	# Rote Leihwesten an der Stange am Schuppen: Ursprung = Stange
	var rental := BeachProps.load_meshes("leihweste")
	for it: Dictionary in BeachProps.items("leihweste"):
		var hung := Node3D.new()
		hung.transform = BeachProps.place(it)
		var mi := MeshInstance3D.new()
		mi.mesh = rental[it["model"]]
		hung.add_child(mi)
		_deco_small(hung)
		_swing.append({"node": hung, "rest": hung.transform, "t": _swing.size() * 1.7})
	set_process(not _swing.is_empty())


## Leihwesten pendeln im Wetter-Wind um die Stange, in ihrer eigenen Ebene. +x = von der Wand weg, zur Wand hin ist kaum Platz.
var _swing: Array[Dictionary] = []


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_to((_swing[0]["node"] as Node3D).global_position) > BOOT_RANGE:
		return
	for s: Dictionary in _swing:
		var rest: Transform3D = s["rest"]
		s["t"] += delta * (2.6 + 0.12 * Weather.wind.length())
		var push := Weather.wind.dot(rest.basis.x) * 0.018                          # Wind drückt sie zur Seite …
		var sway := minf(Weather.wind.length() * 0.012, 0.14) * sin(s["t"])         # … und sie schaukeln
		var turn := Basis(Vector3.BACK, clampf(push + sway, -0.05, 0.35)) * Basis(Vector3.UP, sway * 0.6)
		(s["node"] as Node3D).transform = rest * Transform3D(turn, Vector3.ZERO)


## Was auf einem Startdock liegt, schaukelt mit ihm.
func _under(n: Node3D) -> Node3D:
	var dock := FloatDock.of(n.position)
	return dock if dock else self


func _deco_small(n: Node3D) -> void:
	_under(n).add_child(n)
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = BOOT_RANGE
		_deco.append(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Hindernis-Abfrage: trifft ein Fahrer (Brett-Radius r) an p einen Steg? Darüber springen geht.
func obstacle_hit(p: Vector3, r: float) -> bool:
	for o: Dictionary in obstacles:
		if p.y > o["top"] + 0.45:
			continue
		var q := Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), o["a"], o["b"])
		if q.distance_to(Vector2(p.x, p.z)) < o["half_w"] + r:
			return true
	return false


## An allen weißen Schwimmstegen und am Holzsteg stößt man an, genau dort, wo sie im Blender-Master liegen.
## Modell -> [halbe Länge, halbe Breite, Oberkante]
const DOCK_BUMP := {"steg_modul": [3.0, 0.75, 0.18], "holzsteg": [1.73, 1.4, JETTY_Y]}


func _dock_obstacles() -> void:
	for kind: String in ["schwimmsteg", "holzsteg"]:
		for it: Dictionary in BeachProps.items(kind):
			if not DOCK_BUMP.has(it["model"]):
				continue
			var size: Array = DOCK_BUMP[it["model"]]
			var at := Vector2(it["x"], it["z"])
			var yaw := deg_to_rad(it["rot"])
			var along := Vector2(cos(yaw), -sin(yaw)) * maxf(float(size[0]) - float(size[1]) * 0.5, 0.0)
			obstacles.append({"a": at - along, "b": at + along, "half_w": size[1], "top": size[2]})


## Steuermann ("Hebler") an base (lokal, schaut nach +X aufs Wasser) mit der gelben
## Fernsteuerung (ca. 30 cm lang, 10 cm dick): quer vor dem Bauch, an beiden Enden gehalten,
## Not-Aus und Taster oben. Seine Stimme kommt in die Liste crowd (Jubel bei Punkten).
func _operator(terminal: String, path: Array[Vector3], crowd: Array[Dictionary]) -> void:
	operator_paths[terminal] = path
	crowd.append({"pos": path[1] + Vector3(0, 1.6, 0), "pitch": 0.92})



# ---------------------------------------------------------------- T1-Start

func _build_t1_start() -> void:
	# Der Steg selbst (7,0 x 4,4 m) kommt mit Treppe und Hütte aus dem Blender-Master (tools/strand/build_t1.py, T1_Startdock);
	# lokal: +x = zum See, +z = zum Wald. Die zwei Brettständer stehen am landseitigen Rand (Neu_brettstaender).
	var dock := _node(21.9, -29.5, Lake.DOCK_T1_Y - 0.15)
	# Steuermann für T1 am landseitigen Rand des Stegs
	var dw := func(l: Vector3) -> Vector3: return dock.global_transform * l
	_operator("T1", [dw.call(Vector3(-1.2, 0.15, -1.6)), dw.call(Vector3(-1.2, 0.15, 0.5)),
		dw.call(Vector3(-0.6, 0.15, 2.6)), dw.call(Vector3(1.2, 0.15, 2.7))], people_t1)
	# wartender Fahrer am T1-Steg: sitzt an der Seekante, links am Rand (nicht im Weg des Startenden)
	var east := dock.global_basis.x
	waiting_spots.append({"pos": dw.call(Vector3(2.2, 0.15, -1.0)), "face": east, "kind": "wait_sit"})


# ---------------------------------------------------------------- Modelle aus Blender

## Shop, Holzschuppen und Lounge am T1-Start (mit Treppe zum Steg und Holzbox): in Blender nachgebaut
## (blender/modelle/shop_container.blend), exportiert nach MODELS in Spielkoordinaten 1:1.
const MODELS := "res://assets/buildings/strand_gebaeude.glb"


func _build_models() -> void:
	if not ResourceLoader.exists(MODELS):
		return
	var scene := (load(MODELS) as PackedScene).instantiate()
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		Wood.dress(mi.mesh)
	add_child(scene)
	var dock := FloatDock.of(Vector3(31.0, Lake.DOCK_T1_Y, -19.7))
	if dock:
		for mi: MeshInstance3D in scene.find_children("Lounge_T1*", "MeshInstance3D", true, false):
			_split_dock(mi, dock)


## Das T1-Startdock steckt mit Hütte und Treppe in gemeinsamen Netzen: seine Dreiecke (ganz auf dem Dock, höchstens bis zur Gummimatte) in
## eigene Netze am Dock lösen, damit es schwimmen kann. Die Treppe bleibt fest.
const DOCK_TOP := 0.4

func _split_dock(mi: MeshInstance3D, dock: FloatDock) -> void:
	var rest := ArrayMesh.new()
	var found := false
	for s in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(s)
		var mat := mi.mesh.surface_get_material(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var on := PackedByteArray()
		for p in v:
			var g := mi.global_transform * p
			on.append(1 if g.y < DOCK_TOP and g.y > -0.3 and dock.over(g.x, g.z, 0.1) else 0)
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var mine := PackedInt32Array()
		var keep := PackedInt32Array()
		for i in range(0, idx.size(), 3):
			(mine if on[idx[i]] + on[idx[i + 1]] + on[idx[i + 2]] == 3 else keep).append_array(idx.slice(i, i + 3))
		if not mine.is_empty():
			found = true
			var out := MeshInstance3D.new()
			out.name = "Dock_" + mi.name
			out.mesh = _part(arr, mine, mat, ArrayMesh.new())
			out.transform = mi.global_transform
			dock.add_child(out)
		if not keep.is_empty():
			_part(arr, keep, mat, rest)
	if found and rest.get_surface_count() > 0:
		mi.mesh = rest
	elif found:
		mi.free()


## Ein Teil der Dreiecke einer Fläche als eigene Fläche in into, nur mit den Punkten, die er braucht.
static func _part(arr: Array, idx: PackedInt32Array, mat: Material, into: ArrayMesh) -> ArrayMesh:
	var a := arr.duplicate()
	a[Mesh.ARRAY_INDEX] = idx
	var st := SurfaceTool.new()
	st.create_from_arrays(a)
	st.deindex()
	st.index()
	st.set_material(mat)
	return st.commit(into)


# ---------------------------------------------------------------- Wasser

func _build_water_items() -> void:
	# Rotes Kunststoffboot von T2 am weißen Steg, Bug nach Norden (fährt in den Challenges mit, siehe FilmCrew)
	boat = FilmCrew.make_boat()
	var moor := _node(12.05, 5.9, 0.03, 4.0)
	moor.add_child(boat)
	BoatFloat.moor(moor, boat)


## Zweite gelbe Bojenleine (Abgrenzung zum Badebereich im Norden): ca. 4 m lange gelbe Schwimmzylinder, aneinandergekettet, schaukeln einzeln.
func _build_buoy_line() -> void:
	var tube := CylinderMesh.new()
	tube.top_radius = 0.13
	tube.bottom_radius = 0.13
	tube.height = 3.9
	tube.radial_segments = 10
	tube.rings = 1
	var yellow := Util.mat(Color(1.0, 0.82, 0.1), 0.45)
	Weather.glow_at_night(yellow)
	var link := SphereMesh.new()
	link.radius = 0.07
	link.height = 0.14
	link.radial_segments = 8
	link.rings = 4
	var pts := [Vector2(4.0, 11.0), Vector2(22.0, 26.0), Vector2(60.0, 55.0), Vector2(110.0, 92.0)]
	var rest: Array[Transform3D] = []
	for s in pts.size() - 1:
		var a: Vector2 = pts[s]
		var b: Vector2 = pts[s + 1]
		var n := int(a.distance_to(b) / 4.0)
		for k in n:
			var p0 := Geo.rel_to_game(a.lerp(b, float(k) / n).x, a.lerp(b, float(k) / n).y)
			var p1 := Geo.rel_to_game(a.lerp(b, float(k + 1) / n).x, a.lerp(b, float(k + 1) / n).y)
			if Geo.height(p0.x, p0.y) > -0.1 or Geo.height(p1.x, p1.y) > -0.1:
				continue
			var z := Vector3(p1.x - p0.x, 0.0, p1.y - p0.y).normalized()
			rest.append(Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), Vector3((p0.x + p1.x) * 0.5, 0.03, (p0.y + p1.y) * 0.5)))
	var line := BuoyLine.new()
	line.name = "Bojenleine"
	line.setup(rest, BuoyLine.along_z(tube), yellow, link, Util.mat(Color(0.15, 0.15, 0.15), 0.6))
	add_child(line)
