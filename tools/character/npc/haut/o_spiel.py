# Texturen fuers Spiel verkleinern 
import bpy,sys
d=sys.argv[-1]; out=d+"/../../../assets/characters/"
for src,dst,n in(("neu_haut_farbe","haut_neu_2k",2048),("neu_haut_farbe","haut_neu_1k",1024),("neu_haut_normal","haut_neu_normal",2048),("neu_haut_rau","haut_neu_rau",1024),("neu_auge","haut_neu_auge",512)):
    i=bpy.data.images.load(f"{d}/{src}.png",check_existing=False); i.colorspace_settings.name="Non-Color"; i.scale(n,n); i.file_format="JPEG"; i.filepath_raw=out+dst+".jpg"; i.save(quality=92); print("OK",dst)
