extends Node

const SLOT := 17015
const LEGACY_SLOT := 17016
const WOOD_PILES_PROJECT_ITEM_ID := 15
const DUCT_TAPE_PROJECT_ITEM_ID := 30
const GASOLINE_PROJECT_ITEM_ID := 31
const BARBED_WIRE_PROJECT_ITEM_ID := 43
const LAST_PLAYABLE_LEVEL := 3

func run(args: Dictionary = {}, _log: Variant = null) -> Dictionary:
	var checks := 0
	var failures := 0
	var audit := {"checks": 0, "failures": 0}
	var save: Node = get_tree().root.get_node("SaveSystem")
	var arrival_only := args.has("--arrival-only")
	var prepared_spawns := {}
	var prepared_at := {}
	var observe_world := func(node: Node):
		if node is GameWorld:
			node.world_prepared.connect(func():
				prepared_spawns[node.get_instance_id()] = node.player.global_position
				prepared_at[node.get_instance_id()] = Time.get_ticks_msec())
	get_tree().node_added.connect(observe_world)
	var clock_processing := TimeSystem.is_physics_processing()
	var weather_processing := WeatherSystem.is_physics_processing()
	TimeSystem.set_physics_process(false)
	WeatherSystem.set_physics_process(false)
	var freeze_player := func(value: GameWorld):
		if value != null:
			value.player.status.set_physics_process(false)
	save.world_changed.connect(freeze_player)
	print("LEVEL_CHANGE_SAVE_STATE busy=%s quitting=%s" % [save._busy, save._quitting])
	var config := {"difficulty": 1, "game_mode": 0,
		"map_seed": "24680", "level": 0, "density": 0, "character_id": 1}
	save.delete_slot(SLOT)
	var started: Error = await save.start_new_run(config, SLOT)
	checks += 1
	if started != OK:
		failures += 1
		print("LEVEL_CHANGE_START_ERROR=%s" % started)
		print("LEVEL_CHANGE_START_MESSAGE=%s" % save.last_message)
		var failed_world: Node = save._world
		print("LEVEL_CHANGE_WORLD_ERROR=%s" % (failed_world.save_error if failed_world != null else "none"))
		if failed_world != null:
			print("LEVEL_CHANGE_WORLD_STATE ready=%s prepared=%s restoring=%s finishing=%s restore_failed=%s player_live=%s health=%s status_restore=%s progression_restore=%s" % [
				failed_world.is_world_ready, failed_world.is_world_prepared, failed_world._restoring_world,
				failed_world._finishing_start, failed_world.restore_failed, WorldActionContext.is_live(failed_world.player),
				failed_world.player.status.health if WorldActionContext.is_live(failed_world.player) else -1.0,
				failed_world.player.status.can_restore() if WorldActionContext.is_live(failed_world.player) else false,
				failed_world.player.progression.can_restore() if WorldActionContext.is_live(failed_world.player) else false])
			print("LEVEL_CHANGE_WORLD_COMPONENTS services=%s runtime=%s dropped=%s vehicles=%s nodes=%s events=%s actions=%s" % [
				failed_world.surface_services.to_dict(failed_world).size() if failed_world.surface_services != null else -1,
				failed_world.runtime_objects.to_dict().size() if failed_world.runtime_objects != null else -1,
				failed_world.dropped_items.to_dict().size() if failed_world.dropped_items != null else -1,
				failed_world.vehicle_spawner.to_dict().size() if failed_world.vehicle_spawner != null else -1,
				failed_world.persistent_nodes.to_dict().size() if failed_world.persistent_nodes != null else -1,
				failed_world.world_events.to_dict(failed_world, failed_world.player.to_dict(), failed_world.persistent_nodes.to_dict()).size() if failed_world.world_events != null else -1,
				failed_world.world_actions.error])
			var captured: Dictionary = failed_world._capture_world()
			print("LEVEL_CHANGE_CAPTURE keys=%s error=%s json=%s" % [captured.keys(), failed_world.save_error, SaveRecord.json_value(captured)])
			_find_invalid(captured, "world")
		var diagnostic_world: Dictionary = save._world.to_dict() if save._world != null else {}
		print("LEVEL_CHANGE_WORLD_KEYS=%s JSON=%s EVENTS=%s" % [diagnostic_world.keys(), SaveRecord.json_value(diagnostic_world), diagnostic_world.get("events", {} )])
		save.world_changed.disconnect(freeze_player)
		get_tree().node_added.disconnect(observe_world)
		TimeSystem.set_physics_process(clock_processing)
		WeatherSystem.set_physics_process(weather_processing)
		return {"checks": checks, "cases": 1, "failed": failures}
	var required_items := [WOOD_PILES_PROJECT_ITEM_ID, DUCT_TAPE_PROJECT_ITEM_ID, GASOLINE_PROJECT_ITEM_ID]
	var world: Node = save._world
	if args.has("--coast-state-only"):
		await _check_coast_restoration(save, world, audit)
		await save.return_to_menu(false)
		save.delete_slot(SLOT)
		save.world_changed.disconnect(freeze_player)
		get_tree().node_added.disconnect(observe_world)
		TimeSystem.set_physics_process(clock_processing)
		WeatherSystem.set_physics_process(weather_processing)
		return {"checks": checks + audit.checks, "cases": 1, "failed": failures + audit.failures}
	if args.has("--mode-only"):
		await _check_mode_boat_policy(save, audit)
		await save.return_to_menu(false)
		save.delete_slot(SLOT)
		save.world_changed.disconnect(freeze_player)
		get_tree().node_added.disconnect(observe_world)
		TimeSystem.set_physics_process(clock_processing)
		WeatherSystem.set_physics_process(weather_processing)
		return {"checks": checks + audit.checks, "cases": 1, "failed": failures + audit.failures}
	if args.has("--carry-only"):
		await _check_carried_status(save, world, audit)
		await save.return_to_menu(false)
		save.delete_slot(SLOT)
		save.world_changed.disconnect(freeze_player)
		get_tree().node_added.disconnect(observe_world)
		TimeSystem.set_physics_process(clock_processing)
		WeatherSystem.set_physics_process(weather_processing)
		return {"checks": checks + audit.checks, "cases": 1, "failed": failures + audit.failures}
	if args.has("--coast-only"):
		for level in range(LAST_PLAYABLE_LEVEL):
			if level > 0:
				config.level = level
				_check(await save.start_new_run(config, SLOT) == OK, "start coast island %d" % level, audit)
				world = save._world
			await _check_departure_coast(world, audit)
		await save.return_to_menu(false)
		save.delete_slot(SLOT)
		save.world_changed.disconnect(freeze_player)
		get_tree().node_added.disconnect(observe_world)
		TimeSystem.set_physics_process(clock_processing)
		WeatherSystem.set_physics_process(weather_processing)
		return {"checks": checks + audit.checks, "cases": 1, "failed": failures + audit.failures}
	if args.has("--boat-events-only"):
		await _check_boat_events(world, audit)
		await save.return_to_menu(false)
		save.delete_slot(SLOT)
		save.world_changed.disconnect(freeze_player)
		get_tree().node_added.disconnect(observe_world)
		TimeSystem.set_physics_process(clock_processing)
		WeatherSystem.set_physics_process(weather_processing)
		return {"checks": checks + audit.checks, "cases": 1, "failed": failures + audit.failures}
	if args.has("--lifecycle-only"):
		await _check_startup_records(world, audit)
		await _check_modal_lifetime(world, audit)
		await save.return_to_menu(false)
		save.delete_slot(SLOT)
		save.world_changed.disconnect(freeze_player)
		get_tree().node_added.disconnect(observe_world)
		TimeSystem.set_physics_process(clock_processing)
		WeatherSystem.set_physics_process(weather_processing)
		return {"checks": checks + audit.checks, "cases": 1, "failed": failures + audit.failures}
	if not arrival_only and not args.has("--interaction-only") and not args.has("--transaction-only"):
		await _check_coast_restoration(save, world, audit)
		world = save._world
		await _check_boat_events(world, audit)
		await _check_startup_records(world, audit)
		await _check_modal_lifetime(world, audit)
		_check(await save.start_new_run(config, SLOT) == OK, "restart a fresh island after the lifecycle checks", audit)
		world = save._world
	if not arrival_only and not args.has("--interaction-only"):
		await _check_departure_transaction(save, world, audit)
		if args.has("--transaction-only"):
			await save.return_to_menu(false)
			save.delete_slot(SLOT)
			save.world_changed.disconnect(freeze_player)
			get_tree().node_added.disconnect(observe_world)
			TimeSystem.set_physics_process(clock_processing)
			WeatherSystem.set_physics_process(weather_processing)
			return {"checks": checks + audit.checks, "cases": 1, "failed": failures + audit.failures}
		_check(await save.start_new_run(config, SLOT) == OK, "restart a fresh island after the transaction checks", audit)
		world = save._world
	if not arrival_only:
		await _check_payment_sources(world, audit)
	if args.has("--interaction-only"):
		await save.return_to_menu(false)
		save.delete_slot(SLOT)
		save.world_changed.disconnect(freeze_player)
		get_tree().node_added.disconnect(observe_world)
		TimeSystem.set_physics_process(clock_processing)
		WeatherSystem.set_physics_process(weather_processing)
		return {"checks": checks + audit.checks, "cases": 1, "failed": failures + audit.failures}
	var before: Dictionary = save.inspect_slot(SLOT).data
	if not arrival_only:
		await _check_carried_status(save, world, audit)
		await _check_mode_boat_policy(save, audit)
		_check(await save.start_new_run(config, SLOT) == OK, "restart a fresh island after carried status boundaries", audit)
		world = save._world
		before = save.inspect_slot(SLOT).data
	var inventory_fixture: Node = load("res://dev_res/verify/gameplay_save.gd").new()
	_check(world.player.inventory.replace_data(inventory_fixture._nested_inventory()), "nested inventory fixture", audit)
	inventory_fixture.free()
	var fixture_backpack := world.player.inventory.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] as Gear
	_check(fixture_backpack.set_slot(2, ItemCreator.create_item_from_id(ItemTestIds.PROJECT_IMPROVISED_BAG)),
		"empty nested bag for boat payments", audit)
	world.player.status.health = 67.5
	world.player.status.hunger = 81.25
	world.player.status.thirst = 74.5
	_check(world.player.progression.add_xp(457.0) and world.player.progression.grant_perk(&"runner"),
		"nondefault experience and perk fixture", audit)
	var statistics := Stats.to_dict()
	statistics.food_eaten = 7
	statistics.vehicles_by_level = {"0": ["uaz"]}
	_check(Stats.from_dict(statistics), "nondefault statistics fixture", audit)
	_check_world_counts(world, audit)
	print("LEVEL_CHANGE_INITIAL level=%s boat=%s world_ready=%s" % [world.ground.level, world.island_boat != null, world.is_world_ready])
	for next_level in range(1, LAST_PLAYABLE_LEVEL + 1):
		await _check_departure_coast(world, audit)
		var boat: Node = world.island_boat
		var actor: Node = world.player
		checks += 1
		if boat == null or world.ground.level != next_level - 1:
			print("FAIL boat level next=", next_level, " actual=", world.ground.level, " boat=", boat)
			failures += 1
		actor.global_position = boat.global_position if boat != null else actor.global_position
		for _contact_frame in 12:
			await get_tree().physics_frame
			if actor.can_process() and boat.contact.overlaps_area(actor.status.heat_probe):
				break
		print("LEVEL_CHANGE_CONTACT next=", next_level, " actor=", actor.global_position, " boat=", boat.global_position if boat != null else "none", " overlap=", boat.contact.overlaps_area(actor.status.heat_probe) if boat != null else false, " input=", actor.input_enabled, " process=", actor.can_process(), " lock=", actor.locks.allows(ControlLocks.INTERACT))
		var hunger_before := float(actor.status.hunger)
		var thirst_before := float(actor.status.thirst)
		for _index in 3:
			await get_tree().physics_frame
		var missing: bool = world.level_change_controller.dialog.visible
		if missing:
			world.level_change_controller._cancel()
		else:
			missing = await world.level_change_controller.request(boat, actor)
		checks += 1
		if not missing or boat.repaired:
			print("FAIL missing next=", next_level, " result=", missing, " repaired=", boat.repaired)
			failures += 1
		if missing:
			world.level_change_controller._cancel()
		_check(not get_tree().paused and actor.locks.allows(ControlLocks.ALL), "cancel releases modal pause and locks", audit)
		if next_level == 1:
			await _check_interaction_gates(world, audit)
		if world.level_change_controller.dialog.visible:
			world.level_change_controller._cancel()
		var required_item_id: int = required_items[next_level - 1]
		var required_item := ItemCreator.create_item_from_id(required_item_id)
		required_item.number = 1
		var backpack := actor.inventory.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] as Gear
		var nested := backpack.slots[2] as Gear
		_check(nested.set_slot(0, required_item) and actor.inventory.count_item(required_item_id) == 1,
			"payment material is held inside the nested bag", audit)
		_check(await _touch_boat(world) and not world.level_change_controller._can_confirm,
			"nested material is rejected on every departure island", audit)
		world.level_change_controller._confirm(null)
		_check(not boat.repaired and actor.inventory.count_item(required_item_id) == 1,
			"closing nested material prompt leaves the material intact", audit)
		_check(nested.set_slot(0, null) and backpack.set_slot(3, required_item),
			"move payment material into a direct backpack slot", audit)
		var was_repaired: bool = boat.repaired
		var opened: bool = await _touch_boat(world)
		_check(opened, "payment dialog opens with the current inventory", audit)
		print("LEVEL_CHANGE_OPEN next=", next_level, " opened=", opened, " visible=", world.level_change_controller.dialog.visible, " repaired=", boat.repaired, " item=", actor.inventory.count_item(required_item_id))
		world.level_change_controller._confirm(null)
		print("LEVEL_CHANGE_CONFIRM next=", next_level, " repaired=", boat.repaired, " busy=", save._busy)
		checks += 1
		if actor.inventory.count_item(required_item_id) != 0:
			print("FAIL payment next=", next_level, " item=", required_item_id, " count=", actor.inventory.count_item(required_item_id))
			failures += 1
		if not was_repaired:
			_check(boat.repaired and boat.discovered and actor.inventory.count_item(required_item_id) == 0,
				"repair consumes exactly one direct payment item", audit)
			_check(actor.global_position.is_equal_approx(boat.global_position + Vector2(-100.0, 0.0)),
				"repair pushes the player west", audit)
			_check(save.save_slot(SLOT) == OK, "repaired boat is saved before departure", audit)
			var paid_record: Dictionary = save.inspect_slot(SLOT).data
			_check(paid_record.world.events.boat == {"discovered": true, "repaired": true},
				"save records both discovered and repaired flags", audit)
			_check(await save.load_slot(SLOT) == OK, "reload the repaired boat", audit)
			world = save._world
			actor = world.player
			boat = world.island_boat
			_check(boat.repaired and boat.discovered and actor.inventory.count_item(required_item_id) == 0,
				"boat reload preserves repair without a second cost", audit)
			actor.global_position = boat.global_position
			for _departure_frame in 5:
				await get_tree().physics_frame
			var departure_opened: bool = world.level_change_controller.dialog.visible
			if not departure_opened:
				departure_opened = await world.level_change_controller.request(boat, actor)
			_check(departure_opened, "departure confirmation opens for the repaired boat", audit)
			print("LEVEL_CHANGE_DEPART next=", next_level, " opened=", departure_opened, " visible=", world.level_change_controller.dialog.visible, " overlap=", boat.contact.overlaps_area(actor.status.heat_probe))
			var carried_before: Dictionary = actor.to_dict()
			var departure_y: float = actor.global_position.y
			WeatherSystem.set_weather(true, GameWeather.Precipitation.RAIN)
			WeatherSystem.check_remaining = 0.125
			var stats_before := Stats.to_dict()
			var clock_before := TimeSystem.to_dict()
			var source_config := GameConfig.to_dict()
			source_config.density = GameConfig.SurvivalDensity.START
			_check(GameConfig.from_dict(source_config), "set a different source density before departure", audit)
			var density_before := int(GameConfig.to_dict().density)
			var old_slot_bytes := FileAccess.get_file_as_bytes(save.slot_path(SLOT))
			var departure_at := Time.get_ticks_msec()
			world.level_change_controller._confirm(null)
			_check(save._busy and FileAccess.get_file_as_bytes(save.slot_path(SLOT)) == old_slot_bytes,
				"transition starts without replacing the old slot", audit)
			_check(save.save_slot(SLOT) == ERR_BUSY and await save.return_to_menu(true) == ERR_BUSY \
				and save.quit_game() == ERR_BUSY and FileAccess.get_file_as_bytes(save.slot_path(SLOT)) == old_slot_bytes,
				"save and exit are rejected during transition and preserve the old slot bytes", audit)
			await _check_transition(save, world, departure_at, prepared_at, audit)
			var arrived: Dictionary = save._world.player.to_dict()
			var prepared_spawn: Vector2 = prepared_spawns[save._world.get_instance_id()]
			var expected: Dictionary = carried_before.duplicate(true)
			expected.position = [prepared_spawn.x, prepared_spawn.y]
			for key in ["health", "hunger", "thirst", "temperature"]:
				expected.status.values[key] = float(int(float(expected.status.values[key])))
			expected.status.values.bleed_remaining = SurvivalStats.NO_BLEED_TIMEOUT if expected.status.values.is_bleeding else 0.0
			expected.status.vitamin_remaining = 0.0
			expected.status.vitamin_elapsed = 0.0
			expected.progression.energy_remaining = 0.0
			expected.status.values.hunger = maxf(0.0, float(expected.status.values.hunger) - 10.0)
			expected.status.values.thirst = maxf(0.0, float(expected.status.values.thirst) - 10.0)
			_check(arrived == expected, "player record survives with arrival position and crossing status adjustments", audit)
			_check(save._world.player.global_position.is_equal_approx(prepared_spawn) \
				and save._world.is_spawn_position_valid(save._world.player.global_position),
				"arrival keeps the new island prepared spawn and a clear player body", audit)
			_check(not is_equal_approx(prepared_spawn.y, departure_y),
				"new island spawn is independent of the departure latitude", audit)
			_check(not WeatherSystem.is_raining and is_equal_approx(WeatherSystem.check_remaining, 360.0),
				"rain and the almost expired old weather timer restart with a full island cycle", audit)
			_check(WeatherSystem.rains_level == (GameWeather.Precipitation.BLIZZARD if next_level >= 2 else GameWeather.Precipitation.RAIN),
				"the clear arrival uses the destination precipitation type", audit)
			var fresh_weather := RandomNumberGenerator.new()
			fresh_weather.seed = hash([GameConfig.map_seed, "weather"])
			_check(WeatherSystem.rng.state == fresh_weather.state,
				"arrival weather starts the destination random stream without an old timer draw", audit)
			_check(Stats.to_dict() == stats_before, "statistics survive without reset or duplicate starting rewards", audit)
			_check(TimeSystem.total_minutes == int(clock_before.total_minutes) + 90 \
				and TimeSystem.day_count == int(clock_before.day_count) and TimeSystem.survival_seconds == float(clock_before.survival_seconds),
				"arrival advances ninety game minutes and preserves survival time", audit)
			var expected_density := GameConfig.SurvivalDensity.MODE_PENDING if GameConfig.mode_profile.density_count > 0 \
				else (GameConfig.SurvivalDensity.LATE if next_level >= 2 else GameConfig.SurvivalDensity.MID)
			_check(int(GameConfig.to_dict().density) == expected_density and int(GameConfig.to_dict().density) != density_before,
				"new island applies its level density tier", audit)
		while save._busy:
			await get_tree().process_frame
		print("LEVEL_CHANGE_RESULT next=", next_level, " busy=", save._busy, " level=", GameConfig.level, " message=", save.last_message, " world_level=", save._world.ground.level if save._world != null else -1)
		var next_world: Node = save._world
		checks += 1
		if world == next_world or next_world.ground.level != next_level:
			print("FAIL transition next=", next_level, " same=", world == next_world, " level=", next_world.ground.level)
			failures += 1
		checks += 1
		if next_world.player.status.hunger >= hunger_before or next_world.player.status.thirst >= thirst_before:
			print("FAIL status next=", next_level, " before=", hunger_before, ",", thirst_before, " after=", next_world.player.status.hunger, ",", next_world.player.status.thirst)
			failures += 1
		world = next_world
		_check_world_counts(world, audit)
		_check(world.arrival_boat != null and world.arrival_boat.global_position.is_equal_approx(world.player.global_position + Vector2(-145.0, 0.0)),
			"arrival boat is on the player latitude and one hundred forty five pixels west", audit)
		before = save.inspect_slot(SLOT).data
		checks += 1
		if int(before.config.level) != next_level:
			print("FAIL save next=", next_level, " level=", before.config.level)
			failures += 1
		_check(await save.load_slot(SLOT) == OK, "reload the automatically saved arrival", audit)
		world = save._world
		_check(world.arrival_boat != null and _values_equivalent(world.arrival_boat.to_dict(), before.world.events.arrival_boat),
			"arrival boat survives the automatic save and reload", audit)
		var event_record: Dictionary = before.world.events.duplicate(true)
		var events_before_invalid: Dictionary = world.world_events.to_dict(world, world.player.to_dict(), world.persistent_nodes.to_dict())
		var wrong_island: Dictionary = event_record.duplicate(true)
		wrong_island.arrival_boat.level = world.ground.level
		_check(not world.world_events.from_dict(world, wrong_island),
			"arrival boat from the current island is rejected as a previous-island record", audit)
		var malformed_arrival: Dictionary = event_record.duplicate(true)
		malformed_arrival.arrival_boat.position = [INF, 0.0]
		_check(not world.world_events.from_dict(world, malformed_arrival),
			"non-finite arrival boat coordinates are rejected before mutation", audit)
		_check(_values_equivalent(world.world_events.to_dict(world, world.player.to_dict(), world.persistent_nodes.to_dict()), events_before_invalid),
			"invalid arrival records leave the live event state unchanged", audit)
		var arrival_node: ArrivalBoat = world.arrival_boat
		_check(world.world_events.from_dict(world, event_record) and world.arrival_boat == arrival_node,
			"repeated event restoration reuses the single arrival node", audit)
		var arrival_level := arrival_node.arrival_level
		arrival_node.arrival_level = world.ground.level
		_check(world.world_events.to_dict(world, world.player.to_dict(), world.persistent_nodes.to_dict()).is_empty(),
			"capture rejects an arrival boat whose appearance belongs to another island", audit)
		arrival_node.arrival_level = arrival_level
		var old_slot_events: Dictionary = event_record.duplicate(true)
		old_slot_events.erase("arrival_boat")
		_check(world.world_events.from_dict(world, old_slot_events) and world.arrival_boat == null,
			"old slots without an arrival boat clear a stale in-memory arrival", audit)
		_check(save.save_slot(LEGACY_SLOT) == OK, "write a legacy-compatible slot without an arrival boat", audit)
		_check(await save.load_slot(LEGACY_SLOT) == OK, "load the legacy-compatible slot", audit)
		world = save._world
		_check(world.arrival_boat == null, "legacy slot without the optional arrival field remains loadable", audit)
		var reload_error: Error = await save.load_slot(SLOT)
		world = save._world
		_check(reload_error == OK and world.arrival_boat != null,
			"reloading the current slot restores the arrival after old-slot compatibility check", audit)
		var restored_player: Dictionary = world.player.to_dict()
		_check(_values_equivalent(restored_player, before.world.player), "arrival reload restores the player record", audit)
		_check(_values_equivalent(Stats.to_dict(), before.stats), "arrival reload restores statistics", audit)
		_check(_values_equivalent(TimeSystem.to_dict(), before.clock), "arrival reload restores time", audit)
		_check(_values_equivalent(WeatherSystem.to_dict(), before.weather), "arrival reload restores weather", audit)
	checks += 1
	if world.island_boat != null:
		print("FAIL final boat island=", world.island_boat, " arrival=", world.arrival_boat)
		failures += 1
	await save.return_to_menu(false)
	save.delete_slot(SLOT)
	save.delete_slot(LEGACY_SLOT)
	save.world_changed.disconnect(freeze_player)
	get_tree().node_added.disconnect(observe_world)
	TimeSystem.set_physics_process(clock_processing)
	WeatherSystem.set_physics_process(weather_processing)
	return {"checks": checks + audit.checks, "cases": 1, "failed": failures + audit.failures}

func _check(value: bool, label: String, audit: Dictionary) -> void:
	audit.checks += 1
	if not value:
		audit.failures += 1
		print("FAIL level_change " + label)

func _check_coast_restoration(save: Node, world: GameWorld, audit: Dictionary) -> void:
	var original := world.island_boat.global_position
	world.island_boat.complete_repair()
	var nodes := world.persistent_nodes.to_dict()
	var removed_trees := 0
	for key in nodes:
		if nodes[key].kind == "tree":
			nodes[key].removed = true
			nodes[key].state = {}
			removed_trees += 1
			for child_key in nodes:
				if child_key.begins_with(key + "/"):
					nodes[child_key].removed = true
					nodes[child_key].state = {}
	_check(removed_trees > 0 and world.persistent_nodes.from_dict(nodes), "remove registered trees through persistent restoration", audit)
	for _frame in 3:
		await get_tree().physics_frame
		await get_tree().process_frame
	_check(save.save_slot(SLOT) == OK, "save the discovered repaired boat after persistent obstacles change", audit)
	for reload_index in 2:
		_check(await save.load_slot(SLOT) == OK, "cold load changed persistent obstacles %d" % reload_index, audit)
		world = save._world
		print("BOAT_RESTORATION original=%s restored=%s removed_trees=%d" % [original, world.island_boat.global_position, removed_trees])
		_check(world.island_boat.global_position.is_equal_approx(original), "cold restoration preserves boat coordinates after tree removal", audit)
		_check(world.island_boat.repaired and world.island_boat.discovered and world.minimap.markers.has("island_boat"),
			"cold restoration retains boat state and map marker after tree removal", audit)
		_check(save.save_slot(SLOT) == OK, "resave changed persistent obstacles %d" % reload_index, audit)

func _check_departure_coast(world: GameWorld, audit: Dictionary) -> void:
	var boat := world.island_boat
	var actor := world.player
	var shore := world.ground.sand_layer
	var water := world.ground.water_layer
	var cell := shore.local_to_map(shore.to_local(boat.global_position))
	print("BOAT_COAST level=%d position=%s sand_cell=%s sand=%d water=%d" % [world.ground.level,
		boat.global_position, cell, shore.get_cell_source_id(cell),
		water.get_cell_source_id(water.local_to_map(water.to_local(boat.global_position)))])
	_check(shore.get_cell_source_id(cell) >= 0, "departure hull rests on coastal sand", audit)
	_check(world.ground.to_local(boat.global_position).x > WorldGrid.SIZE_IN_BLOCKS * WorldGrid.BLOCK_PX * 0.5,
		"departure boat uses the east shore", audit)
	_check(water.get_cell_source_id(water.local_to_map(water.to_local(boat.global_position))) < 0,
		"departure hull stays on the accessible side of water", audit)
	var approach := boat.global_position + Vector2(-40.0, 0.0)
	var retreat := boat.global_position + Vector2(-100.0, 0.0)
	_check(world.ground.planting_surface_reason(approach) == &"" and world.is_spawn_position_valid(approach),
		"land side contact point is unobstructed natural ground", audit)
	_check(world.ground.planting_surface_reason(retreat) == &"" and world.is_spawn_position_valid(retreat),
		"boat dialog retreat is unobstructed natural ground", audit)
	actor.global_position = boat.global_position + Vector2(-200.0, 0.0)
	for _frame in 4:
		await get_tree().physics_frame
		await get_tree().process_frame
	actor.global_position = approach
	for _frame in 4:
		await get_tree().physics_frame
		await get_tree().process_frame
	_check(boat.contact.overlaps_area(actor.status.heat_probe) and world.level_change_controller.dialog.visible,
		"land side approach opens the actual boat dialog", audit)
	world.level_change_controller._cancel()
	_check(actor.global_position.is_equal_approx(retreat) and actor.velocity == Vector2.ZERO,
		"boat dialog closes onto its verified land side retreat", audit)
	var random := RandomNumberGenerator.new()
	random.seed = hash([world.ground.world_seed, "island_boat"])
	var expected := boat.global_position
	boat.setup(world, world.ground.level, random)
	_check(boat.global_position.is_equal_approx(expected), "coast placement repeats from its dedicated seed", audit)

func _check_boat_events(world: GameWorld, audit: Dictionary) -> void:
	var full := world.to_dict()
	full.events.erase("boat")
	full.events.erase("arrival_boat")
	var candidate := preload("res://world.tscn").instantiate() as GameWorld
	candidate.deferred_start = true
	_check(candidate.from_dict(full), "legacy world without boat fields accepts cold restoration", audit)
	get_tree().root.add_child(candidate)
	while not candidate.is_world_prepared and not candidate.restore_failed:
		await get_tree().process_frame
	_check(await candidate.finish_start(), "legacy world without boat fields finishes cold restoration", audit)
	_check(candidate.island_boat != null and not candidate.island_boat.repaired and not candidate.island_boat.discovered \
		and candidate.arrival_boat == null, "cold legacy restoration creates the initial departure boat only", audit)
	candidate.queue_free()
	await get_tree().process_frame
	var boat := world.island_boat
	boat.complete_repair()
	_check(world.minimap.markers.has("island_boat"), "discovered boat creates its rendered map marker", audit)
	var icons := world.minimap.icons
	var texture := icons.marker_textures[&"BOAT"] as AtlasTexture
	_check(texture != null and texture.atlas.resource_path == "res://asset/images/minimap/minimap_hint-sheet1.png" \
		and texture.region == Rect2(14, 14, 13, 8), "boat map texture uses the hint atlas boat region", audit)
	_check(icons.marker_textures[&"BOAT"].get_size() == Vector2(13, 8), "boat hint measures thirteen by eight pixels", audit)
	_check(icons.marker_hotspots[&"BOAT"] == Vector2(9, 4), "boat hint has its original nine by four pixel hotspot", audit)
	var marker := world.minimap.markers.get("island_boat") as TextureRect
	_check(marker != null and marker.size == Vector2(13, 8) \
		and marker.position == world.minimap_state.map_position(boat.global_position) - Vector2(9, 4),
		"rendered boat marker uses the hint size and hotspot", audit)
	var original_region := IslandBoat.PROVISIONS[boat.level].before as Rect2
	_check(world.world_events.from_dict(world, full.events), "legacy events replay on a repaired live boat", audit)
	_check(not boat.repaired and not boat.discovered and boat.sprite.region_rect == original_region,
		"missing departure record resets discovery repair and appearance", audit)
	_check(world.minimap_state.marker_snapshot().filter(func(entry: Dictionary): return entry.kind == &"BOAT").is_empty() \
		and not world.minimap.markers.has("island_boat"), "legacy event replay removes the rendered boat marker", audit)
	_check(world.world_events.from_dict(world, full.events) and not boat.repaired and not boat.discovered,
		"repeated legacy events retain the initial boat state", audit)
	boat.complete_repair()
	var current := world.world_events.to_dict(world, world.player.to_dict(), world.persistent_nodes.to_dict())
	boat.restore_state({"discovered": false, "repaired": false})
	_check(world.world_events.from_dict(world, current) and boat.repaired and boat.discovered \
		and world.minimap.markers.has("island_boat"), "explicit current boat record restores repair discovery and map marker", audit)
	var invalid := current.duplicate(true)
	invalid.boat = {"discovered": false, "repaired": true}
	_check(not world.world_events.from_dict(world, invalid) and boat.repaired and boat.discovered,
		"invalid departure record rejects atomically before clearing the boat", audit)
	boat.restore_state({"discovered": false, "repaired": false})

func _check_transition(save: Node, old_world: GameWorld, departure_at: int, prepared_at: Dictionary, audit: Dictionary) -> void:
	var transition: Node = save._transition
	var logo := transition.get_node_or_null("Logo") as TextureRect
	var sky := transition.get_node("Sky") as TextureRect
	_check(logo != null and logo.texture.resource_path == "res://asset/images/gui/main_menu/main_menu_logo-sheet0.png",
		"loading screen uses the game logo", audit)
	var sky_y := sky.position.y
	var logo_y := logo.position.y if logo != null else INF
	_check(sky_y < 0.0 and logo_y < 0.0, "sky and logo enter from above the viewport", audit)
	await get_tree().create_timer(0.2).timeout
	_check(is_instance_valid(transition) and sky.position.y > sky_y and logo != null and logo.position.y > logo_y,
		"sky and logo move downward during entry", audit)
	var boat_seen_at := 0
	var unrestored_at_arrival := false
	var shore_visible := false
	while save._busy:
		var candidate := get_tree().current_scene as GameWorld
		if boat_seen_at == 0 and candidate != null and candidate != old_world and candidate.arrival_boat != null:
			boat_seen_at = Time.get_ticks_msec()
			unrestored_at_arrival = not candidate._pending_player_record.is_empty() and not candidate.player.input_enabled
			shore_visible = save._transition == null
		await get_tree().process_frame
	var candidate: GameWorld = save._world
	_check(int(prepared_at.get(candidate.get_instance_id(), 0)) - departure_at >= 2900,
		"world preparation follows a three second loading presentation", audit)
	_check(boat_seen_at > 0 and unrestored_at_arrival and shore_visible,
		"arrival boat is shown with controls locked before carried state restoration", audit)
	_check(boat_seen_at > 0 and Time.get_ticks_msec() - boat_seen_at >= 480,
		"arrival keeps a half second interval before carried state restoration", audit)

func _check_startup_records(world: GameWorld, audit: Dictionary) -> void:
	var full := world.to_dict()
	var carried := world.player.to_dict()
	carried.status.values.hunger = 13.0
	for full_first in [true, false]:
		var candidate := preload("res://world.tscn").instantiate() as GameWorld
		candidate.deferred_start = true
		if full_first:
			_check(candidate.from_dict(full), "full world record is accepted on an empty candidate", audit)
			_check(not candidate.set_pending_player_record(carried), "full world record rejects conflicting player record", audit)
			_check(not candidate.from_dict(full), "full world record rejects a duplicate preparation", audit)
		else:
			_check(candidate.set_pending_player_record(carried), "player record is accepted on an empty candidate", audit)
			_check(not candidate.from_dict(full), "player record rejects conflicting full world record", audit)
			_check(not candidate.set_pending_player_record(full.player), "player record rejects a duplicate preparation", audit)
		get_tree().root.add_child(candidate)
		while not candidate.is_world_prepared and not candidate.restore_failed:
			await get_tree().process_frame
		_check(await candidate.finish_start(), "accepted startup record finishes after rejecting conflicts", audit)
		_check(candidate.player.status.hunger == (float(full.player.status.values.hunger) if full_first else 13.0),
			"first accepted startup record controls restored player hunger", audit)
		candidate.queue_free()
		await get_tree().process_frame

func _check_modal_lifetime(world: GameWorld, audit: Dictionary) -> void:
	var controller := world.level_change_controller
	var actor := world.player
	var boat := world.island_boat
	_check(await _touch_boat(world), "boat release fixture opens the real modal", audit)
	var parent := world.get_parent()
	parent.remove_child(world)
	_check(not get_tree().paused and not controller.dialog.visible and actor.locks.allows(ControlLocks.ALL),
		"world exit releases its boat modal", audit)
	parent.add_child(world)
	get_tree().current_scene = world
	_check(world.island_boat == boat, "world reentry retains its original boat", audit)
	actor.global_position = boat.global_position + Vector2(-200.0, 0.0)
	for frame in 4:
		await get_tree().physics_frame
	_check(await _touch_boat(world), "reentered world opens its boat modal", audit)
	world.entities.remove_child(boat)
	_check(not get_tree().paused and not controller.dialog.visible and actor.locks.allows(ControlLocks.ALL) \
		and typeof(world.island_boat) == TYPE_NIL, "detaching the active boat clears modal and world membership", audit)
	world.entities.add_child(boat)
	_check(world.island_boat == boat, "reattaching the same boat restores world membership", audit)
	actor.global_position = boat.global_position + Vector2(-200.0, 0.0)
	for frame in 4:
		await get_tree().physics_frame
	_check(await _touch_boat(world), "reattached boat opens the real modal before release", audit)
	boat.queue_free()
	for frame in 2:
		await get_tree().process_frame
	_check(not get_tree().paused and not controller.dialog.visible and actor.locks.allows(ControlLocks.ALL),
		"freeing the active boat immediately releases pause and player locks", audit)
	_check(typeof(world.island_boat) == TYPE_NIL, "world clears its boat member when the boat exits", audit)
	if get_tree().paused:
		controller._cancel()
		get_tree().paused = false
	if typeof(world.island_boat) == TYPE_NIL:
		_check(world.minimap_state.marker_snapshot().filter(func(marker: Dictionary): return marker.kind == &"BOAT").is_empty(),
			"map query after boat release contains no boat marker", audit)
	else:
		_check(false, "map query is safe after boat release", audit)
	var replacement := preload("res://events/island_boat.tscn").instantiate() as IslandBoat
	world.entities.add_child(replacement)
	var random := RandomNumberGenerator.new()
	random.seed = hash([world.ground.world_seed, "island_boat"])
	replacement.setup(world, world.ground.level, random)
	world.island_boat = replacement
	_check(await _touch_boat(world), "player release fixture opens the real modal", audit)
	world.entities.remove_child(actor)
	_check(not get_tree().paused and not controller.dialog.visible and actor.locks.allows(ControlLocks.ALL),
		"removing the active player immediately releases pause and locks", audit)
	if get_tree().paused:
		controller._cancel()
		get_tree().paused = false
	world.entities.add_child(actor)
	actor.global_position = replacement.global_position + Vector2(-200.0, 0.0)
	for frame in 4:
		await get_tree().physics_frame
	_check(await _touch_boat(world), "host release fixture opens the real modal", audit)
	world.remove_child(controller)
	_check(not get_tree().paused and not controller.dialog.visible and actor.locks.allows(ControlLocks.ALL),
		"removing the modal host releases pause and locks", audit)
	controller.free()
	get_tree().paused = false

func _touch_boat(world: GameWorld) -> bool:
	world.player.global_position = world.island_boat.global_position
	world.player.velocity = Vector2.ZERO
	for frame in 4:
		await get_tree().physics_frame
		await get_tree().process_frame
	return world.level_change_controller.dialog.visible or world.level_change_controller.request(world.island_boat, world.player)


func _check_mode_boat_policy(save: Node, audit: Dictionary) -> void:
	for mode in GameConfig.GameMode.values():
		if not GameConfig.is_mode_open(mode):
			continue
		var config := {"difficulty": GameConfig.Difficulty.REGULAR, "game_mode": mode,
			"map_seed": "24680", "level": 0, "density": GameConfig.SurvivalDensity.START,
			"character_id": CharacterUnlocks.Character.WHITE}
		var difficulty: int = GameConfig.MODE_PROFILES[mode].starting_difficulty()
		if difficulty >= 0:
			config.difficulty = difficulty
		_check(await save.start_new_run(config, SLOT) == OK, "start boat policy mode %s" % mode, audit)
		var world: GameWorld = save._world
		var normal: bool = mode == GameConfig.GameMode.NORMAL
		var disk: Dictionary = save.inspect_slot(SLOT).data
		_check(WorldActionContext.is_live(world.island_boat) == normal,
			"only a travel enabled mode assembles a departure boat %s" % mode, audit)
		_check(disk.world.events.has("boat") == normal,
			"only a travel enabled mode saves a departure boat %s" % mode, audit)
		_check(world.has_method("can_offer_boat_coordinates") and bool(world.call("can_offer_boat_coordinates")) == normal,
			"coordinate reward eligibility follows the target world %s" % mode, audit)
		if normal:
			var known := {"count": 0}
			world.island_boat.discovered_changed.connect(func(): known.count += 1)
			var old_mode: int = GameConfig.game_mode
			GameConfig.game_mode = GameConfig.GameMode.CASUAL
			_check(world.has_method("can_offer_boat_coordinates") and bool(world.call("can_offer_boat_coordinates")),
				"target world reward eligibility survives unrelated global mode changes", audit)
			GameConfig.game_mode = old_mode
			world.island_boat.mark_discovered()
			world.island_boat.mark_discovered()
			_check(known.count == 1 and world.has_method("can_offer_boat_coordinates") \
				and not bool(world.call("can_offer_boat_coordinates")), "known boat stops offering coordinates and notifies once", audit)
		else:
			var legacy: Dictionary = disk.duplicate(true)
			legacy.world.events["boat"] = {"repaired": true, "discovered": true}
			_check(JsonStore.write_record(save.slot_path(SLOT), legacy) == OK,
				"write a legacy optional boat field in a disabled mode %s" % mode, audit)
			_check(await save.load_slot(SLOT) == OK, "cold load a disabled mode legacy boat record %s" % mode, audit)
			world = save._world
			_check(not WorldActionContext.is_live(world.island_boat) \
				and world.minimap_state.marker_snapshot().filter(func(marker: Dictionary): return marker.kind == &"BOAT").is_empty(),
				"legacy optional boat does not create an entity or reward marker %s" % mode, audit)
			var current := world.to_dict()
			_check(not current.is_empty() and not current.events.has("boat"),
				"normalized disabled mode save omits obsolete boat field %s" % mode, audit)
			var malformed: Dictionary = current.events.duplicate(true)
			malformed["boat"] = {"repaired": true, "discovered": false}
			_check(not world.world_events.from_dict(world, malformed),
				"disabled mode still rejects malformed optional boat state %s" % mode, audit)
			_check(save.save_slot(SLOT) == OK and not save.inspect_slot(SLOT).data.world.events.has("boat"),
				"resaving legacy disabled mode removes obsolete boat field %s" % mode, audit)
			var ordinary: Dictionary = current.events.duplicate(true)
			ordinary["boat"] = {"repaired": false, "discovered": false}
			_check(world.world_events.from_dict(world, ordinary),
				"disabled mode accepts well formed optional boat replay %s" % mode, audit)
	var final_config := {"difficulty": GameConfig.Difficulty.REGULAR, "game_mode": GameConfig.GameMode.NORMAL,
		"map_seed": "24680", "level": LAST_PLAYABLE_LEVEL, "density": GameConfig.SurvivalDensity.LATE,
		"character_id": CharacterUnlocks.Character.WHITE}
	_check(await save.start_new_run(final_config, SLOT) == OK, "start final island boat reward policy", audit)
	var final_world: GameWorld = save._world
	_check(not WorldActionContext.is_live(final_world.island_boat) \
		and final_world.has_method("can_offer_boat_coordinates") and not bool(final_world.call("can_offer_boat_coordinates")),
		"final island offers no boat coordinates", audit)

func _check_payment_sources(world: GameWorld, audit: Dictionary) -> void:
	var actor := world.player
	var boat := world.island_boat
	var controller := world.level_change_controller
	var previous := actor.inventory.data
	var data := InventoryData.new()
	var roots := [PlayerInventory.EquipmentType.PLAYER_SLOT, PlayerInventory.EquipmentType.PANTS,
		PlayerInventory.EquipmentType.CLOTHES, PlayerInventory.EquipmentType.VEST, PlayerInventory.EquipmentType.BACKPACK]
	data.equipment_slots[PlayerInventory.EquipmentType.PANTS] = preload("res://item/res/gear/worker_pants.tres").create_instance()
	data.equipment_slots[PlayerInventory.EquipmentType.CLOTHES] = preload("res://item/res/gear/jacket.tres").create_instance()
	data.equipment_slots[PlayerInventory.EquipmentType.VEST] = preload("res://item/res/gear/assault_vest.tres").create_instance()
	data.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] = preload("res://item/res/gear/mountain_backpack.tres").create_instance()
	_check(actor.inventory.replace_data(data), "payment priority inventory is installed", audit)
	_check(await _touch_boat(world), "missing material prompt opens", audit)
	actor.velocity = Vector2(10.0, 20.0)
	controller._confirm(null)
	_check(actor.global_position.is_equal_approx(boat.global_position + Vector2(-100.0, 0.0)) and actor.velocity == Vector2.ZERO,
		"closing missing material prompt moves west and stops", audit)
	var nested := preload("res://item/res/gear/improvised_bag.tres").create_instance() as Gear
	var backpack := data.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] as Gear
	var wood := ItemCreator.create_item_from_id(WOOD_PILES_PROJECT_ITEM_ID) as NumberItem
	wood.number = 3
	nested.set_slot(0, wood)
	backpack.set_slot(0, nested)
	_check(await _touch_boat(world), "nested material prompt opens", audit)
	_check(not controller._can_confirm, "nested material does not qualify for payment", audit)
	controller._confirm(null)
	_check(not boat.repaired and wood.number == 3, "nested material stays intact after close", audit)
	boat.restore_state({"repaired": false, "discovered": true})
	nested.set_slot(0, null)
	backpack.set_slot(0, wood)
	_check(await _touch_boat(world) and controller._can_confirm, "moving material to a direct slot qualifies", audit)
	actor.velocity = Vector2(10.0, 20.0)
	controller._cancel()
	_check(not boat.repaired and wood.number == 3 and actor.velocity == Vector2.ZERO \
		and actor.global_position.is_equal_approx(boat.global_position + Vector2(-100.0, 0.0)),
		"canceling repair moves west and leaves payment intact", audit)
	backpack.set_slot(0, null)
	var payments: Array[NumberItem] = []
	for slot in roots:
		var item := ItemCreator.create_item_from_id(WOOD_PILES_PROJECT_ITEM_ID) as NumberItem
		item.number = 3
		(data.equipment_slots[slot] as Gear).set_slot(0, item)
		payments.append(item)
	for index in roots.size():
		boat.restore_state({"repaired": false, "discovered": true})
		_check(await _touch_boat(world), "direct payment dialog opens for priority index %d" % index, audit)
		controller._confirm(null)
		_check(boat.repaired and payments[index].number == 2,
			"repair takes one item from the first direct slot at priority index %d" % index, audit)
		for later in range(index + 1, roots.size()):
			_check(payments[later].number == 3, "later payment source %d remains intact after %d" % [later, index], audit)
		(data.equipment_slots[roots[index]] as Gear).set_slot(0, null)
	_check(await _touch_boat(world), "repaired departure dialog opens", audit)
	actor.velocity = Vector2(10.0, 20.0)
	controller._cancel()
	_check(actor.global_position.is_equal_approx(boat.global_position + Vector2(-100.0, 0.0)) and actor.velocity == Vector2.ZERO \
		and not get_tree().paused and actor.locks.allows(ControlLocks.ALL), "canceling departure moves west and releases modal ownership", audit)
	boat.restore_state({"repaired": false, "discovered": false})
	_check(actor.inventory.replace_data(previous), "original inventory is restored after payment checks", audit)

func _values_equivalent(left: Variant, right: Variant) -> bool:
	if left is float or left is int:
		return (right is float or right is int) and float(left) == float(right)
	if left is Dictionary:
		if not right is Dictionary or left.size() != right.size():
			return false
		for key in left:
			if not right.has(key) or not _values_equivalent(left[key], right[key]):
				return false
		return true
	if left is Array:
		if not right is Array or left.size() != right.size():
			return false
		for index in left.size():
			if not _values_equivalent(left[index], right[index]):
				return false
		return true
	return left == right

func _check_world_counts(world: GameWorld, audit: Dictionary) -> void:
	var grid := world.ground.grid
	var profile := WorldGenerator.profile_for(world.ground.level)
	var locations := [
		[[WorldGrid.BlockType.VILLAGE], profile.village_count, "villages"],
		[[WorldGrid.BlockType.CITY], profile.city_count, "cities"],
		[[WorldGrid.BlockType.MILITARY, WorldGrid.BlockType.MILITARY_UPGRADED], profile.military_count, "military bases"],
		[[WorldGrid.BlockType.HOSPITAL], profile.hospital_count, "hospitals"],
		[[WorldGrid.BlockType.FIRESTATION], profile.firestation_count, "fire stations"],
		[[WorldGrid.BlockType.SECRET], profile.secret_count, "secret locations"],
		[[WorldGrid.BlockType.GAS_STATION_H, WorldGrid.BlockType.GAS_STATION_V], profile.gas_station_total, "gas stations"],
	]
	for entry in locations:
		var types: Array[WorldGrid.BlockType] = []
		types.assign(entry[0])
		_check(grid.blocks_of(types).size() == entry[1], "level %d %s match profile" % [world.ground.level, entry[2]], audit)
	var event_count := 0
	for rule in EventSitePlacer.DEFAULT_PROFILE.rules:
		var actual := grid.blocks_with_feature(rule.feature).size()
		_check(actual == rule.count_by_level[world.ground.level],
			"level %d %s match event profile" % [world.ground.level, rule.display_name], audit)
		event_count += actual
	_check(world.event_sites.size() == event_count, "event entities match grid features", audit)

func _check_interaction_gates(world: GameWorld, audit: Dictionary) -> void:
	var actor := world.player
	var boat := world.island_boat
	var car := world.vehicle_spawner.vehicles()[0]
	car.global_position = actor.global_position
	_check(car.enter(actor), "enter a real vehicle beside the boat", audit)
	_check(not await world.level_change_controller.request(boat, actor) and not world.level_change_controller.dialog.visible,
		"driving rejects boat interaction", audit)
	_check(car.exit(), "leave vehicle after the gate check", audit)
	actor.global_position = boat.global_position
	for frame in 4:
		await get_tree().physics_frame
	if world.level_change_controller.dialog.visible:
		world.level_change_controller._cancel()
	var wire := ItemCreator.create_item_from_id(43)
	_check(actor.inventory.store_item(wire), "Barbed Wire project item id 43 material fixture", audit)
	var wire_entry: DeployableResource = actor.deploy_controller.catalog.for_key(&"barbed_wire")
	var materials: Array[Item] = [wire]
	_check(actor.deploy_controller.start(wire_entry, materials), "start a real build preview beside the boat", audit)
	actor.global_position = boat.global_position
	for frame in 4:
		await get_tree().physics_frame
	_check(not await world.level_change_controller.request(boat, actor) and not world.level_change_controller.dialog.visible,
		"build preview rejects boat interaction", audit)
	actor.deploy_controller.cancel()

func _check_departure_transaction(save: Node, source: GameWorld, audit: Dictionary) -> void:
	var notifications: Array[Dictionary] = []
	var on_changed := func(value: GameWorld):
		var disk: Dictionary = save.inspect_slot(SLOT)
		notifications.append({"kind": "world", "level": value.ground.level if is_instance_valid(value) else -1,
			"disk_level": int(disk.data.config.level) if disk.error == OK else -1})
	var on_saved := func(slot: int):
		notifications.append({"kind": "slot", "slot": slot, "level": save._world.ground.level})
	save.world_changed.connect(on_changed)
	save.slot_saved.connect(on_saved)
	source.island_boat.complete_repair()
	WeatherSystem.set_weather(true, GameWeather.Precipitation.RAIN)
	WeatherSystem.check_remaining = 17.0
	_check(await _touch_boat(source), "repaired boat opens the departure confirmation before I/O failure", audit)
	source.level_change_controller._clear_pending()
	_check(save.save_slot(SLOT) == OK, "source island is saved before the transaction probe", audit)
	notifications.clear()
	var old_globals: Dictionary = save._globals()
	var old_player := source.player.to_dict()
	var old_bytes := FileAccess.get_file_as_bytes(save.slot_path(SLOT))
	var old_process_mode := source.process_mode
	var warnings: Array[String] = []
	var on_warning := func(message: String, _tone: StringName): warnings.append(message)
	source.player.message_requested.connect(on_warning)
	var temporary := ProjectSettings.globalize_path(save.slot_path(SLOT) + ".tmp")
	_check(DirAccess.make_dir_absolute(temporary) == OK, "create a real directory that prevents the arrival temporary file", audit)
	_check(source.level_change_controller.request(source.island_boat, source.player), "departure can be retried through the real confirmation", audit)
	source.level_change_controller.dialog.confirmed.emit(null)
	while save._busy:
		await get_tree().process_frame
	print("TRANSACTION_FAILURE_STATE world_same=%s old_live=%s paused=%s transition=%s busy=%s input=%s process=%s locks=%s warnings=%s notifications=%s globals_same=%s" % [
		save._world == source, is_instance_valid(source), get_tree().paused, save._transition != null, save._busy,
		source.player.input_enabled if is_instance_valid(source) else false,
		source.process_mode if is_instance_valid(source) else -1,
		source.player.locks.allows(ControlLocks.ALL) if is_instance_valid(source) else false,
		warnings, notifications, save._globals() == old_globals])
	_check(save._world == source and is_instance_valid(source) and not source.is_queued_for_deletion(),
		"arrival I/O failure keeps the original live world", audit)
	_check(save._globals() == old_globals, "arrival I/O failure rolls back configuration clock weather and statistics", audit)
	_check(FileAccess.get_file_as_bytes(save.slot_path(SLOT)) == old_bytes,
		"arrival I/O failure preserves every original slot byte", audit)
	_check(notifications.is_empty(), "failed arrival publishes neither world nor save notifications", audit)
	_check(not warnings.is_empty(), "departure confirmation reports the arrival write failure to the player", audit)
	_check(not get_tree().paused and save._transition == null and not save._busy,
		"arrival failure clears transition and pause ownership", audit)
	if is_instance_valid(source):
		old_player.position = [source.island_boat.global_position.x - 100.0, source.island_boat.global_position.y]
		_check(source.player.to_dict() == old_player and source.player.input_enabled and source.process_mode == old_process_mode \
			and source.player.locks.allows(ControlLocks.ALL), "arrival failure preserves the original player and restores controls", audit)
		_check(source.island_boat.repaired, "failed arrival keeps the already paid repair for retry", audit)
	_check(DirAccess.remove_absolute(temporary) == OK, "remove the actual I/O fault before retry", audit)
	if not is_instance_valid(source) or save._world != source:
		_check(await save.load_slot(SLOT) == OK, "reload original island after a broken transaction", audit)
		source = save._world
		notifications.clear()
	await _check_public_departure_gates(save, source, audit)
	source = save._world
	notifications.clear()
	_check(await _touch_boat(source), "retry reaches the repaired boat without another payment", audit)
	source.level_change_controller.dialog.confirmed.emit(null)
	while save._busy:
		await get_tree().process_frame
	_check(save._world != source and save._world.ground.level == int(old_globals.config.level) + 1,
		"retry commits exactly the next island", audit)
	_check(notifications.size() == 2 and notifications[0] == {"kind": "world", "level": 1, "disk_level": 1} \
		and notifications[1] == {"kind": "slot", "slot": SLOT, "level": 1},
		"successful arrival publishes world then slot once after disk commit", audit)
	save.world_changed.disconnect(on_changed)
	save.slot_saved.disconnect(on_saved)

func _check_public_departure_gates(save: Node, world: GameWorld, audit: Dictionary) -> void:
	var actor := world.player
	var boat := world.island_boat
	actor.global_position = world.ground.to_global(Vector2(600.0, 1500.0))
	for frame in 4:
		await get_tree().physics_frame
	var old_bytes := FileAccess.get_file_as_bytes(save.slot_path(SLOT))
	var remote: Error = await save.change_level(boat)
	_check(remote == ERR_UNAVAILABLE and save._world == world and FileAccess.get_file_as_bytes(save.slot_path(SLOT)) == old_bytes,
		"public departure rejects a player far from the repaired boat", audit)
	if remote != ERR_UNAVAILABLE:
		await save.load_slot(SLOT)
		return
	actor.locks.set_locked(self, ControlLocks.INTERACT, true)
	actor.global_position = boat.global_position
	for frame in 4:
		await get_tree().physics_frame
	_check(await save.change_level(boat) == ERR_UNAVAILABLE, "public departure rejects an interaction lock", audit)
	actor.locks.remove_lock(self)
	var outsider := Player.new()
	_check(await save.change_level(boat, outsider) == ERR_UNAVAILABLE, "public departure rejects a different operator", audit)
	outsider.free()
	actor.set_input_enabled(false)
	_check(await save.change_level(boat) == ERR_UNAVAILABLE, "public departure rejects disabled player input", audit)
	actor.set_input_enabled(true)
	get_tree().paused = true
	_check(await save.change_level(boat) == ERR_UNAVAILABLE, "public departure rejects an unrelated pause", audit)
	get_tree().paused = false
	world.world_state.bunker_depth = 1
	_check(await save.change_level(boat) == ERR_UNAVAILABLE, "public departure rejects the bunker state", audit)
	world.world_state.bunker_depth = 0
	var car := world.vehicle_spawner.vehicles()[0]
	car.global_position = actor.global_position
	for frame in 4:
		await get_tree().physics_frame
	if world.level_change_controller.dialog.visible:
		world.level_change_controller._clear_pending()
	_check(car.enter(actor), "public gate fixture enters a real vehicle", audit)
	_check(await save.change_level(boat) == ERR_UNAVAILABLE, "public departure rejects driving", audit)
	_check(car.exit(), "public gate fixture exits the vehicle", audit)
	actor.global_position = boat.global_position
	for frame in 4:
		await get_tree().physics_frame
	if world.level_change_controller.dialog.visible:
		world.level_change_controller._clear_pending()
	var wire := ItemCreator.create_item_from_id(BARBED_WIRE_PROJECT_ITEM_ID)
	_check(actor.inventory.store_item(wire), "public gate build material fixture", audit)
	var materials: Array[Item] = [wire]
	_check(actor.deploy_controller.start(actor.deploy_controller.catalog.for_key(&"barbed_wire"), materials),
		"public gate fixture starts a real construction preview", audit)
	_check(await save.change_level(boat) == ERR_UNAVAILABLE, "public departure rejects construction preview", audit)
	actor.deploy_controller.cancel()
	_check(save._world == world and FileAccess.get_file_as_bytes(save.slot_path(SLOT)) == old_bytes,
		"all rejected public requests keep the source world and disk untouched", audit)

func _find_invalid(value: Variant, path: String) -> void:
	if not SaveRecord.json_value(value):
		print("LEVEL_CHANGE_INVALID path=%s type=%s value=%s" % [path, typeof(value), value])
	if value is Dictionary:
		for key in value:
			_find_invalid(value[key], "%s.%s" % [path, key])
	elif value is Array:
		for index in value.size():
			_find_invalid(value[index], "%s[%d]" % [path, index])

func _check_carried_status(save: Node, world: GameWorld, audit: Dictionary) -> void:
	var actor := world.player
	_check(actor.progression.add_xp(457.0) and actor.progression.grant_perk(&"runner"), "carry status experience and runner fixture", audit)
	var record := actor.to_dict()
	record.status.values.merge({"health": 67.5, "hunger": 81.25, "thirst": 74.5, "temperature": 48.75,
		"is_bleeding": true, "bleed_remaining": 2.0, "is_sick": true}, true)
	record.status.vitamin_remaining = 45.0
	record.status.vitamin_elapsed = 0.25
	record.progression.energy_remaining = 10.0
	_check(actor.from_dict(record), "carry status fractional values and active effects fixture", audit)
	_check(save.save_slot(SLOT) == OK and await save.load_slot(SLOT) == OK, "ordinary save reload accepts fractional values and effect clocks", audit)
	world = save._world
	actor = world.player
	_check(_values_equivalent(actor.to_dict(), record), "ordinary reload preserves all precision effects and injury deadline", audit)
	world.island_boat.complete_repair()
	_check(await _touch_boat(world), "carry status departure uses a real contact and confirmation", audit)
	world.level_change_controller._confirm(null)
	while save._busy:
		await get_tree().process_frame
	world = save._world
	actor = world.player
	var arrived := actor.to_dict()
	_check(world.ground.level == 1, "carry status reaches the next island", audit)
	_check(arrived.status.values.health == 67.0 and arrived.status.values.hunger == 71.0
		and arrived.status.values.thirst == 64.0 and arrived.status.values.temperature == 48.0,
		"crossing truncates basic values before applying food and water costs", audit)
	_check(arrived.status.vitamin_remaining == 0.0 and arrived.status.vitamin_elapsed == 0.0
		and arrived.progression.energy_remaining == 0.0, "crossing clears vitamin duration accumulation and drink speed duration", audit)
	_check(arrived.progression.learned == record.progression.learned and arrived.progression.experience == record.progression.experience,
		"crossing retains runner perk and experience", audit)
	_check(arrived.status.values.is_sick and arrived.status.values.is_bleeding and arrived.status.values.bleed_remaining == SurvivalStats.NO_BLEED_TIMEOUT,
		"crossing retains infection and bleeding without the old natural stop timer", audit)
	var disk: Dictionary = save.inspect_slot(SLOT).data.world.player
	_check(_values_equivalent(disk, arrived), "arrival first save contains the transformed carried status", audit)
	var health_before := actor.status.health
	actor.status.tick(3.0)
	_check(actor.status.is_bleeding and actor.status.bleed_remaining == SurvivalStats.NO_BLEED_TIMEOUT and actor.status.health <= health_before - 1.5,
		"old injury keeps bleeding beyond its former two second deadline and causes blood loss", audit)
	_check(save.save_slot(SLOT) == OK and await save.load_slot(SLOT) == OK, "untimed bleeding is saveable and reloadable", audit)
	world = save._world
	actor = world.player
	health_before = actor.status.health
	actor.status.tick(3.0)
	_check(actor.status.is_bleeding and actor.status.health <= health_before - 1.5, "reload preserves untimed bleeding and continuing blood loss", audit)
	_check(actor.status.begin_item_use(preload("res://item/res/number_item/bandage.tres"), PlayerStatus.ItemUseKind.BANDAGE),
		"bandage treatment starts for an untimed injury", audit)
	actor.status.tick(3.0)
	_check(not actor.status.is_bleeding, "completed bandage treats the untimed injury", audit)
	actor.status.health = 100.0
	actor.status.start_bleeding()
	actor.status.tick(2.0)
	_check(actor.status.is_bleeding and actor.status.bleed_remaining == 58.0, "fresh injury starts its own natural stop timer", audit)
	actor.status.start_bleeding()
	_check(actor.status.bleed_remaining == 60.0, "another injury resets the fresh natural stop timer", audit)
	actor.status.tick(60.0)
	_check(not actor.status.is_bleeding, "fresh injury still stops naturally after a full minute", audit)
	actor.status.health = 0.75
	world.island_boat.complete_repair()
	_check(save.save_slot(SLOT) == OK, "save the fractional health source before a real deletion failure", audit)
	var source_bytes := FileAccess.get_file_as_bytes(save.slot_path(SLOT))
	var source_globals: Dictionary = save._globals()
	var source_world := world
	var warnings: Array[String] = []
	var on_warning := func(message: String, _tone: StringName): warnings.append(message)
	actor.message_requested.connect(on_warning)
	_check(FileAccess.set_read_only_attribute(save.slot_path(SLOT), true) == OK,
		"make the source slot read only to reject the death commit", audit)
	_check(await _touch_boat(world), "death deletion failure uses the actual confirmation", audit)
	world.level_change_controller._confirm(null)
	while save._busy:
		await get_tree().process_frame
	_check(save._world == source_world and is_instance_valid(source_world) and not source_world.is_queued_for_deletion()
		and save._globals() == source_globals, "death deletion failure preserves the source world and globals", audit)
	_check(FileAccess.get_file_as_bytes(save.slot_path(SLOT)) == source_bytes,
		"death deletion failure preserves the complete source slot", audit)
	_check(not warnings.is_empty() and warnings.back().begins_with("Could not delete the ended run (error ")
		and save.last_message == warnings.back(), "death deletion failure reports its current error to the player", audit)
	_check(actor.status.health == 0.75 and actor.input_enabled and actor.locks.allows(ControlLocks.ALL)
		and not get_tree().paused and save._transition == null and not world.run_menu.is_death_screen,
		"death deletion rollback restores the living source player controls", audit)
	_check(FileAccess.set_read_only_attribute(save.slot_path(SLOT), false) == OK,
		"remove the death commit filesystem fault before retry", audit)
	actor.message_requested.disconnect(on_warning)
	_check(await _touch_boat(world), "subunit health departure opens via the real confirmation", audit)
	var departed_world := world
	world.level_change_controller._confirm(null)
	while save._busy:
		await get_tree().process_frame
	for frame in 3:
		await get_tree().process_frame
	world = save._world
	_check(world != departed_world and world.ground.level == 2 and world.player.status.health == 0.0,
		"subunit health truncates to zero on the destination island", audit)
	_check(world.run_menu.is_death_screen and not world.player.input_enabled and not save.has_slot(SLOT),
		"zero health arrival settles permanent death and removes the old continue slot", audit)
