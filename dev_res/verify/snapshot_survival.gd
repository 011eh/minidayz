extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var script: GDScript = load("res://dev_res/verify/survival_snapshot_runner.gd")
	if script == null or not script.can_instantiate():
		quit(1)
		return
	root.add_child(script.new())