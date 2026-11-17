class_name CreatureHiddenState
extends CreatureState


var variant := "1"

func think_interval() -> float:
	return CreatureBody.HIDDEN_CHECK_INTERVAL

func on_think() -> void:
	if creature.distance_to_target() <= creature.resource.emerge_radius:
		finished.emit(&"Emerge")

func can_take_damage() -> bool:
	return false

func enter(_params: Dictionary) -> void:
	creature.stop()
	creature.collision_layer = 0
	variant = "1" if creature.rng.randi_range(1, 2) == 1 else "2"
	if creature.resource.hidden_frames != null:
		creature.sprite.sprite_frames = creature.resource.hidden_frames

func physics_update(_delta: float) -> void:
	creature.stop()

func animation(_owner_creature: CreatureBody) -> String:
	return "hidden" + variant
