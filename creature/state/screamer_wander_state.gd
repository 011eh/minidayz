extends CreatureWanderState

func on_think() -> void:
	if creature.target_visible:
		finished.emit(&"Scream")

func on_noise(position: Vector2) -> void:
	creature.face(position + creature.jitter(creature.resource.alert_jitter) - creature.global_position)

func on_damaged() -> void:
	pass
