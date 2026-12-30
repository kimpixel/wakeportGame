# Erzeugt den Startblock von Terminal 2, je Art glb + json in assets/buildings/strand/:
#   starthaus_t2 (Hütte, Terrasse, Treppe), schwimmsteg (weiße UNIT-Module), holzsteg (Bretter mit Gummimatten + Trittbrett),
#   startsteg (Kunststoff, sandfarben/blau; Größe und Lage = Lake.DOCK_*, Fahrphysik!)
# Aufruf (aus dem Projektordner):
#   blender -b --factory-startup --python tools/strand/build_starthaus_t2.py [-- vorschau-ordner [kameras.json]]
#
# Maße: aus sechs Fotos des Nutzers (IMG_3210 … 3216) zurückgerechnet: Kameras und Hüttenpunkte gemeinsam ausgeglichen, Maßstab aus
# Seilhöhe 10 m, Stegbreite 1,50 m und amtlichem Luftbild (Sat 1). Hauptmaße auf ca. 5 cm, Rückseite und Strandseite auf ca. 20 cm.
# Holz: dieselbe Bretter-Textur wie der Shop (grau verwittert, hell, dunkel gebeizt), nichts Eigenes.
#
# Baukoordinaten: a = entlang der Seekante (0 = Ecke am Badebereich, + = Richtung T1), d = zum Land (0 = Seekante des Decks),
# h = Höhe über dem Wasser. Im Modell zeigt die Seeseite nach −Z, a nach +X; Ursprung = Dachmitte auf Wasserhöhe.
import json
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "buildings", "strand")
A0, D0 = 3.8, 3.5                                   # Modell-Ursprung in Baukoordinaten
PLACE = {"x": 2.10, "z": -3.40, "rot": -4.24}       # Dachmitte aus Sat 1 / Fotos, Drehung wie die Hütte in der Karte

DECK = 1.34
DW = 5.41                                           # Deckbreite an der Seekante
RA0, RA1, RD0, RD1 = 0.67, 6.98, 1.04, 6.02         # Dach
CA0, CA1, CD0, CD1 = 1.36, 6.20, 2.21, 5.30         # Raum (Außenkanten); CD1 aus dem Kameraschwenk (siehe Eingang), Flucht der Mauer am Eingang
SILL = 2.27                                         # Oberkante Brüstung
LINTEL = 3.53                                       # Unterkante der Bretter unterm Dach
MID = 3.87                                          # Mittelpfosten der Seite zu T1, dahinter der Eingang vom Strand
BACK_POST = 4.95

# Spalten der Shop-Textur (16 Bretter nebeneinander, Faser senkrecht, 2 m je Wiederholung)
TONE = {"grau": (0, 1, 2, 3, 4, 5), "hell": (6, 7, 8, 9), "dunkel": (10, 11, 12, 13), "deck": (14, 15), "gemischt": (4, 6, 7, 8, 9, 9, 14)}
FARBE = {"Schwarz": ((.018, .018, .02), .8), "Blech": ((.085, .10, .115), .5), "Stahl": ((.36, .37, .38), .5), "Tuch": ((.36, .37, .37), .9),
         "Rost": ((.095, .055, .038), .9), "Rosa": ((.72, .55, .52), .9), "Gelb": ((.75, .55, .06), .9), "Weiss": ((.75, .76, .75), .8),
         "W_rot": ((.50, .018, .022), .9), "W_blau": ((.035, .06, .17), .9), "W_gruen": ((.09, .22, .07), .9), "W_lila": ((.14, .05, .13), .9),
         "Seil": ((.62, .60, .54), .9), "Gummi": ((.012, .012, .014), .95)}


def roof(d):
    """Oberkante der Dachlatten."""
    return 4.26 - (d - RD0) * 0.52 / 4.98


class Mesh:
    def __init__(self, a0=A0, d0=D0):
        self.a0, self.d0 = a0, d0                       # Ursprung des Modells
        self.v, self.f, self.uv, self.m, self.mats, self.k = [], [], [], [], [], 0

    def mat(self, name):
        if name not in self.mats:
            self.mats.append(name)
        return self.mats.index(name)

    def next(self):
        self.k += 1
        return self.k

    def face(self, pts, out, tone, along=None, k=None):
        """Fläche mit Außenrichtung out. Holz: quer genau ein Brett der Textur, längs along."""
        P = [Vector((p[0] - self.a0, self.d0 - p[1], p[2])) for p in pts]
        flip = lambda q: Vector((q[0], -q[1], q[2]))
        n = (P[1] - P[0]).cross(P[2] - P[0])
        if n.dot(flip(out)) < 0:
            P.reverse()
            n = -n
        i = len(self.v)
        self.v += P
        self.f.append(tuple(range(i, i + len(P))))
        if tone == "folie":
            self.m.append(self.mat("Folie"))
            ax = P[1] - P[0]
            if abs(ax.z) > .5 * ax.length:
                ax = P[2] - P[1]
            ax.normalize()
            self.uv += [(p.dot(ax) / 2.2 + .13 * len(self.f), p.z / 1.4) for p in P]
            return
        if tone in FARBE:
            self.m.append(self.mat(tone))
            self.uv += [(0, 0)] * len(P)
            return
        riffel = tone.startswith("riffel")            # Riffeldielen: eigene Textur mit 8 Brettern, "riffel3" = Brett 3
        self.m.append(self.mat("Riffel" if riffel else "Holz"))
        k = self.next() if k is None else k
        cols = (int(tone[6:]),) if riffel else TONE[tone]
        c = cols[(k * 7 + k // 3) % len(cols)]
        ax = flip(along).normalized() if along else (P[1] - P[0]).normalized()
        q = n.normalized().cross(ax)
        s = [p.dot(q) for p in P]
        lo, span = min(s), max(max(s) - min(s), 1e-6)
        inset = (.02 if riffel else .06) if span > .06 else .3             # schmale Kanten: Mitte des Bretts
        self.uv += [((c + inset + (1 - 2 * inset) * (t - lo) / span) / (8 if riffel else 16), p.dot(ax) / (2.8 if riffel else 2) + (k * .37) % 1) for p, t in zip(P, s)]

    def beam(self, p, q, w, t, tone, side=(0, 0, 1), skip=""):
        """Balken p–q: Dicke t entlang side, Breite w quer dazu. skip: e Enden, o/u = +side/−side, l/r = seitlich."""
        p, q = Vector(p), Vector(q)
        ax = (q - p).normalized()
        s = (Vector(side) - ax * Vector(side).dot(ax)).normalized()
        c = ax.cross(s)
        s2, c2, k = s * t / 2, c * w / 2, self.next()
        for key, n, m in (("o", s2, c2), ("u", -s2, c2), ("l", c2, s2), ("r", -c2, s2)):
            if key not in skip:
                self.face([p + n - m, q + n - m, q + n + m, p + n + m], n, tone, ax, k)
        if "e" not in skip:
            for e, n in ((p, -ax), (q, ax)):
                self.face([e - s2 - c2, e + s2 - c2, e + s2 + c2, e - s2 + c2], n, tone, None, k)

    def box(self, a0, a1, d0, d1, h0, h1, tone, skip="", along=None):
        """Kasten, Faser längs der längsten Kante. skip: a/A, d/D, h/H = Seite an der kleinen/großen Koordinate."""
        lo, hi = (a0, d0, h0), (a1, d1, h1)
        size = [hi[i] - lo[i] for i in range(3)]
        g = size.index(max(size)) if along is None else along
        k = self.next()
        for i, names in enumerate(("aA", "dD", "hH")):
            j, l = [x for x in range(3) if x != i]
            ax = [0, 0, 0]
            ax[g if g != i else (j if size[j] >= size[l] else l)] = 1
            for s, nm in ((0, names[0]), (1, names[1])):
                if nm in skip:
                    continue
                pts = []
                for x, y in ((0, 0), (1, 0), (1, 1), (0, 1)):
                    r = [0, 0, 0]
                    r[i] = hi[i] if s else lo[i]
                    r[j], r[l] = (lo[j], hi[j])[x], (lo[l], hi[l])[y]
                    pts.append(r)
                n = [0, 0, 0]
                n[i] = 1 if s else -1
                self.face(pts, n, tone, ax, k)

    def post(self, a, d, h0, h1, tone="dunkel", w=.10, skip=""):
        self.box(a - w / 2, a + w / 2, d - w / 2, d + w / 2, h0, h1, tone, skip)

    def boards(self, p, q, out, h0, h1, n, tone, t=.03, back="dunkel", gap=.010):
        """Wand aus n waagerechten Brettern von p nach q (a, d), Außenrichtung out; innen eine glatte Fläche."""
        p, q, o = Vector((*p, 0)), Vector((*q, 0)), Vector((*out, 0))
        up = Vector((0, 0, 1))
        hh = (h1 - h0) / n
        for i in range(n):
            c = up * (h0 + hh * (i + .5)) + o * t / 2
            self.beam(p + c, q + c, hh - gap, t, tone, o, "u")
        if back:
            self.face([p + up * h0, q + up * h0, q + up * h1, p + up * h1], -o, back, q - p)
            self.face([p + up * h0 + o * .004, q + up * h0 + o * .004, q + up * h1 + o * .004, p + up * h1 + o * .004], o, "Schwarz")

    def foil(self, *pts, out):
        self.face(pts, out, "folie")

    def build(self, name):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.v, [], self.f)
        for m in self.mats:
            me.materials.append(material(m))
        me.polygons.foreach_set("material_index", self.m)
        me.uv_layers.new(name="UVMap").data.foreach_set("uv", [c for uv in self.uv for c in uv])
        me.update()
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        return o


def picture(name, a):
    h, w = a.shape[:2]
    im = bpy.data.images.new(name, w, h, alpha=bool(a[..., 3].min() < 1))
    im.pixels.foreach_set(a.astype(np.float32)[::-1].ravel())
    im.update()
    im.pack()
    return im


def foil_image():
    """Klare Kunststofffolie: fast durchsichtig, mit weichen senkrechten Falten."""
    n = 128
    x, y = np.meshgrid(np.arange(n) / n * 2 * math.pi, np.arange(n) / n * 2 * math.pi)
    f = np.sin(5 * x + 1.3 * np.sin(y) + .6 * np.sin(3 * y)) * .5 + np.sin(11 * x + 2 * np.sin(2 * y + 1)) * .3 + np.sin(3 * x - 2 * y) * .2
    f = np.clip((f - .35) / .65, 0, 1) ** 2
    a = np.empty((n, n, 4))
    a[..., :3] = (.80, .84, .86)
    a[..., 3] = .17 + .45 * f
    return picture("Starthaus_Folie", a)


def material(name):
    m = bpy.data.materials.get("StartT2_" + name)      # eigener Name: im Blender-Master gibt es viele Materialien
    if m:
        return m
    m = bpy.data.materials.new("StartT2_" + name)
    m.use_nodes = True
    m.use_backface_culling = name not in ("Folie",)
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    if name in ("Holz", "Folie", "Steg", "Startsteg", "Riffel"):
        t = nt.nodes.new("ShaderNodeTexImage")
        if name == "Holz":
            t.image = bpy.data.images.load(os.path.join(ROOT, "assets", "buildings", "strand_gebaeude_shop_dielen.jpg"))
            t.image.name = "shop_dielen"
            t.image.scale(512, 512)                    # Vorgabe: höchstens 512 px
            t.image.pack()
        else:
            t.image = {"Folie": foil_image, "Steg": steg_image, "Startsteg": startsteg_image, "Riffel": riffel_image}[name]()
        nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
        b.inputs["Roughness"].default_value = {"Holz": .9, "Folie": .12, "Steg": .6, "Startsteg": .4, "Riffel": .8}[name]
        if name == "Folie":
            nt.links.new(t.outputs["Alpha"], b.inputs["Alpha"])
            m.surface_render_method = "BLENDED"
    else:
        c, r = FARBE[name]
        b.inputs["Base Color"].default_value = (*c, 1)
        b.inputs["Roughness"].default_value = r
    return m


# ---------------------------------------------------------------- Deck, Verkleidung, Treppe

def deck(m):
    n = 37                                             # Riffeldielen laufen zum See
    for i in range(n):
        a0, a1 = DW * i / n, DW * (i + 1) / n
        inside = a0 > CA0 - .1
        m.box(a0 + .004, a1 - .004, -.03, CD1 if inside else 6.0, DECK - .03, DECK, "deck", "aADh")
    # Podest an der Treppe: Vorderkante schräg (45°), dahinter bis zum Raum und in den Raum hinein
    P1, P3 = (5.33, .76), (6.35, 2.00)
    for i in range(7):
        a0, a1 = DW + i * .134, DW + (i + 1) * .134
        f = lambda a: P1[1] + (a - P1[0]) * (P3[1] - P1[1]) / (P3[0] - P1[0])
        k = m.next()
        m.face([(a0, f(a0), DECK), (a1 - .006, f(a1), DECK), (a1 - .006, CD1, DECK), (a0, CD1, DECK)], (0, 0, 1), "deck", (0, 1, 0), k)
    m.beam((5.38, .80, DECK - .12), (6.36, 1.99, DECK - .12), .22, .04, "grau", (.77, -.64, 0))
    # Steg außen an der Wand bis zur Querwand am Eingang
    for i in range(4):
        a0 = 6.35 + i * .125
        m.box(a0 + .004, a0 + .121, 2.0, 3.55, DECK - .03, DECK, "grau", "hD")
    m.box(6.33, 6.86, 2.0, 2.04, DECK - .22, DECK - .03, "grau", "Dh")
    m.box(6.82, 6.86, 2.04, 3.55, DECK - .22, DECK - .03, "grau", "dDah")
    m.box(6.20, 6.35, CD0, 3.55, DECK - .03, DECK, "deck", "ahdD")
    # dunkler Boden darunter, damit man durch die Fugen nichts sieht
    rand = DW * 9 / n                                  # nur neben dem Raum reicht das Deck bis 6,0; hinter der Rückwand liegt Sand
    m.face([(0, 0, DECK - .035), (DW, 0, DECK - .035), (DW, CD1, DECK - .035), (0, CD1, DECK - .035)], (0, 0, 1), "Schwarz")
    m.face([(0, CD1, DECK - .035), (rand, CD1, DECK - .035), (rand, 6.0, DECK - .035), (0, 6.0, DECK - .035)], (0, 0, 1), "Schwarz")
    m.face([(0, 0, DECK - .24), (DW, 0, DECK - .24), (DW, CD1, DECK - .24), (0, CD1, DECK - .24)], (0, 0, -1), "Schwarz")
    # Seekante: breite Riffelbretter bis kurz über das Wasser
    m.boards((0, 0), (DW, 0), (0, -1), .50, DECK - .035, 5, "grau", .035, "dunkel")
    m.beam((.0, .0, .92), (.0, .035, .92), .84, .02, "grau", (-1, 0, 0), "e")
    # Randbalken an den offenen Seiten
    m.box(-.02, .02, .03, 1.62, DECK - .24, DECK - .03, "grau", "DhA")
    m.box(DW - .02, DW + .02, .03, .80, DECK - .24, DECK - .03, "grau", "Dha")
    # Stahlpfosten unter dem Deck
    for a in (.35, 1.9, 3.6, 5.2):
        for d in (.35, 2.0, 3.6):
            m.box(a - .04, a + .04, d - .04, d + .04, -1.2, DECK - .24, "Blech", "hH")
    for a, d in ((5.85, 1.75), (6.6, 2.3), (6.6, 3.6)):
        m.box(a - .035, a + .035, d - .035, d + .035, -.6, DECK - .22, "Blech", "hH")
    # Autoreifen hinter den Brettern (vom Startsteg aus zu sehen)
    for i in range(7):
        tire(m, .75 + i * .66, .62, .10)


def tire(m, a, d, h):
    r0, r1, w, n = .17, .32, .09, 10
    P = lambda r, i, y: (a + r * math.cos(i * 2 * math.pi / n), d + y, h + r * math.sin(i * 2 * math.pi / n))
    for i in range(n):
        c = (math.cos((i + .5) * 2 * math.pi / n), 0, math.sin((i + .5) * 2 * math.pi / n))
        m.face([P(r1, i, -w), P(r1, i + 1, -w), P(r1, i + 1, w), P(r1, i, w)], c, "Schwarz")
        m.face([P(r0, i, -w), P(r0, i + 1, -w), P(r1, i + 1, -w), P(r1, i, -w)], (0, -1, 0), "Schwarz")
        m.face([P(r0, i, -w), P(r0, i + 1, -w), P(r0, i + 1, w), P(r0, i, w)], (-c[0], 0, -c[2]), "Schwarz")


def stairs(m):
    """Stahltreppe seitlich hinunter auf den Holzsteg (Oberkante 0,42 m wie im Spiel)."""
    d0, d1, foot = -.06, .80, .42
    n, run = 6, .14
    for i in range(1, n):
        h = DECK - (DECK - foot) * i / n
        a = DW + run * (i - .5)
        m.box(a - .02, a + .22, d0 + .02, d1 - .02, h - .035, h, "Schwarz")
        m.box(a + .22, a + .235, d0 + .02, d1 - .02, h - .04, h + .002, "Stahl", "a")
    top, mid, end = (DW + .02, DECK - .10), (DW + .46, .84), (DW + .80, .44)
    for d in (d0, d1):
        for p, q, t in ((top, mid, "Blech"), (mid, end, "Rost")):
            m.beam((p[0], d, p[1]), (q[0], d, q[1]), .24, .012, t, (0, 1, 0))


# ---------------------------------------------------------------- Geländer, Bretterwand

def rails(m):
    # niedriges Geländer an der Seekante
    for a in (5.05, 3.9, 2.77, 1.52, .06):
        m.post(a, .05, DECK if a > .1 else 1.02, 1.77, "grau", .09, "h" if a > .1 else "")
    m.box(-.02, 5.12, -.03, .13, 1.77, 1.81, "grau")
    m.box(.0, 5.10, .10, .13, 1.56, 1.75, "grau", "")
    m.box(.0, 5.10, .045, .055, 1.535, 1.545, "Seil", "aA")
    # hoher Rahmen am Badebereich
    for d in (.16, 1.55):
        m.post(.0, d, 1.02, 2.47, "grau", .085)
    m.box(-.09, .09, -.06, 1.66, 2.47, 2.51, "grau")
    m.box(-.055, -.02, .10, 1.56, 2.27, 2.46, "gemischt")
    m.box(-.09, .09, -.09, -.06, 2.26, 2.47, "grau")
    for h in (1.62, 2.02):
        m.box(-.005, .005, .16, 1.55, h - .005, h + .005, "Seil", "dD")
    kasten(m)
    # schräges Geländer am Podest mit Liegestuhl
    P = [Vector((5.33, .76, 0)), Vector((5.80, 1.36, 0)), Vector((6.35, 2.0, 0))]
    up = Vector((0, 0, 1))
    ax = (P[2] - P[0]).normalized()
    out = Vector((ax.y, -ax.x, 0))
    for p in P:
        m.beam(p + up * 1.06, p + up * 2.40, .09, .09, "grau", out)
    m.beam(P[0] - ax * .10 + up * 2.42, P[2] + ax * .10 + up * 2.42, .16, .04, "grau")
    m.beam(P[0] + up * 2.28, P[2] + up * 2.28, .035, .22, "dunkel")
    for h in (1.62, 1.95):
        m.beam(P[0] + up * h, P[2] + up * h, .01, .01, "Seil", skip="e")
    deck_chair(m, (P[1] + P[2]) / 2 + out * .07, ax, out)


def kasten(m):
    # Bretterwand am Badebereich: Kasten gut 0,50 m breit (Nutzer), Außenseite aus den Fotos, zwölf Bretter, unter dem obersten ein Spalt
    w0, w1, d0, d1 = -.25, .27, 1.64, 6.04
    m.box(w0 - .03, w1 + .02, d0 - .03, d1 + .02, 2.27, 2.31, "dunkel")
    hs = [(.55 + i * .1475, .55 + (i + 1) * .1475 - .01) for i in range(10)] + [(2.09, 2.265)]
    for h0, h1 in hs:
        k = m.next()
        for p, q, o in (((w0, d0), (w0, d1), (-1, 0, 0)), ((w1, d0), (w1, d1), (1, 0, 0)), ((w0, d0), (w1, d0), (0, -1, 0)), ((w0, d1), (w1, d1), (0, 1, 0))):
            if o[0] > 0 and h1 < DECK:
                continue
            m.face([(*p, h0), (*q, h0), (*q, h1), (*p, h1)], o, "grau", (q[0] - p[0], q[1] - p[1], 0), k)
    for w, o in ((w0 + .02, -1), (w1 - .02, 1)):          # dunkel hinter den Fugen, der Spalt oben bleibt offen
        m.face([(w, d0, .55), (w, d1, .55), (w, d1, 2.02), (w, d0, 2.02)], (o, 0, 0), "Schwarz")
    for d, o in ((d0 + .02, -1), (d1 - .02, 1)):
        m.face([(w0, d, .55), (w1, d, .55), (w1, d, 2.02), (w0, d, 2.02)], (0, o, 0), "Schwarz")
    for i in range(6):
        d = d0 + .05 + i * (d1 - d0 - .10) / 5
        m.box(w0 + .02, w1 - .02, d - .03, d + .03, 2.0, 2.27, "dunkel", "hHaA")


def deck_chair(m, p, ax, out):
    up = Vector((0, 0, 1))
    lean = out * .10
    for s in (-1, 1):
        m.beam(p + ax * s * .30 + up * 1.12 + lean, p + ax * s * .30 + up * 2.34, .05, .03, "hell", out)
        m.beam(p + ax * s * .255 + up * 1.14 + lean * 1.4, p + ax * s * .255 + up * 2.30 + out * .03, .03, .03, "hell", out)
    for h, l in ((1.16, 1), (2.28, .05)):
        m.beam(p - ax * .30 + up * h + lean * l, p + ax * .30 + up * h + lean * l, .03, .03, "hell")
    c0, c1 = p + up * 1.22 + lean * .92 + out * .03, p + up * 2.24 + lean * .08 + out * .03
    m.face([c0 - ax * .23, c0 + ax * .23, c1 + ax * .23, c1 - ax * .23], out, "Rosa")
    c = c0.lerp(c1, .70) + out * .006
    u = (c1 - c0).normalized()
    m.face([c - ax * .13, c - u * .13, c + ax * .13, c + u * .13], out, "Gelb")


# ---------------------------------------------------------------- Raum

def walls(m):
    e = .05
    # Pfosten: Seeseite, Badeseite, Landseite, Seite zu T1
    for a in (CA0 + e, 3.03, 4.57, 5.72, CA1 - e):
        m.post(a, CD0 + e, DECK, 3.55, "dunkel", .10, "hH")
    for a in (CA0 + e, 2.60, 3.80, 5.00, CA1 - e):
        m.post(a, CD1 - e, DECK, 3.52, "dunkel", .10, "hH")
    m.post(CA0 + e, 4.29, SILL, 3.55, "dunkel", .09, "hH")
    m.post(CA1 - e, MID, DECK, 3.52, "dunkel", .10, "hH")
    m.post(CA1 - e, BACK_POST, DECK, 3.52, "dunkel", .10, "hH")
    # Seeseite: drei Bretter unterm Dach, Brüstung mit schräger Ablage
    top = roof(CD0) - .30
    m.boards((CA0 - .03, CD0), (CA1 + .02, CD0), (0, -1), LINTEL, top, 3, "hell")
    m.boards((CA0 - .03, CD0), (4.62, CD0), (0, -1), DECK + .02, SILL, 6, "hell")
    ledge = lambda p, q, o: (m.face([(p[0] + o[0] * .05, p[1] + o[1] * .05, SILL), (q[0] + o[0] * .05, q[1] + o[1] * .05, SILL),
                                     (q[0] + o[0] * .19, q[1] + o[1] * .19, 2.03), (p[0] + o[0] * .19, p[1] + o[1] * .19, 2.03)], (*o, .5), "grau", (q[0] - p[0], q[1] - p[1], 0)),
                             m.beam((p[0] + o[0] * .02, p[1] + o[1] * .02, SILL + .012), (q[0] + o[0] * .02, q[1] + o[1] * .02, SILL + .012), .12, .03, "grau"))
    ledge((CA0 - .10, CD0), (4.62, CD0), (0, -1))
    m.foil((CA0 + .1, CD0 + e, SILL), (2.98, CD0 + e, SILL), (2.98, CD0 + e, LINTEL), (CA0 + .1, CD0 + e, LINTEL), out=(0, -1, 0))
    m.foil((3.08, CD0 + e, SILL), (3.55, CD0 + e, SILL), (3.55, CD0 + e, LINTEL), (3.08, CD0 + e, LINTEL), out=(0, -1, 0))
    m.foil((5.77, CD0 + e, SILL), (6.10, CD0 + e, SILL), (6.10, CD0 + e, LINTEL), (5.77, CD0 + e, LINTEL), out=(0, -1, 0))
    m.boards((5.72, CD0), (CA1, CD0), (0, -1), DECK + .02, SILL, 6, "hell")
    # Badeseite: Bretter bis unter das schräge Dach, Brüstung, Folie, Strebe
    k = 0
    for i in range(4):
        h0, h1 = LINTEL + i * .145, LINTEL + (i + 1) * .145 - .01
        ends = [min(CD1, RD0 + (4.26 - .17 - h) * 4.98 / .52) for h in (h0, h1)]
        if ends[0] > CD0 + .1:
            m.face([(CA0 - .03, CD0 - .03, h0), (CA0 - .03, ends[0], h0), (CA0 - .03, max(ends[1], CD0 - .03), h1), (CA0 - .03, CD0 - .03, h1)], (-1, 0, 0), "hell", (0, 1, 0))
    m.face([(CA0 - .02, CD0, LINTEL), (CA0 - .02, CD1, LINTEL), (CA0 - .02, CD1, roof(CD1) - .12), (CA0 - .02, CD0, roof(CD0) - .12)], (1, 0, 0), "dunkel", (0, 1, 0))
    m.boards((CA0, CD0), (CA0, CD1), (-1, 0), DECK + .02, SILL, 6, "hell")
    ledge((CA0, CD0 - .10), (CA0, 4.29), (-1, 0))
    for d0, d1 in ((CD0 + .1, 4.24), (4.34, CD1 - .1)):
        m.foil((CA0 + e, d0, SILL), (CA0 + e, d1, SILL), (CA0 + e, d1, LINTEL), (CA0 + e, d0, LINTEL), out=(-1, 0, 0))
    m.beam((CA0 + .08, 4.38, LINTEL - .05), (CA0 + .08, CD1 - .17, SILL + .05), .08, .04, "hell", (1, 0, 0), "e")
    # Landseite: Brüstung reicht bis in den Sand, oben heller Balken, vier Folienfelder
    m.boards((CA0, CD1), (CA1, CD1), (0, 1), .95, 2.10, 7, "grau")
    m.boards((CA0, CD1), (CA1, CD1), (0, 1), 2.10, SILL, 1, "hell")
    m.box(CA0 - .03, CA1 + .03, CD1 - .04, CD1 + .03, 3.42, roof(CD1) - .16, "hell", "hH")
    xs = (CA0 + e, 2.60, 3.80, 5.00, CA1 - e)
    for a0, a1 in zip(xs, xs[1:]):
        m.foil((a0 + .05, CD1 - e, SILL), (a1 - .05, CD1 - e, SILL), (a1 - .05, CD1 - e, 3.42), (a0 + .05, CD1 - e, 3.42), out=(0, 1, 0))
    # Seite zu T1: vorne Brüstung mit Folie und Westen, dahinter der Eingang vom Strand (offen)
    m.boards((CA1, CD0), (CA1, MID + .05), (1, 0), DECK + .06, SILL, 6, "hell")
    m.box(CA1 - .08, CA1 - .02, CD0, CD1, 3.47, 3.57, "dunkel", "dD")
    m.foil((CA1 + .01, CD0 + .05, SILL), (CA1 + .01, MID, SILL), (CA1 + .01, MID, 3.40), (CA1 + .01, CD0 + .05, 3.86), out=(1, 0, 0))
    m.boards((CA1, BACK_POST), (CA1, CD1), (1, 0), DECK - .1, SILL, 6, "hell")
    m.foil((CA1 - e, BACK_POST + .05, SILL), (CA1 - e, CD1 - .1, SILL), (CA1 - e, CD1 - .1, 3.47), (CA1 - e, BACK_POST + .05, 3.47), out=(1, 0, 0))


def leaf(m, hinge, ax, w, out):
    """Türblatt: Rahmen, unten Bretter, oben Folie mit Strebe."""
    p, ax, out, up = Vector((*hinge, 0)), Vector((*ax, 0)), Vector((*out, 0)), Vector((0, 0, 1))
    h0, h1 = DECK + .05, 3.46
    for s in (.03, w - .03):
        m.beam(p + ax * s + up * h0, p + ax * s + up * h1, .07, .05, "grau", out)
    m.beam(p + ax * .06 + up * (h1 - .04), p + ax * (w - .06) + up * (h1 - .04), .04, .07, "dunkel", skip="e")
    n = 6
    for i in range(n):
        h = h0 + (SILL - h0) * (i + .5) / n
        m.beam(p + ax * .065 + up * h, p + ax * (w - .065) + up * h, (SILL - h0) / n - .012, .028, "dunkel", out, "e")
    m.beam(p + ax * .10 + up * (SILL + .05), p + ax * (w - .09) + up * (h1 - .10), .07, .03, "dunkel", out, "e")
    q0, q1 = p + ax * .06, p + ax * (w - .06)
    m.foil(q0 + up * SILL, q1 + up * SILL, q1 + up * h1, q0 + up * h1, out=out)


BANK = 1.78                                         # Sitzhöhe der Bänke


def bank(m, p, q, out, n):
    """Sitzbank an einer Wand (p–q = Wandlinie, out = vom Holz weg): drei Bretter auf n schrägen Streben."""
    p, q, o, up = Vector((*p, 0)), Vector((*q, 0)), Vector((*out, 0)), Vector((0, 0, 1))
    ax = (q - p).normalized()
    for t in (.14, .29, .44):
        m.beam(p + o * t + up * (BANK - .02), q + o * t + up * (BANK - .02), .14, .04, "grau")
    for i in range(n):
        c = p + ax * .10 + (q - p - ax * .20) * i / (n - 1)
        m.beam(c + o * .46 + up * 1.70, c + up * (DECK + .06), .06, .04, "hell", ax, "e")
        m.beam(c - o * .02 + up * 1.70, c + o * .48 + up * 1.70, .08, .04, "hell", ax)


def weste(m, a, d, h, gurt, grad=50):
    """Rote Schwimmweste (h = Schulter): V-Ausschnitt, innen schwarz, drei farbige Gurte mit Schnallen, zwei senkrechte Bänder."""
    c, s = math.cos(math.radians(grad)), math.sin(math.radians(grad))     # Vorderseite schräg zum Strand und zu T1
    P = lambda x, y, z: (a + x * c + y * s, d - x * s + y * c, h + z)
    def quad(x0, y0, x1, y1, z0, z1, tone, o, u0=None, u1=None):
        m.face([P(x0, y0, z0), P(x1, y1, z0), P(x1 if u1 is None else u1, y1, z1), P(x0 if u0 is None else u0, y0, z1)], (o * s, o * c, 0), tone)
    rows = ((0, .075, .165), (-.13, .055, .150), (-.25, .010, .200), (-.31, .006, .245), (-.60, .006, .245), (-.64, .05, .22))
    Y0, Y1, Y2 = .055, .065, .015                    # Vorderseite: Mitte, Brust, Seite
    for g in (-1, 1):
        for (z0, i0, o0), (z1, i1, o1) in zip(rows, rows[1:]):
            m0, m1 = (i0 + o0) / 2, (i1 + o1) / 2
            quad(g * i0, Y0, g * m0, Y1, z0, z1, "W_rot", 1, g * i1, g * m1)
            quad(g * m0, Y1, g * o0, Y2, z0, z1, "W_rot", 1, g * m1, g * o1)
            quad(0, -.055, g * o0, -.035, z0 - (.03 if z0 == 0 else 0), z1, "W_rot", -1, 0, g * o1)
            m.face([P(g * o0, Y2, z0), P(g * o0, -.035, z0), P(g * o1, -.035, z1), P(g * o1, Y2, z1)], (g * c, -g * s, 0), "W_rot" if z0 < -.3 else "Schwarz")
        quad(0, -.045, g * .16, -.025, -.03, -.27, "Schwarz", 1)
        m.face([P(g * .075, Y0, 0), P(g * .165, Y2, 0), P(g * .165, -.035, 0), P(g * .075, -.05, 0)], (0, 0, 1), "W_rot")
        for z in (-.34, -.44, -.54):
            quad(0, Y0 + .005, g * .126, Y1 + .005, z, z - .038, gurt, 1)
            quad(g * .126, Y1 + .005, g * .248, Y2 + .005, z, z - .038, gurt, 1)
        quad(g * .115, Y1 + .009, g * .140, Y1 + .006, -.28, -.59, "Schwarz", 1)
    for z in (-.335, -.435, -.535):
        quad(-.035, Y0 + .014, .035, Y0 + .014, z, z - .048, "Schwarz", 1)
    m.beam(P(-.15, 0, .01), P(.15, 0, .01), .02, .02, "Schwarz", skip="e")
    m.beam(P(0, 0, .01), P(0, 0, .07), .012, .012, "Schwarz", skip="e")


def inside(m):
    leaf(m, (5.70, CD0 - .04), (-.24, -.97), 1.13, (.97, -.24))      # Tür zur Terrasse, offen
    leaf(m, (CA1 - .10, BACK_POST), (-1, 0), .98, (0, -1))            # Strandtür, nach innen offen (Stellung geschätzt)
    # Sitzbänke außen (zum See bis an den Tisch, dazu an der Wand zum Badebereich) und innen; alle auf Streben, vorne offen
    bank(m, (CA0 + .02, 2.18), (4.62, 2.18), (0, -1), 5)
    bank(m, (1.33, 2.26), (1.33, CD1 - .04), (-1, 0), 5)
    bank(m, (1.46, 2.25), (4.50, 2.25), (0, 1), 4)
    bank(m, (1.40, 2.78), (1.40, CD1 - .57), (1, 0), 3)
    bank(m, (1.46, CD1 - .04), (4.80, CD1 - .04), (0, -1), 5)
    m.box(.86, 1.34, 1.66, 2.21, 1.70, 1.785, "grau")                # kleiner Tisch an der Ecke
    for a in (.92, 1.28):
        m.post(a, 1.74, DECK, 1.70, "grau", .07, "hH")
        m.post(a, 2.14, DECK, 1.70, "grau", .07, "hH")
    # Schwimmwesten auf der Stange hinter der Folie zu T1
    m.beam((CA1 - .30, CD0 + .10, 3.12), (CA1 - .30, MID + .05, 3.12), .025, .025, "Schwarz", skip="e")
    for i, c in enumerate(("W_lila", "W_gruen", "Gelb", "W_blau", "Tuch", "Gelb", "Schwarz", "W_blau", "W_gruen")):
        weste(m, CA1 - .33, CD0 + .24 + i * .165, 3.05, c)
    # Schaltkasten
    m.box(5.05, 5.45, CD1 - .24, CD1 - .12, 2.62, 3.12, "Schwarz", "D")
    m.box(4.47, 4.67, 2.00, 2.18, 3.22, 3.50, "Schwarz")             # Lautsprecher
    # Schild „T2“ an der Strandseite, auf beiden Seiten beschriftet (Nutzer)
    a0, d = 6.27, BACK_POST - .06
    m.box(a0, a0 + .46, d, d + .03, 2.32, 3.36, "Schwarz")
    for o in (-1, 1):                                  # -1 = zum See: beim Blick zum Land zeigt +a nach links; 1 = zum Strand: +a nach rechts
        y = d - .004 if o < 0 else d + .034

        def L(x0, x1, h0, h1):
            x0, x1 = (a0 + .46 - x1, a0 + .46 - x0) if o < 0 else (a0 + x0, a0 + x1)
            m.face([(x0, y, h0), (x1, y, h0), (x1, y, h1), (x0, y, h1)], (0, o, 0), "Weiss")
        L(.05, .25, 3.23, 3.28), L(.125, .175, 3.02, 3.23)
        for b in ((.29, .41, 3.11, 3.145), (.375, .41, 3.045, 3.11), (.29, .41, 3.01, 3.045), (.29, .325, 2.945, 3.01), (.29, .41, 2.91, 2.945)):
            L(*b)
        L(.09, .25, 2.68, 2.84), L(.09, .25, 2.42, 2.58)


# ---------------------------------------------------------------- Dach

def roofing(m):
    n = 34                                             # Latten laufen quer zum Gefälle (parallel zum See)
    for i in range(n):
        d0, d1 = RD0 + (RD1 - RD0) * i / n, RD0 + (RD1 - RD0) * (i + 1) / n - .018
        k = m.next()
        z = .012 if i % 3 == 0 else 0
        m.face([(RA0, d0, roof(d0) + z), (RA1, d0, roof(d0) + z), (RA1, d1, roof(d1) + z), (RA0, d1, roof(d1) + z)], (0, 0, 1), "dunkel", (1, 0, 0), k)
    P = lambda a, d, z: (a, d, roof(d) + z)
    m.face([P(RA0, RD0, -.02), P(RA1, RD0, -.02), P(RA1, RD1, -.02), P(RA0, RD1, -.02)], (0, 0, 1), "Schwarz")
    for i in range(5):                                 # Holzuntersicht (Platten)
        a0, a1 = RA0 + (RA1 - RA0) * i / 5, RA0 + (RA1 - RA0) * (i + 1) / 5
        m.face([P(a0, RD0, -.06), P(a1, RD0, -.06), P(a1, RD1, -.06), P(a0, RD1, -.06)], (0, 0, -1), "deck", (0, 1, 0))
    for d in (RD0, RD1):                               # Blechkante
        m.beam(P(RA0 - .01, d, -.05), P(RA1 + .01, d, -.05), .02, .13, "Blech")
    for a in (RA0, RA1):
        m.beam(P(a, RD0, -.05), P(a, RD1, -.05), .02, .13, "Blech", skip="e")
    for i in range(11):                                # Sparren
        a = RA0 + .14 + i * (RA1 - RA0 - .28) / 10
        m.beam(P(a, RD0 + .12, -.115), P(a, RD1 - .10, -.115), .06, .11, "hell", skip="o")
    z = roof(CD0) - .24
    m.box(RA0 + .06, RA1 - .06, CD0 - .05, CD0 + .05, z - .07, z + .07, "hell")
    z = roof(CD1) - .24
    m.box(RA0 + .10, RA1 - .10, CD1 - .10, CD1, z - .07, z + .07, "dunkel")
    # Markise (eingerollt, Volant hängt herunter), Heizstrahler, Stange
    m.box(.98, 6.12, 1.22, 1.36, 3.97, 4.07, "Tuch")
    m.face([(1.00, 1.20, 3.80), (6.10, 1.20, 3.80), (6.10, 1.22, 4.05), (1.00, 1.22, 4.05)], (0, -1, 0), "Tuch")
    m.face([(1.00, 1.205, 3.80), (6.10, 1.205, 3.80), (6.10, 1.225, 4.05), (1.00, 1.225, 4.05)], (0, 1, 0), "Tuch")
    for a in (.96, 6.12):
        m.box(a, a + .03, 1.18, 1.40, 3.92, 4.10, "Stahl")
    m.box(2.65, 3.60, 1.38, 1.46, 3.47, 3.53, "Schwarz")
    for a in (2.80, 3.35):
        m.box(a - .02, a + .02, 1.40, 1.44, 3.53, roof(1.42) - .10, "hell", "hH")
    m.box(3.00, 3.035, CD0 - .06, CD0 - .025, SILL, 3.78, "Weiss", "h")


# Eingang vom Strand: liegt vertieft im Sand, zwei Stufen hinunter (d = Laufrichtung). Aus sechs Fotos des Nutzers (Dezember 2026);
# Kamera eines Fotos über Mast, Pfosten und Dach zurückgerechnet, Maße auf ca. 10 cm.
# Verlauf der Mauern aus einem Kameraschwenk (Google Maps, Oktober 2023), Kamera über Mast, Ankerblock und Dach zurückgerechnet
# (ca. 0,3 m): die Mauer führt die Rückwand der Hütte ohne Versatz weiter (Außenseite = CD1, Nutzer), knickt zum Sand ab und ist wie die
# Mauer gegenüber viel länger als auf den Fotos zu ahnen. Im Video knapp 3 m, hier 2,4 m.
EIN_A0, EIN_A1 = 7.10, 8.28                         # Treppe zwischen den Wangen
EIN_D0, EIN_D1 = 3.90, 5.00                         # Boden vor der Tür
WANGE = .34                                         # Breite der Abdeckung (zwei Dielen und Fuge)
WANGE_H = 1.97                                      # Oberkante
STUFEN = ((6.16, 6.57, DECK + .20), (6.55, 7.70, DECK + .40))      # d0, d1, Oberkante; die oberste schließt mit beiden Mauern ab (Nutzer)
LINKS_D1 = RECHTS_D1 = STUFEN[-1][1]                 # Ende der Mauern im Sand


def wange(m, a0, a1, d0, d1, laengs, n, sicht, stein=""):
    """Stützwand mit Dielen obendrauf (n Stück, längs = "a" oder "d"). sicht: Seiten mit Brettern bis unten (a/A/d/D),
    stein: Seiten, an denen unter dem obersten Brett die grauen Betonsteine zu sehen sind."""
    t, u, o = .035, .025, WANGE_H - .035             # Dielendicke, Überstand, Unterkante der Abdeckung
    lo, hi = (a0, d0), (a1, d1)
    q = 1 if laengs == "a" else 0                    # quer zur Diele
    b = (hi[q] - lo[q]) / n
    for i in range(n):
        x0, x1 = lo[q] + b * i + .003, lo[q] + b * (i + 1) - .003
        if laengs == "a":
            m.box(a0, a1, x0, x1, o, WANGE_H, "deck" if i % 2 else "grau", along=0)
        else:                                        # lange Mauern: Dielen gestoßen, Stöße versetzt
            stoss = [d0, d1] if d1 - d0 < 3 else [d0, d0 + (d1 - d0) * (.42 if i % 2 else .58), d1]
            for s0, s1 in zip(stoss, stoss[1:]):
                m.box(x0, x1, s0 + (.002 if s0 > d0 else 0), s1 - (.002 if s1 < d1 else 0), o, WANGE_H, "deck" if i % 2 else "grau", along=1)
    A0, A1, D0, D1 = a0 + u, a1 - u, d0 + u, d1 - u
    seiten = {"a": ((A0, D0), (A0, D1), (-1, 0)), "A": ((A1, D0), (A1, D1), (1, 0)), "d": ((A0, D0), (A1, D0), (0, -1)), "D": ((A0, D1), (A1, D1), (0, 1))}
    for s in sicht:
        p, r, out = seiten[s]
        m.boards(p, r, out, 1.06, o, 6, "grau", .022, "")
        m.face([(*p, 1.06), (*r, 1.06), (*r, o), (*p, o)], (*out, 0), "Schwarz")
    for s in stein:
        p, r, out = seiten[s]
        m.boards(p, r, out, o - .146, o, 1, "grau", .022, "")
        m.face([(*p, .9), (*r, .9), (*r, o), (*p, o)], (*out, 0), "Schwarz")
        P, R, O = Vector((*p, 0)), Vector((*r, 0)), Vector((*out, 0))
        lang = (R - P).length
        ax = (R - P) / lang
        for z in range(4):                           # Steine 40 × 19 cm im Verband, ein paar mit Resten weißer Farbe
            h1 = o - .15 - z * .20
            x = -.20 * (z % 2)
            while x < lang:
                x0, x1 = max(x, 0) + .006, min(x + .40, lang) - .006
                if x1 - x0 > .03:
                    e = [P + ax * v + O * .008 + Vector((0, 0, h)) for v, h in ((x0, h1 - .19), (x1, h1 - .19), (x1, h1), (x0, h1))]
                    m.face(e, O, "Blech")
                    if z == 0 and .7 < x < 1.0:
                        c = (e[0] + e[2]) / 2 + O * .002
                        m.face([c + ax * v + Vector((0, 0, h)) for v, h in ((-.12, -.05), (.05, -.08), (.13, -.02), (.12, .07), (-.02, .05), (-.13, .08))], O, "Tuch")
                x += .40


def eingang(m):
    # Boden vor der Tür: Dielen zum See wie das Deck
    a0, n = 6.35, 15
    b = (EIN_A1 + .02 - a0) / n
    for i in range(n):                               # hinter der Verbindung zur Hütte (links von der Treppe) liegt Sand
        ende = STUFEN[0][0] + .02 if a0 + b * (i + 1) > EIN_A0 else EIN_D1 + .03
        m.box(a0 + b * i + .004, a0 + b * (i + 1) - .004, EIN_D0 - .03, ende, DECK - .03, DECK, "deck", "aAdDh")
    m.box(6.20, 6.35, EIN_D0 - .03, 5.03, DECK - .03, DECK, "deck", "ahdD")
    for x, d0, d1 in ((6.2, EIN_D0 - .03, EIN_D1 + .03), (EIN_A0 - .02, EIN_D1 + .03, STUFEN[0][0] + .02)):
        m.face([(x, d0, DECK - .035), (EIN_A1 + .02, d0, DECK - .035), (EIN_A1 + .02, d1, DECK - .035), (x, d1, DECK - .035)], (0, 0, 1), "Schwarz")
    # zwei Stufen, Dielen quer
    unten = DECK - .03
    for d0, d1, h in STUFEN:
        k = round((d1 - d0) / .14)
        w = (d1 - d0) / k
        for i in range(k):
            m.box(EIN_A0 - .02, EIN_A1 + .02, d0 + w * i + (.003 if i else -.02), d0 + w * (i + 1) - .003, h - .03, h, "deck" if i % 2 else "grau", "aAh" + ("D" if i < k - 1 else ""), along=0)
        m.face([(EIN_A0 - .02, d0, h - .034), (EIN_A1 + .02, d0, h - .034), (EIN_A1 + .02, d1, h - .034), (EIN_A0 - .02, d1, h - .034)], (0, 0, 1), "Schwarz")
        m.face([(EIN_A0 - .02, d0, unten), (EIN_A1 + .02, d0, unten), (EIN_A1 + .02, d0, h - .03), (EIN_A0 - .02, d0, h - .03)], (0, -1, 0), "grau", (1, 0, 0))
        unten = h - .03
    d1, h = STUFEN[-1][1], STUFEN[-1][2]             # vorne im Sand
    m.box(EIN_A0, EIN_A1, d1 - .03, d1 - .003, h - .20, h - .03, "grau", "aAdhH")
    # rechte Wange (Sandseite, mit Steinen), linke Wange, Verbindungen zur Hütte
    wange(m, EIN_A1, EIN_A1 + WANGE, 2.95, RECHTS_D1, "d", 2, "aD", "Ad")
    wange(m, EIN_A0 - WANGE, EIN_A0, EIN_D1, LINKS_D1, "d", 2, "aADd")
    wange(m, 6.24, EIN_A1, EIN_D0 - .40, EIN_D0, "a", 3, "dD")
    wange(m, CA1 - .03, EIN_A0 - WANGE, EIN_D1, CD1 + .03, "a", 2, "dD")    # bündig mit der Rückwand
    # Eckpfosten am seeseitigen Ende der rechten Wange
    m.box(EIN_A1 + WANGE - .10, EIN_A1 + WANGE + .005, 2.945, 3.055, .95, WANGE_H - .036, "hell", "hH")


# ---------------------------------------------------------------- Weiße Schwimmstege (UNIT Floating Walkway LA001, 600 × 150 × 15 cm)

def steg_image():
    """Weißer, rauer Kunststoff; an den Längskanten (oben/unten im Bild) gelblich verwittert."""
    rng = np.random.default_rng(37)
    h, w = 128, 256
    a = np.ones((h, w, 4))
    fine = rng.normal(0, .012, (h, w))
    x, y = np.meshgrid(np.arange(w) / w * 2 * math.pi, np.arange(h) / h)
    soft = sum(np.sin(k * x + rng.uniform(0, 6) + 3 * np.sin(y * 5 + k)) for k in (1, 2, 5, 9)) * .008
    edge = np.clip(1 - np.minimum(y, 1 - y) / (.055 + .02 * np.sin(7 * x) * np.sin(3 * x + 1)), 0, 1)[..., None]
    a[..., :3] = np.array((.86, .875, .88)) * (1 + fine + soft)[..., None] * (1 - edge) + np.array((.50, .45, .33)) * edge
    return picture("Steg_weiss", np.clip(a, 0, 1))


def steg():
    """Ein Modul: Länge entlang X, quer gewölbt (Mitte 15 cm über der Wasserlinie), Ursprung Mitte auf Wasserhöhe."""
    L, W, H, n = 5.985, 1.50, .15, 8
    v, f, uv, mi = [], [], [], []
    prof = [(-W / 2 + W * i / n, H * (1 - (2 * i / n - 1) ** 2) + .012) for i in range(n + 1)]
    for x in (-L / 2, L / 2):
        v += [(x, y, z) for y, z in prof] + [(x, W / 2, -.10), (x, -W / 2, -.10)]
    k = n + 3
    for i in range(n):
        f.append((i, k + i, k + i + 1, i + 1))
        uv += [(0, i / n), (1, i / n), (1, (i + 1) / n), (0, (i + 1) / n)]
        mi.append(0)
    for a, b in ((n, n + 1), (n + 2, 0)):
        f.append((a, k + a, k + b, b))
        uv += [(0, .01), (1, .01), (1, .02), (0, .02)]
        mi.append(0)
    f += [tuple(range(k)), tuple(range(2 * k - 1, k - 1, -1))]
    uv += [(.5, .03)] * (2 * k)
    mi += [0, 0]
    for sx in (-1, 1):                                  # zwei Schlitze je Ende
        for y in (-.36, .36):
            z = H * (1 - (2 * y / W) ** 2) + .018
            i = len(v)
            x = sx * (L / 2 - .28)
            v += [(x - .07, y - .012, z), (x + .07, y - .012, z), (x + .07, y + .012, z), (x - .07, y + .012, z)]
            f.append((i, i + 1, i + 2, i + 3))
            uv += [(0, 0)] * 4
            mi.append(1)
    me = bpy.data.meshes.new("steg_modul")
    me.from_pydata(v, [], f)
    me.materials.append(material("Steg"))
    me.materials.append(material("Schwarz"))
    me.polygons.foreach_set("material_index", mi)
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", [c for p in uv for c in p])
    me.polygons.foreach_set("use_smooth", [i < n for i in range(len(f))])
    me.update()
    o = bpy.data.objects.new("steg_modul", me)
    bpy.context.scene.collection.objects.link(o)
    return o


def steg_items():
    """Achsen (x, z): Lage aus dem amtlichen Luftbild (Sat 1); Anfang am Startsteg aus Foto 3211 (0,2 m Luft, ragt nicht hinein),
    dafür liegt die Reihe nach T1 gut 1° flacher und endet frei neben dem T1-Steg."""
    rows = (("T2 nach T1", (4.95, -9.15), (34.19, -16.10), 5), ("links neben T2", (-6.38, -10.465), (-.50, -9.235), 1),
            ("Ufer am Badebereich", (-17.96, 7.38), (-6.23, 9.73), 2))
    items = []
    for name, a, b, n in rows:
        L = math.hypot(b[0] - a[0], b[1] - a[1])
        ux, uz = (b[0] - a[0]) / L, (b[1] - a[1]) / L
        for i in range(n):
            t = (i - (n - 1) / 2) * 6
            items.append({"model": "steg_modul", "x": round((a[0] + b[0]) / 2 + ux * t, 3), "z": round((a[1] + b[1]) / 2 + uz * t, 3),
                          "rot": round(math.degrees(math.atan2(-uz, ux)), 1), "scale": 1.0, "y": 0.0,
                          "note": f"{name}, Modul {i + 1}/{n}; Lage aus Luftbild (Sat 1) und Fotos, auf ca. 0,3 m"})
    return items


# ---------------------------------------------------------------- Holzsteg mit Gummimatten, Trittbrett zum Startsteg

STEG_H = .42                                        # Oberkante, passt in drei Fotos und zur Treppe
SL, SW = 3.45, 2.80                                 # Länge am Wasser entlang, Tiefe zum Ufer


def welt(a, d, turn):
    """Baukoordinaten der Hütte -> Zeile für die JSON-Datei; turn = Drehung gegen die Hütte (Grad, + = zum Ufer)."""
    w = math.radians(PLACE["rot"])
    x, y = a - A0, D0 - d
    return {"x": round(PLACE["x"] + x * math.cos(w) - y * math.sin(w), 3), "z": round(PLACE["z"] - x * math.sin(w) - y * math.cos(w), 3),
            "rot": round(PLACE["rot"] - turn, 1), "scale": 1.0, "y": 0.0}


def riffel_image():
    """Acht nasse, dunkelbraune Riffeldielen mit hell abgetretenen Stellen (von links nach rechts immer stärker verwittert)."""
    rng = np.random.default_rng(11)
    h, w, b = 256, 512, 64
    a = np.ones((h, w, 4))
    y = np.arange(h)[:, None] / h * 2 * math.pi
    for i in range(8):
        x = (np.arange(b) + .5) / b
        rille = .5 + .5 * np.cos(x * 9 * 2 * math.pi)                      # neun Rillen je Brett
        f = [rng.uniform(0, 6.3) for _ in range(8)]
        fleck = np.sin(y + f[0]) * .6 + np.sin(2 * y + f[1] + 2 * x) * .5 + np.sin(5 * y + f[2] + 3 * np.sin(6 * x + f[3])) * .4 + np.sin(11 * y + f[4] + 9 * x) * .25
        faser = rng.normal(0, 1, (1, b)) * .035 + np.sin(23 * y + f[5] + 14 * x) * .02 + rng.normal(0, .02, (h, b))
        hell = np.clip((fleck - 1.05 + i * .17) * 1.6, 0, 1) * (.35 + .65 * (1 - rille))
        braun = np.array((.34, .225, .165)) * (1 + .22 * math.sin(i * 2.2))
        c = braun * (1 + faser * 2.2)[..., None]
        c = c * (1 - hell[..., None]) + np.array((.66, .62, .57)) * (1 + faser)[..., None] * hell[..., None]
        c *= (1 - .42 * rille)[..., None]
        c[:, (x < .03) | (x > .97)] *= .45
        a[:, i * b:(i + 1) * b, :3] = c
    return picture("Riffeldielen", np.clip(a, 0, 1))


def holzsteg():
    """Ursprung Mitte. a = 0 an der Seite zum Startsteg, + Richtung T1; d = 0 Wasserkante, + zum Ufer."""
    m = Mesh(SL / 2, SW / 2)
    n, fuge = 24, 8                                  # zwei Platten nebeneinander, Stoß nach acht Brettern
    for i in range(n):
        a0, a1 = SL * i / n, SL * (i + 1) / n
        v = -.05 if i < fuge else 0                  # die vordere Platte steht etwas weiter vor
        brett = (i * 3) % 5 if i < 17 else 5 + i % 3   # Richtung T1 heller, wie im Foto
        m.box(a0 + (.012 if i == fuge else .004), a1 - .004, v, SW + .03 * math.sin(i * 2.4), STEG_H - .03, STEG_H, f"riffel{brett}", "aAh")
    m.face([(0, 0, STEG_H - .034), (SL, 0, STEG_H - .034), (SL, SW, STEG_H - .034), (0, SW, STEG_H - .034)], (0, 0, 1), "Gummi")
    # Blenden am Wasser: vorne ein dicker Balken, dahinter zwei Riffelbretter
    b = SL * fuge / n
    m.box(-.02, b, -.09, -.05, STEG_H - .16, STEG_H - .032, "grau", "D")
    m.box(-.02, b, -.05, -.02, STEG_H - .30, STEG_H - .16, "Gummi", "Dha")
    for k in range(2):
        m.box(b + .01, SL + .02, -.04, 0, STEG_H - .17 - k * .15, STEG_H - .03 - k * .15, "riffel6" if k else "riffel7", "D")
    for a, o in ((0, -1), (SL, 1)):
        m.box(min(a, a + o * .035), max(a, a + o * .035), 0, SW, STEG_H - .20, STEG_H - .03, "grau", "A" if o < 0 else "a")
    for a in (.25, 1.75, SL - .25):                  # Pfosten im Wasser
        for d in (.25, SW - .4):
            m.box(a - .05, a + .05, d - .05, d + .05, -1.0, STEG_H - .05, "Blech", "hH")
    m.box(1.0, 2.78, SW - .12, SW, STEG_H, STEG_H + .10, "grau", "h")        # Balken am Schilf
    matte(m, (2.40, SW - .72), 1.72, .85, 3, lambda s, t: STEG_H)
    matte(m, (.47, 1.52), .68, .85, -4, lambda s, t: STEG_H)
    return m.build("holzsteg")


def matte(m, c, l, w, turn, h):
    """Schwarze Gummimatte, 1,2 cm dick, Ecken leicht unregelmäßig."""
    x, y = Vector((math.cos(math.radians(turn)), math.sin(math.radians(turn)))), Vector((-math.sin(math.radians(turn)), math.cos(math.radians(turn))))
    e = [(-.5, -.5, .02), (.5, -.5, -.015), (.5, .5, .01), (-.5, .5, -.02)]
    P = [(Vector(c) + x * (s * l + j) + y * (t * w + j * .7), s * l, t * w) for s, t, j in e]
    o = [(p.x, p.y, h(s, t) + .012) for p, s, t in P]
    m.face(o, (0, 0, 1), "Gummi")
    for i in range(4):
        p, q = o[i], o[(i + 1) % 4]
        m.face([p, q, (q[0], q[1], q[2] - .014), (p[0], p[1], p[2] - .014)], (q[1] - p[1], p[0] - q[0], 0), "Gummi")


TL, TW = 1.87, 1.05                                 # Trittbrett


def trittbrett():
    """Liegt schräg: ein Ende auf dem Startsteg, dann über die Kante des Holzstegs. Ursprung Mitte, a + = Richtung T1."""
    m = Mesh(0, 0)
    z = lambda s: STEG_H + .002 + (s - .30) * (STEG_H - DOCK[4]) / 1.235            # Unterkante
    n = 7
    for i in range(n):
        d = -TW / 2 + TW * (i + .5) / n
        x0, x1 = -TL / 2 + .02 * math.sin(i * 1.9), TL / 2 + .02 * math.cos(i * 2.3)
        m.beam((x0, d, z(x0) + .018), (x1, d, z(x1) + .018), TW / n - .006, .034, f"riffel{(1, 6, 3, 0, 5, 2, 7)[i]}")
    matte(m, (.02, .02), 1.66, .84, 0, lambda s, t: z(s + .02) + .036)
    return m.build("trittbrett")


# ---------------------------------------------------------------- Startsteg aus Kunststoff

DOCK = (-.2, 4.6, -11.0, -7.6, .37)                # x0, x1, z0, z1, Oberkante = Lake.DOCK_MIN/MAX/Y: NICHT ändern (Fahrphysik)


def startsteg_image():
    """Unteres Viertel: blaue Seite mit braunem Algenrand am Wasser; darüber die sandfarbene Fläche mit nassen Flecken."""
    rng = np.random.default_rng(5)
    n = 256
    x, y = np.meshgrid(np.arange(n) / n * 2 * math.pi, np.arange(n) / n)
    wolke = sum(np.sin(k * x + rng.uniform(0, 6) + 2.5 * np.sin(l * y * 6.3 + k)) * np.cos(l * 6.3 * y + rng.uniform(0, 6)) / k ** .5
                for k, l in ((1, 1), (2, 3), (3, 2), (5, 5), (8, 7), (13, 11)))
    a = np.ones((n, n, 4))
    korn = 1 + rng.normal(0, .015, (n, n))
    nass = np.clip(wolke * .5 + .1, 0, 1)[..., None]
    a[..., :3] = (np.array((.80, .67, .42)) * (1 - nass * .16) + np.array((-.01, -.01, -.03)) * nass) * korn[..., None]
    u = y[: n // 4] * 4                              # 0 = Unterkante, 1 = Oberkante der Seite
    blau = np.array((.10, .50, .72)) * (.93 + .07 * u[..., None]) * korn[: n // 4][..., None]
    zack = .43 + .10 * np.sin(5 * x[: n // 4] + 1) * np.sin(2 * x[: n // 4]) + .05 * np.sin(17 * x[: n // 4])
    alge = np.clip((zack - u) / .12, 0, 1)[..., None] * (.55 + .35 * np.clip(wolke[: n // 4] + .4, 0, 1))[..., None]
    a[: n // 4, :, :3] = blau * (1 - alge) + np.array((.25, .22, .13)) * alge
    a[: n // 4, :, :3][u > .95] = (.86, .84, .74)      # helle Kante oben
    return picture("Startsteg_Kunststoff", np.clip(a, 0, 1)[::-1])


def startsteg():
    x0, x1, z0, z1, H = DOCK
    L, W, B = x1 - x0, z1 - z0, .22
    v, f, uv, mi = [], [], [], []

    def quad(p, t, m=0):
        i = len(v)
        v.extend(p)
        f.append(tuple(range(i, i + len(p))))
        uv.extend(t)
        mi.append(m)

    e = [(-L / 2, -W / 2), (L / 2, -W / 2), (L / 2, W / 2), (-L / 2, W / 2)]
    quad([(*p, H) for p in e], [(.002, .26), (.998, .26), (.998, .998), (.002, .998)])
    for i in range(4):
        p, q = e[i], e[(i + 1) % 4]
        quad([(*p, -B), (*q, -B), (*q, H), (*p, H)], [(.0, .004), (1, .004), (1, .246), (0, .246)])
    for y, xs in ((W / 2 - .16, 5), (-W / 2 + .16, 5), (0, 2)):              # schwarze Löcher (Verschraubung) am Rand
        for i in range(xs):
            c = -L / 2 + .16 + (L - .32) * i / (xs - 1)
            quad([(c + .04 * math.cos(k * math.pi / 4), y + .04 * math.sin(k * math.pi / 4), H + .003) for k in range(8)], [(0, 0)] * 8, 1)
    me = bpy.data.meshes.new("startsteg")
    me.from_pydata(v, [], f)
    me.materials.append(material("Startsteg"))
    me.materials.append(material("Schwarz"))
    me.polygons.foreach_set("material_index", mi)
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", [c for p in uv for c in p])
    me.update()
    o = bpy.data.objects.new("startsteg", me)
    bpy.context.scene.collection.objects.link(o)
    return o


# ---------------------------------------------------------------- Ausgabe

def export(obs, name, items):
    for x in bpy.context.selected_objects:
        x.select_set(False)
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    path = os.path.join(OUT, name)
    bpy.ops.export_scene.gltf(filepath=path + ".glb", export_format="GLB", use_selection=True, export_apply=True, export_image_format="AUTO")
    with open(path + ".json", "w", encoding="utf-8", newline="\n") as f:
        f.write('{"items": [\n' + ",\n".join("  " + json.dumps(i, ensure_ascii=False) for i in items) + "\n]}\n")
    for o in obs:
        tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
        print(f"STRAND {o.name}: {tris} Dreiecke, {len(o.data.materials)} Materialien, Maße", tuple(round(x, 2) for x in o.dimensions))
    print(f"STRAND {name}: {len(items)} Stück,", os.path.getsize(path + ".glb") // 1024, "KB")


def preview(folder, cams):
    """Kontrollbilder mit den zurückgerechneten Fotokameras (Weltkoordinaten x, −z, h)."""
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.eevee.taa_render_samples = 8
    w = bpy.data.worlds.new("W")
    w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value, bg.inputs[1].default_value = (.72, .80, .92, 1), 1.0
    sc.world = w
    sun = bpy.data.objects.new("S", bpy.data.lights.new("S", "SUN"))
    sun.data.energy = 2.5
    sun.rotation_euler = (.75, .25, -.6)
    sc.collection.objects.link(sun)
    for n, pts, c in (("Wasser", [(-40, -40, 0), (60, -40, 0), (60, 60, 0), (-40, 60, 0)], (.05, .22, .22)),
                      ("Sand", [(-4, -40, .9), (60, -40, 2.2), (60, 2.2, 2.0), (-1.5, 1.8, 1.1)], (.55, .44, .31))):
        me = bpy.data.meshes.new(n)
        me.from_pydata(pts, [], [(0, 1, 2, 3)])
        mm = bpy.data.materials.new(n)
        mm.use_nodes = True
        next(x for x in mm.node_tree.nodes if x.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (*c, 1)
        me.materials.append(mm)
        sc.collection.objects.link(bpy.data.objects.new(n, me))
    cam = bpy.data.objects.new("C", bpy.data.cameras.new("C"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.clip_start = .05
    sc.render.resolution_x, sc.render.resolution_y = 1000, 750
    for name, (pos, look, f, roll) in cams.items():
        cam.location = pos
        q = (Vector(look) - Vector(pos)).to_track_quat("-Z", "Y")
        cam.rotation_euler = q.to_euler()
        cam.rotation_euler.rotate_axis("Z", -roll)
        cam.data.lens = 36 * f / 1600
        sc.render.filepath = os.path.join(folder, "v_" + name + ".png")
        bpy.ops.render.render(write_still=True)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    bpy.ops.wm.read_factory_settings(use_empty=True)
    m = Mesh()
    for part in (deck, stairs, rails, walls, inside, roofing, eingang):
        part(m)
    haus = m.build("starthaus_t2")
    teile = {"starthaus_t2": [haus], "schwimmsteg": [steg()], "holzsteg": [holzsteg(), trittbrett()], "startsteg": [startsteg()]}                                                # Brettständer: build_brettstaender.py
    x0, x1, z0, z1, _h = DOCK
    w = math.radians(6)                             # vordere Ecke am Startsteg und Drehung aus Foto 3210/3211
    c = (6.30 + SL / 2 * math.cos(w) - SW / 2 * math.sin(w), -1.50 + SL / 2 * math.sin(w) + SW / 2 * math.cos(w))
    lage = {"starthaus_t2": [{"model": "starthaus_t2", **PLACE, "scale": 1.0, "y": 0.0,
                              "note": "y = Wasserhöhe, NICHT auf den Boden setzen. Lage aus amtlichem Luftbild und Fotos (ca. 0,3 m), Drehung wie bisher; Maße aus Fotos (ca. 5 cm)"}],
            "schwimmsteg": steg_items(),
            "holzsteg": [{"model": "holzsteg", **welt(*c, 6), "note": "Maße und Lage aus drei Fotos, auf ca. 0,2 m"},
                         {"model": "trittbrett", **welt(5.91, -1.09, 17), "note": "Übergang Holzsteg - Startsteg, aus drei Fotos"}],
            "startsteg": [{"model": "startsteg", "x": round((x0 + x1) / 2, 3), "z": round((z0 + z1) / 2, 3), "rot": 0.0, "scale": 1.0, "y": 0.0,
                           "note": "gesperrt: Größe und Lage = Lake.DOCK_* (Fahrphysik)"}]}
    for name, obs in teile.items():
        export(obs, name, lage[name])
    if args:
        for name, obs in teile.items():
            for i, it in enumerate(lage[name]):
                o = next(o for o in obs if o.name == it["model"])
                c = o.copy()
                bpy.context.scene.collection.objects.link(c)
                c.location, c.rotation_euler = (it["x"], -it["z"], 0), (0, 0, math.radians(it["rot"]))
            for o in obs:
                o.hide_render = True
        preview(args[0], json.load(open(args[1], encoding="utf-8")))


if __name__ == "__main__":
    main()
