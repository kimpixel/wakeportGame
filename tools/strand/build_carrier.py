# Erzeugt den Carrier (Wagen am Stahlseil, an dem die Leine mit der Handle hängt): carrier.glb.
# Form nach einer Nahaufnahme vom Wakeport, bewusst schlicht (Nutzer: man sieht ihn nie aus der Nähe):
# keine Schrift, keine Texturen, keine Muttern, nur Farbe je Eckpunkt und ein Material = ein Draw Call.
#
# Aufruf (aus dem Projektordner):
#   blender -b --factory-startup --python tools/strand/build_carrier.py -- ZIEL.glb [ZIEL.blend]
#
# Aufbau: zwei dreieckige Stahlplatten, oben ein Rad auf dem oberen Strang, darunter zwei Gegenrollen, an den unteren
# Ecken feste Gummiklötze (keine Rollen; dort sitzt der untere Strang fest), unten in der Mitte die Aufhängung der Leine.
#
# Ursprung = Mitte des unteren Strangs, wie `_carrier` in scripts/cable_system.gd. Blender: X quer zum Seil, Y entlang
# des Seils, Z hoch. Gesperrt (Physik/Seil): Strangabstand 2 × STRAND, Aufhängepunkt der Leine STRAND − CARRIER_HANG.
import math
import os
import sys

import bmesh
import bpy

STRAND, CARRIER_HANG, ROPE = 0.18, 0.45, 0.03      # cable_system.gd
UP, HANG = 2 * STRAND, STRAND - CARRIER_HANG       # oberer Strang, Aufhängepunkt der Leine
GAP, THICK = 0.100, 0.006                          # Abstand der Platten innen, Blechstärke
BOTTOM, TOP_Z, TOP_R = -0.090, 0.456, 0.040        # Unterkante, Mitte und Radius der runden Spitze
HALF = 0.280                                       # halbe Breite unten (Nutzer: langes Dreieck, nicht schmal)
WHEEL_Z, WHEEL_R = UP + ROPE + 0.05, 0.088
GUARD_Y, GUARD_R = 0.078, 0.034                    # Gegenrollen direkt unter dem oberen Strang

STEEL, ORANGE, TAN, RUBBER, BOLT = (126, 135, 130), (222, 126, 38), (200, 146, 88), (32, 36, 38), (160, 164, 166)
VERTS, FACES, COLS = [], [], []


def loft(rings, col, caps=True):
    """Körper aus gleich großen Ringen von Punkten."""
    n, base = len(rings[0]), len(VERTS)
    for r in rings:
        VERTS.extend(r)
    for j in range(len(rings) - 1):
        a, b = base + j * n, base + (j + 1) * n
        for i in range(n):
            k = (i + 1) % n
            FACES.append([a + i, a + k, b + k, b + i])
    if caps:
        FACES.append([base + i for i in range(n)])
        FACES.append([base + (len(rings) - 1) * n + i for i in range(n)])
    COLS.extend([col] * (len(FACES) - len(COLS)))


def across(profile, y, z, col, n):
    """Drehkörper quer zum Seil: profile = [(x, Radius)]."""
    ang = [math.tau * (i + 0.5) / n for i in range(n)]
    loft([[(x, y + r * math.cos(a), z + r * math.sin(a)) for a in ang] for x, r in profile], col)


def upright(z0, z1, r, n=8):
    loft([[(r * math.cos(math.tau * i / n), r * math.sin(math.tau * i / n), z) for i in range(n)] for z in (z0, z1)], BOLT)


def prism(shape, x0, x1, col):
    loft([[(x, y, z) for y, z in shape] for x in (x0, x1)], col)


def build():
    # Schräge Kante = Tangente von der unteren Ecke an die runde Spitze
    l = math.hypot(HALF, TOP_Z - BOTTOM)
    a0 = math.acos(TOP_R / l) - math.atan2(TOP_Z - BOTTOM, HALF)
    arc = [a0 + (math.pi - 2 * a0) * i / 6 for i in range(7)]
    shape = [(-HALF, BOTTOM), (HALF, BOTTOM)] + [(TOP_R * math.cos(a), TOP_Z + TOP_R * math.sin(a)) for a in arc]
    for s in (-1, 1):
        prism(shape, s * GAP / 2, s * (GAP / 2 + THICK), STEEL)

    w = 0.047
    across([(-w, 0.078), (-0.036, WHEEL_R), (-0.022, 0.056), (0.022, 0.056), (0.036, WHEEL_R), (w, 0.078)], 0, WHEEL_Z, ORANGE, 24)
    out = GAP / 2 + THICK + 0.010
    across([(-out, 0.013), (out, 0.013)], 0, WHEEL_Z, BOLT, 8)
    gz = UP - ROPE - GUARD_R
    for y in (-GUARD_Y, GUARD_Y):
        across([(-w, GUARD_R), (w, GUARD_R)], y, gz, TAN, 14)
        across([(-out, 0.010), (out, 0.010)], y, gz, BOLT, 8)
    for y in (-0.034, 0.0, 0.034):
        across([(-out, 0.010), (out, 0.010)], y, -0.056, BOLT, 8)

    z0, z1 = BOTTOM, 0.033
    for s in (-1, 1):
        y0, y1, y2 = HALF + 0.001, HALF + 0.024, HALF + 0.050
        outer = [(y0, z0), (y1, z0), (y2 - 0.008, z0 + 0.03), (y2, (z0 + z1) / 2), (y2 - 0.008, z1 - 0.03), (y1, z1), (y0, z1)]
        prism([(s * y, z) for y, z in outer], -0.076, 0.076, RUBBER)
        tongue = [(HALF - 0.05, z0 + 0.004), (y0 + 0.002, z0 + 0.004), (y0 + 0.002, z1 - 0.001), (HALF - 0.046, z1 - 0.001)]
        prism([(s * y, z) for y, z in tongue], -GAP / 2 + 0.0005, GAP / 2 - 0.0005, RUBBER)

    upright(-0.056, -0.150, 0.015)                 # Wirbel und Stange bis genau an den Aufhängepunkt
    upright(-0.150, HANG, 0.009)

    me = bpy.data.meshes.new("Carrier")
    me.from_pydata(VERTS, [], FACES)
    lin = [[(c / 255 / 12.92 if c / 255 <= 0.04045 else ((c / 255 + 0.055) / 1.055) ** 2.4) for c in col] for col in COLS]
    att = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    for p in me.polygons:
        for i in p.loop_indices:
            att.data[i].color = (*lin[p.index], 1.0)
    me.color_attributes.render_color_index = 0
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.shade_smooth()
    me.set_sharp_from_angle(angle=math.radians(32))

    ma = bpy.data.materials.new("Carrier")
    nt = ma.node_tree
    bs = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    nt.links.new(vc.outputs["Color"], bs.inputs["Base Color"])
    bs.inputs["Roughness"].default_value, bs.inputs["Metallic"].default_value = 0.5, 0.2
    me.materials.append(ma)
    return me


args = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
mesh = build()
ob = bpy.data.objects.new("Carrier", mesh)
bpy.context.scene.collection.objects.link(ob)
mesh.calc_loop_triangles()
lo, hi = ([f(v.co[i] for v in mesh.vertices) for i in range(3)] for f in (min, max))
print("CARRIER dreiecke", len(mesh.loop_triangles), "von", [round(v, 3) for v in lo], "bis", [round(v, 3) for v in hi])
ob.select_set(True)
bpy.ops.export_scene.gltf(filepath=args[0], export_format="GLB", use_selection=True)
if len(args) > 1:
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(args[1]))
