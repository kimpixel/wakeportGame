class_name ReleasePose
extends RefCounted
## Bewegungstabelle für das Lösen beim Raley (heelside), abgelesen aus einem Lehrvideo (vier Blickwinkel, mit Erklärung).
## Merksätze: auf der Kante bleiben, zurücklehnen, Arme fest, NICHT nach vorne lehnen; die Ferse des vorderen Fußes nach unten und hinten ins
## Wasser treten. Das Brett wandert dabei von der Seilseite unter dem Körper durch nach außen, der Körper steigt dabei schon gleichmäßig hoch.
## Zeit = Anteil an Rider.REL_HOLD (0 Absprung der Physik, 1 Brett ist ganz außen, danach Übergang in den Raley).
## Nur Haltung, keine Physik: angewendet in Rider._rel_pose. Zwischenwerte: SBendPose.at

## Beine: Winkel Becken–Brett (Grad), läuft ohne Halt in den Raley-Schwung aus: negativ = Brett auf der Seilseite (sitzend), 0 = unter dem Körper, positiv = Brett außen
const LEGS := [[0.0, -74.0], [0.15, -56.0], [0.3, -32.0], [0.45, -11.0], [0.6, 6.0], [0.8, 21.0], [1.0, 34.0], [1.25, 47.0], [1.5, 60.0], [1.75, 79.0], [2.0, 106.0], [2.25, 125.0], [2.5, 135.0]]
## Abstand Becken–Brett (m): das vordere Bein streckt sich ganz
const REACH := [[0.0, 0.74], [0.2, 0.82], [0.4, 0.94], [0.65, 1.03], [1.0, 1.06], [1.5, 1.03], [2.0, 0.94], [2.4, 0.87]]
## Becken quer zum Seil (m, + = außen, 0 = Brett beim Laden): bleibt fast, wo es ist
const HIP := [[0.0, 0.71], [0.3, 0.68], [0.6, 0.6], [1.0, 0.45], [1.5, 0.1], [2.0, -0.18], [2.4, -0.28]]
## Oberkörper zum Seil geneigt (Grad): bleibt beim Treten zurückgelehnt, folgt erst, wenn es ihn hochreißt
const TORSO := [[0.0, -7.0], [0.45, -6.0], [0.7, 0.0], [1.0, 8.0], [1.5, 21.0], [2.0, 37.0], [2.5, 56.0]]
## Füße in Fahrtrichtung voraus (m): das Becken steht über dem hinteren Fuß, das vordere Bein tritt
const AHEAD := [[0.0, 0.0], [0.25, 0.1], [0.6, 0.12], [1.2, 0.0], [2.5, 0.0]]
