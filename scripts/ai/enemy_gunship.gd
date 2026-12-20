class_name EnemyGunship
extends EnemyHeli
## An enemy Mi-2URN: a light gunship with the NR-23 23 mm cannon fixed on the left of the cabin
## and two pods of 16 S-5 rockets. It lives on its own pad at a capital (EnemyAirWing) and does
## everything an EnemyHeli does (start-up, patrol, rocket passes, home when hurt or empty), but it
## has no door gunners: its "guns" state is a cannon run. The pilot points the nose at where the
## target will be when the shells get there, at its height when it is a helicopter, dives at it
## when it is on the ground, fires bursts when the barrel lies on that point, and breaks away
## before he gets too close; then he comes round again.
##
## It ranges wider and faster than a Mi-8 (a hunter), so it is often the first thing a coalition
## helicopter meets near a capital.


func _init(seed_value: int) -> void:
	super._init(seed_value)
	patrol_radius = 1800.0
	patrol_speed = 45.0
	patrol_height = 95.0


## The "guns" state: cannon runs at everything, helicopters too.
func _guns_attack(wing: EnemyAirWing, dt: float) -> void:
	if _has_cannon():
		_cannon_run(wing, dt)
	else:
		_gun_orbit(wing, dt)              # nothing to shoot with: keep its distance, then home
