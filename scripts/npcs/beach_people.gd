class_name BeachPeople
extends Node3D
## Figuren am Strand (nur im Strand-Modus, BeachWalk baut sie in enter() auf und in leave() wieder ab):
## Schnelli rennt barfuß über den Sand, Ava bedient (AvaService), Cliff erklärt Flippy etwas. Kein Name über dem Kopf (Nutzervorgabe).
## Modelle: assets/characters/npc/NAME.glb (MakeHuman-Skelett wie der Fahrer, eigene Größe), Gehen/Rennen aus dem Clip von BeachWalk.

const DIR := "res://assets/characters/npc/"
## Neue Figur: Modell bauen (tools/character/npc/ANLEITUNG.md) und hier eintragen. Wege und Plätze in Hauskoordinaten des Shops (BeachWalk.house).
## Läuft: way = Punkte im Kreis, speed in m/s (bis ca. 1,7 Gehen, ab ca. 3,4 Rennen), an jedem every-ten Punkt wait Sekunden Pause.
## Steht: at = Platz, face = Punkt, zu dem man schaut; hip = linke Hand in der Hüfte, talk = erklärt mit der rechten Hand, nod = nickt zu.
## bump = s bis zum nächsten Fistbump (sonst FistBump.PAUSE); Schnelli: 0, der findet das einfach geil.
## service = Bedienung: Weg, Speisen und Arme macht AvaService. scale = Größe, lift = Höhe über dem Boden (Schlappen).
const PEOPLE := [
	{"id": "schnelli", "scale": 1.05, "bump": 0.0, "speed": 3.6, "way": [Vector2(-5, -8.3), Vector2(1, -8.5), Vector2(6, -8.6), Vector2(6.3, -10.4), Vector2(1, -10.7), Vector2(-5, -10.4)], "wait": Vector2(1.5, 4.0), "every": 5},
	{"id": "ava", "scale": 1.04, "at": Vector2(3.7, 0.0), "face": Vector2(3.7, -1.0), "service": true},
	{"id": "cliff", "scale": 1.0, "at": Vector2(4.0, -5.0), "face": Vector2(5.3, -5.5), "lift": 0.016, "hip": true, "talk": true},
	{"id": "flippy", "scale": 1.0, "at": Vector2(5.3, -5.5), "face": Vector2(4.0, -5.0), "hip": true, "nod": true},
]
const PASS := 1.15                   # m: in diesem Bogen laufen sie um den Spieler herum
const SEE_AHEAD := 3.2               # m: so früh weichen sie aus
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
		var at: Vector2 = d["at"] if d.has("at") else (d["way"] as Array)[0]
		var p := BeachWalk.house(at.x, at.y)
		fig.position = Vector3(p.x, walk._floor_at(p.x, p.y), p.y)
		var to: Vector2 = d["face"] if d.has("face") else (d["way"] as Array)[1]
		var q := BeachWalk.house(to.x, to.y) - p
		fig.rotation.y = atan2(q.x, q.y)
		var cloth := ClothSim.new(rig, model)
		_all.append({"cloth": cloth, "d": d, "fig": fig, "rig": rig, "next": 1, "v": 0.0, "cycle": randf(), "wait": 0.0, "t": randf() * 20.0,
			"look": 0.0, "side": 0.0, "seed": randf() * 40.0, "k": rig.rest_global("pelvis").origin.y / ref_hip,
			"service": null, "yaw": fig.rotation.y, "turn": 0.0,
			"arm": rig.rest_global("upperarm_l").origin.distance_to(rig.rest_global("lowerarm_l").origin) + rig.rest_global("lowerarm_l").origin.distance_to(rig.rest_global("hand_l").origin)})
		if d.get("service", false):
			var service := AvaService.new()
			add_child(service)
			service.setup(self, _all[-1])
			_all[-1]["service"] = service


func _process(delta: float) -> void:
	if walk == null or walk._body == null:
		return
	var me := walk._body.position
	for s: Dictionary in _all:
		s["t"] += delta
		var yaw: float = (s["fig"] as Node3D).rotation.y
		if FistBump.held(s["fig"]):
			_wait_for_me(s, delta, me)
		elif s["d"].has("way"):
			_go(s, delta, me)
		elif s["service"]:
			(s["service"] as AvaService).step(delta, me)
		else:                                 # nach dem Fistbump wieder zum Gegenüber
			_turn_to(s, s["yaw"], delta)
		s["turn"] = lerpf(s["turn"], absf(angle_difference(yaw, (s["fig"] as Node3D).rotation.y)) / maxf(delta, 0.001), 1.0 - exp(-10.0 * delta))
		var fig: Node3D = s["fig"]
		var dist := fig.position.distance_to(me)
		_pose(s, delta, me, dist)
		(s["cloth"] as ClothSim).step(delta, dist)


## Hält dem Spieler die Faust hin: stehen bleiben (wer gerade läuft, kommt noch auf Armlänge heran) und sich zu ihm drehen.
func _wait_for_me(s: Dictionary, delta: float, me: Vector3) -> void:
	var fig: Node3D = s["fig"]
	var gap := Vector2(me.x - fig.position.x, me.z - fig.position.z)
	var come: bool = s["d"].has("way") and gap.length() > 1.05
	s["v"] = move_toward(s["v"], 1.2 if come else 0.0, delta * 7.0)
	_turn_to(s, atan2(gap.x, gap.y), delta)
	if s["v"] > 0.05:
		var p := Vector2(fig.position.x, fig.position.z) + gap.normalized() * float(s["v"]) * delta
		if gap.length() > 0.8 and _free(fig, gap.normalized()):
			fig.position = Vector3(p.x, lerpf(fig.position.y, walk._floor_at(p.x, p.y), 1.0 - exp(-14.0 * delta)), p.y)


func _turn_to(s: Dictionary, yaw: float, delta: float) -> void:
	var fig: Node3D = s["fig"]
	var off := angle_difference(fig.rotation.y, yaw)
	fig.rotation.y += clampf(off * (1.0 - exp(-6.0 * delta)), -3.2 * delta, 3.2 * delta)


## Den Weg entlang (im Kreis), an manchen Punkten kurz stehen. Steht der Spieler im Weg, geht es im Bogen um ihn herum (Seite
## einmal gewählt und behalten, sonst zittert die Figur hin und her); ist auf beiden Seiten kein Platz, bleibt sie kurz stehen.
func _go(s: Dictionary, delta: float, me: Vector3) -> void:
	var d: Dictionary = s["d"]
	var fig: Node3D = s["fig"]
	var way: Array = d["way"]
	var here := Vector2(fig.position.x, fig.position.z)
	var you := Vector2(me.x, me.z)
	if is_instance_valid(AvaService.ava):     # Ava mit dem Essen genauso ausweichen wie dem Spieler (wer näher ist, zählt)
		var ava := Vector2(AvaService.ava.position.x, AvaService.ava.position.z)
		if ava.distance_to(here) < you.distance_to(here):
			you = ava
	var goal := BeachWalk.house(way[s["next"]].x, way[s["next"]].y)
	var to := goal - here
	var want: float = d["speed"]
	var turn_rate := 3.5
	s["wait"] -= delta
	if s["wait"] > 0.0:
		want = 0.0
	elif to.length() < 0.7 or (goal.distance_to(you) < PASS and to.length() < PASS + 1.0):
		if int(s["next"]) % int(d["every"]) == 0:
			s["wait"] = randf_range(d["wait"].x, d["wait"].y)
		s["next"] = (int(s["next"]) + 1) % way.size()
		return
	else:
		var gap := you - here
		var dist := gap.length()
		var dir := to.normalized()
		var past := gap.dot(dir)              # so weit voraus steht der Spieler auf dem Weg zum Ziel
		var off := gap.cross(dir)             # und so weit daneben
		var near := past > -0.1 and past < to.length() + 0.5 and dist < SEE_AHEAD and absf(off) < PASS * 0.92
		if near:
			if s["side"] == 0.0:
				s["side"] = 1.0 if off >= 0.0 else -1.0
				if not _free(fig, _around(gap, s["side"])):
					s["side"] = -float(s["side"])
			var round_dir := _around(gap, s["side"])
			if not _free(fig, round_dir):
				s["side"] = -float(s["side"])
				round_dir = _around(gap, s["side"])
				if not _free(fig, round_dir):
					s["wait"] = 1.5           # eingeklemmt: warten, dann neu schauen
					s["side"] = 0.0
			to = round_dir
			turn_rate = 7.0
			want *= lerpf(0.6, 1.0, clampf((dist - PASS) / 1.5, 0.0, 1.0))
		elif dist > PASS * 1.3 or past < -0.1:
			s["side"] = 0.0
		if dist < 0.55:                       # schon Schulter an Schulter: erst einmal weg vom Spieler
			to = -gap.normalized()
	s["v"] = move_toward(s["v"], want, delta * (4.0 if want > 0.0 else 7.0))
	if s["v"] > 0.05:
		fig.rotation.y = lerp_angle(fig.rotation.y, atan2(to.x, to.y), 1.0 - exp(-turn_rate * delta))
		var ahead := Vector2(sin(fig.rotation.y), cos(fig.rotation.y))
		var p := here + ahead * float(s["v"]) * delta
		var from_you := p - you
		if from_you.length() < 0.5:           # nie durch den Spieler hindurch
			p = you + from_you.normalized() * 0.5
		fig.position = Vector3(p.x, lerpf(fig.position.y, walk._floor_at(p.x, p.y), 1.0 - exp(-14.0 * delta)), p.y)


## Richtung der Tangente an den Ausweichkreis um den Spieler (gap = zum Spieler), side = +1 / -1.
static func _around(gap: Vector2, side: float) -> Vector2:
	var dist := gap.length()
	var ang := asin(clampf(PASS / maxf(dist, 0.01), 0.0, 1.0))
	if dist < PASS:                           # zu nah: etwas nach außen
		ang += (PASS - dist) * 0.9
	return gap.normalized().rotated(ang * side)


## Ist der Weg in dieser Richtung frei (Netze des Strands, andere Figuren)?
func _free(fig: Node3D, dir: Vector2) -> bool:
	var a := fig.global_position + Vector3(0.0, 0.7, 0.0)
	var q := PhysicsRayQueryParameters3D.create(a, a + Vector3(dir.x, 0.0, dir.y) * 1.3, BeachWalk.LAYER, [(fig as AnimatableBody3D).get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _pose(s: Dictionary, delta: float, me: Vector3, dist: float) -> void:
	var rig: HumanRig = s["rig"]
	var d: Dictionary = s["d"]
	var t: float = s["t"]
	var arm: float = s["arm"]
	var k: float = s["k"]
	rig.begin()
	var service: AvaService = s["service"]
	StandPose.apply(rig, t, s["seed"], not d.has("face"), 0.72)
	if d.get("hip", false):
		StandPose.hand_on_hip(rig, "l", 1.0)
	if d.get("talk", false):                 # erklärt mit der rechten Hand, dazwischen Pausen
		var from := rig.snapshot()
		var sh := rig.global_pose("upperarm_r").origin
		var show := sh + Vector3(-0.02 - 0.10 * sin(t * 2.1), -arm * (0.42 + 0.10 * sin(t * 2.9)), arm * (0.62 + 0.08 * sin(t * 1.7)))
		rig.arm("r", show, sh + Vector3(-0.25, -0.25, -0.5))
		rig.blend_from(from, 1.0 - smoothstep(-0.25, 0.25, sin(t * 0.45)))
	if s["v"] > 0.02:
		var run := smoothstep(1.7, 3.4, float(s["v"]))
		s["cycle"] = BeachWalk.gait_pose(rig, s["cycle"], delta * float(s["v"]) / (float(s["d"]["scale"]) * k), run, clampf(float(s["v"]) / 0.8, 0.0, 1.0), k)
	elif s["turn"] > 0.25:                   # dreht sich auf der Stelle: kleine Schritte
		s["cycle"] = BeachWalk.gait_pose(rig, s["cycle"], delta * float(s["turn"]) * 0.30, 0.0, clampf((float(s["turn"]) - 0.25) * 0.5, 0.0, 0.55), k)
	if service:
		service.pose(rig)
	# Blick: zum Spieler, wenn er nah ist und nicht im Rücken steht, sonst geradeaus bzw. zum Gegenüber
	var fig: Node3D = s["fig"]
	var head := rig.global_pose("head").origin
	var eye := rig.to_skel(me + Vector3(0.0, 1.6, 0.0))
	var see := dist < LOOK_DIST and (eye - head).normalized().z > -0.1
	s["look"] = move_toward(s["look"], 1.0 if see else 0.0, delta * 1.8)
	var nod := 0.04 * sin(t * 3.1) * smoothstep(0.3, 0.8, sin(t * 0.8)) if d.get("nod", false) else 0.0
	var front := head + Vector3(0.12 * sin(t * 0.31), 0.02 + nod * 3.0, 1.5)
	if service and service.blick() != Vector3.INF:      # schaut beim Hinstellen auf ihre Hände
		s["work"] = move_toward(float(s.get("work", 0.0)), 1.0, delta * 3.0)
		s["work_at"] = service.blick()
	else:
		s["work"] = move_toward(float(s.get("work", 0.0)), 0.0, delta * 2.0)
	if float(s["work"]) > 0.0:
		front = front.lerp(rig.to_skel(s["work_at"]), float(s["work"]))
	var w := smoothstep(0.0, 1.0, float(s["look"])) * (1.0 - float(s["work"]))
	if w > 0.0 or d.has("face") or s["v"] > 0.3 or float(s["work"]) > 0.0:      # sonst schaut sie im Stehen von selbst umher
		rig.look_at(head + (front - head).normalized().lerp((eye - head).normalized(), w) * 2.0, 1.0)
	FistBump.reach(fig, rig)
