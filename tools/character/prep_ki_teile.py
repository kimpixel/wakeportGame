# KI-Teile (Rodin, fal.ai) fürs Spiel aufbereiten: ausrichten, skalieren, Dreiecke reduzieren, Texturen verkleinern.
#
# Aufruf (aus dem Projektordner):
#   blender -b --factory-startup --python tools/character/prep_ki_teile.py -- bindung
#
# Quellen: blender/ki_teile/bindung_rodin.glb (Rodin v2.5, Z oben, vorne = -Y, ca. ±1 m groß),
# dazu die Bildvorlagen (bindung.png, shirt.png, shorts.png).
#
# Bindung -> assets/board/boot_ki.glb: wie tools/board/build_boot.py: Z oben, +Y = Zehen, Ursprung = Unterkante
#          Sohle genau unter dem Knöchel (Schuhmitte BOOT_CENTER vor dem Knöchel), Länge wie der alte Schuh.
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

SRC = "blender/ki_teile/"
TRIS = {"bindung": 8000}   # alter Schuh 12.266 je Schuh
TEX = 512                     # Texturen (Farbe, ORM, Normalen) so groß
BOOT_LEN = 0.37               # alter Schuh 0,353 m (der Fuß der Figur braucht Platz)
BOOT_CENTER = 0.063           # Wakeboard.BOOT_CENTER
BOOT_SOLE = 0.04              # Sohle: bleibt unverändert
BOOT_PUFF = 0.18              # Schaft/Zunge so viel breiter (oben)
BOOT_PUFF_RISE = 0.08         # Übergang von der Sohle bis zur vollen Aufweitung


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def import_glb(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


def bounds(points):
    mn = Vector((min(p.x for p in points), min(p.y for p in points), min(p.z for p in points)))
    mx = Vector((max(p.x for p in points), max(p.y for p in points), max(p.z for p in points)))
    return mn, mx


def only_mesh(objs):
    mesh = [o for o in objs if o.type == "MESH"][0]
    mesh.data.transform(mesh.matrix_world)
    mesh.matrix_world = Matrix.Identity(4)
    mesh.parent = None
    return mesh


def lowpoly(obj, tris):
    """Dreiecke reduzieren (Collapse), Texturen auf TEX verkleinern. Rodin-UVs bleiben: unter ca. 8000 Dreiecken
    fasst Collapse zu viel über die Textur-Inseln hinweg zusammen (helle Streifen an Kanten), Neu-Backen half nicht."""
    now = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    if now > tris:
        bpy.context.view_layer.objects.active = obj
        mod = obj.modifiers.new("dec", "DECIMATE")
        mod.ratio = tris / now
        bpy.ops.object.modifier_apply(modifier=mod.name)
    for m in obj.data.materials:
        for n in m.node_tree.nodes:
            if n.type == "TEX_IMAGE" and n.image and max(n.image.size) > TEX:
                n.image.scale(TEX, TEX)
                n.image.pack()
    return obj


def export(obj, path):
    for o in list(bpy.data.objects):
        o.select_set(o == obj)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_yup=True,
                              export_image_format="JPEG", export_jpeg_quality=88)
    print("EXPORT", path, sum(len(p.vertices) - 2 for p in obj.data.polygons), "Dreiecke")


def prep_bindung():
    reset()
    obj = only_mesh(import_glb(SRC + "bindung_rodin.glb"))
    mn, mx = bounds([v.co for v in obj.data.vertices])
    s = BOOT_LEN / (mx.y - mn.y)
    # gleichmäßig skalieren (in die Höhe gezogen sah er gestreckt aus); Zehen von −Y nach +Y drehen, Sohle auf
    # z = 0, Schuhmitte BOOT_CENTER vor dem Ursprung (Knöchel)
    c = Vector(((mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5, mn.z))
    obj.data.transform(Matrix.Translation(Vector((0.0, BOOT_CENTER, 0.0))) @ Matrix.Rotation(3.14159265, 4, "Z")
                       @ Matrix.Scale(s, 4) @ Matrix.Translation(-c))
    # „angezogen“: die KI hat einen leeren Schuh gebaut (Zunge und Schaft eng). Über der Sohle quer zur Fußachse
    # aufweiten, nach oben mehr – als stecke ein Fuß drin. Die Sohle bleibt, wie sie ist.
    for v in obj.data.vertices:
        w = min(max((v.co.z - BOOT_SOLE) / BOOT_PUFF_RISE, 0.0), 1.0)
        w = w * w * (3.0 - 2.0 * w)
        v.co.x *= 1.0 + BOOT_PUFF * w
    print("BINDUNG Maßstab", round(s, 4), "Höhe", round((mx.z - mn.z) * s, 3))
    obj = lowpoly(obj, TRIS["bindung"])
    export(obj, "assets/board/boot_ki.glb")


prep_bindung()
