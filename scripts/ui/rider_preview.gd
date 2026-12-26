class_name RiderPreview
extends SubViewportContainer
## Vorschau des eigenen Fahrers in den Einstellungen (Reiter „Fahrer“): eigene kleine 3D-Welt, Figur steht in den
## Bindungen auf dem gewählten Brett, mit Helm, Weste, Hose und Oberteil wie eingestellt (RiderLook).
## Dreht sich von selbst; drehen per Maus ziehen, rechtem Stick (Gamepad) oder Q / E, Mausrad = Zoom.
## Fahrtwind von vorne, damit man das Flattern der Kleidung sieht.

const AUTO_SPEED := 0.45         # rad/s
const AUTO_PAUSE := 2.5          # s nach dem Drehen von Hand, bis es wieder selbst dreht
const TURN_SPEED := 2.4          # rad/s mit Stick / Tasten
const WIND := Vector3(-7.0, 0.0, 0.0)   # Fahrer fährt nach +X (Brust zur Kamera in der Startansicht)
const MODEL := "res://assets/characters/rider.glb"

const DIST_MIN := 0.6            # ganz nah: Kopf füllt das Bild
const DIST_MAX := 5.0
const AIM_BODY := 0.85           # Blickpunkt weit weg: Körpermitte …
const AIM_HEAD := 1.68           # … beim Heranzoomen zum Kopf (Höhe über dem Brett)

var settings: GameSettings
var _vp: SubViewport
var _cam: Camera3D
var _human: Node3D
var _rig: HumanRig
var _board: Wakeboard
var _board_id := -1
var _boots_id := -1
var _helmet: Helmet
var _helmet_att: BoneAttachment3D
var _helmet_id := -1
var _look := RiderLook.new()
var _yaw := 0.5
var _pitch := 0.12
var _dist := 3.7
var _dragging := false
var _idle := AUTO_PAUSE
var _time := 0.0


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	add_child(_vp)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.68, 0.8)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45.0), deg_to_rad(30.0), 0.0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 12.0
	_vp.add_child(sun)
	var fill := DirectionalLight3D.new()          # schwaches Gegenlicht: sonst ist der Rücken eine Fläche ohne Falten
	fill.rotation = Vector3(deg_to_rad(-25.0), deg_to_rad(200.0), 0.0)
	fill.light_energy = 0.45
	fill.light_specular = 0.3
	_vp.add_child(fill)
	# Wasserfläche (Scheibe), damit das Brett nicht in der Luft hängt
	var water := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 2.2
	disc.bottom_radius = 2.2
	disc.height = 0.02
	water.mesh = disc
	water.position.y = -0.03
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.12, 0.38, 0.5)
	wm.roughness = 0.15
	wm.metallic_specular = 0.7
	water.material_override = wm
	_vp.add_child(water)

	if ResourceLoader.exists(MODEL):
		_human = (load(MODEL) as PackedScene).instantiate()
		_vp.add_child(_human)
		var skel := HumanRig.find_skeleton(_human)
		if skel:
			_rig = HumanRig.new(skel)
	_cam = Camera3D.new()
	_cam.fov = 35.0
	_vp.add_child(_cam)
	_cam.current = true
	_update_cam()
	refresh()


## Aussehen nach den Einstellungen (Brett, Helm, Weste, Hose, Oberteil).
func refresh() -> void:
	if _rig == null or settings == null:
		return
	var board := int(settings.get_v("board"))
	var boots := clampi(int(settings.get_v("boots")), 0, Wakeboard.BOOTS.size() - 1)
	if board != _board_id or boots != _boots_id:
		_board_id = board
		_boots_id = boots
		if _board:
			_board.queue_free()
		_board = BoardLibrary.make(board, boots)
		_board.transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3.ZERO)   # linker Fuß vorne
		_vp.add_child(_board)
	var helmet := int(settings.get_v("helmet"))
	if helmet != _helmet_id:
		_helmet_id = helmet
		if _helmet_att == null:
			_helmet_att = BoneAttachment3D.new()
			_helmet_att.bone_name = "head"
			_rig.skeleton.add_child(_helmet_att)
		if _helmet:
			_helmet.queue_free()
		_helmet = Helmet.new(helmet)
		_helmet.transform = Transform3D(_rig.rest_global("head").basis.orthonormalized().inverse(), Vector3.ZERO)
		_helmet_att.add_child(_helmet)
	_look.vest = clampi(int(settings.get_v("vest")), 0, RiderLook.VEST_DESIGNS.size() - 1)
	_look.pants = clampi(int(settings.get_v("pants")), 0, GameSettings.PANTS - 1)
	_look.top = clampi(int(settings.get_v("top")), 0, GameSettings.TOPS - 1)
	_look.hide_feet = true
	_look.sim_rig = _rig
	_look.dress(_human)
	_pose()


## Steht gerade in den Bindungen (Beine fast gestreckt, nicht in den Knien), Schultern und Arme wie beim Stehen am Strand (StandPose), mit Leerlauf.
func _pose() -> void:
	var skel := _rig.skeleton
	_rig.begin()
	var to_skel := skel.global_transform.affine_inverse()
	StandPose.apply(_rig, _time, 0.3)
	var pelvis := _rig.global_pose("pelvis")
	var bx := _board.transform
	# Becken so hoch, dass die Beine zu den Bindungen (breiter als in der Ruhelage) gerade noch gestreckt reichen
	var drop := 0.0
	for side: String in ["l", "r"]:
		var hip := _rig.global_pose("thigh_" + side).origin
		var ankle := to_skel * (bx * Wakeboard.ankle_local(side == "l"))
		var calf := _rig.rest_global("calf_" + side).origin
		var reach := 0.985 * (calf.distance_to(_rig.rest_global("thigh_" + side).origin) + calf.distance_to(_rig.rest_global("foot_" + side).origin))
		var away := Vector2(hip.x - ankle.x, hip.z - ankle.z).length()
		if reach > away:
			drop = maxf(drop, hip.y - ankle.y - sqrt(reach * reach - away * away))
	_rig.set_global("pelvis", Transform3D(pelvis.basis, pelvis.origin - Vector3(0.0, drop, 0.0)))
	for side: String in ["l", "r"]:
		var front := side == "l"
		var s := 1.0 if front else -1.0
		var ankle := bx * Wakeboard.ankle_local(front)
		var hip := skel.global_transform * _rig.global_pose("thigh_" + side).origin
		_rig.leg(side, to_skel * ankle, to_skel * (hip + Vector3(0.15 * s, -0.3, 0.8)))
		var foot := "foot_" + side
		_rig.set_end_basis(foot, Basis(Vector3.UP, Wakeboard.foot_yaw(front)) * _rig.rest_global(foot).basis)
	if _board:
		var xf := skel.global_transform
		var shin := func(side: String) -> Vector3:
			return xf * _rig.global_pose("calf_" + side).origin - xf * _rig.global_pose("foot_" + side).origin
		_board.flex(shin.call("l"), shin.call("r"))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			_idle = 0.0
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist = maxf(_dist / 1.1, DIST_MIN)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist = minf(_dist * 1.1, DIST_MAX)
		_update_cam()
		accept_event()
	elif event is InputEventMagnifyGesture:      # Trackpad: zwei Finger
		_dist = clampf(_dist / (event as InputEventMagnifyGesture).factor, DIST_MIN, DIST_MAX)
		_update_cam()
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_yaw -= mm.relative.x * 0.01
		_pitch = clampf(_pitch + mm.relative.y * 0.006, -0.2, 1.0)
		_update_cam()
		accept_event()
	elif event is InputEventScreenDrag:        # Handy: mit dem Finger drehen
		_yaw -= (event as InputEventScreenDrag).relative.x * 0.01
		_idle = 0.0
		_update_cam()
		accept_event()


func _process(delta: float) -> void:
	if _vp == null or not is_visible_in_tree():
		return
	var turn := 0.0
	for pad in Input.get_connected_joypads():
		var ax := Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X)
		if absf(ax) > 0.2:
			turn += ax
	if Input.is_physical_key_pressed(KEY_Q):
		turn -= 1.0
	if Input.is_physical_key_pressed(KEY_E):
		turn += 1.0
	if turn != 0.0:
		_yaw -= clampf(turn, -1.0, 1.0) * TURN_SPEED * delta
		_idle = 0.0
	elif not _dragging:
		_idle += delta
		if _idle >= AUTO_PAUSE:
			_yaw += AUTO_SPEED * delta
	_update_cam()
	if _rig and _board:
		_time += delta
		_pose()
	if _rig and _look.has_cloth():
		var axes := RiderLook.body_axes(_rig.skeleton)
		_look.update_cloth(WIND, Vector3.ZERO, axes[0], axes[1], delta)


func _update_cam() -> void:
	if _cam == null:
		return
	# je näher, desto höher der Blickpunkt: ganz nah sieht man den Kopf (sonst blieb man an der Hüfte hängen)
	var target := Vector3(0.0, lerpf(AIM_BODY, AIM_HEAD, smoothstep(2.6, DIST_MIN + 0.2, _dist)), 0.0)
	var off := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch)) * _dist
	_cam.look_at_from_position(target + off, target, Vector3.UP)
