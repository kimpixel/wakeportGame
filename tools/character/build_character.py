# Erzeugt realistische Figuren mit MakeHuman (MPFB) in Blender und exportiert sie als .glb.
# Alle verwendeten MakeHuman-Assets sind CC0.
#
# Aufruf (aus dem Projektordner):
#   blender -b --factory-startup --python tools/character/build_character.py -- <preset> <ausgabe.glb>
#   Presets: rider, operator, guest_f, guest_m
#
# Voraussetzung: Blender-Extension "MPFB" und die CC0-Asset-Packs (system assets, skins01,
# hair01, pants01, shirts01) sind installiert.
import math
import os
import sys
import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import addon_utils

addon_utils.enable("bl_ext.user_default.mpfb", default_set=True)
from bl_ext.user_default.mpfb.services.humanservice import HumanService  # noqa: E402

PRESETS = {
    # Wakeboarder: schlank, aber sportlich (sichtbare Arm-Muskeln). Impact-Weste und Boardshorts werden
    # aus der Körperoberfläche gebaut (_body_vest, _body_shorts), Helm kommt im Spiel dazu.
    "rider": {
        "phenotype": {"gender": 1.0, "age": 0.5, "muscle": 0.95, "weight": 0.36, "proportions": 0.85, "height": 0.58,
                      "race": {"caucasian": 0.85, "asian": 0.1, "african": 0.05}},
        "targets": {"l-upperarm-muscle-incr": 0.8, "r-upperarm-muscle-incr": 0.8,
                    "l-lowerarm-muscle-incr": 0.6, "r-lowerarm-muscle-incr": 0.6,
                    "l-upperarm-shoulder-muscle-incr": 0.6, "r-upperarm-shoulder-muscle-incr": 0.6,
                    "torso-vshape-incr": 0.35, "torso-muscle-pectoral-incr": 0.3, "torso-muscle-dorsi-incr": 0.3,
                    "measure-waist-circ-decr": 0.3,
                    "stomach-navel-out": 0.3},    # flacher Nabel (unter der Weste; tiefe Mulde knickte die Schale)
        "skin": "young_caucasian_male/young_caucasian_male.mhmat",
        "hair": "short02/short02.mhclo",
        "eyebrows": "eyebrow001/eyebrow001.mhclo",
        "clothes": [],
        "body_clothes": True,     # Weste + Boardshorts aus dem Körper (sitzen exakt, bewegen sich mit der Haut)
        "texture": 1024,
    },
    # Steuermann ("Hebler"): etwas älter, Polo-Shirt, Cargohose
    "operator": {
        "phenotype": {"gender": 1.0, "age": 0.62, "muscle": 0.55, "weight": 0.6, "proportions": 0.6, "height": 0.55,
                      "race": {"caucasian": 0.9, "asian": 0.05, "african": 0.05}},
        "skin": "middleage_caucasian_male/middleage_caucasian_male.mhmat",
        "hair": "short04/short04.mhclo",
        "eyebrows": "eyebrow003/eyebrow003.mhclo",
        "clothes": ["namuhekam_male_polo_shirt/namuhekam_male_polo_shirt.mhclo", "cortu_cargo_pants/cortu_cargo_pants.mhclo"],
        "texture": 512,
    },
    "guest_f": {
        "phenotype": {"gender": 0.0, "age": 0.45, "muscle": 0.5, "weight": 0.45, "proportions": 0.7, "height": 0.5,
                      "race": {"caucasian": 0.8, "asian": 0.1, "african": 0.1}},
        "skin": "young_caucasian_female/young_caucasian_female.mhmat",
        "hair": "ponytail01/ponytail01.mhclo",
        "eyebrows": "eyebrow010/eyebrow010.mhclo",
        "clothes": ["toigo_keyhole_tank_top/toigo_keyhole_tank_top.mhclo", "cortu_jeans_shorts/cortu_jeans_shorts.mhclo"],
        "texture": 512,
    },
    "guest_m": {
        "phenotype": {"gender": 1.0, "age": 0.42, "muscle": 0.6, "weight": 0.5, "proportions": 0.6, "height": 0.6,
                      "race": {"caucasian": 0.1, "asian": 0.05, "african": 0.85}},
        "skin": "young_african_male/young_african_male.mhmat",
        "hair": "short01/short01.mhclo",
        "eyebrows": "eyebrow002/eyebrow002.mhclo",
        "clothes": ["toigo_basic_tucked_t-shirt/toigo_basic_tucked_t-shirt.mhclo", "cortu_cargo_pants/cortu_cargo_pants.mhclo"],
        "boardshorts": True,
        "texture": 1024,          # wird auch als NPC-Fahrer auf T1 benutzt
    },
}



def build(preset_name: str, out_path: str) -> None:
    p = PRESETS[preset_name]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    addon_utils.enable("bl_ext.user_default.mpfb", default_set=True)

    info = HumanService._create_default_human_info_dict()
    info["phenotype"].update(p["phenotype"])
    info["rig"] = "game_engine"
    info["eyes"] = "low-poly/low-poly.mhclo"
    info["eyebrows"] = p["eyebrows"]
    info["eyelashes"] = "eyelashes01/eyelashes01.mhclo"
    info["hair"] = p["hair"]
    info["clothes"] = list(p["clothes"])
    info["skin_mhmat"] = p["skin"]
    info["skin_material_type"] = "GAMEENGINE"
    info["eyes_material_type"] = "MAKESKIN"
    info["clothes_material_type"] = "MAKESKIN"
    info["name"] = preset_name
    info["targets"] = [{"target": t, "value": v} for t, v in p.get("targets", {}).items()]

    settings = HumanService.get_default_deserialization_settings()
    settings["subdiv_levels"] = 0
    basemesh = HumanService.deserialize_from_dict(info, settings)

    if p.get("boardshorts"):
        _cut_at_knee("cortu_cargo_pants")
    if p.get("vest"):
        _make_vest(p["vest"])
    if p.get("body_clothes"):
        _body_clothes(basemesh)

    # Texturen verkleinern (Dateigröße fürs Web)
    max_tex = p.get("texture", 1024)
    for img in bpy.data.images:
        w, h = img.size
        if w > max_tex or h > max_tex:
            f = max_tex / max(w, h)
            img.scale(max(int(w * f), 1), max(int(h * f), 1))

    # Unterteilungs-Modifier entfernen, Rest (Masken für Kleidung/Helfer) wird beim Export angewendet
    for obj in bpy.data.objects:
        if obj.type == "MESH":
            for m in list(obj.modifiers):
                if m.type == "SUBSURF":
                    obj.modifiers.remove(m)

    tris = 0
    for obj in bpy.data.objects:
        if obj.type == "MESH":
            tris += sum(len(poly.vertices) - 2 for poly in obj.data.polygons)
    print("BUILD", preset_name, "objects:", [o.name for o in bpy.data.objects], "approx tris:", tris)

    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        export_apply=True,
        export_animations=False,
        export_skins=True,
        export_yup=True,
        export_image_format="AUTO",
    )
    print("EXPORTED", out_path)


def _cut_at_knee(name_part: str) -> None:
    """Schneidet ein Kleidungsstück knapp unter dem Knie ab (lange Hose -> Boardshorts)."""
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    knee_z = (arm.matrix_world @ arm.data.bones["calf_l"].head_local).z
    cut = knee_z - 0.04
    obj = next(o for o in bpy.data.objects if name_part in o.name and o.type == "MESH")
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    mw = obj.matrix_world
    doomed = [v for v in bm.verts if (mw @ v.co).z < cut]
    bmesh.ops.delete(bm, geom=doomed, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()


# Impact-Weste (Abstände in m über der Haut, entlang der Haut-Normalen)
VEST_PITCH = 0.075      # Höhe der gesteppten Kammern
VEST_GAP = 0.026        # Außenseite an den Nähten
VEST_BULGE = 0.005      # Kammern wölben sich leicht nach außen (Relief mit Nähten macht shaders/vest.gdshader)
VEST_THICK = 0.010      # Dicke Neopren + Schaum (nach innen; Innenseite bleibt über den Shorts)
ZIP_W = 0.009           # Reißverschluss: halbe Breite
VEST_NECK_R = 0.085     # Halsausschnitt: Radius um die Halsachse
VEST_ARM_R = (0.10, 0.11, 0.14)   # Armloch: Ellipsoid um das Schultergelenk (seitlich, vorne/hinten, hoch)
# Boardshorts
SHORTS_GAP = 0.008      # Bund: so weit über der Haut
SHORTS_LOOSE = 0.026    # Beine: zum Saum hin so viel weiter
SHORTS_THICK = 0.004    # Stoffdicke (sichtbare Kante am Saum)
LONG_THIGH = 0.02       # lange Hose: am Knie so viel weiter ...
LONG_FLARE = 0.05       # ... und bis zum Knöchel noch so viel (weit, lässig)
NEO_GAP = 0.004         # Neopren liegt am Körper an
NEO_THICK = 0.002
LOWER_FROM = 0.17       # Unterschenkel-Objekt ab dieser Höhe (darunter steckt das Bein im Schuh)
# fertige Oberteile (Name im Spiel, Datei in CLOTHES_DIR, OBJ-Gruppen); siehe RiderLook.TOPS
CLOTHES_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "clothes")
MODEL_TOPS = [("top_tee", "Low_T-shirt.obj", None, False),          # (Name, Datei, OBJ-Gruppen, Bündchen ans Handgelenk)
              ("top_hoodie", "Low_Hoodie.obj", ["Base"], True),
              ("top_hood_off", "Low_Hoodie.obj", ["Hood_off"], True)]
DRAPE_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "blender")
DRAPE_FRAMES = 30       # Stoffsimulation: so viele Bilder fallen lassen ...
DRAPE_SHRINK = 0.025     # ... und dabei so viel zusammenziehen (liegt dann an)
DRAPE_MAX_MOVE = 0.03   # Punkte dürfen sich höchstens so weit bewegen (keine Fetzen)
DRAPE_OVER_VEST = 0.004 # danach mindestens so weit über Weste bzw. Haut
DRAPE_START = 0.02      # aufgebläht: so weit über Weste bzw. Haut beginnen
TOP_GAP = 0.006         # Oberteil mindestens so weit über der Haut ...
SLEEVE_GAP = 0.012      # ... die Ärmel über dem Arm (Bizeps in Posen)
OVER_PANTS = 0.005      # Oberteil so weit über der Hose ...
PANTS_LOCK = 0.4        # Anteil der Bein-Gewichte der Hosen, der unter dem Oberteil-Saum aufs Becken geht ...
PANTS_LOCK_Z = (0.86, 1.0)    # ... ab dieser Höhe beginnend, voll ab der zweiten
HEM_FLARE = 0.03        # ... am Saum noch so viel weiter (in der Hocke schieben die Beine die Hose nach vorne)
RIM_SMOOTH = 12         # so oft werden die offenen Ränder entlang der Kante geglättet
HIDE_MARGIN = 0.025     # Haut nur so weit innerhalb der Kleidung ausblenden (Rand bleibt, keine Löcher)


def _new_mat(name, srgb, rough):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = tuple(pow(c, 2.2) for c in srgb) + (1.0,)
    bsdf.inputs["Roughness"].default_value = rough
    m.use_backface_culling = False
    return m


def _apply_first(obj, mod):
    """Modifier ganz nach vorne (vor die Armatur) schieben und anwenden."""
    bpy.context.view_layer.objects.active = obj
    for o in bpy.context.scene.objects:
        o.select_set(o == obj)
    bpy.ops.object.modifier_move_to_index(modifier=mod.name, index=0)
    bpy.ops.object.modifier_apply(modifier=mod.name)


ARM_BONES = ("upperarm", "lowerarm", "hand", "thumb", "index", "middle", "ring", "pinky")


def _body_clothes(body) -> None:
    """Impact-Weste und Boardshorts aus der Körperoberfläche: Haut kopieren, sauber zuschneiden und entlang
    der Normalen nach außen schieben. Die Kleidung hat damit genau die Skin-Gewichte der Haut darunter und
    kann sich in keiner Pose in den Körper schieben; die Haut unter der Kleidung wird ausgeblendet."""
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")

    def bone(n):
        return arm.matrix_world @ arm.data.bones[n].head_local

    hem_z = bone("spine_01").z - 0.05                 # Weste endet über dem Hosenbund (überlappt)
    neck = bone("neck_01")
    neck_c = Vector((0.0, neck.y - 0.02, 0.0))        # etwas nach vorne: Ausschnitt vorne tiefer
    neck_low = neck.z - 0.13                          # darunter kein Halsausschnitt
    top_z = neck.z - 0.015
    shoulders = [bone("upperarm_" + s) + Vector((0.03 * k, 0.0, -0.03)) for s, k in (("l", 1), ("r", -1))]
    waist_z = bone("pelvis").z + 0.075
    leg_hem_z = bone("calf_l").z - 0.02               # knielang
    crotch_z = bone("thigh_l").z - 0.12

    def neck_f(c):
        return max(math.hypot(c.x - neck_c.x, c.y - neck_c.y) - VEST_NECK_R, neck_low - c.z)

    def arm_f(c, s):
        rx, ry, rz = VEST_ARM_R
        q = math.sqrt(((c.x - s.x) / rx) ** 2 + ((c.y - s.y) / ry) ** 2 + ((c.z - s.z) / rz) ** 2)
        return (q - 1.0) * min(VEST_ARM_R)

    def vest_f(c):     # > 0 = Weste; Arme: Armloch-Ellipsoid, weiter außen alles weg
        return min(c.z - hem_z, neck.z + 0.02 - c.z, neck_f(c), arm_f(c, shoulders[0]), arm_f(c, shoulders[1]),
                   shoulders[0].x - abs(c.x))

    def shorts_f(c):
        return min(waist_z - c.z, c.z - leg_hem_z)

    ankle_z = bone("foot_l").z + 0.05                 # lange Hose / Neopren enden hier (im Schuh)

    def lower(c):      # Unterschenkel-Haut unter den Boardshorts: eigenes Objekt legs_lower
        return LOWER_FROM < c.z <= leg_hem_z + HIDE_MARGIN

    # Haut unter der Kleidung ausblenden (Maske wie bei MakeHuman-Kleidung), Unterschenkel kommen ins eigene Objekt
    co = _mixed_coords(body.data)
    arm_w = _arm_weights(body)
    in_body = _group_weights(body, "body")
    hide = body.vertex_groups.new(name="hide_clothes")
    idx = [i for i, c in enumerate(co) if in_body[i] > 0.5 and arm_w[i] < 0.05
           and (max(min(vest_f(c), top_z - c.z), shorts_f(c)) > HIDE_MARGIN or lower(c))]
    hide.add(idx, 1.0, "REPLACE")
    for m in list(body.modifiers):
        if m.type == "MASK" and m.name.startswith("Delete."):
            body.modifiers.remove(m)
    mask = body.modifiers.new("Hide clothes", "MASK")
    mask.vertex_group = "hide_clothes"
    mask.invert_vertex_group = True
    print("HIDE skin verts:", len(idx))

    polys = [p.vertices[:] for p in body.data.polygons if all(in_body[i] > 0.5 for i in p.vertices)]
    skin = BVHTree.FromPolygons(co, polys)
    vest = _make_body_vest(body, skin, vest_f, hem_z)

    def ramp(v, a, b):     # 0 bei a, 1 bei b, weich
        t = min(max((v - a) / (b - a), 0.0), 1.0)
        return t * t * (3.0 - 2.0 * t)

    def long_f(c):
        return min(waist_z - c.z, c.z - ankle_z)

    def down(c, hem):      # lose zum Saum hin (Flattern im Kleidungs-Shader, UV2.x)
        return ramp(c.z, waist_z - 0.04, hem) ** 1.3

    # Hosen zur Auswahl im Spiel (RiderLook): Boardshorts (wird eingefärbt), lange Hose (weit), Neopren
    _make_cloth(body, skin, "boardshorts", shorts_f, lambda c: SHORTS_GAP + SHORTS_LOOSE * ramp(c.z, crotch_z, leg_hem_z),
                SHORTS_GAP, 6, [_new_mat("shorts", (0.9, 0.9, 0.9), 0.85)], SHORTS_THICK, lambda c: down(c, leg_hem_z))
    _make_cloth(body, skin, "trousers_long", long_f,
                lambda c: SHORTS_GAP + LONG_THIGH * ramp(c.z, crotch_z, leg_hem_z) + LONG_FLARE * ramp(c.z, leg_hem_z, ankle_z),
                SHORTS_GAP, 6, [_new_mat("trousers", (0.2, 0.2, 0.22), 0.9)], SHORTS_THICK, lambda c: down(c, ankle_z))
    _make_cloth(body, skin, "neoprene", long_f, lambda c: NEO_GAP, NEO_GAP, 2,
                [_new_mat("neoprene", (0.04, 0.04, 0.045), 0.45)], NEO_THICK, lambda c: 0.0)
    _make_skin_part(body, "legs_lower", lower, lambda c, w: w > 0.05 or abs(c.z - 0.3) > 0.45)
    # Hosen unter dem Saum der Oberteile mehr ans Becken: bewegen sich in der Hocke wie der Saum (sonst sticht die
    # Hose durch); darunter ist die Haut ausgeblendet, das Becken-Gewicht stört dort nicht
    for n in ("boardshorts", "trousers_long", "neoprene"):
        _lock_to_pelvis(bpy.data.objects[n], lambda c: PANTS_LOCK * ramp(c.z, PANTS_LOCK_Z[0], PANTS_LOCK_Z[1]))

    # Oberteile über der Weste (Auswahl Oberteil): fertige Kleidungsmodelle (tools/character/clothes, OBJ in mm,
    # Y oben, Vorderseite +Z, auf einer Puppe in A-Pose) – T-Shirt mit Falten, Hoodie (Kapuze unten)
    for name, path, groups, wrist in MODEL_TOPS:
        _import_top(body, skin, co, in_body, name, os.path.join(CLOTHES_DIR, path), groups, wrist)


def _make_body_vest(body, skin, field, hem_z):
    """Ärmellose Impact-Weste: waagerechte gesteppte Kammern, aufgedickt mit neongelbem Futter und
    schwarzer Einfassung, schwarzer Reißverschluss vorne. Materialien: vest_print (im Spiel per Shader:
    Designs, siehe shaders/vest.gdshader), vest_lining, vest_trim, vest_zip (Zähne im selben Shader)."""
    obj = _body_copy(body, "vest", lambda c, w: field(c) < -0.05)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    _iso_cut(bm, field)
    _keep_largest(bm)
    _iso_cut(bm, lambda c: abs(c.x) - ZIP_W, delete=False)    # Kanten für den Reißverschluss
    bmesh.ops.subdivide_edges(bm, edges=list(bm.edges), cuts=1, use_grid_fill=True)   # runde Kammern
    _shell(bm, skin, lambda c: VEST_GAP, VEST_THICK + 0.004, 80)
    # UV: zylindrisch um die Hochachse (1 UV-Einheit = 1 m, Naht hinten), y = Höhe über dem Saum: Muster im Shader
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        angs = [math.atan2(l.vert.co.x, -l.vert.co.y) for l in f.loops]
        wrap = max(angs) - min(angs) > math.pi
        for l, a in zip(f.loops, angs):
            if wrap and a < 0.0:
                a += 2.0 * math.pi
            l[uv].uv = (a * 0.16, l.vert.co.z - hem_z)
    # Reißverschluss vorne in der Mitte (vorne = -Y)
    for f in bm.faces:
        c = f.calc_center_median()
        f.material_index = 3 if abs(c.x) < ZIP_W and c.y < 0.0 else 0
    # Kammern: nach außen wölben, an den Nähten (alle VEST_PITCH) eingezogen
    bm.normal_update()
    for v in bm.verts:
        bulge = pow(abs(math.sin(math.pi * (v.co.z - hem_z) / VEST_PITCH)), 0.4)
        v.co += v.normal * VEST_BULGE * bulge
    obj.data.materials.clear()     # vor to_mesh: clear() setzt die Material-Indizes zurück
    for m in (_new_mat("vest_print", (0.6, 0.5, 0.4), 0.7), _new_mat("vest_lining", (0.93, 0.91, 0.58), 0.8),
              _new_mat("vest_trim", (0.05, 0.05, 0.05), 0.7), _new_mat("vest_zip", (0.03, 0.03, 0.03), 0.4)):
        obj.data.materials.append(m)
    bm.to_mesh(obj.data)
    bm.free()
    sol = obj.modifiers.new("vest_solid", "SOLIDIFY")
    sol.thickness = VEST_THICK
    sol.offset = -1.0
    sol.use_rim = True
    sol.material_offset = 1
    sol.material_offset_rim = 2
    _apply_first(obj, sol)
    print("VEST faces:", len(obj.data.polygons), "zip:", sum(1 for p in obj.data.polygons if p.material_index == 3))
    return obj


_TOP_DY = {}


def _import_top(body, skin, co, in_body, name, path, groups, to_wrist):
    """Kleidungsmodell an den Fahrer anpassen: einlesen (mm -> m), vorne/hinten auf den Rumpf ausrichten, Ärmel
    entlang der Arme des Fahrers umlegen (to_wrist: Bündchen ans Handgelenk), aus dem Körper herausdrücken,
    Skin-Gewichte von der Haut übertragen und an die Armatur hängen. groups: welche OBJ-Gruppen zu diesem Objekt
    gehören (None = alle). UV = Lage auf dem Rumpf in m für Logos im Kleidungs-Shader (x, Höhe; Rücken x + 10,
    Ärmel 20), UV2.x = wie lose der Stoff ist (Abstand zur Haut) für das Flattern."""
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    before = set(bpy.data.objects)
    bpy.ops.wm.obj_import(filepath=path, global_scale=0.001, use_split_groups=True)
    new = [o for o in bpy.data.objects if o not in before]
    keep = [o for o in new if o.type == "MESH" and len(o.data.vertices) > 0
            and (groups is None or any(o.name.endswith(g) for g in groups))]
    for o in new:
        if o not in keep:
            bpy.data.objects.remove(o)
    bpy.context.view_layer.objects.active = keep[0]
    for o in bpy.context.scene.objects:
        o.select_set(o in keep)
    if len(keep) > 1:
        bpy.ops.object.join()
    obj = keep[0]
    obj.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # vorne/hinten: Rumpfmitte der Puppe auf die des Fahrers (Brusthöhe)
    def mid_y(pts):
        sl = [p.y for p in pts if 1.25 < p.z < 1.45 and abs(p.x) < 0.12]
        return (min(sl) + max(sl)) * 0.5
    body_pts = [c for c, w in zip(co, in_body) if w > 0.5]
    if path not in _TOP_DY:          # Kapuze ohne Rumpf: Verschiebung vom Grundteil derselben Datei
        _TOP_DY[path] = mid_y(body_pts) - mid_y([v.co for v in obj.data.vertices])
    dy = _TOP_DY[path]
    for v in obj.data.vertices:
        v.co.y += dy

    # Ärmel umlegen: Achse der Puppe (Schultergelenk -> Mitte des Ärmelendes) auf die Arme des Fahrers
    # (Oberarm, Unterarm zeigt in seiner Ruhepose nach vorne), Querschnitt mitgedreht
    sleeve_side = {}
    for s, k in (("l", 1.0), ("r", -1.0)):
        sh = arm.matrix_world @ arm.data.bones["upperarm_" + s].head_local
        el = arm.matrix_world @ arm.data.bones["lowerarm_" + s].head_local
        wr = arm.matrix_world @ arm.data.bones["hand_" + s].head_local
        cand = [v for v in obj.data.vertices if v.co.x * k > 0.25]
        if not cand:
            continue
        tip = max((v.co - sh).length for v in cand)
        cuff = [v.co for v in cand if (v.co - sh).length > tip - 0.03]
        c = sum(cuff, Vector()) / len(cuff)
        a = (c - sh).normalized()
        lu = (el - sh).length
        du = (el - sh).normalized()
        dl = (wr - el).normalized()
        scale = (lu + (wr - el).length - 0.005) / (c - sh).length if to_wrist else 1.0
        for v in obj.data.vertices:
            if v.co.x * k < 0.1:
                continue
            t = (v.co - sh).dot(a)
            r = (v.co - sh - a * t).length            # Abstand zur Achse: Rumpfseite gehört nicht dazu
            w = min(max(t / 0.08, 0.0), 1.0) * min(max((0.13 - r) / 0.03, 0.0), 1.0)
            if w <= 0.0:
                continue
            w = w * w * (3.0 - 2.0 * w)
            u = t * scale
            b = min(max((u - lu + 0.05) / 0.1, 0.0), 1.0)
            p = sh + du * u if u <= lu else el + dl * (u - lu)
            d = (du * (1.0 - b) + dl * b).normalized()
            mapped = p + a.rotation_difference(d) @ (v.co - sh - a * t)
            v.co = v.co.lerp(mapped, w)
            if w > 0.5:
                sleeve_side[v.index] = t

    if len(obj.data.polygons) > 2000:          # Kapuze (klein, liegt im Nacken) ohne Simulation
        _drape(obj, skin, name, {i for i, t in sleeve_side.items() if t > 0.06})

    # aus dem Körper heraus: nächster Hautpunkt, Abstand entlang dessen Normale (Ärmel mit mehr Luft); unten
    # auch über alle Hosen (der Saum hängt über dem Bund, sonst stach die Hose durch und er sah zerfranst aus)
    pants = [BVHTree.FromPolygons([p.co.copy() for p in o.data.vertices], [q.vertices[:] for q in o.data.polygons])
             for o in bpy.data.objects if o.name in ("boardshorts", "trousers_long", "neoprene")]
    gaps = []
    for _k in range(3):
        gaps = []
        for v in obj.data.vertices:
            loc, n, _f, _d = skin.find_nearest(v.co)
            d = (v.co - loc).dot(n)
            want = SLEEVE_GAP if sleeve_side.get(v.index, -1.0) > 0.04 else TOP_GAP
            if d < want:
                v.co += n * (want - d)
                d = want
            gaps.append(d)
            if v.co.z < 1.12:
                over = OVER_PANTS + HEM_FLARE * min(max((1.08 - v.co.z) / 0.1, 0.0), 1.0)   # zum Saum hin weiter weg
                for tree in pants:
                    ploc, pn, _pf, pd = tree.find_nearest(v.co)
                    if ploc is None or pd > 0.06:
                        continue
                    if pn.dot(n) < 0.0:          # Innenseite der Hose (Stoffdicke): Normale zeigt nach innen
                        pn = -pn
                    if (v.co - ploc).dot(pn) < over:
                        v.co += pn * (over - (v.co - ploc).dot(pn))
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    # offene Ränder (Saum, Ärmel, Kragen) entlang der Kante glätten: im Modell gezackt, sah zerfranst aus
    bm.verts.ensure_lookup_table()
    rim = {v: [e.other_vert(v) for e in v.link_edges if e.is_boundary] for v in bm.verts if v.is_boundary}
    print("  rim verts:", len(rim))
    for _k in range(RIM_SMOOTH):
        new = {v: v.co.lerp(sum((o.co for o in nb), Vector()) / len(nb), 0.5) for v, nb in rim.items() if len(nb) == 2}
        for v, c in new.items():
            v.co = c
    while len(bm.loops.layers.uv) > 1:
        bm.loops.layers.uv.remove(bm.loops.layers.uv[-1])
    uv0 = bm.loops.layers.uv[0] if len(bm.loops.layers.uv) else bm.loops.layers.uv.new("UVMap")
    fl = bm.loops.layers.uv.new("flutter")
    bm.verts.ensure_lookup_table()
    bm.normal_update()
    for f in bm.faces:
        f.smooth = True
        sleeve = all(sleeve_side.get(l.vert.index, -1.0) > 0.02 for l in f.loops)
        back = f.normal.y > 0.0                  # vorne = -Y
        for l in f.loops:
            l[uv0].uv = (20.0, 0.0) if sleeve else (l.vert.co.x + (10.0 if back else 0.0), l.vert.co.z)
            l[fl].uv = (min(max((gaps[l.vert.index] - 0.012) / 0.04, 0.0), 1.0), 0.0)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.materials.clear()
    obj.data.materials.append(_new_mat(name, (0.9, 0.9, 0.9), 0.85))
    sol = obj.modifiers.new(name + "_solid", "SOLIDIFY")      # Stoffdicke: Kanten geschlossen
    sol.thickness = SHORTS_THICK
    sol.offset = -1.0
    sol.use_rim = True
    _apply_first(obj, sol)

    # Skin-Gewichte von der Haut (Kopie ohne Helfer, nur Knochen-Gruppen). Ärmel nur von der Arm-Haut (sonst
    # nehmen die Innenseiten die Gewichte vom Brustkorb und der Arm sticht durch); Bein-Gewichte am Saum aufs
    # Becken (sonst ziehen die Beine in der Hocke den Saum in Fetzen)
    src = _body_copy(body, "weights_src", lambda c, w: False)
    src_arm = _body_copy(body, "weights_src_arm", lambda c, w: w < 0.5)
    for g in src.vertex_groups:
        obj.vertex_groups.new(name=g.name)
    in_sleeve = [i for i, t in sleeve_side.items() if t > 0.02]
    obj.vertex_groups.new(name="_sleeve").add(in_sleeve, 1.0, "REPLACE")
    for source, group in ((src, ""), (src_arm, "_sleeve")):
        dt = obj.modifiers.new("weights", "DATA_TRANSFER")
        dt.object = source
        dt.use_vert_data = True
        dt.data_types_verts = {"VGROUP_WEIGHTS"}
        dt.vert_mapping = "POLYINTERP_NEAREST"
        dt.layers_vgroup_select_src = "ALL"
        dt.layers_vgroup_select_dst = "NAME"
        dt.vertex_group = group
        dt.mix_mode = "REPLACE"
        _apply_first(obj, dt)
        bpy.data.objects.remove(source)
    obj.vertex_groups.remove(obj.vertex_groups["_sleeve"])
    _lock_to_pelvis(obj, lambda c: 1.0)
    obj.parent = arm
    am = obj.modifiers.new("Armature", "ARMATURE")
    am.object = arm
    print("TOP", name, "verts:", len(obj.data.vertices), "sleeve verts:", len(in_sleeve))
    return obj


def _lock_to_pelvis(obj, amount) -> None:
    """Bein-Gewichte (Anteil amount(lage)) aufs Becken verschieben."""
    legs = {obj.vertex_groups[n].index for n in ("thigh_l", "thigh_r", "calf_l", "calf_r", "foot_l", "foot_r")
            if n in obj.vertex_groups}
    pelvis = obj.vertex_groups["pelvis"]
    for v in obj.data.vertices:
        a = amount(v.co)
        if a <= 0.0:
            continue
        moved = 0.0
        for g in v.groups:
            if g.group in legs and g.weight > 0.0:
                moved += g.weight * a
                g.weight *= 1.0 - a
        if moved > 0.0:
            pelvis.add([v.index], moved, "ADD")


def _drape(obj, skin, name, pinned) -> None:
    """Oberteil per Stoffsimulation auf Körper, Weste und Hosen fallen lassen und das Ergebnis einfrieren: erst
    aufblähen (ganz außerhalb von Weste und Körper), dann DRAPE_FRAMES Bilder Schwerkraft + leichtes Zusammenziehen
    (DRAPE_SHRINK) mit Kollision. Die gebackene Simulation wird als blender/drape_<name>.blend gespeichert
    (zum Ansehen/Abspielen in Blender)."""
    vest = bpy.data.objects.get("vest")
    colliders = [o for o in bpy.data.objects
                 if o.type == "MESH" and (o.name.endswith(".body") or o.name in ("boardshorts", "trousers_long"))]
    hull = None
    if vest:                 # Weste nur als Außenhülle (einlagig): durch die zweilagige rutschte der Stoff durch
        hull = vest.copy()
        hull.data = vest.data.copy()
        hull.name = "drape_vest_hull"
        vest.users_collection[0].objects.link(hull)
        bm = bmesh.new()
        bm.from_mesh(hull.data)
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index in (1, 2)], context="FACES")
        bm.to_mesh(hull.data)
        bm.free()
        colliders.append(hull)
    vest_tree = None
    if vest:
        vest_tree = BVHTree.FromPolygons([v.co.copy() for v in vest.data.vertices], [p.vertices[:] for p in vest.data.polygons])
    def over_vest(extra):
        """Punkte mindestens extra über die Außenseite der Weste (Strahl von der Haut nach außen, letzter
        Treffer) bzw. über die Haut schieben."""
        for v in obj.data.vertices:
            loc, n, _f, _d = skin.find_nearest(v.co)
            target = extra
            if vest_tree:
                o = loc + n * 0.001
                for _k in range(8):
                    hit = vest_tree.ray_cast(o, n, 0.1)
                    if hit[0] is None:
                        break
                    target = max(target, (hit[0] - loc).dot(n) + extra)
                    o = hit[0] + n * 0.0005
            d = (v.co - loc).dot(n)
            if d < target:
                v.co += n * (target - d)

    over_vest(DRAPE_START)            # aufblähen

    scn = bpy.context.scene
    scn.frame_start = 1
    scn.frame_end = DRAPE_FRAMES
    scn.frame_set(1)
    start = [v.co.copy() for v in obj.data.vertices]
    for c in colliders:
        c.modifiers.new("collision", "COLLISION")
        c.collision.thickness_outer = 0.008 if c is hull else 0.004   # Weste: über die Kammern hinweg
        c.collision.cloth_friction = 8.0
    pin = obj.vertex_groups.new(name="_pin")      # Ärmel sind schon auf die Arme gelegt: bleiben, wie sie sind
    pin.add(list(pinned), 1.0, "REPLACE")
    cl = obj.modifiers.new("drape", "CLOTH")
    s = cl.settings
    s.vertex_group_mass = "_pin"
    s.quality = 8
    s.mass = 0.15
    s.air_damping = 5.0
    s.tension_stiffness = 40.0
    s.compression_stiffness = 40.0
    s.shear_stiffness = 20.0
    s.bending_stiffness = 1.0
    s.shrink_min = DRAPE_SHRINK
    cc = cl.collision_settings
    cc.distance_min = 0.004
    cc.collision_quality = 4
    cc.use_self_collision = True
    cc.self_distance_min = 0.003
    pc = cl.point_cache
    pc.frame_start = 1
    pc.frame_end = DRAPE_FRAMES
    with bpy.context.temp_override(scene=scn, active_object=obj, object=obj, point_cache=pc):
        bpy.ops.ptcache.bake(bake=True)
    scn.frame_set(DRAPE_FRAMES)
    os.makedirs(DRAPE_DIR, exist_ok=True)
    path = os.path.join(DRAPE_DIR, "drape_" + name + ".blend")
    bpy.context.preferences.filepaths.save_version = 0      # keine .blend1-Sicherung
    bpy.ops.wm.save_as_mainfile(filepath=path, copy=True)
    print("SIM", name, "->", path)
    _apply_first(obj, cl)
    obj.vertex_groups.remove(obj.vertex_groups["_pin"])
    for c in colliders:
        c.modifiers.remove(c.modifiers["collision"])
    if hull:
        bpy.data.objects.remove(hull)
    # Ausreißer begrenzen: Verschiebung je Punkt höchstens DRAPE_MAX_MOVE, Verschiebungsfeld geglättet
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    disp = [v.co - start[v.index] for v in bm.verts]
    nbs = [[e.other_vert(v).index for e in v.link_edges] for v in bm.verts]
    for _k in range(4):
        disp = [(d + sum((disp[j] for j in nb), Vector())) / (1 + len(nb)) for d, nb in zip(disp, nbs)]
    for v, d in zip(bm.verts, disp):
        v.co = start[v.index] + (d.normalized() * DRAPE_MAX_MOVE if d.length > DRAPE_MAX_MOVE else d)
    bm.to_mesh(obj.data)
    bm.free()
    over_vest(DRAPE_OVER_VEST)        # wo der Stoff durch die Weste gerutscht ist: wieder darüber
    scn.frame_set(1)


def _make_cloth(body, skin, name, field, gap, min_gap, iters, mats, thick, loose, drop=None) -> None:
    """Kleidungsstück aus der Haut, wo field > 0, gap(lage) über der Haut.
    loose(lage) = wie lose der Stoff dort ist (0 = liegt an, 1 = flattert frei) -> UV2.x für den Kleidungs-Shader
    im Spiel (shaders/cloth.gdshader)."""
    obj = _body_copy(body, name, drop or (lambda c, w: w > 0.05 or field(c) < -0.06))
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    _iso_cut(bm, field)
    _keep_largest(bm)
    for f in bm.faces:
        f.material_index = 0
    _shell(bm, skin, gap, min_gap, iters)
    while len(bm.loops.layers.uv) > 1:
        bm.loops.layers.uv.remove(bm.loops.layers.uv[-1])
    fl = bm.loops.layers.uv.new("flutter")
    for f in bm.faces:
        for l in f.loops:
            c = l.vert.co
            l[fl].uv = (loose(c), 0.0)
    obj.data.materials.clear()
    for m in mats:
        obj.data.materials.append(m)
    bm.to_mesh(obj.data)
    bm.free()
    sol = obj.modifiers.new(name + "_solid", "SOLIDIFY")
    sol.thickness = thick
    sol.offset = -1.0
    sol.use_rim = True
    _apply_first(obj, sol)
    print("CLOTH", name, "faces:", len(obj.data.polygons))


def _make_skin_part(body, name, inside, drop) -> None:
    """Haut-Stück als eigenes Objekt, das das Spiel je nach Kleidung ausblendet (legs_lower unter langer Hose /
    Neopren, skin_arm_* unter den Ärmeln). Nimmt alle Flächen mit einem Vertex, für den inside(lage) gilt
    (dieselben Vertices blendet die Maske am Körper aus); drop(lage, arm_gewicht) = gar nicht erst kopieren."""
    obj = _body_copy(body, name, drop)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    doomed = [f for f in bm.faces if not any(inside(v.co) for v in f.verts)]
    bmesh.ops.delete(bm, geom=doomed, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    print("SKIN PART", name, "faces:", len(obj.data.polygons))


def _shell(bm, skin, gap, min_gap, iters) -> None:
    """Haut-Kopie zur Stoff-Schale: erst die Haut glätten (Muskeln, Brustwarzen, Nabel, Mulden verschwinden),
    dann um gap(lage) entlang der geglätteten Normalen nach außen und auf Mindestabstand min_gap zur echten Haut
    drücken.
    Ränder glätten nur entlang des Randes."""
    bm.verts.index_update()
    nbs = [[e.other_vert(v) for e in v.link_edges if e.is_boundary or not v.is_boundary] for v in bm.verts]

    def smooth(k):
        new = []
        for v, nb in zip(bm.verts, nbs):
            if not nb:
                new.append(v.co.copy())
                continue
            step = (sum((o.co for o in nb), Vector()) / len(nb) - v.co) * k
            if v.is_boundary and len(nb) == 2:
                # offener Rand (Saum, Ärmel): nur entlang des Randes gleiten, sonst zieht er sich wie ein
                # Bündchen zusammen
                t = (nb[1].co - nb[0].co).normalized()
                step = t * step.dot(t)
            new.append(v.co + step)
        for v, c in zip(bm.verts, new):
            v.co = c

    def depth(v, tree=skin):
        """Abstand zur Haut entlang der eigenen Normalen (negativ = unter der Haut). Strahlen statt nächstem
        Punkt: in Mulden (Nabel) zieht sonst die Muldenwand die Schale hinein."""
        hit = tree.ray_cast(v.co, v.normal, 0.08)
        if hit[0] is not None and hit[1].dot(v.normal) > 0.0:      # Haut von innen getroffen: darunter
            return -hit[3]
        hit = tree.ray_cast(v.co, -v.normal, 0.08)
        if hit[0] is not None and hit[1].dot(v.normal) > 0.0:      # Haut darunter (nicht ein anderes Bein)
            return hit[3]
        return 0.08

    def push_out():
        bm.normal_update()
        for v in bm.verts:
            d = depth(v)
            if d < min_gap:
                v.co += v.normal * (min_gap - d)

    for _i in range(iters):
        smooth(0.5)
    # Abstand: gap plus das, was die Glättung nach innen geschrumpft hat (nur weiträumig ausgeglichen, sonst
    # kämen Brustwarzen wieder durch; Mulden wie der Nabel werden nicht nachgezeichnet)
    bm.normal_update()
    off = [gap(v.co) - min(depth(v), 0.0) for v in bm.verts]
    for _i in range(20):
        off = [sum(off[o.index] for o in nb) / len(nb) if nb else t for t, nb in zip(off, nbs)]
    for v, t in zip(bm.verts, off):
        v.co += v.normal * t
    for _i in range(3):
        push_out()
        smooth(0.3)
    push_out()


def _mixed_coords(me):
    """Lage der Vertices mit allen Shape Keys (MakeHuman-Körperform)."""
    co = [v.co.copy() for v in me.vertices]
    if me.shape_keys:
        for kb in me.shape_keys.key_blocks[1:]:
            if kb.mute or kb.value == 0.0:
                continue
            rel = kb.relative_key.data
            for i, d in enumerate(kb.data):
                co[i] += kb.value * (d.co - rel[i].co)
    return co


def _group_weights(obj, name):
    g = obj.vertex_groups[name].index
    return [next((e.weight for e in v.groups if e.group == g), 0.0) for v in obj.data.vertices]


def _arm_weights(obj):
    groups = {g.index for g in obj.vertex_groups if g.name.split("_")[0] in ARM_BONES}
    return [sum(e.weight for e in v.groups if e.group in groups) for v in obj.data.vertices]


def _body_copy(body, name, drop):
    """Kopie des Körpers mit angewandter Körperform, ohne Helfer, Masken und Nicht-Knochen-Gruppen;
    drop(lage, arm_gewicht) = Vertex gleich weglassen."""
    co = _mixed_coords(body.data)
    arm_w = _arm_weights(body)
    in_body = _group_weights(body, "body")
    obj = body.copy()
    obj.data = body.data.copy()
    obj.name = name
    body.users_collection[0].objects.link(obj)
    obj.shape_key_clear()
    for v, c in zip(obj.data.vertices, co):
        v.co = c
    for m in list(obj.modifiers):
        if m.type != "ARMATURE":
            obj.modifiers.remove(m)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    for g in list(obj.vertex_groups):
        if g.name not in arm.data.bones:
            obj.vertex_groups.remove(g)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    doomed = [bm.verts[i] for i, c in enumerate(co) if in_body[i] < 0.5 or drop(c, arm_w[i])]
    bmesh.ops.delete(bm, geom=doomed, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    return obj


def _iso_cut(bm, field, delete=True) -> None:
    """Schneidet das Netz entlang field(lage) = 0 (Kanten werden genau dort geteilt -> glatte Kante statt
    Zacken entlang der Maschen) und löscht mit delete die Seite field < 0. Gewichte werden interpoliert."""
    val = {v: field(v.co) for v in bm.verts}
    zero = set()
    for e in list(bm.edges):
        a, b = e.verts
        fa, fb = val[a], val[b]
        if (fa < 0.0) == (fb < 0.0):
            continue
        t = min(max(fa / (fa - fb), 0.02), 0.98)
        target = a.co.lerp(b.co, t)
        _e, nv = bmesh.utils.edge_split(e, a, t)
        nv.co = target
        val[nv] = 0.0
        zero.add(nv)
    for f in list(bm.faces):
        zs = [l.vert for l in f.loops if l.vert in zero]
        if len(zs) == 2 and not any(e for e in zs[0].link_edges if e.other_vert(zs[0]) is zs[1]):
            bmesh.utils.face_split(f, zs[0], zs[1])
    if delete:
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v not in zero and val[v] < 0.0], context="VERTS")


def _keep_largest(bm) -> None:
    """Nur das größte zusammenhängende Stück behalten (Reste zwischen den Schnitten weg)."""
    seen = set()
    parts = []
    for v in bm.verts:
        if v in seen:
            continue
        part = [v]
        seen.add(v)
        i = 0
        while i < len(part):
            for e in part[i].link_edges:
                o = e.other_vert(part[i])
                if o not in seen:
                    seen.add(o)
                    part.append(o)
            i += 1
        parts.append(part)
    parts.sort(key=len)
    bmesh.ops.delete(bm, geom=[v for p in parts[:-1] for v in p], context="VERTS")


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:]
    build(argv[0], argv[1])
