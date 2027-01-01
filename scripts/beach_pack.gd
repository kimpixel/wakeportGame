class_name BeachPack
extends Node
## Nachladen im Browser: Figuren, die es nur im Strand-Modus gibt (NPCs, zusätzliche Badegäste, ihre Sachen), stecken nicht in der
## Spieldatei, sondern in strand.pck daneben und kommen erst bei „Strand erkunden“. Fortschritt, Abbrechen und Fehler zeigt dieselbe
## Ladeseite wie beim Start (SoftStart.seite, tools/web/huelle.html).
## Was hinein gehört, steht nur an einer Stelle: exclude_filter in export_presets.cfg; tools/build_strand_pack.gd packt genau das.
## Lokal aus dem Projekt gestartet ist alles da, dann passiert hier nichts.

const FILE := "strand.pck"
const DOWNLOAD := 0.45           # Anteil der Ladeseite wie beim Start, danach baut BeachWalk.enter auf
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

var busy := false                # lädt gerade oder wartet nach einem Fehler auf „Nochmal versuchen“

var _failed_now := false
var _req: HTTPRequest            # nur im Test am Desktop
var _js: JavaScriptObject        # Browser: Download in JavaScript (JS_LOADER)
var _file: FileAccess
var _got := 0
var _then: Callable


## Fehlen die Strand-Figuren noch?
static func missing() -> bool:
	return not ResourceLoader.exists(PROBE)


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Paket holen und danach then aufrufen. Ist es schon da, sofort.
func fetch(then: Callable) -> void:
	if not missing():
		then.call()
		return
	if busy:
		return
	_then = then
	busy = true
	_load()


func cancel() -> void:
	_stop()
	busy = false
	SoftStart.seite_weg(self)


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
	SoftStart.seite(self, tr("Strand wird geladen"), tr("Zurück"))
	_failed_now = false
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
	if not busy:
		return
	var wish := SoftStart.seite_wunsch()
	if wish == "zurueck" or Input.is_action_just_pressed("ui_cancel"):       # Gamepad
		cancel()
		return
	if _failed_now:
		if wish == "nochmal" or Input.is_action_just_pressed("ui_accept"):
			_load()
		return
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
		SoftStart.seite_stand(DOWNLOAD * got / all, tr("Strand wird geladen") + " (" + tr("%d von %d MB") % [roundi(got / 1e6), roundi(all / 1e6)] + ")")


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
	busy = false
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
	_failed_now = true
	SoftStart.seite_fehler(tr("Strand nicht geladen") + "\n" + tr("Bitte prüfe deine Internetverbindung."), tr("Nochmal versuchen"), tr("Zurück"))
