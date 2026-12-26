# Erzeugt die hölzernen Mülltonnen mit Schilfdach (wie kleine Brunnen) vom Strand als .glb.
# Blender per Skript, Textur selbst erzeugt, keine fremden Assets. Vorlage: Fotos vom Gelände (quadratischer Kasten
# aus grauen Riffeldielen, oben offen, kurze Pfosten, Satteldach aus Schilfmatte).
#
# Aufruf (aus dem Projektordner):
#   blender -b --factory-startup --python tools/strand/build_muelltonne.py -- assets/buildings/strand/muelltonne.glb [vorschau-präfix]
#
# Koordinaten (Blender): Z oben, Ursprung = Bodenmitte. Vorderseite (Giebel) nach +Y, im Spiel (glTF) -Z.
# Der Kasten reicht SKIRT unter den Ursprung, damit er am Hang nicht schwebt. Maße aus den Fotos geschätzt.
import math
import os
import sys
import tempfile

import bpy
import numpy as np
from mathutils import Vector

B = 0.58            # Kasten außen (quadratisch)
BOARD = 0.145       # Dielenbreite
N_BOARDS = 4
H = BOARD * N_BOARDS
SKIRT = 0.12
T = 0.03            # Wandstärke
FILL = 0.40         # Höhe des dunklen Innenbodens (Müllsack)
EAVE = 0.70         # Dachunterseite über der Kastenwand
RIDGE = 0.92        # First (Unterseite)
OVER = 0.07         # Dachüberstand seitlich
ROOF_L = 0.72       # Dachlänge entlang des Firsts (Y)
ROOF_T = 0.022
POST = 0.036
TEX = 512

# Bereiche der Textur (u0, v0, u1, v1)
R_DECK = (0.0, 0.5, 1.0, 1.0)      # 0,58 x 0,58 m: vier Riffeldielen
R_REED = (0.0, 0.14, 1.0, 0.48)    # Schilfmatte, Halme laufen in v
R_WOOD = (0.0, 0.02, 0.7, 0.12)    # glattes graues Holz, Maserung in u
R_DARK = (0.76, 0.02, 0.98, 0.12)  # dunkles Inneres


def make_texture():
    rng = np.random.default_rng(7)
    n = TEX
    img = np.zeros((n, n, 3))

    def streaks(h, w, cells_h, cells_w):
        """Rauschen, in w-Richtung lang gezogen."""
        a = rng.random((cells_h, cells_w + 1))
        x = np.linspace(0, cells_w, w, endpoint=False)
        i = x.astype(int)
        f = x - i
        rows = (np.arange(h) * cells_h // h)
        return a[rows][:, i] * (1 - f) + a[rows][:, i + 1] * f

    def paint(region, rgb):
        u0, v0, u1, v1 = region
        x0, x1, y0, y1 = (int(round(q * n)) for q in (u0, u1, v0, v1))
        img[y0:y1, x0:x1] = np.clip(rgb, 0, 1)[: y1 - y0, : x1 - x0]

    # Riffeldielen: je Diele acht Rillen, dunkle Fuge, eigener Farbton
    h, w = n // 2, n
    lum = 0.80 + 0.22 * streaks(h, w, h, 9) + 0.14 * streaks(h, w, h // 6, 5)
    tint = np.ones((h, w, 3))
    ph = h // N_BOARDS
    for k in range(N_BOARDS):
        y = np.arange(ph)
        prof = 0.80 + 0.20 * np.cos(2 * math.pi * y / 8.0)
        prof[:3] = 0.35
        prof[-1:] = 0.6
        lum[k * ph:(k + 1) * ph] *= prof[:, None] * rng.uniform(0.86, 1.1)
        tint[k * ph:(k + 1) * ph] *= np.array([1.0, rng.uniform(0.95, 0.99), rng.uniform(0.87, 0.95)])
        for sx in (14, w - 14):                      # Schrauben
            for sy in (ph // 4, 3 * ph // 4):
                lum[k * ph + sy - 2:k * ph + sy + 2, sx - 1:sx + 1] *= 0.5
    paint(R_DECK, np.array([0.47, 0.44, 0.405]) * lum[:, :, None] * tint)

    # Schilfmatte: Halme quer zum First, je Halm eigener Ton, zwei Bindedrähte
    h, w = int(n * 0.36), n
    stalk = np.zeros(w)
    shade = np.zeros(w)
    x = 0
    while x < w:
        sw = int(rng.integers(5, 9))
        t = np.linspace(-1, 1, sw)[: w - x]
        stalk[x:x + sw] = rng.uniform(0.72, 1.12)
        shade[x:x + sw] = 1.0 - 0.45 * np.abs(t) ** 2.5
        x += sw
    lum = (stalk * shade)[None, :] * (0.82 + 0.3 * streaks(w, h, w // 3, 7).T)
    for wy in (0.3, 0.72):
        y = int(h * wy)
        lum[y:y + 2] *= 0.8
    lum[:8] *= 0.7
    paint(R_REED, np.array([0.60, 0.55, 0.47]) * lum[:, :, None])

    h, w = int(n * 0.14) + 1, int(n * 0.74) + 1
    paint((0, 0, 0.74, 0.14), np.array([0.43, 0.395, 0.35]) * (0.75 + 0.4 * streaks(h, w, h, 6))[:, :, None])
    paint((0.74, 0, 1, 0.14), np.full((h, n, 3), (0.06, 0.06, 0.058)))

    im = bpy.data.images.new("muelltonne", n, n)
    im.pixels.foreach_set(np.dstack([img, np.ones((n, n))]).astype(np.float32).ravel())
    im.filepath_raw = os.path.join(tempfile.mkdtemp(), "muelltonne.png")
    im.file_format = "PNG"
    im.save()
    return im


VERTS, FACES, UVS = [], [], []


def quad(pts, region, uv=None):
    """Viereck, gegen den Uhrzeigersinn von außen; uv = vier (u, v) in 0..1 innerhalb des Bereichs."""
    uv = uv or ((0, 0), (1, 0), (1, 1), (0, 1))
    i = len(VERTS)
    VERTS.extend(Vector(p) for p in pts)
    FACES.append((i, i + 1, i + 2, i + 3))
    u0, v0, u1, v1 = region
    UVS.append([(u0 + (u1 - u0) * a, v0 + (v1 - v0) * b) for a, b in uv])


def turn(k, x, y, z):
    """Punkt um k Vierteldrehungen um die Hochachse drehen."""
    for _ in range(k % 4):
        x, y = -y, x
    return (x, y, z)


def beam(a, b, w, up, caps=False):
    """Vierkantholz von a nach b (glattes Holz)."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    s = d.cross(Vector(up)).normalized() * w / 2
    t = s.cross(d).normalized() * w / 2
    ring = [-s - t, s - t, s + t, -s + t]
    ln = min((b - a).length / 0.6, 1.0)
    for k in range(4):
        p, q = ring[k], ring[(k + 1) % 4]
        v0, v1 = k * 0.25, k * 0.25 + 0.22
        quad([a + p, a + q, b + q, b + p], R_WOOD, ((0, v0), (0, v1), (ln, v1), (ln, v0)))
    if caps:
        quad([b + r for r in ring], R_WOOD, ((0, 0), (0.05, 0), (0.05, 0.2), (0, 0.2)))
        quad([a + r for r in reversed(ring)], R_WOOD, ((0, 0), (0.05, 0), (0.05, 0.2), (0, 0.2)))


def build_geometry():
    h = B / 2
    hi = h - T
    for k in range(4):
        # Dielen je Seite (bündig, Rillen in der Textur; Gegenseiten gespiegelt), darunter ein Stück im Boden
        u0, u1 = (0, 1) if k % 2 else (1, 0)
        quad([turn(k, -h, -h, 0), turn(k, h, -h, 0), turn(k, h, -h, H), turn(k, -h, -h, H)],
             R_DECK, ((u0, 0), (u1, 0), (u1, 1), (u0, 1)))
        quad([turn(k, -h, -h, -SKIRT), turn(k, h, -h, -SKIRT), turn(k, h, -h, 0), turn(k, -h, -h, 0)],
             R_DECK, ((0, 0.02), (1, 0.02), (1, 0.22), (0, 0.22)))
        # Oberkante und Innenwand
        quad([turn(k, -h, -h, H), turn(k, h, -h, H), turn(k, hi, -hi, H), turn(k, -hi, -hi, H)],
             R_WOOD, ((0, 0.1), (0.9, 0.1), (0.85, 0.5), (0.05, 0.5)))
        quad([turn(k, hi, -hi, FILL), turn(k, -hi, -hi, FILL), turn(k, -hi, -hi, H), turn(k, hi, -hi, H)],
             R_WOOD, ((0, 0), (0.9, 0), (0.9, 0.9), (0, 0.9)))
    quad([(-hi, -hi, FILL), (hi, -hi, FILL), (hi, hi, FILL), (-hi, hi, FILL)], R_DARK)

    # Pfosten innen an der Kastenwand: Ecken, Mitte der Traufseiten, Mitte der Giebel bis zum First
    p = hi - POST / 2
    slope = (RIDGE - EAVE) / (h + OVER)

    def roof_z(x):
        return RIDGE - abs(x) * slope

    for x in (-p, p):
        for y in (-p, 0.0, p):
            beam((x, y, FILL), (x, y, roof_z(x) + 0.005), POST, (0, 1, 0))
    for y in (-p, p):
        beam((0, y, FILL), (0, y, RIDGE), POST, (0, 1, 0))
    # Sparren an den Giebeln
    ex = h + OVER
    for y in (-(ROOF_L / 2 - 0.03), ROOF_L / 2 - 0.03):
        for s in (-1, 1):
            beam((s * (ex - 0.01), y, roof_z(ex) - 0.012), (0, y, RIDGE - 0.016), 0.034, (0, 1, 0), caps=True)

    # Zwei Dachflächen aus Schilf (Oberseite, Unterseite, Traufe, Giebelkanten)
    yl = ROOF_L / 2
    for s in (-1, 1):
        lo, up = Vector((s * ex, 0, roof_z(ex))), Vector((0, 0, RIDGE))
        nrm = Vector((s * slope, 0, 1)).normalized() * ROOF_T
        lo_t, up_t = lo + nrm, Vector((0, 0, RIDGE + ROOF_T * math.sqrt(1 + slope * slope)))
        y0, y1 = -s * yl, s * yl                      # Reihenfolge so, dass die Normale nach außen zeigt

        def at(v, y):
            return (v.x, y, v.z)

        off = 0.0 if s < 0 else 0.13
        a, b = off, off + 0.87
        quad([at(lo_t, y0), at(lo_t, y1), at(up_t, y1), at(up_t, y0)], R_REED, ((a, 0), (b, 0), (b, 1), (a, 1)))
        quad([at(lo, y1), at(lo, y0), at(up, y0), at(up, y1)], R_REED, ((a, 0), (b, 0), (b, 1), (a, 1)))
        quad([at(lo, y0), at(lo, y1), at(lo_t, y1), at(lo_t, y0)], R_REED, ((a, 0), (b, 0), (b, 0.06), (a, 0.06)))
        quad([at(lo, y1), at(up, y1), at(up_t, y1), at(lo_t, y1)], R_REED, ((0, 0), (0, 1), (0.02, 1), (0.02, 0)))
        quad([at(up, y0), at(lo, y0), at(lo_t, y0), at(up_t, y0)], R_REED, ((0, 1), (0, 0), (0.02, 0), (0.02, 1)))


def build(out_path, preview):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    build_geometry()
    me = bpy.data.meshes.new("muelltonne_holz")
    me.from_pydata(VERTS, [], FACES)
    uvl = me.uv_layers.new(name="UVMap")
    for poly in me.polygons:
        for j, li in enumerate(poly.loop_indices):
            uvl.data[li].uv = UVS[poly.index][j]
    me.validate()
    mat = bpy.data.materials.new("muelltonne_holz")
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = 0.92
    bsdf.inputs["Metallic"].default_value = 0.0
    tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = make_texture()
    mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    mat.use_backface_culling = True
    me.materials.append(mat)
    obj = bpy.data.objects.new("muelltonne_holz", me)
    bpy.context.scene.collection.objects.link(obj)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(out_path), export_format="GLB", export_yup=True,
                              use_selection=True, export_image_format="JPEG", export_image_quality=88)
    zs = [v.co.z for v in me.vertices]
    print("MUELLTONNE", out_path, "dreiecke", len(FACES) * 2, "hoehe", round(max(zs), 3), "bytes", os.path.getsize(out_path))
    if preview:
        render_previews(preview)


def render_previews(prefix):
    """Nur zur Selbstkontrolle."""
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x = sc.render.resolution_y = 500
    sc.world = bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    bg = next(n for n in sc.world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.65, 0.75, 0.9, 1)
    bg.inputs[1].default_value = 0.7
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 2.5
    sun.rotation_euler = (math.radians(45), 0, math.radians(150))
    sc.collection.objects.link(sun)
    g = bpy.data.meshes.new("g")
    g.from_pydata([(-9, -9, 0), (9, -9, 0), (9, 9, 0), (-9, 9, 0)], [], [(0, 1, 2, 3)])
    gm = bpy.data.materials.new("sand")
    gm.use_nodes = True
    next(n for n in gm.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (0.55, 0.45, 0.32, 1)
    g.materials.append(gm)
    sc.collection.objects.link(bpy.data.objects.new("g", g))
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.lens = 50
    sc.collection.objects.link(cam)
    sc.camera = cam
    for name, pos in {"giebel_ecke": (-1.7, 1.8, 1.45), "traufe": (2.6, 0.15, 1.15), "oben": (1.3, 1.6, 2.2)}.items():
        cam.location = pos
        cam.rotation_euler = (Vector((0, 0, 0.45)) - Vector(pos)).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = f"{prefix}_{name}.png"
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:]
    build(argv[0], argv[1] if len(argv) > 1 else None)
