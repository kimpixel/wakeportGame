class_name BoatFloat
extends Node
## Das rote Boot schwimmt auf der sichtbaren Wasserfläche: hebt sich, nickt und rollt mit Wind-, Heck- und Bootswellen (wie FloatDock,
## bei Flaute fast ruhig, im Gewitter kräftig). Swim rechnet die Lage, auch für das gefahrene Boot (BeachBoatRide).
## Als Knoten unter dem Liegeplatz (Beach) bewegt es das festgemachte Boot. NUR OPTIK: Ruhelage = Lage des Liegeplatzes, danach richten
## sich weiter der Erfolg "boot" (main.gd _check_boat) und die Kollision im Strand-Modus.

const RANGE := 130.0               # m: weiter weg liegt es still
const LAG := 6.0                   # 1/s: am Liegeplatz träger als in Fahrt
const RIM := [Vector3(0.0, 0.5, -2.0), Vector3(0.74, 0.34, -0.4), Vector3(-0.74, 0.34, -0.4), Vector3(0.7, 0.3, 1.8), Vector3(-0.7, 0.3, 1.8)]
const FREEBOARD := 0.07            # m: so viel Bordwand schaut überall mindestens heraus

static var _moored: Array[BoatFloat] = []

var boat: Node3D                   # festgemachtes Boot (Kind des Liegeplatzes, Ruhelage = Einheitslage)
var _swim := Swim.new()


## Boot am Liegeplatz schwimmen lassen; nicht für die Blender-Referenz und mit --docks-fest (Vergleich).
static func moor(at: Node3D, b: Node3D) -> void:
	_moored.clear()
	if BeachProps._exporting() or "--docks-fest" in OS.get_cmdline_user_args():
		return
	var f := BoatFloat.new()
	f.name = "Schwimmt"
	f.boat = b
	at.add_child(f)
	_moored.append(f)


## In Ruhelage (bevor die Kollision des Strands aus den Netzen gebaut wird).
static func still() -> void:
	for f in _moored:
		if is_instance_valid(f):
			f.boat.transform = Transform3D.IDENTITY


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var rest := (get_parent() as Node3D).global_transform
	if cam == null or not boat.is_visible_in_tree() or cam.global_position.distance_to(rest.origin) > RANGE:
		return
	boat.global_transform = _swim.step(rest, delta, LAG)


class Swim:
	var _y := NAN                  # Höhe und Neigung der Wasserfläche, weich
	var _slope := Vector2.ZERO
	var _lift := 0.0

	func restart() -> void:
		_y = NAN
		_slope = Vector2.ZERO
		_lift = 0.0

	## Lage auf dem Wasser. rest = Lage bei glattem Wasser (Bug nach lokal -Z), lag = 1/s, tip = nicken und rollen dazu.
	func step(rest: Transform3D, delta: float, lag: float, tip := Vector2.ZERO) -> Transform3D:
		var water := BeachSups.water
		if not is_instance_valid(water):
			return rest
		var f := -rest.basis.z
		var r := rest.basis.x
		var o := rest.origin
		var bow := water.visible_height_at(o.x + f.x * 1.4, o.z + f.z * 1.4)
		var stern := water.visible_height_at(o.x - f.x * 1.4, o.z - f.z * 1.4)
		var right := water.visible_height_at(o.x + r.x * 0.6, o.z + r.z * 0.6)
		var left := water.visible_height_at(o.x - r.x * 0.6, o.z - r.z * 0.6)
		var y := (bow + stern + right + left) * 0.25
		var slope := Vector2(clampf((bow - stern) / 2.8, -0.3, 0.3), clampf((right - left) / 1.2, -0.3, 0.3) * 0.7)
		var w := 1.0 if is_nan(_y) or delta <= 0.0 else 1.0 - exp(-lag * delta)
		_y = y if is_nan(_y) else lerpf(_y, y, w)
		_slope = _slope.lerp(slope, w)
		rest.origin.y += _y
		rest.basis = rest.basis * Basis(Vector3.RIGHT, _slope.x + tip.x) * Basis(Vector3.BACK, _slope.y + tip.y)
		# Hohe Wellen schwappen nicht über die Bordkante: dann hebt es sich schneller, als es träge folgen würde
		var need := 0.0
		for p: Vector3 in RIM:
			var q := rest * p
			need = maxf(need, water.visible_height_at(q.x, q.z) + FREEBOARD - q.y)
		_lift = lerpf(_lift, need, 1.0 - exp(-(14.0 if need > _lift else 2.0) * delta))
		rest.origin.y += _lift
		return rest
