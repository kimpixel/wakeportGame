# Relief und Rauheit für Holz, Beton, Masten und Palmenstämme am Strand, abgeleitet aus den vorhandenen Farbbildern:
#   assets/buildings/relief/NAME_relief.jpg  Normalen (OpenGL, Grün nach oben)
#   assets/buildings/relief/NAME_rau.jpg     Rauheit (0 glatt, 1 matt)
#   assets/buildings/relief/NAME_hoehe.jpg   nur Shop-Wand: Höhe (hell = vordere Bretter), im Spiel als Heightmap mit Parallaxe
#   assets/buildings/relief/beton_fein_*.jpg Poren für Beton und Steine, kachelt auf 1 m (Lage in der Welt, keine UV)
# Dunkel = tief (Fugen, Maserung, Risse), dazu feine Fasern in Holzrichtung, weil die Farbbilder grob sind. Die Farben bleiben, wie
# sie sind. Zugeschaltet werden die Karten nur im Strand-Modus am Desktop (BeachProps.set_relief); im Web-Paket fehlen sie.
# NAME = Dateiname des Farbbilds. Nach einer Änderung an einem Farbbild erneut ausführen, danach --import:
#   blender -b --factory-startup --python tools/strand/build_relief.py -- assets/buildings [TEIL_DES_NAMENS ...]   (ohne = alle)
# Eigene Karten, nicht von hier: Ankerblock T2 (build_ankerblock.py)
import math
import os
import sys

import bpy
import numpy as np

ARGUMENTE = sys.argv[sys.argv.index("--") + 1:]
QUELLE = os.path.abspath(ARGUMENTE[0])     # Blender speichert relative Pfade sonst woanders
ZIEL = os.path.join(QUELLE, "relief")

# Felder je Bild: (x0, y0, x1, y1) in Pixeln des Farbbilds von oben links, Art. Was in keinem Feld liegt, bleibt glatt
# (Schilder, Farbpalette, Blätter). Spätere Felder überschreiben frühere.
# holz_h/holz_v = Faserrichtung waagrecht/senkrecht, lack = gestrichenes Holz, metall, beton, rinde, ("glatt", Rauheit)
ALLES = (0, 0, 1 << 20, 1 << 20)
BILDER = {
    "strand_gebaeude_shop_dielen.jpg": [(ALLES, "holz_v")],
    "strand_gebaeude_shop_riffel.jpg": [(ALLES, "holz_v")],
    "strand_gebaeude_shop_wand.jpg": [(ALLES, "holz_v")],
    "strand_gebaeude_Riffeldielen.jpg": [(ALLES, "holz_v")],
    "strand_gebaeude_shop_pflaster.jpg": [(ALLES, "beton")],
    "strand_gebaeude_Shop_Bretter_grau.jpg": [(ALLES, "holz_v")],
    "strand_gebaeude_Shop_Bretter_hell.jpg": [(ALLES, "holz_v")],
    "strand/holzsteg_strand_gebaeude_shop_dielen.jpg": [(ALLES, "holz_v")],
    "strand/starthaus_t2_strand_gebaeude_shop_dielen.jpg": [(ALLES, "holz_v")],
    "strand/holzsteg_Riffeldielen.png": [(ALLES, "holz_v")],
    "strand/holzstuhl_Holzstuhl_Holz.jpg": [(ALLES, "holz_h")],
    "strand/picknicktisch_Picknicktisch.jpg": [((0, 32, 256, 256), "lack")],
    "strand/flechtzaun_Flechtzaun.png": [(ALLES, "holz_h")],
    "strand/muelltonne_muelltonne.jpg": [((0, 0, 512, 257), "holz_h"), ((0, 266, 512, 440), "holz_v"), ((0, 440, 378, 512), "holz_h")],
    "strand/grillhuette_Grillhuette.png": [((0, 0, 512, 320), "holz_h"), ((0, 320, 512, 384), "rinde"), ((0, 384, 512, 448), "holz_v"),
                                           ((0, 448, 512, 480), "metall")],
    "strand/aussenbar_Aussenbar.png": [((0, 0, 512, 808), "holz_h"), ((0, 0, 512, 320), "lack"), ((0, 608, 512, 728), "lack"),
                                       ((0, 808, 512, 872), "rinde")],
    "strand/pipiboxen_Pipiboxen.png": [((0, 0, 512, 1002), "holz_h")],
    "strand/mast_mast_textur.jpg": [((0, 0, 128, 512), "metall"), ((128, 0, 304, 512), "holz_v"), ((304, 0, 384, 512), "beton"),
                                    ((384, 0, 416, 512), ("glatt", 0.45)), ((416, 0, 432, 512), "rinde"),
                                    ((432, 0, 448, 512), ("glatt", 0.6)), ((448, 0, 512, 384), "holz_v"),
                                    ((448, 384, 512, 512), ("glatt", 0.5))],
    "strand/palme_palme.png": [((0, 640, 640, 1024), "rinde")],
    "strand/schild_Schild_Brett.jpg": [(ALLES, "holz_h")],
    "strand/schild_schild_baden.jpg": [(ALLES, "holz_h"), ((0, 0, 90, 388), "holz_v"), ((934, 0, 1024, 388), "holz_v"),
                                       ((90, 90, 934, 298), ("glatt", 0.55))],
    "strand/schild_wegweiser_beidseitig.jpg": [(ALLES, "holz_h")],
}
# Art: Tiefe aus dem Farbbild, Tiefe der feinen Fasern, Rauheit oben, Rauheit in den Vertiefungen
ART = {
    "holz_h": (4.5, 0.42, 0.66, 0.97),
    "holz_v": (4.5, 0.42, 0.66, 0.97),
    "lack": (4.0, 0.2, 0.5, 0.92),
    "rinde": (3.5, 0.4, 0.8, 1.0),
    "metall": (0.8, 0.1, 0.42, 0.7),
    "beton": (2.5, 0.4, 0.86, 0.98),
}
WAND = "strand_gebaeude_shop_wand.jpg"      # glatte Fläche: der Versatz der vorderen und hinteren Bretter kommt nur von hier
GLATT = 0.85                      # Rauheit außerhalb der Felder (wie bisher)
MIN_BREITE = 1024                 # kleine Bilder werden dafür hochgerechnet, sonst wären die Fasern Klötze


def laden(pfad):
    im = bpy.data.images.load(pfad)
    w, h = im.size
    p = np.empty(w * h * im.channels, np.float32)
    im.pixels.foreach_get(p)
    return p.reshape(h, w, im.channels)[::-1, :, :3]


def speichern(p, name):
    h, w = p.shape[:2]
    voll = np.ones((h, w, 4), np.float32)
    voll[..., :3] = np.clip(p if p.ndim == 3 else p[..., None], 0, 1)
    im = bpy.data.images.new(name, w, h)
    im.colorspace_settings.name = "Non-Color"
    im.pixels.foreach_set(voll[::-1].ravel())
    im.filepath_raw = os.path.join(ZIEL, name)
    im.file_format = "JPEG"
    im.save(quality=92)
    # Import: mit Mipmaps und im Grafikspeicher gepackt (Godot ergänzt den Rest)
    imp = os.path.join(ZIEL, name + ".import")
    if not os.path.exists(imp):
        with open(imp, "w", newline="\n") as f:
            f.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=false\n'
                    f'compress/normal_map={1 if name.endswith("relief.jpg") else 2}\nmipmaps/generate=true\ndetect_3d/compress_to=0\n')


def weich(a, rx, ry):
    """Gauß-Filter über die FFT (kachelt)."""
    fy = np.fft.fftfreq(a.shape[0])[:, None]
    fx = np.fft.fftfreq(a.shape[1])[None]
    return np.fft.ifft2(np.fft.fft2(a) * np.exp(-2 * np.pi ** 2 * ((fx * rx) ** 2 + (fy * ry) ** 2))).real


def rauschen(rng, form, rx, ry):
    a = weich(rng.standard_normal(form), rx, ry)
    return a / a.std()


def normalen(gx, gy):
    """gx, gy = Steigung nach rechts und nach unten im Bild; Steilheit weich begrenzt."""
    l = np.hypot(gx, gy)
    k = np.tanh(l) / np.maximum(l, 1e-6)
    n = np.stack([-gx * k, gy * k, np.ones_like(gx)], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True) * 0.5 + 0.5


def steigung(h):
    return (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / 2, (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / 2


def bauen(datei, felder):
    rgb = laden(os.path.join(QUELLE, datei))
    f = max(1, -(-MIN_BREITE // rgb.shape[1]))
    hell = np.kron(rgb @ np.array([0.3, 0.59, 0.11]), np.ones((f, f)))
    # Logarithmus: dunkle Bretter bekommen genauso viel Relief wie helle
    hoehe = weich(np.log(hell + 0.06), 0.6 * f, 0.6 * f)
    gx, gy = steigung(hoehe)
    gx, gy = gx * f, gy * f
    tief = np.clip((weich(hoehe, 12 * f, 12 * f) - hoehe) * 2.2 + 0.35, 0, 1)
    rng = np.random.default_rng(7)
    faser = {
        "holz_h": rauschen(rng, hell.shape, 26, 0.8), "holz_v": rauschen(rng, hell.shape, 0.8, 26),
        "rinde": rauschen(rng, hell.shape, 1.5, 1.2), "metall": rauschen(rng, hell.shape, 5, 5), "beton": rauschen(rng, hell.shape, 1.3, 1.3),
    }
    faser["lack"] = faser["holz_h"]
    nx, ny, rau = np.zeros_like(hell), np.zeros_like(hell), np.full_like(hell, GLATT)
    for (x0, y0, x1, y1), art in felder:
        s = np.s_[y0 * f:y1 * f, x0 * f:x1 * f]
        if isinstance(art, tuple):
            nx[s], ny[s], rau[s] = 0, 0, art[1]
            continue
        a, b, oben, unten = ART[art]
        fx, fy = steigung(faser[art])
        nx[s] = gx[s] * a + fx[s] * b
        ny[s] = gy[s] * a + fy[s] * b
        rau[s] = oben + (unten - oben) * tief[s] + 0.02 * faser[art][s]
    name = os.path.splitext(os.path.basename(datei))[0]
    if datei == WAND:
        h = weich(wand_hoehe(hell.shape), 1.3, 0.01)
        nx += steigung(h)[0] * 7
        speichern(np.clip(0.04 + 0.92 * h + 0.03 * np.clip(faser["holz_v"], -1, 1), 0, 1), name + "_hoehe.jpg")
    speichern(normalen(nx, ny), name + "_relief.jpg")
    speichern(rau, name + "_rau.jpg")
    print("RELIEF", name, hell.shape[::-1], "mittlere Neigung %.2f" % np.hypot(nx, ny).mean())


def wand_hoehe(form):
    """1 = vorderes Brett, 0 = hinteres. Kanten wie kanten() in build_bretter.py, immer in beiden ändern."""
    h = np.zeros(form)
    for i in range(8):
        m, b = 128 + round(4 * math.sin(i * 2.4)), 73 + round(4 * math.sin(i * 1.7 + 1))
        h[:, 256 * i + m - b:256 * i + m + b] = 1
    return h


def beton_fein(n=1024):
    """1 m Beton: körnige Haut, flache Dellen, Luftblasen."""
    rng = np.random.default_rng(3)
    h = 0.5 * rauschen(rng, (n, n), 1.2, 1.2) + 1.5 * rauschen(rng, (n, n), 5, 5) + 5.0 * rauschen(rng, (n, n), 22, 22)
    loch = np.zeros((n, n))
    yy, xx = np.mgrid[-16:17, -16:17]
    for _ in range(420):
        r = min(1.6 + rng.exponential(1.8), 9.0)
        y, x = rng.integers(0, n, 2)
        d = np.hypot(xx, yy * rng.uniform(0.75, 1.3)) / r
        ix = np.ix_((yy[:, 0] + y) % n, (xx[0] + x) % n)
        loch[ix] = np.maximum(loch[ix], np.clip(1.25 - d, 0, 1) * min(r, 5.0) / 5.0)
    loch = weich(loch, 0.7, 0.7)
    gx, gy = steigung(h * 0.35 - loch * 6.0)
    speichern(normalen(gx, gy), "beton_fein_relief.jpg")
    korn = rauschen(rng, (n, n), 1.0, 1.0) * 0.025 + rauschen(rng, (n, n), 9, 9) * 0.03
    speichern(np.clip(0.93 + korn - loch * 0.45, 0, 1), "beton_fein_farbe.jpg")


os.makedirs(ZIEL, exist_ok=True)
NUR = ARGUMENTE[1:]
for datei, felder in BILDER.items():
    if not NUR or any(n in datei for n in NUR):
        bauen(datei, felder)
if not NUR:
    beton_fein()
