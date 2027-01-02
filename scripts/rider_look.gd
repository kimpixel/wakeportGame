class_name RiderLook
extends RefCounted
## Kleidung einer Figur anziehen: Impact-Weste (Sticker-Collage oder Uni-Farbe), Hose und Oberteil zur Auswahl
## (Meshes aus tools/character/build_character.py), Stoff mit Kleidungs-Shader (shaders/cloth.gdshader:
## Fahrtwind, Schwerkraft). Benutzt vom Fahrer (Rider) und von der Vorschau auf der Startseite (RiderPreview).
## Andere MakeHuman-Figuren (NPC-Fahrer): T-Shirt in Westenfarbe, Hose in shorts_color.

const SHORTS_COLORS := [Color(0.15, 0.35, 0.7), Color(0.06, 0.06, 0.07)]   # Boardshorts blau / schwarz
const TROUSERS_COLOR := Color(0.2, 0.2, 0.22)     # lange Hose dunkelgrau
const NEOPRENE_COLOR := Color(0.04, 0.04, 0.045)
const COSTUME_RED := Color(0.52, 0.025, 0.03)      # Nikolaus-Kostüm
## Oberteile über der Weste (Einstellung „top“, 0 = nur Weste): Meshes top_* (siehe
## tools/character/build_character.py SHIRTS) und Farbe
## under_vest: wird UNTER der Weste getragen (Weste bleibt sichtbar); top_shirt = Funktionsshirt ohne Weste;
## long: lange Ärmel (Haut darunter fällt weg); folds: Falten und Nähte im Shader (nur Shirts mit den passenden UV, _make_shirt)
## logo_chest/logo_back/logo_color/patch_color: Logos im Kleidungs-Shader (eigene Motive)
const TOPS := [{}, {"meshes": ["top_tee"], "color": Color(0.075, 0.075, 0.08), "folds": 1.15,
		"logo_chest": 1, "logo_color": Color(0.9, 0.9, 0.88)},
	{"meshes": ["top_tee"], "color": Color(0.9, 0.9, 0.88), "folds": 1.15,
		"logo_chest": 1, "logo_back": true, "logo_color": Color(0.1, 0.1, 0.12)},
	{"meshes": ["top_hoodie", "top_hood_off"], "long": true, "color": Color(0.42, 0.43, 0.45), "folds": 1.6, "seam": 0.05, "rib": true,
		"logo_chest": 2, "logo_color": Color(0.95, 0.6, 0.25), "patch_color": Color(0.12, 0.12, 0.13)},
	{"meshes": ["top_longsleeve"], "color": Color(0.86, 0.86, 0.85), "under_vest": true, "long": true, "folds": 1.0},
	{"meshes": ["top_shirt"], "color": Color(0.07, 0.07, 0.075), "folds": 1.0, "roughness": 0.72, "specular": 0.35},
	# ab hier nicht wählbar (GameSettings.TOPS): Kostüme
	{"meshes": ["top_nikolaus"], "long": true, "color": COSTUME_RED, "folds": 1.5}]
const COSTUME := "res://assets/characters/nikolaus.glb"      # Nikolaus: Jacke, Hose, Bart; erst geladen, wenn man es trägt
const CLOTH_SHADER := preload("res://shaders/cloth.gdshader")
const VEST_SHADER := preload("res://shaders/vest.gdshader")
const G := 9.81
## Westen-Designs (Einstellung „vest“, Namen in StartScreen.VEST_NAMES), Werte für shaders/vest.gdshader;
## dazu Futter (lining) und Einfassung (trim). Nach typischen Wakeboard-Westen, eigene Logos.
const VEST_DESIGNS := [
	{"body": Color(0.6, 0.7, 0.64), "yoke": Color(0.07, 0.07, 0.08), "side": Color(0.07, 0.07, 0.08), "side_w": 0.035,
		"logo": 2, "logo_color": Color(0.95, 0.95, 0.93), "trim": Color(0.05, 0.05, 0.05), "lining": Color(0.06, 0.06, 0.07)},
	{"body": Color(0.13, 0.3, 0.42), "split": Color(0.22, 0.23, 0.25), "yoke_from": 9.0, "front_seams": false,
		"logo": 3, "trim": Color(0.12, 0.12, 0.14), "lining": Color(0.45, 0.18, 0.5)},
	{"body": Color(0.64, 0.65, 0.66), "yoke": Color(0.6, 0.61, 0.62), "yoke_channels": true, "yoke_from": 0.36, "ribs": 1.0,
		"logo": 1, "logo_color": Color(0.92, 0.45, 0.3), "trim": Color(0.5, 0.51, 0.52), "lining": Color(0.06, 0.06, 0.07)},
	{"body": Color(0.04, 0.32, 0.27), "yoke_from": 9.0, "logo": 2, "logo_color": Color(0.85, 0.88, 0.86),
		"trim": Color(0.04, 0.04, 0.04), "lining": Color(0.05, 0.05, 0.05)},
	{"body": Color(0.52, 0.52, 0.53), "yoke": Color(0.09, 0.13, 0.24), "yoke_from": 0.34, "pattern": 1, "front_seams": false,
		"logo": 1, "logo_color": Color(0.15, 0.15, 0.17), "trim": Color(0.09, 0.13, 0.24), "lining": Color(0.09, 0.13, 0.24)},
	{"body": Color(1.0, 0.45, 0.05), "yoke": Color(0.07, 0.07, 0.08), "logo": 2, "logo_color": Color(0.08, 0.08, 0.08),
		"trim": Color(0.05, 0.05, 0.05), "lining": Color(0.06, 0.06, 0.07)},
	{"body": Color(0.07, 0.07, 0.08), "side": Color(0.24, 0.24, 0.26), "side_w": 0.035, "yoke_from": 9.0, "logo": 2,
		"logo_color": Color(0.6, 0.6, 0.62), "trim": Color(0.04, 0.04, 0.04), "lining": Color(0.2, 0.2, 0.22)},
	{"body": Color(0.88, 0.88, 0.86), "yoke": Color(0.18, 0.18, 0.2), "logo": 2, "logo_color": Color(0.1, 0.1, 0.1),
		"trim": Color(0.12, 0.12, 0.13), "lining": Color(0.12, 0.12, 0.13)},
	{"stickers": true, "body": Color(0.07, 0.07, 0.07), "yoke_from": 9.0, "front_seams": false,
		"trim": Color(0.05, 0.05, 0.05), "lining": Color(0.93, 0.91, 0.58)},
]

var vest_color := Color(1.0, 0.45, 0.05)      # nur andere Figuren (T-Shirt)
var vest := 8            # VEST_DESIGNS
var shorts_color := Color(0.15, 0.35, 0.7)    # nur andere Figuren (Cargohose)
var pants := 0           # GameSettings.PANTS: 0/1 Boardshorts blau/schwarz, 2 lange Hose, 3 Neopren
var top := 0             # TOPS (0 = nur Weste)
var vest_own := {}       # eigenes Design statt VEST_DESIGNS[vest], z. B. die rote Leihweste (SupPaddler)
var vest_over := false   # Leute am See mit eigener Weste (leute_weste): über dem Shirt anziehen
var sim_rig: HumanRig    # gesetzt = Stoffsimulation (nur eigener Fahrer, nicht am Handy), sonst die Näherung im Shader
var _sims: Array[ClothSim] = []
var _phase := 0.0                       # Flattern: aufsummiert, sonst springt es bei wechselndem Wind
var _cloth: Array = []   # je Stoff-Material: [ShaderMaterial, Beine?]
## TEST neue Haut (KI-Textur, kurze aufgemalte Haare): 1 = neu, 0 = bisher; live im F4-Panel, Reiter „Haut (Test)“
static var SKIN_NEW := 1.0
static var _skin_mats := {}
var _skin_nodes: Array[MeshInstance3D] = []
var _skin_shown := -1.0
var hide_feet := false   # Füße in Bindungen: Haut/Kleidung an den Fuß-Knochen weglassen (_cut_skin)
const FOOT_BONES := ["foot_l", "ball_l", "foot_r", "ball_r"]


## Farben für die Auswahl im Menü: [außen, innen].
static func pants_swatch(id: int) -> Array:
	var c: Color = [SHORTS_COLORS[0], SHORTS_COLORS[1], TROUSERS_COLOR, NEOPRENE_COLOR][clampi(id, 0, 3)]
	return [c, c]


static func vest_swatch(id: int) -> Array:
	var d: Dictionary = VEST_DESIGNS[clampi(id, 0, VEST_DESIGNS.size() - 1)]
	if d.get("stickers", false):
		return [Color(0.07, 0.07, 0.07), Color(0.85, 0.15, 0.12)]
	var inner: Color = d["body"]
	if d.has("split"):
		inner = d["split"]
	elif d.has("yoke") and float(d.get("yoke_from", 0.4)) < 1.0:
		inner = d["yoke"]
	elif d.has("side"):
		inner = d["side"]
	return [d["body"], inner]


static func top_swatch(id: int) -> Array:
	if id <= 0 or id >= TOPS.size():
		return [Color(1.0, 0.45, 0.05), Color(0.07, 0.07, 0.07)]
	return [TOPS[id]["color"], TOPS[id]["color"]]


## Einzelne Weste zum Hinlegen/Aufhängen am Strand: dieselbe wie am Fahrer (Design = VEST_DESIGNS), aber ohne Körper
## darin: Vorder- und Rückenteil liegen aufeinander, beide dick gepolstert (Schwimmweste). Ursprung mittig unten am Saum, +Y = oben, +Z = vorne (Reißverschluss).
const VEST_FLAT := 0.056      # m, Dicke eines Polsterteils (vorne und hinten, die Weste ist also doppelt so dick)
const VEST_GAP := 0.005       # m, halber Spalt zwischen beiden Teilen
const VEST_PAD := 0.007       # m, so weit wölben sich die Kammern vor (alle 7,5 cm wie in vest.gdshader)
const VEST_WIDER := 1.22      # so viel breiter wird der flache Rumpf (die Schultern kaum)
static var _vest_mesh: Mesh

static func make_vest(id: int) -> Node3D:
	if _vest_mesh == null:
		var fig := (load("res://assets/characters/rider.glb") as PackedScene).instantiate()
		_vest_mesh = _flat_vest((fig.find_child("vest", true, false) as MeshInstance3D).mesh)
		fig.free()
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.name = "vest"
	mi.mesh = _vest_mesh
	n.add_child(mi)
	var look := RiderLook.new()
	look.vest = id
	look._dress_mesh(mi)
	return n


## Weste ohne Körper: der Hohlraum fällt zusammen, die Schaumpolster behalten ihre Dicke. Innenseite = Normale zeigt zur Mitte.
## Der Rumpf wird dabei breiter; leichte Wellen, damit sie weich aussieht.
static func _flat_vest(full: Mesh) -> ArrayMesh:
	const BINS := 24
	const PITCH := 0.075
	var box := full.get_aabb()
	var lo := PackedFloat32Array()
	var hi := PackedFloat32Array()
	var half := PackedFloat32Array()       # halbe Breite je Höhe
	for a: PackedFloat32Array in [lo, hi, half]:
		a.resize(BINS)
	lo.fill(INF)
	hi.fill(-INF)
	for s in full.get_surface_count():
		for p: Vector3 in full.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			var b := clampi(int((p.y - box.position.y) / box.size.y * BINS), 0, BINS - 1)
			lo[b] = minf(lo[b], p.z)
			hi[b] = maxf(hi[b], p.z)
			half[b] = maxf(half[b], absf(p.x - box.get_center().x))
	var at := func(arr: PackedFloat32Array, t: float) -> float:      # weich zwischen den Höhen
		var f := clampf(t * BINS - 0.5, 0.0, BINS - 1.0)
		return lerpf(arr[int(f)], arr[mini(int(f) + 1, BINS - 1)], f - floorf(f))
	# Punkte an derselben Stelle (UV-Nähte, Reißverschluss) sind ein Knoten, sonst reißt die Weste dort auf
	var ids := {}
	var node: Array[PackedInt32Array] = []       # je Oberfläche: Punkt -> Knoten
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var tris := PackedInt32Array()
	for s in full.get_surface_count():
		var arr := full.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var map := PackedInt32Array()
		for i in v.size():
			var key := v[i].snappedf(0.0002)
			if not ids.has(key):
				ids[key] = pos.size()
				pos.append(v[i])
				nrm.append(Vector3.ZERO)
			map.append(ids[key])
			nrm[ids[key]] += n[i]
		node.append(map)
		for i: int in arr[Mesh.ARRAY_INDEX]:
			tris.append(map[i])
	var outer := PackedVector3Array()             # x: 0 innen … 1 außen, an den Rändern weich
	for i in pos.size():
		var p := pos[i]
		var t := (p.y - box.position.y) / box.size.y
		var a: float = at.call(lo, t)
		var b: float = at.call(hi, t)
		var dir := Vector2((p.x - box.get_center().x) / maxf(at.call(half, t), 0.001), (p.z - (a + b) * 0.5) / maxf((b - a) * 0.5, 0.001))
		var nn := nrm[i].normalized()
		outer.append(Vector3(smoothstep(-0.25, 0.35, Vector2(nn.x, nn.z).dot(dir.normalized())), 0.0, 0.0))
	outer = _relax(outer, tris, 2)
	for i in pos.size():
		var p := pos[i]
		var y := p.y - box.position.y
		var a: float = at.call(lo, y / box.size.y)
		var b: float = at.call(hi, y / box.size.y)
		var r := maxf((b - a) * 0.5, 0.001)
		var q := clampf((p.z - (a + b) * 0.5) / r, -1.0, 1.0)      # -1 Rücken … 1 Bauch
		var side := signf(q) * smoothstep(0.0, 0.22, absf(q))      # an den Seiten laufen beide Teile rund zusammen
		var thick := minf(VEST_FLAT, r) * pow(absf(q), 0.35)
		var pad := VEST_PAD * pow(absf(sin(PI * y / PITCH)), 0.6) * smoothstep(0.1, 0.6, absf(q)) * (1.0 - smoothstep(0.36, 0.42, y))
		var wide := lerpf(VEST_WIDER, 1.03, smoothstep(0.26, 0.5, y))
		var x := (p.x - box.get_center().x) * wide * lerpf(0.9, 1.0, outer[i].x)
		pos[i] = Vector3(x, y, side * lerpf(minf(VEST_GAP, thick), thick + pad, outer[i].x) + 0.006 * sin(x * 13.0 + 0.8) * sin(y * 11.0 + 0.5))
	pos = _relax(pos, tris, 2)
	for s in full.get_surface_count():            # Reißverschluss obenauf, sonst sticht der Stoff durch
		if full.surface_get_material(s).resource_name.ends_with("vest_zip"):
			var done := {}
			for i in node[s]:
				if not done.has(i):
					done[i] = true
					pos[i].z += 0.004
	nrm.fill(Vector3.ZERO)
	for k in range(0, tris.size(), 3):
		var fn := (pos[tris[k + 2]] - pos[tris[k]]).cross(pos[tris[k + 1]] - pos[tris[k]])      # Godot: im Uhrzeigersinn = vorne
		for c in 3:
			nrm[tris[k + c]] += fn
	var out := ArrayMesh.new()
	for s in full.get_surface_count():
		var arr := full.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		for i in v.size():
			v[i] = pos[node[s][i]]
			n[i] = nrm[node[s][i]].normalized()
		var flat := []
		flat.resize(Mesh.ARRAY_MAX)
		flat[Mesh.ARRAY_VERTEX] = v
		flat[Mesh.ARRAY_NORMAL] = n
		flat[Mesh.ARRAY_TEX_UV] = arr[Mesh.ARRAY_TEX_UV]
		flat[Mesh.ARRAY_INDEX] = arr[Mesh.ARRAY_INDEX]
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, flat)
		out.surface_set_material(s, full.surface_get_material(s))
	return out


## Werte je Knoten mit den Nachbarn im Netz mitteln.
static func _relax(val: PackedVector3Array, tris: PackedInt32Array, steps: int) -> PackedVector3Array:
	for step in steps:
		var sum := PackedVector3Array()
		sum.resize(val.size())
		var count := PackedInt32Array()
		count.resize(val.size())
		for k in range(0, tris.size(), 3):
			var a := tris[k]
			var b := tris[k + 1]
			var c := tris[k + 2]
			sum[a] += val[b] + val[c]
			sum[b] += val[c] + val[a]
			sum[c] += val[a] + val[b]
			count[a] += 2
			count[b] += 2
			count[c] += 2
		for i in val.size():
			if count[i] > 0:
				val[i] = val[i].lerp(sum[i] / count[i], 0.5)
	return val


## Alles unter n anziehen (nach jeder Änderung erneut aufrufen).
func dress(n: Node) -> void:
	_costume(n)
	_cloth.clear()
	_sims.clear()
	_skin_nodes.clear()
	_dress(n)
	_apply_skin()


## TEST: Haut und Augen der Standardfigur tauschen, Haar- und Brauen-Netz weglassen (beides steckt in der neuen Textur).
func _apply_skin() -> void:
	_skin_shown = SKIN_NEW
	var on := SKIN_NEW >= 0.5
	for mi in _skin_nodes:
		if not is_instance_valid(mi):
			continue
		var mname := String(mi.mesh.surface_get_material(0).resource_name)
		if mname.begins_with("rider.short02") or mname.begins_with("rider.eyebrow"):
			mi.visible = not on
		else:
			mi.set_surface_override_material(0, _skin_mat(mname.begins_with("rider.low-poly")) if on else null)


## Farbe am Handy 1K, sonst 2K; feine Hautstruktur und Rauheit überall gleich (Nutzervorgabe: auch im Web und am Handy).
static func _skin_mat(eye: bool) -> StandardMaterial3D:
	if _skin_mats.has(eye):
		return _skin_mats[eye]
	const DIR := "res://assets/characters/haut_neu_"
	var m := StandardMaterial3D.new()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if eye:
		m.albedo_texture = load(DIR + "auge.jpg")
		m.roughness = 0.25
	else:
		var phone := OS.has_feature("web_android") or OS.has_feature("web_ios") or OS.has_feature("mobile")
		m.albedo_texture = load(DIR + ("1k.jpg" if phone else "2k.jpg"))
		m.normal_enabled = true
		m.normal_texture = load(DIR + "normal.jpg")
		m.normal_scale = 0.35
		m.roughness = 1.0
		m.roughness_texture = load(DIR + "rau.jpg")
	_skin_mats[eye] = m
	if not eye:
		DemoLook.skin(m)
	return m


## Nikolaus-Kostüm: eigene Datei mit denselben Knochen, die Netze hängen am Skelett der Figur, solange man es trägt.
func _costume(n: Node) -> void:
	var skel := HumanRig.find_skeleton(n)
	var on := top == GameSettings.TOPS
	if skel == null or on == skel.has_node("top_nikolaus"):
		return
	if not on:
		for c in skel.get_children():
			if String(c.name).ends_with("_nikolaus"):
				skel.remove_child(c)
				c.queue_free()
		return
	var fig := (load(COSTUME) as PackedScene).instantiate()
	for mi: MeshInstance3D in fig.find_children("*_nikolaus", "MeshInstance3D", true, false):
		mi.owner = null
		mi.get_parent().remove_child(mi)
		skel.add_child(mi)
		mi.skeleton = NodePath("..")
	fig.free()


func _dress(n: Node) -> void:
	if n is MeshInstance3D:
		_dress_mesh(n as MeshInstance3D)
		_cut_skin(n as MeshInstance3D)
	for c in n.get_children():
		_dress(c)


## Verdeckte Dreiecke weglassen: Füße in den Bindungen (hide_feet; Dreiecke, die ganz an den Fuß-Knochen hängen – sonst stoßen
## Rist, Zehen oder Ferse durch den Schuh, der Knöchel bleibt) und Haut unter dem Oberteil (_under_top; stach an der Achsel durch).
## Gekürztes Netz je Original-Netz und Bedeckung einmal gebaut und geteilt.
static var _cut_cache := {}      # [Original, Füße?, Ärmel] -> gekürztes Netz
static var _cut_from := {}       # gekürztes Netz -> Original
const SHORT_SLEEVE := 0.125      # m ab der Schulter: so weit deckt jeder kurze Ärmel die Haut sicher
const LONG_SLEEVE := 0.49        # ... und jeder lange

func _cut_skin(mi: MeshInstance3D) -> void:
	var full := _cut_from.get(mi.mesh, mi.mesh) as ArrayMesh
	if full == null or mi.skin == null:
		return
	var sleeve := 0.0
	var m0 := full.surface_get_material(0) if full.get_surface_count() > 0 else null
	if top > 0 and m0 and m0.resource_name.begins_with("rider.body"):
		sleeve = LONG_SLEEVE if TOPS[clampi(top, 0, TOPS.size() - 1)].get("long", false) else SHORT_SLEEVE
	if not hide_feet and sleeve == 0.0:
		mi.mesh = full
		return
	var key := [full, hide_feet, sleeve]
	if _cut_cache.has(key):
		mi.mesh = _cut_cache[key]
		return
	var skel := mi.get_node_or_null(mi.skeleton) as Skeleton3D
	var arm := []                  # Schulter, Ellbogen, Hand, Hals (Ruhelage)
	if sleeve > 0.0:
		for bname: String in ["upperarm_l", "lowerarm_l", "hand_l", "neck_01"]:
			arm.append(skel.get_bone_global_rest(skel.find_bone(bname)).origin)
	var foot := {}                 # Bind-Index -> Fuß-Knochen?
	for b in mi.skin.get_bind_count():
		var bname := String(mi.skin.get_bind_name(b))
		if bname == "" and skel:
			bname = skel.get_bone_name(mi.skin.get_bind_bone(b))
		foot[b] = hide_feet and bname in FOOT_BONES
	var cut := ArrayMesh.new()
	for i in full.get_blend_shape_count():       # Mimik (FaceMimik) behalten
		cut.add_blend_shape(full.get_blend_shape_name(i))
	cut.blend_shape_mode = full.blend_shape_mode
	var removed := 0
	for s in full.get_surface_count():
		var arr := full.surface_get_arrays(s)
		var fmt := full.surface_get_format(s)
		var per := 8 if fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS else 4
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		if bones.is_empty() or idx.is_empty():
			cut.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, full.surface_get_blend_shape_arrays(s), {}, fmt & ~Mesh.ARRAY_FORMAT_VERTEX)
			cut.surface_set_material(s, full.surface_get_material(s))
			continue
		var in_foot := PackedByteArray()
		in_foot.resize(bones.size() / per)
		for v in in_foot.size():
			var w := 0.0
			for k in per:
				if foot.get(bones[v * per + k], false):
					w += weights[v * per + k]
			in_foot[v] = 1 if w > 0.5 or (sleeve > 0.0 and _under_top(arr[Mesh.ARRAY_VERTEX][v], arm, sleeve)) else 0
		var keep := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			if in_foot[idx[t]] and in_foot[idx[t + 1]] and in_foot[idx[t + 2]]:
				removed += 1
				continue
			keep.append(idx[t])
			keep.append(idx[t + 1])
			keep.append(idx[t + 2])
		arr[Mesh.ARRAY_INDEX] = keep
		cut.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, full.surface_get_blend_shape_arrays(s), {}, fmt & ~Mesh.ARRAY_FORMAT_VERTEX)
		cut.surface_set_material(s, full.surface_get_material(s))
	if removed == 0:
		cut = full
	_cut_cache[key] = cut
	_cut_from[cut] = full
	mi.mesh = cut


## Hautpunkt p (Ruhelage) sicher unter dem Oberteil? arm = [Schulter, Ellbogen, Hand, Hals], sleeve = Ärmellänge in m.
static func _under_top(p: Vector3, arm: Array, sleeve: float) -> bool:
	var q := Vector3(absf(p.x), p.y, p.z)
	var sh: Vector3 = arm[0]
	if q.x > sh.x + 0.05:
		var el: Vector3 = arm[1]
		var up := el - sh
		var low: Vector3 = arm[2] - el
		var a := (q - sh).dot(up.normalized())
		var b := (q - el).dot(low.normalized())
		var d1 := q.distance_to(sh + up.normalized() * clampf(a, 0.0, up.length()))
		var d2 := q.distance_to(el + low.normalized() * clampf(b, 0.0, low.length()))
		return (a if d1 <= d2 else up.length() + b) < sleeve
	var neck: Vector3 = arm[3]          # vorne = +Z: Kragen fällt nach vorne ab (SHIRT_NECK_* in build_character.py)
	return p.y > 1.0 and p.y < neck.y - 0.03 - 0.5 * (p.z - neck.z)


func _dress_mesh(mi: MeshInstance3D) -> void:
	var mat0 := mi.mesh.surface_get_material(0) if mi.mesh and mi.mesh.get_surface_count() > 0 else null
	if mat0:
		for p: String in ["rider.body", "rider.low-poly", "rider.short02", "rider.eyebrow"]:
			if mat0.resource_name.begins_with(p):
				_skin_nodes.append(mi)
	var lname := String(mi.name).to_lower()
	# Hose/Oberteil zur Auswahl; Unterschenkel-Haut nur zu den Boardshorts, sonst steckt sie in der Hose
	var cloth := {}
	if "boardshorts" in lname:
		mi.visible = pants < 2
		cloth = {"albedo": SHORTS_COLORS[mini(pants, 1)], "legs": true, "folds": 1.0}
	elif "legs_lower" in lname:
		mi.visible = pants < 2
	elif "trousers_long" in lname:
		mi.visible = pants == 2
		cloth = {"albedo": TROUSERS_COLOR, "legs": true, "folds": 1.3}
	elif lname == "trousers_nikolaus":
		cloth = {"albedo": COSTUME_RED, "legs": true, "folds": 1.4}
	elif lname == "bart_nikolaus":
		var hair := ShaderMaterial.new()
		hair.shader = load("res://shaders/beard.gdshader")
		hair.set_shader_parameter("haar", (mat0 as BaseMaterial3D).albedo_texture)
		mi.set_surface_override_material(0, hair)
		return
	elif "neoprene" in lname:
		mi.visible = pants == 3
		cloth = {"albedo": NEOPRENE_COLOR, "legs": true, "flutter": 0.0, "roughness": 0.45, "specular": 0.55, "folds": 0.35}
	elif lname.begins_with("leute_shirt"):           # Leute am See (build_leute.py): Farben je Figur
		cloth = {"albedo": vest_color, "legs": false, "roughness": 0.85, "wind_amp": 0.02, "sag": 0.03, "folds": 1.15}
	elif lname.begins_with("leute_weste"):           # weiter unten bekommt sie ihr Design
		mi.visible = vest_over
	elif lname.begins_with("leute_shorts"):
		cloth = {"albedo": shorts_color, "legs": true, "folds": 1.0}
	elif lname.begins_with("top_"):
		var t: Dictionary = TOPS[clampi(top, 0, TOPS.size() - 1)]
		mi.visible = lname in t.get("meshes", [])
		if mi.visible:
			cloth = {"albedo": t["color"], "legs": false, "roughness": 0.85, "wind_amp": 0.02, "sag": 0.03}
			for k: String in ["logo_chest", "logo_back", "logo_color", "patch_color", "folds", "seam", "rib", "roughness", "specular"]:
				if t.has(k):
					cloth[k] = t[k]
	elif lname == "vest":
		# unter T-Shirt/Hoodie ganz verdeckt (das Oberteil hat ihre Form), sonst blitzt sie durch
		mi.visible = top == 0 or TOPS[clampi(top, 0, TOPS.size() - 1)].get("under_vest", false)
	if not cloth.is_empty():
		var m := ShaderMaterial.new()
		m.shader = CLOTH_SHADER
		for k: String in cloth:
			if k != "legs":
				m.set_shader_parameter(k, cloth[k])
		_cloth.append([m, cloth["legs"]])
		var trim: ShaderMaterial = null          # Pelzbesatz bewegt sich mit dem Stoff
		for si in mi.mesh.get_surface_count():
			var sname := mi.mesh.surface_get_material(si).resource_name if mi.mesh.surface_get_material(si) else ""
			if sname.begins_with("nikolaus_pelz"):
				trim = SantaHat.fur()
				for k: String in ["flutter", "sag", "wind_amp"]:
					if cloth.has(k):
						trim.set_shader_parameter(k, cloth[k])
				mi.set_surface_override_material(si, trim)
				_cloth.append([trim, cloth["legs"]])
			elif not (sname.begins_with("nikolaus_leder") or sname.begins_with("nikolaus_gold")):
				mi.set_surface_override_material(si, m)
		if sim_rig and mi.visible and not _phone():
			var sim := ClothSim.garment(sim_rig, mi, m, trim)
			if sim:
				_sims.append(sim)
		return
	# Impact-Weste: Design per Shader (Außenseite, Reißverschluss), Futter und Einfassung in Designfarben
	var design: Dictionary = VEST_DESIGNS[clampi(vest, 0, VEST_DESIGNS.size() - 1)] if vest_own.is_empty() else vest_own
	for si in mi.mesh.get_surface_count():
		var sm := mi.mesh.surface_get_material(si)
		if sm == null:
			continue
		var mname := sm.resource_name
		if mname.begins_with("vest_print") or mname.begins_with("vest_zip"):
			var vm := ShaderMaterial.new()
			vm.shader = VEST_SHADER
			if mname.begins_with("vest_zip"):
				vm.set_shader_parameter("zip", true)
			for k: String in design:
				if k == "body":
					vm.set_shader_parameter("body_color", design[k])
				elif k == "yoke" or k == "side" or k == "split":
					vm.set_shader_parameter(k + "_color", design[k])
					if k == "split":
						vm.set_shader_parameter("split", true)
				elif k != "trim" and k != "lining":
					vm.set_shader_parameter(k, design[k])
			mi.set_surface_override_material(si, vm)
		elif (mname.begins_with("vest_lining") or mname.begins_with("vest_trim")) and sm is StandardMaterial3D:
			var m := (sm as StandardMaterial3D).duplicate() as StandardMaterial3D
			m.albedo_color = design["lining"] if mname.begins_with("vest_lining") else design["trim"]
			mi.set_surface_override_material(si, m)
	# andere Figuren: T-Shirt in Westenfarbe, Hose eingefärbt
	var tint := Color.WHITE
	if "shirt" in lname or "top" in lname:
		tint = vest_color.lerp(Color.BLACK, 0.25)
	elif "pants" in lname or "shorts" in lname:
		tint = shorts_color
	if tint != Color.WHITE:
		for si in mi.mesh.get_surface_count():
			var m := mi.get_active_material(si)
			if m is StandardMaterial3D:
				var d := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
				d.albedo_color = tint
				mi.set_surface_override_material(si, d)


static func _phone() -> bool:
	return OS.has_feature("web_android") or OS.has_feature("web_ios") or OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()


## Figur wurde umgesetzt (Neustart): Stoff fängt glatt am Körper an, statt aus der alten Bewegung auszuschwingen.
func settle() -> void:
	for s in _sims:
		s.settle()


func has_cloth() -> bool:
	return not _cloth.is_empty()


## Je Bild: wind = Luft relativ zur Figur (Welt, m/s), accel = Beschleunigung der Figur (Welt, m/s²),
## torso_up / legs_up = Achsen von Rumpf bzw. Oberschenkeln (Welt, Knie -> Hüfte).
func update_cloth(wind: Vector3, accel: Vector3, torso_up: Vector3, legs_up: Vector3, delta := 0.0) -> void:
	if _skin_shown != SKIN_NEW:
		_apply_skin()
	var g := (Vector3(0.0, -G, 0.0) - accel) / G
	_phase = fmod(_phase + delta * (7.0 + 16.0 * clampf(wind.length() / 10.0, 0.0, 1.6)), 200.0 * PI)
	for e: Array in _cloth:
		var m: ShaderMaterial = e[0]
		m.set_shader_parameter("wind", wind)
		m.set_shader_parameter("phase", _phase)
		m.set_shader_parameter("gravity", g)
		m.set_shader_parameter("body_up", legs_up if e[1] else torso_up)
	if delta > 0.0:
		for s in _sims:
			s.step_ride(delta, wind, [g + torso_up, g + legs_up])


## Achsen aus dem Skelett (Welt): [Rumpf (Becken -> Hals), Oberschenkel (Knie -> Hüfte)].
static func body_axes(skel: Skeleton3D) -> Array:
	var xf := skel.global_transform
	var p := func(b: String) -> Vector3:
		var i := skel.find_bone(b)
		return xf * skel.get_bone_global_pose(i).origin if i >= 0 else xf.origin
	var pelvis: Vector3 = p.call("pelvis")
	var knees: Vector3 = (p.call("calf_l") + p.call("calf_r")) * 0.5
	var torso: Vector3 = p.call("neck_01") - pelvis
	var legs: Vector3 = (p.call("thigh_l") + p.call("thigh_r")) * 0.5 - knees
	return [torso.normalized() if torso.length() > 0.01 else Vector3.UP,
		legs.normalized() if legs.length() > 0.01 else Vector3.UP]
