import sys,math; sys.path.insert(0,'/home/user/air-cavarly-reforged/tools/abrams')
import bpy
from mathutils import Vector,Matrix
import interior as I, panels
panels.draw('/tmp/w/panels.png')
bpy.ops.wm.read_factory_settings(use_empty=True)
obs={}
for p,par in I.all_parts(): obs[p.name]=p.build(obs.get(par))
print({n:sum(len(q.vertices)-2 for q in o.data.polygons) for n,o in obs.items()})
C=dict(InCream=(.72,.70,.60),InBlack=(.025,.026,.028),InGuard=(.045,.05,.06),InSteel=(.28,.28,.27),InRubber=(.02,.02,.02),InFloor=(.25,.25,.24),InRed=(.45,.02,.02),InOlive=(.09,.10,.05),InSeat=(.03,.03,.03),InBrass=(.40,.28,.10),InCable=(.02,.02,.02),InMesh=(.35,.34,.29),InGrey=(.3,.32,.34),InLens=(.02,.06,.05),InVoid=(.004,.004,.004),InTan=(.50,.42,.26),InCanvas=(.22,.20,.12),InKnob=(.12,.05,.03))
for m in bpy.data.materials:
    m.use_nodes=True;nt=m.node_tree;b=nt.nodes['Principled BSDF']
    if m.name=='Panel':
        t=nt.nodes.new('ShaderNodeTexImage');t.image=bpy.data.images.load('/tmp/w/panels.png');nt.links.new(t.outputs[0],b.inputs['Base Color']);b.inputs['Roughness'].default_value=.5;continue
    e={'Window':((.7,.8,1),6),'InLamp':((1,.9,.7),14),'InLampBlue':((.2,.4,1),5),'InAmber':((1,.5,.05),4)}.get(m.name)
    if e: b.inputs['Emission Color'].default_value=(*e[0],1);b.inputs['Emission Strength'].default_value=e[1];continue
    b.inputs['Base Color'].default_value=(*C[m.name],1);b.inputs['Roughness'].default_value=.55 if m.name in('InCream','InBlack','InGuard') else .35 if m.name in('InSteel','InBrass','InLens') else .8
    b.inputs['Metallic'].default_value=.8 if m.name in('InSteel','InBrass') else 0
sc=bpy.context.scene
w=bpy.data.worlds.new('w');sc.world=w;w.use_nodes=True;w.node_tree.nodes['Background'].inputs[1].default_value=0
for p,e in (((.0,-.55,2.25),9),((.45,-.15,2.3),7),((-.5,.2,2.25),7),((.1,1.35,1.38),2.2),((0,1.9,1.38),2.2)):
    l=bpy.data.lights.new('l','POINT');l.energy=e;l.shadow_soft_size=.12;l.color=(1,.95,.86);o=bpy.data.objects.new('l',l);o.location=p;sc.collection.objects.link(o)
sc.render.engine='CYCLES';sc.cycles.samples=int(sys.argv[2]) if len(sys.argv)>2 else 24;sc.cycles.use_denoising=True;sc.view_settings.view_transform='Standard'
cam=bpy.data.objects.new('c',bpy.data.cameras.new('c'));cam.data.clip_start=.02;sc.collection.objects.link(cam);sc.camera=cam
V=dict(loader=((-.78,-.62,2.22),(.42,.62,1.72),17),gunner=((.62,.12,1.88),(.70,.9,1.76),17),commander=((.50,-.42,2.18),(.55,.6,1.95),16),rear=((.12,.42,2.22),(-.35,-.9,1.85),17),driver=((0,1.60,1.34),(0,2.5,1.18),17),right=((-.2,-.1,2.1),(1.1,-.3,1.8),17),left=((.3,-.4,2.1),(-1.0,.3,1.8),17))
s=float(sys.argv[3]) if len(sys.argv)>3 else .6
for n in sys.argv[1].split(','):
    p,t,f=V[n];cam.location=p;obs['DriverInside'].hide_render=n!='driver';obs['ReadyDoor'].location.x=.54+.52*0 if n=='rear' else -.52;cam.data.lens=f;cam.rotation_euler=(Vector(t)-Vector(p)).to_track_quat('-Z','Y').to_euler()
    sc.render.resolution_x,sc.render.resolution_y=int(1600*s),int(900*s);sc.render.filepath='/tmp/w/i_%s.png'%n;bpy.ops.render.render(write_still=True)
