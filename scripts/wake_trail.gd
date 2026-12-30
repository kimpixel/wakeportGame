class_name WakeTrail
extends Node
## Spurkarte: was ein Brett auf dem Wasser hinterlässt, von oben in zwei Bilder gezeichnet, die mit dem Fahrer
## mitlaufen. Der Wasser-Shader liest sie je Bildpunkt (water.gdshaderinc, trail_*): Schaum, Luft im Wasser,
## aufgeworfene Wellen, Glätte, Unruhe. Nur Optik: Water.height_at (Fahrphysik, Ranglisten) weiß davon nichts.
##
## Jeder Fahrer meldet in jedem Bild, wo sein Brett das Wasser verlässt (feed). Daraus entsteht ein Band quer über
## der Fahrlinie; wie es aussieht, rechnet shaders/wake_trail.gdshader aus dem Alter jeder Stelle. Es gibt keine
## Simulation, die über die Zeit läuft: jedes Bild wird neu gezeichnet, darum darf sich das Fenster frei bewegen.

const SHADER := preload("res://shaders/wake_trail.gdshader")
const STAMP_SHADER := preload("res://shaders/wake_stamp.gdshader")
const STAMPS := 48               # so viele Einschläge gleichzeitig
const STAMP_LIFE := 14.0         # s
const STEP := 0.4                # m: so dicht liegen die Stützstellen der Spur
const TURN := 0.03               # rad: in Kurven dichter (das Band ist breit, sonst knicken die Wellen)
const BRIDGE_TIME := 0.35        # s und
const BRIDGE_DIST := 3.0         # m: so kurze Lücken (kleiner Hüpfer) reißen die Spur nicht auf
const EDGE_TIME := 0.22          # s: so träge folgt die Spur dem Kantendruck (Kantenwechsel knickt sonst Schaum und Wellen)
const JUMP := 4.0                # m in einem Bild = umgesetzt, neue Spur
const LINE_MARGIN := 1.0         # m Rand des Bands um die äußerste Linie

## Regler (F4, Bereich „Spur“)
static var ON := true
static var SHOW := false         # Karte zur Kontrolle unten links einblenden
static var MAP_SIZE := 120.0     # m Kantenlänge des Fensters um den Fahrer
static var SPREAD_MIN := 0.7     # m: so weit läuft der Schaum ohne Kantendruck nach außen
static var SPREAD_PRESS := 1.2   # m zusätzlich auf beiden Seiten bei vollem Kantendruck
static var SPREAD_EDGE := 2.6    # m zusätzlich auf der Gischtseite bei vollem Kantendruck
static var SPREAD_T := 1.8       # s: nach dieser Zeit bleibt der Schaum liegen, die Welle läuft weiter
static var LINE_W := 0.16        # m Breite der Schaumlinie
static var LINE_LIFE := 11.0     # s Lebenszeit der Schaumlinien
static var REACH := 6.0          # m: so weit fällt die Wasserwand bei vollem Druck
static var FIELD_LIFE := 2.2     # s: so lange bleibt das Gischtfeld weiß
static var RIDGE_H := 0.09       # m Höhe des Wulstes unter der Schaumlinie
static var RIDGE_LIFE := 3.0     # s
static var SLICK_LIFE := 18.0    # s: so lange bleibt die Spur glatt
static var TURB_LIFE := 2.5      # s: so lange ist das Wasser in der Spur aufgewühlt
static var WAVE_V := 2.0         # m/s: so schnell läuft der Wellenzug weiter, wenn der Schaum liegen bleibt
static var WAVE_H := 0.09        # m Höhe der Wellen
static var WAVE_LIFE := 8.0      # s
## im Wasser-Shader
static var FOAM := 1.0           # Deckkraft des Schaums
static var LACE := 1.0           # wie stark alter Schaum zu einem Netz aufreißt
static var AIR := 0.55           # helles, milchiges Wasser unter dem Schaum
static var RELIEF := 1.0         # Stärke der aufgeworfenen Wellen (Neigung)
static var CALM := 0.9           # so stark glättet die Spur die Kräuselung
static var ROUGH := 0.8          # Unruhe im frisch aufgewühlten Wasser

const PX := 2048

## Spur eines Fahrers: Stützstellen von alt nach neu, die letzte ist der Kopf am Brett und wandert mit.
class Track:
	var p := PackedVector2Array()        # Lage (x, z)
	var r := PackedVector2Array()        # quer zur Fahrt, nach rechts
	var a := PackedVector4Array()        # Entstehungszeit, Kantendruck (+ Gischt nach rechts), Stärke, Aufwühlen
	var b := PackedVector4Array()        # halbe Breite, Zufall, Strecke, Abschnitt
	var open := false
	var seg := 0
	var closed := -100.0                 # Zeit, zu der die Spur zuletzt abgerissen ist
	var edge := 0.0                      # Kantendruck, geglättet
	var fed := -100.0                    # Zeit der letzten Meldung

var water: Water
var _tracks := {}
var _mesh := ArrayMesh.new()
var _stamp_mesh := ArrayMesh.new()
var _stamp_p := PackedVector2Array()     # Einschläge: Lage
var _stamp_a := PackedVector4Array()     # Entstehungszeit, Stärke 0..1, Zufall, halbe Kantenlänge
var _foam: SubViewport
var _shape: SubViewport
var _mats: Array[ShaderMaterial] = []
var _noise: NoiseTexture2D
var _view: TextureRect
var _was_on := false


## Die Karte braucht den Desktop-Renderer; ohne Bild (headless) gibt es sie nicht. Browser folgt, wenn die Leistung
## ausgelotet ist.
static func supported() -> bool:
	return DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() != "gl_compatibility"


func _ready() -> void:
	process_priority = 100               # nach allen Fahrern: der Kopf der Spur sitzt im selben Bild am Brett
	_noise = NoiseTexture2D.new()
	_noise.width = 256
	_noise.height = 256
	_noise.seamless = true
	_noise.generate_mipmaps = true
	var nz := FastNoiseLite.new()
	nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nz.frequency = 0.03
	nz.fractal_octaves = 3
	nz.seed = 71
	_noise.noise = nz
	_foam = _make_map(false)
	_shape = _make_map(true)


func _make_map(shape: bool) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = Vector2i(PX, PX)
	vp.disable_3d = true
	vp.transparent_bg = true
	vp.use_hdr_2d = true                 # Gleitkomma: Höhe mit Vorzeichen, kein Treppenmuster beim Verblassen
	vp.gui_disable_input = true
	vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("shape", shape)
	mat.set_shader_parameter("noise", _noise)
	_mats.append(mat)
	var mi := MeshInstance2D.new()
	mi.mesh = _mesh
	mi.material = mat
	vp.add_child(mi)
	var smat := ShaderMaterial.new()
	smat.shader = STAMP_SHADER
	smat.set_shader_parameter("shape", shape)
	smat.set_shader_parameter("noise", _noise)
	_mats.append(smat)
	var si := MeshInstance2D.new()
	si.mesh = _stamp_mesh
	si.material = smat
	vp.add_child(si)
	return vp


func foam_texture() -> Texture2D:
	return _foam.get_texture()


func shape_texture() -> Texture2D:
	return _shape.get_texture()


## Je Bild von jedem Fahrer: Stelle, an der das Brett das Wasser verlässt, Fahrtrichtung, Kantendruck (Betrag 0..1,
## Vorzeichen + = die Wasserwand fliegt nach rechts), Stärke aus dem Tempo (0..1,2), Aufwühlen (0 = Brett längs,
## 1 = quer im Drift) und halbe Breite der Stelle. active = false beendet die Spur (Luft, Feature, Steg, Sturz).
func feed(id: int, active: bool, pos := Vector3.ZERO, travel := Vector3.ZERO, edge := 0.0, power := 0.0, churn := 0.0,
		half := 0.2) -> void:
	var t: Track = _tracks.get(id)
	if t == null:
		if not active:
			return
		t = Track.new()
		_tracks[id] = t
	if not active:
		if t.open:
			t.closed = water.sim_time
		t.open = false
		return
	var p := Vector2(pos.x, pos.z)
	var r3 := travel.cross(Vector3.UP)
	var r := Vector2(r3.x, r3.z)
	var now := water.sim_time
	var n := t.p.size()
	t.edge = lerpf(t.edge, edge, 1.0 - exp(-clampf(now - t.fed, 0.0, 0.5) / EDGE_TIME)) if t.open else edge
	t.fed = now
	edge = t.edge
	if t.open and n > 0 and p.distance_to(t.p[n - 1]) > JUMP:
		t.open = false
	elif not t.open and n >= 2 and now - t.closed < BRIDGE_TIME and p.distance_to(t.p[n - 1]) < BRIDGE_DIST:
		t.open = true                    # nur kurz in der Luft: dieselbe Spur geht weiter
	if not t.open or n < 2:
		t.open = true
		t.seg += 1
		var rnd := randf()
		for i in 2:
			t.p.append(p)
			t.r.append(r)
			t.a.append(Vector4(now, edge, power, churn))
			t.b.append(Vector4(half, rnd, 0.0, t.seg))
		return
	# Kopf ans Brett; ist er weit genug von der letzten festen Stelle weg, bleibt er liegen und ein neuer entsteht
	var prev := n - 2
	var dist := p.distance_to(t.p[prev])
	var bb := Vector4(half, t.b[prev].y, t.b[prev].z + dist, t.seg)
	var aa := Vector4(now, edge, power, churn)
	t.p[n - 1] = p
	t.r[n - 1] = r
	t.a[n - 1] = aa
	t.b[n - 1] = bb
	if dist > STEP or (dist > 0.06 and absf(r.angle_to(t.r[prev])) > TURN):
		t.p.append(p)
		t.r.append(r)
		t.a.append(aa)
		t.b.append(bb)


## Einschlag ins Wasser (Landung, Sturz; Stärke wie Water.impact, ca. 0,4 … 3,2): Schaumkranz mit Tropfen-Strahlen.
func stamp(pos: Vector3, strength: float) -> void:
	var k := clampf(strength / 3.0, 0.05, 1.0)
	if _stamp_p.size() >= STAMPS:
		_stamp_p.remove_at(0)
		_stamp_a.remove_at(0)
	_stamp_p.append(Vector2(pos.x, pos.z))
	_stamp_a.append(Vector4(water.sim_time, k, randf(), 1.6 + 7.0 * k))      # w: halbe Kantenlänge für Schaum und Tropfen


func clear() -> void:
	_tracks.clear()
	_mesh.clear_surfaces()
	_stamp_p.clear()
	_stamp_a.clear()
	_stamp_mesh.clear_surfaces()


func _life() -> float:
	return minf(maxf(SLICK_LIFE, LINE_LIFE * 2.0), 24.0) + 1.0


## Halbe Breite des Bands auf einer Seite: bis vor den Wellenzug bzw. hinter das Gischtfeld (wie im Shader).
## press = Kantendruck, q = Kantendruck, wenn die Wasserwand auf diese Seite fliegt (sonst 0).
static func _extent(half: float, press: float, q: float) -> float:
	var out := SPREAD_MIN + SPREAD_PRESS * press + SPREAD_EDGE * q
	return half + out + maxf(REACH * pow(q, 1.3), WAVE_V * maxf(WAVE_LIFE - SPREAD_T, 0.0) + 2.0) + LINE_MARGIN


func _process(_delta: float) -> void:
	if not water:
		return
	var on := ON
	if on != _was_on:
		_was_on = on
		for vp: SubViewport in [_foam, _shape]:
			vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	_show(on and SHOW)
	if not on:
		water.set_trail(false, Vector4.ZERO)
		return
	var now := water.sim_time
	_prune(now)
	_build()
	_build_stamps(now)
	# Fenster um den Fahrer, in ganzen Bildpunkten verschoben (sonst flimmern die Linien)
	var c := water.follow.global_position if water.follow else Vector3.ZERO
	var texel := MAP_SIZE / PX
	var origin := Vector2(floorf(c.x / texel) * texel, floorf(c.z / texel) * texel) - Vector2(MAP_SIZE, MAP_SIZE) * 0.5
	var s := PX / MAP_SIZE
	for vp: SubViewport in [_foam, _shape]:
		vp.canvas_transform = Transform2D(0.0, Vector2(s, s), 0.0, -origin * s)
	var vals := {"spread_min": SPREAD_MIN, "spread_edge": SPREAD_EDGE, "spread_t": SPREAD_T, "line_w": LINE_W,
		"line_life": LINE_LIFE, "reach": REACH, "field_life": FIELD_LIFE, "ridge_h": RIDGE_H, "ridge_life": RIDGE_LIFE,
		"slick_life": SLICK_LIFE, "turb_life": TURB_LIFE, "spread_press": SPREAD_PRESS, "wave_v": WAVE_V, "wave_h": WAVE_H, "wave_life": WAVE_LIFE}
	for m in _mats:
		m.set_shader_parameter("now", now)
		for k: String in vals:
			m.set_shader_parameter(k, vals[k])
	water.set_trail(true, Vector4(origin.x, origin.y, 1.0 / MAP_SIZE, texel))


## Was älter ist als alles, was man davon noch sieht, fällt vorne weg.
func _prune(now: float) -> void:
	var life := _life()
	for id: int in _tracks.keys():
		var t: Track = _tracks[id]
		var n := t.p.size()
		var old := 0
		while old < n - 2 and now - t.a[old + 1].x > life:
			old += 1
		if old >= 24 or (old > 0 and not t.open):
			t.p = t.p.slice(old)
			t.r = t.r.slice(old)
			t.a = t.a.slice(old)
			t.b = t.b.slice(old)
			n -= old
		if not t.open and (n < 2 or now - t.a[n - 1].x > life):
			_tracks.erase(id)


func _build() -> void:
	_mesh.clear_surfaces()
	var total := 0
	for t: Track in _tracks.values():
		total += t.p.size()
	if total < 2:
		return
	var vs := PackedVector2Array()
	var uv := PackedVector2Array()
	var c0 := PackedFloat32Array()
	var c1 := PackedFloat32Array()
	var idx := PackedInt32Array()
	vs.resize(total * 2)
	uv.resize(total * 2)
	c0.resize(total * 8)
	c1.resize(total * 8)
	var k := 0
	for t: Track in _tracks.values():
		var n := t.p.size()
		for i in n:
			var a := t.a[i]
			var b := t.b[i]
			var er := _extent(b.x, absf(a.y), maxf(a.y, 0.0))
			var el := _extent(b.x, absf(a.y), maxf(-a.y, 0.0))
			# In der Kurve laufen die Querlinien innen zusammen: dort endet das Band vor dem Mittelpunkt der Kurve,
			# sonst überschlägt es sich und zeichnet Wellen kreuz und quer
			var i0 := i - 1 if i > 0 and t.b[i - 1].w == b.w else i
			var i2 := i + 1 if i < n - 1 and t.b[i + 1].w == b.w else i
			var ds := t.p[i2] - t.p[i0]
			var bend := absf(t.r[i0].angle_to(t.r[i2]))
			if ds.length() > 0.1:
				var inner := 0.85 * ds.length() / maxf(bend, 0.001)
				if ds.dot(t.r[i2] - t.r[i0]) < 0.0:
					er = minf(er, inner)
				else:
					el = minf(el, inner)
			var v := k * 2
			vs[v] = t.p[i] + t.r[i] * er
			vs[v + 1] = t.p[i] - t.r[i] * el
			uv[v] = Vector2(er, b.z)
			uv[v + 1] = Vector2(-el, b.z)
			for j in 2:
				var o := (v + j) * 4
				c0[o] = a.x
				c0[o + 1] = a.y
				c0[o + 2] = a.z
				c0[o + 3] = a.w
				c1[o] = b.x
				c1[o + 1] = b.y
				c1[o + 2] = er
				c1[o + 3] = el
			if i > 0 and t.b[i - 1].w == b.w:
				idx.append(v - 2)
				idx.append(v)
				idx.append(v + 1)
				idx.append(v - 2)
				idx.append(v + 1)
				idx.append(v - 1)
			k += 1
	if idx.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_CUSTOM0] = c0
	arr[Mesh.ARRAY_CUSTOM1] = c1
	arr[Mesh.ARRAY_INDEX] = idx
	var flags := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
		| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)


func _build_stamps(now: float) -> void:
	_stamp_mesh.clear_surfaces()
	while not _stamp_p.is_empty() and now - _stamp_a[0].x > STAMP_LIFE:
		_stamp_p.remove_at(0)
		_stamp_a.remove_at(0)
	var n := _stamp_p.size()
	if n == 0:
		return
	var vs := PackedVector2Array()
	var uv := PackedVector2Array()
	var c0 := PackedFloat32Array()
	var idx := PackedInt32Array()
	for i in n:
		var a := _stamp_a[i]
		a.w = maxf(a.w, minf(Water.WAKE_SPEED * (now - a.x) + 3.0, Water.WAKE_SPEED * Water.WAKE_LIFE + 3.0))   # die Kreiswelle läuft weiter hinaus
		for j in 4:
			var o := Vector2(a.w if j == 1 or j == 2 else -a.w, a.w if j >= 2 else -a.w)
			vs.append(_stamp_p[i] + o)
			uv.append(o)
			c0.append(a.x)
			c0.append(a.y)
			c0.append(a.z)
			c0.append(a.w)
		for j: int in [0, 1, 2, 0, 2, 3]:
			idx.append(i * 4 + j)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_CUSTOM0] = c0
	arr[Mesh.ARRAY_INDEX] = idx
	_stamp_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {},
		Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)


## Kontrolle: die Schaum-Karte unten links im Bild.
func _show(on: bool) -> void:
	if not on:
		if _view:
			_view.get_parent().queue_free()
			_view = null
		return
	if _view:
		return
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_view = TextureRect.new()
	_view.texture = foam_texture()
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.size = Vector2(420, 420)
	_view.position = Vector2(12, 12)
	layer.add_child(_view)
