class_name DevItems
extends RefCounted

static func create_all(category: StringName) -> Array[Item]:
	var result: Array[Item] = []
	for type in ItemTestCatalog.table(category).values():
		result.append(type.create_instance())
	return result

static func create_random(category: StringName) -> Item:
	return ItemTestCatalog.table(category).values().pick_random().create_instance()

static func create_equipment_random(slot: int) -> Item:
	var types: Array[ItemResource] = []
	for type in ItemDatabase.get_default().items:
		if type.equip_slot == slot:
			types.append(type)
	return types.pick_random().create_instance() if not types.is_empty() else null

static func create_gear_random(slot: int) -> Gear:
	var gear := create_equipment_random(slot) as Gear
	if gear != null:
		for index in range(gear.slots.size()):
			gear.slots[randi_range(0, gear.slots.size() - 1)] = create_slot_item_random()
	return gear

static func create_slot_item_random() -> Item:
	return create_random([&"number", &"tool", &"knife"].pick_random())
