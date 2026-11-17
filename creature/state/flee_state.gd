class_name CreatureFleeState
extends CreatureState

## Prey runs straight away from the player or a noise for `flee_seconds`, then stops.

var direction := Vector2.RIGHT
var _left := 0.0

func on_think() -> void:
	if creature.target_visible:
		flee_from(creature.target.global_position)

func on_noise(position: Vector2) -> void:
	flee_from(position)

func enter(params: Dictionary) -> void:
	if params.has("point"):
		direction = (creature.global_position - params.point).normalized()
		if direction == Vector2.ZERO:
			direction = Vector2.RIGHT.rotated(creature.rng.randf() * TAU)
	_left = creature.resource.flee_seconds

func physics_update(delta: float) -> void:
	creature.move_along(direction, creature.chase_speed, delta)
	_left -= delta
	if _left <= 0.0:
		finished.emit(&"Idle")

func animation(owner_creature: CreatureBody) -> String:
	return "run_" + owner_creature.direction_suffix()
