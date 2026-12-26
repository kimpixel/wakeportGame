class_name ClothSim
extends RefCounted
## TEST: echte Stoffsimulation für die Strand-Figuren (BeachPeople). Shirt-Rumpf, Ärmel und Hosenbeine sind je ein Schlauch aus
## ROWS × COLS Stoffpunkten (Verlet): Trägheit, Schwerkraft, Wind, Fäden zu den Nachbarn, Kollision mit dem Körper darunter. Die
## oberste Reihe hängt fest am Körper. Gerechnet wird in Weltkoordinaten, der Shader (npc_cloth) verschiebt das Netz um die
## Abweichung von der Knochen-Lage. Welcher Netzpunkt zu welchem Schlauch gehört, steht in UV2 (r_npc.py).

static var ON := 1.0                 # 0 = Stoff folgt nur den Knochen
static var WIND := 4.0               # m/s: Wind am Strand (mit Böen)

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
var _time := randf() * 50.0
var _acc := 0.0
var _live := false


func _init(rig: HumanRig, model: Node3D) -> void:
	_rig = rig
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
	# Wind: Richtung vom See her, Stärke in Böen
	var gust := 0.55 + 0.30 * sin(_time * 0.9) + 0.25 * sin(_time * 2.3 + 1.0)
	var turn := 0.4 * sin(_time * 0.37)
	var wind := Vector3(cos(turn), 0.0, sin(turn)) * WIND * maxf(gust, 0.05)
	var damp := 0.965
	for t in TUBES:
		if _on[t] == 0:
			continue
		var bone: Transform3D = world * _rig.global_pose(BONES[t]) * _rig.rest_global(BONES[t]).affine_inverse()
		var o := t * ROWS * COLS
		for k in range(o, o + ROWS * COLS):
			_goal[k] = bone * _rest[k]
			if not _live:
				_p[k] = _goal[k]
				_q[k] = _goal[k]
		var hold: float = HOLD[t]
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
				var flutter := 1.0 + 0.7 * sin(_time * 11.0 + k * 1.9) * clampf(flow.length() / 6.0, 0.0, 1.0)
				var f := n * press * (1.6 if press > 0.0 else 1.0) * flutter + flow * 0.5
				f += (_goal[k] - _p[k]) * hold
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
				var inside := off.dot(n) + float(GAP[t]) * part * size
				if inside < 0.0:
					off -= n * inside
				_p[k] = _goal[k] + off.limit_length(_far[t] * part * size)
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
