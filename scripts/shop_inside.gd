class_name ShopInside
extends Node3D
## Shop von innen, nur im Strand-Modus (gebaut in BeachWalk.enter(), weg in leave(); beim Fahren bleibt die Tür eine dunkle Nische).
## Modell: tools/strand/build_shop_innen.py -> Blender-Master Neu_shop_innen -> assets/buildings/strand/shop_innen.glb/.json
##  * shop_innen = alles Sichtbare, shop_innen_wand = Kollision für Figur und Kamera, shop_innen_moebel = Kollision nur für die Figur
##    (über freie Ständer und niedrige Möbel schaut die Kamera hinweg, sonst zuckt sie ständig heran)
##  * brett_N_shop, helm_N_shop: nur die Lage, hier stehen die Modelle des Spiels (Bretter ohne Bindung)
##  * Licht: eigene Lampen nur für die Ebene VISUAL (leuchten nicht durch die Wände auf die Terrasse), Umgebungslicht über eine
##    Innenraum-Probe. Figuren, die hineingehen, bekommen die Ebene in _process dazu.
##  * Links der Gastro-Raum (GASTRO) mit Tür zum Shop und offenem Verkaufsfenster zur Terrasse, hinten die Öffnung zum überdachten Lager
##    (Tageslicht: DAY_LAMP folgt dem Wetter); auf dem Fernseher läuft das Live-Bild der Fahrer (ShopTv)
##  * Gezeichnet nur, wenn man drin ist oder von vorne nah genug davorsteht; sonst wieder die dunklen Scheiben der Fassade

const KIND := "shop_innen"
const SOFT := 1 << 13                # Physik-Ebene der Möbel
const VISUAL := 1 << 14              # Sichtbarkeits-Ebene für die Lampen
const SEE := 32.0                    # m vor der Front
const ROOM := AABB(Vector3(0.0, 0.0, 0.05), Vector3(7.5, 2.5, 6.6))      # u, Höhe, w
const GASTRO := AABB(Vector3(-6.2, 0.0, 3.6), Vector3(6.3, 2.5, 2.6))
## Material der Fassade, das im Strand-Modus verschwindet (Türnische, Scheiben der beiden Fenster und des Verkaufsfensters)
const FACADE := ["ShopN_Nische", "ShopN_Scheibe"]
## u, Höhe, w, Stärke, Reichweite, warm (0..1)
const LAMPS := [[2.75, 1.86, 3.38, 0.42, 3.4, 1.0], [3.75, 1.86, 3.38, 0.42, 3.4, 1.0], [4.75, 1.86, 3.38, 0.42, 3.4, 1.0],
	[1.35, 2.2, 1.9, 0.36, 4.4, 0.35], [6.1, 2.2, 1.9, 0.36, 4.4, 0.35], [3.6, 2.2, 4.75, 0.3, 3.6, 0.35], [6.3, 2.1, 4.9, 0.3, 2.6, 0.35],
	[-1.6, 2.2, 4.9, 0.36, 3.4, 0.1], [-4.4, 2.2, 4.9, 0.36, 3.4, 0.1]]
## Tageslicht unter dem Wellplattendach des Lagers (Stärke am Tag)
const DAY_LAMP := [2.1, 2.1, 6.6, 0.9, 2.4]

var _walk: BeachWalk
var _facade: Array[MeshInstance3D] = []
var tv: ShopTv
var _day: OmniLight3D
var _inside := {}                    # Instanz-Nummer -> true: hat gerade die Innen-Ebene
var _t := 0.0


static func hide_from_collision(beach: Node) -> void:
	for mi in _facade_parts(beach):
		mi.set_meta(BeachProps.NO_COLLIDE, true)


static func _facade_parts(beach: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for mi: MeshInstance3D in beach.find_children("Shop_*", "MeshInstance3D", true, false):
		for f: String in FACADE:
			if str(mi.name).ends_with(f):
				out.append(mi)
	return out


func setup(walk: BeachWalk, quality: int) -> void:
	_walk = walk
	_facade = _facade_parts(walk.game.beach)
	var meshes := BeachProps.load_meshes(KIND)
	if meshes.is_empty():
		push_error("Shop innen fehlt")
		return
	var boards := {}
	for it: Dictionary in BeachProps.items(KIND):
		var model: String = it["model"]
		var xf := BeachProps.place(it, true)
		var id := int(model.get_slice("_", 1))
		if model.begins_with("shop_innen_"):
			_solid(meshes[model], xf, BeachWalk.LAYER if model == "shop_innen_wand" else SOFT)
		elif model == KIND:
			var mi := MeshInstance3D.new()
			mi.mesh = meshes[model]
			mi.transform = xf
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED     # Wände haben nur eine Seite
			add_child(mi)
		elif model.begins_with("brett_"):
			var bd := BoardLibrary.make(id)
			for c in bd.get_children():              # im Regal ohne Bindungen, in der Ferne mit weniger Dreiecken
				if c is MeshInstance3D:
					(c as MeshInstance3D).mesh = _board_mesh((c as MeshInstance3D).mesh)
				else:
					c.hide()
					c.queue_free()
			if quality > 0:
				bd.transform = xf
				add_child(bd)
			else:                                    # Niedrig: jedes zweite reicht
				boards[id] = int(boards.get(id, 0)) + 1
				if boards[id] % 2 == 1:
					bd.transform = xf
					add_child(bd)
				else:
					bd.free()
		elif model.begins_with("helm_"):
			var helmet := Helmet.for_beach("helm_%d_haengend" % id)
			helmet.transform = xf
			add_child(helmet)
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mi.layers |= VISUAL
	_lights(quality)
	if quality > 0:
		tv = ShopTv.new()
		add_child(tv)
	_show(true)


func _solid(mesh: Mesh, xf: Transform3D, layer: int) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var shape := mesh.create_trimesh_shape()
	shape.backface_collision = true
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	body.transform = xf
	_walk.add_child(body)                            # nicht hier: bleibt auch fest, wenn der Raum gerade nicht gezeichnet wird


static var _board: Mesh

## Brettform mit Fern-Stufen (13 Bretter nebeneinander, je knapp 10.000 Dreiecke).
static func _board_mesh(full: Mesh) -> Mesh:
	if _board == null:
		var im := ImporterMesh.new()
		for i in full.get_surface_count():
			im.add_surface(Mesh.PRIMITIVE_TRIANGLES, full.surface_get_arrays(i), [], {}, StandardMaterial3D.new())
		im.generate_lods(60.0, 25.0, [])
		_board = im.get_mesh()
	return _board


## Punkt im Shop: u, Höhe über der Terrasse, w.
static func at(u: float, y: float, w: float) -> Vector3:
	var p := BeachWalk.house(u, w)
	return Vector3(p.x, BeachWalk.DECK_Y + y, p.y)


## Spiel -> Haus (u, Höhe, w).
static func local(p: Vector3) -> Vector3:
	var d := Vector2(p.x, p.z) - Terrain.SHOP_CORNER
	var s := sin(Terrain.SHOP_YAW)
	var c := cos(Terrain.SHOP_YAW)
	return Vector3(-d.x * s + d.y * c, p.y - BeachWalk.DECK_Y, d.x * c + d.y * s)


func _lights(quality: int) -> void:
	for l: Array in LAMPS:
		var o := OmniLight3D.new()
		o.position = at(l[0], l[1], l[2])
		o.light_energy = l[3]
		o.omni_range = l[4]
		o.light_color = Color(1.0, 0.95, 0.88).lerp(Color(1.0, 0.72, 0.42), l[5])
		o.light_cull_mask = VISUAL
		o.light_specular = 0.4
		o.shadow_enabled = quality > 0 and l[2] < 2.0       # die beiden vorn, wo man herumläuft
		o.shadow_blur = 2.0
		o.shadow_bias = 0.06
		o.shadow_normal_bias = 2.5
		add_child(o)
	_day = OmniLight3D.new()
	_day.position = at(DAY_LAMP[0], DAY_LAMP[1], DAY_LAMP[2])
	_day.omni_range = DAY_LAMP[4]
	_day.light_color = Color(0.92, 0.97, 1.0)
	_day.light_cull_mask = VISUAL
	_day.light_specular = 0.2
	add_child(_day)
	_probe(Vector3(7.36, 2.6, 6.55), at(3.75, 1.2, 3.36))
	_probe(Vector3(6.1, 2.6, 2.44), at(-3.05, 1.2, 4.89))


## Umgebungslicht eines Raums (Größe u, Höhe, w).
func _probe(room: Vector3, mid: Vector3) -> void:
	var probe := ReflectionProbe.new()
	probe.interior = true
	probe.box_projection = true
	probe.size = room
	probe.blend_distance = 0.05
	probe.transform = Transform3D(Basis(BeachWalk.house_dir(1.0, 0.0), Vector3.UP, BeachWalk.house_dir(1.0, 0.0).cross(Vector3.UP)), mid)
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color = Color(1.0, 0.93, 0.84)
	probe.ambient_color_energy = 0.3
	probe.intensity = 0.6
	probe.cull_mask = VISUAL
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(probe)


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.1
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var c := local(cam.global_position)
	_show(_in_rooms(c, 0.2) or ((c.z < 0.3 or (c.x < 0.0 and c.z < 3.6)) and Vector2(c.x - 3.75, c.z).length() < SEE))
	_day.light_energy = float(DAY_LAMP[3]) * (_walk.game.weather as Weather).daylight
	for f in _walk.figures():
		var on := _in_rooms(local(f.global_position) + Vector3.UP * 0.5, 0.35)
		if on != _inside.has(f.get_instance_id()):
			if on:
				_inside[f.get_instance_id()] = true
			else:
				_inside.erase(f.get_instance_id())
			for v: GeometryInstance3D in f.find_children("*", "GeometryInstance3D", true, false):
				v.layers = v.layers | VISUAL if on else v.layers & ~VISUAL


func _in_rooms(p: Vector3, margin: float) -> bool:
	return ROOM.grow(margin).has_point(p) or GASTRO.grow(margin).has_point(p)


func _show(on: bool) -> void:
	if visible == on and _facade.size() > 0 and _facade[0].visible != on:
		return
	visible = on
	for mi in _facade:
		mi.visible = not on


func _exit_tree() -> void:
	for mi in _facade:
		if is_instance_valid(mi):
			mi.visible = true
