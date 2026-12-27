# Erzeugt den Zugang zum Gelände nach Fotos des Nutzers (Straße -> blaues Tor -> Wegweiser -> WAKE | PORT -> T1) und die Duschen am Shop.
#
# 1. Bild mit allen Schildern:  blender -b --factory-startup --python tools/strand/build_zugang.py -- atlas BILD.jpg
# 2. Vorschau der Modelle:      blender -b --factory-startup --python tools/strand/build_zugang.py -- vorschau BILD.jpg PRÄFIX
# 3. Im offenen Master: Text mit exec laden (__name__ nicht "__main__", __file__ gesetzt, WAKEPORT_ATLAS = BILD.jpg), in_master() aufrufen.
#    Was schon steht, behält seine Lage, nur das Netz wird ersetzt.
#
# Alle Schilder sind gezeichnet. Ausnahme nach Entscheidung des Nutzers: das Banner vor dem Tor (Feld "foto") zeigt das echte Bild,
# entzerrt aus seinem Foto (BANNER, liegt nur lokal, nicht im Repo; fehlt es, bleibt die gezeichnete Fassung). Modelle: x = nach rechts, y = nach hinten, Front = -y, Ursprung am
# Boden. Maße aus den Fotos zurückgerechnet, Lage aus dem Luftbild und dem Weg, den der Nutzer im Master gemalt hat.
# Material "Halme_Zugang" (Planen, Pflanzen) bewegt der Wind (BeachProps._build_bar), UV-Ebene "Wind" = (0, Biegsamkeit).
import importlib.util
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

_s = importlib.util.spec_from_file_location("aussenbar_helfer", os.path.join(os.path.dirname(os.path.abspath(__file__)), "build_aussenbar.py"))
H = importlib.util.module_from_spec(_s)
_s.loader.exec_module(H)

UP, VORN = Vector((0, 0, 1)), Vector((0, -1, 0))
TW = TH = 2048
TIEF = -.6
# Felder im Bild: x, y, Breite, Höhe von links oben
FELD = {"b_musik": (0, 0, 540, 108), "b_boomerang": (0, 112, 800, 124), "b_wake": (0, 240, 540, 108), "b_sunshine": (0, 352, 800, 124),
        "b_bar": (0, 480, 560, 108), "b_byron": (0, 592, 720, 124),
        "r_baden": (820, 0, 600, 80), "r_hunde": (820, 84, 600, 80), "r_drinks": (820, 168, 600, 80),
        "kreide": (1440, 0, 440, 480), "zeiten": (820, 500, 640, 862), "tuch": (1480, 500, 500, 464),
        "sandbox": (0, 760, 768, 284), "liquid": (0, 1060, 480, 268), "foto": (0, 1340, 800, 464),
        "blech": (500, 1060, 160, 200), "laub": (680, 1060, 128, 128)}
REIHEN, _y = {}, 1812
for _n, _h in (("weiss", 36), ("grau", 36), ("borke", 36), ("honig", 40), ("rahmen", 32), ("bambus", 32)):
    REIHEN[_n] = (_y, _y + _h)
    _y += _h
FARBEN = {"schwarz": (.035, .035, .04), "blau": (.03, .17, .47), "blau_h": (.05, .24, .60), "zink": (.55, .58, .60), "putz": (.74, .74, .70), "sockel": (.27, .23, .20),
          "beton": (.55, .54, .51), "gruen": (.13, .42, .14), "gruen_d": (.07, .27, .09), "reifen": (.05, .05, .05), "stein": (.40, .38, .34), "gelb": (.86, .70, .10),
          "rad_rot": (.62, .10, .08), "rad_blau": (.10, .28, .52), "rad_weiss": (.80, .80, .77), "draht": (.46, .47, .46), "licht": (.75, .78, .80),
          "schilf": (.52, .45, .34), "schilf_d": (.36, .30, .22), "blatt": (.36, .50, .15), "blatt_h": (.52, .63, .24), "erde": (.17, .12, .09), "ziegel": (.80, .80, .78)}
H.TW, H.TH, H.FAKTOR, H.REIHEN, H.FARBEN, H.PAL = TW, TH, 3.2, REIHEN, FARBEN, list(FARBEN)
H.BILDER = {k: (x, y, x + w, y + h) for k, (x, y, w, h) in FELD.items()}


# Foto des Banners und die Ecken der Plane darin (Pixel von links oben: oben links, oben rechts, unten rechts, unten links)
BANNER = os.environ.get("WAKEPORT_BANNER", "C:/projecte/wakeportGame/fotos/wakeport/beach/zugang/Screenshot 2026-12-27 200920.png")
BANNER_ECKEN = ((1257, 344.5), (1657.5, 310), (1681, 667), (1263, 599))


# ---------------------------------------------------------------- Bild

def schrift(pfad):
    """Aufdrucke ohne Untergrund: rendert Schriften und Formen flach von oben (durchsichtig, wo nichts ist)"""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    f = lambda d: bpy.data.fonts.load("C:/Windows/Fonts/" + d)
    fett, halb, hand, duenn, kreide = f("ariblk.ttf"), f("arialbd.ttf"), f("segoeprb.ttf"), f("Inkfree.ttf"), f("segoesc.ttf")
    mats, tiefe, feld = {}, [0.0], [None]

    def mat(c):
        if c not in mats:
            m = mats[c] = bpy.data.materials.new("m")
            m.use_nodes = True
            t = m.node_tree
            t.nodes.clear()
            e, o = t.nodes.new("ShaderNodeEmission"), t.nodes.new("ShaderNodeOutputMaterial")
            e.inputs[0].default_value = (*[((v / 255 + .055) / 1.055) ** 2.4 if v > 10 else v / 255 / 12.92 for v in c], 1)
            t.links.new(e.outputs[0], o.inputs[0])
        return mats[c]

    def ort(x, y):
        """Pixel im Feld, von links oben -> Welt (y nach oben)"""
        return feld[0][0] + x, TH - feld[0][1] - y

    def poly(pts, c):
        tiefe[0] += .002
        me = bpy.data.meshes.new("p")
        me.from_pydata([(*ort(x, y), tiefe[0]) for x, y in pts], [], [range(len(pts))])
        me.materials.append(mat(c))
        sc.collection.objects.link(bpy.data.objects.new("p", me))

    def rect(x, y, w, h, c):
        poly([(x, y), (x + w, y), (x + w, y + h), (x, y + h)], c)

    def kreis(x, y, r, c, ry=None, n=28):
        poly([(x + r * math.cos(math.tau * i / n), y + (ry or r) * math.sin(math.tau * i / n)) for i in range(n)], c)

    def strich(pts, d, c):
        for (ax, ay), (bx, by) in zip(pts, pts[1:]):
            l = math.hypot(bx - ax, by - ay) or 1
            nx, ny = (ay - by) / l * d / 2, (bx - ax) / l * d / 2
            poly([(ax + nx, ay + ny), (bx + nx, by + ny), (bx - nx, by - ny), (ax - nx, ay - ny)], c)
        for x, y in pts:
            kreis(x, y, d / 2, c, n=10)

    def text(s, x, y, w, h, c, font, links=False, dreh=0.0):
        """mittig bei x, y (links: ab x), genau h hoch; w = Breite, None = wie die Schrift läuft"""
        tiefe[0] += .002
        cu = bpy.data.curves.new("t", "FONT")
        cu.body, cu.font = s, font
        o = bpy.data.objects.new("t", cu)
        sc.collection.objects.link(o)
        bpy.context.view_layer.update()
        me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        bpy.data.objects.remove(o)
        co = np.empty(len(me.vertices) * 3, np.float32)
        me.vertices.foreach_get("co", co)
        co = co.reshape(-1, 3)
        x0, y0 = co[:, 0].min(), co[:, 1].min()
        b, hh = co[:, 0].max() - x0, co[:, 1].max() - y0
        sy = h / hh
        sx = w / b if w else sy
        px, py = ort(x + (b * sx / 2 if links else 0), y)
        me.transform(Matrix.Translation((px, py, tiefe[0])) @ Matrix.Rotation(math.radians(dreh), 4, "Z") @ Matrix.Diagonal((sx, sy, 1, 1))
                     @ Matrix.Translation((-x0 - b / 2, -y0 - hh / 2, 0)))
        me.materials.clear()
        me.materials.append(mat(c))
        sc.collection.objects.link(bpy.data.objects.new("t", me))

    weiss, schwarz, gruen = (236, 235, 230), (30, 30, 33), (112, 196, 72)

    def fluegel(x, y, b, hell=weiss, stadt=True):
        """Logo: Flügel aus je vier Balken, WAKE / PORT mit grünem O"""
        e = b / 400
        for s in (-1, 1):
            for i in range(4):
                a0, a1 = 66 * e, (200 - i * 24) * e
                strich([(x + s * a0, y + (i * 20 - 40) * e), (x + s * a1, y + (i * 20 - 40) * e)], 13 * e, gruen if i == 0 else hell)
        text("WAKE", x, y - 32 * e, 108 * e, 34 * e, hell, fett)
        text("P", x - 42 * e, y + 8 * e, 24 * e, 34 * e, hell, fett)
        kreis(x - 13 * e, y + 8 * e, 16 * e, gruen, 18 * e)
        text("RT", x + 30 * e, y + 8 * e, 50 * e, 34 * e, hell, fett)
        if stadt:
            text("RHEIN-MAIN", x, y + 42 * e, 104 * e, 13 * e, hell, halb)

    # Wegweiser: vier alte Bretter in Großbuchstaben, zwei neue in Schreibschrift
    kreidig = (232, 230, 222)

    def rand(b, h, d):
        s = d / 2
        strich([(h * .42, s), (b - s, s), (b - s, h - s), (h * .42, h - s), (s, h / 2), (h * .42, s)], d, kreidig)

    for name, wort, km, neu in (("b_musik", "MUSIK", "", 0), ("b_boomerang", "Boomerang Beach", "16.464 km", 1), ("b_wake", "WAKEBOARDEN", "", 0),
                                ("b_sunshine", "Sunshine Coast", "16.036 km", 1), ("b_bar", "BEACHBAR", "", 0), ("b_byron", "BYRON BAY", "16.236 km", 0)):
        feld[0] = x0, y0, b, h = FELD[name]
        rand(b, h, 11 if neu else 6)
        if km:
            text(km, 62, h * .68, 165, h * .27, kreidig, duenn if neu else hand, True)
        if neu:
            text(wort, b * .30 + 40, h * .47, b * .60, h * .66, kreidig, duenn, True)
        else:
            a, e = {"b_musik": (.46, .86), "b_wake": (.36, .93), "b_bar": (.40, .93), "b_byron": (.36, .88)}[name]
            text(wort, b * (a + e) / 2, h * .5, b * (e - a), h * (.42 if name == "b_wake" else .58), kreidig, hand)
    feld[0] = FELD["b_musik"]
    for x in (120, 172):
        kreis(x, 74 - (x - 120) * .2, 12, kreidig, 9)
        strich([(x + 9, 72 - (x - 120) * .2), (x + 9, 32 - (x - 120) * .2)], 5, kreidig)
    strich([(129, 32), (181, 22)], 8, kreidig)
    feld[0] = FELD["b_wake"]
    strich([(80, 82), (165, 46)], 26, kreidig)
    strich([(84, 80), (161, 48)], 16, (118, 108, 97))
    strich([(112, 62), (108, 42), (98, 34)], 4, kreidig)
    strich([(108, 42), (122, 36)], 4, kreidig)
    kreis(104, 24, 8, kreidig)
    feld[0] = FELD["b_bar"]
    strich([(74, 28), (116, 28), (95, 54), (74, 28)], 5, kreidig)
    strich([(95, 54), (95, 84)], 5, kreidig)
    strich([(80, 85), (110, 85)], 5, kreidig)
    strich([(148, 20), (148, 38), (138, 54), (138, 86), (172, 86), (172, 54), (162, 38), (162, 20), (148, 20)], 5, kreidig)

    # Regeln unter der Kreidetafel
    for name, wort, a, e in (("r_baden", "DAS BADEN IST NICHT GESTATTET", .03, .93), ("r_hunde", "· KEINE HUNDE", .16, .76), ("r_drinks", "· KEINE EIGENEN GETRÄNKE", .03, .97)):
        feld[0] = _, _, b, h = FELD[name]
        strich([(3, 3), (b - 3, 3), (b - 3, h - 3), (3, h - 3), (3, 3)], 5, kreidig)
        text(wort, b * (a + e) / 2, h / 2, b * (e - a), h * .56, kreidig, hand)
    feld[0] = FELD["r_hunde"]
    strich([(482, 38), (520, 38)], 12, kreidig)
    for x in (480, 490, 512, 521):
        strich([(x, 40), (x, 60)], 5, kreidig)
    strich([(520, 36), (530, 22), (544, 25)], 9, kreidig)
    strich([(480, 36), (470, 25)], 4, kreidig)

    # Kreidetafel mit gemaltem Gruß und Palme
    feld[0] = FELD["kreide"]
    rect(0, 0, 440, 480, (24, 24, 25))
    k = (196, 197, 194)
    for s, x, y, w, h in (("Have a", 170, 84, 230, 84), ("nice Day", 230, 190, 300, 88), ("at the", 130, 290, 170, 66), ("Beach", 180, 394, 250, 88)):
        text(s, x, y, w, h, k, kreide, dreh=2)
    strich([(368, 420), (362, 370), (372, 325), (366, 290)], 4, k)
    for a in (-2.9, -2.3, -1.4, -.7, -.1, .5, 2.8):
        strich([(366, 290), (366 + 30 * math.cos(a), 290 + 24 * math.sin(a) - 6), (366 + 52 * math.cos(a), 290 + 30 * math.sin(a) + 12)], 4, k)
    strich([(330, 428), (404, 428)], 4, k)

    # Öffnungszeiten
    feld[0] = _, _, b, h = FELD["zeiten"]
    rect(0, 0, b, h, (38, 37, 40))
    poly([(150, 480), (330, 230), (520, 330), (600, 480)], (46, 45, 48))
    for x in (250, 400):
        strich([(x, 860), (x + 90, 300)], 16, (47, 46, 49))
    text("WAKEPORT", b / 2, 74, 568, 78, weiss, halb)
    rect(0, 136, b, 72, weiss)
    text("ASCHAFFENBURGER STR. 1", b / 2, 172, 530, 34, schwarz, halb)
    fluegel(b / 2, 292, 440)
    text("WAKEBOARD · BEACHBAR · EVENTS", b / 2, 420, 450, 20, weiss, halb)
    rect(10, 456, b - 20, 3, weiss)
    rect(28, 498, 232, 32, weiss)
    text("ÖFFNUNGSZEITEN", 144, 513, 214, 22, schwarz, halb)
    for s, y, hh in (("MÄRZ", 560, 18), ("WITTERUNGSBEDINGT", 583, 13), ("APRIL", 622, 16), ("DO & FR AB 13.00 UHR", 645, 13), ("WOCHENENDE AB 10.00 UHR", 665, 13),
                     ("MAI bis OKTOBER", 696, 16), ("TÄGLICH AB 10.00 UHR", 718, 13), ("BEACH:", 752, 11), ("DER STRAND ÖFFNET 30 MINUTEN FRÜHER.", 772, 9)):
        text(s, 32, y, None, hh, weiss, halb, True)
    for s, y in (("#MORE", 528), ("THANA", 570), ("CABLE", 612)):
        text(s, 366, y, 188, 34, weiss, halb, True)
    strich([(384, 666), (402, 666)], 34, weiss)
    text("f", 394, 667, 14, 30, (38, 37, 40), halb)
    text("/WAKEPORT", 424, 666, 136, 18, weiss, halb, True)
    strich([(384, 728), (402, 728)], 36, weiss)
    kreis(393, 728, 13, (38, 37, 40))
    kreis(393, 728, 8, weiss)
    text("@WAKEPORT", 424, 718, 136, 16, weiss, halb, True)
    text("_RHEINMAIN", 424, 740, 136, 18, weiss, halb, True)
    text("WAKEPORT.DE", 366, 784, 188, 22, weiss, halb, True)
    for s, x, w, c in (("NISSAN", 56, 64, (205, 50, 50)), ("ROCKSTAR", 140, 70, (222, 190, 60)), ("LIQUIDFORCE", 238, 96, weiss), ("SLINGSHOT", 346, 84, weiss), ("UNIT", 420, 40, weiss),
                       ("CEE | COACH", 550, 110, (214, 200, 130))):
        text(s, x, 832, w, 13, c, halb)
    rect(0, 850, b, 12, (150, 208, 120))

    # Plane am Tor
    feld[0] = _, _, b, h = FELD["tuch"]
    rect(0, 0, b, h, (33, 33, 36))
    text("WAKE", b / 2, 150, 340, 96, weiss, fett)
    text("P", 120, 262, 76, 96, weiss, fett)
    kreis(212, 262, 48, gruen, 54)
    text("RT", 346, 262, 156, 96, weiss, fett)
    text("#MORETHANACABLE", b / 2, 348, 350, 24, weiss, halb)
    for x in (10, b / 2, b - 10):
        for y in ((10, h - 10) if x == b / 2 else (10, h / 2, h - 10)):
            kreis(x, y, 6, (150, 152, 152))

    # Werbetafeln
    feld[0] = _, _, b, h = FELD["sandbox"]
    rect(0, 0, b, h, (30, 140, 190))
    text("sandbox", 236, 146, 396, 104, weiss, halb)
    poly([(452, 116), (486, 108), (486, 186), (460, 188)], weiss)
    poly([(496, 106), (508, 104), (508, 186), (496, 186)], weiss)
    poly([(518, 102), (572, 116), (560, 176), (690, 184), (518, 187)], weiss)
    strich([(520, 100), (560, 88), (592, 112), (604, 160)], 7, weiss)
    strich([(604, 162), (652, 92)], 9, weiss)
    poly([(590, 140), (622, 160), (604, 184), (582, 178)], weiss)
    strich([(642, 76), (672, 94), (656, 96)], 8, weiss)
    feld[0] = _, _, b, h = FELD["liquid"]
    rect(0, 0, b, h, (226, 224, 216))
    text("LIQUIDFORCE", b / 2, 122, 440, 76, (28, 28, 30), halb)
    text("W A K E B O A R D S", b / 2, 188, 340, 19, (28, 28, 30), halb)

    # Tafel vor dem Tor: Fahrer über einem Kicker (gezeichnet)
    feld[0] = _, _, b, h = FELD["foto"]
    rng = np.random.default_rng(8)
    for i in range(29):
        t = i / 28
        rect(0, i * 16, b, 17, tuple(int(p + (q - p) * t) for p, q in zip((122, 146, 158), (74, 112, 134))))
    for _ in range(170):
        x, y = rng.uniform(0, b - 90), rng.uniform(60, h - 8)
        t = y / h
        rect(x, y, rng.uniform(20, 40 + 50 * t), 1.5 + 2 * t, tuple(int(v) for v in np.array((104, 138, 154)) + rng.uniform(-16, 26)))
    poly([(300, 408), (560, 196), (584, 206), (600, 400)], (96, 122, 138))
    poly([(300, 408), (556, 198), (572, 204), (330, 414)], (168, 186, 194))
    for _ in range(420):
        m = rng.integers(0, 3)
        cx, cy = ((210, 330), (330, 400), (470, 408))[m]
        r = abs(rng.normal(0, 46))
        a = rng.uniform(math.pi, math.tau)
        kreis(cx + r * math.cos(a) * 1.3, cy + r * math.sin(a), rng.uniform(1, 5), (226, 234, 238), n=7)
    strich([(178, 268), (240, 292), (318, 326)], 13, (34, 40, 44))
    strich([(182, 262), (242, 286), (316, 320)], 4, (90, 170, 160))
    haut = (196, 140, 106)
    strich([(222, 276), (262, 236), (306, 208)], 22, haut)
    strich([(290, 308), (322, 262), (330, 212)], 22, haut)
    strich([(302, 204), (334, 212)], 46, (222, 218, 212))
    strich([(322, 196), (300, 128)], 56, (30, 30, 33))
    strich([(292, 118), (240, 126), (186, 132)], 15, haut)
    strich([(306, 122), (262, 112), (232, 104)], 14, haut)
    strich([(186, 132), (262, 0)], 2, (60, 70, 74))
    kreis(286, 80, 25, (28, 28, 31))
    for x, y in ((222, 276), (290, 306)):
        strich([(x - 8, y - 14), (x + 8, y + 6)], 28, (34, 34, 37))
    text("#MORETHANACABLE", 20, 32, 190, 20, (40, 44, 48), halb, True)
    rect(20, 52, 86, 56, (240, 240, 238))
    text("WAKE", 63, 67, 74, 21, (30, 60, 50), fett)
    text("P", 34, 93, 14, 21, (30, 60, 50), fett)
    kreis(52, 93, 9, gruen, 11)
    text("RT", 80, 93, 34, 21, (30, 60, 50), fett)

    cam = bpy.data.cameras.new("c")
    cam.type, cam.ortho_scale, cam.clip_end = "ORTHO", TW, 100
    co = bpy.data.objects.new("c", cam)
    co.location = (TW / 2, TH / 2, 50)
    sc.collection.objects.link(co)
    sc.camera = co
    r = sc.render
    r.resolution_x, r.resolution_y, r.resolution_percentage, r.film_transparent = TW, TH, 100, True
    sc.view_settings.view_transform = "Standard"
    r.image_settings.file_format, r.image_settings.color_mode, r.dither_intensity, r.filepath = "PNG", "RGBA", 0, pfad
    bpy.ops.render.render(write_still=True)


def banner_bild(b, h):
    """Plane des Banners aus dem Foto entzerrt, b x h x 3; der helle Fleck rechts oben (verpixelte Stelle) wird mit Wasser gefüllt"""
    im = bpy.data.images.load(BANNER)
    w, k = im.size
    a = np.empty(w * k * 4, np.float32)
    im.pixels.foreach_get(a)
    a = a.reshape(k, w, 4)[::-1, :, :3].astype(float)
    M, z = [], []
    for (u, v), (x, y) in zip(((0, 0), (1, 0), (1, 1), (0, 1)), BANNER_ECKEN):
        M += [[u, v, 1, 0, 0, 0, -x * u, -x * v], [0, 0, 0, u, v, 1, -y * u, -y * v]]
        z += [x, y]
    P = np.append(np.linalg.solve(np.array(M, float), z), 1).reshape(3, 3)
    v, u = np.mgrid[0:h, 0:b]
    q = np.stack([(u + .5) / b, (v + .5) / h, np.ones((h, b))], -1) @ P.T
    x, y = q[..., 0] / q[..., 2] - .5, q[..., 1] / q[..., 2] - .5
    i, j = np.clip(x.astype(int), 0, w - 2), np.clip(y.astype(int), 0, k - 2)
    s, t = (x - i)[..., None], (y - j)[..., None]
    c = (a[j, i] * (1 - s) + a[j, i + 1] * s) * (1 - t) + (a[j + 1, i] * (1 - s) + a[j + 1, i + 1] * s) * t
    x0, x1, y0, y1 = (int(e) for e in (.765 * b, b, .055 * h, .385 * h))
    n = y1 - y0
    wasser = c[y1 + 4:y1 + 4 + n, x0:x1][::-1]
    oben = c[y0 - 8:y0, x0:x1].mean((0, 1)) - wasser[:8].mean((0, 1))
    wasser = wasser + oben * np.linspace(1, 0, n)[:, None, None]
    yy, xx = np.mgrid[0:n, 0:x1 - x0]
    rand = np.clip(np.minimum(xx, np.minimum(yy, n - 1 - yy)) / 9, 0, 1)[..., None]
    c[y0:y1, x0:x1] = c[y0:y1, x0:x1] * (1 - rand) + wasser * rand
    return np.clip(c, 0, 1) ** .88


def atlas(pfad):
    tmp = os.path.splitext(pfad)[0] + "_schrift.png"
    schrift(tmp)
    im = bpy.data.images.load(tmp)
    a = np.empty(TW * TH * 4, np.float32)
    im.pixels.foreach_get(a)
    a = a.reshape(TH, TW, 4)[::-1]
    rng = np.random.default_rng(11)

    def rauschen(b, h, cx, cy):
        g = rng.random((cy + 1, cx + 1))
        x, y = np.linspace(0, cx - 1e-3, b), np.linspace(0, cy - 1e-3, h)
        i, j = x.astype(int), y.astype(int)
        u, v = x - i, (y - j)[:, None]
        return (g[j][:, i] * (1 - u) + g[j][:, i + 1] * u) * (1 - v) + (g[j + 1][:, i] * (1 - u) + g[j + 1][:, i + 1] * u) * v - .5

    def holz(b, h, farbe, stark, aeste=2):
        m = rauschen(b, h, b // 60 + 2, h // 3) * .55 + rauschen(b, h, b // 18 + 2, h // 2) * .3 + rauschen(b, h, b // 200 + 2, 3) * .35
        y, x = np.mgrid[0:h, 0:b]
        for _ in range(aeste):
            cx, cy = rng.uniform(.1, .9) * b, rng.uniform(.25, .75) * h
            r = np.sqrt(((x - cx) / 15) ** 2 + ((y - cy) / 6) ** 2)
            m -= .5 * np.exp(-r ** 2) + .10 * np.cos(r * 5) * np.exp(-r * .7)
        risse = np.clip((rauschen(b, h, b // 120 + 2, h - 1) - .38) * 8, 0, 1)
        return np.clip(np.array(farbe) * (1 + m[..., None] * stark) * (1 - .55 * risse[..., None]), 0, 1)

    bild = np.full((TH, TW, 3), .5)
    for name, farbe in (("b_musik", (.50, .47, .43)), ("b_boomerang", (.72, .49, .31)), ("b_wake", (.46, .43, .40)), ("b_sunshine", (.70, .47, .30)), ("b_bar", (.47, .43, .40)),
                        ("b_byron", (.48, .43, .35)), ("r_baden", (.49, .42, .29)), ("r_hunde", (.38, .34, .33)), ("r_drinks", (.38, .36, .36))):
        x, y, b, h = FELD[name]
        bild[y:y + h, x:x + b] = holz(b, h, farbe, .42)
        if name not in ("b_boomerang", "b_sunshine"):         # Farbe blättert ab
            w = rauschen(b, h, b // 9, h // 5) + rauschen(b, h, b // 40, h // 2) * .7
            a[y:y + h, x:x + b, 3] *= np.clip(1.12 - np.clip((w - (.36 if name != "b_wake" else .26)) * 7, 0, 1), 0, 1)
    for name, farbe, stark in (("weiss", (.74, .73, .69), .36), ("grau", (.47, .42, .36), .45), ("borke", (.33, .26, .19), .85), ("honig", (.68, .49, .26), .34), ("rahmen", (.45, .37, .30), .42)):
        y0, y1 = REIHEN[name]
        r = holz(TW, y1 - y0, farbe, stark, 9)
        n = TW // 8                                           # ohne Naht wiederholbar
        t = np.linspace(0, 1, n)[None, :, None]
        r[:, -n:] = r[:, -n:] * (1 - t) + r[:, :n][:, ::-1] * t
        r[[0, -1]] *= .72
        bild[y0:y1] = r
    # Bambus: Rohre längs, Knoten alle ca. 30 cm
    y0, y1 = REIHEN["bambus"]
    b = np.repeat((np.array((.66, .47, .22)) * (1 + rauschen(TW, y1 - y0, 40, 3)[..., None] * .5)), 1, 0)
    for k in range(11):
        x = int((k + rng.uniform(.3, .7)) * TW / 11)
        b[:, x:x + 4] *= .58
        b[:, x + 4:x + 8] *= 1.15
    b *= (.62 + .38 * np.sin(np.linspace(.12, math.pi - .12, y1 - y0)))[:, None, None]
    bild[y0:y1] = b
    # Edelstahl des Briefkastens
    x, y, b, h = FELD["blech"]
    m = (.62 + rauschen(b, h, 60, 2) * .10)[..., None] * np.array((.97, 1, 1.02))
    m[30:42, 18:-18] *= .45
    m[64:72] *= .72
    for q in (0, 1, 2):
        m[100:107, 62 + q * 14:69 + q * 14] = .12
    bild[y:y + h, x:x + b] = m
    al = a[..., 3:]
    bild = bild * (1 - al) + a[..., :3] / np.maximum(al, 1e-4) * np.minimum(al, 1) * (al > 1e-4)
    if os.path.exists(BANNER):
        x, y, b, h = FELD["foto"]
        bild[y:y + h, x:x + b] = banner_bild(b, h)
    else:
        print("ZUGANG WARNUNG Foto des Banners fehlt, gezeichnete Fassung")
    # Falten auf den Planen
    for name, s in (("tuch", .30), ("sandbox", .10), ("liquid", .08)):
        x, y, b, h = FELD[name]
        yy, xx = np.mgrid[0:h, 0:b]
        f = np.sin(xx * .035 + yy * .012 + 1.6 * np.sin(yy * .017)) * .5 + np.sin(xx * .013 - yy * .028) * .5
        bild[y:y + h, x:x + b] = bild[y:y + h, x:x + b] * (1 + s * .5 * f[..., None]) + max(s - .15, 0) * .16 * np.clip(f, 0, 1)[..., None]
    for i, k in enumerate(H.PAL):
        bild[TH - 16:, i * H.PX:(i + 1) * H.PX] = FARBEN[k]
    # Palette in FARBEN ist wie gesehen (sRGB) angegeben, wie im Rest des Bilds
    aus = bpy.data.images.new("aus", TW, TH)
    voll = np.ones((TH, TW, 4), np.float32)
    voll[..., :3] = np.clip(bild, 0, 1)
    aus.pixels.foreach_set(voll[::-1].ravel())
    aus.filepath_raw, aus.file_format = pfad, "JPEG"
    aus.save(quality=88)
    os.remove(tmp)


# ---------------------------------------------------------------- Bauteile

def q(n, x0, x1, y0, y1, z0, z1, tex, ohne=""):
    n.balken((x0, (y0 + y1) / 2, (z0 + z1) / 2), (x1, (y0 + y1) / 2, (z0 + z1) / 2), y1 - y0, z1 - z0, tex, UP, ohne)


def pfosten(n, x, y, z1, tex="grau", b=.09, unten=TIEF, kipp=(0, 0)):
    n.balken((x, y, unten), (x + kipp[0], y + kipp[1], z1), b, b, tex, VORN)


def rund(n, x, y, r, z1, tex, unten=TIEF, kipp=(0, 0), ecken=8):
    c = [(math.cos(math.tau * i / ecken), math.sin(math.tau * i / ecken)) for i in range(ecken)]
    o = Vector((x + kipp[0], y + kipp[1], z1))
    u = Vector((x, y, unten))
    for i in range(ecken):
        a, b = Vector((*c[i], 0)), Vector((*c[(i + 1) % ecken], 0))
        n.flaeche([u + a * r, u + b * r, o + b * r * .92, o + a * r * .92], a + b, tex, UP)
    n.flaeche([o + Vector((*k, 0)) * r * .92 for k in c], UP, tex)


def tafel(n, feld, x0, x1, z0, z1, y, mat=0, bauch=0.0):
    """Bild auf der Vorderseite; mit mat 1 lose Plane (Mitte biegt sich)"""
    if not mat:
        n.flaeche([(x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1)], VORN, feld, (1, 0, 0))
        return
    nx, nz = 6, 5
    a0, b0, a1, b1 = H.BILDER[feld]
    f = lambda i, j: math.sin(math.pi * i / nx) * math.sin(math.pi * j / nz)
    for i in range(nx):
        for j in range(nz):
            H.BILDER["stueck"] = (a0 + (a1 - a0) * i / nx - 1, b0 + (b1 - b0) * (nz - 1 - j) / nz - 1, a0 + (a1 - a0) * (i + 1) / nx + 1, b0 + (b1 - b0) * (nz - j) / nz + 1)
            e = ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))
            n.flaeche([(x0 + (x1 - x0) * a / nx, y - .02 * f(a, c), z0 + (z1 - z0) * c / nz) for a, c in e], VORN, "stueck", (1, 0, 0), 1, [(0, bauch * f(a, c)) for a, c in e])


def rahmen(n, b, z0, z1, br, tex, y0=-.05, y1=.03):
    q(n, -b, b, y0, y1, z1 - br, z1, tex)
    q(n, -b, b, y0, y1, z0, z0 + br, tex)
    for s in (-1, 1):
        x = s * (b - br / 2)
        n.balken((x, (y0 + y1) / 2, z0 + br), (x, (y0 + y1) / 2, z1 - br), br, y1 - y0, tex, VORN, "e")


def dreieck_stab(n, x, y, z0, z1, r, tex):
    e = [Vector((math.cos(a), math.sin(a), 0)) * r for a in (math.pi / 6, math.pi * 5 / 6, math.pi * 1.5)]
    m = Vector((x, y, 0))
    for a, b in ((0, 1), (1, 2), (2, 0)):
        n.flaeche([m + e[a] + UP * z0, m + e[b] + UP * z0, m + e[b] + UP * z1, m + e[a] + UP * z1], e[a] + e[b], tex)


def gedreht(n, teil, x, y, grad):
    """Bauteil an einem Scharnier: baut es im eigenen Raum und dreht es um die Senkrechte bei x, y"""
    i = len(n.v)
    teil()
    m = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(math.radians(grad), 4, "Z")
    n.v[i:] = [tuple(m @ Vector(p)) for p in n.v[i:]]


# ---------------------------------------------------------------- Modelle

def tor_blau(n):
    """Offenes Stahltor, 4,8 m Durchfahrt; Flügel nach innen (+y) aufgeschlagen, rechts Fußgängertür, Betonpfeiler und Häuschen"""
    w = 2.4

    def fluegel(lang, tuch, s):
        z0, z1 = .10, 2.02
        for a in (0, lang - .07):
            q(n, a, a + .07, -.03, .03, z0, z1, "blau")
        for z in (z0, z1 - .08):
            q(n, .07, lang - .07, -.028, .028, z, z + .08, "blau", "e")
        k = round(lang / .115)
        for i in range(1, k):
            x = .035 + (lang - .07) * i / k
            q(n, x - .009, x + .009, -.018, .018, z0 + .08, z1 - .08, "blau_h", "ou")
        if tuch:                                              # Plane auf der Seite zum Weg, auf der Rückseite schwarz
            i = len(n.v)
            tafel(n, "tuch", .03, lang - .03, .06, z1 - .02, -.045, 1, .09)
            n.flaeche([(.03, -.04, .06), (lang - .03, -.04, .06), (lang - .03, -.04, z1 - .02), (.03, -.04, z1 - .02)], (0, 1, 0), "schwarz")
            for z in (.12, 1.0, 1.9):
                q(n, .0, .06, -.05, -.03, z, z + .01, "zink")

    for x, b in ((-w - .11, .22), (w + .09, .18)):
        q(n, x - b / 2, x + b / 2, -.10, .10, TIEF, 2.12, "blau")
        q(n, x - b / 2 - .01, x + b / 2 + .01, -.11, .11, 2.12, 2.15, "blau_h")
    q(n, -w - .23, -w + .01, -.12, -.10, 1.0, 1.35, "blau_h")
    q(n, -w - .20, -w - .02, -.11, .11, 0, .10, "beton")
    gedreht(n, lambda: fluegel(2.25, False, 1), -w, .02, 74)
    # rechter Flügel: Achse am Pfosten, Plane zeigt zum Weg (Raum gespiegelt: von hinten nach vorn gebaut)
    a = math.radians(106)
    ende = Vector((w + 2.25 * math.cos(a), .02 + 2.25 * math.sin(a), 0))
    gedreht(n, lambda: fluegel(2.25, True, -1), ende.x, ende.y, 106 - 180)
    # Fußgängertür
    x0, x1 = w + .22, w + 1.22
    for x in (x0, x1 - .06):
        q(n, x, x + .06, -.03, .03, .08, 2.0, "blau")
    for z in (.08, 1.92):
        q(n, x0 + .06, x1 - .06, -.028, .028, z, z + .08, "blau", "e")
    for i in range(1, 9):
        x = x0 + .03 + (x1 - x0 - .06) * i / 9
        q(n, x - .012, x + .012, -.018, .018, .16, 1.92, "blau_h", "ou")
    q(n, x0 + .06, x0 + .18, -.045, .045, .95, 1.15, "blau")
    q(n, x0 + .08, x0 + .20, -.085, -.065, 1.04, 1.06, "zink")
    q(n, x1 + .02, x1 + .32, -.13, .13, TIEF, 2.10, "putz")                                       # Pfeiler
    q(n, x1 + .01, x1 + .33, -.14, .14, 0, .55, "sockel", "ou")
    # Häuschen dahinter: weiß, dunkler Sockel, blaue Dachkante
    a0, a1, b0, b1 = x1 + .34, x1 + 3.4, .45, 2.85
    q(n, a0, a1, b0, b1, TIEF, 2.25, "putz", "ou")
    q(n, a0 - .01, a1 + .01, b0 - .01, b1 + .01, TIEF, .45, "sockel", "ou")
    q(n, a0 - .15, a1 + .15, b0 - .18, b1 + .15, 2.25, 2.42, "blau")
    q(n, a0 - .05, a1 + .05, b0 - .08, b1 + .05, 2.42, 2.45, "schwarz")
    q(n, a0 + .9, a0 + 1.75, b0 - .02, b0, .0, 1.98, "blau", "")
    for i in range(6):
        z = 1.35 + i * .08
        q(n, a0 + 2.05, a0 + 2.75, b0 - .025, b0, z, z + .05, "zink")


def gitterfeld(n):
    """Doppelstabmatte 2,5 m, 2 m hoch, verzinkt, mit einem Pfosten links"""
    q(n, -.03, .03, -.02, .04, TIEF, 2.06, "zink")
    for i in range(1, 42):
        dreieck_stab(n, 2.5 * i / 42, -.03, .04, 2.0, .0042, "zink")
    for i in range(11):
        z = .06 + 1.9 * i / 10
        q(n, .0, 2.5, -.042, -.026, z - .004, z + .004, "zink", "e")


def gitterpfosten(n):
    q(n, -.03, .03, -.02, .04, TIEF, 2.06, "zink")


def holzzaun_feld(n):
    """Lamellenzaun 1,8 m, gewölbte Bretter, Pfosten links"""
    q(n, -.045, .045, -.045, .045, TIEF, 1.98, "honig")
    for x in (.06, 1.74 - .045):
        q(n, x, x + .045, -.022, .022, .06, 1.86, "honig")
    k = 13
    for i in range(k):
        z = .07 + 1.78 * i / k
        s = .014 if i % 2 else -.014
        for a, b, y0, y1 in ((.10, .5, 0, s), (.5, .9, s, s * .2), (.9, 1.3, s * .2, -s), (1.3, 1.70, -s, 0)):
            for seite in (-1, 1):
                d = seite * .005
                n.flaeche([(a, y0 + d, z), (b, y1 + d, z), (b, y1 + d, z + .132), (a, y0 + d, z + .132)], (0, seite, 0), "honig", (1, 0, 0))
    for x in (.50, .90, 1.30):
        q(n, x - .02, x + .02, -.034, -.022, .06, 1.86, "honig", "eou")


def holzzaun_pfosten(n):
    q(n, -.045, .045, -.045, .045, TIEF, 1.98, "honig")


def briefkasten(n):
    q(n, -.045, .045, -.045, .045, TIEF, 1.05, "honig")
    q(n, -.055, .055, -.055, .055, -.05, .12, "zink")
    q(n, -.20, .20, -.06, .10, 1.02, 1.42, "zink")
    tafel(n, "blech", -.20, .20, 1.02, 1.42, -.062)
    n.flaeche([(-.20, -.10, 1.40), (.20, -.10, 1.40), (.20, .10, 1.47), (-.20, .10, 1.47)], (0, -.2, 1), "zink")
    n.flaeche([(-.20, -.10, 1.40), (.20, -.10, 1.40), (.20, .10, 1.47), (-.20, .10, 1.47)], (0, .2, -1), "zink")
    q(n, -.30, .30, -.075, -.048, .82, .98, "grau")


def schild_zeiten(n):
    b, z0 = .575, .62
    q(n, -b, b, -.012, .0, z0, z0 + 1.55, "schwarz")
    tafel(n, "zeiten", -b, b, z0, z0 + 1.55, -.014)
    for x in (-.43, .43):
        q(n, x - .045, x + .045, .0, .09, .10, z0 + 1.45, "rahmen")
        q(n, x - .055, x + .055, -.01, .10, TIEF, .16, "zink")


def foto_tafel(n):
    b = 1.72
    rahmen(n, b, .58, 2.62, .17, "grau", -.07, .05)
    tafel(n, "foto", -b + .16, b - .16, .74, 2.46, -.02)
    q(n, -b + .1, b - .1, -.015, .02, .7, 2.5, "grau", "eou")
    for x in (-1.45, 1.45):
        q(n, x - .06, x + .06, .05, .17, .10, 2.4, "grau")
        q(n, x - .07, x + .07, .04, .18, TIEF, .16, "zink")


def muelleimer(n):
    q(n, -.03, .03, .16, .22, TIEF, 1.0, "gruen_d")
    m = (0, 0)
    for r0, r1, z0, z1, t in ((.13, .19, .32, .45, "gruen_d"), (.19, .215, .45, .92, "gruen"), (.235, .235, .92, .99, "gruen_d")):
        n.prisma(m, r0, r1, z0, z1, t, 14)
    n.prisma(m, .235, .20, .99, 1.10, "gruen", 14, "gruen")
    q(n, -.13, .13, -.236, -.20, .995, 1.05, "schwarz")
    q(n, -.07, .07, -.212, -.20, .62, .76, "ziegel")


def tafel_regeln(n):
    """Kreidetafel mit Schilfdach, darunter drei Bretter"""
    rund(n, 0, .06, .075, 2.0, "grau")
    q(n, -.44, .44, -.02, .02, 1.22, 2.18, "honig")
    tafel(n, "kreide", -.41, .41, 1.24, 2.14, -.024)
    for s in (-1, 1):
        q(n, s * .43 - .025, s * .43 + .025, -.045, .025, 1.20, 2.16, "honig")
    rng = np.random.default_rng(3)
    k = 44                                                    # Dach aus Schilfhalmen, beide Seiten geneigt
    for s in (-1, 1):
        for i in range(k):
            x = -.56 + 1.12 * i / k
            d, t = rng.uniform(-.02, .02), "schilf" if rng.random() < .6 else "schilf_d"
            p = [(x, 0, 2.36), (x + 1.12 / k, 0, 2.36), (x + 1.12 / k, s * .20, 2.13 + d), (x, s * .20, 2.13 + d)]
            n.flaeche(p, (0, s, 1), t)
            n.flaeche([Vector(e) - UP * .015 for e in p], (0, -s, -1), "schilf_d")
    for feld, z, x, dr in (("r_baden", 1.05, -.06, -.6), ("r_hunde", .82, .03, .8), ("r_drinks", .60, -.02, .3)):
        b = .62 if feld == "r_baden" else .50

        def brett():
            q(n, -b, b, -.012, .012, -.085, .085, "grau")
            tafel(n, feld, -b, b, -.085, .085, -.014)
        i = len(n.v)
        brett()
        m = Matrix.Translation((x, -.032, z)) @ Matrix.Rotation(math.radians(dr), 4, "Y")
        n.v[i:] = [tuple(m @ Vector(p)) for p in n.v[i:]]


def wegweiser_strand(n):
    rund(n, 0, 0, .075, 3.12, "grau", ecken=10)
    # Feld, Höhe Mitte, Länge, Breite, Mitte neben dem Pfosten, Neigung (rechts hoch), Drehung
    for feld, z, l, b, x, neig, dreh in (("b_musik", 2.96, .98, .20, .0, 2.5, 4), ("b_boomerang", 2.66, 1.50, .235, .0, 3, -3), ("b_wake", 2.38, .92, .19, .02, 2.5, 5),
                                         ("b_sunshine", 2.10, 1.46, .235, -.02, -1.5, -2), ("b_bar", 1.82, 1.04, .20, .05, -.5, 3), ("b_byron", 1.48, 1.36, .24, .0, -1.5, 0)):
        k = b * .42
        p = [(-l / 2, 0), (-l / 2 + k, -b / 2), (l / 2, -b / 2), (l / 2, b / 2), (-l / 2 + k, b / 2)]
        m = Matrix.Translation((x, 0, z)) @ Matrix.Rotation(math.radians(dreh), 4, "Z") @ Matrix.Translation((0, -.088, 0)) @ Matrix.Rotation(math.radians(-neig), 4, "Y")
        dv = m.to_3x3() @ VORN
        vo = [m @ Vector((a, -.011, c)) for a, c in p]
        hi = [m @ Vector((a, .011, c)) for a, c in p]
        i = len(n.uv)
        n.flaeche(vo, dv, "schwarz")
        x0, y0, w, h = FELD[feld]
        if (vo[1] - vo[0]).cross(vo[2] - vo[1]).dot(dv) < 0:
            p = p[::-1]
        n.uv[i:] = [((x0 + 1 + (a / l + .5) * (w - 2)) / TW, 1 - (y0 + 1 + (.5 - c / b) * (h - 2)) / TH) for a, c in p]
        n.flaeche(hi, -dv, "grau", (1, 0, 0))
        for a in range(5):
            e = (a + 1) % 5
            mitte = (vo[a] + vo[e]) / 2 - sum(vo, Vector()) / 5
            n.flaeche([vo[a], vo[e], hi[e], hi[a]], mitte, "grau", vo[e] - vo[a])
    # Strahler am Fuß, gelber Becher
    n.prisma((.02, -.13), .05, .065, .02, .17, "gelb", 8, "gelb")
    q(n, .08, .17, -.05, .04, .16, .30, "zink")


def bambusfeld(n):
    """Bambuswand 2 m: halbe Rohre, beide Seiten; Holzleisten hinten"""
    rng = np.random.default_rng(4)
    k = 40
    for i in range(k):
        x0, x1 = 2.0 * i / k, 2.0 * (i + 1) / k
        m, h = (x0 + x1) / 2, 1.78 + rng.uniform(-.015, .015)
        wuerfel = int(rng.integers(1000))
        for s in (-1, 1):
            for a, b in ((x0, m), (m, x1)):
                n.n = wuerfel                                 # Knoten je Rohr woanders, sonst entstehen schräge Streifen
                ya, yb = (0, s * .021) if a == x0 else (s * .021, 0)
                n.flaeche([(a, ya, -.10), (b, yb, -.10), (b, yb, h), (a, ya, h)], ((a - m) + (b - m), s * .02, 0), "bambus", (0, 0, 1))
        n.flaeche([(x0, 0, h), (m, -.021, h), (x1, 0, h), (m, .021, h)], UP, "schilf_d")
    for z in (.35, 1.45):
        q(n, 0, 2, .022, .055, z, z + .06, "grau")
    q(n, .02, .10, .055, .13, TIEF, 1.70, "borke")


def draht(n, x0, x1, y0=0.0, y1=0.0, durch=0.0):
    """Wildzaun zwischen zwei Pfosten: unten enge, oben weite Maschen"""
    hoehen = (.05, .15, .25, .36, .49, .64, .80, .98, 1.18, 1.40)
    k = max(2, round((x1 - x0) / .16))
    seg = 5
    haeng = lambda t, z: z - durch * math.sin(math.pi * t) * z / 1.4
    ort = lambda t: (x0 + (x1 - x0) * t, y0 + (y1 - y0) * t)
    d = .0028
    for z in hoehen:
        for i in range(seg):
            a, b = i / seg, (i + 1) / seg
            (ax, ay), (bx, by) = ort(a), ort(b)
            za, zb = haeng(a, z), haeng(b, z)
            for s in (-1, 1):
                n.flaeche([(ax, ay, za - d), (bx, by, zb - d), (bx, by, zb + d), (ax, ay, za + d)], (0, s, 0), "draht")
    for i in range(1, k):
        x, y = ort(i / k)
        for s in (-1, 1):
            n.flaeche([(x - d, y, .05), (x + d, y, .05), (x + d, y, haeng(i / k, 1.40)), (x - d, y, haeng(i / k, 1.40))], (0, s, 0), "draht")


def wildzaun_feld(n):
    rund(n, 0, .07, .062, 1.52, "borke", kipp=(.03, .02))
    draht(n, 0, 3.0, durch=.05)


def wildzaun_feld_schief(n):
    rund(n, 0, .07, .055, 1.60, "borke", kipp=(-.10, .06), ecken=7)
    draht(n, 0, 3.0, durch=.10)


def wildzaun_pfosten(n):
    rund(n, 0, .07, .065, 1.55, "borke", kipp=(-.02, .03))


def lichtmast(n):
    """Eckpfosten des Zauns (hier knickt er zur Ausbuchtung mit dem WAKE ab): ein Pfosten, eine Strebe am Zaun zum Tor hin, LED-Strahler, Fluter"""
    rund(n, 0, 0, .10, 2.05, "borke", ecken=9)
    n.balken((.04, -1.25, -.25), (0, -.07, 1.35), .10, .10, "borke", (1, 0, 0))
    for x, dreh in ((-.02, -35), (.16, 40)):
        i = len(n.v)
        achse = [Vector((0, -.05, 0)), Vector((0, -.27, 0))]
        k = 10
        c = [Vector((math.cos(math.tau * j / k), 0, math.sin(math.tau * j / k))) for j in range(k)]
        for j in range(k):
            a, b = c[j], c[(j + 1) % k]
            n.flaeche([achse[0] + a * .07, achse[0] + b * .07, achse[1] + b * .105, achse[1] + a * .105], a + b, "schwarz")
        n.flaeche([achse[1] + a * .105 for a in c], VORN, "schwarz")
        for r, m in ((0, 1), (.055, 6)):
            for j in range(m):
                p = achse[1] + Vector((r * math.cos(math.tau * j / 6), -.003, r * math.sin(math.tau * j / 6)))
                n.flaeche([p + a * .02 for a in c[::2]], VORN, "licht")
        n.flaeche([achse[0] + a * .07 for a in c], -VORN, "schwarz")
        m = Matrix.Translation((x, -.06, 1.86)) @ Matrix.Rotation(math.radians(dreh), 4, "Z")
        n.v[i:] = [tuple(m @ Vector(p)) for p in n.v[i:]]
    q(n, .10, .16, -.08, .07, .62, .75, "zink")
    q(n, .16, .164, -.06, .05, .64, .73, "licht")


def buchstaben(n, striche, ort, br, dick=.032):
    """weiße Bretter; ungerade Nummern liegen etwas weiter vorn (keine Flächen ineinander)"""
    for i, (a, b) in enumerate(striche):
        p, r = ort(*a), ort(*b)
        y = -.05 - (i % 3) * .006
        n.balken((p[0], y, p[1]), (r[0], y, r[1]), br, dick, "weiss", VORN)


def gestell(n, ort, stiele, riegel):
    for a, b in stiele:
        p, r = ort(*a), ort(*b)
        n.balken((r[0], .03, TIEF), (p[0], .03, p[1]), .085, .085, "schwarz", VORN)
        n.balken((r[0] + .05, 1.05, -.35), (r[0] + .02, .07, p[1] * .62), .07, .07, "schwarz", (1, 0, 0))
    for a, b in riegel:
        p, r = ort(*a), ort(*b)
        n.balken((p[0], -.018, p[1]), (r[0], -.018, r[1]), .07, .03, "schwarz", VORN)


def schriftzug_wake(n):
    ort = lambda x, y: ((x - 920) * .0023, (1145 - y) * .0023)
    gestell(n, ort, (((330, 100), (415, 1145)), ((1150, 0), (1155, 1145))), (((260, 400), (1285, 338)), ((370, 775), (1270, 825))))
    buchstaben(n, (((272, 197), (343, 888)), ((362, 862), (456, 788)), ((448, 700), (532, 965)), ((588, 197), (578, 925)),
                   ((672, 222), (632, 935)), ((725, 178), (890, 910)), ((662, 770), (828, 770)),
                   ((927, 25), (967, 1080)), ((1172, 95), (990, 490)), ((993, 520), (1160, 1045)),
                   ((1217, 183), (1222, 970)), ((1185, 145), (1592, 145)), ((1247, 568), (1485, 568)), ((1183, 1003), (1587, 1048))), ort, .135)


def schriftzug_port(n):
    ort = lambda x, y: ((x - 936) * .0043, (835 - y) * .0043)
    gestell(n, ort, (((645, 262), (645, 835)), ((1125, 328), (1125, 835))), (((620, 413), (1165, 403)), ((620, 672), (1165, 687))))
    buchstaben(n, (((602, 255), (602, 720)), ((607, 236), (733, 270)), ((723, 274), (737, 388)), ((756, 402), (622, 520)),
                   ((812, 293), (765, 472)), ((828, 310), (918, 352)), ((899, 367), (904, 555)), ((762, 477), (760, 648)), ((748, 662), (828, 713)), ((915, 562), (845, 720)),
                   ((947, 323), (944, 735)), ((953, 300), (1103, 343)), ((1093, 344), (1112, 445)), ((1097, 455), (975, 545)), ((975, 555), (1148, 728)),
                   ((1183, 300), (1187, 745)), ((1082, 283), (1288, 278))), ort, .15)


def werbung(n, feld, b, z0, z1):
    rahmen(n, b, z0, z1, .13, "rahmen")
    tafel(n, feld, -b + .11, b - .11, z0 + .11, z1 - .11, -.012, 1, .03)
    n.flaeche([(-b + .1, .0, z0 + .1), (b - .1, .0, z0 + .1), (b - .1, .0, z1 - .1), (-b + .1, .0, z1 - .1)], (0, 1, 0), "ziegel")
    for s in (-1, 1):
        q(n, s * (b - .065) - .05, s * (b - .065) + .05, .03, .13, TIEF, z1 - .05, "rahmen")


def fahrrad(n, farbe):
    """abgestelltes Rad, Fahrtrichtung +x, lehnt leicht"""
    i = len(n.v)
    r, k = .33, 14
    for x in (-.52, .52):
        c = [Vector((x + r * math.cos(math.tau * j / k), 0, r + r * math.sin(math.tau * j / k))) for j in range(k)]
        for j in range(k):
            n.balken(c[j], c[(j + 1) % k], .035, .03, "reifen", VORN, "e")
        for j in range(0, k, 2):
            p = c[j]
            for s in (-1, 1):
                m = Vector((x, 0, r))
                d = (p - m).normalized().cross(VORN) * .002
                n.flaeche([m - d, p - d, p + d, m + d], (0, s, 0), "zink")
    tret, sattel, kopf, hinten, vorne = (-.10, 0, .30), (-.24, 0, .80), (.36, 0, .80), (-.52, 0, .33), (.52, 0, .33)
    for a, b, d in ((tret, sattel, .032), (sattel, kopf, .032), (tret, (.39, 0, .70), .036), (hinten, tret, .02), (hinten, sattel, .02), (vorne, kopf, .026)):
        n.balken(a, b, d, d, farbe, VORN)
    n.balken(sattel, (-.27, 0, .93), .025, .025, "zink", VORN)
    q(n, -.40, -.14, -.06, .06, .93, .97, "schwarz")
    n.balken(kopf, (.33, 0, .98), .025, .025, "zink", VORN)
    n.balken((.33, -.30, 1.0), (.33, .30, 1.0), .025, .025, "schwarz")
    n.balken((-.10, -.10, .16), (-.10, .10, .44), .02, .02, "zink", (1, 0, 0))
    m = Matrix.Rotation(math.radians(5), 4, "X")
    n.v[i:] = [tuple(m @ Vector(p)) for p in n.v[i:]]


def radstaender(n):
    """verzinktes Rohr mit Bügeln, 3 m"""
    for x in (-1.45, 1.45):
        q(n, x - .02, x + .02, -.02, .02, -.3, .42, "zink")
    n.balken((-1.5, 0, .42), (1.5, 0, .42), .04, .04, "zink")
    for i in range(6):
        x = -1.2 + i * .48
        c = [Vector((x + .10 * math.cos(math.tau * j / 9), -.05 + .04 * math.sin(math.tau * j / 9), .42 + .17 * math.sin(math.tau * j / 9))) for j in range(9)]
        for j in range(9):
            n.balken(c[j], c[(j + 1) % 9], .012, .012, "zink", VORN, "e")


def palmring(n):
    k = 16
    for i in range(k):
        a, b = math.tau * i / k, math.tau * (i + 1) / k
        p, r = Vector((math.cos(a), math.sin(a), 0)) * .34, Vector((math.cos(b), math.sin(b), 0)) * .34
        for s in (-1, 1):
            n.flaeche([p * (1 + s * .02) - UP * .15, r * (1 + s * .02) - UP * .15, r * (1 + s * .02) + UP * .17, p * (1 + s * .02) + UP * .17], (p + r) * s, "schwarz")
        n.flaeche([p * .98 + UP * .17, r * .98 + UP * .17, r * 1.02 + UP * .17, p * 1.02 + UP * .17], UP, "schwarz")


def ast(n):
    """dicker Ast, lehnt vor dem Bambus am Zaun"""
    pts = [Vector(p) for p in ((0, 0, .0), (.8, .03, .22), (1.6, -.02, .52), (2.3, .04, .86), (2.9, .02, 1.15))]
    for i, (a, b) in enumerate(zip(pts, pts[1:])):
        n.balken(a, b, .085 - i * .012, .085 - i * .012, "borke", VORN)


def dusche(n):
    """Bambuswand mit zwei Duschsäulen, davor Holzpodest mit Stufe. Rechts schließt die Wand lückenlos an die Stirnwand des
    Shop-Gebäudes an (im Modell bei x 5,52; Nutzer: wichtig), links an den Wildzaun; Pflanzkübel in der Ecke am Gebäude."""
    rng = np.random.default_rng(6)

    def wand(x0, x1, h, y=0.0, bis=None, unten=-.3):
        """bis: y am rechten Ende (schräges Feld)"""
        v0, dx, dy = len(n.v), x1 - x0, (y if bis is None else bis) - y
        k = round(dx / .05)
        for i in range(k):
            a, b = x0 + (x1 - x0) * i / k, x0 + (x1 - x0) * (i + 1) / k
            m, z = (a + b) / 2, h + rng.uniform(-.012, .012)
            wuerfel = int(rng.integers(1000))
            for s in (-1, 1):
                n.n = wuerfel
                n.flaeche([(a, y, unten), (m, y + s * .02, unten), (m, y + s * .02, z), (a, y, z)], (-1, s * 1.2, 0), "bambus", (0, 0, 1))
                n.n = wuerfel
                n.flaeche([(m, y + s * .02, unten), (b, y, unten), (b, y, z), (m, y + s * .02, z)], (1, s * 1.2, 0), "bambus", (0, 0, 1))
            n.flaeche([(a, y, z), (m, y - .02, z), (b, y, z), (m, y + .02, z)], UP, "schilf_d")
        for z in (.4, h - .3):
            q(n, x0, x1, y + .025, y + .06, z, z + .06, "grau")
        for x in (x0 + .05, x1 - .05):
            q(n, x - .04, x + .04, y + .06, y + .14, unten + TIEF, h - .1, "grau")
        n.v[v0:] = [(p[0], p[1] + dy * (p[0] - x0) / dx, p[2]) for p in n.v[v0:]]

    wand(-4.3, -1.75, 1.78)
    wand(-1.70, -.45, 2.32, -.12)
    wand(-.45, 1.05, 2.32, -.02)
    wand(1.05, 2.35, 2.25, -.12)
    wand(2.35, 3.95, 1.66, -.04, -.14, -.6)                    # Boden fällt zum Gebäude um 40 cm
    wand(3.95, 5.53, 1.56, -.20, -.92, -.75)
    # Podest 3,3 x 1,45 m, davor eine Stufe
    x0, x1 = -1.55, 1.75
    for a, b, h in ((-1.60, -.15, .44), (-2.05, -1.60, .22)):
        k = round((b - a) / .145)
        for i in range(k):
            y = a + (b - a) * i / k
            q(n, x0, x1, y + .004, y + (b - a) / k - .004, h - .028, h, "honig")
        q(n, x0 + .01, x1 - .01, a + .01, a + .04, -.25, h - .028, "honig", "ou")
        for x in (x0 + .01, x1 - .04):
            q(n, x, x + .03, a + .04, b, -.25, h - .028, "honig", "ou")
    for x in (-1.0, .62):                                      # Duschsäulen
        q(n, x - .035, x + .035, -.26, -.17, .44, 2.72, "schwarz")
        q(n, x - .022, x + .022, -.285, -.26, .50, 2.68, "zink")
        for z in (1.05, 1.52):
            q(n, x - .05, x + .05, -.33, -.285, z, z + .045, "zink")
        n.balken((x, -.26, 2.62), (x, -.58, 2.70), .022, .022, "zink", (1, 0, 0))
        n.prisma((x, -.60), .075, .02, 2.62, 2.70, "zink", 10)
        n.flaeche([(x + .075 * math.cos(math.tau * i / 10), -.60 + .075 * math.sin(math.tau * i / 10), 2.62) for i in range(10)], -UP, "schwarz")
    # Kübel mit Bambuspflanze
    c = Vector((4.62, -1.5, -.29))
    for z in range(4):                                         # vier Wände, die Erde liegt 7 cm tiefer (bündig flimmerte sie)
        z0, z1 = c.z - .1 + z * .165, c.z + .055 + z * .165
        for s in (-1, 1):
            q(n, c.x - .36, c.x + .36, c.y + s * .34 - .02, c.y + s * .34 + .02, z0, z1, "grau")
            q(n, c.x + s * .34 - .02, c.x + s * .34 + .02, c.y - .32, c.y + .32, z0, z1, "grau")
    q(n, c.x - .33, c.x + .33, c.y - .33, c.y + .33, c.z + .40, c.z + .48, "erde")
    for i in range(150):
        a, r = rng.uniform(0, math.tau), rng.uniform(0, .25)
        p = c + Vector((r * math.cos(a), r * math.sin(a), .46))
        w = Vector((math.cos(a), math.sin(a), 0))
        h, aus = rng.uniform(.35, .78), rng.uniform(.10, .46)
        quer = w.cross(UP) * rng.uniform(.012, .022)
        m, e = p + UP * h + w * aus * .45, p + UP * h * .86 + w * aus * 1.25
        t = "blatt" if rng.random() < .55 else "blatt_h"
        n.flaeche([p - quer * .4, p + quer * .4, m + quer, m - quer], w + UP * .3, t, None, 1, [(0, 0), (0, 0), (0, .12), (0, .12)])
        n.flaeche([m - quer, m + quer, e], w + UP, t, None, 1, [(0, .12), (0, .12), (0, .30)])


# ---------------------------------------------------------------- Lage (Blender: x, y, Drehung in Grad; Front = -y des Modells)

def kette(punkte, laenge=None):
    """Zaunfelder entlang der Punkte: (x, y, Drehung, Länge); das Feld läuft in seinem +x vom Punkt zum nächsten"""
    return [(a[0], a[1], math.degrees(math.atan2(b[1] - a[1], b[0] - a[0])), math.dist(a, b)) for a, b in zip(punkte, punkte[1:])]


# Seeseite von T1 herauf (Front zum Weg), Waldseite umgekehrt
SEE = [(42.4, 11.9), (44.7, 14.3), (47.2, 16.4), (49.8, 18.4), (52.4, 20.4), (55.0, 22.4), (57.4, 24.6), (59.8, 26.8), (62.0, 29.1), (64.3, 31.6), (66.7, 34.2)]
WALD = [(76.6, 27.3), (74.6, 26.8), (72.0, 26.0), (69.2, 25.0), (66.4, 22.9), (63.6, 20.4), (60.9, 18.0),
        (62.1, 16.4), (59.9, 14.4), (57.6, 12.4), (55.2, 10.9), (53.1, 10.0), (51.1, 9.5),       # am Mast 2 m zurück: Ausbuchtung mit WAKE und Rasen
         (48.5, 7.9), (46.3, 5.85), (44.05, 3.85), (41.75, 1.80)]     # endet an der Bambuswand der Dusche
BAMBUS = [(67.3, 34.3), (69.2, 35.0), (71.2, 35.5), (73.15, 36.05), (75.05, 36.7), (77.0, 37.2), (79.0, 37.4), (80.9, 37.5), (82.6, 37.5), (84.2, 37.4)]
GITTER = [(76.6, 27.3), (79.1, 27.4), (81.6, 27.55), (84.1, 27.75), (86.6, 28.0)]
GITTER_N = [(87.05, 34.65), (87.85, 37.0), (88.4, 39.4), (88.3, 41.9), (87.3, 44.2), (85.5, 45.9), (83.2, 46.9)]   # vor dem Häuschen, im Bogen nach hinten
TOR = (87.0, 30.7, 90)

ZUGANG = {"tor_blau": (tor_blau, [TOR]),
          "gitterfeld": (gitterfeld, None), "gitterpfosten": (gitterpfosten, [(86.6, 28.0, 0), (83.2, 46.9, 155)]),
          "holzzaun_feld": (holzzaun_feld, [(87.1, 27.9 - 1.8 * i - 1.8, 90) for i in range(3)]), "holzzaun_pfosten": (holzzaun_pfosten, [(87.1, 27.9, 90)]),
          "briefkasten": (briefkasten, [(88.4, 26.9, 90)]),
          "schild_zeiten": (schild_zeiten, [(88.1, 34.5, 84)]),
          "muelleimer": (muelleimer, [(90.1, 35.5, 40)]),
          "foto_tafel": (foto_tafel, [(93.4, 36.1, 8)]),
          "tafel_regeln": (tafel_regeln, [(76.9, 27.95, 100)]),
          "wegweiser_strand": (wegweiser_strand, [(67.7, 32.9, 72)]),
          "bambusfeld": (bambusfeld, None),
          "wildzaun_feld": (wildzaun_feld, None), "wildzaun_feld_schief": (wildzaun_feld_schief, None), "wildzaun_pfosten": (wildzaun_pfosten, [(66.7, 34.2, 46), (41.75, 1.80, 222)]),
          "lichtmast": (lichtmast, [(60.9, 18.0, 130)]),
          "schriftzug_port": (schriftzug_port, [(60.55, 28.35, 46)]),
          "schriftzug_wake": (schriftzug_wake, [(58.3, 14.6, 208)]),
          "werbung_sandbox": (lambda n: werbung(n, "sandbox", 1.45, .72, 1.88), [(56.45, 23.15, 42)]),
          "werbung_liquid": (lambda n: werbung(n, "liquid", .95, .72, 1.86), [(53.95, 20.95, 39)]),
          "radstaender": (radstaender, [(43.40, 4.40, 224)]),
          "fahrrad_rot": (lambda n: fahrrad(n, "rad_rot"), [(43.46, 4.76, 306), (45.65, 5.95, 42)]),
          "fahrrad_blau": (lambda n: fahrrad(n, "rad_blau"), [(42.96, 4.26, 311), (47.80, 7.95, 38)]),
          "fahrrad_weiss": (lambda n: fahrrad(n, "rad_weiss"), [(42.51, 3.71, 302)]),
          "palmring": (palmring, [(70.7, 34.0, 0), (74.6, 35.1, 0)]),
          "ast": (ast, [(64.6, 31.3, 47)])}
DUSCHE = {"dusche": (dusche, [(40.5, -2.4, 254)])}
WIND = {"tor_blau", "werbung_sandbox", "werbung_liquid", "dusche"}


def plaetze(name):
    if name == "gitterfeld":
        return [p for k in (GITTER, GITTER_N) for p in kette(k)]
    if name == "bambusfeld":
        return kette(BAMBUS)
    if name.startswith("wildzaun_feld"):
        alle = kette(SEE) + kette(WALD)
        return [p for i, p in enumerate(alle) if (i % 4 == 2) == name.endswith("schief")]
    return [(*p, None) for p in (ZUGANG.get(name) or DUSCHE.get(name))[1]]


LAENGE = {"gitterfeld": 2.5, "bambusfeld": 2.0, "wildzaun_feld": 3.0, "wildzaun_feld_schief": 3.0}


def material(name, im):
    m = H.material(name, im)
    m.use_backface_culling = not name.startswith("Halme")
    return m


def netz(name, bau, im, lang=None):
    """lang: Zaunfeld auf diese Länge gebracht (eigenes Netz, damit nichts skaliert werden muss)"""
    n = H.Netz()
    bau(n)
    if lang:
        k = lang / LAENGE[name]
        n.v = [(x * k if x > .15 else x, y, z) for x, y, z in n.v]
    me = bpy.data.meshes.new(name)
    me.from_pydata(n.v, [], n.f)
    me.materials.append(material("Zugang", im))
    if max(n.mat):
        me.materials.append(material("Halme_Zugang", im))
    me.polygons.foreach_set("material_index", n.mat)
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", np.array(n.uv, np.float32).ravel())
    if max(n.mat):
        me.uv_layers.new(name="Wind").data.foreach_set("uv", np.array(n.wind, np.float32).ravel())
    me.uv_layers.active_index = 0
    me.validate()
    me.update()
    return me


def bild_laden(pfad):
    im = bpy.data.images.load(pfad)
    alt = bpy.data.images.get("Zugang")
    if alt:
        alt.user_remap(im)
        bpy.data.images.remove(alt)
    im.name = "Zugang"
    im.pack()
    return im


def feld_netz(me, o):
    """Zaunfeld: eigenes Netz in der Länge und Steigung des Objekts (Pfosten bleiben senkrecht); alles andere teilt sich das Netz"""
    if "lang" not in o:
        return me
    name = o.name.split(".")[0]
    me = me.copy()
    co = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    if o.get("ohne_pfosten"):                                 # am Lichtmast steht schon ein Pfosten
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(me)
        weg = [f for f in bm.faces if max(abs(v.co.x) for v in f.verts) < .15 and f.calc_center_median().y > .004]
        bmesh.ops.delete(bm, geom=weg, context="FACES")
        bm.to_mesh(me)
        bm.free()
        co = np.empty(len(me.vertices) * 3, np.float32)
        me.vertices.foreach_get("co", co)
        co = co.reshape(-1, 3)
    zaun = np.abs(co[:, 0]) > .15 if name != "bambusfeld" else np.ones(len(co), bool)
    co[zaun, 0] *= o["lang"] / LAENGE[name]
    co[:, 2] += np.where(zaun, co[:, 0] / o["lang"] * o["steigt"], 0)
    me.vertices.foreach_set("co", co.ravel())
    me.update()
    return me


def hinstellen(im, hoehe, sammlung):
    """Alle Modelle an ihren Platz; vorhandene Objekte behalten ihre Lage. hoehe(x, y) = Boden, sammlung(art) = Collection"""
    neu = []
    for art, modelle in (("zugang", ZUGANG), ("dusche", DUSCHE)):
        col = sammlung(art)
        for name, (bau, _) in modelle.items():
            me = netz(name, bau, im)
            da = [o for o in col.objects if o.name.split(".")[0] == name]
            if da:
                alt = {o.data for o in da}
                for o in da:
                    o.data = feld_netz(me, o)
                for a in alt:
                    if a.users == 0:
                        bpy.data.meshes.remove(a)
                continue
            for x, y, dreh, lang in plaetze(name):
                o = bpy.data.objects.new(name, me)
                col.objects.link(o)
                o.location, o.rotation_euler = (x, y, hoehe(x, y)), (0, 0, math.radians(dreh))
                if lang:                                      # Feld folgt dem Hang und schließt am nächsten Pfosten an
                    dz = hoehe(x + math.cos(o.rotation_euler.z) * lang, y + math.sin(o.rotation_euler.z) * lang) - o.location.z
                    o["steigt"], o["lang"] = dz, lang
                    o.data = feld_netz(me, o)
                neu.append(o)
    return neu


def in_master():
    assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
    assert not any(len(w.modal_operators) for w in bpy.context.window_manager.windows)
    im = bild_laden(os.environ["WAKEPORT_ATLAS"])
    g = bpy.data.objects["Gelaende_Kern"]
    inv = g.matrix_world.inverted()

    def hoehe(x, y):
        return (g.matrix_world @ g.ray_cast(inv @ Vector((x, y, 50)), (0, 0, -1))[1]).z

    def sammlung(art):
        col = bpy.data.collections.get("Neu_" + art)
        if col is None:
            col = bpy.data.collections.new("Neu_" + art)
            bpy.data.collections["Strand_Objekte"].children.link(col)
        return col
    neu = hinstellen(im, hoehe, sammlung)
    # Palmen neben dem Wegweiser: vorhandenes Modell
    pal = bpy.data.collections["Neu_palme"]
    vorlage = next(o for o in pal.objects if o.data.name == "palme_gross")
    if not any(o.name.startswith("palme_zugang") for o in pal.objects):
        for i, (x, y, _) in enumerate(ZUGANG["palmring"][1]):
            o = bpy.data.objects.new("palme_zugang", vorlage.data)
            pal.objects.link(o)
            o.location, o.rotation_euler = (x, y, hoehe(x, y)), (0, 0, 1.1 + 2.3 * i)
            neu.append(o)
    bpy.context.view_layer.update()
    return neu


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    if a[0] == "atlas":
        atlas(a[1])
    else:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        sc = bpy.context.scene
        im = bild_laden(os.path.abspath(a[1]))
        x, summe = 0, 0
        for name, (bau, _) in {**ZUGANG, **DUSCHE}.items():
            me = netz(name, bau, im)
            d = sum(len(p.vertices) - 2 for p in me.polygons)
            summe += d * len(plaetze(name))
            o = bpy.data.objects.new(name, me)
            sc.collection.objects.link(o)
            b = [min(v.co.x for v in me.vertices), max(v.co.x for v in me.vertices)]
            o.location = (x - b[0], 0, 0)
            print("ZUGANG", name, d, "Dreiecke x", len(plaetze(name)), "| Mitte %.1f" % (x + (b[1] - b[0]) / 2), "breit %.1f" % (b[1] - b[0]))
            x += b[1] - b[0] + .8
        print("ZUGANG zusammen", summe)
        bpy.ops.mesh.primitive_plane_add(size=300)
        s = bpy.data.objects.new("Sonne", bpy.data.lights.new("Sonne", "SUN"))
        s.data.energy, s.rotation_euler = 2.6, (math.radians(42), 0, math.radians(-30))
        sc.collection.objects.link(s)
        sc.world = bpy.data.worlds.new("Welt")
        sc.world.color = (.5, .56, .65)
        kam = bpy.data.objects.new("Kamera", bpy.data.cameras.new("Kamera"))
        sc.collection.objects.link(kam)
        sc.camera = kam
        kam.data.type, kam.data.ortho_scale = "ORTHO", 14
        sc.render.resolution_x, sc.render.resolution_y = 1500, 420
        sc.view_settings.view_transform = "Standard"
        for i in range(math.ceil(x / 14)):
            kam.location = (7 + i * 14, -20, 7.2)
            kam.rotation_euler = (math.radians(73.5), 0, 0)
            sc.render.filepath = "%s%d.png" % (a[2], i)
            bpy.ops.render.render(write_still=True)
