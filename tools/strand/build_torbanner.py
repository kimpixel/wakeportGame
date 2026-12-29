# Textilbanner "WAKE PORT" am rechten Flügel des blauen Tors: echtes Tuch mit Falten aus der Stoffsimulation, an Ösen mit Schnüren
# am Rahmen festgebunden, am freien Ende um den Holm gelegt. Der Wind bewegt es (Material "Stoff_Banner", BeachProps._build_bar,
# shaders/banner.gdshader; UV-Ebene "Wind" = (0, Beweglichkeit)), das Gewebe kommt im Strand-Modus aus stoff_gewebe.png.
#
# 1) blender -b --factory-startup --python tools/strand/build_torbanner.py -- ZIEL.blend      simuliert und malt das Bild (ca. 20 s)
# 2) im offenen Master: Skript laden (__name__ nicht "__main__", __file__ gesetzt), in_master(ZIEL.blend); danach export_strand.ps1
import importlib.util
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

LANG = 2.25                                   # Flügel wie in build_zugang.tor_blau (Rahmen 0..LANG, Höhe .10..2.02)
X0, X1, Z0, Z1 = .0, 2.20, .115, 1.985        # Tuch vorne
NX, NZ = 88, 76                               # Simulation; ins Spiel kommt jeder zweite Punkt
VORNE = -.036                                 # der Rahmen reicht bis y = -.03
FLUEGEL = Matrix.Translation((2.4 + LANG * math.cos(math.radians(106)), .02 + LANG * math.sin(math.radians(106)), 0)) @ Matrix.Rotation(math.radians(106 - 180), 4, "Z")
NAME = "tor_blau"


def zugang():
    s = importlib.util.spec_from_file_location("zugang_helfer", os.path.join(os.path.dirname(os.path.abspath(__file__)), "build_zugang.py"))
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


def bild(pfad, Z):
    """Bedruckter schwarzer Stoff: leicht ausgeblichen, Saum mit Naht, Farbe etwas in den Stoff gezogen"""
    f = 3
    _, _, b, h = Z.FELD["tuch"]
    tmp = pfad + "_schrift.png"
    Z.schrift(tmp, "tuch", f)
    im = bpy.data.images.load(tmp)
    w, k = im.size
    a = np.empty(w * k * 4, np.float32)
    im.pixels.foreach_get(a)
    a = a.reshape(k, w, 4)[::-1]
    c = a[..., :3] / np.maximum(a[..., 3:], 1e-4) * (a[..., 3:] > 1e-4) + np.array((.13, .13, .14)) * (1 - a[..., 3:])
    rng = np.random.default_rng(4)

    def rauschen(r):
        fy, fx = np.fft.fftfreq(k)[:, None], np.fft.fftfreq(w)[None]
        g = np.fft.ifft2(np.fft.fft2(rng.standard_normal((k, w))) * np.exp(-2 * np.pi ** 2 * r * r * (fx * fx + fy * fy))).real
        return g / g.std()
    y, x = np.mgrid[0:k, 0:w]
    c = c * (1 + .05 * rauschen(90) + .035 * rauschen(1.2))[..., None]
    c = c * .93 + .012 + .010 * np.clip(rauschen(140), 0, 2)[..., None]           # Staub und Sonne
    unten = np.clip((y / k - .86) / .14, 0, 1) ** 2 * np.clip(.7 + .4 * rauschen(30), 0, 1.4)
    c += (np.array((.40, .36, .30)) - c) * .30 * unten[..., None]                   # Spritzer vom Weg
    d = np.minimum(np.minimum(x, w - 1 - x), np.minimum(y, k - 1 - y)) / w * (X1 - X0)
    c *= (1 - .35 * np.exp(-((d - .040) / .0018) ** 2) - .12 * np.exp(-((d - .043) / .004) ** 2))[..., None]     # Saum
    stich = np.exp(-((d - .034) / .0011) ** 2) * (np.sin(np.where(np.minimum(x, w - 1 - x) < np.minimum(y, k - 1 - y), y, x) * .9) > -.2)
    c += .10 * stich[..., None]
    aus = bpy.data.images.new("aus", w, k)
    p = np.ones((k, w, 4), np.float32)
    p[..., :3] = np.clip(c, 0, 1)
    aus.pixels.foreach_set(p[::-1].ravel())
    aus.filepath_raw, aus.file_format = pfad, "JPEG"
    aus.save(quality=91)
    os.remove(tmp)


def oesen():
    """(i, j, Seite) der Ösen im Simulationsgitter; oben fehlt eine, dort hängt das Tuch durch (Foto)"""
    o = []
    for n in range(7):
        i = round(2 + (NX - 4) * n / 6)
        o.append((i, 2, "unten"))
        if n != 1:
            o.append((i, NZ - 2, "oben"))
    for n in range(1, 5):
        o.append((NX - 2, round(2 + (NZ - 4) * n / 5), "rechts"))
    return o


def simulieren():
    sc = bpy.context.scene
    rng = np.random.default_rng(3)
    v = [(X0 + (X1 - X0) * i / NX, VORNE - .012 - .006 * rng.random(), Z0 + (Z1 - Z0) * j / NZ) for j in range(NZ + 1) for i in range(NX + 1)]
    f = [(j * (NX + 1) + i, j * (NX + 1) + i + 1, (j + 1) * (NX + 1) + i + 1, (j + 1) * (NX + 1) + i) for j in range(NZ) for i in range(NX)]
    me = bpy.data.meshes.new("tuch")
    me.from_pydata(v, [], f)
    ob = bpy.data.objects.new("tuch", me)
    sc.collection.objects.link(ob)
    fest = {j * (NX + 1) for j in range(NZ + 1)}                                    # liegt links stramm um den Holm
    for i, j, _ in oesen():
        fest |= {(j + b) * (NX + 1) + i + a for a in (-1, 0, 1) for b in (-1, 0, 1)}
    vg = ob.vertex_groups.new(name="fest")
    vg.add(list(fest), 1, "REPLACE")
    m = ob.modifiers.new("Tuch", "CLOTH")
    s = m.settings
    s.quality, s.mass, s.vertex_group_mass = 8, .25, "fest"
    s.tension_stiffness = s.compression_stiffness = 25
    s.shear_stiffness, s.bending_stiffness = 8, .10
    s.shrink_min = -.038                                                            # etwas größer als der Rahmen: Falten
    m.collision_settings.distance_min = .004
    # Rahmen und Stäbe als Fläche dahinter
    w = bpy.data.meshes.new("wand")
    w.from_pydata([(-1, VORNE + .004, -1), (4, VORNE + .004, -1), (4, VORNE + .004, 4), (-1, VORNE + .004, 4)], [], [(0, 1, 2, 3)])
    wo = bpy.data.objects.new("wand", w)
    sc.collection.objects.link(wo)
    wo.modifiers.new("Hart", "COLLISION")
    sc.frame_end = m.point_cache.frame_end = 90
    for i in range(1, 91):
        sc.frame_set(i)
    e = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
    p = np.array([q.co[:] for q in e.vertices]).reshape(NZ + 1, NX + 1, 3)
    p[..., 1] = np.minimum(p[..., 1], VORNE)
    print("TUCH wölbt sich %.3f bis %.3f m, Oberkante %.3f bis %.3f" % ((VORNE - p[..., 1]).min(), (VORNE - p[..., 1]).max(), p[-1, :, 2].min(), p[-1, :, 2].max()))
    return p


def bauen(ziel):
    Z = zugang()
    jpg = os.path.splitext(ziel)[0] + ".jpg"
    bild(jpg, Z)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    p = simulieren()
    pins = np.array([p[j, i] for i, j, _ in oesen()])
    v, uv, wind, f, mat = [], [], [], [], []
    g = p[::2, ::2]
    nz, nx = g.shape[:2]
    # hinten um den Holm: drei Spalten vor dem Tuch
    um = [(.115, .040), (.03, .036), (-.006, .034)]
    for j in range(nz):
        for n, (x, y) in enumerate(um):
            v.append((x, y, g[j, 0, 2]))
            uv.append((.004 + .001 * n, .03 + .94 * j / (nz - 1)))
            wind.append(0)
        for i in range(nx):
            q = g[j, i].copy()
            if i == 0:
                q[0] -= .006
            r = min(np.hypot(*(pins - q)[:, [0, 2]].T).min(), q[0] - X0)
            v.append(tuple(q))
            uv.append((.004 + .992 * i / (nx - 1), .004 + .992 * j / (nz - 1)))
            wind.append(float(np.clip(r / .42, 0, 1) ** 1.3))
    k = nx + len(um)
    f = [(j * k + i, j * k + i + 1, (j + 1) * k + i + 1, (j + 1) * k + i) for j in range(nz - 1) for i in range(k - 1)]
    mat = [1] * len(f)
    farbe = lambda n: ((Z.H.PAL.index(n) + .5) * Z.H.PX / Z.TW, 8 / Z.TH)

    def dazu(punkte, flaechen, ton):
        o = len(v)
        v.extend(tuple(q) for q in punkte)
        uv.extend([farbe(ton)] * len(punkte))
        wind.extend([0] * len(punkte))
        f.extend(tuple(o + i for i in q) for q in flaechen)
        mat.extend([0] * len(flaechen))
    for i, j, seite in oesen():
        c = Vector(p[j, i])
        y = float(p[max(j - 1, 0):j + 2, i - 1:i + 2, 1].min()) - .003
        n = 10                                                                      # Messingring, flach gewölbt
        ring = [(c.x + r * math.cos(math.tau * a / n), y - h, c.z + r * math.sin(math.tau * a / n)) for r, h in ((.014, -.003), (.0105, .002), (.006, .0)) for a in range(n)]
        dazu(ring, [(r * n + a, r * n + (a + 1) % n, (r + 1) * n + (a + 1) % n, (r + 1) * n + a) for r in range(2) for a in range(n)], "zink")
        dazu([(c.x + .0065 * math.cos(math.tau * a / 8), y - .0005, c.z + .0065 * math.sin(math.tau * a / 8)) for a in range(8)], [tuple(range(8))], "schwarz")
        kante = {"oben": (0, 2.027 - c.z), "unten": (0, .093 - c.z), "rechts": (LANG + .007 - c.x, 0)}[seite]
        aussen = Vector((kante[0], 0, kante[1]))
        quer = Vector((0, 1, 0)).cross(aussen).normalized()
        for s in (-1, 1):                                                           # Schnur doppelt um den Rahmen
            d = quer * s * .006
            weg = [Vector((c.x, y - .002, c.z)), c + aussen * .55 + d + Vector((0, y - .003 - c.y, 0)), c + aussen + d + Vector((0, -.036 - c.y, 0)),
                   c + aussen + d + Vector((0, .036 - c.y, 0)), c + aussen * .1 + d + Vector((0, .037 - c.y, 0))]
            e = []
            for a, q in enumerate(weg):
                t = (weg[min(a + 1, 4)] - weg[max(a - 1, 0)]).normalized()
                o = t.cross(quer).normalized()
                e += [q + quer * .0032, q + o * .0032, q - quer * .0032, q - o * .0032]
            dazu(e, [(a * 4 + b, a * 4 + (b + 1) % 4, a * 4 + 4 + (b + 1) % 4, a * 4 + 4 + b) for a in range(4) for b in range(4)], "putz")
    me = bpy.data.meshes.new("Torbanner")
    me.from_pydata(v, [], f)
    me.materials.append(bpy.data.materials.new("Rest"))
    ma = bpy.data.materials.new("Stoff_Banner")
    me.materials.append(ma)
    ma.use_nodes = True
    b = next(n for n in ma.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    t = ma.node_tree.nodes.new("ShaderNodeTexImage")
    t.image = bpy.data.images.load(jpg)
    t.image.name = "tor_banner"
    t.image.pack()
    ma.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = .82
    b.inputs["Specular IOR Level"].default_value = .3
    ma.use_backface_culling = False
    a, w = me.uv_layers.new(name="UVMap"), me.uv_layers.new(name="Wind")
    for l in me.loops:
        a.data[l.index].uv, w.data[l.index].uv = uv[l.vertex_index], (0, wind[l.vertex_index])
    for q, n in zip(me.polygons, mat):
        q.material_index, q.use_smooth = n, True
    ob = bpy.data.objects.new("Torbanner", me)
    bpy.context.scene.collection.objects.link(ob)
    bpy.ops.wm.save_as_mainfile(filepath=ziel)
    print("BANNER", len(me.polygons), "Flächen")


def in_master(ziel):
    import bmesh
    ob = next(o for o in bpy.data.objects if o.type == "MESH" and o.data.name.split(".")[0] == NAME and "Vorlage" not in o.name)
    with bpy.data.libraries.load(ziel) as (_, her):
        her.meshes = ["Torbanner"]
    neu, me = her.meshes[0], ob.data
    ma = neu.materials[1]
    alt = bpy.data.materials.get("Stoff_Banner")
    if alt and alt != ma:                                                           # zweiter Lauf: altes Material ersetzen
        ma.name, alt.name = "neu", "alt"
        ma.name = "Stoff_Banner"
        for i, m in enumerate(me.materials):
            if m == alt:
                me.materials[i] = ma
        bpy.data.materials.remove(alt)
    im = next(n for n in ma.node_tree.nodes if n.type == "TEX_IMAGE").image
    for b in [b for b in bpy.data.images if b != im and b.name.split(".")[0] == "tor_banner"]:
        bpy.data.images.remove(b)
    im.filepath_raw = "//tor_banner.jpg"
    im.name = "tor_banner"                                                          # Dateiname im Spiel: zugang_tor_banner.jpg
    if ma.name not in me.materials:
        me.materials.append(ma)
    zug, stoff = me.materials.find("Zugang"), me.materials.find("Stoff_Banner")
    bm = bmesh.new()
    bm.from_mesh(me)
    inv = FLUEGEL.inverted()
    halme = me.materials.find("Halme_Zugang")
    marke = bm.faces.layers.int.get("banner") or bm.faces.layers.int.new("banner")

    def weg(q):
        """alte Plane, schwarze Rückseite und Klammern bzw. das Tuch vom letzten Lauf"""
        if q.material_index in (halme, stoff) or q[marke]:
            return True
        p = [inv @ v.co for v in q.verts]
        return all(-.052 < a.y < -.0295 and -.001 < a.x < 2.23 and .05 < a.z < 2.01 for a in p) and max(a.y for a in p) - min(a.y for a in p) < .021 \
            and (min(a.y for a in p) < -.035)
    alte = [q for q in bm.faces if weg(q)]
    bmesh.ops.delete(bm, geom=alte, context="FACES")
    for q in bm.faces:                                                              # neue Flächen rutschen in freie Plätze, die Reihenfolge sagt nichts
        q[marke] = 0
    for q in bm.faces:
        q.tag = True
    neu.transform(FLUEGEL)
    bm.from_mesh(neu)
    marke = bm.faces.layers.int.get("banner")
    for q in [q for q in bm.faces if not q.tag]:
        q.material_index = stoff if q.material_index == 1 else zug
        q[marke] = 1
    bm.to_mesh(me)
    bm.free()
    bpy.data.meshes.remove(neu)
    me.name = NAME                                                                  # so heißt das Modell im Spiel
    me.update()
    return len(alte), len(me.polygons)


if __name__ == "__main__" and "--" in sys.argv:
    bauen(os.path.abspath(sys.argv[-1]))
