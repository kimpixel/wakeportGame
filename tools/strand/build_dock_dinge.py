# Dinge an den Startdocks: Eimer (halb voll Wasser, darin spült man sich den Sand von den Füßen) und lose Handle mit
# aufgewickelter Leine. Vorlagen: Foto des Eimers am See, Foto einer Handle vom Nutzer (ohne fremde Marken: kein Stern, kein Hersteller).
# Alle Bilder sind hier gerechnet.
#
# 1) Bauen:   blender -b --factory-startup --python tools/strand/build_dock_dinge.py -- ZIEL.blend ORDNER_RELIEF [VORSCHAU.png]
#             (Farbbilder werden eingepackt; Relief und Rauheit gehen als dock_dinge_NAME_relief.jpg/_rau.jpg in den Ordner)
# 2) Master:  Skript laden (__name__ nicht "__main__"), in_master(ZIEL): Collection Strand_Objekte/Neu_dock_dinge
#
# Maße: Eimer geschätzt (üblicher 12-l-Baueimer, Verhältnisse vom Foto), Handle: Breite wie im Spiel (Rider.BRIDLE_HALF),
# alles andere im Verhältnis dazu vom Foto. Die Leine ist gekürzt (nur der sichtbare Wickel).
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector as V

# Eimer: Höhe, Radius unten/oben, Wasserstand
EH, RU, RO, WASSER = .262, .1230, .1505, .130
PX = 2048 / (2 * math.pi * RO)                      # Pixel je m am Eimer (ca. 21 je cm)
A_B, A_H = 2048, 1664                               # Atlas "eimer_handle"
AUSSEN, INNEN = (0, 0, 2048, 536), (0, 544, 2048, 520)              # x, y (von oben), Breite, Höhe
W_DISC, B_DISC = (0, 1072, 584, 584), (592, 1072, 500, 500)
GRIFF, SCHWIMMER, GUMMI, GELB = (1104, 1072, 760, 216), (1104, 1296, 460, 160), (1104, 1464, 192, 192), (1312, 1464, 128, 96)
L_B, L_H, L_LANG = 1024, 144, .20                   # Leine: Bild kachelt alle 20 cm
SEIL = .0045                                        # Radius der Leine

# Standorte im Master (Blender x, y, Höhe, Drehung). T1: Dock-Koordinaten s, e aus build_t1.py
T1 = (31.03, 19.68, math.radians(-4.06))


def dock1(s, e):
    c, i = math.cos(T1[2]), math.sin(T1[2])
    return T1[0] + s * c - e * i, T1[1] + s * i + e * c


ORTE = (("Eimer_T2", "eimer", (4.34, 8.88), .37, 3.7), ("Handle_T2", "handle", (4.22, 10.25), .37, .28),
        ("Eimer_T1", "eimer", dock1(1.62, -1.98), .318, 3.5), ("Handle_T1", "handle", dock1(2.52, 1.80), .33, 1.52))


# ---------------------------------------------------------------- Bilder

def weich(a, rx, ry=None):
    ry = rx if ry is None else ry
    fy, fx = np.fft.fftfreq(a.shape[0])[:, None], np.fft.fftfreq(a.shape[1])[None]
    return np.fft.ifft2(np.fft.fft2(a) * np.exp(-2 * np.pi ** 2 * ((fx * rx) ** 2 + (fy * ry) ** 2))).real


def rausch(rng, h, w, rx, ry=None):
    a = weich(rng.standard_normal((h, w)), rx, ry)
    return a / a.std()


def innerhalb(poly, x, y):
    drin = np.zeros(x.shape, bool)
    for (x0, y0), (x1, y1) in zip(poly, poly[1:] + poly[:1]):
        if y0 != y1:
            drin ^= ((y0 > y) != (y1 > y)) & (x < (x1 - x0) * (y - y0) / (y1 - y0) + x0)
    return drin


# Klobige Schablonen-Buchstaben, Feld 1 x 1, y nach unten; weitere Polygone sind Löcher
ABC = {
    "W": [[(0, 0), (.27, 0), (.33, .52), (.40, .12), (.60, .12), (.67, .52), (.73, 0), (1, 0), (.86, 1), (.60, 1), (.50, .55), (.40, 1), (.14, 1)]],
    "A": [[(.30, 0), (.70, 0), (1, 1), (.70, 1), (.65, .82), (.35, .82), (.30, 1), (0, 1)], [(.50, .30), (.59, .60), (.41, .60)]],
    "K": [[(0, 0), (.34, 0), (.34, .34), (.62, 0), (1, 0), (.64, .45), (1, 1), (.62, 1), (.34, .60), (.34, 1), (0, 1)]],
    "E": [[(0, 0), (.95, 0), (.95, .26), (.36, .26), (.36, .38), (.88, .38), (.88, .62), (.36, .62), (.36, .74), (.95, .74), (.95, 1), (0, 1)]],
    "P": [[(0, 0), (.72, 0), (.93, .12), (1, .33), (.93, .55), (.72, .68), (.36, .68), (.36, 1), (0, 1)], [(.36, .25), (.60, .25), (.66, .34), (.60, .43), (.36, .43)]],
    "R": [[(0, 0), (.72, 0), (.93, .10), (1, .31), (.92, .52), (.76, .60), (1, 1), (.62, 1), (.42, .66), (.36, .66), (.36, 1), (0, 1)],
          [(.36, .24), (.60, .24), (.66, .32), (.60, .41), (.36, .41)]],
    "T": [[(0, 0), (1, 0), (1, .27), (.68, .27), (.68, 1), (.32, 1), (.32, .27), (0, .27)]],
}


def schrift(b, h):
    """Deckung weiß und grün von WAKE / PORT, b x h Pixel"""
    f = 4
    y, x = np.mgrid[0:h * f, 0:b * f] + .5
    x, y = x / (b * f), y / (h * f)
    weiss, gruen = np.zeros(x.shape, bool), np.zeros(x.shape, bool)
    for z, wort in enumerate(("WAKE", "PORT")):
        for i, c in enumerate(wort):
            u, v = (x * 4.12 - i * 1.04), (y * 2.06 - z * 1.06)
            if c == "O":
                gruen |= np.hypot(u - .5, v - .5) < .51
                continue
            m = np.zeros(x.shape, bool)
            for p in ABC[c]:
                m ^= innerhalb(p, u, v)
            weiss |= m
    k = lambda m: m.reshape(h, f, b, f).mean((1, 3))
    return k(weiss), k(gruen)


def atlas():
    rng = np.random.default_rng(12)
    farbe, hoch, rau = np.full((A_H, A_B, 3), .06), np.zeros((A_H, A_B)), np.full((A_H, A_B), .5)

    def setze(r, f, h, g):
        x, y, b, t = r
        s = np.s_[y:y + t, x:x + b]
        farbe[s], hoch[s], rau[s] = f, h, g

    def kratzer(h, w, zahl, lang, quer=.25):
        """dünne Kratzer 0..1"""
        a = np.zeros((h, w))
        for _ in range(zahl):
            x, y, l, r = rng.uniform(0, w), rng.uniform(0, h), rng.exponential(lang) + 8, rng.normal(0, quer)
            t = np.arange(0, l, .5)
            xi, yi = (x + t * math.cos(r)).astype(int) % w, (y + t * math.sin(r)).astype(int)
            ok = (yi >= 0) & (yi < h)
            a[yi[ok], xi[ok]] = np.maximum(a[yi[ok], xi[ok]], rng.uniform(.25, 1) * np.sin(np.pi * t[ok] / l))
        return np.clip(weich(a, .55) * 1.7, 0, 1)

    # Eimer außen: schwarzer Kunststoff, feine Narbung, unten Sandstaub, Kratzer; Aufdruck
    h, w = AUSSEN[3], AUSSEN[2]
    v = np.linspace(1, 0, h)[:, None]                          # 0 = Fuß
    korn, wolke = rausch(rng, h, w, 1.1), rausch(rng, h, w, 60, 30)
    k = kratzer(h, w, 170, 45)
    staub = np.clip((.17 + .035 * rausch(rng, h, w, 26, 9) - v) * 6, 0, 1) * (.55 + .2 * rausch(rng, h, w, 3)).clip(0, 1)
    lauf = np.clip(rausch(rng, h, w, 4, 160) - 1.5, 0, 1) * np.clip(v * 1.6 - .1, 0, 1)
    f = np.array((.060, .061, .064)) * (1 + .05 * korn + .07 * wolke)[..., None]
    hh, r = korn * .16 - k * .9, .43 + .03 * korn + .035 * wolke + .14 * k
    b, t = 290, 256                                            # 13,5 x 12 cm
    ox, oy = int(w * .5 - b * .5 - .058 * w), int(h * .56 - t / 2)
    ws, gr = schrift(b, t)
    s = np.s_[oy:oy + t, ox:ox + b]
    ab = np.clip(1.25 - np.clip(rausch(rng, t, b, 2.2) * .55 + rausch(rng, t, b, 16) * .5 - 1.35, 0, 1) * 1.6 - k[s] * .75, 0, 1)
    ws, gr = ws * ab, gr * ab
    f[s] = f[s] * (1 - ws - gr)[..., None] + ws[..., None] * np.array((.86, .86, .84)) + gr[..., None] * np.array((.10, .47, .17))
    hh[s] += (ws + gr) * .8
    r[s] += (ws + gr) * .10
    f += k[..., None] * .075 + lauf[..., None] * .035
    f = f * (1 - staub[..., None] * .75) + staub[..., None] * .75 * np.array((.56, .47, .35))
    setze(AUSSEN, f, hh + staub * .5, r + staub * .35)
    # innen: über dem Wasser angetrockneter Rand mit Sandkörnern, darüber Spritzer
    h, w = INNEN[3], INNEN[2]
    v = np.linspace(1, 0, h)[:, None]                          # 0 = Wasserlinie (Streifen reicht vom Wasser bis zum Rand)
    korn, wolke = rausch(rng, h, w, 1.1), rausch(rng, h, w, 50, 22)
    linie = .13 + .012 * rausch(rng, h, w, 120, 1e3) + .01 * rausch(rng, h, w, 9)
    nass = np.clip((linie - v) * 30, 0, 1)
    rand = np.exp(-((v - linie) / .020) ** 2) * (.5 + .22 * rausch(rng, h, w, 5)).clip(0, 1)
    sand = np.clip((rausch(rng, h, w, 1.2) - 1.75 - v * 1.5) * 3, 0, 1)
    tropf = np.clip((rausch(rng, h, w, 3.2, 4.5) - 2.35) * 3, 0, 1)
    f = np.array((.064, .064, .066)) * (1 + .05 * korn + .08 * wolke - .35 * nass)[..., None]
    f = f * (1 - .6 * rand[..., None]) + .6 * rand[..., None] * np.array((.52, .45, .35))
    f = f * (1 - sand[..., None]) + sand[..., None] * np.array((.66, .55, .39)) * (1 + .1 * korn[..., None])
    setze(INNEN, f, korn * .14 + sand * 1.4 + tropf * 2.2 + rand * .4, .47 + .03 * korn - .33 * nass - .36 * tropf + .3 * rand + .3 * sand)
    # Wasser: trüb vom Sand, zum Rand dunkler, ein paar Halme und Körner schwimmen
    n = W_DISC[2]
    y, x = (np.mgrid[0:n, 0:n] - n / 2 + .5) / (n / 2)
    q = np.hypot(x, y)
    trueb = .5 + .16 * rausch(rng, n, n, 60) + .07 * rausch(rng, n, n, 18)
    f = (np.array((.155, .135, .100)) + trueb[..., None] * np.array((.17, .14, .092))) * (1 - .30 * np.clip(q - .55, 0, 1) / .45)[..., None]
    hh, r = rausch(rng, n, n, 46) * .5, np.full((n, n), .05)
    koerner = np.clip((rausch(rng, n, n, 1.1) - 2.5 - rausch(rng, n, n, 40) * .5 + np.clip(q - .8, 0, 1) * 5) * 2.5, 0, 1)
    schaum = np.exp(-((q - .985) / .016) ** 2) * (.5 + .25 * rausch(rng, n, n, 6)).clip(0, 1)
    halm = np.zeros((n, n))
    for _ in range(9):
        a, d, ri, l, kr = rng.uniform(0, 6.28), rng.uniform(.25, .88), rng.uniform(0, 6.28), rng.uniform(16, 46), rng.normal(0, .02)
        for t in np.arange(0, l, .4):
            px, py = n / 2 * (1 + d * math.cos(a)) + t * math.cos(ri + kr * t), n / 2 * (1 + d * math.sin(a)) + t * math.sin(ri + kr * t)
            if 1 < px < n - 2 and 1 < py < n - 2 and math.hypot(px - n / 2, py - n / 2) < n / 2 - 3:
                halm[int(py), int(px)] = 1
    halm = np.clip(weich(halm, .8) * 2.4, 0, 1)
    for m, c in ((koerner, (.62, .52, .37)), (schaum * .6, (.60, .54, .43)), (halm, (.50, .44, .23))):
        f = f * (1 - m[..., None]) + m[..., None] * np.array(c)
    setze(W_DISC, f, hh + koerner * .8 + halm * 1.4, np.clip(r + koerner * .5 + schaum * .3 + halm * .5, 0, 1))
    # Eimerboden von unten
    n = B_DISC[2]
    y, x = np.mgrid[0:n, 0:n] - n / 2 + .5
    q = np.hypot(x, y) / (n / 2)
    korn, dreck = rausch(rng, n, n, 1.1), np.clip(rausch(rng, n, n, 24) * .25 + .45, 0, 1)
    ringe = sum(np.exp(-((q - a) / .012) ** 2) for a in (.35, .65))
    setze(B_DISC, (np.array((.062, .062, .065)) * (1 + .05 * korn)[..., None]) * (1 - dreck * .5)[..., None] + (dreck * .5)[..., None] * np.array((.50, .43, .33)),
          korn * .2 + ringe * 3, .5 + .3 * dreck)
    # Griff: schwarzer Schaumstoff mit feinem Gewebe-Muster, an den Handstellen blanker
    h, w = GRIFF[3], GRIFF[2]
    y, x = np.mgrid[0:h, 0:w]
    waffel = np.cos(2 * np.pi * (x / 5 + y / 5.4)) * np.cos(2 * np.pi * (x / 5 - y / 5.4))
    korn = rausch(rng, h, w, .9)
    hand = sum(np.exp(-((x / w - a) / .13) ** 2) for a in (.28, .72))
    f = np.array((.070, .070, .074)) * (1 + .10 * waffel + .10 * korn + .06 * rausch(rng, h, w, 25) + .12 * hand)[..., None]
    setze(GRIFF, f, waffel * .45 + korn * .22, .86 + .03 * korn - .10 * hand)
    # Schwimmer: cremefarbener Schaumstoff, leicht angeschmutzt, kleine Poren und Druckstellen
    h, w = SCHWIMMER[3], SCHWIMMER[2]
    korn, dreck = rausch(rng, h, w, 1.0), np.clip(rausch(rng, h, w, 22, 14) * .22 + .12, 0, 1)
    pore, delle = np.clip((rausch(rng, h, w, 1.3) - 2.1) * 1.5, 0, 1), np.clip(rausch(rng, h, w, 9, 6) - 1.9, 0, 1)
    f = np.array((.835, .835, .770)) * (1 + .012 * korn - .16 * pore - .05 * delle)[..., None]
    f = f * (1 - dreck[..., None] * .45) + dreck[..., None] * .45 * np.array((.60, .54, .43))
    setze(SCHWIMMER, f, korn * .16 - pore * 1.3 - delle * 1.8, .72 + .03 * korn + .1 * dreck)
    # Gummi (Endkappen, Ösen): glatt, wenige Kratzer
    n = GUMMI[2]
    korn, k = rausch(rng, n, n, 1.0), kratzer(n, n, 26, 18, 2)
    setze(GUMMI, np.array((.055, .055, .058)) * (1 + .04 * korn + .06 * rausch(rng, n, n, 20))[..., None] + k[..., None] * .06, korn * .08 - k * .7, .30 + .02 * korn + .2 * k)
    # gelbe Hülse mit leerem schwarzem Rahmen
    h, w = GELB[3], GELB[2]
    y, x = np.mgrid[0:h, 0:w]
    a, b = np.abs(x / w - .5), np.abs(y / h - .5)
    rahmen = ((np.maximum(a / .42, b / .26) < 1) & (np.maximum(a / .395, b / .22) > 1)).astype(float)
    korn = rausch(rng, h, w, 1.0)
    setze(GELB, np.array((.93, .83, .16)) * (1 + .015 * korn)[..., None] * (1 - .85 * rahmen)[..., None], korn * .1, .38 + .02 * korn)
    return np.clip(farbe, 0, 1), hoch, np.clip(rau, .04, 1)


def leine():
    """Rundgeflecht grau mit schwarzen Kennfäden, kachelt in der Länge und rundum"""
    rng = np.random.default_rng(4)
    y, x = np.mgrid[0:L_H, 0:L_B] + .5
    nx, ny = 42, 8
    a, b = nx * x / L_B + ny * y / L_H, nx * x / L_B - ny * y / L_H
    ia, ib = np.floor(a).astype(int), np.floor(b).astype(int)
    oben = (ia + ib) % 2 == 0
    quer, lang = np.where(oben, a - ia, b - ib), np.where(oben, b - ib, a - ia)
    wulst = np.sqrt(np.clip(1 - (2 * quer - 1) ** 2 * .96, 0, 1)) * (.62 + .38 * np.sin(np.pi * lang))
    faser = np.sin(quer * 2 * np.pi * 5 + rausch(rng, L_H, L_B, 9) * .7)
    schwarz = np.where(oben, (ia % 14 < 3) & (ib % 7 < 5), (ib % 21 < 3) & (ia % 7 < 5))
    korn, dreck = rausch(rng, L_H, L_B, .8), np.clip(.5 + .25 * rausch(rng, L_H, L_B, 45, 20), 0, 1)
    f = np.where(schwarz[..., None], np.array((.085, .085, .09)), np.array((.735, .735, .715)) * (1 - dreck[..., None] * np.array((.08, .10, .14))))
    f = f * (.52 + .48 * wulst + .035 * faser + .03 * korn)[..., None]
    return np.clip(f, 0, 1), wulst * 5.0 + faser * .35, np.clip(.62 + .05 * faser + .06 * (1 - wulst), 0, 1)


def normalen(h, grenze):
    gx, gy = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / 2, (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / 2
    l = np.hypot(gx, gy)
    k = grenze * np.tanh(l / grenze) / np.maximum(l, 1e-6)
    z = np.stack([-gx * k, gy * k, np.ones_like(gx)], -1)
    return z / np.linalg.norm(z, axis=-1, keepdims=True) * .5 + .5


def bild(p, name, ordner, farbe):
    h, w = p.shape[:2]
    voll = np.ones((h, w, 4), np.float32)
    voll[..., :3] = p if p.ndim == 3 else p[..., None]
    pfad = os.path.join(ordner, name + ".jpg")
    im = bpy.data.images.new(name, w, h)
    if not farbe:
        im.colorspace_settings.name = "Non-Color"
    im.pixels.foreach_set(voll[::-1].ravel())
    im.filepath_raw, im.file_format = pfad, "JPEG"
    im.save(quality=93)
    bpy.data.images.remove(im)
    im = bpy.data.images.load(pfad)
    im.name = name
    if not farbe:
        im.colorspace_settings.name = "Non-Color"
        if not os.path.exists(pfad + ".import"):
            with open(pfad + ".import", "w", newline="\n") as f:
                f.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=false\n'
                        f'compress/normal_map={1 if name.endswith("relief") else 2}\nmipmaps/generate=true\ndetect_3d/compress_to=0\n')
    im.pack()
    im.filepath_raw = "//" + name + ".jpg"
    return im


def material(name, karten, rauheit):
    """Farbbild fürs glb; Relief und Rauheit nur als Ansicht in Blender (Knoten "Ansicht_…", Merker "farbbild" wie beim Ankerblock)"""
    ma = bpy.data.materials.new(name)
    ma.use_nodes = True
    nt = ma.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Roughness"].default_value = rauheit
    ma.use_backface_culling = True
    k = {}
    for art, im in zip(("farbe", "relief", "rau"), karten):
        k[art] = nt.nodes.new("ShaderNodeTexImage")
        k[art].image = im
        if art != "farbe":
            k[art].name = "Ansicht_" + art
    ma["farbbild"] = k["farbe"].name
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nm.name = "Ansicht_normal"
    nt.links.new(k["farbe"].outputs["Color"], b.inputs["Base Color"])
    nt.links.new(k["relief"].outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    nt.links.new(k["rau"].outputs["Color"], b.inputs["Roughness"])
    return ma


# ---------------------------------------------------------------- Netze

class Netz:
    def __init__(self):
        self.p, self.f, self.u, self.m = [], [], [], []

    def gitter(self, p, uv, mat, um=False):
        """p[i][j] Punkte, uv[i][j]; um = Umlaufsinn umkehren"""
        n, k, o = len(p), len(p[0]), len(self.p)
        self.p += [tuple(q) for r in p for q in r]
        for i in range(n - 1):
            for j in range(k - 1):
                e = [(i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)]
                if um:
                    e.reverse()
                self.f.append([o + a * k + b for a, b in e])
                self.u += [uv[a][b] for a, b in e]
                self.m.append(mat)

    def rohr(self, pfad, r, n, uv, mat, deckel=True):
        """Rohr um einen Pfad; r Zahl oder Liste; uv(i, t) mit Länge l_i (m) und t 0..1 rundum (0 = unten)"""
        pf = [V(q) for q in pfad]
        rr = r if hasattr(r, "__len__") else [r] * len(pf)
        l, ringe, us, s = None, [], [], 0.
        for i, q in enumerate(pf):
            t = (pf[min(i + 1, len(pf) - 1)] - pf[max(i - 1, 0)]).normalized()
            if l is None:
                l = t.cross(V((0, 0, 1)) if abs(t.z) < .9 else V((1, 0, 0))).normalized()
            l = (l - t * l.dot(t)).normalized()                # ohne Verdrehung mitführen
            h = l.cross(t)
            if i:
                s += (q - pf[i - 1]).length
            ringe.append([q + (l * math.sin(2 * math.pi * j / n) - h * math.cos(2 * math.pi * j / n)) * rr[i] for j in range(n + 1)])
            us.append([uv(s, j / n) for j in range(n + 1)])
        self.gitter(ringe, us, mat, True)
        if deckel:
            for i, um in ((0, True), (-1, False)):
                o = len(self.p)
                self.p += [tuple(q) for q in ringe[i][:n]]
                e = list(range(n))
                if um:
                    e.reverse()
                self.f.append([o + j for j in e])
                self.u += [us[i][j] for j in e]
                self.m.append(mat)

    def objekt(self, name, mats, ecke=38):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.p, [], self.f)
        for m in mats:
            me.materials.append(m)
        uv = me.uv_layers.new(name="UVMap")
        uv.data.foreach_set("uv", [c for q in self.u for c in q])
        me.polygons.foreach_set("material_index", self.m)
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=2e-5)
        bmesh.ops.dissolve_degenerate(bm, dist=1e-6, edges=bm.edges)
        for f in bm.faces:
            f.smooth = True
        for e in bm.edges:
            e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(0) < math.radians(ecke)
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def im_feld(r, u, v):
    """u, v 0..1 im Feld (v nach oben) -> UV im Atlas, 2 Pixel Rand"""
    x, y, b, h = r
    return (x + 2 + u * (b - 4)) / A_B, 1 - (y + h - 2 - v * (h - 4)) / A_H


def eimer(mats):
    n = Netz()
    S = 56

    def kreis(r, z, k=S):
        return [(r * math.cos(a), r * math.sin(a), z) for a in (math.pi / 2 + 2 * math.pi * j / k for j in range(k + 1))]

    def drehen(profil, feld, z0, z1, um):
        # u rundum ohne Rand (die Naht liegt hinten, das Bild kachelt)
        uv = [[(j / S, im_feld(feld, 0, (h - z0) / (z1 - z0))[1]) for j in range(S + 1)] for _, _, h in profil]
        n.gitter([kreis(r, z) for r, z, _ in profil], uv, 0, um)

    ra = lambda z: RU + (RO - RU) * z / .247
    # außen mit Fuß, Rand umgeschlagen; dritte Zahl = Stelle im Bild
    drehen([(RU - .004, 0, -.004), (RU, .003, .003), (ra(.12), .12, .12), (ra(.246), .246, .246), (RO + .0055, .2475, .2505), (RO + .006, .259, .262)], AUSSEN, -.004, .262, False)
    ri = lambda z: ra(z) - .0022
    drehen([(ri(WASSER), WASSER, WASSER), (ri(.2), .2, .2), (ri(.255), .255, .255), (RO - .0005, .2605, .2605), (RO + .004, .262, .265), (RO + .006, .259, .268)], INNEN, WASSER, .268, True)
    # Wasser und Boden
    for r, z, feld, mat, um in ((ri(WASSER) + .0005, WASSER, W_DISC, 1, False), (RU - .004, 0, B_DISC, 0, True)):
        o = len(n.p)
        k = kreis(r, z)[:-1]
        n.p += k
        e = list(range(S))
        if um:
            e.reverse()
        n.f.append([o + j for j in e])
        n.u += [im_feld(feld, .5 + k[j][0] / r * .5, .5 + k[j][1] / r * .5) for j in e]
        n.m.append(mat)
    gummi = lambda s, t: im_feld(GUMMI, (.1 + s * 9) % 1, t)
    # Ösen am Rand: Nase, durch die der Bügel geht
    for x in (-1, 1):
        n.rohr([(x * (RO + .002), 0, .238), (x * (RO + .0075), 0, .244), (x * (RO + .0085), 0, .262), (x * (RO + .005), 0, .270), (x * (RO + .001), 0, .2715)],
               [.0065, .0088, .0088, .0070, .0035], 12, gummi, 0)
    # Drahtbügel: hängt vorne (−y) herunter und liegt am Eimer an, in der Mitte leicht geknickt
    a, tief, vor = RO + .0135, .088, .1465
    pf = [(a - .006, .004, .262), (a, .006, .2585)]
    for i in range(25):
        w = math.pi * i / 24
        knick = math.exp(-((w - math.pi / 2) / .16) ** 2)
        pf.append((a * math.cos(w), -vor * math.sin(w) - .0015 * knick, .2555 - tief * math.sin(w) ** .92 - .003 * knick))
    pf += [(-a, .006, .2585), (-a + .006, .004, .262)]
    n.rohr(pf, .0021, 6, lambda s, t: (0, 0), 2)
    return n.objekt("eimer", mats)


def wickel():
    """Aufgewickelte Leine: jede Lage legt sich auf das, was schon daliegt"""
    rng = np.random.default_rng(21)
    um, je = 11, 30
    N = um * je
    t = np.arange(N) / je
    runde = np.interp(t, np.arange(um + 1), rng.permutation(np.linspace(.064, .104, um + 1)))
    a = 2.05 - t * 2 * np.pi                                   # beginnt oben links, wo die Leine ankommt
    r = runde + .0035 * np.sin(a * 2 + 1) + .0025 * np.sin(a * 3 + t * .9) + .002 * np.sin(a * 5 + t * 2.3)
    x, y = .0315 + r * np.cos(a), -.433 + r * np.sin(a) * .985
    z = np.full(N, SEIL)
    d = 2 * SEIL * .93
    for i in range(N):
        if i > 6:
            q = np.hypot(x[:i - 5] - x[i], y[:i - 5] - y[i])
            nah = q < d
            if nah.any():
                z[i] = max(SEIL, (z[:i - 5][nah] + np.sqrt(d * d - q[nah] ** 2)).max())
            z[i] = max(z[i], z[i - 1] - .0035)
        for j in range(1, 5):                                  # sanft ansteigen
            if i - j >= 0:
                z[i - j] = max(z[i - j], z[i] - .0030 * j)
    z[1:-1] = (z[:-2] + 2 * z[1:-1] + z[2:]) / 4
    return np.stack([x, y, z], -1)


def handle(mats):
    n = Netz()
    zb = .0165
    griff = lambda s, t: im_feld(GRIFF, min(s / .32, 1), t)
    n.rohr([(-.158, 0, zb), (0, 0, zb), (.158, 0, zb)], .0150, 16, griff, 0, False)
    gummi = lambda s, t: im_feld(GUMMI, min(s * 7.5, 1), t)
    kn = V((-.005, -.288, SEIL))
    enden = {-1: ((-.148, -.092), (-.034, -.270)), 1: ((.144, -.090), (.020, -.257))}
    for x, (p, q) in enden.items():
        # Endkappe: umschließt die Stange, rundes Eck, läuft als Arm schmal aus
        n.rohr([(x * .146, 0, zb), (x * .147, 0, zb), (x * .166, -.0005, zb), (x * .176, -.004, zb), (x * .1795, -.012, zb), (x * .178, -.026, zb),
                (x * .170, -.050, zb * .92), (p[0], p[1], .0112)], [.0148, .0159, .0164, .0160, .0148, .0118, .0092, .0062], 14, gummi, 0)
        a, b = V((*p, .0112)), V((*q, .0106))
        # Schwimmer, unterwegs ein wenig gebogen
        s = V((b.y - a.y, a.x - b.x, 0)).normalized() * .003 * x
        L = (b - a).length
        a2 = a.lerp(b, -.005)
        n.rohr([a2, a.lerp(b, .008), a.lerp(b, .35) + s, a.lerp(b, .68) + s, a.lerp(b, .992), b],
               [.0095, .0106, .0106, .0106, .0106, .0095], 14, lambda l, t: im_feld(SCHWIMMER, min(l / (L * 1.02), 1), t), 0)
        seil = lambda l, t: (l / L_LANG, t)
        c = b.lerp(a, .03)
        n.rohr([c, b + (b - a).normalized() * .008, kn.lerp(b, .35) + V((x * .002, .001, .002)), kn + V((x * .0022, .004, .003)), kn + V((x * -.001, -.004, .003))], SEIL * .92, 6, seil, 1, False)
    seil = lambda l, t: (l / L_LANG, t)
    w = [V(q) for q in wickel()]
    # vom Dreieck zum Wickel; der Abzweig ist mit Leine umwickelt
    n.rohr([kn + V((0, .006, .003)), kn + V((-.0005, -.004, .003)), kn + V((-.003, -.018, .001)), kn + V((-.0095, -.038, .001)), (w[0] + kn) / 2 + V((-.002, -.004, .002)), w[0]], SEIL, 6, seil, 1, False)
    ring = [kn + V((.0068 * math.cos(a), -.004 + .0012 * a / 3, .0038 + .0062 * math.sin(a))) for a in np.linspace(0, 4 * math.pi, 21)]
    n.rohr(ring, .0024, 5, seil, 1)
    n.rohr(w, SEIL, 6, seil, 1)
    # Ende der Leine: Knoten obenauf, daneben die gelbe Hülse
    i = 300
    o = max((q.z for q in w if (q.xy - w[i].xy).length < .012), default=.02)
    k = w[i].copy()
    k.z = o + .006
    kno = [k + V((.0052 * (math.sin(a) + 2 * math.sin(2 * a)) / 1.9, .0052 * (math.cos(a) - 2 * math.cos(2 * a)) / 1.9, -.0042 * math.sin(3 * a))) for a in np.linspace(0, 2 * math.pi, 25)]
    n.rohr(kno, .0036, 5, seil, 1, False)
    oben = max(range(len(w)), key=lambda j: w[j].z + w[j].x * -.12 + w[j].y * .12)
    j0 = min(max(oben - 2, 0), len(w) - 5)
    st = [w[j] for j in range(j0, j0 + 5)]
    lg = sum((a - b).length for a, b in zip(st, st[1:]))
    n.rohr(st, .0060, 10, lambda l, t: im_feld(GELB, l / lg, (t + .5) % 1 if 0 < t < 1 else .5), 0)
    return n.objekt("handle", mats)


def bauen(ziel, relief):
    tmp = os.path.dirname(ziel)
    karten = {}
    for name, (f, h, r), g in (("eimer_handle", atlas(), 1.4), ("leine", leine(), 1.6)):
        karten[name] = (bild(f, name, tmp, True), bild(normalen(h, g), "dock_dinge_%s_relief" % name, relief, False), bild(r, "dock_dinge_%s_rau" % name, relief, False))
    ding = material("Dock_Dinge", karten["eimer_handle"], .55)
    was = material("Dock_Wasser", karten["eimer_handle"], .06)
    seil = material("Dock_Leine", karten["leine"], .65)
    stahl = bpy.data.materials.new("Dock_Stahl")
    stahl.use_nodes = True
    b = next(n for n in stahl.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value, b.inputs["Metallic"].default_value, b.inputs["Roughness"].default_value = (.56, .56, .55, 1), 1, .34
    e, h = eimer([ding, was, stahl]), handle([ding, seil])
    for o in (e, h):
        o.data.calc_loop_triangles()
        print("DOCK", o.name, len(o.data.loop_triangles), "Dreiecke", [round(v, 3) for v in o.dimensions])
    return e, h


def vorschau(e, h, pfad):
    sc = bpy.context.scene
    h.location = (.42, .15, 0)
    me = bpy.data.meshes.new("b")
    me.from_pydata([(-9, -9, 0), (9, -9, 0), (9, 9, 0), (-9, 9, 0)], [], [(0, 1, 2, 3)])
    bd = bpy.data.objects.new("b", me)
    m = bpy.data.materials.new("b")
    m.use_nodes = True
    next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (.42, .33, .21, 1)
    me.materials.append(m)
    so = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN"))
    so.data.energy, so.rotation_euler = 3.2, (.75, .25, .5)
    ca = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    for o in (bd, so, ca):
        sc.collection.objects.link(o)
    sc.world = bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    next(n for n in sc.world.node_tree.nodes if n.type == "BACKGROUND").inputs[0].default_value = (.5, .62, .8, 1)
    sc.camera, sc.render.engine, sc.cycles.samples, sc.cycles.use_denoising = ca, "CYCLES", 16, True
    sc.view_settings.view_transform = "AgX"
    sc.render.resolution_x, sc.render.resolution_y = 700, 560
    for k, (von, nach, br) in enumerate((((.05, -.62, .62), (0, 0, .12), 40), ((.42, -.32, .85), (.42, -.10, 0), 45), ((.50, -.62, .30), (.45, -.28, 0), 50), ((.1, -.12, .62), (0, 0, .15), 42))):
        ca.location = von
        ca.rotation_euler = (V(nach) - V(von)).to_track_quat("-Z", "Y").to_euler()
        ca.data.lens = br
        sc.render.filepath = pfad.replace(".png", "_%d.png" % k)
        bpy.ops.render.render(write_still=True)


# ---------------------------------------------------------------- im offenen Master

def in_master(ziel):
    """Modelle neu einsetzen. Objekte, die es schon gibt, behalten ihre Lage (der Nutzer darf sie verschieben)."""
    wurzel = bpy.data.collections["Strand_Objekte"]
    col = bpy.data.collections.get("Neu_dock_dinge")
    if not col:
        col = bpy.data.collections.new("Neu_dock_dinge")
        wurzel.children.link(col)
    alt = {o.data for o in col.objects if o.type == "MESH"}
    altm = {m for me in alt for m in me.materials if m}
    alti = {n.image for m in altm for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image}
    for d in list(alt) + list(altm) + list(alti):
        d.name = "alt_" + d.name                               # sonst bekämen die neuen .001
    with bpy.data.libraries.load(ziel, link=False) as (von, nach):
        nach.meshes = ["eimer", "handle"]
    netz = {m.name.split(".")[0]: m for m in nach.meshes}
    for im in {n.image for me in nach.meshes for m in me.materials for n in m.node_tree.nodes if n.type == "TEX_IMAGE"}:
        im.filepath_raw = "//" + im.name + ".jpg"             # eingepackt; der Export nimmt den Dateinamen
    for name, art, (x, y), z, rot in ORTE:
        o = bpy.data.objects.get(name)
        if o:
            o.data = netz[art]
            continue
        o = bpy.data.objects.new(name, netz[art])
        o.location, o.rotation_euler = (x, y, z), (0, 0, rot)
        col.objects.link(o)
    for sammlung, daten in ((bpy.data.meshes, alt), (bpy.data.materials, altm), (bpy.data.images, alti)):
        for d in daten:
            if d.users == 0:
                sammlung.remove(d)
    return [(o.name, o.data.name, [m.name for m in o.data.materials], tuple(round(v, 2) for v in o.location)) for o in col.objects]


if __name__ == "__main__" and "--" in sys.argv:
    a = [os.path.abspath(p) for p in sys.argv[sys.argv.index("--") + 1:]]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    teile = bauen(a[0], a[1])
    bpy.ops.wm.save_as_mainfile(filepath=a[0])
    if len(a) > 2:
        vorschau(*teile, a[2])
