class_name BeachWalk
extends Node3D
## Strand-Modus: zu Fuß über den ganzen Strand (Shop, Grillhütte, T2-Hütte, Stege, T1-Lounge). Alles hier (Figur, Kollision, Details)
## entsteht erst in enter() und verschwindet in leave() wieder – beim Wakeboarden kostet der Modus also nichts.
##  * Kollision: Netze des Strands (Shop, Zelte, Palmen …) plus ein Stück Gelände, eigene Ebene LAYER
##  * Details, die man nur aus der Nähe sieht, gehören in _build_details() (nicht in Beach)
##  * Figur: der eigene Fahrer mit seinem Aussehen, Gehen/Rennen per IK
## Steuerung: ←↑↓→ / linker Stick laufen (relativ zur Kamera), Leertaste springen, Umschalt/Strg (Handy: RENNEN) rennen,
## Bild auf / ab bzw. L2 / R2 = Startpunkt wechseln (SPAWN_FILE), R = zurück dorthin,
## Maus / rechter Stick / Finger ziehen = umsehen, Mausrad = Abstand. Die Kamera zieht beim Laufen von selbst nach.
## Test: --strand[=u,w[,GRAD[,NEIGUNG[,ABSTAND]]]] (Hauskoordinaten, siehe house(); Blickrichtung 0 = +z an Land, 90 = +x, 180 = zum See)
## oder --strand-weg=x,z;x,z;… (Spielkoordinaten ablaufen, Ausgabe WEG), dazu --hold=pitch_front@1-3; Ausgabe STRAND.

const LAYER := 1 << 12
const ROOF := 1 << 13                # nur fürs Wetter (Tuch des Sonnenschirms: hält Regen ab, man stößt nicht daran)
const MODEL := "res://assets/characters/rider.glb"
const WALK := 1.7                    # m/s
const RUN := 4.2
const ACCEL := 12.0
const TURN := 10.0                   # Figur dreht sich zur Laufrichtung (1/s)
# Springen (nur zu Fuß am Strand, hat mit der Fahrphysik nichts zu tun)
const JUMP := 3.8                    # m/s beim Abdruck: gehalten ca. 63 cm hoch, kurz getippt ca. 35 cm
const RISE := 11.5                   # m/s²: beim Steigen; losgelassen RISE_CUT, beim Fallen FALL (kommt zügig herunter, schwebt nicht)
const RISE_CUT := 21.0
const FALL := 14.0
const PREP := Vector2(0.11, 0.05)    # s in die Knie vor dem Abdruck: aus dem Stand, im Rennen
const COYOTE := 0.1                  # s: so spät hinter einer Kante springt man noch ab
const BUFFER := 0.16                 # s: so früh vor der Landung zählt die Taste schon
const AIR_ACCEL := 2.2               # in der Luft lenkt man nur wenig, der Schwung bleibt
const STEP_UP := 0.45                # so hohe Stufen steigt man einfach hinauf (Terrasse)
const RADIUS := 0.24
const TALL := 1.8
const AREA := Rect2(-21.0, -34.0, 69.0, 102.0)   # hier (Spiel-x/z) darf man laufen
const WAY := Rect2(44.0, -50.0, 53.0, 43.1)       # … und hier: der Weg zum blauen Tor (Wald daneben: Zaun)
const GAP := 0.35                    # m: so schmale Spalten zwischen Stegen übersteigt man einfach (Weg T2 – T1 am Wasser)
const SHORE := 0.05                  # tiefer liegendes Gelände = Wasser, dort ist Schluss
## Startpunkte (R2 / Bild ab = nächster, L2 / Bild auf = voriger; R = zurück zum zuletzt gewählten) = Marker im Blender-Master
## (Collection Strand_Startpunkte, tools/strand/startpunkte.py): dort verschieben und drehen, der Export schreibt diese Datei.
## SPAWN_NAMES braucht nur die Übersetzung (tools/i18n.js); die Namen selbst kommen aus den Markern.
const SPAWN_FILE := Geo.DIR + "strand_startpunkte.json"
const SPAWN_NAMES := ["Blaues Tor", "Terminal 1", "Terminal 2", "SUP-Steg", "Strand"]      # i18n
const SPAWN_DROP := 1.0               # m: so hoch über dem Boden wird man abgesetzt (Nutzervorgabe), den Rest fällt man
const SPAWN_GAP := 0.25                # s: so lange zählt kein zweites Umschalten (Zittern des Schultertasters)
const AT_SPAWN := Vector2(-INF, -INF)  # enter()/respawn() ohne Stelle: am gewählten Startpunkt
const EYE := 1.42
const BODY := 0.95                   # Figur nur hier etwas kleiner: 1,76 m statt 1,85 m (wirkte neben den Möbeln zu groß)
const FOV := 50.0                    # eng und dafür weiter weg: sonst wirkt alles hinter der Figur zu klein
const CAM_MIN := 1.6
const CAM_MAX := 8.0
const CAM_BACK := 1.2                # s nach dem Umsehen, bis die Kamera wieder nachzieht

var active := false
var _spawns: Array = []              # Startpunkte aus SPAWN_FILE: name, x, z, look (Richtung), y (Steg), standard
var _spawn := 0                      # gewählter Startpunkt
var _spawn_t := 0.0
var game: Node3D                     # main.gd
var mobile: MobileInput

var _body: CharacterBody3D
var _fig: Node3D
var shop: ShopInside                 # Shop von innen
var _rig: HumanRig
var _look := RiderLook.new()
var _look_dirty := false
var _cam: Camera3D
var _ui: CanvasLayer
var _hint: Label
var _hint_t := 0.0
var _title: Label                    # Name des Szenarios nach dem Wechsel (wie Hud.show_trick)
var _title_t := 0.0
var _ach := AchievementToast.new()   # Geheimer Erfolg (das HUD ist am Strand aus)
var test_path: Array[Vector2] = []   # nur Test (--strand-weg): Spiel-x/z, erster Punkt = Start, dann der Reihe nach hinlaufen
var quake := Vector3.ZERO            # Kamera wackelt (BeachDream)
var _park: WaterPark
var _test_t := 0.0
var test_yaw := NAN                  # nur Test (--strand=u,w,GRAD)
var test_pitch := -0.16              # nur Test, vierter Wert: Blick nach unten in Grad, fünfter: Abstand
var test_dist := 4.6
var test_view := PackedFloat32Array()   # nur Test (--view=x,y,z,lx,ly,lz mit --strand): feste Kamera ohne Figur
var _yaw := 0.0                      # Blickrichtung der Kamera
var _pitch := -0.16
var _dist := 4.6
var _dist_now := 4.6
var _idle := 9.0
var _phase := 0.0
## TEST Gehen/Rennen aus Bewegungsdaten (Meshy, assets/poses/gang.json): 1 = neu, 0 = bisher; F4-Panel „Haut (Test)“
static var GAIT_NEW := 1.0
static var PEOPLE_ON := 1.0
const GAIT_FILE := "res://assets/poses/gang.json"
static var _gait_data := {}
var _cycle := 0.0                    # Stelle im Schrittzyklus 0..1, 0 = linker Fuß ganz vorne
var _speed := 0.0                    # geglättetes Tempo für die Schritte
var _t := 0.0
var _idle_t := 0.0                   # s im Stehen (StandPose)
var _air := 0.0                      # s ohne Boden
var _buffer := 0.0                   # Restzeit der gedrückten Sprungtaste
var _prep := -1.0                    # s seit dem Drücken (in die Knie), < 0 = nein
var _jumped := false                 # in der Luft durch Springen (nicht von einer Kante gefallen)
var _vy := 0.0                       # senkrechtes Tempo im letzten Schritt
var _leap := 0.0                     # 0 Sprung aus dem Stand mit beiden Beinen .. 1 Satz im Rennen
var _lead := "l"                     # vorderes Bein beim Satz
var _jw := 0.0                       # Anteil der Sprunghaltung
var _dock_ride := FloatDock.Ride.new()
var _lift := 0.0                     # auf dem schwimmenden Startdock heben sich Figur und Blick (die Kollision bleibt)
var _safe := Vector3.ZERO            # letzte Stelle mit festem Boden
var _key := 0.0                      # Stelle in den Sprunghaltungen (JUMP_STAND/JUMP_RUN)
var _land_t := 9.0                   # s seit der Landung
var _land_k := 0.0                   # Wucht der Landung 0..1
var _eye_y := NAN                    # Höhe des Kamera-Blickpunkts, weich
var _bump: FistBump
var wear := {}                       # eigene Kleidung (darüber evtl. das Kostüm, GameSettings.dressed): helmet (-1 = keiner), vest (-1 = keine), pants, top
var acts: BeachActions               # Taste Alt: setzen, Türen, Brett tragen
var guests: BeachGuests
var _doors: BeachDoors
var _board_shapes := {}              # Leihbrett -> [Kollision, Lage im Brett]
var boat_shapes: Array[CollisionShape3D] = []      # Kollision des roten Boots (BeachBoatRide nimmt sie mit)
var people: BeachPeople
var party: BeachParty                # Feier an der Außenbar
var fx: BeachWeather                 # Laub im Wind, Blitzkrater
var _ground := {}                    # Gelände-Kacheln der Kollision: Vector2i -> CollisionShape3D
var _shove := Vector3.ZERO           # Druckwelle eines nahen Blitzes (m/s, klingt ab)
var _scare := 0.0                    # erschrockener Hüpfer: Tempo nach oben beim nächsten Schritt
var _log := 0.0


## Startplätze für Aufnahmen (--strand=ID, Playback Editor liest die Liste): Stelle und Blickpunkt in Spielkoordinaten (x, z)
const PLACES := [
	{"id": "shop", "name": "Vor dem Shop", "at": Vector2(19.61, 20.0), "look": Vector2(29.0, 22.3)},
	{"id": "t2", "name": "Terminal 2", "at": Vector2(12.5, 1.0), "look": Vector2(3.5, -4.5)},
	{"id": "t1", "name": "Terminal 1", "at": Vector2(29.8, 3.5), "look": Vector2(31.0, -5.0)},
	{"id": "bar", "name": "Außenbar und Feier", "at": Vector2(19.0, 36.5), "look": Vector2(26.0, 38.5)},
	{"id": "waschplatz", "name": "Waschplatz am Geländeende", "at": Vector2(11.6, 50.0), "look": Vector2(10.5, 55.0)},
	{"id": "tor", "name": "Blaues Tor am Zugang", "at": Vector2(90.5, -31.6), "look": Vector2(80.0, -31.0)},
]


## Startplatz -> Hauskoordinaten für enter(), dazu die Blickrichtung (test_yaw).
func start_place(id: String) -> Vector2:
	for p: Dictionary in PLACES:
		if p["id"] == id:
			var to: Vector2 = p["look"] - p["at"]
			test_yaw = atan2(to.x, to.y)
			var d: Vector2 = p["at"] - Terrain.SHOP_CORNER
			var s := sin(Terrain.SHOP_YAW)
			var c := cos(Terrain.SHOP_YAW)
			return Vector2(-d.x * s + d.y * c, d.x * c + d.y * s)
	push_warning("--strand: unbekannter Platz " + id)
	return AT_SPAWN


## Hauskoordinaten des Shops -> Spiel (u = nach rechts mit Blick auf die Front, w = nach hinten); Gegenstück zu Terrain._on_shop.
static func house(u: float, w: float) -> Vector2:
	var s := sin(Terrain.SHOP_YAW)
	var c := cos(Terrain.SHOP_YAW)
	return Terrain.SHOP_CORNER + Vector2(-u * s + w * c, u * c + w * s)


## Richtung in Hauskoordinaten -> Spiel.
static func house_dir(u: float, w: float) -> Vector3:
	var d := house(u, w) - house(0.0, 0.0)
	return Vector3(d.x, 0.0, d.y).normalized()


## Brusthöhe der Figur (Scharfstellen bei Filmaufnahmen).
func focus_point() -> Vector3:
	return _body.global_position + Vector3.UP * 1.3


## Mit await rufen: im Browser in Häppchen (SoftStart), am Desktop in einem Zug.
func enter(at := AT_SPAWN) -> void:
	leave()
	active = true
	_spawns = (JSON.parse_string(FileAccess.get_file_as_string(SPAWN_FILE)) as Dictionary)["items"]
	_spawn = maxi(_spawns.find_custom(func(s: Dictionary) -> bool: return s.has("standard")), 0)
	add_to_group("strand_modus")
	await SoftStart.schritt(0.46, "", "Nah-Objekte")
	await BeachProps.build_near(game.beach)  # vor der Kollision: feine Pfosten, E-Bikes
	ShopInside.hide_from_collision(game.beach)
	_doors = BeachDoors.new()                # vor der Kollision: die Türen kommen aus dem Netz der Boxen heraus
	add_child(_doors)
	_doors.setup(self)
	await SoftStart.schritt(0.5, "", "Kollision")
	await _build_collision()
	await SoftStart.schritt(0.58, "", "Spuren und Figur")
	_build_details()
	_build_tracks()
	await SoftStart.atem()
	wear_casual()
	_build_figure()
	await SoftStart.schritt(0.61, "", "Feier")
	party = BeachParty.new()
	add_child(party)
	party.setup(self)
	await SoftStart.schritt(0.64, "", "Leute")
	await _build_people()
	await SoftStart.schritt(0.72, "", "Shop")
	shop = ShopInside.new()
	add_child(shop)
	var q: int = game.settings.get_v("quality")
	shop.setup(self, mini(q, 1) if game.mobile.active else q)
	await SoftStart.schritt(0.76, "", "Aktionen und Wetter")
	_cam = Camera3D.new()
	_cam.fov = FOV
	_cam.near = 0.08
	_cam.far = 3000.0
	add_child(_cam)
	_build_hint()
	acts = BeachActions.new()
	add_child(acts)
	acts.setup(self, _doors, _board_shapes)
	respawn(at)
	if not is_nan(test_yaw):
		_yaw = test_yaw
		_pitch = test_pitch
		_dist = test_dist
		_dist_now = test_dist
		_fig.rotation.y = _yaw
	if not test_path.is_empty():
		var p: Vector2 = test_path.pop_front()       # über Wasser: auf dem Startsteg
		_body.position = Vector3(p.x, maxf(_floor_at(p.x, p.y), Lake.DOCK_Y) + 0.05, p.y)
	_cam.current = true
	await SoftStart.atem()
	fx = BeachWeather.new()
	add_child(fx)
	fx.setup(self, clampi(mini(q, 1) if game.mobile.active else q, 0, 2))
	BeachProps.show_bikes(game.beach, BeachGuests.raeder_da(game.weather))    # sofort, nicht erst wenn alle Gäste aufgestellt sind
	await SoftStart.schritt(0.79, "", "Licht für die Nähe")
	_set_near_light(true)


## Alles wieder abbauen.
func leave() -> void:
	if active:
		_set_near_light(false)
		acts.restore()
		_doors.restore()
		BeachProps.show_bikes(game.beach, false)     # E-Bikes gibt es nur hier
	active = false
	for n in get_children():
		n.queue_free()
	_body = null
	_rig = null
	_cam = null
	_bump = null
	acts = null
	_doors = null
	guests = null
	_board_shapes.clear()
	boat_shapes.clear()
	fx = null
	people = null
	party = null
	_ground.clear()
	_shove = Vector3.ZERO
	_scare = 0.0
	_prints = null
	_track_mat = null


## Licht für die Nähe: feine Schatten, Kontaktschatten, Schatten der Leihbretter, Helme und Westen, dazu glatte Kanten (SMAA glättet
## auch Muster und helle Kanten, an denen MSAA versagt; gibt es im Web-Renderer nicht). Beim Fahren alles wieder aus.
func _set_near_light(on: bool) -> void:
	(game.beach as Beach).set_deco_shadows(on)
	BeachProps.set_walk(game.beach, on)
	if not on:
		(game.terrain as Terrain).set_near(false)
	BeachProps.set_relief(game.beach, on and BeachProps.RELIEF_ON)
	var weather: Weather = game.weather
	weather.near_light = on
	weather.apply()
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA if on else Viewport.SCREEN_SPACE_AA_DISABLED


## F4-Panel: Relief an/aus.
func refresh_relief() -> void:
	if active:
		BeachProps.set_relief(game.beach, BeachProps.RELIEF_ON)


## Nächster bzw. voriger Startpunkt, der Name steht kurz im Bild.
func _step_spawn(delta: float) -> void:
	_spawn_t -= delta
	var step := int(Input.is_action_just_pressed("spawn_next")) - int(Input.is_action_just_pressed("spawn_prev"))
	if step == 0 or _spawn_t > 0.0:
		return
	_spawn_t = SPAWN_GAP
	_spawn = posmod(_spawn + step, _spawns.size())
	respawn()
	show_title(tr(_spawns[_spawn]["name"]))
	if game._quit_after > 0.0:
		print("STARTPUNKT ", _spawns[_spawn]["name"])


## Aufnahme der Shader-Liste (SoftStart._aufnahme_strand): jeden Startpunkt ansehen und sich umdrehen.
func spawn_count() -> int:
	return _spawns.size()


func show_spawn(i: int) -> void:
	_spawn = i
	respawn()


func turn(a: float) -> void:
	_yaw += a


## Zurück an den gewählten Startpunkt; mit Stelle (Hauskoordinaten, nur Test --strand=u,w) dorthin, Blick auf den Shop.
func respawn(at := AT_SPAWN) -> void:
	acts.cancel()
	var s: Dictionary = _spawns[_spawn]
	var p := Vector2(s["x"], s["z"])
	var y := maxf(_floor_at(p.x, p.y), float(s.get("y", -INF)))
	var drop := SPAWN_DROP
	var d := Vector3(s["look"][0], 0.0, s["look"][1])
	if at != AT_SPAWN:
		p = house(at.x, at.y)
		y = _floor_at(p.x, p.y)
		drop = 0.05                          # im Shop wäre sonst die Decke im Weg
		d = house_dir(0.0, 1.0)
	_body.position = Vector3(p.x, y + drop, p.y)
	_body.velocity = Vector3.ZERO
	_shove = Vector3.ZERO
	_yaw = atan2(d.x, d.z)
	_fig.rotation.y = _yaw
	_pitch = -0.16
	_prep = -1.0
	_jumped = false
	_air = 0.0
	_leap = 0.0
	_jw = 0.0
	_land_t = 9.0
	_eye_y = NAN
	_dist_now = _dist


# ---------------------------------------------------------------- Aufbau

func _build_collision() -> void:
	FloatDock.still()
	BoatFloat.still()
	var solid := StaticBody3D.new()
	solid.collision_layer = LAYER
	solid.collision_mask = 0
	add_child(solid)
	for mi: MeshInstance3D in (game.beach as Beach).find_children("*", "MeshInstance3D", true, false):
		await SoftStart.atem()
		var box := mi.global_transform * mi.get_aabb()
		var plan := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
		if not (plan.intersects(AREA) or plan.intersects(WAY)) or mi.skin != null \
				or (mi.get_parent() is Wakeboard and mi.get_aabb().get_longest_axis_size() < 1.0) or _on_boot(mi) \
				or (mi.has_meta(BeachProps.FAR) and not mi.has_meta(BeachProps.COLLIDE)) or mi.has_meta(BeachProps.NO_COLLIDE):
			continue
		var shape := mi.mesh.create_trimesh_shape()
		if shape == null:
			continue
		shape.backface_collision = true
		var col := CollisionShape3D.new()
		col.shape = shape
		solid.add_child(col)
		col.global_transform = mi.global_transform
		if mi.get_parent().name == BeachProps.BIKES:
			col.disabled = not (mi.get_parent() as Node3D).visible
			col.add_to_group(BeachProps.BIKES)
		if game.beach.boat and (game.beach.boat as Node3D).is_ancestor_of(mi):
			boat_shapes.append(col)
		if mi.get_parent() is Wakeboard:
			_board_shapes[mi.get_parent()] = [col, mi.transform]
	var cloth := StaticBody3D.new()
	cloth.collision_layer = ROOF
	cloth.collision_mask = 0
	add_child(cloth)
	for mi: MeshInstance3D in (game.beach as Beach).find_children("Strand_sonnenschirm_tuch*", "MeshInstance3D", true, false):
		var tc := CollisionShape3D.new()
		var tuch := mi.mesh.create_trimesh_shape()
		tuch.backface_collision = true
		tc.shape = tuch
		cloth.add_child(tc)
		tc.global_transform = mi.global_transform
	for foot in BeachProps.trunks:        # Palmen: nur der Stamm
		var cyl := CylinderShape3D.new()
		cyl.radius = BeachProps.TRUNK_R
		cyl.height = 2.4
		var tc := CollisionShape3D.new()
		tc.shape = cyl
		tc.position = foot + Vector3(0.0, 1.2, 0.0)
		solid.add_child(tc)
	# Gelände rundherum (gleiche Höhen wie die Grafik) in Kacheln, damit ein Blitzkrater nur seine eigene neu baut
	await _build_ground(AREA)
	await _build_ground(WAY)


const TILE := 8.0                    # m


func _build_ground(area: Rect2) -> void:
	for iz in range(floori((area.position.y - 3.0) / TILE), ceili((area.end.y + 3.0) / TILE)):
		for ix in range(floori((area.position.x - 3.0) / TILE), ceili((area.end.x + 3.0) / TILE)):
			await SoftStart.atem()
			if _ground.has(Vector2i(ix, iz)):            # Strand und Weg überlappen sich
				continue
			var body := StaticBody3D.new()
			body.collision_layer = LAYER
			body.collision_mask = 0
			var gc := CollisionShape3D.new()
			gc.shape = _tile_shape(ix, iz, 0.25 if Geo.has_dent(ix * TILE, iz * TILE, TILE) else 0.5)     # 0,5 m wie am geformten Ufer
			body.add_child(gc)
			add_child(body)
			_ground[Vector2i(ix, iz)] = gc


func _tile_shape(ix: int, iz: int, step: float) -> ConcavePolygonShape3D:
	var n := int(TILE / step)
	var verts := PackedVector3Array()
	for j in n + 1:
		for i in n + 1:
			var x := ix * TILE + i * step
			var z := iz * TILE + j * step
			verts.append(Vector3(x, Geo.height(x, z) + (fx.offset(x, z) if fx else 0.0), z))
	var faces := PackedVector3Array()
	for j in n:
		for i in n:
			var a := j * (n + 1) + i
			for k: int in [a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1]:
				faces.append(verts[k])
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	return shape


## Boden um eine Stelle neu (Krater entstanden oder zugespült), feiner als sonst.
func retile(at: Vector3, r: float) -> void:
	for iz in range(floori((at.z - r) / TILE), floori((at.z + r) / TILE) + 1):
		for ix in range(floori((at.x - r) / TILE), floori((at.x + r) / TILE) + 1):
			var gc: CollisionShape3D = _ground.get(Vector2i(ix, iz))
			if gc:
				gc.shape = _tile_shape(ix, iz, 0.25)


## Blitz ganz in der Nähe: Druckwelle schiebt einen weg, man hüpft erschrocken, Handy und Gamepad vibrieren.
func shock(at: Vector3) -> void:
	var away := _body.position - at
	away.y = 0.0
	var k := 1.0 - smoothstep(4.0, 13.0, away.length())
	if k <= 0.0:
		return
	_shove = away.normalized() * 3.2 * k
	_scare = 1.0 + 1.2 * k
	tap(0.5, lerpf(-22.0, -8.0, k), int(60 + 180 * k), k)


## Bindungen der Leihbretter: viele Dreiecke, für die Kollision unwichtig (das Brett selbst bleibt).
func _on_boot(mi: Node) -> bool:
	var p := mi.get_parent()
	return p != null and not p is Wakeboard and p.get_parent() is Wakeboard


## Kleinkram für die Nähe, nur in diesem Modus (nach Fotos, nichts dazuerfinden).
func _build_details() -> void:
	# Gang mit den Umkleiden: am Ende lehnen zwei Bretter am Zaun (Foto „shop-rechte seite-innen“)
	var back := house_dir(0.0, 1.0)
	var side := house_dir(1.0, 0.0)
	for k in 2:
		var p := house(8.72 + k * 0.52, 7.42)
		var bd := BoardLibrary.make(1 + k)
		# Brettlänge nach oben, leicht an den Zaun gelehnt, Bindungen nach vorne
		var up := (Vector3.UP + back * 0.12).normalized()
		var front := side.cross(up).normalized()
		if front.dot(back) > 0.0:
			front = -front
		bd.transform = Transform3D(Basis(front.cross(up), front, up), Vector3(p.x, DECK_Y + Wakeboard.LENGTH * 0.5, p.y))
		add_child(bd)


# ---------------------------------------------------------------- Spuren im Sand

const TRACK_STEP := 0.25             # m, Punktabstand der Reifenspuren
const PRINTS := 120                  # so viele eigene Fußabdrücke gleichzeitig
const PRINT_LIFE := 50.0             # s, bis einer ganz verweht ist

var _track_mat: ShaderMaterial
var _prints: MultiMesh
var _print_age := PackedFloat32Array()
var _print_next := 0
var _print_t := 0.0
var _foot_down := {"l": true, "r": true}


## Reifenprofil entlang der in Blender gezeichneten Linien (die platt gefahrene Fahrbahn selbst steckt im Gelände-Shader).
func _build_tracks() -> void:
	var terrain: Terrain = game.terrain
	terrain.set_near(true)               # vor den Kopien des Boden-Materials
	_track_mat = terrain.track_material()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 0
	for line: Dictionary in terrain.tracks.get("lines", []):
		var pts := PackedVector2Array()
		for k in range(0, (line["p"] as Array).size(), 2):
			pts.append(Vector2(line["p"][k], line["p"][k + 1]))
		if pts.size() < 3:
			continue
		var power: float = line["kraft"]
		if line["art"] == "auto":
			for side: float in [-0.76, 0.76]:
				count = _add_track(st, pts, side, 0.25, Vector2(0.0, 0.5), 1.0, power, count)
		elif line["art"] == "fahrrad":
			count = _add_track(st, pts, 0.0, 0.08, Vector2(0.5, 0.75), 0.5, power, count)
	if count > 0:
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = _track_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	# eigene Fußabdrücke
	var quad := SurfaceTool.new()
	quad.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 4:
		for i in 4:
			var inner := (i == 1 or i == 2) and (j == 1 or j == 2)
			var c := Vector2(-0.1 if i < 2 else 0.1, -0.2 if j < 2 else 0.2)
			var out := Vector2(RIM if i == 3 else (-RIM if i == 0 else 0.0), RIM if j == 3 else (-RIM if j == 0 else 0.0))
			quad.set_normal(Vector3.UP)
			quad.set_tangent(Plane(1, 0, 0, 1))
			quad.set_uv(Vector2(0.875 + c.x * 1.24, 0.5 - c.y * 2.48))
			quad.set_color(Color(1, 1, 1, 1) if inner else Color(1, 0, 1, 0))
			quad.add_vertex(Vector3(c.x + out.x, 0.0 if inner else -0.014, c.y + out.y))
	for j in 3:
		for i in 3:
			var a := j * 4 + i
			for k: int in ([0, 1, 5, 0, 5, 4] if (i + j) % 2 == 0 else [0, 1, 4, 1, 5, 4]):
				quad.add_index(a + k)
	_prints = MultiMesh.new()
	_prints.transform_format = MultiMesh.TRANSFORM_3D
	_prints.use_colors = true
	_prints.mesh = quad.commit()
	_prints.instance_count = PRINTS
	_print_age.resize(PRINTS)
	_print_age.fill(PRINT_LIFE)
	_print_next = 0
	for i in PRINTS:
		_prints.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -50, 0)))
		_prints.set_instance_color(i, Color(1, 1, 1, 0))
	var mm := MultiMeshInstance3D.new()
	mm.multimesh = _prints
	mm.material_override = _track_mat
	mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var all := AREA.merge(WAY)
	mm.custom_aabb = AABB(Vector3(all.position.x, -2.0, all.position.y), Vector3(all.size.x, 20.0, all.size.y))
	add_child(mm)


const RIM := 0.1                     # m: Rand um Abdrücke und Reifenspuren, der in den Boden ausläuft (siehe SPUR in terrain.gdshaderinc)


## Ein Rad: schmales Netz auf dem Gelände, side = Versatz quer, half = halbe Breite, u = Streifen in spuren.png, length = m je Kachel.
func _add_track(st: SurfaceTool, pts: PackedVector2Array, side: float, half: float, u: Vector2, length: float, power: float, first: int) -> int:
	var n := pts.size()
	var way := 0.0
	for i in n:
		var dir := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var across := Vector2(-dir.y, dir.x)
		if i > 0:
			way += pts[i].distance_to(pts[i - 1])
		var a := power * minf(1.0, minf(i, n - 1 - i) * TRACK_STEP / 2.0)       # läuft an den Enden aus
		a *= 0.72 + 0.28 * sin(way * 0.9 + side * 5.0) * sin(way * 0.37 + 1.0)    # mal deutlicher, mal verweht
		for k: int in 4:                       # Rand, links, rechts, Rand
			var rim := k == 0 or k == 3
			var p := pts[i] + across * (side + (half + (RIM if rim else 0.0)) * (-1.0 if k < 2 else 1.0))
			var e := 0.5
			st.set_normal(Vector3(Geo.height(p.x - e, p.y) - Geo.height(p.x + e, p.y), 2.0 * e, Geo.height(p.x, p.y - e) - Geo.height(p.x, p.y + e)).normalized())
			st.set_tangent(Plane(across.x, 0.0, across.y, 1.0))
			st.set_uv(Vector2(lerpf(u.x, u.y, 0.01 if k < 2 else 0.99), way / length))
			st.set_color(Color(1, 0, 1, 0) if rim else Color(1, 1, 1, a))
			st.add_vertex(Vector3(p.x, Geo.height(p.x, p.y) + (-0.004 if rim else 0.008), p.y))
	for i in n - 1:
		for j in 3:
			var q := first + i * 4 + j
			for k: int in [q, q + 4, q + 1, q + 1, q + 4, q + 5]:
				st.add_index(k)
	return first + n * 4


## Fuß setzt auf: Abdruck, wenn man auf dem Gelände steht (nicht auf Terrasse oder Steg). Neben dem Sand zeigt der Shader nichts.
func _add_print(foot: Vector3, left: bool) -> void:
	var h := Geo.height(foot.x, foot.z)
	if _prints == null or absf(_body.position.y - Geo.height(_body.position.x, _body.position.z)) > 0.12:
		return
	var up := Vector3(Geo.height(foot.x - 0.3, foot.z) - Geo.height(foot.x + 0.3, foot.z), 0.6, Geo.height(foot.x, foot.z - 0.3) - Geo.height(foot.x, foot.z + 0.3)).normalized()
	var ahead := Vector3(sin(_fig.rotation.y), 0.0, cos(_fig.rotation.y))
	var right := up.cross(ahead).normalized()
	var i := _print_next
	_print_next = (i + 1) % PRINTS
	_print_age[i] = 0.0
	# spuren.png zeigt den rechten Fuß, links gespiegelt (right zeigt zur linken Hand); Rot der Farbe = Richtung für den Shader
	_prints.set_instance_transform(i, Transform3D(Basis(right * (1.0 if left else -1.0), up, right.cross(up)), Vector3(foot.x, h + 0.012, foot.z)))
	_prints.set_instance_color(i, Color(1.0 if left else 0.0, 1, 1, 1))


func _fade_prints(delta: float) -> void:
	(game.terrain as Terrain).near_sun((game.weather as Weather).sun)
	_print_t += delta
	if _prints == null or _print_t < 0.2:
		return
	for i in PRINTS:
		if _print_age[i] < PRINT_LIFE:
			_print_age[i] += _print_t
			_prints.set_instance_color(i, Color(_prints.get_instance_color(i).r, 1, 1, 1.0 - smoothstep(PRINT_LIFE * 0.3, PRINT_LIFE, _print_age[i])))
	_print_t = 0.0


const DECK_Y := 4.78                 # Oberkante der Terrasse


func _build_figure() -> void:
	_body = CharacterBody3D.new()
	_body.collision_layer = 0
	_body.collision_mask = LAYER | ShopInside.SOFT
	_body.floor_max_angle = deg_to_rad(50.0)
	_body.floor_snap_length = 0.3
	var cap := CapsuleShape3D.new()
	cap.radius = RADIUS
	cap.height = TALL
	var col := CollisionShape3D.new()
	col.shape = cap
	col.position.y = TALL * 0.5
	_body.add_child(col)
	add_child(_body)
	_fig = Node3D.new()
	_fig.scale = Vector3.ONE * BODY
	_body.add_child(_fig)
	if not ResourceLoader.exists(MODEL):
		return
	var human: Node3D = (load(MODEL) as PackedScene).instantiate()
	_fig.add_child(human)
	_rig = HumanRig.new(HumanRig.find_skeleton(human))
	var worn: Dictionary = (game.settings as GameSettings).dressed(wear)      # im Nikolaus-Szenario das Kostüm, wear bleibt
	if game._quit_after > 0.0:
		print("STRAND trägt ", worn, ", eigene Kleidung ", wear)
	_look.vest = maxi(worn["vest"], 0)
	_look.pants = worn["pants"]
	_look.top = worn["top"]
	_look.sim_rig = _rig
	_look.dress(human)
	Fabric.dress(_look)
	if int(worn["helmet"]) < 0:
		return
	var att := BoneAttachment3D.new()
	att.bone_name = "head"
	_rig.skeleton.add_child(att)
	var helmet := Helmet.worn(worn["helmet"])
	helmet.transform = Transform3D(_rig.rest_global("head").basis.orthonormalized().inverse(), Vector3.ZERO)
	att.add_child(helmet)


## Test: Schnelli, Ava, Cliff und Flippy (F4 „Haut (Test)“: PEOPLE_ON 0 = aus, gilt beim nächsten Betreten).
func _build_people() -> void:
	if PEOPLE_ON < 0.5 or _rig == null:
		return
	people = BeachPeople.new()
	add_child(people)
	people.setup(self, _rig.rest_global("pelvis").origin.y)
	await SoftStart.atem()
	guests = BeachGuests.new()
	add_child(guests)
	var q: int = game.settings.get_v("quality")
	guests.setup(self, mini(q, 1) if game.mobile.active else q)
	await SoftStart.atem()
	_bump = FistBump.new()
	add_child(_bump)
	_bump.setup(self)


## Alle, die den Shop betreten können (ShopInside gibt ihnen dort das Innenlicht).
func figures() -> Array[Node3D]:
	var out: Array[Node3D] = [_fig]
	if is_instance_valid(AvaService.ava):
		out.append(AvaService.ava)
	for f in get_tree().get_nodes_in_group(ShopInside.FIGUR):      # Romy und die Kundschaft
		out.append(f)
	return out


## Ohne Ausrüstung: barfuß im T-Shirt, kein Helm, keine Weste – so kommt man an den Strand.
func wear_casual() -> void:
	var s: GameSettings = game.settings
	var top := clampi(int(s.get_v("top")), 0, GameSettings.TOPS - 1)
	wear = {"helmet": -1, "vest": -1, "pants": s.get_v("pants"), "top": 2 if top == 0 or RiderLook.TOPS[top].get("under_vest", false) else top}


## Die eigene Ausrüstung aus den Einstellungen, wie auf dem Wasser.
func wear_own() -> void:
	var s: GameSettings = game.settings
	wear = {"helmet": s.get_v("helmet"), "vest": s.get_v("vest"), "pants": s.get_v("pants"), "top": s.get_v("top")}


## Aussehen geändert (Einstellungen, Taste K): Ausrüstung anziehen, damit man es sieht.
func refresh_look() -> void:
	wear_own()
	rebuild_look()


## Figur neu bauen, Platz behalten – einmal je Bild, auch wenn sich
## mehrere Teile zugleich ändern.
func rebuild_look() -> void:
	if not _look_dirty:
		_look_dirty = true
		_rebuild_look.call_deferred()


func _rebuild_look() -> void:
	_look_dirty = false
	if not active:
		return
	var at := _body.position
	var yaw := _fig.rotation.y
	_body.queue_free()
	_build_figure()
	_body.position = at
	_fig.rotation.y = yaw


func _build_hint() -> void:
	_ui = CanvasLayer.new()
	add_child(_ui)
	_hint = Label.new()
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.offset_bottom = -24.0
	_hint.offset_left = 24.0
	_hint.offset_right = -24.0
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.add_theme_font_size_override("font_size", 20)
	_hint.add_theme_constant_override("outline_size", 8)
	_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_ui.add_child(_hint)
	if mobile and mobile.active:             # Tasten liegen unten: Hinweis nach oben
		_hint.set_anchors_preset(Control.PRESET_TOP_WIDE)
		_hint.grow_vertical = Control.GROW_DIRECTION_END
		_hint.offset_top = 24.0
		_hint.offset_left = 130.0
	_title = Label.new()
	_title.anchor_right = 1.0
	_title.anchor_top = 0.2
	_title.anchor_bottom = 0.2
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_theme_font_size_override("font_size", 42)
	_title.add_theme_constant_override("outline_size", 8)
	_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	_title.visible = false
	_ui.add_child(_title)
	_ui.add_child(_ach)
	show_help()


## Der aufblasbare Park auf dem See nebenan, null = gibt es nicht.
func park() -> WaterPark:
	if not is_instance_valid(_park):
		_park = get_tree().get_first_node_in_group(WaterPark.KIND) as WaterPark
	return _park


## Kurze Meldung oben in der Mitte (Szenario-Name), das HUD ist am Strand aus.
func show_title(text: String) -> void:
	_title.text = text
	_title.visible = true
	_title_t = 2.0


func show_achievement(title: String) -> void:
	_ach.show_name(title)


func show_help() -> void:
	if mobile and mobile.active:
		_say(tr("Pfeile: laufen     Finger ziehen: umsehen     AKTION: setzen, Tür, Brett, SUP, Boot"), 8.0)
	else:
		_say(tr("Pfeile / WASD: laufen     Umschalt: rennen     Alt: Aktion     H: alle Tasten"), 8.0)


func _say(text: String, sec: float) -> void:
	_hint.text = text
	_hint_t = sec


# ---------------------------------------------------------------- Bewegung

## Höhe des Bodens (Gelände oder Terrasse) an einer Stelle.
func _floor_at(x: float, z: float) -> float:
	var y := Geo.height(x, z)
	for r: Rect2 in Terrain.SHOP_RECTS:
		var d := Vector2(x, z) - Terrain.SHOP_CORNER
		var p := Vector2(d.dot(Vector2(-sin(Terrain.SHOP_YAW), cos(Terrain.SHOP_YAW))), d.dot(Vector2(cos(Terrain.SHOP_YAW), sin(Terrain.SHOP_YAW))))
		if r.has_point(p):
			y = maxf(y, DECK_Y)
	return y + (fx.offset(x, z) if fx else 0.0)


func _physics_process(delta: float) -> void:
	if not active:
		return
	var stick := Input.get_vector("steer_left", "steer_right", "pitch_front", "pitch_back")
	var fwd := Vector3(sin(_yaw), 0.0, cos(_yaw))
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var dir := (fwd * -stick.y + right * stick.x).limit_length(1.0)
	if not test_path.is_empty():
		dir = _test_dir(delta)
	if acts.busy():
		acts.move(delta, stick)
		_shove = Vector3.ZERO
		_scare = 0.0
		return
	var run := wants_run()
	var want := _bounded(dir * (RUN if run else WALK) + _shove, delta)
	_shove *= exp(-5.0 * delta)
	var v := _body.velocity
	var ground := _body.is_on_floor()
	var h := Vector3(v.x, 0.0, v.z).lerp(want, 1.0 - exp(-(ACCEL if ground else AIR_ACCEL) * delta))
	if ground:
		if _air > 0.0:
			_landed(-_vy)
		_air = 0.0
		_jumped = false
		v.y = 0.0
		_body.floor_snap_length = 0.3
	else:
		_air += delta
		h = _bounded(h, delta)               # der Schwung trägt einen auch im Sprung nicht ins Wasser
		v.y -= (FALL if v.y <= 0.0 else (RISE if Input.is_action_pressed("jump") or not _jumped else RISE_CUT)) * delta
	if _scare > 0.0 and ground and _prep < 0.0:
		_jumped = true
		_leap = 0.0
		_land_t = 9.0
		v.y = _scare
		_body.floor_snap_length = 0.0
	_scare = 0.0
	_buffer = BUFFER if Input.is_action_just_pressed("jump") else _buffer - delta
	if _prep < 0.0 and _buffer > 0.0 and not _jumped and _air < COYOTE:
		_buffer = 0.0
		_prep = 0.0
		_leap = smoothstep(1.2, 3.4, _speed)
		_lead = _next_foot()
	if _prep >= 0.0:
		_prep += delta
		if _prep >= lerpf(PREP.x, PREP.y, _leap):      # Abdruck
			_prep = -1.0
			_jumped = true
			_land_t = 9.0
			v.y = JUMP
			_body.floor_snap_length = 0.0
	_vy = v.y
	_body.velocity = Vector3(h.x, v.y, h.z)
	if ground and v.y <= 0.0:
		_step_up(h * delta)
	_body.move_and_slide()
	var real := _body.get_real_velocity()
	_speed = lerpf(_speed, Vector2(real.x, real.z).length(), 1.0 - exp(-12.0 * delta))
	if h.length() > 0.2 and _shove.length() < 0.4:
		_fig.rotation.y = lerp_angle(_fig.rotation.y, atan2(h.x, h.z), 1.0 - exp(-TURN * delta))
	elif _bump and not is_nan(_bump.my_yaw()):         # im Stehen zu dem drehen, der die Faust hinhält
		_fig.rotation.y = lerp_angle(_fig.rotation.y, _bump.my_yaw(), 1.0 - exp(-8.0 * delta))
	if ground and _body.position.y > SHORE and _solid(_body.position):
		_safe = _body.position
	elif _body.position.y < -0.4 and _safe != Vector3.ZERO:      # doch in einen Spalt gerutscht: zurück auf den Steg
		_body.position = _safe
		_body.velocity = Vector3.ZERO
	if _body.position.y < Geo.height(_body.position.x, _body.position.z) - 1.0:
		respawn()                            # durch den Boden gefallen (sollte nicht vorkommen)
	_log += delta
	if _log >= 0.5 and game._quit_after > 0.0:
		_log = 0.0
		var d := Vector2(_body.position.x, _body.position.z) - Terrain.SHOP_CORNER
		print("STRAND x=%.2f z=%.2f u=%.2f w=%.2f y=%.2f v=%.1f boden=%s dock=%.3f" % [_body.position.x, _body.position.z, d.dot(Vector2(-sin(Terrain.SHOP_YAW), cos(Terrain.SHOP_YAW))),
			d.dot(Vector2(cos(Terrain.SHOP_YAW), sin(Terrain.SHOP_YAW))), _body.position.y, _speed, ground, _lift])
		for r: Rider in [game.npc, game.beach_npc]:
			print("  FAHRER %s x=%.1f z=%.1f %s %.1f km/h" % ["Terminal 2" if r.cable == game.cable else "Terminal 1", r.pos.x, r.pos.z, Rider.Mode.keys()[r.mode], r.horizontal_speed() * 3.6])


var run_held := false                # Wiedergabe einer Aufnahme (Replay): rennt gerade


func wants_run() -> bool:
	if game.replay._playing:
		return run_held
	# L2 liegt auch auf „release“ (Driften), wechselt am Strand aber den Startpunkt
	return (Input.is_action_pressed("release") and not Input.is_physical_key_pressed(KEY_ALT) and not Input.is_action_pressed("spawn_prev")) or Input.is_physical_key_pressed(KEY_SHIFT)


## Für Replay: wo die Figur steht.
func place() -> Vector3:
	return _body.position


## Womit man gerade über den See fährt (SUP oder Boot), sonst null.
func _ride() -> LakeRide:
	if acts.sup.state == BeachSupRide.RIDE:
		return acts.sup
	return acts.boat if acts.boat.state == BeachBoatRide.RIDE else null


## Für Replay: Figur und Kamera in diesem Tick (x, y, z, Drehung, Kamera: Richtung, Neigung, Abstand, beschäftigt mit einer Aktion).
func track() -> Array:
	var p := _body.position.snappedf(0.001)
	var ride := _ride()
	if ride:                             # Mitte des Bretts bzw. Boots: dort sitzt man am Heck, nicht in der Mitte
		p = Vector3(ride._pos.x, p.y, ride._pos.y).snappedf(0.001)
	return [p.x, p.y, p.z, snappedf(ride._yaw if ride else _fig.rotation.y, 0.001), snappedf(_yaw, 0.0001), snappedf(_pitch, 0.0001), snappedf(_dist, 0.001), 2 if ride else int(acts.busy())]


## Wiedergabe: Kamera genau wie aufgenommen, die Figur läuft selbst und wird nur sanft auf dem aufgenommenen Weg gehalten.
## a, b = zwei Punkte aus track() mit dem Tick davor, k dazwischen.
func follow(a: Array, b: Array, k: float) -> void:
	_yaw = lerp_angle(a[5], b[5], k)
	_pitch = lerpf(a[6], b[6], k)
	_dist = lerpf(a[7], b[7], k)
	_idle = 0.0
	var ride := _ride()
	if int(a[8]) == 2 and int(b[8]) == 2 and ride:
		ride.follow(Vector2(a[1], a[3]).lerp(Vector2(b[1], b[3]), k), lerp_angle(a[4], b[4], k))
	if acts.busy() or int(a[8]) != 0:
		return
	var off := Vector3(a[1], a[2], a[3]).lerp(Vector3(b[1], b[2], b[3]), k) - _body.position
	if off.length() > 1.0:
		_body.position += off
	elif off.length() > 0.002:
		_body.position += off * 0.25
	_fig.rotation.y = lerp_angle(_fig.rotation.y, lerp_angle(a[4], b[4], k), 0.25)


## Wieder am Boden (fall = Tempo nach unten): abfedern, Ton, Abdrücke; nach einem Satz geht der Schritt mit dem vorderen Bein weiter.
func _landed(fall: float) -> void:
	if not _jumped and _air < 0.18:
		return                               # nur eine Stufe
	_land_t = 0.0
	_land_k = clampf(fall / 4.6, 0.25, 1.0)
	if game._quit_after > 0.0:
		print("SPRUNG gelandet nach %.2f s mit %.1f m/s, Satz %.1f" % [_air, fall, _leap])
	tap(lerpf(0.75, 0.62, _land_k), lerpf(-24.0, -14.0, _land_k), 12, 0.2 * _land_k)
	if _rig == null:
		return
	if _leap > 0.5 and _load_gait():
		_cycle = _down(_lead)
	for side: String in ["l", "r"]:
		if _leap <= 0.5 or side == _lead:
			var foot := _rig.global_pose("foot_" + side).origin
			_add_print(_fig.global_transform * Vector3(foot.x, 0.0, foot.z + 0.05), side == "l")


## Stelle im Schrittzyklus, an der dieser Fuß aufsetzt.
func _down(side: String) -> float:
	return lerpf(_gait_data["gehen"]["down"][side], _gait_data["rennen"]["down"][side], clampf((_speed - WALK) / (RUN - WALK), 0.0, 1.0))


## Welcher Fuß als nächster aufsetzen würde: der schwingt beim Satz nach vorn, der andere drückt ab.
func _next_foot() -> String:
	if not _load_gait():
		return "l"
	return "l" if fposmod(_down("l") - _cycle, 1.0) < fposmod(_down("r") - _cycle, 1.0) else "r"


## Leiser Stoß (Ton, Handy und Gamepad vibrieren kurz).
func tap(pitch: float, db: float, ms: int, rumble: float) -> void:
	(game.sfx as Sfx).tap(pitch, db, ms)
	for pad in TestRun.pads():
		Input.start_joy_vibration(pad, rumble, rumble * 0.5, 0.09)


## Test: Richtung zum nächsten Wegpunkt; Ausgabe WEG erreicht / hängt (nach 12 s) mit Ort und Höhe.
func _test_dir(delta: float) -> Vector3:
	_test_t += delta
	var p := _body.position
	var to: Vector2 = test_path[0] - Vector2(p.x, p.z)
	if to.length() < 0.3 or _test_t > 12.0:
		print("WEG %s %s bei x=%.2f y=%.2f z=%.2f" % ["erreicht" if to.length() < 0.3 else "HÄNGT vor", test_path[0], p.x, p.y, p.z])
		test_path.pop_front()
		_test_t = 0.0
	return Vector3(to.x, 0.0, to.y).normalized()


## Am Rand des Bereichs und am Wasser ist Schluss: man gleitet daran entlang bzw. bleibt stehen. Stege trägt es.
func _bounded(v: Vector3, delta: float) -> Vector3:
	if v.length() < 0.05:
		return v
	var p := _body.position
	var next := p + v * delta * 4.0
	if not _allowed(next.x, next.z) and _allowed(p.x, p.z):      # wer doch einmal draußen steht, darf immer zurück
		if not _allowed(next.x, p.z):
			v.x = 0.0
		if not _allowed(p.x + v.x * delta * 4.0, next.z):
			v.z = 0.0
		_say(tr("Weiter geht es hier noch nicht."), 2.0)
	for turn: float in [0.0, 0.7, -0.7, 1.3, -1.3]:
		var w := v.rotated(Vector3.UP, turn) * cos(turn)
		if w.length() < 0.05 or _dry(p, w, delta):
			return w
	return Vector3.ZERO


func _allowed(x: float, z: float) -> bool:
	return AREA.grow(-1.0).has_point(Vector2(x, z)) or WAY.grow(-1.0).has_point(Vector2(x, z))


## Ist in dieser Richtung gleich noch Land oder ein Steg (auch hinter einem Spalt bis GAP)?
func _dry(p: Vector3, v: Vector3, delta: float) -> bool:
	var reach := maxf(0.3, v.length() * delta)
	var at := p + v.normalized() * reach
	if _solid(at):
		return true
	var side := v.normalized().cross(Vector3.UP) * 0.2
	for more: float in [GAP * 0.5, GAP]:        # drüben muss Platz für beide Füße sein, sonst rutscht man an Ecken ab
		var over := at + v.normalized() * more
		if _solid(over) and _solid(over + side) and _solid(over - side):
			return true
	var h := Geo.height(at.x, at.z)
	return h > Geo.height(p.x, p.z) and Geo.height(p.x, p.z) < SHORE and p.y < SHORE     # im Flachen: zurück an Land


## Land oder Steg an dieser Stelle (höchstens eine Stufe höher als at)?
func _solid(at: Vector3) -> bool:
	if Geo.height(at.x, at.z) >= SHORE:
		return true
	var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x, at.y + STEP_UP + 0.1, at.z), Vector3(at.x, SHORE, at.z), LAYER)
	ray.hit_back_faces = true
	return not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## Niedrige Stufe voraus: Körper hinaufheben, wenn oben Platz und wieder Boden ist.
func _step_up(motion: Vector3) -> void:
	if motion.length() < 0.001:
		return
	var from := _body.global_transform
	if not _body.test_move(from, motion):
		return
	var up := Vector3.UP * STEP_UP
	if _body.test_move(from, up):
		return
	var fwd := motion.normalized() * maxf(motion.length(), 0.08)
	var high := from.translated(up)
	if _body.test_move(high, fwd):
		return
	var hit := KinematicCollision3D.new()
	if not _body.test_move(high.translated(fwd), -up, hit) or hit.get_normal().y < 0.7:
		return
	var rise := STEP_UP + hit.get_travel().y
	if rise > 0.02:
		_body.global_position += Vector3.UP * (rise + 0.01) + fwd


# ---------------------------------------------------------------- Kamera und Haltung

func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	var mb := event as InputEventMouseButton
	if mb and mb.pressed:
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist = maxf(_dist - 0.4, acts.cam_min())
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist = minf(_dist + 0.4, CAM_MAX)
		elif mb.button_index == MOUSE_BUTTON_LEFT and not (mobile and mobile.active):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	var mm := event as InputEventMouseMotion
	if mm and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_turn_view(mm.relative.x * 0.004, mm.relative.y * 0.003)
	var drag := event as InputEventScreenDrag
	if drag and mobile and not mobile.holds_pad(drag.index):
		var k := 3.0 / maxf(minf(get_viewport().get_visible_rect().size.x, get_viewport().get_visible_rect().size.y), 1.0)
		_turn_view(drag.relative.x * k, drag.relative.y * k * 0.7)


func _turn_view(dx: float, dy: float) -> void:
	_yaw -= dx
	_pitch = clampf(_pitch - dy, -1.1, 0.5)
	_idle = 0.0


func _process(delta: float) -> void:
	if not active:
		return
	_t += delta
	_step_spawn(delta)
	var look := Input.get_vector("cam_left", "cam_right", "cam_up", "cam_down")
	if look.length() > 0.1:
		_turn_view(look.x * 2.5 * delta, look.y * 1.5 * delta)
	_idle += delta
	# beim Laufen zieht die Kamera langsam hinter die Figur (nicht, wenn man auf sie zuläuft)
	if _idle > CAM_BACK and _speed > 0.4:
		var off := angle_difference(_yaw, _fig.rotation.y)
		if absf(off) < 2.4:
			_yaw += off * (1.0 - exp(-delta * 1.1))
	acts.step(delta)
	_lift = _dock_ride.step(_body.position, not acts.sup.active() and not acts.boat.active(), delta)
	_fig.position.y = _lift
	_place_cam(delta)
	if _bump and _rig:
		_bump.step(delta)
	_pose(delta)
	_fade_prints(delta)
	_title_t -= delta
	_title.visible = _title_t > 0.0
	_hint_t = maxf(_hint_t - delta, 0.0)
	_hint.modulate.a = clampf(_hint_t, 0.0, 1.0)


func _place_cam(delta: float) -> void:
	var foot_y := _body.global_position.y + _lift     # beim Springen und auf Stufen zieht die Kamera weich nach, sonst hüpft das ganze Bild mit
	_eye_y = foot_y if is_nan(_eye_y) or absf(foot_y - _eye_y) > 1.2 else lerpf(_eye_y, foot_y, 1.0 - exp(-(6.0 if _air > 0.0 else 11.0) * delta))
	var eye := Vector3(_body.global_position.x, _eye_y + acts.eye(), _body.global_position.z)
	var view := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch))
	# Wand im Weg: Kamera heran, sonst schaut man durchs Haus
	var ball := SphereShape3D.new()
	ball.radius = 0.16
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform = Transform3D(Basis.IDENTITY, eye)
	q.motion = -view * _dist
	q.collision_mask = LAYER
	var free := get_world_3d().direct_space_state.cast_motion(q)
	var room := _dist * (free[0] if free.size() > 0 else 1.0)
	_dist_now = room if room < _dist_now else lerpf(_dist_now, room, 1.0 - exp(-delta * 4.0))
	_cam.look_at_from_position(eye - view * maxf(_dist_now, 0.05) + quake, eye + view, Vector3.UP)
	_fig.visible = _dist_now > 0.7           # ganz nah: durch die Augen der Figur
	if test_view.size() == 6:
		_cam.look_at_from_position(Vector3(test_view[0], test_view[1], test_view[2]), Vector3(test_view[3], test_view[4], test_view[5]), Vector3.UP)
		_fig.visible = false


static func _load_gait() -> bool:
	if _gait_data.is_empty():
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(GAIT_FILE))
		if not raw is Dictionary:
			GAIT_NEW = 0.0
			return false
		for n: String in raw:
			var frames: Array = []
			for fr: Dictionary in raw[n]["frames"]:
				var bones := {}
				for b: String in fr["b"]:
					var q: Array = fr["b"][b]
					bones[b] = Quaternion(q[0], q[1], q[2], q[3]).normalized()
				frames.append([Vector3(fr["p"][0], fr["p"][1], fr["p"][2]), bones])
			_gait_data[n] = {"stride": float(raw[n]["stride"]), "down": raw[n]["down"], "frames": frames}
	return true


## Gehen und Rennen aus dem Clip, dazwischen gemischt (gleiche Schrittphase); w = Anteil gegenüber Stehen/Springen.
## Der Zyklus läuft mit dem zurückgelegten Weg, darum rutschen die Füße nicht.
func _apply_gait(delta: float, w: float, run: float) -> void:
	var before := _cycle
	_cycle = gait_pose(_rig, _cycle, delta * _speed / BODY, run, w)
	if w <= 0.0:
		return
	var g: Dictionary = _gait_data["gehen"]
	var r: Dictionary = _gait_data["rennen"]
	for side: String in ["l", "r"]:
		var mark := lerpf(g["down"][side], r["down"][side], run)
		if w > 0.5 and fposmod(_cycle - mark, 1.0) < fposmod(before - mark, 1.0):
			var foot := _rig.global_pose("foot_" + side).origin
			if _air <= 0.0:
				_add_print(_fig.global_transform * Vector3(foot.x, 0.0, foot.z + 0.05), side == "l")


## Dasselbe für jede Figur mit diesem Skelett (auch BeachPeople): way = Weg seit dem letzten Bild im Maßstab der Figur geteilt durch hip,
## hip = Beckenhöhe im Verhältnis zum Fahrer. Gibt die neue Stelle im Schrittzyklus zurück.
static func gait_pose(rig: HumanRig, cycle: float, way: float, run: float, w: float, hip := 1.0) -> float:
	if not _load_gait():
		return cycle
	var g: Dictionary = _gait_data["gehen"]
	var r: Dictionary = _gait_data["rennen"]
	cycle = fposmod(cycle + way / lerpf(g["stride"], r["stride"], run), 1.0)
	if w <= 0.0:
		return cycle
	var base := rig.snapshot()
	var gf: Array = g["frames"]
	var rf: Array = r["frames"]
	var at := cycle * gf.size()
	var i0 := int(at) % gf.size()
	var i1 := (i0 + 1) % gf.size()
	var k := at - floorf(at)
	var skel := rig.skeleton
	var pel := (gf[i0][0] as Vector3).lerp(gf[i1][0], k).lerp((rf[i0][0] as Vector3).lerp(rf[i1][0], k), run)
	for i in skel.get_bone_count():      # Eltern vor Kindern
		var bone := skel.get_bone_name(i)
		if not gf[i0][1].has(bone):
			continue
		var q: Quaternion = (gf[i0][1][bone] as Quaternion).slerp(gf[i1][1][bone], k)
		if run > 0.0:
			q = q.slerp((rf[i0][1][bone] as Quaternion).slerp(rf[i1][1][bone], k), run)
		var origin := pel * hip if bone == "pelvis" else rig.global_pose(bone).origin
		rig.set_global(bone, Transform3D(Basis(q) * rig.rest_global(bone).basis, origin))
	for side: String in ["l", "r"]:
		StandPose.soft_hand(rig, side)
	rig.blend_from(base, 1.0 - w)
	return cycle


## Gehen/Rennen: Fuß am Boden wandert genau mit dem Tempo nach hinten (rutscht nicht), Arme schwingen gegengleich.
func _pose(delta: float) -> void:
	if _rig == null:
		return
	var walk := clampf(_speed / 0.8, 0.0, 1.0)
	var run := clampf((_speed - WALK) / (RUN - WALK), 0.0, 1.0)
	var gait_w := 0.0
	var gait_run := run
	if GAIT_NEW >= 0.5 and _load_gait():
		gait_w = walk
		walk = 0.0                       # darunter nur Stehen bzw. Springen
		run = 0.0
	var stride := lerpf(0.33, 0.62, run) * lerpf(0.5, 1.0, walk)
	_phase = fposmod(_phase + delta * _speed / BODY * PI / (2.0 * stride), TAU)
	_step_jump(delta)
	var air := smoothstep(0.0, 1.0, _jw)
	_rig.begin()
	if gait_w > 0.0 or (GAIT_NEW >= 0.5 and _load_gait()):      # Stehen mit Leerlauf; nur im Sprung die Pose darunter
		StandPose.apply(_rig, _idle_t, 0.0)
		if gait_w > 0.0 and air < 1.0:
			_apply_gait(delta, gait_w, gait_run)
		if air > 0.0:
			var ground_pose := _rig.snapshot()
			_rig.begin()
			_pose_jump()
			_rig.blend_from(ground_pose, 1.0 - air)
		if _bump:
			_bump.reach_me(_rig)
		acts.pose(delta)
		_idle_t = _idle_t + delta if _speed < 0.1 and air <= 0.0 else 0.0         # nach dem Anhalten immer mit ruhigem Stehen beginnen
		_step_look(delta)
		return
	var pelvis := _rig.rest_global("pelvis").origin
	pelvis.y -= 0.025 + walk * lerpf(0.03, 0.07, run) * absf(cos(_phase)) + 0.03 * run
	pelvis.x += sin(_t * 0.7) * 0.01 * (1.0 - walk)
	_rig.set_pelvis(pelvis, Basis(Vector3.RIGHT, 0.04 * walk + 0.14 * run))
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		var ph := _phase + (0.0 if side == "l" else PI)
		var foot := _rig.rest_global("foot_" + side).origin
		var ankle := foot.y
		foot.z -= walk * stride * cos(ph)
		foot.y += walk * lerpf(0.09, 0.24, run) * maxf(0.0, sin(ph))
		var down := sin(ph) <= 0.0 and air < 0.01
		if down and not _foot_down[side] and walk > 0.3:
			_add_print(_fig.global_transform * Vector3(foot.x, 0.0, foot.z + 0.05), side == "l")
		_foot_down[side] = down
		foot = foot.lerp(Vector3(foot.x, ankle + (0.22 if side == "l" else 0.1), (0.12 if side == "l" else -0.1)), air)
		_rig.leg(side, foot, foot + Vector3(0.0, 0.5, 1.0))
		var sh := _rig.global_pose("upperarm_" + side).origin
		var swing := walk * lerpf(0.16, 0.3, run) * cos(ph)
		var hand := sh + Vector3(sx * lerpf(0.1, 0.04, run), lerpf(-0.52, -0.3, run), 0.06 + 0.16 * run + swing)
		_rig.arm(side, hand, sh + Vector3(sx * 0.2, -0.25, -0.5))
	acts.pose(delta)
	_step_look(delta)


func _step_look(delta: float) -> void:
	if _look.has_cloth():
		var axes := RiderLook.body_axes(_rig.skeleton)
		_look.update_cloth(ClothSim.air() - _body.velocity, Vector3.ZERO, axes[0], axes[1], delta)


# ---------------------------------------------------------------- Springen: Haltung

## Fünf Haltungen: 0 in den Knien, 1 Abdruck, 2 höchster Punkt, 3 kurz vor dem Boden, 4 gelandet; dazwischen wird überblendet. Je Zeile
##  Becken tiefer/vor/geneigt, Rücken geneigt | linker Fuß höher, vor, Spitze nach unten | rechter Fuß | linke Hand zur Schulter: außen, hoch, vor | rechte Hand
## (m bzw. rad). Stand = beide Beine, Rennen = Satz mit dem linken Bein vorn (rechts gespiegelt, _lead); _leap mischt beide.
const JUMP_STAND := [
	[-0.23, -0.09, 0.32, 0.34,   0.00, 0.00, 0.00,   0.00, 0.02, 0.00,   0.15, -0.38, -0.30,   0.15, -0.38, -0.30],
	[0.03, 0.03, 0.00, -0.08,    0.05, -0.05, 0.75,  0.05, -0.03, 0.75,  0.16, 0.02, 0.44,   0.16, 0.00, 0.44],
	[0.00, 0.00, 0.10, 0.14,     0.27, 0.07, 0.35,   0.17, -0.10, 0.55,  0.34, -0.10, 0.32,  0.36, -0.14, 0.28],
	[0.00, 0.00, 0.06, 0.10,     0.04, 0.09, 0.12,   0.02, 0.02, 0.25,   0.38, -0.20, 0.20,  0.40, -0.22, 0.16],
	[-0.25, -0.08, 0.28, 0.30,   0.00, 0.05, 0.00,   0.00, 0.00, 0.00,   0.24, -0.36, 0.26,  0.24, -0.38, 0.22]]
const JUMP_RUN := [
	[-0.09, 0.02, 0.12, 0.12,    0.16, 0.10, 0.10,   0.00, -0.04, 0.10,  0.06, -0.38, -0.22,  0.06, -0.30, 0.24],
	[0.02, 0.04, 0.06, 0.04,     0.36, 0.30, 0.10,   0.12, -0.38, 0.90,  0.10, -0.30, -0.30,  0.08, -0.14, 0.38],
	[0.00, 0.00, 0.08, 0.08,     0.27, 0.42, 0.00,   0.32, -0.42, 1.00,  0.26, -0.24, -0.26,  0.20, -0.08, 0.40],
	[0.00, 0.00, 0.06, 0.06,     0.05, 0.34, -0.22,  0.34, -0.28, 0.75,  0.24, -0.34, -0.10,  0.22, -0.26, 0.26],
	[-0.12, 0.02, 0.14, 0.14,    0.00, 0.16, 0.00,   0.22, -0.26, 0.55,  0.12, -0.40, 0.06,  0.12, -0.38, 0.08]]


## Wo im Sprung man gerade ist (_key) und wie stark die Haltung wirkt (_jw).
func _step_jump(delta: float) -> void:
	_land_t += delta
	if _prep >= 0.0:
		_key = 0.0 if _jw < 0.05 else lerpf(_key, 0.0, 1.0 - exp(-30.0 * delta))
		_jw = move_toward(_jw, 1.0, delta / lerpf(PREP.x, PREP.y, _leap))
	elif _jumped or _air > 0.14:
		if not _jumped and _jw < 0.05:       # über eine Kante gelaufen
			_leap = 0.35 * clampf(_speed / WALK, 0.0, 1.0)
			_key = 2.0
		var want := 2.0 - clampf(_vy / JUMP, 0.0, 1.0)
		if _vy <= 0.0:                       # Beine strecken sich zum Boden, sobald er nahe ist
			want = 3.0 - clampf(_ground_time() / 0.28, 0.0, 1.0)
		_key = lerpf(_key, want, 1.0 - exp(-(26.0 if _key < 1.0 else 16.0) * delta))
		_jw = move_toward(_jw, 1.0, delta * (7.0 if not _jumped else 20.0))
	elif _jw > 0.0:
		var len := lerpf(0.42, 0.20, _leap) * lerpf(0.75, 1.0, _land_k)
		_key = lerpf(_key, 4.0, 1.0 - exp(-32.0 * delta))
		var k := lerpf(_land_k, 1.0, 1.0 - smoothstep(0.0, 0.08, _land_t))      # sanfte Landung geht kaum in die Knie
		_jw = minf(_jw, k * (1.0 - smoothstep(0.07, len, _land_t)))
		if _land_t > len:
			_jw = 0.0


## s bis zum Boden beim jetzigen Fallen (höchstens 1).
func _ground_time() -> float:
	var from := _body.global_position + Vector3.UP * 0.2
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 2.6, LAYER))
	if hit.is_empty():
		return 1.0
	var h := maxf(from.y - 0.2 - (hit["position"] as Vector3).y, 0.0)
	var v := maxf(-_vy, 0.0)
	return (-v + sqrt(v * v + 2.0 * FALL * h)) / FALL


func _pose_jump() -> void:
	var i := clampi(int(_key), 0, 3)
	var u := smoothstep(0.0, 1.0, _key - i)
	var p := PackedFloat32Array()
	for n in 16:
		p.append(lerpf(lerpf(JUMP_STAND[i][n], JUMP_STAND[i + 1][n], u), lerpf(JUMP_RUN[i][n], JUMP_RUN[i + 1][n], u), _leap))
	_rig.set_pelvis(_rig.rest_global("pelvis").origin + Vector3(0.0, p[0] - 0.02, p[1]), Basis(Vector3.RIGHT, p[2]))
	var turn := 0.16 * _leap * (1.0 if _lead == "l" else -1.0)          # Schulter gegen das vordere Bein
	_rig.bend_spine(Quaternion(Vector3.UP, turn) * Quaternion(Vector3.RIGHT, p[3]))
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		var o := 0 if side == _lead else 3
		var foot := _rig.rest_global("foot_" + side).origin
		foot = Vector3(foot.x * 0.85, foot.y + p[4 + o], foot.z + p[5 + o])
		_rig.leg(side, foot, foot + Vector3(sx * 0.14, 0.5, 1.0))
		_rig.set_end_basis("foot_" + side, Basis(Vector3.UP, sx * 0.10) * Basis(Vector3.RIGHT, p[6 + o]) * _rig.rest_global("foot_" + side).basis)
		var sh := _rig.global_pose("upperarm_" + side).origin
		_rig.arm(side, sh + Vector3(sx * p[10 + o], p[11 + o], p[12 + o]), sh + Vector3(sx * 0.45, -0.35, -0.45))
		StandPose.soft_hand(_rig, side)
	var head := _rig.global_pose("head").origin
	_rig.look_at(head + Vector3(0.0, -0.12, 1.0), 0.9)
