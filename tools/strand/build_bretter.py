# Terrassendielen, Bretter-Vordächer und Bretterwände am Shop, nach dem Nahfoto des Nutzers vom Eingang.
#
#   Terrasse: Riffeldielen (14 Rillen längs), vorne laufen sie vom Sand zum Haus, breite dunkle Fugen. Im Gang rechts mit den
#             Umkleiden liegen sie quer (Foto "shop-rechte seite-innen").
#   Vordächer: je zehn glatte, graue Bretter in Gefällerichtung, Maserung und Äste statt gefräster Rillen, vorne eine Leiste,
#             über den Fenstern geschlossene Wangen. Vorher Reet.
#   Wände:    glatte Flächen, keine einzelnen Bretter im Netz (Vorgabe des Nutzers). Vordere Bretter mit Abstand, dahinter je ein Brett,
#             das die Lücke schließt (vom Nutzer anhand einer Zeichnung bestätigt), stecken im Bild shop_wand; die Tiefe machen
#             Normal- und Heightmap aus build_relief.py (nur Strand-Modus am Desktop).
#   Böden:    boeden() legt dieselben Riffeldielen auf T1 (Hütte, Treppe, Startdock), T2 (Starthaus, Holzsteg), alle Bänke dort, die Mülltonnen, das Trittbrett
#             und außen um den T1-Ankerblock. Einzeln aufrufen, nicht in alles(): os.environ["WAKEPORT_ROOT"] = Projektordner, dann boeden().
#             Nach build_t1.bauen() wieder nötig (dort entstehen die alten Bretter mit Schlitzen).
#
# Im offenen Master: Text mit exec laden (__name__ nicht "__main__"), dann alles(). Terrasse und Vordächer werden neu gebaut, bei den
# Wänden nur die Flächen ersetzt (Türen, Fenster, Schilder bleiben). Beliebig oft ausführbar, die Lage der Objekte bleibt.
# Hauskoordinaten wie in build_terrasse.py: u = nach rechts, w = nach hinten, z = Höhe über der Terrasse.
# Die Fugen der Terrasse stecken im Bild (mit Relief im Strand-Modus): als echte Schlitze gaben sie im Spiel Schattenmuster.
import math
import os
import random

import bpy
import numpy as np
from mathutils import Matrix, Vector

DREH = math.radians(-14.0)
WELT = Matrix(((math.sin(DREH), math.cos(DREH), 0, 29.36), (-math.cos(DREH), math.sin(DREH), 0, -20.16), (0, 0, 1, 4.78), (0, 0, 0, 1)))
U, Q, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))

PX, FELD = 1024, 128                      # Bild: acht Bretter nebeneinander, Faser senkrecht
DIELEN, DACH = range(0, 5), range(5, 8)   # Felder: Terrasse, Vordach
DIELE, DIELE_LANG = 0.148, 3.6            # m: Breite samt Fuge, Länge je Bildhöhe
FUGE = 0.013
RILLEN = 14
BRETT, BRETT_LANG = 0.2, 1.6              # Vordachbrett: Breite, Länge je Bildhöhe
DECKS = ((0, 9.5, -3.55, 0, "w"), (7.5, 9.62, 0, 7.6, "u"))              # u0, u1, w0, w1, Laufrichtung
DAECHER = ((.42, 2.48, True), (2.85, 4.85, False), (5.18, 7.22, True))   # u0, u1, Wangen
OBEN, UNTEN, TIEF = 2.66, 2.16, 0.66


WAND_B, WAND_H = 2048, 1024               # Bild shop_wand: acht vordere und acht hintere Bretter, 2,16 x 2,16 m
RASTER, DICK = 0.27, 0.029                # m: Abstand der vorderen Bretter; so weit stehen sie vor den hinteren
# Objekt, Anfang (unten links von außen gesehen), Richtung nach rechts, Länge, unten, oben am Anfang, oben am Ende,
# Öffnungen (von, bis, unten, oben)
WAENDE = (
    ("Erdgeschoss", (0, 0), U, 7.5, -.45, 3.22, 3.22, ((.42, 2.28, .88, 1.9), (5.4, 7.18, .88, 1.9), (3.34, 4.22, -.45, 2.07))),
    ("Erdgeschoss", (0, 3.6), -Q, 3.6, -.45, 3.22, 3.22, ()),
    ("Erdgeschoss", (7.5, 0), Q, 7.2, -1.7, 3.22, 3.22, ()),
    ("Erdgeschoss", (7.5, 7.2), -U, 7.5, -1.7, 3.22, 3.22, ((4.74, 7.16, .03, 2.3),)),     # hinten zum Lager (build_dach.py OEFFNUNG)
    ("Aufbau", (1.26, 2.2), U, 6.158, 5.21, 5.8765, 5.8765, ()),
    ("Aufbau", (1.26, 4.738), -Q, 2.538, 5.21, 5.4857, 5.9045, ()),
    ("Aufbau", (7.418, 2.2), Q, 2.538, 5.21, 5.9045, 5.4857, ()),
    ("Reihe_links", (-14.4, 3.6), U, 14.4, -.85, 3.13, 3.13, ((9.8, 11.56, 1.02, 2.0),)),
    ("Reihe_links", (-14.4, 6.2), -Q, 2.6, -1.7, 3.13, 3.13, ()),
    ("Reihe_links", (0, 6.2), -U, 14.4, -1.7, 2.97, 2.97, ()),
    ("Lagercontainer", (9.72, 2.0), U, 4.93, -.55, 2.92, 2.92, ((.78, 1.96, -.55, 2.42),)),
    ("Lagercontainer", (14.65, 2.0), Q, 7.4, -.95, 2.92, 2.92, ()),
    ("Lagercontainer", (9.72, 9.4), -Q, 7.4, -.95, 2.92, 2.92, ()),
    ("Lagercontainer", (14.65, 9.4), -U, 4.93, -.95, 2.92, 2.92, ()),       # hinten gleich build_dach.py UMKLEIDE
)


# ---------------------------------------------------------------- Bild

def rauschen(h, w, sy, sx, seed):
    """Weiches Rauschen, kachelt; sy, sx = Größe der Flecken in Pixeln."""
    f = np.fft.rfft2(np.random.default_rng(seed).normal(0, 1, (h, w)))
    ky, kx = np.fft.fftfreq(h)[:, None], np.fft.rfftfreq(w)[None]
    o = np.fft.irfft2(f * np.exp(-((ky * sy) ** 2 + (kx * sx) ** 2) * 9), s=(h, w))
    return (o - o.mean()) / o.std()


def diele(k):
    """Riffeldiele mit halber Fuge an jeder Seite."""
    rng = np.random.default_rng(40 + k)
    x = np.arange(FELD) + .5
    rand = FUGE / DIELE * FELD / 2 + rauschen(PX, FELD, 260, 400, 60 + k)[:, :1] * .5           # Kante nicht ganz gerade
    t = (x[None] - rand) / (FELD - 2 * rand)                                                 # 0..1 über das Brett
    welle = .5 + .5 * np.cos(t * math.tau * RILLEN)                                          # 1 = Rille
    rille = np.clip((welle - .42) / .4, 0, 1)
    a = np.array([(139, 134, 128), (129, 125, 120), (146, 141, 134), (135, 128, 120), (125, 122, 118)][k], float) / 255
    hell = 1 + .05 * rauschen(PX, FELD, 90, 1.2, 70 + k) + .05 * rauschen(PX, FELD, 60, 40, 80 + k) + .03 * rng.normal(0, 1, (PX, FELD))
    hell *= 1 - .52 * rille * (1 + .12 * rauschen(PX, FELD, 50, 3, 90 + k))
    # kurze Risse und Späne auf den Stegen
    for _ in range(16):
        i, cy, l = rng.integers(0, RILLEN), rng.uniform(0, PX), rng.uniform(3, 16)
        cx = rand.mean() + (i + .5) / RILLEN * (FELD - 2 * rand.mean())
        d = np.hypot((x[None] - cx) / 2.0, ((np.arange(PX)[:, None] - cy + PX / 2) % PX - PX / 2) / l)
        hell *= 1 - .3 * np.exp(-d ** 2)
    c = a * hell[..., None]
    # helle Laufspur aus Sandstaub, sitzt auch in den Rillen
    sand = np.clip(rauschen(PX, FELD, 120, 50, 95 + k) - 1.1, 0, 1)[..., None] * .25
    c = c * (1 - sand) + np.array((.60, .54, .45)) * sand
    # Fuge: dunkel, ab und zu Moos und Krümel; die Brettkante ist gerundet
    d = np.minimum(x[None] - rand, FELD - rand - x[None])
    c *= (1 - .45 * np.clip(1 - d / 3.0, 0, 1))[..., None]
    moos = np.clip(rauschen(PX, FELD, 14, 14, 110 + k) - 1.3, 0, 1)[..., None]
    tief = np.array((.055, .050, .045)) * (1 - moos) + np.array((.16, .17, .08)) * moos
    f = np.clip(.5 - d, 0, 1)[..., None]
    return c * (1 - f) + tief * f


def brett(k, farbe=None, laenge=1.0, zeichnung=.19, aeste_n=5, b=FELD, ast=1.0):
    """Glattes, verwittertes Fichtenbrett: Jahresringe eines Stamms, längs aufgeschnitten, um Äste herumgezogen.
    b = Breite in Pixeln, laenge = so viel gröber ist das Bild längs als quer (sonst würden Äste zu Strichen)"""
    rng = np.random.default_rng(140 + k)
    yy, xx = np.mgrid[0:PX, 0:b].astype(float)
    mitte = b * (.5 + rng.uniform(-.22, .22)) + 10 * rauschen(PX, b, 500, 900, 150 + k)
    tief = 26 + 16 * rauschen(PX, b, 330, 900, 160 + k)               # so weit liegt das Mark unter der Schnittfläche
    r = np.hypot(xx - mitte, tief)
    aeste = np.ones((PX, b))
    for i in range(aeste_n):
        cx, cy = rng.uniform(20, b - 20), (i + rng.uniform(.15, .85)) * PX / aeste_n
        g = rng.uniform(4.5, 8.5) * ast
        dy = ((yy - cy + PX / 2) % PX - PX / 2) * laenge
        d = np.hypot((xx - cx) / g, dy / (g * 1.15))
        r += g * 2.4 * np.exp(-(np.hypot((xx - cx) / 2.6, dy / 5.0) / g) ** 2)      # Ringe weichen dem Ast aus
        aeste *= 1 - .50 * np.exp(-d ** 4) - .20 * np.exp(-((d - 1.15) / .2) ** 2)
        aeste *= 1 - .10 * np.exp(-(np.hypot((xx - cx) / 1.6, dy / 4) / g) ** 2)
    r += 1.1 * rauschen(PX, b, 120, 12, 170 + k)
    phase = (r / (5.2 + 1.3 * rauschen(PX, b, 700, 60, 180 + k).clip(-1.5, 1.5))) % 1        # Ringabstand schwankt
    spaet = np.clip((phase - .35) / .5, 0, 1) * np.clip((1 - phase) / .15, 0, 1)                # Spätholz: dunkler Rand
    stark = np.clip(.65 + .35 * rauschen(PX, b, 200, 40, 190 + k), .15, 1.2)                 # mal kräftig, mal kaum
    a = np.array(farbe or [(150, 154, 157), (143, 147, 151), (155, 157, 157)][k], float) / 255
    hell = 1 - zeichnung * spaet * stark + .035 * rauschen(PX, b, 60, .9, 200 + k) + .045 * rauschen(PX, b, 130, 50, 210 + k)
    riss = np.clip(rauschen(PX, b, 90, 1.1, 220 + k) - 2.3, 0, 1)                            # feine Trockenrisse
    c = a * (hell * aeste * (1 - .6 * riss))[..., None]
    warm = (1 - aeste)[..., None] * np.array((.10, .03, -.04))
    d = np.minimum(xx, b - 1 - xx)
    return (c + warm) * (1 - .22 * np.exp(-d / 1.6))[..., None]


def kanten(i):
    """Linke und rechte Kante des i-ten vorderen Bretts in Pixeln. Gleich in build_relief.py (Tiefe), immer in beiden ändern."""
    m, h = 128 + round(4 * math.sin(i * 2.4)), 73 + round(4 * math.sin(i * 1.7 + 1))
    return 256 * i + m - h, 256 * i + m + h


def wand():
    toene = [(139, 131, 123), (124, 117, 110), (147, 142, 135), (133, 122, 110), (118, 114, 110), (142, 133, 122), (129, 124, 118), (136, 127, 117)]
    a = np.zeros((WAND_H, WAND_B, 3))

    def holz(k, ton, b):
        c = brett(20 + k, ton, 2.0, .15, 3 + k % 2, b, 1.4)
        # senkrechte Streifen, wo Regen abgelaufen ist
        return c * (1 - .09 * np.clip(rauschen(WAND_H, b, 420, 9, 400 + k), -.6, 1.5) + .04 * rauschen(WAND_H, b, 260, 50, 420 + k))[..., None]
    for i in range(8):                                   # hinten, im Schatten der vorderen: an deren Kanten am dunkelsten
        l, r = kanten(i)[1], kanten((i + 1) % 8)[0] + (WAND_B if i == 7 else 0)
        c = holz(8 + i, toene[(i * 3 + 5) % 8], r - l + 40)[:, 20:-20]
        x = np.arange(r - l) + .5
        a[:, np.arange(l, r) % WAND_B] = c * (.84 - .40 * np.exp(-x / 9) - .34 * np.exp(-(r - l - x) / 7))[None, :, None]
    for i in range(8):                                   # vorne
        l, r = kanten(i)
        a[:, l:r] = holz(i, toene[i], r - l)
    return a


def bild(name, a):
    h, b = a.shape[:2]
    im = bpy.data.images.get(name) or bpy.data.images.new(name, b, h)
    o = np.ones((h, b, 4), np.float32)
    o[..., :3] = np.clip(a, 0, 1)
    im.pixels.foreach_set(o[::-1].ravel())
    im.update()
    im.pack()
    return im


def material(name, im):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    aus, p, n = (t.nodes.new("ShaderNode" + x) for x in ("OutputMaterial", "BsdfPrincipled", "TexImage"))
    p.inputs["Roughness"].default_value = .88
    n.image = im
    t.links.new(n.outputs[0], p.inputs["Base Color"])
    t.links.new(p.outputs[0], aus.inputs[0])
    return m


# ---------------------------------------------------------------- Netze

class Netz:
    def __init__(self, seed):
        self.v, self.f, self.uv, self.m, self.rnd = [], [], [], [], random.Random(seed)

    def quad(self, ecken, uv, mat, aussen):
        """aussen = Richtung, in die die Fläche zeigen soll"""
        ecken = [Vector(e) for e in ecken]
        if (ecken[1] - ecken[0]).cross(ecken[2] - ecken[0]).dot(aussen) < 0:
            ecken, uv = ecken[::-1], uv[::-1]
        i = len(self.v)
        self.v += ecken
        self.f.append(list(range(i, i + len(ecken))))
        self.uv += uv
        self.m.append(mat)

    def balken(self, mitte, laengs, quer, dick, L, B, D, felder, ohne=""):
        """Brett mit Faser längs. felder = Spalten in shop_dielen (Material ShopN_Holz) oder DACH (ShopN_Riffel)."""
        c, l, q, d = Vector(mitte), laengs * (L / 2), quer * (B / 2), dick * (D / 2)
        k, o, neu = self.rnd.choice(felder), self.rnd.random(), felder is DACH
        spiegel = self.rnd.random() < .5
        n, breit, lang = (8, BRETT, BRETT_LANG) if neu else (16, .15, 3.4)

        def feld(b, la):
            a0, a1 = (k + .02) / n, (k + .02 + .96 * min(1, max(.1, b / breit))) / n
            if spiegel:
                a0, a1 = a1, a0
            return [(a0, o), (a0, o + la / lang), (a1, o + la / lang), (a1, o)]
        for m, a, b, la, lb, typ in ((c + d, l, q, L, B, "v"), (c - d, l, q, L, B, "r"), (c + q, l, d, L, D, "s"), (c - q, l, d, L, D, "s"),
                                     (c + l, q, d, .04, D, "e"), (c - l, q, d, .04, D, "e")):
            if typ in ohne:
                continue
            self.quad((m - a - b, m + a - b, m + a + b, m - a + b), feld(lb, la), "ShopN_Riffel" if neu else "ShopN_Holz", m - c)

    def einsetzen(self, name):
        me = bpy.data.meshes.new(name)
        me.from_pydata([WELT @ v for v in self.v], [], self.f)
        me.uv_layers.new(name="UVMap").data.foreach_set("uv", [c for e in self.uv for c in e])
        namen = list(dict.fromkeys(self.m))
        for n in namen:
            me.materials.append(bpy.data.materials[n])
        me.polygons.foreach_set("material_index", [namen.index(n) for n in self.m])
        me.update()
        ob = bpy.data.objects[name]
        alt, ob.data = ob.data, me
        if not alt.users:
            bpy.data.meshes.remove(alt)
        me.name = name
        return ob


GRAU, BRAUN, DUNKEL, RAHMEN = range(0, 6), range(6, 10), range(10, 14), range(14, 16)      # Spalten in shop_dielen


def terrasse():
    n = Netz(11)
    for u0, u1, w0, w1, lauf in DECKS:
        breite, lang = (u1 - u0, w1 - w0) if lauf == "w" else (w1 - w0, u1 - u0)
        anzahl, zuletzt = round(breite / DIELE), None
        for i in range(anzahl):
            k = n.rnd.choice([x for x in DIELEN if x != zuletzt])
            zuletzt, o = k, n.rnd.random()
            a, b, h = i * breite / anzahl, (i + 1) * breite / anzahl, lang / DIELE_LANG
            uv = [(k / 8, o), ((k + 1) / 8, o), ((k + 1) / 8, o + h), (k / 8, o + h)]
            if n.rnd.random() < .5:
                uv = [uv[1], uv[0], uv[3], uv[2]]
            if lauf == "w":
                e = ((u0 + a, w0, 0), (u0 + b, w0, 0), (u0 + b, w1, 0), (u0 + a, w1, 0))
            else:
                e = ((u0, w0 + a, 0), (u0, w0 + b, 0), (u1, w0 + b, 0), (u1, w0 + a, 0))
            n.quad(e, uv, "ShopN_Riffel", Z)
        # Randbretter bis in den Sand
        for (a, b), aussen in ((((u0 - .03, w0), (u1 + .03, w0)), -Q), (((u0, w0), (u0, w1)), -U), (((u1, w0), (u1, w1)), U)):
            a, b = Vector((*a, 0)), Vector((*b, 0))
            r = (b - a).normalized()
            for z, h in ((-.0735, .143), (-.448, .60)):      # oben die Stirnleiste, darunter das Feld bis zum Boden
                n.balken((a + b) / 2 + aussen * .0175 + Z * z, r, Z, aussen, (b - a).length, h, .035, RAHMEN, ohne="r")
    return n.einsetzen("Terrasse")


def vordaecher():
    n = Netz(23)
    ab = Vector((0, -TIEF, UNTEN - OBEN))
    lang, ab = ab.length, ab.normalized()
    hoch = U.cross(-ab)                                      # aus der Dachfläche nach oben
    for u0, u1, wangen in DAECHER:
        breite = u1 - u0
        m = Vector(((u0 + u1) / 2, -TIEF / 2, (OBEN + UNTEN) / 2))
        # dunkle Lage unter den Fugen, darunter Latten und Streben wie bisher
        n.balken(m - hoch * .004 + ab * .02, ab, U, hoch, lang - .05, breite - .01, .008, DUNKEL)
        zahl = 10
        b = breite / zahl
        for i in range(zahl):
            fuge = n.rnd.uniform(.004, .009)
            vor = n.rnd.uniform(-.002, .004)                 # Bretter enden nicht genau auf einer Linie; oben stoßen sie vor die Wand
            n.balken(Vector((u0 + (i + .5) * b, m.y, m.z)) + ab * (vor + .025)
                     + hoch * (.011 + n.rnd.uniform(-.001, .002)), ab, U, hoch, lang - .03, b - fuge, .022, DACH)
        # Leiste vorne unter den Brettenden
        n.balken((m.x, -TIEF - .012, UNTEN - .022), U, Z, -Q, breite + .06, .05, .028, GRAU)
        n.balken((m.x, -TIEF + .075, UNTEN - .06), U, Z, -Q, breite - .06, .08, .05, BRAUN)
        n.balken((m.x, -.025, UNTEN - .07), U, Z, -Q, breite - .06, .10, .05, BRAUN)
        for seite, s in ((u0, -1), (u1, 1)):
            u = seite - s * .05
            n.balken((u, -TIEF / 2 + .02, UNTEN - .07), Q, Z, U * s, TIEF - .11, .06, .05, BRAUN)
            n.balken(Vector((u, m.y, m.z)) - hoch * .035, ab, U, hoch, lang - .06, .05, .05, BRAUN)
            if not wangen:
                continue
            # Wange: fünf stehende Bretter, oben nach der Dachneigung geschnitten
            for j in range(5):
                w0, w1 = -TIEF * j / 5 - .002, -TIEF * (j + 1) / 5 + .002
                k, o = n.rnd.choice(BRAUN), n.rnd.random()
                z = lambda w: OBEN + (UNTEN - OBEN) * (-w / TIEF) - .006
                zu = UNTEN - .10
                a0, a1 = (k + .04) / 16, (k + .88) / 16
                for lage, aus in ((0, U * s), (-.02, U * -s)):
                    x = seite + s * (.002 + lage)
                    n.quad(((x, w0, zu), (x, w1, zu), (x, w1, z(w1)), (x, w0, z(w0))),
                           [(a0, o), (a1, o), (a1, o + (z(w1) - zu) / 3.4), (a0, o + (z(w0) - zu) / 3.4)], "ShopN_Holz", aus)
    return n.einsetzen("Vordaecher")


def wandflaeche(n, start, r, L, z0, oben0, oben1, offen):
    """Eine Wand als glatte Fläche in der Ebene der vorderen Bretter, um die Öffnungen herum zerlegt. Die Teilung geht über die Länge auf."""
    p0, aussen = Vector((*start, 0)), r.cross(Z)
    kachel = RASTER * 8
    dehn = max(1, round(L / RASTER)) * RASTER / L
    du, dv = n.rnd.randrange(8) / 8, n.rnd.random()      # jede Wand beginnt an einer anderen Stelle des Bilds
    oben = lambda s: oben0 + (oben1 - oben0) * s / L
    P = lambda s, z, v=DICK: p0 + r * s + Z * z + aussen * v
    uv = lambda s, z: (du + s * dehn / kachel, dv + z / kachel)

    def teil(a, b, u, h):
        ha, hb = (oben(a), oben(b)) if h is None else (h, h)
        n.quad((P(a, u), P(b, u), P(b, hb), P(a, ha)), [uv(a, u), uv(b, u), uv(b, hb), uv(a, ha)], "ShopN_Wand", aussen)
    s = -DICK                                            # an den Hausecken treffen sich die Flächen
    for oa, ob, za, zb in sorted(offen):
        teil(s, oa, z0, None)
        if za > z0:
            teil(oa, ob, z0, za)
        teil(oa, ob, zb, None)
        # Laibung, sonst sähe man schräg zwischen Wand und Rahmen durch
        m = (oa + ob) / 2
        for (a, u), (b, h) in (((oa, za), (oa, zb)), ((ob, za), (ob, zb)), ((oa, zb), (ob, zb)), ((oa, za), (ob, za))):
            mitte = P(m, (za + zb) / 2, 0) - P((a + b) / 2, (u + h) / 2, 0)
            n.quad((P(a, u, 0), P(b, h, 0), P(b, h), P(a, u)), [uv(a, u), uv(b, h), uv(b + .01, h + .01), uv(a + .01, u + .01)], "ShopN_Wand", mitte)
        s = ob
    teil(s, L + DICK, z0, None)


def wand_weg(bm, name):
    """Entfernt die bisherigen Wandbretter: alles in der Wandebene bzw. bis DICK davor, dazu frühere Läufe dieses Skripts."""
    inv = WELT.inverted()
    me = bpy.data.objects[name].data
    holz = [i for i, m in enumerate(me.materials) if m.name == "ShopN_Holz"]
    wand = [i for i, m in enumerate(me.materials) if m.name == "ShopN_Wand"]
    weg = []
    for f in bm.faces:
        if f.material_index in wand:
            weg.append(f)
        elif f.material_index in holz and not wand:
            P = [inv @ v.co for v in f.verts]
            for obj, start, r, L, z0, o0, o1, _offen in WAENDE:
                if obj != name:
                    continue
                n, p0 = r.cross(Z), Vector((*start, 0))
                if (inv.to_3x3() @ f.normal).dot(n) < -.5:       # Rückseite einer Leiste
                    continue
                if all(min(abs((p - p0).dot(n)), abs((p - p0).dot(n) - DICK)) < .002 and -.01 < (p - p0).dot(r) < L + .01
                       and z0 - .01 < p.z < max(o0, o1) + .01 for p in P):
                    weg.append(f)
                    break
    return weg


def waende():
    import bmesh
    aus = {}
    for name in dict.fromkeys(w[0] for w in WAENDE):
        me = bpy.data.objects[name].data
        bm = bmesh.new()
        bm.from_mesh(me)
        weg = wand_weg(bm, name)
        zahl = len(weg)
        bmesh.ops.delete(bm, geom=weg, context="FACES")
        if "ShopN_Wand" not in me.materials:
            me.materials.append(bpy.data.materials["ShopN_Wand"])
        slot, uv = me.materials.find("ShopN_Wand"), bm.loops.layers.uv.active
        n = Netz(name)
        for w in WAENDE:
            if w[0] == name:
                wandflaeche(n, *w[1:])
        ecken = [bm.verts.new(WELT @ v) for v in n.v]
        k = 0
        for f in n.f:
            g = bm.faces.new([ecken[i] for i in f])
            g.material_index = slot
            for l in g.loops:
                l[uv].uv = n.uv[k]
                k += 1
        bm.to_mesh(me)
        bm.free()
        me.update()
        aus[name] = (zahl, len(n.f))
    return aus


def alles():
    material("ShopN_Riffel", bild("shop_riffel", np.concatenate([diele(k) for k in range(len(DIELEN))] + [brett(k) for k in range(len(DACH))], 1)))
    material("ShopN_Wand", bild("shop_wand", wand()))
    return terrasse(), vordaecher(), waende()


# ---------------------------------------------------------------- Dielen auf anderen Böden

# Objekt, Höhen (lokal), Laufrichtung (0 = x, 1 = y), Material
BOEDEN = (
    ("T1_Huette", (4.0,), 0, "ShopN_Riffel"),
    ("T1_Treppe", (3.72, 1.9) + tuple(3.72 - 1.82 / 9 * i for i in range(1, 9)), 0, "ShopN_Riffel"),
    ("T1_Startdock", (.33, .31), 1, "ShopN_Riffel"),
    ("T1_Startdock", tuple(1.9 - 1.57 / 8 * i for i in range(1, 8)) + tuple(.385 - .005 * i for i in range(7)), 0, "ShopN_Riffel"),
    ("Starthaus_T2", (1.34,), 1, "Strand_Riffel"),
    ("Holzsteg_T2", (.42,), 1, "Strand_Riffel"),
)


def strand_riffel():
    """Dasselbe Bild für die einzelnen Strand-Modelle, als JPG (gemalte Bilder würde der glb-Export als großes PNG schreiben)."""
    name = "strand_gebaeude_shop_riffel"
    im = bpy.data.images.get(name)
    if not im:
        im = bpy.data.images.load(os.path.join(os.environ["WAKEPORT_ROOT"], "assets", "buildings", name + ".jpg"))
        im.name = name
        im.pack()
    return material("Strand_Riffel", im)


def dielen_auf(name, hoehen, lauf, mat):
    """Vorhandene Bodenbretter bekommen die Riffeldielen: die Schlitze gehen zu (die Fugen stecken im Bild), Seiten darin fallen weg."""
    import bmesh
    me = bpy.data.objects[name].data
    if "modell" in me:
        me.name = me["modell"]                           # der Export nennt umgebaute Modelle nach dem Netz: Name im Spiel bleibt
    rnd = random.Random(name + mat)
    if mat not in me.materials:
        me.materials.append(bpy.data.materials[mat])
    slot = me.materials.find(mat)
    holz = [i for i, m in enumerate(me.materials) if "Holz" in m.name or "Riffel" in m.name]
    bm = bmesh.new()
    bm.from_mesh(me)
    uv, quer = bm.loops.layers.uv.active, 1 - lauf
    spanne = lambda f, i: (min(v.co[i] for v in f.verts), max(v.co[i] for v in f.verts))
    oben = [f for f in bm.faces if f.material_index in holz and f.normal.z > .97
            and any(all(abs(v.co.z - h) < .004 for v in f.verts) for h in hoehen)
            and spanne(f, quer)[1] - spanne(f, quer)[0] > .02]
    bretter, offen = [], set(oben)                       # Dreiecke eines Bretts zusammenfassen
    ecken = lambda f: {tuple(round(c, 4) for c in v.co) for v in f.verts}
    while offen:
        b = [offen.pop()]
        for f in b:
            for g in [g for g in offen if len(ecken(f) & ecken(g)) >= 2
                      and all(abs(x - y) < .001 for x, y in zip(spanne(f, quer), spanne(g, quer)))]:
                offen.discard(g)
                b.append(g)
        q, l = ([min(spanne(f, i)[0] for f in b), max(spanne(f, i)[1] for f in b)] for i in (quer, lauf))
        bretter.append({"f": b, "q": q, "l": l, "z": b[0].verts[0].co.z})
    for b in bretter:                                    # Nachbarn: bis zur Mitte des Schlitzes verbreitern
        b["neu"] = list(b["q"])
        for c in bretter:
            if c is b or abs(c["z"] - b["z"]) > .008 or min(b["l"][1], c["l"][1]) - max(b["l"][0], c["l"][0]) < .1:
                continue
            if -.001 < c["q"][0] - b["q"][1] < .03:
                b["neu"][1] = (c["q"][0] + b["q"][1]) / 2
            if -.001 < b["q"][0] - c["q"][1] < .03:
                b["neu"][0] = (b["q"][0] + c["q"][1]) / 2
    weg = []
    for f in bm.faces:                                   # Seiten in den Schlitzen
        if f.material_index in holz and abs(f.normal[quer]) > .99 and spanne(f, 2)[1] - spanne(f, 2)[0] < .05:
            x, z, (l0, l1) = f.verts[0].co[quer], spanne(f, 2)[1], spanne(f, lauf)
            if any(abs(b["z"] - z) < .004 and b["l"][0] - .01 < l0 and l1 < b["l"][1] + .01
                   and any(abs(x - b["q"][i]) < .001 and abs(b["neu"][i] - b["q"][i]) > 1e-5 for i in (0, 1)) for b in bretter):
                weg.append(f)
    bmesh.ops.delete(bm, geom=weg, context="FACES")
    zuletzt = None
    for b in sorted(bretter, key=lambda b: (b["z"], b["q"][0], b["l"][0])):
        (q0, q1), (n0, n1) = b["q"], b["neu"]
        b["f"] = [g for g in bmesh.ops.split(bm, geom=b["f"])["geom"] if isinstance(g, bmesh.types.BMFace)]
        zahl = max(1, round((n1 - n0) / DIELE))          # breite Stufen: mehrere Dielen nebeneinander
        k = rnd.choice([x for x in range(len(DIELEN) + 1 - zahl) if x != zuletzt])
        zuletzt, o, sp = k, rnd.random(), rnd.random() < .5
        for v in {v for f in b["f"] for v in f.verts}:
            v.co[quer] = n0 + (v.co[quer] - q0) * (n1 - n0) / (q1 - q0)
        for f in b["f"]:
            f.material_index = slot
            for e in f.loops:
                s = (e.vert.co[quer] - n0) / (n1 - n0)
                e[uv].uv = ((k + zahl * (1 - s if sp else s)) / 8, o + e.vert.co[lauf] / DIELE_LANG)
    bm.to_mesh(me)
    bm.free()
    me.update()
    return name, len(bretter), len(weg)


def ankerblock():
    """Der T1-Ankerblock bekommt außen statt der Deckelschalung stehende Riffeldielen, je Seite glatt."""
    import bmesh
    me = bpy.data.objects["ankerblock_t1.001"].data
    R, UNT, OBN, INNEN = .80, -.35, 1.35, .77
    if "Strand_Riffel" not in me.materials:
        me.materials.append(bpy.data.materials["Strand_Riffel"])
    slot, rnd = me.materials.find("Strand_Riffel"), random.Random(5)
    bm = bmesh.new()
    bm.from_mesh(me)
    weg = [f for f in bm.faces if all(min(abs(v.co.z - UNT), abs(v.co.z - OBN)) < .002 and max(abs(v.co.x), abs(v.co.y)) < R + .002 for v in f.verts)]
    bmesh.ops.delete(bm, geom=weg, context="FACES")
    uv, zahl = bm.loops.layers.uv.active, round(2 * R / DIELE)

    def flaeche(P, W, n):
        if (P[1] - P[0]).cross(P[2] - P[0]).dot(n) < 0:
            P, W = P[::-1], W[::-1]
        f = bm.faces.new([bm.verts.new(p) for p in P])
        f.material_index = slot
        for l, w in zip(f.loops, W):
            l[uv].uv = w
    for n in (U, -U, Q, -Q):
        r, k = n.cross(Z), None
        for i in range(zahl):
            k = rnd.choice([x for x in DIELEN if x != k])
            o, a, b = rnd.random(), -R + 2 * R * i / zahl, -R + 2 * R * (i + 1) / zahl
            v = o + (OBN - UNT) / DIELE_LANG
            flaeche([n * R + r * a + Z * UNT, n * R + r * b + Z * UNT, n * R + r * b + Z * OBN, n * R + r * a + Z * OBN],
                    [(k / 8, o), ((k + 1) / 8, o), ((k + 1) / 8, v), (k / 8, v)], n)
        # Oberkante der Dielen bis unter den Beton
        flaeche([n * R - r * R + Z * OBN, n * R + r * R + Z * OBN, n * INNEN + r * INNEN + Z * OBN, n * INNEN - r * INNEN + Z * OBN],
                [(.02, 0), (.02, .4), (.03, .4), (.03, 0)], Z)
    bm.to_mesh(me)
    bm.free()
    me.update()
    return "ankerblock_t1.001", 4 * zahl, len(weg)


# Sitzbänke (innen und außen) und Stufen: Objekt, Höhen (lokal), Material. Bei T2 liegt der kleine Ecktisch 5 mm höher
PLATTEN = (
    ("T1_Huette", (4.4775,), "ShopN_Riffel"),
    ("T1_Treppe", tuple(3.72 - 1.82 / 9 * i for i in range(1, 9)), "ShopN_Riffel"),
    ("Starthaus_T2", (1.78, 1.785, 1.54, 1.74), "Strand_Riffel"),
)


def platten(name, hoehen, mat):
    """Bänke und Stufen: aus nebeneinander liegenden Brettern wird ein einziger glatter Körper, die Dielen stecken nur im Bild."""
    import bmesh
    me = bpy.data.objects[name].data
    rnd = random.Random(name + "bank")
    if mat not in me.materials:
        me.materials.append(bpy.data.materials[mat])
    slot = me.materials.find(mat)
    holz = [i for i, m in enumerate(me.materials) if "Holz" in m.name or "Riffel" in m.name]
    bm = bmesh.new()
    bm.from_mesh(me)
    uv = bm.loops.layers.uv.active
    spanne = lambda f, r: (min(v.co.dot(r) for v in f.verts), max(v.co.dot(r) for v in f.verts))
    bretter = []
    for f in bm.faces:
        if f.material_index not in holz or f.normal.z < .97 or len(f.verts) != 4 or not any(all(abs(v.co.z - h) < .004 for v in f.verts) for h in hoehen):
            continue
        k = max(f.edges, key=lambda e: e.calc_length())
        l = (k.verts[1].co - k.verts[0].co).normalized()
        if l.x + l.y * .01 < 0:
            l = -l
        q = Z.cross(l)
        a, b = spanne(f, q), spanne(f, l)
        if a[1] - a[0] > .12:
            bretter.append({"f": f, "r": l, "qr": q, "q": a, "l": b, "z": f.verts[0].co.z})
    gruppen, offen = [], list(bretter)
    while offen:                                         # parallele Bretter dicht nebeneinander gehören zusammen
        g = [offen.pop(0)]
        for b in g:
            for c in [c for c in offen if c["r"].dot(b["r"]) > .9999 and abs(c["z"] - b["z"]) < .003
                      and min(b["l"][1], c["l"][1]) - max(b["l"][0], c["l"][0]) > .5
                      and max(c["q"][0] - b["q"][1], b["q"][0] - c["q"][1]) < .02]:
                offen.remove(c)
                g.append(c)
        gruppen.append(g)
    zuletzt, fertig = None, 0
    for g in gruppen:
        r, qr, z = g[0]["r"], g[0]["qr"], g[0]["z"]
        (q0, q1), (l0, l1) = ((min(b[i][0] for b in g), max(b[i][1] for b in g)) for i in ("q", "l"))
        if len(g) == 1 and g[0]["f"].material_index == slot:
            continue                                     # schon ein Körper
        drin = lambda f: spanne(f, qr)[0] > q0 - .003 and spanne(f, qr)[1] < q1 + .003 and spanne(f, r)[0] > l0 - .003 and spanne(f, r)[1] < l1 + .003
        seiten = [f for f in bm.faces if f.material_index in holz and abs(f.normal.z) < .1 and abs(spanne(f, Z)[1] - z) < .003
                  and z - spanne(f, Z)[0] < .09 and max(abs(f.normal.dot(r)), abs(f.normal.dot(qr))) > .999 and drin(f)]
        u = min(spanne(f, Z)[0] for f in seiten)
        unten = [f for f in bm.faces if f.material_index in holz and f.normal.z < -.97 and abs(f.verts[0].co.z - u) < .002 and drin(f)
                 and max(abs((e.verts[1].co - e.verts[0].co).normalized().dot(r)) for e in f.edges) > .9999]
        da = lambda n, w: any(f.normal.dot(n) > .99 and abs(f.verts[0].co.dot(n) - w) < .003 for f in seiten)
        p = lambda a, b, c: qr * a + r * b + Z * c
        flaechen = [(Z, [(q0, l0, z), (q1, l0, z), (q1, l1, z), (q0, l1, z)], "oben")]
        for n, w, ecke in ((qr, q1, ((q1, l0), (q1, l1))), (-qr, -q0, ((q0, l0), (q0, l1))), (r, l1, ((q0, l1), (q1, l1))), (-r, -l0, ((q0, l0), (q1, l0)))):
            if da(n, w):
                flaechen.append((n, [(*ecke[0], u), (*ecke[1], u), (*ecke[1], z), (*ecke[0], z)], "kante"))
        if unten:
            flaechen.append((-Z, [(q0, l0, u), (q1, l0, u), (q1, l1, u), (q0, l1, u)], "unten"))
        alt = unten[0].material_index if unten else slot
        zahl = min(len(DIELEN), max(1, round((q1 - q0) / DIELE)))
        k = rnd.choice([x for x in range(len(DIELEN) + 1 - zahl) if x != zuletzt] or [0])
        zuletzt, o = k, rnd.random()
        bmesh.ops.delete(bm, geom=list({*seiten, *unten, *(b["f"] for b in g)}), context="FACES")
        for n, ecken, art in flaechen:
            f = bm.faces.new([bm.verts.new(p(*e)) for e in ecken])
            f.normal_update()
            if f.normal.dot(n) < 0:
                f.normal_flip()
            f.material_index = alt if art == "unten" else slot
            for e in f.loops:
                c = e.vert.co
                if art == "kante":                       # schmale Kanten: ein gleich breiter Streifen aus der Diele
                    e[uv].uv = ((k + .3 + (z - c.z) / DIELE) / 8, o + (c.dot(r) + c.dot(qr)) / DIELE_LANG)
                else:
                    e[uv].uv = ((k + zahl * (c.dot(qr) - q0) / (q1 - q0)) / 8, o + c.dot(r) / DIELE_LANG)
        fertig += 1
    bm.to_mesh(me)
    bm.free()
    me.update()
    return name + " Bänke/Stufen", fertig, "aus", len(bretter)


def muelltonnen():
    """Mülltonnen außen: vier liegende Riffeldielen je Seite. Alle Tonnen teilen ein Netz, dazu die Vorlage der Setz-Leiste."""
    netze = {o.data for o in bpy.data.objects if o.type == "MESH" and o.data.get("modell") == "muelltonne_holz"}
    aus = []
    for me in netze:
        if "Strand_Riffel" not in me.materials:
            me.materials.append(bpy.data.materials["Strand_Riffel"])
        slot, n = me.materials.find("Strand_Riffel"), 0
        uv = me.uv_layers.active.data
        for f in me.polygons:
            if abs(f.normal.z) > .1 or f.center.dot(f.normal) < .285 or max(me.vertices[i].co.z for i in f.vertices) > .59:
                continue
            quer = f.normal.cross(Z)
            seite = round(math.degrees(math.atan2(f.normal.y, f.normal.x)) / 90) % 4
            f.material_index = slot
            for l in f.loop_indices:                     # Diele 0 steckt im Boden, 1 bis 4 sind zu sehen
                co = me.vertices[me.loops[l].vertex_index].co
                uv[l].uv = ((1 + co.z / .145) / 8, seite * .23 + co.dot(quer) / DIELE_LANG)
            n += 1
        me.update()
        aus.append((me.name, n))
    return "Mülltonnen", aus


def trittbrett():
    """Loses, leicht schräges Trittbrett an T2: ein glatter Körper mit sieben Dielen im Bild; die Gummimatte darauf bleibt."""
    import bmesh
    me = bpy.data.objects["Trittbrett_T2"].data
    me.name = me.get("modell", me.name)                  # Name im Spiel bleibt
    me.materials[0] = bpy.data.materials["Strand_Riffel"]
    bm = bmesh.new()
    bm.from_mesh(me)
    uv = bm.loops.layers.uv.active
    alt = [f for f in bm.faces if f.material_index == 0]
    oben = [f for f in alt if f.normal.z > .9]
    x0 = sum(min(v.co.x for v in f.verts) for f in oben) / len(oben)
    x1 = sum(max(v.co.x for v in f.verts) for f in oben) / len(oben)
    y0, y1 = min(v.co.y for f in oben for v in f.verts), max(v.co.y for f in oben for v in f.verts)
    n, c = oben[0].normal.copy(), sum((f.calc_center_median() for f in oben), Vector()) / len(oben)
    hoch = lambda x: c.z - n.x / n.z * (x - c.x)
    dick, ym = Z * -.034, y0 + (y1 - y0) * 4 / 7
    bmesh.ops.delete(bm, geom=alt, context="FACES")
    p = {(i, j): Vector((x, y, hoch(x))) for i, x in enumerate((x0, x1)) for j, y in enumerate((y0, ym, y1))}
    flaechen = [(n, [p[0, 0], p[1, 0], p[1, 1], p[0, 1]], 1, 4), (n, [p[0, 1], p[1, 1], p[1, 2], p[0, 2]], 0, 3)]
    flaechen.append((-n, [p[0, 0] + dick, p[1, 0] + dick, p[1, 2] + dick, p[0, 2] + dick], 0, 5))
    for r, a, b in ((Vector((0, -1, 0)), p[0, 0], p[1, 0]), (Vector((0, 1, 0)), p[0, 2], p[1, 2]), (Vector((-1, 0, 0)), p[0, 0], p[0, 2]), (Vector((1, 0, 0)), p[1, 0], p[1, 2])):
        flaechen.append((r, [a, b, b + dick, a + dick], 2, 0))
    for r, ecken, k, zahl in flaechen:
        f = bm.faces.new([bm.verts.new(e) for e in ecken])
        f.normal_update()
        if f.normal.dot(r) < 0:
            f.normal_flip()
        f.material_index = 0
        a0, a1 = min(e.y for e in ecken), max(e.y for e in ecken)
        for e in f.loops:
            v = e.vert.co
            quer = zahl * (v.y - a0) / (a1 - a0) if zahl else .3 + (hoch(v.x) - v.z) / DIELE
            e[uv].uv = ((k + quer) / 8, k * .31 + (v.x if zahl else v.x + v.y) / DIELE_LANG)
    bm.to_mesh(me)
    bm.free()
    me.update()
    return "Trittbrett", len(alt), len(flaechen), [round(x, 3) for x in (x0, x1, y0, y1)]


def ueberlappung(name, hoehen, mat):
    """Wo sich zwei Bänke im Eck auf gleicher Höhe überlagern, liegt eine 3 mm tiefer (sonst flimmern beide Flächen durcheinander)."""
    me = bpy.data.objects[name].data
    slot, oben = me.materials.find(mat), []
    for f in me.polygons:
        P = [me.vertices[i].co.copy() for i in f.vertices]
        if f.material_index == slot and f.normal.z > .97 and len(P) == 4 and any(abs(P[0].z - h) < .004 for h in hoehen):
            a, b = P[1] - P[0], P[3] - P[0]
            oben.append((P, a, b, max(a.length, b.length)))
    innen = lambda p, o: all(.005 < (p - o[0][0]).dot(k.normalized()) < k.length - .005 for k in o[1:3])
    raster = lambda o: (o[0][0] + o[1] * i / 60 + o[2] * j / 60 for i in range(61) for j in range(61))
    tiefer = []
    for i, o in enumerate(oben):
        for c in oben[i + 1:]:
            if abs(o[0][0].z - c[0][0].z) < .001 and any(innen(p, c) for p in raster(o)):
                w = max((o, c), key=lambda x: x[3])
                if w not in tiefer:
                    tiefer.append(w)
    for w in tiefer:
        for v in me.vertices:
            if any((v.co - p).length < .0005 for p in w[0]):
                v.co.z -= .003
    me.update()
    return name, "Überlappungen", len(tiefer)


def lose_kanten():
    """Kanten und Punkte ohne Fläche entfernen (Reste gelöschter Seiten: in Blender als orangene Linien zu sehen)."""
    import bmesh
    aus = []
    for name in sorted({b[0] for b in BOEDEN} | {p[0] for p in PLATTEN} | {"ankerblock_t1.001"}):
        me = bpy.data.objects[name].data
        bm = bmesh.new()
        bm.from_mesh(me)
        k = [e for e in bm.edges if not e.link_faces]
        bmesh.ops.delete(bm, geom=k, context="EDGES")
        v = [v for v in bm.verts if not v.link_faces]
        bmesh.ops.delete(bm, geom=v, context="VERTS")
        if k or v:
            bm.to_mesh(me)
            me.update()
        bm.free()
        aus.append((name, len(k), len(v)))
    return aus


def boeden():
    strand_riffel()
    return [dielen_auf(*b) for b in BOEDEN] + [ankerblock()] + [platten(*p) for p in PLATTEN] + [muelltonnen()] + [trittbrett()] + [ueberlappung(*p) for p in PLATTEN] + lose_kanten()
