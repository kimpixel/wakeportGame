# Lampen am Strand: LED-Strahler an jeder Palme, Fluter und Leuchten an allen Gebäuden (Art Neu_lampe im Blender-Master).
#
# Vorschau der Modelle:  blender -b --factory-startup --python tools/strand/build_lampen.py -- BILD.png
# Im offenen Master: Text mit exec laden (__name__ nicht "__main__"), dann in_master(). Sind schon Lampen da, werden nur die Netze
# ersetzt, ihre Lage bleibt (Nutzer verschiebt, kopiert, löscht im Master). in_master(neu=True) setzt alle wieder auf lagen().
#
# Das Licht dazu macht das Spiel (scripts/beach_lamps.gd, LIGHTS: je Modell Ort und Richtung im Modell, gleich halten mit hier).
# Alle Modelle leuchten nach +x. Ursprung: Strahler = Boden, Fluter = Befestigung (Wand oder Dachkante), Leuchten = Decke.
#   palmstrahler   Holzpfosten mit Metallkappe, daran unten ein flacher LED-Strahler, der steil nach oben scheint (Fotos des Nutzers)
#   bodenstrahler  derselbe Strahler ohne Pfosten auf einem Fuß
#   fluter         LED-Fluter am Bügel, 40° nach unten (Fotos vom Shop: Dachecken, Vordach)
#   shopfluter     großer Fluter mit hellem Rahmen und offenem Spiegelkasten am Balken der Shop-Stirnwand zu den Duschen (Foto), 20° nach unten
#   hangstrahler   Fluter oben auf einem kurzen Holzpfosten (Foto vom T2-Steg: am Hang links neben der Treppe zum T1-Startdock)
#   deckenleuchte  runde Kellerleuchte
#   leuchtstab     LED-Röhre 1,2 m entlang y
#   mastglas       nur die leuchtenden Gläser für den lichtmast am Zugang (gleiche Lage wie der Mast), ein Kopf grün (strahlt PORT an)
# Leuchtende Flächen: Material "Lampe_Licht" (im Spiel nur im Dunkeln an). Alles starr, der Wind bewegt nichts.
import math
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

STEIL = 68.0                              # Grad über der Waagrechten: Strahler an der Palme
FLACH = 40.0                              # Bodenstrahler (Schilder, Buchstaben)
RUNTER = -40.0                            # Fluter
SHOPFLUTER = -20.0
SCHWARZ, HOLZ, METALL, LICHT, WEISS, GRUEN = range(6)


class Netz:
    def __init__(self):
        self.v, self.f, self.m, self.uv = [], [], [], []

    def flaeche(self, p, mat, uv=None):
        i = len(self.v)
        self.v += [tuple(q) for q in p]
        self.f.append(tuple(range(i, i + len(p))))
        self.m.append(mat)
        self.uv += uv or [(0, 0)] * len(p)

    def kasten(self, m, x, y, z, mat, ohne=""):
        """Kasten im Rahmen m; x, y, z = (von, bis)"""
        P = lambda a, b, c: m @ Vector((x[a], y[b], z[c]))
        for name, e in (("x-", ((0, 1, 0), (0, 0, 0), (0, 0, 1), (0, 1, 1))), ("x+", ((1, 0, 0), (1, 1, 0), (1, 1, 1), (1, 0, 1))),
                        ("y-", ((0, 0, 0), (1, 0, 0), (1, 0, 1), (0, 0, 1))), ("y+", ((1, 1, 0), (0, 1, 0), (0, 1, 1), (1, 1, 1))),
                        ("z-", ((0, 1, 0), (1, 1, 0), (1, 0, 0), (0, 0, 0))), ("z+", ((0, 0, 1), (1, 0, 1), (1, 1, 1), (0, 1, 1)))):
            if name in ohne:
                continue
            k = "xyz".index(name[0]) * .25 + (.12 if name[1] == "+" else 0)
            b = (y[1] - y[0]) if name[0] == "x" else (x[1] - x[0])
            uv = [(k, 0), (k + b, 0), (k + b, z[1] - z[0]), (k, z[1] - z[0])] if mat == HOLZ else None
            self.flaeche([P(*q) for q in e], mat, uv)

    def rohr(self, p, q, r, mat, n=8, deckel=True, r2=None):
        p, q = Vector(p), Vector(q)
        a = (q - p).normalized()
        s = a.cross(Vector((0, 0, 1)) if abs(a.z) < .9 else Vector((1, 0, 0))).normalized()
        t = a.cross(s)
        ring = lambda c, w: [c + (s * math.cos(math.tau * i / n) + t * math.sin(math.tau * i / n)) * w for i in range(n)]
        A, B = ring(p, r), ring(q, r if r2 is None else r2)
        for i in range(n):
            j = (i + 1) % n
            self.flaeche([A[i], A[j], B[j], B[i]], mat)
        if deckel:
            self.flaeche(A[::-1], mat)
            self.flaeche(B, mat)

    def balken_schraeg(self, p, q, dick, hoch, mat):
        """Flacheisen von p nach q, hochkant"""
        p, q = Vector(p), Vector(q)
        a = (q - p).normalized()
        m = Matrix((a, Vector((0, 0, 1)).cross(a), Vector((0, 0, 1)))).transposed().to_4x4()
        m.translation = p
        self.kasten(m, (0, (q - p).length), (-dick / 2, dick / 2), (-hoch / 2, hoch / 2), mat)

    def fertig(self, name, mats):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.v, [], self.f)
        nutzt = sorted(set(self.m))
        for k in nutzt:
            me.materials.append(mats[k])
        me.polygons.foreach_set("material_index", [nutzt.index(k) for k in self.m])
        me.uv_layers.new(name="UVMap").data.foreach_set("uv", [c for u in self.uv for c in u])
        me.update()
        return me


def strahler(n, mitte, grad, b=.23, h=.17, tief=.045):
    """Flacher LED-Strahler, Mitte der Scheibe bei mitte, scheint nach +x und grad nach oben"""
    a = math.radians(grad)
    m = Matrix.Translation(mitte) @ Matrix.Rotation(-a, 4, "Y")                 # x = Lichtrichtung
    n.kasten(m, (-tief, -.004), (-b / 2, b / 2), (-h / 2, h / 2), SCHWARZ, "x+")
    r = .014                                                                     # Rahmen um die Scheibe
    for y, z in (((-b / 2, b / 2), (-h / 2, -h / 2 + r)), ((-b / 2, b / 2), (h / 2 - r, h / 2)),
                 ((-b / 2, -b / 2 + r), (-h / 2 + r, h / 2 - r)), ((b / 2 - r, b / 2), (-h / 2 + r, h / 2 - r))):
        n.kasten(m, (-.004, .004), y, z, SCHWARZ, "x-")
    P = lambda y, z: m @ Vector((-.002, y, z))
    n.flaeche([P(-b / 2 + r, -h / 2 + r), P(b / 2 - r, -h / 2 + r), P(b / 2 - r, h / 2 - r), P(-b / 2 + r, h / 2 - r)], LICHT)
    for i in range(5):                                                           # Kühlrippen
        y = -b * .3 + b * .6 * i / 4
        n.kasten(m, (-tief - .016, -tief), (y - .003, y + .003), (-h * .36, h * .36), SCHWARZ, "x+")
    return m


def kabel(n, punkte, r=.006):
    for p, q in zip(punkte, punkte[1:]):
        n.rohr(p, q, r, SCHWARZ, 5, False)


def palmstrahler():
    n = Netz()
    e = Matrix()
    n.kasten(e, (-.045, .045), (-.045, .045), (-.35, .47), HOLZ, "z-")
    n.kasten(e, (-.053, .053), (-.053, .053), (.462, .486), METALL, "z+")       # Kappe: flache Pyramide
    k = [Vector((x, y, .486)) for x, y in ((-.053, -.053), (.053, -.053), (.053, .053), (-.053, .053))]
    for i in range(4):
        n.flaeche([k[i], k[(i + 1) % 4], Vector((0, 0, .508))], METALL)
    strahler(n, (.165, 0, .115), STEIL)
    n.kasten(e, (.045, .10), (-.02, .02), (.045, .075), SCHWARZ)                 # Halter am Pfosten
    kabel(n, [(.13, .07, .06), (.10, .10, .035), (.05, .11, .012), (-.02, .10, -.03)])
    return n


def bodenstrahler():
    n = Netz()
    e = Matrix()
    strahler(n, (.03, 0, .15), FLACH, .26, .19)
    for s in (-1, 1):
        n.kasten(e, (-.022, .012), (s * .14 - .004, s * .14 + .004), (-.02, .15), SCHWARZ)
    n.kasten(e, (-.09, .09), (-.15, .15), (-.03, .012), SCHWARZ, "z-")
    kabel(n, [(-.03, .03, .10), (-.12, .06, .03), (-.20, .05, .008), (-.32, .10, -.03)])
    return n


def fluter():
    n = Netz()
    e = Matrix()
    n.kasten(e, (0, .012), (-.05, .05), (-.03, .07), SCHWARZ)
    n.kasten(e, (.012, .10), (-.012, .012), (.005, .03), SCHWARZ)
    strahler(n, (.175, 0, -.01), RUNTER, .27, .20, .05)
    kabel(n, [(.12, .04, .03), (.06, .05, -.02), (.005, .04, -.02)])
    return n


def shopfluter():
    """Rahmen 30 x 24 cm: außen helles Alu, innen schwarz, dahinter ein Spiegelkasten aus vier schrägen Flächen mit der Lampe in der Mitte.
    Spiegel und Lampe sind "Lampe_Licht": am Tag silberweiß wie auf dem Foto, im Dunkeln leuchten sie."""
    n = Netz()
    e = Matrix()
    b, h, t = .30, .24, .10
    m = Matrix.Translation((.17, 0, 0)) @ Matrix.Rotation(-math.radians(SHOPFLUTER), 4, "Y")
    def rahmen(vorn, hinten, b, h, r, mat):
        for y, z in (((-b / 2, b / 2), (-h / 2, -h / 2 + r)), ((-b / 2, b / 2), (h / 2 - r, h / 2)),
                     ((-b / 2, -b / 2 + r), (-h / 2 + r, h / 2 - r)), ((b / 2 - r, b / 2), (-h / 2 + r, h / 2 - r))):
            n.kasten(m, (hinten, vorn), y, z, mat)
    rahmen(.0, -.030, b, h, .013, METALL)
    rahmen(-.004, -.030, b - .026, h - .026, .017, SCHWARZ)
    ecken = lambda x, b, h: [m @ Vector((x, y * b / 2, z * h / 2)) for y, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    V, H = ecken(-.008, b - .058, h - .058), ecken(-.022, .080, .058)            # flach, sonst verdecken sich die Seiten schräg gesehen
    for i in range(4):
        n.flaeche([V[i], V[(i + 1) % 4], H[(i + 1) % 4], H[i]], LICHT)
    n.flaeche(H, LICHT)
    n.kasten(m, (-.022, -.017), (-.017, .017), (-.013, .013), METALL, "x-")
    n.flaeche([m @ Vector((-.0165, y * .013, z * .009)) for y, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))], LICHT)
    A, B = ecken(-.030, b - .012, h - .012), ecken(-t, b * .56, h * .56)         # Gehäuse, hinten schmaler
    for i in range(4):
        n.flaeche([A[(i + 1) % 4], A[i], B[i], B[(i + 1) % 4]], METALL)
    n.flaeche(B[::-1], METALL)
    for i in range(6):                                                           # Kühlrippen
        y = -b * .24 + b * .48 * i / 5
        n.kasten(m, (-t - .016, -t), (y - .003, y + .003), (-h * .24, h * .24), METALL, "x+")
    n.kasten(e, (0, .010), (-.09, .09), (-.035, .035), METALL)                   # Bügel: Platte am Balken, zwei Arme, Schrauben
    for s in (-1, 1):
        n.balken_schraeg((.008, s * .085, 0), (.125, s * (b / 2 + .008), .0), .006, .030, METALL)
        n.rohr((.125, s * (b / 2 + .001), .0), (.125, s * (b / 2 + .020), .0), .012, SCHWARZ, 8)
    # Kabel: kurze durchhängende Schlaufe hinter dem Gehäuse in die Wand (keine lange gerade Leitung, sah wie eine Stange aus; Nutzer)
    a, b = Vector((.062, .02, -.035)), Vector((-.004, -.035, -.105))
    p = [a.lerp(b, i / 8) + Vector((.012, 0, -.030)) * math.sin(math.pi * i / 8) for i in range(9)]
    for q, r in zip(p, p[1:]):
        n.rohr(q, r, .0045, SCHWARZ, 6, False)
    return n


def hangstrahler():
    n = Netz()
    e = Matrix()
    n.kasten(e, (-.04, .04), (-.04, .04), (-.35, .56), HOLZ, "z-")
    n.kasten(e, (-.047, .047), (-.047, .047), (.552, .572), METALL)
    n.kasten(e, (.04, .145), (-.012, .012), (.495, .52), SCHWARZ)                # Halter am Pfosten
    strahler(n, (.215, 0, .48), RUNTER, .27, .20, .05)
    kabel(n, [(.16, .04, .52), (.09, .06, .44), (.045, .05, .30), (.045, .05, .05), (.03, .08, -.03)])
    return n


def deckenleuchte():
    n = Netz()
    n.rohr((0, 0, .03), (0, 0, -.035), .115, SCHWARZ, 16)
    n.rohr((0, 0, -.034), (0, 0, -.075), .098, LICHT, 16, False, .080)
    n.rohr((0, 0, -.075), (0, 0, -.092), .080, LICHT, 16, True, .040)
    for a in (0, math.pi / 2):                                                    # Schutzgitter
        d = Vector((math.cos(a), math.sin(a), 0))
        kabel(n, [d * .112 + Vector((0, 0, -.03)), d * .092 + Vector((0, 0, -.083)), d * .03 + Vector((0, 0, -.103)),
                  -d * .03 + Vector((0, 0, -.103)), -d * .092 + Vector((0, 0, -.083)), -d * .112 + Vector((0, 0, -.03))], .004)
    return n


def leuchtstab():
    n = Netz()
    e = Matrix()
    n.kasten(e, (-.035, .035), (-.62, .62), (-.03, .005), WEISS)
    n.kasten(e, (-.028, .028), (-.60, .60), (-.062, -.03), LICHT, "z+")
    for s in (-1, 1):
        n.kasten(e, (-.036, .036), (s * .62 - .02, s * .62 + .02), (-.064, .006), WEISS)
    return n


def mastglas():
    """Gläser vor den zwei LED-Köpfen und dem kleinen Fluter des lichtmast (build_zugang.py); einer strahlt PORT grün an (Foto)"""
    n = Netz()
    for x, dreh, mat in ((-.02, -35, LICHT), (.16, 40, GRUEN)):
        m = Matrix.Translation((x, -.06, 1.86)) @ Matrix.Rotation(math.radians(dreh), 4, "Z")
        for r, k in ((0, 1), (.055, 6)):
            for j in range(k):
                c = Vector((r * math.cos(math.tau * j / 6), -.279, r * math.sin(math.tau * j / 6)))
                n.flaeche([m @ (c + Vector((math.cos(math.tau * i / 8), 0, math.sin(math.tau * i / 8))) * .021) for i in range(8)], mat)
    n.flaeche([(.168, y, z) for y, z in ((-.06, .64), (.05, .64), (.05, .73), (-.06, .73))], LICHT)
    return n


MODELLE = {"palmstrahler": palmstrahler, "bodenstrahler": bodenstrahler, "fluter": fluter, "shopfluter": shopfluter, "hangstrahler": hangstrahler, "deckenleuchte": deckenleuchte,
           "leuchtstab": leuchtstab, "mastglas": mastglas}


# ---------------------------------------------------------------- Material

def material(name, farbe, rau, metall=0.0, bild=None, licht=None):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    aus, p = t.nodes.new("ShaderNodeOutputMaterial"), t.nodes.new("ShaderNodeBsdfPrincipled")
    p.inputs["Base Color"].default_value = (*farbe, 1)
    p.inputs["Roughness"].default_value = rau
    p.inputs["Metallic"].default_value = metall
    t.links.new(p.outputs[0], aus.inputs[0])
    if licht:
        p.inputs["Emission Color"].default_value = (*licht, 1)
        p.inputs["Emission Strength"].default_value = 1
    if bild:
        n = t.nodes.new("ShaderNodeTexImage")
        n.image = bild
        t.links.new(n.outputs[0], p.inputs["Base Color"])
    m.use_backface_culling = False
    return m


def holzbild():
    """Kantholz: Maserung entlang v, 1 m je Bild"""
    w, h = 128, 256
    rng = np.random.default_rng(11)
    x = np.arange(w)
    spalte = np.zeros(w)
    for k in range(1, 9):
        spalte += np.sin(math.tau * (k * 3 * x / w + rng.random())) * rng.uniform(.3, 1) / k ** .4
    zeile = np.cumsum(rng.normal(size=(h, 1)), 0) * .02
    zeile -= np.linspace(0, zeile[-1, 0], h)[:, None]
    g = np.stack([np.roll(spalte, int(round(3 * math.sin(math.tau * i / h)))) for i in range(h)]) * .09 + zeile * .15 + rng.normal(size=(h, w)) * .025
    a = np.ones((h, w, 4), np.float32)
    a[..., :3] = np.clip(np.array((.60, .47, .33)) * (1 + g[..., None]), 0, 1)
    im = bpy.data.images.get("lampe_holz") or bpy.data.images.new("lampe_holz", w, h)
    im.pixels.foreach_set(a.ravel())
    im.update()
    im.pack()
    return im


def materialien():
    return [material("Lampe_Schwarz", (.022, .023, .026), .55), material("Lampe_Holz", (1, 1, 1), .85, bild=holzbild()),
            material("Lampe_Metall", (.55, .60, .66), .35), material("Lampe_Licht", (.85, .86, .84), .25, licht=(1.0, .86, .66)),
            material("Lampe_Weiss", (.75, .76, .76), .5),
            material("Lampe_Gruen", (.55, .85, .6), .25, licht=(.03, 1.0, .16))]


# ---------------------------------------------------------------- Lage im Master (Blender-Koordinaten)

ECKE, GRAD = (29.36, 20.16), math.radians(14)                 # Shop: Terrain.SHOP_CORNER, SHOP_YAW (Spiel x, z)


def haus(u, w):
    """Hauskoordinaten des Shops (u entlang der Front, w nach hinten) -> Blender x, y"""
    s, c = math.sin(GRAD), math.cos(GRAD)
    return Vector((ECKE[0] - u * s + w * c, -(ECKE[1] + u * c + w * s)))


FRONT = math.degrees(math.atan2(math.sin(GRAD), -math.cos(GRAD)))      # Blickrichtung aus dem Shop


def treffer(namen, p, r):
    """nächster Treffer auf den Objekten von p in Richtung r (Welt)"""
    beste = None
    for name in namen:
        o = bpy.data.objects[name]
        inv = o.matrix_world.inverted()
        ok, l, _n, _i = o.ray_cast(inv @ Vector(p), (inv.to_3x3() @ Vector(r)).normalized())
        if ok:
            w = o.matrix_world @ l
            if beste is None or (w - Vector(p)).length < (beste - Vector(p)).length:
                beste = w
    return beste


def boden(x, y):
    return treffer([o.name for o in bpy.data.collections["Gelaende"].objects if o.type == "MESH"], (x, y, 40), (0, 0, -1)).z


def decke(name, namen, p, z, grad=0):
    """Leuchte unter die Decke über dem Punkt p, gesucht ab Höhe z; an Schrägen so tief, dass nichts durchs Dach ragt"""
    a = math.radians(grad)
    lang, breit = (.64, .05) if name == "leuchtstab" else (.12, .12)
    t = [treffer(namen, (p[0] + math.cos(a) * i * breit - math.sin(a) * j * lang, p[1] + math.sin(a) * i * breit + math.cos(a) * j * lang, z), (0, 0, 1))
         for i in (-1, 0, 1) for j in (-1, 0, 1)]
    assert t[4], (name, tuple(p), z)
    return (name, p[0], p[1], min(q.z for q in t if q and q.z > t[4].z - .35) - .025, grad)


def dachkante(namen, p, grad):
    t = treffer(namen, (p[0], p[1], 25), (0, 0, -1))
    assert t, tuple(p)
    return ("fluter", p[0], p[1], t.z + .03, grad)


def stirnwand():
    """shopfluter am oberen Balken der Stirnwand zu den Duschen, dicht an der Ecke zum Strand"""
    p, r = haus(-16, 3.86), haus(-14, 3.86) - haus(-16, 3.86)
    oben = treffer(["Reihe_links"], (*haus(-14.41, 3.86), 25), (0, 0, -1)).z
    t = treffer(["Reihe_links"], (p.x, p.y, oben - .10), (r.x, r.y, 0))
    return ("shopfluter", t.x, t.y, oben - .10, math.degrees(math.atan2(-r.y, -r.x)))


def lokal(name, x, y):
    return (bpy.data.objects[name].matrix_world @ Vector((x, y, 0))).to_2d()


# Laufwege von Ava, Gästen und Steuermännern (Spiel x, z), dort steht kein Pfosten
WEGE = [[(27.5, 22.6), (27.5, 20.2), (28.75, 18.75), (29.5, 15.5), (30.9, 13.1), (31.3, 11.25), (33.2, -3.0)],
        [(27.5, 22.8), (25.5, 17.75), (25.0, 4.75), (22.75, 2.45)], [(25.5, 17.75), (25.95, 1.85)], [(25.5, 17.75), (28.45, 1.15)],
        [(28.1, 23.75), (21.5, 18.75), (15.3, 15.3), (10.25, 9.0), (8.75, 6.0), (7.7, 5.35)], [(21.5, 18.75), (13.5, 14.5), (11.0, 14.6)],
        [(15.3, 15.3), (11.75, 11.0), (9.5, 11.0), (8.8, 11.75)],
        [(28.1, 23.75), (24.0, 18.75), (18.0, 11.0), (12.8, 9.4), (12.1, 5.0), (9.4, 2.9), (6.25, .1)],
        [(24.7, 7.9), (20.5, 5.6), (16.0, 5.2), (11.4, 5.6), (8.6, 9.0), (11.4, 6.6), (16.0, 6.4), (20.4, 6.4)],
        [(24.5, 21.4), (23.2, 17.4), (23.0, 12.4), (19.2, 9.0), (14.6, 6.9), (9.6, 4.6), (9.0, 3.6), (14.9, 6.2), (19.9, 8.6), (23.4, 12.0)]]


def frei(p, palme):
    """Abstand zu Möbeln, Ausrüstung und Laufwegen"""
    d = 9.0
    for c in bpy.data.collections["Strand_Objekte"].children:
        if c.name in ("Neu_pflanze", "Neu_palme", "Neu_lampe", "Neu_zaun", "Neu_stein"):
            continue
        for o in c.objects:
            if o.type == "MESH" and max(o.dimensions.xy) < 3:
                d = min(d, (o.matrix_world.translation.to_2d() - p).length - max(o.dimensions.xy) / 2)
    for w in WEGE:
        for a, b in zip(w, w[1:]):
            a, b = Vector((a[0], -a[1])), Vector((b[0], -b[1]))
            t = max(0, min(1, (p - a).dot(b - a) / (b - a).length_squared))
            d = min(d, (a + (b - a) * t - p).length)
    return d


def palmlage(p):
    """Strahler einer Strand-Palme (Nutzer): 65 cm oberhalb, also auf der Seite zum Shop, Licht in Richtung See (Schwimmsteg_8).
    Steht dort etwas oder läuft ein Weg durch, höchstens so weit um den Stamm herum, bis 60 cm frei sind (bis 50°)."""
    d = bpy.data.objects["Schwimmsteg_8"].matrix_world.translation.to_2d() - p
    w0 = math.atan2(d.y, d.x)
    platz = lambda w: p - Vector((math.cos(w), math.sin(w))) * .65
    ab = sorted(range(-50, 51, 5), key=abs)
    grad = next((g for g in ab if frei(platz(w0 + math.radians(g)), p) >= .6), None)
    if grad is None:
        grad = max(ab, key=lambda g: frei(platz(w0 + math.radians(g)), p))
    w = w0 + math.radians(grad)
    q = platz(w)
    return q.x, q.y, boden(*q), math.degrees(w)


def palmstrahler_setzen():
    """Setzt im offenen Master nur die Strahler der Strand-Palmen (nicht Zugang) neu auf palmlage, alle anderen Lampen bleiben."""
    palmen = [o for o in bpy.data.collections["Neu_palme"].objects if "zugang" not in o.name]
    for o in bpy.data.collections["Neu_lampe"].objects:
        if o.data.name != "palmstrahler":
            continue
        l = o.matrix_world.translation.to_2d()
        p = min((a.matrix_world.translation.to_2d() for a in palmen), key=lambda a: (a - l).length)
        x, y, z, grad = palmlage(p)
        o.location, o.rotation_euler = (x, y, z), (0, 0, math.radians(grad))
        print(o.name, round(x, 2), round(y, 2), round(z, 2), round(grad), "frei", round(frei(Vector((x, y)), p), 2))


def lagen():
    out = []
    # 1. jede Palme: Pfosten auf der Shop-Seite, Licht zum See (palmlage); am Zugang Strahler ohne Pfosten (Foto)
    for o in bpy.data.collections["Neu_palme"].objects:
        p = o.matrix_world.translation.to_2d()
        if "zugang" in o.name:
            q = p + Vector((-.45, -1.0)).normalized() * .95
            out.append(("bodenstrahler", q.x, q.y, boden(*q), math.degrees(math.atan2(p.y - q.y, p.x - q.x))))
            continue
        out.append(("palmstrahler", *palmlage(p)))
    # 2. Shop: Fluter an beiden Dachecken und über dem linken Flügel (Fotos), Leuchte unter jedem Vordach, Umkleide
    out += [dachkante(["Erdgeschoss"], haus(.25, .06), FRONT + 25), dachkante(["Erdgeschoss"], haus(7.2, .06), FRONT - 25)]
    out += [dachkante(["Reihe_links"], haus(-6.0, 3.62), FRONT)]
    for x, y in ((28.62, -21.46), (28.07, -23.8), (27.50, -26.08)):
        out.append(decke("deckenleuchte", ["Vordaecher"], (x, y), 6.5))
    for u, w in ((8.7, 1.2), (8.7, 4.2)):
        out.append(decke("leuchtstab", ["Seitendach"], haus(u, w), 6.2, 14))
    out += [decke("deckenleuchte", ["Shop_Lager"], haus(u, w), 6.2) for u, w in ((1.23, 9.1), (6.01, 9.1))]      # Lager hinter dem Shop, am Sparren
    # 3. T1 und T2: Raum, Veranda, Fluter an der Dachkante auf den Startsteg
    out += [decke("deckenleuchte", ["T1_Huette"], p, 5.6) for p in ((33.4, 5.2), (34.6, 7.6), (31.4, 6.2))]
    out.append(dachkante(["T1_Huette"], (33.6, 8.75), 105))
    out += [decke("deckenleuchte", ["Starthaus_T2"], p, 3.0) for p in ((.6, 3.3), (4.3, 3.3))]
    out.append(dachkante(["Starthaus_T2"], (2.6, 5.75), 86))
    # 4. Grillhütte: offener Teil und über dem Grill; Außenbar: je Flügel eine; Pipi-Boxen: Waschplatz, Pissoir, beide Toiletten
    out += [decke("deckenleuchte", ["grillhuette.001"], lokal("grillhuette.001", x, y), 5.9 if y > -4 else 6.3) for x, y in ((.3, 3.0), (.3, -.3), (-.2, -3.9))]
    z = bpy.data.objects["aussenbar"].location.z
    out += [decke("deckenleuchte", ["aussenbar"], lokal("aussenbar", x, y), z + 2.0) for x, y in ((1.7, 1.9), (-1.0, 1.7))]
    z = bpy.data.objects["pipiboxen"].location.z
    out += [decke("deckenleuchte", ["pipiboxen"], lokal("pipiboxen", x, y), z + 1.75) for x, y in ((-1.2, 1.3), (.8, .8), (3.0, 1.0), (6.0, .8))]
    # 5. Partyzelt: zwei LED-Röhren unter dem First
    o = bpy.data.objects["partyzelt"]
    g = math.degrees(o.matrix_world.to_euler().z)
    for x in (-2.5, 2.5):
        p = lokal("partyzelt", x, 0)
        out.append(("leuchtstab", p.x, p.y, o.location.z + 2.93, g + 90))
    # 6. Holzschuppen: Fluter über der Tür
    n = Vector((.1763, .9843))
    p = Vector((.35, -16.2))
    t = treffer(["Schuppen"], (p.x + n.x, p.y + n.y, 3.25), (-n.x, -n.y, 0))
    out.append(("fluter", t.x, t.y, t.z, 80))
    # 7. Ende der Shop-Holzwand: der helle warme Fluter, den man vom Eingang aus am Ende des Wegs sieht (Foto)
    out.append(stirnwand())
    # 8. Zugang: Gläser im Lichtmast (Foto), Strahler vor WAKE (PORT strahlt der Mast grün an) und am Fuß des Wegweisers (Foto)
    for o in bpy.data.collections["Neu_zugang"].objects:
        l, g = o.matrix_world.translation, math.degrees(o.matrix_world.to_euler().z)
        if o.name.startswith("lichtmast"):
            out.append(("mastglas", l.x, l.y, l.z, g))
        for name, ab in (("schriftzug_wake", 1.7), ("wegweiser_strand", .75)):
            if o.name.startswith(name):
                q = l + o.matrix_world.to_3x3() @ Vector((0, -ab, 0))
                out.append(("bodenstrahler", q.x, q.y, boden(q.x, q.y), g + 90))
    return out


def in_master(neu=False):
    assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
    assert not any(len(w.modal_operators) for w in bpy.context.window_manager.windows)
    col = bpy.data.collections.get("Neu_lampe")
    if col is None:
        col = bpy.data.collections.new("Neu_lampe")
        bpy.data.collections["Strand_Objekte"].children.link(col)
        neu = True
    mats = materialien()
    netze = {}
    for name, bau in MODELLE.items():
        alt = bpy.data.meshes.get(name)
        me = bau().fertig(name + "_n", mats)
        if alt:
            alt.user_remap(me)
            bpy.data.meshes.remove(alt)
        me.name = name
        netze[name] = me
    if neu:
        for o in list(col.objects):
            bpy.data.objects.remove(o)
        for name, x, y, z, grad in lagen():
            o = bpy.data.objects.new(name + ".001", netze[name])
            o.location = (x, y, z)
            o.rotation_euler = (0, 0, math.radians(grad))
            o["boden"] = name in ("palmstrahler", "bodenstrahler", "hangstrahler")
            col.objects.link(o)
    bpy.context.view_layer.update()
    return {k: sum(1 for o in col.objects if o.data == me) for k, me in netze.items()}


if __name__ == "__main__":
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    sc = bpy.context.scene
    mats = materialien()
    for i, (name, bau) in enumerate(MODELLE.items()):
        o = bpy.data.objects.new(name, bau().fertig(name, mats))
        o.location = (0, i * .75 - 1.6, {"fluter": .4, "shopfluter": .5, "deckenleuchte": .5, "leuchtstab": .9, "mastglas": -1.4}.get(name, 0))
        if name == "leuchtstab":
            o.rotation_euler.z = math.pi / 2
        sc.collection.objects.link(o)
        print("LAMPE", name, sum(len(p.vertices) - 2 for p in o.data.polygons), "Dreiecke")
    bpy.ops.mesh.primitive_plane_add(size=20)
    s = bpy.data.objects.new("Sonne", bpy.data.lights.new("Sonne", "SUN"))
    s.data.energy, s.rotation_euler = 2.5, (math.radians(40), 0, math.radians(120))
    sc.collection.objects.link(s)
    sc.world = sc.world or bpy.data.worlds.new("Welt")
    k = bpy.data.objects.new("Kamera", bpy.data.cameras.new("Kamera"))
    k.location = (3.2, -1.6, 1.3)
    k.rotation_euler = (Vector((0, .1, .25)) - k.location).to_track_quat("-Z", "Y").to_euler()
    k.data.lens = 38
    sc.collection.objects.link(k)
    sc.camera = k
    sc.render.resolution_x, sc.render.resolution_y = 1400, 700
    sc.render.filepath = sys.argv[sys.argv.index("--") + 1]
    bpy.ops.render.render(write_still=True)
