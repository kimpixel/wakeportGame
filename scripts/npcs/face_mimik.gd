class_name FaceMimik
extends RefCounted
## Mimik der benannten Strand-Figuren (BeachPeople): Lächeln und Zwinkern, jedes für sich und für jede Figur einzeln. Die Gesichtsformen
## stecken in den Modellen (tools/character/npc/mimik.mjs). Von selbst macht niemand etwas, das Spiel ruft es auf:
##   BeachPeople.mimik("ava").lachen()            lächelt 2,5 s         .lachen(4.0, 0.6)  4 s lang, nur leicht
##   BeachPeople.mimik("ava").zwinkern("l")       zwinkert mit dem linken Auge (Seite der Figur; "r" = rechts)
##   BeachPeople.mimik("ava").hold("lachen", 0.5) fester Wert bis zum nächsten hold(…, 0.0), für Standbilder
## Test und Film: --mimik=SEK@ID:lachen[,DAUER[,STÄRKE]];SEK@ID:zwinkern_l;…  (Sekunden ab dem Betreten des Strands), Log MIMIK …
## Cliff trägt seine Sonnenbrille: sein Zwinkern sieht man nicht, nur das Lächeln.

const LACHEN := "lachen"
const AUF := 0.45                    # s, bis das Lächeln da ist
const AB := 0.8                      # s, bis es wieder weg ist
const ZU := 0.09                     # s: Lid zu
const HALT := 0.13                   # s: bleibt zu
const OFFEN := 0.17                  # s: wieder auf

var _mesh: MeshInstance3D
var _shape := {}                     # Name -> Nummer der Form
var _hold := {}                      # Name -> fester Wert
var _run := {}                       # Name -> [Zeit, auf, halten, ab, Stärke, Wert beim Start]
var _now := {}                       # Name -> Wert


func _init(model: Node3D) -> void:
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if m.find_blend_shape_by_name(LACHEN) >= 0:
			_mesh = m
			for n: String in [LACHEN, "zwinkern_l", "zwinkern_r"]:
				_shape[n] = m.find_blend_shape_by_name(n)
				_now[n] = 0.0
			return


func lachen(dauer := 2.5, kraft := 1.0) -> void:
	_start(LACHEN, AUF, dauer, AB, kraft)


func zwinkern(seite := "l", kraft := 1.0) -> void:
	_start("zwinkern_" + seite, ZU, HALT, OFFEN, kraft)


func hold(was: String, wert: float) -> void:
	_hold[was] = wert


func step(delta: float) -> void:
	if _mesh == null or (_run.is_empty() and _hold.is_empty()):
		return
	for n: String in _shape:
		var v := 0.0
		if _run.has(n):
			var r: Array = _run[n]
			r[0] += delta
			var t: float = r[0]
			v = lerpf(r[5], r[4], smoothstep(0.0, r[1], t)) * (1.0 - smoothstep(0.0, r[3], t - float(r[1]) - float(r[2])))
			if t >= float(r[1]) + float(r[2]) + float(r[3]):
				_run.erase(n)
		if _hold.has(n):
			v = maxf(v, _hold[n])
			if _hold[n] <= 0.0:
				_hold.erase(n)
		if v != _now[n]:
			_now[n] = v
			_mesh.set_blend_shape_value(_shape[n], v)


## Läuft die Bewegung schon, geht es vom jetzigen Wert weiter.
func _start(was: String, auf: float, halten: float, ab: float, kraft: float) -> void:
	_run[was] = [0.0, auf, halten, ab, kraft, _now.get(was, 0.0)]


## Ablauf aus dem Test-Argument --mimik: [[Sekunde, ID, Name, Dauer, Stärke], …], nach Zeit sortiert
static func plan() -> Array:
	var out: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mimik="):
			for e in a.substr(8).split(";", false):
				var was := e.get_slice("@", 1)
				var w := was.get_slice(":", 1).split(",")
				out.append([e.to_float(), was.get_slice(":", 0), w[0], w[1].to_float() if w.size() > 1 else 2.5, w[2].to_float() if w.size() > 2 else 1.0])
	out.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	return out
