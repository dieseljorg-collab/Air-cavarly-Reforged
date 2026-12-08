extends SceneTree
## Measures each aircraft's handling: godot --headless --path . --script res://tools/handling_probe.gd
## Top speed (full forward stick in assist, collective holding height), time to 100 kt-ish,
## time to roll into a 30 degree bank, climb rate, hover collective.

const DT := 1.0 / 60.0


func _init() -> void:
	for id in AircraftDef.ORDER:
		var d := AircraftDef.by_id(id)
		var r := HandlingProbe.measure(d.flight)
		print("%-18s lost %5.1f m top %5.1f kt (set %3.0f)  0-80kt %4.1f s  30deg bank %4.2f s  climb %5.0f fpm  hover coll %.2f" % [
			d.display_name, r.height_lost, r.top_kt, d.flight["top_speed_kt"], r.t_80kt, r.t_bank30, r.climb_fpm, r.hover_collective])
	quit()
