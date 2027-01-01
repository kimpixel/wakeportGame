# Marker der Startpunkte zu Fuß (Strand-Modus) im Blender-Master: Collection Strand_Startpunkte, je Startpunkt ein roter Pin
# mit Pfeil am Boden. Das Spiel liest sie nach dem Export aus assets/geo/strand_startpunkte.json (scripts/beach_walk.gd).
#   Spitze des Pins = Stelle, Pfeil = Blickrichtung (drehen mit R Z), Name nach "Start_" = Anzeige im Spiel
#   Eigenschaft "reihe" = Reihenfolge beim Umschalten, "standard" = hier kommt man an (genau einer)
# Neuer Startpunkt: Marker kopieren (Umschalt+D), umbenennen, "reihe" setzen, "standard" auf 0.
# Im offenen Master einmal bauen(); vorhandene Marker bleiben, wo sie sind.
import bpy, math
from mathutils import Vector

COLL = "Strand_Startpunkte"
# Name, x, y (Blender), Blickziel x, y, Standard. "Strand" = Google-Marker des Nutzers, 50.01190333340217 N 8.47730445921265 E (UTM32 462549,28 / 5540085,06)
PUNKTE = (("Blaues Tor", 91.0, 31.4, 80.0, 32.0, 0),
          ("Terminal 1", 31.0, 19.2, 31.0, 60.0, 0),
          ("Terminal 2", 3.9, 9.6, 3.0, 60.0, 0),
          ("SUP-Steg", -10.0, -8.95, -20.0, -6.9, 0),
          ("Strand", 32.68, -0.19, 17.6, -17.2, 1))


def stoff(name, farbe):
    ma = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    ma.use_nodes = True
    b = next(n for n in ma.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = farbe
    b.inputs["Emission Color"].default_value = farbe
    b.inputs["Emission Strength"].default_value = 0.6
    ma.diffuse_color = farbe
    return ma


def netz():
    """Pin (Spitze im Ursprung, 2,2 m hoch) und Pfeil am Boden entlang +X"""
    me = bpy.data.meshes.get("Startpunkt_Marker")
    if me:
        return me
    n, v, f = 24, [(0, 0, 0)], []
    ringe = [(0.34, 1.35), (0.45, 1.6), (0.45, 1.8), (0.34, 2.05), (0.17, 2.17)]
    for r, z in ringe:
        v += [(r * math.cos(k * math.tau / n), r * math.sin(k * math.tau / n), z) for k in range(n)]
    v.append((0, 0, 2.2))
    for k in range(n):
        q = (k + 1) % n
        f.append((0, 1 + q, 1 + k))
        for i in range(len(ringe) - 1):
            a, b = 1 + i * n, 1 + (i + 1) * n
            f.append((a + k, a + q, b + q, b + k))
        f.append((1 + (len(ringe) - 1) * n + k, 1 + (len(ringe) - 1) * n + q, len(v) - 1))
    pin = len(f)
    s = len(v)
    umriss = [(0.25, -0.09), (1.2, -0.09), (1.2, -0.3), (1.8, 0), (1.2, 0.3), (1.2, 0.09), (0.25, 0.09)]
    for z in (0.06, 0.12):
        v += [(x, y, z) for x, y in umriss]
    m = len(umriss)
    f += [tuple(s + m + i for i in range(m)), tuple(s + i for i in reversed(range(m)))]
    f += [(s + i, s + (i + 1) % m, s + m + (i + 1) % m, s + m + i) for i in range(m)]
    me = bpy.data.meshes.new("Startpunkt_Marker")
    me.from_pydata(v, [], f)
    me.materials.append(stoff("Startpunkt_Rot", (0.8, 0.03, 0.02, 1)))
    me.materials.append(stoff("Startpunkt_Gelb", (1.0, 0.6, 0.0, 1)))
    for i, p in enumerate(me.polygons):
        p.material_index = 0 if i < pin else 1
        p.use_smooth = i < pin
    me.validate()
    return me


def hoehe(x, y):
    """Oberkante, auf der man dort steht: Boden oder Steg (nicht Wasser)"""
    best = None
    for c in ("Gelaende", "Neu_startsteg", "Neu_schwimmsteg", "Neu_holzsteg", "Lounge_T1_Neu"):
        for o in bpy.data.collections[c].all_objects if c in bpy.data.collections else ():
            if o.type != "MESH" or o.hide_get():
                continue
            inv = o.matrix_world.inverted()
            ok, ort, _n, _i = o.ray_cast(inv @ Vector((x, y, 60)), (inv.to_3x3() @ Vector((0, 0, -1))).normalized())
            if ok:
                z = (o.matrix_world @ ort).z
                best = z if best is None else max(best, z)
    return best


def bauen():
    col = bpy.data.collections.get(COLL)
    if col is None:
        col = bpy.data.collections.new(COLL)
        bpy.context.scene.collection.children.link(col)
    me = netz()
    for i, (name, x, y, zx, zy, std) in enumerate(PUNKTE):
        if "Start_" + name in bpy.data.objects:
            continue
        o = bpy.data.objects.new("Start_" + name, me)
        col.objects.link(o)
        o.location = (x, y, hoehe(x, y))
        o.rotation_euler.z = math.atan2(zy - y, zx - x)
        o["reihe"], o["standard"] = i + 1, std
        o.show_name = True
        o.hide_render = True
        print("STARTPUNKT", o.name, [round(c, 2) for c in o.location], round(math.degrees(o.rotation_euler.z), 1))
