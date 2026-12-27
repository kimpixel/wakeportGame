# Seil-Absperrung am Strand: Holzpfosten mit zwei grünen Seilen, im Blender-Master (Collection Strand_Objekte/Neu_zaun).
# Pfosten aus zwei Schrägluftbildern des Nutzers zurückgerechnet (dort markiert), auf ca. 1 m genau; an der T2-Hütte und
# der T1-Lounge an die Gebäude im Spiel angepasst.
#
# In Blender (offener Master) ausführen. Gibt es die Pfosten schon, bleiben sie, wo sie stehen, und nur die Seile werden neu
# gespannt: also Pfosten verschieben, Skript noch einmal ausführen, speichern, tools/export_strand.ps1.
import math

import bpy
from mathutils import Vector

HOEHE = 1.0          # Pfosten über dem Sand
TIEF = 0.35          # steckt so tief im Sand
DICKE = 0.11
SEIL_R = 0.014
SEILE = (0.90, 0.55)  # Höhe der beiden Seile am Pfosten
DURCHHANG = 0.035    # je Meter Abstand

# Abschnitte: Seil läuft innerhalb eines Abschnitts durch, dazwischen ist offen.
# (x, y) = Pfosten; (x, y, z) = Befestigung an einem Gebäude (kein Pfosten, z = Höhe des oberen Seils);
# (x, y, "name") = später ergänzter Pfosten mit festem Namen (die übrigen sind durchgezählt)
ABSCHNITTE = [
    [(42.0, 10.9), (37.4, 9.3)],                                                   # T1: vom Waldrand zur Holzbox
    [(29.55, 5.93, 4.92), (28.7, 2.3), (25.4, 1.2), (21.6, 0.2), (17.7, 0.1), (15.3, 0.0), (13.6, -0.1), (9.1, 1.0),
     (7.7, 0.6), (8.3, 3.3)],                                                      # Veranda T1 -> Böschung -> Weg zum Steg
    [(4.98, 0.50, "pfosten_20"), (5.65, -2.25, "pfosten_21"), (0.5, -2.45), (-2.65, -3.4), (-4.0, -5.8), (-4.5, -7.9),
     (-4.4, -10.2)],                                                               # Treppe T2 -> außen um den Mast -> Ufer
    [(-4.0, -13.2), (-3.6, -15.0), (-2.1, -16.7), (-0.25, -17.6, 2.1)],            # hinter dem Durchgang bis zum Schuppen
]


def boden(x, y):
    best = None
    for o in bpy.data.collections["Gelaende"].objects:
        if o.type != "MESH":
            continue
        inv = o.matrix_world.inverted()
        ok, loc, _n, _i = o.ray_cast(inv @ Vector((x, y, 60)), (inv.to_3x3() @ Vector((0, 0, -1))).normalized())
        if ok:
            z = (o.matrix_world @ loc).z
            best = z if best is None else max(best, z)
    return best


def material(name, farbe):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*farbe, 1)
    b.inputs["Roughness"].default_value = 0.85
    return m


def pfosten_netz():
    me = bpy.data.meshes.get("absperrung_pfosten")
    if me:
        return me
    r, f = DICKE / 2, 0.02
    ring = [(r, r - f), (r - f, r), (f - r, r), (-r, r - f), (-r, f - r), (f - r, -r), (r - f, -r), (r, f - r)]
    v = [(x, y, z) for z in (-TIEF, HOEHE) for x, y in ring]
    fl = [(i, (i + 1) % 8, 8 + (i + 1) % 8, 8 + i) for i in range(8)] + [tuple(range(8, 16))]
    me = bpy.data.meshes.new("absperrung_pfosten")
    me.from_pydata(v, [], fl)
    me.materials.append(material("Absperrung_Holz", (0.30, 0.23, 0.15)))
    me.update()
    return me


def seil(v, f, a, b):
    """Durchhängendes Seil von a nach b als dreikantiger Schlauch."""
    n = max(4, int((b - a).length / 0.6))
    side = (b - a).cross(Vector((0, 0, 1))).normalized()
    sag = DURCHHANG * (b - a).length
    start = len(v)
    for i in range(n + 1):
        t = i / n
        c = a.lerp(b, t) - Vector((0, 0, sag * 4 * t * (1 - t)))
        for k in range(3):
            w = math.tau * k / 3 + math.pi / 2
            v.append(c + side * math.cos(w) * SEIL_R + Vector((0, 0, math.sin(w) * SEIL_R)))
    for i in range(n):
        for k in range(3):
            p = start + i * 3
            f.append((p + k, p + (k + 1) % 3, p + 3 + (k + 1) % 3, p + 3 + k))


def bauen():
    root = bpy.data.collections["Strand_Objekte"]
    col = bpy.data.collections.get("Neu_zaun") or bpy.data.collections.new("Neu_zaun")
    if col.name not in root.children:
        root.children.link(col)
    me = pfosten_netz()
    v, f = [], []
    n = 0
    for abschnitt in ABSCHNITTE:
        halt = []
        for p in abschnitt:
            if len(p) == 3 and not isinstance(p[2], str):
                halt.append((Vector((p[0], p[1], p[2] - SEILE[0])), Vector((0, 0, 1))))
                continue
            if len(p) == 3:
                name = p[2]
            else:
                n += 1
                name = "pfosten_%02d" % n
            o = bpy.data.objects.get(name)
            if o is None:
                o = bpy.data.objects.new(name, me)
                o.location = (p[0], p[1], boden(p[0], p[1]))
                o["boden"] = True
                col.objects.link(o)
                bpy.context.view_layer.update()
            if not o.hide_get():
                halt.append((o.matrix_world.translation.copy(), o.matrix_world.to_3x3() @ Vector((0, 0, 1))))
        for (a, ua), (b, ub) in zip(halt, halt[1:]):
            for h in SEILE:
                seil(v, f, a + ua * h, b + ub * h)
    start = v[0].copy()
    neu = bpy.data.meshes.new("absperrung_seile")
    neu.from_pydata([p - start for p in v], [], f)
    neu.materials.append(material("Absperrung_Seil", (0.02, 0.23, 0.15)))
    neu.update()
    o = bpy.data.objects.get("absperrung_seile")
    if o is None:
        o = bpy.data.objects.new("absperrung_seile", neu)
        col.objects.link(o)
    else:
        alt = o.data
        o.data = neu
        bpy.data.meshes.remove(alt)
        neu.name = "absperrung_seile"
    o.location = start
    o["boden"] = False
    print("ABSPERRUNG", n, "Pfosten,", len(f) * 2, "Dreiecke Seil")


bauen()
