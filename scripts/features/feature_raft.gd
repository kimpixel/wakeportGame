class_name FeatureRaft
extends RefCounted
## Schwimmende Features: Teile, die aneinanderstehen, bilden ein starres Floß und heben und neigen sich mit den sichtbaren
## Wellen (Grundwellen, Wind, Blitzwellen, Heckwelle der Fahrer, Aufprall, Bootswelle). Das ist ECHTE Fahrphysik: FeaturePart.height_at, Fangzonen, Pool-Wasser und die
## Kollision der Ragdoll rechnen mit derselben Lage, die man sieht; beim Absprung kommt die Bewegung des Floßes dazu (rise).
##  * Die Lage ist eine senkrechte Verschiebung (Ebene über x/z): Grundriss, Fahrlinien und Spuren bleiben damit genau, wo sie sind
##  * Gemessen wird das Wasser nur alle NEAR_STEP bzw. FAR_STEP, dazwischen folgt das Floß träge wie an einer Feder
##  * Zählt normal für Ranglisten und Medaillen, die Ranglisten laufen weiter (Nutzerentscheidung vom 31.12.2026)
##  * Im Browser (Handy) wird seltener und nur dichter am Fahrer gemessen (WEB), die Feder gleicht das aus
##  * Vergleich ohne: F4 „Features schwimmen“ oder --features-fest

static var ON := not "--features-fest" in OS.get_cmdline_user_args()      # Features schwimmen (auch in der Fahrphysik)
static var AMOUNT := 1.0          # wie stark sie den Wellen folgen (1 = wie das Wasser, 0 = fest)
static var RATE := 6.0            # 1/s: so schnell folgt ein Floß dem Wasser (kleiner = träger)
static var POOL := 0.4            # Anteil beim Pool (schwer und groß, neigt sich nicht)

const JOIN := 0.35                # m: Teile mit weniger Abstand hängen zusammen
const NEAR := 38.0                # m um den Fahrer: oft messen, Kollision mitbewegen
const NARROW := 0.7               # m halbe Breite: schmalere Flöße (Rail, Pipe) kippen kaum quer, eine Messreihe reicht
const NEAR_STEP := 0.09           # s zwischen zwei Messungen
const FAR_STEP := 0.3
static var WEB := OS.has_feature("web") or "--floss-web" in OS.get_cmdline_user_args()
const MAX_LIFT := 0.5             # m (mal AMOUNT, wenn das über 1 steht)
const MAX_TILT := 0.07            # m je m (ebenso, höchstens doppelt)

var parts: Array[FeaturePart] = []
var mid := Vector2.ZERO           # Mitte (x, z)
var h := 0.0                      # Hebung in der Mitte
var tilt := Vector2.ZERO          # Neigung: m je m entlang Welt-x und Welt-z
var moving := false
var shown_still := true           # sichtbare Lage ist die feste (nichts zu tun)
var _ax := Vector2.RIGHT          # Achsen des Seils (x, z)
var _az := Vector2.DOWN
var _half := Vector2.ONE
var _nz := 2                      # Messpunkte längs
var _pool := false
var _hv := 0.0
var _tv := Vector2.ZERO
var _aim := 0.0
var _aim_tilt := Vector2.ZERO
var _wait := 0.0
var _near := false
var _mats: Array[ShaderMaterial] = []


## Teile zu Flößen zusammenfassen (je Seilanlage, Grundrisse im Koordinatensystem des Seils).
static func build(all: Array[FeaturePart]) -> Array[FeatureRaft]:
	var groups: Array = []                     # [cable, Rect2, [Teile]]
	for p in all:
		var to_cable := p.cable.transform.affine_inverse() * p.rest
		var r := Rect2()
		for k in 4:
			var c := to_cable * Vector3((0.5 if k % 2 else -0.5) * p.width, 0.0, (0.5 if k > 1 else -0.5) * p.length)
			r = Rect2(c.x, c.z, 0.0, 0.0) if k == 0 else r.expand(Vector2(c.x, c.z))
		groups.append([p.cable, r, [p]])
	var merged := true
	while merged:
		merged = false
		for i in groups.size():
			for j in range(groups.size() - 1, i, -1):
				if groups[i][0] == groups[j][0] and _touch(groups[i][2], groups[j][2]):
					groups[i][1] = (groups[i][1] as Rect2).merge(groups[j][1])
					(groups[i][2] as Array).append_array(groups[j][2])
					groups.remove_at(j)
					merged = true
	var out: Array[FeatureRaft] = []
	for g: Array in groups:
		out.append(_make(g[0], g[1], g[2]))
		out[-1]._wait = 0.011 * out.size()     # reihum messen, nie alle im selben Schritt
	return out


## Liegen zwei Gruppen von Teilen aneinander (Module aus einer Setup-Zeile immer)?
static func _touch(a: Array, b: Array) -> bool:
	for p: FeaturePart in a:
		for q: FeaturePart in b:
			if p.row_index == q.row_index and p.row_index >= 0:
				return true
			var ra := _box(p).grow(JOIN * 0.5)
			var rb := _box(q).grow(JOIN * 0.5)
			if ra.intersects(rb) and not _beside(p, q, ra.intersection(rb).size):
				return true
	return false


## Zwei Kicker nebeneinander sind einzelne Features und schwimmen jeder für sich (Nutzervorgabe); Rücken an Rücken (Spine)
## hängen sie zusammen. over = gemeinsame Fläche der beiden Grundrisse (quer, längs).
static func _beside(p: FeaturePart, q: FeaturePart, over: Vector2) -> bool:
	return p.part_id.begins_with("kicker_") and q.part_id.begins_with("kicker_") and over.y > over.x


static func _box(p: FeaturePart) -> Rect2:
	var t := p.cable.transform.affine_inverse() * p.rest
	var e := Vector2(absf(t.basis.x.x) * p.width + absf(t.basis.z.x) * p.length, absf(t.basis.x.z) * p.width + absf(t.basis.z.z) * p.length)
	return Rect2(Vector2(t.origin.x, t.origin.z) - e * 0.5, e)


static func _make(cable: CableSystem, r: Rect2, list: Array) -> FeatureRaft:
	var f := FeatureRaft.new()
	var c := cable.transform * Vector3(r.get_center().x, 0.0, r.get_center().y)
	f.mid = Vector2(c.x, c.z)
	f._ax = Vector2(cable.transform.basis.x.x, cable.transform.basis.x.z).normalized()
	f._az = Vector2(cable.transform.basis.z.x, cable.transform.basis.z.z).normalized()
	f._half = (r.size * 0.5).max(Vector2(0.4, 0.4))
	f._nz = clampi(ceili(r.size.y / 3.5) + 1, 2, 7)
	for p: FeaturePart in list:
		f.parts.append(p)
		p.raft = f
		f._pool = f._pool or p.type == "pool"
		for m in p.float_materials():
			f._mats.append(m)
	return f


## Später dazugekommenes Material (FeaturePart._show_hot).
func add_material(m: ShaderMaterial) -> void:
	_mats.append(m)
	m.set_shader_parameter("schwimm", Vector3(h - tilt.dot(mid), tilt.x, tilt.y) if moving else Vector3.ZERO)


## Hebung an (x, z).
func lift(x: float, z: float) -> float:
	return h + tilt.x * (x - mid.x) + tilt.y * (z - mid.y) if moving else 0.0


## Wie schnell steigt das Floß an (x, z) gerade (m/s)?
func rise(x: float, z: float) -> float:
	return _hv + _tv.x * (x - mid.x) + _tv.y * (z - mid.y) if moving else 0.0


## Je Physik-Schritt.
func step(delta: float, water: Water, at: Vector3) -> void:
	if not ON and not moving:
		return
	_wait -= delta
	if _wait <= 0.0:
		_near = Vector2(at.x, at.z).distance_to(mid) < (24.0 if WEB else NEAR) + _half.length()
		_wait += (NEAR_STEP if _near else FAR_STEP) * (1.6 if WEB else 1.0)
		_measure(water)
	moving = true
	shown_still = false
	_hv += (RATE * RATE * (_aim - h) - 2.0 * RATE * _hv) * delta
	h += _hv * delta
	_tv += (RATE * RATE * (_aim_tilt - tilt) - 2.0 * RATE * _tv) * delta
	tilt += _tv * delta
	if not ON and absf(h) < 0.0005 and tilt.length() < 0.0002:      # ausgeschaltet: wieder genau die feste Lage
		h = 0.0
		_hv = 0.0
		tilt = Vector2.ZERO
		_tv = Vector2.ZERO
		moving = false
		_near = true
	if _near:
		for p in parts:
			p.move_body()


## Ebene durch die Wasserfläche unter dem Floß.
func _measure(water: Water) -> void:
	_aim = 0.0
	_aim_tilt = Vector2.ZERO
	if not ON:
		return
	var rings := water.rings_near(mid, _half.length()) if _near else ([PackedVector4Array(), PackedVector4Array()] as Array[PackedVector4Array])
	var more := maxf(AMOUNT, 1.0)
	var cross := PackedFloat32Array([0.0] if _half.x < NARROW else [-0.8, 0.8])
	var count := float(_nz * cross.size())
	var s := Vector2.ZERO
	var zz := 0.0
	for i in _nz:
		var kz := lerpf(-1.0, 1.0, i / float(_nz - 1)) * 0.9
		for kx in cross:
			var p := mid + _ax * _half.x * kx + _az * _half.y * kz
			var y := Water.ambient(p.x, p.y, water.sim_time) + water.wave_lift(p.x, p.y) + water.ring_height(rings, p.x, p.y)
			_aim += y
			s += Vector2(kx, kz) * y
			zz += kz * kz
	_aim = clampf(_aim / count * AMOUNT * (POOL if _pool else 1.0), -MAX_LIFT * more, MAX_LIFT * more)
	if not _pool:
		var t := Vector2(s.x / (count * 0.64 * _half.x), s.y / (zz * _half.y)) * AMOUNT
		# quer sind die Messpunkte nah beieinander: schmale Teile hängen an den Ankerseilen und kippen kaum
		t.x *= smoothstep(0.3, 2.5, _half.x)
		_aim_tilt = (_ax * t.x + _az * t.y).limit_length(MAX_TILT * minf(more, 2.0))


## Je Bild: sichtbare Lage (dieselbe wie in der Physik). Der Schmutzrand der Shader geht mit (schwimm).
func show_parts() -> void:
	var s := Transform3D(Basis(Vector3(1.0, tilt.x, 0.0), Vector3.UP, Vector3(0.0, tilt.y, 1.0)), Vector3(0.0, h - tilt.dot(mid), 0.0)) if moving else Transform3D.IDENTITY
	shown_still = not moving
	for p in parts:
		p.transform = s * p.rest
	var v := Vector3(s.origin.y, tilt.x, tilt.y) if moving else Vector3.ZERO
	for m in _mats:
		m.set_shader_parameter("schwimm", v)
