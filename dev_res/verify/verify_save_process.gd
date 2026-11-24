extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var script: GDScript = load("res://dev_res/verify/save_process_cases.gd")
	if script == null or not script.can_instantiate():
		quit(1)
		return
	var runner: Node = script.new()
	root.add_child(runner)
	await runner.run()
