class_name Fabric
extends RefCounted
## Stoffoberfläche aus der Nähe (nur Strand-Modus, nur Desktop): Frottee der Handtücher, Maschen und Gewebe der Kleidung.
## Karten aus tools/strand/build_stoff.py; sie liegen beim Relief und fehlen damit im Web-Paket (dort glatte Farbe wie bisher).
## Zum Vergleich ohne: --ohne-relief

const DIR := "res://assets/buildings/relief/stoff_"
const TOWEL := preload("res://shaders/towel.gdshader")

static var FABRIC_ON := true            # Stoffstruktur auf Handtüchern und Kleidung (Strand-Modus)
static var FABRIC_WEAVE := 0.55         # Stärke des Gewebes auf der Kleidung
static var FABRIC_TERRY := 1.0          # Stärke der Schlingen auf den Handtüchern
static var _worn: Array = []            # [WeakRef auf das Material, Handtuch?]


static func _can() -> bool:
	return not OS.has_feature("web") and RenderingServer.get_current_rendering_method() != "gl_compatibility" \
		and not "--ohne-relief" in OS.get_cmdline_user_args() and ResourceLoader.exists(DIR + "frottee.png")


static func _add(m: ShaderMaterial, kind: String) -> void:
	if not _can():
		return
	m.set_shader_parameter("stoff", load(DIR + kind + ".png"))
	_worn = _worn.filter(func(e: Array) -> bool: return (e[0] as WeakRef).get_ref() != null)
	_worn.append([weakref(m), kind == "frottee"])
	_set_strength(m, kind == "frottee")


static func _set_strength(m: ShaderMaterial, terry: bool) -> void:
	m.set_shader_parameter("gewebe", (FABRIC_TERRY if terry else FABRIC_WEAVE) if FABRIC_ON else 0.0)


## Kleidung einer Figur im Strand-Modus (nach RiderLook.dress).
static func dress(look: RiderLook) -> void:
	for e: Array in look._cloth:
		if (e[0] as ShaderMaterial).get_shader_parameter("flutter") == 0.0:
			continue                      # Neopren bleibt glatt
		_add(e[0], "gewebe" if e[1] else "trikot")


static func towel(col: Color, stripe: Color, size: Vector2) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TOWEL
	m.set_shader_parameter("farbe", col)
	m.set_shader_parameter("streifen", stripe)
	m.set_shader_parameter("masse", size)
	_add(m, "frottee")
	return m


## F4-Panel: Schalter und Regler gleich anwenden.
static func debug_changed() -> void:
	for e: Array in _worn:
		var m := (e[0] as WeakRef).get_ref() as ShaderMaterial
		if m:
			_set_strength(m, e[1])
