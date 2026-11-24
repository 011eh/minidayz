extends Node

const OUTPUT := "res://dev_res/verify/out/save/"
const TEST_SLOT := 17003
const TEST_LETHAL_DAMAGE := 10000.0
## Project item ids: Energy Drink, Nuko Cola and Improvised Bow.
const PROJECT_ENERGY_DRINK := 47
const PROJECT_NUKO_COLA := 50
const PROJECT_IMPROVISED_BOW := 165
const PROJECT_SHOTGUNS := {172: "IZH-43", 180: "Remington 870", 199: "Sawed IZH-43", 183: "Saiga-12"}
var _suite: Node

func register(suite: Node, entries: Dictionary) -> void:
	_suite = suite
	entries["stats_complete_record_two_file_round_trips"] = _record_round_trips
	entries["stats_invalid_records_and_notification_reentry_preserve_state"] = _record_rejection
	entries["stats_all_creature_types_classify_current_player_kills"] = _creature_types
	entries["stats_lethal_weapon_source_and_old_player_isolation"] = _kill_ownership
	entries["stats_melee_and_projectiles_keep_firing_weapon_identity"] = _weapon_identity
	entries["stats_consumption_counts_completion_and_not_start_cancel_or_effect"] = _consumption
	entries["stats_bandage_completion_and_cancellation_are_distinct"] = _bandage
	entries["stats_bandage_sources_and_natural_bleeding_expiry"] = _bandage_sources
	entries["stats_karma_order_seed_modes_and_extreme_rewards"] = _karma
	entries["stats_equipment_and_driving_rebind_without_replay"] = _equipment_driving
	entries["stats_actual_slot_restores_pending_consumption_and_bandage_once"] = _slot_actions
	entries["stats_tank_lethal_weapons_and_boxer_boundary"] = _tank_kills
	entries["stats_shotgun_target_weapon_and_difficulty_matrix"] = _shotgun_kills
	entries["stats_legacy_and_current_kill_records_two_file_round_trips"] = _kill_record_round_trips

func _check(value: bool, message: String) -> void:
	_suite._check(value, message)

static func _record() -> Dictionary:
	# Project item id 195 is Magnum; -1 is DamageInfo.NO_WEAPON_ID (no weapon identity).
	return {"zeds_killed": 17, "zeds_killed_fist": 11, "bandits_killed": 9, "bandits_killed_magnum": 3,
		"armed_bandits_killed": 5, "tasks_completed": 3, "bleeding_stopped": 6, "food_eaten": 23, "water_drunk": 19,
		"karma": 42, "karma_path": 1, "kills_by_target": {"zed_normal": 17, "human_bandit": 9},
		"kills_by_weapon": {"-1": 11, str(ItemTestIds.PROJECT_CROWBAR): 6, "195": 9},
		"kills_by_weapon_target": {"-1": {"zed_normal": 11}, str(ItemTestIds.PROJECT_CROWBAR): {"zed_normal": 6},
			"195": {"human_bandit": 9}}, "consumptions_by_item": {str(ItemTestIds.PROJECT_APPLE): 23, str(PROJECT_NUKO_COLA): 19,
			str(ItemTestIds.PROJECT_BANDAGE): 6, str(ItemTestIds.PROJECT_RAG): 2},
		"vehicles_by_level": {"2": ["uaz"], "3": ["uaz", "volga"]}}

func _record_round_trips() -> void:
	# Project item id 195 is Magnum; human target totals reserve the human combat event contract.
	var expected := _record()
	var stats := RunStats.new()
	_check(stats.from_dict(expected), "complete nondefault statistics record")
	var path := OUTPUT + "statistics_round_trip.json"
	_check(JsonStore.write_record(path, stats.to_dict()) == OK, "statistics have a real JSON file")
	var bytes := FileAccess.get_file_as_bytes(path)
	for round_index in range(2):
		var result := JsonStore.read_record(path)
		stats.reset()
		_check(result.error == OK and stats.from_dict(result.data), "restore independently supplied statistics after clearing")
		_check(stats.to_dict() == expected, "all counters, breakdowns, karma path and both vehicle records remain exact")
		_check(JsonStore.write_record(path, stats.to_dict()) == OK and FileAccess.get_file_as_bytes(path) == bytes,
			"both statistics files are byte identical")
	stats.free()

func _record_rejection() -> void:
	var stats := RunStats.new()
	var before := _record()
	_check(stats.from_dict(before), "nondefault statistics fixture")
	for key in before:
		var bad := before.duplicate(true)
		bad.erase(key)
		_check(not stats.from_dict(bad) and stats.to_dict() == before, "missing statistics field preserves all prior values")
	for mutation in ["negative", "fraction", "nan", "karma_low", "karma_high", "path", "fists", "bandits", "item",
			"weapon", "targets", "nested", "vehicle", "repeat_vehicle", "level", "extra"]:
		var bad := before.duplicate(true)
		match mutation:
			"negative": bad.zeds_killed = -1
			"fraction": bad.bleeding_stopped = 0.5
			"nan": bad.karma = NAN
			"karma_low": bad.karma = RunStats.MIN_KARMA - 1
			"karma_high": bad.karma = RunStats.MAX_KARMA + 1
			"path": bad.karma_path = 3
			"fists": bad.zeds_killed_fist = 18
			"bandits": bad.armed_bandits_killed = 10
			"item": bad.consumptions_by_item = {"-1": 1}
			"weapon": bad.kills_by_weapon = {"not_an_item": 1}
			"targets": bad.kills_by_target = {"": 1}
			"nested": bad.kills_by_weapon_target = {"-1": {"zed_normal": -1}}
			"vehicle": bad.vehicles_by_level = {"3": ["unknown"]}
			"repeat_vehicle": bad.vehicles_by_level = {"3": ["uaz", "uaz"]}
			"level": bad.vehicles_by_level = {"4": ["uaz"]}
			"extra": bad.unexpected = true
		_check(not stats.from_dict(bad) and stats.to_dict() == before, "invalid field rejects the entire statistics transaction")
	var attempts := []
	var listener := func():
		attempts.append(stats.from_dict(RunStats.initial_record()))
		stats.reset()
		stats.add_karma(-100)
		_check(stats.to_dict() == before, "listeners see complete restored statistics and cannot alter them")
	stats.changed.connect(listener)
	_check(stats.from_dict(before) and attempts == [false], "one notification and nested restore rejection")
	stats.changed.disconnect(listener)
	stats.free()

func _fixture() -> GameWorld:
	Stats.reset()
	GameConfig.game_mode = GameConfig.GameMode.NORMAL
	var world: GameWorld = await _suite._complete_world()
	Stats.bind_world(world)
	world.player.status._natural_restore_rate = 0.0
	world.player.status.hunger_decrease_rate = 0.0
	world.player.status.thirst_decrease_rate = 0.0
	return world

func _cleanup(world: GameWorld) -> void:
	Stats.bind_world(null)
	world.queue_free()
	await _suite._frames(2)

func _creature(world: GameWorld, type_name := "zed_normal") -> CreatureBody:
	var type := load("res://creature/resources/" + type_name + ".tres") as CreatureResource
	var creature := type.scene.instantiate() as CreatureBody
	creature.setup(type)
	creature.bind_services(world.creature_spawner, world.get_node("NoiseBus"))
	world.entities.add_child(creature)
	creature.global_position = world.player.global_position + Vector2(250, 0) if WorldActionContext.is_live(world.player) else Vector2.ZERO
	creature.set_physics_process(false)
	return creature

func _hit(world: GameWorld, source: DamageInfo.Source, attacker: Node, weapon_id := DamageInfo.NO_WEAPON_ID) -> CreatureBody:
	var creature := _creature(world)
	var info := DamageInfo.new(TEST_LETHAL_DAMAGE, source, attacker)
	info.weapon_id = weapon_id
	creature.take_damage(info)
	return creature

func _creature_types() -> void:
	var world := await _fixture()
	for type in ["zed_normal", "zed_fast", "zed_army", "zed_buried", "zed_shooter", "zed_shooter_puncher",
			"zed_screamer", "zed_tank", "wolf", "deer", "rabbit", "crow"]:
		var creature := _creature(world, type)
		creature.kill(world.player)
	_check(Stats.count("zeds_killed") == 7 and Stats.count("zeds_killed_fist") == 0,
		"six ordinary zombie families and tanks count; screamers and animals only enter the target breakdown")
	var record := Stats.to_dict()
	_check(record.kills_by_target.size() == 12 and record.kills_by_weapon["-1"] == 12,
		"all twelve target types are independently represented without fabricating fist attribution")
	await _cleanup(world)

func _lethal_target(world: GameWorld, type_name: String, source: DamageInfo.Source,
		attacker: Node, weapon_id := DamageInfo.NO_WEAPON_ID) -> CreatureBody:
	var creature := _creature(world, type_name)
	if type_name == "zed_buried":
		creature.global_position = world.player.global_position + Vector2(20, 0)
		creature.step(CreatureBody.HIDDEN_CHECK_INTERVAL)
		_check(creature.current_state_name() == &"Emerge", "buried target begins its real emergence before taking damage")
		creature.sprite.animation_finished.emit()
		_check(creature.current_state_name() == &"Idle", "buried target completes emergence before the lethal payload")
	var info := DamageInfo.new(TEST_LETHAL_DAMAGE, source, attacker)
	info.weapon_id = weapon_id
	creature.take_damage(info)
	_check(creature.is_dead and creature.lethal_hit == info, "real target death retains this lethal weapon payload")
	return creature

func _tank_kills() -> void:
	var world := await _fixture()
	var tank := _lethal_target(world, "zed_tank", DamageInfo.Source.BULLET, world.player, ItemTestIds.PROJECT_PM)
	_check(Stats.count("zeds_killed") == 1 and Stats.count("zeds_killed_fist") == 0,
		"a current-player PM lethal hit on a tank contributes one zombie and no fist kill")
	_check(Stats.to_dict().kills_by_weapon_target[str(ItemTestIds.PROJECT_PM)].zed_tank == 1,
		"tank PM lethal hit is also represented in the independent target breakdown")
	var before_second_hit := Stats.count("zeds_killed")
	tank.take_damage(DamageInfo.new(TEST_LETHAL_DAMAGE, DamageInfo.Source.MELEE, world.player))
	_check(Stats.count("zeds_killed") == before_second_hit, "hitting the dead tank does not publish another death")
	print("TANK_PISTOL zeds=%d fists=%d expected_zeds=1" % [Stats.count("zeds_killed"), Stats.count("zeds_killed_fist")])
	Stats.reset()
	for count in range(9):
		_hit(world, DamageInfo.Source.MELEE, world.player)
	_check(not CharacterUnlocks.Character.BOXER in CharacterUnlocks.qualifying_ids(Stats.unlock_context()),
		"nine genuine ordinary zombie fist deaths leave Boxer locked")
	_lethal_target(world, "zed_tank", DamageInfo.Source.MELEE, world.player)
	_check(Stats.count("zeds_killed") == 10 and Stats.count("zeds_killed_fist") == 10,
		"nine ordinary fist deaths plus one tank fist death reach ten in both counters")
	_check(CharacterUnlocks.Character.BOXER in CharacterUnlocks.qualifying_ids(Stats.unlock_context()),
		"the tenth genuine fist death on a tank qualifies Boxer")
	print("TANK_FIST zeds=%d fists=%d expected_fists=10" % [Stats.count("zeds_killed"), Stats.count("zeds_killed_fist")])
	Stats.reset()
	var other: Player = _suite._new_player(world.entities)
	_lethal_target(world, "zed_tank", DamageInfo.Source.BULLET, other, ItemTestIds.PROJECT_PM)
	_lethal_target(world, "zed_tank", DamageInfo.Source.ACID, null)
	var wounded := _creature(world, "zed_tank")
	wounded.take_damage(DamageInfo.new(1.0, DamageInfo.Source.MELEE, world.player))
	wounded.kill()
	_check(Stats.to_dict().kills_by_target.is_empty() and Stats.count("zeds_killed_fist") == 0,
		"another player, environmental death and an earlier nonlethal fist do not own tank progress")
	await _cleanup(world)

func _shotgun_kills() -> void:
	var world := await _fixture()
	var ordinary := ["zed_normal", "zed_fast", "zed_army", "zed_buried", "zed_shooter", "zed_shooter_puncher"]
	for difficulty in range(3):
		GameConfig.difficulty = difficulty
		for target in ordinary + ["zed_tank", "zed_screamer", "wolf", "deer", "rabbit"]:
			for project_item_id in PROJECT_SHOTGUNS:
				Stats.reset()
				for count in range(5):
					_lethal_target(world, target, DamageInfo.Source.BULLET, world.player, project_item_id)
					if count == 3:
						_check(not CharacterUnlocks.Character.REDNECK in CharacterUnlocks.qualifying_ids(Stats.unlock_context()),
							"four shotgun deaths remain below the Redneck threshold")
				var expected: bool = target in ordinary
				var earned: bool = CharacterUnlocks.Character.REDNECK in CharacterUnlocks.qualifying_ids(Stats.unlock_context())
				_check(earned == expected, "%s five lethal hits on %s have independent Redneck eligibility" % [PROJECT_SHOTGUNS[project_item_id], target])
				_check(Stats.count("zeds_killed") == (5 if expected or target == "zed_tank" else 0),
					"the displayed zombie total includes tanks but excludes screamers and animals")
				var breakdown: Dictionary = Stats.to_dict().kills_by_weapon_target.get(str(project_item_id), {})
				if breakdown.get(target, 0) != 5:
					print("SHOTGUN_BREAKDOWN difficulty=%d project_item=%d name=%s target=%s player_health=%s context_nonempty=%s record=%s" % [
						difficulty, project_item_id, PROJECT_SHOTGUNS[project_item_id], target, world.player.status.health, not Stats.unlock_context().is_empty(), Stats.to_dict()])
				_check(Stats.count("zeds_killed_fist") == 0 and breakdown.get(target, 0) == 5,
					"five actual shotgun deaths retain their exact weapon and target breakdown without fist progress")
		for scenario in ["pistol", "fist", "pistol_then_shotgun", "shotgun_then_pistol", "nonlethal_shotgun"]:
			Stats.reset()
			for count in range(5):
				var source := DamageInfo.Source.BULLET
				var project_item_id := ItemTestIds.PROJECT_PM
				if scenario == "fist":
					source = DamageInfo.Source.MELEE
					project_item_id = DamageInfo.NO_WEAPON_ID
				elif (scenario == "pistol_then_shotgun" and count == 4) or (scenario == "shotgun_then_pistol" and count < 4):
					project_item_id = ItemTestIds.PROJECT_REMINGTON_870
				if scenario == "nonlethal_shotgun":
					var creature := _creature(world)
					var wound := DamageInfo.new(1.0, DamageInfo.Source.BULLET, world.player)
					wound.weapon_id = ItemTestIds.PROJECT_REMINGTON_870
					creature.take_damage(wound)
					var lethal := DamageInfo.new(TEST_LETHAL_DAMAGE, source, world.player)
					lethal.weapon_id = project_item_id
					creature.take_damage(lethal)
				else:
					_lethal_target(world, "zed_normal", source, world.player, project_item_id)
			var earned: bool = CharacterUnlocks.Character.REDNECK in CharacterUnlocks.qualifying_ids(Stats.unlock_context())
			_check(Stats.count("zeds_killed") == 5 and not earned,
				"five total kills with fewer than five lethal shotgun hits leave Redneck locked: " + scenario)
			print("SHOTGUN_NEGATIVE difficulty=%d scenario=%s zeds=%d earned=%s expected=false" % [difficulty, scenario, Stats.count("zeds_killed"), earned])
		await _suite._frames(2)
	await _cleanup(world)

func _kill_record_round_trips() -> void:
	var unarmed := str(DamageInfo.NO_WEAPON_ID)
	var remington := str(ItemTestIds.PROJECT_REMINGTON_870)
	var legacy := RunStats.initial_record()
	legacy.zeds_killed = 2
	legacy.kills_by_target = {"zed_normal": 2, "zed_tank": 3}
	legacy.kills_by_weapon = {unarmed: 2, remington: 3}
	legacy.kills_by_weapon_target = {unarmed: {"zed_tank": 2}, remington: {"zed_normal": 2, "zed_tank": 1}}
	var legacy_expected := legacy.duplicate(true)
	legacy_expected.zeds_killed = 5
	var current := RunStats.initial_record()
	current.zeds_killed = 17
	current.zeds_killed_fist = 10
	current.kills_by_target = {"zed_normal": 14, "zed_tank": 3}
	current.kills_by_weapon = {unarmed: 10, remington: 7}
	current.kills_by_weapon_target = {unarmed: {"zed_normal": 9, "zed_tank": 1}, remington: {"zed_normal": 5, "zed_tank": 2}}
	for fixture in [{"name": "legacy", "input": legacy, "expected": legacy_expected},
			{"name": "current", "input": current, "expected": current}]:
		var stats := RunStats.new()
		_check(stats.from_dict(fixture.input) and stats.to_dict() == fixture.expected,
			"legacy target totals normalize once and current tank totals do not double count")
		var context := {"stats": stats.to_dict(), "equipment": {}, "days": 1, "minute_of_day": 361,
			"difficulty": GameConfig.Difficulty.VETERAN, "game_mode": GameConfig.GameMode.NORMAL, "level": 0}
		var earned := CharacterUnlocks.qualifying_ids(context)
		_check((CharacterUnlocks.Character.REDNECK in earned) == (fixture.name == "current") \
			and (CharacterUnlocks.Character.BOXER in earned) == (fixture.name == "current"),
			"legacy unarmed tank records do not fabricate fist attribution or shotgun eligibility")
		var path := OUTPUT + "kill_statistics_%s.json" % fixture.name
		_check(JsonStore.write_record(path, stats.to_dict()) == OK, "write a real independently specified kill statistics file")
		var bytes := FileAccess.get_file_as_bytes(path)
		for round_index in range(2):
			stats.reset()
			var result := JsonStore.read_record(path)
			_check(result.error == OK and stats.from_dict(result.data) and stats.to_dict() == fixture.expected,
				"two cleared file restores retain the corrected total, explicit fist count and complete breakdowns")
			_check(JsonStore.write_record(path, stats.to_dict()) == OK and FileAccess.get_file_as_bytes(path) == bytes,
				"both legacy-normalized and current kill files remain byte identical on repeated saves")
		stats.free()

func _kill_ownership() -> void:
	var world := await _fixture()
	var actor := world.player
	var other: Player = _suite._new_player(world.entities)
	var wounded := _creature(world)
	wounded.take_damage(DamageInfo.new(1.0, DamageInfo.Source.MELEE, actor))
	wounded.take_damage(DamageInfo.new(TEST_LETHAL_DAMAGE, DamageInfo.Source.ACID))
	_check(Stats.count("zeds_killed") == 0, "an earlier player hit does not own an environmental death")
	_hit(world, DamageInfo.Source.MELEE, other)
	_check(Stats.count("zeds_killed") == 0, "another player does not advance the active run")
	var dead := _hit(world, DamageInfo.Source.MELEE, actor)
	dead.take_damage(DamageInfo.new(TEST_LETHAL_DAMAGE, DamageInfo.Source.MELEE, actor))
	_hit(world, DamageInfo.Source.TRAP, actor)
	_hit(world, DamageInfo.Source.BULLET, actor, ItemTestIds.PROJECT_PM)
	_check(Stats.count("zeds_killed") == 3 and Stats.count("zeds_killed_fist") == 1,
		"one real fist death, trap and pistol are distinguished; a second hit on a corpse does not count")
	_check(Stats.to_dict().kills_by_weapon_target[str(ItemTestIds.PROJECT_PM)].zed_normal == 1,
		"project item id 197 PM has its own target breakdown")
	world.bind_player(other)
	_hit(world, DamageInfo.Source.MELEE, actor)
	_check(Stats.count("zeds_killed") == 3, "old player damage cannot leak through a player rebind")
	_hit(world, DamageInfo.Source.MELEE, other)
	_check(Stats.count("zeds_killed") == 4, "new current player is counted exactly once")
	world.bind_player(null)
	_hit(world, DamageInfo.Source.MELEE, other)
	_check(Stats.count("zeds_killed") == 4, "null unbinding detaches statistics")
	await _cleanup(world)

func _weapon_identity() -> void:
	var world := await _fixture()
	var actor := world.player
	var target := _creature(world)
	var attacker := actor.get_node("MeleeHitbox") as MeleeAttacker
	_check(attacker.swing(Vector2.RIGHT), "begin a real unarmed swing")
	var fist := attacker.strike(target)
	_check(fist != null and fist.weapon_id == DamageInfo.NO_WEAPON_ID, "unarmed swing carries the named no-weapon identity")
	attacker.cooldown_remaining = 0.0
	_check(actor.inventory.store_item(ItemCreator.create_item_from_id(ItemTestIds.PROJECT_CROWBAR)), "equip project Crowbar through inventory command")
	_check(attacker.swing(Vector2.RIGHT), "begin a real armed swing")
	var armed := attacker.strike(target)
	_check(armed != null and armed.weapon_id == ItemTestIds.PROJECT_CROWBAR, "melee damage retains project Crowbar identity")
	var firer := actor.get_node("RangedFirer") as RangedFirer
	var bow := ItemCreator.create_item_from_id(PROJECT_IMPROVISED_BOW) as RangedWeapon
	_check(actor.inventory.store_item(bow) and actor.weapon_hands.set_held(PlayerInventory.EquipmentType.MAIN_WEAPON),
		"equip and hold project Improvised Bow through actual player weapon selection")
	var arrow := load("res://combat/arrow.tscn").instantiate() as ArrowProjectile
	world.entities.add_child(arrow)
	arrow.launch(firer, actor.global_position, 0.0, ItemCreator.get_resource(ItemTestIds.PROJECT_CRAFTED_ARROW),
		TEST_LETHAL_DAMAGE, 500.0, 0.0, false)
	arrow.set_physics_process(false)
	_check(actor.inventory.store_item(ItemCreator.create_item_from_id(ItemTestIds.PROJECT_PM)) \
		and actor.weapon_hands.set_held(PlayerInventory.EquipmentType.PISTOL), "equip and hold project PM after arrow launch")
	_check(arrow.weapon_id == PROJECT_IMPROVISED_BOW, "flying arrow retains project Improvised Bow after a weapon switch")
	var bullet := firer.roll_damage(TEST_LETHAL_DAMAGE, 0.0, false, 0.0, DamageInfo.Source.BULLET)
	_check(bullet.weapon_id == ItemTestIds.PROJECT_PM, "hitscan record carries current project PM identity")
	arrow.queue_free()
	await _cleanup(world)

func _consumption() -> void:
	var world := await _fixture()
	var status := world.player.status
	var apple := ItemCreator.get_resource(ItemTestIds.PROJECT_APPLE) as NumberItemResource
	status.apply_item_effect(apple)
	_check(Stats.count("food_eaten") == 0, "applying a raw effect does not invent a completed action")
	_check(status.begin_item_use(apple, PlayerStatus.ItemUseKind.CONSUME), "begin eating project Apple")
	_check(Stats.count("food_eaten") == 0, "starting does not increment food statistics")
	status.cancel_action()
	status.tick(5.0)
	_check(Stats.count("food_eaten") == 0, "cancelled eating is not counted")
	_check(status.begin_item_use(apple, PlayerStatus.ItemUseKind.CONSUME), "begin another Apple action")
	status.tick(5.0)
	_check(Stats.count("food_eaten") == 1 and Stats.count("water_drunk") == 0, "one completed food action counts once despite a drink benefit")
	var cola := ItemCreator.get_resource(PROJECT_NUKO_COLA) as NumberItemResource
	_check(status.begin_item_use(cola, PlayerStatus.ItemUseKind.CONSUME), "begin project Nuko Cola")
	status.tick(5.0)
	status.tick(5.0)
	_check(Stats.count("water_drunk") == 1 and Stats.to_dict().consumptions_by_item[str(PROJECT_NUKO_COLA)] == 1,
		"drink completion counts once even with full thirst and subsequent clock advancement")
	await _cleanup(world)

func _bandage() -> void:
	var world := await _fixture()
	var status := world.player.status
	var type := ItemCreator.get_resource(ItemTestIds.PROJECT_BANDAGE) as NumberItemResource
	status.start_bleeding()
	_check(status.begin_item_use(type, PlayerStatus.ItemUseKind.BANDAGE), "start project Bandage")
	status.cancel_action()
	status.tick(5.0)
	_check(Stats.count("bleeding_stopped") == 0 and status.is_bleeding, "cancellation retains bleeding and contributes no success")
	_check(status.begin_item_use(type, PlayerStatus.ItemUseKind.BANDAGE), "restart Bandage")
	status.tick(5.0)
	status.tick(5.0)
	_check(Stats.count("bleeding_stopped") == 1 and not status.is_bleeding, "successful completion stops bleeding and counts once")
	status.stop_bleeding()
	_check(Stats.count("bleeding_stopped") == 1, "direct bleeding state changes are not completed bandages")
	await _cleanup(world)

func _bandage_sources() -> void:
	var world := await _fixture()
	var status := world.player.status
	var bandage := ItemCreator.get_resource(ItemTestIds.PROJECT_BANDAGE) as NumberItemResource
	var rag := ItemCreator.get_resource(ItemTestIds.PROJECT_RAG) as NumberItemResource
	for use_index in range(6):
		status.start_bleeding()
		_check(status.begin_item_use(rag, PlayerStatus.ItemUseKind.BANDAGE), "Rag starts while bleeding")
		status.tick(5.0)
	_check(Stats.count("bleeding_stopped") == 6, "six completed Rag actions remain general treatment statistics")
	_check(CharacterUnlocks.Character.DOC not in CharacterUnlocks.qualifying_ids(Stats.unlock_context()), "six Rag treatments cannot unlock Doc")
	Stats.reset()
	status.start_bleeding()
	status.tick(58.0)
	_check(status.begin_item_use(bandage, PlayerStatus.ItemUseKind.BANDAGE), "Bandage begins two seconds before natural expiry")
	status.tick(2.0)
	_check(not status.is_bleeding and status.action_runner.active and Stats.count("bleeding_stopped") == 0, "natural expiry precedes successful action completion")
	status.tick(1.0)
	status.tick(1.0)
	_check(Stats.count("bleeding_stopped") == 1 and Stats.to_dict().consumptions_by_item.get(str(ItemTestIds.PROJECT_BANDAGE)) == 1,
		"Bandage completion counts exactly once even after natural expiry")
	_check(not status.begin_item_use(bandage, PlayerStatus.ItemUseKind.BANDAGE), "idle healthy player cannot begin a counted bandage action")
	await _cleanup(world)

func _karma() -> void:
	Stats.reset()
	GameConfig.game_mode = GameConfig.GameMode.NORMAL
	_check(Stats.to_dict().karma == -11 and Stats.to_dict().karma_path == 0, "karma starts at the original internal baseline")
	Stats.add_karma(1000)
	_check(Stats.to_dict().karma == 89 and Stats.to_dict().karma_path == 0, "reaching the upper bound first cannot complete the ordered path")
	Stats.add_karma(-9223372036854775807)
	_check(Stats.to_dict().karma == -111 and Stats.to_dict().karma_path == 1, "extreme negative reward safely clamps and records the low step")
	Stats.add_karma(9223372036854775807)
	_check(Stats.to_dict().karma == 89 and Stats.to_dict().karma_path == 2, "extreme positive reward safely completes the ordered path")
	for mode in [GameConfig.GameMode.GUNNER_ZEDS, GameConfig.GameMode.VIP, GameConfig.GameMode.MORE_ZEDS, GameConfig.GameMode.WILDLIFE,
			GameConfig.GameMode.STALKER, GameConfig.GameMode.PUBG, GameConfig.GameMode.CASUAL, GameConfig.GameMode.TARGET_DROP]:
		Stats.reset()
		GameConfig.game_mode = mode
		Stats.add_karma(-1000)
		Stats.add_karma(1000)
		_check(Stats.to_dict().karma == 89 and Stats.to_dict().karma_path == 0, "seed modes keep karma statistics without unlock progress")
	GameConfig.game_mode = GameConfig.GameMode.NORMAL

func _equipment_driving() -> void:
	var world := await _fixture()
	var actor := world.player
	var notifications := []
	var listener := func(): notifications.append(Stats.equipment_ids())
	Stats.changed.connect(listener)
	_check(actor.inventory.store_item(ItemCreator.create_item_from_id(ItemTestIds.PROJECT_CROWBAR)), "equipment command raises a current inventory observation")
	_check(not notifications.is_empty() and notifications.back().get(PlayerInventory.EquipmentType.MELEE_WEAPON) == ItemTestIds.PROJECT_CROWBAR,
		"synchronous statistics observers can inspect the completed equipment layout")
	Stats.changed.disconnect(listener)
	for vehicle in world.vehicle_spawner.vehicles():
		actor.global_position = vehicle.global_position
		await _suite._frames(2)
		_check(vehicle.enter(actor), "current player really enters the vehicle")
		_check(vehicle.exit(), "driver can leave after entry is recorded")
	_check(Stats.to_dict().vehicles_by_level.get("3") == ["uaz", "volga"], "both distinct car types are recorded at actual world level")
	var saved := Stats.to_dict()
	Stats.bind_world(world)
	_check(Stats.to_dict() == saved, "rebinding does not replay equipment or vehicle rewards")
	await _cleanup(world)

func _freeze_slot(world: GameWorld) -> void:
	if WorldActionContext.is_live(world) and world.is_world_ready:
		_suite._freeze_complete_world(world)

func _slot_actions() -> void:
	Stats.bind_world(null)
	TimeSystem.set_physics_process(false)
	SaveSystem.world_changed.connect(_freeze_slot)
	var config := {"difficulty": GameConfig.Difficulty.REGULAR, "game_mode": GameConfig.GameMode.NORMAL,
		"map_seed": "1", "level": 3, "density": GameConfig.SurvivalDensity.LATE, "character_id": CharacterProfile.WHITE_ID}
	_check(await SaveSystem.start_new_run(config, TEST_SLOT) == OK, "new game resets statistics and saves a real slot")
	for kind in [PlayerStatus.ItemUseKind.CONSUME, PlayerStatus.ItemUseKind.BANDAGE]:
		var world := get_tree().current_scene as GameWorld
		var status := world.player.status
		status._natural_restore_rate = 0.0
		var id := PROJECT_ENERGY_DRINK if kind == PlayerStatus.ItemUseKind.CONSUME else ItemTestIds.PROJECT_BANDAGE
		if kind == PlayerStatus.ItemUseKind.BANDAGE:
			status.start_bleeding()
			status.tick(58.0)
		_check(status.begin_item_use(ItemCreator.get_resource(id), kind), "begin pending completed-action statistics fixture")
		status.tick(2.0 if kind == PlayerStatus.ItemUseKind.BANDAGE else 1.0)
		var field := "water_drunk" if kind == PlayerStatus.ItemUseKind.CONSUME else "bleeding_stopped"
		_check(Stats.count(field) == 0 and SaveSystem.save_slot(TEST_SLOT) == OK, "save unfinished action without awarding statistics")
		var prior := SaveSystem.inspect_slot(TEST_SLOT)
		var saved_stats := RunStats.new()
		_check(saved_stats.from_dict(prior.data.stats) and saved_stats.to_dict() == Stats.to_dict(),
			"actual save envelope contains every statistic with normalized JSON integer values")
		saved_stats.free()
		_check(await SaveSystem.load_slot(TEST_SLOT) == OK and Stats.count(field) == 0, "restore statistics before resuming the pending action")
		world = get_tree().current_scene as GameWorld
		world.player.status._natural_restore_rate = 0.0
		world.player.status.tick(5.0)
		world.player.status.tick(5.0)
		_check(Stats.count(field) == 1, "restored consumption or bandage completes exactly once")
		if kind == PlayerStatus.ItemUseKind.BANDAGE:
			_check(Stats.to_dict().consumptions_by_item.get(str(ItemTestIds.PROJECT_BANDAGE)) == 1,
				"saved naturally stopped bleeding retains pending Doc progress")
		_check(SaveSystem.save_slot(TEST_SLOT) == OK, "save completed statistics")
		var bytes := FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT))
		for round_index in range(2):
			_check(await SaveSystem.load_slot(TEST_SLOT) == OK and Stats.count(field) == 1, "completed statistics do not replay during either restore")
			_check(SaveSystem.save_slot(TEST_SLOT) == OK and FileAccess.get_file_as_bytes(SaveSystem.slot_path(TEST_SLOT)) == bytes,
				"actual completed-action slot bytes remain equal twice")
	await SaveSystem.return_to_menu(false)
	SaveSystem.world_changed.disconnect(_freeze_slot)
	_check(SaveSystem.delete_slot(TEST_SLOT) == OK, "dedicated statistics slot is cleaned")
	SaveSystem.active_slot = SaveSystem.DEFAULT_SLOT
