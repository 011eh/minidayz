class_name CreaturePerchState
extends CreatureState

## Crow on the ground, looking a random way.

var _look := "down"

func think_interval() -> float:
	return CreatureBody.CROW_CHECK_INTERVAL

func on_think() -> void:
	if creature.distance_to_target() <= creature.resource.scare_radius:
		finished.emit(&"Fly")

func on_noise(_position: Vector2) -> void:
	finished.emit(&"Fly")

func can_take_damage() -> bool:
	return false

func enter(_params: Dictionary) -> void:
	creature.stop()
	_look = ["down", "left", "right", "up"][creature.rng.randi_range(0, 3)]

func animation(_owner_creature: CreatureBody) -> String:
	return "idle_" + _look
