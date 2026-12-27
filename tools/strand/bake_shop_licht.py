# Licht im Shop einbacken (Cycles): Lichtgitter für shaders/shop_inside.gdshader, gelesen von scripts/shop_inside.gd.
#   blender -b --factory-startup --python tools/strand/bake_shop_licht.py [-- PROBEN]
# Nach jedem Umbau im Shop (neues shop_innen.glb), geänderten Lampen oder geänderter Fassade neu ausführen, danach --import.
#
# Keine Lightmap (75.000 Dreiecke in tausenden Teilen), sondern ein Gitter im Raum: je Punkt das Licht aus sechs Richtungen.
# Zwei Schichten, damit Wetter und Uhrzeit weiter stimmen:
#   RGB   Lampen (immer an): Widerschein der Strahler (ihr direktes Licht samt Schatten rechnet das Spiel live), Birnen, Leuchten
#   Alpha Himmelslicht durch Tür, Fenster, Verkaufsfenster und Lagerdach bei einem Himmel der Helligkeit 1; das Spiel nimmt es mal Tageslicht
# Bild: Breite = u, Zeilen = für jedes w: Richtungen (+u -u +oben -oben +w -w) mal Höhe; Werte = Wurzel(Wert / BEREICH)
import math
import os
import re
import struct
import sys
import zlib

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

WURZEL = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
STRAND = os.path.join(WURZEL, "assets", "buildings", "strand")
ZIEL = os.path.join(STRAND, "shop_innen_licht.png")
ZELLE = .12                               # m, wie LIGHT_CELL in shop_inside.gd
START = Vector((-6.2, 0, 0))              # u, w, Höhe, wie LIGHT_FROM
NU, NW, NH = 115, 60, 21
BEREICH_LAMPE, BEREICH_TAG = 2.0, 1.0     # wie im Shader
RAEUME = ((-6.15, -.0, 3.65, 6.1), (0.05, 7.45, .0, 6.1), (-.1, .2, 4.9, 5.8), (.2, 2.9, 6.0, 7.18))      # u0, u1, w0, w1
RICHT = [Vector(v) for v in ((1, 0, 0), (-1, 0, 0), (0, 0, 1), (0, 0, -1), (0, 1, 0), (0, -1, 0))]
LEUCHTEN = 2.0                            # Stärke der leuchtenden Flächen (Birnen, Kühlschränke, Strahler)
BIRNE = .45                               # Birnen über dem Tresen
DREH = math.radians(-14.0)                # wie WELT in build_shop_innen.py: Haus -> Welt
WELT = Matrix(((math.sin(DREH), math.cos(DREH), 0, 29.36), (-math.cos(DREH), math.sin(DREH), 0, -20.16), (0, 0, 1, 4.78), (0, 0, 0, 1)))


def lampen():
    """Strahler aus scripts/shop_inside.gd (RAILS, DOWN), damit es sie nur einmal gibt: (von, nach, Stärke, Winkel, warm)"""
    t = open(os.path.join(WURZEL, "scripts", "shop_inside.gd"), encoding="utf-8").read()
    zahl = lambda s: [float(x) for x in re.findall(r"-?\d+\.?\d*", s)]
    block = lambda n: re.search(r"const %s := (\[\[.*?\]\])\s" % n, t, re.S).group(1)
    wert = lambda n: float(re.search(r"const %s := ([\d.]+)" % n, t).group(1))
    aus = []
    for z in re.findall(r"\[Vector3.*?, [\d.]+\]", block("RAILS"), re.S):
        v = zahl(z.replace("Vector3", ""))
        mitte, d, ziel = (Vector((v[i], v[i + 2], v[i + 1])) for i in (0, 3, 6))
        for k in (-1, 0, 1):
            aus.append((mitte + d * wert("RAIL_GAP") * k, ziel + d * wert("RAIL_GAP") * wert("RAIL_FAN") * k, v[9], 40, .35))
    for z in re.findall(r"\[(-?\d[^\[\]]*)\]", block("DOWN")):
        v = zahl(z)
        aus.append((Vector((v[0], v[2], v[1])), Vector((v[0], v[2], 0)), v[3], v[4], v[5]))
    assert len(aus) == 12, aus
    return aus


def warm(w):
    return [a + (b - a) * w for a, b in zip((1, .95, .88), (1, .72, .42))]


def szene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    def laden(p):
        vor = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=p)
        return [o for o in bpy.data.objects if o not in vor]
    fest = []
    for o in laden(os.path.join(STRAND, "shop_innen.glb")):
        if o.type == "MESH" and "wand" not in o.name and "moebel" not in o.name:
            fest.append(o)
        else:
            bpy.data.objects.remove(o)
    weg = WELT.inverted()
    for o in laden(os.path.join(WURZEL, "assets", "buildings", "strand_gebaeude.glb")):
        if o.type == "MESH" and o.name.startswith("Shop_") and not o.name.endswith(("Nische", "Scheibe")):
            o.matrix_world = weg @ o.matrix_world
        else:
            bpy.data.objects.remove(o)
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, -.35))      # Sand rundum
    m = bpy.data.materials.new("Sand")
    m.use_nodes = True
    next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (.42, .36, .27, 1)
    bpy.context.object.data.materials.append(m)
    assert len(fest) == 1
    return fest[0]


def punkte(ob):
    """Punkte in den Räumen; ungültig, wenn sie in einem Körper stecken (Strahlen treffen Rückseiten)"""
    dg = bpy.context.evaluated_depsgraph_get()
    b = BVHTree.FromObject(ob, dg)
    nm = ob.matrix_world.inverted()
    ok = np.zeros((NW, NH, NU), bool)
    for k in range(NW):
        for i in range(NU):
            p = START + Vector((i + .5, k + .5, 0)) * ZELLE
            if not any(a <= p.x <= c and d <= p.y <= e for a, c, d, e in RAEUME):
                continue
            for j in range(NH):
                p.z = START.z + (j + .5) * ZELLE
                if not .06 < p.z < 2.42:
                    continue
                q = nm @ p
                hinten = 0
                for r in RICHT:
                    d = nm.to_3x3() @ r
                    ort, n, _i, _a = b.ray_cast(q, d)
                    hinten += ort is not None and n.dot(d) > 0
                ok[k, j, i] = hinten < 3
    return ok


def messflaechen(ok):
    """Je Punkt und Richtung ein winziges Viereck mit eigenem Pixel im Backbild"""
    k, j, i = np.nonzero(ok)
    n = len(k)
    mitte = np.stack([START.x + (i + .5) * ZELLE, START.y + (k + .5) * ZELLE, START.z + (j + .5) * ZELLE], 1)
    seite = int(math.ceil(math.sqrt(n * 6)))
    co, uv = [], []
    for r, d in enumerate(RICHT):
        a = np.array(d.orthogonal().normalized())
        b = np.cross(np.array(d), a)
        px = np.arange(n) + r * n
        ecke = np.stack([px % seite, px // seite], 1).astype(np.float64)
        for s, t in ((0, 0), (1, 0), (1, 1), (0, 1)):
            co.append(mitte + (a * (s - .5) + b * (t - .5)) * .002)
            uv.append((ecke + (s, t)) / seite)
    co = np.stack(co).reshape(6, 4, n, 3).transpose(0, 2, 1, 3).reshape(-1, 3)
    uv = np.stack(uv).reshape(6, 4, n, 2).transpose(0, 2, 1, 3).reshape(-1, 2)
    me = bpy.data.meshes.new("Messen")
    f = n * 6
    me.vertices.add(f * 4)
    me.loops.add(f * 4)
    me.polygons.add(f)
    me.vertices.foreach_set("co", co.astype(np.float32).ravel())
    me.loops.foreach_set("vertex_index", np.arange(f * 4, dtype=np.int32))
    me.polygons.foreach_set("loop_start", np.arange(0, f * 4, 4, dtype=np.int32))
    me.uv_layers.new(name="UV").data.foreach_set("uv", uv.astype(np.float32).ravel())
    me.update(calc_edges=True)
    nor = np.empty(f * 3, np.float32)
    me.polygons.foreach_get("normal", nor)
    soll = np.repeat(np.array([list(d) for d in RICHT]), n, 0)
    assert ((nor.reshape(-1, 3) * soll).sum(1) > .99).all(), "Messflächen verdreht"
    ob = bpy.data.objects.new("Messen", me)
    bpy.context.scene.collection.objects.link(ob)
    for w in ("diffuse", "glossy", "transmission", "volume_scatter", "shadow"):
        setattr(ob, "visible_" + w, False)
    m = bpy.data.materials.new("Messen")
    m.use_nodes = True
    t = m.node_tree
    next(x for x in t.nodes if x.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (.8, .8, .8, 1)
    im = bpy.data.images.new("Messen", seite, seite, float_buffer=True, is_data=True)
    x = t.nodes.new("ShaderNodeTexImage")
    x.image = im
    t.nodes.active = x
    me.materials.append(m)
    return ob, im, n


def backen(ob, im, n, proben, filter_):
    sc = bpy.context.scene
    sc.cycles.samples = proben
    for o in bpy.context.view_layer.objects:
        o.select_set(o == ob)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.bake(type="DIFFUSE", pass_filter=filter_, margin=0, use_clear=True)
    a = np.empty(im.size[0] * im.size[1] * 4, np.float32)
    im.pixels.foreach_get(a)
    return a.reshape(-1, 4)[:n * 6, :3].reshape(6, n, 3)


def licht(name, art, ort, farbe, watt, nach=None, winkel=0):
    d = bpy.data.lights.new(name, art)
    d.energy, d.color = watt, farbe
    if art != "AREA":
        d.shadow_soft_size = .04
    if art == "SPOT":
        d.spot_size, d.spot_blend = math.radians(winkel * 2), .8
    o = bpy.data.objects.new(name, d)
    o.location = ort
    if nach is not None:
        o.rotation_euler = (nach - ort).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(o)
    return o


def fuellen(a, ok):
    """Ungültige Punkte (in Wänden und Möbeln, außerhalb) vom Nachbarn übernehmen, sonst zieht es dort dunkle Ränder"""
    a, g = a.copy(), ok.astype(np.float32)
    for _ in range(8):
        s, w = np.zeros_like(a), np.zeros_like(g)
        for ax in range(3):
            for v in (1, -1):
                ag, gg = np.roll(a * g[..., None], v, ax), np.roll(g, v, ax)
                rand = [slice(None)] * 3
                rand[ax] = 0 if v == 1 else -1
                ag[tuple(rand)], gg[tuple(rand)] = 0, 0
                s, w = s + ag, w + gg
        neu = (g == 0) & (w > 0)
        a[neu] = s[neu] / w[neu][:, None]
        g[neu] = 1
    return a


def glaetten(a, ok):
    """Restliches Rauschen: Mittel mit den gültigen Nachbarn (1 2 1 je Achse)"""
    g = ok.astype(np.float32)
    a = a * g[..., None]
    for ax in range(3):
        rand = [(1, 1) if x == ax else (0, 0) for x in range(3)]
        def weich(q):
            p = np.pad(q, rand + [(0, 0)] * (q.ndim - 3))
            s = lambda v: tuple(slice(v, p.shape[ax] - 2 + v) if x == ax else slice(None) for x in range(3))
            return p[s(0)] * .25 + p[s(1)] * .5 + p[s(2)] * .25
        a, g = weich(a), weich(g)
    return np.where(ok[..., None], a / np.maximum(g, 1e-6)[..., None], 0)


def main(proben):
    raum = szene()
    ok = punkte(raum)
    ob, im, n = messflaechen(ok)
    print("LICHT Punkte %d von %d, Backbild %d" % (n, ok.size, im.size[0]))
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    p = bpy.context.preferences.addons["cycles"].preferences
    for art in ("OPTIX", "CUDA"):
        try:
            p.compute_device_type = art
            p.get_devices()
            for d in p.devices:
                d.use = d.type == art
            if any(d.use for d in p.devices):
                sc.cycles.device = "GPU"
                break
        except TypeError:
            pass
    sc.cycles.max_bounces, sc.cycles.diffuse_bounces = 8, 6
    sc.cycles.caustics_reflective = sc.cycles.caustics_refractive = False
    sc.cycles.sample_clamp_indirect = 4
    sc.cycles.use_adaptive_sampling = False
    welt = bpy.data.worlds.new("Himmel")
    sc.world = welt
    welt.use_nodes = True
    himmel = next(x for x in welt.node_tree.nodes if x.type == "BACKGROUND").inputs
    himmel["Color"].default_value = (1, 1, 1, 1)
    glut = [x for m in bpy.data.materials if m.node_tree and m.name.startswith("Innen_Leuchtet") for x in m.node_tree.nodes if x.type == "BSDF_PRINCIPLED"]
    assert glut
    def glueh(v):
        for x in glut:
            x.inputs["Emission Strength"].default_value = v
    # Stärke: Lichter im Spiel fallen mit 1/Abstand, in Cycles mit 1/Abstand²; gleich hell bei 1,8 m (Punktlicht P: Wert P / (4 pi² d²))
    watt = lambda e: e * 4 * math.pi ** 2 * 1.8
    # 1. Widerschein der Strahler (ohne direktes Licht)
    himmel["Strength"].default_value = 0
    glueh(0)
    an = [licht("Spot", "SPOT", v, warm(w), watt(e), z, g) for v, z, e, g, w in lampen()]
    a = backen(ob, im, n, proben, {"INDIRECT"})
    print("LICHT Strahler im Mittel", a.mean((0, 1)).round(4))
    # 2. Birnen und leuchtende Flächen
    for o in an:
        bpy.data.objects.remove(o)
    an = [licht("Birne", "POINT", Vector((u, 3.38, 1.86)), warm(1), watt(BIRNE) / 1.8) for u in (2.75, 3.75, 4.75)]
    glueh(LEUCHTEN)
    b = backen(ob, im, n, proben, {"DIRECT", "INDIRECT"})
    print("LICHT Birnen und Leuchten", b.mean((0, 1)).round(4))
    # 3. Himmel, dazu das durchscheinende Dach des Lagers
    for o in an:
        bpy.data.objects.remove(o)
    glueh(0)
    himmel["Strength"].default_value = 1
    dach = licht("Dach", "AREA", Vector((1.55, 6.63, 2.2)), (1, 1, 1), 2.6 * 1.0 * math.pi * .5)
    dach.data.shape, dach.data.size, dach.data.size_y = "RECTANGLE", 2.6, 1.0
    c = backen(ob, im, n, proben * 2, {"DIRECT", "INDIRECT"})
    print("LICHT Himmel", c.mean((0, 1)).round(4))
    roh = np.concatenate([a + b, (c @ np.array([.3, .6, .1]))[..., None]], 2)
    print("LICHT 99,9 %", np.quantile(roh.reshape(-1, 4), .999, 0).round(3), "Median", np.median(roh.reshape(-1, 4), 0).round(3))
    aus = np.zeros((NW, 6, NH, NU, 4), np.float32)
    for r in range(6):
        g = np.zeros((NW, NH, NU, 4), np.float32)
        g[ok] = roh[r]
        aus[:, r] = fuellen(glaetten(g, ok), ok)
    aus = np.sqrt(np.clip(aus / np.array([BEREICH_LAMPE] * 3 + [BEREICH_TAG]), 0, 1))
    png(ZIEL, np.round(aus * 255).astype(np.uint8).reshape(NW * 6 * NH, NU, 4))


def png(pfad, a):
    h, w = a.shape[:2]
    # Filter "Sub" je Zeile: weiche Verläufe packen sich damit gut
    d = a.reshape(h, -1).copy()
    d[:, 4:] -= a.reshape(h, -1)[:, :-4]
    roh = np.concatenate([np.ones((h, 1), np.uint8), d], 1).tobytes()
    teil = lambda k, x: struct.pack(">I", len(x)) + k + x + struct.pack(">I", zlib.crc32(k + x))
    with open(pfad, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + teil(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) + teil(b"IDAT", zlib.compress(roh, 9)) + teil(b"IEND", b""))
    print("LICHT geschrieben %s, %d x %d, %.0f kB" % (os.path.basename(pfad), w, h, os.path.getsize(pfad) / 1000))


main(int(sys.argv[sys.argv.index("--") + 1]) if "--" in sys.argv else 256)
