class_name PracticeAir
extends AirStrike
## The aircraft of one practice set (PracticeDirector): AirStrike with attack helicopters that hunt the player instead of
## bombing something. `targets` is what its helicopters and bombers go for, `prey` what its fighters do.


func _heli_crew(seed_value: int) -> AttackHeli:
	return HunterHeli.new(seed_value)


## Round the player, wherever he flies.
func capital_point(_cap: Dictionary) -> Vector3:
	return focus


func pick_target(crew: EnemyHeli) -> Variant:
	return null if hold_fire else super(crew)


func still_valid(crew: EnemyHeli, t: Variant) -> bool:
	return super(crew, t) and t in targets.call()


func nearest_threat(crew: EnemyHeli, r: float) -> Variant:
	if hold_fire:
		return null
	for t: Variant in targets.call():
		if valid(t) and crew.heli.fm.pos.distance_to(point(t)) < r:
			return t
	return null


## Everything of it leaves the sky at once.
func clear() -> void:
	_waves.clear()
	for c: Variant in _all():
		battle.air_targets.erase(c.heli)
		c.heli.queue_free()
	for h: Variant in _wrecks_t:
		if is_instance_valid(h):
			h.queue_free()
	_wrecks_t.clear()
	crews.clear()
	jets.clear()
