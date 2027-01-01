class_name ClothSim
extends RefCounted
## TEST: echte Stoffsimulation für die Strand-Figuren (BeachPeople) und den eigenen Fahrer (RiderLook). Shirt-Rumpf, Ärmel und Hosenbeine sind je ein Schlauch aus
## ROWS × COLS Stoffpunkten (Verlet): Trägheit, Schwerkraft, Wind, Fäden zu den Nachbarn, Kollision mit dem Körper darunter. Die
## oberste Reihe hängt fest am Körper. Gerechnet wird in Weltkoordinaten, der Shader (npc_cloth) verschiebt das Netz um die
## Abweichung von der Knochen-Lage. Welcher Netzpunkt zu welchem Schlauch gehört, steht in UV2 (r_npc.py).

static var ON := 1.0                 # 0 = Stoff folgt nur den Knochen
static var WIND := 1.0               # Faktor auf den Wetter-Wind (Weather.wind) für Kleidung

const TUBES := 5
const ROWS := 4                      # Reihe 0 fest, 3 = Saum
const COLS := 10
const BONES := ["pelvis", "upperarm_l", "upperarm_r", "thigh_l", "thigh_r"]
const GAP := [0.022, 0.016, 0.016, 0.022, 0.022]      # m: so weit darf der Stoff am Saum nach innen (Abstand zur Haut)
const OUT := [0.06, 0.03, 0.03, 0.05, 0.05]           # m: so weit darf er sich wegbewegen (kurze Hosenbeine weniger, OUT_LEN)
const OUT_LEN := 0.22                # höchstens dieser Anteil der Schlauchlänge
const HOLD := [55.0, 110.0, 110.0, 75.0, 75.0]        # 1/s²: Steifigkeit zurück in die geschnittene Form
const RANGE := 14.0                  # m, weiter weg ruht der Stoff
const STEP := 1.0 / 60.0

var _rig: HumanRig
var _on := PackedByteArray()
var _rest := PackedVector3Array()    # Ruhelage im Skelettraum
var _out := PackedVector3Array()     # Richtung nach außen, Ruhelage
var _p := PackedVector3Array()
var _q := PackedVector3Array()       # vorige Lage
var _goal := PackedVector3Array()
var _len_c := PackedFloat32Array()   # Fadenlänge rundherum
var _len_r := PackedFloat32Array()   # Fadenlänge nach oben
var _far := PackedFloat32Array()     # je Schlauch: größter Ausschlag am Saum
var _img: Image
var _tex: ImageTexture
var _mat: ShaderMaterial
var _trim: ShaderMaterial            # Besatz auf demselben Kleidungsstück (Pelz am Nikolaus-Kostüm), bewegt sich gleich
var _time := randf() * 50.0
var _acc := 0.0
var _flap := randf() * 6.0           # Flatter-Phase
var _live := false
# nur Kleidung des Fahrers (garment)
var _ride := false                   # rechnet mit der Figur mit: Tempo wirkt nur als Fahrtwind, nicht als Weg
var _at := Vector3.ZERO
var _row_bone: Array = []            # je Schlauch und Reihe der Knochen, dem sie folgt
var _gap: Array = GAP
const LONGSLEEVE_FROM := 1.04        # m: Longsleeve bewegt sich nur unterhalb der Weste (deren Unterkante, Ruhelage)
const BELT_FROM := 1.088             # m: Nikolaus-Jacke hält der Gürtel, nur der Schoß darunter bewegt sich (GURT_Z in build_nikolaus.py)
static var _garments := {}           # Netz -> [Netz mit Schlauch-Koordinaten, Zuordnung für _read]


func _init(rig: HumanRig, model: Node3D) -> void:
	_rig = rig
	for t in TUBES:
		_row_bone.append([BONES[t], BONES[t], BONES[t], BONES[t]])
	if model == null:
		return
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var arr := m.mesh.surface_get_arrays(0)
		if arr[Mesh.ARRAY_TEX_UV2] == null:
			continue
		_read(arr[Mesh.ARRAY_VERTEX], arr[Mesh.ARRAY_TEX_UV2])
		var old := m.get_active_material(0) as BaseMaterial3D
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://shaders/npc_cloth.gdshader")
		_mat.set_shader_parameter("farbe", old.albedo_texture)
		_mat.set_shader_parameter("rau", old.roughness)
		_mat.set_shader_parameter("weg", _tex)
		m.set_surface_override_material(0, _mat)
		m.extra_cull_margin = 0.2
		break


## Ruhelage der Stoffpunkte = Mittel der Netzpunkte drum herum.
func _read(v: PackedVector3Array, uv2: PackedVector2Array) -> void:
	var n := TUBES * ROWS * COLS
	var sum := PackedVector3Array()
	var weight := PackedFloat32Array()
	sum.resize(n)
	weight.resize(n)
	for i in v.size():
		var c := uv2[i]
		if c.y <= 0.0:
			continue
		var tube := int(c.x)
		var a := (c.x - tube - 0.01) / 0.98 * COLS
		var r := c.y * (ROWS - 1)
		for ri: int in [int(r), int(r) + 1]:
			for ci: int in [int(a), int(a) + 1]:
				var w := (1.0 - absf(r - ri)) * (1.0 - absf(a - ci))
				if ri < ROWS and w > 0.02:
					var k := (tube * ROWS + ri) * COLS + ci % COLS
					sum[k] += v[i] * w
					weight[k] += w
	_on.resize(TUBES)
	_far.resize(TUBES)
	_rest.resize(n)
	_out.resize(n)
	_len_c.resize(n)
	_len_r.resize(n)
	for t in TUBES:
		var full := true
		for k in range(t * ROWS * COLS, (t + 1) * ROWS * COLS):
			if weight[k] > 0.0:
				_rest[k] = sum[k] / weight[k]
			elif k % (ROWS * COLS) >= COLS:
				full = false
		_on[t] = 1 if full else 0
		if not full:
			continue
		for r in ROWS:
			var o := (t * ROWS + r) * COLS
			for c in COLS:           # Lücken der festen Reihe aus der Reihe darunter
				if weight[o + c] <= 0.0:
					_rest[o + c] = _rest[o + c + COLS]
			var mid := Vector3.ZERO
			for c in COLS:
				mid += _rest[o + c] / COLS
			for c in COLS:
				_out[o + c] = (_rest[o + c] - mid).normalized()
				_len_c[o + c] = _rest[o + c].distance_to(_rest[o + (c + 1) % COLS])
				_len_r[o + c] = _rest[o + c].distance_to(_rest[o + c - COLS]) if r > 0 else 0.0
				_far[t] += _len_r[o + c] / COLS
		_far[t] = minf(float(OUT[t]), _far[t] * OUT_LEN)
	_p = _rest.duplicate()
	_q = _rest.duplicate()
	_goal = _rest.duplicate()
	_img = Image.create_empty(COLS, TUBES * ROWS, false, Image.FORMAT_RGBAF)
	_tex = ImageTexture.create_from_image(_img)


# ---------------------------------------------------------------- Kleidung des Fahrers

## Ein Kleidungsstück des Fahrers (boardshorts, trousers_long, top_tee, top_hoodie, top_longsleeve, top_shirt); mat = Material mit cloth.gdshader.
## Schlauch-Koordinaten werden hier aus der Form berechnet und stehen im Netz in CUSTOM0 (UV2 = wie lose, bleibt). null = nicht geeignet.
static func garment(rig: HumanRig, mi: MeshInstance3D, mat: ShaderMaterial, trim: ShaderMaterial = null) -> ClothSim:
	var kind := String(mi.name).to_lower()
	var pants := "boardshorts" in kind or kind.begins_with("trousers_")
	if not pants and not kind in ["top_tee", "top_hoodie", "top_longsleeve", "top_shirt", "top_nikolaus"]:
		return null
	if not _garments.has(mi.mesh):
		var made := _map(rig, mi.mesh as ArrayMesh, kind)
		_garments[mi.mesh] = made
		_garments[made[0]] = made
	var g: Array = _garments[mi.mesh]
	mi.mesh = g[0]
	mi.extra_cull_margin = 0.2
	var c := ClothSim.new(rig, null)
	c._ride = true
	c._gap = [0.003, 0.003, 0.003, 0.0, 0.0]        # liegt knapp auf der Haut: am gebeugten Knie stach sie sonst durch
	if kind.begins_with("trousers_"):
		for t: int in [3, 4]:
			var side := "l" if t == 3 else "r"
			c._row_bone[t] = ["thigh_" + side, "thigh_" + side, "calf_" + side, "calf_" + side]
	c._read(g[1], g[2])
	c._mat = mat
	c._trim = trim
	for m: ShaderMaterial in [mat, trim]:
		if m:
			m.set_shader_parameter("weg", c._tex)
			m.set_shader_parameter("sim", true)
	return c


static func _map(rig: HumanRig, mesh: ArrayMesh, kind: String) -> Array:
	var pants := not kind.begins_with("top")
	var all_v := PackedVector3Array()
	var all_c := PackedVector2Array()
	var out := ArrayMesh.new()
	var verts: Array = []
	var low := 9.0
	var crotch := 9.0
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		verts.append(arr)
		for p: Vector3 in arr[Mesh.ARRAY_VERTEX]:
			low = minf(low, p.y)
			if absf(p.x) < 0.012:
				crotch = minf(crotch, p.y)
	# Oberteil: fest bis unter die Brust; Ärmel ab kurz hinter der Schulter
	var sh := rig.rest_global("upperarm_l").origin
	var arm := (rig.rest_global("lowerarm_l").origin - sh).normalized()
	var cuff := 0.0
	if not pants:
		for arr: Array in verts:
			var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for i in v.size():
				if uv[i].x > 15.0:
					cuff = maxf(cuff, (Vector3(absf(v[i].x), v[i].y, v[i].z) - sh).dot(arm))
	var fixed: float = {"top_longsleeve": LONGSLEEVE_FROM, "top_nikolaus": BELT_FROM}.get(kind, 1.28)
	var short := kind in ["top_tee", "top_shirt"]          # lange Ärmel mit Bündchen liegen an: bleiben bei der Näherung im Shader
	for s in verts.size():
		var arr: Array = verts[s]
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var data := PackedFloat32Array()
		data.resize(v.size() * 4)
		for i in v.size():
			var p := v[i]
			var tube := 0
			var y := 0.0
			var a := 0.0
			var own := 1.0
			if pants:
				var side := "l" if p.x > 0.0 else "r"
				tube = 3 if p.x > 0.0 else 4
				y = (crotch - 0.01 - p.y) / (crotch - 0.01 - low)
				a = _angle(p, _axis(rig, ["thigh_" + side, "calf_" + side, "foot_" + side], p.y))
			elif uv[i].x > 15.0:
				var q := Vector3(absf(p.x), p.y, p.z) - sh
				tube = 1 if p.x > 0.0 else 2
				var along := q.dot(arm)
				y = (along - 0.07) / maxf(cuff - 0.07, 0.01)
				var r := q - arm * along
				a = atan2(r.z, r.dot(arm.cross(Vector3.BACK)))
				own = 1.0 if short else 0.0
			else:
				y = (fixed - p.y) / (fixed - low)
				a = _angle(p, _axis(rig, ["neck_01", "spine_02", "pelvis"], p.y))
			y = clampf(y, 0.0, 1.0)
			var c := Vector2(tube + 0.01 + 0.98 * fposmod(a / TAU, 1.0), y)
			data[i * 4] = c.x
			data[i * 4 + 1] = c.y
			data[i * 4 + 2] = own
			if own > 0.5:
				all_v.append(p)
				all_c.append(c)
		arr[Mesh.ARRAY_CUSTOM0] = data
		var fmt := mesh.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, fmt | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT))
		out.surface_set_material(s, mesh.surface_get_material(s))
	return [out, all_v, all_c]


## Mitte des Körperteils auf Höhe y (Knochen von oben nach unten).
static func _axis(rig: HumanRig, bones: Array, y: float) -> Vector3:
	for i in bones.size() - 1:
		var a := rig.rest_global(bones[i]).origin
		var b := rig.rest_global(bones[i + 1]).origin
		if y >= b.y or i == bones.size() - 2:
			return a.lerp(b, clampf((a.y - y) / maxf(a.y - b.y, 0.001), 0.0, 1.0))
	return Vector3.ZERO


static func _angle(p: Vector3, mid: Vector3) -> float:
	return atan2(p.z - mid.z, p.x - mid.x)


## Wetter-Wind für Kleidung (Welt, m/s, mit Böen). Knapp über dem Boden etwas schwächer als oben an den Fahnen.
static func air() -> Vector3:
	return Weather.wind * WIND * 0.8


## Je Bild für die Kleidung des Fahrers, nach der fertigen Pose: flow = Luft gegenüber der Figur (Welt, m/s), pull = Abweichung der
## Schwerkraft von der Ruhe je Schlauch-Art [Rumpf, Beine] in g (kopfüber, freier Fall, Absprung).
func step_ride(delta: float, flow: Vector3, pull: Array) -> void:
	if _mat == null:
		return
	if ON < 0.5:
		if _live:
			_live = false
			_show(false)
		return
	if not _live:
		_show(true)
	_air = flow.limit_length(20.0)
	_pull = pull
	step(delta, 0.0)


## Beim nächsten Schritt neu aus der Haltung beginnen.
func settle() -> void:
	_live = false


func _show(on: bool) -> void:
	_mat.set_shader_parameter("sim", on)
	if _trim:
		_trim.set_shader_parameter("sim", on)


var _air := Vector3.ZERO
var _pull: Array = [Vector3.ZERO, Vector3.ZERO]


func step(delta: float, dist: float) -> void:
	if _mat == null:
		return
	if ON < 0.5 or dist > RANGE:
		if _live:
			_live = false
			_img.fill(Color(0, 0, 0, 0))
			_tex.update(_img)
		return
	_acc = minf(_acc + delta, STEP * 2.0)
	if _acc < STEP and _live:
		return
	var steps := maxi(1, int(_acc / STEP))
	_acc -= steps * STEP
	_time += steps * STEP
	var world := _rig.skeleton.global_transform
	var size := world.basis.get_scale().x
	var back := world.affine_inverse()
	var wind := air()
	var damp := 0.965
	if _ride:
		wind = _air
		damp = 0.94
		var go := world.origin - _at          # Stoff fährt mit: nur Drehung und Haltung bewegen ihn gegenüber dem Körper
		_at = world.origin
		if _live:
			for k in _p.size():
				_p[k] += go
				_q[k] += go
	_flap += steps * STEP * (7.0 + 0.5 * wind.length())      # flattert im Sturm schneller
	var storm := smoothstep(5.0, 14.0, Weather.wind_mean * Weather.WIND_SCALE * WIND)       # Sturm: Stoff bläht sich weiter auf und schlägt stärker
	var reach := 1.0 + 1.5 * storm
	for t in TUBES:
		if _on[t] == 0:
			continue
		var o := t * ROWS * COLS
		var rows: Array = _row_bone[t]
		var by_row: Array[Transform3D] = []
		for r in ROWS:
			by_row.append(by_row[r - 1] if r > 0 and rows[r] == rows[r - 1] \
				else world * _rig.global_pose(rows[r]) * _rig.rest_global(rows[r]).affine_inverse())
		var bone := by_row[ROWS - 1]
		var pull: Vector3 = _pull[0 if t < 3 else 1] * 9.81
		for k in range(o, o + ROWS * COLS):
			_goal[k] = by_row[(k - o) / COLS] * _rest[k]
			if not _live:
				_p[k] = _goal[k]
				_q[k] = _goal[k]
		var hold: float = HOLD[t] * (1.0 - 0.5 * storm)
		var row_a := o + COLS
		var row_z := o + ROWS * COLS
		for s in steps:
			for k in range(o, row_a):
				_p[k] = _goal[k]
			for k in range(row_a, row_z):
				var v := (_p[k] - _q[k]) * damp
				var n := (bone.basis * _out[k]).normalized()
				var flow := wind - v / STEP          # Luft gegenüber dem Stoff: Fahrtwind beim Laufen kommt von selbst dazu
				var press := flow.dot(n)
				var flutter := 1.0 + (0.7 + 0.6 * storm) * sin(_flap + k * 1.9) * clampf(flow.length() / 6.0, 0.0, 1.0)
				var f := n * press * (1.6 if press > 0.0 else 1.0) * flutter + flow * 0.5
				f *= 1.0 + 0.9 * storm
				f += (_goal[k] - _p[k]) * hold + pull
				_q[k] = _p[k]
				_p[k] += v + f * STEP * STEP
			for it in 2:
				for k in range(row_a, row_z):
					var row := (k - o) / COLS
					var c := (k - o) % COLS
					# Faden nach oben (dehnt sich nicht), Faden zum Nachbarn
					var d := _p[k] - _p[k - COLS]
					var l := maxf(d.length(), 0.0001)
					var e := d * ((l - _len_r[k] * size) / l)
					if row == 1:
						_p[k] -= e
					else:
						_p[k] -= e * 0.5
						_p[k - COLS] += e * 0.5
					var j := o + row * COLS + (c + 1) % COLS
					d = _p[j] - _p[k]
					l = maxf(d.length(), 0.0001)
					e = d * ((l - _len_c[k] * size) / l * 0.35)
					_p[k] += e
					_p[j] -= e
			for k in range(row_a, row_z):            # Körper darunter
				var part := float((k - o) / COLS) / (ROWS - 1)
				var n := (bone.basis * _out[k]).normalized()
				var off := _p[k] - _goal[k]
				var inside := off.dot(n) + float(_gap[t]) * part * size
				if inside < 0.0:
					off -= n * inside
				if _ride:                            # quer zur Haut nur wenig, sonst rutscht der Stoff um die Rundung hinein
					var up := off.dot(n)
					off = n * up + (off - n * up).limit_length(0.008 + maxf(up, 0.0) * 0.7)
				_p[k] = _goal[k] + off.limit_length(_far[t] * reach * part * size)
	_live = true
	for t in TUBES:
		if _on[t] == 0:
			continue
		for r in range(1, ROWS):
			var o := (t * ROWS + r) * COLS
			for c in COLS:
				var w := back.basis * (_p[o + c] - _goal[o + c])
				_img.set_pixel(c, t * ROWS + r, Color(w.x, w.y, w.z))
	_tex.update(_img)
