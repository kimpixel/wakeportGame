# Erzeugt den Picknicktisch (Tisch mit zwei festen Bänken) vom Strand an Terminal 2 als .glb.
# Blender per Skript, keine fremden Assets. Vorlage: drei Fotos des Nutzers (graublaue Bretter, dunkler, nach unten
# abgeschrägter Rahmen, Füße aus breitem, zu offenen Trapezen gebogenem Flachstahl).
#
# Aufruf (aus dem Projektordner):
#   blender -b --factory-startup --python tools/strand/build_picknicktisch.py -- assets/buildings/strand/picknicktisch.glb [vorschau-präfix]
#
# Blender: Z oben, X = lange Seite, Vorderseite (eine Bank) nach +Y (im Spiel −Z). Ursprung = Boden, Tischmitte.
# Maße aus den Fotos zurückgerechnet (Kamera an die Bildpunkte angepasst); Maßstab = Tischhöhe 0,75 m (angenommen).
import math
import sys

import bpy
import numpy as np
from mathutils import Vector

L = 1.95                      # Länge von Tisch und Bänken
TABLE_W, TABLE_H = 0.90, 0.75
BENCH_W, BENCH_H = 0.30, 0.44
BENCH_Y = 0.76                # Mitte der Bank
BOARD = 0.022                 # Brettdicke
GAP = 0.007                   # Fuge zwischen den Brettern
FRAME = 0.045                 # Höhe des dunklen Rahmens unter den Brettern
BEVEL = 0.03                  # so weit läuft er unten nach innen
STEEL_W, STEEL_T = 0.18, 0.012
LEG_END = 0.22                # Tischende bis Fuß
FOOT_IN, FOOT_OUT = 0.35, 0.72
ARM_TOP = 0.23                # Oberkante des Tischbeins (quer)
SKIRT = 0.08                  # Fußplatte reicht so tief in den Sand (Hang)
TEX = 256
ROWS = 8                      # Texturstreifen: 0-5 Bretter, 6 Brettkante, 7 dunkler Stahl/Rahmen
EDGE, DARK = 6, 7


def make_material():
    rng = np.random.default_rng(5)
    img = np.ones((TEX, TEX, 4), dtype=np.float32)
    sh = TEX // ROWS

    def smooth(cx, cy):
        """Weiches Rauschen, waagrecht kachelbar."""
        g = rng.random((cy + 1, cx))
        x, y = np.arange(TEX) * cx / TEX, np.arange(sh) * cy / sh
        x0, y0 = x.astype(int), y.astype(int)
        fx, fy = x - x0, (y - y0)[:, None]
        a = g[y0][:, x0] * (1 - fx) + g[y0][:, (x0 + 1) % cx] * fx
        b = g[y0 + 1][:, x0] * (1 - fx) + g[y0 + 1][:, (x0 + 1) % cx] * fx
        return a * (1 - fy) + b * fy

    for r in range(ROWS):
        if r < EDGE:
            val = 1 + (smooth(20, sh - 1) - 0.5) * 0.16 + (smooth(6, 3) - 0.5) * 0.12 + rng.uniform(-0.03, 0.03)
            col = (0.415, 0.440, 0.475)
        elif r == EDGE:
            val, col = 1 + (smooth(16, 8) - 0.5) * 0.12, (0.47, 0.47, 0.47)
        else:
            val, col = 1 + (smooth(8, 4) - 0.5) * 0.14, (0.125, 0.13, 0.145)
        for c in range(3):
            img[r * sh:(r + 1) * sh, :, c] = np.clip(col[c] * val, 0, 1)
    im = bpy.data.images.new("Picknicktisch", TEX, TEX)
    im.pixels.foreach_set(img.ravel())
    im.update()
    im.pack()
    m = bpy.data.materials.new("Picknicktisch")
    m.use_nodes = True
    m.use_backface_culling = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    tex = m.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = im
    m.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.75
    return m


class Mesh:
    def __init__(self):
        self.v, self.f, self.uv = [], [], []
        self.n = 0

    def quad(self, pts, out, row, along=None):
        """Viereck mit Außenrichtung out; Textur läuft längs along (Standard: erste Kante)."""
        pts = [Vector(p) for p in pts]
        if (pts[1] - pts[0]).cross(pts[2] - pts[1]).dot(Vector(out)) < 0:
            pts.reverse()
        a = Vector(along).normalized() if along else (pts[1] - pts[0]).normalized()
        b = (pts[1] - pts[0]).cross(pts[2] - pts[1]).normalized().cross(a)
        us, vs = [p.dot(a) / 2.0 for p in pts], [p.dot(b) for p in pts]
        lo, span = min(vs), max(max(vs) - min(vs), 1e-6)
        i = len(self.v)
        self.v += [tuple(p) for p in pts]
        self.f.append((i, i + 1, i + 2, i + 3))
        self.uv += [(u + self.n * 0.37, (row + 0.06 + 0.88 * (v - lo) / span) / ROWS) for u, v in zip(us, vs)]

    def slab(self, y0, y1, top, boards):
        """Platte: einzelne Bretter mit Fugen, darunter der dunkle, unten eingezogene Rahmen."""
        X = (1, 0, 0)
        w = (y1 - y0 - GAP * (boards - 1)) / boards
        x = L / 2
        z = top - BOARD
        for i in range(boards):
            a = y0 + i * (w + GAP)
            b = a + w
            self.quad([(-x, a, top), (x, a, top), (x, b, top), (-x, b, top)], (0, 0, 1), self.n % EDGE, X)
            self.n += 1
            for s in (-1, 1):
                self.quad([(s * x, a, z), (s * x, b, z), (s * x, b, top), (s * x, a, top)], (s, 0, 0), EDGE)
            for yy, s, outer in ((a, -1, i == 0), (b, 1, i == boards - 1)):
                self.quad([(-x, yy, z), (x, yy, z), (x, yy, top), (-x, yy, top)], (0, s, 0), EDGE if outer else DARK, X)
        c = BEVEL
        lo = z - FRAME
        self.quad([(-x, y0, z), (x, y0, z), (x, y1, z), (-x, y1, z)], (0, 0, 1), DARK)       # sichtbar in den Fugen
        self.quad([(-x + c, y0 + c, lo), (x - c, y0 + c, lo), (x - c, y1 - c, lo), (-x + c, y1 - c, lo)], (0, 0, -1), DARK)
        for s in (-1, 1):
            self.quad([(s * x, y0, z), (s * x, y1, z), (s * (x - c), y1 - c, lo), (s * (x - c), y0 + c, lo)], (s, 0, -0.3), DARK)
        for yy, s in ((y0, -1), (y1, 1)):
            self.quad([(-x, yy, z), (x, yy, z), (x - c, yy - s * c, lo), (-x + c, yy - s * c, lo)], (0, s, -0.3), DARK)

    def leg(self, sx, sy):
        """Gebogener Flachstahl: Tischplatte -> Fußplatte -> Bank."""
        x0, x1 = sorted((sx * (L / 2 - LEG_END), sx * (L / 2 - LEG_END - STEEL_W)))
        t = STEEL_T
        zt, zb = TABLE_H - BOARD - FRAME, BENCH_H - BOARD - FRAME
        # Innenseite (in der Öffnung des Trapezes) und Außenseite, von der Tischplatte zur Bank
        inner = [(ARM_TOP + t, zt), (FOOT_IN + t, t), (FOOT_OUT - t, t), (BENCH_Y - t, zb)]
        outer = [(ARM_TOP, zt), (FOOT_IN, -SKIRT), (FOOT_OUT, -SKIRT), (BENCH_Y, zb)]
        mid = Vector((0, (FOOT_IN + FOOT_OUT) / 2, 0.3))
        p = lambda q, x: (x, sy * q[0], q[1])
        for i in range(3):
            for line, sgn in ((inner, 1), (outer, -1)):
                if line is outer and i == 1:
                    continue          # Unterseite steckt im Sand
                a, b = line[i], line[i + 1]
                c = Vector((0, (a[0] + b[0]) / 2, (a[1] + b[1]) / 2))
                e = Vector((0, b[1] - a[1], -(b[0] - a[0])))
                if e.dot(mid - c) * sgn < 0:
                    e = -e
                self.quad([p(a, x0), p(b, x0), p(b, x1), p(a, x1)], (0, sy * e.y, e.z), DARK)
            for x, s in ((x0, -1), (x1, 1)):
                self.quad([p(inner[i], x), p(inner[i + 1], x), p(outer[i + 1], x), p(outer[i], x)], (s, 0, 0), DARK)


def build(out_path, preview=None):
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    m = Mesh()
    m.slab(-TABLE_W / 2, TABLE_W / 2, TABLE_H, 4)
    for s in (-1, 1):
        m.slab(s * BENCH_Y - BENCH_W / 2, s * BENCH_Y + BENCH_W / 2, BENCH_H, 2)
        for sx in (-1, 1):
            m.leg(sx, s)
    me = bpy.data.meshes.new("picknicktisch")
    me.from_pydata(m.v, [], m.f)
    layer = me.uv_layers.new(name="UVMap")
    for i, uv in enumerate(m.uv):
        layer.data[i].uv = uv
    me.materials.append(make_material())
    ob = bpy.data.objects.new("picknicktisch", me)
    bpy.context.scene.collection.objects.link(ob)
    ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=out_path, export_format="GLB", export_yup=True, use_selection=True,
                              export_image_format="JPEG", export_jpeg_quality=88)
    print("TISCH dreiecke", sum(len(p.vertices) - 2 for p in me.polygons), "masse", [round(d, 3) for d in ob.dimensions])
    if preview:
        render_previews(preview, ob)


def render_previews(prefix, ob):
    """Nur zur Selbstkontrolle: gleiche Kameras wie die Fotos 1 und 3 (zurückgerechnet)."""
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.eevee.taa_render_samples = 16
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.75, 0.82, 0.9, 1)
    bg.inputs[1].default_value = 0.8
    sc.world = w
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 1.5
    sun.rotation_euler = (math.radians(35), math.radians(20), 0)
    sc.collection.objects.link(sun)
    me = bpy.data.meshes.new("sand")
    me.from_pydata([(-30, -30, 0), (30, -30, 0), (30, 30, 0), (-30, 30, 0)], [], [(0, 1, 2, 3)])
    sm = bpy.data.materials.new("sand")
    sm.use_nodes = True
    next(n for n in sm.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (0.5, 0.38, 0.26, 1)
    me.materials.append(sm)
    sc.collection.objects.link(bpy.data.objects.new("sand", me))
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    others = [bpy.data.objects.new("t%d" % i, ob.data) for i in range(2)]
    for o in others:
        sc.collection.objects.link(o)

    def shot(name, size, f, pitch, h, places):
        for o, (x, y, r) in zip([ob] + others, places + [(0, -50, 0)] * 3):
            o.location, o.rotation_euler = (x, y, 0), (0, 0, r)
        sc.render.resolution_x, sc.render.resolution_y = size
        cam.data.sensor_width = 36
        cam.data.lens = f / size[0] * 36
        cam.location = (0, 0, h)
        cam.rotation_euler = (math.pi / 2 + pitch, 0, 0)
        sc.render.filepath = f"{prefix}_{name}.png"
        bpy.ops.render.render(write_still=True)

    q = math.pi / 2
    shot("foto1", (1370, 816), 1882, -0.272, 1.45, [(0.886, 3.833, q - 0.507), (-1.526, 5.099, q - 0.473)])
    shot("foto3", (667, 319), 794, -0.195, 1.66, [(0.347, 4.877, 0.629), (-1.315, 6.858, 0.698), (1.88, 2.77, 0.629)])
    shot("unten", (900, 600), 900, 0.12, 0.25, [(0, 3.0, 0.5)])


if __name__ == "__main__" and "--" in sys.argv:
    argv = sys.argv[sys.argv.index("--") + 1:]
    build(argv[0], argv[1] if len(argv) > 1 else None)
