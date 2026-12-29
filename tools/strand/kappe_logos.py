# Gestickte Logos für die klassische Kappe (kappe.py): acht erfundene Aufnäher, keine fremden Marken oder Namen.
# Schrift: Inter (OFL, liegt Blender bei), nur als Bild. Bild 1024 x 1024, 2 Spalten x 4 Zeilen, Logo 1 = oben links.
#   blender -b --factory-startup --python tools/strand/kappe_logos.py -- ORDNER   → logos_farbe.jpg, logos_relief.jpg
import math
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kappe import bild, weich  # noqa: E402

W, HO, BREIT = 512, 256, .098                            # Bildpunkte und Breite (m) je Aufnäher
SW, WE, NA, GE, RO, TU, BE, GR = (.025, .025, .03), (.93, .92, .88), (.03, .06, .13), (.93, .66, .15), (.70, .10, .08), (.10, .52, .55), (.80, .73, .58), (.07, .19, .12)
# Text: (Zeile, x, y, Höhe, Breite höchstens, schräg); Einheit = halbe Höhe des Aufnähers, x -2 … 2, y -1 … 1
LOGOS = (
    (SW, WE, WE, [("WAKE", 0, .24, .74, 3.1, .18), ("THE HACK", 0, -.48, .42, 2.5, .18)], None),
    (NA, WE, GE, [("WAKEPORT", 0, .22, .58, 3.2, 0), ("RAUNHEIM", 0, -.46, .40, 2.3, 0)], None),
    (WE, RO, SW, [("T2", -.98, -.02, 1.0, 1.1, .15), ("TERMINAL", .62, .20, .34, 1.7, .15), ("CREW", .62, -.34, .40, 1.3, .15)], None),
    (TU, WE, WE, [("RALEY", 0, .26, .66, 2.9, .18)], "wellen"),
    (GR, BE, BE, [("HEBLER", 0, .22, .64, 3.0, 0), ("CREW", 0, -.48, .38, 1.4, 0)], None),
    (SW, GE, GE, [("2 MAST CLUB", 0, -.44, .40, 2.9, 0)], "seil"),
    (RO, WE, WE, [("KICKER", 0, .20, .66, 3.0, .18), ("SIZE  L", 0, -.50, .36, 1.5, .18)], None),
    (BE, NA, NA, [("LAKE LIFE", 0, .28, .54, 3.1, .0)], "wellen"),
)


def bauen(D):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    ordner = os.path.join(bpy.utils.system_resource("DATAFILES"), "fonts")
    inter = bpy.data.fonts.load(os.path.join(ordner, "Inter.woff2"))
    m = bpy.data.materials.new("w")
    m.use_nodes = True
    m.node_tree.nodes.clear()
    e, a = m.node_tree.nodes.new("ShaderNodeEmission"), m.node_tree.nodes.new("ShaderNodeOutputMaterial")
    m.node_tree.links.new(e.outputs[0], a.inputs[0])
    for i, (_, _, _, texte, _) in enumerate(LOGOS):
        for t, x, y, h, br, sch in texte:
            c = bpy.data.curves.new(t, "FONT")
            c.body, c.font, c.align_x, c.offset, c.shear, c.space_character = t, inter, "LEFT", .030, sch, 1.06
            c.materials.append(m)
            o = bpy.data.objects.new(t, c)
            sc.collection.objects.link(o)
            bpy.context.view_layer.update()
            p = [q[:] for q in o.bound_box]
            x0, x1, y0, y1 = min(q[0] for q in p), max(q[0] for q in p), min(q[1] for q in p), max(q[1] for q in p)
            sy = h / (y1 - y0)
            sx = min(sy * 1.25, br / (x1 - x0))
            o.scale = (sx, sy, 1)
            o.location = ((i % 2) * 4 + 2 + x - (x0 + x1) / 2 * sx, 8 - (i // 2) * 2 - 1 + y - (y0 + y1) / 2 * sy, 0)
    k = bpy.data.objects.new("k", bpy.data.cameras.new("k"))
    sc.collection.objects.link(k)
    sc.camera = k
    k.data.type, k.data.ortho_scale, k.location = "ORTHO", 8, (4, 4, 5)
    sc.render.engine = "CYCLES"
    sc.cycles.samples, sc.cycles.use_denoising = 16, False
    sc.render.resolution_x = sc.render.resolution_y = 2 * W
    sc.view_settings.view_transform = "Raw"
    sc.render.filepath = D + "/_text.png"
    bpy.ops.render.render(write_still=True)
    b = bpy.data.images.load(D + "/_text.png")
    b.colorspace_settings.name = "Non-Color"
    v = np.empty(4 * W * 2 * W * 2, np.float32)
    b.pixels.foreach_get(v)
    text = v.reshape(2 * W, 2 * W, 4)[..., 0].astype(float)
    os.remove(D + "/_text.png")
    F, Hh = np.zeros((2 * W, 2 * W, 3)), np.zeros((2 * W, 2 * W))
    z = np.random.default_rng(3).standard_normal((HO, W))
    z = weich(z, 1.)
    z /= z.std()
    Y, X = np.mgrid[0:HO, 0:W]
    m1 = BREIT / W
    x, y = (X + .5) / HO * 2 - 2, (Y + .5) / HO * 2 - 1
    ecke = lambda g, r: np.hypot(np.maximum(np.abs(x) - (2 - g - r), 0), np.maximum(np.abs(y) - (1 - g - r), 0)) - r      # < 0 innen
    for i, (grund, schrift, rahmen, _, motiv) in enumerate(LOGOS):
        zy, zx = 2 * W - (i // 2 + 1) * HO, (i % 2) * W
        t = np.clip((weich(text[zy:zy + HO, zx:zx + W], 1.8) - .5) * 3 + .5, 0, 1)      # glättet auch feine Striche der Schrift
        if motiv == "wellen":
            for k in range(2):
                d = np.abs(y + .36 + .26 * k - .07 * np.sin(x * 7 + k * 1.6))
                t = np.maximum(t, np.clip((.055 - d) / .012, 0, 1) * (np.abs(x) < 1.45))
        if motiv == "seil":                              # zwei Masten, Seil, Fahrer am Seil
            dick = lambda d, r: np.clip((r - d) / .012, 0, 1)
            def linie(x0, y0, x1, y1, r):
                f = np.clip(((x - x0) * (x1 - x0) + (y - y0) * (y1 - y0)) / ((x1 - x0) ** 2 + (y1 - y0) ** 2), 0, 1)
                return dick(np.hypot(x - x0 - f * (x1 - x0), y - y0 - f * (y1 - y0)), r)
            for s in ((-1.3, -.08, -1.3, .68, .055), (1.3, -.08, 1.3, .68, .055), (-1.3, .62, 1.3, .62, .028), (.25, .60, -.12, .30, .022), (-.12, .30, -.24, .24, .035), (-.24, .30, -.32, .10, .05), (-.32, .10, -.18, -.02, .045), (-.46, -.07, -.04, -.03, .035)):
                t = np.maximum(t, linie(*s))
            t = np.maximum(t, dick(np.hypot(x + .21, y - .39), .06))
        ra = np.clip((.045 - np.abs(ecke(.045, .16) + .045)) / .012, 0, 1)
        kette = np.sin(np.arctan2(y, x / 1.9) * 260)
        fd = np.sin((X * .35 + Y) * math.tau / 3.6)       # Stickfäden
        puff = lambda q, r: np.sqrt(np.clip(weich(q, r) * 2 - .9, 0, 1)) * q       # gepolsterte Stickerei
        grundton = np.array(grund) * (1 + .10 * np.sin((X + Y) * math.tau / 5) + .025 * z)[..., None]
        schatten = np.clip(weich(np.maximum(t, ra), 5), 0, 1) * (1 - np.maximum(t, ra))
        C = grundton * (1 - .45 * schatten)[..., None]
        for q, farbe, muster in ((t, schrift, fd), (ra, rahmen, kette)):
            C = C * (1 - q[..., None]) + q[..., None] * np.array(farbe) * (1 + .07 * muster + .03 * z)[..., None]
        F[zy:zy + HO, zx:zx + W] = C
        Hh[zy:zy + HO, zx:zx + W] = .00006 * np.sin((X + Y) * math.tau / 5) + .0013 * puff(t, 5) + .00007 * t * fd + .0011 * puff(ra, 3) + .00008 * ra * kette
    gy, gx = np.gradient(weich(Hh, .7), m1)
    N = np.stack([-gx, -gy, np.ones_like(gx)], 2)
    bild(F, D + "/logos_farbe.jpg")
    bild(N / np.linalg.norm(N, axis=2, keepdims=True) * .5 + .5, D + "/logos_relief.jpg")


if __name__ == "__main__":
    bauen(sys.argv[sys.argv.index("--") + 1])
