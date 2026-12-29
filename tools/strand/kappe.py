# Baseballkappe aus Cord: EINE Form für alle (Badegäste in build_gaeste_dinge.py, Cliff und Flippy in tools/character/npc/fertig.py).
# Ausgangsmodell mit Meshy über fal.ai erzeugt (nur aus Text, ohne Logo; das Modell enthielt zwei Kappen, wir nehmen die mit x < 0).
# Rohdaten nur lokal: blender/modelle/kappe im Haupt-Checkout (meshy_roh.glb → kappe.blend, kappe_farbe/_relief/_rau.jpg).
#
# Neu aufbereiten:  blender -b --factory-startup --python tools/strand/kappe.py -- C:/projecte/wakeportGame/blender/modelle/kappe
# Koordinaten: vorne = -Y, x = 0 Mitte, z = 0 seitlicher Rand, Meter, Breite außen 2 * B. Das Farbbild ist neutral grau und wird mit der
# Farbe je Ecke (Col) malgenommen: stoff (Weiß = färbt das Spiel ein), rand (innen), unten (Schirm unten), metall, bunt (Stickerei).
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

ROH = "C:/projecte/wakeportGame/blender/modelle/kappe"
B, T, H = .093, .110, .118                               # halbe Breite, halbe Tiefe am Rand, Höhe bis zum Knopf (misst aufbereiten())
TEILE = ("stoff", "rand", "unten", "metall")
ECKE = .10                                               # rechts oben im Bild frei für die Stickerei


def weich(a, r):
    n = int(r * 3) + 1
    k = np.exp(-.5 * (np.arange(-n, n + 1) / r) ** 2)
    k /= k.sum()
    for ax in (0, 1):
        g = np.fft.rfft(np.roll(np.pad(k, (0, a.shape[ax] - len(k))), -n))
        a = np.fft.irfft(np.fft.rfft(a, axis=ax) * (g[:, None] if ax == 0 else g[None]), a.shape[ax], axis=ax)
    return a


def pixel(i):
    v = np.empty(i.size[0] * i.size[1] * 4, np.float32)
    i.pixels.foreach_get(v)
    return v.reshape(i.size[1], i.size[0], 4)[..., :3].copy()


def bild(a, pfad):
    o = bpy.data.images.new("x", a.shape[1], a.shape[0])
    o.colorspace_settings.name = "Non-Color"
    o.pixels.foreach_set(np.concatenate([np.clip(a, 0, 1), np.ones((*a.shape[:2], 1))], 2).astype(np.float32).ravel())
    o.filepath_raw, o.file_format = pfad, "JPEG"
    o.save(quality=90)
    bpy.data.images.remove(o)


def stickerei(n):
    """Aufnäher: Sonne über Wellen (erfunden), gestickt. → Farbe, Relief (beide n x n)"""
    m = .045 / n
    Y, X = (np.mgrid[0:n, 0:n] + .5) * m
    ex, ey = X / .0225 - 1, Y / .0225 - 1
    rr = np.hypot(ex, ey)
    grund, sonne, welle = (.10, .20, .30), (.93, .60, .17), (.90, .88, .80)
    E = np.zeros((n, n, 3)) + grund
    fd = np.sin(X * math.tau / .0009)
    HE = np.full((n, n), .0002)
    s = np.hypot(ex, ey - .16)
    for w in (s < .43, (s > .52) & (s < .70) & (np.cos(np.arctan2(ey - .16, ex) * 14) > .35)):
        E[w] = sonne
        HE = np.where(w, .0005 + .00010 * fd, HE)
    for k in range(3):
        d = np.abs(ey + .12 + .22 * k - .060 * np.sin(ex * 7.5 + k * 1.5))
        E[d < .115] = grund
        E[d < .065] = welle
        HE = np.where(d < .065, .0005, np.where(d < .115, .0002, HE))
    sa = rr > .86
    E[sa] = welle
    HE = np.where(sa, .0009 * np.sqrt(np.clip(1 - ((rr - .94) / .09) ** 2, 0, 1)) + .00012 * np.sin(np.arctan2(ey, ex) * 90), HE)
    gy, gx = np.gradient(HE, m)
    N = np.stack([-gx, -gy, np.ones_like(gx)], 2)
    return E * (1 + .08 * fd)[..., None], N / np.linalg.norm(N, axis=2, keepdims=True) * .5 + .5


def aufbereiten(D, BW=2048):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    bpy.ops.import_scene.gltf(filepath=D + "/meshy_roh.glb")
    o = next(o for o in bpy.data.objects if o.type == "MESH")
    me = o.data
    me.transform(o.matrix_world)
    o.parent = None
    o.matrix_world = Matrix()
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.x > .15], context="VERTS")
    # Drehung um die Hochachse und Mitte: beste Spiegelgleichheit
    P = np.array([v.co for v in bm.verts])
    P = P[::3]
    from mathutils.kdtree import KDTree
    best = (9e9,)
    for g in np.arange(60, 121, 1.5):
        r = math.radians(g)
        x, y = P[:, 0] * math.cos(r) - P[:, 1] * math.sin(r), P[:, 0] * math.sin(r) + P[:, 1] * math.cos(r)
        kd = KDTree(len(P))
        for i in range(len(P)):
            kd.insert((x[i], y[i], P[i, 2]), i)
        kd.balance()
        for m in np.arange(-.02, .021, .005) + (x.max() + x.min()) / 2:
            f = sum(min(kd.find((2 * m - x[i], y[i], P[i, 2]))[2], .03) for i in range(0, len(P), 4))
            if f < best[0]:
                best = (f, g, m)
    print("DREHUNG", best)
    bm.transform(Matrix.Rotation(math.radians(best[1]), 4, "Z"))
    bm.transform(Matrix.Translation((-best[2], 0, 0)))
    C = np.array([v.co for v in bm.verts])
    s = 2 * B / (np.percentile(C[:, 0], 99.7) - np.percentile(C[:, 0], .3))
    bm.transform(Matrix.Scale(s, 4))
    C *= s
    knopf = C[C[:, 2].argmax()]
    seite = C[(np.abs(C[:, 0]) > B * .85)]
    z0, hy = np.percentile(seite[:, 2], 2), C[:, 1].max()
    vorn = C[(np.abs(C[:, 0]) < .012) & (C[:, 2] > knopf[2] - .060)][:, 1].min()
    # Mitte in y: der Rand ist hinten bei hy (ohne Schnalle ca. 4 mm weniger); vorne am Ansatz des Schirms
    bm.transform(Matrix.Translation((0, T - hy + .004, -z0)))
    C += (0, T - hy + .004, -z0)
    print("MASSE", "y", C[:, 1].min(), C[:, 1].max(), "z", C[:, 2].min(), C[:, 2].max(), "Knopf y", knopf[1] + T - hy, "vorn", vorn + T - hy)
    bm.normal_update()
    # innen: Strahl nach außen trifft noch die Außenhaut
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=2e-5)      # sonst harte Kanten an den Bildnähten
    kx = knopf[1] + T - hy
    # Platz für Stirn und Haar: vorne samt Schirm 13 mm vor, Stirnfelder voller, hinten etwas weiter
    stufe = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(min(max((x - a) / (b - a), 0), 1))
    for v in bm.verts:
        x, y, z = v.co
        oben = stufe(.035, .075, z) * (1 - stufe(.104, .120, z))
        vor, zur = stufe(0, .085, -y), stufe(.02, .10, y)
        v.co.y += -.013 * vor - .016 * vor * oben + .006 * zur + .010 * zur * oben
        v.co.x *= 1 + .10 * oben
        v.co.z += .004 * stufe(.05, .11, z)
    bm.normal_update()
    bv = BVHTree.FromBMesh(bm)
    teil = bm.faces.layers.int.new("teil")
    weg = []
    for f in bm.faces:
        c = f.calc_center_median()
        achse = Vector((c.x, c.y, (c.z - .02) if c.z > .02 else 0))
        innen = f.normal.dot(achse) < 0 and c.y > -.10 and bv.ray_cast(c + achse.normalized() * .0006, achse.normalized(), .03)[0] is not None
        if innen:
            f[teil] = 1
            if c.z > .042 and (c.y < .055 or abs(c.x) > .058 or c.z > .092) and (math.hypot(c.x, c.y - kx) > .022 or c.z < H - .030):
                weg.append(f)                            # Futter oben sieht nie jemand
        elif f.normal.z < -.75 and c.y < -.085 and c.z < .06 and bv.ray_cast(c - Vector((0, 0, .0006)), Vector((0, 0, -1)), .03)[0] is None:
            f[teil] = 2
    n0 = len(bm.faces)
    # Knopf: der von Meshy ist offen, sauberer Stoffknopf an derselben Stelle, darunter ein Stück Stoff gegen Lücken (UV aus dem Stoff daneben)
    spitze = max((v for v in bm.verts), key=lambda v: v.co.z).co.copy()
    um = lambda c: math.hypot(c.x - spitze.x, c.y - spitze.y)
    boden = float(np.median([v.co.z for v in bm.verts if .013 < um(v.co) < .020 and v.co.z > spitze.z - .015 and v.normal.z > .5]))
    weg = list({*weg, *(f for f in bm.faces if um(f.calc_center_median()) < .013 and f.calc_center_median().z > boden + .0008)})
    uvl = bm.loops.layers.uv[0]
    quelle = min((f for f in bm.faces if f.normal.y < -.4 and f.normal.z > .3 and f[teil] == 0 and .04 < um(f.calc_center_median()) < .07), key=lambda f: -f.calc_area())
    a, b, c = quelle.loops[:3]
    e1, e2 = b.vert.co - a.vert.co, c.vert.co - a.vert.co
    x1, x2 = b[uvl].uv - a[uvl].uv, c[uvl].uv - a[uvl].uv
    ex = Vector((1, 0, 0))
    ex = (ex - quelle.normal * ex.dot(quelle.normal)).normalized()
    ey = quelle.normal.cross(ex)
    m2 = Matrix(((e1.dot(ex), e2.dot(ex)), (e1.dot(ey), e2.dot(ey)))).inverted()
    s0 = (a[uvl].uv + b[uvl].uv + c[uvl].uv) / 3
    def uvk(p):
        k = m2 @ Vector(((p.x - spitze.x) * .8, (p.y - spitze.y) * .8))
        return s0 + x1 * k.x + x2 * k.y
    bmesh.ops.delete(bm, geom=weg, context="FACES")
    def tief(i, r):                                      # knapp unter dem Stoff
        h = bv.ray_cast(Vector((spitze.x + math.cos(i * math.tau / 18) * r, spitze.y + math.sin(i * math.tau / 18) * r, 1)), Vector((0, 0, -1)))[0]
        return min(h.z, boden + .001) - .0007
    ringe = [[bm.verts.new((spitze.x + math.cos(i * math.tau / 18) * r, spitze.y + math.sin(i * math.tau / 18) * r, tief(i, r) if z is None else boden + z)) for i in range(18)]
             for r, z in ((.0190, None), (.0145, None), (.0088, .0002), (.0094, .0012), (.0088, .0034), (.0066, .0050), (.0034, .0057))]
    oben = bm.verts.new((spitze.x, spitze.y, boden + .0059))
    neu = [[x[i], x[(i + 1) % 18], y[(i + 1) % 18], y[i]] for x, y in zip(ringe, ringe[1:]) for i in range(18)] + [[ringe[-1][i], ringe[-1][(i + 1) % 18], oben] for i in range(18)]
    for q in neu:
        f = bm.faces.new(q)
        f.smooth, f.material_index = True, 0
        for l in f.loops:
            l[uvl].uv = uvk(l.vert.co)
    bm.to_mesh(me)
    print("FLAECHEN", n0, "→", len(me.polygons))
    # UV neu packen und Bilder umbacken
    alt = me.uv_layers[0]
    alt.name = "alt"
    me.uv_layers.new(name="UVMap")
    neu = me.uv_layers["UVMap"]
    me.uv_layers.active = neu
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(margin=.003, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    uv = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers["UVMap"].data.foreach_get("uv", uv)
    me.uv_layers["UVMap"].data.foreach_set("uv", uv * (1 - ECKE))
    mat = me.materials[0]
    nt = mat.node_tree
    bs = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    aus = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
    q = nt.nodes.new("ShaderNodeUVMap")
    q.uv_map = "alt"
    for n in nt.nodes:
        if n.type == "TEX_IMAGE":
            nt.links.new(q.outputs[0], n.inputs["Vector"])
        if n.type == "NORMAL_MAP":
            n.uv_map = "alt"
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 4
    em = nt.nodes.new("ShaderNodeEmission")
    ziel = nt.nodes.new("ShaderNodeTexImage")
    nt.nodes.active = ziel
    erg = {}
    for art in ("farbe", "rau", "relief"):
        i = bpy.data.images.new(art, BW, BW, float_buffer=True)
        i.colorspace_settings.name = "Non-Color"
        ziel.image = i
        if art == "relief":
            nt.links.new(bs.outputs[0], aus.inputs[0])
            bpy.ops.object.bake(type="NORMAL", margin=6)
        else:
            e = bs.inputs["Base Color" if art == "farbe" else "Roughness"].links[0].from_socket
            nt.links.new(e, em.inputs[0])
            nt.links.new(em.outputs[0], aus.inputs[0])
            bpy.ops.object.bake(type="EMIT", margin=6)
        erg[art] = pixel(i)
    F = np.where(erg["farbe"] < .0031308, erg["farbe"] * 12.92, 1.055 * np.clip(erg["farbe"], 1e-6, 1) ** (1 / 2.4) - .055)      # → sRGB
    hell = F @ (.3, .59, .11)
    voll = hell > .05
    print("FARBE", np.median(F[voll], 0), "hell", np.percentile(hell[voll], (5, 50, 95)))
    # Metall: Flächen, die deutlich gelber/dunkler sind als der Stoff
    uv = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers["UVMap"].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    satt = weich(F[..., 0] - F[..., 2], 3)
    ta, mz = me.attributes["teil"].data, 0
    for p in me.polygons:
        u = uv[list(p.loop_indices)].mean(0) * BW
        if satt[int(u[1]) % BW, int(u[0]) % BW] > .175 and p.center.y > .09 and p.center.z < .05:
            ta[p.index].value = 3
            mz += 1
    print("METALL", mz)
    # neutral grau: große Helligkeitsunterschiede raus, Rippen kräftiger (Vorlage des Nutzers: Rillen deutlich dunkler)
    mw = voll.astype(float)
    mittel = weich(hell * mw, 14) / np.maximum(weich(mw, 14), .02)
    fein = hell / np.maximum(mittel, .05)
    gross = np.clip(mittel / np.median(mittel[voll]), .5, 1.1)
    G = np.clip(.80 * gross ** 1.1 * np.clip(fein, .4, 1.4) ** 2.4, .04, 1)
    G = np.where(voll, G, .7)
    farbe = np.repeat(G[..., None], 3, 2)
    N = erg["relief"] * 2 - 1
    N[..., :2] *= 1.25
    N /= np.maximum(np.linalg.norm(N, axis=2, keepdims=True), 1e-5)
    relief = np.where(voll[..., None], N * .5 + .5, (.5, .5, 1))
    rau = np.where(voll[..., None], np.clip(erg["rau"] + .15, .88, 1), .9)
    n = int(BW * ECKE) - 8
    E, EN = stickerei(n)
    farbe[-n - 2:-2, -n - 2:-2], relief[-n - 2:-2, -n - 2:-2], rau[-n - 2:-2, -n - 2:-2] = E, EN, .6
    for a, art in ((farbe, "farbe"), (relief, "relief"), (rau, "rau")):
        bild(a, f"{D}/kappe_{art}.jpg")
    me.uv_layers.remove(me.uv_layers["alt"])
    me.materials.clear()
    me.name = o.name = "kappe"
    for i in list(bpy.data.images):
        bpy.data.images.remove(i)
    bpy.ops.wm.save_as_mainfile(filepath=D + "/kappe.blend", compress=True)
    for f in os.listdir(D):
        if f.endswith(".blend1"):
            os.remove(f"{D}/{f}")


def netz(name, farben, mit_stickerei=False, m=None):
    """Blender-Netz mit UV und Farbe je Ecke (sRGB je Teil), auf Wunsch mit Aufnäher vorne."""
    with bpy.data.libraries.load(ROH + "/kappe.blend") as (_, zu):
        zu.meshes = ["kappe"]
    bm = bmesh.new()
    bm.from_mesh(zu.meshes[0])
    bpy.data.meshes.remove(zu.meshes[0])
    teil, uv = bm.faces.layers.int["teil"], bm.loops.layers.uv["UVMap"]
    if mit_stickerei:
        bv = BVHTree.FromBMesh(bm)
        r0, z0 = .0205, .071
        hit, nn, _, _ = bv.ray_cast(Vector((0, -.3, z0)), Vector((0, 1, 0)))
        nn = Vector((0, nn.y, nn.z)).normalized()
        hoch = (Vector((0, 0, 1)) - nn * nn.z).normalized()
        rund = m.col[0].length / m.col[2].length if m else 1      # bleibt rund, auch wenn die Kappe höher gezogen wird
        def punkt(x, y, d):
            p, n2, _, _ = bv.ray_cast(hit + Vector((x, 0, 0)) + hoch * y * rund + nn * .05, -nn)
            return p + nn * d
        ringe = [[bm.verts.new(punkt(0, 0, .0016))]]
        for r, d in ((.33, .0016), (.66, .0016), (.95, .0016), (.99, .0009), (1., -.0025)):
            ringe.append([bm.verts.new(punkt(math.cos(i * math.tau / 24) * r * r0, math.sin(i * math.tau / 24) * r * r0, d)) for i in range(24)])
        mitte, halb = 1 - (int(2048 * ECKE) - 8) / 4096 - 1 / 1024, (int(2048 * ECKE) - 8) / 4096
        for k in range(5):
            for i in range(24):
                j = (i + 1) % 24
                q = [(0, 0), (1, i), (1, j)] if k == 0 else [(k, i), (k + 1, i), (k + 1, j), (k, j)]
                f = bm.faces.new([ringe[a][b] for a, b in q])
                f[teil] = 4
                f.smooth = True
                for l, (a, b) in zip(f.loops, q):
                    r = (0, .33, .66, .93, .97, .985)[a] * halb
                    l[uv].uv = mitte + math.cos(b * math.tau / 24) * r, mitte + math.sin(b * math.tau / 24) * r
    if m:
        bm.transform(m)
    return fertig(bm, name, farben)


def fertig(bm, name, farben):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    c = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    for p in me.polygons:
        f = farben[(*TEILE, "bunt")[me.attributes["teil"].data[p.index].value]]
        for i in p.loop_indices:
            c.data[i].color_srgb = (*f, 1)
    me.attributes.remove(me.attributes["teil"])
    me.color_attributes.active_color = me.color_attributes["Col"]
    return me


def material(name, farbe=None, form="kappe"):
    """Material für Blender und glTF: Farbbild mal Farbe je Ecke, Relief, Rauheit. farbe = Einfärbung nur für die Vorschau."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bs = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")

    def tex(art, srgb):
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(f"{ROH}/{form}_{art}.jpg", check_existing=True)
        t.image.colorspace_settings.name = "sRGB" if srgb else "Non-Color"
        return t.outputs["Color"]

    def mal(a, b):
        x = nt.nodes.new("ShaderNodeMix")
        x.data_type, x.blend_type = "RGBA", "MULTIPLY"
        x.inputs[0].default_value = 1
        e = [s for s in x.inputs if s.type == "RGBA"]
        nt.links.new(a, e[0])
        if isinstance(b, tuple):
            e[1].default_value = (*b, 1)
        else:
            nt.links.new(b, e[1])
        return next(s for s in x.outputs if s.type == "RGBA")

    col = nt.nodes.new("ShaderNodeVertexColor")
    col.layer_name = "Col"
    f = mal(tex("farbe", True), col.outputs["Color"])
    nt.links.new(mal(f, farbe) if farbe else f, bs.inputs["Base Color"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tex("relief", False), nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bs.inputs["Normal"])
    nt.links.new(tex("rau", False), bs.inputs["Roughness"])
    return mat


if __name__ == "__main__":
    aufbereiten(sys.argv[sys.argv.index("--") + 1])
