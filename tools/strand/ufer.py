# Einmalig im offenen Blender-Master ausgeführt: Ufer an der T2-Hütte nach dem Drohnenfoto des Nutzers. In den Höhendaten
# (1 m Raster) fehlen die obere Kante am Mast, die Stufe zur unteren Fläche und die Steilkante über dem Boot.
#   gelaende()  Boden (Gelaende_Kern) auf 0,5 m verfeinern und die Kanten formen. Die Höhe aus den Geodaten bleibt als
#               Punkt-Attribut "hoehe_geo"; der Export schreibt nur den Unterschied (assets/geo/strand_hoehe.json).
#   roehren()   senkrechte Betonröhren (grau und sandfarben) in zwei Reihen -> Neu_roehre, Steinplatten davor -> Neu_stein
# WAKEPORT_ROOT = Projektordner. Der Boden lässt sich danach auch von Hand formen (Sculpt-Modus).
import math
import os
import random

import bpy
import numpy as np
from mathutils import Euler, Vector

ROOT = os.environ["WAKEPORT_ROOT"]
# (x, y, Höhe) in Blender, von der Hütte zum Schuppen; Land liegt links der Laufrichtung (+x)
OBEN = [(-1.2, 0.85, 1.37), (-1.6, 0.35, 1.38), (-1.95, -0.4, 1.38), (-2.25, -1.3, 1.37), (-2.7, -2.3, 1.35), (-3.25, -3.3, 1.3)]
HANG = [(-4.6, -5.6, 1.25), (-5.2, -8.0, 1.2), (-5.6, -10.5, 1.05), (-5.2, -12.5, 0.8)]
UNTEN = [(-1.9, 5.8), (-2.5, 5.2), (-3.1, 4.4), (-3.6, 3.5), (-4.0, 2.6), (-4.25, 1.6), (-4.3, 0.6), (-4.2, -0.3)]


def stufe(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def abstand(linie, X, Y):
    """vorzeichenbehafteter Abstand (Land +) und Höhe der Kante am nächsten Punkt"""
    best = np.full(X.shape, 1e9)
    d, h = np.zeros(X.shape), np.zeros(X.shape)
    for a, b in zip(linie, linie[1:]):
        tx, ty = b[0] - a[0], b[1] - a[1]
        L = math.hypot(tx, ty)
        s = np.clip(((X - a[0]) * tx + (Y - a[1]) * ty) / L ** 2, 0, 1)
        r = np.hypot(X - a[0] - s * tx, Y - a[1] - s * ty)
        sg = np.where(tx * (Y - a[1]) - ty * (X - a[0]) >= 0, 1, -1)
        m = r < best
        best = np.where(m, r, best)
        d = np.where(m, r * sg, d)
        if len(a) > 2:
            h = np.where(m, a[2] + s * (b[2] - a[2]), h)
    return d, h


def weich_max(a, b, k=0.12):
    h = np.clip(0.5 + 0.5 * (a - b) / k, 0, 1)
    return b + (a - b) * h + k * h * (1 - h)


def form(X, Y, Z):
    d, E = abstand(OBEN + HANG, X, Y)
    d2, _ = abstand(UNTEN, X, Y)
    w = (1 - stufe(1.0, 1.5, Y)) * stufe(-16.0, -12.5, Y)              # nicht unter dem Hüttendeck, am Schuppen auslaufen
    rau = 0.05 * np.sin(X * 3.1 + Y * 1.7) * np.sin(Y * 2.3 - X)
    land = weich_max(Z, E + 0.03 * np.maximum(d, 0))
    # untere Fläche zwischen den beiden Röhrenreihen
    eben = weich_max(Z, 0.45 + 0.1 * np.clip(d2, 0, 3.5))
    eben = np.where(d2 >= 0, eben, eben + (np.minimum(Z, -0.25) - eben) * stufe(0.0, 0.45, -d2))
    # Steilkante: oben abgebrochen, unten auslaufend
    t = np.clip(-d / 1.15, 0, 1)
    steil = E + (-0.15 - E) * (1 - (1 - t) ** 1.5) + rau * np.sin(np.pi * t)
    steil = np.where(d < -1.15, -0.15 + (np.minimum(Z, -0.15) + 0.15) * stufe(1.15, 2.2, -d), steil)
    p = stufe(-1.5, -0.4, Y)
    tief = eben * p + steil * (1 - p)
    vorn = land + (tief - land) * np.where(p > 0, stufe(0.0, 0.4 + (1 - p) * 0.1, -d), 1.0)
    vorn = np.where(p > 0, vorn, steil)
    neu = np.where(d >= 0, land, vorn)
    out = Z + (neu - Z) * w
    # untere Fläche neben dem Deck (weiter vorne als die obere Kante)
    w3 = stufe(1.0, 1.5, Y) * (1 - stufe(5.6, 6.4, Y)) * (1 - stufe(-1.3, -0.7, X))
    out = np.where(w3 > 0, out + (eben - out) * w3, out)
    weg = (X < -9) | (X > 6) | (Y > 7) | (Y < -16.5)
    return np.where(weg, Z, out)


def gelaende():
    ob = bpy.data.objects["Gelaende_Kern"]
    me = ob.data
    if "hoehe_geo" not in me.attributes:
        n = len(me.vertices)
        k = int(round(n ** 0.5))
        co = np.empty(n * 3, np.float32)
        me.vertices.foreach_get("co", co)
        li, uv = np.empty(len(me.loops), np.int32), np.empty(len(me.loops) * 2, np.float32)
        me.loops.foreach_get("vertex_index", li)
        me.uv_layers[0].data.foreach_get("uv", uv)
        ij = np.rint(uv.reshape(-1, 2) * (k - 1)).astype(int)
        g = np.zeros((k, k, 3), np.float32)
        g[ij[:, 1], ij[:, 0]] = co.reshape(-1, 3)[li]
        for ax in (0, 1):                                      # Zwischenpunkte einfügen
            g = np.moveaxis(g, ax, 0)
            f = np.empty((2 * len(g) - 1, *g.shape[1:]), np.float32)
            f[::2], f[1::2] = g, (g[1:] + g[:-1]) / 2
            g = np.moveaxis(f, 0, ax)
        K = 2 * k - 1
        a = (np.arange(K - 1)[:, None] * K + np.arange(K - 1)[None]).ravel()
        q = np.stack([a, a + 1, a + K + 1, a + K], 1)          # u nach Osten, v nach Norden: Normale nach oben
        neu = bpy.data.meshes.new("Gelaende_Kern_fein")
        neu.vertices.add(K * K)
        neu.vertices.foreach_set("co", g.reshape(-1))
        neu.loops.add(q.size)
        neu.loops.foreach_set("vertex_index", q.ravel().astype(np.int32))
        neu.polygons.add(len(q))
        neu.polygons.foreach_set("loop_start", np.arange(0, q.size, 4, dtype=np.int32))
        neu.update(calc_edges=True)
        l = neu.uv_layers.new(name=me.uv_layers[0].name)
        l.data.foreach_set("uv", np.stack([q.ravel() % K, q.ravel() // K], 1).astype(np.float32).ravel() / (K - 1))
        neu.polygons.foreach_set("use_smooth", np.ones(len(q), bool))
        neu.attributes.new("hoehe_geo", "FLOAT", "POINT").data.foreach_set("value", g[..., 2].ravel())
        for m in me.materials:
            neu.materials.append(m)
        ob.data = neu
        me = neu
    n = len(me.vertices)
    co = np.empty(n * 3, np.float32)
    me.vertices.foreach_get("co", co)
    c = co.reshape(-1, 3)
    z = np.empty(n, np.float32)
    me.attributes["hoehe_geo"].data.foreach_get("value", z)
    c[:, 2] = form(c[:, 0].astype(float), c[:, 1].astype(float), z.astype(float))
    me.vertices.foreach_set("co", c.ravel())
    me.update()
    print("UFER Gelände: %d Punkte geändert, höchstens +%.2f / %.2f m" % ((abs(c[:, 2] - z) > 0.005).sum(), (c[:, 2] - z).max(), (c[:, 2] - z).min()))


# ---------------------------------------------------------------- Röhren und Steine

def atlas():
    """links grauer Beton, Mitte sandfarbener, rechts dunkler Stein"""
    im = bpy.data.images.get("Ufer_Beton")
    if im:
        bpy.data.images.remove(im)
    rng = np.random.default_rng(3)
    W, H = 384, 128
    def rausch(n):
        g = rng.random((n + 1, n + 1))
        y, x = np.linspace(0, n - 1e-3, H), np.linspace(0, n - 1e-3, 128)
        i, j = y.astype(int), x.astype(int)
        u, v = (y - i)[:, None], (x - j)[None]
        return (g[i][:, j] * (1 - v) + g[i][:, j + 1] * v) * (1 - u) + (g[i + 1][:, j] * (1 - v) + g[i + 1][:, j + 1] * v) * u
    a = np.ones((H, W, 4), np.float32)
    for k, f in enumerate(((0.63, 0.62, 0.59), (0.72, 0.63, 0.51), (0.40, 0.39, 0.37))):
        m = 0.62 + 0.3 * rausch(5) + 0.2 * rausch(24) + 0.14 * rausch(80)
        if k < 2:
            m *= 0.72 + 0.28 * stufe(0.0, 0.45, np.linspace(0, 1, H))[:, None]     # unten feucht
        a[:, k * 128:(k + 1) * 128, :3] = np.clip(np.array(f) * m[..., None], 0, 1)
    im = bpy.data.images.new("Ufer_Beton", W, H)
    im.pixels.foreach_set(a.ravel())
    im.update()
    im.pack()
    return im


def stoff():
    m = bpy.data.materials.get("Ufer_Beton")
    if m is None:
        m = bpy.data.materials.new("Ufer_Beton")
        m.use_nodes = True
        b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        t = m.node_tree.nodes.new("ShaderNodeTexImage")
        t.image = atlas()
        m.node_tree.links.new(t.outputs[0], b.inputs["Base Color"])
        b.inputs["Roughness"].default_value = 0.92
    return m


def netz(name, v, f, uv, glatt=()):
    me = bpy.data.meshes.new(name)
    me.from_pydata(v, [], f)
    l = me.uv_layers.new(name="UVMap")
    l.data.foreach_set("uv", np.array([c for u in uv for c in u], np.float32).ravel())
    for i in glatt:
        me.polygons[i].use_smooth = True
    me.materials.append(stoff())
    me.update()
    return me


def roehre(name, spalte, r=0.175, h=1.3, wand=0.035, n=12):
    ring = lambda q, z: [(q * math.cos(math.tau * i / n), q * math.sin(math.tau * i / n), z) for i in range(n)]
    v = ring(r, 0) + ring(r, h) + ring(r - wand, h) + ring(r - wand, h - 0.06)
    f, uv, glatt = [], [], []
    U = lambda t: (spalte + 0.03 + 0.94 * t) / 3
    for lage, (v0, v1) in enumerate(((0.02, 0.92), (0.92, 0.97), (0.97, 0.9))):
        for i in range(n):
            j = (i + 1) % n
            f.append((lage * n + i, lage * n + j, lage * n + n + j, lage * n + n + i))
            uv.append(((U(i / n), v0), (U((i + 1) / n), v0), (U((i + 1) / n), v1), (U(i / n), v1)))
            if lage == 0:
                glatt.append(len(f) - 1)
    f.append(tuple(range(3 * n, 4 * n)))                                    # mit Sand gefüllt
    uv.append(tuple(((1.5 + 0.4 * math.cos(math.tau * i / n)) / 3, 0.75 + 0.2 * math.sin(math.tau * i / n)) for i in range(n)))
    return netz(name, v, f, uv, glatt)


def stein(name, lx, ly, h, seed, n=8):
    rnd = random.Random(seed)
    v = []
    rad = [rnd.uniform(0.78, 1.08) for _ in range(n)]
    for q, z in ((0.92, 0.0), (1.0, h * 0.55), (0.8, h)):
        for i in range(n):
            a = math.tau * i / n
            v.append((lx / 2 * q * rad[i] * math.cos(a), ly / 2 * q * rad[i] * math.sin(a), z + rnd.uniform(-0.08, 0.08) * h))
    f, uv = [], []
    for l in range(2):
        for i in range(n):
            j = (i + 1) % n
            f.append((l * n + i, l * n + j, l * n + n + j, l * n + n + i))
            uv.append([((2.05 + 0.9 * x) / 3, y) for x, y in ((i / n, l * 0.3), ((i + 1) / n, l * 0.3), ((i + 1) / n, l * 0.3 + 0.3), (i / n, l * 0.3 + 0.3))])
    f.append(tuple(range(2 * n, 3 * n)))
    uv.append([((2.5 + 0.42 * math.cos(math.tau * i / n)) / 3, 0.78 + 0.2 * math.sin(math.tau * i / n)) for i in range(n)])
    return netz(name, v, f, uv)


def gruppe(name):
    root = bpy.data.collections["Strand_Objekte"]
    c = bpy.data.collections.get(name) or bpy.data.collections.new(name)
    if c.name not in root.children:
        root.children.link(c)
    for o in list(c.objects):
        bpy.data.objects.remove(o)
    return c


def entlang(linie, schritt, versatz):
    """Punkte im festen Abstand, um versatz zur Landseite verschoben"""
    rest = 0.0
    for a, b in zip(linie, linie[1:]):
        tx, ty = b[0] - a[0], b[1] - a[1]
        L = math.hypot(tx, ty)
        while rest <= L:
            s = rest / L
            yield a[0] + tx * s - ty / L * versatz, a[1] + ty * s + tx / L * versatz, math.atan2(ty, tx)
            rest += schritt
        rest -= L


def setze(col, name, me, ort, rot, scale=1.0):
    o = bpy.data.objects.new(name, me)
    o.location, o.rotation_euler, o.scale = ort, rot, (scale,) * 3
    o["boden"] = False
    col.objects.link(o)


def roehren():
    rnd = random.Random(5)
    m = {n: roehre(n, s) for n, s in (("roehre_grau", 0), ("roehre_sand", 1))}
    c = gruppe("Neu_roehre")
    n = 0
    p = list(entlang(OBEN, 0.365, -0.2))
    for i, (x, y, w) in enumerate(p):
        n += 1
        oben = 1.42 - 0.22 * max(0.0, (i / len(p) - 0.7) / 0.3) + rnd.uniform(-0.04, 0.04)
        setze(c, "roehre_oben_%02d" % n, m["roehre_sand" if rnd.random() < 0.6 else "roehre_grau"], (x, y, oben - 1.3), (0, 0, rnd.random() * 6.28))
    for x, y, w in entlang(UNTEN, 0.365, -0.05):
        n += 1
        setze(c, "roehre_unten_%02d" % n, m["roehre_grau" if rnd.random() < 0.75 else "roehre_sand"],
              (x, y, 0.5 + rnd.uniform(-0.07, 0.05) - 1.3), (0, 0, rnd.random() * 6.28))
    s = [stein("stein_platte", 0.8, 0.5, 0.12, 1), stein("stein_mittel", 0.55, 0.42, 0.28, 2), stein("stein_gross", 0.95, 0.75, 0.55, 3)]
    c = gruppe("Neu_stein")
    for k, (x, y, w) in enumerate(entlang(UNTEN, 0.31, -0.5)):
        lage = rnd.uniform(-0.12, 0.14)
        setze(c, "stein_ufer_%02d" % (k + 1), s[0 if rnd.random() < 0.75 else 1],
              (x + rnd.uniform(-0.1, 0.1), y + rnd.uniform(-0.1, 0.1), lage),
              Euler((rnd.uniform(-0.2, 0.2), rnd.uniform(-0.25, 0.25), w + rnd.uniform(-0.6, 0.6))), rnd.uniform(0.85, 1.2))
    setze(c, "stein_ufer_gross", s[2], (-4.75, -0.85, -0.2), (0.1, -0.1, 0.6))
    print("UFER", n, "Röhren,", len(c.objects), "Steine")


def aufsetzen():
    """Objekte, die auf dem Boden stehen, auf die neue Höhe setzen"""
    bpy.context.view_layer.update()
    ob = bpy.data.objects["Gelaende_Kern"]
    for c in bpy.data.collections["Strand_Objekte"].children:
        for o in c.objects:
            p = o.matrix_world.translation
            if o.type == "MESH" and o.get("boden") and -9 < p.x < 6 and -17 < p.y < 7:
                ok, loc, _n, _i = ob.ray_cast(Vector((p.x, p.y, 60)), Vector((0, 0, -1)))
                if ok and abs(loc.z - p.z) > 0.01:
                    print("UFER", o.name, "%.2f -> %.2f" % (p.z, loc.z))
                    o.location.z += loc.z - p.z


if __name__ == "__main__":
    gelaende()
    roehren()
    aufsetzen()
