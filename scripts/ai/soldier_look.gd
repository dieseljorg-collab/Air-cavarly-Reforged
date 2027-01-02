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


## A jet's crewman: "west", "raf" or "east"; "crew_west" and "crew_east" are helicopter crews on foot.
static func airman(tone: String) -> StandardMaterial3D:
	if tone.begins_with("crew_"):
		return crew(tone.trim_prefix("crew_"))
	var key := "air_" + tone
	if not _mats.has(key):
		_mats[key] = _with_shine(key, "air_east" if tone == "east" else "air")
	return _mats[key]


## A helicopter's or transport's crew: "west" or "east". How dull each thing is (a visor against a flying suit)
## stands in the colour sheet's alpha channel.
static func crew(side: String) -> StandardMaterial3D:
	var key := "crew_" + side
	if not _mats.has(key):
		_mats[key] = _with_shine(key, key)
	return _mats[key]


static func _with_shine(colour: String, normal: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(COLOUR % colour)
	m.normal_enabled = true
	m.normal_texture = load(NORMAL % normal)
	m.roughness = 1.0
	m.roughness_texture = m.albedo_texture
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_ALPHA
	m.metallic_specular = 0.5
	return m


static func of(b: SoldierBrain) -> Material:
	if b.airman != "":
		return airman(b.airman)
	return material("us" if b.team == SoldierBrain.FRIENDLY else "su")
