class_name SoldierLook
extends RefCounted
## The one material all soldiers of a side share (textures/soldiers, baked by tools/soldiers/bake.py), so that
## the soldiers on screen batch into the same pipeline state.

const COLOUR := "res://textures/soldiers/%s_colour.png"
const NORMAL := "res://textures/soldiers/%s_normal.png"

static var _mats := {}


## side: "us" or "su".
static func material(side: String) -> Material:
	if Winter.on and side in ["us", "su"]:
		return WinterPaint.soldier(side, load(COLOUR % side), load(NORMAL % side))
	if not _mats.has(side):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load(COLOUR % side)
		m.normal_enabled = true
		m.normal_texture = load(NORMAL % side)
		m.roughness = 0.88
		m.metallic_specular = 0.3
		_mats[side] = m
	return _mats[side]


## A jet's crewman: "west", "raf" or "east".
static func airman(tone: String) -> StandardMaterial3D:
	var key := "air_" + tone
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load(COLOUR % key)
		m.normal_enabled = true
		m.normal_texture = load(NORMAL % "air")
		m.roughness = 0.86
		m.metallic_specular = 0.3
		_mats[key] = m
	return _mats[key]


static func of(b: SoldierBrain) -> Material:
	if b.airman != "":
		return airman(b.airman)
	return material("us" if b.team == SoldierBrain.FRIENDLY else "su")
