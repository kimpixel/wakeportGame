# Erzeugt das Ende des Geländes hinter den Pipi-Boxen nach Foto des Nutzers: zweiflügeliges Gittertor mit zwei Notausgang-Bannern,
# dunkler Sichtschutzzaun am Weg (Felder 2,5 m) und blaue Fässer.
#
# Vorschau (aus dem Projektordner):
#   blender -b --factory-startup --python tools/strand/build_tor.py -- VORSCHAU-PRÄFIX
# Im offenen Master: Text mit exec laden (__name__ nicht "__main__", __file__ gesetzt) und in_master() aufrufen. Was schon steht,
# behält seine Lage, nur das Netz wird ersetzt.
#
# Modelle (x = nach rechts, y = nach hinten, Front = -y, Ursprung am Boden): gelaendetor (Mitte zwischen den Flügeln), sichtzaun
# (linker Pfosten; steigt nicht mit dem Gelände), fass_blau (Mitte). Maße und Lage aus dem Foto zurückgerechnet.
# Material "Halme_Tor" (Banner, zwischen den Rändern lose) bewegt der Wind (BeachProps._build_bar), UV-Ebene "Wind" = (0, Biegsamkeit).
import importlib.util
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

_s = importlib.util.spec_from_file_location("aussenbar_helfer", os.path.join(os.path.dirname(os.path.abspath(__file__)), "build_aussenbar.py"))
H = importlib.util.module_from_spec(_s)
_s.loader.exec_module(H)

UP, VORN = Vector((0, 0, 1)), Vector((0, -1, 0))
TW, TH = 1024, 544
H.TW, H.TH = TW, TH
H.REIHEN = {}
H.BILDER = {"zaun": (0, 0, 512, 512), "banner": (512, 0, 1024, 480)}
H.FARBEN = {"anthrazit": (.17, .19, .21), "gitter": (.20, .22, .24), "zink": (.55, .58, .60), "beton": (.55, .54, .51), "blau": (.03, .36, .70), "blau_h": (.06, .44, .78),
            "blau_d": (.02, .25, .52), "weiss": (.85, .86, .85), "schwarz": (.05, .05, .055)}
H.PAL = list(H.FARBEN)
TIEF = -.7
FLUEGEL, HOCH = 2.25, 1.90                                 # ein Torflügel


def bild():
    img = np.ones((TH, TW, 4), np.float32)
    rng = np.random.default_rng(5)
    # Sichtschutzstreifen, durch das Gitter geflochten: 10 Reihen, die Bögen jede zweite Reihe versetzt
    n = 512
    y, x = np.mgrid[0:n, 0:n] + .5
    r = y * 10 / n
    reihe = np.floor(r).astype(int)
    v = r - reihe
    u = (x / n * 10 + .5 * (reihe % 2)) % 1
    ton = rng.uniform(.93, 1.06, 10)[reihe]
    bogen = np.sin(np.pi * u)                              # Mitte des Bogens steht vor
    h = (.80 + .28 * bogen ** .6) * ton
    rand = np.minimum(v, 1 - v) * n / 10
    h *= .45 + .55 * np.clip((rand - 1.5 * (1 - bogen)) / 2.2, 0, 1)
    h *= 1 + .12 * np.clip(1 - np.abs(v - .10) * 14, 0, 1)
    px = u * n / 10
    for s in (2.0, 7.5):                                   # Drähte vor dem Streifen
        d = np.minimum(np.abs(px - s), np.abs(px - n / 10 + s))
        h = np.where(d < 1.0, 1.28, np.where(d < 2.4, h * .55, h))
    img[:n, :n, :3] = np.clip(h[..., None] * np.array((.215, .235, .265)), 0, 1)
    # Banner: weißes Feld auf Grün, laufender Mensch (Rettungszeichen)
    W, HH = 512, 480
    y, x = np.mgrid[0:HH, 0:W] + .5
    X, Y = x / W * 278, y / HH * 262
    gruen, weiss = np.array((.10, .58, .40)), np.array((.90, .91, .89))

    def deck(d):
        return np.clip(.5 - d * 1.8, 0, 1)[..., None]

    def kapsel(a, b, ra, rb):
        dx, dy = b[0] - a[0], b[1] - a[1]
        t = np.clip(((X - a[0]) * dx + (Y - a[1]) * dy) / (dx * dx + dy * dy), 0, 1)
        return np.hypot(X - a[0] - t * dx, Y - a[1] - t * dy) - (ra + (rb - ra) * t)

    c = np.broadcast_to(gruen, (HH, W, 3)).copy()
    feld = np.maximum(np.maximum(74 - X, X - 232), 24 - Y)
    c += (weiss - c) * deck(feld)
    mann = np.hypot(X - 176, Y - 62) - 19
    for a, b, ra, rb in (((150, 104), (140, 142), 17, 14), ((106, 95), (160, 96), 7, 9), ((106, 95), (92, 122), 7, 6), ((165, 98), (190, 126), 8, 7), ((190, 126), (229, 127), 7, 7),
                         ((143, 145), (190, 224), 12, 9), ((138, 145), (124, 184), 12, 10), ((124, 187), (52, 192), 9, 8)):
        mann = np.minimum(mann, kapsel(a, b, ra, rb))
    c += (weiss - c) * deck(mann - 3.5) * (X < 74)[..., None]
    c += (gruen - c) * deck(mann)
    c += (gruen - c) * deck(np.maximum(np.maximum(238 - Y, Y - 252), np.abs(X - 178 + (Y - 245)) - 16))
    rand = np.minimum(np.minimum(X, 278 - X), np.minimum(Y, 262 - Y))
    c += (weiss * .95 - c) * deck(rand - 3)
    falten = np.sin(X * .055 + Y * .021 + 1.3 * np.sin(Y * .03)) * .035 + np.sin(X * .021 - Y * .05) * .03
    img[:HH, 512:, :3] = np.clip(c * (1 + falten[..., None]), 0, 1)
    for ex in (6, 139, 272):                               # Ösen
        for ey in (6, 256):
            o = np.hypot(X - ex, Y - ey)
            img[:HH, 512:, :3][o < 2.6] = (.35, .36, .36)
    for i, k in enumerate(H.PAL):
        img[TH - 16:, i * H.PX:(i + 1) * H.PX, :3] = H.FARBEN[k]
    im = bpy.data.images.get("Tor") or bpy.data.images.new("Tor", TW, TH)
    im.pixels.foreach_set(img[::-1].astype(np.float32).ravel())
    im.update()
    im.pack()
    return im


def quader(n, x0, x1, y0, y1, z0, z1, tex, ohne=""):
    n.balken((x0, (y0 + y1) / 2, (z0 + z1) / 2), (x1, (y0 + y1) / 2, (z0 + z1) / 2), y1 - y0, z1 - z0, tex, UP, ohne)


def gitter(n, x0, x1, z0, z1, y=0.0):
    """Doppelstabmatte: senkrechte Stäbe alle 5 cm, waagrechte Doppelstäbe alle 20 cm; dünne Dreikante"""
    r = .0032
    ecken = [Vector((math.cos(a), math.sin(a), 0)) * r * 1.3 for a in (math.pi / 6, math.pi * 5 / 6, math.pi * 1.5)]
    k = round((x1 - x0) / .05)
    for i in range(1, k):
        m = Vector((x0 + (x1 - x0) * i / k, y, 0))
        for a, b in ((0, 1), (1, 2), (2, 0)):
            p, q = ecken[a], ecken[b]
            n.flaeche([m + p + UP * z0, m + q + UP * z0, m + q + UP * z1, m + p + UP * z1], p + q, "gitter")
    k = round((z1 - z0) / .20)
    for i in range(k + 1):
        z = z0 + (z1 - z0) * i / k
        for s in (-1, 1):
            quader(n, x0, x1, y + s * .008 - r, y + s * .008 + r, z - r, z + r, "gitter", "e")


def banner(n, x, z):
    """1,70 × 1,50 m vor dem Gitter, außen angebunden, in der Mitte lose"""
    b, h, y, nx, nz = 1.70, 1.50, -.045, 8, 6
    H.BILDER["stueck"] = (0, 0, 1, 1)
    f = lambda i, j: math.sin(math.pi * i / nx) * math.sin(math.pi * j / nz)
    x0, y0, x1, y1 = 512, 0, 1024, 480
    for i in range(nx):
        for j in range(nz):
            H.BILDER["stueck"] = (x0 + 512 * i / nx - 1, y0 + 480 * (nz - 1 - j) / nz - 1, x0 + 512 * (i + 1) / nx + 1, y0 + 480 * (nz - j) / nz + 1)
            q = [(x + b * a / nx, y - .025 * f(a, c), z + h * c / nz) for a, c in ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))]
            n.flaeche(q, VORN, "stueck", (1, 0, 0), 1, [(0, .10 * f(a, c)) for a, c in ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))])
    for a in (0, b / 2, b):                                # Kabelbinder
        for c in (0, h):
            quader(n, x + a - .004, x + a + .004, y, 0, z + c - .004, z + c + .004, "schwarz")


def gelaendetor(n):
    b = FLUEGEL
    for s in (-1, 1):
        x = s * (b + .07)
        quader(n, x - .045, x + .045, -.045, .045, TIEF, 2.02, "anthrazit")
        a0, a1 = sorted((s * .02, s * b))
        z0, z1 = .07, HOCH
        quader(n, a0, a1, -.02, .02, z0, z0 + .05, "anthrazit")
        quader(n, a0, a1, -.02, .02, z1 - .05, z1, "anthrazit")
        for c in (a0, a1 - .05):
            quader(n, c, c + .05, -.02, .02, z0 + .05, z1 - .05, "anthrazit", "ou")
        gitter(n, a0 + .05, a1 - .05, z0 + .05, z1 - .05)
        for z in (.35, 1.60):                              # Angeln
            quader(n, min(s * b, x), max(s * b, x), -.03, .0, z - .03, z + .03, "zink")
        banner(n, a0 + .24, .13)
    quader(n, -.10, .09, -.035, .035, .92, 1.10, "anthrazit")                                      # Schlosskasten, Drücker
    quader(n, -.13, -.02, -.075, -.055, 1.03, 1.05, "zink")
    quader(n, -.04, -.02, -.06, .0, 1.03, 1.05, "zink")
    quader(n, -.12, .12, -.10, .10, -.30, .045, "beton")
    # links geht die Matte noch ein Feld weiter in den Hang
    x = -b - .11
    gitter(n, x - 2.4, x, .05, 1.85)
    quader(n, x - 2.46, x - 2.40, -.03, .03, TIEF, 1.95, "anthrazit")


def sichtzaun(n):
    for x in (0, 2.5):
        quader(n, x - .03, x + .03, -.0, .05, TIEF, 2.0, "anthrazit")
    for y, s in ((-.015, -1), (-.002, 1)):
        n.flaeche([(0, y, .04), (2.5, y, .04), (2.5, y, 1.92), (0, y, 1.92)], (0, s, 0), "zaun", (1, 0, 0))
    n.flaeche([(0, -.015, 1.92), (2.5, -.015, 1.92), (2.5, -.002, 1.92), (0, -.002, 1.92)], UP, "anthrazit")
    for i in range(51):                                    # Drahtenden stehen oben über
        x = .02 + i * 2.46 / 50
        n.flaeche([(x - .003, -.009, 1.91), (x + .003, -.009, 1.91), (x + .003, -.009, 1.96), (x - .003, -.009, 1.96)], VORN, "gitter")
        n.flaeche([(x - .003, -.008, 1.91), (x + .003, -.008, 1.91), (x + .003, -.008, 1.96), (x - .003, -.008, 1.96)], -VORN, "gitter")


def fass_blau(n):
    """220-l-Kunststofffass"""
    m = (0, 0)
    z = [(.00, .262, "blau_d"), (.03, .285, "blau"), (.28, .290, "blau"), (.30, .300, "blau_h"), (.33, .300, "blau_h"), (.35, .290, "blau"), (.57, .290, "blau"), (.59, .300, "blau_h"),
         (.62, .300, "blau_h"), (.64, .290, "blau"), (.84, .286, "blau"), (.865, .262, "blau_d"), (.88, .262, "blau_h"), (.885, .290, "blau_h"), (.92, .290, "blau_h")]
    for (a, r0, _), (c, r1, tex) in zip(z, z[1:]):
        n.prisma(m, r0, r1, a, c, tex, 20)
    n.prisma(m, .290, .262, .92, .921, "blau_h", 20)
    n.prisma(m, .262, .262, .90, .9205, "blau_d", 20, "blau", .02)
    for x in (-.17, .17):                                  # Spundlöcher
        n.prisma((x, 0), .040, .036, .90, .922, "blau_h", 10, "blau_d")


# Modell -> Bauweise, Plätze (x, y, Drehung in Grad) in Blender
MODELLE = {"gelaendetor": (gelaendetor, [(7.25, -64.55, 148.4)]),
           "sichtzaun": (sichtzaun, [(5.22, -63.30, 100.8), (4.75, -60.84, 100.8), (4.28, -58.38, 100.8)]),
           "fass_blau": (fass_blau, [(5.35, -57.25, 20), (5.32, -56.55, 75)])}


def netz(name, im):
    n = H.Netz()
    MODELLE[name][0](n)
    me = bpy.data.meshes.new(name)
    me.from_pydata(n.v, [], n.f)
    me.materials.append(H.material("Tor", im))
    me.materials[0].use_backface_culling = True
    if max(n.mat):
        me.materials.append(H.material("Halme_Tor", im))
    me.polygons.foreach_set("material_index", n.mat)
    for uv, daten in (("UVMap", n.uv), ("Wind", n.wind)):
        if uv == "Wind" and not max(n.mat):
            continue
        me.uv_layers.new(name=uv).data.foreach_set("uv", np.array(daten, np.float32).ravel())
    me.uv_layers.active_index = 0
    if name == "fass_blau":                                # rundum glatt, Kanten scharf
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.0005)
        for f in bm.faces:
            f.smooth = True
        for e in bm.edges:
            e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(0) < math.radians(30)
        bm.to_mesh(me)
        bm.free()
    me.validate()
    me.update()
    return me


def in_master():
    assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
    assert not any(len(w.modal_operators) for w in bpy.context.window_manager.windows)
    im = bild()
    col = bpy.data.collections.get("Neu_tor")
    if col is None:
        col = bpy.data.collections.new("Neu_tor")
        bpy.data.collections["Strand_Objekte"].children.link(col)
    g = bpy.data.objects["Gelaende_Kern"]
    for name, (_, plaetze) in MODELLE.items():
        me = netz(name, im)
        da = [o for o in col.objects if o.name.split(".")[0] == name]
        if da:
            for o in da:
                o.data = me
            continue
        for x, y, dreh in plaetze:
            o = bpy.data.objects.new(name, me)
            col.objects.link(o)
            hit = g.ray_cast(g.matrix_world.inverted() @ Vector((x, y, 50)), (0, 0, -1))[1]
            o.location = (x, y, (g.matrix_world @ hit).z)
            o.rotation_euler = (0, 0, math.radians(dreh))
    bpy.context.view_layer.update()
    return list(col.objects)


if __name__ == "__main__":
    pre = sys.argv[sys.argv.index("--") + 1]
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    sc = bpy.context.scene
    im = bild()
    x = 0
    for name, orte in (("gelaendetor", [(0, 0, 0)]), ("sichtzaun", [(2.33, 0, -78), (2.85, -2.45, -78)]), ("fass_blau", [(2.35, -4.3, 0), (2.4, -5.0, 40)])):
        me = netz(name, im)
        print("TOR", name, sum(len(p.vertices) - 2 for p in me.polygons), "Dreiecke")
        for p in orte:
            o = bpy.data.objects.new(name, me)
            o.location, o.rotation_euler = (p[0], p[1], 0), (0, 0, math.radians(p[2]))
            sc.collection.objects.link(o)
    s = bpy.data.objects.new("Sonne", bpy.data.lights.new("Sonne", "SUN"))
    s.data.energy, s.rotation_euler = 2.4, (math.radians(42), 0, math.radians(-30))
    sc.collection.objects.link(s)
    sc.world = sc.world or bpy.data.worlds.new("Welt")
    sc.world.use_nodes = True
    hg = next(k for k in sc.world.node_tree.nodes if k.type == "BACKGROUND")
    hg.inputs[0].default_value, hg.inputs[1].default_value = (.72, .80, .92, 1), .9
    kam = bpy.data.objects.new("Kamera", bpy.data.cameras.new("Kamera"))
    sc.collection.objects.link(kam)
    sc.camera = kam
    sc.view_settings.view_transform = "Standard"
    ort, ziel = Vector((-1.2, -8.5, 1.8)), Vector((.6, 0, .9))
    kam.location, kam.rotation_euler, kam.data.lens = ort, (ziel - ort).to_track_quat("-Z", "Y").to_euler(), 32
    sc.render.resolution_x, sc.render.resolution_y = 1400, 700
    sc.render.filepath = f"{pre}.png"
    bpy.ops.render.render(write_still=True)
