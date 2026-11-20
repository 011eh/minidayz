extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.add_child(load("res://dev_res/verify/snapshot_inventory_steps.gd").new())
