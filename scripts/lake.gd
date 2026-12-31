class_name Lake
extends RefCounted
## Abmessungen der Anlage T2 am Raunheimer Waldsee (Spielkoordinaten, siehe Geo).
## Mastpositionen stammen aus den echten Koordinaten (assets/geo/geo.json).

const CABLE_Y := 10.0          # Höhe des Stahlseils über dem Wasser
const CABLE_T1_RAISE := 1.17   # T1-Ufermast steht höher auf dem Gelände: dort hängt das Seil so viel höher (fällt zum Endmast auf CABLE_Y ab)
const MAST_A_Z := 0.0          # Bezugspunkt der T2-Bahn am Strand (Ursprung der Spielkoordinaten)
## T2-Ufermast, wo er wirklich steht (amtliches Luftbild, Kameraschwenk und Foto): rechts neben und hinter dem Ursprung. Die Bahn ist dafür
## um den Endmast gedreht (ca. 0,5°), Features, Bojen und Wenden behalten ihren Abstand zum Endmast und zum Seil.
## Gleicher Wert in tools/strand/build_mast.py (T2_MAST)
const MAST_T2 := Vector3(2.15, 0.0, 1.1)
const END_EXTEND := 35.0       # Endmasten so viel weiter draußen als in den Geodaten (mehr Platz für Wenden)
const MAST_B_Z := -197.57 - END_EXTEND   # T2-Endmast im See (Seillänge ca. 233 m)
const PULLEY_RADIUS := 0.15    # Rolle ca. 30 cm Durchmesser
const MAST_B_RADIUS := 3.0     # Kollisionsradius des Endmasts samt Plattform

## Schwimmender Startsteg vor der T2-Hütte (x, z), 4,8 x 3,4 m, Oberkante 37 cm über dem Wasser: Lage und Länge aus den Fotos
## zurückgerechnet, zum See hin 1 m tiefer (Vorgabe des Nutzers). Gleiche Werte in tools/strand/build_starthaus_t2.py (DOCK)
const DOCK_MIN := Vector2(-0.2, -11.0)
const DOCK_MAX := Vector2(4.6, -7.6)
const DOCK_Y := 0.37
## Sprung-Start auf T2: der Steg hat vor dem Startplatz nur 1,9 m, das Seil braucht zum Losreißen 2,5 m Anlauf. So weit schießt man
## über die Kante hinaus, bevor der Absprung kommt (sonst wäre noch zu viel Seilzug da und jeder Nolli würde ein Raley)
const DOCK_RUN := 0.6
const DOCK_T1_Y := 0.33       # Oberkante des T1-Schwimmstegs (höher gebaut)


## Ist an dieser Stelle (fahrbares) Wasser? Ufer und Land kommen aus dem echten Geländemodell.
static func in_lake(x: float, z: float, margin := 0.0) -> bool:
	return Geo.height(x, z) < -0.1 - margin * 0.3

