class_name CreatureWanderState
extends CreatureIdleState

## Idle walk: a random heading at the slow walk speed for `walk_seconds`, then idle again.

var _direction := Vector2.RIGHT
var _walk_left := 0.0

func enter(_params: Dictionary) -> void:
	_direction = Vector2.RIGHT.rotated(creature.rng.randf() * TAU)
	_walk_left = creature.resource.walk_seconds

func physics_update(delta: float) -> void:
	creature.move_along(_direction, creature.walk_speed, delta)
	_walk_left -= delta
	if _walk_left <= 0.0:
		finished.emit(&"Idle")

func animation(owner_creature: CreatureBody) -> String:
	var suffix := owner_creature.direction_suffix()
	return pick_animation(owner_creature, ["walk_" + suffix, "run_" + suffix])
