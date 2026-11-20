class_name InventoryData
extends Resource

@export_storage var equipment_slots: Array[Item] = []

func _init() -> void:
	equipment_slots.resize(PlayerInventory.EQUIPMENT_SLOT_NUMBER)
	equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT] = load("res://item/res/gear/player_pocket.tres").create_instance()

func to_dict() -> Dictionary:
	var slots := []
	for item in equipment_slots:
		slots.append(item.to_dict() if item != null else null)
	return {"equipment_slots": slots}

static func from_dict(record: Dictionary) -> InventoryData:
	var records: Variant = record.get("equipment_slots")
	if not records is Array or records.size() != PlayerInventory.EQUIPMENT_SLOT_NUMBER:
		return null
	if not _unique_item_records(records):
		return null
	var result := InventoryData.new()
	for index in range(records.size()):
		if records[index] == null:
			result.equipment_slots[index] = null
		elif records[index] is Dictionary:
			var item := ItemCreator.from_dict(records[index])
			if item == null:
				return null
			result.equipment_slots[index] = item
		else:
			return null
	return result

static func _unique_item_records(records: Array) -> bool:
	var pending := records.duplicate()
	var seen: Array[Dictionary] = []
	while not pending.is_empty():
		var record: Variant = pending.pop_back()
		if record == null:
			continue
		if not record is Dictionary or seen.any(func(value): return is_same(value, record)):
			return false
		seen.append(record)
		if record.get("slots") is Array:
			pending.append_array(record.slots)
		if record.get("round") != null:
			pending.append(record.round)
	return true
