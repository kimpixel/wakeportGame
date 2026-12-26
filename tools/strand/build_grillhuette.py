# Erzeugt die Grillhütte (offener Unterstand mit Schilf-Theke) vom Strand an Terminal 2 als .glb.
# Blender per Skript, keine fremden Assets. Vorlage: grillhütte.png, shop2.png und fünf Bilder des Nutzers (neuerer Stand:
# grau verwittert, Seeseite ohne oberes Brett, Landseite unten geschlossen / oben offen, Grill hinter der Theke).
#
# Aufruf (aus dem Projektordner):
#   blender -b --factory-startup --python tools/strand/build_grillhuette.py -- assets/buildings/strand/grillhuette.glb [vorschau-präfix [bild,bild…]]
#
# Baukoordinaten: a = quer (0 = Pfosten der Seeseite, W = Landseite), d = nach hinten (0 = vordere Pfosten), h = Höhe über dem Deck.
# Im Modell zeigt die offene Kurzseite (d = 0) nach −Z, die Landseite nach +X. Ursprung = Dachmitte, Höhe 0 = Oberkante Deck.
# Maße: Kamera von grillhütte.png an die Bildpunkte angepasst; Maßstab = Pfostenhöhe 2,55 m (geschätzt, passt zum Luftbild).
import math
import sys

import bpy
import numpy as np
from mathutils import Vector

W = 2.65                      # Pfostenabstand quer
D1 = 1.95                     # zweites Pfostenpaar
DECK_END = 2.40               # Deck reicht unter dem Biertisch etwas weiter
BAR = 5.20                    # Vorderkante der Theke
BACK = 7.40                   # Rückwand des Grillraums, dahinter der Anbau
ANNEX = 9.20                  # Ende des Anbaus
HP = 2.55                     # Pfostenhöhe vorne
SLOPE = 0.035                 # Dach fällt nach hinten
ROOF = (-0.35, W + 0.38, -1.0, 8.0)
ROOF_SPLIT = 4.9              # ab hier niedrigeres, dunkles Dach über der Theke
H_BAR = 1.30
H_PAR = 0.72
SKIRT = 1.15                  # Bauteile reichen so tief in den Sand (Hang)
ROOF_END = 9.4                # Dach des Anbaus
DC = (ROOF[2] + ROOF_END) / 2
TEX = 512

# Texturstreifen (Pixel von oben): Zeilen kacheln waagrecht
ROW = {"grau0": (0, 64), "grau1": (64, 128), "grau2": (128, 192), "dunkel0": (192, 224), "dunkel1": (224, 256),
       "deck": (256, 320), "osb": (320, 384), "schilf": (384, 448), "blech": (448, 480)}
PALETTE = {"schwarz": (.035, .035, .04), "metall": (.33, .33, .34), "weiss": (.80, .80, .78), "tisch": (.36, .16, .075),
           "gestell": (.06, .10, .075), "kiste": (.50, .28, .12), "rot": (.62, .03, .04), "dach": (.27, .27, .28),
           "w_gruen": (.13, .33, .29), "w_rot": (.62, .12, .17), "w_gelb": (.80, .60, .14), "w_rosa": (.62, .30, .30),
           "innen": (.10, .085, .07), "kiste2": (.40, .21, .09), "platte": (.50, .51, .50), "w_dach": (.62, .63, .64), "folie": (.17, .17, .175)}
PAL = list(PALETTE)
CELL = 28                     # Breite eines Farbfelds in Pixeln


def make_texture():
    rng = np.random.default_rng(11)
    img = np.ones((TEX, TEX, 4), dtype=np.float32)

    def noise(cx, cy, sh):
        """Weiches Rauschen, waagrecht kachelbar."""
        g = rng.random((cy + 1, cx))
        x, y = np.arange(TEX) * cx / TEX, np.arange(sh) * cy / sh
        x0, y0 = x.astype(int), y.astype(int)
        fx, fy = x - x0, (y - y0)[:, None]
        a = g[y0][:, x0] * (1 - fx) + g[y0][:, (x0 + 1) % cx] * fx
        b = g[y0 + 1][:, x0] * (1 - fx) + g[y0 + 1][:, (x0 + 1) % cx] * fx
        return a * (1 - fy) + b * fy - 0.5

    def put(name, val, col):
        a, b = ROW[name]
        for c in range(3):
            img[a:b, :, c] = np.clip(col[c] * val, 0, 1)

    for name, col in (("grau0", (.40, .375, .345)), ("grau1", (.355, .335, .31)), ("grau2", (.43, .39, .345)),
                      ("dunkel0", (.225, .175, .14)), ("dunkel1", (.255, .20, .155))):
        sh = ROW[name][1] - ROW[name][0]
        val = 1 + noise(14, sh // 2, sh) * .42 + noise(40, sh - 1, sh) * .22 + noise(5, 2, sh) * .25
        yy, xx = np.mgrid[0:sh, 0:TEX]
        for _ in range(3):                                     # Äste
            cx, cy = rng.uniform(30, TEX - 30), rng.uniform(.25, .75) * sh
            val *= 1 - .45 * np.exp(-(((xx - cx) / 9) ** 2 + ((yy - cy) / 4) ** 2))
        put(name, val, col)
    sh = 64
    y = np.arange(sh)
    rib = 1 + .22 * np.sin(y * 2 * math.pi / 4)                # Riffeldielen, vier Bretter je Streifen
    rib[(y % 16) < 1] *= .3
    put("deck", rib[:, None] * (1 + noise(10, 4, sh) * .3 + noise(40, 32, sh) * .2), (.30, .28, .265))
    put("osb", 1 + noise(60, 20, sh) * .5 + noise(25, 9, sh) * .3, (.27, .185, .12))
    stalk = np.repeat(rng.uniform(.55, 1.25, TEX // 2), 2)     # senkrechte Halme
    val = stalk[None, :] * (1 + noise(64, 5, sh) * .55)
    val[[20, 21, 42, 43]] *= .7                                # Drahtbindungen
    put("schilf", val, (.37, .30, .245))
    x = np.arange(TEX)
    put("blech", (1 + .16 * np.sin(x * 2 * math.pi / 16))[None, :] * (1 + noise(8, 3, 32) * .15), (.52, .52, .50))
    for i, n in enumerate(PAL):
        img[480:512, i * CELL:(i + 1) * CELL, :3] = PALETTE[n]
    im = bpy.data.images.new("Grillhuette", TEX, TEX)
    im.pixels.foreach_set(img[::-1].ravel())
    im.update()
    im.pack()
    return im


def make_materials():
    m = bpy.data.materials.new("Grillhuette")
    m.use_nodes = True
    m.use_backface_culling = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    tex = m.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = make_texture()
    m.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.85
    g = bpy.data.materials.new("Grillhuette_Licht")            # Birnen der Lichterkette
    g.use_nodes = True
    g.use_backface_culling = True
    b = next(n for n in g.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (1.0, .72, .38, 1)
    b.inputs["Emission Color"].default_value = (1.0, .55, .20, 1)
    b.inputs["Emission Strength"].default_value = 1.0
    b.inputs["Roughness"].default_value = 0.3
    return m, g


class Mesh:
    def __init__(self):
        self.v, self.f, self.uv, self.mat, self.n = [], [], [], [], 0

    def face(self, pts, out, tex, along=None, scale=1.6, mat=0):
        """Fläche (a, d, h) mit Außenrichtung out. Streifen: Textur läuft längs along, quer genau eine Streifenhöhe."""
        pts = [Vector((p[0] - W / 2, DC - p[1], p[2])) for p in pts]
        flip = lambda q: Vector((q[0], -q[1], q[2]))
        nrm = (pts[1] - pts[0]).cross(pts[2] - pts[1])
        if nrm.dot(flip(out)) < 0:
            pts.reverse()
            nrm = -nrm
        i = len(self.v)
        self.v += [tuple(p) for p in pts]
        self.f.append(tuple(range(i, i + len(pts))))
        self.mat.append(mat)
        if tex in PALETTE:
            u = (PAL.index(tex) + .5) * CELL / TEX
            self.uv += [(u, 1 - 496 / TEX)] * len(pts)
            return
        a = flip(along).normalized() if along else (pts[1] - pts[0]).normalized()
        b = nrm.normalized().cross(a)
        us, vs = [p.dot(a) / scale for p in pts], [p.dot(b) for p in pts]
        lo, span = min(vs), max(max(vs) - min(vs), 1e-6)
        y0, y1 = ROW[tex]
        y0, y1 = y0 + 1.5, y1 - 1.5
        self.n += 1
        self.uv += [(u + self.n * .37 % 1, 1 - (y1 - (y1 - y0) * (v - lo) / span) / TEX) for u, v in zip(us, vs)]

    def beam(self, p, q, w, t, tex, side=(0, 0, 1), skip="", scale=1.6):
        """Balken von p nach q, Breite w quer zu side, Dicke t entlang side. skip: e = Enden, o/u = +side/−side, l/r = seitlich."""
        p, q = Vector(p), Vector(q)
        ax = (q - p).normalized()
        s = (Vector(side) - ax * Vector(side).dot(ax)).normalized()
        c = ax.cross(s)
        s2, c2 = s * t / 2, c * w / 2
        for k, n, m in (("o", s2, c2), ("u", -s2, c2), ("l", c2, s2), ("r", -c2, s2)):
            if k not in skip:
                self.face([p + n - m, q + n - m, q + n + m, p + n + m], n, tex, ax, scale)
        if "e" not in skip:
            for e, n in ((p, -ax), (q, ax)):
                self.face([e - s2 - c2, e + s2 - c2, e + s2 + c2, e - s2 + c2], n, tex, None, scale)

    def box(self, a0, a1, d0, d1, h0, h1, tex, skip="", scale=1.6):
        """Achsparalleler Kasten, Faser längs der längsten Kante. skip: a/A, d/D, h/H = Seite an der kleinen/großen Koordinate."""
        lo, hi = (a0, d0, h0), (a1, d1, h1)
        size = [hi[i] - lo[i] for i in range(3)]
        for i, names in enumerate(("aA", "dD", "hH")):
            j, k = [x for x in range(3) if x != i]
            g = j if size[j] >= size[k] else k
            along = [0, 0, 0]
            along[g] = 1
            for s, nm in ((0, names[0]), (1, names[1])):
                if nm in skip:
                    continue
                c = [0, 0, 0]
                c[i] = hi[i] if s else lo[i]
                pts = []
                for x, y in ((0, 0), (1, 0), (1, 1), (0, 1)):
                    r = list(c)
                    r[j], r[k] = (lo[j], hi[j])[x], (lo[k], hi[k])[y]
                    pts.append(r)
                n = [0, 0, 0]
                n[i] = 1 if s else -1
                self.face(pts, n, tex, along, scale)

    def build(self, name, mats):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.v, [], self.f)
        for m in mats:
            me.materials.append(m)
        me.polygons.foreach_set("material_index", self.mat)
        me.uv_layers.new(name="UVMap").data.foreach_set("uv", [c for uv in self.uv for c in uv])
        me.update()
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        return o


GRAU = ("grau0", "grau1", "grau2")


def top(d):
    """Oberkante der Pfosten bzw. Unterkante der Längsbalken."""
    return HP - SLOPE * d


def roof(m):
    a0, a1, d0, d1 = ROOF
    # Längsbalken auf den Pfosten, Querbalken darüber, Platten
    for a in (0.0, W):
        m.beam((a, d0 + .05, top(d0) + .07), (a, d1 - .05, top(d1) + .07), .09, .14, "dunkel0", skip="o")
    n = 21
    for i in range(n):
        d = d0 + .10 + i * (d1 - d0 - .20) / (n - 1)
        m.beam((a0 + .03, d, top(d) + .19), (a1 - .03, d, top(d) + .19), .06, .10, "dunkel1", skip="oe")
    for u0, u1, dz, tex, edge in ((d0, ROOF_SPLIT, .10, "dach", "grau0"), (ROOF_SPLIT, d1, 0.0, "folie", "dunkel1")):
        zu, zo = .24, .27 + dz * .3
        P = lambda a, d, z: (a, d, top(d) + z)
        m.face([P(a0, u0, zu), P(a1, u0, zu), P(a1, u1, zu), P(a0, u1, zu)], (0, 0, -1), "osb", (0, 1, 0), 1.2)
        m.face([P(a0, u0, zo), P(a1, u0, zo), P(a1, u1, zo), P(a0, u1, zo)], (0, 0, 1), tex)
        # Blende: vorne breites graues Brett, hinten schmal und dunkel
        hb = .20 if edge == "grau0" else .10
        c = zo + .015 - hb / 2
        for a in (a0, a1):
            m.beam(P(a, u0, c), P(a, u1, c), .035, hb, edge, skip="" if u0 == d0 else "e")
        for d in ((u0, u1) if u0 == d0 else (u1,)):
            m.beam(P(a0 - .017, d, c), P(a1 + .017, d, c), .035, hb, edge)


def frame(m):
    for d in (0.0, D1):
        for a in (0.0, W):
            m.box(a - .055, a + .055, d - .055, d + .055, -SKIRT, top(d), "dunkel1", "hH")
            s = 1 if d == 0 else -1
            m.beam((a, d + .03, top(d) - .52), (a, d + .50, top(d) + .02), .05, .09, "dunkel0", (0, -1, 0), "e")      # Strebe längs
            q = 1 if a == 0 else -1
            if d == 0:
                m.beam((a + q * .03, d, top(d) - .52), (a + q * .50, d, top(d) + .02), .05, .09, "dunkel0", (-q, 0, 0), "e")
    for a in (0.0, W):                                             # Pfosten an der Theke und hinten
        for d in (BAR + .10,):
            m.box(a - .05, a + .05, d - .05, d + .05, -SKIRT, top(d), "dunkel1", "hH")


def parapet(m, p, q, out):
    """Brüstung zwischen zwei Punkten (a, d): drei Bretter außen, glatt innen, Abdeckbrett; unten der kräftige Balken."""
    p, q = Vector((*p, 0)), Vector((*q, 0))
    o = Vector(out)
    h = (H_PAR - .03) / 3
    up = Vector((0, 0, 1))
    for i in range(3):
        c = up * (h * (i + .5)) + o * .055
        m.beam(p + c, q + c, h - .008, .035, GRAU[i], o, "u")
    m.face([p + o * .03 - up * SKIRT, q + o * .03 - up * SKIRT, q + o * .03 + up * H_PAR, p + o * .03 + up * H_PAR], -o, "dunkel0", q - p)
    m.beam(p + up * (H_PAR - .012) + o * .02, q + up * (H_PAR - .012) + o * .02, .15, .035, "grau0")
    m.beam(p - up * .12 + o * .075, q - up * .12 + o * .075, .24, .06, "grau1", o)
    m.beam(p - up * (.24 + (SKIRT - .24) / 2) + o * .05, q - up * (.24 + (SKIRT - .24) / 2) + o * .05, SKIRT - .24, .04, "dunkel0", o, "ue")


def deck(m):
    n = 5                                                         # je Streifen vier Riffeldielen, Dielen laufen quer zur Theke
    for i in range(n):
        a0, a1 = -.05 + i * (W + .10) / n, -.05 + (i + 1) * (W + .10) / n
        m.face([(a0, -.03, 0), (a1, -.03, 0), (a1, DECK_END, 0), (a0, DECK_END, 0)], (0, 0, 1), "deck", (0, 1, 0))
    m.beam((-.05, DECK_END, -.12), (W + .05, DECK_END, -.12), .24, .05, "grau1", (0, 1, 0))
    m.box(-.05, W + .05, DECK_END - .03, DECK_END + .01, -SKIRT, -.24, "dunkel0", "adDhH"[:1] + "AdhH")
    # Seeseite: nur der niedrige Balken am Boden (oberes Brett auf Wunsch des Nutzers weggelassen)
    m.beam((-.06, -.06, -.10), (-.06, DECK_END, -.10), .24, .06, "grau0", (-1, 0, 0))
    m.beam((-.04, -.04, -.48), (-.04, DECK_END, -.48), .52, .04, "dunkel0", (-1, 0, 0), "ue")


def bar(m):
    s = .075                                                     # Schilf steht etwas vor den Pfosten
    d1 = BAR + 1.0
    # Vorderseite und Seite zum See mit Schilf, unten ein Brett
    A0, A1 = -s, W + s
    m.face([(A0, BAR, -.28), (A1, BAR, -.28), (A1, BAR, H_BAR), (A0, BAR, H_BAR)], (0, -1, 0), "schilf", (1, 0, 0), 1.3)
    m.face([(A0, BAR, -.28), (A0, d1, -.28), (A0, d1, H_BAR), (A0, BAR, H_BAR)], (-1, 0, 0), "schilf", (0, 1, 0), 1.3)
    m.face([(A0, BAR + .06, 0), (A1, BAR + .06, 0), (A1, BAR + .06, H_BAR), (A0, BAR + .06, H_BAR)], (0, 1, 0), "dunkel0", (1, 0, 0))
    m.beam((A0 - .02, BAR + .01, -.70), (A1, BAR + .01, -.70), .86, .06, "grau1", (0, -1, 0), "u")
    m.beam((A0 + .01, BAR, -.70), (A0 + .01, d1, -.70), .86, .06, "grau2", (-1, 0, 0), "u")
    m.box(A0 - .04, A1 + .02, BAR - .05, BAR + .50, H_BAR, H_BAR + .04, "grau2")                                      # Thekenplatte
    m.box(A0 - .04, .40, BAR + .50, d1, H_BAR, H_BAR + .04, "grau0", "d")
    m.face([(.03, BAR + .06, 0), (.03, d1, 0), (.03, d1, H_BAR), (.03, BAR + .06, H_BAR)], (1, 0, 0), "dunkel0", (0, 1, 0))
    m.box(A0, .03, d1 - .02, d1, -.10, H_BAR, "dunkel1", "dhH")
    # Grillraum: unten Bretter, oben helles Wellblech (Landseite ab Thekenende, Rückwand, Seeseite über der Tür)
    b, hm, up = BACK, 1.29, (0, 0, 1)
    m.box(W + .03, W + .07, BAR + .06, b, -.10, .60, "grau1", "dDhH")
    m.box(W + .03, W + .07, BAR + .06, b, .605, hm, "grau0", "dDh")
    m.box(W + .04, W + .06, BAR, b, -SKIRT, -.10, "dunkel0", "adDhH")
    u0 = BAR + .60
    for x, n in ((W + .06, 1), (W + .04, -1)):
        m.face([(x, u0, hm), (x, b, hm), (x, b, top(b) + .2), (x, u0, top(u0) + .2)], (n, 0, 0), "blech", (0, 1, 0))
    m.box(W, W + .07, u0 - .06, u0, hm, top(u0) + .1, "dunkel1", "hH")
    m.face([(-.05, b, -.05), (W + .05, b, -.05), (W + .05, b, top(b) + .2), (-.05, b, top(b) + .2)], (0, -1, 0), "blech", (1, 0, 0))
    m.face([(-.05, b + .02, 1.9), (W + .05, b + .02, 1.9), (W + .05, b + .02, top(b) + .2), (-.05, b + .02, top(b) + .2)], (0, 1, 0), "folie")
    # Boden im Grillraum (Höhe wie das Deck, damit der Sand nicht durchkommt)
    m.face([(-.05, BAR + .06, 0), (W + .05, BAR + .06, 0), (W + .05, b, 0), (-.05, b, 0)], (0, 0, 1), "deck", (1, 0, 0))
    # Geschlossene Tür zum See: weißer Rahmen, unten dunkel, oben hell; darüber Wellblech
    t0, t1, z0, z1, x = d1 + .02, d1 + .90, .10, 1.80, -.05
    for u in (t0, t1 - .07):
        m.box(x - .04, x, u, u + .07, z0, z1, "weiss", "AhH")
    for z in (z0, z1 - .07):
        m.box(x - .04, x, t0, t1, z, z + .07, "weiss", "AdD")
    for y, n in ((x - .01, -1), (x + .01, 1)):
        m.face([(y, d1, -.05), (y, b, -.05), (y, b, hm), (y, d1, hm)], (n, 0, 0), "innen")
        m.face([(y, d1, hm), (y, b, hm), (y, b, top(b) + .2), (y, d1, top(d1) + .2)], (n, 0, 0), "blech", (0, 1, 0))
    m.box(-.09, .02, t1 + .01, b + .02, -SKIRT, top(b), "dunkel1", "hHA")                     # Pfosten rechts der Tür
    m.beam((-.06, b - .05, top(b) - .45), (-.06, b - .50, top(b) + .02), .05, .09, "dunkel0", (0, -1, 0), "e")
    m.box(-.08, -.03, d1, t1, -SKIRT, z0, "dunkel1", "hdDA")
    m.box(-.36, -.08, t0, t1, -SKIRT, -.16, "grau1", "hA")                                    # zwei Stufen
    m.box(-.64, -.36, t0, t1, -SKIRT, -.40, "grau2", "hA")
    # Holzkiste auf der Theke
    m.box(.0, .72, BAR + .02, BAR + .46, H_BAR + .04, H_BAR + .42, "kiste", "hD")
    m.box(-.012, .732, BAR + .01, BAR + .47, H_BAR + .42, H_BAR + .445, "kiste2")


def annex(m):
    """Anbau hinter dem Grillraum: unten dunkle Bretter, oben helle Platten, flaches Dach mit heller Kante."""
    a0, a1, d0, d1, hm, ht = -.02, W + .02, BACK + .02, ANNEX, 1.27, 2.12
    sides = (((a0, d0), (a0, d1), (-1, 0, 0)), ((a1, d0), (a1, d1), (1, 0, 0)), ((a0, d1), (a1, d1), (0, 1, 0)))
    for p, q, n in sides:
        al = Vector((q[0] - p[0], q[1] - p[1], 0))
        k = 5
        for i in range(k):                                       # stehende Bretter
            x, y = [Vector((*p, 0)) + al * t for t in (i / k, (i + 1) / k)]
            up = Vector((0, 0, 1))
            m.face([x - up * SKIRT, y - up * SKIRT, y + up * hm, x + up * hm], n, ("dunkel0", "grau1", "dunkel1")[i % 3], up)
        m.face([(*p, hm), (*q, hm), (*q, ht), (*p, ht)], n, "platte")
        o = Vector(n) * .02
        m.beam(Vector((*p, hm)) + o, Vector((*q, hm)) + o, .07, .04, "dunkel0", n, "u")
        m.beam(Vector((*p, ht + .04)) + o, Vector((*q, ht + .04)) + o, .10, .04, "innen", n, "u")
    m.box(a0 - .16, a1 + .16, d0, ROOF_END, ht + .09, ht + .15, "w_dach", "d")


def grill(m):
    """Gasgrill mit Haube, mittig hinter der Theke (Nachtbild)."""
    a, d, z = W * .5, BAR + 1.60, .24                             # z = Sockel, damit die Haube über die Theke ragt
    m.box(a - .36, a + .36, d - .24, d + .24, .12, .82 + z, "schwarz", "h")
    m.box(a - .68, a + .68, d - .25, d + .25, .82 + z, .92 + z, "metall")
    prof = [(-.26, .92), (-.26, 1.10), (-.12, 1.30), (.12, 1.32), (.26, 1.16), (.26, .92)]
    prof = [(u, h + z) for u, h in prof]
    for (u0, z0), (u1, z1) in zip(prof, prof[1:]):
        m.face([(a - .40, d + u0, z0), (a + .40, d + u0, z0), (a + .40, d + u1, z1), (a - .40, d + u1, z1)], (0, (u0 + u1) + 1e-4, z0 + z1 - 1.9 - 2 * z), "schwarz")
    for s in (-1, 1):
        m.face([(a + s * .40, d + u, h) for u, h in prof], (s, 0, 0), "schwarz")
        for u in (-.2, .2):
            m.box(a + s * .32 - .03, a + s * .32 + .03, d + u - .03, d + u + .03, 0, .12, "schwarz", "hH")
    m.box(a - .28, a + .28, d - .31, d - .28, 1.08 + z, 1.11 + z, "metall")                                                  # Griff


def trestle(m, c, dirv, top_h, length, width, base):
    """Biertisch/Bierbank: Platte und zwei Klappgestelle. c = Mitte (a, d), dirv = Längsachse 'a' oder 'd', base = Fußhöhe."""
    ca, cd = c
    P = (lambda l, q, h: (ca + l, cd + q, h)) if dirv == "a" else (lambda l, q, h: (ca + q, cd + l, h))
    hl, hw = length / 2, width / 2
    a = [P(-hl, -hw, 0), P(hl, hw, 0)]
    lo, hi = [min(a[0][i], a[1][i]) for i in range(2)], [max(a[0][i], a[1][i]) for i in range(2)]
    m.box(lo[0], hi[0], lo[1], hi[1], top_h - .028, top_h, "tisch")
    side = (1, 0, 0) if dirv == "a" else (0, 1, 0)
    for s in (-1, 1):
        l = s * (hl - .28)
        for q in (-1, 1):
            m.beam(P(l, q * (hw - .04), base), P(l, q * (hw - .04), top_h - .028), .03, .03, "gestell", side, "e")
        if width > .4:
            m.beam(P(l, -hw + .04, top_h * .45), P(l, hw - .04, top_h * .45), .03, .02, "gestell", side, "e")
        m.beam(P(l, 0, top_h * .45), P(l - s * .38, 0, top_h - .028), .03, .02, "gestell", (0, 0, 1), "e")


def furniture(m):
    m_table = W - .92                                           # zur Landseite gerückt, Durchgang an der Seeseite frei
    trestle(m, (m_table, 1.25), "d", .77, 2.2, .50, 0)
    trestle(m, (m_table - .52, 1.25), "d", .47, 2.2, .25, 0)
    trestle(m, (m_table + .52, 1.25), "d", .47, 2.2, .25, 0)
    trestle(m, (1.40, BAR - .34), "a", .77, 2.2, .50, -.45)     # schmaler Tisch vor der Theke (steht im Sand)
    # Langnese-Eimer: rot mit weißem Herz (ohne Schriftzug)
    a, d, n = .84, BAR - .36, 10
    r = lambda t: (.15 + .035 * t)
    z0, z1 = -.42, .16
    c = [(math.cos(2 * math.pi * i / n), math.sin(2 * math.pi * i / n)) for i in range(n)]
    for i in range(n):
        p, q = c[i], c[(i + 1) % n]
        f = lambda e, t, z: (a + e[0] * r(t), d + e[1] * r(t), z)
        m.face([f(p, 0, z0), f(q, 0, z0), f(q, 1, z1), f(p, 1, z1)], (p[0] + q[0], p[1] + q[1], 0), "rot")
        m.face([f(p, 1, z1), f(q, 1, z1), (a, d, z1 - .12)], (0, 0, 1), "schwarz")
    heart = [(0, -.10), (.085, .005), (.09, .05), (.05, .085), (0, .05), (-.05, .085), (-.09, .05), (-.085, .005)]
    y = d - r(.5) - .012
    for i in range(len(heart)):
        p, q = heart[i], heart[(i + 1) % len(heart)]
        m.face([(a, y, -.13), (a + p[0], y, -.13 + p[1]), (a + q[0], y, -.13 + q[1])], (0, -1, 0), "weiss")


def flags(m, p, q, sag, count, size, colors):
    p, q = Vector(p), Vector(q)
    f = lambda t: p.lerp(q, t) - Vector((0, 0, sag * 4 * t * (1 - t)))
    ax = (q - p).normalized()
    n = ax.cross(Vector((0, 0, 1)))
    for i in range(6):
        m.beam(f(i / 6), f((i + 1) / 6), .012, .012, "innen", skip="eu")
    for i in range(count):
        c = f((i + .5) / count)
        tri = [c - ax * size * .45, c + ax * size * .45, c - Vector((0, 0, size * 1.15))]
        for s in (-1, 1):
            m.face(tri, n * s, colors[i % len(colors)])


def lights(m):
    """Lichterkette unter dem Dachrand: rund um den offenen Teil und vor der Theke."""
    a0, a1 = -.16, W + .18
    line = [(a0, BAR), (a0, -.85), (a1, -.85), (a1, BAR), (a0, BAR)]
    for (p, q), n in zip(zip(line, line[1:]), (9, 6, 9, 6)):
        P, Q = [Vector((*x, top(x[1]) + .10)) for x in (p, q)]
        mid = lambda t: P.lerp(Q, t) - Vector((0, 0, .07 * abs(math.sin(t * math.pi * 3))))
        for i in range(6):
            m.beam(mid(i / 6), mid((i + 1) / 6), .012, .012, "innen", skip="eo")
        for i in range(n):
            c, r = mid((i + .5) / n) - Vector((0, 0, .055)), .035
            ax = [Vector((r, 0, 0)), Vector((0, r, 0)), Vector((-r, 0, 0)), Vector((0, -r, 0))]
            for k in range(4):
                for z in (-1, 1):
                    m.face([c + ax[k], c + ax[(k + 1) % 4], c + Vector((0, 0, z * r * 1.2))], ax[k] + ax[(k + 1) % 4] + Vector((0, 0, z * r)), "weiss", mat=1)


def make():
    m = Mesh()
    roof(m)
    frame(m)
    deck(m)
    parapet(m, (-.055, 0), (W + .055, 0), (0, -1, 0))
    parapet(m, (W, -.055), (W, BAR + .06), (1, 0, 0))
    bar(m)
    annex(m)
    grill(m)
    furniture(m)
    lights(m)
    bunt = ("w_gruen", "w_gruen", "w_rosa", "w_rosa", "w_rot", "w_gelb")
    flags(m, (0, .02, top(0) - .10), (W, .02, top(0) - .10), .16, 12, .16, bunt)
    flags(m, (0, D1, top(D1) - .08), (W, D1, top(D1) - .08), .18, 12, .16, bunt)
    flags(m, (0, BAR + .1, top(BAR) - .12), (W, BAR + .1, top(BAR) - .12), .16, 12, .15, ("w_gelb", "kiste"))
    return m.build("grillhuette", make_materials())


def preview(prefix, only=()):
    """Kleine Kontrollbilder; Bild 1 = Blickwinkel von grillhütte.png (angepasste Kamera)."""
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.eevee.taa_render_samples = 16
    w = bpy.data.worlds.new("W")
    w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value, bg.inputs[1].default_value = (.75, .82, .95, 1), .9
    sc.world = w
    sun = bpy.data.objects.new("S", bpy.data.lights.new("S", "SUN"))
    sun.data.energy = 3
    sun.rotation_euler = (.7, .3, 2.6)
    sc.collection.objects.link(sun)
    me = bpy.data.meshes.new("B")
    me.from_pydata([(-20, -20, -2.0), (20, -20, -.6), (20, 20, .6), (-20, 20, -1.0)], [], [(0, 1, 2, 3)])
    sand = bpy.data.objects.new("B", me)
    ms = bpy.data.materials.new("Sand")
    ms.use_nodes = True
    next(n for n in ms.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (.62, .5, .36, 1)
    me.materials.append(ms)
    sc.collection.objects.link(sand)
    cam = bpy.data.objects.new("C", bpy.data.cameras.new("C"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    conv = lambda p: Vector((p[0] - W / 2, DC - p[1], p[2]))
    for name, pos, look, lens, res in (
            ("foto2", (-9.2, -11.6, .1), (1.75, 2.2, 1.35), 62, (1100, 550)), ("theke", (.75, BAR + .9, 1.75), (.75, 0, 1.25), 24, (600, 900)),
            ("land", (6.5, 7.5, 2.0), (1.0, 0, 1.4), 26, (800, 800)), ("nacht", (1.0, -8.5, 1.2), (1.35, 0, 1.5), 45, (800, 700)),
            ("innen", (.45, 1.9, 1.7), (1.4, 7, 1.2), 22, (900, 700)), ("tuer", (-6.5, 8.6, 1.6), (0, 7.0, 1.0), 32, (900, 700)),
            ("oben", (-7, -7, 9), (1.3, 4, 1.0), 30, (900, 700))):
        if only and name not in only:
            continue
        cam.location = conv(pos)
        cam.rotation_euler = (conv(look) - conv(pos)).to_track_quat("-Z", "Y").to_euler()
        cam.data.lens = lens
        sc.render.resolution_x, sc.render.resolution_y = res
        sc.render.filepath = prefix + name + ".png"
        bpy.ops.render.render(write_still=True)


args = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
hut = make()
print("GRILLHUETTE Dreiecke", sum(len(p.vertices) - 2 for p in hut.data.polygons), "Masse", tuple(round(x, 2) for x in hut.dimensions))
hut.select_set(True)
bpy.ops.export_scene.gltf(filepath=args[0], export_format="GLB", use_selection=True, export_apply=True)
if len(args) > 1:
    preview(args[1], args[2].split(",") if len(args) > 2 else ())
