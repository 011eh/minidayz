extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var script := load("res://dev_res/verify/bunker_importer.gd") as GDScript
	if script == null or not script.can_instantiate():
		quit(1)
		return
	var importer := script.new() as Node
	root.add_child(importer)
	quit(importer.run())
