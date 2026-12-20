"""Referenz-Szene für Blender aus dem glTF-Export des Spiels bauen.

Aufruf (oder einfach .\\tools\\export_reference.ps1):
  blender -b --factory-startup --python tools/import_reference.py -- EINGABE.glb AUSGABE.blend

- Oberste Gruppen des Exports (Gelaende, Wasser, Wald, Strand, Anlage_T1/T2, Bojen, Features_<ID>, Marker)
  werden Collections; die Features aller Setups liegen unter "Features", nur das erste ist sichtbar.
- Gelände bekommt das Luftbild (assets/geo/dop_wide.jpg außen, dop_core.jpg im Kern), Wald die Vertex-Farben.
- Die Datei wird bei jedem Lauf überschrieben (nicht im Git): eigene Modelle in einer eigenen .blend bauen
  und die Referenz dort per Datei > Verknüpfen (Link) als Collection hereinholen.
Koordinaten: 1 Einheit = 1 m, Ursprung = T2-Startmast, +Y entlang des T2-Seils, +X rechts davon, Z = Höhe über
dem Wasserspiegel (Spiel: x = X, y = Z, z = −Y).
"""
import os
import sys

import bpy

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if len(argv) < 2:
    raise SystemExit("Aufruf: blender -b --python import_reference.py -- EINGABE.glb AUSGABE.blend")
glb = os.path.abspath(argv[0])
out = os.path.abspath(argv[1])
root = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))

# leere Szene
for ob in list(bpy.data.objects):
    bpy.data.objects.remove(ob, do_unlink=True)
for col in list(bpy.data.collections):
    bpy.data.collections.remove(col)

bpy.ops.import_scene.gltf(filepath=glb)

scene = bpy.context.scene
scene.unit_settings.system = "METRIC"
master = scene.collection


def descendants(ob):
    out_list = [ob]
    for c in ob.children:
        out_list.extend(descendants(c))
    return out_list


def move_to(objs, col):
    for o in objs:
        for c in list(o.users_collection):
            c.objects.unlink(o)
        col.objects.link(o)


top = bpy.data.objects.get("Wakeport")
groups = list(top.children) if top else [o for o in bpy.data.objects if o.parent is None]
features_col = bpy.data.collections.new("Features")
master.children.link(features_col)
first_feature = None
for g in sorted(groups, key=lambda o: o.name):
    col = bpy.data.collections.new(g.name)
    if g.name.startswith("Features_"):
        features_col.children.link(col)
        if first_feature is None:
            first_feature = col
    else:
        master.children.link(col)
    move_to(descendants(g), col)
if top:
    move_to([top], master)

# nur ein Setup sichtbar (die anderen in der Outliner-Liste einschalten)
for lc in bpy.context.view_layer.layer_collection.children["Features"].children:
    lc.hide_viewport = lc.collection != first_feature
    lc.collection.hide_render = lc.collection != first_feature
if not features_col.children:      # ohne Features exportiert (--export-setups=none)
    bpy.data.collections.remove(features_col)



# ---------------------------------------------------------------- Materialien

def image_material(name, path):
    mat = bpy.data.materials.get(name)
    if mat is None:
        print("REFERENZ: Material fehlt:", name)
        return
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(path, check_existing=True)
    tex.extension = "EXTEND"
    tex.location = (bsdf.location.x - 350, bsdf.location.y)
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 1.0


image_material("Luftbild_Gesamt", os.path.join(root, "assets", "geo", "dop_wide.jpg"))
image_material("Luftbild_Kern", os.path.join(root, "assets", "geo", "dop_core.jpg"))

wald = bpy.data.materials.get("Wald")
if wald:
    nt = wald.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    if not bsdf.inputs["Base Color"].is_linked:
        ca = nt.nodes.new("ShaderNodeVertexColor")
        ca.location = (bsdf.location.x - 300, bsdf.location.y)
        nt.links.new(ca.outputs["Color"], bsdf.inputs["Base Color"])

wasser = bpy.data.materials.get("Wasser")
if wasser and hasattr(wasser, "surface_render_method"):
    wasser.surface_render_method = "BLENDED"

# ---------------------------------------------------------------- Ansicht

for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type == "VIEW_3D":
            for space in area.spaces:
                if space.type == "VIEW_3D":
                    space.clip_start = 0.05
                    space.clip_end = 5000.0
                    space.shading.type = "MATERIAL"
                    # gestrichelte Linien Kind -> Eltern (Gruppen-Empties am Ursprung) ausblenden
                    space.overlay.show_relationship_lines = False

bpy.ops.wm.save_as_mainfile(filepath=out, relative_remap=True)
n_obj = len(bpy.data.objects)
n_tri = sum(len(o.data.polygons) for o in bpy.data.objects if o.type == "MESH")
print(f"REFERENZ gespeichert: {out} ({n_obj} Objekte, {n_tri} Flächen)")
