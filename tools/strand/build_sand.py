# Texturen für den Strandboden nach den Fotos und Vorlagen des Nutzers (Dezember 2026), nahtlos kachelbar, alles gerechnet:
#   assets/geo/sand.jpg         normaler Sand: verwehte Mulden, dazwischen einzelne frische Abdrücke
#   assets/geo/sand_tritt.jpg   tief zertreten: Schuhe mit verschiedenen Sohlen und nackte Füße, scharf gedrückt
#   assets/buildings/relief/sand_hoehe.png   Höhe dazu (r = sand, g = sand_tritt; 0..1 = -HUB/2..HUB/2) für die Tiefe im Strand-Modus
#   assets/buildings/relief/sand_korn.png    einzelne Körner aus der Nähe (Kachel 0,4 m); relief/ gibt es nur am Desktop
#   assets/geo/spuren.png       Streifen für die Spur-Netze (BeachWalk): Autoreifen | Fahrradreifen | Fußabdruck
# Rot/Grün = Neigung (Normale quer/hoch, 0,5 = eben), Blau = Helligkeit (0,5 = neutral), Alpha (nur spuren) = hier ist der
# Sand glatt gedrückt. Farbe und Kachelgrößen stehen in shaders/terrain.gdshaderinc und tools/strand/boden.py (Blender).
#   blender -b --factory-startup --python tools/strand/build_sand.py -- assets/geo [VORSCHAU-ORDNER]
import os
import sys
from concurrent.futures import ThreadPoolExecutor

import bpy
import numpy as np

N = 2048
ARGS = sys.argv[sys.argv.index("--") + 1:]
ZIEL = os.path.abspath(ARGS[0])
NAH = os.path.join(ZIEL, "..", "buildings", "relief")
VORSCHAU = ARGS[1] if len(ARGS) > 1 else ""
HUB = 0.16                  # m, Höhenbereich in sand_hoehe.png (gleich in terrain.gdshaderinc)
BOESCHUNG = 0.72            # steiler bleibt loser Sand nicht stehen (Tangens, ca. 36 Grad)


def welle(rng, n, m, von, bis):
    """Rauschen mit Wellenlängen von..bis in m, durch die FFT automatisch nahtlos."""
    fx = np.fft.fftfreq(n, m / n)
    f = np.hypot(*np.meshgrid(fx, fx))
    w = np.exp(-(np.log(np.maximum(f, 1e-6) * np.sqrt(von * bis)) / np.log(bis / von)) ** 2 * 2.0)
    w[0, 0] = 0
    a = np.fft.ifft2(np.fft.fft2(rng.standard_normal((n, n))) * w).real
    return a / a.std()


def glatt(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def speichern(p, name, qualitaet=93, ordner=None):
    h, w = p.shape[:2]
    voll = np.ones((h, w, 4), np.float32)
    voll[..., :p.shape[2]] = np.clip(p, 0, 1)
    im = bpy.data.images.new(name, w, h, alpha=p.shape[2] == 4)
    im.colorspace_settings.name = "Non-Color"
    im.alpha_mode = "CHANNEL_PACKED"
    im.pixels.foreach_set(voll.ravel())
    im.filepath_raw = os.path.join(ordner or ZIEL, name)
    im.file_format = "PNG" if name.endswith("png") else "JPEG"
    im.save(quality=qualitaet) if name.endswith("jpg") else im.save()


def neigung(hoehe, d):
    return (np.roll(hoehe, -1, 1) - np.roll(hoehe, 1, 1)) / (2 * d), (np.roll(hoehe, -1, 0) - np.roll(hoehe, 1, 0)) / (2 * d)


def weich(a, m, r):
    """Weichzeichnen, r = Streuung in m"""
    fx = np.fft.fftfreq(len(a), m / len(a))
    f2 = np.add.outer(fx ** 2, fx ** 2)
    return np.fft.ifft2(np.fft.fft2(a) * np.exp(-2 * (np.pi * r) ** 2 * f2)).real


# ---- Abdrücke: a = längs in m (Spitze +), b = quer (Innenseite +). Ergebnis: Abstand zum Umriss in m (innen negativ), Relief der Sohle in m
def umriss_schuh(a, b, lang, breit):
    q = a / lang                                               # -1 Ferse .. 1 Spitze
    mitte = 0.007 * np.sin(q * 2.0) + 0.004 * q
    w = breit * (0.80 + 0.21 * glatt(q, -0.25, 0.4) - 0.10 * np.exp(-((q + 0.15) / 0.28) ** 2))
    r = (np.abs(q) ** 2.7 + np.abs((b - mitte) / w) ** 2.7) ** (1 / 2.7)
    return (r - 1) * np.where(r < 1, breit, breit + (lang - breit) * np.clip(np.abs(q) - 0.7, 0, 1) * 0.6)


def kante(x, k=3.0):
    return np.tanh(np.sin(x) * k)


def profil(art, a, b, s):
    """Sohlenprofil, etwa -1..1"""
    if art == "zickzack":                                      # Sneaker: Fischgrät
        p = kante(2 * np.pi * (a / 0.013 + np.abs(np.mod(b / 0.026, 2) - 1) * 0.9))
    elif art == "wellen":                                      # Laufschuh: Wellen quer
        p = kante(2 * np.pi * (a + 0.005 * np.sin(b * 190)) / 0.015)
    elif art == "stollen":                                     # Wanderschuh: Blöcke am Rand, Rauten in der Mitte
        rand = np.where(np.abs(b) > 0.024, np.sin(2 * np.pi * (a / 0.027 + np.sign(b) * 0.25)), np.sin(2 * np.pi * (a + b) / 0.03) * np.sin(2 * np.pi * (a - b) / 0.03) * 2.0)
        p = np.tanh(rand * 3.5) * 1.5
    elif art == "noppen":                                      # Turnschuh: runde Noppen
        p = np.tanh((np.sin(2 * np.pi * a / 0.016) * np.sin(2 * np.pi * b / 0.016) - 0.25) * 5)
    elif art == "rillen":                                      # Badelatsche: feine Rillen längs, Querbalken am Gelenk
        p = np.where(np.abs(a + 0.02) < 0.022, kante(2 * np.pi * a / 0.011), kante(2 * np.pi * b / 0.010) * 0.8)
    else:                                                      # glatt
        return np.zeros_like(a)
    gelenk = 1 - 0.75 * np.exp(-((a + 0.03) / 0.022) ** 2) * (art not in ("rillen", "wellen"))
    return p * gelenk * glatt(-s, 0.003, 0.007)


ZEHEN = ((0.030, 0.108, 0.0135, 0.017), (0.008, 0.119, 0.0090, 0.0125), (-0.009, 0.114, 0.0082, 0.0115), (-0.024, 0.104, 0.0078, 0.0105), (-0.037, 0.090, 0.0078, 0.0100))


def nackt(a, b):
    """nackter Fuß: Abstand zum Umriss und Relief (Ballen und Ferse tief, Fußgewölbe hoch)"""
    def ell(x, y, rx, ry):
        e = np.hypot((b - x) / rx, (a - y) / ry)
        return (e - 1) * min(rx, ry)

    def smin(x, y, k):
        q = np.clip(0.5 + 0.5 * (y - x) / k, 0, 1)
        return y + (x - y) * q - k * q * (1 - q)
    s = smin(ell(0.0, -0.095, 0.030, 0.036), ell(-0.013, -0.025, 0.021, 0.070), 0.014)
    s = smin(s, ell(0.002, 0.050, 0.043, 0.034), 0.014)
    s = smin(s, ell(0.020, 0.062, 0.027, 0.028), 0.008)
    zehen = np.min([ell(x, y, rx, ry) for x, y, rx, ry in ZEHEN], 0)
    steg = 0.013 * glatt(zehen, -0.004, 0.002) * glatt(s, -0.003, 0.004) * glatt(a, 0.060, 0.080)      # Sand zwischen Ballen und Zehen bleibt stehen
    s = np.minimum(s, zehen)
    relief = -0.006 * np.exp(-((a + 0.095) / 0.03) ** 2) - 0.005 * np.exp(-((a - 0.055) / 0.028) ** 2) + 0.006 * np.exp(-((a + 0.015) / 0.035) ** 2)
    return s, relief + steg


SOHLEN = ("zickzack", "wellen", "stollen", "noppen", "rillen", "glatt")


def sand(name, m, seed, stufen, faltig, faktor):
    """m = Kachel in Metern; stufen = [(Anzahl, Tiefe, danach verweht in m, Schärfe des Profils)] von alt nach frisch;
    faltig = Höhe der zusammengeschobenen Buckel; faktor = Neigung je Farbwert"""
    rng = np.random.default_rng(seed)
    d = m / N
    fein = welle(rng, N, m, 0.008, 0.03)                       # Umrisse bröckeln
    grob = welle(rng, N, m, 0.04, 0.12)
    h = 0.010 * welle(rng, N, m, 0.45, 1.3) + 0.0025 * welle(rng, N, m, 0.1, 0.25)
    krumen = np.zeros((N, N))
    k = int(0.30 / d)
    gy, gx = np.mgrid[-k:k + 1, -k:k + 1] * d
    kreis = 1 - glatt(np.hypot(gx, gy), 0.26, 0.30)
    for nr, (anzahl, tief, verweht, scharf) in enumerate(stufen):
        # möglichst gleichmäßig verteilt: der beste von mehreren Zufallsorten (sonst Haufen und Lücken)
        orte = []
        for i in range(anzahl):
            wahl = rng.uniform(0, m, (6, 2))
            if orte:
                o = np.array(orte)
                ab = np.abs(wahl[:, None] - o[None])
                orte.append(wahl[np.argmax(np.hypot(*np.moveaxis(np.minimum(ab, m - ab), -1, 0)).min(1))])
            else:
                orte.append(wahl[0])
        for i, (oy, ox) in enumerate(orte):
            cy, cx = int(oy / d) % N, int(ox / d) % N
            iy, ix = np.ix_((np.arange(-k, k + 1) + cy) % N, (np.arange(-k, k + 1) + cx) % N)
            w = rng.uniform(0, 2 * np.pi)
            g = rng.uniform(0.88, 1.06)                        # Schuhgröße
            a = (gx * np.cos(w) + gy * np.sin(w)) / g
            b = (-gx * np.sin(w) + gy * np.cos(w)) / g * rng.choice([-1, 1])
            t = tief * rng.uniform(0.6, 1.1)
            if rng.random() < 0.36:
                s, relief = nackt(a, b)
                t *= 0.85
            else:
                s = umriss_schuh(a, b, rng.uniform(0.138, 0.152), rng.uniform(0.049, 0.056))
                relief = 0.0030 * scharf * profil(SOHLEN[rng.integers(len(SOHLEN))], a, b, s)
            s = s * g + (0.0008 * np.exp(-(s / 0.006) ** 2) + 0.0002) * fein[iy, ix] + 0.0022 * grob[iy, ix]
            alt = h[iy, ix]
            innen = s < 0.03
            grund = np.median(alt[innen][::7])
            kipp = rng.uniform(-0.05, 0.05) * a + rng.uniform(-0.09, 0.09) * b          # nie ganz gerade aufgesetzt
            boden = grund - t + kipp - 0.05 * np.abs(a) * t / 0.03 + relief
            # Rand: loser Sand rutscht bis zur Böschung nach; wo die Böschung die alte Fläche trifft, bleibt eine Kante stehen
            hang = boden + np.maximum(s, 0) * BOESCHUNG * rng.uniform(0.8, 1.15)
            weichheit = 0.0035
            q = np.clip(0.5 + 0.5 * (alt - hang) / weichheit, 0, 1)
            neu = alt + (hang - alt) * q - weichheit * q * (1 - q)
            drin = 1 - glatt(s, -0.004, 0.001)                 # unter der Sohle auch auffüllen (flach gedrückt)
            neu = neu * (1 - drin) + boden * drin
            # Aufwurf: der verdrängte Sand, hinten und an einer Seite mehr
            aus = s - t / BOESCHUNG
            seite = 0.75 + 0.45 * np.clip(-a / 0.13 * rng.uniform(0.2, 1) + b / 0.05 * rng.uniform(-0.6, 0.6), -1, 1)
            wulst = np.where(aus < 0.006, np.exp(-((aus - 0.006) / 0.009) ** 2), np.exp(-((aus - 0.006) / 0.026) ** 2)) * seite * (1 + 0.22 * grob[iy, ix])
            neu += 0.30 * t * np.maximum(wulst, 0) * kreis
            h[iy, ix] = alt + (neu - alt) * kreis
            krumen[iy, ix] = krumen[iy, ix] * (1 - drin) + scharf * np.maximum(wulst, 0) * kreis * (1 - drin) * 0.8
        if verweht:
            h = weich(h, m, verweht)
            krumen *= 0.3
        if nr == len(stufen) - 2 and faltig:
            # zusammengeschobener Sand zwischen den Tritten: kleine Buckel, nur stellenweise
            h += faltig * np.tanh(welle(rng, N, m, 0.035, 0.09)) * glatt(welle(rng, N, m, 0.3, 0.7), 0.0, 1.0)
    # Brocken auf den Rändern, dann die körnige Oberfläche
    kl = np.maximum(welle(rng, N, m, 0.010, 0.026) - 0.7, 0)
    h += 0.0030 * np.minimum(kl, 1.4) * np.clip(krumen, 0, 1.2)
    h += 0.00022 * welle(rng, N, m, 0.005, 0.012) + 0.0005 * fein
    h -= h.mean()
    nx, ny = neigung(h, d)
    # Helligkeit aus der Höhe (Umgebungslicht): Mulden dunkel, Kanten hell, in vier Größen
    form = sum(g * np.tanh((h - weich(h, m, r)) / s) for r, s, g in ((0.12, 0.030, 0.07), (0.035, 0.012, 0.06), (0.010, 0.003, 0.075), (0.003, 0.0009, 0.055)))
    hell = 0.022 * welle(rng, N, m, 0.004, 0.009) + 0.03 * welle(rng, N, m, 0.35, 1.0) + form
    # Kleinkram: dunkle Steinchen, Rinde, ein paar helle Kiesel
    for i in range(int(7 * m * m)):
        cy, cx = rng.integers(0, N, 2)
        r0, r1, w = rng.uniform(0.003, 0.009), rng.uniform(0.002, 0.005), rng.uniform(0, np.pi)
        q = int(0.016 / d)
        yy, xx = np.mgrid[-q:q + 1, -q:q + 1] * d
        e = np.hypot((xx * np.cos(w) + yy * np.sin(w)) / r0, (-xx * np.sin(w) + yy * np.cos(w)) / r1)
        iy, ix = np.ix_((np.arange(-q, q + 1) + cy) % N, (np.arange(-q, q + 1) + cx) % N)
        f = 1 - glatt(e, 0.7, 1.3)
        hell[iy, ix] = hell[iy, ix] * (1 - f) + f * (rng.uniform(-0.42, -0.22) if rng.random() < 0.8 else 0.3)
    bild, vor = np.stack([0.5 - nx * faktor, 0.5 - ny * faktor, 0.5 + hell], -1), None
    print("SAND", name, "Neigung %.2f" % np.hypot(nx, ny).std(), "abgeschnitten %.4f" % (np.maximum(abs(nx), abs(ny)) * faktor > 0.5).mean(),
          "hell %.3f" % hell.std(), "Höhe %.3f .. %.3f" % (h.min(), h.max()))
    if VORSCHAU:                                               # schräges Licht wie in der Vorlage
        l = np.array([-0.62, 0.55, 0.56])
        li = np.maximum((-nx * l[0] - ny * l[1] + l[2]) / np.sqrt(1 + nx ** 2 + ny ** 2), 0) + 0.25
        vor = np.stack([li * (0.6 + 0.8 * (0.5 + hell)) * c for c in (0.80, 0.70, 0.52)], -1)
    return name, h, bild, vor


BILDER = (("sand.jpg", 4.0, 7, [(80, 0.026, 0.020, 0), (45, 0.028, 0.012, 0), (20, 0.028, 0.006, 0.5), (9, 0.022, 0, 1.0)], 0.002, 0.5),
          ("sand_tritt.jpg", 5.2, 11, [(260, 0.045, 0.012, 0), (150, 0.042, 0.0045, 0.6), (120, 0.036, 0, 1.0)], 0.0035, 0.35))
with ThreadPoolExecutor() as pool:                             # rechnen nebeneinander, speichern (bpy) nacheinander
    fertig = list(pool.map(lambda p: sand(*p), BILDER))
for name, _, bild, vor in fertig:
    speichern(bild, name)
    if vor is not None:
        speichern(vor, "vorschau_" + name, ordner=VORSCHAU)
h_sand, h_tritt = fertig[0][1], fertig[1][1]
halb = lambda h: h.reshape(N // 2, 2, N // 2, 2).mean((1, 3))
speichern(np.stack([0.5 + halb(h_sand) / HUB, 0.5 + halb(h_tritt) / HUB, np.zeros((N // 2, N // 2))], -1), "sand_hoehe.png", ordner=NAH)

# ---- Körner: Kachel 0,4 m, viele kleine Kuppen verschiedener Größe und Farbe (Quarz hell, einzelne dunkle)
rng = np.random.default_rng(5)
K, KM = 512, 0.4
hk = 0.55 * welle(rng, K, KM, 0.0018, 0.0035) + 0.45 * welle(rng, K, KM, 0.004, 0.009)
nx, ny = neigung(hk * 0.00035, KM / K)
fk = 0.10 * np.tanh(hk) + 0.035 * welle(rng, K, KM, 0.0016, 0.003)
punkte = welle(rng, K, KM, 0.0016, 0.0032)
fk -= 0.30 * glatt(punkte, 2.5, 3.1)                           # dunkle Körner
fk += 0.26 * glatt(-punkte, 2.7, 3.2)                          # helle
speichern(np.stack([0.5 - nx * 0.5, 0.5 - ny * 0.5, 0.5 + fk - fk.mean()], -1), "sand_korn.png", ordner=NAH)
print("KORN Neigung %.2f" % np.hypot(nx, ny).std())
# ---- Streifen: links Autoreifen (0,5 m breit, 1 m lang), dann Fahrrad (0,16 m, 0,5 m lang), rechts Fußabdruck (0,2 x 0,4 m, rechter Fuß)
rng = np.random.default_rng(3)
H = 512
bild = np.zeros((H, 512, 4))
rausch = welle(rng, 512, 1.0, 0.03, 0.12)


def feld(x0, x1, breite, laenge, hoehe_f, dreh=True):
    w = x1 - x0
    x = ((np.arange(w) + 0.5) / w - 0.5) * breite
    y = (np.arange(H) + 0.5) / H * laenge
    yy, xx = np.meshgrid(y, x, indexing="ij")
    h, platt, hell = hoehe_f(xx, yy, rausch[:, x0:x1])
    nx = np.gradient(h, breite / w, axis=1)
    ny = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / (2 * laenge / H)
    aus = glatt(breite / 2 - np.abs(xx), 0.0, breite * 0.07)      # am Rand genau eben: das Netz geht unsichtbar in den Boden über
    if not dreh:
        aus = aus * glatt(np.minimum(yy, laenge - yy), 0.0, laenge * 0.05)
    bild[:, x0:x1] = np.stack([0.5 - nx * 0.35 * aus, 0.5 - ny * 0.35 * aus, 0.5 + hell * aus, platt * aus], -1)


def auto(x, y, r):
    ax = np.abs(x)
    spur = 1 - glatt(ax, 0.10, 0.135)
    h = -0.016 * spur + 0.013 * np.exp(-((ax - 0.155) / 0.028) ** 2) * (1 + 0.35 * r)
    # Stollenprofil: schräge Blöcke außen (gegenläufig), Zickzack-Rillen in der Mitte
    p = y / 0.05
    aussen = np.sin(2 * np.pi * (p + ax * 9)) * glatt(ax, 0.045, 0.055) * (1 - glatt(ax, 0.105, 0.118))
    innen = np.sin(2 * np.pi * (p * 0.5 + np.abs(np.mod(x / 0.04, 2) - 1) * 0.5)) * (1 - glatt(ax, 0.038, 0.046))
    prof = np.tanh((aussen + innen) * 2.2) * (0.75 + 0.25 * np.clip(r, -1, 1))
    h += 0.0042 * prof * spur - 0.004 * np.exp(-((ax - 0.05) / 0.006) ** 2) * spur
    return h, spur, 0.05 * prof * spur - 0.04 * spur + 0.05 * np.exp(-((ax - 0.155) / 0.03) ** 2)


def fahrrad(x, y, r):
    ax = np.abs(x)
    spur = 1 - glatt(ax, 0.018, 0.03)
    p = y / 0.025
    prof = np.tanh(2 * np.sin(2 * np.pi * (p + ax * 22))) * (0.75 + 0.25 * np.clip(r, -1, 1))
    h = -0.014 * spur + 0.007 * np.exp(-((ax - 0.04) / 0.011) ** 2) * (1 + 0.4 * r) + 0.0022 * prof * spur
    return h, spur, 0.05 * prof * spur - 0.09 * spur + 0.06 * np.exp(-((ax - 0.04) / 0.012) ** 2)


def fuss(x, y, r):
    """nackter Fuß (die Figur im Strand-Modus läuft barfuß): Ferse, Außenkante, Ballen, fünf Zehen"""
    a = y - 0.19
    tief = np.zeros_like(x)
    for cx, cy, rx, ry, t in ((0.0, -0.085, 0.031, 0.038, 1.0), (0.012, -0.02, 0.021, 0.055, 0.6), (0.0, 0.045, 0.043, 0.034, 1.0),
                              (-0.028, 0.107, 0.014, 0.018, 0.9), (-0.005, 0.113, 0.009, 0.012, 0.75), (0.013, 0.107, 0.008, 0.011, 0.7),
                              (0.028, 0.097, 0.008, 0.010, 0.65), (0.041, 0.083, 0.008, 0.010, 0.6)):
        e = np.hypot((x - cx) / rx, (a - cy) / ry) + 0.05 * r
        tief = np.maximum(tief, t * (1 - glatt(e, 0.6, 1.2)))
    e = np.hypot(x / 0.05, (a - 0.005) / 0.135) + 0.05 * r
    wulst = np.exp(-((e - 1.22) / 0.14) ** 2) * (1 + 0.4 * r)
    return -0.02 * tief + 0.007 * wulst, np.maximum(tief, 0.5 * (1 - glatt(e, 0.9, 1.2))), -0.14 * tief + 0.06 * wulst


feld(0, 256, 0.5, 1.0, auto)
feld(256, 384, 0.16, 0.5, fahrrad)
feld(384, 512, 0.2, 0.4, fuss, False)
speichern(bild, "spuren.png")
print("SPUREN geschrieben")
