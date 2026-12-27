class_name BeachPack
extends CanvasLayer
## Nachladen im Browser: Figuren, die es nur im Strand-Modus gibt (NPCs, zusätzliche Badegäste, ihre Sachen), stecken nicht in der
## Spieldatei, sondern in strand.pck daneben und kommen erst bei „Strand erkunden“ (Fenster mit Fortschritt).
## Was hinein gehört, steht nur an einer Stelle: exclude_filter in export_presets.cfg; tools/build_strand_pack.gd packt genau das.
## Lokal aus dem Projekt gestartet ist alles da, dann passiert hier nichts.

const FILE := "strand.pck"
const PROBE := "res://assets/characters/npc/ava.glb"

## Im Browser lädt JavaScript: HTTPRequest liest dort je gezeichnetem Bild nur ein Stück (ca. 64 KB), bei wenigen Bildern je Sekunde
## dauert das ewig. _process holt mit take() ab, was seit dem letzten Bild ankam.
const JS_LOADER := """
window.strandLader = (function () {
	var c = new AbortController(), s = { got: 0, all: 0, done: false, error: '' }, parts = [];
	s.take = function () {
		var n = 0, o = 0;
		parts.forEach(function (p) { n += p.length; });
		var out = new Uint8Array(n);
		parts.forEach(function (p) { out.set(p, o); o += p.length; });
		parts = [];
		return out.buffer;
	};
	s.stop = function () { c.abort(); parts = []; };
	fetch('%s', { signal: c.signal }).then(function (r) {
		if (!r.ok) throw new Error('HTTP ' + r.status);
		s.all = Number(r.headers.get('content-length')) || 0;
		var reader = r.body.getReader();
		return (function next() {
			return reader.read().then(function (x) {
				if (x.done) { s.done = true; return; }
				parts.push(x.value);
				s.got += x.value.length;
				return next();
			});
		})();
	}).catch(function (e) { s.error = String(e); });
	return s;
})();
"""

static var test_url := ""        # Test --strand-paket=URL (Spiel mit --main-pack ohne Strand-Dateien gestartet)

var _dim: ColorRect
var _title: Label
var _text: Label
var _bar: ProgressBar
var _retry: Button
var _req: HTTPRequest            # nur im Test am Desktop
var _js: JavaScriptObject        # Browser: Download in JavaScript (JS_LOADER)
var _file: FileAccess
var _got := 0
var _then: Callable


## Fehlen die Strand-Figuren noch?
static func missing() -> bool:
	return not ResourceLoader.exists(PROBE)


func _init() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


func _ready() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.5)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.09, 0.95)
	sb.set_corner_radius_all(16)
	sb.border_width_bottom = 3
	sb.border_color = Hud.ACCENT
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 18
	sb.content_margin_bottom = 22
	panel.add_theme_stylebox_override("panel", sb)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_dim.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	_title = _label(box, 32, Hud.ACCENT)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(400, 22)
	_bar.show_percentage = false
	var back := StyleBoxFlat.new()
	back.bg_color = Color(1, 1, 1, 0.14)
	back.set_corner_radius_all(11)
	_bar.add_theme_stylebox_override("background", back)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Hud.ACCENT
	fill.set_corner_radius_all(11)
	_bar.add_theme_stylebox_override("fill", fill)
	box.add_child(_bar)
	_text = _label(box, 22, Color.WHITE)
	_retry = _button(box, tr("Nochmal versuchen"), _load)
	_button(box, tr("Zurück"), cancel)
	MenuNav.add_scope(_dim, 40)


func _label(box: Control, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 400
	box.add_child(l)
	return l


func _button(box: Control, text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(320, 56)
	b.add_theme_font_size_override("font_size", 24)
	b.add_theme_stylebox_override("focus", MenuNav.focus_box(4))
	b.pressed.connect(on_press)
	box.add_child(b)
	return b


## Paket holen und danach then aufrufen. Ist es schon da, sofort.
func fetch(then: Callable) -> void:
	if not missing():
		then.call()
		return
	if visible:
		return
	_then = then
	visible = true
	_load()


func cancel() -> void:
	_stop()
	visible = false


func _stop() -> void:
	if _req:
		_req.cancel_request()
		_req.queue_free()
		_req = null
	if _js:
		_js.stop()
		_js = null
	_file = null


func _load() -> void:
	_stop()
	_title.text = tr("Strand wird geladen")
	_text.text = ""
	_bar.value = 0.0
	_bar.visible = true
	_retry.visible = false
	_got = 0
	if OS.has_feature("web"):
		_file = FileAccess.open(_target(), FileAccess.WRITE)
		if _file == null:
			_failed("Datei")
			return
		JavaScriptBridge.eval(JS_LOADER % _url(), true)
		_js = JavaScriptBridge.get_interface("strandLader")
		return
	_req = HTTPRequest.new()
	_req.download_file = _target()
	_req.request_completed.connect(_done)
	add_child(_req)
	if _req.request(_url()) != OK:
		_failed("Anfrage")


## Browser: neben der Seite (auch in der PR-Vorschau), mit der Build-Version, damit nie ein altes Paket aus dem Cache kommt.
static func _url() -> String:
	if test_url != "":
		return test_url
	if not OS.has_feature("web"):
		return ""
	return str(JavaScriptBridge.eval("new URL('%s', document.baseURI).href" % FILE, true)) + "?v=" + (preload("res://scripts/ui/branch_label.gd") as GDScript).text().uri_encode()


## Browser: nur im Arbeitsspeicher (den Download merkt sich der Browser-Cache), nicht in user:// (Speicherplatz des Spielers).
static func _target() -> String:
	return "/tmp/" + FILE if OS.has_feature("web") else OS.get_cache_dir().path_join("wakethehack_" + FILE)


func _process(_delta: float) -> void:
	if _js:
		var ready: bool = _js.done                # vor dem Abholen fragen: danach kommt nichts mehr
		if str(_js.error) != "":
			_failed(str(_js.error))
			return
		if int(_js.got) > _got:
			var part := JavaScriptBridge.js_buffer_to_packed_byte_array(_js.take())
			_got += part.size()
			_file.store_buffer(part)
		_progress(_got, int(_js.all))
		if ready:
			_file.close()
			_stop()
			_mount()
	elif _req:
		_progress(_req.get_downloaded_bytes(), _req.get_body_size())


func _progress(got: int, all: int) -> void:
	if all > 0:
		_bar.value = 100.0 * got / all
		_text.text = tr("%d von %d MB") % [roundi(got / 1e6), roundi(all / 1e6)]


func _done(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_req.queue_free()
	_req = null
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_failed("%d/%d" % [result, code])
		return
	_mount()


func _mount() -> void:
	# nur Fehlendes ergänzen, nie Dateien des Spiels ersetzen
	if not ProjectSettings.load_resource_pack(_target(), false) or missing():
		_failed("Paket")
		return
	_add_uids()
	print("STRAND-PAKET geladen")
	visible = false
	_then.call()


## Die Spieldatei kennt die UIDs der nachgeladenen Texturen nicht: nachtragen, sonst je Textur eine Warnung (geladen wird sie trotzdem).
func _add_uids() -> void:
	for dir: String in ["res://assets/characters", PROBE.get_base_dir()]:
		for f in DirAccess.get_files_at(dir):
			var cfg := ConfigFile.new()
			if not f.ends_with(".import") or cfg.load(dir.path_join(f)) != OK:
				continue
			var id := ResourceUID.text_to_id(str(cfg.get_value("remap", "uid", "")))
			if id != ResourceUID.INVALID_ID and not ResourceUID.has_id(id):
				ResourceUID.add_id(id, dir.path_join(f.trim_suffix(".import")))


func _failed(why: String) -> void:
	push_warning("Strand-Paket nicht geladen (%s)" % why)
	_stop()
	_title.text = tr("Strand nicht geladen")
	_text.text = tr("Bitte prüfe deine Internetverbindung.")
	_bar.visible = false
	_retry.visible = true
	_retry.grab_focus()


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancel()
