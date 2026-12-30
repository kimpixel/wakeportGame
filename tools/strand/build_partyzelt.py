# Erzeugt das Partyzelt am Strand (weiße PVC-Plane) nach Fotos des Nutzers. Zur Strandseite sind zwei Bahnen immer offen
# (Nutzervorgabe vom 29.12.2026, wie auf dem Foto der Feier): genau hinter der Lücke im Flechtzaun, die Plane ist an die Pfosten gebunden.
#
# Vorschau (aus dem Projektordner):
#   blender -b --factory-startup --python tools/strand/build_partyzelt.py -- VORSCHAU-PRÄFIX
# Im offenen Master: Text mit exec laden (__name__ nicht "__main__") und in_master() aufrufen. Ersetzt nur das Netz, die Lage bleibt.
#
# Maße: Grundriss 10 x 6 m aus zwei Luftbildern (5 Bahnen zu 2 m = 5 Fenster auf dem Foto), Fenster aus dem Foto; Traufe und First
# geschätzt. x = entlang First, +y = Strandseite, Ursprung = Mitte am Boden. Die Wände reichen in den Boden (Hang).
# UV-Ebene "Wind" = Lage auf der Fläche in Metern (u entlang, v ab Boden bzw. Traufe), daraus bewegt BeachProps._build_tarp die Plane.
import math
import sys

import bpy
import numpy as np
from mathutils import Vector

L, W = 10.0, 6.0
BAHN = 2.0                    # Breite einer Bahn = Abstand der Pfosten und Sparren
TRAUFE, FIRST = 2.2, 3.4
TIEF = -0.7                   # so tief reicht die Plane in den Sand
FEN = (0.275, 0.48, 1.725, 1.93)      # Fenster in der Bahn: links, unten, rechts, oben
SPRING = 0.64                 # Ansatz des Bogens (Anteil der Fensterhöhe)
OFFEN = (1, 2)                # offene Bahnen der Strandseite, von außen gesehen von links gezählt (0..4)
SCHRAEG = math.hypot(W / 2, FIRST - TRAUFE)
TW, TH = 1024, 512
# Felder im Bild (Pixel, von unten links): Wand, Dach, Fenster Strandseite, Fenster hinten
WAND, DACH, VORN, HINTEN = (0, 0, 384, 512), (384, 0, 640, 512), (640, 0, 1024, 256), (640, 256, 1024, 512)


# ---------------------------------------------------------------- Textur

def rauschen(rng, w, h, cx, cy):
    g = rng.random((cy + 2, cx + 2))
    x, y = np.arange(w) * cx / w, np.arange(h) * cy / h
    x0, y0 = x.astype(int), y.astype(int)
    fx, fy = x - x0, (y - y0)[:, None]
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    a = g[y0][:, x0] * (1 - fx) + g[y0][:, x0 + 1] * fx
    b = g[y0 + 1][:, x0] * (1 - fx) + g[y0 + 1][:, x0 + 1] * fx
    return a * (1 - fy) + b * fy - 0.5


def bild():
    rng = np.random.default_rng(4)
    img = np.ones((TH, TW, 4), np.float32)

    def feld(f):
        w, h = f[2] - f[0], f[3] - f[1]
        y, x = np.mgrid[0:h, 0:w]
        return w, h, (x + .5) / w, (y + .5) / h

    def linie(d, breite, px):                  # weiche Linie, d = Abstand in m
        return np.clip((breite / 2 - np.abs(d)) / px + .5, 0, 1)

    # Wandbahn: Falten laufen senkrecht, am Rand (Verschnürung am Pfosten) und unten stärker; Schmutz über dem Sand
    w, h, u, v = feld(WAND)
    x, z = u * BAHN, TIEF + v * (TRAUFE - TIEF)
    rand = np.exp(-np.minimum(x, BAHN - x) / .16)
    val = 1 + rauschen(rng, w, h, 26, 3) * (.05 + .20 * rand) + rauschen(rng, w, h, 9, 5) * .07 + rauschen(rng, w, h, 5, 14) * .035
    val *= 1 - .30 * linie(np.minimum(x, BAHN - x) - .008, .02, .006) - .08 * linie(np.minimum(x, BAHN - x) - .07, .012, .006)
    val *= 1 - .42 * np.clip((z - 1.90) / .16, 0, 1)            # Schatten unter der Bogenkante
    schmutz = np.clip((.42 - z) / .75 + rauschen(rng, w, h, 14, 9) * .55, 0, 1) ** 1.4 * .62
    weiss, erde = np.array((.855, .86, .85)), np.array((.60, .54, .45))
    for c in range(3):
        img[WAND[1]:WAND[3], WAND[0]:WAND[2], c] = np.clip(val * (weiss[c] * (1 - schmutz) + erde[c] * schmutz), 0, 1)

    # Dachbahn: fast weiß, Naht an den Sparren, leichte Laufspuren zur Traufe
    w, h, u, v = feld(DACH)
    x = u * BAHN
    val = 1 + rauschen(rng, w, h, 7, 6) * .06 + rauschen(rng, w, h, 40, 3) * .05 * (1 - v)
    val *= 1 - .12 * linie(np.minimum(x, BAHN - x), .03, .01)
    gruen = np.clip(rauschen(rng, w, h, 18, 5) * 1.2 + .25 - v * .5, 0, 1) * .30
    for c, (a, b) in enumerate(zip((.88, .885, .875), (.64, .67, .58))):
        img[DACH[1]:DACH[3], DACH[0]:DACH[2], c] = np.clip(val * (a * (1 - gruen) + b * gruen), 0, 1)

    # Fenster: klare Folie (halb durchsichtig) mit aufgedruckten weißen Sprossen: 4 x 4 Felder, darüber Bogen mit zwei Speichen
    for f, bogen_zu in ((VORN, False), (HINTEN, True)):
        w, h, u, v = feld(f)
        b, hh = FEN[2] - FEN[0], FEN[3] - FEN[1]
        x, z = (u - .5) * b, v * hh
        zs, px = SPRING * hh, .006
        m = np.zeros((h, w))
        unten = np.clip((zs - z) / px + .5, 0, 1)
        for i in range(1, 4):
            m = np.maximum(m, linie(x - (i / 4 - .5) * b, .028, px) * unten)
        for i in range(5):
            m = np.maximum(m, linie(z - max(i / 4 * zs, .008), .028, px))
        m = np.maximum(m, linie(b / 2 - np.abs(x) - .008, .028, px) * unten)
        ra, rb = b / 2 - .012, hh - zs - .02
        r = np.sqrt((x / ra) ** 2 + ((z - zs) / rb) ** 2)
        grad = np.sqrt((x / ra ** 2) ** 2 + ((z - zs) / rb ** 2) ** 2) / np.maximum(r, 1e-3)
        dist = (r - 1) / np.maximum(grad, 1e-3)
        oben = 1 - unten
        m = np.maximum(m, linie(dist, .032, px) * oben)
        for s in (-1, 1):
            q = Vector((s * .60, .80))
            m = np.maximum(m, linie(x * q.y - (z - zs) * q.x, .028, px) * oben * (r < 1) * (x * s > 0))
        if bogen_zu:                                       # hinten ist nur der Bogen durchsichtig, die Ecken sind Plane
            m = np.maximum(m, np.clip(dist / px, 0, 1) * oben)
        trueb = np.clip(rauschen(rng, w, h, 6, 5) * .16 + .58, 0, 1)
        for c, (a, s) in enumerate(zip((.86, .865, .855), (.17, .165, .15))):
            img[f[1]:f[3], f[0]:f[2], c] = a * m + s * (1 - m)
        img[f[1]:f[3], f[0]:f[2], 3] = m + trueb * (1 - m)
    im = bpy.data.images.get("Partyzelt")
    if im is None:
        im = bpy.data.images.new("Partyzelt", TW, TH, alpha=True)
    im.alpha_mode = "CHANNEL_PACKED"
    im.pixels.foreach_set(img.ravel())
    im.update()
    im.pack()
    return im


def material(name, im=None, farbe=(1, 1, 1), rau=.6, durchsichtig=False):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    aus = t.nodes.new("ShaderNodeOutputMaterial")
    p = t.nodes.new("ShaderNodeBsdfPrincipled")
    p.inputs["Roughness"].default_value = rau
    p.inputs["Base Color"].default_value = (*farbe, 1)
    t.links.new(p.outputs[0], aus.inputs[0])
    if im:
        n = t.nodes.new("ShaderNodeTexImage")
        n.image = im
        t.links.new(n.outputs[0], p.inputs["Base Color"])
        if durchsichtig:
            t.links.new(n.outputs[1], p.inputs["Alpha"])
    m.use_backface_culling = False
    if durchsichtig and hasattr(m, "surface_render_method"):
        m.surface_render_method = "BLENDED"
    return m


# ---------------------------------------------------------------- Netz

class Netz:
    def __init__(self):
        self.v, self.f, self.m, self.uv, self.wind, self.glatt = [], [], [], [], [], []

    def flaeche(self, ecken, mat, glatt=True):
        """ecken: je (Nummer, uv, wind)"""
        self.f.append([e[0] for e in ecken])
        self.uv += [e[1] for e in ecken]
        self.wind += [e[2] for e in ecken]
        self.m.append(mat)
        self.glatt.append(glatt)

    def punkt(self, p):
        self.v.append(tuple(p))
        return len(self.v) - 1


def im_feld(f, a, b):
    r = 3
    return ((f[0] + r + a * (f[2] - f[0] - 2 * r)) / TW, (f[1] + r + b * (f[3] - f[1] - 2 * r)) / TH)


def weich(a, b, x):
    t = min(max((x - a) / (b - a), 0), 1)
    return t * t * (3 - 2 * t)


def beule(u, z, laenge, s):
    """Ruhelage der Plane: leicht gewölbt, unten wellig, jede Bahn überlappt die nächste."""
    q = u % BAHN if u < laenge - 1e-6 else BAHN
    lose = 1 - weich(-.2, TRAUFE, z)
    feld = math.sin(math.pi * q / BAHN)
    return feld * (.018 * math.sin(u * 1.7 + s) + .022 * math.sin(u * 5.1 + z * 1.3 + s * 2) * lose + .012 * math.sin(z * 4 + u * 2 + s))


def wand(n, start, richtung, laenge, s, fenster, offen=()):
    """Bahnen einer Wand; start = linke Ecke von außen gesehen, richtung = entlang nach rechts."""
    e = Vector(richtung)
    aussen = e.cross(Vector((0, 0, 1)))
    bahnen = round(laenge / BAHN)
    for k in range(bahnen):
        if k in offen:
            continue
        spiegel = (k + int(s)) % 2 == 1
        punkte = {}

        def ecke(q, z, bild_uv):
            key = (round(q, 4), round(z, 4))
            u = k * BAHN + q
            if key not in punkte:
                lippe = .028 * weich(1.72, 2.0, q) * (1 - weich(.6, TRAUFE, z)) if k < bahnen - 1 and k + 1 not in offen else 0
                punkte[key] = n.punkt(Vector(start) + e * u + Vector((0, 0, z)) + aussen * (beule(u, z, laenge, s) * (0 if q in (0, BAHN) else 1) + lippe))
            return punkte[key], bild_uv, (u, z)

        def plane(q, z):
            a = q / BAHN
            return ecke(q, z, im_feld(WAND, 1 - a if spiegel else a, (z - TIEF) / (TRAUFE - TIEF)))

        if not fenster:
            nx, nz = 5, 7
            g = [[plane(BAHN * i / nx, TIEF + (TRAUFE - TIEF) * j / nz) for i in range(nx + 1)] for j in range(nz + 1)]
            for j in range(nz):
                for i in range(nx):
                    n.flaeche((g[j][i], g[j][i + 1], g[j + 1][i + 1], g[j + 1][i]), 0)
            continue
        nx = nz = 6
        fx, fz = lambda i: FEN[0] + (FEN[2] - FEN[0]) * i / nx, lambda j: FEN[1] + (FEN[3] - FEN[1]) * j / nz
        scheibe = lambda i, j: ecke(fx(i), fz(j), im_feld(fenster, i / nx, j / nz))
        for j in range(nz):
            for i in range(nx):
                n.flaeche((scheibe(i, j), scheibe(i + 1, j), scheibe(i + 1, j + 1), scheibe(i, j + 1)), 1)
        # Plane rundherum: Ringe vom Fensterrand zum Bahnrand
        um = [(i, 0) for i in range(nx)] + [(nx, j) for j in range(nz)] + [(i, nz) for i in range(nx, 0, -1)] + [(0, j) for j in range(nz, 0, -1)]
        ringe = 3
        for r in range(ringe):
            def ring(t, ij):
                i, j = ij
                q, z = BAHN * i / nx, TIEF + (TRAUFE - TIEF) * j / nz
                return plane(fx(i) + (q - fx(i)) * t / ringe if t < ringe else q, fz(j) + (z - fz(j)) * t / ringe if t < ringe else z)
            for a, b in zip(um, um[1:] + um[:1]):
                n.flaeche((ring(r, b), ring(r, a), ring(r + 1, a), ring(r + 1, b)), 0)


def gerafft(n, x, y, u, s):
    """Offene Bahn: die Plane hängt in Falten am Pfosten, auf 1,2 m Höhe mit einem Gurt gebunden. u = Lage des Pfostens (dort bewegt sie sich nicht)."""
    k, hoehen = 26, [TIEF, .0, .25, .55, .85, 1.05, 1.17, 1.23, 1.35, 1.6, 1.9, TRAUFE]
    ringe = []
    for z in hoehen:
        eng = math.exp(-((z - 1.2) / .22) ** 2)                 # am Gurt
        breit = .115 + .035 * weich(1.3, TRAUFE, z) + .02 * (1 - weich(0, .9, z))
        ring = []
        for i in range(k):
            a = math.tau * i / k
            falte = 1 + (.30 - .16 * eng) * math.sin(a * 6 + s + .5 * math.sin(z * 2.1 + s)) + .08 * math.sin(a * 11 + z * 3 + s)
            r = breit * (1 - .48 * eng) * falte
            ring.append((n.punkt((x + math.cos(a) * r * 1.15, y + math.sin(a) * r * .75, z)), a / math.tau, z))
        ringe.append(ring)
    for a, b in zip(ringe, ringe[1:]):
        for i in range(k):
            j = (i + 1) % k
            q = [(a[i], i / k), (a[j], (i + 1) / k), (b[j], (i + 1) / k), (b[i], i / k)]
            n.flaeche([(p[0], im_feld(WAND, w, (p[2] - TIEF) / (TRAUFE - TIEF)), (u, p[2])) for p, w in q], 0)
    # Gurt
    um = [[n.punkt((x + math.cos(math.tau * i / 16) * .083, y + math.sin(math.tau * i / 16) * .056, z)) for i in range(16)] for z in (1.18, 1.22)]
    for i in range(16):
        j = (i + 1) % 16
        n.flaeche([(e, (0, 0), (0, 0)) for e in (um[0][i], um[0][j], um[1][j], um[1][i])], 4)


def dach(n):
    steig = (FIRST - TRAUFE) / (W / 2)
    for seite in (1, -1):
        nx, ny = round(L / BAHN) * 4, 6
        nr = {}

        def p(i, j, bahn):
            u, t = L * i / nx, j / ny
            if (i, j) not in nr:
                durch = -.03 * abs(math.sin(math.pi * u / BAHN)) * math.sin(math.pi * t) + .006 * math.sin(u * 3 + t * 5) * math.sin(math.pi * t)
                nr[i, j] = n.punkt((seite * (L / 2 - u), seite * (W / 2 + .05) * (1 - t), TRAUFE + .02 + (W / 2 * t) * steig + durch))
            return nr[i, j], im_feld(DACH, u / BAHN - bahn, t), (u, SCHRAEG * t)
        for j in range(ny):
            for i in range(nx):
                b = i // 4
                n.flaeche((p(i, j, b), p(i + 1, j, b), p(i + 1, j + 1, b), p(i, j + 1, b)), 2)


def giebel(n):
    """Dreieck über der kurzen Wand, gehört zur Dachplane und bewegt sich nicht."""
    for seite in (1, -1):
        x = seite * (L / 2 + .01)
        nr, nx = {}, 6

        def p(i, oben):
            y = -W / 2 + W * i / nx
            z = TRAUFE + .02 + (FIRST - TRAUFE) * (1 - abs(y) / (W / 2)) * oben
            if (i, oben) not in nr:
                nr[i, oben] = n.punkt((x, y * (1 + .1 / W), z))
            return nr[i, oben], im_feld(DACH, i / nx, (z - TRAUFE) / 2 + .2), (0, TRAUFE)
        for i in range(nx):
            q = [p(i, 0), p(i + 1, 0), p(i + 1, 1), p(i, 1)]
            if i == 0:
                q.pop(3)
            elif i == nx - 1:
                q.pop(2)
            n.flaeche(q if seite > 0 else q[::-1], 0)


def volant(n, start, richtung, laenge):
    """Bogenkante der Dachplane, hängt rundherum über der Wand."""
    e = Vector(richtung)
    aussen = e.cross(Vector((0, 0, 1)))
    teile, seg = round(laenge / .25), 4
    vor = None
    for i in range(teile * seg + 1):
        u = laenge * i / (teile * seg)
        tief = .15 + .05 * math.sin(math.pi * (i % seg) / seg)
        welle = .012 * math.sin(u * 4.3) + .008 * math.sin(u * 11)
        o = Vector(start) + e * u + Vector((0, 0, TRAUFE + .02)) + aussen * .05
        paar = []
        for z, ab in ((0, 0), (-tief, .035 + welle)):
            paar.append((n.punkt(o + Vector((0, 0, z)) + aussen * ab), im_feld(DACH, (u / BAHN) % 1 * .9 + .05, .06 + z * .2), (u, TRAUFE + z)))
        if vor:
            n.flaeche((vor[1], paar[1], paar[0], vor[0]), 3)
        vor = paar


def rohr(n, a, b, r=.024):
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    s = d.cross(Vector((0, 0, 1)) if abs(d.z) < .9 else Vector((1, 0, 0))).normalized()
    t = d.cross(s)
    k = 6
    ring = [[n.punkt(p + (s * math.cos(math.tau * i / k) + t * math.sin(math.tau * i / k)) * r) for i in range(k)] for p in (a, b)]
    null = ((0, 0), (0, 0))
    for i in range(k):
        j = (i + 1) % k
        n.flaeche([(ring[0][i], *null), (ring[0][j], *null), (ring[1][j], *null), (ring[1][i], *null)], 4)


def gestaenge(n):
    y, t, f = W / 2 - .07, TRAUFE - .05, FIRST - .09
    for i in range(round(L / BAHN) + 1):
        x = min(max(-L / 2 + i * BAHN, -L / 2 + .07), L / 2 - .07)
        for s in (1, -1):
            rohr(n, (x, s * y, TIEF), (x, s * y, t))
            rohr(n, (x, s * y, t), (x, 0, f))
    ende = L / 2 - .07
    for q in (0, .5, 1):                       # First, Pfette, Traufe
        for s in ((1,) if q == 0 else (1, -1)):
            rohr(n, (-ende, s * y * q, f + (t - f) * q), (ende, s * y * q, f + (t - f) * q))
    for s in (1, -1):                          # Giebel: Querrohr und zwei Pfosten
        rohr(n, (s * ende, -y, t), (s * ende, y, t))
        for q in (-1, 1):
            rohr(n, (s * ende, q, TIEF), (s * ende, q, t))


def build():
    n = Netz()
    x, y = L / 2, W / 2
    # hintere Fenster zuerst: vom Strand aus liegen die vorderen dann richtig darüber (durchsichtig, ein Netz)
    seiten = [((-x, -y, 0), (1, 0, 0), L, HINTEN), ((x, y, 0), (-1, 0, 0), L, VORN),
              ((x, -y, 0), (0, 1, 0), W, None), ((-x, y, 0), (0, -1, 0), W, None)]
    for i, (start, richtung, laenge, fenster) in enumerate(seiten):
        wand(n, start, richtung, laenge, i * 1.0, fenster, OFFEN if fenster == VORN else ())
        volant(n, start, richtung, laenge)
    for k in range(OFFEN[0], OFFEN[-1] + 2):
        gerafft(n, x - k * BAHN, y - .12, k * BAHN, k * 1.7)
    dach(n)
    giebel(n)
    gestaenge(n)
    im = bild()
    me = bpy.data.meshes.new("partyzelt")
    me.from_pydata(n.v, [], n.f)
    for name, daten in (("UVMap", n.uv), ("Wind", n.wind)):
        me.uv_layers.new(name=name).data.foreach_set("uv", np.array(daten, np.float32).ravel())
    for m in (material("Plane_Wand", im), material("Plane_Fenster", im, rau=.22, durchsichtig=True), material("Plane_Dach", im),
              material("Plane_Volant", im), material("Zelt_Gestaenge", farbe=(.36, .35, .33), rau=.5)):
        me.materials.append(m)
    me.polygons.foreach_set("material_index", n.m)
    me.polygons.foreach_set("use_smooth", n.glatt)
    me.uv_layers.active_index = 0
    me.validate()
    me.update()
    return me


def in_master():
    """Netz im offenen Strand-Master ersetzen; Lage, Drehung und Eigenschaften des Objekts bleiben."""
    assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
    assert not any(len(w.modal_operators) for w in bpy.context.window_manager.windows)
    ob = bpy.data.objects["partyzelt"]
    alt = ob.data
    alt.name = "partyzelt_alt"
    ob.data = build()
    ob.data.name = "partyzelt"
    if alt.users == 0:
        bpy.data.meshes.remove(alt)
    bpy.context.view_layer.update()
    return ob


def boden():
    """Im offenen Master: Sand unter dem Zelt in die Bodenmaske malen (im Luftbild liegt dort das weiße Dach). Füllt nur, was noch
    nicht gemalt ist; nach dem Verschieben des Zelts erneut ausführen."""
    im = bpy.data.images["Strand_Sandmaske"]
    w, h = im.size
    p = np.empty(w * h * 4, np.float32)
    im.pixels.foreach_get(p)
    p = p.reshape(h, w, 4)
    # Pixel -> Blender x, y (wie bodenbild() in build_t1.py)
    u, v = np.meshgrid((np.arange(w) + .5) / w - .5003125, (np.arange(h) + .5) / h - .4975)
    c, i = 3.66969535e-4, 4.98651508e-3
    n = c * c + i * i
    x, y = (u * c - v * i) / n, (u * i + v * c) / n
    m = bpy.data.objects["partyzelt"].matrix_world.inverted()
    a, b = m[0][0] * x + m[0][1] * y + m[0][3], m[1][0] * x + m[1][1] * y + m[1][3]
    neu = (np.abs(a) < 5.4) & (np.abs(b) < 3.4) & (p[..., :3].max(-1) < .3)
    p[neu, :3] = (1, 0, 0)
    im.pixels.foreach_set(p.ravel())
    im.update()
    im.pack()
    print("ZELTBODEN", int(neu.sum()), "Pixel Sand")


if __name__ == "__main__":
    pre = sys.argv[sys.argv.index("--") + 1]
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    ob = bpy.data.objects.new("partyzelt", build())
    sc = bpy.context.scene
    sc.collection.objects.link(ob)
    print("ZELT", len(ob.data.vertices), "Punkte", sum(len(p.vertices) - 2 for p in ob.data.polygons), "Dreiecke")
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, -.14))
    bpy.context.object.data.materials.append(material("Boden", farbe=(.45, .38, .29), rau=1))
    sonne = bpy.data.objects.new("Sonne", bpy.data.lights.new("Sonne", "SUN"))
    sonne.data.energy, sonne.data.angle = 3.0, .02
    sonne.rotation_euler = (math.radians(-48), 0, math.radians(-40))
    sc.collection.objects.link(sonne)
    sc.world = sc.world or bpy.data.worlds.new("Welt")
    sc.world.use_nodes = True
    hg = next(k for k in sc.world.node_tree.nodes if k.type == "BACKGROUND")
    hg.inputs[0].default_value, hg.inputs[1].default_value = (.55, .68, .85, 1), .7
    kam = bpy.data.objects.new("Kamera", bpy.data.cameras.new("Kamera"))
    sc.collection.objects.link(kam)
    sc.camera = kam
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x, sc.render.resolution_y = 1100, 600
    for name, ort, ziel, linse in (("foto4", (3.2, 13.5, 1.5), (.2, 0, 1.55), 38), ("nah", (1.5, 7.5, 1.6), (.5, 3, 1.2), 38),
                                   ("schraeg", (10, 8.5, 5), (0, 0, 1.2), 38), ("innen", (-4.4, 0, 1.5), (3, .4, 2.0), 20)):
        kam.location = ort
        kam.rotation_euler = (Vector(ziel) - Vector(ort)).to_track_quat("-Z", "Y").to_euler()
        kam.data.lens = linse
        sc.render.filepath = f"{pre}_{name}.png"
        bpy.ops.render.render(write_still=True)
