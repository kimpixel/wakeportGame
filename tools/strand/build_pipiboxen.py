# Erzeugt die Pipi-Boxen am Weg hinter dem Strand nach Fotos des Nutzers: überdachter Waschplatz, Männer-Pissoir mit Schwingtüren, zwei
# Komposttoiletten mit schrägem Dach (die hintere steht offen), dazwischen Bretterwände, darüber eine Lichterkette quer über den Weg.
# Boden darunter: boden_pipiboxen.py. Tor, Sichtzaun und Fässer dahinter: build_tor.py.
#
# Vorschau (aus dem Projektordner):
#   blender -b --factory-startup --python tools/strand/build_pipiboxen.py -- VORSCHAU-PRÄFIX
# Im offenen Master: Text mit exec laden (__name__ nicht "__main__", __file__ gesetzt) und in_master() aufrufen. Stehen die Boxen
# schon, wird nur das Netz ersetzt.
#
# x = nach rechts mit Blick auf die Türen (0 = linke Ecke des Pissoirs), y = nach hinten, Ursprung am Boden vorne. Maße aus dem
# Frontfoto geschätzt (Box 2,3 m hoch), Lage aus dem Luftbild. Firmenname und Telefonnummer der Fotos bleiben weg.
#
# Netz-Helfer aus build_aussenbar.py; Materialien "Pipiboxen" fest, "Kette_…" und "Halme_…" (Papier, Blume) bewegt der Wind (BeachProps._build_bar).
import importlib.util
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

_s = importlib.util.spec_from_file_location("aussenbar_helfer", os.path.join(os.path.dirname(os.path.abspath(__file__)), "build_aussenbar.py"))
H = importlib.util.module_from_spec(_s)
_s.loader.exec_module(H)

UP = Vector((0, 0, 1))
VORN = (0, -1, 0)
TW, TH = 512, 1024
H.TW, H.TH, H.FAKTOR = TW, TH, 1.6
# Zeile: Höhe in Pixeln, Farbe, Maserung, Äste, Bretter nebeneinander
HOLZ = {"gelb": (44, (.73, .49, .16), .30, 2, 1), "gelb_tuer": (110, (.75, .51, .16), .24, 12, 5),
        "pis": (44, (.67, .46, .25), .36, 3, 1), "pis_wand": (90, (.60, .38, .18), .30, 12, 5), "pis_tuer": (70, (.74, .51, .27), .34, 6, 3),
        "blass": (44, (.66, .49, .28), .28, 2, 1), "blass_tuer": (80, (.69, .52, .30), .20, 6, 4),
        "hell0": (34, (.58, .55, .49), .34, 2, 1), "hell1": (34, (.51, .48, .43), .38, 2, 1), "hell2": (34, (.62, .59, .52), .32, 2, 1),
        "hell3": (34, (.47, .44, .39), .40, 3, 1), "dach": (40, (.56, .53, .46), .36, 2, 1), "stein": (40, (.50, .51, .52), .22, 0, 1),
        "neu": (56, (.74, .52, .36), .34, 4, 1), "neu1": (34, (.72, .54, .38), .30, 2, 1), "latte": (24, (.34, .27, .17), .50, 1, 1),
        "latte1": (24, (.40, .36, .20), .50, 1, 1), "braun0": (36, (.55, .38, .26), .40, 3, 1), "braun1": (36, (.49, .34, .23), .42, 3, 1),
        "pis_holz": (34, (.70, .47, .28), .34, 4, 1), "rotb": (60, (.27, .13, .08), .40, 3, 4)}
H.REIHEN, H.BILDER = {}, {}
_y = 0
for _n, _w in HOLZ.items():
    H.REIHEN[_n] = (_y, _y + _w[0])
    _y += _w[0]
H.FARBEN = {"schrift": (.10, .10, .11), "eisen": (.06, .06, .07), "zink": (.60, .63, .66), "folie": (.66, .68, .66), "folie_o": (.52, .54, .53),
            "innen": (.20, .125, .06), "beton": (.46, .46, .45), "weiss": (.86, .85, .82), "schild": (.62, .55, .44), "schnur": (.80, .80, .76),
            "schwarz": (.05, .05, .055), "licht": (1, .80, .48), "seil": (.30, .42, .22), "messing": (.62, .52, .34), "blatt": (.22, .36, .12), "blatt_h": (.34, .48, .18),
            "bluete": (.88, .88, .66), "rot": (.72, .10, .08), "tafel": (.80, .72, .58)}
H.PAL = list(H.FARBEN)
MATS = ("Pipiboxen", "Kette_Schnur", "Kette_Licht", "Halme")
assert _y + 16 <= TH


def bild():
    rng = np.random.default_rng(33)
    img = np.ones((TH, TW, 4), np.float32)

    def rauschen(cx, cy, h):
        g = rng.random((cy + 2, cx))
        x, y = np.arange(TW) * cx / TW, np.arange(h) * cy / h
        x0, y0 = x.astype(int), y.astype(int)
        fx, fy = x - x0, (y - y0)[:, None]
        a = g[y0][:, x0] * (1 - fx) + g[y0][:, (x0 + 1) % cx] * fx
        b = g[y0 + 1][:, x0] * (1 - fx) + g[y0 + 1][:, (x0 + 1) % cx] * fx
        return a * (1 - fy) + b * fy - .5

    for n, (h, farbe, stark, aeste, bretter) in HOLZ.items():
        ma = rauschen(9, max(h // 3, 2), h) * .5 + rauschen(30, h - 2, h) * .28 + rauschen(4, 2, h) * .3
        yy, xx = np.mgrid[0:h, 0:TW]
        for _ in range(aeste):
            cx, cy = rng.uniform(20, TW - 20), rng.uniform(.1, .9) * h
            r = np.sqrt(((xx - cx) / 7) ** 2 + ((yy - cy) / 4) ** 2)
            ma -= .9 * np.exp(-r ** 2) + .10 * np.cos(r * 5) * np.exp(-r * .8)
        c = np.array(farbe)[None, None] * (1 + ma[..., None] * stark)
        for k in range(bretter):                           # verleimte Bretter: leicht andere Töne, feine Fuge
            a, b = k * h // bretter, (k + 1) * h // bretter
            c[a:b] *= rng.uniform(.93, 1.05)
            if k:
                c[a] *= .80
        c[[0, h - 1]] *= .70
        a, b = H.REIHEN[n]
        img[a:b, :, :3] = np.clip(c, 0, 1)
    for i, n in enumerate(H.PAL):
        img[TH - 16:, i * H.PX:(i + 1) * H.PX, :3] = H.FARBEN[n]
    im = bpy.data.images.get("Pipiboxen") or bpy.data.images.new("Pipiboxen", TW, TH)
    im.pixels.foreach_set(img[::-1].astype(np.float32).ravel())
    im.update()
    im.pack()
    return im


def quader(n, x0, x1, y0, y1, z0, z1, tex, ohne=""):
    """Kasten, Maserung längs der längsten Kante jeder Fläche; ohne: Seiten wie "x-", "z+" """
    lo, hi = (x0, y0, z0), (x1, y1, z1)
    for i in range(3):
        j, k = [a for a in range(3) if a != i]
        lang = [0, 0, 0]
        lang[j if hi[j] - lo[j] > hi[k] - lo[k] else k] = 1
        for s, w in ((-1, lo[i]), (1, hi[i])):
            if "xyz"[i] + ("-" if s < 0 else "+") in ohne:
                continue
            p = []
            for a, c in ((0, 0), (1, 0), (1, 1), (0, 1)):
                q = [w, w, w]
                q[j], q[k] = (lo[j], hi[j])[a], (lo[k], hi[k])[c]
                p.append(q)
            aus = [0, 0, 0]
            aus[i] = s
            n.flaeche(p, aus, tex, lang)


def text(n, inhalt, x, y, z, hoch, fett=0.0):
    """Schrift als flaches Netz vor der Fläche, Mitte bei x, Grundlinie z"""
    cu = bpy.data.curves.new("Schrift", "FONT")
    cu.body, cu.size, cu.align_x, cu.resolution_u, cu.offset = inhalt, hoch, "CENTER", 2, fett
    ob = bpy.data.objects.new("Schrift", cu)
    me = ob.to_mesh()
    for p in me.polygons:
        n.flaeche([(x + me.vertices[i].co.x, y, z + me.vertices[i].co.y) for i in p.vertices], VORN, "schrift")
    ob.to_mesh_clear()
    bpy.data.objects.remove(ob)
    bpy.data.curves.remove(cu)


def band(n, x0, x1, y, z):
    """Schwarzes Ladenband: langer Streifen, bei x1 der Winkel am Pfosten"""
    s = 1 if x1 > x0 else -1
    quader(n, min(x0, x1), max(x0, x1), y - .008, y, z - .016, z + .016, "eisen", "y+")
    quader(n, x1 - .018, x1 + .018, y - .016, y, z - .065, z + .065, "eisen", "y+")
    quader(n, x1 + (.018 if s > 0 else -.05), x1 + (.05 if s > 0 else -.018), y - .010, y, z - .05, z + .05, "eisen", "y+")


def scheibe(n, x, y, z, r, d, tex):
    c = [(math.cos(math.tau * i / 8), math.sin(math.tau * i / 8)) for i in range(8)]
    n.flaeche([(x + a * r, y - d, z + b * r) for a, b in c], VORN, tex)
    for i in range(8):
        a, b = c[i], c[(i + 1) % 8]
        n.flaeche([(x + a[0] * r, y, z + a[1] * r), (x + b[0] * r, y, z + b[1] * r), (x + b[0] * r, y - d, z + b[1] * r), (x + a[0] * r, y - d, z + a[1] * r)],
                  (a[0] + b[0], 0, a[1] + b[1]), tex)


def dach(n, x0, x1, y0, z0, y1, z1, holz, hoch=.10):
    """Rahmen mit heller Kunststoffplatte, vorne (y0, z0) höher als hinten"""
    P = lambda x, t, h: Vector((x, y0 + (y1 - y0) * t, z0 + (z1 - z0) * t + h))
    n.flaeche([P(x0, 0, hoch), P(x1, 0, hoch), P(x1, 1, hoch), P(x0, 1, hoch)], UP, "folie_o")
    n.flaeche([P(x0, 0, hoch - .02), P(x1, 0, hoch - .02), P(x1, 1, hoch - .02), P(x0, 1, hoch - .02)], -UP, "folie")
    for x in (x0 + .02, x1 - .02):
        n.balken(P(x, 0, hoch / 2), P(x, 1, hoch / 2), .04, hoch, holz)
    for t in (0, 1):
        n.balken(P(x0, t, hoch / 2), P(x1, t, hoch / 2), .04, hoch, holz)
    n.balken(P(x0 + .04, .5, hoch / 2 - .01), P(x1 - .04, .5, hoch / 2 - .01), .05, hoch * .7, holz, UP, "e")


TIEF = -.45                                                # so weit reicht alles in den Boden


def pissoir(n):
    b, t, p = 1.15, 1.15, .09
    quader(n, -.10, b + .10, -.24, t, TIEF, .05, "stein", "z-")
    for x in (b * .32, b * .72):
        quader(n, x - .004, x + .004, -.24, .3, .05, .0515, "schwarz", "z-")
    for x in (0, b - p):
        quader(n, x, x + p, 0, p, .02, 2.32, "hell1", "z-")
        quader(n, x, x + p, t - p, t, TIEF, 2.16, "pis", "z-")
    for x0, x1 in ((.02, .05), (b - .05, b - .02)):          # Seitenwände, unten Rahmen, Riegel in der Mitte
        for x, s in ((x0, -1), (x1, 1)):                   # oben orange lasiert, unten dunkelbraun
            n.flaeche([(x, p, .74), (x, t - p, .74), (x, t - p, 2.14), (x, p, 2.22)], (s, 0, 0), "gelb_tuer", UP)
            n.flaeche([(x, p, .02), (x, t - p, .02), (x, t - p, .74), (x, p, .74)], (s, 0, 0), "rotb", UP)
        for z, tex in ((.07, "pis"), (.74, "gelb")):
            quader(n, x0 - .018, x1 + .018, p, t - p, z - .040, z + .040, tex, "y-y+")
    quader(n, p, b - p, t - .05, t - .02, .02, 2.15, "pis_wand", "x-x+")
    quader(n, p, b - p, .015, .06, 2.02, 2.32, "rotb", "x-x+")
    # Rinne aus Edelstahl an der Rückwand
    quader(n, p, b - p, t - .24, t - .05, .46, .60, "zink", "x-x+z+")
    n.flaeche([(p, t - .23, .585), (b - p, t - .23, .585), (b - p, t - .05, .52), (p, t - .05, .52)], UP, "folie_o")
    quader(n, p, b - p, t - .056, t - .05, .60, 1.25, "zink", "x-x+y+")
    # Schwingtüren
    m, z0, z1, y = b / 2, .55, 1.53, .02
    for x0, x1, rand in ((p + .008, m - .006, p - .02), (m + .006, b - p - .008, b - p + .02)):
        quader(n, x0, x1, y, y + .03, z0, z1 - (.02 if rand > m else 0), "hell2")
        for z in (.68, 1.39):
            band(n, rand + (.36 if rand < m else -.36), rand, y, z)
    a = .013                                               # Schild: Rahmen und Schrift aufgemalt
    x0, x1, s0, s1, v = p + .05, b - p - .10, .81, 1.32, y - .0035
    quader(n, x0 - .03, x1 + .03, y - .002, y, s0 - .03, s1 + .03, "tafel", "y+")
    for q in ((x0, x1, s0, s0 + a), (x0, x1, s1 - a, s1), (x0, x0 + a, s0, s1), (x1 - a, x1, s0, s1)):
        n.flaeche([(q[0], v, q[2]), (q[1], v, q[2]), (q[1], v, q[3]), (q[0], v, q[3])], VORN, "schrift")
    text(n, "Männer", (x0 + x1) / 2, v, 1.10, .215, .0035)
    text(n, "Pissoir", (x0 + x1) / 2, v, .88, .215, .0035)
    text(n, "ZIEHEN", .47, v, 1.475, .045)
    text(n, "PULL", .47, v, 1.435, .045)
    # Männchen auf der hellen Tafel
    x, y = .56, .013
    quader(n, x - .075, x + .075, y - .004, y, 2.08, 2.32, "tafel", "y+")
    scheibe(n, x, y - .005, 2.272, .024, .001, "schrift")
    n.flaeche([(x - .042, y - .006, 2.235), (x - .020, y - .006, 2.243), (x + .020, y - .006, 2.243), (x + .042, y - .006, 2.235), (x + .042, y - .006, 2.165),
               (x - .042, y - .006, 2.165)], VORN, "schrift")
    for s in (-1, 1):
        n.flaeche([(x + s * .004, y - .006, 2.165), (x + s * .042, y - .006, 2.165), (x + s * .036, y - .006, 2.095), (x + s * .012, y - .006, 2.095)], VORN, "schrift")
    dach(n, .0, b + .16, -.30, 2.36, t + .15, 2.16, "dach", .08)


def anhaengen(n, m, punkt):
    """hängt Netz m an n, jede Ecke durch punkt(Vector) bewegt"""
    i = len(n.v)
    n.v += [tuple(punkt(Vector(p))) for p in m.v]
    n.f += [tuple(k + i for k in f) for f in m.f]
    n.uv += m.uv
    n.wind += m.wind
    n.mat += m.mat


def blume(n, p, seed):
    rng = np.random.default_rng(seed)
    n.prisma(p, .045, .06, p.z, p.z + .11, "schwarz", 10, "innen", .01)
    for i in range(16):
        w = rng.uniform(0, math.tau)
        r = Vector((math.cos(w) * .5, math.sin(w) * .5, 1)).normalized()
        q = Vector((-math.sin(w), math.cos(w), 0)) * .006
        a, l = p + UP * .10, rng.uniform(.14, .24)
        n.flaeche([a - q, a + q, a + r * l], r.cross(q), "blatt" if i % 2 else "blatt_h", mat=3, wind=[(0, 0), (0, 0), (0, .10)])
    for w, h in ((.4, .34), (3.6, .29)):                    # zwei weiße Blüten
        a, b = p + UP * .10, p + Vector((math.cos(w) * .035, math.sin(w) * .035, h))
        q = Vector((.004, 0, 0))
        n.flaeche([a - q, a + q, b + q, b - q], VORN, "blatt", mat=3, wind=[(0, 0), (0, 0), (0, .10), (0, .10)])
        H.kugel(n, b, .038, "bluete", 3, (0, .10), 1, 6)


def waschplatz(n):
    """Überdachter Waschplatz links vom Pissoir (x < 0): Pfosten und Lage aus dem Foto zurückgerechnet"""
    x0, x1, y0, y1, u, o = -2.15, -.05, -.15, 2.45, 2.32, 2.53
    # Dach: Blenden aus neuem Holz, darauf verwitterte Bretter
    quader(n, x0, x1, y0, y0 + .04, u, o, "neu")
    quader(n, x0, x0 + .04, y0 + .04, y1, u, o, "neu")
    quader(n, x1 - .04, x1, y0 + .04, y1, u, o, "neu")
    quader(n, x0 + .04, x1 - .04, y1 - .04, y1, u, o, "neu")
    for y in (.43, 1.45):
        quader(n, x0 + .04, x1 - .04, y - .04, y + .04, u + .02, o, "neu1", "x-x+z+")
    k, y = 0, y0 - .16
    while y < y1 + .10:
        a, b = x0 - .22 - .02 * (k * 7 % 3), x1 + .20 + .02 * (k * 5 % 3)
        quader(n, a, b, y, y + .150, o, o + .028, "hell%d" % (k % 4))
        y, k = y + .154, k + 1
    # Pfosten mit verzinkten Schuhen
    for x, y, z, tex in ((-2.06, .43, u + .02, "neu1"), (-.45, .43, u + .02, "neu1"), (-.30, 1.17, 2.12, "neu1"), (-1.93, 2.33, u + .02, "neu1"), (-.10, 2.33, u + .02, "latte")):
        quader(n, x - .045, x + .045, y - .045, y + .045, .02, z, tex, "z-z+")
        if y < 2:
            quader(n, x - .049, x + .049, y - .049, y + .049, TIEF, .15, "zink", "z-")
        else:
            quader(n, x - .045, x + .045, y - .045, y + .045, TIEF, .03, tex, "z-")
    # Lamellenzaun hinten: Bretter abwechselnd vor und hinter den Leisten
    z, k = .12, 0
    while z < 2.12:
        y = 2.33 + (-.022 if k % 2 else .010)
        quader(n, -1.885, -.145, y, y + .012, z, z + .088, "latte" if k % 3 else "latte1", "x-x+")
        z, k = z + .083, k + 1
    for x in (-1.34, -.72):
        quader(n, x - .02, x + .02, 2.30, 2.306, .12, 2.12, "neu1", "y+")
    # Bretterwand vom Lamellenzaun zum Pissoir, Blick von links
    y, k = 1.22, 0
    for b in (.20, .15, .22, .17, .19, .15):
        x = -.16 - .012 * (k % 2)
        quader(n, x, x + .024, y, min(y + b, 2.285), .04, 1.94, "braun%d" % (k % 2))
        y, k = y + b, k + 1
    quader(n, -.20, -.13, 1.22, 2.285, 1.92, 2.10, "pis")
    quader(n, -.17, -.02, 1.02, 1.12, .0, 2.12, "braun0", "z-")                                    # breites Brett neben dem Pissoir
    waschtisch(n)
    # Regalbrettchen am vorderen Pfosten: Becher, Papierrolle
    x, y = -.45, .43
    for z, rueck in ((1.46, .30), (.99, .30)):
        quader(n, x - .060, x - .045, y - .075, y + .075, z - .24, z + rueck - .06, "gelb")
        quader(n, x - .29, x - .045, y - .10, y + .10, z, z + .018, "pis")
        for s in (-1, 1):
            n.flaeche([(x - .06, y + s * .012, z), (x - .22, y + s * .012, z), (x - .06, y + s * .012, z - .20)], (0, s, 0), "pis")
        n.flaeche([(x - .06, y - .012, z - .20), (x - .22, y - .012, z), (x - .22, y + .012, z), (x - .06, y + .012, z - .20)], (-1, 0, -1), "pis")
    n.prisma((x - .16, y), .032, .032, 1.478, 1.76, "weiss", 10, "folie")
    n.prisma((x - .165, y), .085, .085, 1.008, 1.24, "weiss", 14, "folie")
    p0 = Vector((x - .165, y - .085, 0))                   # loses Ende der Rolle weht
    for i in range(4):
        t0, t1 = i / 4, (i + 1) / 4
        q = lambda t: p0 + Vector((.05 * t + .02 * math.sin(t * 7), -.30 * t, 0))
        f = lambda t: .30 * t * t
        n.flaeche([q(t0) + UP * (1.01 - .06 * t0), q(t1) + UP * (1.01 - .06 * t1), q(t1) + UP * (1.235 - .10 * t1), q(t0) + UP * (1.235 - .10 * t0)], (-1, 0, 0), "weiss", mat=3,
                  wind=[(0, f(t0)), (0, f(t1)), (0, f(t1)), (0, f(t0))])


def waschtisch(n):
    a0, a1, b0, b1 = -1.63, -1.13, 1.24, 1.76
    for x in (a0 + .02, a1 - .20):
        for y in (b0 + .02, b1 - .14):
            quader(n, x, x + .18, y, y + .12, TIEF, .08, "beton", "z-")
    z0, z1 = .08, .93
    for i in range(4):                                     # Bretter links und rechts
        y = b0 + (b1 - b0) * i / 4
        for x, s in ((a0, -1), (a1, 1)):
            n.flaeche([(x, y, z0), (x, y + .128, z0), (x, y + .128, z1), (x, y, z1)], (s, 0, 0), ("pis_holz", "neu1")[i % 2], UP)
    n.flaeche([(a0, b1, z0), (a1, b1, z0), (a1, b1, z1), (a0, b1, z1)], (0, 1, 0), "pis_tuer", UP)
    n.flaeche([(a0, b0, z0), (a1, b0, z0), (a1, b0, z1), (a0, b0, z1)], VORN, "pis_holz", (1, 0, 0))
    quader(n, a0 + .05, a1 - .07, b0 - .018, b0, .30, z1 - .02, "pis_tuer", "y+")                  # Tür
    quader(n, a0, a1, b0 - .012, b0, z0, .285, "neu1", "y+")
    for z in (.42, .78):
        quader(n, a0 + .035, a0 + .06, b0 - .024, b0 - .016, z - .035, z + .035, "zink", "y+")
    scheibe(n, a1 - .11, b0 - .018, .82, .018, .001, "schwarz")
    m = a1 - .11                                           # Katzenloch unten
    n.flaeche([(m - .05, b0 - .0135, z0), (m + .05, b0 - .0135, z0), (m + .05, b0 - .0135, .19), (m + .03, b0 - .0135, .225), (m - .03, b0 - .0135, .225), (m - .05, b0 - .0135, .19)], VORN, "schwarz")
    quader(n, a0 - .035, a0 - .022, 1.42, 1.58, .66, .69, "messing")                               # Griff an der Seite
    for y in (1.43, 1.56):
        quader(n, a0 - .025, a0, y, y + .012, .665, .685, "messing", "x+")
    quader(n, a0 - .02, a1 + .02, b0 - .03, b1 + .01, z1, z1 + .018, "neu1", "z-")
    z = z1 + .019
    n.flaeche([(a0, b0 - .01, z), (a1, b0 - .01, z), (a1, b1, z), (a0, b1, z)], UP, "schwarz")
    c = [(math.cos(math.tau * i / 16), math.sin(math.tau * i / 16)) for i in range(16)]
    mx, my = -1.34, 1.42
    P = lambda i, r, h: (mx + c[i % 16][0] * r * 1.15, my + c[i % 16][1] * r, z + h)
    for i in range(16):                                    # Edelstahlbecken: Rand und flache Mulde
        n.flaeche([P(i, .150, .006), P(i + 1, .150, .006), P(i + 1, .125, .006), P(i, .125, .006)], UP, "zink")
        n.flaeche([P(i, .125, .006), P(i + 1, .125, .006), P(i + 1, .03, .002), P(i, .03, .002)], UP, "folie_o")
    n.flaeche([P(i, .03, .0025) for i in range(16)], UP, "eisen")
    n.prisma((mx, 1.60), .012, .010, z, z + .15, "zink", 8, "zink")                                # Hahn
    n.balken((mx, 1.60, z + .145), (mx, 1.49, z + .125), .016, .016, "zink")
    # Gestell dahinter mit Sprossen
    for x in (a0 + .01, a1 - .04):
        quader(n, x, x + .035, 1.735, 1.775, z1, 1.76, "pis")
    for h in (1.08, 1.24, 1.42, 1.58, 1.74):
        quader(n, a0 + .045, a1 - .04, 1.74, 1.765, h - .02, h + .02, "pis", "x-x+")
    quader(n, a0 + .045, a1 - .04, 1.766, 1.772, 1.09, 1.23, "schwarz", "x-x+")
    # Becherkasten: vier Löcher links, rundes Fenster vorne
    c0, c1, d0, h0, h1 = -1.56, -1.11, 1.47, 1.42, 1.80
    quader(n, c0, c1, d0, 1.735, h0, h1, "gelb_tuer")
    quader(n, c0 - .04, c1 + .04, d0 - .04, 1.76, h1, h1 + .018, "pis")
    for i in range(4):
        h = h0 + .065 + i * .083
        n.flaeche([(c0 - .002, 1.60 + a * .027, h + b * .027) for a, b in c], (-1, 0, 0), "schwarz")
    for r, tex, v in ((.155, "folie_o", .002), (.143, "braun0", .004)):
        n.flaeche([((c0 + c1) / 2 + a * r, d0 - v, (h0 + h1) / 2 + b * r) for a, b in c], VORN, tex)
    quader(n, -1.43, -1.23, 1.715, 1.725, 1.265, 1.405, "weiss")                                   # Schild: kein Trinkwasser / Hände waschen
    for x in (-1.38, -1.28):
        scheibe(n, x, 1.7145, 1.335, .040, .0005, "eisen")
        scheibe(n, x, 1.7138, 1.335, .032, .0005, "weiss")
    n.balken((-1.405, 1.7125, 1.31), (-1.355, 1.7125, 1.36), .007, .001, "rot", (0, 1, 0), "e")
    quader(n, -1.387, -1.373, 1.7125, 1.713, 1.315, 1.350, "eisen", "y+")
    quader(n, -1.29, -1.265, 1.7125, 1.713, 1.318, 1.330, "eisen", "y+")
    quader(n, -1.295, -1.285, 1.7125, 1.713, 1.318, 1.355, "eisen", "y+")
    quader(n, -1.20, -1.07, 1.60, 1.735, 1.05, 1.30, "gelb")                                       # Seifenspender aus Holz
    quader(n, -1.185, -1.175, 1.598, 1.60, 1.10, 1.24, "eisen", "y+")
    quader(n, -1.125, -1.090, 1.594, 1.60, 1.18, 1.27, "zink", "y+")
    quader(n, -1.14, -1.125, 1.66, 1.675, 1.30, 1.34, "weiss")
    quader(n, -1.18, -1.115, 1.655, 1.68, 1.34, 1.352, "weiss")
    p = Vector((-1.50, 1.60, z))                           # Seifenflasche
    n.prisma(p, .033, .033, z, z + .10, "weiss", 10, "weiss")
    n.prisma(p, .010, .008, z + .10, z + .15, "weiss", 6, "weiss")
    quader(n, p.x - .035, p.x + .012, p.y - .008, p.y + .008, z + .15, z + .16, "weiss")
    blume(n, Vector((-1.565, 1.69, z)), 4)


def toilette(n, x, rahmen, tuer, vorn, hinten, offen=False):
    b, t, p, hoch = 1.12, 1.2, .09, 2.30
    X = lambda a: x + a
    for a in (0, b - p):
        for y in (0, t - p):
            quader(n, X(a), X(a + p), y, y + p, TIEF if y else .06, hoch - (.10 if y else 0), rahmen, "z-")
        quader(n, X(a - .02), X(a + p + .02), -.05, .14, TIEF, .06, "beton", "z-")
    for a0, a1 in ((.02, .05), (b - .05, b - .02)):          # Seiten und Rückwand
        n.flaeche([(X(a0), p, TIEF), (X(a0), t - p, TIEF), (X(a0), t - p, hoch - .12), (X(a0), p, hoch - .02)], (-1, 0, 0), tuer, UP)
        n.flaeche([(X(a1), p, .1), (X(a1), t - p, .1), (X(a1), t - p, hoch - .12), (X(a1), p, hoch - .02)], (1, 0, 0), tuer, UP)
        quader(n, X(a0 - .015), X(a1 + .015), p, t - p, .56, .65, rahmen, "y-y+")
        quader(n, X(a0 - .015), X(a1 + .015), p, t - p, hoch - .14, hoch - .04, rahmen, "y-y+")
    quader(n, X(p), X(b - p), t - .05, t - .02, TIEF, hoch - .11, tuer, "x-x+z-")
    if offen:                                              # innen: helle Bretter, Boden, Sitzkasten, Papierhalter
        for a, s in ((.052, 1), (b - .052, -1)):
            n.flaeche([(X(a), p, .1), (X(a), t - p, .1), (X(a), t - p, hoch - .12), (X(a), p, hoch - .02)], (s, 0, 0), "pis_tuer", UP)
        n.flaeche([(X(p), t - .052, .1), (X(b - p), t - .052, .1), (X(b - p), t - .052, hoch - .11), (X(p), t - .052, hoch - .11)], VORN, "pis_tuer", UP)
        n.flaeche([(X(.05), p, .16), (X(b - .05), p, .16), (X(b - .05), t - .05, .16), (X(.05), t - .05, .16)], UP, "pis_holz")
        quader(n, X(.052), X(b - .052), .62, t - .053, .16, .60, "pis_tuer", "x-x+y+z-")
        n.prisma((X(b / 2), .86), .20, .20, .60, .625, "weiss", 16, "weiss")
        n.flaeche([(X(b / 2) + math.cos(math.tau * i / 16) * .13, .86 + math.sin(math.tau * i / 16) * .15, .627) for i in range(16)], UP, "schwarz")
        quader(n, X(b - .17), X(b - .052), .40, .52, 1.0, 1.25, "gelb")
        quader(n, X(b - .172), X(b - .17), .45, .47, 1.04, 1.18, "eisen", "x+")
        n.prisma((X(b * .55), t + .02), .055, .055, 1.9, 2.62, "folie", 10, "eisen")                # Lüftungsrohr hinter dem Dach
    else:
        n.flaeche([(X(p), p, 1.9), (X(b - p), p, 1.9), (X(b - p), t - .05, 1.9), (X(p), t - .05, 1.9)], UP, "innen")      # dunkel im Dachspalt
    quader(n, X(p), X(b - p), 0, p, hoch - .09, hoch, rahmen, "x-x+")
    quader(n, X(p), X(b - p), -.005, p, .08, .17, rahmen, "x-x+")
    # Tür und schmales festes Brett rechts
    z0, z1, f = .18, hoch - .10, .80
    quader(n, X(f + .004), X(b - p - .002), .010, .034, z0, z1, rahmen, "y+" if not offen else "")
    if not offen:
        n.flaeche([(X(p), .035, z0 - .01), (X(b - p), .035, z0 - .01), (X(b - p), .035, z1 + .01), (X(p), .035, z1 + .01)], VORN, "schwarz")
    m = H.Netz()                                           # Türblatt für sich, damit es auch offen stehen kann
    quader(m, X(p + .006), X(f - .004), .010, .034, z0, z1, tuer if not offen else "pis_tuer", "y+" if not offen else "")
    for z in (.53, 1.81):
        band(m, X(f - .36), X(f + .01), .010, z)
    quader(m, X(p + .02), X(p + .09), -.025, .010, .98, 1.18, "gelb", "y+")                    # Griff mit Loch, Riegel
    scheibe(m, X(p + .125), .010, 1.10, .017, .001, "schwarz")
    quader(m, X(p - .02), X(p + .06), -.012, .010, .855, .90, "zink", "y+")
    if offen:
        for z in (.42, 1.86):                              # Rückseite: Querleisten und Strebe
            quader(m, X(p + .03), X(f - .03), .034, .058, z - .05, z + .05, "pis_holz", "y-")
        m.balken((X(p + .08), .046, .47), (X(f - .08), .046, 1.81), .09, .024, "pis_holz", (0, 1, 0), "e")
        quader(m, X(p + .02), X(p + .08), .034, .075, .96, 1.20, "gelb", "y-")
        text(m, "Toilette", X(.44), .0085, 1.62, .085)
        w, ang = math.radians(97), Vector((X(f), .010, 0))
        c, s = math.cos(w), math.sin(w)
        anhaengen(n, m, lambda q: Vector((ang.x + (q.x - ang.x) * c - (q.y - ang.y) * s, ang.y + (q.x - ang.x) * s + (q.y - ang.y) * c, q.z)))
    else:
        anhaengen(n, m, lambda q: q)
    for a, z in ((p / 2, 2.16), (p / 2, .62), (p / 2, .13), (b - p / 2, 2.16), (b - p / 2, .62), (b - p / 2, .13)):       # Holzdübel
        scheibe(n, X(a), 0, z, .034, .022, "gelb" if rahmen == "gelb" else "hell2")
    # Türschließer: Schnur mit Stein
    a = b - p - .035
    quader(n, X(f - .02), X(a + .05), -.018, -.012, 2.150, 2.156, "eisen")
    quader(n, X(a - .002), X(a + .002), -.017, -.013, 1.32, 2.15, "seil", "z-z+")
    H.kugel(n, Vector((X(a), -.03, 1.265)), .036, "weiss", hoch=1.75)
    # Klappdach auf Latten, vorne hoch
    dach(n, X(-.10), X(b + .10), -.42, vorn, t + .18, hinten, rahmen, .11)
    for a in (.12, b - .12):
        n.balken((X(a), .10, hoch - .02), (X(a), .10, vorn - (vorn - hinten) * .29), .035, .035, rahmen, (0, 1, 0), "e")
    n.balken((X(.05), t - .06, hoch - .08), (X(b - .05), t - .06, hoch - .08), .09, .09, rahmen, UP)


def wand(n, x0, x1, seed, kipp=0.0):
    """Bretterwand: breite Bretter, darüber Deckbretter; unten Klappe mit verzinkten Bändern, kipp = steht unten so weit vor"""
    rng = np.random.default_rng(seed)
    y, naht, oben = .26, .70, 1.94
    n.flaeche([(x0, y + .045, TIEF), (x1, y + .045, TIEF), (x1, y + .045, 2.10), (x0, y + .045, 2.10)], (0, 1, 0), "hell3", UP)
    anzahl = max(3, round((x1 - x0) / .145))
    if anzahl % 2 == 0:
        anzahl += 1
    w = [1.25 if i % 2 else .78 for i in range(anzahl)]
    w = [v * (x1 - x0) / sum(w) for v in w]
    x = x0
    vor = lambda z: kipp * max(0.0, naht - z) / naht
    for i, v in enumerate(w):
        deck = i % 2 == 1
        yy = y - (.024 if deck else 0)
        u = .02 if deck else 0
        tex = "hell%d" % (rng.choice((0, 2)) if deck else rng.choice((1, 3)))
        for a, c in ((-.06 - rng.uniform(0, .02), naht - .004), (naht + .004, oben)):
            q = (x - u, x + v + u)
            n.flaeche([(q[0], yy - vor(a), a), (q[1], yy - vor(a), a), (q[1], yy - vor(c), c), (q[0], yy - vor(c), c)], VORN, tex, UP)
            if deck:
                for qx, s in ((q[0], -1), (q[1], 1)):
                    n.flaeche([(qx, yy - vor(a), a), (qx, y - vor(a), a), (qx, y - vor(c), c), (qx, yy - vor(c), c)], (s, 0, 0), tex, UP)
        x += v
    if kipp:
        for x, s in ((x0, -1), (x1, 1)):
            n.flaeche([(x, y, naht), (x, y - vor(-.06), -.06), (x, y - vor(-.06) + .03, -.06), (x, y + .03, naht)], (s, 0, 0), "hell3", UP)
    n.flaeche([(x0, y + .002, naht - .006), (x1, y + .002, naht - .006), (x1, y + .002, naht + .006), (x0, y + .002, naht + .006)], VORN, "schwarz")
    quader(n, x0, x1, y - .055, y + .05, oben - .01, 2.13, "hell0")                               # Abdeckbrett
    for t in (.27, .68):                                   # Bänder an der Klappe
        a = x0 + sum(w[:1 + 2 * round(t * (anzahl - 1) / 2 - .5)]) + w[1] / 2
        quader(n, a - .016, a + .016, y - .030, y - .024, naht - (.0 if kipp else .15), naht + .15, "zink", "y+")
        for z in ((.05, .11) if kipp else (-.11, -.05, .05, .11)):
            scheibe(n, a, y - .030, naht + z, .005, .002, "eisen")
    quader(n, x1 - .30, x1 - .14, y - .040 - vor(.07), y - .024 - vor(.07), .055, .085, "zink", "y+")                    # Riegel


def lichterkette(n, k, a, b, sack, birnen):
    a, b = Vector(a), Vector(b)
    f = lambda t: a.lerp(b, t) - UP * sack * 4 * t * (1 - t)
    ax = (b - a).normalized()
    q = ax.cross(UP).normalized()
    for i in range(24):
        t0, t1 = i / 24, (i + 1) / 24
        for w in (q * .006, UP * .006):
            n.flaeche([f(t0) - w, f(t1) - w, f(t1) + w, f(t0) + w], w.cross(ax), "schnur", mat=1, wind=[(k, t0), (k, t1), (k, t1), (k, t0)])
    for i in range(birnen):
        t = (i + .5) / birnen
        c = f(t)
        n.flaeche([c - ax * .012, c + ax * .012, c + ax * .012 - UP * .04, c - ax * .012 - UP * .04], q, "schwarz", mat=1, wind=[(k, t)] * 4)
        H.kugel(n, c - UP * .065, .026, "licht", 2, (k, t), 1.25, 5)


def build():
    n = H.Netz()
    waschplatz(n)
    pissoir(n)
    wand(n, 1.15, 2.65, 1)
    toilette(n, 2.65, "gelb", "gelb_tuer", 2.62, 2.26)
    wand(n, 3.77, 5.17, 2, .16)
    quader(n, 1.32, 2.48, .42, 1.05, TIEF, 2.20, "schwarz", "z-")                                 # schwarzer Behälter hinter der Wand
    toilette(n, 5.17, "blass", "blass_tuer", 2.46, 2.24, True)
    wand(n, 6.29, 7.42, 3)
    quader(n, 7.42, 7.51, .22, .31, TIEF, 2.42, "hell1", "z-")                                    # Endpfosten
    # Lichterkette vom Baum am Hang quer über den Weg zu einem Mast hinter dem Sichtzaun
    lichterkette(n, 0, (2.83, 4.00, 3.70), (3.81, -7.12, 3.05), .30, 22)
    n.prisma((3.81, -7.12), .028, .028, -1.6, 3.10, "zink", 8, "zink")
    im = bild()
    me = bpy.data.meshes.new("pipiboxen")
    me.from_pydata(n.v, [], n.f)
    for name in MATS:                                      # Ketten mit eigenem Material (anderes Bild als bei der Außenbar)
        me.materials.append(H.material(name if name == "Pipiboxen" else name + "_Pipi", im))
    licht = me.materials[2].node_tree.nodes
    p = next(k for k in licht if k.type == "BSDF_PRINCIPLED")
    for l in list(p.inputs["Base Color"].links):
        me.materials[2].node_tree.links.remove(l)
    p.inputs["Base Color"].default_value = (1, .72, .38, 1)
    p.inputs["Emission Color"].default_value = (1, .55, .20, 1)
    p.inputs["Emission Strength"].default_value = 1
    me.materials[0].use_backface_culling = True
    me.polygons.foreach_set("material_index", n.mat)
    for name, daten in (("UVMap", n.uv), ("Wind", n.wind)):
        me.uv_layers.new(name=name).data.foreach_set("uv", np.array(daten, np.float32).ravel())
    me.uv_layers.active_index = 0
    me.validate()
    me.update()
    return me


ORT = (11.80, -54.05)                                      # linke vordere Ecke des Pissoirs im Luftbild
DREHUNG = math.radians(256.3)


def in_master():
    assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
    assert not any(len(w.modal_operators) for w in bpy.context.window_manager.windows)
    ob = bpy.data.objects.get("pipiboxen")
    me = build()
    if ob:
        alt = ob.data
        ob.data = me
        if alt.users == 0:
            bpy.data.meshes.remove(alt)
        me.name = "pipiboxen"
        return ob
    col = bpy.data.collections.get("Neu_pipiboxen")
    if col is None:
        col = bpy.data.collections.new("Neu_pipiboxen")
        bpy.data.collections["Strand_Objekte"].children.link(col)
    ob = bpy.data.objects.new("pipiboxen", me)
    col.objects.link(ob)
    g = bpy.data.objects["Gelaende_Kern"]
    hit = g.ray_cast(g.matrix_world.inverted() @ Vector((*ORT, 50)), (0, 0, -1))[1]
    ob.location = (*ORT, (g.matrix_world @ hit).z)
    ob.rotation_euler = (0, 0, DREHUNG)
    bpy.context.view_layer.update()
    return ob


if __name__ == "__main__":
    pre = sys.argv[sys.argv.index("--") + 1]
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    sc = bpy.context.scene
    ob = bpy.data.objects.new("pipiboxen", build())
    sc.collection.objects.link(ob)
    print("BOXEN", {m: sum(len(p.vertices) - 2 for p in ob.data.polygons if p.material_index == i) for i, m in enumerate(MATS)}, "Dreiecke")
    bpy.ops.mesh.primitive_plane_add(size=60)
    b = bpy.data.materials.new("Boden")
    b.use_nodes = True
    next(k for k in b.node_tree.nodes if k.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (.45, .42, .38, 1)
    bpy.context.object.data.materials.append(b)
    s = bpy.data.objects.new("Sonne", bpy.data.lights.new("Sonne", "SUN"))
    s.data.energy, s.rotation_euler = 2.4, (math.radians(42), 0, math.radians(-30))
    sc.collection.objects.link(s)
    sc.world = sc.world or bpy.data.worlds.new("Welt")
    sc.world.use_nodes = True
    hg = next(k for k in sc.world.node_tree.nodes if k.type == "BACKGROUND")
    hg.inputs[0].default_value, hg.inputs[1].default_value = (.72, .80, .92, 1), .9
    kam = bpy.data.objects.new("Kamera", bpy.data.cameras.new("Kamera"))
    sc.collection.objects.link(kam)
    sc.camera = kam
    sc.view_settings.view_transform = "Standard"
    for name, ort, ziel, linse, res in (("foto", (-6.65, -3.60, 1.70), (6.0, -1.9, 1.05), 28, (1500, 675)), ("wasch", (-3.4, -.6, 1.6), (-1.0, 1.7, 1.15), 28, (900, 900)),
                                        ("vorn", (2.4, -8, 2.2), (2.4, 0, 1.2), 28, (1400, 560))):
        kam.location = ort
        kam.rotation_euler = (Vector(ziel) - Vector(ort)).to_track_quat("-Z", "Y").to_euler()
        kam.data.lens = linse
        sc.render.resolution_x, sc.render.resolution_y = res
        sc.render.filepath = f"{pre}_{name}.png"
        bpy.ops.render.render(write_still=True)
