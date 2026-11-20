extends ItemResource

class_name NumberItemResource

@export
var stackable := true
@export
var stack_limit: int

@export var ammo: AmmoData
@export var consumable: ConsumableEffect
@export var portions: PortionData
@export var bandage_seconds := 0.0

func is_consumable() -> bool:
	return consumable != null
