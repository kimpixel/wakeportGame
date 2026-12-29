# Erzeugt die Hanfpalmen am Strand von Terminal 2 als .glb (Blender per Skript, keine fremden Assets).
# Vorlage: Fotos vom Strand (dicker Faserstamm mit abgesägten Blattstielen, steife Fächerblätter, die unteren hängen
# und sind gelb bis braun). Größe und Dichte nach Fotos des Nutzers von 2023 und 2025: 3 bis 3,7 m hoch, Kronen rund 2,6 m
# breit und buschig (34 Blätter, die unteren hängen bis über den Stamm).
#
# Aufruf (aus dem Projektordner):
#   blender -b --factory-startup --python tools/strand/build_palme.py -- assets/buildings/strand/palme.glb [vorschau-präfix]
#
# Objekte: palme_gross, palme_mittel, palme_schlank, palme_klein, palme_zugang (höher), dazu je eins mit Endung _fern (grob, gleiche Silhouette).
# Ursprung = Stammfuß am Boden. Ein Material, eine Textur (1024 px, hier gerechnet), Alpha-Ausschnitt (MASK), beidseitig.
import math
import random
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

SIZE = 1024
SS = 3                      # Überabtastung beim Zeichnen der Blätter
# Felder der Textur in Pixeln (x, y von oben, Breite, Höhe). Die Anteile am Bild fest lassen: BeachProps.PALM_FANS und der
# Kronenansatz in _build_palms lesen sie aus den UVs.
T_GREEN = (0, 0, 640, 640)
T_YELLOW = (640, 0, 384, 384)
T_BROWN = (640, 384, 384, 384)
T_BARK = (0, 640, 640, 384)
T_FRINGE = (640, 768, 384, 160)
T_STEM = (640, 928, 192, 96)    # grüner Blattstiel
T_CUT = (832, 928, 96, 96)      # helle Schnittfläche der abgesägten Stiele

FAN_CENTER = 0.43           # Blattansatz im Feld (Anteil von unten)
FAN_R = 0.52                # längster Strahl (Anteil der Feldbreite)
FAN_HALF = math.radians(152)    # halber Öffnungswinkel des Fächers
SEGS = 38                   # Blattstrahlen


# ---------------------------------------------------------------- Textur

def fan(n, base, tip, seed, ragged):
    """Fächerblatt als RGBA (n × n, Zeile 0 = oben)."""
    rng = np.random.default_rng(seed)
    m = n * SS
    y, x = np.mgrid[0:m, 0:m]
    x = (x + 0.5) / m - 0.5
    y = (1.0 - FAN_CENTER) - (y + 0.5) / m
    r = np.hypot(x, y)
    a = np.arctan2(x, y)                                    # 0 = nach oben
    k = (a + FAN_HALF) / (2 * FAN_HALF) * SEGS
    seg = np.clip(np.floor(k), 0, SEGS - 1).astype(int)
    t = (k - seg) * 2 - 1                                   # -1..1 quer über den Strahl
    mid = (np.arange(SEGS) + 0.5) / SEGS * 2 - 1
    length = FAN_R * (1.0 - 0.20 * np.abs(mid) ** 1.6) * (1.0 - ragged * rng.random(SEGS))
    split = 0.36 * FAN_R
    d_ang = 2 * FAN_HALF / SEGS
    lr = length[seg]
    along = np.clip((r - split) / np.maximum(lr - split, 1e-4), 0, 1)
    half_w = 0.5 * d_ang * split * (1.0 + 0.16 * np.sin(np.pi * np.minimum(along * 1.6, 1.0)) - 0.80 * along ** 1.7) * 1.10
    side = np.abs(t) * 0.5 * d_ang * r
    inside = (np.abs(a) <= FAN_HALF) & (r < lr) & ((r < split) | (side < half_w))
    # Farbe: Falten (eine Hälfte heller), Mittelrippe, zur Spitze gelblicher
    tone = 0.80 + 0.20 * (t > 0) + 0.20 * np.exp(-(t / 0.16) ** 2)
    tone *= 0.92 + 0.16 * rng.random(SEGS)[seg]
    tone *= 0.72 + 0.28 * np.clip(r / (0.35 * FAN_R), 0, 1)
    mix = np.clip(along * 0.75 + rng.random(SEGS)[seg] * 0.18, 0, 1)[..., None]
    col = (np.array(base) * (1 - mix) + np.array(tip) * mix) * tone[..., None]
    alpha = inside.astype(float)
    a_s = alpha.reshape(n, SS, n, SS).mean((1, 3))
    c_s = (col * alpha[..., None]).reshape(n, SS, n, SS, 3).sum((1, 3))
    w = alpha.reshape(n, SS, n, SS).sum((1, 3))[..., None]
    fill = np.array(base) * 0.55 + np.array(tip) * 0.45      # auch außerhalb Blattfarbe, sonst dunkle Säume
    c_s = np.where(w > 0, c_s / np.maximum(w, 1e-6), fill)
    # etwas dicker ausschneiden, damit die Spitzen in den kleinen Texturstufen nicht verschwinden
    return np.dstack([np.clip(c_s, 0, 1), np.clip(a_s * 1.5, 0, 1)])


def strands(w, h, count, seed, base, lo, hi, wrap, vertical):
    """Faserfilz: viele dünne gebogene Fäden über dunklem Grund."""
    rng = np.random.default_rng(seed)
    img = np.ones((h, w, 3)) * np.array(base)
    hit = np.zeros((h, w))
    for _ in range(count):
        px, py = rng.random() * w, rng.random() * h
        ang = rng.normal(math.pi / 2, 0.45) if vertical else rng.normal(0.0, 0.75)
        turn = rng.normal(0, 0.018)
        c = np.array(lo) + (np.array(hi) - np.array(lo)) * rng.random() ** 1.6
        for _s in range(int(rng.uniform(36, 120))):
            ix, iy = int(px), int(py)
            if wrap:
                ix %= w
            if 0 <= ix < w and 0 <= iy < h:
                img[iy, ix] = img[iy, ix] * 0.35 + c * 0.65
                hit[iy, ix] = 1
            px += math.cos(ang)
            py += math.sin(ang)
            ang += turn
    return img, hit


def make_texture():
    img = np.zeros((SIZE, SIZE, 4))

    def put(rect, px):
        x, y, w, h = rect
        img[y:y + h, x:x + w] = px

    put(T_GREEN, fan(640, (0.33, 0.43, 0.12), (0.60, 0.63, 0.25), 3, 0.16))
    put(T_YELLOW, fan(384, (0.52, 0.53, 0.16), (0.82, 0.68, 0.28), 5, 0.16))
    put(T_BROWN, fan(384, (0.52, 0.37, 0.20), (0.72, 0.54, 0.33), 8, 0.32))
    x, y, w, h = T_BARK
    bark, _ = strands(w, h, 6500, 11, (0.27, 0.205, 0.15), (0.30, 0.23, 0.165), (0.60, 0.475, 0.34), True, False)
    # dunkle Querringe der Blattansätze
    ring = 0.80 + 0.20 * np.cos(np.arange(h) / h * math.tau * 6)[:, None, None]
    put(T_BARK, np.dstack([bark * ring, np.ones((h, w))]))
    # Fransen: Fäden, die unten auslaufen (Zeile 0 = oben = am Stamm)
    x, y, w, h = T_FRINGE
    rng = np.random.default_rng(21)
    fr = np.zeros((h, w, 4))
    fr[..., :3] = (0.38, 0.29, 0.205)
    for i in range(260):
        px, slope = rng.uniform(4, w - 4), rng.normal(0, 0.28)
        c = np.array((0.28, 0.21, 0.15)) + np.array((0.28, 0.22, 0.16)) * rng.random()
        for row in range(int(h * rng.uniform(0.35, 0.97))):
            ix = int(px)
            if 1 <= ix < w - 1:
                fr[row, ix, :3], fr[row, ix, 3] = c, 1
                if row < h * 0.55:
                    fr[row, ix + 1, :3], fr[row, ix + 1, 3] = c * 0.85, 1
            px += slope + rng.normal(0, 0.25)
    put(T_FRINGE, fr)
    put(T_STEM, (0.50, 0.55, 0.22, 1))
    put(T_CUT, (0.60, 0.47, 0.31, 1))
    out = bpy.data.images.new("palme", SIZE, SIZE, alpha=True)
    out.alpha_mode = "CHANNEL_PACKED"
    out.pixels = img[::-1].astype(np.float32).ravel()
    out.pack()
    return out


def make_material(img):
    m = bpy.data.materials.new("palme")
    m.use_nodes = True
    nodes, links = m.node_tree.nodes, m.node_tree.links
    bsdf = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = img
    cut = nodes.new("ShaderNodeMath")           # runden = Alpha-Ausschnitt (glTF alphaMode MASK)
    cut.operation = "ROUND"
    links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    links.new(tex.outputs["Alpha"], cut.inputs[0])
    links.new(cut.outputs[0], bsdf.inputs["Alpha"])
    bsdf.inputs["Roughness"].default_value = 0.8
    bsdf.inputs["Metallic"].default_value = 0.0
    m.use_backface_culling = False
    return m


# ---------------------------------------------------------------- Netz

class Net:
    def __init__(self):
        self.v, self.n, self.uv, self.f = [], [], [], []

    def add(self, p, n, rect, u, v):
        """Eckpunkt; u/v 0..1 im Feld, v von unten."""
        x, y, w, h = rect
        pad = 0.5
        self.v.append(Vector(p))
        self.n.append(Vector(n).normalized())
        self.uv.append(((x + pad + u * (w - 2 * pad)) / SIZE, 1.0 - (y + pad + (1 - v) * (h - 2 * pad)) / SIZE))
        return len(self.v) - 1

    def to_object(self, name, mat):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.v, [], self.f)
        uv = me.uv_layers.new(name="UVMap")
        for lo in me.loops:
            uv.data[lo.index].uv = self.uv[lo.vertex_index]
        for p in me.polygons:
            p.use_smooth = True
        me.materials.append(mat)
        me.normals_split_custom_set_from_vertices(self.n)
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def center_line(spec, t):
    """Stammachse: leicht geschwungen, oben um lean versetzt."""
    lx, ly = spec["lean"]
    s = t * t * (1.6 - 0.6 * t)
    return Vector((lx * s, ly * s, spec["trunk"] * t))


def radius(spec, t):
    """Stamm: Fuß schmaler, Mitte und oben dick (Faserfilz), ganz oben eingezogen."""
    r = spec["r"]
    return r * (0.80 + 0.26 * min(t / 0.45, 1.0) - (0.62 * ((t - 0.88) / 0.12) if t > 0.88 else 0.0))


def trunk(net, spec, rng, sides, rings, jitter):
    grid = []
    bark_h = 0.75                                   # Meter je Texturhöhe
    for i in range(rings + 1):
        t = i / rings
        c = center_line(spec, t) - (Vector((0, 0, 0.12)) if i == 0 else Vector())
        row = []
        v = (t * spec["trunk"] / bark_h) % 2.0      # hin und her statt Naht
        v = t if rings < 4 else (v if v <= 1.0 else 2.0 - v)
        for k in range(sides + 1):
            a = math.tau * (k % sides) / sides + (0.5 * math.tau / sides) * (i % 2)
            if k == 0 or k == sides:
                rnd = random.Random(f"{spec['name']}{i}").uniform(-jitter, jitter)
            else:
                rnd = rng.uniform(-jitter, jitter)
            d = Vector((math.cos(a), math.sin(a), 0))
            row.append(net.add(c + d * (radius(spec, t) * (1.12 if rings < 4 else 1.0) + rnd), d, T_BARK, k / sides, v))
        grid.append(row)
    for i in range(rings):
        for k in range(sides):
            a, b, c, d = grid[i][k], grid[i][k + 1], grid[i + 1][k + 1], grid[i + 1][k]
            net.f += [(a, b, c), (a, c, d)] if i % 2 else [(a, b, d), (b, c, d)]


def stubs(net, spec, rng, count):
    """Abgesägte Blattstiele: kurze, schräg nach oben stehende Keile mit heller Schnittfläche, spiralig verteilt."""
    for i in range(count):
        t = 0.10 + 0.86 * (i + rng.random() * 0.6) / count
        a = i * 2.39996 + rng.uniform(-0.2, 0.2)
        d = Vector((math.cos(a), math.sin(a), 0))
        s = Vector((-d.y, d.x, 0))
        o = center_line(spec, t) + d * radius(spec, t) * 0.92
        ax = (d + Vector((0, 0, rng.uniform(0.5, 1.1)))).normalized()
        up = ax.cross(s)
        ln, w = rng.uniform(0.05, 0.095) * spec["leaf"], 0.017 * spec["leaf"]
        prof = [s * w - up * w * 0.4, -s * w - up * w * 0.4, up * w * 0.7]
        lo = [net.add(o + p, p + ax * 0.004, T_CUT, 0.5, 0.5) for j, p in enumerate(prof)]
        hi = [net.add(o + ax * ln + p, p + ax * 0.004, T_CUT, 0.5, 0.5) for j, p in enumerate(prof)]
        for j in range(3):
            k = (j + 1) % 3
            net.f += [(lo[j], hi[k], lo[k]), (lo[j], hi[j], hi[k])]
        net.f.append(tuple(net.add(o + ax * ln + p, ax, T_CUT, 0.5, 0.5) for p in reversed(prof)))


def fringes(net, spec, rng, count):
    """Abstehende Faserbüschel: Karten, die schräg nach unten vom Stamm wegstehen (zottelige Kontur)."""
    for i in range(count):
        t = 0.14 + 0.84 * (i + 0.5) / count
        a = i * 2.39996 + 1.1
        d = Vector((math.cos(a), math.sin(a), 0))
        s = Vector((-d.y, d.x, 0))
        o = center_line(spec, t)
        r = radius(spec, t)
        w, h = r * rng.uniform(0.7, 0.95), rng.uniform(0.11, 0.17) * min(1.0, spec["leaf"] * 1.1)
        u0 = rng.uniform(0, 0.4)
        top, low = o + d * r * 0.86, o + d * (r + rng.uniform(0.02, 0.05)) - Vector((0, 0, h))
        q = [net.add(top - s * w, d, T_FRINGE, u0, 1), net.add(top + s * w, d, T_FRINGE, u0 + 0.6, 1),
             net.add(low + s * w, d, T_FRINGE, u0 + 0.6, 0), net.add(low - s * w, d, T_FRINGE, u0, 0)]
        net.f += [(q[0], q[3], q[2]), (q[0], q[2], q[1])]


def leaves(net, spec, rng, coarse):
    """Krone: junge Blätter in der Mitte aufrecht, alte außen hängend. Jedes Blatt = Stiel + gefalteter Fächer."""
    top = center_line(spec, 1.0)
    n = spec["leaves"]
    for i in range(n):
        q = i / (n - 1)                             # 0 = jüngstes (oben), 1 = ältestes (unten)
        a = i * 2.39996 + rng.uniform(-0.25, 0.25)
        elev = math.radians(86 - spec["droop"] * q ** 1.12 + rng.uniform(-9, 9))
        size = spec["leaf"] * (0.86 + 0.14 * math.sin(math.pi * min(q * 1.3, 1.0))) * rng.uniform(0.94, 1.06)
        rect = T_GREEN
        if i >= n - spec["brown"]:
            rect, size, elev = T_BROWN, size * 0.92, math.radians(rng.uniform(-62, -40))
        elif i >= n - spec["brown"] - spec["yellow"]:
            rect = T_YELLOW
        out = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-out.y, out.x, 0))
        d0 = out * math.cos(elev) + Vector((0, 0, math.sin(elev)))
        base = top + Vector((0, 0, 0.02 - 0.26 * q * spec["leaf"])) + out * spec["r"] * 0.45 * q
        stem = (0.32 + 0.24 * math.sin(math.pi * min(q * 0.75, 0.5)) ) * size * rng.uniform(0.80, 1.16) * (0.8 if rect is T_BROWN else 1.0)
        hub = base + d0 * stem + Vector((0, 0, 0.05 * size * math.sin(math.pi * q)))
        # Fächer neigt sich gegenüber dem Stiel weiter nach außen und unten
        fe = elev - math.radians(42 if rect is T_BROWN else 6 + 30 * q)
        ax = out * math.cos(fe) + Vector((0, 0, math.sin(fe)))
        nor = (-out * math.sin(fe) + Vector((0, 0, math.cos(fe))))
        roll = Matrix.Rotation(rng.uniform(-0.55, 0.55), 3, ax)
        sd, nor = roll @ side, roll @ nor
        soft = (nor * 0.6 + out * 0.35 + Vector((0, 0, 0.45))).normalized()
        w = 0.010 * spec["leaf"]
        if coarse:
            p = [net.add(base + side * w * 1.6, soft, T_STEM, 0.2, 0.5), net.add(base - side * w * 1.6, soft, T_STEM, 0.8, 0.5),
                 net.add(hub, soft, T_STEM, 0.5, 0.5)]
            net.f.append(tuple(p))
        else:
            prof = [side * w * 1.3, -side * w * 1.3, d0.cross(side) * w * 1.4]
            lo = [net.add(base + p, soft, T_STEM, 0.5, 0.5) for p in prof]
            hi = [net.add(hub + p * 0.7, soft, T_STEM, 0.5, 0.5) for p in prof]
            for j in range(3):
                k = (j + 1) % 3
                net.f += [(lo[j], lo[k], hi[k]), (lo[j], hi[k], hi[j])]
        scale = 0.47 * size / FAN_R                 # Meter je Feldbreite
        droop = (0.06 + 0.24 * q) * size * rng.uniform(0.7, 1.4) + (0.10 * size if rect is T_BROWN else 0.0)
        fold = 0.10 + 0.12 * (1 - q) + (0.25 if rect is T_BROWN else 0.0)
        wedges, rings = (4, 1) if coarse else (10, 3)
        c = net.add(hub, soft, rect, 0.5, FAN_CENTER)
        prev = None
        for k in range(wedges + 1):
            ang = (-1 + 2 * k / wedges) * (FAN_HALF + 0.03)
            row = []
            for j in range(1, rings + 1):
                # außen so weit, dass die Strahlspitzen innerhalb des Vielecks bleiben, aber im Feld
                rr = (FAN_R * (1.0 - 0.13 * abs(ang / FAN_HALF) ** 1.6)) * (1.05 if j == rings else 0.45 if j == 1 else 0.76)
                uu, vv = math.sin(ang) * rr, math.cos(ang) * rr
                uu, vv = max(-0.5, min(0.5, uu)), max(-FAN_CENTER, min(1 - FAN_CENTER, vv))
                rel = math.hypot(uu, vv) / FAN_R
                pleat = 0.0 if coarse else 0.016 * size * (1 if k % 2 else -1) * rel
                # Längsachse als Rinne (Seiten hoch), Spitzen hängen
                lift = fold * abs(uu) * scale - droop * rel ** 2.2 + pleat
                pos = hub + sd * uu * scale + ax * vv * scale + nor * lift
                if rect is T_BROWN:                 # vertrocknet: zusammengefallen
                    pos -= sd * uu * scale * 0.45
                nn = (soft + sd * uu * 0.6 + Vector((0, 0, -0.25 * rel * q))).normalized()
                row.append(net.add(pos, nn, rect, uu + 0.5, vv + FAN_CENTER))
            if prev:
                net.f.append((c, row[0], prev[0]))
                for j in range(rings - 1):
                    net.f += [(prev[j], row[j], row[j + 1]), (prev[j], row[j + 1], prev[j + 1])]
            prev = row


# trunk = Stammhöhe, r = Stammradius, leaf = Blattgröße, droop = Grad vom jüngsten zum ältesten Blatt
VARIANTS = [
    # die meisten Palmen am Strand (2023: 3 m, Krone 2,2 m; seitdem gewachsen)
    {"name": "palme_gross", "trunk": 2.55, "r": 0.150, "lean": (0.06, 0.03), "leaf": 1.36, "leaves": 34, "droop": 122,
     "yellow": 2, "brown": 1, "stubs": 46, "fringe": 50, "rings": 16, "seed": 4},
    # an der Terrasse (Foto 2025: breite, sehr volle Krone, untere Blätter hängen bis über den Stamm)
    {"name": "palme_mittel", "trunk": 2.42, "r": 0.150, "lean": (-0.05, 0.05), "leaf": 1.24, "leaves": 34, "droop": 122,
     "yellow": 2, "brown": 1, "stubs": 38, "fringe": 44, "rings": 14, "seed": 9},
    # vor dem Shop (Foto 2023 mit dem Fahrrad)
    {"name": "palme_schlank", "trunk": 2.40, "r": 0.155, "lean": (0.07, -0.03), "leaf": 1.34, "leaves": 34, "droop": 122,
     "yellow": 2, "brown": 1, "stubs": 42, "fringe": 46, "rings": 15, "seed": 14},
    # niedriger, am Schuppen und Richtung T1: gleiche Krone, kürzerer Stamm
    {"name": "palme_klein", "trunk": 2.02, "r": 0.150, "lean": (0.04, -0.05), "leaf": 1.34, "leaves": 34, "droop": 120,
     "yellow": 2, "brown": 1, "stubs": 32, "fringe": 38, "rings": 12, "seed": 31},
    # die zwei am Zugang vor dem Bambuszaun: höher
    {"name": "palme_zugang", "trunk": 3.10, "r": 0.170, "lean": (0.05, 0.06), "leaf": 1.36, "leaves": 34, "droop": 122,
     "yellow": 2, "brown": 1, "stubs": 54, "fringe": 60, "rings": 19, "seed": 23},
]


def build(out_path, preview):
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    mat = make_material(make_texture())
    objs = []
    for spec in VARIANTS:
        for coarse in (False, True):
            net = Net()
            # gleicher Zufall für die Blätter nah und fern = gleiche Silhouette
            leaves(net, spec, random.Random(spec["seed"]), coarse)
            rng = random.Random(spec["seed"] + 100)
            if coarse:
                trunk(net, spec, rng, 5, 2, 0.0)
            else:
                trunk(net, spec, rng, 10, spec["rings"], 0.016 * min(1.0, spec["r"] / 0.15))
                stubs(net, spec, rng, spec["stubs"])
                fringes(net, spec, rng, spec["fringe"])
            ob = net.to_object(spec["name"] + ("_fern" if coarse else ""), mat)
            objs.append(ob)
            zs = [v.z for v in net.v]
            xs = [math.hypot(v.x, v.y) for v in net.v]
            print("PALME", ob.name, "dreiecke", len(net.f), "ecken", len(net.v), "hoehe %.2f radius %.2f" % (max(zs), max(xs)))
    for ob in objs:
        ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=out_path, export_format="GLB", export_yup=True, use_selection=True)
    if preview:
        render(preview, objs)


def render(prefix, objs):
    """Nur zur Selbstkontrolle."""
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.eevee.taa_render_samples = 16
    sc.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value, bg.inputs[1].default_value = (0.55, 0.68, 0.85, 1), 0.7
    sc.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(48), 0, math.radians(35))
    sc.collection.objects.link(sun)
    me = bpy.data.meshes.new("sand")
    me.from_pydata([(-40, -40, 0), (40, -40, 0), (40, 40, 0), (-40, 40, 0)], [], [(0, 1, 2, 3)])
    sm = bpy.data.materials.new("sand")
    sm.use_nodes = True
    next(n for n in sm.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs[0].default_value = (0.55, 0.44, 0.31, 1)
    me.materials.append(sm)
    sc.collection.objects.link(bpy.data.objects.new("sand", me))
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    for i, ob in enumerate(objs):
        ob.location = ((i // 2) * 3.2 - 6.4, 30 * (i % 2), 0)
    views = {"nah": ((0, -12.0, 1.7), (0, 0, 2.0), 42, (1700, 560)), "fern": ((0, 18.0, 1.7), (0, 30, 2.0), 34, (1500, 620)),
             "krone": ((-1.0, -4.3, 1.9), (-1.6, 0, 2.3), 34, (1000, 900)),
             "stamm": ((-4.4, -1.6, 1.4), (-4.8, 0, 1.5), 32, (700, 800))}
    for name, (pos, look, lens, res) in views.items():
        cam.location, cam.data.lens = pos, lens
        cam.rotation_euler = (Vector(look) - Vector(pos)).to_track_quat("-Z", "Y").to_euler()
        sc.render.resolution_x, sc.render.resolution_y = res
        sc.render.filepath = f"{prefix}_{name}.png"
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:]
    build(argv[0], argv[1] if len(argv) > 1 else None)
