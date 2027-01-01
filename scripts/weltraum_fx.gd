class_name WeltraumFx
extends Node3D
## Szenario „Weltraum“: Glashelme auf allen Köpfen, Kristalle am Ufer, schwebende Felsbrocken über dem Wald, Sternenstaub am Brett, Ufos statt
## Flugzeugen, Funk. Nur Optik und Ton, gefahren wird wie auf Wasser (keine Kollision, normale Schwerkraft, dieselben Ranglisten). Den Rest
## rechnen die Shader: Himmel weltall.gdshaderinc, See weltraum_see.gdshaderinc, Features feature_weltall.gdshaderinc. Entsteht erst, wenn das
## Szenario zum ersten Mal läuft.

static var NEBULA := 1.0        # Leuchten der Nebel am Himmel
static var STARS := 1.0         # Helligkeit der Sterne
static var MIRROR := 1.0        # Spiegelbild des Himmels im See
static var DEPTH := 1.0         # Nebel unter der Oberfläche
static var DUST := 1.0          # Sternenstaub im Wasser
static var TRAIL := 1.0         # Leuchten der Spur
static var NEON := 1.0          # Leuchtstreifen und Röhren der Features
static var CHIPS := 1.0         # Funken am Brett
static var HELMETS := true      # Glashelme
static var SOUND := 1.0         # Klangteppich und Funk

const FUNK := Vector2(22.0, 55.0)     # s zwischen zwei Funksprüchen
const AREA := Rect2(-170.0, -330.0, 300.0, 400.0)
const HELM_R := 0.205                 # m

var weather: Weather
var water: Water
var terrain: Terrain
var buoys: TurnBuoys
var sfx: Sfx
var airplanes: Airplanes
var riders: Array[Rider] = []

var active := false
var _deko: Node3D
var _chips: Array[CPUParticles3D] = []
var _helme: Array[BoneAttachment3D] = []
var _helm_mesh: SphereMesh
var _next_funk := 6.0
var _zufall := RandomNumberGenerator.new()     # eigener Zufall: der gemeinsame steuert auch den NPC-Fahrer
var _look := []


## F4-Panel: die Werte holt sich _process.
static func debug_changed() -> void:
	pass


## Bild der ganzen Himmelskugel mit Nebeln und Planeten, einmal gerechnet (Himmel und See lesen daraus). Weather ruft das, sobald das
## Szenario gewählt ist, damit es beim Überblenden schon da ist.
static func nebel_karte(host: Node, sonne: Vector3, berg: Vector3) -> Texture2D:
	var breit := 1024 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 2048
	var vp := SubViewport.new()
	vp.size = Vector2i(breit, breit / 2)
	vp.disable_3d = true
	vp.use_hdr_2d = true
	vp.gui_disable_input = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/nebelkarte.gdshader")
	m.set_shader_parameter("sonne", sonne)
	m.set_shader_parameter("berg", berg)
	var feld := ColorRect.new()
	feld.size = Vector2(vp.size)
	feld.material = m
	vp.add_child(feld)
	host.add_child(vp)
	return vp.get_texture()


## Weather.changed (im Übergang in der Mitte).
func apply_season(w: Weather) -> void:
	var on := w.weltall > 0.0
	if on and _deko == null:
		_build()
	if on != active:
		active = on
		buoys.set_weltall(on)
		sfx.set_weltall(on)
		airplanes.set_ufo(on, sfx.make_ufo_loop() if on else null)
		_look = []
		_helme_an(on)
	if _deko == null:
		return
	_deko.visible = on
	for c in _chips:
		c.emitting = false


func _build() -> void:
	_deko = Node3D.new()
	add_child(_deko)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1969
	_build_kristalle(rng)
	_build_brocken(rng)
	var korn := SphereMesh.new()
	korn.radius = 0.5
	korn.height = 1.0
	korn.radial_segments = 6
	korn.rings = 3
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.render_priority = 10                     # nach dem durchsichtigen Wasser, wie die Tropfen
	korn.material = m
	var bunt := Gradient.new()
	bunt.offsets = PackedFloat32Array([0.0, 0.4, 0.7, 1.0])
	bunt.colors = PackedColorArray([Color(0.3, 0.85, 1.0), Color(0.75, 0.5, 1.0), Color(1.0, 0.55, 0.85), Color(1.0, 0.95, 0.8)])
	var aus := Gradient.new()
	aus.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	aus.colors = PackedColorArray([Color(1.6, 1.6, 1.6, 1.0), Color(1.2, 1.2, 1.2, 0.8), Color(0.4, 0.4, 0.4, 0.0)])
	for r in riders:
		var c := CPUParticles3D.new()
		c.mesh = korn
		c.amount = 90
		c.lifetime = 1.5
		c.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		c.emission_box_extents = Vector3(0.5, 0.02, 0.5)
		c.spread = 46.0
		c.gravity = Vector3(0.0, -1.4, 0.0)            # schwebt lange nach
		c.scale_amount_min = 0.012
		c.scale_amount_max = 0.034
		c.color_initial_ramp = bunt
		c.color_ramp = aus
		c.local_coords = false
		c.emitting = false
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(c)
		_chips.append(c)
		r.body_splashed.connect(func(k: float) -> void:
			if active and r.visible and not r.is_npc:
				sfx.sternenklang(0.4 + 0.6 * k))


static func material(art: int, radius := 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/himmelskoerper.gdshader")
	m.set_shader_parameter("art", art)
	m.set_shader_parameter("radius", radius)
	return m


func _streu(mesh: Mesh, art: int, pts: Array[Transform3D]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = pts.size()
	for i in pts.size():
		mm.set_instance_transform(i, pts[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = material(art)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_deko.add_child(mi)


## Büschel aus sechskantigen Kristallen, ca. 1,6 m hoch, flache Flächen.
func _kristall_netz() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0xFFFFFFFF)
	for s: Array in [[0.0, 0.0, 0.0, 0.0, 1.6, 0.2], [0.22, 0.05, 0.35, 0.1, 1.05, 0.14], [-0.2, 0.1, -0.4, 0.15, 1.2, 0.15],
			[0.04, -0.22, 0.1, -0.5, 0.85, 0.12], [-0.12, -0.16, -0.55, -0.4, 0.7, 0.1], [0.16, 0.22, 0.45, 0.6, 0.6, 0.09]]:
		var achse := Vector3(s[2], 1.0, s[3]).normalized()
		var quer := achse.cross(Vector3.BACK).normalized()
		var b := Basis(quer, achse, quer.cross(achse))
		var fuss := Vector3(s[0], -0.25, s[1])
		var lang: float = s[4]
		var dick: float = s[5]
		for i in 6:
			var w0 := TAU * i / 6.0
			var w1 := TAU * (i + 1) / 6.0
			var r0 := Vector3(cos(w0), 0.0, sin(w0))
			var r1 := Vector3(cos(w1), 0.0, sin(w1))
			var a := fuss + b * (r0 * dick * 0.8)
			var a1 := fuss + b * (r1 * dick * 0.8)
			var o := fuss + b * (r0 * dick + Vector3.UP * lang * 0.8)
			var o1 := fuss + b * (r1 * dick + Vector3.UP * lang * 0.8)
			var spitze := fuss + b * (Vector3(dick * 0.3, lang + 0.25, 0.0))
			for v: Vector3 in [a, a1, o1, a, o1, o, o, o1, spitze]:
				st.add_vertex(v)
	st.generate_normals()
	return st.commit()


## Leuchtende Kristalle vor dem Waldrand und im Uferstreifen, nie am Strand, nie auf oder zwischen den Bahnen.
func _build_kristalle(rng: RandomNumberGenerator) -> void:
	var land: Array[Transform3D] = []
	var ufer: Array[Transform3D] = []
	for k in 12000:
		if land.size() >= 130 and ufer.size() >= 70:
			break
		var x := rng.randf_range(AREA.position.x, AREA.end.x)
		var z := rng.randf_range(AREA.position.y, AREA.end.y)
		if terrain.at_beach(x, z):
			continue
		var dreh := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.2, 0.2))
		if Lake.in_lake(x, z, 0.5):
			if ufer.size() >= 70 or Lake.in_lake(x, z, 6.0) or (x > -18.0 and x < 52.0 and z < 10.0):
				continue
			ufer.append(Transform3D(dreh * Basis.from_scale(Vector3.ONE * rng.randf_range(0.5, 1.1)), Vector3(x, 0.05, z)))
		elif land.size() < 130 and Geo.in_area(x, z) and Geo.height(x, z) > 0.25 and terrain.near_water(x, z, 7.0) and terrain.forest_near(x, z):
			land.append(Transform3D(dreh * Basis.from_scale(Vector3.ONE * rng.randf_range(0.8, 2.3)), Vector3(x, Geo.height(x, z), z)))
	var netz := _kristall_netz()
	_streu(netz, 0, land)
	_streu(netz, 0, ufer)


## Felsbrocken, die hoch über dem Wald schweben (Form und Bewegung: himmelskoerper.gdshader).
func _build_brocken(rng: RandomNumberGenerator) -> void:
	var kugel := SphereMesh.new()
	kugel.radius = 1.0
	kugel.height = 2.0
	kugel.radial_segments = 40
	kugel.rings = 22
	kugel.custom_aabb = AABB(Vector3.ONE * -1.8, Vector3.ONE * 3.6)
	var pts: Array[Transform3D] = []
	for k in 4000:
		if pts.size() >= 46:
			break
		var x := rng.randf_range(AREA.position.x - 60.0, AREA.end.x + 60.0)
		var z := rng.randf_range(AREA.position.y - 60.0, AREA.end.y + 60.0)
		if Lake.in_lake(x, z, -14.0) or (x > -40.0 and x < 60.0 and z > -20.0):
			continue
		var g := rng.randf_range(1.2, 2.6) if rng.randf() < 0.7 else rng.randf_range(3.5, 6.5)
		var b := Basis(Vector3.RIGHT, rng.randf_range(-0.5, 0.5))
		pts.append(Transform3D(b * Basis.from_scale(Vector3(g, g * rng.randf_range(0.6, 0.95), g)), Vector3(x, rng.randf_range(34.0, 62.0) + g, z)))
	_streu(kugel, 1, pts)


# ---------------------------------------------------------------- Glashelme

## Jede Figur im Spiel bekommt eine Glaskugel um den Kopf, auch wer erst später dazukommt.
func _helme_an(on: bool) -> void:
	var tree := get_tree()
	if on and not tree.node_added.is_connected(_neu):
		tree.node_added.connect(_neu)
		for s in tree.root.find_children("*", "Skeleton3D", true, false):
			_aufsetzen(s)
	elif not on and tree.node_added.is_connected(_neu):
		tree.node_added.disconnect(_neu)
	_helme = _helme.filter(func(h: Variant) -> bool: return is_instance_valid(h))
	for h in _helme:
		h.visible = on and HELMETS


func _neu(n: Node) -> void:
	if n is Skeleton3D:
		_aufsetzen.call_deferred(n)


func _aufsetzen(n: Variant) -> void:
	if not is_instance_valid(n) or not (n as Node).is_inside_tree():
		return
	var skel := n as Skeleton3D
	if skel.has_meta("glashelm") or skel.get_viewport() != get_viewport():      # Vorschauen der Startseite: dort sucht man sich den Helm aus
		return
	var b := skel.find_bone("head")
	if b < 0:
		return
	var rest := skel.get_bone_global_rest(b)
	if rest.origin.y < 0.9 or rest.origin.y > 2.2:
		return
	skel.set_meta("glashelm", true)
	if _helm_mesh == null:
		_helm_mesh = SphereMesh.new()
		_helm_mesh.radius = HELM_R
		_helm_mesh.height = HELM_R * 2.0
		_helm_mesh.radial_segments = 32
		_helm_mesh.rings = 16
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/glashelm.gdshader")
		m.render_priority = 8                  # nach dem durchsichtigen Wasser, vor der Gischt
		_helm_mesh.material = m
	var att := BoneAttachment3D.new()
	att.bone_name = "head"
	skel.add_child(att)
	var mi := MeshInstance3D.new()
	mi.mesh = _helm_mesh
	mi.position = rest.basis.orthonormalized().inverse() * Vector3(0.0, 0.085, 0.025)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 70.0
	att.add_child(mi)
	att.visible = active and HELMETS
	_helme.append(att)


func _process(delta: float) -> void:
	if not active:
		return
	var look := [NEBULA, STARS, MIRROR, DEPTH, DUST, TRAIL, NEON, HELMETS]
	if look != _look:
		_look = look
		water.set_weltall_look(Vector4(MIRROR, DEPTH, DUST, TRAIL), weather.nebel)
		weather.set_weltall_look(Vector2(NEBULA, STARS))
		FeaturePart.set_neon(NEON)
		_helme_an(true)
	_next_funk -= delta
	if _next_funk <= 0.0:
		_next_funk = _zufall.randf_range(FUNK.x, FUNK.y)
		sfx.funk()
	for i in riders.size():
		var r := riders[i]
		var tempo := r.horizontal_speed()
		# nur wo das Brett wirklich im See liegt, nicht auf Features oder im Becken
		var im_see := r.mode == Rider.Mode.WATER and r.pos.y < 0.2 and tempo > 2.5 and r.is_visible_in_tree() and CHIPS > 0.0
		var c := _chips[i]
		c.emitting = im_see
		if im_see:
			c.global_position = r.visual_position() + Vector3(0.0, 0.03, 0.0)
			var v := Vector3(r.vel.x, 0.0, r.vel.z)
			c.direction = (v.normalized() * 0.4 + Vector3.UP).normalized()
			c.initial_velocity_min = 0.3 + tempo * 0.04
			c.initial_velocity_max = (0.8 + tempo * 0.16) * lerpf(0.8, 1.5, clampf(r.spray_strength, 0.0, 1.0))
			c.scale_amount_max = 0.034 * CHIPS
