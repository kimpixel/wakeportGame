class_name ToeRaleyPose
extends RefCounted
## Bewegungstabelle des Toeside Raley, Bild für Bild aus einem Video abgelesen (von zwei Seiten gefilmt).
## Zeit = Anteil der Flugzeit (0 Absprung, 1 Landung). Nur Haltung, keine Physik: angewendet in Rider._apply_toe_raley.
## Unterschied zum Raley (heelside): der Körper dreht beim Ausschwingen auf die Seite – Brust in Fahrtrichtung statt zum Wasser –, das Brett
## steht oben fast senkrecht, hinterer Fuß oben. Danach zieht das hintere Knie an und das Brett kommt unter den Körper.
## Zwischenwerte: SBendPose.at

const UPRIGHT := 0.88          # ab hier Landehaltung: die normale Flughaltung übernimmt

## Beine: Winkel Hüfte–Füße zur Senkrechten (Grad): 90 = waagrecht vom Seil weg, darüber Füße höher als die Hüfte
const LEGS := [[0.0, 10.0], [0.05, 24.0], [0.12, 58.0], [0.17, 72.0], [0.22, 82.0], [0.27, 91.0], [0.33, 104.0], [0.4, 110.0], [0.47, 105.0], [0.54, 94.0], [0.61, 78.0], [0.68, 60.0], [0.75, 42.0], [0.82, 24.0], [0.88, 12.0], [1.0, 0.0]]
## Rumpf: Winkel Hüfte–Schultern zur Senkrechten (Grad), bleibt aufrechter als die Beine
const TORSO := [[0.0, 6.0], [0.05, 15.0], [0.12, 35.0], [0.17, 45.0], [0.27, 56.0], [0.35, 60.0], [0.47, 57.0], [0.55, 53.0], [0.61, 49.0], [0.68, 44.0], [0.75, 34.0], [0.82, 20.0], [0.88, 9.0], [1.0, 0.0]]
## Drehung auf die Seite um die Körperachse (Grad, 90 = Brust genau in Fahrtrichtung): Hüfte und Brett ...
const TURN := [[0.0, 4.0], [0.05, 26.0], [0.1, 56.0], [0.16, 78.0], [0.24, 88.0], [0.56, 90.0], [0.64, 80.0], [0.72, 58.0], [0.8, 30.0], [0.88, 8.0], [0.93, 0.0]]
## ... und Schultern (öffnen schon vor dem Abheben, bleiben bis zur Landung zum Seil gedreht)
const CHEST := [[0.0, 48.0], [0.06, 68.0], [0.14, 84.0], [0.3, 90.0], [0.7, 90.0], [0.8, 84.0], [0.88, 78.0]]
## Beinstreckung (1 = ganz gestreckt)
const LEG := [[0.0, 0.95], [0.2, 0.96], [0.3, 0.92], [0.42, 0.82], [0.54, 0.74], [0.68, 0.74], [0.8, 0.84], [0.9, 0.9], [1.0, 0.92]]
## Füße hinter dem Körper (m, Knie gebeugt)
const BEHIND := [[0.1, 0.0], [0.3, 0.12], [0.45, 0.26], [0.6, 0.28], [0.74, 0.14], [0.86, 0.0]]
## Brett-Oberseite zur Brustseite gekippt (Grad)
const TILT := [[0.1, 0.0], [0.27, 28.0], [0.4, 48.0], [0.54, 54.0], [0.64, 44.0], [0.75, 22.0], [0.86, 0.0]]
## hinteres Brettende zum Kopf gezogen (Grad, hinteres Knie angezogen)
const TIP := [[0.14, 0.0], [0.27, 12.0], [0.4, 15.0], [0.54, 30.0], [0.66, 38.0], [0.76, 24.0], [0.86, 0.0]]
## Griff von der Schultermitte aus (m): zum Seil hin, nach unten, vor die Brust
const REACH := [[0.0, 0.42], [0.12, 0.4], [0.27, 0.36], [0.5, 0.36], [0.62, 0.33], [0.76, 0.27], [0.88, 0.24]]
const DROP := [[0.0, 0.1], [0.12, 0.0], [0.27, 0.13], [0.4, 0.18], [0.6, 0.22], [0.76, 0.32], [0.88, 0.38]]
const FRONT := [[0.0, 0.16], [0.2, 0.2], [0.5, 0.24], [0.62, 0.28], [0.76, 0.3], [0.88, 0.28]]
