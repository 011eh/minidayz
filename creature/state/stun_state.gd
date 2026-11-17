class_name CreatureStunState
extends CreatureState


var _left := 0.0

func enter(_params: Dictionary) -> void:
	creature.stop()
	_left = creature.resource.stun_seconds

func physics_update(delta: float) -> void:
	creature.stop()
	_left -= delta
	if _left <= 0.0:
		finished.emit(&"Idle")

func animation(owner_creature: CreatureBody) -> String:
	return pick_animation(owner_creature, ["stun", "idle_" + owner_creature.direction_suffix()])
