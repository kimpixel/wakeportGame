"""Gemeinsames Holz für den Strand: glatte Bretter und Kanthölzer, ein Bild für alle Objekte statt eines eigenen je Modell.

Zwei Looks mit denselben Brettern an denselben Stellen, umschalten heißt also nur: anderes Bild (UVs bleiben).
  holz_verwittert   Standard, so sieht es am See aus
  holz_neu          gepflegt, wie frisch gemacht
2048 x 2048 Pixel = 2,048 x 2,048 m, also 1 Pixel = 1 mm:
  Spalten 0..6   sieben Bretter (vier graue, drei braune), je 25,6 cm breit, Faser senkrecht, kacheln in der Länge
  Spalte 7       acht Felder Hirnholz (25,6 x 25,6 cm) für die Schnittflächen
Dazu je Look
  ..._wand     Shop-Wand (2,16 x 2,16 m): acht Bretter vorne, dahinter je eines, das die Lücke schließt (Aufteilung wie kanten() in
               build_bretter.py). Anders als T1, T2 und Schuppen ein einziger Holzton (Nutzer, Fotos): gebeizt, vorne ausgegraut,
               hinten und an den Fugen noch warmbraun. Auch die Balken am Shop sind einheitlich (nur graue Bretter, shop_grau()).
  ..._bambus   Bambuswand der Duschen (1,28 x 2,56 m, 1024 x 2048 Pixel, 16 Rohre): am See längst grau, neu goldgelb
Farbe, Normalen (OpenGL) und Rauheit kommen aus derselben Rechnung: Spätholz steht vor, Frühholz ist ausgewaschen, Risse sind
wirklich tief. Nichts ist aus dem Farbbild geraten.

Bilder bauen:   blender -b --factory-startup --python tools/strand/build_holz.py -- bilder ORDNER [neu|verwittert]
In den Master:  auf_master(ORDNER) ersetzt das alte Holz (ALTES) auf allen Objekten und die Bilder der Shop-Wand
Neues Objekt:   legen(ob, "altes Material", material(ORDNER)) setzt die UVs in echten Metern (jedes Brett ein eigenes Stück Holz)
"""
import math
import os
import sys
from collections import defaultdict

import bmesh
import bpy
import numpy as np
from mathutils import Vector

N, SP, FEIN = 2048, 256, 2                 # Bild, Spalte, Rechnung doppelt so fein
METER = 2.048                              # Kantenlänge des Bilds
BRETTER = 7
NAME, ALT = "holz_neu", "holz_verwittert"          # die zwei Looks; gleich in strand_panel.py (HOLZ)
HOLZ, WAND = "Strand_Holz", "ShopN_Wand"           # Materialien im Master
ALTES = {"ShopN_Holz": "v", "StartT2_Holz": "v", "Strandholz": "u"}     # altes Material -> Richtung der Faser in dessen Bild
# Shop-Wand: Brett für die acht vorderen und die acht hinteren
VORNE, HINTEN = (0, 4, 2, 6, 1, 5, 3, 6), (5, 1, 3, 4, 0, 6, 2, 4)
# Ein Holzton für die ganze Wand, je Brett nur wenig heller oder dunkler: neu = frisch gebeizt; verwittert wie WETTER unten
WAND_NEU = ((.425, .385, .340), (.340, .295, .250))                                              # vorne, hinten
WAND_ALT = (((.555, .535, .500), (.420, .360, .298), .74, .28), ((.430, .395, .355), (.365, .275, .200), .48, .28))
WAND_HELL = (1.0, .95, 1.05, .98, 1.03, .96, 1.02)                                                # je Brett
SHOP = ("Erdgeschoss", "Vordaecher", "Aufbau", "Reihe_links", "Terrasse", "Seitendach", "Lagercontainer")
ROHR, ROHRE = 64, 16                       # Bambus: Pixel je Rohr (5 cm), Rohre im Bild
# Grundton je Brett (sRGB): vier silbergraue und drei braun verwitterte (weniger Sonne); beim Auflegen behält jedes Brett seine Art
GRAU, BRAUN = (0, 1, 2, 3), (4, 5, 6)
WARM, DUNKEL = 1.24, .27                  # altes Bild: Rot/Blau darüber oder Helligkeit darunter = das Brett war braun
TOENE = ((.505, .492, .468), (.462, .454, .440), (.530, .514, .484), (.482, .475, .462), (.398, .338, .282), (.498, .428, .358), (.442, .385, .328))

# verwittert: (Silber, Braun darunter, Anteil Silber, Stockflecken) je Brett
WETTER = (((.595, .586, .562), (.430, .362, .292), .80, .50), ((.450, .445, .432), (.340, .290, .242), .75, .85),
          ((.625, .605, .568), (.470, .388, .305), .62, .38), ((.505, .500, .488), (.375, .316, .262), .85, .70),
          ((.415, .390, .358), (.315, .252, .200), .30, .75), ((.550, .512, .460), (.445, .355, .270), .34, .40),
          ((.475, .440, .395), (.375, .295, .224), .42, .62))


# ---------------------------------------------------------------- Bild

def rausch(rng, h, w, sy, sx):
    """Weiches Rauschen, kachelt; sy, sx = Fleckengröße in mm"""
    f = np.fft.rfft2(rng.normal(0, 1, (h, w)).astype(np.float32))
    ky, kx = np.fft.fftfreq(h, 1 / FEIN)[:, None], np.fft.rfftfreq(w, 1 / FEIN)[None]
    o = np.fft.irfft2(f * np.exp(-((ky * sy) ** 2 + (kx * sx) ** 2) * 5), s=(h, w))
    return (o - o.mean()) / o.std()


def stufe(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def ringe(rng, r):
    """Abstand vom Mark -> 0..1 im Jahrring; jeder Ring ist verschieden breit"""
    n = 700
    b = np.clip(rng.lognormal(math.log(3.1), .30, n) * (1 + .45 * np.sin(np.arange(n) * .11 + rng.uniform(0, 6))), 1.7, 8)
    g = np.concatenate(([0], np.cumsum(b)))
    r = np.clip(r, 0, g[-2])
    i = np.clip(np.searchsorted(g, r.ravel(), side="right") - 1, 0, n - 1).reshape(r.shape)
    return (r - g[i]) / b[i], rng.uniform(.55, 1.15, n)[i], rng.normal(0, 1, n)[i]


def brett(k, alt=False, ton_neu=None, ton_alt=None):
    """ton_neu, ton_alt: andere Farbe statt TOENE, WETTER (Shop-Wand)"""
    rng = np.random.default_rng(900 + k)
    h, w = N * FEIN, SP * FEIN
    y, x = (np.mgrid[0:h, 0:w].astype(np.float32) + .5) / FEIN              # mm
    L = float(N)
    # Schnitt durch den Stamm: mal nahe am Mark (Fladern), mal weit außen (fast gerade Streifen)
    mitte = SP * (.5 + (.0, .35, -.18, .75, .12, -.6, .22)[k]) + 16 * rausch(rng, h, w, 900, 4000)
    tief = (34, 60, 46, 90, 28, 70, 40)[k] * (1 + .42 * rausch(rng, h, w, 620, 4000).clip(-1.6, 1.6))
    # Äste: die Faser läuft in weiten Bögen darum herum (wie Wasser um einen Pfahl), der Ast hat eigene Ringe und feine Risse
    ast, ast_ring, ast_riss, hof, bogen, auge = (np.zeros((h, w), np.float32) for _ in range(6))
    zahl = (4, 3, 4, 2, 4, 3, 5)[k]
    for i in range(zahl):
        g = rng.uniform(5, 13) if i else rng.uniform(14, 20)                  # Radius in mm
        cx, cy = rng.uniform(30, SP - 30), (i + rng.uniform(.15, .85)) * L / zahl
        dy, dx = (y - cy + L / 2) % L - L / 2, x - cx
        nah = np.abs(dy) < g * 14
        w0 = np.arctan2(dy, dx)
        form = 1 + .07 * np.sin(w0 * 2 + i) + .05 * np.sin(w0 * 3 + 2 * i) + .03 * np.sin(w0 * 5 + i)
        d = np.hypot(dx, dy / rng.uniform(1.15, 1.7)) / g * form
        lang = rng.uniform(2.6, 3.6)
        q = np.maximum(dx ** 2 + (dy / lang) ** 2, (g * .9) ** 2)
        bogen += dx * (g * 1.12) ** 2 / q
        auge += g * rng.uniform(.5, 1.0) * np.exp(-(np.abs(dx) / (g * 1.8)) ** 1.6 - (np.abs(dy) / (g * 4.5)) ** 1.4)
        m = stufe(1.10, .92, d) * nah
        ast = np.maximum(ast, m)
        ast_ring = np.where(m > 0, stufe(.45, .95, .5 + .5 * np.cos(d * g * 2.0 + .8 * np.sin(w0 * 2) + .5 * np.sin(w0 * 5))), ast_ring)
        hof = np.maximum(hof, np.exp(-((d - 1.02) / .085) ** 2) * nah * (.75 + .25 * np.sin(w0 * 2 + 3 * i)))
        for v in rng.uniform(0, math.tau, 2 + i % 3):                         # Risse vom Kern nach außen
            quer = np.abs(np.sin(w0 - v)) * d * g + .5 * np.sin(d * g * .7)
            ast_riss = np.maximum(ast_riss, np.exp(-(quer / .42) ** 2) * (np.cos(w0 - v) > 0) * stufe(.85, .35, d) * nah)
    xf = x - bogen                                                            # so weit ist die Faser hier verschoben
    spalte = np.clip((xf * FEIN).astype(np.int32), 0, w - 1)

    def gebogen(f):
        return np.take_along_axis(f, spalte, 1)
    r = np.hypot(xf - mitte, tief) + auge + 1.3 * rausch(rng, h, w, 190, 26) + .3 * rausch(rng, h, w, 45, 7)
    t, kraft, ton = ringe(rng, np.abs(r))
    spaet = stufe(.35, .88, t) * stufe(1.0, .93, t) * kraft                   # Spätholz: hart, bleibt stehen
    spaet *= np.clip(.85 + .28 * rausch(rng, h, w, 260, 45), .3, 1.3) * (1 - ast)
    faser = gebogen(rausch(rng, h, w, 40, .7))                                # einzelne Fasern
    fein = gebogen(rausch(rng, h, w, 9, .42))
    strang = gebogen(rausch(rng, h, w, 230, 2.6))
    wolke, fleck = rausch(rng, h, w, 420, 60), rausch(rng, h, w, 70, 26)
    # Trockenrisse: laufen mit der Faser, spitz an beiden Enden, wenige große und viele Haarrisse
    riss = np.zeros((h, w), np.float32)
    welle = 5.0 * rausch(rng, h, 1, 300, 1)[:, 0]
    yy = y[:, 0]
    for i in range(46):
        gross = i < 4
        l, b = (rng.uniform(170, 620), rng.uniform(.5, 1.05)) if gross else (rng.uniform(25, 170), rng.uniform(.2, .45))
        cy, cx = rng.uniform(0, L), rng.uniform(5, SP - 5)
        dy = (yy - cy + L / 2) % L - L / 2
        z = np.abs(dy) < l / 2
        breit = b * np.sqrt(np.clip(1 - (2 * dy[z] / l) ** 2, 1e-4, 1)) * (1 + .3 * rausch(rng, h, 1, 14, 1)[z, 0])
        weg = cx + dy[z] * rng.normal(0, .008) + welle[z] * .6 + .8 * np.sin(dy[z] * .021 + i) + .3 * rausch(rng, h, 1, 22, 1)[z, 0]
        riss[z] = np.maximum(riss[z], np.exp(-(np.abs(x[z] - weg[:, None]) / np.maximum(breit, .12)[:, None]) ** 2.4) * (1 if gross else .75))
    riss = np.maximum(riss * (1 - .6 * ast), ast_riss * .8)
    if alt:
        return wetter(k, x, y, r, spaet, kraft, t, faser, fein, strang, ast, ast_ring, ast_riss, hof, riss, gebogen, ton_alt or WETTER[k])
    rand = np.minimum(x, SP - x)
    kante = np.exp(-(rand / 1.6) ** 2)                                        # Stoß zum Nachbarbrett (nur an breiten Flächen zu sehen)
    # Höhe in mm
    hoehe = .34 * spaet + .055 * faser + .035 * fein + .07 * strang + ast * (.22 + .22 * ast_ring) - 1.7 * riss - .45 * hof - 1.2 * kante
    # Farbe: Grundton, ausgeblichene Fasern, dunkles Spätholz, Schmutz in den Rillen, Reste vom warmen Holz
    c = np.array(ton_neu or TOENE[k], np.float32) * (1 + .030 * ton * (1 - ast) + .055 * faser + .040 * fein + .050 * strang + .040 * wolke)[..., None]
    c *= (1 - .235 * spaet - .05 * (fleck > 0) * fleck * .5)[..., None]
    warm = (np.clip(.05 + .15 * rausch(rng, h, w, 300, 34), 0, .5) + .10 * spaet)[..., None]
    c = c * (1 - warm) + warm * c.mean(-1, keepdims=True) * np.array((1.17, 1.00, .80), np.float32)
    silber = np.clip(.35 * rausch(rng, h, w, 120, 2.2) - .35, 0, .5)[..., None] * (.25 if ton_neu else 1 if k in GRAU else .45)
    c = c * (1 - silber) + silber * np.array((.70, .70, .69), np.float32)
    a = ast[..., None]
    c = c * (1 - a) + a * c.mean((0, 1)) * np.array((.90, .865, .82), np.float32) * (1 - .22 * ast_ring + .05 * faser + .05 * fein + .08 * fleck)[..., None]
    c *= (1 - .36 * hof - .80 * riss - .62 * kante)[..., None]
    rauh = .86 - .07 * spaet + .02 * faser + .06 * riss - .10 * ast + .02 * wolke
    return c, hoehe, rauh


def wetter(k, x, y, r, spaet, kraft, t, faser, fein, strang, ast, ast_ring, ast_riss, hof, riss, gebogen, toene):
    """Dasselbe Brett nach vielen Wintern: ausgewaschene Fasern, Silber über Braun, Stockflecken, Nagelspuren, mehr Risse"""
    rng = np.random.default_rng(1900 + k)
    h, w = x.shape
    L = float(N)
    silber, braun, anteil, stock = toene
    # weitere Risse, einige klaffen
    yy = y[:, 0]
    for i in range(30):
        gross = i < 5
        l, b = (rng.uniform(220, 800), rng.uniform(1.0, 2.3)) if gross else (rng.uniform(30, 220), rng.uniform(.25, .75))
        cy, cx = rng.uniform(0, L), rng.uniform(6, SP - 6)
        dy = (yy - cy + L / 2) % L - L / 2
        z = np.abs(dy) < l / 2
        breit = b * np.sqrt(np.clip(1 - (2 * dy[z] / l) ** 2, 1e-4, 1)) * (1 + .35 * rausch(rng, h, 1, 16, 1)[z, 0])
        weg = cx + dy[z] * rng.normal(0, .010) + 2.0 * np.sin(dy[z] * .013 + i) + .5 * rausch(rng, h, 1, 26, 1)[z, 0]
        riss[z] = np.maximum(riss[z], np.exp(-(np.abs(x[z] - weg[:, None]) / np.maximum(breit, .12)[:, None]) ** 2.4) * (1 if gross else .8))
    # Nägel paarweise: rostig schwarzer Kopf, dunkle Fahne längs der Faser
    nagel, fahne = np.zeros((h, w), np.float32), np.zeros((h, w), np.float32)
    for i in range(3):
        cy = (i + rng.uniform(.3, .7)) * L / 3
        for cx in (rng.uniform(34, 60), SP - rng.uniform(34, 60)):
            dy, dx = (y - cy - rng.uniform(-7, 7) + L / 2) % L - L / 2, x - cx
            nagel = np.maximum(nagel, stufe(3.6, 2.7, np.hypot(dx, dy)))
            weit = np.abs(dy) / rng.uniform(26, 70)
            fahne = np.maximum(fahne, np.exp(-(dx / (2.6 + 2.2 * np.exp(-weit * 2))) ** 2 - weit) + .7 * np.exp(-(np.hypot(dx, dy * .6) / 8) ** 2))
    fahne *= np.clip(.85 + .35 * strang, .2, 1.3)
    # Silber über Braun: wandert in Zungen längs der Faser, Spätholz und Vertiefungen bleiben länger braun
    zunge = gebogen(rausch(rng, h, w, 330, 4.5))
    lage = .7 * rausch(rng, h, w, 900, 60) + .8 * zunge + .45 * strang        # lange, schmale Zungen; das Brett bleibt im Ganzen ruhig
    s = np.clip(anteil + .27 * lage, 0, 1) * (1 - .25 * spaet)
    c = np.array(braun, np.float32) * (1 - s[..., None]) + np.array(silber, np.float32) * s[..., None]
    c *= (1 + .085 * faser + .070 * fein + .09 * strang + .045 * rausch(rng, h, w, 420, 50) + .035 * rausch(rng, h, w, 30, 12))[..., None]
    c *= (1 - .30 * spaet * (1 - .35 * s))[..., None]
    # einzelne hell gebleichte Fasern
    hell = np.clip(.50 * gebogen(rausch(rng, h, w, 130, 1.1)) - .55, 0, .6) * (.35 + .65 * s)
    c = c * (1 - hell[..., None]) + hell[..., None] * np.array((.72, .71, .685), np.float32)
    a = ast[..., None]
    c = c * (1 - a) + a * np.array((.265, .222, .182), np.float32) * (1 - .30 * ast_ring + .10 * faser)[..., None]
    # Stockflecken: schwarzgrau, längs verlaufen, stark an Kanten, Ästen und Rissen; feine Sprenkel dazwischen
    rand = np.minimum(x, SP - x)
    saum = np.exp(-rand / (5 + 7 * np.clip(rausch(rng, h, w, 160, 900), -.7, 2)))
    umast = np.clip(rausch(rng, h, w, 60, 9) * .25 + .9, 0, 1.3) * np.clip(hof * 1.2 + ast * .35, 0, 1)
    wolke = .75 * rausch(rng, h, w, 420, 9) + .75 * rausch(rng, h, w, 170, 4) + .55 * zunge
    fleck = stufe(.75, 2.6, wolke + .9 * stock - .45) * .62 + .48 * saum * (.5 + stock * .5)
    tupfen = stufe(1.2, 3.6, rausch(rng, h, w, 5, 1.1) + .8 * rausch(rng, h, w, 120, 26)) * .42
    dunkel = np.clip(fleck * (.72 + .30 * np.clip(strang, -1, 1.5) + .18 * faser) + tupfen + .75 * fahne + .55 * umast, 0, .88)[..., None]
    c = c * (1 - dunkel) + dunkel * np.array((.150, .142, .132), np.float32) * (1 + .10 * faser + .08 * fein)[..., None]
    # Schmutz in den ausgewaschenen Rillen, ein Hauch Algen
    tiefe = np.clip(1 - spaet * 1.4, 0, 1) * stufe(.25, .02, np.abs(t - .16))
    c *= (1 - .24 * tiefe * np.clip(.6 + .5 * strang, 0, 1.4))[..., None]
    gruen = (stufe(1.1, 2.8, rausch(rng, h, w, 210, 40) + .5 * strang) * .30)[..., None]
    c = c * (1 - gruen) + gruen * c.mean(-1, keepdims=True) * np.array((.93, 1.06, .74), np.float32)
    c = c * (1 - nagel[..., None]) + nagel[..., None] * np.array((.17, .13, .105), np.float32)
    c *= (1 - .86 * riss - .55 * np.exp(-(rand / 1.6) ** 2))[..., None]
    hoehe = .62 * spaet + .10 * faser + .07 * fein + .17 * strang + ast * (.55 + .30 * ast_ring) - 2.4 * riss - .7 * hof - 1.6 * np.exp(-(rand / 2.4) ** 2)
    hoehe = hoehe * (1 - nagel) + nagel * -.5
    return c, hoehe, np.clip(.90 - .05 * spaet + .03 * faser + .05 * riss - .22 * nagel - .05 * dunkel[..., 0], .5, 1)


def hirn(k, alt=False):
    """Schnittfläche quer zur Faser: Jahrringe, Risse vom Mark, dunkler vergraut als die Seiten"""
    rng = np.random.default_rng(970 + k)
    w = SP * FEIN
    y, x = (np.mgrid[0:w, 0:w].astype(np.float32) + .5) / FEIN
    cx, cy = SP * (.5, .2, 1.1, .7, -.15, .45, .85, .3)[k], SP * (.45, 1.15, .6, .3, .5, -.2, .9, .65)[k]
    dx, dy = x - cx, y - cy
    w0 = np.arctan2(dy, dx)
    d = np.hypot(dx, dy) * (1 + .025 * np.sin(w0 * 2 + k) + .015 * np.sin(w0 * 5)) + .8 * rausch(rng, w, w, 26, 26)
    t, kraft, ton = ringe(rng, d)
    spaet = stufe(.40, .9, t) * stufe(1, .92, t) * kraft
    korn, fleck = rausch(rng, w, w, .5, .5), rausch(rng, w, w, 34, 34)
    riss = np.zeros((w, w), np.float32)
    for i in range(26):
        a, von, l = rng.uniform(-math.pi, math.pi), rng.uniform(0, 150), rng.uniform(18, 110)
        s = d - von
        quer = np.abs((w0 - a + math.pi) % math.tau - math.pi) * d + 0
        quer = np.abs(quer + .7 * np.sin(d * .12 + i))
        b = rng.uniform(.3, 1.2) * np.sqrt(np.clip(1 - (2 * s / l - 1) ** 2, 1e-4, 1))
        riss = np.maximum(riss, np.exp(-(quer / b) ** 2) * ((s > 0) & (s < l)))
    if alt:
        weitere = rausch(rng, w, w, 60, 60)
        riss = np.clip(riss * 1.25, 0, 1)
        c = np.array((.385, .360, .325), np.float32) * (1 - .30 * spaet + .10 * korn + .16 * weitere + .05 * ton)[..., None]
        d2 = np.clip(stufe(-1.2, 3.4, rausch(rng, w, w, 45, 45) + .6 * weitere + .5 * korn + .8 * spaet) * .75, 0, .8)[..., None]
        c = (c * (1 - d2) + d2 * np.array((.14, .13, .12), np.float32)) * (1 - .85 * riss)[..., None]
        return c, .40 * spaet + .18 * korn - 2.2 * riss, .93 + .02 * korn
    hoehe = .22 * spaet + .10 * korn - 1.6 * riss
    c = np.array((.440, .425, .400), np.float32) * (1 - .24 * spaet + .07 * korn + .035 * fleck + .04 * ton - .72 * riss)[..., None]
    return c, hoehe, .90 + .02 * korn


def klein(a):
    h, w = a.shape[:2]
    return a.reshape(h // FEIN, FEIN, w // FEIN, FEIN, -1).mean((1, 3)).squeeze()


def leer():
    return np.zeros((N, N, 3), np.float32), np.zeros((N, N, 3), np.float32), np.zeros((N, N), np.float32)


def setze(ziel, oy, ox, teil, kachelt):
    c, h, r = teil
    # Steigung in mm je mm; Bildzeilen laufen nach unten, die Normalenkarte (OpenGL) zählt nach oben
    gx = np.gradient(h, axis=1) * FEIN
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * FEIN / 2 if kachelt else np.gradient(h, axis=0) * FEIN
    n = np.dstack((-gx, gy, np.ones_like(h)))
    n = klein(n / np.linalg.norm(n, axis=-1, keepdims=True))
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    y, x = np.arange(oy, oy + n.shape[0])[:, None], np.arange(ox, ox + n.shape[1])[None] % N
    ziel[0][y, x], ziel[1][y, x], ziel[2][y, x] = klein(np.clip(c, .02, 1) ** 2.2) ** (1 / 2.2), n * .5 + .5, klein(r)


def fertig(ziel):
    return np.clip(ziel[0], 0, 1), ziel[1], np.repeat(np.clip(ziel[2], .45, 1)[..., None], 3, -1)


def kanten(i):
    """Vordere Bretter der Shop-Wand in Pixeln, wie kanten() in build_bretter.py (dort hängen die UVs und die Tiefe daran)"""
    m, h = 128 + round(4 * math.sin(i * 2.4)), 73 + round(4 * math.sin(i * 1.7 + 1))
    return 256 * i + m - h, 256 * i + m + h


def bilder(alt=False):
    """Bretter, Shop-Wand und Bambus: je Farbe, Normalen, Rauheit"""
    holz, wand = leer(), leer()
    teile = [brett(k, alt) for k in range(BRETTER)]
    for k, t in enumerate(teile):
        setze(holz, 0, k * SP, t, True)
    for k in range(8):
        setze(holz, k * SP, BRETTER * SP, hirn(k, alt), False)
    hell = lambda t, k: tuple(v * WAND_HELL[k] for v in t)
    lagen = [[brett(k, alt, hell(WAND_NEU[q], k), (hell(WAND_ALT[q][0], k), hell(WAND_ALT[q][1], k), *WAND_ALT[q][2:])) for k in range(BRETTER)] for q in (0, 1)]
    rng = np.random.default_rng(77)
    for i in range(16):
        vorn = i >= 8
        j = i % 8
        l, r = kanten(j) if vorn else (kanten(j)[1], kanten((j + 1) % 8)[0] + (N if j == 7 else 0))
        x0, dy = int(rng.integers(10, SP - 10 - (r - l))) * FEIN, int(rng.integers(N)) * FEIN
        c, h, rau = (np.roll(q[:, x0:x0 + (r - l) * FEIN], dy, 0) for q in (lagen[0][VORNE[j]] if vorn else lagen[1][HINTEN[j]]))
        x = (np.arange((r - l) * FEIN) + .5) / FEIN
        links, rechts = x, (r - l) - x
        if vorn:                                                            # gebrochene Kante
            k = np.exp(-(np.minimum(links, rechts) / 1.8) ** 2)
            # von den Fugen her noch braun: dort kommt weniger Sonne und Regen hin, verläuft längs der Faser
            weit = 9 + 7 * np.clip(rausch(rng, N * FEIN, len(x), 260, 900), -1, 2.2)
            b = ((.42 if alt else .20) * np.maximum(np.exp(-rechts[None] / weit), .55 * np.exp(-links[None] / weit)))[..., None]
            c = c * (1 - b) + b * c.mean(-1, keepdims=True) * np.array((1.12, .96, .80), np.float32)
            c, h = c * (1 - .38 * k)[None, :, None], h - 1.1 * k[None]
        else:                                                               # im Schatten der vorderen
            c = c * (.84 - .40 * np.exp(-links / 9) - .34 * np.exp(-rechts / 7))[None, :, None]
        setze(wand, 0, l, (c, h, rau), True)
    return fertig(holz), fertig(wand), bambus(alt)


def bambus(alt):
    """Rohre senkrecht nebeneinander, rund gerechnet, Knoten alle 25 bis 35 cm; kachelt in beide Richtungen"""
    rng = np.random.default_rng(41)
    h, w = N, ROHR
    F, H, R = [], [], []
    y, x = (np.mgrid[0:h, 0:w].astype(np.float32) + .5)
    mm = 50 / ROHR                                                            # mm je Pixel
    for i in range(ROHRE):
        rad = (x - w / 2) / (w * (.5 - .035 * rng.random()))
        rund = np.sqrt(np.clip(1 - rad ** 2, 0, 1))
        faser, strang = rausch(rng, h * FEIN, w * FEIN, 120, 1.1)[::FEIN, ::FEIN], rausch(rng, h * FEIN, w * FEIN, 420, 7)[::FEIN, ::FEIN]
        fleck = rausch(rng, h * FEIN, w * FEIN, 60, 20)[::FEIN, ::FEIN]
        knoten, schatten, start = np.zeros((h, w), np.float32), np.zeros((h, w), np.float32), rng.uniform(0, 260)
        for z in np.arange(8) * h / 8 + start + rng.uniform(-22, 22, 8):
            d = (y - z + 1.5 * np.sin(x * .09) + h / 2) % h - h / 2
            knoten = np.maximum(knoten, np.exp(-(d / 3.2) ** 2))
            schatten = np.maximum(schatten, np.exp(-np.abs(d - 5) / (15 if alt else 7)) * (d > -4))
        riss = np.zeros((h, w), np.float32)
        for _ in range(4 if alt else 1):                                       # trockene Rohre reißen längs auf
            cx, cy, l = rng.uniform(.25, .75) * w, rng.uniform(0, h), rng.uniform(180, 620)
            d = (y - cy + h / 2) % h - h / 2
            riss = np.maximum(riss, np.exp(-((x - cx - 1.2 * np.sin(d * .012)) / (.75 * np.sqrt(np.clip(1 - (2 * d / l) ** 2, 1e-3, 1)))) ** 2) * (np.abs(d) < l / 2))
        hell = 1 + rng.uniform(-.09, .09)
        if alt:
            s = np.clip(.74 + .22 * strang + .10 * fleck + rng.uniform(-.12, .10), 0, 1)[..., None]
            c = s * np.array((.560, .535, .480)) + (1 - s) * np.array((.455, .375, .270))
            c = c * (1 + .075 * faser)[..., None]
            d = np.clip(stufe(.7, 2.6, fleck + .5 * strang) * .45 + .34 * schatten, 0, .8)[..., None]
            c = c * (1 - d) + d * np.array((.215, .200, .180))
        else:
            c = np.array((.680, .515, .270)) * (1 + .045 * faser + .05 * strang)[..., None]
            c = c * (1 - .30 * schatten[..., None] * np.array((.7, .9, 1.2)))
        c = c * hell * (1 + .16 * knoten - .72 * riss)[..., None] * (.34 + .66 * np.clip(rund * 1.35, 0, 1))[..., None]
        F.append(c)
        H.append((rund * 21 + 1.6 * knoten + (.16 if alt else .05) * faser - 1.8 * riss) / mm)
        R.append((.88 if alt else .52) + .06 * riss + .03 * faser)
    hoehe = np.hstack(H)
    gx, gy = (np.roll(hoehe, -1, 1) - np.roll(hoehe, 1, 1)) / 2, (np.roll(hoehe, -1, 0) - np.roll(hoehe, 1, 0)) / 2 * mm / (2560 / N)
    n = np.dstack((-gx.clip(-3, 3), gy, np.ones_like(hoehe)))
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return np.clip(np.hstack(F), 0, 1), n * .5 + .5, np.repeat(np.clip(np.hstack(R), .35, 1)[..., None], 3, -1)


def speichern(ordner, alt=False):
    os.makedirs(ordner, exist_ok=True)
    s = bpy.context.scene
    s.render.image_settings.file_format = "JPEG"
    s.render.image_settings.color_mode = "RGB"
    s.view_settings.view_transform = "Standard"
    for zusatz, karten in zip(("", "_wand", "_bambus"), bilder(alt)):
        for endung, a, q in zip(("", "_relief", "_rau"), karten, (93, 93, 88)):
            name = (ALT if alt else NAME) + zusatz + endung
            hoch, breit = a.shape[:2]
            im = bpy.data.images.new(name, breit, hoch, alpha=False)
            o = np.ones((hoch, breit, 4), np.float32)
            o[..., :3] = a[::-1]
            im.pixels.foreach_set(o.ravel())
            im.update()
            im.filepath_raw = os.path.join(ordner, name + ".jpg")
            im.file_format = "JPEG"
            im.save(quality=q)
            print("BILD", name, os.path.getsize(im.filepath_raw) // 1024, "KB", a.mean((0, 1)).round(3))


# ---------------------------------------------------------------- Material und Auflegen

def material(ordner, name=HOLZ, zusatz=""):
    """Farbe, Normalen und Rauheit, Standard verwittert. Beide Looks liegen im Master, die Tasten "Holz" (strand_panel.py) tauschen sie.
    "farbbild": master.py nimmt nur das Farbbild ins glb mit, Relief und Rauheit legt das Spiel selbst darüber."""
    for look in (NAME, ALT):
        for endung in ("", "_relief", "_rau"):
            q = look + zusatz + endung
            im = bpy.data.images.get(q) or bpy.data.images.load(os.path.join(ordner, q + ".jpg"))
            im.name, im.use_fake_user = q, True
            im.colorspace_settings.name = "Non-Color" if endung else "sRGB"
            if not im.packed_file:
                im.pack()
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    aus, p, nm, farbe, relief, rauh = (t.nodes.new("ShaderNode" + x) for x in ("OutputMaterial", "BsdfPrincipled", "NormalMap", "TexImage", "TexImage", "TexImage"))
    for n, endung, y in ((farbe, "", 300), (relief, "_relief", -300), (rauh, "_rau", 0)):
        n.name, n.image, n.location = "Holz" + (endung or "_farbe"), bpy.data.images[ALT + zusatz + endung], (-700, y)
    nm.location, p.location, aus.location = (-300, -300), (0, 100), (320, 100)
    t.links.new(farbe.outputs[0], p.inputs["Base Color"])
    t.links.new(relief.outputs[0], nm.inputs["Color"])
    t.links.new(nm.outputs[0], p.inputs["Normal"])
    t.links.new(rauh.outputs[0], p.inputs["Roughness"])
    t.links.new(p.outputs[0], aus.inputs[0])
    m["farbbild"], m["holz"] = farbe.name, 1
    return m


def inseln(bm, faces):
    """Zusammenhängende Teile (= einzelne Bretter), auch wenn jede Fläche eigene Punkte hat"""
    paare = defaultdict(list)
    for f in faces:
        q = [tuple(round(c, 4) for c in l.vert.co) for l in f.loops]
        for a, b in zip(q, q[1:] + q[:1]):
            paare[frozenset((a, b))].append(f)
    offen, teile = set(faces), []
    while offen:
        f = offen.pop()
        teil, rand = [f], [f]
        while rand:
            q = [tuple(round(c, 4) for c in l.vert.co) for l in rand.pop().loops]
            for a, b in zip(q, q[1:] + q[:1]):
                for g in paare[frozenset((a, b))]:
                    if g in offen:
                        offen.remove(g)
                        teil.append(g)
                        rand.append(g)
        teile.append(teil)
    return teile


def achse(teil, uv, laengs):
    """Faserrichtung: dorthin, wohin das alte Bild längs lief (größte Fläche); die Bauskripte haben sie richtig gesetzt"""
    f = max(teil, key=lambda q: q.calc_area())
    o, best = f.loops[0], None
    for i in range(1, len(f.loops) - 1):
        a, b = f.loops[i], f.loops[i + 1]
        ea, eb = a.vert.co - o.vert.co, b.vert.co - o.vert.co
        ua, ub = a[uv].uv - o[uv].uv, b[uv].uv - o[uv].uv
        det = ua.x * ub.y - ua.y * ub.x
        if best is None or abs(det) > abs(best[0]):
            best = (det, ea, eb, ua, ub)
    det, ea, eb, ua, ub = best
    if abs(det) > 1e-9:
        r = (eb * ua.x - ea * ub.x) if laengs == "v" else (ea * ub.y - eb * ua.y)
        r = r * (1 if det > 0 else -1)
        if r.length > 1e-9:
            return r.normalized()
    e = max(f.edges, key=lambda q: q.calc_length())
    return (e.verts[1].co - e.verts[0].co).normalized()


def war_braun(teil, uv, bild):
    """Mittlere Farbe im alten Bild"""
    a, (w, h) = bild
    f = max(teil, key=lambda q: q.calc_area())
    p = [l[uv].uv for l in f.loops]
    m = sum(p, Vector((0, 0))) / len(p)
    z = [m] + [m.lerp(q, t) for q in p for t in (.3, .6, .85)]
    c = np.mean([a[int(q.y * h) % h, int(q.x * w) % w] for q in z], 0)
    return c[0] / max(c[2], .01) > WARM or c.mean() < DUNKEL


def legen(ob, alt, neu, laengs="v", breit=.20):
    """Material alt -> neu, UVs in echten Metern. laengs = Richtung der Faser im alten Bild (u oder v).
    Flächen, die breiter als ein Brett sind, werden in Bretter von etwa 'breit' Metern geteilt."""
    me = ob.data
    im = next(n.image for n in bpy.data.materials[alt].node_tree.nodes if n.type == "TEX_IMAGE")
    px = np.empty(im.size[0] * im.size[1] * 4, np.float32)
    im.pixels.foreach_get(px)
    px = px.reshape(im.size[1], im.size[0], 4)[..., :3], tuple(im.size)
    slots = [i for i, s in enumerate(ob.material_slots) if s.material and s.material.name == alt]
    for i in slots:
        ob.material_slots[i].material = neu
    bm = bmesh.new()
    bm.from_mesh(me)
    uv = bm.loops.layers.uv.active
    rng = np.random.default_rng(sum(map(ord, ob.name)) + len(me.polygons))
    sp = SP / N
    zahl = [0, 0, 0, 0]
    arbeit = []
    for teil in inseln(bm, [f for f in bm.faces if f.material_index in slots]):
        arbeit.append((teil, achse(teil, uv, laengs), war_braun(teil, uv, px)))
    for teil, lang, braun in arbeit:
        art = BRAUN if braun else GRAU
        k, versatz = int(rng.choice(art)), float(rng.uniform(0, 1))
        zahl[0] += 1
        zahl[3] += bool(braun)
        seiten = defaultdict(list)                                          # Flächen in einer Ebene gehören zusammen
        for f in teil:
            f.normal_update()
            seiten[tuple(round(c, 1) + 0.0 for c in f.normal) + (round(f.normal.dot(f.verts[0].co), 2),)].append(f)
        for fs in seiten.values():
            n = fs[0].normal.copy()
            p = [v.co for f in fs for v in f.verts]
            if abs(n.dot(lang)) > .75 and max((q - p[0]).length for q in p) < .45:  # Schnittfläche
                e = max(fs[0].edges, key=lambda q: q.calc_length())
                x = (e.verts[1].co - e.verts[0].co).normalized()
                y = n.cross(x)
                p = [(l, l.vert.co.dot(x), l.vert.co.dot(y)) for f in fs for l in f.loops]
                x0, y0 = min(q[1] for q in p), min(q[2] for q in p)
                bx, by = max(q[1] for q in p) - x0, max(q[2] for q in p) - y0
                g = METER * max(1, max(bx, by) / (METER * sp * .99))
                fx, fy = (float(rng.uniform(0, max(sp - b / g, 0))) for b in (bx, by))
                feld = int(rng.integers(8))
                for l, u, v in p:
                    l[uv].uv = (BRETTER * sp + fx + (u - x0) / g, feld * sp + fy + (v - y0) / g)
                zahl[1] += 1
                continue
            a = achse(fs, uv, laengs)
            q = a.cross(n).normalized()
            w = [v.co.dot(q) for f in fs for v in f.verts]
            q0, b = min(w), max(w) - min(w)
            if b <= METER * sp * .98:
                fx = float(rng.uniform(.012, max(sp - b / METER - .012, .0121))) if b / METER < sp - .024 else (sp - b / METER) / 2
                for f in fs:
                    for l in f.loops:
                        l[uv].uv = (k * sp + fx + (l.vert.co.dot(q) - q0) / METER, versatz + l.vert.co.dot(a) / METER)
                continue
            anz = max(2, round(b / breit))                                   # breite Fläche: in Bretter teilen
            for i in range(1, anz):
                geo = list(fs) + list({e for f in fs for e in f.edges}) + list({v for f in fs for v in f.verts})
                neu_geo = bmesh.ops.bisect_plane(bm, geom=geo, plane_co=q * (q0 + b * i / anz), plane_no=q, dist=1e-5)["geom"]
                fs = [f for f in neu_geo if isinstance(f, bmesh.types.BMFace)]
            zahl[2] += 1
            wahl = [(int(rng.choice(art)), float(rng.uniform(0, 1))) for _ in range(anz)]
            for f in fs:
                i = min(anz - 1, max(0, int((f.calc_center_median().dot(q) - q0) / b * anz)))
                for l in f.loops:
                    t = min(1, max(0, (l.vert.co.dot(q) - q0) / b * anz - i))
                    l[uv].uv = (wahl[i][0] * sp + (.0006 + t * (1 - .0012 / sp) * sp), wahl[i][1] + l.vert.co.dot(a) / METER)
    bm.to_mesh(me)
    bm.free()
    me.update()
    print("HOLZ", ob.name, "Bretter", zahl[0], "davon braun", zahl[3], "Schnittflächen", zahl[1], "geteilte Flächen", zahl[2], "Flächen", len(me.polygons))


def shop_grau():
    """Balken und Leisten am Shop: ein Holzton, also graue statt brauner Bretter (Spalten 4..6 -> 0..2)"""
    zahl = 0
    for name in SHOP:
        me = bpy.data.objects[name].data
        slot = me.materials.find(HOLZ)
        uv = me.uv_layers.active.data
        for p in me.polygons:
            if p.material_index != slot:
                continue
            u = sum(uv[l].uv.x for l in p.loop_indices) / p.loop_total * 8
            if BRETTER - len(BRAUN) <= u < BRETTER:
                zahl += 1
                for l in p.loop_indices:
                    uv[l].uv.x -= .5
        me.update()
    return zahl


def dusche(ordner):
    """Duschen am Shop: Bambus mit eigenem Bild (jedes Rohr ein anderes Stück), Podest und Stufe aus den Riffeldielen der Terrasse"""
    me = next(o for o in bpy.data.objects if o.name == "dusche").data
    rohr = material(ordner, "Strand_Bambus", "_bambus")
    for m in (rohr, bpy.data.materials["Strand_Riffel"]):
        if m.name not in me.materials:
            me.materials.append(m)
    zugang, neu, riffel = (me.materials.find(n) for n in ("Zugang", "Strand_Bambus", "Strand_Riffel"))
    uv = me.uv_layers.active.data
    rng = np.random.default_rng(5)
    reihen = {"honig": (1 - 1960 / 2048, 1 - 1920 / 2048), "bambus": (1 - 2024 / 2048, 1 - 1992 / 2048)}      # REIHEN in build_zugang.py
    zahl = [0, 0]
    for p in me.polygons:
        if p.material_index != zugang:
            continue
        us, vs = [uv[l].uv.x for l in p.loop_indices], [uv[l].uv.y for l in p.loop_indices]
        v = sum(vs) / len(vs)
        art = next((n for n, (a, b) in reihen.items() if a <= v <= b and max(us) - min(us) > .02), None)
        P = [me.vertices[me.loops[l].vertex_index].co for l in p.loop_indices]
        if art == "bambus":
            # wand() in build_zugang.py baut je Rohr vier Flächen: vorne links, vorne rechts, hinten links, hinten rechts; die Mitte steht vor
            if zahl[0] % 4 == 0:
                k, dz = int(rng.integers(ROHRE)), rng.random()
            x0, x1 = min(q.x for q in P), max(q.x for q in P)
            for l, q in zip(p.loop_indices, P):
                uv[l].uv = ((k + (q.x - x0) / (x1 - x0) * .5 + .5 * (zahl[0] % 2)) / ROHRE, q.z / 2.56 + dz)
            p.material_index = neu
            zahl[0] += 1
        elif art == "honig":
            # eine Diele = 0,148 m = ein Achtel des Bilds (Felder 0..4), 3,6 m je Bildhöhe; wie platten() in build_bretter.py
            nz = abs(p.normal.z) > .5
            laengs = [q.x if abs(p.normal.x) < .5 else q.y for q in P]
            quer = [q.y if nz else q.z for q in P]
            m0, k, dv = min(quer), int(rng.integers(5)), rng.random()
            b = max(max(quer) - m0, 1e-4)
            for l, a, c in zip(p.loop_indices, laengs, quer):
                uv[l].uv = ((k + .06 + .88 * min(1, b / .148) * (c - m0) / b) / 8, a / 3.6 + dv)
            p.material_index = riffel
            zahl[1] += 1
    me.update()
    return zahl


def auf_master(ordner):
    """Altes Holz auf allen Objekten durch das gemeinsame ersetzen. Lage und Form bleiben, nur breite Flächen werden in Bretter geteilt."""
    neu = material(ordner)
    material(ordner, WAND, "_wand")
    fertige = set()
    for ob in sorted(bpy.data.objects, key=lambda o: (o.name.startswith("Vorlage_"), o.name)):
        if ob.type != "MESH" or ob.data.name in fertige:
            continue
        for m in [s.material.name for s in ob.material_slots if s.material]:
            if m.split(".")[0] in ALTES:
                legen(ob, m, neu, ALTES[m.split(".")[0]])
                fertige.add(ob.data.name)
    print("SHOP Balken grau", shop_grau(), "DUSCHE Rohrflächen, Dielen", dusche(ordner))
    return fertige


if __name__ == "__main__" and "--" in sys.argv:
    a = sys.argv[sys.argv.index("--") + 1:]
    if a[0] == "bilder":
        for look in (NAME, ALT):
            if len(a) < 3 or look.endswith(a[2]):
                speichern(os.path.abspath(a[1]), look == ALT)
