# Haarknoten im Nacken mit heraushaengenden Enden und losen Straehnen im Gesicht (figuren.py: extras "haarknoten"), aufgerufen aus fertig.py.
# Grundlage ist das MakeHuman-Haar ponytail01 (CC0): die glatt zurueckgebundenen Haare bleiben, der Zopf faellt weg. Knoten und Straehnen
# liegen auf den Zopf-Straehnen derselben Textur.
import math, bmesh, numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
V = Vector
VOLL = (.462, .505, .10, .33)             # u0, u1, v0, v1: dichte Mitte des Zopfs
SPITZE = ((.452, .520, .015, .33), (.012, .085, .02, .36), (.868, .912, .03, .30), (.808, .840, .03, .33))      # Straehnen mit ausgefranstem Ende


def knoten(h, haut, ey, kinn, senken=.034):
    """h = Haarnetz, haut = BVH des Koerpers (Welt), ey = Augenmitte, kinn = Hoehe des Kinns"""
    W = h.matrix_world; WI = W.inverted(); bm = bmesh.new(); bm.from_mesh(h.data); bm.transform(W); uv = bm.loops.layers.uv.active; dl = bm.verts.layers.deform.verify(); hd = h.vertex_groups["head"].index
    offen, weg = set(bm.verts), []
    while offen:                          # zusammenhaengende Teile; der Zopf haengt tief und sitzt hinten
        st = [offen.pop()]; k = []
        while st:
            x = st.pop(); k.append(x)
            for e in x.link_edges:
                o = e.other_vert(x)
                if o in offen: offen.discard(o); st.append(o)
        if min(v.co.z for v in k) < ey.z-.14 and min(v.co.y for v in k) > ey.y+.10: weg += k
    zo = [v for v in weg if v.co.z > max(q.co.z for q in weg)-.02]; an = sum((v.co for v in zo), V())/len(zo); bmesh.ops.delete(bm, geom=weg, context="VERTS")
    mitte = V((0, an.y-.10, an.z-.02))
    for v in bm.verts:                    # Ansatz des Zopfs weiter hinunter Richtung Nacken ziehen, dabei auf dem Kopf bleiben
        d2 = (v.co-an).length_squared; g = math.exp(-d2/(2*.045**2))*senken
        if g > .0008:
            r0 = haut.find_nearest(v.co); ab = max((v.co-r0[0]).dot(r0[1]), .002); q = v.co-V((0, 0, g)); d = (q-mitte).normalized(); t = haut.ray_cast(mitte+d*.4, -d)[0]
            if t: v.co = t+d*min(ab, .012)
    p0 = an-V((0, 0, senken)); d = (p0-mitte).normalized(); t = haut.ray_cast(mitte+d*.4, -d)[0]; c = t+d*.030; rng = np.random.default_rng(7)

    def netz(P, U, zu=False):
        vs = [[bm.verts.new(p) for p in r] for r in P]
        for r in vs:
            for v in r: v[dl][hd] = 1.0
        n = len(P[0])
        for i in range(len(P)-1):
            for j in range(n if zu else n-1):
                k = (j+1) % n; f = bm.faces.new((vs[i][j], vs[i][k], vs[i+1][k], vs[i+1][j])); f.smooth = True
                for l, q in zip(f.loops, (U[i][j], U[i][j+1], U[i+1][j+1], U[i+1][j])): l[uv].uv = q

    def strang(pts, r, dreh, u0):         # dicke, etwas flache Straehne; Haare laufen laengs
        n = len(pts); m = 10; P, U = [], []; a0 = None
        for i, p in enumerate(pts):
            t = (pts[min(i+1, n-1)]-pts[max(i-1, 0)]).normalized(); a = (p-c).cross(t).normalized() if a0 is None else (a0-t*a0.dot(t)).normalized(); a0 = a; b = t.cross(a); f = i/(n-1); w = dreh*f
            k = r*(.55+.45*math.sin(math.pi*min(max(f, .04), .96))**.5); vv = VOLL[2]+(VOLL[3]-VOLL[2])*abs((f*2.2+u0) % 2-1)
            P.append([p+(a*math.cos(q)*1.15+b*math.sin(q)*.8)*k for q in (w+j*math.tau/m for j in range(m))]); U.append([(VOLL[0]+(VOLL[1]-VOLL[0])*abs(j/m*2-1), vv) for j in range(m+1)])
        netz(P, U, True)

    ax = (d+V((0, 0, .12))).normalized(); e1 = ax.cross(V((0, 0, 1))).normalized(); e2 = ax.cross(e1)
    for k, (R, r, h0, n0, s) in enumerate(((.0235, .0135, -.013, 1.25, 0), (.0215, .0130, .001, 1.2, 2.2), (.0135, .0120, .011, 1.1, 4.1), (.0245, .0085, -.004, .8, 5.3))):   # Windungen
        pts = []
        for i in range(27):
            f = i/26; w = s+f*n0*math.tau; q = R*(1+.10*math.sin(3*w+k))*(1-.25*f*(k == 2)); pts.append(c+e1*math.cos(w)*q*1.05+e2*math.sin(w)*q+ax*(h0+.0055*math.sin(2*w+k*1.7)))
        strang(pts, r, 1.5, k*.37)
    strang([c-ax*.026+e1*.004, c-ax*.010, c+ax*.006, c+ax*.016+e2*.004], .0165, .5, .2)          # Mitte, damit man nicht durchschaut

    def band(pts, breit, aus, sp, spitz=.35):    # Haarkarte: leicht gewoelbtes Band, Ende duenn
        n = len(pts); P, U = [], []; u0, u1, v0, v1 = sp
        for i, p in enumerate(pts):
            f = i/(n-1); t = (pts[min(i+1, n-1)]-pts[max(i-1, 0)]).normalized(); o = aus(p); o = (o-t*o.dot(t)).normalized(); q = t.cross(o); w = breit*(1-(1-spitz)*max(0, f-.45)/.55)*(.75+.25*min(1, f*5))
            P.append([p+q*w*e-o*w*.35*e*e*2 for e in (-.5, 0, .5)]); U.append([(u0+(u1-u0)*e, v1+(v0-v1)*f) for e in (0, .5, 1)])
        netz(P, U)

    def bogen(a, b_, e, n=12): return [a*(1-t)**2+b_*2*t*(1-t)+e*t*t for t in (i/(n-1) for i in range(n))]
    for k in range(9):                    # Enden, die aus dem Knoten haengen
        w = -1.15+2.3*k/8+rng.uniform(-.12, .12); s = math.sin(w); L = rng.uniform(.075, .125)*(1-.25*abs(s)); a = c+e1*s*.020+ax*rng.uniform(-.002, .014)-V((0, 0, .012))
        kn = a+ax*rng.uniform(.018, .034)+V((s*.018, 0, -.012)); e = a+V((s*rng.uniform(.018, .036), rng.uniform(.004, .022), -L)); band(bogen(a, kn, e), rng.uniform(.013, .022), lambda p: ax, SPITZE[k % 4])
    for k in range(3):                    # zwei, drei kurze Spitzen nach oben/zur Seite
        w = (-1.0, .75, 1.9)[k]; o = e1*math.sin(w)+e2*-math.cos(w); o = o if o.z > -.2 else -o; band(bogen(c+o*.018, c+o*.040+ax*.010, c+o*.050+ax*.022-V((0, 0, .008)), 8), .010, lambda p: ax, SPITZE[k % 3+1])
    for sd in (1, -1):                    # kinnlange Straehnen neben dem Gesicht, je drei versetzte Karten
        for k, (vor, breit, lang, aussen) in enumerate(((0, .0095, 0, .000), (.008, .0065, .014, .003), (-.008, .0060, -.016, .004))):
            z0 = ey.z+.062-.004*k; x0 = sd*(.038+.006*k); q = haut.ray_cast(V((x0, ey.y-.3, z0)), V((0, 1, 0)))[0]
            if q is None: continue
            a = q+V((0, .006, .003)); n = 16; pts = []; ze = kinn-.004-lang-(0 if sd > 0 else .010); ys = ey.y+.027-vor
            for i in range(n):
                f = i/(n-1); z = a.z+(ze-a.z)*f; y = a.y+(ys-a.y)*(1-(1-min(f*1.7, 1))**2)-.010*max(0, f-.55); hit = haut.ray_cast(V((sd*.3, y, z)), V((-sd, 0, 0)))[0]
                x = max(abs(hit.x) if hit else 0, .058 if z < ey.z-.02 else 0)+.0045+aussen+.006*math.sin(math.pi*min(f*1.15, 1))+.0025*math.sin(f*9+k*2+sd); pts.append(V((sd*x, y, z)) if i else a.copy())
            for _ in range(4): pts = [pts[0]]+[(pts[i-1]+pts[i]*2+pts[i+1])/4 for i in range(1, n-1)]+[pts[-1]]
            band(pts, breit, lambda p, sd=sd: V((sd*.85, -.5, .1)), SPITZE[(k*2+(sd > 0)) % 4], .45)
    bm.transform(WI); bm.to_mesh(h.data); bm.free(); h.data.update(); return c
