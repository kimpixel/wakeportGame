extends Node
## ^ (Taste links neben der 1, Gewitter) ist auf der deutschen Tastatur eine Tottaste: die nächste Taste liefert unter Windows zwei
## Zeichen, und Godot meldet sie als zwei Tastendrücke im selben Bild. Der zweite brach den Szenario-Übergang ab, Z übersprang ein
## Szenario, P schaltete die Pause gleich wieder aus. Darum nur den ersten durchlassen. Beim Tippen in ein Textfeld nichts verwerfen.
## Muss als Letztes im Baum stehen (bekommt _input dann zuerst): main.gd hängt es mit INTERNAL_MODE_BACK an.

var _last := KEY_NONE
var _frame := -1


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _input(event: InputEvent) -> void:
	if TestRun.is_device(event) and TestRun.no_input():      # Test: niemand fährt aus Versehen mit
		get_viewport().set_input_as_handled()
		return
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or k.physical_keycode == KEY_NONE:
		return
	var f := Engine.get_process_frames()
	if k.physical_keycode == _last and f == _frame and not get_viewport().gui_get_focus_owner() is LineEdit:
		get_viewport().set_input_as_handled()
	_last = k.physical_keycode
	_frame = f
