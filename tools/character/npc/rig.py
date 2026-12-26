# MakeHuman-Skelett ausserhalb von Blenders Pose-System rechnen: Haltung aus Drehungen je Knochen, Zwei-Knochen-IK, lockere Finger (fuer gang.py)
import math, bpy
from mathutils import Matrix, Vector
class Rig:
    def __init__(s,arm):
        s.a=arm; s.B=arm.data.bones; s.order=[b.name for b in s.B]; s.rest={b.name:b.matrix_local.copy() for b in s.B}; s.par={b.name:b.parent.name if b.parent else None for b in s.B}
        arm.animation_data_create(); arm.animation_data.action=bpy.data.actions.new(arm.name)
        for p in arm.pose.bones: p.rotation_mode="QUATERNION"
    def solve(s,D,pel):          # D = Drehung gegen Ruhe je Knochen (3x3), sonst vom Elternknochen
        G={};DD={}
        for n in s.order:
            p=s.par[n]; r=s.rest[n]
            if n=="Root": G[n]=r.copy(); DD[n]=Matrix.Identity(3); continue
            DD[n]=D.get(n,DD[p])
            pos=pel if n=="pelvis" else G[p]@(s.rest[p].inverted()@r.translation)
            G[n]=Matrix.Translation(pos)@(DD[n]@r.to_3x3()).to_4x4()
        return G,DD
    def ik(s,G,DD,D,k,ziel,pol):  # k = (oben, mitte, Ende)
        A,B,C=(G[n].translation.copy() for n in k); la=(s.rest[k[1]].translation-s.rest[k[0]].translation).length; lb=(s.rest[k[2]].translation-s.rest[k[1]].translation).length
        v=ziel-A; L=min(max(v.length,.05),(la+lb)*.9995); u=v.normalized(); ca=(la*la+L*L-lb*lb)/(2*la*L); w=(pol-A); w=(w-u*w.dot(u)).normalized()
        M=A+u*la*ca+w*la*math.sqrt(max(0,1-ca*ca)); E=A+u*L
        D[k[0]]=(B-A).normalized().rotation_difference((M-A).normalized()).to_matrix()@DD[k[0]]
        D[k[1]]=(C-B).normalized().rotation_difference((E-M).normalized()).to_matrix()@DD[k[1]]
    def key(s,G,f,last={}):
        for n in s.order:
            if n=="Root": continue
            p=s.par[n]; loc=G[p].inverted()@G[n]; rl=s.rest[p].inverted()@s.rest[n]; m=rl.inverted()@loc; pb=s.a.pose.bones[n]; q=m.to_quaternion()
            o=last.get((s.a.name,n)); 
            if o and o.dot(q)<0: q=-q
            last[(s.a.name,n)]=q.copy(); pb.rotation_quaternion=q; pb.keyframe_insert("rotation_quaternion",frame=f)
            if n=="pelvis": pb.location=m.translation; pb.keyframe_insert("location",frame=f)
def finger(R,D,DD,g):    # lockere Hand: Finger beugen
    for s in "lr":
        r=lambda n:R.rest[n+"_"+s].translation
        ax=(r("middle_01")-r("hand")).cross(r("middle_02")-r("middle_01")).normalized(); sg=1
        for fi in("index","middle","ring","pinky"):
            w=0
            for i,k in((1,.9),(2,1.1),(3,.8)): w+=k*g; D[f"{fi}_0{i}_{s}"]=DD["hand_"+s]@Matrix.Rotation(sg*w,3,ax)
