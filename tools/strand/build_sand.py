# Texturen für den Strandboden nach den Fotos des Nutzers (Dezember 2026), nahtlos kachelbar:
#   assets/geo/sand.jpg        normaler Sand: überall leicht zertreten, verwehte Mulden, Steinchen und Blätter
#   assets/geo/sand_tritt.jpg  tief zertreten: frische Fußstapfen mit aufgeworfenem, gebrochenem Rand
#   assets/geo/spuren.png      Streifen für die Spur-Netze (BeachWalk): Autoreifen | Fahrradreifen | Fußabdruck
# Rot/Grün = Neigung (Normale quer/hoch, 0,5 = eben), Blau = Helligkeit (0,5 = neutral), Alpha (nur spuren) = hier ist der
# Sand glatt gedrückt. Farbe und Kachelgrößen stehen in shaders/terrain.gdshaderinc und tools/strand/boden.py (Blender).
#   blender -b --factory-startup --python tools/strand/build_sand.py -- assets/geo
import os
import sys

import bpy
import numpy as np

N = 1024
ZIEL = sys.argv[-1]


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


def sohle(a, b):
    """Schuhsohle: 0 in der Mitte, 1 am Rand, darüber außen (a = längs in m, Spitze vorne +, b = quer)"""
    breit = 0.046 + 0.009 * np.tanh((a - 0.02) / 0.04) - 0.011 * np.exp(-((a + 0.03) / 0.045) ** 2)
    mitte = 0.008 * np.sin(a * 14)
    return (np.abs(a / 0.148) ** 2.6 + np.abs((b - mitte) / breit) ** 2.6) ** (1 / 2.6)


def speichern(p, name, qualitaet=88):
    h, w = p.shape[:2]
    voll = np.ones((h, w, 4), np.float32)
    voll[..., :p.shape[2]] = np.clip(p, 0, 1)
    im = bpy.data.images.new(name, w, h, alpha=p.shape[2] == 4)
    im.colorspace_settings.name = "Non-Color"
    im.alpha_mode = "CHANNEL_PACKED"
    im.pixels.foreach_set(voll.ravel())
    im.filepath_raw = os.path.join(ZIEL, name)
    im.file_format = "PNG" if name.endswith("png") else "JPEG"
    im.save(quality=qualitaet) if name.endswith("jpg") else im.save()


def neigung(hoehe, d):
    return (np.roll(hoehe, -1, 1) - np.roll(hoehe, 1, 1)) / (2 * d), (np.roll(hoehe, -1, 0) - np.roll(hoehe, 1, 0)) / (2 * d)


def weich(rng_f, a, m, r):
    fx = np.fft.fftfreq(N, m / N)
    return np.fft.ifft2(np.fft.fft2(a) * np.exp(-(np.hypot(*np.meshgrid(fx, fx)) * r) ** 2 * 6)).real


def sand(name, m, seed, tritte, tief, frisch, krumen, faktor):
    """m = Kachel in Metern; frisch = Anteil scharfer Tritte (Rest verweht); krumen = aufgeworfene Brocken; faktor = Neigung je Farbwert"""
    rng = np.random.default_rng(seed)
    d = m / N
    bruch = welle(rng, N, m, 0.03, 0.12)                       # macht Umrisse unregelmäßig
    h = 0.009 * welle(rng, N, m, 0.4, 1.2) + 0.0016 * welle(rng, N, m, 0.08, 0.2)
    rand = np.zeros((N, N))
    k = int(0.42 / d)
    gy, gx = np.mgrid[-k:k + 1, -k:k + 1] * d
    fenster = 1 - glatt(np.hypot(gx, gy), 0.33, 0.42)
    for i in range(tritte):
        cy, cx = rng.integers(0, N, 2)
        iy, ix = np.ix_((np.arange(-k, k + 1) + cy) % N, (np.arange(-k, k + 1) + cx) % N)
        w = rng.uniform(0, 2 * np.pi)
        a, b = gx * np.cos(w) + gy * np.sin(w), -gx * np.sin(w) + gy * np.cos(w)
        neu = i > tritte * (1 - frisch)                        # die letzten sind frisch und liegen oben
        g = rng.uniform(0.85, 1.15)
        # loser Sand rutscht nach: aus der Sohle wird eine breite Mulde, nur frische Tritte zeigen noch den Schuh
        mulde = np.sqrt((a / 0.15) ** 2 + (b / rng.uniform(0.078, 0.11)) ** 2)
        r = (sohle(a, b * rng.choice([-1, 1])) * 0.3 + mulde * 0.7 if neu else mulde) / g + bruch[iy, ix] * 0.09
        r = np.maximum(r, 0)
        t = tief * (rng.uniform(0.7, 1.0) if neu else rng.uniform(0.4, 0.85))
        innen = (1 - glatt(r, 0.45, 1.12) if neu else np.exp(-(r / 0.85) ** 2.4)) * fenster
        boden = h[cy, cx] * 0.5 - t * (1 - 1.3 * a)            # vorne flacher, Ferse tiefer
        deck = 0.85 if neu else 0.7
        h[iy, ix] = h[iy, ix] * (1 - innen * deck) + boden * innen * deck
        wulst = np.exp(-((r - 1.38) / (0.24 if neu else 0.4)) ** 2) * (0.6 + 0.4 * np.clip(-a / 0.12, -1, 1)) * fenster
        h[iy, ix] += t * (0.4 if neu else 0.25) * wulst
        rand[iy, ix] = np.maximum(rand[iy, ix] * (1 - innen), wulst * (1.0 if neu else 0.15))
    # Brocken auf den Rändern: feuchter Sand bricht in Klumpen
    kl = np.maximum(welle(rng, N, m, 0.025, 0.06) - 0.5, 0) * np.clip(rand, 0, 1)
    h += krumen * 0.009 * np.minimum(kl, 1.5)
    h += 0.0004 * welle(rng, N, m, 0.012, 0.03)
    nx, ny = neigung(h, d)
    # Farbe aus der Höhe (wie in guten Materialien): Mulden dunkel, Kanten hell, in drei Größen
    form = sum(g * np.tanh((h - weich(rng, h, m, r)) / s) for r, s, g in ((0.35, 0.02, 0.11), (0.09, 0.008, 0.08), (0.025, 0.002, 0.035)))
    hell = 0.04 * welle(rng, N, m, 0.008, 0.02) + 0.035 * welle(rng, N, m, 0.35, 1.0) + form
    # Kleinkram: dunkle Steinchen, Rinde, Blätter, ein paar helle Kiesel
    for i in range(int(6 * m * m)):
        cy, cx = rng.integers(0, N, 2)
        r0, r1, w = rng.uniform(0.005, 0.012), rng.uniform(0.004, 0.007), rng.uniform(0, np.pi)
        q = 6
        yy, xx = np.mgrid[-q:q + 1, -q:q + 1] * d
        e = np.hypot((xx * np.cos(w) + yy * np.sin(w)) / r0, (-xx * np.sin(w) + yy * np.cos(w)) / r1)
        iy, ix = np.ix_((np.arange(-q, q + 1) + cy) % N, (np.arange(-q, q + 1) + cx) % N)
        f = 1 - glatt(e, 0.6, 1.4)
        hell[iy, ix] = hell[iy, ix] * (1 - f) + f * (rng.uniform(-0.45, -0.25) if rng.random() < 0.8 else 0.3)
    speichern(np.stack([0.5 - nx * faktor, 0.5 - ny * faktor, 0.5 + hell], -1), name)
    print("SAND", name, "Neigung %.2f" % np.hypot(nx, ny).std(), "abgeschnitten %.3f" % (np.hypot(nx, ny) * faktor > 0.5).mean(), "hell %.3f" % hell.std())


sand("sand.jpg", 4.0, 7, 480, 0.036, 0.09, 0.6, 0.5)
sand("sand_tritt.jpg", 5.2, 11, 620, 0.062, 0.45, 1.3, 0.35)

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
