# Nikolaus-Kostüm für den Fahrer (Szenario „Nikolaus-Session“): rote Jacke und Hose mit weißem Pelzbesatz, Gürtel mit Schnalle, Zipfelmütze, Bart.
# Aus demselben MakeHuman-Körper wie rider.glb (build_character.py): gleiche Knochen und Gewichte, das Spiel hängt die Teile einfach dazu.
#
# Aufruf (aus dem Projektordner):
#   blender -b --factory-startup --python tools/character/build_nikolaus.py -- blend ZIEL.blend     ganze Figur zum Ansehen (Abnahme)
#   blender -b --factory-startup --python tools/character/build_nikolaus.py -- glb ZIEL.glb          Jacke, Hose, Bart (am Skelett des Fahrers)
#                                                                                                     und daneben ZIEL_muetze.glb (eigene Knochen, pendelt)
import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import barycentric_transform  # noqa: F401

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_character as bc  # noqa: E402
import build_leute as bl  # noqa: E402

ROT = (0.52, 0.025, 0.03)           # wie RiderLook.COSTUME_RED
JACKE = dict(hem=-0.085, sleeve=1.0, wrist=True, neck=0.012, tilt=0.35, chest=0.027, belly=0.046, arm=(0.016, 0.034), cuff=0.012, smooth=45, weights=15)
GURT_Z = 1.112                      # m, Mitte des Gürtels
GURT_H = 0.024                      # halbe Höhe
TAILLE = 0.012                      # so weit zieht der Gürtel die Jacke ein
LAGEN = 6                           # Pelz: so viele Lagen übereinander ...
FLOR = 0.011                        # ... auf dieser Länge (m)
KACHEL = 0.05                       # m, Pelzbild wiederholt sich
BART = 0.115                        # m Länge unter dem Kinn
ZIPFEL = 0.33                       # m, Länge der Mütze über dem Kopf
GLIEDER = 5                         # Knochen im Zipfel


def ramp(v, a, b):
    t = min(max((v - a) / (b - a), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


def body_figure():
    p = bc.PRESETS["rider"]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bc.addon_utils.enable("bl_ext.user_default.mpfb", default_set=True)
    hs = bc.HumanService
    info = hs._create_default_human_info_dict()
    info["phenotype"].update(p["phenotype"])
    info.update(rig="game_engine", eyes="low-poly/low-poly.mhclo", eyebrows=p["eyebrows"], eyelashes="eyelashes01/eyelashes01.mhclo", hair=p["hair"],
                clothes=[], skin_mhmat=p["skin"], skin_material_type="GAMEENGINE", eyes_material_type="MAKESKIN", clothes_material_type="MAKESKIN",
                name="rider", targets=[{"target": a, "value": v} for a, v in p["targets"].items()])
    st = hs.get_default_deserialization_settings()
    st["subdiv_levels"] = 0
    return hs.deserialize_from_dict(info, st)


# ---------------------------------------------------------------- Materialien (Vorschau; im Spiel macht es der Shader)

def _bsdf(m):
    return next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")


def mat_cloth():
    m = bc._new_mat("nikolaus_stoff", ROT, 0.85)
    nt, bs = m.node_tree, _bsdf(m)
    bs.inputs["Sheen Weight"].default_value = 0.35
    bs.inputs["Sheen Tint"].default_value = (1.0, 0.35, 0.3, 1.0)
    geo = nt.nodes.new("ShaderNodeTexCoord")
    prev = None
    for scale, stretch, dist in ((8.0, (0.7, 0.7, 1.4), 0.045), (900.0, (1.0, 1.0, 1.0), 0.0006)):       # weiche Falten, Flor
        mp = nt.nodes.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = stretch
        nz = nt.nodes.new("ShaderNodeTexNoise")
        nz.inputs["Scale"].default_value = scale
        bp = nt.nodes.new("ShaderNodeBump")
        bp.inputs["Distance"].default_value = dist
        bp.inputs["Strength"].default_value = 0.6
        nt.links.new(geo.outputs["Object"], mp.inputs["Vector"])
        nt.links.new(mp.outputs["Vector"], nz.inputs["Vector"])
        nt.links.new(nz.outputs[0], bp.inputs["Height"])
        if prev:
            nt.links.new(prev.outputs["Normal"], bp.inputs["Normal"])
        prev = bp
    nt.links.new(prev.outputs["Normal"], bs.inputs["Normal"])
    return m


def fur_image():
    """Höhe der Härchen (0..1), kachelt: Lage k zeigt nur, was höher ist als k."""
    rng = np.random.default_rng(6)
    n = 256
    h = np.zeros((n, n))
    g = np.arange(n)
    for _ in range(1500):
        x, y, top, r = rng.random() * n, rng.random() * n, rng.uniform(0.45, 1.0), rng.uniform(1.8, 3.6)
        dx = np.minimum(np.abs(g - x), n - np.abs(g - x))[None, :]
        dy = np.minimum(np.abs(g - y), n - np.abs(g - y))[:, None]
        h = np.maximum(h, top * np.clip(1.15 - (dx * dx + dy * dy) / (r * r), 0, 1))
    clump = sum(np.sin(2 * np.pi * (a * g[None, :] / n + b * g[:, None] / n + rng.random())) for a, b in ((1, 2), (2, -1), (3, 1), (-1, 3), (2, 2)))
    h *= np.clip(0.80 + 0.10 * clump, 0.35, 1.0)
    im = bpy.data.images.new("nikolaus_pelz", n, n)
    im.colorspace_settings.name = "Non-Color"
    im.pixels.foreach_set(np.dstack([h, h, h, np.ones_like(h)]).astype(np.float32).ravel())
    im.file_format = "PNG"
    im.pack()
    return im


def mat_fur():
    m = bc._new_mat("nikolaus_pelz", (0.93, 0.92, 0.89), 0.95)
    nt, bs = m.node_tree, _bsdf(m)
    tx = nt.nodes.new("ShaderNodeTexImage")
    tx.image = fur_image()
    uv = nt.nodes.new("ShaderNodeUVMap")
    uv.uv_map = "flutter"
    xyz = nt.nodes.new("ShaderNodeSeparateXYZ")
    gt = nt.nodes.new("ShaderNodeMath")
    gt.operation = "GREATER_THAN"
    nt.links.new(uv.outputs["UV"], xyz.inputs[0])
    nt.links.new(tx.outputs["Color"], gt.inputs[0])
    nt.links.new(xyz.outputs["Y"], gt.inputs[1])
    nt.links.new(gt.outputs[0], bs.inputs["Alpha"])
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    a, b = [s for s in mix.inputs if s.type == "RGBA"]
    a.default_value, b.default_value = (0.42, 0.41, 0.39, 1), (0.90, 0.89, 0.86, 1)
    nt.links.new(xyz.outputs["Y"], mix.inputs[0])
    nt.links.new(next(s for s in mix.outputs if s.type == "RGBA"), bs.inputs["Base Color"])
    bs.inputs["Subsurface Weight"].default_value = 0.2
    return m


# ---------------------------------------------------------------- Bauteile

class Part:
    """Sammelt Netzteile: Punkte, Flächen, UV je Punkt, Lage im Flor je Punkt, Material je Fläche."""

    def __init__(self):
        self.v, self.f, self.uv, self.lay, self.m, self.rigid = [], [], [], [], [], {}

    def grid(self, rows, uv, lay, mat, closed_u, core):
        """rows[i][k]; Flächen zwischen Nachbarn, Vorderseite zeigt weg von core(i) (Mitte der Reihe)."""
        b, n, w, f0 = len(self.v), len(rows), len(rows[0]), len(self.f)
        for i, r in enumerate(rows):
            for k, p in enumerate(r):
                self.v.append(p)
                self.uv.append(uv(i, k))
                self.lay.append(lay)
        for i in range(n - 1):
            for k in range(w if closed_u else w - 1):
                k2 = (k + 1) % w
                self.f.append((b + i * w + k, b + (i + 1) * w + k, b + (i + 1) * w + k2, b + i * w + k2))
                self.m.append(mat)
        out = 0.0
        for j, q in enumerate(self.f[f0:]):
            a, c, d = self.v[q[0]], self.v[q[1]], self.v[q[2]]
            i = j // (w if closed_u else w - 1)
            out += (c - a).cross(d - a).dot((a + d) * 0.5 - (core(i) + core(min(i + 1, n - 1))) * 0.5)
        if out < 0:
            self.f[f0:] = [q[::-1] for q in self.f[f0:]]


def resample(pts, step, closed):
    p = [Vector(q) for q in pts]
    if closed:
        p.append(p[0])
    s = [0.0]
    for a, b in zip(p, p[1:]):
        s.append(s[-1] + (b - a).length)
    n = max(int(round(s[-1] / step)), 6)
    out, j = [], 0
    for i in range(n if closed else n + 1):
        d = s[-1] * i / n
        while j < len(s) - 2 and s[j + 1] < d:
            j += 1
        out.append(p[j].lerp(p[j + 1], (d - s[j]) / max(s[j + 1] - s[j], 1e-9)))
    return out, s[-1]


def smooth(pts, times, closed):
    p = [Vector(q) for q in pts]
    n = len(p)
    for _ in range(times):
        p = [q.copy() if not closed and i in (0, n - 1) else q * 0.5 + (p[i - 1] + p[(i + 1) % n]) * 0.25 for i, q in enumerate(p)]
    return p


def fur_band(part, mid, out, closed, half, thick, shift=0.0, segs=9, pinch=None, lagen=LAGEN):
    """Pelzwulst entlang mid (Punkte gleichmäßig), out = Richtung vom Körper weg; halb rund, die Rückseite steckt im Stoff."""
    n = len(mid)
    tan = [((mid[(i + 1) % n] if closed or i < n - 1 else mid[i]) - (mid[i - 1] if closed or i else mid[i])).normalized() for i in range(n)]
    step = (mid[1] - mid[0]).length
    around = 2.0 * (half + thick)
    ku, kv = max(round(n * step / KACHEL), 1) / n if closed else step / KACHEL, around / KACHEL
    for l in range(lagen):
        rows = []
        lay = l / lagen if l else -0.02          # unterste Lage geschlossen, sonst scheint das Rot durch
        grow = FLOR * l / (lagen - 1)
        for i in range(n + 1 if closed else n):
            q = i % n
            o = (out[q] - tan[q] * out[q].dot(tan[q])).normalized()
            up = o.cross(tan[q]).normalized()
            k_ = pinch(mid[q]) if pinch else 1.0
            row = []
            for k in range(segs):
                a = math.radians(-105 + 210 * k / (segs - 1))
                lump = 1.0 + 0.10 * math.sin(i * step * 95 + k * 1.3) * math.sin(i * step * 41 + k * 2.1 + 1.0)
                d = o * (math.cos(a) * (thick * lump + grow) * k_) + up * (math.sin(a) * (half + grow * 0.8))
                row.append(mid[q] + d - Vector((0, 0, 1)) * grow * 0.25)
            rows.append(row)
        part.grid(rows, lambda i, k: (shift + i * ku, k / (segs - 1) * kv), lay, 1, False, lambda i: mid[i % n] - out[i % n] * 0.01)


def boundary_loops(me, half_n):
    """Offene Ränder der Außenseite (vor dem Aufdicken) als geordnete Ringe."""
    cnt = {}
    for p in me.polygons:
        if max(p.vertices) < half_n:
            for a, b in p.edge_keys:
                cnt[(a, b)] = cnt.get((a, b), 0) + 1
    nb = {}
    for (a, b), c in cnt.items():
        if c == 1:
            nb.setdefault(a, []).append(b)
            nb.setdefault(b, []).append(a)
    loops, seen = [], set()
    for s in nb:
        if s in seen:
            continue
        ring, cur = [s], s
        seen.add(s)
        while True:
            nx = next((x for x in nb[cur] if x not in seen), None)
            if nx is None:
                break
            ring.append(nx)
            seen.add(nx)
            cur = nx
        if len(ring) > 8:
            loops.append(ring)
    return loops


class Cover:
    """Außenseite eines Kleidungsstücks: Lage, Normale, Gewichte und Beweglichkeit an der nächsten Stelle."""

    def __init__(self, obj):
        me = obj.data
        self.obj, self.n = obj, len(me.vertices) // 2
        self.co = [v.co.copy() for v in me.vertices]
        self.faces = [tuple(p.vertices) for p in me.polygons if max(p.vertices) < self.n]
        self.tree = BVHTree.FromPolygons(self.co, self.faces)
        self.names = [g.name for g in obj.vertex_groups]
        self.w = [{self.names[g.group]: g.weight for g in v.groups if g.weight > 0.001} for v in me.vertices]
        self.loose = [0.0] * len(me.vertices)
        lay = me.uv_layers["flutter"].data
        for l in me.loops:
            self.loose[l.vertex_index] = lay[l.index].uv[0]

    def at(self, c):
        loc, nor, i, _d = self.tree.find_nearest(c)
        return loc, nor, i

    def blend(self, c):
        loc, _n, i = self.at(c)
        vs = self.faces[i]
        k = [1.0 / ((self.co[v] - loc).length + 0.002) ** 2 for v in vs]
        s = sum(k)
        w, lo = {}, 0.0
        for v, a in zip(vs, k):
            lo += self.loose[v] * a / s
            for g, x in self.w[v].items():
                w[g] = w.get(g, 0.0) + x * a / s
        return w, lo


def edge_band(part, cover, ring, half, thick, inward, shift, closed_step=0.017, lagen=LAGEN):
    """Pelz auf einem Rand; inward = grobe Richtung ins Kleidungsstück."""
    pts, _len = resample([cover.co[i] for i in ring], closed_step, True)
    pts = smooth(pts, 6, True)
    mid, out = [], []
    c0 = sum(pts, Vector()) / len(pts)
    for i, p in enumerate(pts):
        loc, nor, _f = cover.at(p + inward * half * 0.75)
        mid.append(loc)
        r = p - c0
        r -= inward * r.dot(inward)
        out.append((nor * 0.4 + r.normalized()).normalized())
    out = smooth(out, 4, True)
    fur_band(part, smooth(mid, 3, True), [o.normalized() for o in out], True, half, thick, shift, lagen=lagen)


def belt(part, cover):
    ring = []
    n = 72
    for i in range(n):
        a = 2 * math.pi * i / n
        d = Vector((math.sin(a), -math.cos(a), 0))
        far = 0.0                    # weiteste Stelle über die ganze Gürtelhöhe, sonst sticht die Jacke am Rand durch
        for dz in (-GURT_H, -GURT_H / 2, 0.0, GURT_H / 2, GURT_H):
            c0 = Vector((0, 0.01, GURT_Z + dz))
            hit = cover.tree.ray_cast(c0, d, 0.6)          # von innen: außen hängen die Ärmel davor
            far = max(far, (hit[0] - c0).length if hit[0] else 0.15)
        ring.append(Vector((0, 0.01, GURT_Z)) + d * (far - 0.001))
    ring = [Vector((p.x, p.y, GURT_Z)) for p in smooth(ring, 5, True)]
    c = sum(ring, Vector()) / n
    prof = [(-GURT_H, -0.004), (-GURT_H, 0.0045), (-GURT_H + 0.003, 0.0062), (0.0, 0.0066), (GURT_H - 0.003, 0.0062), (GURT_H, 0.0045), (GURT_H, -0.004)]
    rows, arc = [], 0.0
    for i in range(n + 1):
        p = ring[i % n]
        t = (ring[(i + 1) % n] - ring[i % n - 1]).normalized()
        o = Vector((t.y, -t.x, 0))
        if o.dot(p - c) < 0:
            o = -o
        front = math.exp(-(p.x / 0.05) ** 2) if p.y < 0 else 0.0
        rows.append([p + o * (d + 0.004 * front) + Vector((0, 0, z)) for z, d in prof])
    part.grid(rows, lambda i, k: (i / n, k / (len(prof) - 1)), 0.0, 2, False, lambda i: c)
    # Schnalle: gebogener, abgerundeter Rahmen, Steg und Dorn
    y0 = min(p.y for p in ring if abs(p.x) < 0.02) - 0.0125
    bend = lambda x: 0.9 * x * x / 0.16

    def tube(path, r, closed, flat=0.75):
        rows = []
        m = len(path)
        for i in range(m + 1 if closed else m):
            q = i % m
            a, b = (path[q - 1] if closed or q else path[q]), (path[(q + 1) % m] if closed or q < m - 1 else path[q])
            t = (b - a).normalized()
            s = t.cross(Vector((0, -1, 0))).normalized()
            rows.append([path[q] + s * math.cos(w) * r + Vector((0, -1, 0)) * math.sin(w) * r * flat for w in (2 * math.pi * k / 8 for k in range(8))])
        b0 = len(part.v)
        part.grid(rows, lambda i, k: (i / m, k / 8), 0.0, 3, True, lambda i: path[i % m])
        for j in range(b0, len(part.v)):
            part.rigid[j] = Vector((0, y0, GURT_Z))
    W, H, R = 0.041, 0.034, 0.011
    path = []
    for cx, cz, a0 in ((W - R, H - R, 0), (-W + R, H - R, 90), (-W + R, -H + R, 180), (W - R, -H + R, 270)):
        for k in range(5):
            a = math.radians(a0 + 22.5 * k)
            x = cx + R * math.cos(a)
            path.append(Vector((x, y0 + bend(x), GURT_Z + cz + R * math.sin(a))))
    tube(path, 0.0062, True)
    tube([Vector((-0.012, y0 - 0.001, GURT_Z + z)) for z in (-H, -H / 2, 0, H / 2, H)], 0.0035, False)
    tube([Vector((x, y0 - 0.0045 + bend(x) * 0.5, GURT_Z)) for x in (-0.014, -0.004, 0.012, 0.028, W + 0.004)], 0.0036, False)


def finish(part, name, mats, arm, cover=None, group=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata(part.v, [], part.f)
    uv, fl = me.uv_layers.new(name="UVMap"), me.uv_layers.new(name="flutter")
    info = [cover.blend(part.rigid.get(i, p)) if cover else ({group: 1.0}, 0.0) for i, p in enumerate(part.v)]
    for l in me.loops:
        i = l.vertex_index
        uv.data[l.index].uv = part.uv[i]
        fl.data[l.index].uv = (info[i][1], part.lay[i])
    for m in mats:
        me.materials.append(m)
    for p, m in zip(me.polygons, part.m):
        p.material_index = m
        p.use_smooth = True
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    o.parent = arm
    groups = {}
    for i, (w, _l) in enumerate(info):
        s = sum(w.values())
        for g, x in w.items():
            if g not in groups:
                groups[g] = o.vertex_groups.new(name=g)
            groups[g].add([i], x / s, "REPLACE")
    o.modifiers.new("Armature", "ARMATURE").object = arm
    return o


def join(base, extra):
    for o in bpy.context.scene.objects:
        o.select_set(o in (base, extra))
    bpy.context.view_layer.objects.active = base
    bpy.ops.object.join()
    return base


def hair(co, polys, skin, f, arm, mat):
    """Weißes Haar unter der Mütze: Koteletten bis ans Pelzband, hinten bis in den Nacken; dazu Strähnen unter der Unterlippe."""
    rnd = random.Random(8)
    cy = f["ear_y"] - 0.02

    def ang(c):
        return math.degrees(math.atan2(abs(c.x), cy - c.y))

    def inside(c):
        a = ang(c)
        ear = abs(c.x) > 0.0725 and c.z < 1.742 and -0.100 < c.y < -0.030
        return c.z < 1.775 and not ear and ((78 < a < 100 and c.z > f["ear_z"] - 0.012) or (a >= 100 and c.z > 1.652 + 0.025 * ramp(a, 140, 105)))
    verts, faces, uvs, nrm = [], [], [], []
    tris = [t for q in polys for t in ([q[0], q[1], q[2]], [q[0], q[2], q[3]])[:len(q) - 2] if inside(sum((co[i] for i in t), Vector()) / 3)]
    at = {}
    for t in tris:
        for i in t:
            if i not in at:
                loc, n, _i, _d = skin.find_nearest(co[i])
                at[i] = len(verts)
                verts.append(co[i] + n * 0.003)
                nrm.append(n)
                uvs.append((0.02 + 0.2 * ((ang(co[i]) / 95) % 1.0), 0.9))
    faces += [[at[i] for i in t] for t in tris]

    def card(p, n, d, length, w, segs):
        k, i0, q = rnd.randrange(1, 4) / 4, len(verts), p.copy()
        for s in range(segs + 1):
            t = s / segs
            side = d.cross(n).normalized() * (w * (1.0 - 0.3 * t) * 0.5)
            for e in (-1, 1):
                verts.append(q + side * e)
                nrm.append((n + side.normalized() * e * 0.35).normalized())
                uvs.append((k + 0.25 * (0.02 if e < 0 else 0.98), 0.98 - 0.94 * t))
            d = (d + Vector((0, 0.05, -1)) * (1.2 / segs)).normalized()
            q = q + d * (length / segs)
            loc, m, _i, _d = skin.find_nearest(q)
            if (q - loc).dot(m) < 0.004:
                q = loc + m * 0.006
        for s in range(segs):
            a = i0 + s * 2
            faces.append([a, a + 1, a + 3, a + 2])
    ws = [((co[t[1]] - co[t[0]]).cross(co[t[2]] - co[t[0]])).length for t in tris]
    for t in rnd.choices(tris, ws, k=330):
        q = (co[t[0]] + co[t[1]] + co[t[2]]) / 3 + Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1))) * 0.004
        loc, n, _i, _d = skin.find_nearest(q)
        card(loc + n * 0.003, n, (n * 0.35 + Vector((0, 0.15, -1))).normalized(), rnd.uniform(0.026, 0.050) * (1.0 if ang(loc) > 105 else 0.7), rnd.uniform(0.013, 0.022), 4)
    for _ in range(70):                                  # unter der Unterlippe, über dem glatten Körper des Barts
        a = rnd.uniform(-1.2, 1.2)
        n = Vector((math.sin(a), -math.cos(a), 0))
        p = Vector((math.sin(a) * 0.050, f["chin"].y + 0.022 - math.cos(a) * 0.044, f["lip_low"] - 0.003 - rnd.random() * 0.012))
        card(p, n, (n * 0.35 + Vector((0, 0, -1))).normalized(), rnd.uniform(0.04, 0.07), rnd.uniform(0.014, 0.022), 5)
    o = bl._add("nikolaus_haar", verts, faces, uvs, mat, arm, nrm)
    fl = o.data.uv_layers.new(name="wind")
    for l in o.data.loops:
        fl.data[l.index].uv = (0.0, 0.0)
    print("HAAR", len(faces))
    return o


# ---------------------------------------------------------------- Mütze

def hat(co, inb, arm, face, mats):
    """Zipfelmütze in Ruhelage (nach hinten links gefallen) mit eigenem Skelett: muetze (fest am Kopf), zipfel_1 …"""
    head = arm.matrix_world @ arm.data.bones["head"].head_local
    pts = [c for c, a in zip(co, inb) if a > 0.5 and c.z > 1.60]
    idx = {i: k for k, i in enumerate(i for i, a in enumerate(inb) if a > 0.5 and co[i].z > 1.60)}
    body = bpy.data.objects["rider.body"]
    tree = BVHTree.FromPolygons(pts, [tuple(idx[i] for i in p.vertices) for p in body.data.polygons if all(i in idx for i in p.vertices)])
    cy = (min(p.y for p in pts if p.z > 1.76) + max(p.y for p in pts)) / 2
    top = max(p.z for p in pts)
    C = 40

    def low(a):                      # Unterkante: vorne über den Brauen, über den Ohren, hinten tiefer
        return 1.762 - 0.050 * (0.5 - 0.5 * math.cos(a)) ** 1.5

    def skull(a, z):
        d = Vector((math.sin(a), -math.cos(a), 0))
        hit = tree.ray_cast(Vector((0, cy, z)) + d * 0.3, -d, 0.3)
        return (Vector((0, cy, z)) - hit[0]).length if hit[0] else 0.0
    # Kopfform je Winkel am Band, darüber laufen die Ringe in den Zipfel aus
    base = [skull(2 * math.pi * k / C, low(2 * math.pi * k / C) + 0.02) + 0.009 for k in range(C)]
    for _ in range(4):
        base = [0.5 * r + 0.25 * (base[k - 1] + base[(k + 1) % C]) for k, r in enumerate(base)]
    # Mittellinie: vom Scheitel hoch, dann nach hinten links hinunter
    ctrl = [Vector(q) for q in ((0, cy, 1.79), (0.0, cy + 0.004, top + 0.020), (0.018, cy + 0.045, top + 0.052), (0.052, cy + 0.108, top + 0.036),
                                (0.082, cy + 0.150, top - 0.030), (0.094, cy + 0.163, top - 0.105), (0.097, cy + 0.163, top - 0.165))]
    line = []
    for i in range(len(ctrl) - 1):
        p0, p1, p2, p3 = ctrl[max(i - 1, 0)], ctrl[i], ctrl[i + 1], ctrl[min(i + 2, len(ctrl) - 1)]
        for k in range(12):
            t = k / 12
            line.append(0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
    line.append(ctrl[-1])
    mid, length = resample(line, 0.0105, False)
    n = len(mid)
    # Rahmen ohne Verdrehen
    frames, x = [], Vector((1, 0, 0))
    for i in range(n):
        t = (mid[min(i + 1, n - 1)] - mid[max(i - 1, 0)]).normalized()
        x = (x - t * x.dot(t)).normalized()
        frames.append((x.copy(), t.cross(x).normalized(), t))
    part = Part()
    rows = [[Vector((math.sin(a) * r, cy - math.cos(a) * r, low(a) + h)) for a, r in zip((2 * math.pi * k / C for k in range(C)), base)] for h in (0.0, 0.022)]
    rng = np.random.default_rng(9)
    ph = rng.random(6) * 6.28
    for i in range(1, n):
        s = i / (n - 1)
        r0 = 0.080 * (1 - s) ** 0.85 + 0.012
        ex, ey, t = frames[i]
        row = []
        for k in range(C):
            a = 2 * math.pi * k / C
            d = ex * math.sin(a) - ey * math.cos(a)
            fold = 1.0 + ramp(s, 0.08, 0.3) * (1 - ramp(s, 0.85, 1.0)) * (0.07 * math.sin(3 * a + s * 9 + ph[0]) + 0.05 * math.sin(5 * a - s * 17 + ph[1])) \
                + 0.05 * ramp(s, 0.1, 0.3) * math.sin(s * 46 + 2.0 * math.sin(a + ph[2]))
            p = mid[i] + d * (r0 * fold)
            if s < 0.35:             # über dem Schädel mindestens 8 mm Luft
                loc, nor, _f, dist = tree.find_nearest(p)
                gap = (p - loc).dot(nor)
                if gap < 0.010 and nor.z > -0.2:
                    p = p + nor * (0.010 - gap)
            row.append(p)
        rows.append(row)
    # Übergang Band -> Kegel glätten (nicht das Band selbst)
    for _ in range(10):
        new = [list(r) for r in rows]
        for i in range(2, 14):
            for k in range(C):
                q = (rows[i - 1][k] + rows[i + 1][k] + rows[i][k - 1] + rows[i][(k + 1) % C]) / 4
                loc, nor, _f, _d = tree.find_nearest(q)
                g = (q - loc).dot(nor)
                new[i][k] = q + nor * max(0.009 - g, 0.0) if nor.z > -0.2 else q
        rows = new
    end = mid[-1] + frames[-1][2] * 0.004
    rows.append([end + (p - end) * 0.05 for p in rows[-1]])
    acc = [0.0]
    for a, b in zip(rows, rows[1:]):
        acc.append(acc[-1] + (b[0] - a[0]).length)
    part.grid([[r[k % C] for k in range(C + 1)] for r in rows], lambda i, k: (abs(k / C * 2 - 1) * 0.28, acc[i]), 0.0, 0, False, lambda i: sum(rows[i], Vector()) / C)
    shell_n = len(part.v)
    # Pelzband um den Kopf und Bommel
    ring = [Vector((math.sin(a) * r, cy - math.cos(a) * r, low(a) + 0.019)) for a, r in zip((2 * math.pi * k / C for k in range(C)), base)]
    ring, _l = resample(ring, 0.0155, True)
    fur_band(part, ring, [(p - Vector((0, cy, p.z))).normalized() for p in ring], True, 0.022, 0.012, segs=9)
    band_n = len(part.v)
    pom = mid[-1] + frames[-1][2] * 0.018
    for l in range(LAGEN + 1):
        r = 0.023 + (FLOR + 0.004) * l / LAGEN
        rows = [[pom + Vector((math.sin(b) * math.cos(a), math.sin(b) * math.sin(a), math.cos(b))) * r * (1 + 0.05 * math.sin(3 * a + 2 * b)) for b in (math.pi * j / 10 for j in range(11))]
                for a in (2 * math.pi * k / 18 for k in range(19))]
        part.grid(rows, lambda i, k: (i / 18 * 3, k / 10 * 1.5), l / (LAGEN + 1) if l else -0.02, 1, False, lambda i: pom)
    # Skelett: ein fester Knochen, dann GLIEDER entlang der Mittellinie
    ad = bpy.data.armatures.new("muetze")
    ao = bpy.data.objects.new("muetze_rig", ad)
    bpy.context.scene.collection.objects.link(ao)
    bpy.context.view_layer.objects.active = ao
    bpy.ops.object.mode_set(mode="EDIT")
    first = 5
    joints = [mid[round(first + (n - 1 - first) * i / GLIEDER)] for i in range(GLIEDER + 1)]
    b0 = ad.edit_bones.new("muetze")
    b0.head, b0.tail = head, joints[0]
    prev = b0
    for i in range(GLIEDER):
        b = ad.edit_bones.new("zipfel_%d" % (i + 1))
        b.head, b.tail, b.parent = joints[i], joints[i + 1], prev
        prev = b
    bpy.ops.object.mode_set(mode="OBJECT")
    o = finish(part, "nikolaus_muetze", mats, ao, group="muetze")
    # Gewichte entlang der Mittellinie
    for g in list(o.vertex_groups):
        o.vertex_groups.remove(g)
    gs = [o.vertex_groups.new(name=nm) for nm in ["muetze"] + ["zipfel_%d" % (i + 1) for i in range(GLIEDER)]]
    for i, p in enumerate(part.v):
        if i >= band_n:
            pos = float(GLIEDER)
        elif i >= shell_n:
            pos = 0.0
        else:
            row = i // (C + 1)
            pos = 0.0 if row < 3 else max(min((row - 2 - first) / (n - 1 - first) * GLIEDER + 0.5, GLIEDER), 0.0)
        a = int(min(pos, GLIEDER - 1e-6))
        w = pos - a
        w = w * w * (3 - 2 * w)
        gs[a].add([i], 1 - w, "REPLACE")
        gs[min(a + 1, GLIEDER)].add([i], w, "ADD")
    print("MÜTZE Punkte", len(part.v), "Flächen", len(part.f), "Länge %.3f" % length)
    return ao, o


# ---------------------------------------------------------------- Zusammenbau

def costume(body):
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    co, inb = bc._mixed_coords(body.data), bc._group_weights(body, "body")
    polys = [p.vertices[:] for p in body.data.polygons if all(inb[i] > 0.5 for i in p.vertices)]
    skin = BVHTree.FromPolygons(co, polys)

    def bone(n):
        return arm.matrix_world @ arm.data.bones[n].head_local
    face = bl._landmarks(body, co, inb)
    cloth, fur = mat_cloth(), mat_fur()
    leather = bc._new_mat("nikolaus_leder", (0.055, 0.05, 0.048), 0.42)
    gold = bc._new_mat("nikolaus_gold", (0.86, 0.66, 0.28), 0.28)
    _bsdf(gold).inputs["Metallic"].default_value = 1.0
    mats = [cloth, fur, leather, gold]
    # Hose: wie die lange Hose, am Knöchel etwas enger, damit der Pelz am Schuh sitzt
    waist, knee, ankle, crotch = bone("pelvis").z + 0.075, bone("calf_l").z - 0.02, bone("foot_l").z + 0.075, bone("thigh_l").z - 0.12
    bc._make_cloth(body, skin, "trousers_long", lambda c: min(waist - c.z, c.z - ankle),
                   lambda c: bc.SHORTS_GAP + 0.024 * ramp(c.z, crotch, knee) + 0.056 * ramp(c.z, knee + 0.02, ankle + 0.16), bc.SHORTS_GAP, 8,   # weit genug für den Schaft der Bindung
                   [cloth], bc.SHORTS_THICK, lambda c: ramp(c.z, waist - 0.04, ankle) ** 1.3)
    hose = bpy.data.objects["trousers_long"]
    bc._lock_to_pelvis(hose, lambda c: bc.PANTS_LOCK * ramp(c.z, bc.PANTS_LOCK_Z[0], bc.PANTS_LOCK_Z[1]))
    for s in "lr":                   # Saum folgt dem Unterschenkel, nicht dem Fuß (im Spiel fällt sonst weg, was am Fuß hängt)
        to = hose.vertex_groups["calf_" + s]
        for nm in ("foot_", "ball_"):
            g = hose.vertex_groups.get(nm + s)
            if g:
                for v in hose.data.vertices:
                    w = next((e.weight for e in v.groups if e.group == g.index), 0.0)
                    if w > 0:
                        to.add([v.index], w, "ADD")
                hose.vertex_groups.remove(g)
    bc.SHIRTS["top_nikolaus"] = JACKE
    bc._make_shirt(body, skin, "top_nikolaus")
    jacke = bpy.data.objects["top_nikolaus"]
    jacke.data.materials[0] = cloth
    axis = Vector((0, 0.01, 0))
    for v in jacke.data.vertices:    # Gürtel zieht die Jacke ein, darunter steht sie etwas ab
        if abs(v.co.x) < 0.22:
            r = Vector((v.co.x, v.co.y - axis.y, 0)).normalized()
            v.co += r * (-TAILLE * math.exp(-((v.co.z - GURT_Z) / 0.036) ** 4) + 0.008 * ramp(v.co.z, GURT_Z - 0.03, bone("pelvis").z - 0.08))
    jacke.data.update()
    bc._bake_ao(co, polys, ["trousers_long", "top_nikolaus"])
    fl = jacke.data.uv_layers["flutter"].data      # der Gürtel hält fest: lose ist nur der Schoß darunter
    for l in jacke.data.loops:
        c = jacke.data.vertices[l.vertex_index].co
        if abs(c.x) < 0.24:
            fl[l.index].uv = (ramp(c.z, GURT_Z - GURT_H, bone("pelvis").z - 0.07), fl[l.index].uv[1])
    # Besatz und Gürtel, mit den Gewichten der Stelle darunter
    cover = Cover(jacke)
    part = Part()
    sl = (bone("hand_l") - bone("lowerarm_l")).normalized()
    for ring in boundary_loops(jacke.data, cover.n):
        c = sum((cover.co[i] for i in ring), Vector()) / len(ring)
        if abs(c.x) > 0.3:
            edge_band(part, cover, ring, 0.023, 0.010, -Vector((sl.x * math.copysign(1, c.x), sl.y, sl.z)), 20.0)
            print("BESATZ Ärmel")
        elif c.z > 1.4:
            edge_band(part, cover, ring, 0.022, 0.011, Vector((0, 0, -1)), 0.0)
            print("BESATZ Kragen")
        else:
            edge_band(part, cover, ring, 0.028, 0.012, Vector((0, 0, 1)), 0.0)
            print("BESATZ Saum")
    z0, z1 = min(cover.co[i].z for i in range(cover.n)), 1.505
    mid, out = [], []
    for i in range(40):
        z = z1 + (z0 + 0.02 - z1) * i / 39
        hit = cover.tree.ray_cast(Vector((0, -1, z)), Vector((0, 1, 0)), 1.2)
        if hit[0]:
            mid.append(Vector((0, hit[0].y, hit[0].z)))
            out.append(Vector((0, hit[1].y, hit[1].z)).normalized())
    mid = smooth(mid, 4, False)
    mid, _l = resample(mid, 0.017, False)
    out = [cover.at(p)[1] for p in mid]
    out = [Vector((0, o.y, o.z)).normalized() for o in smooth(out, 6, False)]
    fur_band(part, mid, out, False, 0.023, 0.010, pinch=lambda p: 1.0 - 0.75 * math.exp(-((p.z - GURT_Z) / 0.028) ** 4))
    belt(part, cover)
    besatz = finish(part, "besatz", mats, arm, cover)
    print("BESATZ Flächen", len(part.f))
    cover_h = Cover(hose)
    ph = Part()
    for ring in boundary_loops(hose.data, cover_h.n):
        c = sum((cover_h.co[i] for i in ring), Vector()) / len(ring)
        if c.z < 0.4:
            edge_band(ph, cover_h, ring, 0.026, 0.011, Vector((0, 0, 1)), 0.0)
    hosenpelz = finish(ph, "hosenpelz", mats, arm, cover_h)
    # Bart: wie beim Steuermann, weiß und kürzer; die Strähnen liegen auf Jacke und Pelz auf
    v, f = list(co), [tuple(p) for p in polys]
    for o in (jacke, besatz):
        b = len(v)
        v += [q.co.copy() for q in o.data.vertices]
        f += [tuple(b + i for i in p.vertices) for p in o.data.polygons]
    bl._beard(co, polys, BVHTree.FromPolygons(v, f), face, arm, (0.88, 0.87, 0.85), (0.97, 0.96, 0.94), BART)
    bart = bpy.data.objects["leute_bart"]
    bart.name = "bart_nikolaus"
    bart.data.materials[0].name = "nikolaus_bart"
    bart = join(bart, hair(co, polys, skin, face, arm, bart.data.materials[0]))
    # die Farbe liegt nur auf der Jacke und Hose: vor dem Verbinden auch dem Besatz geben
    for o in (besatz, hosenpelz):
        a = o.data.color_attributes.new("ao", "FLOAT_COLOR", "POINT")
        for d in a.data:
            d.color = (1, 1, 1, 1)
    join(jacke, besatz)
    join(hose, hosenpelz)
    hose.name = "trousers_nikolaus"
    rig, _m = hat(co, inb, arm, face, mats)
    return arm, jacke, hose, bart, rig


def preview_scene(body, arm, rig):
    """Zum Ansehen: Haut unter dem Kostüm aus, Mütze folgt dem Kopf, Licht, Kamera, Collection Nikolaus."""
    co, inb = bc._mixed_coords(body.data), bc._group_weights(body, "body")
    el = arm.data.bones["hand_l"].head_local
    hide = [i for i, c in enumerate(co) if inb[i] > 0.5 and 0.17 < c.z < 1.535 and abs(c.x) < 0.50 and not (abs(c.x) > 0.3 and (c - el).length < 0.055)]
    body.vertex_groups.new(name="hide_clothes").add(hide, 1.0, "REPLACE")
    m = body.modifiers.new("Hide clothes", "MASK")
    m.vertex_group, m.invert_vertex_group = "hide_clothes", True
    for o in bpy.data.objects:
        if o.type == "MESH":
            for md in list(o.modifiers):
                if md.type == "SUBSURF":
                    o.modifiers.remove(md)
        if "short02" in o.name:
            o.hide_render = True
            o.hide_set(True)
    c = rig.constraints.new("CHILD_OF")
    c.target, c.subtarget = arm, "head"
    c.inverse_matrix = (arm.matrix_world @ arm.data.bones["head"].matrix_local).inverted()
    w = bpy.data.worlds.new("Vorschau")
    bpy.context.scene.world = w
    w.use_nodes = True
    next(n for n in w.node_tree.nodes if n.type == "BACKGROUND").inputs[0].default_value = (0.52, 0.58, 0.66, 1)
    for name, rot, e in (("Sonne", (50, 0, 35), 3.0), ("Gegenlicht", (60, 0, 205), 1.2)):
        d = bpy.data.lights.new(name, "SUN")
        d.energy, d.angle = e, 0.1
        o = bpy.data.objects.new(name, d)
        o.rotation_euler = [math.radians(a) for a in rot]
        bpy.context.scene.collection.objects.link(o)
    cd = bpy.data.cameras.new("Kamera")
    cam = bpy.data.objects.new("Kamera", cd)
    bpy.context.scene.collection.objects.link(cam)
    cam.location, cam.rotation_euler = (0.9, -3.4, 1.25), (math.radians(86.5), 0, math.radians(14.8))
    cd.lens = 50
    bpy.context.scene.camera = cam


def poses(arm):
    """Zeitleiste zum Prüfen: Bild 1 Stand, 30 Hocke, 60 Raley, 90 Stand."""
    def turn(b, axis, deg):          # um eine Achse der Welt
        pb = arm.pose.bones[b]
        bpy.context.view_layer.update()
        m = pb.matrix.copy()
        p = m.translation.copy()
        pb.matrix = Matrix.Translation(p) @ Matrix.Rotation(math.radians(deg), 4, axis) @ Matrix.Translation(-p) @ m
    stand = ()
    hocke = (("thigh", "X", -95), ("calf", "X", 115), ("spine_01", "X", 22), ("spine_02", "X", 12), ("neck_01", "X", -20), ("upperarm", "X", -60))
    raley = (("spine_01", "X", -18), ("spine_02", "X", -14), ("neck_01", "X", 10), ("thigh", "X", 25), ("calf", "X", 70), ("upperarm", "Y", -110))
    for frame, pose in ((1, stand), (30, hocke), (60, raley), (90, stand)):
        for pb in arm.pose.bones:
            pb.matrix_basis = Matrix()
        for b, axis, deg in pose:
            for s in ("",) if b in arm.pose.bones else ("_l", "_r"):
                turn(b + s, axis, -deg if s == "_r" and axis == "Y" else deg)
        bpy.context.view_layer.update()
        for pb in arm.pose.bones:
            pb.rotation_mode = "QUATERNION"
            pb.keyframe_insert("rotation_quaternion", frame=frame)
    bpy.context.scene.frame_end = 90
    bpy.context.scene.frame_set(1)


def export(path, objs):
    for o in bpy.context.scene.objects:
        o.hide_set(False)
        o.select_set(o in objs)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True, export_animations=False, export_skins=True,
                              export_yup=True, export_vertex_color="ACTIVE", export_image_format="AUTO")
    print("EXPORTED", path, os.path.getsize(path) // 1024, "KB")


if __name__ == "__main__":
    mode, target = sys.argv[sys.argv.index("--") + 1:][:2]
    human = body_figure()
    rig_, jacke_, hose_, bart_, muetze_ = costume(human)
    for ob in (jacke_, hose_, bart_, muetze_.children[0]):
        ob.data.calc_loop_triangles()
        print("NETZ", ob.name, "Punkte", len(ob.data.vertices), "Dreiecke", len(ob.data.loop_triangles))
    if mode == "blend":
        preview_scene(human, rig_, muetze_)
        poses(rig_)
        rig_.hide_set(True)
        muetze_.hide_set(True)
        for scr in bpy.data.screens:
            for ar in scr.areas:
                if ar.type == "VIEW_3D":
                    ar.spaces[0].shading.type = "MATERIAL"
                    ar.spaces[0].shading.use_scene_lights = ar.spaces[0].shading.use_scene_world = True
                    ar.spaces[0].overlay.show_overlays = False
                    ar.spaces[0].region_3d.view_perspective = "CAMERA"
        bpy.ops.file.pack_all()
        bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(target))
    else:
        im = next(i for i in bpy.data.images if i.name.startswith("nikolaus_pelz"))       # Pelz zeichnet im Spiel ein eigener Shader
        im.filepath_raw = os.path.abspath(target.replace(".glb", "_pelz.png"))
        im.save()
        for nt in (bpy.data.materials["nikolaus_pelz"].node_tree, bpy.data.materials["nikolaus_stoff"].node_tree):
            for lk in [k for k in nt.links if k.to_node.type == "BSDF_PRINCIPLED"]:
                nt.links.remove(lk)
        export(target, (rig_, jacke_, hose_, bart_))
        export(target.replace(".glb", "_muetze.glb"), (muetze_, muetze_.children[0]))
