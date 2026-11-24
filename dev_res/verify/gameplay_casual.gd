extends Node

const OUTPUT := "res://dev_res/verify/out/modes/"
const SLOT := 17004
const M = GameConfig.GameMode
const E = PlayerInventory.EquipmentType
# Project item ids, with the named equipment independent of respawn resources.
const TSHIRT := 111
const JEANS := 114
const MOTO_HELMET_RED := 131
const BULLETPROOF_VEST := 138
const KOLT_1911 := 191
const HATCHET := 151
const WESTERN_SPAWN_X := 600.0
const NORTHERN_SPAWN_MARGIN := 1500.0
const SOUTHERN_SPAWN_MARGIN := 3500.0
var _suite: Node

class SpawnFixture extends GameWorld:
	var accepted: Array[Vector2] = [Vector2(630.0, 4590.0), Vector2(630.0, 5610.0)]
	func is_spawn_position_valid(candidate: Vector2) -> bool:
		return candidate in accepted

func register(suite: Node, entries: Dictionary) -> void:
	_suite = suite
	entries["casual_forced_novice_and_saved_configuration_validation"] = _configuration
	entries["casual_trusted_death_drop_all_equipment_and_atomic_rejection"] = _drop_transaction
	entries["casual_exact_death_boundaries_and_preserved_player_aggregate"] = _boundaries
	entries["casual_repeated_deaths_do_not_duplicate_roots_or_character_rewards"] = _repeated
	entries["casual_full_slot_two_round_trips_and_next_random_spawn"] = _slots
	entries["casual_driving_death_releases_vehicle_and_retains_surface_world"] = _driving
	entries["casual_all_bunker_depths_return_to_surface_before_drop"] = _bunkers
	entries["casual_pause_reentry_unbinding_and_invalid_controller_records"] = _lifetime
	entries["casual_vitamin_effects_survive_death_until_their_own_deadline"] = _vitamins
	entries["casual_blocked_western_spawn_uses_fixed_fallback_without_more_random_draws"] = _spawn_fallback

func _check(value: bool, message: String) -> void:
	_suite._check(value, message)

func _frames(count: int) -> void:
	for frame in range(count):
		await get_tree().physics_frame
		await get_tree().process_frame

func _freeze(world: GameWorld) -> void:
	if not WorldActionContext.is_live(world) or not world.is_world_ready:
		return
	world._suspend_player_ticks(world.player)
	world.persistent_nodes.suspend_ticks()
	world.surface_services.suspend_ticks(world)
	world.airdrop_system.set_physics_process(false)
	world.vehicle_spawner.set_physics_process(false)
	world.creature_spawner.set_physics_process(false)
	if is_instance_valid(world.casual_respawn_controller):
		world.casual_respawn_controller.set_physics_process(false)
	for node in world.entities.get_children():
		if node is CreatureBody or node is DrivableVehicle:
			node.set_physics_process(false)

func _world(mode := M.CASUAL, level := 0) -> GameWorld:
	GameConfig.game_mode = mode
	GameConfig.difficulty = GameConfig.Difficulty.VETERAN
	GameConfig.map_seed = 1
	GameConfig.level = level
	TimeSystem.reset_run()
	var world := load("res://world.tscn").instantiate() as GameWorld
	world.deferred_start = true
	world.world_ready.connect(_freeze.bind(world))
	add_child(world)
	for frame in range(90):
		if world.is_world_prepared or world.restore_failed: break
		await _frames(1)
	_check(await world.finish_start(), "prepared world activates")
	_check(world.is_world_ready and not world.restore_failed, "world reaches ready state")
	return world

func _equipment(player: Player) -> Array[Dictionary]:
	var fixture: Node = load("res://dev_res/verify/gameplay_save.gd").new()
	var data: InventoryData = fixture._nested_inventory()
	fixture.free()
	for pair in [[E.CLOTHES, TSHIRT], [E.PANTS, JEANS], [E.HELMET, MOTO_HELMET_RED],
		[E.VEST, BULLETPROOF_VEST], [E.PISTOL, KOLT_1911], [E.MELEE_WEAPON, HATCHET]]:
		data.equipment_slots[pair[0]] = ItemCreator.create_item_from_id(pair[1])
	var pistol := data.equipment_slots[E.PISTOL] as RangedWeapon
	pistol.round = pistol.get_resource().ammo_types[0].create_instance()
	pistol.round.number = 4
	var pocket := data.equipment_slots[E.PLAYER_SLOT] as Gear
	var water := ItemCreator.create_item_from_id(ItemTestIds.PROJECT_WATER_BOTTLE) as NumberItem
	water.number = 3
	water.water_remaining = 0.0
	pocket.slots[0] = water
	_check(player.inventory.replace_data(data), "all equipment slots, nested spare bag and pocket contents installed")
	var records: Array[Dictionary] = []
	for item in pocket.slots:
		if item != null: records.append(item.to_dict())
	for type in range(E.CLOTHES, PlayerInventory.EQUIPMENT_SLOT_NUMBER):
		records.append(data.equipment_slots[type].to_dict())
	return records

func _ground(world: GameWorld) -> Array[WorldItem]:
	var nodes: Array[WorldItem] = []
	for node in world.entities.get_children():
		if node is WorldItem and node.source == WorldItem.Source.PLAYER:
			nodes.append(node)
	return nodes

func _check_drops(world: GameWorld, expected: Array[Dictionary], position: Vector2) -> void:
	var records: Array[String] = []
	var ids := {}
	var actual: Array[String] = []
	var bag: Gear
	var rifle: RangedWeapon
	var pistol: RangedWeapon
	var pocket_water: NumberItem
	for record in expected: records.append(JSON.stringify(record))
	for node in _ground(world):
		actual.append(JSON.stringify(node.instance.to_dict()))
		_check(not ids.has(node.persistent_id) and DroppedItems.valid_id(node.persistent_id), "unique persistent ground identity")
		ids[node.persistent_id] = true
		_check(node.global_position == position and PlayerInventory.get_inventory_owner(node.instance) == null,
			"each dropped root has one ground owner at death position")
		if node.instance.get_item_id() == ItemTestIds.PROJECT_MOUNTAIN_BACKPACK: bag = node.instance
		if node.instance.get_item_id() == ItemTestIds.PROJECT_M4_CARBINE: rifle = node.instance
		if node.instance.get_item_id() == KOLT_1911: pistol = node.instance
		if node.instance.get_item_id() == ItemTestIds.PROJECT_WATER_BOTTLE: pocket_water = node.instance
	records.sort()
	actual.sort()
	_check(actual == records and actual.size() == 9, "eight equipped roots and one pocket content drop without splitting contents")
	_check(bag != null and bag.durability == 72.5, "independent Mountain Backpack durability retained")
	_check(rifle != null and rifle.durability == 63.5 and rifle.round != null and rifle.round.number == 11 \
		and pistol != null and pistol.round != null and pistol.round.number == 4,
		"independent M4 Carbine and Kolt 1911 durability and loaded ammunition survive full-root drop")
	_check(pocket_water != null and pocket_water.number == 3 and pocket_water.water_remaining == 0.0,
		"empty Water Bottle from pocket keeps quantity three without refilling")
	if bag != null:
		var nested := bag.slots[0] as Gear
		_check(nested != null and nested.durability == 44.25 and nested.slots[0].number == 3 \
			and nested.slots[0].water_remaining == 37.5 and nested.slots[1].water_remaining == 0.0 \
			and nested.slots[2].water_remaining == 12.5 and nested.slots[3].water_remaining == 0.0,
			"partial and empty Water Bottle and Canteen quantities remain independent")
		_check(nested.slots[4].food_remaining == 50.0 and bag.slots[1].food_remaining == 25.0,
			"MRE Ration 1 and MRE Ration 2 food portions remain partial")

func _configuration() -> void:
	GameConfig.game_mode = M.NORMAL
	GameConfig.difficulty = GameConfig.Difficulty.VETERAN
	GameConfig.game_mode = M.CASUAL
	_check(GameConfig.difficulty == GameConfig.Difficulty.NOVICE and GameConfig.is_mode_open(M.CASUAL), "selecting casual enforces novice")
	GameConfig.difficulty = GameConfig.Difficulty.REGULAR
	_check(GameConfig.difficulty == GameConfig.Difficulty.NOVICE, "later difficulty mutation cannot bypass the mode")
	var valid := GameConfig.to_dict()
	var bad := valid.duplicate(true)
	bad.difficulty = GameConfig.Difficulty.VETERAN
	_check(not GameConfig.from_dict(bad) and GameConfig.to_dict() == valid, "inconsistent saved casual difficulty rejected before mutation")
	GameConfig.game_mode = M.NORMAL
	GameConfig.difficulty = GameConfig.Difficulty.VETERAN
	_check(GameConfig.difficulty == GameConfig.Difficulty.VETERAN, "ordinary mode keeps requested difficulty")

func _drop_transaction() -> void:
	var world := await _world(M.NORMAL)
	var player := world.player
	var expected := _equipment(player)
	var before := player.inventory.data.to_dict()
	_check(not player.inventory.drop_all_on_death() and _ground(world).is_empty(), "living inventory rejects trusted death command")
	player.status.health = 0.0
	var sink := player.inventory.world_drop
	var reentry: Array[bool] = []
	player.inventory.world_drop = func(_items, _position):
		reentry.append(player.inventory.drop_all_on_death())
		reentry.append(player.inventory.replace_data(InventoryData.new()))
		return false
	_check(not player.inventory.drop_all_on_death() and player.inventory.data.to_dict() == before \
		and _ground(world).is_empty() and reentry == [false, false], "failed sink preserves inventory atomically and rejects reentry")
	player.inventory.world_drop = sink
	var notifications: Array[Item] = []
	player.inventory.item_dropped.connect(func(item, _position): notifications.append(item))
	_check(player.inventory.drop_all_on_death(), "trusted dead inventory drops complete validated set")
	_check_drops(world, expected, player.global_position)
	_check(notifications.size() == 9 and (player.inventory.equipment_slots[E.PLAYER_SLOT] as Gear).slots.all(func(item): return item == null),
		"each root notified once and built-in pocket retained empty")
	_check(player.inventory.drop_all_on_death() and notifications.size() == 9 and _ground(world).size() == 9,
		"repeated empty death command has no duplicate drops")
	world.free()
	await _frames(4)

func _die(world: GameWorld) -> void:
	world.player.status.health = 0.0
	await _frames(2)
	_check(world.casual_respawn_controller.respawning and world.player.status.health == 0.0,
		"real died signal prepares deferred respawn while player remains dead")

func _check_revived(world: GameWorld, player: Player, progression: Dictionary) -> void:
	_check(world.player == player and player.status.health == 100.0 and player.status.hunger == 50.0 \
		and player.status.thirst == 50.0 and player.status.temperature == 50.0, "same aggregate revives with independently specified values")
	_check(not player.status.is_bleeding and not player.status.is_sick and not player.status.action_runner.active,
		"revival clears bleeding infection and consumption")
	_check(player.progression.to_dict() == progression and player.input_enabled and player.locks.allows(ControlLocks.ALL),
		"progression and earned perks preserved while own control locks release")
	_check(player.inventory.equipment_slots[E.CLOTHES].get_item_id() == TSHIRT \
		and player.inventory.equipment_slots[E.PANTS].get_item_id() == JEANS \
		and player.inventory.equipment_slots.slice(E.HELMET).all(func(item): return item == null),
		"only named Tshirt and Jeans reissued without other character rewards")
	_check(world.is_spawn_position_valid(player.global_position), "normal collision mask confirms actual safe spawn")

func _boundaries() -> void:
	var world := await _world()
	var player := world.player
	var roots := _equipment(player)
	_check(player.progression.from_dict({"experience": 816, "learned": ["runner", "metabolism", "eye", "farmer"],
		"bought_count": 2, "passive_elapsed": 9.5, "energy_remaining": 4.25, "notification_shown": true}), "all progression fields set independently")
	player.status.is_sick = true
	player.status.is_bleeding = true
	player.status.radiation = 37.5
	player.status.begin_item_use(ItemCreator.get_resource(ItemTestIds.PROJECT_APPLE), PlayerStatus.ItemUseKind.CONSUME)
	var rng_before := SaveRecord.rng_to_dict(player.status.survival_rng)
	var position := player.global_position
	var layer := player.collision_layer
	var mask := player.collision_mask
	await _die(world)
	var progression := player.progression.to_dict()
	_check(progression.energy_remaining == 0.0 and progression.experience == 816 and progression.bought_count == 2,
		"death clears temporary drink boost without resetting earned progress")
	_check_drops(world, roots, position)
	_check(world.to_dict().is_empty() and player.collision_layer == 0 and player.collision_mask == 0, "death window cannot save and body collision disabled")
	world.casual_respawn_controller.tick(2.999)
	_check(player.global_position == position and player.status.health == 0.0, "no relocation before three seconds")
	world.casual_respawn_controller.tick(0.001)
	_check(player.status.health == 0.0 and player.collision_layer == layer and player.collision_mask == mask,
		"relocation boundary restores normal collision but waits before revival")
	world.casual_respawn_controller.tick(0.199)
	_check(player.status.health == 0.0, "settling interval does not revive early")
	world.casual_respawn_controller.tick(0.001)
	_check_revived(world, player, progression)
	_check(player.status.radiation == 37.5 and SaveRecord.rng_to_dict(player.status.survival_rng) == rng_before,
		"revival preserves pollution and survival random stream")
	_check(world.casual_respawn_controller.respawn_count == 1 and not world.to_dict().is_empty(), "completed respawn count enters live world save")
	world.free()
	await _frames(4)

func _repeated() -> void:
	var world := await _world()
	var player := world.player
	_equipment(player)
	var progression := player.progression.to_dict()
	await _die(world)
	player.died.emit()
	await _frames(2)
	_check(_ground(world).size() == 9, "duplicate death signal cannot duplicate first drop batch")
	world.casual_respawn_controller.tick(3.2)
	_check_revived(world, player, progression)
	var first_rng: Dictionary = world.to_dict().casual.rng
	var first_position := player.global_position
	await _die(world)
	world.casual_respawn_controller.tick(3.2)
	_check_revived(world, player, progression)
	_check(world.casual_respawn_controller.respawn_count == 2 and _ground(world).size() == 11 \
		and world.to_dict().casual.rng != first_rng and player.global_position != first_position,
		"second death drops only renewed clothes and advances independent spawn stream")
	world.free()
	await _frames(4)

func _slots() -> void:
	SaveSystem.world_changed.connect(_freeze)
	var config := {"difficulty": GameConfig.Difficulty.NOVICE, "game_mode": M.CASUAL,
		"map_seed": "1", "level": 0, "density": GameConfig.SurvivalDensity.START, "character_id": CharacterProfile.WHITE_ID}
	_check(await SaveSystem.start_new_run(config, SLOT) == OK, "actual casual run automatically writes its slot")
	var world := get_tree().current_scene as GameWorld
	_equipment(world.player)
	_check(Stats.from_dict(load("res://dev_res/verify/gameplay_stats.gd")._record()), "nondefault statistics enter aggregate")
	_check(SaveSystem.save_slot(SLOT) == OK, "alive slot saved before death")
	var alive_bytes := FileAccess.get_file_as_bytes(SaveSystem.slot_path(SLOT))
	await _die(world)
	_check(SaveSystem.has_slot(SLOT) and FileAccess.get_file_as_bytes(SaveSystem.slot_path(SLOT)) == alive_bytes \
		and SaveSystem.save_slot(SLOT) != OK, "casual death keeps last live slot and refuses to save dead aggregate")
	world.casual_respawn_controller.tick(3.2)
	await _frames(2)
	var expected := SaveSystem.inspect_slot(SLOT)
	_check(expected.error == OK and expected.data.world.casual.respawn_count == 1 \
		and expected.data.world.dropped.items.size() == 9, "completion automatically writes revived player and every drop")
	var fixture_rng := _safe_western_rng(world)
	expected.data.world.casual.rng = SaveRecord.rng_to_dict(fixture_rng)
	_check(JsonStore.write_record(SaveSystem.slot_path(SLOT), expected.data) == OK,
		"saved fixture selects a known legal western candidate with an independent random stream")
	_check(await SaveSystem.load_slot(SLOT) == OK, "independent fixture enters the actual world before canonical saving")
	world = get_tree().current_scene as GameWorld
	_check(SaveSystem.save_slot(SLOT) == OK and SaveSystem.inspect_slot(SLOT).data == expected.data,
		"fixture preserves every field while normalizing JSON integer representations")
	var bytes := FileAccess.get_file_as_bytes(SaveSystem.slot_path(SLOT))
	for round_index in range(2):
		var previous: WeakRef = weakref(world.player)
		_check(await SaveSystem.load_slot(SLOT) == OK, "actual full slot loads through temporary world")
		world = get_tree().current_scene as GameWorld
		_check(previous.get_ref() == null, "old player truly freed between save rounds")
		_check(SaveSystem.save_slot(SLOT) == OK and SaveSystem.inspect_slot(SLOT).data == expected.data \
			and FileAccess.get_file_as_bytes(SaveSystem.slot_path(SLOT)) == bytes, "all world stats and player fields retain exact file bytes")
		print("CASUAL_SLOT_ROUND=%d ALL_SECTIONS_EQUAL=true BYTES_IDENTICAL=true" % (round_index + 1))
	var spawn_rng := RandomNumberGenerator.new()
	SaveRecord.restore_rng(spawn_rng, expected.data.world.casual.rng)
	var next_position := _western_candidate(world, spawn_rng)
	_check(world.is_spawn_position_valid(next_position), "independent western fixture candidate remains collision legal after both restores")
	var next_rng := SaveRecord.rng_to_dict(spawn_rng)
	await _die(world)
	world.casual_respawn_controller.tick(3.2)
	_check(world.player.global_position == next_position and world.casual_respawn_controller.respawn_count == 2 \
		and world.to_dict().casual.rng == next_rng,
		"loaded random state chooses the independently calculated western spawn with exactly one draw")
	var continued_rng := RandomNumberGenerator.new()
	SaveRecord.restore_rng(continued_rng, world.to_dict().casual.rng)
	_check(continued_rng.randi() == spawn_rng.randi(), "next random sample matches the independently advanced spawn stream")
	await _frames(2)
	_check(SaveSystem.inspect_slot(SLOT).data.world.casual.respawn_count == 2, "repeated completion saves new count once")
	await SaveSystem.return_to_menu(false)
	SaveSystem.world_changed.disconnect(_freeze)
	_check(SaveSystem.delete_slot(SLOT) == OK, "dedicated save slot removed")
	SaveSystem.active_slot = SaveSystem.DEFAULT_SLOT
	await _frames(4)

func _western_candidate(world: GameWorld, rng: RandomNumberGenerator) -> Vector2:
	var map_height := float(WorldGrid.SIZE_IN_BLOCKS * WorldGrid.BLOCK_PX)
	return world.ground.to_global(Vector2(WESTERN_SPAWN_X,
		rng.randf_range(NORTHERN_SPAWN_MARGIN, map_height - SOUTHERN_SPAWN_MARGIN)))

func _safe_western_rng(world: GameWorld) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	for seed_value in range(1, 100):
		rng.seed = seed_value
		var initial_state := rng.state
		if world.is_spawn_position_valid(_western_candidate(world, rng)):
			rng.state = initial_state
			return rng
	_check(false, "fixture must offer a collision legal western candidate")
	return rng

func _spawn_fallback() -> void:
	var fixture := SpawnFixture.new()
	fixture.ground = Ground.new()
	fixture.add_child(fixture.ground)
	fixture.ground.grid = WorldGrid.new()
	for y in range(WorldGrid.SIZE_IN_BLOCKS):
		for x in range(WorldGrid.SIZE_IN_BLOCKS):
			fixture.ground.grid.set_block(Vector2i(x, y), WorldGrid.BlockType.WATER)
	fixture.ground.grid.set_block(Vector2i(0, 4), WorldGrid.BlockType.EMPTY)
	fixture.ground.grid.set_block(Vector2i(0, 5), WorldGrid.BlockType.EMPTY)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var oracle := RandomNumberGenerator.new()
	oracle.seed = 1
	var preferred := _western_candidate(fixture, oracle)
	_check(preferred.y > 5100.0 and preferred.y < 5610.0 and not fixture.is_spawn_position_valid(preferred),
		"fixture blocks the single western draw between two known empty blocks")
	_check(fixture._find_spawn_position(rng) == Vector2(630.0, 5610.0) and rng.state == oracle.state,
		"blocked western candidate falls back to the fixed safe tile in the nearer block without another draw")
	_check(rng.randi() == oracle.randi(), "fallback preserves the independent next random sample")
	fixture.free()

func _vitamins() -> void:
	var effects: Array[NumberItemResource] = [preload("res://item/res/number_item/vitamins.tres"),
		preload("res://item/res/status_item/cloudberry.tres"), preload("res://item/res/status_item/nuko_cola.tres")]
	for resource in effects:
		var world := await _world()
		var player := world.player
		for effect_remaining in [20.0, 3.201, 3.2, 3.199]:
			player.status.hunger = 100.0
			player.status.thirst = 100.0
			player.status.temperature = 100.0
			_check(player.status.begin_item_use(resource, PlayerStatus.ItemUseKind.CONSUME), "real vitamin-producing consumption starts")
			player.status.tick(player.status.item_use_remaining)
			player.status.tick(resource.consumable.vitamin_seconds - effect_remaining)
			_check(is_equal_approx(player.status.vitamin_remaining, effect_remaining), "effect deadline fixture is independent of death and respawn")
			var random_before := SaveRecord.rng_to_dict(player.status.survival_rng)
			await _die(world)
			_check(is_equal_approx(player.status.vitamin_remaining, effect_remaining), "casual death preserves active effect deadline")
			world.casual_respawn_controller.tick(3.2)
			var expected_remaining := maxf(0.0, effect_remaining - 3.2)
			_check(player.status.health == 100.0 and is_equal_approx(player.status.vitamin_remaining, expected_remaining) \
				and player.status.vitamins_active == (expected_remaining > 0.0), "death wait consumes effect duration and revival preserves only unexpired effects")
			_check(SaveRecord.rng_to_dict(player.status.survival_rng) == random_before, "death wait does not advance survival random stream")
			if expected_remaining > 0.0:
				player.status.tick(expected_remaining - 0.0001)
				_check(player.status.vitamins_active, "preserved effect remains active just before its deadline")
				player.status.tick(0.0001)
				_check(not player.status.vitamins_active, "preserved effect ends at its own deadline")
		world.free()
		await _frames(4)
	var ordinary := await _world(M.NORMAL)
	ordinary.player.status.start_vitamins(60.0)
	ordinary.player.status.health = 0.0
	_check(not ordinary.player.status.vitamins_active, "permanent death still terminates the effect")
	ordinary.free()
	await _frames(4)

func _driving() -> void:
	var world := await _world()
	var player := world.player
	_equipment(player)
	var car := world.vehicle_spawner.vehicles()[0]
	player.global_position = car.global_position
	_check(car.enter(player) and player.is_driving(), "real generated vehicle is driven before death")
	var saved := car.to_dict()
	await _die(world)
	_check(car.driver == null and not player.is_driving() and car.to_dict() == saved,
		"death releases driver while preserving vehicle health fuel and movement")
	world.casual_respawn_controller.tick(3.2)
	_check(player.status.health == 100.0 and car.driver == null and world.vehicle_spawner.vehicles().has(car), "revival keeps same surface vehicle")
	world.free()
	await _frames(4)

func _bunkers() -> void:
	for depth in range(1, 4):
		var world := await _world(M.CASUAL, depth)
		var player := world.player
		var roots := _equipment(player)
		var entrance: BunkerEntrance
		for site in world.event_sites:
			if site is BunkerEntrance: entrance = site
		_check(entrance != null, "bunker depth has an entrance")
		player.global_position = entrance.global_position
		await _frames(3)
		entrance.request_entry(player)
		world.bunker_host.dialog.button_action()
		for frame in range(120):
			if not world.bunker_host.transitioning: break
			await _frames(1)
		_check(world.world_state.in_bunker and world.bunker_host.bunker != null, "actual bunker entry completes")
		world._suspend_player_ticks(player)
		var surface_position := world.world_state.surface_position
		await _die(world)
		_check(not world.world_state.in_bunker and world.bunker_host.bunker == null and player.get_parent() == world.entities \
			and entrance.reopen_remaining > 0.0 and world.ground.can_process(), "death exits bunker closes entrance and resumes surface services")
		_check_drops(world, roots, surface_position)
		world.casual_respawn_controller.tick(3.2)
		_check(player.status.health == 100.0 and world.is_spawn_position_valid(player.global_position), "each bunker death revives safely on surface")
		world.free()
		await _frames(4)

func _lifetime() -> void:
	var world := await _world()
	var expected := world.to_dict()
	for mutation in ["missing", "array", "rng", "count", "extra"]:
		var bad := expected.duplicate(true)
		match mutation:
			"missing": bad.erase("casual")
			"array": bad.casual = []
			"rng": bad.casual.rng.state = "invalid"
			"count": bad.casual.respawn_count = -1
			"extra": bad.casual.extra = true
		var candidate := load("res://world.tscn").instantiate() as GameWorld
		_check(not candidate.from_dict(bad), "invalid controller record rejected before generation: " + mutation)
		candidate.free()
		_check(world.to_dict() == expected, "invalid candidate leaves live aggregate unchanged")
	await _die(world)
	var controller := world.casual_respawn_controller
	get_tree().paused = true
	controller.tick(100.0)
	_check(controller.remaining == 3.2 and world.player.status.health == 0.0, "explicit tick cannot bypass pause")
	get_tree().paused = false
	remove_child(world)
	controller.tick(100.0)
	_check(controller.remaining == 3.2, "detached controller cannot advance death timer")
	add_child(world)
	await _frames(2)
	controller.tick(3.2)
	_check(world.player.status.health == 100.0 and controller.respawn_count == 1, "world reentry resumes existing pending death once")
	await _die(world)
	var old_player := world.player
	world.bind_player(null)
	controller.tick(100.0)
	_check(old_player.status.health == 0.0 and not controller.respawning and old_player.collision_layer != 0,
		"null binding cancels old respawn and restores collision without reviving old player")
	world.free()
	await _frames(4)
	world = await _world(M.NORMAL)
	_check(world.casual_respawn_controller == null and world.to_dict().casual.is_empty(), "ordinary world carries no casual controller")
	world.free()
	await _frames(4)
