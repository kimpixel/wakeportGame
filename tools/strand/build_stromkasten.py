# Erzeugt die zwei großen Stromkästen rechts neben der Außenbar nach einem Luftfoto des Nutzers: "stromkasten_grau" (direkt neben der
# Bar, verwittert grau) und "stromkasten_hell" (weiß, etwas niedriger, runde Oberkante).
#
# Vorschau (aus dem Projektordner):
#   blender -b --factory-startup --python tools/strand/build_stromkasten.py -- BILD.png
# Im offenen Master: Text mit exec laden (__name__ nicht "__main__") und in_master() aufrufen. Steht ein Kasten schon, wird nur das
# Netz ersetzt.
#
# x = Breite, y = 0 Türseite, nach hinten -y, Ursprung am Boden vorne. Maße aus dem Foto geschätzt (Vergleich: Theke der Bar),
# Türen, Schlitze und Warnzeichen erfunden (auf dem Foto zu unscharf). Keine Texturen, keine Marken: das Spiel legt die Farben in
# die Eckpunkte (kein eigener Zeichenaufruf).
import math
import sys

import bpy
from mathutils import Vector

FARBEN = {"Kasten_Hell": (.60, .61, .58), "Kasten_Tuer": (.54, .55, .52), "Kasten_Grau": (.27, .265, .24), "Kasten_Grau_Tuer": (.235, .23, .208),
          "Kasten_Dunkel": (.09, .09, .09), "Kasten_Sockel": (.17, .17, .165), "Kasten_Gelb": (.85, .58, .02)}
# Modell: Breite, Tiefe, Höhe, Gehäuse, Tür, Rundung der Oberkante, x, y (Mitte der Türseite), Drehung
KAESTEN = {"stromkasten_grau": (1.90, .45, 1.90, "Kasten_Grau", "Kasten_Grau_Tuer", 0, 21.74, -43.98, 11.7),
           "stromkasten_hell": (1.80, .42, 1.55, "Kasten_Hell", "Kasten_Tuer", .09, 19.76, -44.36, 13.0)}


def build(name):
    b, tief, hoch, aussen, tuer, rund = KAESTEN[name][:6]
    v, f, m, mats = [], [], [], []

    def flaeche(p, nach, mat):
        p = [Vector(q) for q in p]
        if (p[1] - p[0]).cross(p[2] - p[1]).dot(Vector(nach)) < 0:
            p.reverse()
        if mat not in mats:
            mats.append(mat)
        n = len(v)
        v.extend(tuple(q) for q in p)
        f.append(tuple(range(n, n + len(p))))
        m.append(mats.index(mat))

    def kasten(x0, x1, y0, y1, z0, z1, mat, ohne=""):
        for i, (lo, hi) in enumerate(((x0, x1), (y0, y1), (z0, z1))):
            for s, w in ((-1, lo), (1, hi)):
                if "xyz"[i] + ("-" if s < 0 else "+") in ohne:
                    continue
                e = [(x0, x1), (y0, y1), (z0, z1)]
                e[i] = (w, w)
                j, k = [a for a in range(3) if a != i]
                p = []
                for a, c in ((0, 0), (1, 0), (1, 1), (0, 1)):
                    q = [w, w, w]
                    q[j], q[k] = e[j][a], e[k][c]
                    p.append(q)
                n = [0, 0, 0]
                n[i] = s
                flaeche(p, n, mat)

    x, sockel = b / 2, .12
    kasten(-x + .03, x - .03, -tief + .03, -.03, -.5, sockel, "Kasten_Sockel", "z+")
    if rund:                                                              # Querschnitt mit runden Kanten oben, längs durchgezogen
        prof = [(-x, sockel)]
        for cx, a0 in ((-x + rund, math.pi), (x - rund, math.pi / 2)):
            prof += [(cx + rund * math.cos(a0 - i * math.pi / 8), hoch - rund + rund * math.sin(a0 - i * math.pi / 8)) for i in range(5)]
        prof.append((x, sockel))
        for p, q in zip(prof, prof[1:]):
            flaeche([(p[0], 0, p[1]), (q[0], 0, q[1]), (q[0], -tief, q[1]), (p[0], -tief, p[1])], (p[1] - q[1], 0, q[0] - p[0]), aussen)
        flaeche([(p[0], 0, p[1]) for p in prof], (0, 1, 0), aussen)
        flaeche([(p[0], -tief, p[1]) for p in prof], (0, -1, 0), aussen)
    else:                                                                 # flaches Dach mit Überstand, Eckleisten
        kasten(-x, x, -tief, 0, sockel, hoch - .06, aussen, "z+z-")
        kasten(-x - .03, x + .03, -tief - .03, .05, hoch - .06, hoch, aussen)
        for s in (-1, 1):
            c = s * (x - .035)
            kasten(c - .04, c + .04, -.02, .025, sockel, hoch - .06, aussen, "z+z-y-")
    z0, z1, w = sockel + .06, hoch - .16, x - .10
    flaeche([(-w - .008, .003, z0 - .008), (w + .008, .003, z0 - .008), (w + .008, .003, z1 + .008), (-w - .008, .003, z1 + .008)], (0, 1, 0), "Kasten_Dunkel")
    vt = .02
    for k, (a, c) in enumerate(((-w, -.005), (.005, w))):
        kasten(a, c, .001, vt, z0, z1, tuer, "y-")
        for zb in (z0 + .08, z1 - .22):                                   # Lüftungsschlitze
            for i in range(5):
                z = zb + i * .032
                flaeche([(a + .16, vt + .002, z), (c - .16, vt + .002, z), (c - .16, vt + .002, z + .013), (a + .16, vt + .002, z + .013)], (0, 1, 0), "Kasten_Dunkel")
        aussenrand = a if k == 0 else c                                   # Scharniere
        for z in (z0 + .20, (z0 + z1) / 2, z1 - .20):
            kasten(aussenrand - .014, aussenrand + .014, .005, vt + .016, z - .05, z + .05, "Kasten_Sockel", "y-")
    zm = (z0 + z1) / 2
    kasten(.045, .085, vt, vt + .022, zm - .11, zm + .11, "Kasten_Dunkel", "y-")               # Schwenkhebel
    kasten(.054, .076, vt + .022, vt + .040, zm - .08, zm + .05, "Kasten_Sockel", "y-")
    cx, cz = -w / 2, zm + .22                                             # Warnzeichen: Dreieck mit Blitz
    for r, d, mat in ((.11, .003, "Kasten_Dunkel"), (.085, .005, "Kasten_Gelb")):
        flaeche([(cx + r * math.cos(t), vt + d, cz + r * math.sin(t)) for t in (math.pi / 2, math.pi * 7 / 6, math.pi * 11 / 6)], (0, 1, 0), mat)
    for blitz in (((.009, .050), (-.018, .003), (.003, .006)), ((-.006, .009), (.018, .009), (-.006, -.038))):
        flaeche([(cx + a, vt + .007, cz + c) for a, c in blitz], (0, 1, 0), "Kasten_Dunkel")
    me = bpy.data.meshes.new(name)
    me.from_pydata(v, [], f)
    for n in mats:
        mt = bpy.data.materials.get(n) or bpy.data.materials.new(n)
        mt.use_nodes = True
        p = next(k for k in mt.node_tree.nodes if k.type == "BSDF_PRINCIPLED")
        p.inputs["Base Color"].default_value = (*FARBEN[n], 1)
        p.inputs["Roughness"].default_value = .8
        mt.use_backface_culling = True
        me.materials.append(mt)
    me.polygons.foreach_set("material_index", m)
    me.validate()
    me.update()
    return me


def in_master():
    assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
    assert not any(len(w.modal_operators) for w in bpy.context.window_manager.windows)
    col = bpy.data.collections.get("Neu_stromkasten")
    if col is None:
        col = bpy.data.collections.new("Neu_stromkasten")
        bpy.data.collections["Strand_Objekte"].children.link(col)
    g = bpy.data.objects["Gelaende_Kern"]
    da = []
    for name in KAESTEN:
        me = build(name)
        o = bpy.data.objects.get(name)
        if o:
            alt = o.data
            o.data = me
            if alt.users == 0:
                bpy.data.meshes.remove(alt)
            me.name = name
        else:
            x, y, rot = KAESTEN[name][6:]
            o = bpy.data.objects.new(name, me)
            z = (g.matrix_world @ g.ray_cast(g.matrix_world.inverted() @ Vector((x, y, 50)), (0, 0, -1))[1]).z
            o.location, o.rotation_euler = (x, y, z), (0, 0, math.radians(rot))
            col.objects.link(o)
        da.append(o)
    bpy.context.view_layer.update()
    return da


if __name__ == "__main__":
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    sc = bpy.context.scene
    for name, x in zip(KAESTEN, (1.0, -1.0)):
        o = bpy.data.objects.new(name, build(name))
        o.location.x = x
        sc.collection.objects.link(o)
        print("KASTEN", name, sum(len(p.vertices) - 2 for p in o.data.polygons), "Dreiecke")
    s = bpy.data.objects.new("Sonne", bpy.data.lights.new("Sonne", "SUN"))
    s.data.energy, s.rotation_euler = 3, (math.radians(-45), 0, math.radians(-35))
    k = bpy.data.objects.new("Kamera", bpy.data.cameras.new("Kamera"))
    k.location = (-3.0, 5.6, 3.0)
    k.rotation_euler = (Vector((0, 0, .8)) - k.location).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(s)
    sc.collection.objects.link(k)
    sc.camera = k
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x, sc.render.resolution_y = 1000, 700
    sc.render.filepath = sys.argv[sys.argv.index("--") + 1]
    bpy.ops.render.render(write_still=True)
