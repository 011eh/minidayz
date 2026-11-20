extends Item

class_name NumberItem






@export_storage var number := 1: set = set_number
@export_storage var water_remaining := 100.0:
	set(value):
		water_remaining = clampf(value, 0.0, 100.0)
		emit_changed()
@export_storage var food_remaining := 100.0:
	set(value):
		food_remaining = clampf(value, 0.0, 100.0)
		emit_changed()


func get_resource() -> NumberItemResource:
	return resource

func set_number(n: int) -> void:
	number = maxi(n, 0)
	emit_changed()

func is_depleted() -> bool:
	return consumed or number == 0

func is_water_container() -> bool:
	return get_resource().portions != null and get_resource().portions.water_per_use > 0.0

func drink_water() -> float:
	var used := minf(water_remaining, get_resource().portions.water_per_use)
	water_remaining -= used
	return used / get_resource().portions.water_per_use

func is_portioned_food() -> bool:
	return get_resource().portions != null and get_resource().portions.food_per_use > 0.0

func eat_portion() -> float:
	if not is_portioned_food():
		return 0.0
	var used := minf(food_remaining, get_resource().portions.food_per_use)
	food_remaining -= used
	return used / get_resource().portions.food_per_use

func to_dict() -> Dictionary:
	var data := super.to_dict()
	data["number"] = number
	data["water_remaining"] = water_remaining
	data["food_remaining"] = food_remaining
	return data

func apply_dict(data: Dictionary, database: ItemDatabase) -> bool:
	if not super.apply_dict(data, database) or not valid_number(data.get("number"), 1.0, 2147483647.0) or float(data.number) != int(data.number):
		return false
	if not valid_number(data.get("water_remaining"), 0.0, 100.0) or not valid_number(data.get("food_remaining"), 0.0, 100.0):
		return false
	number = int(data.number)
	water_remaining = float(data.water_remaining)
	food_remaining = float(data.food_remaining)
	return true
