class_name ShopInside
extends Node3D
## Shop von innen, nur im Strand-Modus (gebaut in BeachWalk.enter(), weg in leave(); beim Fahren bleibt die Tür eine dunkle Nische).
## Modell: tools/strand/build_shop_innen.py -> Blender-Master Neu_shop_innen -> assets/buildings/strand/shop_innen.glb/.json
##  * shop_innen = alles Sichtbare, shop_innen_wand = Kollision für Figur und Kamera, shop_innen_moebel = Kollision nur für die Figur
##    (über freie Ständer und niedrige Möbel schaut die Kamera hinweg, sonst zuckt sie ständig heran)
##  * brett_N_shop, helm_N_shop: nur die Lage, hier stehen die Modelle des Spiels (Bretter ohne Bindung)
##  * Licht: Spots an den Strahlern der Decke (RAILS) und über dem Tresen werfen live Schatten. Widerschein, Birnen, Leuchten und das
##    Himmelslicht sind in Blender eingebacken (tools/strand/bake_shop_licht.py -> shop_innen_licht.png, Lichtgitter): Lampen und
##    Himmel getrennt, der Himmel zählt mal Helligkeit draußen (_sky: Uhrzeit, Wetter, Blitze). Umgebaut oder RAILS/DOWN geändert ->
##    neu backen. Figuren, Bretter und Helme (MOVING) kennen das Gitter nicht, sie bekommen Kugellichter (FILL) und Grundlicht.
##    Alles nur für die Ebene VISUAL (leuchtet nicht durch die Wände auf die Terrasse); Figuren bekommen sie beim Hineingehen.
##  * Material: shaders/shop_inside.gdshader (Glanz und Relief je Bereich des Atlas)
##  * Links der Gastro-Raum (GASTRO) mit Tür zum Shop und offenem Verkaufsfenster zur Terrasse, hinten die Öffnung zum überdachten Lager
##    (Tageslicht dort eingebacken); auf dem Fernseher läuft das Live-Bild der Fahrer (ShopTv)
##  * Gezeichnet nur, wenn man drin ist oder von vorne nah genug davorsteht; sonst wieder die dunklen Scheiben der Fassade

const KIND := "shop_innen"
const SOFT := 1 << 13                # Physik-Ebene der Möbel
const FIGUR := "shop_figur"          # Gruppe: Figuren, die im Shop das Licht des Raums brauchen (BeachWalk.figures)
const VISUAL := 1 << 14              # Sichtbarkeits-Ebene für die Lampen
const MOVING := 1 << 15              # dazu alles ohne eingebackenes Licht (Figuren, Bretter, Helme)
const SEE := 32.0                    # m vor der Front
const ROOM := AABB(Vector3(0.0, 0.0, 0.05), Vector3(7.5, 2.5, 6.6))      # u, Höhe, w
const STORE := AABB(Vector3(-2.65, -0.05, 7.15), Vector3(12.3, 3.1, 2.95))     # Lager dahinter (build_dach.py lager()), gehört zum Gebäude
const STORE_LAMP := 1.1              # Deckenleuchten dort: brennen wie im Shop immer (die am Strand nur im Dunkeln, BeachLamps)
const STORE_LIGHT := 0.4             # Himmelslicht im Lager gegenüber draußen: kommt nur durch Ritzen und den Durchgang
const GASTRO := AABB(Vector3(-6.2, 0.0, 3.6), Vector3(6.3, 2.5, 2.6))
## Material der Fassade, das im Strand-Modus verschwindet (Türnische, Scheiben der beiden Fenster und des Verkaufsfensters)
const FACADE := ["ShopN_Nische", "ShopN_Scheibe"]
## Strahler-Schienen an der Decke (Lage wie licht() in build_shop_innen.py): Mitte, Richtung der Schiene, Ziel an der Wand, Stärke je Strahler
const RAILS := [[Vector3(1.35, 2.2, 2.35), Vector3(0, 0, 1), Vector3(0.05, 1.1, 2.35), 2.7],
	[Vector3(6.2, 2.2, 2.2), Vector3(0, 0, 1), Vector3(7.45, 1.1, 2.0), 2.7],
	[Vector3(3.85, 2.2, 4.55), Vector3(1, 0, 0), Vector3(3.85, 1.2, 6.4), 1.7]]
const RAIL_GAP := 0.27               # m zwischen den drei Strahlern einer Schiene
const RAIL_FAN := 3.2                # so viel weiter liegen ihre Lichtkegel an der Wand auseinander
## Kugellichter ohne Schatten: u, Höhe, w, Stärke, Reichweite, warm (0..1), Glanz
const FILL := [[2.75, 1.86, 3.38, 0.2, 2.6, 1.0, 0.4], [3.75, 1.86, 3.38, 0.2, 2.6, 1.0, 0.4], [4.75, 1.86, 3.38, 0.2, 2.6, 1.0, 0.4],
	[1.9, 0.5, 2.0, 0.17, 4.2, 0.5, 0.0], [5.6, 0.5, 2.0, 0.17, 4.2, 0.5, 0.0]]      # die letzten beiden: Widerschein vom Holzboden
## Spots nach unten: u, Höhe, w, Stärke, Winkel, warm, Leuchtröhre (Deckenleuchten im Gastro-Raum: mit Schatten als
## Rundum-Licht, ein so breiter Spot hätte zu grobe Schatten und eine Kante an den Wänden)
const DOWN := [[3.75, 2.3, 3.38, 1.6, 68.0, 0.7, false], [-1.6, 2.3, 4.9, 1.5, 84.0, 0.1, true], [-4.6, 2.3, 4.9, 1.5, 84.0, 0.1, true]]
## Tageslicht durch die Tür: von, nach, Stärke am Tag
const DOOR := [Vector3(3.75, 1.9, -2.4), Vector3(3.75, 0.0, 2.0), 2.4]
const TUBE := 0.5                    # Rundum-Licht gegenüber dem Spot derselben Leuchte
const AMBIENT := 0.14                # Grundlicht; mehr = flacher
## Lichtgitter: Anfang (u, Höhe, w), Zelle in m und Zellen in u und Höhe wie in bake_shop_licht.py; Stärke der Lampen und des Himmels
const LIGHT_FROM := Vector3(-6.2, 0.0, 0.0)
const LIGHT_CELL := 0.12
const LIGHT_U := 115
const LIGHT_H := 21
const BAKED_LAMPS := 1.0
const BAKED_SKY := 8.0               # über 1: das Auge gewöhnt sich drinnen ans Dunkle

const REFLECT := 0.6                 # Helligkeit der Spiegelung im Raum

static var BAKED_ON := true          # Shop: eingebackenes Licht; aus = gleichmäßiges Grundlicht zum Vergleich

var _walk: BeachWalk
var _facade: Array[MeshInstance3D] = []
var tv: ShopTv
var _mats: Array[ShaderMaterial] = []
var _probes: Array[ReflectionProbe] = []
var _fill: Array[OmniLight3D] = []
var _grid: ImageTexture3D
var _store: ReflectionProbe
var _seen := -1.0                    # Tageslicht bei der letzten Aufnahme der Spiegelung
var _door: SpotLight3D
var _lamps := {}                     # Light3D -> Stärke laut Tabellen oben (ohne Tageslicht der Tür)
var _dim := 1.0                      # davon gerade gezeigt (DemoLook.shop_lamps)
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
			_materials(mi, quality)
			mi.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC           # sein Licht ist schon gerechnet, nur empfangen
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
		mi.layers |= VISUAL if _mats.size() > 0 and mi.mesh == meshes[KIND] else VISUAL | MOVING
	_lights(quality)
	if quality > 0:
		tv = ShopTv.new()
		add_child(tv)
	_show(true)


## Stoff matt, Holz mit Relief, Flaschen und Edelstahl glänzend: ein Shader für Atlas und Boden (Metall und Glas bleiben, wie sie sind).
func _materials(mi: MeshInstance3D, quality: int) -> void:
	_grid = _load_grid()
	for i in mi.mesh.get_surface_count():
		var src := mi.mesh.surface_get_material(i) as StandardMaterial3D
		if src == null or not src.resource_name in ["Innen_Atlas", "Innen_Boden"]:
			continue
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/shop_inside.gdshader")
		m.set_shader_parameter("bild", src.albedo_texture)
		m.set_shader_parameter("boden", src.resource_name == "Innen_Boden")
		m.set_shader_parameter("relief", 1.0 if quality > 0 else 0.0)
		m.set_shader_parameter("gebacken", true)
		m.set_shader_parameter("licht", _grid)
		m.set_shader_parameter("licht_von", LIGHT_FROM)
		m.set_shader_parameter("licht_zelle", LIGHT_CELL)
		m.set_shader_parameter("lampen", BAKED_LAMPS)
		m.set_shader_parameter("spiegel", REFLECT)
		mi.set_surface_override_material(i, m)
		_mats.append(m)


static func _load_grid() -> ImageTexture3D:
	var img: Image = load("res://assets/buildings/strand/shop_innen_licht.png")
	var data := img.get_data()
	var h := LIGHT_H * 6
	var part := LIGHT_U * h * 4
	var layers: Array[Image] = []
	for k in img.get_height() / h:
		layers.append(Image.create_from_data(LIGHT_U, h, false, Image.FORMAT_RGBA8, data.slice(k * part, (k + 1) * part)))
	var tex := ImageTexture3D.new()
	tex.create(Image.FORMAT_RGBA8, LIGHT_U, h, layers.size(), false, layers)
	return tex


## Helligkeit und Farbe des Himmels draußen (Uhrzeit, Wetter, Blitze): 1 = heller Tag, nachts ein bläulicher Rest.
func _sky() -> Color:
	var w: Weather = _walk.game.weather
	var c := Color(0.45, 0.6, 1.0).lerp(Color(0.92, 0.97, 1.0), w.daylight)
	return c * w.env.ambient_light_energy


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
	var web := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	# Je Strahler ein Spot nur auf Hoch; sonst je Schiene einer mit der ganzen Stärke (der Web-Renderer kann nur 8 Spots je Netz)
	var each := quality >= 2 and not web
	for r: Array in RAILS:
		var back: bool = r[1].x > 0.0
		for k: int in ([-1, 0, 1] if each else [0]):
			var aside: Vector3 = r[1] * RAIL_GAP * k
			var s := _spot(r[0] + aside, r[2] + aside * RAIL_FAN, float(r[3]) * (1.0 if each else (0.8 if web else 1.35)), 40.0 if each else 58.0, 0.35,
				quality > 0 and (not back or (each and k == 0)))
			if not each:
				s.spot_angle_attenuation = 1.6           # ein breiter Kegel: Rand weich auslaufen lassen
	for d: Array in DOWN:
		if d[6] and quality > 0 and not web:
			_tube(at(d[0], d[1], d[2]), float(d[3]) * TUBE, d[5])
			continue
		var s := _spot(Vector3(d[0], d[1], d[2]), Vector3(d[0], 0.0, d[2]), d[3], d[4], d[5], quality > 0 and not web)
		if d[6]:
			s.spot_angle_attenuation = 1.0               # Stärke nach dem Cosinus: kein Rand an den Wänden
	_door = _spot(DOOR[0], DOOR[1], DOOR[2], 40.0, 0.0, quality > 0 and not web)
	_door.light_color = Color(0.88, 0.94, 1.0)
	_door.visible = _door.shadow_enabled             # ohne Schatten schiene es durch die Wand
	for l: Array in FILL:
		var o := OmniLight3D.new()
		o.shadow_contact_shadows_allow = false
		o.position = at(l[0], l[1], l[2])
		o.light_energy = l[3]
		o.omni_range = l[4]
		o.light_color = _warm(l[5])
		_fill.append(o)
		o.light_specular = l[6]
		add_child(o)
	_probe(Vector3(7.36, 2.6, 6.55), at(3.75, 1.2, 3.36))
	_probe(Vector3(6.1, 2.6, 2.44), at(-3.05, 1.2, 4.89))
	_store_light(quality > 0 and not web)
	for l: Light3D in find_children("*", "Light3D", true, false):
		if l != _door:
			_lamps[l] = l.light_energy
	add_to_group("shop_innen")
	apply_baked()


## F4-Panel: Schalter gleich anwenden.
static func debug_changed() -> void:
	(Engine.get_main_loop() as SceneTree).call_group("shop_innen", "apply_baked")


## Eingebackenes Licht an/aus: ohne bekommt auch der Raum die Kugellichter und das Grundlicht der Figuren.
func apply_baked() -> void:
	for m in _mats:
		m.set_shader_parameter("gebacken", BAKED_ON)
	for o in _fill:
		o.light_cull_mask = MOVING if BAKED_ON else VISUAL
	for p in _probes:
		if p.ambient_mode == ReflectionProbe.AMBIENT_COLOR:
			p.reflection_mask = MOVING if BAKED_ON else 0xFFFFF
			Util.probe_dim(p, REFLECT)               # die schwarze Probe gilt für dieselben Ebenen
		else:
			p.visible = BAKED_ON


## Aufnahme der Shader-Liste (SoftStart._aufnahme_strand): nur die ersten n Proben, wie beim Betreten, wo sie nacheinander fertig werden.
func show_probes(n: int) -> void:
	for i in _probes.size():
		_probes[i].visible = i < n


static func _warm(w: float) -> Color:
	return Color(1.0, 0.95, 0.88).lerp(Color(1.0, 0.72, 0.42), w)


## Deckenleuchte im Gastro-Raum.
func _tube(p: Vector3, energy: float, warm: float) -> OmniLight3D:
	var o := OmniLight3D.new()
	o.shadow_contact_shadows_allow = false
	o.position = p
	o.light_energy = energy
	o.omni_range = 5.0
	o.light_color = _warm(warm)
	o.light_cull_mask = VISUAL
	o.light_specular = 0.4
	o.shadow_enabled = true
	o.omni_shadow_mode = OmniLight3D.SHADOW_CUBE
	o.shadow_blur = 2.0                              # nicht light_size: gibt Engine-Fehler (softshadow_count)
	o.shadow_bias = 0.04
	o.shadow_normal_bias = 1.2
	add_child(o)
	return o


## Spot von a nach b (u, Höhe, w).
func _spot(a: Vector3, b: Vector3, energy: float, angle: float, warm: float, shadow: bool) -> SpotLight3D:
	var s := SpotLight3D.new()
	s.shadow_contact_shadows_allow = false
	var p := at(a.x, a.y, a.z)
	var dir := (at(b.x, b.y, b.z) - p).normalized()
	s.transform = Transform3D(Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.95 else BeachWalk.house_dir(1.0, 0.0)), p)
	s.light_energy = energy
	s.spot_range = 6.0
	s.spot_angle = angle
	s.spot_angle_attenuation = 0.7
	s.light_color = _warm(warm)
	s.light_cull_mask = VISUAL
	s.light_specular = 0.4
	s.shadow_enabled = shadow
	s.shadow_blur = 1.6
	s.shadow_bias = 0.04
	s.shadow_normal_bias = 1.2
	add_child(s)
	return s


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
	probe.ambient_color_energy = AMBIENT
	probe.cull_mask = VISUAL
	probe.reflection_mask = MOVING
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(probe)
	_probes.append(probe)
	# dieselbe Spiegelung ohne Grundlicht für das Netz mit eingebackenem Licht
	var baked: ReflectionProbe = probe.duplicate()
	# Im Browser nur für den Shop selbst: der Sand davor benutzt schon 10 Texturen und hätte mit einer Probe zwei auf demselben Platz,
	# dann zeichnet WebGL ihn gar nicht (Boden schwarz)
	baked.reflection_mask = VISUAL if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 0xFFFFF & ~MOVING
	baked.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	add_child(baked)
	_probes.append(baked)
	Util.probe_dim(probe, REFLECT)
	Util.probe_dim(baked, REFLECT)


## Leuchtende Birne in der Haube einer Deckenleuchte (build_lampen.py): die Birnen am Strand sind am Tag aus (BeachLamps), diese nie.
func _bulb(p: Vector3) -> MeshInstance3D:
	var ball := SphereMesh.new()
	ball.radius = 0.026
	ball.height = 0.052
	ball.radial_segments = 16
	ball.rings = 8
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.BLACK
	m.emission_enabled = true
	m.emission = _warm(0.45)
	m.emission_energy_multiplier = 3.0
	var mi := MeshInstance3D.new()
	mi.mesh = ball
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = p + Vector3(0.012, -0.060, 0.0)
	mi.scale = Vector3(1.5, 1.0, 1.0)
	return mi


## Lager: das Netz gehört zum Gebäude und bekäme sonst drinnen das volle Himmelslicht von draußen.
func _store_light(shadow: bool) -> void:
	for it: Dictionary in BeachProps.items("lampe"):
		var p := BeachProps.place(it).origin
		if not STORE.has_point(local(p)):
			continue
		add_child(_bulb(p))
		var l: Light3D
		if shadow:
			l = _tube(p + Vector3.DOWN * 0.16, STORE_LAMP, 0.45)
		else:
			var q := local(p) + Vector3.DOWN * 0.16
			l = _spot(q, Vector3(q.x, 0.0, q.z), STORE_LAMP * 1.6, 56.0, 0.45, false)
		l.light_cull_mask = 0xFFFFF                  # das Haus liegt nicht auf den Ebenen des Shops
	_store = ReflectionProbe.new()
	_store.interior = true
	_store.box_projection = true
	_store.size = STORE.size
	_store.blend_distance = 0.05
	var mid := STORE.get_center()
	_store.transform = Transform3D(Basis(BeachWalk.house_dir(1.0, 0.0), Vector3.UP, BeachWalk.house_dir(1.0, 0.0).cross(Vector3.UP)), at(mid.x, mid.y, mid.z))
	_store.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	_store.update_mode = ReflectionProbe.UPDATE_ONCE
	_store.visible = RenderingServer.get_current_rendering_method() != "gl_compatibility"     # Web: nur zwei Probes je Netz, das Haus ist eines
	add_child(_store)
	Util.probe_dim(_store, REFLECT)


func _process(delta: float) -> void:
	if visible:                                      # jedes Bild, damit Blitze hereinleuchten
		var sky := _sky()
		for m in _mats:
			m.set_shader_parameter("tag", Vector3(sky.r, sky.g, sky.b) * BAKED_SKY)
		_door.light_energy = float(DOOR[2]) * minf(sky.g, 1.2) * (0.5 if DemoLook.on() else 1.0)
		var lamps := DemoLook.shop_lamps(_walk.game.weather.daylight) / Weather.night_exposure
		if not is_equal_approx(lamps, _dim):
			_dim = lamps
			for l: Light3D in _lamps:
				l.light_energy = _lamps[l] * lamps
			for m in _mats:
				m.set_shader_parameter("lampen", BAKED_LAMPS * lamps)
		for m in _mats:
			m.set_shader_parameter("dazu", DemoLook.shop_fill())
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.1
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var c := local(cam.global_position)
	_show(_in_rooms(c, 0.2) or STORE.has_point(c) or ((c.z < 0.3 or (c.x < 0.0 and c.z < 3.6)) and Vector2(c.x - 3.75, c.z).length() < SEE))
	var day: float = (_walk.game.weather as Weather).daylight
	var out := _sky()
	_store.ambient_color = (out * STORE_LIGHT).lerp(Color(0.2, 0.16, 0.12), 0.5)     # dazu Widerschein der Leuchten am Holz
	for p in _probes:
		if p.ambient_mode == ReflectionProbe.AMBIENT_COLOR:
			p.ambient_color = Color(0.85, 0.77, 0.68) + out * 0.35
		if _seen >= 0.0 and absf(day - _seen) > 0.15:    # Wetter oder Uhrzeit umgestellt: neu aufnehmen (UPDATE_ONCE löst nur das Verschieben aus)
			p.position.y += 0.001
	if _seen >= 0.0 and absf(day - _seen) > 0.15:
		_store.position.y += 0.001
	if _seen < 0.0 or absf(day - _seen) > 0.15:
		_seen = day
	for f in _walk.figures():
		var on := _in_rooms(local(f.global_position) + Vector3.UP * 0.5, 0.35)
		if on != _inside.has(f.get_instance_id()):
			if on:
				_inside[f.get_instance_id()] = true
			else:
				_inside.erase(f.get_instance_id())
			for v: GeometryInstance3D in f.find_children("*", "GeometryInstance3D", true, false):
				set_layers(v, v.layers | VISUAL | MOVING if on else v.layers & ~(VISUAL | MOVING))


## Ebenen eines Netzes zur Laufzeit ändern. Godot 4.7 (Forward+) löst ein Netz dabei nicht von den Lichtern, die es gerade erfassen
## (behoben erst in 4.8, godotengine/godot#122064): passt die neue Ebene nicht mehr zur Maske eines Lichts, bleibt es dort für immer
## eingetragen, und das Spiel stürzt beim Beenden ab („BUG, indexing did not unpair geometries from light“). Kurz aus- und wieder
## einblenden löst es vorher sauber. Jede Ebenen-Änderung an einem sichtbaren Netz geht darum hierüber.
static func set_layers(v: VisualInstance3D, layers: int) -> void:
	if v.layers == layers:
		return
	RenderingServer.instance_set_visible(v.get_instance(), false)
	v.layers = layers
	RenderingServer.instance_set_visible(v.get_instance(), v.is_visible_in_tree())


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
