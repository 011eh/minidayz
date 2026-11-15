extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var runner: GDScript = load("res://dev_res/verify/harvest_snapshot_runner.gd")
	if runner == null or not runner.can_instantiate():
		quit(1)
		return
	root.add_child(runner.new())
