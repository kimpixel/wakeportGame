class_name Wood
extends RefCounted
## Holz am Strand: ein Satz Bilder für alles (Shop, T1, T2, Schuppen, Möbel, Duschen), gerechnet mit tools/strand/build_holz.py.
## Die Modelle bringen nur den Materialnamen mit (tools/strand/master.py lässt das Bild beim Export weg), die Bilder kommen von hier:
## jedes liegt einmal im Speicher, und der Look ist im laufenden Spiel umschaltbar (Einstellung "wood").

const DIR := "res://assets/buildings/holz/"
const LOOKS := ["holz_verwittert", "holz_neu"]       # 0 wie auf den Fotos (Standard), 1 frisch gestrichen
const PARTS := {"Strand_Holz": "", "ShopN_Wand": "_wand", "Strand_Bambus": "_bambus"}      # Material -> Zusatz am Dateinamen
const DECKING := {"Strand_Riffel": true, "ShopN_Riffel": true}                             # Riffeldielen, in beiden Looks gleich
const DECKING_FILE := "res://assets/buildings/strand_gebaeude_shop_riffel.jpg"
const HEIGHT := "holz_wand_hoehe"                    # Tiefe der Shop-Wand, gleich für beide Looks (Aufteilung der Bretter ist dieselbe)

static var look := 0
static var _mats := {}                               # Name -> das eine Material für alle Modelle


## Holz-Materialien eines Modells durch die gemeinsamen ersetzen.
static func dress(mesh: Mesh) -> void:
	for s in mesh.get_surface_count():
		var m := mesh.surface_get_material(s) as StandardMaterial3D
		if m == null or not (PARTS.has(m.resource_name) or DECKING.has(m.resource_name)):
			continue
		if not _mats.has(m.resource_name):
			_mats[m.resource_name] = m
			_paint(m)
		mesh.surface_set_material(s, _mats[m.resource_name])


## Look umschalten. Das Relief (nur Strand-Modus) hängt am Dateinamen: danach BeachWalk.refresh_relief().
static func set_look(i: int) -> void:
	look = clampi(i, 0, LOOKS.size() - 1)
	for m: StandardMaterial3D in _mats.values():
		_paint(m)


static func _paint(m: StandardMaterial3D) -> void:
	m.albedo_color = Color.WHITE
	m.albedo_texture = load(DECKING_FILE if DECKING.has(m.resource_name) else DIR + LOOKS[look] + PARTS[m.resource_name] + ".jpg")


## Name der Heightmap zu einem Farbbild.
static func height_name(file: String) -> String:
	return HEIGHT if file.begins_with("holz_") and file.ends_with("_wand") else file + "_hoehe"
