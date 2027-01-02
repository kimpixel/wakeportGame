class_name AchievementToast
extends Control
## Meldung „Geheimer Erfolg freigeschaltet“ (Mitte, unteres Drittel). Eine im HUD (beim Fahren) und eine am Strand (BeachWalk),
## dort ist das HUD aus.

const TIME := 4.5                    # s

var _panel: PanelContainer
var _name: Label
var _t := 0.0


func _init() -> void:
	anchor_right = 1.0
	anchor_top = 0.6                 # unter Trick-Name und Countdown, über dem Sturz-Panel
	anchor_bottom = 0.6
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_TOP_WIDE)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Hud.PANEL
	sb.set_corner_radius_all(14)
	sb.set_border_width_all(2)
	sb.border_color = Color(1.0, 0.82, 0.2)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 8
	sb.content_margin_bottom = 10
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	c.add_child(_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", -2)
	_panel.add_child(vb)
	_label(vb, tr("GEHEIMER ERFOLG FREIGESCHALTET"), 14, Color(1.0, 0.82, 0.2))
	_name = _label(vb, "", 34, Color.WHITE)
	set_process(false)


func _label(parent: Control, text: String, size_px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Hud.bold_font())
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l


func show_name(title: String) -> void:
	_name.text = title
	_t = TIME
	_panel.visible = true
	set_process(true)


## Gerade zu sehen?
func showing() -> bool:
	return _t > 0.0


## Größe wie die Leiste im HUD.
func fit(k: Vector2) -> void:
	_panel.pivot_offset = _panel.size * Vector2(0.5, 0.0)
	_panel.scale = k


func _process(delta: float) -> void:
	_t -= delta
	_panel.visible = _t > 0.0
	_panel.modulate.a = clampf(_t / 0.6, 0.0, 1.0) * clampf((TIME - _t) / 0.3, 0.0, 1.0)
	set_process(_panel.visible)
