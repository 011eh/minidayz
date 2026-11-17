class_name CreatureDeadState
extends CreatureState

func enter(_params: Dictionary) -> void:
	creature.stop()

func animation(_owner_creature: CreatureBody) -> String:
	return ""
