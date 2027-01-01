class_name HelpPanel
extends CanvasLayer
## Hilfe (Taste H, Pause-Fenster, am Handy ☰): Fenster mit vier Reitern, je Zeile die gezeichneten Tasten, ein Name und höchstens ein kurzer Satz
## (Nutzervorgabe: übersichtlich, keine Textblöcke). Das Spiel pausiert dahinter, geöffnet und geschlossen wird in main.gd (_open_help).
## Zeigt von selbst Tastatur oder Gamepad, je nachdem, was man zuletzt benutzt hat (umschaltbar), am Handy nur die Handy-Tasten.
##  * Neue Taste im Spiel: Zeile in PAGES. "keys" = [Tastatur, Gamepad, Handy], je Taste durch Leerzeichen getrennt, _ = Leerzeichen in der Taste,
##    "" = gibt es dort nicht. Ohne "keys" ist es ein Hinweis über die ganze Breite. "trick" = Name, der nicht übersetzt wird.
##  * Debug-Tasten (F3, F4) und Autopilot (I) stehen absichtlich nur in der README.
## Test: --help-at=SEK[,REITER[,GERÄT]] (Reiter 0 – 3, Gerät 0 Tastatur, 1 Gamepad), mit --mobile fürs Handy.

signal closed

enum Device { KEYS, PAD, TOUCH }

# i18n-begin title,head,name,text,touch
const PAGES: Array[Dictionary] = [
	{"title": "Fahren", "groups": [
		{"head": "Auf dem Wasser", "rows": [
			{"keys": ["← →", "L-Stick_↔", "← →"], "name": "Lenken", "text": "In der Luft und auf dem Slider drehst du damit.",
				"touch": "In der Luft und auf dem Slider drehst du damit. Mit „Lenkung: Gyro“ das Handy neigen."},
			{"keys": ["Leertaste", "✕ R2", "SPRUNG"], "name": "Springen", "text": "Halten lädt auf, loslassen springt ab."},
			{"keys": ["Strg", "○ L2", "DRIFT"], "name": "Driften", "text": "Die Kante löst sich: Du rutschst weiter, das Brett dreht frei."}]},
		{"head": "Nach einem Sturz", "rows": [
			{"keys": ["Leertaste", "✕", "SCHWIMMEN"], "name": "Zur Handle schwimmen", "text": "Halten, bis du dort bist."},
			{"keys": ["Strg", "○", "SKIP"], "name": "Sofort weiter", "text": "Kostet 1:00 Spielzeit."},
			{"keys": ["R", "", "☰"], "name": "Zurück zum Steg", "text": "Kostet 2:00 Spielzeit. In den Challenges: neuer Versuch."}]},
		{"head": "Gut zu wissen", "rows": [
			{"name": "Wende", "text": "An der roten Boje rauskanten, dann außen um eine weiße Boje herum."},
			{"name": "Seilzug", "text": "Das Seil gespannt halten. Hängt es durch und du wirst langsam, sinkst du ein."}]}]},
	{"title": "Tricks", "groups": [
		{"head": "In der Luft", "rows": [
			{"keys": ["← →", "L-Stick_↔", "← →"], "trick": "180 / 360 / 540", "text": "Drehen und gerade landen."},
			{"keys": ["", "L1 R1", ""], "name": "Schnelle 180", "text": "Mehrmals tippen: 360, 540 …"},
			{"keys": ["↑ ↓", "L-Stick_↕", "↑ ↓"], "trick": "Frontroll / Backroll", "text": "Halten dreht, loslassen dreht zu Ende."}]},
		{"head": "Raley und Inverts", "rows": [
			{"keys": ["Leertaste", "✕ R2", "SPRUNG"], "trick": "Raley", "text": "Voll aufladen, Seilzug über der Marke RALEY, kein Feature voraus."},
			{"keys": ["↑ ↓", "L-Stick_↕", "↑ ↓"], "trick": "S-Bend / Backroll", "text": "Gleich nach dem Absprung zum Raley drücken."},
			{"keys": ["← →", "L-Stick_↔", "← →"], "trick": "Blind Judge / Krypt / 313", "text": "Nach der Streckung drehen: halbe oder ganze Drehung."}]},
		{"head": "Auf dem Slider", "rows": [
			{"keys": ["← →", "L-Stick_↔", "← →"], "trick": "Boardslide / 50-50", "text": "Einmal tippen dreht das Brett um 90°."},
			{"keys": ["↑ ↓", "L-Stick_↕", "↑ ↓"], "trick": "Nosepress / Tailpress", "text": "Geht schon im Anflug."},
			{"keys": ["Leertaste ← →", "✕ L-Stick_↔", "SPRUNG ← →"], "trick": "Rail to Rail", "text": "Seitlich auf den Nachbar-Slider springen."},
			{"keys": ["Strg", "○ L2", "DRIFT"], "name": "Quer abgehen", "text": "Quer ins Wasser geht nur im Drift, die Treppe am Pool auch."}]},
		{"head": "Spezial", "rows": [
			{"keys": ["Strg ↓", "○ L-Stick_↓", "DRIFT ↓"], "trick": "Drift-Press", "text": "Tailpress auf dem Wasser. Den Winkel mit links und rechts halten."},
			{"keys": ["↓", "L-Stick_↓", "↓"], "trick": "Nolli / Raley Start", "text": "Auf dem Steg nach unten halten, bis das Seil losreißt. Brett längs: Nolli, quer: Raley Start."}]}]},
	{"title": "Strand", "groups": [
		{"head": "Zu Fuß", "rows": [
			{"keys": ["← ↑ ↓ →", "L-Stick", "← ↑ ↓ →"], "name": "Laufen"},
			{"keys": ["Umschalt", "○", "RENNEN"], "name": "Rennen"},
			{"keys": ["Leertaste", "✕", "SPRUNG"], "name": "Springen"},
			{"keys": ["Alt", "△", "AKTION"], "name": "Aktion", "text": "Setzen, Tür, bestellen, Brett, SUP, Boot."},
			{"keys": ["Maus", "R-Stick", "Wischen"], "name": "Umsehen"}]},
		{"head": "Auf SUP und Boot", "rows": [
			{"keys": ["↑ ↓", "L-Stick_↕", "↑ ↓"], "name": "Paddeln, Gas und Bremse"},
			{"keys": ["← →", "L-Stick_↔", "← →"], "name": "Lenken"},
			{"keys": ["Umschalt", "○", "RENNEN"], "name": "Mehr Tempo"},
			{"keys": ["Alt", "△", "AKTION"], "name": "Aussteigen", "text": "Am Steg oder am Ufer."}]},
		{"head": "Startpunkt", "rows": [
			{"keys": ["R", "", "☰"], "name": "Zurück zum Startpunkt"},
			{"keys": ["Bild_↑ Bild_↓", "L2 R2", ""], "name": "Startpunkt wechseln"},
			{"keys": ["Tab", "", "☰"], "name": "Zur Startseite"}]}]},
	{"title": "Spiel", "groups": [
		{"head": "Pause und Fenster", "rows": [
			{"keys": ["Esc", "PS", "☰"], "name": "Pause"},
			{"keys": ["P", "", ""], "name": "Pause ohne Menü"},
			{"keys": ["O", "Options", "☰"], "name": "Einstellungen"},
			{"keys": ["Tab", "", "☰"], "name": "Zur Startseite"},
			{"keys": ["F11", "", ""], "name": "Vollbild", "desktop": true}]},
		{"head": "Welt und Fahrer", "rows": [
			{"keys": ["Z", "Touchpad", "☰"], "name": "Nächstes Szenario"},
			{"keys": ["1_–_9", "", ""], "name": "Szenario direkt wählen", "text": "Auch auf dem Ziffernblock."},
			{"keys": ["K", "Share", ""], "name": "Outfit würfeln"},
			{"keys": ["+ −", "", ""], "name": "Tempo der Anlage", "text": "Nicht in den Challenges."},
			{"keys": ["G", "", "☰"], "name": "Seil-Abreißen an/aus", "text": "Aus: keine Rangliste."},
			{"keys": ["M", "", "☰"], "name": "Ton aus/an"}]},
		{"head": "In Menüs", "rows": [
			{"keys": ["← ↑ ↓ →", "L-Stick", ""], "name": "Auswählen"},
			{"keys": ["Leertaste", "✕", ""], "name": "Knopf drücken"},
			{"keys": ["Enter", "PS", ""], "name": "Spiel starten"},
			{"keys": ["Esc", "○", ""], "name": "Zurück"}]},
		{"head": "Kamera", "rows": [
			{"keys": ["Maus", "R-Stick", ""], "name": "Umsehen"},
			{"keys": ["Mausrad", "R3 R-Stick", ""], "name": "Zoom"},
			{"keys": ["C", "", ""], "name": "Kamera wechseln", "text": "Verfolger, Orbit oder Ufer."}]}]},
]
# i18n-end
## Beschriftung der Tasten, die je Sprache anders heißt (der Rest bleibt, wie er ist)
const KEY_WORDS: Array[String] = ["Leertaste", "Strg", "Umschalt", "Maus", "Mausrad", "Bild ↑", "Bild ↓", "SPRUNG", "DRIFT", "SCHWIMMEN", "SKIP", "RENNEN", "AKTION", "Wischen"]   # i18n
## Xbox-Gamepad: gleiche Knöpfe, andere Namen
const XBOX := {"✕": "A", "○": "B", "△": "Y", "L1": "LB", "R1": "RB", "L2": "LT", "R2": "RT", "R3": "RS", "PS": "Xbox", "Options": "Menu", "Share": "View", "Touchpad": ""}
const BEACH := 2                 # Reiter „Strand“
const DIM := Color(0.74, 0.78, 0.81)
const SCROLL_SPEED := 900.0      # Einheiten/s mit ↑ / ↓

var mobile := false
var _dim: ColorRect
var _panel: PanelContainer
var _tabs: HBoxContainer
var _devices: HBoxContainer
var _scroll: ScrollContainer
var _columns: HBoxContainer
var _tip: Label
var _done: Button
var _page := 0
var _device := Device.KEYS
var _wide := true


## Eine Taste: Kasten (Tastatur, Handy) oder runder Knopf (Gamepad). ✕ ○ △ ☰ selbst gezeichnet, die Zeichen fehlen in der Schrift.
class Key extends Control:
	var text := ""
	var round := false
	const FS := 15

	func _init(t: String, r: bool) -> void:
		text = t
		round = r
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _ready() -> void:
		var w := 0.0
		if not _drawn():
			w = get_theme_default_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x + 16.0
		custom_minimum_size = Vector2(maxf(w, 30.0), 30.0)

	func _drawn() -> bool:
		return text in ["✕", "○", "△", "☰"]

	func _draw() -> void:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.17, 0.2, 0.23)
		sb.border_color = Color(0.36, 0.41, 0.46)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(15 if round else 6)
		if not round:
			sb.border_width_bottom = 3
		sb.anti_aliasing = true
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		var c := Vector2(size.x * 0.5, size.y * 0.5 - (0.0 if round else 1.0))
		match text:
			"✕":
				draw_line(c - Vector2(5, 5), c + Vector2(5, 5), Color.WHITE, 2.0, true)
				draw_line(c - Vector2(5, -5), c + Vector2(5, -5), Color.WHITE, 2.0, true)
			"○":
				draw_arc(c, 6.0, 0.0, TAU, 32, Color.WHITE, 2.0, true)
			"△":
				draw_polyline(PackedVector2Array([c + Vector2(0, -7), c + Vector2(7, 5), c + Vector2(-7, 5), c + Vector2(0, -7)]), Color.WHITE, 2.0, true)
			"☰":
				for i in 3:
					draw_line(c + Vector2(-7, (i - 1) * 5), c + Vector2(7, (i - 1) * 5), Color.WHITE, 2.0)
			_:
				var f := get_theme_default_font()
				var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x
				draw_string(f, Vector2((size.x - tw) * 0.5, c.y + (f.get_ascent(FS) - f.get_descent(FS)) * 0.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, FS, Color.WHITE)


func _init() -> void:
	layer = 21
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.5)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.visible = false
	add_child(_dim)
	_panel = PanelContainer.new()
	var sb := _box(Color(0.06, 0.08, 0.1, 0.97), 16)
	sb.border_width_bottom = 3
	sb.border_color = Hud.ACCENT
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 16
	sb.content_margin_bottom = 18
	_panel.add_theme_stylebox_override("panel", sb)
	_dim.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_panel.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var title := _label(tr("Hilfe"), 30, Hud.ACCENT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_devices = HBoxContainer.new()
	_devices.add_theme_constant_override("separation", 6)
	_devices.visible = not mobile
	head.add_child(_devices)
	for d: int in [Device.KEYS, Device.PAD]:
		_devices.add_child(_button([tr("Tastatur"), tr("Gamepad")][d], 16, _set_device.bind(d)))
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 6)
	v.add_child(_tabs)
	for i in PAGES.size():
		var b := _button(tr(PAGES[i]["title"]), 19, _set_page.bind(i))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_tabs.add_child(b)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = false
	v.add_child(_scroll)
	_columns = HBoxContainer.new()
	_columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_columns.add_theme_constant_override("separation", 36)
	_columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.add_child(_columns)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 16)
	v.add_child(foot)
	_tip = _label("", 14, DIM)
	_tip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.add_child(_tip)
	_done = _button(tr("FERTIG"), 20, close)
	_done.toggle_mode = false
	for st: String in ["normal", "hover", "pressed"]:
		_done.add_theme_stylebox_override(st, _box(Hud.ACCENT.lightened(0.15) if st == "hover" else Hud.ACCENT, 10, 22))
	for st: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		_done.add_theme_color_override(st, Color(0.04, 0.07, 0.03))
	foot.add_child(_done)
	MenuNav.add_scope(_dim, 40, null, true)      # bedient sich selbst: ← → Reiter, ↑ ↓ scrollen
	get_viewport().size_changed.connect(_layout)


static func _box(c: Color, r: int, margin := 14) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(r)
	sb.content_margin_left = margin
	sb.content_margin_right = margin
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


func _button(text: String, size: int, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 42)
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_stylebox_override("normal", _box(Color(1, 1, 1, 0.1), 10))
	b.add_theme_stylebox_override("hover", _box(Color(1, 1, 1, 0.18), 10))
	b.add_theme_stylebox_override("pressed", _box(Hud.ACCENT, 10))
	b.add_theme_stylebox_override("hover_pressed", _box(Hud.ACCENT, 10))
	b.add_theme_color_override("font_pressed_color", Color(0.04, 0.07, 0.03))
	b.add_theme_color_override("font_hover_pressed_color", Color(0.04, 0.07, 0.03))
	b.pressed.connect(on_press)
	return b


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# ---------------------------------------------------------------- Öffnen, Schließen, Reiter

func is_open() -> bool:
	return _dim.visible


func open(page: int) -> void:
	if mobile:
		_device = Device.TOUCH
	_page = page
	_dim.visible = true
	_layout()


func close() -> void:
	if not is_open():
		return
	_dim.visible = false
	closed.emit()


func _set_page(i: int) -> void:
	_page = posmod(i, PAGES.size())
	_fill()


func _set_device(d: int) -> void:
	_device = d as Device
	_fill()


func _layout() -> void:
	if not is_open():
		return
	var vs := get_viewport().get_visible_rect().size
	_wide = vs.x >= vs.y * 1.1
	# in „Einheiten“ bauen und als Ganzes skalieren: am Handy so groß, dass man es lesen kann, am Desktop wächst es nicht mit der Auflösung
	var k := vs.x / 560.0
	if _wide:
		k = minf(vs.x / 960.0, vs.y / (460.0 if mobile else 720.0))
	if not mobile:
		k = minf(k, Hud.desktop_ui_max())
	var area := vs / k
	var size := Vector2(minf(area.x - 24.0, 1000.0 if _wide else 640.0), minf(area.y - 24.0, 700.0 if _wide else 980.0))
	_panel.custom_minimum_size = size
	_panel.size = size
	_panel.scale = Vector2(k, k)
	_panel.position = (vs - size * k) * 0.5
	_fill()


# ---------------------------------------------------------------- Inhalt

func _fill() -> void:
	for i in _tabs.get_child_count():
		(_tabs.get_child(i) as Button).button_pressed = i == _page
	for i in _devices.get_child_count():
		(_devices.get_child(i) as Button).button_pressed = i == _device
	_tip.text = [tr("← → Reiter wechseln, H oder Esc schließt"), tr("L1 / R1 Reiter wechseln"), ""][_device]
	for c in _columns.get_children():
		_columns.remove_child(c)
		c.queue_free()
	_scroll.scroll_vertical = 0
	var cols: Array[VBoxContainer] = []
	var heights: Array[int] = []
	for i in 2 if _wide else 1:
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.size_flags_stretch_ratio = 1.0
		v.custom_minimum_size.x = 100
		v.add_theme_constant_override("separation", 16)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_columns.add_child(v)
		cols.append(v)
		heights.append(0)
	for g: Dictionary in PAGES[_page]["groups"]:
		var rows: Array[Dictionary] = []
		for r: Dictionary in g["rows"]:
			if _shown(r):
				rows.append(r)
		if rows.is_empty():
			continue
		var col := 1 if cols.size() > 1 and heights[1] < heights[0] else 0
		heights[col] += rows.size() + 1
		cols[col].add_child(_group(tr(g["head"]), rows))


func _shown(r: Dictionary) -> bool:
	if r.get("desktop", false) and not Fullscreen.available():
		return false
	return not r.has("keys") or not _keys(r).is_empty()


## Tasten der Zeile auf dem gezeigten Gerät.
func _keys(r: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var xbox := _device == Device.PAD and _is_xbox()
	for t: String in str(r["keys"][_device]).split(" ", false):
		t = t.replace("_", " ")
		if xbox:
			t = XBOX.get(t, t)
		if t != "":
			out.append(tr(t) if t in KEY_WORDS else t)
	return out


func _is_xbox() -> bool:
	for id in Input.get_connected_joypads():
		var n := Input.get_joy_name(id).to_lower()
		if n.contains("xbox") or n.contains("xinput") or n.contains("x-box"):
			return true
	return false


func _group(head: String, rows: Array[Dictionary]) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_label(head, 18, Hud.ACCENT))
	for r in rows:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(h)
		if r.has("keys"):
			var keys := HFlowContainer.new()
			keys.custom_minimum_size.x = 160
			keys.add_theme_constant_override("h_separation", 4)
			keys.add_theme_constant_override("v_separation", 4)
			keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(keys)
			for t in _keys(r):
				keys.add_child(Key.new(t, _device == Device.PAD))
		var t := VBoxContainer.new()
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		t.add_theme_constant_override("separation", 0)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(t)
		var what := _label(str(r["trick"]) if r.has("trick") else tr(r["name"]), 17, Color.WHITE)
		what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.add_child(what)
		var say: String = r.get("touch", r.get("text", "")) if _device == Device.TOUCH else r.get("text", "")
		if say != "":
			var l := _label(tr(say), 15, DIM)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			t.add_child(l)
	return v


# ---------------------------------------------------------------- Bedienung

func _process(delta: float) -> void:
	if not is_open():
		return
	var d := Input.get_axis("ui_up", "ui_down")
	if d != 0.0:
		_scroll.scroll_vertical += roundi(d * SCROLL_SPEED * delta)


func _input(event: InputEvent) -> void:
	if not is_open():
		return
	if event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag:
		return                                       # Knöpfe, Mausrad und Wischen macht Godot
	if event.is_pressed() and not event.is_echo() and not event is InputEventJoypadMotion:     # Stick scrollt nur (_process)
		if not mobile:                               # zeigt, was man gerade benutzt
			var d: int = Device.KEYS if event is InputEventKey else (Device.PAD if event is InputEventJoypadButton else _device)
			if d != _device:
				_set_device(d)
		if event.is_action_pressed("help") or event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause") or event.is_action_pressed("menu_start"):
			close()
		elif event.is_action_pressed("tab_next") or event.is_action_pressed("ui_right") or event.is_action_pressed("ui_focus_next"):
			_set_page(_page + 1)
		elif event.is_action_pressed("tab_prev") or event.is_action_pressed("ui_left"):
			_set_page(_page - 1)
	get_viewport().set_input_as_handled()            # nichts davon erreicht das Spiel dahinter

