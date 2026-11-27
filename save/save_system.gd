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
const LAST_LEVEL := 3
const LEVEL_TIME_BONUS_MINUTES := 90
const LEVEL_STATUS_COST := 10.0

var display_message := InterfaceMessage.new("")
var last_message: String:
	get:
		return display_message.source_text()
	set(value):
		display_message = InterfaceMessage.new(value)
var active_slot := DEFAULT_SLOT
var _world: GameWorld
var _player: Player
var _bindings := SignalBindings.new()
var _player_bindings := SignalBindings.new()
var _busy := false
var _quitting := false
var _autosave_elapsed := 0.0
var _load_resave_remaining := 0.0
var _transition_layer: CanvasLayer
var _transition: LevelTransition

func change_level(boat: IslandBoat, actor: Player = null) -> Error:
	if actor == null:
		actor = _player
	if _busy or _quitting or not _alive() or not WorldActionContext.is_live(boat) \
			or boat != _world.island_boat or not boat.repaired \
			or GameConfig.game_mode != GameConfig.GameMode.NORMAL or GameConfig.level >= LAST_LEVEL \
			or not _world.level_change_controller.can_depart(boat, actor):
		return ERR_UNAVAILABLE
	_busy = true
	var old_world := _world
	var old_process_mode := old_world.process_mode
	var old_input_enabled := actor.input_enabled
	var next_level := GameConfig.level + 1
	var old_globals := _globals()
	var player_record := actor.to_dict()
	for key in ["health", "hunger", "thirst", "temperature"]:
		player_record.status.values[key] = int(float(player_record.status.values[key]))
	player_record.status.values.bleed_remaining = SurvivalStats.NO_BLEED_TIMEOUT if player_record.status.values.is_bleeding else 0.0
	player_record.status.vitamin_remaining = 0.0
	player_record.status.vitamin_elapsed = 0.0
	player_record.progression.energy_remaining = 0.0
	player_record.status.values.hunger = maxf(0.0, float(player_record.status.values.hunger) - LEVEL_STATUS_COST)
	player_record.status.values.thirst = maxf(0.0, float(player_record.status.values.thirst) - LEVEL_STATUS_COST)
	var next_seed := hash([GameConfig.map_seed, "level", next_level])
	var next_config := GameConfig.to_dict()
	next_config.level = next_level
	next_config.map_seed = str(next_seed)
	if not GameConfig.from_dict(next_config):
		_busy = false
		return ERR_INVALID_DATA
	actor.set_input_enabled(false)
	old_world.process_mode = Node.PROCESS_MODE_DISABLED
	_show_level_transition("Generating world…")
	await _transition.play_entry()
	TimeSystem.advance_game_minutes(LEVEL_TIME_BONUS_MINUTES)
	TimeSystem.initialize_level(next_level)
	WeatherSystem.reset_weather(hash([next_seed, "weather"]))
	WeatherSystem.initialize_level(next_level)
	var scene := load(WORLD_SCENE) as PackedScene
	var next_world := scene.instantiate() as GameWorld if scene != null else null
	if next_world == null:
		_restore_globals(old_globals)
		_restore_old_world(old_world, old_process_mode, old_input_enabled)
		_hide_level_transition()
		_busy = false
		return ERR_CANT_CREATE
	next_world.deferred_start = true
	if not next_world.set_pending_player_record(player_record):
		next_world.free()
		_restore_globals(old_globals)
		_restore_old_world(old_world, old_process_mode, old_input_enabled)
		_hide_level_transition()
		_busy = false
		return ERR_INVALID_DATA
	get_tree().root.add_child(next_world)
	get_tree().current_scene = next_world
	while WorldActionContext.is_live(next_world) and not next_world.is_world_prepared and not next_world.restore_failed:
		await get_tree().process_frame
	var started := WorldActionContext.is_live(next_world) and next_world.is_world_prepared and not next_world.restore_failed
	if started:
		next_world.arrival_started.connect(_hide_level_transition, CONNECT_ONE_SHOT)
		started = await next_world.finish_start()
	var ended_run := started and next_world.player.status.health <= 0.0
	var result := ERR_CANT_CREATE
	if ended_run:
		result = DirAccess.remove_absolute(ProjectSettings.globalize_path(slot_path(active_slot))) if has_slot(active_slot) else OK
		if result != OK:
			display_message = InterfaceMessage.new("Could not delete the ended run (error %s).", [result])
	elif started:
		result = _write_slot(active_slot, next_world)
	if result != OK:
		if WorldActionContext.is_live(next_world):
			next_world.process_mode = Node.PROCESS_MODE_DISABLED
			next_world.queue_free()
		_restore_globals(old_globals)
		_restore_old_world(old_world, old_process_mode, old_input_enabled)
		_hide_level_transition()
		_busy = false
		return result
	_bind_world(next_world)
	if WorldActionContext.is_live(old_world):
		old_world.queue_free()
	_hide_level_transition()
	if ended_run:
		_busy = false
		next_world.player.set_input_enabled(false)
		next_world.player.died.emit()
	else:
		slot_saved.emit(active_slot)
		_busy = false
	return result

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
		return {"error": ERR_INVALID_PARAMETER, "message": "Invalid save slot."}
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

func _write_slot(slot: int, world: GameWorld = null) -> Error:
	if world == null:
		world = _world
	if slot < 0:
		last_message = "Invalid save slot."
		return ERR_INVALID_PARAMETER
	if not WorldActionContext.is_live(world) or not world.is_world_ready \
			or get_tree().current_scene != world:
		last_message = "There is no active game to save."
		return ERR_UNCONFIGURED
	var world_record := world.to_dict()
	if world_record.is_empty():
		last_message = world.save_error
		return ERR_INVALID_DATA
	var record := {"version": VERSION, "config": GameConfig.to_dict(), "clock": TimeSystem.to_dict(),
		"weather": WeatherSystem.to_dict(), "stats": Stats.to_dict(), "world": world_record}
	var prepared := _prepare_record(record)
	if prepared.error != OK:
		display_message = prepared.get("display_message", InterfaceMessage.new(prepared.message))
		return prepared.error
	var result := JsonStore.write_record(slot_path(slot), prepared.data)
	display_message = InterfaceMessage.new("Game saved.") if result == OK else InterfaceMessage.new("Could not write the save (error %s).", [result])
	if result == OK:
		active_slot = slot
	return result

func load_slot(slot: int = DEFAULT_SLOT) -> Error:
	if _busy or _quitting:
		return ERR_BUSY
	_busy = true
	var result := inspect_slot(slot)
	if result.error != OK:
		await _load_failure(result.message, result.get("display_message"))
		_busy = false
		return result.error
	var record: Dictionary = result.data
	var previous := _globals()
	await _release_scene()
	get_tree().paused = false
	if not GameConfig.from_dict(record.config):
		_restore_globals(previous)
		await _load_failure("The saved configuration could not be restored.")
		_busy = false
		return ERR_INVALID_DATA
	var scene := load(WORLD_SCENE) as PackedScene
	var world := scene.instantiate() as GameWorld if scene != null else null
	if world == null or not world.from_dict(record.world):
		if world != null:
			world.free()
		_restore_globals(previous)
		await _load_failure("The saved world or player is invalid.")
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
		var message := world.startup_error if is_instance_valid(world) else "The game was closed while loading."
		await _release_scene()
		_restore_globals(previous)
		await _load_failure(message if not message.is_empty() else "The saved world could not be restored.")
		_busy = false
		return ERR_INVALID_DATA
	active_slot = slot
	_bind_world(world)
	_load_resave_remaining = LOAD_RESAVE_DELAY
	last_message = "Game loaded."
	_busy = false
	return OK

func start_new_run(config: Dictionary, slot: int = DEFAULT_SLOT) -> Error:
	if _busy or _quitting:
		return ERR_BUSY
	if slot < 0 or not _valid_config(config):
		last_message = "The new game configuration is invalid."
		return ERR_INVALID_PARAMETER
	if not GameConfig.is_mode_open(int(config.game_mode)):
		last_message = "The selected mode is unavailable."
		return ERR_UNAVAILABLE
	if not CharacterRoster.can_select(int(config.character_id)):
		last_message = "The character is locked or requires unavailable features."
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
		await _load_failure("The game scene could not be created.")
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
		var message := world.startup_error if is_instance_valid(world) else "The game was closed while starting."
		await _load_failure(message if not message.is_empty() else "World generation failed.")
		_busy = false
		return ERR_CANT_CREATE
	active_slot = slot
	_bind_world(world)
	var result := _write_slot(slot)
	if result == OK:
		slot_saved.emit(slot)
	elif WorldActionContext.is_live(world.player):
		world.player.show_message(display_message.source, &"warning", display_message.arguments)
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
				_player.show_message(display_message.source, &"warning", display_message.arguments)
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
		return {"error": ERR_INVALID_DATA, "message": "The save format is invalid."}
	if int(data.version) != VERSION:
		if not MIGRATIONS.has(int(data.version)):
			return {"error": ERR_FILE_UNRECOGNIZED, "message": "This save version is incompatible. Please start a new game."}
		var migrated: Variant = MIGRATIONS[int(data.version)].call(data.duplicate(true))
		if not migrated is Dictionary or not SaveRecord.json_value(migrated) \
				or not SaveRecord.integer(migrated.get("version"), VERSION, VERSION):
			return {"error": ERR_INVALID_DATA, "message": "The old save could not be converted."}
		data = migrated
	for key in ["config", "clock", "weather", "stats", "world"]:
		if not data.get(key) is Dictionary:
			return {"error": ERR_INVALID_DATA, "message": "The save is missing a complete %s record." % key,
				"display_message": InterfaceMessage.new("The save is missing a complete %s record.", [key])}
	var clock := GameClock.new()
	var weather := GameWeather.new()
	var valid := _valid_config(data.config) and clock.from_dict(data.clock) and weather.from_dict(data.weather) \
		and RunStats.valid_record(data.stats)
	clock.free()
	weather.free()
	if not valid or not SaveRecord.integer_text(data.world.get("seed")) \
			or data.world.seed != data.config.map_seed or not SaveRecord.integer(data.world.get("level"), 0, LAST_LEVEL) \
			or int(data.world.level) != int(data.config.level):
		return {"error": ERR_INVALID_DATA, "message": "The saved configuration, clock, weather, statistics or world identity is invalid."}
	var player: Variant = data.world.get("player")
	if not player is Dictionary or not player.get("status") is Dictionary \
			or not SaveRecord.integer(player.get("character_id"), CharacterProfile.WHITE_ID, CharacterProfile.LAST_ID) \
			or int(player.character_id) != int(data.config.character_id) \
			or not player.status.get("values") is Dictionary \
			or not SaveRecord.number(player.status.values.get("health"), 0.0, 100.0) \
			or float(player.status.values.health) <= 0.0:
		return {"error": ERR_INVALID_DATA, "message": "The saved player is invalid or already dead."}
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
			display_message = InterfaceMessage.new("Could not delete the ended run (error %s).", [result])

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

func _load_failure(message: String, text: InterfaceMessage = null) -> void:
	_hide_level_transition()
	await _release_scene()
	display_message = text if text != null else InterfaceMessage.new(message)
	load_failed.emit(message)
	_show_menu(message)

func _show_menu(message: String) -> Error:
	get_tree().paused = false
	menu_requested.emit(message)
	if not ResourceLoader.exists(MENU_SCENE, "PackedScene"):
		return ERR_FILE_NOT_FOUND
	var scene := load(MENU_SCENE) as PackedScene
	return get_tree().change_scene_to_packed(scene) if scene != null else ERR_CANT_OPEN

func _show_level_transition(text: String) -> void:
	if WorldActionContext.is_live(_transition):
		_transition.set_message(text)
		_transition.show()
		return
	_transition_layer = CanvasLayer.new()
	_transition_layer.name = &"WorldTransitionLayer"
	_transition_layer.layer = 100
	_transition_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.add_child(_transition_layer)
	_transition = preload("res://gui/level_transition.tscn").instantiate() as LevelTransition
	_transition_layer.add_child(_transition)
	_transition.set_message(text)

func _hide_level_transition() -> void:
	if WorldActionContext.is_live(_transition):
		_transition.hide()
	if WorldActionContext.is_live(_transition_layer):
		_transition_layer.queue_free()
	_transition = null
	_transition_layer = null

func _restore_old_world(old_world: GameWorld, previous_mode: Node.ProcessMode, input_enabled: bool) -> void:
	if not WorldActionContext.is_live(old_world):
		return
	old_world.process_mode = previous_mode
	if WorldActionContext.is_live(old_world.player):
		old_world.player.set_input_enabled(input_enabled)
	get_tree().current_scene = old_world
