class_name BoardPressPose
extends RefCounted
## Haltung für Nose- und Tailpress im Boardslide, vorwärts (BS, Brust voran) und rückwärts (FS, Rücken voran). Nur Haltung, keine Physik:
## angewendet in Rider._apply_board_press, Kurven mit SBendPose.at. Zeit in s, seit das Gewicht auf dem Ende ist. Paare immer [BS, FS].
## BS: gleiches Prinzip wie beim 50-50-Tailpress (TailpressPose, Vorgabe des Nutzers): die Hüfte sitzt über dem gedrückten Ende, das Bein dort
## ist stark geknickt, das andere fast gestreckt und hebt sein Brettende hoch.
## FS: nach zwei Fotos des Nutzers („FS Tail slide“, von vorne und von hinten): tief in der Hocke, Hüfte außen über dem gedrückten Ende,
## Oberkörper weit zum hohen Ende gebeugt, Schultern dorthin gedreht; die Hand über dem gedrückten Ende hält die Handle hinten am unteren
## Rücken, der andere Arm fast gestreckt über dem hohen Ende, Blick hinunter.
## Die Lage des Beckens ergibt sich aus den beiden Kniewinkeln.

const END := 1.2               # s: ab hier bleibt die Haltung stehen

## Kniewinkel (Grad, 180 = durchgestreckt)
const HIGH_KNEE := [[[0.0, 146.0], [0.4, 152.0], [1.2, 156.0]], [[0.0, 126.0], [0.4, 110.0], [1.2, 103.0]]]
const LOW_KNEE := [[[0.0, 136.0], [0.4, 130.0], [1.2, 126.0]], [[0.0, 122.0], [0.4, 102.0], [1.2, 94.0]]]
## Oberkörper zum gedrückten Ende geneigt (Grad, minus = zum hohen Ende)
const LEAN := [[[0.0, 3.0], [0.4, 5.0], [1.2, 6.0]], [[0.0, -8.0], [0.4, -28.0], [1.2, -37.0]]]
## Oberkörper vorgebeugt, zur Brust hin (Grad)
const BOW := [[[0.0, 14.0], [1.2, 14.0]], [[0.0, 14.0], [0.4, 20.0], [1.2, 24.0]]]
## Gegen den Seilzug gelehnt (Grad)
const HANG := [9.0, 7.0]
## FS: Schultern so weit zum hohen Ende gedreht (Grad)
const TURN := 32.0
## Becken so weit hinter den Füßen (m)
const SEAT := [0.12, 0.24]
## Kippung des Bretts (Anteil von Rider.PRESS_ANG)
const TILT := [1.0, 1.35]
## Handle: Abstand von der Schulter Richtung Seil und nach unten (m), Arm fast gestreckt
const REACH := [0.5, 0.54]
const DROP := [0.24, 0.2]
## FS, Handle hinten am unteren Rücken (m ab Becken): nach außen über das gedrückte Ende, nach oben, zum Seil
const HIP_GRIP := [0.27, 0.16, 0.24]
## FS, freie Hand so weit über der Schulter (m)
const FREE_UP := 0.14
