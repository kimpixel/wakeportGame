class_name ClipFigure
extends Node3D
## Nebenfigur mit fertigen Animations-Clips (KI-Modell, gerigged mit Meshy, UE5-Skelett), statt Posen per IK.
## Erste Figur: „Beachcock“ (assets/characters/beachcock_clips.glb) wartet auf dem T2-Startsteg: steht meist ruhig,
## schaut sich um, redet, winkt ab und zu; bei einem großen Trick des Spielers (ab Sfx.CHEER_MIN) jubelt er.
## Der Knoten steht auf dem Boden, das Modell schaut nach lokal +Z.

const MODEL := "res://assets/characters/beachcock_clips.glb"
const HEIGHT := 1.97                 # Zielgröße mit Helm (m) wie der Spieler-Fahrer; das Modell wird beim Laden darauf skaliert
## Modell schmaler machen (Breite, Tiefe): Meshy-Figur war im Verhältnis zur Größe ca. 12 % breiter und an
## Bauch/Hüfte 15–30 % tiefer als der Spieler-Fahrer (gemessen an den Rumpf-Querschnitten), wirkte klobig
const SLIM := Vector2(0.88, 0.85)
const BLEND := 0.35                  # Überblendzeit zwischen Clips (s)
## Ruhe-Clips mit Gewicht (wie oft); dazwischen immer wieder „idle“
const IDLE_MIX := {"idle": 5.0, "idle2": 2.0, "umschauen": 2.0, "reden": 1.0, "winken": 0.5}
const BOARD_X := -0.52               # Brett steht so weit rechts neben ihm (lokal -X)
const CHEER_BIG := 2000             # ab so vielen Punkten beide Hände hoch, sonst normaler Jubel
const TURN_MAX := 0.9                # so weit (rad) dreht er sich höchstens aus der Grundrichtung zum Spieler

var watch: Node3D                    # der Spieler (dreht sich langsam zu ihm)
var board_design := 1

var _anim: AnimationPlayer
var _fig: Node3D
var _left := 0.0                     # Restzeit des laufenden Clips
var _cheering := false
var _base_yaw := 0.0               # Grundrichtung (Platz am Steg)
var _yaw_set := false


func setup(model := MODEL) -> bool:
	if not ResourceLoader.exists(model):
		return false
	_fig = (load(model) as PackedScene).instantiate()
	add_child(_fig)
	_anim = _find_player(_fig)
	if _anim == null or not _anim.has_animation("idle"):
		return false
	_fit_height()
	# Brett hochkant neben der rechten Hand (rechts = lokal -X), Bindungen nach vorne – wie beim wartenden Fahrer
	var b := BoardLibrary.make(board_design)
	b.transform = Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, -PI * 0.5),
		Vector3(BOARD_X, Wakeboard.LENGTH * 0.5 + 0.01, 0.1))
	add_child(b)
	# nach der Animation: Schultern locker (die Clips ziehen sie zu hoch) und rechte Hand oben am Brett
	var skel := _fig.find_children("*", "Skeleton3D", true, false)
	if not skel.is_empty():
		var relax := ShoulderRelax.new()
		relax.figure = self
		relax.hold_hand = Vector3(BOARD_X + 0.06, 1.08, 0.1)
		relax.hold_pole = Vector3(-0.45, 0.2, -0.6)
		(skel[0] as Skeleton3D).add_child(relax)
	for n in _anim.get_animation_list():
		_anim.get_animation(n).loop_mode = Animation.LOOP_NONE
	_anim.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
	_play("idle", randf_range(2.0, 5.0))
	return true


## Jubeln (Signal Rider.trick_landed): erst ab Sfx.CHEER_MIN Punkten.
func on_trick(_name: String, points: int) -> void:
	if _anim == null or points < Sfx.CHEER_MIN or _cheering:
		return
	_cheering = true
	_play("jubel_hoch" if points >= CHEER_BIG else "jubel")


func _process(delta: float) -> void:
	if _anim == null:
		return
	_left -= delta
	if _left <= 0.0:
		_cheering = false
		if _anim.current_animation == "idle":
			_play(_pick())
		else:
			_play("idle", randf_range(3.0, 7.0))
	# langsam zum Spieler drehen (nur um die Hochachse, höchstens ein Stück aus der Grundrichtung)
	if not _yaw_set:
		_base_yaw = rotation.y
		_yaw_set = true
	if watch:
		var d := watch.global_position - global_position
		if Vector2(d.x, d.z).length() > 1.0:
			var want := _base_yaw + clampf(angle_difference(_base_yaw, atan2(d.x, d.z)), -TURN_MAX, TURN_MAX)
			rotation.y = lerp_angle(rotation.y, want, minf(delta * 0.4, 1.0))


func _pick() -> String:
	var sum := 0.0
	for k: String in IDLE_MIX:
		sum += float(IDLE_MIX[k])
	var r := randf() * sum
	for k: String in IDLE_MIX:
		r -= float(IDLE_MIX[k])
		if r <= 0.0 and k != "idle":
			return k
	return "umschauen"


## Clip abspielen; Dauer = Clip-Länge, bei der Schleife „idle“ die angegebene Zeit.
func _play(clip: String, hold := 0.0) -> void:
	if not _anim.has_animation(clip):
		clip = "idle"
	_anim.play(clip, BLEND)
	_left = hold if hold > 0.0 else _anim.get_animation(clip).length - BLEND


## Modell auf HEIGHT skalieren und auf den Boden stellen (Meshy liefert keine feste Größe).
func _fit_height() -> void:
	var box := AABB()
	var first := true
	for mi in _fig.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var a := (global_transform.affine_inverse() * m.global_transform) * m.get_aabb()
		box = a if first else box.merge(a)
		first = false
	if first or box.size.y < 0.01:
		return
	var s := HEIGHT / box.size.y
	_fig.scale = Vector3(s * SLIM.x, s, s * SLIM.y)
	_fig.position.y = -box.position.y * s


## Test-Ausgabe: Skalierung und Kopfhöhe (m über dem Boden).
func debug_size() -> String:
	var sk := _fig.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var h := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("head")).origin
	return "%.3f kopf %.2f m" % [_fig.scale.y, h.y - global_position.y]


static func _find_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var p := _find_player(c)
		if p:
			return p
	return null
