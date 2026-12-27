# Baut den Startbereich von Terminal 1 (Collection Lounge_T1_Neu) im Blender-Master neu: Hütte mit Veranda, Holzbox, Podest,
# Treppe zum Wasser und Startdock. Im offenen Master ausführen: os.environ["WAKEPORT_ROOT"] = Projektordner, dann
# exec(compile(...)) mit __name__ = "t1" und bauen() aufrufen. Danach wie immer tools\export_strand.ps1.
#
# Maße: neun Fotos des Nutzers (Dezember 2026); Grundriss aus beiden Luftbildern (auf ca. 0,4 m), Höhen aus dem neuesten Foto
# zurückgerechnet (Horizont, Türhöhe 2 m). Boden der Hütte 4,0 m: der Sand liegt an der Landseite fast 1 m höher als der Boden.
# Das Startdock liegt genau auf der Steg-Fläche der Fahrphysik (main.gd, 7,0 x 4,4 m, Oberkante Lake.DOCK_T1_Y), NICHT ändern.
# Holz: Bretter-Textur von Shop und T2-Starthaus, Riffeldielen und Folie vom T2-Starthaus, nichts Eigenes.
#
# Baukoordinaten Hütte: a = an der Seekante des Dachs entlang (0 = Dachecke zum Strand, + = Richtung Wald), d = zum Land, h = Höhe
# über dem Wasser. Dock: s = entlang der langen Seite (+ = Richtung Wald), e = zum See, Ursprung Dockmitte.
import math
import os

import bpy
import numpy as np
from mathutils import Matrix, Vector

ROOT = os.environ["WAKEPORT_ROOT"]
_g = {"__name__": "nur_funktionen", "__file__": os.path.join(ROOT, "tools", "strand", "build_starthaus_t2.py")}
exec(compile(open(_g["__file__"], encoding="utf-8").read(), _g["__file__"], "exec"), _g)

HAUS = (29.50, 5.75, math.radians(36.6))            # Dachecke W (Blender x, y), Richtung der Seekante
DOCK = (31.03, 19.68, math.radians(-4.06))          # Mitte und Richtung der langen Seite
F = 4.0                                             # Boden der Hütte
PODEST, ABSATZ, STEG = F - .28, 1.90, .33
DACH = [(0, 0), (6.04, 0), (6.74, 1.08), (4.60, 4.29), (.48, 4.22)]
P1, P2, P3 = (.34, 1.25), (.49, 2.50), (.66, 3.97)  # Pfosten der Strandseite: Tür zwischen P1 und P2
PE, PM, PN = (4.42, 4.02), (5.19, 2.66), (5.95, 1.30)      # Pfosten der Waldseite
SILL = F + .95
WAND = (7.72, .88)                                  # Holzwand vom Pfosten PN zur Holzbox: dahinter Sand, dort endet der Boden
BOX = (7.75, 9.20, -1.50, .95)                      # a0, a1, d0, d1
TREPPE = (6.40, 7.65, -1.75, -4.70)                 # a0, a1, d oben, d unten
STEIL = (1.95, 3.20, -4.06, -2.22)                  # Treppe zum Dock: s0, s1, e oben, e unten

_g["TONE"].update({"wand": (9, 12, 4, 9, 13), "rahmen": (12, 13, 9), "dach": (0, 1, 2, 3, 4), "innen": (6, 9, 7, 12)})
_g["FARBE"].update({"Teppich": ((.018, .072, .060), .95), "Blau": ((.075, .20, .31), .6), "Startsteg": ((1, 1, 1), 1), "Plane": ((.02, .05, .09), .6)})
MATERIAL = {"Holz": "ShopN_Holz", "Schwarz": "ShopN_Schwarz", "Stahl": "ShopN_Stahl", "Weiss": "ShopN_Weiss", "Riffel": "StartT2_Riffel.001",
            "Gummi": "StartT2_Gummi.001", "Folie": "StartT2_Folie.002", "Startsteg": "StartT2_Startsteg.001"}


def dach(d):
    """Oberkante der Dachbretter: hoch am See, niedrig zum Land."""
    return F + 2.50 - .11 * d


def stueck(poly, q, lo, hi):
    """Vieleck zwischen zwei parallelen Geraden (q = Richtung quer dazu)."""
    for vz, g in ((1, lo), (-1, hi)):
        aus = []
        for p, r in zip(poly, poly[1:] + poly[:1]):
            x, y = vz * (p[0] * q[0] + p[1] * q[1] - g), vz * (r[0] * q[0] + r[1] * q[1] - g)
            if x >= 0:
                aus.append(p)
            if (x > 0) != (y > 0) and abs(x - y) > 1e-9:
                t = x / (x - y)
                aus.append((p[0] + (r[0] - p[0]) * t, p[1] + (r[1] - p[1]) * t))
        poly = [p for i, p in enumerate(aus) if math.hypot(p[0] - aus[i - 1][0], p[1] - aus[i - 1][1]) > .004]
        if len(poly) < 3:
            return []
    return poly


class Bau(_g["Mesh"]):
    def __init__(self):
        super().__init__(0, 0)

    def dielen(self, poly, h, laengs, breite, ton, fuge=.010, dunkel=True):
        """Bretterfläche: poly in a, d; h = Höhe (Zahl oder Funktion von d); laengs = Richtung der Bretter."""
        hoch = h if callable(h) else (lambda _d: h)
        q = (-laengs[1], laengs[0])
        w = [p[0] * q[0] + p[1] * q[1] for p in poly]
        n = max(1, round((max(w) - min(w)) / breite))
        b = (max(w) - min(w)) / n
        for i in range(n):
            s = stueck(poly, q, min(w) + i * b + fuge / 2, min(w) + (i + 1) * b - fuge / 2)
            if s:
                self.face([(p[0], p[1], hoch(p[1])) for p in s], (0, 0, 1), ton(i) if callable(ton) else ton, (*laengs, 0))
        if dunkel:
            self.face([(p[0], p[1], hoch(p[1]) - .02) for p in poly], (0, 0, 1), "Schwarz")

    def rand(self, poly, h0, h1, ton, t=.035, ohne=()):
        """Bretter hochkant um ein Vieleck (Höhen relativ, h0/h1 = Zahl oder Funktion von d)."""
        mitte = (sum(p[0] for p in poly) / len(poly), sum(p[1] for p in poly) / len(poly))
        f0, f1 = (x if callable(x) else (lambda _d, x=x: x) for x in (h0, h1))
        for i, (p, q) in enumerate(zip(poly, poly[1:] + poly[:1])):
            if i in ohne:
                continue
            o = Vector((q[1] - p[1], p[0] - q[0], 0)).normalized()
            if o.dot(Vector((p[0] - mitte[0], p[1] - mitte[1], 0))) < 0:
                o = -o
            a = Vector((p[0], p[1], (f0(p[1]) + f1(p[1])) / 2)) + o * t / 2
            b = Vector((q[0], q[1], (f0(q[1]) + f1(q[1])) / 2)) + o * t / 2
            self.beam(a, b, f1(p[1]) - f0(p[1]), t, ton, o)

    def folie(self, p, q, h0, oben, out):
        """Folie von p nach q, unten gerade, oben unter dem schrägen Dach, mit Leisten oben und unten."""
        z = lambda r: oben(r[1])
        self.foil((*p, h0), (*q, h0), (*q, z(q)), (*p, z(p)), out=out)
        o = Vector(out).normalized() * .02
        for (x, y) in (((*p, h0 + .02), (*q, h0 + .02)), ((*p, z(p) - .02), (*q, z(q) - .02))):
            self.beam(Vector(x) + o, Vector(y) + o, .045, .02, "wand", out)

    def kunststoff(self, pts, out, uv):
        n = len(self.uv)
        self.face(pts, out, "Startsteg")
        erst = self.v[self.f[-1][0]]
        if (erst - Vector((pts[0][0], -pts[0][1], pts[0][2]))).length > 1e-4:
            uv = uv[::-1]
        self.uv[n:] = uv


def wandhoehe(d):
    return dach(d) - .25


# ---------------------------------------------------------------- Hütte

def boden(m):
    veranda = [(.10, -.22), (7.72, -.22), WAND, PN, PE, P3, P1, (.10, 1.25)]
    m.dielen(veranda, F, (1, 0), .145, "grau")
    m.rand(veranda, F - .17, F - .006, "wand", ohne=(2, 3, 4, 5))
    # Teppich zwischen Hütte und Holzbox
    m.box(6.02, 7.70, -.16, .84, F + .001, F + .012, "Teppich", "h")
    # Schwelle der Strandtür (ohne sie bleibt man im Strand-Modus an der dünnen Dielenkante hängen)
    m.beam((P1[0] - .06, P1[1] + .10, F - .09), (P2[0] - .06, P2[1] - .06, F - .09), .17, .12, "wand", (-.993, .119, 0))
    # davor eine schräge Bohle, unten im Sand
    m.beam((P1[0] - .245, P1[1] + .13, F - .105), (P2[0] - .245, P2[1] - .03, F - .105), .30, .04, "grau", (-.497, .06, .866))
    # Stützen zum See
    for a in (.25, 2.1, 3.9, 5.8, 7.5):
        m.box(a - .06, a + .06, -.14, -.02, F - 1.4, F - .02, "wand", "hH")
    m.boards((.10, -.20), (5.95, -.20), (0, -1), F - .62, F - .17, 3, "wand", back=None)


def dachstuhl(m):
    m.dielen(DACH, dach, (0, 1), .15, "dach", .012)
    m.dielen(DACH, lambda d: dach(d) - .06, (1, 0), 9, "innen", 0, False)
    n = len(m.f) - 1                                # Untersicht: Fläche umdrehen
    m.f[n] = tuple(reversed(m.f[n]))
    k = len(m.f[n])
    m.uv[-k:] = m.uv[-k:][::-1]
    m.rand(DACH, lambda d: dach(d) - .19, lambda d: dach(d) + .012, "rahmen")
    for a in (.75, 1.6, 2.45, 3.3, 4.15, 5.0, 5.8):
        ende = min(4.15, 1.08 + (6.74 - a) * 1.5 - .12)
        m.beam((a, .05, dach(.05) - .10), (a, ende, dach(ende) - .10), .06, .08, "innen", skip="oe")
    pf = lambda p, q: m.beam((*p, dach(p[1]) - .195), (*q, dach(q[1]) - .195), .11, .10, "rahmen", (q[1] - p[1], p[0] - q[0], 0))
    pf((.18, 0.05), (.62, 4.15))
    pf(P1, PN)
    pf(P3, PE)
    pf((6.50, .36), (4.36, 4.10))
    # Markise, aufgerollt unter der Dachkante zum See
    z = dach(.16) - .30
    for i in range(8):
        w0, w1 = i * math.tau / 8, (i + 1) * math.tau / 8
        p = lambda a, w: (a, .16 + .075 * math.cos(w), z + .075 * math.sin(w))
        m.face([p(.45, w0), p(5.6, w0), p(5.6, w1), p(.45, w1)], (0, math.cos((w0 + w1) / 2), math.sin((w0 + w1) / 2)), "Weiss" if i in (1, 2) else "Tuch")
    for a in (.43, 5.6):
        m.box(a, a + .03, .06, .27, z - .10, dach(.2) - .14, "Stahl", "H")


def pfosten(m, p, w=.13, h0=F, ton="rahmen"):
    m.box(p[0] - w / 2, p[0] + w / 2, p[1] - w / 2, p[1] + w / 2, h0, dach(p[1]) - .14, ton, "hH")


def waende(m):
    m.box(P1[0] - .07, P1[0] + .07, P1[1] - .15, P1[1] + .11, F, dach(P1[1]) - .14, "rahmen", "hH")
    for p in (P2, P3, PE, PM, PN, (2.55, 4.0)):
        pfosten(m, p, h0=F - .1)
    for a in (2.25, 4.62):
        pfosten(m, (a, 1.25 + .05 * (a - .34) / 5.6), .10)
    # Streben unter das vorstehende Dach
    m.beam((P1[0], P1[1] - .10, F + 1.72), (P1[0] - .07, .52, dach(.52) - .20), .09, .06, "rahmen", (1, 0, 0), "e")
    m.beam((PN[0], PN[1], F + 1.62), (6.30, .70, dach(.70) - .20), .09, .06, "rahmen", (1, .6, 0), "e")
    for p, q in ((PM, PE), (PM, PN)):
        r = (Vector(q) - Vector(p)).normalized() * .55
        m.beam((*p, F + 1.45), (p[0] + r.x, p[1] + r.y, wandhoehe(p[1] + r.y)), .08, .05, "rahmen", (r.y, -r.x, 0), "e")

    # Strandseite: Tür offen, daneben Bretter bis in den Sand, darüber Folie
    out = Vector((-(P3[1] - P2[1]), P3[0] - P2[0], 0)).normalized()
    m.boards(P2, P3, out[:2], F - .25, SILL, 5, "wand")
    m.beam((*P2, SILL + .015), (*P3, SILL + .015), .13, .03, "rahmen")
    m.folie(P2, P3, SILL + .03, wandhoehe, tuple(out))
    # Landseite: der Sand steht bis fast an die Folie
    m.boards(P3, PE, (0, 1), F - .1, F + 1.02, 5, "wand")
    m.beam((*P3, F + 1.035), (*PE, F + 1.035), .12, .03, "rahmen")
    m.folie(P3, PE, F + 1.05, wandhoehe, (0, 1, 0))
    # Waldseite: beide Felder wie an der Landseite, unten Bretter mit Sand davor, darüber Folie
    o = Vector((PE[1] - PN[1], PN[0] - PE[0], 0)).normalized()
    m.boards(PE, PN, o[:2], F - .1, SILL, 5, "wand")
    m.beam((*PE, SILL + .015), (*PN, SILL + .015), .13, .03, "rahmen")
    for p, q in ((PE, PM), (PM, PN)):
        m.folie(p, q, SILL + .03, wandhoehe, tuple(o))
    # weiter als Holzwand bis zur Holzbox: hält den Sand vom Durchgang fern
    q = Vector((PN[1] - WAND[1], WAND[0] - PN[0], 0)).normalized()
    m.boards(PN, WAND, q[:2], F - .3, SILL, 6, "wand")
    m.beam((*PN, SILL + .015), (*WAND, SILL + .015), .13, .03, "rahmen")
    for t in (.5, .96):
        c = Vector(PN).lerp(Vector(WAND), t) - Vector(q[:2]) * .05
        m.box(c.x - .045, c.x + .045, c.y - .045, c.y + .045, F - .1, SILL, "rahmen", "hH")
    # Seeseite: halbhohe Bretterwand mit Folie, am Ende offen zur Veranda
    s, e = (P1[0], 1.25), (4.62, 1.29)
    m.boards(s, e, (0, -1), F + .01, SILL, 5, "wand")
    m.beam((*s, SILL + .015), (*e, SILL + .015), .13, .03, "rahmen")
    m.folie(s, e, SILL + .03, wandhoehe, (0, -1, 0))


def tuer(m):
    """Türblatt am Doppelpfosten, nach innen offen: unten und oben Folie auf einem Rahmen mit Streben."""
    ax, out, up = Vector((.97, .26, 0)), Vector((-.26, .97, 0)), Vector((0, 0, 1))
    p, w, h0, h1, mitte = Vector((P1[0] + .08, P1[1] + .10, 0)), 1.08, F + .03, F + 1.98, F + .98
    for s in (.035, w - .035):
        m.beam(p + ax * s + up * h0, p + ax * s + up * h1, .07, .045, "innen", out)
    for h in (h0 + .04, mitte, h1 - .04):
        m.beam(p + ax * .07 + up * h, p + ax * (w - .07) + up * h, .07, .045, "innen", out, "e")
    for a, b in ((h1 - .10, mitte + .06), (mitte - .06, h0 + .10)):
        m.beam(p + ax * .08 + up * a, p + ax * (w - .08) + up * b, .06, .03, "innen", out, "e")
    q = p + out * .026
    m.foil(q + up * h0, q + ax * w + up * h0, q + ax * w + up * h1, q + up * h1, out=out)
    for h in (mitte + .02, h1 - .03):
        m.beam(p - ax * .12 + out * -.03 + up * h, p + ax * .08 + out * -.03 + up * h, .035, .008, "Gelb", out)


def bank(m, p, q, innen, zu=True):
    """Sitzbank an einer Wand; zu = vorne mit Brettern verkleidet (dahinter darf Sand liegen)."""
    p, q, o, up = Vector((*p, 0)), Vector((*q, 0)), Vector((*innen, 0)).normalized(), Vector((0, 0, 1))
    h, ax = F + .46, (q - p).normalized()
    for t in (.08, .235, .39):
        m.beam(p + o * t + up * h, q + o * t + up * h, .145, .035, "grau")
    if zu:
        m.boards((p + o * .43)[:2], (q + o * .43)[:2], o[:2], F + .005, h - .02, 2, "wand", t=.02, back=None)
        return
    n = max(2, round((q - p).length / 1.2) + 1)
    for i in range(n):
        c = p + ax * (.10 + ((q - p).length - .20) * i / (n - 1))
        m.beam(c + o * .40 + up * (h - .02), c + o * .06 + up * (F + .02), .07, .045, "rahmen", ax, "e")
        m.beam(c + up * (h - .05), c + o * .45 + up * (h - .05), .07, .045, "rahmen", ax)


def innen(m):
    bank(m, (.95, 3.90), (4.30, 3.94), (0, -1))
    o = Vector((PE[1] - PN[1], PN[0] - PE[0])).normalized()
    ein = lambda p, t: (p[0] - o.x * t, p[1] - o.y * t)
    bank(m, ein(PE, .03), ein(PM, .03), (-o.x, -o.y))
    bank(m, (P2[0] + .05, P2[1] + .08), (P3[0] + .04, P3[1] - .10), (.99, -.11))
    bank(m, (1.75, 1.33), (4.50, 1.36), (0, 1), False)
    bank(m, (.75, 1.20), (3.60, 1.22), (0, -1), False)
    # Leihwesten auf der Stange hinter der Folie
    a, h = P3[0] + .33, F + 1.66
    m.beam((a - .06, 2.62, h), (a, 3.88, h), .025, .025, "Stahl", skip="e")
    for i, c in enumerate(("W_lila", "Gelb", "W_gruen", "W_blau", "Gelb", "W_lila")):
        _g["weste"](m, a - .05 + i * .008, 2.78 + i * .19, h - .076, c, (4, -5, 3, -2, 6, -4)[i])


def gelaender(m):
    """Seekante der Veranda: drei dunkle Riffelbretter, obenauf ein flaches."""
    d, a1 = -.16, 5.95
    for i, a in enumerate((.17, 1.60, 3.05, 4.50, a1 - .05)):
        m.box(a - .05, a + .05, d + .01, d + .11, F - .3, F + 1.0, "rahmen", "h")
    for i, h in enumerate((.24, .56, .88)):
        m.beam((.10, d - .02, F + h), (a1, d - .02, F + h), .15, .04, "dunkel", (0, -1, 0))
    m.beam((.07, d + .02, F + 1.02), (a1 + .02, d + .02, F + 1.02), .16, .035, "riffel1")


def schilder(m):
    ax = (Vector(P3) - Vector(P2)).normalized()
    o = Vector((-ax.y, ax.x))
    if o.x > 0:
        o = -o

    def feld(t0, t1, h0, h1, ton, vor=.045, wo=P2):
        p = [Vector(wo) + ax * t + o * vor for t in (t0, t1)]
        m.face([(*p[0], h0), (*p[1], h0), (*p[1], h1), (*p[0], h1)], (o.x, o.y, 0), ton)

    # großes Schild „T1“
    t, h = .06, F + 1.02
    c = Vector(P2) + ax * (t + .26) + o * .07
    m.beam((*(c - ax * .26), h + .42), (*(c + ax * .26), h + .42), .84, .03, "Schwarz", (o.x, o.y, 0))
    L = lambda x0, x1, y0, y1, ton="Weiss": feld(t + x0, t + x1, h + y0, h + y1, ton, .089)
    L(.07, .31, .69, .755), L(.155, .225, .42, .69)
    L(.36, .43, .42, .62), L(.325, .36, .565, .62)
    L(.15, .37, .20, .26, "W_rot"), L(.15, .37, .12, .18, "W_rot"), L(.17, .35, .29, .30), L(.10, .42, .05, .056)
    # am Doppelpfosten: Lautsprecher, Warnschild, Baden verboten
    q = (P1[0] - .02, P1[1] - .02)
    m.box(P1[0] - .19, P1[0] - .07, P1[1] - .11, P1[1] + .07, F + 1.62, F + 1.90, "Schwarz", "A")
    feld(-.07, .07, F + 1.44, F + 1.58, "Weiss", .066, q), feld(-.045, .045, F + 1.47, F + 1.54, "Schwarz", .070, q)
    feld(-.08, .08, F + 1.20, F + 1.42, "Schwarz", .066, q), feld(-.05, .05, F + 1.29, F + 1.39, "W_rot", .070, q)
    feld(-.033, .033, F + 1.307, F + 1.373, "Weiss", .073, q), feld(-.06, .06, F + 1.235, F + 1.255, "Weiss", .070, q)


# ---------------------------------------------------------------- Holzbox neben der Hütte

def holzbox(m):
    a0, a1, d0, d1 = BOX
    top = lambda a: F + 1.78 - .10 * (a - a0) / (a1 - a0)
    u = 2.95
    for p, q, out in (((a0, d1), (a0, d0), (-1, 0)), ((a1, d0), (a1, d1), (1, 0)), ((a0, d0), (a1, d0), (0, -1)), ((a1, d1), (a0, d1), (0, 1))):
        m.boards(p, q, out, u, F + 1.36, 13, "wand", back=None)
        o = Vector((*out, 0))
        P = lambda r, h, t: (r[0] + o.x * t, r[1] + o.y * t, h)
        m.face([P(p, u, -.004), P(q, u, -.004), P(q, F + 1.36, -.004), P(p, F + 1.36, -.004)], tuple(o), "Schwarz")
        # Lüftungsspalt mit dunkler Plane, darüber ein Brett bis unters Dach
        m.face([P(p, F + 1.34, -.02), P(q, F + 1.34, -.02), P(q, top(q[0]) - .06, -.02), P(p, top(p[0]) - .06, -.02)], tuple(o), "Plane")
        m.beam(P(p, (F + 1.47 + top(p[0])) / 2 - .02, .015), P(q, (F + 1.47 + top(q[0])) / 2 - .02, .015), .22, .03, "wand", tuple(o))
    for a in (a0, a1):
        for d in (d0, d1):
            m.box(a - .035, a + .035, d - .035, d + .035, u, top(a) - .05, "rahmen", "hH")
    # Dach: grauer Belag, darauf breite Latten mit Abstand
    e = [(a0 - .10, d0 - .08), (a1 + .10, d0 - .08), (a1 + .10, d1 + .08), (a0 - .10, d1 + .08)]
    m.face([(*p, top(p[0]) - .02) for p in e], (0, 0, 1), "Blech")
    m.face([(*p, top(p[0]) - .05) for p in e], (0, 0, -1), "Schwarz")
    for i, (p, q) in enumerate(zip(e, e[1:] + e[:1])):
        m.beam((*p, top(p[0]) - .045), (*q, top(q[0]) - .045), .07, .025, "rahmen", (q[1] - p[1], p[0] - q[0], 0))
    n = 9
    for i in range(n):
        d = d0 + .03 + (d1 - d0 - .06) * i / (n - 1)
        v = .025 * math.sin(i * 2.3)
        m.beam((a0 - .13 + v, d, top(a0 - .13)), (a1 + .12 + v * .6, d, top(a1 + .12)), .185, .03, "dach", skip="u")
    # Tür zum Teppich, zu
    t0, t1 = -.05, .83
    for d in (t0, t1):
        m.box(a0 - .055, a0 - .028, d - .035, d + .035, F + .02, F + 1.36, "rahmen", "A")
    m.box(a0 - .075, a0 - .03, t0 + .05, t0 + .09, F + .80, F + .92, "Stahl", "A")


# ---------------------------------------------------------------- Podest, Treppe, Absatz

def welt_haus(x, y):
    c, s = math.cos(HAUS[2]), math.sin(HAUS[2])
    dx, dy = x - HAUS[0], y - HAUS[1]
    return dx * c + dy * s, dx * s - dy * c


def dock_haus(s, e):
    c, i = math.cos(DOCK[2]), math.sin(DOCK[2])
    return welt_haus(DOCK[0] + s * c - e * i, DOCK[1] + s * i + e * c)


def absatz_form():
    a0, a1, _, d1 = TREPPE
    s0, s1, e, _ = STEIL
    return [(a0 - .10, d1), (a1 + .10, d1), dock_haus(s1 + .03, e - .45), dock_haus(s1 + .03, e), dock_haus(s0 - .03, e), (a0 - .10, d1 - 1.35)]


def wange(m, p, q, seite):
    """Treppenwange als schräges Brett."""
    m.beam(p, q, .27, .05, "grau", seite)


def lauf(m, p, q, seite, n, h=.95, ton="grau"):
    """Handlauf mit Pfosten und zwei Drähten von p nach q (Fußpunkte)."""
    p, q, up = Vector(p), Vector(q), Vector((0, 0, 1))
    for i in range(n):
        c = p.lerp(q, i / (n - 1))
        m.box(c.x - .04, c.x + .04, c.y - .04, c.y + .04, c.z - .32, c.z + h - .02, ton, "hH")
    m.beam(p + up * h, q + up * h, .11, .045, ton)
    m.beam(p + up * (h - .10), q + up * (h - .10), .09, .035, ton, seite)
    for z in (.33, .60):
        m.beam(p + up * z, q + up * z, .008, .008, "Stahl", skip="e")


def treppe(m):
    alt = "grau"
    a0, a1, d0, d1 = TREPPE
    pod = [(6.08, d0), (7.72, d0), (7.72, -.24), (6.08, -.24)]
    m.dielen(pod, PODEST, (1, 0), .142, alt)
    m.rand(pod, PODEST - .19, PODEST - .006, "wand", ohne=(2,))
    for a in (6.2, 7.6):
        for d in (d0 + .15, -.45):
            m.box(a - .06, a + .06, d - .06, d + .06, 2.6, PODEST - .03, "wand", "hH")
    n = 9
    hub, tritt = (PODEST - ABSATZ) / n, (d0 - d1) / n
    for i in range(1, n):
        d, h = d0 - tritt * (i - 1), PODEST - hub * i
        for k in range(2):
            m.box(a0 + .05, a1 - .05, d - tritt * (k + 1) / 2 + .004 - (.02 if k else 0), d - tritt * k / 2 - .004, h - .04, h, alt)
        m.face([(a0 + .05, d + .005, h), (a1 - .05, d + .005, h), (a1 - .05, d + .005, h + hub - .04), (a0 + .05, d + .005, h + hub - .04)], (0, -1, 0), "dunkel")
    for a, o in ((a0 + .02, -1), (a1 - .02, 1)):
        wange(m, (a, d0 + .25, PODEST + .10), (a, d1 - .02, ABSATZ + .02), (o, 0, 0))
        lauf(m, (a + o * .06, d0 + .05, PODEST + .02), (a + o * .06, d1 + .02, ABSATZ + .02), (o, 0, 0), 4)
    form = absatz_form()
    m.dielen(form, ABSATZ, (1, 0), .142, alt)
    m.rand(form, ABSATZ - .19, ABSATZ - .006, "wand")
    for p in form:
        c = Vector(p).lerp(Vector((sum(x[0] for x in form) / 6, sum(x[1] for x in form) / 6)), .10)
        m.box(c.x - .06, c.x + .06, c.y - .06, c.y + .06, -1.2, ABSATZ - .03, "wand", "hH")
    for p, q in ((form[0], form[5]), (form[5], form[4]), (form[1], form[2])):
        r = (Vector(q) - Vector(p)).normalized()
        lauf(m, (*(Vector(p) + r * .06), ABSATZ + .02), (*(Vector(q) - r * .06), ABSATZ + .02), (r.y, -r.x, 0), 3 if (Vector(q) - Vector(p)).length > 1.6 else 2)


# ---------------------------------------------------------------- Startdock (eigene Koordinaten: a = s, d = −e)

def zum_dock(m):
    s0, s1, e0, e1 = STEIL
    n = 8
    hub, tritt = (ABSATZ - STEG) / n, (e1 - e0) / n
    for i in range(1, n):
        d, h = -(e0 + tritt * (i - 1)), ABSATZ - hub * i
        m.box(s0 + .05, s1 - .05, d - tritt - .02, d, h - .04, h, "grau")
        m.face([(s0 + .05, d + .005, h), (s1 - .05, d + .005, h), (s1 - .05, d + .005, h + hub - .04), (s0 + .05, d + .005, h + hub - .04)], (0, -1, 0), "dunkel")
    for s, o in ((s0 + .02, -1), (s1 - .02, 1)):
        wange(m, (s, -e0, ABSATZ - .12), (s, -e1, STEG + .06), (o, 0, 0))
        lauf(m, (s + o * .05, -e0 - .05, ABSATZ - .02), (s + o * .05, -e1 + .08, STEG + .14), (o, 0, 0), 3)


def dock(m):
    H, U, L, W = STEG, -.22, 3.5, 2.2

    def kasten(s0, s1, oben, ton):
        """Kunststoff-Modul: oben sandfarben oder blau, rundum die blaue Seite mit Algenrand."""
        e = [(s0, -W), (s1, -W), (s1, W), (s0, W)]
        if ton:
            m.face([(*p, oben) for p in e], (0, 0, 1), ton)
        else:
            m.kunststoff([(*p, oben) for p in e], (0, 0, 1), [(.002, .26), (.33, .26), (.33, .998), (.002, .998)])
        for i, (p, q) in enumerate(zip(e, e[1:] + e[:1])):
            u = .33 if i % 2 == 0 else 1
            m.kunststoff([(*p, U), (*q, U), (*q, oben), (*p, oben)], (q[1] - p[1], p[0] - q[0], 0), [(0, .004), (u, .004), (u, .246), (0, .246)])

    kasten(2.03, L, H, None)
    kasten(.98, 2.00, H - .012, "Blau")
    for d, k in ((-W + .16, 2), (W - .16, 2), (0, 2)):
        for i in range(k):
            c = 2.2 + 1.13 * i
            m.face([(c + .035 * math.cos(j * math.pi / 3), d + .035 * math.sin(j * math.pi / 3), H + .003) for j in range(6)], (0, 0, 1), "Schwarz")
    # Holzdeck, links davon der schmale Streifen mit den Brettständern
    for s0, s1, h in ((-1.93, .95, H), (-L, -1.97, H - .02)):
        f = [(s0, -W), (s1, -W), (s1, W), (s0, W)]
        m.dielen(f, h, (0, 1), .145, "dunkel")
        m.rand([(s0 + .035, -W + .035), (s1 - .035, -W + .035), (s1 - .035, W - .035), (s0 + .035, W - .035)], U, h - .006, "rahmen")
    # Gummimatten: eine liegt am Ufer auf dem Kunststoff, zwei auf dem Trittbrett unter der Treppe
    _g["matte"](m, (2.55, .35), .9, .62, 0, lambda s, t: H)
    n = 7
    for i in range(n):
        d1 = W - .02 - i * .20
        z = H + .055 - .005 * i
        m.box(2.03, 3.14, d1 - .19, d1, z - .035, z, "riffel%d" % (5 + i % 3))
    for d in (W - .42, W - 1.02):
        _g["matte"](m, (2.58, d), .92, .44, 0, lambda s, t, d=d: H + .055 - .005 * (W - d) / .2)
    # Brettständer: je zwei dunkle Platten, oben und unten mit einem Balken verbunden, Haken aus Stahl
    for d in (.75, -.95):
        for s in (-3.25, -2.62):
            m.box(s - .03, s + .03, d - .30, d + .30, H - .02, H + 1.18, "Schwarz", "h")
            for k in range(4):
                m.beam((s + .03, d - .16 + .10 * k, H + .28 + .22 * k), (s + .20, d - .16 + .10 * k, H + .32 + .22 * k), .018, .018, "Stahl")
        for dd, h in ((d + .20, H + 1.08), (d - .20, H + .10)):
            m.box(-3.22, -2.65, dd - .05, dd + .05, h - .06, h + .06, "rahmen", "aA")


# ---------------------------------------------------------------- Boden

BODEN = [((.10, -.22), 0), ((7.72, -.22), 0), (WAND, 1), (PN, 1), (PE, 1), (P3, 1), (P2, 0), (P1, 0), ((.10, 1.25), 0)]


def abstand(A, D, poly):
    """Abstand zum Vieleck (innen negativ) und Nummer der nächsten Kante."""
    best, kante, drin = np.full(A.shape, 1e9), np.zeros(A.shape, int), np.zeros(A.shape, bool)
    for i, (p, q) in enumerate(zip(poly, poly[1:] + poly[:1])):
        dx, dy = q[0] - p[0], q[1] - p[1]
        t = np.clip(((A - p[0]) * dx + (D - p[1]) * dy) / (dx * dx + dy * dy), 0, 1)
        r = np.hypot(A - p[0] - t * dx, D - p[1] - t * dy)
        kante = np.where(r < best, i, kante)
        best = np.minimum(best, r)
        drin ^= ((p[1] > D) != (q[1] > D)) & (A < dx * (D - p[1]) / (dy if abs(dy) > 1e-9 else 1e-9) + p[0])
    return np.where(drin, -best, best), kante


def sand(frueher=None):
    """Gelände unter Hütte, Podest und Treppe absenken. An den Wänden bleibt der Sand hoch stehen, an der Tür läuft er
    flach aus. frueher = Höhen vor dem ersten Lauf (aus einer Sicherung): Sand landseitig der Waldseite kommt zuerst zurück. Senkt nur, hebt nie; darf mehrfach laufen. Pflanzen in Hütte und Podest rücken an den Rand."""
    me = bpy.data.objects["Gelaende_Kern"].data
    co = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    A, D = welt_haus(co[:, 0], co[:, 1])
    alt = co[:, 2].copy()
    if frueher is not None:
        hier = (A > 4.2) & (A < 10.5) & (D > .3) & (D < 7)
        co[hier, 2] = np.maximum(co[hier, 2], frueher[hier])
    ziel = np.full(len(co), 1e9)
    poly, art = [p for p, _ in BODEN], np.array([w for _, w in BODEN])
    # Innen deutlich unter den Dielen: zwischen den Rasterpunkten weicht das Gelände im Spiel bis 30 cm von Blender ab
    s, k = abstand(A, D, poly)
    wand = art[k] == 1
    aussen = np.where(wand, np.where((k == 2) | (k == 3), np.minimum(F - .45 + 2.4 * s, F + .15 + 1.3 * s), F + .25 + 1.0 * s), F - .14 + .25 * s + .12 * s * s)
    ziel = np.minimum(ziel, np.where(s > 0, aussen, np.where(wand & (k > 3) & (s > -.10), F + .1, F - .5)))
    a0, a1, d0, d1 = TREPPE
    s, _ = abstand(A, D, [(6.08, d0), (7.72, d0), (7.72, -.2), (6.08, -.2)])
    ziel = np.minimum(ziel, PODEST - .28 + .7 * np.maximum(s, 0))
    s, _ = abstand(A, D, [(a0, d1), (a1, d1), (a1, d0), (a0, d0)])
    ziel = np.minimum(ziel, ABSATZ + (PODEST - ABSATZ) * np.clip((D - d1) / (d0 - d1), 0, 1) - .42 + .7 * np.maximum(s, 0))
    s, _ = abstand(A, D, absatz_form())
    ziel = np.minimum(ziel, ABSATZ - .30 + .7 * np.maximum(s, 0))
    m = co[:, 2] > ziel
    co[m, 2] = ziel[m]
    print("SAND %d Punkte, höchstens %.2f m tiefer" % (m.sum(), (alt - co[:, 2]).max()))
    me.vertices.foreach_set("co", co.ravel())
    me.update()
    # was auf dem Boden steht, geht mit; Pflanzen in den Bauten rücken hinaus
    fest = (poly, [(6.0, d0), (7.8, d0), (7.8, -.2), (6.0, -.2)], [(a0 - .1, d1), (a1 + .1, d1), (a1 + .1, d0), (a0 - .1, d0)], absatz_form(),
            [(BOX[0], BOX[2]), (BOX[1], BOX[2]), (BOX[1], BOX[3]), (BOX[0], BOX[3])])
    nah = (np.abs(co[:, 0] - 33) < 12) & (np.abs(co[:, 1] - 9) < 14)
    P, vorher = co[nah], alt[nah]
    for col in bpy.data.collections["Strand_Objekte"].children:
        for o in col.objects:
            if o.parent or not o.get("boden", True) or abs(o.location.x - 33) > 10 or abs(o.location.y - 9) > 12:
                continue
            i = np.argmin(np.hypot(P[:, 0] - o.location.x, P[:, 1] - o.location.y))
            ueber = o.location.z - float(vorher[i])
            if col.name == "Neu_pflanze":
                a, d = welt_haus(o.location.x, o.location.y)
                for _ in range(40):
                    if min(abstand(np.array([a]), np.array([d]), f)[0][0] for f in fest) > .25:
                        break
                    a, d = a - .15, d - .10          # zum See und zum Strand hin
                c, w = math.cos(HAUS[2]), math.sin(HAUS[2])
                x, y = HAUS[0] + a * c + d * w, HAUS[1] + a * w - d * c
                if math.hypot(x - o.location.x, y - o.location.y) > .01:
                    print("PFLANZE", o.name, "%.1f, %.1f -> %.1f, %.1f" % (o.location.x, o.location.y, x, y))
                    o.location.x, o.location.y = x, y
                    i = np.argmin(np.hypot(P[:, 0] - x, P[:, 1] - y))
            neu = float(P[i, 2]) + ueber
            if abs(neu - o.location.z) > .01:
                if col.name != "Neu_pflanze":
                    print("BODEN", o.name, "%.2f m" % (neu - o.location.z))
                o.location.z = neu


def bodenbild():
    """Bodenmaske rund um T1: Sand an der Landseite, Gras am Hang zum See (im Luftbild liegen dort Dach und Schatten der alten
    Hütte). Füllt nur, was noch nicht gemalt ist."""
    im = bpy.data.images["Strand_Sandmaske"]
    w, h = im.size
    p = np.empty(w * h * 4, np.float32)
    im.pixels.foreach_get(p)
    p = p.reshape(h, w, 4)
    # Pixel -> Blender x, y (Bildachsen wie dop_core.jpg, 200 x 200 m)
    U, V = np.meshgrid((np.arange(w) + .5) / w - .5003125, (np.arange(h) + .5) / h - .4975)
    c, i = 3.66969535e-4, 4.98651508e-3
    n = c * c + i * i
    X, Y = (U * c - V * i) / n, (U * i + V * c) / n
    A, D = welt_haus(X, Y)
    nah = (np.abs(X - 33) < 9) & (np.abs(Y - 9) < 10)
    s = np.full(X.shape, 1e9)
    s[nah] = abstand(A[nah], D[nah], [(-.6, -5.6), (9.6, -5.6), (9.6, 2.4), PE, P3, (-.6, 1.4)])[0]
    leer = p[..., :3].max(-1) < .3
    see = D < np.where(A > 7.7, .4, -.15)
    boden = bpy.data.objects["Gelaende_Kern"].data
    hoch = np.empty(len(boden.vertices) * 3, np.float32)
    boden.vertices.foreach_get("co", hoch)
    hoch = hoch.reshape(-1, 3)
    k = (np.abs(hoch[:, 0] - 33) < 11) & (np.abs(hoch[:, 1] - 9) < 12)
    hoch = hoch[k]
    ys, xs = np.nonzero(leer & (s < 2.2))
    z = np.array([hoch[np.argmin((hoch[:, 0] - X[a, b]) ** 2 + (hoch[:, 1] - Y[a, b]) ** 2), 2] for a, b in zip(ys, xs)])
    gras = see[ys, xs]
    p[ys[~gras], xs[~gras], :3] = (1, 0, 0)
    ok = gras & (z > .7)
    p[ys[ok], xs[ok], :3] = (0, 1, 0)
    im.pixels.foreach_set(p.ravel())
    im.update()
    im.pack()
    print("BODENBILD Sand %d, Gras %d Pixel" % ((~gras).sum(), ok.sum()))


# ---------------------------------------------------------------- Zusammenbauen

def objekt(m, name, lage):
    me = bpy.data.meshes.new(name)
    me.from_pydata(m.v, [], m.f)
    for n in m.mats:
        fertig = MATERIAL.get(n) or ("StartT2_%s.002" % n if "StartT2_%s.002" % n in bpy.data.materials else None)
        if n == "Blech":
            fertig = "StartT2_Blech.003"
        me.materials.append(bpy.data.materials[fertig] if fertig else _g["material"](n))
    me.polygons.foreach_set("material_index", m.m)
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", [c for uv in m.uv for c in uv])
    me.update()
    o = bpy.data.objects.new(name, me)
    o.matrix_world = Matrix.Translation((lage[0], lage[1], 0)) @ Matrix.Rotation(lage[2], 4, "Z")
    bpy.data.collections["Lounge_T1_Neu"].objects.link(o)
    print("T1", name, len(me.polygons), "Flächen,", [x.name for x in me.materials])
    return o


def bauen():
    col = bpy.data.collections["Lounge_T1_Neu"]
    for o in list(col.all_objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for name, lage, teile in (("T1_Huette", HAUS, (boden, dachstuhl, waende, tuer, innen, gelaender, schilder)),
                              ("T1_Holzbox", HAUS, (holzbox,)), ("T1_Treppe", HAUS, (treppe,)), ("T1_Startdock", DOCK, (zum_dock, dock))):
        m = Bau()
        for f in teile:
            f(m)
        objekt(m, name, lage)
