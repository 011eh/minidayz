extends DurabilityItem

class_name Gear





@export_storage var slots: Array[Item] = []:
	set(value):
		if slots == value:
			return
		slots = value
		emit_changed()


func add_to_slot(item: Item) -> void:
	var index := find_empty_slot()
	if index != -1:
		set_slot(index, item)

func set_slot(index: int, item: Item) -> bool:
	if index < 0 or index >= slots.size():
		return false
	if slots[index] != item:
		slots[index] = item
		emit_changed()
	return true

func find_empty_slot() -> int:
	for i in range(get_resource().slot_number):
		if slots[i] == null:
			return i
	return -1
func has_empty_slot() -> bool:
	return find_empty_slot() != -1


func get_resource() -> GearResource:
	return resource

func set_resource(resource: ItemResource) -> void:
	super.set_resource(resource)
	slots.resize(resource.slot_number)

func to_dict() -> Dictionary:
	# Nested containers are written with a work list so the record depth is not limited by the call stack.
	var root := _record_without_slots()
	var pending: Array[Array] = [[self, root]]
	while not pending.is_empty():
		var entry: Array = pending.pop_back()
		var records: Array = entry[1].slots
		for child in (entry[0] as Gear).slots:
			if child is Gear:
				var record: Dictionary = child._record_without_slots()
				records.append(record)
				pending.append([child, record])
			else:
				records.append(child.to_dict() if child != null else null)
	return root

func _record_without_slots() -> Dictionary:
	var data := super.to_dict()
	data["slots"] = []
	return data

# Only the slot layout is validated here; ItemDatabase.from_dict rebuilds the child records.
func apply_dict(data: Dictionary, database: ItemDatabase) -> bool:
	if not super.apply_dict(data, database) or not data.get("slots") is Array or data.slots.size() != slots.size():
		return false
	return data.slots.all(func(record: Variant) -> bool: return record == null or record is Dictionary)
