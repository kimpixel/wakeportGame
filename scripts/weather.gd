class_name Weather
extends Node
## Wetter, Jahreszeit und Uhrzeit am Wakeport: Sonnenstand aus Datum/Uhrzeit (SunCalc),
## Licht, Himmel (shaders/sky.gdshader), Dunst, Bodennebel, Regen und Schnee. "Jetzt" übernimmt Datum
## und Uhrzeit des Rechners und holt das aktuelle Wetter am See (open-meteo.com, ohne Schlüssel).
##
## Szenarien (SCENARIOS): feste Kombinationen aus Datum, Uhrzeit, Wetter und Extras (Regenbogen,
## Kondensstreifen, Bodennebel). Jeder Start würfelt eins aus (main.gd), wählbar in den Einstellungen.

signal changed

# i18n-begin name
const PRESETS := [
	{"id": "sonnig", "name": "Sonnig", "cloud": 0.05, "rain": 0.0, "haze": 0.0, "wind": 2.5},
	{"id": "heiter", "name": "Heiter", "cloud": 0.35, "rain": 0.0, "haze": 0.0, "wind": 4.0},
	{"id": "bewoelkt", "name": "Bewölkt", "cloud": 0.65, "rain": 0.0, "haze": 0.1, "wind": 4.5},
	{"id": "bedeckt", "name": "Bedeckt", "cloud": 0.95, "rain": 0.0, "haze": 0.25, "wind": 4.0},
	{"id": "schauer", "name": "Schauer", "cloud": 0.6, "rain": 0.35, "haze": 0.15, "wind": 6.5},
	{"id": "regen", "name": "Regen", "cloud": 1.0, "rain": 1.0, "haze": 0.35, "wind": 5.5},
	{"id": "dunst", "name": "Dunst", "cloud": 0.4, "rain": 0.0, "haze": 1.0, "mist": 0.6, "wind": 0.7},
	{"id": "schnee", "name": "Schnee", "cloud": 0.9, "rain": 0.0, "haze": 0.35, "snow": 1.0, "wind": 2.0},
	{"id": "gewitter", "name": "Gewitter", "cloud": 1.0, "rain": 1.0, "haze": 0.3, "storm": 1.0, "wind": 15.0},
]
# i18n-end

## Szenarien: day = Tag im Jahr (2026), hour = deutsche Uhrzeit, preset = Wetter-id; Extras überschreiben
## das Wetter (cloud, rain, haze, mist = Bodennebel, rainbow, trails = Kondensstreifen, wet = Boden am Strand noch nass, beams = aufgerissene Wolkendecke mit langen Lichtstrahlen,
## front = abziehende Regenwolke gegenüber der Sonne, sonst klar, sun = so viel hellere, wärmere Sonne, hot = Hitzetag: viele Badegäste).
## wind = mittlerer Wind in m/s (nur Optik: Fahnen, Kleidung, Pflanzen; nie Wellen oder Fahrphysik).
## Reihenfolge = Thema (Taste Z, Auswahl und Tasten folgen ihr): Tag, Gewitter bis Aufklaren, Abend bis Nacht, Jahreszeiten. Neues dort einsortieren.
# i18n-begin name
const SCENARIOS := [
	# Tag: Morgen, Mittag, Nachmittag
	{"id": "earlybird", "name": "Early Bird Session", "day": 251, "hour": 8.75, "preset": "dunst", "mist": 1.0,
		"haze": 0.55, "cloud": 0.12, "wind": 0.6},
	{"id": "hochsommer", "name": "Hochsommer. Was für eine Hitze", "day": 187, "hour": 12.0, "preset": "sonnig",
		"haze": 0.25, "hot": 1.0, "wind": 1.7},
	{"id": "kondens", "name": "Chemtrails, oder Kondensstreifen? ;-)", "day": 160, "hour": 15.0, "preset": "sonnig",
		"trails": 1.0, "wind": 4.5},
	# Gewitter zieht durch und klart auf
	{"id": "gewitter", "name": "Gewitter – YOLO", "day": 205, "hour": 18.25, "preset": "gewitter"},
	{"id": "regen", "name": "Schöne Regen-Session", "day": 196, "hour": 16.5, "preset": "regen"},
	{"id": "strahlen", "name": "Wenn der Himmel aufreißt", "day": 172, "hour": 9.5, "preset": "heiter",
		"cloud": 0.3, "haze": 0.05, "beams": 1.0, "wind": 1.5},
	{"id": "regenbogen", "name": "Nach dem Schauer", "day": 200, "hour": 19.25, "preset": "schauer",
		"rain": 0.0, "cloud": 0.08, "haze": 0.02, "front": 1.0, "sun": 0.45, "wet": 0.15, "rainbow": 1.0, "wind": 0.6},
	# Abend bis Nacht
	{"id": "afterhour", "name": "After Hour Raley Session", "day": 230, "hour": 19.75, "preset": "sonnig"},
	{"id": "baumschatten", "name": "Sonne hinter den Bäumen", "day": 239, "hour": 19.25, "preset": "sonnig", "wind": 3.1},
	{"id": "blauestunde", "name": "Blaue Stunde", "day": 172, "hour": 21.9, "preset": "sonnig", "wind": 0.5},
	{"id": "nacht", "name": "Night Session", "day": 222, "hour": 22.75, "preset": "sonnig", "wind": 1.2},
	# Herbst und Winter
	{"id": "oktober", "name": "Goldener Oktober", "day": 285, "hour": 16.25, "preset": "heiter", "haze": 0.15, "wind": 7.0},
	{"id": "nikolaus", "name": "Nikolaus-Session", "day": 340, "hour": 15.0, "preset": "schnee", "eis": 1.0, "special": true},
	# Verrückt (special, auch Nikolaus): versteckt, in keiner Auswahl, nie zufällig, nicht mit Z (regular()). Zugang: BeachDream, Nikolaus über das
	# Datum (set_day), Entwickler-Tasten. 24. Oktober = Vesuv, Pompeji
	{"id": "lava", "name": "Der Boden ist Lava", "day": 297, "hour": 16.75, "preset": "bedeckt", "lava": 1.0, "special": true,
		"cloud": 0.72, "haze": 0.05, "wind": 2.6},
	# 7. Juli = Tag der Schokolade
	{"id": "schoko", "name": "Schoko-See, bitte mit Sahne", "day": 188, "hour": 16.5, "preset": "heiter", "schoko": 1.0, "special": true,
		"cloud": 0.36, "haze": 0.05, "wind": 1.6},
	# 20. Juli = erste Mondlandung
	{"id": "weltraum", "name": "Houston, wir haben einen Raley", "day": 201, "hour": 19.0, "preset": "sonnig", "weltall": 1.0, "special": true, "wind": 1.2},
]
# i18n-end
## Tasten je Szenario in der Reihenfolge der Liste (1 … 9, 0, dann die Taste links neben der 1 und die rechts neben der 0 = ß;
## Lage auf der Tastatur, nicht das Zeichen). Ab dem 13. Szenario dieselben Tasten noch einmal mit Umschalt.
## Neue Szenarien verschieben die Tasten: README nachziehen; verrückte hinten anhängen, dann bleibt alles, wo es ist.
const SCENARIO_KEYS: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_QUOTELEFT, KEY_MINUS]
## Ziffernblock: jedes Szenario eine eigene Taste (Nutzervorgabe, für Entwicklung und Demos): 1 … 9, 0, dann rechts von unten nach oben
## Enter, + und für die versteckten −, *, / und das Komma (die nur aus dem Projekt gestartet, nicht im Browser und in der Windows-Version). Enter und + / − dort starten also nicht und ändern nicht das Anlagen-Tempo. Die Ziffern brauchen Num an.
const SCENARIO_KEYS_PAD: Array[Key] = [KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_4, KEY_KP_5, KEY_KP_6, KEY_KP_7, KEY_KP_8, KEY_KP_9, KEY_KP_0,
	KEY_KP_ENTER, KEY_KP_ADD, KEY_KP_SUBTRACT, KEY_KP_MULTIPLY, KEY_KP_DIVIDE, KEY_KP_PERIOD]
## Plastische Wolken je Szenario: Größe (m je Kachel der Wolkenkarte), Höhe (m), Faktoren für Dicke, Ballengröße, Verwirbelung.
## Auch wolkenlose haben Werte: so lösen sich die Wolken beim Wechsel klein und hoch auf, statt nur zu verblassen.
const CLOUD_LOOK := {
	"": [3000.0, 750.0, 0.6, 0.7, 1.6],
	"regen": [6400.0, 330.0, 1.0, 1.3, 1.0],
	"oktober": [3900.0, 560.0, 1.0, 0.8, 1.2],
	"gewitter": [7600.0, 330.0, 1.0, 1.5, 0.7],
	"nikolaus": [5600.0, 300.0, 0.8, 1.6, 0.6],
	"lava": [5200.0, 420.0, 1.0, 1.1, 1.3],
	"schoko": [3600.0, 620.0, 0.9, 1.5, 0.7],
	"weltraum": [3000.0, 900.0, 0.5, 0.7, 1.6],
}
## Wasserfarbe je Szenario (Tiefe, flach/hell), "" = von Hand eingestelltes Wetter (Seeblau). Gewitter: Petrol im Shader.
const WATER_COLORS := {
	"": [Color(0.03, 0.13, 0.24), Color(0.1, 0.26, 0.4)],
	"afterhour": [Color(0.05, 0.15, 0.19), Color(0.21, 0.31, 0.31)],         # Abendsonne: warmes Blaugrün
	"earlybird": [Color(0.13, 0.2, 0.22), Color(0.3, 0.39, 0.39)],           # Morgendunst: silbrig, milchig
	"hochsommer": [Color(0.0, 0.23, 0.28), Color(0.06, 0.47, 0.48)],         # Mittagshitze: Türkis
	"regen": [Color(0.08, 0.14, 0.15), Color(0.18, 0.27, 0.27)],             # stumpfes Graugrün
	"nacht": [Color(0.01, 0.03, 0.07), Color(0.03, 0.08, 0.15)],             # fast schwarz
	"baumschatten": [Color(0.03, 0.11, 0.09), Color(0.12, 0.26, 0.19)],      # Waldsee: Flaschengrün
	"regenbogen": [Color(0.02, 0.18, 0.23), Color(0.1, 0.38, 0.4)],          # nach dem Regen klar: Petrol
	"blauestunde": [Color(0.04, 0.07, 0.21), Color(0.12, 0.19, 0.39)],       # Violettblau
	"oktober": [Color(0.08, 0.12, 0.1), Color(0.24, 0.27, 0.16)],            # Herbst: Olivbraun
	"kondens": [Color(0.02, 0.13, 0.31), Color(0.08, 0.29, 0.52)],           # tiefes Blau
	"gewitter": [Color(0.004, 0.06, 0.072), Color(0.015, 0.12, 0.135)],
	"strahlen": [Color(0.02, 0.17, 0.16), Color(0.1, 0.37, 0.31)],           # Smaragd
	"nikolaus": [Color(0.08, 0.13, 0.18), Color(0.23, 0.31, 0.37)],          # Stahlgrau
	"lava": [Color(0.05, 0.02, 0.015), Color(0.2, 0.05, 0.02)],              # nur im Übergang zu sehen, sonst rechnet der Shader (lava_see)
	"schoko": [Color(0.05, 0.02, 0.01), Color(0.2, 0.09, 0.04)],             # ebenso (schoko_see)
	"weltraum": [Color(0.008, 0.008, 0.03), Color(0.03, 0.03, 0.09)],        # ebenso (weltraum_see)
}
## Fester Platz jedes Szenarios auf der Wolkenkarte (unabhängig von der Reihenfolge oben, sonst änderte sich der Himmel). Neue hinten anhängen.
const CLOUD_PLACE := ["afterhour", "earlybird", "hochsommer", "regen", "nacht", "baumschatten", "regenbogen", "blauestunde", "oktober", "kondens", "gewitter", "strahlen", "nikolaus", "lava", "schoko", "weltraum"]
const NIKOLAUS_DAY := 340         # 6. Dezember: im Schnee fahren = geheimer Erfolg "nikolaus"
const NIKOLAUS_WAIT := 0.8        # s, so lange muss das Datum dort stehen: zieht man den Regler nur darüber hinweg, passiert nichts
const CITY_BEARING := 65.0        # Frankfurt (Stadt + Flughafen) von Raunheim aus: Lichtglocke am Nachthimmel
const VULKAN_BEARING := 45.0      # Vogelsberg (erloschener Vulkan nordöstlich): bricht im Szenario „Lava“ aus
const MIST_DENSITY := 0.012       # 1/m: Bodennebel direkt über dem Wasser bei mist = 1 (nach oben dünner, shaders/mist.gdshader)
const STORM_WIND := Vector3(0.38, 0.0, 0.16)   # Gewitter: Schräglage des Regens (je m Fall, nur Optik)
const API := "https://api.open-meteo.com/v1/forecast?latitude=%.4f&longitude=%.4f&current=weather_code,cloud_cover"

## Helligkeit für unbeleuchtete Materialien (Leine, Gischt, Regen): 1 am Tag, nachts dunkel – sonst leuchten sie.
static var lum := 1.0
## Wind jetzt (Welt, m/s, mit Böen) aus dem Wetter: eine Quelle für Fahnen, Kleidung und Pflanzen, in Shadern `wind_now`.
static var wind := Vector3(2.3, 0.0, 1.0)
static var WIND_SCALE := 1.0        # Faktor auf den Wetter-Wind (nur Optik)
static var wind_mean := 2.5          # mittlere Stärke ohne Böen (m/s)
## Fürs Wasser (Water._step_look), laufen im Übergang mit
static var water_deep := Color(0.03, 0.13, 0.24)
static var water_shallow := Color(0.1, 0.26, 0.4)
static var rain_look := 0.0
var _wind_t := 0.0
var _wind_phase := 0.0             # Flattern: schneller bei mehr Wind, darum aufsummiert (sonst Sprünge)
## Stärke der Feature-Spiegelung (Reflection Probes nehmen die Umgebung nur einmal auf): nachts gedämpft,
## sonst leuchten die nassen Features hell.
static var reflect := 1.0
## Dämmerung/Nacht: Features (fast weiß) abdunkeln, Bojen (Signalfarben, extra auffällig) leicht leuchten lassen
static var feature_light := 1.0
## Um so viel heller wird im Dunkeln belichtet (nur Browser, DARK_WEB)
static var night_exposure := 1.0
## Helligkeit ohne Tageslicht, **nur im Browser** (Nutzervorgabe: der Desktop ist abgestimmt und bleibt, wie er ist). Der Web-Renderer rechnet dunkle Töne
## viel dunkler, dort sah man beim Fahren nichts mehr: Fahrer, Features und Wasser müssen erkennbar sein. Je [Nacht, Blaue Stunde], dazwischen weich:
## Mond, Umgebungslicht, Himmel, seine Spiegelung, Features, Gischt/Seil, Belichtung, Wasserfarbe
const DARK := [1.0, 1.0, 1.0, 0.25, 0.12, 0.13, 1.0, 1.0]          # Desktop
const DARK_BEACH := 0.4            # Strand-Modus: so viel davon bei Mond und Umgebungslicht, dort sollen die Lampen wirken
const DARK_WEB := [[18.0, 11.0, 6.5, 1.0, 0.72, 0.6, 1.6, 2.5], [11.0, 5.8, 1.25, 1.0, 0.8, 0.55, 1.25, 1.0]]
static var buoy_glow := 0.0
static var _dim_mats: Array[StandardMaterial3D] = []
static var _glow_mats: Array[StandardMaterial3D] = []


## Material wird wie die Features abgedunkelt (z. B. der blaue Ball).
static func dim_at_night(m: StandardMaterial3D) -> void:
	m.set_meta("base", m.albedo_color)
	_dim_mats.append(m)
	_update_mats()


## Material leuchtet in der Dämmerung und nachts leicht in seiner Farbe (Bojen).
static func glow_at_night(m: StandardMaterial3D) -> void:
	m.emission_enabled = true
	m.emission = m.albedo_color
	_glow_mats.append(m)
	_update_mats()


static func _update_mats() -> void:
	for m in _dim_mats:
		var c: Color = m.get_meta("base")
		m.albedo_color = Color(c.r * feature_light, c.g * feature_light, c.b * feature_light, c.a)
		m.clearcoat = 0.6 * feature_light
	for m in _glow_mats:
		m.emission_energy_multiplier = buoy_glow

var year := 2026
var day := 218                    # Tag im Jahr
var hour := 19.75                 # deutsche Ortszeit
var preset := 0
var scenario := ""                # id des Szenarios ("" = von Hand eingestellt)
var live := false                 # "Jetzt": Uhrzeit läuft mit der Rechneruhr mit

## Jahreszeit und Stimmung für Leben am See (Ambient, Wildlife, Bathers), gesetzt in apply()
var warm := 1.0                   # 0 Mitte Januar … 1 Mitte Juli
var heat := 0.0                   # heißer Badetag (Sommer, Sonne, Nachmittag; Szenario hot): viele SUPs, Badegäste
var daylight := 1.0               # 0 Nacht … 1 Tag
var rain_now := 0.0
var wet_now := 0.0                  # nasser Boden am Strand: Regen oder Schauer gerade vorbei
var snow_now := 0.0
var storm := 0.0                  # Gewitter (Blitze: Storm)
var lava := 0.0                   # See aus Lava (Szenario „lava“, LavaFx): nur Optik, gefahren wird wie auf Wasser
var eis := 0.0                    # Treibeis und Features aus Eis (Nikolaus-Session, EisFx): nur Optik
var schoko := 0.0                 # See aus Schokolade, Features aus Waffel (Szenario „schoko“, SchokoFx): nur Optik
var weltall := 0.0                # See als Spiegel der Sterne, Features als Raumstation (Szenario „weltraum“, WeltraumFx): nur Optik
var nebel: Texture2D              # Nebelkarte dazu (WeltraumFx.nebel_karte), entsteht beim ersten Mal
var autumn := 0.0                 # Herbstfärbung der Laubbäume
var bare := 0.0                   # Laubbäume kahl (Winter)

var sun: DirectionalLight3D
var shadow_distance := 200.0     # Grafikqualität: 0 = keine Schatten
## Strand-Modus (BeachWalk): man steht direkt vor den Dingen. Schattenkarte nur auf die Nähe verteilt, dazu Kontaktschatten (SSAO, nur Forward+)
var near_light := false
static var NEAR_SHADOW_DIST := 90.0     # m
static var NEAR_SHADOW_BIAS := 0.6      # Versatz entlang der Normale; größer = Schatten löst sich von den Füßen
static var NEAR_SHADOW_BLUR := 2.0      # weicher Schattenrand (fest). Nicht über light_angular_distance: dessen Zufallssuche nach fernen Bäumen sprenkelt Figuren bei tiefer Sonne
static var NEAR_SUN := 1.15             # Sonne kräftiger, Himmelslicht schwächer: sonst sind Schatten auf dem hellen Sand kaum zu sehen
static var NEAR_AMBIENT := 0.68
static var NEAR_AO := 1.6               # Stärke der Kontaktschatten
static var NEAR_AO_LIGHT := 0.25        # wie weit sie auch in der Sonne wirken
static var BEAMS_ON := true             # Lichtstrahlen im Dunst (Strand-Modus)
static var GLOW_ON := true              # Lampen, Lichterketten und tiefe Sonne strahlen aus (Strand-Modus)
static var AO_ON := true                # Kontaktschatten in Ecken und unter Dingen (SSAO, Strand-Modus)
static var NEAR_BEAMS := 1.0            # Strand-Modus: Lichtstrahlen im Dunst (nur Forward+, ab Mittel), 0 = aus
static var RIDE_HAZE := 0.35            # Demo-Bild beim Fahren: Anteil dieses Dunstes, mehr = grauer in der Ferne
static var RIDE_BEAMS := 1.2            # … und wie stark die Sonne darin leuchtet (nur zur Sonne hin sichtbar)
static var NEAR_BEAM_FOG := 1.0         # Menge des Dunstes dafür (Faktor; mehr = deutlichere Strahlen, aber milchiger)
static var NEAR_GLOW := 1.0             # Strand-Modus: Lampen, Lichterketten und tiefe Sonne strahlen aus, 0 = aus
var shadow_splits := 4           # Grafikqualität: Schatten-Kaskaden (2 = jeder Schattenwerfer halb so oft gezeichnet)
var env: Environment
var _sky_mat: ShaderMaterial
var _rain: CPUParticles3D
var _sheets: Array[MeshInstance3D] = []   # Regenvorhänge im Gewitter (nah, fern)
var _spindrift: CPUParticles3D    # Sturmwehen: Gischtfahnen, die der Wind flach übers Wasser treibt
var _spindrift_mat: ShaderMaterial
# Sturmböen im Gewitter, räumlich gerechnet wie der Morgendampf (sturmboe.gdshader; nur Desktop ab Mittel, sonst die Fahnen aus Partikeln)
static var GUSTS_ON := true             # aus = frühere Fahnen
static var GUST_DENSITY := 0.14          # 1/m: wie dicht die Gischt ist
static var GUST_HEIGHT := 0.7           # m: so hoch reißt der Wind sie vom See
static var GUST_SPEED := 14.0           # m/s: Tempo der Fahnen
var _gusts: MeshInstance3D
var _gust_mat: ShaderMaterial
var _gust_ready := false                # Rauschbild gerechnet
var _gust_fade := 0.0
var _gust_way := 0.0
var _flash_dir := Vector3.UP
var volumetric := true            # Grafikqualität: volumetrischer Dunst im Gewitter (nur Desktop-Renderer)
var _snow: CPUParticles3D
var _fluff: CPUParticles3D        # Pappelflug im Mai (weiße Samenflocken)
var _ash: CPUParticles3D          # Ascheregen (Lava)
var _ash_mat: ShaderMaterial
var _under: DirectionalLight3D    # Lava: Schein des Sees von unten
var _look_lava := 0.0
var _look_eis := 0.0
var _look_schoko := 0.0
var _look_weltall := 0.0
var _before := ""                 # normales Szenario vor einem versteckten (next_scenario)
var _hand := {}                   # Wetter von Hand vor Nikolaus (preset, hour, extra): kommt wieder, sobald man das Datum weiterstellt
var _day_set := 0                 # zählt jedes Stellen des Datums
var _erupt_t := 99.0              # s seit dem letzten Ausbruch des Vulkans
var _drop_mat: ShaderMaterial
var _flake_mat: ShaderMaterial
var roof_ready := false            # Dachkarte des Strands fertig (BeachRoof), gilt danach auch beim Fahren
var roof_tex: Texture2D
var roof_rect := Rect2()
static var SHAFTS := 1.0                # Lichtstrahlen durch die Wolkenlücken (Szenario mit beams): Stärke, 0 = aus
static var SHAFT_HAZE := 1.0            # Dunst dafür: mehr = Strahlen auch in der Nähe
static var SHAFT_STEPS := 72.0         # Schritte der Strahlen durch den Dunst: mehr = glatter, langsamer
static var SHAFT_COVER := 0.43           # Wolkendecke: kleiner = mehr Wolken, weniger Lücken
## Plastische Wolken (shaders/wolken3d.gdshaderinc), nur Desktop-Renderer. SHAFT_COVER, VOL_THICK und VOL_DENSITY gelten für „Wenn der Himmel
## aufreißt“, die anderen Szenarien haben eigene Werte (_target) und verschieben sich um denselben Betrag mit.
static var VOL_ON := true                # aus = flache Wolkendecke
static var VOL_HALF := true              # aus = volle Auflösung und 1,6-mal so viele Schritte (für Vorführungen, sehr teuer)
static var VOL_LIFE := 1.0               # Wolken wachsen und schrumpfen: 0 = nur ziehen, mehr = schneller
static var BLEND_TIME := 2.8             # s, so lange verwandelt sich ein Szenario ins nächste (0 = sofort)
static var VOL_STEPS := 96.0            # Schritte durch die Wolke: mehr = feiner, langsamer
static var VOL_LIGHT_STEPS := 6.0        # Schritte zur Sonne (Schatten in der Wolke): mehr = genauer, langsamer
static var VOL_THICK := 650.0            # m Höhe der Wolkenschicht: mehr = höhere Türme
static var VOL_DENSITY := 0.03           # Dichte: mehr = fester und dunkler, weniger = duftig
static var VOL_PUFF := 0.6              # Stärke der großen Ballen
static var VOL_PUFF_SIZE := 1500.0       # Größe der Ballen
static var VOL_WISP := 0.45               # Stärke der Fetzen am Rand
static var VOL_WISP_SIZE := 420.0        # Größe der Fetzen
static var VOL_SWIRL := 200.0            # m, verwirbelt die Umrisse: 0 = glatt, viel = zerrissen
static var VOL_SUN := 1.0                # Sonnenlicht auf den Wolken
static var VOL_AMBIENT := 1.0            # Himmelslicht: hellt die Bäuche auf
static var VOL_RIM := 1.0                # leuchtende Ränder zur Sonne hin
static var VOL_FAR := 9000.0             # m, ab hier verschwinden sie im Dunst
static var VOL_WIND := 1.0               # Tempo, mit dem die Wolken ziehen und quellen
var _deck_tex: NoiseTexture2D
var _step_only := false           # Bild im Übergang: nur das Aussehen, changed nur am Anfang und in der Mitte
var _vol_ready := false
var _vol_load := 0                # fertige Rauschbilder
var _vol_fade := 0.0              # 0 flache … 1 plastische Wolken
var _now := {}                    # was man gerade sieht (_target, im Übergang gemischt)
var _from := {}                   # Übergang: Zustand beim Wechsel
var _blend := 1.0                 # 0 … 1, 1 = fertig
var _game_old := false            # erste Hälfte des Übergangs: Leute, Tiere und Blitze sind noch beim alten Wetter
var _leben := 0.0
var _soft_shadows := -1           # zuletzt gesetzte Weichheit der Sonnenschatten
var _look_storm := 0.0            # Gewitter-Optik (storm = gilt fürs Spiel: ganz oder gar nicht)
var _zug := Vector2.ZERO
var _ort := Vector2.ZERO          # derselbe Zug in Kacheln der Wolkenkarte (Größe je Szenario verschieden)
var _ort3 := Vector3.ZERO         # … und der Ballen
var _quellen := 0.0
var _shafts: MeshInstance3D
var _shaft_mat: ShaderMaterial
var _mist: MeshInstance3D
var _mist_mat: ShaderMaterial
var _sky_energy := 1.0
var _amb_energy := 1.0
var nacht: NachtFx                # Milchstraße und ihr Licht
var _sun_energy := 1.0
var _flash := 0.0                 # Blitz: hellt Himmel und Szene kurz auf (flash), Verlauf wie StrikeFx.pulse
var _flash_t := 0.0
var _extra := {}                  # Extras des Szenarios (überschreiben das Wetter)
var _http: HTTPRequest
var _compat := false
var _live_t := 0.0
var _anim_t := 0.0


## F4-Panel: geänderte Werte (NEAR_…) gleich anwenden.
static func debug_changed() -> void:
	(Engine.get_main_loop() as SceneTree).call_group("wetter", "apply")


## Schatten für die Nähe (Strand-Modus) bzw. die normalen Werte zum Fahren.
func _apply_near_light() -> void:
	var on := (near_light or DemoLook.ride_near()) and shadow_distance > 0.0
	if on:
		sun.directional_shadow_max_distance = minf(shadow_distance, NEAR_SHADOW_DIST if near_light else DemoLook.RIDE_SHADOW)
		sun.directional_shadow_split_1 = 0.07 if shadow_splits == 4 else 0.12
		sun.directional_shadow_split_2 = 0.2
		sun.directional_shadow_split_3 = 0.45
	else:
		sun.directional_shadow_split_1 = 0.1
		sun.directional_shadow_split_2 = 0.2
		sun.directional_shadow_split_3 = 0.5
	sun.directional_shadow_blend_splits = on
	sun.shadow_normal_bias = NEAR_SHADOW_BIAS if on else 2.0
	sun.shadow_bias = 0.03 if on else 0.1
	sun.shadow_blur = NEAR_SHADOW_BLUR if on and not _compat else 1.0
	# weicher Schattenrand mit wenigen Proben = Punktmuster (Fliegengitter) auf Gesichtern und Hälsen; beim Fahren wie im Projekt
	var weich: int = ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality")
	if on and not _compat:
		weich = RenderingServer.SHADOW_QUALITY_SOFT_HIGH if shadow_splits == 4 else RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
	if weich != _soft_shadows:            # nur bei Änderung: Godot baut dabei Shader neu (40 ms), im Übergang wäre das jedes Bild
		_soft_shadows = weich
		RenderingServer.directional_soft_shadow_filter_set_quality(weich)
	if on and sun.shadow_enabled:         # nicht nachts und bei dichten Wolken; der Web-Renderer ist schon kontrastreich
		sun.light_energy *= 1.0 if _compat else NEAR_SUN
		_sun_energy = sun.light_energy
		env.ambient_light_energy *= 0.9 if _compat else NEAR_AMBIENT
	env.ssao_enabled = on and AO_ON and not _compat
	env.ssao_radius = 0.35
	env.ssao_intensity = NEAR_AO
	env.ssao_power = 1.4
	env.ssao_light_affect = NEAR_AO_LIGHT
	_apply_glow()
	_apply_lamps()


## Birnen der Lichterketten am Strand (birne.gdshader): tags klares Glas, in der Dämmerung und nachts im Strand-Modus deutlich heller,
## sonst reicht es nicht zum Ausstrahlen.
static var _lamps: Array[ShaderMaterial] = []


static func lamp(m: ShaderMaterial) -> void:
	_lamps.append(m)


## Die Kette gibt es nicht mehr.
static func lamp_off(m: ShaderMaterial) -> void:
	_lamps.erase(m)


## 0 am Tag … 1 ab der Blauen Stunde: so dunkel, dass Lampen das Bild bestimmen.
func _dark() -> float:
	return 1.0 - smoothstep(0.2, 0.8, daylight)


## Lampen am Strand (BeachLamps, Lichterketten): 0 aus … 1 an, sobald die Sonne tief steht, bei Regen und im Gewitter.
var lamps := 0.0


func _apply_lamps() -> void:
	var on := (near_light or DemoLook.ride_near()) and volumetric and GLOW_ON and NEAR_GLOW > 0.0 and not _compat
	for m in _lamps:
		m.set_shader_parameter("kraft", lerpf(1.0, 9.0 if on else 4.0, lamps))
		m.set_shader_parameter("an", lamps)


## Ausstrahlen heller Stellen (Strand-Modus, ab Mittel). Die Schwelle liegt über hellem Sand und angestrahlter Kleidung im Shop:
## nur Sonne, Glanzlichter und Birnen strahlen aus. Nur Forward+: der Web-Renderer schneidet bei 1 ab,
## der Schein wird dort grünlich oder fehlt ganz.
func _apply_glow() -> void:
	var on := (near_light or DemoLook.ride_near() or _look_lava > 0.0 or _look_weltall > 0.0) and volumetric and GLOW_ON and NEAR_GLOW > 0.0 and not _compat
	env.glow_enabled = on
	if not on:
		return
	var night := maxf(_dark(), lamps * 0.6)
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_intensity = lerpf(0.35, 1.0, night) * NEAR_GLOW
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.35
	if _look_lava > 0.0:                    # glühende Risse, Funken und Flammen strahlen aus, auch beim Fahren
		env.glow_intensity = lerpf(env.glow_intensity if near_light or DemoLook.ride_near() else 0.0, 0.42 * LavaFx.GLOW, _look_lava)
		env.glow_hdr_threshold = lerpf(1.35, 1.0, _look_lava)
	if _look_weltall > 0.0:                 # Leuchtröhren, Spur und Sterne
		env.glow_intensity = lerpf(env.glow_intensity if near_light or DemoLook.ride_near() else 0.0, 0.55, _look_weltall)
		env.glow_hdr_threshold = lerpf(1.35, 0.95, _look_weltall)
	env.glow_hdr_scale = 2.0
	env.glow_hdr_luminance_cap = 14.0
	for i in 7:                             # Stufen: enger Schein und weicher Hof
		env.set_glow_level(i, [0.0, 0.8, 1.0, 0.7, 0.35, 0.0, 0.0][i])


func _ready() -> void:
	add_to_group("wetter")
	_compat = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load("res://shaders/sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_contact_shadows_allow = false
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 200.0
	add_child(sun)

	_rain = CPUParticles3D.new()
	_rain.amount = 900 if _compat else 2500
	_rain.lifetime = 1.1
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(22.0, 1.0, 22.0)
	_rain.direction = Vector3(0.08, -1.0, 0.0)
	_rain.spread = 2.0
	_rain.initial_velocity_min = 11.0
	_rain.initial_velocity_max = 13.0
	_rain.gravity = Vector3.ZERO
	var drop := BoxMesh.new()
	drop.size = Vector3(0.012, 0.45, 0.012)
	_drop_mat = ShaderMaterial.new()
	_drop_mat.shader = load("res://shaders/precip.gdshader")
	_drop_mat.set_shader_parameter("tint", Color(0.75, 0.8, 0.88, 0.45))
	drop.material = _drop_mat
	_rain.mesh = drop
	_rain.local_coords = false
	_rain.emitting = false
	add_child(_rain)

	_build_rain_sheets()
	_build_spindrift()
	# Schneeflocken: langsam, taumelnd, weite Sicht nach oben
	_snow = CPUParticles3D.new()
	_snow.amount = 700 if _compat else 1800
	_snow.lifetime = 7.0
	_snow.preprocess = 7.0
	_snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_snow.emission_box_extents = Vector3(24.0, 1.0, 24.0)
	_snow.direction = Vector3(0.15, -1.0, 0.05)
	_snow.spread = 25.0
	_snow.initial_velocity_min = 0.9
	_snow.initial_velocity_max = 1.6
	_snow.gravity = Vector3.ZERO
	_snow.angular_velocity_min = -90.0
	_snow.angular_velocity_max = 90.0
	_snow.scale_amount_min = 0.6
	_snow.scale_amount_max = 1.4
	var flake := QuadMesh.new()
	flake.size = Vector2(0.045, 0.045)
	_flake_mat = ShaderMaterial.new()
	_flake_mat.shader = _drop_mat.shader
	_flake_mat.set_shader_parameter("flake", true)
	_flake_mat.set_shader_parameter("tint", Color(0.95, 0.96, 1.0, 0.9))
	flake.material = _flake_mat
	_snow.mesh = flake
	_snow.local_coords = false
	_snow.emitting = false
	add_child(_snow)

	# Pappelflug (Mai): wenige große, langsam treibende Flocken
	_fluff = _snow.duplicate() as CPUParticles3D
	_fluff.amount = 120 if _compat else 260
	_fluff.direction = Vector3(1.0, -0.15, 0.4)
	_fluff.spread = 60.0
	_fluff.initial_velocity_min = 0.3
	_fluff.initial_velocity_max = 0.9
	_fluff.scale_amount_min = 1.0
	_fluff.scale_amount_max = 2.0
	_fluff.lifetime = 9.0
	_fluff.preprocess = 9.0
	_fluff.emission_box_extents = Vector3(22.0, 4.0, 22.0)
	_fluff.emitting = false
	add_child(_fluff)
	# Asche: graue Flocken, trudeln langsam herunter
	_ash = _snow.duplicate() as CPUParticles3D
	_ash.amount = 350 if _compat else 1000
	_ash.initial_velocity_min = 0.5
	_ash.initial_velocity_max = 1.1
	_ash.lifetime = 9.0
	_ash.preprocess = 9.0
	_ash.scale_amount_min = 0.5
	_ash.scale_amount_max = 1.6
	_ash_mat = _flake_mat.duplicate() as ShaderMaterial
	_ash_mat.set_shader_parameter("tint", Color(0.3, 0.26, 0.25, 0.85))
	_ash.material_override = _ash_mat
	_ash.emitting = false
	add_child(_ash)
	_under = DirectionalLight3D.new()
	_under.light_color = Color(1.0, 0.34, 0.09)
	_under.light_specular = 0.25
	_under.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_under.basis = Basis.looking_at(Vector3(0.25, 1.0, 0.15).normalized())     # scheint nach oben
	_under.shadow_contact_shadows_allow = false
	_under.visible = false
	add_child(_under)

	_build_mist()
	nacht = NachtFx.new()
	add_child(nacht)

	_http = HTTPRequest.new()
	_http.timeout = 8.0
	add_child(_http)
	_http.request_completed.connect(_on_weather)
	apply()


## Bodennebel: ein Quad über das ganze Bild (der Shader setzt es vor die Kamera und rechnet je Blickstrahl).
func _build_mist() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	_mist_mat = ShaderMaterial.new()
	_mist_mat.shader = load("res://shaders/mist.gdshader")
	_mist_mat.render_priority = 9                  # nach dem (transparenten) Wasser zeichnen
	_mist = MeshInstance3D.new()
	_mist.mesh = quad
	_mist.material_override = _mist_mat
	_mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mist.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))   # nie wegsortiert
	_mist.visible = false
	add_child(_mist)


## Wolkendecke mit Lücken und lange Lichtstrahlen (Extra beams, wolkendecke.gdshaderinc, lichtstrahlen.gdshader): erst gebaut, wenn ein
## Szenario sie braucht; sonst kostet es nichts.
func _apply_shafts(amount: float, to_sun: Vector3, color: Color, up: float) -> void:
	var on := amount > 0.0 and up > 0.05
	_sky_mat.set_shader_parameter("strahlen", amount if on else 0.0)
	if _shafts:
		_shafts.visible = on and SHAFTS > 0.0
	if not on:
		return
	if _shafts == null:
		_shaft_mat = ShaderMaterial.new()
		_shaft_mat.shader = load("res://shaders/lichtstrahlen.gdshader")
		_shaft_mat.render_priority = 10                # wie der Bodennebel: nach dem Wasser
		_shafts = _mist.duplicate() as MeshInstance3D
		_shafts.material_override = _shaft_mat
		_shafts.visible = SHAFTS > 0.0
		add_child(_shafts)
		for m: ShaderMaterial in [_sky_mat, _shaft_mat]:
			m.set_shader_parameter("decke_tex", _deck())
	for m: ShaderMaterial in ([_shaft_mat] if VOL_ON and not _compat else [_sky_mat, _shaft_mat]):
		m.set_shader_parameter("decke_menge", SHAFT_COVER)
	_shaft_mat.set_shader_parameter("sun_dir", to_sun)
	_shaft_mat.set_shader_parameter("licht", color.lerp(Color(1.0, 0.8, 0.52), 0.6))
	_shaft_mat.set_shader_parameter("kraft", SHAFTS * amount * up * (0.8 if _compat else 1.0))
	_shaft_mat.set_shader_parameter("dunst", 0.0038 * SHAFT_HAZE)
	_shaft_mat.set_shader_parameter("schritte", int(SHAFT_STEPS * (1.0 if VOL_HALF else 2.2)) if volumetric and not _compat else 24)


## Karte der Wolkendecke (wo Wolken stehen), für Himmel und Strahlen dieselbe.
func _deck() -> Texture2D:
	if _deck_tex:
		return _deck_tex
	var nz := FastNoiseLite.new()
	nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nz.seed = 7
	nz.frequency = 0.0055
	nz.fractal_octaves = 6
	nz.fractal_gain = 0.52
	nz.domain_warp_enabled = true
	nz.domain_warp_amplitude = 26.0
	nz.domain_warp_frequency = 0.011
	_deck_tex = NoiseTexture2D.new()
	_deck_tex.width = 1024
	_deck_tex.height = 1024
	_deck_tex.seamless = true
	_deck_tex.generate_mipmaps = true
	_deck_tex.noise = nz
	return _deck_tex


## Plastische Wolken: Rauschbilder beim ersten Bedarf (rechnen im Hintergrund), danach nur die Regler übertragen.
func _apply_volume(v: Dictionary) -> void:
	if _compat or DisplayServer.get_name() == "headless":
		return
	if VOL_ON and not _vol_ready:
		_vol_ready = true
		_sky_mat.set_shader_parameter("decke_tex", _deck())
		for e: Array in [["vol_form", 128, 0.04, 4], ["vol_fein", 64, 0.08, 3]]:
			var nz := FastNoiseLite.new()
			nz.noise_type = FastNoiseLite.TYPE_CELLULAR
			nz.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
			nz.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
			nz.seed = 11
			nz.frequency = e[2]
			nz.fractal_octaves = e[3]
			nz.fractal_gain = 0.5
			var tex := NoiseTexture3D.new()
			tex.width = e[1]
			tex.height = e[1]
			tex.depth = e[1]
			tex.seamless = true
			tex.invert = true                  # Mitte der Zellen = dicht: runde Ballen
			tex.noise = nz
			tex.changed.connect(func() -> void: _vol_load += 1)
			_sky_mat.set_shader_parameter(e[0], tex)
	var werte := {"vol_halb": VOL_HALF, "decke_menge": v["v_menge"], "decke_riss": v["beams"], "vol_schritte": int(VOL_STEPS * (1.0 if VOL_HALF else 1.6)), "vol_licht_schritte": int(VOL_LIGHT_STEPS * (1.0 if VOL_HALF else 1.35)),
		"vol_bauch": v["v_bauch"], "vol_dicke": v["v_dicke"], "vol_dichte": v["v_dichte"], "vol_ballen": v["v_ballen"], "vol_ballen_m": v["v_ballen_m"], "vol_weich": v["v_weich"], "decke_h": v["v_hoch"], "decke_weit": v["v_weit"],
		"vol_fetzen": v["v_fetzen"], "vol_fetzen_m": VOL_WISP_SIZE, "vol_wirbel": v["v_wirbel"] + 260.0 * _churn(), "vol_sonne": VOL_SUN, "vol_himmel": VOL_AMBIENT,
		"vol_saum": VOL_RIM, "vol_dunst": v["v_fern"]}
	if not VOL_ON:
		werte = {"decke_menge": SHAFT_COVER, "decke_riss": 1.0}
	for k: String in werte:
		_sky_mat.set_shader_parameter(k, werte[k])
	if _shaft_mat:                                      # dieselben Wolken für die Strahlen
		_shaft_mat.set_shader_parameter("decke_h", v["v_hoch"])
		_shaft_mat.set_shader_parameter("decke_weit", v["v_weit"])
		_shaft_mat.set_shader_parameter("decke_menge", v["v_menge"])


## Mitte des Übergangs = 1: Wolken werden durcheinandergewirbelt, wachsen und zerfallen im Zeitraffer.
func _churn() -> float:
	return sin(PI * _blend) if _blend < 1.0 else 0.0


func preset_names() -> Array:
	return PRESETS.map(func(p: Dictionary) -> String: return p["name"])


func find_preset(id: String) -> int:
	for i in PRESETS.size():
		if PRESETS[i]["id"] == id:
			return i
	return 0


# ---------------------------------------------------------------- Szenarien

## Szenario zu einer gedrückten Taste der Ziffernreihe oder des Ziffernblocks ("" = keine).
static func scenario_of_key(event: InputEvent) -> String:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return ""
	if k.keycode == KEY_MINUS:
		return ""                            # Tastaturen mit − rechts neben der 0: dort stellt sie das Anlagen-Tempo
	var i := SCENARIO_KEYS_PAD.find(k.keycode)
	if i < 0:
		i = SCENARIO_KEYS.find(k.physical_keycode)
		if i >= 0 and k.shift_pressed and i + SCENARIO_KEYS.size() < SCENARIOS.size():
			i += SCENARIO_KEYS.size()        # Umschalt ohne zweites Szenario (Rennen am Strand) = wie ohne
	if i < 0 or i >= SCENARIOS.size():
		return ""
	var id: String = SCENARIOS[i]["id"]
	return "" if is_special(id) and OS.has_feature("template") else id       # versteckte nur für Entwicklung und Demos: nicht im Web, nicht in der Windows-Version


## Die normalen Szenarien (Wetter, Jahreszeit, Uhrzeit): nur sie stehen in der Auswahl, werden gewürfelt und mit Z durchgeschaltet.
static func regular() -> Array:
	return SCENARIOS.filter(func(s: Dictionary) -> bool: return not s.has("special"))


static func is_special(id: String) -> bool:
	return find_scenario(id).has("special")


static func find_scenario(id: String) -> Dictionary:
	for s: Dictionary in SCENARIOS:
		if s["id"] == id:
			return s
	return {}


## Zufälliges normales Szenario (nicht wieder avoid).
static func random_scenario(avoid := "") -> String:
	var list := regular().filter(func(s: Dictionary) -> bool: return s["id"] != avoid)
	return list[randi() % list.size()]["id"]


## Das nächste normale in der Reihenfolge von SCENARIOS, nach dem letzten wieder das erste (Taste Z). Wetter von Hand: beginnt vorne.
## Aus einem versteckten geht es hinter dem weiter, das davor lief.
func next_scenario() -> String:
	var list := regular()
	var id := _before if is_special(scenario) else scenario
	for i in list.size():
		if list[i]["id"] == id:
			return list[(i + 1) % list.size()]["id"]
	return list[0]["id"]


## Das normale Szenario, aus dem man in ein verstecktes kam (nach Wetter von Hand: Hochsommer).
func regular_before() -> String:
	return _before if _before != "" else "hochsommer"


func scenario_name() -> String:
	return str(find_scenario(scenario).get("name", ""))


func set_scenario(id: String) -> void:
	var s := find_scenario(id)
	if s.is_empty() or (id == scenario and _blend < 1.0):    # läuft schon: nicht abbrechen
		return
	_hand = {}
	if _can_blend() and id != scenario:
		_from = _now.duplicate()
		_blend = 0.0
		_game_old = true
	else:
		_blend = 1.0
		_game_old = false
	if s.has("special") and not is_special(scenario):
		_before = scenario
	scenario = id
	live = false
	day = s["day"]
	hour = s["hour"]
	preset = find_preset(s["preset"])
	_extra = {}
	for k: String in ["cloud", "rain", "haze", "mist", "rainbow", "trails", "hot", "wind", "wet", "beams", "front", "sun", "lava", "eis", "schoko", "weltall"]:
		if s.has(k):
			_extra[k] = s[k]
	apply()


## Weicher Übergang zum nächsten Szenario nur mit plastischen Wolken am Desktop; der erste Aufbau und Tests beim Start springen.
func _can_blend() -> bool:
	return BLEND_TIME > 0.0 and VOL_ON and not _compat and not _now.is_empty() and _anim_t > 0.5


## Alles, was das Aussehen des Wetters bestimmt, als Zahlen: so lässt sich ein Szenario ins andere überblenden.
func _target() -> Dictionary:
	var p: Dictionary = PRESETS[preset]
	var z := {}
	for k: String in ["cloud", "rain", "haze", "mist", "snow", "rainbow", "trails", "front", "storm", "wind", "sun", "beams", "wet", "lava", "eis", "schoko", "weltall"]:
		z[k] = _val(p, k)
	var sp := sun_position()
	z["el"] = sp.x
	z["az"] = deg_to_rad(sp.y)
	var l := _leaves()
	z["autumn"] = l.x
	z["bare"] = maxf(l.y, 0.8 * z["lava"])              # verbrannt: fast kahl
	var wc: Array = DemoLook.morning_water(scenario, WATER_COLORS.get(scenario, WATER_COLORS[""]))
	for i in 2:
		z["w%d_r" % i] = wc[i].r
		z["w%d_g" % i] = wc[i].g
		z["w%d_b" % i] = wc[i].b
	# Plastische Wolken: Bedeckung (kleiner = mehr), Höhe der Schicht, Dichte
	var c := maxf(z["cloud"], DemoLook.morning_clouds(scenario))
	# Bis 0,2 wolkenlos wie immer (sonnige Szenarien): die Wolken schrumpfen dann im Übergang ganz weg
	z["v_menge"] = lerpf(lerpf(1.0, lerpf(0.8, 0.27, pow(c, 0.8)), smoothstep(0.2, 0.3, c)), 0.43, z["beams"]) + SHAFT_COVER - 0.43
	z["v_dicke"] = lerpf(lerpf(420.0 + 260.0 * c, 1000.0, z["storm"]), 650.0, z["beams"]) * VOL_THICK / 650.0
	z["v_bauch"] = maxf(0.24 * z["storm"], 0.4 * z["rain"] * (1.0 - z["storm"]) * (1.0 - z["beams"]))
	z["v_dichte"] = lerpf(0.03, 0.011, z["storm"]) * VOL_DENSITY / 0.03
	z["v_weich"] = lerpf(0.16, 0.75, z["storm"])
	z["v_fern"] = lerpf(1.0, 0.5, z["storm"]) * VOL_FAR
	z["v_ballen"] = VOL_PUFF
	z["v_ballen_m"] = VOL_PUFF_SIZE
	z["v_fetzen"] = lerpf(VOL_WISP, 0.25, z["storm"])
	z["v_wirbel"] = VOL_SWIRL
	z["v_weit"] = 5200.0
	z["v_hoch"] = 420.0
	z["v_x"] = 0.0
	z["v_y"] = 0.0
	if z["beams"] < 1.0:
		# Jedes Szenario hat seinen eigenen Himmel: anderer Platz auf der Wolkenkarte, andere Größe und Höhe (CLOUD_LOOK). Im
		# Übergang ziehen, wachsen und zerreißen die Wolken dadurch sichtbar
		var i := CLOUD_PLACE.find(scenario) + 1
		z["v_x"] = cos(i * 2.4) * 0.14
		z["v_y"] = sin(i * 2.4) * 0.14
		var look: Array = CLOUD_LOOK.get(scenario, CLOUD_LOOK[""])
		z["v_weit"] = look[0]
		z["v_hoch"] = look[1]
		z["v_dicke"] *= look[2]
		z["v_ballen_m"] *= look[3]
		z["v_wirbel"] *= look[4]
	return z


## Übergang: k 0 … 1. Der Wind ist zur Hälfte schon da (dann wechseln Leute und Herumfliegendes), Regen und Regenbogen kommen erst mit den Wolken.
func _mixed(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var z := {}
	for n: String in b:
		var t := smoothstep(0.0, 1.0, k)
		if n == "wind":
			t = minf(k * 2.0, 1.0)
		elif n in ["rain", "snow", "rainbow", "trails", "beams"]:
			t = smoothstep(0.35, 1.0, k) if b[n] > a[n] else smoothstep(0.0, 0.6, k)
		z[n] = lerp_angle(a[n], b[n], t) if n == "az" else lerpf(a[n], b[n], t)
	# von/zu wolkenlos: gleich an der Grenze anfangen, wo die ersten Wolken entstehen, sonst passiert die halbe Zeit nichts
	z["v_menge"] = lerpf(minf(a["v_menge"], 0.84), minf(b["v_menge"], 0.84), smoothstep(0.0, 1.0, k))
	if a["v_menge"] > 0.98 and b["v_menge"] > 0.98:
		z["v_menge"] = 1.0
	return z


## Gerade im Nikolaus-Schnee (geheimer Erfolg "nikolaus").
func is_nikolaus() -> bool:
	return day == NIKOLAUS_DAY and PRESETS[preset]["id"] == "schnee"


# ---------------------------------------------------------------- von Hand

## Bleibt das Datum auf dem 6. Dezember stehen, beginnt die Nikolaus-Session (ihr versteckter Zugang, Nutzervorgabe).
func set_day(d: int) -> void:
	day = clampi(d, 1, 365)
	live = false
	scenario = ""
	if not _hand.is_empty():
		preset = _hand["preset"]
		hour = _hand["hour"]
		_extra = _hand["extra"]
		_hand = {}
	apply()
	_day_set += 1
	if day == NIKOLAUS_DAY:
		get_tree().create_timer(NIKOLAUS_WAIT).timeout.connect(_nikolaus.bind(_day_set))      # läuft auch in der Pause


func _nikolaus(n: int) -> void:
	if n != _day_set or day != NIKOLAUS_DAY or scenario != "":      # inzwischen etwas anderes gewählt
		return
	var old := {"preset": preset, "hour": hour, "extra": _extra}
	set_scenario("nikolaus")
	_hand = old
	print("NIKOLAUS über das Datum")


func set_hour(h: float) -> void:
	hour = clampf(h, 0.0, 24.0)
	if not _hand.is_empty():
		_hand["hour"] = hour
	live = false
	scenario = ""
	apply()


func set_preset(i: int) -> void:
	preset = clampi(i, 0, PRESETS.size() - 1)
	scenario = ""
	_hand = {}
	_extra = {}
	apply()


## Heute/jetzt: Datum und Uhrzeit vom Rechner, Wetter live vom See (falls erreichbar).
func set_now() -> void:
	live = true
	_hand = {}
	scenario = ""
	_extra = {}
	_sync_clock()
	apply()
	_http.cancel_request()
	_http.request(API % [SunCalc.LAT, SunCalc.LON])


func _sync_clock() -> void:
	var now := Time.get_datetime_dict_from_system()
	year = int(now["year"])
	day = SunCalc.day_of_year(year, int(now["month"]), int(now["day"]))
	hour = float(now["hour"]) + float(now["minute"]) / 60.0


func _on_weather(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var data: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not (data is Dictionary) or not data.has("current"):
		return
	var cur: Dictionary = data["current"]
	var wc := int(cur.get("weather_code", 0))
	var cover := float(cur.get("cloud_cover", 0.0))
	var id := "sonnig"
	if (wc >= 71 and wc <= 77) or wc == 85 or wc == 86:
		id = "schnee"
	elif wc >= 80 and wc <= 82:
		id = "schauer"
	elif wc >= 51:
		id = "regen"                       # Niesel, Regen, Gewitter
	elif wc == 45 or wc == 48:
		id = "dunst"
	elif cover > 85.0 or wc == 3:
		id = "bedeckt"
	elif cover > 50.0 or wc == 2:
		id = "bewoelkt"
	elif cover > 15.0 or wc == 1:
		id = "heiter"
	preset = find_preset(id)
	apply()


func date_text() -> String:
	return SunCalc.date_text(year, day)


func time_text() -> String:
	var m := int(round(hour * 60.0)) % (24 * 60)
	return "%02d:%02d" % [m / 60, m % 60]


## Sonnenstand (Höhe, Azimut in Grad) für die eingestellte Zeit.
func sun_position() -> Vector2:
	var utc := hour - SunCalc.utc_offset(year, day)
	var d := day
	if utc < 0.0:
		utc += 24.0
		d -= 1
	return SunCalc.position(maxi(d, 1), utc)


func _val(p: Dictionary, key: String) -> float:
	return float(_extra.get(key, p.get(key, 0.0)))


## Was fürs Spiel gilt (Leute, Tiere, Blitze, nasser Sand): immer ganz das eine oder das andere Wetter, nie halb.
func _apply_game(z: Dictionary) -> void:
	storm = z["storm"]
	lava = z["lava"]
	eis = z["eis"]
	schoko = z["schoko"]
	weltall = z["weltall"]
	rain_now = z["rain"]
	wet_now = maxf(z["rain"], z["wet"])
	snow_now = z["snow"]
	autumn = z["autumn"]
	bare = z["bare"]
	daylight = smoothstep(-8.0, 8.0, z["el"])
	lamps = maxf(1.0 - smoothstep(0.7, 0.85, daylight), maxf(storm, maxf(smoothstep(0.15, 0.35, rain_now), maxf(lava, weltall))))
	warm = 0.5 - 0.5 * cos(TAU * (day - 20) / 365.0)
	var afternoon := smoothstep(10.0, 13.0, hour) * (1.0 - smoothstep(19.0, 21.0, hour))
	heat = clampf(smoothstep(0.75, 0.97, warm) * afternoon * (1.0 - z["cloud"]) * (1.0 - z["rain"]) * 1.3, 0.0, 1.0)
	heat = maxf(heat, _val(PRESETS[preset], "hot"))
	heat *= 1.0 - weltall                                 # niemand badet im Weltraum


func apply() -> void:
	if env == null:
		return
	var ziel := _target()
	var v := ziel if _blend >= 1.0 else _mixed(_from, ziel, _blend)
	_now = v
	var cloud: float = v["cloud"]
	var rain: float = v["rain"]
	var haze: float = v["haze"]
	var mist: float = v["mist"]
	var snow: float = v["snow"]
	var el: float = v["el"]
	var az: float = v["az"]
	var flat := Geo.rel_to_game(sin(az), cos(az))
	var to_sun := Vector3(flat.x * cos(deg_to_rad(el)), sin(deg_to_rad(el)), flat.y * cos(deg_to_rad(el))).normalized()
	var dayf := smoothstep(-8.0, 8.0, el)                 # Dämmerung bis Tag
	var golden := 1.0 - smoothstep(2.0, 22.0, el)         # tiefe Sonne: warmes Licht
	if el < -6.0:
		golden *= smoothstep(-14.0, -6.0, el)
	elif el > 0.0:
		golden = maxf(golden, mist * 0.7)                 # Morgennebel: goldenes Gegenlicht
	# Mond (Vollmond gegenüber der Sonne, fest 35° hoch) und Lichtglocke von Frankfurt
	var moon := (Vector3(-to_sun.x, 0.0, -to_sun.z).normalized() * cos(deg_to_rad(35.0))
		+ Vector3.UP * sin(deg_to_rad(35.0)))
	var cb := deg_to_rad(CITY_BEARING)
	var city := Geo.rel_to_game(sin(cb), cos(cb)).normalized()
	_sky_mat.set_shader_parameter("sun_dir", to_sun)
	_sky_mat.set_shader_parameter("moon_dir", moon)
	_sky_mat.set_shader_parameter("city_dir", Vector3(city.x, 0.0, city.y))
	var vb := deg_to_rad(VULKAN_BEARING)
	var berg := Geo.rel_to_game(sin(vb), cos(vb)).normalized()
	_sky_mat.set_shader_parameter("vulkan_dir", Vector3(berg.x, 0.0, berg.y))
	var lava_l: float = v["lava"]
	_look_lava = lava_l
	RenderingServer.global_shader_parameter_set("lava", lava_l)
	_look_eis = v["eis"]
	RenderingServer.global_shader_parameter_set("eis", _look_eis)
	var schoko_l: float = v["schoko"]
	_look_schoko = schoko_l
	RenderingServer.global_shader_parameter_set("schoko", schoko_l)
	var all_l: float = v["weltall"]
	_look_weltall = all_l
	RenderingServer.global_shader_parameter_set("weltall", all_l)
	if ziel["weltall"] > 0.0 and nebel == null:
		var zf := Geo.rel_to_game(sin(ziel["az"]), cos(ziel["az"]))
		var ze := deg_to_rad(ziel["el"])
		nebel = WeltraumFx.nebel_karte(self, Vector3(zf.x * cos(ze), sin(ze), zf.y * cos(ze)), Vector3(berg.x, 0.0, berg.y))
		_sky_mat.set_shader_parameter("all_karte", nebel)
	_sky_mat.set_shader_parameter("vol_blitz_farbe", Color(0.62, 0.7, 1.0).lerp(Color(1.5, 0.36, 0.05), smoothstep(0.0, 0.2, lava_l)))
	_sky_mat.set_shader_parameter("day", dayf)
	_sky_mat.set_shader_parameter("golden", golden)
	_sky_mat.set_shader_parameter("cloud", cloud)
	_sky_mat.set_shader_parameter("rain", rain)
	_sky_mat.set_shader_parameter("snow", snow)
	_sky_mat.set_shader_parameter("rainbow", v["rainbow"])
	_sky_mat.set_shader_parameter("trails", v["trails"])
	_sky_mat.set_shader_parameter("front", v["front"])
	var storm_l: float = v["storm"]
	_look_storm = storm_l
	wind_mean = v["wind"]
	rain_look = rain
	water_deep = Color(v["w0_r"], v["w0_g"], v["w0_b"])
	water_shallow = Color(v["w1_r"], v["w1_g"], v["w1_b"])
	_step_wind(0.0)
	_sky_energy = 1.0 - (0.05 if _compat else 0.42) * storm_l                      # Gewitter: düster
	RenderingServer.global_shader_parameter_set("storm", storm_l)
	var dusk := smoothstep(0.3, 1.0, dayf)                # 0 ab Blauer Stunde bis Nacht, 1 am Tag
	var dunkel := 1.0 - dusk
	var dark: Array[float] = []
	dark.assign(DARK)
	if _compat:
		for i in 8:
			dark[i] = lerpf(DARK[i], lerpf(DARK_WEB[0][i], DARK_WEB[1][i], smoothstep(0.0, 0.26, dayf)), (1.0 - lava_l) * (1.0 - schoko_l) * (1.0 - all_l))
	if _compat and near_light:
		dark[0] *= DARK_BEACH
		dark[1] = maxf(dark[1] * DARK_BEACH, 1.0)
	night_exposure = lerpf(1.0, dark[6], dunkel)
	water_deep = water_deep.lerp(water_deep * dark[7], dunkel)
	water_shallow = water_shallow.lerp(water_shallow * dark[7], dunkel)
	_sky_mat.set_shader_parameter("energy", _sky_energy * lerpf(1.0, dark[2], dunkel))
	_sky_mat.set_shader_parameter("radiance", lerpf(dark[3], 1.0, dusk))

	# Licht: Sonne, nachts schwaches Mondlicht
	var up := smoothstep(-2.0, 6.0, el)
	var dir := to_sun
	var color := Color(1.0, 0.97, 0.92).lerp(Color(1.0, 0.6, 0.35), golden)
	color = color.lerp(Color(1.0, 0.86, 0.62), minf(float(v["sun"]) * 1.5, 1.0))
	var energy := up * (1.0 - 0.7 * cloud) * (1.0 + float(v["sun"]))
	if up < 0.05:
		dir = moon
		color = Color(0.55, 0.65, 1.0)
		energy = 0.035 * dark[0] * (1.0 - 0.7 * cloud)    # schwach: helle Flächen (Features, Sand) wirken sonst wie beleuchtet
	if dir.y < 0.05:
		dir = (dir + Vector3.UP * (0.05 - dir.y)).normalized()     # Schatten nicht endlos lang
	sun.basis = Basis.looking_at(-dir)
	sun.light_color = color
	sun.light_specular = 0.05 if up < 0.05 else 0.5          # Mond: kaum Glanzflecken auf den nassen Features
	sun.light_energy = energy * (0.8 if _compat else 1.0)   # Web-Renderer (Compatibility): Wasser sonst grell
	sun.light_energy *= 1.0 - (0.6 if _compat else 0.88) * storm_l                   # Gewitter: kaum gerichtetes Licht, Fahrer und Features düster
	sun.light_color = sun.light_color.lerp(Color(1.0, 0.36, 0.14), lava_l)          # durch den Rauch: rote Sonne
	sun.light_energy *= 1.0 + 0.9 * lava_l
	sun.light_color = sun.light_color.lerp(Color(0.9, 0.95, 1.0), 0.75 * _look_eis)      # durch die Schneewolken: kaltes Licht, sonst wird der Schnee rosa
	sun.light_color = sun.light_color.lerp(Color(1.0, 0.9, 0.84), 0.6 * schoko_l)
	sun.light_color = sun.light_color.lerp(Color(0.9, 0.94, 1.0), all_l)             # ohne Luft: hartes, weißes Licht
	sun.light_energy *= 1.0 - 0.25 * all_l
	_under.visible = lava_l > 0.0
	_under.light_energy = 0.55 * lava_l * LavaFx.LIGHT
	_sun_energy = sun.light_energy
	sun.shadow_enabled = up >= 0.05 and energy > 0.08 and cloud < 0.85 and shadow_distance > 0.0
	sun.shadow_opacity = 1.0 - smoothstep(0.7, 0.85, cloud)      # verschwindet weich, wenn sich der Himmel zuzieht
	sun.directional_shadow_max_distance = maxf(shadow_distance, 1.0)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if shadow_splits == 2 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS

	# Umgebungslicht: Himmel + neutrales Grau, nachts dunkel, bei Wolken weicher; Schnee hellt auf
	env.ambient_light_color = Color(0.62, 0.6, 0.55).lerp(Color(0.09, 0.11, 0.2), 1.0 - dayf).lerp(Color(0.4, 0.49, 0.55) * maxf(dayf, 0.15), storm_l)   # Gewitter: kühl
	env.ambient_light_sky_contribution = 0.45
	env.ambient_light_energy = (lerpf(0.12, 1.0, dayf) * (1.0 + 0.3 * cloud + 0.25 * snow)
		* (0.7 if _compat else 1.0) * (1.0 - (0.35 if _compat else 0.9) * storm_l))
	env.ambient_light_color = env.ambient_light_color.lerp(Color(0.62, 0.27, 0.17), lava_l)
	env.ambient_light_color = env.ambient_light_color.lerp(Color(0.74, 0.58, 0.62), schoko_l)
	env.ambient_light_color = env.ambient_light_color.lerp(Color(0.34, 0.32, 0.56), all_l)
	env.ambient_light_energy *= 1.0 + (0.9 if _compat else -0.2) * all_l
	env.ambient_light_energy *= 1.0 - 0.25 * lava_l
	if _compat:
		env.ambient_light_energy *= 1.0 + 1.1 * lava_l                             # im Browser fehlen Rauch und Glow, sonst zu dunkel
	env.ambient_light_energy *= lerpf(1.0, dark[1], dunkel)
	if not _game_old:
		_apply_game(ziel)                                 # vor dem Strandlicht: das braucht Tageslicht und Lampen
	_apply_near_light()
	nacht.apply(_sky_mat, dayf, 1.0 - cloud, near_light)
	var stern := nacht.sternlicht(near_light)             # Milchstraße: etwas helleres, bläulich weißes Umgebungslicht
	env.ambient_light_color = env.ambient_light_color.lerp(Color(0.2, 0.23, 0.3), minf(0.5 * stern, 1.0))
	env.ambient_light_energy *= 1.0 + 2.4 * stern
	_amb_energy = env.ambient_light_energy
	env.tonemap_exposure = (0.9 if _compat else 1.0) * lerpf(0.9, 1.0, dayf) * night_exposure
	# Dunst, Regen und Schnee: kürzere Sicht
	var hor := Color(0.7, 0.78, 0.88).lerp(Color(0.03, 0.04, 0.07), 1.0 - dayf)
	hor = hor.lerp(Color(0.55, 0.57, 0.6) * maxf(dayf, 0.06), cloud * 0.7)
	hor = hor.lerp(Color(0.92, 0.83, 0.66) * maxf(dayf, 0.06), mist * 0.6)   # Morgennebel: hell, warm
	hor = hor.lerp((Color(0.42, 0.49, 0.53) if _compat else Color(0.22, 0.28, 0.3)) * maxf(dayf, 0.06), storm_l * 0.85)  # Gewitter: dunkler, bläulicher Regendunst
	hor = hor.lerp(Color(0.17, 0.04, 0.014), lava_l)                         # Rauch, von der Glut beschienen
	hor = hor.lerp(Color(0.93, 0.6, 0.67), schoko_l * 0.9)                   # Schoko-See: rosa Ferne
	hor = hor.lerp(Color(0.03, 0.02, 0.075), all_l)
	if _compat:
		hor = hor * 0.75
	env.fog_light_color = hor
	env.fog_density = 0.00022 + haze * 0.0045 + rain * 0.002 + snow * 0.002 + storm_l * 0.0002 + lava_l * 0.0011
	env.fog_sun_scatter = (haze * 0.08 + mist * 0.12) * up
	env.fog_density *= 1.0 - 0.4 * all_l
	# Bodennebel über dem Wasser (_build_mist)
	_mist.visible = mist > 0.0
	_mist_mat.set_shader_parameter("density", MIST_DENSITY * mist)
	_mist_mat.set_shader_parameter("mist_color", Color(0.86, 0.8, 0.7) * lerpf(0.15, 1.0, dayf))
	_mist_mat.set_shader_parameter("sun_color", color * up)
	_mist_mat.set_shader_parameter("sun_dir", to_sun)
	# Himmel nur bei Dunst eintrüben (sonst sieht man Wolken, Regenwolken und Abendrot nicht)
	env.fog_sky_affect = clampf(0.1 + haze * 0.45 + rain * 0.1, 0.0, 1.0) * (1.0 - (0.6 if _compat else 0.85) * storm_l)
	env.fog_sky_affect *= 1.0 - all_l
	_apply_volume(v)
	_apply_shafts(v["beams"], to_sun, color, up)
	_storm_rain()
	var im_wechsel := _blend < 1.0
	_rain.emitting = rain > (0.25 if im_wechsel else 0.0)
	var drops := int((900 if _compat else 2500) * clampf(float(ziel["rain"]) * 1.5, 0.3, 1.0))   # Schauer: weniger Tropfen
	if rain > 0.0 and ziel["rain"] > 0.0 and not (im_wechsel and _rain.emitting) and _rain.amount != drops:
		_rain.amount = drops
	_snow.emitting = snow > (0.25 if im_wechsel else 0.0)
	_ash.emitting = lava_l > (0.4 if im_wechsel else 0.0)
	_ash_mat.set_shader_parameter("tint", Color(0.3, 0.26, 0.25, 0.85 * smoothstep(0.0, 0.6, lava_l)))      # blendet mit aus, sonst hängen Flocken im blauen Himmel
	# Jahreszeit: Wärme (Kurve über das Jahr), Badetag, Laub
	_storm_fog()
	_beach_beams(up, golden, haze, mist, hor)
	RenderingServer.global_shader_parameter_set("autumn", v["autumn"])
	RenderingServer.global_shader_parameter_set("bare", v["bare"])
	_fluff.emitting = day >= 125 and day <= 160 and rain == 0.0 and dayf > 0.5
	RenderingServer.global_shader_parameter_set("snow", snow)
	# Features (fast weiß) stechen in der Dämmerung und nachts neben dunklem Wald und Wasser grell heraus
	feature_light = lerpf(lerpf(dark[4], 1.0, dusk), 1.0, minf(0.2 * stern, 0.6))
	buoy_glow = (1.0 - dusk) * 0.15
	RenderingServer.global_shader_parameter_set("feature_light", feature_light)
	_update_mats()

	# unbeleuchtete Materialien mit dem Licht abdunkeln
	lum = clampf(lerpf(dark[5], 1.0, dayf) * (1.0 - 0.25 * cloud) * (1.0 - 0.25 * storm_l), 0.0, 1.0)
	_drop_mat.set_shader_parameter("tint", Color(0.75 * lum, 0.8 * lum, 0.88 * lum, lerpf(0.45, 0.3, storm_l)))
	_light_sheets(0.0)
	_flake_mat.set_shader_parameter("tint", Color(0.95 * lum, 0.96 * lum, lum, 0.9))
	SpraySheet.set_light(lum, sun.global_transform.basis.z if sun and sun.is_inside_tree() else Vector3(0.3, 0.8, 0.3))
	reflect = lerpf(0.12, 1.0, dusk) * (1.0 - 0.3 * cloud)
	if is_inside_tree():
		for pr in get_tree().get_nodes_in_group("feature_probe"):
			if (pr as ReflectionProbe).reflection_mask != 0:    # noch in der Aufnahme: blendet selbst ein
				FeatureSet.dim_probe(pr, FeaturePart.REFLECT * reflect)
	Spray.set_light(lum, sun.light_color if sun else Color(1.0, 0.95, 0.85), lava_l, schoko_l, all_l)
	DemoLook.apply(self, v, up)
	if not _step_only:
		changed.emit()


## Demo-Bild (DemoLook): Färbung des Himmels nur für Spiegelung und Umgebungslicht.
func sky_tint(c: Color) -> void:
	_sky_mat.set_shader_parameter("licht_ton", Vector3(c.r, c.g, c.b))


func sky_polar(k: float) -> void:
	_sky_mat.set_shader_parameter("polfilter", k)


## Kühler Morgen: Dunst und Schatten bläulich, nur die Sonne bleibt golden (sonst ist das ganze Bild ein Ton Beige).
func cool_morning(k: float) -> void:
	var hell := maxf(daylight, 0.1)
	env.fog_light_color = env.fog_light_color.lerp(Color(0.58, 0.68, 0.82) * hell, k)
	env.fog_density *= 1.0 - 0.9 * minf(k * 1.8, 1.0)         # klare Luft über dem Nebel: Wald dunkel, Himmel blau
	env.fog_sky_affect *= 1.0 - minf(k * 1.8, 1.0)
	_mist_mat.set_shader_parameter("mist_color", Color(0.86, 0.8, 0.7).lerp(Color(0.66, 0.74, 0.85), k) * hell)
	_sky_mat.set_shader_parameter("golden", float(_sky_mat.get_shader_parameter("golden")) * (1.0 - 0.6 * minf(k * 1.8, 1.0)))


func hide_mist() -> void:
	_mist.visible = false


## Noch ein Durchgang über das ganze Bild wie der Bodennebel.
func screen_quad(m: ShaderMaterial) -> MeshInstance3D:
	var q := _mist.duplicate() as MeshInstance3D
	q.material_override = m
	q.visible = false
	add_child(q)
	return q


## Dachkarte des Strands: Regen und Schnee nur noch, wo kein Dach ist.
func set_roof(tex: Texture2D, rect: Rect2) -> void:
	roof_tex = tex
	roof_rect = rect
	var mats: Array[ShaderMaterial] = [_drop_mat, _flake_mat]
	for s in _sheets:
		mats.append(s.material_override)
	for m in mats:
		roof_params(m)


func roof_params(m: ShaderMaterial) -> void:
	m.set_shader_parameter("dach", roof_tex)
	m.set_shader_parameter("dach_rect", Vector4(roof_rect.position.x, roof_rect.position.y, roof_rect.size.x, roof_rect.size.y))
	m.set_shader_parameter("dach_an", roof_tex != null)


const SHEET_ALPHA := [0.13, 0.26]     # nah, fern


## Zwei Regenvorhänge um die Kamera (Zylinder, rain_sheet.gdshader), nur im Gewitter sichtbar.
func _build_rain_sheets() -> void:
	var nz := FastNoiseLite.new()
	nz.frequency = 0.02
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = nz
	for k in 2:
		var cyl := CylinderMesh.new()
		cyl.top_radius = [9.0, 30.0][k]
		cyl.bottom_radius = cyl.top_radius
		cyl.height = [36.0, 90.0][k]
		cyl.cap_top = false
		cyl.cap_bottom = false
		cyl.rings = 1
		cyl.radial_segments = 32
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/rain_sheet.gdshader")
		m.set_shader_parameter("noise", tex)
		m.set_shader_parameter("columns", [230.0, 520.0][k])
		m.set_shader_parameter("streak", [1.5, 3.2][k])
		m.set_shader_parameter("radius", cyl.top_radius)
		m.set_shader_parameter("wind", Vector2(STORM_WIND.x, STORM_WIND.z))
		m.render_priority = [16, 11][k]                   # über dem (durchsichtigen) Wasser, der nahe zuletzt
		var mi := MeshInstance3D.new()
		mi.mesh = cyl
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_sheets.append(mi)


## Gewitter: Tropfen fallen schräg im Wind und schneller, dazu die Vorhänge; sonst Regen wie immer.
func _storm_rain() -> void:
	var on := _look_storm > (0.4 if _blend < 1.0 else 0.0)
	# Vorhänge und Fahnen blenden mit dem Gewitter ein und aus: auf einen Schlag weg, sprang der Himmel mitten im Übergang hell auf
	for k in _sheets.size():
		_sheets[k].visible = _look_storm > 0.01
		(_sheets[k].material_override as ShaderMaterial).set_shader_parameter("alpha", float(SHEET_ALPHA[k]) * (1.0 if _compat else 0.5) * _look_storm)
	var neu := gusts_on()
	if neu and _look_storm > 0.0:
		_build_gusts()
	_spindrift.emitting = on and not (neu and _gust_ready)
	_spindrift.visible = _look_storm > 0.01
	_rain.direction = Vector3(STORM_WIND.x, -1.0, STORM_WIND.z) if on else Vector3(0.08, -1.0, 0.0)
	_rain.initial_velocity_min = 17.0 if on else 11.0
	_rain.initial_velocity_max = 21.0 if on else 13.0
	_rain.lifetime = 0.75 if on else 1.1
	_rain.particle_flag_align_y = on
	(_rain.mesh as BoxMesh).size = Vector3(0.007, 0.38, 0.007) if on and not _compat else Vector3(0.012, 0.45, 0.012)
	# ganz nahe Tropfen ausblenden, sonst stehen sie als dicke Balken im Bild
	_drop_mat.set_shader_parameter("near_fade", 4.0 if on else 0.0)


## Sturmwehen: lange weiche Fahnen knapp über dem Wasser, ziehen mit dem Wind.
func _build_spindrift() -> void:
	_spindrift = CPUParticles3D.new()
	_spindrift.amount = 60 if _compat else 130
	_spindrift.lifetime = 2.8
	_spindrift.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_spindrift.emission_box_extents = Vector3(38.0, 0.35, 38.0)
	_spindrift.direction = STORM_WIND.normalized()
	_spindrift.spread = 4.0
	_spindrift.flatness = 1.0
	_spindrift.initial_velocity_min = 11.0
	_spindrift.initial_velocity_max = 19.0
	_spindrift.gravity = Vector3.ZERO
	_spindrift.scale_amount_min = 0.6
	_spindrift.scale_amount_max = 1.7
	_spindrift.local_coords = false
	_spindrift.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.3, Color.WHITE)
	g.add_point(0.6, Color.WHITE)
	_spindrift.color_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2(8.0, 1.3)
	_spindrift_mat = StrikeFx.puff_mat(10, 0.5)
	_spindrift_mat.set_shader_parameter("along", STORM_WIND.normalized())
	q.material = _spindrift_mat
	_spindrift.mesh = q
	_spindrift.emitting = false
	add_child(_spindrift)


## Sturmböen räumlich gerechnet? Sonst ziehen die Fahnen aus Partikeln (Browser, Grafik Niedrig).
func gusts_on() -> bool:
	return GUSTS_ON and volumetric and not _compat


## Erst beim ersten Gewitter; das Rauschbild rechnet im Hintergrund, bis dahin bleiben die Partikel.
func _build_gusts() -> void:
	if _gusts:
		return
	_gust_mat = ShaderMaterial.new()
	_gust_mat.shader = load("res://shaders/sturmboe.gdshader")
	_gust_mat.render_priority = 9                  # nach dem (durchsichtigen) Wasser, vor Tropfen und Regen
	var d := STORM_WIND.normalized()
	_gust_mat.set_shader_parameter("wind", Vector2(d.x, d.z))
	var tex := DemoLook.steam_noise()
	tex.changed.connect(func() -> void:
		_gust_ready = true
		_spindrift.emitting = _spindrift.emitting and not gusts_on())
	_gust_mat.set_shader_parameter("rauschen", tex)
	_gusts = screen_quad(_gust_mat)


func _step_gusts(delta: float) -> void:
	if _gusts == null:
		return
	_gust_fade = move_toward(_gust_fade, 1.0 if _gust_ready and gusts_on() else 0.0, delta / 1.5)
	var k := _gust_fade * _look_storm
	var water := get_tree().get_first_node_in_group("wasser") as Water
	_gusts.visible = k > 0.01 and GUST_DENSITY > 0.0 and water != null
	if not _gusts.visible:
		return
	_gust_way += delta * GUST_SPEED
	_gust_mat.set_shader_parameter("weg", _gust_way)
	_gust_mat.set_shader_parameter("zeit", water.sim_time)
	_gust_mat.set_shader_parameter("boen_bild", water.foam_picture())
	_gust_mat.set_shader_parameter("dichte", GUST_DENSITY * k)
	_gust_mat.set_shader_parameter("hoehe", GUST_HEIGHT)
	_gust_mat.set_shader_parameter("schritte", 52 if VOL_HALF else 80)       # Stufe Max feiner
	_gust_mat.set_shader_parameter("farbe", Vector3(0.43, 0.5, 0.54) * lum)
	var f := _flash * StrikeFx.pulse(_flash_t) if _flash > 0.0 else 0.0
	_gust_mat.set_shader_parameter("blitz", Vector3(0.5, 0.57, 0.68) * f)
	_gust_mat.set_shader_parameter("blitz_dir", _flash_dir)


## Gewitter am Desktop: echter volumetrischer Dunst, den die Blitze von innen ausleuchten.
func _storm_fog() -> void:
	var on := (_look_storm > 0.0 or _look_lava > 0.0) and volumetric and not _compat
	env.volumetric_fog_enabled = on
	if not on:
		return
	if _look_lava > _look_storm:
		# Rauch über dem See: die Flammen (LavaFx) und die rote Sonne leuchten ihn aus
		env.volumetric_fog_density = 0.007 * _look_lava * LavaFx.SMOKE
		env.volumetric_fog_albedo = Color(0.75, 0.6, 0.52)
		env.volumetric_fog_emission = Color(0.09, 0.02, 0.006)
		env.volumetric_fog_emission_energy = 1.0
		env.volumetric_fog_temporal_reprojection_amount = 0.9
		env.volumetric_fog_anisotropy = 0.35
		env.volumetric_fog_length = 140.0
		env.volumetric_fog_ambient_inject = 0.3
		env.volumetric_fog_sky_affect = 0.0
		return
	env.volumetric_fog_density = 0.0065 * _look_storm
	env.volumetric_fog_albedo = Color(0.72, 0.82, 0.9)
	env.volumetric_fog_emission = Color(0.13, 0.165, 0.185) * maxf(daylight, 0.1)   # sonst schluckt der Dunst die Ferne schwarz
	env.volumetric_fog_emission_energy = 1.0
	env.volumetric_fog_temporal_reprojection_amount = 0.6    # weniger Nachleuchten nach dem Blitz
	env.volumetric_fog_anisotropy = 0.3
	env.volumetric_fog_length = 110.0
	env.volumetric_fog_ambient_inject = 0.6
	env.volumetric_fog_sky_affect = 0.0


## Strand-Modus: ganz feiner Dunst, in dem Bäume, Palmen und Dächer Lichtstrahlen werfen (nur Forward+). Stark bei tiefer Sonne und
## Morgendunst, mittags fast nichts; nicht nachts und nicht ohne Sonnenschatten. Der Dunst bekommt etwas Eigenlicht in der
## Farbe des Horizonts, sonst schluckt er die Ferne dunkel.
func _beach_beams(up: float, golden: float, haze: float, mist: float, hor: Color) -> void:
	sun.light_volumetric_fog_energy = 1.0
	env.volumetric_fog_gi_inject = 1.0
	if _look_lava > 0.0 or _look_weltall > 0.0:
		return                               # der Rauch der Lava gilt (_storm_fog); im Weltraum gibt es keine Luft
	if _look_storm > 0.0 or not (near_light or DemoLook.ride_fog()) or not volumetric or _compat or not sun.shadow_enabled or up < 0.05 or not BEAMS_ON or NEAR_BEAMS <= 0.0:
		return
	var amount := clampf(0.12 + golden * 0.6 + haze * 0.45 + mist * 0.4, 0.0, 1.0)
	env.volumetric_fog_enabled = true
	if not near_light:                         # Demo-Bild beim Fahren: weite Sicht, mittags bliebe nur ein grauer Schleier
		amount *= maxf(golden, mist)
	env.volumetric_fog_density = 0.011 * amount * NEAR_BEAM_FOG
	env.volumetric_fog_albedo = Color(1.0, 0.98, 0.95)
	env.volumetric_fog_emission = hor
	env.volumetric_fog_emission_energy = 0.25
	env.volumetric_fog_anisotropy = 0.6        # Strahlen vor allem mit Blick zur Sonne
	env.volumetric_fog_length = 72.0
	env.volumetric_fog_detail_spread = 2.0
	env.volumetric_fog_ambient_inject = 0.15
	env.volumetric_fog_sky_affect = 0.35
	env.volumetric_fog_temporal_reprojection_amount = 0.9
	sun.light_volumetric_fog_energy = lerpf(1.7, 0.45, clampf(haze * 0.5 + mist * 0.6, 0.0, 1.0)) * NEAR_BEAMS   # im Morgendunst ist es schon hell
	if not near_light:                         # beim Fahren nur Sonnenlicht im Dunst: im Schatten und mit der Sonne im Rücken klare Sicht,
		env.volumetric_fog_density *= RIDE_HAZE   # zur Sonne hin warme Strahlen. Himmel und Global Illumination darin gaben einen grauen Schleier
		env.volumetric_fog_emission_energy = 0.05
		env.volumetric_fog_ambient_inject = 0.0
		env.volumetric_fog_gi_inject = 0.0
		env.volumetric_fog_anisotropy = 0.65
		sun.light_volumetric_fog_energy *= RIDE_BEAMS


func _light_sheets(f: float) -> void:
	if _look_storm <= 0.0:
		return
	var l := 0.62 * lum + 0.5 * f
	_spindrift_mat.set_shader_parameter("albedo", Color(l * 0.86, l * 0.95, l, 0.42 * _look_storm))
	var c := Vector3(0.52, 0.58, 0.63) * lum + Vector3(0.4, 0.45, 0.55) * f
	for s in _sheets:
		(s.material_override as ShaderMaterial).set_shader_parameter("tint", c)


## Lava: der Vulkan bricht aus, die Rauchwolken glühen von innen auf (weich an, langsam ab).
func erupt() -> void:
	_erupt_t = 0.0


## Wie viel Lava man gerade sieht (läuft im Übergang mit; lava = gilt fürs Spiel).
func lava_look() -> float:
	return _look_lava


func eis_look() -> float:
	return _look_eis


func schoko_look() -> float:
	return _look_schoko


func weltall_look() -> float:
	return _look_weltall


## Weltraum (WeltraumFx): Nebel und Sterne.
func set_weltall_look(v: Vector2) -> void:
	_sky_mat.set_shader_parameter("all_look", v)


## Laub nach Tag im Jahr: ab Ende September gelb/rot, ab November kahl, im April wieder grün.
func _leaves() -> Vector2:       # x = Herbstfarbe, y = kahl
	var d := float(day)
	if d >= 330.0 or d < 95.0:
		return Vector2(0.5, 0.85)    # letzte braune Blätter
	elif d < 130.0:
		return Vector2(0.5 * (1.0 - smoothstep(95.0, 110.0, d)), 0.85 * (1.0 - smoothstep(95.0, 128.0, d)))
	return Vector2(smoothstep(262.0, 292.0, d), 0.85 * smoothstep(295.0, 330.0, d))


## Monat 1..12 des eingestellten Tages.
func month() -> int:
	return int(SunCalc._date(year, day)["month"])


## Blitz: Himmel und Szene leuchten kurz auf (Stärke 0..1, nah = 1), Wolken am hellsten in Richtung dir (vom
## Betrachter zum Blitz). Weiche Kurve statt Flackern. Ein schwacher Blitz überschreibt keinen laufenden starken.
func flash(strength: float, dir := Vector3.UP) -> void:
	if strength < _flash * StrikeFx.pulse(_flash_t):
		return
	_flash = strength
	_flash_t = 0.0
	_sky_mat.set_shader_parameter("flash_dir", dir)
	_flash_dir = dir


## Wind mit Böen, dreht leicht um die Richtung des Gewitter-Regens (vom See her).
func _step_wind(delta: float) -> void:
	_wind_t += delta
	var gust := maxf(1.0 + 0.3 * sin(_wind_t * 0.9) + 0.22 * sin(_wind_t * 2.3 + 1.0), 0.3)
	var speed := wind_mean * WIND_SCALE * gust
	wind = STORM_WIND.normalized().rotated(Vector3.UP, 0.3 * sin(_wind_t * 0.37)) * speed
	_wind_phase += delta * (1.2 + speed * 1.05)
	RenderingServer.global_shader_parameter_set("wind_now", Vector4(wind.x, wind.z, _wind_phase, wind_mean * WIND_SCALE))


## Wolken leben: ziehen mit dem Wind, quellen nach oben, wachsen und lösen sich auf. Plastische blenden ein, sobald sie gerechnet sind.
func _step_clouds(delta: float) -> void:
	if not _compat:
		var da := VOL_ON and _vol_load >= 2
		_vol_fade = move_toward(_vol_fade, 1.0 if da else 0.0, delta / 1.5)
		_sky_mat.set_shader_parameter("vol_an", _vol_fade)
	if _vol_fade <= 0.0 and not (_shafts and _shafts.visible):
		return
	var tempo := (1.5 + wind_mean * 1.1) * VOL_WIND
	var zug := Vector2(-0.92, -0.39) * tempo * delta
	var hoch := (2.5 + 5.0 * _look_storm + 160.0 * _churn()) * delta * VOL_WIND
	_zug += zug
	_quellen += hoch
	_leben += delta * VOL_LIFE * (1.0 + 1.5 * _look_storm + 9.0 * _churn())
	if _now.has("v_weit"):
		_ort += zug / float(_now["v_weit"])
		_ort3 += Vector3(zug.x, -hoch, zug.y) / float(_now["v_ballen_m"])
		_ort3 = _ort3.posmod(1.0)
		_sky_mat.set_shader_parameter("vol_ort", _ort3)
	for m: ShaderMaterial in [_sky_mat, _shaft_mat]:
		if m:
			m.set_shader_parameter("decke_zug", _zug)
			m.set_shader_parameter("decke_ort", _ort + Vector2(_now.get("v_x", 0.0), _now.get("v_y", 0.0)))
			m.set_shader_parameter("decke_leben", _leben)
			m.set_shader_parameter("decke_atem", 0.3 if VOL_LIFE > 0.0 and not _compat else 0.0)
	_sky_mat.set_shader_parameter("vol_quellen", _quellen)


## Ein Bild weiter im Übergang; in der Mitte wechseln Leute, Tiere und Blitze.
func _step_blend(delta: float) -> void:
	_blend = minf(_blend + delta / maxf(BLEND_TIME, 0.1), 1.0)
	var mitte := _game_old and _blend >= 0.5
	_game_old = _game_old and not mitte
	_step_only = not mitte
	apply()
	_step_only = false


func _process(delta: float) -> void:
	_step_wind(delta)
	if _flash > 0.0:
		_flash_t += delta
		var f := _flash * StrikeFx.pulse(_flash_t)
		if _flash_t > 1.1:
			_flash = 0.0
			f = 0.0
		_sky_mat.set_shader_parameter("energy", _sky_energy * (1.0 + f * 0.6))
		_sky_mat.set_shader_parameter("flash", f)
		_light_sheets(f)
		env.ambient_light_energy = _amb_energy * (1.0 + f * (3.5 if _compat else 8.0))
		sun.light_energy = _sun_energy + f * 0.5
	_anim_t += delta
	_sky_mat.set_shader_parameter("t", _anim_t)
	if _look_lava > 0.0:
		_erupt_t += delta
		_sky_mat.set_shader_parameter("ausbruch", 0.5 + 0.12 * sin(_anim_t * 0.9) + 1.5 * smoothstep(0.0, 0.8, _erupt_t) * exp(-maxf(_erupt_t - 0.8, 0.0) * 0.45))
	_step_clouds(delta)
	if _blend < 1.0:
		_step_blend(delta)
	if _mist.visible:
		_mist_mat.set_shader_parameter("t", _anim_t)
	DemoLook.step(self, delta)
	_step_gusts(delta)
	if live:
		_live_t += delta
		if _live_t > 30.0:
			_live_t = 0.0
			_sync_clock()
			apply()
	if _rain.emitting or _snow.emitting or _fluff.emitting or _ash.emitting:
		var cam := get_viewport().get_camera_3d()
		if cam:
			_rain.global_position = cam.global_position + Vector3(0.0, 9.0, 0.0) - (STORM_WIND * 6.0 if _look_storm > 0.4 else Vector3.ZERO)
			if _spindrift.emitting:
				# vor der Kamera und windaufwärts, damit die Fahnen durchs Bild ziehen
				var ahead := -cam.global_basis.z
				var c := cam.global_position + Vector3(ahead.x, 0.0, ahead.z).normalized() * 26.0 - STORM_WIND.normalized() * 18.0
				_spindrift.global_position = Vector3(c.x, 0.55, c.z)
			for s in _sheets:
				if s.visible:
					s.global_position = cam.global_position
					(s.material_override as ShaderMaterial).set_shader_parameter("t", fmod(_anim_t, 600.0))
			_snow.global_position = cam.global_position + Vector3(0.0, 8.0, 0.0)
			_ash.global_position = _snow.global_position
			_fluff.global_position = cam.global_position + Vector3(0.0, 2.0, 0.0)
