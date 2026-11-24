extends Node

const TEST_SLOT := 17001
const OUTPUT := "res://dev_res/verify/out/save/"
# Deliberately nonexistent project item id; no corresponding item name exists.
const INVALID_PROJECT_ITEM_ID := 999999
var _suite: Node

func register(suite: Node, entries: Dictionary) -> void:
	_suite = suite
	entries["save_slot_all_sections_and_nested_items_two_round_trips"] = _round_trips
	entries["save_slot_missing_corrupt_versions_and_global_records"] = _file_rejection
	entries["save_slot_invalid_world_discards_temporary_scene"] = _world_rejection
	entries["save_slot_invalid_parameters_and_notification_reentry"] = _reentry
	entries["save_slot_dead_player_deletes_file_and_cannot_save"] = _death
	entries["save_slot_restored_clock_and_weather_cross_boundaries_once"] = _boundaries
	entries["save_slot_service_lighting_paused_exit_and_material_continuation"] = _service_lighting
	entries["save_slot_periodic_and_post_load_autosave_schedule"] = _autosave_schedule
	entries["save_slot_deferred_world_switch_restores_player_before_first_save"] = _deferred_world_switch

## Live-run autosave period and post-load re-save delay, in seconds.
const ORIGINAL_AUTOSAVE_PERIOD := 90.0
const ORIGINAL_LOAD_RESAVE_DELAY := 2.0

func _deferred_world_switch() -> void:
	var old_world := await _begin()
	if old_world == null: return
	_check(old_world.player.inventory.replace_data(_suite._nested_inventory()), "outgoing player carries nested equipment into the next world")
	_check(old_world.player.progression.grant_perk(&"runner"), "outgoing player has a learned perk")
	var status := old_world.player.status.to_dict()
	status.values.health = 61.5
	_check(old_world.player.status.from_dict(status), "outgoing player has independently injured health")
	var player_record := old_world.player.to_dict()
	_check(SaveSystem.save_slot(TEST_SLOT) == OK, "outgoing player is saved before the world switch")
	var previous_bytes := FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT))
	var previous_player: Dictionary = SaveSystem.inspect_slot(TEST_SLOT).get("data", {}).get("world", {}).get("player", {})
	var saves := []
	var worlds := []
	var on_save := func(slot: int): saves.append(slot)
	var on_world := func(world: GameWorld): worlds.append(world)
	SaveSystem.slot_saved.connect(on_save)
	SaveSystem.world_changed.connect(on_world)
	var next_config := GameConfig.to_dict()
	next_config.map_seed = "2"
	next_config.level = 2
	_check(GameConfig.from_dict(next_config), "next world configuration is installed before scene replacement")
	var next_world := load("res://world.tscn").instantiate() as GameWorld
	next_world.deferred_start = true
	var changed := get_tree().change_scene_to_node(next_world)
	_check(changed == OK, "tree accepts the deferred next world")
	_check(SaveSystem.get("_world") == null and SaveSystem.get("_player") == null and worlds == [null],
		"outgoing world and player are unbound synchronously when the scene leaves the tree")
	if changed == OK:
		await get_tree().scene_changed
		for frame in range(120):
			if next_world.is_world_prepared or next_world.restore_failed: break
			await _suite._frames(1)
		_check(not is_instance_valid(old_world), "scene replacement frees the outgoing world")
		_check(next_world.is_world_prepared and not next_world.is_world_ready and not next_world.restore_failed,
			"deferred next world prepares without publishing readiness")
		_check(saves.is_empty() and FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT)) == previous_bytes,
			"outgoing slot bytes remain intact while the next world is prepared")
		if next_world.is_world_prepared and not next_world.restore_failed:
			player_record.position = [next_world.player.global_position.x, next_world.player.global_position.y]
			_check(next_world.player.from_dict(player_record), "player aggregate is restored before finishing the next world")
			_check(saves.is_empty() and FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT)) == previous_bytes,
				"restoring the player does not write a partial next-world slot")
			_check(await next_world.finish_start(), "restored next world finishes startup")
			var inspected := SaveSystem.inspect_slot(TEST_SLOT)
			_check(saves == [TEST_SLOT] and worlds == [null, next_world] and SaveSystem.get("_world") == next_world,
				"completed next world binds once and makes its first automatic save")
			_check(inspected.error == OK and inspected.data.world.level == 2 and inspected.data.world.seed == "2"
					and inspected.data.world.player.inventory == previous_player.get("inventory")
					and inspected.data.world.player.progression == previous_player.get("progression")
					and inspected.data.world.player.progression.learned.has("runner")
					and inspected.data.world.player.status.values.health == 61.5,
				"first next-world slot contains carried equipment, learned perks and injured health")
	else:
		next_world.free()
	SaveSystem.slot_saved.disconnect(on_save)
	SaveSystem.world_changed.disconnect(on_world)
	await _end()

func _autosave_schedule() -> void:
	var processing_before := SaveSystem.is_processing()
	SaveSystem.set_process(false)
	for mode in [GameConfig.GameMode.NORMAL, GameConfig.GameMode.GUNNER_ZEDS,
			GameConfig.GameMode.MORE_ZEDS, GameConfig.GameMode.WILDLIFE,
			GameConfig.GameMode.STALKER, GameConfig.GameMode.CASUAL]:
		await _autosave_mode_schedule(mode)
	await _autosave_frame_schedule()
	await _autosave_frame_schedule(1.0)
	SaveSystem.set_process(processing_before)

func _step_autosave(seconds: float) -> void:
	if SaveSystem.has_method("_process"):
		SaveSystem.call("_process", seconds)

func _autosave_mode_schedule(mode: int) -> void:
	var world := await _begin(mode)
	if world == null: return
	var saves := []
	var listener := func(slot: int) -> void:
		saves.append(slot)
		_step_autosave(ORIGINAL_AUTOSAVE_PERIOD * 2.0)
		_check(SaveSystem.save_slot(slot) == ERR_BUSY and SaveSystem.delete_slot(slot) == ERR_BUSY,
			"storage notification rejects nested slot transactions")
	SaveSystem.slot_saved.connect(listener)
	_step_autosave(ORIGINAL_AUTOSAVE_PERIOD - 0.5)
	_check(saves.is_empty(), "no autosave before the ninety second period")
	var before := FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT))
	_check(world.player.progression.add_xp(42), "live player earns the progress marker before autosave")
	TimeSystem.advance(ORIGINAL_AUTOSAVE_PERIOD)
	_step_autosave(0.5)
	_check(saves == [TEST_SLOT], "live run autosaves once when the ninety second period elapses")
	_check(FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT)) != before, "periodic autosave rewrites the slot with current progress")
	var record := SaveSystem.inspect_slot(TEST_SLOT)
	_check(record.error == OK and record.data.world.player.progression.experience == 58
		and record.data.clock.survival_seconds == ORIGINAL_AUTOSAVE_PERIOD,
		"periodic slot contains independently expected experience and survival time in every playable mode")
	get_tree().paused = true
	_step_autosave(ORIGINAL_AUTOSAVE_PERIOD * 2.0)
	get_tree().paused = false
	_check(saves.size() == 1, "paused run does not autosave")
	_step_autosave(ORIGINAL_AUTOSAVE_PERIOD - 0.5)
	_check(saves.size() == 1, "pause and busy notifications preserve the next periodic remainder")
	_step_autosave(0.5)
	_check(saves.size() == 2, "second periodic save occurs at its original boundary")
	saves.clear()
	_check(await SaveSystem.load_slot(TEST_SLOT) == OK, "continue the autosaved slot")
	world = get_tree().current_scene as GameWorld
	saves.clear()
	before = FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT))
	TimeSystem.reset_run(0)
	TimeSystem.advance(3.0)
	_step_autosave(ORIGINAL_LOAD_RESAVE_DELAY - 0.5)
	_check(saves.is_empty(), "restored run waits two seconds before re-saving")
	_check(FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT)) == before,
		"loading and the pre-deadline interval preserve the slot bytes")
	get_tree().paused = true
	_step_autosave(ORIGINAL_AUTOSAVE_PERIOD * 2.0)
	get_tree().paused = false
	_step_autosave(0.5)
	_check(saves == [TEST_SLOT], "restored run re-saves once two seconds after loading")
	_check(TimeSystem.is_night() and FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT)) != before,
		"nighttime post-load re-save writes updated clock bytes after pause preserves its remainder")
	_step_autosave(ORIGINAL_LOAD_RESAVE_DELAY * 3.0)
	_check(saves.size() == 1, "post-load re-save happens only once")
	before = FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT))
	world.player.take_damage(DamageInfo.new(200.0, DamageInfo.Source.ACID))
	await _suite._frames(2)
	get_tree().paused = false
	_step_autosave(ORIGINAL_AUTOSAVE_PERIOD * 2.0)
	_check(world.player.status.health <= 0.0 and saves.size() == 1,
		"actual lethal damage prevents autosave during both ordinary and casual death")
	if mode == GameConfig.GameMode.CASUAL:
		_check(world.casual_respawn_controller.respawning and SaveSystem.has_slot(TEST_SLOT)
			and FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT)) == before,
			"casual death waiting preserves the complete last alive slot")
		_check(await SaveSystem.load_slot(TEST_SLOT) == OK, "continue the last alive slot during casual death waiting")
		world = get_tree().current_scene as GameWorld
		_check(world.player.status.health == 100.0 and world.player.progression.experience == 58,
			"casual continue restores the independently expected last alive progress marker")
	else:
		_check(not SaveSystem.has_slot(TEST_SLOT), "ordinary death removes the slot and autosave does not recreate it")
	SaveSystem.slot_saved.disconnect(listener)
	await _end()

func _pump_simulation(seconds: float) -> void:
	var elapsed := 0.0
	while elapsed < seconds:
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	await get_tree().process_frame

func _autosave_frame_schedule(clock_delay := 0.0) -> void:
	var world := await _begin(GameConfig.GameMode.CASUAL)
	if world == null: return
	var scale_before := Engine.time_scale
	var saves := []
	var saved_clocks: Array[float] = []
	var listener := func(slot: int):
		saves.append(slot)
		saved_clocks.append(TimeSystem.survival_seconds)
	SaveSystem.slot_saved.connect(listener)
	_check(world.player.progression.add_xp(42), "real frame run earns its independent experience marker")
	var before := FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT))
	SaveSystem.set_process(true)
	Engine.time_scale = 12.0
	if clock_delay > 0.0:
		await _pump_simulation(clock_delay)
	TimeSystem.set_physics_process(true)
	await _pump_simulation(92.0 - clock_delay)
	var record := SaveSystem.inspect_slot(TEST_SLOT)
	_check(saves == [TEST_SLOT] and FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT)) != before,
		"real process frames automatically save the active casual world")
	# Autosave uses idle delta while the survival clock advances on physics ticks.
	_check(record.error == OK and saved_clocks.size() == 1 and saved_clocks[0] > 0.0
		and record.data.clock.survival_seconds == saved_clocks[0]
		and record.data.world.player.progression.experience == 58,
		"real periodic file preserves the last alive time and experience")
	before = FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT))
	var alive_clock := TimeSystem.survival_seconds
	get_tree().paused = true
	await _pump_simulation(ORIGINAL_AUTOSAVE_PERIOD * 2.0)
	_check(saves.size() == 1 and TimeSystem.survival_seconds == alive_clock,
		"real paused frames leave simulation time and periodic save count unchanged")
	get_tree().paused = false
	world.player.take_damage(DamageInfo.new(200.0, DamageInfo.Source.ACID))
	await _suite._frames(2)
	await _pump_simulation(2.0)
	_check(world.player.status.health <= 0.0 and world.casual_respawn_controller.respawning
		and saves.size() == 1 and FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT)) == before,
		"real casual death waiting frames preserve the last alive file")
	SaveSystem.set_process(false)
	TimeSystem.set_physics_process(false)
	Engine.time_scale = scale_before
	saves.clear()
	saved_clocks.clear()
	_check(await SaveSystem.load_slot(TEST_SLOT) == OK, "real frame casual death can continue its alive snapshot")
	world = get_tree().current_scene as GameWorld
	_check(world.player.status.health == 100.0 and world.player.progression.experience == 58,
		"real frame continue retains the earned experience instead of the opening snapshot")
	SaveSystem.set_process(true)
	TimeSystem.set_physics_process(true)
	Engine.time_scale = 12.0
	await _pump_simulation(ORIGINAL_LOAD_RESAVE_DELAY + 0.5)
	_check(saves == [TEST_SLOT] and FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT)) != before,
		"real process frames re-save the restored file after two seconds")
	await _pump_simulation(ORIGINAL_LOAD_RESAVE_DELAY * 2.0)
	_check(saves.size() == 1, "real post-load frames do not repeat the one-shot save")
	SaveSystem.set_process(false)
	TimeSystem.set_physics_process(false)
	Engine.time_scale = scale_before
	SaveSystem.slot_saved.disconnect(listener)
	await _end()

func _service_lighting() -> void:
	var world := await _begin()
	if world == null: return
	var fire := preload("res://deploy/campfire.tscn").instantiate() as Campfire
	world.entities.add_child(fire)
	fire.global_position = world.player.global_position
	fire.set_physics_process(false)
	var matches := ItemCreator.create_from_resource(CampfireProvider.MATCHES) as NumberItem
	matches.number = 3
	var material := WorldItem.create(matches)
	world.entities.add_child(material)
	material.global_position = world.player.global_position
	var unused := WorldItem.create(ItemCreator.create_from_resource(CampfireProvider.MATCHES))
	world.entities.add_child(unused)
	unused.global_position = world.player.global_position
	await _suite._frames(3)
	var actions := world.player.inventory.item_actions
	var provider := actions._find_provider(&"campfire_lighting") as CampfireProvider
	provider.execute(matches, actions.create_context(world.inventory_ui), [fire])
	_check(world.player.status.action_runner.active and material.source == WorldItem.Source.SERVICE,
		"real lighting starts with a service material and an unrelated service stack")
	world.player.status.tick(1.0)
	var prior_bytes := FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT))
	_check(world.run_menu.open_pause(), "pause during lighting without completing the action")
	var result := SaveSystem.save_slot(TEST_SLOT)
	_check(result == OK, "paused manual save accepts the active service material")
	if result != OK:
		_check(FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT)) == prior_bytes, "failed snapshot preserves the previous file")
		await _end()
		return
	var expected: Dictionary = SaveSystem.inspect_slot(TEST_SLOT).data
	var action: Dictionary = expected.world.player.status.action
	_check(expected.world.dropped.items.is_empty() and expected.world.dropped.action_items.size() == 1,
		"only the referenced service stack enters the action subrecord")
	var bytes := FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT))
	result = await SaveSystem.return_to_menu(true)
	await _suite._frames(2)
	_check(result == OK and get_tree().current_scene is MainMenu,
		"paused save and return completes while lighting still has two seconds left")
	for round_index in range(2):
		_check(await SaveSystem.load_slot(TEST_SLOT) == OK, "continue the actual saved action through scene replacement")
		world = get_tree().current_scene as GameWorld
		if world == null: break
		actions = world.player.inventory.item_actions
		matches = actions.resolve_item_source(action.sources.item) as NumberItem
		fire = world.world_actions.target_for(action.target, world) as Campfire
		_check(matches != null and matches.number == 3 and world.player.status.item_use_remaining == 2.0,
			"two file restores retain the same stack quantity and exact remaining lighting time")
		_check(SaveSystem.save_slot(TEST_SLOT) == OK and SaveSystem.inspect_slot(TEST_SLOT).data == expected
			and FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT)) == bytes,
			"action material and every world field remain byte identical through both restores")
	if world != null and matches != null and fire != null:
		fire.set_physics_process(false)
		world.player.status.tick(1.999)
		_check(matches.number == 3 and fire.burn_remaining == 0.0, "restored service lighting waits for the deadline")
		world.player.status.tick(0.001)
		world.player.status.tick(1.0)
		_check(matches.number == 2 and fire.burn_remaining == Campfire.BURN_SECONDS and not world.player.status.action_runner.active,
			"restored service lighting pays once and ignites once")
		_check(SaveSystem.save_slot(TEST_SLOT) == OK and not SaveSystem.inspect_slot(TEST_SLOT).data.world.dropped.has("action_items"),
			"completed action drops the temporary service subrecord on the next save")
	await _end()

func _check(value: bool, message: String) -> void:
	_suite._check(value, message)

func _freeze_world(world: GameWorld) -> void:
	if WorldActionContext.is_live(world) and world.is_world_ready:
		_suite._freeze_complete_world(world)
		if is_instance_valid(world.casual_respawn_controller):
			world.casual_respawn_controller.set_physics_process(false)

func _begin(mode := GameConfig.GameMode.NORMAL) -> GameWorld:
	TimeSystem.set_physics_process(false)
	SaveSystem.world_changed.connect(_freeze_world)
	var difficulty := GameConfig.Difficulty.NOVICE if mode == GameConfig.GameMode.CASUAL else GameConfig.Difficulty.REGULAR
	var config := {"difficulty": difficulty, "game_mode": mode,
		"map_seed": "1", "level": 3, "density": GameConfig.SurvivalDensity.LATE, "character_id": CharacterProfile.WHITE_ID}
	var started := await SaveSystem.start_new_run(config, TEST_SLOT)
	_check(started == OK, "new run generates and automatically saves the parameterized slot: mode %d %s" % [mode, SaveSystem.last_message])
	var world := get_tree().current_scene as GameWorld
	var ready := WorldActionContext.is_live(world) and world.is_world_ready and SaveSystem.has_slot(TEST_SLOT)
	_check(ready, "one active ready world has a real user slot file")
	if started != OK or not ready:
		SaveSystem.world_changed.disconnect(_freeze_world)
		return null
	return world

func _end() -> void:
	await SaveSystem.return_to_menu(false)
	SaveSystem.world_changed.disconnect(_freeze_world)
	_check(SaveSystem.delete_slot(TEST_SLOT) == OK, "remove the dedicated verification slot")
	SaveSystem.active_slot = SaveSystem.DEFAULT_SLOT
	await _suite._frames(2)

func _populate(world: GameWorld) -> void:
	_check(world.player.inventory.replace_data(_suite._nested_inventory()), "nested bag, loaded gun and independent water/food portions enter actual slot")
	world.player.weapon_hands.set_held(PlayerInventory.EquipmentType.MAIN_WEAPON)
	world.player.last_direction = Vector2(-0.6, 0.8)
	var status := world.player.status.to_dict()
	status.values.health = 61.5
	status.values.hunger = 71.25
	status.values.thirst = 22.5
	status.values.is_bleeding = true
	status.values.bleed_remaining = 14.25
	_check(world.player.status.from_dict(status), "slot includes independently injured and bleeding player")
	_check(world.player.progression.from_dict({"experience": 816, "learned": ["runner", "metabolism", "eye", "farmer"],
		"bought_count": 2, "passive_elapsed": 9.5, "energy_remaining": 4.25, "notification_shown": true}), "slot includes all six progression fields and active drink boost")
	_check(world.surface_services.from_dict(world, _suite._surface_record(), true), "slot includes nondefault service streams and regrowth remainders")
	var bag: Item = _suite._nested_inventory().equipment_slots[PlayerInventory.EquipmentType.BACKPACK]
	_check(world.player.item_drop_target.drop_item(bag, Vector2(8300.25, 8200.5)), "actual slot includes full dropped bag tree")
	var vehicle := world.vehicle_spawner.vehicles()[0]
	var state := vehicle.to_dict()
	state.health = 77.5
	state.fuel = 19.25
	_check(vehicle.from_dict(state), "slot vehicle has independent damage and fuel")
	world.airdrop_system.drop(Vector2(9100.25, 9200.5), AirdropTable.DropGroup.NORMAL)
	_check(world.minimap_state.from_dict(_suite._all_scanned_wrecks(world)), "slot includes radio exploration")
	TimeSystem.reset_run(1439, 7)
	TimeSystem.advance(1.625)
	WeatherSystem.set_weather(true, GameWeather.Precipitation.RAIN)
	GameConfig._density = GameConfig.SurvivalDensity.MID
	_check(Stats.from_dict(load("res://dev_res/verify/gameplay_stats.gd")._record()), "slot includes independent complete nondefault statistics")

func _round_trips() -> void:
	var world := await _begin()
	if world == null: return
	_populate(world)
	_check(SaveSystem.save_slot(TEST_SLOT) == OK, "manual save writes every registered world section")
	var original := SaveSystem.inspect_slot(TEST_SLOT)
	var bytes := FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT))
	_check(original.error == OK and original.data.version == SaveSystem.VERSION, "slot envelope declares supported version")
	for round_index in range(2):
		var old_player: WeakRef = weakref(world.player)
		_check(await SaveSystem.load_slot(TEST_SLOT) == OK, "load real slot through temporary world assembly")
		world = get_tree().current_scene as GameWorld
		_check(old_player.get_ref() == null, "old player is actually freed before new aggregate is bound")
		_suite._assert_nested_inventory(world.player.inventory.data)
		_check(world.player.movement_speed() == 135.0 and TimeSystem.day_count == 8 and TimeSystem.total_minutes == 0 \
			and WeatherSystem.is_raining and GameConfig._density == GameConfig.SurvivalDensity.MID,
			"independent active boost, midnight, rain and density survive slot loading")
		_check(SaveSystem.save_slot(TEST_SLOT) == OK, "save the restored world again")
		_check(SaveSystem.inspect_slot(TEST_SLOT).data == original.data \
			and FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT)) == bytes, "every section and exact file bytes survive both real scene replacements")
		print("SAVE_SLOT_ROUND=%d ALL_SECTIONS_EQUAL=true BYTES_IDENTICAL=true" % (round_index + 1))
	await _end()

func _raw_file(text: String) -> void:
	var file := FileAccess.open(SaveSystem.slot_path(TEST_SLOT), FileAccess.WRITE)
	_check(file != null and file.store_string(text), "write deliberately invalid verification file")
	if file != null: file.close()

func _failure(record: Dictionary, expected_error := ERR_INVALID_DATA) -> void:
	_check(JsonStore.write_record(SaveSystem.slot_path(TEST_SLOT), record) == OK, "write structurally encodable invalid slot")
	var before := FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT))
	var globals := SaveSystem._globals()
	var notice := []
	var listener := func(message: String): notice.append(message)
	SaveSystem.load_failed.connect(listener)
	_check(await SaveSystem.load_slot(TEST_SLOT) == expected_error, "bad slot returns the expected error")
	SaveSystem.load_failed.disconnect(listener)
	_check(notice.size() == 1 and not notice[0].is_empty() and not SaveSystem.last_message.is_empty(), "one actionable failure is handed to the menu")
	_check(not get_tree().current_scene is GameWorld and not WorldActionContext.is_live(SaveSystem._world), "failed temporary world never remains active")
	_check(SaveSystem._globals() == globals and FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT)) == before, "failed loading preserves global values and the original file")

func _file_rejection() -> void:
	var world := await _begin()
	if world == null: return
	var valid: Dictionary = SaveSystem.inspect_slot(TEST_SLOT).data
	_check(SaveSystem.delete_slot(TEST_SLOT) == OK, "missing-file fixture")
	_check(await SaveSystem.load_slot(TEST_SLOT) != OK and not SaveSystem.has_slot(TEST_SLOT), "missing file fails without creating a replacement")
	for text in ["{", "[]", "null"]:
		_raw_file(text)
		var bytes := FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT))
		_check(await SaveSystem.load_slot(TEST_SLOT) != OK and FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT)) == bytes, "truncated and nonobject files are preserved")
	for mutation in ["version", "missing_version", "config", "clock", "weather", "stats", "missing_stats", "seed", "level", "missing_section", "dead"]:
		var bad := valid.duplicate(true)
		match mutation:
			"version": bad.version = SaveSystem.VERSION + 1
			"missing_version": bad.erase("version")
			"config": bad.config.difficulty = -1
			"clock": bad.clock.milestone_index = 1
			"weather": bad.weather.next_check_at = -1.0
			"stats": bad.stats.karma_path = 3
			"missing_stats": bad.erase("stats")
			"seed": bad.world.seed = "2"
			"level": bad.world.level = 0
			"missing_section": bad.erase("weather")
			"dead": bad.world.player.status.values.health = 0.0
		await _failure(bad, ERR_FILE_UNRECOGNIZED if mutation == "version" else ERR_INVALID_DATA)
	await _end()

func _world_rejection() -> void:
	var world := await _begin()
	if world == null: return
	var valid: Dictionary = SaveSystem.inspect_slot(TEST_SLOT).data
	for mutation in ["player", "nodes", "runtime", "dropped", "vehicles", "events", "services"]:
		var bad := valid.duplicate(true)
		match mutation:
			"player": bad.world.player.inventory.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] = {"id": INVALID_PROJECT_ITEM_ID}
			"nodes": bad.world.nodes.erase(bad.world.nodes.keys()[0])
			"runtime": bad.world.runtime.next_id = -1
			"dropped": bad.world.dropped.items = [null]
			"vehicles": bad.world.vehicles = {}
			"events": bad.world.events = {}
			"services": bad.world.services = {}
		await _failure(bad)
	await _end()

func _reentry() -> void:
	var world := await _begin()
	if world == null: return
	var before := FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT))
	_check(SaveSystem.save_slot(-1) == ERR_INVALID_PARAMETER and SaveSystem.slot_path(-1).is_empty() \
		and not SaveSystem.has_slot(-1) and SaveSystem.delete_slot(-1) == ERR_INVALID_PARAMETER, "invalid slot numbers cannot address another file")
	var attempts := []
	var listener := func(new_world: GameWorld):
		attempts.append(SaveSystem.save_slot(TEST_SLOT))
		attempts.append(SaveSystem.delete_slot(TEST_SLOT))
	SaveSystem.world_changed.connect(listener)
	_check(await SaveSystem.load_slot(TEST_SLOT) == OK, "load remains successful when listeners attempt nested save")
	SaveSystem.world_changed.disconnect(listener)
	_check(attempts.size() >= 2 and attempts.all(func(result): return result == ERR_BUSY), "all scene replacement notifications reject nested write")
	_check(FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT)) == before, "loading and rejected reentry do not rewrite the slot")
	attempts.clear()
	var saved_listener := func(slot: int):
		attempts.append(SaveSystem.save_slot(slot))
		attempts.append(SaveSystem.delete_slot(slot))
	SaveSystem.slot_saved.connect(saved_listener)
	_check(SaveSystem.save_slot(TEST_SLOT) == OK, "saving emits its completion notification once")
	SaveSystem.slot_saved.disconnect(saved_listener)
	_check(attempts == [ERR_BUSY, ERR_BUSY] and FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT)) == before,
		"save completion cannot recursively rewrite or delete the completed file")
	await _end()

func _death() -> void:
	var world := await _begin()
	if world == null: return
	world.player.status.health = 0.0
	world.player.died.emit()
	_check(not SaveSystem.has_slot(TEST_SLOT), "permanent death invalidates the slot")
	_check(SaveSystem.save_slot(TEST_SLOT) == ERR_INVALID_DATA and not SaveSystem.has_slot(TEST_SLOT), "dead player cannot recreate the save through manual write")
	await _end()

func _boundaries() -> void:
	var world := await _begin()
	if world == null: return
	TimeSystem.reset_run()
	TimeSystem.advance(179.5)
	WeatherSystem.reset_weather(42)
	WeatherSystem.advance(359.999)
	_check(SaveSystem.save_slot(TEST_SLOT) == OK and await SaveSystem.load_slot(TEST_SLOT) == OK, "real slot stores fractions before clock and weather boundaries")
	var milestones := []
	var checks := []
	var on_milestone := func(seconds: int): milestones.append(seconds)
	var on_check := func(started: bool): checks.append(started)
	TimeSystem.survival_milestone.connect(on_milestone)
	WeatherSystem.weather_checked.connect(on_check)
	TimeSystem.advance(1.0)
	_check(milestones == [GameClock.EARLY_DENSITY_SECONDS] and checks.size() == 1, "saved early density and weather boundaries fire once after load")
	TimeSystem.advance(0.01)
	_check(milestones.size() == 1 and checks.size() == 1, "neither boundary is replayed")
	TimeSystem.survival_milestone.disconnect(on_milestone)
	WeatherSystem.weather_checked.disconnect(on_check)
	await _end()
