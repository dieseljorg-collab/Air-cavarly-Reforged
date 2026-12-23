class_name CampaignDirector
extends Node
## Runs the dynamic campaign in the game world: sets the battlefield up from the saved
## CampaignState (who holds what, how many fighters are left where), feeds it the flags raised
## and pulled down, puts the insurgents' counterattacks on the battlefield when they hit a
## position that is spawned there, tops garrisons up, passes the news on over the radio, and
## saves the campaign as it goes (and when the game is left or put in the background).
## Single player only: co-op and missions leave it off.

## The main menu's CAMPAIGN sets this before loading the game. Static so it survives the scene change.
static var on := false
## The campaign being flown (loaded by the menu, or here).
static var state: CampaignState

const SAVE_EVERY := 15.0
const SYNC_EVERY := 2.0
const ATTACK_FROM := 380.0           # metres out from the flag that a counterattack starts
const GARRISON_FROM := 180.0         # metres out that a new garrison walks in from (towards the FOB)

var battle: Battlefield
var heli: Helicopter
var controls: TouchControls
var _save_t := 0.0
var _sync_t := 0.0
var _refill := {}                    # site index -> s since a garrison soldier was sent (spawned sites)
var _warned := -1.0                  # attack eta last called out


static func active() -> bool:
	return on and state != null


## The campaign from disk, or a new one.
static func load_or_new() -> CampaignState:
	var s := CampaignState.load_or_null(MapLayout.SITES)
	return s if s else CampaignState.fresh(MapLayout.SITES)


## Before Battlefield.setup(): positions held by the coalition have their flag up and a garrison;
## the insurgents' ones only the fighters left in them. Nobody at the free-flight objective.
static func configure_battle(b: Battlefield) -> void:
	if not active():
		return
	b.default_enemies = false
	b.can_retake = true
	for i in b.sites.size():
		var name: String = b.sites[i]["name"]
		if not state.sites.has(name):
			continue
		var roles: Array = MapLayout.SITES[i]["roles"] if i < MapLayout.SITES.size() else b.sites[i]["roles"]
		if state.owner(name) == "coa":
			b.sites[i]["roles"] = []
			b.captured[i + 1] = true
			b.garrisons[i + 1] = CampaignState.garrison_roles(state.garrison(name))
		else:
			b.sites[i]["roles"] = roles.slice(0, state.fighters(name))
			# a position that has been fought over has lost its armour too
			b.sites[i]["no_armour"] = state.fighters(name) < roles.size()


func setup(h: Helicopter, b: Battlefield, c: TouchControls) -> void:
	heli = h
	battle = b
	controls = c
	battle.site_captured.connect(_on_captured)
	battle.site_lost.connect(_on_lost)
	if controls:
		var a := state.attack
		var msg := "CAMPAIGN: holding %d of %d positions. Open the MAP from the pause menu." % [state.held(), state.total()]
		if not a.is_empty():
			msg = "HQ: %s are about to hit %s. Get there!" % [MapLayout.enemy(), a["target"]]
		controls.show_message(msg, 6.0)


func _index(name: String) -> int:
	for i in battle.site_count():
		if battle.site_name(i) == name:
			return i
	return -1


func _live(name: String) -> bool:
	var i := _index(name)
	return i > 0 and battle.site_awake(i)


func _physics_process(dt: float) -> void:
	if battle == null or get_tree().paused:
		return
	_sync_t -= dt
	if _sync_t <= 0.0:
		_sync_t = SYNC_EVERY
		_sync()
	for e in state.tick(dt, _live):
		_on_event(e)
	_live_attack()
	_refill_garrisons(dt)
	_call_out_attack()
	_save_t -= dt
	if _save_t <= 0.0:
		_save_t = SAVE_EVERY
		state.save()


## Head counts of the positions spawned on the battlefield go into the campaign; the paper
## changes of the others (fighters regained, garrisons sent) go into the battlefield's sites.
func _sync() -> void:
	for name in state.order:
		var i := _index(name)
		if i <= 0:
			continue
		if battle.site_awake(i):
			if state.owner(name) == "coa":
				state.set_garrison(name, battle.garrison_left(i))
			else:
				state.set_fighters(name, battle._enemies_left(i))
		else:
			var roles: Array = MapLayout.SITES[i - 1]["roles"]
			if state.owner(name) == "coa":
				battle.sites[i - 1]["roles"] = []
				battle.garrisons[i] = CampaignState.garrison_roles(state.garrison(name))
			else:
				battle.sites[i - 1]["roles"] = roles.slice(0, state.fighters(name))


func _on_event(e: Dictionary) -> void:
	var t: String = e["site"]
	var i := _index(t)
	match e["type"]:
		"massing":
			var from: String = e.get("from", "")
			_radio("HQ: enemy massing %s to hit %s. ETA %s" % ["near " + from if from != "" else "in " + str(MapLayout.INFO[MapLayout.current]["hills"]),
				t, MenuCanvas.clock(CampaignState.WARNING)], 7.0)
		"assault":
			_radio("HQ: %s is under attack!" % t, 6.0)
			if i > 0 and battle.site_awake(i):
				battle.spawn_attack(i, CampaignState.attacker_roles(int(e["fighters"])), _attack_origin(i))
		"held":
			_radio("HQ: %s held. The counterattack was beaten off." % t, 5.0)
			state.save()
		"lost":
			# fought on paper: the flag comes down there
			if i > 0:
				battle.captured.erase(i)
				battle._flag_t[i] = 0.0
				battle.garrisons.erase(i)
			_radio("HQ: we lost %s. The enemy pulled the flag down." % t, 6.0)
			state.save()


## A counterattack on the battlefield is over when the attackers are all down or gone.
func _live_attack() -> void:
	var a := state.attack
	if a.is_empty() or not a.get("live", false) or a["eta"] > 0.0:
		return
	var i := _index(a["target"])
	if i <= 0:
		return
	if not battle.captured.has(i):
		return     # site_lost handles it
	if battle.attackers_left(i) == 0:
		state.repelled(a["target"], battle.garrison_left(i))
		_radio("HQ: %s held. Good work." % a["target"], 5.0)
		state.save()


## From the insurgent position the attack comes from (or away from the FOB), ATTACK_FROM out.
func _attack_origin(i: int) -> Vector3:
	var c := battle.site_position(i)
	var from: String = state.attack_source()
	var dir := Vector3.ZERO
	var j := _index(from) if from != "" else -1
	if j > 0:
		dir = battle.site_position(j) - c
	else:
		dir = c - Vector3(MapLayout.FOB.x, 0, MapLayout.FOB.y)
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 1.0 else Vector3.FORWARD
	var p := c + dir * ATTACK_FROM
	p.y = battle.ground_y(p)
	return p


## Spawned positions held by the coalition get a soldier from the FOB now and then, like the
## paper ones (CampaignState.REFILL_GARRISON).
func _refill_garrisons(dt: float) -> void:
	for name in state.order:
		var i := _index(name)
		if i <= 0 or state.owner(name) != "coa" or not battle.site_awake(i) or state.under_attack(name):
			continue
		if battle.garrison_left(i) >= CampaignState.GARRISON:
			_refill[i] = 0.0
			continue
		_refill[i] = float(_refill.get(i, 0.0)) + dt
		if _refill[i] >= CampaignState.REFILL_GARRISON:
			_refill[i] = 0.0
			var n := battle.garrison_left(i)
			battle.spawn_garrison(i, [CampaignState.GARRISON_ROLES[n % CampaignState.GARRISON_ROLES.size()]], _towards_fob(i))


func _towards_fob(i: int) -> Vector3:
	var c := battle.site_position(i)
	var d := Vector3(MapLayout.FOB.x, 0, MapLayout.FOB.y) - c
	d.y = 0.0
	var p := c + d.normalized() * GARRISON_FROM
	p.y = battle.ground_y(p)
	return p


func _call_out_attack() -> void:
	var a := state.attack
	if a.is_empty() or a["eta"] <= 0.0:
		_warned = -1.0
		return
	var eta: float = a["eta"]
	for mark in [60.0, 30.0]:
		if eta <= mark and (_warned < 0.0 or _warned > mark):
			_warned = mark
			_radio("HQ: %s will be hit in %d seconds" % [a["target"], int(mark)], 4.0)


func _on_captured(i: int) -> void:
	var name := battle.site_name(i)
	if not state.sites.has(name):
		return
	state.capture(name, CampaignState.GARRISON)
	battle.spawn_garrison(i, CampaignState.garrison_roles(CampaignState.GARRISON), _towards_fob(i))
	_radio("HQ: good job. A garrison is moving into %s. %d of %d positions held." % [name, state.held(), state.total()], 6.0)
	if state.won:
		_radio("HQ: every position flies our flag. %s is secure!" % MapLayout.title(), 8.0)
	state.save()


func _on_lost(i: int, survivors: int) -> void:
	var name := battle.site_name(i)
	if not state.sites.has(name):
		return
	state.lose(name, survivors)
	_radio("HQ: we lost %s. Take it back!" % name, 6.0)
	state.save()


func _radio(text: String, seconds: float) -> void:
	if controls:
		controls.show_message(text, seconds)


func save_now() -> void:
	if state:
		if is_instance_valid(battle):
			_sync()
		state.save()


func _exit_tree() -> void:
	save_now()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_now()
