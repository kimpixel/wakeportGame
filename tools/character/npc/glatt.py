# Oberteil glaetten (figuren.py: glatt=True): An Brust und Bauchnabel ist das MakeHuman-Netz sehr dicht, dort zeichnet sich der Koerper durch
# den Stoff ab, weil das Glaetten in koerper.py an so kurzen Kanten kaum wirkt. Jede Stelle wird durch eine glatte Flaeche ersetzt, die an den
# Stoff rundherum anschliesst. Netz, UV, Gewichte und Saeume bleiben. Laeuft in fertig.py, koerper.py muss dafuer nicht neu rechnen.
import numpy as np

INNEN, AUSSEN, RING = .026, .050, .075      # m: bis INNEN nur die neue Flaeche, bis AUSSEN Uebergang, bis RING wird der Stoff abgetastet


def glaetten(o, hals, taille, sc):
    me = o.data; W = o.matrix_world; n = len(me.vertices)
    P = np.array([W @ v.co for v in me.vertices]); N0 = np.array([W.to_3x3() @ v.normal for v in me.vertices])
    teil = np.zeros(len(me.polygons), np.int32); me.attributes["teil"].data.foreach_get("value", teil)
    rand = np.zeros(n, np.float32); me.attributes["rand"].data.foreach_get("value", rand)
    innen = np.zeros(n, np.int32); me.attributes["innen"].data.foreach_get("value", innen)
    fl = np.zeros(n); da = np.zeros(n, bool)
    for p in me.polygons:
        if teil[p.index] == 1:
            i = list(p.vertices); da[i] = True; fl[i] += p.area/len(i)
    kl = np.zeros(n); kn = np.zeros(n)
    for e in me.edges:
        a, c = e.vertices; l = np.linalg.norm(P[a]-P[c]); kl[[a, c]] += l; kn[[a, c]] += 1
    kl /= np.maximum(kn, 1); da &= P[:, 1] < hals.y; vorn = N0[:, 1] < .2
    nb = [[] for _ in range(n)]
    for e in me.edges: a, c = e.vertices; nb[a].append(c); nb[c].append(a)
    brust = (P[:, 2] > hals.z-.30*sc) & (P[:, 2] < hals.z-.10*sc); bauch = (np.abs(P[:, 0]) < .012) & (P[:, 2] > taille-.03) & (P[:, 2] < hals.z-.30*sc)
    for name, wo in (("links", brust & (P[:, 0] > .05*sc)), ("rechts", brust & (P[:, 0] < -.05*sc)), ("nabel", bauch)):
        k = np.nonzero(wo & da & vorn & (rand > .03))[0]; m = P[k[np.argmin(kl[k])]].copy(); r = np.linalg.norm(P-m, axis=1)
        ring = np.nonzero(da & vorn & (r > INNEN*.9) & (r < RING) & (rand > .004))[0]
        ax = (N0[ring]*fl[ring, None]).sum(0); ax /= np.linalg.norm(ax); u = np.cross(ax, (0, 0, 1)); u /= np.linalg.norm(u); v = np.cross(ax, u)
        def basis(q):
            x, y = (q-m) @ u/RING, (q-m) @ v/RING
            return np.stack([x**a*y**c for a in range(5) for c in range(5-a)], 1)
        g = np.sqrt(fl[ring]*np.exp(-(r[ring]/.06)**2)); c = np.linalg.lstsq(basis(P[ring])*g[:, None], ((P[ring]-m) @ ax)*g, rcond=None)[0]
        # gefaltete Dreieckchen ausbreiten: jede Ecke in die Mitte ihrer Nachbarn (Rand fest), danach liegt nichts mehr uebereinander
        k = np.nonzero(da & (r < INNEN) & (innen == 0) & (rand > .004))[0]; ix = {j: i for i, j in enumerate(k)}; A = np.eye(len(k)); B = np.zeros((len(k), 3))
        for i, j in enumerate(k):
            for q in nb[j]:
                if q in ix: A[i, ix[q]] -= 1/len(nb[j])
                else: B[i] += P[q]/len(nb[j])
        P[k] = np.linalg.solve(A, B); r = np.linalg.norm(P-m, axis=1)
        zu = np.nonzero(da & (r < AUSSEN) & (innen == 0) & (rand > .004))[0]; t = np.clip((AUSSEN-r[zu])/(AUSSEN-INNEN), 0, 1); t = t*t*t*(t*(6*t-15)+10)
        t *= np.clip(rand[zu]/.015, 0, 1); d = (basis(P[zu]) @ c-(P[zu]-m) @ ax)*t; P[zu] += d[:, None]*ax
        print("GLATT", name, "Mitte", np.round(m, 3), "Ecken", len(zu), "von %.1f bis %.1f mm" % (d.min()*1000, d.max()*1000))
    WI = W.inverted()
    for i in np.nonzero(da)[0]: me.vertices[i].co = WI @ type(me.vertices[i].co)(P[i])
    me.update()


def haut_am_saum(o, uv, teil, unter, N, zmin):
    """Haut unter dem Saum des Oberteils (gleiche UV wie der Stoff, also Stofffarbe) sieht man, wo der Stoff absteht oder verrutscht ist:
    ihre UV an der Saumlinie nach aussen spiegeln, dann zeigt sie die Haut daneben. unter = Karte, wo Oberteil liegt (> -5)."""
    me = o.data; W = o.matrix_world
    weg = {}
    for p in me.polygons:
        if teil[p.index] == 0 and (W @ p.center).z > zmin:
            c = sum((np.array(uv[l].uv) for l in p.loop_indices), np.zeros(2))/p.loop_total
            weg[p.index] = unter[int(c[1]*N) % N, int(c[0]*N) % N] > -5
    an = {}                                     # Kanten zwischen verdeckter und freier Haut = Saumlinie
    for i, v in weg.items():
        li = list(me.polygons[i].loop_indices)
        for l, q in zip(li, li[1:]+li[:1]): an.setdefault(me.loops[l].edge_index, []).append((v, np.array(uv[l].uv), np.array(uv[q].uv)))
    linie = [next(x for x in k if x[0])[1:] for k in an.values() if len(k) == 2 and k[0][0] != k[1][0]]
    A = np.array([x[0] for x in linie]); D = np.array([x[1] for x in linie])-A; L = np.maximum((D*D).sum(1), 1e-12); zu = {}
    for i, v in weg.items():
        if v:
            for l in me.polygons[i].loop_indices:
                q = np.array(uv[l].uv); t = np.clip(((q-A)*D).sum(1)/L, 0, 1)[:, None]; F = A+D*t; d = ((q-F)**2).sum(1); f = F[d.argmin()]; zu[l] = f+(f-q)*.8
    for l, q in zu.items(): uv[l].uv = q
    # diese Haut etwas nach innen, sonst sticht sie durch den Stoff (bisher fiel das nicht auf, sie war stofffarben)
    kanten = [k for k, x in an.items() if len(x) == 2 and x[0][0] != x[1][0]]; S = np.array([(W @ me.vertices[j].co) for k in kanten for j in me.edges[k].vertices])
    tief = {j for i, v in weg.items() if v for j in me.polygons[i].vertices}; neu = {}
    for j in tief:
        d = np.sqrt(((S-np.array(W @ me.vertices[j].co))**2).sum(1).min()); neu[j] = me.vertices[j].co-me.vertices[j].normal*.007*min(d/.012, 1)
    for j, c in neu.items(): me.vertices[j].co = c
    me.update()
    print("HAUT am Saum", len(linie), "Kanten,", sum(weg.values()), "Flaechen gespiegelt")


def abstand_halten(o, uv, teil, stoff, haut, N, zmin):
    """Texturecken am Saum auf den naechsten sicheren Bildpunkt ziehen: Stoff 8 Punkte tief im Stoff, Haut 5 Punkte vom Stoff weg.
    Sonst lesen schmale Dreiecke an der Saumlinie die Farbe der anderen Seite (Fransen, rote Strichellinie auf der Haut)."""
    def dick(m, r):
        for _ in range(r):
            a = m.copy(); a[1:] |= m[:-1]; a[:-1] |= m[1:]; a[:, 1:] |= m[:, :-1]; a[:, :-1] |= m[:, 1:]; m = a
        return m
    gut = {1: stoff & ~dick(haut & ~stoff, 8), 0: haut & ~dick(stoff, 5)}; me = o.data; W = o.matrix_world; zahl = [0, 0]; R = 60
    for p in me.polygons:
        k = teil[p.index]
        if k > 1 or (k == 0 and (W @ p.center).z < zmin): continue
        for l in p.loop_indices:
            x, y = uv[l].uv[0]*N, uv[l].uv[1]*N; i, j = int(y), int(x)
            if not (0 <= i < N and 0 <= j < N) or gut[k][i, j]: continue
            y0, x0 = max(i-R, 0), max(j-R, 0); Y, X = np.nonzero(gut[k][y0:i+R, x0:j+R])
            if len(X) == 0: continue
            d = (X+x0+.5-x)**2+(Y+y0+.5-y)**2; q = d.argmin(); uv[l].uv = ((X[q]+x0+.5)/N, (Y[q]+y0+.5)/N); zahl[k] += 1
    print("HAUT Abstand in der Textur: Haut", zahl[0], "Stoff", zahl[1], "Ecken")
