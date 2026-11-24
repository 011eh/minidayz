extends Node

const OUTPUT := "res://dev_res/verify/out/modes/"
const M = GameConfig.GameMode
const K = ZombieSpawnPoint.SpawnKind
var _suite: Node

func register(suite: Node, entries: Dictionary) -> void:
	_suite = suite
	entries["spawn_mode_trusted_profiles_and_unavailable_features"] = _profiles
	entries["spawn_mode_gunner_delay_all_military_variants_and_actual_shooters"] = _gunner
	entries["spawn_mode_wildlife_weighted_markers_and_actual_animals"] = _wildlife
	entries["spawn_mode_density_exact_deadlines_and_large_clock_steps"] = _density_boundaries
	entries["spawn_mode_more_zeds_preserves_density_and_prevents_blizzard_upgrade"] = _more_milestones
	entries["spawn_mode_wildlife_keeps_common_density_milestones"] = _wildlife_milestones
	entries["spawn_mode_gunner_waiting_two_world_files_continue_once"] = _round_trip.bind(M.GUNNER_ZEDS, false)
	entries["spawn_mode_gunner_applied_two_world_files_do_not_replay"] = _round_trip.bind(M.GUNNER_ZEDS, true)
	entries["spawn_mode_wildlife_two_world_files_do_not_reroll"] = _round_trip.bind(M.WILDLIFE, true)
	entries["spawn_mode_more_zeds_density_two_world_files"] = _round_trip.bind(M.MORE_ZEDS, true)
	entries["spawn_mode_invalid_states_and_unrelated_controller_are_rejected"] = _rejection
	entries["spawn_mode_surface_pause_death_and_world_reentry_preserve_wait"] = _lifetime

func _check(value: bool, message: String) -> void:
	_suite._check(value, message)

func _profiles() -> void:
	for mode in [M.NORMAL, M.GUNNER_ZEDS, M.MORE_ZEDS, M.WILDLIFE, M.STALKER, M.CASUAL]:
		_check(GameConfig.is_mode_open(mode), "completed mode has an available profile")
	for mode in [M.VIP, M.PUBG, M.TARGET_DROP]:
		_check(not GameConfig.is_mode_open(mode) and not GameConfig.MODE_PROFILES[mode].unavailable_reason.is_empty(),
			"unavailable gameplay has a concrete feature reason")
	_check(not GameConfig.is_mode_open(-1) and not GameConfig.is_mode_open(M.TARGET_DROP + 1), "unknown modes rejected")
	_check(GameConfig.MODE_PROFILES[M.GUNNER_ZEDS].spawn_delay_seconds == 5.0 \
		and GameConfig.MODE_PROFILES[M.MORE_ZEDS].density_count == 12 \
		and GameConfig.MODE_PROFILES[M.WILDLIFE].density_count == 7 \
		and GameConfig.MODE_PROFILES[M.CASUAL].forced_difficulty == GameConfig.Difficulty.NOVICE,
		"independent visible mode values match the original rules")

func _frames(count: int) -> void:
	for frame in range(count):
		await get_tree().physics_frame
		await get_tree().process_frame

func _freeze(world: GameWorld) -> void:
	world._suspend_player_ticks(world.player)
	world.persistent_nodes.suspend_ticks()
	world.surface_services.suspend_ticks(world)
	world.airdrop_system.set_physics_process(false)
	world.vehicle_spawner.set_physics_process(false)
	world.creature_spawner.set_physics_process(false)
	if is_instance_valid(world.spawn_mode_controller):
		world.spawn_mode_controller.set_physics_process(false)
	for node in world.entities.get_children():
		if node is CreatureBody or node is DrivableVehicle:
			node.set_physics_process(false)

func _world(mode: int, record: Dictionary = {}) -> GameWorld:
	if record.is_empty():
		GameConfig.game_mode = mode
		GameConfig.difficulty = GameConfig.Difficulty.REGULAR
		GameConfig.map_seed = 1
		GameConfig.level = 0
		TimeSystem.reset_run()
	else:
		_check(GameConfig.from_dict(record.config), "configuration restored before generation")
	var world := load("res://world.tscn").instantiate() as GameWorld
	world.world_ready.connect(_freeze.bind(world))
	if not record.is_empty():
		_check(world.from_dict(record.world), "complete world record accepted outside the tree")
	add_child(world)
	for frame in range(90):
		if world.is_world_ready or world.is_world_prepared or world.restore_failed: break
		await _frames(1)
	if not record.is_empty() and not world.restore_failed:
		_check(GameConfig.from_dict(record.config) and TimeSystem.from_dict(record.clock) \
			and WeatherSystem.from_dict(record.weather), "saved globals replace generated defaults")
		_check(await world.finish_start(), "world restoration completes before activation")
	_check(world.is_world_ready and not world.restore_failed, "mode fixture reaches ready state")
	return world

func _points(world: GameWorld) -> Array[ZombieSpawnPoint]:
	var result: Array[ZombieSpawnPoint] = []
	for node in get_tree().get_nodes_in_group(&"zombie_spawn_point"):
		if node is ZombieSpawnPoint and world.ground.is_ancestor_of(node): result.append(node)
	return result

func _snapshot(world: GameWorld) -> Dictionary:
	return {"config": GameConfig.to_dict(), "clock": TimeSystem.to_dict(),
		"weather": WeatherSystem.to_dict(), "world": world.to_dict()}

func _gunner() -> void:
	var world := await _world(M.GUNNER_ZEDS)
	var candidates: Array[ZombieSpawnPoint] = []
	var untouched := {}
	for point in _points(world):
		if point.frame in [K.CIVILIAN, K.MILITARY]: candidates.append(point)
		else: untouched[WorldObjects.key_for(point, world)] = point.to_dict()
	_check(candidates.size() > 3, "generated world has conversion candidates")
	for index in range(3):
		candidates[index].frame = K.MILITARY
		candidates[index].subtype = index
	world.spawn_mode_controller.tick(4.75)
	_check(candidates.all(func(point): return point.frame in [K.CIVILIAN, K.MILITARY]), "no conversion before five seconds")
	world.spawn_mode_controller.tick(0.25)
	_check(candidates.all(func(point): return point.frame == K.SHOOTER \
		and point.subtype == ZombieSpawnPoint.MilitaryVariant.STANDARD), "every source variant selects the shooter rule")
	for key in untouched:
		_check(world.persistent_nodes.node_for(key).to_dict() == untouched[key], "other spawn kinds remain unchanged")
	await _spawn_kind(world, K.SHOOTER, &"zed_shooter")
	world.free()
	await _frames(4)

func _wildlife() -> void:
	var world := await _world(M.WILDLIFE)
	_check(_points(world).all(func(point): return not point.frame in [K.CIVILIAN, K.MILITARY]),
		"wildlife conversion precedes the first creature check")
	var random := RandomNumberGenerator.new()
	random.seed = 91827
	var expected_random := RandomNumberGenerator.new()
	expected_random.seed = random.seed
	var expected := [K.WOLF, K.WOLF, K.WOLF, K.WOLF, K.DEER, K.RABBIT]
	for sample in range(60):
		_check(GameConfig.mode_profile.replacement_frame(random) == expected[expected_random.randi_range(0, 5)],
			"independent six-entry weighted choice including deer and rabbit")
	await _spawn_kind(world, K.WOLF, &"wolf")
	await _spawn_kind(world, K.DEER, &"deer")
	await _spawn_kind(world, K.RABBIT, &"rabbit")
	world.free()
	await _frames(4)

func _spawn_kind(world: GameWorld, frame: int, resource_id: StringName) -> void:
	var spawner := world.creature_spawner
	var point: ZombieSpawnPoint
	for candidate in _points(world):
		if candidate.frame == frame and candidate.global_position.x > 2200.0 \
				and candidate.global_position.y > 2200.0 and candidate.global_position.y < 14000.0:
			point = candidate
			break
	_check(point != null, "generated conversion contains the requested species")
	if point == null: return
	for creature in spawner.creatures(): creature.free()
	spawner._points.clear()
	spawner._points[point.get_instance_id()] = {"point": weakref(point), "alive": [] as Array[CreatureBody], "spent": false}
	spawner._road_blocks.clear()
	spawner._forest_blocks.clear()
	world.player.global_position = point.global_position + Vector2(0.0, 1600.0)
	spawner.run_check()
	var creatures := spawner.creatures()
	_check(not creatures.is_empty() and creatures.all(func(creature): return creature.resource.id == resource_id),
		"actual spawned creatures use the converted marker's rule")
	for creature in creatures: creature.set_physics_process(false)
	await _frames(2)

func _density_boundaries() -> void:
	for mode in [M.MORE_ZEDS, M.WILDLIFE]:
		for level in range(4):
			GameConfig.game_mode = mode
			GameConfig.difficulty = GameConfig.Difficulty.REGULAR
			var clock := GameClock.new()
			add_child(clock)
			clock.set_physics_process(false)
			clock.reset_run()
			clock.initialize_level(level)
			var deadline := 5.0 if mode == M.MORE_ZEDS else 2.0
			var count := 12 if mode == M.MORE_ZEDS else 7
			clock.advance(deadline - 0.25)
			_check(GameConfig.zed_per_base() == [4, 5, 5, 5][level], "level difficulty density before mode deadline")
			var pending := GameConfig.to_dict()
			_check(pending.density == GameConfig.SurvivalDensity.MODE_PENDING \
				and GameConfig.from_dict(pending), "each level preserves its pending mode deadline in the configuration")
			clock.advance(0.25)
			_check(GameConfig.zed_per_base() == count, "density changes at the exact deadline on every level")
			clock.reset_run()
			var observed: Array = []
			var callback := func(_seconds): observed.append([clock.survival_seconds, GameConfig.zed_per_base()])
			clock.advanced.connect(callback)
			clock.advance(10.0)
			_check(observed.has([deadline, count]), "large advances expose the exact mode boundary before further time")
			clock.free()
	GameConfig.game_mode = M.NORMAL
	_check(GameConfig.zed_per_base() > 0, "switching modes cannot leave a zero-density mode override")

func _more_milestones() -> void:
	GameConfig.game_mode = M.MORE_ZEDS
	GameConfig.level = 0
	TimeSystem.reset_run()
	WeatherSystem.set_weather(false, GameWeather.Precipitation.RAIN)
	for target in [5.0, 180.0, 3000.0, 5000.0]:
		TimeSystem.advance(target - TimeSystem.survival_seconds)
		_check(GameConfig.zed_per_base() == 12, "survival milestones do not replace the increased density")
	_check(WeatherSystem.rains_level == GameWeather.Precipitation.RAIN, "late survival does not upgrade to blizzard")
	GameConfig.game_mode = M.NORMAL
	TimeSystem.reset_run()
	WeatherSystem.set_weather(false, GameWeather.Precipitation.RAIN)
	TimeSystem.advance(5000.0)
	_check(WeatherSystem.rains_level == GameWeather.Precipitation.BLIZZARD, "ordinary mode retains the blizzard upgrade")

func _wildlife_milestones() -> void:
	GameConfig.game_mode = M.WILDLIFE
	GameConfig.level = 0
	GameConfig.difficulty = GameConfig.Difficulty.REGULAR
	TimeSystem.reset_run()
	TimeSystem.advance(2.0)
	_check(GameConfig.zed_per_base() == 7, "wildlife has its early mode density")
	TimeSystem.advance(178.0)
	_check(GameConfig.zed_per_base() == 5, "common early survival event still replaces wildlife density")
	TimeSystem.advance(4820.0)
	_check(GameConfig.zed_per_base() == 5 and WeatherSystem.rains_level == GameWeather.Precipitation.BLIZZARD,
		"wildlife retains common late density and weather")

func _round_trip(mode: int, applied: bool) -> void:
	var world := await _world(mode)
	if mode == M.GUNNER_ZEDS: world.spawn_mode_controller.tick(5.0 if applied else 2.75)
	if mode == M.MORE_ZEDS: TimeSystem.advance(5.0)
	var expected := _snapshot(world)
	_check(not expected.world.is_empty(), "complete mode world can be saved")
	if mode == M.GUNNER_ZEDS:
		_check(expected.world.spawn_mode.remaining == (0.0 if applied else 2.25) \
			and expected.world.spawn_mode.applied == applied, "independent saved remaining time and conversion state")
	var path := OUTPUT + "spawn_mode_%d_%s.json" % [mode, str(applied)]
	_check(JsonStore.write_record(path, expected) == OK, "first full mode file written")
	var bytes := FileAccess.get_file_as_bytes(path)
	for round_index in range(2):
		world.free()
		await _frames(4)
		var loaded := JsonStore.read_record(path)
		_check(loaded.error == OK, "mode file decoded")
		world = await _world(mode, loaded.data)
		_check(_snapshot(world) == expected, "every world and global field matches across replacement")
		_check(JsonStore.write_record(path, _snapshot(world)) == OK and FileAccess.get_file_as_bytes(path) == bytes,
			"full mode file bytes remain identical on both round trips")
		print("SPAWN_MODE_SAVE mode=%d round=%d BYTES_IDENTICAL=true" % [mode, round_index + 1])
	if is_instance_valid(world.spawn_mode_controller):
		var before := world.spawn_mode_controller.to_dict()
		if not applied:
			world.spawn_mode_controller.tick(2.249)
			_check(not world.spawn_mode_controller.to_dict().applied, "restored delay remains active before its final millisecond")
			world.spawn_mode_controller.tick(0.002)
			_check(world.spawn_mode_controller.to_dict().applied, "restored conversion completes once")
		else:
			world.spawn_mode_controller.tick(100.0)
			_check(world.spawn_mode_controller.to_dict() == before, "already converted points consume no more random samples")
	else:
		_check(GameConfig.zed_per_base() == 12, "increased density survives full file loading")
	world.free()
	await _frames(4)

func _rejection() -> void:
	var world := await _world(M.GUNNER_ZEDS)
	world.spawn_mode_controller.tick(2.0)
	var expected := _snapshot(world)
	for mutation in ["missing", "not_dictionary", "unknown", "negative_wait", "too_long", "fractional_bool", "applied_with_wait", "invalid_rng"]:
		var bad: Dictionary = expected.world.duplicate(true)
		match mutation:
			"missing": bad.erase("spawn_mode")
			"not_dictionary": bad.spawn_mode = []
			"unknown": bad.spawn_mode.unknown = true
			"negative_wait": bad.spawn_mode.remaining = -0.25
			"too_long": bad.spawn_mode.remaining = 6.0
			"fractional_bool": bad.spawn_mode.applied = 0.5
			"applied_with_wait": bad.spawn_mode.applied = true
			"invalid_rng": bad.spawn_mode.rng.state = "invalid"
		var candidate := load("res://world.tscn").instantiate() as GameWorld
		_check(not candidate.from_dict(bad), "invalid complete mode record rejected before generation: " + mutation)
		candidate.free()
		_check(_snapshot(world) == expected, "rejected records preserve active mode world")
	for record in [{"frame": 10, "subtype": 0}, {"frame": 9.5, "subtype": 0}, {"frame": 0, "subtype": 6}]:
		_check(not ZombieSpawnPoint.valid_record(record), "invalid saved spawn kind or variant rejected")
	var mismatch := GameConfig.to_dict()
	mismatch.game_mode = M.NORMAL
	mismatch.density = GameConfig.SurvivalDensity.MODE
	_check(not GameConfig.from_dict(mismatch), "mode density without a corresponding profile is rejected")
	world.free()
	await _frames(4)

func _lifetime() -> void:
	var world := await _world(M.GUNNER_ZEDS)
	world.spawn_mode_controller.tick(1.75)
	var expected := world.spawn_mode_controller.to_dict()
	get_tree().paused = true
	world.spawn_mode_controller.tick(10.0)
	get_tree().paused = false
	_check(world.spawn_mode_controller.to_dict() == expected, "tree pause preserves remaining wait and RNG")
	for node in [world.entities, world.ground, world.player]:
		var previous_mode: int = node.process_mode
		node.process_mode = Node.PROCESS_MODE_DISABLED
		world.spawn_mode_controller.tick(10.0)
		node.process_mode = previous_mode
		_check(world.spawn_mode_controller.to_dict() == expected, "independent surface or player suspension preserves conversion")
	world.world_state.enter(1, world.player.global_position, NodePath("Ground/Locations/Block_0_0/EventSite"))
	world.spawn_mode_controller.tick(10.0)
	world.world_state.leave()
	_check(world.spawn_mode_controller.to_dict() == expected, "surface transition pauses conversion")
	remove_child(world)
	world.spawn_mode_controller.tick(10.0)
	_check(world.spawn_mode_controller.to_dict() == expected, "detached world keeps conversion state")
	add_child(world)
	await _frames(2)
	world.player.status.health = 0.0
	world.spawn_mode_controller.tick(10.0)
	_check(world.spawn_mode_controller.to_dict() == expected, "dead player cannot advance mode conversion")
	world.free()
	await _frames(4)
