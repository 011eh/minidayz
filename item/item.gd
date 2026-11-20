class_name Item
extends Resource

signal taken

@export var resource: ItemResource: get = get_resource, set = set_resource
var consumed := false:
	set(value):
		consumed = value
		emit_changed()

func get_resource() -> ItemResource:
	return resource

func set_resource(value: ItemResource) -> void:
	resource = value
	emit_changed()

func is_equipment() -> bool:
	return resource.equip_on_pickup

func fits_in_container() -> bool:
	return resource.fits_in_container

func can_equip_in(slot: int) -> bool:
	return resource.equip_slot == slot

func is_depleted() -> bool:
	return consumed

func get_item_id() -> int:
	return resource.id

func get_item_name() -> StringName:
	return resource.item_name

static func is_live(item: Item) -> bool:
	return item != null and not item.is_depleted()

func to_dict() -> Dictionary:
	return {"type": "player_pocket"} if resource.category == &"player_pocket" else {"id": resource.id}

func apply_dict(_data: Dictionary, _database: ItemDatabase) -> bool:
	return true

static func valid_number(value: Variant, minimum: float, maximum: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= minimum and float(value) <= maximum
