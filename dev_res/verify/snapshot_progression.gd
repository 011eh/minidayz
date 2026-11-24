extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var runner: GDScript = load("res://dev_res/verify/progression_snapshot_runner.gd")
	if runner == null or not runner.can_instantiate():
		quit(1)
		return
	root.add_child(runner.new())
