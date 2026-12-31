# Flaggen und Schilder am Strand (Collections Neu_fahne, Neu_schild im Blender-Master), nach den Fotos in fotos/wakeport und
# zwei Schrägluftbildern: sechs Beachflags an der Absperrung, Australien-Flagge hinter dem T2-Betonblock, zwei Wakeport-Fahnen
# am Shop, Schild „Badenverboten“ in der Absperrung, Wegweiser vor dem Shop-Eingang (Schrift aus bilder/wegweiser.jpg).
#
# 1. Bild mit allen Aufdrucken: blender -b --factory-startup --python tools/strand/build_flaggen.py -- atlas BILD.png
#    Bild des Wegweisers mit Rückseiten: WAKEPORT_ROOT setzen, ebenso mit „-- wegweiser“.
#    Holz für Rückseite, Kanten und Pfosten des Schilds „Badenverboten“ (gerechnet): ebenso mit „-- schildholz“.
# 2. Im offenen Master: WAKEPORT_ROOT = Projektordner, WAKEPORT_ATLAS auf das Bild setzen und ausführen. Ersetzt die Modelle; Objekte, die es schon gibt,
#    behalten ihre Lage. Danach speichern und tools/export_strand.ps1.
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

W, H = 2048, 1024
# Felder im Bild (x, y, breite, höhe) von links unten
FELD = {"liquid": (0, 0, 256, 1024), "slingshot": (256, 0, 256, 1024), "nissan": (512, 0, 256, 1024), "wakeport": (768, 0, 256, 1024),
        "australien": (1024, 512, 1024, 512), "baden": (1024, 60, 1024, 440), "checkin": (1024, 0, 512, 60)}


# ---------------------------------------------------------------- Bild
def atlas(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    fonts = "C:/Windows/Fonts/"
    fett = bpy.data.fonts.load(fonts + "ariblk.ttf")
    normal = bpy.data.fonts.load(fonts + "arialbd.ttf")
    schmal = bpy.data.fonts.load(fonts + "impact.ttf")
    mats = {}
    tiefe = [0.0]

    def mat(c):
        if c not in mats:
            m = bpy.data.materials.new("m")
            m.use_nodes = True
            t = m.node_tree
            t.nodes.clear()
            e, o = t.nodes.new("ShaderNodeEmission"), t.nodes.new("ShaderNodeOutputMaterial")
            e.inputs[0].default_value = (*[((v / 255 + 0.055) / 1.055) ** 2.4 if v > 10 else v / 255 / 12.92 for v in c], 1)
            t.links.new(e.outputs[0], o.inputs[0])
            mats[c] = m
        return mats[c]

    def poly(pts, c):
        tiefe[0] += 0.01
        me = bpy.data.meshes.new("p")
        me.from_pydata([(x, y, tiefe[0]) for x, y in pts], [], [range(len(pts))])
        me.materials.append(mat(c))
        sc.collection.objects.link(bpy.data.objects.new("p", me))

    def rect(x, y, w, h, c):
        poly([(x, y), (x + w, y), (x + w, y + h), (x, y + h)], c)

    def kreis(x, y, r, c, n=40):
        poly([(x + r * math.cos(math.tau * i / n), y + r * math.sin(math.tau * i / n)) for i in range(n)], c)

    def text(s, x, y, w, h, c, font, dreh=0.0):
        """Schrift mittig bei x, y, genau w breit und h hoch (Großbuchstaben)."""
        tiefe[0] += 0.01
        cu = bpy.data.curves.new("t", "FONT")
        cu.body, cu.font = s, font
        o = bpy.data.objects.new("t", cu)
        sc.collection.objects.link(o)
        bpy.context.view_layer.update()
        me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        bpy.data.objects.remove(o)
        xs, ys = [v.co.x for v in me.vertices], [v.co.y for v in me.vertices]
        x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
        me.transform(Matrix.Translation((x, y, tiefe[0])) @ Matrix.Rotation(dreh, 4, "Z")
                     @ Matrix.Diagonal((w / (x1 - x0), h / (y1 - y0), 1, 1)) @ Matrix.Translation((-(x0 + x1) / 2, -(y0 + y1) / 2, 0)))
        me.materials.clear()
        me.materials.append(mat(c))
        sc.collection.objects.link(bpy.data.objects.new("t", me))

    runter = -math.pi / 2
    schwarz, weiss, rot = (24, 24, 27), (238, 238, 235), (232, 74, 52)
    # Liquid Force: schwarz, Sechseck-Zeichen oben, Schrift von oben nach unten
    rect(0, 0, 256, 1024, schwarz)
    hexa = lambda r: [(128 + r * math.sin(math.tau * i / 6), 800 + r * math.cos(math.tau * i / 6)) for i in range(6)]
    poly(hexa(74), (205, 207, 210))
    poly(hexa(62), schwarz)
    poly([(128, 852), (172, 826), (172, 790), (128, 816), (84, 790), (84, 826)], (205, 207, 210))
    poly([(128, 800), (172, 774), (128, 748), (84, 774)], (205, 207, 210))
    text("LIQUID FORCE", 128, 420, 560, 92, (205, 207, 210), normal, runter)
    # Slingshot: schwarz, rote Schrift, weißer Streifen unten
    rect(256, 0, 256, 1024, (38, 30, 33))
    text("SLINGSHOT", 384, 500, 620, 118, rot, fett, runter)
    rect(256, 120, 256, 34, weiss)
    # Nissan: orange, weiße Schrift, schwarze Spitze
    rect(512, 0, 256, 1024, (240, 100, 38))
    rect(512, 905, 256, 119, schwarz)
    text("NISSAN", 640, 500, 600, 150, weiss, fett, runter)
    # Wakeport-Fahne: dunkelbraun mit großer weißer Schrift
    rect(768, 0, 256, 1024, (52, 40, 42))
    text("WAKEPORT", 896, 560, 800, 170, weiss, fett, runter)
    text("#MORETHANACABLE", 896, 70, 220, 22, weiss, normal)
    # Australien
    x0, y0 = 1024, 512
    blau = (22, 32, 92)
    rect(x0, y0, 1024, 512, blau)
    ux, uy, uw, uh = x0, y0 + 256, 512, 256

    def band(ax, ay, bx, by, d, c):
        n = Vector((ay - by, bx - ax)).normalized() * d / 2
        clip = lambda p: (min(max(p[0], ux), ux + uw), min(max(p[1], uy), uy + uh))
        poly([clip(p) for p in ((ax + n.x, ay + n.y), (ax - n.x, ay - n.y), (bx - n.x, by - n.y), (bx + n.x, by + n.y))], c)

    for d, c in ((52, weiss), (18, (200, 30, 45))):
        band(ux, uy, ux + uw, uy + uh, d, c)
        band(ux, uy + uh, ux + uw, uy, d, c)
    for d, c in ((86, weiss), (52, (200, 30, 45))):
        rect(ux + uw / 2 - d / 2, uy, d, uh, c)
        rect(ux, uy + uh / 2 - d / 2, uw, d, c)

    def stern(x, y, r, n=7):
        poly([(x + (r if i % 2 == 0 else r * 0.45) * math.sin(math.pi * i / n),
               y + (r if i % 2 == 0 else r * 0.45) * math.cos(math.pi * i / n)) for i in range(2 * n)], weiss)

    stern(x0 + 256, y0 + 128, 74)
    for x, y, r in ((768, 86, 36), (640, 290, 36), (768, 426, 36), (882, 326, 36), (820, 236, 20)):
        stern(x0 + x, y0 + y, r, 7 if r > 30 else 5)
    # Badenverboten
    rect(1024, 60, 1024, 440, (22, 24, 25))
    text("BADENVERBOTEN", 1536, 360, 640, 96, weiss, schmal)
    text("REGELN BITTE EINHALTEN", 1536, 236, 480, 40, weiss, normal)
    text("WAKE PORT", 1536, 126, 170, 40, weiss, fett)
    for x in (1120, 1952):
        kreis(x, 330, 74, (196, 40, 44))
        kreis(x, 330, 58, weiss)
        kreis(x + 14, 352, 13, schwarz)
        poly([(x - 34, 322), (x + 2, 346), (x + 12, 330), (x - 20, 310)], schwarz)
        for k in (0, 1):
            poly([(x - 42 + i * 14, 300 - k * 16 + (7 if i % 2 else 0)) for i in range(7)]
                 + [(x + 42 - i * 14, 293 - k * 16 + (7 if i % 2 else 0)) for i in range(7)], schwarz)
        d = 58 * 0.72
        poly([(x - d - 6, 330 + d - 6), (x - d + 6, 330 + d + 6), (x + d + 6, 330 - d + 6), (x + d - 6, 330 - d - 6)], (196, 40, 44))
    # Wegweiser
    rect(1024, 0, 512, 60, (134, 128, 118))
    text("SHOP + CHECKIN", 1300, 30, 400, 40, weiss, schmal)

    cam = bpy.data.cameras.new("c")
    cam.type, cam.ortho_scale = "ORTHO", W
    cam.clip_end = 100
    co = bpy.data.objects.new("c", cam)
    co.location = (W / 2, H / 2, 50)
    sc.collection.objects.link(co)
    sc.camera = co
    r = sc.render
    r.resolution_x, r.resolution_y, r.resolution_percentage = W, H, 100
    sc.view_settings.view_transform = "Standard"
    r.image_settings.file_format = "PNG"
    r.image_settings.color_mode = "RGB"
    r.dither_intensity = 0          # sonst Rauschen: Datei zehnmal so groß
    r.filepath = path
    bpy.ops.render.render(write_still=True)


# ---------------------------------------------------------------- Modelle
def farbe(name, c, rau=0.85):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*c, 1)
    b.inputs["Roughness"].default_value = rau
    return m


def druck():
    m = bpy.data.materials.get("Strand_Druck")
    if m is None:
        m = bpy.data.materials.new("Strand_Druck")
        m.use_nodes = True
        t = m.node_tree
        b = next(n for n in t.nodes if n.type == "BSDF_PRINCIPLED")
        b.inputs["Roughness"].default_value = 0.8
        n = t.nodes.new("ShaderNodeTexImage")
        n.name = "Druck"
        t.links.new(n.outputs["Color"], b.inputs["Base Color"])
    m.use_backface_culling = True          # Fahnen haben je Seite eine eigene Lage
    n = next(n for n in m.node_tree.nodes if n.type == "TEX_IMAGE")
    alt = n.image
    n.image = bpy.data.images.load(os.environ["WAKEPORT_ATLAS"])
    if alt:
        bpy.data.images.remove(alt)
    n.image.name = "Strand_Druck"
    n.image.pack()
    return m


class Netz:
    def __init__(self):
        self.v, self.f, self.uv, self.m, self.mats = [], [], [], [], []

    def flaeche(self, pts, mat, uv=None):
        if mat not in self.mats:
            self.mats.append(mat)
        s = len(self.v)
        self.v += [tuple(p) for p in pts]
        self.f.append(tuple(range(s, s + len(pts))))
        self.uv.append(uv or [(0, 0)] * len(pts))
        self.m.append(self.mats.index(mat))

    def kasten(self, a, b, mat):
        (x0, y0, z0), (x1, y1, z1) = a, b
        p = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0), (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]
        for q in ((0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7), (3, 2, 1, 0)):
            self.flaeche([p[i] for i in q], mat)

    def rohr(self, pts, r0, r1, mat, n=6):
        pts = [Vector(p) for p in pts]
        ringe = []
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            a = d.cross(Vector((0, 1, 0))).normalized()
            b = d.cross(a)
            r = r0 + (r1 - r0) * i / (len(pts) - 1)
            ringe.append([p + (a * math.cos(math.tau * k / n) + b * math.sin(math.tau * k / n)) * r for k in range(n)])
        for a, b in zip(ringe, ringe[1:]):
            for k in range(n):
                self.flaeche([a[k], b[k], b[(k + 1) % n], a[(k + 1) % n]], mat)
        self.flaeche(ringe[-1][::-1], mat)

    def tuch(self, punkt, feld, mat, nu, nv, lage=None):
        """punkt(s, t) mit s = 0 am Mast .. 1, t = 0 unten .. 1; feld = Name in FELD oder None; lage(p) = Stelle im Aufdruck (0..1),
        sonst s, t. Mit Aufdruck zwei Lagen, je Seite eine, damit die Schrift von beiden Seiten lesbar ist (Material einseitig, siehe druck)."""
        def uv(q, p, vorn):
            if feld is None:
                return (0, 0)
            x, y, w, h = FELD[feld]
            s, t = lage(p) if lage else q
            return ((x + 2 + (w - 4) * (s if vorn else 1 - s)) / W, (y + 2 + (h - 4) * t) / H)
        for i in range(nu):
            for j in range(nv):
                e = [(i / nu, j / nv), ((i + 1) / nu, j / nv), ((i + 1) / nu, (j + 1) / nv), (i / nu, (j + 1) / nv)]
                for vorn in ((True, False) if feld else (True,)):         # vorn = Seite nach -y
                    ab = Vector((0, (-0.002 if vorn else 0.002) if feld else 0, 0))
                    ecken = [(Vector(punkt(*q)) + ab, uv(q, punkt(*q), vorn)) for q in (e if vorn else e[::-1])]
                    self.flaeche([p for p, _ in ecken], mat, [u for _, u in ecken])

    def fertig(self, name):
        me = bpy.data.meshes.get(name)
        if me is None:
            me = bpy.data.meshes.new(name)
        me.clear_geometry()
        me.materials.clear()
        me.from_pydata(self.v, [], self.f)
        for m in self.mats:
            me.materials.append(m)
        lay = me.uv_layers.new(name="UVMap") if not me.uv_layers else me.uv_layers[0]
        for p, uv, m in zip(me.polygons, self.uv, self.m):
            p.material_index = m
            for k, li in enumerate(p.loop_indices):
                lay.data[li].uv = uv[k]
        me.update()
        return me


STANGE = lambda: farbe("Flagge_Stange", (0.02, 0.02, 0.022), 0.6)
MAST = lambda: farbe("Flagge_Mast", (0.8, 0.8, 0.8), 0.5)
HOEHE, BREIT, UNTEN, KNICK = 4.4, 0.75, 0.75, 3.35


def feder(name, feld, mat):
    """Beachflag „Feder“: Stange links (x = 0), oben im Bogen zur Spitze; von beiden Seiten lesbar."""
    n = Netz()
    bogen = lambda z: BREIT * max(0.0, (z - KNICK) / (HOEHE - KNICK)) ** 2.2
    n.rohr([(0, 0, -0.1), (0, 0, KNICK)] + [(bogen(z), 0, z) for z in (3.6, 3.8, 4.0, 4.2, HOEHE)], 0.018, 0.008, STANGE())

    def punkt(s, t):
        z = UNTEN + (HOEHE - 0.01 - UNTEN) * t
        x0 = bogen(z)
        # unten schräg abgeschnitten
        z += max(0.0, 0.28 * s * (1 - t * 6))
        return (x0 + (BREIT - x0) * s, 0.05 * math.sin(s * 3.4 + t * 5) * s, z)
    # Aufdruck gerade halten, auch wo die Stange sich biegt
    n.tuch(punkt, feld, mat, 3, 12, lambda p: (p[0] / BREIT, (p[2] - UNTEN) / (HOEHE - UNTEN)))
    return n.fertig(name)


def tropfen(name, mat):
    """Kleinere Beachflag in Tropfenform."""
    n = Netz()
    n.rohr([(0, 0, -0.1), (0, 0, 2.0), (0.03, 0, 2.6), (0.13, 0, 3.0), (0.3, 0, 3.15)], 0.016, 0.008, STANGE())
    rechts = [(0.75, 0.02), (1.2, 0.2), (1.7, 0.42), (2.2, 0.58), (2.6, 0.63), (2.9, 0.58), (3.08, 0.46), (3.15, 0.31)]
    links = [0, 0, 0, 0.01, 0.03, 0.09, 0.18, 0.3]
    for i in range(7):
        a, b = rechts[i], rechts[i + 1]
        n.flaeche([(links[i], 0, a[0]), (a[1], 0.03, a[0]), (b[1], 0.03, b[0]), (links[i + 1], 0, b[0])], mat)
    return n.fertig(name)


def hiss(name, feld, hoch, breite, laenge, mat):
    """Fahne am weißen Mast, leicht wehend; von beiden Seiten lesbar."""
    n = Netz()
    n.rohr([(0, 0, -0.2), (0, 0, hoch)], 0.04, 0.03, MAST())
    n.tuch(lambda s, t: (0.04 + breite * s * 0.95, 0.09 * math.sin(s * 5.5 + t * 1.2) * s ** 0.5, hoch - 0.1 - laenge * (1 - t) - 0.12 * s * s),
           feld, mat, 8, 3)
    return n.fertig(name)


def foto(name, datei):
    """Material mit entzerrtem Foto aus tools/strand/bilder"""
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        b.inputs["Roughness"].default_value = 0.8
        n = m.node_tree.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(os.path.join(os.environ["WAKEPORT_ROOT"], "tools", "strand", "bilder", datei))
        n.image.name = name
        n.image.pack()
        m.node_tree.links.new(n.outputs["Color"], b.inputs["Base Color"])
    return m


def verbot(name, mat=None):
    """Baden verboten: Holzrahmen auf zwei Pfosten nach dem Foto des Nutzers (Dezember 2026), Vorderseite = -y. Rahmen und
    Plane vorne sind das entzerrte Foto (1024 x 388 = 1,9 x 0,72 m, Rahmen 90 Pixel), Rückseite, Kanten und Pfosten schild_holz.jpg."""
    n = Netz()
    h, f = foto("Schild_Brett", "schild_holz.jpg"), foto("Schild_Baden", "schild_baden.jpg")
    b, u, o, r = 0.95, 0.38, 1.10, 0.167
    vorn, tief, hinten = -0.035, -0.012, 0.025

    def holz(pts, reihe, versatz=0.0):
        """Viereck; Faser = erste Kante, quer dazu die ganze Reihe des Bilds"""
        a, e = HOLZ_REIHEN[reihe]
        l = (Vector(pts[1]) - Vector(pts[0])).length / HOLZ_M
        v0, v1 = 1 - (e - 1) / HOLZ_H, 1 - (a + 1) / HOLZ_H
        n.flaeche(pts, h, [(versatz, v0), (versatz + l, v0), (versatz + l, v1), (versatz, v1)])
    for k, x in enumerate((-0.62, 0.62)):
        e = [(x - 0.04, hinten), (x + 0.04, hinten), (x + 0.04, hinten + 0.08), (x - 0.04, hinten + 0.08)]
        for i in range(4):
            (x0, y0), (x1, y1) = e[i], e[(i + 1) % 4]
            holz([(x1, y1, -0.45), (x1, y1, o - 0.08), (x0, y0, o - 0.08), (x0, y0, -0.45)], "pfosten%d" % ((i + k) % 2), 0.13 * i + 0.05 * k)
        holz([(q[0], q[1], o - 0.08) for q in e], "kante", 0.4)
    A = [(-b, u), (b, u), (b, o), (-b, o)]
    I = [(-b + r, u + r), (b - r, u + r), (b - r, o - r), (-b + r, o - r)]
    uv = lambda q: [((x + b) / (2 * b), (z - u) / (o - u)) for x, z in q]
    for i in range(4):
        j = (i + 1) % 4
        q = [A[i], A[j], I[j], I[i]]                           # Rahmenleiste, auf Gehrung
        n.flaeche([(x, vorn, z) for x, z in q], f, uv(q))
        holz([(A[j][0], vorn, A[j][1]), (A[i][0], vorn, A[i][1]), (A[i][0], hinten, A[i][1]), (A[j][0], hinten, A[j][1])], "kante", 0.21 * i)
        holz([(I[i][0], vorn, I[i][1]), (I[j][0], vorn, I[j][1]), (I[j][0], tief, I[j][1]), (I[i][0], tief, I[i][1])], "kante", 0.33 * i)
    n.flaeche([(x, tief, z) for x, z in I], f, uv(I))
    holz([(b, hinten, u), (-b, hinten, u), (-b, hinten, o), (b, hinten, o)], "rueck")
    return n.fertig(name)


HOLZ_W, HOLZ_H, HOLZ_M = 2048, 1024, 1.9                  # Bild des Schildholzes: so viele m je Bildbreite
HOLZ_REIHEN = {"rueck": (0, 776), "pfosten0": (776, 862), "pfosten1": (862, 948), "kante": (948, 1013)}      # Zeilen von oben


def schildholz():
    """Baut bilder/schild_holz.jpg: verwittertes graues Holz passend zum fotografierten Rahmen, Faser waagrecht. Oben vier Bretter
    der Rückseite mit Fugen und Schrauben, darunter zwei Pfostenseiten und eine Kante. Relief dazu: build_relief.py."""
    import numpy as np
    rng = np.random.default_rng(17)
    bild = np.zeros((HOLZ_H, HOLZ_W, 3))

    def rauschen(h, rx, ry):
        fy, fx = np.fft.fftfreq(h)[:, None], np.fft.fftfreq(HOLZ_W)[None]
        g = np.fft.ifft2(np.fft.fft2(rng.standard_normal((h, HOLZ_W))) * np.exp(-2 * np.pi ** 2 * ((fx * rx) ** 2 + (fy * ry) ** 2))).real
        return g / g.std()

    def brett(h, ton, aeste):
        y, x = np.mgrid[0:h, 0:HOLZ_W].astype(float)
        q = y + 5 * rauschen(h, 260, 30) + rng.uniform(0, 60)
        ast = np.zeros((h, HOLZ_W))
        for _ in range(aeste):                                # Jahresringe laufen um die Äste herum
            cx, cy, g = rng.uniform(80, HOLZ_W - 80), rng.uniform(.2, .8) * h, rng.uniform(7, 13)
            d = np.hypot((x - cx) / 2.0, y - cy) / g
            q += np.sign(y - cy) * -g * 1.3 * np.exp(-np.hypot((x - cx) / 4.5, y - cy) / g / 1.3)
            ast = np.maximum(ast, np.clip(1.35 - d, 0, 1) * (.75 + .25 * np.cos(d * 11)))
        ringe = .5 + .5 * np.sin(q * .62 + 1.6 * np.sin(q * .13))
        faser = rauschen(h, 70, .7) * .6 + rauschen(h, 22, .6) * .4
        f = 1 + .20 * (ringe - .5) + .13 * faser + .07 * rauschen(h, 200, 14)
        riss = np.clip(rauschen(h, 130, .8) - 2.15, 0, 1) * 1.5
        f *= (1 - .60 * np.clip(riss, 0, 1)) * (1 - .55 * ast)
        c = np.array((.405, .375, .345)) * ton * f[..., None]
        warm = np.clip(rauschen(h, 160, 12) * .5, 0, 1)[..., None]                    # wo das Grau dünner ist
        return c * (1 + warm * np.array((.12, .03, -.07)))
    for i in range(4):
        bild[194 * i:194 * (i + 1)] = brett(194, (1.0, .92, 1.05, .95)[i], 3)
        for k, t in ((0, .16), (1, .30), (2, .62), (191, .74), (192, .30), (193, .16)):
            bild[194 * i + k] *= t
    for n, (a, b) in HOLZ_REIHEN.items():
        if n != "rueck":
            bild[a:b] = brett(b - a, .93, 2)
    yy, xx = np.mgrid[0:HOLZ_H, 0:HOLZ_W]
    for x in (-.62, .62):                                     # Schrauben über den Pfosten: Rost läuft herunter
        for i in range(4):
            for dy in (52, 142):
                cx, cy = (x + .95) / HOLZ_M * HOLZ_W + (22 if dy == 52 else -20), 194 * i + dy
                d = np.hypot(xx - cx, yy - cy)
                lauf = np.exp(-((xx - cx) / 4.5) ** 2) * np.clip((yy - cy) / 6, 0, 1) * np.exp(-np.clip(yy - cy, 0, None) / 26) * .4
                bild *= 1 - lauf[..., None] * np.array((.25, .55, .75))
                kopf = np.clip(5.2 - d, 0, 1)[..., None]
                bild = bild * (1 - np.clip(7 - d, 0, 1)[..., None] * .55)
                bild = bild * (1 - kopf) + kopf * np.array((.36, .30, .26)) * (1 - .6 * (np.minimum(abs(xx - cx), abs(yy - cy)) < 1.1) * (d < 3.6))[..., None]
    neu = np.ones((HOLZ_H, HOLZ_W, 4), np.float32)
    neu[..., :3] = np.clip(bild, 0, 1)
    aus = bpy.data.images.new("holz", HOLZ_W, HOLZ_H)
    aus.pixels.foreach_set(neu[::-1].ravel())
    aus.filepath_raw = os.path.join(os.environ["WAKEPORT_ROOT"], "tools", "strand", "bilder", "schild_holz.jpg")
    aus.file_format = "JPEG"
    aus.save(quality=90)


WEG_H = 1776       # Bildhöhe: oben fünf Rückseiten (750 Zeilen, 2 leer), darunter bilder/wegweiser.jpg (1024)


MAST_FARBE = (.094, .054, .033)      # Mittelwert des Mastholzes (linear), gemessen gegen den Sand auf einem Foto des Nutzers bei bedecktem Himmel


def mastfarbe(streifen):
    """Das Mastholz stammt von einem Foto in praller Sonne (zu hell, orange): Maserung behalten, Farbe auf MAST_FARBE"""
    import numpy as np
    s = streifen[..., :3]
    lin = np.where(s <= .04045, s / 12.92, ((s + .055) / 1.055) ** 2.4)
    hell = lin @ np.array((.2126, .7152, .0722))
    lin = np.array(MAST_FARBE) * (.7 * (hell / hell.mean())[..., None] + .3 * lin / lin.mean((0, 1)))
    streifen[..., :3] = np.clip(np.where(lin <= .0031308, lin * 12.92, 1.055 * np.maximum(lin, 1e-9) ** (1 / 2.4) - .055), 0, 1)


def wegweiser_bild():
    """Baut bilder/wegweiser_beidseitig.jpg: Von hinten zeigt der Pfeil zur anderen Seite, die Schrift soll aber lesbar bleiben.
    Darum je Schild: Brett mit weißem Rand gespiegelt, gespiegelte Schrift entfernt, Schrift richtig herum hineingesetzt."""
    import numpy as np
    ordner = os.path.join(os.environ["WAKEPORT_ROOT"], "tools", "strand", "bilder")
    im = bpy.data.images.load(os.path.join(ordner, "wegweiser.jpg"))
    a = np.array(im.pixels[:], dtype=np.float32).reshape(1024, 1024, 4)[::-1].copy()
    bpy.data.images.remove(im)
    v, u = np.mgrid[0:150, 0:1024].astype(np.float32)
    v, u = (v + 0.5) / 150, (u + 0.5) / 1024
    neu = np.ones((WEG_H, 1024, 4), np.float32)
    neu[752:] = a
    mastfarbe(neu[752 + 750:752 + 900])
    # Zeile: Spitze links, Schrift im Bild von..bis, auf der Rückseite von..bis
    for zeile, (links, a0, a1, b0, b1) in enumerate(((True, 0.195, 0.968, 0.045, 0.818), (False, 0.045, 0.930, 0.105, 0.960),
                                                    (False, 0.055, 0.905, 0.105, 0.955), (True, 0.105, 0.935, 0.055, 0.885),
                                                    (True, 0.085, 0.955, 0.035, 0.890))):
        q = a[150 * zeile:150 * (zeile + 1)]
        brett = q[:, ::-1].copy()
        hell = lambda x: x[..., :3].mean(axis=2)
        # Innenfläche ohne weißen Rand (gespiegelt: Spitze auf der anderen Seite)
        spitze = u if not links else 1 - u
        innen = (v > 0.1) & (v < 0.9) & (spitze > 0.05 + 0.22 * abs(v - 0.5)) & (spitze < 0.965)
        holz = np.median(hell(brett)[innen])
        schrift = innen & (hell(brett) > holz + 0.08)
        for _ in range(3):                                    # Rand der Buchstaben mitnehmen
            schrift = innen & (schrift | np.roll(schrift, 1, 0) | np.roll(schrift, -1, 0) | np.roll(schrift, 1, 1) | np.roll(schrift, -1, 1))
        for y in range(150):
            gut = np.flatnonzero(innen[y] & ~schrift[y])
            weg = np.flatnonzero(schrift[y])
            if len(gut) and len(weg):
                brett[y, weg] = brett[y, gut[(weg * 7) % len(gut)]]
        # Schrift samt Holz drumherum hineinsetzen, am Rand weich
        quelle = a0 + (u - b0) / (b1 - b0) * (a1 - a0)
        spalte = np.clip(quelle * 1024, 0, 1023).astype(int)
        teil = np.take_along_axis(q, spalte[..., None].repeat(4, 2), axis=1)
        sq = quelle if links else 1 - quelle                  # innerhalb des Bretts auch in der Vorlage
        rand = np.minimum.reduce([u - b0 + 0.01, b1 + 0.01 - u, (v - 0.1) * 0.15, (0.9 - v) * 0.15,
                                  spitze - 0.04 - 0.22 * abs(v - 0.5), sq - 0.04 - 0.22 * abs(v - 0.5)])
        k = np.clip(rand / 0.01, 0, 1)[..., None]
        neu[150 * zeile:150 * (zeile + 1)] = brett * (1 - k) + teil * k
    neu[750:752] = neu[749]
    neu[..., 3] = 1
    aus = bpy.data.images.new("weg", 1024, WEG_H)
    aus.pixels.foreach_set(neu[::-1].ravel())
    aus.filepath_raw = os.path.join(ordner, "wegweiser_beidseitig.jpg")
    aus.file_format = "JPEG"
    aus.save(quality=88)
    bpy.data.images.remove(aus)


def wegweiser(name, mat=None):
    """Rundholz mit fünf Pfeilen nach dem Foto des Nutzers (Dezember 2026); Schrift vorne = +y (zum Shop, Blick zum See: Terminals
    zeigen nach rechts), hinten dieselbe Schrift, auch lesbar. bilder/wegweiser_beidseitig.jpg (aus wegweiser_bild): fünf Rückseiten, dann fünf entzerrte Schilder (je 150 Zeilen von oben), Pfostenholz (150), graues Holz (124)."""
    n = Netz()
    f = foto("Schild_Wegweiser", "wegweiser_beidseitig.jpg")
    hoch, dick, r0, r1, top = 0.22, 0.016, 0.085, 0.078, 3.6
    teile, takt = 12, 1.58                                   # Pfostenholz wiederholt sich gespiegelt alle 1,58 m

    def ring(z):
        r = r0 + (r1 - r0) * max(z, 0) / top
        return [Vector((r * math.cos(math.tau * k / teile), r * math.sin(math.tau * k / teile), z)) for k in range(teile)]
    hoehen = [-0.5, 0.0, takt, 2 * takt, top]
    welle = lambda t: abs((t + 1) % 2 - 1)                   # hin und zurück, ohne Naht
    for a, b in zip(hoehen, hoehen[1:]):
        ra, rb = ring(a), ring(b)
        for k in range(teile):
            j = (k + 1) % teile
            va, vb = [0.127 + 0.137 * welle(q / teile * 2) for q in (k, k + 1)]
            ua, ub = 1 - welle(a / takt), 1 - welle(b / takt)
            n.flaeche([ra[k], ra[j], rb[j], rb[k]], f, [(ua, va), (ua, vb), (ub, vb), (ub, va)])
    n.flaeche(ring(top), f, [(0.3 + 0.05 * math.cos(math.tau * k / teile), 0.06 + 0.05 * math.sin(math.tau * k / teile)) for k in range(teile)])

    # Zeile im Bild, Höhe, Länge, Spitze links, Mitte neben dem Pfosten (nach rechts), Neigung (rechts hoch), Drehung (rechts weiter weg), Grad
    for zeile, z, l, links, mitte, neigung, dreh in ((0, 3.47, 1.05, True, -0.03, -5, 18), (1, 3.17, 0.80, False, 0.08, 0, 42),
                                                    (2, 2.83, 0.80, False, 0.02, 4, -12), (3, 2.54, 1.02, True, -0.02, 1.5, 0),
                                                    (4, 2.24, 0.86, True, -0.06, 3, -24)):
        k = 0.11 * l
        p = [(k, 0), (l, 0), (l, 1), (k, 1), (0, 0.5)] if links else [(0, 0), (l - k, 0), (l, 0.5), (l - k, 1), (0, 1)]
        uv = [(0.004 + 0.992 * a / l, 1 - (150 * (zeile + 1) - 3 - 144 * b) / 1024) for a, b in p]
        rr = r0 + (r1 - r0) * z / top
        # Schild im eigenen Raum: rechts, vorne, oben; von vorne (+y) gesehen liegt rechts bei -x
        lage = Matrix.Translation((0, 0, z)) @ Matrix.Rotation(math.radians(dreh), 4, "Z") @ Matrix.Translation((-mitte, rr - 0.008, 0)) \
            @ Matrix.Rotation(math.radians(neigung), 4, "Y")
        vorn = [lage @ Vector((-(a - l / 2), 2 * dick, (b - 0.5) * hoch)) for a, b in p]
        hint = [lage @ Vector((-(a - l / 2), 0, (b - 0.5) * hoch)) for a, b in p]
        n.flaeche(vorn, f, uv)
        # Rückseite: eigene Zeile oben im Bild (Umrechnung unten), Schrift läuft von hinten gesehen von links nach rechts
        n.flaeche(hint[::-1], f, [(0.004 + 0.992 * (1 - a / l), (WEG_H - (150 * (zeile + 1) - 3 - 144 * b)) / 1024) for a, b in p][::-1])
        for i in range(5):
            j = (i + 1) % 5
            lang = (hint[j] - hint[i]).length
            n.flaeche([vorn[j], vorn[i], hint[i], hint[j]], f, [(0.1 + lang * 0.7, 0.05), (0.1, 0.05), (0.1, 0.03), (0.1 + lang * 0.7, 0.03)])
    n.uv = [[(u, v * 1024 / WEG_H) for u, v in q] for q in n.uv]       # Vorlage liegt unten im höheren Bild
    me = n.fertig(name)
    for p in list(me.polygons)[:(len(hoehen) - 1) * teile]:
        p.use_smooth = True
    return me


# Objekt: (Sammlung, Name, Modell, x, y, Drehung in Grad)
def stehen(u_links, u_rechts):
    return [
        ("Neu_fahne", "flagge_lounge_1", "flagge_petrol", 28.0, 1.9, 8),
        ("Neu_fahne", "flagge_lounge_2", "flagge_liquid", 27.2, 1.6, -4),
        ("Neu_fahne", "flagge_lounge_3", "flagge_slingshot", 26.0, 1.15, 14),
        ("Neu_fahne", "flagge_huette_1", "flagge_nissan", 9.6, 1.3, 6),
        ("Neu_fahne", "flagge_huette_2", "flagge_liquid", 8.75, 2.3, -6),
        ("Neu_fahne", "flagge_huette_3", "flagge_slingshot", 8.75, 3.7, 12),
        ("Neu_fahne", "flagge_ufer", "flagge_tropfen", -2.7, 1.6, 20),
        ("Neu_fahne", "australien", "flagge_australien", 3.55, -11.9, -20),
        ("Neu_fahne", "wakeport_links", "flagge_wakeport", *u_links),
        ("Neu_fahne", "wakeport_rechts", "flagge_wakeport", *u_rechts),
        ("Neu_schild", "badenverboten", "schild_badenverboten", -3.55, -4.5, 70.9),
        ("Neu_schild", "wegweiser", "schild_wegweiser", 22.1, -25.2, -90),
    ]


def bauen(u_links, u_rechts):
    mat = druck()
    netze = {"flagge_liquid": feder("flagge_liquid", "liquid", mat), "flagge_slingshot": feder("flagge_slingshot", "slingshot", mat),
             "flagge_nissan": feder("flagge_nissan", "nissan", mat),
             "flagge_petrol": feder("flagge_petrol", None, farbe("Flagge_Petrol", (0.02, 0.13, 0.17))),
             "flagge_tropfen": tropfen("flagge_tropfen", farbe("Flagge_Dunkelrot", (0.19, 0.045, 0.04))),
             "flagge_australien": hiss("flagge_australien", "australien", 6.0, 1.8, 0.9, mat),
             "flagge_wakeport": hiss("flagge_wakeport", "wakeport", 7.3, 0.8, 2.9, mat),
             "schild_badenverboten": verbot("schild_badenverboten", mat), "schild_wegweiser": wegweiser("schild_wegweiser", mat)}
    root = bpy.data.collections["Strand_Objekte"]
    grund = [(o, o.matrix_world.inverted()) for o in bpy.data.collections["Gelaende"].objects if o.type == "MESH"]
    for samml, name, modell, x, y, dreh in stehen(u_links, u_rechts):
        col = bpy.data.collections.get(samml) or bpy.data.collections.new(samml)
        if col.name not in root.children:
            root.children.link(col)
        o = bpy.data.objects.get(name)
        if o is None:
            z = -99.0
            for g, inv in grund:
                ok, loc, _n, _i = g.ray_cast(inv @ Vector((x, y, 60)), (inv.to_3x3() @ Vector((0, 0, -1))).normalized())
                if ok:
                    z = max(z, (g.matrix_world @ loc).z)
            o = bpy.data.objects.new(name, netze[modell])
            o.location, o.rotation_euler = (x, y, z), (0, 0, math.radians(dreh))
            col.objects.link(o)
    print("FLAGGEN", {k: len(m.polygons) for k, m in netze.items()})


if "--" in sys.argv and sys.argv[sys.argv.index("--") + 1:][:1] == ["atlas"]:
    atlas(sys.argv[-1])
elif "--" in sys.argv and sys.argv[sys.argv.index("--") + 1:][:1] == ["wegweiser"]:
    wegweiser_bild()
elif "--" in sys.argv and sys.argv[sys.argv.index("--") + 1:][:1] == ["schildholz"]:
    schildholz()
