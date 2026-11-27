extends SceneTree

const SLOT := 17015

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var script := load("res://dev_res/verify/level_change_checks.gd") as GDScript
	if script == null or not script.can_instantiate():
		print("LEVEL_CHANGE_CHECKS=0 FAILED=1")
		quit(1)
		return
	var checks := script.new() as Node
	root.add_child(checks)
	var options := {}
	if OS.get_cmdline_user_args().has("--coast-state-only"):
		options["--coast-state-only"] = true
	if OS.get_cmdline_user_args().has("--interaction-only"):
		options["--interaction-only"] = true
	if OS.get_cmdline_user_args().has("--transaction-only"):
		options["--transaction-only"] = true
	if OS.get_cmdline_user_args().has("--lifecycle-only"):
		options["--lifecycle-only"] = true
	if OS.get_cmdline_user_args().has("--arrival-only"):
		options["--arrival-only"] = true
	if OS.get_cmdline_user_args().has("--boat-events-only"):
		options["--boat-events-only"] = true
	if OS.get_cmdline_user_args().has("--coast-only"):
		options["--coast-only"] = true
	if OS.get_cmdline_user_args().has("--mode-only"):
		options["--mode-only"] = true
	if OS.get_cmdline_user_args().has("--carry-only"):
		options["--carry-only"] = true
	var result: Dictionary = await checks.run(options)
	checks.queue_free()
	print("LEVEL_CHANGE_CHECKS=%d FAILED=%d" % [int(result.get("checks", 0)), int(result.get("failed", 1))])
	quit(1 if int(result.get("failed", 1)) > 0 else 0)
func _finish(checks: int, failures: int) -> void:
	print("LEVEL_CHANGE_CHECKS=%d FAILED=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)
