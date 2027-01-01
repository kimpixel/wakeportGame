class_name BoatHull
extends RefCounted
## Das gefahrene rote Boot auf Kickern, Boxen und Rails (nur Strand-Modus, BeachBoatRide): gleitet auf, kippt über Kanten, hebt ab und
## platscht zurück ins Wasser. Ein starrer Rumpf mit Höhe, Nicken und Rollen, der an vielen Stellen seiner Unterseite aufliegt
## (POINTS; Höhe der Features aus FeaturePart.height_at, also samt Wellengang) und auf dem Wasser vom Auftrieb getragen wird.
## Ohne Feature in der Nähe gilt allein die Wasserlage (BoatFloat.Swim). Waagrecht fährt LakeRide; step() ändert nur das Tempo mit:
## bergauf langsamer, bergab schneller, Reibung. Zu hohe Wände (BeachBoatRide.CLIMB) sind dort Hindernisse.
## Keine Fahrphysik der Wakeboarder.

const G := 9.81
const DRAFT := 0.13                # m Tiefgang: so weit taucht der Rumpf in Ruhe ein
const FLOATS := [Vector2(0.5, -1.4), Vector2(-0.5, -1.4), Vector2(0.55, 0.0), Vector2(-0.55, 0.0), Vector2(0.5, 1.5), Vector2(-0.5, 1.5)]
const I_PITCH := 1 / 1.3           # 1/m²: Kehrwert der Trägheit je kg
const I_ROLL := 1 / 0.28
const MU := 0.11                   # Reibung nasser Kunststoff auf nassem Kunststoff
const ROWS := 13

static var _points: Array[Vector3] = []      # Unterseite des Rumpfs (x, Höhe, z) im Raum des Boots

var on := 0.0                      # 0..1: liegt auf Features auf
var wet := 1.0                     # 0..1: Rumpf im Wasser
var prop := 1.0                    # 0..1: Schraube im Wasser
var air := 0.0                     # s in der Luft
var landed := 0.0                  # m/s beim Aufkommen nach einem Flug (holt sich BeachBoatRide ab)
var landed_wet := false            # … auf dem Wasser
var touched := false               # eben auf ein Feature aufgelaufen (ebenso)
var _w := 0.0                      # 0 = Wasserlage, 1 = eigene Rechnung
var _y := 0.0                      # Höhe, Nicken (Bug hoch +), Rollen (rechts hoch +)
var _a := 0.0
var _b := 0.0
var _vy := 0.0
var _va := 0.0
var _vb := 0.0
var _sy := 0.0                     # Wasserlage dazu
var _sa := 0.0
var _sb := 0.0
var _old := PackedFloat32Array()   # Höhe unter jedem Punkt im letzten Schritt
var _now := PackedFloat32Array()
var _free := 0.0                   # s ohne Berührung


func _init() -> void:
	if _points.is_empty():
		for i in ROWS:
			var z := lerpf(-1.95, 1.85, i / float(ROWS - 1))
			var t := clampf((FilmCrew.STERN_Z - z) / (FilmCrew.STERN_Z - FilmCrew.BOW_Z), 0.0, 1.0)
			var rim := FilmCrew._gunwale_y(z)
			var keel := -0.17 + 0.62 * pow(maxf(t - 0.55, 0.0) / 0.45, 1.7)
			# versetzte Reihen: auch ein schmales Rail trifft immer Punkte
			for k: float in [-0.93, -0.64, -0.32, 0.0, 0.32, 0.64, 0.93] if i % 2 == 0 else [-0.8, -0.48, -0.16, 0.16, 0.48, 0.8]:
				var s := pow(absf(k), 1.0 / 0.45)
				_points.append(Vector3(k * FilmCrew._width_t(t), keel + (rim - keel) * (1.0 - sqrt(1.0 - s * s)), z))
	_old.resize(_points.size())
	_now.resize(_points.size())
	restart()


func restart() -> void:
	_w = 0.0
	on = 0.0
	wet = 1.0
	prop = 1.0
	air = 0.0
	landed = 0.0
	touched = false
	_old.fill(FeaturePart.NONE)


## Rechnet das Boot gerade selbst (Feature in der Nähe)?
func busy() -> bool:
	return _w > 0.0


func height() -> float:
	return _y if _w > 0.0 else _sy


## Gezeigte Lage. swim = Lage auf dem Wasser, yaw_b = nur die Richtung.
func pose(swim: Transform3D, yaw_b: Basis) -> Transform3D:
	var l := yaw_b.inverse() * swim.basis
	_sy = swim.origin.y
	_sa = atan2(-l.z.y, l.z.z)
	_sb = atan2(l.x.y * cos(_sa) + l.x.z * sin(_sa), l.x.x)
	if _w <= 0.0:
		return swim
	var k := smoothstep(0.0, 1.0, _w)
	return Transform3D(yaw_b * _turn(lerpf(_sa, _a, k), lerpf(_sb, _b, k)), Vector3(swim.origin.x, lerpf(_sy, _y, k), swim.origin.z))


static func _turn(a: float, b: float) -> Basis:
	return Basis(Vector3.RIGHT, a) * Basis(Vector3.BACK, b)


## Ein Schritt an der Stelle pos (x, z); yaw_b = Richtung (Bug nach lokal -Z). Liefert das neue Tempo.
func step(features: FeatureSet, pos: Vector2, yaw_b: Basis, vel: Vector2, dt: float) -> Vector2:
	if dt <= 0.0:
		return vel
	var near: Array[FeaturePart] = []
	for p in features.parts:
		var d := p.rest.origin
		var reach := p._reach + 2.6
		if absf(d.x - pos.x) < reach and absf(d.z - pos.y) < reach:
			near.append(p)
	_free += dt
	if near.is_empty() and (_w <= 0.0 or (_free > 0.8 and air <= 0.0)):
		_w = maxf(_w - dt / 0.6, 0.0)
		if _w <= 0.0:
			if on > 0.0 or wet < 1.0:
				restart()
			return vel
	elif _w < 1.0:
		if _w <= 0.0:                                        # ab hier rechnet der Rumpf selbst, von der Wasserlage aus
			_y = _sy
			_a = _sa
			_b = _sb
			_vy = 0.0
			_va = 0.0
			_vb = 0.0
			_old.fill(FeaturePart.NONE)
		_w = 1.0
	# Was liegt unter dem Rumpf, und wie schnell steigt es dort (Schräge mal Tempo, Floß)?
	var bx := yaw_b.x
	var bz := yaw_b.z
	var hit := PackedInt32Array()
	var rise := PackedFloat32Array()
	var smooth := 0.75 * vel.length() * dt + 0.006
	for i in _points.size():
		var q := _points[i]
		var h := FeaturePart.NONE
		var x := pos.x + bx.x * q.x + bz.x * q.z
		var z := pos.y + bx.z * q.x + bz.z * q.z
		for p in near:
			h = maxf(h, p.height_at(x, z, true))
		_now[i] = h
		# höher als CLIMB: eine Wand, die hält LakeRide auf
		if h > FeaturePart.NONE and -_gap(i, q) < BeachBoatRide.CLIMB + 0.05:
			hit.append(i)
			# eine Stufe hebt nur an, sie schleudert nicht hoch
			rise.append(clampf((h - _old[i]) / dt, -6.0, 6.0) if absf(h - _old[i]) < smooth else 0.0)
	var n := clampi(ceili(dt / 0.011), 1, 9)
	var lift := 0.0
	var gain := 0.0
	var depth := 0.0
	var stern := 0.0
	var fall := _vy
	for s in n:
		var r := _sub(hit, rise, dt / n)
		lift += r.x / n
		gain += r.y
		depth += r.z / n
		stern += r.w / n
	var tmp := _old
	_old = _now
	_now = tmp
	var was := on
	on = lerpf(on, clampf(lift, 0.0, 1.0), 1.0 - exp(-25.0 * dt))
	wet = clampf(depth, 0.0, 1.0)
	prop = clampf(stern, 0.0, 1.0)
	if lift > 0.02:
		_free = 0.0
		if was < 0.02 and air <= 0.12:
			touched = true
	if lift <= 0.0 and wet < 0.03:
		air += dt
	elif air > 0.0:
		if air > 0.12:
			landed = maxf(-fall, 0.0)
			landed_wet = lift <= 0.0
		air = 0.0
	# Was der Rumpf an Schwung nach oben bekommt, fehlt beim Fahren
	var v := vel.length()
	if gain > 0.0 and v > 0.01:
		vel *= sqrt(maxf(v * v - 2.0 * gain, 0.0)) / v
	if on > 0.01:
		var up := (yaw_b * _turn(_a, _b)).y
		vel += Vector2(up.x, up.z) * G * on * dt
		vel = vel.move_toward(Vector2.ZERO, MU * G * on * dt)
	return vel


## Höhe und Neigung ein kleines Stück weiter: {Auflast, gewonnener Schwung, Tauchtiefe, Schraube}.
func _sub(hit: PackedInt32Array, rise: PackedFloat32Array, dt: float) -> Vector4:
	var fy := -G
	var fa := 0.0
	var fb := 0.0
	var depth := 0.0
	for p: Vector2 in FLOATS:
		var sub := (_sy - _sa * p.y + _sb * p.x) + DRAFT - (_y - _a * p.y + _b * p.x)
		if sub <= 0.0:
			continue
		var k := sub / DRAFT
		depth += minf(k, 1.0) / FLOATS.size()
		var f := (G * minf(k, 6.0) - 9.0 * minf(k, 1.0) * (_vy - _va * p.y + _vb * p.x)) / FLOATS.size()
		fy += f
		fa -= f * p.y * I_PITCH
		fb += f * p.x * I_ROLL
	var stern := (_sy - _sa * 2.1 + DRAFT + 0.3 - (_y - _a * 2.1)) / 0.3
	# In der Luft und obenauf richtet er sich auf: sonst überschlüge er sich hinter jeder Kante
	var dry := 1.0 - depth
	var level := clampf(0.06 * _vy, -0.22, 0.25) if hit.is_empty() else maxf(_a, -0.3)
	fa += dry * (7.0 * (level - _a) - 3.2 * _va)
	fb += dry * (-16.0 * _b - 5.0 * _vb)
	_vy += fy * dt
	_va += fa * dt
	_vb += fb * dt
	# Aufliegen: kein Punkt dringt weiter ein
	var before := _vy * _vy + _va * _va / I_PITCH + _vb * _vb / I_ROLL
	var push := 0.0
	for round in 4:
		for j in hit.size():
			var q := _points[hit[j]]
			if _gap(hit[j], q) > 0.004:
				continue
			var miss := rise[j] - (_vy - _va * q.z + _vb * q.x)
			if miss > 0.0:
				var f := miss / (1.0 + q.z * q.z * I_PITCH + q.x * q.x * I_ROLL)
				push += f
				_vy += f
				_va -= f * q.z * I_PITCH
				_vb += f * q.x * I_ROLL
	var gain := maxf(_vy * _vy + _va * _va / I_PITCH + _vb * _vb / I_ROLL - before, 0.0) * 0.5
	_y += _vy * dt
	_a += _va * dt
	_b += _vb * dt
	# und was schon eingedrungen ist, geht weich wieder heraus
	var soft := 1.0 - exp(-28.0 * dt)
	var most := 4.0 * dt                                     # so weit höchstens
	for round in 3:
		for i in hit:
			var q := _points[i]
			var gap := _gap(i, q)
			if gap < -0.003:
				var f := minf(-gap * soft / (1.0 + q.z * q.z * I_PITCH + q.x * q.x * I_ROLL), most)
				most -= f
				_y += f
				_a -= f * q.z * I_PITCH
				_b += f * q.x * I_ROLL
				push = maxf(push, 0.3 * G * dt)
	if absf(_a) > 0.75:
		_a = clampf(_a, -0.75, 0.75)
		_va = 0.0
	if absf(_b) > 0.6:
		_b = clampf(_b, -0.6, 0.6)
		_vb = 0.0
	return Vector4(push / (G * dt), gain, depth, stern)


## Abstand des Punkts i über dem Feature (< 0 = eingedrungen).
func _gap(i: int, q: Vector3) -> float:
	return _y - _a * q.z + _b * q.x + q.y - _now[i]
