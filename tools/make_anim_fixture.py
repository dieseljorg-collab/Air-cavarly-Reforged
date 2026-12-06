# Writes tests/fixtures/anim_fixture.gltf: a tiny stand-in with five of the Black Hawk clips,
# used by tests/anim_test.gd. Run from the project root: python3 tools/make_anim_fixture.py
import json, struct, base64, math
# nodes: Root -> [Rotor, Swashplate, Cyclic_C, Needle_CLKH_C, Door]
frames=61; fps=30.0
times=[i/fps for i in range(frames)]
def qaxis(ax,a):
    s=math.sin(a/2); return [ax[0]*s,ax[1]*s,ax[2]*s,math.cos(a/2)]
anims={
 "Rotor_Spin":[(1,"rotation",[qaxis((0,1,0),25.133*i/(frames-1)) for i in range(frames)])],
 "Cyclic_Pitch":[(2,"rotation",[qaxis((1,0,0),-0.209+0.418*i/(frames-1)) for i in range(frames)]),(3,"rotation",[qaxis((1,0,0),-0.105+0.21*i/(frames-1)) for i in range(frames)])],
 "Cyclic_Roll":[(2,"rotation",[qaxis((0,0,1),-0.175+0.35*i/(frames-1)) for i in range(frames)]),(3,"rotation",[qaxis((0,0,1),-0.105+0.21*i/(frames-1)) for i in range(frames)])],
 "Collective":[(2,"translation",[[0,3.02+0.06*i/(frames-1),0] for i in range(frames)])],
 "Gauge_Clock":[(4,"rotation",[qaxis((0,1,0),-0.524*i/(frames-1)) for i in range(frames)])],
}
buf=bytearray(); views=[]; accs=[]
def add(data,comp,typ,mn=None,mx=None):
    off=len(buf); 
    for v in data:
        if isinstance(v,(list,tuple)): buf.extend(struct.pack('<%df'%len(v),*v))
        else: buf.extend(struct.pack('<f',v))
    views.append({"buffer":0,"byteOffset":off,"byteLength":len(buf)-off})
    a={"bufferView":len(views)-1,"componentType":5126,"count":len(data),"type":typ}
    if mn is not None: a["min"]=mn; a["max"]=mx
    accs.append(a); return len(accs)-1
tacc=add(times,5126,"SCALAR",[0.0],[times[-1]])
ganims=[]
for name,ch in anims.items():
    samplers=[];channels=[]
    for node,path,vals in ch:
        o=add(vals,5126,"VEC4" if path=="rotation" else "VEC3")
        samplers.append({"input":tacc,"output":o,"interpolation":"LINEAR"})
        channels.append({"sampler":len(samplers)-1,"target":{"node":node,"path":path}})
    ganims.append({"name":name,"samplers":samplers,"channels":channels})
g={"asset":{"version":"2.0"},"scene":0,"scenes":[{"nodes":[0]}],
 "nodes":[{"name":"BlackHawk_Root","children":[1,2,3,4]},{"name":"Rotor","translation":[0,3.45,0]},{"name":"Swashplate","translation":[0,3.02,0]},{"name":"Cyclic_C"},{"name":"Needle_CLKH_C"}],
 "animations":ganims,"buffers":[{"byteLength":len(buf),"uri":"data:application/octet-stream;base64,"+base64.b64encode(bytes(buf)).decode()}],"bufferViews":views,"accessors":accs}
json.dump(g,open("tests/fixtures/anim_fixture.gltf","w"))
