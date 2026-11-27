class_name MinimapState
extends Node

signal markers_changed
signal scan_finished(actor: Player, count: int)

const SCAN_RADIUS := 5000.0
const WRECK_FEATURES := [WorldGrid.Feature.HELI_WRECK, WorldGrid.Feature.HAMMER_WRECK]

var world: GameWorld
var _scanned: Dictionary[Vector2i, int] = {}
var _registered: Dictionary[StringName, Dictionary] = {}
var _restoring := false

func setup(value: GameWorld) -> void:
	if not _restoring:
		world = value

func can_scan(actor: Player) -> bool:
	return not _restoring and WorldActionContext.is_live(world) and WorldActionContext.is_live(actor) \
		and world.player == actor and world.is_ancestor_of(actor) and actor.can_process() \
		and actor.input_enabled and actor.status.health > 0.0 \
		and not world.world_state.in_bunker and actor.locks.allows(ControlLocks.ITEMS)

func scan(actor: Player) -> int:
	if not can_scan(actor):
		return -1
	var count := 0
	for record in world.ground.grid.feature_snapshot():
		var block: Vector2i = record.block
		var feature := world.ground.grid.get_feature(block)
		if feature not in WRECK_FEATURES:
			continue
		var site := _site_at(block)
		if WorldActionContext.is_live(site) and site.global_position.distance_to(actor.global_position) <= SCAN_RADIUS:
			_scanned[block] = feature
			count += 1
	markers_changed.emit()
	scan_finished.emit(actor, count)
	return count

func map_position(global_point: Vector2) -> Vector2:
	return world.ground.to_local(global_point) * MinimapIconSet.CELL_SIZE / WorldGrid.BLOCK_PX

func _site_at(block: Vector2i) -> Node2D:
	return world.ground.locations_root.get_node_or_null("Block_%d_%d/EventSite" % [block.x, block.y]) as Node2D

func register_storage(id: StringName, target: Node2D, hidden := true) -> bool:
	if _restoring or id == &"" or _registered.has(id) or not _surface_node(target):
		return false
	_registered[id] = {"node": weakref(target), "hidden": hidden}
	markers_changed.emit()
	return true

func set_storage_hidden(id: StringName, hidden: bool) -> bool:
	if _restoring or not _registered.has(id):
		return false
	_registered[id].hidden = hidden
	markers_changed.emit()
	return true

func unregister_storage(id: StringName) -> void:
	if _restoring:
		return
	if _registered.erase(id):
		markers_changed.emit()

func _surface_node(node: Node) -> bool:
	return WorldActionContext.is_live(world) and WorldActionContext.is_live(node) \
		and world.entities.is_ancestor_of(node)

func marker_snapshot() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not WorldActionContext.is_live(world):
		return result
	if is_instance_valid(world.island_boat) and WorldActionContext.is_live(world.island_boat) and world.island_boat.discovered:
		result.append(_marker("island_boat", &"BOAT", world.island_boat.global_position))
	for record in world.ground.grid.feature_snapshot():
		var block: Vector2i = record.block
		var site := _site_at(block)
		if not WorldActionContext.is_live(site):
			continue
		if site is BunkerEntrance and site.discovered:
			result.append(_marker("bunker_%d_%d" % [block.x, block.y], &"BUNKER", site.global_position))
		elif _scanned.has(block) and _scanned[block] == world.ground.grid.get_feature(block):
			result.append(_marker("wreck_%d_%d" % [block.x, block.y],
				&"HELI_WRECK" if _scanned[block] == WorldGrid.Feature.HELI_WRECK else &"HAMMER_WRECK", site.global_position))
	for node in get_tree().get_nodes_in_group(&"structure"):
		if node is Tent and _surface_node(node) and node.structure_health != null and node.structure_health.health > 0.0:
			result.append(_marker(String(world.get_path_to(node)), &"TENT", node.global_position))
	for id in _registered:
		var node: Node2D = _registered[id].node.get_ref()
		if _registered[id].hidden and _surface_node(node):
			result.append(_marker("storage_" + String(id), &"HIDDEN_STORAGE", node.global_position))
	if WorldActionContext.is_live(world.airdrop_system):
		for crate in world.airdrop_system.active_crates():
			result.append(_marker("airdrop_%d" % crate.crate_id, &"AIRDROP", crate.global_position))
	return result

func _marker(id: String, kind: StringName, point: Vector2) -> Dictionary:
	return {"id": id, "kind": kind, "position": map_position(point)}

func to_dict() -> Dictionary:
	var records: Array[Dictionary] = []
	for y in WorldGrid.SIZE_IN_BLOCKS:
		for x in WorldGrid.SIZE_IN_BLOCKS:
			var block := Vector2i(x, y)
			if _scanned.has(block):
				records.append({"block": [x, y], "feature": WorldGrid.Feature.find_key(_scanned[block])})
	return {"scanned_wrecks": records}

func valid_record(record: Dictionary) -> bool:
	if not SaveRecord.json_value(record) or not WorldActionContext.is_live(world) \
			or not WorldActionContext.is_live(world.ground) or world.ground.grid == null \
			or not record.get("scanned_wrecks") is Array:
		return false
	var replacement: Dictionary[Vector2i, int] = {}
	for entry in record.scanned_wrecks:
		if not entry is Dictionary or not entry.get("block") is Array or entry.block.size() != 2 \
				or not entry.get("feature") is String or not WorldGrid.Feature.has(entry.feature):
			return false
		for coordinate in entry.block:
			if not SaveRecord.integer(coordinate, 0, WorldGrid.SIZE_IN_BLOCKS - 1):
				return false
		var block := Vector2i(entry.block[0], entry.block[1])
		var feature: int = WorldGrid.Feature[entry.feature]
		if feature not in WRECK_FEATURES or world.ground.grid.get_feature(block) != feature or replacement.has(block):
			return false
		replacement[block] = feature
	return true

func can_restore(record: Dictionary) -> bool:
	return not _restoring and valid_record(record)

func from_dict(record: Dictionary) -> bool:
	if not can_restore(record):
		return false
	var replacement: Dictionary[Vector2i, int] = {}
	for entry in record.scanned_wrecks:
		replacement[Vector2i(entry.block[0], entry.block[1])] = WorldGrid.Feature[entry.feature]
	_restoring = true
	_scanned = replacement
	markers_changed.emit()
	_restoring = false
	return true
