extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute("res://dev_res/verify/out/status")
	var config := root.get_node("GameConfig")
	config.map_seed = 1
	config.level = 0
	var world := load("res://world.tscn").instantiate() as Node2D
	root.add_child(world)
	for frame in range(90):
		if world.is_world_ready:
			break
		await physics_frame
		await create_timer(0.0, true, true, true).timeout
	if not world.is_world_ready:
		quit(1)
		return
	world.player.set_physics_process(false)
	world.player.status.process_mode = Node.PROCESS_MODE_DISABLED
	world.player.status.health = 55.0
	world.player.status.hunger = 65.0
	world.player.status.thirst = 75.0
	world.player.status.temperature = 85.0
	world.player.status.is_sick = true
	world.player.status.start_bleeding()
	world.player.status.start_vitamins(5.0)
	world.status_ui.update_status_ui()
	world.status_ui.sick_tween.pause()
	world.status_ui.bleeding_tween.pause()
	for name in ["first", "second"]:
		if name == "second":
			world.status_ui.sick_tween.custom_step(2.01)
		await RenderingServer.frame_post_draw
		var path: String = "res://dev_res/verify/out/status/status_" + name + ".png"
		var error := root.get_texture().get_image().save_png(path)
		print("STATUS_SERVICES_SCREENSHOT path=%s error=%d" % [path, error])
		if error != OK:
			quit(1)
			return
	world.queue_free()
	await process_frame
	await process_frame
	quit(0)
