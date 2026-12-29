# Klassische Kappe (hohe feste Front, gebogener Schirm, hinten Riegel mit Druckknöpfen), zweite Grundform neben der Cord-Kappe (kappe.py).
# Farbe und Logo sind frei wählbar (acht erfundene Aufnäher aus kappe_logos.py). Kronenform aus einem Meshy-Modell (fal.ai, nur aus Text)
# abgetastet und als sauberes Netz neu gebaut, Köper, Nähte und Ösen gerechnet. Rohdaten nur lokal: blender/modelle/kappe (meshy_klassisch.glb).
#
#   blender -b --factory-startup --python tools/strand/kappe_logos.py -- ORDNER         (zuerst)
#   blender -b --factory-startup --python tools/strand/kappe_klassisch.py -- ORDNER     → klassisch.blend, klassisch_farbe/_relief/_rau.jpg
# Koordinaten und Teile wie kappe.py. Bild 2048 x 2048: rechts oben (ein Viertel) die Logos, 2 Spalten x 4 Zeilen: Logo k (0 … 7) gegenüber
# Logo 0 verschiebt die UV der Teile "bunt" um (k % 2) * 0.25 nach rechts und (k // 2) * 0.125 nach unten.
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kappe  # noqa: E402
from kappe import bild, pixel, weich  # noqa: E402

BW, DICHTE = 2048, 2048 / .74                            # Bildpunkte, Bildpunkte je Meter
FRONT = 50                                               # halbe Breite des Stirnfelds in Grad
SCHIRM = 60                                              # der Schirm reicht bis zu diesem Winkel
NAEHTE = (-FRONT, FRONT, 114, 246)                       # Nähte der Krone (Grad; 180 = hinten Mitte)
FELDER = ((-FRONT, FRONT), (FRONT, 114), (114, 180), (180, 246), (246, 360 - FRONT))
BO_W, BO_H = 21, .040                                    # Öffnung hinten: halbe Breite (Grad), Höhe
REIHEN = 13


def schirm_z(x, y):
    """Oberseite des Schirms (nach dem Meshy-Modell), y ab Ansatz nach vorne negativ"""
    return .0255 + .17 * (y + .118) - (3.4 * x * x + 420 * x ** 4)


def form(D):
    """Außenhaut r(Winkel, Reihe): abgetastet, spiegelgleich, geglättet; nie enger als die Cord-Kappe (die sitzt auf allen Köpfen)"""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=D + "/meshy_klassisch.glb")
    o = next(o for o in bpy.data.objects if o.type == "MESH")
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.transform(o.matrix_world)
    xs = [v.co.x for v in bm.verts]
    bm.transform(Matrix.Scale(.186 / (max(xs) - min(xs)), 4))
    bm.transform(Matrix.Diagonal((1, 1.09, 1, 1)) @ Matrix.Translation((0, -.0335, .056)))
    bv = BVHTree.FromBMesh(bm)
    bm.free()
    with bpy.data.libraries.load(D + "/kappe.blend") as (_, zu):
        zu.meshes = ["kappe"]
    bm = bmesh.new()
    bm.from_mesh(zu.meshes[0])
    t = bm.faces.layers.int["teil"]
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[t] != 0], context="FACES")
    cord = BVHTree.FromBMesh(bm)
    bm.free()
    NG = 180                                             # halber Umfang in Grad-Schritten
    hoehen = [("z", z) for z in np.linspace(.004, .030, 8)] + [("e", e) for e in np.linspace(3, 88, 30)]
    R = np.zeros((NG + 1, len(hoehen)))
    for g in range(NG + 1):
        for k, (art, w) in enumerate(hoehen):
            werte, cw = [], []
            for s in (1, -1):
                r = math.radians(g * s)
                if art == "z":
                    p, d = Vector((0, 0, w)), Vector((math.sin(r), -math.cos(r), 0))
                else:
                    e = math.radians(w)
                    p, d = Vector((0, 0, .030)), Vector((math.sin(r) * math.cos(e), -math.cos(r) * math.cos(e), math.sin(e)))
                h = bv.ray_cast(p, d)
                if h[0] is not None:
                    werte.append(h[3] + .003)
                c = cord.ray_cast(p, d)
                if c[0] is not None and c[3] < .16 and not (art == "z" and g < 70):
                    cw.append(c[3])
            loch = 56 < g < 113 and (art == "z" or w < 28)       # hier sitzen bei Meshy die Öffnungen
            R[g, k] = np.nan if loch or not werte or (art == "z" and g < 62) else min(werte)
            if cw and not np.isnan(R[g, k]) and not (art == "e" and w < 35 and g < 60):
                R[g, k] = max(R[g, k], min(cw) - .001)
    for k in range(len(hoehen)):                         # Lücken seitlich weich schließen
        ok = ~np.isnan(R[:, k])
        if ok[:50].any():
            R[:, k] = np.interp(np.arange(NG + 1), np.arange(NG + 1)[ok], R[ok, k])
        else:                                            # unterste Reihen vorne: Front gerade nach unten weiter
            R[:, k] = np.nan
    unten = next(k for k in range(len(hoehen)) if not np.isnan(R[0, k]))
    for k in range(unten - 1, -1, -1):
        R[:, k] = R[:, unten] + (unten - k) * .0002
    R += .003 * np.clip((np.arange(NG + 1) - 110) / 50, 0, 1)[:, None]      # hinten Platz fürs Haar
    voll = np.concatenate([R[1:-1][::-1], R], 0)         # -179 … 180
    voll = np.concatenate([voll, voll, voll], 0)
    n = 2 * NG
    k1 = np.exp(-.5 * (np.arange(-24, 25) / 7) ** 2)
    k1 /= k1.sum()
    k2 = np.exp(-.5 * (np.arange(-4, 5) / 1.5) ** 2)
    k2 /= k2.sum()
    for _ in range(2):
        voll = np.apply_along_axis(lambda a: np.convolve(np.pad(a, 24, "edge"), k1, "valid"), 0, voll)
        voll = np.apply_along_axis(lambda a: np.convolve(np.pad(a, 4, "edge"), k2, "valid"), 1, voll)
    voll = voll[n:2 * n]                                 # Index 0 = -179 Grad

    def punkt(grad, t):
        """t 0 … 1 = Rand bis Mitte oben"""
        q = t * (len(hoehen) - 1)
        i, f = min(int(q), len(hoehen) - 2), q - min(int(q), len(hoehen) - 2)
        a = (grad + 179) % 360
        j, w = int(a), a - int(a)
        lies = lambda jj, kk: voll[jj % 360, kk]
        P = []
        for kk in (i, i + 1):
            r0 = lies(j, kk) * (1 - w) + lies(j + 1, kk) * w
            art, h = hoehen[kk]
            b = math.radians(grad)
            if art == "z":
                P.append(Vector((math.sin(b) * r0, -math.cos(b) * r0, h)))
            else:
                e = math.radians(h)
                P.append(Vector((math.sin(b) * math.cos(e) * r0, -math.cos(b) * math.cos(e) * r0, .030 + math.sin(e) * r0)))
        return P[0].lerp(P[1], f)
    return punkt


def aufbereiten(D):
    punkt = form(D)

    def saeule(grad, zmin):
        """Linie vom Rand (Höhe zmin) bis oben, gleichmäßig nach Länge"""
        L = [punkt(grad, t) for t in np.linspace(0, 1, 90)]
        unten = L[0].copy()
        unten.z = 0
        L.insert(0, unten)
        i = next(i for i in range(1, len(L)) if L[i].z > zmin)
        a = L[i - 1].lerp(L[i], (zmin - L[i - 1].z) / (L[i].z - L[i - 1].z)) if zmin > L[i - 1].z else L[i - 1]
        L = [a] + L[i:]
        w = np.concatenate([[0], np.cumsum([(b - a).length for a, b in zip(L, L[1:])])])
        return L, w

    def gesamt(grad):
        return saeule(grad, 0)[1][-1]

    def rand(grad):
        g = (grad + 180) % 360 - 180
        z = 0.
        if abs(g) < SCHIRM + 12:
            p = punkt(g, .02)
            z = max(0, schirm_z(p.x, p.y) + .0005)
        h = abs(abs(g) - 180) / BO_W
        if h < 1:
            z = max(z, .001 + BO_H * math.sqrt(1 - h * h))
        return z

    # Spalten: Nähte und Bogen der Öffnung genau treffen
    spalten = []
    for a, b in FELDER:
        n = max(3, round((b - a) / 7.5))
        spalten += [a + (b - a) * i / n for i in range(n)]
    spalten = [g for g in spalten if not 180 - BO_W - 3 < g < 180 + BO_W + 3 or g == 180]
    spalten += [180 + BO_W * math.cos(i * math.pi / 14) for i in range(15) if i != 7]
    spalten = sorted(spalten)
    N = len(spalten)
    bm = bmesh.new()
    teil = bm.faces.layers.int.new("teil")
    uvl = bm.loops.layers.uv.new("UVMap")
    px = lambda m: m * DICHTE / BW

    def flaeche(vs, uvs, t):
        if len(set(vs)) < 3:
            return
        f = bm.faces.new(vs)
        f[teil], f.smooth = t, True
        for l, q in zip(f.loops, uvs):
            l[uvl].uv = q

    # Krone: jedes Feld ist ein eigenes Stück im Bild, u = Bogen ab Feldmitte, v = Weg vom Rand nach oben
    def bogen(a, b, t):
        g = np.linspace(a, b, 13)
        P = [punkt(x, t) for x in g]
        return np.concatenate([[0], np.cumsum([(q - p).length for p, q in zip(P, P[1:])])]), g
    mitten, x0 = [], .006
    breite = [bogen(a, b, .25)[0][-1] for a, b in FELDER]
    for w in breite:
        mitten.append(x0 + w / 2 + .002)
        x0 += w + .010
    print("BILDBREITE", x0, "von", BW / DICHTE)
    ringe, wege = [], []
    for g in spalten:
        L, w = saeule(g, rand(g))
        ges = gesamt(g)
        ziel = w[-1] * (np.arange(REIHEN) / (REIHEN - 1)) ** .95
        ziel[-1] = w[-1] - .001
        P = [Vector([np.interp(z, w, [p[i] for p in L]) for i in range(3)]) for z in ziel]
        ringe.append([bm.verts.new(p) for p in P])
        wege.append([ges - w[-1] + z for z in ziel])
    winkel = lambda p: math.degrees(math.atan2(p.x, -p.y))
    for i in range(N):
        j = (i + 1) % N
        a, b = spalten[i], spalten[j] + (360 if j == 0 else 0)
        fi = next(k for k, (u, o) in enumerate(FELDER) if u - 1e-6 <= a and b <= o + 1e-6)
        u0, u1 = FELDER[fi]
        mi = (u0 + u1) / 2
        def uv(s, k, grad):
            v = ringe[s][k].co
            r = math.hypot(v.x, v.y)
            z = wege[s][k]
            d = math.radians(grad - mi)
            return (px(mitten[fi] + d * r * math.hypot(1, 0)), px(.006 + z))
        for k in range(REIHEN - 1):
            flaeche([ringe[i][k], ringe[j][k], ringe[j][k + 1], ringe[i][k + 1]], [uv(i, k, a), uv(j, k, b), uv(j, k + 1, b), uv(i, k + 1, a)], 0)
    # innen: Schweißband 3 mm dahinter und Kante
    ob = .52                                             # ab hier liegen im Bild Band, Knopf und Riegel (links oben)
    innen = []
    for i in range(N):
        s = []
        for d in (0, .010, .034):
            L, w = saeule(spalten[i], rand(spalten[i]))
            p = Vector([np.interp(d, w, [q[m] for q in L]) for m in range(3)])
            r = math.hypot(p.x, p.y)
            s.append(bm.verts.new((p.x * (1 - .0032 / r), p.y * (1 - .0032 / r), p.z)))
        innen.append(s)
    for i in range(N):
        j = (i + 1) % N
        u = [(.004 + .480 * q / N) for q in (i, i + 1)]
        v = lambda d: ob + .004 + d * .9
        flaeche([ringe[j][0], ringe[i][0], innen[i][0], innen[j][0]], [(u[1], v(0)), (u[0], v(0)), (u[0], v(.003)), (u[1], v(.003))], 0)
        for k, (a, b) in enumerate(((.003, .013), (.013, .037))):
            flaeche([innen[j][k], innen[i][k], innen[i][k + 1], innen[j][k + 1]], [(u[1], v(a)), (u[0], v(a)), (u[0], v(b)), (u[1], v(b))], 1)
    # Schirm: Ansatz 5 mm in der Krone, Umriss leicht eckig
    NU, NV = 26, 8
    vorn = punkt(0, .02).y
    def umriss(s):                                       # s -1 … 1
        a = s * math.pi / 2
        si, co = math.sin(a), math.cos(a)
        q = Vector((.0865 * math.copysign(abs(si) ** .72, si), -.052 - (abs(vorn) - .052 + .070) * abs(co) ** .62, 0))
        w = min(max((abs(s) - .80) / .20, 0), 1)             # läuft an der Seite in den Rand der Krone aus
        e = punkt(math.copysign(SCHIRM, s), .02)
        return q.lerp(Vector((e.x * 1.004, e.y * 1.004, 0)), w * w * (3 - 2 * w))
    oben, unten = [], []
    for i in range(NU + 1):
        s = -1 + 2 * i / NU
        s = math.sin(s * math.pi / 2) * .35 + s * .65
        p = punkt(s * SCHIRM, .02)
        a = Vector((p.x * .955, p.y * .955, 0))
        b = umriss(s)
        O, U = [], []
        for k in range(NV + 1):
            q = a.lerp(b, k / NV)
            z = schirm_z(q.x, q.y)
            O.append(bm.verts.new((q.x, q.y, z)))
            U.append(bm.verts.new((q.x * .997, q.y * .997, z - .0032)))
        oben.append(O)
        unten.append(U)
    SX, SY = (.125, .375), .205                          # Mitte im Bild (m), Ansatz vorne
    def lauf(x):                                         # gestreckte Breite des gewölbten Schirms
        q = np.linspace(0, abs(x), 12)
        return math.copysign(float(np.sum(np.hypot(np.diff(q), np.diff(3.4 * q * q + 420 * q ** 4)))), x)
    suv = lambda v, k, o: (px(SX[k] + lauf(v.co.x) * (1 if k == 0 else -1)), px(SY - v.co.y - .050 + o) if k else px(SY + .148 + v.co.y + .050 + o))
    for i in range(NU):
        for k in range(NV):
            q = [oben[i][k], oben[i][k + 1], oben[i + 1][k + 1], oben[i + 1][k]]
            flaeche(q, [suv(v, 0, 0) for v in q], 0)
            q = [unten[i][k], unten[i + 1][k], unten[i + 1][k + 1], unten[i][k + 1]]
            flaeche(q, [(suv(v, 1, 0)[0], px(SY + .148 + v.co.y + .050)) for v in q], 2)
        q = [oben[i][NV], unten[i][NV], unten[i + 1][NV], oben[i + 1][NV]]
        e = suv(oben[i][NV], 0, 0), suv(oben[i + 1][NV], 0, 0)
        flaeche(q, [e[0], (e[0][0], e[0][1] - .001), (e[1][0], e[1][1] - .001), e[1]], 0)
    # Knopf
    m = sum((r[-1].co for r in ringe), Vector()) / N
    kr = [[bm.verts.new((m.x + math.sin(i * math.tau / 16) * r, m.y - math.cos(i * math.tau / 16) * r, m.z + z)) for i in range(16)]
          for r, z in ((.0105, -.0012), (.0100, .0012), (.0088, .0032), (.0062, .0046), (.0030, .0052))]
    sp = bm.verts.new((m.x, m.y, m.z + .0053))
    kuv = lambda v: (.10 + (v.co.x - m.x) * 3, .72 + (v.co.y - m.y) * 3)
    for A, B in zip(kr, kr[1:]):
        for i in range(16):
            q = [A[i], A[(i + 1) % 16], B[(i + 1) % 16], B[i]]
            flaeche(q, [kuv(v) for v in q], 0)
    for i in range(16):
        q = [kr[-1][i], kr[-1][(i + 1) % 16], sp]
        flaeche(q, [kuv(v) for v in q], 0)
    # Riegel hinten: Band unter dem Rand, 15 mm hoch
    NR = 14
    band = []
    for i in range(NR + 1):
        g = 180 + (BO_W + 5) * (2 * i / NR - 1)
        s = []
        for z, d in ((.0025, -.0012), (.0175, -.0012), (.0175, -.0030), (.0025, -.0030)):
            p = punkt(g, .05)
            r = math.hypot(p.x, p.y)
            s.append(bm.verts.new((p.x * (1 + d / r), p.y * (1 + d / r), z)))
        band.append(s)
    for i in range(NR):
        for k in range(4):
            q = [band[i][k], band[i + 1][k], band[i + 1][(k + 1) % 4], band[i][(k + 1) % 4]]
            v = (.80, .85, .853, .797)
            w = v[(k + 1) % 4] if k != 2 else .797
            flaeche(q, [(.02 + .30 * i / NR, v[k]), (.02 + .30 * (i + 1) / NR, v[k]), (.02 + .30 * (i + 1) / NR, w), (.02 + .30 * i / NR, w)], 0)
    me = bpy.data.meshes.new("klassisch")
    bm.to_mesh(me)
    bm.free()
    print("FLAECHEN", sum(len(p.vertices) - 2 for p in me.polygons), "MASSE", [round(min(v.co[i] for v in me.vertices), 3) for i in range(3)], [round(max(v.co[i] for v in me.vertices), 3) for i in range(3)])

    # ---- Bild: Höhe H (m) und Helligkeit G, gleiche Dichte überall
    n, mm = BW, 1 / DICHTE
    Y, X = (np.mgrid[0:n, 0:n] + .5) * mm
    rng = np.random.default_rng(5)
    r1, r2 = weich(rng.standard_normal((n, n)), 1.2), weich(rng.standard_normal((n, n)), 9)
    r1, r2 = r1 / r1.std(), r2 / r2.std()
    kp = math.tau / .00150                               # Köper: schräge Grate, quer unterteilt
    grat = np.sin((X + Y * .8) * kp + .25 * r1)
    H = .00007 * grat + .00002 * np.sin((X - Y) * kp * 1.7) + .000012 * r1
    G = .80 * (1 + .085 * grat + .022 * r1 + .005 * r2)

    def naht(d, laengs, hell=1.10):
        """Stichreihe: d = Abstand quer (m), laengs = Weg entlang (m)"""
        nonlocal H, G
        an = (np.sin(laengs * math.tau / .0034) > -.55)
        q = np.clip(1 - (d / .00055) ** 2, 0, 1) * an
        H = H + .00038 * np.sqrt(q) - .00022 * np.exp(-(d / .0011) ** 2)
        G = np.where(q > .15, .80 * hell, G * (1 - .16 * np.exp(-(d / .0012) ** 2)))

    def rille(d, tiefe=.0009, br=.0011):
        nonlocal H, G
        H = H - tiefe * np.exp(-(d / br) ** 2)
        G = G * (1 - .45 * np.exp(-(d / (br * .7)) ** 2))

    ts = np.linspace(0, 1, 60)
    for (a, b), mitte, br in zip(FELDER, mitten, breite):
        links, rechts = (saeule(g, 0) for g in (a, b))
        ges = max(links[1][-1], rechts[1][-1])
        halb = math.radians((b - a) / 2)
        kant = [np.interp(Y, .006 + w, [halb * math.hypot(p.x, p.y) for p in L]) for L, w in (links, rechts)]
        dx = X - mitte
        im = (np.abs(dx) < br / 2 + .006) & (Y < .012 + ges)
        weit = np.full_like(X, 9.)
        for s, kk, naht_an in ((-1, kant[0], a != 180), (1, kant[1], b != 180)):
            d = np.where(im, kk - s * dx, weit)
            if naht_an:
                rille(np.where(im, d, weit))
                naht(d - .0042, Y)
            if a in (114, 180) and not naht_an:          # hinten Mitte: ist oben auch eine Naht
                rille(np.where(im, d, weit))
                naht(d - .0042, Y)
        if a == -FRONT:                                  # kurzer Abnäher oben im Stirnfeld
            d = np.where(im & (Y > .006 + ges * .80), dx, weit)
            rille(d, .0007)
        else:                                            # Öse
            ox, oy = 0, .006 + ges * .60
            e = np.where(im, np.hypot(dx - ox, Y - oy), weit)
            H = H + .0008 * np.clip(1 - ((e - .0036) / .0014) ** 2, 0, 1) ** .5
            G = np.where(np.abs(e - .0036) < .0014, .84 * (1 + .10 * np.sin(np.arctan2(Y - oy, dx - ox) * 26)), np.where(e < .0022, .10, G * (1 - .25 * np.exp(-((e - .0052) / .0012) ** 2))))
        if a != -FRONT:                                  # unterer Saum
            naht(np.where(im, Y - .006 - .0075, weit), X)
        # Einfassung der Öffnung
        if 180 in (a, b):
            s = 1 if b == 180 else -1
            r0 = math.hypot(*punkt(180, .15).xy)
            hw = math.radians(BO_W) * r0
            ex, ey = (dx - s * halb * r0) / (hw + .0055), (Y - .006) / (BO_H + .0065)
            d = np.where(im, (np.hypot(ex, ey) - 1) * .036, weit)
            naht(d, np.arctan2(ey, ex) * .036)
            rille(np.where(im, d - .003, weit), .0004)
    # Schirm oben/unten: Stepplinien gleichlaufend zur Kante
    kante = [umriss(s) for s in np.linspace(-1, 1, 160)]
    ku = np.array([(lauf(p.x), SY + .148 + p.y + .050) for p in kante])
    weg = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(ku, axis=0).T))])
    for k in (0, 1):
        ma = (np.abs(X - SX[k]) < .118) & (Y > SY - .012) & (Y < SY + .165)
        qx, qy = (X[ma] - SX[k]) * (1 if k == 0 else -1), Y[ma]
        beste, wo = np.full(qx.shape, 9.), np.zeros(qx.shape)
        for (p, q, w) in zip(ku, ku[1:], weg):
            d = q - p
            f = np.clip(((qx - p[0]) * d[0] + (qy - p[1]) * d[1]) / (d @ d), 0, 1)
            e = np.hypot(qx - p[0] - f * d[0], qy - p[1] - f * d[1])
            neu = e < beste
            beste, wo = np.where(neu, e, beste), np.where(neu, w + f * np.hypot(*d), wo)
        D2, W2 = np.full_like(X, 9.), np.zeros_like(X)
        D2[ma], W2[ma] = beste, wo
        for i in range(8 if k == 0 else 7):
            naht(D2 - (.0035 + .0065 * i), W2 + i * .0011, 1.06)
    # Riegel mit Druckknöpfen, Schweißband glatt
    ri = (X * DICHTE / n < .33) & (Y * DICHTE / n > .79) & (Y * DICHTE / n < .86)
    G, H = np.where(ri, .74 + .01 * r1, G), np.where(ri, 0, H)
    laenge = 2 * math.radians(BO_W + 5) * .108
    for i in range(7):
        u = .02 + .30 * (i + .5) / 7
        e = np.hypot((X / n * DICHTE - u) / .30 * laenge, (Y / n * DICHTE - .825) / .05 * .015)
        H = np.where(ri, H + .0012 * np.sqrt(np.clip(1 - (e / .0032) ** 2, 0, 1)), H)
        G = np.where(ri & (np.abs(e - .0034) < .0006), .45, G)
    gy, gx = np.gradient(H, mm)
    Nn = np.stack([-gx, -gy, np.ones_like(gx)], 2)
    Nn = Nn / np.linalg.norm(Nn, axis=2, keepdims=True) * .5 + .5
    F = np.repeat(np.clip(G, .02, 1)[..., None], 3, 2)
    rau = np.where(ri, .55, .90)
    for art, ziel in (("farbe", F), ("relief", Nn)):
        i = bpy.data.images.load(f"{D}/logos_{art}.jpg")
        i.colorspace_settings.name = "Non-Color"
        ziel[n // 2:, n // 2:] = pixel(i)
    rau[n // 2:, n // 2:] = .62
    rau = np.repeat(rau[..., None], 3, 2)
    for a, art in ((F, "farbe"), (Nn, "relief"), (rau, "rau")):
        bild(a, f"{D}/klassisch_{art}.jpg")
    for i in list(bpy.data.images):
        bpy.data.images.remove(i)
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    bpy.context.scene.collection.objects.link(bpy.data.objects.new("klassisch", me))
    for x in list(bpy.data.meshes):
        if x != me:
            bpy.data.meshes.remove(x)
    bpy.ops.wm.save_as_mainfile(filepath=D + "/klassisch.blend", compress=True)
    if os.path.exists(D + "/klassisch.blend1"):
        os.remove(D + "/klassisch.blend1")


def netz(name, farben, logo=None, m=None):
    """Wie kappe.netz; logo = 0 … 7 (Reihenfolge in kappe_logos.LOGOS) oder None = ohne Aufnäher"""
    with bpy.data.libraries.load(kappe.ROH + "/klassisch.blend") as (_, zu):
        zu.meshes = ["klassisch"]
    bm = bmesh.new()
    bm.from_mesh(zu.meshes[0])
    bpy.data.meshes.remove(zu.meshes[0])
    if logo is not None:
        teil, uv = bm.faces.layers.int["teil"], bm.loops.layers.uv["UVMap"]
        bv = BVHTree.FromBMesh(bm)
        rund = m.col[0].length / m.col[2].length if m else 1
        bx, by, z0, NX, NY = .047, .0235, .073, 12, 5
        hit, nn, _, _ = bv.ray_cast(Vector((0, -.3, z0)), Vector((0, 1, 0)))
        nn = Vector((0, nn.y, nn.z)).normalized()
        hoch = (Vector((0, 0, 1)) - nn * nn.z).normalized()
        u0, v0 = .5 + (logo % 2) * .25, 1 - (logo // 2 + 1) * .125

        def ecke(a, b):                                  # Quadrat → abgerundetes Rechteck (Einheit halbe Höhe)
            r = .19
            x, y = a * 2, b
            ex, ey = abs(x) - (2 - r), abs(y) - (1 - r)
            if ex > 0 and ey > 0:
                w = max(ex, ey) / math.hypot(ex, ey)
                x, y = math.copysign(2 - r + ex * w, x), math.copysign(1 - r + ey * w, y)
            return x, y

        def neu(a, b, tief):
            x, y = ecke(a, b)
            # der gewölbten Front folgen: Bogenlänge statt gerader Breite
            wo = hit + Vector((x * by * (1 - .05 * x * x / 4), 0, 0)) + hoch * y * by * rund
            p, n2, _, _ = bv.ray_cast(wo + nn * .06, -nn)
            return bm.verts.new(p + n2 * tief), (u0 + (.5 + x / 4 * .985) * .25, v0 + (.5 + y / 2 * .985) * .125)
        xs = [-1, -.93] + [-.93 + 1.86 * i / (NX - 2) for i in range(1, NX - 2)] + [.93, 1]
        ys = [-1, -.86] + [-.86 + 1.72 * i / (NY - 2) for i in range(1, NY - 2)] + [.86, 1]
        G = [[neu(a, b, .0021) for b in ys] for a in xs]

        def fl(q):
            f = bm.faces.new([v for v, _ in q])
            f[teil], f.smooth = 4, True
            for l, (_, t) in zip(f.loops, q):
                l[uv].uv = t
        for i in range(NX):
            for k in range(NY):
                fl([G[i][k], G[i + 1][k], G[i + 1][k + 1], G[i][k + 1]])
        um = [(i, 0) for i in range(NX)] + [(NX, k) for k in range(NY)] + [(i, NY) for i in range(NX, 0, -1)] + [(0, k) for k in range(NY, 0, -1)]
        fuss = [(neu(xs[i], ys[k], -.0015)[0], G[i][k][1]) for i, k in um]
        for a in range(len(um)):
            b = (a + 1) % len(um)
            fl([fuss[a], fuss[b], G[um[b][0]][um[b][1]], G[um[a][0]][um[a][1]]])
    if m:
        bm.transform(m)
    return kappe.fertig(bm, name, farben)


def material(name, farbe=None):
    return kappe.material(name, farbe, "klassisch")


if __name__ == "__main__":
    aufbereiten(sys.argv[sys.argv.index("--") + 1])
