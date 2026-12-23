# The Black Hawk on the logo and icon, rendered in Blender from the game model (transparent background):
# python tools/logo/render_heli.py -- models/uh60.glb tools/logo/heli.png 22 -12 60 1400 96 14 0.6
# arguments: model, output, camera bearing, elevation, lens, pixels, samples, roll, look-at point, distance
import bpy,sys,math
from mathutils import Vector
a=sys.argv[sys.argv.index('--')+1:]
glb,out,az,el,lens,res,samples=a[0],a[1],float(a[2]),float(a[3]),float(a[4]),int(a[5]),int(a[6])
roll=float(a[7]) if len(a)>7 else 0
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)
sc=bpy.context.scene
for o in sc.objects:
    if 'blur' in o.name.lower() or 'flash' in o.name.lower(): o.hide_render=True
pts=[o.matrix_world@Vector(c) for o in sc.objects if o.type=='MESH' and not o.hide_render for c in o.bound_box]
lo=Vector([min(p[i] for p in pts) for i in range(3)]); hi=Vector([max(p[i] for p in pts) for i in range(3)])
print('B',lo,hi)
tgt=Vector((0,(1.2 if len(a)<9 else float(a[8])),(lo.z+hi.z)/2))
cam=bpy.data.objects.new('c',bpy.data.cameras.new('c')); sc.collection.objects.link(cam); sc.camera=cam
A,E=math.radians(az),math.radians(el); d=float(a[9]) if len(a)>9 else 16
# nose +Y
cam.location=tgt+Vector((math.sin(A)*math.cos(E),math.cos(A)*math.cos(E),math.sin(E)))*d
q=(tgt-cam.location).to_track_quat('-Z','Y'); cam.rotation_euler=(q.to_matrix().to_4x4()@__import__('mathutils').Matrix.Rotation(math.radians(roll),4,'Z')).to_euler(); cam.data.lens=lens
def sun(az,el,e,c,ang=3):
    l=bpy.data.lights.new('s','SUN'); l.energy=e; l.color=c; l.angle=math.radians(ang); o=bpy.data.objects.new('s',l); sc.collection.objects.link(o)
    v=Vector((math.sin(math.radians(az))*math.cos(math.radians(el)),math.cos(math.radians(az))*math.cos(math.radians(el)),math.sin(math.radians(el))))
    o.rotation_euler=v.to_track_quat('Z','Y').to_euler()
sun(az+150,18,14,(1,.5,.16)); sun(az-140,30,9,(1,.62,.25)); sun(az-28,35,5.5,(1,.86,.7)); sun(az+30,-30,1.6,(1,.55,.3)); 
w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True; w.node_tree.nodes['Background'].inputs[0].default_value=(.35,.42,.55,1); w.node_tree.nodes['Background'].inputs[1].default_value=.55
sc.render.engine='CYCLES'; sc.cycles.samples=samples; sc.cycles.use_denoising=samples>40; sc.cycles.max_bounces=4
sc.render.film_transparent=True; sc.render.resolution_x=sc.render.resolution_y=res; sc.view_settings.view_transform='AgX'; sc.view_settings.look='AgX - High Contrast'
sc.render.image_settings.color_mode='RGBA'; sc.render.filepath=out; bpy.ops.render.render(write_still=True)
