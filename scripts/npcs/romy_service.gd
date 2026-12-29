class_name RomyService
extends ShopService
## Romy berät im Shop (nur im Strand-Modus, gehört zu BeachPeople): steht hinter dem Tresen; schaut sich jemand um (der Gast mit "kunde" in
## BeachGuests oder der Spieler), geht sie außen herum in den Laden, nimmt eine Bindung, ein Brett oder einen Helm, zeigt und erklärt das Teil
## mit den Händen (kein Text, Nutzervorgabe) und bringt es zurück. Der Spieler geht vor. Alles in Hauskoordinaten des Shops (u, w).
##  * Neue Ware = eine Zeile in WARE: hin = wo sie steht, um es zu nehmen (Blick zur linken Wand), ort = u, Höhe, w des Teils
##  * Brett und Helm sind die echten aus dem Regal (ShopInside), die Bindungen dort stecken im Netz, darum hat sie eine eigene in der Hand
##  * Avas Achse Tür – Tresen (u 3,75) kreuzt sie nur im Gehen; SPOTS liegen daneben

const THEKE := Vector2(3.0, 4.06)
const RAUS := [Vector2(2.3, 4.72), Vector2(1.2, 4.72), Vector2(1.16, 3.3)]      # hinter dem Tresen hervor, an der offenen Klappe vorbei
const WARE := {
	"bindung": {"hin": Vector2(0.84, 1.44), "ort": Vector3(0.20, 1.33, 1.36)},
	"brett": {"hin": Vector2(1.06, 2.20), "ort": Vector3(0.47, 0.8, 2.28)},
	"helm": {"hin": Vector2(0.96, 2.42), "ort": Vector3(0.20, 1.56, 2.42)},
}
const SPOTS := [Vector2(1.04, 2.20), Vector2(1.95, 2.24), Vector2(2.75, 2.24), Vector2(3.15, 2.1), Vector2(4.5, 1.98), Vector2(4.9, 2.1)]
const STEHT := [0, 1, 2, 3, 5]       # auf diesen darf sie stehen bleiben (4 liegt in Avas Weg)
const NEHMEN := 1.7                  # s: Teil vom Regal nehmen bzw. zurückstellen
const ZEIGEN := Vector2(15, 22)      # s erklären
const PAUSE := Vector2(12, 25)       # s hinter dem Tresen
## Umriss von Kleid und Oberkörper in der Ruhelage des Modells: Höhe, halbe Breite, hinten, vorne (aus romy.glb gemessen)
const UMRISS := [[0.40, 0.246, -0.163, 0.241], [0.56, 0.229, -0.147, 0.227], [0.72, 0.212, -0.127, 0.208], [0.88, 0.179, -0.101, 0.187],
	[0.96, 0.155, -0.075, 0.187], [1.12, 0.150, -0.081, 0.187], [1.22, 0.150, -0.085, 0.172], [1.30, 0.120, -0.081, 0.150]]
const ARM_DICK := 0.038              # m Abstand der Armachse vom Kleid
const PAUSE_ICH := 40.0              # s, bis sie wieder von selbst zum Spieler kommt

static var test_ware := ""           # nur Test (--romy=ID): immer dieses Teil, gleich los

var phase := "theke"
var _was := ""
var _ich := false                    # berät gerade den Spieler
var _ich_t := 0.0                    # s, bis der Spieler wieder dran ist
var _drin := 0.0                     # so lange schaut er sich schon um
var _weg_t := 0.0                    # so lange ist er schon wieder weg
var _spot := 0
var _kunde: Dictionary = {}          # Eintrag in BeachGuests._all
var _kunde_yaw := 0.0
var _kunde_da := false               # hat sich zu ihr gedreht
var _ding: Node3D
var _regal := Transform3D.IDENTITY   # Platz des Teils im Regal
var _nimm := 0.0                     # 0 im Regal .. 1 in der Hand
var _zeig := 0.0                     # 0 tragen .. 1 vorführen
var _zeig_t := 0.0
var _stuetz := 0.0                   # Hände auf dem Tresen
var _schau := Vector3.INF
var _me := Vector3.ZERO


func setup(p: BeachPeople, state: Dictionary) -> void:
	super(p, state)
	var fig: Node3D = s["fig"]
	fig.add_to_group(ShopInside.FIGUR)
	_t = 2.0 if test_ware != "" else randf_range(5.0, 10.0)


func _tempo() -> float:
	return 1.05


# ---------------------------------------------------------------- Ablauf

func step(delta: float, me: Vector3) -> void:
	_find_guests()
	_me = me
	var fig: Node3D = s["fig"]
	var ich := ShopInside.local(me)
	var im_laden := ShopInside.ROOM.has_point(ich + Vector3(0.0, 0.3, 0.0)) and ich.z < 3.0
	_drin = _drin + delta if im_laden else 0.0
	_ich_t -= delta
	_t -= delta
	match phase:
		"theke":
			_stand(delta)
			var vorn := BeachWalk.house(THEKE.x, 0.0)
			var zu := me if im_laden else Vector3(vorn.x, 0.0, vorn.y)
			_dreh(_yaw_to(fig.position, zu), delta)
			_stuetz = move_toward(_stuetz, 1.0 if _t > 0.8 and not FistBump.held(fig) else 0.0, delta * 1.3)
			var will := _drin > 2.5 and _ich_t <= 0.0
			if will:
				_t = minf(_t, 0.7)
			if _t <= 0.0 and _stuetz <= 0.0:
				_kunde = _kundschaft()
				_ich = will
				if (not _ich and _kunde.is_empty()) or not _waehlen():
					_t = 5.0
					return
				_gehe(RAUS + [SPOTS[0]] + ([Vector2(0.98, 1.85)] if _was == "bindung" else []) + [WARE[_was]["hin"]])
				phase = "holen"
				print("ROMY holt ", _was, " für ", "den Spieler" if _ich else "die Kundschaft")
		"holen":
			if _walk(delta, me):
				phase = "nehmen"
				_t = NEHMEN
		"nehmen":
			_stand(delta)
			_dreh(_yaw_haus(-1.0, 0.0), delta)
			_nimm = smoothstep(0.35, 0.95, 1.0 - _t / NEHMEN)
			if _t <= 0.0:
				_nimm = 1.0
				_spot = _platz_bei(ich) if _ich else 0
				_gehe(([Vector2(0.98, 1.85)] if _was == "bindung" else []) + SPOTS.slice(0, _spot + 1))
				phase = "hin"
		"hin":
			if _walk(delta, me):
				phase = "zeigen"
				_t = randf_range(ZEIGEN.x, ZEIGEN.y)
				_zeig_t = 0.0
				_weg_t = 0.0
				print("ROMY zeigt ", _was)
		"zeigen":
			_stand(delta)
			_zeig_t += delta
			var wem := me if _ich else (_kunde["g"] as Node3D).position
			_dreh(_yaw_to(fig.position, wem), delta)
			_zeig = move_toward(_zeig, 1.0 if _t > 0.0 else 0.0, delta * 1.4)
			if not _ich:
				_kunde_schaut(_t > 0.0)
			_weg_t = _weg_t + delta if _ich and (not im_laden or fig.position.distance_to(me) > 2.6) else 0.0
			if _weg_t > 2.0 or (not _ich and (not (_kunde["g"] as Node3D).visible or (_kunde["g"] as BeachGuest).beschaeftigt)):      # niemand mehr da
				_t = minf(_t, 0.0)
			if _t <= 0.0 and _zeig <= 0.0:
				if _ich:
					_ich_t = PAUSE_ICH
				var weg := SPOTS.slice(0, _spot + 1)
				weg.reverse()
				_gehe(weg + ([Vector2(0.98, 1.85)] if _was == "bindung" else []) + [WARE[_was]["hin"]])
				phase = "bringen"
		"bringen":
			if _walk(delta, me):
				phase = "ablegen"
				_t = NEHMEN
		"ablegen":
			_stand(delta)
			_dreh(_yaw_haus(-1.0, 0.0), delta)
			_nimm = smoothstep(0.05, 0.65, _t / NEHMEN)
			if _t <= 0.0:
				_ding.global_transform = _regal
				if _was == "bindung":
					_ding.queue_free()
				_ding = null
				_nimm = 0.0
				var heim := RAUS.duplicate()
				heim.reverse()
				_gehe(([Vector2(0.98, 1.85)] if _was == "bindung" else []) + [SPOTS[0]] + heim + [THEKE])
				phase = "heim"
		"heim":
			if _walk(delta, me):
				phase = "theke"
				_t = 3.0 if test_ware != "" else randf_range(PAUSE.x, PAUSE.y)
				print("ROMY hinter dem Tresen")
	var traegt := phase in ["nehmen", "hin", "zeigen", "bringen", "ablegen"]
	_carry = move_toward(_carry, 1.0 if traegt else 0.0, delta * 2.5)
	_blick_step(delta)


## Weg in Hauskoordinaten.
func _gehe(punkte: Array) -> void:
	_way.clear()
	for p: Vector2 in punkte:
		_way.append(BeachWalk.house(p.x, p.y))
	_i = 0


func _dreh(yaw: float, delta: float) -> void:
	var fig: Node3D = s["fig"]
	fig.rotation.y += clampf(angle_difference(fig.rotation.y, yaw) * (1.0 - exp(-5.0 * delta)), -3.0 * delta, 3.0 * delta)


static func _yaw_haus(u: float, w: float) -> float:
	var d := BeachWalk.house_dir(u, w)
	return atan2(d.x, d.z)


func _kundschaft() -> Dictionary:
	if guests:
		for e: Dictionary in guests._all:
			if e["d"].get("kunde", false) and (e["g"] as Node3D).visible and not (e["g"] as BeachGuest).beschaeftigt:
				return e
	return {}


## Die Kundschaft dreht sich zu ihr und schaut auf das Teil, danach wieder zu den Brettern.
func _kunde_schaut(an: bool) -> void:
	var g: BeachGuest = _kunde["g"]
	if an != _kunde_da:
		_kunde_da = an
		if an:
			_kunde_yaw = _kunde["yaw"]
			_kunde["yaw"] = _yaw_to(g.position, (s["fig"] as Node3D).position)
		else:
			_kunde["yaw"] = _kunde_yaw
		_kunde["zurueck"] = true
	g.watch = Vector3.INF if not an else (_mitte() if fposmod(_zeig_t, 7.0) < 4.6 else (s["fig"] as Node3D).position + Vector3(0.0, 1.58, 0.0))


## Standplatz mit etwa einer Armlänge Abstand zum Spieler.
func _platz_bei(ich: Vector3) -> int:
	var best := INF
	var out := 0
	for i: int in STEHT:
		var e := absf((SPOTS[i] as Vector2).distance_to(Vector2(ich.x, ich.z)) - 1.05)
		if e < best:
			best = e
			out = i
	return out


## Teil aussuchen (nie zweimal dasselbe hintereinander) und im Regal finden.
func _waehlen() -> bool:
	var arten := WARE.keys()
	if arten.size() > 1:
		arten.erase(_was)
	_was = test_ware if WARE.has(test_ware) else arten.pick_random()
	var o: Vector3 = WARE[_was]["ort"]
	var ort := ShopInside.at(o.x, o.y, o.z)
	if _was == "bindung":
		_ding = (load(Wakeboard.BOOT_PATH) as PackedScene).instantiate()
		add_child(_ding)
		_ding.global_transform = Transform3D(Basis(Vector3.UP, _yaw_haus(-1.0, 0.0)), ort)
		_ding.hide()
		for v: GeometryInstance3D in _ding.find_children("*", "GeometryInstance3D", true, false):
			v.layers |= ShopInside.VISUAL | ShopInside.MOVING
	else:
		_ding = null
		var best := 0.6
		for c in people.walk.shop.get_children():
			if (_was == "brett" and c is Wakeboard) or (_was == "helm" and c is Helmet):
				var e := (c as Node3D).global_position.distance_to(ort)
				if e < best:
					best = e
					_ding = c
		if _ding == null:
			return false
	_regal = _ding.global_transform
	return true


# ---------------------------------------------------------------- Haltung

func freie_hand() -> String:
	return "r" if phase in ["theke", "heim"] and _carry <= 0.0 else ""


func blick() -> Vector3:
	return _schau if _carry > 0.0 else Vector3.INF


## Beim Nehmen auf das Teil, beim Erklären abwechselnd auf das Teil und ins Gesicht (weich, sonst ruckt der Kopf).
func _blick_step(delta: float) -> void:
	if _ding == null or not phase in ["nehmen", "zeigen", "ablegen"]:
		if phase in ["hin", "bringen"]:
			var fig: Node3D = s["fig"]
			_schau = _schau.lerp(fig.global_transform * Vector3(0.0, 1.35, 2.0), 1.0 - exp(-4.0 * delta)) if _schau != Vector3.INF else Vector3.INF
		return
	var ziel := _mitte()
	if phase == "zeigen" and (_zeig < 0.5 or fposmod(_zeig_t, 5.2) > 2.4):
		ziel = (_me if _ich else (_kunde["g"] as Node3D).position) + Vector3(0.0, 1.58, 0.0)
	_schau = ziel if _schau == Vector3.INF else _schau.lerp(ziel, 1.0 - exp(-5.0 * delta))


## Mitte des Teils (Welt).
func _mitte() -> Vector3:
	var hoch := {"bindung": Vector3(0.0, 0.14, -0.05), "brett": Vector3(0.0, 0.0, 0.25), "helm": Vector3(0.0, 0.05, 0.0)}
	return _ding.global_transform * (hoch[_was] as Vector3) if _ding else Vector3.ZERO


func pose(rig: HumanRig) -> void:
	_haltung(rig)
	for side: String in ["l", "r"]:
		_arm_frei(rig, side)


func _haltung(rig: HumanRig) -> void:
	var fig: Node3D = s["fig"]
	var g := fig.global_transform.orthonormalized()
	var mid := (rig.global_pose("upperarm_l").origin + rig.global_pose("upperarm_r").origin) * 0.5
	var chest := g.affine_inverse() * (rig.skeleton.global_transform * mid)
	if _stuetz > 0.0 and phase == "theke":
		_auf_tresen(rig, g, chest)
	if _ding == null:
		return
	if phase in ["nehmen", "ablegen"]:                      # zum Regal hin vorbeugen
		var u := 1.0 - _t / NEHMEN
		var w := sin(PI * clampf(u if phase == "nehmen" else 1.0 - u, 0.0, 1.0))
		rig.bend_spine(Quaternion(Vector3.RIGHT, (0.18 if _was == "brett" else 0.42) * w))
		chest = g.affine_inverse() * (rig.skeleton.global_transform * ((rig.global_pose("upperarm_l").origin + rig.global_pose("upperarm_r").origin) * 0.5))
	var hand := _in_hand(g, chest)
	_ding.global_transform = Transform3D(_regal.basis.orthonormalized().slerp(hand.basis, _nimm).scaled_local(_regal.basis.get_scale()), _regal.origin.lerp(hand.origin, _nimm) + Vector3.UP * 0.10 * sin(PI * _nimm))
	_ding.visible = _was != "bindung" or _nimm > 0.02 or phase == "ablegen"
	var from := rig.snapshot()
	if _was == "brett":
		_arme_brett(rig, g, chest)
	else:
		_arme_klein(rig, g, chest)
	rig.blend_from(from, 1.0 - smoothstep(0.0, 1.0, _carry))


## Lage des Teils in der Hand: tragen -> vorführen (dabei langsam drehen).
func _in_hand(g: Transform3D, chest: Vector3) -> Transform3D:
	var z := smoothstep(0.0, 1.0, _zeig)
	match _was:
		"brett":                                             # hochkant: beim Gehen vor dem Körper, beim Zeigen auf dem Boden stehend neben ihr
			var kehr := PI * (smoothstep(5.0, 6.4, _zeig_t) - smoothstep(10.6, 12.0, _zeig_t))      # Unterseite zeigen und zurück
			var n := Vector3(0.0, 0.0, 1.0).rotated(Vector3.UP, (-0.35 + kehr) * z)
			var b := Basis(n.cross(Vector3.UP), n, Vector3.UP) * Basis(Vector3.RIGHT, 0.05)
			var at := Vector3(0.10, Wakeboard.LENGTH * 0.5 + 0.10, 0.40).lerp(Vector3(0.20, Wakeboard.LENGTH * 0.5 + 0.012, 0.43), z)
			return g * Transform3D(b, at)
		"helm":
			var yaw := 0.9 * sin(_zeig_t * 0.75) * z
			return g * Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, 0.25 * z), chest + Vector3(0.05, -0.27, 0.34).lerp(Vector3(0.08, -0.15, 0.40), z))
	var yaw := PI * 0.5 + 0.8 * sin(_zeig_t * 0.7) * z
	var kipp := 0.55 * smoothstep(0.55, 0.9, sin(_zeig_t * 0.55 - 1.2)) * z      # zwischendurch die Sohle
	return g * Transform3D(Basis(Vector3.RIGHT, -kipp) * Basis(Vector3.UP, yaw), chest + Vector3(0.06, -0.42, 0.32).lerp(Vector3(0.09, -0.30, 0.38), z))


## Bindung und Helm: liegen auf der linken Hand, die rechte zeigt darauf und redet mit.
func _arme_klein(rig: HumanRig, g: Transform3D, chest: Vector3) -> void:
	var unten := _ding.global_transform * (Vector3(0.0, -0.012, -0.063) if _was == "bindung" else Vector3(0.0, -0.075, 0.0))
	rig.arm("l", _sk(rig, unten + g.basis * Vector3(0.045, -0.030, -0.085)), _sk(rig, g * (chest + Vector3(0.9, -0.55, -0.15))))
	rig.lay_hand("l", _dir(rig, g, Vector3(-0.35, 0.0, 1.0)), _dir(rig, g, Vector3(0.0, 1.0, 0.1)), 0.10)
	var z := smoothstep(0.0, 1.0, _zeig)
	var rand := g.affine_inverse() * _mitte() + Vector3(-0.15, 0.0, 0.0)              # Hand an der rechten Seite des Teils
	var t := _zeig_t
	var zeigt := rand + Vector3(0.0, 0.07 * sin(t * 1.5), 0.03 * sin(t * 2.3))
	_rechte_hand(rig, g, chest, rand, zeigt, z)


## Brett: linke Hand an der Kante; rechts beim Tragen die andere Kante, beim Zeigen fährt sie am Brett entlang.
func _arme_brett(rig: HumanRig, g: Transform3D, chest: Vector3) -> void:
	var inv := g.affine_inverse()
	var x := inv.basis * _ding.global_basis.orthonormalized().x
	var links := x if x.x >= 0.0 else -x
	var z := smoothstep(0.0, 1.0, _zeig)
	var m := inv * _ding.global_position
	var hoehe := chest.y - m.y - lerpf(0.30, 0.16, z)
	var breit := Wakeboard.half_width(hoehe) - 0.01
	if z > 0.0 and absf(x.x) < 0.45:                          # beim Umdrehen steht es quer: Hand oben an die Spitze
		links = (links + Vector3(0.0, 0.0, -0.4)).normalized()
	var oben := rig.snapshot()
	rig.grip("l", _sk(rig, g * (m + links * breit + Vector3.UP * hoehe)), _dir(rig, g, Vector3.UP), _sk(rig, g * (chest + Vector3(0.7, -0.5, -0.3))))
	if _nimm < 0.6:
		rig.blend_from(oben, 1.0 - smoothstep(0.0, 0.6, _nimm + 0.35))
	var rand := m - links * breit + Vector3.UP * hoehe
	var zeigt := m + Vector3(-0.13, 0.34 + 0.20 * sin(_zeig_t * 0.9), -0.055)
	if z < 1.0:
		rig.grip("r", _sk(rig, g * rand), _dir(rig, g, Vector3.UP), _sk(rig, g * (chest + Vector3(-0.7, -0.5, -0.3))))
	if z > 0.0:
		var from := rig.snapshot()
		_rechte_hand(rig, g, chest, rand + Vector3(0.0, 0.0, 0.03 * sin(PI * z)), zeigt, z)      # vor dem Körper entlang, nicht über die Drehung der Gelenke
		rig.blend_from(from, 1.0 - smoothstep(0.0, 0.4, z))


## Rechte Hand: am Teil (rand) -> zeigt darauf bzw. redet mit offener Hand, im Wechsel.
func _rechte_hand(rig: HumanRig, g: Transform3D, chest: Vector3, rand: Vector3, zeigt: Vector3, z: float) -> void:
	var t := _zeig_t
	var redet := smoothstep(-0.15, 0.35, sin(t * 0.85 - 0.9)) * z
	var frei := chest + Vector3(-0.27 - 0.07 * sin(t * 1.9), -0.27 + 0.07 * sin(t * 2.7), 0.34 + 0.05 * sin(t * 1.4))
	var at := rand.lerp(zeigt, z).lerp(frei, redet)
	rig.arm("r", _sk(rig, g * (at + Vector3(-0.09, -0.02, -0.08).lerp(Vector3(-0.05, -0.02, -0.12), redet))), _sk(rig, g * (chest + Vector3(-0.6, -0.7, -0.25))))
	var finger := Vector3(0.9, 0.1, 0.8).lerp(Vector3(0.2, 0.35, 1.0), redet)
	var innen := Vector3(1.0, -0.1, -0.35).lerp(Vector3(0.6, 0.7, 0.1), redet)
	rig.lay_hand("r", _dir(rig, g, finger), _dir(rig, g, innen), lerpf(0.30, 0.2, redet))


## Wartet: beide Hände auf der Tresenplatte.
func _auf_tresen(rig: HumanRig, g: Transform3D, chest: Vector3) -> void:
	var from := rig.snapshot()
	rig.bend_spine(Quaternion(Vector3.RIGHT, 0.10))
	var inv := g.affine_inverse()
	for side: String in ["l", "r"]:
		var sx := 1.0 if side == "l" else -1.0
		var p := inv * ShopInside.at(THEKE.x, 1.12, 3.72) + Vector3(sx * 0.21, 0.0, 0.0)      # links = +x der Figur
		rig.arm(side, _sk(rig, g * Vector3(p.x, p.y + 0.045, p.z - 0.02)), _sk(rig, g * (chest + Vector3(sx * 0.8, -0.5, -0.4))))
		rig.lay_hand(side, _dir(rig, g, Vector3(-sx * 0.25, -0.12, 1.0)), _dir(rig, g, Vector3(0.0, -1.0, -0.1)), 0.12)
	rig.blend_from(from, 1.0 - smoothstep(0.0, 1.0, _stuetz))


# ---------------------------------------------------------------- Arme nie durch den Körper

## So weit muss der Punkt (Skelettraum) nach außen, damit er nicht in Körper oder Kleid steckt.
func _raus(rig: HumanRig, p: Vector3) -> Vector3:
	var bone := "pelvis" if p.y < rig.global_pose("spine_01").origin.y else ("spine_02" if p.y < rig.global_pose("spine_03").origin.y else "spine_03")
	var hin := rig.global_pose(bone) * rig.rest_global(bone).affine_inverse()
	var q := hin.affine_inverse() * p                        # wie in der Ruhelage: Vorbeugen und Hüftschwung zählen mit
	if q.y < UMRISS[0][0] or q.y > UMRISS[-1][0]:
		return Vector3.ZERO
	var i := 1
	while q.y > UMRISS[i][0]:
		i += 1
	var a: Array = UMRISS[i - 1]
	var b: Array = UMRISS[i]
	var t: float = (q.y - a[0]) / (b[0] - a[0])
	var hinten := lerpf(a[2], b[2], t)
	var vorne := lerpf(a[3], b[3], t)
	var breit := lerpf(a[1], b[1], t) + ARM_DICK
	var tief := (vorne - hinten) * 0.5 + ARM_DICK
	var m := (vorne + hinten) * 0.5
	var e := Vector2(q.x / breit, (q.z - m) / tief)
	var l := e.length()
	if l >= 1.0 or l < 0.01:
		return Vector3.ZERO
	return hin.basis * (Vector3(q.x / l, q.y, m + (q.z - m) / l) - q)


## Letzter Schritt nach allen Haltungen und Übergängen: Hand und Ellbogen aus dem Kleid schieben, die Hand behält ihre Richtung.
func _arm_frei(rig: HumanRig, side: String) -> void:
	for _n in 4:
		var ell := rig.global_pose("lowerarm_" + side).origin
		var hand := rig.global_pose("hand_" + side)
		var kn := rig.global_pose("middle_01_" + side).origin
		var an_hand := Vector3.ZERO
		for p: Vector3 in [ell.lerp(hand.origin, 0.65), hand.origin, kn, kn + (kn - hand.origin) * 0.6]:
			var w := _raus(rig, p)
			if w.length() > an_hand.length():
				an_hand = w
		var an_ell := Vector3.ZERO
		for p: Vector3 in [ell, ell.lerp(hand.origin, 0.33)]:
			var w := _raus(rig, p)
			if w.length() > an_ell.length():
				an_ell = w
		if maxf(an_hand.length(), an_ell.length()) < 0.001:
			return
		rig.arm(side, hand.origin + an_hand, ell + an_ell * 2.0)
		rig.set_end_basis("hand_" + side, hand.basis)
