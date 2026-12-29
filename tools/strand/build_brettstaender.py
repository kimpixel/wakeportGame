# Brettständer an den Startdocks T1 und T2, nach Fotos des Nutzers: schwarze Siebdruckplatten mit schrägen Schlitzen, in denen
# die Bretter mit der Kante stecken, dahinter graues Kantholz. Alle Bilder sind hier gerechnet.
#   T2: ein breiter Ständer mit vier Platten und Deckbrett, sechs Bretter (zwei nebeneinander, drei übereinander)
#   T1: zwei schmale, offene Ständer mit je zwei Platten, auf den Fotos leer
#
# 1) Bauen:   blender -b --factory-startup --python tools/strand/build_brettstaender.py -- ZIEL.blend ORDNER_RELIEF [VORSCHAU.png]
#             (Farbbilder werden eingepackt; Relief und Rauheit gehen als brettstaender_NAME_relief.jpg/_rau.jpg in den Ordner)
# 2) Master:  Skript laden (__name__ nicht "__main__", WAKEPORT_ROOT gesetzt), in_master(ZIEL)
#
# Maße aus den Fotos geschätzt (Maßstab: Brett 1,49 m, Holzdeck T1 2,88 m). Ursprung: hinten Mitte am Boden, +y = offene Seite zum See.
import math
import os
import shutil
import sys
import tempfile
import time

import bpy
import numpy as np
from mathutils import Matrix, Vector as V
from mathutils.geometry import tessellate_polygon

ROOT = os.environ.get("WAKEPORT_ROOT") or os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
_g = {"__name__": "nur_funktionen", "__file__": os.path.join(ROOT, "tools", "strand", "build_dock_dinge.py")}
exec(compile(open(_g["__file__"], encoding="utf-8").read(), _g["__file__"], "exec"), _g)
rausch, weich, normalen, bild, material = (_g[k] for k in ("rausch", "weich", "normalen", "bild", "material"))

H, T, DICK = 1.40, .36, .021                         # Platte: Höhe, Tiefe, Stärke
WINKEL = math.radians(35)                            # so schräg stehen die Schlitze (von der Waagrechten)
SCHLITZE = (.38, .84, 1.30)                          # Höhe an der Vorderkante
STECK = .27                                          # so tief steckt die Brettkante: gut die Hälfte des Bretts (Vorgabe des Nutzers)
# Brettform (Vorlage_brett_N): halbe Breite, Unter- und Oberseite in der Mitte (0), bei 0,44 und 0,60 m Abstand von der Mitte
BRETT = {0: (.220, .000, .016), .44: (.197, .020, .038), .60: (.175, .040, .059)}
T2_X, T2_AUSSEN, T2_INNEN = .76, 1.36, .16           # Brettmitte, äußere und innere Platten: je Brett 1,2 m Abstand (Vorgabe des Nutzers)
T1_X = .44
PX = 1000                                            # Pixel je m
P_B, P_H = 1424, 1744                                # Atlas "platte"
PLATTE = [(4, 4 + 372 * i, 1400, 360) for i in range(4)]            # x, y (von oben), Breite = Höhe der Platte, Höhe = Tiefe
KANTE = [(4, 1492 + 28 * i, 1400, 21) for i in range(2)]
HIRN = [(4 + 160 * i, 1556, 150, 150) for i in range(3)]
ZINK = (500, 1556, 150, 150)
H_B, H_H, REIHE = 2048, 640, 160                     # Bild "kantholz": vier Bohlen, kachelt alle 2,048 m
U, N = V((0, math.cos(WINKEL), math.sin(WINKEL))), V((0, math.sin(WINKEL), -math.cos(WINKEL)))      # im Brett nach außen, zur Bindung

# T1: Dock-Koordinaten s, e aus build_t1.py; hinten an der Uferkante des Holzdecks, offen zum See
T1 = (31.03, 19.68, math.radians(-4.06))
STEG_T1, STEG_T2 = .33, .37
T1_ORTE = ((.45, -2.13), (-1.42, -2.13))


def dock1(s, e):
    c, i = math.cos(T1[2]), math.sin(T1[2])
    return T1[0] + s * c - e * i, T1[1] + s * i + e * c


def brett(k, steck):
    """Ursprung des Bretts (Mitte, Unterseite) im Ständer für Schlitz k: y, z"""
    rand = V((0, T, SCHLITZE[k])) - U * steck        # hier endet die Kante
    return rand + U * BRETT[0][0] - N * (BRETT[0][1] + BRETT[0][2]) / 2


# ---------------------------------------------------------------- Bilder

def schrauben():
    """Lage auf der Platte (Höhe, Tiefe von hinten): zwei Reihen wie auf dem Foto"""
    return [(.09 + (H - .18) * i / 5, t) for i in range(6) for t in (.035, .20)]


def bild_platte():
    rng = np.random.default_rng(31)
    f, h, r = np.full((P_H, P_B, 3), .05), np.zeros((P_H, P_B)), np.full((P_H, P_B), .5)

    def setze(q, a, b, c):
        x, y, w, t = q
        s = np.s_[y:y + t, x:x + w]
        f[s], h[s], r[s] = a, b, c

    def kratzer(t, w, zahl, lang):
        a = np.zeros((t, w))
        for _ in range(zahl):
            x, y, l, w0, kr = rng.uniform(0, w), rng.uniform(0, t), rng.exponential(lang) + 10, rng.uniform(0, 6.28), rng.normal(0, .002)
            s = np.arange(0, l, .5)
            xi, yi = (x + s * np.cos(w0 + kr * s)).astype(int), (y + s * np.sin(w0 + kr * s)).astype(int)
            ok = (xi >= 0) & (xi < w) & (yi >= 0) & (yi < t)
            a[yi[ok], xi[ok]] = np.maximum(a[yi[ok], xi[ok]], rng.uniform(.2, 1) * np.sin(np.pi * s[ok] / l))
        return np.clip(weich(a, .6) * 1.7, 0, 1)

    # Siebdruckplatte: dunkelbraun-schwarzer Film, im Bild liegt unten = links, Vorderkante = unten
    for i, q in enumerate(PLATTE):
        w, t = q[2], q[3]
        y, x = np.mgrid[0:t, 0:w] + .5
        hoch, tief = x / PX, y / PX                              # m über dem Boden, m von hinten
        korn, wolke, fleck = rausch(rng, t, w, .9), rausch(rng, t, w, 90, 40), rausch(rng, t, w, 14)
        maser = rausch(rng, t, w, 60, 1.6)                       # Furnier drückt sich ganz schwach durch
        k = kratzer(t, w, 60, 45)
        a = np.array((.066, .057, .053)) * (1 + .05 * korn + .13 * wolke + .05 * fleck + .012 * maser)[..., None]
        hh = maser * .05 + korn * .10 - k * .55
        rr = .46 + .05 * wolke + .035 * fleck + .02 * korn + .14 * k
        # abgenutzt an den Schlitzen und der Vorderkante: Film durch, graues Holz schaut heraus
        ab = np.exp(-(T - tief) / .010) * .75
        for z in SCHLITZE:
            ab = np.maximum(ab, np.exp(-(((tief - T + .055) / .085) ** 2 + ((hoch - z + .036) / .045) ** 2)) * .42)
        ab = np.clip(ab * (1 + .5 * rausch(rng, t, w, 7)) + .28 * rausch(rng, t, w, 3) - .34, 0, 1) * 1.1
        ab = np.clip(ab, 0, 1)
        a = a * (1 - ab[..., None]) + ab[..., None] * np.array((.235, .205, .175)) * (1 + .12 * maser + .06 * korn)[..., None]
        # Kalkränder und Wasserläufer nach unten, unten Sand und Algen
        lauf = np.clip(rausch(rng, t, w, 230, 3.0) - 1.15, 0, 1.5) * .5
        rand = np.clip(1 - np.abs(rausch(rng, t, w, 34)) * 14, 0, 1) * np.clip(rausch(rng, t, w, 70), 0, 1)
        a += (lauf * .040 + rand * .022 + k * .085)[..., None] * np.array((1, .98, .93))
        sand = np.clip((.10 + .03 * rausch(rng, t, w, 6, 26) - hoch) * 9, 0, 1) * np.clip(.5 + .25 * rausch(rng, t, w, 2.5), 0, 1)
        a = a * (1 - .6 * sand[..., None]) + .6 * sand[..., None] * np.array((.45, .38, .28))
        rr = rr + .30 * ab + .10 * lauf + .28 * sand
        hh = hh - ab * .7 + sand * .4
        for z, b in schrauben():                                 # Senkkopf mit Kreuzschlitz, hell verzinkt
            d = np.hypot(x - z * PX, y - b * PX)
            m = np.clip(5.2 - d, 0, 1)
            dreh = rng.uniform(0, 1.57)
            u, v = (x - z * PX) * math.cos(dreh) + (y - b * PX) * math.sin(dreh), (y - b * PX) * math.cos(dreh) - (x - z * PX) * math.sin(dreh)
            kreuz = ((np.minimum(abs(u), abs(v)) < .8) & (np.maximum(abs(u), abs(v)) < 2.9)) * m
            a = a * (1 - m[..., None]) + m[..., None] * np.array((.62, .62, .60)) * (1 - .75 * kreuz)[..., None]
            schatten = np.clip(1 - np.abs(d - 6) / 1.4, 0, 1)
            hh = hh * (1 - m) + m * (-.6 - 1.8 * kreuz) - schatten * .9
            rr = rr * (1 - m) + m * .38
        setze(q, a, hh, rr)
    # Schnittkante: Birkenlagen, dunkel gestrichen und stellenweise abgeplatzt
    for q in KANTE:
        w, t = q[2], q[3]
        y = (np.arange(t) + .5)[:, None] / t
        lage = np.floor(y * 9).astype(int) % 2
        fuge = np.exp(-(np.abs((y * 9 + .5) % 1 - .5) / .16) ** 2)
        faser, korn = rausch(rng, t, w, 9, .6), rausch(rng, t, w, .8)
        holz = np.where(lage[..., None] == 0, np.array((.44, .37, .285)), np.array((.31, .255, .19))) * (1 + .10 * faser + .06 * korn)[..., None]
        lack = np.clip(.62 + .5 * rausch(rng, t, w, 26, 5) + .15 * rausch(rng, t, w, 3), 0, 1)[..., None]
        setze(q, holz * (1 - lack) + lack * np.array((.075, .066, .060)) * (1 + .1 * korn)[..., None], faser * .4 - fuge * .9 + lack[..., 0] * .5, .80 - .16 * lack[..., 0])
    # Hirnholz: Jahrringe, Risse vom Kern aus, vergraut
    for i, q in enumerate(HIRN):
        t = q[2]
        y, x = np.mgrid[0:t, 0:t] + .5
        cx, cy = ((75, 215), (-50, 60), (200, 170))[i]
        d = np.hypot(x - cx, y - cy) + 2.2 * rausch(rng, t, t, 22)
        ring = (d / 7.5) % 1
        spaet, w0 = np.clip((ring - .55) / .40, 0, 1) * (ring < .97), np.arctan2(y - cy, x - cx)
        riss = np.zeros((t, t))
        for a in rng.uniform(w0.min(), w0.max(), 5):
            riss = np.maximum(riss, np.exp(-(np.abs((w0 - a) * d + 1.6 * np.sin(d * .09)) / 1.1) ** 2) * np.clip(np.sin((d - d.min()) * rng.uniform(.02, .05)), 0, 1))
        korn = rausch(rng, t, t, .8)
        setze(q, np.array((.42, .365, .30)) * (1 - .30 * spaet + .07 * korn + .10 * rausch(rng, t, t, 20) - .62 * riss)[..., None], spaet * .7 + korn * .3 - riss * 4, .88 + .02 * korn)
    t = ZINK[2]
    bl = rausch(rng, t, t, 7)
    setze(ZINK, np.array((.56, .57, .58)) * (1 + .07 * bl + .03 * rausch(rng, t, t, 1))[..., None], bl * .12, .42 + .05 * bl)
    return np.clip(f, 0, 1), h, np.clip(r, .2, 1)


def bild_holz():
    """Kantholz aus Nadelholz, verwittert: graubraun, Risse längs, Äste; kachelt in der Länge"""
    rng = np.random.default_rng(8)
    ff, hh, rr = [], [], []
    for i in range(H_H // REIHE):
        t, w = REIHE, H_B
        y, x = np.mgrid[0:t, 0:w] + .5
        # Jahrringe als Höhenlinien, Äste biegen sie zur Seite
        q = y + 8 * rausch(rng, t, w, 260, 60) + 1.4 * rausch(rng, t, w, 60, 12)
        ast = np.zeros((t, w))
        for _ in range(3):
            ax, ay, g = rng.uniform(0, w), rng.uniform(15, t - 15), rng.uniform(7, 14)
            dx = ((x - ax + w / 2) % w - w / 2) / (g * 1.5)
            dy = (y - ay) / g
            q += np.sign(dy) * g * 1.5 * np.exp(-(dx / 2.4) ** 2 - np.abs(dy) * .55)
            d = np.hypot(dx, dy)
            ast = np.maximum(ast, np.clip((1.02 - d) * 5, 0, 1) * (.75 + .25 * np.cos(d * 16)))
        ring = (q / (8.5 + 1.2 * math.sin(i * 2.1))) % 1
        spaet = np.clip((ring - .5) / .4, 0, 1) * np.clip((1 - ring) / .1, 0, 1)
        faser, fein, wolke = rausch(rng, t, w, 32, .7), rausch(rng, t, w, 7, .6), rausch(rng, t, w, 150, 26)
        riss = np.clip((rausch(rng, t, w, 75, .8) - 2.0) * 1.7, 0, 1) * np.clip(rausch(rng, t, w, 90, 14) + .6, 0, 1)
        rand = np.exp(-np.minimum(y, t - y) / 3.0)
        a = np.array((.45, .392, .33)) * (1 - .20 * spaet + .085 * faser + .06 * fein + .11 * wolke - .12 * rand)[..., None]
        grau = np.clip(.52 + .22 * wolke + .16 * rausch(rng, t, w, 40, 9), 0, 1)[..., None]
        a = a * (1 - grau) + grau * a.mean(-1, keepdims=True) * np.array((1.13, 1.10, 1.05))
        a = a * (1 - .60 * riss - .42 * ast)[..., None]
        ff.append(a)
        hh.append(spaet * .9 + faser * .42 + fein * .25 - riss * 4.5 + ast * .7 - rand * 2.0)
        rr.append(.87 + .025 * faser - .05 * spaet + .05 * riss)
    return np.clip(np.vstack(ff), 0, 1), np.vstack(hh), np.clip(np.vstack(rr), .5, 1)


# ---------------------------------------------------------------- Netz

def feld(q, u, v):
    """Pixel u, v im Feld (v von oben) -> UV"""
    return (q[0] + u) / P_B, 1 - (q[1] + v) / P_H


class Bau:
    def __init__(self, seed):
        self.p, self.f, self.u, self.m, self.n = [], [], [], [], seed

    def flaeche(self, p, uv, mat, richtung):
        p, uv = [V(q) for q in p], list(uv)
        n = (p[1] - p[0]).cross(p[2] - p[0])
        if n.dot(V(richtung)) < 0:
            p, uv = p[::-1], uv[::-1]
        o = len(self.p)
        self.p += [tuple(q) for q in p]
        self.f.append(list(range(o, o + len(p))))
        self.u += uv
        self.m.append(mat)

    def platte(self, x, lage, steck):
        """Senkrechte Platte in der Ebene x mit den drei Schlitzen; lage = Schlüssel in BRETT"""
        halb, z0, z1 = BRETT[lage]
        luft = .0035
        rand = [(0., 0.), (T, 0.)]                             # y, z; gegen den Uhrzeigersinn von +x aus
        for k in range(3):
            o = brett(k, steck)
            innen = -halb - .004
            ecken = []
            for n in (z1 + luft, z0 - luft):                   # untere, dann obere Seite des Schlitzes
                q = o + N * n
                t = (T - q.y) / U.y
                ecken.append(((q + U * t), (q + U * innen)))
            (a, b), (c, d) = ecken
            rand += [(a.y, a.z), (b.y, b.z), (d.y, d.z), (c.y, c.z)]
        rand += [(T, H), (0., H)]
        self.n += 1
        dreiecke = tessellate_polygon([[V((y, z, 0)) for y, z in rand]])
        for i, s in enumerate((-1, 1)):
            q = PLATTE[(self.n * 2 + i) % 4]
            for d in dreiecke:
                e = [rand[j] for j in d]
                self.flaeche([(x + s * DICK / 2, y, z) for y, z in e], [feld(q, z * PX, y * PX) for y, z in e], 0, (s, 0, 0))
        q = KANTE[self.n % 2]
        for (ya, za), (yb, zb) in zip(rand, rand[1:] + rand[:1]):
            l = math.hypot(yb - ya, zb - za) * PX
            a = min(max(za, zb) * PX * .7, 1400 - l) if l < 1399 else 0
            self.flaeche([(x - DICK / 2, ya, za), (x + DICK / 2, ya, za), (x + DICK / 2, yb, zb), (x - DICK / 2, yb, zb)],
                         [feld(q, a, .5), feld(q, a, 20.5), feld(q, a + l, 20.5), feld(q, a + l, .5)], 0, (0, zb - za, ya - yb))

    def holz(self, lo, hi, achse, fase=.004):
        """Kantholz mit gebrochenen Kanten; achse = Laufrichtung der Maserung"""
        lo, hi = V(lo), V(hi)
        self.n += 1
        a, b = [i for i in range(3) if i != achse]
        c, g = (lo + hi) / 2, (hi - lo) / 2
        ab = (self.n * .377) % 1 * 2.048
        ring = []                                              # Querschnitt mit Fase
        for sa, sb in ((1, 1), (-1, 1), (-1, -1), (1, -1)):
            e = [(sa * g[a], sb * (g[b] - fase)), (sa * (g[a] - fase), sb * g[b])]
            ring += e if sa * sb > 0 else e[::-1]
        def punkt(q, t):
            v = V((0, 0, 0))
            v[a], v[b], v[achse] = c[a] + q[0], c[b] + q[1], c[achse] + t
            return v
        for j in range(8):
            p, q = ring[j], ring[(j + 1) % 8]
            br = math.hypot(q[0] - p[0], q[1] - p[1])
            reihe = (self.n + j // 2) % 4
            m0 = (.5 if br < .02 else max(4, (REIHE - br * PX) / 2 * (.4 + .6 * ((self.n * .61 + j * .3) % 1))))
            v0, v1 = (1 - (reihe * REIHE + m0) / H_H), (1 - (reihe * REIHE + min(REIHE - 1, m0 + br * PX)) / H_H)
            u0, u1 = (ab + j * .31) / 2.048, (ab + j * .31 + 2 * g[achse]) / 2.048
            r = V((0, 0, 0))
            r[a], r[b] = (p[0] + q[0]), (p[1] + q[1])
            if br > .02:                                       # Fläche: nur die eine Richtung zählt
                r[a], r[b] = (r[a], 0) if abs(p[0] - q[0]) < 1e-6 else (0, r[b])
            self.flaeche([punkt(p, -g[achse]), punkt(p, g[achse]), punkt(q, g[achse]), punkt(q, -g[achse])], [(u0, v0), (u1, v0), (u1, v1), (u0, v1)], 1, r)
        for s in (-1, 1):
            q = HIRN[(self.n + (s > 0)) % 3]
            r = V((0, 0, 0))
            r[achse] = s
            # größer als das Feld gibt es nicht: lange Stirnseiten werden mittig ausgeschnitten
            f = min(1, .148 / (2 * max(g[a], g[b])))
            self.flaeche([punkt(p, s * g[achse]) for p in ring], [feld(q, 75 + p[0] * PX * f, 75 + p[1] * PX * f) for p in ring], 0, r)

    def winkel(self, x, s, y0=.09):
        """Verzinkter Winkel innen am Fuß der Platte; s = Seite, zu der er zeigt"""
        b, l, d = .04, .06, .0025
        for lo, hi in (((x, y0, 0), (x + s * l, y0 + b, d)), ((x, y0, 0), (x + s * d, y0 + b, l))):
            lo, hi = V([min(p) for p in zip(lo, hi)]), V([max(p) for p in zip(lo, hi)])
            for i in range(3):
                for t in (-1, 1):
                    j, k = [n for n in range(3) if n != i]
                    e = []
                    for m, n in ((0, 0), (1, 0), (1, 1), (0, 1)):
                        v = V((0, 0, 0))
                        v[i], v[j], v[k] = (hi if t > 0 else lo)[i], (hi if m else lo)[j], (hi if n else lo)[k]
                        e.append(v)
                    r = V((0, 0, 0))
                    r[i] = t
                    self.flaeche(e, [feld(ZINK, 5 + (v[j] - lo[j]) * PX, 5 + (v[k] - lo[k]) * PX) for v in e], 0, r)

    def objekt(self, name, mats):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.p, [], self.f)
        for m in mats:
            me.materials.append(m)
        me.uv_layers.new(name="UVMap").data.foreach_set("uv", [c for q in self.u for c in q])
        me.polygons.foreach_set("material_index", self.m)
        me.update()
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        me.calc_loop_triangles()
        print("STAENDER", name, len(me.loop_triangles), "Dreiecke", [round(v, 3) for v in ob.dimensions])
        return ob


def staender_t2(mats):
    m = Bau(0)
    d = DICK / 2
    for s in (-1, 1):
        m.platte(s * T2_AUSSEN, .60, STECK)
        m.platte(s * T2_INNEN, .60, STECK)
        for x in (s * (T2_AUSSEN - d), s * (T2_INNEN - d)):    # Pfosten hinten an der Innenseite jeder Platte
            q = sorted((x, x - s * .045))
            m.holz((q[0], .002, .002), (q[1], .072, H - .002), 2)
        m.winkel(s * (T2_AUSSEN - d), -s)
        m.winkel(s * (T2_INNEN - d), -s)
    for z in (.06, H - .16):                                   # Riegel hinter den Platten, tragen alles
        m.holz((-T2_AUSSEN - d, -.04, z), (T2_AUSSEN + d, 0, z + .12), 0)
    b = (T + .06) / 3                                          # Deckbretter
    for i in range(3):
        m.holz((-T2_AUSSEN - .03 + .004 * (i % 2), -.045 + b * i + .002, H), (T2_AUSSEN + .03 - .006 * (i == 1), -.045 + b * (i + 1) - .002, H + .024), 0, .003)
    return m.objekt("brettstaender_t2", mats)


def staender_t1(mats, name, dick):
    """dick: oben zwei Kanthölzer nebeneinander (auf dem Foto am vorderen Ständer)"""
    m = Bau(5 if dick else 11)
    d = DICK / 2
    for s in (-1, 1):
        m.platte(s * T1_X, .44, STECK)
        q = sorted((s * (T1_X - d), s * (T1_X - d - .045)))
        m.holz((q[0], .002, .002), (q[1], .092, H - (.141 if dick else .002)), 2)
        m.winkel(s * (T1_X - d), -s, .12)
    m.holz((-T1_X - d, -.045, 0), (T1_X + d, 0, .14), 0)
    m.holz((-T1_X - d, -.045, H - .14), (T1_X + d, 0, H), 0)
    if dick:
        m.holz((-T1_X + d, .001, H - .14), (T1_X - d, .095, H), 0)
    return m.objekt(name, mats)


def bauen(ziel, relief):
    tmp = os.path.dirname(ziel)
    ma = []
    for name, (f, h, r), g, rau in (("platte", bild_platte(), 1.0, .5), ("kantholz", bild_holz(), 1.3, .88)):
        ma.append(material("Staender_" + name.capitalize(), (bild(f, name, tmp, True), bild(normalen(h, g), "brettstaender_%s_relief" % name, relief, False),
                                                           bild(r, "brettstaender_%s_rau" % name, relief, False)), rau))
    return staender_t2(ma), staender_t1(ma, "brettstaender_t1_a", True), staender_t1(ma, "brettstaender_t1_b", False)


def vorschau(obs, pfad):
    sc = bpy.context.scene
    obs[1].location, obs[2].location = (6, 0, 0), (7.87, 0, 0)
    me = bpy.data.meshes.new("b")
    me.from_pydata([(-19, -19, 0), (19, -19, 0), (19, 19, 0), (-19, 19, 0)], [], [(0, 1, 2, 3)])
    bd = bpy.data.objects.new("b", me)
    m = bpy.data.materials.new("b")
    m.use_nodes = True
    next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (.42, .33, .21, 1)
    me.materials.append(m)
    so = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN"))
    so.data.energy, so.rotation_euler = 3.4, (-.75, .35, .3)
    ca = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    for o in (bd, so, ca):
        sc.collection.objects.link(o)
    sc.world = bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    next(n for n in sc.world.node_tree.nodes if n.type == "BACKGROUND").inputs[0].default_value = (.5, .62, .8, 1)
    sc.camera, sc.render.engine, sc.cycles.samples, sc.cycles.use_denoising = ca, "CYCLES", 12, True
    sc.view_settings.view_transform = "AgX"
    sc.render.resolution_x, sc.render.resolution_y = 900, 760
    for k, (von, nach, br) in enumerate((((2.6, 2.0, 1.9), (.2, .1, .65), 38), ((4.1, -1.5, 2.9), (6.9, .1, .6), 38), ((1.9, .85, 1.15), (1.2, .2, .95), 40), ((-1.5, -2.6, 1.9), (0, 0, .7), 36))):
        ca.location = von
        ca.rotation_euler = (V(nach) - V(von)).to_track_quat("-Z", "Y").to_euler()
        ca.data.lens = br
        sc.render.filepath = pfad.replace(".png", "_%d.png" % k)
        bpy.ops.render.render(write_still=True)


# ---------------------------------------------------------------- im offenen Master

def alte_t1_weg():
    """Die zwei früheren Ständer stecken im Netz T1_Startdock: nur ihre Flächen löschen, der Rest bleibt unberührt"""
    import bmesh
    me = bpy.data.objects["T1_Startdock"].data
    art = [me.materials.find(n) for n in ("ShopN_Schwarz", "ShopN_Stahl", "ShopN_Holz")]
    bm = bmesh.new()
    bm.from_mesh(me)
    # die Teile hängen nicht am Steg: alles in dem Streifen, was nur zu den Platten, Balken und Haken gehört
    weg = [f for f in bm.faces if f.material_index in art and all(-3.32 < v.co.x < -2.40 and v.co.z > STEG_T1 - .021 for v in f.verts)
           and (max(v.co.z for v in f.verts) > STEG_T1 + .03 or (f.material_index == art[0] and max(v.co.z for v in f.verts) < STEG_T1 - .015))]
    zahl = len(weg)
    if zahl not in (0, 132):
        bm.free()
        raise RuntimeError("T1_Startdock: %d statt 132 Flächen gefunden, nichts geändert" % zahl)
    bmesh.ops.delete(bm, geom=weg, context="FACES")
    bm.to_mesh(me)
    bm.free()
    me.update()
    return zahl


def in_master(ziel):
    """Alle Ständer einsetzen. Vorhandene behalten ihre Lage; die sechs Bretter an T2 steckt nur das erste Mal ein (der Nutzer hat
    Ständer und Bretter danach von Hand ausgerichtet, das bleibt)."""
    col = bpy.data.collections["Neu_brettstaender"]
    alt = {o.data for o in col.objects if o.type == "MESH" and "modell" not in o.data}
    altm = {m for me in alt for m in me.materials if m}
    alti = {n.image for m in altm for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image}
    for d in list(alt) + list(altm) + list(alti):
        d.name = "alt_" + d.name                               # sonst bekämen die neuen .001
    # Aus einer Datei gleichen Namens nimmt Blender beim zweiten Mal still das alte Netz: darum immer eine neu benannte Kopie
    kopie = os.path.join(tempfile.mkdtemp(), "brettstaender_%d.blend" % time.time())
    shutil.copyfile(ziel, kopie)
    with bpy.data.libraries.load(kopie, link=False) as (von, nach):
        nach.meshes = [n for n in von.meshes if n.startswith("brettstaender")]
    shutil.rmtree(os.path.dirname(kopie))
    netz = {m.name.split(".")[0]: m for m in nach.meshes}
    for im in {n.image for me in nach.meshes for m in me.materials for n in m.node_tree.nodes if n.type == "TEX_IMAGE"}:
        im.filepath_raw = "//" + im.name + ".jpg"              # eingepackt; der Export nimmt den Dateinamen
    print("T1 alte Flächen entfernt:", alte_t1_weg())
    t2 = bpy.data.objects["Brettstaender_T2"]
    neu = "modell" in t2.data
    if neu:                                                    # erstes Mal: hinten Platz für die Riegel
        t2.location.y += .045
    t2.data = netz["brettstaender_t2"]
    for name, art, ort in (("Brettstaender_T1_1", "brettstaender_t1_a", T1_ORTE[0]), ("Brettstaender_T1_2", "brettstaender_t1_b", T1_ORTE[1])):
        o = bpy.data.objects.get(name)
        if not o:
            o = bpy.data.objects.new(name, netz[art])
            o.location, o.rotation_euler, o["boden"] = (*dock1(*ort), STEG_T1), (0, 0, T1[2]), False
            col.objects.link(o)
        o.data = netz[art]
    if neu:
        bretter(t2)
    for sammlung, daten in ((bpy.data.meshes, alt), (bpy.data.materials, altm), (bpy.data.images, alti)):
        for d in daten:
            if d.users == 0:
                sammlung.remove(d)
    return [(o.name, o.data.name, [m.name for m in o.data.materials], tuple(round(v, 3) for v in o.location)) for o in col.objects]


def nur_t1(ziel):
    """Nur die Netze der zwei T1-Ständer tauschen, mit den Materialien, die schon im Master sind; T2 und alle Lagen bleiben"""
    ma = [bpy.data.materials[n] for n in ("Staender_Platte", "Staender_Kantholz")]
    kopie = os.path.join(tempfile.mkdtemp(), "brettstaender_%d.blend" % time.time())
    shutil.copyfile(ziel, kopie)
    namen = ["brettstaender_t1_a", "brettstaender_t1_b"]
    alt = [bpy.data.objects["Brettstaender_T1_%d" % i].data for i in (1, 2)]
    for me in alt:
        me.name = "alt_" + me.name
    with bpy.data.libraries.load(kopie, link=False) as (von, nach):
        nach.meshes = list(namen)
    shutil.rmtree(os.path.dirname(kopie))
    for i, me in enumerate(nach.meshes):
        fremd = [m for m in me.materials if m not in ma]
        bilder = {n.image for m in fremd for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image}
        for k in range(2):
            me.materials[k] = ma[k]
        bpy.data.objects["Brettstaender_T1_%d" % (i + 1)].data = me
        for m in fremd:
            if m.users == 0:
                bpy.data.materials.remove(m)
        for b in bilder:
            if b.users == 0:
                bpy.data.images.remove(b)
    for me in alt:
        if me.users == 0:
            bpy.data.meshes.remove(me)


def lage(x, k, steck=STECK):
    """Matrix eines Bretts im Ständer: Kante (+x des Bretts) im Schlitz, Bindung nach außen und unten"""
    return Matrix.Translation(V((x, 0, 0)) + brett(k, steck)) @ Matrix((-U, V((-1, 0, 0)), N)).transposed().to_4x4()


def bretter(staender):
    """Brett_Staender_1 bis _6: unten links, unten rechts, Mitte …; nur die Lage, das Design bleibt"""
    for i in range(6):
        o = bpy.data.objects["Brett_Staender_%d" % (i + 1)]
        w = Matrix.Translation(staender.location) @ staender.rotation_euler.to_matrix().to_4x4() @ lage((-T2_X, T2_X)[i % 2], i // 2)
        o.location, o.rotation_euler = w.translation, w.to_euler()


if __name__ == "__main__" and "--" in sys.argv:
    a = [os.path.abspath(p) for p in sys.argv[sys.argv.index("--") + 1:]]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    teile = bauen(a[0], a[1])
    bpy.ops.wm.save_as_mainfile(filepath=a[0])
    if len(a) > 2:
        vorschau(teile, a[2])
