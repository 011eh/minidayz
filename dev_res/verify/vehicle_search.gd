extends SceneTree

const Support = preload("res://dev_res/verify/verify_support.gd")
var _log := Support.EngineLog.new()

func _initialize() -> void:
	OS.add_logger(_log)
	call_deferred("_run")

func _run() -> void:
	var runner := load("res://dev_res/verify/vehicle_search_cases.gd").new() as Node
	root.add_child(runner)
	var result: Dictionary = await runner.run()
	runner.queue_free()
	await process_frame
	await process_frame
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING:
			print("FAIL ENGINE " + event.message)
			result.errors += 1
	print("VEHICLE_SEARCH checks=%d render_checks=%d errors=%d" % [result.checks, result.render_checks, result.errors])
	OS.remove_logger(_log)
	quit(1 if result.errors > 0 else 0)
