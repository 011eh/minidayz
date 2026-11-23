@tool
class_name LootSample
extends Resource

enum Mode { CHOICES, ROUNDED_RANGE }

@export var mode: Mode = Mode.CHOICES
@export var choices: PackedInt32Array = []
@export var limits := Vector2i.ZERO

func sample(rng: RandomNumberGenerator) -> int:
	if mode == Mode.CHOICES:
		return choices[rng.randi_range(0, choices.size() - 1)] if not choices.is_empty() else 0
	return roundi(rng.randf_range(limits.x, limits.y))
