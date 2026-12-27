class_name ShopTv
extends Node3D
## Fernseher im Shop (nur Strand-Modus): Live-Bild der Drohne, die im Wechsel den Fahrern auf Terminal 1 und Terminal 2 folgt.
## Videos aus dem Netz (YouTube, Vimeo, Instagram) kann Godot nicht abspielen, dafür bräuchte es einen Browser im Spiel.
## Gerechnet wird nur, wenn man im Shop vor dem Gerät steht, klein und nur jedes zweite Bild; Grafik Niedrig zeigt das feste Bild aus dem Modell.

const RES := Vector2i(448, 252)
const SIZE := Vector2(1.12, 0.63)        # m, wie im Bauskript (build_shop_innen.py, links())
const SPOT := Vector3(0.42, 1.86, 4.05)  # u, Höhe, w
const TURN := 14.0                       # Grad, zum Raum gedreht
const SEE := 7.5                         # m, so nah muss die Kamera sein
const CUT := 14.0                        # s je Fahrer

var riders: Array[Rider] = []
var names: Array[String] = []            # "Terminal 1", "Terminal 2" (bleibt in allen Sprachen gleich)

var _vp: SubViewport
var _cam: Camera3D
var _tag: Label
var _screen: MeshInstance3D
var _front := Vector3.ZERO
var _now := 0
var _t := 0.0
var _from := Vector3.ZERO
var _look := Vector3.ZERO
var _on := false
var _frame := 0


func _ready() -> void:
	_vp = SubViewport.new()
	_vp.size = RES
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_cam = Camera3D.new()
	_cam.near = 0.2
	_cam.far = 900.0
	_cam.fov = 34.0
	_cam.current = true
	_vp.add_child(_cam)
	_tag = Label.new()
	_tag.position = Vector2(14, 8)
	_tag.add_theme_font_size_override("font_size", 17)
	_tag.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_tag.add_theme_constant_override("outline_size", 5)
	_vp.add_child(_tag)
	var a := deg_to_rad(TURN)
	_front = BeachWalk.house_dir(cos(a), -sin(a))
	var quad := QuadMesh.new()
	quad.size = SIZE
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = _vp.get_texture()
	mat.albedo_color = Color(0.92, 0.92, 0.92)
	_screen = MeshInstance3D.new()
	_screen.mesh = quad
	_screen.material_override = mat
	_screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_screen.transform = Transform3D(Basis.looking_at(-_front, Vector3.UP), ShopInside.at(SPOT.x, SPOT.y, SPOT.z) + _front * 0.006)
	_screen.visible = false
	add_child(_screen)


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var on := false
	if cam and is_visible_in_tree() and not riders.is_empty():
		var d := cam.global_position - _screen.global_position
		on = d.length() < SEE and d.dot(_front) > 0.0 and cam.is_position_in_frustum(_screen.global_position)
	if not on:
		_on = false
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	_t += delta
	if _t > CUT:
		_t = 0.0
		_now += 1
		_on = false
	_fly(riders[_now % riders.size()], delta, not _on)
	_on = true
	_screen.visible = true
	_frame += 1
	if _frame % 2 == 0:
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


## Drohne schräg vor dem Fahrer, seitlich versetzt und etwas über ihm; schwebt weich hinterher.
func _fly(r: Rider, delta: float, snap: bool) -> void:
	_tag.text = "LIVE  –  " + names[_now % names.size()]
	var body := r.visual_position()
	var dir := Vector3(r.vel.x, 0.0, r.vel.z)
	dir = dir.normalized() if dir.length() > 1.5 else r.forward()
	var side := dir.cross(Vector3.UP) * (1.0 if (_now / 2) % 2 == 0 else -1.0)
	var want := body + dir * 5.0 + side * 3.6
	want.y = maxf(body.y * 0.6 + 2.0, 1.4)
	var look := body + Vector3.UP * 0.8
	_from = want if snap else _from.lerp(want + r.vel * 0.3, 1.0 - exp(-3.0 * delta))
	_look = look if snap else _look.lerp(look + r.vel * 0.08, 1.0 - exp(-12.0 * delta))
	if _from.distance_to(_look) < 0.5:
		return
	_cam.global_transform = Transform3D(Basis.looking_at(_look - _from, Vector3.UP), _from)
