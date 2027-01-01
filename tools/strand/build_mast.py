# Erzeugt die beiden Ufer-Masten (Motormasten) der Seilanlagen samt Betonblöcken der Stützseile:
# mast.glb und mast.json. Vorlage: Fotos vom Wakeport. Alles per Skript, Textur selbst gemalt.
#
# Aufruf (aus dem Projektordner):
#   blender -b --factory-startup --python tools/strand/build_mast.py
#
# Objekte: mast_t1, mast_t2 (je mit Stützseilen), mast_t1_fern, mast_t2_fern (grob),
# Der Beton von ankerblock_t2 kommt im Master aus build_ankerblock.py (scharf, PBR; Streifen nur auf einer Seite), nicht von hier.
#          ankerblock_t1 (Fassade wie der Shop, oben Rohbeton), ankerblock_t2 (Rohbeton, oben Dielen),
#          mast_rolle (gelbe Treibscheibe, eigenes Objekt, weil sie sich dreht: um die x-Achse, Ursprung = Achse;
#          Seil läuft oben bei +ROPE_R und unten bei −ROPE_R heraus, beide Stränge bei x = 0).
#
# Maße im Skript in Spielkoordinaten (x quer zum Seil, y hoch, −z zum See); P() rechnet nach Blender um.
# Masten: Mastachse x = z = 0, Seilhöhe y = HEAD. T2 steht mit y = 0 auf der Wasserfläche; T1 ist in echt gleich
# gebaut, nur ohne das unterste Leiterstück, und steht höher (mast.json "y").
import json
import math
import os
import struct

import bmesh
import blf
import bpy
import imbuf
from mathutils import Vector as V

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "buildings", "strand")

HEAD = 10.0                 # Seilhöhe im Modell (Lake.CABLE_Y)
LADDER_TOP = 9.75           # Oberkante der Leitern
TOP_X, SPREAD = 0.19, 0.2364   # halber Beinabstand oben, Zunahme je Meter nach unten
RAIL_Z = 0.265              # halbe Leiterbreite (Holm-Mitte)
ROPE_R = 0.18               # Rillenradius der Rolle
PLATE_X = 0.12              # Seitenbleche des Lagerbocks
MOT = PLATE_X - 0.215       # Motor sitzt am rechten Seitenblech
PITCH = 0.30                # Sprossenabstand
T1_HEIGHT = 6.5             # T1: Seilhöhe über dem Sand (aus Fotos: gut 21 Sprossen, T2 gut 28)
# Betonblöcke (Spielkoordinaten x, z, Drehung in Grad um y): T1 direkt am Zaun links neben der Shop-Terrasse, Kanten
# in Seilrichtung, also leicht schräg zum Zaun (Nutzer; Foto, Stelle der früheren Kiste im Shop-Modell); T2 aus
# dem amtlichen Luftbild (Schatten des Mastes), einem Kameraschwenk und einem Foto von hinten, auf ca. 0,2 m (vom Nutzer freigegeben;
# die frühere Lage aus dem Google-Bild war gut 1 m zu weit Richtung T1: das Bild liegt dort versetzt)
T2_MAST = (2.15, 1.1)      # Lake.MAST_T2: wirkliche Stelle, nicht der Ursprung aus den Geodaten
T2_END = (0.0, -232.57)     # Lake.MAST_B_Z
BLOCK_POS = {"t1": (33.48, 14.42, -0.895), "t2": (2.4, 10.2, 0.527)}
ANCHOR = {"t1": (-0.25, 0.12), "t2": (0.0, 0.10)}         # Fuß der Ankereisen im Block: x, Abstand von der Vorderkante
PLATTE = {"t2": (1.61, 1.92)}                             # Höhe der Fußplatten (links, rechts) auf dem im Master geformten Sand; sonst Geodaten
BLOCK_DOWN = {"t1": 0.0, "t2": 0.10}                   # so viel sitzt der Block tiefer als das Gelände der Geodaten (T2: Nutzer)
BLOCK = {"t1": (1.6, 1.4, 1.6), "t2": (1.6, 1.25, 1.6)}   # Breite x, Höhe, Länge z: quadratisch (Nutzer)

# --- Gelände (wie scripts/geo.gd) ---------------------------------------------------------------
GEO = json.load(open(os.path.join(ROOT, "assets/geo/geo.json"), encoding="utf-8"))
TERR = open(os.path.join(ROOT, "assets/geo/terrain.bin"), "rb").read()
M, AR = GEO["masts"], GEO["area"]
O = M["t2_start"]
_d = V((M["t2_end"][0] - O[0], M["t2_end"][1] - O[1])).normalized()


def to_game(p):
    e, n = p[0] - O[0], p[1] - O[1]
    return e * _d.y - n * _d.x, -(e * _d.x + n * _d.y)


def height(x, z):
    fc = -z * _d.x + x * _d.y + O[0] - AR["e0"] - 0.5
    fr = AR["n1"] - (-z * _d.y - x * _d.x + O[1]) - 0.5
    c, r = math.floor(fc), math.floor(fr)
    u, v = fc - c, fr - r

    def s(cc, rr):
        return struct.unpack_from("<H", TERR, (rr * AR["w"] + cc) * 2)[0] * 0.001 - 20.0
    return (s(c, r) * (1 - u) + s(c + 1, r) * u) * (1 - v) + (s(c, r + 1) * (1 - u) + s(c + 1, r + 1) * u) * v


# --- Textur: ein Bild, Spalten je Werkstoff, in v kachelbar -------------------------------------
TEX = 512
#        Spalte: (x0, Breite in Pixeln)
COL = {"rail": (0, 64), "zinc": (64, 64), "deck": (128, 128), "dark": (256, 48), "concrete": (304, 80),
       "red": (384, 16), "yellow": (400, 16), "rust": (416, 16), "black": (432, 16), "sign": (448, 64),
       "wood1": (448, 32), "wood2": (480, 32)}      # Fassadenbretter: über dem Schild, nur v 0,27..0,98


def make_texture():
    import numpy as np
    rng = np.random.default_rng(7)
    img = np.zeros((TEX, TEX, 3))
    yy, xx = np.mgrid[0:TEX, 0:TEX]

    def noise(w, cells_y, cells_x):
        """weiches Rauschen, in y kachelbar"""
        g = rng.random((cells_y, cells_x + 1))
        y = np.arange(TEX) / TEX * cells_y
        x = np.arange(w) / w * cells_x
        y0, x0 = y.astype(int), x.astype(int)
        fy, fx = (y - y0)[:, None], (x - x0)[None, :]
        fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
        a, b = g[y0 % cells_y], g[(y0 + 1) % cells_y]
        return (a[:, x0] * (1 - fx) + a[:, x0 + 1] * fx) * (1 - fy) + (b[:, x0] * (1 - fx) + b[:, x0 + 1] * fx) * fy

    def put(name, rgb, f):
        x0, w = COL[name]
        img[:, x0:x0 + w] = np.array(rgb) * f[..., None]

    def zinc(w):
        return 0.86 + 0.16 * noise(w, 12, 3) + 0.08 * noise(w, 50, 10)
    put("zinc", (0.54, 0.555, 0.555), zinc(64))
    f = zinc(64)
    f[:, :4] *= 0.8
    f[:, -4:] *= 0.8
    put("rail", (0.54, 0.555, 0.555), f)
    # Sprossenloch (eine Kachel = PITCH = 512 px, 64 px = 0,12 m) und zwei kleine Bolzenlöcher
    for cx, cy, rad in ((32, 256, 0.019), (20, 60, 0.008), (44, 60, 0.008)):
        q = ((xx[:, :64] + 0.5 - cx) / 64 * 0.12) ** 2 + ((yy[:, :64] + 0.5 - cy) / 512 * PITCH) ** 2
        img[:, :64][q < rad * rad] = (0.05, 0.055, 0.06)
    # Riffeldielen, 4 Bretter nebeneinander, verwittert
    f = 0.62 + 0.35 * noise(128, 6, 8) + 0.12 * noise(128, 60, 30)
    x = np.arange(128)
    f *= np.where((x // 2) % 2 == 0, 1.0, 0.86)[None, :]
    f *= np.repeat(rng.uniform(0.86, 1.1, 4), 32)[None, :]
    f[:, (x % 32 < 2)] *= 0.3
    put("deck", (0.56, 0.52, 0.47), f)
    f = 0.65 + 0.3 * noise(48, 5, 5) + 0.15 * noise(48, 40, 24)
    f[:, [0, 1, 23, 24, 46, 47]] *= 0.4
    put("dark", (0.36, 0.27, 0.21), f)
    f = 0.86 + 0.14 * noise(80, 5, 3) + 0.08 * noise(80, 70, 20)
    f[:, [20, 38]] *= 0.86
    put("concrete", (0.76, 0.69, 0.58), f)
    put("red", (0.80, 0.09, 0.07), 0.9 + 0.12 * noise(16, 9, 2))
    put("rust", (0.50, 0.24, 0.12), 0.65 + 0.4 * noise(16, 40, 4))
    put("yellow", (0.93, 0.62, 0.08), 0.85 + 0.15 * noise(16, 9, 2))
    put("black", (0.06, 0.06, 0.065), np.ones((TEX, 16)))
    # Schild: 64 x 32 px in echt zu grob, darum quer liegend 64 px hoch, 128 px breit (gedreht aufgeklebt)
    sw, sh = 256, 128
    ib = imbuf.new((sw, sh))
    path = os.path.join(bpy.app.tempdir, "schild.png")
    with blf.bind_imbuf(0, ib):
        blf.color(0, 1, 1, 1, 1)
        for text, y, size in (("Klettern", 90, 30), ("verboten!", 54, 34), ("Lebensgefahr!", 16, 34)):
            blf.size(0, size)
            blf.position(0, (sw - blf.dimensions(0, text)[0]) / 2, y, 0)
            blf.draw_buffer(0, text)
    imbuf.write(ib, filepath=path)
    si = bpy.data.images.load(path)
    a = np.array(si.pixels[:]).reshape(sh, sw, 4)
    ink = a[..., 0] * a[..., 3]
    ink = ink.reshape(64, 2, 128, 2).mean(axis=(1, 3))
    s = 0.92 - 0.85 * ink
    s[:2] = s[-2:] = 0.35
    s[:, :2] = s[:, -2:] = 0.35
    for name, tone in (("wood1", 1.0), ("wood2", 0.72)):     # Bretter der Shop-Fassade, graubraun
        f = 0.62 + 0.3 * noise(32, 4, 5) + 0.16 * noise(32, 30, 28)
        f[:, [0, 1, 30, 31]] *= 0.6
        put(name, (0.50, 0.46, 0.41), f * tone)
    img[0:128, 448:512] = np.rot90(s, 1)[..., None]     # Schrift läuft in −v
    bpy.data.images.remove(si)

    px = np.ones((TEX, TEX, 4), dtype=np.float32)
    px[..., :3] = np.clip(img, 0, 1)
    im = bpy.data.images.new("mast_textur", TEX, TEX, alpha=False)
    im.pixels.foreach_set(px.ravel())
    im.filepath_raw = os.path.join(bpy.app.tempdir, "mast_textur.png")
    im.file_format = "PNG"
    im.save()
    im.pack()
    return im


# --- Netz-Helfer --------------------------------------------------------------------------------
def P(p):
    return V((p[0], -p[2], p[1]))


class Part:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")

    def quad(self, pts, col, uvs, smooth=False, out=None):
        """Fläche; uvs = (u 0..1 in der Spalte, v). out = Richtung nach außen (Spielkoordinaten)."""
        if out is not None:
            n = V((0, 0, 0))
            for i in range(len(pts)):
                n += V(pts[i]).cross(V(pts[(i + 1) % len(pts)]))
            if n.dot(V(out)) < 0:
                pts, uvs = pts[::-1], uvs[::-1]
        f = self.bm.faces.new([self.bm.verts.new(P(p)) for p in pts])
        x0, w = COL[col]
        for lo, (u, v) in zip(f.loops, uvs):
            lo[self.uv].uv = ((x0 + 1.5 + u * (w - 3)) / TEX, v)
        f.smooth = smooth

    def bar(self, a, b, w, d, col="zinc", col_d=None, vs=1.0, v0=0.0, caps=True, caps_a=True):
        """Quader von a nach b; w, d = halbe Kantenvektoren. Seiten ±d tragen col, ±w col_d; v läuft mit der Länge."""
        a, b, w, d = V(a), V(b), V(w), V(d)
        L = (b - a).length / vs
        for s in (-1, 1):
            q = [a - w + d * s, a + w + d * s, b + w + d * s, b - w + d * s]
            self.quad(q, col, [(0, v0), (1, v0), (1, v0 + L), (0, v0 + L)], out=d * s)
            q = [a - d + w * s, a + d + w * s, b + d + w * s, b - d + w * s]
            self.quad(q, col_d or col, [(0, v0), (1, v0), (1, v0 + L), (0, v0 + L)], out=w * s)
        ax = b - a
        h = d.length * 2 / vs
        for p, s in ((a, -1), (b, 1)):
            if caps and (s > 0 or caps_a):
                self.quad([p - w - d, p + w - d, p + w + d, p - w + d], col_d or col,
                          [(0, v0), (1, v0), (1, v0 + h), (0, v0 + h)], out=ax * s)

    def box(self, c, size, col, vs=1.0):
        """Quader achsparallel, Brettrichtung = v entlang der z-Achse"""
        c, h = V(c), V(size) / 2
        self.bar(c - V((0, 0, h.z)), c + V((0, 0, h.z)), (h.x, 0, 0), (0, h.y, 0), col, vs=vs)

    def tube(self, a, b, r, seg=6, col="zinc", caps=False, vs=1.0, r2=None):
        a, b = V(a), V(b)
        ax = (b - a).normalized()
        s = ax.cross(V((0, 1, 0)) if abs(ax.y) < 0.9 else V((1, 0, 0))).normalized()
        t = ax.cross(s)
        L = (b - a).length / vs
        r2 = r if r2 is None else r2
        ring = [s * math.cos(math.tau * i / seg) + t * math.sin(math.tau * i / seg) for i in range(seg)]
        for i in range(seg):
            p, q = ring[i], ring[(i + 1) % seg]
            self.quad([a + p * r, a + q * r, b + q * r2, b + p * r2], col,
                      [(i / seg, 0), ((i + 1) / seg, 0), ((i + 1) / seg, L), (i / seg, L)], smooth=seg > 4, out=p + q)
        if caps:
            for c, rr, d in ((a, r, -ax), (b, r2, ax)):
                self.quad([c + p * rr for p in ring], col,
                          [(0.5 + p.dot(s) * 0.45, 0.3 + p.dot(t) * rr) for p in ring], out=d)

    def path(self, pts, r, seg=3, col="black"):
        for a, b in zip(pts, pts[1:]):
            self.tube(a, b, r, seg, col)

    def finish(self, mat):
        bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts, dist=1e-5)
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        me.materials.append(mat)
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        ob["dreiecke"] = sum(len(p.vertices) - 2 for p in me.polygons)
        return ob


# --- Mast ---------------------------------------------------------------------------------------
def leg_x(y):
    return TOP_X + (LADDER_TOP - y) * SPREAD


def turn(v, deg):
    """(x, z) um die y-Achse drehen wie Godot"""
    a = math.radians(deg)
    return V((v[0] * math.cos(a) + v[1] * math.sin(a), -v[0] * math.sin(a) + v[1] * math.cos(a)))


def anchor(t, side):
    """Ankereisen in Spielkoordinaten: Fuß und Spitze (x, Höhe über Sand, z), zeigt zum Mastkopf"""
    q = SITE[t]
    h, l = BLOCK[t][1:]
    c = q["block"] + turn((ANCHOR[t][0], -l / 2 + ANCHOR[t][1]), q["block_rot"])
    d = (q["s"] - c).normalized()
    c = c + V((-d.y, d.x)) * 0.17 * side
    e = c + d * 0.27
    return V((c.x, h - 0.03, c.y)), V((e.x, h + 0.22, e.y))


def to_local(p, origin, rot):
    v = turn((p.x - origin.x, p.z - origin.y), -rot)
    return V((v.x, p.y, v.y))


def build_mast(t, ground, foot, stay_y, far=False):
    """ground = Sand an der Mastachse, foot = Unterkante der Beine, stay_y = Boden am Betonblock (alles im Modell)"""
    p = Part("mast_%s%s" % (t, "_fern" if far else ""))
    cos = 1 / math.sqrt(1 + SPREAD * SPREAD)
    n_len = (LADDER_TOP - foot) / cos
    for sx in (-1, 1):
        top, bot = V((sx * leg_x(LADDER_TOP), LADDER_TOP, 0)), V((sx * leg_x(foot), foot, 0))
        ax = (bot - top).normalized()
        across = V((ax.y, -ax.x, 0))             # in der Mastebene quer zum Bein
        if across.x * sx < 0:
            across = -across                     # zeigt nach außen
        for sz in (-1, 1):
            o = V((0, 0, sz * RAIL_Z))
            p.bar(top + o, bot + o, across * 0.06, (0, 0, 0.024), "rail", "zinc", vs=PITCH, caps_a=not far)
        # Sprossen genau auf den Löchern der Textur
        i = 0
        while (i + 0.5) * PITCH < n_len - 0.1:
            c = top + ax * (i + 0.5) * PITCH
            if far:
                if i % 2 == 0:
                    p.tube(c - V((0, 0, RAIL_Z)), c + V((0, 0, RAIL_Z)), 0.03, 3)
            else:
                p.tube(c - V((0, 0, RAIL_Z - 0.02)), c + V((0, 0, RAIL_Z - 0.02)), 0.019, 5)
            i += 1
        # Laschen an den Stößen der Leiterstücke
        if not far:
            for y in (6.5, 3.55):
                if y > ground + 0.5:
                    c = V((sx * leg_x(y), y, 0))
                    for sz in (-1, 1):
                        o = V((0, 0, sz * (RAIL_Z + 0.03)))
                        p.bar(c - ax * 0.17 + o, c + ax * 0.17 + o, across * 0.045, (0, 0, 0.007))
        # Kletterschutz: außen Riffeldielen an dem einen Bein, dunkle Bretter innen am anderen
        board = sx == (1 if t == "t2" else -1)
        y0, y1 = (ground + 0.35, ground + 2.25) if board else (ground + 0.35, ground + 1.55)
        off = across * (0.08 if board else -0.075)
        a, b = V((sx * leg_x(y0), y0, 0)) + off, V((sx * leg_x(y1), y1, 0)) + off
        p.bar(a, b, (0, 0, 0.235), across * 0.014, "deck" if board else "dark")
        if board and t == "t1" and not far:      # Schild (erste Zeile auf dem Foto nicht lesbar)
            c = a.lerp(b, 0.45) + across * 0.018
            u, hz = ax * -0.085, V((0, 0, 0.17))
            p.quad([c - u - hz, c - u + hz, c + u + hz, c + u - hz], "sign",
                   [(0, 0.249), (0, 0.001), (1, 0.001), (1, 0.249)], out=across)
        # Fußplatte
        if not far:
            fy = PLATTE[t][sx > 0] if t in PLATTE else height_model(t, sx * leg_x(ground)) + 0.01
            p.box((sx * leg_x(fy), fy, 0), (0.34, 0.03, 0.72), "zinc")

    # Querträger: je zwei Bleche, an den Enden höher, Unterkante gerade
    for y in ([6.62, 3.82] if t == "t2" else [6.62]):
        for sz in (-1, 1):
            z = sz * (RAIL_Z - 0.035)
            seg = 1 if far else 6
            hb = leg_x(y + 0.15) - 0.03
            pts = []
            for i in range(seg + 1):
                q = -1 + 2 * i / seg
                pts.append((q * hb, y, y + 0.17 + (0.1 if far else 0.25 * abs(q) ** 2.2)))
            for (xa, la, ha), (xb, lb, hhb) in zip(pts, pts[1:]):
                for s in (-1, 1):
                    zz = z + s * 0.006
                    p.quad([(xa, la, zz), (xb, lb, zz), (xb, hhb, zz), (xa, ha, zz)], "zinc",
                           [(0, xa), (0, xb), (1, xb), (1, xa)], out=(0, 0, s))
                if not far:                      # Falz oben und unten nach innen
                    for yy0, yy1, s in ((la, lb, -1), (ha, hhb, 1)):
                        p.quad([(xa, yy0, z), (xb, yy1, z), (xb, yy1, z - sz * 0.05), (xa, yy0, z - sz * 0.05)], "zinc",
                               [(0, xa), (0, xb), (0.4, xb), (0.4, xa)], out=(0, s, 0))
        if not far:
            for q in (-0.45, 0.0, 0.45):
                p.tube((q * leg_x(y), y + 0.09, -RAIL_Z + 0.03), (q * leg_x(y), y + 0.09, RAIL_Z - 0.03), 0.018, 5)

    # Arbeitsplattformen vor und hinter dem Mast, Dielen quer zum Seil, auf durchgehenden Kanthölzern
    yp = 8.62
    for sz in (-1, 1):
        for k in range(1 if far else 2):
            d = 0.98 if far else 0.48
            zc = sz * (0.30 + d / 2 + k * 0.5)
            p.bar((-0.88, yp, zc), (0.88, yp, zc), (0, 0, d / 2), (0, 0.016, 0), "deck", "dark")
    if not far:
        for sx in (-1, 1):
            xk = sx * (leg_x(yp) - 0.11)
            p.bar((xk, yp - 0.06, -1.24), (xk, yp - 0.06, 1.24), (0.03, 0, 0), (0, 0.045, 0), "dark")
            p.tube((sx * leg_x(yp - 0.13), yp - 0.13, -0.5), (sx * leg_x(yp - 0.13), yp - 0.13, 0.5), 0.02, 5)

    # Kopf: Lagerbock mit zwei Seitenblechen, dazwischen die senkrechte Rolle (mast_rolle)
    if far:
        p.box((0, 9.74, 0), (0.62, 0.1, 0.6), "zinc")
        for sx in (-1, 1):
            p.bar((sx * PLATE_X, 9.78, 0), (sx * PLATE_X, 10.26, 0), (0, 0, 0.2), (0.01, 0, 0))
        p.bar((0.24 + MOT, 10.0, 0), (0.5 + MOT, 10.0, 0), (0, 0.2, 0), (0, 0, 0.13), "red")
        p.tube((0.5 + MOT, 10.14, 0), (1.18 + MOT, 10.14, 0), 0.155, 6, "red", caps=True)
    else:
        for sx in (-1, 1):                       # Kopfwinkel auf den Leitern
            p.box((sx * 0.235, 9.755, 0), (0.17, 0.05, 0.66), "zinc")
        for sz in (-1, 1):
            p.bar((-0.31, 9.70, sz * 0.27), (0.31, 9.70, sz * 0.27), (0, 0.085, 0), (0, 0, 0.012))
        prof = [(-0.31, 9.78), (0.31, 9.78), (0.27, 9.86), (0.2, 10.02), (0.16, 10.2), (0.08, 10.29),
                (-0.08, 10.29), (-0.13, 10.2), (-0.15, 10.0), (-0.24, 9.86)]
        for sx in (-1, 1):
            x = sx * PLATE_X
            for s in (-1, 1):
                xx = x + s * 0.009
                p.quad([(xx, y, z) for z, y in prof], "zinc", [(0.5 + z, y) for z, y in prof], out=(s, 0, 0))
            for (za, ya), (zb, yb) in zip(prof, prof[1:] + prof[:1]):
                out = V((0, (ya + yb) / 2 - 10.0, (za + zb) / 2))
                p.quad([(x - 0.009, ya, za), (x + 0.009, ya, za), (x + 0.009, yb, zb), (x - 0.009, yb, zb)], "zinc",
                       [(0, 0), (0.1, 0), (0.1, 0.1), (0, 0.1)], out=out)
        p.tube((-PLATE_X - 0.075, 10.0, 0), (-PLATE_X, 10.0, 0), 0.075, 10, "zinc", caps=True)      # Flanschlager
        p.tube((-PLATE_X - 0.095, 10.0, 0), (-PLATE_X - 0.065, 10.0, 0), 0.035, 8, "black", caps=True)
        p.tube((PLATE_X, 10.0, 0), (PLATE_X + 0.055, 10.0, 0), 0.09, 10, "zinc")
        # Getriebemotor (rot), liegt quer zum Seil Richtung +x
        p.bar((0.27 + MOT, 9.98, 0), (0.50 + MOT, 9.98, 0), (0, 0.2, 0), (0, 0, 0.12), "red")
        p.bar((0.30 + MOT, 9.98, 0), (0.47 + MOT, 9.98, 0), (0, 0.15, 0), (0, 0, 0.145), "red")
        p.tube((0.48 + MOT, 10.13, 0), (0.60 + MOT, 10.13, 0), 0.12, 12, "red", caps=True, r2=0.15)
        p.tube((0.60 + MOT, 10.13, 0), (1.02 + MOT, 10.13, 0), 0.15, 12, "red", caps=True)
        p.tube((1.02 + MOT, 10.13, 0), (1.17 + MOT, 10.13, 0), 0.162, 12, "red", caps=True, r2=0.15)
        p.box((0.76 + MOT, 10.14, -0.17), (0.24, 0.17, 0.1), "red")                          # Klemmkasten
        # Deckblech über Rolle und Motor
        cov = [(-PLATE_X - 0.02, 10.29), (0.27 + MOT, 10.31), (0.55 + MOT, 10.33), (1.12 + MOT, 10.32)]
        for (xa, ya), (xb, yb) in zip(cov, cov[1:]):
            p.bar((xa, ya, 0), (xb, yb, 0), (0, 0, 0.09), (0, 0.009, 0))
        # Seilführung: Rohr Richtung See, der untere Seilstrang läuft durch die Öse
        p.bar((-PLATE_X - 0.035, 9.86, 0.16), (-0.02, 9.93, -1.12), (0.025, 0, 0), (0, 0.025, 0))
        p.box((-0.02, 9.98, -1.10), (0.06, 0.08, 0.06), "black")
        ring = [V((0.07 * math.sin(a), 10.0 - ROPE_R + 0.07 * math.cos(a), -1.10))
                for a in [math.tau * i / 8 for i in range(9)]]
        p.path(ring, 0.008, 3, "black")
        # Stromkabel vom Motor in den Mast und am Bein hinunter
        p.path([(0.80 + MOT, 9.98, 0.02), (0.68, 9.72, 0.1), (0.42, 9.52, 0.24), (leg_x(9.3), 9.3, 0.31),
                (leg_x(6.9) + 0.02, 6.9, 0.30), (leg_x(ground + 1.0) + 0.02, ground + 1.0, 0.30),
                (leg_x(ground), ground - 0.05, 0.32)], 0.012)
        p.path([(0.62 + MOT, 9.98, -0.02), (0.55, 9.66, 0.06), (0.42, 9.52, 0.24)], 0.010)
        # Scheinwerfer auf dem (unteren) Querträger
        y = 3.82 if t == "t2" else 6.62
        lx = 0.5 * leg_x(y)
        p.bar((lx, y + 0.1, 0.05), (lx, y + 0.36, 0.05), (0.015, 0, 0), (0, 0, 0.015), "black")
        p.tube((lx, y + 0.44, 0.16), (lx, y + 0.40, -0.08), 0.09, 8, "black", caps=True, r2=0.15)

    # Zwei Stützseile zum Betonblock, unten je ein Spannschloss
    for sx in (-1, 1):
        a = V((sx * 0.24, 9.74, 0.32))
        b = to_local(anchor(t, sx)[1], SITE[t]["s"], SITE[t]["rot"]) + V((0, stay_y, 0))
        p.tube(a, b, 0.011 if not far else 0.014, 3 if far else 4, "black")
        if not far:
            dr = (b - a).normalized()
            p.tube(a - dr * 0.05, a + dr * 0.45, 0.02, 5, "black", caps=True)
            p.tube(b - dr * 0.24, b, 0.026, 5, "zinc", r2=0.02)
            p.tube(b - dr * 1.05, b - dr * 0.22, 0.042, 7, "zinc", caps=True)     # graue Schutzhülle
    return p


def build_block(t):
    w, h, l = BLOCK[t]
    p = Part("ankerblock_" + t)
    core = w / 2 if t == "t2" else w / 2 - 0.03
    if t == "t2":                                # Rohbeton mit Schalungsfugen
        for i in range(4):
            n = V((math.sin(i * math.pi / 2), 0, math.cos(i * math.pi / 2)))
            q = V((n.z, 0, -n.x)) * core
            a, b = n * core + V((0, -0.35, 0)), n * core + V((0, h - 0.04, 0))
            L = (b - a).length / 1.6
            p.quad([a - q, a + q, b + q, b - q], "concrete", [(0, 0), (1, 0), (1, L), (0, L)], out=n)
        # oben Riffeldielen, Lauf quer zum Seil, ringsum eine stehende Diele
        k = 3
        d = (l + 0.08) / k
        for i in range(k):
            z = -l / 2 - 0.04 + (i + 0.5) * d
            p.bar((-w / 2 - 0.04, h - 0.015, z), (w / 2 + 0.04, h - 0.015, z), (0, 0, d / 2), (0, 0.015, 0), "deck")
        for c in (-1, 1):
            e = w / 2 + 0.055
            p.bar((c * e, h - 0.08, -e - 0.015), (c * e, h - 0.08, e + 0.015), (0, 0.08, 0), (0.015, 0, 0), "deck")
            p.bar((-e + 0.015, h - 0.08, c * e), (e - 0.015, h - 0.08, c * e), (0, 0.08, 0), (0, 0, 0.015), "deck")
    else:                                        # Fassade wie der Shop (Deckelschalung), oben Rohbeton
        k = 7
        vs, v0 = 1.75 / 0.71, 0.27
        for i in range(4):
            n = V((math.sin(i * math.pi / 2), 0, math.cos(i * math.pi / 2)))
            q = V((n.z, 0, -n.x))
            for m in range(k):
                c = q * ((m + 0.5) / k - 0.5) * 2 * core
                a, b = n * core + c + V((0, -0.35, 0)), n * core + c + V((0, h - 0.05, 0))
                g = q * core / k
                L = (b - a).length / vs
                p.quad([a - g, a + g, b + g, b - g], "wood2", [(0, v0), (1, v0), (1, v0 + L), (0, v0 + L)], out=n)
                p.bar(a + n * 0.015, b + n * 0.015, q * 0.075, n * 0.015, "wood1", vs=vs, v0=v0, caps_a=False)
            # Eckbrett
            e = (n + q) * core
            p.bar(e + V((0, -0.35, 0)), e + V((0, h - 0.05, 0)), (0.03, 0, 0), (0, 0, 0.03), "wood1", vs=vs, v0=v0, caps_a=False)
        p.box((0, h - 0.04, 0), (2 * core + 0.02, 0.08, 2 * core + 0.02), "concrete", vs=1.6)
    for sx in (-1, 1):                           # Ankereisen Richtung Mastkopf
        root, tip = (to_local(v, SITE[t]["block"], SITE[t]["block_rot"]) for v in anchor(t, sx))
        d = (tip - root).normalized()
        side = d.cross(V((0, 1, 0))).normalized()
        for o in (-0.05, 0.05):                  # rostige Rundeisen paarweise, oben ein Bolzen
            p.tube(root + side * o, tip + side * o, 0.018, 6, "rust", caps=True)
        p.tube(tip - side * 0.08 - d * 0.02, tip + side * 0.08 - d * 0.02, 0.02, 6, "rust", caps=True)
    return p


def build_wheel():
    p = Part("mast_rolle")
    p.tube((-0.05, 0, 0), (-0.02, 0, 0), 0.215, 20, "yellow", caps=True, r2=ROPE_R)
    p.tube((-0.02, 0, 0), (0.02, 0, 0), ROPE_R, 20, "yellow")
    p.tube((0.02, 0, 0), (0.05, 0, 0), ROPE_R, 20, "yellow", caps=True, r2=0.215)
    p.tube((-PLATE_X, 0, 0), (PLATE_X, 0, 0), 0.03, 8, "zinc")
    for i in range(3):                           # dunkle Aussparungen: Drehen ist sichtbar
        a = math.tau * i / 3
        c = V((0, math.cos(a) * 0.115, math.sin(a) * 0.115))
        p.tube(c - V((0.053, 0, 0)), c + V((0.053, 0, 0)), 0.04, 8, "black", caps=True)
    return p


# --- Lage aus den Geodaten ----------------------------------------------------------------------
SITE = {}
for t in ("t1", "t2"):
    s, e = V(to_game(M[t + "_start"])), V(to_game(M[t + "_end"]))
    if t == "t2":
        s, e = V(T2_MAST), V(T2_END)
    u = (e - s).normalized()
    g = height(s.x, s.y)
    off = 0.0 if t == "t2" else round(g + T1_HEIGHT - HEAD, 2)
    b = V(BLOCK_POS[t][:2])
    SITE[t] = {"s": s, "u": u, "ground": g, "off": off, "rot": math.degrees(math.atan2(-u.x, -u.y)),
               "block": b, "block_rot": BLOCK_POS[t][2], "block_y": height(b.x, b.y) - BLOCK_DOWN[t]}


def height_model(t, x):
    """Sandhöhe im Modell seitlich neben der Mastachse"""
    q = SITE[t]
    p = q["s"] + V((-q["u"].y, q["u"].x)) * x
    return height(p.x, p.y) - q["off"]


def write_json():
    items = []
    for t in ("t1", "t2"):
        q = SITE[t]
        # + 0.0 vermeidet "-0.0"
        base = {"rot": round(q["rot"], 3) + 0.0, "scale": 1.0}
        note = ("Mastlage fest (T1 Geodaten, T2 Lake.MAST_T2). Seilhöhe am Mast = y + 10 = %.2f" % (q["off"] + HEAD))
        if t == "t1":
            note += "; steht laut Nutzer höher auf dem Gelände, Seil folgt; Masthöhe 6,5 m aus Fotos geschätzt"
        items.append({"model": "mast_" + t, "x": round(q["s"].x, 3) + 0.0, "z": round(q["s"].y, 3) + 0.0,
                      "y": q["off"], **base, "far_model": "mast_%s_fern" % t, "note": note})
        items.append({"model": "mast_rolle", "x": round(q["s"].x, 3) + 0.0, "z": round(q["s"].y, 3) + 0.0,
                      "y": round(q["off"] + HEAD, 2), **base,
                      "note": "dreht sich um die eigene x-Achse; Seilstränge bei y ± %.2f, x = 0" % ROPE_R})
        items.append({"model": "ankerblock_" + t, "x": round(q["block"].x, 3) + 0.0, "z": round(q["block"].y, 3) + 0.0,
                      "y": round(q["block_y"], 3), "rot": q["block_rot"], "scale": 1.0,
                      "note": ("Betonblock der Stützseile, direkt am Zaun links neben der Terrasse (Foto); ersetzt die Kiste im "
                               "Shop-Modell" if t == "t1" else "Betonblock der Stützseile; Lage aus dem amtlichen Luftbild, 10 cm tiefer als das Gelände (Nutzer)") + ". Seile im Mast-Modell enden genau hier, nicht verschieben"})
    with open(os.path.join(OUT, "mast.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump({"items": items}, f, ensure_ascii=False, indent=2)
        f.write("\n")


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(OUT, exist_ok=True)
    mat = bpy.data.materials.new("Mast")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = make_texture()
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.55
    bsdf.inputs["Metallic"].default_value = 0.0
    mat.use_backface_culling = True

    obs = []
    for t in ("t1", "t2"):
        q = SITE[t]
        g = q["ground"] - q["off"]
        foot = min(height_model(t, s * leg_x(g)) for s in (-1, 1)) - 0.3
        for far in (False, True):
            obs.append(build_mast(t, g, foot, q["block_y"] - q["off"], far).finish(mat))
        obs.append(build_block(t).finish(mat))
        print("LAGE", t, "Sand %.2f, Mast-y %.2f, Block x %.2f z %.2f Sand %.2f, Beine bis %.2f (Modell), Sand an den Füßen %s" % (
            q["ground"], q["off"], q["block"].x, q["block"].y, q["block_y"], foot,
            ["%.2f" % height_model(t, s * leg_x(g)) for s in (-1, 1)]))
    obs.append(build_wheel().finish(mat))
    for o in obs:
        print("DREIECKE", o.name, o["dreiecke"])
        del o["dreiecke"]
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "mast.glb"), export_format="GLB", use_selection=True,
                              export_yup=True, export_image_format="JPEG", export_image_quality=90)
    write_json()


main()
