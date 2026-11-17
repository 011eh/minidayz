class_name CreatureScreamState
extends CreatureState

var _left := 0.0

func engages_target() -> bool:
	return true

func enter(_params: Dictionary) -> void:
	creature.stop()
	_left = 0.0

func on_think() -> void:
	if not creature.target_visible:
		finished.emit(&"Idle")

func physics_update(delta: float) -> void:
	creature.stop()
	if creature.target != null:
		creature.face(creature.target.global_position - creature.global_position)
	_left -= delta
	if _left <= 0.0:
		_left += creature.resource.scream_interval
		if creature.target != null:
			creature.emit_noise(creature.target.global_position, creature.resource.scream_noise_radius)

func animation(owner_creature: CreatureBody) -> String:
	return pick_animation(owner_creature, ["scream", "idle_" + owner_creature.direction_suffix()])
