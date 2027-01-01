class_name DebugParams
extends CanvasLayer
## Debug-Overlay (F4, nur lokal – nicht in der Web-Version): Spielparameter live mit Schiebereglern
## justieren. Die Werte sind `static var` in den Skripten (z. B. Rider.DPRESS_DRAG) und gelten sofort
## für alle Fahrer. Nichts wird gespeichert: „Geänderte kopieren“ legt die Zeilen in die Zwischenablage,
## damit man sie in den Code übernehmen kann. Tasten bleiben beim Spiel (Regler nehmen keinen Fokus).

## Gruppen: [Name, [[Skript, Parameter, min, max], …]]. min/max weglassen = automatisch (0 … 3 × Standard).
## bool-Werte werden Ein/Aus-Schalter: [Skript, Parameter, Beschriftung].
const GROUPS := [
	["Demo-Bild", [["demo", "ON", "DEMO-BILD (an bei Ultra und Max; Vorher/Nachher)"],
		["demo", "TONE", 0.0, 2.0], ["demo", "EXPOSURE", 0.5, 2.5], ["demo", "CONTRAST", 0.8, 1.5], ["demo", "SATURATION", 0.5, 1.8], ["demo", "POLAR", 0.0, 1.0], ["demo", "WARMTH", -1.0, 1.0], ["demo", "SPLIT", 0.0, 1.0],
		["demo", "RIDE_NEAR", "Fahren: Kontaktschatten (SSAO), Glow, feine Schatten"], ["demo", "RIDE_FOG", "Fahren: Lichtstrahlen im Dunst"], ["wetter", "RIDE_HAZE", 0.0, 1.5], ["wetter", "RIDE_BEAMS", 0.0, 4.0], ["demo", "CONTACT", "Feinste Kontaktschatten"],
		["demo", "GI", "Global Illumination"], ["demo", "GI_POWER", 0.0, 3.0], ["demo", "GI_WARM", 0.0, 1.0], ["demo", "GI_SHOP", 0.0, 1.5], ["demo", "SHOP_LAMPS", 0.0, 1.5], ["demo", "HUTS", 0.0, 1.5],
		["demo", "SSS", "Haut: Licht dringt ein (heller Rand vor Wasser!)"], ["demo", "SSS_POWER", 0.0, 1.0],
		["demo", "POOL", "Pool: klares Wasser mit Lichtlinien"], ["demo", "POOL_POWER", 0.0, 3.0], ["demo", "SHARP", 1.0, 2.0]]],
	["Bäume", [["boden", "OLD_TREES", "Frühere Bäume zeigen (aus = neue)"]]],
	["Lava", [["lava", "DEPTH", 0.0, 3.0], ["lava", "CRACKS", 0.0, 3.0], ["lava", "TRAIL", 0.0, 2.0], ["lava", "BUBBLES", 0.0, 2.0], ["lava", "BRIGHT", 0.0, 3.0], ["lava", "GLOW", 0.0, 3.0], ["lava", "LIGHT", 0.0, 4.0],
		["lava", "FLAMES", 0.0, 3.0], ["lava", "FLAME_SIZE", 0.0, 3.0], ["lava", "SMOKE", 0.0, 4.0], ["lava", "FIRELIGHT", 0.0, 4.0], ["feature", "LAVA_GLOW", 0.0, 3.0]]],
	["Eis", [["eis", "COVER", 0.0, 2.0], ["eis", "SNOW", 0.0, 2.0], ["eis", "CHANNEL", 0.0, 2.0], ["eis", "BRASH", 0.0, 1.5], ["eis", "CHIPS", 0.0, 3.0], ["eis", "SOUND", 0.0, 2.0],
		["feature", "ICE_DEPTH", 0.0, 2.5], ["feature", "ICE_SNOW", 0.0, 1.5]]],
	["Schoko", [["schoko", "MARBLE", 0.0, 1.5], ["schoko", "CREAM", 0.0, 2.0], ["schoko", "SPRINKLES", 0.0, 2.0], ["schoko", "FOLDS", 0.0, 3.0], ["schoko", "CHIPS", 0.0, 3.0], ["schoko", "DRIP", 0.0, 2.5], ["schoko", "SOUND", 0.0, 2.0]]],
	["Weltraum", [["weltraum", "NEBULA", 0.0, 3.0], ["weltraum", "STARS", 0.0, 3.0], ["weltraum", "MIRROR", 0.0, 3.0], ["weltraum", "DEPTH", 0.0, 3.0], ["weltraum", "DUST", 0.0, 3.0], ["weltraum", "TRAIL", 0.0, 3.0],
		["weltraum", "NEON", 0.0, 3.0], ["weltraum", "CHIPS", 0.0, 3.0], ["weltraum", "HELMETS", "Glashelme"], ["weltraum", "SOUND", 0.0, 2.0]]],
	["Features schwimmen", [["floss", "ON", "Features schwimmen (Fahrphysik)"], ["floss", "AMOUNT", 0.0, 3.0], ["floss", "RATE", 1.0, 15.0], ["floss", "POOL", 0.0, 1.0]]],
	["Fotos", [["objektiv", "PHOTO_BLUR", 0.0, 1.0], ["objektiv", "PHOTO_FAR", 1.0, 8.0], ["objektiv", "PHOTO_SOFT", 0.5, 20.0],
		["objektiv", "PHOTO_SHUTTER", 0.0, 8.0], ["objektiv", "PHOTO_FIGURE", 0.0, 1.0]]],
	["Haut (Test)", [["look", "SKIN_NEW", 0.0, 1.0], ["rig", "SHOULDERS", 0.0, 0.5], ["walk", "GAIT_NEW", 0.0, 1.0], ["walk", "PEOPLE_ON", 0.0, 1.0], ["wetter", "WIND_SCALE", 0.0, 4.0], ["strandwetter", "DEBRIS", 0.0, 3.0], ["strandwetter", "CRATER_SIZE", 0.4, 2.0], ["stoff", "WIND", 0.0, 3.0], ["stoff", "ON", 0.0, 1.0]]],
	["Drift-Press", [
		["rider", "DPRESS_SPEED", 0.0, 30.0], ["rider", "DPRESS_SPEED_BAND", 0.0, 5.0], ["rider", "DPRESS_DRAG", 0.0, 8.0], ["rider", "DPRESS_SWEET", 0.0, 0.8], ["rider", "DPRESS_NOSE_REF", -3.15, 3.15], ["rider", "DPRESS_DIR_RATE", 1.0, 40.0], ["rider", "DPRESS_CRASH_MIN", 0.0, 8.0], ["rider", "DPRESS_FALL_ANG", 0.2, 1.57], ["rider", "DPRESS_TURN", 0.05, 2.0],
		["rider", "DPRESS_RISE", 0.2, 10.0], ["rider", "DPRESS_ANG", 0.0, 1.6], ["rider", "DPRESS_END"],
		["challenge", "DPRESS_FULL", 0.0, 1.0]]],
	["Wasserwand", [["sheet", "WALL_BASE", 0.0, 3.0], ["sheet", "WALL_SPEED_MIN", 0.0, 10.0], ["sheet", "WALL_SPEED_MAX", 0.0, 14.0],
		["sheet", "WALL_ANG_LOW", 0.0, 1.5], ["sheet", "WALL_ANG_HIGH", 0.3, 2.4], ["sheet", "WALL_ROPE_MIN", 0.0, 1500.0], ["sheet", "WALL_ROPE_FULL", 200.0, 4000.0],
		["sheet", "WALL_TEMPO_FULL", 1.0, 20.0], ["sheet", "WALL_W_ROPE", 0.0, 2.0], ["sheet", "WALL_W_TEMPO", 0.0, 2.0], ["sheet", "WALL_W_ANGLE", 0.0, 2.0], ["sheet", "WALL_W_JUMP", 0.0, 2.0],
		["sheet", "WALL_TEAR", 0.0, 2.0], ["sheet", "WALL_GLASS", 0.0, 1.0], ["sheet", "WALL_DENSE", 0.0, 2.0]]],
	["Spur", [["spur", "ON", "Spurkarte (Schaum, Rinne, Glätte hinter dem Brett)"], ["spur", "SHOW", "Karte einblenden"],
		["spur", "FOAM", 0.0, 3.0], ["spur", "LACE", 0.0, 1.0], ["spur", "AIR", 0.0, 1.5], ["spur", "RELIEF", 0.0, 4.0], ["spur", "CALM", 0.0, 1.0], ["spur", "ROUGH", 0.0, 2.0],
		["spur", "SPREAD_MIN", 0.0, 3.0], ["spur", "SPREAD_PRESS", 0.0, 4.0], ["spur", "SPREAD_EDGE", 0.0, 6.0], ["spur", "SPREAD_T", 0.2, 5.0], ["spur", "LINE_W", 0.03, 0.5], ["spur", "LINE_LIFE", 1.0, 20.0],
		["spur", "REACH", 0.0, 12.0], ["spur", "FIELD_LIFE", 0.3, 8.0], ["spur", "RIDGE_H", 0.0, 0.4], ["spur", "RIDGE_LIFE", 0.5, 10.0], ["spur", "SLICK_LIFE", 2.0, 40.0], ["spur", "TURB_LIFE", 0.5, 8.0],
		["spur", "WAVE_V", 0.3, 4.0], ["spur", "WAVE_H", 0.0, 0.2], ["spur", "WAVE_LIFE", 0.5, 14.0]]],
	["Tropfen", [["tropfen", "DROPS", 0.0, 150.0], ["tropfen", "DROP_SIZE", 0.005, 0.12], ["tropfen", "STRETCH", 0.0, 8.0], ["tropfen", "GLINT", 0.0, 4.0],
		["tropfen", "MIST", 0.0, 1.0], ["tropfen", "MIST_SIZE", 0.2, 3.0]]],
	["Drift", [["rider", "DRIFT_DRAG", 0.0, 2.0], ["rider", "DRIFT_SPIN", 0.0, 4.0], ["rider", "DRIFT_ROPE_GIVE", 0.5, 30.0], ["rider", "DRIFT_ROPE_SETTLE", 0.0, 10.0],
		["rider", "DRIFT_DIP", 0.0, 0.3], ["rider", "DRIFT_TALL", 0.0, 0.08], ["rider", "DRIFT_BOW", 0.0, 1.0]]],
	["Fahren", [
		["rider", "ONE_ON", "Einhändig fahren"], ["rider", "ONE_PULL", 100.0, 3000.0], ["rider", "ONE_ANGLE", 10.0, 90.0], ["rider", "TOE_HIP", 0.0, 90.0],
		["rider", "HEEL_EDGE", 0.3, 1.2], ["rider", "HEEL_FRONT", 90.0, 175.0], ["rider", "HEEL_REAR", 60.0, 150.0], ["rider", "HEEL_SIT", 0.0, 1.0], ["rider", "HEEL_TORSO", 0.0, 1.0],
		["rider", "DRAG_QUAD"], ["rider", "DRAG_LIN"], ["rider", "PLOW_DRAG"], ["rider", "PLANE_SPEED"],
		["rider", "GRIP_QUAD"], ["rider", "GRIP_LIN"], ["rider", "TURN_RATE"]]],
	["Anprall", [["rider", "BUMP_SAVE_SPEED", 0.0, 8.0], ["rider", "BUMP_BOUNCE", 0.0, 1.0], ["rider", "BUMP_LOSS", 0.0, 0.6],
		["rider", "BUMP_WOBBLE", 0.2, 1.5]]],
	["Einsinken", [
		["rider", "SINK_SPEED"], ["rider", "SINK_HOLD_SPEED"], ["rider", "SINK_HOLD_PULL"], ["rider", "SINK_RATE"],
		["rider", "SINK_RECOVER"], ["rider", "SINK_DEPTH"], ["rider", "SWIM_SPEED"]]],
	["Seil", [["rider", "ROPE_STIFFNESS"], ["rider", "ROPE_DAMPING"], ["rider", "CRASH_TENSION", 500.0, 15000.0],
		["rider", "AIR_MAX_TENSION"]]],
	["Sprung", [
		["rider", "POP_BASE"], ["rider", "POP_LOAD"], ["rider", "POP_ROPE"], ["rider", "POP_SCALE", 0.0, 2.0],
		["rider", "POP_ON_RAMP", 0.0, 1.0], ["rider", "LIP_SPAN", 0.2, 3.0], ["rider", "KICK_POP_SPEED", 4.0, 14.0], ["rider", "LIFT_TOL", 0.2, 4.0], ["rider", "POP_ON_KICK", 0.0, 2.0],
		["rider", "KICK_MAX_VY"], ["rider", "RAMP_LAUNCH", 0.0, 2.0], ["rider", "AIR_KNEES"], ["rider", "LAND_TIME"]]],
	["Luft", [
		["rider", "SPIN_RATE"], ["rider", "QUICK_SPIN_RATE"], ["rider", "AIR_ASSIST"], ["rider", "FLIP_RATE"], ["rider", "FLIP_LAND_TOL", 0.0, 1.6],
		["rider", "PREPRESS_MARGIN", 0.0, 2.5], ["rider", "PREPRESS_TILT", 0.0, 1.0],
		["rider", "RALEY_TENSION", 0.0, 5400.0], ["rider", "RALEY_LOAD", 0.0, 1.0], ["rider", "RALEY_ROPE", 0.0, 3.0], ["rider", "RALEY_PER_SPEED", 0.0, 0.5], ["rider", "RALEY_MAX_VY", 4.0, 14.0], ["rider", "RALEY_MAX", 0.0, 3.2], ["rider", "REL_HOLD", 0.08, 0.6], ["rider", "REL_WATER", 0.0, 0.5], ["rider", "REL_UP", 0.1, 1.2], ["rider", "INVERT_SPIN_RALEY", 0.3, 0.95], ["rider", "RALEY_STRETCH", 0.1, 0.8], ["rider", "SBEND_CUT", 0.22, 0.72], ["rider", "SBEND_SWING", 0.5, 1.3], ["rider", "SBEND_HANDLE", 0.6, 2.0], ["rider", "RALEY_CUT_RATE", 2.0, 30.0], ["rider", "RALEY_SPIN_ANG", 0.0, 2.8], ["rider", "IBACK_SPEED", 0.5, 3.0], ["rider", "IBACK_FAST", 1.0, 4.0], ["rider", "IBACK_LAND_OK", 0.5, 1.0], ["rider", "INVERT_SPIN_BACK", 0.3, 0.95]]],
	["Slider", [
		["rider", "SLIDE_FRICTION", 0.0, 1.0], ["rider", "PRESS_ANG", 0.0, 1.2], ["rider", "PRESS_BEND", 0.0, 1.2], ["rider", "SNAP_RATE"],
		["rider", "SLIDE_OPEN", 0.0, 90.0], ["rider", "SLIDE_KNEES", 0.0, 0.2], ["rider", "SLIDE_LEAN", 0.0, 25.0], ["rider", "SLIDE_SWING", 0.0, 25.0], ["rider", "SLIDE_SWING_RATE", 0.0, 12.0],
		["rider", "SLIDE_TURN"], ["rider", "LOCK_RATE"], ["rider", "LOCK_PULL"], ["rider", "CATCH_SMOOTH", 0.0, 0.6], ["rider", "CATCH_GLIDE"],
		["rider", "CATCH_RISE"], ["rider", "HOP_SPEED", 0.0, 4.0], ["rider", "HOP_MAX", 0.5, 6.0], ["rider", "HOP_RANGE", 0.5, 5.0], ["rider", "HOP_LEAN", 0.0, 1.2], ["rider", "HOP_LEAN_LOAD", 0.0, 0.8]]],
	["Sprung-Start", [["rider", "DOCK_BRACE_MAX", 0.1, 1.0], ["rider", "DOCK_YANK_LIFT"], ["rider", "NOLLI_ANG", 0.0, 1.6]]],
	["Punkte", [
		["rider", "SLIDE_BASE"], ["rider", "SLIDE_PER_S"], ["rider", "BOARDSLIDE_BONUS"], ["rider", "PRESS_BONUS"], ["rider", "TRANSFER_BONUS"],
		["rider", "SWITCH_BONUS"], ["rider", "AIR_PER_S"], ["rider", "RALEY_POINTS"], ["rider", "INVERT_POINTS"], ["rider", "FLIP_POINTS"]]],
	["Strand-Licht", [["wetter", "BEAMS_ON", "Lichtstrahlen (volumetrisch)"], ["wetter", "GLOW_ON", "Glow"], ["wetter", "AO_ON", "Kontaktschatten (SSAO)"],
		["lampen", "LAMPS_ON", "Lampen und Scheinwerfer"], ["props", "RELIEF_ON", "Relief auf Holz und Beton"], ["shop", "BAKED_ON", "Shop: gebackenes Licht"],
		["gewebe", "FABRIC_ON", "Stoffstruktur (Handtücher, Kleidung)"], ["gewebe", "FABRIC_TERRY", 0.0, 2.0], ["gewebe", "FABRIC_WEAVE", 0.0, 2.0],
		["boden", "SAND_DEPTH", 0.0, 2.0], ["lampen", "LAMP_POWER", 0.0, 4.0], ["wetter", "SHAFTS", 0.0, 4.0], ["wetter", "SHAFT_HAZE", 0.2, 4.0], ["wetter", "SHAFT_COVER", 0.3, 0.7], ["wetter", "NEAR_BEAMS", 0.0, 4.0], ["wetter", "NEAR_BEAM_FOG", 0.0, 4.0], ["wetter", "NEAR_GLOW", 0.0, 3.0],
		["wetter", "NEAR_SUN", 0.5, 2.0], ["wetter", "NEAR_AMBIENT", 0.2, 1.5], ["wetter", "NEAR_AO", 0.0, 4.0]]],
	["Wolken 3D", [["wetter", "VOL_ON", "Plastische Wolken"], ["wetter", "VOL_HALF", "Schnell (aus = volle Qualität für Demos)"], ["wetter", "VOL_LIFE", 0.0, 20.0], ["wetter", "BLEND_TIME", 0.0, 40.0], ["wetter", "SHAFT_COVER", 0.3, 0.7], ["wetter", "VOL_THICK", 100.0, 2000.0], ["wetter", "VOL_DENSITY", 0.002, 0.12],
		["wetter", "VOL_PUFF", 0.0, 1.5], ["wetter", "VOL_PUFF_SIZE", 300.0, 5000.0], ["wetter", "VOL_WISP", 0.0, 1.0], ["wetter", "VOL_WISP_SIZE", 60.0, 1200.0],
		["wetter", "VOL_SWIRL", 0.0, 800.0], ["wetter", "VOL_SUN", 0.0, 4.0], ["wetter", "VOL_AMBIENT", 0.0, 3.0], ["wetter", "VOL_RIM", 0.0, 4.0], ["wetter", "VOL_FAR", 1500.0, 30000.0], ["wetter", "VOL_WIND", 0.0, 30.0],
		["wetter", "SHAFTS", 0.0, 4.0], ["wetter", "SHAFT_HAZE", 0.2, 4.0], ["wetter", "SHAFT_STEPS", 16.0, 300.0], ["wetter", "VOL_STEPS", 16.0, 400.0], ["wetter", "VOL_LIGHT_STEPS", 1.0, 24.0]]],
	["Sturmböen", [["wetter", "GUSTS_ON", "Böen räumlich (aus = frühere Fahnen)"], ["wetter", "GUST_DENSITY", 0.0, 1.0], ["wetter", "GUST_HEIGHT", 0.2, 4.0], ["wetter", "GUST_SPEED", 2.0, 30.0]]],
	["Gäste", [["gaeste", "REAGIEREN", "Gäste reagieren aufs Wetter (gehen, packen, Räder)"], ["gaeste", "SCHNELL", 0.5, 3.0], ["gaeste", "ZOEGERN", 0.0, 3.0], ["gaeste", "KOMMEN", 0.0, 40.0], ["gaeste", "LAUT", -20.0, 12.0], ["gaeste", "SCHUETTELN", 0.0, 1.0]]],
	["SUP", [["sup", "SPEED", 0.5, 4.0], ["sup", "SPEED_FAST", 0.5, 9.0], ["sup", "SPEED_BACK", 0.2, 3.0], ["sup", "PUSH", 1.0, 6.0], ["sup", "DRAG", 0.0, 0.5], ["sup", "DRAG_QUAD", 0.0, 0.4],
		["sup", "TURN", 0.2, 2.5], ["sup", "STROKE", 0.7, 3.0], ["sup", "FAST_BEAT", 1.0, 3.0]]],
	["Boot", [["boot", "SPEED", 1.0, 12.0], ["boot", "SPEED_FAST", 2.0, 18.0], ["boot", "SPEED_BACK", 0.5, 4.0], ["boot", "ACC", 0.5, 8.0], ["boot", "BRAKE", 0.5, 8.0], ["boot", "TURN", 0.2, 2.5], ["boot", "SLIP", 0.3, 6.0],
		["boot", "BOW_UP", 0.0, 0.25], ["boot", "LEAN", 0.0, 0.4], ["boot", "CLIMB", 0.1, 2.0]]],
	["Wasser", [["wasser", "WAVES", 0.0, 3.0], ["wasser", "MIRROR", 0.0, 1.0], ["wasser", "ROPES", 0.0, 1.0], ["wetter", "WIND_SCALE", 0.0, 4.0]]],
	["Features", [["feature", "WET_DARK", 0.0, 1.0], ["feature", "WET_FRESNEL", 0.0, 1.0], ["feature", "WET_ROUGH", 0.0, 0.5],
		["feature", "WET_COAT", 0.0, 1.0], ["feature", "REFLECT", 0.0, 2.0]]],
]
const SCRIPTS := {"weltraum": "res://scripts/weltraum_fx.gd", "schoko": "res://scripts/schoko_fx.gd", "demo": "res://scripts/demo_look.gd", "eis": "res://scripts/eis_fx.gd", "objektiv": "res://scripts/camera_lens.gd", "lava": "res://scripts/lava_fx.gd", "floss": "res://scripts/features/feature_raft.gd", "sup": "res://scripts/beach_sup_ride.gd", "boot": "res://scripts/beach_boat_ride.gd", "gaeste": "res://scripts/npcs/guest_flow.gd", "gewebe": "res://scripts/fabric.gd", "boden": "res://scripts/terrain.gd", "lampen": "res://scripts/beach_lamps.gd", "props": "res://scripts/beach_props.gd", "shop": "res://scripts/shop_inside.gd", "wetter": "res://scripts/weather.gd", "wasser": "res://scripts/water.gd", "rig": "res://scripts/human_rig.gd", "walk": "res://scripts/beach_walk.gd", "strandwetter": "res://scripts/beach_weather.gd", "stoff": "res://scripts/npcs/cloth_sim.gd", "look": "res://scripts/rider_look.gd", "rider": "res://scripts/rider.gd", "challenge": "res://scripts/challenge.gd", "sheet": "res://scripts/spray_sheet.gd", "spur": "res://scripts/wake_trail.gd", "tropfen": "res://scripts/spray.gd",
	"feature": "res://scripts/features/feature_part.gd"}

signal param_changed(file: String, param: String, value: Variant)     # für die Aufnahme (Replay): jede echte Änderung

var rider: Rider                 # Live-Werte oben im Fenster
var _dim: Control
var _live: Label
var _rows: Array[Dictionary] = []   # je Regler: script, name, default, slider, value, label


## Nur lokal: in der Web-Version gibt es das Overlay nicht.
static func available() -> bool:
	return not OS.has_feature("web")


func _init() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS


## Kompaktes Panel oben rechts am Rand, feste Pixelgröße (wächst nicht mit dem Fenster): Bereich per
## Auswahlfeld, je Parameter eine Zeile (Name, Regler, Wert, ↺); die Erklärung steht im Tooltip.
const W := 360                    # px Breite
const FONT := 12

static var show_fps := false     # FPS-Anzeige bleibt auch bei geschlossenem Panel (bis zum Beenden)

var walk: BeachWalk              # im Strand-Modus geht das Panel mit „Strand-Licht“ auf
var _pick: OptionButton
var _fps: Label
var _fps_t := 0.0
var _fps_n := 0
var _panel: PanelContainer
var _pages: Array[Control] = []


func _ready() -> void:
	_dim = Control.new()
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.visible = false
	add_child(_dim)
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.09, 0.88)
	sb.set_corner_radius_all(6)
	sb.border_width_bottom = 2
	sb.border_color = Hud.ACCENT
	sb.set_content_margin_all(6)
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.offset_left = -W - 4
	_panel.offset_right = -4
	_panel.offset_top = 4
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	_panel.add_child(box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 3)
	var pick := OptionButton.new()
	_pick = pick
	pick.focus_mode = Control.FOCUS_NONE
	pick.add_theme_font_size_override("font_size", FONT)
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.tooltip_text = "Debug-Parameter (F4)"
	head.add_child(pick)
	var copy := _button("Kopieren", _copy)
	copy.tooltip_text = "Geänderte Werte als Code-Zeilen in die Zwischenablage"
	head.add_child(copy)
	var reset := _button("Reset", _reset_all)
	reset.tooltip_text = "Alle zurücksetzen"
	head.add_child(reset)
	head.add_child(_button("×", func() -> void: toggle()))
	box.add_child(head)
	var fps_box := _check("FPS-Anzeige (auch bei geschlossenem Panel)", show_fps)
	fps_box.toggled.connect(func(on: bool) -> void: show_fps = on)
	box.add_child(fps_box)
	_build_fps()
	_live = Label.new()
	_live.add_theme_font_size_override("font_size", FONT - 1)
	_live.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	_live.clip_text = true                     # eine Zeile, feste Breite: der Inhalt springt nicht
	_live.custom_minimum_size.x = W - 12

	var notes := _read_comments()
	for g: Array in GROUPS:
		pick.add_item(g[0])
		var list := VBoxContainer.new()
		list.add_theme_constant_override("separation", 1)
		list.visible = _pages.is_empty()
		box.add_child(list)
		_pages.append(list)
		for e: Array in g[1]:
			_add_row(list, e, notes)
	box.add_child(HSeparator.new())
	box.add_child(_live)                        # Live-Werte unten (oben würde der Kopf springen)
	pick.item_selected.connect(_show_page)


func _show_page(i: int) -> void:
	for k in _pages.size():
		_pages[k].visible = k == i
	_panel.reset_size()


## Bereich nach Namen öffnen (Strand-Modus, Test --debug-params=NAME).
func open_page(title: String) -> void:
	for i in GROUPS.size():
		if GROUPS[i][0] == title:
			_pick.select(i)
			_show_page(i)


func _check(text: String, on: bool) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = on
	c.focus_mode = Control.FOCUS_NONE
	c.add_theme_font_size_override("font_size", FONT)
	c.add_theme_color_override("checkbox_unchecked_color", Color(5.0, 5.0, 5.0))     # leeres Kästchen sonst kaum zu sehen
	return c


## Unten links: Bilder je Sekunde, Zeit je Bild und Rechenzeit der Grafikkarte. Mit V-Sync sind die FPS gedeckelt, dann zeigt nur
## die GPU-Zeit, was ein Schalter kostet.
func _build_fps() -> void:
	_fps = Label.new()
	_fps.add_theme_font_size_override("font_size", 14)
	_fps.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_fps.add_theme_constant_override("outline_size", 4)
	_fps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fps.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 6)
	_fps.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_fps.position.y -= 34.0                    # über dem Hinweis „H: Hilfe“
	add_child(_fps)


func _step_fps(delta: float) -> void:
	var on := show_fps or _dim.visible
	if _fps.visible != on or _fps.text == "":
		_fps.visible = on
		_fps.text = "… FPS"
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), on)
		_fps_t = 0.0
		_fps_n = 0
		return
	if not on:
		return
	_fps_t += delta / maxf(Engine.time_scale, 0.001)
	_fps_n += 1
	if _fps_t < 0.5:
		return
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	_fps.text = "%d FPS   %.1f ms   GPU %.1f ms" % [roundi(_fps_n / _fps_t), _fps_t / _fps_n * 1000.0, gpu]
	_fps_t = 0.0
	_fps_n = 0


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", FONT)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


## Eine Zeile: Name (Tooltip = Kommentar aus dem Quelltext + Standard), Regler, Wert, ↺ (Standard).
func _add_row(list: VBoxContainer, e: Array, notes: Dictionary) -> void:
	var script: Script = load(SCRIPTS[e[0]])
	var pname: String = e[1]
	var v: Variant = script.get(pname)
	if v == null:
		push_warning("DebugParams: %s.%s ist keine static var" % [e[0], pname])
		return
	if v is bool:
		_add_switch(list, e, notes.get(pname, ""))
		return
	var is_int := v is int
	var def := float(v)
	var lo: float = e[2] if e.size() > 2 else (minf(0.0, def * 3.0))
	var hi: float = e[3] if e.size() > 3 else (maxf(absf(def) * 3.0, 1.0))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 3)
	var name_l := Label.new()
	name_l.text = pname
	name_l.custom_minimum_size.x = 130
	name_l.clip_text = true
	name_l.add_theme_font_size_override("font_size", FONT)
	name_l.mouse_filter = Control.MOUSE_FILTER_PASS
	name_l.tooltip_text = "%s\n%s   (Standard %s)" % [pname, notes.get(pname, ""), _fmt(def, is_int)]
	line.add_child(name_l)
	var slider := HSlider.new()
	slider.min_value = lo
	slider.max_value = hi
	slider.step = 1.0 if is_int else (hi - lo) / 500.0
	slider.value = def
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_NONE
	slider.tooltip_text = name_l.tooltip_text
	line.add_child(slider)
	var val := LineEdit.new()
	val.custom_minimum_size.x = 58
	val.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.add_theme_font_size_override("font_size", FONT)
	line.add_child(val)
	var reset := _button("↺", Callable())
	reset.tooltip_text = "Standard: %s" % _fmt(def, is_int)
	line.add_child(reset)
	list.add_child(line)
	var r := {"script": script, "file": e[0], "name": pname, "default": def, "int": is_int,
		"slider": slider, "value": val, "label": name_l}
	_rows.append(r)
	slider.value_changed.connect(func(x: float) -> void: _apply(r, x))
	val.text_submitted.connect(func(t: String) -> void:
		var x := t.replace(",", ".").to_float()
		slider.max_value = maxf(slider.max_value, x)
		slider.min_value = minf(slider.min_value, x)
		slider.value = x
		_apply(r, x)
		val.release_focus())
	reset.pressed.connect(func() -> void:
		slider.value = def
		_apply(r, def))
	_show(r)


## Ein/Aus-Schalter für eine bool-Variable.
func _add_switch(list: VBoxContainer, e: Array, note: String) -> void:
	var script: Script = load(SCRIPTS[e[0]])
	var on: bool = script.get(e[1])
	var c := _check(e[2], on)
	c.tooltip_text = "%s\n%s" % [e[1], note]
	list.add_child(c)
	var r := {"script": script, "file": e[0], "name": e[1], "default": float(on), "int": false, "check": c, "label": c}
	_rows.append(r)
	c.toggled.connect(func(x: bool) -> void: _apply(r, float(x)))


func _apply(r: Dictionary, x: float) -> void:
	var was: Variant = r["script"].get(r["name"])
	if r.has("check"):
		r["script"].set(r["name"], x > 0.5)
	else:
		r["script"].set(r["name"], roundi(x) if r["int"] else x)
	if r["script"].has_method("debug_changed"):
		r["script"].call("debug_changed")      # z. B. Features: neue Werte in die Materialien übertragen
	_show(r)
	var now: Variant = r["script"].get(r["name"])
	if now != was:
		param_changed.emit(r["file"], r["name"], now)


## Wert von außen setzen (Wiedergabe einer Aufnahme), der Regler zieht mit. false = den Parameter gibt es nicht mehr.
func put(file: String, param: String, value: Variant) -> bool:
	for r: Dictionary in _rows:
		if r["file"] != file or r["name"] != param:
			continue
		var x := float(value)
		if r.has("check"):
			r["check"].set_pressed_no_signal(x > 0.5)
		else:
			var s: HSlider = r["slider"]
			s.set_block_signals(true)
			s.max_value = maxf(s.max_value, x)
			s.min_value = minf(s.min_value, x)
			s.value = x
			s.set_block_signals(false)
		_apply(r, x)                         # genauer Wert, nicht der auf die Reglerstufe gerundete
		return true
	return false


func _show(r: Dictionary) -> void:
	var cur := float(r["script"].get(r["name"]))
	if r.has("value"):
		r["value"].text = _fmt(cur, r["int"])
	var changed := not is_equal_approx(cur, r["default"])
	r["label"].add_theme_color_override("font_color", Hud.ACCENT if changed else Color.WHITE)


func _fmt(x: float, is_int: bool) -> String:
	if is_int:
		return str(roundi(x))
	return String.num(x, 3)


func _reset_all() -> void:
	for r: Dictionary in _rows:
		if r.has("check"):
			r["check"].set_pressed_no_signal(r["default"] > 0.5)
		else:
			r["slider"].value = r["default"]
		_apply(r, r["default"])


## Geänderte Werte als Code-Zeilen in die Zwischenablage (zum Übernehmen in die Skripte).
func _copy() -> void:
	var lines: PackedStringArray = []
	for r: Dictionary in _rows:
		var cur := float(r["script"].get(r["name"]))
		if r.has("check"):
			if not is_equal_approx(cur, r["default"]):
				lines.append("%s.gd: static var %s := %s" % [r["file"], r["name"], cur > 0.5])
		elif not is_equal_approx(cur, r["default"]):
			lines.append("%s.gd: static var %s := %s   # war %s" % [r["file"], r["name"],
				_fmt(cur, r["int"]) if r["int"] else str(snappedf(cur, 0.001)), _fmt(r["default"], r["int"])])
	DisplayServer.clipboard_set("\n".join(lines) if not lines.is_empty() else "(nichts geändert)")
	_live.text = "%d geänderte Werte kopiert" % lines.size()


## Kommentare hinter den Parametern aus dem Quelltext (nur lokal lesbar).
func _read_comments() -> Dictionary:
	var out := {}
	for key: String in SCRIPTS:
		var f := FileAccess.open(SCRIPTS[key], FileAccess.READ)
		if f == null:
			continue
		for line in f.get_as_text().split("\n"):
			if not line.begins_with("static var ") or not line.contains("#"):
				continue
			var n := line.substr(11).get_slice(" ", 0).get_slice(":", 0)
			out[n] = line.get_slice("#", 1).strip_edges()
	return out


func _input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb and _dim.visible and _panel.get_global_rect().has_point(mb.position) 			and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		get_viewport().set_input_as_handled()      # über dem Panel zoomt das Mausrad nicht die Kamera
		return
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and k.keycode == KEY_F4:
		toggle()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	_dim.visible = not _dim.visible
	if _dim.visible and walk and walk.active and _pick.selected == 0:
		open_page("Strand-Licht")


func is_open() -> bool:
	return _dim.visible


func _process(delta: float) -> void:
	_step_fps(delta)
	if not _dim.visible or rider == null:
		return
	if _live.text.ends_with("kopiert") and Engine.get_process_frames() % 180 != 0:
		return
	_live.text = "%5.1f km/h  Seil %5d N  %s  Press %+.2f  Sink %.2f  Gischt %.2f" % [
		rider.horizontal_speed() * 3.6, roundi(rider.tension_smooth),
		"DRIFT" if rider.drifting else "  –  ", rider.drift_press(), rider.sink_level, rider.spray_strength]
