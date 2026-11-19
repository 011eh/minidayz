extends SceneTree

const Support = preload("res://dev_res/verify/verify_support.gd")
const SlotGuard = preload("res://dev_res/verify/snapshot_slot_guard.gd")
const GROUPS := {"tests": "res://test", "gui": "res://gui", "main": ["res://gui/main_menu.tscn"]}
const DEFAULT_FRAMES := 12
const MENU_SLOT := 17006
const MENU_ACCOUNT := "res://dev_res/verify/out/scenes/menu_account.json"

var _log := Support.EngineLog.new()
var _errors := 0
var _scene_count := 0
var _slots := SlotGuard.new()

func _initialize() -> void:
	OS.add_logger(_log)
	call_deferred("_run")

func _finalize() -> void:
	_slots.finish()

func _run() -> void:
	var paths: Array[String] = []
	var frames := DEFAULT_FRAMES
	var main_group := false
	var args := OS.get_cmdline_user_args()
	var index := 0
	while index < args.size():
		var argument := args[index]
		if argument in ["--group", "--frames"]:
			index += 1
			if index >= args.size():
				_error("参数缺少值：" + argument)
				break
			var value := args[index]
			if argument == "--group":
				if not GROUPS.has(value):
					_error("未知场景组：" + value)
				elif GROUPS[value] is Array:
					main_group = main_group or value == "main"
					for path in GROUPS[value]:
						paths.append(path)
				else:
					_collect_scenes(GROUPS[value], paths)
			elif not value.is_valid_int() or value.to_int() < 1:
				_error("--frames 必须是正整数")
			else:
				frames = value.to_int()
		elif argument.begins_with("--"):
			_error("未知参数：" + argument)
		else:
			paths.append(argument)
		index += 1
	if paths.is_empty():
		_error("没有待验证的场景；指定场景路径或 --group tests/gui/main")
	if _errors > 0:
		_finish()
		return
	paths.sort()
	var config := root.get_node("GameConfig")
	var saved_seed: int = config.map_seed
	var saved_level: int = config.level
	for path in paths:
		var seeds: Array[int] = [saved_seed]
		if main_group and path == "res://gui/main_menu.tscn":
			seeds = [1, 2, 3]
		for map_seed in seeds:
			if main_group and path == "res://gui/main_menu.tscn":
				config.map_seed = map_seed
				config.level = 0
			if main_group and path == "res://gui/main_menu.tscn":
				await _run_menu_start(path, frames, map_seed)
			else:
				await _run_scene(path, frames, map_seed)
	config.map_seed = saved_seed
	config.level = saved_level
	_finish()

func _run_menu_start(path: String, frames: int, map_seed: int) -> void:
	_scene_count += 1
	var before := _errors
	var save_system := root.get_node("SaveSystem")
	var roster := root.get_node("CharacterRoster")
	var account_before: Dictionary = roster.to_dict()
	var account_path_before: String = roster._profile_path
	var account_blocked_before: bool = roster._storage_blocked
	var account_message_before: String = roster.last_message
	roster.bind_stats(null)
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MENU_ACCOUNT.get_base_dir())) != OK \
			or JsonStore.write_record(MENU_ACCOUNT, {"version": roster.VERSION, "unlocked": []}) != OK \
			or roster.load_profile(MENU_ACCOUNT) != OK:
		_error("无法准备独立主场景账号。")
		_restore_account(roster, account_before, account_path_before, account_blocked_before, account_message_before)
		return
	save_system.delete_slot(MENU_SLOT)
	var packed := load(path) as PackedScene
	var menu: Node = packed.instantiate() if packed != null else null
	if menu == null:
		_error("无法加载主菜单。")
	else:
		menu.slot = MENU_SLOT
		root.add_child(menu)
		current_scene = menu
		await process_frame
		menu.show_new_game()
		menu.seed_input.text = str(map_seed)
		menu.start_button.pressed.emit()
		for frame in range(600):
			if is_instance_valid(current_scene) and current_scene.scene_file_path == "res://world.tscn" \
					and current_scene.is_world_ready and not save_system._busy:
				break
			await process_frame
		var world: Node = current_scene
		if world == null or world.scene_file_path != "res://world.tscn" or not world.is_world_ready \
				or not world.player.can_control() or world.ground.world_seed != map_seed:
			_error("主菜单新局未就绪或种子未按设置注入：seed=%d" % map_seed)
		else:
			for frame in range(frames):
				await physics_frame
				await create_timer(0.0, true, true, true).timeout
		await save_system.return_to_menu(false)
		await process_frame
		await process_frame
		if is_instance_valid(current_scene):
			current_scene.queue_free()
			current_scene = null
		await process_frame
		save_system.delete_slot(MENU_SLOT)
		save_system.active_slot = save_system.DEFAULT_SLOT
	_restore_account(roster, account_before, account_path_before, account_blocked_before, account_message_before)
	_take_engine_errors(path)
	print("SCENE=%s SEED=%d FRAMES=%d ERRORS=%d" % [path, map_seed, frames, _errors - before])

func _restore_account(roster: Node, record: Dictionary, path: String, blocked: bool, message: String) -> void:
	if not roster.from_dict(record):
		_error("无法恢复原场景账号内存。")
	roster._profile_path = path
	roster._storage_blocked = blocked
	roster.last_message = message

func _run_scene(path: String, frames: int, map_seed: int) -> void:
	_scene_count += 1
	var before := _errors
	var packed := ResourceLoader.load(path, "PackedScene") as PackedScene
	if packed == null:
		_error("无法加载场景：" + path)
	elif path == "res://world.tscn" and not _slots.begin(self):
		_error("专用验证存档槽已被占用，未启动主场景。")
	else:
		var scene := packed.instantiate()
		root.add_child(scene)
		current_scene = scene
		for frame in range(frames):
			await physics_frame
			await create_timer(0.0, true, true, true).timeout
		if path == "res://world.tscn":
			for frame in range(frames):
				if scene.is_world_ready:
					break
				await process_frame
			if not scene.is_world_ready or not scene.player.can_control() or (map_seed != 0 and scene.ground.world_seed != map_seed):
				_error("主场景未就绪或种子未按 GameConfig 注入：seed=%d" % map_seed)
		scene.queue_free()
		for frame in range(2):
			await process_frame
		if _slots.finish() != OK:
			_error("无法清理专用验证存档槽。")
	_take_engine_errors(path)
	print("SCENE=%s SEED=%d FRAMES=%d ERRORS=%d" % [path, map_seed, frames, _errors - before])

func _collect_scenes(directory: String, paths: Array[String]) -> void:
	if DirAccess.open(directory) == null:
		_error("无法读取场景目录：" + directory)
		return
	for file in DirAccess.get_files_at(directory):
		if file.ends_with(".tscn"):
			var path := directory.path_join(file)
			if not paths.has(path):
				paths.append(path)
	for child in DirAccess.get_directories_at(directory):
		if not child.begins_with("."):
			_collect_scenes(directory.path_join(child), paths)

func _take_engine_errors(path: String) -> void:
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING:
			_error("ENGINE scene=%s %s:%d %s" % [path, event.source, event.line, event.message])

func _error(message: String) -> void:
	_errors += 1
	print("ERROR " + message)

func _finish() -> void:
	_take_engine_errors("runner")
	print("SCENES=%d ERRORS=%d" % [_scene_count, _errors])
	OS.remove_logger(_log)
	quit(1 if _errors > 0 else 0)
