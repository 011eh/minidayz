class_name DroppedItems
extends RefCounted

var _root: WeakRef
var _service: WeakRef
var _entries: Dictionary = {}
var _action_ids: Dictionary = {}
var _restoring := false

func capture(root: Node2D, service: LootService, action_sources: Dictionary = {}) -> bool:
	if _restoring or not _available(root, service):
		return false
	var entries: Dictionary = {}
	var required: Variant = _ground_sources(action_sources)
	if required == null:
		return false
	var action_ids: Dictionary = {}
	var seen_items: Dictionary = {}
	for node in _world_items(root):
		if (node.source != WorldItem.Source.PLAYER and not required.has(node.persistent_id)) or not service.owns_context(node) \
				or not node.is_in_group(WorldItem.GROUND_GROUP):
			continue
		if not _unique_live_items(node.instance, seen_items) or not node.global_position.is_finite():
			return false
		var id := node.persistent_id
		if id.is_empty():
			id = Crypto.new().generate_random_bytes(WorldItem.PERSISTENT_ID_BYTES).hex_encode()
		if not valid_id(id) or entries.has(id) or ItemCreator.from_dict(node.instance.to_dict()) == null:
			return false
		entries[id] = weakref(node)
		if node.source == WorldItem.Source.SERVICE:
			action_ids[id] = true
	for id in required:
		if not entries.has(id) or ItemActions._json_state(entries[id].get_ref().instance.to_dict()) != ItemActions._json_state(required[id]):
			return false
	for id in entries:
		entries[id].get_ref().persistent_id = id
	_root = weakref(root)
	_service = weakref(service)
	_entries = entries
	_action_ids = action_ids
	return true

static func valid_id(value: Variant) -> bool:
	return value is String and value.length() == WorldItem.PERSISTENT_ID_BYTES * 2 \
		and value == value.to_lower() and value.is_valid_hex_number() \
		and not value.begins_with("-") and not value.begins_with("+")

func node_for(id: String) -> WorldItem:
	if _restoring or not _entries.has(id):
		return null
	var root := _root.get_ref() as Node2D if _root != null else null
	var service := _service.get_ref() as LootService if _service != null else null
	var node := _entries[id].get_ref() as WorldItem
	return node if _available(root, service) and WorldActionContext.is_live(node) \
		and node.source == (WorldItem.Source.SERVICE if _action_ids.has(id) else WorldItem.Source.PLAYER) \
		and node.persistent_id == id and service.is_ground_item(node) else null

func to_dict() -> Dictionary:
	var root := _root.get_ref() as Node2D if _root != null else null
	var service := _service.get_ref() as LootService if _service != null else null
	if _restoring or not _available(root, service):
		return {}
	var records: Array = []
	var action_records: Array = []
	var seen_items: Dictionary = {}
	var ids := _entries.keys()
	ids.sort()
	for id in ids:
		var node := node_for(id)
		if node == null:
			continue
		if not _unique_live_items(node.instance, seen_items) or not node.global_position.is_finite():
			return {}
		var record := node.to_dict()
		if ItemCreator.from_dict(record.item) == null:
			return {}
		if _action_ids.has(id):
			action_records.append(record)
		else:
			records.append(record)
	var data := {"items": records}
	if not action_records.is_empty():
		data["action_items"] = action_records
	return data

func from_dict(data: Dictionary, root: Node2D, service: LootService, action_sources: Dictionary = {}) -> bool:
	if _restoring or not _available(root, service) or not SaveRecord.json_value(data) \
			or data.size() != (2 if data.has("action_items") else 1) or not data.get("items") is Array:
		return false
	var required: Variant = _ground_sources(action_sources)
	var action_records: Variant = data.get("action_items", [])
	if required == null or not action_records is Array or (data.has("action_items") and action_records.is_empty()):
		return false
	var records: Array = data.items.duplicate()
	var action_ids: Dictionary = {}
	for record in action_records:
		if not record is Dictionary or not valid_id(record.get("persistent_id")) \
				or not required.has(record.persistent_id) or record.get("source") != WorldItem.Source.SERVICE \
				or not record.get("item") is Dictionary \
				or ItemActions._json_state(record.item) != ItemActions._json_state(required[record.persistent_id]):
			return false
		action_ids[record.persistent_id] = true
		records.append(record)
	if not _unique_records(records):
		return false
	for node in _world_items(root):
		if node.source == WorldItem.Source.PLAYER and service.owns_context(node):
			return false
		for record in records:
			if node.persistent_id == record.get("persistent_id"):
				return false
	_restoring = true
	var prepared: Dictionary = {}
	var inverse := root.global_transform.affine_inverse()
	for record in records:
		if not record is Dictionary or record.size() != 4 or not valid_id(record.get("persistent_id")) \
				or prepared.has(record.persistent_id) or not SaveRecord.vector(record.get("position")) \
				or not record.get("item") is Dictionary \
				or record.get("source") != (WorldItem.Source.SERVICE if action_ids.has(record.persistent_id) else WorldItem.Source.PLAYER):
			return _discard(prepared)
		var local_position: Vector2 = inverse * Vector2(record.position[0], record.position[1])
		if not local_position.is_finite():
			return _discard(prepared)
		var node := WorldItem.create(null)
		prepared[record.persistent_id] = node
		if not node.from_dict(record) or node.instance.resource.category == &"player_pocket":
			return _discard(prepared)
		node.position = local_position
		node.name = ("ActionMaterial_" if action_ids.has(record.persistent_id) else "Dropped_") + record.persistent_id
	for id in required:
		if not prepared.has(id) or ItemActions._json_state(prepared[id].instance.to_dict()) != ItemActions._json_state(required[id]):
			return _discard(prepared)
	# Publish only after every identity, item tree and parent-relative position has passed validation.
	_entries.clear()
	_action_ids = action_ids
	_root = weakref(root)
	_service = weakref(service)
	for id in prepared:
		var node: WorldItem = prepared[id]
		root.add_child(node)
		_entries[id] = weakref(node)
	_restoring = false
	return true

static func _ground_sources(sources: Dictionary) -> Variant:
	var required := {}
	for source in sources.values():
		if not source is Dictionary:
			return null
		if source.get("kind") == "ground":
			if not valid_id(source.get("persistent_id")) or not source.get("item_state") is Dictionary:
				return null
			if required.has(source.persistent_id) and required[source.persistent_id] != source.item_state:
				return null
			required[source.persistent_id] = source.item_state
	return required

func _discard(prepared: Dictionary) -> bool:
	for node in prepared.values():
		node.free()
	_restoring = false
	return false

static func _available(root: Node2D, service: LootService) -> bool:
	if not WorldActionContext.is_live(root) or not WorldActionContext.is_live(service) \
			or service.entities_root != root or not service.owns_context(root):
		return false
	var pose := root.global_transform
	return pose.is_finite() and is_finite(pose.determinant()) and pose.determinant() != 0.0

static func _world_items(root: Node2D) -> Array[WorldItem]:
	var result: Array[WorldItem] = []
	var pending: Array[Node] = []
	pending.assign(root.get_children())
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if not WorldActionContext.is_live(node):
			continue
		if node is WorldItem:
			result.append(node)
		else:
			pending.append_array(node.get_children())
	return result

static func _unique_live_items(root_item: Item, seen: Dictionary) -> bool:
	var pending: Array[Item] = [root_item]
	while not pending.is_empty():
		var item: Item = pending.pop_back()
		if item == null or item.resource == null or not Item.is_live(item) or seen.has(item) \
				or item.resource.category == &"player_pocket" or PlayerInventory.get_inventory_owner(item) != null:
			return false
		seen[item] = true
		if item is Gear:
			for child in item.slots:
				if child != null:
					pending.append(child)
		elif item is RangedWeapon and item.round != null:
			pending.append(item.round)
	return true

static func _unique_records(records: Array) -> bool:
	var pending: Array = []
	for record in records:
		if not record is Dictionary or not record.get("item") is Dictionary:
			return false
		pending.append(record.item)
	var seen: Array[Dictionary] = []
	while not pending.is_empty():
		var record: Variant = pending.pop_back()
		if not record is Dictionary or seen.any(func(value): return is_same(value, record)):
			return false
		seen.append(record)
		if record.get("slots") is Array:
			for child in record.slots:
				if child != null:
					pending.append(child)
		if record.get("round") != null:
			pending.append(record.round)
	return true
