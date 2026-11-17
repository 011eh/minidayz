extends CreatureIdleState

func on_think() -> void:
	if creature.target_visible:
		flee_from(creature.target.global_position)

func on_noise(position: Vector2) -> void:
	flee_from(position)

func on_damaged() -> void:
	pass
