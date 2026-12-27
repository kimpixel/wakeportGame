# Kreidetafel „FOOD & DRINKS INSIDE“ (Klappaufsteller aus Schiefertafel) im Sand neben der Palme am Shop, nach einem Foto des Nutzers.
#
# Im offenen Master: Text mit exec laden (__name__ nicht "__main__"), dann in_master(). Ist sie schon da, wird nur das Netz ersetzt.
# Maße aus dem Foto geschätzt: Tafel 60 x 115 cm. Vorderseite = -y, Ursprung am Boden. Die Schrift ist mit Strichen gezeichnet
# (keine Schriftdatei): hohe schmale Buchstaben mit doppeltem linken Strich wie auf dem Foto.
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector

BREIT, LANG, DICK = 0.60, 1.15, 0.018
VORN, HINTEN = 0.20, 0.30                 # Fuß der Tafel bzw. des Klappbeins vor/hinter dem Scharnier
PW, PH = 512, 1024
HAUS = (-8.3, -2.4)                       # Hauskoordinaten u, w (siehe build_terrasse.py)
BLICK = 25.0                              # Grad, Vorderseite vom Weg neben dem Shop zum See gedreht


def bogen(cx, cy, rx, ry, a, b, n=14):
    return [(cx + rx * math.cos(math.radians(a + (b - a) * i / n)), cy + ry * math.sin(math.radians(a + (b - a) * i / n))) for i in range(n + 1)]


D = 0.17                                  # Abstand des zweiten Strichs
STAMM = [[(0, 0), (0, 1), (D, 1), (D, 0), (0, 0)]]
OVAL = bogen(.5, .76, .5, .24, 0, 180) + bogen(.5, .24, .5, .24, 180, 360) + [(1, .76)]
BUCHSTABEN = {
    "F": STAMM + [[(D, 1), (.95, 1)], [(D, .56), (.75, .56)]],
    "O": [OVAL, [(D, .84), (D, .16)]],
    "D": STAMM + [[(D, 1), (.45, 1)] + bogen(.45, .72, .55, .28, 90, 0) + bogen(.45, .28, .55, .28, 0, -90) + [(D, 0)]],
    "R": STAMM + [[(D, 1), (.5, 1)] + bogen(.5, .76, .45, .24, 90, -90) + [(D, .52)], [(.4, .52), (1, 0)]],
    "I": [[(.35, 0), (.35, 1), (.35 + D * 1.6, 1), (.35 + D * 1.6, 0), (.35, 0)]],
    "N": STAMM + [[(D, 1), (1, 0), (1, 1)]],
    "K": STAMM + [[(.95, 1), (D, .45)], [(.38, .6), (1, 0)]],
    "S": [bogen(.5, .76, .46, .24, 20, 270) + bogen(.5, .26, .48, .26, 90, -160)],
    "E": STAMM + [[(D, 1), (.95, 1)], [(D, .53), (.75, .53)], [(D, 0), (.95, 0)]],
    "&": [[(1, .02), (.28, .68)] + bogen(.5, .82, .24, .17, 205, -30) + [(.12, .38)] + bogen(.42, .22, .38, .21, 160, 330) + [(.98, .42)]],
}
# Zeile: Text, links, rechts, unten, oben (Anteil der Tafel), Drehung in Grad
ZEILEN = [("FOOD", .17, .83, .745, .945, -1.5), ("&", .41, .59, .600, .705, 0), ("DRINKS", .11, .90, .345, .555, -1.0), ("INSIDE", .12, .88, .055, .275, 1.0)]


def rauschen(rng, w, h, cx, cy):
    g = rng.random((cy + 2, cx + 2))
    x, y = np.arange(w) * cx / w, np.arange(h) * cy / h
    x0, y0 = x.astype(int), y.astype(int)
    fx, fy = x - x0, (y - y0)[:, None]
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    a = g[y0][:, x0] * (1 - fx) + g[y0][:, x0 + 1] * fx
    b = g[y0 + 1][:, x0] * (1 - fx) + g[y0 + 1][:, x0 + 1] * fx
    return a * (1 - fy) + b * fy - 0.5


def bild():
    rng = np.random.default_rng(3)
    strich = np.zeros((PH, PW), np.float32)
    yy, xx = np.mgrid[0:PH, 0:PW].astype(np.float32)
    wackeln = rauschen(rng, PW, PH, 24, 48) * 3.0

    def linie(p, q, breite):
        x0, x1 = int(max(min(p[0], q[0]) - 9, 0)), int(min(max(p[0], q[0]) + 10, PW))
        y0, y1 = int(max(min(p[1], q[1]) - 9, 0)), int(min(max(p[1], q[1]) + 10, PH))
        x, y = xx[y0:y1, x0:x1] + wackeln[y0:y1, x0:x1], yy[y0:y1, x0:x1] + wackeln[y0:y1, x0:x1]
        dx, dy = q[0] - p[0], q[1] - p[1]
        t = np.clip(((x - p[0]) * dx + (y - p[1]) * dy) / max(dx * dx + dy * dy, 1e-6), 0, 1)
        d = np.hypot(x - p[0] - t * dx, y - p[1] - t * dy)
        strich[y0:y1, x0:x1] = np.maximum(strich[y0:y1, x0:x1], np.clip((breite / 2 - d) / 1.8 + .5, 0, 1))

    for text, l, r, u, o, grad in ZEILEN:
        teil = (r - l) / len(text)
        for i, c in enumerate(text):
            bx, hx = teil * .62 * PW, (o - u) * PH
            x0, y0 = (l + teil * (i + .19)) * PW, u * PH + ((i - (len(text) - 1) / 2) * teil * PW) * math.tan(math.radians(grad)) + rng.normal() * 3
            kipp = math.radians(rng.normal() * 1.5)
            pkt = lambda p: (x0 + p[0] * bx + p[1] * hx * math.sin(kipp), y0 + p[1] * hx)
            for zug in BUCHSTABEN[c]:
                for a, b in zip(zug, zug[1:]):
                    linie(pkt(a), pkt(b), 6.0)
    korn = rng.random((PH, PW))
    korn = (korn + np.roll(korn, 1, 0) + np.roll(korn, 1, 1)) / 3            # Kreide greift nur auf den Erhebungen
    kreide = strich * np.clip(.78 + (korn - .42) * 2.2 + rauschen(rng, PW, PH, 30, 60) * .5, .12, 1)
    # verwischte Reste: großflächige Schlieren und ein Hof um die Schrift
    hof = strich.copy()
    for _ in range(3):
        for ax in (0, 1):
            hof = sum(np.roll(hof, s, ax) for s in (-6, -3, 0, 3, 6)) / 5
    schlier = np.clip(rauschen(rng, PW, PH, 5, 8) * 1.2 + rauschen(rng, PW, PH, 3, 40) * .8 + .1, 0, 1)
    staub = .05 * schlier + .10 * hof + .02 * korn
    a = np.clip(kreide * .92 + staub * (1 - kreide), 0, 1)[..., None]
    img = np.ones((PH, PW, 4), np.float32)
    img[..., :3] = np.array((.135, .145, .155)) * (1 - a) + np.array((.93, .93, .90)) * a
    im = bpy.data.images.get("kreidetafel") or bpy.data.images.new("kreidetafel", PW, PH)
    im.pixels.foreach_set(img.ravel())
    im.update()
    im.pack()
    return im


def material(name, farbe=(1, 1, 1), rau=.6, im=None):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    aus, p = t.nodes.new("ShaderNodeOutputMaterial"), t.nodes.new("ShaderNodeBsdfPrincipled")
    p.inputs["Base Color"].default_value = (*farbe, 1)
    p.inputs["Roughness"].default_value = rau
    t.links.new(p.outputs[0], aus.inputs[0])
    if im:
        n = t.nodes.new("ShaderNodeTexImage")
        n.image = im
        t.links.new(n.outputs[0], p.inputs["Base Color"])
    return m


def build():
    v, f, mi, uv = [], [], [], []

    def balken(mitte, laengs, quer, dick, l, b, d, vorn=False):
        """Quader; vorn = die Fläche in Richtung dick trägt die Schrift"""
        m, L, Q, N = Vector(mitte), Vector(laengs) * l / 2, Vector(quer) * b / 2, Vector(dick) * d / 2
        for k, (o, a, c) in enumerate(((N, Q, L), (-N, -Q, L), (Q, -N, L), (-Q, N, L), (L, Q, -N), (-L, Q, N))):
            i = len(v)
            v.extend(m + o + s * a + t * c for s, t in ((-1, -1), (1, -1), (1, 1), (-1, 1)))
            f.append((i, i + 1, i + 2, i + 3))
            mi.append(0 if vorn and k == 0 else 1)
            uv.extend(((0, 0), (1, 0), (1, 1), (0, 1)))

    oben = math.sqrt(LANG ** 2 - VORN ** 2)
    x = Vector((1, 0, 0))
    hoch = Vector((0, VORN, oben)).normalized()
    balken((0, -VORN / 2, oben / 2 - .01), hoch, x, x.cross(hoch), LANG, BREIT, DICK, True)
    # Klappbein: zwei Leisten, Querleiste, Scharnierleiste
    zu = Vector((0, -HINTEN, oben - .06)).normalized()
    lang = math.hypot(HINTEN, oben - .06)
    for s in (-1, 1):
        balken((s * (BREIT / 2 - .05), HINTEN / 2 + .015, (oben - .06) / 2 - .01), zu, x, x.cross(zu), lang, .04, .02)
    balken((0, HINTEN * .72 + .015, (oben - .06) * .28), x, zu, zu.cross(x), BREIT - .08, .04, .018)
    balken((0, .022, oben - .07), x, zu, zu.cross(x), BREIT - .06, .06, .02)
    me = bpy.data.meshes.new("kreidetafel")
    me.from_pydata(v, [], f)
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", [c for e in uv for c in e])
    me.materials.append(material("Kreidetafel", rau=.85, im=bild()))
    me.materials.append(material("Tafel_Holz", (.020, .021, .023), .7))
    me.polygons.foreach_set("material_index", mi)
    # Flächen nach außen drehen (je Quader)
    for k in range(0, len(f), 6):
        c = sum((v[i] for i in range(k * 4, k * 4 + 24)), Vector()) / 24
        for p in list(me.polygons)[k:k + 6]:
            if p.normal.dot(p.center - c) < 0:
                p.flip()
    me.update()
    return me


def in_master():
    assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
    assert not any(len(w.modal_operators) for w in bpy.context.window_manager.windows)
    me = build()
    ob = bpy.data.objects.get("kreidetafel")
    if ob:
        alt, ob.data = ob.data, me
        bpy.data.meshes.remove(alt)
        me.name = "kreidetafel"
        return ob
    col = bpy.data.collections.new("Neu_kreidetafel")
    bpy.data.collections["Strand_Objekte"].children.link(col)
    ob = bpy.data.objects.new("kreidetafel", me)
    col.objects.link(ob)
    a = math.radians(-14)
    welt = Matrix(((math.sin(a), math.cos(a)), (-math.cos(a), math.sin(a))))
    ort = welt @ Vector(HAUS)
    x, y = ort.x + 29.36, ort.y - 20.16
    b = math.radians(BLICK)
    d = welt @ Vector((-math.cos(b), -math.sin(b)))
    boden = bpy.data.collections["Gelaende"].objects
    z = -99
    for g in boden:
        if g.type == "MESH":
            inv = g.matrix_world.inverted()
            ok, loc, _n, _i = g.ray_cast(inv @ Vector((x, y, 60)), (inv.to_3x3() @ Vector((0, 0, -1))).normalized())
            if ok:
                z = max(z, (g.matrix_world @ loc).z)
    ob.location = (x, y, z)
    ob.rotation_euler.z = math.atan2(d.x, -d.y)
    return ob
