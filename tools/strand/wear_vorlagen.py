# Legt Bretter, Helme und Westen des Spiels als Vorlagen im offenen Blender-Master an (Collection _Vorlagen), gesetzt wird über die
# Leiste „Strand“ oder durch Kopieren. Netze und Muster kommen aus dem Spiel (wear_vorlagen.gd). WAKEPORT_WEAR = deren Ordner.
# Nur Ansicht: das Spiel stellt an die Stelle sein eigenes Modell (Beach._boards_and_helmets), übernommen wird nur die Lage.
import json
import os

import bpy
import numpy as np

QUELLE = os.environ["WAKEPORT_WEAR"]
FELD = 1.6                                            # wie FIELD in wear_vorlagen.gd
WESTE = .66                                           # wie VEST_FIELD, Breite = zwei Drittel
ART = {"brett": "wakeboard", "helm": "helm", "weste": "weste"}


def stoff(name, farbe=None, bild=None):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    b, aus = t.nodes.new("ShaderNodeBsdfPrincipled"), t.nodes.new("ShaderNodeOutputMaterial")
    b.inputs["Roughness"].default_value = .5
    t.links.new(b.outputs[0], aus.inputs[0])
    if bild:
        alt = bpy.data.images.get(name)
        if alt:
            bpy.data.images.remove(alt)
        im = bpy.data.images.load(bild)
        im.name = name
        im.pack()
        x = t.nodes.new("ShaderNodeTexImage")
        x.image = im
        t.links.new(x.outputs["Color"], b.inputs["Base Color"])
    else:
        lin = [c / 12.92 if c <= .04045 else ((c + .055) / 1.055) ** 2.4 for c in farbe]
        b.inputs["Base Color"].default_value = (*lin, 1)
        m.diffuse_color = (*lin, 1)
    return m


def farbstoff(c):
    return stoff("Wear_%02x%02x%02x" % tuple(round(x * 255) for x in c), c)


def bauen(name, art, teile):
    seiten = teile.pop() if "links" in teile[-1] else None
    v, f, mi, mats = [], [], [], []
    fotos = {s: stoff("Wear_%s_%s" % (name, s), bild=os.path.join(QUELLE, "%s_%s.png" % (name, s)))
             for s in {"wakeboard": ("oben", "unten"), "weste": ("vorn", "hinten")}.get(art, ())}

    def nr(m):
        if m not in mats:
            mats.append(m)
        return mats.index(m)

    for t in teile:
        p, tri = np.array(t["v"]), np.array(t["i"]).reshape(-1, 3)[:, (0, 2, 1)]
        if t["art"] == "farbe":
            k = np.full(len(tri), nr(farbstoff(t["farbe"])))
        elif t["art"] == "schale":                    # Helm: links/rechts geteilt, +x = links
            k = np.where(p[tri][:, :, 0].mean(1) > 0, nr(farbstoff(seiten["links"])), nr(farbstoff(seiten["rechts"])))
        else:                                         # Muster fotografiert: Brett von oben/unten, Weste von vorn/hinten
            n = np.cross(p[tri[:, 1]] - p[tri[:, 0]], p[tri[:, 2]] - p[tri[:, 0]])
            n = -n[:, 1] if t["art"] == "weste" else n[:, 2]
            o, u = (nr(fotos[s]) for s in (("vorn", "hinten") if t["art"] == "weste" else ("oben", "unten")))
            k = np.where(n >= 0, o, u)
        f += (tri + len(v)).tolist()
        v += t["v"]
        mi += k.tolist()
    me = bpy.data.meshes.new("Vorlage_" + name)
    me.from_pydata(v, [], f)
    for m in mats:
        me.materials.append(m)
    me.polygons.foreach_set("material_index", mi)
    unten = np.array([m.name.endswith(("_unten", "_hinten")) for m in mats])[np.repeat(mi, 3)]
    ecke = np.empty(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", ecke)
    q = np.array(v)[ecke]
    if art == "weste":
        uv = np.stack([np.where(unten, -1, 1) * q[:, 0] / (WESTE / 1.5) + .5, q[:, 2] / WESTE], 1)
    else:
        uv = np.stack([np.where(unten, -1, 1) * q[:, 0] / (FELD / 3) + .5, q[:, 1] / FELD + .5], 1)
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", uv.astype(np.float32).ravel())
    me.update()
    me["modell"], me["hash"] = name, "spiel"          # hash zählt hier nicht: das Netz geht nicht ins Spiel
    me["unten"] = float(np.array(v)[:, 2].min())
    lib = bpy.data.collections["_Vorlagen"]
    for o in [o for o in lib.objects if o.get("modell") == name]:
        alt = o.data
        for x in [x for x in bpy.data.objects if x.data == alt]:      # schon gesetzte Stücke behalten ihren Platz
            x.data = me
        bpy.data.objects.remove(o)
        bpy.data.meshes.remove(alt)
    me.name = "Vorlage_" + name
    o = bpy.data.objects.new("Vorlage_" + name, me)
    o["modell"], o["art"] = name, art
    lib.objects.link(o)


for name, teile in json.load(open(os.path.join(QUELLE, "wear.json"), encoding="utf-8")).items():
    bauen(name, ART[name.split("_")[0]], teile)
bpy.context.view_layer.update()
if not bpy.app.background:
    bpy.ops.ed.undo_push(message="Vorlagen Bretter, Helme, Westen")
print("WEAR", [o.name for o in bpy.data.collections["_Vorlagen"].objects if o.get("art") in ART.values()])
