# Erzeugt den Flechtzaun (Lamellen-Sichtschutz) links neben dem Partyzelt, nach einem Foto des Nutzers: ein Feld mit einem Pfosten.
#
# Vorschau (aus dem Projektordner):
#   blender -b --factory-startup --python tools/strand/build_flechtzaun.py -- BILD.png
# Im offenen Master: Text mit exec laden (__name__ nicht "__main__") und in_master() aufrufen. Steht der Zaun schon, wird nur das Netz
# ersetzt, sonst kommt er in die Lücke zwischen Zelt und Lagercontainer.
#
# x = entlang des Zauns (0 = Pfosten am Zelt), +y = Strandseite, Ursprung am Boden. Breite aus der Lücke, Höhe geschätzt (Foto).
import math
import sys

import bpy
import numpy as np
from mathutils import Vector

BREIT, HOCH, UNTEN = 0.89, 1.95, .06
PFOSTEN, P_HOCH = .09, 2.25
TIEF = -.4
LATTEN = 21
STREIFEN = 8                  # Holzstreifen im Bild


def bild():
    rng = np.random.default_rng(7)
    w, h = 256, 128
    img = np.ones((h, w, 4), np.float32)
    s = h // STREIFEN
    for k in range(STREIFEN):
        lang = np.repeat(np.repeat(rng.random((s // 2, w // 16)), 2, 0), 16, 1)
        lang = (lang + np.roll(lang, 5, 1) + np.roll(lang, 10, 1)) / 3
        val = rng.uniform(.82, 1.12) * (1 + (lang - .5) * .40 + (rng.random((s, w)) - .5) * .07)
        val[[0, -1]] *= .72                                     # Kanten
        for c, a in enumerate((.50, .425, .345)):
            img[k * s:(k + 1) * s, :, c] = np.clip(val * a, 0, 1)
    im = bpy.data.images.get("Flechtzaun") or bpy.data.images.new("Flechtzaun", w, h)
    im.pixels.foreach_set(img.ravel())
    im.update()
    im.pack()
    return im


def build():
    v, f, uv = [], [], []

    def streifen(k, a, b):
        return a, (k % STREIFEN + .06 + .88 * b) / STREIFEN

    def viereck(p, u):
        n = len(v)
        v.extend(tuple(q) for q in p)
        f.append((n, n + 1, n + 2, n + 3))
        uv.extend(u)

    def balken(x0, x1, y0, y1, z0, z1, k):
        """Kantholz, Maserung entlang der längsten Seite"""
        lo, hi = Vector((x0, y0, z0)), Vector((x1, y1, z1))
        lang = max(range(3), key=lambda i: hi[i] - lo[i])
        for achse in range(3):
            a, b = [i for i in range(3) if i != achse]
            if b == lang:
                a, b = b, a
            for seite in (0, 1):
                p, u = [], []
                for s, t in ((0, 0), (1, 0), (1, 1), (0, 1)):
                    q = Vector((0, 0, 0))
                    q[achse] = (lo, hi)[seite][achse]
                    q[a], q[b] = (lo, hi)[s][a], (lo, hi)[t][b]
                    p.append(q)
                    u.append(streifen(k + seite, s * (hi[a] - lo[a]) / 1.5, t))
                n = (p[1] - p[0]).cross(p[2] - p[1])
                if (n[achse] > 0) != (seite == 1):
                    p, u = p[::-1], u[::-1]
                viereck(p, u)

    d = PFOSTEN / 2
    balken(0, PFOSTEN, -d, d, TIEF, P_HOCH, 1)
    x0, x1, r = PFOSTEN + .01, BREIT, .045
    z0, z1 = UNTEN, UNTEN + HOCH - .06
    balken(x0, x0 + r, -.022, .022, z0, z1, 3)
    balken(x1 - r, x1, -.022, .022, z0, z1, 4)
    balken(x0 + r, x1 - r, -.022, .022, z1 - r, z1, 5)
    balken(x0 + r, x1 - r, -.022, .022, z0, z0 + r, 6)
    ix0, ix1, iz0, iz1 = x0 + r, x1 - r, z0 + r, z1 - r
    felder = 3                                                  # zwei senkrechte Leisten, darum geflochten
    for i in range(1, felder):
        x = ix0 + (ix1 - ix0) * i / felder
        balken(x - .012, x + .012, -.008, .008, iz0, iz1, i)
    seg, hh = felder * 4, (iz1 - iz0) / LATTEN
    for k in range(LATTEN):
        z = iz0 + k * hh
        s = 1 if k % 2 else -1
        for seite in (1, -1):                                   # dünne Latte: Vorder- und Rückseite
            for i in range(seg):
                p, u = [], []
                for j, t in ((i, 0), (i + 1, 0), (i + 1, 1), (i, 1)):
                    x = ix0 + (ix1 - ix0) * j / seg
                    y = s * .016 * math.cos(math.pi * felder * j / seg) * (0 if j in (0, seg) else 1) + seite * .003
                    p.append((x, y, z + .004 + t * (hh - .006)))
                    u.append(streifen(k * 3, j / seg, t))
                if seite > 0:
                    p, u = p[::-1], u[::-1]
                viereck(p, u)
    me = bpy.data.meshes.new("flechtzaun")
    me.from_pydata(v, [], f)
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", np.array(uv, np.float32).ravel())
    m = bpy.data.materials.get("Flechtzaun_Holz") or bpy.data.materials.new("Flechtzaun_Holz")
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    aus, p, n = (t.nodes.new(k) for k in ("ShaderNodeOutputMaterial", "ShaderNodeBsdfPrincipled", "ShaderNodeTexImage"))
    n.image = bild()
    p.inputs["Roughness"].default_value = .9
    t.links.new(n.outputs[0], p.inputs["Base Color"])
    t.links.new(p.outputs[0], aus.inputs[0])
    m.use_backface_culling = True
    me.materials.append(m)
    me.validate()
    me.update()
    return me


def in_master():
    assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
    assert not any(len(w.modal_operators) for w in bpy.context.window_manager.windows)
    ob = bpy.data.objects.get("flechtzaun")
    me = build()
    if ob:
        alt = ob.data
        ob.data = me
        if alt.users == 0:
            bpy.data.meshes.remove(alt)
        me.name = "flechtzaun"
        return ob
    col = bpy.data.collections.get("Neu_flechtzaun")
    if col is None:
        col = bpy.data.collections.new("Neu_flechtzaun")
        bpy.data.collections["Strand_Objekte"].children.link(col)
    ob = bpy.data.objects.new("flechtzaun", me)
    col.objects.link(ob)
    zelt = bpy.data.objects["partyzelt"].matrix_world
    p = zelt @ Vector((5.10, 2.8, 0))                           # von der Zeltecke zur Ecke des Lagercontainers
    g = bpy.data.objects["Gelaende_Kern"]
    inv = g.matrix_world.inverted()
    p.z = (g.matrix_world @ g.ray_cast(inv @ Vector((p.x, p.y, 50)), (0, 0, -1))[1]).z
    ob.location = p
    ob.rotation_euler = (0, 0, zelt.to_euler().z)
    bpy.context.view_layer.update()
    return ob


if __name__ == "__main__":
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    sc = bpy.context.scene
    ob = bpy.data.objects.new("flechtzaun", build())
    sc.collection.objects.link(ob)
    print("ZAUN", sum(len(p.vertices) - 2 for p in ob.data.polygons), "Dreiecke")
    s = bpy.data.objects.new("Sonne", bpy.data.lights.new("Sonne", "SUN"))
    s.data.energy, s.rotation_euler = 3, (math.radians(-45), 0, math.radians(-35))
    k = bpy.data.objects.new("Kamera", bpy.data.cameras.new("Kamera"))
    k.location = (-.3, 4.2, 1.5)
    k.rotation_euler = (Vector((.7, 0, 1.1)) - k.location).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(s)
    sc.collection.objects.link(k)
    sc.camera = k
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x, sc.render.resolution_y = 700, 700
    sc.render.filepath = sys.argv[sys.argv.index("--") + 1]
    bpy.ops.render.render(write_still=True)
