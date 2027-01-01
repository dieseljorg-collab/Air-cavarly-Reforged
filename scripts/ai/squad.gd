class_name Squad
extends RefCounted
## One aircraft's squad: the troops it carries, drops off and picks up, and what they are doing
## on the ground (orders, rally point, the position they are going for).
##
## Single player has one squad (id 0, the player's aircraft). In co-op the host's Battlefield
## keeps one per pilot, its id being the pilot's slot; the pilot's DROP / PICK UP comes over the
## network and its messages go back to that pilot only (`peer`).
##
## Plain data: Battlefield does the work, so this ports to Unity as a plain class.

## The player slot (0 = this game's own aircraft in single player and on the co-op host).
var id := 0
## The aircraft the squad rides in.
var heli: Helicopter
## Co-op host: the network peer of the pilot who owns this squad (0 = this game's own).
var peer := 0
## The group name of its original members (Battlefield.group_of): "squad" for slot 0.
var group := "squad"

# orders on the ground
var order := "regroup"               # "regroup" | "advance"
var rally := Vector3.ZERO
var objective := Vector3.ZERO
var has_objective := false
var regroup_time := 0.0
var secured_said := false
var site := 0                        # the enemy position the squad is going for

# getting in and out
var drop_pending := false
var rope_pending := false
var roping := false
var rope_linger := 0.0
var ropes: Array[MeshInstance3D] = []
var boarding := false
## Seconds until the last man aboard has jumped in and sat down (drawing), and the doors waiting for him.
var climbing := 0.0
var close_doors := false

## The aircraft's parachute drops, if it can make any.
var para: ParaDrop

# a crash with the squad aboard
var crash_rolled := false            # who was hurt has been decided
var crash_out := false               # the survivors have climbed out of the wreck
var crash_still := 0.0               # seconds the wreck has lain still
var crash_note := ""                 # what the pilot is told about them on the crash panel


func _init(p_id: int, p_heli: Helicopter, p_peer := 0) -> void:
	id = p_id
	heli = p_heli
	peer = p_peer
	group = "squad" if p_id == 0 else "squad%d" % p_id


## Whether its messages are shown on this game's screen.
func is_local() -> bool:
	return peer == 0


## The aircraft's cabin layout (seats, doors, rope anchors).
func def() -> AircraftDef:
	if heli and heli.def:
		return heli.def
	return Battlefield.fallback_def()
