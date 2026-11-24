extends SceneTree

const StableSave = preload("res://dev_res/stable_save.gd")
const UI_SCENES := ["res://gui/perks/perk_panel.tscn", "res://gui/perks/experience_hud.tscn"]
const EXISTING_SCENES := ["res://character/player/player.tscn", "res://world.tscn"]
const NEW_NODE_NAMES := ["Progression", "ExperienceHUD", "PerkPanel"]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var errors := 0
	var catalog: Resource = load("res://progression/perk_catalog.tres")
	for entry in catalog.entries:
		errors += int(StableSave.save(entry, entry.resource_path) != OK)
		_complete_references(entry.resource_path)
	errors += int(StableSave.save(catalog, catalog.resource_path) != OK)
	_complete_references(catalog.resource_path)
	var rewards := load("res://progression/creature_rewards.tres")
	errors += int(StableSave.save(rewards, rewards.resource_path) != OK)
	for path in UI_SCENES:
		var source: PackedScene = load(path)
		var root := source.instantiate()
		var packed := PackedScene.new()
		errors += int(packed.pack(root) != OK)
		errors += int(StableSave.save(packed, path) != OK)
		_complete_references(path)
		root.free()
	var holder := Node.new()
	for index in range(16):
		var child := Node.new()
		holder.add_child(child)
		child.owner = holder
	var identity_scene := PackedScene.new()
	errors += int(identity_scene.pack(holder) != OK)
	var temporary := "res://dev_res/verify/out/progression_node_ids.tscn"
	errors += int(ResourceSaver.save(identity_scene, temporary) != OK)
	holder.free()
	var ids: Array[String] = []
	for match in RegEx.create_from_string("unique_id=([0-9]+)").search_all(FileAccess.get_file_as_string(temporary)):
		ids.append(match.get_string(1))
	for path in EXISTING_SCENES:
		var text := FileAccess.get_file_as_string(path).replace("\r\n", "\n")
		for match in RegEx.create_from_string("(?m)^\\[node [^\\n]+\\]$").search_all(text):
			var header := match.get_string()
			var node_name := RegEx.create_from_string('name="([^"]+)"').search(header).get_string(1)
			if node_name in NEW_NODE_NAMES and not "unique_id=" in header:
				if ids.is_empty():
					errors += 1
					continue
				text = text.replace(header, header.trim_suffix("]") + " unique_id=%s]" % ids.pop_back())
		for match in RegEx.create_from_string('(?m)^\\[ext_resource type="([^"]+)" path="([^"]+)" id="([^"]+)"\\]$').search_all(text):
			var uid := _reference_uid(match.get_string(2))
			if uid != ResourceUID.INVALID_ID:
				text = text.replace(match.get_string(), '[ext_resource type="%s" uid="%s" path="%s" id="%s"]' % [
					match.get_string(1), ResourceUID.id_to_text(uid), match.get_string(2), match.get_string(3)])
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null or not file.store_string(text):
			errors += 1
	print("PROGRESSION_RESOURCES=18 UI_SCENES=2 ERRORS=%d" % errors)
	quit(int(errors > 0))

func _reference_uid(path: String) -> int:
	# A resource saved in this process may not yet be in the loader's UID cache.
	if path.ends_with(".tres") or path.ends_with(".tscn"):
		var header := FileAccess.get_file_as_string(path).get_slice("\n", 0)
		var found := RegEx.create_from_string('uid="([^"]+)"').search(header)
		if found != null:
			return ResourceUID.text_to_id(found.get_string(1))
	return ResourceLoader.get_resource_uid(path)

func _complete_references(path: String) -> void:
	var text := FileAccess.get_file_as_string(path)
	for match in RegEx.create_from_string('\\[ext_resource type="([^"]+)"(?: uid="[^"]+")? path="([^"]+)" id="([^"]+)"\\]').search_all(text):
		var uid := _reference_uid(match.get_string(2))
		if uid != ResourceUID.INVALID_ID:
			text = text.replace(match.get_string(), '[ext_resource type="%s" uid="%s" path="%s" id="%s"]' % [
				match.get_string(1), ResourceUID.id_to_text(uid), match.get_string(2), match.get_string(3)])
	FileAccess.open(path, FileAccess.WRITE).store_string(text)
