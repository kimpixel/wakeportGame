# KI-Teile (Rodin, fal.ai) fürs Spiel aufbereiten: ausrichten, skalieren, Dreiecke reduzieren, Texturen verkleinern.
#
# Aufruf (aus dem Projektordner):
#   blender -b --factory-startup --python tools/character/prep_ki_teile.py -- [helm] [bindung] [--check PFAD]
#
# Quellen: blender/ki_teile/helm_rodin.glb, bindung_rodin.glb (Rodin v2.5, Z oben, vorne = -Y, ca. ±1 m groß),
# dazu die Bildvorlagen (helm.png, bindung.png, shirt.png, shorts.png).
#
# Helm  -> assets/characters/helmet_ki.glb: Ursprung = Kopf-Knochen von rider.glb, Achsen wie das Skelett in Ruhepose
#          (glTF: +Y oben, +Z vorne), passt also direkt an Rider._attach_node("head", …). Größe und Lage aus dem
#          Kopf des Fahrers (Scheitel, Breite, Mitte vorne/hinten); Kinnriemen unter den Ohrpolstern abgeschnitten.
# Bindung -> assets/board/boot_ki.glb: wie tools/board/build_boot.py: Z oben, +Y = Zehen, Ursprung = Unterkante
#          Sohle genau unter dem Knöchel (Schuhmitte BOOT_CENTER vor dem Knöchel), Länge wie der alte Schuh.
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

SRC = "blender/ki_teile/"
TRIS = {"helm": 4000, "bindung": 8000}   # alter Schuh 12.266 je Schuh
TEX = 512                     # Texturen (Farbe, ORM, Normalen) so groß
BOOT_LEN = 0.37               # alter Schuh 0,353 m (der Fuß der Figur braucht Platz)
BOOT_CENTER = 0.063           # Wakeboard.BOOT_CENTER
BOOT_SOLE = 0.04              # Sohle: bleibt unverändert
BOOT_PUFF = 0.18              # Schaft/Zunge so viel breiter (oben)
BOOT_PUFF_RISE = 0.08         # Übergang von der Sohle bis zur vollen Aufweitung
HELMET_GAP = 0.018            # Schale über dem Scheitel bzw. seitlich vom Kopf (Polster + Schale)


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


def head_info():
    """Kopf des Fahrers (rider.glb, Blender-Achsen): Knochen-Ursprung und Bereich der Kopf-Punkte (Haut + Haare)."""
    reset()
    objs = import_glb("assets/characters/rider.glb")
    arm = [o for o in objs if o.type == "ARMATURE"][0]
    origin = arm.matrix_world @ arm.data.bones["head"].head_local
    pts = []
    for o in objs:
        if o.type != "MESH" or not (o.name.endswith(".body") or "short02" in o.name):
            continue
        g = o.vertex_groups.get("head")
        if g is None:
            continue
        for v in o.data.vertices:
            for e in v.groups:
                if e.group == g.index and e.weight > 0.6:
                    pts.append(o.matrix_world @ v.co)
    mn, mx = bounds(pts)
    print("KOPF", tuple(round(c, 3) for c in origin), tuple(round(c, 3) for c in mn), tuple(round(c, 3) for c in mx))
    return origin, mn, mx


def prep_helm():
    origin, hmn, hmx = head_info()
    reset()
    obj = only_mesh(import_glb(SRC + "helm_rodin.glb"))
    # Kinnriemen weg: alles unterhalb der Ohrpolster (Rodin-Maße, Unterkante Polster bei z ≈ −0,42)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(v.co.z < -0.44 for v in f.verts)], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    mn, mx = bounds([v.co for v in obj.data.vertices])
    # Breite: Kopf + Polster/Schale beidseitig; Scheitel: Schale HELMET_GAP über dem höchsten Kopf-Punkt
    s = (hmx.x - hmn.x + 2.0 * HELMET_GAP + 0.012) / (mx.x - mn.x)
    top = Vector(((mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5, mx.z))
    want = Vector((0.0, (hmn.y + hmx.y) * 0.5 - 0.006, hmx.z + HELMET_GAP))
    obj.data.transform(Matrix.Translation(want) @ Matrix.Scale(s, 4) @ Matrix.Translation(-top))
    # Ursprung = Kopf-Knochen
    obj.data.transform(Matrix.Translation(-origin))
    print("HELM Maßstab", round(s, 4))
    obj = lowpoly(obj, TRIS["helm"])
    export(obj, "assets/characters/helmet_ki.glb")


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


args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["helm", "bindung"]
if "helm" in args:
    prep_helm()
if "bindung" in args:
    prep_bindung()
