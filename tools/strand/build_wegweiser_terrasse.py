# Wegweiser an der Ecke der Shop-Terrasse (Collection Neu_schild im Blender-Master), nach drei Fotos des Nutzers: Rundholz, leicht schief,
# „WAKEBOARDEN“ und „STAND UP PADDLE“ zeigen zum See, „SHOP+CHECK IN“ und „UMKLEIDE“ (mit Kleiderbügel) zum Shop. Schrift auf beiden Seiten.
# Maße aus dem ersten Foto gerechnet (Augenhöhe 1,2 m aus Stühlen und Pfosten), Schriftzüge von den Fotos abgelesen und mit Pinselstrichen gezeichnet.
# Holz, Farbe und Mast (dieselbe Textur an allen Wegweisern, Nutzervorgabe) kommen aus build_wegweiser_wc.py.
#
# 1) Bilder:   blender -b --factory-startup --python tools/strand/build_wegweiser_terrasse.py -- FARBBILD.jpg assets/buildings/relief [VORSCHAU-PRÄFIX]
# 2) Master:   Skript in Blender laden (__name__ nicht "__main__", __file__ setzen) und in_master(FARBBILD, ORDNER_RELIEF); danach export_strand.ps1.
#              Steht das Schild schon da, wird nur das Netz ersetzt, die Lage bleibt.
import importlib.util
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector


def helfer(name):
    q = importlib.util.spec_from_file_location(name, os.path.join(os.path.dirname(os.path.abspath(__file__)), name + ".py"))
    m = importlib.util.module_from_spec(q)
    q.loader.exec_module(m)
    return m


wc = helfer("build_wegweiser_wc")
NAME = "wegweiser_terrasse"
wc.W, wc.H = W, H = 2048, 768
PX = wc.PX
DICK = .028
R0, R1, OBEN, UNTEN = .057, .048, 2.46, -.5       # Pfosten: Radius am Boden/oben, Oberkante, Ende im Boden
SCHIEF = math.radians(2.7)                 # neigt sich nach -x (vom See weg)
TAKT = 1.58                                # so lang ist das Mastholz im Bild, danach gespiegelt (wie am Shop)
LAGE = (-5.60, -3.44)                      # Haus u, w (build_terrasse.py): im Sand vor der Ecke des Pflasters
GRAU = (.485, .478, .475)                  # Holzton der Bretter, vom neueren Foto
O = True

# mitte = Höhe über dem Boden, dreh = Pfeilrichtung (Grad, 0 = zum See, 90 = zum Shop), pfosten = Anteil der Länge ab dem stumpfen Ende;
# ecken, züge, punkte, schrauben in Pixeln der Foto-Ausschnitte (wie in build_wegweiser_wc.py)
SCHILDER = [
    dict(mitte=2.33, dreh=33, neigung=.5, pfosten=.47, spitze=.070, lang=.60, hoch=.143, rand=.0062, breite=.0098, aeste=[(.27, .85, 5)],
         ecken=((58, 22), (50, 328), (1145, 68), (1150, 342)), schrauben=(), punkte=((641, 174),),
         zuege=[(False, (200, 118), (232, 240), (262, 182), (280, 238), (318, 128)),                                               # W
                (False, (320, 245), (362, 130), (398, 250)), (False, (340, 208), (388, 208)),                                      # A
                (False, (418, 130), (416, 255)), (False, (458, 128), (424, 192), (462, 255)),                                      # K
                (False, (518, 128), (482, 128), (480, 255), (520, 257)), (False, (480, 190), (512, 190)),                          # E
                (False, (545, 130), (543, 258)), (O, (545, 130), (572, 135), (582, 158), (568, 185), (548, 190)),
                (O, (548, 190), (578, 198), (590, 225), (575, 252), (543, 258)),                                                   # B
                (O, (650, 132), (625, 150), (617, 195), (628, 245), (652, 262), (675, 243), (682, 195), (672, 150), (650, 132)),   # O
                (False, (700, 262), (738, 138), (772, 266)), (False, (714, 222), (762, 224)),                                      # A
                (False, (788, 138), (785, 268)), (O, (788, 138), (818, 142), (828, 165), (815, 192), (788, 200)), (False, (800, 202), (832, 270)),  # R
                (False, (858, 140), (856, 270)), (O, (858, 140), (885, 152), (898, 200), (886, 252), (856, 270)),                  # D
                (False, (968, 142), (925, 142), (922, 272), (968, 274)), (False, (922, 205), (958, 205)),                          # E
                (False, (995, 272), (998, 146), (1052, 272), (1058, 146))]),                                                       # N
    dict(mitte=2.14, dreh=22, neigung=0, pfosten=.49, spitze=.070, lang=.60, hoch=.143, rand=.0070, breite=.0098, aeste=[(.70, .84, 13), (.55, .9, 4)],
         ecken=((35, 28), (45, 325), (1185, 28), (1195, 318)), schrauben=(), punkte=((1237, 140),),
         zuege=[(O, (235, 118), (205, 108), (187, 130), (195, 160), (225, 185), (238, 215), (222, 245), (180, 240)),               # S
                (False, (250, 115), (318, 112)), (False, (285, 115), (288, 250)),                                                  # T
                (False, (328, 248), (365, 115), (390, 252)), (False, (342, 208), (382, 208)),                                      # A
                (False, (418, 245), (420, 108), (458, 248), (460, 108)),                                                           # N
                (False, (492, 110), (490, 248)), (O, (492, 110), (525, 128), (540, 175), (525, 230), (490, 248)),                  # D
                (O, (588, 110), (587, 190), (595, 235), (615, 250), (632, 235), (638, 190), (638, 110)),                           # U
                (False, (682, 108), (682, 250)), (O, (682, 108), (712, 115), (724, 140), (712, 172), (682, 180)),                  # P
                (False, (785, 108), (782, 250)), (O, (785, 108), (818, 114), (832, 142), (818, 175), (785, 186)),                  # P
                (False, (855, 250), (885, 118), (912, 250)), (False, (868, 210), (905, 210)),                                      # A
                (False, (948, 112), (946, 246)), (O, (948, 112), (980, 130), (992, 178), (978, 228), (946, 246)),                  # D
                (False, (1025, 115), (1022, 246)), (O, (1025, 115), (1058, 132), (1072, 180), (1056, 228), (1022, 246)),           # D
                (False, (1098, 118), (1095, 246), (1135, 246)),                                                                    # L
                (False, (1200, 125), (1160, 125), (1158, 245), (1200, 245)), (False, (1158, 185), (1192, 185))]),                  # E
    dict(mitte=1.95, dreh=95, neigung=1.5, pfosten=.51, spitze=.080, lang=.60, hoch=.143, rand=.0068, breite=.0118, aeste=[(.52, .20, 5)],
         ecken=((22, 103), (20, 385), (1300, 15), (1295, 335)), schrauben=((697, 330), (690, 78)), punkte=(),
         zuege=[(O, (195, 172), (160, 160), (135, 182), (140, 215), (170, 245), (188, 280), (180, 315), (140, 322)),               # S
                (False, (238, 145), (238, 322)), (False, (302, 148), (300, 318)), (False, (238, 250), (300, 238)),                 # H
                (O, (380, 148), (350, 170), (338, 225), (350, 290), (378, 308), (408, 285), (422, 220), (410, 165), (380, 148)),   # O
                (False, (463, 138), (460, 308)), (O, (463, 138), (500, 145), (515, 180), (500, 215), (463, 228)),                  # P
                (False, (535, 262), (602, 262)), (False, (568, 235), (566, 295)),                                                  # +
                (O, (705, 155), (688, 128), (655, 130), (628, 165), (620, 215), (635, 270), (668, 288), (705, 270)),               # C
                (False, (738, 120), (738, 288)), (False, (795, 112), (795, 284)), (False, (738, 212), (795, 208)),                 # H
                (False, (882, 115), (828, 118), (832, 282), (880, 278)), (False, (830, 200), (872, 198)),                          # E
                (O, (985, 140), (965, 112), (930, 120), (905, 160), (908, 220), (930, 262), (960, 262), (985, 240)),               # C
                (False, (1022, 108), (1028, 268)), (False, (1090, 105), (1035, 190), (1095, 262)),                                 # K
                (False, (1168, 98), (1170, 262)),                                                                                  # I
                (False, (1218, 255), (1215, 98), (1285, 250), (1290, 98))]),                                                       # N
    dict(mitte=1.77, dreh=80, neigung=2.5, pfosten=.51, spitze=.080, lang=.60, hoch=.143, rand=.0072, breite=.0125, aeste=[(.50, .52, 15), (.06, .3, 4)],
         ecken=((25, 182), (32, 445), (1275, 22), (1285, 375)), schrauben=((587, 155), (585, 367)), punkte=(),
         zuege=[(O, (112, 240), (115, 320), (125, 370), (150, 385), (172, 365), (180, 310), (180, 232)),                           # U
                (False, (228, 372), (232, 225), (270, 285), (310, 212), (310, 370)),                                               # M
                (False, (355, 200), (362, 368)), (False, (412, 195), (370, 270), (432, 360)),                                      # K
                (False, (455, 188), (458, 360), (520, 355)),                                                                       # L
                (False, (608, 175), (548, 182), (552, 352), (605, 345)), (False, (550, 278), (595, 272)),                          # E
                (False, (662, 165), (665, 345)),                                                                                   # I
                (False, (737, 160), (740, 342)), (O, (737, 160), (790, 175), (815, 235), (798, 300), (740, 342)),                  # D
                (False, (960, 130), (872, 152), (880, 322), (955, 302)), (False, (876, 245), (925, 240)),                          # E
                (O, (1120, 140), (1135, 122), (1158, 125), (1168, 150), (1150, 180), (1142, 205)),                                 # Kleiderbügel
                (False, (1142, 210), (1055, 298), (1232, 292), (1145, 210))]),
]
FELD = {(seite, i): (8 + 1024 * k, 8 + 178 * i) for i in range(4) for k, seite in enumerate(("vorn", "hinten"))}
KANTE = (722, 764)                         # weiß gestrichene Brettkanten


def bilder(farbbild, relief):
    rng = np.random.default_rng(47)
    farbe, hoehe, rau = wc.holz(rng, H, W, [])

    def setzen(x, y, teil):
        for ziel, t in zip((farbe, hoehe, rau), teil):
            ziel[y:y + t.shape[0], x:x + t.shape[1]] = t
    for (seite, i), (x, y) in FELD.items():
        s = dict(SCHILDER[i], rechts=seite == "vorn")
        if seite == "hinten":                                  # rechts mehr Luft zum Rand, dort ist keine Spitze
            links = s["ecken"][0][0]
            s["zuege"] = [(krumm, *((links + (q[0] - links) * .94, q[1]) for q in p)) for krumm, *p in s["zuege"]]
            if i == 3:                                         # UMKLEIDE: hinten steht der Kleiderbügel vorne an der Spitze (Foto)
                s["zuege"] = [(krumm, *((q[0] - 940 if j >= len(s["zuege"]) - 2 else q[0] + 178, q[1] + (86 if j >= len(s["zuege"]) - 2 else -22))
                                        for q in p)) for j, (krumm, *p) in enumerate(s["zuege"])]
        h, w = round(s["hoch"] * PX), round((s["spitze"] + s["lang"]) * PX)
        teil = wc.holz(rng, h, w, s["aeste"] if seite == "vorn" else [(rng.uniform(.2, .8), rng.uniform(.2, .8), 7)], 1.0 if seite == "vorn" else .93)
        teil[0][:] *= np.array(GRAU) * (1 if seite == "vorn" else .94) / teil[0].mean((0, 1))      # alle Bretter gleich verwittert
        wc.farbe_auf(s, *teil, rng)
        if seite == "vorn":
            for p in s["schrauben"]:
                a, b = wc.auf_brett(s, p)
                wc.schraube(*teil, a * PX, (s["hoch"] - b) * PX, rng)
            yy, xx = np.mgrid[0:h, 0:w]
            for p in s["punkte"]:                              # runder schwarzer Aufkleber
                a, b = wc.auf_brett(s, p)
                m = np.clip(.0098 * PX - np.hypot(xx - a * PX, yy - (s["hoch"] - b) * PX) + .5, 0, 1)
                teil[0][:] = teil[0] * (1 - m[..., None]) + np.array((.075, .075, .08)) * m[..., None]
                teil[1][:] = teil[1] * (1 - m) + (teil[1].mean() + 1.5) * m
                teil[2][:] = teil[2] * (1 - m) + .5 * m
        setzen(x, y, teil)
    a, e = KANTE                                               # gestrichen, an den Ecken abgerieben
    f, h, r = wc.holz(rng, e - a, W, [], .95)
    deckt = np.clip(.95 - .5 * np.clip(wc.rauschen(rng, h.shape, 26, 6) - .7, 0, 1.6), .1, 1)
    weiss = np.array((.87, .86, .82)) * (1 + .03 * wc.rauschen(rng, h.shape, 20, 4))[..., None]
    setzen(0, a, (f * (1 - deckt[..., None]) + weiss * deckt[..., None], h * .6, r * (1 - deckt) + .64 * deckt))
    wc.karten(farbe, hoehe, rau, farbbild, os.path.join(relief, "schild_" + NAME))


def netz(ma, mast):
    """x = zum See, y = zum Shop, Ursprung = Pfosten am Boden"""
    v, f, uv, glatt, stoff = [], [], [], [], []

    def flaeche(pts, bild, weich=False, holz=False):
        f.append(tuple(range(len(v), len(v) + len(pts))))
        v.extend(pts)
        uv.extend(bild if holz else [(x / W, 1 - y / H) for x, y in bild])
        stoff.append(int(holz))
        glatt.append(weich)
    achse = lambda z: Vector((-math.tan(SCHIEF) * z, 0, z))
    radius = lambda z: R0 + (R1 - R0) * max(z, 0) / OBEN
    for i, s in enumerate(SCHILDER):
        lage = Matrix.Translation(achse(s["mitte"])) @ Matrix.Rotation(math.radians(s["dreh"]), 4, "Z") \
            @ Matrix.Translation((0, -radius(s["mitte"]) - DICK / 2 + .004, 0)) @ Matrix.Rotation(-math.radians(s["neigung"]), 4, "Y")
        ort = lambda p, y: lage @ Vector((p[0] - s["pfosten"] * s["lang"], y, p[1] - s["hoch"] / 2))
        u, l = wc.umriss(dict(s, rechts=True)), s["lang"] + s["spitze"]
        x0, y0 = FELD["vorn", i]
        flaeche([ort(p, -DICK / 2) for p in u], [(x0 + p[0] * PX, y0 + (s["hoch"] - p[1]) * PX) for p in u])
        x0, y0 = FELD["hinten", i]
        flaeche([ort(p, DICK / 2) for p in u[::-1]], [(x0 + (l - p[0]) * PX, y0 + (s["hoch"] - p[1]) * PX) for p in u[::-1]])
        lauf = 60 + 230 * i
        for a, b in zip(u, u[1:] + u[:1]):
            d = math.dist(a, b) * PX
            flaeche([ort(a, DICK / 2), ort(b, DICK / 2), ort(b, -DICK / 2), ort(a, -DICK / 2)],
                    [(lauf, KANTE[0] + 5), (lauf + d, KANTE[0] + 5), (lauf + d, KANTE[0] + 5 + DICK * PX), (lauf, KANTE[0] + 5 + DICK * PX)])
            lauf = (lauf + d) % 1100
    n = 16
    hoch = [UNTEN, 0, .4, 1.18, TAKT, 1.98, OBEN - .008, OBEN]
    ring = [[achse(z) + Vector((math.sin(math.tau * k / n) * r, math.cos(math.tau * k / n) * r, 0)) for k in range(n)]
            for z, r in zip(hoch, [radius(z) for z in hoch[:-1]] + [R1 - .008])]
    welle = lambda t: abs((t + 1) % 2 - 1)                     # hin und zurück, ohne Naht
    zeile = lambda k: 1 - (wc.MAST_MITTE + (abs(2 * ((k / n + .25) % 1) - 1) - .5) * math.pi * R0 / wc.MAST_M * 1024) / wc.MAST_H
    # beide Hälften gegeneinander in der Höhe verschoben, sonst fällt die Spiegelung auf (an den Umkehrstellen 0)
    schub = lambda k, z: 0 if z in (0, TAKT) else .045 * math.sin(math.tau * (k / n + .25))
    spalte = lambda k, z: welle(z / TAKT + schub(k, z))
    for j in range(len(hoch) - 1):
        for k in range(n):
            m = (k + 1) % n
            flaeche([ring[j][m], ring[j][k], ring[j + 1][k], ring[j + 1][m]],
                    [(spalte(q, hoch[i]), zeile(q)) for q, i in ((k + 1, j), (k, j), (k, j + 1), (k + 1, j + 1))], j < len(hoch) - 2, True)
    deckel, mitte = ring[-1][::-1], achse(OBEN)
    flaeche(deckel, [(.3 + (p.x - mitte.x) / wc.MAST_M, .035 + (p.y - mitte.y) / wc.MAST_M * 1024 / wc.MAST_H) for p in deckel], False, True)
    return wc.fertig(NAME, v, f, uv, (ma, mast), stoff, glatt)


def haus(u, w):
    a = math.radians(14)
    return 29.36 - u * math.sin(a) + w * math.cos(a), -(20.16 + u * math.cos(a) + w * math.sin(a))


def bauen(farbbild, relief):
    return netz(wc.material(farbbild, relief, NAME, "Schild_Wegweiser_Terrasse"), wc.mastholz(os.path.join(relief, "..", "..", "..")))


def in_master(farbbild, relief):
    assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
    assert not any(len(w.modal_operators) for w in bpy.context.window_manager.windows)
    return wc.aufstellen(NAME, bauen(farbbild, relief), "Neu_schild", haus(*LAGE), math.radians(166))


if __name__ == "__main__" and "--" in sys.argv:
    a = [os.path.abspath(p) for p in sys.argv[sys.argv.index("--") + 1:]]
    bilder(a[0], a[1])
    if len(a) > 2:
        me = bauen(a[0], a[1])
        wc.buehne([(me, 0, 0, 0)], [(a[2] + "_foto1.png", (-.9, -3.4, 1.2), (.05, 0, 1.75), 42), (a[2] + "_foto2.png", (1.7, -.05, 1.45), (0, .03, 1.75), 26),
                                    (a[2] + "_hinten.png", (.3, 3.2, 1.6), (0, 0, 1.75), 42)], (1100, 1200))
