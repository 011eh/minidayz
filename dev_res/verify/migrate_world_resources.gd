extends SceneTree

const DIRECTORIES := ["res://game/difficulty", "res://environment/world/levels", "res://environment/world/decorations"]

func _initialize() -> void:
	var created := 0
	var errors := 0
	for directory in DIRECTORIES:
		for file in DirAccess.get_files_at(directory):
			if not file.ends_with(".tres"):
				continue
			var path: String = directory.path_join(file)
			if directory.ends_with("/levels"):
				var resource := load(path) as LevelProfile
				var error := LootSourceData.save_generated(resource, path)
				errors += int(error != OK)
			if ResourceLoader.get_resource_uid(path) < 0:
				var error := ResourceSaver.set_uid(path, ResourceUID.create_id())
				errors += int(error != OK)
				created += int(error == OK)
	print("WORLD_RESOURCE_UIDS_CREATED=%d ERRORS=%d" % [created, errors])
	quit(1 if errors > 0 else 0)
