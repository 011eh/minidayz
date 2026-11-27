extends Node

const Support = preload("res://dev_res/verify/verify_support.gd")
const OUTPUT := "res://dev_res/verify/out/modes/"
const BREACH_SLOT := 17006
const POSE_SLOT := 17016
const POSE_OBSTACLE_OFFSET := Vector2(200, 200)
const POSE_OBSTACLE_SIZE := Vector2(100, 20)
const POSE_APPROACH_OFFSET := Vector2(0, -50)
const SHOOTER_DROP_SAMPLES := 48
const EXPECTED_CARRIED_GUN_MIN_DURABILITY := 10.0
const EXPECTED_CARRIED_GUN_MAX_DURABILITY := 30.0
const INACTIVE_WAVE_BUTTON := 0
const NEXT_WAVE_BUTTON_OFFSET := 2
const REPLAY_WORLD_SEED := 1
const REPLAY_SECOND_WORLD_SEED := 31
const REPLAY_THIRD_WORLD_SEED := 763
const ADDITIONAL_WORLD_SEEDS := [2, 3, 4, 5, 6, 7, 8]
const MIXED_COMPLETED_WAVE := 2
const SPAWN_MATCH_EPSILON := 0.00001
const EXPECTED_MIXED_WAVE_NORMAL_COUNT := 6
const EXPECTED_MIXED_WAVE_FAST_COUNT := 4
const EXPECTED_MAP_SIZE := Vector2(3060, 3060)
const EXPECTED_MAP_TILES := 51
const EXPECTED_ROAD_CENTER_TILES := [25, 26]
const EXPECTED_BUTTON_CENTER := Vector2(1530, 1530)
const EXPECTED_PLAYER_SPAWN_OFFSET := Vector2(-23, -21)
const EXPECTED_SOURCE_OFFSETS := [Vector2(9, -941), Vector2(-1016, 0), Vector2(10, 887), Vector2(898, 0)]
const EXPECTED_SUPPLY_DROP_OFFSET := Vector2(69, 0)
const EXPECTED_WEAPON_DROP_OFFSET := Vector2(-80, 0)
const EXPECTED_SPAWN_MAX_DISTANCE := 900.0
const EXPECTED_SPAWN_MIN_DISTANCE := -50.0
const EXPECTED_SPAWN_ANGLE_SPREAD := PI / 6.0
var _failed := false
var _name := ""

func run(args: Dictionary, engine_log: Support.EngineLog) -> Dictionary:
	var entries := {}
	var roster_cases: Node = load("res://dev_res/verify/gameplay_roster.gd").new()
	add_child(roster_cases)
	roster_cases.register(self, entries)
	var character_cases: Node = load("res://dev_res/verify/gameplay_characters.gd").new()
	add_child(character_cases)
	character_cases.register(self, entries)
	var spawn_cases: Node = load("res://dev_res/verify/gameplay_spawn_modes.gd").new()
	add_child(spawn_cases)
	spawn_cases.register(self, entries)
	var radiation_cases: Node = load("res://dev_res/verify/gameplay_radiation.gd").new()
	add_child(radiation_cases)
	radiation_cases.register(self, entries)
	var casual_cases: Node = load("res://dev_res/verify/gameplay_casual.gd").new()
	add_child(casual_cases)
	casual_cases.register(self, entries)
	var menu_cases: Node = load("res://dev_res/verify/gameplay_menu.gd").new()
	add_child(menu_cases)
	menu_cases.register(self, entries)
	entries["breach_world_wave_and_active_record_restore"] = _breach_world
	entries["breach_slot_wave_and_airdrop_round_trips"] = _breach_slot_round_trips
	entries["breach_button_and_two_wave_cycles"] = _breach_button_waves
	entries["breach_preserves_temperature_bleeding_regeneration_and_infection"] = _breach_status_rules
	entries["breach_hud_binding_lifecycle"] = _breach_hud_binding
	entries["breach_medical_crate_delivers_three_bandages"] = _breach_medical_crate
	entries["breach_start_transaction_failures_and_retry"] = _breach_start_transaction
	entries["breach_controller_world_rebinding"] = _breach_controller_rebinding
	entries["breach_record_cross_field_consistency"] = _breach_record_consistency
	entries["breach_ground_regeneration_preserves_wave"] = _breach_ground_regeneration
	entries["breach_retained_world_membership"] = _breach_retained_membership
	entries["breach_road_seams_spawn_anchor_and_debug_visibility"] = _breach_geometry
	entries["breach_spawn_randomness_replay_and_mixed_quota"] = _breach_spawn_randomness
	entries["breach_layout_record_and_transformed_queries"] = _breach_layout_queries
	entries["breach_saved_contact_pose_round_trips"] = _breach_contact_pose
	entries["breach_shooter_equipment_and_random_drop_gate"] = _breach_shooter_drops
	entries["breach_reward_transaction_retry_and_pause"] = _breach_reward_transaction
	entries["breach_wave_messages_and_hud_rebinding"] = _breach_wave_messages
	if args.has("--list"):
		var listed := 0
		for name in entries:
			if args.has("--case") and not args["--case"] in name:
				continue
			print("REGISTERED_CASE=" + name)
			listed += 1
		roster_cases.free()
		character_cases.free()
		spawn_cases.free()
		radiation_cases.free()
		casual_cases.free()
		menu_cases.free()
		return {"cases": listed, "failed": 0}
	var config_before := GameConfig.to_dict()
	var clock_before := TimeSystem.to_dict()
	var weather_before := WeatherSystem.to_dict()
	var clock_processing_before := TimeSystem.is_physics_processing()
	var account_before := CharacterRoster.to_dict()
	var account_path_before := CharacterRoster._profile_path
	var account_blocked_before := CharacterRoster._storage_blocked
	var account_message_before := CharacterRoster.last_message
	var count := 0
	var failed := 0
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	var account_path := OUTPUT + "menu_account.json"
	if JsonStore.write_record(account_path, {"version": CharacterUnlocks.VERSION, "unlocked": []}) != OK \
			or CharacterRoster.load_profile(account_path) != OK:
		return {"cases": 0, "failed": 1}
	TimeSystem.set_physics_process(false)
	for name in entries:
		if args.has("--case") and not args["--case"] in name:
			continue
		count += 1
		_name = name
		_failed = false
		await entries[name].call()
		for event in engine_log.take_events():
			if event.type != Logger.ERROR_TYPE_WARNING:
				_check(false, "ENGINE " + event.message)
		failed += int(_failed)
		print("CASE=%s RESULT=%s" % [name, "FAIL" if _failed else "PASS"])
	GameConfig.from_dict(config_before)
	TimeSystem.from_dict(clock_before)
	WeatherSystem.from_dict(weather_before)
	TimeSystem.set_physics_process(clock_processing_before)
	CharacterRoster.from_dict(account_before)
	CharacterRoster._profile_path = account_path_before
	CharacterRoster._storage_blocked = account_blocked_before
	CharacterRoster.last_message = account_message_before
	roster_cases.free()
	character_cases.free()
	spawn_cases.free()
	radiation_cases.free()
	casual_cases.free()
	menu_cases.free()
	return {"cases": count, "failed": failed + int(count == 0)}

func _pose_fixture_added(node: Node) -> void:
	if not node is GameWorld:
		return
	var barrier := StaticBody2D.new()
	barrier.name = &"SavedPoseObstacle"
	barrier.collision_layer = PhysicsLayers.WORLD
	barrier.collision_mask = 0
	barrier.position = EXPECTED_BUTTON_CENTER + POSE_OBSTACLE_OFFSET
	var collision := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = POSE_OBSTACLE_SIZE
	collision.shape = shape
	barrier.add_child(collision)
	node.get_node("Entities").add_child(barrier)

func _breach_contact_pose() -> void:
	get_tree().node_added.connect(_pose_fixture_added)
	SaveSystem.world_changed.connect(_freeze_breach_world)
	var config := {"difficulty": GameConfig.Difficulty.VETERAN, "game_mode": GameConfig.GameMode.TARGET_DROP,
		"map_seed": "1", "level": 0, "density": GameConfig.SurvivalDensity.START,
		"character_id": CharacterProfile.WHITE_ID}
	_check(await SaveSystem.start_new_run(config, POSE_SLOT) == OK, "contact pose uses the public new-run flow")
	var world := get_tree().current_scene as GameWorld
	_check(world.breach_controller.press_button(), "contact pose starts a complete wave")
	_freeze_breach_world(world)
	var creature := world.creature_spawner.creatures()[0]
	var obstacle := EXPECTED_BUTTON_CENTER + POSE_OBSTACLE_OFFSET
	creature.global_position = obstacle + POSE_APPROACH_OFFSET
	await _frames(2)
	var contact := creature.move_and_collide(-POSE_APPROACH_OFFSET)
	_check(contact != null, "the saved pose is reached by actual physical contact")
	var expected: Dictionary = JSON.parse_string(JSON.stringify(world.breach_controller.to_dict()))
	_check(world.creature_spawner._blocked(creature.global_position), "new-spawn clearance rejects this legal existing pose")
	var alive_before := world.creature_spawner.creatures().size()
	_check(world.creature_spawner.restore(BreachWaveController.NORMAL, obstacle, 0) == null,
		"pose restoration rejects actual shape penetration into an obstacle")
	_check(world.creature_spawner.restore(BreachWaveController.NORMAL, EXPECTED_MAP_SIZE + Vector2.ONE, 0) == null,
		"pose restoration rejects positions outside the owning map")
	_check(world.creature_spawner.restore(BreachWaveController.NORMAL, Vector2(NAN, 0), 0) == null,
		"pose restoration rejects nonfinite positions")
	var owned_entities := world.creature_spawner.entities
	var foreign_entities := Node2D.new()
	add_child(foreign_entities)
	world.creature_spawner.entities = foreign_entities
	_check(world.creature_spawner.restore(BreachWaveController.NORMAL, creature.global_position, 0) == null,
		"pose restoration rejects an entity root outside its world")
	world.creature_spawner.entities = owned_entities
	foreign_entities.queue_free()
	_check(world.creature_spawner.creatures().size() == alive_before, "rejected poses leave the living population unchanged")
	_check(SaveSystem.save_slot(POSE_SLOT) == OK, "physical contact pose saves through the public slot API")
	var original_bytes := FileAccess.get_file_as_bytes(SaveSystem.slot_path(POSE_SLOT))
	for cycle in 2:
		var loaded := await SaveSystem.load_slot(POSE_SLOT)
		_check(loaded == OK, "a legal contact pose loads through complete world reconstruction")
		if loaded != OK:
			break
		world = get_tree().current_scene as GameWorld
		_check(JSON.parse_string(JSON.stringify(world.breach_controller.to_dict())) == expected,
			"restored contact pose preserves exact position health facing and random state")
		_check(SaveSystem.save_slot(POSE_SLOT) == OK, "restored contact pose saves again")
		var equal := FileAccess.get_file_as_bytes(SaveSystem.slot_path(POSE_SLOT)) == original_bytes
		_check(equal, "contact pose slot remains byte stable")
		print("CONTACT_POSE round=%d bytes_identical=%s" % [cycle + 1, equal])
	await SaveSystem.return_to_menu(false)
	_check(SaveSystem.delete_slot(POSE_SLOT) == OK, "contact pose slot is removed")
	SaveSystem.active_slot = SaveSystem.DEFAULT_SLOT
	SaveSystem.world_changed.disconnect(_freeze_breach_world)
	get_tree().node_added.disconnect(_pose_fixture_added)
	await _frames(3)

func _breach_shooter_drops() -> void:
	var world := await _world(GameConfig.GameMode.TARGET_DROP)
	_freeze_breach_world(world)
	var at := world.player.global_position + Vector2(100, 0)
	var loaded_samples := 0
	var unloaded_samples := 0
	var bonus_samples := 0
	for index in SHOOTER_DROP_SAMPLES:
		var shooter := world.creature_spawner.spawn(BreachWaveController.SHOOTER, at, true, index)
		_check(shooter != null and shooter.weapon != null, "a shooter is created with its carried weapon")
		if shooter == null:
			continue
		shooter.set_physics_process(false)
		var before := world.loot_service._ground_items()
		shooter.kill(world.player)
		var guns: Array[RangedWeapon] = []
		var bonus := 0
		for item in world.loot_service._ground_items():
			if item in before:
				continue
			_check(item.global_position == at + CreatureBody.DROP_OFFSET, "shooter equipment lands beneath its corpse")
			if item.instance is RangedWeapon:
				guns.append(item.instance)
			else:
				_check(item.instance.get_item_id() == shooter.weapon.bonus_ammo_item_id, "extra ammunition matches the carried weapon")
				bonus += 1
		_check(guns.size() == 1, "each armed shooter drops exactly its carried gun in Breach")
		if guns.size() == 1:
			var gun := guns[0]
			_check(gun.get_item_id() == shooter.weapon.weapon_item_id \
				and gun.durability >= EXPECTED_CARRIED_GUN_MIN_DURABILITY and gun.durability <= EXPECTED_CARRIED_GUN_MAX_DURABILITY,
				"carried gun identity and worn durability are preserved")
			_check(gun.get_round_count() >= 0 and gun.get_round_count() <= shooter.weapon.mag_drop_max,
				"carried gun ammunition respects its weapon-specific range")
			loaded_samples += int(gun.get_round_count() > 0)
			unloaded_samples += int(gun.get_round_count() == 0)
		bonus_samples += bonus
	_check(loaded_samples > 0 and unloaded_samples > 0 and bonus_samples > 0 and bonus_samples < SHOOTER_DROP_SAMPLES,
		"seeded deaths exercise loaded empty and independent extra-ammunition outcomes")
	for mode in [GameConfig.GameMode.TARGET_DROP, GameConfig.GameMode.NORMAL]:
		GameConfig.game_mode = mode
		var ordinary := BreachWaveController.NORMAL.duplicate(true) as CreatureResource
		ordinary.drop_chance = 1.0
		for index in 3:
			var creature := world.creature_spawner.spawn(ordinary, at, true, index)
			creature.set_physics_process(false)
			var before := world.loot_service._ground_items().size()
			creature.kill(world.player)
			_check(world.loot_service._ground_items().size() - before == int(mode == GameConfig.GameMode.NORMAL),
				"ordinary random loot follows the mode gate while normal survival still drops")
	print("SHOOTER_DROPS samples=%d loaded=%d empty=%d bonus=%d" % [SHOOTER_DROP_SAMPLES, loaded_samples, unloaded_samples, bonus_samples])
	world.queue_free()
	await _frames(3)

func _breach_geometry() -> void:
	var world := await _world(GameConfig.GameMode.TARGET_DROP)
	_freeze_breach_world(world)
	var layout := world.breach_world
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(get_viewport().get_texture().get_image().save_png(OUTPUT + "breach_initial_spawn.png") == OK, "initial spawn screenshot is written")
		var initial_position := world.player.global_position
		world.player.global_position = layout.spawn_positions_global()[0]
		var camera := world.player.get_node("Camera2D") as Camera2D
		camera.reset_smoothing()
		camera.force_update_scroll()
		await _frames(3)
		await RenderingServer.frame_post_draw
		_check(get_viewport().get_texture().get_image().save_png(OUTPUT + "breach_source_camera.png") == OK, "ordinary camera screenshot near a wave source is written")
		layout.set("debug_draw_layout", true)
		await RenderingServer.frame_post_draw
		_check(get_viewport().get_texture().get_image().save_png(OUTPUT + "breach_source_camera_debug.png") == OK, "explicit layout debugging screenshot is written")
		layout.set("debug_draw_layout", false)
		world.player.global_position = initial_position
	_check(world.player.global_position == layout.center_global() + EXPECTED_PLAYER_SPAWN_OFFSET,
		"initial player and button preserve their distinct relative anchors")
	_check(layout.get("debug_draw_layout") is bool and not layout.get("debug_draw_layout"), "layout helpers are hidden during ordinary play")
	var expected_sources := EXPECTED_SOURCE_OFFSETS
	for index in expected_sources.size():
		_check(layout.spawn_positions_global()[index] == layout.center_global() + expected_sources[index], "wave source preserves its directional anchor relative to the button")
	for axis in range(2):
		for along in EXPECTED_MAP_TILES:
			for across in EXPECTED_ROAD_CENTER_TILES:
				var cell := Vector2i(along, across) if axis == 0 else Vector2i(across, along)
				_check(world.ground.pavement_cells.has(cell), "all four road seams remain continuously paved at %s" % cell)
	var supply_group := AirdropTable.DropGroup.MEDICAL
	var weapon_group := AirdropTable.DropGroup.ADVANCED_WEAPONS
	world._drop_breach_supplies(supply_group, weapon_group)
	var crates := world.airdrop_system.active_crates()
	_check(crates.size() == 2, "a reward produces two actual crate entities")
	if crates.size() == 2:
		_check(crates[0].group == supply_group and crates[0].global_position == layout.center_global() + EXPECTED_SUPPLY_DROP_OFFSET,
			"medical supply crate lands east of the button")
		_check(crates[1].group == weapon_group and crates[1].global_position == layout.center_global() + EXPECTED_WEAPON_DROP_OFFSET,
			"advanced weapon crate lands west of the button")
	world.queue_free()
	await _frames(3)

func _breach_spawn_randomness() -> void:
	var first_positions: Array[Vector2] = []
	var samples: Array = []
	var origins := {}
	for world_seed in [REPLAY_WORLD_SEED, REPLAY_SECOND_WORLD_SEED, REPLAY_THIRD_WORLD_SEED,
		REPLAY_WORLD_SEED] + ADDITIONAL_WORLD_SEEDS:
		var world := await _world(GameConfig.GameMode.TARGET_DROP)
		_freeze_breach_world(world)
		world.ground.world_seed = world_seed
		var controller := world.breach_controller
		var positions: Array[Vector2] = []
		_check(controller.press_button(), "randomized first wave starts with its full quota")
		for creature in world.creature_spawner.creatures():
			creature.set_physics_process(false)
			positions.append(creature.global_position)
			_check(world.creature_spawner.world_bounds.has_point(creature.global_position), "random spawn lies within the actual world bounds")
			var matches_source := false
			var source_directions := [Vector2.UP, Vector2.LEFT, Vector2.DOWN, Vector2.RIGHT]
			for source_index in controller.spawn_positions.size():
				var source: Vector2 = controller.spawn_positions[source_index]
				var offset: Vector2 = creature.global_position - source
				var outward: Vector2 = source_directions[source_index]
				var distance := offset.length()
				var along := offset.dot(outward)
				var angle := absf(outward.angle_to(offset))
				if distance <= EXPECTED_SPAWN_MAX_DISTANCE and (angle <= EXPECTED_SPAWN_ANGLE_SPREAD + SPAWN_MATCH_EPSILON \
					or (along < 0.0 and distance <= absf(EXPECTED_SPAWN_MIN_DISTANCE) \
					and angle >= PI - EXPECTED_SPAWN_ANGLE_SPREAD - SPAWN_MATCH_EPSILON)):
					matches_source = true
					origins[source] = true
			_check(matches_source, "each spawn follows an outward source cone and named distance range")
			creature.kill()
		_check(positions.size() == 2, "first wave retains both ordinary zombies")
		if samples.is_empty():
			first_positions = positions.duplicate()
		elif world_seed == REPLAY_WORLD_SEED and samples.size() == 3:
			_check(positions == first_positions, "equal world seed and cumulative wave replay identical positions")
		samples.append(positions)
		await _frames(2)
		controller.tick(0.1)
		var record := {"wave_number": MIXED_COMPLETED_WAVE, "active_wave": MIXED_COMPLETED_WAVE,
			"multiplier": 1, "preparing": true,
			"button_type": MIXED_COMPLETED_WAVE + BreachWaveController.NEXT_WAVE_BUTTON_OFFSET,
			"active_creatures": []}
		_check(controller.from_dict(record) and controller.press_button(), "mixed wave starts after a valid preparation record")
		var counts := {}
		var distinct := {}
		for creature in world.creature_spawner.creatures():
			creature.set_physics_process(false)
			counts[creature.resource.id] = int(counts.get(creature.resource.id, 0)) + 1
			distinct[creature.global_position] = true
		_check(counts == {&"zed_normal": EXPECTED_MIXED_WAVE_NORMAL_COUNT, &"zed_fast": EXPECTED_MIXED_WAVE_FAST_COUNT},
			"mixed wave has the independently expected ordinary and fast quotas")
		_check(distinct.size() == EXPECTED_MIXED_WAVE_NORMAL_COUNT + EXPECTED_MIXED_WAVE_FAST_COUNT,
			"mixed species do not reuse the same coordinate sequence")
		print("BREACH_RANDOM seed=%d first=%s mixed_distinct=%d" % [world_seed, positions, distinct.size()])
		world.queue_free()
		await _frames(3)
	_check(samples[0] != samples[1] and samples[1] != samples[2], "different seeds change the first-wave positions")
	_check(origins.size() == 4, "first waves across seeds can select all four independent sources")

func _breach_layout_queries() -> void:
	var layout := load("res://game/breach_world.tscn").instantiate() as BreachWorld
	add_child(layout)
	layout.position = Vector2(100, 200)
	layout.rotation = PI / 3.0
	layout.scale = Vector2(1.5, 0.75)
	_check(layout.center_global().is_equal_approx(layout.to_global(EXPECTED_BUTTON_CENTER)), "center query applies the complete node transform")
	_check(layout.contains_position(layout.to_global(Vector2(100, 200))), "containment query accepts a transformed interior point")
	_check(not layout.contains_position(layout.to_global(Vector2(-1, 200))), "containment query rejects a transformed exterior point")
	for index in layout.spawn_positions.size():
		_check(layout.spawn_positions_global()[index].is_equal_approx(layout.to_global(layout.spawn_positions[index])), "source query applies rotation scale and translation")
	_check(BreachWorld.valid_record(layout.to_dict()), "canonical fixed layout record is valid")
	for invalid in [["bad", 0, EXPECTED_MAP_SIZE.x, EXPECTED_MAP_SIZE.y],
		[0, 0, INF, EXPECTED_MAP_SIZE.y], [0, 0, EXPECTED_MAP_SIZE.x, NAN],
		[0, 0, EXPECTED_MAP_SIZE.x + 1, EXPECTED_MAP_SIZE.y],
		[1, 0, EXPECTED_MAP_SIZE.x, EXPECTED_MAP_SIZE.y]]:
		_check(not BreachWorld.valid_record({"zone": invalid}), "layout rejects invalid types nonfinite values and noncanonical dimensions")
	layout.queue_free()
	await _frames(3)

func _breach_start_transaction() -> void:
	var world := await _world(GameConfig.GameMode.TARGET_DROP)
	_freeze_breach_world(world)
	var controller := world.breach_controller
	var positions := controller.spawn_positions.duplicate()
	var record := controller.to_dict()
	var rng_before := world.creature_spawner.rng.state
	world.player.status.hunger = 11.0
	world.player.status.thirst = 12.0
	world.player.status.temperature = 13.0
	world.player.status.is_sick = true
	var changes := [0, 0]
	controller.state_changed.connect(func(): changes[0] += 1)
	controller.wave_started.connect(func(_wave, _multiplier, _count): changes[1] += 1)
	for values in [[Vector2(-3000, -3000)], [positions[0], Vector2(-3000, -3000)]]:
		var points: Array[Vector2] = []
		points.assign(values)
		controller.set_spawn_positions(points)
		_check(not controller.press_button(), "incomplete spawning rejects the complete wave transaction")
		_check(controller.to_dict() == record, "failed wave preserves counts button and preparation state")
		_check(world.player.status.hunger == 11.0 and world.player.status.thirst == 12.0 \
			and world.player.status.temperature == 13.0 and world.player.status.is_sick,
			"failed wave preserves survival status")
		_check(world.creature_spawner.creatures().is_empty(), "failed wave rolls back partially created creatures")
		_check(world.creature_spawner.rng.state == rng_before, "failed wave preserves its retry random state")
		_check(changes == [0, 0], "failed wave emits no state or started notifications")
		await _frames(2)
	controller.set_spawn_positions(positions)
	get_tree().paused = true
	_check(not controller.press_button(), "paused public action cannot start a wave")
	controller.tick(1.0)
	_check(controller.to_dict() == record, "paused public tick preserves the wave")
	get_tree().paused = false
	_check(controller.press_button() and controller.wave_number == 1 \
		and world.creature_spawner.creatures().size() == 2, "successful retry starts the first full wave")
	world.queue_free()
	await _frames(3)

func _breach_controller_rebinding() -> void:
	var first := await _world(GameConfig.GameMode.TARGET_DROP)
	_freeze_breach_world(first)
	var second := await _world(GameConfig.GameMode.TARGET_DROP)
	_freeze_breach_world(second)
	var controller := first.breach_controller
	var old_bus := first.get_node("NoiseBus") as NoiseBus
	var new_bus := second.get_node("NoiseBus") as NoiseBus
	controller.setup(second, second.creature_spawner, second.player, second.breach_world.center_global())
	_check(controller.world == second and controller.player == second.player, "preparing controller binds the new world")
	_check(not first.creature_spawner.creature_spawned.is_connected(controller._on_creature_spawned) \
		and not first.creature_killed.is_connected(controller._on_world_creature_killed), "rebinding disconnects old creature endpoints")
	_check(not controller.noise_requested.is_connected(old_bus.emit_noise) \
		and controller.noise_requested.is_connected(new_bus.emit_noise), "rebinding routes center noise to the current world")
	controller.setup(second, second.creature_spawner, second.player, controller.center)
	_check(controller.noise_requested.get_connections().size() == 1, "repeating a binding keeps one noise endpoint")
	_check(controller.press_button(), "new world binding starts a complete wave")
	var before := controller.to_dict()
	controller.setup(first, first.creature_spawner, first.player, first.breach_world.center_global())
	_check(controller.world == second and controller.to_dict() == before, "active wave rejects migration to another world")
	first.queue_free()
	second.queue_free()
	await _frames(3)

func _breach_record_consistency() -> void:
	var controller := BreachWaveController.new()
	var initial := controller.to_dict()
	for changes in [{"wave_number": 12}, {"multiplier": 2}, {"active_wave": 1},
		{"button_type": 3}, {"preparing": false}]:
		var bad := initial.duplicate(true)
		bad.merge(changes, true)
		_check(not BreachWaveController.valid_record(bad), "inconsistent wave fields are rejected before restoration")
		_check(not controller.from_dict(bad) and controller.to_dict() == initial, "invalid wave restoration leaves original state intact")
	for number in range(1, 19):
		var active := (number - 1) % BreachWaveController.WAVE_COUNT + 1
		var cycle := floori(float(number - 1) / BreachWaveController.WAVE_COUNT) + 1
		for preparing in [false, true]:
			var record := {"wave_number": number, "active_wave": active, "multiplier": cycle,
				"preparing": preparing, "button_type": INACTIVE_WAVE_BUTTON, "active_creatures": []}
			if preparing:
				record.button_type = active + NEXT_WAVE_BUTTON_OFFSET
				if active == BreachWaveController.WAVE_COUNT:
					record.multiplier += 1
			_check(BreachWaveController.valid_record(record), "consistent cyclic state including transient zero survivors remains valid")
	controller.free()
	var world := await _world(GameConfig.GameMode.TARGET_DROP)
	_freeze_breach_world(world)
	var empty_world := world.to_dict()
	empty_world.breach = {}
	var detached := load("res://world.tscn").instantiate() as GameWorld
	_check(not detached.from_dict(empty_world), "Breach world rejects missing wave state")
	detached.free()
	world.queue_free()
	await _frames(3)

func _breach_ground_regeneration() -> void:
	var world := await _world(GameConfig.GameMode.TARGET_DROP)
	_freeze_breach_world(world)
	var controller := world.breach_controller
	_check(controller.press_button(), "wave starts before fixed ground regeneration")
	for creature in world.creature_spawner.creatures():
		creature.set_physics_process(false)
	var before := controller.to_dict()
	world.ground.regenerate()
	world.refresh_event_sites()
	_check(is_instance_valid(world.breach_world) and world.breach_world == world.ground.fixed_layout,
		"regenerated ground updates the world layout reference")
	_check(world.breach_controller == controller and controller.to_dict() == before, "ground regeneration preserves the same active controller and members")
	_check(world.breach_world.wave_button.controller == controller and not world.breach_world.wave_button.can_interact(),
		"fresh layout button follows the active wave")
	for creature in world.creature_spawner.creatures():
		creature.remove_quietly()
	controller.tick(0.1)
	world.ground.regenerate()
	world.refresh_event_sites()
	_check(world.breach_world.wave_button.can_interact(), "preparing regenerated button is interactable")
	world.breach_world.wave_button.interact(world.player)
	_check(controller.wave_number == 2 and not controller.preparing, "regenerated button starts the next wave")
	world.queue_free()
	await _frames(3)

func _breach_retained_membership() -> void:
	var world := await _world(GameConfig.GameMode.TARGET_DROP)
	_freeze_breach_world(world)
	var controller := world.breach_controller
	_check(controller.press_button(), "retained world starts a wave")
	var members := world.creature_spawner.creatures()
	for creature in members:
		creature.set_physics_process(false)
	var host := world.get_parent()
	host.remove_child(world)
	host.add_child(world)
	await _frames(2)
	controller.tick(0.1)
	_check(not controller.preparing and controller.to_dict().active_creatures.size() == members.size()
		and world.airdrop_system.crates.is_empty(), "world reentry retains living membership without rewards")
	for creature in members:
		creature.remove_quietly()
	await _frames(2)
	controller.tick(0.1)
	_check(controller.preparing and world.airdrop_system.crates.size() == 2, "permanent member removal after reentry clears exactly once")
	world.queue_free()
	await _frames(3)

func _breach_reward_transaction() -> void:
	for failure in ["paused", "service_disabled", "missing_second_table", "last_crate_id"]:
		var world := await _world(GameConfig.GameMode.TARGET_DROP)
		_freeze_breach_world(world)
		var controller := world.breach_controller
		var system := world.airdrop_system
		var groups := [AirdropTable.DropGroup.WEAPONS_AMMO, AirdropTable.DropGroup.ELITE_WEAPONS]
		var second_table: AirdropTable = system.tables[groups[1]]
		if failure == "last_crate_id":
			var exhausted := system.to_dict()
			exhausted.next_id = AirdropCrate.MAX_CRATE_ID
			_check(system.from_dict(exhausted), "last available crate id is a valid saved state")
		_check(controller.press_button(), "wave starts before the reward service becomes unavailable")
		for creature in world.creature_spawner.creatures():
			creature.set_physics_process(false)
			creature.kill()
		var pending := controller.to_dict()
		var before := system.to_dict()
		var notifications := [0, 0]
		controller.wave_cleared.connect(func(_wave): notifications[0] += 1)
		system.crates_changed.connect(func(): notifications[1] += 1)
		match failure:
			"paused": get_tree().paused = true
			"service_disabled": world.loot_service.process_mode = Node.PROCESS_MODE_DISABLED
			"missing_second_table": system.tables.erase(groups[1])
		controller.tick(1.0)
		_check(controller.to_dict() == pending and not controller.preparing,
			"unavailable rewards preserve the pending wave including its zero survivors")
		_check(system.to_dict() == before and system.crates.is_empty(),
			"failed pair creates no first crate and preserves ids and random state")
		_check(notifications == [0, 0], "failed pair emits no reward or clear notification")
		_check(not world.breach_world.wave_button.visible, "reward failure keeps the next-wave button hidden")
		get_tree().paused = false
		world.loot_service.process_mode = Node.PROCESS_MODE_INHERIT
		system.tables[groups[1]] = second_table
		if failure == "last_crate_id":
			before.next_id = 1
			_check(system.from_dict(before), "reward capacity can be restored before retry")
			notifications[1] = 0
		_check(controller.from_dict(pending), "pending zero-survivor wave round trips before reward retry")
		var observed_pair_sizes: Array[int] = []
		var observer := func():
			observed_pair_sizes.append(system.crates.size())
			controller.tick(0.1)
		system.crates_changed.connect(observer)
		controller.tick(0.1)
		_check(controller.preparing and system.crates.size() == 2,
			"restored service commits exactly two crates and completes the waiting wave")
		_check(notifications == [1, 1] and observed_pair_sizes == [2],
			"observers see the complete pair and nested tick cannot duplicate rewards")
		controller.tick(0.1)
		_check(system.crates.size() == 2 and notifications == [1, 1], "completed reward never repeats")
		print("BREACH_REWARD failure=%s preparing=%s crates=%d notifications=%s" %
			[failure, controller.preparing, system.crates.size(), notifications])
		world.queue_free()
		await _frames(3)

func _breach_wave_messages() -> void:
	var world := await _world(GameConfig.GameMode.TARGET_DROP)
	_freeze_breach_world(world)
	var controller := world.breach_controller
	var hud := world.breach_hud
	var messages: Array[String] = []
	var log: FloatingLog = world.player.floating_log
	log.message_shown.connect(func(message, _tone): messages.append(message))
	var locale := TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	hud.setup(null)
	controller.wave_started.emit(1, 1, 2)
	controller.wave_cleared.emit(1)
	_check(messages.is_empty(), "unbound HUD consumes no combat notifications")
	hud.setup(controller)
	hud.setup(controller)
	_check(controller.press_button(), "message scenario starts a real wave")
	_check(messages == ["Incoming wave (Wave 1)"], "starting shows one translated incoming-wave message")
	var table: AirdropTable = world.airdrop_system.tables[AirdropTable.DropGroup.ELITE_WEAPONS]
	world.airdrop_system.tables.erase(AirdropTable.DropGroup.ELITE_WEAPONS)
	for creature in world.creature_spawner.creatures():
		creature.kill()
	controller.tick(0.1)
	_check(messages.size() == 1, "failed rewards do not announce supplies")
	world.airdrop_system.tables[AirdropTable.DropGroup.ELITE_WEAPONS] = table
	controller.tick(0.1)
	_check(messages == ["Incoming wave (Wave 1)", "Area clear, supply drop in your area."],
		"successful clear informs the actual player of nearby supplies exactly once")
	_check(hud.hint.text == "Press to start the next wave", "persistent hint remains ready after the one-time message")
	var record := controller.to_dict()
	_check(controller.from_dict(record), "preparing wave can be restored without replaying messages")
	_check(messages.size() == 2, "restore and state refresh never replay combat notifications")
	TranslationServer.set_locale("zh")
	_check(controller.press_button(), "translated next wave starts")
	_check(not messages.is_empty() and messages.back() == "感染者来袭（第 2 波）", "incoming-wave message uses Chinese and the cumulative number")
	for creature in world.creature_spawner.creatures():
		creature.kill()
	controller.tick(0.1)
	_check(not messages.is_empty() and messages.back() == "区域已清空，补给空投已到达附近。", "clear message uses the Chinese supply translation")
	TranslationServer.set_locale(locale)
	print("BREACH_MESSAGES shown=%s" % [messages])
	world.queue_free()
	await _frames(3)

func _breach_hud_binding() -> void:
	var hud := preload("res://gui/breach_hud.tscn").instantiate() as BreachHUD
	add_child(hud)
	var first := BreachWaveController.new()
	first.set_physics_process(false)
	add_child(first)
	hud.setup(first)
	_check(hud.visible, "bound wave HUD is visible")
	hud.setup(null)
	_check(not hud.visible, "empty binding hides the wave HUD immediately")
	_check(not first.state_changed.is_connected(hud.refresh), "empty binding disconnects the old controller")
	var second := BreachWaveController.new()
	second.set_physics_process(false)
	add_child(second)
	hud.setup(second)
	_check(hud.visible and hud.controller == second, "wave HUD binds a replacement controller")
	second.free()
	_check(not hud.visible, "controller removal immediately hides the wave HUD")
	hud.setup(first)
	_check(hud.visible and hud.controller == first, "wave HUD rebinds after its previous controller was freed")
	hud.free()
	first.free()

func _breach_medical_crate() -> void:
	var world := await _world(GameConfig.GameMode.TARGET_DROP)
	_freeze_breach_world(world)
	var crate := world.airdrop_system.drop(world.player.global_position, AirdropTable.DropGroup.MEDICAL)
	_check(crate != null, "medical supply crate is created")
	if crate != null:
		world.airdrop_system.tick(AirdropCrate.DESCENT_SECONDS)
		await _frames(3)
		_check(crate.opened, "medical supply crate opens through its real contact gate")
		var bandages := 0
		var names: Array[String] = []
		for node in world.entities.get_children():
			if not node is WorldItem:
				continue
			var item: Item = node.instance
			names.append(str(item.get_item_name()))
			if item.get_item_name() == &"Bandage" and item is NumberItem:
				bandages += item.number
		_check(bandages == 3, "medical supply crate delivers three usable bandage units")
		_check(names.size() == 4 and names.has("Blood Bag") and names.has("Saline Bag") \
			and names.has("Energy Drink") and not names.has("Sewing Kit"), "medical supply crate contains the four expected item types")
		print("MEDICAL_CRATE bandage_units=%d items=%s" % [bandages, names])
	world.queue_free()
	await _frames(3)

func _breach_world() -> void:
	var world := await _world(GameConfig.GameMode.TARGET_DROP)
	_check(world.breach_controller != null and world.breach_world != null,
		"Breach world installs its controller and zone")
	var controller := world.breach_controller
	_check(world.ground.grid.size_in_blocks == 3 and not world.ground.grid.is_in_grid(Vector2i(3, 0)),
		"Breach generated grid ends after three blocks on each axis")
	_check(world.ground.locations_root.get_child_count() == 9 and world.ground.grid.feature_snapshot().is_empty(),
		"Breach generates exactly nine dedicated templates without ordinary event sites")
	_check(world.ground.pavement_cells.size() == 200, "Breach center cross and four two-tile pavement strips match the fixed layout")
	var decorated_blocks: Dictionary[Vector2i, bool] = {}
	for cell in world.ground.decoration_layer.get_used_cells():
		decorated_blocks[Vector2i(cell / DecorationScatterer.DECO_BLOCK_SIZE)] = true
	_check(decorated_blocks.size() == 4 and decorated_blocks.has(Vector2i(0, 0))
		and decorated_blocks.has(Vector2i(2, 0)) and decorated_blocks.has(Vector2i(0, 2))
		and decorated_blocks.has(Vector2i(2, 2)), "Breach grass decoration stays within the four wilderness corners")
	_check(world.breach_world.location_types == [BreachWorld.WILDERNESS_TYPE, BreachWorld.NORTH_SOUTH_TYPE, BreachWorld.WILDERNESS_TYPE,
		BreachWorld.EAST_WEST_TYPE, BreachWorld.CENTER_TYPE, BreachWorld.EAST_WEST_TYPE,
		BreachWorld.WILDERNESS_TYPE, BreachWorld.NORTH_SOUTH_TYPE, BreachWorld.WILDERNESS_TYPE],
		"Breach keeps wilderness corners and dedicated center and edge templates")
	_check(world.minimap.frames.size() == 9, "Breach notebook map draws nine cells")
	var boundary := world.breach_world.get_node("Boundary") as StaticBody2D
	_check(boundary.collision_layer == PhysicsLayers.WORLD and boundary.get_child_count() == 4,
		"Breach boundary contains four physical walls in the world collision layer")
	for direction in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var from: Vector2 = world.breach_world.center_global() + direction * (BreachWorld.MAP_SIZE.x * 0.5 - 25.0)
		var transform := world.player.global_transform
		transform.origin = from
		_check(world.player.test_move(transform, direction * 100.0), "Breach boundary physically stops player movement towards %s" % direction)
	_check(world.breach_world.location_types.size() == 9 and world.breach_world.spawn_positions_global().size() == 4,
		"Breach zone contains nine blocks and four edge spawn positions")
	for group in [AirdropTable.DropGroup.DEFENSE_SUPPLIES, AirdropTable.DropGroup.MEDICAL,
		AirdropTable.DropGroup.MAINTENANCE, AirdropTable.DropGroup.WEAPONS_AMMO,
		AirdropTable.DropGroup.ADVANCED_WEAPONS, AirdropTable.DropGroup.ELITE_WEAPONS]:
		_check(world.airdrop_system.tables.has(group), "directed airdrop table %d is registered" % group)
	_check(controller.press_button(), "first Breach wave starts")
	controller.set_physics_process(false)
	var first_wave_count := world.creature_spawner.creatures().size()
	var defeated := world.creature_spawner.creatures()[0]
	defeated.kill()
	await _frames(2)
	var survivor := world.creature_spawner.creatures()[0]
	survivor.set_physics_process(false)
	survivor.status.health = survivor.status.max_health * 0.5
	var saved_position := survivor.global_position
	var saved_health := survivor.status.health
	var saved_skin := survivor.skin
	var saved_rng := SaveRecord.rng_to_dict(survivor.rng)
	var record: Dictionary = JSON.parse_string(JSON.stringify(controller.to_dict()))
	_check(not record.preparing and record.active_wave == 1 and record.active_creatures.size() == first_wave_count - 1,
		"active Breach wave record keeps remaining creatures")
	var invalid := record.duplicate(true)
	invalid.active_creatures[0].erase("health")
	_check(not BreachWaveController.valid_record(invalid), "missing creature field is rejected")
	invalid = record.duplicate(true)
	invalid.multiplier = 0
	_check(not BreachWaveController.valid_record(invalid), "invalid multiplier is rejected")
	invalid = record.duplicate(true)
	invalid.active_creatures[0].resource_id = "untrusted_resource"
	_check(not BreachWaveController.valid_record(invalid), "unrecognized creature resource is rejected")
	for creature in world.creature_spawner.creatures():
		creature.queue_free()
	await _frames(2)
	_check(controller.from_dict(record), "active Breach wave record restores its creatures")
	var restored := world.creature_spawner.creatures()[0]
	_check(restored.global_position == saved_position and restored.status.health == saved_health and restored.skin == saved_skin,
		"restored creature preserves position health and skin")
	_check(SaveRecord.rng_to_dict(restored.rng) == saved_rng, "restored creature preserves its random stream")
	_check(not controller.from_dict(record), "live wave cannot be restored twice")
	controller.tick(0.1)
	_check(not controller.preparing and world.creature_spawner.creatures().size() == first_wave_count - 1,
		"restored active wave remains in progress with the saved count")
	world.queue_free()
	await _frames(3)

func _breach_status_rules() -> void:
	var world := await _world(GameConfig.GameMode.TARGET_DROP)
	_freeze_breach_world(world)
	var status := world.player.status
	status.hunger = 60.0
	status.thirst = 70.0
	status.temperature = 70.0
	status.health = 50.0
	status.weather_system.set_weather(true, GameWeather.Precipitation.RAIN)
	var temperature_delta := status.compute_temperature_delta()
	status.tick(1.0)
	_check(status.hunger == 60.0 and status.thirst == 70.0, "Breach stops base hunger and thirst loss")
	_check(not is_zero_approx(temperature_delta) and status.temperature < 70.0 and status.temperature > 0.0,
		"Breach continues temperature changes from the real world environment")
	_check(status.health > 50.0, "healthy Breach player regenerates health")
	status.setup_environment(null, null)
	status.start_bleeding()
	var health_before := status.health
	status.tick(1.0)
	_check(is_equal_approx(status.health, health_before - PlayerStatus.BASE_BLEED_RATE)
		and is_equal_approx(status.bleed_remaining, PlayerStatus.BLEED_SECONDS - 1.0),
		"Breach bleeding damages health and advances its remaining duration")
	status.stop_bleeding()
	_check(status.infect(), "Breach permits infection")
	status.tick(1.0)
	_check(is_equal_approx(status.hunger, 59.8) and is_equal_approx(status.thirst, 69.8),
		"Breach infection keeps its additional hunger and thirst loss")
	status.cure_infection()
	GameConfig.game_mode = GameConfig.GameMode.NORMAL
	var hunger_before := status.hunger
	var thirst_before := status.thirst
	status.tick(1.0)
	_check(status.hunger < hunger_before and status.thirst < thirst_before,
		"ordinary survival continues base hunger and thirst loss")
	world.queue_free()
	await _frames(3)

func _breach_button_waves() -> void:
	var world := await _world(GameConfig.GameMode.TARGET_DROP)
	_freeze_breach_world(world)
	var controller := world.breach_controller
	var button := world.breach_world.wave_button
	var actor := world.player
	await _frames(3)
	_check(actor.global_position == button.global_position + Vector2(-23, -21), "initial player stands northwest of the start button")
	actor.locks.set_locked(self, ControlLocks.INTERACT, true)
	button.interact(actor)
	_check(controller.wave_number == 0 and controller.preparing, "interaction lock prevents starting a wave")
	actor.locks.remove_lock(self)
	var base_counts := [2, 8, 10, 10, 15, 8]
	var rewards := [
		[AirdropTable.DropGroup.WEAPONS_AMMO, AirdropTable.DropGroup.ELITE_WEAPONS],
		[AirdropTable.DropGroup.MEDICAL, AirdropTable.DropGroup.ADVANCED_WEAPONS],
		[AirdropTable.DropGroup.DEFENSE_SUPPLIES, AirdropTable.DropGroup.ADVANCED_WEAPONS],
		[AirdropTable.DropGroup.MAINTENANCE, AirdropTable.DropGroup.ADVANCED_WEAPONS],
	]
	for cycle in range(1, 3):
		for wave in range(1, 7):
			var crates_before := world.airdrop_system.crates.size()
			actor.status.hunger = 20.0
			actor.status.thirst = 30.0
			actor.status.temperature = 40.0
			actor.status.is_sick = true
			if controller.wave_number == 0:
				actor.set_physics_process(true)
				var event := InputEventAction.new()
				event.action = &"interact"
				event.pressed = true
				Input.parse_input_event(event)
				for frame in 120:
					await _frames(1)
					if controller.wave_number > 0:
						break
				actor.set_physics_process(false)
				event = InputEventAction.new()
				event.action = &"interact"
				Input.parse_input_event(event)
			else:
				actor.detection_area.request_interaction()
			var creatures := world.creature_spawner.creatures()
			_check(not controller.preparing and controller.multiplier == cycle and creatures.size() == base_counts[wave - 1] * cycle,
				"button starts expected live enemy count for cycle %d wave %d" % [cycle, wave])
			if creatures.is_empty():
				break
			_check(not button.visible and not button.can_interact(), "active wave hides and disables the button")
			_check(actor.status.hunger == 100.0 and actor.status.thirst == 100.0 and actor.status.temperature == 100.0 and not actor.status.is_sick,
				"starting a wave restores hunger thirst temperature and infection")
			for creature in creatures:
				creature.set_physics_process(false)
			for index in range(creatures.size() - 1):
				creatures[index].kill()
			controller.tick(0.1)
			_check(not controller.preparing and world.airdrop_system.crates.size() == crates_before,
				"one surviving member blocks rewards and the next button")
			if wave % 2 == 0:
				creatures.back().remove_quietly()
			else:
				creatures.back().kill()
			await _frames(2)
			controller.tick(0.1)
			_check(controller.preparing and button.visible and button.can_interact(), "clearing the wave restores the button")
			_check(world.airdrop_system.crates.size() == crates_before + 2, "each cleared wave creates exactly two real crates")
			var first_group := world.airdrop_system.crates[-2].group
			var second_group := world.airdrop_system.crates[-1].group
			_check(world.airdrop_system.crates[-2].global_position.x > controller.center.x \
				and world.airdrop_system.crates[-1].global_position.x < controller.center.x, "supply and weapon crates land on their prescribed sides")
			if wave <= rewards.size():
				_check([first_group, second_group] == rewards[wave - 1], "fixed wave reward groups match the supply schedule")
			else:
				_check(first_group in [AirdropTable.DropGroup.ELITE_WEAPONS, AirdropTable.DropGroup.DEFENSE_SUPPLIES,
					AirdropTable.DropGroup.MEDICAL, AirdropTable.DropGroup.MAINTENANCE] and second_group in [AirdropTable.DropGroup.WEAPONS_AMMO,
					AirdropTable.DropGroup.ADVANCED_WEAPONS], "random reward groups use the two prescribed sets")
			controller.tick(0.1)
			_check(world.airdrop_system.crates.size() == crates_before + 2, "completed wave emits its reward once")
			print("BREACH_CYCLE=%d WAVE=%d ENEMIES=%d REWARDS=%d,%d" % [cycle, wave, creatures.size(), first_group, second_group])
	world.queue_free()
	await _frames(3)

func _breach_slot_round_trips() -> void:
	var frozen_listener := _freeze_breach_world
	SaveSystem.world_changed.connect(frozen_listener)
	var config := {"difficulty": GameConfig.Difficulty.VETERAN, "game_mode": GameConfig.GameMode.TARGET_DROP,
		"map_seed": "1", "level": 0, "density": GameConfig.SurvivalDensity.START,
		"character_id": CharacterProfile.WHITE_ID}
	_check(await SaveSystem.start_new_run(config, BREACH_SLOT) == OK, "Breach starts through the public new-run slot flow")
	var world := get_tree().current_scene as GameWorld
	var controller := world.breach_controller
	_check(world.is_world_ready and controller != null and controller.preparing, "new Breach slot reaches the preparing state")
	for group in [AirdropTable.DropGroup.DEFENSE_SUPPLIES, AirdropTable.DropGroup.MEDICAL,
		AirdropTable.DropGroup.MAINTENANCE, AirdropTable.DropGroup.WEAPONS_AMMO,
		AirdropTable.DropGroup.ADVANCED_WEAPONS, AirdropTable.DropGroup.ELITE_WEAPONS]:
		_check(world.airdrop_system.tables.has(group), "Breach slot registers directed airdrop group %d before saving" % group)
	_check(controller.press_button(), "Breach slot starts its first wave")
	_freeze_breach_world(world)
	var creatures := world.creature_spawner.creatures()
	_check(creatures.size() == 2, "first wave has two tracked creatures at multiplier one")
	if not creatures.is_empty():
		creatures[0].kill()
	if creatures.size() == 2:
		creatures[1].status.health = creatures[1].status.max_health * 0.5
		creatures[1].global_position += Vector2(12.25, 4.5)
		creatures[1].facing = Vector2.LEFT
	controller.tick(0.1)
	var active_record: Dictionary = JSON.parse_string(JSON.stringify(controller.to_dict()))
	_check(active_record.active_creatures.size() == 1 and not active_record.preparing,
		"wave save record retains the one surviving creature")
	_check(SaveSystem.save_slot(BREACH_SLOT) == OK, "active Breach wave writes through SaveSystem")
	var first_bytes := FileAccess.get_file_as_bytes(SaveSystem.slot_path(BREACH_SLOT))
	var inspected := SaveSystem.inspect_slot(BREACH_SLOT)
	_check(inspected.error == OK and inspected.data.world.breach.active_creatures.size() == 1,
		"slot file contains the surviving wave member")
	for cycle in range(2):
		var previous: WeakRef = weakref(world)
		_check(await SaveSystem.load_slot(BREACH_SLOT) == OK, "active Breach wave loads through complete world reconstruction")
		world = get_tree().current_scene as GameWorld
		_check(previous.get_ref() == null, "active wave loading releases the previous world")
		var restored_record: Dictionary = JSON.parse_string(JSON.stringify(world.breach_controller.to_dict()))
		if restored_record != active_record:
			print("BREACH_ACTIVE_RECORD_EXPECTED=", active_record, " ACTUAL=", restored_record)
		_check(restored_record == active_record,
			"loaded Breach world preserves surviving member type position health facing and random state")
		var saved_round := SaveSystem.save_slot(BREACH_SLOT) == OK
		var round_bytes := FileAccess.get_file_as_bytes(SaveSystem.slot_path(BREACH_SLOT))
		var bytes_identical := saved_round and round_bytes == first_bytes
		_check(bytes_identical,
			"active wave save and load preserve slot bytes")
		print("BREACH_ACTIVE_SLOT_ROUND=%d BYTES_IDENTICAL=%s" % [cycle + 1, bytes_identical])
	for creature in world.creature_spawner.creatures():
		creature.kill()
	world.breach_controller.tick(0.1)
	await _frames(2)
	_check(world.breach_controller.preparing and world.airdrop_system.active_crates().size() == 2,
		"clearing the wave creates the two directed supply crates")
	var positions := [Vector2(-420.0, -240.0), Vector2(-240.0, -240.0), Vector2(-60.0, -240.0),
		Vector2(120.0, -240.0), Vector2(300.0, -240.0), Vector2(480.0, -240.0)]
	var groups: Array[int] = [AirdropTable.DropGroup.DEFENSE_SUPPLIES, AirdropTable.DropGroup.MEDICAL,
		AirdropTable.DropGroup.MAINTENANCE, AirdropTable.DropGroup.WEAPONS_AMMO,
		AirdropTable.DropGroup.ADVANCED_WEAPONS, AirdropTable.DropGroup.ELITE_WEAPONS]
	for index in groups.size():
		_check(world.airdrop_system.drop(world.breach_controller.center + positions[index], groups[index]) != null,
			"directed group %d creates a saveable crate" % groups[index])
	_check(SaveSystem.save_slot(BREACH_SLOT) == OK, "preparing Breach state and all six crate groups save")
	var crate_bytes := FileAccess.get_file_as_bytes(SaveSystem.slot_path(BREACH_SLOT))
	var expected_groups: Array[int] = groups.duplicate()
	expected_groups.append(AirdropTable.DropGroup.WEAPONS_AMMO)
	expected_groups.append(AirdropTable.DropGroup.ELITE_WEAPONS)
	expected_groups.sort()
	for cycle in range(2):
		var previous: WeakRef = weakref(world)
		_check(await SaveSystem.load_slot(BREACH_SLOT) == OK, "preparing Breach state and directed crates load")
		world = get_tree().current_scene as GameWorld
		_check(previous.get_ref() == null, "preparing state loading releases the previous world")
		var restored_groups: Array[int] = []
		for crate in world.airdrop_system.active_crates():
			restored_groups.append(int(crate.group))
		restored_groups.sort()
		_check(world.breach_controller.preparing and restored_groups == expected_groups,
			"loaded slot restores preparation both wave crates and all six directed groups")
		var preparing_saved := SaveSystem.save_slot(BREACH_SLOT) == OK
		var preparing_bytes := FileAccess.get_file_as_bytes(SaveSystem.slot_path(BREACH_SLOT))
		var preparing_identical := preparing_saved and preparing_bytes == crate_bytes
		_check(preparing_identical, "preparing Breach crate slot remains byte stable after loading")
		print("BREACH_PREPARING_SLOT_ROUND=%d CRATES=%d BYTES_IDENTICAL=%s" % [cycle + 1,
			world.airdrop_system.active_crates().size(), preparing_identical])
	await SaveSystem.return_to_menu(false)
	SaveSystem.world_changed.disconnect(frozen_listener)
	_check(SaveSystem.delete_slot(BREACH_SLOT) == OK, "dedicated Breach slot is removed")
	SaveSystem.active_slot = SaveSystem.DEFAULT_SLOT
	await _frames(3)

func _freeze_breach_world(world: GameWorld) -> void:
	if not WorldActionContext.is_live(world) or not world.is_world_ready:
		return
	world.set_physics_process(false)
	world.player.set_physics_process(false)
	world.player.status.set_physics_process(false)
	world.player.progression.set_physics_process(false)
	world.surface_services.suspend_ticks(world)
	world.persistent_nodes.suspend_ticks()
	world.creature_spawner.set_physics_process(false)
	world.vehicle_spawner.set_physics_process(false)
	world.airdrop_system.set_physics_process(false)
	if world.breach_controller != null:
		world.breach_controller.set_physics_process(false)
	for node in world.entities.get_children():
		if node is CreatureBody or node is DrivableVehicle:
			node.set_physics_process(false)

func _frames(count: int) -> void:
	for frame in count:
		await get_tree().physics_frame
		await get_tree().process_frame

func _world(mode: int) -> GameWorld:
	GameConfig.game_mode = mode
	GameConfig.difficulty = GameConfig.Difficulty.REGULAR
	GameConfig.map_seed = 1
	GameConfig.level = 0
	TimeSystem.reset_run()
	var world := load("res://world.tscn").instantiate() as GameWorld
	add_child(world)
	for frame in 180:
		await _frames(1)
		if world.is_world_ready or world.restore_failed:
			break
	_check(world.is_world_ready and not world.restore_failed, "mode world reaches ready state")
	return world

func _check(value: bool, message: String) -> void:
	if not value:
		_failed = true
		print("FAIL %s %s" % [_name, message])
