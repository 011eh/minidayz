extends SceneTree

const Support = preload("res://dev_res/verify/verify_support.gd")
var _log := Support.EngineLog.new()
var _runner: Node
var _finishing := false

func _initialize() -> void:
	OS.add_logger(_log)
	call_deferred("_run")

func _run() -> void:
	root.get_node("CharacterRoster").bind_stats(null)
	var args := Support.parse_args(OS.get_cmdline_user_args(), ["--operation", "--play-seconds", "--out"])
	if args.has("error"):
		print("ERROR " + args.error)
		_finish(1)
		return
	var output: String = args.get("--out", "res://dev_res/verify/out/menu/")
	var account_path := output.path_join("character_account.json")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(account_path.get_base_dir()))
	if JsonStore.write_record(account_path, {"version": 1, "unlocked": []}) != OK \
			or root.get_node("CharacterRoster").load_profile(account_path) != OK:
		print("ERROR cannot prepare the isolated menu account")
		_finish(1)
		return
	create_timer(240.0).timeout.connect(func():
		print("ERROR menu capture timeout")
		_finish(1))
	var script: GDScript = load("res://dev_res/verify/menu_snapshot_runner.gd")
	if script == null or not script.can_instantiate():
		_finish(1)
		return
	_runner = script.new()
	root.add_child(_runner)
	var result: int = await _runner.run(args)
	if not _finishing:
		_finish(result)

func _finish(result: int) -> void:
	if _finishing:
		return
	_finishing = true
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING:
			print("ERROR " + event.message)
			result = 1
	OS.remove_logger(_log)
	quit(result)
