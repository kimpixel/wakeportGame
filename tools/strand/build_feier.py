# Erzeugt Möbel und Deko der Feier an der Außenbar nach einem Foto des Nutzers (Bierzeltgarnituren mit weißen Stretch-Hussen, Läufer aus
# Packpapier, Flaschen mit Gräsern und Mohn, Blumenketten, Lichterketten vom Partyzelt zur Bar). Keine Marken, Etiketten ohne Schrift.
#
# Vorschau (aus dem Projektordner):
#   blender -b --factory-startup --python tools/strand/build_feier.py -- vorschau PRÄFIX
# Modelle für den Master:
#   blender -b --factory-startup --python tools/strand/build_feier.py -- modelle ZIEL.blend
# Im offenen Master: Text mit exec laden (__name__ nicht "__main__") und in_master(ZIEL) aufrufen. Stehen die Dinge schon, wird nur ihr
# Netz ersetzt, die Lage bleibt.
#
# Zu sehen ist das alles nur im Strand-Modus (scripts/beach_party.gd), nie beim Fahren.
# Modelle: festtisch_a/_b/_c (mit Deko), festbank, festkette (Lichterketten, Ursprung = Außenbar), blumenkette (um den Hals).
# Materialien: "Feier" (Atlas mit Farbe, Relief, Rauheit), "Feier_Glas" (durchsichtig), "Halme" (Gräser, Blumen, Papierenden: biegt der Wind),
# "Kette_Schnur"/"Kette_Licht" (schwingen im Wind). UV-Ebene "Wind" wie in build_aussenbar.py: Kette = (Nummer, Anteil), Halme = (0, Biegsamkeit).
import math
import random
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

TL, TB, TH = 2.20, .70, .76              # Tisch
BL, BB, BH = 2.20, .27, .48              # Bank
G = 2048                                 # Atlas (Pixel)
PX = 500.0                               # Pixel je m auf dem Stoff
FELD = {                                 # x0, y0, x1, y1 von oben
    "t_lang": (4, 4, 1104, 384), "t_oben": (4, 392, 1104, 742), "t_kurz": (1112, 4, 1462, 384),
    "b_lang": (4, 750, 1104, 990), "b_oben": (4, 998, 1104, 1134), "b_kurz": (1112, 392, 1248, 632),
    "papier": (4, 1142, 904, 1354), "holz": (1112, 640, 1624, 896), "karte": (1256, 392, 1456, 632),
    "bluete": (1470, 4, 1726, 260), "etikett0": (1470, 268, 1726, 396), "etikett1": (1470, 404, 1726, 532),
}
FARBEN = {"schwarz": (.045, .045, .05), "gummi": (.03, .03, .03), "stiel": (.27, .40, .16), "gras": (.62, .54, .36), "aehre": (.70, .60, .43),
          "mohn": (.78, .045, .03), "mohn2": (.90, .16, .07), "mitte": (.06, .05, .04), "gelb": (.96, .78, .10), "pink": (.90, .22, .50),
          "orange": (.95, .45, .07), "weiss": (.94, .93, .90), "gruen": (.38, .68, .24), "blau": (.25, .50, .80), "schnur": (.10, .10, .10),
          "bernstein": (.80, .38, .08), "limo": (.88, .62, .22), "minze": (.20, .45, .14), "kork": (.60, .45, .28), "braun": (.16, .07, .025),
          "strohhalm": (.92, .90, .84), "wasser": (.75, .80, .78), "blatt": (.16, .32, .10), "eis": (.90, .93, .93)}
RAU = {"schwarz": .45, "gummi": .8, "bernstein": .08, "limo": .08, "braun": .10, "wasser": .05, "eis": .1}
PAL = list(FARBEN)
MATS = ("Feier", "Feier_Glas", "Halme", "Kette_Schnur", "Kette_Licht")
KETTEN_BLUETEN = ("gelb", "pink", "orange", "weiss", "gruen", "mohn2", "blau")


# ---------------------------------------------------------------- Bild

def rauschen(rng, w, h, cx, cy):
    g = rng.random((cy + 2, cx + 2))
    x, y = np.arange(w) * cx / w, np.arange(h) * cy / h
    x0, y0 = x.astype(int), y.astype(int)
    fx, fy = x - x0, (y - y0)[:, None]
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    a = g[y0][:, x0] * (1 - fx) + g[y0][:, x0 + 1] * fx
    b = g[y0 + 1][:, x0] * (1 - fx) + g[y0 + 1][:, x0 + 1] * fx
    return a * (1 - fy) + b * fy - .5


def bild_aus(name, werte, daten=False):
    im = bpy.data.images.get(name) or bpy.data.images.new(name, G, G)
    if daten:
        im.colorspace_settings.name = next(i.identifier for i in im.colorspace_settings.bl_rna.properties["name"].enum_items if i.identifier.startswith("Non-Color"))
    voll = np.ones((G, G, 4), np.float32)
    voll[..., :3] = np.clip(werte, 0, 1)[::-1]
    im.pixels.foreach_set(voll.ravel())
    im.update()
    im.pack()
    return im


def bilder():
    rng = np.random.default_rng(12)
    farbe = np.ones((G, G, 3), np.float32) * .5
    hoehe = np.zeros((G, G), np.float32)           # in m, je Feld eigene Maße: relief() rechnet mit px/m
    rau = np.ones((G, G), np.float32) * .8

    def stelle(f):
        x0, y0, x1, y1 = FELD[f]
        h, w = y1 - y0, x1 - x0
        yy, xx = np.mgrid[0:h, 0:w]
        return (slice(y0, y1), slice(x0, x1)), w, h, xx / PX, yy / PX      # Lage in m, y von oben

    def stoff(f, fuesse, kanten):
        """Stretchstoff: feine Maschen, Spannfalten strahlen von Füßen und Ecken aus, Saum unten"""
        s, w, h, x, y = stelle(f)
        z = np.zeros((h, w))
        for (px, py), kraft in fuesse:
            dx, dy = x - px, y - py
            r = np.hypot(dx, dy) + 1e-4
            a = np.arctan2(dy, dx)
            ph = rng.random() * 6
            welle = np.sin(a * 17 + ph) * .6 + np.sin(a * 29 + ph * 2) * .4
            z += kraft * .0011 * np.maximum(welle, -.35) * np.exp(-r / .30) * np.clip(r / .05, 0, 1)
        z += rauschen(rng, w, h, max(int(w / 90), 2), max(int(h / 90), 2)) * .0016
        z += rauschen(rng, w, h, max(int(w / 25), 2), max(int(h / 60), 2)) * .0004
        yy, xx = np.mgrid[0:h, 0:w]
        masche = np.sin(xx * math.pi * .8) * np.cos(yy * math.pi * .55 + (xx % 2) * 1.5)
        z += masche * .00005
        ton = 1 + rauschen(rng, w, h, 7, 4) * .035 + rauschen(rng, w, h, w // 6, h // 6) * .018 + masche * .012
        fleck = np.clip(rauschen(rng, w, h, 11, 6) - .22, 0, 1) * .10
        sand = np.clip((y - (h / PX - .10)) / .10, 0, 1) ** 2 * .30 * (1 + rauschen(rng, w, h, 30, 8)) if kanten else 0 * x
        ton = np.clip(ton * (1 - fleck), 0, 1.02)
        c = np.array((.875, .875, .865)) * ton[..., None]
        farbe[s] = c * (1 - sand[..., None]) + np.array((.62, .54, .43)) * sand[..., None]
        hoehe[s] = z
        rau[s] = .82

    def seite(l, h):
        return [((.10, h), 1.5), ((l - .10, h), 1.5), ((.0, .0), 1.0), ((l, .0), 1.0)]
    stoff("t_lang", seite(TL, TH), True)
    stoff("t_kurz", seite(TB, TH), True)
    stoff("t_oben", [((0, 0), .8), ((TL, 0), .8), ((0, TB), .8), ((TL, TB), .8)], False)
    stoff("b_lang", seite(BL, BH), True)
    stoff("b_kurz", seite(BB, BH), True)
    stoff("b_oben", [((0, 0), .6), ((BL, 0), .6), ((0, BB), .6), ((BL, BB), .6)], False)

    # Packpapier: feine Fasern, Knitter, ein paar Wasserränder
    s, w, h, x, y = stelle("papier")
    faser = rauschen(rng, w, h, w // 3, h // 2) * .10 + rauschen(rng, w, h, w // 30, h - 2) * .07
    knick = np.zeros((h, w))
    for _ in range(26):
        a, px, py = rng.random() * math.pi, rng.random() * w / PX, rng.random() * h / PX
        d = (x - px) * math.sin(a) - (y - py) * math.cos(a)
        l = (x - px) * math.cos(a) + (y - py) * math.sin(a)
        knick += rng.uniform(-1, 1) * np.exp(-np.abs(d) / .006) * np.exp(-(l / rng.uniform(.05, .22)) ** 2)
    c = np.array((.80, .665, .475)) * (1 + faser + knick * .05 + rauschen(rng, w, h, 6, 3) * .06)[..., None]
    for _ in range(4):
        r = np.hypot(x - rng.random() * w / PX, y - rng.random() * h / PX)
        c *= (1 - .16 * np.exp(-((r - .036) / .0022) ** 2))[..., None]
    farbe[s], hoehe[s], rau[s] = c, knick * .0009 + faser * .0006, .74

    # Holz (Unterseite der Platten): Maserung längs
    s, w, h, x, y = stelle("holz")
    ma = rauschen(rng, w, h, 5, h // 5) * .5 + rauschen(rng, w, h, 18, h - 2) * .3
    fuge = np.exp(-(((yy_ := np.mgrid[0:h, 0:w][0]) % 86 - 2) / 1.5) ** 2)
    farbe[s] = np.array((.70, .50, .29)) * ((1 + ma * .55) * (1 - fuge * .6))[..., None]
    hoehe[s], rau[s] = ma * .0008 - fuge * .002, .6

    # Karte mit Linien zum Hineinschreiben (Gästebuch), Rand vom schwarzen Klemmbrett
    s, w, h, x, y = stelle("karte")
    yy, xx = np.mgrid[0:h, 0:w]
    blatt = np.where((yy % 22 < 1) & (xx > 22) & (xx < w - 22) & (yy > 50), .70, .92)
    for z in range(3):                                         # drei Zeilen Gekritzel, nichts Lesbares
        for i in range(24, 24 + rng.integers(70, 130)):
            q = int(68 + z * 22 - 4 + 3.4 * math.sin(i * .9) + 2 * math.sin(i * .37))
            blatt[q:q + 2, i] = .25
    rand = (xx < 9) | (xx > w - 10) | (yy < 16) | (yy > h - 10)
    farbe[s] = np.where(rand, .05, blatt)[..., None] * np.array((1, .985, .95))
    rau[s] = .6

    # Blütenblatt (Mohn/Hibiskus): Adern hell auf dunkel, wird mit der Farbe der Palette nicht gemischt: rot
    s, w, h, x, y = stelle("bluete")
    yy, xx = np.mgrid[0:h, 0:w]
    a = np.arctan2(xx - w / 2, h - yy + 1)
    r = np.hypot(xx - w / 2, h - yy) / h
    ader = np.sin(a * 46 + np.sin(r * 9) * .5) * .5 + .5
    c = np.array((.80, .05, .03)) * (1 - .22 * ader * r)[..., None] * (1 + rauschen(rng, w, h, 9, 9) * .25)[..., None]
    dunkel = np.clip((.26 - r) / .12, 0, 1)[..., None]
    farbe[s] = c * (1 - dunkel) + np.array((.05, .02, .03)) * dunkel
    hoehe[s], rau[s] = ader * .0004, .55

    # Etiketten ohne Schrift: Papier mit Streifen und Punkten
    for f, grund, b, d in (("etikett0", (.90, .87, .78), (.20, .42, .38), (.82, .42, .25)), ("etikett1", (.88, .62, .56), (.93, .90, .84), (.40, .16, .16))):
        s, w, h, x, y = stelle(f)
        yy, xx = np.mgrid[0:h, 0:w]
        c = np.ones((h, w, 3)) * grund
        c[(yy < 14) | (yy > h - 15)] = b
        c[(yy > 22) & (yy < 26) | (yy > h - 27) & (yy < h - 23)] = d
        for k in range(4):
            c[np.hypot(xx - 32 - k * 64, yy - h / 2) < 20] = b if k % 2 else d
            c[np.hypot(xx - 32 - k * 64, yy - h / 2) < 11] = grund
        farbe[s] = c * (1 + rauschen(rng, w, h, 40, 20) * .05)[..., None]
        rau[s] = .55

    for i, n in enumerate(PAL):
        x0 = 1736 + (i % 8) * 36
        y0 = 4 + (i // 8) * 36
        farbe[y0:y0 + 36, x0:x0 + 36] = FARBEN[n]
        rau[y0:y0 + 36, x0:x0 + 36] = RAU.get(n, .6)
    dx = np.zeros_like(hoehe)
    dy = np.zeros_like(hoehe)
    for f in FELD:                                             # Gefälle je Feld, sonst Kanten an den Feldgrenzen
        s = stelle(f)[0]
        dy[s], dx[s] = np.gradient(hoehe[s] * PX)
    n = np.dstack((-dx, dy, np.ones_like(dx)))
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    orm = np.dstack((np.ones_like(rau), rau, np.zeros_like(rau)))
    return bild_aus("Feier", farbe), bild_aus("Feier_normal", n * .5 + .5, True), bild_aus("Feier_orm", orm, True)


FERTIG = []


def materialien():
    if FERTIG:
        return FERTIG
    im, nm, orm = bilder()
    for name in MATS:
        m = bpy.data.materials.new(name if name.startswith("Feier") else name + "_Feier")
        m.use_nodes = True
        t = m.node_tree
        t.nodes.clear()
        aus = t.nodes.new("ShaderNodeOutputMaterial")
        p = t.nodes.new("ShaderNodeBsdfPrincipled")
        t.links.new(p.outputs[0], aus.inputs[0])
        m.use_backface_culling = False
        if name in ("Feier", "Halme", "Kette_Schnur"):
            b = t.nodes.new("ShaderNodeTexImage")
            b.image = im
            t.links.new(b.outputs[0], p.inputs["Base Color"])
            p.inputs["Roughness"].default_value = .8
        if name == "Feier":
            b = t.nodes.new("ShaderNodeTexImage")
            b.image = orm
            tr = t.nodes.new("ShaderNodeSeparateColor")
            t.links.new(b.outputs[0], tr.inputs[0])
            t.links.new(tr.outputs[1], p.inputs["Roughness"])
            b = t.nodes.new("ShaderNodeTexImage")
            b.image = nm
            q = t.nodes.new("ShaderNodeNormalMap")
            q.uv_map = "UVMap"
            t.links.new(b.outputs[0], q.inputs["Color"])
            t.links.new(q.outputs[0], p.inputs["Normal"])
        if name == "Feier_Glas":
            p.inputs["Base Color"].default_value = (.86, .93, .90, 1)
            p.inputs["Alpha"].default_value = .20
            p.inputs["Roughness"].default_value = .05
            m.surface_render_method = "BLENDED"
        if name == "Kette_Licht":
            p.inputs["Base Color"].default_value = (1, .86, .62, 1)
            p.inputs["Emission Color"].default_value = (1, .80, .48, 1)
            p.inputs["Emission Strength"].default_value = 1.0
        FERTIG.append(m)
    return FERTIG


# ---------------------------------------------------------------- Netz

class Netz:
    def __init__(self):
        self.v, self.f, self.uv, self.wind, self.mat, self.glatt = [], [], [], [], [], []

    def p(self, q):
        self.v.append(tuple(q))
        return len(self.v) - 1

    def fl(self, idx, uv, mat=0, wind=None, glatt=True):
        self.f.append(tuple(idx))
        self.uv += uv
        self.wind += wind or [(0, 0)] * len(idx)
        self.mat.append(mat)
        self.glatt.append(glatt)

    def gitter(self, reihen, uv, mat=0, wind=None, zu=False):
        """reihen: Punktnummern; uv(i, j) und wind(i, j) je Punkt; zu = Spalten geschlossen"""
        for j in range(len(reihen) - 1):
            m = len(reihen[j])
            for i in range(m if zu else m - 1):
                k = (i + 1) % m
                e = ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))
                self.fl((reihen[j][i], reihen[j][k], reihen[j + 1][k], reihen[j + 1][i]), [uv(*q) for q in e], mat, [wind(*q) for q in e] if wind else None)

    def rohr(self, punkte, r, farbe, k=6, mat=0, wind=None, zu=True):
        """Rohr durch die Punkte; r = Halbmesser (Zahl oder je Punkt); wind je Punkt"""
        punkte = [Vector(q) for q in punkte]
        rr = r if isinstance(r, (list, tuple)) else [r] * len(punkte)
        ringe = []
        s = None
        for i, q in enumerate(punkte):
            d = (punkte[min(i + 1, len(punkte) - 1)] - punkte[max(i - 1, 0)]).normalized()
            s = (d.cross(Vector((0, 0, 1)) if abs(d.z) < .9 else Vector((1, 0, 0))) if s is None else s - d * s.dot(d)).normalized()
            t = d.cross(s)
            ringe.append([self.p(q + (s * math.cos(math.tau * a / k) + t * math.sin(math.tau * a / k)) * rr[i]) for a in range(k)])
        u = pal(farbe)
        self.gitter(ringe, lambda i, j: u, mat, (lambda i, j: wind[j]) if wind else None, True)
        if zu:
            for ring, w in ((ringe[0][::-1], 0), (ringe[-1], -1)):
                self.fl(ring, [u] * k, mat, [wind[w]] * k if wind else None, False)

    def dreh(self, profil, o, farbe, k=14, mat=0, feld=None):
        """Drehkörper aus (Halbmesser, Höhe); feld = Bild einmal herum"""
        o = Vector(o)
        ringe = [[self.p(o + Vector((math.cos(math.tau * i / k) * max(r, 1e-4), math.sin(math.tau * i / k) * max(r, 1e-4), z))) for i in range(k)] for r, z in profil]
        z0, z1 = profil[0][1], profil[-1][1]
        u = (lambda i, j: im_feld(feld, i / k, (profil[j][1] - z0) / (z1 - z0))) if feld else (lambda i, j, q=pal(farbe): q)
        self.gitter(ringe, u, mat, None, True)

    def kasten(self, a, b, farbe=None, feld=None):
        ecken = [self.p((x, y, z)) for z in (a[2], b[2]) for x, y in ((a[0], a[1]), (b[0], a[1]), (b[0], b[1]), (a[0], b[1]))]
        for f in ((3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
            self.fl([ecken[i] for i in f], [im_feld(feld, *q) for q in ((0, 0), (1, 0), (1, 1), (0, 1))] if feld else [pal(farbe)] * 4, 0, None, False)

    def netz(self, name):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.v, [], self.f)
        for n, d in (("UVMap", self.uv), ("Wind", self.wind)):
            me.uv_layers.new(name=n).data.foreach_set("uv", np.array(d, np.float32).ravel())
        benutzt = sorted(set(self.mat))
        ms = materialien()
        for i in benutzt:
            me.materials.append(ms[i])
        me.polygons.foreach_set("material_index", [benutzt.index(m) for m in self.mat])
        me.polygons.foreach_set("use_smooth", self.glatt)
        me.uv_layers.active_index = 0
        me.validate()
        me.update()
        return me


def pal(n):
    i = PAL.index(n)
    return (1736 + (i % 8) * 36 + 18) / G, 1 - (4 + (i // 8) * 36 + 18) / G


def im_feld(f, a, b):
    """a nach rechts, b nach oben (0..1)"""
    x0, y0, x1, y1 = FELD[f]
    r = 2
    return (x0 + r + a * (x1 - x0 - 2 * r)) / G, 1 - (y1 - r - b * (y1 - y0 - 2 * r)) / G


# ---------------------------------------------------------------- Garnitur

def husse(n, l, b, h, art, bogen):
    """Stretch-Husse: oben straff, an den Füßen festgehakt, dazwischen lange Bögen; die Seiten sind leicht eingezogen."""
    rc = .035
    # Umriss: Punkte (x, y, Normale, Seite, Anteil auf der Seite)
    um = []

    def seite(a, e, nr, m):
        for i in range(m):
            t = i / m
            um.append((a + (e - a) * t, nr))
    ex, ey = l / 2 - rc, b / 2 - rc
    teile = [((-ex, -b / 2), (ex, -b / 2), 26), ((l / 2, -ey), (l / 2, ey), 8), ((ex, b / 2), (-ex, b / 2), 26), ((-l / 2, ey), (-l / 2, -ey), 8)]
    for k, (a, e, m) in enumerate(teile):
        seite(Vector(a), Vector(e), k, m)
        c = Vector((math.copysign(ex, e[0]), math.copysign(ey, e[1])))
        for i in range(4):                                   # runde Ecke
            w = -math.pi / 2 + k * math.pi / 2 + (math.pi / 2) * i / 4
            um.append((c + Vector((math.cos(w), math.sin(w))) * rc, k if i < 2 else (k + 1) % 4))
    m = len(um)

    def unten(q, nr):
        """Höhe der Unterkante"""
        halb, w = (l / 2, q.x) if nr in (0, 2) else (b / 2, q.y)
        fuss = .11 if nr in (0, 2) else .05
        t = min(max(abs(w) / (halb - fuss), 0), 1)
        return (bogen if nr in (0, 2) else .035) * max(1 - t ** 2.6, 0) ** .62

    def normale(q):
        d = Vector((max(abs(q.x) - ex, 0) * math.copysign(1, q.x), max(abs(q.y) - ey, 0) * math.copysign(1, q.y)))
        return d.normalized()
    kante = .012
    reihen, hoch = [], []
    for w in (90, 60, 30, 0):                                # Rundung oben
        c, s = math.cos(math.radians(w)), math.sin(math.radians(w))
        reihen.append([n.p((*(q - normale(q) * kante * (1 - c)), h - kante * (1 - s))) for q, _ in um])
        hoch.append([h - kante * (1 - s)] * m)
    stufen = 9
    for j in range(1, stufen + 1):
        t = j / stufen
        r, hh = [], []
        for q, nr in um:
            z = (h - kante) + (unten(q, nr) - h + kante) * t
            lang = nr in (0, 2)
            w = (abs(q.x) / (l / 2)) if lang else (abs(q.y) / (b / 2))
            zug = (.055 if lang else .022) * (b / TB if lang else 1) * math.sin(math.pi * min(t * .72, 1)) * (1 - w ** 3)
            r.append(n.p((*(q - normale(q) * zug), z)))
            hh.append(z)
        reihen.append(r)
        hoch.append(hh)
    # Saum nach innen umgeschlagen: die Kante wirkt dick
    r = []
    for q, nr in um:
        lang = nr in (0, 2)
        w = (abs(q.x) / (l / 2)) if lang else (abs(q.y) / (b / 2))
        zug = (.055 if lang else .022) * (b / TB if lang else 1) * math.sin(math.pi * .72) * (1 - w ** 3) + .006
        r.append(n.p((*(q - normale(q) * zug), unten(q, nr) + .012)))
    reihen.append(r)
    hoch.append([z + .012 for z in hoch[-1]])

    for j in range(len(reihen) - 1):
        for i in range(m):
            k = (i + 1) % m
            nr = um[i][1]
            uv = []
            for a, zz in ((i, hoch[j][i]), (k, hoch[j][k]), (k, hoch[j + 1][k]), (i, hoch[j + 1][i])):
                q = um[a][0]
                s = {0: q.x / l, 1: q.y / b, 2: -q.x / l, 3: -q.y / b}[nr] + .5
                uv.append(im_feld(art + ("_lang" if nr in (0, 2) else "_kurz"), min(max(s, 0), 1), zz / h))
            n.fl((reihen[j][i], reihen[j + 1][i], reihen[j + 1][k], reihen[j][k]), [uv[0], uv[3], uv[2], uv[1]])
    oben = [im_feld(art + "_oben", n.v[i][0] / l + .5, n.v[i][1] / b + .5) for i in reihen[0]]
    n.fl(reihen[0], oben, 0, None, False)
    # Platte und Gestell darunter
    n.kasten((-l / 2 + .02, -b / 2 + .012, h - .032), (l / 2 - .02, b / 2 - .012, h - .006), feld="holz")
    yb = b / 2 - .045
    for s in (-1, 1):
        x = s * (l / 2 - .20)
        for y in (-yb, yb):
            n.rohr(((s * (l / 2 - .10), y, .0), (x, y, h - .035)), .011, "schwarz")
        n.rohr(((s * (l / 2 - .115), -yb, .10), (s * (l / 2 - .115), yb, .10)), .010, "schwarz")
        n.rohr(((s * (l / 2 - .155), 0, h * .5), (s * (l / 2 - .62), 0, h - .035)), .009, "schwarz")
        n.rohr(((s * (l / 2 - .155), -yb, h * .5), (s * (l / 2 - .155), yb, h * .5)), .009, "schwarz")


def laeufer(n, rnd, l=1.72, b=.42):
    """Packpapier: liegt auf, die Enden rollen sich etwas hoch (und flattern)"""
    dx, dy = rnd.uniform(-.08, .08), rnd.uniform(-.03, .03)
    nx, ny = 28, 4
    s = rnd.uniform(0, 6)
    reihen, w = [], {}
    for j in range(ny + 1):
        r = []
        for i in range(nx + 1):
            x, y = l * (i / nx - .5), b * (j / ny - .5)
            ende = max(abs(x) - (l / 2 - .16), 0) / .16
            z = TH + .0025 + .003 * (math.sin(x * 9 + s) + math.sin(x * 4 + y * 13 + s)) * .5 + .003 + .016 * ende ** 2
            r.append(n.p((x + dx, y + dy + .004 * math.sin(x * 3 + s), z)))
            w[i, j] = (0, ende * .10)
        reihen.append(r)
    n.gitter(reihen, lambda i, j: im_feld("papier", i / nx, j / ny), 2, lambda i, j: w[i, j])


def glas(n, profil, o, k=14):
    n.dreh(profil, o, "eis", k, 1)


FLASCHE = [(.002, .001), (.0290, .0), (.0305, .004), (.0305, .125), (.028, .145), (.019, .170), (.0135, .195), (.0130, .226), (.0148, .228), (.0148, .238), (.0118, .239)]


def flasche(n, o, etikett, voll=None):
    if voll == "braun":
        n.dreh(FLASCHE, o, "braun", 14)
        n.dreh([(.0152, .231), (.0152, .240), (.0, .2405)], o, "weiss", 10)
    else:
        glas(n, FLASCHE, o)
        n.dreh([(.0, .004), (.0275, .004), (.0280, .055), (.0, .055)], o, "wasser", 12)
    n.dreh([(.0309, .035), (.0309, .105)], o, None, 16, 0, etikett)


def mohn(n, spitze, r, richtung, flex, rnd, art="bluete"):
    """Blüte aus fünf gewölbten Blättern"""
    z = Vector(richtung).normalized()
    x = z.cross(Vector((.3, 1, .1))).normalized()
    y = z.cross(x)
    m0 = Vector(spitze)
    dreh = rnd.uniform(0, 6)
    for k in range(5):
        a = dreh + math.tau * k / 5
        e, q = x * math.cos(a) + y * math.sin(a), -x * math.sin(a) + y * math.cos(a)
        reihen = []
        for t, breit, hoch in ((.08, .10, .0), (.45, .62, .20), (.80, .74, .42), (1.0, .46, .52)):
            reihen.append([n.p(m0 + e * r * t * (1 - .06 * abs(s)) + q * r * breit * s + z * r * (hoch + .10 * s * s + rnd.uniform(-.03, .03) + .02 * k)) for s in (-1, 0, 1)])
        uv = (lambda i, j: im_feld("bluete", .5 + (i - 1) * (.05 + .14 * j), .02 + j / 3 * .95)) if art == "bluete" else (lambda i, j, u=pal(art): u)
        n.gitter(reihen, uv, 2, lambda i, j: (0, flex))
    n.rohr((m0 - z * r * .05, m0 + z * r * .28), [r * .20, r * .13], "mitte" if art == "bluete" else "gelb", 7, 2, [(0, flex)] * 2)


def strauss(n, o, rnd, graeser, blueten):
    """Gräser und Mohn in der Flasche, biegen sich im Wind"""
    o = Vector(o) + Vector((0, 0, .02))
    for g in range(graeser + blueten):
        a = rnd.uniform(0, math.tau)
        gras = g < graeser
        hoch = rnd.uniform(.46, .66) if gras else rnd.uniform(.30, .40)
        weit = rnd.uniform(.12, .26) if gras else rnd.uniform(.03, .09)
        e = Vector((math.cos(a), math.sin(a), 0))
        bahn, flex = [], []
        for i in range(9):
            t = i / 8
            bahn.append(o + e * (.008 + weit * max(t - .35, 0) ** 1.9 * 2.3) + Vector((0, 0, hoch * (t - (.17 * max(t - .6, 0) ** 1.6 * 2 if gras else 0)))))
            flex.append((0, max(t - .35, 0) * (.55 if gras else .30)))
        n.rohr(bahn, [.0021 * (1 - .6 * i / 8) for i in range(9)], "gras" if gras else "stiel", 4, 2, flex, False)
        if gras:
            # Rispe: viele kleine Ähren hängen nach außen
            for i in range(120):
                t = rnd.uniform(.56, 1.0)
                k = min(int(t * 8), 7)
                q = bahn[k].lerp(bahn[k + 1], t * 8 - k)
                b = rnd.uniform(0, math.tau)
                w = .034 * math.sin(math.pi * min((t - .56) / .47, 1)) + .006
                ab = Vector((math.cos(b), math.sin(b), rnd.uniform(-.2, 1.1))).normalized() + e * .5
                s = ab.cross(Vector((0, 0, 1))).normalized() * .0028
                f = (0, flex[k][1])
                z = q + ab * w * rnd.uniform(.7, 1.5)
                m = q.lerp(z, .55)
                n.fl([n.p(q), n.p(m + s), n.p(z), n.p(m - s)], [pal("aehre" if i % 3 else "gras")] * 4, 2, [f] * 4, False)
            for i in range(2):                                # langes Blatt
                b = a + rnd.uniform(-1.5, 1.5)
                d = Vector((math.cos(b), math.sin(b), 0))
                s = Vector((-d.y, d.x, 0)) * .004
                r = []
                for j in range(6):
                    t = j / 5
                    q = o + d * (.01 + .20 * t * t) + Vector((0, 0, .20 + .26 * t - .13 * t ** 3))
                    r.append([n.p(q - s * (1 - t * .95)), n.p(q + s * (1 - t * .95))])
                n.gitter(r, lambda i, j: pal("stiel"), 2, lambda i, j: (0, .04 + j * .07))
        else:
            mohn(n, bahn[-1], rnd.uniform(.030, .040), e * .35 + Vector((0, 0, 1)), flex[-1][1], rnd)


def bluemchen(n, p, z, r, farbe, rnd, mat=0, flex=0):
    z = Vector(z).normalized()
    x = z.cross(Vector((.21, .33, 1)) if abs(z.z) < .9 else Vector((1, .2, 0))).normalized()
    y = z.cross(x)
    d = rnd.uniform(0, 6)
    mitte = n.p(Vector(p))
    k = 5
    for i in range(k):
        a = d + math.tau * i / k
        e, q = x * math.cos(a) + y * math.sin(a), -x * math.sin(a) + y * math.cos(a)
        o = lambda t, b, h: n.p(Vector(p) + e * r * t + q * r * b + z * r * h)      # rundes, gewelltes Blütenblatt
        rand = (mitte, o(.45, .36, .22), o(.82, .46, .20), o(1.0, .20, .42), o(1.0, -.20, .30), o(.82, -.46, .46), o(.45, -.36, .22))
        n.fl(rand, [pal(farbe)] * 7, mat, [(0, flex)] * 7, True)


def kranz(n, punkte, rnd, r=.021, mat=0, flex=None):
    """Blumenkette aus bunten Stoffblüten entlang der Punkte (geschlossen)"""
    # gleichmäßig verteilen, sonst reißt die Kette in den Bögen auf
    weg = [0.0]
    for a, b in zip(punkte, punkte[1:] + punkte[:1]):
        weg.append(weg[-1] + (Vector(b) - Vector(a)).length)
    m = max(int(weg[-1] / (r * .85)), 8)
    alt, altf = [Vector(q) for q in punkte] + [Vector(punkte[0])], (flex or [0] * len(punkte)) + [flex[0] if flex else 0]
    punkte, flex = [], []
    for i in range(m):
        s = weg[-1] * i / m
        k = next(j for j in range(len(weg) - 1) if weg[j + 1] > s)
        t = (s - weg[k]) / (weg[k + 1] - weg[k])
        punkte.append(alt[k].lerp(alt[k + 1], t))
        flex.append(altf[k] * (1 - t) + altf[k + 1] * t)
    for i, q in enumerate(punkte):
        d = (Vector(punkte[(i + 1) % m]) - Vector(punkte[i - 1])).normalized()
        f = KETTEN_BLUETEN[(i // 2) % len(KETTEN_BLUETEN)]
        s = d.cross(Vector((0, 0, 1)) if abs(d.z) < .9 else Vector((1, 0, 0))).normalized()
        t = d.cross(s)
        w = i * 2.4
        for k in range(2):
            z = s * math.cos(w + k * math.pi) + t * math.sin(w + k * math.pi) + d * .3
            bluemchen(n, Vector(q) + z * .004, z, r * rnd.uniform(.85, 1.15), f, rnd, mat, flex[i])


def kette_auf_tisch(n, o, rnd, haengt=False):
    """Hingelegte Blumenkette; haengt: ein Bogen fällt über die lange Tischkante"""
    o = Vector(o)
    a0, punkte, flex = rnd.uniform(0, 6), [], []
    for i in range(34):
        a = math.tau * i / 34
        r = .095 * (1 + .30 * math.sin(a * 2 + a0) + .14 * math.sin(a * 3 + a0 * 2))
        q = o + Vector((math.cos(a) * r * 1.25, math.sin(a) * r, .016))
        f = 0
        if haengt and q.y < -TB / 2 + .01:                    # über die Kante: nach unten statt nach außen
            ab = (-TB / 2 + .01 - q.y) * 2.2
            q = Vector((q.x, -TB / 2 - .018, TH - ab + .016))
            f = min(ab * .6, .15)
        punkte.append(q)
        flex.append(f)
    kranz(n, punkte, rnd, .019, 2, flex)


def getraenk(n, o, farbe, rnd, halm=True):
    glas(n, [(.0, .001), (.031, .001), (.033, .004), (.0385, .118)], o)
    n.dreh([(.0, .008), (.0300, .008), (.0345, .078), (.0, .078)], o, farbe, 14)
    for _ in range(3):
        x, y, s = rnd.uniform(-.014, .014), rnd.uniform(-.014, .014), .011
        q = Vector(o) + Vector((x, y, .078))
        n.kasten(q - Vector((s, s, s)), q + Vector((s, s, s * .7)), "eis")
    if halm:
        a = rnd.uniform(0, 6)
        e = Vector((math.cos(a), math.sin(a), 0))
        n.rohr((Vector(o) - e * .015 + Vector((0, 0, .012)), Vector(o) + e * .045 + Vector((0, 0, .175))), .0028, "strohhalm", 6)
        for k in range(4):
            bluemchen(n, Vector(o) - e * .016 + Vector((0, 0, .086 + k * .008)), (rnd.uniform(-1, 1), rnd.uniform(-1, 1), 1), .014, "minze", rnd)


def karte(n, o, w):
    """Klemmbrett mit Gästebuch-Karte und Stift"""
    m = Matrix.Translation(Vector(o)) @ Matrix.Rotation(w, 4, "Z")
    e = [n.p(m @ Vector(q)) for q in ((-.09, -.108, .006), (.09, -.108, .006), (.09, .108, .006), (-.09, .108, .006))]
    n.fl(e, [im_feld("karte", *q) for q in ((0, 0), (1, 0), (1, 1), (0, 1))], 0, None, False)
    u = [n.p(m @ Vector(q)) for q in ((-.09, -.108, 0), (.09, -.108, 0), (.09, .108, 0), (-.09, .108, 0))]
    for i in range(4):
        n.fl((u[i], u[(i + 1) % 4], e[(i + 1) % 4], e[i]), [pal("schwarz")] * 4, 0, None, False)
    n.rohr((m @ Vector((-.03, .098, .010)), m @ Vector((.03, .098, .010))), .006, "schwarz")
    n.rohr((m @ Vector((.03, -.06, .010)), m @ Vector((.06, .05, .010))), .0038, "blau")


def festtisch(art):
    rnd = random.Random({"a": 3, "b": 8, "c": 21}[art])
    n = Netz()
    husse(n, TL, TB, TH, "t", .50)
    laeufer(n, rnd)
    z = TH + .008
    if art == "a":
        for x, y, g, b in ((.62, .03, 3, 0), (.72, -.05, 0, 2), (.78, .06, 1, 1)):
            flasche(n, (x, y, z), "etikett0")
            strauss(n, (x, y, z), rnd, g, b)
        getraenk(n, (-.05, .16, z), "bernstein", rnd)
        karte(n, (.12, -.05, z), .5)
        flasche(n, (-.62, -.17, z), "etikett1", "braun")
        kette_auf_tisch(n, (-.55, -.26, TH), rnd, True)
    elif art == "b":
        for x, y, g, b in ((-.05, .04, 2, 1), (.05, -.05, 0, 2)):
            flasche(n, (x, y, z), "etikett1")
            strauss(n, (x, y, z), rnd, g, b)
        kette_auf_tisch(n, (.55, .05, z), rnd)
        getraenk(n, (-.45, -.14, z), "limo", rnd)
        getraenk(n, (-.70, .17, z), "bernstein", rnd, False)
        flasche(n, (.42, .20, z), "etikett0", "braun")
        flasche(n, (-.52, .19, z), "etikett1", "braun")
    else:
        for x, y, g, b in ((-.70, .02, 3, 1), (-.60, -.06, 1, 1), (.55, .05, 2, 0), (.63, -.04, 0, 2)):
            flasche(n, (x, y, z), "etikett%d" % (x > 0))
            strauss(n, (x, y, z), rnd, g, b)
        karte(n, (.05, .05, z), -.35)
        kette_auf_tisch(n, (-.25, -.10, z), rnd)
        getraenk(n, (.30, -.17, z), "limo", rnd)
    return n.netz("festtisch_" + art)


def festbank():
    n = Netz()
    husse(n, BL, BB, BH, "b", .30)
    return n.netz("festbank")


def blumenkette():
    """Um den Hals: Ursprung = Halsansatz, +y = vorne (Blender −y ist im Spiel vorne, dreht das Spiel)"""
    rnd = random.Random(5)
    n = Netz()
    punkte = []
    for i in range(44):
        a = math.tau * i / 44
        c, s = math.cos(a), math.sin(a)
        vorn = max(s, 0)
        punkte.append(Vector((c * (.085 + .025 * vorn), s * .085 + .02, .01 - .27 * vorn ** 1.5)))
    kranz(n, punkte, rnd, .021)
    return n.netz("blumenkette")


# Lichterketten in der Welt (Blender-Koordinaten): Anfang, Ende, Durchhang. Anker: Traufe des Partyzelts, Dach der Außenbar, Dach des
# Lagercontainers neben dem Shop und der Grillhütte.
def ketten(zelt, bar):
    t = lambda x, z=2.12, y=3.13: zelt @ Vector((x, y, z))
    b = lambda x, y, z=2.40: bar @ Vector((x, y, z))
    lager = lambda x, y, z=7.42: Vector((x, y, z))
    bar_links, bar_knick, bar_rechts = b(-2.70, 1.60), b(0, -.02), b(3.28, -.02)
    out = [(t(4.95), t(1.0), .16), (t(1.0), t(-1.0), .10), (t(-1.0), t(-3.0), .10),      # unter der Bogenkante entlang
           (t(1.0, 2.05), bar_links, .28), (t(4.95, 2.05), bar_knick, .55),              # Zelt -> Bar
           (lager(27.80, -30.6), bar_knick, .55), (lager(28.05, -34.9), bar_links, .30),      # Container -> Bar
           (lager(27.80, -30.6), Vector((17.15, -31.9, 7.10)), .50),                     # Container -> Grillhütte (quer über die Tische)
           (Vector((15.35, -35.6, 7.05)), bar_rechts, .40)]                                # Grillhütte -> Bar
    innen = [(zelt @ Vector((-4.6, y, 2.22)), zelt @ Vector((4.6, y, 2.22)), .22) for y in (-1.5, 1.5)]      # im Zelt an den Pfetten
    return out + innen


def festkette(zelt, bar):
    n = Netz()
    inv = bar.inverted()
    for nr, (a, e, tief) in enumerate(ketten(zelt, bar)):
        l = (e - a).length
        m = max(int(l / .22), 6)
        punkte = [a.lerp(e, i / m) - Vector((0, 0, tief * 4 * (i / m) * (1 - i / m))) for i in range(m + 1)]
        n.rohr([inv @ q for q in punkte], .0042, "schnur", 4, 3, [(nr, i / m) for i in range(m + 1)], False)
        z = int(l / .38)
        for i in range(z):
            t = (i + .5) / z
            q = a.lerp(e, t) - Vector((0, 0, tief * 4 * t * (1 - t)))
            o = inv @ q
            for profil, mat in (([(.011, .0), (.0125, -.030)], 3), ([(.0115, -.030), (.0215, -.052), (.0215, -.068), (.013, -.084), (.0, -.088)], 4)):
                k = 7
                ringe = [[n.p(o + Vector((math.cos(math.tau * s / k) * max(r, 1e-4), math.sin(math.tau * s / k) * max(r, 1e-4), h))) for s in range(k)] for r, h in profil]
                n.gitter(ringe, lambda i, j, u=pal("schnur"): u, mat, lambda i, j, w=(nr, t): w, True)
    return n.netz("festkette")


# ---------------------------------------------------------------- Aufstellung (Blender-Koordinaten, Drehung in Grad)

# Zwei Reihen wie auf dem Foto (Vorgabe des Nutzers): Tische Stirn an Stirn, ab Zelt und Zaun Richtung Grillhütte; zur Bar hin bleibt Platz
# für die stehenden Gäste. Lage im Zelt-Maß (x entlang der Traufe, von außen gesehen nach links; y = Abstand von der Zeltmitte zum Strand).
REIHEN = [(2.35, 5.75, "bcab"), (4.30, 6.35, "acba")]        # x der Reihe, y des ersten Tischs, Tische
IM_ZELT = [("a", 1.60, -.40), ("c", -1.29, .35)]              # quer dazu, zwei Tische im Zelt
SCHRITT = TL + .10
ABSTAND = .56                                                # Mitte Tisch bis Mitte Bank


def aufstellung(zelt):
    """(Modell, x, y, Grad) je Tisch und Bank"""
    rnd = random.Random(4)
    g0 = math.degrees(zelt.to_euler().z)
    tische = [("festtisch_" + t, x + rnd.uniform(-.04, .04), y + i * SCHRITT, 90 + rnd.uniform(-1.2, 1.2)) for x, y, r in REIHEN for i, t in enumerate(r)]
    tische += [("festtisch_" + t, x, y, 0) for t, x, y in IM_ZELT]
    out = []
    for art, x, y, g in tische:
        w = math.radians(g)
        teile = [(art, x, y, g)]
        for s in (-1, 1):
            q, l = s * (ABSTAND + rnd.uniform(-.01, .05)), rnd.uniform(-.06, .06)
            teile.append(("festbank", x - math.sin(w) * q + math.cos(w) * l, y + math.cos(w) * q + math.sin(w) * l, g + rnd.uniform(-1.8, 1.8)))
        for n, a, b, d in teile:
            p = zelt @ Vector((a, b, 0))
            out.append((n, p.x, p.y, g0 + d))
    return out


def lage(x, y, z, g):
    return Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(g), 4, "Z")


# Lage im Master, Stand 29.12.2026 (nur für die Vorschau; in_master liest sie frisch)
ZELT0, BAR0 = lage(33.991, -42.931, 4.63, 69.1), lage(25.25, -39.95, 4.55, -168.3)


def modelle(zelt=ZELT0, bar=BAR0):
    return [festtisch("a"), festtisch("b"), festtisch("c"), festbank(), festkette(zelt, bar), blumenkette()]


def _frei():
    assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
    assert not any(len(w.modal_operators) for w in bpy.context.window_manager.windows)


def _sammlung():
    return bpy.data.collections.get("Neu_feier") or bpy.data.collections.get("Feier")


def stellen():
    """Alle Tische und Bänke nach aufstellung() neu stellen (verwirft von Hand verschobene!)"""
    _frei()
    col = _sammlung()
    netze = {o.data.name.split(".")[0]: o.data for o in col.objects}
    g = bpy.data.objects["Gelaende_Kern"]
    inv = g.matrix_world.inverted()
    boden = lambda x, y: (g.matrix_world @ g.ray_cast(inv @ Vector((x, y, 50)), (0, 0, -1))[1]).z
    for o in list(col.objects):
        if o.name.startswith(("festtisch", "festbank")):
            bpy.data.objects.remove(o)
    for art, x, y, w in aufstellung(bpy.data.objects["partyzelt"].matrix_world):
        o = bpy.data.objects.new(art, netze[art])
        o.location, o.rotation_euler = (x, y, boden(x, y)), (0, 0, math.radians(w))
        col.objects.link(o)
    bpy.context.view_layer.update()


def in_master(ziel):
    """Modelle aus ZIEL.blend einsetzen: beim ersten Mal in Abnahme/Feier aufstellen (wird nicht exportiert), danach nur Netze ersetzen.
    Nach der Abnahme uebernehmen()."""
    _frei()
    with bpy.data.libraries.load(ziel) as (von, nach):
        nach.meshes = [m for m in von.meshes]
    neu = {m.name.split(".")[0]: m for m in nach.meshes}
    col = _sammlung()
    if col:
        for o in col.objects:
            o.data = neu[o.data.name.split(".")[0]]
        return col
    col = bpy.data.collections.new("Feier")
    bpy.data.collections["Abnahme"].children.link(col)
    for art in ("festtisch_a", "festtisch_b", "festtisch_c", "festbank", "festkette"):
        col.objects.link(bpy.data.objects.new(art, neu[art]))
    o = bpy.data.objects["festkette"]
    o.matrix_world = bpy.data.objects["aussenbar"].matrix_world.copy()
    o["boden"] = "False"
    stellen()
    return col


def uebernehmen():
    """Abgenommen: aus Abnahme/Feier wird die Art Strand_Objekte/Neu_feier, die der Export mitnimmt."""
    assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
    assert not any(len(w.modal_operators) for w in bpy.context.window_manager.windows)
    col = bpy.data.collections["Feier"]
    bpy.data.collections["Abnahme"].children.unlink(col)
    bpy.data.collections["Strand_Objekte"].children.link(col)
    col.name = "Neu_feier"


def vorschau(pre):
    sc = bpy.context.scene

    def ob(name, me, m=Matrix()):
        o = bpy.data.objects.new(name, me)
        o.matrix_world = m
        sc.collection.objects.link(o)
        return o
    alle = {m.name: m for m in modelle()}
    for m in alle.values():
        print("FEIER", m.name, sum(len(p.vertices) - 2 for p in m.polygons), "Dreiecke", [x.name for x in m.materials])
    for i, a in enumerate("abc"):
        ob("t", alle["festtisch_" + a], lage(0, i * 2.3, 0, 0))
        for s in (-1, 1):
            ob("b", alle["festbank"], lage(.03 * s, i * 2.3 + s * ABSTAND, 0, s))
    ob("k", alle["blumenkette"], lage(1.7, -.3, 1.0, 180))
    bpy.ops.mesh.primitive_plane_add(size=60)
    s = bpy.data.materials.new("Sand")
    s.use_nodes = True
    p = next(k for k in s.node_tree.nodes if k.type == "BSDF_PRINCIPLED")
    p.inputs["Base Color"].default_value, p.inputs["Roughness"].default_value = (.55, .43, .30, 1), 1
    bpy.context.object.data.materials.append(s)
    sonne = bpy.data.objects.new("Sonne", bpy.data.lights.new("Sonne", "SUN"))
    sonne.data.energy, sonne.data.angle, sonne.rotation_euler = 2.2, .1, (math.radians(-52), 0, math.radians(-60))
    sc.collection.objects.link(sonne)
    sc.world = sc.world or bpy.data.worlds.new("Welt")
    sc.world.use_nodes = True
    hg = next(k for k in sc.world.node_tree.nodes if k.type == "BACKGROUND")
    hg.inputs[0].default_value, hg.inputs[1].default_value = (.60, .68, .80, 1), .6
    kam = bpy.data.objects.new("Kamera", bpy.data.cameras.new("Kamera"))
    kam.data.clip_start = .02
    sc.collection.objects.link(kam)
    sc.camera = kam
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x, sc.render.resolution_y = 1100, 700
    for name, ort, ziel, linse in (("ganz", (2.6, -2.9, 1.9), (0, 1.4, .5), 32), ("deko", (1.35, -.75, 1.25), (.55, 0, .9), 40),
                                   ("deko_b", (-.9, 1.5, 1.25), (-.2, 2.35, .85), 38), ("kranz", (1.7, -1.1, 1.05), (1.7, -.3, .9), 50)):
        kam.location = ort
        kam.rotation_euler = (Vector(ziel) - Vector(ort)).to_track_quat("-Z", "Y").to_euler()
        kam.data.lens = linse
        sc.render.filepath = "%s_%s.png" % (pre, name)
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    was, ziel = sys.argv[sys.argv.index("--") + 1:][:2]
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    if was == "vorschau":
        vorschau(ziel)
    elif was == "kette":                     # hängt an den Gästen, nicht im Master; ohne Bilder, das Spiel nimmt das Material aus feier.glb
        o = bpy.data.objects.new("blumenkette", blumenkette())
        bpy.context.scene.collection.objects.link(o)
        bpy.ops.export_scene.gltf(filepath=ziel, export_format="GLB", export_yup=True, export_image_format="NONE")
    else:
        for m in modelle():
            m.use_fake_user = True
        bpy.ops.wm.save_as_mainfile(filepath=ziel)
        print("MODELLE", ziel)
