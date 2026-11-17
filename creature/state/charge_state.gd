class_name CreatureChargeState
extends CreatureState

## Tank charge: 200 px/s for 2 s along the heading taken at the end of the wind-up, then back to the
## 110 px/s chase. Running into a world entity stuns it. A 50 % normal-damage hit on touching the player.

var _direction := Vector2.RIGHT
var _left := 0.0
var _contact_rolled := false

func engages_target() -> bool:
	return true

func enter(_params: Dictionary) -> void:
	_left = creature.resource.charge_seconds
	_contact_rolled = false
	if creature.target != null:
		_direction = (creature.target.global_position - creature.global_position).normalized()

func physics_update(delta: float) -> void:
	if creature.move_along(_direction, creature.resource.charge_speed, delta):
		finished.emit(&"Stun")
		return
	if not _contact_rolled and creature.touching_target():
		_contact_rolled = true
		if creature.rng.randf() < creature.resource.contact_hit_chance:
			creature.hit_target(creature.resource.contact_damage_multiplier, creature.resource.contact_hit_sound)
	_left -= delta
	if _left <= 0.0:
		finished.emit(&"Chase")

func animation(owner_creature: CreatureBody) -> String:
	return "run_" + owner_creature.direction_suffix()
