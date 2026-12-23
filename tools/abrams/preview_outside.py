import sys,math; sys.path.insert(0,'/home/user/air-cavarly-reforged/tools/abrams')
import bpy
from mathutils import Vector,Matrix
import exterior as X
bpy.ops.wm.read_factory_settings(use_empty=True)
obs={}
for p,par in X.all_parts(): obs[p.name]=p.build(obs.get(par))
tris={n:sum(len(q.vertices)-2 for q in o.data.polygons) for n,o in obs.items()}
print({k:v for k,v in tris.items() if not k.startswith('Wheel')}, tris['Wheel_L0'],tris['Wheel_L8'],'total',sum(tris.values())+tris['TrackLink']*155)
# lay the track
pts=X.track_path(); L=[0]
q=pts+[pts[0]]
for a,b in zip(q,q[1:]): L.append(L[-1]+math.dist(a,b))
print('loop',L[-1],'78 links',78*X.PITCH)
link=obs['TrackLink']
def at(d):
    d%=L[-1]
    for i in range(len(L)-1):
        if L[i+1]>=d:
            t=(d-L[i])/max(L[i+1]-L[i],1e-9);a,b=q[i],q[i+1];return a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t
for s in(-1,1):
    for k in range(78):
        d=k*L[-1]/78;h=X.PITCH/2
        a,b=at(d-h),at(d+h);o=bpy.data.objects.new('l',link.data);bpy.context.scene.collection.objects.link(o)
        o.matrix_world=Matrix.Translation((s*X.TRACK_X,(a[0]+b[0])/2,(a[1]+b[1])/2))@Matrix.Rotation(math.atan2(b[1]-a[1],b[0]-a[0]),4,'X')
link.hide_render=True
cols=dict(Paint=(.50,.40,.26),Rubber=(.03,.03,.03),Steel=(.12,.11,.10),Glass=(.03,.05,.08),Grille=(.2,.17,.12),Canvas=(.2,.2,.11),Dark=(.03,.03,.03))
for m in bpy.data.materials:
    m.use_nodes=True;b=m.node_tree.nodes['Principled BSDF'];b.inputs['Base Color'].default_value=(*cols[m.name],1);b.inputs['Roughness'].default_value=.15 if m.name=='Glass' else .8
sc=bpy.context.scene
w=bpy.data.worlds.new('w');sc.world=w;w.use_nodes=True;w.node_tree.nodes['Background'].inputs[0].default_value=(.6,.7,.85,1);w.node_tree.nodes['Background'].inputs[1].default_value=.7
sun=bpy.data.objects.new('s',bpy.data.lights.new('s','SUN'));sun.data.energy=3.2;sun.data.angle=.02;sun.rotation_euler=(math.radians(48),0,math.radians(35));sc.collection.objects.link(sun)
g=bpy.data.meshes.new('g');g.from_pydata([(-40,-40,0),(40,-40,0),(40,40,0),(-40,40,0)],[],[(0,1,2,3)]);go=bpy.data.objects.new('g',g);sc.collection.objects.link(go)
gm=bpy.data.materials.new('gr');gm.use_nodes=True;gm.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(.42,.36,.27,1);g.materials.append(gm)
sc.render.engine='CYCLES';sc.cycles.samples=int(sys.argv[2]) if len(sys.argv)>2 else 12;sc.cycles.use_denoising=True;sc.view_settings.view_transform='Standard'
cam=bpy.data.objects.new('c',bpy.data.cameras.new('c'));sc.collection.objects.link(cam);sc.camera=cam
V=dict(front34=((5.6,8.6,3.4),(0,.6,1.2),40),rear34=((-5.2,-8.2,3.8),(0,-.6,1.2),40),top34=((3.6,1.5,6.2),(0,-.2,2.0),32),left=((-9,4.5,2.4),(0,.8,1.2),40),side=((30,1.0,1.4),None,10.2),plan=((0,1.0,30),None,10.2),front=((0,30,1.4),None,4.6))
for n in sys.argv[1].split(','):
    p,t,f=V[n];cam.location=p
    if t is None:
        cam.data.type='ORTHO';cam.data.ortho_scale=f
        cam.rotation_euler={'side':(math.pi/2,0,math.pi/2),'plan':(0,0,0),'front':(math.pi/2,0,math.pi)}[n]
    else:
        cam.data.type='PERSP';cam.data.lens=f;cam.rotation_euler=(Vector(t)-Vector(p)).to_track_quat('-Z','Y').to_euler()
    sc.render.resolution_x,sc.render.resolution_y=(1600,900) if n!='plan' else (640,1100)
    sc.render.filepath='/tmp/w/p_%s.png'%n;bpy.ops.render.render(write_still=True)
