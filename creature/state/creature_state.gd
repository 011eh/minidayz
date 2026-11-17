class_name CreatureState
extends State

var creature: CreatureBody

func setup(context: Node) -> void:
	creature = context as CreatureBody

func think_interval() -> float:
	return CreatureBody.THINK_INTERVAL

func on_think() -> void:
	pass

func on_noise(_position: Vector2) -> void:
	pass

func on_damaged() -> void:
	pass

func can_take_damage() -> bool:
	return true

func engages_target() -> bool:
	return false

func acquire_target() -> void:
	finished.emit("Chase")
	creature.announce_target()

func investigate(direction: Vector2, speed: float, seconds: float) -> void:
	creature.state_machine.transition_to(&"Investigate", {"direction": direction, "speed": speed, "seconds": seconds}, true)

func flee_from(point: Vector2) -> void:
	creature.state_machine.transition_to(&"Flee", {"point": point}, true)

## Animation name for the current facing, e.g. "run_left".
func animation(owner_creature: CreatureBody) -> String:
	return "idle_" + owner_creature.direction_suffix()

## First animation of `names` that the creature's frames contain (shooters have no run, etc.).
func pick_animation(owner_creature: CreatureBody, names: Array[String]) -> String:
	var frames := owner_creature.sprite.sprite_frames
	for candidate in names:
		if frames != null and frames.has_animation(candidate):
			return candidate
	return names[-1]
