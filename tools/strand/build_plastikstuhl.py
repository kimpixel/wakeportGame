# Erzeugt die Plastikstühle und Glastische der Shop-Terrasse (T2) als .glb und ihre Aufstellung als .json.
# Blender per Skript, keine fremden Assets. Vorlage: fotos/wakeport/beach/shop/shop3.png, shop4.png, shop6.png
# (Armlehnstuhl, einteilige Kunststoffschale mit großer Öffnung unter der Armlehne, vier schräge runde Alubeine).
# Maße geschätzt: Stuhl 60 cm breit, 59 cm tief, 83 cm hoch, Sitz 44 cm; Tisch 70 × 70 cm, 72 cm hoch.
#
# Aufruf (aus dem Projektordner):
#   blender -b --factory-startup --python tools/strand/build_plastikstuhl.py -- assets/buildings/strand/plastikstuhl.glb [vorschau-präfix]
# Die .json entsteht neben dem .glb.
#
# Koordinaten (Blender): Z oben, Vorderseite +Y (im Spiel, glTF: −Z), Ursprung am Boden in der Mitte.
# Die Schale ist eine dünne Fläche (Material zweiseitig) mit umgelegtem Rand, das spart die Hälfte der Dreiecke.
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

COLORS = {"plastikstuhl_gruen": (0.76, 0.84, 0.05), "plastikstuhl_schwarz": (0.075, 0.08, 0.09)}
ALU = (0.78, 0.79, 0.80)
TABLE_SIZE, TABLE_H = 0.70, 0.72

# Schale von der Mitte der Lehne (0) über die obere Ecke (2) bis zum vorderen Ende der Armlehne (7), rechte Hälfte:
# Unterkante, Oberkante, Rand (Versatz der Oberkante nach innen; auf der Armlehne ist das die Auflage).
SHELL = [
    ((0.000, -0.190, 0.430), (0.000, -0.290, 0.800), (0.000, 0.014, 0.004)),
    ((0.110, -0.188, 0.430), (0.140, -0.284, 0.806), (0.000, 0.014, 0.004)),
    ((0.205, -0.165, 0.430), (0.262, -0.255, 0.822), (-0.010, 0.012, 0.002)),
    ((0.243, -0.120, 0.470), (0.283, -0.195, 0.745), (-0.018, 0.006, 0.002)),
    ((0.265, -0.060, 0.560), (0.292, -0.115, 0.685), (-0.030, 0.000, 0.004)),
    ((0.277, 0.010, 0.610), (0.296, -0.020, 0.658), (-0.042, 0.000, 0.004)),
    ((0.281, 0.100, 0.618), (0.298, 0.095, 0.650), (-0.046, 0.000, 0.003)),
    ((0.278, 0.205, 0.600), (0.294, 0.215, 0.640), (-0.044, -0.004, 0.000)),
]
STEPS = [0, 0.5, 1, 1.5, 2, 2.4, 2.8, 3.3, 3.8, 4.4, 5, 6, 7]
SEAT_STEPS = 5                  # so viele Stützstellen (bis zur Ecke 2) gehören zur Sitzfläche
ROWS = 3
SEAT_FRONT = 0.235
APRON = 0.055                   # Höhe der Zarge unter der Sitzfläche


def lin(c):
    """sRGB -> linear (Blender-Farben sind linear)."""
    return tuple(pow(v, 2.2) for v in c)


def material(name, srgb, rough, metal=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = lin(srgb) + (1.0,)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    m.use_backface_culling = False
    return m


def curve(t, part):
    """Catmull-Rom durch die Stützpunkte von SHELL; vor 0 gespiegelt, damit die Lehne in der Mitte glatt ist."""
    def pt(i):
        if i < 0:
            p = Vector(SHELL[-i][part])
            p.x = -p.x
            return p
        return Vector(SHELL[min(i, len(SHELL) - 1)][part])
    i = min(int(t), len(SHELL) - 2)
    f = t - i
    a, b, c, d = pt(i - 1), pt(i), pt(i + 1), pt(i + 2)
    return 0.5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f * f + (3 * b - a - 3 * c + d) * f ** 3)


def grid(bm, pts, mat, flip=False):
    """Fläche aus Punktreihen."""
    vs = [[bm.verts.new(p) for p in row] for row in pts]
    for r in range(len(vs) - 1):
        for c in range(len(vs[0]) - 1):
            q = [vs[r][c], vs[r][c + 1], vs[r + 1][c + 1], vs[r + 1][c]]
            f = bm.faces.new(q[::-1] if flip else q)
            f.material_index = mat
            f.smooth = True


def tube(bm, a, b, ra, rb, mat, segs=6, cap=True):
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    u = d.cross(Vector((0, 1, 0))).normalized()
    v = d.cross(u)
    r0, r1 = [], []
    for i in range(segs):
        w = math.tau * (i + 0.5) / segs
        o = u * math.cos(w) + v * math.sin(w)
        r0.append(bm.verts.new(a + o * ra))
        r1.append(bm.verts.new(b + o * rb))
    for i in range(segs):
        j = (i + 1) % segs
        f = bm.faces.new([r0[i], r0[j], r1[j], r1[i]])
        f.material_index = mat
        f.smooth = True
    if cap:
        bm.faces.new(r1).material_index = mat


def build_chair(name, plastic, alu):
    bm = bmesh.new()
    ts = [-t for t in STEPS[:0:-1]] + STEPS

    def at(t, part):
        p = curve(abs(t), part)
        if t < 0:
            p.x = -p.x
        return p

    # Lehne und Armlehnen: eine Fläche, dazu der umgelegte Rand oben
    rows = []
    for r in range(ROWS + 1):
        f = r / ROWS
        row = []
        for t in ts:
            lo, hi = at(t, 0), at(t, 1)
            p = lo.lerp(hi, f)
            p.y -= 0.022 * math.sin(math.pi * f) * max(0.0, 1.0 - abs(t) / 3.0)      # Lehne leicht hohl
            row.append(p)
        rows.append(row)
    grid(bm, rows, 0)
    grid(bm, [rows[-1], [at(t, 1) + at(t, 2) for t in ts]], 0)

    # Sitzfläche: hinten genau an der Unterkante der Lehne, vorne breiter und abgerundet, in der Mitte vertieft
    st = [t for t in ts if abs(t) <= STEPS[SEAT_STEPS - 1]]
    back = [at(t, 0) for t in st]
    n = 5
    seat = []
    for r in range(n + 1):
        f = r / n
        row = []
        for b in back:
            sx = b.x / 0.205
            front = Vector((sx * 0.250, SEAT_FRONT - 0.030 * sx ** 4, 0.440))
            p = b.lerp(front, f)
            p.x = sx * (0.205 + 0.045 * math.sin(f * math.pi / 2))
            p.z -= 0.016 * math.sin(math.pi * f) * (1 - sx * sx)
            if r == n:
                p.z -= 0.012                                                       # Vorderkante gerundet
            row.append(p)
        seat.append(row)
    grid(bm, seat, 0)
    # Zarge ringsum
    rim = [row[0] for row in seat] + seat[-1][1:-1] + [row[-1] for row in reversed(seat)] + seat[0][-2:0:-1]
    rim.append(rim[0])
    low = [Vector((p.x * 1.02, p.y * 1.02, 0.436 - APRON)) for p in rim]
    grid(bm, [rim, low], 0)

    for s in (-1, 1):
        # vordere Stütze der Armlehne: Winkelprofil (außen und vorne), unten breiter, geht in die Zarge über
        post = []
        for z, x, y0, y1, inn in ((0.640, 0.294, 0.140, 0.215, 0.044), (0.600, 0.288, 0.165, 0.222, 0.036),
                                  (0.520, 0.274, 0.176, 0.226, 0.032), (0.440, 0.262, 0.165, 0.226, 0.034),
                                  (0.385, 0.256, 0.150, 0.222, 0.040)):
            post.append([(s * x, y0, z), (s * x, y1, z), (s * (x - inn), y1 + 0.004, z)])
        grid(bm, post, 0, flip=s < 0)
        # Beinhülsen (Kunststoff) und Alubeine
        for top, foot, h in (((0.243, 0.195, 0.420), (0.272, 0.262, 0.0), 0.16), ((0.222, -0.160, 0.430), (0.262, -0.300, 0.0), 0.17)):
            a = Vector((s * top[0], top[1], top[2]))
            b = Vector((s * foot[0], foot[1], foot[2]))
            m = a.lerp(b, h)
            tube(bm, a, m, 0.026, 0.018, 0, cap=False)
            tube(bm, m, b, 0.0135, 0.0125, 1)
            if top[1] < 0:                                                        # hinten läuft die Hülse spitz in die Lehne aus
                tube(bm, (s * 0.226, -0.142, 0.505), a, 0.005, 0.026, 0, cap=False)

    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(plastic)
    me.materials.append(alu)
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    co = [v.co for v in me.vertices]
    print("MODELL", name, "Dreiecke", len(me.polygons), "Maße",
          [round(max(c[i] for c in co) - min(c[i] for c in co), 3) for i in range(3)])
    return ob


def build_table():
    """Glastisch: graue Milchglasplatte im Metallrahmen, vier gebündelte Rohre, die unten zu den Ecken auslaufen.
    Geschlossene Körper mit einseitigem, nichtmetallischem Material: Das Spiel fasst sie mit anderen Teilen zusammen."""
    bm = bmesh.new()

    def outline(half, radius, z):
        pts = []
        for k in range(4):
            mid = math.radians(45 + 90 * k)
            cx, cy = (math.copysign(half - radius, f(mid)) for f in (math.cos, math.sin))
            for i in range(4):
                a = math.radians(90 * k + 30 * i)
                pts.append(bm.verts.new((cx + radius * math.cos(a), cy + radius * math.sin(a), z)))
        return pts

    h = TABLE_SIZE / 2
    loops = [outline(h - 0.004, 0.05, TABLE_H - 0.032), outline(h, 0.054, TABLE_H - 0.004),
             outline(h - 0.022, 0.034, TABLE_H), outline(h - 0.024, 0.032, TABLE_H - 0.003)]
    for a, b in zip(loops, loops[1:]):
        for i in range(len(a)):
            j = (i + 1) % len(a)
            bm.faces.new([a[i], a[j], b[j], b[i]])
    bm.faces.new(loops[0][::-1])
    bm.faces.new(loops[-1]).material_index = 1                                     # Glas

    # Rohre: (Abstand zur Mitte je Achse, Höhe)
    path = [(0.045, TABLE_H - 0.02), (0.045, 0.335), (0.062, 0.285), (0.250, 0.095), (0.268, 0.062), (0.272, 0.0)]
    segs, r = 6, 0.0125
    for sx, sy in ((1, 1), (-1, 1), (-1, -1), (1, -1)):
        side = Vector((-sy, sx, 0)).normalized()
        pts = [Vector((sx * d, sy * d, z)) for d, z in path]
        rings = []
        for i, p in enumerate(pts):
            t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            n = t.cross(side).normalized()
            rings.append([bm.verts.new(p + r * (side * math.cos(math.tau * k / segs) + n * math.sin(math.tau * k / segs)))
                          for k in range(segs)])
        for a, b in zip(rings, rings[1:]):
            for k in range(segs):
                j = (k + 1) % segs
                bm.faces.new([a[k], a[j], b[j], b[k]]).smooth = True
        bm.faces.new(rings[0])
        bm.faces.new(rings[-1])
    # zwei Verbindungsplatten im Rohrbündel
    for z in (0.60, 0.345):
        c = [bm.verts.new((x, y, zz)) for zz in (z, z + 0.012) for x, y in ((-.05, -.05), (.05, -.05), (.05, .05), (-.05, .05))]
        for f in ((0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)):
            bm.faces.new([c[i] for i in f])

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    me = bpy.data.meshes.new("glastisch")
    bm.to_mesh(me)
    bm.free()
    for m in (material("Glastisch_Gestell", (0.33, 0.34, 0.35), 0.5), material("Glastisch_Glas", (0.50, 0.57, 0.55), 0.15)):
        m.use_backface_culling = True
        me.materials.append(m)
    ob = bpy.data.objects.new("glastisch", me)
    bpy.context.collection.objects.link(ob)
    print("MODELL glastisch Dreiecke", len(me.polygons), "Maße", [round(v, 3) for v in ob.dimensions])
    return ob


# ---------------------------------------------------------------- Aufstellung (Hauskoordinaten des Shops: u rechts, w nach hinten)

DECK_Y = 4.78
SIN, COS = math.sin(math.radians(14)), math.cos(math.radians(14))
# Tische: Mitte u, w; Farbe der Stühle. Anordnung wie shop3.png: Ecke links vom Shop, Farben über Kreuz.
# Dazwischen je ca. 1 m Gang (zur Tür und zur Essensausgabe an der hinteren Wand).
TABLES = [
    ("vorne links", -4.33, -2.42, "plastikstuhl_gruen"),
    ("vorne rechts", -1.27, -2.42, "plastikstuhl_schwarz"),
    ("hinten links", -4.33, 0.62, "plastikstuhl_schwarz"),
    ("hinten rechts", -1.27, 0.62, "plastikstuhl_gruen"),
]
SEAT_DIST = 0.64                # Stuhlmitte zur Tischmitte (Tisch ca. 70 cm)
# kleine Unordnung je Stuhl: seitlich (m), Abstand (m), Drehung (Grad)
JITTER = [(0.02, 0.01, 6), (-0.03, 0.03, -8), (0.03, -0.02, 4), (-0.01, 0.02, -5),
          (-0.02, 0.03, -10), (0.03, 0.00, 7), (0.00, 0.02, -3), (0.02, -0.01, 9)]


def world(u, w):
    return 29.36 - u * SIN + w * COS, 20.16 + u * COS + w * SIN


def layout():
    items = []
    k = 0
    for name, tu, tw, model in TABLES:
        for du, dw in ((0, -1), (1, 0), (0, 1), (-1, 0)):
            side, dist, turn = JITTER[(k * 3 + k // 8) % len(JITTER)]
            k += 1
            d = SEAT_DIST + dist
            x, z = world(tu + du * d - dw * side, tw + dw * d + du * side)
            tx, tz = world(tu, tw)
            cx, cz = world(tu + du, tw + dw)
            rot = math.degrees(math.atan2(cx - tx, cz - tz)) + turn                # −Z zeigt zum Tisch
            items.append({"model": model, "x": round(x, 3), "z": round(z, 3), "rot": round((rot + 180) % 360 - 180, 1),
                          "scale": 1.0, "y": DECK_Y,
                          "note": "shop3.png, Tisch %s; Ecke und Farbe sicher, Lage geschätzt" % name})
    for name, tu, tw, _m in TABLES:
        x, z = world(tu, tw)
        items.append({"model": "glastisch", "x": round(x, 3), "z": round(z, 3), "rot": -14.0, "scale": 1.0, "y": DECK_Y,
                      "note": "shop3.png, Tisch %s; Ecke sicher, Lage geschätzt" % name})
    return items


def render_previews(prefix):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 24
    sc.render.resolution_x, sc.render.resolution_y = 900, 560
    world_ = bpy.data.worlds.new("w")
    world_.use_nodes = True
    next(n for n in world_.node_tree.nodes if n.type == "BACKGROUND").inputs[0].default_value = (0.75, 0.8, 0.9, 1)
    sc.world = world_
    sun = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN"))
    sun.data.energy, sun.data.angle, sun.rotation_euler = 2.0, 0.2, (0.7, 0.3, 0.5)
    sc.collection.objects.link(sun)
    bpy.ops.mesh.primitive_plane_add(size=20)
    bpy.context.object.data.materials.append(material("Boden", (0.55, 0.47, 0.4), 0.9))
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    cam.data.lens = 60
    sc.collection.objects.link(cam)
    sc.camera = cam
    for i, name in enumerate(COLORS):
        bpy.data.objects[name].location.x = -0.42 + 0.84 * i
    bpy.data.objects["glastisch"].location = (0, 0.75, 0)
    for tag, pos in (("hinten", (-1.6, -2.9, 1.5)), ("vorne", (1.7, 2.8, 1.5)), ("seite", (4.0, 0.0, 0.9)), ("front", (0, 3.6, 1.0))):
        cam.location = pos
        cam.rotation_euler = (Vector((0, 0, 0.42)) - cam.location).to_track_quat("-Z", "Y").to_euler()
        if tag == "seite":
            bpy.data.objects["plastikstuhl_schwarz"].location = (0, 0.8, 0)
            bpy.data.objects["plastikstuhl_gruen"].location = (0, -0.1, 0)
        elif tag == "front":
            bpy.data.objects["plastikstuhl_schwarz"].location = (0.42, 0, 0)
            bpy.data.objects["plastikstuhl_gruen"].location = (-0.42, 0, 0)
        sc.render.filepath = "%s_%s.png" % (prefix, tag)
        bpy.ops.render.render(write_still=True)


def main(out, preview=None):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    alu = material("Plastikstuhl_Alu", ALU, 0.35, 0.6)
    for name, col in COLORS.items():
        build_chair(name, material(name.replace("plastikstuhl", "Plastikstuhl_Kunststoff"), col, 0.45), alu)
    build_table()
    out = os.path.abspath(out)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_apply=True)
    items = layout()
    with open(os.path.splitext(out)[0] + ".json", "w", encoding="utf-8", newline="\n") as f:
        f.write('{"items": [\n' + ",\n".join("  " + json.dumps(i, ensure_ascii=False) for i in items) + "\n]}\n")
    print("AUFSTELLUNG", len(items), "Teile")
    for name, u, w, _m in TABLES:
        print("TISCH", name, "u %.2f w %.2f -> x %.2f z %.2f" % ((u, w) + world(u, w)))
    if preview:
        render_previews(preview)


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:]
    main(argv[0], argv[1] if len(argv) > 1 else None)
