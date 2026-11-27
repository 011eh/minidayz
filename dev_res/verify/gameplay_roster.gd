extends Node

const OUTPUT := "res://dev_res/verify/out/modes/"
const C = CharacterUnlocks.Character
const E = PlayerInventory.EquipmentType
## Project item ids: Pipe Wrench, Jacket, Moto Helmet, Moto Helmet Red, Gorka Pants, Gorka Jacket, Gorka Helmet.
const PIPE_WRENCH := 157
const JACKET := 102
const MOTO_HELMET := 130
const MOTO_HELMET_RED := 131
const GORKA_PANTS := 112
const GORKA_JACKET := 98
const GORKA_HELMET := 127
const TEST_LETHAL_DAMAGE := 10000.0
const UNAVAILABLE_CHARACTERS := [C.MANIAC, C.BANDIT, C.HANZO, C.JASMINE, C.AIKA]
var _suite: Node

func register(suite: Node, entries: Dictionary) -> void:
	_suite = suite
	entries["roster_fifteen_names_defaults_and_feature_availability"] = _catalog
	entries["roster_zombie_threshold_all_difficulties"] = _zombies
	entries["roster_successful_bandage_threshold_all_difficulties"] = _bandages
	entries["roster_fist_kill_threshold_all_difficulties"] = _fists
	entries["roster_biker_both_helmets_slots_and_difficulty"] = _biker
	entries["roster_survival_day_boundary_and_veteran_requirement"] = _survival
	entries["roster_survival_real_clock_dawn_and_restore"] = _survival_clock
	entries["roster_gorka_equipment_slots_and_veteran_requirement"] = _gorka
	entries["roster_human_requirements_remain_unavailable_and_island_travel_opens_kate"] = _future_requirements
	entries["roster_kate_selection_and_account_persistence"] = _kate_profile
	entries["roster_every_seed_mode_blocks_unlocks_but_keeps_account"] = _seed_modes
	entries["roster_invalid_contexts_cannot_qualify"] = _bad_contexts
	entries["roster_profile_complete_two_file_round_trips"] = _profile_round_trips
	entries["roster_profile_character_preference_validation_and_atomic_storage"] = _profile_preference
	entries["roster_profile_bad_records_preserve_existing_unlocks"] = _bad_records
	entries["roster_profile_missing_corrupt_and_version_files_preserve_bytes"] = _bad_files
	entries["roster_profile_notifications_reject_nested_mutations"] = _reentry
	entries["roster_real_world_equipment_stats_and_account_reset_isolation"] = _real_events
	entries["roster_real_world_profile_write_failure_retries_atomically"] = _write_failure
	entries["roster_real_world_dead_unbound_and_unprepared_players_cannot_unlock"] = _inactive_players
	entries["roster_bunker_all_depths_share_kill_stats_and_account_progress"] = _bunker_kills

func _check(value: bool, message: String) -> void:
	_suite._check(value, message)

func _context() -> Dictionary:
	return {"stats": RunStats.initial_record(), "equipment": {}, "days": 1, "minute_of_day": 361,
		"difficulty": GameConfig.Difficulty.VETERAN, "game_mode": GameConfig.GameMode.NORMAL, "level": 0}

func _earned(context: Dictionary, character_id: int) -> bool:
	return character_id in CharacterUnlocks.qualifying_ids(context)

func _catalog() -> void:
	var roster := CharacterUnlocks.new()
	var names := ["White", "Yellow", "Black", "Redneck", "Doc", "Boxer", "Maniac", "Biker", "Bandit", "Hanzo",
		"Survivalist", "Veteran", "Kate", "Jasmine", "Aika"]
	for id in range(C.WHITE, C.AIKA + 1):
		_check(CharacterUnlocks.character_name(id) == names[id - 1], "all fifteen character names match the menu")
		_check(roster.is_unlocked(id) == (id <= 3), "only the three base survivors start unlocked")
		_check(roster.can_select(id) == (id <= 3), "all other survivors require earned account data")
		if id in UNAVAILABLE_CHARACTERS:
			_check(not CharacterUnlocks.is_open(id) and not CharacterUnlocks.unavailable_reason(id).is_empty(),
				"characters needing absent gameplay explain why selection is disabled")
		if id == C.KATE:
			_check(CharacterUnlocks.is_open(id) and CharacterUnlocks.unavailable_reason(id).is_empty(),
				"Kate is selectable after the island travel feature is available")
	for id in [-1, 0, 16]:
		_check(not roster.is_unlocked(id) and not roster.can_select(id) and CharacterUnlocks.character_name(id).is_empty(),
			"unknown characters never fall back to a selectable survivor")
	_check(roster.to_dict() == {"version": 1, "unlocked": []}, "default unlocks and run progress are not stored in the account")
	roster.free()

func _threshold(character_id: int, key: String, required: int) -> void:
	for difficulty in range(3):
		var context := _context()
		context.difficulty = difficulty
		if key == "zeds_killed_fist": context.stats.zeds_killed = 10
		context.stats[key] = required - 1
		_check(not _earned(context, character_id), "one action below the requirement stays locked")
		for count in [required, required + 1]:
			context.stats[key] = count
			if key == "zeds_killed_fist": context.stats.zeds_killed = count
			_check(_earned(context, character_id), "threshold qualifies at every allowed difficulty and survives a missed observation")

func _zombies() -> void:
	for difficulty in range(3):
		var context := _context()
		context.difficulty = difficulty
		for kills in [4, 5, 6]:
			_set_shotgun_progress(context.stats, kills)
			_check(_earned(context, C.REDNECK) == (kills >= 5), "Redneck requires five lethal shotgun kills at every difficulty")
		context.stats = RunStats.initial_record()
		context.stats.zeds_killed = 5
		_check(not _earned(context, C.REDNECK), "a total without lethal shotgun evidence cannot unlock Redneck")

static func _set_shotgun_progress(stats: Dictionary, kills: int) -> void:
	var remington := str(ItemTestIds.PROJECT_REMINGTON_870)
	stats.zeds_killed = kills
	stats.kills_by_target = {"zed_normal": kills}
	stats.kills_by_weapon = {remington: kills}
	stats.kills_by_weapon_target = {remington: {"zed_normal": kills}}

func _bandages() -> void:
	for difficulty in range(3):
		var context := _context()
		context.difficulty = difficulty
		context.stats.bleeding_stopped = 100
		context.stats.consumptions_by_item[str(ItemTestIds.PROJECT_RAG)] = 100
		_check(not _earned(context, C.DOC), "Rag and general bleeding totals do not replace Bandage completion")
		for completed in [5, 6, 7]:
			context.stats.consumptions_by_item[str(ItemTestIds.PROJECT_BANDAGE)] = completed
			_check(_earned(context, C.DOC) == (completed >= 6), "Doc requires six completed Bandage uses at every difficulty")

func _fists() -> void:
	_threshold(C.BOXER, "zeds_killed_fist", 10)

func _biker() -> void:
	for difficulty in range(3):
		for helmet in [MOTO_HELMET, MOTO_HELMET_RED]:
			var context := _context()
			context.difficulty = difficulty
			context.equipment = {E.MELEE_WEAPON: PIPE_WRENCH, E.CLOTHES: JACKET, E.HELMET: helmet}
			_check(_earned(context, C.BIKER) == (difficulty >= GameConfig.Difficulty.REGULAR), "both helmets require regular or veteran")
			for slot in [E.MELEE_WEAPON, E.CLOTHES, E.HELMET]:
				var missing := context.duplicate(true)
				missing.equipment.erase(slot)
				_check(not _earned(missing, C.BIKER), "each required equipped member is necessary")
			var wrong_slot := context.duplicate(true)
			wrong_slot.equipment[E.PLAYER_SLOT] = PIPE_WRENCH
			wrong_slot.equipment.erase(E.MELEE_WEAPON)
			_check(not _earned(wrong_slot, C.BIKER), "carried or incorrectly slotted equipment cannot replace the melee slot")

func _survival() -> void:
	for difficulty in range(3):
		var context := _context()
		context.difficulty = difficulty
		for day in [7, 8, 9]:
			context.days = day
			for minute in [0, 359, 360, 1439]:
				context.minute_of_day = minute
				_check(_earned(context, C.SURVIVALIST) == (difficulty == 2 and (day > 8 or (day == 8 and minute >= 360))),
					"Survivalist requires the eighth dawn on veteran, including later observations")
	for bad_minute in [-1, 1440, 359.5, null]:
		var context := _context()
		context.days = 9
		context.minute_of_day = bad_minute
		_check(not _earned(context, C.SURVIVALIST), "invalid minute cannot qualify a survivor")

func _survival_clock() -> void:
	var world := await _world()
	GameConfig.difficulty = GameConfig.Difficulty.VETERAN
	var stats := RunStats.new()
	add_child(stats)
	stats.bind_world(world)
	TimeSystem.reset_run(1439, 7)
	var path := OUTPUT + "survival_clock.json"
	for sample in [[1.5, 8, 0, false], [538.5, 8, 359, false], [1.5, 8, 360, true], [1620.0, 9, 0, true]]:
		TimeSystem.advance(sample[0])
		_check(TimeSystem.day_count == sample[1] and TimeSystem.total_minutes == sample[2], "clock reaches the independent midnight or dawn sample")
		_check(_earned(stats.unlock_context(), C.SURVIVALIST) == sample[3], "live statistics enforce the full dawn threshold")
		_check(JsonStore.write_record(path, TimeSystem.to_dict()) == OK, "clock threshold has a real saved record")
		for restore_index in range(2):
			var record := JsonStore.read_record(path)
			TimeSystem.reset_run()
			_check(record.error == OK and TimeSystem.from_dict(record.data), "restore clock on either side of the dawn threshold")
			_check(_earned(stats.unlock_context(), C.SURVIVALIST) == sample[3], "restored statistics retain the full dawn threshold")
	stats.free()
	world.free()
	await get_tree().process_frame

func _gorka() -> void:
	for difficulty in range(3):
		var context := _context()
		context.difficulty = difficulty
		context.equipment = {E.PANTS: GORKA_PANTS, E.CLOTHES: GORKA_JACKET, E.HELMET: GORKA_HELMET}
		_check(_earned(context, C.VETERAN) == (difficulty == GameConfig.Difficulty.VETERAN), "complete Gorka outfit needs veteran")
		for slot in [E.PANTS, E.CLOTHES, E.HELMET]:
			var missing := context.duplicate(true)
			missing.equipment.erase(slot)
			_check(not _earned(missing, C.VETERAN), "every Gorka part must be in its equipped slot")

func _future_requirements() -> void:
	var cases := [{"id": C.BANDIT, "key": "bandits_killed_magnum", "threshold": 3, "difficulty": 1},
		{"id": C.HANZO, "key": "armed_bandits_killed", "threshold": 5, "difficulty": 2},
		{"id": C.AIKA, "key": "tasks_completed", "threshold": 3, "difficulty": 2}]
	for entry in cases:
		for difficulty in range(3):
			for count in [entry.threshold - 1, entry.threshold]:
				var context := _context()
				context.difficulty = difficulty
				context.stats.bandits_killed = 20
				context.stats[entry.key] = count
				_check(_earned(context, entry.id) == (count >= entry.threshold and difficulty >= entry.difficulty),
					"future human counters have their independently specified threshold and difficulty")
	for difficulty in range(3):
		for path in [0, 1, 2]:
			var context := _context()
			context.difficulty = difficulty
			context.stats.karma = 89
			context.stats.karma_path = path
			_check(_earned(context, C.JASMINE) == (difficulty == 2 and path == 2), "karma maximum alone cannot replace the ordered path")
		for level in range(4):
			for vehicles in [[], ["uaz"], ["volga"], ["uaz", "volga"]]:
				var context := _context()
				context.difficulty = difficulty
				context.level = level
				context.stats.vehicles_by_level[str(level)] = vehicles
				_check(_earned(context, C.KATE) == (difficulty == 2 and level == 3 and vehicles.size() == 2),
					"both distinct vehicles must be driven on the final island and veteran difficulty")
	var context := _context()
	context.stats.bandits_killed = 100
	_check(not _earned(context, C.MANIAC), "unidentified melee-hit flag is not guessed from total bandit kills")
	var roster := CharacterUnlocks.new()
	_check(roster.from_dict({"version": 1, "unlocked": UNAVAILABLE_CHARACTERS + [C.KATE]}), "future account unlocks remain representable")
	for id in UNAVAILABLE_CHARACTERS:
		_check(roster.is_unlocked(id) and not roster.can_select(id), "an imported unlock does not enable absent gameplay")
	_check(roster.can_select(C.KATE), "an earned Kate account unlock enables selection")
	roster.free()

func _kate_profile() -> void:
	var path := OUTPUT + "kate_account.json"
	var expected := {"version": 1, "unlocked": [C.KATE], "preferred_character": C.KATE}
	var roster := CharacterUnlocks.new()
	_check(JsonStore.write_record(path, {"version": 1, "unlocked": [C.KATE]}) == OK
		and roster.load_profile(path) == OK and roster.can_select(C.KATE), "old Kate account unlocks become selectable")
	_check(roster.remember_character(C.KATE) == OK and roster.to_dict() == expected,
		"Kate preference is committed with the existing account unlock")
	roster.free()
	roster = CharacterUnlocks.new()
	_check(roster.load_profile(path) == OK and roster.can_select(C.KATE) and roster.preferred_character() == C.KATE,
		"a fresh account instance restores selectable Kate and her preference")
	_check(CharacterUnlocks.unlock_requirement(C.KATE).contains("island 4"), "Kate description uses the fourth island number")
	roster.free()

func _seed_modes() -> void:
	var context := _context()
	_set_shotgun_progress(context.stats, 20)
	context.stats.zeds_killed_fist = 10
	context.stats.bleeding_stopped = 6
	context.stats.consumptions_by_item[str(ItemTestIds.PROJECT_BANDAGE)] = 6
	context.stats.bandits_killed = 10
	context.stats.bandits_killed_magnum = 3
	context.stats.armed_bandits_killed = 5
	context.stats.tasks_completed = 3
	context.stats.karma_path = 2
	context.stats.vehicles_by_level["3"] = ["uaz", "volga"]
	context.level = 3
	context.days = 8
	context.equipment = {E.MELEE_WEAPON: PIPE_WRENCH, E.CLOTHES: JACKET, E.HELMET: MOTO_HELMET}
	var roster := CharacterUnlocks.new()
	roster.from_dict({"version": 1, "unlocked": [C.BIKER]})
	_check(not CharacterUnlocks.qualifying_ids(context).is_empty(), "normal run can qualify")
	for mode in range(GameConfig.GameMode.GUNNER_ZEDS, GameConfig.GameMode.TARGET_DROP + 1):
		context.game_mode = mode
		_check(CharacterUnlocks.qualifying_ids(context).is_empty(), "each seed mode disables every unlock rule")
		_check(roster.can_select(C.BIKER), "seed play does not remove a previous account unlock")
	roster.free()

func _bad_contexts() -> void:
	var context := _context()
	_set_shotgun_progress(context.stats, 5)
	for key in context:
		var bad := context.duplicate(true)
		bad.erase(key)
		_check(CharacterUnlocks.qualifying_ids(bad).is_empty(), "missing context cannot qualify")
	for mutation in ["stats", "equipment", "slot", "item", "days", "difficulty", "mode", "level"]:
		var bad := context.duplicate(true)
		match mutation:
			"stats": bad.stats.zeds_killed = -1
			"equipment": bad.equipment = []
			"slot": bad.equipment = {"8": PIPE_WRENCH}
			"item": bad.equipment = {E.MELEE_WEAPON: -1}
			"days": bad.days = 7.5
			"difficulty": bad.difficulty = 3
			"mode": bad.game_mode = 9
			"level": bad.level = 4
		_check(CharacterUnlocks.qualifying_ids(bad).is_empty(), "malformed context cannot earn an account unlock")

func _profile_round_trips() -> void:
	var path := OUTPUT + "account_round_trip.json"
	var expected := {"version": 1, "unlocked": range(4, 16)}
	var roster := CharacterUnlocks.new()
	_check(JsonStore.write_record(path, expected) == OK and roster.load_profile(path) == OK, "complete account file loads")
	var bytes := FileAccess.get_file_as_bytes(path)
	for round_index in range(2):
		roster.free()
		roster = CharacterUnlocks.new()
		_check(roster.load_profile(path) == OK and roster.to_dict() == expected, "fresh roster restores every unlocked character")
		var detached := roster.to_dict()
		detached.unlocked.clear()
		_check(roster.to_dict() == expected, "returned account arrays cannot mutate the roster")
		_check(roster.save_profile() == OK and FileAccess.get_file_as_bytes(path) == bytes, "both real account files remain byte identical")
	_check(roster.from_dict({"version": 1.0, "unlocked": [15.0, 4.0, 8.0]}) and roster.to_dict().unlocked == [4, 8, 15],
		"JSON integer values normalize and unlock ids sort")
	roster.free()

func _bad_records() -> void:
	var roster := CharacterUnlocks.new()
	var before := {"version": 1, "unlocked": [4, 5, 8]}
	roster.from_dict(before)
	for bad in [{}, {"version": 1}, {"unlocked": [4]}, {"version": 2, "unlocked": []},
			{"version": "1", "unlocked": [4]}, {"version": 1, "unlocked": {}}, {"version": 1, "unlocked": [3]},
			{"version": 1, "unlocked": [16]}, {"version": 1, "unlocked": [4, 4.0]}, {"version": 1, "unlocked": [4.5]},
			{"version": 1, "unlocked": [true]}, {"version": 1, "unlocked": ["4"]}, {"version": 1, "unlocked": [NAN]},
			{"version": 1, "unlocked": [4], "progress": 5}]:
		_check(not roster.from_dict(bad) and roster.to_dict() == before, "invalid account records reject without partial replacement")
	var alias := {"version": 1, "unlocked": roster._unlocked}
	_check(roster.from_dict(alias) and roster.to_dict() == before, "even an aliased input array is read before the old array is released")
	roster.free()

func _profile_preference() -> void:
	var path := OUTPUT + "account_character_preference.json"
	var old_record := {"version": 1, "unlocked": [C.REDNECK, C.DOC, C.BOXER, C.BIKER, C.SURVIVALIST, C.VETERAN]}
	var expected := old_record.duplicate(true)
	expected["preferred_character"] = C.YELLOW
	var roster := CharacterUnlocks.new()
	_check(JsonStore.write_record(path, expected) == OK and roster.load_profile(path) == OK
			and roster.to_dict() == expected, "account file accepts and restores a concrete next-run character")
	if not roster.has_method("preferred_character") or not roster.has_method("remember_character"):
		_check(false, "account offers persistent selectable character preference")
		roster.free()
		return
	var bytes := FileAccess.get_file_as_bytes(path)
	for round_index in 2:
		roster.free()
		roster = CharacterUnlocks.new()
		_check(roster.load_profile(path) == OK and roster.to_dict() == expected and roster.call("preferred_character") == C.YELLOW,
			"both fresh account instances restore the independent Yellow expectation")
		_check(roster.save_profile() == OK and FileAccess.get_file_as_bytes(path) == bytes, "preference files remain byte identical")
	for bad_value in [null, true, "2", 0, 16, 2.5, NAN]:
		var bad := expected.duplicate(true)
		bad["preferred_character"] = bad_value
		_check(not roster.from_dict(bad) and roster.to_dict() == expected, "invalid preference rejects the whole account atomically")
	var extra := expected.duplicate(true)
	extra["unknown_setting"] = true
	_check(not roster.from_dict(extra) and roster.to_dict() == expected, "unrecognized account fields remain invalid")
	for id in range(C.WHITE, C.AIKA + 1):
		var loaded := expected.duplicate(true)
		loaded["preferred_character"] = float(id)
		_check(roster.from_dict(loaded), "every real character identity can be retained in an imported account")
		var selectable := id in [C.WHITE, C.YELLOW, C.BLACK, C.REDNECK, C.DOC, C.BOXER, C.BIKER, C.SURVIVALIST, C.VETERAN]
		_check(roster.call("preferred_character") == (id if selectable else C.WHITE),
			"locked and unavailable preferences safely fall back to White")
		if selectable:
			_check(roster.call("remember_character", id) == OK and roster.call("preferred_character") == id,
				"every selectable character can be confirmed and persisted")
		else:
			var before := roster.to_dict()
			_check(roster.call("remember_character", id) != OK and roster.to_dict() == before,
				"unavailable characters cannot be confirmed or partially overwrite the account")
	_check(JsonStore.write_record(path, old_record) == OK and roster.load_profile(path) == OK
			and roster.to_dict() == old_record and roster.call("preferred_character") == C.WHITE,
		"old two-field accounts retain unlocks, default White and retain their original schema")
	_check(roster.call("remember_character", C.YELLOW) == OK, "legacy accounts can persist a new preference without losing unlocks")
	bytes = FileAccess.get_file_as_bytes(path)
	var before := roster.to_dict()
	var attempts := []
	roster.changed.connect(func(): attempts.append(roster.call("remember_character", C.BLACK)))
	_check(roster.call("remember_character", C.BLACK) == OK and attempts == [ERR_BUSY], "preference notifications reject nested account mutation")
	_check(roster.load_profile(path) == OK, "reload clears publication state")
	before = roster.to_dict()
	bytes = FileAccess.get_file_as_bytes(path)
	roster._storage_blocked = true
	_check(roster.call("remember_character", C.YELLOW) != OK and roster.to_dict() == before
			and FileAccess.get_file_as_bytes(path) == bytes, "blocked account cannot change preference memory or file")
	roster._storage_blocked = false
	roster._profile_path = OUTPUT + "missing_directory/preference.json"
	_check(roster.call("remember_character", C.YELLOW) != OK and roster.to_dict() == before
			and FileAccess.get_file_as_bytes(path) == bytes, "write failure leaves prior selection and bytes unchanged")
	roster.free()

func _bad_files() -> void:
	var path := OUTPUT + "account_invalid.json"
	var missing := OUTPUT + "account_missing.json"
	if FileAccess.file_exists(missing): DirAccess.remove_absolute(ProjectSettings.globalize_path(missing))
	var roster := CharacterUnlocks.new()
	_check(roster.load_profile(missing) == OK and roster.to_dict().unlocked.is_empty() and not FileAccess.file_exists(missing),
		"absent account starts with the base survivors without manufacturing a file")
	var before := {"version": 1, "unlocked": [C.REDNECK, C.BIKER]}
	for text in ["{broken", "[]", '{"version":2,"unlocked":[4]}', '{"version":1,"unlocked":[4,4]}', '{"version":1}']:
		roster.from_dict(before)
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		var bytes := FileAccess.get_file_as_bytes(path)
		_check(roster.load_profile(path) != OK and not roster.last_message.is_empty() and roster.to_dict() == before,
			"corrupt and incompatible accounts retain current unlocks and explain the error")
		_check(roster.save_profile() != OK and FileAccess.get_file_as_bytes(path) == bytes, "failed account load blocks accidental replacement of the original bytes")
	_check(JsonStore.write_record(path, before) == OK and roster.load_profile(path) == OK and roster.save_profile() == OK,
		"explicit successful reload permits account writes again")
	roster.free()

func _reentry() -> void:
	var roster := CharacterUnlocks.new()
	var attempts := []
	var listener := func():
		attempts.append(roster.to_dict())
		attempts.append(roster.from_dict({"version": 1, "unlocked": []}))
		attempts.append(roster.save_profile())
		attempts.append(roster.load_profile(OUTPUT + "unused.json"))
		attempts.append(roster.bind_stats(null))
		roster.check_unlocks()
	roster.changed.connect(listener)
	var expected := {"version": 1, "unlocked": [C.REDNECK, C.DOC]}
	_check(roster.from_dict(expected), "account commits once before publishing")
	_check(attempts == [expected, false, ERR_BUSY, ERR_BUSY, false] and roster.to_dict() == expected,
		"synchronous account observers see complete state and cannot reenter mutations")
	roster.free()

func _freeze(world: GameWorld) -> void:
	world._suspend_player_ticks(world.player)
	world.persistent_nodes.suspend_ticks()
	world.surface_services.suspend_ticks(world)
	world.airdrop_system.set_physics_process(false)
	world.vehicle_spawner.set_physics_process(false)
	world.creature_spawner.set_physics_process(false)
	for node in world.entities.get_children():
		if node is CreatureBody or node is DrivableVehicle: node.set_physics_process(false)

func _world(level := 0) -> GameWorld:
	GameConfig.map_seed = 1
	GameConfig.level = level
	GameConfig.game_mode = GameConfig.GameMode.NORMAL
	GameConfig.difficulty = GameConfig.Difficulty.REGULAR
	TimeSystem.reset_run()
	var world := load("res://world.tscn").instantiate() as GameWorld
	world.world_ready.connect(_freeze.bind(world))
	add_child(world)
	for frame in range(90):
		if world.is_world_ready or world.restore_failed: break
		await get_tree().process_frame
		await get_tree().physics_frame
	_check(world.is_world_ready and not world.restore_failed, "real world reaches its gameplay-ready boundary")
	return world

func _new_roster(path: String) -> CharacterUnlocks:
	if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var roster := CharacterUnlocks.new()
	add_child(roster)
	_check(roster.load_profile(path) == OK, "isolated account path starts empty")
	return roster

func _file_unlocks(path: String) -> Array[int]:
	var result := JsonStore.read_record(path)
	var ids: Array[int] = []
	var valid: bool = result.error == OK and result.get("data") is Dictionary \
		and result.data.get("version") == 1 and result.data.get("unlocked") is Array
	_check(valid, "account file can be independently decoded at its declared version")
	if not valid:
		return ids
	for id in result.data.unlocked:
		_check(SaveRecord.integer(id, 4, 15), "file contains an integral unlocked character id")
		ids.append(int(id))
	return ids

func _real_events() -> void:
	var world := await _world()
	var stats := RunStats.new()
	add_child(stats)
	stats.bind_world(world)
	var path := OUTPUT + "account_events.json"
	var roster := _new_roster(path)
	var earned := []
	var listener := func(id: int):
		earned.append(id)
		_check(_file_unlocks(path) == roster.to_dict().unlocked, "unlock notification observes already durable account bytes")
		_check(roster.save_profile() == ERR_BUSY and not roster.bind_stats(null), "unlock publication blocks reentrant writes and rebinding")
	roster.character_unlocked.connect(listener)
	roster.bind_stats(stats)
	for id in [PIPE_WRENCH, JACKET, MOTO_HELMET_RED]:
		_check(world.player.inventory.store_item(ItemCreator.create_item_from_id(id)), "real inventory command equips the required outfit member")
	_check(roster.is_unlocked(C.BIKER) and earned == [C.BIKER], "completed equipment event immediately persists exactly one unlock")
	var record := stats.to_dict()
	_set_shotgun_progress(record, 5)
	_check(stats.from_dict(record) and roster.is_unlocked(C.REDNECK) and earned == [C.BIKER, C.REDNECK], "restored run progress evaluates without replaying kill events")
	stats.from_dict(record)
	_check(earned == [C.BIKER, C.REDNECK], "duplicate statistics notifications never publish the same achievement twice")
	stats.reset()
	_check(stats.count("zeds_killed") == 0 and roster.is_unlocked(C.REDNECK) and roster.is_unlocked(C.BIKER), "new-run statistics reset retains account achievements")
	var bytes := FileAccess.get_file_as_bytes(path)
	for mode in range(GameConfig.GameMode.GUNNER_ZEDS, GameConfig.GameMode.TARGET_DROP + 1):
		GameConfig.game_mode = mode
		record.bleeding_stopped = 6
		record.consumptions_by_item[str(ItemTestIds.PROJECT_BANDAGE)] = 6
		stats.from_dict(record)
		_check(not roster.is_unlocked(C.DOC) and FileAccess.get_file_as_bytes(path) == bytes, "actual seed-run updates count progress without changing the account")
	roster.free()
	stats.free()
	world.free()
	await get_tree().process_frame
	await get_tree().process_frame

func _write_failure() -> void:
	var world := await _world()
	var stats := RunStats.new()
	add_child(stats)
	stats.bind_world(world)
	var path := OUTPUT + "account_write_retry.json"
	var roster := _new_roster(path)
	_check(roster.save_profile() == OK, "empty account has known bytes before the write fault")
	var bytes := FileAccess.get_file_as_bytes(path)
	var blocked_temporary := ProjectSettings.globalize_path(path + ".tmp")
	_check(DirAccess.make_dir_absolute(blocked_temporary) == OK, "temporary output is deliberately unavailable for writing")
	var earned := []
	roster.character_unlocked.connect(func(id): earned.append(id))
	roster.bind_stats(stats)
	var record := stats.to_dict()
	record.bleeding_stopped = 6
	record.consumptions_by_item[str(ItemTestIds.PROJECT_BANDAGE)] = 6
	stats.from_dict(record)
	_check(not roster.is_unlocked(C.DOC) and earned.is_empty() and FileAccess.get_file_as_bytes(path) == bytes and not roster.last_message.is_empty(),
		"failed atomic write retains both prior file and published account state")
	_check(DirAccess.remove_absolute(blocked_temporary) == OK, "remove only the known empty temporary directory")
	stats.from_dict(record)
	_check(roster.is_unlocked(C.DOC) and earned == [C.DOC] and _file_unlocks(path) == [C.DOC],
		"next statistics update retries the earned unlock and publishes it only once after durable write")
	roster.free()
	stats.free()
	world.free()
	await get_tree().process_frame
	await get_tree().process_frame

func _inactive_players() -> void:
	var world := await _world()
	var stats := RunStats.new()
	add_child(stats)
	var path := OUTPUT + "account_inactive.json"
	var roster := _new_roster(path)
	roster.bind_stats(stats)
	var record := stats.to_dict()
	_set_shotgun_progress(record, 5)
	stats.from_dict(record)
	_check(stats.unlock_context().is_empty() and not roster.is_unlocked(C.REDNECK), "unbound run statistics cannot grant account achievements")
	world.player.status.health = 0.0
	stats.bind_world(world)
	_check(stats.unlock_context().is_empty() and not roster.is_unlocked(C.REDNECK), "dead player cannot qualify")
	stats.bind_world(null)
	world.player.status.health = 100.0
	world.is_world_ready = false
	stats.bind_world(world)
	_check(stats.unlock_context().is_empty() and not roster.is_unlocked(C.REDNECK), "unprepared world cannot qualify during a load attempt")
	world.is_world_ready = true
	stats.bind_world(world)
	_check(roster.is_unlocked(C.REDNECK), "only the completed live-player binding evaluates pending run progress")
	stats.bind_world(null)
	var after := roster.to_dict()
	record.bleeding_stopped = 6
	record.consumptions_by_item[str(ItemTestIds.PROJECT_BANDAGE)] = 6
	stats.from_dict(record)
	_check(roster.to_dict() == after, "old world notifications after unbinding do not change the account")
	roster.free()
	stats.free()
	world.free()
	await get_tree().process_frame
	await get_tree().process_frame

func _kill_zombie(entities: Node2D, spawner: CreatureSpawner, actor: Player,
		project_weapon_id := DamageInfo.NO_WEAPON_ID, target := "zed_fast") -> void:
	var type := load("res://creature/resources/%s.tres" % target) as CreatureResource
	var creature := type.scene.instantiate() as CreatureBody
	creature.setup(type)
	creature.bind_services(spawner, spawner.noise_bus)
	entities.add_child(creature)
	creature.global_position = actor.global_position + Vector2(250, 0)
	creature.set_physics_process(false)
	var source := DamageInfo.Source.MELEE if project_weapon_id == DamageInfo.NO_WEAPON_ID else DamageInfo.Source.BULLET
	var hit := DamageInfo.new(TEST_LETHAL_DAMAGE, source, actor)
	hit.weapon_id = project_weapon_id
	creature.take_damage(hit)

func _frames(count: int) -> void:
	for frame in range(count):
		await get_tree().process_frame
		await get_tree().physics_frame

func _bunker_kills() -> void:
	for depth in range(1, 4):
		var world := await _world(depth)
		var stats := RunStats.new()
		add_child(stats)
		stats.bind_world(world)
		var path := OUTPUT + "account_bunker_%d.json" % depth
		var roster := _new_roster(path)
		var earned := []
		roster.character_unlocked.connect(func(id): earned.append(id))
		roster.bind_stats(stats)
		_kill_zombie(world.entities, world.creature_spawner, world.player)
		_check(stats.count("zeds_killed") == 1, "surface kill starts the shared run total")
		var entrance: BunkerEntrance
		for site in world.event_sites:
			if site is BunkerEntrance: entrance = site
		world.player.global_position = entrance.global_position
		await _frames(4)
		entrance.request_entry(world.player)
		world.bunker_host.dialog.button_action()
		for frame in range(120):
			if not world.bunker_host.transitioning: break
			await _frames(1)
		var bunker := world.bunker_host.bunker
		_check(world.world_state.in_bunker and bunker != null and bunker.depth == depth, "visit the real requested bunker depth")
		if bunker == null:
			roster.free()
			stats.free()
			world.free()
			continue
		bunker.set_physics_process(false)
		bunker.creature_spawner.set_physics_process(false)
		for count in range(4):
			_kill_zombie(bunker.entities, bunker.creature_spawner, world.player)
		_check(stats.count("zeds_killed") == 5 and stats.count("zeds_killed_fist") == 5,
			"surface and underground lethal hits share the same target and weapon counters")
		_check(not roster.is_unlocked(C.REDNECK) and earned.is_empty() and not FileAccess.file_exists(path),
			"five real surface and bunker fist deaths do not grant the shotgun unlock")
		for count in range(5):
			_kill_zombie(bunker.entities, bunker.creature_spawner, world.player, ItemTestIds.PROJECT_REMINGTON_870)
		_check(stats.count("zeds_killed") == 10 and stats.count("zeds_killed_fist") == 5,
			"five bunker shotgun deaths advance the total while preserving the five fist deaths")
		_check(roster.is_unlocked(C.REDNECK) and earned == [C.REDNECK] and _file_unlocks(path) == [C.REDNECK],
			"five real underground shotgun kills persist Redneck exactly once")
		stats.bind_world(world)
		stats.bind_world(world)
		_kill_zombie(bunker.entities, bunker.creature_spawner, world.player, ItemTestIds.PROJECT_REMINGTON_870)
		_check(stats.count("zeds_killed") == 11 and stats.count("zeds_killed_fist") == 5 and earned == [C.REDNECK],
			"repeated current-world binding does not lose or double count bunker events")
		for count in range(4):
			_kill_zombie(bunker.entities, bunker.creature_spawner, world.player)
		_check(stats.count("zeds_killed") == 15 and stats.count("zeds_killed_fist") == 9 and not roster.is_unlocked(C.BOXER),
			"nine genuine fist deaths stay below the Boxer requirement inside the bunker")
		_kill_zombie(bunker.entities, bunker.creature_spawner, world.player, DamageInfo.NO_WEAPON_ID, "zed_tank")
		_check(stats.count("zeds_killed") == 16 and stats.count("zeds_killed_fist") == 10 \
			and earned == [C.REDNECK, C.BOXER] and _file_unlocks(path) == [C.REDNECK, C.BOXER],
			"a real bunker tank fist death unlocks Boxer once and persists both independent achievements")
		var status := world.player.status
		status.start_bleeding()
		_check(status.begin_item_use(ItemCreator.get_resource(ItemTestIds.PROJECT_BANDAGE), PlayerStatus.ItemUseKind.BANDAGE),
			"begin project Bandage inside the current bunker")
		status.tick(status.item_use_remaining)
		_check(stats.count("bleeding_stopped") == 1, "underground bandage completion belongs to the same run statistics")
		_check(status.begin_item_use(ItemCreator.get_resource(ItemTestIds.PROJECT_APPLE), PlayerStatus.ItemUseKind.CONSUME),
			"begin project Apple inside the current bunker")
		status.tick(status.item_use_remaining)
		_check(stats.count("food_eaten") == 1 and stats.to_dict().consumptions_by_item[str(ItemTestIds.PROJECT_APPLE)] == 1,
			"underground consumption completion belongs to the same player and counts once")
		var expected := stats.to_dict()
		var statistics_path := OUTPUT + "bunker_statistics_%d.json" % depth
		_check(JsonStore.write_record(statistics_path, expected) == OK, "write the complete combined kill record")
		var bytes := FileAccess.get_file_as_bytes(statistics_path)
		var restored := RunStats.new()
		for round_index in range(2):
			_check(restored.from_dict(JsonStore.read_record(statistics_path).data) and restored.to_dict() == expected \
				and restored.count("zeds_killed") == 16 and restored.count("zeds_killed_fist") == 10,
				"two file restores retain independent surface and bunker count expectations")
			var context := {"stats": restored.to_dict(), "equipment": {}, "days": 1, "minute_of_day": 361,
				"difficulty": GameConfig.Difficulty.VETERAN, "game_mode": GameConfig.GameMode.NORMAL, "level": 0}
			_check(CharacterUnlocks.qualifying_ids(context) == [C.REDNECK, C.BOXER],
				"both bunker achievements remain independently qualified after each file restore")
			_check(JsonStore.write_record(statistics_path, restored.to_dict()) == OK and FileAccess.get_file_as_bytes(statistics_path) == bytes,
				"combined underground statistics files remain byte identical")
		restored.free()
		world.player.global_position = bunker.get_node("Exit").global_position
		await _frames(4)
		world.bunker_host.request_exit(world.player)
		world.bunker_host.dialog.button_action()
		for frame in range(120):
			if not world.bunker_host.transitioning: break
			await _frames(1)
		_check(not world.world_state.in_bunker and world.bunker_host.bunker == null, "real exit releases the previous creature service")
		_freeze(world)
		_kill_zombie(world.entities, world.creature_spawner, world.player, ItemTestIds.PROJECT_REMINGTON_870)
		_check(stats.count("zeds_killed") == 17 and stats.count("zeds_killed_fist") == 10 and earned == [C.REDNECK, C.BOXER],
			"surface events continue once after releasing the underground visit")
		roster.free()
		stats.free()
		world.free()
		await _frames(2)
