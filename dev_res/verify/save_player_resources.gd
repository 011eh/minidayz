extends SceneTree

const StableSave = preload("res://dev_res/stable_save.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var errors := 0
	for path in ["res://character/player/player.tscn", "res://character/player/block_popup.tscn",
			"res://character/player/player_animations.tres", "res://mechanics/interaction_area.tscn",
			"res://character/player/detection_area.tscn", "res://item/item.tscn"]:
		var resource := load(path)
		if resource == null or StableSave.save(resource, path) != OK:
			errors += 1
	print("PLAYER_RESOURCES=6 ERRORS=%d" % errors)
	quit(int(errors > 0))
