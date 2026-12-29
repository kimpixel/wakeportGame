# Schwarzer Marktschirm vor dem Shop (nach Fotos des Nutzers): offen, 4 x 4 m, flaches Zeltdach auf acht Streben, Volant ringsum,
# heller Mast in grauer Stahlhülse auf vier Betonplatten im Sand. Aufdruck Wakeport statt der Biermarke auf den Fotos.
# Höhen und Strebenlage aus den Fotos geschätzt, die 4 m hat der Nutzer bestätigt.
# Ein Bild für alles: eine Schirmseite (Dreieck + Volant), in den freien Ecken daneben Lack, Stahl und Beton. Farbe, Relief (Normalen)
# und Rauheit kommen aus demselben gerechneten Höhenbild, keine fremden Bilder.
# Material "Stoff_Schirm" = Tuch in Ruhelage, für den Wind: UV-Ebene "Wind" = (0, Beweglichkeit 0..1), siehe unten in netz().
# 1) blender -b --factory-startup --python tools/strand/build_schirm_schwarz.py -- ZIEL.blend [VORSCHAU-PRÄFIX]
# 2) im offenen Master: Skript laden (__name__ nicht "__main__"), in_master(ZIEL.blend, BODENHÖHE); ein zweiter Lauf tauscht nur das Netz
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

HALB, TRAUFE, SPITZE, VOLANT = 2.0, 2.45, 3.60, .25          # Höhen über dem Sand; unter dem Volant bleiben 2,20 m
SCHRAEG = math.hypot(HALB, SPITZE - TRAUFE)                   # Länge einer Seite von der Spitze zur Traufe
SCHIEBER, STREBE = 2.36, .5                                   # Höhe des Rings am Mast; hier trifft die Strebe die Dachstrebe
MAST, HUELSE = .028, .036
S = 512                                                       # Pixel je Meter (5 je cm)
W, H = 2048, 1312
LACK, STAHL, DUNKEL, BETON = (.04, .02), (.58, .02), (.58, .86), (2.93, .02)     # Ecken der Felder im Bild (m)
FELD_H, PLATTE = .96, .50
STOFF, REST, BILD = "Stoff_Schirm", "Schirm_schwarz", "Schirm_schwarz"


# ------------------------------------------------------------------ Bilder
def maske(teile):
    """Dreiecke (N, 3, 2) in Metern im Bild -> Deckung, dreifach feiner gerechnet"""
    k = 3
    m = np.zeros((H * k, W * k), bool)
    for a, b, c in np.asarray(teile) * S * k:
        x0, y0 = np.floor(np.minimum(np.minimum(a, b), c)).astype(int).clip(0)
        x1, y1 = np.ceil(np.maximum(np.maximum(a, b), c)).astype(int) + 1
        gy, gx = np.mgrid[y0:min(y1, H * k), x0:min(x1, W * k)] + .5
        s = [(q[0] - r[0]) * (gy - r[1]) - (q[1] - r[1]) * (gx - r[0]) for r, q in ((a, b), (b, c), (c, a))]
        m[y0:y0 + gy.shape[0], x0:x0 + gy.shape[1]] |= ((s[0] >= 0) & (s[1] >= 0) & (s[2] >= 0)) | ((s[0] <= 0) & (s[1] <= 0) & (s[2] <= 0))
    return m.reshape(H, k, W, k).mean((1, 3)).astype(np.float32)


def wort(text, x, y, b, h, font):
    """Schrift als Dreiecke, Mitte x/y, b x h Meter"""
    cu = bpy.data.curves.new("t", "FONT")
    cu.body, cu.font = text, font
    ob = bpy.data.objects.new("t", cu)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    me.calc_loop_triangles()
    v = np.array([p.co[:2] for p in me.vertices])
    v = (v - v.min(0)) / np.ptp(v, 0) - .5
    v = np.stack([x + v[:, 0] * b, y - v[:, 1] * h], 1)
    t = [v[list(d.vertices)] for d in me.loop_triangles]
    bpy.data.objects.remove(ob)
    return t


def kasten(x, y, b, h):
    p = [(x - b / 2, y - h / 2), (x + b / 2, y - h / 2), (x + b / 2, y + h / 2), (x - b / 2, y + h / 2)]
    return [np.array([p[0], p[1], p[2]]), np.array([p[0], p[2], p[3]])]


def oval(x, y, rx, ry, n=40):
    p = [(x + rx * math.cos(math.tau * i / n), y + ry * math.sin(math.tau * i / n)) for i in range(n)]
    return [np.array([(x, y), p[i], p[(i + 1) % n]]) for i in range(n)]


def druck():
    f = lambda d: bpy.data.fonts.load("C:/Windows/Fonts/" + d)
    fett, halb = f("ariblk.ttf"), f("arialbd.ttf")
    weiss, gruen = [], []
    # Logo auf der Schräge: Flügel aus je vier Balken, WAKE / PORT mit grünem O (wie an Tor und Fahnen)
    x, y, e = HALB, 1.24, 1.72 / 400
    for s in (-1, 1):
        for i in range(4):
            a, b = 66, 200 - i * 24
            (gruen if i == 0 else weiss).extend(kasten(x + s * (a + b) / 2 * e, y + (i * 20 - 40) * e, (b - a) * e, 13 * e))
    weiss += wort("WAKE", x, y - 32 * e, 108 * e, 34 * e, fett) + wort("P", x - 42 * e, y + 8 * e, 24 * e, 34 * e, fett) + wort("RT", x + 30 * e, y + 8 * e, 50 * e, 34 * e, fett)
    gruen += oval(x - 13 * e, y + 8 * e, 16 * e, 18 * e)
    weiss += wort("RHEIN-MAIN", x, y + 42 * e, 104 * e, 13 * e, halb)
    weiss += wort("#MORETHANACABLE", x, 1.86, 1.75, .115, halb)
    # Volant: Name und Spruch im Wechsel, dazwischen grüne Striche
    y = SCHRAEG + VOLANT * .50
    for x in (.62, 2.0, 3.38):
        weiss += wort("WAKE", x - .160, y, .30, .105, fett) + wort("P", x + .035, y, .066, .105, fett) + wort("RT", x + .25, y, .145, .105, fett)
        gruen += oval(x + .122, y, .047, .055)
    for x in (1.31, 2.69):
        weiss += wort("#MORETHANACABLE", x, y, .56, .042, halb)
        for s in (-1, 1):
            gruen += kasten(x, y + s * .044, .56, .008)
    return maske(weiss), maske(gruen)


def bilder():
    weiss, gruen = druck()
    rng = np.random.default_rng(41)

    def rausch(h, w, ry, rx=None):
        rx = ry if rx is None else rx
        fy, fx = np.fft.fftfreq(h)[:, None], np.fft.fftfreq(w)[None]
        a = np.fft.ifft2(np.fft.fft2(rng.standard_normal((h, w))) * np.exp(-2 * np.pi ** 2 * ((ry * fy) ** 2 + (rx * fx) ** 2))).real
        return (a / a.std()).astype(np.float32)
    Y, X = (np.mgrid[0:H, 0:W].astype(np.float32) + .5) / S
    q = X - HALB
    grat = (HALB * np.minimum(Y, SCHRAEG) / SCHRAEG - np.abs(q)) * SCHRAEG / math.hypot(HALB, SCHRAEG)         # Abstand zur Gratnaht, > 0 = innen
    grat = np.where(Y > SCHRAEG, HALB - np.abs(q), grat)
    oben = Y < SCHRAEG

    # --- Tuch: gewebtes Polyester, von der Sonne leicht ausgeblichen
    f = np.empty((H, W, 3), np.float32)
    f[:] = (.168, .168, .176)
    f *= (1 + .045 * rausch(H, W, 110) + .03 * rausch(H, W, 14) + .035 * rausch(H, W, .7))[..., None]
    f += .010 * np.clip(rausch(H, W, 90, 40), 0, 2)[..., None]
    r = .80 + .02 * rausch(H, W, 30) + .02 * rausch(H, W, .8)
    t = .10 * rausch(H, W, .7)
    # weiche Falten: strahlen von der Spitze aus, am Rand kräftiger; dazu die Knicke vom Zusammenlegen
    strahl = np.zeros((H, W), np.float32)
    lauf = q / np.maximum(Y, .25)
    for n in range(9):
        a, p = 14 + 9 * n * rng.uniform(.8, 1.2), rng.uniform(0, 6.28)
        strahl += np.sin(lauf * a + p + .8 * np.sin(Y * 2.3 + p)) / (1.5 + n)
    t += strahl * 2.4 * np.clip(Y / SCHRAEG, 0, 1) ** 1.5 * oben
    t += 1.3 * rausch(H, W, 22, 9) * ~oben
    for y0 in (.78, 1.55):
        d = (Y - y0 - .006 * rausch(H, W, 60)) * S
        t += -1.1 * np.exp(-(d / 2.2) ** 2) * oben
    # Druck liegt ganz dünn auf und ist etwas glatter
    ab = 1 - .10 * np.clip(rausch(H, W, 2.0) * .5 + rausch(H, W, .8) * .4 - .4, 0, 1)
    for m, c in ((weiss, (.845, .845, .83)), (gruen, (.40, .70, .27))):
        m = (m * ab)[..., None]
        f = f * (1 - m) + np.array(c, np.float32) * (1 + .02 * rausch(H, W, 25))[..., None] * m
        r = r * (1 - m[..., 0]) + .66 * m[..., 0]
        t += .30 * m[..., 0]

    def naht(d, tiefe=1.0):
        """Doppelnaht: d = Abstand in m, zwei Steppreihen und ein flacher Wulst dazwischen"""
        nonlocal f, t
        d = d * S
        t += tiefe * (1.1 * np.exp(-(d / 3.2) ** 2) - .8 * (np.exp(-((d - 5) / 1.1) ** 2) + np.exp(-((d + 5) / 1.1) ** 2)))
        f = f * (1 - .16 * (np.exp(-((d - 5) / 1.0) ** 2) + np.exp(-((d + 5) / 1.0) ** 2)))[..., None]
    naht(np.where(oben | (np.abs(q) > .05), 9, np.abs(q)))    # im Volant stoßen die Bahnen in der Mitte
    naht(np.where(oben, np.abs(q), 9))
    naht(grat)
    naht(Y - SCHRAEG)
    # Einfassband unten, heller grau (Foto)
    band = np.clip((Y - (SCHRAEG + VOLANT - .016)) * S + .5, 0, 1)
    f = f * (1 - band[..., None]) + np.array((.36, .36, .37), np.float32) * (1 + .05 * rausch(H, W, 1.2))[..., None] * band[..., None]
    t += 1.0 * band
    # Staub: an Nähten und zum Rand hin, matte Laufspuren vom Regen
    lauf = np.clip(rausch(H, W, 90, 3.5) - .5, 0, 2) * np.clip(Y / SCHRAEG, 0, 1) ** 2
    staub = .035 * lauf + .055 * np.exp(-np.abs(grat) / .03) + .05 * np.exp(-np.abs(Y - SCHRAEG) / .02) + .025 * np.clip(rausch(H, W, 40), 0, 2)
    staub = np.clip(staub, 0, .3)[..., None]
    f = f * (1 - staub) + np.array((.55, .51, .44), np.float32) * staub
    r += .3 * staub[..., 0]

    def feld(ecke, b, h):
        x, y = round(ecke[0] * S), round(ecke[1] * S)
        return np.s_[y - 4:y + round(h * S) + 4, x - 4:x + round(b * S) + 4], (round(h * S) + 8, round(b * S) + 8)

    # --- Lack: Aluminium, elfenbeinfarben gestrichen, mit Schrammen
    sl, n = feld(LACK, .48, FELD_H)
    c = np.array((.815, .795, .725), np.float32) * (1 + .02 * rausch(*n, 30) + .012 * rausch(*n, .8))[..., None]
    schmutz = np.clip(rausch(*n, 40, 6) * .5 - .2, 0, 1)[..., None] * .16
    c = c * (1 - schmutz) + np.array((.48, .44, .37)) * schmutz
    kr = np.zeros(n, np.float32)
    for _ in range(90):
        i = np.arange(rng.integers(8, 60))
        a = rng.normal(math.pi / 2, .5)
        yy, xx = (rng.integers(0, n[0]) + i * math.sin(a)).astype(int), (rng.integers(0, n[1]) + i * math.cos(a)).astype(int)
        ok = (yy >= 0) & (yy < n[0]) & (xx >= 0) & (xx < n[1])
        kr[yy[ok], xx[ok]] = rng.uniform(.15, .7)
    f[sl], r[sl], t[sl] = c * (1 - .35 * kr)[..., None], .42 + .04 * rausch(*n, 6) + .15 * kr, .10 * rausch(*n, 1.2) - .5 * kr
    # --- Stahl: feuerverzinkt, mattgrau, Blumen nur angedeutet
    sl, n = feld(STAHL, .48, .80)
    fl = np.clip(rausch(*n, 3.5), -1.5, 1.5)
    f[sl] = np.array((.47, .485, .50), np.float32) * (1 + .035 * fl + .05 * rausch(*n, 25) + .02 * rausch(*n, .8))[..., None]
    r[sl], t[sl] = .50 + .04 * fl, .12 * rausch(*n, 1.5)
    # --- schwarzer Kunststoff: Griff, Kappen
    sl, n = feld(DUNKEL, .48, .11)
    f[sl] = np.array((.11, .11, .115), np.float32) * (1 + .06 * rausch(*n, 1))[..., None]
    r[sl], t[sl] = .55, .12 * rausch(*n, 1.2)
    # --- vier Gehwegplatten, jede anders, mit Sand in den Poren und an den Rändern
    for k in range(4):
        sl, n = feld((BETON[0] + (k % 2) * PLATTE, BETON[1] + (k // 2) * (PLATTE - .015)), PLATTE - .02, PLATTE - .03)
        poren = np.clip(rausch(*n, 1.3) - 1.7, 0, 1.5)
        c = np.array((.62, .605, .57), np.float32) * (rng.uniform(.94, 1.06) + .05 * rausch(*n, 35) + .035 * rausch(*n, 6) + .05 * rausch(*n, .8) - .22 * poren)[..., None]
        yy, xx = np.mgrid[0:n[0], 0:n[1]]
        d = np.minimum(np.minimum(xx, n[1] - 1 - xx), np.minimum(yy, n[0] - 1 - yy)) - 4.
        sand = np.clip(.80 + .45 * rausch(*n, 16) + .20 * rausch(*n, 3) - d / 34, 0, 1)
        sand = np.clip(np.maximum(sand, .35 * np.clip(rausch(*n, 22), 0, 1.5)), 0, .92)[..., None]
        korn = np.array((.74, .655, .51), np.float32) * (1 + .09 * rausch(*n, .7))[..., None]
        f[sl] = c * (1 - sand) + korn * sand
        r[sl], t[sl] = .88 + .06 * sand[..., 0], .30 * rausch(*n, 1.0) - 1.2 * poren * (1 - sand[..., 0]) + .8 * sand[..., 0]

    dy, dx = np.gradient(t)
    nn = np.stack([-dx, dy, np.full_like(dx, 1.6)], -1)
    nn /= np.linalg.norm(nn, axis=-1, keepdims=True)
    return np.clip(f, 0, 1), nn * .5 + .5, np.repeat(np.clip(r, .05, 1)[..., None], 3, 2)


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


def material(name, ims, stoff):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = not stoff
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tex = []
    for im in ims:
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = im
        tex.append(t)
    m["farbbild"] = tex[0].name                                # nur dieses Bild geht ins glb (master.py)
    nt.links.new(tex[0].outputs["Color"], b.inputs["Base Color"])
    nt.links.new(tex[2].outputs["Color"], b.inputs["Roughness"])
    k = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tex[1].outputs["Color"], k.inputs["Color"])
    nt.links.new(k.outputs["Normal"], b.inputs["Normal"])
    if stoff:
        b.inputs["Specular IOR Level"].default_value = .3
    return m


# ------------------------------------------------------------------ Netz
def netz(mats):
    v, f, uv, wind, mat, glatt = [], [], [], [], [], []

    def dazu(ecken, bildpunkte, m=1, rund=True, frei=None):
        f.append(list(ecken))
        uv.append(list(bildpunkte))
        wind.append(frei or [0] * len(ecken))
        mat.append(m)
        glatt.append(rund)

    # --- Tuch: vier Seiten mit je zwei Feldern. An den Streben (Mitte, Grate) fest, dazwischen hängt es ganz leicht durch
    RINGE, JE = 7, 6
    steil = Vector((HALB, SPITZE - TRAUFE)).normalized()       # Flächennormale: Anteil hoch, Anteil nach außen
    for s in range(4):
        aus = Vector((round(math.sin(s * math.pi / 2)), -round(math.cos(s * math.pi / 2)), 0))
        quer = Vector((-aus.y, aus.x, 0))
        nor = Vector((0, 0, 1)) * steil.x + aus * steil.y
        for halb in (-1, 0):
            o = len(v)
            for r in range(RINGE + 1):
                k = r / RINGE
                for j in range(JE + 1):
                    a = halb + j / JE
                    tief = math.sin(math.pi * j / JE)
                    v.append(aus * (HALB * k) + quer * (HALB * k * a) + Vector((0, 0, SPITZE + (TRAUFE - SPITZE) * k)) - nor * (.030 * tief * k * (1.35 - .75 * k)))
            pkt = lambda r, j: (HALB + HALB * r / RINGE * (halb + j / JE), SCHRAEG * r / RINGE)
            fr = lambda r, j: math.sin(math.pi * j / JE) * r / RINGE
            z = JE + 1
            for r in range(RINGE):
                for j in range(JE):
                    e = [(r, j), (r + 1, j), (r + 1, j + 1)] + ([(r, j + 1)] if r else [])
                    dazu([o + a * z + b for a, b in e], [pkt(*x) for x in e], 0, True, [fr(*x) for x in e])
            # Volant: eigene Punkte (scharfe Kante), hängt frei, unten leicht wellig
            o2, letzte = len(v), o + RINGE * z
            for r in range(3):
                for j in range(JE + 1):
                    a = halb + j / JE
                    welle = .013 * math.sin(a * 9.0 + s * 2.1) + .008 * math.sin(a * 17.0 + s)
                    v.append(v[letzte + j] + Vector((0, 0, -VOLANT * r / 2)) + aus * (welle * (r / 2) * (1 - abs(a) ** 6)))
            for r in range(2):
                for j in range(JE):
                    e = [(r, j), (r + 1, j), (r + 1, j + 1), (r, j + 1)]
                    dazu([o2 + a * z + b for a, b in e], [(HALB + HALB * (halb + b / JE), SCHRAEG + VOLANT * a / 2) for a, b in e], 0, True,
                         [max(math.sin(math.pi * b / JE), a / 2 * .8) for a, b in e])

    def rohr(a, b, r, feld, n=10, r2=None, kappe=False, lang=FELD_H, ab=.0):
        """rundes Rohr; das Feld läuft der Länge nach durchs Bild, lange Rohre in Stücken"""
        a, b = Vector(a), Vector(b)
        d = b - a
        stk = max(1, math.ceil(d.length / lang - .01))
        w = d.normalized()
        p = w.cross(Vector((0, 0, 1)) if abs(w.z) < .9 else Vector((1, 0, 0))).normalized()
        q = w.cross(p)
        ringe = []
        for i in range(stk + 1):
            m, rr = a.lerp(b, i / stk), r + ((r2 or r) - r) * i / stk
            ringe.append(range(len(v), len(v) + n))
            v.extend(m + (p * math.cos(math.tau * j / n) + q * math.sin(math.tau * j / n)) * rr for j in range(n))
        l, um = d.length / stk, math.tau * r
        for i in range(stk):
            y0, y1 = (0, l) if i % 2 else (l, 0)
            for j in range(n):
                k = (j + 1) % n
                x0, x1 = feld[0] + ab + um * j / n, feld[0] + ab + um * (j + 1) / n
                dazu((ringe[i][j], ringe[i][k], ringe[i + 1][k], ringe[i + 1][j]), ((x0, feld[1] + y0), (x1, feld[1] + y0), (x1, feld[1] + y1), (x0, feld[1] + y1)))
        if kappe:
            o = len(v)                                         # eigene Punkte: Kante bleibt scharf
            v.extend([v[i] for i in ringe[-1]])
            dazu(range(o, o + n), [(feld[0] + .1 + (r2 or r) * math.cos(math.tau * j / n), feld[1] + .1 + (r2 or r) * math.sin(math.tau * j / n)) for j in range(n)], 1, False)

    def balken(a, b, breit, hoch, feld, oben, ab=0., enden=False):
        """Vierkantrohr; oben = Richtung der schmalen Oberseite"""
        a, b, oben = Vector(a), Vector(b), Vector(oben)
        w = (b - a).normalized()
        s = w.cross(oben).normalized()
        u = s.cross(w)
        e = [s * x * breit / 2 + u * y * hoch / 2 for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        l = (b - a).length
        stk = max(1, math.ceil(l / FELD_H - .01))
        for i in range(stk):
            p, q = a.lerp(b, i / stk), a.lerp(b, (i + 1) / stk)
            x = feld[0] + ab
            for j in range(4):
                k, c = (j + 1) % 4, (breit, hoch)[j % 2]
                o = len(v)
                v.extend((p + e[j], q + e[j], q + e[k], p + e[k]))
                dazu((o, o + 3, o + 2, o + 1), ((x, feld[1]), (x + c, feld[1]), (x + c, feld[1] + l / stk), (x, feld[1] + l / stk)), 1, False)
                x += c
        if enden:
            for p, dr in ((a, 1), (b, -1)):
                o = len(v)
                v.extend(p + e[j] for j in range(4))
                dazu([o + j for j in ((0, 1, 2, 3) if dr < 0 else (3, 2, 1, 0))], [(feld[0] + x, feld[1] + y) for x, y in ((0, 0), (.02, 0), (.02, .02), (0, .02))], 1, False)

    # --- Mast, Kopf, Ring
    rohr((0, 0, .30), (0, 0, SPITZE - .05), MAST, LACK, 14)
    rohr((0, 0, SPITZE - .16), (0, 0, SPITZE - .06), .052, LACK, 12, None, False)
    rohr((0, 0, SPITZE - .02), (0, 0, SPITZE + .035), .060, LACK, 12, .045, False)
    rohr((0, 0, SPITZE + .035), (0, 0, SPITZE + .075), .045, LACK, 12, .014, True)
    rohr((0, 0, SCHIEBER + .035), (0, 0, SCHIEBER - .035), .050, LACK, 12, None, True)
    rohr((0, 0, SCHIEBER - .035), (0, 0, SCHIEBER - .12), .036, LACK, 12, None, True)
    # Riegel mit Splint und Zugleine unter dem Ring, Beschlag darüber (Foto)
    balken((0, -MAST - .004, SCHIEBER + .10), (0, -MAST - .004, SCHIEBER + .24), .022, .010, STAHL, (0, -1, 0), .2, True)
    rohr((-.055, 0, SCHIEBER - .085), (.055, 0, SCHIEBER - .085), .005, STAHL, 6, None, True, ab=.3)
    rohr((.05, 0, SCHIEBER - .085), (.062, 0, SCHIEBER - .15), .003, DUNKEL, 5, None, True, .1)
    # --- acht Dachstreben unter dem Tuch, acht Stützen zum Ring
    for i in range(8):
        r = Vector([(1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)][i] + (0,)) * HALB
        am = lambda k, tief: Vector((r.x * k, r.y * k, SPITZE + (TRAUFE - SPITZE) * k - tief))
        flach = r.normalized()
        l = (am(1, 0) - am(0, 0)).normalized()
        o = Vector((0, 0, 1)) - l * l.z
        tief = .026 if i % 2 else .020
        balken(am(.022, tief), am(.992, tief), .020, .030, LACK, o, .02 * i, True)
        balken(am(.965, tief), am(.996, tief), .024, .034, DUNKEL, o, 0, True)
        balken(flach * .04 + Vector((0, 0, SCHIEBER)), am(STREBE, tief + .028), .015, .025, LACK, o, .03 * i + .1)
        balken(am(STREBE - .03, tief + .012), am(STREBE + .03, tief + .012), .026, .048, STAHL, o, .1, True)
    # --- Stahlhülse mit Fußplatte und zwei Klemmschrauben
    rohr((0, 0, .02), (0, 0, .42), HUELSE, STAHL, 14, None, True)
    balken((0, -.15, .026), (0, .15, .026), .30, .010, STAHL, (0, 0, 1), -.30, True)
    for z in (.20, .36):
        rohr((HUELSE - .004, 0, z), (HUELSE + .012, 0, z), .011, STAHL, 6, None, True, ab=.25)
        rohr((HUELSE + .012, 0, z), (HUELSE + .045, 0, z), .005, STAHL, 6, None, True, ab=.25)
    # --- vier Gehwegplatten mit 6 mm Fuge, fast im Sand
    for k in range(4):
        x, y = (-1, 1)[k % 2] * (PLATTE / 2 + .003), (-1, 1)[k // 2] * (PLATTE / 2 + .003)
        h, tief, schief = PLATTE / 2, -.10, (.000, .003, -.002, .002)[k]
        bx, by = BETON[0] + (k % 2) * PLATTE, BETON[1] + (k // 2) * (PLATTE - .015)
        bb, bh = PLATTE - .02, PLATTE - .03
        rand = .006
        e = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
        o = len(v)
        for hh, z in ((h - rand, .021), (h, .015), (h, tief)):
            v.extend(Vector((x + a * hh, y + b * hh, z + schief * a)) for a, b in e)
        p = lambda a, b, m=1.: (bx + bb * (.5 + a * m / 2), by + bh * (.5 - b * m / 2))
        dazu(range(o, o + 4), [p(a, b, .976) for a, b in e], 1, False)
        for j in range(4):
            n = (j + 1) % 4
            dazu((o + 4 + j, o + 4 + n, o + n, o + j), (p(*e[j]), p(*e[n]), p(*e[n], .976), p(*e[j], .976)), 1, False)
            dazu((o + 8 + j, o + 8 + n, o + 4 + n, o + 4 + j), ((bx, by + .115), (bx + bb, by + .115), (bx + bb, by), (bx, by)), 1, False)

    me = bpy.data.meshes.new("schirm_schwarz")
    me.from_pydata(v, [], f)
    a, w = me.uv_layers.new(name="UVMap"), me.uv_layers.new(name="Wind")
    a.data.foreach_set("uv", [c for g in uv for x, y in g for c in (x * S / W, 1 - y * S / H)])
    w.data.foreach_set("uv", [c for g in wind for x in g for c in (0, x)])
    for m in mats:
        me.materials.append(m)
    me.polygons.foreach_set("material_index", mat)
    me.polygons.foreach_set("use_smooth", glatt)
    print("GEAENDERT DURCH VALIDATE", me.validate(verbose=True))
    me.update()
    falsch = sum(1 for p in me.polygons if p.material_index == 0 and p.normal.z < -.05)
    me.calc_loop_triangles()
    tri = [sum(1 for t in me.loop_triangles if t.material_index == i) for i in (0, 1)]
    print("SCHIRM Dreiecke Tuch %d, Gestell %d; Tuch falsch herum %d" % (*tri, falsch))
    ob = bpy.data.objects.new("schirm_schwarz", me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


# ------------------------------------------------------------------ im offenen Master
HAUS_U, HAUS_W, DREH = 2.05, -4.20, math.radians(-14)          # im Sand direkt vor der Terrasse, zwischen linkem Fenster und Tür


def platz(u=HAUS_U, w=HAUS_W):
    return 29.36 + u * math.sin(DREH) + w * math.cos(DREH), -20.16 - u * math.cos(DREH) + w * math.sin(DREH)


def in_master(ziel, hoehe=0.):
    """hoehe = Boden an der Stelle; nur beim ersten Lauf nötig"""
    assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
    assert not any(len(w.modal_operators) for w in bpy.context.window_manager.windows)
    ob = bpy.data.objects.get("Schirm_schwarz_1")
    alt = ob.data if ob else None
    am, ai = [], []
    if alt:                                                    # Namen frei machen
        am = list(alt.materials)
        ai = list({n.image for m in am for n in m.node_tree.nodes if n.type == "TEX_IMAGE"})
        for x in [alt] + am + ai:
            x.name += "_alt"
    with bpy.data.libraries.load(ziel) as (_, her):
        her.objects = ["schirm_schwarz"]
    neu = her.objects[0]
    if alt:                                                    # nur das Netz ersetzen, die Lage gehört dem Nutzer
        ob.data = neu.data
        bpy.data.meshes.remove(alt)
        for m in am:
            bpy.data.materials.remove(m)
        for i in ai:
            bpy.data.images.remove(i)
    else:
        c = bpy.data.collections.get("Neu_schirm_schwarz")
        if not c:
            c = bpy.data.collections.new("Neu_schirm_schwarz")
            bpy.data.collections["Strand_Objekte"].children.link(c)
        ob = bpy.data.objects.new("Schirm_schwarz_1", neu.data)
        c.objects.link(ob)
        ob.location = (*platz(), hoehe)
        ob.rotation_euler.z = DREH
    for m in ob.data.materials:
        for n in m.node_tree.nodes:
            if n.type == "TEX_IMAGE":
                n.image.filepath_raw = "//" + n.image.name + ".jpg"            # eingepackt; der Export nimmt den Dateinamen
    bpy.data.objects.remove(neu)
    return ob


def vorschau(pre):
    s = bpy.context.scene
    sand = bpy.data.materials.new("Sand")
    sand.use_nodes = True
    next(n for n in sand.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (.45, .36, .25, 1)
    bpy.ops.mesh.primitive_plane_add(size=60)
    bpy.context.object.data.materials.append(sand)
    li = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN"))
    li.data.energy, li.data.angle, li.rotation_euler = 3.5, .02, (.75, .2, .6)
    s.collection.objects.link(li)
    s.world = bpy.data.worlds.new("w")
    s.world.use_nodes = True
    next(n for n in s.world.node_tree.nodes if n.type == "BACKGROUND").inputs[0].default_value = (.55, .65, .8, 1)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    s.collection.objects.link(cam)
    s.camera = cam
    s.render.engine, s.cycles.samples, s.cycles.use_denoising = "CYCLES", 24, True
    s.render.resolution_x, s.render.resolution_y = 1100, 800
    s.view_settings.view_transform = "Standard"
    for n, p, z, l in (("vorn", (1.6, -8.5, 2.0), (0, 0, 2.0), 45), ("unten", (-2.3, 2.4, 1.6), (.5, -.6, 2.4), 22), ("oben", (3.5, -6, 6.5), (0, 0, 2.6), 45),
                       ("nah", (.5, -3.6, 2.6), (.4, -1.9, 2.5), 40), ("fuss", (.7, -1.0, .9), (0, 0, .12), 40), ("ring", (.5, -.8, 1.95), (0, 0, 2.6), 28)):
        cam.location, cam.data.lens = p, l
        cam.rotation_euler = (Vector(z) - Vector(p)).to_track_quat("-Z", "Y").to_euler()
        s.render.filepath = pre + n + ".png"
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__" and "--" in sys.argv:
    arg = sys.argv[sys.argv.index("--") + 1:]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ziel = os.path.abspath(arg[0])
    ordner = os.path.dirname(ziel)
    os.makedirs(ordner, exist_ok=True)
    farbe, relief, rau = bilder()
    ims = (bild(BILD, farbe, os.path.join(ordner, BILD + ".jpg"), True),
           bild(BILD + "_relief", relief, os.path.join(ordner, "schirm_schwarz_%s_relief.jpg" % BILD), False),
           bild(BILD + "_rau", rau, os.path.join(ordner, "schirm_schwarz_%s_rau.jpg" % BILD), False))
    netz((material(STOFF, ims, True), material(REST, ims, False)))
    bpy.ops.wm.save_as_mainfile(filepath=ziel)
    if len(arg) > 1:
        vorschau(os.path.abspath(arg[1]))
