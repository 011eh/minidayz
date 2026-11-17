class_name CreatureInvestigateState
extends CreatureState


var direction := Vector2.RIGHT
var speed := 0.0
var seconds := 0.0
var _left := 0.0

func on_think() -> void:
	if creature.target_visible:
		acquire_target()

func enter(params: Dictionary) -> void:
	direction = params.get("direction", direction)
	direction = direction.normalized() if direction != Vector2.ZERO else Vector2.RIGHT.rotated(creature.rng.randf() * TAU)
	speed = params.get("speed", speed)
	seconds = params.get("seconds", seconds)
	_left = seconds

func physics_update(delta: float) -> void:
	creature.move_along(direction, speed, delta)
	_left -= delta
	if _left <= 0.0:
		finished.emit(&"Idle")

func animation(owner_creature: CreatureBody) -> String:
	var suffix := owner_creature.direction_suffix()
	return pick_animation(owner_creature, ["run_" + suffix, "walk_" + suffix])
