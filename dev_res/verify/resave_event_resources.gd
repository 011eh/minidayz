extends SceneTree

const PATHS := [
	"res://environment/world/event_sites.tres",
	"res://bunker/bunker_entrance.tscn",
	"res://loot/airdrop_table.tres",
	"res://events/airdrop_crate.tscn",
	"res://gui/minimap_icons.tres",
	"res://gui/minimap.tscn",
]

func _initialize() -> void:
	call_deferred("_save_resources")

func _save_resources() -> void:
	var errors := 0
	for path in PATHS:
		var resource_id := ResourceLoader.get_resource_uid(path)
		if resource_id == ResourceUID.INVALID_ID:
			resource_id = ResourceUID.create_id()
		var resource := load(path)
		if resource == null or ResourceSaver.save(resource, path) != OK:
			errors += 1
			continue
		if ResourceSaver.set_uid(path, resource_id) != OK:
			errors += 1
	print("EVENT_RESOURCES_SAVED=%d ERRORS=%d" % [PATHS.size(), errors])
	quit(1 if errors else 0)
