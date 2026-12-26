# Gehen/Rennen: Meshy-Clips (geh_basis.glb, renn_basis.glb im Ordner gang/) auf das MakeHuman-Skelett uebertragen -> assets/poses/gang.json
# Ein Schrittzyklus = 32 Bilder, Phase 0 = linker Fuss ganz vorne. Aufruf ueber npc.sh gang: ... --python gang.py -- <repo> <arbeitsordner>
import bpy,sys,os,math,json,numpy as np
from mathutils import Matrix,Vector,Quaternion
ROOT,d=sys.argv[sys.argv.index("--")+1:]; V3=Vector; FPS=30; M=32
sys.path.insert(0,ROOT+"/tools/character/npc"); from rig import Rig,finger
MAP={"pelvis":"Hips","spine_01":"Spine02","spine_02":"Spine01","spine_03":"Spine","neck_01":"neck","head":"Head"}
for s,S in(("l","Left"),("r","Right")): MAP.update({f"clavicle_{s}":S+"Shoulder",f"upperarm_{s}":S+"Arm",f"lowerarm_{s}":S+"ForeArm",f"hand_{s}":S+"Hand",f"thigh_{s}":S+"UpLeg",f"calf_{s}":S+"Leg",f"foot_{s}":S+"Foot",f"ball_{s}":S+"ToeBase"})
bpy.ops.wm.read_factory_settings(use_empty=True); sc=bpy.context.scene; sc.render.fps=FPS
def lade(n):
    b0=set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=f"{d}/gang/{n}.glb"); sc.render.fps=FPS
    a=next(o for o in bpy.data.objects if o.type=="ARMATURE" and o not in b0); r=a.animation_data.action.frame_range; W=a.matrix_world
    rest={b.name:(W@b.matrix_local).to_3x3().normalized() for b in a.data.bones}; hip=W@a.data.bones["Hips"].head_local; F=[]
    for f in range(int(r[0]),int(round(r[1]))+1):
        sc.frame_set(f); F.append(({o:((W@a.pose.bones[x].matrix).to_3x3().normalized()@rest[x].inverted()).to_quaternion() for o,x in MAP.items()},(W@a.pose.bones["Hips"].head)-hip,(W@a.pose.bones["LeftFoot"].head).y-(W@a.pose.bones["RightFoot"].head).y))
    for o in set(bpy.data.objects)-b0: bpy.data.objects.remove(o)
    return F
b0=set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=ROOT+"/assets/characters/rider.glb"); R=Rig(next(o for o in bpy.data.objects if o.type=="ARMATURE" and o not in b0))
OUT={}
ROH={}
def misch(x,y,w):
    B=[]
    for p,q in zip(x,y):
        D={k:p[0][k].to_quaternion().slerp(q[0][k].to_quaternion(),w).to_matrix() for k in MAP}; pel=p[1].lerp(q[1],w); G,DD=R.solve(D,pel); B.append([D,pel,G,DD])
    return B
for n in("geh_basis","renn_basis"):
    F=lade(n); N=len(F); run=n.startswith("renn"); q=[x[2] for x in F]; q=np.array(q)-np.mean(q)
    dist=lambda i,j:sum(1-abs(F[i][0][k].dot(F[j][0][k])) for k in MAP)
    lo,hi=(14,27) if run else (24,46); best=min((dist(a,a+L)+.02*abs(2*L-lo-hi)/hi*0,a,L) for L in range(lo,hi) for a in range(0,max(1,N-L)) if a+L<N); _,a,L=best
    per=L
    def P(t):   # Haltung an der Stelle t (Bilder ab a), Naht: linear verteilter Restfehler
        i=int(t); k=t-i; j=min(a+i,N-1); j1=min(j+1,N-1); w=t/L
        r={o:F[j][0][o].slerp(F[j1][0][o],k) for o in MAP}; p=F[j][1].lerp(F[j1][1],k)
        for o in MAP: e=F[a][0][o]@F[a+L][0][o].inverted(); r[o]=Quaternion().slerp(e if e.w>0 else -e,w)@r[o]
        return r,p+(F[a][1]-F[a+L][1])*w
    A=[]
    for i in range(M):
        r,p=P(i*L/M); D={k:x.to_matrix() for k,x in r.items()}; pel=R.rest["pelvis"].translation+p; G,DD=R.solve(D,pel); A.append([D,pel,G,DD])
    k0=min(range(M),key=lambda i:A[i][2]["foot_l"].translation.y-A[i][2]["foot_r"].translation.y); A=A[k0:]+A[:k0]
    if run: A=misch(ROH["geh_basis"],A,.72)      # lockerer Lauf statt Sprint
    else: ROH[n]=[[dict(x[0]),x[1].copy()] for x in A]
    my=np.mean([x[1].y for x in A])-R.rest["pelvis"].translation.y; rb=R.rest["ball_l"].translation.z; ra=R.rest["foot_l"].translation.z
    def tief(G,s): h=(G["foot_"+s]@(R.rest["foot_"+s].inverted()@(R.rest["foot_"+s].translation+V3((0,.055,-ra))))).z; return min(G["ball_"+s].translation.z-rb,h)
    # Schraeglage: Hoehe der Sohle ueber dem Weg nach hinten im Stand (beide Fuesse) -> ganze Figur geradedrehen
    ges=0
    for _ in range(6):
        X=[];
        for s,o in(("l",0),("r",M//2)):
            for i in (range(3,9) if run else range(3,14)):
                g=A[(i+o)%M][2]; X.append((s,g["ball_"+s].translation.y,tief(g,s)))
        num=den=0
        for s in "lr":
            u=np.array([x[1] for x in X if x[0]==s]); h=np.array([x[2] for x in X if x[0]==s]); num+=((u-u.mean())*(h-h.mean())).sum(); den+=((u-u.mean())**2).sum()
        th=math.atan(num/den); ges+=th; Q=Matrix.Rotation(-th,3,"X")
        for x in A: x[0]={k:Q@y for k,y in x[0].items()}; x[2],x[3]=R.solve(x[0],x[1])
    OBEN=("spine","neck","head","clav","upperarm","lowerarm","hand"); Q=Matrix.Rotation(ges*(.35 if run else .85),3,"X")     # Oberkoerper bleibt aufrecht
    for x in A: x[0]={k:Q@y if k.startswith(OBEN) else y for k,y in x[0].items()}; x[2],x[3]=R.solve(x[0],x[1])
    print("SCHRAEG",n,"%.1f Grad"%math.degrees(ges))
    # Boden: tiefste Sohle auf 0 (beim Rennen gibt es Flugphasen)
    zs=sorted(min(tief(x[2],"l"),tief(x[2],"r")) for x in A); dz=-zs[2]
    for x in A: x[1]=x[1]+V3((0,-my,dz)); x[2],x[3]=R.solve(x[0],x[1])
    dt=per/M/FPS; vs=[]; con={}
    for s in "lr":
        b=[x[2]["ball_"+s].translation for x in A]; con[s]=[tief(A[i][2],s)<.03 and b[(i+1)%M].y>b[i-1].y for i in range(M)]
        vs+=[(b[(i+1)%M].y-b[i-1].y)/2/dt for i in range(M) if con[s][i] and con[s][i-1] and con[s][(i+1)%M]]
    v=float(np.median(vs)) if vs else 1; vb=v*dt; sl=[[],[]]; mx=0
    for s in "lr":
        ank=[x[2]["foot_"+s].translation.copy() for x in A]; bal=[x[2]["ball_"+s].translation.copy() for x in A]; off=[V3((0,0,0))]*M
        st=[i for i in range(M) if con[s][i] and not con[s][i-1]]; best=[]
        for a0 in st:
            I=[a0]
            while con[s][(I[-1]+1)%M] and len(I)<M: I.append((I[-1]+1)%M)
            if len(I)>len(best): best=I
        I=best; con[s]=[i in I for i in range(M)]; m=len(I)//2; ref=bal[I[m]]
        for k,i in enumerate(I): off[i]=V3(((ref.x-bal[i].x)*.7,ref.y+vb*(k-m)-bal[i].y,-min(0,tief(A[i][2],s))))
        for e,dr in((I[0],-1),(I[-1],1)):
            for k in range(1,7):
                j=(e+dr*k)%M
                if con[s][j]: break
                t=1-k/7; off[j]=off[e]*(t*t*(3-2*t))
        for i in range(M):
            if con[s][i] and con[s][(i+1)%M]:
                sl[0].append(abs(bal[(i+1)%M].y-bal[i].y-vb)/dt); sl[1].append(abs(bal[(i+1)%M].y+off[(i+1)%M].y-bal[i].y-off[i].y-vb)/dt)
        mx=max(mx,max(o.length for o in off)); 
        for i,x in enumerate(A): x.append({}) if len(x)==4 else None; x[4][s]=ank[i]+off[i]
    fr=[]
    for D,pel,G,DD,T in A:
        D=dict(D)
        for s in "lr":
            K=G["calf_"+s].translation; R.ik(G,DD,D,("thigh_"+s,"calf_"+s,"foot_"+s),T[s],K+(K-(G["thigh_"+s].translation+G["foot_"+s].translation)/2)*3+V3((0,-.15,0)))
        G2,D2=R.solve(D,pel); finger(R,D,D2,.75 if run else .5); 
        qq={k:x.to_quaternion() for k,x in D.items()}; fr.append({"p":[round(pel.x,4),round(pel.z,4),round(-pel.y,4)],"b":{k:[round(x.x,4),round(x.z,4),round(-x.y,4),round(x.w,4)] for k,x in qq.items()}})
    jump=max(math.degrees((lambda w:min(w,2*math.pi-w))(Quaternion((f1["b"][k][3],*f1["b"][k][:3])).rotation_difference(Quaternion((f2["b"][k][3],*f2["b"][k][:3]))).angle)) for f1,f2 in((fr[i-1],fr[i]) for i in range(M)) for k in MAP)
    ends={s:next((i for i in range(M) if con[s][i] and not con[s][i-1]),0)/M for s in "lr"}
    OUT[n]={"speed":round(v,3),"stride":round(v*per/FPS,3),"down":ends,"frames":fr}
    print("GANG",n,"Start",a,"Takt",per,"Tempo %.2f"%v,"Schrittlaenge %.2f"%(v*per/FPS),"Gleiten %.2f->%.2f"%(np.mean(sl[0]),np.mean(sl[1])),"Korrektur max %.3f"%mx,"max Drehung/Bild %.0f"%jump,"Kontakt","".join("#" if c else "." for c in con["l"]),"".join("#" if c else "." for c in con["r"]))
json.dump({"gehen":OUT["geh_basis"],"rennen":OUT["renn_basis"]},open(os.environ.get("NPC_ZIEL",ROOT+"/assets/poses")+"/gang.json","w"),separators=(",",":"))
