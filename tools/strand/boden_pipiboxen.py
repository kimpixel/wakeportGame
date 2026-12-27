# Im offenen Blender-Master ausgeführt: gräbt den Waschplatz neben den Pipi-Boxen und das Tor am Geländeende in den Hang
# (Gelaende_Kern). Dahinter steigt der Boden als Böschung wie auf dem Foto an. Senkt nur, hebt nie; darf mehrfach laufen.
# Pflanzen, die dort stehen, gehen mit. Der Export schreibt den Unterschied nach assets/geo/strand_hoehe.json.
import math

import bpy
import numpy as np

# Ursprung x, y, Drehung in Grad, Rechteck x0, x1, y0, y1 in den eigenen Achsen, Bodenhöhe, Steigung der Böschung
STELLEN = ((11.80, -54.05, 256.3, (-2.30, 7.60, -.40, 2.40), 3.26, 1.35),
           (7.25, -64.55, 148.4, (-2.60, 2.40, -1.60, 1.00), 3.10, .60))


def senken():
    me = bpy.data.objects["Gelaende_Kern"].data
    co = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    alt = co[:, 2].copy()
    for ox, oy, dreh, (x0, x1, y0, y1), z, steil in STELLEN:
        r = math.radians(dreh)
        dx, dy = co[:, 0] - ox, co[:, 1] - oy
        a, b = dx * math.cos(r) + dy * math.sin(r), -dx * math.sin(r) + dy * math.cos(r)
        s = np.hypot(np.maximum(np.maximum(x0 - a, a - x1), 0), np.maximum(np.maximum(y0 - b, b - y1), 0))
        g = z + .03 * np.clip(b, 0, 3) + steil * s + .25 * s * s
        m = (s < 3.5) & (co[:, 2] > g)
        co[m, 2] = g[m]
    d = alt - co[:, 2]
    for col in bpy.data.collections["Strand_Objekte"].children:
        for o in col.objects:
            if o.parent or not o.get("boden", True) or col.name in ("Neu_pipiboxen", "Neu_tor"):
                continue
            i = np.argmin(np.hypot(co[:, 0] - o.location.x, co[:, 1] - o.location.y))
            if d[i] > .01:
                print("BODEN", o.name, "%.2f, %.2f  %.2f m tiefer" % (o.location.x, o.location.y, d[i]))
                o.location.z -= float(d[i])
    print("BODEN %d Punkte gesenkt, höchstens %.2f m" % ((d > .005).sum(), d.max()))
    me.vertices.foreach_set("co", co.ravel())
    me.update()


if __name__ == "__main__":
    senken()
