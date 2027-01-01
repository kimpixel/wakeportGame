class_name BeachGuests
extends Node3D
## Badegäste auf dem Strand (nur im Strand-Modus, wie BeachPeople: kostet beim Fahren nichts): Familien mit Kindern, Baby und
## Kinderwagen, Freundinnen, drei Kumpels mit Hund, Leute an den Picknicktischen, auf Holzstühlen und auf der Terrasse, Boarder in
## Ausrüstung. Figuren: BeachGuest. Lage in Spielkoordinaten (x, z).
##  * Sitzplätze folgen den Möbeln aus dem Blender-Master (_seat sucht das nächste Möbel), nichts davon steht hier als Höhe
##  * wann = wärmster Bedarf: "warm" nur an Sommertagen, "mild" auch im Frühling/Herbst, "immer" (Boarder) nur nicht bei Schnee und nachts
##  * Wechselt das Wetter, verschwindet niemand: jeder Gast steht auf, geht (Gewitter: rennt) zum blauen Tor am Zugang und kommt von dort zurück
##    (GuestFlow, Wege über GuestPaths); Boarder stellen sich im Gewitter unter (DAECHER). Beim Betreten des Strands steht alles gleich richtig.
##    Beiwerk (Schirm, Kühlbox, Handtuch …) gehört dem nächsten Gast (_assign) und ist da, solange der an seinem Platz ist.
##  * stufe = ab dieser Grafikstufe dabei (0 Niedrig … 2 Hoch)
##  * lager = wer zusammengehört (Familie, Freundinnen, Kumpels): sie teilen sich ihr Beiwerk beim Einpacken (_assign)
## Freihalten: Wege von Schnelli und Ava (BeachPeople.PEOPLE), ca. x 15–22 zwischen z 10 und 30.

const DINGE := "res://assets/characters/gaeste_dinge.glb"
const PER_FRAME := 1                 # so viele Figuren je Bild aufbauen (sonst ruckelt das Betreten); Modelle nicht in Threads laden: das Spiel stürzte dann in ca. jedem zehnten Start ab (40 ms je Modell)
const BUDGET := 6                    # höchstens so viele Haltungen je Bild außerhalb der Nähe
const LAKE := Vector3(-8.0, 1.5, -45.0)

static var _dinge := {}
static var _mats := {}
static var _glas: StandardMaterial3D

var walk: BeachWalk
var quality := 2
var _queue: Array[Dictionary] = []
var _all: Array[Dictionary] = []     # {g, d, due, next, wait, body, stoff}
var _sets: Array[Dictionary] = []    # Beiwerk {node, wann, stufe}
var _dogs: Array[Dictionary] = []     # {n, head, tail, yaw, pitch, lieb = wird gerade gestreichelt}
var towels: Array[Node3D] = []       # freie Handtücher zum Hinlegen (BeachActions), Füße nach +Z
var _level := 0.0
var _ball: Node3D
var _ball_v := Vector2.ZERO
var _ball_p := Vector2.ZERO          # Auflagepunkt (x, z)
var _ball_y := 0.0
static var test_ball: Array[Vector2] = []     # nur Test (--ball=VX,VZ;…): alle 12 s ein Stoß, Log BALL
var _field: AStarGrid2D              # freie Stellen rund um das Ballspiel
var _ball_shape := SphereShape3D.new()
var _boy_shape := CylinderShape3D.new()
var _test_t := 0.0
var _test_n := 0
var _turn := 0
var paths: GuestPaths                # Wege für das Kommen und Gehen (GuestFlow), nach dem Aufstellen gebaut
var _paths_in := 12                  # Bilder bis zum Verteilen des Beiwerks und zum Aufbau des Rasters
var _verteilt := false               # Beiwerk hat seine Besitzer (_assign)
var _reagiert := false               # Stand von GuestFlow.REAGIEREN, nach dem aufgestellt ist (im F4-Panel umschaltbar: _schalte)
var _test_an := -1.0                 # Test --gaeste-reagieren=AN[,AUS]: Schalter zu diesen Zeiten umlegen
var _test_aus := -1.0
var _raster := ""                    # Test --strand-raster=DATEI[,SEK]: Raster als Text; mit SEK erst dann, mit den Spuren aller, die bis dahin gelaufen sind
var _raster_t := -1.0
var _trail := {}                     # Zelle -> Zeichen (o = zu Fuß, B = Rad)
var _daecher: Array[Vector2] = []    # vergebene Unterstände
var _report_t := 0.0
var _report_last := ""
var _ms_flow := 0.0                  # Test: längstes Bild seit der letzten Meldung, nur Bewegen (ms)
var _ms_all := 0.0                   # … und mit den Haltungen
var _ms_sum := 0.0
var _shapes := {}                    # Knoten -> seine Kollisionsformen
var _rids := {}                      # Figur -> ihre Körper
var _ms_n := 0
var _bikes := -1                     # sind die E-Bikes zu sehen? (-1 = noch nicht gesetzt; nur ohne bewegliche Räder)
var raeder: Array[GuestBike] = []    # E-Bikes zum Schieben und Fahren, je Zeile in ebike.json eines
var raeder_fest := false             # alle Räder stehen geparkt: statt der beweglichen (40 Netze, 100 000 Dreiecke, ohne grobe Fern-Netze) zeigt BeachProps wieder das feste Netz
var _lager := {}                     # Lager -> Abläufe der Leute, die zusammengehören (gehen und kommen gemeinsam)
var _gemeinsam := {}                 # je Wetterwechsel: Lager -> gemeinsame Wartezeit
var _ball_ding: Dictionary = {}      # der Ball als Ding des Jungen (GuestFlow)
var _wege := 0                       # so viele Wege dürfen in diesem Bild noch gesucht werden
var _boy: Dictionary = {}            # der Junge mit dem Ball
var _spieler: Array[AudioStreamPlayer3D] = []      # Geräusche der Gäste (ton): fester Vorrat, reihum
var _ton_i := 0
var _ton_cache := {}


## Ding aus gaeste_dinge.glb, Weiß darin wird col.
static func ding(ding_name: String, col := Color.WHITE, col2 := Color(0.93, 0.92, 0.88), logo := 0) -> MeshInstance3D:
	if _dinge.is_empty():
		var sc := (load(DINGE) as PackedScene).instantiate()
		for mi: MeshInstance3D in sc.find_children("*", "MeshInstance3D", true, false):
			_dinge[String(mi.name)] = mi.mesh
		sc.free()
	if ding_name.ends_with("_glas"):
		if _glas == null:
			_glas = StandardMaterial3D.new()
			_glas.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_glas.albedo_color = Color(0.90, 0.95, 0.96, 0.09)
			_glas.roughness = 0.04
			_glas.metallic_specular = 0.8
			_glas.cull_mode = BaseMaterial3D.CULL_DISABLED
		var gl := MeshInstance3D.new()
		gl.mesh = _dinge.get(ding_name)
		gl.material_override = _glas
		gl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return gl
	var tuch := ding_name == "schirm_tuch"
	var cap := ding_name.begins_with("kappe")
	var key := [col, col2, tuch] if not cap else [col, ding_name, logo]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		if cap:                                   # Stoff und Logos stehen als Bilder im Modell
			var src := (_dinge[ding_name] as Mesh).surface_get_material(0) as BaseMaterial3D
			m.shader = preload("res://shaders/kappe.gdshader")
			m.set_shader_parameter("farbe", col)
			m.set_shader_parameter("logo", logo)
			m.set_shader_parameter("bild", src.albedo_texture)
			m.set_shader_parameter("relief", src.normal_texture)
			m.set_shader_parameter("rau", src.roughness_texture)
			_mats[key] = m
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/gast_ding.gdshader")
		m.set_shader_parameter("farbe", col)
		m.set_shader_parameter("farbe2", col2)
		m.set_shader_parameter("tuch", tuch)
		_mats[key] = m
	var out := MeshInstance3D.new()
	out.mesh = _dinge.get(ding_name)
	out.material_override = _mats[key]
	return out


## Rad vor T1 -> Verkaufsfenster am Shop -> Rad
const BIER := [Vector2(38.8, -6.5), Vector2(37.2, -3.0), Vector2(32.6, 3.4), Vector2(31.4, 11.2), Vector2(32.1, 14.8), Vector2(32.4, 16.0), Vector2(32.6, 17.1), Vector2(32.4, 15.9), Vector2(32.1, 14.8), Vector2(30.9, 11.0), Vector2(32.2, 3.4), Vector2(37.6, -3.2)]

const WEISS := Color(0.90, 0.89, 0.85)
const SCHWARZ := Color(0.09, 0.09, 0.10)
const BLAU := Color(0.14, 0.28, 0.46)
const ROT := Color(0.66, 0.17, 0.14)
const GELB := Color(0.88, 0.67, 0.22)
const GRUEN := Color(0.24, 0.40, 0.29)
const TUERKIS := Color(0.22, 0.55, 0.58)
const ROSA := Color(0.85, 0.52, 0.52)
const SAND := Color(0.62, 0.53, 0.40)
const GRAU := Color(0.45, 0.46, 0.48)
const JEANS := Color(0.24, 0.32, 0.44)
const ORANGE := Color(0.88, 0.45, 0.17)
const FLIEDER := Color(0.60, 0.50, 0.70)


## Alle Gäste. at = Platz; face = Punkt, zu dem man schaut; auf = [Möbelart, ungefähre Lage x, z, Platz quer (m), Seite].
func _list() -> Array:
	var see := LAKE
	return [
		# Familie im Sand: Mama mit Baby unter dem Schirm, Papa liest, zwei Kinder bauen eine Burg
		{"who": "guest_f4", "lager": "familie", "at": Vector2(9.0, 14.1), "face": Vector2(6.9, 11.3), "pose": "boden", "beine": "lang", "stuetz": true, "tuch": [TUERKIS, WEISS],
			"shirt": WEISS, "muster": 1, "mfarbe": BLAU, "shorts": JEANS, "hat": "sonnenhut", "shades": true, "look": Vector3(7.0, 3.2, 11.0), "wann": "warm"},
		{"who": "baby", "lager": "familie", "at": Vector2(9.95, 12.95), "face": Vector2(7.8, 10.9), "pose": "boden", "beine": "lang", "act": "nuckeln", "shirt": GELB, "shorts": WEISS, "hat": "sonnenhut",
			"hcol": WEISS, "wann": "warm", "tuch": [ROSA, WEISS, 0.72, 0.95], "getragen": true},
		{"who": "guest_m4", "lager": "familie", "at": Vector2(11.2, 12.3), "face": Vector2(8.9, 9.2), "pose": "bauch", "act": "lesen", "tuch": [BLAU, Color(0.75, 0.80, 0.84)], "shirt": GRUEN,
			"shorts": SAND, "hat": "kappe_klassisch", "logo": 1, "hcol": BLAU, "wann": "warm", "stufe": 1},
		{"who": "kind_f", "lager": "familie", "at": Vector2(6.25, 11.35), "face": Vector2(7.0, 10.9), "pose": "kniet", "act": "bauen", "shirt": ROSA, "muster": 4, "shorts": TUERKIS, "wann": "warm", "look": Vector3(7.6, 3.0, 10.2)},
		{"who": "kleinkind", "lager": "familie", "at": Vector2(7.55, 10.35), "face": Vector2(7.0, 10.9), "pose": "kniet", "act": "buddeln", "shirt": ORANGE, "shorts": BLAU, "hat": "sonnenhut", "hcol": WEISS, "wann": "warm"},
		# zweite Familie steht mit dem Kinderwagen abseits am Rand, oberhalb des Holzschuppens an der Seil-Absperrung (laufen nicht herum); ihr Junge schießt den Ball den Hang hoch (face = bergauf) und wartet, bis er zurückrollt
		{"who": "guest_f2", "lager": "wagen", "at": Vector2(-0.9, 14.6), "face": Vector2(-3.6, 13.6), "wagen": true, "act": "schieben", "shirt": GELB, "shorts": WEISS, "shades": true, "wann": "mild"},
		{"who": "guest_m", "lager": "wagen", "at": Vector2(-0.9, 13.5), "face": Vector2(-3.4, 14.1), "act": "reden", "shirt": WEISS, "muster": 2, "mfarbe": ROT, "shorts": SCHWARZ, "hat": "kappe_klassisch", "logo": 0, "hcol": SCHWARZ, "wann": "mild"},
		{"who": "kind_m", "lager": "wagen", "ball": true, "at": Vector2(5.6, 16.8), "face": Vector2(9.6, 16.9), "pose": "geht", "shirt": BLAU, "muster": 1, "shorts": ROT, "wann": "mild"},
		# zwei Freundinnen auf Handtüchern
		{"who": "guest_f", "lager": "freundinnen", "at": Vector2(12.4, 16.6), "face": Vector2(10.2, 13.4), "pose": "bauch", "act": "handy", "tuch": [ROSA, WEISS], "shirt": FLIEDER, "shorts": WEISS, "shades": true, "wann": "warm"},
		{"who": "guest_f3", "lager": "freundinnen", "at": Vector2(13.4, 15.9), "face": Vector2(11.4, 13.0), "pose": "ruecken", "act": "lesen", "tuch": [GELB, WEISS], "shirt": SCHWARZ, "muster": 4, "shorts": ROT, "shades": true, "wann": "warm"},
		# drei Typen mit Hund, Kühlbox in der Mitte
		{"who": "guest_m2", "lager": "kumpels", "at": Vector2(5.5, 7.6), "face": Vector2(6.3, 6.4), "pose": "boden", "beine": "schneider", "act": "trinken_reden", "ding": "dose", "tuch": [GRAU, SCHWARZ], "shirt": ROT, "shorts": SCHWARZ,
			"hat": "kappe_klassisch", "logo": 2, "hcol": WEISS, "look": Vector3(7.0, 2.9, 5.6), "wann": "warm"},
		{"who": "guest_m3", "lager": "kumpels", "at": Vector2(7.9, 6.9), "face": Vector2(6.3, 6.3), "pose": "boden", "beine": "knie", "act": "trinken", "ding": "flasche", "tuch": [ORANGE, WEISS], "shirt": SCHWARZ, "muster": 2, "mfarbe": GRAU,
			"shorts": SAND, "shades": true, "look": Vector3(5.6, 2.9, 7.4), "wann": "warm"},
		{"who": "guest_m", "lager": "kumpels", "at": Vector2(6.6, 4.9), "face": Vector2(6.3, 6.4), "pose": "boden", "beine": "halb", "act": "essen", "ding": "brot", "tuch": [GRUEN, WEISS], "shirt": TUERKIS, "muster": 3, "mfarbe": WEISS,
			"shorts": BLAU, "look": Vector3(6.4, 2.9, 7.0), "wann": "warm", "stufe": 1},
		# Picknicktische
		{"who": "oma", "auf": ["picknicktisch", 23.1, 1.2, -0.38, 1], "act": "trinken", "ding": "becher", "shirt": FLIEDER, "shorts": SAND, "hat": "sonnenhut", "takt": 16.0, "wann": "mild"},
		{"who": "opa", "auf": ["picknicktisch", 23.1, 1.2, 0.36, 1], "act": "reden", "shirt": WEISS, "muster": 3, "mfarbe": BLAU, "shorts": SAND, "hat": "kappe", "hcol": SAND, "wann": "mild"},
		{"who": "kind_f", "auf": ["picknicktisch", 23.1, 1.2, 0.30, -1], "act": "essen", "ding": "eis", "takt": 5.0, "shirt": GELB, "shorts": JEANS, "wann": "mild", "tall": 1.22},
		{"who": "guest_f4", "auf": ["picknicktisch", 23.1, 1.2, -0.36, -1], "act": "essen", "ding": "brot", "shirt": GRUEN, "shorts": WEISS, "wann": "mild", "stufe": 1},
		{"who": "guest_m4", "auf": ["picknicktisch", 25.6, 0.5, -0.3, 1], "act": "essen", "ding": "brot", "shirt": GRAU, "shorts": SCHWARZ, "shades": true, "wann": "mild", "stufe": 1},
		{"who": "guest_m2", "auf": ["picknicktisch", 25.6, 0.5, 0.2, -1], "act": "handy", "shirt": BLAU, "shorts": SAND, "wann": "mild", "stufe": 2},
		{"who": "guest_f2", "auf": ["picknicktisch", 28.1, -0.2, 0.3, 1], "act": "trinken_reden", "ding": "flasche", "shirt": ORANGE, "shorts": JEANS, "wann": "mild", "stufe": 1},
		{"who": "guest_f", "auf": ["picknicktisch", 28.1, -0.2, 0.3, -1], "act": "trinken", "ding": "becher", "shirt": WEISS, "muster": 4, "mfarbe": ROT, "shorts": ROT, "wann": "mild", "stufe": 1},
		# Holzstühle und Bänke: zuschauen, lesen, tippen
		{"who": "opa", "auf": ["holzstuhl", 13.7, 24.1, 0.33, 1], "act": "zuschauen", "shirt": TUERKIS, "shorts": GRAU, "hat": "sonnenhut", "hcol": SAND, "wann": "mild", "stufe": 1},
		{"who": "oma", "auf": ["holzstuhl", 13.7, 24.1, -0.33, 1], "act": "lesen", "buch": BLAU, "vorn": 0.13, "shirt": ROT, "muster": 4, "shorts": SCHWARZ, "wann": "mild", "stufe": 1},
		{"who": "guest_f3", "auf": ["holzstuhl", 21.6, 20.1, 0.0, 1], "act": "lesen", "shirt": WEISS, "shorts": JEANS, "hat": "sonnenhut", "hcol": WEISS, "wann": "mild", "rad": "ebike_berg_blau"},
		{"who": "guest_m3", "auf": ["holzstuhl", 20.7, 23.3, 0.0, 1], "act": "handy", "shirt": GELB, "shorts": SCHWARZ, "wann": "mild", "stufe": 1},
		{"who": "guest_f", "auf": ["holzstuhl", 18.5, 25.7, 0.33, 1], "act": "trinken_reden", "ding": "becher", "shirt": TUERKIS, "shorts": WEISS, "shades": true, "hat": "sonnenhut", "hcol": WEISS, "wann": "mild", "stufe": 2},
		{"who": "guest_m2", "auf": ["holzstuhl", 18.5, 25.7, -0.33, 1], "act": "zuschauen", "shirt": WEISS, "muster": 1, "mfarbe": SCHWARZ, "shorts": GRUEN, "shades": true, "hat": "kappe_klassisch", "logo": 4, "hcol": GRUEN, "wann": "mild", "stufe": 2},
		# Terrasse vor dem Shop
		# (die beiden sind mit den Stadträdern da, die am Radständer stehen: "rad" = Modell aus ebike.json, damit fahren sie weg und kommen wieder)
		{"who": "guest_f2", "auf": ["plastikstuhl", 27.42, 15.24, 0.0, 1], "act": "trinken", "ding": "becher", "shirt": ROSA, "shorts": SCHWARZ, "wann": "mild", "ueber": true, "rad": "ebike_stadt_blau"},
		{"who": "guest_f4", "auf": ["plastikstuhl", 28.7, 15.53, 0.0, 1], "act": "reden", "shirt": BLAU, "muster": 4, "shorts": WEISS, "shades": true, "wann": "mild", "rad": "ebike_stadt_weiss"},
		{"who": "guest_m", "auf": ["plastikstuhl", 27.93, 18.46, 0.0, 1], "act": "handy", "shirt": GRAU, "shorts": BLAU, "wann": "mild", "stufe": 1},
		{"who": "guest_m4", "auf": ["plastikstuhl", 26.67, 18.16, 0.0, 1], "act": "essen", "ding": "eis", "takt": 6.0, "shirt": SCHWARZ, "shorts": SAND, "hat": "kappe_klassisch", "logo": 6, "hcol": ROT, "wann": "mild", "stufe": 2},
		# Boarder: Schwätzchen vor der Umkleide, einer geht von T1 zu den Pipi-Boxen und zurück, einer mit dem Brett zum T2-Steg und zurück, zwei machen Pause
		{"who": "rider", "at": Vector2(25.6, 28.9), "face": Vector2(26.7, 28.4), "act": "reden", "helmet": 1, "outfit": {"vest": 3, "pants": 1}, "wann": "immer"},
		{"who": "guest_f4", "at": Vector2(26.7, 28.4), "face": Vector2(25.6, 28.9), "act": "helm", "hdesign": 5, "vest": 7, "shirt": SCHWARZ, "shorts": BLAU, "wann": "immer"},
		{"who": "rider", "runde": true, "way": ToiletTrip.hin(), "speed": 1.25, "halt": {}, "act": "", "outfit": {"top": 4, "vest": 6, "pants": 3}, "helmet": 4, "wann": "immer", "stufe": 1},
		{"who": "rider", "way": [Vector2(24.5, 21.4), Vector2(23.2, 17.4), Vector2(23.0, 12.4), Vector2(19.2, 9.0), Vector2(14.6, 6.9), Vector2(9.6, 4.6), Vector2(9.0, 3.6), Vector2(14.9, 6.2), Vector2(19.9, 8.6), Vector2(23.4, 12.0), Vector2(23.2, 16.6)], "speed": 1.3, "every": 6, "pause": Vector2(5, 9),
			"act": "brett", "board": 3, "helmet": 2, "outfit": {"top": 5, "pants": 0}, "wann": "immer"},
		{"who": "guest_m4", "auf": ["holzstuhl", 14.6, 3.0, 0.33, 1], "act": "zuschauen", "vest": 5, "helmet": 6, "shirt": SCHWARZ, "shorts": BLAU, "wann": "immer"},
		{"who": "rider", "auf": ["holzstuhl", 14.6, 3.0, -0.33, 1], "act": "trinken_reden", "ding": "flasche", "hand": "r", "outfit": {"top": 0, "vest": 0, "pants": 1}, "helmet": 7, "wann": "immer", "stufe": 1},
		# Kundschaft im Shop bei den Brettern: Romy berät sie (RomyService)
		{"who": "guest_f3", "haus": Vector2(1.70, 2.76), "hface": Vector2(0.4, 2.45), "act": "", "kunde": true, "shirt": GRUEN, "muster": 1, "shorts": SAND, "wann": "offen"},
		# zwei schauen am Ufer zu
		{"who": "guest_f3", "gr": "ufer", "at": Vector2(0.6, 6.0), "face": Vector2(-3.5, -14.0), "act": "zeigen", "shirt": ORANGE, "shorts": JEANS, "look": see, "wann": "mild"},
		{"who": "guest_m3", "gr": "ufer", "at": Vector2(1.6, 5.5), "face": Vector2(-3.0, -14.0), "act": "trinken", "ding": "dose", "shirt": WEISS, "shorts": GRAU, "hat": "kappe_klassisch", "logo": 5, "hcol": SCHWARZ, "look": see, "wann": "mild", "stufe": 1},
		# Zwei mit dem E-Bike da, abgestiegen, schauen T1 zu: die eine hält ihr Rad, der andere holt sich am Verkaufsfenster ein Bier und trinkt es am Rad
		{"who": "guest_f", "gr": "rad", "act": "rad", "shirt": Color(0.07, 0.11, 0.22), "muster": 2, "mfarbe": Color(0.60, 0.76, 0.86), "shorts": Color(0.06, 0.08, 0.14), "shades": true, "look": see, "wann": "mild", "rad": "ebike_berg_gruen"}.merged(_beim_rad("ebike_berg_gruen")),
		{"who": "guest_m3", "gr": "rad", "way": BIER, "speed": 1.25, "halt": {0: Vector2(50, 80), 6: Vector2(9, 14)}, "blick": {0: Vector2(26.0, -14.0), 6: Vector2(32.9, 18.4)}, "tut": {6: ["trinken", "bier"]},
			"act": "", "shirt": SCHWARZ, "muster": 2, "mfarbe": ROT, "shorts": SCHWARZ, "shades": true, "wann": "mild", "rad": "ebike_berg_rot"},
	]


## Platz links neben dem Lenker eines E-Bikes, Blick in Fahrtrichtung; griff = linker Lenkergriff in der Welt (Zahlen aus build_ebike.py, Ausgabe „Griffe")
static func _beim_rad(model: String) -> Dictionary:
	for it: Dictionary in BeachProps.items("ebike"):
		if it["model"] == model:
			var b := Basis(Vector3.UP, deg_to_rad(it["rot"]))
			var o := Vector3(it["x"], 0.0, it["z"])
			var at := o + b * Vector3(0.02, 0.0, -0.76)
			var to := at + b.x
			return {"at": Vector2(at.x, at.z), "face": Vector2(to.x, to.z), "griff": o + b * Vector3(0.225, 0.951, -0.391)}
	return {"at": Vector2(29.6, 1.7), "face": Vector2(26.0, -14.0)}


func setup(w: BeachWalk, q: int) -> void:
	walk = w
	quality = q
	for i in TOENE:
		var p := AudioStreamPlayer3D.new()
		p.bus = Sfx.BUS_FX
		p.unit_size = 3.0
		p.max_distance = 45.0
		p.max_db = 0.0
		add_child(p)
		_spieler.append(p)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--strand-raster="):
			_raster = arg.substr(16).get_slice(",", 0)
			_raster_t = arg.get_slice(",", 1).to_float() if "," in arg else -1.0
		elif arg.begins_with("--tuch-halt="):
			GuestFlow.test_tuch = arg.substr(12).to_float()
		elif arg.begins_with("--rad-halt="):
			GuestBike.test_halt = arg.substr(11).to_float()
		elif arg == "--gaeste-reagieren":
			GuestFlow.REAGIEREN = true
		elif arg.begins_with("--gaeste-reagieren="):      # Test: erst ab AN s, ab AUS s wieder aus (wie im F4-Panel umgelegt)
			GuestFlow.REAGIEREN = false
			_test_an = arg.substr(19).get_slice(",", 0).to_float()
			_test_aus = arg.get_slice(",", 1).to_float() if "," in arg else -1.0
	_reagiert = GuestFlow.REAGIEREN
	if _reagiert:
		_raeder_bauen()
	if w.game._quit_after > 0.0:
		print("GÄSTE reagieren aufs Wetter: %s" % ("an" if _reagiert else "aus (F4 „Gäste“, --gaeste-reagieren)"))
	var last: Dictionary = {}
	for d: Dictionary in _list() + BeachParty.gaeste():
		if d.has("folgt"):
			d["folgt"] = last
		if d.has("getragen"):                     # das Baby nimmt die Mutter (Eintrag davor) auf den Arm, wenn sie geht
			d["von"] = last
		last = d
		if int(d.get("stufe", 0)) <= quality:
			_queue.append(d)
	_build_things()
	for i in 2 if quality > 0 else 1:           # paddeln bäuchlings um den Schwimmsteg
		var p := SupPaddler.new()
		add_child(p)
		if p.setup(i):
			_sets.append({"node": p, "wann": "mild", "gr": "sup"})
		else:
			p.queue_free()
	var weather: Weather = w.game.weather
	weather.changed.connect(_season)
	_season()


## Bewegliche E-Bikes statt des festen Netzes (nur mit GuestFlow.REAGIEREN; sonst steht das feste da). Wird der
## Schalter erst später umgelegt, bekommen die Gäste, die schon dastehen, hier ihr Rad.
func _raeder_bauen() -> void:
	if not raeder.is_empty() or GuestBike.netze().is_empty():
		return
	var mat := _bike_mat()
	for it: Dictionary in BeachProps.items("ebike"):
		raeder.append(GuestBike.new(self, it, mat))
		if walk.game._quit_after > 0.0:
			print("RAD %s steht bei %s" % [it["model"], raeder[-1].n.position.snappedf(0.01)])
	raeder_fest = false
	BeachProps.show_bikes(walk.game.beach, false)
	for s in _all:
		if s.has("flow"):
			_rad_von(s["flow"], s["d"])


## Sein E-Bike ("rad" in _list()).
func _rad_von(flow: GuestFlow, d: Dictionary) -> void:
	for b in raeder:
		if b.model == str(d.get("rad", "")) and b.wer == null:
			flow.rad = b
			b.wer = flow
			if flow.ist == GuestFlow.FORT:
				b.weg()


## Schalter GuestFlow.REAGIEREN im laufenden Strand-Modus umgelegt. An: Räder und (ein paar Bilder später, bis die Kollision des festen
## Netzes weg ist) das Wege-Raster entstehen. Aus: jeder ist sofort dort, wo ihn das Wetter haben will.
func _schalte(on: bool) -> void:
	_reagiert = on
	if on and raeder.is_empty():
		_raeder_bauen()
		_paths_in = 3
	if walk.game._quit_after > 0.0:
		print("GÄSTE reagieren aufs Wetter: %s" % ("an" if on else "aus"))
	_season()


const WANN := {"immer": 1.0, "offen": 1.5, "mild": 2.0, "warm": 3.0}

## Wer bei welchem Szenario da ist (Matrix des Nutzers vom 29.12.2026): je Gruppe ein Zeichen je Szenario in der Reihenfolge von SZENEN.
## x = da, - = geht nach Hause, d = stellt sich unter (nur wer einen Unterstand hat: DAECHER). Gruppe eines Gasts: gruppe().
## Wetter von Hand (Weather.scenario == "") und unbekannte Szenarien: wie früher nach der Stufe (level, WANN).
## Neues Szenario: hier und in jeder Zeile eine Spalte anhängen.
const SZENEN := ["earlybird", "hochsommer", "kondens", "gewitter", "regen", "strahlen", "regenbogen", "afterhour", "baumschatten", "blauestunde", "nacht", "oktober", "nikolaus", "lava", "schoko", "weltraum"]
const DA := {
	#             Early Bird | Hochsommer | Kondensstreifen | Gewitter | Regen | Himmel reißt auf | Nach dem Schauer | After Hour | Hinter den Bäumen | Blaue Stunde | Nacht | Oktober | Nikolaus | Lava | Schoko-See | Weltraum
	"familie":     "-xx--x--------x-",      # Familie im Sand (Lager familie)
	"freundinnen": "-xx--x--------x-",
	"kumpels":     "-xx--x--x--x--x-",      # mit Hund
	"handtuch":    "-xx--x--------x-",      # freie Handtücher
	"wagen":       "-xx--x--------x-",      # Familie mit Kinderwagen, Junge mit Ball
	"tisch":       "-xx--xx-xx-x--x-",      # Picknicktische
	"holzstuhl":   "-xx--x---x-x--x-",
	"terrasse":    "-xx--xxxxx-x--xx",
	"ufer":        "-xx--xxxxx-x--xx",      # zwei Zuschauer am Ufer
	"rad":         "-xx--xxxx--x--x-",      # E-Bike-Paar an T1 (und Räder ohne Besitzer, beim Fahren alle)
	"sup":         "-xx-xxxxx--x--x-",      # SUP-Paddler am Steg
	"feier":       "xxxxxxxxxxxxxxxx",      # Feier an der Außenbar (BeachParty): immer (Nutzervorgabe)
	# ohne eigene Zeile: nach "wann"
	"warm":        "-xx--xxxx-----x-",
	"mild":        "-xx--xxxxx-x--x-",
	"offen":       "-xxxxxxxxx-x-xxx",      # Kundin im Shop
	"immer":       "xxxdxxxxxx-x-xxx",      # Boarder
}


## Zeile der Matrix für diesen Gast bzw. dieses Beiwerk: "gr", sonst Lager, sonst Möbel, sonst "wann". Boarder und Kundin immer nach "wann".
static func gruppe(d: Dictionary) -> String:
	var wann: String = d.get("wann", "mild")
	if d.has("gr"):
		return d["gr"]
	if wann in ["immer", "offen"]:
		return wann
	if d.has("lager"):
		return d["lager"]
	if d.has("auf"):
		return ({"picknicktisch": "tisch", "holzstuhl": "holzstuhl", "plastikstuhl": "terrasse"} as Dictionary).get(d["auf"][0], wann)
	return wann


## Stehen die E-Bikes da? (beim Fahren nie)
static func raeder_da(w: Weather) -> bool:
	var i := SZENEN.find(w.scenario)
	return (DA["rad"] as String)[i] == "x" if i >= 0 else level(w) >= float(WANN["mild"])


## x = da, - = fort, d = unter einem Dach
func _zustand(d: Dictionary) -> String:
	var w: Weather = walk.game.weather
	var i := SZENEN.find(w.scenario)
	if i >= 0:
		return (DA[gruppe(d)] as String)[i]
	if d.get("gr", "") == "feier":
		return "x"
	var wann: String = d.get("wann", "mild")
	if w.storm >= 0.5:
		return "x" if d.has("haus") else ("d" if wann in ["immer", "offen"] else "-")
	return "x" if _level >= float(WANN[wann]) else "-"
## Beiwerk -> wie es getragen wird (GuestFlow.nimmt_ding); ohne Eintrag bleibt es einfach da, solange sein Besitzer am Platz ist
const ART := {"kuehlbox": "box", "tasche": "tasche", "eimer": "eimer", "schuhe": "klein", "flasche": "klein", "dose": "klein", "pommes": "klein", "sandburg": "burg"}
## Unterstände der Boarder im Gewitter (Spiel-x/z), jeder nimmt den nächsten freien: sie drängen sich unter das Vordach an der Umkleide
const DAECHER: Array[Vector2] = [Vector2(27.2, 28.6), Vector2(28.0, 28.95), Vector2(28.8, 28.6), Vector2(27.6, 29.5), Vector2(28.5, 29.6)]


## Wie viel ist bei diesem Wetter los? 0 niemand, sonst alle bis zu dieser Stufe aus WANN (auch die E-Bikes).
static func level(w: Weather) -> float:
	if w.storm >= 0.5 or w.snow_now >= 0.1 or w.daylight <= 0.25:
		return 0.0
	if w.scenario == "earlybird":                    # nur Boarder und die benannten Figuren (Nutzervorgabe)
		return 1.0
	if w.rain_now >= 0.2 or w.warm <= 0.4:
		return 1.5
	return 2.0 if w.warm < 0.72 or w.daylight < 0.4 else 3.0


## Wie eilig haben es die Leute bei diesem Wetter? 0 gemütlich, 1 zügig (Regen, Schnee), 2 Flucht (Gewitter)
static func hurry(w: Weather) -> int:
	return 2 if w.storm >= 0.5 else (1 if w.rain_now >= 0.2 or w.snow_now >= 0.1 else 0)


## Wo soll dieser Gast bei diesem Wetter sein? platz / weg / schutz (Boarder im Gewitter: unter einem Dach)
func _soll(d: Dictionary) -> String:
	match _zustand(d):
		"x":
			return "platz"
		"d":
			return "schutz"
	return "weg"


## Wer ist bei diesem Wetter da? Die Gäste gehen und kommen selbst (GuestFlow), Beiwerk ohne Besitzer wechselt einfach.
func _season() -> void:
	_level = level(walk.game.weather)
	_gemeinsam.clear()
	var e := hurry(walk.game.weather)
	if walk.game._quit_after > 0.0:
		var w: Weather = walk.game.weather
		var da: Array = []
		for gr: String in DA:
			da.append("%s=%s" % [gr, _zustand({"gr": gr})])
		print("GÄSTE Wetter %s: Stufe %.1f, Eile %d (Gewitter %.2f, Regen %.2f, Schnee %.2f, warm %.2f, Tageslicht %.2f) %s" % [w.scenario, _level, e, w.storm, w.rain_now, w.snow_now, w.warm, w.daylight, " ".join(da)])
	var gleich := not _verteilt or not _reagiert     # beim Aufstellen und ohne GuestFlow.REAGIEREN wechselt alles sofort
	for s in _all:
		if s.has("flow"):
			if _reagiert:
				(s["flow"] as GuestFlow).ziel(_soll(s["d"]), e)
			else:
				(s["flow"] as GuestFlow).sofort(_soll(s["d"]), e)
		elif not s["d"].has("von") and (gleich or s["d"].get("gr", "") == "feier"):        # sonst nur, wenn niemand hinsieht (_step_flow)
			_show(s["g"], s["d"])
	for s in _sets:
		if not s.has("wer") and not s.has("traeger") and gleich:      # was jemand trägt, kommt und geht mit ihm
			_show(s["node"], s)


func _here(d: Dictionary) -> bool:
	return _zustand(d) != "-"                         # (der Boarder auf der Runde bleibt auch im Gewitter: "d")


func _show(n: Node3D, d: Dictionary) -> void:
	_sichtbar(n, _here(d))


func _sichtbar(n: Node3D, on: bool) -> void:
	if n.visible == on:
		return
	n.visible = on
	if not _shapes.has(n):                            # einmal suchen: die Figuren haben Hunderte Knoten
		_shapes[n] = n.find_children("*", "CollisionShape3D", true, false)
	for c: CollisionShape3D in _shapes[n]:
		c.set_deferred("disabled", not on)


func paths_ready() -> bool:
	return paths != null and paths.ready


## Sieht die Kamera diese Stelle (bis 90 m)?
func sieht(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.global_position.distance_to(p) < 90.0 and (cam.is_position_in_frustum(p) or cam.is_position_in_frustum(p + Vector3.UP * 1.5))


# ---------------------------------------------------------------- Aufbau

func _ground(x: float, z: float) -> float:
	return walk._floor_at(x, z)


func _build_one(d: Dictionary) -> void:
	var g := BeachGuest.new()
	add_child(g)
	d["seed"] = fposmod(_all.size() * 7.31 + 1.7, 40.0)
	var pos := Vector3.ZERO
	var yaw := 0.0
	if d.has("auf"):
		d["pose"] = "stuhl"
		var xf := _seat(d)
		pos = xf.origin
		yaw = xf.basis.get_euler().y
		if not d.has("look") and d["act"] in ["zuschauen", "lesen", "trinken_reden"] and d["auf"][0] != "picknicktisch":
			d["look"] = LAKE
	else:
		var p := Vector2.ZERO
		var f := Vector2.ONE
		if d.has("bar"):                              # hinter dem Tresen der Außenbar (BeachParty)
			var bar := BeachProps.place(BeachProps.items("aussenbar")[0])
			var platz := bar * (d["bar"] as Vector3)
			var vor := platz + bar.basis.z
			p = Vector2(platz.x, platz.z)
			f = Vector2(vor.x, vor.z)
		elif d.has("haus"):
			p = BeachWalk.house(d["haus"].x, d["haus"].y)
			f = BeachWalk.house(d["hface"].x, d["hface"].y)
		elif d.has("way"):
			p = d["way"][0]
			f = d["way"][1]
			d["pose"] = "geht"
		elif d.has("folgt"):
			d["pose"] = "geht"
			p = d["folgt"]["way"][0] + Vector2(1.0, 0.0)
			f = d["folgt"]["way"][1]
		else:
			p = d["at"]
			f = d["face"]
		pos = Vector3(p.x, _ground(p.x, p.y), p.y)
		yaw = atan2(f.x - p.x, f.y - p.y)
		if d.has("bar"):
			pos.y = (BeachProps.place(BeachProps.items("aussenbar")[0]) * (d["bar"] as Vector3)).y
	g.position = pos
	g.rotation.y = yaw
	var tuch: MeshInstance3D = null
	if d.has("tuch"):                               # eigener Knoten neben der Figur: es bleibt liegen, wenn sie aufsteht und geht
		tuch = _towel(g, d["tuch"])
		add_child(tuch)
		g.position.y += 0.012
	if not g.setup(d):
		g.queue_free()
		return
	if d.get("pose", "") in ["boden", "ruecken", "bauch", "kniet"]:       # am Hang mitneigen
		_tilt_to_ground(g, yaw)
	_solid(g, d)
	if d.get("wagen", false):
		_pram(g)
	var s := {"g": g, "d": d, "due": 0.0, "last": 0.0, "next": 1, "wait": 0.0, "side": 0.0}
	d["_g"] = g
	if d.get("kunde", false):
		g.add_to_group(ShopInside.FIGUR)
	s["yaw"] = g.rotation.y
	if tuch:
		s["tuch"] = tuch
	_all.append(s)
	_own_bodies(g)                                   # einmal suchen, solange ohnehin aufgebaut wird
	_shapes[g] = g.find_children("*", "CollisionShape3D", true, false)
	if d.has("runde"):
		var trip := ToiletTrip.new(self, s)
		if trip.start():
			s["trip"] = trip
		_show(g, d)
	elif d.get("gr", "") == "feier":                 # kommen und gehen mit der ganzen Feier, ohne eigenen Ablauf
		_show(g, d)
	elif d.has("von") and _flow_of(d["von"]) != null:      # Baby: gehört zur Mutter
		s["wer"] = _flow_of(d["von"])
		(s["wer"] as GuestFlow).nimmt_kind(s)
	else:
		if d.has("ball"):
			_boy = s
		var flow := GuestFlow.new(self, s)
		s["flow"] = flow
		_rad_von(flow, d)
		if d.get("wann", "mild") in ["immer", "offen"] and not d.has("haus"):
			flow.dach = _dach(Vector2(g.position.x, g.position.z))
		if flow.gruppe != "":
			if not _lager.has(flow.gruppe):
				_lager[flow.gruppe] = []
			(_lager[flow.gruppe] as Array).append(flow)
		flow.start(_soll(d), hurry(walk.game.weather))
		if d.has("ball"):
			_make_ball(s)
	if tuch and (s.has("flow") or s.has("wer")):      # sein Handtuch nimmt er mit (das unter dem Baby die Mutter, nach dem Baby)
		var a: Array = d["tuch"]
		(s.get("flow", s.get("wer")) as GuestFlow).nimmt_ding({"art": "tuch", "flat": tuch, "eltern": self, "heim": tuch.transform,
			"lang": float(a[3]) if a.size() > 3 else 1.95, "nach_kind": d.has("von")})


## Ablauf des Gasts mit diesen Daten.
func _flow_of(d: Dictionary) -> GuestFlow:
	for s in _all:
		if is_same(s["d"], d):
			return s.get("flow")
	return null


## Gehört dieser Platz einem Gast, der gerade da oder unterwegs ist? (BeachActions: dort setzt man sich nicht hin)
func vergeben(pos: Vector3) -> bool:
	for s in _all:
		var f: GuestFlow = s.get("flow")
		if f != null and f.ist != GuestFlow.FORT and f.ist != GuestFlow.SCHUTZ and f.heim().distance_to(pos) < 0.42:
			return true
	return false


## Nächster freier Unterstand für einen Boarder (jeder hat seinen eigenen).
func _dach(at: Vector2) -> Vector2:
	var best := Vector2.INF
	for p: Vector2 in DAECHER:
		if not p in _daecher and (best == Vector2.INF or p.distance_to(at) < best.distance_to(at)):
			best = p
	if best != Vector2.INF:
		_daecher.append(best)
	return best


func _tilt_to_ground(n: Node3D, yaw: float) -> void:
	var x := n.position.x
	var z := n.position.z
	var up := Vector3(_ground(x - 0.7, z) - _ground(x + 0.7, z), 1.4, _ground(x, z - 0.7) - _ground(x, z + 0.7)).normalized()
	var axis := Vector3.UP.cross(up)
	n.basis = Basis(Vector3.UP, yaw)
	if axis.length() > 0.001:
		n.basis = Basis(axis.normalized(), Vector3.UP.angle_to(up)) * n.basis


## Sitzplatz auf dem Möbel, das der angegebenen Lage am nächsten steht (alle drei Arten schauen nach lokal -Z).
func _seat(d: Dictionary) -> Transform3D:
	var a: Array = d["auf"]
	var best := {}
	var best_d := INF
	for it: Dictionary in BeachProps.items(a[0]):
		if a[0] == "plastikstuhl" and not str(it["model"]).begins_with("plastikstuhl") or it["model"] == "Holztisch" \
				or a[0] == "feier" and not str(it["model"]).begins_with("festbank"):
			continue
		var e := Vector2(float(it["x"]) - float(a[1]), float(it["z"]) - float(a[2])).length()
		if e < best_d:
			best_d = e
			best = it
	var xf := BeachProps.place(best, a[0] != "plastikstuhl")
	var k := xf.basis.get_scale().x
	var side: float = a[4]
	var local := Vector3(float(a[3]) / k, 0.0, 0.0)
	match a[0]:
		"picknicktisch":
			local.z = 0.74 * side
			d["seat"] = 0.44
			d["feet"] = 0.36
			d["lean"] = -0.12
		"feier":
			d["seat"] = 0.49
			d["feet"] = 0.40
			d["lean"] = -0.10
		"sitzbank":
			local.z = 0.02
			d["seat"] = 0.44
			d["feet"] = 0.42
			d["lean"] = 0.2
		"holzstuhl":
			local.z = -0.03 - float(d.get("vorn", 0.0)) / k
			d["seat"] = (0.31 if best["model"] == "Bank_4" else 0.25) * k
			d["feet"] = 0.60 - float(d.get("vorn", 0.0))
			d["lean"] = 0.38
		_:
			local.z = 0.06
			d["seat"] = 0.43
			d["lean"] = 0.16
	var p := xf * local
	var dir := (xf.basis * Vector3(0.0, 0.0, -1.0)) * side
	dir = Vector3(dir.x, 0.0, dir.z).normalized()
	var tafel := {}
	if a[0] == "feier":                              # Bank an der langen Seite: Blick zum nächsten Tisch
		for it: Dictionary in BeachProps.items("feier"):
			if str(it["model"]).begins_with("festtisch") and Vector2(float(it["x"]) - p.x, float(it["z"]) - p.z).length() < (INF if tafel.is_empty() else Vector2(float(tafel["x"]) - p.x, float(tafel["z"]) - p.z).length()):
				tafel = it
		if Vector3(float(tafel["x"]) - p.x, 0.0, float(tafel["z"]) - p.z).dot(dir) < 0.0:
			dir = -dir
	match a[0]:
		"feier":
			d["platte"] = _table(BeachProps.place(tafel, true), 0.765, Vector2(1.10, 0.35), p, dir)
		"picknicktisch":
			d["platte"] = _table(xf, 0.75, Vector2(0.975, 0.45), p, dir)
		"plastikstuhl":
			for it: Dictionary in BeachProps.items("plastikstuhl"):
				if it["model"] == "glastisch" and Vector2(float(it["x"]) - p.x, float(it["z"]) - p.z).length() < 1.1:
					d["platte"] = _table(BeachProps.place(it), 0.72, Vector2(0.35, 0.35), p, dir)
	var toe := p + dir * (float(d["feet"]) if d.has("feet") else 0.42)      # am Hang liegt der Boden vor dem Möbel tiefer oder höher
	d["boden"] = clampf(_ground(toe.x, toe.z) - p.y, -0.25, 0.2)
	return Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.z)), p)


## Tischplatte vor einem Sitz, vom Sitz aus gesehen: h = Oberkante, l/r = Abstand der Kante vor der linken/rechten Hand (INF = dort keine).
static func _table(xf: Transform3D, top: float, half: Vector2, p: Vector3, dir: Vector3) -> Dictionary:
	var inv := xf.affine_inverse()
	var left := Vector3(dir.z, 0.0, -dir.x)
	var out := {"h": (xf * (inv * (p + dir * 0.4) * Vector3(1, 0, 1) + Vector3(0.0, top, 0.0))).y - p.y, "l": INF, "r": INF}
	for side: String in ["l", "r"]:
		var o := p + left * (0.16 if side == "l" else -0.16)
		for i in 60:
			var q := inv * (o + dir * i * 0.01)
			if absf(q.x) < half.x and absf(q.z) < half.y:
				out[side] = i * 0.01
				break
	return out


## Kollision für den Spieler: Stehende Kapsel, Sitzende Zylinder, Liegende Kasten.
func _solid(g: Node3D, d: Dictionary) -> void:
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	body.collision_layer = BeachWalk.LAYER
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var tall := 1.7 if not BeachGuest.REAL.has(d["who"]) else float(BeachGuest.REAL[d["who"]])
	if d.get("pose", "") in BeachGuest.LYING:
		var b := BoxShape3D.new()
		b.size = Vector3(0.55, 0.5, 1.7)
		col.shape = b
		col.position.y = 0.2
	else:
		var c := CylinderShape3D.new()
		var low: bool = d.get("pose", "steht") in ["boden", "kniet"]
		c.radius = 0.34 if low else 0.23
		c.height = tall * (0.55 if low else 0.95)
		col.shape = c
		col.position.y = c.height * 0.5
	body.add_child(col)
	g.add_child(body)


## Handtuch: folgt dem Boden, gut 1 cm dick, mit Falten (unter der Figur flacher). a = [Farbe, Streifen, Breite, Länge]
func _towel(g: Node3D, a: Array) -> MeshInstance3D:
	var size := Vector2(float(a[2]) if a.size() > 2 else 0.95, float(a[3]) if a.size() > 3 else 1.95)
	var xf := Transform3D(Basis(Vector3.UP, g.rotation.y), g.position)
	var sd := g.position.x * 3.7 + g.position.z * 1.9
	# Boden nur grob abtasten (die Geländehöhe ist teuer), dazwischen geradlinig
	const GX := 6
	const GZ := 12
	var soil := PackedFloat32Array()
	for iz in GZ + 1:
		for ix in GX + 1:
			var w := xf * Vector3((ix / float(GX) - 0.5) * size.x, 0.0, (iz / float(GZ) - 0.5) * size.y)
			soil.append(_ground(w.x, w.z) - g.position.y)
	var nx := int(size.x / 0.025)
	var nz := int(size.y / 0.025)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# ein Ring mehr als das Tuch: die Kante fällt bis in den Sand
	for iz in range(-1, nz + 2):
		for ix in range(-1, nx + 2):
			var u := clampf(ix / float(nx), 0.0, 1.0)
			var v := clampf(iz / float(nz), 0.0, 1.0)
			var skirt := ix < 0 or iz < 0 or ix > nx or iz > nz
			var q := Vector3((u - 0.5) * size.x, 0.0, (v - 0.5) * size.y)
			var side := smoothstep(0.45, 1.0, maxf(absf(u * 2.0 - 1.0), absf(v * 2.0 - 1.0)))
			# Kanten nicht schnurgerade
			q.x += (0.014 * sin(v * 7.0 + sd) + 0.006 * sin(v * 19.0 + sd * 2.0)) * (u * 2.0 - 1.0)
			q.z += (0.012 * sin(u * 5.0 + sd * 1.3) + 0.005 * sin(u * 13.0 + sd)) * (v * 2.0 - 1.0)
			var h := 0.0
			for k in 5:          # Falten: schmale Wülste schräg über das Tuch, laufen aus
				var ang := sd * 1.7 + k * 1.25
				var along := Vector2(cos(ang), sin(ang))
				var c := Vector2(sin(sd + k * 2.4) * 0.42 * size.x, sin(sd * 0.7 + k * 4.1) * 0.42 * size.y)
				var p := Vector2(q.x, q.z) - c
				var d := p.dot(along.orthogonal()) + 0.03 * sin(p.dot(along) * 9.0 + k)
				h += exp(-pow(d / 0.022, 2.0) - pow(p.dot(along) / 0.30, 2.0)) * lerpf(0.007, 0.022, side)
			h += (0.003 + 0.004 * side) * (1.0 + sin(q.x * 17.0 + sd) * sin(q.z * 13.0 + sd * 0.6))
			var fx := minf(u * GX, GX - 0.001)
			var fz := minf(v * GZ, GZ - 0.001)
			var o := int(fz) * (GX + 1) + int(fx)
			var ground := lerpf(lerpf(soil[o], soil[o + 1], fposmod(fx, 1.0)), lerpf(soil[o + GX + 1], soil[o + GX + 2], fposmod(fx, 1.0)), fposmod(fz, 1.0))
			q.y = ground + (0.012 + minf(h, 0.03) if not skirt else -0.02)
			if skirt:
				q.x += 0.004 * signf(ix - nx * 0.5) * float(ix < 0 or ix > nx)
				q.z += 0.004 * signf(iz - nz * 0.5) * float(iz < 0 or iz > nz)
			st.set_uv(Vector2(u, v) * size)
			st.add_vertex(q)
	var row := nx + 3
	for iz in nz + 2:
		for ix in nx + 2:
			var i := iz * row + ix
			for k: int in [i, i + 1, i + row, i + 1, i + row + 1, i + row]:
				st.add_index(k)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Fabric.towel(a[0], a[1], size)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.transform = xf                         # eigener Knoten in der Welt (der Aufrufer hängt ihn ein): kein top_level, das ließ das Spiel beim Beenden abstürzen,
	return mi                                 # sobald so ein Netz bei brennenden Lampen ausgeblendet wurde (Engine: „indexing did not unpair geometries from light“)


func _pram(g: Node3D) -> void:
	var n := Node3D.new()
	n.position = Vector3(0.0, 0.0, 0.94)
	g.add_child(n)
	n.add_child(ding("kinderwagen"))
	var baby := BeachGuest.new()
	n.add_child(baby)
	baby.position = Vector3(0.0, 0.445, -0.09)
	if baby.setup({"who": "baby", "tall": 0.66, "pose": "stuhl", "seat": 0.03, "lean": 0.35, "feet": 0.24, "act": "nuckeln", "shirt": WEISS, "shorts": TUERKIS, "hat": "sonnenhut", "hcol": GELB}):
		g.set_meta("baby", baby)
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	body.collision_layer = BeachWalk.LAYER
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(0.55, 1.0, 0.95)
	col.shape = b
	col.position.y = 0.5
	body.add_child(col)
	n.add_child(body)


func _thing(ding_name: String, x: float, z: float, yaw := 0.0, col := Color.WHITE, wann := "warm", lift := 0.0) -> Node3D:
	var n := ding(ding_name, col)
	n.position = Vector3(x, _ground(x, z) + lift, z)
	n.rotation.y = yaw
	add_child(n)
	_sets.append({"node": n, "wann": wann, "art": ART.get(ding_name, "")})
	return n


## Handtuch ohne Gast, Füße zum See.
func _free_towel(x: float, z: float, col: Array) -> void:
	var n := Node3D.new()
	n.position = Vector3(x, _ground(x, z) + 0.012, z)
	n.rotation.y = atan2(LAKE.x - x, LAKE.z - z)
	add_child(n)
	var tuch := _towel(n, col)
	tuch.transform = Transform3D.IDENTITY         # liegt genau auf dem Knoten
	n.add_child(tuch)
	towels.append(n)
	_sets.append({"node": n, "wann": "warm", "gr": "handtuch", "art": "tuch", "mehr": {"flat": tuch, "frei": n, "eltern": n, "heim": Transform3D.IDENTITY, "lang": 1.95}})


func _umbrella(x: float, z: float, lean: Vector2, col: Color, wann := "warm") -> void:
	var n := Node3D.new()
	n.position = Vector3(x, _ground(x, z), z)
	n.basis = Basis(Vector3(lean.y, 0.0, -lean.x).normalized(), lean.length())
	n.add_child(ding("schirm_stock"))
	var t := ding("schirm_tuch", col)
	t.position.y = 2.04
	n.add_child(t)
	var body := StaticBody3D.new()
	body.collision_layer = BeachWalk.LAYER
	body.collision_mask = 0
	var c := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = 0.05
	cy.height = 2.0
	c.shape = cy
	c.position.y = 1.0
	body.add_child(c)
	n.add_child(body)
	add_child(n)
	_sets.append({"node": n, "wann": wann, "art": "schirm", "mehr": {"tuch": t, "koerper": c}})


func _build_things() -> void:
	# Familie
	_umbrella(10.25, 13.75, Vector2(0.05, -0.10), TUERKIS)
	_thing("sandburg", 7.0, 10.9, 0.4)
	_thing("eimer", 6.55, 10.35, 0.0, ROT)
	_thing("kuehlbox", 9.85, 15.35, 0.7)
	_thing("tasche", 10.35, 14.75, 0.3, ORANGE)
	_thing("schuhe", 8.4, 14.6, -2.2, ROSA)
	_thing("schuhe", 12.2, 11.5, 1.2, BLAU)
	# Freundinnen
	_umbrella(13.75, 17.0, Vector2(-0.06, -0.08), ROSA)
	_thing("tasche", 14.35, 16.3, 1.1, TUERKIS)
	_thing("schuhe", 11.8, 17.7, 0.5, SCHWARZ)
	_thing("flasche", 12.95, 15.0, 0.0, Color.WHITE, "warm", 0.09)
	# Kumpels
	_thing("kuehlbox", 6.75, 6.45, 0.35)
	_thing("dose", 6.1, 6.75, 0.0, Color.WHITE, "warm", 0.055)
	_thing("dose", 7.2, 7.1, 0.0, Color.WHITE, "warm", 0.055)
	_thing("schuhe", 8.8, 7.5, 0.9, SAND)
	_dog(5.0, 6.0, atan2(1.2, 0.5))
	_free_towel(12.7, 20.2, [BLAU, WEISS])
	_free_towel(11.6, 21.4, [ORANGE, GELB])
	# auf den Tischen (die Mitte bleibt frei für das, was Ava bringt: AvaService.ZIELE)
	_on_table("picknicktisch", 23.1, 1.2, [["kuehlbox", 0.72, 0.0, 0.0]])
	_on_table("picknicktisch", 25.6, 0.5, [["pommes", 0.45, 0.15, 0.0], ["dose", 0.6, -0.2, 0.06]])
	_on_table("picknicktisch", 28.1, -0.2, [["tasche", 0.6, 0.0, 0.0]])


## Dinge auf einem Tisch: [Ding, x, z (Tischraum), halbe Höhe des Dings; -1 = flach hinlegen]
func _on_table(kind: String, x: float, z: float, things: Array) -> void:
	for it: Dictionary in BeachProps.items("plastikstuhl" if kind == "glastisch" else kind):
		if it["model"] != kind or Vector2(float(it["x"]) - x, float(it["z"]) - z).length() > 1.0:
			continue
		var xf := BeachProps.place(it, kind != "glastisch")
		for t: Array in things:
			var n := ding(t[0], ORANGE if t[0] == "tasche" else Color.WHITE)
			var flat := float(t[3]) < 0.0
			n.transform = xf * Transform3D(Basis(Vector3.UP, float(t[1]) * 9.0) * (Basis(Vector3.RIGHT, PI * 0.5) if flat else Basis.IDENTITY),
				Vector3(t[1], (0.75 if kind != "glastisch" else 0.722) + (0.006 if flat else float(t[3])), t[2]))
			add_child(n)
			_sets.append({"node": n, "wann": "mild", "art": ART.get(t[0], "")})
		return


# ---------------------------------------------------------------- Hund

func _dog(x: float, z: float, yaw: float) -> void:
	var n := Node3D.new()
	n.position = Vector3(x, _ground(x, z) - 0.005, z)
	n.rotation.y = yaw
	add_child(n)
	n.add_child(ding("hund"))
	var head := ding("hund_kopf")
	head.position = Vector3(0.0, 0.575, 0.115)
	n.add_child(head)
	var tail := ding("hund_schwanz")
	tail.position = Vector3(0.0, 0.055, -0.27)
	n.add_child(tail)
	_solid(n, {"who": "kleinkind", "pose": "boden"})
	_sets.append({"node": n, "wann": "warm", "art": "hund"})
	_dogs.append({"n": n, "head": head, "tail": tail, "yaw": 0.0, "pitch": 0.0})


## Schaut umher, zum Spieler, wenn er kommt (dann wedelt er schneller), hechelt.
func _step_dog(s: Dictionary, delta: float, me: Vector3) -> void:
	var n: Node3D = s["n"]
	if not n.visible:
		return
	var t := float(s.get("t", 0.0)) + delta      # Spielzeit: in Videos läuft die echte Uhr anders
	s["t"] = t
	var to := n.to_local(me + Vector3(0.0, 1.4, 0.0)) - (s["head"] as Node3D).position
	var near := to.length() < 5.0
	var part := floorf(t / 4.0)
	var yaw := (StandPose._rnd(int(part), 3.0) - 0.5) * 1.6
	var pitch := (StandPose._rnd(int(part), 8.0) - 0.4) * 0.35
	if near and to.z > -0.3:
		yaw = clampf(atan2(to.x, to.z), -1.3, 1.3)
		pitch = clampf(-atan2(to.y, Vector2(to.x, to.z).length()), -0.7, 0.3)
	s["yaw"] = lerpf(s["yaw"], yaw, 1.0 - exp(-5.0 * delta))
	s["pitch"] = lerpf(s["pitch"], pitch, 1.0 - exp(-5.0 * delta))
	(s["head"] as Node3D).basis = Basis(Vector3.UP, s["yaw"]) * Basis(Vector3.RIGHT, float(s["pitch"]) + 0.012 * sin(t * 16.0)) \
		* Basis(Vector3.BACK, 0.18 * sin(t * 0.7) * (1.0 if near else 0.4))
	var lieb: bool = s.get("lieb", false)
	(s["tail"] as Node3D).rotation.y = (0.7 if lieb else (0.55 if near else 0.22)) * sin(t * (18.0 if lieb else (13.0 if near else 5.0)))


# ---------------------------------------------------------------- Ablauf

func _ready() -> void:
	if "--strand-wege" in OS.get_cmdline_user_args():
		_test_ways()


## Test --strand-wege: liegt auf einem Laufweg ein Hindernis? (Gäste stoßen selbst an nichts an, sie liefen einfach hindurch.)
func _test_ways() -> void:
	await get_tree().create_timer(6.0).timeout
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.25
	cyl.height = 0.9
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cyl
	q.collision_mask = BeachWalk.LAYER
	var own: Array[RID] = []
	for s in _all:
		own.append_array(_own_bodies(s["g"]))
	q.exclude = own
	var space := get_world_3d().direct_space_state
	for s in _all:                                # steht ein Gast der Feier in etwas drin?
		if s["d"].get("gr", "") == "feier" and not s["d"].has("auf") and (s["g"] as Node3D).visible:
			var at: Vector3 = (s["g"] as Node3D).position
			q.transform.origin = at + Vector3.UP * 0.8
			var hits := space.intersect_shape(q, 3).map(func(h: Dictionary) -> String: return _wer(h["collider"]))
			var nah := INF
			for o in _all:
				if o != s and (o["g"] as Node3D).visible:
					nah = minf(nah, (o["g"] as Node3D).position.distance_to(at))
			print("PLATZ %s bei %s: %s, nächster Gast %.2f m" % [s["d"]["who"], at.snappedf(0.01), "frei" if hits.is_empty() else "HINDERNIS " + ", ".join(hits), nah])
	for s in _all:
		if not s["d"].has("way"):
			continue
		var way: Array = (s["d"]["way"] as Array).duplicate()
		if s.has("trip"):
			way = [ToiletTrip.HUETTE[2]] + ToiletTrip.hin()      # in der Hütte misst das hier zu tief (Boden aus dem Gelände)
		else:
			way.append(way[0])
		var bad := {}
		for i in way.size() - 1:
			var a: Vector2 = way[i]
			var b: Vector2 = way[i + 1]
			for k in ceili(a.distance_to(b) / 0.2):
				var p := a.lerp(b, k * 0.2 / a.distance_to(b))
				q.transform.origin = Vector3(p.x, _ground(p.x, p.y) + 0.8, p.y)
				for hit in space.intersect_shape(q, 2):
					bad["%s %s" % [_wer(hit["collider"]), p.snappedf(0.25)]] = true
		print("LAUFWEG %s ab %s: %s" % [s["d"]["who"], way[0], "frei" if bad.is_empty() else "HINDERNIS " + ", ".join(bad.keys().slice(0, 14))])


func _wer(n: Node) -> String:
	if n is AnimatableBody3D:
		for c in walk.get_children():
			if c is BeachPeople:
				for s: Dictionary in (c as BeachPeople)._all:
					if s["fig"] == n or (s["fig"] as Node).is_ancestor_of(n) or n.is_ancestor_of(s["fig"]):
						return "Figur " + str(s["d"]["id"])
	return n.get_class()


func _process(delta: float) -> void:
	if walk == null or walk._body == null:
		return
	for _i in PER_FRAME:
		if _queue.is_empty():
			break
		_build_one(_queue.pop_front())
	var me := walk._body.position
	var cam := get_viewport().get_camera_3d()
	var left := BUDGET
	var n := _all.size()
	var t0 := Time.get_ticks_usec()
	_wege = WEGE
	_step_flow(delta)
	for s in _all:                            # erst alle bewegen, immer in derselben Reihenfolge (sonst zittert, wer nebenher geht)
		var flow: GuestFlow = s.get("flow")
		if flow != null and flow.aktiv():         # geht, kommt oder steht unter: eigener Ablauf
			flow.step(delta, me)
			continue
		if not (s["g"] as Node3D).visible:
			if s.has("trip"):
				(s["trip"] as ToiletTrip).hidden()
			continue
		var g: BeachGuest = s["g"]
		if s.has("trip") and not (FistBump.held(g) and (s["trip"] as ToiletTrip).unterwegs()):
			(s["trip"] as ToiletTrip).step(delta, me)
		elif FistBump.held(g) and g.d.get("pose", "steht") != "stuhl":
			_turn_to(g, FistBump.yaw_to_me(g), delta)
			s["zurueck"] = not s["d"].has("way")
		elif s.get("zurueck", false):              # nach dem Fistbump wieder so stehen wie vorher
			_turn_to(g, s["yaw"], delta)
			s["zurueck"] = absf(angle_difference(g.rotation.y, s["yaw"])) > 0.02
		elif s["d"].has("way"):
			g.turn = 0.0
			_go(s, delta, me)
		elif s["d"].has("folgt"):
			_follow(s, delta)
		elif s["d"].has("ball"):
			_play(s, delta)
	_ms_flow = maxf(_ms_flow, (Time.get_ticks_usec() - t0) * 0.001)
	_ms_sum += (Time.get_ticks_usec() - t0) * 0.001
	_ms_n += 1
	for k in n:
		var s: Dictionary = _all[(k + _turn) % n]
		var g: BeachGuest = s["g"]
		if not g.visible:
			continue
		var d: Dictionary = s["d"]
		s["due"] = float(s["due"]) - delta
		s["last"] = float(s["last"]) + delta
		if cam == null or float(s["due"]) > 0.0:
			continue
		var dist := cam.global_position.distance_to(g.position)
		if dist > 3.0 and not (cam.is_position_in_frustum(g.position + Vector3(0, 0.3, 0)) or cam.is_position_in_frustum(g.position + Vector3(0, 1.6, 0))):
			continue
		var moves := d.has("way") or d.has("folgt") or d.has("ball") or (s.has("flow") and (s["flow"] as GuestFlow).ist != GuestFlow.DAHEIM)
		var near := dist < (16.0 if moves else 7.0) or FistBump.held(g)      # wer läuft, wird in jedem Bild gerechnet: sonst rutschen die Füße ruckweise
		if not near:
			if left <= 0:
				continue
			left -= 1
		var slow := 1.0 if moves else 2.0
		s["due"] = 0.0 if near else (0.022 if dist < 14.0 else (0.05 if dist < 25.0 else 0.11)) * slow
		g.me = me
		if s.has("trip") and float(s["last"]) > 0.6:
			g.lange_her()
		g.pose(minf(float(s["last"]), 0.25))
		if g.has_meta("baby") and dist < 14.0:
			(g.get_meta("baby") as BeachGuest).pose(minf(float(s["last"]), 0.25))
		s["last"] = 0.0
	_turn = (_turn + BUDGET) % maxi(n, 1)
	_ms_all = maxf(_ms_all, (Time.get_ticks_usec() - t0) * 0.001)
	if walk.game._quit_after > 0.0 and _verteilt:
		_report(delta)
		if _raster_t > 0.0 and paths_ready():
			for s in _all:
				var f: GuestFlow = s.get("flow")
				if f != null and (f.ist == GuestFlow.GEHT or f.ist == GuestFlow.RAD):
					_trail[paths._cell(Vector2((s["g"] as Node3D).position.x, (s["g"] as Node3D).position.z))] = "B" if f.ist == GuestFlow.RAD else "o"
			if walk.game._elapsed >= _raster_t:
				_raster_t = -1.0
				_write_raster()
				_raster = ""
	for s in _dogs:
		_step_dog(s, delta, me)
	if _ball != null:
		if not _boy.has("flow"):
			_ball.visible = _here({"wann": "mild"})
		elif (_boy["flow"] as GuestFlow).aktiv() and not _ball_ding.get("hat", false):      # er geht: der Ball rollt noch aus
			_ball_frei(delta)


const TON := "res://assets/sounds/gaeste/"       # aus tools/sounds/build_gaeste.js: klingel, staender, fahrt, tuch, tuch_kurz, schirm, box, tasche
const TOENE := 6                     # so viele gleichzeitig

## Geräusch eines Gasts an dieser Stelle (Welt). Nur in Hörweite der Kamera; im Test Log TON.
func ton(was: String, at: Vector3, db := 0.0, pitch := 1.0) -> void:
	if walk.game._quit_after > 0.0:
		print("TON %s bei %s" % [was, at.snappedf(0.1)])
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_to(at) > 45.0:
		return
	var st := ton_stream(was)
	if st == null:
		return
	var p := _spieler[_ton_i]
	_ton_i = (_ton_i + 1) % TOENE
	p.stream = st
	p.volume_db = db + GuestFlow.LAUT
	p.pitch_scale = pitch * randf_range(0.94, 1.06)
	p.global_position = at
	p.play()


func ton_stream(was: String, schleife := false) -> AudioStream:
	var key := was + ("*" if schleife else "")
	if not _ton_cache.has(key):
		var st: AudioStream = null
		if ResourceLoader.exists(TON + was + ".ogg"):
			st = load(TON + was + ".ogg")
			if schleife and st is AudioStreamOggVorbis:
				st = st.duplicate()
				(st as AudioStreamOggVorbis).loop = true
		_ton_cache[key] = st
	return _ton_cache[key]


## Blitz an dieser Stelle (BeachWeather.bolt): wer zu sehen ist, zuckt je nach Abstand zusammen, etwas versetzt (der Donner braucht
## seine Zeit). Wer unterwegs ist, bleibt dabei nicht stehen.
func scare(at: Vector3) -> void:
	if not _reagiert:
		return
	for s in _all:
		var g: BeachGuest = s["g"]
		if not g.visible:
			continue
		var dist := Vector2(at.x - g.position.x, at.z - g.position.z).length()
		var k := 1.0 - smoothstep(BeachPeople.SCARE.x, BeachPeople.SCARE.y, dist)
		if k < 0.05:
			continue
		if g.schreck_t > 1.0 or k > g.schreck_k:      # duckt er sich noch, zählt nur ein näherer
			g.schreck_t = -randf_range(0.08, 0.25) - dist / 343.0
			g.schreck_k = lerpf(0.45, 1.0, k)
			s["due"] = 0.0


## Kommen und Gehen (GuestFlow): Wege-Raster nach dem Aufstellen bauen, Beiwerk und Räder nach ihren Besitzern, Protokoll im Test.
func _step_flow(delta: float) -> void:
	if not _queue.is_empty():
		return
	if _paths_in > 0:
		_paths_in -= 1
		return
	if not _verteilt:
		_verteilt = true
		_assign()
	if _test_an >= 0.0 and walk.game._elapsed >= _test_an:
		_test_an = -1.0
		GuestFlow.REAGIEREN = true
	if _test_aus >= 0.0 and walk.game._elapsed >= _test_aus:
		_test_aus = -1.0
		GuestFlow.REAGIEREN = false
	if GuestFlow.REAGIEREN != _reagiert:          # im F4-Panel umgelegt
		_schalte(GuestFlow.REAGIEREN)
		return
	if _reagiert and paths == null:
		var skip: Array[RID] = []                 # wer selbst läuft, ist kein Hindernis; Lager im Sand (Handtücher) bleiben eins
		for s in _all:
			if not s["d"].get("pose", "steht") in ["boden", "ruecken", "bauch", "kniet"]:
				skip.append_array(_own_bodies(s["g"]))
		for b in raeder:                              # stehen nicht immer da
			skip.append(b.koerper())
		if walk.people:
			skip.append_array(_own_bodies(walk.people))
		paths = GuestPaths.new(walk, skip)
		paths.tueren = [[AvaService.VOR, AvaService.TUER]]        # Tür des Shops
	if _reagiert and not paths.ready:
		paths.build(900)
		if paths.ready:
			_paths_done()
	if Engine.get_process_frames() % 4 != 0:      # Beiwerk und Räder: nicht in jedem Bild
		return
	for s in _sets:                               # Sandburg, Hund, SUP-Paddler: wechseln nur, wenn niemand hinsieht (ohne REAGIEREN sofort)
		if s.has("traeger"):
			continue
		var n: Node3D = s["node"]
		var on := _here(s)
		var nah := not _reagiert
		if s.has("wer"):                          # bleibt, bis sein Besitzer fort ist; ist wieder da, bevor der an seinem Platz ankommt
			var w: GuestFlow = s["wer"]
			on = w.ist != GuestFlow.FORT
			nah = nah or (on and w.heim().distance_to(w._g.position) < 5.0)
		if n.visible != on and (nah or not sieht(n.global_position)):
			_sichtbar(n, on)
	for s in _all:                                # der Boarder auf der Runde zur Toilette (ohne eigenen Ablauf)
		if s.has("trip") and (s["g"] as Node3D).visible != _here(s["d"]) and (not _reagiert or not sieht((s["g"] as Node3D).position)):
			_show(s["g"], s["d"])
	var bikes := raeder_da(walk.game.weather)
	if raeder.is_empty():                         # ohne bewegliche Räder (Datei fehlt): das feste Netz nach dem Wetter
		if int(bikes) != _bikes:
			_bikes = int(bikes)
			BeachProps.show_bikes(walk.game.beach, bikes)
		return
	var mat := _bike_mat()
	var ruhen := true
	for b in raeder:
		if b.wer == null and b.da != bikes:           # ohne Besitzer (den gibt es auf dieser Grafikstufe nicht): wechselt einfach
			b.zeige(bikes)
		if mat != null and (b._teil["rahmen"] as MeshInstance3D).material_override != mat:
			b.material(mat)
		ruhen = ruhen and b.da and b.phase == GuestBike.PARKT and not b.fort
	if ruhen and not raeder_fest:                 # alle stehen wieder: sie sehen im festen Netz genau gleich aus
		raeder_fest = true
		BeachProps.show_bikes(walk.game.beach, true)
		for col in get_tree().get_nodes_in_group(BeachProps.BIKES):       # anstoßen tut man an den beweglichen
			(col as CollisionShape3D).set_deferred("disabled", true)
		for b in raeder:
			b.n.visible = false
	elif not ruhen and raeder_fest:
		raeder_los()


## Ein Rad bewegt sich gleich oder fehlt: wieder die beweglichen Räder zeigen.
func raeder_los() -> void:
	if not raeder_fest:
		return
	raeder_fest = false
	BeachProps.show_bikes(walk.game.beach, false)
	for b in raeder:
		b.n.visible = b.da


## Material der E-Bikes: das des festen Netzes (mit Relief, wenn es an ist).
func _bike_mat() -> Material:
	var all := (walk.game.beach as Node).get_node_or_null(BeachProps.BIKES)
	if all != null:
		for c in all.get_children():
			if c is MeshInstance3D and not c.has_meta(BeachProps.FAR):
				return (c as MeshInstance3D).material_override
	return null


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		GuestBike.leeren()


## Beiwerk gehört dem nächsten Gast mit demselben Wetter-Bedarf: es ist da, solange der an seinem Platz ist.
func _assign() -> void:
	for s in _sets:
		var n: Node3D = s["node"]
		if n is SupPaddler:
			continue
		var near: Array = []                      # [Abstand, Ablauf], der nächste zuerst
		for g in _all:
			if not g.has("flow") or g["d"].has("way") or g["d"].get("wann", "mild") != s["wann"]:
				continue
			var e := Vector2((g["g"] as Node3D).position.x - n.global_position.x, (g["g"] as Node3D).position.z - n.global_position.z).length()
			if e < 7.0:
				near.append([e, g["flow"], g["d"].get("lager", "")])
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		if near.is_empty():
			continue
		var lager: String = near[0][2]                # nur die Leute aus dem eigenen Lager; ohne Lager (Tische, Stühle): wer dicht dabei sitzt
		near = near.filter(func(e: Array) -> bool: return e[2] == lager and (lager != "" or e[0] < 3.0))
		if near.is_empty():
			continue
		var art: String = s.get("art", "")
		var wer: GuestFlow = null
		if GuestFlow.PRIO.has(art):               # wird getragen: der Nächste, der dafür einen Platz frei hat
			for runde in 2:
				for e: Array in near:
					if wer == null and (e[1] as GuestFlow).frei_fuer(art, runde):
						wer = e[1]
			if wer == null:                           # alle Hände voll: ein Erwachsener steckt es einfach ein
				for e: Array in near:
					if wer == null and not (e[1] as GuestFlow).ist_kind():
						wer = e[1]
						art = "klein"
		if wer == null:                               # Hund, Sandburg: da, solange der Besitzer an seinem Platz ist
			s["wer"] = near[0][1]
			continue
		if art == "eimer" and not wer.ist_kind():
			art = "klein"
		_sichtbar(n, true)                            # bisher nach dem Wetter ein- oder ausgeblendet: ab jetzt kommt und geht es mit seinem Träger
		var ding := {"art": art, "node": n, "eltern": self, "heim": n.transform}
		ding.merge(s.get("mehr", {}), true)
		wer.nimmt_ding(ding)
		s["traeger"] = wer
		if walk.game._quit_after > 0.0:
			print("DING %s (%s) trägt %s" % [s.get("art", ""), art, wer._g.d["who"]])


func _paths_done() -> void:
	if walk.game._quit_after > 0.0:
		print("GÄSTE Wege-Raster fertig in %.1f ms" % paths.ms)
	for p in DAECHER:
		if not paths.frei(p) or not paths.roofed(p):
			push_warning("Unterstand %s: %s" % [p, "kein Dach" if paths.frei(p) else "nicht frei"])
	if _raster != "" and _raster_t < 0.0:
		_write_raster()


func _write_raster() -> void:
	if true:
		var marks := _trail.duplicate()
		for s in _all:
			marks[paths._cell(Vector2((s["g"] as Node3D).position.x, (s["g"] as Node3D).position.z))] = "G"
		for p in DAECHER:
			marks[paths._cell(p)] = "D"
		marks[paths._cell(GuestFlow.AUSGANG)] = "A"
		marks[paths._cell(GuestFlow.SICHT)] = "S"
		var f := FileAccess.open(_raster, FileAccess.WRITE)
		f.store_string(paths.dump(marks))
		print("RASTER geschrieben: ", _raster)


## Test: jede Sekunde, wer gerade was tut; ist alles zur Ruhe gekommen, wie genau jeder wieder an seinem Platz ist.
func _report(delta: float) -> void:
	_report_t -= delta
	if _report_t > 0.0:
		return
	_report_t = 1.0
	var count := {}
	var off := 0.0
	var wer := ""
	var busy := false
	for s in _all:
		if not s.has("flow"):
			continue
		var f: GuestFlow = s["flow"]
		count[GuestFlow.NAMEN[f.ist]] = int(count.get(GuestFlow.NAMEN[f.ist], 0)) + 1
		busy = busy or f.ist in [GuestFlow.AUF, GuestFlow.NIEDER, GuestFlow.GEHT, GuestFlow.HOCKT, GuestFlow.RAD] or (f.ist == GuestFlow.DAHEIM) != (f.soll == "platz")
		if f.daneben() > off:
			off = f.daneben()
			wer = str(s["d"]["who"])
		if f.dinge_daneben() > off:
			off = f.dinge_daneben()
			wer = "Ding von " + str(s["d"]["who"])
	var text := str(count) + ("" if busy else " RUHIG, größte Abweichung vom Platz %.3f m %s" % [off, wer])
	if text != _report_last:
		_report_last = text
		print("GÄSTE t=%.1f %s | bewegen im Mittel %.2f ms, höchstens %.2f ms, mit Haltungen höchstens %.2f ms" % [walk.game._elapsed, text, _ms_sum / maxi(_ms_n, 1), _ms_flow, _ms_all])
		_ms_flow = 0.0
		_ms_all = 0.0
		_ms_sum = 0.0
		_ms_n = 0


## Bleibt stehen und dreht sich mit kleinen Schritten zu yaw.
func _turn_to(g: BeachGuest, yaw: float, delta: float) -> void:
	g.speed = move_toward(g.speed, 0.0, delta * 4.0)
	var by := clampf(angle_difference(g.rotation.y, yaw) * (1.0 - exp(-6.0 * delta)), -3.0 * delta, 3.0 * delta)
	g.rotation.y += by
	g.turn = clampf(absf(by) / maxf(delta, 0.001) - 0.25, 0.0, 1.0) * 0.4
	g.add_way(absf(by) * 0.25)


## Weg im Kreis; steht der Spieler davor, warten sie kurz bzw. gehen außen herum.
func _go(s: Dictionary, delta: float, me: Vector3) -> void:
	var g: BeachGuest = s["g"]
	var d: Dictionary = s["d"]
	var way: Array = d["way"]
	var here := Vector2(g.position.x, g.position.z)
	var goal: Vector2 = way[s["next"]]
	var to := goal - here
	var want: float = d["speed"]
	s["wait"] = float(s["wait"]) - delta
	if float(s["wait"]) > 0.0:
		want = 0.0
		var look: Vector2 = s.get("schau", Vector2.INF)
		if look != Vector2.INF:
			_turn_to(g, atan2(look.x - here.x, look.y - here.y), delta)
			return
	elif to.length() < 0.6:
		var i := int(s["next"])
		if d.has("halt"):                                  # feste Halte: Punkt -> Dauer; "tut": Punkt -> [Tätigkeit, Ding], "blick": Punkt -> wohin er dort schaut
			if d["halt"].has(i):
				s["wait"] = randf_range(d["halt"][i].x, d["halt"][i].y)
				s["schau"] = d.get("blick", {}).get(i, Vector2.INF)
			if d.get("tut", {}).has(i):
				g._switch(d["tut"][i][0], d["tut"][i][1])
		elif i % int(d["every"]) == 0:
			s["wait"] = randf_range(d["pause"].x, d["pause"].y)
		s["next"] = (int(s["next"]) + 1) % way.size()
		return
	var you := Vector2(me.x, me.z)
	var gap := you - here
	var ahead := Vector2(sin(g.rotation.y), cos(g.rotation.y))
	var ava: Node3D = AvaService.ava if is_instance_valid(AvaService.ava) else null
	if want > 0.0 and d.get("wagen", false):               # mit dem Kinderwagen: Ava mit dem Essen vorbeilassen
		if ava:
			var ag := Vector2(ava.position.x, ava.position.z) - here
			if ag.length() < 2.3 and ag.normalized().dot(ahead) > 0.35:
				want = 0.0
	elif want > 0.0:                                       # an anderen Laufenden, Kinderwagen und Ava vorbei
		var nah: Array[Vector2] = []
		if ava:
			nah.append(Vector2(ava.position.x, ava.position.z) - here)
		for o in _all:
			var og: BeachGuest = o["g"]
			if og == g or not og.visible or not (o["d"].has("way") or o["d"].has("folgt")):
				continue
			nah.append(Vector2(og.position.x, og.position.z) - here)
			if o["d"].get("wagen", false):
				var w := og.position + og.basis.z * 0.95
				nah.append(Vector2(w.x, w.z) - here)
		nah = nah.filter(func(p: Vector2) -> bool: return p.length() < 2.8)
		var dir := to.normalized()
		var weit := minf(2.0, to.length())
		if not nah.is_empty() and AvaService._frei(nah, dir, weit) < AvaService.PLATZ:
			to = AvaService.freie_richtung(nah, dir, weit, s.get("vorbei", 1.0))
			s["vorbei"] = signf(dir.cross(to))
	var room := 2.1 if d.get("wagen", false) else 1.2
	if want > 0.0 and gap.length() < room + 1.2 and gap.normalized().dot(ahead) > 0.2:
		var side := signf(gap.cross(ahead))
		if side == 0.0:
			side = 1.0
		if gap.length() < room:
			want = 0.0                             # erst einmal stehen bleiben
			to = to.normalized().rotated(side * 0.9) if not d.get("wagen", false) else to
			if not d.get("wagen", false):
				want = 0.5
		else:
			to = to.normalized().rotated(side * 0.6)
	g.speed = move_toward(g.speed, want, delta * 2.5)
	if g.speed > 0.02:
		g.rotation.y = lerp_angle(g.rotation.y, atan2(to.x, to.y), 1.0 - exp(-(2.0 if d.get("wagen", false) else 4.0) * delta))
		var p := here + Vector2(sin(g.rotation.y), cos(g.rotation.y)) * g.speed * delta
		if p.distance_to(you) < 0.45:
			return
		g.position = Vector3(p.x, lerpf(g.position.y, _ground(p.x, p.y), 1.0 - exp(-12.0 * delta)), p.y)
		g.add_way(g.speed * delta)


## Geht neben jemandem her: weiche Feder auf den Platz neben der Anführerin, Blick in ihre Richtung bzw. dorthin, wohin er wirklich geht.
func _follow(s: Dictionary, delta: float) -> void:
	var g: BeachGuest = s["g"]
	var d: Dictionary = s["d"]
	var lead: BeachGuest = (d["folgt"] as Dictionary).get("_g")
	if lead == null:
		return
	var rel := lead.transform.affine_inverse() * g.position
	var side: float = s.get("seite", 1.0)        # dreht sie um, geht er eben auf ihrer anderen Seite weiter statt um den Wagen herum
	if rel.x * side < -0.3:
		side = -side
	s["seite"] = side
	var goal3 := lead.position + lead.basis * Vector3(float(d["neben"]) * side, 0.0, 0.25)
	var goal := Vector2(goal3.x, goal3.z)
	var ahead := Vector2(sin(lead.rotation.y), cos(lead.rotation.y))
	var here := Vector2(g.position.x, g.position.z)
	var v: Vector2 = s.get("vel", Vector2.ZERO)
	var gap := goal - here
	var idle: bool = s.get("steht", false)       # steht sie, bleibt er auch stehen und zupft nicht nach
	idle = gap.length() < (0.45 if idle else 0.12) and lead.speed < 0.05
	s["steht"] = idle
	var want := Vector2.ZERO if idle else (ahead * lead.speed + gap * 1.3).limit_length(1.7)
	if rel.z > -0.4 and rel.z < 1.8 and rel.x * side < 0.65:          # Platz für den schwenkenden Wagen
		var out := lead.basis.x * side * (0.65 - rel.x * side) * 3.0
		want += Vector2(out.x, out.z)
	v = v.lerp(want, 1.0 - exp(-3.0 * delta))
	if idle:
		v = v.move_toward(Vector2.ZERO, delta * 0.4)
	s["vel"] = v
	g.speed = v.length()
	if g.speed > 0.02:
		var face := ahead.lerp(v.normalized(), smoothstep(0.35, 0.8, g.speed)) if v.dot(ahead) > 0.0 or g.speed > 0.4 else ahead
		g.rotation.y = lerp_angle(g.rotation.y, atan2(face.x, face.y), 1.0 - exp(-3.0 * delta))
		var p := here + v * delta
		g.position = Vector3(p.x, lerpf(g.position.y, _ground(p.x, p.y), 1.0 - exp(-12.0 * delta)), p.y)
		g.add_way(g.speed * delta)


# ---------------------------------------------------------------- Ballspiel am Hang

const BALL_R := 0.12
const BALL_ROLL := 7.0               # m/s² je Steigung: Hangabtrieb eines rollenden Balls (g · 5/7)
const BALL_BRAKE := 0.45             # m/s² Rollwiderstand auf Sand
const REACH := 0.50                  # so weit vor dem Jungen trifft der Fuß den Ball
const SWING := 0.24                  # s vom Ausholen bis zum Treffer

## Gefälle des Bodens (zeigt bergab), über 1 m gemittelt.
func _downhill(p: Vector2) -> Vector2:
	return Vector2(_ground(p.x - 0.5, p.y) - _ground(p.x + 0.5, p.y), _ground(p.x, p.y - 0.5) - _ground(p.x, p.y + 0.5))


func _own_bodies(n: Node) -> Array[RID]:
	if _rids.has(n):
		return _rids[n]
	var out: Array[RID] = []
	for b in n.find_children("*", "CollisionObject3D", true, false):
		out.append((b as CollisionObject3D).get_rid())
	if n is BeachGuest:                              # Figuren: einmal suchen
		_rids[n] = out
	return out


const FIELD := 9.5                   # m: so weit um seinen Platz läuft er dem Ball nach
const FIELD_CELL := 0.4

## Spielfeld: Raster der freien Stellen rund um den Platz des Jungen (einmal, wenige ms). Laufende zählen nicht als Hindernis.
func _build_field(at: Vector2, own: Array[RID]) -> void:
	var n := int(FIELD * 2.0 / FIELD_CELL) + 1
	_field = AStarGrid2D.new()
	_field.region = Rect2i(0, 0, n, n)
	_field.cell_size = Vector2.ONE * FIELD_CELL
	_field.offset = at - Vector2.ONE * FIELD
	_field.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_field.update()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.32
	cyl.height = 0.9
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cyl
	q.collision_mask = BeachWalk.LAYER
	q.exclude = own
	if AvaService.ava is CollisionObject3D and is_instance_valid(AvaService.ava):
		q.exclude += [(AvaService.ava as CollisionObject3D).get_rid()]
	for o in _all:
		if o["d"].has("way") or o["d"].has("folgt"):
			q.exclude += _own_bodies(o["g"])
	var space := get_world_3d().direct_space_state
	for ix in n:
		for iz in n:
			var p := _field.offset + Vector2(ix, iz) * FIELD_CELL
			var y := _ground(p.x, p.y)
			q.transform.origin = Vector3(p.x, y + 0.73, p.y)
			if y < 0.35 or not space.intersect_shape(q, 1).is_empty():
				_field.set_point_solid(Vector2i(ix, iz))


func _cell(p: Vector2) -> Vector2i:
	return Vector2i(((p - _field.offset) / FIELD_CELL).round())


func _is_free(p: Vector2) -> bool:
	var c := _cell(p)
	return _field.is_in_boundsv(c) and not _field.is_point_solid(c)


## Ist der gerade Weg frei?
func _clear(a: Vector2, b: Vector2) -> bool:
	var n := ceili(a.distance_to(b) / 0.2)
	for i in range(1, n + 1):
		if not _is_free(a.lerp(b, float(i) / n)):
			return false
	return true


## Nächster Punkt auf dem Weg von a nach b, außen herum um alles Feste; INF = kein Weg.
func _next_point(a: Vector2, b: Vector2) -> Vector2:
	if _clear(a, b):
		return b
	var from := _cell(a)
	if not _field.is_in_boundsv(from) or _field.is_point_solid(from):      # steht dicht an etwas: von der nächsten freien Stelle aus
		var best := INF
		for ix in range(-2, 3):
			for iz in range(-2, 3):
				var c := _cell(a) + Vector2i(ix, iz)
				if _field.is_in_boundsv(c) and not _field.is_point_solid(c) and _field.get_point_position(c).distance_to(a) < best:
					best = _field.get_point_position(c).distance_to(a)
					from = c
		return _field.get_point_position(from) if best < INF else Vector2.INF
	if not _is_free(b):
		return Vector2.INF
	var path := _field.get_point_path(from, _cell(b))
	if path.size() < 2:
		return Vector2.INF
	var next := path[1]
	for i in range(2, path.size()):                  # so weit voraus, wie es geradeaus geht: keine Treppchen
		if not _clear(a, path[i]):
			break
		next = path[i]
	return next


## Schiebt eine Form (Radius r, Mitte mid) waagrecht aus allem Festen heraus. Antwort: Verschiebung (x, z).
func _push_out(shape: Shape3D, r: float, mid: Vector3, own: Array[RID]) -> Vector2:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = BeachWalk.LAYER
	q.exclude = own
	var out := Vector2.ZERO
	for _i in 3:
		q.transform.origin = mid + Vector3(out.x, 0.0, out.y)
		var hit := get_world_3d().direct_space_state.get_rest_info(q)
		if hit.is_empty():
			break
		var away := q.transform.origin - (hit["point"] as Vector3)
		var flat := Vector2(away.x, away.z)
		if flat.length() < 0.01:
			var nrm: Vector3 = hit["normal"]
			flat = Vector2(nrm.x, nrm.z)
			if flat.length() < 0.2:
				break
			flat = flat.normalized() * 0.01
		out += flat.normalized() * maxf(r - flat.length() + 0.005, 0.005)
	return out


## Bewegt den Ball in kleinen Schritten; an allem Festen prallt er ab.
func _move_ball(delta: float, own: Array[RID]) -> void:
	var far := _ball_v.length() * delta
	var n := maxi(ceili(far / 0.08), 1)
	for _i in n:
		if _ball_v.length() < 0.001:
			return
		_ball_p += _ball_v * delta / n
		var y := maxf(_ball_y, _ground(_ball_p.x, _ball_p.y))
		var out := _push_out(_ball_shape, BALL_R, Vector3(_ball_p.x, y + BALL_R + 0.08, _ball_p.y), own)
		if out != Vector2.ZERO:
			_ball_p += out
			var nrm := out.normalized()
			if _ball_v.dot(nrm) < 0.0:
				_ball_v = _ball_v.bounce(nrm) * 0.45


## Von wo aus schießt er? Normal den Hang hoch (up). Liegt der Ball abseits oder ist dort kein Platz, so, dass er zurück zum Platz rollt.
func _kick_dir(p: Vector2, at: Vector2, up: Vector2, here: Vector2) -> Vector2:
	var off := p - at
	var home := at + up * 1.5 - p
	var want := up if absf(off.cross(up)) < 1.8 and off.dot(up) < 5.5 and off.dot(up) > -2.0 else home.normalized()
	for a: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5, 2.1, -2.1, PI]:
		var k := want.rotated(a)
		var spot := p - k * REACH
		if _is_free(spot) and _next_point(here, spot) != Vector2.INF:
			return k
	return Vector2.ZERO


func _in_view(p: Vector2) -> bool:
	var cam := get_viewport().get_camera_3d()
	var at := Vector3(p.x, _ground(p.x, p.y) + 0.3, p.y)
	return cam != null and cam.global_position.distance_to(at) < 45.0 and cam.is_position_in_frustum(at)


## Nur Test: stößt den Ball an und meldet jede Sekunde, wo Ball und Junge sind und ob sie in etwas Festem stecken.
func _test_play(s: Dictionary, delta: float) -> void:
	if test_ball.is_empty():
		return
	var g: BeachGuest = s["g"]
	var own: Array[RID] = _own_bodies(g)
	var pts := [Vector3(_ball_p.x, _ball_y + BALL_R + 0.1, _ball_p.y), g.position + Vector3(0.0, 0.8, 0.0)]
	var was: Array = s.get("test", pts)
	s["test"] = pts
	for i in 2:
		if (pts[i] as Vector3).distance_to(was[i]) < 1.0:
			var ray := PhysicsRayQueryParameters3D.create(was[i], pts[i], BeachWalk.LAYER, own)
			var hit := get_world_3d().direct_space_state.intersect_ray(ray)
			if not hit.is_empty() and (hit["normal"] as Vector3).y < 0.7:
				print("BALL WAND %s bei %s" % ["Ball" if i == 0 else "Junge", hit["position"]])
	var old := _test_t
	_test_t += delta
	if floorf(_test_t / 12.0) > floorf(old / 12.0) and _test_n < test_ball.size():
		_ball_v = test_ball[_test_n]
		s["mode"] = "warten"
		_test_n += 1
		print("BALL Stoß %s" % _ball_v)
	if floorf(_test_t * 2.0) == floorf(old * 2.0):
		return
	var q := PhysicsShapeQueryParameters3D.new()
	q.collision_mask = BeachWalk.LAYER
	q.exclude = own
	var ball := SphereShape3D.new()
	ball.radius = BALL_R * 0.6
	q.shape = ball
	q.transform.origin = Vector3(_ball_p.x, _ball_y + BALL_R + 0.1, _ball_p.y)
	var a := not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.15
	cyl.height = 0.8
	q.shape = cyl
	q.transform.origin = g.position + Vector3(0.0, 0.8, 0.0)
	var c := not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()
	print("BALL t=%.1f ball %.2f,%.2f junge %.2f,%.2f %s%s%s" % [_test_t, _ball_p.x, _ball_p.y, g.position.x, g.position.z, s["mode"], " BALL-DRIN" if a else "", " JUNGE-DRIN" if c else ""])


func _roll(p: Vector2, v: Vector2, delta: float) -> Vector2:
	var pull := _downhill(p) * BALL_ROLL
	if v.length() < 0.05 and pull.length() < BALL_BRAKE:
		return Vector2.ZERO
	v += pull * delta
	return v.move_toward(Vector2.ZERO, (BALL_BRAKE + 0.05 * v.length_squared()) * delta)


## Der Junge steht unten am Hang, schießt den Ball hoch, wartet, bis er wieder herunterrollt, geht ihm die paar Schritte entgegen
## und schießt erneut: mal direkt, mal stoppt er ihn erst mit der Sohle. Der Ball folgt nur Hang, Rollwiderstand und Tritten und
## prallt an allem Festen ab. Rollt er weg, holt der Junge ihn außen herum um Gebäude und Möbel und kickt ihn zurück; kommt er nicht
## hin (See, unter der Hütte, weiter als FIELD), geht er zurück, und der Ball liegt wieder bei ihm, sobald man nicht hinsieht.
func _play(s: Dictionary, delta: float) -> void:
	var g: BeachGuest = s["g"]
	var d: Dictionary = s["d"]
	var up := ((d["face"] as Vector2) - (d["at"] as Vector2)).normalized()
	var here := Vector2(g.position.x, g.position.z)
	var home: Vector2 = d["at"]
	if not s.has("own"):
		s["own"] = _own_bodies(g)
	var own: Array[RID] = s["own"]
	if _field == null:
		if not _queue.is_empty():             # erst wenn alle anderen sitzen und stehen
			return
		_ball_shape.radius = BALL_R
		_boy_shape.radius = 0.24
		_boy_shape.height = 0.9
		_build_field(home, own)
	if _ball == null:
		_make_ball(s)
	_test_play(s, delta)
	var hop: float = s.get("hop", 0.0)
	var mode: String = s["mode"]
	s["wait"] = float(s["wait"]) - delta
	var gap := _ball_p - here
	var kd: Vector2 = s.get("kd", up)      # Schussrichtung
	g.kick += delta
	match mode:
		"halt":                               # Ball liegt vor ihm, Fuß darauf; dann ausholen
			_ball_v = _ball_v.move_toward(Vector2.ZERO, delta * 14.0)
			g.foot = move_toward(g.foot, 1.0 if float(s["wait"]) > 0.35 else 0.0, delta * 6.0)
			if float(s["wait"]) <= 0.0:
				mode = "schuss"
				g.kick = -SWING
		"schuss":
			g.foot = move_toward(g.foot, 0.0, delta * 8.0)
			if g.kick >= 0.0:
				if gap.length() < REACH + 0.3:
					if kd.dot(up) > 0.8:
						var aim := home + up * 5.0 - _ball_p       # immer wieder den Hang hoch, nie genau gleich
						if aim.dot(up) < 1.0:
							aim = up
						_ball_v = aim.normalized().rotated(randf_range(-0.13, 0.13)) * randf_range(3.1, 4.0)
						hop = randf_range(0.3, 1.3)
					else:                          # zurück zum Platz
						_ball_v = kd * clampf(sqrt(1.4 * _ball_p.distance_to(home + up * 1.5)) + 0.4, 1.2, 3.6)
						hop = 0.3
				mode = "warten"
				s["stopp"] = randf() < 0.45
				s["wait"] = 0.5                # ausschwingen lassen
	if mode == "warten":
		# wo kommt der Ball an? Flugbahn voraus rechnen, bis er auf der Höhe des Jungen ist oder liegen bleibt
		s["denk"] = float(s.get("denk", 0.0)) - delta
		if float(s["denk"]) <= 0.0:
			s["denk"] = 0.15
			var p := _ball_p
			var v := _ball_v
			var eta := 0.0
			while eta < 7.0:
				v = _roll(p, v, 0.08)
				p += v * 0.08
				eta += 0.08
				if not _is_free(p):               # dort prallt er ab: bis davor laufen, dann neu schauen
					p -= v * 0.16
					break
				if v == Vector2.ZERO or v.dot(up) < 0.0 and (p - (d["at"] as Vector2)).dot(up) < REACH:
					break
			var k := _kick_dir(p, home, up, here)
			if k != Vector2.ZERO:
				kd = k
				s["ziel"] = p - kd * REACH
				s["fort"] = 0.0
			else:                                  # nicht zu holen: zurück zum Platz
				s["ziel"] = home
				s["fort"] = float(s.get("fort", 0.0)) + 0.15
				if float(s["fort"]) > 3.0 and here.distance_to(home) < 1.0 and (float(s["fort"]) > 40.0 or not _in_view(_ball_p) and not _in_view(home)):
					_ball_p = here + up * REACH
					_ball_v = Vector2.ZERO
					_ball_y = _ground(_ball_p.x, _ball_p.y)
					s["fort"] = 0.0
					s["ziel"] = here
					kd = up
					gap = _ball_p - here
			s["kd"] = kd
		var eta_hit := (gap.length() - REACH) / maxf(_ball_v.length(), 0.05)
		if gap.length() < 1.6 and gap.dot(kd) > 0.0 and absf(gap.cross(kd)) < 0.22 and _ball_v.dot(kd) <= 0.02:
			if (_ball_v.length() < 0.15 and gap.length() < REACH + 0.12) or (bool(s["stopp"]) and eta_hit < 0.02):
				mode = "halt"
				s["wait"] = randf_range(0.9, 2.2)
			elif not bool(s["stopp"]) and _ball_v.length() > 0.3 and eta_hit < SWING:
				mode = "schuss"
				g.kick = -SWING
			elif bool(s["stopp"]) and eta_hit < 0.25:
				g.foot = move_toward(g.foot, 1.0, delta * 5.0)
	s["mode"] = mode
	# laufen: hinter den Ball (nicht durch ihn hindurch), Blick zum Ball
	var to := Vector2.ZERO
	if mode == "warten" and float(s["wait"]) <= 0.0:
		var goal: Vector2 = s.get("ziel", here)
		var near := Geometry2D.get_closest_point_to_segment(_ball_p, here, goal)
		if near.distance_to(_ball_p) < 0.3 and near.distance_to(goal) > 0.05 and _ball_v.length() < 0.6:
			var side := (goal - here).normalized().orthogonal()
			if side.dot(here - _ball_p) < 0.0:
				side = -side
			for by: Vector2 in [_ball_p + side * 0.6, _ball_p - side * 0.6]:
				if _is_free(by):
					goal = by
					break
		var next := _next_point(here, goal)
		to = next - here if next != Vector2.INF else Vector2.ZERO
	var go := (to * 2.2).limit_length(2.6 if to.length() > 1.2 else 1.3) if to.length() > (0.05 if g.speed > 0.05 else 0.14) else Vector2.ZERO
	var v_me: Vector2 = (s.get("vel", Vector2.ZERO) as Vector2).lerp(go, 1.0 - exp(-7.0 * delta))
	if go == Vector2.ZERO and v_me.length() < 0.06:
		v_me = Vector2.ZERO
	s["vel"] = v_me
	g.speed = v_me.length()
	var face := gap.normalized() if gap.length() > 0.2 else kd
	if mode != "warten":
		face = kd.lerp(face, 0.5)
	if g.speed > 0.7:
		face = v_me.normalized() if v_me.normalized().dot(face) > -0.3 else face
	g.rotation.y = lerp_angle(g.rotation.y, atan2(face.x, face.y), 1.0 - exp(-6.0 * delta))
	if g.speed > 0.0:
		var p := here + v_me * delta
		p += _push_out(_boy_shape, _boy_shape.radius, Vector3(p.x, _ground(p.x, p.y) + 0.73, p.y), own)
		if p.distance_to(Vector2(walk._body.position.x, walk._body.position.z)) > 0.5:
			g.position = Vector3(p.x, lerpf(g.position.y, _ground(p.x, p.y), 1.0 - exp(-12.0 * delta)), p.y)
			g.add_way(g.speed * delta * (1.0 if v_me.dot(face) > -0.1 else -1.0))
	g.watch = Vector3(_ball_p.x, _ball_y + BALL_R, _ball_p.y)
	# der Spieler kann ihn anstoßen
	var you := walk._body.position
	var off := _ball_p - Vector2(you.x, you.z)
	if off.length() < 0.38 and absf(you.y - _ball_y) < 0.5:
		var push := Vector2(walk._body.velocity.x, walk._body.velocity.z)
		_ball_v = off.normalized() * maxf(push.length() + 0.9, 0.9) if push.length() > 0.3 else _ball_v.bounce(off.normalized()) * 0.4 if _ball_v.dot(off) < 0.0 else _ball_v
	if mode != "halt":
		_ball_v = _roll(_ball_p, _ball_v, delta)
		if _ground(_ball_p.x, _ball_p.y) < 0.35 and _ball_v.dot(up) < 0.0:      # nicht in den See
			_ball_v = _ball_v.move_toward(Vector2.ZERO, delta * 8.0)
	_move_ball(delta, own)
	# Höhe: rollt auf dem Boden, nach dem Schuss ein kleiner Hüpfer
	var floor_y := _ground(_ball_p.x, _ball_p.y)
	_ball_y += hop * delta
	hop -= 9.8 * delta
	if _ball_y <= floor_y or _ball_y > floor_y + 1.0:
		_ball_y = floor_y
		hop = -hop * 0.35 if hop < -0.8 else 0.0
	elif hop <= 0.0 and _ball_y < floor_y + 0.02:
		_ball_y = floor_y
	s["hop"] = hop
	_ball_zeigen(delta)


## Ball an seine Stelle, er dreht sich mit dem Rollen.
func _ball_zeigen(delta: float) -> void:
	var axis := Vector3(_ball_v.y, 0.0, -_ball_v.x)
	var turn := _ball.basis.orthonormalized()
	if axis.length() > 0.02:
		turn = (Basis(axis.normalized(), axis.length() * delta / BALL_R) * turn).orthonormalized()
	_ball.basis = turn.scaled(Vector3.ONE * BALL_R / 0.15)
	_ball.position = Vector3(_ball_p.x, _ball_y + BALL_R, _ball_p.y) - _ball.basis * Vector3(0.0, 0.15, 0.0)


## Der Ball des Jungen: liegt vor ihm; als Ding nimmt er ihn mit, wenn er geht (GuestFlow, art "ball").
func _make_ball(s: Dictionary) -> void:
	var d: Dictionary = s["d"]
	var up := ((d["face"] as Vector2) - (d["at"] as Vector2)).normalized()
	_ball_shape.radius = BALL_R
	_ball = ding("ball", ROT)
	_ball.scale = Vector3.ONE * BALL_R / 0.15
	add_child(_ball)
	_ball_p = (d["at"] as Vector2) + up * REACH
	_ball_v = Vector2.ZERO
	_ball_y = _ground(_ball_p.x, _ball_p.y)
	_ball_zeigen(0.0)
	s["mode"] = "halt"
	s["wait"] = 1.0
	if s.has("flow"):
		_ball_ding = {"art": "ball", "node": _ball, "eltern": self, "heim": _ball.transform, "ruhe": _ball.transform, "gross": BALL_R / 0.15}
		(s["flow"] as GuestFlow).nimmt_ding(_ball_ding)


## Rollt er noch? (dann wartet der Junge, bevor er ihn aufhebt)
func ball_rollt() -> bool:
	return _ball_v.length() > 0.08


## Der Junge hat ihn wieder hingelegt: von dort geht das Spiel weiter.
func ball_liegt() -> void:
	var c := _ball.position + _ball.basis * Vector3(0.0, 0.15, 0.0)
	_ball_p = Vector2(c.x, c.z)
	_ball_v = Vector2.ZERO
	_ball_y = _ground(c.x, c.z)
	_boy["mode"] = "halt"
	_boy["wait"] = 1.5
	_boy["vel"] = Vector2.ZERO
	_boy["hop"] = 0.0


## Der Junge spielt nicht mehr, der Ball rollt aus.
func _ball_frei(delta: float) -> void:
	if _ball_v == Vector2.ZERO and absf(_ball_y - _ground(_ball_p.x, _ball_p.y)) < 0.01:
		return
	_ball_v = _roll(_ball_p, _ball_v, delta).move_toward(Vector2.ZERO, delta * 2.5)
	_move_ball(delta, _own_bodies(_boy["g"]))
	_ball_y = move_toward(_ball_y, _ground(_ball_p.x, _ball_p.y), delta * 3.0)
	_ball_zeigen(delta)


# ---------------------------------------------------------------- Lager und Räder (GuestFlow)

const WEGE := 3                      # Wege je Bild: bei einem Wetterwechsel wollen alle zugleich einen (je bis 2 ms)

## Darf in diesem Bild noch ein Weg gesucht werden? Sonst im nächsten Bild wieder fragen.
func weg_frei() -> bool:
	_wege -= 1
	return _wege >= 0


## Sind alle aus seinem Lager, die auch gehen, fertig zum Aufbruch?
func alle_bereit(f: GuestFlow) -> bool:
	for o: GuestFlow in _lager.get(f.gruppe, []):
		if o != f and o.soll == "weg" and o.ist != GuestFlow.FORT and not o.bereit:
			return false
	return true


## Tempo, damit das Lager zusammenbleibt: wer den anderen davonläuft, wird langsamer (Faktor).
func tempo_im_lager(f: GuestFlow) -> float:
	var raus := f.soll != "platz"
	var ich := f._pos().distance_to(GuestFlow.AUSGANG)
	var vorn := 0.0                               # so weit ist er dem Letzten voraus
	for o: GuestFlow in _lager.get(f.gruppe, []):
		if o == f or o.ist != GuestFlow.GEHT or o.soll != f.soll or not o._dann in ["fort", "nieder"]:
			continue
		var er := o._pos().distance_to(GuestFlow.AUSGANG)
		vorn = maxf(vorn, er - ich if raus else ich - er)
	return 0.5 if vorn > 3.0 else (0.75 if vorn > 1.5 else 1.0)


## Dieselbe Wartezeit für alle aus einem Lager (je Wetterwechsel): sie brechen zusammen auf und kommen zusammen herein.
func gemeinsam(lager: String, r: float) -> float:
	if not _gemeinsam.has(lager):
		_gemeinsam[lager] = r
	return _gemeinsam[lager]


## Steht an seinem Griffplatz noch das Nachbarrad, das gleich wegfährt? Dann hier warten (sonst INF).
func rad_wartet(mein: GuestBike) -> Vector2:
	var at := mein.griffplatz()
	for b in raeder:
		if b == mein or b.fort or b.wer == null or b.wer.soll == "platz" or b.phase >= GuestBike.STEIGT:
			continue
		if b.p.distance_to(at) < 1.0:
			var v := Vector2(sin(mein.heim_h), cos(mein.heim_h))
			return paths.nahe(mein.heim_p - v * 1.5 + Vector2(-v.y, v.x) * 1.0)
	return Vector2.INF


## Muss ein anderes Rad vor meinem an seinen Platz? Steht meins erst da, käme dessen Besitzer nicht mehr daneben (er ginge hindurch).
func rad_vorrang(mein: GuestBike) -> bool:
	for b in raeder:
		if b == mein or b.wer == null or b.wer.soll != "platz" or (b.phase == GuestBike.PARKT and not b.fort):
			continue
		if b.fort and b.wer._warte > 6.0:             # der kommt noch lange nicht
			continue
		if mein.heim_p.distance_to(b.griffplatz()) < 1.0:
			return true
	return false
