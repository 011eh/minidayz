class_name ItemDatabase
extends Resource

@export var items: Array[ItemResource] = []

var _by_id: Dictionary[int, ItemResource] = {}
static var _default: ItemDatabase

static func get_default() -> ItemDatabase:
	if _default == null:
		_default = load("res://item/item_database.tres") as ItemDatabase
	return _default

func type_of(id: int) -> ItemResource:
	if _by_id.is_empty():
		for type in items:
			if type != null:
				_by_id[type.id] = type
	return _by_id.get(id)

func matching(category: StringName) -> Array[ItemResource]:
	var result: Array[ItemResource] = []
	for type in items:
		if type.category == category:
			result.append(type)
	return result

func from_dict(data: Dictionary) -> Item:
	var root := _create_from_record(data)
	if root == null:
		return null
	# Container records are expanded with an explicit work list instead of recursion, so any nesting
	# the inventory can hold is rebuilt; each record dictionary may appear only once, which also rejects cycles.
	var records: Array[Dictionary] = [data]
	var pending: Array[Array] = []
	if root is Gear:
		pending.append([root, data])
	while not pending.is_empty():
		var entry: Array = pending.pop_back()
		var gear: Gear = entry[0]
		var slot_records: Array = entry[1].slots
		for index in range(slot_records.size()):
			var record: Variant = slot_records[index]
			if record == null:
				continue
			if records.any(func(seen: Dictionary) -> bool: return is_same(seen, record)):
				return null
			records.append(record)
			var child := _create_from_record(record)
			if child == null or not child.fits_in_container() or child.resource.category == &"player_pocket":
				return null
			gear.slots[index] = child
			if child is Gear:
				pending.append([child, record])
	return root

func _create_from_record(data: Dictionary) -> Item:
	var type: ItemResource
	if data.get("type", "") == "player_pocket":
		type = load("res://item/res/gear/player_pocket.tres")
	else:
		var id: Variant = data.get("id")
		if not (id is int or id is float) or not is_finite(float(id)) or float(id) != int(id):
			return null
		type = type_of(int(id))
	if type == null:
		return null
	var item := type.create_instance()
	return item if item != null and item.apply_dict(data, self) else null
