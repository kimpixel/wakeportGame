class_name SBendPose
extends RefCounted
## Bewegungstabelle des S-Bends, Bild für Bild aus zwei Videos abgelesen (vom Nutzer in einer 3D-Vorschau freigegeben).
## Zeit = Anteil der Flugzeit (0 Absprung, 1 Landung). Nur Haltung, keine Physik: angewendet in Rider._apply_sbend.
## Ablauf: hinterer Fuß kickt zuerst hoch (Hüfte und Brett drehen vor), Kopf zur inneren Achsel, Schultern folgen, Brett über dem Kopf,
## nach gut drei Vierteln wieder aufrecht mit der Handle vor der Brust – der Rest der Flugzeit gehört ←/→ (180, 360).

const UPRIGHT := 0.76          # ab hier Landehaltung: die normale Flughaltung übernimmt

## Winkel Handle–Brett zur Senkrechten (Grad): 90 = waagrecht, darüber Brett höher als der Kopf
const SWING := [[0.0, 16.0], [0.1, 48.0], [0.2, 84.0], [0.3, 115.0], [0.39, 126.0], [0.47, 113.0], [0.56, 80.0], [0.64, 48.0], [0.72, 24.0], [0.8, 12.0], [0.9, 6.0], [1.0, 0.0]]
## Drehung um die Achse Handle–Brett (Grad): Hüfte und Brett ...
const HIP := [[0.04, 0.0], [0.11, 22.0], [0.2, 64.0], [0.27, 98.0], [0.33, 136.0], [0.4, 184.0], [0.48, 234.0], [0.56, 284.0], [0.64, 325.0], [0.72, 352.0], [0.77, 360.0]]
## ... und Schultern (kommen später nach)
const TORSO := [[0.0, 0.0], [0.12, 3.0], [0.2, 24.0], [0.27, 62.0], [0.33, 112.0], [0.4, 174.0], [0.48, 234.0], [0.56, 290.0], [0.64, 332.0], [0.72, 355.0], [0.76, 360.0]]
## Beinstreckung (1 = ganz gestreckt)
const LEG := [[0.0, 0.97], [0.1, 0.95], [0.22, 0.86], [0.4, 0.8], [0.55, 0.84], [0.7, 0.92], [0.8, 0.93], [1.0, 0.93]]
## Beine hinter dem Rumpf (Grad, Hohlkreuz)
const BACK := [[0.0, 4.0], [0.12, 16.0], [0.28, 24.0], [0.4, 20.0], [0.55, 10.0], [0.7, 0.0], [0.8, -6.0], [1.0, -10.0]]
## Arme: 0 = über dem Kopf, 90 = gerade vor der Brust (Grad)
const ARM := [[0.0, 38.0], [0.12, 20.0], [0.28, 8.0], [0.45, 10.0], [0.6, 30.0], [0.72, 56.0], [0.8, 64.0], [1.0, 64.0]]
## Armstreckung (1 = ganz gestreckt)
const ELBOW := [[0.0, 0.97], [0.2, 0.96], [0.4, 0.88], [0.6, 0.78], [0.74, 0.72], [0.9, 0.76], [1.0, 0.88]]
## Kopf zur inneren Achsel gedreht (Grad)
const HEAD := [[0.03, 0.0], [0.14, 42.0], [0.32, 48.0], [0.45, 30.0], [0.56, 34.0], [0.72, 10.0], [0.8, 0.0]]


## Weiche Kurve durch die Stützpunkte, ohne Überschwingen (monoton kubisch).
static func at(keys: Array, x: float) -> float:
	var n := keys.size()
	if x <= keys[0][0]:
		return keys[0][1]
	if x >= keys[n - 1][0]:
		return keys[n - 1][1]
	var i := 0
	while x > keys[i + 1][0]:
		i += 1
	var h: float = keys[i + 1][0] - keys[i][0]
	var t: float = (x - keys[i][0]) / h
	return _hermite(keys[i][1], keys[i + 1][1], h * _tangent(keys, i), h * _tangent(keys, i + 1), t)


static func _hermite(a: float, b: float, ta: float, tb: float, t: float) -> float:
	var t2 := t * t
	var t3 := t2 * t
	return (2.0 * t3 - 3.0 * t2 + 1.0) * a + (t3 - 2.0 * t2 + t) * ta + (3.0 * t2 - 2.0 * t3) * b + (t3 - t2) * tb


static func _tangent(keys: Array, j: int) -> float:
	if j == 0 or j == keys.size() - 1:
		return 0.0
	var a: float = (keys[j][1] - keys[j - 1][1]) / (keys[j][0] - keys[j - 1][0])
	var b: float = (keys[j + 1][1] - keys[j][1]) / (keys[j + 1][0] - keys[j][0])
	return 0.0 if a * b <= 0.0 else 2.0 * a * b / (a + b)
