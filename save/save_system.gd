extends Node

signal slot_saved(slot: int)
signal load_failed(message: String)
signal world_changed(world: GameWorld)
signal menu_requested(message: String)
signal menu_transition_failed(message: String)

const VERSION := 1
const DEFAULT_SLOT := 0
const WORLD_SCENE := "res://world.tscn"
const MENU_SCENE := "res://gui/main_menu.tscn"
const CONFIG_SCRIPT := preload("res://game/game_config.gd")
const MIGRATIONS := {}
const AUTOSAVE_PERIOD := 90.0
const LOAD_RESAVE_DELAY := 2.0

var last_message := ""
var active_slot := DEFAULT_SLOT
var _world: GameWorld
var _player: Player
var _bindings := SignalBindings.new()
var _player_bindings := SignalBindings.new()
var _busy := false
var _quitting := false
var _autosave_elapsed := 0.0
var _load_resave_remaining := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().auto_accept_quit = false
	get_tree().scene_changed.connect(_observe_scene)
	call_deferred("_observe_scene")

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_game()

func _process(delta: float) -> void:
	# This autoload also handles quit while paused, so autosave needs its own pause gate.
	if get_tree().paused or _busy or _quitting or not _alive() or get_tree().current_scene != _world:
		return
	_autosave_elapsed += delta
	var due := _autosave_elapsed >= AUTOSAVE_PERIOD
	if due:
		_autosave_elapsed = fmod(_autosave_elapsed, AUTOSAVE_PERIOD)
	if _load_resave_remaining > 0.0:
		_load_resave_remaining -= delta
		if _load_resave_remaining <= 0.0:
			_load_resave_remaining = 0.0
			due = true
	if due:
		save_slot(active_slot)

func slot_path(slot: int = DEFAULT_SLOT) -> String:
	return "user://save_slot_%d.json" % slot if slot >= 0 else ""

func has_slot(slot: int = DEFAULT_SLOT) -> bool:
	return slot >= 0 and FileAccess.file_exists(slot_path(slot))

func inspect_slot(slot: int = DEFAULT_SLOT) -> Dictionary:
	if slot < 0:
		return {"error": ERR_INVALID_PARAMETER, "message": "存档槽号无效。"}
	var result := JsonStore.read_record(slot_path(slot))
	if result.error != OK:
		return result
	return _prepare_record(result.data)

func save_slot(slot: int = DEFAULT_SLOT) -> Error:
	if _busy or _quitting:
		return ERR_BUSY
	_busy = true
	var result := _write_slot(slot)
	if result == OK:
		slot_saved.emit(slot)
	_busy = false
	return result

func _write_slot(slot: int) -> Error:
	if slot < 0:
		last_message = "存档槽号无效。"
		return ERR_INVALID_PARAMETER
	if not WorldActionContext.is_live(_world) or not _world.is_world_ready \
			or get_tree().current_scene != _world:
		last_message = "当前没有可保存的游戏。"
		return ERR_UNCONFIGURED
	var world_record := _world.to_dict()
	if world_record.is_empty():
		last_message = _world.save_error
		return ERR_INVALID_DATA
	var record := {"version": VERSION, "config": GameConfig.to_dict(), "clock": TimeSystem.to_dict(),
		"weather": WeatherSystem.to_dict(), "stats": Stats.to_dict(), "world": world_record}
	var prepared := _prepare_record(record)
	if prepared.error != OK:
		last_message = prepared.message
		return prepared.error
	var result := JsonStore.write_record(slot_path(slot), prepared.data)
	last_message = "游戏已保存。" if result == OK else "存档写入失败（错误码 %d）。" % result
	if result == OK:
		active_slot = slot
	return result

func load_slot(slot: int = DEFAULT_SLOT) -> Error:
	if _busy or _quitting:
		return ERR_BUSY
	_busy = true
	var result := inspect_slot(slot)
	if result.error != OK:
		await _load_failure(result.message)
		_busy = false
		return result.error
	var record: Dictionary = result.data
	var previous := _globals()
	await _release_scene()
	get_tree().paused = false
	if not GameConfig.from_dict(record.config):
		_restore_globals(previous)
		await _load_failure("存档配置无法恢复。")
		_busy = false
		return ERR_INVALID_DATA
	var scene := load(WORLD_SCENE) as PackedScene
	var world := scene.instantiate() as GameWorld if scene != null else null
	if world == null or not world.from_dict(record.world):
		if world != null:
			world.free()
		_restore_globals(previous)
		await _load_failure("存档中的世界或玩家记录无效。")
		_busy = false
		return ERR_INVALID_DATA
	get_tree().root.add_child(world)
	get_tree().current_scene = world
	while WorldActionContext.is_live(world) and not world.is_world_prepared and not world.restore_failed:
		await get_tree().process_frame
	var restored := WorldActionContext.is_live(world) and world.is_world_prepared and not world.restore_failed
	if restored:
		restored = _restore_globals(record) and await world.finish_start()
	if not restored:
		var message := world.startup_error if is_instance_valid(world) else "载入期间游戏已关闭。"
		await _release_scene()
		_restore_globals(previous)
		await _load_failure(message if not message.is_empty() else "存档世界无法恢复。")
		_busy = false
		return ERR_INVALID_DATA
	active_slot = slot
	_bind_world(world)
	_load_resave_remaining = LOAD_RESAVE_DELAY
	last_message = "游戏已载入。"
	_busy = false
	return OK

func start_new_run(config: Dictionary, slot: int = DEFAULT_SLOT) -> Error:
	if _busy or _quitting:
		return ERR_BUSY
	if slot < 0 or not _valid_config(config):
		last_message = "开局配置无效。"
		return ERR_INVALID_PARAMETER
	if not GameConfig.is_mode_open(int(config.game_mode)):
		last_message = "所选模式尚未开放。"
		return ERR_UNAVAILABLE
	if not CharacterRoster.can_select(int(config.character_id)):
		last_message = "角色尚未解锁或所需玩法未开放。"
		return ERR_UNAVAILABLE
	_busy = true
	var requested := config.duplicate(true)
	var difficulty: int = GameConfig.MODE_PROFILES[int(requested.game_mode)].starting_difficulty()
	if difficulty >= 0:
		requested.difficulty = difficulty
	await _release_scene()
	get_tree().paused = false
	GameConfig.from_dict(requested)
	TimeSystem.reset_run()
	TimeSystem.initialize_level(GameConfig.level)
	WeatherSystem.reset_weather(hash([GameConfig.map_seed, "weather"]))
	Stats.reset()
	var scene := load(WORLD_SCENE) as PackedScene
	var world := scene.instantiate() as GameWorld if scene != null else null
	if world == null:
		await _load_failure("游戏场景无法创建。")
		_busy = false
		return ERR_CANT_CREATE
	world.deferred_start = true
	get_tree().root.add_child(world)
	get_tree().current_scene = world
	while WorldActionContext.is_live(world) and not world.is_world_prepared and not world.restore_failed:
		await get_tree().process_frame
	var started := WorldActionContext.is_live(world) and world.is_world_prepared and not world.restore_failed
	if started:
		WeatherSystem.reset_weather(hash([world.ground.world_seed, "weather"]))
		WeatherSystem.initialize_level(world.ground.level)
		started = world.player.start_character(GameConfig.character_id)
		if started:
			started = await world.finish_start()
	if not started:
		var message := world.startup_error if is_instance_valid(world) else "开局期间游戏已关闭。"
		await _load_failure(message if not message.is_empty() else "世界生成失败。")
		_busy = false
		return ERR_CANT_CREATE
	active_slot = slot
	_bind_world(world)
	var result := _write_slot(slot)
	if result == OK:
		slot_saved.emit(slot)
	elif WorldActionContext.is_live(world.player):
		world.player.message_requested.emit(last_message, &"warning")
	_busy = false
	return result

func delete_slot(slot: int = DEFAULT_SLOT) -> Error:
	if _busy or _quitting:
		return ERR_BUSY
	if slot < 0:
		return ERR_INVALID_PARAMETER
	if not has_slot(slot):
		return OK
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(slot_path(slot)))

func return_to_menu(save_before_exit := true) -> Error:
	if _busy or _quitting:
		return ERR_BUSY
	_busy = true
	if save_before_exit and _alive():
		var result := _write_slot(active_slot)
		if result != OK:
			_busy = false
			menu_transition_failed.emit(last_message)
			return result
	await _release_scene()
	var result := _show_menu("")
	_busy = false
	return result

func quit_game() -> Error:
	if _busy or _quitting:
		return ERR_BUSY
	_busy = true
	if _alive():
		var result := _write_slot(active_slot)
		if result != OK:
			_busy = false
			if WorldActionContext.is_live(_player):
				_player.message_requested.emit(last_message, &"warning")
			return result
	_quitting = true
	get_tree().quit()
	return OK

func _globals() -> Dictionary:
	return {"config": GameConfig.to_dict(), "clock": TimeSystem.to_dict(), "weather": WeatherSystem.to_dict(), "stats": Stats.to_dict()}

func _restore_globals(record: Dictionary) -> bool:
	return GameConfig.from_dict(record.config) and TimeSystem.from_dict(record.clock) \
		and WeatherSystem.from_dict(record.weather) and Stats.from_dict(record.stats)

func _valid_config(record: Dictionary) -> bool:
	var config: Node = CONFIG_SCRIPT.new()
	var valid: bool = config.from_dict(record)
	config.free()
	return valid

func _prepare_record(data: Dictionary) -> Dictionary:
	if not SaveRecord.json_value(data) or not SaveRecord.integer(data.get("version"), 0):
		return {"error": ERR_INVALID_DATA, "message": "存档格式无效。"}
	if int(data.version) != VERSION:
		if not MIGRATIONS.has(int(data.version)):
			return {"error": ERR_FILE_UNRECOGNIZED, "message": "存档版本不兼容，请开始新游戏。"}
		var migrated: Variant = MIGRATIONS[int(data.version)].call(data.duplicate(true))
		if not migrated is Dictionary or not SaveRecord.json_value(migrated) \
				or not SaveRecord.integer(migrated.get("version"), VERSION, VERSION):
			return {"error": ERR_INVALID_DATA, "message": "旧存档转换失败。"}
		data = migrated
	for key in ["config", "clock", "weather", "stats", "world"]:
		if not data.get(key) is Dictionary:
			return {"error": ERR_INVALID_DATA, "message": "存档缺少完整的 %s 记录。" % key}
	var clock := GameClock.new()
	var weather := GameWeather.new()
	var valid := _valid_config(data.config) and clock.from_dict(data.clock) and weather.from_dict(data.weather) \
		and RunStats.valid_record(data.stats)
	clock.free()
	weather.free()
	if not valid or not SaveRecord.integer_text(data.world.get("seed")) \
			or data.world.seed != data.config.map_seed or not SaveRecord.integer(data.world.get("level"), 0, 3) \
			or int(data.world.level) != int(data.config.level):
		return {"error": ERR_INVALID_DATA, "message": "存档配置、时钟、天气、统计或世界标识无效。"}
	var player: Variant = data.world.get("player")
	if not player is Dictionary or not player.get("status") is Dictionary \
			or not SaveRecord.integer(player.get("character_id"), CharacterProfile.WHITE_ID, CharacterProfile.LAST_ID) \
			or int(player.character_id) != int(data.config.character_id) \
			or not player.status.get("values") is Dictionary \
			or not SaveRecord.number(player.status.values.get("health"), 0.0, 100.0) \
			or float(player.status.values.health) <= 0.0:
		return {"error": ERR_INVALID_DATA, "message": "存档玩家无效或已经死亡。"}
	return {"error": OK, "message": "", "data": data.duplicate(true)}

func _bind_world(world: GameWorld) -> void:
	_bindings.clear()
	_player_bindings.clear()
	_world = world
	_player = null
	_autosave_elapsed = 0.0
	_load_resave_remaining = 0.0
	if WorldActionContext.is_live(world):
		_bindings.bind(world.tree_exiting, _on_world_exiting)
		_bindings.bind(world.player_bound, _bind_player)
		_bind_player(world.player)
	world_changed.emit(world)

func _on_world_exiting() -> void:
	_bind_world(null)

func _bind_player(player: Player) -> void:
	_player_bindings.clear()
	_player = player
	if WorldActionContext.is_live(player):
		_player_bindings.bind(player.died, _on_player_died)

func _observe_scene() -> void:
	if _busy or _quitting:
		return
	var world := get_tree().current_scene as GameWorld
	if not WorldActionContext.is_live(world) or world == _world:
		return
	if not world.is_world_ready:
		if not world.world_ready.is_connected(_observe_scene):
			world.world_ready.connect(_observe_scene, CONNECT_ONE_SHOT)
		return
	_bind_world(world)
	save_slot(active_slot)

func _on_player_died() -> void:
	if not _busy and GameConfig.game_mode != GameConfig.GameMode.CASUAL:
		var result := delete_slot(active_slot)
		if result != OK:
			last_message = "死亡存档无法删除（错误码 %d）。" % result

func _alive() -> bool:
	return WorldActionContext.is_live(_world) and WorldActionContext.is_live(_player) \
		and _world.is_world_ready and _player.status.health > 0.0

func _release_scene() -> void:
	var scene := get_tree().current_scene
	_bind_world(null)
	if is_instance_valid(scene):
		if scene is GameWorld and scene.is_node_ready():
			scene.bind_player(null)
		get_tree().current_scene = null
		if scene.get_parent() != null:
			scene.get_parent().remove_child(scene)
		scene.queue_free()
	await get_tree().process_frame

func _load_failure(message: String) -> void:
	await _release_scene()
	last_message = message
	load_failed.emit(message)
	_show_menu(message)

func _show_menu(message: String) -> Error:
	get_tree().paused = false
	menu_requested.emit(message)
	if not ResourceLoader.exists(MENU_SCENE, "PackedScene"):
		return ERR_FILE_NOT_FOUND
	var scene := load(MENU_SCENE) as PackedScene
	return get_tree().change_scene_to_packed(scene) if scene != null else ERR_CANT_OPEN
