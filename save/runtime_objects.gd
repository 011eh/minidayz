class_name RuntimeObjects
extends RefCounted

const ID_META := &"persistent_runtime_id"
const SCENES := {
	"fence_h": preload("res://deploy/fence_h.tscn"),
	"fence_v": preload("res://deploy/fence_v.tscn"),
	"barbed_wire_h": preload("res://deploy/barbed_wire_h.tscn"),
	"barbed_wire_v": preload("res://deploy/barbed_wire_v.tscn"),
	"tent": preload("res://deploy/tent.tscn"),
	"campfire": preload("res://deploy/campfire.tscn"),
	"bear_trap": preload("res://deploy/bear_trap.tscn"),
	"landmine": preload("res://deploy/landmine.tscn"),
	"claymore": preload("res://deploy/claymore.tscn"),
	"crop_tomato": preload("res://environment/objects/crop_tomato.tscn"),
	"crop_pepper": preload("res://environment/objects/crop_pepper.tscn"),
	"crop_squash": preload("res://environment/objects/crop_squash.tscn"),
}

var _root: WeakRef
var _player: WeakRef
var _entries: Dictionary = {}
var _next_id := 1
var _restoring := false
var _suspended_ticks: Array[WeakRef] = []

func capture(root: Node2D, player: Player = null) -> bool:
	if _restoring or not WorldActionContext.is_retained(root):
		return false
	var entries: Dictionary = {}
	var next_id := _next_id
	var pending: Array[Node] = []
	pending.assign(root.get_children())
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if not WorldActionContext.is_retained(node):
			continue
		if not _supported(node):
			pending.append_array(node.get_children())
			continue
		var factory := _factory_for(node)
		if factory.is_empty() or (node is Trap and not node.can_save()) \
				or (node is ShrapnelBurst and not node.can_save()):
			return false
		var id: Variant = node.get_meta(ID_META, "")
		if id == "":
			if next_id >= SaveRecord.MAX_SAFE_JSON_INTEGER:
				return false
			id = "runtime_%d" % next_id
			next_id += 1
		elif not valid_id(id):
			return false
		next_id = maxi(next_id, String(id).get_slice("_", 1).to_int() + 1)
		if entries.has(id):
			return false
		entries[id] = {"node": weakref(node), "factory": factory}
	for id in entries:
		entries[id].node.get_ref().set_meta(ID_META, id)
	_root = weakref(root)
	_player = weakref(player) if WorldActionContext.is_retained(player) else null
	_entries = entries
	_next_id = next_id
	return true

static func valid_id(id: Variant) -> bool:
	if not id is String:
		return false
	var parts: PackedStringArray = id.split("_")
	return parts.size() == 2 and parts[0] == "runtime" and parts[1].is_valid_int() \
		and str(parts[1].to_int()) == parts[1] \
		and parts[1].to_int() > 0 and parts[1].to_int() < SaveRecord.MAX_SAFE_JSON_INTEGER

func node_for(id: String) -> Node2D:
	if not _entries.has(id) or _root == null:
		return null
	var node := _entries[id].node.get_ref() as Node2D
	var root := _root.get_ref() as Node2D
	return node if WorldActionContext.is_retained(node) and WorldActionContext.is_retained(root) \
		and root.is_ancestor_of(node) and node.get_meta(ID_META, "") == id else null

func to_dict() -> Dictionary:
	var root := _root.get_ref() as Node2D if _root != null else null
	var player := _player.get_ref() as Player if _player != null else null
	if _restoring or not WorldActionContext.is_retained(root) or not _invertible(root.global_transform):
		return {}
	var objects: Array = []
	var ids: Array = _entries.keys()
	ids.sort()
	for id in ids:
		var node := node_for(id)
		if node == null:
			continue
		if (node is Trap and not node.can_save()) or (node is ShrapnelBurst and not node.can_save()):
			return {}
		var owner := ""
		if node is Crop:
			var planter := node.planter.get_ref() as Node if node.planter != null else null
			if planter != null and planter != player:
				return {}
			if planter == player and player != null:
				owner = "player"
			elif node.perk_query.is_valid():
				return {}
		elif node is Trap and node.arm_remaining > 0.0 and node.planter() != null:
			if node.planter() != player:
				return {}
			owner = "player"
		var pose := node.transform if node.get_parent() == root else root.global_transform.affine_inverse() * node.global_transform
		if not _invertible(pose):
			return {}
		objects.append({"id": id, "factory": _entries[id].factory, "transform": _encode_transform(pose),
			"owner": owner, "state": _state_for(node)})
	return {"next_id": _next_id, "objects": objects}

func from_dict(data: Dictionary, root: Node2D, player: Player = null) -> bool:
	if _restoring or not SaveRecord.json_value(data) or not WorldActionContext.is_live(root) \
			or not _invertible(root.global_transform) \
			or not SaveRecord.integer(data.get("next_id"), 1) or not data.get("objects") is Array:
		return false
	# The aggregate restores into a fresh world; refuse an existing runtime population.
	var pending: Array[Node] = []
	pending.assign(root.get_children())
	while not pending.is_empty():
		var existing: Node = pending.pop_back()
		if WorldActionContext.is_retained(existing) and _supported(existing):
			return false
		pending.append_array(existing.get_children())
	_restoring = true
	var prepared: Dictionary = {}
	for record in data.objects:
		if not record is Dictionary or not valid_id(record.get("id")) \
				or record.id.get_slice("_", 1).to_int() >= data.next_id or prepared.has(record.id) \
				or not record.get("factory") is String or not record.get("state") is Dictionary \
				or not _valid_transform(record.get("transform")) or record.get("owner") not in ["", "player"] \
				or (record.owner == "player" and (not WorldActionContext.is_retained(player) or not player.is_node_ready())):
			return _discard(prepared)
		var node := _create(record.factory)
		if node == null:
			return _discard(prepared)
		prepared[record.id] = {"node": node, "factory": record.factory}
		var keys := _state_for(node).keys()
		if keys.size() != record.state.size() or not keys.all(func(key): return record.state.has(key)) \
				or not node.valid_record(record.state) \
				or (node is Trap and record.state.triggered) \
				or (record.owner == "player" and not (node is Crop or (node is Trap and record.state.arm_remaining > 0.0))):
			return _discard(prepared)
		if not node.from_dict(record.state):
			return _discard(prepared)
		node.transform = _decode_transform(record.transform)
		node.name = record.id
		node.set_meta(ID_META, record.id)
		if node is Crop:
			node.bind_planter(player if record.owner == "player" else null)
		elif node is Trap:
			node.bind_planter(player if record.owner == "player" else null)
	_entries.clear()
	_suspended_ticks.clear()
	_root = weakref(root)
	_player = weakref(player) if WorldActionContext.is_retained(player) else null
	_next_id = int(data.next_id)
	for id in prepared:
		var node: Node2D = prepared[id].node
		root.add_child(node)
		_entries[id] = {"node": weakref(node), "factory": prepared[id].factory}
		if node.is_physics_processing():
			_suspended_ticks.append(weakref(node))
			node.set_physics_process(false)
	_restoring = false
	return true

func resume_ticks() -> void:
	if _restoring:
		return
	for reference in _suspended_ticks:
		var node := reference.get_ref() as Node
		if WorldActionContext.is_live(node):
			node.set_physics_process(true)
	_suspended_ticks.clear()

func _discard(prepared: Dictionary) -> bool:
	for entry in prepared.values():
		entry.node.free()
	_restoring = false
	return false

static func _supported(node: Node) -> bool:
	return node is DestructibleStructure or node is BarbedWire or node is Campfire \
		or node is Trap or node is Crop or node is ShrapnelBurst

static func _factory_for(node: Node) -> String:
	if node is ShrapnelBurst:
		return "shrapnel"
	for factory in SCENES:
		if node.scene_file_path == SCENES[factory].resource_path:
			return factory
	return ""

static func _create(factory: String) -> Node2D:
	if factory == "shrapnel":
		return ShrapnelBurst.new()
	return SCENES[factory].instantiate() as Node2D if SCENES.has(factory) else null

static func _state_for(node: Node2D) -> Dictionary:
	var state: Dictionary = node.to_dict()
	for key in ["scene", "position", "rotation"]:
		state.erase(key)
	return state

static func _invertible(pose: Transform2D) -> bool:
	return pose.is_finite() and is_finite(pose.determinant()) and pose.determinant() != 0.0

static func _encode_transform(pose: Transform2D) -> Array:
	return [[pose.x.x, pose.x.y], [pose.y.x, pose.y.y], [pose.origin.x, pose.origin.y]]

static func _valid_transform(value: Variant) -> bool:
	return value is Array and value.size() == 3 and SaveRecord.vector(value[0]) \
		and SaveRecord.vector(value[1]) and SaveRecord.vector(value[2]) and _invertible(_decode_transform(value))

static func _decode_transform(value: Array) -> Transform2D:
	return Transform2D(Vector2(value[0][0], value[0][1]), Vector2(value[1][0], value[1][1]), Vector2(value[2][0], value[2][1]))
