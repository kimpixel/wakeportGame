# Erzeugt den Endmast im See (beide Anlagen gleich): assets/buildings/endmast.glb, geladen in scripts/cable_system.gd.
# Vorlage: fünf unscharfe Fotos des Nutzers und seine Beschreibung: ein einzelner schlanker Gittermast, nach vorne (zum Startmast)
# geneigt, von hinten und seitlich mit Stahlseilen gehalten. Entwurf mit Reglern: tools/entwurf/endmast.html (vom Nutzer abgenommen,
# Neigung 12 Grad). Alle Maße sind aus den Fotos geschätzt.
#
# Aufruf (aus dem Projektordner):
#   blender -b --factory-startup --python tools/strand/build_endmast.py -- [VORSCHAU] [ZIEL.blend]
#   VORSCHAU = Anfang der Bilddateien zur eigenen Kontrolle (VORSCHAU_ganz.png, _kopf.png, _fuss.png)
#
# Objekte: endmast (Gitter, Kopf, Stützseile), endmast_sockel (Beton), endmast_lampe (Signallampe).
# Bilder stecken nicht im glb: das Spiel nimmt die der Ufermasten (mast_mast_textur.jpg, mast_ankerblock_beton.jpg), die UVs passen
# dazu (COL wie in build_mast.py). Die Rolle setzt das Spiel selbst (mast_rolle).
#
# Maße in Spielkoordinaten der Anlage: x quer zum Seil, y hoch, +z nach vorne zum Startmast; P() rechnet nach Blender um.
# Ursprung = Wasserfläche genau unter der Rollenmitte. Gesperrt (Seil und Fahrphysik): Rollenmitte bei x = z = 0, y = HEAD.
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector as V

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "buildings", "endmast.glb")
BILDER = os.path.join(ROOT, "assets", "buildings", "strand")

HEAD = 10.0                 # Seilhöhe (Lake.CABLE_Y)
PLATE_X = 0.12              # Wangen des Lagerbocks (wie am Ufermast)
LEAN = 12.0                 # Grad nach vorne (Nutzer)
W_FOOT, W_TOP = 0.85, 0.50  # Breite des Gitters unten und oben
BAY = 0.95                  # Höhe eines Gitterfelds
GAP = 0.30                  # das Gitter endet so weit unter der Rollenmitte
BASE_Y, BASE_DEEP, BASE = 0.35, -4.0, 1.55      # Betonsockel: Oberkante über Wasser, Unterkante, Kantenlänge
STAY_BACK, STAY_SIDE = 13.0, 9.0                # so weit hinter bzw. neben dem Mastkopf tauchen die Stützseile ein
STAY_END = -3.5             # bis hier reichen die Seile unter Wasser (der See ist dort 8 bis 12 m tief)
STAY_R = 0.02               # Seilradius: dicker als in echt, sonst zerfallen die Seile schon aus 20 m in einzelne Bildpunkte

CA, SA, TA = (f(math.radians(LEAN)) for f in (math.cos, math.sin, math.tan))
FOOT_Z = -(HEAD - BASE_Y) * TA                  # Mastfuß steht hinter der Rolle
LP = (HEAD - BASE_Y) / CA                       # Rollenmitte, entlang der Mastachse ab dem Fuß
L = LP - GAP                                    # Oberkante Gitter

TEX = 512                   # Bild der Ufermasten: Spalte (x0, Breite in Pixeln), in v kachelbar (1 m)
COL = {"zinc": (64, 64), "yellow": (400, 16), "black": (432, 16)}
BETON = 1.6                 # m je Kachel im Betonbild (zwei Kacheln nebeneinander, die rechte ist die glatte Schalung)


def P(p):
    return V((p[0], -p[2], p[1]))


def FV(lx, ly, lz):
    """Richtung aus dem Mast-Raum (lx quer, ly entlang der Achse, lz nach vorne)"""
    return V((lx, ly * CA - lz * SA, ly * SA + lz * CA))


def F(lx, ly, lz):
    return V((0, BASE_Y, FOOT_Z)) + FV(lx, ly, lz)


def half(ly):
    return (W_FOOT + (W_TOP - W_FOOT) * ly / L) / 2


class Part:
    """Netz-Helfer wie in build_mast.py"""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")

    def quad(self, pts, col, uvs, smooth=False, out=None):
        """Fläche; uvs = (u 0..1 in der Spalte, v), ohne col direkt. out = Richtung nach außen (Spielkoordinaten)."""
        if out is not None:
            n = V((0, 0, 0))
            for i in range(len(pts)):
                n += V(pts[i]).cross(V(pts[(i + 1) % len(pts)]))
            if n.dot(V(out)) < 0:
                pts, uvs = pts[::-1], uvs[::-1]
        f = self.bm.faces.new([self.bm.verts.new(P(p)) for p in pts])
        for lo, (u, v) in zip(f.loops, uvs):
            if col:
                x0, w = COL[col]
                u = (x0 + 1.5 + u * (w - 3)) / TEX
            lo[self.uv].uv = (u, v)
        f.smooth = smooth

    def bar(self, a, b, w, d, col="zinc", caps=True):
        """Quader von a nach b; w, d = halbe Kantenvektoren; v läuft mit der Länge."""
        a, b, w, d = V(a), V(b), V(w), V(d)
        ln = (b - a).length
        for s in (-1, 1):
            self.quad([a - w + d * s, a + w + d * s, b + w + d * s, b - w + d * s], col, [(0, 0), (1, 0), (1, ln), (0, ln)], out=d * s)
            self.quad([a - d + w * s, a + d + w * s, b + d + w * s, b - d + w * s], col, [(0, 0), (1, 0), (1, ln), (0, ln)], out=w * s)
        if caps:
            h = d.length * 2
            for p, s in ((a, -1), (b, 1)):
                self.quad([p - w - d, p + w - d, p + w + d, p - w + d], col, [(0, 0), (1, 0), (1, h), (0, h)], out=(b - a) * s)

    def box(self, lo, hi, col="zinc"):
        """Quader im Mast-Raum zwischen zwei Ecken"""
        c = [(lo[i] + hi[i]) / 2 for i in range(3)]
        self.bar(F(c[0], lo[1], c[2]), F(c[0], hi[1], c[2]), FV((hi[0] - lo[0]) / 2, 0, 0), FV(0, 0, (hi[2] - lo[2]) / 2), col)

    def tube(self, a, b, r, seg=6, col="zinc", caps=False, r2=None):
        a, b = V(a), V(b)
        ax = (b - a).normalized()
        s = ax.cross(V((0, 1, 0)) if abs(ax.y) < 0.9 else V((1, 0, 0))).normalized()
        t = ax.cross(s)
        ln = (b - a).length
        r2 = r if r2 is None else r2
        ring = [s * math.cos(math.tau * i / seg) + t * math.sin(math.tau * i / seg) for i in range(seg)]
        for i in range(seg):
            p, q = ring[i], ring[(i + 1) % seg]
            self.quad([a + p * r, a + q * r, b + q * r2, b + p * r2], col,
                      [(i / seg, 0), ((i + 1) / seg, 0), ((i + 1) / seg, ln), (i / seg, ln)], smooth=seg > 4, out=p + q)
        if caps:
            for c, rr, d in ((a, r, -ax), (b, r2, ax)):
                self.quad([c + p * rr for p in ring], col, [(0.5 + p.dot(s) * 0.45, 0.3 + p.dot(t) * rr) for p in ring], out=d)

    def finish(self, mat):
        bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts, dist=1e-5)
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        me.materials.append(mat)
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        print("ENDMAST", self.name, "dreiecke", sum(len(q.vertices) - 2 for q in me.polygons))
        return ob


# --- Mast ---------------------------------------------------------------------------------------
CORNERS = [(-1, -1), (1, -1), (1, 1), (-1, 1)]          # (Seite x, Seite z); Feld k liegt zwischen Ecke k und k + 1
FACE = [(0, -1), (1, 0), (0, 1), (-1, 0)]               # Richtung nach außen je Feld (x, z)
INSET = 0.02                                            # Riegel und Streben liegen innen an den Winkeln der Eckstiele


def build_mast():
    p = Part("endmast")
    # Vier Eckstiele aus Winkelstahl 80 x 8, stecken unten im Beton
    for sx, sz in CORNERS:
        y0 = sz * half(0) * TA - 0.06
        for along_x in (True, False):
            ox, oz = (0.04, 0.0) if along_x else (0.0, 0.04)
            a = F(sx * (half(y0) - ox), y0, sz * (half(y0) - oz))
            b = F(sx * (half(L) - ox), L, sz * (half(L) - oz))
            p.bar(a, b, FV(ox, 0, oz), FV(0, 0, 0.004) if along_x else FV(0.004, 0, 0))
        # Fußplatte auf dem Beton
        c = V((sx * half(0), BASE_Y + 0.012, FOOT_Z + sz * half(0) / CA))
        p.bar(c - V((0, 0, 0.13)), c + V((0, 0, 0.13)), (0.13, 0, 0), (0, 0.012, 0))

    def corner(k, c, ly):
        h = half(ly)
        return F(CORNERS[c][0] * h - FACE[k][0] * INSET, ly, CORNERS[c][1] * h - FACE[k][1] * INSET)

    # Riegel und Streben (Zickzack, je Seite versetzt)
    n = max(4, round(L / BAY))
    levels = [0.16 + (L - 0.05 - 0.16) * i / n for i in range(n + 1)]
    for i, ly in enumerate(levels):
        for k in range(4):
            out = FV(FACE[k][0], 0, FACE[k][1])
            p.bar(corner(k, k, ly), corner(k, (k + 1) % 4, ly), FV(0, 0.02, 0), out * 0.012, caps=False)
            if i < n:
                c0, c1 = (k, (k + 1) % 4) if (i + k) % 2 == 0 else ((k + 1) % 4, k)
                a, b = corner(k, c0, ly), corner(k, c1, levels[i + 1])
                p.bar(a, b, (b - a).normalized().cross(out).normalized() * 0.016, out * 0.008, caps=False)

    # Kopf: Platte, Traverse für die seitlichen Seile, Lagerbock aus zwei Wangen (die Rolle setzt das Spiel dazwischen)
    ht = W_TOP / 2 + 0.09
    p.box((-ht, L, -ht), (ht, L + 0.03, ht))
    p.bar(F(-0.72, L - 0.11, 0), F(0.72, L - 0.11, 0), FV(0, 0.06, 0), FV(0, 0, 0.05))
    for sx in (-1, 1):
        p.box((sx * 0.72 - 0.02, L - 0.20, -0.07), (sx * 0.72 + 0.02, L - 0.02, 0.07))
    prof = [(-0.31, -0.27), (0.31, -0.27), (0.27, -0.14), (0.2, 0.02), (0.16, 0.2), (0.08, 0.29),
            (-0.08, 0.29), (-0.13, 0.2), (-0.15, 0.0), (-0.24, -0.14)]              # (nach vorne, entlang der Achse ab Rollenmitte)
    for sx in (-1, 1):
        x = sx * PLATE_X
        for s in (-1, 1):
            p.quad([F(x + s * 0.009, LP + y, z) for z, y in prof], "zinc", [(0.5 + z, y) for z, y in prof], out=FV(s, 0, 0))
        for (za, ya), (zb, yb) in zip(prof, prof[1:] + prof[:1]):
            p.quad([F(x - 0.009, LP + ya, za), F(x + 0.009, LP + ya, za), F(x + 0.009, LP + yb, zb), F(x - 0.009, LP + yb, zb)], "zinc",
                   [(0, 0), (0.1, 0), (0.1, 0.1), (0, 0.1)], out=FV(0, (ya + yb) / 2, (za + zb) / 2))
        p.tube(F(x, LP, 0), F(x + sx * 0.075, LP, 0), 0.075, 10, "zinc", caps=True)        # Flanschlager
        p.tube(F(x + sx * 0.065, LP, 0), F(x + sx * 0.095, LP, 0), 0.035, 8, "black", caps=True)
    p.box((-0.15, LP + 0.29, -0.12), (0.15, LP + 0.31, 0.12))
    p.tube(F(0, LP + 0.31, 0), F(0, LP + 0.34, 0), 0.07, 10, "black", caps=True)           # Sockel der Lampe

    # Stützseile: laufen gerade bis unter die Wasserfläche, kurz über dem Wasser ein Spannschloss in grauer Hülle
    head = F(0, L, 0)

    def stay(start, tx, tz):
        d = (V((tx, 0, tz)) - start).normalized()
        hit = start + d * (start.y / -d.y)
        p.tube(start, start + d * ((start.y - STAY_END) / -d.y), STAY_R, 5, "black")
        p.tube(start - d * 0.03, start + d * 0.40, STAY_R + 0.01, 6, "black", caps=True)
        p.tube(hit - d * 1.95, hit - d * 1.20, 0.048, 7, "zinc", caps=True)
        p.tube(hit - d * 1.20, hit - d * 1.02, 0.048, 7, "zinc", r2=STAY_R + 0.004)
    for s in (-1, 1):
        stay(F(s * 0.2, L - 0.02, -ht), s * STAY_BACK * 0.3, head.z - STAY_BACK)
        stay(F(s * 0.72, L - 0.11, 0), s * STAY_SIDE, head.z - STAY_SIDE * 0.22)
    return p


def build_base():
    """Betonsockel: je Seite ein anderer Ausschnitt der glatten Schalung, die Naht der Kachel liegt unter Wasser"""
    p = Part("endmast_sockel")
    g = BASE / 2
    c = V((0, 0, FOOT_Z))
    span = BASE / BETON / 2                  # Breite im Bild (zwei Kacheln nebeneinander)
    v1 = 0.996
    v0 = v1 - (BASE_Y - BASE_DEEP) / BETON
    for i, (nx, nz) in enumerate(FACE):
        n, r = V((nx, 0, nz)), V((nz, 0, -nx))
        u0 = 0.502 + (0.0, 0.012, 0.006, 0.009)[i]
        ua, ub = (u0, u0 + span) if i % 2 == 0 else (u0 + span, u0)
        p.quad([c + n * g - r * g + V((0, BASE_DEEP, 0)), c + n * g + r * g + V((0, BASE_DEEP, 0)),
                c + n * g + r * g + V((0, BASE_Y, 0)), c + n * g - r * g + V((0, BASE_Y, 0))], None,
               [(ua, v0), (ub, v0), (ub, v1), (ua, v1)], out=n)
    p.quad([c + V((-g, BASE_Y, -g)), c + V((g, BASE_Y, -g)), c + V((g, BASE_Y, g)), c + V((-g, BASE_Y, g))], None,
           [(0.51, 0.505), (0.51 + span, 0.505), (0.51 + span, 0.505 + BASE / BETON / 2), (0.51, 0.505 + BASE / BETON / 2)], out=(0, 1, 0))
    return p


def build_lamp():
    p = Part("endmast_lampe")
    p.tube(F(0, LP + 0.34, 0), F(0, LP + 0.52, 0), 0.085, 12, "yellow")
    p.tube(F(0, LP + 0.52, 0), F(0, LP + 0.56, 0), 0.085, 12, "yellow", caps=True, r2=0.05)
    return p


# --- Materialien (Bilder nur zum Ansehen in Blender, sie stecken nicht im glb) ---------------------
def material(name, bild=None, farbe=(1, 1, 1), rau=0.55):
    ma = bpy.data.materials.new(name)
    ma.use_nodes = True
    nt = ma.node_tree
    bs = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bs.inputs["Roughness"].default_value = rau
    bs.inputs["Base Color"].default_value = (*farbe, 1)
    pfad = os.path.join(BILDER, bild) if bild else ""
    if os.path.exists(pfad):
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(pfad)
        nt.links.new(tex.outputs["Color"], bs.inputs["Base Color"])
    ma.use_backface_culling = True
    return ma


def vorschau(anfang):
    """Bilder zur eigenen Kontrolle (Cycles, wenige Strahlen)"""
    sc = bpy.context.scene
    me = bpy.data.meshes.new("Vorschau_Wasser")
    me.from_pydata([(-300, -300, 0), (300, -300, 0), (300, 300, 0), (-300, 300, 0)], [], [(0, 1, 2, 3)])
    wasser = bpy.data.objects.new("Vorschau_Wasser", me)
    sc.collection.objects.link(wasser)
    me.materials.append(material("Vorschau_Wasser", farbe=(0.05, 0.22, 0.26), rau=0.15))
    sonne = bpy.data.objects.new("Vorschau_Sonne", bpy.data.lights.new("Vorschau_Sonne", "SUN"))
    sonne.data.energy = 4.0
    sonne.rotation_euler = (math.radians(52), 0, math.radians(140))
    sc.collection.objects.link(sonne)
    sc.world = bpy.data.worlds.new("Vorschau")
    sc.world.use_nodes = True
    bg = next(n for n in sc.world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs["Color"].default_value = (0.55, 0.70, 0.90, 1)
    bg.inputs["Strength"].default_value = 1.0
    cam = bpy.data.objects.new("Vorschau_Kamera", bpy.data.cameras.new("Vorschau_Kamera"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    try:
        sc.render.engine = "CYCLES"
    except TypeError as e:
        print("ENDMAST Vorschau ohne Cycles:", e)
    sc.cycles.samples = 48
    sc.render.resolution_x, sc.render.resolution_y = 900, 1100
    for name, eye, look, lens in (("ganz", (15, 6.5, 15), (0, 4.6, -3), 32), ("seite", (30, 5, -3), (0, 4.8, -5), 40),
                                  ("kopf", (2.4, 10.7, 2.8), (0, 9.75, -0.1), 40), ("fuss", (3.6, 2.2, 1.6), (0, 0.9, -1.9), 40)):
        cam.location = P(eye)
        cam.rotation_euler = (P(look) - P(eye)).to_track_quat("-Z", "Y").to_euler()
        cam.data.lens = lens
        sc.render.filepath = "%s_%s.png" % (anfang, name)
        bpy.ops.render.render(write_still=True)
    for o in (wasser, sonne, cam):
        bpy.data.objects.remove(o)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    bpy.ops.wm.read_factory_settings(use_empty=True)
    obs = [build_mast().finish(material("Endmast", "mast_mast_textur.jpg")),
           build_base().finish(material("Endmast_Beton", "mast_ankerblock_beton.jpg", rau=0.9)),
           build_lamp().finish(material("Endmast_Lampe", farbe=(1.0, 0.17, 0.01), rau=0.5))]
    print("ENDMAST Neigung %.1f Grad, Fuß %.2f m hinter der Rolle, Gitter %.2f m lang, Kopf bis %.2f m" % (
        LEAN, -FOOT_Z, L, F(0, LP + 0.56, 0).y))
    for o in obs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_yup=True, export_image_format="NONE")
    if args:
        vorschau(os.path.abspath(args[0]))
    if len(args) > 1:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(args[1]))


main()
