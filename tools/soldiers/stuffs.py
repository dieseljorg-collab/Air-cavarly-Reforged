"""The stuffs the soldiers' things are made of, as Blender materials: procedural colour with the contact shade in it for the
colour bake, and the weave and creases as bump for the normal bake."""
import bpy

SUNLIT = 0.86                       # the game's sun is strong: everything is painted a little darker than it is


def lin(c):
    return tuple(((x / 12.92) if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4) for x in c)


def hexc(h):
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))


STUFF = {
    # name: (colour, crease depth, dirt, wear)
    "khaki": ("82754f", 1.0, 0.8, 0), "khaki_cap": ("7d7149", 0.4, 0.3, 0), "nylon": ("504f39", 0.25, 0.4, 0),
    "canvas": ("6e664a", 0.35, 0.5, 0), "canvas_dark": ("59533b", 0.35, 0.5, 0), "leather": ("573723", 0.15, 0.1, 0.25), "boot": ("262321", 0.25, 0.45, 0.5),
    "sole": ("15140f", 0, 0.5, 0), "steel": ("4b4e37", 0, 0.3, 0.5), "black": ("1a1a1a", 0, 0, 0.3), "brass": ("a98a42", 0, 0.1, 0.3),
    "white": ("d9d5c8", 0.3, 0.3, 0), "red": ("a51c17", 0, 0.1, 0), "green_tube": ("48502f", 0, 0.3, 0.4), "subdued": ("2f2e22", 0, 0, 0),
    "strap": ("5d573e", 0.0, 0.3, 0), "stripes": ("d6d6cf", 0, 0, 0), "hair": ("2c2119", 0, 0, 0), "wood": ("7a4a24", 0, 0.1, 0.2), "button": ("3b3a26", 0, 0, 0),
    # the paratroopers' (jump.py)
    "para_pack": ("5f6753", 0.5, 0.15, 0), "para_seam": ("4b5241", 0.0, 0.1, 0), "harness": ("6b6a4e", 0.0, 0.15, 0), "static": ("d09a24", 0.0, 0.0, 0),
    "alloy": ("8d8f8a", 0, 0.1, 0.3), "ripcord": ("b3261c", 0, 0, 0),
}
# how dull a surface is, for the sheet's alpha (the crews' only): cloth where nothing is said
ROUGH = {"lens": .07, "glass": .07, "shell": .30, "metal": .34, "rubber": .55, "boot": .42, "sole": .8, "paper": .8, "hide": .48, "seam": .6, "cup": .45, "palm": .68, "skin": .58,
         "mask": .45, "red": .5, "collar": .5, "edge": .5, "zip": .6}
CAMO = {"green": "59613f", "brown": "5e4532", "black": "23231f", "tan": "a79a72"}
_made = {}


def get(name):
    if name not in _made:
        _made[name] = _make(name)
    return _made[name]


def _make(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    N, L = nt.nodes.new, nt.links.new

    def noise(scale, detail=2.0, distortion=0.0, off=(0, 0, 0), stretch=(1, 1, 1)):
        mp = N("ShaderNodeMapping")
        mp.inputs["Location"].default_value = off
        mp.inputs["Scale"].default_value = stretch
        L(pos.outputs["Position"], mp.inputs["Vector"])
        t = N("ShaderNodeTexNoise")
        t.inputs["Scale"].default_value = scale
        t.inputs["Detail"].default_value = detail
        t.inputs["Distortion"].default_value = distortion
        L(mp.outputs[0], t.inputs["Vector"])
        return t.outputs["Fac"] if "Fac" in t.outputs else t.outputs[0]

    def step(v, lo, hi):
        r = N("ShaderNodeMapRange")
        r.interpolation_type = "SMOOTHSTEP"
        r.inputs["From Min"].default_value, r.inputs["From Max"].default_value = lo, hi
        L(v, r.inputs["Value"])
        return r.outputs["Result"]

    def math(op, a, b):
        n = N("ShaderNodeMath")
        n.operation = op
        for i, x in enumerate((a, b)):
            if hasattr(x, "links"):
                L(x, n.inputs[i])
            else:
                n.inputs[i].default_value = x
        return n.outputs[0]

    def mix(f, a, b, mode="MIX"):
        n = N("ShaderNodeMix")
        n.data_type, n.blend_type = "RGBA", mode
        for sock, x in ((n.inputs[0], f), (n.inputs[6], a), (n.inputs[7], b)):
            if hasattr(x, "links"):
                L(x, sock)
            else:
                sock.default_value = x if isinstance(x, (int, float)) else (*x, 1)
        return n.outputs[2]

    pos = N("ShaderNodeNewGeometry")
    crease, dirt, wear = 1.0, 0.8, 0.0
    if name == "camo":
        c = {k: lin(hexc(v)) for k, v in CAMO.items()}
        s = (1.0, 1.0, 1.45)
        col = mix(step(noise(5.0, 2.5, 1.0, (3, 1, 7), s), 0.505, 0.515), c["green"], c["brown"])
        col = mix(step(noise(5.6, 2.0, 0.9, (11, 5, 2), s), 0.585, 0.595), col, c["tan"])
        col = mix(step(noise(6.2, 2.5, 1.6, (21, 8, 4), s), 0.590, 0.598), col, c["black"])
    elif name == "skin":
        a = N("ShaderNodeVertexColor")
        a.layer_name = "Col"
        col = a.outputs["Color"]
        crease, dirt = 0.0, 0.0
    else:
        h, crease, dirt, wear = STUFF[name]
        col = lin(hexc(h))
        v = step(noise(5, 3), 0.3, 0.7)
        col = mix(v, tuple(x * 0.84 for x in col), tuple(min(1, x * 1.14) for x in col))
    if name != "skin":
        fine = step(noise(260, 2), 0.25, 0.75)                      # the weave
        col = mix(0.16, col, mix(fine, (0.25, 0.25, 0.25), (1, 1, 1)), "OVERLAY")
    if dirt:                                                        # mud from the ground up
        z = N("ShaderNodeSeparateXYZ")
        L(pos.outputs["Position"], z.inputs[0])
        low = math("ADD", step(z.outputs["Z"], 0.62, 0.02), math("MULTIPLY", math("SUBTRACT", noise(14, 4), 0.5), 1.1))
        col = mix(math("MULTIPLY", step(low, 0.35, 1.1), 0.62 * dirt), col, lin(hexc("7c6a4c")))
    ao = N("ShaderNodeAmbientOcclusion")
    ao.samples = 12
    ao.inputs["Distance"].default_value = 0.05
    fine_ao = N("ShaderNodeAmbientOcclusion")
    fine_ao.samples = 12
    fine_ao.inputs["Distance"].default_value = 0.012
    shade = math("MULTIPLY", math("POWER", ao.outputs["AO"], 1.2), math("POWER", fine_ao.outputs["AO"], 0.9))
    shade = math("ADD", math("MULTIPLY", shade, 0.58), 0.42)
    if wear:                                                        # rubbed edges
        g = step(pos.outputs["Pointiness"], 0.53, 0.60)
        col = mix(math("MULTIPLY", g, wear * 0.6), col, mix(0.6, col, (0.5, 0.48, 0.44)))
    k = N("ShaderNodeVectorMath")
    k.operation = "SCALE"
    L(col, k.inputs[0])
    L(math("MULTIPLY", shade, SUNLIT), k.inputs["Scale"])
    e = N("ShaderNodeEmission")
    L(k.outputs[0], e.inputs["Color"])
    b = N("ShaderNodeBsdfDiffuse")
    h = None
    if crease:
        big = noise(15, 1.5, 0.6, (0, 0, 0), (1, 1, 1.9))
        ridge = math("ABSOLUTE", math("SUBTRACT", big, 0.5), 0)
        h = math("MULTIPLY", step(ridge, 0.0, 0.16), 0.0013 * crease)
        h = math("ADD", h, math("MULTIPLY", noise(60, 2, 0.5, (4, 4, 4)), 0.0009 * crease))
    if h is not None:
        bump = N("ShaderNodeBump")
        bump.inputs["Distance"].default_value = 1.0
        bump.inputs["Strength"].default_value = 0.8
        L(h, bump.inputs["Height"])
        L(bump.outputs[0], b.inputs["Normal"])
    out = N("ShaderNodeOutputMaterial")
    L(e.outputs[0], out.inputs["Surface"])
    d = N("ShaderNodeEmission")
    d.inputs["Color"].default_value = (*[ROUGH.get(name, .88)] * 3, 1)
    m["emit"], m["bsdf"], m["out"], m["rough"] = e.name, b.name, out.name, d.name
    return m


def wire(what):
    """Every stuff shows its colour ("emit"), its surface ("bsdf") or how dull it is ("rough")."""
    for m in _made.values():
        nt = m.node_tree
        nt.links.new(nt.nodes[m[what]].outputs[0], nt.nodes[m["out"]].inputs["Surface"])
