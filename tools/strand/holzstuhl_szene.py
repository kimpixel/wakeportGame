# Holzstühle am Strand aufstellen: Blender-Szene zum Verschieben von Hand und Positionen -> holzstuhl.json.
#
# Szene neu bauen (Kopie der Referenz-Szene, das Original bleibt unberührt; aus dem Projektordner):
#   blender -b C:/projecte/wakeportGame/blender/referenz/referenz_szene.blend --python tools/strand/holzstuhl_szene.py -- neu
#   -> blender/referenz/holzstuhl_platzieren.blend (nicht im Git). ACHTUNG: überschreibt von Hand verschobene Stühle.
# Von Hand: Stuhl in der Sammlung „Holzstuehle“ mit G (X/Y) verschieben, mit R Z drehen, mit Alt+D kopieren. Er hängt am Boden:
#   die Einschränkung „Boden“ (Shrinkwrap) setzt ihn auf das Gelände und neigt ihn mit dem Hang, auch bei Kopien.
# Positionen schreiben: in der Szene im Text-Editor das Skript „Positionen_speichern“ ausführen (▶), oder
#   blender -b blender/referenz/holzstuhl_platzieren.blend --python tools/strand/holzstuhl_szene.py -- json
import json
import math
import os
import sys

import bpy

COL = "Holzstuehle"
GROUND = "Gelaende_Kern"

# Startaufstellung nach Fotos. Spielkoordinaten x/z, rot in Grad um Y (0 = Blick nach −z, zum See-Endmast).
# Shop-Reihe: u/w in Hauskoordinaten des Shops (siehe AUFTRAG.md).
SHOP = [
    ("Holztisch", -4.45, -6.0, 80, "shop2.png, links vor dem Shop; Lage ca. 1,5 m genau, neben die Pagodenzelte gerückt"),
    ("Stuhl", -3.40, -6.0, 78, "shop2.png, links der Palme; Lage ca. 1,5 m genau, neben die Pagodenzelte gerückt"),
    ("Stuhl", -2.40, -6.0, 76, "shop.png/shop2.png, links der Palme; Lage ca. 1,5 m genau, neben die Pagodenzelte gerückt"),
    ("Stuhl_HelleFront", 1.85, -7.5, 72, "shop.png/shop2.png, neue helle Frontbohle; Lage auf ca. 1 m"),
    ("Bank_4", 3.55, -7.5, 76, "shop.png/shop2.png; Lage auf ca. 1 m"),
    ("Stuhl", 5.15, -7.6, 79, "shop.png/shop2.png; Lage auf ca. 1 m"),
]
STRAND = [
    ("Bank_3", 15.2, 21.1, 60, "shop2.png, an der Palme; Lage auf ca. 1 m"),
    ("Bank_2", 13.7, 24.1, 66, "shop2.png/stühle.png/grillhütte.png; Lage auf ca. 1 m"),
    ("Bank_2", 18.5, 25.7, 60, "shop2.png, beim Schirm; Lage auf ca. 1,5 m"),
    ("Stuhl", 17.97, 26.72, 60, "shop2.png, neben der Bank beim Schirm; Lage auf ca. 1,5 m"),
    ("Holztisch", 10.6, 2.9, 14, "t2-mast-von-hinten.png, Reihe am Seil-Geländer; geschätzt"),
    ("Stuhl", 11.65, 2.8, 8, "t2-mast-von-hinten.png, Reihe am Seil-Geländer; geschätzt"),
    ("Stuhl", 12.75, 2.9, 4, "t2-mast-von-hinten.png, Reihe am Seil-Geländer; geschätzt"),
    ("Bank_2", 14.6, 3.0, 6, "t2-mast-von-hinten.png, Reihe am Seil-Geländer; geschätzt"),
]


def layout():
    s, c = math.sin(math.radians(14)), math.cos(math.radians(14))
    return [(m, 29.36 - u * s + w * c, 20.16 + u * c + w * s, r, n) for m, u, w, r, n in SHOP] + STRAND


def stick(ob, ground):
    """Am Boden hängen: Höhe und Neigung kommen vom Gelände, x/y und Drehung um Z bleiben frei."""
    c = ob.constraints.new("SHRINKWRAP")
    c.name = "Boden"
    c.target = ground
    c.shrinkwrap_type = "PROJECT"
    c.project_axis = "NEG_Z"
    c.project_axis_space = "WORLD"
    c.use_project_opposite = True
    c.wrap_mode = "ON_SURFACE"
    c.use_track_normal = True
    c.track_axis = "TRACK_Z"


def write_json(path):
    items = []
    for ob in sorted(bpy.data.collections[COL].objects, key=lambda o: o.name):
        if ob.type != "MESH":
            continue
        # Mitlaufende Kopien heißen Bank_2.001 …; das Modell steht im Netz
        items.append({"model": ob.data.name.split(".")[0], "x": round(ob.location.x, 2), "z": round(-ob.location.y, 2),
                      "rot": round(math.degrees(ob.rotation_euler.z) % 360, 1), "scale": round(ob.scale.x, 3),
                      "note": ob.get("note", "von Hand gesetzt")})
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write('{"items": [\n' + ",\n".join("  " + json.dumps(i, ensure_ascii=False) for i in items) + "\n]}\n")
    print("POSITIONEN", len(items), path)


def build(root):
    # Nur behalten, was beim Aufstellen hilft
    keep = {"Gelaende", "Google", "Strand", "Shop_Neu", "Schuppen_Neu", "Lounge_T1_Neu", "Anlage_T1", "Anlage_T2", "Wasser", "Marker"}
    for ob in list(bpy.data.objects):
        if not any(c.name in keep for c in ob.users_collection) or ob.name == "Gelaende_Gesamt":
            bpy.data.objects.remove(ob)
    ground = bpy.data.objects[GROUND]
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(root, "assets/buildings/strand/holzstuhl.glb"))
    models = {}
    for ob in set(bpy.data.objects) - before:
        name = ob.name
        ob.data.name = name
        models[name] = ob.data
        bpy.data.objects.remove(ob)
    col = bpy.data.collections.new(COL)
    spare = bpy.data.collections.new("Holzstuehle_Vorlagen")
    for c in (col, spare):
        bpy.context.scene.collection.children.link(c)

    def put(target, model, x, z, rot, note):
        ob = bpy.data.objects.new(model, models[model])
        target.objects.link(ob)
        ob.rotation_mode = "XYZ"
        ob.location = (x, -z, ground_z(ground, x, -z))
        ob.rotation_euler.z = math.radians(rot)
        ob["note"] = note
        stick(ob, ground)

    for m, x, z, r, n in layout():
        put(col, m, x, z, r, n)
    # Helle Ausführung mit Stützen: nur als Vorlage zum Kopieren, wird nicht mit gespeichert
    put(spare, "Stuhl_Hell_Stuetzen", 8.0, 8.0, 0, "Vorlage")

    out = os.path.join(root, "assets/buildings/strand/holzstuhl.json").replace("\\", "/")
    txt = bpy.data.texts.new("Positionen_speichern")
    src = open(os.path.abspath(__file__), encoding="utf-8").read()
    txt.write(src.split("def build(root)")[0] + '\nwrite_json("%s")\n' % out)
    path = os.path.join(root, "blender/referenz/holzstuhl_platzieren.blend")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.file.pack_all()
    bpy.data.orphans_purge(do_recursive=True)
    bpy.ops.wm.save_as_mainfile(filepath=path, compress=True, copy=False)
    write_json(out)


def ground_z(ground, x, y):
    inv = ground.matrix_world.inverted()
    from mathutils import Vector
    hit, loc, _n, _i = ground.ray_cast(inv @ Vector((x, y, 100)), inv.to_3x3() @ Vector((0, 0, -1)))
    return (ground.matrix_world @ loc).z if hit else 0.0


if __name__ == "__main__" and "--" in sys.argv:
    ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    if sys.argv[-1] == "neu":
        build(ROOT)
    elif sys.argv[-1] == "json":
        write_json(os.path.join(ROOT, "assets/buildings/strand/holzstuhl.json"))
