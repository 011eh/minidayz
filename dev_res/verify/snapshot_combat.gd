extends SceneTree

## Non-headless screenshots of the debug firing range (melee hit, pistol shot, shotgun shot) into out/combat/.

const Support = preload("res://dev_res/verify/verify_support.gd")

var _log := Support.EngineLog.new()

func _initialize() -> void:
	OS.add_logger(_log)
	call_deferred("_run")

func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1080, 720)
	# Player scripts depend on autoloads, so the steps load only after registration.
	var steps: Node = load("res://dev_res/verify/snapshot_combat_steps.gd").new()
	root.add_child(steps)
	var errors: int = await steps.run()
	steps.queue_free()
	await process_frame
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING:
			errors += 1
			print("ERROR " + Support.event_text(event))
	print("SNAPSHOT_ERRORS=%d" % errors)
	OS.remove_logger(_log)
	quit(1 if errors > 0 else 0)
