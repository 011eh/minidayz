extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var generator: GDScript = load("res://dev_res/item_res_util.gd")
	var result: Dictionary = generator.generate_all()
	for message in result.errors:
		print("ERROR " + message)
	for message in result.skipped:
		print("SKIPPED " + message)
	print("GENERATED=%d ERRORS=%d SKIPPED=%d" % [result.paths.size(), result.errors.size(), result.skipped.size()])
	quit(1 if not result.errors.is_empty() else 0)
