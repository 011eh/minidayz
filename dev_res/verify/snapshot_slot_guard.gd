extends RefCounted

const TEMPORARY_SLOT := 17008

var _tree: SceneTree
var _save: Node
var _previous_slot := 0
var _slot_path := ""
var _owns_slot := false

func begin(tree: SceneTree, slot := TEMPORARY_SLOT) -> bool:
	_tree = tree
	_save = tree.root.get_node("SaveSystem")
	_slot_path = ProjectSettings.globalize_path(_save.slot_path(slot))
	if FileAccess.file_exists(_slot_path) or FileAccess.file_exists(_slot_path + ".tmp"):
		push_error("Snapshot slot is already occupied; no world was created.")
		return false
	_previous_slot = _save.active_slot
	_save.active_slot = slot
	_owns_slot = true
	return true

func finish() -> Error:
	if not _owns_slot:
		return OK
	var scene := _tree.current_scene
	_tree.current_scene = null
	if is_instance_valid(scene):
		scene.free()
	var result: Error = OK
	for path in [_slot_path, _slot_path + ".tmp"]:
		if FileAccess.file_exists(path):
			var removed := DirAccess.remove_absolute(path)
			if removed != OK:
				result = removed
	if is_instance_valid(_save):
		_save.active_slot = _previous_slot
	_owns_slot = false
	return result
