extends SceneTree

const Support = preload("res://dev_res/verify/verify_support.gd")
const GROUPS := {"items": "res://dev_res/verify/gameplay_items.gd", "core": "res://dev_res/verify/gameplay_core.gd",
	"loot": "res://dev_res/verify/gameplay_loot.gd", "combat": "res://dev_res/verify/gameplay_combat.gd",
	"creature": "res://dev_res/verify/gameplay_creature.gd", "status_services": "res://dev_res/verify/gameplay_status_services.gd",
	"survival": "res://dev_res/verify/gameplay_survival.gd", "buildings": "res://dev_res/verify/gameplay_buildings.gd",
	"player": "res://dev_res/verify/gameplay_player.gd", "progression": "res://dev_res/verify/gameplay_progression.gd",
	"harvest": "res://dev_res/verify/gameplay_harvest.gd", "deploy": "res://dev_res/verify/gameplay_deploy.gd",
	"vehicle": "res://dev_res/verify/gameplay_vehicle.gd", "events": "res://dev_res/verify/gameplay_events.gd",
	"save": "res://dev_res/verify/gameplay_save.gd", "modes": "res://dev_res/verify/gameplay_modes.gd",
	"level_change": "res://dev_res/verify/level_change_checks.gd",
	"map_boundary": "res://dev_res/verify/gameplay_map_boundary.gd"}

var _log := Support.EngineLog.new()

func _initialize() -> void:
	OS.add_logger(_log)
	call_deferred("_run")

func _run() -> void:
	TranslationServer.set_locale("en")
	root.get_node("CharacterRoster").bind_stats(null)
	var args := Support.parse_args(OS.get_cmdline_user_args(), ["--only", "--case"], ["--list"])
	var group: String = args.get("--only", "items")
	if args.has("error") or not GROUPS.has(group):
		print("FAIL " + str(args.get("error", "未知用例组：" + group)))
		_finish(0, 1)
		return
	if args.has("--list") and group not in ["save", "modes"]:
		print("FAIL Case listing is available for save and modes.")
		_finish(0, 1)
		return
	# Load cases after autoload registration; preloading player/UI scenes in -s runs is too early.
	var script: GDScript = load(GROUPS[group])
	if script == null or not script.can_instantiate():
		_finish(0, 1)
		return
	var runner: Node = script.new()
	root.add_child(runner)
	var result: Dictionary = await runner.run(args, _log)
	runner.queue_free()
	await process_frame
	await process_frame
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING:
			print("FAIL ENGINE " + event.message)
			result.failed += 1
	_finish(result.cases, result.failed)

func _finish(cases: int, failed: int) -> void:
	print("CASES=%d FAILED=%d" % [cases, failed])
	OS.remove_logger(_log)
	quit(1 if failed > 0 else 0)
