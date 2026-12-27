# Leute am See (Steuermann, Gäste, SUP-Paddler, NPC-Fahrer …): MakeHuman-Körper mit Alltagskleidung aus der Haut, wie beim Fahrer
# (Shirt und Shorts aus build_character.py: nichts klafft, Falten macht der Stoff-Shader, Farbe setzt das Spiel über RiderLook).
#
# Aufruf (aus dem Projektordner):  blender -b --factory-startup --python tools/character/build_leute.py -- NAME ausgabe.glb
# Neue Person: Eintrag in LEUTE. Gesichter sind die von MakeHuman, nie echte Personen nachbauen.
import copy
import math
import os
import random
import sys

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_character as bc  # noqa: E402

# Felder: ph = MakeHuman-Regler, skin/hair/brows = Bausteine, hair_rgb = Haarfarbe (None = wie im Baustein), leg = Hosenlänge
# (0 Schritt, 1 Knie), shirt = Vorlage in SHIRTS, bart = (Farbe am Ansatz, an den Spitzen, Länge in m), brille = Farbe des Glases
def _race(c, a, f):
    return {"caucasian": c, "asian": a, "african": f}


LEUTE = {
    "operator": dict(ph=dict(gender=1.0, age=0.62, muscle=0.6, weight=0.55, proportions=0.65, height=0.57, race=_race(1, 0, 0)),
                     skin="middleage_caucasian_male", hair="short02", brows="eyebrow003", hair_rgb=(0.50, 0.42, 0.31), leg=0.95,
                     bart=((0.23, 0.13, 0.07), (0.66, 0.58, 0.48), 0.17), brille=(1.0, 0.62, 0.12)),
    "guest_f": dict(ph=dict(gender=0.0, age=0.45, muscle=0.5, weight=0.45, proportions=0.7, height=0.5, race=_race(.8, .1, .1)),
                    skin="young_caucasian_female", hair="ponytail01", brows="eyebrow010", leg=0.45, jpeg=True),
    "guest_f2": dict(ph=dict(gender=0.0, age=0.5, muscle=0.5, weight=0.52, proportions=0.65, height=0.47, race=_race(0, .1, .9)),
                     skin="young_african_female", hair="braid01", brows="eyebrow009", hair_rgb=(0.035, 0.028, 0.025), leg=0.7, jpeg=True),
    "guest_f3": dict(ph=dict(gender=0.0, age=0.48, muscle=0.45, weight=0.42, proportions=0.65, height=0.42, race=_race(0, 1, 0)),
                     skin="young_asian_female", hair="toigo_blunt_bob", brows="eyebrow011", hair_rgb=(0.05, 0.04, 0.04), leg=0.5, jpeg=True),
    "guest_m": dict(ph=dict(gender=1.0, age=0.42, muscle=0.6, weight=0.5, proportions=0.6, height=0.6, race=_race(.1, .05, .85)),
                    skin="young_african_male", hair="short01", brows="eyebrow002", leg=1.0),
    "guest_m2": dict(ph=dict(gender=1.0, age=0.47, muscle=0.62, weight=0.46, proportions=0.65, height=0.56, race=_race(1, 0, 0)),
                     skin="young_caucasian_male2", hair="short04", brows="eyebrow001", hair_rgb=(0.36, 0.23, 0.12), leg=0.9),
    "guest_m3": dict(ph=dict(gender=1.0, age=0.66, muscle=0.5, weight=0.64, proportions=0.5, height=0.52, race=_race(.1, .9, 0)),
                     skin="middleage_asian_male", hair="short02", brows="eyebrow003", hair_rgb=(0.10, 0.09, 0.09), leg=1.0),
    # Badegäste (scripts/npcs/beach_guests.gd): weste = Impact-Weste über dem Shirt, im Spiel zuschaltbar; jpeg = Haut als JPEG (spart ca. 1 MB)
    "guest_f4": dict(ph=dict(gender=0.0, age=0.56, muscle=0.52, weight=0.47, proportions=0.7, height=0.55, race=_race(1, 0, 0)), jpeg=True,
                     skin="young_caucasian_female2", hair="long01", brows="eyebrow010", hair_rgb=(0.62, 0.47, 0.28), leg=0.6, weste=True),
    "guest_m4": dict(ph=dict(gender=1.0, age=0.60, muscle=0.58, weight=0.58, proportions=0.6, height=0.6, race=_race(1, 0, 0)), jpeg=True,
                     skin="middleage_caucasian_male", hair="short01", brows="eyebrow002", hair_rgb=(0.30, 0.17, 0.08), leg=1.0, weste=True),
    "oma": dict(ph=dict(gender=0.0, age=0.86, muscle=0.45, weight=0.6, proportions=0.5, height=0.42, race=_race(1, 0, 0)), jpeg=True,
                skin="old_caucasian_female", hair="bob01", brows="eyebrow009", hair_rgb=(0.72, 0.70, 0.67), leg=1.0),
    "opa": dict(ph=dict(gender=1.0, age=0.86, muscle=0.45, weight=0.62, proportions=0.5, height=0.5, race=_race(1, 0, 0)), jpeg=True,
                skin="old_caucasian_male", hair="short02", brows="eyebrow003", hair_rgb=(0.74, 0.73, 0.71), leg=1.0),
    # Kinder: gross = Bauhöhe in m. Gebaut werden sie so groß wie Erwachsene (Stoffmaße und Falten passen dann), das Spiel verkleinert sie.
    "kind_f": dict(ph=dict(gender=0.0, age=0.15, muscle=0.5, weight=0.45, proportions=0.6, height=0.5, race=_race(.8, .1, .1)), gross=1.6, jpeg=True,
                   skin="young_caucasian_female", hair="ponytail01", brows="eyebrow010", hair_rgb=(0.42, 0.27, 0.14), leg=0.8),
    "kind_m": dict(ph=dict(gender=1.0, age=0.11, muscle=0.5, weight=0.45, proportions=0.6, height=0.5, race=_race(.8, .1, .1)), gross=1.6, jpeg=True,
                   skin="young_caucasian_male", hair="short04", brows="eyebrow001", hair_rgb=(0.55, 0.40, 0.22), leg=0.95),
    "kleinkind": dict(ph=dict(gender=0.5, age=0.05, muscle=0.5, weight=0.5, proportions=0.6, height=0.5, race=_race(.3, .5, .2)), gross=1.6, jpeg=True,
                      skin="young_asian_female", hair="short03", brows="eyebrow011", hair_rgb=(0.12, 0.08, 0.06), leg=0.95),
    "baby": dict(ph=dict(gender=0.5, age=0.0, muscle=0.5, weight=0.6, proportions=0.5, height=0.5, race=_race(1, 0, 0)), gross=1.6, jpeg=True,
                 skin="young_caucasian_female", hair="", brows="eyebrow010", hair_rgb=(0.55, 0.42, 0.28), leg=0.95),
}
SHIRT = dict(bc.SHIRTS["top_tee"], sleeve=0.72)
TEX = {"skin": 1024, "hair": 512, "other": 256}


def build(name, out):
    p = LEUTE[name]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bc.addon_utils.enable("bl_ext.user_default.mpfb", default_set=True)
    hs = bc.HumanService
    info = hs._create_default_human_info_dict()
    info["phenotype"].update(p["ph"])
    if p["ph"]["gender"] < 0.5:
        info["phenotype"].update(cupsize=0.3, firmness=0.7)
    info.update(rig="game_engine", eyes="low-poly/low-poly.mhclo", eyebrows="%s/%s.mhclo" % (p["brows"], p["brows"]),
                eyelashes="eyelashes01/eyelashes01.mhclo", hair="%s/%s.mhclo" % (p["hair"], p["hair"]) if p["hair"] else "", clothes=[],
                skin_mhmat="%s/%s.mhmat" % (p["skin"], p["skin"]), skin_material_type="GAMEENGINE", eyes_material_type="MAKESKIN",
                clothes_material_type="MAKESKIN", name=name, targets=[{"target": t, "value": 1.0} for t in ("nipple-point-decr", "nipple-size-decr")])
    settings = hs.get_default_deserialization_settings()
    settings["subdiv_levels"] = 0
    body = hs.deserialize_from_dict(copy.deepcopy(info), settings)
    if p.get("gross"):                                                         # erst messen, dann im passenden Maßstab neu bauen
        z = [c.z for c, a in zip(bc._mixed_coords(body.data), bc._group_weights(body, "body")) if a > 0.5]
        print("GROSS", name, "%.3f m" % (max(z) - min(z)))
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bc.addon_utils.enable("bl_ext.user_default.mpfb", default_set=True)
        settings["scale"] *= p["gross"] / (max(z) - min(z))
        body = hs.deserialize_from_dict(info, settings)
    if p.get("jpeg"):
        _calm(body)

    co = bc._mixed_coords(body.data)
    inb = bc._group_weights(body, "body")
    polys = [q.vertices[:] for q in body.data.polygons if all(inb[i] > 0.5 for i in q.vertices)]
    skin = BVHTree.FromPolygons(co, polys)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    bone = lambda n: arm.matrix_world @ arm.data.bones[n].head_local
    waist, crotch, knee = bone("pelvis").z + 0.075, bone("thigh_l").z - 0.12, bone("calf_l").z - 0.02
    hem = crotch + (knee - crotch) * p["leg"]

    def ramp(v, a, b):
        t = min(max((v - a) / (b - a), 0.0), 1.0)
        return t * t * (3.0 - 2.0 * t)

    bc._make_cloth(body, skin, "leute_shorts", lambda c: min(waist - c.z, c.z - hem),
                   lambda c: bc.SHORTS_GAP + bc.SHORTS_LOOSE * ramp(c.z, crotch + 0.05, hem), bc.SHORTS_GAP, 8,
                   [bc._new_mat("leute_shorts", (0.9, 0.9, 0.9), 0.85)], bc.SHORTS_THICK, lambda c: ramp(c.z, waist - 0.04, hem) ** 1.3)
    # Frauen: weiter und viel stärker geglättet, der Stoff fällt locker und zeichnet nichts ab
    bc.SHIRTS["leute_shirt"] = SHIRT if p["ph"]["gender"] > 0.5 and not p.get("jpeg") else dict(SHIRT, chest=0.015, belly=0.034, smooth=60)
    bc._make_shirt(body, skin, "leute_shirt")
    _drape(co, polys, [] if p.get("jpeg") else [c for c, a in zip(co, bc._group_weights(body, "nippleTip")) if a > 0.5], waist, bone("neck_01").z, bone("upperarm_l").x)
    bc._bake_ao(_inset(co, polys, 0.02), polys, ["leute_shorts", "leute_shirt"])
    me = bpy.data.objects["leute_shirt"].data                                  # Innenseite so hell wie die Außenseite
    col = me.color_attributes.active_color
    if col and col.domain == "POINT":
        h = len(me.vertices) // 2
        for i in range(h):
            col.data[i + h].color = col.data[i].color
    else:
        print("AO-Farbe nicht je Punkt:", col and col.domain)
    _hide_covered(body, co, inb, ["leute_shorts", "leute_shirt"])
    if p.get("weste"):
        _vest(body, skin, bone)

    face = _landmarks(body, co, inb)
    if p.get("bart"):
        _beard(co, polys, skin, face, arm, *p["bart"])
    if p.get("brille"):
        _visor(face, arm, p["brille"])
    _textures(p)
    for m in bpy.data.materials:                                              # manche Haare bringen Glanz-Texturen mit: wirkten wie Metall
        if any(s in m.name.lower() for s in ("short", "bob", "braid", "ponytail", "long")) and m.node_tree:
            bs = next((x for x in m.node_tree.nodes if x.type == "BSDF_PRINCIPLED"), None)
            for key, val in (("Metallic", 0.0), ("Roughness", 0.6)) if bs else ():
                for l in list(bs.inputs[key].links):
                    m.node_tree.links.remove(l)
                bs.inputs[key].default_value = val
    for o in bpy.data.objects:
        if o.type == "MESH":
            for m in list(o.modifiers):
                if m.type == "SUBSURF":
                    o.modifiers.remove(m)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_apply=True, export_animations=False, export_skins=True,
                              export_yup=True, export_vertex_color="ACTIVE", export_image_format="AUTO")
    print("EXPORTED", out, os.path.getsize(out) // 1024, "KB")


def _calm(body):
    """Brust unter dem Stoff glattziehen (als eigener Shape Key): Es soll sich nichts abzeichnen, die Haut dort sieht man nie."""
    co = np.array([c[:] for c in bc._mixed_coords(body.data)])
    tips = [co[i] for i, a in enumerate(bc._group_weights(body, "nippleTip")) if a > 0.5]
    mid = [np.mean([t for t in tips if t[0] * s > 0], axis=0) for s in (1, -1)]
    d = np.min([np.linalg.norm(co - m, axis=1) for m in mid], axis=0)
    w = np.clip((0.055 - d) / 0.02, 0, 1) * np.array([a > 0.5 for a in bc._group_weights(body, "body")])
    e = np.array([k.vertices[:] for k in body.data.edges])
    new = _relax(co, e, 200, 0.6 * w[:, None])
    if not body.data.shape_keys:
        body.shape_key_add(name="Basis")
    kb = body.shape_key_add(name="glatt", from_mix=False)
    for i in np.nonzero(w)[0]:
        kb.data[i].co = kb.data[i].co + Vector(new[i] - co[i])
    kb.value = 1.0


def _vest(body, skin, bone):
    """Impact-Weste wie beim Fahrer, aber weit genug für das Shirt darunter (Materialnamen wie dort: RiderLook zieht ihr die Designs an)."""
    hem, neck = bone("spine_01").z - 0.03, bone("neck_01")
    sh = bone("upperarm_l") + Vector((0.03, 0.0, -0.03))

    def arm(c):
        rx, ry, rz = bc.VEST_ARM_R
        return (math.sqrt(((abs(c.x) - sh.x) / rx) ** 2 + ((c.y - sh.y) / ry) ** 2 + ((c.z - sh.z) / rz) ** 2) - 1.0) * rx

    def field(c):
        hals = max(math.hypot(c.x, c.y - neck.y + 0.02) - bc.VEST_NECK_R, neck.z - 0.13 - c.z)
        return min(c.z - hem, neck.z + 0.02 - c.z, hals, arm(c), sh.x - abs(c.x))
    bc.VEST_GAP = 0.046
    bc._make_body_vest(body, skin, field, hem).name = "leute_weste"


def _relax(co, e, times, k):
    deg = np.maximum(np.bincount(e.ravel(), minlength=len(co)), 1)[:, None]
    for _ in range(times):
        q = np.zeros_like(co)
        np.add.at(q, e[:, 0], co[e[:, 1]])
        np.add.at(q, e[:, 1], co[e[:, 0]])
        co = co + (q / deg - co) * k
    return co


def _inset(co, polys, d):
    """Körper um d nach innen: Der glattgezogene Stoff liegt stellenweise knapp unter der (ausgeblendeten) Haut, das gäbe schwarze Flecken."""
    n = [Vector() for _ in co]
    for q in polys:
        m = (co[q[2]] - co[q[0]]).cross(co[q[-1]] - co[q[1]])
        for i in q:
            n[i] += m
    return [c - m.normalized() * d for c, m in zip(co, n)]


def _drape(body_co, polys, tips, waist, neck, sh_x):
    """Shirt am Rumpf glattziehen: Mulden füllen sich, der Stoff hängt locker. Abstand gegen einen stark geglätteten Körper,
    damit sich keine Körperdetails abzeichnen (die Haut darunter ist ausgeblendet). Unter dem Hosenbund bleibt alles, wie es ist."""
    be = np.array([(q[k - 1], q[k]) for q in polys for k in range(len(q))])
    soft = np.array([c[:] for c in body_co])
    for _ in range(60):                                                         # hin und zurück: glättet, ohne zu schrumpfen (Taubin)
        soft = _relax(_relax(soft, be, 1, 0.6), be, 1, -0.62)
    skin = BVHTree.FromPolygons([Vector(c) for c in soft], polys)
    me = bpy.data.objects["leute_shirt"].data
    n = len(me.vertices)
    co = np.array([v.co[:] for v in me.vertices])
    e = np.array([d.vertices[:] for d in me.edges])
    ramp = lambda v, a, b: np.clip((v - a) / (b - a), 0, 1)
    w = (ramp(co[:, 2], waist + 0.005, waist + 0.06) * ramp(co[:, 2], neck - 0.05, neck - 0.12) * ramp(np.abs(co[:, 0]), sh_x + 0.02, sh_x - 0.03))[:, None]
    gap = np.where(np.arange(n) < n / 2, 0.014, 0.011)                          # Außenseite, Innenseite
    for _ in range(15):
        co = _relax(co, e, 6, 0.6 * w)
        for i in np.nonzero(w[:, 0] > 0.02)[0]:
            c = Vector(co[i])
            if any((c - t).length < 0.035 for t in tips):                       # dort spannt sich der Stoff frei
                continue
            p, m, _i, _d = skin.find_nearest(c)
            if (c - p).dot(m) < gap[i]:
                co[i] = p + m * gap[i]
    # Innenseite (zweite Hälfte der Punkte, Solidify) fest unter die Außenseite, sonst sticht sie durch
    h = n // 2
    nor = np.zeros((h, 3))
    for q in me.polygons:
        v = q.vertices
        if max(v) < h:
            m = np.cross(co[v[2]] - co[v[0]], co[v[-1]] - co[v[1]])
            for i in v:
                nor[i] += m
    nor /= np.maximum(np.linalg.norm(nor, axis=1), 1e-9)[:, None]
    pair = np.linalg.norm(np.array([v.co[:] for v in me.vertices])[:h] - np.array([v.co[:] for v in me.vertices])[h:2 * h], axis=1)
    print("INNEN Abstand vorher max %.4f" % pair.max())
    co[h:2 * h] = co[:h] - nor * 0.003
    for v, c in zip(me.vertices, co):
        v.co = c


def _hide_covered(body, co, inb, names):
    """Haut unter der Kleidung ausblenden: Punkte, über denen Stoff liegt, samt zwei Reihen Nachbarn (Rand bleibt stehen)."""
    trees = [BVHTree.FromPolygons([v.co.copy() for v in o.data.vertices], [q.vertices[:] for q in o.data.polygons])
             for o in (bpy.data.objects[n] for n in names)]
    n = [Vector() for _ in co]
    nb = [set() for _ in co]
    for q in body.data.polygons:
        v = q.vertices
        nn = (co[v[2]] - co[v[0]]).cross(co[v[-1]] - co[v[1]])
        for k, i in enumerate(v):
            n[i] += nn
            nb[i].update((v[k - 1], v[(k + 1) % len(v)]))
    cov = [w > 0.5 and any(t.ray_cast(c - m.normalized() * 0.012, m.normalized(), 0.1)[0] is not None for t in trees) for c, m, w in zip(co, n, inb)]
    for _ in range(2):
        cov = [a and all(cov[j] for j in nb[i]) for i, a in enumerate(cov)]
    idx = [i for i, a in enumerate(cov) if a]
    body.vertex_groups.new(name="hide_clothes").add(idx, 1.0, "REPLACE")
    mask = body.modifiers.new("Hide clothes", "MASK")
    mask.vertex_group = "hide_clothes"
    mask.invert_vertex_group = True
    print("HIDE", len(idx))


def _landmarks(body, co, inb):
    def mean(g):
        w = bc._group_weights(body, g)
        q = [c for c, a in zip(co, w) if a > 0.5]
        return sum(q, Vector()) / len(q)
    lips = [c for c, a in zip(co, bc._group_weights(body, "lips")) if a > 0.5]
    eye = mean("joint-l-eye")
    nose = min((c for c, a in zip(co, inb) if a > 0.5 and abs(c.x) < 0.01 and lips and max(q.z for q in lips) < c.z < eye.z), key=lambda c: c.y)
    ears = [c for c, a in zip(co, bc._group_weights(body, "ears")) if a > 0.5 and c.x > 0]
    d = dict(eye=eye, nose=nose, lip_top=max(q.z for q in lips), lip_low=min(q.z for q in lips), lip_x=max(q.x for q in lips),
             lip_y=min(q.y for q in lips), chin=mean("joint-jaw"), ear_x=min(q.x for q in ears), ear_y=min(q.y for q in ears),
             ear_z=(min(q.z for q in ears) + max(q.z for q in ears)) / 2)
    print("FACE", {k: (tuple(round(a, 3) for a in v) if hasattr(v, "z") else round(v, 3)) for k, v in d.items()})
    return d


def _add(name, verts, faces, uvs, mat, arm, normals=None):
    """Netz am Kopf-Knochen; uvs je Punkt."""
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    if uvs:
        lay = me.uv_layers.new(name="UVMap")
        for l in me.loops:
            lay.data[l.index].uv = uvs[l.vertex_index]
    for q in me.polygons:
        q.use_smooth = True
    if normals:
        me.normals_split_custom_set_from_vertices(normals)
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    o.parent = arm
    o.vertex_groups.new(name="head").add(range(len(verts)), 1.0, "REPLACE")
    o.modifiers.new("Armature", "ARMATURE").object = arm
    return o


def _strand_image(root, tip):
    """Haarsträhnen 512 x 512: links (u < 0,25) dichte Fläche, rechts drei Karten mit auslaufenden Spitzen. v = 1 am Ansatz."""
    rng = np.random.default_rng(5)
    n = 512
    rgb = np.zeros((n, n, 3))
    al = np.zeros((n, n))
    v = np.linspace(0, 1, n)[:, None]                   # Zeile 0 = unten = Spitze
    root, tip = np.array(root), np.array(tip)
    fine = rng.random((1, n)) * 0.6 + rng.random((1, n // 4)).repeat(4, 1) * 0.4
    grey = np.clip((1 - v) * 1.25 - 0.12 + (fine - 0.5) * 0.7, 0, 1)
    rgb[:] = (root * (1 - grey[..., None]) + tip * grey[..., None]) * (0.62 + 0.62 * fine[..., None])
    al[:, :n // 4] = 1.0
    yy = np.arange(n)
    for card in range(3):
        x0 = n // 4 * (card + 1)
        for _ in range(58):
            x = rng.normal(0.5, 0.2)
            if not 0.06 < x < 0.94:
                continue
            end = rng.uniform(0.0, 0.45) + abs(x - 0.5) * 0.5
            wob = np.sin(v[:, 0] * rng.uniform(3, 8) + rng.uniform(0, 6)) * rng.uniform(1, 5) * (1 - v[:, 0])
            cx = x0 + (0.5 + (x - 0.5) * (0.75 + 0.4 * (1 - v[:, 0]))) * n / 4 + wob
            sh = rng.uniform(0.7, 1.25)
            for d in range(-1, 3):
                xi = np.clip((cx + d).astype(int), x0 + 1, x0 + n // 4 - 2)
                on = v[:, 0] > end + abs(d) * 0.04
                al[yy[on], xi[on]] = 1.0
                rgb[yy[on], xi[on]] = np.clip((root * (1 - grey[on, xi[on], None]) + tip * grey[on, xi[on], None]) * sh, 0, 1)
    im = bpy.data.images.new("bart", n, n, alpha=True)
    px = np.dstack([np.clip(rgb, 0, 1), al]).astype(np.float32)
    im.pixels.foreach_set(px.ravel())
    im.file_format = "PNG"
    im.pack()
    return im


def _beard(co, polys, skin, f, arm, root, tip, length):
    """Langer Vollbart: dunkler Untergrund auf der Haut, ein voller Körper darunter und Haarkarten darüber. UV2.x = Weg vom Ansatz (Wind)."""
    rnd = random.Random(3)
    cy = f["ear_y"] - 0.02                                                   # Achse des Kopfes für den Winkel
    def ang(c):
        return math.degrees(math.atan2(abs(c.x), cy - c.y))
    def top(a):                                                              # obere Bartlinie über dem Winkel (0 vorne, 90 am Ohr)
        z = [(0, f["nose"].z - 0.013), (16, f["nose"].z - 0.013), (30, f["lip_top"] + 0.004), (45, f["lip_low"] + 0.003), (70, f["lip_top"] + 0.012), (92, f["ear_z"])]
        for (a0, z0), (a1, z1) in zip(z, z[1:]):
            if a <= a1:
                return z0 + (z1 - z0) * (a - a0) / (a1 - a0)
        return -1.0
    low = f["chin"].z - 0.022
    def lips(c):
        return (c.x / (f["lip_x"] * 0.9)) ** 2 + ((c.z - (f["lip_top"] + f["lip_low"]) / 2) / ((f["lip_top"] - f["lip_low"]) * 0.5)) ** 2 < 1.0 and c.y < f["lip_y"] + 0.03
    inside = lambda c: low < c.z < top(ang(c)) and c.y < cy + 0.012 and not lips(c)
    verts, faces, uvs, nrm = [], [], [], []
    # Untergrund: Haut-Flächen im Bartbereich, knapp darüber
    tris = [t for q in polys for t in ([q[0], q[1], q[2]], [q[0], q[2], q[3]])[:len(q) - 2] if inside(sum((co[i] for i in t), Vector()) / 3)]
    vn = {}
    for t in tris:
        m = (co[t[1]] - co[t[0]]).cross(co[t[2]] - co[t[0]])
        for i in t:
            vn[i] = vn.get(i, Vector()) + m
    at = {}
    for i, m in vn.items():
        at[i] = len(verts)
        verts.append(co[i] + m.normalized() * 0.0025)
        nrm.append(m.normalized())
        uvs.append((0.02 + 0.2 * ((ang(co[i]) / 95) % 1.0), 0.97 - 0.15 * rnd.random()))
    faces += [[at[i] for i in t] for t in tris]
    # voller Körper: Ringe von der Unterlippe bis fast zur Spitze
    z0, z1 = f["lip_low"] - 0.004, f["chin"].z - length
    R, C = 14, 24
    def shape(t):
        w = (0.052 + 0.020 * math.sin(min(t * 2.2, 1.0) * math.pi / 2)) * (1.0 - max(t - 0.4, 0) / 0.6 * 0.78)
        d = 0.044 * (1.0 - t * 0.5)
        y = f["chin"].y + 0.022 - 0.014 * t
        return w, d, Vector((0, y, z0 + (z1 - z0) * t))
    def ring(t, a):
        w, d, c = shape(t)
        return c + Vector((math.sin(a) * w, -math.cos(a) * d, 0)), Vector((math.sin(a) / w, -math.cos(a) / d, 0)).normalized()
    b0 = len(verts)
    for i in range(R + 1):
        t = i / R * 0.93
        for j in range(C):
            q, m = ring(t, j / C * math.tau)
            verts.append(q)
            nrm.append(m)
            uvs.append((0.01 + 0.23 * abs(j / C * 2 - 1), 0.95 - 0.9 * t))
    for i in range(R):
        for j in range(C):
            a, b = b0 + i * C + j, b0 + i * C + (j + 1) % C
            faces.append([a, a + C, b + C, b])
    # Haarkarten
    def card(p, n, d, L, w, segs, v0=0.98, v1=0.02):
        k = rnd.randrange(1, 4) / 4
        flip = rnd.random() < 0.5
        i0 = len(verts)
        q = p.copy()
        for s in range(segs + 1):
            t = s / segs
            side = d.cross(n).normalized() * (w * (1.0 - 0.35 * t) * 0.5)
            for e in (-1, 1):
                verts.append(q + side * e)
                nrm.append((n + side.normalized() * e * 0.35).normalized())
                uvs.append((k + 0.25 * (0.02 if (e < 0) != flip else 0.98), v0 + (v1 - v0) * t))
            pull = Vector((-q.x * 1.3, -0.05, -1.0))                             # fällt nach unten und läuft spitz zu
            d = (d + pull * (2.6 / segs)).normalized()
            q = q + d * (L / segs)
            hit = skin.find_nearest(q)
            if hit[0] is not None and (q - hit[0]).dot(hit[1]) < 0.004:          # nicht in Hals und Brust
                q = hit[0] + hit[1] * 0.006
        for s in range(segs):
            a = i0 + s * 2
            faces.append([a, a + 1, a + 3, a + 2])
    ws = [((co[t[1]] - co[t[0]]).cross(co[t[2]] - co[t[0]])).length for t in tris]
    for t in rnd.choices(tris, ws, k=620):
        r1, r2 = sorted((rnd.random(), rnd.random()))
        q = co[t[0]] * r1 + co[t[1]] * (r2 - r1) + co[t[2]] * (1 - r2)
        n = (co[t[1]] - co[t[0]]).cross(co[t[2]] - co[t[0]]).normalized()
        a = ang(q)
        sx = 1.0 if q.x > 0 else -1.0
        if q.z > f["lip_top"] - 0.002 and a < 35:                                 # Schnurrbart: zur Seite und nach unten
            card(q + n * 0.002, n, (Vector((sx * 1.0, 0, -0.55)) + n * 0.45).normalized(), rnd.uniform(0.026, 0.042), 0.013, 3, 0.98, 0.3)
            continue
        front = max(0.0, 1.0 - a / 80)
        L = 0.018 + (length * 0.8) * front ** 0.8 * rnd.uniform(0.6, 1.0)
        card(q + n * 0.001, n, (n * 0.55 + Vector((0, 0, -1))).normalized(), L, rnd.uniform(0.014, 0.024), 6 if L > 0.06 else 3, 0.98, 0.98 - min(L / 0.12, 0.96))
    for _ in range(330):                                                          # auf dem Körper, macht die Spitze buschig
        t, a = rnd.random() ** 0.8 * 0.85, rnd.uniform(-2.3, 2.3)
        q, n = ring(t, a)
        L = length * rnd.uniform(0.3, 0.5)
        card(q - n * 0.002, n, (n * rnd.uniform(0.1, 0.55) + Vector((rnd.uniform(-0.25, 0.25), 0, -1))).normalized(), L, rnd.uniform(0.016, 0.028), 5, 1.0 - t * 0.6, 0.02)
    m = bpy.data.materials.new("leute_bart")
    m.use_nodes = True
    nt = m.node_tree
    tx = nt.nodes.new("ShaderNodeTexImage")
    tx.image = _strand_image(root, tip)
    bs = next(x for x in nt.nodes if x.type == "BSDF_PRINCIPLED")
    nt.links.new(tx.outputs["Color"], bs.inputs["Base Color"])
    nt.links.new(tx.outputs["Alpha"], bs.inputs["Alpha"])
    bs.inputs["Roughness"].default_value = 0.75
    o = _add("leute_bart", verts, faces, uvs, m, arm, nrm)
    fl = o.data.uv_layers.new(name="wind")
    for l in o.data.loops:
        fl.data[l.index].uv = (min(max((f["chin"].z - verts[l.vertex_index].z) / length, 0.0), 1.0), 0.0)
    print("BART", len(tris), "Flächen", len(faces))


def _visor(f, arm, rgb):
    """Sportbrille mit einer großen, gebogenen, verspiegelten Scheibe; schwarzer Rahmen, breite Bügel. Ohne Marke."""
    e = f["eye"].z
    r, cy, am = 0.080, f["nose"].y + 0.080 - 0.002, math.radians(60)
    N, H = 40, 8
    def pt(u, t, off=0.0):
        x = abs(u)
        z_top = e + 0.025 - 0.006 * x ** 3
        nose = math.exp(-((u / 0.15) ** 2))
        z_low = e - 0.031 + 0.020 * nose + 0.016 * x ** 4
        a = u * am
        bulge = 0.003 * math.sin(math.pi * t)
        rr = r + bulge + off
        return Vector((math.sin(a) * rr, cy - math.cos(a) * rr, z_low + (z_top - z_low) * t))
    vs, fs = [], []
    for i in range(N + 1):
        for j in range(H + 1):
            vs.append(pt(i / N * 2 - 1, j / H))
    for i in range(N):
        for j in range(H):
            a = i * (H + 1) + j
            fs.append([a, a + H + 1, a + H + 2, a + 1])
    glass = bc._new_mat("brille_glas", rgb, 0.07)
    bs = next(x for x in glass.node_tree.nodes if x.type == "BSDF_PRINCIPLED")
    bs.inputs["Metallic"].default_value = 1.0
    _add("brille_glas", vs, fs, None, glass, arm)
    vs, fs = [], []
    def tube(pts, rx, rz, closed):
        n, b0, k = len(pts), len(vs), 6
        for i, q in enumerate(pts):
            d = (pts[(i + 1) % n if closed else min(i + 1, n - 1)] - pts[i - 1 if closed or i else 0]).normalized()
            side = d.cross(Vector((0, 0, 1)))
            side = side.normalized() if side.length > 0.3 else Vector((q.x, q.y - cy, 0)).normalized()
            up = side.cross(d).normalized()
            for j in range(k):
                a = j / k * math.tau
                vs.append(q + side * (math.cos(a) * rx) + up * (math.sin(a) * rz))
        for i in range(n if closed else n - 1):
            for j in range(k):
                a, b = b0 + i * k, b0 + (i + 1) % n * k
                fs.append([a + j, a + (j + 1) % k, b + (j + 1) % k, b + j])
    rim = [pt(i / N * 2 - 1, 1) for i in range(N + 1)] + [pt(1, 1 - j / H) for j in range(1, H)] \
        + [pt(1 - i / N * 2, 0) for i in range(N + 1)] + [pt(-1, j / H) for j in range(1, H)]
    tube(rim, 0.0022, 0.0022, True)
    for s in (1, -1):
        c = pt(s, 0.62)
        ex = f["ear_x"] + 0.004
        tube([c, Vector((s * (abs(c.x) + 0.004), c.y + 0.012, c.z + 0.002)), Vector((s * ex, f["ear_y"] - 0.01, e + 0.012)),
              Vector((s * (ex + 0.003), f["ear_y"] + 0.018, e + 0.008)), Vector((s * ex, f["ear_y"] + 0.040, e - 0.012))], 0.0018, 0.0052, False)
    _add("brille_rahmen", vs, fs, None, bc._new_mat("brille_rahmen", (0.05, 0.05, 0.055), 0.35), arm)


def _textures(p):
    """Bilder verkleinern, Haarfarbe."""
    for im in list(bpy.data.images):
        w, h = im.size
        if not w or im.name.startswith("bart"):
            continue
        low = im.name.lower()
        hair = any(s in low for s in ("short", "bob", "braid", "ponytail", "long", "hair"))
        brow = "eyebrow" in low
        lim = TEX["hair"] if hair else TEX["other"] if (brow or "eye" in low) else TEX["skin"]
        if max(w, h) > lim:
            im.scale(max(w * lim // max(w, h), 1), max(h * lim // max(w, h), 1))
        if (hair or brow) and p.get("hair_rgb"):
            px = np.empty(im.size[0] * im.size[1] * 4, np.float32)
            im.pixels.foreach_get(px)
            q = px.reshape(-1, 4)
            lum = q[:, :3].mean(1)
            mid = lum[q[:, 3] > 0.5].mean() if (q[:, 3] > 0.5).any() else lum.mean()
            k = 0.7 if brow else 1.0
            hell = 0.35 if max(p["hair_rgb"]) > 0.5 and not brow else 0.8       # helle Haare: die Vorlagen haben dunkle Spitzen
            q[:, :3] = np.clip((lum / max(mid, 1e-3))[:, None] ** hell * np.array(p["hair_rgb"]) * k, 0, 1)
            im.pixels.foreach_set(px)
        if p.get("jpeg") and lim == TEX["skin"]:
            im.file_format = "JPEG"
        im.pack()


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    build(a[0], a[1])
