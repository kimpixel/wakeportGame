# Legt die Pflanzen- und Stein-Vorlagen im offenen Blender-Master an (Collection _Vorlagen, gesetzt wird über die Leiste „Strand“).
# Netze und Texturen kommen aus dem Spiel (pflanzen_vorlagen.gd). WAKEPORT_ROOT = Projektordner, WAKEPORT_PFLANZEN = deren Ordner.
# Im Spiel zählen nur Art, Ort, Höhe und Drehung; Krone und Farbton wechseln dort je Pflanze etwas.
import json
import math
import os

import bpy
import numpy as np

QUELLE = os.environ["WAKEPORT_PFLANZEN"]
D = json.load(open(os.path.join(QUELLE, "pflanzen.json"), encoding="utf-8"))


def lin(c):
    return tuple((x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4) for x in c)


def bild(name, pfad):
    im = bpy.data.images.get(name)
    if im:
        bpy.data.images.remove(im)
    im = bpy.data.images.load(pfad)
    im.name = name
    im.pack()
    return im


def stoff(name, im=None):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    b, aus, ton = t.nodes.new("ShaderNodeBsdfPrincipled"), t.nodes.new("ShaderNodeOutputMaterial"), t.nodes.new("ShaderNodeVertexColor")
    ton.layer_name = "Ton"
    b.inputs["Roughness"].default_value = 0.9
    b.inputs["Specular IOR Level"].default_value = 0.1
    t.links.new(b.outputs[0], aus.inputs[0])
    if im is None:
        t.links.new(ton.outputs[0], b.inputs["Base Color"])
        return m
    x, mal, ab = t.nodes.new("ShaderNodeTexImage"), t.nodes.new("ShaderNodeVectorMath"), t.nodes.new("ShaderNodeMath")
    x.image, x.extension = im, "EXTEND"                         # sonst Striche über den Spitzen
    mal.operation = "MULTIPLY"
    ab.operation = "GREATER_THAN"
    ab.inputs[1].default_value = 0.4
    t.links.new(x.outputs["Color"], mal.inputs[0])
    t.links.new(ton.outputs[0], mal.inputs[1])
    t.links.new(mal.outputs[0], b.inputs["Base Color"])
    t.links.new(x.outputs["Alpha"], ab.inputs[0])
    t.links.new(ab.outputs[0], b.inputs["Alpha"])
    return m


HUELLE = stoff("Pflanze_Huelle")
LAUB = stoff("Pflanze_Laub", bild("Pflanze_Laub", os.path.join(QUELLE, "blatt.png")))
NADEL = stoff("Pflanze_Nadel", bild("Pflanze_Nadel", os.path.join(QUELLE, "nadel.png")))
SCHILF = stoff("Pflanze_Schilf", bild("Pflanze_Schilf", os.path.join(QUELLE, "schilf.png")))
SCHILF_BRAUN = stoff("Pflanze_Schilf_braun", bild("Pflanze_Schilf_braun", os.path.join(QUELLE, "schilf_braun.png")))
GRAS = stoff("Pflanze_Gras", bild("Pflanze_Gras", os.path.join(os.environ["WAKEPORT_ROOT"], "assets", "grass", "grassbushcc008.png")))


def stamm(r, h, farbe):
    n = 6
    v = [(q * math.cos(math.tau * i / n), q * math.sin(math.tau * i / n), z) for q, z in ((r, 0), (r * 0.7, h)) for i in range(n)]
    i = [k for a in range(n) for k in (a, (a + 1) % n, n + (a + 1) % n, a, n + (a + 1) % n, n + a)]
    return {"v": v, "uv": [(0, 0)] * (2 * n), "ao": [], "i": i}, (1, 1, 1), (0, 0, 0), HUELLE, farbe


def bauen(name, hoehe, teile):
    """teile: (Fläche, Maßstab, Verschiebung, Material, Farbton sRGB)"""
    v, f, uv, ton, mi, mats = [], [], [], [], [], []
    for fl, s, d, mat, farbe in teile:
        base = len(v)
        c = lin(farbe)
        v += [tuple(p[k] * s[k] + d[k] for k in range(3)) for p in fl["v"]]
        uv += fl["uv"]
        for k in range(len(fl["v"])):
            a = (0.3 + 0.85 * fl["ao"][k]) if fl["ao"] else 1.0
            ton.append((*[min(x * a, 1) for x in c], 1))
        if mat not in mats:
            mats.append(mat)
        for k in range(0, len(fl["i"]), 3):
            f.append(tuple(base + q for q in fl["i"][k:k + 3]))
            mi.append(mats.index(mat))
    me = bpy.data.meshes.new("Vorlage_" + name)
    me.from_pydata(v, [], f)
    ecke = np.empty(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", ecke)
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", np.array(uv, np.float32)[ecke].ravel())
    me.color_attributes.new("Ton", "FLOAT_COLOR", "POINT").data.foreach_set("color", np.array(ton, np.float32).ravel())
    for m in mats:
        me.materials.append(m)
    me.polygons.foreach_set("material_index", mi)
    me.update()
    ablegen(name, me, "pflanze")
    me["art"], me["hoehe"] = name, hoehe


def ablegen(name, me, art):
    lib = bpy.data.collections["_Vorlagen"]
    for o in [o for o in lib.objects if o.get("modell") == name]:
        alt = o.data
        # Schon gesetzte Stücke behalten ihren Platz. Einzeln zuweisen, nicht alt.user_remap(me): das lässt die
        # Materialliste der Objekte stehen.
        for x in [x for x in bpy.data.objects if x.data == alt]:
            x.data = me
        bpy.data.objects.remove(o)
        if alt.users == 0:
            bpy.data.meshes.remove(alt)
    me.name = "Vorlage_" + name
    o = bpy.data.objects.new("Vorlage_" + name, me)
    o["modell"], o["art"] = name, art
    lib.objects.link(o)


# Maße wie Terrain._add_tree / _add_shrub / _build_shore / _build_grass, mittlere Werte
def baum(name, h, netz, anteil, radius, farbe, rinde, blatt, stamm_bis):
    ch, cr = h * anteil, h * radius
    s, d = (cr, cr, ch), (0, 0, h - ch / 2)
    bauen(name, h, [(D[netz][0], s, d, blatt, [c * 0.6 for c in farbe]), (D[netz][1], s, d, blatt, [min(c * 1.15, 1) for c in farbe]),
                    stamm(0.12 + h * 0.009, h - ch / 2 + ch * stamm_bis, rinde)])


baum("laubbaum", 9.0, "laub", 0.78, 0.36, (0.30, 0.42, 0.18), (0.33, 0.31, 0.28), LAUB, 0.0)
baum("kiefer", 12.0, "kiefer", 0.56, 0.25, (0.17, 0.28, 0.14), (0.24, 0.2, 0.17), NADEL, 0.2)
h = 1.9
bauen("strauch", h, [(D["laub"][k], (h * 0.6, h * 0.6, h), (0, 0, h * 0.45), m, (0.27, 0.4, 0.17)) for k, m in ((0, LAUB), (1, LAUB))])


def dreh(fl, w):
    c, s = math.cos(w), math.sin(w)
    return {**fl, "v": [(x * c - y * s, x * s + y * c, z) for x, y, z in fl["v"]]}


h = 3.0         # Teile wie BUSH_PARTS in scripts/terrain.gd
bauen("busch", h, [(dreh(D["laub"][k], w), (r * h, r * h, hh * h), (math.cos(w) * d * h, math.sin(w) * d * h, m * h), mat, (0.48, 0.56, 0.17))
                   for w, d, m, r, hh in ((0.0, 0.0, 0.54, 0.48, 0.92), (0.4, 0.27, 0.32, 0.36, 0.66), (2.5, 0.27, 0.34, 0.36, 0.7), (4.6, 0.25, 0.3, 0.38, 0.62))
                   for k, mat in ((0, LAUB), (1, LAUB))])
bauen("schilf", 1.8, [(D["schilf"][0], (0.63, 0.63, 1.8), (0, 0, -0.03), SCHILF, (0.85, 0.85, 0.8))])
bauen("schilf_braun", 1.8, [(D["schilf"][0], (0.63, 0.63, 1.8), (0, 0, -0.03), SCHILF_BRAUN, (0.95, 0.93, 0.9))])
bauen("ufergras", 0.9, [(D["gras"][0], (1.17, 1.17, 0.9), (0, 0, -0.03), GRAS, (0.62, 0.66, 0.42))])
bauen("gras", 0.6, [(D["gras"][0], (1.05, 1.05, 0.6), (0, 0, -0.03), GRAS, (0.7, 0.74, 0.55))])
bpy.context.view_layer.update()
if not bpy.app.background:
    bpy.ops.ed.undo_push(message="Vorlagen")                   # sonst nimmt Strg+Z die Änderungen des Skripts mit zurück
print("VORLAGEN", [o.name for o in bpy.data.collections["_Vorlagen"].objects if o.get("art") == "pflanze"])
