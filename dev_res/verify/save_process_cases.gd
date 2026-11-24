extends Node

const Support = preload("res://dev_res/verify/verify_support.gd")
const OUTPUT := "res://dev_res/verify/out/save/"
const EXPECTED_PATH := OUTPUT + "process_save_expected.json"
const ACTUAL_PATH := OUTPUT + "process_save_actual.json"
var _failed := false
var _helpers: Node
var _log := Support.EngineLog.new()

func _check(value: bool, message: String) -> void:
	if not value:
		_failed = true
		print("FAIL " + message)

func _freeze(world: GameWorld) -> void:
	if WorldActionContext.is_live(world) and world.is_world_ready:
		_helpers._freeze_complete_world(world)

func run() -> void:
	CharacterRoster.bind_stats(null)
	OS.add_logger(_log)
	var args := Support.parse_args(OS.get_cmdline_user_args(), ["--operation", "--slot"])
	var operation: String = args.get("--operation", "")
	var slot_text: String = args.get("--slot", "")
	if args.has("error") or not slot_text.is_valid_int() or slot_text.to_int() < 0 \
			or not operation in ["create_quit", "create_close", "create_service_close", "restore", "restore_service", "dead", "absent"]:
		print("FAIL required a supported save operation and --slot nonnegative integer")
		get_tree().quit(1)
		return
	var slot := slot_text.to_int()
	_helpers = load("res://dev_res/verify/gameplay_save.gd").new()
	get_tree().root.add_child(_helpers)
	SaveSystem.world_changed.connect(_freeze)
	TimeSystem.set_physics_process(false)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	if operation == "absent":
		_check(not SaveSystem.has_slot(slot), "prior dead-process quit did not recreate the deleted slot")
	elif operation.begins_with("create"):
		await _create(slot, operation == "create_service_close")
	else:
		await _restore(slot, operation == "dead", operation == "restore_service")
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING:
			_check(false, "ENGINE " + event.message)
	_failed = _failed or _helpers._failed
	_helpers.free()
	SaveSystem.world_changed.disconnect(_freeze)
	OS.remove_logger(_log)
	if _failed:
		print("PROCESS_SAVE operation=%s RESULT=FAIL" % operation)
		get_tree().quit(1)
		return
	print("PROCESS_SAVE operation=%s RESULT=PASS" % operation)
	if operation in ["create_close", "create_service_close"]:
		SaveSystem.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		_check(SaveSystem._quitting, "close notification successfully schedules the program exit")
	else:
		_check(SaveSystem.quit_game() == OK, "quit handler successfully completes")
	if _failed: get_tree().quit(1)

func _create(slot: int, service_lighting := false) -> void:
	var config := {"difficulty": GameConfig.Difficulty.REGULAR, "game_mode": GameConfig.GameMode.NORMAL,
		"map_seed": "1", "level": 3, "density": GameConfig.SurvivalDensity.LATE, "character_id": CharacterProfile.WHITE_ID}
	_check(await SaveSystem.start_new_run(config, slot) == OK, "start real new game")
	var world := get_tree().current_scene as GameWorld
	if world == null:
		_check(false, "active world is missing")
		return
	_check(world.player.inventory.replace_data(_helpers._nested_inventory()), "equip recursive inventory and all independent portions")
	world.player.weapon_hands.set_held(PlayerInventory.EquipmentType.MAIN_WEAPON)
	world.player.status.health = 64.25
	world.player.status.thirst = 29.5
	_check(world.player.progression.from_dict({"experience": 816, "learned": ["runner", "metabolism", "eye", "farmer"],
		"bought_count": 2, "passive_elapsed": 9.5, "energy_remaining": 4.25, "notification_shown": true}), "active progression and drink boost")
	TimeSystem.reset_run(1439, 7)
	TimeSystem.advance(1.625)
	WeatherSystem.set_weather(true, GameWeather.Precipitation.RAIN)
	_check(Stats.from_dict(load("res://dev_res/verify/gameplay_stats.gd")._record()), "complete nondefault statistics enter the quit-save aggregate")
	if service_lighting:
		var fire := load("res://deploy/campfire.tscn").instantiate() as Campfire
		world.entities.add_child(fire)
		fire.global_position = world.player.global_position
		fire.set_physics_process(false)
		var material := world.loot_service.spawn_item_at(world.player.global_position, CampfireProvider.MATCHES.id,
			world.player, null, false)
		_check(material != null and material.source == WorldItem.Source.SERVICE, "loot service provides genuine refreshed matches")
		if material == null: return
		material.global_position = world.player.global_position
		material.instance.number = 3
		await _helpers._frames(3)
		var service := world.player.inventory.item_actions
		var provider := service._find_provider(&"campfire_lighting") as CampfireProvider
		provider.execute(material.instance, service.create_context(world.inventory_ui), [fire])
		_check(world.player.status.action_runner.active, "begin real lighting before closing the program")
		world.player.status.tick(1.0)
		_check(world.player.status.item_use_remaining == 2.0 and material.instance.number == 3 and fire.burn_remaining == 0.0,
			"close while two seconds remain with all three matches unspent")
		world.player.status.health = 64.25
		world.player.status.thirst = 29.5
	var expected := SaveSystem._globals()
	expected["version"] = SaveSystem.VERSION
	expected["world"] = world.to_dict()
	_check(not expected.world.is_empty() and JsonStore.write_record(EXPECTED_PATH, expected) == OK, "record an independent expected aggregate before quit")
	if service_lighting:
		_check(expected.world.get("dropped", {}).get("action_items", []).size() == 1,
			"close saves only the necessary refreshed material as an action subrecord")
	_check(SaveSystem.inspect_slot(slot).data != expected, "live changes have not already been saved by the initial automatic save")

func _restore(slot: int, dead: bool, service_lighting := false) -> void:
	var expected := JsonStore.read_record(EXPECTED_PATH)
	_check(expected.error == OK, "independent prior-process expected aggregate exists")
	var before := FileAccess.get_file_as_bytes(SaveSystem.slot_path(slot))
	_check(await SaveSystem.load_slot(slot) == OK, "restart restores file written by the prior process quit handler")
	var world := get_tree().current_scene as GameWorld
	if world == null:
		_check(false, "restored active world is missing")
		return
	_helpers._assert_nested_inventory(world.player.inventory.data)
	var actual := SaveSystem._globals()
	actual["version"] = SaveSystem.VERSION
	actual["world"] = world.to_dict()
	_check(JsonStore.write_record(ACTUAL_PATH, actual) == OK, "encode the restored aggregate with exact numeric precision")
	var decoded := JsonStore.read_record(ACTUAL_PATH)
	_check(decoded.error == OK and decoded.data == expected.data \
		and FileAccess.get_file_as_bytes(ACTUAL_PATH) == FileAccess.get_file_as_bytes(EXPECTED_PATH),
		"every aggregate field and exact file byte survives a process restart")
	_check(world.player.status.health == 64.25 and world.player.status.thirst == 29.5 \
		and world.player.movement_speed() == 135.0, "independently expected player values survive a process restart")
	_check(Stats.to_dict() == load("res://dev_res/verify/gameplay_stats.gd")._record() \
		and Stats.count("zeds_killed") == 17 and Stats.count("zeds_killed_fist") == 11 \
		and Stats.count("bleeding_stopped") == 6 and Stats.to_dict().karma == 42,
		"independent counters, karma and every statistics field survive a process restart")
	print("PROCESS_STATS zombies=%d fists=%d bandages=%d karma=%d" % [Stats.count("zeds_killed"),
		Stats.count("zeds_killed_fist"), Stats.count("bleeding_stopped"), Stats.to_dict().karma])
	print("PROCESS_PLAYER health=%.4f thirst=%.4f speed=%.4f" % [world.player.status.health, world.player.status.thirst, world.player.movement_speed()])
	_check(FileAccess.get_file_as_bytes(SaveSystem.slot_path(slot)) == before, "continue does not rewrite the saved file")
	if service_lighting:
		var action: Dictionary = world.player.status.to_dict().action
		_check(action.get("kind") == "campfire_lighting" and action.get("remaining") == 2.0,
			"prior process close preserves lighting and its independent two-second remainder")
		if action.get("kind") != "campfire_lighting": return
		var material := world.dropped_items.node_for(action.sources.item.persistent_id)
		var fire := world.world_actions.target_for(action.target, world) as Campfire
		_check(material != null and material.source == WorldItem.Source.SERVICE and fire != null,
			"new process binds exact service material and stable runtime fireplace")
		if material == null or fire == null: return
		world.player.status.tick(1.999)
		_check(material.instance.number == 3 and fire.burn_remaining == 0.0, "restored lighting spends nothing before its deadline")
		world.player.status.tick(0.0011)
		world.player.status.tick(1.0)
		_check(material.instance.number == 2 and fire.burn_remaining == 180.0 and not world.player.status.action_runner.active,
			"lighting finishes once with two matches and the independent one-hundred-eighty-second fire duration")
		_check(not world.to_dict().dropped.has("action_items") and FileAccess.get_file_as_bytes(SaveSystem.slot_path(slot)) == before,
			"finished action material is excluded from the next snapshot without rewriting the prior file")
		print("PROCESS_LIGHTING remaining_before=2 matches_after=2 burn_after=180 completed_once=true")
	if dead:
		world.player.status.health = 0.0
		world.player.died.emit()
		_check(not SaveSystem.has_slot(slot), "death removes the prior-process slot before quitting")
