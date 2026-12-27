# Erzeugt die Außenbar rechts neben dem Partyzelt nach Fotos des Nutzers (Aussehen: Sommerbild mit Wimpeln, Kräutern und Orangen).
#
# Vorschau (aus dem Projektordner):
#   blender -b --factory-startup --python tools/strand/build_aussenbar.py -- VORSCHAU-PRÄFIX
# Im offenen Master: Text mit exec laden (__name__ nicht "__main__") und in_master() aufrufen. Steht die Bar schon, wird nur das
# Netz ersetzt, die Lage bleibt.
#
# Grundriss aus zwei Luftbildern: Dach aus zwei Flügeln mit Knick. Ursprung = Knick der vorderen Dachkante am Boden, x = nach
# rechts mit Blick auf die Theke, y = nach hinten. Flügelkoordinaten: s = vom Knick nach außen, d = Tiefe ab Dachkante.
# Pfosten und Theke aus dem Foto zurückgerechnet, Höhen geschätzt (Theke 1,12 m).
#
# Materialien: "Aussenbar" fest; "Kette_…" (Schnur, Wimpel, Licht) und "Halme" bewegt der Wind (BeachProps._build_bar).
# UV-Ebene "Wind": Kette = (Nummer, Anteil der Länge), Halme = (0, Biegsamkeit 0..1).
import math
import sys

import bpy
import numpy as np
from mathutils import Vector

KNICK = math.radians(31.2)
E2 = Vector((-math.cos(KNICK), math.sin(KNICK), 0))        # linker Flügel: entlang
N2 = Vector((math.sin(KNICK), math.cos(KNICK), 0))         # linker Flügel: nach hinten
GEHR = math.tan(KNICK / 2)                                 # Gehrung: s an der Naht = GEHR * d
RECHTS, LINKS, TIEFE = 3.25, 3.10, 3.6
DECK, SOCKEL = .18, -.40
THEKE = DECK + 1.12
K, R_, P_ = Vector((.86, 1.0, 0)), Vector((3.18, 1.0, 0)), Vector((-.46, 1.80, 0))      # Theke: Knick, rechtes und linkes Ende
L1, L2 = Vector((-1.14, 2.21, 0)), Vector((-.70, 2.94, 0))                              # Pfosten links
WAND = 3.25                                                # Rückwand (Tiefe)
UP = Vector((0, 0, 1))
TW, TH = 512, 1024
FAKTOR = 1.6                                               # m je Bildbreite

REIHEN = {}
_y = 0
for _n, _h in ([(n, 40) for n in ("creme", "mint", "weiss", "blau", "lachs", "salbei", "hellblau", "beige")] +
               [("warm0", 48), ("warm1", 48), ("honig", 48), ("platte", 48), ("grau0", 48), ("grau1", 48)] +
               [("kalk0", 40), ("kalk1", 40), ("kalk2", 40), ("deck0", 40), ("deck1", 40), ("osb", 64)]):
    REIHEN[_n] = (_y, _y + _h)
    _y += _h
BILDER = {"tafel": (0, _y, 150, _y + 100), "halme": (156, _y, 256, _y + 60)}
FARBEN = {"schwarz": (.05, .05, .055), "gruen": (.20, .52, .16), "glas": (.20, .25, .27), "metall": (.62, .63, .64), "dach": (.23, .22, .22),
          "naht": (.52, .50, .48), "dunkel": (.17, .125, .095), "sack": (.60, .47, .31), "orange": (.93, .47, .08), "kiste": (.76, .60, .40),
          "erde": (.17, .12, .09), "papier": (.90, .89, .85), "kraut": (.23, .36, .15), "kraut2": (.34, .47, .21), "schnur": (.42, .37, .30),
          "w_mint": (.42, .74, .62), "w_flieder": (.79, .68, .77), "w_lachs": (.92, .60, .57), "w_pink": (.86, .25, .50), "w_gelb": (.94, .76, .20),
          "w_blau": (.62, .74, .82), "licht": (1, .80, .48)}
PAL = list(FARBEN)
PX = 11
assert _y + 100 + 16 <= TH


# ---------------------------------------------------------------- Bild

def bild():
    rng = np.random.default_rng(21)
    img = np.ones((TH, TW, 4), np.float32)              # Zeile 0 = oben

    def rauschen(cx, cy, h):
        """waagrecht kachelbar"""
        g = rng.random((cy + 2, cx))
        x, y = np.arange(TW) * cx / TW, np.arange(h) * cy / h
        x0, y0 = x.astype(int), y.astype(int)
        fx, fy = x - x0, (y - y0)[:, None]
        a = g[y0][:, x0] * (1 - fx) + g[y0][:, (x0 + 1) % cx] * fx
        b = g[y0 + 1][:, x0] * (1 - fx) + g[y0 + 1][:, (x0 + 1) % cx] * fx
        return a * (1 - fy) + b * fy - .5

    def holz(name, farbe, stark=1.0, aeste=3, lack=None):
        """Brett mit Maserung; lack = Farbe der abgenutzten Lasur darüber"""
        a, b = REIHEN[name]
        h = b - a
        ma = rauschen(9, h // 3, h) * .5 + rauschen(30, h - 2, h) * .28 + rauschen(4, 2, h) * .3
        yy, xx = np.mgrid[0:h, 0:TW]
        for _ in range(aeste):
            cx, cy = rng.uniform(40, TW - 40), rng.uniform(.25, .75) * h
            r = np.sqrt(((xx - cx) / 11) ** 2 + ((yy - cy) / 5) ** 2)
            ma -= .55 * np.exp(-r ** 2) + .12 * np.cos(r * 5) * np.exp(-r * .8)
        c = np.array(farbe)[None, None] * (1 + ma[..., None] * stark)
        if lack:
            ab = np.clip((rauschen(14, 7, h) + rauschen(40, h // 2, h) * .8 + .5 - .70) * 2.4, 0, .5)[..., None]
            c = np.array(lack)[None, None] * (1 + ma[..., None] * .16) * (1 - ab) + c * ab
        c[[0, h - 1]] *= .62
        c[[1, h - 2]] *= .85
        img[a:b, :, :3] = np.clip(c, 0, 1)

    roh = (.60, .50, .39)
    for n, f in (("creme", (.86, .81, .70)), ("mint", (.70, .81, .71)), ("weiss", (.87, .84, .79)), ("blau", (.60, .70, .78)),
                 ("lachs", (.87, .66, .56)), ("salbei", (.75, .79, .66)), ("hellblau", (.73, .82, .81)), ("beige", (.82, .75, .63))):
        holz(n, roh, .5, 2, f)
    holz("warm0", (.72, .47, .26), .42)
    holz("warm1", (.65, .41, .22), .42)
    holz("honig", (.80, .53, .27), .42, 4)
    holz("platte", (.42, .24, .135), .5, 2)
    holz("grau0", (.62, .55, .46), .42, 4)
    holz("grau1", (.55, .485, .41), .42, 3)
    for i, f in enumerate(((.72, .69, .63), (.63, .59, .53), (.78, .75, .70))):
        holz("kalk%d" % i, (.40, .34, .28), .5, 2, f)
    holz("deck0", (.56, .485, .39), .32, 2)
    holz("deck1", (.50, .43, .345), .32, 2)
    a, b = REIHEN["osb"]
    v = 1 + rauschen(50, 16, 64) * .55 + rauschen(22, 8, 64) * .3
    img[a:b, :, :3] = np.clip(v[..., None] * np.array((.62, .39, .20)), 0, 1)
    # Schiefertafel mit Kreidestrichen (keine lesbare Schrift, auf dem Foto auch nicht)
    x0, y0, x1, y1 = BILDER["tafel"]
    t = np.ones((y1 - y0, x1 - x0, 3)) * .075 + rng.random((y1 - y0, x1 - x0, 1)) * .03
    for z in range(6):
        x = 14 + rng.integers(0, 8)
        ende = x1 - x0 - 45 - rng.integers(0, 25)
        y = 12 + z * 14
        while x < ende:
            w = rng.integers(10, 26)
            for i in range(w):
                yy = int(y + (2.6 if z else 4) * math.sin(i * rng.uniform(.9, 1.5)))
                t[yy:yy + 2, x + i if x + i < ende else ende] = .72
            x += w + 5
        if z:
            t[y - 2:y + 2, x1 - x0 - 30:x1 - x0 - 14:2] = .7
    img[y0:y1, x0:x1, :3] = t
    # Trinkhalme: schräg gestreift
    x0, y0, x1, y1 = BILDER["halme"]
    yy, xx = np.mgrid[0:y1 - y0, 0:x1 - x0]
    halm = xx // 50
    streif = ((yy + xx * .5) % 20 < 10)[..., None]
    f = np.array(((.86, .30, .26), (.28, .58, .56)))[halm % 2]
    c = np.where(streif, f, .94) * (.72 + .28 * np.sin((xx % 50 + .5) / 50 * math.pi))[..., None]
    img[y0:y1, x0:x1, :3] = c
    for i, n in enumerate(PAL):
        img[TH - 16:, i * PX:(i + 1) * PX, :3] = FARBEN[n]
    im = bpy.data.images.get("Aussenbar") or bpy.data.images.new("Aussenbar", TW, TH)
    im.pixels.foreach_set(img[::-1].astype(np.float32).ravel())
    im.update()
    im.pack()
    return im


# ---------------------------------------------------------------- Netz

MATS = ("Aussenbar", "Kette_Schnur", "Kette_Wimpel", "Kette_Licht", "Halme")


class Netz:
    def __init__(self):
        self.v, self.f, self.uv, self.wind, self.mat, self.n = [], [], [], [], [], 0

    def flaeche(self, pts, aussen, tex, laengs=None, mat=0, wind=None):
        pts = [Vector(p) for p in pts]
        wind = list(wind) if wind else [(0, 0)] * len(pts)
        nrm = (pts[1] - pts[0]).cross(pts[2] - pts[1])
        if nrm.dot(Vector(aussen)) < 0:
            pts.reverse()
            wind.reverse()
            nrm = -nrm
        i = len(self.v)
        self.v += [tuple(p) for p in pts]
        self.f.append(tuple(range(i, i + len(pts))))
        self.mat.append(mat)
        self.wind += wind
        if tex in FARBEN:
            self.uv += [((PAL.index(tex) + .5) * PX / TW, 8 / TH)] * len(pts)
            return
        a = Vector(laengs).normalized() if laengs else (pts[1] - pts[0]).normalized()
        b = nrm.normalized().cross(a)
        us, vs = [p.dot(a) for p in pts], [p.dot(b) for p in pts]
        lo, span = min(vs), max(max(vs) - min(vs), 1e-6)
        if tex in BILDER:                                  # einmal ganz aufs Rechteck
            x0, y0, x1, y1 = BILDER[tex]
            l, w = min(us), max(us) - min(us)
            self.uv += [((x0 + 1 + (x1 - x0 - 2) * (u - l) / w) / TW, 1 - (y1 - 1 - (y1 - y0 - 2) * (v - lo) / span) / TH) for u, v in zip(us, vs)]
            return
        y0, y1 = REIHEN[tex]
        self.n += 1
        self.uv += [(u / FAKTOR + self.n * .37 % 1, 1 - (y1 - .6 - (y1 - y0 - 1.2) * (v - lo) / span) / TH) for u, v in zip(us, vs)]

    def balken(self, p, q, w, t, tex, seite=UP, ohne=""):
        """von p nach q, t = Dicke entlang seite, w = quer dazu; ohne: e = Enden, o/u = +seite/-seite"""
        p, q = Vector(p), Vector(q)
        ax = (q - p).normalized()
        s = (Vector(seite) - ax * Vector(seite).dot(ax)).normalized()
        s2, c2 = s * t / 2, ax.cross(s) * w / 2
        for k, n, m in (("o", s2, c2), ("u", -s2, c2), ("l", c2, s2), ("r", -c2, s2)):
            if k not in ohne:
                self.flaeche([p + n - m, q + n - m, q + n + m, p + n + m], n, tex, ax)
        if "e" not in ohne:
            for e, n in ((p, -ax), (q, ax)):
                self.flaeche([e - s2 - c2, e + s2 - c2, e + s2 + c2, e - s2 + c2], n, tex)

    def kasten(self, mitte, e, l, t, z0, z1, tex, ohne=""):
        """Kasten auf dem Boden: Mitte (x, y), Längsachse e, Länge l, Tiefe t"""
        m = Vector((mitte[0], mitte[1], (z0 + z1) / 2))
        e = Vector(e).normalized()
        self.balken(m - e * l / 2, m + e * l / 2, t, z1 - z0, tex, UP, ohne)

    def prisma(self, m, r0, r1, z0, z1, tex, n=8, deckel=None, tief=0):
        m = Vector((m[0], m[1], 0))
        c = [Vector((math.cos(math.tau * i / n), math.sin(math.tau * i / n), 0)) for i in range(n)]
        for i in range(n):
            a, b = c[i], c[(i + 1) % n]
            self.flaeche([m + a * r0 + UP * z0, m + b * r0 + UP * z0, m + b * r1 + UP * z1, m + a * r1 + UP * z1], a + b, tex, a.cross(UP))
        if deckel:
            self.flaeche([m + a * r1 * .98 + UP * (z1 - tief) for a in c], UP, deckel)


def P(links, s, d, z=0.0):
    return (E2 * s + N2 * d if links else Vector((s, d, 0))) + UP * z


def dz(d):
    """Unterseite der Dachplatten"""
    return DECK + 2.32 - .05 * d


FLUEGEL = ((False, RECHTS), (True, LINKS))


def dach(n):
    for li, ende in FLUEGEL:
        aus = E2 if li else Vector((1, 0, 0))
        vorn = -N2 if li else Vector((0, -1, 0))
        naht = GEHR * TIEFE
        for h, nr, tex in ((0, -1, "osb"), (.05, 1, "dach")):
            q = [P(li, 0, 0, dz(0) + h), P(li, ende, 0, dz(0) + h), P(li, ende, TIEFE, dz(TIEFE) + h), P(li, naht, TIEFE, dz(TIEFE) + h)]
            if nr < 0:                                     # OSB in Streifen, sonst zieht sich die Textur
                for k in range(6):
                    a, b = k * TIEFE / 6, (k + 1) * TIEFE / 6
                    n.flaeche([P(li, GEHR * a, a, dz(a)), P(li, ende, a, dz(a)), P(li, ende, b, dz(b)), P(li, GEHR * b, b, dz(b))], -UP, tex, aus)
            else:
                n.flaeche(q, UP, tex)
        for s in (1.15, 2.2):                              # helle Bahnnähte
            n.flaeche([P(li, s, .02, dz(0) + .055), P(li, s + .035, .02, dz(0) + .055), P(li, s + .035, TIEFE, dz(TIEFE) + .055), P(li, s, TIEFE, dz(TIEFE) + .055)], UP, "naht")
        # Blende: vorne breites verwittertes Brett, Seite und hinten schmaler
        n.balken(P(li, 0, -.015, dz(0) - .04), P(li, ende + .03, -.015, dz(0) - .04), .035, .23, "grau0")
        n.balken(P(li, ende + .015, 0, dz(0) - .04), P(li, ende + .015, TIEFE, dz(TIEFE) - .04), .035, .23, "grau1")
        n.balken(P(li, naht, TIEFE + .015, dz(TIEFE) - .02), P(li, ende + .03, TIEFE + .015, dz(TIEFE) - .02), .035, .16, "grau1")
        i = 0
        s = .22
        while s < ende - .03:                              # Sparren
            d1 = min(TIEFE - .02, s / GEHR)
            n.balken(P(li, s, .02, dz(0) - .05), P(li, s, d1, dz(d1) - .05), .055, .10, "warm%d" % (i % 2), UP, "oe")
            s += .41
            i += 1
    for (sx, d, h) in ((.9, 1.2, .05), (2.6, .5, .04), (2.7, 2.6, .06), (1.7, 2.9, .05)):       # Steine auf dem Dach
        n.prisma(P(False, sx, d), .09, .05, dz(d) + .05, dz(d) + .05 + h, "naht", 5, "naht")
    n.prisma(P(True, 1.9, .7), .08, .05, dz(.7) + .05, dz(.7) + .10, "naht", 5, "naht")


def pfosten(n, p, top, tex="warm0", b=.09, e=(1, 0, 0), fuss=DECK):
    n.balken(Vector((p[0], p[1], fuss)), Vector((p[0], p[1], top)), b, b, tex, e, "e")


def strebe(n, p, top, r, tex="warm1"):
    r = Vector(r).normalized()
    p = Vector((p[0], p[1], 0))
    n.balken(p + UP * (top - .46) + r * .03, p + UP * (top + .03) + r * .46, .05, .085, tex, UP, "e")


def tragwerk(n):
    d = 1.0
    t = dz(d) - .22
    ex = Vector((1, 0, 0))
    # Balken: vorne über der Theke, linker Flügel über K und L1, hinten
    n.balken((K.x - .75, 1.0, t + .06), (RECHTS - .03, 1.0, t + .06), .07, .12, "warm0")
    dl = K.dot(N2)
    tl = dz(dl) - .22
    n.balken(K - E2 * .02 + UP * (tl + .06), P(True, LINKS - .03, dl, tl + .06), .07, .12, "warm0")
    th = dz(3.3) - .22
    n.balken(P(False, GEHR * 3.3, 3.3, th + .06), P(False, RECHTS - .03, 3.3, th + .06), .07, .12, "warm1")
    n.balken(P(True, GEHR * 3.3, 3.3, th + .06), P(True, LINKS - .03, 3.3, th + .06), .07, .12, "warm1")
    pfosten(n, K, t, "warm0")
    strebe(n, K, t, -ex)
    strebe(n, K, tl, E2)
    pfosten(n, (3.13, 1.0), t, "warm1")
    strebe(n, (3.13, 1.0), t, -ex)
    pfosten(n, L1, tl, "warm0", e=E2)
    strebe(n, L1, tl, E2)
    strebe(n, L1, tl, -E2)
    d2 = L2.dot(N2)
    t2 = dz(d2) - .10
    pfosten(n, L2, t2, "warm1", e=E2)
    strebe(n, L2, t2, -E2)
    for p in (P(False, 3.13, 3.3), P(False, 1.0, 3.3), P(True, 2.75, 3.3)):
        pfosten(n, p, th, "warm1", fuss=SOCKEL)
    # Riegel und Strebe zwischen linkem Pfosten und Theke
    n.balken(L1 + UP * (DECK + .78), P_ + UP * (DECK + .78), .04, .13, "warm0", UP, "e")
    n.balken(L1 + UP * (DECK + .42), P_ + UP * (DECK + .05) - N2 * .06, .04, .09, "warm1", UP, "e")


def boden(n):
    vorn, b = .12, .145
    for li, ende in FLUEGEL:
        aus = E2 if li else Vector((1, 0, 0))
        hin = N2 if li else Vector((0, 1, 0))
        ende -= .12 if not li else .30
        k, d = 0, vorn
        while d < TIEFE - .25:                             # Dielen laufen längs der Front, auf Gehrung gestoßen
            e = min(d + b, TIEFE - .25)
            n.flaeche([P(li, GEHR * d, d, DECK), P(li, ende, d, DECK), P(li, ende, e, DECK), P(li, GEHR * e, e, DECK)], UP, "deck%d" % ((k * 2 + k // 3) % 2), aus)
            d, k = e, k + 1
        n.balken(P(li, GEHR * vorn, vorn - .01, DECK - .085), P(li, ende + .02, vorn - .01, DECK - .085), .04, .17, "warm1" if not li else "grau1")
        n.balken(P(li, ende + .01, vorn, DECK - .085), P(li, ende + .01, TIEFE - .25, DECK - .085), .04, .17, "grau1")
        for a, q, w in ((P(li, GEHR * vorn, vorn + .02), P(li, ende - .01, vorn + .02), -hin), (P(li, ende - .01, vorn), P(li, ende - .01, TIEFE - .25), aus)):
            n.flaeche([a + UP * SOCKEL, q + UP * SOCKEL, q + UP * (DECK - .15), a + UP * (DECK - .15)], w, "dunkel")


def theke(n):
    felder = ((K, R_, ("creme", "mint", "weiss", "salbei", "beige", "lachs", "mint")),
              (P_, K, ("creme", "salbei", "weiss", "blau", "beige", "hellblau", "salbei")))
    z0, z1 = DECK + .05, THEKE - .17
    h = (z1 - z0) / 7
    for a, b, farben in felder:
        e = (b - a).normalized()
        vor = Vector((e.y, -e.x, 0))
        for i, f in enumerate(farben):                     # oben beginnend
            z = z1 - h * (i + .5)
            n.balken(a + vor * .055 + UP * z, b + vor * .055 + UP * z, .022, h - .008, f, UP)
        n.flaeche([a + vor * .044 + UP * DECK, b + vor * .044 + UP * DECK, b + vor * .044 + UP * z1, a + vor * .044 + UP * z1], vor, "dunkel")
        n.flaeche([a - vor * .03 + UP * DECK, b - vor * .03 + UP * DECK, b - vor * .03 + UP * z1, a - vor * .03 + UP * z1], -vor, "dunkel")
        n.balken(a + vor * .06 + UP * (DECK + .03), b + vor * .06 + UP * (DECK + .03), .05, .06, "warm1")
        n.balken(a + vor * .13 - e * .02 + UP * (THEKE - .095), b + vor * .13 + e * .02 + UP * (THEKE - .095), .035, .15, "honig")
    # Platte: beide Seiten treffen sich auf der Gehrung an K
    e2 = (K - P_).normalized()
    n1, n2 = Vector((0, -1, 0)), Vector((e2.y, -e2.x, 0))
    m = (n1 + n2) / (1 + n1.dot(n2))
    va, ha = .16, .42
    for a, b, g0, g1, nn in ((K, R_ + Vector((.05, 0, 0)), True, False, n1), (P_ - e2 * .05, K, False, True, n2)):
        for k, tex in ((0, "platte"), (1, "platte"), (2, "platte")):
            t0, t1 = va - (va + ha) * k / 3, va - (va + ha) * (k + 1) / 3
            q = [a + (m if g0 else nn) * t0, b + (m if g1 else nn) * t0, b + (m if g1 else nn) * t1, a + (m if g0 else nn) * t1]
            n.flaeche([p + UP * THEKE for p in q], UP, tex, b - a)
            n.flaeche([p + UP * (THEKE - .035) for p in q], -UP, "dunkel")
        for t, w in ((va, nn), (-ha, -nn)):
            q0, q1 = a + (m if g0 else nn) * t, b + (m if g1 else nn) * t
            n.flaeche([q0 + UP * (THEKE - .035), q1 + UP * (THEKE - .035), q1 + UP * THEKE, q0 + UP * THEKE], w, "platte", b - a)
        ende, w = (a, a - b) if not g0 else (b, b - a)
        n.flaeche([ende + nn * va + UP * (THEKE - .035), ende - nn * ha + UP * (THEKE - .035), ende - nn * ha + UP * THEKE, ende + nn * va + UP * THEKE], w, "platte")
    for p, nn in ((R_, n1), (P_, n2)):                     # Wangen unter den Enden
        n.balken(p + nn * .04 + UP * (DECK + (THEKE - DECK) / 2 - .02), p - nn * .38 + UP * (DECK + (THEKE - DECK) / 2 - .02), .03, THEKE - DECK - .04, "warm1", UP)


def rueckwand(n):
    x0, x1, z1 = .70, RECHTS - .05, dz(WAND) - .02
    k, z = 0, DECK
    h = (z1 - z) / 13
    rng = np.random.default_rng(3)
    while k < 13:                                          # gekalkte Bretter, versetzt gestoßen
        st = x0 + (x1 - x0) * rng.uniform(.3, .7)
        for a, b in ((x0, st), (st, x1)):
            n.balken((a + .002, WAND + rng.uniform(-.006, .006), z + h / 2), (b - .002, WAND + rng.uniform(-.006, .006), z + h / 2), .03, h - .006, "kalk%d" % rng.integers(0, 3))
        z += h
        k += 1
    n.flaeche([(x0, WAND + .02, SOCKEL), (x1, WAND + .02, SOCKEL), (x1, WAND + .02, z1), (x0, WAND + .02, z1)], (0, 1, 0), "grau1", UP)
    # Kühlschränke mit grünem Kopf, daneben die schwarze Tür
    for x in (.78, 2.55):
        kuehlschrank(n, x, 2.55, .60, .62)
    n.kasten((1.68, 3.02), (1, 0, 0), .56, .36, DECK, DECK + 1.92, "schwarz")
    # Bord mit Shaker, Schale und Topf
    n.balken((1.98, WAND - .12, DECK + 1.36), (2.54, WAND - .12, DECK + 1.36), .20, .03, "platte")
    z = DECK + 1.375
    n.prisma((2.30, WAND - .12), .038, .045, z, z + .17, "metall", 8)
    n.prisma((2.30, WAND - .12), .045, .02, z + .17, z + .24, "metall", 8, "metall")
    n.prisma((2.44, WAND - .12), .035, .06, z, z + .06, "schwarz", 8, "dunkel", .01)
    topf(n, Vector((2.10, WAND - .12, z)), .055, .10, 14, .17, 5)
    # Schiefertafeln: an der Rückwand und außen am rechten Pfosten
    tafel(n, Vector((2.26, WAND - .025, DECK + 1.79)), Vector((1, 0, 0)), Vector((0, -1, 0)), .46, .34)
    tafel(n, Vector((3.13, .94, DECK + 1.62)), Vector((1, 0, 0)), Vector((0, -1, 0)), .34, .60)
    # Arbeitsfläche hinten unter dem Bord
    n.kasten((2.25, 2.98), (1, 0, 0), .55, .46, DECK, DECK + .86, "dunkel", "o")
    n.kasten((2.25, 2.97), (1, 0, 0), .57, .50, DECK + .86, DECK + .90, "platte")


def tafel(n, m, e, vor, b, h):
    n.balken(m - e * b / 2, m + e * b / 2, .022, h, "schwarz", UP)
    q = [m + vor * .013 + e * (b / 2 - .015) * a + UP * (h / 2 - .015) * c for a, c in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    n.flaeche(q, vor, "tafel", e)


def kuehlschrank(n, x, y, b, t):
    z0, z1, zk = DECK + .02, DECK + 1.94, DECK + 1.72
    n.kasten((x + b / 2, y + t / 2), (1, 0, 0), b, t, z0, z1, "schwarz")
    f = lambda u0, u1, a, c, tex, v=.004: n.flaeche([(x + u0, y - v, a), (x + u1, y - v, a), (x + u1, y - v, c), (x + u0, y - v, c)], (0, -1, 0), tex)
    f(0, b, zk, z1, "gruen")
    n.flaeche([(x + b + .003, y, zk), (x + b + .003, y + t, zk), (x + b + .003, y + t, z1), (x + b + .003, y, z1)], (1, 0, 0), "gruen")
    f(.04, b - .04, z0 + .16, zk - .05, "glas")
    for i in range(1, 5):                                  # Böden mit Flaschen und Dosen
        z = z0 + .16 + (zk - z0 - .21) * i / 5
        f(.05, b - .05, z - .008, z + .008, "metall", .007)
        for k in range(6):
            u = .085 + k * (b - .17) / 5
            f(u - .024, u + .024, z + .008, z + (.15 if i % 2 else .20), ("orange", "w_mint", "kraut", "w_gelb", "metall", "w_pink")[(k + i * 2) % 6], .006)
    n.balken((x + b - .055, y - .025, DECK + .75), (x + b - .055, y - .025, DECK + 1.25), .02, .02, "metall", (0, 1, 0))


# ---------------------------------------------------------------- Dekoration

def blatt(n, p, r, l, b, tex, w0=0.0, w1=1.0, haengt=.0):
    """Halm aus zwei Stücken, biegt sich nach außen; w = Biegsamkeit unten und oben"""
    r = Vector(r).normalized()
    q = r.cross(UP)
    q = (q if q.length > 1e-3 else Vector((1, 0, 0))).normalized() * b / 2
    m = p + r * l * .55
    s = p + r * l - UP * haengt * l
    mitte = w0 + (w1 - w0) * .45
    au = q.cross(r)
    n.flaeche([p - q, p + q, m + q * .8, m - q * .8], au, tex, mat=4, wind=[(0, w0), (0, w0), (0, mitte), (0, mitte)])
    n.flaeche([m - q * .8, m + q * .8, s], au, tex, mat=4, wind=[(0, mitte), (0, mitte), (0, w1)])


def topf(n, p, r, h, halme, lang, seed):
    """Kräutertopf im Jutesack"""
    rng = np.random.default_rng(seed)
    n.prisma(p, r * .85, r * 1.08, p.z, p.z + h * .6, "sack", 7)
    n.prisma(p, r * 1.08, r, p.z + h * .6, p.z + h, "sack", 7, "erde", .01)
    for i in range(halme):
        a, neig = rng.uniform(0, math.tau), rng.uniform(.05, 1.0)
        f = Vector((math.cos(a), math.sin(a), 0))
        blatt(n, p + f * r * .5 * rng.random() + UP * (h - .01), f * neig + UP, lang * rng.uniform(.45, 1.05), lang * .10, ("kraut", "kraut2")[i % 2], 0, .22)


def halmbecher(n, p):
    n.prisma(p, .036, .042, p.z, p.z + .11, "papier", 8)
    for i in range(8):                                     # Bündel gestreifter Halme, oben etwas weiter
        a, b = math.tau * i / 8, math.tau * (i + 1) / 8
        c = [Vector((math.cos(x), math.sin(x), 0)) for x in (a, b)]
        n.flaeche([p + c[0] * .036 + UP * .10, p + c[1] * .036 + UP * .10, p + c[1] * .058 + UP * .235, p + c[0] * .058 + UP * .235], c[0] + c[1], "halme", c[0].cross(UP))
    n.flaeche([p + Vector((math.cos(math.tau * i / 8), math.sin(math.tau * i / 8), 0)) * .056 + UP * .225 for i in range(8)], UP, "sack")


def kiste(n, m, e, l=.46, t=.28, h=.23):
    """Holzkiste mit Orangen"""
    q = Vector((-e.y, e.x, 0))
    for s in (-1, 1):
        for k in range(3):
            z = m.z + h * (k + .5) / 3
            c = m + q * s * t / 2
            c.z = z
            n.balken(c - e * l / 2, c + e * l / 2, .012, h / 3 - .012, "kiste")
        c = m + e * s * (l / 2 - .006)
        c.z = m.z + h / 2
        n.balken(c - q * t / 2, c + q * t / 2, .014, h, "kiste")
    n.flaeche([m + e * a * l / 2 + q * b * t / 2 + UP * .10 for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))], UP, "dunkel")
    rng = np.random.default_rng(8)
    for i in range(5):
        for j in range(3):
            c = m + e * ((i - 2) * .086 + rng.uniform(-.008, .008)) + q * (j - 1) * .085 + UP * (.165 + rng.uniform(0, .03))
            kugel(n, c, .043, "orange")
    for i in (-1, 1):
        kugel(n, m + e * i * .06 + UP * .245, .043, "orange")


def kugel(n, c, r, tex, mat=0, wind=(0, 0), hoch=1.0, k=7):
    ringe = [(0, -1), (.8, -.6), (.95, .3), (.6, .8), (0, 1)]
    for (r0, z0), (r1, z1) in zip(ringe, ringe[1:]):
        for i in range(k):
            a, b = [Vector((math.cos(math.tau * x / k), math.sin(math.tau * x / k), 0)) for x in (i, i + 1)]
            q = [c + a * r * r0 + UP * z0 * r * hoch, c + b * r * r0 + UP * z0 * r * hoch, c + b * r * r1 + UP * z1 * r * hoch, c + a * r * r1 + UP * z1 * r * hoch]
            if r0 == 0:
                q.pop(1)
            elif r1 == 0:
                q.pop(2)
            n.flaeche(q, a + b + UP * (z0 + z1), tex, mat=mat, wind=[wind] * len(q))


def deko(n):
    e2 = (K - P_).normalized()
    z = THEKE + .001
    nach = lambda p: Vector((p[0], p[1], z))
    n1, n2 = Vector((0, -1, 0)), Vector((e2.y, -e2.x, 0))
    ex = Vector((1, 0, 0))
    kiste(n, nach(K + ex * 1.92 + n1 * -.10), ex)
    topf(n, nach(K + ex * 1.42 + n1 * -.02), .075, .12, 44, .26, 1)
    halmbecher(n, nach(K + ex * 1.20 + n1 * .02))
    halmbecher(n, nach(K + ex * .26 + n1 * .04))
    topf(n, nach(K + ex * .16 + n1 * -.16), .08, .13, 44, .24, 2)
    halmbecher(n, nach(K - e2 * .55 + n2 * .03))
    topf(n, nach(K - e2 * .72 + n2 * -.10), .07, .11, 38, .20, 3)
    halmbecher(n, nach(K - e2 * 1.25 + n2 * .02))
    for p, e in ((K + ex * .52, ex), (K + ex * 1.62 + n1 * .06, ex), (K - e2 * .32, e2)):               # Karten
        n.kasten(p, e + Vector((0, .25, 0)), .21, .13, z, z + .004, "papier", "u")
    # Schilfbündel am linken Pfosten, zweimal gebunden
    rng = np.random.default_rng(12)
    vor = -N2 * .085
    for i in range(46):
        a = rng.uniform(0, math.tau)
        f = Vector((math.cos(a), math.sin(a), 0))
        f = f - N2 * max(f.dot(N2), 0) * 1.4               # nicht durch den Pfosten
        p = L1 + vor + f * .035 * rng.random() + UP * (DECK + rng.uniform(.75, 1.0))
        blatt(n, p, f * rng.uniform(.05, .42) + UP, rng.uniform(.55, .95), .024, ("kraut", "kraut2", "kraut")[i % 3], 0, 1, rng.uniform(0, .22))
    for i in range(14):
        a = math.tau * i / 14
        f = Vector((math.cos(a), math.sin(a), 0)) * .032
        n.balken(L1 + vor + f + UP * (DECK + .95), L1 + vor + f * 2.0 + UP * (DECK + rng.uniform(.10, .22)), .012, .006, ("kraut2", "sack")[i % 2], f, "eu")
    for h in (.55, .93):
        n.prisma(L1 + vor, .055, .055, DECK + h, DECK + h + .03, "sack", 7)


def ketten(n):
    farben = ("w_mint", "w_flieder", "w_lachs", "w_pink", "w_gelb", "w_blau")
    innen = .06
    zf = dz(0) - .17
    ecke = P(False, GEHR * innen, innen, zf)
    # Wimpel hinter der vorderen Blende, links und rechts vom Knick
    linien = [(P(True, LINKS - .05, innen, zf), ecke, .10, 9, "w"), (ecke, P(False, RECHTS - .05, innen, zf), .10, 9, "w")]
    # Lichterketten unter dem linken Flügel: vorne und am äußeren Rand
    zl = dz(.5) - .13
    linien += [(P(True, LINKS - .15, .5, zl), P(True, .35, .5, zl), .09, 10, "l"),
               (P(True, LINKS - .15, .5, zl), P(True, LINKS - .15, 3.2, dz(3.2) - .13), .10, 9, "l")]
    nr = 0
    for k, (a, b, sack, anzahl, art) in enumerate(linien):
        f = lambda t: a.lerp(b, t) - UP * sack * 4 * t * (1 - t)
        ax = (b - a).normalized()
        q = ax.cross(UP).normalized()
        st = 10
        for i in range(st):                                # Schnur: zwei gekreuzte Bänder
            t0, t1 = i / st, (i + 1) / st
            for w in (q * .004, UP * .004):
                n.flaeche([f(t0) - w, f(t1) - w, f(t1) + w, f(t0) + w], w.cross(ax), "schnur" if art == "w" else "schwarz", mat=1,
                          wind=[(k, t0), (k, t1), (k, t1), (k, t0)])
        lang = (b - a).length
        for i in range(anzahl):
            t = (i + .5) / anzahl
            if art == "w":
                d = .085 / lang
                n.flaeche([f(t - d), f(t + d), f(t) - UP * .235], -q, farben[nr % 6], mat=2, wind=[(k, t - d), (k, t + d), (k, t)])
                nr += 1
            else:
                c = f(t)
                n.flaeche([c - ax * .012, c + ax * .012, c + ax * .012 - UP * .04, c - ax * .012 - UP * .04], q, "schwarz", mat=1, wind=[(k, t)] * 4)
                kugel(n, c - UP * .065, .026, "licht", 3, (k, t), 1.25, 5)


def material(name, im):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    aus, p = t.nodes.new("ShaderNodeOutputMaterial"), t.nodes.new("ShaderNodeBsdfPrincipled")
    t.links.new(p.outputs[0], aus.inputs[0])
    p.inputs["Roughness"].default_value = .85
    if name == "Kette_Licht":
        p.inputs["Base Color"].default_value = (1, .72, .38, 1)
        p.inputs["Emission Color"].default_value = (1, .55, .20, 1)
        p.inputs["Emission Strength"].default_value = 1
        p.inputs["Roughness"].default_value = .3
    else:
        b = t.nodes.new("ShaderNodeTexImage")
        b.image = im
        t.links.new(b.outputs[0], p.inputs["Base Color"])
    m.use_backface_culling = name in ("Aussenbar", "Kette_Licht")
    return m


def build():
    n = Netz()
    for teil in (dach, tragwerk, boden, theke, rueckwand, deko, ketten):
        teil(n)
    im = bild()
    me = bpy.data.meshes.new("aussenbar")
    me.from_pydata(n.v, [], n.f)
    for name in MATS:
        me.materials.append(material(name, im))
    me.polygons.foreach_set("material_index", n.mat)
    for name, daten in (("UVMap", n.uv), ("Wind", n.wind)):
        me.uv_layers.new(name=name).data.foreach_set("uv", np.array(daten, np.float32).ravel())
    me.uv_layers.active_index = 0
    me.validate()
    me.update()
    return me


ORT = (25.25, -39.95)                                      # Knick der Dachkante im Luftbild
DREHUNG = math.radians(191.7)


def in_master():
    assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
    assert not any(len(w.modal_operators) for w in bpy.context.window_manager.windows)
    ob = bpy.data.objects.get("aussenbar")
    me = build()
    if ob:
        alt = ob.data
        ob.data = me
        if alt.users == 0:
            bpy.data.meshes.remove(alt)
        me.name = "aussenbar"
        return ob
    col = bpy.data.collections.get("Neu_aussenbar")
    if col is None:
        col = bpy.data.collections.new("Neu_aussenbar")
        bpy.data.collections["Strand_Objekte"].children.link(col)
    ob = bpy.data.objects.new("aussenbar", me)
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
    ob = bpy.data.objects.new("aussenbar", build())
    sc.collection.objects.link(ob)
    print("BAR", {m: sum(len(p.vertices) - 2 for p in ob.data.polygons if p.material_index == i) for i, m in enumerate(MATS)}, "Dreiecke")
    bpy.ops.mesh.primitive_plane_add(size=60)
    b = bpy.data.materials.new("Boden")
    b.use_nodes = True
    next(k for k in b.node_tree.nodes if k.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (.62, .50, .36, 1)
    bpy.context.object.data.materials.append(b)
    s = bpy.data.objects.new("Sonne", bpy.data.lights.new("Sonne", "SUN"))
    s.data.energy, s.rotation_euler = 2.6, (math.radians(38), 0, math.radians(-30))
    sc.collection.objects.link(s)
    sc.world = sc.world or bpy.data.worlds.new("Welt")
    sc.world.use_nodes = True
    hg = next(k for k in sc.world.node_tree.nodes if k.type == "BACKGROUND")
    hg.inputs[0].default_value, hg.inputs[1].default_value = (.72, .80, .92, 1), .9
    kam = bpy.data.objects.new("Kamera", bpy.data.cameras.new("Kamera"))
    sc.collection.objects.link(kam)
    sc.camera = kam
    sc.view_settings.view_transform = "Standard"
    for name, ort, ziel, linse, res in (("foto1", (1.77, -7, 1.5), (1.4, 0, 1.45), 33, (1100, 572)), ("foto2", (2.75, -1.55, 1.42), (.75, 1.5, 1.42), 25, (800, 1000)),
                                        ("oben", (-5, -6, 6.5), (.4, 1.8, .8), 35, (1000, 700)), ("innen", (.2, 2.5, 1.75), (2.6, 2.3, 1.35), 20, (1000, 700))):
        kam.location = ort
        kam.rotation_euler = (Vector(ziel) - Vector(ort)).to_track_quat("-Z", "Y").to_euler()
        kam.data.lens = linse
        sc.render.resolution_x, sc.render.resolution_y = res
        sc.render.filepath = f"{pre}_{name}.png"
        bpy.ops.render.render(write_still=True)
