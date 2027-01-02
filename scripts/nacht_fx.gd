class_name NachtFx
extends Node3D
## Nachthimmel (Kind von Weather, nur Optik): die Milchstraße. Sie wird einmal in ein eigenes Bild gerechnet (milchkarte.gdshader), der
## Himmel (sky.gdshader) liest es nur; im spiegelglatten See erscheint sie von selbst im Spiegelbild. Dazu ihr Licht auf Features, See und
## Ufer. Lage am Himmel: shaders/nachthimmel.gdshaderinc.

const MILKY := 1.896                 # Leuchten der Milchstraße (Wert des Nutzers)
const MILKY_LIGHT := 0.104           # ihr Licht auf Features, See und Ufer, mal MILKY (Wert des Nutzers)

## Die Milchstraße steht schräg über der Bahn, damit man sie beim Fahren in beide Richtungen im Bild hat (in echt liefe sie im August
## von Süden nach Norden, also quer): Winkel rechts neben der Fahrtrichtung, Neigung, Höhe der hellen Mitte (Grad)
const BAND_SEITE := 20.0
const BAND_NEIGUNG := 32.0
const BAND_KERN := 19.0

var _milch: SubViewport
var _sternlicht: DirectionalLight3D
var _klar := 0.0                     # 0 … 1: dunkler, klarer Nachthimmel
var _compat := false


func _ready() -> void:
	_compat = RenderingServer.get_current_rendering_method() == "gl_compatibility"


## Von Weather.apply: tag 0 … 1, klar = 1 ohne Wolken (beide schon überblendet); strand = Strand-Modus.
func apply(sky: ShaderMaterial, tag: float, klar: float, strand: bool) -> void:
	_klar = klar * smoothstep(0.22, 0.02, tag)
	if tag < 0.45 and _milch == null:
		_build(sky)
	if _sternlicht:
		var s := sternlicht(strand)
		_sternlicht.visible = s > 0.0
		_sternlicht.light_energy = 0.2 * s


func _build(sky: ShaderMaterial) -> void:
	_milch = SubViewport.new()
	_milch.size = Vector2i(2048, 512) if _compat else Vector2i(4096, 1024)
	_milch.disable_3d = true
	_milch.use_hdr_2d = true
	_milch.gui_disable_input = true
	_milch.render_target_update_mode = SubViewport.UPDATE_ONCE
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/milchkarte.gdshader")
	var feld := ColorRect.new()
	feld.size = Vector2(_milch.size)
	feld.material = m
	_milch.add_child(feld)
	add_child(_milch)
	var s := deg_to_rad(BAND_SEITE)
	var vorn := Vector3(sin(s), 0.0, -cos(s))             # hier steigt das Band aus dem Horizont
	var quer := Vector3(cos(s), 0.0, sin(s))
	var n := deg_to_rad(BAND_NEIGUNG)
	var auf := Vector3.UP * cos(n) - quer * sin(n)         # nach links geneigt, weg vom Mond
	var k := deg_to_rad(BAND_KERN)
	sky.set_shader_parameter("milch_kern", vorn * cos(k) + auf * sin(k))
	sky.set_shader_parameter("milch_pol", vorn.cross(auf))
	sky.set_shader_parameter("milch_karte", _milch.get_texture())
	sky.set_shader_parameter("milch_kraft", MILKY)
	# Schwaches Licht ohne Schatten und Glanz von dort, wo das Band steht
	_sternlicht = DirectionalLight3D.new()
	_sternlicht.light_color = Color(0.8, 0.87, 1.0)
	_sternlicht.light_specular = 0.0
	_sternlicht.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_sternlicht.shadow_contact_shadows_allow = false
	_sternlicht.basis = Basis.looking_at(-auf)
	add_child(_sternlicht)


## Licht der Milchstraße: am Strand schwächer (dort sollen die Lampen wirken), im Browser auch (dort ist die Nacht schon stark aufgehellt).
func sternlicht(strand: bool) -> float:
	return _klar * MILKY * MILKY_LIGHT * (0.3 if _compat else 1.0) * (0.35 if strand else 1.0)
