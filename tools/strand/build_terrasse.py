# Pflaster links neben dem Shop (vor der Wand mit dem Liquid-Force-Schild) und der gelbe Sonnenschirm, nach zwei Fotos des Nutzers.
#
# Im offenen Master: Text mit exec laden (__name__ nicht "__main__"), dann holzdeck_kuerzen() (einmalig), pflaster(), schirm().
# Das Pflaster geht nur bis zur Kante des Erdgeschosses (u = 0), rechts davon bleibt das Holzdeck.
#
# Hauskoordinaten: u = nach rechts (Blick vom Strand auf die Front), w = nach hinten, z = Höhe über der Terrasse, 0 = vordere linke
# Hausecke. Plattenverband und Lage des Schirms aus dem ersten Foto entzerrt (Reihen quer zur Hauswand, halber Versatz, Randstreifen
# 8 cm), Schirmbreite aus dem Abstand der beiden Hülsen. Die Größe der Terrasse bleibt wie im Modell,
# der Schirm steht anteilig.
import math
import random

import bpy
import numpy as np
from mathutils import Matrix, Vector

DREH = math.radians(-14.0)
WELT = Matrix(((math.sin(DREH), math.cos(DREH), 0, 29.36), (-math.cos(DREH), math.sin(DREH), 0, -20.16), (0, 0, 1, 4.78), (0, 0, 0, 1)))
U0, U1, W0, W1, TIEF = -5.48, 0.0, -3.59, 3.6, -0.75
RAND = 0.08                              # Randstreifen zum Sand
REIHEN = 13                              # vom linken Rand bis zum Holzdeck (vom Nutzer gezählt), Platten quadratisch
SCHIRM, HUELSE = (-4.70, -2.98), (-1.15, -2.98)        # Schirm und leere Bodenhülse für einen zweiten
BREIT, TRAUFE, SPITZE = 3.0, 2.35, 3.25      # zwei nebeneinander (Pfosten 3,55 m auseinander), frei von der Palme
WOELBUNG = 0.055                         # so weit wölbt sich das Tuch zwischen den Streben nach außen
PX = 1024


# ---------------------------------------------------------------- Pflaster

def rauschen(rng, w, h, cx, cy):
    g = rng.random((cy + 2, cx + 2))
    x, y = np.arange(w) * cx / w, np.arange(h) * cy / h
    x0, y0 = x.astype(int), y.astype(int)
    fx, fy = x - x0, (y - y0)[:, None]
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    a = g[y0][:, x0] * (1 - fx) + g[y0][:, x0 + 1] * fx
    b = g[y0 + 1][:, x0] * (1 - fx) + g[y0 + 1][:, x0 + 1] * fx
    return a * (1 - fy) + b * fy - 0.5


# Felder im Bild (x, y, Breite, Höhe): ganze Platten, halbe Platten, Randstreifen; ringsum je eine halbe Fuge
GANZ = [(x * 256, y * 256, 256, 256) for y in range(1, 4) for x in range(4)]
HALB = [(x * 128, 0, 128, 256) for x in range(4)]
STREIFEN = [(512 + x * 64, 0, 64, 256) for x in range(8)]


def bild():
    rng = np.random.default_rng(12)
    img = np.ones((PX, PX, 4), np.float32)
    for x, y, w, h in GANZ + HALB + STREIFEN:
        k = max(w // 64, 1)
        ton = 1 + (rng.random() - .5) * .16
        val = ton * (1 + rauschen(rng, w, h, k, 4) * .16 + rauschen(rng, w, h, k * 4, 16) * .13 + rauschen(rng, w, h, k * 16, 64) * .10
                     + (rng.random((h, w)) - .5) * .07)
        stein = val[..., None] * np.array((.392, .400, .392))
        # heller Kalk- und Sandstaub in Flecken
        staub = np.clip(rauschen(rng, w, h, k * 2, 7) * 1.6 - .12, 0, 1)[..., None] * .45
        stein = stein * (1 - staub) + np.array((.52, .52, .49)) * staub
        yy, xx = np.mgrid[0:h, 0:w]
        d = np.minimum(np.minimum(xx, w - 1 - xx), np.minimum(yy, h - 1 - yy)) + rauschen(rng, w, h, k * 8, 32) * 1.3
        fuge = np.clip(2.3 - d, 0, 1)[..., None]
        kante = np.clip(1 - np.abs(d - 3.6) / 1.6, 0, 1)[..., None] * .22      # gefaste Kante, dunkler
        sand = np.clip(rauschen(rng, w, h, k * 3, 10) * 1.8 + .55, 0, 1)[..., None]
        fc = np.array((.27, .27, .26)) * (1 - sand) + np.array((.53, .46, .35)) * sand
        img[y:y + h, x:x + w, :3] = np.clip(stein * (1 - kante) * (1 - fuge) + fc * fuge, 0, 1)
    im = bpy.data.images.get("shop_pflaster") or bpy.data.images.new("shop_pflaster", PX, PX)
    im.pixels.foreach_set(img.ravel())
    im.update()
    im.pack()
    return im


def material(name, farbe=(1, 1, 1), rau=.6, im=None, metall=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    aus, p = t.nodes.new("ShaderNodeOutputMaterial"), t.nodes.new("ShaderNodeBsdfPrincipled")
    p.inputs["Base Color"].default_value = (*farbe, 1)
    p.inputs["Roughness"].default_value = rau
    p.inputs["Metallic"].default_value = metall
    t.links.new(p.outputs[0], aus.inputs[0])
    if im:
        n = t.nodes.new("ShaderNodeTexImage")
        n.image = im
        t.links.new(n.outputs[0], p.inputs["Base Color"])
    m.diffuse_color = (*farbe, 1)
    return m


def pflaster():
    rnd = random.Random(5)
    v, f, uv = [], [], []

    def flaeche(ecken, feld, drehen=True):
        """ecken gegen den Uhrzeigersinn; Kante 0-1 liegt an der Breite des Feldes"""
        x, y, w, h = feld
        q = [(0, 0), (1, 0), (1, 1), (0, 1)]
        if drehen:                             # spiegeln, bei Quadraten auch drehen: keine zwei gleichen Platten nebeneinander
            sx, sy = rnd.random() < .5, rnd.random() < .5
            q = [(1 - a if sx else a, 1 - b if sy else b) for a, b in q]
            if w == h:
                k = rnd.randrange(4)
                q = q[k:] + q[:k]
        i = len(v)
        v.extend(WELT @ Vector(e) for e in ecken)
        f.append(range(i, i + 4))
        uv.extend(((x + a * w) / PX, (y + b * h) / PX) for a, b in q)

    def feld_neu(liste, zuletzt=[None]):
        n = rnd.choice([e for e in liste if e != zuletzt[0]])
        zuletzt[0] = n
        return n

    # Platten: Reihen entlang w, jede zweite um eine halbe Platte versetzt
    a0, b0 = U0 + RAND, W0 + RAND
    reihen, spalten = REIHEN, round((W1 - b0) / ((U1 - a0) / REIHEN))
    da, db = (U1 - a0) / reihen, (W1 - b0) / spalten
    for r in range(reihen):
        stoesse = [0] + [i + .5 for i in range(spalten)] + [spalten] if r % 2 else list(range(spalten + 1))
        for p, q in zip(stoesse, stoesse[1:]):
            u, w, w2 = a0 + r * da, b0 + p * db, b0 + q * db
            if q - p > .75:
                flaeche([(u, w, 0), (u + da, w, 0), (u + da, w2, 0), (u, w2, 0)], feld_neu(GANZ))
            else:                              # halbe Platte: lange Seite entlang u
                flaeche([(u + da, w2, 0), (u + da, w, 0), (u, w, 0), (u, w2, 0)][1:] + [(u + da, w2, 0)], feld_neu(HALB))

    # Randstreifen und Seiten: Steine von 1 m
    def streifen(start, ende, innen, unten):
        s, e, n = Vector(start), Vector(ende), Vector(innen)
        teile = round((e - s).length)
        for i in range(teile):
            a, b = s.lerp(e, i / teile), s.lerp(e, (i + 1) / teile)
            x = feld_neu(STREIFEN)
            flaeche([a, a + n, b + n, b], x) if unten else flaeche([a + n, a, b, b + n], x)
    streifen((U0, W0, 0), (U1, W0, 0), (0, RAND, 0), False)
    streifen((U0, W1, 0), (U0, W0 + RAND, 0), (RAND, 0, 0), False)
    streifen((U0, W0, 0), (U1, W0, 0), (0, 0, -.25), True)
    streifen((U0, W1, 0), (U0, W0, 0), (0, 0, -.25), True)
    x, y, w, h = STREIFEN[0]                   # darunter glatter Beton bis in den Boden, meist im Sand
    for a, b in (((U0, W0), (U1, W0)), ((U0, W1), (U0, W0))):
        i = len(v)
        v.extend(WELT @ Vector((*c, z)) for c, z in ((a, TIEF), (b, TIEF), (b, -.25), (a, -.25)))
        f.append(range(i, i + 4))
        uv.extend(((x + w * s) / PX, (y + h * t) / PX) for s, t in ((.3, .2), (.7, .2), (.7, .8), (.3, .8)))

    me = bpy.data.meshes.new("Pflaster")
    me.from_pydata(v, [], [list(e) for e in f])
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", [c for e in uv for c in e])
    me.materials.append(material("ShopN_Pflaster", rau=.8, im=bild()))
    me.update()
    # Oberseiten müssen nach oben, Seiten nach außen zeigen
    mitte = WELT @ Vector((U0 / 2, 0, -.4))
    falsch = [p for p in me.polygons if (p.normal.z < 0 if abs(p.normal.z) > .5 else p.normal.dot(p.center - mitte) < 0)]
    for p in falsch:
        p.flip()
    me.update()
    ob = bpy.data.objects.get("Pflaster")
    if ob:
        alt, ob.data = ob.data, me
        bpy.data.meshes.remove(alt)
        me.name = "Pflaster"
    else:
        ob = bpy.data.objects.new("Pflaster", me)
        bpy.data.collections["Shop_Neu"].objects.link(ob)
        ob.parent = bpy.data.objects["Shop"]
    return ob


def holzdeck_kuerzen():
    """Dielen links vom Erdgeschoss weg, die durchgehenden vorne bis zur Hauskante kürzen (Faserlänge der Textur bleibt)."""
    import bmesh
    me = bpy.data.objects["Terrasse"].data
    inv = WELT.inverted()
    bm = bmesh.new()
    bm.from_mesh(me)
    lay = bm.loops.layers.uv.active
    lage = {x: (inv @ x.co).x for x in bm.verts}
    if min(lage.values()) > -1:
        bm.free()
        return 0
    weg = [x for x in bm.faces if max(lage[p] for p in x.verts) < .04]
    bmesh.ops.delete(bm, geom=weg, context="FACES")
    for x in bm.faces:
        l = list(x.loops)
        links = [k for k in l if lage[k.vert] < -1]
        if not links:
            continue
        lang = max(lage[k.vert] for k in l)
        neu = {}
        for k in links:                        # Partner am rechten Ende derselben Längskante
            p = next(n for n in (k.link_loop_next, k.link_loop_prev) if lage[n.vert] > -1)
            neu[k] = p[lay].uv.lerp(k[lay].uv, lang / (lang - lage[k.vert]))
        for k, w in neu.items():
            k[lay].uv = w
    for x, u in lage.items():
        if x.is_valid and u < -1:
            p = inv @ x.co
            x.co = WELT @ Vector((U1, p.y, p.z))
    bm.to_mesh(me)
    bm.free()
    me.update()
    return len(weg)


# ---------------------------------------------------------------- Sonnenschirm

class Netz:
    def __init__(self):
        self.v, self.f, self.m, self.glatt, self.wind = [], [], [], [], {}

    def rohr(self, a, b, r, mat, k=10, r2=None, deckel=False):
        a, b = Vector(a), Vector(b)
        d = (b - a).normalized()
        s = d.cross(Vector((0, 0, 1)) if abs(d.z) < .9 else Vector((1, 0, 0))).normalized()
        t = d.cross(s)
        i = len(self.v)
        for p, q in ((a, r), (b, r if r2 is None else r2)):
            self.v += [p + (s * math.cos(math.tau * j / k) + t * math.sin(math.tau * j / k)) * q for j in range(k)]
        for j in range(k):
            n = (j + 1) % k
            self.dazu((i + j, i + n, i + k + n, i + k + j), mat)
        if deckel:
            self.dazu([i + k + j for j in range(k)], mat, False)

    def dazu(self, ecken, mat, glatt=True):
        self.f.append(list(ecken))
        self.m.append(mat)
        self.glatt.append(glatt)

    def fertig(self, name, mats):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.v, [], self.f)
        # Lage auf dem Tuch in Metern ab der Mitte (für den Wind im Spiel)
        uv = me.uv_layers.new(name="UVMap").data
        for l in me.loops:
            c = self.v[l.vertex_index]
            uv[l.index].uv = (c[0], c[1])
        for m in mats:
            me.materials.append(m)
        me.polygons.foreach_set("material_index", self.m)
        me.polygons.foreach_set("use_smooth", self.glatt)
        me.validate()
        me.update()
        return me


def huelse_teile(n, stahl, kies):
    """Bodenhülse aus Stahl mit Klemmschraube, steckt in einem runden, mit Splitt gefüllten Loch."""
    k = 14
    i = len(n.v)
    n.v += [Vector((math.cos(math.tau * j / k) * .085, math.sin(math.tau * j / k) * .085, .006)) for j in range(k)]
    n.dazu(range(i, i + k), kies, False)
    n.rohr((0, 0, -.05), (0, 0, .36), .042, stahl, 12, deckel=True)
    for z in (.10, .31):
        n.rohr((.04, 0, z), (.068, 0, z), .008, stahl, 6, deckel=True)


def schirm():
    tuch = material("Plane_Schirm", (.87, .78, .40), .85)
    gestell = material("Schirm_Gestell", (.80, .79, .72), .4)
    stahl = material("Schirm_Huelse", (.14, .18, .22), .5)
    kies = material("Schirm_Splitt", (.42, .31, .18), 1)

    n = Netz()
    h = BREIT / 2
    # Tuch: Pyramide mit geraden Streben in den Ecken und Seitenmitten, dazwischen nach außen gewölbt (zwei Felder pro Seite,
    # wie auf dem Foto). Jedes Feld hat eigene Punkte, damit die Grate scharf bleiben
    ringe, je = 6, 6                           # je = Teilungen pro Feld
    ecken = [(h, 0), (h, h), (0, h), (-h, h), (-h, 0), (-h, -h), (0, -h), (h, -h)]
    for feld in range(8):
        a, b = Vector(ecken[feld]), Vector(ecken[(feld + 1) % 8])
        i = len(n.v)
        m = Vector((a.x / h, 0)) if a.x == b.x else Vector((0, a.y / h))      # Richtung der Seite, zu der das Feld gehört
        aussen = Vector((m.x * (SPITZE - TRAUFE), m.y * (SPITZE - TRAUFE), h)).normalized()
        for r in range(ringe + 1):
            k = r / ringe
            for j in range(je + 1):
                bauch = math.sin(math.pi * j / je)
                q = a.lerp(b, j / je) * k
                n.v.append(Vector((q.x, q.y, SPITZE + (TRAUFE - SPITZE) * k)) + aussen * (WOELBUNG * bauch * math.sin(math.pi * k * .62)))
        z = je + 1
        for r in range(ringe):
            for j in range(je):
                o = i + r * z + j
                n.dazu((o, o + z, o + z + 1) if r == 0 else (o, o + z, o + z + 1, o + 1), 0)
        i, letzte = len(n.v), i + ringe * z    # schmaler Saum
        n.v += [n.v[letzte + j] + Vector((0, 0, t)) for t in (0, -.05) for j in range(z)]
        for j in range(je):
            n.dazu((i + j, i + z + j, i + z + j + 1, i + j + 1), 0)
    # Mast, Kopf, Schieber, Streben
    n.rohr((0, 0, .30), (0, 0, SPITZE - .06), .033, 1, 12)
    n.rohr((0, 0, SPITZE - .04), (0, 0, SPITZE + .07), .045, 1, 10, .025, True)
    n.rohr((0, 0, SPITZE - .20), (0, 0, SPITZE - .10), .06, 1, 10)
    lauf = TRAUFE - .12
    n.rohr((0, 0, lauf - .06), (0, 0, lauf + .06), .055, 1, 10)
    for x, y in ecken:
        an = lambda k: Vector((x * k, y * k, SPITZE + (TRAUFE - SPITZE) * k - .025))
        for p, q in ((.03, .5), (.5, .985)):
            n.rohr(an(p), an(q), .012, 1, 5)
        n.rohr((x * .02, y * .02, lauf), an(.5), .010, 1, 5)
    huelse_teile(n, 2, 3)
    e = Netz()
    huelse_teile(e, 0, 1)
    netze = {"sonnenschirm": n.fertig("sonnenschirm", (tuch, gestell, stahl, kies)), "schirmhuelse": e.fertig("schirmhuelse", (stahl, kies))}

    root = bpy.data.collections["Strand_Objekte"]
    col = bpy.data.collections.get("Neu_sonnenschirm")
    if col is None:
        col = bpy.data.collections.new("Neu_sonnenschirm")
        root.children.link(col)
    for name, ort in (("sonnenschirm", SCHIRM), ("schirmhuelse", HUELSE)):
        ob = bpy.data.objects.get(name)
        if ob:                                 # nur das Netz ersetzen, die Lage gehört dem Nutzer
            alt, ob.data = ob.data, netze[name]
            bpy.data.meshes.remove(alt)
            netze[name].name = name
            continue
        ob = bpy.data.objects.new(name, netze[name])
        col.objects.link(ob)
        ob.location = WELT @ Vector((*ort, 0))
        ob.rotation_euler.z = DREH
        ob["boden"] = False                    # steht auf dem Pflaster, nicht auf dem Gelände
    return netze
