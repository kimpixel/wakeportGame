class_name SupPaddler
extends Node3D
## Zwei Gäste paddeln bäuchlings mit den Händen auf Leih-SUPs um den Schwimmsteg (nur Strand-Modus, gebaut von BeachGuests):
## rote Leihweste, ruhige Runde auf der Seite zum Schuppen. Nur Optik, das Brett folgt der sichtbaren Wasserfläche.

const PATH := [Vector2(-20.5, 15.5), Vector2(-14.0, 14.5), Vector2(-9.5, 16.5), Vector2(-8.5, 21.5), Vector2(-10.0, 27.0),
	Vector2(-14.5, 29.0), Vector2(-18.0, 25.5), Vector2(-20.0, 20.0)]      # RUNDE in tools/strand/build_sup.py, mind. 2,3 m Wasser
const SPEED := 0.55                # m/s
const STROKE := 2.5                # s je Armzug
const RANGE := 90.0                # m: weiter weg bleibt die Haltung stehen
const DECK := 0.11                 # m: Oberseite des Bretts über dem Wasser
const LIE := 0.15                  # m: Rücken-Bauch-Achse über dem Brett (Brustkorb und Weste)
const VEST := {"body": Color(0.60, 0.06, 0.05), "yoke_from": 9.0, "front_seams": false, "trim": Color(0.05, 0.05, 0.05), "lining": Color(0.06, 0.06, 0.07)}

var _rig: HumanRig
var _u := 0.0                      # Stelle auf der Runde (Stützpunkte)
var _t := 0.0


func setup(i: int) -> bool:
	var path: String = BeachGuest.DIR + ["guest_f4", "guest_m4"][i % 2] + ".glb"
	var boards := BeachProps.load_meshes("sup")
	if not ResourceLoader.exists(path) or not boards.has("sup"):
		return false
	var fig: Node3D = (load(path) as PackedScene).instantiate()
	fig.rotation.x = PI * 0.5                # bäuchlings: Kopf nach +Z, Gesicht nach unten
	fig.position = Vector3(0.0, DECK + LIE, -1.05)
	add_child(fig)
	_rig = HumanRig.new(HumanRig.find_skeleton(fig))
	_rig.relax = 0.6
	var look := RiderLook.new()
	look.vest_over = true
	look.vest_own = VEST
	look.vest_color = [BeachGuests.WEISS, BeachGuests.SCHWARZ][i % 2]
	look.shorts_color = [BeachGuests.TUERKIS, BeachGuests.BLAU][i % 2]
	look.dress(fig)
	Fabric.dress(look)
	for mi: MeshInstance3D in fig.find_children("*", "MeshInstance3D", true, false):
		var part := String(mi.name).to_lower()
		if "low-poly" in part or "eyelash" in part or "eyebrow" in part or "teeth" in part or "tongue" in part:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 22.0
		elif "body" in part:
			mi.set_surface_override_material(0, BeachGuest._skin(mi.mesh.surface_get_material(0), Color(1.0, 0.89, 0.80)))
	var board := MeshInstance3D.new()
	board.mesh = boards["sup"]
	board.rotation.y = PI                    # Nase nach +Z wie die Figur
	add_child(board)
	_u = i * PATH.size() * 0.5
	_t = i * 1.1
	_move(0.0)
	_pose()
	return true


## Gleichmäßige kubische B-Spline durch die Runde (geschlossen).
static func at(u: float) -> Vector2:
	var n := PATH.size()
	var i := int(u)
	var t := u - i
	var a: Vector2 = PATH[posmod(i - 1, n)]
	var b: Vector2 = PATH[i % n]
	var c: Vector2 = PATH[(i + 1) % n]
	var d: Vector2 = PATH[(i + 2) % n]
	return (a * pow(1.0 - t, 3.0) + b * (3.0 * t * t * t - 6.0 * t * t + 4.0) + c * (-3.0 * t * t * t + 3.0 * t * t + 3.0 * t + 1.0) + d * t * t * t) / 6.0


func _move(delta: float) -> void:
	var p := at(_u)
	var ahead := at(fposmod(_u + 0.02, PATH.size()))
	_u = fposmod(_u + SPEED * delta * 0.02 / maxf(ahead.distance_to(p), 0.001), PATH.size())
	var yaw := atan2(ahead.x - p.x, ahead.y - p.y)
	var rest := Transform3D(Basis(Vector3.UP, yaw + PI), Vector3(p.x, 0.0, p.y))
	if BeachSups.water:
		rest = BeachSups.float_on(rest)
	transform = rest * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _rig == null:
		return
	_t += delta
	_move(delta)
	var cam := get_viewport().get_camera_3d()
	if cam and (cam.global_position.distance_to(global_position) > RANGE or not cam.is_position_in_frustum(global_position)):
		return
	_pose()


func _pose() -> void:
	_rig.begin()
	var ph := TAU * _t / (STROKE * 2.0)
	# Brust etwas angehoben, Schultern rollen zum ziehenden Arm; Beine gestreckt, Füße lang
	_rig.bend_spine(Quaternion(Vector3.RIGHT, -0.30) * Quaternion(Vector3.UP, 0.10 * sin(ph)))
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		var foot := _rig.rest_global("foot_" + side).origin
		_rig.leg(side, foot + Vector3(sx * 0.02, 0.0, -0.02), foot + Vector3(sx * 0.05, 0.5, 1.0))
		_rig.rotate_global("foot_" + side, Quaternion(Vector3.RIGHT, 1.15))
		var t := fposmod(ph + (0.0 if sx > 0.0 else PI), TAU) / TAU
		var sh := global_transform.affine_inverse() * (_rig.skeleton.global_transform * _rig.global_pose("upperarm_" + side).origin)
		var hand := Vector3.ZERO
		if t < 0.55:                         # Zug durchs Wasser neben dem Brett nach hinten
			var u := smoothstep(0.0, 1.0, t / 0.55)
			hand = Vector3(sx * (0.40 + 0.08 * sin(PI * u)), 0.02 - 0.17 * sin(PI * u), sh.z + lerpf(0.42, -0.34, u))
		else:                                # knapp über dem Wasser wieder nach vorne
			var u := smoothstep(0.0, 1.0, (t - 0.55) / 0.45)
			hand = Vector3(sx * (0.40 + 0.14 * sin(PI * u)), 0.02 + 0.20 * sin(PI * u), sh.z + lerpf(-0.34, 0.42, u))
		_rig.arm(side, _rig.to_skel(global_transform * hand), _rig.to_skel(global_transform * (sh + Vector3(sx * 0.7, 0.35, -0.15))))
	_rig.look_at(_rig.to_skel(global_transform * Vector3(0.0, 0.7, 6.0)), 1.0)
