class_name WorldState
extends Node

signal environment_changed

var in_bunker: bool:
	get: return bunker_depth > 0
var forced_day: bool:
	get: return in_bunker
var precipitation_blocked: bool:
	get: return in_bunker
var bunker_depth := 0
var surface_position := Vector2.ZERO
var entrance_path := NodePath()
var _restoring := false

func _enter_tree() -> void:
	add_to_group(&"world_state")

func enter(depth: int, return_position: Vector2, source_path: NodePath) -> void:
	if _restoring:
		return
	bunker_depth = depth
	surface_position = return_position
	entrance_path = source_path
	environment_changed.emit()

func leave() -> void:
	if _restoring:
		return
	bunker_depth = 0
	environment_changed.emit()

func to_dict() -> Dictionary:
	return {"bunker_depth": bunker_depth, "surface_position": [surface_position.x, surface_position.y],
		"entrance_path": String(entrance_path)}

static func valid_record(record: Dictionary) -> bool:
	return SaveRecord.json_value(record) and SaveRecord.integer(record.get("bunker_depth"), 0, 3) \
		and SaveRecord.vector(record.get("surface_position")) and record.get("entrance_path") is String \
		and _valid_path(record.entrance_path) and (record.bunker_depth == 0 or not record.entrance_path.is_empty())

static func _valid_path(path: String) -> bool:
	if path.is_empty():
		return true
	for part in path.split("/"):
		if part.is_empty() or part in [".", ".."] or part.contains(":") or part.contains("@"):
			return false
	return true

func can_restore(record: Dictionary) -> bool:
	return not _restoring and valid_record(record)

func from_dict(record: Dictionary) -> bool:
	if not can_restore(record):
		return false
	_restoring = true
	bunker_depth = int(record.bunker_depth)
	surface_position = Vector2(record.surface_position[0], record.surface_position[1])
	entrance_path = NodePath(record.entrance_path)
	environment_changed.emit()
	_restoring = false
	return true
