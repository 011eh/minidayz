class_name DurabilityItem
extends Item

@export_storage var durability := 100.0:
	set(value):
		durability = clampf(value, 0.0, 100.0)
		emit_changed()

func wear_once() -> void:
	var type := resource as DurabilityItemResource
	if type != null:
		wear(type.wear_per_use)

func wear(amount: float) -> void:
	if is_finite(amount) and amount > 0.0 and durability > 0.0:
		durability -= amount

func to_dict() -> Dictionary:
	var data := super.to_dict()
	data["durability"] = durability
	return data

func apply_dict(data: Dictionary, database: ItemDatabase) -> bool:
	if not super.apply_dict(data, database) or not valid_number(data.get("durability"), 0.0, 100.0):
		return false
	durability = float(data.durability)
	return true
