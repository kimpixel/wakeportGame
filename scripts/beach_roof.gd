class_name BeachRoof
extends Node
## Dachkarte des Strands (gehört zu BeachWeather, nur Strand-Modus): tastet beim ersten Regen oder Schnee von oben ab, wo ein Dach ist,
## die Kacheln um die Kamera zuerst, über gut eine Sekunde verteilt. Damit regnet es nicht in Gebäude (roof.gdshaderinc). Neue Gebäude,
## Zelte und Schirme aus dem Blender-Master zählen von allein mit, sobald sie eine Kollision haben.

const CELL := 0.25                   # m
const BLOCK := 16                    # Zellen
const RAYS := 1100                   # je Bild
const MIN_H := 1.7                   # m über dem Boden: ab hier ist es ein Dach (kein Tisch)
const SKY := -100.0

var fx: BeachWeather
var _rect: Rect2
var _img: Image
var _tex: ImageTexture
var _todo: Array[Vector2i] = []
var _wait := 4                       # Bilder, bis die Physik die neuen Körper kennt
var _roofs := 0


func setup(f: BeachWeather) -> void:
	fx = f
	_rect = BeachWalk.AREA.merge(BeachWalk.WAY).grow(4.0)
	set_process(false)


func start() -> void:
	if _img or fx.weather.roof_ready:
		return
	var n := Vector2i((_rect.size / CELL).ceil())
	_img = Image.create(n.x, n.y, false, Image.FORMAT_RH)
	_img.fill(Color(SKY, 0.0, 0.0))
	_tex = ImageTexture.create_from_image(_img)
	for z in ceili(float(n.y) / BLOCK):
		for x in ceili(float(n.x) / BLOCK):
			_todo.append(Vector2i(x, z))
	var me := (Vector2(fx._center().x, fx._center().z) - _rect.position) / (CELL * BLOCK)
	_todo.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return me.distance_squared_to(a) > me.distance_squared_to(b))   # nächste hinten
	fx.set_roof(_tex, _rect)
	set_process(true)


func _process(_delta: float) -> void:
	_wait -= 1
	if _wait > 0:
		return
	var left := RAYS
	while left > 0 and not _todo.is_empty():
		var b: Vector2i = _todo.pop_back()
		for k in BLOCK * BLOCK:
			var c := b * BLOCK + Vector2i(k % BLOCK, k / BLOCK)
			if c.x >= _img.get_width() or c.y >= _img.get_height():
				continue
			var p := _rect.position + (Vector2(c) + Vector2(0.5, 0.5)) * CELL
			var y := fx.top_at(p.x, p.y)
			if y - maxf(Geo.height(p.x, p.y), 0.0) > MIN_H:
				_img.set_pixel(c.x, c.y, Color(y, 0.0, 0.0))
				_roofs += 1
		left -= BLOCK * BLOCK
	if _wait % 10 == 0 or _todo.is_empty():
		_tex.update(_img)
	if _todo.is_empty():
		set_process(false)
		fx.weather.roof_ready = true
		print("DACHKARTE %d x %d, %.0f m² Dach" % [_img.get_width(), _img.get_height(), _roofs * CELL * CELL])
