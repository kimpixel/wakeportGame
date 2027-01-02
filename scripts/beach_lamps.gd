class_name BeachLamps
extends Node3D
## Lampen und Scheinwerfer am Strand (Art "lampe" im Blender-Master, Modelle tools/strand/build_lampen.py): Strahler an jeder Palme,
## Leuchten unter den Vordächern und in jedem Gebäude, Fluter an den Dachkanten. An sind sie, sobald es dunkel ist, bei Regen und
## im Gewitter (Weather.lamps 0..1). Neue Lampe = im Master kopieren und verschieben, hier ist nichts zu tun; nur ein neues Modell
## braucht eine Zeile in LIGHTS.
## Aufwand: am Tag ist jedes Licht unsichtbar und kostet nichts. Desktop (Forward+): beim Fahren ohne Schatten, im Strand-Modus ab
## Mittel mit. Schatten werfen nur feste Dinge (Ebene CASTER), so bleiben die Schattenkarten stehen und kosten fast nichts. Schatten
## nie nach dem Abstand zur Kamera schalten: dann springt die Helligkeit am Boden, als ginge beim Laufen das Licht aus.
## Web: beim Fahren leuchten nur die Gläser, im Strand-Modus bei Hoch alle Lichter, sonst die nächsten (WEB_MAX). Der Web-Renderer nimmt je Netz nur
## limits/opengl/max_lights_per_object (project.godot) und lässt den Rest weg: bei mehr Lampen dort mitziehen.

## Modell -> Lichter [Ort im Modell, Richtung, Stärke, Reichweite (m), halber Öffnungswinkel (Grad), Farbe (sonst COLOR)],
## Lampe zeigt nach +X. Der zweite Kopf am Lichtmast strahlt den Schriftzug PORT grün an (Foto vom Eingang).
const LIGHTS := {
	"palmstrahler": [[Vector3(0.18, 0.13, 0.0), Vector3(0.375, 0.927, 0.0), 1.8, 8.0, 34.0]],
	"bodenstrahler": [[Vector3(0.05, 0.17, 0.0), Vector3(0.766, 0.643, 0.0), 5.0, 6.0, 48.0]],
	"fluter": [[Vector3(0.19, -0.03, 0.0), Vector3(0.766, -0.643, 0.0), 6.0, 14.0, 58.0]],
	"shopfluter": [[Vector3(0.2, -0.02, 0.0), Vector3(0.94, -0.342, 0.0), 9.0, 16.0, 60.0]],
	"fluter_balken": [[Vector3(0.2, -0.02, 0.0), Vector3(0.94, -0.342, 0.0), 6.0, 14.0, 58.0]],
	"fluter_ecke": [[Vector3(0.24, 0.13, 0.0), Vector3(0.866, -0.5, 0.0), 6.0, 14.0, 58.0]],
	"fluter_pfosten": [[Vector3(0.24, 0.22, 0.0), Vector3(0.94, -0.342, 0.0), 6.0, 14.0, 58.0]],
	"schildstrahler": [[Vector3(0.45, 0.02, 0.0), Vector3(-0.537, 0.844, 0.0), 2.0, 2.6, 56.0]],     # weiter vor der Wand als das Glas, sonst bekommt nur die Unterkante des Schilds Licht
	"hangstrahler": [[Vector3(0.23, 0.46, 0.0), Vector3(0.766, -0.643, 0.0), 6.0, 14.0, 58.0]],
	"deckenleuchte": [[Vector3(0.0, -0.1, 0.0), Vector3.DOWN, 3.0, 5.5, 74.0]],
	"leuchtstab": [[Vector3(0.0, -0.08, 0.0), Vector3.DOWN, 3.0, 5.5, 74.0]],
	"mastglas": [[Vector3(-0.18, 1.86, 0.28), Vector3(-0.55, -0.3, 0.78), 4.0, 12.0, 40.0],
		[Vector3(0.34, 1.86, 0.25), Vector3(0.8, -0.12, 0.59), 24.0, 18.0, 27.0, Color(0.03, 1.0, 0.16)]],
}
const COLOR := Color(1.0, 0.84, 0.64)       # warmweiß
const RANGE := 150.0                       # m: so weit vom Wasser aus noch Licht
const CASTER := 1 << 16                    # Ebene: wirft Schatten im Lampenlicht (Häuser, Möbel, Zäune …)
const WEB_MAX := [8, 16]                   # Web: so viele Lichter bei Niedrig und Mittel (Handy), Hoch = alle
const WEB_FADE := 8.0                      # m: über diese Strecke blenden sie dort aus
const WINDOWS := ["ShopN_Scheibe", "ShopN_Nische"]     # Fenster und Tür des Shops schimmern von innen

## Leuchtende Flächen: Birnen, Spiegelkästen, grüner Kopf (linear; Spiegel schwächer, sonst überstrahlt er die Lampe). Am Tag sieht man nur Glas, Spiegel und die matte Birne.
const GLOW := {"Lampe_Licht": Color(1.0, 0.86, 0.66), "Lampe_Spiegel": Color(0.4, 0.344, 0.264), "Lampe_Gruen": Color(0.03, 1.0, 0.16)}

static var LAMPS_ON := true                # Lampen am Strand (Dunkelheit, Regen, Gewitter)
static var LAMP_POWER := 1.0               # Helligkeit der Lampen am Strand

var weather: Weather
var _lights: Array[SpotLight3D] = []
var _glass: Array[StandardMaterial3D] = []
var _clear: ShaderMaterial              # Scheiben und Hauben (lampenglas.gdshader)
var _panes: Array[StandardMaterial3D] = []
var _compat := false
var _atlas_size := 0
var _atlas_quads: Array[int] = []
var _on := 0.0


## F4-Panel
static func debug_changed() -> void:
	(Engine.get_main_loop() as SceneTree).call_group("strand_lampen", "refresh")


func setup(beach: Node3D, w: Weather) -> void:
	weather = w
	add_to_group("strand_lampen")
	var vp := get_viewport()
	_atlas_size = vp.positional_shadow_atlas_size
	for i in 4:
		_atlas_quads.append(vp.get_positional_shadow_atlas_quadrant_subdiv(i))
	_compat = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	for mi: MeshInstance3D in beach.find_children("Strand_lampe*", "MeshInstance3D", true, false):
		var part := mi.material_override.resource_name
		if part in GLOW:
			var g := mi.material_override as StandardMaterial3D
			g.emission = (GLOW[part] as Color).linear_to_srgb()
			_glass.append(g)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif part == "Lampe_Glas":
			if _clear == null:
				_clear = ShaderMaterial.new()
				_clear.shader = preload("res://shaders/lampenglas.gdshader")
			mi.material_override = _clear
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mi: MeshInstance3D in beach.find_children("Shop_*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s) as StandardMaterial3D
			if m and m.resource_name in WINDOWS and not m in _panes:
				_panes.append(m)
	for mi: MeshInstance3D in beach.find_children("*", "MeshInstance3D", true, false):
		if _rigid(mi):
			mi.layers |= CASTER
	for it: Dictionary in BeachProps.items("lampe"):
		var xf := BeachProps.place(it)
		for l: Array in LIGHTS.get(it["model"], []):
			var s := SpotLight3D.new()
			s.shadow_contact_shadows_allow = false
			var dir := (xf.basis * (l[1] as Vector3)).normalized()
			s.transform = Transform3D(Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT), xf * (l[0] as Vector3))
			s.light_color = l[5] if l.size() > 5 else COLOR
			s.light_specular = 0.3
			s.light_volumetric_fog_energy = 0.4
			s.spot_range = l[3]
			s.spot_angle = l[4]
			s.spot_angle_attenuation = 0.7 if l[4] > 30.0 else 1.8       # enger Kegel mit weichem Rand
			s.shadow_bias = 0.05
			s.shadow_blur = 1.5
			s.distance_fade_enabled = not _compat
			s.distance_fade_begin = RANGE
			s.distance_fade_length = 4.0
			s.distance_fade_shadow = RANGE
			s.shadow_caster_mask = CASTER
			s.set_meta("kraft", l[2])
			s.set_meta("zugang", BeachProps.at_way(it))      # Zugang samt Lampen nur im Strand-Modus
			s.visible = false
			add_child(s)
			_lights.append(s)
	weather.changed.connect(refresh)
	refresh()


## Starres aus dem Blender-Master. Was sich bewegt (Figuren, Tücher, Palmen und Ketten im Wind: eigene Shader), wirft im
## Lampenlicht keinen Schatten, sonst würde jede Lampe daneben in jedem Bild neu gezeichnet.
func _rigid(mi: MeshInstance3D) -> bool:
	var n := str(mi.name)
	return (n.begins_with("Strand_") or n.begins_with("Shop_")) and not n.begins_with("Strand_lampe") \
		and not mi.get_active_material(0) is ShaderMaterial


## Schattenspeicher: 64 gleich große Plätze, jede Lampe behält ihren. Mit der üblichen Aufteilung (wenige große, viele kleine)
## verdrängen sich die Lampen und werden ständig neu gezeichnet.
func _atlas(on: bool) -> void:
	var vp := get_viewport()
	vp.positional_shadow_atlas_size = (8192 if weather.shadow_splits == 4 else 4096) if on else _atlas_size
	for i in 4:
		vp.set_positional_shadow_atlas_quadrant_subdiv(i, Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_16 if on else _atlas_quads[i])


func refresh() -> void:
	_on = weather.lamps if LAMPS_ON else 0.0
	var near := weather.near_light
	var lit := _on > 0.01
	for s in _lights:
		s.light_energy = _energy(s)
		s.shadow_enabled = near and weather.volumetric and not _compat
		s.visible = lit and not _compat and (near or not s.get_meta("zugang"))
	_atlas(near and lit and weather.volumetric and not _compat)
	for m in _glass:
		m.emission_energy_multiplier = _on * (6.0 if near and not _compat else 2.5)
	if _clear:
		_clear.set_shader_parameter("an", _on)
	for m in _panes:
		m.emission_enabled = lit
		m.emission = Color(1.0, 0.72, 0.42)
		m.emission_energy_multiplier = 0.55 * _on
	var all := _compat and near and lit and weather.shadow_splits == 4       # Hoch
	for s in _lights:
		s.visible = s.visible or all
	set_process(_compat and near and lit and not all)
	print("LAMPEN %.2f (%d Lichter)" % [_on, _lights.size()])


## Web, Strand-Modus, Niedrig und Mittel: nur die nächsten Lichter. Zum ersten, das aus bleibt, hin blenden sie weich aus, sonst gingen sie beim Laufen sichtbar aus.
func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var dist: Array[float] = []
	for s in _lights:
		dist.append(s.global_position.distance_to(cam.global_position))
	var order := dist.duplicate()
	order.sort()
	var most: int = WEB_MAX[1 if weather.volumetric else 0]
	var edge: float = order[most] if order.size() > most else INF
	for i in _lights.size():
		var k := clampf((edge - dist[i]) / WEB_FADE, 0.0, 1.0)
		_lights[i].visible = k > 0.0
		_lights[i].light_energy = _energy(_lights[i]) * k


func _energy(s: SpotLight3D) -> float:
	return float(s.get_meta("kraft")) * _on * LAMP_POWER * (0.6 if _compat else 1.0)
