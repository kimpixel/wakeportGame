# Exportiert Shop, Schuppen und T1-Lounge aus blender/modelle/shop_container.blend nach
# assets/buildings/strand_gebaeude.glb (Spielkoordinaten 1:1). In Blender ausführen, z. B. per Blender MCP:
# exec(open(r"tools/export_buildings.py", encoding="utf-8").read())
import os
import bpy, bmesh, numpy as np
from mathutils import Vector

OUT = os.environ.get("WAKEPORT_OUT", r"C:\projecte\wakeportGame\assets\buildings\strand_gebaeude.glb")
GROUPS = {"Shop": "Shop_Neu", "Schuppen": "Schuppen_Neu", "Lounge_T1": "Lounge_T1_Neu"}
MAPPED = {"Shop_Holz_verwittert", "Holz_verwittert_braun"}     # Mapping-Node: UV × (1/4, 1/2)


def lin(c): return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
def srgb(c): return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(np.clip(c, 0, None), 1 / 2.4) - 0.055)


def small_copy(name, src, tint=None, size=(2048, 1024)):
    im = bpy.data.images.get(name)
    if im: bpy.data.images.remove(im)
    W, H = src.size
    a = np.empty(W * H * 4, np.float32); src.pixels.foreach_get(a); a = a.reshape(H, W, 4)
    # 2×2-Mittel (in linearen Farben)
    fx, fy = W // size[0], H // size[1]
    l = lin(a[:, :, :3]).reshape(size[1], fy, size[0], fx, 3).mean(axis=(1, 3))
    if tint is not None:
        l = l * np.array(tint, np.float32)
    rgb = np.clip(srgb(l), 0, 1)
    out = np.concatenate([rgb, np.ones((size[1], size[0], 1), np.float32)], axis=2).astype(np.float32)
    im = bpy.data.images.new(name, size[0], size[1])
    im.pixels.foreach_set(out.ravel()); im.update(); im.pack()
    return im


def export_mat(name, image):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True; nt = m.node_tree; nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial"); b = nt.nodes.new("ShaderNodeBsdfPrincipled"); t = nt.nodes.new("ShaderNodeTexImage")
    t.image = image; b.inputs["Roughness"].default_value = 0.92
    nt.links.new(t.outputs["Color"], b.inputs["Base Color"]); nt.links.new(b.outputs["BSDF"], out.inputs["Surface"])
    return m


def run():
    # Die alten Holz-Materialien mit Mapping-Node gibt es nur noch, solange ein Gebäude sie benutzt
    src, swap = bpy.data.images.get("Holz_verwittert"), {}
    if src and "Shop_Holz_verwittert" in bpy.data.materials:
        swap["Shop_Holz_verwittert"] = export_mat("Holz_grau_verwittert", small_copy("holz_grau_verwittert", src))
    braun = bpy.data.materials.get("Holz_verwittert_braun")
    if src and braun:
        tint = list(next(n for n in braun.node_tree.nodes if n.type == "MIX").inputs[7].default_value[:3])
        swap["Holz_verwittert_braun"] = export_mat("Holz_sand_verwittert", small_copy("holz_sand_verwittert", src, tint))
    col = bpy.data.collections.get("_Export") or bpy.data.collections.new("_Export")
    if col.name not in bpy.context.scene.collection.children: bpy.context.scene.collection.children.link(col)
    for o in list(col.objects): bpy.data.objects.remove(o, do_unlink=True)
    made = []
    for gname, cname in GROUPS.items():
        # je Material ein Netz (wenige Draw Calls)
        parts = {}
        for o in bpy.data.collections[cname].all_objects:
            if o.type != "MESH" or o.hide_get(): continue
            dg = o.evaluated_get(bpy.context.evaluated_depsgraph_get())
            me = dg.to_mesh()
            for i, s in enumerate(o.material_slots):
                parts.setdefault(s.material.name, []).append((o, me.copy(), i))
            dg.to_mesh_clear()
        root = bpy.data.objects.new(gname, None); col.objects.link(root); made.append(root)
        for mname, lst in parts.items():
            bm = bmesh.new()
            for o, me, idx in lst:
                me.transform(o.matrix_world)
                tmp = bmesh.new(); tmp.from_mesh(me)
                bmesh.ops.delete(tmp, geom=[f for f in tmp.faces if f.material_index != idx], context="FACES")
                if mname in MAPPED:
                    uv = tmp.loops.layers.uv.active
                    for f in tmp.faces:
                        for l in f.loops:
                            u, v = l[uv].uv; l[uv].uv = (u / 4.0, v / 2.0)
                tmp.to_mesh(me); tmp.free()
                bm.from_mesh(me); bpy.data.meshes.remove(me)
            for f in bm.faces: f.material_index = 0
            mesh = bpy.data.meshes.new(f"{gname}_{mname}")
            bm.to_mesh(mesh); bm.free()
            mesh.materials.append(swap.get(mname, bpy.data.materials[mname]))
            ob = bpy.data.objects.new(f"{gname}_{mname}", mesh); col.objects.link(ob); ob.parent = root
            made.append(ob)
    bpy.ops.object.select_all(action="DESELECT")
    for o in made: o.select_set(True)
    bpy.context.view_layer.objects.active = made[0]
    bpy.ops.export_scene.gltf(filepath=OUT, use_selection=True, export_format="GLB", export_apply=True,
                              export_image_format="JPEG", export_image_quality=88, export_yup=True,
                              export_cameras=False, export_lights=False)
    stats = [(o.name, len(o.data.polygons)) for o in made if o.type == "MESH"]
    for o in list(col.objects): bpy.data.objects.remove(o, do_unlink=True)
    bpy.data.collections.remove(col)
    return stats

print(run())
