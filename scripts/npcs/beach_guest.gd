class_name BeachGuest
extends Node3D
## Ein Badegast (BeachGuests stellt sie auf): Körper aus dem Baukasten (assets/characters, build_leute.py), Kleidung über RiderLook
## (gleiche Netze, andere Farben und Muster), Haltung und Tätigkeit gerechnet. Der Knoten steht auf dem Boden, vorne = lokal +Z.
## d-Felder:
##  who = Modell, tall = Größe in m (Kinder), pose = Haltung, act = Tätigkeit der Hände (siehe _act), seat = Sitzhöhe (m)
##  shirt/shorts = Farbe, muster = Webmuster (cloth.gdshader) + mfarbe, hat = sonnenhut/kappe (Cord)/kappe_klassisch (logo = Aufnäher 0..7), hcol = Hutfarbe, shades = Sonnenbrille
##  vest = Westen-Design, helmet = Helm-Design auf dem Kopf, outfit = RiderLook-Felder des Fahrers (rider.glb), board = Brett-Design
##  schuhe = "sneaker" / "schlappe" / "" barfuß (ohne Angabe: wer steht, geht oder auf Möbeln sitzt, bekommt welche aus SCHUHE; auf Handtüchern und im Sand barfuß)
##  look = wohin der Blick meist geht (Welt): Vector3; ohne = umher

const DIR := "res://assets/characters/"
const REAL := {"kind_f": 1.27, "kind_m": 1.12, "kleinkind": 0.92, "baby": 0.72}     # Größe in m, gebaut sind sie 1,6 m
const LYING := ["ruecken", "bauch"]

## Schuhe: Art, Farbe, Akzent (Shoes). Boarder tragen Schlappen, bis sie in die Bindung steigen.
const SCHUHE := [["sneaker", Color(0.93, 0.93, 0.90), Color(0.16, 0.24, 0.40)], ["schlappe", Color(0.10, 0.11, 0.13), Color(0.85, 0.85, 0.82)],
	["sneaker", Color(0.12, 0.13, 0.15), Color(0.80, 0.80, 0.78)], ["sneaker", Color(0.42, 0.50, 0.55), Color(0.90, 0.88, 0.82)],
	["schlappe", Color(0.15, 0.25, 0.42), Color(0.88, 0.87, 0.82)], ["sneaker", Color(0.80, 0.72, 0.58), Color(0.55, 0.28, 0.18)], ["sneaker", Color(0.94, 0.93, 0.91), Color(0.62, 0.20, 0.18)]]
const LATSCHEN := [["schlappe", Color(0.10, 0.11, 0.13), Color(0.85, 0.85, 0.82)], ["schlappe", Color(0.15, 0.25, 0.42), Color(0.88, 0.87, 0.82)], ["schlappe", Color(0.55, 0.56, 0.56), Color(0.12, 0.13, 0.15)]]
static var _pair := 0                # reihum

var d := {}
var _sole := 0.0                     # m Schuhsohle unter dem Fuß
var rig: HumanRig
var speed := 0.0                     # Gehtempo (setzt BeachGuests)
var turn := 0.0                      # dreht sich auf der Stelle: Schrittanteil (setzt BeachGuests)
var me := Vector3.INF                # Spieler (Welt)
var kick := 9.0                      # Schuss: s ab dem Treffer (vorher negativ = ausholen)
var foot := 0.0                      # 0..1: Fußsohle auf dem Ball
var watch := Vector3.INF             # Ding, dem der Blick folgt (Welt)
var griff := Vector3.INF             # Türgriff (Welt), griff_w = Hand daran (ToiletTrip)
var griff_w := 0.0
var beschaeftigt := false            # kein Fistbump
var hocke := 0.0                     # 0..1: bückt sich und greift mit der rechten Hand nach hocke_ziel (Welt), GuestFlow
var hocke_ziel := Vector3.ZERO
var hocke_hand := "r"                # mit dieser Hand
var tuch_w := 0.0                    # 0..1: hält ein Handtuch mit beiden Händen an tuch_l / tuch_r (Welt) und schüttelt es aus (GuestFlow)
var tuch_l := Vector3.ZERO
var tuch_r := Vector3.ZERO
var traegt := false                  # ein Kind auf dem linken Arm (GuestFlow)
var rad: GuestBike                   # sein E-Bike, solange er es schiebt oder fährt: Hände an den Griffen, im Sattel (GuestBike.haltung)
var last: Array[Dictionary] = []     # was er sonst trägt (GuestFlow): {node, art, heim_w = Platz in der Welt, w = 0 getragen … 1 am Platz}
var move: SitMotion                  # setzt sich oder steht auf
var schreck_t := 99.0                # Blitz: s seit dem Zusammenzucken (negativ = der Donner ist noch unterwegs)
var schreck_k := 0.0                 # … und wie stark
var _schreck := 0.0
var _weit := 0.0                     # Anteil dieser Bewegung
var _bereit := false
var _fig: Node3D
var _look: RiderLook
var _s := 1.0                        # Maßstab des Modells
var _u := 0.95                       # Beckenhöhe im Stand (Skelettraum)
var _a := 0.5                        # Armlänge
var _head_s := 1.0                   # Kopfgröße gegenüber den Hüten
var _eyes := Vector3.ZERO            # Mitte zwischen den Augen, Ruhelage
var _props := {}
var _t := 0.0
var _seed := 0.0
var _cycle := 0.0
var _way := 0.0
var _wait := 0.0
var _gaze := Vector3.ZERO            # geglättetes Blickziel (Skelettraum)
var _see := 0.0


func setup(data: Dictionary) -> bool:
	d = data
	var path: String = DIR + str(d["who"]) + ".glb"
	if not ResourceLoader.exists(path):
		return false
	_fig = (load(path) as PackedScene).instantiate()
	_s = float(d.get("tall", REAL.get(d["who"], 1.6))) / 1.6 if REAL.has(d["who"]) else float(d.get("tall", 1.0))
	_fig.scale = Vector3.ONE * _s
	add_child(_fig)
	rig = HumanRig.new(HumanRig.find_skeleton(_fig))
	rig.relax = 0.6
	_seed = d.get("seed", randf() * 100.0)
	_t = _seed
	_u = rig.rest_global("pelvis").origin.y
	_a = rig.rest_global("upperarm_l").origin.distance_to(rig.rest_global("lowerarm_l").origin) \
		+ rig.rest_global("lowerarm_l").origin.distance_to(rig.rest_global("hand_l").origin)
	_look = RiderLook.new()
	var fit: Dictionary = d.get("outfit", {})
	_look.top = fit.get("top", 0)
	_look.pants = fit.get("pants", 0)
	_look.vest = fit.get("vest", d.get("vest", 0))
	_look.vest_over = d.has("vest")
	_look.vest_color = d.get("shirt", Color(0.86, 0.85, 0.82))
	_look.shorts_color = d.get("shorts", Color(0.13, 0.2, 0.32))
	var paar := _shoes()
	_look.hide_feet = paar[0] == "sneaker"
	_look.dress(_fig)
	Fabric.dress(_look)
	if paar[0] != "":
		_sole = Shoes.wear(_fig, rig.skeleton, d["who"], paar[0], paar[1], paar[2]) * _s
		if d.get("pose", "steht") in ["steht", "geht"]:
			_fig.position.y = _sole
	if d.has("muster"):
		for e: Array in _look._cloth:
			if not e[1]:
				(e[0] as ShaderMaterial).set_shader_parameter("muster", d["muster"])
				(e[0] as ShaderMaterial).set_shader_parameter("muster_farbe", d.get("mfarbe", Color(0.92, 0.91, 0.87)))
	for mi: MeshInstance3D in _fig.find_children("*", "MeshInstance3D", true, false):      # Augen, Wimpern, Brauen, Zähne: klein, also ohne Schatten und nur nah
		var part := String(mi.name).to_lower()
		if "low-poly" in part or "eyelash" in part or "eyebrow" in part or "teeth" in part or "tongue" in part:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 22.0
		elif "body" in part and str(d["who"]) != "rider":
			mi.set_surface_override_material(0, _skin(mi.mesh.surface_get_material(0), d.get("haut", Color(1.0, 0.89, 0.80))))
	_measure_head()
	if d.has("helmet"):
		_wear(Helmet.new(d["helmet"]), Vector3.ZERO, 1.0)
	if d.has("hat"):
		_wear(BeachGuests.ding(d["hat"], d.get("hcol", Color(0.85, 0.78, 0.62)), Color(0.93, 0.92, 0.88), d.get("logo", 0)), _eyes - rig.rest_global("head").origin, _head_s * 1.05)
	if d.has("kranz"):
		_kranz()
	if d.get("shades", false):
		_wear(BeachGuests.ding("sonnenbrille"), _eyes - rig.rest_global("head").origin, _head_s)
	pose(0.0)
	return true


func _shoes() -> Array:
	if not d.get("pose", "steht") in ["steht", "geht", "stuhl"] or d["who"] in ["baby", "kleinkind"] or d.get("ball", false):
		return [""]
	var from: Array = LATSCHEN if d.has("helmet") or d.has("vest") or d.has("outfit") else SCHUHE
	if d.has("schuhe"):
		from = from.filter(func(a: Array) -> bool: return a[0] == d["schuhe"])
		if from.is_empty():
			return [""]
	_pair += 1
	return from[_pair % from.size()]


static var _skins := {}

## Hautton: die Texturen sind sehr blass, in der Sonne wirkten sie wie Porzellan. Je Figur und Ton ein Material.
static func _skin(m: Material, tint: Color) -> Material:
	if not m is BaseMaterial3D:
		return m
	var key := [m, tint]
	if not _skins.has(key):
		var c := m.duplicate() as BaseMaterial3D
		c.albedo_color = (m as BaseMaterial3D).albedo_color * tint
		_skins[key] = c
		DemoLook.skin(c)
	return _skins[key]


## Augen und Scheitel aus den Netzen (Ruhelage): danach sitzen Hut und Brille auf jedem Kopf, auch bei Kindern.
func _measure_head() -> void:
	var top := 0.0
	_eyes = rig.rest_global("head").origin + Vector3(0.0, 0.07, 0.1)
	for mi: MeshInstance3D in _fig.find_children("*", "MeshInstance3D", true, false):
		var box := mi.mesh.get_aabb()
		if "low-poly" in String(mi.name):
			_eyes = Vector3(0.0, box.get_center().y, box.end.z)
		elif "body" in String(mi.name):
			top = box.end.y
	_head_s = clampf((top - _eyes.y) / 0.115, 0.8, 1.9)


## Blumenkette der Feier: hängt am Brustkorb, geht mit Rücken und Schultern mit.
func _kranz() -> void:
	var shirt: MeshInstance3D = null
	for mi: MeshInstance3D in _fig.find_children("leute_shirt*", "MeshInstance3D", true, false):
		shirt = mi
	if shirt == null:
		return
	var att := BoneAttachment3D.new()
	att.bone_name = "spine_03"
	rig.skeleton.add_child(att)
	var n := BeachParty.blumenkette(d["who"], shirt.mesh, rig.rest_global("neck_01").origin)
	n.transform = rig.rest_global("spine_03").affine_inverse()      # das Netz liegt in der Ruhelage des Skeletts
	att.add_child(n)


func _wear(n: Node3D, at: Vector3, size: float) -> void:
	var att := BoneAttachment3D.new()
	att.bone_name = "head"
	rig.skeleton.add_child(att)
	var b := rig.rest_global("head").basis.orthonormalized().inverse()
	n.transform = Transform3D(b.scaled_local(Vector3.ONE * size), b * at)
	att.add_child(n)


## Ding für die Hand, einmal gebaut (Kind des Skeletts, also im Skelettraum).
func _prop(ding: String, col := Color.WHITE) -> Node3D:
	if not _props.has(ding):
		var n: Node3D
		if AvaService.HALTEN.has(ding):          # Flaschen und Gläser aus dem Shop stehen auf ihrem Ursprung: Griffhöhe herausrechnen
			n = Node3D.new()
			var g := AvaService._getraenk(ding)
			g.position.y = -float(AvaService.HALTEN[ding])
			n.add_child(g)
		else:
			n = BeachGuests.ding(ding, col)
		rig.skeleton.add_child(n)
		n.scale = Vector3.ONE / _s if _s < 0.95 else Vector3.ONE
		_props[ding] = n
	(_props[ding] as Node3D).show()
	return _props[ding]


var _orig := {}                      # Tätigkeit vor dem Essen
var _satt := 0.0
var _from := []
var _mix := 1.0

## Sitzt er so, dass er etwas von Ava nehmen kann?
func kann_nehmen() -> bool:
	return _orig.is_empty() and not REAL.has(d["who"]) and d.get("pose", "") in ["stuhl", "boden"] and not d.get("stuetz", false)


## Isst oder trinkt dauer Sekunden etwas aus dem Shop, danach wieder wie vorher.
func nimm(act: String, ding: String, dauer: float) -> void:
	_orig = {"act": d.get("act", ""), "ding": d.get("ding", null)}
	_satt = dauer
	_switch(act, ding)


func _switch(act: String, ding: Variant) -> void:
	_from = rig.snapshot()
	_mix = 0.0
	d["act"] = act
	if ding == null:
		d.erase("ding")
	else:
		d["ding"] = ding
	for p: String in _props:
		(_props[p] as Node3D).hide()


## Hand für einen Fistbump (FistBump): die, in der nichts ist.
func freie_hand() -> String:
	if beschaeftigt:
		return ""
	if d.get("act", "") in ["handy", "lesen", "buddeln", "bauen", "schieben"]:
		return ""
	if d.get("act", "") in ["", "reden"]:
		return "r"
	return "r" if d.get("hand", "r") == "l" else "l"


func add_way(m: float) -> void:
	_way += m


# ---------------------------------------------------------------- Setzen und Aufstehen (ToiletTrip), Ablauf wie BeachActions

## Sitzt gleich auf dem Platz s (aus BeachActions._seats).
func sitzt(s: Dictionary) -> void:
	for key: String in ["seat", "feet", "lean", "vor", "boden"]:
		d[key] = s.get(key, 0.0)
	d["pose"] = "stuhl"
	_fig.position.y = 0.0                          # im Sitzen steckt die Sohle in der Fußhöhe
	position = s["pos"]
	rotation.y = s["yaw"]
	speed = 0.0


## Steht vor dem Platz s, Rücken dazu.
func setzt_sich(s: Dictionary) -> void:
	_from = rig.snapshot()                         # bleibt in der Welt stehen, auch wenn der Knoten jetzt zum Sitz springt
	_mix = 1.0
	var at := position
	sitzt(s)
	_start_move(Basis(Vector3.UP, rotation.y).inverse() * (at - position), false)


func steht_auf() -> void:
	_start_move(Vector3(0.0, 0.0, float(d["feet"]) - 0.02), true)


## Eine Weile nicht gezeichnet: nicht mehr aus der alten Haltung (die an der alten Stelle steht) überblenden.
func lange_her() -> void:
	_mix = 1.0


func _start_move(stand: Vector3, up: bool) -> void:
	move = SitMotion.new()
	move.stand = stand + Vector3(0.0, _sole, 0.0)
	move.up = up
	_weit = 0.0
	_bereit = false


## Steht von seinem Platz auf (GuestFlow), aus jeder Haltung: art = SitMotion.kind, stand = wo er danach steht (Raum des Knotens).
func erhebt_sich(art: String, stand: Vector3) -> void:
	_start_move(stand, true)
	move.kind = art


## Lässt sich an seinem Platz nieder (GuestFlow): der Knoten springt dorthin, die Haltung bleibt zunächst in der Welt stehen.
## heim = Felder der Haltung am Platz (pose, seat, feet …), stand = wo er gerade steht (Raum des Platzes, aufrecht).
func laesst_sich_nieder(art: String, platz: Transform3D, heim: Dictionary, stand: Vector3) -> void:
	_from = rig.snapshot()
	_mix = 1.0
	d.merge(heim, true)
	_fig.position.y = 0.0
	transform = platz
	speed = 0.0
	_start_move(stand, false)
	move.kind = art


## Ein Stück weiter; true = fertig. dir -1 = dieselbe Bewegung zurück (abgebrochen): endet dort, wo sie begann.
func bewegt(delta: float, dir := 1.0) -> bool:
	_weit = clampf(_weit + dir * delta / move.time(), 0.0, 1.0)
	if _weit < 1.0 if dir > 0.0 else _weit > 0.0:
		return false
	if move.up == (dir > 0.0):                     # endet im Stand: der Knoten steht wieder unter den Füßen
		_from = rig.snapshot()
		_mix = 0.0
		position += basis.orthonormalized() * (move.stand - Vector3(0.0, _sole, 0.0))
		_fig.position.y = _sole
		d["pose"] = "geht"
	move = null
	return true


## Wie weit die Bewegung ist (0..1), -1 = keine.
func weit() -> float:
	return _weit if move != null else -1.0


## Haltung am Platz, aus der er aufsteht bzw. in die er sich niederlässt.
func _pose_home(breath: float) -> void:
	match d.get("pose", "stuhl"):
		"boden":
			_sit_ground(breath)
		"kniet":
			_kneel(breath)
		"ruecken":
			_lie_back(breath)
		"bauch":
			_lie_front(breath)
		_:
			_sit_chair(breath)


func _pose_move(breath: float) -> void:
	_pose_home(breath)
	var seat := rig.snapshot()
	if not _bereit:
		_bereit = true
		move.prepare(self)
	rig.begin()
	move.apply(_weit)
	rig.blend_from(seat, move.blend_start(_weit) if move.up else move.blend_end(_weit))
	if not move.up:
		rig.blend_from(_from, move.blend_start(_weit))


## Aus dem Stand in die Hocke, Oberkörper vor, die rechte Hand greift nach hocke_ziel (etwas aufheben oder hinlegen).
func _hocken() -> void:
	var from := rig.snapshot()
	var at := rig.to_skel(hocke_ziel)
	var tief := clampf(at.y + 0.32, 0.42 * _u, 0.85 * _u)          # Beckenhöhe: je tiefer das Ziel, desto tiefer
	var vor := 1.0 - (tief - 0.42 * _u) / (0.43 * _u)
	rig.begin()
	rig.set_pelvis(Vector3(0.0, tief, -0.14 * vor), Basis(Vector3.RIGHT, 0.20 + 0.25 * vor))
	rig.bend_spine(Quaternion(Vector3.RIGHT, 0.30 + 0.50 * vor))
	StandPose.relax_arms(rig)
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		rig.leg(side, Vector3(sx * 0.12, 0.085, 0.06 if side == "l" else -0.10), Vector3(sx * 0.30, 0.45, 1.0))
		_flat_foot(side, sx * 0.16)
	var hx := 1.0 if hocke_hand == "l" else -1.0
	var sh := rig.global_pose("upperarm_" + hocke_hand).origin
	if sh.distance_to(at) > _a * 0.97:
		at = sh + (at - sh).normalized() * _a * 0.97
	rig.arm(hocke_hand, at, sh + Vector3(hx * 0.45, -0.25, -0.5))
	rig.rest_hand(hocke_hand, (at - sh).normalized(), Vector3.DOWN, 0.35)
	rig.look_at(at, 1.0)
	rig.blend_from(from, 1.0 - smoothstep(0.0, 1.0, hocke))


## Beide Hände an der kurzen Kante des Handtuchs.
func _haelt_tuch() -> void:
	var from := rig.snapshot()
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		var at := rig.to_skel(tuch_l if side == "l" else tuch_r)
		var sh := rig.global_pose("upperarm_" + side).origin
		if sh.distance_to(at) > _a * 0.97:
			at = sh + (at - sh).normalized() * _a * 0.97
		rig.arm(side, at, sh + Vector3(sx * 0.45, -0.45, -0.25))
		rig.rest_hand(side, (at - sh).normalized(), Vector3.DOWN, 0.75)
	rig.look_at(rig.to_skel((tuch_l + tuch_r) * 0.5) + Vector3(0.0, -0.25, 0.5), 0.7)
	rig.blend_from(from, 1.0 - smoothstep(0.0, 1.0, tuch_w))


## Nimmt ein Ding an sich. Es bleibt im Szenenbaum, wo es ist, und folgt nur mit seiner Lage (_halte, GuestFlow._tragen): Knoten bei
## brennenden Lampen umzuhängen, zu erzeugen oder zu löschen ließ das Spiel beim Beenden abstürzen (Engine: „indexing did not unpair …“).
func nimmt(e: Dictionary) -> void:
	e["lokal"] = rig.skeleton.global_transform.affine_inverse() * (e["node"] as Node3D).global_transform      # bis zur nächsten Haltung: so, wie es gerade liegt
	last.append(e)


## Gibt es wieder her: es liegt wieder an seinem Platz (heim); das Bündel eines Handtuchs blendet GuestFlow aus.
func gibt(e: Dictionary) -> void:
	for i in last.size():
		if is_same(last[i], e):
			last.remove_at(i)
			break
	if e["art"] != "tuch":
		(e["node"] as Node3D).transform = e["heim"]


func haelt(art: String) -> bool:
	for e in last:
		if e["art"] == art:
			return true
	return false


## Was er trägt, an seinen Platz am Körper: Handtuch über der Schulter, Tasche am Riemen, Kühlbox in der rechten und Schirm in der
## linken Hand, Eimer (Kinder) in der Hand. Beim Aufheben und Hinlegen wandert es zwischen Platz und Körper (w).
func _halte() -> void:
	var c := _chest()
	var inv := rig.skeleton.global_transform.affine_inverse()
	var hip := rig.global_pose("pelvis").origin
	var tuecher := 0
	for e: Dictionary in last:
		var w := smoothstep(0.0, 1.0, float(e.get("w", 0.0)))
		var xf := Transform3D.IDENTITY
		match e["art"]:
			"tuch":
				var sx := -1.0 if traegt else 1.0            # mit Kind auf dem linken Arm: rechte Schulter
				var sh := rig.global_pose("upperarm_l" if sx > 0.0 else "upperarm_r").origin
				xf = Transform3D(c * Basis(Vector3.UP, sx * 0.10), sh + c * Vector3(-sx * 0.045, 0.075 + 0.035 * tuecher, 0.0))
				tuecher += 1
			"tasche":
				var sh := rig.global_pose("upperarm_r").origin
				xf = Transform3D(c * Basis(Vector3.UP, PI * 0.5), sh + c * Vector3(-0.16, -0.50, -0.05))
			"box":
				var at := hip + c * Vector3(-0.38, -0.15, 0.04)      # Griff
				xf = Transform3D(c * Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.BACK, 0.06 * sin(_cycle * TAU)), at - Vector3(0.0, 0.40, 0.0))
				var from := rig.snapshot()
				rig.grip("r", at, c * Vector3(0.0, 0.0, 1.0), rig.global_pose("upperarm_r").origin + c * Vector3(-0.5, -0.2, -0.6))
				rig.blend_from(from, w)
			"schirm":
				var at := hip + c * Vector3(0.34, -0.10, 0.06)
				var d := (c * Vector3(0.0, 0.20, -1.0)).normalized()     # Tuch nach hinten oben, Spitze nach vorn unten
				var x := (c * Vector3.RIGHT).normalized()
				xf = Transform3D(Basis(x, d, x.cross(d)), at - d * 1.15)
				var from := rig.snapshot()
				rig.grip("l", at, d, rig.global_pose("upperarm_l").origin + c * Vector3(0.5, -0.2, -0.6))
				rig.blend_from(from, w)
			"ball":                                          # unter dem rechten Arm
				var at := hip + c * Vector3(-0.25, 0.12, 0.05)
				var gb := Basis.IDENTITY.scaled(Vector3.ONE * float(e.get("gross", 1.0)) / _s)
				xf = Transform3D(gb, at - gb * Vector3(0.0, 0.15, 0.0))
				var from := rig.snapshot()
				rig.arm("r", at + c * Vector3(-0.10, -0.06, 0.07), rig.global_pose("upperarm_r").origin + c * Vector3(-0.5, -0.3, -0.5))
				rig.rest_hand("r", c * Vector3(0.6, -0.5, 0.6), c * Vector3(1.0, 0.0, 0.0), 0.5)
				rig.blend_from(from, w)
			_:                                               # Eimer
				xf = Transform3D(Basis.IDENTITY, rig.global_pose("hand_r").origin + Vector3(0.02, -0.31, 0.03))
		if _s < 0.95 and e["art"] != "ball":
			xf.basis = xf.basis.scaled(Vector3.ONE / _s)
		if w > 0.0:
			xf = xf.interpolate_with(inv * (e["heim_w"] as Transform3D), w)
		e["lokal"] = xf                                  # Lage am Skelett: damit folgt es auch in Bildern ohne neue Haltung
		(e["node"] as Node3D).global_transform = rig.skeleton.global_transform * xf


## Blitz in der Nähe (BeachGuests.scare): zuckt zusammen. Im Stehen in die Knie, sonst nur Rücken rund und Kopf eingezogen; wer die
## Hände frei hat, hält sich die Ohren zu. Schnell hinein, langsam wieder hoch (wie die benannten Figuren, BeachPeople._duck).
func _zuckt(delta: float, kind: String) -> void:
	schreck_t += delta
	var hold := 0.4 + 0.6 * schreck_k
	var k := smoothstep(0.0, 0.14, schreck_t) * (1.0 - smoothstep(hold, hold + 0.8, schreck_t)) * schreck_k
	_schreck = move_toward(_schreck, k, delta * (8.0 if k > _schreck else 3.0))      # nie springen, wenn der nächste kommt
	k = _schreck
	if k <= 0.0 or kind in ["ruecken", "bauch"]:
		return
	var steht := kind in ["steht", "geht"] and move == null and rad == null and hocke <= 0.0
	var still := (1.0 - clampf(speed / 0.6, 0.0, 1.0)) if steht else 0.0
	if still > 0.0:
		var feet := {}
		for side: String in ["l", "r"]:
			feet[side] = rig.global_pose("foot_" + side)
		var p := rig.global_pose("pelvis")
		var low := _a * 0.55 * k * still
		rig.set_global("pelvis", Transform3D(Basis(Vector3.RIGHT, 0.26 * k * still) * p.basis, p.origin + Vector3(0.0, -low, -low * 0.35)))
		for side: String in ["l", "r"]:
			var f: Transform3D = feet[side]
			rig.leg(side, f.origin, f.origin + Vector3(0.12 if side == "l" else -0.12, 0.5, 1.0))
			rig.set_end_basis("foot_" + side, f.basis)
	rig.bend_spine(Quaternion(Vector3.RIGHT, (0.5 if steht else 0.3) * k))
	if not last.is_empty() or traegt or rad != null or hocke > 0.0 or move != null or d.get("act", "") in GuestFlow.BLEIBT:
		return
	var from := rig.snapshot()
	var g := rig.global_pose("head")
	var turn_ := _head_basis()
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		var ear := g.origin + turn_ * Vector3(sx * 0.115, 0.015, 0.045) * _head_s
		rig.arm(side, ear, ear + turn_ * Vector3(sx * 0.6, -0.35, 0.35))
		rig.lay_hand(side, turn_ * Vector3(-sx * 0.1, 0.9, -0.42), turn_ * Vector3(-sx, 0.0, 0.0), 0.2)
	rig.blend_from(from, 1.0 - smoothstep(0.1, 0.55, k))


## Kind sitzt auf der linken Hüfte: der linke Arm trägt es, die rechte Hand hält den Rücken.
func _arm_kind() -> void:
	var hip := rig.global_pose("pelvis").origin
	var c := _chest()
	rig.arm("l", hip + Vector3(0.22, 0.05, 0.20), rig.global_pose("upperarm_l").origin + c * Vector3(0.55, -0.5, -0.35))
	rig.rest_hand("l", c * Vector3(-0.8, 0.1, 0.5), Vector3.UP, 0.35)
	rig.arm("r", hip + Vector3(0.12, 0.30, 0.31), _elbow("r"))
	rig.rest_hand("r", c * Vector3(1.0, 0.25, 0.1), c * Vector3(0.2, 0.0, -1.0), 0.3)


## Rechte Hand am Türgriff, beugt sich etwas hin; ist er zu weit weg, lässt sie los.
func _greift() -> void:
	var from := rig.snapshot()
	var at := rig.to_skel(griff)
	var sh := rig.global_pose("upperarm_r").origin
	var far := sh.distance_to(at)
	var flat := Vector3(at.x, 0.0, at.z).normalized()
	rig.bend_spine(Quaternion(Vector3.UP.cross(flat).normalized(), clampf((far - _a * 0.95) * 1.3, 0.0, 0.45)))
	sh = rig.global_pose("upperarm_r").origin
	far = sh.distance_to(at)
	rig.grasp("r", at, Vector3.UP, 0.022, flat, sh + Vector3(-0.35, -0.5, -0.15))
	rig.look_at(at, 0.9)
	rig.blend_from(from, 1.0 - smoothstep(0.0, 1.0, griff_w) * (1.0 - smoothstep(_a * 1.12, _a * 1.45, far)))


## Punkt im Raum des Knotens (m) -> Skelettraum.
func _l(p: Vector3) -> Vector3:
	return p / _s


func _chest() -> Basis:
	return (rig.global_pose("spine_03").basis * rig.rest_global("spine_03").basis.inverse()).orthonormalized()


func _head_basis() -> Basis:
	return (rig.global_pose("head").basis * rig.rest_global("head").basis.inverse()).orthonormalized()


func _mouth() -> Vector3:
	var h := rig.global_pose("head").origin
	return h + _head_basis() * (_eyes - rig.rest_global("head").origin + Vector3(0.0, -0.066, 0.006) * _head_s)


## Neue Haltung rechnen; delta = Zeit seit der letzten.
func pose(delta: float) -> void:
	_t += delta
	rig.begin()
	_plan(d.get("act", ""))
	var kind: String = d.get("pose", "steht")
	var breath := sin(_t * 1.5)
	match kind:
		"steht", "geht":
			StandPose.apply(rig, _t, _seed, d.get("act", "") == "")
			if speed > 0.02 or turn > 0.02 or _way != 0.0:
				var run := smoothstep(1.7, 3.2, speed)
				_cycle = BeachWalk.gait_pose(rig, _cycle, _way / (_s * _u), run, clampf(maxf(speed, turn) / 0.7, 0.0, 1.0), _u)
			_way = 0.0
			_ball_leg()
		_ when move != null:
			_pose_move(breath)
		"stuhl":
			_sit_chair(breath)
		"boden":
			_sit_ground(breath)
		"kniet":
			_kneel(breath)
		"ruecken":
			_lie_back(breath)
		"bauch":
			_lie_front(breath)
	if _satt > 0.0:
		_satt -= delta
		if _satt <= 0.0:
			_switch(_orig["act"], _orig["ding"])
			_orig = {}
	_gaze_step(delta)                                # vor den Händen: Glas und Brot treffen sonst den Mund nicht
	_act(d.get("act", ""), delta)
	if rad != null:
		rad.haltung(self)
	if traegt:
		_arm_kind()
	if hocke > 0.0:
		_hocken()
	if tuch_w > 0.0:
		_haelt_tuch()
	if not last.is_empty():
		_halte()
	if griff_w > 0.0:
		_greift()
	if schreck_t < 4.0:
		_zuckt(delta, kind)
	if _mix < 1.0:
		_mix = minf(_mix + delta * 1.4, 1.0)
		rig.blend_from(_from, 1.0 - smoothstep(0.0, 1.0, _mix))
	FistBump.reach(self, rig)
	var axes := RiderLook.body_axes(rig.skeleton)
	_look.update_cloth(ClothSim.air(), Vector3.ZERO, axes[0], axes[1], delta)


# ---------------------------------------------------------------- Haltungen

## Rechtes Bein am Ball: ausholen, treffen, ausschwingen bzw. Sohle auf den Ball; der Körper geht mit, die Arme halten das Gleichgewicht.
func _ball_leg() -> void:
	var w := smoothstep(-0.24, -0.16, kick) * (1.0 - smoothstep(0.22, 0.45, kick))
	if w <= 0.0 and foot <= 0.0:
		return
	var from := rig.snapshot()
	var back := Vector3(-0.09, 0.27, -0.30)
	var hit := Vector3(-0.06, 0.10, 0.30)
	var high := Vector3(-0.02, 0.34, 0.50)
	var at := back.lerp(hit, smoothstep(-0.12, 0.0, kick)).lerp(high, smoothstep(0.0, 0.16, kick)) if w > 0.0 else Vector3(-0.07, 0.29, 0.40)
	var k := w if w > 0.0 else smoothstep(0.0, 1.0, foot)
	var swing := (smoothstep(-0.12, 0.12, kick) * 2.0 - 1.0) * w
	rig.bend_spine(Quaternion(Vector3.UP, 0.28 * swing) * Quaternion(Vector3.RIGHT, 0.10 * w - 0.06 * swing))
	rig.leg("r", _l(at), _l(Vector3(-0.15, 0.7, 1.6)))
	rig.set_end_basis("foot_r", Basis(Vector3.RIGHT, 0.45 * w if w > 0.0 else -0.25) * rig.rest_global("foot_r").basis)
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		rig.arm(side, _before(sx * (0.55 + 0.45 * k), -0.62, sx * 0.45 * swing), _elbow(side))
	rig.blend_from(from, 1.0 - k)


## lean = Rücken nach hinten (rad), feet = wie weit die Füße vor dem Becken stehen (m)
func _sit_chair(breath: float) -> void:
	var seat: float = d.get("seat", 0.44)
	var lean: float = d.get("lean", 0.1)
	var out: float = d.get("feet", 0.42)
	rig.set_pelvis(_l(Vector3(0.0, seat + 0.09 * _s, 0.0)), Basis(Vector3.RIGHT, -lean * 0.7))
	rig.bend_spine(Quaternion(Vector3.UP, 0.05 * sin(_t * 0.37)) * Quaternion(Vector3.RIGHT, -lean * 0.3 - 0.012 * breath + float(d.get("vor", 0.0)) + _bow))
	StandPose.relax_arms(rig)
	var crossed: bool = d.get("ueber", false)
	var hang := seat > 0.3 + 0.55 * _u * _s * 0.8               # Kinderbeine reichen nicht auf den Boden
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		var foot := Vector3(sx * 0.12, 0.085 * _s + float(d.get("boden", 0.0)), out + 0.06 * sin(_seed * 3.0 + sx))
		if hang:
			foot = Vector3(sx * 0.07, seat - 0.36 * _s * _u, 0.40 * _s * _u + 0.05 * sin(_t * 2.6 + sx * 1.6))
		if crossed and side == "r":
			foot = Vector3(0.17, seat - 0.05, out + 0.10)
		foot.y += _sole
		rig.leg(side, _l(foot), _l(Vector3(sx * 0.16, seat + 0.7, out + 0.8)))
		if not hang and not (crossed and side == "r"):
			_flat_foot(side, sx * 0.18)
	_rest_lap()


func _flat_foot(side: String, yaw: float) -> void:
	rig.set_end_basis("foot_" + side, Basis(Vector3.UP, yaw) * rig.rest_global("foot_" + side).basis)


## beine: "lang" ausgestreckt, "knie" angewinkelt, "schneider" gekreuzt; stuetz = Hände hinten auf dem Boden
func _sit_ground(breath: float) -> void:
	var beine: String = d.get("beine", "lang")
	var stuetz: bool = d.get("stuetz", false)
	var lean := 0.38 if stuetz else (-0.10 if beine == "schneider" else -0.20)
	rig.set_pelvis(Vector3(0.0, 0.105, 0.0), Basis(Vector3.RIGHT, -0.12 - maxf(lean, 0.0) * 0.6))
	rig.bend_spine(Quaternion(Vector3.UP, 0.06 * sin(_t * 0.31)) * Quaternion(Vector3.RIGHT, 0.12 - lean * 0.6 - 0.012 * breath + _bow))
	StandPose.relax_arms(rig)
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		var foot := Vector3(sx * 0.12, 0.09, 0.90 * _u)
		var knee := Vector3(sx * 0.2, 1.0, 0.5)
		if beine == "knie" or (beine == "halb" and side == "l"):
			foot = Vector3(sx * 0.13, 0.085, 0.47 * _u)
			knee = Vector3(sx * 0.25, 2.0, 0.6)
		elif beine == "schneider":
			foot = Vector3(-sx * 0.13, 0.075, (0.28 if side == "l" else 0.38) * _u)
			knee = Vector3(sx * 1.6, 0.35, 0.5)
		rig.leg(side, foot, knee)
		if beine == "knie" or (beine == "halb" and side == "l"):
			_flat_foot(side, sx * 0.15)
		elif beine == "lang" or beine == "halb":
			rig.set_end_basis("foot_" + side, Basis(Vector3.UP, sx * 0.35) * Basis(Vector3.RIGHT, -1.1) * rig.rest_global("foot_" + side).basis)
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		if stuetz:
			rig.arm(side, Vector3(sx * 0.27, 0.05, -0.36 * _u), Vector3(sx * 0.6, 0.4, -1.2))
			rig.rest_hand(side, Vector3(sx * 0.6, -0.1, -0.7), Vector3.DOWN, 0.08)
		elif beine == "knie":
			rig.arm(side, Vector3(sx * 0.10, 0.44 * _u, 0.44 * _u), Vector3(sx * 0.9, 0.3, 0.0))
			rig.rest_hand(side, Vector3(-sx * 0.7, -0.4, 0.5), Vector3(0.0, -0.4, -0.8), 0.25)
	if beine != "knie" and not stuetz:
		_rest_lap()


## Kante der Tischplatte vor der Hand (Skelettraum) oder INF; Höhe der Platte.
func _table_edge(side: String) -> float:
	return float((d["platte"] as Dictionary)[side]) / _s if d.has("platte") and d.get("pose", "stuhl") == "stuhl" else INF


func _table_top() -> float:
	return float((d["platte"] as Dictionary)["h"]) / _s


## Punkt für Hand oder Ding nie in oder unter die Platte: darüber mindestens room hoch.
func _above(p: Vector3, room: float) -> Vector3:
	var edge := _table_edge("l" if p.x > 0.0 else "r")
	if edge < INF:
		p.y = lerpf(p.y, maxf(p.y, _table_top() + room), smoothstep(edge - 0.12, edge - 0.03, p.z))
	return p


## Hände ruhen: am Tisch die Unterarme auf der Kante, sonst auf den Oberschenkeln.
func _rest_lap() -> void:
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		var edge := _table_edge(side)
		if edge < INF:
			var inward := 0.55 + 0.25 * sin(_seed * 5.0 + sx)
			rig.arm(side, Vector3(sx * 0.17, _table_top() + 0.030, edge + 0.085 + 0.03 * sin(_seed * 2.0 + sx * 1.4)),
				rig.global_pose("upperarm_" + side).origin + _chest() * Vector3(sx * 0.55, -0.6, -0.1))
			rig.rest_hand(side, Vector3(-sx * inward, -0.04, 1.0), Vector3.DOWN, 0.07)
			continue
		var hip := rig.global_pose("thigh_" + side).origin
		var knee := rig.global_pose("calf_" + side).origin
		var up := (Vector3.UP - (knee - hip).normalized() * (knee - hip).normalized().y).normalized()
		var at := hip.lerp(knee, 0.66) + up * 0.115
		rig.arm(side, at - (knee - hip).normalized() * 0.09, rig.global_pose("upperarm_" + side).origin + _chest() * Vector3(sx * 0.6, -0.4, -0.5))
		rig.rest_hand(side, (knee - hip).normalized() + Vector3(-sx * 0.25, 0.0, 0.0), -up, 0.16)


func _kneel(breath: float) -> void:
	var fwd := 0.45 if d.get("act", "") in ["buddeln", "bauen"] else 0.1
	rig.set_pelvis(Vector3(0.0, 0.27 * _u, 0.0), Basis(Vector3.RIGHT, 0.15))
	rig.bend_spine(Quaternion(Vector3.RIGHT, fwd + 0.02 * breath))
	StandPose.relax_arms(rig)
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		rig.leg(side, Vector3(sx * 0.10, 0.07, -0.10 * _u), Vector3(sx * 0.22, 0.12, 2.0))
		rig.set_end_basis("foot_" + side, Basis(Vector3.RIGHT, 1.25) * rig.rest_global("foot_" + side).basis)
	_rest_lap()


## Auf dem Rücken, Kopf nach -Z; ein Bein ab und zu angewinkelt, Hände je nach act
func _lie_back(breath: float) -> void:
	rig.set_pelvis(Vector3(0.0, 0.115, 0.0), Basis(Vector3.RIGHT, -PI * 0.5))
	rig.bend_spine(Quaternion(Vector3.RIGHT, 0.06 + 0.01 * breath))
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		var up := side == ("l" if fposmod(_seed, 2.0) < 1.0 else "r") and fposmod(_seed, 3.0) < 1.8
		var foot := Vector3(sx * 0.13, 0.085, 0.90 * _u) if not up else Vector3(sx * 0.13, 0.085, 0.52 * _u)
		rig.leg(side, foot, Vector3(sx * 0.22, 2.0, 0.5))
		if up:
			_flat_foot(side, 0.0)
		var sh := rig.global_pose("upperarm_" + side).origin
		if d.get("act", "") == "schlafen" and fposmod(_seed, 2.0) < 1.0:          # Hände unter dem Kopf
			rig.arm(side, rig.global_pose("head").origin + Vector3(sx * 0.07, -0.045, -0.06), sh + Vector3(sx * 0.9, 0.0, -0.35))
		else:
			rig.arm(side, Vector3(sx * 0.33, 0.07, sh.z + _a * 0.86), sh + Vector3(sx * 0.8, 0.25, 0.3))
			rig.rest_hand(side, Vector3(sx * 0.1, 0.0, 1.0), Vector3.DOWN, 0.15)


## Auf dem Bauch, Kopf nach +Z, auf die Ellbogen gestützt
func _lie_front(breath: float) -> void:
	rig.set_pelvis(Vector3(0.0, 0.125, 0.0), Basis(Vector3.RIGHT, PI * 0.5))
	rig.bend_spine(Quaternion(Vector3.RIGHT, -0.62 - 0.012 * breath))
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		var kick := smoothstep(0.2, 0.8, sin(_t * 0.22 + _seed + sx)) if d.get("kick", true) else 0.0
		var swing := 0.12 * sin(_t * 1.7 + sx)
		var foot := Vector3(sx * 0.12, 0.07, -0.90 * _u).lerp(Vector3(sx * 0.10, 0.44 * _u, -0.52 * _u + swing), kick)
		rig.leg(side, foot, Vector3(sx * 0.2, -1.2, -0.6))
		var sh := rig.global_pose("upperarm_" + side).origin
		rig.arm(side, Vector3(sx * 0.07, 0.10, sh.z + 0.30), Vector3(sx * 0.26, -0.6, sh.z + 0.02))
		rig.rest_hand(side, Vector3(-sx * 0.3, 0.05, 1.0), Vector3.DOWN, 0.15)


# ---------------------------------------------------------------- Tätigkeiten

## Punkt vor der Brust: x zur Mitte hin + = links, y über der Schulterhöhe, z nach vorne (Anteile der Armlänge)
func _before(x: float, y: float, z: float) -> Vector3:
	var mid := (rig.global_pose("upperarm_l").origin + rig.global_pose("upperarm_r").origin) * 0.5
	return mid + _chest() * (Vector3(x, y, z) * _a)


func _elbow(side: String) -> Vector3:
	var sx := 1.0 if side == "l" else -1.0
	return rig.global_pose("upperarm_" + side).origin + _chest() * Vector3(sx * 0.35, -0.6, -0.15)


## Ding mit der Hand halten: at = Griffpunkt, up = Achse des Dings (seine +Y), back = seine -Z-Seite bzw. Bildschirm/Seiten (Spiel -Z)
func _hold(side: String, prop: Node3D, at: Vector3, up: Vector3, front: Vector3, pole: Vector3, grip_off := Vector3.ZERO) -> void:
	var y := up.normalized()
	var z := (front - y * front.dot(y)).normalized()
	var b := Basis(y.cross(z), y, z)
	prop.transform = Transform3D(b.scaled_local(prop.scale), at)
	rig.grip(side, at + b * grip_off, y, pole)


# Essen und Trinken laufen als Bewegung ab: Oberkörper kommt entgegen, Hand hebt im Bogen, Schluck (erst am Mund kippen) bzw. Biss
# (kurz festhalten, abziehen), absetzen, kauen oder schlucken.
const UP := 1.15                     # s bis zum Mund
const DOWN := 1.25                   # s zurück
const SIP := 2.0                     # s am Glas
const BITE := 0.75                   # s am Brot

var _w := 0.0                        # Hand: 0 = Ruhe, 1 = am Mund
var _k := 0.0                        # Glas gekippt
var _tug := 0.0                      # Biss: abziehen
var _chew := 0.0                     # kaut (Stärke)
var _bow := 0.0                      # Oberkörper vor (rad)


static func _soft(a: float, b: float, x: float) -> float:
	var k := clampf((x - a) / (b - a), 0.0, 1.0)
	return k * k * k * (k * (k * 6.0 - 15.0) + 10.0)


## Stand der Bewegung für diesen Augenblick (vor der Haltung, der Oberkörper macht mit).
func _plan(act: String) -> void:
	_w = 0.0
	_k = 0.0
	_tug = 0.0
	_chew = 0.0
	_bow = 0.0
	_tilt = 0.0
	var sits: bool = d.get("pose", "") in ["stuhl", "boden"]
	if act.begins_with("trinken"):
		var p := fposmod(_t + _seed * 1.3, maxf(float(d.get("takt", 13.0)), 5.5))
		_w = _soft(0.0, UP, p) * (1.0 - _soft(UP + SIP, UP + SIP + DOWN, p))
		_k = _soft(UP - 0.15, UP + 0.45, p) * (1.0 - _soft(UP + SIP - 0.5, UP + SIP + 0.05, p))
		_chew = 0.35 * smoothstep(UP + 0.4, UP + 0.7, p) * (1.0 - smoothstep(UP + SIP, UP + SIP + 0.9, p))
		_tilt = 0.16 * _k
		_bow = 0.10 * _soft(-0.2, UP - 0.3, p) * (1.0 - _soft(UP - 0.1, UP + 0.6, p)) if sits else 0.0
	elif act == "essen":
		var p := fposmod(_t + _seed * 1.3, maxf(float(d.get("takt", 8.0)), 5.0))
		_w = _soft(0.0, UP, p) * (1.0 - _soft(UP + BITE, UP + BITE + DOWN, p))
		_tug = _soft(UP + BITE - 0.35, UP + BITE + 0.05, p)
		_chew = smoothstep(UP + BITE, UP + BITE + 0.4, p) * (1.0 - smoothstep(UP + BITE + 2.6, UP + BITE + 3.4, p))
		_tilt = -0.12 * _w * (1.0 - _tug)
		_bow = (0.17 if sits else 0.06) * _soft(-0.3, UP - 0.15, p) * (1.0 - _soft(UP + BITE - 0.2, UP + BITE + 0.9, p))


## Weg der Hand von a nach b: im Bogen vor dem Körper statt auf einer Geraden.
func _arc(a: Vector3, b: Vector3, w: float, sx: float) -> Vector3:
	var m := a.lerp(b, 0.45) + _chest() * Vector3(sx * 0.05, 0.02, 0.09)
	return a.lerp(m, w).lerp(m.lerp(b, w), w)


## Ruheplatz eines Dings, das auf base (m unter dem Griff) steht: auf dem Tisch, sonst auf dem Oberschenkel, im Stehen vor dem Bauch.
func _stand_at(hand: String, base: float) -> Vector3:
	var sx := 1.0 if hand == "l" else -1.0
	var edge := _table_edge(hand)
	if edge < INF:
		return Vector3(sx * 0.17, _table_top() + base + 0.002, edge + 0.13)
	if d.get("pose", "") in ["stuhl", "boden"]:
		var hip := rig.global_pose("thigh_" + hand).origin
		var knee := rig.global_pose("calf_" + hand).origin
		return hip.lerp(knee, 0.72) + Vector3(-sx * 0.01, 0.075 + base, 0.0)
	return _before(sx * 0.42, -0.52, 0.62)


## Glas, Dose, Eis: Ding hinstellen und die Hand herumlegen; off = Griff so weit unter dem Ursprung.
func _carry(side: String, prop: Node3D, at: Vector3, up: Vector3, front: Vector3, size: float, off := 0.0) -> void:
	var z := (front - up * front.dot(up)).normalized()
	prop.transform = Transform3D(Basis(up.cross(z), up, z).scaled_local(prop.scale), at)
	var sx := 1.0 if side == "l" else -1.0
	rig.grasp(side, at + up * off, up, size, _chest() * Vector3(-sx * 0.35, 0.0, 0.9).lerp(Vector3(-sx * 0.9, 0.1, 0.1), _w), _elbow(side))


var _focus := Vector3.INF            # Blickziel der Tätigkeit (Skelettraum)
var _tilt := 0.0

func _act(act: String, _delta: float) -> void:
	_focus = Vector3.INF
	var c := _chest()
	var hand: String = d.get("hand", "r")
	var sx := 1.0 if hand == "l" else -1.0
	match act:
		"trinken", "trinken_reden":
			var n: String = d.get("ding", "dose")
			var top: float = {"flasche": 0.13, "dose": 0.058, "becher": 0.055, "bier": 0.138, "limo": 0.137, "spritz": 0.158, "hugo": 0.068}[n] / minf(_s, 1.0)
			var base: float = {"flasche": 0.09, "dose": 0.06, "becher": 0.055}.get(n, AvaService.HALTEN.get(n, 0.08))
			var size: float = {"flasche": 0.032, "dose": 0.031, "becher": 0.031, "bier": 0.032, "limo": 0.030, "spritz": 0.012, "hugo": 0.031}[n]
			var hb := _head_basis()
			var up := (Vector3.UP * (1.0 - _k * 0.8) + hb * Vector3(0.0, 0.05, -0.95) * (0.10 * _w + 0.85 * _k)).normalized()
			var at := _arc(_stand_at(hand, base / minf(_s, 1.0)), _mouth() - up * top + c * Vector3(0.0, 0.0, 0.022 if n in ["dose", "becher"] else 0.0), _w, sx)
			_carry(hand, _prop(n), at, up, c * Vector3(0, 0, 1), size)
			if act == "trinken_reden":
				_talk("l" if hand == "r" else "r", 1.0 - _w)
		"essen":
			var n: String = d.get("ding", "brot")
			var prop := _prop(n)
			if n == "eis":
				var up := (Vector3.UP + c * Vector3(-sx * 0.10, 0.0, -0.55) * _w).normalized()
				var rest := _before(sx * 0.30, -0.42, 0.55)
				_carry(hand, prop, _arc(_above(rest, 0.09), _mouth() - up * 0.10 / minf(_s, 1.0) + c * Vector3(0, 0, 0.015 + 0.03 * _tug), _w, sx), up, c * Vector3(0, 0, 1), 0.014, -0.025)
				return
			# Brot und Stücke: hinten zwischen Fingern und Daumen, das freie Ende zeigt in Ruhe nach vorn innen, dann zum Mund
			var slice := n.ends_with("stueck")
			var reach := 0.125 if slice else 0.084           # Griff bis Spitze
			var thick := 0.016 if slice else 0.040
			var tip := (c * Vector3(-sx * 0.75, 0.05, 0.75)).slerp(c * Vector3(-sx * 0.50, 0.62, -0.62), _w).normalized()
			var n_up := (Vector3.UP + c * Vector3(0.0, 0.0, 0.8) * _w).normalized()
			n_up = (n_up - tip * n_up.dot(tip)).normalized()
			var rest := _before(sx * 0.34, -0.50, 0.55)
			var edge := _table_edge(hand)
			if edge < INF:
				rest = Vector3(sx * 0.17, _table_top() + 0.085, edge + 0.10)
			var grip_at := _arc(rest, _mouth() - tip * (reach + 0.05 * _tug - 0.012) - n_up * 0.004, _w, sx)
			var x := n_up.cross(tip)
			if slice:                                        # Spitze = +z, Rand hinten
				prop.transform = Transform3D(Basis(x, n_up, tip).scaled_local(prop.scale), grip_at + tip * 0.012 - n_up * 0.010)
			else:                                            # Brot liegt längs x
				prop.transform = Transform3D(Basis(tip, n_up, tip.cross(n_up)).scaled_local(prop.scale), grip_at + tip * 0.024 - n_up * 0.004)
			rig.pinch(hand, grip_at, tip, n_up, thick, _elbow(hand))
		"handy":
			var up_ := 0.10 if d.get("pose", "") == "ruecken" else 0.0
			var at := _before(sx * 0.12, -0.36 + up_, 0.80)
			if d.get("pose", "") == "bauch":
				at = _l(Vector3(sx * 0.02, 0.19, 0.0)) + Vector3(0.0, 0.0, rig.global_pose("upperarm_l").origin.z + 0.27)
			at = _above(at, 0.12)
			var eye := rig.global_pose("head").origin + _head_basis() * Vector3(0.0, 0.05, 0.1)
			var to_eye := (eye - at).normalized()
			var side_v := c * Vector3(1, 0, 0)
			var up := to_eye.cross(side_v).normalized()
			if up.dot(c * Vector3(0, 1, 0.6)) < 0.0:
				up = -up
			var phone := _prop("handy")
			phone.transform = Transform3D(Basis(up.cross(-to_eye), up, -to_eye).scaled_local(phone.scale), at)
			rig.arm(hand, at - up * 0.105 + side_v * sx * 0.030 - to_eye * 0.030, _elbow(hand))      # liegt auf den Fingern, Daumen am Rand
			rig.rest_hand(hand, up - side_v * sx * 0.35, to_eye, 0.30, 1.0)
			rig._thumb_to(hand, at + to_eye * 0.012 - up * 0.02 + side_v * sx * 0.030)
			_focus = at
			if d.get("tippen", true) and d.get("pose", "") != "bauch":
				var o := "l" if hand == "r" else "r"
				var tip := sin(_t * 7.0 + _seed) * 0.012 * smoothstep(-0.2, 0.3, sin(_t * 0.6))
				rig.arm(o, at - to_eye * -0.05 - up * (0.075 - tip) + side_v * -sx * 0.055, _elbow(o))
				rig.rest_hand(o, up * 0.7 + side_v * sx * 0.75, -to_eye, 0.45)
		"lesen":
			var at := _before(0.0, -0.36, 0.70)
			if d.get("pose", "") == "bauch":
				at = Vector3(0.0, 0.13, rig.global_pose("upperarm_l").origin.z + 0.36)
			elif d.get("pose", "") == "ruecken":
				at = _before(0.0, -0.05, 0.80)
			var eye := rig.global_pose("head").origin + _head_basis() * Vector3(0.0, 0.05, 0.1)
			var to_eye := (eye - at).normalized()
			var up := (c * Vector3(1, 0, 0)).cross(-to_eye).normalized()
			var turn := smoothstep(0.93, 0.96, fposmod(_t / 19.0 + _seed, 1.0)) * (1.0 - smoothstep(0.97, 1.0, fposmod(_t / 19.0 + _seed, 1.0)))
			var b := _prop("buch", d.get("buch", Color(0.72, 0.25, 0.2)))
			var z := -to_eye
			b.transform = Transform3D(Basis(up.cross(z), up, z).scaled_local(b.scale), at)
			for s: String in ["l", "r"]:
				var q := 1.0 if s == "l" else -1.0
				var side_v := c * Vector3(q, 0, 0)
				var p := at + side_v * 0.115 - up * 0.045 + z * 0.012
				if s == "r":
					p += (-side_v * 0.12 + to_eye * 0.07) * turn
				rig.grip(s, p, (up - side_v * 0.25).normalized(), _elbow(s))
			_focus = at + (c * Vector3(1, 0, 0)) * 0.05 * sin(_t * 0.9)
		"bar":
			_bar()
		"reden":
			_talk(hand, 1.0)
		"zeigen":
			var w := smoothstep(-0.1, 0.35, sin(_t * 0.5 + _seed))
			var from := rig.snapshot()
			var sh := rig.global_pose("upperarm_" + hand).origin
			var to := (rig.to_skel(d.get("look", global_position)) - sh).normalized()
			rig.arm(hand, sh + to * _a * 0.95, _elbow(hand))
			rig.rest_hand(hand, to, Vector3.DOWN, 0.3)
			rig.blend_from(from, 1.0 - w)
		"buddeln", "bauen":
			var p := sin(_t * (2.6 if act == "buddeln" else 1.4) + _seed)
			var q := cos(_t * (2.6 if act == "buddeln" else 1.4) + _seed)
			var reach := 0.62 * _u
			if act == "buddeln":
				var at := Vector3(sx * 0.10 + 0.05 * q, 0.24 + 0.09 * p, reach + 0.05 * q)
				_hold(hand, _prop("schaufel"), at, Vector3(0.0, 1.0, -0.45 + 0.35 * p), Vector3(0, 0, 1), _elbow(hand), Vector3(0, 0.08, 0))
				var o := "l" if hand == "r" else "r"
				rig.arm(o, Vector3(-sx * 0.17, 0.09, reach * 0.86), _elbow(o))
				rig.rest_hand(o, Vector3(sx * 0.2, -0.2, 1.0), Vector3.DOWN, 0.1)
			else:
				for s: String in ["l", "r"]:
					var k := 1.0 if s == "l" else -1.0
					rig.arm(s, Vector3(k * (0.13 + 0.02 * p), 0.20 + 0.03 * sin(_t * 1.9 + k), reach + 0.03 * q), _elbow(s))
					rig.rest_hand(s, Vector3(-k * 0.25, -0.35, 1.0), Vector3(-k, -0.2, 0.0), 0.25)
			_focus = Vector3(0.0, 0.1, reach + 0.1)
		"rad":                                       # hält ihr E-Bike am linken Lenkergriff (BeachGuests._beim_rad)
			if d.has("griff"):
				var g: Vector3 = d["griff"]
				g.y += global_position.y
				rig.grip("r", _l(global_transform.affine_inverse() * g), Vector3(1.0, 0.0, 0.0), _elbow("r"))
		"schieben":                                  # Kinderwagen: Griff 1,02 m hoch
			var y := 1.02 / _s
			for s: String in ["l", "r"]:
				var k := 1.0 if s == "l" else -1.0
				rig.grip(s, Vector3(k * 0.17, y, 0.44) / 1.0, Vector3(-k, 0, 0), _elbow(s))
		"brett":                                     # Brett unter dem Arm, Bindungen nach außen
			if not _props.has("brett"):
				var bd := BoardLibrary.make(d.get("board", 1))
				rig.skeleton.add_child(bd)
				_props["brett"] = bd
			var sway := 0.02 * sin(_cycle * TAU * 2.0)
			var hip := rig.global_pose("pelvis").origin
			var at := Vector3(hip.x + sx * 0.265, _u + 0.03 + sway * 0.4, 0.05)
			(_props["brett"] as Node3D).transform = Transform3D(Basis(Vector3.RIGHT, -0.10 + sway) * Basis(Vector3.BACK, -sx * PI * 0.5), at)
			rig.arm(hand, at + Vector3(sx * 0.075, -0.10, 0.0), rig.global_pose("upperarm_" + hand).origin + Vector3(sx * 0.7, -0.3, -0.5))
			rig.rest_hand(hand, Vector3(-sx * 0.25, -1.0, 0.1), Vector3(-sx, 0.0, 0.0), 0.35)
		"helm":                                      # Helm in der Hand am Gurt
			if not _props.has("helm"):
				var h := Helmet.new(d.get("hdesign", 1), Helmet.Strap.HANGING)
				rig.skeleton.add_child(h)
				_props["helm"] = h
			var h_at := rig.global_pose("middle_01_" + hand).origin
			(_props["helm"] as Node3D).transform = Transform3D(Basis(Vector3.UP, 0.5) * Basis(Vector3.RIGHT, PI), h_at + Vector3(0.0, -0.03, 0.02))
			_talk("l" if hand == "r" else "r", 1.0)
		"nuckeln":                                   # Baby: patscht mit den Händen
			for s: String in ["l", "r"]:
				var k := 1.0 if s == "l" else -1.0
				var p := sin(_t * 3.1 + k) * smoothstep(-0.2, 0.4, sin(_t * 0.7 + _seed))
				rig.arm(s, _before(k * 0.55, -0.55 + 0.16 * p, 0.60), _elbow(s))


## Barmann hinter dem Tresen (BeachParty; tresen = Höhe der Platte über seinem Boden): greift den Shaker, schüttelt ihn mit beiden Händen
## vor der Schulter und stellt ihn zurück, wischt dann mit dem Lappen, dazwischen plaudert er. Shaker und Lappen bleiben auf der Platte.
func _bar() -> void:
	for was: String in ["shaker", "lappen"]:
		if not _props.has(was):
			var n := BeachParty.bar_ding(was)
			rig.skeleton.add_child(n)
			_props[was] = n
	var p := fposmod(_t, 24.0)
	var c := _chest()
	var platte := float(d["tresen"]) - _sole
	# Shaker: hingreifen, heben, schütteln, abstellen, loslassen
	var fasst := _soft(0.5, 1.4, p) * (1.0 - _soft(8.6, 9.5, p))
	var hebt := _soft(1.4, 2.5, p) * (1.0 - _soft(7.3, 8.5, p))
	var schuettelt := _soft(2.4, 3.0, p) * (1.0 - _soft(6.6, 7.2, p))
	var achse := (Vector3.UP * (1.0 - hebt) + (c * Vector3(0.45, 0.62, 0.55)) * hebt).normalized()
	var at := _arc(Vector3(-0.20, platte + 0.112, 0.52), _before(-0.30, -0.10, 0.66), hebt, -1.0) + achse * 0.05 * schuettelt * sin(_t * 27.0)
	var x := achse.cross(Vector3.BACK).normalized()
	(_props["shaker"] as Node3D).transform = Transform3D(Basis(x, achse, x.cross(achse)), at)
	if fasst > 0.0:
		var from := rig.snapshot()
		rig.grasp("r", at - achse * 0.045, achse, 0.038, c * Vector3(0.6, 0.0, 0.8), _elbow("r"))
		rig.blend_from(from, 1.0 - fasst)
		if hebt > 0.0:                                # die linke Hand kommt oben auf die Haube
			from = rig.snapshot()
			rig.grasp("l", at + achse * 0.055, achse, 0.034, c * Vector3(-0.6, 0.0, 0.8), _elbow("l"))
			rig.blend_from(from, 1.0 - hebt)
	# Lappen: kreist auf der Platte
	var wischt := _soft(12.0, 13.0, p) * (1.0 - _soft(18.0, 19.0, p))
	var kreist := _soft(13.0, 13.8, p) * (1.0 - _soft(17.2, 18.0, p))
	var tuch := Vector3(0.24 - 0.10 * kreist * (1.0 - cos(_t * 1.1)) + 0.05 * kreist * sin(_t * 5.0), platte + 0.008, 0.52 + 0.05 * kreist * cos(_t * 5.0))
	(_props["lappen"] as Node3D).transform = Transform3D(Basis(Vector3.UP, 0.25 + 0.15 * kreist * sin(_t * 2.3)), tuch)
	if wischt > 0.0:
		rig.bend_spine(Quaternion(Vector3.RIGHT, 0.16 * wischt))
		var from := rig.snapshot()
		rig.arm("l", tuch + Vector3(0.02, 0.045, -0.07), _elbow("l"))
		rig.rest_hand("l", Vector3(-0.25, -0.05, 1.0), Vector3.DOWN, 0.06)
		rig.blend_from(from, 1.0 - wischt)
		_focus = tuch
	if p > 19.5 or p < 0.3 or (p > 9.6 and p < 11.8):
		_talk("r", (_soft(19.5, 20.3, p) * (1.0 - _soft(23.2, 24.0, p))) if p > 19.0 else _soft(9.6, 10.2, p) * (1.0 - _soft(11.2, 11.8, p)))


## Mit einer Hand reden, dazwischen Pausen.
func _talk(side: String, w: float) -> void:
	w *= smoothstep(-0.35, 0.15, sin(_t * 0.42 + _seed))
	if w <= 0.01:
		return
	var from := rig.snapshot()
	var sx := 1.0 if side == "l" else -1.0
	rig.arm(side, _above(_before(sx * (0.50 + 0.14 * sin(_t * 1.9)), -0.42 + 0.14 * sin(_t * 2.7), 0.62 + 0.10 * sin(_t * 1.4)), 0.07), _elbow(side))
	var c := _chest()
	rig.rest_hand(side, c * Vector3(-sx * 0.2, 0.35, 1.0), c * Vector3(-sx * 0.6, 0.7, 0.1), 0.24)
	rig.blend_from(from, 1.0 - w)


## Kopf: Tätigkeit, Gesprächspartner / See, ab und zu der Spieler, sonst umher.
func _gaze_step(delta: float) -> void:
	if d.get("act", "") == "schlafen":
		return
	var head := rig.global_pose("head").origin
	var c := _chest()
	var dir := c * Vector3(0.5 * sin(_t * 0.23 + _seed), -0.08, 1.0)
	if watch != Vector3.INF:
		dir = rig.to_skel(watch) - head
	elif _focus != Vector3.INF:
		dir = _focus - head
		if d.has("look") and fposmod(_t / 17.0 + _seed * 0.7, 1.0) > 0.78:         # schaut zwischendurch hoch
			dir = rig.to_skel(d["look"]) - head
	elif d.has("look"):
		dir = rig.to_skel(d["look"]) - head
		if fposmod(_t / 11.0 + _seed, 1.0) > 0.7:
			dir = c * Vector3(sin(_seed * 7.0 + floorf(_t / 11.0) * 2.4) * 0.8, -0.05, 1.0)
	dir = dir.normalized()
	if me != Vector3.INF:
		var to := rig.to_skel(me + Vector3(0.0, 1.55, 0.0)) - head
		var near := to.length() * _s < 3.2 and to.normalized().dot(c * Vector3(0, 0, 1)) > 0.05 and fposmod(_t / 9.0 + _seed, 1.0) < 0.5
		_see = move_toward(_see, 1.0 if near else 0.0, delta * 1.6)
		dir = dir.slerp(to.normalized(), smoothstep(0.0, 1.0, _see) * 0.9) if dir.dot(to.normalized()) > -0.95 else dir
	dir = (dir.lerp(c * Vector3(0.0, -0.05, 1.0), _w * 0.75) + c * Vector3.UP * _tilt).normalized()
	_gaze = dir if _gaze == Vector3.ZERO or delta <= 0.0 else _gaze.lerp(dir, 1.0 - exp(-4.5 * delta)).normalized()
	rig.look_at(head + _gaze * 3.0, 1.5)
	if _chew > 0.01:                                 # kauen, schlucken: ganz kleine Kopfbewegung
		rig.rotate_global("head", Quaternion(_chest() * Vector3.RIGHT, 0.016 * _chew * sin(_t * 9.5)) * Quaternion(Vector3.UP, 0.010 * _chew * sin(_t * 4.7)))
