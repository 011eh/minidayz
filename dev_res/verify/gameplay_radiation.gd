extends Node

const OUTPUT := "res://dev_res/verify/out/modes/"
const M = GameConfig.GameMode
const BLOOD_BAG := 81 # Project item id: Blood Bag.
const SALINE_BAG := 80 # Project item id: Saline Bag.
const WHISKEY := 53 # Project item id: Whiskey.
const EXPECTED_GRID_SIZE := 16
const EXPECTED_BLOCK_PIXELS := 1020.0
const EXPECTED_CENTER_OFFSET := 510.0
const EXPECTED_SCATTER_PIXELS := 300.0
const EXPECTED_MIN_RADIUS := 400
const EXPECTED_MAX_RADIUS := 600
var _suite: Node

func register(suite: Node, entries: Dictionary) -> void:
	_suite = suite
	entries["radiation_nearest_zone_edge_rounding_and_overlap"] = _geometry
	entries["radiation_independent_exposure_tiers_and_temperature_protection"] = _tiers
	entries["radiation_five_second_damage_decay_and_death_precedes_consumption"] = _damage
	entries["radiation_three_consumables_completion_cancellation_and_portions"] = _consumables
	entries["radiation_surface_rules_and_non_mode_isolation"] = _surface
	entries["radiation_two_complete_world_files_preserve_state_and_pending_treatment"] = _round_trip
	entries["radiation_three_bunker_depths_have_four_zones_and_surface_save"] = _bunkers
	entries["radiation_invalid_records_preserve_live_state"] = _rejection
	entries["radiation_pause_rebind_and_world_reentry"] = _lifetime
	entries["radiation_actual_templates_generate_and_restore_only_declared_zones"] = _template_rules
	entries["radiation_warning_volume_matches_each_exposure_tier"] = _sound_volume

const TEMPLATE_EXPECTATIONS := {
	"road_h_12": [10, 2.0], "road_h_bus_12": [10, 2.0], "road_h_checkpoint_12": [10, 2.0],
	"road_h_convoy_12": [10, 2.0], "road_v_13": [10, 2.0], "road_v_convoy_13": [10, 2.0],
	"road_cross_14": [10, 2.0], "road_cross_nato_14": [10, 2.0], "road_cross_sandbags_14": [10, 2.0],
	"gas_station_30": [10, 2.0], "gas_station_31": [10, 2.0],
	"forest_1": [5, 2.5], "forest_2": [5, 2.5],
	"military_5": [3, 3.0], "military_22": [3, 3.0],
	"city_6": [5, 2.5], "village_16": [5, 2.5], "village_17": [5, 2.5],
	"city_21": [8, 2.5], "village_4": [8, 2.5],
}

func _template_rules() -> void:
	var world := await _world()
	var paths := {}
	for pool: SlotPool in world.ground.templates.pools.values():
		for scene: PackedScene in pool.entries:
			if scene != null: paths[scene.resource_path] = true
	paths[world.ground.templates.road_checkpoint.resource_path] = true
	var originals := {}
	for template: Node in world.ground.locations_root.get_children():
		originals[template] = template.scene_file_path
		paths[template.scene_file_path] = true
	var block := Vector2i(1, 1)
	_check(world.ground.locations_root.get_node_or_null("Block_1_1") != null, "template fixture has a stable inland block")
	for path: String in paths:
		var expectation: Array = TEMPLATE_EXPECTATIONS.get(path.get_file().get_basename(), [])
		for template: Node in originals:
			template.scene_file_path = path
		for level in [0, 3]:
			world.ground.level = level
			var independent := RandomNumberGenerator.new()
			independent.seed = hash([world.ground.world_seed, "radiation_zones"])
			var expected_zones: Array[Dictionary] = []
			for y in range(EXPECTED_GRID_SIZE):
				for x in range(EXPECTED_GRID_SIZE):
					if world.ground.locations_root.get_node_or_null("Block_%d_%d" % [x, y]) == null or expectation.is_empty(): continue
					if independent.randi_range(1, expectation[0]) != 1: continue
					var point := Vector2(x, y) * EXPECTED_BLOCK_PIXELS + Vector2.ONE * EXPECTED_CENTER_OFFSET + Vector2(
						independent.randf_range(-EXPECTED_SCATTER_PIXELS, EXPECTED_SCATTER_PIXELS),
						independent.randf_range(-EXPECTED_SCATTER_PIXELS, EXPECTED_SCATTER_PIXELS))
					expected_zones.append({"block": [x, y], "position": [point.x, point.y],
						"radius": independent.randi_range(EXPECTED_MIN_RADIUS, EXPECTED_MAX_RADIUS),
						"strength": independent.randf_range(1.0, expectation[1]) + level})
			var controller := RadiationController.new()
			add_child(controller)
			controller.setup(world)
			_check(controller.surface_zones == expected_zones and controller.rng.state == independent.state,
				"actual template probability, centers, radii, strength and next random state: " + path)
			world.is_world_ready = false
			var saved := {"rng": SaveRecord.rng_to_dict(independent), "surface_zones": []}
			_check(controller.from_dict(saved), "every actual template permits an empty saved region set")
			var empty := controller.to_dict()
			var center := Vector2(block) * EXPECTED_BLOCK_PIXELS + Vector2.ONE * EXPECTED_CENTER_OFFSET
			var zone := {"block": [block.x, block.y], "position": [center.x, center.y],
				"radius": 500, "strength": (expectation[1] if not expectation.is_empty() else 1.0) + level}
			saved.surface_zones = [zone]
			if expectation.is_empty():
				_check(not controller.from_dict(saved) and controller.to_dict() == empty,
					"safe templates reject legacy regions atomically: " + path)
			else:
				_check(controller.from_dict(saved) and controller.to_dict().surface_zones == [zone],
					"legal existing regions restore without rerolling: " + path)
				var before := controller.to_dict()
				zone.strength += 0.001
				_check(not controller.from_dict(saved) and controller.to_dict() == before,
					"each template rejects excess strength atomically: " + path)
			world.is_world_ready = true
			controller.free()
	for template: Node in originals:
		template.scene_file_path = originals[template]
	world.ground.level = 0
	world.radiation_controller.bind_player(world.player)
	world.free()
	await _frames(4)

func _sound_volume() -> void:
	var world := await _world()
	var controller := world.radiation_controller
	var zone: Dictionary = controller.surface_zones[0]
	world.player.global_position = world.ground.to_global(Vector2(zone.position[0], zone.position[1]))
	var enabled := SoundSettings.is_enabled()
	for intensity in [0.0, 3.0, 4.0, 7.0, 7.5, 8.0]:
		controller._play_sample(intensity)
		var path := controller._audio.stream.resource_path
		var expected_prefix := "rad_sml_" if intensity < 4.0 else ("rad_med_" if intensity <= 7.0 else "rad_high_")
		_check(path.get_file().begins_with(expected_prefix) and controller._audio.volume_db == 0.0,
			"all warning tiers use original zero-decibel volume")
	world.bind_player(null)
	world.bind_player(world.get_node("Entities/Player"))
	_check(controller._audio.volume_db == 0.0 and SoundSettings.is_enabled() == enabled,
		"rebinding warnings retains zero-decibel gain and global sound preference")
	world.is_world_ready = false
	_check(controller.from_dict(controller.to_dict()) and controller._audio.volume_db == 0.0
		and SoundSettings.is_enabled() == enabled, "restoring warning regions preserves gain and global sound preference")
	world.is_world_ready = true
	world.free()
	await _frames(4)

func _check(value: bool, message: String) -> void:
	_suite._check(value, message)

func _frames(count: int) -> void:
	for frame in range(count):
		await get_tree().physics_frame
		await get_tree().process_frame

func _probe() -> PlayerStatus:
	var status := PlayerStatus.new()
	status.health = 100.0
	status.hunger = 40.0
	status.thirst = 40.0
	return status

func _geometry() -> void:
	var zones: Array[Dictionary] = [{"position": [0.0, 0.0], "radius": 500.0, "strength": 2.0}]
	_check(RadiationController.intensity_at(Vector2.ZERO, zones) == 10.0, "independent center intensity")
	_check(RadiationController.intensity_at(Vector2(251, 0), zones) == 4.0, "round distance units before multiplying strength")
	_check(RadiationController.intensity_at(Vector2(451, 0), zones) == 0.0, "inside rounded-zero intensity differs from outside")
	_check(RadiationController.intensity_at(Vector2(500, 0), zones) == -1.0, "radius boundary excluded")
	zones.append({"position": [300.0, 0.0], "radius": 600.0, "strength": 3.0})
	_check(RadiationController.intensity_at(Vector2(10, 0), zones) == 10.0, "overlap selects nearest center rather than sum or maximum")
	zones[0].radius = 5.0
	_check(RadiationController.intensity_at(Vector2(10, 0), zones) == -1.0, "nearest noncovering zone masks farther covering zone")

func _tiers() -> void:
	for pair in [[-1.0, 0.0], [0.0, 0.5], [3.0, 0.5], [3.5, 0.0], [4.0, 1.0],
		[7.0, 1.0], [7.5, 0.0], [8.0, 2.0], [40.0, 2.0]]:
		var status := _probe()
		status.radiation_query = func(): return pair[0]
		status.tick(0.999)
		_check(status.radiation == 0.0, "no exposure before one second")
		status.tick(0.001)
		_check(status.radiation == pair[1], "independent tier including fractional gaps and rounded-zero zone")
		status.radiation = 99.75
		status.tick(1.0)
		_check(status.radiation <= 100.0, "radiation capped at one hundred")
		status.free()
	var status := _probe()
	var clock := GameClock.new()
	var weather := GameWeather.new()
	status.setup_environment(clock, weather)
	status.radiation_query = func(): return 3.0
	status.temperature = 100.0
	var protection := status.compute_temperature_delta()
	_check(protection < 0.0, "unclothed environment has negative temperature delta")
	status.tick(1.0)
	_check(status.radiation == (2.0 if 3.0 - protection >= 8.0 else 1.0), "temperature bar at one hundred does not suppress unprotected exposure")
	var inventory := PlayerInventory.new()
	status.inventory = inventory
	clock.total_minutes = 720
	weather.set_weather(false, GameWeather.Precipitation.RAIN)
	for path in ["jeans", "jacket", "moto_helmet_red"]:
		_check(inventory.store_item(ItemCreator.create_from_resource(load("res://item/res/gear/%s.tres" % path))),
			"named clothing can be equipped for radiation protection")
	_check(status.clothing_heat_sum() == 11.0 and status.compute_temperature_delta() == 4.0,
		"independent full-durability clothing warmth and daytime protection")
	status.radiation = 0.0
	status.tick(1.0)
	_check(status.radiation == 0.0, "warm clothing prevents intensity-three exposure")
	for slot in [PlayerInventory.EquipmentType.CLOTHES, PlayerInventory.EquipmentType.PANTS, PlayerInventory.EquipmentType.HELMET]:
		(inventory.equipment_slots[slot] as Gear).durability = 0.0
	status.tick(1.0)
	_check(status.radiation == 2.0, "worn clothing loses radiation protection through existing temperature query")
	status.free()
	inventory.free()
	clock.free()
	weather.free()

func _damage() -> void:
	var status := _probe()
	status.radiation_query = func(): return -1.0
	status.radiation = 80.0
	status.tick(4.999)
	_check(status.health == 100.0 and status.radiation == 80.0, "five-second damage is not prorated")
	status.tick(0.001)
	_check(is_equal_approx(status.health, 96.8) and status.radiation == 79.5, "damage uses radiation before decay")
	status.tick(10.0)
	_check(is_equal_approx(status.health, 90.46) and status.radiation == 78.5, "large step settles both later boundaries independently")
	status.free()
	status = PlayerStatus.new()
	status.health = 3.0
	status.radiation = 100.0
	status.radiation_query = func(): return -1.0
	status._natural_restore_rate = 0.35
	status.tick(4.0)
	_check(is_equal_approx(status.health, 4.4), "earlier regeneration remains active before the radiation damage boundary")
	status.health = 3.8
	status.tick(1.0)
	_check(status.health == 0.0, "natural regeneration cannot rescue lethal radiation at the same boundary")
	status.free()
	status = _probe()
	status.radiation_query = func(): return 8.0
	status.tick(5.0)
	_check(is_equal_approx(status.health, 99.6) and status.radiation == 9.5, "coincident fifth exposure precedes damage and decay")
	status.free()
	status = _probe()
	status.radiation_query = func(): return -1.0
	status.radiation = 100.0
	status.health = 3.0
	var type := ItemCreator.get_resource(BLOOD_BAG) as NumberItemResource
	_check(status.begin_item_use(type, PlayerStatus.ItemUseKind.CONSUME), "treatment begins before lethal radiation")
	var saved := status.to_dict()
	saved.action.remaining = 5.0
	_check(status.from_dict(saved), "treatment aligned with damage boundary")
	var effects: Array = []
	status.consumption_finished.connect(func(_id, _result): effects.append(true))
	status.tick(6.0)
	_check(status.health == 0.0 and effects.is_empty() and not status.action_runner.active, "lethal radiation cancels coincident treatment without reviving")
	var dead := status.to_dict()
	status.tick(20.0)
	_check(status.to_dict() == dead, "dead status clock remains frozen")
	status.free()

func _consumables() -> void:
	for pair in [[BLOOD_BAG, 75.0], [SALINE_BAG, 25.0], [WHISKEY, 50.0]]:
		var status := _probe()
		status.radiation = 90.0
		var type := ItemCreator.get_resource(pair[0]) as NumberItemResource
		_check(GameModeProfile.radiation_reduction_for(type) == pair[1], "named treatment has independent radiation reduction")
		var effects: Array = []
		status.consumption_finished.connect(func(_id, _result): effects.append(true))
		_check(status.begin_item_use(type, PlayerStatus.ItemUseKind.CONSUME), "consumption begins")
		status.tick(type.consumable.use_seconds * 0.5)
		_check(status.radiation == 90.0 and effects.is_empty(), "begin and partial use apply no treatment")
		status.cancel_item_use()
		status.tick(10.0)
		_check(status.radiation == 90.0 and effects.is_empty(), "cancelled treatment applies no effect")
		_check(status.begin_item_use(type, PlayerStatus.ItemUseKind.CONSUME), "treatment can be restarted")
		status.tick(type.consumable.use_seconds)
		_check(status.radiation == 90.0 - pair[1] and effects.size() == 1, "completed treatment applies exactly once")
		status.tick(10.0)
		_check(effects.size() == 1 and status.radiation == 90.0 - pair[1], "no duplicate treatment")
		status.radiation = 10.0
		status.apply_item_effect(type, 0.5)
		_check(status.radiation == maxf(0.0, 10.0 - pair[1] * 0.5), "portions scale radiation reduction and clamp at zero")
		status.free()
	var unrelated := NumberItemResource.new()
	unrelated.consumable = ConsumableEffect.new()
	unrelated.consumable.health = 50.0
	var status := _probe()
	status.radiation = 90.0
	status.apply_item_effect(unrelated)
	_check(GameModeProfile.radiation_reduction_for(null) == 0.0 \
		and GameModeProfile.radiation_reduction_for(unrelated) == 0.0 and status.radiation == 90.0,
		"unregistered consumables with the same health gain do not treat radiation")
	status.free()

func _freeze(world: GameWorld) -> void:
	world._suspend_player_ticks(world.player)
	world.persistent_nodes.suspend_ticks()
	world.surface_services.suspend_ticks(world)
	world.airdrop_system.set_physics_process(false)
	world.vehicle_spawner.set_physics_process(false)
	world.creature_spawner.set_physics_process(false)
	for node in world.entities.get_children():
		if node is CreatureBody or node is DrivableVehicle: node.set_physics_process(false)

func _world(mode := M.STALKER, level := 0, record: Dictionary = {}) -> GameWorld:
	if record.is_empty():
		GameConfig.game_mode = mode
		GameConfig.difficulty = GameConfig.Difficulty.REGULAR
		GameConfig.map_seed = 1
		GameConfig.level = level
		TimeSystem.reset_run()
	else:
		_check(GameConfig.from_dict(record.config), "restore config before building map")
	var world := load("res://world.tscn").instantiate() as GameWorld
	world.deferred_start = true
	world.world_ready.connect(_freeze.bind(world))
	if not record.is_empty(): _check(world.from_dict(record.world), "complete radiation record accepted outside tree")
	add_child(world)
	for frame in range(90):
		if world.is_world_ready or world.is_world_prepared or world.restore_failed: break
		await _frames(1)
	if not world.restore_failed:
		if not record.is_empty():
			_check(GameConfig.from_dict(record.config) and TimeSystem.from_dict(record.clock) \
				and WeatherSystem.from_dict(record.weather), "saved globals restored after generation")
		else:
			TimeSystem.initialize_level(level)
		_check(await world.finish_start(), "complete radiation world activates after restoration")
	_check(world.is_world_ready and not world.restore_failed, "radiation world ready")
	return world

func _snapshot(world: GameWorld) -> Dictionary:
	return {"config": GameConfig.to_dict(), "clock": TimeSystem.to_dict(),
		"weather": WeatherSystem.to_dict(), "world": world.to_dict()}

func _surface() -> void:
	var world := await _world()
	_check(not world.radiation_controller.surface_zones.is_empty() and world.radiation_hud.visible, "surface zones and radiation HUD installed")
	var zone: Dictionary = world.radiation_controller.surface_zones[0]
	world.player.global_position = world.ground.to_global(Vector2(zone.position[0], zone.position[1]))
	world.player.status.hunger = 40.0
	world.player.status.thirst = 40.0
	world.player.status.tick(1.0)
	_check(world.player.status.radiation > 0.0 and world.radiation_hud._bar.value > 0.0, "actual generated zone contaminates actor and updates HUD")
	world.free()
	await _frames(4)
	world = await _world(M.NORMAL)
	_check(world.radiation_controller == null and world.radiation_hud == null and world.to_dict().radiation.is_empty(),
		"ordinary worlds have no radiation controller HUD or mode data")
	world.free()
	await _frames(4)

func _round_trip() -> void:
	var world := await _world()
	var safe_point := Vector2.ZERO
	for y in range(1, 16):
		for x in range(1, 16):
			var candidate := Vector2(x, y) * WorldGrid.BLOCK_PX
			if RadiationController.intensity_at(candidate, world.radiation_controller.surface_zones) < 0.0:
				safe_point = candidate
				break
		if safe_point != Vector2.ZERO: break
	_check(safe_point != Vector2.ZERO, "generated world has a point outside the nearest zone")
	world.player.global_position = world.ground.to_global(safe_point)
	world.player.status.hunger = 40.0
	world.player.status.thirst = 40.0
	world.player.status.radiation = 87.5
	world.player.status.health = 72.0
	world.player.status.tick(4.25)
	_check(world.player.status.begin_item_use(ItemCreator.get_resource(BLOOD_BAG), PlayerStatus.ItemUseKind.CONSUME), "pending treatment in complete world")
	world.player.status.tick(0.25)
	var expected := _snapshot(world)
	_check(expected.world.player.status.values.radiation == 87.5 \
		and expected.world.player.status.radiation_exposure_remaining == 0.5 \
		and expected.world.player.status.radiation_damage_remaining == 0.5 \
		and expected.world.player.status.action.remaining == 5.75, "independent nondefault aggregate values and deadlines")
	var path := OUTPUT + "radiation_world.json"
	_check(not expected.world.radiation.surface_zones.is_empty(), "complete file retains actual generated radiation regions")
	JsonStore.write_record(OUTPUT + "radiation_world_expected.json", expected)
	_check(JsonStore.write_record(path, expected) == OK, "complete radiation world file written")
	var bytes := FileAccess.get_file_as_bytes(path)
	for round_index in range(2):
		world.free()
		await _frames(4)
		var loaded := JsonStore.read_record(path)
		_check(loaded.error == OK, "complete radiation file decoded")
		world = await _world(M.STALKER, 0, loaded.data)
		var actual := _snapshot(world)
		JsonStore.write_record(OUTPUT + "radiation_world_actual.json", actual)
		if actual != expected: _print_difference(expected, actual)
		_check(actual == expected, "every world and player field survives world replacement")
		var byte_equal := JsonStore.write_record(path, actual) == OK and FileAccess.get_file_as_bytes(path) == bytes
		_check(byte_equal,
			"both radiation world file round trips are byte-identical")
		print("RADIATION_WORLD_SAVE round=%d BYTES_IDENTICAL=%s" % [round_index + 1, str(byte_equal)])
	var events: Array = []
	world.player.status.consumption_finished.connect(func(_id, _result): events.append(true))
	world.player.status.tick(0.5)
	_check(is_equal_approx(world.player.status.health, 68.5) and world.player.status.radiation == 87.0, "restored five-second boundary uses saved radiation")
	world.player.status.tick(5.25)
	_check(world.player.status.radiation == 11.5 and events.size() == 1, "restored pending Blood Bag applies once after decay")
	world.player.status.tick(1.0)
	_check(events.size() == 1, "post-load treatment cannot replay")
	world.free()
	await _frames(4)

func _bunkers() -> void:
	for depth in range(1, 4):
		var world := await _world(M.STALKER, depth)
		var entrance: BunkerEntrance
		for site in world.event_sites:
			if site is BunkerEntrance: entrance = site
		_check(entrance != null, "level has a bunker entrance")
		if entrance == null:
			world.free()
			continue
		world.player.global_position = entrance.global_position
		await _frames(3)
		var surface := world.radiation_controller.to_dict()
		entrance.request_entry(world.player)
		world.bunker_host.dialog.button_action()
		for frame in range(120):
			if not world.bunker_host.transitioning: break
			await _frames(1)
		_check(world.world_state.in_bunker and world.bunker_host.bunker != null, "real contact allows bunker entry")
		if world.bunker_host.bunker == null:
			world.free()
			await _frames(4)
			continue
		world._suspend_player_ticks(world.player)
		world.bunker_host.bunker.set_physics_process(false)
		var zones := world.radiation_controller.bunker_zones
		_check(zones.size() == 4, "each bunker depth has four radiation zones")
		for zone in zones:
			_check(zone.radius >= 1000 and zone.radius <= 1500 and zone.strength >= 1 + depth \
				and zone.strength <= 3 + depth, "bunker radii and strengths match independent bounds")
		world.player.global_position = Vector2(zones[0].position[0], zones[0].position[1])
		world.player.status.radiation = 50.0
		world.player.status.tick(1.0)
		_check(world.player.status.radiation > 50.0, "bunker uses its own zone coordinates while surface is paused")
		var saved := world.to_dict()
		_check(not saved.is_empty() and saved.radiation == surface \
			and saved.player.status.values.radiation == world.player.status.radiation \
			and saved.player.position == [world.world_state.surface_position.x, world.world_state.surface_position.y],
			"bunker save retains radiation and surface zones while normalizing player to entrance")
		var expected := {"config": GameConfig.to_dict(), "clock": TimeSystem.to_dict(),
			"weather": WeatherSystem.to_dict(), "world": saved}
		var path := OUTPUT + "radiation_bunker_%d.json" % depth
		_check(JsonStore.write_record(path, expected) == OK, "complete normalized bunker world file written")
		var bytes := FileAccess.get_file_as_bytes(path)
		for round_index in range(2):
			world.free()
			await _frames(4)
			var loaded := JsonStore.read_record(path)
			_check(loaded.error == OK, "bunker radiation file decoded")
			world = await _world(M.STALKER, depth, loaded.data)
			var actual := _snapshot(world)
			if actual != expected: _print_difference(expected, actual)
			_check(actual == expected and not world.world_state.in_bunker \
				and world.radiation_controller.bunker_zones.is_empty(), "each bunker radiation aggregate restores on surface with identical fields")
			var byte_equal := JsonStore.write_record(path, actual) == OK and FileAccess.get_file_as_bytes(path) == bytes
			_check(byte_equal, "both normalized bunker radiation files remain byte-identical")
			print("RADIATION_BUNKER_SAVE depth=%d round=%d BYTES_IDENTICAL=%s" % [depth, round_index + 1, str(byte_equal)])
		world.free()
		await _frames(4)

func _rejection() -> void:
	var status := _probe()
	status.radiation = 37.5
	var expected := status.to_dict()
	for mutation in ["missing_radiation", "negative", "too_high", "nonfinite", "missing_exposure", "too_long_damage"]:
		var bad := expected.duplicate(true)
		match mutation:
			"missing_radiation": bad.values.erase("radiation")
			"negative": bad.values.radiation = -1.0
			"too_high": bad.values.radiation = 101.0
			"nonfinite": bad.values.radiation = NAN
			"missing_exposure": bad.erase("radiation_exposure_remaining")
			"too_long_damage": bad.radiation_damage_remaining = 5.001
		_check(not status.from_dict(bad) and status.to_dict() == expected, "invalid radiation status rejected atomically: " + mutation)
	status.free()
	var world := await _world()
	var record := _snapshot(world)
	for mutation in ["missing", "not_dictionary", "unknown", "rng", "radius", "duplicate", "fractional_block"]:
		var bad: Dictionary = record.world.duplicate(true)
		match mutation:
			"missing": bad.erase("radiation")
			"not_dictionary": bad.radiation = []
			"unknown": bad.radiation.unknown = true
			"rng": bad.radiation.rng.state = "invalid"
			"radius": bad.radiation.surface_zones[0].radius = 700
			"duplicate": bad.radiation.surface_zones.append(bad.radiation.surface_zones[0].duplicate(true))
			"fractional_block": bad.radiation.surface_zones[0].block[0] = 0.5
		var candidate := load("res://world.tscn").instantiate() as GameWorld
		_check(not candidate.from_dict(bad), "invalid world radiation rejected before generation: " + mutation)
		candidate.free()
		_check(_snapshot(world) == record, "rejected radiation records preserve live world")
	world.free()
	await _frames(4)

func _print_difference(expected: Variant, actual: Variant, path := "") -> void:
	if expected is Dictionary and actual is Dictionary:
		for key in actual:
			if not expected.has(key): print("RECORD_DIFFERENCE extra=", path, "/", key)
		for key in expected:
			if not actual.has(key): print("RECORD_DIFFERENCE missing=", path, "/", key)
			elif expected[key] != actual[key]: _print_difference(expected[key], actual[key], path + "/" + str(key))
	elif expected is Array and actual is Array and expected.size() == actual.size():
		for index in range(expected.size()):
			if expected[index] != actual[index]: _print_difference(expected[index], actual[index], path + "/" + str(index))
	else:
		print("RECORD_DIFFERENCE path=", path, " expected=", expected, " actual=", actual)

func _lifetime() -> void:
	for pair in [[1.0, 5.0], [0.375, 2.125]]:
		var inactive := _probe()
		var record := inactive.to_dict()
		record.radiation_exposure_remaining = pair[0]
		record.radiation_damage_remaining = pair[1]
		_check(inactive.from_dict(record), "independent frozen fractional radiation periods accepted")
		var frozen := true
		for step in range(512):
			inactive.tick(0.1)
			var actual := inactive.to_dict()
			frozen = frozen and actual.radiation_exposure_remaining == pair[0] and actual.radiation_damage_remaining == pair[1]
		_check(frozen, "inactive fractional clock steps preserve both radiation periods exactly")
		var actual := inactive.to_dict()
		if not frozen:
			print("INACTIVE_RADIATION_CLOCK expected=", pair, " actual=", [actual.radiation_exposure_remaining, actual.radiation_damage_remaining])
		var restored := PlayerStatus.new()
		_check(restored.from_dict(actual), "inactive clock always produces a valid restorable radiation record")
		restored.free()
		inactive.free()
	var world := await _world()
	var status := world.player.status
	status.radiation = 40.0
	var before := status.to_dict()
	get_tree().paused = true
	await _frames(4)
	_check(status.to_dict() == before and world.radiation_controller.intensity_at_player() == -1.0, "tree pause freezes radiation clock and exposure")
	status.tick(10.0)
	_check(_radiation_snapshot(status) == _radiation_snapshot_record(before), "explicit status step cannot bypass the paused radiation gate")
	get_tree().paused = false
	for node: Node in [world.ground, world.entities, world.radiation_controller, world.player]:
		var previous_mode := node.process_mode
		node.process_mode = Node.PROCESS_MODE_DISABLED
		status.tick(10.0)
		_check(_radiation_snapshot(status) == _radiation_snapshot_record(before), "independent disabled actor or surface cannot settle radiation")
		node.process_mode = previous_mode
	world.bind_player(null)
	_check(not status.radiation_query.is_valid() and not world.radiation_hud.visible, "null binding clears old query and HUD")
	world.bind_player(world.get_node("Entities/Player"))
	_check(status.radiation_query.is_valid() and world.radiation_hud.visible, "rebind attaches exactly one query and HUD")
	remove_child(world)
	_check(world.radiation_controller.intensity_at_player() == -1.0, "detached world cannot expose player")
	status.tick(10.0)
	_check(_radiation_snapshot(status) == _radiation_snapshot_record(before), "detached world cannot settle radiation through an explicit status step")
	before = status.to_dict()
	add_child(world)
	await _frames(2)
	_check(status.to_dict() == before, "world reentry does not reset radiation or deadlines")
	world.free()
	await _frames(4)

func _radiation_snapshot(status: PlayerStatus) -> Array:
	return _radiation_snapshot_record(status.to_dict())

func _radiation_snapshot_record(record: Dictionary) -> Array:
	return [record.values.radiation, record.radiation_exposure_remaining, record.radiation_damage_remaining]
