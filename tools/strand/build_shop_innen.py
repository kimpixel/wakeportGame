# Erzeugt den Innenausbau des Shops nach fünf Innenfotos und dem Video des Nutzers (Zustand der neuesten Bilder: weiß gekalkter Tresen
# mit Westen-Stange und Foto-Collage, zwei Kühlschränke, Logo-Plakat, links Bindungen, Helme, Bretter und Fernseher).
#
# Bauen und Vorschau (im Projektordner, Blender im Hintergrund):
#   blender -b --factory-startup --python tools/strand/build_shop_innen.py -- ZIEL.blend [VORSCHAU-PRÄFIX [ansicht,ansicht]]
# Im offenen Master: Text mit exec laden (__name__ nicht "__main__", __file__ gesetzt), dann fassade_teilen() (einmalig) und
# in_master("ZIEL.blend"). Steht der Ausbau schon, wird nur das Netz ersetzt; Bretter und Helme (Verweise auf die Spiel-Modelle) bleiben.
#
# Hauskoordinaten wie build_terrasse.py: u = nach rechts (Blick vom Strand auf die Front), w = nach hinten, z = Höhe über der Terrasse.
# Grundriss aus dem Google-Foto zurückgerechnet: Fluchtpunkt der Deckenbalken = Containerfugen (2,44 m auseinander), Kamera in der Tür;
# Tresen bei w 3,05, Rückwand bei w 6,0, rechts hinten ein abgeteilter Raum. Marken der Fotos sind weggelassen.
#
# Netze: shop_innen (sichtbar), shop_innen_wand (Kollision Wände, Boden, Tresen, Kleiderreihen an den Wänden – hält auch die Kamera auf), shop_innen_moebel
# (Kollision freie Ständer und niedrige Möbel, nur für die Figur). Das Spiel baut alles erst im Strand-Modus (scripts/shop_inside.gd).
import importlib.util
import math
import os
import random
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

HIER = os.path.dirname(os.path.abspath(__file__))
WURZEL = os.path.dirname(os.path.dirname(HIER))
_s = importlib.util.spec_from_file_location("aussenbar_helfer", os.path.join(HIER, "build_aussenbar.py"))
H = importlib.util.module_from_spec(_s)
_s.loader.exec_module(H)

UP = Vector((0, 0, 1))
DREH = math.radians(-14.0)
WELT = Matrix(((math.sin(DREH), math.cos(DREH), 0, 29.36), (-math.cos(DREH), math.sin(DREH), 0, -20.16), (0, 0, 1, 4.78), (0, 0, 0, 1)))
ZF, ZD = .06, 2.42                       # Fußboden, Decke
U0, U1, W0, W1 = .12, 7.38, .12, 6.0     # Innenmaße
FENSTER = ((.42, 2.28), (5.40, 7.18))    # wie in der Fassade, z .88 bis 1.90
TUER = (3.34, 4.22, 2.07)
RAUM_U, RAUM_W = 5.20, 3.80              # abgeteilter Raum hinten rechts
# Gastro-Raum im linken Anbau: Tür in der linken Shop-Wand (w von/bis, Höhe), Verkaufsfenster wie in der Fassade (u von/bis, z von/bis)
G_U0, G_U1, G_W0, G_W1 = -6.10, -.05, 3.70, 6.08
L_U0, L_U1, L_W0, L_W1 = .20, 2.90, 6.10, 7.16    # überdachter Lagerplatz hinter der Rückwand
G_TUER = (4.92, 5.80, 2.04)
G_FENSTER = (-4.60, -2.84, 1.02, 2.00)
T_U0, T_U1, T_W, T_TIEF, T_H = 1.80, 5.20, 3.05, .66, 1.12     # Tresen
TW, TH = 1024, 2048
H.TW, H.TH, H.FAKTOR = TW, TH, 2.4
# Zeile: Höhe in Pixeln, Farbe, Maserung, Äste, Kalkfarbe
HOLZ = {"kalk0": (56, (.40, .33, .28), .5, 3, (.80, .82, .82)), "kalk1": (56, (.42, .34, .28), .5, 3, (.74, .77, .78)),
        "kalk2": (56, (.36, .30, .26), .5, 2, (.84, .85, .84)), "kalk3": (56, (.40, .33, .28), .5, 3, (.77, .80, .82)),
        "latte0": (48, (.74, .47, .23), .40, 4, None), "latte1": (48, (.67, .41, .19), .42, 4, None), "latte2": (48, (.79, .53, .28), .36, 3, None),
        "dunkel0": (56, (.34, .19, .10), .5, 3, None), "dunkel1": (56, (.28, .155, .085), .5, 3, None),
        "platte": (150, (.50, .32, .19), .42, 8, None), "kante": (36, (.25, .14, .075), .9, 0, None), "hell": (48, (.78, .62, .42), .30, 3, None),
        "wand": (32, (.86, .85, .82), .03, 0, None), "decke": (32, (.80, .79, .77), .03, 0, None)}
H.REIHEN = {}
_y = 0
for _n, _w in HOLZ.items():
    H.REIHEN[_n] = (_y, _y + _w[0])
    _y += _w[0]
STOFF_Y, ZELLE = _y, 128
# Stoffe: (Art, Farbe, zweite Farbe)
STOFFE = {"schwarz": ("glatt", (.055, .055, .06)), "anthrazit": ("glatt", (.17, .17, .18)), "navy": ("glatt", (.08, .11, .20)), "weiss": ("glatt", (.86, .85, .82)),
          "grau": ("glatt", (.48, .48, .48)), "mint": ("glatt", (.47, .78, .72)), "petrol": ("glatt", (.10, .33, .37)), "flieder": ("glatt", (.66, .52, .74)),
          "bordeaux": ("glatt", (.36, .08, .15)), "senf": ("glatt", (.76, .55, .20)), "orange": ("glatt", (.88, .33, .14)), "pink": ("glatt", (.86, .35, .60)),
          "lachs": ("glatt", (.91, .58, .52)), "oliv": ("glatt", (.30, .32, .19)), "hellblau": ("glatt", (.55, .70, .82)), "beige": ("glatt", (.74, .66, .52)),
          "rot": ("glatt", (.66, .13, .11)), "ringel_rot": ("ringel", (.84, .78, .70), (.62, .20, .18)), "ringel_sw": ("ringel", (.88, .87, .84), (.08, .08, .09)),
          "camo": ("camo", (.36, .36, .26), (.16, .18, .13)), "blumen": ("blumen", (.07, .07, .08), (.88, .50, .25)), "batik": ("batik", (.66, .58, .76), (.90, .82, .86)),
          "block": ("block", (.88, .40, .26), (.80, .60, .72)), "karo": ("karo", (.60, .16, .14), (.10, .10, .12)), "logo_schwarz": ("logo", (.055, .055, .06), (.88, .88, .85)),
          "logo_weiss": ("logo", (.86, .85, .82), (.10, .10, .11)), "logo_grau": ("logo", (.30, .31, .33), (.35, .78, .25)), "neo_schwarz": ("neo", (.045, .045, .05), (.12, .12, .13)),
          "neo_blau": ("neo", (.045, .045, .05), (.13, .19, .55)), "neo_navy": ("neo", (.07, .10, .18), (.16, .22, .34)), "weste_schwarz": ("weste", (.06, .06, .065)),
          "weste_mint": ("weste", (.44, .80, .74)), "weste_bordeaux": ("weste", (.38, .09, .17)), "weste_weiss": ("weste", (.84, .83, .78)), "weste_flieder": ("weste", (.66, .52, .74)),
          "weste_oliv": ("weste", (.20, .24, .19)), "neo_rot": ("neo", (.85, .27, .16), (.95, .42, .28)), "vorhang": ("glatt", (.06, .06, .065)), "bast": ("bast", (.76, .62, .40)),
          "tuch": ("ringel", (.88, .86, .78), (.42, .56, .22))}
SPALTEN = TW // ZELLE
_y += -(-len(STOFFE) // SPALTEN) * ZELLE
H.BILDER = {}


def _platz(namen, b, h):
    global _y
    x = 0
    for n in namen:
        H.BILDER[n] = (x, _y, x + b, _y + h)
        x += b + 4
    _y += h + 4


_x = _y
H.BILDER["plakat"] = (0, _y, 560, _y + 330)
H.BILDER["tv"] = (564, _y, 1020, _y + 257)
H.BILDER["wlan"] = (564, _y + 260, 660, _y + 330)
H.BILDER["notaus"] = (664, _y + 260, 800, _y + 330)
_y += 334
_platz(["foto%d" % i for i in range(7)] + ["fotologo"], 122, 92)
H.FARBEN = {"weiss": (.88, .88, .86), "lack": (.80, .80, .78), "schwarz": (.045, .045, .05), "matt": (.09, .09, .095), "grau": (.45, .46, .47), "innen": (.12, .12, .13),
            "spiegel": (.70, .75, .78), "gruen": (.30, .75, .22), "neon": (.75, .90, .10), "pink": (.92, .15, .40), "rot": (.75, .10, .08), "orange": (.92, .42, .10),
            "gelb": (.92, .74, .15), "tuerkis": (.40, .78, .72), "blau": (.12, .45, .78), "lachs": (.95, .66, .58), "flieder": (.72, .60, .84), "oliv": (.33, .36, .24),
            "creme": (.88, .84, .74), "braun": (.30, .17, .09), "flasche_b": (.22, .10, .04), "flasche_g": (.12, .28, .10), "flasche_h": (.80, .84, .82), "etikett": (.90, .86, .70),
            "blatt": (.16, .36, .14), "stern": (.70, .75, .15), "sohle": (.90, .90, .88), "fuge": (.60, .60, .58), "kuchen": (.62, .40, .20), "papier": (.93, .92, .89),
            "laub": (.20, .36, .13), "platte_hell": (.90, .92, .88), "kopfgruen": (.22, .60, .18), "deckfarbe": (.80, .79, .77), "edel": (.62, .63, .64), "glut": (1, .42, .12), "warm": (1, .76, .42), "kuehl": (.80, .90, 1), "lichtgruen": (.45, .95, .30)}
H.PAL = list(H.FARBEN)
assert _y + 16 <= TH, _y
MATS = ("Innen_Atlas", "Innen_Boden", "Innen_Metall", "Innen_Glas", "Innen_Leuchtet")
ATLAS, BODEN, METALL, GLAS, LICHT = range(5)


# ---------------------------------------------------------------- Bilder

def rauschen(rng, b, h, cx, cy, kachel=False):
    g = rng.random((cy + 2, cx + 2))
    if kachel:
        g[:, cx:] = g[:, :2]
        g[cy:] = g[:2]
    x, y = np.arange(b) * cx / b, np.arange(h) * cy / h
    x0, y0 = x.astype(int), y.astype(int)
    fx, fy = x - x0, (y - y0)[:, None]
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    a = g[y0][:, x0] * (1 - fx) + g[y0][:, x0 + 1] * fx
    c = g[y0 + 1][:, x0] * (1 - fx) + g[y0 + 1][:, x0 + 1] * fx
    return a * (1 - fy) + c * fy - .5


def strich(img, p, q, r, farbe):
    """Dicke Linie mit runden Enden (Figuren in den Bildern)"""
    yy, xx = np.mgrid[0:img.shape[0], 0:img.shape[1]]
    d = np.array(q, float) - p
    t = np.clip(((xx - p[0]) * d[0] + (yy - p[1]) * d[1]) / max(d @ d, 1e-6), 0, 1)
    ab = np.hypot(xx - p[0] - t * d[0], yy - p[1] - t * d[1])
    k = np.clip(r + .5 - ab, 0, 1)[..., None]
    img[:] = img * (1 - k) + np.array(farbe) * k


def verlauf(b, h, oben, unten):
    t = np.linspace(0, 1, h)[:, None, None]
    return np.repeat(np.array(oben)[None, None] * (1 - t) + np.array(unten)[None, None] * t, b, 1)


def seebild(rng, b, h, himmel, wasser, ufer=(.10, .20, .09), hoch=.45, sonne=None):
    """Kleine Landschaft: Himmel, Waldrand, See"""
    k = int(h * hoch)
    img = np.concatenate([verlauf(b, k, *himmel), verlauf(b, h - k, *wasser)])
    if sonne:
        strich(img, (b * sonne[0], h * sonne[1]), (b * sonne[0] + .1, h * sonne[1]), h * .07, (1, .93, .65))
    kamm = (h * (.10 + .10 * (rauschen(rng, b, 1, max(b // 14, 3), 1)[0] + .5))).astype(int)
    for x in range(b):
        img[k - kamm[x]:k + 1, x] = ufer
    img[k:] *= 1 + rauschen(rng, b, h - k, max(b // 30, 2), max((h - k) // 4, 2))[..., None] * .35
    return np.clip(img, 0, 1)


def fahrer(img, x, y, g, anzug=(.08, .08, .09), brett=(.92, .35, .15), seil=(1.0, -.9)):
    """Wakeboarder in der Luft, g = Größe in Pixeln"""
    P = lambda a, c: (x + a * g, y + c * g)
    strich(img, P(.62, -.30), P(.62 + seil[0] * 2, -.30 + seil[1]), max(g * .012, .5), (.9, .9, .9))
    strich(img, P(-.62, .62), P(.50, .92), g * .045, brett)
    for a, c, r, f in (((-.32, .62), (-.10, .28), .085, anzug), ((-.10, .28), (-.02, .05), .10, anzug), ((.22, .78), (.20, .38), .085, anzug), ((.20, .38), (-.02, .05), .10, anzug),
                       ((-.02, .05), (.12, -.38), .13, (.75, .20, .12)), ((.12, -.34), (.62, -.30), .05, (.80, .58, .44))):
        strich(img, P(*a), P(*c), g * r, f)
    strich(img, P(.20, -.60), P(.21, -.60), g * .12, (.95, .95, .95))


def atlas():
    rng = np.random.default_rng(77)
    img = np.ones((TH, TW, 4), np.float32) * .5
    img[..., 3] = 1
    for n, (h, farbe, stark, aeste, kalk) in HOLZ.items():
        a = H.REIHEN[n][0]
        ma = rauschen(rng, TW, h, 14, max(h // 4, 3), True) * .5 + rauschen(rng, TW, h, 46, h - 2, True) * .3 + rauschen(rng, TW, h, 5, 2, True) * .3
        yy, xx = np.mgrid[0:h, 0:TW]
        for _ in range(aeste):
            cx, cy = rng.uniform(40, TW - 40), rng.uniform(.15, .85) * h
            r = np.sqrt(((xx - cx) / 12) ** 2 + ((yy - cy) / 6) ** 2)
            ma -= .9 * np.exp(-r ** 2) + .12 * np.cos(r * 5) * np.exp(-r * .8)
        c = np.array(farbe)[None, None] * (1 + ma[..., None] * stark)
        if kalk:                                           # gekalkt, stellenweise durchgewetzt
            ab = np.clip((rauschen(rng, TW, h, 20, 6, True) + rauschen(rng, TW, h, 90, h // 3, True) * .9 + rauschen(rng, TW, h, 6, 2, True) * .7 - .16) * 3.2, 0, .85)[..., None]
            c = np.array(kalk)[None, None] * (1 + ma[..., None] * .18) * (1 - ab) + c * ab
        if n not in ("wand", "decke", "platte", "kante"):
            c[[0, h - 1]] *= .55
            c[[1, h - 2]] *= .82
        img[a:a + h, :, :3] = np.clip(c, 0, 1)
    # Stoffe: u rundherum (Mitte vorne bei .25), v von der Schulter zum Saum
    z = ZELLE
    yy, xx = np.mgrid[0:z, 0:z] / z
    for i, (n, d) in enumerate(STOFFE.items()):
        f = np.array(d[1])
        c = np.repeat(np.repeat(f[None, None], z, 0), z, 1).astype(float)
        zwei = np.array(d[2]) if len(d) > 2 else f
        if d[0] == "ringel":
            c[(yy * 11 % 1) < .45] = zwei
        elif d[0] == "karo":
            c = f + (zwei - f) * (((xx * 12 % 1) < .4) * .5 + ((yy * 12 % 1) < .4) * .5)[..., None]
        elif d[0] == "block":
            c[yy > .45] = zwei
            c[yy > .78] = (.85, .83, .78)
        elif d[0] == "camo":
            m = rauschen(rng, z, z, 9, 9, True)
            c[m > .08] = zwei
            c[m < -.18] = f * 1.5
        elif d[0] == "batik":
            c = f + (zwei - f) * np.clip(rauschen(rng, z, z, 7, 7, True) * 2.4 + .5, 0, 1)[..., None]
        elif d[0] == "blumen":
            for _ in range(46):
                x, y, r = rng.uniform(0, z), rng.uniform(0, z), rng.uniform(3, 6.5)
                strich(c, (x, y), (x + .1, y), r, ((.88, .50, .25), (.90, .78, .40), (.30, .48, .30), (.86, .55, .60))[rng.integers(4)])
                strich(c, (x, y), (x + .1, y), r * .35, (.95, .90, .70))
        elif d[0] == "logo":
            for a, b, y0, y1 in ((.18, .32, .22, .27), (.18, .32, .285, .335), (.70, .80, .10, .13)):
                c[(xx > a) & (xx < b) & (yy > y0) & (yy < y1)] = zwei
            strich(c, (.235 * z, .31 * z), (.236 * z, .31 * z), 3.2, (.30, .78, .22))
        elif d[0] == "neo":                                # Neopren: abgesetzte Seiten, Nähte
            c[(np.abs((xx + .25) % .5 - .25) < .075)] = zwei
            c[np.abs(np.abs((xx + .25) % .5 - .25) - .075) < .008] *= .5
        elif d[0] == "weste":                              # gesteppt, Reißverschluss vorn
            q = (yy * 7 + .35 * np.abs(((xx * 2) % 1) - .5)) % 1
            c *= (.80 + .28 * np.sin(q * math.pi) ** .6)[..., None]
            c[np.abs(xx - .25) < .012] = f * .35
        elif d[0] == "bast":
            c *= (.80 + .3 * ((xx * 24 % 1 > .5) ^ (yy * 24 % 1 > .5)))[..., None]
        if d[0] != "weste":                                # Falten, nach unten stärker
            fa = rauschen(rng, z, z, 13, 3, True) + rauschen(rng, z, z, 25, 4, True) * .5
            c *= (1 + fa * (.16 + .34 * yy) - .10 * np.exp(-((yy - .985) / .012) ** 2))[..., None]
        x0, y0 = i % SPALTEN * z, STOFF_Y + i // SPALTEN * z
        img[y0:y0 + z, x0:x0 + z, :3] = np.clip(c, 0, 1)

    def setze(name, p):
        x0, y0, x1, y1 = H.BILDER[name]
        img[y0:y1, x0:x1, :3] = np.clip(p[:y1 - y0, :x1 - x0], 0, 1)
    # Logo aus der Schild-Grafik des Shops (dort schon im Spiel)
    g = bpy.data.images.load(os.path.join(WURZEL, "assets", "buildings", "strand_gebaeude_shop_grafik.jpg"))
    gp = np.empty(g.size[0] * g.size[1] * 4, np.float32)
    g.pixels.foreach_get(gp)
    gp = gp.reshape(g.size[1], g.size[0], 4)[::-1, :, :3]
    logo, unter = gp[138:276, 30:262], gp[488:526, 220:424]
    bpy.data.images.remove(g)

    def kleben(ziel, bild, x, y, k):
        """Bild k-fach vergrößert, nur die hellen und grünen Stellen"""
        h, b = int(bild.shape[0] * k), int(bild.shape[1] * k)
        v = bild[(np.arange(h) / k).astype(int)][:, (np.arange(b) / k).astype(int)]
        hell = np.clip((v.max(2) - .42) * 5, 0, 1)[..., None]
        gruen = ((v[..., 1] - v[..., 0]) > .18)[..., None]
        farbe = np.where(gruen, (.36, .72, .22), (.92, .93, .92))
        ziel[y:y + h, x:x + b] = ziel[y:y + h, x:x + b] * (1 - hell) + farbe * hell
    b, h = 560, 330
    p = verlauf(b, h, (.20, .20, .21), (.33, .33, .33)) * (1 + rauschen(rng, b, h, 9, 6)[..., None] * .35 + rauschen(rng, b, h, 60, 36)[..., None] * .12)
    p[250:] *= (.80 + .35 * (rauschen(rng, b, 80, 40, 12) + .5))[..., None]
    fahrer(p, 400, 66, 62, (.10, .10, .11), (.88, .24, .14), (-1.2, -.8))
    kleben(p, logo, 164, 110, 1.0)
    kleben(p, unter, 178, 252, 1.0)
    for i in range(4):                                     # Flügel des Logos
        l, y = 132 - i * 26, 126 + i * 27
        for x0, x1 in ((152 - l, 152), (408, 408 + l)):
            p[y:y + 17, x0:x1] = (.45, .68, .32) if i == 0 else (.86, .87, .85)
    setze("plakat", p)
    b, h = 456, 257
    p = seebild(rng, b, h, ((.30, .52, .80), (.72, .84, .93)), ((.20, .42, .52), (.10, .26, .36)), hoch=.52)
    for _ in range(260):
        x = rng.uniform(60, 215)
        strich(p, (x, 205 - (x - 60) * .32 + rng.uniform(-26, 16)), (x + 3, 204 - (x - 60) * .32), rng.uniform(.6, 2.4), (.93, .96, .98))
    fahrer(p, 246, 112, 62)
    setze("tv", p)
    p = np.ones((70, 96, 3)) * .93
    for r in (12, 22, 32):
        yy2, xx2 = np.mgrid[0:70, 0:96]
        ab = np.hypot(xx2 - 48, yy2 - 54)
        p[(np.abs(ab - r) < 2.6) & (yy2 < 54 - np.abs(xx2 - 48) * .8)] = (.10, .10, .11)
    strich(p, (48, 53), (48.1, 53), 4, (.10, .10, .11))
    setze("wlan", p)
    p = np.ones((70, 136, 3)) * np.array((.02, .42, .24))
    p[[0, 1, 2, 67, 68, 69]] = .92
    p[:, [0, 1, 2, 133, 134, 135]] = .92
    w = (.95, .95, .95)                                    # laufende Figur und Pfeil
    strich(p, (44, 18), (44.1, 18), 5, w)
    for a, c in (((42, 26), (38, 42)), ((38, 42), (48, 50)), ((48, 50), (44, 60)), ((38, 42), (30, 50)), ((30, 50), (22, 50)), ((42, 27), (52, 36)), ((41, 27), (30, 34))):
        strich(p, a, c, 2.6, w)
    strich(p, (72, 36), (112, 36), 3, w)
    strich(p, (100, 24), (113, 36), 3, w)
    strich(p, (100, 48), (113, 36), 3, w)
    setze("notaus", p)
    bilder = [seebild(rng, 122, 92, ((.90, .55, .30), (.98, .80, .45)), ((.70, .42, .28), (.25, .18, .18)), (.10, .08, .07), .55, (.4, .42)),
              seebild(rng, 122, 92, ((.35, .60, .88), (.80, .90, .96)), ((.18, .48, .55), (.10, .32, .40))),
              seebild(rng, 122, 92, ((.60, .66, .74), (.88, .84, .78)), ((.45, .50, .52), (.25, .30, .33)), (.16, .20, .14), .5),
              seebild(rng, 122, 92, ((.95, .72, .55), (.98, .88, .70)), ((.80, .62, .50), (.45, .38, .40)), (.20, .16, .16), .6, (.7, .5)),
              seebild(rng, 122, 92, ((.45, .68, .90), (.85, .92, .96)), ((.72, .62, .46), (.80, .70, .54)), hoch=.5),
              seebild(rng, 122, 92, ((.30, .55, .85), (.75, .86, .95)), ((.15, .40, .55), (.08, .25, .38)), hoch=.4),
              seebild(rng, 122, 92, ((.55, .70, .82), (.90, .92, .90)), ((.20, .42, .38), (.12, .28, .26)), hoch=.62)]
    fahrer(bilder[1], 60, 40, 24)
    for x in (30, 78):                                     # Mast vor der Abendsonne
        strich(bilder[0], (x, 60), (x + 8, 12), .9, (.10, .07, .07))
        strich(bilder[0], (x + 16, 60), (x + 8, 12), .9, (.10, .07, .07))
    for i, p in enumerate(bilder):
        setze("foto%d" % i, p)
    p = np.ones((92, 122, 3)) * .06
    kleben(p, logo, 14, 14, .40)
    kleben(p, unter, 20, 74, .40)
    setze("fotologo", p)
    for i, n in enumerate(H.PAL):
        img[TH - 16:, i * H.PX:(i + 1) * H.PX, :3] = H.FARBEN[n]
    return speichern("Innen_Atlas", img)


def speichern(name, img):
    h, b = img.shape[:2]
    im = bpy.data.images.new(name, b, h)
    im.pixels.foreach_set(img[::-1].astype(np.float32).ravel())
    im.update()
    im.pack()
    return im


BODEN_M = 2.56                           # m je Bild


def bodenbild():
    """Vinyldielen 128 x 18 cm in Holzoptik, laufen von der Tür nach hinten"""
    rng = np.random.default_rng(5)
    n = 1024
    img = np.ones((n, n, 4), np.float32)
    ma = rauschen(rng, n, n, 160, 12, True) * .45 + rauschen(rng, n, n, 500, 40, True) * .25 + rauschen(rng, n, n, 40, 6, True) * .35
    reihen = 14
    for r in range(reihen):
        x0, x1 = r * n // reihen, (r + 1) * n // reihen
        v = int(rng.integers(0, n // 2))
        for k in range(2):
            idx = (np.arange(n // 2) + v + k * n // 2) % n
            ton = np.array((.40, .305, .225)) * rng.uniform(.88, 1.10)
            stueck = np.roll(ma, int(rng.integers(0, n)), 0)[idx][:, x0:x1]
            c = ton[None, None] * (1 + stueck[..., None] * .42)
            c[:2] *= .60
            img[idx[:, None], np.arange(x0, x1)[None], :3] = c
        img[:, x0:x0 + 2, :3] *= .60
    return speichern("Innen_Boden", np.clip(img, 0, 1))


def material(name, atl, bod):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    aus, p = t.nodes.new("ShaderNodeOutputMaterial"), t.nodes.new("ShaderNodeBsdfPrincipled")
    t.links.new(p.outputs[0], aus.inputs[0])
    p.inputs["Roughness"].default_value = {"Innen_Atlas": .72, "Innen_Boden": .48, "Innen_Metall": .28, "Innen_Glas": .05, "Innen_Leuchtet": .4}[name]
    m.use_backface_culling = name != "Innen_Glas"
    if name == "Innen_Metall":
        p.inputs["Base Color"].default_value = (.60, .60, .61, 1)
        p.inputs["Metallic"].default_value = .9
        return m
    if name == "Innen_Glas":
        p.inputs["Base Color"].default_value = (.80, .90, .92, 1)
        p.inputs["Alpha"].default_value = .14
        if hasattr(m, "surface_render_method"):
            m.surface_render_method = "BLENDED"
        return m
    b = t.nodes.new("ShaderNodeTexImage")
    b.image = bod if name == "Innen_Boden" else atl
    if name == "Innen_Leuchtet":
        p.inputs["Base Color"].default_value = (0, 0, 0, 1)
        p.inputs["Emission Strength"].default_value = 1
        t.links.new(b.outputs[0], p.inputs["Emission Color"])
    else:
        t.links.new(b.outputs[0], p.inputs["Base Color"])
    return m


# ---------------------------------------------------------------- Netz

class Netz(H.Netz):
    def __init__(self):
        super().__init__()
        self.glatt = []

    def flaeche(self, pts, aussen, tex, laengs=None, mat=0, wind=None):
        super().flaeche(pts, aussen, tex, laengs, mat, None)
        self.glatt.append(False)

    def quad_uv(self, pts, uvs, aussen, mat=0, glatt=False):
        """Fläche mit eigenen UV (0..1, v nach oben)"""
        pts = [Vector(p) for p in pts]
        if (pts[1] - pts[0]).cross(pts[2] - pts[1]).dot(Vector(aussen)) < 0:
            pts.reverse()
            uvs = uvs[::-1]
        i = len(self.v)
        self.v += [tuple(p) for p in pts]
        self.f.append(tuple(range(i, i + len(pts))))
        self.uv += list(uvs)
        self.mat.append(mat)
        self.glatt.append(glatt)

    def schlauch(self, ringe, tex, mat=0, zu="", bereich=(0, 1)):
        """Ringe gleicher Punktzahl zu einer glatten Haut verbinden; tex = Stoff (rundherum) oder Farbe; zu: a/e = Anfang/Ende schließen"""
        k = len(ringe[0])
        i0 = len(self.v)
        for r in ringe:
            self.v += [tuple(p) for p in r]
        if tex in STOFFE:
            j = list(STOFFE).index(tex)
            x0, y0 = j % SPALTEN * ZELLE + 2, STOFF_Y + j // SPALTEN * ZELLE + 2
            uv = lambda a, b: ((x0 + a * (ZELLE - 4)) / TW, 1 - (y0 + (bereich[0] + (bereich[1] - bereich[0]) * b) * (ZELLE - 4)) / TH)
        else:
            q = ((H.PAL.index(tex) + .5) * H.PX / TW, 8 / TH)
            uv = lambda a, b: q
        m = len(ringe) - 1
        mitte = [sum((Vector(p) for p in r), Vector()) / k for r in ringe]
        # Drehsinn einmal bestimmen, dort wo die Haut am steilsten steht (flache Krempen sagen nichts aus)
        beste = 0
        for r in range(m):
            a, b, c = Vector(ringe[r][0]), Vector(ringe[r][1]), Vector(ringe[r + 1][1])
            aus = (b - a).cross(c - b).normalized().dot(((a + b + c) / 3 - (mitte[r] + mitte[r + 1]) / 2).normalized())
            beste = aus if abs(aus) > abs(beste) else beste
        herum = beste < 0
        for r in range(m):
            for s in range(k):
                e = (s + 1) % k
                f = [i0 + r * k + s, i0 + r * k + e, i0 + (r + 1) * k + e, i0 + (r + 1) * k + s]
                u = [uv(s / k, r / m), uv((s + 1) / k, r / m), uv((s + 1) / k, (r + 1) / m), uv(s / k, (r + 1) / m)]
                if herum:
                    f.reverse()
                    u.reverse()
                self.f.append(tuple(f))
                self.uv += u
                self.mat.append(mat)
                self.glatt.append(True)
        for wo, r, nach in (("a", 0, 1), ("e", m, m - 1)):
            if wo in zu:
                pts = [Vector(p) for p in ringe[r]]
                self.quad_uv(pts, [uv(.25, .02 if wo == "a" else .97)] * k, mitte[r] - mitte[nach], mat, True)

    def drehkoerper(self, m, profil, tex, seg=8, mat=0, zu="ae"):
        """Profil [(Radius, Höhe)] um die Hochachse durch m"""
        m = Vector(m)
        self.schlauch([[m + Vector((math.cos(math.tau * i / seg) * r, math.sin(math.tau * i / seg) * r, h)) for i in range(seg)] for r, h in profil], tex, mat, zu)

    def rohr(self, punkte, r, tex="grau", mat=METALL, seg=6):
        ringe = []
        punkte = [Vector(p) for p in punkte]
        for i, p in enumerate(punkte):
            d = (punkte[min(i + 1, len(punkte) - 1)] - punkte[max(i - 1, 0)]).normalized()
            q = d.cross(UP if abs(d.z) < .9 else Vector((1, 0, 0))).normalized()
            t = d.cross(q)
            ringe.append([p + (q * math.cos(math.tau * k / seg) + t * math.sin(math.tau * k / seg)) * r for k in range(seg)])
        self.schlauch(ringe, tex, mat, "ae")


def quader(n, u0, u1, w0, w1, z0, z1, tex, ohne="", mat=0, laengs=None):
    lo, hi = (u0, w0, z0), (u1, w1, z1)
    for i in range(3):
        j, k = [a for a in range(3) if a != i]
        lang = [0, 0, 0]
        lang[j if hi[j] - lo[j] > hi[k] - lo[k] else k] = 1
        for s, w in ((-1, lo[i]), (1, hi[i])):
            if "uwz"[i] + ("-" if s < 0 else "+") in ohne:
                continue
            p = []
            for a, c in ((0, 0), (1, 0), (1, 1), (0, 1)):
                q = [w, w, w]
                q[j], q[k] = (lo[j], hi[j])[a], (lo[k], hi[k])[c]
                p.append(q)
            aus = [0, 0, 0]
            aus[i] = s
            n.flaeche(p, aus, tex, laengs or lang, mat)


def bild(n, name, mitte, rechts, b, h, mat=0, hoch=UP):
    """Bild auf der Wand: Mitte, Richtung nach rechts (vom Betrachter)"""
    m, r, o = Vector(mitte), Vector(rechts).normalized(), Vector(hoch).normalized()
    x0, y0, x1, y1 = H.BILDER[name]
    uv = [((x0 + 1) / TW, 1 - (y1 - 1) / TH), ((x1 - 1) / TW, 1 - (y1 - 1) / TH), ((x1 - 1) / TW, 1 - (y0 + 1) / TH), ((x0 + 1) / TW, 1 - (y0 + 1) / TH)]
    n.quad_uv([m - r * b / 2 - o * h / 2, m + r * b / 2 - o * h / 2, m + r * b / 2 + o * h / 2, m - r * b / 2 + o * h / 2], uv, r.cross(o), mat)


def text(n, inhalt, mitte, rechts, hoch, tex, fett=.0, mat=0, oben=UP):
    m, r, o = Vector(mitte), Vector(rechts).normalized(), Vector(oben).normalized()
    cu = bpy.data.curves.new("Schrift", "FONT")
    cu.body, cu.size, cu.align_x, cu.align_y, cu.resolution_u, cu.offset = inhalt, hoch, "CENTER", "CENTER", 2, fett
    ob = bpy.data.objects.new("Schrift", cu)
    me = ob.to_mesh()
    for p in me.polygons:
        n.flaeche([m + r * me.vertices[i].co.x + o * me.vertices[i].co.y for i in p.vertices], r.cross(o), tex, None, mat)
    ob.to_mesh_clear()
    bpy.data.objects.remove(ob)
    bpy.data.curves.remove(cu)


# ---------------------------------------------------------------- Kleidung

Z = random.Random(12)
# Rumpf: (Tiefe unter dem Haken, halbe Breite, halbe Dicke); Ärmel: Ansatz, Ende, Radius am Anfang/Ende; Beine: Ende, Radius
SCHNITT = {
    "shirt": ([(.150, .075, .040), (.170, .135, .050), (.215, .205, .052), (.33, .225, .050), (.55, .230, .052), (.80, .238, .060)], ((.185, .235), (.305, .425), .075, .080), None),
    "pulli": ([(.145, .085, .055), (.170, .140, .062), (.215, .215, .066), (.33, .240, .066), (.60, .245, .068), (.80, .225, .060)], ((.200, .240), (.315, .800), .075, .045), None),
    "jacke": ([(.135, .080, .060), (.170, .145, .070), (.215, .220, .076), (.35, .245, .078), (.65, .250, .080), (.92, .250, .078)], ((.205, .240), (.320, .850), .080, .050), None),
    "weste": ([(.150, .085, .045), (.170, .140, .056), (.230, .170, .062), (.36, .190, .064), (.50, .220, .066), (.70, .215, .062)], None, None),
    "neo_lang": ([(.140, .060, .045), (.170, .130, .055), (.215, .200, .060), (.35, .200, .060), (.60, .165, .056), (.85, .185, .060)], ((.190, .235), (.270, .830), .062, .038), (1.46, .085, .048)),
    "neo_kurz": ([(.140, .060, .045), (.170, .130, .055), (.215, .200, .060), (.35, .200, .060), (.60, .165, .056), (.85, .185, .060)], ((.190, .235), (.285, .440), .066, .062), (1.10, .088, .075)),
    "kleid": ([(.150, .100, .040), (.170, .130, .048), (.230, .160, .050), (.40, .170, .050), (.75, .215, .062), (1.05, .260, .070)], None, None),
}


def ring(m, a, b, k, phase=0.0, falte=0.0):
    out = []
    for i in range(k):
        t = math.tau * i / k
        f = 1 + falte * math.sin(3 * t + phase) + falte * .7 * math.sin(5 * t + phase * 2)
        out.append(m + Vector((math.cos(t) * a, -math.sin(t) * b * f, 0)))
    return out


def kleid(n, M, art, stoff, buegel="weiss", g=1.0):
    """Ein Teil am Bügel. M: Ursprung = Stange, x = Schulterbreite, −y = vorne"""
    rumpf, arm, bein = SCHNITT[art]
    ph, off = Z.uniform(0, 6), Z.uniform(-.012, .012)
    T = lambda r: [M @ p for p in r]
    n.schlauch([T(ring(Vector((off * i, 0, -z * g)), a * g, b, 10, ph, .05 * i)) for i, (z, a, b) in enumerate(rumpf)], stoff, 0, "" if bein else "e", (.0, .62) if bein else (0, 1))
    if arm:
        (x0, z0), (x1, z1), r0, r1 = arm
        for s in (-1, 1):
            p, q = Vector((s * x0 * g, 0, -z0 * g)), Vector((s * x1 * g, Z.uniform(-.02, .02), -z1 * g))
            m = p.lerp(q, .5) + Vector((s * .012, 0, 0))
            d = (q - p).normalized()
            quer = Vector((d.z, 0, -d.x))
            n.schlauch([T([c + quer * (math.cos(math.tau * i / 7) * r) + Vector((0, -math.sin(math.tau * i / 7) * r * .62, 0)) for i in range(7)])
                        for c, r in ((p - d * .03, r0 * .9), (p + d * .05, r0), (m, (r0 + r1) / 2), (q, r1))], stoff, 0, "e", (.08, .9))
    if bein:
        z1, r0, r1 = bein
        for s in (-1, 1):
            p, q = Vector((s * .095 * g, 0, -.83 * g)), Vector((s * .115 * g, 0, -z1 * g))
            n.schlauch([T(ring(p.lerp(q, t), r0 + (r1 - r0) * t, (r0 + (r1 - r0) * t) * .62, 7)) for t in (0, .4, 1)], stoff, 0, "e", (.6, 1))
    if buegel:                                             # Kleiderbügel
        for s in (-1, 1):
            n.balken(M @ Vector((0, 0, -.105 * g)), M @ Vector((s * .185 * g, 0, -.178 * g)), .012, .022, buegel, UP, "e")
        n.balken(M @ Vector((0, 0, .006)), M @ Vector((0, 0, -.11 * g)), .005, .005, "grau", M.to_3x3() @ Vector((1, 0, 0)), "e")


def hose(n, M, stoff):
    """Boardshorts am Klammerbügel"""
    T = lambda r: [M @ p for p in r]
    ph = Z.uniform(0, 6)
    n.schlauch([T(ring(Vector((0, 0, -z)), a, b, 10, ph, f)) for z, a, b, f in ((.10, .185, .020, 0), (.13, .19, .034, .02), (.33, .215, .046, .05))], stoff, 0, "a", (0, .5))
    for s in (-1, 1):
        n.schlauch([T(ring(Vector((s * x, 0, -z)), a, b, 7, ph, .05)) for x, z, a, b in ((.10, .32, .112, .045), (.12, .60, .125, .050))], stoff, 0, "e", (.5, 1))
        n.balken(M @ Vector((s * .15, 0, -.06)), M @ Vector((s * .15, 0, -.125)), .02, .03, "weiss", M.to_3x3() @ Vector((0, 1, 0)))
    n.balken(M @ Vector((-.17, 0, -.06)), M @ Vector((.17, 0, -.06)), .012, .016, "weiss")
    n.balken(M @ Vector((0, 0, .006)), M @ Vector((0, 0, -.06)), .005, .005, "grau", (1, 0, 0), "e")


def lage(p, vorne, dreh=0.0):
    """Bügel an der Stange bei p, Vorderseite zeigt nach vorne (waagrecht)"""
    v = Vector(vorne).normalized()
    v = Matrix.Rotation(dreh, 3, "Z") @ v
    x = v.cross(UP)                                        # −y = vorne
    x = -x
    return Matrix(((x.x, -v.x, 0, p[0]), (x.y, -v.y, 0, p[1]), (0, 0, 1, p[2]), (0, 0, 0, 1)))


def reihe(n, p, q, was, vorne=None, eng=.075, g=1.0):
    """Stange von p nach q voll hängen: was = [(Schnitt, Stoff, Anzahl)]; vorne = Richtung der Vorderseiten (sonst entlang der Stange)"""
    p, q = Vector(p), Vector(q)
    d = (q - p).normalized()
    teile = [(a, s) for a, s, k in was for _ in range(k)]
    schritt = min(eng, ((q - p).length - .08) / max(len(teile) - 1, 1))
    t = ((q - p).length - schritt * (len(teile) - 1)) / 2
    for a, s in teile:
        M = lage(p + d * t, vorne or d, Z.uniform(-.13, .13))
        if a == "hose":
            hose(n, M, s)
        else:
            kleid(n, M, a, s, g=g * Z.uniform(.96, 1.03))
        t += schritt


def kappe(n, m, dreh, tex, schirm=None):
    m = Vector(m)
    D = Matrix.Rotation(dreh, 3, "Z")
    n.schlauch([[m + D @ Vector((math.cos(math.tau * i / 9) * r * 1.12, math.sin(math.tau * i / 9) * r, h)) for i in range(9)] for r, h in ((.088, 0), (.086, .05), (.066, .092), (.03, .113), (.004, .117))], tex)
    v = [m + D @ Vector((.085 * math.cos(a) * 1.05 + b, .083 * math.sin(a) * c, h)) for a, b, c, h in ((-1.1, 0, 1, .004), (-.6, .085, .95, -.004), (0, .10, 1, -.006), (.6, .085, .95, -.004), (1.1, 0, 1, .004))]
    n.flaeche(v, UP, schirm or ("schwarz" if tex in STOFFE else tex))
    n.flaeche([p - UP * .004 for p in v], -UP, "matt")


def hut(n, m, normal, tex="bast"):
    """Strohhut, an der Wand (normal waagrecht) oder liegend (normal = oben)"""
    m, a = Vector(m), Vector(normal).normalized()
    e1 = a.orthogonal().normalized()
    e2 = a.cross(e1)
    n.schlauch([[m + (e1 * math.cos(math.tau * i / 14) + e2 * math.sin(math.tau * i / 14)) * r + a * h for i in range(14)]
                for r, h in ((.21, .004), (.20, .0), (.215, .012), (.105, .022), (.098, .09), (.07, .118), (.01, .112))], tex)
    n.schlauch([[m + (e1 * math.cos(math.tau * i / 14) + e2 * math.sin(math.tau * i / 14)) * r + a * h for i in range(14)] for r, h in ((.107, .024), (.104, .045))], "schwarz")


# ---------------------------------------------------------------- Raum

KW, KM = [], []                          # Kollision: Wände, Tresen und hohe Kleiderreihen (auch Kamera), übrige Möbel


def wand(n, a, b, z0, z1, aus, tex="wand"):
    """senkrechte Fläche von a nach b (u, w)"""
    n.flaeche([(*a, z0), (*b, z0), (*b, z1), (*a, z1)], aus, tex)


def raum(n):
    # Boden (UV in Metern) und Schwelle
    def boden(u0, u1, w0, w1):
        n.quad_uv([(u0, w0, ZF), (u1, w0, ZF), (u1, w1, ZF), (u0, w1, ZF)], [(u / BODEN_M, w / BODEN_M) for u, w in ((u0, w0), (u1, w0), (u1, w1), (u0, w1))], UP, BODEN)
    boden(U0, U1, W0, W1)
    boden(TUER[0], TUER[1], .0, W0)
    boden(G_U1, U0, G_TUER[0], G_TUER[1])
    boden(G_U0, G_U1, G_W0, G_W1)
    # Vorderwand mit Fenstern und Tür
    F = (0, 1, 0)
    k = [U0, FENSTER[0][0], FENSTER[0][1], TUER[0], TUER[1], FENSTER[1][0], FENSTER[1][1], U1]
    for i in (0, 2, 4, 6):
        wand(n, (k[i], W0), (k[i + 1], W0), ZF, ZD, F)
    wand(n, (TUER[0], W0), (TUER[1], W0), TUER[2], ZD, F)
    for a, b in FENSTER:
        wand(n, (a, W0), (b, W0), ZF, .88, F)
        wand(n, (a, W0), (b, W0), 1.90, ZD, F)
        n.flaeche([(a, .06, .88), (b, .06, .88), (b, W0, .88), (a, W0, .88)], UP, "lack")
        n.flaeche([(a, .06, 1.9), (b, .06, 1.9), (b, W0, 1.9), (a, W0, 1.9)], -UP, "lack")
        wand(n, (a, .06), (a, W0), .88, 1.9, (1, 0, 0), "lack")
        wand(n, (b, .06), (b, W0), .88, 1.9, (-1, 0, 0), "lack")
        n.flaeche([(a, .055, .93), (b, .055, .93), (b, .055, 1.84), (a, .055, 1.84)], (0, 1, 0), "weiss", None, GLAS)
        for t in (1 / 3, 2 / 3):
            u = a + (b - a) * t
            quader(n, u - .035, u + .035, .058, .10, .90, 1.88, "weiss", "z-z+")
    for u, s in ((TUER[0], 1), (TUER[1], -1)):
        wand(n, (u, .0), (u, W0), ZF, TUER[2], (s, 0, 0), "lack")
    n.flaeche([(TUER[0], 0, TUER[2]), (TUER[1], 0, TUER[2]), (TUER[1], W0, TUER[2]), (TUER[0], W0, TUER[2])], -UP, "lack")
    quader(n, TUER[0] - .06, TUER[0], W0, W0 + .015, ZF, TUER[2] + .06, "grau", "w-")
    quader(n, TUER[1], TUER[1] + .06, W0, W0 + .015, ZF, TUER[2] + .06, "grau", "w-")
    quader(n, TUER[0], TUER[1], W0, W0 + .015, TUER[2], TUER[2] + .06, "grau", "w-")
    bild(n, "notaus", (3.78, W0 + .012, 2.26), (-1, 0, 0), .30, .155)
    # Seiten, Rückwand mit Durchblick ins Lager, abgeteilter Raum mit Durchgang
    d0, d1, dz = G_TUER
    for u, s in ((U0, 1), (G_U1, -1)):
        a, b = (W0, W1) if s > 0 else (G_W0, G_W1)
        wand(n, (u, a), (u, d0), ZF, ZD, (s, 0, 0))
        wand(n, (u, d1), (u, b), ZF, ZD, (s, 0, 0))
        wand(n, (u, d0), (u, d1), dz, ZD, (s, 0, 0))
    wand(n, (U1, W0), (U1, W1), ZF, ZD, (-1, 0, 0))
    wand(n, (U0, W1), (.98, W1), ZF, ZD, (0, -1, 0))
    wand(n, (1.62, W1), (U1, W1), ZF, ZD, (0, -1, 0))
    wand(n, (.98, W1), (1.62, W1), 2.0, ZD, (0, -1, 0))
    for u, s in ((.98, 1), (1.62, -1)):                    # Öffnung zum überdachten Lager
        wand(n, (u, W1), (u, L_W0), ZF, 2.0, (s, 0, 0), "lack")
    n.flaeche([(.98, W1, 2), (1.62, W1, 2), (1.62, L_W0, 2), (.98, L_W0, 2)], -UP, "lack")
    n.flaeche([(.98, W1, ZF), (1.62, W1, ZF), (1.62, L_W0, ZF), (.98, L_W0, ZF)], UP, "latte1")
    r, d0, d1, dz = .08, 4.62, 5.42, 2.02
    wand(n, (RAUM_U, RAUM_W), (U1, RAUM_W), ZF, ZD, (0, -1, 0))
    wand(n, (RAUM_U + r, RAUM_W + r), (U1, RAUM_W + r), ZF, ZD, (0, 1, 0))
    for u, s in ((RAUM_U, -1), (RAUM_U + r, 1)):
        wand(n, (u, RAUM_W), (u, d0), ZF, ZD, (s, 0, 0))
        wand(n, (u, d1), (u, W1), ZF, ZD, (s, 0, 0))
        wand(n, (u, d0), (u, d1), dz, ZD, (s, 0, 0))
    for w, s in ((d0, 1), (d1, -1)):
        quader(n, RAUM_U - .02, RAUM_U + r + .02, w - (.05 if s > 0 else 0), w + (0 if s > 0 else .05), ZF, dz + .05, "lack", "z-")
    quader(n, RAUM_U - .02, RAUM_U + r + .02, d0, d1, dz, dz + .05, "lack")
    # Tür links hinten zum Gastro-Raum: Zarge, Blatt steht offen im Gastro-Raum
    d0, d1, dz = G_TUER
    for w0, w1 in ((d0, d0 + .04), (d1 - .04, d1)):
        quader(n, G_U1 - .015, U0 + .015, w0, w1, ZF, dz - .04, "lack", "z-z+")
    quader(n, G_U1 - .015, U0 + .015, d0, d1, dz - .04, dz, "lack")
    quader(n, G_U1 - .90, G_U1 - .04, d1 - .05, d1 - .01, ZF + .01, dz - .05, "weiss")
    quader(n, G_U1 - .84, G_U1 - .72, d1 - .095, d1 - .05, 1.03, 1.06, "grau", "", METALL)
    KM.append((G_U1 - .90, G_U1 - .04, d1 - .06, d1, 0, 2))
    # Decke mit Balken an den Containerfugen, Schrauben, Kabelkanälen
    quader(n, .04, 7.46, .04, 6.05, ZD, ZD + .06, "deckfarbe", "u-u+w-w+")
    for u in (2.52, 4.98):
        quader(n, u - .08, u + .08, W0, W1, ZD - .10, ZD, "deckfarbe", "z+")
        quader(n, u + .08, u + .115, W0, W1, ZD - .035, ZD, "deckfarbe", "z+u-")
    for w in (1.95, 3.42):
        n.balken((U0, w, ZD - .012), (U1, w, ZD - .012), .035, .024, "weiss", UP, "eo")
    n.balken((4.35, W0, ZD - .012), (4.35, 3.42, ZD - .012), .03, .024, "weiss", UP, "eo")
    for u, w in ((4.35, 1.95), (1.75, 4.55)):
        quader(n, u - .10, u + .10, w - .07, w + .07, ZD - .14, ZD, "latte0", "z+")
    for i in range(10):
        for j in range(5):
            u, w = .45 + i * .72 + (j % 2) * .1, .7 + j * 1.2
            n.flaeche([(u - .008, w - .008, ZD - .002), (u + .008, w - .008, ZD - .002), (u + .008, w + .008, ZD - .002), (u - .008, w + .008, ZD - .002)], -UP, "grau")
    n.drehkoerper((1.0, .28, ZD - .045), ((.05, .045), (.05, .01), (.03, 0)), "weiss", 10)      # Rauchmelder, Kamera
    n.drehkoerper((.55, 3.62, ZD - .11), ((.045, .11), (.045, .05), (.03, .01), (.004, 0)), "weiss", 10)
    quader(n, RAUM_U - .035, RAUM_U, 4.22, 4.36, 1.95, 2.09, "weiss", "u+")
    # Fußmatte
    quader(n, 3.36, 4.20, .24, .84, ZF, ZF + .012, "matt", "z-")
    for i in range(9):
        quader(n, 3.40 + i * .088, 3.43 + i * .088, .26, .82, ZF + .012, ZF + .016, "schwarz", "z-")
    # Kollision
    KW.extend([(-.1, 7.6, .0, 7.2, -.2, ZF), (-.1, 7.6, 0, 7.2, ZD - .1, ZD + .2), (G_U1, U0, 0, d0 + .02, 0, 2.5), (G_U1, U0, d1 - .02, 6.6, 0, 2.5), (G_U1, U0, d0, d1, dz - .04, 2.5), (U1, 7.5, 0, 6.6, 0, 2.5), (0, .98, W1, 6.6, 0, 2.5), (1.62, 7.5, W1, 6.6, 0, 2.5),
               (0, 7.5, 7.1, 7.2, 0, 2.5), (.98, 1.62, W1, 7.2, 2.0, 2.5), (0, TUER[0], .02, W0, 0, 2.5), (TUER[1], 7.5, .02, W0, 0, 2.5), (TUER[0], TUER[1], .02, W0, TUER[2], 2.5),
               (RAUM_U, 7.5, RAUM_W, RAUM_W + r, 0, 2.5), (RAUM_U, RAUM_U + r, RAUM_W, d0, 0, 2.5), (RAUM_U, RAUM_U + r, d1, W1, 0, 2.5), (RAUM_U, RAUM_U + r, d0, d1, dz, 2.5)])


def lager(n):
    """Öffnung hinten links zum überdachten Lagerplatz (draußen: Dielen, Lattenzaun mit Grün dahinter, helles Wellplattendach,
    Ständer mit liegenden Brettern wie auf dem Foto) und der abgeteilte Raum"""
    u0, u1, w0, w1, h = L_U0, L_U1, L_W0, L_W1, 2.36
    n.flaeche([(u0, w0, ZF - .06), (u1, w0, ZF - .06), (u1, w1, ZF - .06), (u0, w1, ZF - .06)], UP, "schwarz")
    for i in range(8):                                     # Dielen
        a = w0 + (w1 - w0) * i / 8
        n.flaeche([(u0, a, ZF - .03), (u1, a, ZF - .03), (u1, a + .125, ZF - .03), (u0, a + .125, ZF - .03)], UP, "dunkel%d" % (i % 2), (1, 0, 0))
    n.flaeche([(u0, w1, ZF - .03), (u1, w1, ZF - .03), (u1, w1, h), (u0, w1, h)], (0, -1, 0), "laub")
    for i in range(14):
        quader(n, u0, u1, w1 - .05, w1 - .025, .10 + i * .135, .20 + i * .135, "latte%d" % (i % 3), "w+u-u+")
    for u in (u0 + .3, 1.55, u1 - .3):
        quader(n, u - .04, u + .04, w1 - .13, w1 - .05, ZF - .03, h, "latte1", "z-z+")
    for u, s in ((u0, 1), (u1, -1)):
        wand(n, (u, w0), (u, w1), ZF - .03, h, (s, 0, 0), "dunkel0")
    wand(n, (u0, w0), (.98, w0), ZF - .03, h, (0, 1, 0), "dunkel1")
    wand(n, (1.62, w0), (u1, w0), ZF - .03, h, (0, 1, 0), "dunkel1")
    wand(n, (.98, w0), (1.62, w0), 2.0, h, (0, 1, 0), "dunkel1")
    k = 54                                                 # Wellplatte, lichtdurchlässig
    for i in range(k):
        a, b = u0 + (u1 - u0) * i / k, u0 + (u1 - u0) * (i + 1) / k
        za, zb = (h - .02 + .018 * (1 if j % 2 else -1) for j in (i, i + 1))
        n.flaeche([(a, w0, za), (b, w0, zb), (b, w1, zb), (a, w1, za)], -UP, "platte_hell")
    for w in (w0 + .25, w1 - .3):
        quader(n, u0, u1, w - .025, w + .025, h - .11, h - .035, "latte0", "u-u+z+")
    # Ständer: die Bretter liegen mit der Spitze zur Öffnung
    for u in (1.00, 1.50):
        for w in (w0 + .10, w1 - .17):
            quader(n, u - .02, u + .02, w - .02, w + .02, ZF - .03, 1.86, "matt", "z-")
    for i in range(8):
        z = .30 + i * .20
        for w in (w0 + .10, w1 - .17):
            quader(n, 1.0, 1.5, w - .012, w + .012, z - .025, z, "matt")
        f, r = (("creme", "matt"), ("tuerkis", "weiss"), ("lachs", "schwarz"), ("schwarz", "gruen"), ("weiss", "blau"), ("orange", "schwarz"), ("flieder", "weiss"), ("oliv", "creme"))[i]
        umriss = [(1.25 + x, w0 - .02 + y) for x, y in ((-.10, .02), (.10, .02), (.17, .09), (.20, .22), (.21, .90), (-.21, .90), (-.20, .22), (-.17, .09))]
        auf = lambda y: .045 * max(0, 1 - (y - w0) / .32) ** 2      # Aufbiegung der Spitze
        for a, b, c, d in ((0, 1, 2, 7), (7, 2, 3, 6), (6, 3, 4, 5)):
            p = [umriss[j] for j in (a, b, c, d)]
            n.flaeche([(x, y, z + .022 + auf(y)) for x, y in p], UP, f)
            n.flaeche([(x, y, z + .004 + auf(y)) for x, y in p], -UP, r)
        for (xa, ya), (xb, yb) in zip(umriss, umriss[1:] + umriss[:1]):
            n.flaeche([(xa, ya, z + .004 + auf(ya)), (xb, yb, z + .004 + auf(yb)), (xb, yb, z + .022 + auf(yb)), (xa, ya, z + .022 + auf(ya))], ((ya - yb), (xb - xa), 0) if (ya - yb) * ((xa + xb) / 2 - 1.25) + (xb - xa) * ((ya + yb) / 2 - w0 - .45) > 0 else ((yb - ya), (xa - xb), 0), "sohle")
    KM.append((.96, 1.64, 6.06, 7.1, 0, 2))
    n.rohr([(5.40, 5.70, 1.72), (7.36, 5.70, 1.72)], .014)
    reihe(n, (5.45, 5.70, 1.72), (7.3, 5.70, 1.72), [("jacke", "oliv", 3), ("pulli", "grau", 4), ("shirt", "senf", 3), ("jacke", "schwarz", 5), ("pulli", "navy", 3)], None, .10)
    for i in range(3):
        quader(n, 6.75, 7.36, 4.0, 5.2, .5 + i * .55, .53 + i * .55, "hell", "u+")
        for k in range(3):
            quader(n, 6.85, 7.3, 4.06 + k * .38, 4.38 + k * .38, .53 + i * .55, .53 + i * .55 + Z.uniform(.18, .36), Z.choice(["creme", "blau", "braun", "weiss"]), "z-u+")
    KM.extend([(5.3, 7.4, 5.45, 6.0, 0, 1.8), (6.75, 7.4, 3.95, 5.25, 0, 1.9)])


def latten(n, a, b, aus, z0=.86, z1=2.34):
    """Lattenwand aus Palettenholz von a nach b (u, w), dahinter schaut die weiße Wand durch"""
    a, b, aus = Vector((*a, 0)), Vector((*b, 0)), Vector(aus)
    i, z = 0, z0
    while z < z1:
        n.balken(a + aus * .018 + UP * z, b + aus * .018 + UP * z, .036, .115, "latte%d" % (i % 3), UP)
        i += 1
        z += .205
    for t in (.12, .5, .88):
        p = a.lerp(b, t)
        n.balken(p + aus * .006 + UP * (z0 - .1), p + aus * .006 + UP * z1, .07, .012, "latte1", aus, "eu")


SCHUHE = [("creme", "tuerkis", "weiss"), ("lachs", "schwarz", "weiss"), ("schwarz", "matt", "matt"), ("weiss", "grau", "schwarz"), ("flieder", "weiss", "schwarz"),
          ("weiss", "schwarz", "orange"), ("neon", "schwarz", "schwarz"), ("oliv", "braun", "creme"), ("grau", "tuerkis", "weiss"), ("weiss", "lachs", "grau")]


def schuh_vorlage():
    """Bindung des Spiels, stark vereinfacht: [(Punkte, Teil)], Zehen zeigen nach −y"""
    alt = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(WURZEL, "assets", "board", "boot.glb"))
    neu = [o for o in bpy.data.objects if o not in alt]
    ob = next(o for o in neu if o.type == "MESH")
    mod = ob.modifiers.new("weniger", "DECIMATE")
    mod.ratio = .075
    me = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    namen = [m.name.split(".")[0] for m in ob.data.materials]
    M = ob.matrix_world
    ecken = [tuple(M @ v.co) for v in me.vertices]
    flaechen = [(tuple(p.vertices), namen[p.material_index], tuple(p.normal)) for p in me.polygons]
    for o in neu:
        bpy.data.objects.remove(o)
    return ecken, flaechen


def schuh(n, vorlage, m, dreh, farben):
    ecken, flaechen = vorlage
    M = Matrix.Translation(m) @ Matrix.Rotation(dreh, 4, "Z")
    i0 = len(n.v)
    n.v += [tuple(M @ Vector(p)) for p in ecken]
    teil = {"olive": farben[0], "camo": farben[1], "orange": farben[2], "white": "sohle", "black": "schwarz", "plate": "matt", "strap": farben[2]}
    for f, name, _ in flaechen:
        n.f.append(tuple(i0 + i for i in f))
        n.uv += [((H.PAL.index(teil.get(name, "schwarz")) + .5) * H.PX / TW, 8 / TH)] * len(f)
        n.mat.append(0)
        n.glatt.append(True)


def links(n):
    """Linke Wand: Bindungen, Schuhkartons, Bretter-Reihe (Bretter stellt das Spiel), Helme (Spiel), Fernseher, Schrank mit Klappe"""
    latten(n, (U0, .25), (U0, 3.42), (1, 0, 0))
    v = schuh_vorlage()
    i = 0
    for r, z in enumerate((1.30, 1.71, 2.03)):
        for k in range(4):
            w = .52 + k * .42 + (r % 2) * .10
            quader(n, U0 + .036, U0 + .30, w - .09, w + .09, z - .018, z, "latte2", "u-")
            schuh(n, v, (U0 + .17, w, z), math.pi / 2 + Z.uniform(-.12, .12), SCHUHE[i % len(SCHUHE)])
            i += 1
    for r in range(3):                                     # Vorführ-Kartons: schwarz mit Helm bzw. Brille hinter Folie
        for k in range(2):
            w0, z0 = .78 + k * .37, .24 + r * .27
            quader(n, U0 + .04, U0 + .33, w0, w0 + .35, z0, z0 + .25, "schwarz", "u-z-")
            n.flaeche([(U0 + .332, w0 + .04, z0 + .07), (U0 + .332, w0 + .31, z0 + .07), (U0 + .332, w0 + .31, z0 + .22), (U0 + .332, w0 + .04, z0 + .22)], (1, 0, 0), "grau" if (r + k) % 2 else "innen")
            n.flaeche([(U0 + .333, w0 + .10, z0 + .02), (U0 + .333, w0 + .25, z0 + .02), (U0 + .333, w0 + .25, z0 + .055), (U0 + .333, w0 + .10, z0 + .055)], (1, 0, 0), "weiss")
    quader(n, U0, U0 + .36, .74, 1.56, .06, .24, "latte1", "u-")
    KM.append((0, .48, .74, 1.56, 0, 1.06))
    # Sockelleiste der Bretter-Reihe
    n.balken((.62, 1.66, ZF + .03), (.62, 3.44, ZF + .03), .05, .06, "latte1", UP)
    KM.append((0, .72, 1.6, 3.46, 0, 1.5))
    for w in (2.02, 2.42, 2.82, 3.22):                     # Haken für die Helme
        for z in (1.62, 1.90, 2.18):
            n.balken((U0 + .03, w, z), (U0 + .16, w, z), .02, .02, "schwarz", UP)
    # Fernseher am Schwenkarm, leicht zum Raum gedreht
    a = math.radians(14)
    aus = Vector((math.cos(a), -math.sin(a), 0))
    re = UP.cross(aus)                                     # Richtung nach rechts für den Betrachter
    m = Vector((.42, 4.05, 1.86))
    n.balken(m - re * .60 - aus * .035, m + re * .60 - aus * .035, .06, .70, "schwarz", UP)
    bild(n, "tv", m, re, 1.12, .63, LICHT)
    n.balken((U0, 4.15, 1.86), m - aus * .06, .10, .10, "matt", UP)
    # Schrank: Rahmen dunkles Holz, Seiten gekalkt, darauf Spiegel
    u0, u1, w0, w1, z1 = U0, .80, 3.62, 4.42, 1.10
    quader(n, u0, u1, w0, w1, ZF, z1, "dunkel0", "u-z-", 0)
    for i in range(7):
        z = .14 + i * .135
        quader(n, u0 + .08, u1 - .08, w0 - .014, w0, z, z + .13, "kalk%d" % (i % 4), "w+")
        quader(n, u1, u1 + .014, w0 + .08, w1 - .08, z, z + .13, "kalk%d" % ((i + 2) % 4), "u-")
    quader(n, u0, u1 + .03, w0 - .03, w1 + .03, z1, z1 + .035, "dunkel1", "u-z-")
    n.balken((.40, 3.86, z1 + .035), (.32, 3.90, z1 + .42), .28, .015, "weiss", (1, 0, 0))
    n.flaeche([(.408 - .080 * t, 3.86 + .04 * t + s, z1 + .06 + .36 * t) for t, s in ((0, -.125), (0, .125), (.95, .125), (.95, -.125))], (1, 0, .2), "spiegel")
    KW.append((0, .84, 3.58, 4.46, 0, 1.13))
    # Handtücher bei der Küchentür
    kleid(n, lage((U0 + .06, 4.72, 1.78), (1, 0, 0)), "kleid", "tuch", None, .9)
    kleid(n, lage((.52, W1 - .08, 1.74), (0, -1, 0)), "pulli", "oliv", None)


def vorne(n):
    """Unter und über den Fenstern: Neopren links, Jacken rechts, Regalbretter mit Kartons und Kappen"""
    for a, b in FENSTER:
        quader(n, a - .15, b + .1, W0, W0 + .30, 2.02, 2.045, "latte0", "w-")
        for u in (a, (a + b) / 2, b):
            n.balken((u, W0, 1.93), (u, W0 + .27, 2.02), .03, .03, "latte1", UP, "e")
    for i, (u, f) in enumerate(((.32, "blau"), (.62, "blau"), (.92, "schwarz"), (1.24, "blau"), (1.62, "matt"), (1.94, "blau"))):
        quader(n, u, u + .28, W0 + .03, W0 + .29, 2.045, 2.045 + (.17 if i % 2 else .26), f, "z-w-")
        n.flaeche([(u + .06, W0 + .291, 2.09), (u + .22, W0 + .291, 2.09), (u + .22, W0 + .291, 2.13), (u + .06, W0 + .291, 2.13)], (0, 1, 0), "weiss")
    for i, f in enumerate(("schwarz", "schwarz", "navy", "schwarz", "oliv", "schwarz", "anthrazit")):
        kappe(n, (5.45 + i * .26, W0 + .13, 2.047), 1.57 + Z.uniform(-.15, .15), f)
    # links Neopren-Anzüge auf der Stange, rechts Jacken und Pullover
    for u0, u1 in ((.30, 2.45), (5.12, 7.10)):
        n.rohr([(u0, W0, 1.70), (u0, .46, 1.70)], .012)
        n.rohr([(u1, W0, 1.70), (u1, .46, 1.70)], .012)
        n.rohr([(u0 - .02, .46, 1.70), (u1 + .02, .46, 1.70)], .015)
    reihe(n, (.36, .46, 1.70), (2.42, .46, 1.70), [("neo_lang", "neo_schwarz", 9), ("neo_lang", "neo_navy", 3), ("neo_kurz", "neo_blau", 4), ("neo_kurz", "neo_schwarz", 6)], (1, 0, 0), .095)
    reihe(n, (5.16, .46, 1.70), (7.06, .46, 1.70), [("jacke", "schwarz", 5), ("pulli", "grau", 2), ("jacke", "oliv", 2), ("pulli", "batik", 1), ("pulli", "senf", 1), ("jacke", "schwarz", 5), ("pulli", "logo_grau", 3),
                                                    ("jacke", "anthrazit", 2)], (-1, 0, 0), .09)
    KW.extend([(.1, 2.5, .1, .70, 0, 1.72), (5.1, 7.4, .1, .70, 0, 1.72)])
    # Holzpfosten neben der Tür mit Haken: dicke Anzüge
    quader(n, 4.72, 4.86, W0, W0 + .14, ZF, ZD, "dunkel0", "w-z-z+")
    n.rohr([(4.79, .26, 2.0), (4.79, .56, 1.93)], .010)
    for k, s in enumerate(("neo_navy", "neo_navy", "neo_schwarz")):
        kleid(n, lage((4.79, .36 + k * .085, 1.98 - k * .02), (0, 1, 0), Z.uniform(-.1, .1)), "neo_kurz", s)
    KW.append((4.56, 5.02, .1, .62, 0, 1.9))


def rechts(n):
    """Rechte Wand und die Wand des abgeteilten Raums: Latten mit Kleidung, Vorhang der Umkleide, Tisch mit Kappen und Korb"""
    latten(n, (U1, 1.0), (U1, 3.76), (-1, 0, 0))
    latten(n, (RAUM_U + .02, RAUM_W), (U1 - .04, RAUM_W), (0, -1, 0))
    # flach hängende Teile an der rechten Wand
    for w, z, a, s in ((1.30, 2.22, "shirt", "senf"), (1.86, 2.22, "shirt", "batik"), (2.42, 2.22, "shirt", "logo_schwarz")):
        kleid(n, lage((U1 - .10, w, z), (-1, 0, 0)), a, s)
    hose(n, lage((U1 - .10, 1.32, 1.45), (-1, 0, 0)), "navy")
    hose(n, lage((U1 - .10, 1.86, 1.45), (-1, 0, 0)), "blumen")
    hose(n, lage((U1 - .10, 2.42, 1.45), (-1, 0, 0)), "ringel_sw")
    hut(n, (U1 - .05, 2.86, 2.02), (-1, 0, 0))
    # Umkleide in der Ecke: Rohr mit zusammengeschobenem schwarzem Vorhang
    n.rohr([(U1, 3.02, 2.24), (6.72, 3.02, 2.24), (6.60, 3.14, 2.24), (6.60, RAUM_W, 2.24)], .014)
    falten = []
    for i in range(22):
        t = i / 21
        falten.append((U1 - .03 - t * .34, 3.02 + .045 * (1 if i % 2 else -1)))
    for (a, b), (c, d) in zip(falten, falten[1:]):
        for s in (1, -1):
            n.quad_uv([(a, b, .12), (c, d, .12), (c, d, 2.23), (a, b, 2.23)], [((H.PAL.index("matt") + .5) * H.PX / TW, 8 / TH)] * 4, (0, -s, 0), 0)
    KW.append((7.0, 7.4, 2.95, 3.1, 0, 2.2))
    # Stange vor der Trennwand: Pullover, Handtuch, Kleid
    for u in (5.36, 6.50):
        n.balken((u, RAUM_W, 1.98), (u, 3.46, 1.98), .03, .05, "schwarz", UP)
    n.rohr([(5.28, 3.50, 1.955), (6.56, 3.50, 1.955)], .013)
    reihe(n, (5.30, 3.50, 1.955), (6.54, 3.50, 1.955), [("pulli", "block", 3), ("pulli", "pink", 2), ("shirt", "ringel_rot", 2), ("kleid", "weiss", 2), ("shirt", "lachs", 2), ("pulli", "weiss", 1), ("shirt", "orange", 1)], (-1, 0, 0), .10)
    KW.append((5.26, 6.6, 3.2, 3.8, 0, 1.9))
    # Tisch aus Stahlrohr und Holz neben dem Tresen: Kappen, unten Korbtasche
    u0, u1, w0, w1, h = 5.52, 6.42, 2.42, 2.90, .84
    quader(n, u0, u1, w0, w1, h, h + .04, "latte2")
    for u in (u0 + .02, u1 - .02):
        for w in (w0 + .02, w1 - .02):
            n.balken((u, w, ZF), (u, w, h), .025, .025, "schwarz", (1, 0, 0), "e")
    quader(n, u0, u1, w0, w1, .22, .245, "latte1")
    for i, f in enumerate(("schwarz", "camo", "navy", "beige", "schwarz", "rot", "hellblau", "schwarz")):
        kappe(n, (u0 + .14 + (i % 4) * .21, w0 + .13 + (i // 4) * .23, h + .04), Z.uniform(-2.2, -.9), f)
    n.schlauch([ring(Vector((u0 + .26, 2.66, z)), a, b, 12) for z, a, b in ((.247, .15, .10), (.40, .21, .14), (.56, .20, .13), (.55, .19, .12), (.40, .19, .12))], "bast", 0, "a")
    n.rohr([(u0 + .16, 2.56, .55), (u0 + .19, 2.56, .72), (u0 + .33, 2.56, .72), (u0 + .36, 2.56, .55)], .010, "kuchen", 0)
    quader(n, u0 + .52, u0 + .84, 2.50, 2.82, .245, .44, "weiss", "z+z-")
    KM.append((u0, u1, w0, w1, 0, .9))


def staender(n, m, dreh, l, teile, h=1.42):
    """Rollständer aus Chromrohr, voll behängt"""
    D = Matrix.Translation((m[0], m[1], 0)) @ Matrix.Rotation(dreh, 4, "Z")
    P = lambda x, y, z: D @ Vector((x, y, z))
    for s in (-1, 1):
        x = s * l / 2
        n.rohr([P(x, 0, ZF + .12), P(x, 0, h)], .014)
        n.rohr([P(x, -.26, ZF + .11), P(x, .26, ZF + .11)], .014)
        for y in (-.25, .25):
            n.schlauch([[P(x + d, y + .04 * math.cos(math.tau * i / 8), ZF + .04 + .04 * math.sin(math.tau * i / 8)) for i in range(8)] for d in (-.012, .012)], "schwarz", 0, "ae")
            n.balken(P(x, y, ZF + .05), P(x, y, ZF + .11), .02, .02, "grau", (1, 0, 0), "e")
    n.rohr([P(-l / 2, 0, ZF + .13), P(l / 2, 0, ZF + .13)], .010)
    n.rohr([P(-l / 2 - .04, 0, h), P(l / 2 + .04, 0, h)], .015)
    reihe(n, P(-l / 2 + .02, 0, h), P(l / 2 - .02, 0, h), teile, None, .07)
    e = [P(x, y, 0) for x in (-l / 2 - .05, l / 2 + .05) for y in (-.27, .27)]
    KM.append((min(p.x for p in e), max(p.x for p in e), min(p.y for p in e), max(p.y for p in e), 0, h + .02))


def mitte(n):
    staender(n, (2.10, 1.62), math.radians(4), 1.50, [("shirt", "lachs", 2), ("shirt", "senf", 1), ("shirt", "logo_schwarz", 4), ("shirt", "rot", 1), ("shirt", "logo_weiss", 3), ("shirt", "hellblau", 2),
                                                      ("shirt", "navy", 2), ("shirt", "ringel_sw", 1), ("shirt", "petrol", 1), ("shirt", "logo_weiss", 2), ("shirt", "senf", 2)])
    staender(n, (5.75, 1.52), math.radians(-3), 1.30, [("hose", "anthrazit", 3), ("hose", "camo", 2), ("hose", "petrol", 2), ("hose", "ringel_sw", 1), ("hose", "blumen", 2), ("hose", "bordeaux", 2), ("hose", "karo", 2),
                                                       ("hose", "navy", 3)], 1.28)


def flasche(n, m, tex, h=.23, r=.031, et="etikett", seg=6):
    m = Vector(m)
    n.drehkoerper(m, ((r, 0), (r, h * .58), (r * .42, h * .80), (r * .42, h)), tex, seg, 0, "e")
    n.drehkoerper(m, ((r * 1.05, h * .16), (r * 1.05, h * .46)), et, seg, 0, "")


def tresen(n):
    u0, u1, w0, w1, h = T_U0, T_U1, T_W, T_W + T_TIEF, T_H
    dicke = .075
    # Vorderseite: gekalkte Bretter mit versetzten Stößen, unten dunkle Fuge und helle Leiste
    stoss = 3.62
    for i in range(7):
        z0 = .20 + i * .122
        for k, (a, b) in enumerate(((u0, stoss - .003), (stoss + .003, u1))):
            quader(n, a, b, w0 + (.004 if (i + k) % 2 else 0), w0 + .03, z0, z0 + .119, "kalk%d" % ((i * 3 + k * 2) % 4), "w+")
    n.flaeche([(u0, w0 + .02, .10), (u1, w0 + .02, .10), (u1, w0 + .02, h - dicke), (u0, w0 + .02, h - dicke)], (0, -1, 0), "schwarz")
    n.balken((u0, w0 - .005, .105), (u1, w0 - .005, .105), .03, .09, "hell", UP)
    # Seite links: dunkle Bohlen, offene Rückseite mit Fächern
    for k in range(4):
        quader(n, u0 - .03, u0 + .03, w0 + .005 + k * .16, w0 + .155 + k * .16, ZF, h - dicke, "dunkel%d" % (k % 2))
    quader(n, u1 - .03, u1, w0 + .03, w1, ZF, h - dicke, "dunkel0", "u+")
    for z in (.16, .58):
        quader(n, u0 + .03, u1 - .03, w0 + .03, w1 - .04, z, z + .03, "hell", "u-u+w-")
    for u in (2.75, 3.62, 4.45):
        quader(n, u - .02, u + .02, w0 + .03, w1 - .04, .19, h - dicke, "dunkel1", "z+z-")
    quader(n, 2.85, 3.28, 3.30, 3.66, .61, .93, "schwarz", "z-")                                        # Tresor
    n.schlauch([[Vector((3.16 + .035 * math.cos(math.tau * i / 10), w, .77 + .035 * math.sin(math.tau * i / 10))) for i in range(10)] for w in (3.66, 3.685)], "grau", 0, "e")
    quader(n, 2.92, 3.04, 3.66, 3.665, .70, .84, "grau", "w-")
    for i, f in enumerate(("schwarz", "schwarz", "rot", "schwarz")):                                   # Ordner
        quader(n, 3.70 + i * .085, 3.775 + i * .085, 3.34, 3.64, .61, .92, f, "z-")
        n.flaeche([(3.715 + i * .085, 3.641, .68), (3.76 + i * .085, 3.641, .68), (3.76 + i * .085, 3.641, .84), (3.715 + i * .085, 3.641, .84)], (0, 1, 0), "papier")
    quader(n, 4.50, 5.05, 3.30, 3.62, .19, .42, "weiss", "z-")
    quader(n, 1.95, 2.6, 3.30, 3.62, .19, .50, "braun", "z-")
    # Platte: zwei Bohlen mit Baumkante vorne
    for a, b, saat in ((u0 - .10, 3.60, 3), (3.61, u1 + .02, 8)):
        rnd = random.Random(saat)
        k = int((b - a) / .11)
        vorn = []
        for i in range(k + 1):
            u = a + (b - a) * i / k
            vorn.append((u, w0 - .115 + .022 * math.sin(u * 5.3 + saat) + .012 * math.sin(u * 13 + saat) + rnd.uniform(-.006, .006)))
        hinten = w1 + .05
        x0, y0, y1 = 0, *H.REIHEN["platte"]
        U = lambda u: u / H.FAKTOR + saat * .31
        V = lambda w: 1 - (y1 - 2 - (y1 - y0 - 4) * (w - (w0 - .16)) / (hinten - w0 + .16)) / TH
        for (ua, wa), (ub, wb) in zip(vorn, vorn[1:]):
            n.quad_uv([(ua, wa, h), (ub, wb, h), (ub, hinten, h), (ua, hinten, h)], [(U(ua), V(wa)), (U(ub), V(wb)), (U(ub), V(hinten)), (U(ua), V(hinten))], UP)
            n.flaeche([(ua, wa, h), (ub, wb, h), (ub, wb + .03, h - dicke), (ua, wa + .03, h - dicke)], (0, -1, 0), "kante", (1, 0, 0))
            n.flaeche([(ua, wa + .03, h - dicke), (ub, wb + .03, h - dicke), (ub, w0 + .02, h - dicke), (ua, w0 + .02, h - dicke)], -UP, "dunkel1", (1, 0, 0))
        for u, w, s in ((a, vorn[0][1], -1), (b, vorn[-1][1], 1)):
            wand(n, (u, w), (u, hinten), h - dicke, h, (s, 0, 0), "dunkel0")
        wand(n, (a, hinten), (b, hinten), h - dicke, h, (0, 1, 0), "dunkel0")
    # Klappe mit Stern: an der linken Ecke angeschlagen, steht offen nach hinten
    a = math.radians(108)
    d = Vector((math.cos(a), math.sin(a), 0))
    p, q = Vector((u0 - .05, w1 - .02, .53)), Vector((u0 - .05, w1 - .02, .53)) + d * .74
    n.balken(p, q, .03, .84, "schwarz", UP)
    for z in (.24, .80):
        n.balken(p + UP * (z - .53) - d * .05, p + UP * (z - .53) + d * .10, .045, .05, "grau", UP)
    aus = Vector((d.y, -d.x, 0))
    aus = aus if aus.x < 0 else -aus
    s = q - d * .16 + UP * .26 + aus * .018
    e = UP.cross(aus)
    stern = [s + (e * math.sin(math.tau * i / 10) + UP * math.cos(math.tau * i / 10)) * (.075 if i % 2 == 0 else .032) for i in range(10)]
    for i in range(10):
        n.flaeche([s, stern[i], stern[(i + 1) % 10]], aus, "stern")
    KW.append((u0 - .1, u1, w0 - .1, w1 + .03, 0, h))
    KM.append((min(p.x, q.x), max(p.x, q.x), p.y, q.y, 0, .95))
    # Weiße Stange mit Westen vor der Front
    z = 1.00
    n.rohr([(1.98, w0, z), (1.98, w0 - .20, z), (2.02, w0 - .26, z), (3.12, w0 - .26, z), (3.16, w0 - .20, z), (3.16, w0, z)], .014, "weiss", 0)
    reihe(n, (2.02, w0 - .26, z), (3.13, w0 - .26, z), [("weste", "weste_schwarz", 5), ("weste", "weste_bordeaux", 2), ("weste", "weste_oliv", 2), ("weste", "weste_weiss", 2), ("weste", "weste_flieder", 2), ("weste", "weste_weiss", 1),
                                                       ("weste", "weste_mint", 4)], (1, 0, 0), .064)
    KM.append((1.95, 3.2, w0 - .5, w0, 0, 1.0))
    # Foto-Collage um das Logo
    for i, (x, y) in enumerate(((-.03, .245), (.20, .235), (-.225, .10), (.265, .06), (-.20, -.13), (.02, -.215), (.235, -.17))):
        hochkant = i in (0, 2, 5)
        b, hh = (.135, .175) if hochkant else (.185, .140)
        m = Vector((3.72 + x, w0 - .003 - i * .0004, .70 + y))
        n.flaeche([m + Vector((sx * b / 2, 0, sz * hh / 2)) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))], (0, -1, 0), "papier")
        bild(n, "foto%d" % i, m + Vector((0, -.002, 0)), (1, 0, 0), b - .02, hh - .02)
    bild(n, "fotologo", (3.735, w0 - .006, .715), (1, 0, 0), .20, .15)
    # Schwarze Tragetasche am Haken rechts
    n.schlauch([ring(Vector((4.86, w0 - .085, z)), a, b, 10, 1.0, .06) for z, a, b in ((.24, .20, .055), (.30, .235, .07), (.55, .225, .062), (.72, .205, .03))], "schwarz", 0, "a")
    for s in (-.09, .09):
        n.rohr([(4.86 + s, w0 - .085, .71), (4.86 + s * .5, w0 - .05, .86), (4.86, w0 - .03, .94)], .009, "matt", 0)
    text(n, "WAKE\nPORT", (4.86, w0 - .150, .50), (1, 0, 0), .085, "weiss", .002)
    KM.append((4.6, 5.12, w0 - .2, w0, 0, .8))


def auf_dem_tresen(n):
    h, w0 = T_H, T_W
    # Eimer mit Logo und Flaschen
    m = Vector((2.55, w0 + .16, h))
    n.drehkoerper(m, ((.085, 0), (.105, .20), (.098, .20), (.090, .13)), "schwarz", 14, 0, "ae")
    text(n, "WAKE\nPORT", m + Vector((0, -.104, .115)), (1, 0, 0), .050, "weiss", .001, 0, Vector((0, -.1, 1)))
    for k in range(4):
        a = k * 1.7 + .4
        flasche(n, m + Vector((.045 * math.cos(a), .045 * math.sin(a), .10)), ("flasche_b", "flasche_g")[k % 2], .22, .028)
    # Brillenständer mit Preisschild in Blattform, Korb mit Kleinkram
    p = Vector((1.98, w0 + .26, h))
    quader(n, p.x - .15, p.x + .15, p.y - .11, p.y + .11, h, h + .03, "matt", "z-")
    for x in (-.14, .14):
        n.balken(p + Vector((x, 0, .03)), p + Vector((x, 0, .56)), .016, .016, "schwarz", (1, 0, 0), "e")
    n.balken(p + Vector((-.14, 0, .56)), p + Vector((.14, 0, .56)), .016, .016, "schwarz")
    for r in range(4):
        z = .12 + r * .115
        n.balken(p + Vector((-.14, .012, z)), p + Vector((.14, .012, z)), .01, .01, "matt", UP, "e")
        for k, x in enumerate((-.072, .072)):
            for s in (-.026, .026):
                n.schlauch([[p + Vector((x + s + .024 * math.cos(math.tau * i / 8), y, z + .017 * math.sin(math.tau * i / 8))) for i in range(8)] for y in (-.012, -.020)],
                           ("schwarz", "braun", "blau", "orange", "matt", "tuerkis", "schwarz", "rot")[r * 2 + k], 0, "ae")
    blatt = p + Vector((.02, -.05, .50))
    for s, g in ((-1, 1.0), (1, .8)):
        c = blatt + Vector((s * .07, 0, s * .06))
        n.flaeche([c + Vector((math.cos(t) * .10 * g, -.002 * s, math.sin(t) * .055 * g + math.cos(t) * .04 * s)) for t in np.linspace(0, math.tau, 12, endpoint=False)], (0, -1, 0), "neon")
    text(n, "SALE", blatt + Vector((-.07, -.006, -.06)), (1, 0, -.35), .045, "schwarz", .001, 0, (.35, 0, 1))
    quader(n, 2.20, 2.42, w0 + .20, w0 + .46, h, h + .11, "schwarz", "z-z+")
    for k in range(7):
        n.drehkoerper((2.25 + (k % 3) * .06, w0 + .26 + (k // 3) * .07, h + .02), ((.028, 0), (.034, .07), (.02, .13)), ("pink", "lachs", "tuerkis", "weiss", "pink", "gelb", "blau")[k], 7, 0, "e")
    # Alukoffer mit Aufkleber, Klingel, Faltblätter
    quader(n, 3.02, 3.26, w0 + .10, w0 + .32, h, h + .20, "grau", "z-", METALL)
    n.flaeche([(3.04, w0 + .098, h + .02), (3.24, w0 + .098, h + .02), (3.24, w0 + .098, h + .18), (3.04, w0 + .098, h + .18)], (0, -1, 0), "schwarz")
    text(n, "PORT\nGIRLS", (3.14, w0 + .095, h + .10), (1, 0, 0), .058, "weiss", .001)
    n.drehkoerper((3.50, w0 + .22, h), ((.045, 0), (.045, .012), (.040, .030), (.018, .048), (.005, .05), (.005, .06)), "grau", 12, METALL)
    for k in range(3):
        quader(n, 3.32 + k * .012, 3.42 + k * .012, w0 + .06, w0 + .20, h + k * .003, h + k * .003 + .003, ("hellgruen", "papier", "blau")[k] if ("hellgruen", "papier", "blau")[k] in H.FARBEN else "gruen", "z-")
    # Kuchen unter der Glashaube
    m = Vector((4.22, w0 + .24, h))
    n.drehkoerper(m, ((.06, 0), (.02, .012), (.02, .035), (.155, .045), (.155, .052)), "weiss", 16)
    for k in range(6):
        a = k * math.tau / 6
        n.drehkoerper(m + Vector((.075 * math.cos(a), .075 * math.sin(a), .052)), ((.026, 0), (.034, .03), (.030, .05), (.01, .058)), ("kuchen", "braun")[k % 2], 7)
    n.drehkoerper(m + UP * .053, ((.135, 0), (.135, .07), (.105, .12), (.05, .148), (.012, .155), (.016, .18), (.004, .19)), "weiss", 16, GLAS, "")
    # Kräutertopf, Trinkhalme, Karte im Aufsteller
    m = Vector((4.78, w0 + .20, h))
    n.drehkoerper(m, ((.05, 0), (.062, .075), (.055, .075)), "matt", 10)
    for k in range(18):
        a, r = k * 2.4, Z.uniform(.05, .11)
        s = m + Vector((math.cos(a) * .02, math.sin(a) * .02, .07))
        t = m + Vector((math.cos(a) * r, math.sin(a) * r, Z.uniform(.12, .19)))
        q = Vector((-math.sin(a), math.cos(a), 0)) * .012
        for v in (1, -1):
            n.flaeche([s, s.lerp(t, .6) + q, t, s.lerp(t, .6) - q], (0, 0, v), "blatt")
    m = Vector((5.03, w0 + .18, h))
    n.drehkoerper(m, ((.045, 0), (.045, .13)), "grau", 12, METALL)
    for k in range(9):
        a = k * 2.4
        n.balken(m + Vector((.02 * math.cos(a), .02 * math.sin(a), .05)), m + Vector((.055 * math.cos(a), .055 * math.sin(a), .23)), .007, .007, "schwarz", (1, 0, 0))
    n.balken((4.48, w0 + .20, h), (4.48, w0 + .24, h + .18), .13, .006, "schwarz", (0, 1, 0))
    n.flaeche([(4.425, w0 + .193, h + .015), (4.535, w0 + .193, h + .015), (4.535, w0 + .230, h + .17), (4.425, w0 + .230, h + .17)], (0, -1, .1), "papier")
    # Kasse/Laptop hinter der Platte
    quader(n, 3.62, 3.98, w0 + .44, w0 + .68, h, h + .018, "matt", "z-")
    n.balken((3.80, w0 + .45, h + .018), (3.80, w0 + .37, h + .25), .36, .012, "schwarz", (0, 1, 0))
    n.flaeche([(3.64, w0 + .456, h + .03), (3.96, w0 + .456, h + .03), (3.96, w0 + .382, h + .24), (3.64, w0 + .382, h + .24)], (0, 1, .3), "kuehl", None, LICHT)


def kuehlschrank(n, i, a, w, kopf=None):
    """Getränke-Kühlschrank mit Glastür: linke Kante a, Rückseite w, i = Sortierung"""
    b, v = a + .67, w - .62
    for x0, x1 in ((a, a + .045), (b - .045, b)):
        quader(n, x0, x1, v, w - .02, ZF, 2.0, "schwarz", "z-")
    quader(n, a, b, v, w - .02, ZF, .22, "schwarz", "z-")
    quader(n, a, b, v, w - .02, 1.78, 2.0, "schwarz")
    n.flaeche([(a, w - .06, .2), (b, w - .06, .2), (b, w - .06, 1.8), (a, w - .06, 1.8)], (0, -1, 0), "grau")
    for x in (a + .05, b - .062):                      # Leuchtstreifen neben der Tür
        n.flaeche([(x, v + .03, .26), (x + .012, v + .03, .26), (x + .012, v + .03, 1.75), (x, v + .03, 1.75)], (0, -1, 0), "kuehl", None, LICHT)
    n.flaeche([(a + .04, v + .02, 1.775), (b - .04, v + .02, 1.775), (b - .04, w - .08, 1.775), (a + .04, w - .08, 1.775)], -UP, "kuehl", None, LICHT)
    if kopf:                                               # leuchtender Kopf ohne Schrift
        n.flaeche([(a + .03, v - .003, 1.81), (b - .03, v - .003, 1.81), (b - .03, v - .003, 1.97), (a + .03, v - .003, 1.97)], (0, -1, 0), kopf, None, LICHT)
    else:
        text(n, "DRINKS", ((a + b) / 2, v - .004, 1.89), (1, 0, 0), .13, "kuehl", .003, LICHT)
    for r in range(5):
        z = .24 + r * .305
        quader(n, a + .045, b - .045, v + .05, w - .07, z - .012, z, "lack", "u-u+w+")
        for k in range(7):
            for j in range(2):
                f = (("flasche_b", "etikett"), ("flasche_g", "etikett"), ("flasche_h", "gelb"), ("flasche_b", "rot"), ("orange", "weiss"))[(r + i * 2 + k // 4) % 5]
                flasche(n, (a + .09 + k * .0815, v + .12 + j * .13, z), f[0], .235, .030, f[1], 6)
    n.flaeche([(a + .045, v + .004, .22), (b - .045, v + .004, .22), (b - .045, v + .004, 1.78), (a + .045, v + .004, 1.78)], (0, -1, 0), "weiss", None, GLAS)
    n.balken((b - .075, v - .02, .85), (b - .075, v - .02, 1.25), .02, .02, "grau", (1, 0, 0))


def dose(n, m, f, r=.034, h=.12):
    n.drehkoerper(m, ((r * .9, 0), (r, .008), (r, h - .01), (r * .82, h)), f, 8)


def tuete(n, m, f, b=.17, h=.23, aus=(0, 1, 0)):
    """Chipstüte, steht"""
    m, a = Vector(m), Vector(aus)
    e = UP.cross(a)
    n.schlauch([[m + e * x * b / 2 * g + a * y * d + UP * z for x, y in ((-1, 0), (-.6, 1), (.6, 1), (1, 0), (.6, -1), (-.6, -1))]
                for z, g, d in ((0, .92, .012), (.03, 1, .032), (h * .55, 1, .045), (h - .03, 1, .02), (h, 1, .003))], f, 0, "ae")


def gastro(n):
    """Gastro-Raum im linken Anbau (nach dem Foto durchs Verkaufsfenster): Regal, Kühlschränke und Anrichte an der Rückwand, am Fenster der
    Tisch mit Kasse, links Pizzaofen und Eistruhe. Marken sind weggelassen."""
    u0, u1, w0, w1 = G_U0, G_U1, G_W0, G_W1
    a, b, z0, z1 = G_FENSTER
    # Wände, Decke, Fensterlaibung; rechte Scheibe ist zur Seite geschoben, dort wird verkauft
    wand(n, (u0, w0), (a, w0), ZF, ZD, (0, 1, 0))
    wand(n, (b, w0), (u1, w0), ZF, ZD, (0, 1, 0))
    wand(n, (a, w0), (b, w0), ZF, z0, (0, 1, 0))
    wand(n, (a, w0), (b, w0), z1, ZD, (0, 1, 0))
    wand(n, (u0, w1), (u1, w1), ZF, ZD, (0, -1, 0))
    wand(n, (u0, w0), (u0, w1), ZF, ZD, (1, 0, 0))
    quader(n, u0 - .02, u1 + .02, w0 - .02, w1 + .02, ZD, ZD + .05, "deckfarbe", "u-u+w-w+")
    n.flaeche([(a, 3.60, z0 + .001), (b, 3.60, z0 + .001), (b, w0, z0 + .001), (a, w0, z0 + .001)], UP, "lack")
    n.flaeche([(a, 3.60, z1), (b, 3.60, z1), (b, w0, z1), (a, w0, z1)], -UP, "lack")
    for u, s in ((a, 1), (b, -1)):
        wand(n, (u, 3.60), (u, w0), z0, z1, (s, 0, 0), "lack")
    for w in (3.625, 3.645):                               # beide Scheiben hintereinander
        n.flaeche([(a + .06, w, z0 + .06), (-3.77, w, z0 + .06), (-3.77, w, z1 - .05), (a + .06, w, z1 - .05)], (0, -1, 0), "weiss", None, GLAS)
    n.balken((u0, w1 - .012, ZD - .05), (u1, w1 - .012, ZD - .05), .024, .035, "weiss", UP, "eo")
    for u in (-4.6, -1.6):                                 # Leuchten
        quader(n, u - .60, u + .60, 4.84, 4.96, ZD - .05, ZD, "weiss", "z+")
        n.flaeche([(u - .57, 4.86, ZD - .052), (u + .57, 4.86, ZD - .052), (u + .57, 4.94, ZD - .052), (u - .57, 4.94, ZD - .052)], -UP, "kuehl", None, LICHT)
    # ---- Tisch am Fenster
    t0, t1, h, t = -5.05, -2.15, 1.0, w0 + .66
    quader(n, t0, t1, w0, t, h - .045, h, "weiss", "w-")
    n.flaeche([(t0, t + .001, h - .045), (t1, t + .001, h - .045), (t1, t + .001, h), (t0, t + .001, h)], (0, 1, 0), "hell")
    for u in (t0 + .03, -3.62, t1 - .03):
        quader(n, u - .03, u + .03, w0 + .01, t - .04, ZF, h - .045, "lack", "z-z+")
    quader(n, t0 + .06, t1 - .06, w0 + .01, t - .06, .42, .45, "lack", "u-u+w-")
    for i, (u, b2, hh, f) in enumerate(((-4.95, .42, .30, "braun"), (-4.48, .36, .22, "creme"), (-4.06, .34, .33, "braun"), (-3.52, .46, .26, "weiss"), (-3.0, .30, .34, "creme"), (-2.64, .36, .24, "braun"))):
        quader(n, u, u + b2, w0 + .06, t - .10, .45 if i % 2 else ZF, (.45 if i % 2 else ZF) + hh, f, "z-")
    # Kasse: Lade, Bildschirm zum Verkäufer, kleine Kundenanzeige zum Fenster, Kartenleser, Bondrucker
    k = Vector((-2.62, w0 + .36, h))
    quader(n, k.x - .21, k.x + .21, k.y - .20, k.y + .20, h, h + .10, "schwarz", "z-")
    n.flaeche([(k.x - .19, k.y + .201, h + .015), (k.x + .19, k.y + .201, h + .015), (k.x + .19, k.y + .201, h + .085), (k.x - .19, k.y + .201, h + .085)], (0, 1, 0), "matt")
    quader(n, k.x - .02, k.x + .02, k.y + .20, k.y + .206, h + .045, h + .06, "grau", "w-", METALL)
    n.balken(k + Vector((0, -.02, .10)), k + Vector((0, -.05, .24)), .06, .05, "matt", (1, 0, 0))
    n.balken(k + Vector((0, .05, .17)), k + Vector((0, -.07, .40)), .36, .022, "schwarz", (0, 1, .5))
    e, o = Vector((0, .013, .0)), Vector((0, -.12, .23)).normalized()
    m, q = k + Vector((0, -.01, .285)), Vector((0, .23, .12)).normalized()
    n.flaeche([m + q * .0125 + Vector((x * .165, 0, 0)) + o * y * .115 for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))], q, "kuehl", None, LICHT)
    for i in range(3):                                     # Tasten auf dem Bildschirm
        for j in range(4):
            c = m + q * .0135 + Vector((-.125 + j * .062, 0, 0)) + o * (-.07 + i * .055)
            n.flaeche([c + Vector((x * .026, 0, 0)) + o * y * .021 for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))], q, ("gruen", "orange", "blau", "gelb")[(i + j) % 4], None, LICHT)
    quader(n, k.x - .08, k.x + .08, k.y - .165, k.y - .15, h + .10, h + .17, "matt", "z-")
    n.flaeche([(k.x - .07, k.y - .166, h + .11), (k.x + .07, k.y - .166, h + .11), (k.x + .07, k.y - .166, h + .16), (k.x - .07, k.y - .166, h + .16)], (0, -1, 0), "lichtgruen", None, LICHT)
    quader(n, -3.10, -3.02, w0 + .14, w0 + .30, h, h + .035, "schwarz", "z-")
    n.flaeche([(-3.09, w0 + .22, h + .036), (-3.03, w0 + .22, h + .036), (-3.03, w0 + .29, h + .036), (-3.09, w0 + .29, h + .036)], UP, "kuehl", None, LICHT)
    quader(n, -2.36, -2.22, w0 + .24, w0 + .42, h, h + .13, "matt", "z-")
    quader(n, -2.33, -2.25, w0 + .30, w0 + .302, h + .13, h + .19, "papier")
    # Auslage hinter der Scheibe: Plexiglas-Kasten mit Riegeln, Becher mit orangen Trinkhalmen, Zucker, Servietten, Eimer
    for i in range(4):
        for j in range(2):
            quader(n, -4.52 + i * .085, -4.45 + i * .085, w0 + .06 + j * .14, w0 + .18 + j * .14, h + .02 + j * .05, h + .05 + j * .05, ("rot", "blau", "braun", "gelb")[(i + j) % 4])
    quader(n, -4.55, -4.18, w0 + .03, w0 + .36, h, h + .02, "weiss", "z-")
    n.flaeche([(-4.55, w0 + .03, h + .02), (-4.18, w0 + .03, h + .02), (-4.18, w0 + .20, h + .30), (-4.55, w0 + .20, h + .30)], (0, -1, .6), "weiss", None, GLAS)
    m = Vector((-4.06, w0 + .14, h))
    n.drehkoerper(m, ((.045, 0), (.05, .13)), "weiss", 10, GLAS, "a")
    for i in range(12):
        c = i * 2.4
        n.balken(m + Vector((.02 * math.cos(c), .02 * math.sin(c), .01)), m + Vector((.05 * math.cos(c), .05 * math.sin(c), .23)), .008, .008, "orange", (1, 0, 0))
    n.drehkoerper((-3.93, w0 + .12, h), ((.035, 0), (.035, .11), (.015, .14), (.008, .17)), "weiss", 9)
    for i, f in enumerate(("weiss", "gelb", "rot")):       # Soßen
        flasche(n, (-3.83 + i * .07, w0 + .26, h), f, .20, .026, "papier")
    quader(n, -3.82, -3.68, w0 + .05, w0 + .13, h, h + .17, "papier", "z-")
    n.flaeche([(-3.80, w0 + .049, h + .03), (-3.70, w0 + .049, h + .03), (-3.70, w0 + .049, h + .11), (-3.80, w0 + .049, h + .11)], (0, -1, 0), "gruen")
    n.drehkoerper((-3.50, w0 + .13, h), ((.055, 0), (.075, .14), (.07, .14), (.06, .06)), "grau", 12, METALL)
    for i in range(4):
        quader(n, -3.545 + i * .022, -3.53 + i * .022, w0 + .09, w0 + .17, h + .07, h + .17, ("blau", "weiss")[i % 2])
    quader(n, -3.36, -3.20, w0 + .12, w0 + .24, h, h + .004, "papier", "z-")
    for i, f in enumerate(("rot", "gelb", "rot")):
        tuete(n, (-4.92 + i * .10, w0 + .20 + i * .07, h), f, aus=(0, -1, 0))
    for r in range(3):
        for i in range(3 - r):
            dose(n, (-4.93 + r * .04 + i * .08, w0 + .47, h + r * .10), "gruen" if (r + i) % 2 else "tuerkis", .038, .10)
    KW.append((t0, t1, w0 - .04, t, 0, h))
    KM.append((a, b, 3.58, w0 + .02, .9, 2.1))             # durchs Fenster klettert keiner
    # ---- Rückwand von links: Regal mit Snacks, zwei Kühlschränke, Anrichte mit Kaffeemaschine
    r0, r1, v = -5.00, -3.80, w1 - .40
    for i in range(6):
        quader(n, r0, r1, w1 - .012, w1, .30 + i * .36, .60 + i * .36, "latte%d" % (i % 3), "w+")
    for u in (r0, r1 - .035):
        quader(n, u, u + .035, v, w1 - .012, ZF, 2.12, "schwarz", "z-w+")
    for i in range(6):
        z = .16 + i * .37
        quader(n, r0 + .035, r1 - .035, v, w1 - .012, z, z + .025, "schwarz", "u-u+w+")
        z += .025
        if i == 5:
            continue
        if i in (1, 3):
            for k in range(13):
                for j in range(2):
                    for y in range(2):
                        dose(n, (r0 + .09 + k * .083, v + .06 + j * .09, z + y * .12), ("gruen", "rot", "orange", "blau")[(k // 3 + i + y) % 4])
        elif i == 2:
            for k in range(6):
                tuete(n, (r0 + .14 + k * .185, v + .10, z), ("rot", "gelb", "blau", "orange", "gruen", "rot")[k], aus=(0, -1, 0))
        else:
            x = r0 + .05
            while x < r1 - .24:
                b2, hh = Z.uniform(.13, .20), Z.uniform(.12, .28)
                quader(n, x, x + b2, v + .02, w1 - .08, z, z + hh, Z.choice(("rot", "orange", "gelb", "creme", "blau", "braun", "flieder")), "z-w+")
                n.flaeche([(x + .02, v + .019, z + hh * .35), (x + b2 - .02, v + .019, z + hh * .35), (x + b2 - .02, v + .019, z + hh * .75), (x + .02, v + .019, z + hh * .75)], (0, -1, 0), "weiss")
                x += b2 + .012
    KW.append((r0, r1, v, w1, 0, 2.1))
    kuehlschrank(n, 1, -3.74, w1, "kopfgruen")
    kuehlschrank(n, 2, -3.04, w1, "kopfgruen")
    KW.append((-3.76, -2.36, w1 - .64, w1, 0, 2.0))
    s0, s1, h = -2.30, -1.02, .92
    quader(n, s0, s1, w1 - .56, w1, ZF, h, "lack", "w+z-")
    for k in range(3):
        c = s0 + .025 + k * .42
        quader(n, c, c + .39, w1 - .575, w1 - .56, .14, h - .05, "weiss", "w+")
        quader(n, c + .14, c + .25, w1 - .59, w1 - .575, h - .14, h - .125, "grau", "w+", METALL)
    quader(n, s0 - .01, s1 + .01, w1 - .60, w1, h, h + .04, "grau", "w+z-")
    KW.append((s0 - .02, s1 + .02, w1 - .62, w1, 0, 1.0))
    h += .04
    # Kaffeemaschine mit zwei Gruppen, Milchtüte, Becherstapel
    quader(n, -2.18, -1.62, w1 - .48, w1 - .08, h, h + .12, "schwarz", "z-")
    quader(n, -2.18, -1.62, w1 - .28, w1 - .08, h + .12, h + .30, "schwarz", "z-")
    quader(n, -2.18, -1.62, w1 - .48, w1 - .08, h + .30, h + .46, "schwarz")
    quader(n, -2.15, -1.65, w1 - .485, w1 - .30, h + .12, h + .13, "grau", "z-", METALL)
    for u in (-2.03, -1.77):
        n.drehkoerper((u, w1 - .39, h + .225), ((.02, 0), (.035, .02), (.035, .075)), "grau", 10, METALL)
        n.rohr([(u, w1 - .42, h + .27), (u, w1 - .55, h + .255)], .012, "matt", 0)
        n.drehkoerper((u, w1 - .39, h + .13), ((.022, 0), (.034, .06), (.030, .06)), "weiss", 9)
    n.flaeche([(-2.02, w1 - .482, h + .35), (-1.78, w1 - .482, h + .35), (-1.78, w1 - .482, h + .41), (-2.02, w1 - .482, h + .41)], (0, -1, 0), "kuehl", None, LICHT)
    quader(n, -2.28, -2.21, w1 - .40, w1 - .33, h, h + .20, "papier", "z-")
    for k in range(3):
        n.drehkoerper((-1.50 + k * .10, w1 - .42, h), ((.030, 0), (.042, .22), (.036, .22)), ("braun", "weiss", "braun")[k], 9)
    # Zapfsäule für Sirup, Tüten am Gestell, darüber Regalbrett mit Bechern und Kräutern
    for k in range(4):
        flasche(n, (-1.52 + k * .085, w1 - .20, h), ("rot", "orange", "flasche_h", "gelb")[k], .29, .032)
    for i in range(2):
        z = 1.52 + i * .36
        quader(n, s0, s1, w1 - .28, w1, z, z + .03, "latte%d" % i, "w+")
        for u in (s0 + .15, s1 - .15):
            n.balken((u, w1, z - .14), (u, w1 - .22, z), .025, .025, "matt", UP, "e")
        for k in range(6):
            if i:
                tuete(n, (s0 + .13 + k * .20, w1 - .14, z + .03), ("rot", "rot", "orange", "gelb", "rot", "blau")[k], aus=(0, -1, 0))
            else:
                n.drehkoerper((s0 + .12 + k * .20, w1 - .14, z + .03), ((.035, 0), (.045, .11), (.04, .11), (.03, .02)), ("weiss", "tuerkis", "weiss", "creme", "weiss", "lachs")[k], 10, 0, "ae")
    # ---- Stirnseite links: Pizzaofen auf Edelstahltisch, Teiglinge, Brettstapel, Bleche; am Fenster Eistruhe
    o0, o1 = u0, u0 + .78
    quader(n, o0, o1, 4.70, 5.95, .86, .90, "edel", "u-", METALL)
    quader(n, o0 + .02, o1 - .04, 4.74, 5.91, .30, .33, "edel", "u-", METALL)
    for w in (4.74, 5.91):
        for u in (o0 + .05, o1 - .05):
            quader(n, u - .02, u + .02, w - .02, w + .02, ZF, .86, "edel", "z-z+", METALL)
    quader(n, o0 + .02, o1 - .05, 4.95, 5.85, .90, 1.42, "edel", "z-u-", METALL)
    for k in range(2):                                     # zwei Backkammern mit Glut hinter der Scheibe
        z = .95 + k * .23
        quader(n, o1 - .05, o1 - .035, 5.02, 5.60, z, z + .18, "schwarz", "u-")
        n.flaeche([(o1 - .034, 5.08, z + .04), (o1 - .034, 5.54, z + .04), (o1 - .034, 5.54, z + .13), (o1 - .034, 5.08, z + .13)], (1, 0, 0), "glut", None, LICHT)
        n.balken((o1 - .012, 5.06, z + .16), (o1 - .012, 5.56, z + .16), .016, .016, "matt", UP)
        for j in range(2):
            n.schlauch([[Vector((x, 5.73 + .025 * math.cos(math.tau * i / 9), z + .05 + j * .08 + .025 * math.sin(math.tau * i / 9))) for i in range(9)] for x in (o1 - .05, o1 - .02)], "schwarz", 0, "e")
    quader(n, o0 + .10, o1 - .15, 5.05, 5.75, 1.42, 1.62, "creme", "z-")      # Pizzakartons
    for k in range(4):
        quader(n, o0 + .099, o1 - .149, 5.049, 5.751, 1.455 + k * .04, 1.459 + k * .04, "braun", "z-z+")
    for k in range(4):                                     # Holzbretter für Pizza und Flammkuchen
        quader(n, o0 + .12, o1 - .12, 4.73, 4.92, .90 + k * .022, .918 + k * .022, "hell")
    for k in range(3):
        quader(n, o0 + .08 + k * .01, o1 - .10, 4.90, 5.80 - k * .02, .34 + k * .10, .42 + k * .10, "weiss" if k % 2 else "grau")
    KW.append((o0, o1, 4.68, 6.08, 0, 1.45))
    e0, e1 = u0 + .02, u0 + .94                            # Eistruhe
    quader(n, e0, e1, w0 + .02, w0 + .66, ZF + .04, .84, "weiss", "w-")
    quader(n, e0, e1, w0 + .02, w0 + .66, .84, .90, "grau", "w-")
    n.flaeche([(e0 + .05, w0 + .06, .901), (e1 - .05, w0 + .06, .901), (e1 - .05, w0 + .62, .901), (e0 + .05, w0 + .62, .901)], UP, "spiegel")
    for i, f in enumerate(("rot", "orange", "gelb", "tuerkis", "blau")):
        n.flaeche([(e0 + .08 + i * .155, w0 + .661, .34), (e0 + .20 + i * .155, w0 + .661, .34), (e0 + .20 + i * .155, w0 + .661, .62), (e0 + .08 + i * .155, w0 + .661, .62)], (0, 1, 0), f)
    KW.append((e0, e1, w0, w0 + .68, 0, .92))
    # rechts neben dem Fenster: Schürzen am Haken, Feuerlöscher, Mülleimer, Matte vor dem Tisch
    for i, f in enumerate(("schwarz", "logo_schwarz")):
        kleid(n, lage((-1.05 + i * .34, w0 + .07, 1.72), (0, 1, 0)), "kleid", f, None, .85)
    n.drehkoerper((-1.72, w0 + .15, .30), ((.07, 0), (.075, .02), (.075, .36), (.03, .43), (.02, .47)), "rot", 12)
    n.drehkoerper((-1.90, w0 + .30, ZF), ((.13, 0), (.16, .56), (.165, .58), (.10, .66), (.01, .68)), "matt", 14)
    quader(n, -4.0, -2.3, t + .10, t + .62, ZF, ZF + .012, "matt", "z-")
    KM.append((-2.08, -1.62, w0, w0 + .48, 0, .8))
    # Kollision Raum
    KW.extend([(u0 - .1, u1, w0 - .1, w1 + .1, -.2, ZF), (u0 - .1, u1, w0 - .1, w1 + .1, ZD - .02, ZD + .2), (u0 - .1, u0, w0, w1, 0, 2.5), (u0, u1, w1, w1 + .1, 0, 2.5),
               (u0, a, w0 - .1, w0, 0, 2.5), (b, U0, w0 - .1, w0, 0, 2.5), (a, b, w0 - .1, w0, z1, 2.5)])


def hinten(n):
    """Hinter dem Tresen: Logo-Plakat, Anrichte mit Kaffeemaschine und Snacks, zwei Kühlschränke"""
    w = W1
    bild(n, "plakat", (2.80, w - .012, 1.72), (1, 0, 0), 1.96, 1.155)
    u0, u1, h = 1.82, 3.74, .92
    quader(n, u0, u1, w - .56, w, ZF, h, "lack", "w+z-")
    for k in range(4):
        a = u0 + .03 + k * .475
        quader(n, a, a + .445, w - .575, w - .56, .16, h - .05, "weiss", "w+")
        quader(n, a + .17, a + .28, w - .595, w - .575, h - .14, h - .125, "grau", "w+", METALL)
    quader(n, u0 - .02, u1, w - .60, w, h, h + .04, "platte", "w+z-")
    KW.append((u0 - .02, 5.2, w - .62, w, 0, 1.0))
    h += .04
    # Kaffeemaschine
    quader(n, 3.10, 3.62, w - .46, w - .06, h, h + .40, "schwarz", "z-")
    quader(n, 3.14, 3.58, w - .50, w - .46, h + .27, h + .38, "matt", "w+")
    quader(n, 3.14, 3.58, w - .52, w - .46, h, h + .035, "grau", "w+z-", METALL)
    n.drehkoerper((3.36, w - .49, h + .17), ((.015, 0), (.03, .02), (.03, .10)), "grau", 8, METALL)
    n.flaeche([(3.18, w - .501, h + .30), (3.34, w - .501, h + .30), (3.34, w - .501, h + .36), (3.18, w - .501, h + .36)], (0, -1, 0), "kuehl", None, LICHT)
    for k in range(5):
        n.drehkoerper((3.16 + k * .10, w - .24, h + .40), ((.026, 0), (.036, .07), (.032, .07)), "weiss", 8)
    # Dosenpyramide, Snackkarton, Sirupflaschen, Pflanze
    for r in range(4):
        for k in range(5 - r):
            c = Vector((2.02 + r * .036 + k * .072, w - .25, h + r * .125))
            n.drehkoerper(c, ((.031, 0), (.034, .008), (.034, .11), (.028, .122)), ("rot", "rot", "gruen", "rot", "orange")[(r + k) % 5], 9)
    for k in range(3):
        for j in range(2):
            quader(n, 2.46 + k * .11, 2.55 + k * .11, w - .34, w - .20, h + j * .10, h + .095 + j * .10, ("orange", "gelb", "braun")[(k + j) % 3], "z-")
    for k in range(5):
        flasche(n, (2.86 + (k % 3) * .075, w - .22 - (k // 3) * .09, h), ("rot", "orange", "flasche_h")[k % 3], .29, .032)
    # Kühlschränke
    for i, a in enumerate((3.80, 4.50)):
        kuehlschrank(n, i, a, w)
    quader(n, 3.77, RAUM_U, w - .30, w, 2.0, ZD, "matt", "w+z-z+")
    bild(n, "wlan", (1.80, w - .006, 1.94), (1, 0, 0), .19, .14)
    quader(n, 1.69, 1.91, w - .005, w, 1.86, 2.02, "schwarz", "w+")
    # Besen und Telefon am Durchgang
    n.rohr([(RAUM_U - .03, 4.44, 1.50), (RAUM_U - .05, 4.44, 1.30)], .022, "weiss", 0)


def licht(n):
    """Drei Glühbirnen am Kabel über dem Tresen, zwei Strahler-Schienen"""
    w = 3.38
    n.rohr([(2.35, w, ZD - .02), (3.05, w, ZD - .035), (3.75, w, ZD - .02), (4.48, w, ZD - .035), (5.15, w, ZD - .02)], .004, "matt", 0, 4)
    for u in BIRNEN:
        quader(n, u - .13, u + .13, w - .05, w + .05, ZD - .045, ZD - .015, "latte2")
        n.rohr([(u, w, ZD - .04), (u, w, 2.10)], .004, "matt", 0, 4)
        n.drehkoerper((u, w, 2.02), ((.022, 0), (.024, .07), (.012, .09)), "lack", 10)
        n.drehkoerper((u, w, 1.905), ((.008, 0), (.034, .016), (.046, .050), (.034, .090), (.020, .115)), "warm", 10, LICHT)
    for u, w, d in ((3.85, 4.55, (1, 0, 0)), (1.35, 2.35, (0, 1, 0)), (6.2, 2.2, (0, 1, 0))):
        m, d = Vector((u, w, ZD - .03)), Vector(d)
        n.balken(m - d * .36, m + d * .36, .035, .035, "schwarz")
        for k in (-.27, 0, .27):
            p = m + d * k - UP * .04
            z = (Vector((Z.uniform(-.5, .5), Z.uniform(-.5, .5), -1)) + (Vector((0, .6, 0)) if w > 4 else Vector((-.8 if u < 3 else .8, 0, 0)))).normalized()
            n.balken(p + UP * .03, p - UP * .04, .015, .015, "schwarz", (1, 0, 0))
            q = z.orthogonal().normalized()
            t = z.cross(q)
            r = lambda c, s: [c + (q * math.cos(math.tau * i / 10) + t * math.sin(math.tau * i / 10)) * s for i in range(10)]
            c = p - UP * .05
            n.schlauch([r(c - z * .05, .022), r(c, .036), r(c + z * .07, .045)], "matt", 0, "a")
            n.quad_uv(r(c + z * .062, .040), [((H.PAL.index("warm") + .5) * H.PX / TW, 8 / TH)] * 10, z, LICHT)


BIRNEN = (2.75, 3.75, 4.75)


def netz(name, n, mats):
    me = bpy.data.meshes.new(name)
    me.from_pydata(n.v, [], n.f)
    for m in mats:
        me.materials.append(m)
    me.polygons.foreach_set("material_index", n.mat)
    me.polygons.foreach_set("use_smooth", n.glatt)
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", np.array(n.uv, np.float32).ravel())
    assert not me.validate(verbose=False), name + ": Netz war fehlerhaft"
    me.update()
    return me


def build():
    n = Netz()
    for teil in (raum, lager, links, vorne, rechts, mitte, tresen, auf_dem_tresen, hinten, gastro, licht):
        vorher = sum(len(f) - 2 for f in n.f)
        teil(n)
        print("INNEN %-16s %6d Dreiecke" % (teil.__name__, sum(len(f) - 2 for f in n.f) - vorher))
    atl, bod = atlas(), bodenbild()
    mats = [material(m, atl, bod) for m in MATS]
    out = [netz("shop_innen", n, mats)]
    grau = bpy.data.materials.new("Innen_Kollision")
    for name, kisten in (("shop_innen_wand", KW), ("shop_innen_moebel", KM)):
        k = Netz()
        for b in kisten:
            quader(k, *b, "grau")
        out.append(netz(name, k, [grau]))
    return out


# ---------------------------------------------------------------- Bretter und Helme (Modelle des Spiels, nur die Lage)

def bretter():
    """[(Design, Matrix)]: Reihe an der linken Wand, hochkant leicht angelehnt, Unterseite schräg zum Raum; Brett: Länge = y, oben = z"""
    out = []
    for i in range(13):
        w = 1.74 + i * .135
        lehn = Vector((-.13, 0, 1)).normalized()
        norm = Vector((.55, -.83, 0))
        norm = (norm - lehn * norm.dot(lehn)).normalized()
        quer = lehn.cross(norm)
        m = Vector((.47, w, ZF + .035)) + lehn * .745
        s = 1 if i % 3 else -1                             # mal die Ober-, mal die Unterseite vorn
        out.append(((1, 4, 2, 3, 0, 1, 2, 4, 3, 1, 0, 2, 4)[i], Matrix(((quer.x * s, lehn.x, norm.x * s, m.x), (quer.y * s, lehn.y, norm.y * s, m.y), (quer.z * s, lehn.z, norm.z * s, m.z), (0, 0, 0, 1)))))
    return out


def helme():
    """[(Design, Matrix)]: auf den Haken an der linken Wand, aufrecht, Gesicht zum Raum"""
    out = []
    for r, z in enumerate((1.62, 1.90, 2.18)):
        for k, w in enumerate((2.02, 2.42, 2.82, 3.22)):
            out.append(((7, 0, 2, 5, 4, 7, 1, 3, 6, 2, 7, 5)[r * 4 + k], Matrix.Translation((U0 + .20, w, z - .06)) @ Matrix.Rotation(math.radians(90 + ((k * 7 + r * 5) % 5 - 2) * 6), 4, "Z")))
    return out


# ---------------------------------------------------------------- Master

def _master():
    assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
    assert not any(len(w.modal_operators) for w in bpy.context.window_manager.windows)


def fassade_teilen():
    """Dunkle Türnische und die Scheiben der beiden Shop-Fenster bekommen eigene Materialien: im Strand-Modus blendet das Spiel sie aus"""
    _master()
    ob = bpy.data.objects["Erdgeschoss"]
    me = ob.data
    M = WELT.inverted() @ ob.matrix_world
    zahl = {}
    for alt, neu in (("ShopN_Schwarz", "ShopN_Nische"), ("ShopN_Glas", "ShopN_Scheibe")):
        m = bpy.data.materials.get(neu)
        if m is None:
            m = bpy.data.materials[alt].copy()
            m.name = neu
        if neu not in me.materials:
            me.materials.append(m)
        i, j = me.materials.find(alt), me.materials.find(neu)
        for p in me.polygons:
            if p.material_index != i:
                continue
            c = [M @ me.vertices[v].co for v in p.vertices]
            innen = all(3.30 < q.x < 4.26 and q.y > -.02 for q in c) if neu == "ShopN_Nische" else True
            if innen:
                p.material_index = j
                zahl[neu] = zahl.get(neu, 0) + 1
    me.update()
    # Scheibe des Verkaufsfensters im linken Anbau
    me = bpy.data.objects["Reihe_links"].data
    i = me.materials.find("ShopN_Glas")
    if i >= 0:
        me.materials[i] = bpy.data.materials["ShopN_Scheibe"]
        zahl["Verkaufsfenster"] = 1
    return zahl


def in_master(datei):
    _master()
    alt = {n: bpy.data.meshes.get(n) for n in ("shop_innen", "shop_innen_wand", "shop_innen_moebel")}
    for n, me in alt.items():
        if me:
            me.name = n + "_alt"
    weg = [d for art in (bpy.data.materials, bpy.data.images) for d in art if d.name.startswith("Innen_")]
    for d in weg:                                          # sonst heißen die neuen "Innen_Atlas.001"
        d.name += "_alt"
    with bpy.data.libraries.load(datei, link=False) as (von, nach):
        nach.meshes = list(alt)
    col = bpy.data.collections.get("Neu_shop_innen")
    erst = col is None
    if erst:
        col = bpy.data.collections.new("Neu_shop_innen")
        bpy.data.collections["Strand_Objekte"].children.link(col)
    for me in nach.meshes:
        n = me.name
        ob = bpy.data.objects.get(n)
        if ob:
            ob.data = me
        else:
            ob = bpy.data.objects.new(n, me)
            col.objects.link(ob)
            ob.matrix_world = WELT
            ob["boden"] = False
            if n != "shop_innen":
                ob.display_type = "WIRE"
                ob.hide_render = True
        if alt[n] and alt[n].users == 0:
            bpy.data.meshes.remove(alt[n])
    for d in weg:                                          # erst die Materialien, dann ihre Bilder
        if d.users == 0:
            (bpy.data.materials if isinstance(d, bpy.types.Material) else bpy.data.images).remove(d)
    if erst:
        src = {"__name__": "nur_funktionen"}
        exec(compile(open(os.path.join(HIER, "master.py"), encoding="utf-8").read(), "master.py", "exec"), src)
        for art, liste in (("brett", bretter()), ("helm", helme())):
            for d, M in liste:
                n = "%s_%d_shop" % (art, d)
                me = bpy.data.meshes.get(n)
                if me is None:
                    me = bpy.data.objects["Vorlage_%s_%d" % (art, d) + ("_haengend" if art == "helm" else "")].data.copy()
                    me.name = n
                    if art == "brett":                     # im Regal ohne Bindungen: nur Ober-, Unterseite und Kante
                        import bmesh
                        bm = bmesh.new()
                        bm.from_mesh(me)
                        weg = [f for f in bm.faces if not me.materials[f.material_index].name.startswith("Wear_brett")]
                        bmesh.ops.delete(bm, geom=weg, context="FACES")
                        bm.to_mesh(me)
                        bm.free()
                    me["modell"], me["hash"] = n, src["mesh_hash"](me)
                ob = bpy.data.objects.new(n, me)
                ob["boden"] = False
                col.objects.link(ob)
                ob.matrix_world = WELT @ M
    bpy.context.view_layer.update()
    return [o.name for o in col.objects]


def stempeln():
    """Nach dem Export (export_strand.ps1): Stand merken wie bei den anderen Arten, damit der nächste Export die Netze nicht neu schreibt"""
    _master()
    src = {"__name__": "nur_funktionen"}
    exec(compile(open(os.path.join(HIER, "master.py"), encoding="utf-8").read(), "master.py", "exec"), src)
    for n in ("shop_innen", "shop_innen_wand", "shop_innen_moebel"):
        me = bpy.data.objects[n].data
        me["modell"], me["hash"] = n, src["mesh_hash"](me)
        v = bpy.data.objects.get("Vorlage_" + n)
        if v is None:
            v = bpy.data.objects.new("Vorlage_" + n, me.copy())
            bpy.data.collections["_Vorlagen"].objects.link(v)
        else:
            alt, v.data = v.data, me.copy()
            bpy.data.meshes.remove(alt)
        v.data.name = "Vorlage_" + n
        v["modell"], v["art"] = n, "shop_innen"
    for art in (bpy.data.materials, bpy.data.images):      # Reste des vorigen Stands
        for d in [d for d in art if d.name.startswith("Innen_") and d.name.endswith("_alt") and d.users == 0]:
            art.remove(d)


# ---------------------------------------------------------------- Vorschau

def vorschau(pre, nur=""):
    sc = bpy.context.scene
    ob = bpy.data.objects["shop_innen"]
    for d, M in bretter():
        bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8)
        o = bpy.context.object
        o.matrix_world = M @ Matrix.Diagonal((.22, .745, .02, 1))
    for d, M in helme():
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8)
        o = bpy.context.object
        o.matrix_world = M @ Matrix.Translation((0, 0, .08)) @ Matrix.Diagonal((.11, .14, .11, 1))
    for u in BIRNEN:
        l = bpy.data.objects.new("Birne", bpy.data.lights.new("Birne", "POINT"))
        l.data.energy, l.data.color, l.data.shadow_soft_size = 14, (1, .72, .42), .05
        l.location = (u, 3.38, 1.80)
        sc.collection.objects.link(l)
    for u, w in ((1.4, 1.6), (6.0, 1.6), (3.7, 4.6), (3.8, 1.6), (-1.6, 4.9), (-4.6, 4.9), (1.4, 6.65)):
        l = bpy.data.objects.new("Decke", bpy.data.lights.new("Decke", "AREA"))
        l.data.energy, l.data.size, l.data.color = 26, 1.4, (1, .93, .84)
        l.location = (u, w, 2.28)
        sc.collection.objects.link(l)
    sc.world = sc.world or bpy.data.worlds.new("Welt")
    sc.world.use_nodes = True
    next(k for k in sc.world.node_tree.nodes if k.type == "BACKGROUND").inputs[0].default_value = (.75, .85, 1, 1)
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 20
    sc.cycles.use_denoising = True
    sc.render.resolution_x, sc.render.resolution_y = 960, 640
    sc.view_settings.view_transform = "Standard"
    ka = bpy.data.objects.new("Kamera", bpy.data.cameras.new("Kamera"))
    sc.collection.objects.link(ka)
    sc.camera = ka
    ka.data.clip_start = .02
    for name, von, nach, br in (("tuer", (3.75, .30, 1.65), (3.2, 4.0, 1.35), 17), ("links", (5.0, 2.4, 1.6), (.4, 1.9, 1.35), 20), ("rechts", (1.2, 2.35, 1.6), (6.6, 2.6, 1.3), 20),
                                ("gastro", (-.35, 4.9, 1.65), (-5.0, 5.0, 1.15), 17), ("fenster", (-3.0, 2.2, 1.7), (-3.4, 6.0, 1.35), 24), ("lager", (1.9, 4.4, 1.6), (.9, 6.4, 1.15), 22),
                                ("tuer_links", (3.0, 4.6, 1.6), (-1.5, 5.3, 1.3), 20), ("personal", (3.2, 5.0, 1.65), (5.0, .6, 1.2), 19)):
        if nur and name not in nur.split(","):
            continue
        ka.location = von
        ka.rotation_euler = (Vector(nach) - Vector(von)).to_track_quat("-Z", "Y").to_euler()
        ka.data.lens = br
        sc.render.filepath = pre + name + ".png"
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    arg = sys.argv[sys.argv.index("--") + 1:]
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    for me in build():
        o = bpy.data.objects.new(me.name, me)
        bpy.context.scene.collection.objects.link(o)
        if me.name != "shop_innen":
            o.hide_render = True
    print("INNEN gesamt", len(bpy.data.meshes["shop_innen"].loop_triangles) or sum(len(p.vertices) - 2 for p in bpy.data.meshes["shop_innen"].polygons), "Dreiecke, Bildhöhe", _y, "von", TH)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(arg[0]))
    if len(arg) > 1:
        vorschau(*arg[1:3])
