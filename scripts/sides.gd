class_name Sides
extends RefCounted
## NATO or Russian: which side's list an aircraft or a ground vehicle is in. Only a way to sort them: the player may
## take any of them, and whom he fights for does not depend on it. A plain class, so it ports to Unity.

const NATO := "nato"
const RUSSIAN := "russian"
const ALL := [NATO, RUSSIAN]
const NAMES := {NATO: "NATO", RUSSIAN: "RUSSIAN"}
const COLORS := {NATO: Color(0.45, 0.72, 1.0), RUSSIAN: Color(1.0, 0.42, 0.34)}
## AircraftDef ids; every other aircraft is NATO's.
const RUSSIAN_AIRCRAFT := ["mi8", "mi17", "mi35", "mi24a", "mi24v", "mi2", "mi6", "su25", "mig29", "su24", "su17", "mig21", "mig23"]
## VehicleBrain.KINDS; every other vehicle is NATO's.
const RUSSIAN_VEHICLES := ["technical", "brdm2", "btr70", "zu23", "zsu234", "sa8", "t72", "scud", "t80bv", "t64b", "t62", "bmp2", "bmp1", "akatsiya", "bm21", "d30", "ural", "uralfuel"]


static func of_aircraft(id: String) -> String:
	return RUSSIAN if id in RUSSIAN_AIRCRAFT else NATO


static func of_vehicle(kind: String) -> String:
	return RUSSIAN if kind in RUSSIAN_VEHICLES else NATO
