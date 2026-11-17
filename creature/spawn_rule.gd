class_name SpawnRule
extends Resource


enum Count { FIXED, ZED_PER_BASE }
enum Spread { SQUARE, CORNERS }

@export var frame := 0
@export var subtype := 0
@export var count_mode := Count.FIXED
## FIXED: the target count. ZED_PER_BASE: added to Zed_per_base (military subtype 2 uses +3).
@export var count := 0
## SQUARE: point ± random(spread) on each axis. CORNERS: point + choose(±spread) on each axis.
@export var spread_mode := Spread.SQUARE
@export var spread := 500.0
## Only while hordes are switched on (levels 2 and 3).
@export var requires_hordes := false
## Spawns once per point and never refills (frames 7 and 8).
@export var one_shot := false
@export var persistent := false
@export var idle_walk := true
@export var options: Array[SpawnOption] = []

func target_count(zed_per_base: int) -> int:
	return count + zed_per_base if count_mode == Count.ZED_PER_BASE else count

func pick(rng: RandomNumberGenerator, level: int) -> CreatureResource:
	var total := 0.0
	for option in options:
		total += option.weight
	var roll := rng.randf() * total
	var chosen: SpawnOption = options[-1] if not options.is_empty() else null
	for option in options:
		roll -= option.weight
		if roll < 0.0:
			chosen = option
			break
	if chosen == null:
		return null
	return chosen.creature if level >= chosen.min_level else chosen.fallback

func offset(rng: RandomNumberGenerator) -> Vector2:
	if spread_mode == Spread.CORNERS:
		return Vector2(spread if rng.randi_range(0, 1) == 0 else -spread, spread if rng.randi_range(0, 1) == 0 else -spread)
	return Vector2(rng.randf_range(-spread, spread), rng.randf_range(-spread, spread))
