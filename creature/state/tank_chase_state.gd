extends CreatureChaseState

func on_think() -> void:
	if not creature.target_visible:
		finished.emit(&"Idle")
	elif creature.rng.randf() < creature.resource.charge_chance:
		finished.emit(&"Windup")
