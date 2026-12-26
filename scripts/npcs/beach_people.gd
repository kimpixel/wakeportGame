class_name BeachPeople
extends Node3D
## TEST: vier Figuren am Strand (nur im Strand-Modus, BeachWalk baut sie in enter() auf und in leave() wieder ab):
## Schnelli rennt barfuß über den Sand, Ava spaziert, Cliff erklärt Flippy etwas. In der Nähe steht der Name über dem Kopf.
## Modelle: assets/characters/npc/NAME.glb (MakeHuman-Skelett wie der Fahrer, eigene Größe), Gehen/Rennen aus dem Clip von BeachWalk.

const DIR := "res://assets/characters/npc/"
## Wege und Plätze in Hauskoordinaten des Shops (BeachWalk.house); face = Punkt, zu dem man steht
const PEOPLE := [
	{"id": "schnelli", "name": "Schnelli", "scale": 1.05, "speed": 3.6, "way": [Vector2(-5, -8.3), Vector2(1, -8.5), Vector2(6, -8.6), Vector2(6.3, -10.4), Vector2(1, -10.7), Vector2(-5, -10.4)], "wait": Vector2(1.5, 4.0), "every": 5},
	{"id": "ava", "name": "Ava", "scale": 1.04, "speed": 1.25, "way": [Vector2(13, -11.3), Vector2(3, -12.0), Vector2(-7, -12.6), Vector2(3, -11.7)], "wait": Vector2(4.0, 9.0), "every": 1},
	{"id": "cliff", "name": "Cliff", "scale": 1.0, "at": Vector2(4.0, -5.0), "face": Vector2(5.3, -5.5), "lift": 0.016},
	{"id": "flippy", "name": "Flippy", "scale": 1.0, "at": Vector2(5.3, -5.5), "face": Vector2(4.0, -5.0)},
]
const NAME_DIST := 7.0               # m, ab hier steht der Name über dem Kopf
const LOOK_DIST := 5.0               # m, ab hier schauen sie den Spieler an

var walk: BeachWalk
var ref_hip := 1.0                   # Beckenhöhe des Fahrers, zu der der Geh-Clip gehört
var _all: Array[Dictionary] = []


func setup(w: BeachWalk, hip: float) -> void:
	walk = w
	ref_hip = hip
	for d: Dictionary in PEOPLE:
		var path: String = DIR + d["id"] + ".glb"
		if not ResourceLoader.exists(path):
			continue
		var fig := AnimatableBody3D.new()
		fig.sync_to_physics = false
		fig.collision_layer = BeachWalk.LAYER
		fig.collision_mask = 0
		add_child(fig)
		var model: Node3D = (load(path) as PackedScene).instantiate()
		model.scale = Vector3.ONE * float(d["scale"])
		model.position.y = d.get("lift", 0.0)
		fig.add_child(model)
		var rig := HumanRig.new(HumanRig.find_skeleton(model))
		var tall: float = (rig.rest_global("head").origin.y + 0.2) * float(d["scale"])
		var cap := CapsuleShape3D.new()
		cap.radius = 0.22
		cap.height = tall
		var col := CollisionShape3D.new()
		col.shape = cap
		col.position.y = tall * 0.5
		fig.add_child(col)
		var tag := Label3D.new()
		tag.text = d["name"]
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.font_size = 48
		tag.pixel_size = 0.0022
		tag.outline_size = 12
		tag.position.y = tall + 0.2
		fig.add_child(tag)
		var at: Vector2 = d["at"] if d.has("at") else (d["way"] as Array)[0]
		var p := BeachWalk.house(at.x, at.y)
		fig.position = Vector3(p.x, walk._floor_at(p.x, p.y), p.y)
		var to: Vector2 = d["face"] if d.has("face") else (d["way"] as Array)[1]
		var q := BeachWalk.house(to.x, to.y) - p
		fig.rotation.y = atan2(q.x, q.y)
		var cloth := ClothSim.new(rig, model)
		_all.append({"cloth": cloth, "d": d, "fig": fig, "rig": rig, "tag": tag, "next": 1, "v": 0.0, "cycle": randf(), "wait": 0.0, "t": randf() * 20.0,
			"look": 0.0, "k": rig.rest_global("pelvis").origin.y / ref_hip,
			"arm": rig.rest_global("upperarm_l").origin.distance_to(rig.rest_global("lowerarm_l").origin) + rig.rest_global("lowerarm_l").origin.distance_to(rig.rest_global("hand_l").origin)})


func _process(delta: float) -> void:
	if walk == null or walk._body == null:
		return
	var me := walk._body.position
	for s: Dictionary in _all:
		s["t"] += delta
		if s["d"].has("way"):
			_go(s, delta, me)
		var fig: Node3D = s["fig"]
		var dist := fig.position.distance_to(me)
		var tag: Label3D = s["tag"]
		tag.visible = dist < NAME_DIST
		tag.modulate.a = clampf((NAME_DIST - dist) * 1.5, 0.0, 1.0)
		tag.outline_modulate.a = tag.modulate.a * 0.6
		_pose(s, delta, me, dist)
		(s["cloth"] as ClothSim).step(delta, dist)


## Den Weg entlang (im Kreis), an manchen Punkten kurz stehen; wer im Weg steht, wird nicht umgerannt.
func _go(s: Dictionary, delta: float, me: Vector3) -> void:
	var d: Dictionary = s["d"]
	var fig: Node3D = s["fig"]
	var way: Array = d["way"]
	var goal := BeachWalk.house(way[s["next"]].x, way[s["next"]].y)
	var to := goal - Vector2(fig.position.x, fig.position.z)
	var want: float = d["speed"]
	s["wait"] -= delta
	var ahead := Vector2(sin(fig.rotation.y), cos(fig.rotation.y))
	var gap := Vector2(me.x - fig.position.x, me.z - fig.position.z)
	if s["wait"] > 0.0 or (gap.length() < 0.8 + 0.35 * float(s["v"]) and gap.normalized().dot(ahead) > 0.3):
		want = 0.0
	elif to.length() < 0.7:
		if int(s["next"]) % int(d["every"]) == 0:
			s["wait"] = randf_range(d["wait"].x, d["wait"].y)
		s["next"] = (int(s["next"]) + 1) % way.size()
		return
	s["v"] = move_toward(s["v"], want, delta * (4.0 if want > 0.0 else 7.0))
	if s["v"] > 0.05:
		fig.rotation.y = lerp_angle(fig.rotation.y, atan2(to.x, to.y), 1.0 - exp(-3.5 * delta))
		ahead = Vector2(sin(fig.rotation.y), cos(fig.rotation.y))
		var p := Vector2(fig.position.x, fig.position.z) + ahead * float(s["v"]) * delta
		fig.position = Vector3(p.x, lerpf(fig.position.y, walk._floor_at(p.x, p.y), 1.0 - exp(-14.0 * delta)), p.y)


func _pose(s: Dictionary, delta: float, me: Vector3, dist: float) -> void:
	var rig: HumanRig = s["rig"]
	var id: String = s["d"]["id"]
	var t: float = s["t"]
	var arm: float = s["arm"]
	var k: float = s["k"]
	rig.begin()
	var hip := rig.rest_global("pelvis").origin
	var sway := sin(t * 0.55)
	rig.set_pelvis(hip + Vector3(sway * 0.018, -0.018 * k, 0.0), Basis(Vector3.UP, sway * 0.05) * Basis(Vector3.BACK, sway * 0.025))
	rig.bend_spine(Quaternion(Vector3.RIGHT, 0.03 + 0.012 * sin(t * 1.7)))
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		var foot := rig.rest_global("foot_" + side).origin
		foot.x *= 0.72
		foot.z += 0.03 * sx
		rig.leg(side, foot, foot + Vector3(sx * 0.12, 0.5, 1.0))
		var sh := rig.global_pose("upperarm_" + side).origin
		var hand := sh + Vector3(sx * 0.09, -arm * 0.965, 0.05)
		var elbow := sh + Vector3(sx * 0.25, -0.25, -0.5)
		if (id == "flippy" and side == "l") or (id == "cliff" and side == "l"):       # Hand in die Hüfte
			hand = rig.global_pose("pelvis").origin + Vector3(sx * 0.20, 0.07, 0.03)
			elbow = sh + Vector3(sx * 0.8, -0.25, -0.25)
		elif id == "cliff":           # erklärt mit der rechten Hand, dazwischen Pausen
			var talk := smoothstep(-0.25, 0.25, sin(t * 0.45))
			var show := sh + Vector3(sx * (0.02 + 0.10 * sin(t * 2.1)), -arm * (0.42 + 0.10 * sin(t * 2.9)), arm * (0.62 + 0.08 * sin(t * 1.7)))
			hand = hand.lerp(show, talk)
		rig.arm(side, hand, elbow)
	if s["v"] > 0.02:
		var run := smoothstep(1.7, 3.4, float(s["v"]))
		s["cycle"] = BeachWalk.gait_pose(rig, s["cycle"], delta * float(s["v"]) / (float(s["d"]["scale"]) * k), run, clampf(float(s["v"]) / 0.8, 0.0, 1.0), k)
	# Blick: zum Spieler, wenn er nah ist und nicht im Rücken steht, sonst geradeaus bzw. zum Gegenüber
	var fig: Node3D = s["fig"]
	var head := rig.global_pose("head").origin
	var eye := rig.to_skel(me + Vector3(0.0, 1.6, 0.0))
	var see := dist < LOOK_DIST and (eye - head).normalized().z > -0.1
	s["look"] = move_toward(s["look"], 1.0 if see else 0.0, delta * 1.8)
	var nod := 0.04 * sin(t * 3.1) * smoothstep(0.3, 0.8, sin(t * 0.8)) if id == "flippy" else 0.0
	var front := head + Vector3(0.12 * sin(t * 0.31), 0.02 + nod * 3.0, 1.5)
	var w := smoothstep(0.0, 1.0, float(s["look"]))
	rig.look_at(head + (front - head).normalized().lerp((eye - head).normalized(), w) * 2.0, 1.0)
