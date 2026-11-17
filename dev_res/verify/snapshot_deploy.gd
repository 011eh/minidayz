extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var runner := load("res://dev_res/verify/deployment_snapshot_runner.gd") as GDScript
	if runner == null or not runner.can_instantiate():
		quit(1)
		return
	root.add_child(runner.new())
