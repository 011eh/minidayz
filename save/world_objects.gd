class_name WorldObjects
extends RefCounted

var _root: WeakRef
var _entries: Dictionary = {}
var _restoring := false
var _suspended_ticks: Array[WeakRef] = []

static func key_for(node: Node, world: Node) -> String:
	if not is_instance_valid(node) or not is_instance_valid(world) or node == world or not world.is_ancestor_of(node):
		return ""
	var block := node
	while block != world and not block is LocationTemplate:
		block = block.get_parent()
	if not block is LocationTemplate:
		return ""
	var key := String(block.name) + "/" + String(block.get_path_to(node))
	return key if valid_key(key) else ""

static func valid_key(key: String) -> bool:
	var parts := key.split("/")
	if parts.size() < 2:
		return false
	var block := parts[0].split("_")
	if block.size() != 3 or block[0] != "Block":
		return false
	for index in [1, 2]:
		if not block[index].is_valid_int() or str(block[index].to_int()) != block[index] \
				or block[index].to_int() < 0 or block[index].to_int() >= WorldGrid.SIZE_IN_BLOCKS:
			return false
	for part in parts:
		if part.is_empty() or part in [".", ".."] or part.contains("@") or part.contains(":"):
			return false
	return true

func capture(root: Node, locations: Node) -> bool:
	if _restoring or not is_instance_valid(root) or not is_instance_valid(locations) or not root.is_ancestor_of(locations):
		return false
	var entries: Dictionary = {}
	var pending: Array[Node] = [locations]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if node.is_queued_for_deletion():
			continue
		pending.append_array(node.get_children())
		var kind := _kind(node)
		if kind.is_empty():
			continue
		var key := key_for(node, root)
		if key.is_empty() or entries.has(key):
			return false
		entries[key] = {"kind": kind, "node": weakref(node)}
	_root = weakref(root)
	_entries = entries
	return true

func node_for(key: String) -> Node:
	if not _entries.has(key):
		return null
	var node := _entries[key].node.get_ref() as Node
	var root := _root.get_ref() as Node if _root != null else null
	if not is_instance_valid(node) or node.is_queued_for_deletion() or not is_instance_valid(root) \
			or key_for(node, root) != key:
		return null
	var ancestor := node.get_parent()
	while ancestor != null:
		if ancestor.is_queued_for_deletion():
			return null
		if ancestor == root:
			break
		ancestor = ancestor.get_parent()
	return node

func to_dict() -> Dictionary:
	var result: Dictionary = {}
	for key in _entries:
		var node := node_for(key)
		result[key] = {"kind": _entries[key].kind, "removed": node == null,
			"state": _encode(node) if node != null else {}}
	return result

func suspend_ticks() -> void:
	if not _suspended_ticks.is_empty():
		return
	for key in _entries:
		var node := node_for(key)
		if node != null and node.is_physics_processing():
			_suspended_ticks.append(weakref(node))
			node.set_physics_process(false)

func resume_ticks() -> void:
	for reference in _suspended_ticks:
		var node := reference.get_ref() as Node
		if WorldActionContext.is_live(node):
			node.set_physics_process(true)
	_suspended_ticks.clear()

func from_dict(data: Dictionary) -> bool:
	if _restoring or not SaveRecord.json_value(data) or data.size() != _entries.size():
		return false
	for key in data:
		var record: Variant = data[key]
		var node := node_for(key)
		if not _entries.has(key) or not record is Dictionary or record.get("kind") != _entries[key].kind \
				or not record.get("removed") is bool or not record.get("state") is Dictionary:
			return false
		if record.removed:
			if not record.state.is_empty():
				return false
		elif node == null or not _valid_state(node, record.state):
			return false
	for key in data:
		var parent_key: String = key.get_base_dir()
		while valid_key(parent_key):
			if data.has(parent_key) and data[parent_key].removed and not data[key].removed:
				return false
			parent_key = parent_key.get_base_dir()
	_restoring = true
	for key in data:
		if not data[key].removed and not _decode(node_for(key), data[key].state):
			_restoring = false
			return false
	# Detach after every state has been validated and applied, keeping child records addressable.
	for key in data:
		if data[key].removed:
			var node := node_for(key)
			if node != null:
				node.get_parent().remove_child(node)
				node.queue_free()
	_restoring = false
	return true

static func loot_records(data: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for key in data:
		var record: Variant = data[key]
		if record is Dictionary and record.get("kind") == "loot_point" and record.get("removed") == false \
				and record.get("state") is Dictionary:
			result[key] = record.state.duplicate(true)
	return result

static func _kind(node: Node) -> String:
	if node is ZombieSpawnPoint: return "spawn_point"
	if node is Door: return "door"
	if node is SearchableInteraction: return "search"
	if node is LootPoint: return "loot_point"
	if node is ChoppableTree: return "tree"
	if node is BerryBush: return "berry_bush"
	if node is WaterPump: return "water_pump"
	if node is Crop: return "crop"
	if node is FishNestSlot: return "fish_nest_slot"
	if node is FishNest and not node.get_parent() is FishNestSlot: return "fish_nest"
	if node is BunkerEntrance: return "bunker_entrance"
	if node is ShootingRangePanel: return "shooting_range"
	if node is DestructibleStructure: return "structure"
	return ""

static func _encode(node: Node) -> Dictionary:
	if node is Door: return {"opened": node.opened}
	return node.to_dict()

static func _valid_state(node: Node, state: Dictionary) -> bool:
	if node is ZombieSpawnPoint: return ZombieSpawnPoint.valid_record(state)
	if node is Door: return state.get("opened") is bool
	if node is SearchableInteraction: return SearchableInteraction.valid_record(state)
	if node is LootPoint: return LootPoint.valid_record(state)
	if node is ChoppableTree: return node.valid_record(state)
	if node is BerryBush: return node.valid_record(state)
	if node is WaterPump: return node.valid_record(state)
	if node is Crop: return node.valid_record(state)
	if node is FishNestSlot: return node.valid_record(state)
	if node is FishNest: return node.valid_record(state)
	if node is BunkerEntrance: return BunkerEntrance.valid_record(state)
	if node is ShootingRangePanel: return ShootingRangePanel.valid_record(state)
	if node is DestructibleStructure: return node.valid_record(state)
	return false

static func _decode(node: Node, state: Dictionary) -> bool:
	if node is Door:
		node.restore_opened(state.opened)
		return true
	return node.from_dict(state)
