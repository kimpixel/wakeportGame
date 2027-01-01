# Topfpflanzen auf den Tischen vor dem Shop (Art Neu_tischpflanze im Blender-Master), nach einem Foto des Nutzers: schwarzer
# Kunststofftopf (oben 11,5 cm), Grasbüschel und drei gelbgrüne Blütenkugeln (Kugellauch, 7,5 cm), zusammen gut 45 cm hoch.
# Drei Fassungen (tischpflanze_1 … _3) mit verschieden hohen Kugeln; weitere einfach im Master kopieren und drehen.
#
# 1) Bilder:   blender -b --factory-startup --python tools/strand/build_tischpflanze.py -- FARBBILD.jpg assets/buildings/relief [VORSCHAU-PRÄFIX]
# 2) Master:   Skript in Blender laden (__name__ nicht "__main__", __file__ setzen) und in_master(FARBBILD, ORDNER_RELIEF); danach export_strand.ps1.
#              Stehen schon Pflanzen da, werden nur die Netze ersetzt, ihre Lage bleibt.
# Materialien: "Tischpflanze" (Topf, Erde) fest, "Halme_Tisch" (Gras, Stiele, Blüten) biegt der Wind (BeachProps._build_bar, bar_plant.gdshader),
# UV-Ebene "Wind" = (0, Biegsamkeit). Jede Blütenkugel hat überall die Biegsamkeit ihres Stielendes und schwingt als Ganzes.
# Tische: die Mitte der Plätze, an denen Ava abstellt (AvaService.ZIELE), und die Plätze der Gäste bleiben frei (TISCHE).
import importlib.util
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector


def helfer(name):
    q = importlib.util.spec_from_file_location(name, os.path.join(os.path.dirname(os.path.abspath(__file__)), name + ".py"))
    m = importlib.util.module_from_spec(q)
    q.loader.exec_module(m)
    return m


wc = helfer("build_wegweiser_wc")
wc.W, wc.H = W, H = 1024, 1024
ART, BILD = "tischpflanze", "pflanze"
TOPF, RAND, ERDE = (0, 0, 1024, 300), (0, 304, 1024, 352), (0, 360, 256, 616)          # Felder im Bild (x0, y0, x1, y1 von oben)
HALME, HALM = (264, 360, 776, 1020), 64                                                # acht Halme nebeneinander, unten = Wurzel
BLUETE, KERN, STIEL = (784, 360, 1016, 592), (784, 600, 1016, 700), (784, 704, 1016, 1020)     # Blüte: x = Mitte -> Spitze
HOCH, R_UNTEN, R_OBEN, R_RAND = .110, .041, .054, .0585                                # Topf
KUGEL = .0375                                                                          # Radius samt Blütenspitzen
BIEGSAM = .30                                                                          # Anteil der Biegung von bar_plant.gdshader an der Spitze
FASSUNGEN = {"tischpflanze_1": (5, (.265, .315, .345)), "tischpflanze_2": (17, (.250, .285, .330)), "tischpflanze_3": (29, (.275, .295, .355))}     # Zufall, Höhe der Kugeln über der Erde
# Modell, Objekt darunter, Versatz zur Mitte (Blender x, y), Drehung
TISCHE = [("tischpflanze_1", "glastisch.001", (.07, .245), 20), ("tischpflanze_2", "glastisch.002", (.06, .25), 140),
          ("tischpflanze_3", "glastisch.003", (.05, -.06), 250), ("tischpflanze_2", "stehtisch_lang", (-.34, .01), 300)]


# ---------------------------------------------------------------- Bild

def bilder(farbbild, relief):
    rng = np.random.default_rng(7)
    farbe, hoehe, rau = np.full((H, W, 3), .16), np.zeros((H, W)), np.full((H, W), .6)

    def setzen(feld, f, h=0., r=.6):
        x0, y0, x1, y1 = feld
        farbe[y0:y1, x0:x1], hoehe[y0:y1, x0:x1], rau[y0:y1, x0:x1] = np.clip(f, 0, 1), h, r

    def gitter(feld):
        h, w = feld[3] - feld[1], feld[2] - feld[0]
        y, x = np.mgrid[0:h, 0:w].astype(float)
        return (h, w), y / h, x / w
    # Topf: mattschwarzer Spritzguss, feine Narbung, Staub und Wasserränder zum Boden hin, ein paar Kratzer
    for feld in (TOPF, RAND):
        form, y, x = gitter(feld)
        korn, fleck = wc.rauschen(rng, form, 1.1, 1.1), wc.rauschen(rng, form, 40, 18)
        staub = np.clip(.35 * fleck + (1.4 * y - .9 if feld == TOPF else .15), 0, 1)
        kratzer = np.clip(wc.rauschen(rng, form, 22, .7) - 2.7, 0, 1)
        ton = .150 + .008 * korn + .006 * fleck + .05 * staub + .05 * kratzer
        setzen(feld, ton[..., None] * np.array((1.0, 1.01, 1.02)) + staub[..., None] * np.array((.022, .014, 0)), .35 * korn - 1.2 * kratzer,
               np.clip(.50 + .22 * staub + .03 * korn, 0, 1))
    # Erde: dunkle Krümel, helle Fasern
    form, y, x = gitter(ERDE)
    krume = .6 * wc.rauschen(rng, form, 5, 5) + .4 * wc.rauschen(rng, form, 1.6, 1.6)
    faser = np.clip(wc.rauschen(rng, form, 9, .9) - 2.1, 0, 1)
    setzen(ERDE, (.20 + .055 * krume + .22 * faser)[..., None] * np.array((1.12, .92, .74)), 3.5 * krume, .93)
    # Halme: unten hell, oben satt, Spitzen teils gelb; Mittelrippe und feine Längsadern
    form, y, x = gitter(HALME)
    n = round((HALME[2] - HALME[0]) / HALM)
    quer, nr = (x * n) % 1, np.minimum((x * n).astype(int), n - 1)
    ader = wc.rauschen(rng, form, 1.2, 70)
    ton = rng.uniform(.84, 1.14, n)[nr] * (1 + .06 * ader + .05 * wc.rauschen(rng, form, 12, 30)) * (1 + .22 * np.exp(-((quer - .5) / .07) ** 2))
    gruen = np.array((.290, .420, .150)) * (1 - y[..., None]) + np.array((.430, .500, .270)) * y[..., None]
    gelb = np.clip((.10 - y) / .10, 0, 1) * rng.uniform(0, .9, n)[nr]
    setzen(HALME, (gruen * (1 - gelb[..., None]) + np.array((.62, .56, .30)) * gelb[..., None]) * ton[..., None])
    # Blütenblatt von der Mitte (grün) zur Spitze (blasses Gelb), dahinter der dunklere Kern, Stiel
    form, y, x = gitter(BLUETE)
    t = np.clip(x * 1.5 - .1, 0, 1)[..., None]
    f = np.array((.560, .600, .230)) * (1 - t) + np.array((.925, .915, .560)) * t
    setzen(BLUETE, f * (1 + .035 * wc.rauschen(rng, form, 14, 2) + .05 * np.sin(y * 31))[..., None])
    form, y, x = gitter(KERN)
    setzen(KERN, np.array((.480, .530, .200)) * (1 + .12 * wc.rauschen(rng, form, 4, 4))[..., None])
    form, y, x = gitter(STIEL)
    setzen(STIEL, np.array((.380, .480, .210)) * (1 + .06 * wc.rauschen(rng, form, 2, 50))[..., None])
    wc.karten(farbe, hoehe, rau, farbbild, os.path.join(relief, ART + "_" + BILD))


# ---------------------------------------------------------------- Modell

class Netz:
    def __init__(self):
        self.v, self.f, self.uv, self.wind, self.mat, self.glatt = [], [], [], [], [], []

    def punkt(self, p):
        self.v.append(tuple(p))
        return len(self.v) - 1

    def flaeche(self, ecken, bild, mat=0, glatt=True, wind=None):
        self.f.append(ecken)
        self.uv += [(x / W, 1 - y / H) for x, y in bild]
        self.wind += [(0, w) for w in (wind or [0] * len(ecken))]
        self.mat.append(mat)
        self.glatt.append(glatt)

    def fertig(self, name, stoffe):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.v, [], self.f)
        for m in stoffe:
            me.materials.append(m)
        for ebene, werte in (("UVMap", self.uv), ("Wind", self.wind)):
            me.uv_layers.new(name=ebene).data.foreach_set("uv", np.array(werte, np.float32).ravel())
        me.uv_layers.active_index = 0
        me.polygons.foreach_set("material_index", self.mat)
        me.polygons.foreach_set("use_smooth", self.glatt)
        me.update()
        return me


def topf(n):
    k = 32
    rx = lambda feld, i, t: (feld[0] + 2 + (feld[2] - feld[0] - 4) * i / k, feld[1] + 2 + (feld[3] - feld[1] - 4) * t)
    u = HOCH - .015                                        # Unterkante des Rands
    # Abschnitte, innerhalb glatt, dazwischen scharfe Kante: [(Radius, Höhe, Lage im Feld)], Feld
    for feld, profil in ((TOPF, [(R_UNTEN - .003, 0, 1), (R_UNTEN, .003, .97), (R_OBEN, u, 0)]), (RAND, [(R_OBEN, u, 1), (R_RAND - .001, u, .9)]),
                         (RAND, [(R_RAND - .001, u, .9), (R_RAND, u + .002, .8), (R_RAND + .0005, HOCH - .002, .3), (R_RAND - .001, HOCH, .2), (R_RAND - .0035, HOCH - .0005, 0)]),
                         (TOPF, [(R_RAND - .0035, HOCH - .0005, 0), (R_OBEN - .003, HOCH - .022, .25)])):
        ring = [[n.punkt((math.cos(math.tau * i / k) * r, math.sin(math.tau * i / k) * r, z)) for i in range(k)] for r, z, _t in profil]
        for j in range(len(profil) - 1):
            for i in range(k):
                m = (i + 1) % k
                n.flaeche([ring[j][i], ring[j][m], ring[j + 1][m], ring[j + 1][i]],
                          [rx(feld, i, profil[j][2]), rx(feld, i + 1, profil[j][2]), rx(feld, i + 1, profil[j + 1][2]), rx(feld, i, profil[j + 1][2])])
    rund = lambda r, z: [Vector((math.cos(math.tau * i / k) * r, math.sin(math.tau * i / k) * r, z)) for i in range(k)]
    p = rund(R_UNTEN - .003, 0)[::-1]
    n.flaeche([n.punkt(q) for q in p], [(150 + q.x * 2600, 150 + q.y * 2600) for q in p], glatt=False)
    # Erde, zur Mitte leicht gewölbt
    c = ((ERDE[0] + ERDE[2]) / 2, (ERDE[1] + ERDE[3]) / 2)
    bild = lambda q: (c[0] + q.x * 2300, c[1] - q.y * 2300)
    a, i2 = rund(R_OBEN - .0025, HOCH - .021), rund(.026, HOCH - .015)
    A, B, M = [n.punkt(q) for q in a], [n.punkt(q) for q in i2], n.punkt((0, 0, HOCH - .013))
    for i in range(k):
        m = (i + 1) % k
        n.flaeche([A[i], A[m], B[m], B[i]], [bild(a[i]), bild(a[m]), bild(i2[m]), bild(i2[i])])
        n.flaeche([B[i], B[m], M], [bild(i2[i]), bild(i2[m]), c])


def bogen(start, richtung, neigung, kruemmung, lang, teile):
    """Punkte eines Halms: erst fast gerade hoch, zur Spitze hin immer mehr nach außen"""
    p, out = Vector(start), [Vector(start)]
    for i in range(teile):
        t = (i + .5) / teile
        w = neigung + kruemmung * t * t
        p = p + Vector((math.cos(richtung) * math.sin(w), math.sin(richtung) * math.sin(w), math.cos(w))) * lang / teile
        out.append(p.copy())
    return out


def halm(n, rng, erde):
    r, a = .034 * math.sqrt(rng.random()), rng.uniform(0, math.tau)
    lang = rng.uniform(.13, .25) * (1 if rng.random() < .85 else 1.25)
    richtung = a + rng.normal(0, .5)
    p = bogen((math.cos(a) * r, math.sin(a) * r, erde - .004), richtung, rng.uniform(.02, .16) + r * 7, rng.uniform(.3, 1.5), lang, 5)
    breit, dreh = rng.uniform(.0016, .0024), richtung + math.pi / 2 + rng.normal(0, .5)
    seite = Vector((math.cos(dreh), math.sin(dreh), 0))
    feld = HALME[0] + HALM * int(rng.integers(8))
    b = [1, 1, .95, .8, .5]
    t = [i / 5 for i in range(6)]
    wind = [BIEGSAM * (lang / .30) * q ** 2 for q in t]
    y = [HALME[3] - 3 - (HALME[3] - HALME[1] - 6) * q for q in t]
    l = [n.punkt(p[i] - seite * breit * b[i]) for i in range(5)]
    m = [n.punkt(p[i] + seite * breit * b[i]) for i in range(5)]
    s = n.punkt(p[5])
    x0, x1 = feld + 6, feld + HALM - 6
    for i in range(4):
        n.flaeche([l[i], m[i], m[i + 1], l[i + 1]], [(x0, y[i]), (x1, y[i]), (x1, y[i + 1]), (x0, y[i + 1])], 1, True, [wind[i], wind[i], wind[i + 1], wind[i + 1]])
    n.flaeche([l[4], m[4], s], [(x0, y[4]), (x1, y[4]), ((x0 + x1) / 2, y[5])], 1, True, [wind[4], wind[4], wind[5]])


def bluete(n, rng, erde, a, hoch):
    """Stiel und Kugel aus vielen kleinen Sternblüten"""
    teile, k = 7, 5
    p = bogen((math.cos(a) * .014, math.sin(a) * .014, erde - .004), a + rng.normal(0, .25), rng.uniform(.04, .12), rng.uniform(.10, .30), hoch, teile)
    wind = [BIEGSAM * (hoch / .30) * (i / teile) ** 2 for i in range(teile + 1)]
    ring = [[n.punkt(q + Vector((math.cos(math.tau * i / k), math.sin(math.tau * i / k), 0)) * (.0020 - .0005 * j / teile)) for i in range(k)] for j, q in enumerate(p)]
    sx, sy = lambda i: STIEL[0] + 4 + 224 * i / k, lambda j: STIEL[3] - 4 - 308 * j / teile
    for j in range(teile):
        for i in range(k):
            m = (i + 1) % k
            n.flaeche([ring[j][i], ring[j][m], ring[j + 1][m], ring[j + 1][i]], [(sx(i), sy(j)), (sx(i + 1), sy(j)), (sx(i + 1), sy(j + 1)), (sx(i), sy(j + 1))], 1, True,
                      [wind[j], wind[j], wind[j + 1], wind[j + 1]])
    w = wind[-1]
    gross = KUGEL * rng.uniform(.92, 1.05)
    c = p[-1] + (p[-1] - p[-2]).normalized() * gross * .72
    # Kern
    rk, br, la = gross * .72, 6, 10
    reihe = [[n.punkt(c + Vector((math.sin(math.pi * j / br) * math.cos(math.tau * i / la), math.sin(math.pi * j / br) * math.sin(math.tau * i / la), math.cos(math.pi * j / br))) * rk)
              for i in range(la if 0 < j < br else 1)] for j in range(br + 1)]
    kb = lambda i, j: (KERN[0] + 4 + 224 * i / la, KERN[1] + 4 + 92 * j / br)
    for j in range(br):
        for i in range(la):
            m = (i + 1) % la
            if j == 0:
                n.flaeche([reihe[0][0], reihe[1][i], reihe[1][m]], [kb(i + .5, 0), kb(i, 1), kb(i + 1, 1)], 1, True, [w] * 3)
            elif j == br - 1:
                n.flaeche([reihe[j][i], reihe[br][0], reihe[j][m]], [kb(i, j), kb(i + .5, br), kb(i + 1, j)], 1, True, [w] * 3)
            else:
                n.flaeche([reihe[j][i], reihe[j + 1][i], reihe[j + 1][m], reihe[j][m]], [kb(i, j), kb(i, j + 1), kb(i + 1, j + 1), kb(i + 1, j)], 1, True, [w] * 4)
    # Sternblüten, gleichmäßig über die Kugel verteilt (Goldener Winkel), jede etwas anders gedreht, geneigt und weit offen
    zahl = 105
    for i in range(zahl):
        z = 1 - 2 * (i + .5) / zahl
        f = i * 2.399963 + rng.normal(0, .07)
        d = Vector((math.sqrt(1 - z * z) * math.cos(f), math.sqrt(1 - z * z) * math.sin(f), z))
        d = (d + Vector(rng.normal(0, .09, 3))).normalized()
        s = d.cross(Vector((0, 0, 1)) if abs(d.z) < .9 else Vector((1, 0, 0))).normalized()
        q = d.cross(s)
        weit, rm, ra, dreh = rng.uniform(.0078, .0102), gross * rng.uniform(.74, .80), gross * rng.uniform(.93, 1.03), rng.uniform(0, math.tau)
        mitte = n.punkt(c + d * rm)
        y0 = rng.uniform(BLUETE[1] + 20, BLUETE[3] - 20)
        for b in range(5):
            e = lambda w0, r0, h0: n.punkt(c + d * h0 + (s * math.cos(w0) + q * math.sin(w0)) * r0)
            a0 = dreh + math.tau * b / 5
            li, re, sp = e(a0 - .46, weit * .62, rm + (ra - rm) * .7), e(a0 + .46, weit * .62, rm + (ra - rm) * .7), e(a0, weit, ra)
            n.flaeche([mitte, li, sp, re], [(BLUETE[0] + 4, y0), (BLUETE[0] + 130, y0 - 12), (BLUETE[2] - 6, y0), (BLUETE[0] + 130, y0 + 12)], 1, False, [w] * 4)


def pflanze(name, stoffe):
    zufall, hoehen = FASSUNGEN[name]
    rng = np.random.default_rng(zufall)
    n = Netz()
    topf(n)
    erde = HOCH - .015
    for _ in range(95):
        halm(n, rng, erde)
    a = rng.uniform(0, math.tau)
    for i, h in enumerate(hoehen):
        bluete(n, rng, erde, a + math.tau * i / 3, h - KUGEL)
    return n.fertig(name, stoffe)


def materialien(farbbild, relief):
    fest = wc.material(farbbild, relief, BILD, "Tischpflanze", ART)
    m = bpy.data.materials.get("Halme_Tisch") or bpy.data.materials.new("Halme_Tisch")
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    aus, p, b = (t.nodes.new("ShaderNode" + x) for x in ("OutputMaterial", "BsdfPrincipled", "TexImage"))
    b.image = bpy.data.images[BILD]
    p.inputs["Roughness"].default_value = .7
    t.links.new(b.outputs[0], p.inputs["Base Color"])
    t.links.new(p.outputs[0], aus.inputs[0])
    m.use_backface_culling = False
    return [fest, m]


def auf_tisch(name, x, y):
    """Höhe der Tischplatte an der Stelle x, y"""
    o = bpy.data.objects[name]
    inv = o.matrix_world.inverted()
    ok, l, _n, _i = o.ray_cast(inv @ Vector((x, y, o.matrix_world.translation.z + 2)), (inv.to_3x3() @ Vector((0, 0, -1))).normalized())
    assert ok, (name, x, y)
    return (o.matrix_world @ l).z


def in_master(farbbild, relief):
    assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
    assert not any(len(w.modal_operators) for w in bpy.context.window_manager.windows)
    stoffe, netze = materialien(farbbild, relief), {}
    for name in FASSUNGEN:
        alt = bpy.data.meshes.get(name)
        me = pflanze(name, stoffe)
        if alt:
            alt.user_remap(me)
            bpy.data.meshes.remove(alt)
        me.name = name
        netze[name] = me
    col = bpy.data.collections.get("Neu_" + ART)
    if col is None:
        col = bpy.data.collections.new("Neu_" + ART)
        bpy.data.collections["Strand_Objekte"].children.link(col)
        for i, (name, tisch, (dx, dy), grad) in enumerate(TISCHE):
            p = bpy.data.objects[tisch].matrix_world.translation
            x, y = p.x + dx, p.y + dy
            o = bpy.data.objects.new("Tischpflanze_%d" % (i + 1), netze[name])
            o.location, o.rotation_euler.z = (x, y, auf_tisch(tisch, x, y)), math.radians(grad)
            o["boden"] = False
            col.objects.link(o)
    bpy.context.view_layer.update()
    return [(o.name, o.data.name, [round(v, 3) for v in o.location]) for o in col.objects]


if __name__ == "__main__" and "--" in sys.argv:
    a = [os.path.abspath(p) for p in sys.argv[sys.argv.index("--") + 1:]]
    bilder(a[0], a[1])
    if len(a) > 2:
        stoffe = materialien(a[0], a[1])
        netze = [pflanze(k, stoffe) for k in FASSUNGEN]
        for me in netze:
            me.calc_loop_triangles()
            print("PFLANZE", me.name, len(me.loop_triangles), "Dreiecke, hoch", round(max(v.co.z for v in me.vertices), 3))
        wc.buehne([(me, i * .42 - .42, 0, 0) for i, me in enumerate(netze)],
                  [(a[2] + "_alle.png", (0, -1.7, .55), (0, 0, .2), 50), (a[2] + "_nah.png", (-.30, -.52, .50), (-.42, 0, .24), 40)], (1000, 800))
