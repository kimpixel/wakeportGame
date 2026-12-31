# Langer Stehtisch an der Kante der Shop-Terrasse (Modell stehtisch_lang in der Collection Neu_stehtisch), nach zwei Fotos des Nutzers:
# ovale, braun gestrichene Platte (Farbe vom neueren Foto) aus vier Bohlen mit runder Kante auf zwei Rundholz-Beinen, die im Sand stecken, je mit einem Holzklotz
# unter der Platte. Die einzelnen Stangen daneben bleiben auf Wunsch des Nutzers weg. Unterseite nicht fotografiert: rohes Holz.
# Maße aus dem ersten Foto gerechnet. Beine und Klötze haben das Holz der Wegweiser-Masten (bilder/wegweiser_beidseitig.jpg, wird hier hineinkopiert:
# nach einer Änderung dort neu bauen). Helfer aus build_wegweiser_wc.py.
#
# 1) Bilder:   blender -b --factory-startup --python tools/strand/build_tisch_terrasse.py -- FARBBILD.jpg assets/buildings/relief [VORSCHAU-PRÄFIX]
# 2) Master:   Skript in Blender laden (__name__ nicht "__main__", __file__ setzen) und in_master(FARBBILD, ORDNER_RELIEF); danach export_strand.ps1.
#              Steht der Tisch schon da, wird nur das Netz ersetzt, die Lage bleibt.
import importlib.util
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector


def helfer(name):
    q = importlib.util.spec_from_file_location(name, os.path.join(os.path.dirname(os.path.abspath(__file__)), name + ".py"))
    m = importlib.util.module_from_spec(q)
    q.loader.exec_module(m)
    return m


wc = helfer("build_wegweiser_wc")
NAME = "stehtisch_lang"
wc.W, wc.H = W, H = 2048, 1360
LANG, BREIT, HOCH, DICK, FORM = 2.12, .78, 1.12, .045, 2.35     # Platte; FORM = Exponent der Superellipse (2 = Ellipse)
BOHLEN = 4
BEIN, R0, R1, TIEF = .61, .054, .050, .35      # Abstand von der Mitte, Radius unten/oben, so tief im Sand
KLOTZ = (.20, .17, .12)
OBEN, UNTEN, KANTE, MAST = (8, 8), (8, 718), (0, 1316), (8, 1112)      # Felder im Bild (x, y von oben)
P, PU = 900, 500                               # Pixel je Meter oben und unten
PM = 900                                       # Mastholz
MITTE = (-5.60, -1.79)                         # Haus u, w (build_terrasse.py)


def halb(x):
    """halbe Breite der Platte an der Stelle x"""
    return BREIT / 2 * np.clip(1 - np.abs(x / (LANG / 2)) ** FORM, 0, 1) ** (1 / FORM)


def bilder(farbbild, relief):
    rng = np.random.default_rng(63)
    farbe, hoehe, rau = wc.holz(rng, H, W, [])

    def setzen(x, y, teil):
        for ziel, t in zip((farbe, hoehe, rau), teil):
            ziel[y:y + t.shape[0], x:x + t.shape[1]] = t

    def bohlen(h, w, ton):
        g = [round(i * h / BOHLEN) for i in range(BOHLEN + 1)]
        teile = [wc.holz(rng, b - a, w, [(rng.uniform(.1, .9), rng.uniform(.25, .75), 11) for _ in range(2)], ton * t)
                 for a, b, t in zip(g, g[1:], (1, .95, 1.03, .97))]
        return [np.concatenate(t) for t in zip(*teile)], g[1:-1]

    # Oben: braun gestrichen, die Maserung drückt durch; Fugen verspachtelt und wieder gerissen, Kratzer, am Rand abgegriffen
    h, w = round(BREIT * P), round(LANG * P)
    (f, t, r), fugen = bohlen(h, w, 1)
    yy, xx = np.mgrid[0:h, 0:w].astype(float)
    form = (h, w)
    korn = f.mean(2) / f.mean()
    lack = np.array((.50, .385, .295)) * (1 + .22 * (korn - 1) + .035 * wc.rauschen(rng, form, 120, 60) + .02 * wc.rauschen(rng, form, 14, 5))[..., None]
    stumpf = np.clip(wc.rauschen(rng, form, 90, 40) * .5 - .1, 0, 1)[..., None] * .22        # ausgebleicht
    lack = lack * (1 - stumpf) + np.array((.57, .48, .40)) * stumpf
    rand = (halb((xx + .5) / P - LANG / 2) - np.abs((yy + .5) / P - BREIT / 2)) * P           # Pixel bis zum Rand (quer)
    ab = np.clip(1.0 * wc.rauschen(rng, form, 26, 3) + .5 * wc.rauschen(rng, form, 5, 2) + 1.6 * np.clip(1 - rand / 26, 0, 1) - 2.5, 0, 1)
    kratzer = np.zeros(form)
    for _ in range(46):
        cx, cy, wi, le = rng.uniform(0, w), rng.uniform(0, h), rng.normal(0, .5), rng.uniform(15, 80)
        a, b = (cx, cy), (cx + math.cos(wi) * le, cy + math.sin(wi) * le)
        x0, x1, y0, y1 = [int(max(q, 0)) for q in (min(a[0], b[0]) - 4, max(a[0], b[0]) + 4, min(a[1], b[1]) - 4, max(a[1], b[1]) + 4)]
        d = wc.abstand(xx[y0:y1, x0:x1], yy[y0:y1, x0:x1], a, b)
        kratzer[y0:y1, x0:x1] = np.maximum(kratzer[y0:y1, x0:x1], np.clip(1.3 - d, 0, 1) * rng.uniform(.25, .75))
    ab = np.clip(ab + kratzer * .8, 0, 1)
    f = lack * (1 - ab[..., None]) + np.array((.66, .55, .45)) * (.75 + .25 * korn)[..., None] * ab[..., None]
    t = t * .45 - 1.2 * ab
    welle = 1.3 * wc.rauschen(rng, (1, w), 60, 1)[0]
    offen = np.clip(.55 + .6 * wc.rauschen(rng, (1, w), 45, 1)[0], .12, 1)                    # stellenweise noch verspachtelt
    for y in fugen:
        d = np.abs(yy - y - welle)
        spalt, saum = np.clip(1.7 - d, 0, 1) * offen, np.clip(1 - np.abs(d - 3) / 2.5, 0, 1) * offen
        f = f * (1 - .62 * spalt[..., None]) * (1 + .13 * saum[..., None])
        t = t - 5 * spalt + .8 * saum
    r = .60 + .04 * wc.rauschen(rng, form, 60, 60) + .22 * ab + .05 * stumpf[..., 0]
    setzen(*OBEN, (f, t, r))
    # Unten: rohes, vor dem Wetter geschütztes Holz
    (f, t, r), fugen = bohlen(round(BREIT * PU), round(LANG * PU), 1)
    f = f * np.array((.86, .72, .57))
    for y in fugen:
        f[y - 1:y + 1] *= .3
        t[y - 1:y + 1] -= 4
    setzen(*UNTEN, (f, t, r))
    # Kante: derselbe Anstrich, öfter angestoßen
    kh = H - KANTE[1]
    f, t, r = wc.holz(rng, kh, W, [], 1)
    korn = f.mean(2) / f.mean()
    ab = np.clip(wc.rauschen(rng, (kh, W), 30, 4) + .5 * wc.rauschen(rng, (kh, W), 6, 3) - 1.7, 0, .5)[..., None]
    f = np.array((.465, .365, .275)) * (1 + .5 * (korn - 1))[..., None] * (1 - ab) + np.array((.60, .47, .37)) * korn[..., None] * ab
    setzen(*KANTE, (f, t * .7, .66 + .2 * ab[..., 0]))
    # Mastholz der Wegweiser, auf 900 Pixel je Meter gebracht
    im = bpy.data.images.load(os.path.join(os.path.dirname(os.path.abspath(__file__)), "bilder", "wegweiser_beidseitig.jpg"))
    q = np.empty(im.size[0] * im.size[1] * im.channels, np.float32)
    im.pixels.foreach_get(q)
    q = q.reshape(im.size[1], im.size[0], im.channels)[::-1, :, :3][wc.MAST_MITTE - 71:wc.MAST_MITTE + 72]
    k = PM * wc.MAST_M / 1024
    y, x = np.meshgrid(np.arange(int(q.shape[0] * k)) / k, np.arange(int(1024 * k)) / k, indexing="ij")
    y0, x0 = np.minimum(y.astype(int), q.shape[0] - 2), np.minimum(x.astype(int), 1022)
    fy, fx = np.minimum(y - y0, 1)[..., None], np.minimum(x - x0, 1)[..., None]
    f = (q[y0, x0] * (1 - fx) + q[y0, x0 + 1] * fx) * (1 - fy) + (q[y0 + 1, x0] * (1 - fx) + q[y0 + 1, x0 + 1] * fx) * fy
    f = f * (1 + .05 * wc.rauschen(rng, f.shape[:2], 22, .7))[..., None]                      # feine Faser für die Nähe
    hell = f.mean(2)
    t = np.clip((hell - wc.weich(hell, 14, 14)) * 14, -4, 2)
    assert MAST[1] + f.shape[0] <= KANTE[1] and MAST[0] + f.shape[1] <= W, f.shape
    setzen(*MAST, (f, t, np.full(hell.shape, .86) - .3 * (hell - hell.mean())))
    print("TISCH Mastholz", f.shape[:2])
    wc.karten(farbe, hoehe, rau, farbbild, os.path.join(relief, "stehtisch_" + NAME))


def netz(ma):
    """x = längs, Ursprung in der Mitte auf dem Sand"""
    v, f, uv, glatt = [], [], [], []

    def flaeche(pts, bild, weich=False):
        f.append(tuple(range(len(v), len(v) + len(pts))))
        v.extend(pts)
        uv.extend([(x / W, 1 - y / H) for x, y in bild])
        glatt.append(weich)
    n = 64
    kreis = []
    for i in range(n):
        a = math.tau * i / n
        c, s = math.cos(a), math.sin(a)
        kreis.append(Vector((math.copysign(abs(c) ** (2 / FORM), c) * LANG / 2, math.copysign(abs(s) ** (2 / FORM), s) * BREIT / 2, 0)))
    aussen = []
    for i in range(n):
        t = kreis[(i + 1) % n] - kreis[i - 1]
        aussen.append(Vector((t.y, -t.x, 0)).normalized())
    u0 = HOCH - DICK
    profil = [(.010, u0), (.002, u0 + .006), (0, u0 + .016), (0, HOCH - .016), (.004, HOCH - .006), (.014, HOCH)]     # nach innen, Höhe
    ring = [[p - q * e + Vector((0, 0, z)) for p, q in zip(kreis, aussen)] for e, z in profil]
    flaeche(ring[-1], [(OBEN[0] + (p.x + LANG / 2) * P, OBEN[1] + (BREIT / 2 - p.y) * P) for p in ring[-1]])
    flaeche(ring[0][::-1], [(UNTEN[0] + (p.x + LANG / 2) * PU, UNTEN[1] + (p.y + BREIT / 2) * PU) for p in ring[0][::-1]])
    weg = [0]
    for i in range(n):
        weg.append(weg[-1] + (kreis[(i + 1) % n] - kreis[i]).length)
    # Kante läuft vorne und hinten je einmal durchs Bild (hin und zurück, ohne Naht)
    spalte = lambda i: 4 + (1 - abs(2 * weg[i] / weg[-1] - 1)) * (W - 8)
    tief = [KANTE[1] + 38 - 32 * k / (len(profil) - 1) for k in range(len(profil))]
    for j in range(len(profil) - 1):
        for i in range(n):
            m = (i + 1) % n
            flaeche([ring[j][i], ring[j][m], ring[j + 1][m], ring[j + 1][i]],
                    [(spalte(i), tief[j]), (spalte(i + 1), tief[j]), (spalte(i + 1), tief[j + 1]), (spalte(i), tief[j + 1])], True)
    # Klötze: Faser quer zur Platte
    kx, ky, kz = KLOTZ
    c = .004
    for s in (-1, 1):
        m0 = MAST[1] + 6
        x0 = MAST[0] + (150 if s < 0 else 760)
        lo, hi = u0 - kz, u0 + .001
        e = [(-kx / 2, -ky / 2), (kx / 2, -ky / 2), (kx / 2, ky / 2), (-kx / 2, ky / 2)]
        eng = [(x - math.copysign(c, x), y - math.copysign(c, y)) for x, y in e]
        for k in range(4):
            a, b = e[k], e[k - 3]
            l = math.dist(a, b) * PM
            x1 = x0 + k * 60
            flaeche([Vector((s * BEIN + a[0], a[1], lo + c)), Vector((s * BEIN + b[0], b[1], lo + c)), Vector((s * BEIN + b[0], b[1], hi)), Vector((s * BEIN + a[0], a[1], hi))],
                    [(x1, m0 + 6 + kz * PM), (x1 + l, m0 + 6 + kz * PM), (x1 + l, m0 + 6), (x1, m0 + 6)])
            a2, b2 = eng[k], eng[k - 3]
            flaeche([Vector((s * BEIN + a2[0], a2[1], lo)), Vector((s * BEIN + b2[0], b2[1], lo)), Vector((s * BEIN + b[0], b[1], lo + c)), Vector((s * BEIN + a[0], a[1], lo + c))],
                    [(x1, m0 + 10 + kz * PM), (x1 + l, m0 + 10 + kz * PM), (x1 + l, m0 + 6 + kz * PM), (x1, m0 + 6 + kz * PM)])
        flaeche([Vector((s * BEIN + x, y, lo)) for x, y in eng[::-1]], [(x0 + 300 + x * PM, m0 + 90 + y * PM) for x, y in eng[::-1]])
    # Beine
    nb, hoch = 16, [-TIEF, 0, .35, .7, u0 - kz + .002]
    mitte = MAST[1] + 143 * PM * wc.MAST_M / 1024 / 2
    for s in (-1, 1):
        rad = lambda z: R0 + (R1 - R0) * max(z, 0) / hoch[-1]
        rb = [[Vector((s * BEIN + math.sin(math.tau * k / nb) * rad(z), math.cos(math.tau * k / nb) * rad(z), z)) for k in range(nb)] for z in hoch]

        def bild(k, z):
            schub = .05 * math.sin(math.tau * (k / nb + .25))
            x = z + TIEF if s < 0 else hoch[-1] - z
            return MAST[0] + 12 + 45 + (x + schub) * PM * .93, mitte + (abs(2 * ((k / nb + .25) % 1) - 1) - .5) * math.pi * R0 * PM * s
        for j in range(len(hoch) - 1):
            for k in range(nb):
                m = (k + 1) % nb
                flaeche([rb[j][m], rb[j][k], rb[j + 1][k], rb[j + 1][m]], [bild(k + 1, hoch[j]), bild(k, hoch[j]), bild(k, hoch[j + 1]), bild(k + 1, hoch[j + 1])], True)
    return wc.fertig(NAME, v, f, uv, (ma,), [0] * len(f), glatt)


def haus(u, w):
    a = math.radians(14)
    return 29.36 - u * math.sin(a) + w * math.cos(a), -(20.16 + u * math.cos(a) + w * math.sin(a))


def bauen(farbbild, relief):
    return netz(wc.material(farbbild, relief, NAME, "Stehtisch_lang", "stehtisch"))


def in_master(farbbild, relief):
    assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
    assert not any(len(w.modal_operators) for w in bpy.context.window_manager.windows)
    return wc.aufstellen(NAME, bauen(farbbild, relief), "Neu_stehtisch", haus(*MITTE), math.radians(166))


if __name__ == "__main__" and "--" in sys.argv:
    a = [os.path.abspath(p) for p in sys.argv[sys.argv.index("--") + 1:]]
    bilder(a[0], a[1])
    if len(a) > 2:
        me = bauen(a[0], a[1])
        me.calc_loop_triangles()
        print("TISCH", len(me.loop_triangles), "Dreiecke")
        wc.buehne([(me, 0, 0, 0)], [(a[2] + "_foto1.png", (.9, -3.1, 1.25), (0, 0, .62), 38), (a[2] + "_nah.png", (1.75, -.75, 1.55), (.55, 0, .95), 32),
                                    (a[2] + "_unten.png", (1.3, -1.5, .5), (.2, 0, .95), 32)], (1100, 850))
