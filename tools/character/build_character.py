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
import numpy as np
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
        export_vertex_color="ACTIVE",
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
VEST_MIN = 0.014        # Außenseite überall mindestens so weit über der Haut
VEST_THICK = 0.024      # Dicke Neopren + Schaum: die Außenform bleibt, das Polster geht nach innen bis fast auf die Haut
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
CLOTHES_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "clothes")    # Kapuze des Hoodies (Low_Hoodie.obj)
# Oberteile (alle aus der Haut, _make_shirt; Falten und Nähte macht shaders/cloth.gdshader). Weste nie eingerechnet: über
# ihr getragene Teile tun nur so, im Spiel ist sie dann ausgeblendet. Maße in m:
#  hem = Saum über dem Becken-Gelenk, sleeve = Ärmellänge (Anteil Oberarm, bei wrist ganzer Arm), neck = Kragen-Ebene über
#  dem Halsgelenk, tilt = nach vorne so steil abfallend, chest/belly = Luft an Brust und Bauch, arm = Luft am Ärmel
#  [Schulter, Ende bzw. Mitte], cuff = Bündchen, weights = so oft werden die Skin-Gewichte geglättet, smooth = so oft wird die Haut-Kopie geglättet (Muskeln verschwinden)
SHIRTS = {
    "top_longsleeve": dict(hem=-0.045, sleeve=1.0, wrist=True, neck=0.004, tilt=0.5, chest=0.006, belly=0.022, arm=(0.007, 0.014), cuff=0.005, smooth=12),
    "top_shirt": dict(hem=-0.03, sleeve=0.62, wrist=False, neck=0.004, tilt=0.5, chest=0.006, belly=0.022, arm=(0.007, 0.017), smooth=12),
    "top_tee": dict(hem=-0.055, sleeve=0.80, wrist=False, neck=-0.004, tilt=0.55, chest=0.011, belly=0.027, arm=(0.008, 0.024), smooth=22, weights=8),
    "top_hoodie": dict(hem=-0.05, sleeve=1.0, wrist=True, neck=0.045, tilt=0.25, chest=0.017, belly=0.030, arm=(0.009, 0.024), cuff=0.007, smooth=30, weights=15,
                       pocket=True),
}
POCKET = (0.07, 0.23, 0.15, 0.085)      # Bauchtasche: unten/oben über dem Saum, halbe Breite unten/oben ...
POCKET_GAP = 0.005      # ... so weit vor dem Stoff
POCKET_MARK = 2.0       # Kennung der Tasche beim Randabstand (größer als jeder echte Abstand), im Netz dann 0,2 + Abstand
HOOD_DOWN = 0.012       # Kapuze so viel tiefer als im Modell (Kragen des Hoodies reicht hinein)
AO_RAYS = 40            # Umgebungsschatten: Strahlen je Punkt ...
AO_DIST = 0.12          # ... m, so weit wird gesucht
SHIRT_CLEAR = 0.005     # nach dem Bauen überall mindestens so weit über der Haut ...
SHIRT_OVER_PANTS = 0.011    # ... und über den Hosen
SHIRT_UNDER = 0.010     # m: so weit reicht das Longsleeve noch unter die Weste
SHIRT_THICK = 0.002
SHIRT_BAND = 0.09       # m: bis so weit vom Rand steht der Abstand in UV2.y (Bündchen und Nähte im Shader)
PANTS_LOCK = 0.4        # Anteil der Bein-Gewichte der Hosen, der unter dem Oberteil-Saum aufs Becken geht ...
PANTS_LOCK_Z = (0.86, 1.0)    # ... ab dieser Höhe beginnend, voll ab der zweiten
WEIGHT_SMOOTH = 15      # so oft werden die Skin-Gewichte der Kapuze geglättet
RIM_SMOOTH = 12         # so oft werden die offenen Ränder der Kapuze entlang der Kante geglättet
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

    # Oberteile: Longsleeve schaut unter der Weste heraus, Funktionsshirt ohne Weste, T-Shirt und Hoodie „über“ der Weste
    for name in SHIRTS:
        _make_shirt(body, skin, name, *((hem_z, vest_f) if name == "top_longsleeve" else ()))
    _import_hood(body, skin, co, in_body)
    _bake_ao(co, polys, ["boardshorts", "trousers_long", "neoprene", "top_hood_off"] + list(SHIRTS))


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
    _shell(bm, skin, lambda c: VEST_GAP, VEST_MIN, 80)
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
    outer = len(obj.data.vertices)
    _apply_first(obj, sol)
    _calm_lining(obj.data, outer)
    print("VEST faces:", len(obj.data.polygons), "zip:", sum(1 for p in obj.data.polygons if p.material_index == 3))
    return obj


def _calm_lining(me, outer) -> None:
    """Innenseite der Weste neu setzen: Punkt outer + i liegt hinter Außenpunkt i, aber entlang stark geglätteter Normalen. Mit den
    eigenen Normalen überschlägt sich das dicke Futter in Falten (Gesäßfalte, Schulter) und sticht am Rand heraus."""
    n = len(me.vertices)
    assert n == 2 * outer, "SOLIDIFY: Punkte nicht paarweise"
    co = np.empty(n * 3)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    e = np.empty(len(me.edges) * 2, int)
    me.edges.foreach_get("vertices", e)
    e = e.reshape(-1, 2)
    rim = e[(e[:, 0] % outer == e[:, 1] % outer)][:, 0] % outer      # Kanten außen-innen gibt es nur am Rand
    e = e[(e < outer).all(1)]
    d = np.zeros((outer, 3))
    for f in me.polygons:
        if all(i < outer for i in f.vertices):
            d[list(f.vertices)] += np.array(f.normal) * f.area
    d /= np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9)
    hem = rim[co[rim, 2] < co[:outer, 2].min() + 0.03]
    for _i in range(40):
        s = d.copy()
        np.add.at(s, e[:, 0], d[e[:, 1]])
        np.add.at(s, e[:, 1], d[e[:, 0]])
        s[hem, 2] = 0.0                               # Saum: waagrecht nach innen
        d = s / np.maximum(np.linalg.norm(s, axis=1, keepdims=True), 1e-9)
    low = co[:outer, 2].min()
    d[:, 2] *= np.clip((co[:outer, 2] - low - 0.02) / 0.05, 0.0, 1.0)
    co[outer:] = co[:outer] - d * VEST_THICK
    near = co[outer:, 2] < low + 0.05                 # Futter am Saum etwas höher als die Außenseite, schaut nirgends heraus
    co[outer:, 2] += np.where(near, 0.004, 0.0)
    me.vertices.foreach_set("co", co.ravel())
    me.update()


def _push_over(bm, skin, pelvis, on_arm, clear) -> None:
    """Oberteil überall mindestens clear über die Haut und SHIRT_OVER_PANTS über alle Hosen schieben – geprüft auch auf
    Kanten- und Flächenmitten, ein grobes Netz senkt sich dazwischen ein und die Hose blitzte durch."""
    waist = pelvis.z + 0.075
    pants = [BVHTree.FromPolygons([p.co.copy() for p in o.data.vertices], [q.vertices[:] for q in o.data.polygons])
             for o in bpy.data.objects if o.name in ("boardshorts", "trousers_long", "neoprene")]

    def hips(c):
        return c.z < waist + 0.02 and not on_arm(c)

    def outward(c, n):     # an der Hüfte waagrecht von der Körpermitte weg: Normalen falten sich in der Gesäßfalte ein
        return Vector((c.x, c.y - pelvis.y, 0.0)).normalized() if hips(c) else n

    def missing(c, n):     # so viel fehlt an der Stelle c bis zum Mindestabstand (entlang n)
        need = 0.0
        if not hips(c):
            loc, sn, _f, _d = skin.find_nearest(c)
            need = clear - (c - loc).dot(sn) if loc and sn.dot(n) > 0.0 else 0.0
        else:
            for tree in pants:
                hit = tree.ray_cast(c + n * 0.03, -n, 0.06)      # von außen auf die Hose
                if hit[0] is not None:
                    need = max(need, SHIRT_OVER_PANTS - (c - hit[0]).dot(n))
        return min(need, 0.03)

    for _k in range(8):
        bm.normal_update()
        push = {}
        spots = [((v,), v.co, v.normal) for v in bm.verts]
        spots += [(e.verts, (e.verts[0].co + e.verts[1].co) * 0.5, (e.verts[0].normal + e.verts[1].normal).normalized()) for e in bm.edges]
        spots += [(g.verts, g.calc_center_median(), g.normal) for g in bm.faces]
        for vs, c, n in spots:
            m = missing(c, outward(c, n))
            if m > 0.0:
                for v in vs:
                    push[v] = max(push.get(v, 0.0), m)
        if not push:
            break
        for v, m in push.items():
            v.co += outward(v.co, v.normal) * m


def _bake_ao(co, polys, names) -> None:
    """Umgebungsschatten (Achsel, Schritt, unter Tasche und Kapuze) je Punkt ausrechnen: Anteil der Strahlen nach außen,
    die in AO_DIST nichts treffen -> Punktfarbe (rot), der Kleidungs-Shader dunkelt damit ab."""
    rays = []
    for i in range(AO_RAYS):               # gleichmäßig über die Halbkugel (Fibonacci), Mitte dichter
        z = math.sqrt((i + 0.5) / AO_RAYS)
        r, a = math.sqrt(1.0 - z * z), i * 2.39996
        rays.append(Vector((r * math.cos(a), r * math.sin(a), z)))
    for name in names:
        obj = bpy.data.objects[name]
        me = obj.data
        pts, faces = list(co), [tuple(p) for p in polys]
        for o in [obj] + ([bpy.data.objects["top_hood_off"]] if name == "top_hoodie" else []) + ([bpy.data.objects["top_hoodie"]] if name == "top_hood_off" else []):
            n0 = len(pts)
            pts += [v.co.copy() for v in o.data.vertices]
            faces += [tuple(n0 + i for i in p.vertices) for p in o.data.polygons]
        tree = BVHTree.FromPolygons(pts, faces)
        val = []
        for v in me.vertices:
            n = v.normal
            q = Vector((0.0, 0.0, 1.0)).rotation_difference(n)
            free = 0.0
            for d in rays:
                hit = tree.ray_cast(v.co + n * 0.004, q @ d, AO_DIST)
                free += 1.0 if hit[0] is None else hit[3] / AO_DIST
            val.append(max(free / AO_RAYS, 0.3))      # nie ganz schwarz: mit gehobenen Armen liegt die Achsel offen
        nbs = [[] for _v in me.vertices]
        for e in me.edges:
            a, b = e.vertices
            nbs[a].append(b)
            nbs[b].append(a)
        for _i in range(6):
            val = [0.5 * x + 0.5 * sum(val[j] for j in nb) / len(nb) if nb else x for x, nb in zip(val, nbs)]
        att = me.color_attributes.new("ao", "FLOAT_COLOR", "POINT")
        for d, x in zip(att.data, val):
            d.color = (x, x, x, 1.0)
        me.color_attributes.active_color = att
        print("AO", name, "min %.2f mittel %.2f" % (min(val), sum(val) / len(val)))


def _add_pocket(bm, edge, hem_z) -> None:
    """Bauchtasche des Hoodies: Stück der Vorderseite verdoppelt und davor gesetzt; seitlich schräge Eingriffe."""
    z0, z1, w0, w1 = POCKET

    def inside(c):
        t = (c.z - hem_z - z0) / (z1 - z0)
        side = w0 if t < 0.35 else w0 + (w1 - w0) * (t - 0.35) / 0.65
        return min(c.z - hem_z - z0, hem_z + z1 - c.z, side - abs(c.x)) if c.y < 0.0 else -0.05

    # Randabstand als Punkt-Attribut mitgeben: angefügte Punkte füllen freie Plätze, die Reihenfolge stimmt danach nicht mehr
    # (eine neue Ebene macht die BMVert-Schlüssel ungültig, darum vorher auslesen)
    dist = [edge[v] for v in bm.verts]
    mark = bm.verts.layers.float.new("edge")
    for v, d in zip(bm.verts, dist):
        v[mark] = d
    part = bmesh.new()
    me = bpy.data.meshes.new("pocket")
    bm.to_mesh(me)
    part.from_mesh(me)
    _iso_cut(part, inside)
    _keep_largest(part)
    part.normal_update()
    normals = [v.normal.copy() for v in part.verts]
    for v, n in zip(part.verts, normals):
        # Rand liegt an, die Mitte steht etwas vor (schwerer Stoff)
        v.co += n * (0.002 + POCKET_GAP * min(max(inside(v.co) / 0.02, 0.0), 1.0))
    pm = part.verts.layers.float["edge"]
    for v in part.verts:
        v[pm] = max(inside(v.co), 0.0) + POCKET_MARK     # Kennung im Shader: eigene Naht, kein Bündchen
    part.to_mesh(me)
    part.free()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)
    mark = bm.verts.layers.float["edge"]
    edge.clear()
    for v in bm.verts:
        edge[v] = v[mark]


def _make_shirt(body, skin, name, vest_hem=None, under=None) -> None:
    """Oberteil aus der Haut (Skin-Gewichte wie die Haut darunter), Maße in SHIRTS. vest_hem = Unterkante der Weste, wenn es
    darunter getragen wird (dort ganz eng), under(lage) = Tiefe unter der Weste (was sie sicher verdeckt, fällt weg).
    UV: Rumpf Lage in m (x, Höhe; Rücken x + 10) für Logos im Kleidungs-Shader, Ärmel 20 + Winkel, Weg auf dem Arm;
    UV2 = wie lose der Stoff ist, Abstand zum nächsten Rand (Naht, Bündchen)."""
    cfg = SHIRTS[name]
    to_wrist = cfg["wrist"]
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")

    def bone(n):
        return arm.matrix_world @ arm.data.bones[n].head_local

    neck = bone("neck_01")
    sh, el, wr = bone("upperarm_l"), bone("lowerarm_l"), bone("hand_l")
    du, dl = (el - sh).normalized(), (wr - el).normalized()
    lu, ll = (el - sh).length, (wr - el).length
    belly = bone("spine_02").z
    waist = bone("pelvis").z + 0.075                  # Hosenbund (waist_z in _body_clothes)
    hem_z = bone("pelvis").z + cfg["hem"]

    def bend(d):           # am Ellbogen weich vom Ober- auf den Unterarm wechseln, sonst reißen die Falten dort ab
        t = min(max(d / 0.05 + 0.5, 0.0), 1.0)
        return t * t * (3.0 - 2.0 * t)

    def along(c):          # Weg auf dem Arm (0 = Schultergelenk), gespiegelt gerechnet
        p = Vector((abs(c.x), c.y, c.z))
        a, b = (p - sh).dot(du), (p - el).dot(dl)
        d1 = (p - sh - du * min(max(a, 0.0), lu)).length
        d2 = (p - el - dl * min(max(b, 0.0), ll)).length
        w = bend(d1 - d2)
        return a * (1.0 - w) + (lu + b) * w

    end = (lu + ll - 0.012) if to_wrist else lu * cfg["sleeve"]

    def on_arm(c):         # sicher am Arm und nicht am Rumpf (Hände hängen tiefer als der Saum)
        return abs(c.x) > sh.x + 0.05

    def collar(c):         # Abstand unter der Kragen-Ebene, nur rund um den Hals
        return neck.z + cfg["neck"] + (c.y - neck.y) * cfg["tilt"] - c.z if math.hypot(c.x, c.y - neck.y) < 0.13 else 1.0

    def field(c):
        if c.z > neck.z + 0.06:                       # Kopf (bei Kindern breiter als die Schultern)
            return -1.0
        if on_arm(c):
            return end - along(c)
        return min(c.z - hem_z, collar(c))

    def ramp(v, a, b):
        t = min(max((v - a) / (b - a), 0.0), 1.0)
        return t * t * (3.0 - 2.0 * t)

    def gap(c):
        if on_arm(c):
            t = along(c)
            a, b = cfg["arm"]
            if to_wrist:   # locker, am Bündchen wieder eng
                return a + (b - a) * ramp(t, 0.03, 0.15) - (b - cfg["cuff"]) * ramp(t, end - 0.06, end - 0.02)
            return a + (b - a) * ramp(t, 0.0, end)
        chest, low = cfg["chest"], cfg["belly"]
        if not vest_hem:
            # Kragen liegt am Hals an, am Bauch weiter
            return chest - (chest - 0.005) * ramp(collar(c), 0.05, 0.0) + (low - chest) * ramp(c.z, belly + 0.16, belly)
        # unter der Weste schon über den Hosenbund, darunter weiter ausgestellt
        return chest + 0.008 * ramp(c.z, waist + 0.04, waist + 0.01) \
            + (low - chest - 0.008) * ramp(c.z, vest_hem + 0.005, hem_z + 0.03)

    obj = _body_copy(body, name, lambda c, w: field(c) < -0.06)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    _iso_cut(bm, field)
    _keep_largest(bm)
    edge = {v: field(v.co) for v in bm.verts}         # Abstand zum nächsten Rand (Saum, Kragen, Ärmelende), vor dem Verschieben
    _shell(bm, skin, gap, 0.004, cfg["smooth"])
    _push_over(bm, skin, bone("pelvis"), on_arm, SHIRT_CLEAR)
    for v in bm.verts:                                # Saum gerade abschneiden
        if v.is_boundary and not on_arm(v.co) and v.co.z < belly:
            v.co.z = hem_z
    if cfg.get("pocket"):
        _add_pocket(bm, edge, hem_z)
    while len(bm.loops.layers.uv) > 1:
        bm.loops.layers.uv.remove(bm.loops.layers.uv[-1])
    uv0 = bm.loops.layers.uv[0]
    fl = bm.loops.layers.uv.new("flutter")
    bm.normal_update()
    arms = {obj.vertex_groups[g.name].index for g in obj.vertex_groups if g.name.split("_")[0] in ARM_BONES}
    dv = bm.verts.layers.deform.verify()
    arm_w = {v: sum(w for g, w in v[dv].items() if g in arms) for v in bm.verts}
    for f in bm.faces:
        f.material_index = 0
        f.smooth = True
        sleeve_f = all(arm_w[l.vert] > 0.5 for l in f.loops)
        back = f.normal.y > 0.0
        for l in f.loops:
            c = l.vert.co
            # Ärmel: 20 + Winkel um den Arm (0..1), Weg auf dem Arm (für die Falten im Shader)
            if sleeve_f:
                t = along(c)
                p = Vector((abs(c.x), c.y, c.z))
                w = bend(t - lu)
                p -= (sh + du * t).lerp(el + dl * (t - lu), w)
                ang = abs(math.atan2(p.y, p.dot(du.lerp(dl, w).cross(Vector((0.0, 1.0, 0.0))).normalized()))) / math.pi    # ohne Naht (gespiegelt)
                l[uv0].uv = (20.0 + ang, t)
            else:
                l[uv0].uv = (c.x + (10.0 if back else 0.0), c.z)
            if on_arm(c):
                loose = 0.25 * ramp(along(c), 0.05, 0.2) if to_wrist else 0.5 * ramp(along(c), 0.03, end)
            else:
                loose = ramp(c.z, vest_hem - 0.005, hem_z) if vest_hem else 0.8 * ramp(c.z, belly + 0.1, hem_z)
            e = edge[l.vert]
            l[fl].uv = (loose, 0.2 + min(e - POCKET_MARK, SHIRT_BAND) if e >= POCKET_MARK else min(max(e, 0.0), SHIRT_BAND))
    if under:              # unsichtbar unter der Weste: weglassen, sonst stach es in Posen durch sie hindurch
        gone = [f for f in bm.faces if min(under(v.co) for v in f.verts) > SHIRT_UNDER]
        bmesh.ops.delete(bm, geom=gone, context="FACES")
    obj.data.materials.clear()
    obj.data.materials.append(_new_mat(name, (0.9, 0.9, 0.9), 0.85))
    bm.to_mesh(obj.data)
    bm.free()
    sol = obj.modifiers.new(name + "_solid", "SOLIDIFY")
    sol.thickness = SHIRT_THICK
    sol.offset = -1.0
    sol.use_rim = True
    _apply_first(obj, sol)
    if cfg.get("weights"):   # weiter Stoff knautschte sonst in der Achsel zusammen
        _smooth_weights(obj, cfg["weights"])
    # am Saum genau dieselben Gewichte wie die Hosen: bewegt sich mit ihnen, sie stechen nicht durch
    _lock_to_pelvis(obj, lambda c: PANTS_LOCK * ramp(c.z, PANTS_LOCK_Z[0], PANTS_LOCK_Z[1]))
    z = [v.co.z for v in obj.data.vertices]
    print("SHIRT", name, "Oberarm %.3f Arm %.3f" % (lu, lu + ll), "verts:", len(obj.data.vertices), "z %.3f..%.3f" % (min(z), max(z)), "vest_hem", vest_hem)


def _import_hood(body, skin, co, in_body) -> None:
    """Kapuze des Hoodies (liegt im Nacken): fertiges Modell (tools/character/clothes, OBJ in mm, Y oben, Vorderseite +Z, auf
    einer Puppe in A-Pose), vorne/hinten mit deren Rumpf auf den Fahrer ausgerichtet, über Haut und Hoodie geschoben."""
    name = "top_hood_off"
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    before = set(bpy.data.objects)
    bpy.ops.wm.obj_import(filepath=os.path.join(CLOTHES_DIR, "Low_Hoodie.obj"), global_scale=0.001, use_split_groups=True)
    new = [o for o in bpy.data.objects if o not in before]
    for o in bpy.context.scene.objects:
        o.select_set(o in new)
    bpy.context.view_layer.objects.active = new[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    def mid_y(pts):
        sl = [p.y for p in pts if 1.25 < p.z < 1.45 and abs(p.x) < 0.12]
        return (min(sl) + max(sl)) * 0.5
    base = next(o for o in new if o.name.endswith("Base"))
    obj = next(o for o in new if o.name.endswith("Hood_off"))
    dy = mid_y([c for c, w in zip(co, in_body) if w > 0.5]) - mid_y([v.co for v in base.data.vertices])
    for o in new:
        if o is not obj:
            bpy.data.objects.remove(o)
    obj.name = name
    hoodie = bpy.data.objects["top_hoodie"]
    cloth = BVHTree.FromPolygons([v.co.copy() for v in hoodie.data.vertices], [p.vertices[:] for p in hoodie.data.polygons])
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    for v in bm.verts:
        v.co += Vector((0.0, dy, -HOOD_DOWN))
    # offene Ränder entlang der Kante glätten: im Modell gezackt, sah zerfranst aus
    rim = {v: [e.other_vert(v) for e in v.link_edges if e.is_boundary] for v in bm.verts if v.is_boundary}
    for _k in range(RIM_SMOOTH):
        moved = {v: v.co.lerp(sum((o.co for o in nb), Vector()) / len(nb), 0.5) for v, nb in rim.items() if len(nb) == 2}
        for v, c in moved.items():
            v.co = c
    # über Haut und Hoodie schieben; die Verschiebung wird über die Nachbarn verteilt, sonst reißt sie Zacken auf
    for _k in range(6):
        move = {}
        for v in bm.verts:
            c = v.co.copy()
            for tree, want in ((skin, 0.008), (cloth, 0.004)):
                loc, n, _f, dist = tree.find_nearest(c)
                if dist > 0.04:
                    continue
                sn = skin.find_nearest(loc)[1]
                if n.dot(sn) < 0.0:              # Innenseite des Stoffs: Normale nach außen drehen
                    n = -n
                d = (c - loc).dot(n)
                if d < want:
                    c += n * (want - d)
            move[v] = c - v.co
        for _i in range(5):
            move = {v: 0.4 * m + 0.6 * sum((move[e.other_vert(v)] for e in v.link_edges), Vector()) / len(v.link_edges) for v, m in move.items()}
        for v, m in move.items():
            v.co += m
    for _k in range(3):                          # Fläche leicht glätten
        moved = {v: v.co.lerp(sum((e.other_vert(v).co for e in v.link_edges), Vector()) / len(v.link_edges), 0.4)
                 for v in bm.verts if not v.is_boundary}
        for v, c in moved.items():
            v.co = c
    while len(bm.loops.layers.uv) > 1:
        bm.loops.layers.uv.remove(bm.loops.layers.uv[-1])
    uv0 = bm.loops.layers.uv.verify()
    fl = bm.loops.layers.uv.new("flutter")
    for f in bm.faces:
        f.smooth = True
        for l in f.loops:
            l[uv0].uv = (30.0, l.vert.co.z)
            l[fl].uv = (0.0, SHIRT_BAND)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.materials.clear()
    obj.data.materials.append(_new_mat(name, (0.9, 0.9, 0.9), 0.85))
    sol = obj.modifiers.new(name + "_solid", "SOLIDIFY")      # Stoffdicke: Kanten geschlossen
    sol.thickness = SHIRT_THICK
    sol.offset = -1.0
    sol.use_rim = True
    _apply_first(obj, sol)
    src = _body_copy(body, "weights_src", lambda c, w: False)
    for g in src.vertex_groups:
        obj.vertex_groups.new(name=g.name)
    dt = obj.modifiers.new("weights", "DATA_TRANSFER")
    dt.object = src
    dt.use_vert_data = True
    dt.data_types_verts = {"VGROUP_WEIGHTS"}
    dt.vert_mapping = "POLYINTERP_NEAREST"
    dt.layers_vgroup_select_src = "ALL"
    dt.layers_vgroup_select_dst = "NAME"
    dt.mix_mode = "REPLACE"
    _apply_first(obj, dt)
    bpy.data.objects.remove(src)
    _smooth_weights(obj, WEIGHT_SMOOTH)
    obj.parent = arm
    am = obj.modifiers.new("Armature", "ARMATURE")
    am.object = arm
    print("HOOD verts:", len(obj.data.vertices))


def _smooth_weights(obj, times) -> None:
    """Skin-Gewichte zwischen Nachbarn mitteln (deckungsgleiche Punkte zählen als einer) und auf Summe 1 bringen."""
    key = {}
    same = [key.setdefault(tuple(round(x, 4) for x in v.co), len(key)) for v in obj.data.vertices]
    ng = len(obj.vertex_groups)
    w = np.zeros((len(key), ng))
    for v in obj.data.vertices:
        for g in v.groups:
            w[same[v.index], g.group] = g.weight
    e = np.array([(same[a], same[b]) for a, b in (x.vertices for x in obj.data.edges) if same[a] != same[b]])
    cnt = np.zeros(len(key))
    np.add.at(cnt, e[:, 0], 1.0)
    np.add.at(cnt, e[:, 1], 1.0)
    cnt = np.maximum(cnt, 1.0)[:, None]
    for _i in range(times):
        avg = np.zeros_like(w)
        np.add.at(avg, e[:, 0], w[e[:, 1]])
        np.add.at(avg, e[:, 1], w[e[:, 0]])
        w = 0.5 * w + 0.5 * avg / cnt
    w[w < 0.01] = 0.0
    w /= np.maximum(w.sum(axis=1), 1e-6)[:, None]
    every = list(range(len(obj.data.vertices)))
    for g in obj.vertex_groups:
        g.remove(every)
    for v in obj.data.vertices:
        for gi in np.nonzero(w[same[v.index]])[0]:
            obj.vertex_groups[int(gi)].add([v.index], float(w[same[v.index], gi]), "REPLACE")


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


def _make_cloth(body, skin, name, field, gap, min_gap, iters, mats, thick, loose, drop=None) -> None:
    """Kleidungsstück aus der Haut, wo field > 0, gap(lage) über der Haut.
    loose(lage) = wie lose der Stoff dort ist (0 = liegt an, 1 = flattert frei) -> UV2.x für den Kleidungs-Shader
    im Spiel (shaders/cloth.gdshader), UV2.y = Abstand zum Rand, UV = 30 + Winkel um das Bein (0 außen, 1 innen), Höhe (Falten)."""
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    hip, knee, foot = (arm.matrix_world @ arm.data.bones[n].head_local for n in ("thigh_l", "calf_l", "foot_l"))

    def leg_uv(c):
        a, b = (hip, knee) if c.z > knee.z else (knee, foot)
        m = a.lerp(b, min(max((a.z - c.z) / (a.z - b.z), 0.0), 1.0))
        return (30.0 + abs(math.atan2(c.y - m.y, abs(c.x) - m.x)) / math.pi, c.z)

    obj = _body_copy(body, name, drop or (lambda c, w: w > 0.05 or field(c) < -0.06))
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    _iso_cut(bm, field)
    _keep_largest(bm)
    for f in bm.faces:
        f.material_index = 0
    edge = {v: field(v.co) for v in bm.verts}
    _shell(bm, skin, gap, min_gap, iters)
    uv0 = bm.loops.layers.uv[0]
    while len(bm.loops.layers.uv) > 1:
        bm.loops.layers.uv.remove(bm.loops.layers.uv[-1])
    fl = bm.loops.layers.uv.new("flutter")
    for f in bm.faces:
        for l in f.loops:
            c = l.vert.co
            l[uv0].uv = leg_uv(c)
            l[fl].uv = (loose(c), min(max(edge[l.vert], 0.0), SHIRT_BAND))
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
    print("CLOTH", name, "Hüfte %.3f Knie %.3f Knöchel %.3f" % (hip.z, knee.z, foot.z), "faces:", len(obj.data.polygons))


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
