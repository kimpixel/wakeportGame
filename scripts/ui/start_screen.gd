class_name StartScreen
extends CanvasLayer
## Startseite im Stil der HUD-Leiste, für Desktop und Handy (passt sich der Bildschirmgröße an).
## Oben die Wahl des Spielmodus (Competition oder Training: Wenden, Kicker, Slider, Raley); bei
## Competition darunter Terminal und Feature-Setup, sonst die Aufgaben mit ihren Medaillen.
## Im Hintergrund läuft die echte Szene: die Kamera schwenkt langsam um den See, auf beiden
## Anlagen fährt ein Fahrer. Darüber das Menü: Terminal, Feature-Setup, Einstellungen (Wetter,
## Datum, Uhrzeit, Seillänge, Anlagen-Tempo), Setup-Editor (eigene Seite, SetupEditor) und
## "Spiel starten". Tastatur: Leertaste Spiel starten, Esc schließt ein Popup.
## Features & Hacks (alle aus allen Setups, Detail in 3D) ist gebaut, steht aber nicht im Menü
## (Test: --screen=@liste); der Setup-Editor hat eine eigene Hack-Liste.

signal terminal_chosen(terminal: String)
signal setup_chosen(idx: int)
signal start_pressed
signal mode_chosen(id: String)
signal task_chosen(idx: int)
signal setups_changed(id: String, play: bool)   # Setup-Editor hat gespeichert bzw. gelöscht
signal plants_changed                           # Setup-Editor hat die Bepflanzung gespeichert
signal beach_pressed                            # „Strand erkunden“ (Knopf neben dem Start)
signal ingame_closed                            # Einstellungen im Spiel (Pause) geschlossen

const BASE_SHORT := 740.0        # so viele Einheiten hat die kurze Bildschirmseite mindestens
const BASE_LONG := 1200.0        # … und die lange
const ORBIT_SPEED := 0.09        # Tempo des Kameraschwenks (Phase rad/s)
const SEL := Color(1.0, 0.82, 0.2)
const SAND := Color(0.95, 0.82, 0.55)   # Knopf „Strand erkunden“
const ROPE_MIN := 12.0           # m Seillänge (Griff bis Carrier)
const ROPE_MAX := 22.0
const SPEED_MIN := 16.0          # km/h Anlagen-Tempo
const SPEED_MAX := 40.0
const KOFI_URL := "https://ko-fi.com/kimpixel"   # Unterstützen (auch in .github/FUNDING.yml und README)
## Namen in der Auswahl (Reihenfolge wie Helmet.DESIGNS bzw. RiderLook.VEST_DESIGNS; fehlt einer: Nummer)
const HELMET_NAMES := ["Gelb / Grün", "Rennstreifen", "Welle", "Roter Hecht", "Höhenlinien", "Farbkleckse", "Camouflage", "Schwarz matt"]  # i18n
const BOOT_NAMES := ["Passend zum Brett", "Schwarz"]  # i18n
const VEST_NAMES := ["Salbei", "Zweifarbig", "Grau gerippt", "Petrol", "Raute", "Orange", "Schwarz", "Weiß", "Sticker"]  # i18n
const PANTS_NAMES := ["Boardshorts", "Boardshorts schwarz", "Lange Hose", "Neopren"]  # i18n
const TOP_NAMES := ["Nur Weste", "T-Shirt schwarz", "T-Shirt weiß", "Hoodie", "Longsleeve unter Weste", "Funktionsshirt"]  # i18n

var features: FeatureSet
var weather: Weather
var cable_of := {}               # "T1"/"T2" -> CableSystem
var s_offset := {}               # wie FeatureSet.load_setup (für die Setups im Katalog)
var settings: GameSettings      # Einstellungen (von main.gd gesetzt, vor build)
var music: Music                 # eigene Musik des Spielers (von main.gd gesetzt, vor build)
var mobile := false              # Handy: keine Tastenhinweise

var _terminals: Array = []
var _terminal_names: Array = []
var _terminal := "T2"
var _setup_names: Array = []
var _ui: Control
var _menu: PanelContainer
var _title_box: Control
var _result: Label
var _term_select: SelectBox
var _setup_select: SelectBox
var _setup_idx := 0
var _editor: SetupEditor
var _start_btn: Button
var _beach_btn: Button            # „Strand erkunden“, rechts neben dem Start (kein Spielmodus der Auswahl)
var _start_row: HBoxContainer     # Start + Strand
var _kofi_btn: Button             # dezenter Link „Kaffee spendieren“ (Ko-fi) unter dem Start
var _mode_select: SelectBox
var _mode_ids: Array = []         # je Zeile der Modus-Auswahl die Modus-id ("" = Überschrift)
var _split: BoxContainer          # Querformat: links Spielmodi, rechts Terminal/Setup bzw. Aufgaben
var _left: VBoxContainer          # linke Spalte (Querformat am Handy: auch Einstellungen + Start)
var _menu_v: VBoxContainer
var _bottom_row: GridContainer   # Einstellungen, Setup-Editor, Erfolge, Rangliste (schmal: 2 × 2)
var _comp_box: VBoxContainer     # Competition: Terminal + Feature-Setup
var _train_box: VBoxContainer    # Spielmodi: Aufgaben
var _task_select: SelectBox
var _task_info: Label
var _dim: ColorRect
var _ingame := false             # nur das Einstellungs-Fenster über dem pausierten Spiel (ohne Menü und Kamera)
var _settings: PanelContainer
var _browser: PanelContainer
var _browser_grid: VBoxContainer
var _detail: PanelContainer
var _achieve: PanelContainer      # geheime Erfolge (Liste mit Achievements.SLOTS Einträgen)
var _achieve_list: VBoxContainer
var _achieve_count: Label
var leaderboard: Leaderboard      # Online-Rangliste (von main.gd gesetzt, vor build)
var _rank_pop: PanelContainer     # Rangliste der gewählten Challenge bzw. Competition
var _mini: MiniRank               # kurze Rangliste zur Auswahl rechts unten (nur wenn Platz ist)
var _mini_room := false
var _mini_req := 0
var _rank_kind: SelectBox        # Rangliste, Stufe 1: Competition / Challenge
var _rank_group: SelectBox       # Stufe 2: Rundenlänge (Competition) bzw. Modus (Challenge)
var _rank_select: SelectBox      # Stufe 3: Disziplin (Terminal · Setup bzw. Challenge)
var _rank_all: Array = []         # alle Disziplinen mit Einträgen: {kind, gkey, glabel, label, e}
var _rank_kinds: Array = []       # je Zeile von _rank_kind die Art ("comp"/"ch")
var _rank_groups: Array = []      # je Zeile von _rank_group der Gruppen-Schlüssel
var _rank_entries: Array = []     # je Zeile von _rank_select {mode, task} bzw. {sec, terminal, setup}
var _rank_list: VBoxContainer
var _rank_info: Label
var _rank_name: LineEdit
var _rank_msg: Label
var _rank_vis: Button             # Schalter „In der Rangliste erscheinen“ (An/Aus)
var _rank_name_row: HBoxContainer
var _rank_req := 0                # laufende Abfrage (ältere Antworten verwerfen)
var _rank_board := {}
var _cur_mode := Training.COMPETITION
var _cur_task := 0
var _detail_title: Label
var _detail_text: Label
var _preview: FeaturePreview
var _syncers: Array[Callable] = []
var _shuffle_btn: Button         # nächstes Szenario (auch Z / Touchpad, Aktion "shuffle")
var _tab_buttons: Array[Button] = []
var _lang_row: Control
var _font: Font
var _k := 1.0

# Kamera im Hintergrund
var _cam: Camera3D
var _orbit := 0.0
var _user_phi := 0.0              # Gamepad rechter Stick: eigener Schwenk (rad), Höhe (m), Abstand (m)
var _user_h := 0.0
var _user_r := 0.0
var _user_idle := 99.0            # s seit der letzten Stick-Bewegung
const USER_HOLD := 4.0            # s: so lange bleibt die Kamera nach dem Loslassen stehen
var _focus := Vector3.ZERO
var _focus_goal := Vector3.ZERO
var _radius := 170.0
var _radius_goal := 170.0
var _basis := Basis.IDENTITY     # Ausrichtung der gewählten Anlage (für die Seeseite)

# Katalog aller Features/Hacks (beim ersten Öffnen aufgebaut)
var _catalog: Array = []         # [{name, hack: Array[FeaturePart], cable, where: Array[String], standard}]
var _catalog_sets: Array[FeatureSet] = []


func _init() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS


## terminals: z. B. ["T2", "T1"] mit Anzeigenamen; setup_names: Namen aus setups/index.json
func build(terminals: Array, terminal_names: Array, setup_names: Array) -> void:
	_terminals = terminals
	_terminal_names = terminal_names
	_setup_names = setup_names
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Segoe UI", "Roboto", "Helvetica Neue", "Arial"])
	sf.font_weight = 700
	_font = sf

	_cam = Camera3D.new()
	_cam.fov = 50.0
	_cam.far = 3000.0
	add_child(_cam)

	_ui = Control.new()
	_ui.theme = _make_theme()
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)

	# links oben: Titel und Ergebnis der letzten Runde
	var tb := VBoxContainer.new()
	tb.add_theme_constant_override("separation", 0)
	tb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(tb)
	_title_box = tb
	var t := _label(tr("WAKE THE HACK"), 44)
	t.add_theme_constant_override("outline_size", 10)
	tb.add_child(t)
	var place := _label(tr("Wakeport Raunheim"), 20, Color(1, 1, 1, 0.85))
	tb.add_child(place)
	# Szenario (Datum, Uhrzeit, Wetter; jeder Start würfelt eins aus)
	var scene_l := _label("", 18, Color(1, 1, 1, 0.7))
	tb.add_child(scene_l)
	if weather:
		var upd := func() -> void:
			var n := weather.scenario_name()
			scene_l.text = (tr("„%s“") % tr(n) + "   " if n != "" else "") + "%s, %s" % [weather.date_text(), weather.time_text()]
		weather.changed.connect(upd)
		upd.call()
	_result = _label("", 24, SEL)
	tb.add_child(_result)

	# Menü
	_menu = _panel()
	_ui.add_child(_menu)
	# kurze Rangliste zur gewählten Disziplin rechts unten (nur wenn neben dem Menü Platz ist)
	_mini = MiniRank.new()
	_ui.add_child(_mini)
	settings.changed.connect(func(k: String) -> void:
		if k in ["mode", "speed", "rope", "grip"]:
			_refresh_mini())
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 10)
	_menu.add_child(mv)
	# Querformat zwei Spalten (links Spielmodus, rechts Auswahl), hochkant untereinander
	_split = BoxContainer.new()
	_split.add_theme_constant_override("separation", 18)
	mv.add_child(_split)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 0.8
	_split.add_child(left)
	_left = left
	_menu_v = mv
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_split.add_child(right)
	# Spielmodus: Competition, darunter die Community Challenges (Wenden, Kicker, Slider …)
	left.add_child(_small(tr("SPIELMODUS")))
	_mode_select = _select(20)
	for m: Dictionary in Training.MODES:
		_mode_ids.append(m["id"])
		_mode_select.add_item(tr(m["name"]))
		if m["id"] == Training.COMPETITION:
			_mode_ids.append("")
			_mode_select.add_header(tr("COMMUNITY CHALLENGE"))
	_mode_select.item_selected.connect(func(i: int) -> void: mode_chosen.emit(_mode_ids[i]))
	left.add_child(_mode_select)
	# Szenario (Datum, Uhrzeit, Wetter): Standard Zufällig = nach jedem Spiel ein neues
	if weather and settings:
		left.add_child(_small(tr("SZENARIO")))
		var scenes := Weather.regular()
		var ss := _select(18)
		ss.add_item(tr("Zufällig"))
		for sc: Dictionary in scenes:
			ss.add_item(tr(sc["name"]))
		ss.item_selected.connect(func(i: int) -> void:
			if i == 0:
				settings.set_v("scenario", "")
				weather.set_scenario(Weather.random_scenario(weather.scenario))
			else:
				settings.set_v("scenario", scenes[i - 1]["id"])
				weather.set_scenario(scenes[i - 1]["id"]))
		ss.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# Weiter: alle Szenarien der Reihe nach (wie in der Liste gewählt)
		var shuffle := _button("", 18)
		shuffle.tooltip_text = tr("Nächstes Szenario  (Z, Gamepad: Touchpad)")
		shuffle.custom_minimum_size = Vector2(56, 0)
		shuffle.draw.connect(func() -> void: _draw_next(shuffle))
		shuffle.pressed.connect(func() -> void:
			var id := weather.next_scenario()
			settings.set_v("scenario", id)
			ss.select(scenes.find_custom(func(sc: Dictionary) -> bool: return sc["id"] == id) + 1)
			weather.set_scenario(id))
		_shuffle_btn = shuffle
		var srow := HBoxContainer.new()
		srow.add_theme_constant_override("separation", 8)
		srow.add_child(ss)
		srow.add_child(shuffle)
		left.add_child(srow)
		_syncers.append(func() -> void:
			var cur := str(settings.get_v("scenario"))
			var si := 0
			for k in scenes.size():
				if scenes[k]["id"] == cur:
					si = k + 1
			ss.select(si))
	_comp_box = VBoxContainer.new()
	_comp_box.add_theme_constant_override("separation", 6)
	right.add_child(_comp_box)
	_train_box = VBoxContainer.new()
	_train_box.add_theme_constant_override("separation", 6)
	_train_box.visible = false
	right.add_child(_train_box)
	_train_box.add_child(_small(tr("CHALLENGE")))
	_task_select = _select(18)
	_task_select.item_selected.connect(func(i: int) -> void: task_chosen.emit(i))
	_train_box.add_child(_task_select)
	_task_info = _label("", 16, Color(1, 1, 1, 0.85))
	_task_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_task_info.custom_minimum_size = Vector2(100, 0)
	_train_box.add_child(_task_info)
	_comp_box.add_child(_small(tr("TERMINAL")))
	_term_select = _select(20)
	for n: String in terminal_names:
		_term_select.add_item(tr(n))
	_term_select.item_selected.connect(func(i: int) -> void: terminal_chosen.emit(_terminals[i]))
	_comp_box.add_child(_term_select)
	_comp_box.add_child(_small(tr("FEATURE-SETUP")))
	_setup_select = _select(18)
	_setup_select.item_selected.connect(func(i: int) -> void: setup_chosen.emit(i))
	_comp_box.add_child(_setup_select)
	set_setup_names(setup_names)
	var row := GridContainer.new()
	row.columns = 4
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	mv.add_child(row)
	_bottom_row = row
	var eb := _button(tr("Einstellungen"), 20)
	eb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	eb.pressed.connect(func() -> void: _show_popup(_settings))
	row.add_child(eb)
	var ed := _button(tr("Setup-Editor"), 20)
	ed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ed.pressed.connect(open_editor)
	row.add_child(ed)
	var ab := _button(tr("Erfolge"), 20)
	ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ab.pressed.connect(_open_achievements)
	row.add_child(ab)
	var rb := _button(tr("Rangliste"), 20)
	rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rb.pressed.connect(_open_ranking)
	row.add_child(rb)
	_start_btn = _button(tr("SPIEL STARTEN"), 30, true)
	_start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_btn.size_flags_stretch_ratio = 2.4
	_start_btn.pressed.connect(func() -> void: start_pressed.emit())
	# Strand erkunden: eigener Einstieg neben dem Start, Text darf zweizeilig umbrechen
	_beach_btn = _button(tr("STRAND ERKUNDEN"), 20, true, SAND)
	_beach_btn.autowrap_mode = TextServer.AUTOWRAP_WORD
	for st: String in ["normal", "hover", "pressed"]:       # zwei Zeilen, ohne die Reihe höher zu machen
		var bx := _beach_btn.get_theme_stylebox(st) as StyleBoxFlat
		bx.content_margin_left = 8
		bx.content_margin_right = 8
		bx.content_margin_top = 4
		bx.content_margin_bottom = 4
	_beach_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_beach_btn.pressed.connect(func() -> void: beach_pressed.emit())
	_start_row = HBoxContainer.new()
	_start_row.add_theme_constant_override("separation", 8)
	_start_row.add_child(_start_btn)
	_start_row.add_child(_beach_btn)
	mv.add_child(_start_row)
	_kofi_btn = Button.new()
	_kofi_btn.text = tr("Kostenlos & Open Source – spendier mir einen Kaffee")
	_kofi_btn.flat = true
	_kofi_btn.focus_mode = Control.FOCUS_NONE
	_kofi_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_kofi_btn.add_theme_font_size_override("font_size", 15)
	_kofi_btn.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	_kofi_btn.add_theme_color_override("font_hover_color", Hud.ACCENT)
	_kofi_btn.pressed.connect(func() -> void:
		Analytics.count("kofi")
		OS.shell_open(KOFI_URL))
	mv.add_child(_kofi_btn)

	# Popups über abgedunkeltem Hintergrund
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.5)
	_dim.visible = false
	_dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			_close_popups())
	_ui.add_child(_dim)
	_build_settings()
	_build_browser()
	_build_detail()
	_build_achievements()
	_build_ranking()
	_editor = SetupEditor.new()
	_editor.host = self
	_editor.visible = false
	_ui.add_child(_editor)
	_editor.build()
	_editor.saved.connect(func(id: String, play: bool) -> void: setups_changed.emit(id, play))
	_editor.plants_saved.connect(func() -> void: plants_changed.emit())
	_editor.closed.connect(func() -> void: get_viewport().disable_3d = false)
	# Tastatur/Gamepad (MenuNav): Menü mit Fokus anfangs auf Start; der Editor bedient sich selbst
	MenuNav.add_scope(_menu, 0, _start_btn)
	MenuNav.add_scope(_editor, 15, null, true)


## Spielmodus und Challenge anzeigen (Auswahl mit Pokalen, kurzes Ziel).
func refresh_mode(mode_id: String, task_idx: int) -> void:
	_cur_mode = mode_id
	_cur_task = task_idx
	_mode_select.select(_mode_ids.find(mode_id))
	var comp := mode_id == Training.COMPETITION
	_comp_box.visible = comp
	_train_box.visible = not comp
	_start_btn.text = tr("SPIEL STARTEN") if comp else tr("CHALLENGE STARTEN")
	if not comp:
		var list := Training.tasks(mode_id)
		_task_select.clear()
		for i in list.size():
			var t: Dictionary = list[i]
			_task_select.add_item("%d  %s" % [i + 1, tr(t["name"])],
				Trophy.texture(clampi(int(Training.best(mode_id, t["id"])[0]), 0, 3)))
		_task_select.select(clampi(task_idx, 0, list.size() - 1))
		var t: Dictionary = list[clampi(task_idx, 0, list.size() - 1)]
		var best := Training.best(mode_id, t["id"])
		var line := Training.text(t, "goal", settings != null and bool(settings.values["goofy"]))
		if not is_nan(float(best[1])):
			line += "\n" + tr("Bestwert: %s") % Training.format_value(t, best[1])
		_task_info.text = line
	_layout()
	_refresh_mini()


## Auswahl der Feature-Setups (neu füllen, z. B. nach Speichern im Setup-Editor).
func set_setup_names(setup_names: Array) -> void:
	_setup_names = setup_names
	_setup_select.clear()
	for n: String in setup_names:
		_setup_select.add_item(Loc.setup_name(n, true))     # ohne "(Datum ?)"
	_setup_select.select(clampi(_setup_idx, 0, setup_names.size() - 1))
	if is_inside_tree():
		_layout()


## Setup-Editor öffnen (Ausgangspunkt: das gewählte Setup). Die Szene dahinter wird so lange
## nicht gerendert.
func open_editor() -> void:
	_close_popups()
	Analytics.count("editor")
	var list := FeatureSet.list_setups()
	_editor.open(list[clampi(_setup_idx, 0, list.size() - 1)], _terminal)
	get_viewport().disable_3d = true


func editor_open() -> bool:
	return _editor != null and _editor.visible


func _ready() -> void:
	get_viewport().size_changed.connect(_layout)
	_layout()


# ---------------------------------------------------------------- Stil

func _make_theme() -> Theme:
	var th := Theme.new()
	th.default_font = _font
	th.default_font_size = 20
	var normal := _box(Color(0.12, 0.15, 0.18), 12)
	var hover := _box(Color(0.2, 0.24, 0.28), 12)
	var down := _box(Color(Hud.ACCENT, 0.85), 12)
	th.set_stylebox("normal", "Button", normal)
	th.set_stylebox("focus", "Button", MenuNav.focus_box())    # Tastatur/Gamepad: weißer Rahmen
	th.set_stylebox("focus", "HSlider", MenuNav.focus_box(6))
	th.set_stylebox("focus", "LineEdit", MenuNav.focus_box(6))
	th.set_stylebox("hover", "Button", hover)
	th.set_stylebox("pressed", "Button", down)
	th.set_stylebox("hover_pressed", "Button", down)
	th.set_color("font_color", "Button", Color.WHITE)
	th.set_color("font_pressed_color", "Button", Color(0.05, 0.08, 0.05))
	th.set_color("font_hover_pressed_color", "Button", Color(0.05, 0.08, 0.05))
	th.set_color("font_hover_color", "Button", Color.WHITE)
	th.set_color("font_focus_color", "Button", Color.WHITE)
	th.set_stylebox("panel", "PanelContainer", _box(Color(0.05, 0.07, 0.09, 0.82), 16, 18))
	# Schieber: dicke Spur, großer Griff (gut mit dem Finger)
	var track := _box(Color(1, 1, 1, 0.15), 6)
	track.content_margin_top = 6
	track.content_margin_bottom = 6
	th.set_stylebox("slider", "HSlider", track)
	var fill := _box(Color(Hud.ACCENT, 0.8), 6)
	fill.content_margin_top = 6
	fill.content_margin_bottom = 6
	th.set_stylebox("grabber_area", "HSlider", fill)
	th.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var grab := _knob(Color.WHITE)
	th.set_icon("grabber", "HSlider", grab)
	th.set_icon("grabber_highlight", "HSlider", _knob(Hud.ACCENT.lightened(0.4)))
	th.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	return th


## Weiter-Symbol: Dreieck und Strich (gezeichnet, Symbole fehlen in der Web-Schrift).
func _draw_next(b: Button) -> void:
	var c := b.size * 0.5
	var w := minf(b.size.x, b.size.y) * 0.24
	b.draw_colored_polygon(PackedVector2Array([c + Vector2(-w * 0.9, -w), c + Vector2(w * 0.6, 0.0), c + Vector2(-w * 0.9, w)]), Color.WHITE)
	b.draw_line(c + Vector2(w * 0.85, -w), c + Vector2(w * 0.85, w), Color.WHITE, maxf(2.0, w * 0.3), true)


func _box(c: Color, r: int, margin := 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(r)
	sb.border_width_bottom = 3
	sb.border_color = Hud.ACCENT
	sb.content_margin_left = margin + 4
	sb.content_margin_right = margin + 4
	sb.content_margin_top = margin
	sb.content_margin_bottom = margin
	return sb


func _knob(c: Color) -> ImageTexture:
	var n := 36
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length()
			img.set_pixel(x, y, Color(c, clampf(n * 0.5 - d, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	return p


func _button(text: String, size: int, primary := false, color := Hud.ACCENT) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.custom_minimum_size = Vector2(0, 48)
	b.focus_mode = Control.FOCUS_NONE
	if primary:
		var sb := _box(color, 14)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", _box(color.lightened(0.15), 14))
		b.add_theme_stylebox_override("pressed", _box(color.darkened(0.2), 14))
		for st: String in ["normal", "hover", "pressed"]:
			(b.get_theme_stylebox(st) as StyleBoxFlat).border_color = color
		b.add_theme_color_override("font_color", Color(0.04, 0.07, 0.03))
		b.add_theme_color_override("font_hover_color", Color(0.04, 0.07, 0.03))
	return b


## Auswahlbox (Liste öffnet über der Oberfläche, am Handy mit großen Zeilen).
func _select(size: int) -> SelectBox:
	var sb := SelectBox.new()
	sb.font_size = size
	sb.host = _ui
	return sb


func _label(text: String, size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _small(text: String) -> Label:
	return _label(text, 15, Color(1, 1, 1, 0.6))


# ---------------------------------------------------------------- Layout

## Alles in "Einheiten" bauen und als Ganzes skalieren: auf dem Handy werden Tasten und
## Schrift so groß wie nötig, im Hochformat steht das Menü unten statt links.
func _layout() -> void:
	if _ui == null or not is_inside_tree():
		return
	var vp := get_viewport().get_visible_rect().size
	# Handy: größer (Fingerbreite), dafür weniger Platz
	var short := BASE_SHORT * (0.7 if mobile else 1.0)
	var long := BASE_LONG * (0.7 if mobile else 1.0)
	_k = clampf(minf(minf(vp.x, vp.y) / short, maxf(vp.x, vp.y) / long), 0.4, 4.0)
	if not mobile:
		_k = minf(_k, Hud.desktop_ui_max())       # Desktop: große Auflösung = mehr Hintergrund, nicht größeres Menü
	var size := vp / _k
	_ui.scale = Vector2(_k, _k)
	_ui.size = size
	_ui.position = Vector2.ZERO
	var m := 20.0
	var portrait := size.x < 760.0
	_title_box.position = Vector2(m, m)
	_title_box.size = Vector2(size.x - 2.0 * m, 0)
	var w := size.x - 2.0 * m if portrait else clampf(size.x * 0.6, 640.0, 860.0)
	var low := not portrait and size.y < 620.0        # Handy quer: breiteres, flacheres Menü
	if low:
		w = minf(size.x * 0.66, 860.0)
	_menu.custom_minimum_size = Vector2(w, 0)
	_menu.size = Vector2(w, 0)
	_split.vertical = portrait
	# Handy quer (flach): Einstellungen/Editor und Start in die linke Spalte, sonst zu hoch
	var host: VBoxContainer = _left if low else _menu_v
	for c: Control in [_bottom_row, _start_row, _kofi_btn]:
		if c.get_parent() != host:
			c.reparent(host)
	_start_row.custom_minimum_size.y = 56 if low else 72
	_start_btn.add_theme_font_size_override("font_size", 20 if low else (22 if portrait else 30))
	var bfs := 15 if low else (17 if portrait else 20)
	_beach_btn.add_theme_font_size_override("font_size", bfs)
	var bw := 0.0                       # so breit, dass das längste Wort (je Sprache) in eine Zeile passt
	for word: String in _beach_btn.text.split(" "):
		bw = maxf(bw, _beach_btn.get_theme_font("font").get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, bfs).x)
	_beach_btn.custom_minimum_size.x = ceilf(bw) + 24.0
	_bottom_row.columns = 2 if portrait or low else 4
	await get_tree().process_frame
	var h := _menu.get_combined_minimum_size().y
	_menu.size = Vector2(w, h)
	if portrait:
		_menu.position = Vector2(m, size.y - m - h)
	else:
		_menu.position = Vector2(m, maxf(size.y - m - h, 110.0))
	_place_mini(size, m)
	_dim.position = Vector2.ZERO
	_dim.size = size
	for p: PanelContainer in [_settings, _browser, _detail, _achieve, _rank_pop]:
		_fit_popup(p, size)
	_editor.layout(size, _k)


## Mini-Rangliste rechts unten, bündig mit der Unterkante des Menüs – nur wenn rechts daneben Platz ist
## (das Menü wird dafür nie kleiner; hochkant am Handy also nie).
func _place_mini(size: Vector2, m: float) -> void:
	if _mini == null:
		return
	_mini.reset_size()
	var sz := _mini.get_combined_minimum_size()
	var free_x := size.x - m - (_menu.position.x + _menu.size.x) - 24.0
	_mini_room = _menu.visible and not _ingame and free_x >= sz.x and size.y - 2.0 * m >= sz.y
	_mini.modulate.a = 1.0 if _mini_room else 0.0
	_mini.position = Vector2(size.x - m - sz.x, _menu.position.y + _menu.size.y - sz.y)


## Mini-Rangliste zur Auswahl auf der Startseite (Competition: Rundenlänge, Terminal, Setup; Challenge) laden,
## bzw. den Hinweis, warum dort keine Rangliste gilt.
func _refresh_mini() -> void:
	if _mini == null or leaderboard == null or not leaderboard.enabled():
		return
	var b := {}
	var why: Array
	if _cur_mode == Training.COMPETITION:
		var list := FeatureSet.list_setups()
		var st: Dictionary = list[clampi(_setup_idx, 0, list.size() - 1)]
		var sec := int(settings.get_v("mode"))
		why = leaderboard.why_not(settings, false, sec, st)
		if why[0] == "":
			b = leaderboard.competition_board(sec, _terminal, st, _terminal_name(_terminal))
	else:
		var tasks := Training.tasks(_cur_mode)
		if tasks.is_empty():
			return
		why = leaderboard.why_not(settings, true)
		if why[0] == "":
			b = leaderboard.challenge_board(_cur_mode, tasks[clampi(_cur_task, 0, tasks.size() - 1)])
	_mini_req += 1
	var req := _mini_req
	if b.is_empty():
		_mini.set_blocked(why)
	else:
		_mini.show_self = leaderboard.participating()
		var r := await leaderboard.top(b, 50)
		if req != _mini_req:
			return
		_mini.set_data(b, r)
	_place_mini(_ui.size, 20.0)


func _fit_popup(p: PanelContainer, size: Vector2) -> void:
	var w := minf(size.x - 32.0, 760.0)
	var h := minf(size.y - 32.0, 640.0)
	if p == _settings:                          # Einstellungen breiter und höher: Platz für die Fahrer-Vorschau
		w = minf(size.x - 32.0, 1120.0)
		h = minf(size.y - 32.0, 860.0)
	if p == _rank_pop:                          # Rangliste: ganzer Bildschirm (Rand 16), damit die Liste Platz hat
		w = size.x - 32.0
		h = size.y - 32.0
	p.custom_minimum_size = Vector2(w, 0)
	p.size = Vector2(w, h)
	p.position = (size - Vector2(w, h)) * 0.5


# ---------------------------------------------------------------- Popups

func _popup_frame(title: String) -> Array:
	var p := _panel()
	p.add_theme_stylebox_override("panel", _box(Color(0.06, 0.08, 0.1, 0.97), 16, 18))
	p.visible = false
	_ui.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var l := _label(title, 28, SEL)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(l)
	var x := _button("", 24)
	x.custom_minimum_size = Vector2(56, 52)
	# Kreuz selbst zeichnen: das Zeichen ✕ fehlt in der Web-Schrift (Taste war im Browser leer)
	x.draw.connect(func() -> void:
		var c := x.size * 0.5
		var r := minf(x.size.x, x.size.y) * 0.2
		for d: Vector2 in [Vector2(1, 1), Vector2(1, -1)]:
			x.draw_line(c - d * r, c + d * r, Color.WHITE, 3.0, true))
	x.set_meta("nav_close", true)                # Fokus beim Öffnen nicht aufs Schließen
	MenuNav.add_scope(p, 10)
	x.pressed.connect(_close_popups)
	head.add_child(x)
	return [p, v, l]


func _show_popup(p: PanelContainer) -> void:
	for q: PanelContainer in [_settings, _browser, _detail, _achieve, _rank_pop]:
		q.visible = q == p
	_dim.visible = true


func _close_popups() -> void:
	if _detail.visible and _detail.get_meta("from_browser", false):
		_show_popup(_browser)
		return
	for q: PanelContainer in [_settings, _browser, _detail, _achieve, _rank_pop]:
		q.visible = false
	_dim.visible = false
	if _ingame:
		_ingame = false
		if _lang_row:
			_lang_row.visible = true
		visible = false
		_menu.visible = true
		_title_box.visible = true
		ingame_closed.emit()


## Im Spiel (pausiert): nur die Einstellungen zeigen, ohne Startseiten-Menü und ohne eigene Kamera.
func open_settings_ingame() -> void:
	_ingame = true
	if _lang_row:
		_lang_row.visible = false
	_menu.visible = false
	_title_box.visible = false
	visible = true
	_layout()
	_show_popup(_settings)


func _popup_open() -> bool:
	return _dim.visible


## Einstellungen in fünf Reitern: Spiel, Fahrer, Welt, Technik, Musik. Alles außer Wetter/Uhrzeit
## landet in GameSettings (gespeichert); main.gd wendet die Werte an.
func _build_settings() -> void:
	var f := _popup_frame(tr("EINSTELLUNGEN"))
	_settings = f[0]
	var v: VBoxContainer = f[1]
	var tabs := HFlowContainer.new()             # hochkant: Reiter brechen in eine zweite Zeile um
	tabs.add_theme_constant_override("h_separation", 6)
	tabs.add_theme_constant_override("v_separation", 6)
	v.add_child(tabs)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var holder := VBoxContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(holder)
	var tg := ButtonGroup.new()
	var pages: Array[VBoxContainer] = []
	for title: String in [tr("Spiel"), tr("Fahrer"), tr("Welt"), tr("Technik"), tr("Wasser"), tr("Musik")]:
		var page := VBoxContainer.new()
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.add_theme_constant_override("separation", 10)
		holder.add_child(page)
		pages.append(page)
		var b := _button(title, 14 if mobile else 19)
		b.toggle_mode = true
		b.button_group = tg
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := pages.size() - 1
		b.pressed.connect(func() -> void:
			for i in pages.size():
				pages[i].visible = i == idx
			scroll.scroll_vertical = 0)
		tabs.add_child(b)
		_tab_buttons.append(b)
		if idx == 0:
			b.button_pressed = true
		else:
			page.visible = false
	if settings:
		_page_game(pages[0])
		_page_rider(pages[1])
	_page_world(pages[2])
	if settings:
		_page_tech(pages[3])
	if settings:
		_page_water(pages[4])
	if settings and music:
		_page_music(pages[5])
	var ok := _button(tr("FERTIG"), 24, true)
	ok.pressed.connect(_close_popups)
	v.add_child(ok)
	sync_settings()


func _page_game(p: VBoxContainer) -> void:
	# Sprache: Namen je in der eigenen Sprache; Wechsel baut das Spiel neu auf (main.gd)
	var langs: Array = [tr("Automatisch (System)")]
	var codes: Array = [""]
	for l: Array in Loc.LANGS:
		langs.append(l[1])
		codes.append(l[0])
	_opt_row(p, tr("SPRACHE") + ("" if Loc.current() == "en" else "   ·   LANGUAGE"), langs, "lang", codes)
	_lang_row = p.get_child(p.get_child_count() - 1)      # im Spiel ausgeblendet (Wechsel baut alles neu auf)
	var modes: Array = []
	var secs: Array = []
	for m: Array in GameSettings.MODES:
		secs.append(m[0])
		modes.append(tr(m[1]))
	_opt_row(p, tr("COMPETITION: RUNDENLÄNGE"), modes, "mode", secs)
	p.add_child(_small(tr("HILFEN   (je ausgeschaltete Hilfe +15 % auf alle Tricks)")))
	_opt_row(p, tr("Auf dem Slider einloggen"), [tr("An"), tr("Aus")], "assist_lock", [true, false])
	_opt_row(p, tr("Überschlag dreht von selbst zu Ende"), [tr("An"), tr("Aus")], "assist_flip", [true, false])
	_opt_row(p, tr("SEILZUG-GRENZE   (zu viel Zug reißt die Handle aus der Hand; im Spiel G; Aus = keine Rangliste)"),
		[tr("An"), tr("Aus")], "grip", [1, 3])


func _page_rider(page: VBoxContainer) -> void:
	# Vorschau des Fahrers rechts neben den Auswahlboxen (Handy: darüber), aktualisiert bei jeder Änderung
	var preview := RiderPreview.new()
	preview.settings = settings
	settings.changed.connect(func(_k: String) -> void: preview.refresh())
	settings.costume_changed.connect(func() -> void:
		preview.refresh()
		sync_settings())
	var p := VBoxContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_constant_override("separation", 10)
	if mobile:
		preview.custom_minimum_size = Vector2(0, 440)
		page.add_child(preview)
		page.add_child(p)
	else:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		page.add_child(row)
		row.add_child(p)
		# groß: etwa so breit wie die Auswahl daneben, mindestens 620 hoch (war 250 × 420, viel zu klein)
		preview.custom_minimum_size = Vector2(360, 540)
		preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		preview.size_flags_stretch_ratio = 0.85
		preview.size_flags_vertical = Control.SIZE_FILL
		row.add_child(preview)
	var boards: Array = []
	for i in BoardLibrary.count():
		boards.append(tr(BoardLibrary.design(i)["name"]))
	_opt_row(p, tr("BRETT"), boards, "board")
	_opt_row(p, tr("STANCE   (Regular: links vorne)"), [tr("Regular"), tr("Goofy")], "goofy", [false, true])
	var locked := _small(tr("Nikolaus-Session: Das Kostüm bleibt an. Beim nächsten Szenario trägst du wieder deine Kleidung."))
	locked.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	locked.add_theme_color_override("font_color", Hud.ACCENT)
	p.add_child(locked)
	_syncers.append(func() -> void: locked.visible = settings.costume)
	var helmets: Array = []
	for d: Dictionary in Helmet.DESIGNS:
		helmets.append([d["left"], d["right"]])
	_swatch_row(p, tr("HELM"), helmets, "helmet", HELMET_NAMES)
	_swatch_row(p, tr("BINDUNG"), [[Color(0.35, 0.38, 0.22), Color(0.95, 0.45, 0.1)],
		[Color(0.07, 0.07, 0.075), Color(0.07, 0.07, 0.075)]], "boots", BOOT_NAMES)
	var vests: Array = []
	for i in RiderLook.VEST_DESIGNS.size():
		vests.append(RiderLook.vest_swatch(i))
	_swatch_row(p, tr("WESTE"), vests, "vest", VEST_NAMES)
	var pants: Array = []
	for i in GameSettings.PANTS:
		pants.append(RiderLook.pants_swatch(i))
	_swatch_row(p, tr("HOSE"), pants, "pants", PANTS_NAMES)
	var tops: Array = []
	for i in GameSettings.TOPS:
		tops.append(RiderLook.top_swatch(i))
	_swatch_row(p, tr("OBERTEIL"), tops, "top", TOP_NAMES)


func _page_world(p: VBoxContainer) -> void:
	if weather:
		# Szenario wählt man auf der Startseite; hier das Wetter von Hand (gilt bis zum Neustart)
		var ws := _select(18)
		for n: String in weather.preset_names():
			ws.add_item(tr(n))
		ws.item_selected.connect(func(i: int) -> void: weather.set_preset(i))
		_row(p, tr("WETTER   (von Hand, bis zum Neustart; Szenario auf der Startseite)")).add_child(ws)
		var date_l := _small(tr("DATUM"))
		var day_s := _slider(1.0, 365.0, 1.0)
		_row(p, "", date_l).add_child(day_s)
		day_s.value_changed.connect(func(val: float) -> void:
			if int(val) != weather.day:
				weather.set_day(int(val)))
		var time_l := _small(tr("UHRZEIT"))
		var hour_s := _slider(0.0, 24.0, 0.25)
		_row(p, "", time_l).add_child(hour_s)
		hour_s.value_changed.connect(func(val: float) -> void:
			if absf(val - weather.hour) > 0.01:
				weather.set_hour(val))
		var now := _button(tr("Jetzt  (live)"), 18)
		now.tooltip_text = tr("Heute, aktuelle Uhrzeit und Wetter am See")
		now.pressed.connect(weather.set_now)
		p.add_child(now)
		var update := func() -> void:
			ws.select(weather.preset)
			day_s.set_value_no_signal(weather.day)
			hour_s.set_value_no_signal(weather.hour)
			date_l.text = tr("DATUM") + "   " + weather.date_text()
			time_l.text = tr("UHRZEIT") + "   " + weather.time_text() + ("   (live)" if weather.live else "")
		weather.changed.connect(update)
		update.call()
	if settings == null:
		return
	p.add_child(_label("", 4))
	_slider_row(p, tr("SEILLÄNGE"), "rope", ROPE_MIN, ROPE_MAX, 0.5, func(x: float) -> String: return "%.1f m" % x)
	_slider_row(p, tr("ANLAGEN-TEMPO"), "speed", SPEED_MIN, SPEED_MAX, 1.0, func(x: float) -> String: return tr("%d km/h") % roundi(x))
	var std := _button(tr("Seil und Tempo: Standard  (16 m, 30 km/h)"), 17)
	std.pressed.connect(func() -> void:
		settings.set_v("rope", Rider.ROPE_LENGTH)
		settings.set_v("speed", 30.0)
		sync_settings())
	p.add_child(std)
	_opt_row(p, tr("FLUGZEUGE"), [tr("Aus"), tr("Normal"), tr("Rush Hour")], "planes", [0, 1, 2])
	_opt_row(p, tr("FAHRER AUF DER ANDEREN ANLAGE"), [tr("An"), tr("Aus")], "npc", [true, false])
	_opt_row(p, tr("HOLZ AM STRAND"), [tr("Verwittert"), tr("Neu")], "wood", [0, 1])
	_opt_row(p, tr("BÄUME"), [tr("Neu"), tr("Klassisch")], "trees", [0, 1])
	_opt_row(p, tr("CHALLENGE: FILMTEAM"), [tr("Zufall"), tr("Boot"), tr("Drohne"), tr("Aus")], "film", [0, 1, 2, 3])


func _page_tech(p: VBoxContainer) -> void:
	_quality_row(p)
	var pct := func(x: float) -> String: return "%d %%" % roundi(x * 100.0)
	_slider_row(p, tr("LAUTSTÄRKE EFFEKTE"), "vol_fx", 0.0, 1.0, 0.05, pct)
	_slider_row(p, tr("LAUTSTÄRKE JUBEL"), "vol_cheer", 0.0, 1.0, 0.05, pct)
	_slider_row(p, tr("LAUTSTÄRKE FLUGZEUGE"), "vol_planes", 0.0, 1.0, 0.05, pct)
	_opt_row(p, tr("KAMERA"), [tr("Verfolger"), tr("Orbit"), tr("Ufer")], "cam_mode", [0, 1, 2])
	_slider_row(p, tr("KAMERA-ABSTAND"), "cam_dist", 4.0, 14.0, 0.5, func(x: float) -> String: return "%.1f m" % x)
	if mobile:
		_opt_row(p, tr("LENKUNG"), [tr("Gyro (Handy neigen)"), tr("Tasten (Steuerkreuz)")], "steer", [0, 1])
		_opt_row(p, tr("NEIGUNG ZUM LENKEN"), [tr("Wenig empfindlich"), tr("Mittel"), tr("Sehr empfindlich")], "tilt", [0, 1, 2])
		_opt_row(p, tr("NEIGUNG UMKEHREN"), [tr("Nein"), tr("Ja")], "tilt_invert", [false, true])


## Wasser-Effekte einzeln an/aus (zum Ausprobieren). Wirkt sofort, auch im Hintergrund der Startseite.
func _page_water(p: VBoxContainer) -> void:
	var info := _label(tr("Die Grafikstufe stellt alle Wasser-Effekte passend ein. Einzelne Effekte lassen sich hier "
		+ "an- und ausschalten (wirkt sofort) – weicht etwas von der Stufe ab, steht die Grafik auf „Custom“."), 16, Color(1, 1, 1, 0.8))
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(info)
	_quality_row(p)
	var onoff := [tr("An"), tr("Aus")]
	_opt_row(p, tr("WASSERFARBE"), [tr("Je nach Szenario"), tr("Seeblau"), tr("Türkis  (bisher)")], "w_color", [2, 1, 0])
	_opt_row(p, tr("OBERFLÄCHENSTRUKTUR   (gleitende Kräuselung statt Sinus)"), onoff, "w_detail", [true, false])
	_opt_row(p, tr("SPIEGELUNG JE NACH BLICKWINKEL   (flach: Himmel, von oben: ins Wasser)"), onoff, "w_fresnel", [true, false])
	_opt_row(p, tr("SONNENGLITZERN"), onoff, "w_glitter", [true, false])
	_opt_row(p, tr("LICHT DURCH DIE WELLENKÄMME"), onoff, "w_crest", [true, false])
	_opt_row(p, tr("SCHAUM MIT STRUKTUR   (fleckig, reißt auf)"), onoff, "w_foam", [true, false])
	_opt_row(p, tr("SPITZE WELLEN   (auch für die Physik)"), onoff, "w_sharp", [true, false])
	p.add_child(_small(tr("MIT WASSERTIEFE   (etwas teurer; Wasser wird dafür transparent gezeichnet)")))
	_opt_row(p, tr("DURCHSICHT IM FLACHEN"), onoff, "w_clear", [true, false])
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		_opt_row(p, tr("SPIEGELBILDER   (Wald, Himmel und Features im See; nur Desktop)"),
			onoff, "w_ssr", [true, false])


## Musik: Spiel-Musik (lizenzfrei, Pixabay) und/oder eigene Titel des Spielers.
func _page_music(p: VBoxContainer) -> void:
	var info := _label(tr("Spiel-Musik: lizenzfreie Titel von Pixabay. Dazu kannst du eigene Titel wählen (MP3, OGG, WAV) – sie bleiben "
		+ "auf diesem Gerät bzw. in diesem Browser gespeichert. Alles läuft gemischt im Hintergrund."), 16, Color(1, 1, 1, 0.8))
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(info)
	_opt_row(p, tr("MUSIK"), [tr("An"), tr("Aus")], "music", [true, false])
	_opt_row(p, tr("QUELLE"), [tr("Spiel-Musik"), tr("Eigene Titel"), tr("Beides")], "music_src", [0, 1, 2])
	var pct := func(x: float) -> String: return "%d %%" % roundi(x * 100.0)
	_slider_row(p, tr("LAUTSTÄRKE MUSIK"), "vol_music", 0.0, 1.0, 0.05, pct)
	var status := _label("", 18)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(status)
	var grid := GridContainer.new()
	grid.columns = 2 if mobile else 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	p.add_child(grid)
	var add := _button(tr("Titel hinzufügen"), 18, true)
	add.pressed.connect(music.pick_files)
	var nxt := _button(tr("Nächster Titel"), 18)
	nxt.pressed.connect(music.next)
	var clr := _button(tr("Eigene entfernen"), 18)
	clr.pressed.connect(music.clear_all)
	for b: Button in [add, nxt, clr]:
		b.clip_text = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(b)
	var credits := _small("")
	credits.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var update := func() -> void:
		var n := music.tracks.size()
		status.text = tr("%d Spiel-Musik, %d eigene") % [music.game_tracks.size(), n]
		if music.current != "":
			status.text += "   ♪ " + music.current
		elif music.loading != "":
			status.text += "   " + tr("lädt: %s") % music.loading
		nxt.disabled = music.playlist().is_empty() or not music.enabled
		clr.disabled = n == 0
		credits.text = "" if music.game_tracks.is_empty() else \
			tr("Danke für die Spiel-Musik (Pixabay): %s") % ", ".join(music.game_artists())
	music.changed.connect(update)
	p.add_child(_label("", 4))
	p.add_child(credits)
	update.call()
	var alt := _small(tr("ODER NEBENHER HÖREN, z. B. mit Spotify (dann hier Musik aus)"))
	alt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(alt)
	var open := _button(tr("Skate-Punk bei Spotify"), 17)
	open.pressed.connect(func() -> void: OS.shell_open(Music.PLAYLIST_URL))
	p.add_child(open)


## Zeile einer Einstellung: links der Titel (bricht um), rechts das Bedienelement (wird angehängt).
## label: eigenes Titel-Label (z. B. mit Wert, den man später ändert), sonst eines aus title.
func _row(p: VBoxContainer, title: String, label: Label = null) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	p.add_child(row)
	var l := label if label else _small(title)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_stretch_ratio = 0.7
	l.custom_minimum_size = Vector2(80, 0)
	row.add_child(l)
	return row


## Auswahl als Auswahlbox. values: gespeicherte Werte je Zeile (leer = Index), icons: Bild je Zeile.
func _opt_row(p: VBoxContainer, title: String, labels: Array, key: String, values: Array = [], icons: Array = []) -> void:
	var sel := _select(18)
	for i in labels.size():
		sel.add_item(labels[i], icons[i] if i < icons.size() else null)
	sel.item_selected.connect(func(i: int) -> void:
		settings.set_v(key, values[i] if i < values.size() else i)
		if key.begins_with("w_"):
			sync_settings())             # Grafikstufe zeigt evtl. jetzt "Custom"
	_row(p, title).add_child(sel)
	_syncers.append(func() -> void:
		var cur: Variant = settings.get_v(key)
		for i in labels.size():
			if _same(cur, values[i] if i < values.size() else i):
				sel.select(i)
		if key in GameSettings.WEAR:                # im Kostüm gesperrt, zeigt weiter die eigene Kleidung
			sel.disabled = settings.costume)


## Grafikstufe (Reiter Technik und Wasser): Niedrig … Max (im Browser bis Hoch) setzen auch die Wasser-Effekte;
## "Custom" erscheint von selbst, wenn ein Wasser-Effekt von der Stufe abweicht (wählen ändert nichts).
func _quality_row(p: VBoxContainer) -> void:
	var sel := _select(18)
	var n := GameSettings.max_quality() + 1
	for i in n:
		sel.add_item(tr(GameSettings.QUALITY_NAMES[i]))
	sel.add_item(tr(GameSettings.QUALITY_NAMES[GameSettings.QUALITY_CUSTOM]))
	sel.item_selected.connect(func(i: int) -> void:
		if i < n:
			settings.set_quality(i)
		sync_settings())
	_row(p, tr("GRAFIK   (niedrig = flüssiger, schont den Akku; stellt auch das Wasser ein)")).add_child(sel)
	_syncers.append(func() -> void: sel.select(mini(settings.quality_shown(), n)))


## Gleicher Einstellungswert? (Zahlen aus der Datei können als float zurückkommen)
static func _same(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return is_equal_approx(float(a), float(b))
	return typeof(a) == typeof(b) and a == b


## Farbauswahl als Auswahlbox: je Zeile ein rundes Farbfeld, innen ein zweites (z. B. Helm-Design).
func _swatch_row(p: VBoxContainer, title: String, colors: Array, key: String, names: Array) -> void:
	var labels: Array = []
	var icons: Array = []
	for i in colors.size():
		labels.append(tr(names[i]) if i < names.size() else tr("Nr. %d") % (i + 1))
		icons.append(_swatch(colors[i][0], colors[i][1]))
	_opt_row(p, title, labels, key, [], icons)


func _swatch(outer: Color, inner: Color) -> ImageTexture:
	var n := 30
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5)
			var a := clampf(n * 0.5 - d.length(), 0.0, 1.0)
			var c := inner if absf(d.x) < 5.5 and absf(d.y) < 5.5 else outer
			if d.length() > n * 0.5 - 2.0:
				c = Color(1, 1, 1, 0.6)                 # heller Rand (auch dunkle Farben sichtbar)
			img.set_pixel(x, y, Color(c, a))
	return ImageTexture.create_from_image(img)


func _slider_row(p: VBoxContainer, title: String, key: String, lo: float, hi: float, step: float, fmt: Callable) -> void:
	var l := _small(title)
	var s := _slider(lo, hi, step)
	_row(p, "", l).add_child(s)
	var show := func() -> void: l.text = "%s   %s" % [title, fmt.call(s.value)]
	s.value_changed.connect(func(val: float) -> void:
		show.call()
		settings.set_v(key, val))
	_syncers.append(func() -> void:
		s.set_value_no_signal(float(settings.get_v(key)))
		show.call())


## Anzeige der Einstellungen auf den aktuellen Stand bringen (z. B. nach + / − im Spiel).
func sync_settings() -> void:
	if settings == null:
		return
	for f: Callable in _syncers:
		f.call()


func _slider(lo: float, hi: float, step: float) -> HSlider:
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = step
	sl.custom_minimum_size = Vector2(0, 44)
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.focus_mode = Control.FOCUS_NONE
	return sl


## Features & Hacks: Liste aller Features und Hacks aus allen Setups.
func _build_browser() -> void:
	var f := _popup_frame(tr("FEATURES & HACKS"))
	_browser = f[0]
	var v: VBoxContainer = f[1]
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_browser_grid = VBoxContainer.new()
	_browser_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_browser_grid.add_theme_constant_override("separation", 10)
	scroll.add_child(_browser_grid)


func _build_detail() -> void:
	var f := _popup_frame("")
	_detail = f[0]
	_detail_title = f[2]
	_detail_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var v: VBoxContainer = f[1]
	# eigener Rahmen: die 3D-Vorschau übernimmt sonst die Größe ihres Bildes und wächst mit
	var frame := Control.new()
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.custom_minimum_size = Vector2(0, 160)
	frame.clip_contents = true
	v.add_child(frame)
	_preview = FeaturePreview.new()
	_preview.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.add_child(_preview)
	_detail_text = _label("", 16, Color(1, 1, 1, 0.8))
	_detail_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_detail_text)


## Geheime Erfolge: SLOTS Zeilen, noch nicht erreichte ausgegraut und ohne Text.
func _build_achievements() -> void:
	var f := _popup_frame(tr("GEHEIME ERFOLGE"))
	_achieve = f[0]
	var v: VBoxContainer = f[1]
	_achieve_count = _small("")
	v.add_child(_achieve_count)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_achieve_list = VBoxContainer.new()
	_achieve_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_achieve_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_achieve_list)


func _open_achievements() -> void:
	for c in _achieve_list.get_children():
		c.queue_free()
	var n := Achievements.count_unlocked()
	_achieve_count.text = tr("%d von %d entdeckt – was es gibt, siehst du erst, wenn du es geschafft hast.") % [n, Achievements.SLOTS]
	_achieve_count.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for i in Achievements.SLOTS:
		var a: Dictionary = Achievements.LIST[i] if i < Achievements.LIST.size() else {}
		var date := Achievements.unlocked_at(a["id"]) if not a.is_empty() else ""
		_achieve_list.add_child(_achievement_row(i + 1, a, date))
	_show_popup(_achieve)


# ---------------------------------------------------------------- Rangliste

## Rangliste: im Kopf eine Auswahl aller Disziplinen (Competition je Rundenlänge, Terminal und Setup, alle
## Challenges), vorgewählt ist das gerade gewählte Spiel; darunter die Liste und der eigene Name.
func _build_ranking() -> void:
	var f := _popup_frame(tr("RANGLISTE"))
	_rank_pop = f[0]
	var v: VBoxContainer = f[1]
	# Auswahl in Stufen unter dem Titel: Art (Competition/Challenge), dann Rundenlänge bzw. Modus, dann Disziplin
	var sel := VBoxContainer.new()
	sel.add_theme_constant_override("separation", 6)
	v.add_child(sel)
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 6)
	sel.add_child(row1)
	_rank_kind = _select(18)
	_rank_kind.item_selected.connect(func(_i: int) -> void:
		_fill_rank_groups("")
		_fill_ranking())
	row1.add_child(_rank_kind)
	_rank_group = _select(18)
	_rank_group.item_selected.connect(func(_i: int) -> void:
		_fill_rank_items(-1)
		_fill_ranking())
	row1.add_child(_rank_group)
	_rank_select = _select(18)
	_rank_select.item_selected.connect(func(_i: int) -> void: _fill_ranking())
	sel.add_child(_rank_select)
	v.add_child(_rank_warning())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_rank_list = VBoxContainer.new()
	_rank_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rank_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_rank_list)
	_rank_info = _small("")
	_rank_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_rank_info)
	var vis := HBoxContainer.new()
	vis.add_theme_constant_override("separation", 8)
	v.add_child(vis)
	var vl := _small(tr("IN DER RANGLISTE ERSCHEINEN"))
	vl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	vl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vis.add_child(vl)
	_rank_vis = _button(tr("An"), 18)
	_rank_vis.custom_minimum_size = Vector2(110, 48)
	_rank_vis.pressed.connect(_toggle_rank_visible)
	vis.add_child(_rank_vis)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	_rank_name_row = row
	var nl := _small(tr("DEIN NAME"))
	nl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(nl)
	_rank_name = LineEdit.new()
	_rank_name.placeholder_text = tr("ohne Namen: anonym")
	_rank_name.max_length = Leaderboard.NAME_MAX
	_rank_name.custom_minimum_size = Vector2(160, 48)
	_rank_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rank_name.add_theme_font_size_override("font_size", 18)
	_rank_name.text_submitted.connect(func(_t: String) -> void: _save_rank_name())
	if mobile and OS.has_feature("web"):
		# Handy im Browser: keine Bildschirmtastatur für LineEdit -> Eingabe über den Browser-Dialog
		_rank_name.editable = false
		_rank_name.gui_input.connect(func(e: InputEvent) -> void:
			if (e is InputEventMouseButton and e.pressed) or (e is InputEventScreenTouch and e.pressed):
				var r: Variant = JavaScriptBridge.eval("prompt(%s, %s)" % [JSON.stringify(tr("Dein Name für die Rangliste (2 bis 16 Zeichen)")),
					JSON.stringify(_rank_name.text)], true)
				if r is String:
					_rank_name.text = (r as String).substr(0, Leaderboard.NAME_MAX)
					_save_rank_name())
	row.add_child(_rank_name)
	var sb := _button(tr("Speichern"), 18)
	sb.pressed.connect(_save_rank_name)
	row.add_child(sb)
	_rank_msg = _label("", 14, Color(1, 1, 1, 0.55))
	_rank_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_rank_msg)


## Schalter „In der Rangliste erscheinen“: Aus löscht alles auf dem Server (Name, Einträge), An sendet wieder.
func _toggle_rank_visible() -> void:
	var off := not leaderboard.hidden
	_rank_msg.text = tr("Wird gelöscht …") if off else ""
	var r := await leaderboard.set_hidden(off)
	if off:
		_rank_name.text = leaderboard.player_name
	if not r.get("ok", false):
		_update_rank_name(str(r.get("error", tr("Fehler"))))
	else:
		_update_rank_name(tr("Gelöscht: Name und alle deine Einträge.") if off else "")
	_fill_ranking()


## Hinweis-Leiste (Warnung): Physik und Punkte ändern sich noch laufend, die Rangliste beginnt ab und zu neu
## (Leaderboard.RULES bzw. Wertungs-Version).
func _rank_warning() -> Control:
	var p := PanelContainer.new()
	var sb := _box(Color(0.32, 0.24, 0.04, 0.95), 10, 10)
	sb.border_color = SEL
	sb.set_border_width_all(0)
	sb.border_width_left = 5
	p.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	p.add_child(h)
	var badge := _label("!", 24, Color(0.1, 0.08, 0.02))
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.custom_minimum_size = Vector2(36, 36)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_theme_constant_override("outline_size", 0)
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = SEL
	bsb.set_corner_radius_all(18)
	badge.add_theme_stylebox_override("normal", bsb)
	h.add_child(badge)
	var t := _label(tr("Heads up! Das Game ist noch mitten im Shape – Physik und Punkte werden ständig nachgeschliffen. "
		+ "Darum wird die Rangliste ab und zu gewiped. Kein Stress: einfach neu droppen und wieder ganz nach oben shredden."),
		15, Color(1, 0.95, 0.8))
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.custom_minimum_size.x = 100
	h.add_child(t)
	return p


func _open_ranking() -> void:
	_rank_name.text = leaderboard.player_name
	_update_rank_name("")
	_rank_req += 1
	var req := _rank_req
	for s: SelectBox in [_rank_kind, _rank_group, _rank_select]:
		s.clear()
	_rank_entries.clear()
	for c in _rank_list.get_children():
		c.queue_free()
	_rank_info.text = tr("Lädt …")
	_show_popup(_rank_pop)
	var filled: Variant = await leaderboard.boards_with_entries()
	if req != _rank_req:
		return
	_fill_rank_select(filled)
	_fill_ranking()


## Auswahl der Disziplinen in drei Stufen füllen: Art (Competition / Challenge), Rundenlänge bzw. Modus, Disziplin
## (Terminal · Setup bzw. Challenge; eigene Setups haben keine Rangliste). filled: {"board|ver": Anzahl} vom Server –
## nur Disziplinen mit Einträgen erscheinen; null (Server nicht erreichbar/alt) = alle. Vorgewählt: das gewählte
## Spiel, sonst das erste.
func _fill_rank_select(filled: Variant) -> void:
	_rank_all.clear()
	var setups: Array = FeatureSet.list_setups().filter(func(e: Dictionary) -> bool: return not e.get("user", false))
	var terms: Array = ["T2", "T1"]                 # Terminal 2 zuerst (dort fährt man meist)
	var lengths: Array = []
	for m: Array in GameSettings.MODES:
		if int(m[0]) > 0:
			lengths.append(int(m[0]))
	for sec: int in lengths:
		for t: String in terms:
			for st: Dictionary in setups:
				_rank_all.append({"kind": "comp", "gkey": str(sec), "glabel": tr("Runde %s") % _clock_text(sec),
					"label": "%s · %s" % [_terminal_name(t), Loc.setup_name(str(st.get("name", st["id"])), true)],
					"e": {"sec": sec, "terminal": t, "setup": st}})
	for m: Dictionary in Training.MODES:
		var tasks: Array = m.get("tasks", [])
		for i in tasks.size():
			_rank_all.append({"kind": "ch", "gkey": m["id"], "glabel": tr(m["name"]), "label": tr(tasks[i]["title"]),
				"e": {"mode": m["id"], "task": i}})
	if filled is Dictionary:
		_rank_all = _rank_all.filter(func(r: Dictionary) -> bool:
			var b: Dictionary = _entry_board(r["e"])[0]
			return (filled as Dictionary).has("%s|%s" % [b["board"], b["ver"]]))
	# Vorwahl: das gewählte Spiel
	var want: Dictionary = {}
	var setup_id: String = ""
	var all := FeatureSet.list_setups()
	if _setup_idx >= 0 and _setup_idx < all.size():
		setup_id = all[_setup_idx].get("id", "")
	var sec_now := int(settings.get_v("mode"))
	if sec_now <= 0:
		sec_now = lengths[0]                        # Freies Fahren: Liste der normalen Runde
	for r: Dictionary in _rank_all:
		var e: Dictionary = r["e"]
		if _cur_mode == Training.COMPETITION:
			if e.get("sec", 0) == sec_now and e.get("terminal", "") == _terminal and e["setup"].get("id", "") == setup_id:
				want = r
				break
		elif e.get("mode", "") == _cur_mode and e.get("task", -1) == _cur_task:
			want = r
			break
	if want.is_empty() and not _rank_all.is_empty():
		var kind := "comp" if _cur_mode == Training.COMPETITION else "ch"
		var same := _rank_all.filter(func(r: Dictionary) -> bool: return r["kind"] == kind)
		want = same[0] if not same.is_empty() else _rank_all[0]
	_rank_kind.clear()
	_rank_kinds.clear()
	for k: String in ["comp", "ch"]:
		if _rank_all.any(func(r: Dictionary) -> bool: return r["kind"] == k):
			_rank_kind.add_item(tr("Competition") if k == "comp" else tr("Challenge"))
			_rank_kinds.append(k)
	if _rank_kinds.is_empty():
		_rank_kind.text = tr("Noch keine Einträge")
		_rank_group.clear()
		_rank_select.clear()
		_rank_entries.clear()
		return
	_rank_kind.select(maxi(_rank_kinds.find(want.get("kind", "")), 0))
	_fill_rank_groups(want.get("gkey", ""), want)


## Stufe 2 (Rundenlänge bzw. Modus) zur gewählten Art; gkey bzw. want = Vorwahl.
func _fill_rank_groups(gkey: String, want := {}) -> void:
	var kind: String = _rank_kinds[clampi(_rank_kind.selected, 0, _rank_kinds.size() - 1)]
	_rank_group.clear()
	_rank_groups.clear()
	for r: Dictionary in _rank_all:
		if r["kind"] == kind and not r["gkey"] in _rank_groups:
			_rank_groups.append(r["gkey"])
			_rank_group.add_item(r["glabel"])
	_rank_group.select(maxi(_rank_groups.find(gkey), 0))
	_fill_rank_items(_rank_all.find(want) if not want.is_empty() else -1)


## Stufe 3 (Disziplin) zur gewählten Gruppe; want_idx = Index in _rank_all für die Vorwahl.
func _fill_rank_items(want_idx: int) -> void:
	var kind: String = _rank_kinds[clampi(_rank_kind.selected, 0, _rank_kinds.size() - 1)]
	var gkey: String = _rank_groups[clampi(_rank_group.selected, 0, _rank_groups.size() - 1)] if not _rank_groups.is_empty() else ""
	_rank_select.clear()
	_rank_entries.clear()
	var sel := 0
	for i in _rank_all.size():
		var r: Dictionary = _rank_all[i]
		if r["kind"] == kind and r["gkey"] == gkey:
			if i == want_idx:
				sel = _rank_entries.size()
			_rank_select.add_item(r["label"])
			_rank_entries.append(r["e"])
	if not _rank_entries.is_empty():
		_rank_select.select(sel)


func _terminal_name(t: String) -> String:
	var ti := _terminals.find(t)
	return tr(_terminal_names[ti]) if ti >= 0 else t


static func _clock_text(sec: int) -> String:
	return "%d:%02d" % [sec / 60, sec % 60]


## Die in der Auswahl gewählte Rangliste; [board, Hinweis] (Hinweis: warum dort mit den aktuellen
## Einstellungen nichts eingetragen wird).
func _ranking_board() -> Array:
	if _rank_select.selected < 0 or _rank_select.selected >= _rank_entries.size():
		return []
	return _entry_board(_rank_entries[_rank_select.selected])


## Rangliste zu einer Zeile der Auswahl: [board, Hinweis].
func _entry_board(e: Dictionary) -> Array:
	if e.has("mode"):
		return [leaderboard.challenge_board(e["mode"], Training.tasks(e["mode"])[e["task"]]), ""]
	return [leaderboard.competition_board(e["sec"], e["terminal"], e["setup"], _terminal_name(e["terminal"])),
		Leaderboard.competition_blocked(settings, e["sec"], e["setup"])]


func _fill_ranking() -> void:
	var a := _ranking_board()
	if a.is_empty():
		for c in _rank_list.get_children():
			c.queue_free()
		_rank_info.text = tr("Noch niemand in der Rangliste – fahr den ersten Eintrag!") \
			+ ("   ·   " + tr("Test-Version: eigene Test-Rangliste") if leaderboard.dev else "")
		return
	var b: Dictionary = a[0]
	var why: String = a[1]
	_rank_board = b
	for c in _rank_list.get_children():
		c.queue_free()
	_rank_req += 1
	var req := _rank_req
	_rank_info.text = tr("Lädt …")
	var r := await leaderboard.top(b, 20)
	if req != _rank_req:
		return
	if not r.get("ok", false):
		_rank_info.text = str(r.get("error", tr("Fehler")))
		return
	var entries: Array = r.get("entries", [])
	var me: Variant = r.get("me")
	var me_listed := false
	for e: Dictionary in entries:
		_rank_list.add_child(_ranking_row(e, b))
		me_listed = me_listed or e.get("me", false)
	if me is Dictionary and not me_listed:
		_rank_list.add_child(_small("…"))
		var m: Dictionary = (me as Dictionary).duplicate()
		m["me"] = true
		_rank_list.add_child(_ranking_row(m, b))
	var info: Array[String] = []
	var n := int(r.get("total", 0))
	if n == 0:
		info.append(tr("Noch kein Eintrag – fahr den ersten!"))
	else:
		info.append(tr_n("%d Fahrer", "%d Fahrer", n) % n)
	if int(r.get("older", 0)) > 0:
		info.append(tr("Wertung geändert: ältere Ergebnisse stehen in einer früheren Rangliste"))
	if why != "":
		info.append(why)
	if leaderboard.dev:
		info.append(tr("Test-Version: eigene Test-Rangliste"))
	_rank_info.text = "   ·   ".join(info)


func _ranking_row(e: Dictionary, b: Dictionary) -> Control:
	var me: bool = e.get("me", false)
	var p := PanelContainer.new()
	var sb := _box(Color(0.16, 0.14, 0.06, 0.95) if me else Color(1, 1, 1, 0.05), 8, 6)
	sb.border_color = SEL if me else Color(1, 1, 1, 0.1)
	p.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	p.add_child(h)
	var rank := int(e.get("rank", 0))
	var rl := _label("%d." % rank, 20, SEL if rank <= 3 else Color(1, 1, 1, 0.7))
	rl.custom_minimum_size.x = 48
	rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(rl)
	var nl := _label(str(e.get("name", "?")), 20, SEL if me else Color.WHITE)
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nl.clip_text = true
	h.add_child(nl)
	h.add_child(_label(Leaderboard.format(b, float(e.get("value", 0.0))), 20, Color.WHITE))
	var dl := _label(Leaderboard.format_date(float(e.get("date", 0.0))), 14, Color(1, 1, 1, 0.45))
	dl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dl.visible = _ui.size.x >= 760.0          # hochkant ohne Datum, sonst wird der Name abgeschnitten
	h.add_child(dl)
	return p


func _save_rank_name() -> void:
	var n := _rank_name.text.strip_edges()
	_rank_name.release_focus()
	if n == leaderboard.player_name:
		return
	if n == "":
		_update_rank_name(tr("Der Name bleibt. Ganz raus: Schalter oben auf Aus (löscht alles)."))
		_rank_name.text = leaderboard.player_name
		return
	_rank_msg.text = tr("Wird gespeichert …")
	var r := await leaderboard.set_player_name(n)
	if r.get("ok", false):
		_update_rank_name(tr("Gespeichert. Deine Einträge stehen jetzt unter diesem Namen."))
		_fill_ranking()
	else:
		_update_rank_name(str(r.get("error", tr("Fehler"))))


## Schalter und Hinweis unter dem Namen (was gespeichert wird); ohne Teilnahme kein Namensfeld.
func _update_rank_name(msg: String) -> void:
	var on := not leaderboard.hidden
	_rank_vis.text = tr("An") if on else tr("Aus")
	_rank_vis.modulate = Color(1, 1, 1) if on else Color(1, 1, 1, 0.6)
	_rank_vis.add_theme_color_override("font_color", Hud.ACCENT if on else Color(1, 1, 1, 0.7))
	_rank_name_row.visible = on
	var t := tr("Deine Bestwerte erscheinen öffentlich in der Rangliste – ohne Namen als „Anonym #…“. Gespeichert werden "
		+ "nur Name (falls angegeben), Bestwerte und Datum, dazu eine zufällige Geräte-Nummer als Prüfsumme. "
		+ "Aus = alles löschen.") if on \
		else tr("Du erscheinst nicht in der Rangliste, es wird nichts gesendet.")
	_rank_msg.text = (msg + "\n" if msg != "" else "") + t


func _achievement_row(nr: int, a: Dictionary, date: String) -> Control:
	var open := date != ""
	var p := PanelContainer.new()
	var sb := _box(Color(0.16, 0.14, 0.06, 0.95) if open else Color(1, 1, 1, 0.05), 10, 8)
	sb.border_color = SEL if open else Color(1, 1, 1, 0.12)
	p.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	p.add_child(h)
	var badge := _label(str(nr) if open else "?", 26, Color(0.1, 0.08, 0.02) if open else Color(1, 1, 1, 0.3))
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.custom_minimum_size = Vector2(46, 46)
	badge.add_theme_constant_override("outline_size", 0)
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = SEL if open else Color(1, 1, 1, 0.08)
	bsb.set_corner_radius_all(23)
	badge.add_theme_stylebox_override("normal", bsb)
	h.add_child(badge)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	h.add_child(v)
	if open:
		v.add_child(_label(tr(a["name"]), 22, SEL))
		var t := _label(tr(a["text"]), 16, Color(1, 1, 1, 0.85))
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(t)
		v.add_child(_label(tr("erreicht am %s") % date, 14, Color(1, 1, 1, 0.5)))
	else:
		v.add_child(_label(tr("Geheim"), 22, Color(1, 1, 1, 0.35)))
		v.add_child(_label(tr("Noch nicht entdeckt"), 16, Color(1, 1, 1, 0.25)))
	return p


func _open_browser() -> void:
	if _catalog.is_empty():
		_build_catalog()
		_fill_browser()
	_show_popup(_browser)


## Katalog: jedes Setup einmal unsichtbar aufbauen, Teile beider Anlagen zu Hacks gruppieren
## und gleiche Features/Hacks zusammenfassen (mit allen Fundstellen).
func _build_catalog() -> void:
	var by_sig := {}
	for e: Dictionary in FeatureSet.list_setups():
		var fs := FeatureSet.new()
		fs.visible = false
		fs.colliders = false
		add_child(fs)
		fs.load_setup(e["file"], cable_of, s_offset)
		_catalog_sets.append(fs)
		for t: String in _terminals:
			var c: CableSystem = cable_of[t]
			for hack: Array in Hacks.group(fs.parts_of(c), c):
				# gängige Features nach Namen zusammenfassen, Hacks nach Anordnung
				var sig := Hacks.hack_name(hack) if Hacks.is_standard(hack) else Hacks.signature(hack, c)
				var where := "%s (%s)" % [e["name"], t]
				if by_sig.has(sig):
					by_sig[sig]["where"].append(where)
				else:
					by_sig[sig] = {"name": Hacks.hack_name(hack), "hack": hack, "cable": c,
						"where": [where], "standard": Hacks.is_standard(hack)}
	_catalog = by_sig.values()
	# gleichnamige Hacks (andere Anordnung) mit ihrem Setup unterscheiden
	var count := {}
	for e: Dictionary in _catalog:
		count[e["name"]] = count.get(e["name"], 0) + 1
	for e: Dictionary in _catalog:
		e["label"] = (e["name"] as String).trim_prefix("Hack: ")
		if count[e["name"]] > 1:
			e["label"] += "  ·  " + (e["where"][0] as String).replace(" (Datum ?)", "").replace(" (Jahr ?)", "")
	_catalog.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["name"].naturalnocasecmp_to(b["name"]) < 0)


func _fill_browser() -> void:
	for c in _browser_grid.get_children():
		c.queue_free()
	for section: Array in [["FEATURES", true], ["HACKS", false]]:
		_browser_grid.add_child(_small(section[0]))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_browser_grid.add_child(grid)
		for e: Dictionary in _catalog:
			if e["standard"] != section[1]:
				continue
			var name: String = e["label"]
			var b := _button(name, 17)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.clip_text = true
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.tooltip_text = name
			b.pressed.connect(func() -> void: _open_detail(e, true))
			grid.add_child(b)


func _open_detail(e: Dictionary, from_browser: bool) -> void:
	var hack: Array = e["hack"]
	_detail_title.text = e["name"]
	_detail.set_meta("from_browser", from_browser)
	_show_popup(_detail)
	_preview.show_parts(hack, e["cable"])
	var lines: Array[String] = []
	for p: FeaturePart in hack:
		var h := p.height
		if not p.profile.is_empty():
			h = 0.0
			for pt: Array in p.profile:
				h = maxf(h, float(pt[1]))
		lines.append(tr("%s   %.1f × %.1f m, Höhe %.2f m") % [p.display_name, p.length, p.width, h])
	var where: Array = e["where"]
	lines.append(tr("Im Setup: %s") % ", ".join(where))
	_detail_text.text = "\n".join(lines)


# ---------------------------------------------------------------- Ablauf

## Auswahl und Kamera auf den aktuellen Stand bringen (nach Öffnen bzw. Wechsel).
func refresh(terminal: String, setup_idx: int, _focus_idx := -1) -> void:
	_terminal = terminal
	_setup_idx = setup_idx
	var ti := _terminals.find(terminal)
	if ti >= 0:
		_term_select.select(ti)
	_setup_select.select(setup_idx)
	# Kamera schwenkt auf die gewählte Anlage
	var c: CableSystem = cable_of[terminal]
	_focus_goal = c.global_transform * Vector3(0.0, 0.0, (c.mast_a_z + c.mast_b_z) * 0.5)
	_radius_goal = absf(c.mast_b_z - c.mast_a_z) * 0.55 + 30.0
	_basis = c.global_basis.orthonormalized()
	if _focus == Vector3.ZERO:
		_focus = _focus_goal
		_radius = _radius_goal
	_layout()
	_refresh_mini()


## Startseite wird sichtbar: Hintergrundkamera übernimmt.
func activate() -> void:
	_cam.current = true
	_close_popups()
	_layout()


## Feature/Hack mit diesem Namensteil im Popup zeigen (Test: --screen=NAME).
func select_by_name(prefix: String) -> void:
	if prefix.begins_with("@editor"):
		open_editor()
		_editor.run_test(prefix.substr(7))
		return
	if prefix == "@strand":                       # Knopf „Strand erkunden“ drücken
		_beach_btn.pressed.emit()
		return
	if prefix == "@liste":
		_open_browser()
		return
	if prefix == "@erfolge":
		_open_achievements()
		return
	if prefix.begins_with("@rangliste"):          # @ranglisteN: Zeile N der Disziplin-Auswahl, @rangliste+ Liste offen
		await _open_ranking()
		var n := prefix.substr(10).trim_suffix("+")
		if n.is_valid_int():
			_rank_select.select(n.to_int())
			_fill_ranking()
		if prefix.ends_with("+"):
			await get_tree().process_frame
			_rank_select.pressed.emit()
		return
	if prefix.begins_with("@auswahl"):             # Liste offen: Spielmodi, @auswahl2 Challenges
		await get_tree().process_frame
		await get_tree().process_frame
		(_task_select if prefix == "@auswahl2" else _mode_select).pressed.emit()
		return
	if prefix.begins_with("@einstellungen"):
		_show_popup(_settings)
		var tab := prefix.substr(14).to_int()          # z. B. @einstellungen2 = Reiter "Welt"
		if tab > 0 and tab < _tab_buttons.size():
			_tab_buttons[tab].button_pressed = true
			_tab_buttons[tab].pressed.emit()
		return
	if _catalog.is_empty():
		_build_catalog()
		_fill_browser()
	for e: Dictionary in _catalog:
		if (e["name"] as String).to_lower().contains(prefix.to_lower()):
			_open_detail(e, false)
			return


## Ergebnis der letzten Runde unter dem Titel.
func set_result(text: String) -> void:
	_result.text = text


func _process(delta: float) -> void:
	if not visible or _cam == null:
		return
	if _ingame:
		if _dim.visible:
			_fit_popup(_settings, _ui.size)
		return
	# Popups wachsen mit ihrem Inhalt (z. B. Text beim ersten Umbruch), schrumpfen aber nicht
	# von selbst: Größe jedes Bild festhalten
	if _dim.visible:
		for p: PanelContainer in [_settings, _browser, _detail, _achieve, _rank_pop]:
			if p.visible:
				_fit_popup(p, _ui.size)
	# Gamepad rechter Stick: ↔ schwenken, ↕ Höhe (R3 gehalten: ↕ Abstand); nach dem Loslassen bleibt die
	# Kamera kurz stehen, dann läuft der Schwenk weiter und die eigene Verstellung geht langsam zurück
	var look := Input.get_vector("cam_left", "cam_right", "cam_up", "cam_down")
	if look.length() > 0.1:
		_user_idle = 0.0
		_user_phi -= look.x * 0.8 * delta
		if Input.is_action_pressed("cam_zoom"):
			_user_r += look.y * 120.0 * delta
		else:
			_user_h -= look.y * 40.0 * delta
	else:
		_user_idle += delta
		if _user_idle > USER_HOLD:
			var back := 1.0 - exp(-delta * 0.3)
			_user_phi = lerpf(_user_phi, 0.0, back)
			_user_h = lerpf(_user_h, 0.0, back)
			_user_r = lerpf(_user_r, 0.0, back)
	if _user_idle > USER_HOLD:
		_orbit += ORBIT_SPEED * delta
	_focus = _focus.lerp(_focus_goal, 1.0 - exp(-delta * 0.8))
	_radius = lerpf(_radius, _radius_goal, 1.0 - exp(-delta * 0.8))
	# langsamer Schwenk um die Anlage, Höhe atmet leicht mit
	# Schwenk von der Seeseite (lokal -x der Anlage) hin und her, nie über Land
	var phi := 1.05 * sin(_orbit)
	_user_phi = clampf(phi + _user_phi, -1.45, 1.45) - phi
	phi += _user_phi
	var side := _basis * Vector3(-cos(phi), 0.0, sin(phi))
	var h0 := 34.0 + 12.0 * sin(_orbit * 1.7)
	_user_h = clampf(h0 + _user_h, 6.0, 140.0) - h0
	_user_r = clampf(_radius + _user_r, 40.0, 400.0) - _radius
	var pos := _focus + side * (_radius + _user_r) + Vector3.UP * (h0 + _user_h)
	_cam.look_at_from_position(pos, _focus + Vector3(0.0, 2.0, 0.0), Vector3.UP)


# ---------------------------------------------------------------- Tastatur

## Einstellungen: nächster bzw. vorheriger Reiter (im Kreis), Fokus auf den Reiter.
func _next_tab(d: int) -> void:
	var n := _tab_buttons.size()
	var cur := 0
	for i in n:
		if _tab_buttons[i].button_pressed:
			cur = i
	var b := _tab_buttons[posmod(cur + d, n)]
	b.button_pressed = true
	b.pressed.emit()
	b.focus_mode = Control.FOCUS_ALL
	b.grab_focus()


## Enter / PS = Spiel starten, Esc / Kreis = Fenster schließen, O / Options = Einstellungen.
## Fokus wandern und Knöpfe drücken (Leertaste / Kreuz) macht MenuNav bzw. Godot.
func _input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo() or editor_open():
		return
	var cancel := event.is_action_pressed("ui_cancel")
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit and event is InputEventKey:   # Namen tippen: nur Esc beendet das Tippen
		if not cancel:
			return
		focus.release_focus()
	if _settings.visible and (event.is_action_pressed("tab_prev") or event.is_action_pressed("tab_next")):
		_next_tab(-1 if event.is_action_pressed("tab_prev") else 1)    # L1/R1: Reiter der Einstellungen
		get_viewport().set_input_as_handled()
		return
	if _ingame:                 # im Spiel: nichts starten, Esc / Enter / O schließen
		if cancel or event.is_action_pressed("menu_start") or event.is_action_pressed("settings"):
			_close_popups()
			get_viewport().set_input_as_handled()
		return
	if cancel:
		if not _popup_open():
			return
		_close_popups()
	elif event.is_action_pressed("settings"):
		if _settings.visible:
			_close_popups()
		else:
			_show_popup(_settings)
	elif event.is_action_pressed("menu_start"):
		if _popup_open():
			_close_popups()
		start_pressed.emit()
	elif event.is_action_pressed("shuffle") and _shuffle_btn and not _popup_open():
		_shuffle_btn.pressed.emit()          # Z / Touchpad: nächstes Szenario
	elif weather and settings and not _popup_open() and Weather.scenario_of_key(event) != "":
		var id := Weather.scenario_of_key(event)     # Ziffernreihe und Ziffernblock: Szenario direkt
		if not Weather.is_special(id):
			settings.set_v("scenario", id)
		weather.set_scenario(id)
		sync_settings()
	else:
		return
	get_viewport().set_input_as_handled()
