class_name CreatureAttackState
extends CreatureState


var _left := 0.0

func engages_target() -> bool:
	return true

func on_think() -> void:
	if not creature.target_visible and not creature.touching_target():
		finished.emit(&"Idle")

func enter(_params: Dictionary) -> void:
	creature.stop()
	_left = creature.resource.attack_interval
	if creature.rng.randf() < creature.resource.contact_hit_chance:
		creature.hit_target(creature.resource.contact_damage_multiplier, creature.resource.contact_hit_sound)

func physics_update(delta: float) -> void:
	creature.stop()
	if creature.target == null or not creature.touching_target():
		finished.emit(&"Chase")
		return
	creature.face(creature.target.global_position - creature.global_position)
	_left -= delta
	if _left <= 0.0:
		_left += creature.resource.attack_interval
		creature.hit_target(creature.resource.damage_multiplier)

func animation(owner_creature: CreatureBody) -> String:
	return "attack_" + owner_creature.direction_suffix()
