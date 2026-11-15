class_name FishCatchTable
extends Resource

const NO_CATCH := -1

@export_range(0.0, 1.0) var fail_chance := 0.2
@export var fish: Array[ItemResource] = []
@export var weights := PackedFloat32Array()

func is_valid() -> bool:
	if not is_finite(fail_chance) or fail_chance < 0.0 or fail_chance > 1.0 \
			or fish.is_empty() or fish.size() != weights.size():
		return false
	var total := 0.0
	for index in range(fish.size()):
		if fish[index] == null or not is_finite(weights[index]) or weights[index] < 0.0:
			return false
		total += weights[index]
	return is_finite(total) and total > 0.0

func roll(random: RandomNumberGenerator) -> int:
	if random == null or not is_valid() or random.randf() < fail_chance:
		return NO_CATCH
	return fish[random.rand_weighted(weights)].id
