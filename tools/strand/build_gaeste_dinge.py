# Sachen der Badegäste am Strand (scripts/npcs/beach_guests.gd): Hund, Kinderwagen, Sonnenschirm, Kühlbox, Buch, Handy, Hüte …
# Je Ding ein Netz mit Farbe je Eckpunkt (ein Material für alle), Ursprung am Boden bzw. da, wo die Hand greift.
#
# Aufruf (Projektordner): blender -b --factory-startup --python tools/strand/build_gaeste_dinge.py -- assets/characters/gaeste_dinge.glb
# Vorne = -Y (im Spiel +Z). Farben sRGB; Weiß (1,1,1) färbt das Spiel ein (Hüte, Schirmtuch, Tasche, Ball).
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kappe
import kappe_klassisch

V = Vector
bpy.ops.wm.read_factory_settings(use_empty=True)
MAT = bpy.data.materials.new("gast_ding")
MAT.use_nodes = True
WEISS, DUNKEL, METALL, HOLZ = (1, 1, 1), (.07, .07, .08), (.62, .64, .67), (.62, .45, .28)


class Ding:
    """Sammelt Teile zu einem Netz mit Punktfarben."""

    def __init__(self, name):
        self.name, self.v, self.f, self.c = name, [], [], []

    def add(self, bm, col, m=None):
        if m is not None:
            bm.transform(m)
        bm.normal_update()
        b = len(self.v)
        bm.verts.index_update()
        for v in bm.verts:
            self.v.append(v.co.copy())
            self.c.append(col(v.co) if callable(col) else col)
        self.f += [([b + v.index for v in f.verts], f.smooth) for f in bm.faces]
        bm.free()
        return self

    def box(self, size, at, col, rot=(0, 0, 0), bevel=.006):
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1)
        bmesh.ops.scale(bm, verts=bm.verts, vec=size)
        if bevel:
            bmesh.ops.bevel(bm, geom=bm.edges[:], offset=min(bevel, min(size) * .45), segments=2, affect="EDGES", profile=.6)
        from mathutils import Euler
        return self.add(bm, col, Matrix.Translation(at) @ Euler(rot).to_matrix().to_4x4())

    def kugel(self, r, at, col, scale=(1, 1, 1), rot=(0, 0, 0), seg=16):
        from mathutils import Euler
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=max(seg * 2 // 3, 6), radius=r)
        for f in bm.faces:
            f.smooth = True
        return self.add(bm, col, Matrix.Translation(at) @ Euler(rot).to_matrix().to_4x4() @ Matrix.Diagonal((*scale, 1)))

    def dreh(self, prof, at, col, seg=20, rot=(0, 0, 0)):
        """Drehkörper: prof = [(Radius, Höhe), …]"""
        from mathutils import Euler
        bm = bmesh.new()
        rings = [[bm.verts.new((r * math.cos(a / seg * math.tau), r * math.sin(a / seg * math.tau), z)) for a in range(seg)] for r, z in prof]
        for a, b in zip(rings, rings[1:]):
            for i in range(seg):
                bm.faces.new((a[i], a[(i + 1) % seg], b[(i + 1) % seg], b[i])).smooth = True
        for ring, up in ((rings[0], False), (rings[-1], True)):
            if (ring[0].co - ring[seg // 2].co).length > .004:
                bm.faces.new(ring if up else ring[::-1])
        return self.add(bm, col, Matrix.Translation(at) @ Euler(rot).to_matrix().to_4x4())

    def rohr(self, pts, r, col, seg=8):
        pts = [V(p) for p in pts]
        bm = bmesh.new()
        rings = []
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            s = d.cross(V((0, 0, 1)) if abs(d.z) < .9 else V((0, 1, 0))).normalized()
            u = s.cross(d)
            rr = r[i] if isinstance(r, (list, tuple)) else r
            rings.append([bm.verts.new(p + (s * math.cos(a / seg * math.tau) + u * math.sin(a / seg * math.tau)) * rr) for a in range(seg)])
        for a, b in zip(rings, rings[1:]):
            for i in range(seg):
                bm.faces.new((a[i], a[(i + 1) % seg], b[(i + 1) % seg], b[i])).smooth = True
        bm.faces.new(rings[0][::-1])
        bm.faces.new(rings[-1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return self.add(bm, col)

    def meta(self, balls, col, res=.014):
        """Weiche Körper aus Metabällen: [(Ort, Radius)], verschmolzen und geglättet."""
        mb = bpy.data.metaballs.new("m")
        mb.resolution = res
        mb.threshold = .35
        for p, r in balls:
            e = mb.elements.new()
            e.co, e.radius = p, r * 1.45
        o = bpy.data.objects.new("m", mb)
        bpy.context.scene.collection.objects.link(o)
        bpy.context.view_layer.update()
        me = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
        bm = bmesh.new()
        bm.from_mesh(me)
        bpy.data.objects.remove(o)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.002)
        for _ in range(2):
            bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        for f in bm.faces:
            f.smooth = True
        return self.add(bm, col)

    def fertig(self):
        me = bpy.data.meshes.new(self.name)
        me.from_pydata(self.v, [], [f for f, _ in self.f])
        me.polygons.foreach_set("use_smooth", [s for _, s in self.f])
        a = me.color_attributes.new("Col", "BYTE_COLOR", "POINT")
        for i, c in enumerate(self.c):
            a.data[i].color_srgb = (*c, 1)
        me.color_attributes.active_color = a
        me.materials.append(MAT)
        me.validate()
        bpy.context.scene.collection.objects.link(bpy.data.objects.new(self.name, me))
        print("DING", self.name, len(me.polygons))


def kette(*pr, n=5):
    """Metaball-Kette durch (x, y, z, r)."""
    out = []
    for a, b in zip(pr, pr[1:]):
        for i in range(n):
            t = i / n
            out.append((tuple(a[k] + (b[k] - a[k]) * t for k in range(3)), a[3] + (b[3] - a[3]) * t))
    return out + [(pr[-1][:3], pr[-1][3])]


# ------------------------------------------------ Hund: sitzt, Schulterhöhe ca. 50 cm. Kopf und Schwanz eigene Netze (bewegen sich).
FELL, BLESSE, SATTEL = (.63, .40, .20), (.90, .86, .79), (.16, .12, .10)


def fell(c):
    n = math.sin(c.x * 31 + c.z * 17) * math.sin(c.y * 27 + c.z * 11) * .02
    if c.z < .10 or (c.y < -.13 and abs(c.x) < .05 + n and c.z < .47):
        return BLESSE
    if c.y > -.02 + n and c.z > .30 - c.y * .35 + n:
        return SATTEL
    return FELL


d = Ding("hund")
rumpf = kette((0, .19, .13, .115), (0, .12, .22, .125), (0, .02, .34, .115), (0, -.07, .43, .10), (0, -.10, .52, .072), n=6)
for s in (1, -1):
    rumpf += kette((s * .07, -.09, .38, .055), (s * .075, -.10, .22, .036), (s * .075, -.11, .06, .028), (s * .075, -.145, .024, .032), n=6)
    rumpf += kette((s * .09, .15, .15, .085), (s * .125, .02, .16, .055), n=4) + kette((s * .125, .02, .14, .04), (s * .12, .10, .04, .03), (s * .125, -.03, .026, .032), n=5)
d.meta(rumpf, fell)
d.rohr([(math.sin(a) * .078, -.10 - math.cos(a) * .078, .475 + .02 * math.cos(a)) for a in [i / 20 * math.tau for i in range(21)]], .009, (.75, .12, .10))
d.fertig()


def kopffell(c):
    if abs(c.x) < .016 + max(0, -c.y - .09) * .35 or c.z < -.035:
        return BLESSE
    return FELL


d = Ding("hund_kopf")        # Ursprung = Genick
d.meta(kette((0, .01, .0, .068), (0, -.05, .035, .078), n=3) + kette((0, -.07, .02, .06), (0, -.13, -.002, .042), (0, -.185, -.008, .034), n=5), kopffell, .011)
for s in (1, -1):
    d.kugel(.05, (s * .078, -.035, .01), (.33, .19, .10), (.32, .75, 1.35), (.12, s * -.22, 0))
    d.kugel(.0115, (s * .034, -.115, .046), (.05, .03, .02), seg=10)
d.kugel(.017, (0, -.222, .004), (.04, .04, .04), (1.15, .8, .8), seg=10)
d.box((.026, .05, .006), (0, -.195, -.045), (.85, .42, .42), (.35, 0, 0))
d.fertig()
Ding("hund_schwanz").rohr([(0, 0, 0), (0, .08, .01), (0, .16, .04), (0, .23, .09), (0, .27, .15)], [.028, .026, .023, .018, .006], lambda c: BLESSE if c.y > .22 else SATTEL).fertig()

# ------------------------------------------------ Kinderwagen: fährt nach vorne (-Y), Griff hinten bei y .50, z 1.02; Kind sitzt auf (0, .06, .47)
d = Ding("kinderwagen")
STOFF, STOFF2 = (.18, .30, .34), (.80, .76, .68)
for s in (1, -1):
    for y, r in ((-.42, .10), (.30, .145)):
        d.dreh([(r - .03, -.02), (r, -.018), (r, .018), (r - .03, .02)], (s * .27, y, r), DUNKEL, 24, (0, math.pi / 2, 0))
        d.dreh([(.012, -.026), (r - .028, -.012), (r - .028, .012), (.012, .026)], (s * .27, y, r), METALL, 24, (0, math.pi / 2, 0))
    d.rohr([(s * .24, -.42, .11), (s * .24, -.36, .22), (s * .24, .05, .42), (s * .24, .38, .86), (s * .235, .50, 1.02)], .012, METALL)
    d.rohr([(s * .24, .30, .15), (s * .24, .22, .33), (s * .24, .02, .40)], .012, METALL)
d.rohr([(-.27, .30, .145), (.27, .30, .145)], .01, METALL).rohr([(-.27, -.42, .10), (.27, -.42, .10)], .01, METALL)
d.rohr([(-.24, .50, 1.02), (.24, .50, 1.02)], .017, DUNKEL)
d.box((.40, .34, .05), (0, 0, .43), STOFF, bevel=.02).box((.40, .05, .48), (0, .22, .66), STOFF, (-.28, 0, 0), .02)
d.box((.34, .28, .02), (0, -.01, .462), STOFF2, bevel=.008).box((.40, .035, .26), (0, -.22, .32), STOFF, (-.35, 0, 0), .012)
d.box((.40, .13, .025), (0, -.31, .20), DUNKEL)
for s in (1, -1):
    d.box((.03, .36, .16), (s * .205, .02, .52), STOFF, bevel=.012)
d.rohr([(-.205, -.13, .60), (-.12, -.22, .62), (.12, -.22, .62), (.205, -.13, .60)], .014, DUNKEL)
d.box((.42, .40, .16), (0, .12, .25), (.12, .13, .14), bevel=.03)                                   # Korb
bm = bmesh.new()                                                                                    # Verdeck
N, M = 14, 12
g = [[bm.verts.new((-.235 + .47 * i / N, .29 - math.cos(math.radians(-62 + 150 * j / M)) * .02 + (.30 * -math.sin(math.radians(-10 + 105 * j / M))),
                    .80 + .29 * math.cos(math.radians(-10 + 105 * j / M)) * (1 - .10 * (2 * i / N - 1) ** 4))) for j in range(M + 1)] for i in range(N + 1)]
for i in range(N):
    for j in range(M):
        bm.faces.new((g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1])).smooth = True
for i in (0, N):
    m = bm.verts.new((g[i][0].co.x, .27, .80))
    for j in range(M):
        bm.faces.new((g[i][j], g[i][j + 1], m))
bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=.008)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
d.add(bm, STOFF)
d.fertig()

# ------------------------------------------------ Sonnenschirm: Stock starr, Tuch extra (Wind: gast_schirm.gdshader). Tuch: Ursprung = Spitze
Ding("schirm_stock").rohr([(0, 0, -.15), (0, 0, 2.02)], .018, (.90, .90, .88)).kugel(.028, (0, 0, 2.05), (.9, .9, .88), seg=10).fertig()
d = Ding("schirm_tuch")
bm = bmesh.new()
RI, SEG = 10, 48
verts = []
for k in range(RI + 1):
    t = k / RI
    row = []
    for a in range(SEG):
        w = a / SEG * math.tau
        rib = abs(math.sin(w * 4))                    # 8 Bahnen, zwischen den Streben eingezogen
        r = 1.05 * t * (1 - .035 * rib * t)
        row.append(bm.verts.new((r * math.cos(w), r * math.sin(w), -.40 * t ** 1.45 - .02 * rib * t)))
    verts.append(row)
low = [bm.verts.new(v.co + V((0, 0, -.11))) for v in verts[-1]]
verts.append(low)
for a, b in zip(verts, verts[1:]):
    for i in range(SEG):
        f = [a[i], a[(i + 1) % SEG], b[(i + 1) % SEG], b[i]]
        if a is verts[0]:
            f = [a[0], b[(i + 1) % SEG], b[i]] if False else f
        bm.faces.new(f[::-1]).smooth = True
bmesh.ops.remove_doubles(bm, verts=verts[0], dist=.001)
# Bahnen abwechselnd: getrennte Punkte, damit die Farbgrenze scharf ist
for e in list(bm.edges):
    pass
rgb = {}
half = bmesh.new()
for f in bm.faces:
    c = f.calc_center_median()
    bahn = int(((math.atan2(c.y, c.x) + math.tau) % math.tau) / math.tau * 8) % 2
    vs = [half.verts.new(v.co) for v in f.verts]
    for v in vs:
        rgb[tuple(round(q, 6) for q in v.co) + (bahn,)] = 1
    nf = half.faces.new(vs)
    nf.smooth = True
    nf.material_index = bahn
for bahn in (0, 1):
    q = half.copy()
    bmesh.ops.delete(q, geom=[f for f in q.faces if f.material_index != bahn], context="FACES")
    bmesh.ops.remove_doubles(q, verts=q.verts, dist=.0005)
    d.add(q, WEISS if bahn else (.0, .0, .0))         # Schwarz = zweite Farbe, setzt das Spiel
half.free()
bm.free()
d.fertig()

# ------------------------------------------------ Kleinkram
d = Ding("kuehlbox")
d.box((.44, .30, .27), (0, 0, .135), (.13, .33, .58), bevel=.02).box((.46, .32, .07), (0, 0, .305), (.92, .92, .90), bevel=.02)
d.rohr([(-.235, 0, .24), (-.235, 0, .385), (.235, 0, .385), (.235, 0, .24)], .011, (.92, .92, .90)).fertig()
d = Ding("tasche")
d.meta([((x * .06, 0, z * .055 + .05), .075) for x in range(-3, 4) for z in range(5)], lambda c: WEISS if int(c.z * 100 // 5) % 2 == 0 else (.88, .82, .70), .02)
for s in (1, -1):
    d.rohr([(-.10, s * .05, .27)] + [(-.10 * math.cos(a), s * .06, .29 + .15 * math.sin(a)) for a in [i / 8 * math.pi for i in range(9)]] + [(.10, s * .05, .27)], .008, HOLZ)
d.fertig()
# In der Hand: Ursprung = Griffmitte, Z = oben
Ding("flasche").dreh([(.030, -.09), (.033, -.085), (.033, .05), (.013, .10), (.013, .13), (.0, .131)], (0, 0, 0), lambda c: (.90, .88, .80) if -.05 < c.z < .03 else (.20, .38, .24), 14).fertig()
Ding("dose").dreh([(.026, -.06), (.032, -.053), (.032, .05), (.027, .06), (.0, .058)], (0, 0, 0), lambda c: METALL if c.z > .052 or c.z < -.055 else ((.93, .93, .90) if -.012 < c.z < .02 else (.80, .22, .16)), 14).fertig()
d = Ding("becher")
d.dreh([(.028, -.055), (.030, -.05), (.040, .055), (.036, .056), (.034, .045), (.0, .044)], (0, 0, 0), lambda c: (.95, .62, .16) if c.length_squared < .0032 and c.z < .05 and c.z > .04 else (.93, .94, .93), 16)
d.rohr([(.0, 0, .04), (.018, 0, .13)], .003, (.85, .25, .25), 6).fertig()
d = Ding("buch")             # aufgeschlagen, Rücken unten; liest man von +Y aus (Seiten zeigen nach +Y)
for s in (1, -1):
    d.box((.125, .008, .19), (s * .062, .012, 0), WEISS, (0, 0, s * .16), .002).box((.118, .012, .18), (s * .060, .021, 0), (.95, .93, .86), (0, 0, s * .16), .002)
    for i in range(9):
        d.box((.090, .0006, .004), (s * .060, .0283 + .0008 * 0, .072 - i * .017), (.45, .44, .42), (0, 0, s * .16), 0)
d.fertig()
d = Ding("handy")            # Bildschirm zeigt nach +Y
d.box((.072, .008, .148), (0, 0, 0), DUNKEL, bevel=.003).box((.064, .0012, .136), (0, .0043, 0), (.55, .72, .86), bevel=0).fertig()
d = Ding("brot")
d.box((.10, .045, .014), (0, 0, .018), (.80, .60, .36), bevel=.006).box((.104, .049, .006), (0, 0, .008), (.42, .62, .22), bevel=.002)
d.box((.10, .047, .008), (0, 0, .001), (.90, .52, .44), bevel=.002).box((.10, .045, .014), (0, 0, -.010), (.80, .60, .36), bevel=.006).fertig()
d = Ding("eis")
d.dreh([(.004, -.07), (.026, .03), (.028, .034)], (0, 0, 0), (.80, .56, .30), 12).kugel(.030, (0, 0, .05), (.95, .72, .74), seg=12).kugel(.025, (.004, 0, .085), (.96, .92, .80), seg=12).fertig()
d = Ding("pommes")           # Schale auf dem Tisch
d.box((.17, .11, .03), (0, 0, .016), (.93, .92, .88), bevel=.008)
for i in range(26):
    a = i * 2.4
    d.box((.008, .062, .008), (math.sin(a) * .045 * (i % 5) / 4, math.cos(a) * .025, .036 + .003 * (i % 6)), (.93, .73, .30), (.3 * math.sin(i), 0, a), .001)
d.fertig()
d = Ding("eimer")
d.dreh([(.065, 0), (.068, .004), (.088, .15), (.093, .152), (.086, .15), (.066, .01), (0, .01)], (0, 0, 0), WEISS, 18)
d.rohr([(.09 * math.cos(a), .02, .15 + .09 * math.sin(a)) for a in [i / 10 * math.pi for i in range(11)]], .004, (.95, .85, .2), 6).fertig()
Ding("schaufel").rohr([(0, 0, -.02), (0, 0, .13)], .010, (.95, .45, .12)).box((.075, .012, .10), (0, 0, -.07), (.95, .45, .12), bevel=.005).fertig()
d = Ding("sandburg")
SAND = lambda c: tuple(k * (.93 + .07 * math.sin(c.x * 90) * math.sin(c.y * 80 + c.z * 60)) for k in (.965, .875, .725))   # wie Terrain.SAND_COLOR, feuchter Sand kaum dunkler
d.dreh([(.40, -.02), (.34, .05), (.27, .10), (.24, .11), (0, .11)], (0, 0, 0), SAND, 26)
for x, y, h, r in ((0, 0, .20, .085), (.17, .10, .13, .06), (-.16, .11, .14, .06), (.14, -.15, .12, .06), (-.15, -.13, .13, .06)):
    d.dreh([(r * 1.15, 0), (r, h), (0, h)], (x, y, .10), SAND, 14)
    for i in range(6):
        d.box((r * .42, r * .3, r * .35), (x + math.cos(i / 6 * math.tau) * r * .82, y + math.sin(i / 6 * math.tau) * r * .82, .10 + h + r * .15), SAND, (0, 0, i / 6 * math.tau), .003)
d.rohr([(0, 0, .30), (0, 0, .46)], .004, HOLZ, 6).box((.09, .003, .055), (.047, 0, .43), (.85, .20, .16), bevel=0).fertig()
Ding("ball").kugel(.15, (0, 0, .15), lambda c: WEISS if int((math.atan2(c.y, c.x) + math.pi) / math.tau * 6 - .001) % 2 else (.95, .95, .93), seg=36).fertig()
Ding("schuhe").box((.09, .25, .018), (-.08, 0, .012), WEISS, (0, 0, .15), .008).box((.09, .25, .018), (.08, .03, .012), WEISS, (0, 0, -.1), .008) \
    .rohr([(-.115, -.0, .02), (-.08, -.04, .05), (-.045, -.0, .02)], .006, DUNKEL, 6).rohr([(.045, .03, .02), (.08, -.01, .05), (.115, .03, .02)], .006, DUNKEL, 6).fertig()

# ------------------------------------------------ Am Kopf: Ursprung = Mitte zwischen den Augen, Scheitel bei z = .115 (das Spiel passt die Größe an)
KOPF_Y = .088                # so weit liegt die Kopfmitte hinter den Augen
prof = [(.0, .142), (.045, .139), (.078, .124), (.096, .095), (.103, .055), (.105, .035)]
d = Ding("sonnenhut")
for q in (prof, [(p[0] - .003, p[1] - .003) for p in prof][::1]):
    pass
bm = bmesh.new()
rings = [[bm.verts.new((r * .88 * math.cos(a), r * 1.08 * math.sin(a) + KOPF_Y, z + (.012 * math.sin(a * 2 + 1) + .006 * math.sin(a * 5)) * w)) for a in [i / 32 * math.tau for i in range(32)]]
         for r, z, w in [(max(p[0], .001), p[1], 0) for p in prof] + [(.135, .030, .4), (.170, .018, .8), (.205, .002, 1.2)]]
for a, b in zip(rings, rings[1:]):
    for i in range(32):
        bm.faces.new((a[(i + 1) % 32], a[i], b[i], b[(i + 1) % 32])).smooth = True
d.add(bm, lambda c: (.25, .20, .16) if .036 < c.z < .06 and math.hypot(c.x / .88, (c.y - KOPF_Y) / 1.08) < .106 else WEISS)
d.fertig()
# Kappe: Cord mit eigenen Bildern (kappe.py), Weiß färbt das Spiel ein; innen dunkler
me = kappe.netz("kappe", dict(stoff=WEISS, rand=(.42, .41, .39), unten=WEISS, metall=METALL, bunt=WEISS), m=Matrix.Translation((0, KOPF_Y, .009)) @ Matrix.Diagonal((1.02, 1.03, 1.27, 1)))
me.materials.append(kappe.material("gast_kappe"))
bpy.context.scene.collection.objects.link(bpy.data.objects.new("kappe", me))
print("DING kappe", len(me.polygons))
# Klassische Kappe: Weiß färbt das Spiel ein, der Aufnäher (Farbe knapp unter Weiß) behält sein Bild; anderes Logo = UV verschieben (kappe_klassisch.py)
me = kappe_klassisch.netz("kappe_klassisch", dict(stoff=WEISS, rand=(.42, .41, .39), unten=WEISS, metall=METALL, bunt=(.90, .90, .90)), 0, Matrix.Translation((0, KOPF_Y, .009)) @ Matrix.Diagonal((1.02, 1.03, 1.14, 1)))
me.materials.append(kappe_klassisch.material("gast_kappe_klassisch"))
bpy.context.scene.collection.objects.link(bpy.data.objects.new("kappe_klassisch", me))
print("DING kappe_klassisch", len(me.polygons))
d = Ding("sonnenbrille")
for s in (1, -1):
    bm = bmesh.new()
    n = 18
    c = bm.verts.new((s * .032, -.031, -.002))
    ring = [bm.verts.new((s * .032 + .025 * math.copysign(abs(math.cos(a)) ** .7, math.cos(a)), -.029 + abs(s * .032 + .025 * math.cos(a)) ** 2 * 2.2, -.002 + .020 * math.copysign(abs(math.sin(a)) ** .8, math.sin(a)))) for a in [i / n * math.tau for i in range(n)]]
    for i in range(n):
        bm.faces.new((c, ring[(i + 1) % n], ring[i]))
    pts = [v.co.copy() for v in ring]
    d.add(bm, (.05, .05, .06)).rohr(pts + [pts[0]], .0022, (.10, .08, .07), 6)
    d.rohr([(s * .057, -.021, .004), (s * .068, 0, .006), (s * .074, .085, .002)], .0026, (.10, .08, .07), 6)
d.rohr([(-.008, -.030, .003), (0, -.031, .005), (.008, -.030, .003)], .0025, (.10, .08, .07), 6).fertig()

# ------------------------------------------------ Aus der Shop-Küche (Fotos des Nutzers, ohne Marken): bringt Ava (scripts/npcs/ava_service.gd)
# Pizza und Flammkuchen liegen in Vierteln vor (_1 … _4), damit der Rest nach und nach verschwindet. Ursprung = Mitte, unten.
import random


def rausch(x, y, s):
    return (math.sin(x * 61 + s) * math.sin(y * 53 + s * 2.1) + math.sin(x * 127 - y * 41 + s * 3) * .6 + math.sin(y * 149 + x * 83 + s) * .4) / 2


def fladen(name, r0, hoehe, farbe, belag):
    """Runder Teig, in Achtel geschnitten; vier Dinge zu je zwei Stücken. hoehe/farbe(x, y, t) mit t = 0 Mitte … 1 Rand."""
    RI, SE = 22, 26
    for q in range(4):
        d = Ding("%s_%d" % (name, q + 1))
        for st in range(2):
            a0 = (q * 2 + st) * math.pi / 4
            spalt = .0022
            bm = bmesh.new()
            g = []
            for i in range(RI + 1):
                t = i / RI
                row = []
                for j in range(SE + 1):
                    a = a0 + math.pi / 4 * j / SE
                    r = r0 * t * (1 + .018 * math.sin(a * 5 + 1) + .010 * math.sin(a * 13))
                    x, y = r * math.cos(a) + spalt * math.cos(a0 + math.pi / 8) * 2.6, r * math.sin(a) + spalt * math.sin(a0 + math.pi / 8) * 2.6
                    row.append(bm.verts.new((x, y, hoehe(x, y, t) * (.35 if t == 1 else 1))))
                g.append(row)
            for i in range(RI):
                for j in range(SE):
                    bm.faces.new((g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1])).smooth = True
            rand = [g[i][0] for i in range(RI + 1)] + g[RI][1:] + [g[i][SE] for i in range(RI - 1, 0, -1)]
            low = [bm.verts.new((v.co.x, v.co.y, .001)) for v in rand]
            n = len(rand)
            for i in range(n):
                bm.faces.new((rand[i], low[i], low[(i + 1) % n], rand[(i + 1) % n]))
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.00005)
            d.add(bm, lambda c: farbe(c.x, c.y, min(math.hypot(c.x, c.y) / r0, 1)) if c.z > .003 else (.80, .62, .38))
        belag(d, q)
        d.fertig()


def flamm_h(x, y, t):
    return .007 + .0018 * rausch(x, y, 1) + (.004 * max(0, (t - .90) / .1))


def flamm_f(x, y, t):
    n = rausch(x * 1.6, y * 1.6, 4)
    if t > .93 + .02 * n:
        return (.86 - .22 * max(n, 0), .64 - .24 * max(n, 0), .36 - .18 * max(n, 0))
    k = max(0, n - .35) * .5
    return (.95 - k * .10, .925 - k * .25, .84 - k * .5)


def flamm_belag(d, q):
    """Feta-Würfel, gelbgrüne Peperoni-Ringe, Kräuter, Chiliflocken"""
    z = random.Random(40 + q)

    def ort(rmax=.142):
        a, r = q * math.pi / 2 + z.uniform(.05, math.pi / 2 - .05), rmax * math.sqrt(z.uniform(.02, 1))
        return r * math.cos(a), r * math.sin(a)
    for _ in range(26):
        x, y = ort()
        s = z.uniform(.006, .0105)
        d.box((s, s * z.uniform(.8, 1.2), s * .8), (x, y, .0095 + s * .25), (.96, .945, .89), (z.uniform(-.3, .3), z.uniform(-.3, .3), z.uniform(0, 3)), 0)
    for _ in range(7):
        x, y = ort(.13)
        r, a0, ti = z.uniform(.007, .011), z.uniform(0, 6), z.uniform(-.35, .35)
        gelb = z.choice([(.66, .62, .14), (.58, .58, .12), (.78, .60, .12)])
        d.rohr([(x + math.cos(a) * r, y + math.sin(a) * r * .8, .0125 + ti * math.cos(a) * r) for a in [a0 + i / 10 * math.tau for i in range(11)]], .0021, gelb, 5)
    for _ in range(80):
        x, y = ort(.148)
        d.box((.0032, .0016, .0008), (x, y, .0094), z.choice([(.20, .28, .10), (.28, .34, .14), (.16, .22, .09)]), (0, 0, z.uniform(0, 3)), 0)
    for _ in range(12):
        x, y = ort()
        d.box((.003, .0026, .0012), (x, y, .0098), (.70, .13, .07), (0, 0, z.uniform(0, 3)), 0)


fladen("flammkuchen", .158, flamm_h, flamm_f, flamm_belag)


def pizza_h(x, y, t):
    blase = max(0, rausch(x * .8, y * .8, 7)) * .006
    return .012 + .0025 * rausch(x, y, 2) + blase + .008 * math.exp(-((t - .95) / .05) ** 2)


def pizza_f(x, y, t):
    n, m, b = rausch(x * .9, y * .9, 5), rausch(x * 1.9, y * 1.9, 9), rausch(x * .8, y * .8, 7)
    if t > .90 + .02 * m:
        k = max(0, m) * .5
        return (.90 - k * .3, .74 - k * .5, .50 - k * .5)
    kaese = min(max((n + m * .5 + .25) * 2.2, 0), 1)
    tomate, hell = (.70, .20, .09), (.93, .82, .58)
    c = [tomate[i] + (hell[i] - tomate[i]) * kaese for i in range(3)]
    k = min(max(b - .45, 0) * 2.2, .75)              # gebräunte Blasen
    return tuple(c[i] + ((.42, .20, .09)[i] - c[i]) * k for i in range(3))


def pizza_belag(d, q):
    z = random.Random(80 + q)
    for _ in range(22):
        a, r = q * math.pi / 2 + z.uniform(.05, math.pi / 2 - .05), .135 * math.sqrt(z.uniform(.02, 1))
        x, y = r * math.cos(a), r * math.sin(a)
        d.box((.0035, .002, .001), (x, y, pizza_h(x, y, r / .158) + .0004), (.24, .30, .12), (0, 0, z.uniform(0, 3)), 0)


fladen("pizza", .158, pizza_h, pizza_f, pizza_belag)

# Rechteckiges Servierbrett aus hellem Sperrholz (Vorlage vom Nutzer): runde Ecken, geschwungener Übergang zum Griff mit Loch;
# Griff zeigt nach -Y = vorne, darauf ein Blatt weißes Backpapier
def brett_umriss():
    h = [(0, .215)]
    h += [(.135 + .045 * math.sin(k), .170 + .045 * math.cos(k)) for k in [math.pi / 2 * i / 8 for i in range(9)]]
    h += [(.140 + .040 * math.cos(k), -.130 - .040 * math.sin(k)) for k in [math.pi / 2 * i / 8 for i in range(8)]]
    p = [Vector(q) for q in [(.140, -.170), (.060, -.172), (.026, -.190), (.021, -.250)]]        # Schulter schwingt in den Griff
    h += [tuple(p[0] * (1 - k) ** 3 + p[1] * 3 * k * (1 - k) ** 2 + p[2] * 3 * k * k * (1 - k) + p[3] * k ** 3) for k in [i / 10 for i in range(11)]]
    h += [(.026, -.325), (.0255, -.342), (.018, -.352), (0, -.354)]
    return h + [(-x, y) for x, y in h[-2:0:-1]]


def holz(c):
    m = math.sin((c.x + .022 * math.sin(c.y * 17 + 1.3) + .010 * math.sin(c.y * 41)) * 95) * .5 + .5
    k = .93 + .07 * m
    return (.86 * k, .735 * k * (.98 + .02 * m), .56 * k * (.95 + .05 * m))


d = Ding("pizzabrett")
um = brett_umriss()
loch = [(.0045 * math.cos(i / 10 * math.tau), -.334 + .0045 * math.sin(i / 10 * math.tau)) for i in range(10)]
for z, up in ((.012, 1), (0, -1)):
    bm = bmesh.new()
    kanten = []
    for ring in (um, loch):
        vs = [bm.verts.new((x, y, z)) for x, y in ring]
        kanten += [bm.edges.new((vs[i], vs[(i + 1) % len(vs)])) for i in range(len(vs))]
    bmesh.ops.triangle_fill(bm, edges=kanten, use_beauty=True, normal=(0, 0, up))
    if up > 0:                                   # Raster für die Maserung (Punktfarben)
        for ax, von, bis, n in (((1, 0, 0), -.17, .17, 23), ((0, 1, 0), -.32, .20, 14)):
            for i in range(n):
                w = von + (bis - von) * i / (n - 1)
                bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-5, plane_co=Vector(ax) * w, plane_no=ax)
    for fl in bm.faces:
        if fl.normal.z * up < 0:
            fl.normal_flip()
    d.add(bm, holz)
for ring, innen in ((um, 1), (loch, -1)):        # Kante: dunklere Sperrholzlage in der Mitte
    bm = bmesh.new()
    lagen = [[bm.verts.new((x, y, z)) for x, y in ring] for z in (0, .0045, .0075, .012)]
    for u, o in zip(lagen, lagen[1:]):
        for i in range(len(ring)):
            j = (i + 1) % len(ring)
            bm.faces.new((u[i], u[j], o[j], o[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if innen < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    d.add(bm, lambda c: (.60, .46, .30) if .003 < c.z < .009 else (.80, .67, .49))
bm = bmesh.new()


def papier(u, v):
    x, y = u * math.cos(.30) - v * math.sin(.30), .018 + u * math.sin(.30) + v * math.cos(.30)
    ab = max(abs(x) - .178, y - .213, -.168 - y, 0)      # was übersteht, hängt über die Kante
    return (x, y, .0135 - ab * .6 + .0006 * math.sin(x * 60 + y * 35))


g = [[bm.verts.new(papier(-.170 + .34 * i / 12, -.170 + .34 * j / 12)) for j in range(13)] for i in range(13)]
for i in range(12):
    for j in range(12):
        bm.faces.new((g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1])).smooth = True
d.add(bm, (.91, .915, .92)).fertig()

Ding("tablett").dreh([(.0, 0), (.165, 0), (.180, .004), (.188, .022), (.191, .022), (.184, .002), (.166, -.003), (.0, -.003)][::-1], (0, 0, .003), (.10, .10, .11), 40).fertig()


def etikett(c):
    """Helles Bier in der braunen Flasche: weißblaue Rauten, Goldrand, Berglinie; kein Name."""
    a = math.atan2(c.y, c.x)
    braun = (.24, .11, .04) if c.z < .165 else (.30, .15, .05)
    if .030 < c.z < .118:
        if c.z < .034 or c.z > .114:
            return (.72, .58, .28)
        if c.z > .082:
            return (.50, .74, .88) if (math.floor(a * 5.1 + c.z * 95) + math.floor(a * 5.1 - c.z * 95)) % 2 else (.92, .925, .90)
        if c.z < .050 + .008 * math.sin(a * 5) + .005 * math.sin(a * 11):
            return (.52, .55, .52)
        return (.92, .915, .88)
    if .168 < c.z < .196:
        return (.90, .90, .87) if c.z < .192 else (.72, .58, .28)
    return braun


# Getränke stehen auf dem Boden (Ursprung unten); Ringe dicht, damit das Etikett scharf wird
def flasche(name, prof, col, seg=40, n=5):
    fein = []
    for a, b in zip(prof, prof[1:]):
        k = max(1, int(abs(b[1] - a[1]) / .0035))
        fein += [(a[0] + (b[0] - a[0]) * i / k, a[1] + (b[1] - a[1]) * i / k) for i in range(k)]
    Ding(name).dreh(fein + [prof[-1]], (0, 0, 0), col, seg).fertig()


flasche("bier", [(.0305, 0), (.0335, .003), (.0335, .130), (.031, .145), (.023, .165), (.0155, .195), (.0135, .225), (.0145, .226), (.0145, .236), (.0125, .238), (.0, .237)], etikett)
flasche("limo", [(.0285, 0), (.0305, .003), (.0305, .118), (.027, .135), (.018, .165), (.0135, .195), (.0130, .215), (.0142, .216), (.0142, .226), (.012, .228), (.0, .227)],
        lambda c: ((.95, .90, .84) if c.z < .036 or c.z > .092 or .060 < c.z < .068 else (.78, .34, .32)) if .028 < c.z < .10 else ((.88, .20, .17) if c.z < .185 else (.80, .84, .82)))


def eis(d, z, r, hoch, n, col):
    for i in range(n):
        a = i * 2.4
        d.box((.017, .017, .017), (r * math.cos(a), r * math.sin(a), hoch - .004 * (i % 3)), col, (z.uniform(0, 1), z.uniform(0, 1), z.uniform(0, 3)), .003)


# Cocktails: Inhalt als Ding, das Glas darum (…_glas) zeichnet das Spiel durchsichtig
z = random.Random(5)
d = Ding("spritz")                                   # Aperitif im Stielglas: orange, Eis, Orangenscheibe, gestreifter Halm
d.dreh([(.0, .0955), (.018, .097), (.033, .112), (.0385, .135), (.0372, .160), (.0355, .172), (.0, .172)], (0, 0, 0), lambda c: (.93, .24 + 1.6 * max(c.z - .095, 0), .015), 28)
eis(d, z, .017, .173, 4, (.97, .55, .18))
d.dreh([(.0, -.0025), (.026, -.0025), (.026, .0025), (.0, .0025)], (.018, -.010, .180), lambda c: (.93, .52, .10) if math.hypot(c.x, c.y) > .022 else (.98, .70, .22), 20, (1.25, 0, .6))
for i in range(12):
    p0, p1 = V((-.012, .006, .125)), V((-.040, .016, .262))
    d.rohr([p0.lerp(p1, i / 12), p0.lerp(p1, (i + 1) / 12)], .0032, (.94, .93, .89) if i % 2 else (.93, .78, .15), 8)
d.fertig()
Ding("spritz_glas").dreh([(.0, .001), (.036, .001), (.037, .003), (.012, .007), (.0042, .014), (.0036, .080), (.008, .090), (.022, .097), (.036, .112), (.0415, .135), (.0400, .165), (.0350, .205)], (0, 0, 0), WEISS, 32).fertig()
d = Ding("hugo")                                     # Longdrink: hellgrün mit Minze und Limette
d.dreh([(.0, .006), (.0275, .006), (.0325, .105), (.0, .105)], (0, 0, 0), lambda c: (.80 - c.z * 1.2, .88 - c.z * .6, .52 - c.z * 1.0), 24)
eis(d, z, .014, .107, 4, (.90, .95, .85))
d.dreh([(.0, -.002), (.022, -.002), (.022, .002), (.0, .002)], (.022, .004, .120), lambda c: (.36, .58, .14) if math.hypot(c.x, c.y) > .019 else (.78, .87, .45), 18, (1.35, 0, 1.2))
for i in range(9):
    a = i * 2.3
    d.kugel(.0105, (-.008 + .012 * math.cos(a), .004 + .012 * math.sin(a), .122 + .005 * (i % 3)), (.20, .44 + .05 * (i % 2), .16), (1, .6, .28), (.5 * math.sin(a), .5 * math.cos(a), a), 8)
d.rohr([(.004, -.006, .02), (.020, -.026, .175)], .003, (.12, .12, .13), 8).fertig()
Ding("hugo_glas").dreh([(.0, .001), (.029, .001), (.030, .003), (.0365, .138)], (0, 0, 0), WEISS, 28).fertig()

# Stücke für die Hand (Spitze nach vorne = -Y), aus denselben Fladen
for name, h, farbe in (("pizzastueck", pizza_h, pizza_f), ("flammstueck", flamm_h, flamm_f)):
    d = Ding(name)
    bm = bmesh.new()
    g = []
    for i in range(17):
        t = i / 16
        g.append([bm.verts.new((.158 * t * math.sin((j / 10 - .5) * math.pi / 4), .158 * t * math.cos((j / 10 - .5) * math.pi / 4), h(.158 * t * math.sin((j / 10 - .5) * .78), .158 * t * math.cos((j / 10 - .5) * .78), t))) for j in range(11)])
    for i in range(16):
        for j in range(10):
            bm.faces.new((g[i][j], g[i][j + 1], g[i + 1][j + 1], g[i + 1][j])[::-1]).smooth = True
    rand = [g[i][0] for i in range(17)] + g[16][1:] + [g[i][10] for i in range(15, 0, -1)]
    low = [bm.verts.new((v.co.x, v.co.y, 0)) for v in rand]
    for i in range(len(rand)):
        bm.faces.new((rand[i], rand[(i + 1) % len(rand)], low[(i + 1) % len(rand)], low[i]))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.00005)
    bmesh.ops.triangulate(bm, faces=[bm.faces.new(low[1:])] if False else [])
    boden = bm.verts.new((0, .10, 0))
    unten = [v for v in low if v.is_valid]
    for i in range(len(unten)):
        a, b = unten[i], unten[(i + 1) % len(unten)]
        if a is not b:
            bm.faces.new((a, b, boden))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.transform(Matrix.Translation((0, -.125, 0)))
    d.add(bm, lambda c, f=farbe: f(c.x, c.y + .125, min(math.hypot(c.x, c.y + .125) / .158, 1)) if c.z > .003 else (.80, .62, .38))
    d.fertig()

bpy.ops.export_scene.gltf(filepath=sys.argv[sys.argv.index("--") + 1], export_format="GLB", export_yup=True, export_animations=False,
                          export_vertex_color="ACTIVE", export_all_vertex_colors=False)
