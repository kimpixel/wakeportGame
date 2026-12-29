# E-Bikes nach zwei Fotos des Nutzers (keine fremden Marken, Schrift WAKEPORT):
#   ebike_berg_rot / _gruen / _blau   schwarzes Mountainbike: Akku im dicken Unterrohr, Mittelmotor, Federgabel, Scheibenbremsen, Stollenreifen
#   ebike_stadt_blau / _weiss         kompaktes Rad (20 Zoll) mit tiefem Einstieg: Akku hinter dem Sitzrohr, Korb, Gepäckträger, Schutzbleche
#   dazu je NAME_fern (grob, beim Fahren)
# Für die Gäste, die im Strand-Modus mit dem Rad kommen und wegfahren (scripts/npcs/guest_bike.gd), dieselben Räder noch einmal in beweglichen
# Teilen (rahmen, lenkung, vorderrad, hinterrad, kurbel, pedal_l, pedal_r, staender), aufrecht und mit geradem Lenker:
#   blender -b --factory-startup --python tools/strand/build_ebike.py -- teile assets/characters/gaeste_dinge_raeder.glb
# Die Ausgabe „RAD …" sind die Drehpunkte für GuestBike.TYP. Die geparkten Modelle ändert das nicht.
# Maße in m, Fahrtrichtung +x, Ursprung am Boden mittig zwischen den Rädern; steht auf dem Seitenständer (links, +y), Lenker leicht eingeschlagen.
# 1) blender -b --factory-startup --python tools/strand/build_ebike.py -- ZIEL.blend [ORDNER_RELIEF|-] [VORSCHAU-PRÄFIX]
# 2) im offenen Master: Skript laden (__name__ nicht "__main__"), in_master(ZIEL.blend); ein zweiter Lauf tauscht nur die Netze
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

S, B = 900, 2048                       # Pixel je Meter, Bildgröße
TAU = math.tau
UP, LINKS = Vector((0, 0, 1)), Vector((0, 1, 0))
TEILE = False                          # True: Räder in beweglichen Teilen bauen (main "teile")
INFO = {}                              # Name -> Drehpunkte und Maße (Blender-Koordinaten)
NAMEN = ("ebike_berg_rot", "ebike_berg_gruen", "ebike_berg_blau", "ebike_stadt_blau", "ebike_stadt_weiss")
# Felder im Bild: x, y (von oben), Breite, Höhe
FELD = {}
for _i, _n in enumerate(NAMEN):
    FELD["rohr_" + _n[6:]] = (0, _i * 250, 760, 250)        # Unterrohr mit Schrift, einmal ringsum
    FELD["lack_" + _n[6:]] = (770, _i * 250, 250, 250)
for _i, _n in enumerate(("schwarz", "gummi", "stahl", "alu", "kette", "griff", "sattel", "akku")):
    FELD[_n] = (1030 + (_i % 4) * 254, (_i // 4) * 254, 250, 250)
for _i, _n in enumerate(("felge", "tasche", "rot", "gruen", "blau", "licht", "ruecklicht", "bremsscheibe")):
    FELD[_n] = (1030 + (_i % 4) * 254, 508 + (_i // 4) * 254, 250, 250)
FELD["flanke"] = (0, 1260, 2048, 60)           # Reifenflanke mit Schrift, ein Stück des Umfangs
FELD["lauf"] = (0, 1330, 2048, 80)             # Lauffläche Straßenreifen
FELD["display"] = (0, 1420, 200, 140)
FELD["flasche"] = (210, 1420, 300, 220)
FELD["handy"] = (520, 1420, 170, 90)


# ------------------------------------------------------------------ Bild
def text_maske(text, hoehe):
    """Schrift als Maske (Blenders eingebaute Schrift), hoehe in Pixeln"""
    s = bpy.data.scenes.new("t")
    c = bpy.data.curves.new("t", "FONT")
    c.body, c.size, c.space_character, c.offset = text, 1, 1.05, .018
    o = bpy.data.objects.new("t", c)
    s.collection.objects.link(o)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(o)
    v = np.array([p.co[:2] for p in me.vertices])
    me.calc_loop_triangles()
    lo, hi = v.min(0), v.max(0)
    k = hoehe / (hi[1] - lo[1])
    w, h = int((hi[0] - lo[0]) * k) + 2, int(hoehe) + 2
    ss = 4
    a = np.zeros((h * ss, w * ss), bool)
    p = (v - lo) * k * ss + ss
    for t in me.loop_triangles:
        q = p[list(t.vertices)]
        x0, y0 = np.floor(q.min(0)).astype(int)
        x1, y1 = np.ceil(q.max(0)).astype(int) + 1
        gy, gx = np.mgrid[y0:min(y1, h * ss), x0:min(x1, w * ss)] + .5
        e = [(q[(i + 1) % 3][0] - q[i][0]) * (gy - q[i][1]) - (q[(i + 1) % 3][1] - q[i][1]) * (gx - q[i][0]) for i in range(3)]
        a[y0:min(y1, h * ss), x0:min(x1, w * ss)] |= (np.minimum(np.minimum(*e[:2]), e[2]) >= 0) | (np.maximum(np.maximum(*e[:2]), e[2]) <= 0)
    bpy.data.objects.remove(o)
    bpy.data.scenes.remove(s)
    return a.reshape(h, ss, w, ss).mean((1, 3))[::-1].astype(np.float32)


def bilder():
    rng = np.random.default_rng(11)
    f, h, r = np.full((B, B, 3), .1, np.float32), np.zeros((B, B), np.float32), np.full((B, B), .5, np.float32)
    def rausch(hh, ww, rad):
        fy, fx = np.fft.fftfreq(hh)[:, None], np.fft.fftfreq(ww)[None]
        a = np.fft.ifft2(np.fft.fft2(rng.standard_normal((hh, ww))) * np.exp(-2 * np.pi ** 2 * rad * rad * (fx * fx + fy * fy))).real
        return (a / a.std()).astype(np.float32)
    def sl(n):
        x, y, w, hh = FELD[n]
        return np.s_[y:y + hh, x:x + w]
    def feld(n, rgb, rau, hoch=0.0, rad=1.0):
        a = sl(n)
        hh, ww = FELD[n][3], FELD[n][2]
        k = rausch(hh, ww, rad)
        f[a] = np.clip(np.asarray(rgb, np.float32) * (1 + .05 * k + .04 * rausch(hh, ww, 18))[..., None], 0, 1)
        r[a], h[a] = np.clip(rau + .04 * rausch(hh, ww, 12), .05, 1), hoch * k * .3
        return a, np.mgrid[0:hh, 0:ww].astype(np.float32)
    def stempel(n, maske, x, y, rgb, rau=None, hoch=0.0):
        X, Y = FELD[n][0] + int(x), FELD[n][1] + int(y)
        m = maske[:, :max(0, FELD[n][2] - int(x))]
        a = np.s_[Y:Y + m.shape[0], X:X + m.shape[1]]
        f[a] = f[a] * (1 - m[..., None]) + np.asarray(rgb, np.float32) * m[..., None]
        if rau is not None:
            r[a] = r[a] * (1 - m) + rau * m
        h[a] += hoch * m
    LACK = {"berg_rot": ((.028, .029, .032), (.72, .05, .04)), "berg_gruen": ((.030, .032, .033), (.30, .72, .10)), "berg_blau": ((.05, .09, .17), (.85, .87, .88)),
            "stadt_blau": ((.42, .62, .72), (.95, .96, .96)), "stadt_weiss": ((.86, .86, .83), (.10, .30, .40))}
    for n, (lack, akzent) in LACK.items():
        matt = .42 if n.startswith("berg") else .22
        feld("lack_" + n, lack, matt, .10, .7)
        feld("rohr_" + n, lack, matt, .10, .7)
        t = text_maske("WAKEPORT", 44)
        for seite in (0, 1):                                              # links und rechts am Rohr, je halber Umfang
            y = 63 - 22 + seite * 125
            stempel("rohr_" + n, t if seite == 0 else t[::-1, ::-1], 380 - t.shape[1] / 2, y, akzent, .35, .3)
            streif = np.zeros((125, 760), np.float32)
            gy, gx = np.mgrid[0:125, 0:760]
            schraeg = gx + (gy - 62) * (.8 if seite == 0 else -.8)
            for a0, b0 in ((40, 74), (84, 98), (106, 112)):
                streif = np.maximum(streif, np.clip(np.minimum(schraeg - a0, b0 - schraeg), 0, 1))
            stempel("rohr_" + n, streif, 0, seite * 125, akzent, .35)
        # Steinschlag und Schrammen
        a = sl("rohr_" + n)
        for _ in range(60):
            y, x = rng.integers(2, 246), rng.integers(2, 755)
            f[a][y:y + 2, x:x + rng.integers(1, 5)] = np.clip(np.asarray(lack) * 1.6 + .12, 0, .8)
    a, g = feld("schwarz", (.035, .036, .039), .48, .25, .8)
    a, g = feld("gummi", (.040, .040, .041), .88, .5, .9)
    a, g = feld("stahl", (.60, .61, .62), .26); f[a] *= (1 + .06 * np.sin(g[0] * 1.9 + rausch(250, 250, 6)))[..., None]; h[a] = .12 * np.sin(g[0] * 1.9)
    a, g = feld("alu", (.40, .41, .43), .38, .12, .8)
    a, g = feld("kette", (.33, .32, .30), .35)                            # Glieder: 12,7 mm Teilung, quer 250 px = eine Kettenbreite wiederholt
    p = (g[1] / (S * .0127)) % 1
    loch = np.clip(1 - np.abs(np.hypot((p - .5) * 11.4, ((g[0] % 25) - 12.5) * .55) - 0) / 3.2, 0, 1)
    luecke = (np.abs(p - 0) < .10) | (np.abs(p - 1) < .10)
    f[a] *= (1 - .75 * luecke * (np.abs((g[0] % 25) - 12.5) > 5))[..., None]; f[a] = f[a] * (1 - .5 * loch[..., None]); h[a] = -1.2 * luecke + 1.0 * loch
    a, g = feld("griff", (.042, .042, .044), .92); q = ((g[1] % 12) < 7) & ((g[0] % 14) < 10); h[a] = 1.8 * q; f[a] *= (.75 + .25 * q)[..., None]
    a, g = feld("sattel", (.045, .045, .048), .62, .5, 1.4); naht = np.abs(((g[0] + 60) % 125) - 62) < 1.3; f[a][naht & ((g[1] % 9) < 6)] = (.5, .08, .06); h[a] -= 1.0 * naht
    a, g = feld("akku", (.030, .031, .034), .36, .15, .9); fuge = (np.abs((g[1] % 125) - 62) < 1.2); h[a] -= 2.5 * fuge; f[a][fuge] *= .3
    for i in range(5):                                                    # Ladeanzeige
        f[a][20:28, 20 + i * 13:29 + i * 13], r[a][20:28, 20 + i * 13:29 + i * 13] = ((.25, .85, .35) if i < 4 else (.10, .12, .10)), .2
    a, g = feld("felge", (.048, .049, .052), .34, .1, .8)
    a, g = feld("tasche", (.055, .056, .060), .93); h[a] = .9 * np.sin(g[0] * 1.6) * np.sin(g[1] * 1.6); f[a] *= (1 + .12 * np.sin(g[0] * 1.6) * np.sin(g[1] * 1.6))[..., None]
    for n, rgb in (("rot", (.68, .045, .035)), ("gruen", (.26, .66, .09)), ("blau", (.10, .32, .62))):
        feld(n, rgb, .34, .12, .8)
    a, g = feld("licht", (.92, .94, .95), .08); f[a] *= (.80 + .2 * (np.abs((g[1] % 16) - 8) > 2))[..., None]; h[a] = .8 * np.sin(g[1] * TAU / 16)
    a, g = feld("ruecklicht", (.62, .02, .02), .12); raute = np.abs(np.sin(g[1] * .35) * np.sin(g[0] * .35)); f[a] *= (.6 + .6 * raute)[..., None]; h[a] = raute
    a, g = feld("bremsscheibe", (.58, .59, .60), .24)                     # Bohrungen: v = Radius
    l = np.hypot(((g[1] + (g[0] // 16) * 8) % 24) - 12, (g[0] % 16) - 8) < 4.2
    f[a][l] = (.04, .04, .04); h[a] = -2.0 * l
    a, g = feld("flanke", (.050, .050, .051), .82, .25, .8)
    t = text_maske("WAKEPORT  TRAIL", 26)
    for x in (120, 1100):
        stempel("flanke", t, x, 17, (.55, .55, .54), .7, 1.0)
    h[a] += .8 * (np.abs((g[0] % 56) - 4) < 1.5)
    a, g = feld("lauf", (.045, .045, .046), .9)
    q = np.abs(((g[1] + np.abs(g[0] - 40) * .9) % 32) - 16) < 3.4
    rille = q | (np.abs(np.abs(g[0] - 40) - 12) < 2.2)
    h[a] = -3.0 * rille; f[a] *= (1 - .45 * rille)[..., None]
    a, g = feld("display", (.018, .020, .024), .10)
    f[a][8:132, 8:192] = (.05, .07, .09)
    for text, hh, x, y, rgb in (("25", 46, 24, 22, (.9, .95, .97)), ("km/h", 13, 96, 52, (.7, .75, .78)), ("TURBO", 15, 24, 82, (.35, .9, .45)), ("78 %", 15, 124, 82, (.9, .95, .97))):
        stempel("display", text_maske(text, hh), x, y, rgb)
    f[a][108:116, 24:150], f[a][108:116, 150:176] = (.30, .85, .40), (.16, .18, .20)
    a, g = feld("flasche", (.25, .62, .12), .42, .15, 2)
    t = text_maske("WAKEPORT", 34)
    stempel("flasche", t, 20, 60, (.95, .96, .94), .4, .4)
    a, g = feld("handy", (.012, .013, .016), .07)
    f[a][6:84, 6:164] = (.12, .22, .16); weg = np.abs(g[0] - 45 - 18 * np.sin(g[1] * .06)) < 3; f[a][weg] = (.25, .65, .95)
    gx, gy = np.gradient(h, axis=1), np.gradient(h, axis=0)
    n = np.dstack([-gx * .9, gy * .9, np.ones_like(h)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return f, n * .5 + .5, np.repeat(r[..., None], 3, 2)


def bild(name, a, pfad, farbig):
    im = bpy.data.images.new(name, B, B, alpha=False)
    im.colorspace_settings.name = "sRGB" if farbig else "Non-Color"
    p = np.ones((B, B, 4), np.float32)
    p[..., :3] = np.clip(a[::-1], 0, 1)
    im.pixels.foreach_set(p.ravel())
    bpy.context.scene.render.image_settings.quality = 93
    im.file_format, im.filepath_raw = "JPEG", pfad
    im.save()
    im.source = "FILE"
    im.reload()
    im.pack()
    return im


def material(farbe, relief, rau):
    m = bpy.data.materials.new("Ebike")
    m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Roughness"].default_value = .45
    def tex(im):
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = im
        return t
    t = tex(farbe)
    nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
    m["farbbild"] = t.name                                                # nur dieses Bild geht ins glb (master.py)
    nt.links.new(tex(rau).outputs["Color"], b.inputs["Roughness"])
    k = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tex(relief).outputs["Color"], k.inputs["Color"])
    nt.links.new(k.outputs["Normal"], b.inputs["Normal"])
    return m


# ------------------------------------------------------------------ Netz
class Netz:
    def __init__(s, fein):
        s.fein, s.v, s.f, s.uv, s.glatt = fein, [], [], [], []
        s.marke = [("rahmen", 0)]                  # ab welcher Fläche welches bewegliche Teil beginnt

    def teil(s, name):
        """ab hier gehört alles zu diesem beweglichen Teil (nur für den Bau in Teilen, ändert das Netz nicht)"""
        s.marke.append((name, len(s.f)))

    def p(s, q):
        s.v.append(tuple(q))
        return len(s.v) - 1

    def flaeche(s, idx, feld, uv, glatt=True):
        """uv in Pixeln des Felds, wird ins Feld geschoben (Felder wiederholen sich nicht, darum je Fläche)"""
        x, y, w, h = FELD[feld]
        us, vs = [a for a, _ in uv], [b for _, b in uv]
        du = math.floor(min(us) / (w - 8)) * (w - 8) if min(us) < 0 or max(us) > w - 4 else 0
        dv = math.floor(min(vs) / (h - 8)) * (h - 8) if min(vs) < 0 or max(vs) > h - 4 else 0
        if max(us) - du > w - 4:
            du = min(us) - 4
        if max(vs) - dv > h - 4:
            dv = min(vs) - 4
        s.f.append(tuple(idx))
        s.uv.append([((x + min(max(a - du, 2), w - 2)) / B, 1 - (y + min(max(b - dv, 2), h - 2)) / B) for a, b in uv])
        s.glatt.append(glatt)

    def rohr(s, pfad, r, feld, n=None, flach=1.0, deckel=True, auf=None, ganz=False):
        """Rohr entlang pfad; r = Zahl oder je Punkt; flach = Breite quer (y) zu Höhe; ganz: das Bild einmal ringsum und einmal längs"""
        pfad = [Vector(p) for p in pfad]
        n = n or (12 if s.fein else 5)
        if not s.fein:
            n = min(n, 6)
        rr = r if isinstance(r, (list, tuple)) else [r] * len(pfad)
        ringe, lang, a = [], [0.0], None
        for i, p in enumerate(pfad):
            t = (pfad[min(i + 1, len(pfad) - 1)] - pfad[max(i - 1, 0)]).normalized()
            if a is None:
                a = LINKS if auf is None else Vector(auf)
                if abs(a.dot(t)) > .9:
                    a = Vector((1, 0, 0))
            a = (a - t * a.dot(t)).normalized()
            b = t.cross(a)
            ringe.append([s.p(p + a * rr[i] * flach * math.cos(TAU * k / n) + b * rr[i] * math.sin(TAU * k / n)) for k in range(n)])
            if i:
                lang.append(lang[-1] + (p - pfad[i - 1]).length)
        um = TAU * max(rr) * S
        B_, H_ = FELD[feld][2:]
        for i in range(len(pfad) - 1):
            for k in range(n):
                if ganz:
                    u = [4 + (B_ - 8) * lang[j] / lang[-1] for j in (i, i + 1)]
                    v = [4 + (H_ - 8) * (((k + q) / n + .25) % 1 if ((k + .5) / n + .25) % 1 + .5 / n < 1 or q == 0 else 1) for q in (0, 1)]
                    if v[1] < v[0]:
                        v[1] = H_ - 4
                else:
                    u = [lang[i] * S, lang[i + 1] * S]
                    v = [um * k / n, um * (k + 1) / n]
                s.flaeche([ringe[i][k], ringe[i + 1][k], ringe[i + 1][(k + 1) % n], ringe[i][(k + 1) % n]], feld, [(u[0], v[0]), (u[1], v[0]), (u[1], v[1]), (u[0], v[1])])
        if deckel:
            for ring, rad in ((ringe[0], rr[0]), (ringe[-1], rr[-1])):
                s.flaeche(ring, feld, [(60 + rad * S * math.cos(TAU * k / n), 60 + rad * S * math.sin(TAU * k / n)) for k in range(n)], False)

    def dreh(s, mitte, profil, feld, n=32, zu=False, bogen=(0, 1), glatt=True, v0=None, umfang=None):
        """Drehkörper um die y-Achse durch mitte; profil = [(Radius, y), …]; zu = Profil geschlossen; bogen = Anteil des Kreises;
        umfang = so viele Pixel einmal ringsum (negativ = gespiegelt)"""
        if not s.fein:
            n = max(8, n // 3)
        mitte = Vector(mitte)
        voll = bogen == (0, 1)
        m = n if voll else max(3, int(n * (bogen[1] - bogen[0])))
        w = [TAU * (bogen[0] + (bogen[1] - bogen[0]) * i / m) for i in range(m if voll else m + 1)]
        ringe = [[s.p(mitte + Vector((q * math.cos(a), y, q * math.sin(a)))) for q, y in profil] for a in w]
        weg = [0.0]
        for (a, b), (c, d) in zip(profil, profil[1:] + profil[:1]):
            weg.append(weg[-1] + math.hypot(c - a, d - b))
        rad = max(q for q, _ in profil)
        for i in range(m):
            j = (i + 1) % len(ringe)
            u0, u1 = i / m * TAU * rad * S * (bogen[1] - bogen[0]), (i + 1) / m * TAU * rad * S * (bogen[1] - bogen[0])
            if umfang:
                u0, u1 = umfang * i / m, umfang * (i + 1) / m
            for k in range(len(profil) if zu else len(profil) - 1):
                l = (k + 1) % len(profil)
                a, b = (v0 or 0) + weg[k] * S, (v0 or 0) + weg[k + 1] * S
                s.flaeche([ringe[i][k], ringe[j][k], ringe[j][l], ringe[i][l]], feld, [(u0, a), (u1, a), (u1, b), (u0, b)], glatt)

    def scheibe(s, mitte, r, y0, y1, feld, n=24, zacken=0.0):
        """flache Scheibe mit Rand (Kettenblatt, Ritzel, Deckel)"""
        if not s.fein:
            n, zacken = 10, 0.0
        c = Vector(mitte)
        q = [r - (zacken if i % 2 else 0) for i in range(n)]
        a, b = ([s.p(c + Vector((q[i] * math.cos(TAU * i / n), y, q[i] * math.sin(TAU * i / n)))) for i in range(n)] for y in (y0, y1))
        uv = [(125 + q[i] * S * math.cos(TAU * i / n), 125 + q[i] * S * math.sin(TAU * i / n)) for i in range(n)]
        s.flaeche(a, feld, uv, False)
        s.flaeche(b[::-1], feld, uv[::-1], False)
        for i in range(n):
            j = (i + 1) % n
            s.flaeche([a[i], a[j], b[j], b[i]], feld, [(i * 8, 4), (i * 8 + 8, 4), (i * 8 + 8, 4 + abs(y1 - y0) * S), (i * 8, 4 + abs(y1 - y0) * S)], False)

    def quader(s, mitte, masse, feld, x=(1, 0, 0), z=(0, 0, 1), fase=0.0, bild_auf=None):
        """Kasten mit gefasten Kanten; bild_auf = (Feld, Seite "+z"/"-x"…): diese Seite zeigt ein ganzes Feld"""
        x, z = Vector(x).normalized(), Vector(z).normalized()
        y = z.cross(x).normalized()
        z = x.cross(y)
        M, c = Matrix((x, y, z)).transposed(), Vector(mitte)
        h = [m / 2 for m in masse]
        fase = min(fase, min(h) * .9) if s.fein else 0.0
        ecken = {}
        def e(ax, sx, sy, sz):
            """Ecke der Fläche mit Achse ax"""
            g = (sx, sy, sz)
            k = (ax, g)
            if k not in ecken:
                ecken[k] = s.p(c + M @ Vector([g[i] * (h[i] - (0 if i == ax else fase)) for i in range(3)]))
            return ecken[k]
        V = (-1, 1)
        for ax in range(3):
            o = [i for i in range(3) if i != ax]
            for t in V:
                q = []
                for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    g = [0, 0, 0]
                    g[ax], g[o[0]], g[o[1]] = t, a, b
                    q.append((e(ax, *g), a, b))
                name = ("-" if t < 0 else "+") + "xyz"[ax]
                if bild_auf and bild_auf[1] == name:
                    F = FELD[bild_auf[0]]
                    # Blick von außen: rechts und oben im Bild
                    oben = {"z": (1, 0), "x": (0, 1), "y": (0, 1)}["xyz"[ax]]
                    uv = []
                    for _i, a, b in q:
                        if ax == 2:
                            hoch, rechts = a, -b
                        elif ax == 0:
                            hoch, rechts = b, a * t
                        else:
                            hoch, rechts = b, -a * t
                        uv.append((3 + (F[2] - 6) * (rechts + 1) / 2, 3 + (F[3] - 6) * (1 - hoch) / 2))
                    s.flaeche([i for i, _, _ in q], bild_auf[0], uv, False)
                else:
                    s.flaeche([i for i, _, _ in q], feld, [((a + 1) * h[o[0]] * S + 6, (b + 1) * h[o[1]] * S + 6) for _i, a, b in q], False)
        if fase:
            for ax in range(3):                                           # Kanten längs ax
                o = [i for i in range(3) if i != ax]
                for a in V:
                    for b in V:
                        q = []
                        for t, wer in ((-1, o[0]), (1, o[0]), (1, o[1]), (-1, o[1])):
                            g = [0, 0, 0]
                            g[ax], g[o[0]], g[o[1]] = t, a, b
                            q.append(e(wer, *g))
                        s.flaeche(q, feld, [(6, 6), (6 + h[ax] * 2 * S, 6), (6 + h[ax] * 2 * S, 12), (6, 12)], False)
            for a in V:
                for b in V:
                    for t in V:
                        s.flaeche([e(i, a, b, t) for i in range(3)], feld, [(6, 6), (12, 6), (6, 12)], False)

    def platte(s, umriss, y0, y1, feld, fase=0.004):
        """ausgestanzte Form in der x-z-Ebene von y0 bis y1, Kanten gefast"""
        c = Vector((sum(p[0] for p in umriss) / len(umriss), 0, sum(p[1] for p in umriss) / len(umriss)))
        def ring(y, k):
            return [s.p((c.x + (x - c.x) * k, y, c.z + (z - c.z) * k)) for x, z in umriss]
        k = 1 - fase / max(math.hypot(x - c.x, z - c.z) for x, z in umriss) * 1.6
        r = [ring(y0, k), ring(y0 + fase, 1), ring(y1 - fase, 1), ring(y1, k)] if s.fein else [ring(y0, 1), ring(y1, 1)]
        n = len(umriss)
        uv = [((x - c.x) * S + 125, 125 - (z - c.z) * S) for x, z in umriss]
        s.flaeche(r[0], feld, uv, False)
        s.flaeche(r[-1][::-1], feld, uv[::-1], False)
        for a, b in zip(r, r[1:]):
            for i in range(n):
                j = (i + 1) % n
                l = math.dist(umriss[i], umriss[j]) * S
                s.flaeche([a[i], a[j], b[j], b[i]], feld, [(4, 4), (4 + l, 4), (4 + l, 40), (4, 40)], False)

    def drehe(s, ab, M):
        s.v[ab:] = [tuple(M @ Vector(p)) for p in s.v[ab:]]

    def bauen(s, name, mat):
        me = bpy.data.meshes.new(name)
        me.from_pydata(s.v, [], s.f)
        me.uv_layers.new(name="UVMap").data.foreach_set("uv", [c for f in s.uv for p in f for c in p])
        me.polygons.foreach_set("use_smooth", s.glatt)
        me.materials.append(mat)
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
        bm.to_mesh(me)
        bm.free()
        me["bauskript"] = "build_ebike"
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        return o

    def bauen_teile(s, name, mat):
        """je bewegliches Teil ein eigenes Netz NAME__TEIL, alle im Raum des Rads"""
        wem = []
        for (t, ab), (_t, bis) in zip(s.marke, s.marke[1:] + [("", len(s.f))]):
            wem += [t] * (bis - ab)
        ganz = (s.v, s.f, s.uv, s.glatt)
        obs = []
        for t in dict.fromkeys(wem):
            neu, s.v, s.f, s.uv, s.glatt = {}, [], [], [], []
            for i, fl in enumerate(ganz[1]):
                if wem[i] != t:
                    continue
                for k in fl:
                    if k not in neu:
                        neu[k] = len(s.v)
                        s.v.append(ganz[0][k])
                s.f.append(tuple(neu[k] for k in fl))
                s.uv.append(ganz[2][i])
                s.glatt.append(ganz[3][i])
            obs.append(s.bauen(name + "__" + t, mat))
        s.v, s.f, s.uv, s.glatt = ganz
        return obs


def kurve(*p, n=6):
    """glatte Kurve durch die Punkte"""
    p = [Vector(q) for q in p]
    q = [p[0] * 2 - p[1], *p, p[-1] * 2 - p[-2]]
    return [.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)
            for a, b, c, d in zip(q, q[1:], q[2:], q[3:]) for t in [i / n for i in range(n)]] + [p[-1]]


# ------------------------------------------------------------------ Teile
def rad(n, x, r, dick, vorn, stollen, felge="felge", nabe="schwarz"):
    """Laufrad: Reifen (r = außen), Felge, Speichen, Nabe, Bremsscheibe links"""
    c = Vector((x, 0, r))
    ri = r - dick * .92                                                    # Reifensitz
    k = 9 if n.fein else 5
    prof = [(ri + dick * .46 - math.cos(math.pi * (.10 + .80 * i / (k - 1)) - math.pi / 2 + math.pi / 2) * 0 + dick * .46 * math.sin(math.pi * i / (k - 1)) * 1.0 - dick * .30 * (1 - math.sin(math.pi * i / (k - 1))),
             -dick * .5 * math.cos(math.pi * i / (k - 1)) * (1.0 if 0 < i < k - 1 else .62)) for i in range(k)]
    a = len(prof) // 3
    nn = 64 if n.fein else 24
    n.dreh(c, prof[:a + 1], "flanke", nn, v0=6, umfang=2040)
    n.dreh(c, prof[a:-a], "lauf" if not stollen else "gummi", nn, v0=8)
    n.dreh(c, prof[-a - 1:][::-1], "flanke", nn, v0=6, umfang=-2040)
    if stollen and n.fein:
        anz = 58
        for i in range(anz):
            w = TAU * i / anz
            aus, tang = Vector((math.cos(w), 0, math.sin(w))), Vector((-math.sin(w), 0, math.cos(w)))
            for y, b, l, h, dreh in (((-.0105, .015, .018, .0055, .15), (.0105, .015, .018, .0055, -.15)) if i % 2 else ((0, .021, .014, .005, 0),)):
                n.quader(c + aus * (r - .0005) + LINKS * y, (l, b, h * 2), "gummi", tang + LINKS * dreh, aus)
            for sy in (-1, 1):
                q = (aus * .72 + LINKS * sy * .70).normalized()
                n.quader(c + aus * (r - dick * .165) + LINKS * sy * dick * .40, (.016 if i % 2 else .022, .013, .011), "gummi", tang, q)
    b = dick * .27
    n.dreh(c, [(ri - .001, -b), (ri + .004, -b - .003), (ri + .004, -b - .001), (ri - .016, -b * .8), (ri - .024, -.006), (ri - .024, .006), (ri - .016, b * .8), (ri + .004, b + .001), (ri + .004, b + .003), (ri - .001, b)], felge, nn)
    motor = .032
    n.dreh(c, [(.006, -.058), (.020, -.056), (.026, -.040), (.016, -.030), (.016, .026), (.030, .034), (.030, .042), (.018, .056), (.006, .058)], nabe, 20)
    m = 28 if n.fein else 10
    for i in range(m):
        w, sy = TAU * i / m, 1 if i % 2 else -1
        v = w + (.55 if (i // 2) % 2 else -.55)
        n.rohr([c + Vector((.026 * math.cos(v), sy * .036, .026 * math.sin(v))), c + Vector(((ri - .020) * math.cos(w), sy * .002, (ri - .020) * math.sin(w)))], .0012 if n.fein else .0022, "stahl", 3, deckel=False)
    # Bremsscheibe links
    R = .090 if stollen else .080
    for y in (.047, .0495):
        n.dreh(c, [(R, y), (R - .015, y)], "bremsscheibe", 40)
    n.dreh(c, [(R, .047), (R, .0495)], "stahl", 40)
    if n.fein:
        for i in range(6):
            w = TAU * i / 6
            n.rohr([c + Vector((.026 * math.cos(w), .048, .026 * math.sin(w))), c + Vector(((R - .012) * math.cos(w + .45), .048, (R - .012) * math.sin(w + .45)))], .0028, "schwarz", 4, deckel=False)
    n.rohr([c - LINKS * .072, c + LINKS * .072], .0075, "schwarz", 8)
    # Ventil
    if n.fein:
        n.rohr([c + Vector((0, 0, -ri + .02)), c + Vector((0, 0, -ri + .055))], .003, "stahl", 6)


def antrieb(n, tret, hinten, kurbel, blatt, akzent, winkel=-.35):
    """Kettenblatt, Kurbeln, Pedale, Kassette, Kette, Schaltwerk; rechts = -y"""
    t, h = Vector(tret), Vector(hinten)
    y = -.062
    n.teil("kurbel")
    n.scheibe(t, blatt, y - .0015, y + .0015, "schwarz", 72, .0055)
    n.dreh(t, [(blatt - .010, y - .003), (blatt - .022, y - .003), (blatt - .022, y + .003)], akzent, 36)
    n.dreh(t, [(.020, y - .008), (.036, y - .006), (.036, y + .006)], "schwarz", 20)
    n.teil("rahmen")
    ritzel = [.028, .033, .038, .044, .050, .057, .064, .071, .078, .086] if kurbel > .16 else [.032, .037, .043, .049, .056, .063, .070]
    for i, r in enumerate(ritzel if n.fein else ritzel[::4]):
        yy = -.074 + i * (.030 / len(ritzel)) * (1 if n.fein else 4)
        n.scheibe(h, r, yy - .0009, yy + .0009, "stahl", 2 * int(r * 500), .004)
    lauf = ritzel[4]
    yk = -.0635
    d = (t - h)
    L = math.hypot(d.x, d.z)
    al = math.atan2(d.z, d.x)
    be = math.asin((blatt - lauf) / L)
    oben = lambda c, r: c + Vector((r * math.cos(al + math.pi / 2 + be), yk, r * math.sin(al + math.pi / 2 + be)))
    def band(p):
        n.rohr(p, .0042, "kette", 4, flach=.9, deckel=False)
    band([oben(h, lauf), oben(t, blatt)])
    umr = [t + Vector((blatt * math.cos(w), yk, blatt * math.sin(w))) for w in [al + math.pi / 2 + be - (math.pi + be * 2) * i / 14 for i in range(15)]]
    band(umr)
    band([h + Vector((lauf * math.cos(w), yk, lauf * math.sin(w))) for w in [al + math.pi / 2 + math.pi * .95 * i / 8 for i in range(9)]])
    r1, r2 = h + Vector((.028, yk, -.095)), h + Vector((.052, yk, -.165 if kurbel > .16 else -.150))
    r1.y = r2.y = yk
    band([h + Vector((lauf * math.cos(al + math.pi * 1.42), yk, lauf * math.sin(al + math.pi * 1.42))), r1 + Vector((.018, 0, .004)), r1 + Vector((.012, 0, -.018)), r2 + Vector((-.020, 0, .006)), r2 + Vector((-.006, 0, -.020)), umr[-1]])
    for q in (r1, r2):
        n.scheibe((q.x, 0, q.z), .019, yk - .003, yk + .003, "schwarz", 24, .003)
    n.platte([(r1.x - .012, r1.z + .016), (r1.x + .012, r1.z + .010), (r2.x + .012, r2.z - .010), (r2.x - .010, r2.z - .012)], yk - .010, yk - .005, "schwarz", .001)
    n.quader(h + Vector((.008, yk - .014, -.055)), (.040, .026, .060), "schwarz", (1, 0, -.4), fase=.006)
    # Kurbeln und Pedale
    n.teil("kurbel")
    n.rohr([t - LINKS * .078, t + LINKS * .078], .014, "stahl", 14)
    for sy, w in ((-1, winkel), (1, winkel + math.pi)):
        e = Vector((math.cos(w), 0, math.sin(w))) * kurbel
        a = t + LINKS * sy * .078
        n.teil("kurbel")
        n.rohr([a, a + e * .5 + LINKS * sy * .006, a + e + LINKS * sy * .012], [.0165, .0125, .0145], "schwarz", 10, flach=.62)
        n.scheibe((a.x, 0, a.z), .013, a.y + sy * .004, a.y + sy * .012, "stahl", 16)
        m = a + e + LINKS * sy * .070
        n.teil("pedal_l" if sy > 0 else "pedal_r")
        n.rohr([a + e, m + LINKS * sy * .045], .006, "stahl", 8)
        if n.fein:
            for dx in (-.045, .045):
                n.quader(m + Vector((dx, 0, 0)), (.014, .098, .017), akzent, fase=.004)
            for dy in (-.044, -.0, .044):
                n.quader(m + Vector((0, dy, 0)), (.082, .012, .015), akzent, fase=.003)
            for dx in (-.045, .045):
                for dy in (-.038, -.013, .013, .038):
                    n.rohr([m + Vector((dx, dy, -.012)), m + Vector((dx, dy, .012))], .0018, "stahl", 5)
        else:
            n.quader(m, (.10, .10, .016), akzent)
    n.teil("rahmen")


def sattel(n, ort, breit, lang):
    """gepolsterter Sattel: Querschnitte von hinten nach vorn"""
    o = Vector(ort)
    m, k = (16, 14) if n.fein else (6, 6)
    ringe = []
    for i in range(m + 1):
        t = i / m
        b = breit / 2 * ((1 - t) ** 1.25 * .84 + .20 * (1 - t ** 6) + .02) * min(1, .55 + t * 9) if t < 1 else breit * .02
        x, z = -lang * .5 + lang * t, .012 * (2 * t - 1) ** 2 + (.010 if t < .2 else 0) * (1 - t * 5)
        d = .034 * (.6 + .4 * math.sin(math.pi * min(1, .25 + t * .7)))
        ring = []
        for j in range(k):
            w = TAU * j / k
            c, s_ = math.cos(w), math.sin(w)
            mulde = -.009 * math.exp(-(c * 3.0) ** 2) * (1 if s_ > 0 else 0) * math.sin(math.pi * t)
            ring.append(n.p(o + Vector((x, b * math.copysign(abs(c) ** .8, c), z + (d * .5 * s_ if s_ > 0 else d * .75 * s_) + mulde))))
        ringe.append(ring)
    for i in range(m):
        for j in range(k):
            l = (j + 1) % k
            n.flaeche([ringe[i][j], ringe[i + 1][j], ringe[i + 1][l], ringe[i][l]], "sattel", [(i * lang / m * S, j * 16), ((i + 1) * lang / m * S, j * 16), ((i + 1) * lang / m * S, j * 16 + 16), (i * lang / m * S, j * 16 + 16)])
    for r in (ringe[0], ringe[-1]):
        n.flaeche(r, "sattel", [(60 + 20 * math.cos(TAU * j / k), 60 + 20 * math.sin(TAU * j / k)) for j in range(k)])
    for sy in (-1, 1):                                                    # Gestell
        n.rohr(kurve(o + Vector((-lang * .36, sy * .035, -.022)), o + Vector((-lang * .16, sy * .022, -.046)), o + Vector((lang * .12, sy * .020, -.046)), o + Vector((lang * .38, sy * .008, -.018)), n=4 if n.fein else 1), .0035, "stahl", 6)


def griffe(n, mitte, halb, rueck, hoch, akzent, breit=.0159):
    """Lenker mit Griffen, Bremshebeln, Schalthebel, Fernbedienung; gibt die Griffpunkte zurück"""
    m = Vector(mitte)
    p = [m + Vector((-rueck * a, sy * halb * b, hoch * c)) for sy, a, b, c in ((1, 1, 1, 1), (1, .55, .62, 1), (1, .05, .22, .15), (1, 0, .0, 0), (-1, .05, .22, .15), (-1, .55, .62, 1), (-1, 1, 1, 1))]
    linie = kurve(*p, n=4 if n.fein else 1)
    n.rohr(linie, .0118, "schwarz", 10)
    griff = []
    for sy, e, i in ((1, p[0], p[1]), (-1, p[-1], p[-2])):
        ri = (i - e).normalized()
        n.rohr([e, e + ri * .004, e + ri * .126, e + ri * .130], [.0150, .0168, .0160, .0140], "griff", 14)
        for a in (.0, .122):
            n.rohr([e + ri * a, e + ri * (a + .010)], .0178, akzent if a else "schwarz", 14)
        griff.append(e + ri * .065)
        s0 = e + ri * .165                                                # Bremsgriff
        n.rohr([s0 - ri * .010, s0 + ri * .010], .0175, "schwarz", 10)
        n.rohr([s0 + Vector((.012, 0, -.004)), s0 + Vector((.034, 0, -.010)) - ri * -.030], [.009, .012], "schwarz", 8)
        n.rohr(kurve(s0 + Vector((.032, 0, -.012)), s0 + Vector((.045, 0, -.018)) - ri * .040, s0 + Vector((.040, 0, -.022)) - ri * .105, n=4 if n.fein else 1), [.0045] * (9 if n.fein else 3), "schwarz", 6, flach=.8)
        n.quader(e + ri * .200 + Vector((-.004, 0, -.018)), (.030, .026, .022), "schwarz", fase=.004)
        if n.fein:
            n.rohr(kurve(s0 + Vector((.034, -sy * .036, -.010)), m + Vector((.105, sy * .10, -.02)), m + Vector((.085, sy * .025, -.13)), m + Vector((.02, sy * .022, -.24)), n=7), .0026, "gummi", 6)
    return griff


def beleuchtung(n, vorn, hinten):
    v, h = Vector(vorn), Vector(hinten)
    n.rohr([v - Vector((.030, 0, 0)), v - Vector((.012, 0, 0)), v], [.010, .019, .021], "schwarz", 14)
    n.scheibe_x(v + Vector((.001, 0, 0)), .018, "licht")
    n.quader(h, (.014, .055, .030), "ruecklicht", fase=.004)


def scheibe_x(n, mitte, r, feld):
    c, k = Vector(mitte), 14 if n.fein else 6
    q = [n.p(c + Vector((0, r * math.cos(TAU * i / k), r * math.sin(TAU * i / k)))) for i in range(k)]
    n.flaeche(q, feld, [(60 + r * S * math.cos(TAU * i / k), 60 + r * S * math.sin(TAU * i / k)) for i in range(k)], False)


Netz.scheibe_x = scheibe_x


def blech(n, x, r, breit, von, bis):
    """Schutzblech: gewölbter Bogen über dem Rad (Anteile des Kreises)"""
    b = breit / 2
    n.dreh((x, 0, .0), [(0, 0)], "schwarz", 3) if False else None
    n.dreh((x, 0, r[0]), [(r[1], -b), (r[1] + .010, -b * .6), (r[1] + .013, 0), (r[1] + .010, b * .6), (r[1], b), (r[1] - .002, b), (r[1] + .008, b * .58), (r[1] + .011, 0), (r[1] + .008, -b * .58), (r[1] - .002, -b)], "schwarz", 48, True, (von, bis))


def staender(n, oben, fuss):
    n.quader(Vector(oben) + Vector((0, -.004, .004)), (.055, .030, .034), "schwarz", fase=.006)
    n.rohr([oben, Vector(oben).lerp(Vector(fuss), .55), fuss], [.0095, .0085, .0085], "schwarz", 8)
    n.rohr([Vector(fuss) - Vector((.0, 0, -.018)), Vector(fuss)], [.013, .016], "gummi", 8)


def fertig(n, name, mat, neigung):
    if TEILE:
        return n.bauen_teile(name, mat)
    n.drehe(0, Matrix.Rotation(-neigung, 4, "X"))
    return n.bauen(name, mat)


def lenken(n, ab, kopf, achse, grad):
    if TEILE:
        return
    k = Vector(kopf)
    n.drehe(ab, Matrix.Translation(k) @ Matrix.Rotation(math.radians(grad), 4, Vector(achse)) @ Matrix.Translation(-k))


def lenkpunkt(p, kopf, achse, grad, neigung):
    k = Vector(kopf)
    p = k + Matrix.Rotation(math.radians(grad), 3, Vector(achse)) @ (Vector(p) - k)
    return Matrix.Rotation(-math.radians(neigung), 3, "X") @ p


def berg(name, mat, fein):
    """Mountainbike"""
    n = Netz(fein)
    v = name[6:]
    akzent = v.split("_")[1]
    lack, R = "lack_" + v, .372
    hi, vo, tret = Vector((-.585, 0, R)), Vector((.605, 0, R)), Vector((-.145, 0, .345))
    a = Vector((-.407, 0, .914))                                          # Steuerachse, 66 Grad
    krone = vo + a * .52 - Vector((.914, 0, .407)) * .044
    unten, oben = krone + a * .012, krone + a * .125
    sitz = Vector((-.315, 0, .735))
    # Rahmen
    n.rohr([unten - a * .004, unten + a * .02, oben - a * .02, oben + a * .004], [.031, .0275, .0275, .030], lack, 16)
    n.rohr([unten + a * .030 + Vector((-.012, 0, 0)), unten.lerp(tret, .12) + Vector((0, 0, .012)), unten.lerp(tret, .55) + Vector((0, 0, .006)), unten.lerp(tret, .90)],
           [.036, .047, .049, .046], "rohr_" + v, 20, flach=.74, ganz=True)
    n.rohr([oben - a * .030, oben.lerp(sitz, .5) + Vector((0, 0, -.022)), sitz + Vector((.012, 0, -.030))], [.026, .021, .0185], lack, 14, flach=.92)
    n.rohr([tret + Vector((-.030, 0, .055)), sitz], [.024, .0200], lack, 14)
    n.rohr([sitz + Vector((.004, 0, -.012)), sitz + Vector((-.0045, 0, .013))], .0235, "schwarz", 14)
    n.quader(sitz + Vector((-.028, 0, .000)), (.016, .020, .018), "stahl", fase=.003)
    for sy in (-1, 1):
        n.rohr(kurve(tret + Vector((-.050, sy * .034, .010)), tret + Vector((-.17, sy * .056, .012)), hi + Vector((.10, sy * .070, .004)), hi + Vector((.0, sy * .068, .0)), n=4 if fein else 1), [.0135] * 3 + [.011] * 10 if fein else .012, lack, 10, flach=.8)
        n.rohr(kurve(sitz + Vector((.012, sy * .012, -.075)), sitz + Vector((-.06, sy * .046, -.135)), hi + Vector((.03, sy * .068, .045)), hi + Vector((.0, sy * .068, .0)), n=4 if fein else 1), .0092, lack, 8)
        n.platte([(hi.x - .024, hi.z - .018), (hi.x + .026, hi.z - .016), (hi.x + .034, hi.z + .022), (hi.x - .010, hi.z + .032)], sy * .068 - .004, sy * .068 + .004, "schwarz", .0015)
    # Motor mit Deckel und Schrauben, Ladebuchse
    q = [(-.225, .335), (-.205, .290), (-.150, .270), (-.090, .282), (-.040, .325), (-.030, .385), (-.055, .432), (-.115, .445), (-.180, .425), (-.215, .385)]
    n.platte(q, -.052, .052, "schwarz", .010)
    n.scheibe((-.128, 0, .352), .056, .050, .057, "alu", 32)
    n.scheibe((-.128, 0, .352), .040, .056, .060, "schwarz", 28)
    if fein:
        for w in range(5):
            n.scheibe((-.128 + .048 * math.cos(w * TAU / 5), 0, .352 + .048 * math.sin(w * TAU / 5)), .0042, .056, .0595, "stahl", 6)
        n.quader(unten.lerp(tret, .52) + Vector((-.034, 0, .034)), (.20, .046, .012), "akku", (unten - tret), Vector((-.7, 0, .7)), fase=.004)
    antrieb(n, tret, hi, .168, .070, akzent)
    n.teil("hinterrad")
    rad(n, hi.x, R, .060, False, True)
    n.teil("rahmen")
    # Sattelstütze, Sattel, Rücklicht, Steckblech
    kopf = sitz + Vector((-.079, 0, .222))
    n.rohr([sitz + Vector((0, 0, -.02)), kopf], .0152, "schwarz", 14)
    n.rohr([sitz.lerp(kopf, .12), sitz.lerp(kopf, .60)], .0156, "alu", 14)
    n.quader(kopf + Vector((-.004, 0, .008)), (.044, .040, .024), "schwarz", fase=.005)
    sattel(n, kopf + Vector((.005, 0, .062)), .150, .275)
    st = sitz.lerp(kopf, .28)
    n.rohr(kurve(st, st + Vector((-.10, 0, .010)), st + Vector((-.27, 0, .012)), st + Vector((-.46, 0, -.050)), n=4 if fein else 1), [.012] * 4 + [.030] * 9 if fein else [.012, .03, .03, .03], "schwarz", 10, flach=1.0) if False else None
    if v != "berg_blau":
        pf = kurve(st + Vector((-.01, 0, 0)), st + Vector((-.13, 0, .020)), st + Vector((-.29, 0, .012)), st + Vector((-.47, 0, -.055)), n=5 if fein else 1)
        n.band(pf, [.010] + [.036] * (len(pf) - 1), .012, "schwarz")
    # Lenkgruppe
    ab = len(n.v)
    n.teil("lenkung")
    n.rohr([krone - a * .006, krone + a * .012], .030, "schwarz", 16)
    n.quader(krone + Vector((.006, 0, -.012)), (.052, .150, .036), "schwarz", (.914, 0, .407), a, fase=.010)
    for sy in (-1, 1):
        o_, u_ = krone + LINKS * sy * .065 + Vector((.018, 0, -.006)), vo + LINKS * sy * .070 + Vector((-.004, 0, .010))
        n.rohr([o_, o_.lerp(u_, .42)], .0165, "stahl", 14)
        n.rohr([o_.lerp(u_, .36), o_.lerp(u_, .39), o_.lerp(u_, .92), u_], [.0225, .0215, .0190, .0165], "schwarz", 14)
        n.rohr([o_.lerp(u_, .355), o_.lerp(u_, .385)], .0235, akzent, 14)
        n.rohr([o_ + a * .008, o_ + a * .020], .017, akzent if sy < 0 else "schwarz", 12)
    m1 = krone.lerp(vo, .40)
    n.rohr(kurve(m1 + LINKS * .062, m1 + Vector((.030, 0, .035)), m1 - LINKS * .062, n=4 if fein else 1), .010, "schwarz", 8)
    n.quader(vo + Vector((-.055, .068, .075)), (.030, .030, .066), "schwarz", (.9, 0, .4), fase=.006)
    n.teil("vorderrad")
    rad(n, vo.x, R, .060, True, True)
    n.teil("lenkung")
    vb = oben + a * .040
    n.rohr([oben, oben + a * .066], .0175, "schwarz", 14)
    n.rohr([vb + Vector((-.004, 0, 0)), vb + Vector((.045, 0, .008))], [.021, .019], "schwarz", 12)
    lm = vb + Vector((.052, 0, .010))
    n.rohr([lm - LINKS * .022, lm + LINKS * .022], .0205, "schwarz", 14)
    griff = griffe(n, lm, .375, .055, .022, akzent)
    n.quader(lm + Vector((-.050, 0, .042)), (.056, .080, .012), "schwarz", (1, 0, -.42), (.42, 0, 1), fase=.004, bild_auf=("display", "+z"))
    if v == "berg_gruen":                                                  # Lenkertasche mit Handyfenster
        n.quader(lm + Vector((.060, 0, -.005)), (.085, .165, .115), "tasche", fase=.016)
        n.quader(lm + Vector((.052, 0, .058)), (.092, .158, .012), "tasche", (1, 0, -.25), (.25, 0, 1), fase=.004, bild_auf=("handy", "+z"))
        if fein:
            n.rohr([lm + Vector((.103, -.075, .030)), lm + Vector((.103, .075, .030))], .0024, "stahl", 5)
    else:
        n.rohr([lm + Vector((0, .055, .012)), lm + Vector((0, .055, .034))], [.012, .015], "stahl", 12)      # Klingel
    n.rohr([lm + Vector((.022, 0, -.030)), lm + Vector((.050, 0, -.030)), lm + Vector((.056, 0, -.030))], [.013, .020, .020], "schwarz", 14)
    n.scheibe_x(lm + Vector((.0565, 0, -.030)), .0175, "licht") if v != "berg_gruen" else None
    lenken(n, ab, oben, a, 14)
    n.teil("rahmen")
    INFO[name] = {"R": R, "hinten": hi.x, "vorn": vo.x, "tret": tret, "kurbel": .168, "pedal": .148, "kopf": oben, "achse": a, "lenker": 14, "griffe": griff,
                  "sattel": kopf + Vector((.005, 0, .079)), "staender": (-.445, .085, .345), "neigung": 5}
    griff = [lenkpunkt(g, oben, a, 14, 5) for g in griff]
    # Flasche im Halter
    if v != "berg_blau":
        d = (unten - tret).normalized()
        hoch = Vector((-d.z, 0, d.x))
        f = unten.lerp(tret, .52) + hoch * .086
        n.rohr([f - d * .085, f - d * .080, f + d * .060, f + d * .074, f + d * .080], [.033, .036, .036, .030, .022], "flasche" if v == "berg_gruen" else "schwarz", 18, ganz=v == "berg_gruen")
        n.rohr([f + d * .078, f + d * .100, f + d * .112], [.021, .019, .009], "schwarz", 14)
        n.rohr([f - d * .035, f - d * .028], .0385, "schwarz", 16)
        n.rohr([f - d * .092, f - d * .080], .0375, "schwarz", 16)
    n.quader(kopf + Vector((-.003, 0, -.055)), (.016, .045, .032), "ruecklicht", fase=.005)
    n.teil("staender")
    staender(n, (-.445, .085, .345), (-.40, .215, .024))
    return fertig(n, name + ("" if fein else "_fern"), mat, math.radians(5)), griff


def band(n, pfad, halb, dick, feld):
    """breites flaches Band (Steckblech)"""
    k = 6 if n.fein else 2
    ringe = []
    for p, h in zip(pfad, halb):
        p = Vector(p)
        o = [n.p(p + Vector((0, h * (2 * i / k - 1), -dick * (2 * i / k - 1) ** 2))) for i in range(k + 1)]
        u = [n.p(p + Vector((0, h * (1 - 2 * i / k), -dick * (1 - 2 * i / k) ** 2 - .003))) for i in range(k + 1)]
        ringe.append(o + u)
    m = len(ringe[0])
    for a, b in zip(ringe, ringe[1:]):
        for i in range(m):
            j = (i + 1) % m
            n.flaeche([a[i], b[i], b[j], a[j]], feld, [(i * 10, 4), (i * 10, 40), (i * 10 + 10, 40), (i * 10 + 10, 4)])
    for r in (ringe[0], ringe[-1]):
        n.flaeche(r, feld, [(10 + i * 4, 10 + (i % 2) * 4) for i in range(m)], False)


Netz.band = band


def stadt(name, mat, fein):
    """kompaktes Rad mit tiefem Einstieg"""
    n = Netz(fein)
    v = name[6:]
    lack, R = "lack_" + v, .262
    hi, vo, tret = Vector((-.505, 0, R)), Vector((.505, 0, R)), Vector((-.075, 0, .300))
    a = Vector((-.342, 0, .940))
    krone = vo + a * .345 - Vector((.940, 0, .342)) * .035
    unten, oben = krone + a * .010, krone + a * .170
    sitz = Vector((-.195, 0, .610))
    n.rohr([unten - a * .004, unten + a * .02, oben - a * .02, oben + a * .004], [.031, .027, .027, .030], lack, 16)
    traeger = kurve(unten.lerp(oben, .45), (.250, 0, .500), (.085, 0, .385), tret + Vector((.0, 0, .070)), n=5 if fein else 1)
    n.rohr(traeger, [.036 + .024 * min(1, 5 * i / (len(traeger) - 1)) + .003 * math.sin(math.pi * i / (len(traeger) - 1)) for i in range(len(traeger))], "rohr_" + v, 20, flach=.68, ganz=True)
    n.rohr([tret + Vector((-.012, 0, .040)), sitz], [.029, .0225], lack, 14)
    n.rohr([sitz + Vector((.005, 0, -.014)), sitz + Vector((-.005, 0, .014))], .027, "schwarz", 14)
    for sy in (-1, 1):
        n.rohr(kurve(tret + Vector((-.030, sy * .036, .020)), tret + Vector((-.15, sy * .058, .010)), hi + Vector((0, sy * .066, 0)), n=4 if fein else 1), .0125, lack, 10)
        n.rohr(kurve(sitz + Vector((.010, sy * .014, -.050)), sitz + Vector((-.10, sy * .055, -.110)), hi + Vector((0, sy * .066, .0)), n=4 if fein else 1), .0095, lack, 8)
        n.platte([(hi.x - .022, hi.z - .018), (hi.x + .026, hi.z - .014), (hi.x + .030, hi.z + .020), (hi.x - .010, hi.z + .030)], sy * .066 - .004, sy * .066 + .004, "schwarz", .0015)
    # Akku hinter dem Sitzrohr, Motor
    d = (sitz - tret).normalized()
    n.quader(tret + d * .235 + Vector((-.066, 0, -.010)), (.300, .078, .072), "akku", d, Vector((-d.z, 0, d.x)), fase=.012)
    n.quader(tret + d * .398 + Vector((-.064, 0, -.010)), (.022, .050, .030), "schwarz", d, Vector((-d.z, 0, d.x)), fase=.006)
    n.platte([(-.155, .290), (-.135, .245), (-.080, .228), (-.020, .245), (.020, .290), (.022, .345), (-.010, .385), (-.075, .395), (-.130, .372), (-.152, .335)], -.050, .050, "schwarz", .010)
    n.scheibe((-.068, 0, .305), .050, .048, .055, "alu", 32)
    antrieb(n, tret, hi, .160, .064, "schwarz")
    # Kettenschutz
    n.platte([(tret.x + .072, tret.z + .040), (tret.x + .040, tret.z + .082), (tret.x - .040, tret.z + .086), (hi.x + .10, hi.z + .070), (hi.x + .10, hi.z + .052), (tret.x + .020, tret.z + .055)], -.080, -.074, lack, .002)
    n.teil("hinterrad")
    rad(n, hi.x, R, .050, False, False, "alu")
    n.teil("rahmen")
    blech(n, hi.x, (R, R + .016), .062, .02, .50)
    # Gepäckträger mit Spannband
    z = .585
    for sy in (-1, 1):
        n.rohr(kurve((-.265, sy * .030, z - .02), (-.330, sy * .058, z), (-.60, sy * .062, z), (-.775, sy * .050, z), n=4 if fein else 1), .0062, "schwarz", 8)
        n.rohr([(-.690, sy * .062, z), (hi.x - .006, sy * .075, hi.z + .012)], .0055, "schwarz", 8)
        n.rohr([(-.420, sy * .062, z), (hi.x + .008, sy * .075, hi.z + .012)], .0055, "schwarz", 8)
    for x in (-.36, -.47, -.58, -.69, -.775):
        n.rohr([(x, -.060, z), (x, .060, z)], .005, "schwarz", 8)
    n.rohr([(-.36, 0, z + .010), (-.775, 0, z + .010)], .0055, "gummi", 6)
    n.quader((-.790, 0, z - .032), (.018, .080, .040), "ruecklicht", fase=.005)
    kopf = sitz + Vector((-.115, 0, .320))
    n.rohr([sitz + Vector((.006, 0, -.02)), kopf], .0150, "alu", 14)
    n.quader(kopf + Vector((-.004, 0, .008)), (.044, .040, .024), "schwarz", fase=.005)
    sattel(n, kopf + Vector((.004, 0, .064)), .205, .262)
    # Lenkgruppe
    ab = len(n.v)
    n.teil("lenkung")
    n.rohr([krone - a * .010, krone + a * .010], .029, lack, 14)
    n.quader(krone + Vector((.004, 0, -.010)), (.046, .130, .030), lack, (.94, 0, .342), a, fase=.010)
    for sy in (-1, 1):
        o_, u_ = krone + LINKS * sy * .056 + Vector((.012, 0, -.004)), vo + LINKS * sy * .064 + Vector((-.004, 0, .008))
        n.rohr([o_, o_.lerp(u_, .30)], .0145, "stahl", 12)
        n.rohr([o_.lerp(u_, .22), o_.lerp(u_, .26), u_], [.0205, .0190, .0150], "schwarz", 12)
    n.quader(vo + Vector((-.050, .064, .068)), (.028, .028, .058), "schwarz", (.9, 0, .4), fase=.006)
    n.teil("vorderrad")
    rad(n, vo.x, R, .050, True, False, "alu")
    n.teil("lenkung")
    blech(n, vo.x, (R, R + .016), .062, .04, .48)
    vb = oben + a * .285
    n.rohr([oben - a * .002, oben + a * .030, vb], [.021, .018, .016], "schwarz", 14)
    lm = vb + Vector((.018, 0, .006))
    n.rohr([lm - LINKS * .024, lm + LINKS * .024], .021, "schwarz", 14)
    griff = griffe(n, lm, .300, .110, .040, "schwarz")
    n.quader(lm + Vector((-.034, 0, .034)), (.050, .072, .011), "schwarz", (1, 0, -.45), (.45, 0, 1), fase=.004, bild_auf=("display", "+z"))
    n.rohr([lm + Vector((-.006, -.060, .012)), lm + Vector((-.006, -.060, .036))], [.013, .017], "stahl", 12)
    # Korb aus Draht vorn
    x0, x1, z0, z1, b = .415, .690, .640, .865, .160
    e = lambda x, y, zz: Vector((x + (zz - z0) * .10 * (1 if x > .5 else 0), y * (1 + (zz - z0) * .35), zz))
    ring = lambda zz: [e(x0, -b, zz), e(x1, -b, zz), e(x1, b, zz), e(x0, b, zz), e(x0, -b, zz)]
    n.rohr(ring(z1), .0055, "schwarz", 6)
    n.rohr(ring(z0), .0045, "schwarz", 6)
    if fein:
        for i in range(1, 5):
            n.rohr(ring(z0 + (z1 - z0) * i / 5), .0019, "schwarz", 4)
        for i in range(12):
            t = (i + .5) / 12
            for q in ((lambda zz, t=t: e(x0 + (x1 - x0) * t, -b, zz)), (lambda zz, t=t: e(x0 + (x1 - x0) * t, b, zz)), (lambda zz, t=t: e(x0, b * (2 * t - 1), zz)), (lambda zz, t=t: e(x1, b * (2 * t - 1), zz))):
                n.rohr([q(z0), q(z1)], .0019, "schwarz", 4, deckel=False)
            n.rohr([e(x0 + (x1 - x0) * t, -b, z0), e(x0 + (x1 - x0) * t, b, z0)], .0019, "schwarz", 4, deckel=False)
            n.rohr([e(x0, b * (2 * t - 1), z0), e(x1, b * (2 * t - 1), z0)], .0019, "schwarz", 4, deckel=False)
    else:
        for (p, q) in zip(ring(z0)[:4], ring(z1)[:4]):
            n.rohr([p, q], .004, "schwarz", 4)
    n.rohr([(x0 + .02, 0, z0), krone + Vector((.012, 0, -.02))], .008, "schwarz", 8)
    n.rohr([(x0, 0, z1 - .06), oben + a * .02], .008, "schwarz", 8)
    n.rohr([(.560, 0, z0 - .012), (.588, 0, z0 - .034), (.600, 0, z0 - .034)], [.010, .021, .021], "schwarz", 14)
    n.scheibe_x((.6005, 0, z0 - .034), .0185, "licht")
    lenken(n, ab, oben, a, 10)
    n.teil("rahmen")
    INFO[name] = {"R": R, "hinten": hi.x, "vorn": vo.x, "tret": tret, "kurbel": .160, "pedal": .148, "kopf": oben, "achse": a, "lenker": 10, "griffe": griff,
                  "sattel": kopf + Vector((.004, 0, .081)), "staender": (-.345, .085, .265), "neigung": 5}
    griff = [lenkpunkt(g, oben, a, 10, 5) for g in griff]
    n.teil("staender")
    staender(n, (-.345, .085, .265), (-.30, .195, .019))
    return fertig(n, name + ("" if fein else "_fern"), mat, math.radians(5)), griff


# ------------------------------------------------------------------ Lage (Blender: x, y, Drehung in Grad; Fahrtrichtung = +x des Modells)
LAGE = {"Ebike_1": ("ebike_stadt_blau", 43.35, 4.75, 308), "Ebike_2": ("ebike_stadt_weiss", 42.75, 4.10, 304), "Ebike_3": ("ebike_berg_blau", 45.65, 5.95, 42),
        "Ebike_T1_1": ("ebike_berg_gruen", 37.30, 6.90, 213), "Ebike_T1_2": ("ebike_berg_rot", 36.95, 7.45, 213)}


def in_master(ziel):
    """Im offenen Master: setzt die E-Bikes ein (Lage LAGE, Höhe vom Boden) und nimmt die alten Räder weg. Ein zweiter Lauf tauscht nur die Netze."""
    assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
    assert not any(len(w.modal_operators) for w in bpy.context.window_manager.windows)
    alt = {m.name for m in bpy.data.meshes if m.get("bauskript") == "build_ebike"}
    for n in alt:
        bpy.data.meshes[n].name = n + "_alt"
    for liste, namen in ((bpy.data.materials, ("Ebike",)), (bpy.data.images, ("Ebike", "Ebike_relief", "Ebike_rau"))):
        for n in namen:
            if n in liste:
                liste[n].name = n + "_alt"
    with bpy.data.libraries.load(ziel) as (da, nimm):
        nimm.objects = [n for n in da.objects if n.startswith("ebike_")]
    neu = {o.name: o.data for o in nimm.objects}
    for n in alt:
        m = bpy.data.meshes[n + "_alt"]
        if n in neu:
            m.user_remap(neu[n])
        bpy.data.meshes.remove(m)
    c = bpy.data.collections.get("Neu_ebike")
    if not c:
        c = bpy.data.collections.new("Neu_ebike")
        bpy.data.collections["Strand_Objekte"].children.link(c)
        boden = bpy.data.objects["Gelaende_Kern"]
        for name, (art, x, y, w) in LAGE.items():
            o = bpy.data.objects.new(name, neu[art])
            c.objects.link(o)
            ok, p, _n, _i = boden.ray_cast(Vector((x, y, 60)), Vector((0, 0, -1)))
            o.location, o.rotation_euler.z, o["boden"] = (x, y, p.z), math.radians(w), True
        for o in [o for o in bpy.data.collections["Neu_zugang"].objects if o.name.startswith("fahrrad_")]:
            bpy.data.objects.remove(o)
    v = bpy.data.collections["_Vorlagen"]
    for n, me in neu.items():
        if n.endswith("_fern") and n not in v.objects:
            o = bpy.data.objects.new(n, me)
            v.objects.link(o)
            o["modell"], o["art"] = n, "ebike"
    for o in list(nimm.objects):
        bpy.data.objects.remove(o)
    for liste in (bpy.data.materials, bpy.data.images):
        for b in [b for b in liste if b.name.startswith("Ebike") and b.name.endswith("_alt") and not b.users]:
            liste.remove(b)
    for im in bpy.data.images:
        if im.name in ("Ebike", "Ebike_relief", "Ebike_rau"):
            im.filepath_raw = "//" + im.name + ".jpg"                      # eingepackt; der Export nimmt den Dateinamen


def vorschau(pre, obs):
    s = bpy.context.scene
    m = bpy.data.materials.new("Sand")
    m.use_nodes = True
    next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (.45, .36, .25, 1)
    bpy.ops.mesh.primitive_plane_add(size=40)
    bpy.context.object.data.materials.append(m)
    li = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN"))
    li.data.energy, li.data.angle, li.rotation_euler = 3.2, .02, (.75, .25, .6)
    s.collection.objects.link(li)
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    next(n for n in w.node_tree.nodes if n.type == "BACKGROUND").inputs[0].default_value = (.55, .68, .85, 1)
    s.world = w
    cam = bpy.data.objects.new("k", bpy.data.cameras.new("k"))
    s.collection.objects.link(cam)
    s.camera = cam
    try:
        s.render.engine = "CYCLES"
    except TypeError:
        pass
    s.cycles.samples, s.cycles.use_denoising = 24, True
    s.render.resolution_x, s.render.resolution_y = 1100, 760
    for i, (n, von, nach) in enumerate((("ebike_berg_gruen", (.7, -2.1, 1.25), (0, 0, .52)), ("ebike_berg_rot", (-.9, 1.9, 1.2), (0, 0, .52)),
                                        ("ebike_stadt_blau", (.8, -2.0, 1.2), (0, 0, .5)), ("ebike_berg_rot", (-.45, -.85, .65), (-.2, 0, .38)), ("ebike_berg_gruen", (-.35, .35, 1.45), (.35, 0, .95)))):
        for o in obs:
            o.hide_render = o.name != n
        cam.location = von
        cam.data.lens = 40
        cam.rotation_euler = (Vector(nach) - Vector(von)).to_track_quat("-Z", "Y").to_euler()
        s.render.filepath = f"{pre}{i}.png"
        bpy.ops.render.render(write_still=True)


def teile(ziel):
    """Alle Räder fein in beweglichen Teilen als glb (ohne Bilder: das Spiel nimmt das Material der geparkten Räder)"""
    global TEILE
    TEILE = True
    mat = bpy.data.materials.new("Ebike")
    for name in NAMEN:
        (berg if "berg" in name else stadt)(name, mat, True)
        i = INFO[name]
        r = lambda v: [round(c, 4) for c in v]
        print("RAD", name, {k: (r(v) if isinstance(v, (Vector, tuple)) else [r(g) for g in v] if isinstance(v, list) else v) for k, v in i.items()})
    for o in bpy.data.objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = bpy.data.objects[0]
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(ziel), use_selection=True, export_format="GLB", export_yup=True, export_apply=True,
                              export_cameras=False, export_lights=False, export_extras=False, export_materials="NONE")
    print("RAD geschrieben", ziel, len(bpy.data.objects), "Teile", sum(len(p.vertices) - 2 for o in bpy.data.objects for p in o.data.polygons), "Dreiecke")


def main():
    arg = sys.argv[sys.argv.index("--") + 1:]
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    if arg[0] == "teile":
        teile(arg[1])
        return
    tmp = os.path.dirname(os.path.abspath(arg[0]))
    ordner = os.path.abspath(arg[1]) if len(arg) > 1 and arg[1] != "-" else tmp
    f, r, rau = bilder()
    mat = material(bild("Ebike", f, os.path.join(tmp, "Ebike.jpg"), True), bild("Ebike_relief", r, os.path.join(ordner, "ebike_Ebike_relief.jpg"), False),
                   bild("Ebike_rau", rau, os.path.join(ordner, "ebike_Ebike_rau.jpg"), False))
    obs = []
    for name in NAMEN:
        for fein in (True, False):
            o, griff = (berg if "berg" in name else stadt)(name, mat, fein)
            obs.append(o)
            print("EBIKE", o.name, sum(len(p.vertices) - 2 for p in o.data.polygons), "Dreiecke", [round(v, 2) for v in o.dimensions], "Griffe links/rechts", [[round(v, 3) for v in g] for g in griff])
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(arg[0]))
    if len(arg) > 2:
        vorschau(os.path.abspath(arg[2]), obs)


if __name__ == "__main__":
    main()
