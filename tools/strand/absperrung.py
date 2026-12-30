# Seil-Absperrung am Strand: Holzpfosten mit zwei gedrehten grünen Seilen, im Blender-Master (Collection Strand_Objekte/Neu_zaun).
# Lage der Pfosten aus zwei Schrägluftbildern des Nutzers (auf ca. 1 m genau, an T2-Hütte und T1-Lounge angepasst), Aussehen und
# Maße nach drei Nahfotos des Nutzers: Kantholz 9 x 9 cm mit rundem Kopf, Seil 4 cm dick aus drei Litzen, läuft durch Bohrungen.
#
# 1) Bilder:  blender -b --factory-startup --python tools/strand/absperrung.py -- bilder
#             (Farbbilder nach tools/strand/bilder, Relief und Rauheit nach assets/buildings/relief; keine fremden Bilder)
# 2) Master:  WAKEPORT_ROOT = Projektordner, Skript laden (__name__ nicht "__main__") und bauen() aufrufen, danach export_strand.ps1.
# Gibt es die Pfosten schon, bleiben sie, wo sie stehen: sie drehen sich nur in die Seilrichtung, und die Seile werden neu gespannt.
# Also Pfosten verschieben, bauen() noch einmal ausführen, speichern, exportieren.
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

HOEHE = 1.0            # Pfosten über dem Sand
TIEF = 0.35            # steckt so tief im Sand
DICKE = 0.09
KOPF = 0.034           # so viel höher ist die Mitte des runden Kopfs
FASE = 0.006
LOCH_R = 0.026
SEILE = (0.875, 0.70)  # Höhe der beiden Bohrungen
SEIL_R = 0.020
RILLE = 0.0046         # so tief liegt das Tal zwischen zwei Litzen
SCHLAG = 0.086         # m für eine ganze Drehung der drei Litzen
STUMMEL = 0.05         # so weit schaut das Seil am letzten Pfosten heraus
DURCHHANG = (0.035, 0.085)   # je Meter Abstand, je Feld verschieden

# Holzbild: 8 Streifen (2 Pfosten zu 4 Seiten) nebeneinander, darüber Hirnholz des Kopfs und Bohrung
HOLZ_PX = 2048
HOLZ_B, HOLZ_H = 8 * DICKE, 1.36      # m
SEITE_UNTEN, SEITE_H = -0.15, 1.15    # sichtbarer Teil des Pfostens; tiefer im Sand wiederholt sich die unterste Zeile
KOPF_V, BOHR_V = 1.155, 1.255         # m vom unteren Bildrand
SEIL_PX = (512, 1024)
SEIL_L = 4 * SCHLAG                   # m je Kachel
SCHILD = (0.21, 0.297, 0.003)         # A4
SCHILD_AN = "pfosten_04"              # genau einmal: links neben T1 (Blick zum See)
SCHILD_PX = 1024

# Abschnitte: Seil läuft innerhalb eines Abschnitts durch, dazwischen ist offen.
# (x, y) = Pfosten; (x, y, z) = Befestigung an einem Gebäude (kein Pfosten, z = Höhe des oberen Seils);
# (x, y, "name") = später ergänzter Pfosten mit festem Namen (die übrigen sind durchgezählt)
ABSCHNITTE = [
    [(42.0, 10.9), (37.4, 9.3)],                                                   # T1: vom Waldrand zur Holzbox
    [(29.55, 5.93, 4.92), (28.7, 2.3), (25.4, 1.2), (21.6, 0.2), (17.7, 0.1), (15.3, 0.0), (13.6, -0.1), (9.1, 1.0),
     (7.7, 0.6), (8.3, 3.3)],                                                      # Veranda T1 -> Böschung -> Weg zum Steg
    [(4.87, -1.18, "pfosten_20"), (4.83, -2.37, "pfosten_21"), (0.5, -2.45), (-2.65, -3.4), (-4.0, -5.8)],   # Treppe T2 -> außen um den Mast -> Ufer; davor bleibt der Weg zum weißen Steg offen
    [(-4.0, -13.2, "pfosten_17"), (-3.6, -15.0, "pfosten_18"), (-2.1, -16.7, "pfosten_19"), (-0.25, -17.6, 2.1)],            # hinter dem Durchgang bis zum Schuppen
]


def ordner(*teile):
    root = os.environ.get("WAKEPORT_ROOT") or os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    return os.path.join(root, *teile)


# ---------------------------------------------------------------- Bilder (im Hintergrund)

def weich(a, ry, rx):
    fy, fx = np.fft.fftfreq(a.shape[0])[:, None], np.fft.fftfreq(a.shape[1])[None]
    return np.fft.ifft2(np.fft.fft2(a) * np.exp(-2 * np.pi ** 2 * ((fx * rx) ** 2 + (fy * ry) ** 2))).real


def rauschen(rng, form, ry, rx):
    a = weich(rng.standard_normal(form), ry, rx)
    return a / a.std()


def speichern(p, pfad, farbe):
    """p mit Zeile 0 = unten"""
    h, w = p.shape[:2]
    voll = np.ones((h, w, 4), np.float32)
    voll[..., :3] = np.clip(p if p.ndim == 3 else p[..., None], 0, 1)
    im = bpy.data.images.new("aus", w, h)
    if not farbe:
        im.colorspace_settings.name = "Non-Color"
    im.pixels.foreach_set(voll.ravel())
    im.filepath_raw, im.file_format = pfad, "JPEG"
    im.save(quality=90)
    if not farbe and not os.path.exists(pfad + ".import"):
        with open(pfad + ".import", "w", newline="\n") as f:
            f.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=false\n'
                    f'compress/normal_map={1 if pfad.endswith("relief.jpg") else 2}\nmipmaps/generate=true\ndetect_3d/compress_to=0\n')
    print("BILD", os.path.basename(pfad), w, h, os.path.getsize(pfad) // 1024, "KB")


def normalbild(gx, gy, grenze=1.5):
    """Steigung (m je m) nach rechts und nach oben -> Normalen"""
    l = np.hypot(gx, gy)
    k = grenze * np.tanh(l / grenze) / np.maximum(l, 1e-6)
    z = np.stack([-gx * k, -gy * k, np.ones_like(gx)], -1)
    return z / np.linalg.norm(z, axis=-1, keepdims=True) * .5 + .5


def karten(name, farbe, relief, rau):
    speichern(farbe, ordner("tools", "strand", "bilder", name + ".jpg"), True)
    speichern(relief, ordner("assets", "buildings", "relief", "zaun_%s_relief.jpg" % name), False)
    speichern(rau, ordner("assets", "buildings", "relief", "zaun_%s_rau.jpg" % name), False)


# Zwei Pfosten aus einem gerechneten Stamm: Mitte des Baums (m, neben bzw. im Holz), Neigung, Grauanteil
STAEMME = (dict(mark=(.075, .030), schief=(.016, -.010), grau=.30), dict(mark=(-.018, -.060), schief=(-.012, .020), grau=.72))
SEITEN = ((1, 0), (0, 1), (-1, 0), (0, -1))    # Normalen; Streifen läuft von außen gesehen nach rechts


def holz():
    P = HOLZ_PX
    mx, my = P / HOLZ_B, P / HOLZ_H                           # Pixel je Meter
    farbe, hoch, rau = np.full((P, P, 3), .3), np.zeros((P, P)), np.full((P, P), .85)
    b = round(DICKE * mx)
    h_seite = round(SEITE_H * my)
    for s, st in enumerate(STAEMME):
        rng = np.random.default_rng(31 + s)
        jahr = np.cumsum(rng.uniform(.0018, .0042, 90))       # Breite der Jahresringe
        jton = rng.normal(0, 1, 91)
        zz = np.linspace(-1, 2, 300)
        kurve = [np.interp(zz, np.linspace(-1, 2, 12), rng.normal(0, .0035, 12)) for _ in range(2)]

        def ringe(x, y, z, stoer):
            mxp = st["mark"][0] + st["schief"][0] * z + np.interp(z, zz, kurve[0])
            myp = st["mark"][1] + st["schief"][1] * z + np.interp(z, zz, kurve[1])
            w = np.arctan2(y - myp, x - mxp)
            r = np.hypot(x - mxp, y - myp) * (1 + .03 * np.sin(2 * w + 1) + .015 * np.sin(5 * w)) + stoer
            i = np.clip(np.searchsorted(jahr, r), 1, 89)
            t = np.clip((r - jahr[i - 1]) / (jahr[i] - jahr[i - 1]), 0, 1)
            spaet = np.clip((t - .45) / .45, 0, 1) ** 1.6 * np.clip((1 - t) / .07, 0, 1)   # Spätholz: langsam dunkler, harte Kante
            return spaet * (1 + .15 * jton[i]), jton[i], w

        def ton(spaet, jt, grau, faser, fleck):
            warm = np.array((.60, .385, .215)) * (1 - .42 * spaet + .035 * jt)[..., None]
            alt = np.array((.47, .425, .37)) * (1 - .34 * spaet + .03 * jt)[..., None]
            g = np.clip(grau + .16 * fleck, 0, 1)[..., None]
            return (warm * (1 - g) + alt * g) * (1 + .07 * faser + .04 * fleck)[..., None]

        for k, n in enumerate(SEITEN):
            t = (np.arange(b) + .5) / b * DICKE - DICKE / 2
            z = ((np.arange(h_seite) + .5) / my + SEITE_UNTEN)[:, None]
            r = (-n[1], n[0])
            x, y = n[0] * DICKE / 2 + r[0] * t[None], n[1] * DICKE / 2 + r[1] * t[None]
            form = (h_seite, b)
            faser = rauschen(rng, form, 60, .8) * .6 + rauschen(rng, form, 22, .55) * .5
            fleck = rauschen(rng, form, 130, 30)
            stoer = rauschen(rng, form, 90, 20) * .0008 + rauschen(rng, form, 26, 3) * .00016
            ast = np.zeros(form)
            for _ in range(rng.integers(1, 3)):                # Äste: die Ringe laufen um sie herum
                ct, cz, g = rng.uniform(-.026, .026), rng.uniform(.06, .60), rng.uniform(.004, .0075)
                dt, dz = t[None] - ct, z - cz
                d = np.hypot(dt, dz / 1.35) / g
                stoer = stoer + np.sign(dt) * g * .9 * np.exp(-np.hypot(dt, dz / 4.5) / g / 1.4)
                ast = np.maximum(ast, np.clip(1.25 - d, 0, 1) ** .6 * (.8 + .2 * np.cos(d * 13)))
            spaet, jt, _ = ringe(x, y, z, stoer)
            riss = np.zeros(form)                              # Trockenrisse, laufen mit der Faser
            for _ in range(rng.integers(4, 8)):
                ct, cz, lang = rng.uniform(-.034, .034), rng.uniform(.0, .98), rng.uniform(.08, .42)
                weg = ct + np.interp(z[:, 0], np.linspace(-.15, 1, 24), np.cumsum(rng.normal(0, .0007, 24)))
                q = np.clip(1 - np.abs(z[:, 0] - cz) / (lang / 2), 0, 1)
                breit = rng.uniform(.0004, .0013) * q ** .6
                riss = np.maximum(riss, np.clip(1.25 - np.abs(t[None] - weg[:, None]) / np.maximum(breit, 1e-6)[:, None], 0, 1) * (q > 0)[:, None] * np.clip(q * 4, 0, 1)[:, None])
            haar = np.clip(rauschen(rng, form, 120, .7) - 2.2, 0, 1) * 1.3
            riss = np.clip(np.maximum(riss, haar), 0, 1)
            rand = np.clip(1 - (DICKE / 2 - np.abs(t[None])) / .010, 0, 1)
            grau = st["grau"] + .20 * np.clip((z - .75) / .25, 0, 1) + .12 * rand
            c = ton(spaet, jt, grau, faser, fleck)
            c = c * (1 - ast[..., None] * np.array((.50, .60, .66)))
            c = c * (1 - .62 * riss)[..., None]
            sand = np.clip((.045 + .012 * rauschen(rng, form, 30, 26) - z) / .05, 0, 1)[..., None]   # unten hängt trockener Sand
            c = c * (1 - .45 * sand) + np.array((.62, .54, .42)) * .45 * sand
            farbe[:h_seite, (4 * s + k) * b:(4 * s + k + 1) * b] = c
            # Höhe in m: Frühholz ist ausgewittert, Spätholz steht als Rippe
            hoch[:h_seite, (4 * s + k) * b:(4 * s + k + 1) * b] = (spaet * .00038 + faser * .00005 - riss * .0016 + ast * .0003) * (1 - .5 * sand[..., 0])
            rau[:h_seite, (4 * s + k) * b:(4 * s + k + 1) * b] = .86 - .07 * spaet + .02 * faser + .08 * riss - .08 * ast
        # Kopf: Hirnholz mit den Ringen des Stamms und Rissen zur Mitte; Bohrung: dasselbe Holz, dunkler
        v0, hk = round(KOPF_V * my), round((DICKE + .004) * my)
        y, x = np.mgrid[0:hk, 0:b]
        x, y = (x + .5) / mx - DICKE / 2, (y + .5) / my - DICKE / 2
        form = x.shape
        spaet, jt, w = ringe(x, y, np.full(form, 1.0), rauschen(rng, form, 6, 10) * .0002)
        strahl = np.zeros(form)
        for _ in range(7):
            a, br, ab = rng.uniform(-np.pi, np.pi), rng.uniform(.004, .012), rng.uniform(.01, .06)
            strahl = np.maximum(strahl, np.clip(1.3 - np.abs(np.angle(np.exp(1j * (w - a)))) / br, 0, 1) * (np.hypot(x, y) > ab * .5))
        c = ton(spaet, jt, min(1, st["grau"] + .28), rauschen(rng, form, 1.2, 1.8), rauschen(rng, form, 12, 20)) * (.93 - .5 * strahl)[..., None]
        farbe[v0:v0 + hk, 4 * s * b:(4 * s + 1) * b] = c
        hoch[v0:v0 + hk, 4 * s * b:(4 * s + 1) * b] = spaet * .0003 - strahl * .001
        v1 = round(BOHR_V * my)
        q = c[::-1] * np.array((.55, .50, .46))
        farbe[v1:min(P, v1 + hk), 4 * s * b:(4 * s + 1) * b] = q[:min(P, v1 + hk) - v1]
    gx, gy = np.gradient(hoch, axis=1) * mx, np.gradient(hoch, axis=0) * my
    for i in range(9):                                          # an den Streifengrenzen keine falschen Kanten
        gx[:, max(0, i * b - 1):i * b + 1] = 0
    karten("absperrung_holz", farbe, normalbild(gx, gy, 1.2), np.clip(rau, .6, 1))


def seilbild():
    """Quer der Umfang (mitgedreht: 3 Litzen stehen senkrecht), längs 4 Schläge. Die Garne laufen fast in Seilrichtung."""
    B, H = SEIL_PX
    rng = np.random.default_rng(8)
    u, v = (np.arange(B)[None] + .5) / B, (np.arange(H)[:, None] + .5) / H
    x = (3 * u) % 1                                              # 0 = Tal, 0,5 = Kamm der Litze
    litze = np.floor(3 * u).astype(int)
    kamm = np.sin(np.pi * x)
    a = u + 4 * v                                                # wahrer Winkel am Seil
    bogen = np.array((.0, .37, .71))[litze] + 1.5 * np.sign(x - .5) * np.abs(2 * x - 1) ** 2.4
    garn = 42 * a + 6 * v + bogen
    q = garn % 1
    rund = np.sin(np.pi * q) ** .7
    jt = rng.normal(0, 1, 997)[(np.floor(garn).astype(int) * 7 + litze * 131) % (48 * 7)]

    def entlang(ry, rx):                                         # Rauschen, das den Garnen folgt
        n = rauschen(rng, (H, B), ry, rx)
        spalte = ((a % 1) * B).astype(int) % B
        return n[np.broadcast_to(np.arange(H)[:, None], spalte.shape), spalte]
    faser, fein = entlang(14, .8), entlang(5, .6)
    fleck = rauschen(rng, (H, B), 60, 60)
    hell = np.clip(kamm ** 2 * .55 + .16 * fleck + .10 * faser, 0, 1)[..., None]      # außen ausgeblichen und aufgeraut
    c = np.array((.04, .50, .385)) * (1 - hell) + np.array((.19, .71, .58)) * hell
    c = c * (1 + .07 * jt + .09 * faser + .06 * fein)[..., None]
    c = c * (.80 + .20 * rund)[..., None]
    tal = np.exp(-(np.minimum(x, 1 - x) / .085) ** 2)
    c = c * (1 - .55 * tal)[..., None] + np.array((.05, .045, .03)) * (.35 * tal)[..., None]    # Schmutz im Tal zwischen den Litzen
    fluse = np.clip(entlang(9, .5) - 2.1, 0, 1)[..., None]
    c = c * (1 - .5 * fluse) + np.array((.42, .78, .66)) * .5 * fluse
    h = rund * .00036 + faser * .00004 + fein * .00003 - tal * .0011                # die Rundung der Litze selbst ist Netz
    um = 2 * np.pi * (SEIL_R - RILLE / 2)
    hu = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / 2 * B
    hv = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / 2 * H
    karten("absperrung_seil", c, normalbild(hu / um, hv / SEIL_L - hu / SCHLAG, 1.3), np.clip(.80 - .06 * rund + .05 * fein + .12 * tal, .6, 1))


def schildbild():
    """Badeverbot nach dem Foto, selbst gezeichnet, ohne die Marke und die Sponsoren. Links die Vorderseite, rechts Alu für Rückseite und Kante."""
    P, S = SCHILD_PX, 3
    B, H = round(P * SCHILD[0] / SCHILD[1]), P
    y, x = np.mgrid[0:H * S, 0:B * S].astype(np.float32)
    x, y = (x + .5) / S / B * SCHILD[0], (y + .5) / S / H * SCHILD[1]     # m, von links unten
    m = lambda d: np.clip(d / .0001 + .5, 0, 1)[..., None]
    c = np.ones((H * S, B * S, 3), np.float32) * np.array((.055, .085, .20), np.float32)
    cx, cy, r = .105, .200, .079

    def strich(p, q, dick):
        p, q = np.array(p), np.array(q)
        d = q - p
        t = np.clip(((x - p[0]) * d[0] + (y - p[1]) * d[1]) / (d @ d), 0, 1)
        return dick / 2 - np.hypot(x - p[0] - t * d[0], y - p[1] - t * d[1])

    def male(maske, f):
        nonlocal c
        c = c * (1 - maske) + maske * np.array(f, np.float32)
    ab = np.hypot(x - cx, y - cy)
    male(m(r - ab), (.93, .93, .92))
    schwarz = np.maximum.reduce([.0125 - np.hypot(x - cx + .043, y - cy - .012), strich((cx - .023, cy + .001), (cx + .000, cy + .026), .012),
                                 strich((cx + .000, cy + .026), (cx + .032, cy + .026), .009), strich((cx - .023, cy + .001), (cx + .020, cy + .001), .013)])
    for i in range(2):
        welle = cy - .020 - .015 * i + .0045 * np.cos((x - cx) / .0335 * 2 * np.pi)
        schwarz = np.maximum(schwarz, np.minimum(.0028 - np.abs(y - welle) * .85, .056 - .004 * i - np.abs(x - cx)))
    male(m(schwarz), (.03, .03, .035))
    male(m(np.minimum(strich((cx - .055, cy + .055), (cx + .055, cy - .055), .012), r - ab)), (.80, .17, .19))
    male(m(.0065 - np.abs(ab - r + .0065)), (.80, .17, .19))
    for text, mitte, breit, hoch in (("BADEN VERBOTEN", .098, .184, .017), ("REGEL RESPEKTIEREN – SPOT ERHALTEN", .076, .150, .0055), ("WAKEPORT RAUNHEIM", .040, .110, .0085)):
        male(schrift(text, B * S, H * S, mitte, breit, hoch)[..., None], (.93, .93, .92))
    for i in range(2):                                           # kleine Wellen unter dem Namen
        welle = .026 - .006 * i + .0018 * np.cos((x - cx) / .018 * 2 * np.pi)
        male(m(np.minimum(.0010 - np.abs(y - welle) * .85, .030 - np.abs(x - cx))), (.93, .93, .92))
    c = c.reshape(H, S, B, S, 3).mean((1, 3))
    voll = np.ones((P, P, 3)) * np.array((.60, .61, .62))
    rng = np.random.default_rng(3)
    voll *= (1 + .03 * rauschen(rng, (P, P), 60, .7) + .03 * rauschen(rng, (P, P), 80, 80))[..., None]
    schmutz = np.clip(rauschen(rng, (H, B), 70, 12) * .5 - .35, 0, 1)[..., None] * .10
    voll[:, :B] = np.clip(c * (1 - schmutz) + np.array((.5, .46, .38)) * schmutz, 0, 1)
    h = np.zeros((P, P))
    for px in (.018, SCHILD[0] - .018):                          # vier Schrauben
        for py in (.024, SCHILD[1] - .024):
            d = np.hypot((np.arange(P)[None] + .5) / P * SCHILD[1] - px, (np.arange(P)[:, None] + .5) / P * SCHILD[1] - py)
            k = np.clip((.0042 - d) / .0004, 0, 1)
            voll = voll * (1 - k[..., None]) + k[..., None] * np.array((.52, .52, .53))
            h += np.sqrt(np.clip(1 - (d / .0045) ** 2, 0, 1)) * .0014
    f = P / SCHILD[1]
    rau = np.full((P, P), .42) + .06 * rauschen(rng, (P, P), 40, 40)
    karten("absperrung_schild", voll, normalbild(np.gradient(h, axis=1) * f, np.gradient(h, axis=0) * f), np.clip(rau, .25, .8))


def schrift(text, W, H, mitte, breit, hoch):
    """Blenders eingebaute Schrift als Maske (Zeile 0 = unten)"""
    cu = bpy.data.curves.new("t", "FONT")
    cu.body, cu.offset = text, .022
    ob = bpy.data.objects.new("t", cu)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    me.calc_loop_triangles()
    p = np.array([q.co[:2] for q in me.vertices])
    lo, hi = p.min(0), p.max(0)
    p = (p - (lo + hi) / 2) / (hi - lo) * np.array((breit, hoch)) + np.array((SCHILD[0] / 2, mitte))
    p = p / np.array(SCHILD[:2]) * np.array((W, H))
    aus = np.zeros((H, W), np.float32)
    for t in me.loop_triangles:
        a, b, c = p[t.vertices[0]], p[t.vertices[1]], p[t.vertices[2]]
        x0, y0 = np.floor(np.minimum(np.minimum(a, b), c)).astype(int)
        x1, y1 = np.ceil(np.maximum(np.maximum(a, b), c)).astype(int) + 1
        yy, xx = np.mgrid[y0:y1, x0:x1] + .5
        k = [(e[0] - d[0]) * (yy - d[1]) - (e[1] - d[1]) * (xx - d[0]) for d, e in ((a, b), (b, c), (c, a))]
        innen = np.minimum.reduce(k) >= -1e-6
        innen |= np.maximum.reduce(k) <= 1e-6
        aus[y0:y1, x0:x1][innen] = 1
    bpy.data.objects.remove(ob)
    return aus


# ---------------------------------------------------------------- Netze

def material(name, bild):
    """Farbbild fürs glb, dazu Relief und Rauheit für die Ansicht in Blender (Eigenschaft "farbbild": master.py nimmt nur das Farbbild mit)"""
    ma = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    ma.use_nodes = True
    nt = ma.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    for n in [n for n in nt.nodes if n.type in ("TEX_IMAGE", "NORMAL_MAP")]:
        nt.nodes.remove(n)

    def lade(pfad, name, farbe):
        alt = bpy.data.images.get(name)
        if alt:
            bpy.data.images.remove(alt)
        im = bpy.data.images.load(pfad)
        im.name = name
        if not farbe:
            im.colorspace_settings.name = "Non-Color"
        im.pack()
        im.filepath_raw = "//" + name + ".jpg"                   # der Export nimmt den Dateinamen
        t = nt.nodes.new("ShaderNodeTexImage")
        t.name, t.image = ("Farbbild" if farbe else "Ansicht_" + name), im
        return t
    t = lade(ordner("tools", "strand", "bilder", bild + ".jpg"), bild, True)
    ma["farbbild"] = t.name
    nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
    r = lade(ordner("assets", "buildings", "relief", "zaun_%s_relief.jpg" % bild), bild + "_relief", False)
    q = lade(ordner("assets", "buildings", "relief", "zaun_%s_rau.jpg" % bild), bild + "_rau", False)
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nm.uv_map = "UVMap"
    nt.links.new(r.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    nt.links.new(q.outputs["Color"], b.inputs["Roughness"])
    ma.use_backface_culling = True
    return ma


def netz(name, v, f, uv, mat, glatt, wind=None):
    """uv und wind je Ecke jeder Fläche"""
    me = bpy.data.meshes.new(name)
    me.from_pydata(v, [], f)
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", np.asarray(uv, np.float32).ravel())
    if wind is not None:
        me.uv_layers.new(name="Wind").data.foreach_set("uv", np.asarray(wind, np.float32).ravel())
        me.uv_layers.active = me.uv_layers["UVMap"]
    me.materials.append(mat)
    me.polygons.foreach_set("use_smooth", np.broadcast_to(glatt, len(f)).astype(bool))
    me["bauskript"] = "absperrung"
    me.update()
    return me


def kopf(y):
    """Höhe des runden Kopfs quer zum Seil"""
    return HOEHE - KOPF * abs(y / (DICKE / 2)) ** 2.3


def pfosten_netz(name, s, mat, fern=False):
    """Seil läuft in x; der Kopf ist quer dazu rund. s = Stamm im Holzbild"""
    H = DICKE / 2
    v, f, uv, glatt = [], [], [], []

    def flaeche(p, w, weich_=False):
        i = len(v)
        v.extend(p)
        f.append(tuple(range(i, i + len(p))))
        uv.extend((a / HOLZ_B, max(b, .004) / HOLZ_H) for a, b in w)
        glatt.append(weich_)

    def an(k, t, z, innen=0):
        n = SEITEN[k]
        a = H - innen
        return (n[0] * a - n[1] * t, n[1] * a + n[0] * t, z)

    def bild(k, t, z):
        return ((4 * s + k) * DICKE + min(max(t + H, .0008), DICKE - .0008), min(max(z - SEITE_UNTEN, 0), SEITE_H - .004))

    def tafel(k, p):
        flaeche([an(k, t, z) for t, z in p], [bild(k, t, z) for t, z in p])
    g = H - FASE
    bogen = [g * q for q in ((-1, 0, 1) if fern else (-1, -.88, -.72, -.5, -.25, 0, .25, .5, .72, .88, 1))]
    for k in range(4):
        if k % 2:                                                # Seite ohne Bohrung: gerade Oberkante
            o = kopf(g)
            tafel(k, [(-g, -TIEF), (g, -TIEF), (g, o - .002), (-g, o - .002)])
        elif fern:
            tafel(k, [(-g, -TIEF), (g, -TIEF)] + [(t, kopf(t) - .003) for t in bogen[::-1]])
        else:
            q = [(math.cos(math.tau * i / 16 + math.pi / 16), math.sin(math.tau * i / 16 + math.pi / 16)) for i in range(16)]
            R = LOCH_R + .003
            unten = [(-g, -TIEF), (g, -TIEF)]
            for z0 in SEILE[::-1]:
                rand = [(max(-g, min(g, c * 9)) if abs(c) >= abs(si) else g * c / abs(si), z0 + (g * si / abs(c) if abs(c) >= abs(si) else math.copysign(g, si))) for c, si in q]
                tief = [p for p in rand if p[1] < z0 - g + 1e-6]                # untere Reihe, links nach rechts
                hoch_ = [p for p in rand if p[1] > z0 + g - 1e-6]
                ecken_u, ecken_o = [(-g, z0 - g), (g, z0 - g)], [(g, z0 + g), (-g, z0 + g)]
                tafel(k, unten + [ecken_u[1]] + sorted(tief, reverse=True) + [ecken_u[0]])
                for i in range(16):
                    a, b = rand[i], rand[(i + 1) % 16]
                    c, d = q[i], q[(i + 1) % 16]
                    ecke = [(math.copysign(g, a[0] + b[0]), z0 + math.copysign(g, c[1] + d[1]))] if (abs(c[0]) > abs(c[1])) != (abs(d[0]) > abs(d[1])) else []
                    tafel(k, [(c[0] * R, z0 + c[1] * R), a] + ecke + [b, (d[0] * R, z0 + d[1] * R)])
                    # gebrochene Kante der Bohrung und Wand bis zur Mitte
                    p = [an(k, c[0] * R, z0 + c[1] * R), an(k, d[0] * R, z0 + d[1] * R), an(k, d[0] * LOCH_R, z0 + d[1] * LOCH_R, .003), an(k, c[0] * LOCH_R, z0 + c[1] * LOCH_R, .003)]
                    w = [bild(k, c[0] * R, z0 + c[1] * R), bild(k, d[0] * R, z0 + d[1] * R), bild(k, d[0] * LOCH_R, z0 + d[1] * LOCH_R), bild(k, c[0] * LOCH_R, z0 + c[1] * LOCH_R)]
                    flaeche(p, w, True)
                    u0, u1 = 4 * s * DICKE + .002 + i * .0053, 4 * s * DICKE + .002 + (i + 1) * .0053
                    flaeche([p[3], p[2], an(k, d[0] * LOCH_R, z0 + d[1] * LOCH_R, H), an(k, c[0] * LOCH_R, z0 + c[1] * LOCH_R, H)],
                            [(u0, BOHR_V + .055), (u1, BOHR_V + .055), (u1, BOHR_V + .01), (u0, BOHR_V + .01)], True)
                unten = [ecken_u[0], ecken_u[1]]
                unten = [ecken_o[1]] + sorted(hoch_) + [ecken_o[0]]
            tafel(k, unten + [(t, kopf(t) - .003) for t in bogen[::-1]])
        # Fase rechts
        n = (k + 1) % 4
        o1, o2 = (kopf(g) - .003, kopf(g) - .002) if k % 2 == 0 else (kopf(g) - .002, kopf(g) - .003)
        flaeche([an(k, g, -TIEF), an(n, -g, -TIEF), an(n, -g, o2), an(k, g, o1)], [bild(k, g, -TIEF), bild(k, H, -TIEF), bild(k, H, o2), bild(k, g, o1)], True)
    # Kopf: Bogen quer zum Seil, vorne und hinten kleine Fase
    hk = lambda x, y: (4 * s * DICKE + min(max(x + H, .001), DICKE - .001), KOPF_V + .002 + min(max(y + H, .001), DICKE - .001))
    reihe = [-H + .0] + bogen + [H]
    zk = [kopf(g) - .002] + [kopf(t) for t in bogen] + [kopf(g) - .002]
    for (a, za), (b, zb) in zip(zip(reihe, zk), list(zip(reihe, zk))[1:]):
        flaeche([(-g, a, za), (g, a, za), (g, b, zb), (-g, b, zb)], [hk(-g, a), hk(g, a), hk(g, b), hk(-g, b)], True)
    for a, b in zip(bogen, bogen[1:]):
        flaeche([(g, a, kopf(a)), (H, a, kopf(a) - .003), (H, b, kopf(b) - .003), (g, b, kopf(b))], [hk(g, a), hk(H, a), hk(H, b), hk(g, b)], True)
        flaeche([(-g, b, kopf(b)), (-H, b, kopf(b) - .003), (-H, a, kopf(a) - .003), (-g, a, kopf(a))], [hk(-g, b), hk(-H, b), hk(-H, a), hk(-g, a)], True)
    for x in (1, -1):                                            # Ecken
        for y in (1, -1):
            p = [(x * g, y * g, kopf(g)), (x * H, y * g, kopf(g) - .003), (x * g, y * H, kopf(g) - .002)]
            p = p if x * y > 0 else p[::-1]
            flaeche(p, [hk(q[0], q[1]) for q in p], True)
    me = netz(name, v, f, uv, mat, glatt)
    verschweissen(me)
    return me


def verschweissen(me):
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.0002)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=.0001)
    bm.to_mesh(me)
    bm.free()


class Seil:
    """Sammelt alle Seile in ein Netz. fern = einfacher Schlauch, die Drehung steckt nur im Bild"""

    def __init__(self, fern):
        self.fern = fern
        self.n = 5 if fern else 9
        self.schritt = .45 if fern else SCHLAG / 6.5
        self.v, self.f, self.uv, self.wind, self.zahl = [], [], [], [], 0

    def ziehen(self, weg, wind, anfang, ende):
        """weg = Punkte (dicht), wind = (Feld, Tiefe unter der Geraden) je Punkt; anfang/ende = Schnittfläche zeigen"""
        s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(weg, axis=0), axis=1))])
        n = max(2, round(s[-1] / self.schritt))
        t = np.linspace(0, s[-1], n + 1)
        if self.fern:                                            # Stellen an den Pfosten genau treffen
            fest = s[np.flatnonzero(np.diff(wind[:, 0]) != 0)]
            t = np.unique(np.concatenate([t, fest]))
            n = len(t) - 1
        p = np.stack([np.interp(t, s, weg[:, i]) for i in range(3)], 1)
        w = np.stack([wind[np.clip(np.searchsorted(s, t), 0, len(s) - 1), 0], np.interp(t, s, wind[:, 1])], 1)
        T = np.gradient(p, axis=0)
        T /= np.linalg.norm(T, axis=1, keepdims=True)
        S = np.cross(T, (0, 0, 1.))
        S /= np.linalg.norm(S, axis=1, keepdims=True)
        U = np.cross(S, T)
        k = np.arange(self.n)
        phi = 2 * np.pi * k[None] / self.n + (0 if self.fern else 2 * np.pi * t[:, None] / SCHLAG)
        # Querschnitt: 0 = Tal, dazwischen die runde Litze
        r = np.full(self.n, SEIL_R - RILLE * .35) if self.fern else np.where(k % 3 == 0, SEIL_R - RILLE, SEIL_R)
        co = p[:, None] + (U[:, None] * np.cos(phi)[..., None] + S[:, None] * np.sin(phi)[..., None]) * r[None, :, None]
        self.v.append(co.reshape(-1, 3))
        i, j = np.meshgrid(np.arange(n), k, indexing="ij")
        i, j = i.ravel(), j.ravel()
        j2 = (j + 1) % self.n
        # Dreiecke mit der kurzen Diagonale: sie folgt der Drehung, sonst sehen die Litzen kantig aus
        q = self.zahl + np.stack([i * self.n + j, i * self.n + j2, (i + 1) * self.n + j, i * self.n + j2, (i + 1) * self.n + j2, (i + 1) * self.n + j], 1).reshape(-1, 3)
        self.f += [tuple(e) for e in q.tolist()]
        dreh = t / SCHLAG if self.fern else np.zeros(n + 1)
        a, b = j / self.n, (j + 1) / self.n
        e1, e2 = (a - dreh[i], t[i] / SEIL_L), (b - dreh[i], t[i] / SEIL_L)
        e3, e4 = (b - dreh[i + 1], t[i + 1] / SEIL_L), (a - dreh[i + 1], t[i + 1] / SEIL_L)
        self.uv.append(np.stack([*e1, *e2, *e4, *e2, *e3, *e4], 1).reshape(-1, 2))
        self.wind.append(np.concatenate([w[i], w[i], w[i + 1], w[i], w[i + 1], w[i + 1]], 1).reshape(-1, 2))
        for zeigen, ring, um in ((anfang, 0, True), (ende, n, False)):
            if zeigen:
                e = [self.zahl + ring * self.n + a for a in range(self.n)]
                self.f.append(tuple(e[::-1] if um else e))
                self.uv.append(np.array([(a / self.n / 3, .01 * (a % 2)) for a in range(self.n)]))
                self.wind.append(np.repeat(w[ring][None], self.n, 0))
        self.zahl += len(co) * self.n

    def fertig(self, name, mat, start):
        v = np.concatenate(self.v) - np.array(start)
        return netz(name, v.tolist(), self.f, np.concatenate(self.uv), mat, True, np.concatenate(self.wind))


def feld(a, b, hang, boden_z):
    """Durchhängendes Seil von a nach b (dichte Punkte), bleibt über dem Sand"""
    L = np.linalg.norm(b - a)
    t = np.linspace(0, 1, max(8, int(L / .01)))[:, None]
    p = a + (b - a) * t
    bogen = 4 * t * (1 - t)
    if boden_z:                                                  # bis 3 cm über dem Sand
        for q in range(1, 16):
            z = boden_z(*(a + (b - a) * q / 16)[:2])
            if z is not None:
                hang = min(hang, max(.02, ((a + (b - a) * q / 16)[2] - z - SEIL_R - .03) / (4 * q / 16 * (1 - q / 16))))
    p[:, 2:] -= hang * bogen
    return p, hang * bogen[:, 0], hang


def spannen(halt, boden_z, seile, rng, feldnr):
    """halt = Liste (Punkt am Boden bzw. Bezug, Achse nach oben, Richtung des Seils, ist Pfosten)"""
    haenge = []
    for _ in halt[1:]:
        h = rng.uniform(*DURCHHANG)
        haenge.append((h * rng.uniform(.85, 1.1), h * rng.uniform(.9, 1.2)))
    for nr, hoehe in enumerate(SEILE):
        weg, wind = [], []
        for i, (p, hoch, richtung, pf) in enumerate(halt):
            m = np.array(p + hoch * hoehe)
            d = np.array(richtung) * (DICKE / 2 + .002) if pf else np.zeros(3)
            if pf:                                               # gerade durch die Bohrung, am Ende ein Stück heraus
                a = m - d * (1 if i else 1 + STUMMEL / (DICKE / 2))
                b = m + d * (1 if i < len(halt) - 1 else 1 + STUMMEL / (DICKE / 2))
                stk = np.linspace(a, b, 12)
                weg.append(stk)
                wind.append(np.stack([np.full(12, 0.), np.zeros(12)], 1))
            if i < len(halt) - 1:
                p2, h2, r2, pf2 = halt[i + 1]
                e = np.array(p2 + h2 * hoehe) - (np.array(r2) * (DICKE / 2 + .002) if pf2 else 0)
                q, tiefe, _ = feld(m + d, e, haenge[i][nr] * np.linalg.norm(e - m), boden_z)
                weg.append(q[1:-1])
                wind.append(np.stack([np.full(len(q) - 2, ((feldnr + i) * .37 + nr * .19) % 1), tiefe[1:-1]], 1))
        weg, wind = np.concatenate(weg), np.concatenate(wind)
        glatt = weg.copy()                                       # Knick an der Bohrung ausrunden
        for _ in range(2):
            glatt[1:-1] = (glatt[:-2] + 2 * glatt[1:-1] + glatt[2:]) / 4
        for s in seile:
            s.ziehen(glatt, wind, halt[0][3], halt[-1][3])


def schild_netz(name, mat):
    """Ursprung = Mitte der Rückseite, schaut nach -y"""
    b, h, d = SCHILD
    B = b / h
    v, f, uv = [], [], []

    def fl(p, w):
        i = len(v)
        v.extend(p)
        f.append((i, i + 1, i + 2, i + 3))
        uv.extend(w)
    x, z = b / 2, h / 2
    fl([(-x, -d, -z), (x, -d, -z), (x, -d, z), (-x, -d, z)], [(0, 0), (B, 0), (B, 1), (0, 1)])
    r0, r1 = B + .02, .99
    fl([(x, 0, -z), (-x, 0, -z), (-x, 0, z), (x, 0, z)], [(r0, .05), (r1, .05), (r1, .95), (r0, .95)])
    for p, q in (((-x, -z), (x, -z)), ((x, -z), (x, z)), ((x, z), (-x, z)), ((-x, z), (-x, -z))):
        fl([(p[0], 0, p[1]), (q[0], 0, q[1]), (q[0], -d, q[1]), (p[0], -d, p[1])], [(r0, .01), (r1, .01), (r1, .02), (r0, .02)])
    return netz(name, v, f, uv, mat, False)


# ---------------------------------------------------------------- im offenen Master

def boden(x, y):
    best = None
    for o in bpy.data.collections["Gelaende"].objects:
        if o.type != "MESH":
            continue
        inv = o.matrix_world.inverted()
        ok, loc, _n, _i = o.ray_cast(inv @ Vector((x, y, 60)), (inv.to_3x3() @ Vector((0, 0, -1))).normalized())
        if ok:
            z = (o.matrix_world @ loc).z
            best = z if best is None else max(best, z)
    return best


def tauschen(name, neu):
    """Neues Netz an die Stelle des alten (gleicher Name)"""
    alt = bpy.data.meshes.get(name)
    if alt and alt != neu:
        alt.user_remap(neu)
        bpy.data.meshes.remove(alt)
    neu.name = name
    return neu


def vorlage(name, me):
    """Grobe Fassung für die Ferne: master.py schreibt sie als NAME_fern mit ins glb"""
    lib = bpy.data.collections.get("_Vorlagen")
    if lib is None:
        return
    o = bpy.data.objects.get("Vorlage_" + name)
    if o is None:
        o = bpy.data.objects.new("Vorlage_" + name, me)
        lib.objects.link(o)
    o["modell"], o["art"] = name, "zaun"


def bauen(boden_z=boden):
    root = bpy.data.collections["Strand_Objekte"]
    col = bpy.data.collections.get("Neu_zaun") or bpy.data.collections.new("Neu_zaun")
    if col.name not in root.children:
        root.children.link(col)
    m_holz, m_seil, m_schild = (material("Absperrung_" + n, "absperrung_" + n.lower()) for n in ("Holz", "Seil", "Schild"))
    arten = []
    for s, n in enumerate(("absperrung_pfosten_a", "absperrung_pfosten_b")):
        neu, fern = pfosten_netz(n + "_x", s, m_holz), pfosten_netz(n + "_f", s, m_holz, True)
        arten.append(tauschen(n, neu))
        vorlage(n + "_fern", tauschen(n + "_fern", fern))
    nah, weit = Seil(False), Seil(True)
    rng = np.random.default_rng(12)
    n = zahl = feldnr = 0
    schild_an = None
    for abschnitt in ABSCHNITTE:
        halt = []
        for p in abschnitt:
            if len(p) == 3 and not isinstance(p[2], str):
                halt.append([Vector((p[0], p[1], p[2] - SEILE[0])), Vector((0, 0, 1)), None, None])
                continue
            if len(p) == 3:
                name = p[2]
            else:
                n += 1
                name = "pfosten_%02d" % n
            o = bpy.data.objects.get(name)
            if o is None:
                o = bpy.data.objects.new(name, arten[0])
                o.location = (p[0], p[1], boden_z(p[0], p[1]))
                o["boden"] = True
                col.objects.link(o)
                bpy.context.view_layer.update()
            if not o.hide_get():
                nr = int(name[-2:])
                o.data = arten[(nr * 7 // 3) % 2]
                halt.append([o.matrix_world.translation.copy(), (o.matrix_world.to_3x3() @ Vector((0, 0, 1))).normalized(), None, o])
        for i, h in enumerate(halt):                             # Pfosten so drehen, dass die Bohrung zu beiden Nachbarn zeigt
            d = Vector((0, 0, 0))
            for a, b in ((i - 1, i), (i, i + 1)):
                if 0 <= a and b < len(halt):
                    e = halt[b][0] - halt[a][0]
                    e.z = 0
                    d += e.normalized()
            d.normalize()
            h[2] = d
            if h[3]:
                o, hoch = h[3], h[1]
                x = (d - hoch * d.dot(hoch)).normalized()
                h[2] = x
                dreh = -1 if int(o.name[-2:]) % 3 == 0 else 1    # manche stehen andersherum, damit nicht alle gleich aussehen
                m = Matrix((x * dreh, hoch.cross(x * dreh), hoch)).transposed()
                o.matrix_world = Matrix.LocRotScale(h[0], m, None)
                if o.name == SCHILD_AN:
                    schild_an = (h[0], hoch, x)
        spannen([(a, b, c, d is not None) for a, b, c, d in halt], boden_z, (nah, weit), rng, feldnr)
        feldnr += len(halt)
        zahl += sum(1 for h in halt if h[3])
    start = Vector(nah.v[0][0].tolist())
    for name, s in (("absperrung_seile", nah), ("absperrung_seile_fern", weit)):
        s.netz = tauschen(name, s.fertig(name + "_x", m_seil, start))
    vorlage("absperrung_seile_fern", weit.netz)
    o = bpy.data.objects.get("absperrung_seile")
    if o is None:
        o = bpy.data.objects.new("absperrung_seile", nah.netz)
        col.objects.link(o)
    o.location, o["boden"] = start, False
    if schild_an:
        me = tauschen("absperrung_schild", schild_netz("absperrung_schild_x", m_schild))
        o = bpy.data.objects.get("absperrung_schild")
        if o is None:                                            # steht es schon, bleibt es, wo der Nutzer es hingesetzt hat
            o = bpy.data.objects.new("absperrung_schild", me)
            col.objects.link(o)
            p, hoch, x = schild_an                               # Seite zum Strand (-y), mittig auf dem Pfosten
            if x.x < 0:
                x = -x
            y = hoch.cross(x)
            lage = p + hoch * (HOEHE - KOPF - .012 - SCHILD[1] / 2) - y * (DICKE / 2 + .0005)
            o.matrix_world = Matrix.LocRotScale(lage, Matrix((x, y, hoch)).transposed(), None)
        o["boden"] = False
    alt = bpy.data.meshes.get("absperrung_pfosten")
    if alt and not alt.users:
        bpy.data.meshes.remove(alt)
    tri = lambda me: sum(len(p.vertices) - 2 for p in me.polygons)
    print("ABSPERRUNG", zahl, "Pfosten zu", [tri(m) for m in arten], "Seil nah", tri(nah.netz), "fern", tri(weit.netz), "Dreiecke, Ecken", len(nah.netz.vertices))


if __name__ == "__main__" and "--" in sys.argv:
    if "bilder" in sys.argv:
        holz()
        seilbild()
        schildbild()
