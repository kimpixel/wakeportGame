# Sitzbänke vor dem Shop (nach Fotos des Nutzers): weißes Gestell aus Flachstahl (zwei Kufen, Lehne angeschraubt), fünf
# verwitterte Latten (die hinterste schräg hochgestellt), oben ein Rundholz. Maße aus einem Foto zurückgerechnet (Kamera am
# Shop-Modell eingepasst). Nicht zu sehen und schlicht ergänzt: die Auflagen unter den Latten.
# Farbe, Relief (Normalen) und Rauheit kommen aus demselben gerechneten Höhenbild, keine fremden Bilder.
# Ursprung am Boden in der Mitte, vorne = Blender +y (Spiel -z).
# 1) blender -b --factory-startup --python tools/strand/build_sitzbank.py -- ZIEL.blend [ORDNER_RELIEF|-] [VORSCHAU-PRÄFIX]
# 2) im offenen Master: Skript laden (__name__ nicht "__main__"), in_master(ZIEL.blend); ein zweiter Lauf tauscht nur das Netz
import math
import os
import sys

import bpy
import numpy as np

S = 900                                        # Pixel je Meter
W, H = 2048, 1024
LANG, BREIT, DICK = 1.0, .075, .018            # Latte
SITZ = .442                                    # Oberkante der flachen Latten
HOLM, FB, FD = .41, .040, .008                 # Lage der Kufen (± x), Flachstahl
STANGE, RADIUS = .53, .020                     # Rundholz: halbe Länge, Radius
MATERIAL = "Sitzbank"
# Bild: links Holz, rechts Lack (Zeilen zu 40 Pixel)
LATTE, DRUNTER, SEITE, STIRN = 0, 360, 510, 600        # y der Zeilen
RUND, KNAUF = 630, (0, 760)
RX, RL = 960, 1080                             # Lack: x-Anfang, Länge
KANTE_Y = 830                                  # schmale Kanten des Flachstahls (links unten)
REIHEN = ("hinten_a", "hinten_i", "vorn_a", "vorn_i", "hinten_a2", "hinten_i2", "vorn_a2", "vorn_i2", "holm", "holm_r", "holm2", "holm2_r",
          "quer1", "quer1_r", "quer2", "quer2_r", "quer3", "quer3_r", "auflage", "auflage_r")
SCHRAUBEN = (.055, .115)                       # Lehne: Abstand vom unteren Ende des Holms


def reihe(name):
    return RX, 4 + REIHEN.index(name) * 44


def bilder():
    rng = np.random.default_rng(115)
    farbe, hoehe, rau = np.full((H, W, 3), .4, np.float32), np.zeros((H, W), np.float32), np.full((H, W), .8, np.float32)
    felder = []

    def rausch(h, w, ry, rx=None):
        rx = ry if rx is None else rx
        fy, fx = np.fft.fftfreq(h)[:, None], np.fft.fftfreq(w)[None]
        a = np.fft.ifft2(np.fft.fft2(rng.standard_normal((h, w))) * np.exp(-2 * np.pi ** 2 * ((ry * fy) ** 2 + (rx * fx) ** 2))).real
        return (a / a.std()).astype(np.float32)

    def ab(x, y, f, r, t):
        h, w = t.shape
        farbe[y:y + h, x:x + w], rau[y:y + h, x:x + w], hoehe[y:y + h, x:x + w] = f, r, t
        felder.append((x, y, w, h))

    def holz(h, w, rgb, wetter, aeste, rund=False):
        """Faser entlang x; rund = Rundholz (oben und unten schließen aneinander an)"""
        y, x = np.mgrid[0:h, 0:w].astype(np.float32)
        lage = 9 * np.sin(y / h * 2 * np.pi) * 2 if rund else y
        q = lage + 5 * rausch(h, w, 30, 240) + rng.uniform(0, 80)
        ast = np.zeros((h, w), np.float32)
        for _ in range(aeste):
            cx, cy, g = rng.uniform(.08, .92) * w, rng.uniform(.25, .75) * h, rng.uniform(4, 8)
            d = np.hypot((x - cx) / 1.6, y - cy) / g
            q -= np.sign(y - cy) * g * 1.3 * np.exp(-np.hypot((x - cx) / 4, y - cy) / g / 1.3)
            ast = np.maximum(ast, np.clip(1.4 - d, 0, 1))
        ring = np.sin(q * .5 + 1.5 * np.sin(q * .11)) * .5
        fein = rausch(h, w, .7, 26)
        riss = np.clip(rausch(h, w, .7, 80) + .4 * rausch(h, w, 20, 150) - 2.3, 0, 1) * wetter
        ton = 1 + .08 * ring + .055 * fein + .05 * rausch(h, w, 25, 110) - .55 * riss - .32 * ast
        f = np.array(rgb, np.float32) * ton[..., None]
        warm = np.clip(rausch(h, w, 18, 100) * .5, 0, 1)[..., None]
        f = f * (1 + warm * np.array((.06, .0, -.08), np.float32))
        return f, .87 + .03 * fein - .04 * ast, .9 * ring + .7 * fein - 4 * riss + .5 * ast

    def schraube(f, r, t, cx, cy, g, rgb):
        """flacher Kopf mit Innensechskant, Schmutzrand drum herum"""
        y, x = np.mgrid[0:t.shape[0], 0:t.shape[1]].astype(np.float32)
        d = np.hypot(x - cx, y - cy)
        f *= (1 - .30 * np.clip(1 - np.abs(d - g - 1.5) / 2.5, 0, 1))[..., None]
        k = np.clip(g + .5 - d, 0, 1)[..., None]
        f[:] = f * (1 - k) + np.array(rgb, np.float32) * k
        loch = np.clip(g * .45 + .5 - d, 0, 1)
        f *= (1 - .6 * loch)[..., None]
        r[:] = r * (1 - k[..., 0]) + .5 * k[..., 0]
        t += 2.2 * np.clip((g + 1 - d) / 1.5, 0, 1) - 3 * loch

    b, l, d = round(BREIT * S), round(LANG * S), round(DICK * S)
    grau = np.array((.530, .500, .455))
    for i in range(5):                                         # Oberseiten: vergraut, an den Enden ausgewaschen
        f, r, t = holz(b, l, grau * (1, .95, 1.04, .97, 1.02)[i], 1, 2)
        yy, xx = np.mgrid[0:b, 0:l]
        rand = np.minimum(np.minimum(yy, b - 1 - yy) * 2.2, np.minimum(xx, l - 1 - xx))
        f *= (1 - .20 * np.clip(1 - rand / 13, 0, 1) * np.clip(.7 + .4 * rausch(b, l, 7), 0, 1))[..., None]
        fleck = np.clip(rausch(b, l, 14, 30) - 1.1, 0, 1)
        f = f * (1 - .22 * fleck[..., None])
        for x in (-HOLM, 0, HOLM):
            schraube(f, r, t, (x + LANG / 2) * S, b / 2 + rng.uniform(-4, 4), 4.2, (.36, .33, .30))
        ab(0, LATTE + i * 72, f, r, t)
    for i in range(2):                                         # Unterseiten: geschützt, brauner
        ab(0, DRUNTER + i * 72, *holz(b, l, (.47, .385, .29), .4, 2))
    for i in range(4):                                         # Längskanten
        ab(0, SEITE + i * 20, *holz(d, l, grau * .9, .6, 0))
    for i in range(5):                                         # Hirnholz
        y, x = np.mgrid[0:d, 0:b].astype(np.float32)
        q = np.hypot(x - b / 2 - rng.uniform(-20, 20), (y + rng.uniform(15, 50)) * 1.2)
        ring, fein = np.sin(q * .9) * .5, rausch(d, b, .8)
        riss = np.clip(rausch(d, b, 6, .8) - 1.9, 0, 1)
        ab(i * 76, STIRN, np.array((.45, .41, .355), np.float32) * (1 + .12 * ring + .07 * fein - .5 * riss)[..., None], .92 + 0 * ring,
           .7 * ring + .5 * fein - 3 * riss)
    # Rundholz: honigbraun, abgegriffen, an den Holmen hell umwickelt; die Enden dunkler
    h, w = round(2 * math.pi * RADIUS * S), round(2 * STANGE * S)
    f, r, t = holz(h, w, (.665, .540, .410), .55, 5, True)
    x = np.arange(w) / S - STANGE
    hell = np.clip(rausch(h, w, 8, 45) - .4, 0, 1)[..., None] * .35
    f = f * (1 - hell) + np.array((.74, .64, .52), np.float32) * hell
    enden = np.clip((np.abs(x) - STANGE + .03) / .03, 0, 1)[None, :, None] * .35
    f = f * (1 - enden) + np.array((.40, .28, .18), np.float32) * enden
    for s in (-1, 1):
        band = np.clip((.030 - np.abs(x - s * HOLM)) * S, 0, 1)[None]
        lage = np.sin((np.arange(w)[None] + .1 * np.arange(h)[:, None]) * 2 * np.pi / 9)
        gf = np.array((.66, .59, .49), np.float32) * (1 + .035 * lage + .04 * rausch(h, w, 2))[..., None]
        f = f * (1 - band[..., None]) + gf * band[..., None]
        t = t * (1 - band) + band * (2.5 + .5 * lage)
        r = r * (1 - band) + .93 * band
    ab(0, RUND, f, r - .12 * hell[..., 0], t)
    n = round(2 * RADIUS * S) + 4
    y, x = np.mgrid[0:n, 0:n] - n / 2
    q = np.hypot(x + 4, y - 3)
    ab(*KNAUF, np.array((.47, .34, .225), np.float32) * (1 + .13 * np.sin(q * 1.1) + .06 * rausch(n, n, .8))[..., None], .9 + 0 * q, .8 * np.sin(q * 1.1))

    # Weißer Lack auf Flachstahl: leicht vergilbt, Kratzer, Abplatzer mit Rost an den Kanten und am Boden
    def lack(h, w, boden=None, fuss=0.):
        fein = rausch(h, w, .8)
        f = np.array((.830, .832, .815), np.float32) * (1 + .018 * rausch(h, w, 12, 60) + .008 * fein)[..., None]
        r, t = .40 + .04 * rausch(h, w, 8, 40) + .02 * fein, .35 * rausch(h, w, 7, 16) + .10 * fein
        dreck = np.clip(rausch(h, w, 5, 30) * .5 - .15, 0, 1) * .16
        y, x = np.mgrid[0:h, 0:w]
        rand = np.clip(1 - np.minimum(y, h - 1 - y) / 3, 0, 1) if h > 12 else np.full((h, w), .55)
        nah = np.zeros(w, np.float32) if boden is None else np.clip(1 - np.abs(np.arange(w) / S - boden) / .10, 0, 1)
        nah = np.maximum(nah, fuss)[None]
        dreck = dreck + .30 * nah * np.clip(.6 + .4 * rausch(h, w, 4, 14), 0, 1)
        f = f * (1 - dreck[..., None]) + np.array((.47, .41, .32), np.float32) * dreck[..., None]
        platz = np.clip((rausch(h, w, 1.6, 3.2) + .75 * rand + 1.0 * nah - 3.0) * 2.5, 0, 1)
        saum = np.clip(weich(platz, 2.5) * 1.6, 0, 1) * .45
        f = f * (1 - saum[..., None] * np.array((.15, .42, .65), np.float32))
        f = f * (1 - platz[..., None]) + np.array((.27, .145, .085), np.float32) * (platz * (1 + .2 * fein))[..., None]
        kratz = np.clip(rausch(h, w, .5, 22) - 2.7, 0, 1) * .35
        f *= (1 - kratz)[..., None]
        return f, r * (1 - platz) + .9 * platz + .25 * dreck, t - 1.3 * platz + .3 * platz * fein - .5 * kratz

    def weich(a, g):
        fy, fx = np.fft.fftfreq(a.shape[0])[:, None], np.fft.fftfreq(a.shape[1])[None]
        return np.fft.ifft2(np.fft.fft2(a) * np.exp(-2 * np.pi ** 2 * g * g * (fx ** 2 + fy ** 2))).real.astype(np.float32)

    h = round(FB * S)
    for name in REIHEN:
        # Kufen: hinten ab Lasche (Bogen bei ca. 0,57 m), vorn ab Mitte des Bodens (Bogen bei ca. 0,38 m)
        boden = .60 if name.startswith("hinten") else .36 if name.startswith("vorn") else None
        f, r, t = lack(h, RL, boden)
        if name.startswith("holm"):
            for s in SCHRAUBEN:
                schraube(f, r, t, s * S, h / 2, 4.6, (.62, .62, .61))
        ab(*reihe(name), f, r, t)
    for i in range(3):
        ab(0, KANTE_Y + i * 12, *lack(8, 940, None, .25))

    dy, dx = np.gradient(hoehe)
    nn = np.stack([-dx, dy, np.full_like(dx, 1.6)], -1)
    for x, y, b_, h_ in felder:                                # keine Kante zwischen den Feldern
        nn[[y, y + h_ - 1], x:x + b_] = nn[y:y + h_, [x, x + b_ - 1]] = (0, 0, 1)
        # Ränder nach außen ziehen, damit entfernt keine Fremdfarbe einläuft
        for k in range(1, 3):
            for a in (farbe, rau):
                if y - k >= 0 and not any(fx <= x < fx + fw and fy <= y - k < fy + fh for fx, fy, fw, fh in felder):
                    a[y - k, x:x + b_] = a[y, x:x + b_]
                if y + h_ - 1 + k < H and not any(fx <= x < fx + fw and fy <= y + h_ - 1 + k < fy + fh for fx, fy, fw, fh in felder):
                    a[y + h_ - 1 + k, x:x + b_] = a[y + h_ - 1, x:x + b_]
    nn /= np.linalg.norm(nn, axis=-1, keepdims=True)
    return np.clip(farbe, 0, 1), nn * .5 + .5, np.repeat(np.clip(rau, .05, 1)[..., None], 3, 2)


def bild(name, a, pfad, farbig):
    im = bpy.data.images.new(name, W, H, alpha=False)
    im.colorspace_settings.name = "sRGB" if farbig else "Non-Color"
    p = np.ones((H, W, 4), np.float32)
    p[..., :3] = a[::-1]
    im.pixels.foreach_set(p.ravel())
    im.file_format, im.filepath_raw = "JPEG", pfad
    im.save(quality=92)
    im.source = "FILE"
    im.reload()
    im.pack()
    return im


def material(farbe, relief, rau):
    m = bpy.data.materials.new(MATERIAL)
    m.use_nodes = True
    m.use_backface_culling = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")

    def tex(im):
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = im
        return t
    t = tex(farbe)
    m["farbbild"] = t.name                                     # nur dieses Bild geht ins glb (master.py)
    nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
    nt.links.new(tex(rau).outputs["Color"], b.inputs["Roughness"])
    k = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tex(relief).outputs["Color"], k.inputs["Color"])
    nt.links.new(k.outputs["Normal"], b.inputs["Normal"])
    return m


def bogen(punkte, radius, teile=5):
    """Linienzug (y, z) mit runden Ecken; radius je Innenpunkt"""
    aus = [np.array(punkte[0], float)]
    for i in range(1, len(punkte) - 1):
        a, p, c = (np.array(q, float) for q in punkte[i - 1:i + 2])
        e, g = (a - p) / np.linalg.norm(a - p), (c - p) / np.linalg.norm(c - p)
        halb = math.acos(np.clip(e @ g, -1, 1)) / 2
        l = radius[i - 1] / math.tan(halb)
        m = p + (e + g) / np.linalg.norm(e + g) * radius[i - 1] / math.sin(halb)
        s, z = p + e * l - m, p + g * l - m
        w = math.pi - 2 * halb
        n = max(1, round(teile * w / 1.6))
        for k in range(n + 1):
            f = k / n
            aus.append(m + (s * math.sin((1 - f) * w) + z * math.sin(f * w)) / math.sin(w))
    return aus + [np.array(punkte[-1], float)]


def netz(mat):
    from mathutils import Vector as V
    v, nor, f, uv = [], [], [], []

    def fl(p, u, n):
        """Fläche mit eigenen Ecken; n = eine Normale oder eine je Ecke"""
        n = [V(q).normalized() for q in n] if not isinstance(n[0], (int, float)) else [V(n).normalized()] * len(p)
        p, u = [V(q) for q in p], list(u)
        if (p[1] - p[0]).cross(p[2] - p[0]).dot(n[0]) < 0:
            p, u, n = p[::-1], u[::-1], n[::-1]
        f.append(range(len(v), len(v) + len(p)))
        v.extend(p)
        nor.extend(n)
        uv.append(u)

    def flach(x, weg, aussen, innen, start=0., enden=(True, True), seite=0):
        """Flachstahl entlang eines Zugs (y, z), breite Seite quer (x). aussen = links der Laufrichtung"""
        weg = [np.array(q, float) for q in weg]
        t = [(b - a) / np.linalg.norm(b - a) for a, b in zip(weg, weg[1:])]
        tt = [t[0]] + [(a + b) / np.linalg.norm(a + b) for a, b in zip(t, t[1:])] + [t[-1]]
        n = [np.array((-q[1], q[0])) for q in tt]
        geh = [1.] + [1 / max(.5, (a + b) @ a / np.linalg.norm(a + b)) for a, b in zip(t, t[1:])] + [1.]
        s = np.concatenate([[0], np.cumsum([np.linalg.norm(b - a) for a, b in zip(weg, weg[1:])])]) + start
        P = lambda i, a, q: (x + a * FB / 2, *(weg[i] + n[i] * q * FD / 2 * geh[i]))
        ho = FB * S
        for i in range(len(weg) - 1):
            for q, name in ((1, aussen), (-1, innen)):
                rx, ry = reihe(name)
                U = lambda k, a: (rx + 1 + s[k] * S, ry + (ho - 1) * (.5 - .47 * a * q))
                fl([P(i, -1, q), P(i, 1, q), P(i + 1, 1, q), P(i + 1, -1, q)], [U(i, -1), U(i, 1), U(i + 1, 1), U(i + 1, -1)],
                   [(0, *(n[k] * q)) for k in (i, i, i + 1, i + 1)])
            for a in (-1, 1):
                y0 = KANTE_Y + 12 * ((seite + (a > 0)) % 3)
                U = lambda k, q: (2 + (s[k] * S) % 938 if s[-1] * S > 938 else 2 + s[k] * S, y0 + 4 - 2.6 * q)
                fl([P(i, a, -1), P(i, a, 1), P(i + 1, a, 1), P(i + 1, a, -1)], [U(i, -1), U(i, 1), U(i + 1, 1), U(i + 1, -1)], (a, 0, 0))
        for i, da, r in ((0, enden[0], -1), (len(weg) - 1, enden[1], 1)):
            if da:
                fl([P(i, -1, -1), P(i, 1, -1), P(i, 1, 1), P(i, -1, 1)], [(40, KANTE_Y + 1), (76, KANTE_Y + 1), (76, KANTE_Y + 6), (40, KANTE_Y + 6)],
                   (0, *(tt[i] * r)))

    def quer(mitte, hoch, name, zeile):
        """Querstrebe zwischen den Kufen, hoch = Richtung (y, z) der breiten Seite"""
        hoch = np.array(hoch, float) / np.linalg.norm(hoch)
        vor = np.array((hoch[1], -hoch[0]))                    # nach vorne (+y)
        m, x = np.array(mitte, float), HOLM - FB / 2
        P = lambda a, b, c: (a * x, *(m + hoch * b * FB / 2 + vor * c * .003))
        for c, r in ((1, name), (-1, name + "_r")):
            rx, ry = reihe(r)
            q = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
            fl([P(a, b, c) for a, b in q], [(rx + 2 + (a * -c + 1) * x * S, ry + 18 - 16.5 * b) for a, b in q], (0, *(vor * c)))
        for b in (-1, 1):
            y0 = KANTE_Y + 12 * ((zeile + (b > 0)) % 3)
            q = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
            fl([P(a, b, c) for a, c in q], [(2 + (a + 1) * x * S, y0 + 4 + 2.6 * c) for a, c in q], (0, *(hoch * b)))

    # Lehnenlinie (y, z): unten hinter der Sitzfläche, oben am Rundholz
    unten, oben = np.array((-.234, .452)), np.array((-.327, .778))
    achse = (oben - unten) / np.linalg.norm(oben - unten)
    zurueck = np.array((-achse[1], achse[0]))                  # hinter den Holm
    lasche = unten + zurueck * FD
    lange = SCHRAUBEN[1] + .025
    ecke_h, ecke_v = (-.375, FD / 2), (.465, FD / 2)
    vorn_oben = (.165, SITZ - DICK - FD / 2)
    knick = lasche - achse * .012
    kufe_h = bogen([lasche + achse * lange, knick, ecke_h, (.025, FD / 2)], (.05, .065))
    kufe_v = bogen([(.025, FD / 2), ecke_v, vorn_oben], (.065,))
    aufl = [vorn_oben, (-.128, vorn_oben[1]), (-.205, vorn_oben[1] + .034), tuple(knick + np.array((.004, .012)))]
    for x, z in ((-HOLM, ""), (HOLM, "2")):
        flach(x, kufe_h, "hinten_i" + z, "hinten_a" + z, 0, (True, False), 0)
        flach(x, kufe_v, "vorn_i" + z, "vorn_a" + z, 0, (False, True), 1)
        flach(x, aufl, "auflage_r", "auflage", 0, (True, True), 2)
        flach(x, [unten, oben - achse * .010], "holm" + z + "_r", "holm" + z, 0, (True, True), 2)
    # mittlere Auflage und der kurze Steg hinunter zur vorderen Querstrebe
    e = np.array(vorn_oben) - np.array(ecke_v)
    e /= np.linalg.norm(e)
    strebe_v = np.array(ecke_v) + e * ((.345 - FD / 2) / e[1])
    h = np.array(ecke_h) - knick
    h /= np.linalg.norm(h)
    strebe_h = knick + h * ((.345 - knick[1]) / h[1])
    flach(0, aufl[:3], "auflage_r", "auflage", .45, (False, True), 1)
    flach(0, [strebe_v + e * (FB / 2 - .001), vorn_oben], "vorn_i", "vorn_a", .55, (False, True), 1)
    quer(strebe_v, e, "quer1", 0)
    quer(strebe_h, -h, "quer2", 1)
    quer(unten + achse * (.655 - unten[1]) / achse[1], achse, "quer3", 2)

    # Latten: gebrochene Kanten, Enden nicht ganz bündig
    lage = [((.1575 - i * .083, SITZ), 0.) for i in range(4)]
    k = math.radians(24)
    lage.append(((-.137 - BREIT / 2 * math.cos(k) - .004, SITZ + BREIT / 2 * math.sin(k) + .003), k))
    versatz = ((-.002, .003), (.004, -.002), (-.003, -.001), (.001, .004), (.003, .001))
    c = .003
    for i, ((y, z), w) in enumerate(lage):
        r, o = np.array((math.cos(w), -math.sin(w))), np.array((math.sin(w), math.cos(w)))        # r = nach vorne, o = Oberseite
        x0, x1 = -LANG / 2 + versatz[i][0], LANG / 2 + versatz[i][1]
        P = lambda x, a, t: (x, *(np.array((y, z)) + r * a - o * t))
        U = lambda x, a: (np.clip((x + LANG / 2) * S, 1, LANG * S - 1), LATTE + i * 72 + (BREIT / 2 - a) * S * .97 + 1)
        b = BREIT / 2
        ob = [(x0 + c, -b + c), (x1 - c, -b + c), (x1 - c, b - c), (x0 + c, b - c)]
        au = [(x0, -b), (x1, -b), (x1, b), (x0, b)]
        fl([P(x, a, 0) for x, a in ob], [U(x, a) for x, a in ob], (0, *o))
        for j, n in enumerate(((0, *(o - r)), (1, *o), (0, *(o + r)), (-1, *o))):
            q = [(*au[j], c), (*au[j - 3], c), (*ob[j - 3], 0), (*ob[j], 0)]
            fl([P(*p) for p in q], [U(p[0], p[1]) for p in q], n)
        fl([P(x, a, DICK) for x, a in au], [(np.clip((x + LANG / 2) * S, 1, LANG * S - 1), DRUNTER + i % 2 * 72 + (a + b) * S * .97 + 1) for x, a in au], (0, *-o))
        for s in (-1, 1):
            q = [(x0, DICK), (x1, DICK), (x1, c), (x0, c)]
            fl([P(x, s * b, t) for x, t in q], [(np.clip((x + LANG / 2) * S, 1, LANG * S - 1), SEITE + (i + (s > 0)) % 4 * 20 + 1 + t * S * .85) for x, t in q], (0, *(r * s)))
            q = [(-b, DICK), (b, DICK), (b, c), (-b, c)]
            fl([P(x1 if s > 0 else x0, a, t) for a, t in q], [(i * 76 + 1 + (a + b) * S * .96, STIRN + 1 + t * S * .85) for a, t in q], (s, 0, 0))

    # Rundholz, leicht krumm und ungleich dick
    N, xs = 12, (-STANGE, -STANGE + .006, -.45, -.38, -.20, 0, .20, .38, .45, STANGE - .006, STANGE)
    dick = (.80, .97, 1.0, 1.03, .95, 1.02, .96, 1.03, .98, .95, .78)
    krumm = (0, 0, 0, 0, .002, .003, .001, 0, 0, 0, 0)
    ring = []
    for x, d, kr in zip(xs, dick, krumm):
        ring.append([((x, oben[0] + math.cos(a) * RADIUS * d, oben[1] + kr + math.sin(a) * RADIUS * d), (0, math.cos(a), math.sin(a)))
                     for a in (2 * math.pi * j / N for j in range(N + 1))])
    um = 2 * math.pi * RADIUS * S
    for i in range(len(xs) - 1):
        for j in range(N):
            q = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
            fl([ring[a][b][0] for a, b in q], [(1 + (xs[a] + STANGE) * S * .998, RUND + 1 + b / N * (um - 2)) for a, b in q], [ring[a][b][1] for a, b in q])
    for i, s in ((0, -1), (-1, 1)):
        p = [q[0] for q in ring[i][:N]]
        fl(p, [(KNAUF[0] + 20 + (a[1] - oben[0]) * S, KNAUF[1] + 20 + (a[2] - oben[1]) * S) for a in p], (s, 0, 0))

    me = bpy.data.meshes.new("sitzbank")
    me.from_pydata(v, [], [list(g) for g in f])
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", [float(c_) for g in uv for x, y in g for c_ in (x / W, 1 - y / H)])
    me.materials.append(mat)
    print("GEPRUEFT", me.validate(verbose=True))
    me.shade_smooth()
    me.normals_split_custom_set_from_vertices(nor)
    me.calc_loop_triangles()
    a = np.array(v)
    print("SITZBANK", len(me.loop_triangles), "Dreiecke, von", a.min(0).round(3), "bis", a.max(0).round(3))
    u = np.array([p for g in uv for p in g])
    print("UV", u.min(0).round(1), u.max(0).round(1))
    o = bpy.data.objects.new("sitzbank", me)
    bpy.context.scene.collection.objects.link(o)
    return o


# ------------------------------------------------------------------ im offenen Master
PLAETZE = ((1.535, -.585, 76), (5.93, -.585, 76))              # Hauskoordinaten u, w, Drehung: links und rechts neben der Tür
DIELEN = 4.78                                                  # Oberkante der Terrasse


def platz(u, w):
    a = math.radians(14)
    return 29.36 - u * math.sin(a) + w * math.cos(a), -(20.16 + u * math.cos(a) + w * math.sin(a))


def in_master(ziel):
    assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
    assert not any(len(w.modal_operators) for w in bpy.context.window_manager.windows)
    c = bpy.data.collections.get("Neu_sitzbank")
    if not c:
        c = bpy.data.collections.new("Neu_sitzbank")
        bpy.data.collections["Strand_Objekte"].children.link(c)
    da_obs = [o for o in c.objects if o.type == "MESH"]
    alt = da_obs[0].data if da_obs else None
    if alt:                                                    # Namen frei machen
        am = alt.materials[0]
        ai = [n.image for n in am.node_tree.nodes if n.type == "TEX_IMAGE"]
        for x in [alt, am] + ai:
            x.name += "_alt"
    with bpy.data.libraries.load(ziel) as (da, nimm):
        nimm.objects = ["sitzbank"]
    neu = nimm.objects[0]
    me = neu.data
    if alt:
        for o in da_obs:
            o.data = me
        bpy.data.meshes.remove(alt)
        bpy.data.materials.remove(am)
        for x in ai:
            bpy.data.images.remove(x)
    else:
        for i, (u, w, d) in enumerate(PLAETZE):
            o = bpy.data.objects.new("Sitzbank_%d" % (i + 1), me)
            c.objects.link(o)
            o.location, o.rotation_euler.z = (*platz(u, w), DIELEN), math.radians(d)
            o["boden"] = False                                 # steht auf den Dielen, nicht auf dem Sand darunter
            da_obs.append(o)
    for n in me.materials[0].node_tree.nodes:
        if n.type == "TEX_IMAGE":
            n.image.filepath_raw = "//" + n.image.name + ".jpg"            # eingepackt; der Export nimmt den Dateinamen
    bpy.data.objects.remove(neu)
    return da_obs


def vorschau(o, pre):
    from mathutils import Vector
    s = bpy.context.scene
    grund = bpy.data.materials.new("Grund")
    grund.use_nodes = True
    next(n for n in grund.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (.20, .15, .11, 1)
    bpy.ops.mesh.primitive_plane_add(size=30)
    bpy.context.object.data.materials.append(grund)
    li = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN"))
    li.data.energy, li.data.angle, li.rotation_euler = 3, .02, (-.7, .3, .4)
    s.collection.objects.link(li)
    s.world = s.world or bpy.data.worlds.new("w")
    s.world.use_nodes = True
    next(n for n in s.world.node_tree.nodes if n.type == "BACKGROUND").inputs[0].default_value = (.55, .62, .7, 1)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    s.collection.objects.link(cam)
    s.camera = cam
    s.render.engine, s.cycles.samples, s.cycles.use_denoising = "CYCLES", 24, True
    s.render.resolution_x = s.render.resolution_y = 760
    s.view_settings.view_transform = "Standard"
    for n, p, ziel, l in (("foto", (-1.5, 2.6, 1.55), (0, 0, .38), 62), ("seite", (2.2, 1.0, .75), (0, 0, .40), 52),
                          ("nah", (-.75, .85, .95), (-.30, -.12, .50), 40), ("hinten", (1.0, -1.7, .55), (0, 0, .40), 42),
                          ("unter", (.5, 1.1, .12), (0, 0, .36), 32)):
        cam.location, cam.data.lens = p, l
        cam.rotation_euler = (Vector(ziel) - Vector(p)).to_track_quat("-Z", "Y").to_euler()
        s.render.filepath = pre + n + ".png"
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__" and "--" in sys.argv:
    a = sys.argv[sys.argv.index("--") + 1:]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ziel = os.path.abspath(a[0])
    os.makedirs(os.path.dirname(ziel), exist_ok=True)
    relief = os.path.abspath(a[1]) if len(a) > 1 and a[1] != "-" else os.path.dirname(ziel)
    f_, n_, r_ = bilder()
    ims = (bild("Sitzbank", f_, os.path.join(os.path.dirname(ziel), "Sitzbank.jpg"), True),
           bild("Sitzbank_relief", n_, os.path.join(relief, "sitzbank_Sitzbank_relief.jpg"), False),
           bild("Sitzbank_rau", r_, os.path.join(relief, "sitzbank_Sitzbank_rau.jpg"), False))
    ob = netz(material(*ims))
    bpy.ops.wm.save_as_mainfile(filepath=ziel)
    if len(a) > 2:
        vorschau(ob, a[2])
