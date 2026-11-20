class_name ItemTestWorld
extends RefCounted

static var _scratch_nodes: Array[WorldItem] = []
static var _nodes: Dictionary[int, WorldItem] = {}

static func find(value: Item) -> WorldItem:
	if value == null:
		return null
	var node: Variant = _nodes.get(value.get_instance_id())
	if is_instance_valid(node) and not node.is_queued_for_deletion():
		return node
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		for candidate in tree.root.find_children("*", "WorldItem", true, false):
			if not candidate.is_queued_for_deletion() and candidate.instance == value:
				_nodes[value.get_instance_id()] = candidate
				return candidate
	return null

static func world(value: Variant) -> WorldItem:
	if value is WorldItem:
		return value
	if not value is Item:
		return null
	var node := find(value)
	if node == null:
		node = WorldItem.create(value)
		_scratch_nodes.append(node)
		_nodes[value.get_instance_id()] = node
	return node

static func add(parent: Node, value: Item) -> void:
	parent.add_child(world(value))

static func parent(value: Item) -> Node:
	var node := find(value)
	return node.get_parent() if node != null else null

static func position(value: Item, global := false) -> Vector2:
	var node := world(value)
	return node.global_position if global else node.position

static func set_position(value: Item, position: Vector2, global := false) -> void:
	var node := world(value)
	if global:
		node.global_position = position
	else:
		node.position = position

static func dispose(value: Item) -> void:
	value.consumed = true

static func removed(value: Item) -> bool:
	return not Item.is_live(value)

static func clear_created(items: Array[Item]) -> void:
	for node in _scratch_nodes:
		if is_instance_valid(node) and node.get_parent() == null:
			node.free()
	_scratch_nodes.clear()
	for item in items:
		var node := find(item)
		if node != null and node.get_parent() == null:
			node.free()
	items.clear()
	_nodes.clear()
