extends DurabilityItemResource

class_name WeaponResource


@export
var min_damage: int
@export
var max_damage: int
@export
var run_penalty: float
@export
var attack_rate: float

func base_damage() -> float:
	return (min_damage + max_damage) / 2.0
