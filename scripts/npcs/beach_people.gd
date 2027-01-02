class_name BeachPeople
extends Node3D
## Figuren am Strand (nur im Strand-Modus, BeachWalk baut sie in enter() auf und in leave() wieder ab):
## Schnelli rennt barfuß über den Sand, Ava bedient (AvaService), Romy berät im Shop (RomyService), Cliff erklärt Flippy etwas. Kein Name über dem Kopf (Nutzervorgabe).
## Modelle: assets/characters/npc/NAME.glb (MakeHuman-Skelett wie der Fahrer, eigene Größe), Gehen/Rennen aus dem Clip von BeachWalk.

const DIR := "res://assets/characters/npc/"
## Neue Figur: Modell bauen (tools/character/npc/ANLEITUNG.md) und hier eintragen. Wege und Plätze in Hauskoordinaten des Shops (BeachWalk.house).
## Läuft: way = Punkte im Kreis, speed in m/s (bis ca. 1,7 Gehen, ab ca. 3,4 Rennen), an jedem every-ten Punkt wait Sekunden Pause.
## Steht: at = Platz, face = Punkt, zu dem man schaut; hip = linke Hand in der Hüfte, talk = erklärt mit der rechten Hand, nod = nickt zu.
## bump = s bis zum nächsten Fistbump (sonst FistBump.PAUSE); Schnelli: 0, der findet das einfach geil. zwinkert = zwinkert nach jedem 2. bis N-ten (FistBump).
## service = arbeitet im Shop, Wege und Arme macht eine eigene Klasse: "ava" AvaService (Bedienung), "romy" RomyService (Beratung). scale = Größe, lift = Höhe über dem Boden (Schlappen), schuhe = Art, Farbe, Akzent (Shoes); Schnelli rennt barfuß.
const PEOPLE := [
	{"id": "schnelli", "scale": 1.05, "bump": 0.0, "zwinkert": 4, "speed": 3.6, "way": [Vector2(-5, -8.3), Vector2(1, -8.5), Vector2(6, -8.6), Vector2(6.3, -10.4), Vector2(1, -10.7), Vector2(-5, -10.4)], "wait": Vector2(1.5, 4.0), "every": 5},
	{"id": "ava", "scale": 1.04, "at": Vector2(3.7, 0.0), "face": Vector2(3.7, -1.0), "service": "ava", "schuhe": ["sneaker", Color(0.94, 0.93, 0.91), Color(0.94, 0.93, 0.91)]},
	{"id": "cliff", "scale": 1.0, "at": Vector2(4.0, -5.0), "face": Vector2(5.3, -5.5), "lift": 0.016, "hip": true, "talk": true},
	{"id": "flippy", "scale": 1.0, "at": Vector2(5.3, -5.5), "face": Vector2(4.0, -5.0), "hip": true, "nod": true, "schuhe": ["sneaker", Color(0.13, 0.14, 0.16), Color(0.80, 0.80, 0.78)]},
	{"id": "romy", "scale": 1.05, "at": RomyService.THEKE, "face": Vector2(3.0, 3.0), "lift": 0.016, "service": "romy"},
]
## Gewitter: Schnelli rennt beim ersten nahen Knall auf diesem Weg unter das Vordach am Shop-Fenster (um die Holzstühle herum) und bleibt dort,
## bis es vorbei ist. Cliff und Flippy bleiben stur stehen, ducken sich aber bei jedem Blitz, Ava ebenso in der Tür.
const SHELTER := [Vector2(-0.5, -8.4), Vector2(-0.2, -6.0), Vector2(0.4, -4.0), Vector2(1.8, -2.2), Vector2(1.8, -0.75)]
const FLEE := 4.4                    # m/s
const SCARE := Vector2(12.0, 70.0)   # m: bis hierhin voll erschrocken, ab da gar nicht mehr
const PASS := 1.15                   # m: in diesem Bogen laufen sie um den Spieler herum
const SEE_AHEAD := 3.2               # m: so früh weichen sie aus
const LOOK_DIST := 5.0               # m, ab hier schauen sie den Spieler an

var walk: BeachWalk
var ref_hip := 1.0                   # Beckenhöhe des Fahrers, zu der der Geh-Clip gehört
var _all: Array[Dictionary] = []
var _mimik: Array = FaceMimik.plan()      # Test und Film: --mimik
var _since := 0.0
static var now: BeachPeople


## Lächeln und Zwinkern einer Figur, null, wenn sie nicht da ist (nur im Strand-Modus)
static func mimik(id: String) -> FaceMimik:
	if is_instance_valid(now):
		for s: Dictionary in now._all:
			if s["d"]["id"] == id:
				return s["mimik"]
	return null


func setup(w: BeachWalk, hip: float) -> void:
	walk = w
	ref_hip = hip
	now = self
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
		if d.has("schuhe"):
			var paar: Array = d["schuhe"]
			model.position.y = Shoes.wear(model, rig.skeleton, d["id"], paar[0], paar[1], paar[2], true) * float(d["scale"])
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
		for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):     # Kappe: Stofffarbe steht je Eckpunkt, der Import wendet sie nicht an
			for i in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(i) as BaseMaterial3D
				if m and m.resource_name.ends_with("_koerper"):
					DemoLook.skin(m)
				if m and m.resource_name.ends_with("_kappe"):
					m = m.duplicate()
					m.vertex_color_use_as_albedo = true
					mi.set_surface_override_material(i, m)
		var cloth := ClothSim.new(rig, model)
		_all.append({"cloth": cloth, "mimik": FaceMimik.new(model), "d": d, "fig": fig, "rig": rig, "next": 1, "v": 0.0, "cycle": randf(), "wait": 0.0, "t": randf() * 20.0,
			"look": 0.0, "side": 0.0, "seed": randf() * 40.0, "k": rig.rest_global("pelvis").origin.y / ref_hip,
			"service": null, "yaw": fig.rotation.y, "turn": 0.0,
			"arm": rig.rest_global("upperarm_l").origin.distance_to(rig.rest_global("lowerarm_l").origin) + rig.rest_global("lowerarm_l").origin.distance_to(rig.rest_global("hand_l").origin)})
		if d.has("service"):
			var service: ShopService = AvaService.new() if d["service"] == "ava" else RomyService.new()
			add_child(service)
			service.setup(self, _all[-1])
			_all[-1]["service"] = service


## Blitz an dieser Stelle: jeder zuckt je nach Abstand zusammen, etwas versetzt (der Donner braucht auch seine Zeit).
func scare(at: Vector3) -> void:
	for s: Dictionary in _all:
		var fig: Node3D = s["fig"]
		var dist := Vector2(at.x - fig.position.x, at.z - fig.position.z).length()
		var k := 1.0 - smoothstep(SCARE.x, SCARE.y, dist)
		if k < 0.05:
			continue
		if float(s.get("duck_t", 99.0)) > 1.0 or k > float(s.get("duck_k", 0.0)):      # duckt er sich noch, zählt nur ein näherer
			s["duck_t"] = -randf_range(0.08, 0.2) - dist / 343.0
			s["duck_k"] = lerpf(0.45, 1.0, k)
		s["duck_at"] = at
		if s["d"].has("way") and not s.has("flee") and dist < 60.0:
			_flee(s)


func _flee(s: Dictionary) -> void:
	var fig: Node3D = s["fig"]
	var d := Vector2(fig.position.x, fig.position.z) - Terrain.SHOP_CORNER
	var u := d.dot(Vector2(-sin(Terrain.SHOP_YAW), cos(Terrain.SHOP_YAW)))
	var w := d.dot(Vector2(cos(Terrain.SHOP_YAW), sin(Terrain.SHOP_YAW)))
	var way: Array = []
	if u > 1.5:                              # am Wegweiser (3,3 / −9,4) vorbei
		way.append(Vector2(1.0, -8.5) if w > -9.4 else Vector2(1.0, -10.6))
	way.append_array(SHELTER)
	s["flee"] = way
	s["back"] = int(s["next"])
	s["next"] = 0
	s["wait"] = 0.35
	s["safe"] = false
	print("FLUCHT ", s["d"]["id"])


## Unterm Vordach: zum See schauen. Ist das Gewitter vorbei, geht es auf demselben Weg zurück.
func _hide(s: Dictionary, delta: float) -> void:
	s["v"] = move_toward(s["v"], 0.0, delta * 9.0)
	var out := BeachWalk.house_dir(0.0, -1.0)
	_turn_to(s, atan2(out.x, out.z), delta)
	if (walk.game.weather as Weather).storm <= 0.0:
		var way: Array = SHELTER.duplicate()
		way.reverse()
		way.append(Vector2(1.0, -8.5))
		s["flee"] = way
		s["next"] = 1
		s["safe"] = false
		s["home"] = true


func _process(delta: float) -> void:
	if walk == null or walk._body == null:
		return
	var me := walk._body.position
	_since += delta
	while not _mimik.is_empty() and _since >= float(_mimik[0][0]):
		_act(_mimik.pop_front())
	for s: Dictionary in _all:
		(s["mimik"] as FaceMimik).step(delta)
		s["t"] += delta
		var yaw: float = (s["fig"] as Node3D).rotation.y
		(s["fig"] as Node3D).position.y -= s.get("hub", 0.0)      # gerechnet wird mit der Ruhelage
		if FistBump.held(s["fig"]):
			_wait_for_me(s, delta, me)
		elif s.get("safe", false):
			_hide(s, delta)
		elif s["d"].has("way"):
			_go(s, delta, me)
		elif s["service"]:
			(s["service"] as ShopService).step(delta, me)
		else:                                 # nach dem Fistbump wieder zum Gegenüber
			_turn_to(s, s["yaw"], delta)
		s["turn"] = lerpf(s["turn"], absf(angle_difference(yaw, (s["fig"] as Node3D).rotation.y)) / maxf(delta, 0.001), 1.0 - exp(-10.0 * delta))
		var fig: Node3D = s["fig"]
		if s["service"]:                      # Ava auf dem schwimmenden T1-Dock
			if not s.has("ride"):
				s["ride"] = FloatDock.Ride.new()
			s["hub"] = (s["ride"] as FloatDock.Ride).step(fig.position, true, delta)
			fig.position.y += s["hub"]
		var dist := fig.position.distance_to(me)
		_pose(s, delta, me, dist)
		(s["cloth"] as ClothSim).step(delta, dist)


func _act(e: Array) -> void:
	var m := mimik(e[1])
	print("MIMIK %.1f %s %s%s" % [_since, e[1], e[2], "" if m and m._mesh else " FEHLT"])
	if m == null:
		return
	if e[2] == FaceMimik.LACHEN:
		m.lachen(e[3], e[4])
	else:
		m.zwinkern((e[2] as String).right(1), e[4])


## Hält dem Spieler die Faust hin: stehen bleiben (wer gerade rennt, läuft nur noch aus) und sich zu ihm drehen. Nie hinterhergehen:
## Schnelli macht ohne Pause weiter und ließe sich sonst über den ganzen Strand ziehen (Nutzervorgabe).
func _wait_for_me(s: Dictionary, delta: float, me: Vector3) -> void:
	var fig: Node3D = s["fig"]
	var gap := Vector2(me.x - fig.position.x, me.z - fig.position.z)
	s["v"] = move_toward(s["v"], 0.0, delta * 7.0)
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
	var flee := s.has("flee")
	var way: Array = s["flee"] if flee else d["way"]
	var here := Vector2(fig.position.x, fig.position.z)
	var you := Vector2(me.x, me.z)
	if is_instance_valid(AvaService.ava):     # Ava mit dem Essen genauso ausweichen wie dem Spieler (wer näher ist, zählt)
		var ava := Vector2(AvaService.ava.position.x, AvaService.ava.position.z)
		if ava.distance_to(here) < you.distance_to(here):
			you = ava
	var goal := BeachWalk.house(way[s["next"]].x, way[s["next"]].y)
	var to := goal - here
	var want: float = FLEE if flee and not s.has("home") else d["speed"]
	var turn_rate := 3.5 if not flee else 6.0
	if flee and int(s["next"]) == way.size() - 1:
		want = minf(want, 1.0 + to.length() * 2.2)          # am Ziel abbremsen
	s["wait"] -= delta
	if s["wait"] > 0.0:
		want = 0.0
	elif flee and (to.length() < (0.3 if int(s["next"]) == way.size() - 1 else 0.6) or (goal.distance_to(you) < PASS and to.length() < PASS + 1.0)):
		s["next"] = int(s["next"]) + 1
		if s["next"] >= way.size():
			if s.has("home"):
				s.erase("home")
				s["next"] = 2
			else:
				s["safe"] = true
				print("FLUCHT am Vordach")
				return
			s.erase("flee")
		return
	elif not flee and (to.length() < 0.7 or (goal.distance_to(you) < PASS and to.length() < PASS + 1.0)):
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
	var service: ShopService = s["service"]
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
	var after := smoothstep(0.7, 1.2, float(s.get("duck_t", 99.0))) * (1.0 - smoothstep(2.6, 3.4, float(s.get("duck_t", 99.0))))
	if after > 0.0:                          # danach schauen alle zur Einschlagstelle
		front = front.lerp(head + (rig.to_skel(s["duck_at"]) - head).normalized() * 1.5, after)
	var w := smoothstep(0.0, 1.0, float(s["look"])) * (1.0 - float(s["work"])) * (1.0 - after)
	if w > 0.0 or d.has("face") or s["v"] > 0.3 or float(s["work"]) > 0.0 or after > 0.0:      # sonst schaut sie im Stehen von selbst umher
		rig.look_at(head + (front - head).normalized().lerp((eye - head).normalized(), w) * 2.0, 1.0)
	_duck(s, delta, rig, arm)
	FistBump.reach(fig, rig)


## Zusammenzucken: in die Knie, Rücken rund, Kopf eingezogen, Hände an die Ohren; schnell hinein, langsam wieder hoch.
## Beim Rennen nur der Oberkörper, und wer etwas trägt, lässt die Arme, wo sie sind.
func _duck(s: Dictionary, delta: float, rig: HumanRig, arm: float) -> void:
	if not s.has("duck_t"):
		return
	s["duck_t"] = float(s["duck_t"]) + delta
	var t: float = s["duck_t"]
	var hold := 0.45 + 0.6 * float(s["duck_k"])
	var k: float = smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(hold, hold + 0.8, t))
	if t > hold + 0.8 or k <= 0.0:
		s["duck_w"] = move_toward(float(s.get("duck_w", 0.0)), 0.0, delta * 3.0)
	else:
		s["duck_w"] = move_toward(float(s.get("duck_w", 0.0)), k * float(s["duck_k"]), delta * 8.0)     # nie springen, wenn der nächste kommt
	k = s["duck_w"]
	if k <= 0.0:
		return
	var still := 1.0 - clampf(float(s["v"]) / 0.6, 0.0, 1.0)
	if still > 0.0:
		var feet := {}
		for side: String in ["l", "r"]:
			feet[side] = rig.global_pose("foot_" + side)
		var p := rig.global_pose("pelvis")
		var low := arm * 0.62 * k * still
		rig.set_global("pelvis", Transform3D(Basis(Vector3.RIGHT, 0.28 * k * still) * p.basis, p.origin + Vector3(0.0, -low, -low * 0.35)))
		for side: String in ["l", "r"]:
			var f: Transform3D = feet[side]
			rig.leg(side, f.origin, f.origin + Vector3(0.12 if side == "l" else -0.12, 0.5, 1.0))
			rig.set_end_basis("foot_" + side, f.basis)
	rig.bend_spine(Quaternion(Vector3.RIGHT, 0.55 * k))
	var service: ShopService = s["service"]
	if service and (service._carry > 0.0 or service.freie_hand() == ""):
		return
	var from := rig.snapshot()
	var g := rig.global_pose("head")
	var turn := (g.basis * rig.rest_global("head").basis.inverse()).orthonormalized()
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		var ear := g.origin + turn * Vector3(sx * 0.115, 0.015, 0.045)
		rig.arm(side, ear, ear + turn * Vector3(sx * 0.6, -0.35, 0.35))
		rig.lay_hand(side, turn * Vector3(-sx * 0.1, 0.9, -0.42), turn * Vector3(-sx, 0.0, 0.0), 0.2)
	rig.blend_from(from, 1.0 - smoothstep(0.1, 0.55, k))
