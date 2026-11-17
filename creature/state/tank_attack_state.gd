extends CreatureAttackState

func on_think() -> void:
	if not creature.target_visible:
		finished.emit(&"Idle")
