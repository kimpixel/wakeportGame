# Wegweiser „FLUCHTWEG“ / „WC“ hinter der Grillhütte (Collection Neu_schild im Blender-Master), nach einem Foto des Nutzers:
# zwei verwitterte Bretter mit weiß gemaltem Rand und Pinselschrift, beide Pfeile nach links, an einem runden, leicht schiefen Pfosten.
# Die Schrift ist mit Pinselstrichen gezeichnet, vom Foto abgelesen; das Holz der Bretter ist gerechnet (keine fremden Bilder). Rückseite: blankes Holz.
# Mast: bei allen Wegweisern dieselbe Textur (Nutzervorgabe) = Material Schild_Wegweiser vom Wegweiser am Shop (build_flaggen.py).
#
# 1) Bilder:   blender -b --factory-startup --python tools/strand/build_wegweiser_wc.py -- FARBBILD.jpg assets/buildings/relief [VORSCHAU.png]
#              (Farbbild irgendwohin, es wird im Master eingepackt; Relief und Rauheit gehen direkt ins Projekt)
# 2) Master:   Skript in Blender laden (__name__ nicht "__main__") und in_master(FARBBILD, ORDNER_RELIEF) aufrufen; danach export_strand.ps1.
#              Steht das Schild schon da, wird nur das Netz ersetzt, die Lage bleibt.
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

NAME = "wegweiser_wc"                      # Bild im Spiel: schild_wegweiser_wc.jpg
W, H, PX = 2048, 640, 1150                 # Bildgröße, Pixel je Meter
DICK = .020                                # Brettstärke
R, OBEN, UNTEN = .029, 1.60, -.45          # Pfosten: Radius, Oberkante, Ende im Boden
SCHIEF = math.radians(2)                   # Pfosten neigt sich nach links (Pfeilseite)

# Je Schild: Spitze, Länge ab den Schultern, Höhe (m); Pfosten ab der Spitze, Mitte über dem Boden, Neigung (rechts höher), Rand;
# ecken = Schultern/rechte Ecken im Foto-Ausschnitt (Pixel: oben links, unten links, oben rechts, unten rechts), breite = Pinsel (m);
# züge = Pinselstriche im selben Ausschnitt, True = runder Zug
SCHILDER = [
    dict(spitze=.092, lang=.768, hoch=.222, pfosten=.418, mitte=1.46, neigung=2.2, rand=.0095, breite=.0155,
         ecken=((188, 120), (185, 440), (1390, 38), (1385, 412)), schrauben=((675, 205), (677, 318)),
         zuege=[(False, (240, 165), (256, 385)), (False, (240, 173), (303, 160)), (False, (250, 241), (292, 236)),                 # F
                (False, (335, 160), (345, 375), (403, 366)),                                                                       # L
                (True, (430, 148), (431, 250), (433, 330), (446, 366), (470, 375), (494, 363), (507, 325), (511, 240), (512, 145)),  # U
                (True, (612, 142), (572, 166), (547, 215), (543, 272), (559, 330), (590, 369), (628, 380)),                         # C
                (False, (640, 135), (652, 375)), (False, (706, 130), (714, 375)), (False, (650, 250), (710, 245)),                 # H
                (False, (730, 131), (815, 125)), (False, (775, 130), (775, 368)),                                                  # T
                (False, (845, 125), (893, 362), (940, 235), (972, 358), (1025, 115)),                                              # W
                (False, (1068, 115), (1066, 355), (1140, 353)), (False, (1068, 118), (1135, 113)), (False, (1068, 235), (1125, 230)),  # E
                (True, (1285, 108), (1230, 121), (1181, 165), (1156, 230), (1161, 300), (1190, 343), (1240, 354), (1285, 335), (1303, 292), (1302, 250)),
                (False, (1302, 250), (1240, 252))]),                                                                               # G
    dict(spitze=.106, lang=.492, hoch=.210, pfosten=.297, mitte=1.09, neigung=1.0, rand=.0190, breite=.0168,
         ecken=((205, 62), (222, 418), (1068, 35), (1068, 408)), schrauben=((543, 200), (545, 290)),
         zuege=[(False, (555, 165), (618, 330), (660, 255), (718, 322), (762, 155)),                                               # W
                (True, (925, 152), (878, 153), (836, 181), (815, 236), (830, 290), (872, 321), (930, 325))]),                      # C
]
# Felder im Bild (Zeile von oben): je Schild Vorderseite und Rückseite, dann Kanten
FELD = {("vorn", 0): (8, 8), ("vorn", 1): (1040, 8), ("hinten", 0): (8, 278), ("hinten", 1): (1040, 278)}
KANTE = (560, 600)
# Mastholz in bilder/wegweiser_beidseitig.jpg (1024 x 1776): Mitte des Streifens und m je Bildbreite, wie wegweiser() in build_flaggen.py
MAST_MITTE, MAST_M, MAST_H = 1604, 1.58, 1776


# ---------------------------------------------------------------- Bilder
def weich(a, rx, ry):
    fy, fx = np.fft.fftfreq(a.shape[0])[:, None], np.fft.fftfreq(a.shape[1])[None]
    return np.fft.ifft2(np.fft.fft2(a) * np.exp(-2 * np.pi ** 2 * ((fx * rx) ** 2 + (fy * ry) ** 2))).real


def rauschen(rng, form, rx, ry):
    a = weich(rng.standard_normal(form), rx, ry)
    return a / a.std()


def holz(rng, h, w, aeste, ton=1.0):
    """Verwittertes graues Brett, Faser waagrecht: Farbe, Höhe (Pixel), Rauheit"""
    y, x = np.mgrid[0:h, 0:w].astype(float)
    form = (h, w)
    q = y + 9 * rauschen(rng, form, 330, 45) + 1.5 * rauschen(rng, form, 90, 14) + rng.uniform(0, 90)
    ast = np.zeros(form)
    for ax, ay, g in aeste:                                    # Jahresringe laufen um die Äste herum
        cx, cy = ax * w, ay * h
        d = np.hypot((x - cx) / 1.7, y - cy) / g
        q += np.sign(y - cy) * -g * 1.5 * np.exp(-np.hypot((x - cx) / 5, y - cy) / g / 1.5)
        ast = np.maximum(ast, np.clip(1.4 - d, 0, 1) * (.75 + .25 * np.cos(d * 12)))
    ringe = .5 + .5 * np.sin(q * .42 + 1.9 * np.sin(q * .083))
    faser = rauschen(rng, form, 60, .8) * .6 + rauschen(rng, form, 16, .6) * .4
    riss = np.clip(rauschen(rng, form, 110, .9) - 2.0, 0, 1)      # feine Trockenrisse
    fleck = rauschen(rng, form, 190, 34)
    f = 1 + .14 * (ringe - .5) + .08 * faser + .06 * fleck
    f = f * (1 - .62 * riss) * (1 - .50 * ast)
    warm = np.clip(rauschen(rng, form, 150, 20) * .22, 0, 1)[..., None]
    farbe = np.array((.560, .530, .495)) * ton * f[..., None] * (1 + warm * np.array((.09, .01, -.08)))
    hoehe = 1.5 * ringe + .55 * faser - 4.5 * riss - 1.2 * ast
    return farbe, hoehe, .90 + .03 * faser - .05 * ringe + .05 * riss


def rund(punkte):
    """Catmull-Rom durch die Punkte"""
    p = [punkte[0], *punkte, punkte[-1]]
    aus = []
    for a, b, c, d in zip(p, p[1:], p[2:], p[3:]):
        for i in range(10):
            t = i / 10
            aus.append(tuple(.5 * (2 * b[k] + (c[k] - a[k]) * t + (2 * a[k] - 5 * b[k] + 4 * c[k] - d[k]) * t * t
                                   + (3 * b[k] - a[k] - 3 * c[k] + d[k]) * t ** 3) for k in (0, 1)))
    return aus + [punkte[-1]]


def auf_brett(s, p):
    """Foto-Ausschnitt -> Brett in m: x ab dem linken Ende (Spitze, bei rechts = True das stumpfe Ende), z ab der Unterkante"""
    ol, ul, orr, ur = s["ecken"]
    t = (p[0] - ol[0]) / (orr[0] - ol[0])
    oben, unten = ol[1] + (orr[1] - ol[1]) * t, ul[1] + (ur[1] - ul[1]) * t
    return (0 if s.get("rechts") else s["spitze"]) + t * s["lang"], (unten - p[1]) / (unten - oben) * s["hoch"]


def umriss(s):
    """gegen den Uhrzeigersinn von vorne, ab der Spitze"""
    e = s["spitze"] + s["lang"]
    if s.get("rechts"):
        return [(e, s["hoch"] / 2), (s["lang"], s["hoch"]), (0, s["hoch"]), (0, 0), (s["lang"], 0)]
    return [(0, s["hoch"] / 2), (s["spitze"], 0), (e, 0), (e, s["hoch"]), (s["spitze"], s["hoch"])]


def abstand(x, y, p, q):
    dx, dy = q[0] - p[0], q[1] - p[1]
    t = np.clip(((x - p[0]) * dx + (y - p[1]) * dy) / max(dx * dx + dy * dy, 1e-9), 0, 1)
    return np.hypot(x - p[0] - t * dx, y - p[1] - t * dy)


def schraube(farbe, hoehe, rau, cx, cy, rng):
    """Schraubenkopf (8 mm) mit Rostfahne nach unten"""
    h, w = hoehe.shape
    yy, xx = np.mgrid[0:h, 0:w]
    d = np.hypot(xx - cx, yy - cy)
    lauf = np.exp(-((xx - cx) / 3.5) ** 2) * np.clip((yy - cy) / 5, 0, 1) * np.exp(-np.clip(yy - cy, 0, None) / 20) * .35
    farbe *= 1 - lauf[..., None] * np.array((.2, .5, .7))
    farbe *= 1 - np.clip(6.5 - d, 0, 1)[..., None] * .6
    kopf = np.clip(5 - d, 0, 1)
    a = rng.uniform(0, math.pi)
    u, v = (xx - cx) * math.cos(a) + (yy - cy) * math.sin(a), (yy - cy) * math.cos(a) - (xx - cx) * math.sin(a)
    kreuz = (np.minimum(abs(u), abs(v)) < .9) * (d < 3.4)
    farbe[:] = farbe * (1 - kopf[..., None]) + kopf[..., None] * np.array((.47, .44, .40)) * (1 - .65 * kreuz)[..., None]
    hoehe[:] = hoehe * (1 - kopf) + kopf * (1.0 - 2 * kreuz)
    rau[:] = rau * (1 - kopf) + kopf * .55


def farbe_auf(s, farbe, hoehe, rau, rng):
    """Weißer Rand und Schrift: deckend, in Rissen und auf Fasern dünner, Kanten vom Pinsel unruhig"""
    h, w = hoehe.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(float)
    wx = rauschen(rng, (h, w), 22, 22) * .0008 + rauschen(rng, (h, w), 5, 3) * .00016
    wy = rauschen(rng, (h, w), 24, 18) * .0008 + rauschen(rng, (h, w), 6, 3) * .00016
    x, z = xx / PX + wx, s["hoch"] - yy / PX + wy
    maske = np.zeros((h, w))
    u = umriss(s)
    for i in range(5):
        dick = s["rand"] * (1 + .10 * rauschen(rng, (h, w), 40, 40))
        maske = np.maximum(maske, np.clip((dick - abstand(x, z, u[i], u[(i + 1) % 5])) * PX / 1.6 + .5, 0, 1))
    aussen = np.zeros((h, w), bool)                            # außerhalb der Pfeilform weiß weiterführen (Mipmaps)
    aussen |= (w / PX - xx / PX if s.get("rechts") else xx / PX) < s["spitze"] * abs(1 - 2 * yy / PX / s["hoch"])
    maske[aussen] = 1
    druck = 1 + .10 * rauschen(rng, (h, w), 30, 30)            # Pinsel mal breiter, mal schmaler
    for krumm, *punkte in s["zuege"]:
        p = [auf_brett(s, q) for q in (rund(punkte) if krumm else punkte)]
        for a, b in zip(p, p[1:]):
            maske = np.maximum(maske, np.clip((s["breite"] / 2 * druck - abstand(x, z, a, b)) * PX / 1.6 + .5, 0, 1))
    tief = np.clip((weich(hoehe, 5, 5) - hoehe) * .55, 0, 1)
    deckt = maske * np.clip(1.04 - tief * .55 - .10 * np.clip(rauschen(rng, (h, w), 26, 3) - 1.0, 0, 1.5), .15, 1)
    weiss = np.array((.90, .895, .875)) * (1 + .018 * rauschen(rng, (h, w), 30, 2) + .012 * rauschen(rng, (h, w), 60, 60))[..., None]
    farbe[:] = farbe * (1 - deckt[..., None]) + weiss * deckt[..., None]
    hoehe[:] = hoehe * (1 - .45 * maske) + 1.1 * weich(maske, .7, .7)
    rau[:] = rau * (1 - deckt) + .62 * deckt


def speichern(p, pfad, farbe):
    voll = np.ones((H, W, 4), np.float32)
    voll[..., :3] = np.clip(p if p.ndim == 3 else p[..., None], 0, 1)
    im = bpy.data.images.new("aus", W, H)
    if not farbe:
        im.colorspace_settings.name = "Non-Color"
    im.pixels.foreach_set(voll[::-1].ravel())
    im.filepath_raw, im.file_format = pfad, "JPEG"
    im.save(quality=92)
    if not farbe and not os.path.exists(pfad + ".import"):
        with open(pfad + ".import", "w", newline="\n") as f:
            f.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=false\n'
                    f'compress/normal_map={1 if pfad.endswith("relief.jpg") else 2}\nmipmaps/generate=true\ndetect_3d/compress_to=0\n')
    print("WEGWEISER", os.path.basename(pfad))


def karten(farbe, hoehe, rau, farbbild, relief):
    """relief = Pfad ohne _relief.jpg / _rau.jpg"""
    gx, gy = (np.roll(hoehe, -1, 1) - np.roll(hoehe, 1, 1)) / 2, (np.roll(hoehe, -1, 0) - np.roll(hoehe, 1, 0)) / 2
    gx, gy = gx * .55, gy * .55
    l = np.hypot(gx, gy)
    k = np.tanh(l) / np.maximum(l, 1e-6)
    n = np.stack([-gx * k, gy * k, np.ones_like(gx)], -1)
    speichern(farbe, farbbild, True)
    speichern(n / np.linalg.norm(n, axis=-1, keepdims=True) * .5 + .5, relief + "_relief.jpg", False)
    speichern(rau, relief + "_rau.jpg", False)


def bilder(farbbild, relief):
    rng = np.random.default_rng(31)
    farbe, hoehe, rau = holz(rng, H, W, [])                    # Grund, damit nirgends eine harte Kante liegt

    def setzen(x, y, teil):
        for ziel, t in zip((farbe, hoehe, rau), teil):
            ziel[y:y + t.shape[0], x:x + t.shape[1]] = t
    aeste = {("vorn", 0): [(.86, .30, 15)], ("vorn", 1): [(.28, .44, 7), (.49, .24, 5)], ("hinten", 0): [(.22, .6, 10), (.7, .35, 7)], ("hinten", 1): [(.6, .55, 9)]}
    for (seite, i), (x, y) in FELD.items():
        s = SCHILDER[i]
        h, w = round(s["hoch"] * PX), round((s["spitze"] + s["lang"]) * PX)
        teil = holz(rng, h, w, aeste[seite, i], 1.0 if seite == "vorn" else .90)
        if seite == "vorn":
            farbe_auf(s, *teil, rng)
            for p in s["schrauben"]:
                a, b = auf_brett(s, p)
                schraube(*teil, a * PX, (s["hoch"] - b) * PX, rng)
        setzen(x, y, teil)
    a, e = KANTE
    f, h, r = holz(rng, e - a, W, [], .85)
    setzen(0, a, (f, h, r))
    karten(farbe, hoehe, rau, farbbild, os.path.join(relief, "schild_" + NAME))


# ---------------------------------------------------------------- Modell
def material(farbbild, relief, name=NAME, stoff="Schild_Wegweiser_WC", art="schild"):
    """Relief und Rauheit zeigt nur Blender (Knoten „Ansicht…“); im Spiel schaltet sie BeachProps.set_relief zu"""
    ma = bpy.data.materials.get(stoff) or bpy.data.materials.new(stoff)
    ma.use_nodes = True
    nt = ma.node_tree
    nt.nodes.clear()
    aus, b = nt.nodes.new("ShaderNodeOutputMaterial"), nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(b.outputs[0], aus.inputs[0])

    def bild(pfad, bildname, knoten, daten):
        alt = bpy.data.images.get(bildname)
        if alt:
            bpy.data.images.remove(alt)
        im = bpy.data.images.load(pfad)
        im.name = bildname
        if daten:
            im.colorspace_settings.name = "Non-Color"
        im.pack()
        im.filepath_raw = "//" + bildname + (".jpg" if not bildname.endswith(".jpg") else "")     # der Export nimmt den Dateinamen
        n = nt.nodes.new("ShaderNodeTexImage")
        n.name, n.image = knoten, im
        return n
    t = bild(farbbild, name, "Farbe", False)
    ma["farbbild"] = t.name
    nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = .88
    karte = art + "_" + name + "_%s.jpg"
    r = bild(os.path.join(relief, karte % "relief"), karte % "relief", "Ansicht_relief", True)
    q = bild(os.path.join(relief, karte % "rau"), karte % "rau", "Ansicht_rau", True)
    m = nt.nodes.new("ShaderNodeNormalMap")
    m.name = "Ansicht_normal"
    nt.links.new(r.outputs["Color"], m.inputs["Color"])
    nt.links.new(m.outputs["Normal"], b.inputs["Normal"])
    nt.links.new(q.outputs["Color"], b.inputs["Roughness"])
    ma.use_backface_culling = True
    return ma


def mastholz(projekt):
    """Dasselbe Material wie am Wegweiser vor dem Shop; im Master ist es schon da"""
    ma = bpy.data.materials.get("Schild_Wegweiser")
    if ma is None:                                             # nur für die Vorschau im Hintergrund
        ma = bpy.data.materials.new("Schild_Wegweiser")
        ma.use_nodes = True
        b = next(n for n in ma.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        b.inputs["Roughness"].default_value = .8
        n = ma.node_tree.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(os.path.join(projekt, "tools", "strand", "bilder", "wegweiser_beidseitig.jpg"))
        ma.node_tree.links.new(n.outputs["Color"], b.inputs["Base Color"])
    return ma


def netz(ma, mast):
    """Vorderseite = -y, Pfeile nach -x, Ursprung = Pfosten am Boden"""
    v, f, uv, glatt, stoff = [], [], [], [], []

    def flaeche(pts, bild, weich_=False, holz_=False):
        i = len(v)
        v.extend(pts)
        f.append(tuple(range(i, i + len(pts))))
        uv.extend(bild if holz_ else [(x / W, 1 - y / H) for x, y in bild])
        stoff.append(int(holz_))
        glatt.append(weich_)
    achse = lambda z: Vector((-math.tan(SCHIEF) * z, DICK / 2 + R - .002, z))        # Pfosten hinter den Brettern
    for i, s in enumerate(SCHILDER):
        dreh = Matrix.Rotation(-math.radians(s["neigung"]), 3, "Y")                   # rechts höher
        mitte = achse(s["mitte"])
        ort = lambda p, y: Vector((mitte.x, 0, s["mitte"])) + dreh @ Vector((p[0] - s["pfosten"], y, p[1] - s["hoch"] / 2))
        u = umriss(s)
        for seite, y, folge in (("vorn", -DICK / 2, u), ("hinten", DICK / 2, u[::-1])):
            x0, y0 = FELD[seite, i]
            flaeche([ort(p, y) for p in folge], [(x0 + p[0] * PX, y0 + (s["hoch"] - p[1]) * PX) for p in folge])
        lauf = 60 + 900 * i
        for a, b in zip(u, u[1:] + u[:1]):
            l = math.dist(a, b) * PX
            flaeche([ort(a, DICK / 2), ort(b, DICK / 2), ort(b, -DICK / 2), ort(a, -DICK / 2)],
                    [(lauf % 1000, KANTE[0] + 6), (lauf % 1000 + l, KANTE[0] + 6), (lauf % 1000 + l, KANTE[0] + 29), (lauf % 1000, KANTE[0] + 29)])
            lauf += l
    # Pfosten: 16-eckig, oben kleine Fase, unten im Sand; Naht hinten
    n, hoch = 16, [UNTEN, 0, .8, OBEN - .006, OBEN]
    radius = [R * 1.05, R * 1.04, R, R * .97, R * .97 - .006]
    ring = [[achse(z) + Vector((math.sin(math.tau * k / n) * r, math.cos(math.tau * k / n) * r, 0)) for k in range(n)] for z, r in zip(hoch, radius)]
    # Faser in echter Größe wie am Shop: halber Umfang hin, halber zurück, damit keine Naht entsteht (gespiegelt an den Seiten)
    zeile = lambda k: 1 - (MAST_MITTE + (abs(2 * ((k / n + .25) % 1) - 1) - .5) * math.pi * R / MAST_M * 1024) / MAST_H
    spalte = lambda z: (z - UNTEN) / MAST_M * .75              # leicht gestreckt: 2,05 m passen einmal ins Bild
    for j in range(len(hoch) - 1):
        for k in range(n):
            m = (k + 1) % n
            flaeche([ring[j][m], ring[j][k], ring[j + 1][k], ring[j + 1][m]],
                    [(spalte(hoch[j]), zeile(k + 1)), (spalte(hoch[j]), zeile(k)), (spalte(hoch[j + 1]), zeile(k)), (spalte(hoch[j + 1]), zeile(k + 1))], j < 3, True)
    deckel = ring[-1][::-1]
    flaeche(deckel, [(.3 + (p.x - achse(OBEN).x) / MAST_M, .035 + (p.y - achse(OBEN).y) / MAST_M * 1024 / MAST_H) for p in deckel], False, True)
    return fertig(NAME, v, f, uv, (ma, mast), stoff, glatt)


def fertig(name, v, f, uv, stoffe, stoff, glatt):
    me = bpy.data.meshes.new(name)
    me.from_pydata(v, [], f)
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", [c for e in uv for c in e])
    for m in stoffe:
        me.materials.append(m)
    me.polygons.foreach_set("material_index", stoff)
    me.polygons.foreach_set("use_smooth", glatt)
    # nur der Pfosten teilt sich Punkte (runde Normalen); die Bretter behalten scharfe Kanten
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=[p for p in bm.verts if all(q.smooth for q in p.link_faces)], dist=1e-5)
    bm.to_mesh(me)
    bm.free()
    me.update()
    return me


def in_master(farbbild, relief, ort=None, blick=None):
    """ort = (x, y) in Blender, blick = Richtung, in die die Schrift zeigt; beides nur beim ersten Mal"""
    assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
    assert not any(len(w.modal_operators) for w in bpy.context.window_manager.windows)
    me = netz(material(farbbild, relief), mastholz(os.path.join(relief, "..", "..", "..")))
    return aufstellen(NAME, me, "Neu_schild", ort, math.atan2(blick[0], -blick[1]) if blick else 0)


def aufstellen(name, me, sammlung, ort, dreh):
    """Neues Objekt auf den Boden stellen; gibt es das Objekt schon, nur das Netz tauschen"""
    ob = bpy.data.objects.get(name)
    if ob:
        alt, ob.data = ob.data, me
        bpy.data.meshes.remove(alt)
        me.name = name
        return ob
    ob = bpy.data.objects.new(name, me)
    bpy.data.collections[sammlung].objects.link(ob)
    ob["boden"] = True
    z = -99
    for g in bpy.data.collections["Gelaende"].objects:
        if g.type == "MESH":
            inv = g.matrix_world.inverted()
            ok, loc, _n, _i = g.ray_cast(inv @ Vector((*ort, 60)), (inv.to_3x3() @ Vector((0, 0, -1))).normalized())
            if ok:
                z = max(z, (g.matrix_world @ loc).z)
    ob.location = (*ort, z)
    ob.rotation_euler.z = dreh
    return ob


def buehne(netze, kameras, form=(1500, 1200)):
    """Vorschau im Hintergrund: netze = [(Netz, x, y, Drehung)], kameras = [(Datei, Ort, Blickpunkt, Brennweite)]"""
    sc = bpy.context.scene
    for o in list(sc.objects):
        bpy.data.objects.remove(o)
    for me, x, y, dreh in netze:
        o = bpy.data.objects.new("w", me)
        o.location, o.rotation_euler.z = (x, y, 0), dreh
        sc.collection.objects.link(o)
    bpy.ops.mesh.primitive_plane_add(size=30)
    sand = bpy.data.materials.new("sand")
    sand.use_nodes = True
    next(n for n in sand.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (.55, .45, .33, 1)
    bpy.context.object.data.materials.append(sand)
    sonne = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN"))
    sonne.data.energy, sonne.rotation_euler = 3.5, (math.radians(48), 0, math.radians(-35))
    sc.collection.objects.link(sonne)
    sc.world = sc.world or bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    next(n for n in sc.world.node_tree.nodes if n.type == "BACKGROUND").inputs[0].default_value = (.35, .5, .75, 1)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    sc.render.engine, sc.cycles.samples, sc.cycles.use_denoising = "CYCLES", 24, True
    sc.render.resolution_x, sc.render.resolution_y = form
    sc.view_settings.view_transform = "Standard"
    for datei, ort, ziel, linse in kameras:
        cam.location, cam.data.lens = ort, linse
        cam.rotation_euler = (Vector(ziel) - Vector(ort)).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = datei
        bpy.ops.render.render(write_still=True)


def vorschau(farbbild, relief, ziel):
    """Vorne wie auf dem Foto, daneben die Rückseite"""
    me = netz(material(farbbild, relief), mastholz(os.path.join(relief, "..", "..", "..")))
    buehne([(me, 0, 0, 0), (me, 1.05, 0, math.pi)], [(ziel, (.45, -2.3, 1.5), (.45, 0, 1.22), 38)])


if __name__ == "__main__" and "--" in sys.argv:
    a = [os.path.abspath(p) for p in sys.argv[sys.argv.index("--") + 1:]]
    bilder(a[0], a[1])
    if len(a) > 2:
        vorschau(*a)
