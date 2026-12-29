class_name Person
extends Node3D
## Lebende Nebenfigur (MakeHuman-Modell), Pose jedes Bild per IK aus dem HumanRig.
## Der Knoten steht auf dem Boden, das Modell schaut nach lokal +Z.
## Arten (kind):
##  * "operator"  – Steuermann mit Fernsteuerung (quer, beide Hände an den Enden); läuft
##                   zwischen Wegpunkten (Hütte, Treppe, Steg) hin und her, steht dazwischen,
##                   hat aber immer ein Auge auf den Fahrer (Kopf und Oberkörper drehen mit)
##  * "wait_stand" – wartender Fahrer mit Helm, hält sein Brett aufrecht neben sich; jubelt bei großen Tricks (on_trick).
##                   Mit outfit und rider.glb angezogen wie der Fahrer (RiderLook: top, pants, vest)
##  * "wait_sit"   – wartender Fahrer mit Helm, sitzt an der Stegkante, Brett auf dem Schoß; feet_wet: strampelt sanft im Wasser
##  * "bench"      – Gast auf der Bank (Knoten = Boden unter dem Becken, seat = Sitzhöhe): schaut zu, stützt sich auf, redet, jubelt
##  * "sup"        – Stand-up-Paddler auf einem Board, paddelt (Zieh-Zyklus, Seitenwechsel)
##  * "boat_driver" – sitzt hinten im Boot, eine Hand an der Pinne (hold), die andere auf dem Knie
##  * "filmer"     – steht im Boot, dreht sich zum Fahrer (watch), Kamera mit beiden Händen vor dem Gesicht
##  * "pilot"      – FPV-Drohnenpilot: steht, FPV-Brille auf, Funke mit beiden Händen vor dem Bauch
##  * "float"      – Badegast liegt auf dem Rücken (Luftmatratze), Hände hinter dem Kopf; Kopf Richtung lokal -Z
##  * "towel"      – wie float, aber auf dem Handtuch an Land, Arme neben dem Körper
##  * "ring"       – sitzt im Schwimmring, Beine vorne über dem Ring, Arme auf dem Ring
##  Badegäste (float, towel, ring) werden nur einmal posiert, danach rechnet die Figur nichts mehr (billig).

const BEARD_SHADER := preload("res://shaders/beard.gdshader")
const WALK_SPEED := 0.9
const STRIDE := 0.32                 # halbe Schrittlänge

var kind := "operator"
var watch: Node3D                    # wen die Figur im Blick hat (der Fahrer)
var path: Array[Vector3] = []        # operator: Wegpunkte (Welt), als Kette begehbar
var board_design := 1
var helmet_design := 1
var outfit := {}                     # wait_stand: Kleidung aus dem Baukasten (RiderLook)
var shirt_color := Color.TRANSPARENT # Leute (build_leute.py): Farben, durchsichtig = zufällig
var shorts_color := Color.TRANSPARENT
var seat := 0.12                     # wait_sit, bench: Höhe des Beckens über dem Knoten
var feet_wet := false                # wait_sit: Füße im Wasser
var talk_side := 0.0                 # bench: Nachbar links (+1) oder rechts (-1), 0 = keiner
var hold: Node3D                     # boat_driver: Griff der Pinne
var watch_offset := Vector3(0, 1.0, 0)   # Blickziel relativ zu watch

var _rig: HumanRig
var _fig: Node3D
var _t := 0.0
var _phase := 0.0
var _seed := 0.0

# wait_stand
const CHEER_TIME := 2.4              # s, bei großen Tricks (Sfx.CHEER_BIG) länger
const POSE_RANGE := 90.0             # m: weiter weg oder außerhalb des Bildes bleibt die Haltung stehen (kostet beim Fahren nichts)
const POSE_NEAR := 35.0              # m: bis hier jedes Bild, dahinter nur alle POSE_SLOW s
const POSE_SLOW := 0.06
var _pose_wait := 0.0
var _board: Node3D
var _tip := Vector3.ZERO             # wait_stand: oberes Brettende
var _look: RiderLook
var _cheer := 0.0                    # Restzeit des Jubels
var _cheer_len := 1.0

# operator
var _remote: Node3D
var _at := 0                         # aktueller Wegpunkt
var _goal := 0                       # Ziel-Wegpunkt
var _wait := 2.0
var _walking := false
var _cycle := 0.0                    # Stelle im Geh-Clip
var _way := 0.0                      # Weg seit der letzten Pose
var _stroll := 0.0                   # 0 steht .. 1 geht

## Leute für Bank, Stege, SUP …: reihum aus einem gemischten Stapel, so ist nie zweimal dieselbe Person nebeneinander da.
const LEUTE := ["guest_f", "guest_m", "guest_f2", "guest_m2", "guest_f3", "guest_m3"]
const SHIRTS := [Color(0.86, 0.85, 0.82), Color(0.10, 0.11, 0.13), Color(0.55, 0.16, 0.13), Color(0.16, 0.30, 0.45), Color(0.80, 0.60, 0.22),
	Color(0.25, 0.38, 0.28), Color(0.50, 0.62, 0.68), Color(0.72, 0.42, 0.36)]
const SHORTS := [Color(0.10, 0.11, 0.14), Color(0.33, 0.30, 0.24), Color(0.13, 0.20, 0.32), Color(0.42, 0.42, 0.42), Color(0.46, 0.38, 0.28)]
static var _decks := {}


## Nächste Person; only = "f" / "m" nur Frauen bzw. Männer.
static func next_model(only := "") -> String:
	var all := LEUTE.filter(func(n: String) -> bool: return only == "" or n.begins_with("guest_" + only))
	return "res://assets/characters/%s.glb" % _draw("leute", all)


## Zieht aus dem Stapel key die nächste Karte, die in allowed ist; leer = neu mischen.
static func _draw(key: String, allowed: Array) -> Variant:
	var deck: Array = _decks.get(key, [])
	for i in deck.size():
		if deck[i] in allowed:
			return deck.pop_at(i)
	deck.append_array(allowed.duplicate())
	deck.shuffle()
	_decks[key] = deck
	return deck.pop_back()

# sup
var _paddle: MeshInstance3D
var _paddle_side := 1.0


func setup(model: String) -> bool:
	if not ResourceLoader.exists(model):
		return false
	_fig = (load(model) as PackedScene).instantiate()
	add_child(_fig)
	var skel := HumanRig.find_skeleton(_fig)
	if skel == null:
		return false
	_rig = HumanRig.new(skel)
	_seed = randf() * 100.0
	_look = RiderLook.new()
	_look.vest_color = shirt_color if shirt_color.a > 0.0 else _draw("shirts", SHIRTS)
	_look.shorts_color = shorts_color if shorts_color.a > 0.0 else _draw("shorts", SHORTS)
	_look.top = outfit.get("top", 0)
	_look.pants = outfit.get("pants", 0)
	_look.vest = outfit.get("vest", 0)
	var shoes := kind in ["operator", "pilot"]
	_look.hide_feet = shoes
	_look.dress(_fig)
	if shoes:
		_fig.position.y = Shoes.wear(_fig, skel, model.get_file().get_basename(), "sneaker", Color(0.15, 0.17, 0.20), Color(0.82, 0.82, 0.80))
	_dress_beard()
	match kind:
		"operator":
			_build_remote()
			if not path.is_empty():
				global_position = path[0]
				_wait = randf_range(2.0, 6.0)
		"wait_stand":
			_attach_helmet()
			var b := BoardLibrary.make(board_design)
			# hochkant neben der rechten Hand (rechts = lokal -X), Bindungen nach vorne
			b.transform = Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, -PI * 0.5),
				Vector3(-0.44, Wakeboard.LENGTH * 0.5 + 0.01, 0.1))
			add_child(b)
			_tip = _top_of(b)
		"wait_sit":
			_attach_helmet()
			var b := BoardLibrary.make(board_design)
			b.transform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.0, seat + 0.085, 0.10))
			add_child(b)
			_board = b
			if feet_wet:
				_build_drops()
		"sup":
			_build_sup()
		"filmer":
			_build_camera()
		"pilot":
			_build_radio()
			_attach_goggles()
		"float", "towel":
			_fig.rotation.x = -PI * 0.5          # liegt auf dem Rücken: Kopf nach -Z, Gesicht nach oben
			_fig.position.y = 0.11
	return true


func _process(delta: float) -> void:
	if _rig == null:
		return
	_t += delta
	_cheer = maxf(_cheer - delta, 0.0)
	match kind:
		"operator":
			if FistBump.held(self):              # reicht dem Spieler die Faust: stehen bleiben, hindrehen
				_face(_watch_dir(), delta * 5.0)
			else:
				_move_operator(delta)
		"sup":
			_phase += delta * 1.6
		"filmer", "pilot":
			_face(_watch_dir(), delta * 2.5)
	if not _seen(delta):
		return
	_rig.begin()
	match kind:
		"operator":
			_pose_operator()
		"wait_stand":
			_pose_stand()
		"wait_sit":
			_pose_sit()
		"bench":
			_pose_bench()
		"sup":
			_pose_sup()
		"boat_driver":
			_pose_helm()
		"filmer":
			_pose_filmer()
		"pilot":
			_pose_legs(0.0, 0.02)
			_hold_remote()
		"float", "towel", "ring":
			_pose_bather()
			set_process(false)               # Haltung bleibt stehen, nur der Knoten bewegt sich noch
			return
	if kind in ["wait_sit", "bench", "operator"]:
		_look_around()
	elif watch and kind != "sup":
		_rig.look_at(_rig.to_skel(watch.global_position + watch_offset), 1.2)
	elif kind == "sup":
		_rig.look_at(_rig.to_skel(global_transform * Vector3(0, 1.4, 10)), 0.5)
	FistBump.reach(self, _rig)
	if _cheer_len > 1.0 and _cheer <= 0.0:
		_cheer_len = 1.0
	var axes := RiderLook.body_axes(_rig.skeleton)
	_look.update_cloth(ClothSim.air(), Vector3.ZERO, axes[0], axes[1], delta)


## Lohnt sich eine neue Haltung? Nicht außerhalb des Bildes oder weit weg, in der Ferne seltener.
func _seen(delta: float) -> bool:
	if _t < 0.5:
		return true
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return true
	var d := cam.global_position.distance_to(global_position)
	if d > POSE_RANGE or (d > 6.0 and not cam.is_position_in_frustum(global_position + Vector3(0.0, 1.0, 0.0))):
		return false
	_pose_wait -= delta
	if d > POSE_NEAR and _pose_wait > 0.0:
		return false
	_pose_wait = POSE_SLOW
	return true


func _local(p: Vector3) -> Vector3:
	return _rig.to_skel(global_transform * p)


## Oberster Punkt des Bretts (Mitte der Spitze) im Raum der Figur.
func _top_of(b: Node3D) -> Vector3:
	var top := -INF
	var sum := Vector3.ZERO
	var n := 0
	var pts: Array[Vector3] = []
	for mi: MeshInstance3D in b.find_children("*", "MeshInstance3D", true, false):
		var xf := b.global_transform.affine_inverse() * mi.global_transform
		for si in mi.mesh.get_surface_count():
			for v: Vector3 in mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]:
				var q := b.transform * (xf * v)
				top = maxf(top, q.y)
				pts.append(q)
	for q in pts:
		if q.y > top - 0.004:
			sum += q
			n += 1
	return Vector3((sum / maxi(n, 1)).x, top, (sum / maxi(n, 1)).z)


## Bart (build_leute.py) bekommt seinen Shader: Strähnen, Wind.
func _dress_beard() -> void:
	for mi: MeshInstance3D in _fig.find_children("leute_bart*", "MeshInstance3D", true, false):
		var old := mi.mesh.surface_get_material(0) as BaseMaterial3D
		var m := ShaderMaterial.new()
		m.shader = BEARD_SHADER
		if old:
			m.set_shader_parameter("haar", old.albedo_texture)
		mi.set_surface_override_material(0, m)


## Blick: meist zum Fahrer, dazwischen umher; look_down = 0..1 auf die Hände.
var _look_down := 0.0

func _look_around() -> void:
	var head := _rig.global_pose("head").origin
	var n := _t / 5.0 + _seed
	var i := int(floorf(n))
	var dirs: Array[Vector3] = []
	for k in 2:
		var h := StandPose._rnd(i - 1 + k, _seed)
		var d := Vector3(sin((h - 0.5) * 1.8), -0.05, cos((h - 0.5) * 1.8))
		if watch and StandPose._rnd(i - 1 + k, _seed + 5.0) < 0.7:
			d = (_rig.to_skel(watch.global_position + watch_offset) - head).normalized()
		elif talk_side != 0.0:
			d = Vector3(talk_side, 0.0, 0.45).normalized()
		dirs.append(d)
	var dir := dirs[0].slerp(dirs[1], smoothstep(0.0, 0.14, n - i)) if dirs[0].dot(dirs[1]) > -0.95 else dirs[1]
	dir = dir.lerp(Vector3(0.0, -0.75, 0.65), _look_down)
	_rig.look_at(head + dir * 3.0, 1.2)


# ---------------------------------------------------------------- Steuermann

func _build_remote() -> void:
	_remote = Node3D.new()
	_remote.position = Vector3(0.0, 1.08, 0.3)
	add_child(_remote)
	Util.box(_remote, Vector3(0.3, 0.07, 0.1), Vector3.ZERO, Util.mat(Color(1.0, 0.82, 0.05), 0.5))
	Util.box(_remote, Vector3(0.05, 0.03, 0.05), Vector3(0, 0.05, 0), Util.mat(Color(0.85, 0.1, 0.1)))
	var black := Util.mat(Color(0.08, 0.08, 0.09), 0.6)
	Util.box(_remote, Vector3(0.03, 0.02, 0.03), Vector3(-0.07, 0.045, 0), black)
	Util.box(_remote, Vector3(0.03, 0.02, 0.03), Vector3(0.07, 0.045, 0), black)


func _mesh(parent: Node3D, m: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _move_operator(delta: float) -> void:
	if path.size() < 2:
		return
	if not _walking:
		_wait -= delta
		_face(_watch_dir(), delta * 2.0)
		if _wait <= 0.0:
			_goal = randi() % path.size()
			_walking = _goal != _at
			_wait = randf_range(3.0, 9.0)
		return
	var next := _at + signi(_goal - _at)
	var to := path[next] - global_position
	var step := WALK_SPEED * delta
	if to.length() <= step:
		global_position = path[next]
		_at = next
		if _at == _goal:
			_walking = false
		return
	global_position += to.normalized() * step
	_face(Vector3(to.x, 0.0, to.z), delta * 6.0)
	_way += step


func _watch_dir() -> Vector3:
	if FistBump.held(self):
		var y := FistBump.yaw_to_me(self)
		return Vector3(sin(y), 0.0, cos(y))
	if watch == null:
		return global_basis.z
	var d := watch.global_position - global_position
	return Vector3(d.x, 0.0, d.z)


## Körper (lokal +Z) langsam in Richtung dir drehen.
func _face(dir: Vector3, rate: float) -> void:
	if dir.length() < 0.01:
		return
	if get_parent() is Node3D:           # z. B. im Boot: Richtung im Raum des Elternknotens
		dir = (get_parent() as Node3D).global_basis.inverse() * dir
	var want := atan2(dir.x, dir.z)
	rotation.y = lerp_angle(rotation.y, want, clampf(rate, 0.0, 1.0))


func _pose_operator() -> void:
	StandPose.apply(_rig, _t, _seed, false)
	_stroll = move_toward(_stroll, 1.0 if _walking and not FistBump.held(self) else 0.0, 0.05)
	if _stroll > 0.0:
		var k := _rig.rest_global("pelvis").origin.y
		_cycle = BeachWalk.gait_pose(_rig, _cycle, _way / k, 0.0, _stroll, k)
	_way = 0.0
	# Oberkörper zum Fahrer drehen (beim Gehen behält er ihn so im Blick)
	var d := _watch_dir()
	if d.length() > 0.1:
		var local_d := global_basis.inverse() * d
		_rig.bend_spine(Quaternion(Vector3.UP, clampf(atan2(local_d.x, local_d.z), -0.9, 0.9) * 0.5))
	_remote.position = Vector3(0.0, 1.06 + 0.008 * sin(_t * 1.55), 0.31)
	_hold_remote()
	# ab und zu streicht er sich mit links durch den Bart, bei großen Tricks reißt er die Faust hoch
	var part := fposmod(_t + _seed, 17.0)
	var w := smoothstep(0.0, 0.9, part) * (1.0 - smoothstep(4.2, 5.2, part))
	if w > 0.0 and _cheer <= 0.0:
		var from := _rig.snapshot()
		var head := _rig.global_pose("head")
		var chest := head.basis * _rig.rest_global("head").basis.inverse()
		var down := 0.5 - 0.5 * cos(part * 3.0)
		_rig.arm("l", head.origin + chest * Vector3(0.075, -0.15 - 0.10 * down, 0.17), _local(Vector3(0.6, 0.8, 0.1)))
		_rig.lay_hand("l", chest * Vector3(-0.75, 0.55, 0.1), chest * Vector3(-0.3, 0.0, -1.0), 0.35)
		_rig.blend_from(from, 1.0 - w)
	_fist_up()


func _hold_remote() -> void:
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0          # links = lokal +X
		var grip_at := _remote.position + Vector3(sx * 0.12, 0.0, 0.0)
		var pole := Vector3(sx * 0.6, 0.9, -0.2)
		_rig.grip(side, _rig.to_skel(global_transform * grip_at),
			_rig.skeleton.global_transform.basis.inverse() * (global_basis * Vector3(-sx, 0, 0)),
			_rig.to_skel(global_transform * pole))


## Beine: stehen (walk = 0) oder gehen (walk = 1, Schrittzyklus aus _phase).
func _pose_legs(walk: float, dip: float) -> void:
	var pelvis := _rig.rest_global("pelvis").origin
	pelvis.y -= dip + walk * 0.03 * absf(cos(_phase))
	var sway := sin(_t * 0.7 + _seed) * 0.01 * (1.0 - walk)
	pelvis.x += sway
	_rig.set_pelvis(pelvis, Basis.IDENTITY)
	for side: String in ["l", "r"]:
		var foot := _rig.rest_global("foot_" + side).origin
		var ph := _phase + (0.0 if side == "l" else PI)
		foot.z += walk * -STRIDE * cos(ph)
		foot.y += walk * 0.09 * maxf(0.0, sin(ph))
		_rig.leg(side, foot, foot + Vector3(0.0, 0.5, 1.0))


# ---------------------------------------------------------------- Wartende Fahrer

func _pose_stand() -> void:
	StandPose.apply(_rig, _t, _seed)
	# Oberkörper etwas zum Spieler drehen
	var d := _watch_dir()
	if d.length() > 1.0:
		var local_d := global_basis.inverse() * d
		_rig.bend_spine(Quaternion(Vector3.UP, clampf(atan2(local_d.x, local_d.z), -0.8, 0.8) * 0.45))
	# rechte Hand greift über das Brett-Ende, links frei: beim Jubeln Faust hoch
	_rig.grip("r", _local(_tip + Vector3(0.0, -0.008, 0.0)), Vector3(0.0, 0.0, 1.0), _local(Vector3(-0.75, 0.9, -0.5)))
	_fist_up()


## Linke Faust hoch, solange gejubelt wird.
func _fist_up() -> void:
	if _cheer <= 0.0:
		return
	var from := _rig.snapshot()
	var sh := _rig.global_pose("upperarm_l").origin
	var pump := 0.07 * sin(_t * 11.0)
	_rig.fist("l", sh + Vector3(0.1, 0.44 + pump, 0.12), Vector3(0.0, 1.0, 0.1), Vector3(-0.6, 0.0, 0.8), sh + Vector3(0.7, 0.1, -0.1))
	_rig.blend_from(from, 1.0 - _cheer_w())


func _cheer_w() -> float:
	return smoothstep(0.0, 0.35, _cheer_len - _cheer) * smoothstep(0.0, 0.5, _cheer) if _cheer > 0.0 else 0.0


## Jubeln (Signal Rider.trick_landed): erst ab Sfx.CHEER_MIN Punkten.
func on_trick(_name: String, points: int) -> void:
	if points >= Sfx.CHEER_MIN and _cheer <= 0.0:
		await get_tree().create_timer(randf_range(0.0, 0.45)).timeout       # nicht alle im selben Moment
		_cheer_len = CHEER_TIME * (1.6 if points >= Sfx.CHEER_BIG else 1.0)
		_cheer = _cheer_len


## Sitzhaltungen: Rücken vor (rad), Drehung, je Hand [Ort, Fingerrichtung, Handfläche] für links (rechts gespiegelt, außer es steht da),
## dazwischen wird weich überblendet. y zählt ab dem Becken (seat), z nach vorne.
const SIT_TIME := 8.0
const DOWN := Vector3(0, -1, 0)
const ON_THIGH := [Vector3(0.12, 0.105, 0.25), Vector3(-0.2, -0.25, 1.0), DOWN]
const ELBOWS_ON := [Vector3(0.045, 0.07, 0.47), Vector3(-0.55, -0.5, 0.7), Vector3(-0.6, -0.2, -0.6)]
const BEHIND := [Vector3(0.27, -0.075, -0.17), Vector3(0.6, -0.25, -0.5), DOWN]
const TALKING := [Vector3(0.24, 0.26, 0.30), Vector3(0.1, 0.35, 1.0), Vector3(-0.5, 0.8, 0.0)]
const ON_BOARD := [Vector3(0.47, 0.155, 0.10), Vector3(0.55, -0.1, 0.8), DOWN]
const ON_BOOT := [Vector3(0.235, 0.335, 0.06), Vector3(-0.1, -0.35, 1.0), DOWN]
const STRAP_L := [Vector3(0.37, 0.26, 0.10), Vector3(-0.6, -0.3, 0.6), Vector3(-0.8, -0.4, -0.2)]
const STRAP_R := [Vector3(-0.12, 0.26, 0.12), Vector3(0.75, -0.25, 0.5), Vector3(0.7, -0.5, -0.3)]
## [vor, drehen, links, rechts, Kopf nach unten]
const BENCH_ACTS := [[0.10, 0.0, ON_THIGH, ON_THIGH, 0.0], [0.62, 0.0, ELBOWS_ON, ELBOWS_ON, 0.0], [-0.20, 0.0, BEHIND, BEHIND, 0.0],
	[0.12, 0.35, ON_THIGH, TALKING, 0.0], [0.05, 0.1, BEHIND, ON_THIGH, 0.0]]
const DOCK_ACTS := [[0.06, 0.0, ON_BOARD, ON_BOARD, 0.0], [0.10, 0.1, ON_BOOT, ON_BOARD, 0.0], [0.22, 0.18, STRAP_L, STRAP_R, 0.9],
	[-0.20, 0.0, BEHIND, BEHIND, 0.0], [0.12, 0.0, ON_BOOT, ON_BOOT, 0.0]]


func _sit_upper(acts: Array) -> void:
	var part := _t / SIT_TIME + _seed
	var i := int(floorf(part))
	var pick := func(n: int) -> Array:                  # nie zweimal dasselbe nacheinander
		var a := int(StandPose._rnd(n, _seed) * acts.size()) % acts.size()
		var before := int(StandPose._rnd(n - 1, _seed) * acts.size()) % acts.size()
		return acts[(a + 1) % acts.size() if a == before else a]
	var a: Array = pick.call(i - 1)
	var b: Array = pick.call(i)
	var w := smoothstep(0.0, 1.5 / SIT_TIME, part - i)
	var cheer := _cheer_w()
	var breath := sin(_t * 1.55 + _seed)
	var side_sign := talk_side if talk_side != 0.0 else 1.0
	var lean := lerpf(lerpf(a[0], b[0], w), -0.05, cheer)
	_rig.bend_spine(Quaternion(Vector3.UP, lerpf(a[1], b[1], w) * side_sign + 0.05 * sin(_t * 0.37 + _seed))
		* Quaternion(Vector3.RIGHT, lean - 0.012 * breath) * Quaternion(Vector3.BACK, 0.03 * sin(_t * 0.29 + _seed)))
	StandPose.relax_arms(_rig)
	_look_down = lerpf(a[4], b[4], w) * (1.0 - cheer)
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		var from: Array = _hand_of(a, side)
		var to: Array = _hand_of(b, side)
		var at: Vector3 = (from[0] as Vector3).lerp(to[0], w) + Vector3(0.0, 0.07 * sin(PI * w), 0.0)
		var talk := (1.0 - w) * float(from[3]) + w * float(to[3])
		at += Vector3(0.05 * sin(_t * 1.9), 0.05 * sin(_t * 2.7), 0.05 * sin(_t * 1.3)) * talk
		var tap := maxf(0.0, sin(_t * 9.0)) * 0.012 * smoothstep(0.75, 0.95, sin(_t * 0.5 + sx + _seed)) * (1.0 - talk)
		at.y += tap                                      # trommelt ab und zu mit den Fingern
		var hand := _local(Vector3(at.x, at.y + seat, at.z))
		_rig.arm(side, hand, _local(Vector3(sx * 0.75, seat + 0.15, -0.35)))
		_rig.lay_hand(side, (from[1] as Vector3).lerp(to[1], w), (from[2] as Vector3).lerp(to[2], w), 0.16 + 0.1 * talk)
		if cheer > 0.0:
			var snap := _rig.snapshot()
			var sh := _rig.global_pose("upperarm_" + side).origin
			_rig.fist(side, sh + Vector3(sx * 0.14, 0.43 + 0.06 * sin(_t * 11.0 + sx), 0.14), Vector3(0.0, 1.0, 0.1), Vector3(-sx * 0.6, 0.0, 0.8), sh + Vector3(sx * 0.7, 0.1, -0.1))
			_rig.blend_from(snap, 1.0 - cheer)


## Handhaltung [Ort, Finger, Handfläche, redet?] einer Seite aus einem Eintrag von BENCH_ACTS / DOCK_ACTS.
func _hand_of(act: Array, side: String) -> Array:
	var h: Array = act[2 if side == "l" else 3]
	var talk := 1.0 if h == TALKING else 0.0
	if side == "l" or h == STRAP_R:
		return [h[0], h[1], h[2], talk]
	var m := Vector3(-1, 1, 1)
	return [h[0] * m, h[1] * m, h[2] * m, talk]


## Sitzt an der Stegkante (Knoten = Kante, Beine nach +Z) mit dem Brett auf dem Schoß.
func _pose_sit() -> void:
	var lean := 0.015 * sin(_t * 0.8 + _seed)
	_rig.set_pelvis(_local(Vector3(0.0, seat, -0.2)), Basis(Vector3.BACK, lean))
	var power := 0.35 + 0.65 * smoothstep(-0.4, 0.5, sin(_t * 0.33 + _seed)) if feet_wet else 0.0
	_phase += get_process_delta_time() * 3.4
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		var ph := _phase + (0.0 if side == "l" else PI)
		var foot := Vector3(sx * 0.12, seat - 0.38, 0.27 + sin(_t * 1.3 + _seed) * 0.05 * sx)
		if feet_wet:                                     # sanftes Strampeln: abwechselnd hoch und runter
			foot += Vector3(0.0, 0.06 * sin(ph), 0.05 * cos(ph)) * power
		_rig.leg(side, _local(foot), _local(Vector3(sx * 0.14, 0.6, 1.2)))
	if _drops:
		_drops.emitting = power > 0.7
	_sit_upper(DOCK_ACTS)


## Gast auf der Bank: Knoten = Boden unter dem Becken.
func _pose_bench() -> void:
	_rig.set_pelvis(_local(Vector3(0.0, seat, 0.0)), Basis.IDENTITY)
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		var tap := maxf(0.0, sin(_t * 6.0)) * 0.03 * smoothstep(0.6, 0.9, sin(_t * 0.41 + _seed)) if side == "r" else 0.0
		var foot := Vector3(sx * (0.13 + 0.03 * sin(_seed)), 0.085 + tap * 0.4, 0.44 + 0.05 * sin(_seed * 3.0 + sx))
		_rig.leg(side, _local(foot), _local(Vector3(sx * 0.2, 0.9, 1.4)))
		_rig.set_end_basis("foot_" + side, Basis(Vector3.UP, sx * 0.15) * Basis(Vector3.RIGHT, -tap * 5.0) * _rig.rest_global("foot_" + side).basis)
	_sit_upper(BENCH_ACTS)


## Ein paar Tropfen an den strampelnden Füßen.
var _drops: CPUParticles3D

func _build_drops() -> void:
	_drops = CPUParticles3D.new()
	_drops.amount = 8
	_drops.lifetime = 0.45
	_drops.direction = Vector3(0, 1, 0.5)
	_drops.spread = 30.0
	_drops.initial_velocity_min = 0.6
	_drops.initial_velocity_max = 1.2
	_drops.gravity = Vector3(0, -6, 0)
	_drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_drops.emission_box_extents = Vector3(0.18, 0.0, 0.05)
	var dot := SphereMesh.new()
	dot.radius = 0.008
	dot.height = 0.016
	dot.radial_segments = 6
	dot.rings = 3
	_drops.mesh = dot
	_drops.material_override = Util.mat(Color(0.85, 0.9, 0.93), 0.2)
	_drops.position = Vector3(0.0, -global_position.y, 0.3)
	_drops.visibility_range_end = 40.0
	add_child(_drops)


func _attach_helmet() -> void:
	var att := BoneAttachment3D.new()
	att.bone_name = "head"
	_rig.skeleton.add_child(att)
	var h := Helmet.new(helmet_design)
	h.transform = Transform3D(_rig.rest_global("head").basis.orthonormalized().inverse(), Vector3.ZERO)
	att.add_child(h)


# ---------------------------------------------------------------- Badegäste

func _pose_bather() -> void:
	var g := global_transform
	if kind == "ring":
		# Becken tief im Ring, Oberkörper leicht zurückgelehnt, Beine vorne hoch über dem Ring
		_rig.set_pelvis(_rig.to_skel(g * Vector3(0.0, -0.05, -0.05)), Basis(Vector3.RIGHT, -0.35))
		for side: String in ["l", "r"]:
			var sx := 1.0 if side == "l" else -1.0
			_rig.leg(side, _rig.to_skel(g * Vector3(sx * 0.16, 0.12, 0.85)), _rig.to_skel(g * Vector3(sx * 0.2, 1.0, 0.5)))
			_rig.arm(side, _rig.to_skel(g * Vector3(sx * 0.5, 0.18, -0.05)), _rig.to_skel(g * Vector3(sx * 0.9, 0.5, -0.4)))
		return
	# liegt auf dem Rücken (Figur ist um X gekippt): Beine locker, Arme hinter dem Kopf bzw. neben dem Körper
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		_rig.leg(side, _rig.to_skel(g * Vector3(sx * 0.17 + sx * randf() * 0.05, 0.12, -0.02)),
			_rig.to_skel(g * Vector3(sx * 0.2, 0.6, -0.5)))
		if kind == "float":
			_rig.arm(side, _rig.to_skel(g * Vector3(sx * 0.09, 0.07, -1.62)), _rig.to_skel(g * Vector3(sx * 0.75, 0.05, -1.5)))
		else:
			_rig.arm(side, _rig.to_skel(g * Vector3(sx * 0.32, 0.12, -0.85)), _rig.to_skel(g * Vector3(sx * 0.6, 0.3, -1.2)))


# ---------------------------------------------------------------- SUP

func _build_sup() -> void:
	var deck := CapsuleMesh.new()
	deck.radius = 0.4
	deck.height = 3.2
	var mi := MeshInstance3D.new()
	mi.mesh = deck
	var colors := [Color(0.95, 0.95, 0.92), Color(0.2, 0.6, 0.85), Color(0.95, 0.55, 0.15)]
	mi.material_override = Util.mat(colors[randi() % colors.size()], 0.4)
	mi.rotation.x = PI * 0.5
	mi.scale = Vector3(1.0, 1.0, 0.16)
	mi.position.y = 0.04
	add_child(mi)
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.016
	shaft.bottom_radius = 0.016
	shaft.height = 1.0
	_paddle = MeshInstance3D.new()
	_paddle.mesh = shaft
	_paddle.material_override = Util.mat(Color(0.1, 0.1, 0.12), 0.5)
	_paddle.top_level = true
	add_child(_paddle)
	var blade := Util.box(_paddle, Vector3(0.2, 0.45, 0.02), Vector3(0, -0.5, 0), Util.mat(Color(0.1, 0.1, 0.12), 0.5))
	blade.name = "blade"


func _pose_sup() -> void:
	# Füße nebeneinander, etwas in die Knie
	var pelvis := _rig.rest_global("pelvis").origin
	pelvis.y -= 0.05 + 0.03 * sin(_phase * 2.0)
	_rig.set_pelvis(pelvis, Basis.IDENTITY)
	for side: String in ["l", "r"]:
		var foot := _rig.rest_global("foot_" + side).origin
		foot.y += 0.08
		_rig.leg(side, foot, foot + Vector3(0.0, 0.5, 1.0))
	# Paddelzug: Blatt vorne einstechen, am Körper vorbei nach hinten ziehen; alle 4 Züge Seite wechseln
	var cyc := fmod(_phase, TAU)
	if cyc < 0.05 and fmod(_phase, TAU * 4.0) < 0.05:
		_paddle_side = -_paddle_side
	var pull := 0.5 - 0.5 * cos(cyc) if cyc < PI else 0.5 + 0.5 * cos(cyc - PI)   # 0 vorne -> 1 hinten -> 0
	var sx := _paddle_side
	var lower := Vector3(sx * 0.32, 0.95, lerpf(0.55, -0.25, pull))
	var top := lower + Vector3(-sx * 0.25, 0.6, 0.15)
	_rig.bend_spine(Quaternion(Vector3.UP, sx * (0.35 - 0.6 * pull)) * Quaternion(Vector3.RIGHT, 0.2))
	var lower_side := "l" if sx > 0.0 else "r"
	var top_side := "r" if sx > 0.0 else "l"
	# untere Hand um den Schaft, obere Hand auf dem Knauf
	_rig.grip(lower_side, _local(lower), (top - lower).normalized(), _local(Vector3(sx * 0.9, 0.8, -0.3)))
	_rig.grip(top_side, _local(top), Vector3(sx, 0.0, 0.0), _local(Vector3(-sx * 0.8, 1.2, -0.3)))
	# Paddel: von der oberen Hand durch die untere bis ins Wasser
	var a := global_transform * top
	var b := global_transform * lower
	var dir := (b - a).normalized()
	var tip := a + dir * 1.95
	var mid := (a + tip) * 0.5
	var up := -dir
	var side := up.cross(global_basis.z).normalized()
	if side.length() < 0.1:
		side = global_basis.x
	_paddle.global_transform = Transform3D(Basis(side, up, side.cross(up)).scaled_local(Vector3(1.0, a.distance_to(tip), 1.0)), mid)
	var blade: Node3D = _paddle.get_node("blade")
	blade.scale = Vector3(1.0, 1.0 / a.distance_to(tip), 1.0)


# ---------------------------------------------------------------- Filmteam (Challenges)

## Bootsfahrer: sitzt auf der Heckbank (Knotenursprung = Sitzfläche), Füße auf dem Boden davor,
## rechte Hand an der Pinne, linke auf dem Knie.
func _pose_helm() -> void:
	var pelvis := Vector3(0.0, 0.11, -0.05)
	_rig.set_pelvis(_rig.to_skel(global_transform * pelvis), Basis.IDENTITY)
	_rig.bend_spine(Quaternion(Vector3.RIGHT, 0.12 + sin(_t * 1.1 + _seed) * 0.03))
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		var foot := Vector3(sx * 0.16, -0.22, 0.42)
		_rig.leg(side, _rig.to_skel(global_transform * foot), _rig.to_skel(global_transform * Vector3(sx * 0.2, 0.6, 1.2)))
	if hold:
		_rig.arm("r", _rig.to_skel(hold.global_position + Vector3(0, 0.03, 0)), _rig.to_skel(global_transform * Vector3(-0.7, 0.5, -0.3)))
	_rig.arm("l", _rig.to_skel(global_transform * Vector3(0.17, 0.2, 0.32)), _rig.to_skel(global_transform * Vector3(0.7, 0.6, -0.2)))


## Kamerafrau: leicht in den Knien (Boot schaukelt), Kamera mit beiden Händen vor dem Gesicht.
func _pose_filmer() -> void:
	_pose_legs(0.0, 0.06)
	_rig.bend_spine(Quaternion(Vector3.RIGHT, 0.08))
	# rechte Hand in der Schlaufe an der Seite, linke stützt unter dem Objektiv
	_rig.arm("r", _rig.to_skel(global_transform * (_remote.position + Vector3(-0.08, -0.01, 0.0))),
		_rig.to_skel(global_transform * Vector3(-0.6, 1.0, -0.2)))
	_rig.arm("l", _rig.to_skel(global_transform * (_remote.position + Vector3(0.02, -0.08, 0.12))),
		_rig.to_skel(global_transform * Vector3(0.5, 0.9, -0.1)))


## Videokamera (Camcorder, Objektiv nach vorne) vor dem Gesicht.
func _build_camera() -> void:
	_remote = Node3D.new()
	_remote.position = Vector3(0.0, 1.47, 0.22)
	add_child(_remote)
	var black := Util.mat(Color(0.07, 0.07, 0.08), 0.5)
	Util.box(_remote, Vector3(0.11, 0.1, 0.17), Vector3(0, 0, 0.02), black)
	var lens := CylinderMesh.new()
	lens.top_radius = 0.035
	lens.bottom_radius = 0.04
	lens.height = 0.09
	var l := _mesh(_remote, lens, Vector3(0, 0.0, 0.15), black)
	l.rotation.x = PI * 0.5
	var g := Util.sphere(_remote, 0.03, Vector3(0, 0.0, 0.195), Util.mat(Color(0.12, 0.2, 0.35), 0.05))
	g.scale = Vector3(1, 1, 0.3)
	Util.box(_remote, Vector3(0.025, 0.025, 0.14), Vector3(0, 0.07, 0.02), black)   # Tragegriff
	Util.box(_remote, Vector3(0.012, 0.012, 0.012), Vector3(0.03, 0.06, 0.1), Util.mat(Color(1, 0.1, 0.1), 0.3, true))   # Aufnahme-LED


## Funke des Drohnenpiloten: schwarz, zwei Sticks, zwei Antennen.
func _build_radio() -> void:
	_remote = Node3D.new()
	_remote.position = Vector3(0.0, 1.05, 0.28)
	_remote.rotation.x = -0.5
	add_child(_remote)
	var black := Util.mat(Color(0.08, 0.08, 0.09), 0.5)
	Util.box(_remote, Vector3(0.2, 0.05, 0.13), Vector3.ZERO, black)
	var grey := Util.mat(Color(0.5, 0.5, 0.52), 0.4)
	for sx: float in [-1.0, 1.0]:
		Util.beam(_remote, Vector3(sx * 0.05, 0.025, 0.0), Vector3(sx * 0.05, 0.05, 0.0), 0.006, grey)   # Stick
		Util.beam(_remote, Vector3(sx * 0.08, 0.02, -0.06), Vector3(sx * 0.1, 0.13, -0.1), 0.006, black)   # Antenne


## FPV-Brille: breites schwarzes Gehäuse vor den Augen, Band um den Kopf, kleine Antenne.
func _attach_goggles() -> void:
	var att := BoneAttachment3D.new()
	att.bone_name = "head"
	_rig.skeleton.add_child(att)
	var g := Node3D.new()
	g.transform = Transform3D(_rig.rest_global("head").basis.orthonormalized().inverse(), Vector3.ZERO)
	att.add_child(g)
	var black := Util.mat(Color(0.06, 0.06, 0.07), 0.45)
	Util.box(g, Vector3(0.17, 0.065, 0.07), Vector3(0, 0.04, 0.115), black)
	Util.box(g, Vector3(0.012, 0.012, 0.03), Vector3(0.05, 0.08, 0.12), Util.mat(Color(0.2, 0.6, 1.0), 0.3, true))
	var strap := CylinderMesh.new()
	strap.top_radius = 0.093
	strap.bottom_radius = 0.093
	strap.height = 0.025
	_mesh(g, strap, Vector3(0, 0.045, 0.01), black)
	Util.beam(g, Vector3(0.07, 0.07, 0.11), Vector3(0.08, 0.14, 0.09), 0.005, black)
