extends SceneTree

const Support = preload("res://dev_res/verify/verify_support.gd")

var _log := Support.EngineLog.new()

func _initialize() -> void:
	OS.add_logger(_log)
	call_deferred("_run")

func _run() -> void:
	# Command-line scripts compile before autoload registration; load project types after startup.
	var script := load("res://dev_res/verify/items_data.gd") as GDScript
	if script == null or not script.can_instantiate():
		print("ITEMS=0 ERRORS=1 WARNINGS=0")
		OS.remove_logger(_log)
		quit(1)
		return
	var verifier := script.new() as Node
	root.add_child(verifier)
	verifier.run(_log)
