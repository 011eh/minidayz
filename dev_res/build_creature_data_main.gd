extends SceneTree

## Entry point for build_creature_data.gd; loads it after autoload registration (its classes read GameConfig).
## --headless --path . -s res://dev_res/build_creature_data_main.gd

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var builder = load("res://dev_res/build_creature_data.gd").new()
	quit(1 if builder.build() > 0 else 0)
