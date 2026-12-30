class_name TailpressPose
extends RefCounted
## Bewegungstabelle des Tailpress (50-50 auf dem Slider), abgelesen aus einem Video, das der Nutzer vorgegeben hat.
## Zeit in s, seit das Gewicht auf dem Tail ist. Nur Haltung, keine Physik: angewendet in Rider._apply_tailpress, Kurven mit SBendPose.at.
## Ablauf: erst flach andrücken, dann steigt die Nose immer weiter. Entscheidend (Vorgabe des Nutzers): die Hüfte sitzt über dem Tail, das
## vordere Bein ist fast durchgestreckt und schiebt die Nose hoch, das hintere ist stark geknickt – nur so lässt sich das Brett aufstellen.
## Darum sind die Kniewinkel vorgegeben, die Lage des Beckens ergibt sich daraus; Handle hoch in der vorderen Hand, Arm fast gestreckt, hinterer Arm waagrecht nach hinten als Gegengewicht.

const END := 2.0               # s: ab hier bleibt die Haltung stehen

## Neigung des Bretts (Anteil von Rider.PRESS_ANG): flach andrücken, dann höher
const TILT := [[0.0, 0.5], [0.5, 0.65], [1.1, 0.95], [1.7, 1.12], [2.0, 1.15]]
## Kniewinkel (Grad, 180 = durchgestreckt): vorne fast gestreckt, hinten stark geknickt. Daraus folgt die Lage des Beckens (über dem Tail)
const FRONT_KNEE := [[0.0, 146.0], [0.5, 156.0], [1.1, 163.0], [2.0, 165.0]]
const REAR_KNEE := [[0.0, 104.0], [0.5, 106.0], [1.1, 109.0], [2.0, 112.0]]
## Oberkörper zurückgelehnt (Grad)
const LEAN := [[0.0, 16.0], [0.5, 20.0], [1.1, 22.0], [2.0, 25.0]]
## Hinterer Arm: Höhe der Hand über der Schulter (m)
const REAR := [[0.0, -0.05], [0.5, 0.04], [1.1, 0.0], [2.0, -0.1]]
