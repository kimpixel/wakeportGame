class_name SupStroke
extends RefCounted
## Stehend paddeln auf dem SUP: Haltung für die eigene Figur (BeachSupRide) und die Paddler auf dem See (Person "sup"), dazu Paddel und
## Bretter in mehreren Farben. Alles im Raum der Figur: Füße (Deck) bei 0, Blick nach +Z.
## Arme und Hände bleiben immer vor Brust und Kopf: der Griff liegt mindestens 45 cm vor der Körpermitte (nach Änderungen an KEYS
## prüfen: tools/animation/sup_haltung.gd misst den Abstand und zeigt alle Stellen im Zug nebeneinander).

const PADDLE_GLB := "res://assets/characters/sup_paddel.glb"      # tools/strand/build_sup.py -- paddel …
const LENGTH := 1.995                # m: Paddel bis zum Griff
const LOW := 1.42                    # m: untere Hand am Schaft, ab Blattende
const SHOULDER := 1.475              # m: Schulterhöhe der eigenen Figur (rider.glb)
const DECK := 0.11                   # m: Standfläche über dem Wasser
const SWITCH := 4                    # Züge auf einer Seite, dann wechselt das Paddel
const GLIDE := 0.78                  # Stelle im Zug, an der man das Paddel beim Gleiten hält

## Ein Zug auf der linken Seite (rechts gespiegelt): [Stelle 0..1, Griff (obere Hand), Blattende (gibt die Richtung vor, die Länge kommt
## vom Paddel), Körper (vorgebeugt, zur Paddelseite gedreht, in die Knie)]. 0 eintauchen, 0,1–0,46 durchziehen, danach außen herum nach vorn.
const KEYS := [
	[0.00, Vector3(-0.07, 1.73, 0.54), Vector3(0.46, -0.10, 1.05), Vector3(0.28, 0.13, 0.03)],
	[0.10, Vector3(-0.08, 1.54, 0.60), Vector3(0.47, -0.40, 0.90), Vector3(0.34, 0.13, 0.06)],
	[0.28, Vector3(-0.06, 1.46, 0.60), Vector3(0.47, -0.45, 0.52), Vector3(0.30, 0.00, 0.07)],
	[0.46, Vector3(-0.06, 1.52, 0.57), Vector3(0.46, -0.42, 0.16), Vector3(0.16, -0.15, 0.03)],
	[0.57, Vector3(-0.12, 1.70, 0.55), Vector3(0.56, -0.10, -0.02), Vector3(0.08, -0.13, 0.01)],
	[0.78, Vector3(-0.20, 1.74, 0.52), Vector3(0.72, -0.02, 0.48), Vector3(0.08, 0.05, 0.00)],
]
const REST := [Vector3(-0.02, 1.55, 0.48), Vector3(0.48, -0.40, 0.42), Vector3(0.05, 0.04, 0.0)]      # Pause: Blatt ruht im Wasser
const OVER := [Vector3(0.0, 2.10, 0.56), Vector3(0.0, 0.15, 0.80)]      # Seitenwechsel: Paddel senkrecht vor dem Körper

## Farben der Bretter auf dem See: [Weiß wird zu, Streifen]. Die Leih-SUPs am Steg behalten das Bild aus Blender.
const COLORS := [
	[Color(0.98, 0.62, 0.20), Color(0.98, 0.92, 0.75)],      # orange
	[Color(0.24, 0.62, 0.90), Color(0.99, 0.80, 0.22)],      # blau, gelbe Streifen
	[Color(1.00, 0.84, 0.28), Color(0.90, 0.25, 0.18)],      # gelb, rote Streifen
	[Color(0.95, 0.42, 0.42), Color(1.00, 0.86, 0.80)],      # koralle
	[Color(0.45, 0.78, 0.48), Color(0.95, 0.95, 0.55)],      # grün
	[Color(1.00, 1.00, 1.00), Color(0.95, 0.35, 0.55)],      # weiß, rosa Streifen
]
const SHADER := preload("res://shaders/sup.gdshader")

static var _mats: Array[ShaderMaterial] = []
static var _paddle: Mesh


# ---------------------------------------------------------------- Brett und Paddel

static func board_mesh() -> Mesh:
	return BeachProps.load_meshes("sup").get("sup")


static func paddle_mesh() -> Mesh:
	if _paddle == null and ResourceLoader.exists(PADDLE_GLB):
		var scene := (load(PADDLE_GLB) as PackedScene).instantiate()
		_paddle = (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		scene.free()
	return _paddle


## Umgefärbtes Material für Brett und Paddel, je Farbe eines.
static func material(i: int) -> ShaderMaterial:
	if _mats.is_empty():
		var src := board_mesh().surface_get_material(0) as BaseMaterial3D
		for c: Array in COLORS:
			var m := ShaderMaterial.new()
			m.shader = SHADER
			m.set_shader_parameter("bild", src.albedo_texture)
			m.set_shader_parameter("grund", c[0])
			m.set_shader_parameter("streifen", c[1])
			_mats.append(m)
	return _mats[posmod(i, _mats.size())]


# ---------------------------------------------------------------- Haltung

## Griff, Blattende und Körper an dieser Stelle im Zug (linke Seite).
static func key(c: float) -> Array:
	var n := KEYS.size()
	var i := n - 1
	for k in n:
		if c >= float(KEYS[k][0]):
			i = k
	var a: Array = KEYS[i]
	var b: Array = KEYS[(i + 1) % n]
	var pre: Array = KEYS[posmod(i - 1, n)]
	var post: Array = KEYS[(i + 2) % n]
	var bt := fposmod(float(b[0]) - float(a[0]), 1.0)
	var pt := -fposmod(float(a[0]) - float(pre[0]), 1.0)
	var qt := bt + fposmod(float(post[0]) - float(b[0]), 1.0)
	var w := (c - float(a[0])) / bt
	var out := []
	for k in [1, 2, 3]:
		out.append((a[k] as Vector3).cubic_interpolate_in_time(b[k], pre[k], post[k], w, bt, pt, qt))
	return out


## Paddel und Körper: [Blattende, Richtung zum Griff, Körper], Seite eingerechnet, size = Maßstab der Figur,
## fit = Körpergröße (fit_of): kleinere Leute greifen tiefer und haben ein kürzer eingestelltes Paddel. work 0 ruht .. 1 paddelt, still 1 = steht (Blatt im Wasser),
## wide = weiter Bogenschlag, sw = Paddelseite (-1 rechts, 1 links, dazwischen geht das Paddel vor dem Körper herum).
static func frame(cycle: float, work: float, still: float, wide: float, sw: float, size := 1.0, fit := 1.0) -> Array:
	var k := key(cycle)
	var arc := sin(PI * clampf((cycle - 0.05) / 0.45, 0.0, 1.0)) * wide
	k[1] += Vector3(0.40, 0.05, 0.0) * arc                   # weiter Bogen: Blatt weit außen, Schaft flacher
	k[2] += Vector3(0.0, 0.10, 0.04) * arc
	if work < 1.0:
		var glide := key(GLIDE)
		var w := smoothstep(0.0, 1.0, work)
		for i in 3:
			k[i] = ((glide[i] as Vector3).lerp(REST[i], still)).lerp(k[i], w)
	var over := 1.0 - sw * sw                               # Seitenwechsel: vor dem Körper über die Nase
	for i in 2:
		var p: Vector3 = k[i]
		k[i] = Vector3(p.x * sw, lerpf(p.y, (OVER[i] as Vector3).y, over), lerpf(p.z, (OVER[i] as Vector3).z, over))
	k[0] *= fit
	var dir := ((k[0] as Vector3) - (k[1] as Vector3)).normalized()
	var body: Vector3 = k[2]
	return [(k[0] as Vector3) - dir * LENGTH * fit / size, dir, Vector3(body.x, body.y * sw, body.z)]


## Schulterhöhe gegenüber der eigenen Figur, für die KEYS gemacht sind.
static func fit_of(rig: HumanRig) -> float:
	return rig.rest_global("upperarm_l").origin.y / SHOULDER


## Füße nebeneinander quer zur Mitte, Knie weich, Oberkörper folgt dem Zug und bleibt senkrecht, wenn das Brett schaukelt.
static func pose_body(rig: HumanRig, body: Vector3, sw: float, work: float, t: float) -> void:
	var up := (rig.skeleton.global_transform.basis.inverse() * Vector3.UP).normalized()
	var level := Quaternion(Vector3.UP, up).slerp(Quaternion.IDENTITY, 0.15)
	var breath := sin(t * 1.6)
	var hip := rig.rest_global("pelvis").origin
	hip.y -= 0.045 + body.z + 0.004 * breath
	hip.z -= 0.16 * body.x                                   # Gegengewicht zum Vorbeugen
	hip.x += 0.02 * sw * work
	rig.set_pelvis(level * hip, Basis(level * Quaternion(Vector3.UP, -body.y * 0.25) * Quaternion(Vector3.RIGHT, body.x * 0.55)))
	rig.bend_spine(Quaternion(Vector3.UP, -body.y) * Quaternion(Vector3.RIGHT, body.x * 0.7 + 0.01 * breath))
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		var foot := rig.rest_global("foot_" + side).origin
		foot.x = sx * 0.17
		rig.leg(side, foot, foot + Vector3(sx * 0.45, 0.5, 1.0))


## Paddel hinlegen und beide Hände daran. size = Größe der Figur (das Paddel bleibt gleich lang), on = 0: nur die rechte Hand (zu Fuß).
static func hold(rig: HumanRig, paddle: Node3D, tip: Vector3, dir: Vector3, sw: float, on := 1.0, size := 1.0, fit := 1.0) -> void:
	var g := rig.skeleton.global_transform
	var x := dir.cross(Vector3.BACK).normalized()
	paddle.global_transform = Transform3D((g.basis.orthonormalized() * Basis(x, dir, x.cross(dir))).orthonormalized().scaled(Vector3.ONE * fit), g * tip)
	var top := (sw + 1.0) * 0.5                             # 0 = rechts gepaddelt: rechte Hand unten, linke oben
	var over := (1.0 - sw * sw) * on
	for side: String in ["r", "l"]:
		var sx := 1.0 if side == "l" else -1.0
		var up := smoothstep(0.0, 1.0, top if side == "r" else 1.0 - top)
		var bar := dir.slerp((-sx * x).normalized(), smoothstep(0.55, 1.0, up))      # oben quer auf dem Griff, sonst um den Schaft
		var at := tip + dir * (lerpf(LOW, LENGTH, up) / size - (0.45 + 0.06 * sx) * over) * fit      # beim Seitenwechsel tiefer am Schaft, Hände übereinander
		var sh := rig.global_pose("upperarm_" + side).origin
		var before := rig.snapshot() if side == "l" and on < 1.0 else []
		rig.grip(side, at, bar, sh + Vector3(sx * lerpf(0.75, 0.6, up), lerpf(-0.45, -0.25, up), lerpf(-0.30, 0.0, up)), 0.5)
		if not before.is_empty():
			rig.blend_arms_from(before, 1.0 - on, side)
