# Im offenen Blender-Master ausgeführt: senkt den Boden (Gelaende_Kern) unter dem T2-Starthaus ab. Unter dem Deck liegt er
# unter den Brettern (am Eingang vom Strand eine Grube mit festen Höhen, eingang()), am Rand der Hütte knapp unter Deckhöhe, nach außen steigt er ohne Stufe auf das alte Gelände an (ca. 1,5 m).
# Senkt nur, hebt nie; darf mehrfach laufen. Objekte, die dort auf dem Boden stehen, gehen mit.
# Der Export (tools/export_strand.ps1) schreibt den Unterschied nach assets/geo/strand_hoehe.json.
import math

import bpy
import numpy as np

HAUS = (2.10, 3.40, -4.24)                            # Lage in Blender (x, y) und Drehung wie PLACE in build_starthaus_t2.py
DECK = 1.34
GRUNDRISS = [(0, 5.41, 0, 6.0), (5.41, 6.88, 2.0, 5.67)]    # a0, a1 (nach T1), d0, d1 (zum Land): Deck und Eingang


def grenze(X, Y):
    """höchster erlaubter Boden an (x, y) in Blender"""
    r = math.radians(HAUS[2])
    dx, dy = X - HAUS[0], Y - HAUS[1]
    a = dx * math.cos(r) + dy * math.sin(r) + 3.8
    d = 3.5 - (-dx * math.sin(r) + dy * math.cos(r))
    s = np.full(np.shape(X), 1e9)
    for a0, a1, d0, d1 in GRUNDRISS:
        qa, qd = np.maximum(a0 - a, a - a1), np.maximum(d0 - d, d - d1)
        s = np.minimum(s, np.hypot(np.maximum(qa, 0), np.maximum(qd, 0)) + np.minimum(np.maximum(qa, qd), 0))
    return np.where(s > 0, DECK - .07 + .20 * s + .15 * s * s, np.maximum(DECK - .07 + .5 * s, DECK - .32))


def neu(X, Y, Z, k=.10):
    g = grenze(X, Y)
    h = np.clip(.5 + .5 * (g - Z) / k, 0, 1)          # weiches Minimum
    return np.minimum(Z, g + (Z - g) * h - k * h * (1 - h))


def senken():
    me = bpy.data.objects["Gelaende_Kern"].data
    co = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    m = (np.abs(co[:, 0] - HAUS[0]) < 8) & (np.abs(co[:, 1] - HAUS[1]) < 8)
    alt = co[m, 2].copy()
    co[m, 2] = neu(co[m, 0], co[m, 1], alt)
    # was dort auf dem Boden steht, geht mit (Höhe über Boden bleibt)
    for col in bpy.data.collections["Strand_Objekte"].children:
        for o in col.objects:
            if o.parent or not o.get("boden", True) or abs(o.location.x - HAUS[0]) > 8 or abs(o.location.y - HAUS[1]) > 8:
                continue
            i = np.argmin(np.hypot(co[m, 0] - o.location.x, co[m, 1] - o.location.y))
            t = float(alt[i] - co[m, 2][i])
            if t > .01:
                print("BODEN", col.name, o.name, "%.2f, %.2f  %.2f m tiefer" % (o.location.x, o.location.y, t))
                o.location.z -= t
    print("BODEN %d Punkte gesenkt, höchstens %.2f m" % ((alt - co[m, 2] > .005).sum(), (alt - co[m, 2]).max()))
    me.vertices.foreach_set("co", co.ravel())
    me.update()


# Eingang vom Strand (build_starthaus_t2.py, eingang): Grube unter Boden und Stufen, davor Sand bis zur obersten Stufe.
# Höhen an den Gitterpunkten des Geländes (Zeile d, Spalten a); None = bleibt, wie es ist. Verlauf aus dem Kameraschwenk (siehe Bauskript):
# der Sand liegt an den Mauern knapp unter der Abdeckung (1,97) und steigt am Mastfuß bis an dessen Fußplatte (2,3).
EINGANG_A = (5.46, 5.96, 6.46, 6.96, 7.46, 7.96, 8.46, 8.96, 9.46)
EINGANG = {3.61: (None, None, 1.06, 1.12, 1.15, 1.18, 1.33, None, None), 4.11: (None, None, 1.06, 1.12, 1.15, 1.15, 1.33, None, None),
           4.61: (None, None, 1.06, 1.12, 1.15, 1.15, 1.33, None, None), 5.11: (None, None, 1.06, 1.12, 1.15, 1.15, 1.35, None, None),
           5.61: (None, 1.36, 1.46, 1.18, 1.15, 1.15, 1.37, None, None), 6.11: (None, 1.45, 1.55, 1.22, 1.18, 1.18, 1.42, 2.00, 2.22),
           6.61: (None, 1.57, 1.64, 1.48, 1.42, 1.42, 1.56, 2.01, 2.25), 7.11: (1.66, 1.70, 1.74, 1.72, 1.72, 1.72, 1.80, 2.04, 2.29),
           7.61: (1.90, 1.95, 1.98, 2.03, 2.10, 1.94, 1.92, 2.08, 2.33), 8.11: (None, None, 2.20, 2.30, 2.33, 2.14, 2.10, 2.18, 2.39),
           8.61: (None, None, None, 2.32, 2.36, 2.28, 2.26, 2.34, 2.46), 9.11: (None, None, None, None, 2.43, 2.42, 2.45, 2.50, None)}


def eingang():
    me = bpy.data.objects["Gelaende_Kern"].data
    co = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    r = math.radians(HAUS[2])
    dx, dy = co[:, 0] - HAUS[0], co[:, 1] - HAUS[1]
    a, d = dx * math.cos(r) + dy * math.sin(r) + 3.8, 3.5 - (-dx * math.sin(r) + dy * math.cos(r))
    n = 0
    for dz, zeile in EINGANG.items():
        for az, h in zip(EINGANG_A, zeile):
            i = np.argmin(np.hypot(a - az, d - dz))
            if h is not None and math.hypot(a[i] - az, d[i] - dz) < .1:
                co[i, 2] = h
                n += 1
    print("BODEN Eingang: %d Punkte" % n)
    me.vertices.foreach_set("co", co.ravel())
    me.update()


if __name__ == "__main__":
    senken()
    eingang()
