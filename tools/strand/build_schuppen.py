# Baut den Holzschuppen am T2-Strand (Collection Schuppen_Neu) im Blender-Master neu, samt Westen am Hänger.
# Im offenen Master ausführen: os.environ["WAKEPORT_ROOT"] = Projektordner, dann exec(compile(...)) mit __name__ = "schuppen"
# und bauen() aufrufen. Danach wie immer tools\export_strand.ps1.
#
# Maße: aus zwei Fotos des Nutzers zurückgerechnet (Kameras und Hauspunkte gemeinsam ausgeglichen), Maßstab und Lage aus dem
# Luftbild (Grundriss 3,8 x 3,4 m). Pultdach: hoch am See, niedrig zum Land. Rückseiten (See, Schilf) unbekannt = schlichte Bretter.
# Der Betonklotz ist ein alter Seil-Ankerblock wie an den Masten, der Schuppen ist darum herum gebaut; nur das vordere Stück ist
# zu sehen, der Rest steckt im Haus. Das Bild darauf ist selbst gezeichnet (kein Foto).
# Holz: Bretter-Textur von Shop und T2-Starthaus (Material ShopN_Holz), nichts Eigenes.
#
# Baukoordinaten: u = an der Türwand entlang zum See (0 = Ecke an Land), v = an der Klotzwand entlang (0 = dieselbe Ecke),
# z = Höhe über dem Wasser. Außen vor der Türwand ist v < 0, vor der Klotzwand u < 0.
import math
import os

import bpy
import numpy as np
from mathutils import Matrix, Vector

ROOT = os.environ["WAKEPORT_ROOT"]
_g = {"__name__": "nur_funktionen", "__file__": os.path.join(ROOT, "tools", "strand", "build_starthaus_t2.py")}
exec(compile(open(_g["__file__"], encoding="utf-8").read(), _g["__file__"], "exec"), _g)

ECKE = (3.49, -18.29)                               # Ecke Türwand/Klotzwand an Land (Blender x, y)
RICHTUNG = math.atan2(.67, -3.74)                   # Türwand läuft von dort zum See
L, W = 3.80, 3.40
B = .175                                            # Bretthöhe
Z0 = 3.15                                           # Oberkante der Bretter an der Klotzwand (darüber der Lüftungsspalt)
DACH0, DACH1 = 3.40, 3.62                           # Unterkante Dach an Land / am See
T = .03                                             # Brettdicke
VOR = .12                                           # so weit steht die Schilfwand vor der Klotzwand
KLOTZ = (1.62, 2.92, -.62, 2.65)                    # v0, v1, vorne u, Oberkante
TUER = (2.32, 3.70, 1.40, 3.42)                     # Rahmen außen: u0, u1, unten, oben
STANGE = (.60, 1.90, -.33, 3.10)                    # u0, u1, v, z
# rote Leihwesten, dasselbe Modell wie im T2-Starthaus (weste() dort): u, Farbe der Gurte, Drehung in Grad
WESTEN = ((.72, "W_lila", 5), (.88, "W_gruen", -4), (1.03, "Gelb", 3), (1.18, "W_blau", -6), (1.33, "Tuch", 4), (1.47, "Gelb", -3),
          (1.62, "W_blau", 6), (1.78, "W_gruen", -5))
SAND = 1.34                                         # Boden vor der Tür

_g["TONE"].update({"wand": (9, 12, 4, 9, 13), "rahmen": (12, 13, 9), "dach": (0, 1, 2, 3, 4)})
_g["FARBE"].update({"B_" + k: ((1, 1, 1), 1) for k in ("bild", "beton", "blau", "schild")})
MATERIAL = {"Holz": "ShopN_Holz", "Schwarz": "ShopN_Schwarz", "Stahl": "ShopN_Stahl"}
FELD = {"B_bild": (0, .375, 1, 1), "B_beton": (0, 0, .5, .36), "B_blau": (.53, .02, .72, .34), "B_schild": (.75, 0, .9375, .36)}   # Kacheln im Bild


def dach(u):
    return DACH0 + (DACH1 - DACH0) * u / L


class Haus(_g["Mesh"]):
    """Mesh mit u, v, z statt a, d, h (dort läuft d andersherum)."""

    def __init__(self):
        super().__init__(0, 0)

    def flaeche(self, pts, out, tone, along=None):
        d = lambda p: (p[0], -p[1], p[2])
        self.face([d(p) for p in pts], d(out), tone, d(along) if along else None)

    def balken(self, p, q, w, t, tone, side=(0, 0, 1), skip=""):
        d = lambda p: (p[0], -p[1], p[2])
        self.beam(d(p), d(q), w, t, tone, d(side), skip)

    def kasten(self, u0, u1, v0, v1, z0, z1, tone):
        self.box(u0, u1, -v1, -v0, z0, z1, tone)

    def bild(self, pts, out, tone):
        """Viereck (unten links, unten rechts, oben rechts, oben links) mit einem Feld aus dem Bild."""
        i, n = len(self.uv), len(self.v)
        self.flaeche(pts, out, tone)
        u0, v0, u1, v1 = FELD[tone]
        uv = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
        if (Vector(self.v[n]) - Vector((pts[0][0], pts[0][1], pts[0][2]))).length > 1e-4:
            uv.reverse()
        self.uv[i:] = uv

    def wand(self, u, v, laengs, out, z_unten, z_oben):
        """Bretterwand: waagerechte Bretter ab Z0 im Raster nach unten und oben, oben am Pultdach abgeschnitten.
        u, v = Anfang und Ende je Achse; z_oben = Funktion von u oder feste Höhe."""
        ob = z_oben if callable(z_oben) else (lambda _u: z_oben)
        P = lambda t, z: (u[0] + (u[1] - u[0]) * t, v[0] + (v[1] - v[0]) * t, z)
        a, b = ob(u[0]), ob(u[1])
        k0 = math.floor((z_unten - Z0) / B)
        for k in range(k0, math.ceil((max(a, b) - Z0) / B)):
            lo, hi = Z0 + k * B + .005, Z0 + (k + 1) * B - .005
            pts = [P(0, lo), P(1, lo), P(1, hi), P(0, hi)]
            pts = self.schneiden(pts, u, a, b)
            if len(pts) >= 3:
                self.flaeche(pts, out, "wand", laengs)
        o = Vector(out) * -.012                                     # dunkel hinter den Fugen
        self.flaeche([tuple(Vector(p) + o) for p in (P(0, z_unten), P(1, z_unten), P(1, b), P(0, a))], out, "Schwarz")

    @staticmethod
    def schneiden(pts, u, a, b):
        """Vieleck unter der Dachlinie behalten."""
        g = lambda p: (a + (b - a) * ((p[0] - u[0]) / (u[1] - u[0]) if u[1] != u[0] else 0)) - p[2]
        aus = []
        for p, q in zip(pts, pts[1:] + pts[:1]):
            gp, gq = g(p), g(q)
            if gp >= 0:
                aus.append(p)
            if (gp > 0) != (gq > 0) and abs(gp - gq) > 1e-9:
                aus.append(tuple(Vector(p).lerp(Vector(q), gp / (gp - gq))))
        sauber = [p for i, p in enumerate(aus) if (Vector(p) - Vector(aus[i - 1])).length > .004]
        return sauber


# ---------------------------------------------------------------- Bild: Gemälde, Beton, Blau, Schild

def malerei():
    """1024 x 1024: oben das Gemälde (grüner Himmel, Wakeboarder als Schatten), unten Beton, blaue Plane, Verbotsschild."""
    n = 1024
    rng = np.random.default_rng(7)
    a = np.ones((n, n, 4), np.float32)

    def rauschen(h, w, fy, fx):
        g = rng.random((fy + 2, fx + 2))
        y, x = np.linspace(0, fy, h), np.linspace(0, fx, w)
        i, j = np.minimum(y.astype(int), fy), np.minimum(x.astype(int), fx)
        s = lambda t: t * t * (3 - 2 * t)
        p, q = s(y - i)[:, None], s(x - j)[None]
        return (g[i][:, j] * (1 - p) + g[i + 1][:, j] * p) * (1 - q) + (g[i][:, j + 1] * (1 - p) + g[i + 1][:, j + 1] * p) * q

    def innen(X, Y, pts):
        m = np.zeros(X.shape, bool)
        for (x0, y0), (x1, y1) in zip(pts, pts[1:] + pts[:1]):
            m ^= ((y0 > Y) != (y1 > Y)) & (X < (x1 - x0) * (Y - y0) / (y1 - y0 + 1e-12) + x0)
        return m

    def strich(X, Y, p, q, r0, r1):
        d = np.array(q) - p
        t = np.clip(((X - p[0]) * d[0] + (Y - p[1]) * d[1]) / (d @ d), 0, 1)
        return np.hypot(X - p[0] - t * d[0], Y - p[1] - t * d[1]) < r0 + (r1 - r0) * t

    # Gemälde: 1024 x 640, x 0..1.3, y 0..0,81 nach unten (Meter)
    h = 640
    Y, X = np.mgrid[0:h, 0:n].astype(np.float32)
    X, Y = X / n * 1.3, Y / h * .8125
    pinsel = .6 * rauschen(h, n, 60, 7) + .4 * rauschen(h, n, 14, 5)
    licht = np.exp(-((X - .52) / .52) ** 2 - ((Y - .42) / .33) ** 2) + .25 * (pinsel - .5)
    licht = np.clip(licht, 0, 1)[..., None]
    c = np.array((.08, .29, .25)) * (1 - licht) + np.array((.20, .66, .25)) * licht
    kern = np.clip(licht * 1.8 - 1.1, 0, 1)
    c = c * (1 - kern) + np.array((.44, .82, .30)) * kern
    c *= (.78 + .44 * pinsel)[..., None]
    huegel = Y > .50 - .05 * np.exp(-((X - .52) / .13) ** 2) + .03 * (rauschen(h, n, 3, 22) - .5) + .09 * np.abs(X - .5)
    band = huegel & (Y < .56 + .05 * rauschen(h, n, 2, 9)) & (X < .82)
    c[band] = c[band] * .25 + np.array((.02, .09, .07)) * .75
    wasser = Y > .58
    c[wasser] *= (.75 + .35 * rauschen(h, n, 90, 4))[wasser][:, None]
    # Schattenriss: Brett fast senkrecht, Fahrer hockt links daran, Arm am Seil
    s = strich(X, Y, (.965, .235), (1.02, .42), .034, .050) | strich(X, Y, (1.02, .42), (1.105, .735), .050, .036)
    s |= strich(X, Y, (.985, .33), (.90, .47), .030, .046) | strich(X, Y, (.90, .47), (.80, .56), .046, .060)        # vorderes Bein
    s |= strich(X, Y, (1.07, .60), (.97, .62), .032, .040) | strich(X, Y, (.97, .62), (.84, .68), .040, .056)       # hinteres Bein
    s |= strich(X, Y, (.82, .60), (.68, .67), .085, .080)                                                          # Rumpf
    s |= strich(X, Y, (.68, .66), (.585, .60), .036, .026) | strich(X, Y, (.585, .60), (.575, .50), .026, .020)       # Arm
    s |= np.hypot((X - .60) / .062, (Y - .725) / .055) < 1                                                         # Kopf
    s |= innen(X, Y, [(.62, .68), (.75, .58), (.86, .64), (.80, .8125), (.60, .8125)])
    c[s] = (.018, .022, .024)
    for x, y in ((.79, .32), (1.12, .36), (.33, .66)):                                                             # Abplatzungen
        f = np.hypot(X - x, Y - y) + .02 * rauschen(h, n, 60, 90) < .026
        c[f] = (.10, .13, .12)
    ab = (rauschen(h, n, 90, 120) > .90) & ((X < .05) | (Y < .025) | (X > 1.26))
    c[ab] = (.55, .53, .49)
    a[:h, :, :3] = c

    # Beton: hell gestrichen, unten Risse und dunkle Flecken
    h, w = 368, 512
    f = .5 * rauschen(h, w, 6, 6) + .3 * rauschen(h, w, 40, 40) + .2 * rng.random((h, w))
    c = np.array((.76, .71, .66)) * (.82 + .34 * f)[..., None]
    weg = rauschen(h, w, 18, 24) * rauschen(h, w, 5, 5) > .62
    c[weg] = np.array((.45, .37, .30))
    a[n - h:, :w, :3] = c
    a[n - h:, w:n, :3] = np.array((.10, .19, .33)) * (.8 + .4 * rauschen(h, n - w, 9, 5))[..., None]

    # Schild: Baden verboten, nur Zeichen und Striche
    h, w = 368, 192
    Y, X = np.mgrid[0:h, 0:w].astype(np.float32)
    c = np.full((h, w, 3), (.03, .03, .04), np.float32)
    r = np.hypot(X - 96, Y - 100)
    c[r < 74] = (.80, .80, .80)
    kopf = (np.hypot(X - 120, Y - 86) < 13) | strich(X, Y, (62, 108), (106, 96), 7, 9) | strich(X, Y, (92, 78), (106, 98), 6, 6)
    c[kopf | ((np.abs(Y - 126 - 5 * np.sin(X / 9)) < 4) & (np.abs(X - 96) < 48))] = (.02, .02, .02)
    c[((r < 74) & (r > 60)) | (strich(X, Y, (50, 54), (142, 146), 6, 6) & (r < 74))] = (.75, .08, .08)
    for y, b in ((208, 70), (232, 78), (262, 62), (278, 66), (294, 50)):
        c[(np.abs(Y - y) < (7 if y < 240 else 3)) & (np.abs(X - 96) < b)] = (.62, .62, .62)
    a[n - h:, 768:768 + w, :3] = c
    a[..., :3] = np.clip(a[..., :3], 0, 1)

    alt = bpy.data.images.get("Schuppen_Bild")
    if alt:
        bpy.data.images.remove(alt)
    im = bpy.data.images.new("Schuppen_Bild", n, n)
    im.pixels.foreach_set(np.ascontiguousarray(a[::-1], np.float32).ravel())
    im.update()
    im.scale(512, 512)
    im.pack()
    return im


def bild_material():
    m = bpy.data.materials.get("Schuppen_Bild") or bpy.data.materials.new("Schuppen_Bild")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    aus, b, t = (nt.nodes.new("ShaderNode" + k) for k in ("OutputMaterial", "BsdfPrincipled", "TexImage"))
    t.image = malerei()
    b.inputs["Roughness"].default_value = .85
    nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
    nt.links.new(b.outputs[0], aus.inputs[0])
    return m


# ---------------------------------------------------------------- Haus

def waende(m):
    m.wand((-T, L), (-T, -T), (1, 0, 0), (0, -1, 0), 1.10, dach)                       # Türwand
    m.wand((-VOR, L), (W, W), (1, 0, 0), (0, 1, 0), .60, dach)                         # Schilfseite
    m.wand((L, L), (-T, W), (0, 1, 0), (1, 0, 0), .60, DACH1)                          # Seeseite
    m.wand((-T, -T), (-T, W - T), (0, 1, 0), (-1, 0, 0), 1.45, Z0)                     # Klotzwand bis zum Spalt
    m.flaeche([(-T, -T, Z0 - .005), (-T, W, Z0 - .005), (.03, W, Z0 - .005), (.03, -T, Z0 - .005)], (0, 0, 1), "wand", (0, 1, 0))
    # Spalt zum Lüften, dahinter blaue Plane, darüber ein Brett bis unters Dach
    m.bild([(.05, W, Z0 - .05), (.05, 0, Z0 - .05), (.05, 0, DACH0), (.05, W, DACH0)], (-1, 0, 0), "B_blau")
    m.kasten(-.004, .024, 0, W - T, Z0 + .125, DACH0 + .01, "wand")
    m.kasten(.0, .04, 1.62, 1.72, Z0 - .02, Z0 + .13, "dach")
    m.kasten(-T, .02, -T, .005, Z0, DACH0 + .01, "dach")                               # Kopfleiste an der Ecke
    # vorstehendes Ende der Schilfwand: Innenseite und Stirn
    for k in range(-10, 2):
        z0, z1 = Z0 + k * B + .005, min(Z0 + (k + 1) * B - .005, DACH0)
        if z1 > z0:
            m.kasten(-VOR, .03, W - T, W - .001, z0, z1, "wand")
    m.kasten(-VOR - .012, -VOR, W - T - .01, W + .004, 1.4, DACH0, "rahmen")


def dachflaeche(m):
    s = (DACH1 - DACH0) / L
    n, v0, v1, u0, u1 = 17, -.09, W + .05, -VOR - .05, L + .07
    z = lambda u, h: DACH0 + s * u + h
    for h, out in ((.0, (0, 0, -1)), (.034, (0, 0, 1))):                                # Schalung, durch die Fugen dunkel
        m.flaeche([(u0 + .03, v0 + .02, z(u0, h)), (u1 - .02, v0 + .02, z(u1, h)), (u1 - .02, v1 - .02, z(u1, h)), (u0 + .03, v1 - .02, z(u0, h))], out, "Schwarz")
    b = (v1 - v0) / n
    for i in range(n):
        v = v0 + b * (i + .5)
        d = .012 * math.sin(i * 2.4)                                                   # Latten nicht ganz gleich lang
        m.balken((u0 + d, v, z(u0, .049)), (u1 + d * .5, v, z(u1, .049)), b - .055, .026, "dach", skip="u")
    for v in (v0 + .012, v1 - .012):                                                   # Randleisten unter den Latten
        m.balken((u0 + .02, v, z(u0, .015)), (u1 - .01, v, z(u1, .015)), .024, .042, "dach", skip="o")
    for u in (u0 + .03, u1 - .03):
        m.balken((u, v0 + .024, z(u, .015)), (u, v1 - .024, z(u, .015)), .03, .042, "rahmen", skip="oe")


def tuer(m):
    u0, u1, z0, z1 = TUER
    r, vorn = .10, -T
    m.flaeche([(u0 + .02, vorn - .004, z0), (u1 - .02, vorn - .004, z0), (u1 - .02, vorn - .004, z1 - .02), (u0 + .02, vorn - .004, z1 - .02)], (0, -1, 0), "Schwarz")
    for a, b in ((u0, u0 + r), (u1 - r, u1)):
        m.kasten(a, b, vorn - .034, vorn, z0 - .12, z1 - r, "rahmen")
    m.kasten(u0, u1, vorn - .034, vorn, z1 - r, z1, "rahmen")
    m.kasten(u0 + .02, u1 - .02, vorn - .05, vorn, SAND - .15, z0 + .012, "dach")          # Schwelle
    a, b, lo, hi, n = u0 + r + .022, u1 - r - .004, z0 + .02, z1 - r - .012, 10          # Blatt, am Band ein breiterer Spalt
    for i in range(n):
        h0, h1 = lo + (hi - lo) * i / n, lo + (hi - lo) * (i + 1) / n - .007
        m.kasten(a, b, vorn - .022, vorn - .004, h0, h1, "wand")
    m.kasten(b - .10, b + .06, vorn - .044, vorn - .034, 2.34, 2.38, "Stahl")            # Überfalle mit Schloss
    m.kasten(b + .012, b + .052, vorn - .062, vorn - .044, 2.27, 2.33, "Stahl")
    # Brett quer vor der Wand: hält den Sand vom Eingang weg
    m.kasten(2.20, 2.245, -1.08, -T, 1.10, 1.86, "wand")
    m.kasten(2.185, 2.26, -1.10, -T, 1.86, 1.885, "dach")
    m.kasten(2.17, 2.275, -1.19, -1.08, 1.10, 1.885, "wand")


def klotz(m):
    v0, v1, u, o = KLOTZ
    lo, hinten = 1.40, .25
    # Gemälde zum Land; was unter den Sand reicht, ist nur Beton
    mitte = o - .8125
    m.bild([(u, v1, mitte), (u, v0, mitte), (u, v0, o), (u, v1, o)], (-1, 0, 0), "B_bild")
    m.bild([(u, v1, lo), (u, v0, lo), (u, v0, mitte), (u, v1, mitte)], (-1, 0, 0), "B_beton")
    m.bild([(u, v0, lo), (hinten, v0, lo), (hinten, v0, o), (u, v0, o)], (0, -1, 0), "B_beton")
    m.bild([(hinten, v1, lo), (u, v1, lo), (u, v1, o), (hinten, v1, o)], (0, 1, 0), "B_beton")
    m.bild([(u, v1, o), (u, v0, o), (hinten, v0, o), (hinten, v1, o)], (0, 0, 1), "B_beton")
    # Rahmenbretter um die Aussparung
    r, g = .09, .012
    for a, b in ((v0 - g - r, v0 - g), (v1 + g, v1 + g + r)):
        m.kasten(-T - .026, -T, a, b, 1.45, o + g, "rahmen")
    m.kasten(-T - .026, -T, v0 - g - r, v1 + g + r, o + g, o + g + r, "rahmen")


def haenger(m):
    u0, u1, v, z = STANGE
    for u in (u0, u1):
        m.kasten(u - .035, u + .035, v - .07, -T, z - .035, z + .035, "dach")
        m.balken((u, -T - .01, z - .27), (u, v + .10, z - .03), .06, .035, "dach", (1, 0, 0))
    stab(m, (u0 - .06, v, z), (u1 + .06, v, z), .013)
    m.bild([(1.12, -T - .006, 3.265), (1.27, -T - .006, 3.265), (1.27, -T - .006, 3.445), (1.12, -T - .006, 3.445)], (0, -1, 0), "B_schild")


def stab(m, p, q, r, n=8):
    p, q = Vector(p), Vector(q)
    R = [Vector((0, math.cos(i * math.tau / n), math.sin(i * math.tau / n))) for i in range(n)]
    for i in range(n):
        a, b = R[i], R[(i + 1) % n]
        m.flaeche([p + a * r, q + a * r, q + b * r, p + b * r], a + b, "Stahl")
    for e, o in ((p, -1), (q, 1)):
        m.flaeche([e + a * r for a in R], (o, 0, 0), "Stahl")


def lage():
    return Matrix.Translation((*ECKE, 0)) @ Matrix.Rotation(RICHTUNG, 4, "Z")


def bauen():
    m = Haus()
    for f in (waende, dachflaeche, tuer, klotz, haenger):
        f(m)
    me = bpy.data.meshes.new("Schuppen")
    me.from_pydata(m.v, [], m.f)
    bild = bild_material()
    namen = [MATERIAL.get(n, "bild") for n in m.mats]
    eigen = list(dict.fromkeys(namen))
    for n in eigen:
        me.materials.append(bild if n == "bild" else bpy.data.materials[n])
    me.polygons.foreach_set("material_index", [eigen.index(namen[i]) for i in m.m])
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", [c for uv in m.uv for c in uv])
    me.update()
    col = bpy.data.collections["Schuppen_Neu"]
    for o in list(col.all_objects):
        bpy.data.objects.remove(o, do_unlink=True)
    o = bpy.data.objects.new("Schuppen", me)
    o.matrix_world = lage()
    col.objects.link(o)
    westen()
    sand()
    return o


def westen():
    """Leihwesten als eigene Art Neu_leihweste (Ursprung = Stange), damit sie im Spiel pendeln (Beach._process)."""
    for o in [o for o in bpy.data.objects if o.name.startswith("Weste_Schuppen_")]:       # erste Fassung mit den Fahrer-Westen
        bpy.data.objects.remove(o, do_unlink=True)
    wurzel = bpy.data.collections["Strand_Objekte"]
    col = bpy.data.collections.get("Neu_leihweste") or bpy.data.collections.new("Neu_leihweste")
    if col.name not in wurzel.children:
        wurzel.children.link(col)
    for o in list(col.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    netze = {}
    for i, (u, gurt, grad) in enumerate(WESTEN):
        name = "leihweste_" + gurt.replace("W_", "").replace("Tuch", "grau").lower()
        if name not in netze:
            alt = bpy.data.meshes.get(name)
            if alt:
                bpy.data.meshes.remove(alt)
            m = _g["Mesh"](0, 0)
            _g["weste"](m, 0, 0, -.076, gurt, 0)
            o = m.build(name)
            netze[name] = o.data
            bpy.data.objects.remove(o, do_unlink=True)
        o = bpy.data.objects.new("Leihweste_%d" % (i + 1), netze[name])
        o["boden"] = False
        o.matrix_world = lage() @ Matrix.Translation((u, STANGE[2], STANGE[3])) @ Matrix.Rotation(math.radians(-90 - grad), 4, "Z")
        col.objects.link(o)


def sand():
    """Sand vor der Tür absenken: eben bis zur Schwelle, seitlich hält ihn das Brett, nach vorne läuft er flach aus. Senkt nur."""
    me = bpy.data.objects["Gelaende_Kern"].data
    co = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    dx, dy = co[:, 0] - ECKE[0], co[:, 1] - ECKE[1]
    u = dx * math.cos(RICHTUNG) + dy * math.sin(RICHTUNG)
    v = -dx * math.sin(RICHTUNG) + dy * math.cos(RICHTUNG)
    s = np.hypot(np.maximum(np.maximum(2.35 - u, u - 3.9), 0), np.maximum(np.maximum(-1.2 - v, v - .3), 0))
    ziel = SAND + .25 * s + .3 * s * s
    m = (s < 2) & (co[:, 2] > ziel) & ~((u < 2.25) & (v > -1.25))
    print("SAND %d Punkte, höchstens %.2f m tiefer" % (m.sum(), (co[m, 2] - ziel[m]).max() if m.any() else 0))
    co[m, 2] = ziel[m]
    me.vertices.foreach_set("co", co.ravel())
    me.update()
