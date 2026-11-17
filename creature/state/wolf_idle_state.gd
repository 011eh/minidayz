extends CreatureIdleState

func on_noise(position: Vector2) -> void:
	investigate(position + creature.jitter(creature.resource.alert_jitter) - creature.global_position,
		creature.chase_speed, creature.resource.alert_seconds)

func on_damaged() -> void:
	pass
