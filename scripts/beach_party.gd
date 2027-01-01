class_name BeachParty
extends Node3D
## Feier an der Außenbar (nach einem Foto des Nutzers): Bierzeltgarnituren mit weißen Hussen in zwei Reihen vor dem Partyzelt, Läufer,
## Flaschen mit Gräsern und Mohn, Blumenketten, Lichterketten vom Zelt zur Bar und rund 25 Gäste. Nur im Strand-Modus, dort
## immer, in jedem Szenario (Nutzervorgabe); beim Fahren wird nichts davon geladen. Lichter und Ketten brennen, sobald es dunkel ist.
##  * Lage der Möbel: Blender-Master, Art "feier" (tools/strand/build_feier.py). Die Gäste sitzen auf den Bänken, die dort stehen.
##  * Gäste: GAESTE, dieselben Felder wie in BeachGuests._list(); aufgestellt und gerechnet werden sie dort (Zeile "feier" der Matrix DA)

const TISCH := Vector3(2.20, 0.76, 0.70)
const BANK := Vector3(2.20, 0.48, 0.27)
const KUEHL_X: Array[float] = [1.08, 2.85]
const KUEHL_DECK := 0.18
## Warmes Licht der Lichterketten auf Tischen und Leuten: Spiel-x, Höhe über dem Boden, z
const LICHTER := [Vector3(28.6, 2.5, 37.4), Vector3(25.0, 2.5, 36.2), Vector3(25.6, 2.4, 38.7), Vector3(22.6, 2.4, 37.9)]

const WEISS := Color(0.92, 0.91, 0.88)
const HELLBLAU := Color(0.62, 0.72, 0.84)
const NACHT := Color(0.07, 0.10, 0.18)
const SCHWARZ := Color(0.07, 0.07, 0.08)
const ANTHRAZIT := Color(0.20, 0.21, 0.23)
const CREME := Color(0.80, 0.74, 0.62)
const SALBEI := Color(0.55, 0.65, 0.52)
const GRUEN := Color(0.22, 0.48, 0.24)
const SENF := Color(0.82, 0.60, 0.14)
const BEERE := Color(0.50, 0.12, 0.22)
const ROSE := Color(0.84, 0.58, 0.58)
const JEANS := Color(0.24, 0.32, 0.44)
const FLIEDER := Color(0.60, 0.50, 0.70)

## Alle schick angezogen, leere Hände gibt es kaum. "kranz" = Blumenkette um den Hals.
const GAESTE := [
	# Barmann hinter dem Tresen (bar = Platz im Modell der Außenbar): mixt, wischt den Tresen, plaudert
	{"who": "guest_m4", "bar": Vector3(1.95, KUEHL_DECK, -1.80), "act": "bar", "tresen": 1.12, "shirt": SCHWARZ, "shorts": SCHWARZ, "hat": "kappe_klassisch", "logo": 3, "hcol": SCHWARZ},
	# Gedränge vor der Bar (Blick zum Tresen)
	{"who": "guest_m", "at": Vector2(26.35, 38.95), "face": Vector2(26.1, 40.2), "act": "", "shirt": ANTHRAZIT, "shorts": ANTHRAZIT},
	{"who": "guest_f3", "tall": 1.07, "at": Vector2(25.70, 39.05), "face": Vector2(25.5, 40.2), "act": "reden", "shirt": WEISS, "muster": 1, "mfarbe": SCHWARZ, "shorts": SCHWARZ, "stufe": 1},
	{"who": "guest_m4", "at": Vector2(24.95, 39.20), "face": Vector2(24.6, 40.4), "act": "trinken", "ding": "bier", "shirt": HELLBLAU, "shorts": CREME, "kranz": true},
	{"who": "guest_f2", "at": Vector2(24.25, 39.30), "face": Vector2(24.1, 40.5), "act": "", "shirt": SENF, "muster": 4, "mfarbe": BEERE, "shorts": SENF, "stufe": 1},
	{"who": "guest_m2", "at": Vector2(23.45, 39.45), "face": Vector2(23.4, 40.7), "act": "trinken", "ding": "bier", "hand": "l", "shirt": WEISS, "shorts": ANTHRAZIT, "stufe": 2},
	# zu dritt, plaudern mit dem Glas in der Hand
	{"who": "guest_f4", "at": Vector2(24.55, 38.25), "face": Vector2(23.9, 38.6), "act": "trinken_reden", "ding": "spritz", "shirt": SALBEI, "shorts": SALBEI, "kranz": true},
	{"who": "guest_m3", "at": Vector2(23.55, 38.75), "face": Vector2(24.2, 38.3), "act": "trinken_reden", "ding": "limo", "shirt": SCHWARZ, "shorts": Color(0.36, 0.47, 0.60)},
	{"who": "guest_f", "at": Vector2(23.70, 37.85), "face": Vector2(24.0, 38.5), "act": "trinken", "ding": "hugo", "shirt": WEISS, "shorts": JEANS, "stufe": 1},
	# das Paar im Vordergrund
	{"who": "guest_m4", "at": Vector2(22.15, 38.55), "face": Vector2(21.8, 37.7), "act": "trinken_reden", "ding": "bier", "shirt": HELLBLAU, "muster": 3, "mfarbe": WEISS, "shorts": GRUEN, "kranz": true, "stufe": 1},
	{"who": "guest_f3", "tall": 1.07, "at": Vector2(21.35, 37.95), "face": Vector2(22.2, 38.3), "act": "trinken_reden", "ding": "spritz", "hand": "l", "shirt": BEERE, "shorts": BEERE},
	{"who": "guest_m2", "at": Vector2(21.10, 38.95), "face": Vector2(21.8, 38.5), "act": "trinken", "ding": "bier", "shirt": WEISS, "shorts": NACHT, "kranz": true},
	# am westlichen Ende der Bar
	{"who": "guest_f", "at": Vector2(20.90, 40.60), "face": Vector2(20.4, 41.4), "act": "trinken_reden", "ding": "hugo", "shirt": NACHT, "muster": 4, "mfarbe": WEISS, "shorts": NACHT, "stufe": 2},
	{"who": "guest_m", "at": Vector2(20.15, 41.25), "face": Vector2(20.9, 40.7), "act": "reden", "shirt": WEISS, "shorts": CREME, "stufe": 2},
	# vor dem offenen Zelt
	{"who": "guest_m3", "at": Vector2(30.75, 40.35), "face": Vector2(30.6, 41.3), "act": "reden", "shirt": WEISS, "shorts": ANTHRAZIT},
	{"who": "guest_f2", "at": Vector2(30.45, 41.30), "face": Vector2(30.8, 40.5), "act": "trinken", "ding": "spritz", "shirt": ROSE, "shorts": ROSE, "kranz": true, "stufe": 1},
	{"who": "guest_m2", "at": Vector2(29.70, 40.65), "face": Vector2(30.5, 40.8), "act": "trinken_reden", "ding": "bier", "hand": "l", "shirt": NACHT, "shorts": CREME, "stufe": 2},
	# an den Tischen: auf = [Art, ungefähre Lage der Bank x, z, Platz quer (m), 1]
	{"who": "guest_f4", "auf": ["feier", 29.64, 38.13, -0.30, 1], "act": "reden", "shirt": WEISS, "muster": 2, "mfarbe": ANTHRAZIT, "shorts": SCHWARZ},
	{"who": "guest_f", "auf": ["feier", 29.64, 38.13, 0.36, 1], "act": "trinken", "ding": "hugo", "shirt": SENF, "shorts": SCHWARZ, "kranz": true, "stufe": 1},
	{"who": "guest_m", "auf": ["feier", 29.26, 39.23, 0.32, 1], "act": "trinken_reden", "ding": "bier", "shirt": BEERE, "shorts": SCHWARZ},
	{"who": "guest_m4", "auf": ["feier", 27.72, 35.29, 0.30, 1], "act": "trinken", "ding": "bier", "shirt": WEISS, "shorts": NACHT, "kranz": true, "stufe": 1},
	{"who": "guest_f2", "auf": ["feier", 27.26, 36.38, -0.28, 1], "act": "reden", "shirt": SALBEI, "muster": 4, "mfarbe": WEISS, "shorts": SALBEI, "stufe": 1},
	{"who": "guest_m2", "auf": ["feier", 23.25, 35.65, 0.34, 1], "act": "trinken_reden", "ding": "limo", "shirt": NACHT, "shorts": ANTHRAZIT, "stufe": 2},
	{"who": "guest_f3", "tall": 1.07, "auf": ["feier", 22.78, 36.72, -0.30, 1], "act": "trinken", "ding": "spritz", "shirt": ROSE, "muster": 1, "mfarbe": WEISS, "shorts": WEISS, "kranz": true, "stufe": 2},
	# die Großeltern im Zelt
	{"who": "oma", "auf": ["feier", 34.42, 41.35, 0.32, 1], "act": "trinken", "ding": "limo", "takt": 16.0, "shirt": FLIEDER, "shorts": ANTHRAZIT, "kranz": true},
	{"who": "opa", "auf": ["feier", 34.42, 41.35, -0.34, 1], "act": "reden", "shirt": WEISS, "muster": 3, "mfarbe": HELLBLAU, "shorts": ANTHRAZIT},
	{"who": "guest_m3", "auf": ["feier", 35.48, 41.84, 0.0, 1], "act": "trinken_reden", "ding": "bier", "shirt": HELLBLAU, "shorts": NACHT, "stufe": 2},
]

static var _kette: Mesh
static var _stoff: Material
static var _ketten := {}             # Figur -> angelegte Blumenkette

var _walk: BeachWalk
var _licht: Array[OmniLight3D] = []
var _gruen: StandardMaterial3D       # leuchtende Köpfe der Kühlschränke
var _birnen: Array[ShaderMaterial] = []      # stehen in Weather._lamps, solange es sie gibt


func setup(walk: BeachWalk) -> void:
	_walk = walk
	_bauen()
	(walk.game.weather as Weather).changed.connect(_wetter)
	_wetter()


func _exit_tree() -> void:
	for m in _birnen:
		Weather.lamp_off(m)


## Lichter an, sobald es dunkel ist (wie die Lampen am Strand).
func _wetter() -> void:
	var lampen: float = (_walk.game.weather as Weather).lamps
	for l in _licht:
		l.light_energy = float(l.get_meta("kraft")) * lampen
		l.visible = lampen > 0.01
	if _gruen:
		_gruen.emission_energy_multiplier = 1.6 * lampen


## Möbel zu wenigen Netzen, Gräser und Ketten bewegt der Wind (wie an der Außenbar), Kollision als Kästen.
func _bauen() -> void:
	var t0 := Time.get_ticks_usec()
	var netze := BeachProps.load_meshes("feier")
	if netze.is_empty():
		push_warning("Feier: Modelle fehlen")
		return
	var fest := {}                                   # Material -> SurfaceTool
	var koerper := StaticBody3D.new()
	koerper.collision_layer = BeachWalk.LAYER
	koerper.collision_mask = 0
	add_child(koerper)
	for it: Dictionary in BeachProps.items("feier"):
		var netz: Mesh = netze.get(it["model"])
		if netz == null:
			continue
		var xf := BeachProps.place(it, not it.has("y"))
		var starr := BeachProps._build_bar(self, netz, xf, "feier")
		for s in starr.get_surface_count():
			var mat := starr.surface_get_material(s)
			if not fest.has(mat):
				fest[mat] = SurfaceTool.new()
			(fest[mat] as SurfaceTool).append_from(starr, s, xf)
		var name_: String = it["model"]
		if name_.begins_with("festkette"):
			continue
		var maß := TISCH if name_.begins_with("festtisch") else BANK
		var kasten := BoxShape3D.new()
		kasten.size = maß
		var c := CollisionShape3D.new()
		c.shape = kasten
		c.transform = xf * Transform3D(Basis.IDENTITY, Vector3(0.0, maß.y * 0.5, 0.0))
		koerper.add_child(c)
	for mat: Material in fest:
		var mi := MeshInstance3D.new()
		mi.name = "Strand_feier"
		mi.mesh = (fest[mat] as SurfaceTool).commit()
		mi.material_override = mat
		if (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			mi.layers |= BeachLamps.CASTER           # Schatten im Lampenlicht (noch nicht im Baum, also gefahrlos)
		add_child(mi)
	for mi: MeshInstance3D in find_children("Strand_feier_*", "MeshInstance3D", false, false):
		mi.visibility_range_end = 0.0
		var m := mi.material_override as ShaderMaterial
		if str(mi.name).contains("licht"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_birnen.append(m)
	for p: Vector3 in LICHTER:
		_lampe(Vector3(p.x, _walk._floor_at(p.x, p.z) + p.y, p.z), Color(1.0, 0.74, 0.44), 1.1, 5.5)
	_kuehlschraenke()
	print("FEIER aufgebaut in %.0f ms, %d Netze" % [(Time.get_ticks_usec() - t0) * 0.001, find_children("*", "MeshInstance3D", true, false).size()])


## Licht ohne Schatten. Im Browser nur die vier über den Tischen (dort höchstens 8 je Netz), die Kühlschränke leuchten nur selbst.
func _lampe(at: Vector3, farbe: Color, kraft: float, weit: float) -> void:
	if weit < 2.0 and RenderingServer.get_current_rendering_method() == "gl_compatibility":
		return
	var l := OmniLight3D.new()
	l.shadow_contact_shadows_allow = false
	l.light_color = farbe
	l.omni_range = weit
	l.omni_attenuation = 1.2
	l.light_specular = 0.2
	l.position = at
	l.set_meta("kraft", kraft)
	add_child(l)
	_licht.append(l)


## Die grünen Köpfe der beiden Kühlschränke in der Bar sind bei der Feier an: Leuchtfläche knapp davor, die Bar selbst bleibt wie sie ist.
## Maße aus kuehlschrank() in tools/strand/build_aussenbar.py.
func _kuehlschraenke() -> void:
	for it: Dictionary in BeachProps.items("aussenbar"):
		if not str(it["model"]).begins_with("aussenbar"):
			continue
		var xf := BeachProps.place(it)
		_gruen = StandardMaterial3D.new()
		_gruen.albedo_color = Color(0.05, 0.25, 0.03)
		_gruen.emission_enabled = true
		_gruen.emission = Color(0.32, 1.0, 0.10)
		var flaeche := QuadMesh.new()
		flaeche.size = Vector2(0.56, 0.18)
		for x: float in KUEHL_X:
			var mi := MeshInstance3D.new()
			mi.name = "Strand_feier_kopf"
			mi.mesh = flaeche
			mi.material_override = _gruen
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.transform = xf * Transform3D(Basis.IDENTITY, Vector3(x, KUEHL_DECK + 1.83, -2.535))
			add_child(mi)
			_lampe(xf * Vector3(x, KUEHL_DECK + 1.45, -2.2), Color(0.72, 1.0, 0.62), 0.5, 1.5)
		return


## Shaker und Lappen des Barmanns (BeachGuest._bar), Mitte = Ursprung.
static func bar_ding(was: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := StandardMaterial3D.new()
	if was == "shaker":
		var st := SurfaceTool.new()                  # gedrehtes Profil: Becher, Haube, Kappe
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		const PROFIL := [Vector2(0.0, -0.11), Vector2(0.030, -0.11), Vector2(0.033, -0.104), Vector2(0.043, 0.030), Vector2(0.045, 0.034), Vector2(0.043, 0.038),
			Vector2(0.034, 0.066), Vector2(0.022, 0.076), Vector2(0.022, 0.104), Vector2(0.018, 0.110), Vector2(0.0, 0.111)]
		const N := 28
		for r: Vector2 in PROFIL:
			for i in N + 1:
				var a := TAU * i / N
				st.set_uv(Vector2(i / float(N), r.y * 5.0))
				st.add_vertex(Vector3(sin(a) * r.x, r.y, cos(a) * r.x))
		for k in PROFIL.size() - 1:
			for i in N:
				var o := k * (N + 1) + i
				for j: int in [o, o + N + 1, o + 1, o + 1, o + N + 1, o + N + 2]:
					st.add_index(j)
		st.generate_normals()
		mi.mesh = st.commit()
		m.albedo_color = Color(0.78, 0.79, 0.80)
		m.metallic = 0.9
		m.roughness = 0.22
	else:
		var b := BoxMesh.new()
		b.size = Vector3(0.19, 0.014, 0.15)
		mi.mesh = b
		m.albedo_color = Color(0.86, 0.85, 0.80)
		m.roughness = 0.95
		if ResourceLoader.exists(Fabric.DIR + "gewebe.png"):
			m.normal_enabled = true
			m.normal_texture = load(Fabric.DIR + "gewebe.png")
	mi.material_override = m
	return mi


## Gästeliste für BeachGuests, mit den gemeinsamen Feldern.
static func gaeste() -> Array:
	var out: Array = []
	for g: Dictionary in GAESTE:
		out.append({"gr": "feier", "wann": "warm", "schuhe": "sneaker"}.merged(g, true))
	return out


## Blumenkette um den Hals, an diesen Körper angelegt (feier_kette.glb hat keine Bilder, das Material kommt aus feier.glb): der Ring aus
## build_feier.py wird Perle für Perle aufs Shirt gelegt, vorn vor die Brust, sonst auf die Schultern. Netz im Raum der Ruhelage, je Figur einmal.
static func blumenkette(wer: String, shirt: Mesh, hals: Vector3) -> MeshInstance3D:
	if _kette == null:
		_kette = BeachProps.load_meshes("feier_kette").get("blumenkette")
		for m: Mesh in BeachProps.load_meshes("feier").values():
			for s in m.get_surface_count():
				if m.surface_get_material(s).resource_name == "Feier":
					_stoff = m.surface_get_material(s)
	if not _ketten.has(wer):
		_ketten[wer] = _anlegen(shirt.generate_triangle_mesh(), hals)
	var mi := MeshInstance3D.new()
	mi.mesh = _ketten[wer]
	mi.material_override = _stoff
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 30.0
	return mi


static func _anlegen(shirt: TriangleMesh, hals: Vector3) -> Mesh:
	const N := 44
	const LUFT := 0.014                              # Mitte der Blüten über dem Stoff
	var ring := PackedVector3Array()                 # wie blumenkette() im Bauskript, vorn = +Z
	var weg := PackedVector3Array()
	for i in N:
		var a := TAU * i / N
		var vorn := maxf(sin(a), 0.0)
		var p := Vector3(-cos(a) * (0.085 + 0.025 * vorn), 0.01 - 0.27 * pow(vorn, 1.5), sin(a) * 0.085 + 0.02)
		ring.append(p)
		var q := p + hals
		var ab := shirt.intersect_ray(Vector3(q.x, hals.y + 0.4, q.z), Vector3.DOWN)
		var push := Vector3.ZERO
		if not ab.is_empty() and vorn < 0.35:
			push.y = maxf((ab["position"] as Vector3).y + LUFT - q.y, 0.0)
		q += push
		var her := shirt.intersect_ray(Vector3(q.x, q.y, hals.z + 0.6), Vector3.FORWARD)
		if not her.is_empty() and vorn > 0.0:
			push.z = maxf((her["position"] as Vector3).z + LUFT - q.z, 0.0) if vorn >= 0.35 else 0.0
		weg.append(push)
	for _k in 3:                                     # glatt über den Ring, ohne wieder einzusinken
		var alt := weg.duplicate()
		for i in N:
			weg[i] = alt[i].max((alt[(i + N - 1) % N] + alt[(i + 1) % N]) * 0.5)
	var arr := _kette.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var ta: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
	for i in v.size():
		var p := Vector3(-v[i].x, v[i].y, -v[i].z)   # im Blender-Modell ist vorn hinten
		var best := 0
		for k in N:
			if p.distance_squared_to(ring[k]) < p.distance_squared_to(ring[best]):
				best = k
		v[i] = p + weg[best] + hals
		nn[i] = Vector3(-nn[i].x, nn[i].y, -nn[i].z)
		if not ta.is_empty():
			ta[i * 4] = -ta[i * 4]
			ta[i * 4 + 2] = -ta[i * 4 + 2]
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_TANGENT] = ta if not ta.is_empty() else null
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out
