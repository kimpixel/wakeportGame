# Stoffkarten für Handtücher und Kleidung am Strand (selbst gerechnet, keine fremden Bilder):
#   assets/buildings/relief/stoff_frottee.png   Frottee-Schlingen, Kachel 0,25 m
#   assets/buildings/relief/stoff_trikot.png    Maschen (T-Shirt, Hoodie), Kachel 0,2 m
#   assets/buildings/relief/stoff_gewebe.png    Leinwandbindung (Shorts, Hosen), Kachel 0,2 m
# Rot/Grün = Steigung nach rechts/unten (0,5 = eben, Bereich ±2), Blau = Höhe (dunkel = tief, für Schatten zwischen den Fäden).
# Benutzt von scripts/fabric.gd, nur im Strand-Modus am Desktop. Neu bauen, danach --import:
#   blender -b --factory-startup --python tools/strand/build_stoff.py -- assets/buildings/relief
import os
import sys

import bpy
import numpy as np

ZIEL = os.path.abspath(sys.argv[-1])
N = 1024


def weich(a, rx, ry):
    f = np.fft.fftfreq(N)
    return np.fft.ifft2(np.fft.fft2(a) * np.exp(-2 * np.pi ** 2 * ((f[None] * rx) ** 2 + (f[:, None] * ry) ** 2))).real


def rauschen(rng, rx, ry):
    a = weich(rng.standard_normal((N, N)), rx, ry)
    return a / a.std()


def speichern(h, steil, name):
    """h = Höhe 0..1, steil = Höhe in Pixeln (wie tief das Relief wirkt)."""
    p = np.ones((N, N, 4), np.float32)
    p[..., 0] = 0.5 + (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / 2 * steil / 4
    p[..., 1] = 0.5 + (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / 2 * steil / 4
    p[..., 2] = h
    im = bpy.data.images.new(name, N, N)
    im.colorspace_settings.name = "Non-Color"
    im.pixels.foreach_set(np.clip(p, 0, 1)[::-1].ravel())
    im.filepath_raw = os.path.join(ZIEL, name + ".png")
    im.file_format = "PNG"
    im.save()
    with open(im.filepath_raw + ".import", "a+", newline="\n") as f:
        if f.tell() == 0:
            f.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=true\n'
                    'compress/normal_map=2\nmipmaps/generate=true\ndetect_3d/compress_to=0\n')
    print("STOFF", name, "Höhe im Mittel %.2f" % h.mean(), "Steigung %.2f" % np.abs(p[..., :2] * 4 - 2).mean())


def frottee():
    """Schlingen: kurze, gebogene Garnstücke, dicht an dicht in Reihen, jede etwas anders gekippt."""
    rng = np.random.default_rng(11)
    reihen = 112
    s = N / reihen
    gy, gx = np.mgrid[0:reihen, 0:reihen]
    x = ((gx + 0.5 * (gy % 2)) * s + rng.normal(0, 1.5, gx.shape)).ravel()
    y = (gy * s + rng.normal(0, 1.3, gx.shape)).ravel()
    strich = rauschen(rng, 60, 60)[y.astype(int) % N, x.astype(int) % N]       # Strichrichtung wechselt fleckweise
    w = 0.9 * strich + rng.normal(0, 0.55, x.size)
    lang, breit = rng.uniform(6.0, 9.0, x.size), rng.uniform(3.0, 4.2, x.size)
    hoch = rng.uniform(0.6, 1.0, x.size)
    h = np.zeros((N, N))
    ix, iy = np.floor(x).astype(int), np.floor(y).astype(int)
    for dy in range(-10, 11):
        for dx in range(-10, 11):
            px, py = ix + dx - x, iy + dy - y
            a = (px * np.sin(w) + py * np.cos(w)) / lang
            b = (px * np.cos(w) - py * np.sin(w)) / breit
            faden = 0.93 + 0.07 * np.sin((a * 3 + b) * 6.0)                    # gedrehtes Garn
            v = hoch * np.sqrt(np.clip(1 - a * a - b * b, 0, 1)) * faden * (1 - 0.25 * a)
            np.maximum.at(h, ((iy + dy) % N, (ix + dx) % N), v)
    h = weich(h, 0.6, 0.6) + 0.05 * rauschen(rng, 14, 14)
    speichern(np.clip(h, 0, 1), 5.5, "stoff_frottee")


def trikot():
    rng = np.random.default_rng(12)
    m = 128                       # Maschen je Kachel
    yy, xx = np.mgrid[0:N, 0:N] / N * m
    xx = xx + 0.10 * rauschen(rng, 9, 9)
    c = np.abs((xx % 1) * 2 - 1)
    h = np.sqrt(np.clip(1 - ((c - 0.5) * 2) ** 2, 0, 1)) * (0.72 + 0.28 * np.cos(2 * np.pi * (yy + c * 0.8)))
    garn = 0.10 * rauschen(rng, 40, 1.6) + 0.06 * rauschen(rng, 3, 3)          # ungleich dickes Garn: feine Querstreifen
    speichern(np.clip(0.75 * weich(h, 0.7, 0.7) + 0.12 + garn, 0, 1), 3.2, "stoff_trikot")


def gewebe():
    rng = np.random.default_rng(13)
    m = 128
    yy, xx = np.mgrid[0:N, 0:N] / N * m
    auf = np.cos(np.pi * (xx - 0.5)) * np.cos(np.pi * (yy - 0.5))              # welcher Faden oben liegt
    kette = np.sqrt(np.clip(1 - ((xx % 1) * 2 - 1) ** 2, 0, 1)) * (0.7 + 0.3 * np.sign(np.sin(np.pi * xx) * np.sin(np.pi * yy)))
    schuss = np.sqrt(np.clip(1 - ((yy % 1) * 2 - 1) ** 2, 0, 1)) * (0.7 - 0.3 * np.sign(np.sin(np.pi * xx) * np.sin(np.pi * yy)))
    h = np.maximum(kette, schuss) + 0.05 * auf
    garn = 0.07 * rauschen(rng, 45, 1.8) + 0.07 * rauschen(rng, 1.8, 45)
    speichern(np.clip(0.75 * weich(h, 0.8, 0.8) + 0.1 + garn, 0, 1), 3.0, "stoff_gewebe")


frottee()
trikot()
gewebe()
