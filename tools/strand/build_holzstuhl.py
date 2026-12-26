# Erzeugt die verwitterten Holzstühle, Holzbänke und den niedrigen Holztisch vom Strand an Terminal 2 als .glb.
# Blender per Skript, keine fremden Assets; Vorlage: Fotos (fotos/wakeport/stühle.png, beach/shop/shop.png …).
#
# Aufruf (aus dem Projektordner):
#   blender -b --factory-startup --python tools/strand/build_holzstuhl.py -- assets/buildings/strand/holzstuhl.glb [vorschau-präfix]
#
# Blender: Z oben, Vorderseite nach +Y (im Spiel, glTF Y oben: −Z). Ursprung = Boden, Mitte der Sitzfläche.
# Maße aus shop.png/shop2.png zurückgerechnet (Maßstab = 200-l-Fass, 0,585 m Durchmesser, das neben den Stühlen steht). Alles unter z = 0 steckt im Sand, damit am Hang
# nichts in der Luft hängt. Je Variante ein Objekt, alle mit demselben Material und derselben Textur (512 px).
import math
import random
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

T = 0.045            # Bohlendicke
TILT = math.radians(10)   # Sitz fällt nach hinten ab
LEAN = math.radians(12)   # Lehne zusätzlich gegen die Senkrechte auf dem Sitz
SINK = 0.18          # so tief stecken die Beine im Sand
TEX = 512
STRIPS = 8           # Holzstreifen in der Textur
STRIP_M = 0.25       # Breite eines Streifens in Metern
LEN_M = 2.4          # Länge eines Streifens in Metern
GRAU = (0, 1, 2, 3)
DUNKEL, BEIN, HELL, STIRN = 4, 5, 6, 7


# ---------------------------------------------------------------- Textur

def _noise(rng, w, h, cx, cy):
    """Weiches Rauschen, waagrecht kachelbar; cx/cy = Anzahl Stützstellen."""
    g = rng.random((cy + 1, cx))
    x = np.arange(w) * cx / w
    y = np.arange(h) * cy / h
    x0, y0 = x.astype(int), y.astype(int)
    fx, fy = x - x0, (y - y0)[:, None]
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    a, b = g[y0][:, x0], g[y0][:, (x0 + 1) % cx]
    c, d = g[y0 + 1][:, x0], g[y0 + 1][:, (x0 + 1) % cx]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def make_texture():
    rng = np.random.default_rng(7)
    sh = TEX // STRIPS
    img = np.zeros((TEX, TEX, 3))
    base = [(0.60, 0.59, 0.57), (0.55, 0.545, 0.535), (0.63, 0.615, 0.59), (0.52, 0.515, 0.51),
            (0.45, 0.42, 0.385), (0.47, 0.37, 0.28), (0.80, 0.66, 0.47), (0.47, 0.44, 0.40)]
    yy, xx = np.mgrid[0:sh, 0:TEX].astype(float)
    for s in range(STRIPS):
        # Maserung: Jahresringe laufen längs und weichen den Ästen aus
        v = yy / sh * 11 + (_noise(rng, TEX, sh, 5, 2) - 0.5) * 3.2
        knots = np.zeros((sh, TEX))
        if s != STIRN:
            for _ in range(5 if s == HELL else 4):
                kx, ky, r = rng.random() * TEX, sh * (0.2 + 0.6 * rng.random()), 2.0 + 2.2 * rng.random()
                dx = np.minimum(np.abs(xx - kx), TEX - np.abs(xx - kx))
                dist = np.sqrt((dx / 2.0) ** 2 + (yy - ky) ** 2)
                v += 1.8 * np.exp(-(dist / (r * 2.4)) ** 2)
                knots = np.maximum(knots, np.clip(1.3 - dist / r, 0, 1))
        ring = 0.5 + 0.5 * np.sin(v * math.tau * (1.0 if s != STIRN else 0.6))
        fibre = _noise(rng, TEX, sh, 40, sh - 1)
        blotch = _noise(rng, TEX, sh, 9, 3)
        soft = s == HELL
        val = 1.0 + (ring - 0.5) * (0.09 if soft else 0.10) + (fibre - 0.5) * (0.10 if soft else 0.34) + (blotch - 0.5) * 0.22
        # feine dunkle Trockenrisse entlang der Faser
        if not soft:
            crack = _noise(rng, TEX, sh, 14, sh // 3)
            val -= np.clip(crack - 0.80, 0, 1) * 2.0
        val *= 1.0 - knots * (0.35 if soft else 0.5)
        # Brettkanten etwas dunkler
        edge = np.minimum(yy, sh - 1 - yy)
        val *= 1.0 - 0.16 * np.clip(1 - edge / 3.0, 0, 1)
        warm = (_noise(rng, TEX, sh, 6, 2) - 0.5) * (0.10 if s != HELL else 0.04)
        for c in range(3):
            img[s * sh:(s + 1) * sh, :, c] = base[s][c] * val * (1.0 + warm * (1, 0.1, -0.9)[c])
    img = np.clip(img, 0, 1)
    out = np.ones((TEX, TEX, 4), dtype=np.float32)
    out[:, :, :3] = img
    im = bpy.data.images.new("Holzstuhl_Holz", TEX, TEX)
    im.pixels.foreach_set(out.ravel())
    im.update()
    im.pack()
    return im


def make_material():
    m = bpy.data.materials.new("Strandholz")
    m.use_nodes = True
    m.use_backface_culling = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    tex = m.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = make_texture()
    m.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.9
    return m


# ---------------------------------------------------------------- Bauteile

class Model:
    def __init__(self, name, seed):
        self.name = name
        self.v, self.f, self.uv = [], [], []
        self.rng = random.Random(seed)

    def strip(self):
        return self.rng.choice(GRAU)

    def face(self, pts, uvs):
        i = len(self.v)
        self.v += [tuple(p) for p in pts]
        self.f.append(tuple(range(i, i + len(pts))))
        self.uv += uvs

    def _uv(self, strip, along, across, off):
        """Meter -> Textur; across läuft um die Streifenmitte."""
        half = 0.5 - 1.5 / (TEX / STRIPS)
        a = max(-half, min(half, across / STRIP_M))
        return (off + along / LEN_M, (strip + 0.5 + a) / STRIPS)

    def beam(self, center, axis, wide, length, width, thick, strip, jitter=0.0):
        """Bohle: axis = Faserrichtung, wide = Richtung der breiten Seite."""
        a = Vector(axis).normalized()
        w = Vector(wide)
        w = (w - a * w.dot(a)).normalized()
        n = a.cross(w)
        if jitter:
            rot = Matrix.Rotation(self.rng.uniform(-jitter, jitter), 3, n)
            a, w = rot @ a, rot @ w
        c = Vector(center)
        off = self.rng.random()
        L, W, D = length / 2, width / 2, thick / 2
        # vier Längsseiten
        for (p, pw), (q, qw) in (((w, W), (n, D)), ((n, D), (-w, W)), ((-w, W), (-n, D)), ((-n, D), (w, W))):
            # Seite mit Normale q, quer dazu p
            t = q.cross(a)
            tw = pw
            pts = [c + q * qw + a * sa * L + t * st * tw for sa, st in ((-1, -1), (-1, 1), (1, 1), (1, -1))]
            uvs = [self._uv(strip, sa * L, st * tw, off) for sa, st in ((-1, -1), (-1, 1), (1, 1), (1, -1))]
            self.face(self._ccw(pts, q), uvs if self._same else uvs[::-1])
        # Stirnseiten
        end = STIRN if strip != HELL else HELL
        for sgn in (1, -1):
            q = a * sgn
            pts = [c + q * L + w * sw * W + n * sn * D for sw, sn in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            uvs = [self._uv(end, sw * W, sn * D, off) for sw, sn in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            self.face(self._ccw(pts, q), uvs if self._same else uvs[::-1])

    def _ccw(self, pts, normal):
        n = (pts[1] - pts[0]).cross(pts[2] - pts[1])
        self._same = n.dot(normal) > 0
        return pts if self._same else pts[::-1]

    def cup_board(self, center, axis, wide, length, width, thick, strip, side, inset, r=0.038, segs=10):
        """Sitzbrett (Faser entlang axis) mit durchgehendem Becherloch am Ende side (±1 entlang axis)."""
        a = Vector(axis).normalized()
        w = Vector(wide).normalized()
        n = a.cross(w)
        c = Vector(center)
        L, W, D = length / 2, width / 2, thick / 2
        cut = side * (L - 2 * inset)
        # langes Stück ohne Loch
        l0 = -side * L
        self.beam(c + a * (l0 + cut) / 2, a, w, abs(cut - l0), width, thick, strip)
        # Endstück: Ringfläche zwischen Rechteck und Loch, oben und unten
        hc = side * (L - inset)
        off = 0.37
        rect, hole = [], []
        for i in range(segs):
            t = math.tau * (i + 0.5) / segs
            ca, sa = math.cos(t), math.sin(t)
            k = min(inset / max(abs(ca), 1e-6), W / max(abs(sa), 1e-6))
            rect.append((ca * k, sa * k))
            hole.append((ca * r, sa * r))
        # Ecken des Rechtecks: nächstgelegenen Strahl auf die Ecke ziehen
        for cx, cy in ((inset, W), (-inset, W), (-inset, -W), (inset, -W)):
            j = min(range(segs), key=lambda i: (rect[i][0] - cx) ** 2 + (rect[i][1] - cy) ** 2)
            rect[j] = (cx, cy)

        def at(p, d):
            return c + a * (hc + p[0]) + w * p[1] + n * d

        for i in range(segs):
            j = (i + 1) % segs
            for d, q in ((D, n), (-D, -n)):
                ps = [rect[i], rect[j], hole[j], hole[i]]
                uvs = [self._uv(strip, p[0], p[1], off) for p in ps]
                pts = self._ccw([at(p, d) for p in ps], q)
                self.face(pts, uvs if self._same else uvs[::-1])
            for ring, sgn, st in ((rect, 1, strip), (hole, -1, DUNKEL)):
                p, q = ring[i], ring[j]
                mid = a * (p[0] + q[0]) + w * (p[1] + q[1])
                if ring is rect and abs(p[0] + side * inset) < 1e-5 and abs(q[0] + side * inset) < 1e-5:
                    continue      # Stoß am langen Stück, unsichtbar
                pts = self._ccw([at(p, -D), at(q, -D), at(q, D), at(p, D)], mid * sgn)
                uvs = [self._uv(st, 0.0, -D, off), self._uv(st, 0.05, -D, off), self._uv(st, 0.05, D, off), self._uv(st, 0.0, D, off)]
                self.face(pts, uvs if self._same else uvs[::-1])

    def build(self, mat):
        me = bpy.data.meshes.new(self.name)
        me.from_pydata(self.v, [], self.f)
        layer = me.uv_layers.new(name="UVMap")
        for i, uv in enumerate(self.uv):
            layer.data[i].uv = uv
        me.materials.append(mat)
        me.validate()
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


X = Vector((1, 0, 0))


def seat(name, seed, width, seat_h, back, post_len, posts, front_strip=None, over=(0.0, 0.0), cup=0):
    """Stuhl bzw. Bank. back = Breiten der Lehnenbretter von oben nach unten, over = Überstand des vorderen Sitzbretts
    (−X, +X), cup = Seite mit Becherloch (von vorne gesehen links = +X)."""
    m = Model(name, seed)
    narrow = posts == 2
    r = Vector((0, -math.cos(TILT), -math.sin(TILT)))      # nach hinten, leicht abwärts
    n = Vector((0, -math.sin(TILT), math.cos(TILT)))       # senkrecht auf dem Sitz
    front = 0.31                                            # Vorderkante vor dem Ursprung
    top0 = Vector((0, front, seat_h))                       # Oberkante Sitz vorne

    def at(x, s, h):
        return top0 + X * x + r * s + n * h

    # Sitz: vorne ein breites Brett (Überstand, Becherloch), dahinter zwei, hinter der Lehne noch eins
    boards = [0.165, 0.125, 0.14]
    s = -0.01
    for i, b in enumerate(boards):
        if i == 0:
            ln = width + over[0] + over[1]
            c = at((over[1] - over[0]) / 2, s + b / 2, -T / 2 + 0.004)
            if cup:
                m.cup_board(c, X, r, ln, b, T, m.strip(), cup, 0.07)
            else:
                m.beam(c, X, r, ln, b, T, m.strip())
        else:
            m.beam(at(m.rng.uniform(-0.008, 0.008), s + b / 2, -T / 2 - m.rng.uniform(0, 0.004)), X, r,
                   width - 0.01, b, T, m.strip(), 0.006)
        s += b + 0.008
    post_s = s + 0.058
    rear = post_s + 0.066
    m.beam(at(0, rear + 0.07, -T / 2), X, r, width - (0.10 if narrow else 0.13), 0.14, T, m.strip(), 0.006)

    # Seitenbohlen: laufen hinten in den Sand
    rail_w, rail_len = 0.135, 1.06
    ends = width / 2 - T / 2
    if narrow:
        rails = [-ends, ends]
        post_x = [-ends + T, ends - T]
    else:
        rails = [-ends + T, 0.0, ends - T]
        post_x = [-ends, T, ends]
    for x in rails:
        m.beam(at(x, T + rail_len / 2, -T - rail_w / 2), r, n, rail_len, rail_w, T, DUNKEL, 0.006)
    if narrow:                                              # Pfosten steckt zwischen zwei Bohlen
        for x in (-ends + 2 * T, ends - 2 * T):
            m.beam(at(x, post_s + 0.27, -T - rail_w / 2 - 0.004), r, n, 0.63, rail_w - 0.01, T, DUNKEL, 0.006)

    # Frontbohle und Beine
    m.beam(at(0, 0, 0) + Vector((0, -T / 2, -T - 0.080)), X, Vector((0, 0, 1)), width, 0.16, T,
           m.strip() if front_strip is None else front_strip)
    leg_h = seat_h - T - 0.10
    legs = [-width / 2 + 0.055, width / 2 - 0.055] if narrow else [-width / 2 + 0.055, 0.03, width / 2 - 0.055]
    for x in legs:
        m.beam((x, front - T - 0.045, (leg_h - SINK) / 2), (0, 0.04, 1), X, leg_h + SINK, 0.07, 0.09, BEIN, 0.03)
    # kurze Klötze außen neben der Frontbohle
    for sx in (-1, 1):
        m.beam(Vector((sx * (width / 2 + 0.005), front - 0.08, seat_h - 0.135)), X, Vector((0, 0, 1)), 0.07, 0.07, 0.055, DUNKEL)

    # Lehne
    u = (n * math.cos(LEAN) + r * math.sin(LEAN)).normalized()
    fwd = (n * math.sin(LEAN) - r * math.cos(LEAN)).normalized()
    foot = at(0, post_s, -T - rail_w + 0.01)
    full = post_len + T + rail_w
    for x in post_x:
        m.beam(foot + X * x + u * full / 2, u, r, full, 0.11, T, m.strip() if narrow else DUNKEL, 0.008)
    t = full - 0.005
    for b in back:
        m.beam(foot + u * (t - b / 2) + fwd * (0.055 + T / 2) + X * m.rng.uniform(-0.006, 0.006), X, u,
               width - (0.05 if narrow else 0.0), b, T * 0.85, m.strip(), 0.008)
        t -= b + 0.017
    return m


def table():
    """Niedriger Tisch: Kasten aus Brettern auf vier Klotzbeinen."""
    m = Model("Holztisch", 21)
    w, d, h = 0.57, 0.46, 0.31
    for i in range(3):
        m.beam((-0.16 + i * 0.16, 0, h - T / 2), (0, 1, 0), X, d - 0.01, 0.156, T, (0, 2, 0)[i], 0.004)
    for sx in (-1, 1):
        m.beam((sx * (w / 2 - T / 2), 0, h - 0.075), (0, 1, 0), (0, 0, 1), d, 0.15, T, BEIN)
    for sy in (-1, 1):
        m.beam((0, sy * (d / 2 - T / 2), h - T - 0.055), X, (0, 0, 1), w - 2 * T, 0.11, T, BEIN)
        for sx in (-1, 1):
            m.beam((sx * (w / 2 - T - 0.055), sy * (d / 2 - T - 0.03), (h - 0.08 - SINK) / 2), (0, 0, 1), X,
                   h - 0.08 + SINK, 0.11, 0.06, BEIN, 0.03)
    return m


def light_chair():
    """Neuere Ausführung aus hellem Holz: hohe, stark geneigte Lehne mit zwei schrägen Stützen nach hinten."""
    m = Model("Stuhl_Hell_Stuetzen", 33)
    w, seat_h, front = 0.62, 0.40, 0.55
    a = math.radians(17)
    r = Vector((0, -math.cos(a), -math.sin(a)))
    n = Vector((0, -math.sin(a), math.cos(a)))
    top0 = Vector((0, front, seat_h))
    at = lambda x, s, h: top0 + X * x + r * s + n * h
    m.cup_board(at(0.07, 0.12, 0.02), X, r, w + 0.14, 0.24, 0.035, HELL, 1, 0.095)
    s = 0.26
    for b in (0.21, 0.21, 0.21):
        m.beam(at(0, s + b / 2, -0.0175), X, r, w, b - 0.006, 0.035, HELL, 0.004)
        s += b
    ends = w / 2 - T / 2
    lean = math.radians(35)
    u = Vector((0, -math.sin(lean), math.cos(lean)))
    fwd = Vector((0, math.cos(lean), math.sin(lean)))
    foot = at(0, s - 0.02, -0.035 - 0.05)
    back_len = 1.02
    for sx in (-1, 1):
        m.beam(at(sx * ends, 0.83, -0.035 - 0.045), r, n, 1.62, 0.09, T, HELL)                       # Seitenholz bis in den Sand
        m.beam(foot + X * sx * (ends - T) + u * back_len / 2, u, fwd, back_len, 0.09, T, HELL)       # Lehnenholm
        top = foot + X * sx * ends + u * (back_len * 0.72)
        base = Vector((sx * ends, top.y - 0.10, -SINK))
        m.beam((top + base) / 2, top - base, (0, 1, 0), (top - base).length, 0.09, T, HELL)           # Stütze
        m.beam((sx * (ends - T), front - 0.16, (seat_h - 0.05 - SINK) / 2), (0, 0.18, 1), (0, 1, 0),
               seat_h - 0.05 + SINK, 0.09, T, HELL)
    m.beam(at(0, 0.10, -0.06), X, n, w - 0.02, 0.09, T, HELL)
    t = back_len + 0.05
    for b in (0.20, 0.19, 0.19, 0.19):
        m.beam(foot + u * (t - b / 2) + fwd * (0.045 + 0.0175), X, u, w, b - 0.006, 0.035, HELL, 0.004)
        t -= b
    return m


def models():
    L = 0.14
    return [
        seat("Stuhl", 3, 0.60, 0.30, (0.16, 0.125), 0.47, 2, over=(0.0, L), cup=1),
        seat("Stuhl_HelleFront", 5, 0.60, 0.30, (0.14, 0.14), 0.47, 2, front_strip=HELL, over=(0.0, L), cup=1),
        seat("Bank_2", 8, 1.12, 0.30, (0.165, 0.11), 0.48, 3, over=(0.05, 0.0)),
        seat("Bank_3", 11, 1.12, 0.31, (0.145, 0.13, 0.13), 0.60, 3, over=(0.05, 0.0)),
        seat("Bank_4", 14, 1.12, 0.35, (0.14, 0.14, 0.14, 0.14), 0.67, 3, over=(0.17, 0.17)),
        table(),
        light_chair(),
    ]


def build(out_path=None, preview=None):
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    mat = make_material()
    obs = [m.build(mat) for m in models()]
    if out_path:
        bpy.ops.object.select_all(action="SELECT")
        bpy.ops.export_scene.gltf(filepath=out_path, export_format="GLB", export_yup=True, export_apply=True,
                                  use_selection=True, export_image_format="JPEG", export_jpeg_quality=88)
    for ob in obs:
        zs = [v.co.z for v in ob.data.vertices]
        print("HOLZ", ob.name, "dreiecke", sum(len(p.vertices) - 2 for p in ob.data.polygons),
              "breite %.2f tiefe %.2f hoch %.2f" % (ob.dimensions.x, ob.dimensions.y, max(zs)))
    if preview:
        render_previews(preview, obs)
    return obs


def render_previews(prefix, obs):
    """Nur zur Selbstkontrolle."""
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.eevee.taa_render_samples = 16
    sc.render.resolution_x, sc.render.resolution_y = 1100, 650
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.75, 0.82, 0.9, 1)
    bg.inputs[1].default_value = 0.6
    sc.world = w
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 2.6
    sun.rotation_euler = (math.radians(42), math.radians(-20), math.radians(160))
    sc.collection.objects.link(sun)
    me = bpy.data.meshes.new("sand")
    me.from_pydata([(-30, -30, 0), (30, -30, 0), (30, 30, 0), (-30, 30, 0)], [], [(0, 1, 2, 3)])
    sm = bpy.data.materials.new("sand")
    sm.use_nodes = True
    next(n for n in sm.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (0.6, 0.48, 0.32, 1)
    me.materials.append(sm)
    sc.collection.objects.link(bpy.data.objects.new("sand", me))
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    by = {o.name: o for o in obs}

    def shot(name, place, pos, look, lens):
        for o in obs:
            o.location = (0, 0, -50)
        for key, (x, y, rot) in place.items():
            by[key].location = (x, y, 0)
            by[key].rotation_euler.z = math.radians(rot)
        cam.data.lens = lens
        cam.location = pos
        cam.rotation_euler = (Vector(look) - Vector(pos)).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = f"{prefix}_{name}.png"
        bpy.ops.render.render(write_still=True)

    shot("shop", {"Stuhl_HelleFront": (1.9, 0, 6), "Bank_4": (0, 0, 0), "Stuhl": (-1.9, 0, -4)}, (0.5, 12, 0.6), (0, 0, 0.6), 80)
    shot("strand", {"Bank_2": (0.9, 0, 0), "Stuhl": (-0.9, -0.1, 0), "Bank_3": (3.4, -4.2, 0)}, (3.0, 5.2, 1.7), (0.4, -0.4, 0.45), 45)
    shot("seite", {"Stuhl": (0, 0.0, 0), "Holztisch": (1.4, 0.2, 0)}, (-3.6, -1.6, 2.6), (0.1, -0.2, 0.3), 42)
    shot("hinten", {"Stuhl": (0.6, 0, 0), "Stuhl_HelleFront": (-0.7, 0, 0)}, (0.2, -5, 1.4), (0, 0, 0.45), 50)
    shot("hell", {"Stuhl_Hell_Stuetzen": (0, 0, 0)}, (-2.8, -3.2, 1.6), (0, 0, 0.5), 45)


if __name__ == "__main__" and "--" in sys.argv:
    argv = sys.argv[sys.argv.index("--") + 1:]
    build(argv[0], argv[1] if len(argv) > 1 else None)
