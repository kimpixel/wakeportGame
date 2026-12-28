# Latzkleid aus Jeans ueber Shirt und Shorts (figuren.py: kleid=dict(...)), aufgerufen aus fertig.py. Eigenes Netz mit eigener Textur (gerechnet,
# keine KI): Rumpf und Rock als Ringe um den Koerper, Latz und Rueckenteil bis zur Armausschnitt-Linie, zwei Traeger mit Knoepfen.
# Der Schnitt liegt ueber der konvexen Huelle jedes Querschnitts und faellt ab der Brust gerade: nichts zeichnet sich ab.
import math, bpy, numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
V = Vector
NA = 96                                   # Punkte rundherum; a = 0 vorne (-Y), waechst zur linken Koerperseite (+X)
VA, VB, VS, VM = (.0, .60), (.62, .90), (.915, .965), (.98, .998)      # Hoehenbereiche in der Textur: Rock+Rumpf, Latz, Traeger, Metall


def s01(x, a, b):
    t = np.clip((np.asarray(x, float)-a)/(b-a), 0, 1); return t*t*(3-2*t)


def glatt(R, n, rund=True):
    for _ in range(n):
        R = (np.roll(R, 1, 1)+np.roll(R, -1, 1)+2*R)/4 if rund else R
        Q = np.pad(R, ((1, 1), (0, 0)), mode="edge"); R = (Q[:-2]+Q[2:]+2*R)/4
    return R


class Kleid:
    def __init__(s, J, body, cfg):
        s.J, s.b, me, W = J, body, body.data, body.matrix_world
        nz = J("neck_01").z; s.sc = nz/1.358; S = s.sc
        s.tief, s.vorn, s.hint = J("pelvis").z+.235*S, nz-.128*S, nz-.150*S          # Armausschnitt seitlich, Latz oben, Ruecken oben
        s.saum = J("calf_l").z-cfg["saum"]; s.huefte = J("pelvis").z-.03*S; s.cy = J("spine_02").y
        arme = {g.index for g in body.vertex_groups if g.name.split("_")[0] in ("upperarm", "lowerarm", "hand", "thumb", "index", "middle", "ring", "pinky")}
        s.arm = np.array([sum(g.weight for g in v.groups if g.group in arme) for v in me.vertices]); s.co = [W @ v.co for v in me.vertices]
        s.rumpf = BVHTree.FromPolygons(s.co, [tuple(p.vertices) for p in me.polygons if max(s.arm[i] for i in p.vertices) < .25])
        s.alles = BVHTree.FromPolygons(s.co, [tuple(p.vertices) for p in me.polygons])

    def oben(s, a):                       # Oberkante je Winkel
        a = np.abs((np.asarray(a)+math.pi) % math.tau-math.pi); g = np.degrees(a)
        v = s.tief+(s.vorn-s.tief)*(1-np.clip((g-39)/45, 0, 1)**.75)**1.7; h = s.tief+(s.hint-s.tief)*(1-np.clip((180-30-g)/52, 0, 1)**.75)**1.7
        return np.maximum(np.maximum(np.where(g < 90, v, h), 0), s.tief+.012)

    def radien(s):
        s.z = np.arange(s.vorn+.01, s.saum-.0101, -.010); s.a = np.arange(NA)*math.tau/NA; n = len(s.z); H = np.zeros((n, NA)); top = s.oben(s.a)
        for i, z in enumerate(s.z):
            r = np.zeros(NA)
            for j, a in enumerate(s.a):
                d = V((math.sin(a), -math.cos(a), 0)); c = V((0, s.cy, z)); h = s.rumpf.ray_cast(c+d*.5, -d, .5)[0]; r[j] = (h-c).length if h and z < top[j]+.012 else 0       # nur wo Kleid ist (sonst macht die Schulter es breit)
            D = s.a[:, None]-s.a[None]; st = (r[None]*np.cos(D)).max(1)                # Stuetzfunktion -> Radius der konvexen Huelle
            C = np.cos(D); H[i] = np.where(C > .05, st[None]/np.maximum(C, .05), 9).min(1)
        R = H+.009
        for i in range(n-2, -1, -1): R[i] = np.where(s.z[i] > top+.012, R[i+1], R[i])         # ueber der Oberkante: wie an der Kante
        for i in range(1, n): R[i] = np.maximum(R[i], R[i-1]-.0021)                       # faellt ab der Brust locker, nur wenig tailliert
        R = R*(1-.12*np.exp(-((s.z-s.J("spine_01").z-.005)/.055)**2)[:, None])               # leicht tailliert (das Shirt darunter faellt weg)
        R = glatt(R, 5); k = np.nonzero(s.z < s.huefte)[0][0]; tief = np.clip(s.huefte-s.z, 0, None)[:, None]
        R[k:] = np.maximum(R, R[k][None]+tief*(.105+.03*np.abs(np.sin(s.a))[None]))[k:]
        w = (tief/tief.max())**1.4; R = R+w*(.0140*np.cos(7*s.a+.6)+.0085*np.cos(11*s.a+2.1)+.007*np.sin(4*s.a))[None]      # weiche Falten zum Saum
        s.R = glatt(R, 14); s.R[k:] = np.maximum(s.R[k:], H[k:]+.010); s.R[:k] = np.maximum(s.R[:k], (H*(1-.12*np.exp(-((s.z-s.J("spine_01").z-.005)/.055)**2)[:, None]))[:k]+.011)

    def punkt(s, a, z):
        i = min(max((s.z[0]-z)/.010, 0), len(s.z)-1.001); i0 = int(i); f = i-i0; j = a/math.tau*NA; j0 = math.floor(j); g = j-j0
        r = (s.R[i0, j0 % NA]*(1-g)+s.R[i0, (j0+1) % NA]*g)*(1-f)+(s.R[i0+1, j0 % NA]*(1-g)+s.R[i0+1, (j0+1) % NA]*g)*f
        return V((math.sin(a)*r, s.cy-math.cos(a)*r, z))

    def gewicht_nah(s, p):                # Gewichte der naechsten Koerperstelle (Arme zaehlen als Schluesselbein, sonst verzieht es die Traeger)
        c, _, i, _ = s.alles.find_nearest(p); me = s.b.data; best = {}
        ns = sorted(me.polygons[i].vertices, key=lambda k: (s.co[k]-c).length)
        for k in ns:
            w = 1/((s.co[k]-c).length+.002)
            for g in me.vertices[k].groups:
                n = s.b.vertex_groups[g.group].name
                if n.split("_")[0] in ("upperarm", "lowerarm", "hand"): n = "clavicle_"+n[-1]
                best[n] = best.get(n, 0)+g.weight*w
        t = sum(best.values()); return {n: w/t for n, w in best.items()}

    def bauen(s):
        s.radien(); vs, uv, u2, gw, fs, fu = [], [], [], [], [], []
        J = s.J; rz = J("pelvis").z
        def rock(p):                      # unter der Huefte: Becken und beide Oberschenkel, dazwischen weich
            k = float(1-s01(p.z, rz-.17*s.sc, rz+.02))*.90; l = float(s01(p.x, -.11, .11)); return {"pelvis": 1-k, "thigh_l": k*l, "thigh_r": k*(1-l)}
        def gew(p):
            t = float(s01(p.z, rz+.0, rz+.10)); w = {}
            if t < 1:
                for n, x in rock(p).items(): w[n] = w.get(n, 0)+x*(1-t)
            if t > 0:
                for n, x in s.gewicht_nah(p).items(): w[n] = w.get(n, 0)+x*t
            return w
        def st(p):                        # UV2 fuer ClothSim: Schlauch 0, ab Huefte frei
            w = math.atan2(p.x, -(p.y-J("spine_01").y)); return (.01+.98*((w/math.tau) % 1), min(max((s.huefte+.02-p.z)/(s.huefte+.02-s.saum), 0), 1))
        def gitter(P, uvs, ring, aussen=True):
            o = len(vs); m, n = len(P), len(P[0])
            for r in P:
                for p in r: vs.append(p); u2.append(st(p)); gw.append(None)
            for i in range(m-1):
                for j in range(n if ring else n-1):
                    k = (j+1) % n; f = (o+i*n+j, o+i*n+k, o+(i+1)*n+k, o+(i+1)*n+j); q = [uvs[i][j], uvs[i][j+1], uvs[i+1][j+1], uvs[i+1][j]]
                    if not aussen: f, q = f[::-1], q[::-1]
                    fs.append(f); fu.append(q)
            return o
        zl = np.concatenate([np.linspace(s.saum, s.huefte, 17), np.linspace(s.huefte, s.tief, 10)[1:]]); T = np.linspace(0, 1, 12); top = s.oben(s.a)
        PA = [[s.punkt(a, z) for a in s.a] for z in zl]; UA = [[(j/NA, VA[0]+.004+(z-s.saum)/(s.tief-s.saum)*(VA[1]-VA[0]-.004)) for j in range(NA+1)] for z in zl]
        PB = [[s.punkt(a, s.tief+t*(top[j]-s.tief)) for j, a in enumerate(s.a)] for t in T]; UB = [[(j/NA, VB[0]+t*(VB[1]-VB[0])) for j in range(NA+1)] for t in T]
        P = PA+PB[1:]; no = []            # Normalen fuer die Innenseite
        for i in range(len(P)):
            r = []
            for j in range(NA):
                d = (P[i][(j+1) % NA]-P[i][j-1]).cross(P[min(i+1, len(P)-1)][j]-P[max(i-1, 0)][j]); r.append(d.normalized() if d.length > 1e-9 else V((math.sin(s.a[j]), -math.cos(s.a[j]), 0)))
            no.append(r)
        gitter(PA, UA, True); gitter(PB, UB, True); na = len(fs); I = [[p-n*.0035 for p, n in zip(r, q)] for r, q in zip(P, no)]; nA = len(PA)
        gitter(I[:nA], UA, True, False); gitter(I[nA-1:], UB, True, False)
        gitter([I[0], PA[0]], [UA[0], UA[0]], True); gitter([PB[-1], I[-1]], [UB[-1], UB[-1]], True)
        ho = BVHTree.FromPolygons(list(s.co)+vs, [tuple(p.vertices) for p in s.b.data.polygons]+[tuple(i+len(s.co) for i in f) for f in fs[:na]])       # Koerper und Aussenseite des Kleids
        nk = len(vs); s.bahn = []
        # Traeger: von der Latzecke ueber die Schulter zum Rueckenteil, immer auf der Flaeche darunter
        for sd in (1, -1):
            pf, pb = s.punkt(sd*math.radians(28) % math.tau, s.vorn-.030), s.punkt((math.pi-sd*math.radians(15)) % math.tau, s.hint-.035); C = V((0, s.cy, s.vorn-.05)); xs = sd*.088*s.sc
            wf, wb = math.atan2(pf.z-C.z, -(pf.y-C.y)), math.atan2(pb.z-C.z, -(pb.y-C.y)); wb += math.tau if wb < wf else 0; n = 72; b = .0165*s.sc; B5 = (-1, -.5, 0, .5, 1); ds, xm, ro = [], [], np.zeros((n+1, 5))
            for k in range(n+1):              # fuenf Bahnen nebeneinander, je Bahn der Abstand von der Mitte C
                f = k/n; w = wf+(wb-wf)*f; x = pf.x+(xs-pf.x)*float(s01(f, 0, .42)) if f < .5 else xs+(pb.x-xs)*float(s01(f, .55, 1)); d = V((0, -math.cos(w), math.sin(w))); ds.append(d); xm.append(x)
                for j, e in enumerate(B5): h = ho.ray_cast(V((x+e*b, C.y, C.z))+d*.24, -d, .24)[0]; ro[k, j] = (h-V((x+e*b, C.y, C.z))).length if h else ro[k-1, j]
            g = np.max([np.pad(ro, ((3, 3), (0, 0)), mode="edge")[i:i+n+1] for i in range(7)], 0)          # Huelle, damit der Traeger die Latzkante weich ueberbrueckt
            for _ in range(8): q = np.pad(g, ((1, 1), (0, 0)), mode="edge"); g = (q[:-2]+q[2:]+2*g)/4
            g = np.maximum(g, ro); q = np.pad(g, ((0, 0), (1, 1)), mode="edge"); g = np.maximum((q[:, :-2]+q[:, 2:]+2*g)/4, ro)+.0090
            O = [[V((xm[k]+e*b, C.y, C.z))+ds[k]*g[k, j] for j, e in enumerate(B5)] for k in range(n+1)]; U = [[p-ds[k]*.006 for p in O[k]] for k in range(n+1)]; mi = [r[2] for r in O]; s.bahn += mi
            if sd < 0: O, U = [r[::-1] for r in O], [r[::-1] for r in U]
            L = sum((mi[i+1]-mi[i]).length for i in range(n)); uo = [[(k/n*L/1.3+(.5 if sd < 0 else 0), VS[0]+(VS[1]-VS[0])*e/4) for e in range(5)] for k in range(n+1)]
            gitter(O, uo, False); gitter([[r[0] for r in U], [r[0] for r in O]], [[q[0] for q in uo]]*2, False, False); gitter([[r[4] for r in O], [r[4] for r in U]], [[q[4] for q in uo]]*2, False, False)
            gitter([U[0], O[0]], [uo[0]]*2, False); gitter([O[-1], U[-1]], [uo[-1]]*2, False)
            m = mi[3]; _, nn, _, _ = ho.find_nearest(m); q = nn.cross(V((0, 0, 1))).normalized(); w = nn.cross(q); KN = 14           # Knopf: flache Scheibe mit gewoelbter Mitte
            ring = lambda r, h: [m+nn*h+(q*math.cos(k*math.tau/KN)+w*math.sin(k*math.tau/KN))*r for k in range(KN)]; mu = lambda f: [(.1+.8*f, VM[0]+(VM[1]-VM[0])*.5)]*(KN+1)
            gitter([ring(.0095, .001), ring(.0095, .0055), ring(.0075, .0066), ring(.0055, .0058), ring(.0008, .0064)], [mu(0), mu(.25), mu(.6), mu(.4), mu(.9)], True, True)
        me = bpy.data.meshes.new("kleid"); me.from_pydata(vs, [], fs); o = bpy.data.objects.new("kleid", me); bpy.context.scene.collection.objects.link(o)
        for n, qs in (("UVMap", fu), ("stoff", None)):
            l = me.uv_layers.new(name=n).data
            for p, q in zip(me.polygons, fu):
                for i, li in enumerate(p.loop_indices): l[li].uv = q[i] if qs else (u2[p.vertices[i]][0], 1-u2[p.vertices[i]][1])      # glTF dreht V um
        s.drehen(me, ho, nk)
        for p in me.polygons: p.use_smooth = True
        for i, p in enumerate(vs):
            for n, w in (gew(p) if i < nk else s.gewicht_nah(p)).items():
                if w > .004: (o.vertex_groups.get(n) or o.vertex_groups.new(name=n)).add([i], w, "REPLACE")
        s.weich(o, len(vs)); print("KLEID Ecken", len(vs), "Saum", round(s.saum, 3)); return o

    def drehen(s, me, ho, ab):            # Traeger und Knoepfe: Flaechen, die nach innen zeigen, umdrehen; schmale Raender zeigen von der Traegermitte weg
        import bmesh
        bm = bmesh.new(); bm.from_mesh(me); fl = [f for f in bm.faces if min(v.index for v in f.verts) >= ab]
        for f in fl:
            c = f.calc_center_median(); _, n, _, _ = ho.find_nearest(c); f.normal_update()
            q = f.normal.dot(n); m = min(s.bahn, key=lambda p: (p-c).length_squared)
            if q < -.5 or abs(q) <= .5 and (c-m).length > .010*s.sc and f.normal.dot(c-m) < 0: f.normal_flip()
        bm.to_mesh(me); bm.free()

    def weich(s, o, n):                   # Gewichte ueber Nachbarn glaetten (kein Knick zwischen Rumpf und Rock, keine ausgefransten Traeger)
        me = o.data; G = len(o.vertex_groups); W = np.zeros((len(me.vertices), G))
        for v in me.vertices:
            for g in v.groups: W[v.index, g.group] = g.weight
        E = np.array([e.vertices for e in me.edges]); d = np.bincount(E.ravel(), minlength=len(W))[:, None]
        ort = np.unique(np.round(np.array([v.co for v in me.vertices][:n]), 5), axis=0, return_inverse=True)[1].ravel(); zahl = np.bincount(ort)[:, None]      # doppelte Ecken an den Naehten gleich halten, sonst klafft dort ein Spalt
        for _ in range(10):
            A = np.zeros_like(W); np.add.at(A, E[:, 0], W[E[:, 1]]); np.add.at(A, E[:, 1], W[E[:, 0]]); W[:n] = (.5*W+.5*A/np.maximum(d, 1))[:n]; M = np.zeros((len(zahl), G)); np.add.at(M, ort, W[:n]); W[:n] = (M/zahl)[ort]
        for v in me.vertices:
            r = np.argsort(-W[v.index])[:4]; t = W[v.index, r].sum()
            for g in range(G):
                if g in r and W[v.index, g] > .003: o.vertex_groups[g].add([v.index], W[v.index, g]/t, "REPLACE")
                else: o.vertex_groups[g].remove([v.index])

    def shorts_enger(s, teil):            # Shorts unterm Rock dicht ans Bein, sonst stechen sie beim Gehen durch
        me = s.b.data; Wi = s.b.matrix_world.inverted(); vs = {i for p in me.polygons if teil[p.index] == 2 for i in p.vertices}
        for i in vs:
            c = s.co[i]; sx = 1 if c.x > 0 else -1; a, k = s.J("thigh_l"), s.J("calf_l"); f = min(max((a.z-c.z)/(a.z-k.z), 0), 1); m = a.lerp(k, f); w = float(1-s01(c.z, a.z-.02, a.z+.10))
            q = V((sx*m.x, m.y, c.z)); d = c-q; r = d.length; me.vertices[i].co = Wi @ (c-d*(min(.022, r*.22)/max(r, 1e-4))*(.35+.65*w))

    def verdeckt(s, p):                   # Shirt so weit unter dem Kleid, dass man es nie sieht
        return p.z < float(s.oben(math.atan2(p.x, -(p.y-s.cy))))-.035

    def textur(s, w=2048, h=1024):        # Jeans: Koeper, Waschung, helle Kanten, Doppelnaehte
        rng = np.random.default_rng(4); Y, X = np.mgrid[0:h, 0:w]; u = (X+.5)/w; v = (Y+.5)/h
        def rausch(ny, nx):               # weiches Rauschen, rundherum nahtlos
            G = rng.standard_normal((ny+1, nx)); y = v*ny; x = u*nx; y0 = np.minimum(y.astype(int), ny-1); x0 = x.astype(int); fy = y-y0; fx = x-x0; fy = fy*fy*(3-2*fy); fx = fx*fx*(3-2*fx)
            return (G[y0, x0 % nx]*(1-fx)+G[y0, (x0+1) % nx]*fx)*(1-fy)+(G[y0+1, x0 % nx]*(1-fx)+G[y0+1, (x0+1) % nx]*fx)*fy
        koeper = np.where((X+Y*2) % 6 < 3, .5, -.5); faden = rng.standard_normal((1, w))*.6+rausch(12, w//3)*.5; L = .055*koeper+.040*faden+.030*rng.standard_normal((h, w))+.05*rausch(6, 9)+.035*rausch(20, 30)
        a = (u*math.tau+math.pi) % math.tau-math.pi; g = np.abs(np.degrees(a)); hell = np.zeros((h, w)); naht = np.zeros((h, w)); dunkel = np.zeros((h, w)); px = 1.3/w
        def linie(d, wo, m, b=.0011):     # Steppnaht: gestrichelt entlang m (Meter)
            naht[:] = np.maximum(naht, wo*(np.abs(d) < b)*((m/.0042) % 1 < .72)); dunkel[:] = np.maximum(dunkel, wo*np.exp(-(d/.0028)**2)*.5)
        A = v < (VA[1]+VB[0])/2; z = s.saum+(v-VA[0]-.004)/(VA[1]-VA[0]-.004)*(s.tief-s.saum); B = ~A&(v < (VB[1]+VS[0])/2); m = u*1.25
        hell += A*(.16*np.exp(-((z-(s.huefte-.14))/.13)**2)*np.exp(-((g-28)/24)**2)+.13*np.exp(-((z-s.saum)/.007)**2)+.05*np.exp(-((z-s.saum-.026)/.006)**2)*(1+rausch(30, 160)))
        linie(z-s.saum-.022, A, m); linie(z-s.saum-.019, A, m+.002)
        for q in (90.,): linie((g-q-1.0)*.0032, A, z); linie((g-q+1.2)*.0032, A, z+.002); dunkel += A*(np.abs(g-q) < .35)*.8
        top = s.oben(a); da = .01; st = np.abs(s.oben(a+da)-s.oben(a-da))/(2*da*.15); t = np.clip((v-VB[0])/(VB[1]-VB[0]), 0, 1); d = (1-t)*(top-s.tief)/np.sqrt(1+st**2)
        lauf = m+np.where(st > 1, z*0+t*.3, 0); hell += B*.15*np.exp(-(d/.004)**2)
        linie(d-.006, B, lauf); linie(d-.009, B, lauf+.002); platt = B&((g < 38)|(g > 152)); linie(d-.040, platt, m); hell += platt*.05*np.exp(-((d-.042)/.004)**2)
        S = (v >= (VB[1]+VS[0])/2)&(v < (VS[1]+VM[0])/2); q = np.clip((v-VS[0])/(VS[1]-VS[0]), 0, 1); e = np.minimum(q, 1-q)*.033; hell += S*.13*np.exp(-(e/.0025)**2); linie(e-.0045, S, u*1.3)
        ti = np.clip((s.huefte-z)/(s.huefte-s.saum), 0, 1)**1.2; L += A*ti*.075*(np.cos(7*u*math.tau+.6)+.6*np.cos(11*u*math.tau+2.1))       # Falten: Taeler dunkler
        hell_ = np.array([.62, .73, .84]); C = np.array([.235, .385, .570])*(1+L*1.5)[..., None]; C = C+(hell_-C)*np.clip(hell, 0, .6)[..., None]; C *= (1-.35*np.clip(dunkel, 0, 1))[..., None]
        C = C*(1-naht[..., None]*.8)+np.array([.76, .62, .40])*naht[..., None]*.8; M = v >= (VS[1]+VM[0])/2; C[M] = (np.array([.44, .36, .23])*(.55+.9*np.abs(u-.1))[..., None])[M]
        return np.clip(C, 0, 1).astype(np.float32)
