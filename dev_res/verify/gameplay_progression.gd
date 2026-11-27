extends Node

const Support = preload("res://dev_res/verify/verify_support.gd")
const NUKO_COLA_PROJECT_ID := 50
const ENERGY_DRINK_PROJECT_ID := 47
const PROJECT_AK_74 := 167
const PROJECT_REMINGTON_870 := ItemTestIds.PROJECT_REMINGTON_870
## Project item ids: name, base/learned critical percent, base/learned block percent.
const EXPECTED_PROJECT_MELEE := {
	151: ["Hatchet", 25.0, 35.0, 25.0, 35.0],
	152: ["Baseball bat", 25.0, 35.0, 15.0, 25.0],
	153: ["Crowbar", 25.0, 35.0, 15.0, 25.0],
	154: ["Fire axe", 25.0, 35.0, 25.0, 35.0],
	155: ["Pan", 40.0, 50.0, 35.0, 45.0],
	156: ["Pickaxe", 15.0, 25.0, 35.0, 45.0],
	157: ["Pipe Wrench", 25.0, 35.0, 15.0, 25.0],
	158: ["Pitchfork", 15.0, 25.0, 35.0, 45.0],
	159: ["Shovel", 15.0, 25.0, 35.0, 45.0],
	160: ["Sledgehammer", 15.0, 25.0, 35.0, 45.0],
	161: ["Sword", 35.0, 45.0, 25.0, 35.0],
	162: ["Army Knife", 10.0, 20.0, 5.0, 15.0],
	163: ["Butcher Knife", 20.0, 30.0, 5.0, 15.0],
	164: ["Hunter Knife", 15.0, 25.0, 5.0, 15.0],
}
## Project item ids: name, base/learned headshot bonus in percentage points.
const EXPECTED_PROJECT_RANGED := {
	165: ["Improvised Bow", 0.0, 10.0], 166: ["Crossbow", 0.0, 10.0],
	167: ["AK-74", 0.0, 10.0], 168: ["AKM", 0.0, 10.0],
	169: ["AKS74U", 0.0, 10.0], 170: ["AUG", 5.0, 15.0],
	171: ["Bizon", 0.0, 10.0], 172: ["IZH-43", 0.0, 10.0],
	173: ["FN CAL", 0.0, 10.0], 174: ["Groza", 0.0, 10.0],
	175: ["L85", 0.0, 10.0], 176: ["M4 Carbine", 0.0, 10.0],
	177: ["Madsen", 5.0, 15.0], 178: ["Mosin", 0.0, 10.0],
	179: ["MP5K", 0.0, 10.0], 180: ["Remington 870", 0.0, 10.0],
	181: ["Repeater", 0.0, 10.0], 182: ["RPK", 0.0, 10.0],
	183: ["Saiga-12", 0.0, 10.0], 184: ["SKS", 0.0, 10.0],
	185: ["Sporter 22", 0.0, 10.0], 186: ["SV-98", 0.0, 10.0],
	187: ["SVD", 0.0, 10.0], 188: ["UMP-45", 0.0, 10.0],
	189: ["VSS", 0.0, 10.0], 190: ["Amphibia", 0.0, 10.0],
	191: ["Kolt 1911", 0.0, 10.0], 192: ["FNX-45", 0.0, 10.0],
	193: ["Glock", 0.0, 10.0], 194: ["MAC-10", 0.0, 10.0],
	195: ["Magnum", 0.0, 10.0], 196: ["PB", 0.0, 10.0],
	197: ["PM", 0.0, 10.0], 198: ["Rare Kolt 1911", 0.0, 10.0],
	199: ["Sawed IZH-43", 0.0, 10.0], 200: ["Sawed Repeater", 0.0, 10.0],
	201: ["Sawed Mosin", 0.0, 10.0],
}
var _cases: Array[Dictionary] = []
var _player: Player
var _status: PlayerStatus
var _progression: PlayerProgression
var _host: Node2D
var _case_failed := false
var _case_name := ""

func run(args: Dictionary, engine_log: Support.EngineLog) -> Dictionary:
	_register()
	var saved_level := GameConfig.level
	var saved_difficulty := GameConfig.difficulty
	var saved_seed := GameConfig.map_seed
	var count := 0
	var failed := 0
	for entry in _cases:
		if args.has("--case") and not args["--case"] in entry.name:
			continue
		count += 1
		_case_name = entry.name
		_case_failed = false
		GameConfig.level = 0
		GameConfig.difficulty = GameConfig.Difficulty.REGULAR
		_host = Node2D.new()
		add_child(_host)
		_player = load("res://character/player/player.tscn").instantiate()
		_host.add_child(_player)
		_player.item_drop_target.container = _host
		_player.set_physics_process(false)
		_status = _player.status
		_status.set_physics_process(false)
		_status.hunger_decrease_rate = 0.0
		_status.thirst_decrease_rate = 0.0
		_status._natural_restore_rate = 0.0
		_status.hunger = 80.0
		_status.thirst = 80.0
		_status.temperature = 80.0
		_progression = _player.progression
		await entry.callback.call()
		_host.queue_free()
		await get_tree().process_frame
		await get_tree().physics_frame
		for event in engine_log.take_events():
			if event.type != Logger.ERROR_TYPE_WARNING:
				_check(false, "ENGINE " + event.message)
		failed += int(_case_failed)
		print("CASE=%s RESULT=%s" % [_case_name, "FAIL" if _case_failed else "PASS"])
	GameConfig.level = saved_level
	GameConfig.difficulty = saved_difficulty
	GameConfig.map_seed = saved_seed
	return {"cases": count, "failed": failed + int(count == 0)}

func _register() -> void:
	_add("catalog_all_perks_and_layout", _catalog)
	for level in range(4):
		_add("passive_level_%d" % level, _passive_level.bind(level))
	_add("passive_boundaries_fractional_steps_and_death", _passive_boundaries)
	_add("purchase_thresholds_and_cumulative_experience", _purchases)
	_add("purchase_rejection_and_character_grants", _rejections)
	_add("notification_affordability_boundaries_and_all_learned", _notification_boundaries)
	_add("restore_atomic_validation_and_effect_replay", _restore)
	_add("reset_removes_effects_and_preserves_other_speed_sources", _reset)
	_add("consumption_experience_completion_cancel_death_and_isolation", _cola)
	_add("energy_completion_full_duration_stack_and_refresh", _energy)
	_add("energy_cancel_death_and_no_early_start", _energy_cancel)
	_add("survival_decay_perks_and_starvation_boundary", _decay)
	_add("regeneration_threshold_vitamins_and_health_conditions", _regen)
	_add("bleeding_rate_restore_and_reset", _bleeding)
	_add("status_clock_rebind_and_tree_reentry", _bindings)
	_add("melee_critical_and_block_perks_fists_and_weapon", _melee_perks)
	_add("sharpshooter_bonus_and_arrow_launch_snapshot", _sharpshooter)
	_add("all_creature_type_rewards", _creature_rewards)
	_add("creature_lethal_damage_ownership", _lethal_ownership)
	_add("panel_states_purchase_and_hud_notifications", _panel_states)
	_add("panel_rebind_exit_reentry_and_death", _panel_lifecycle)
	_add("world_panel_control_locks_and_player_binding", _world_panel)
	_add("world_kill_rewards_all_types_and_damage_paths", _world_rewards)
	_add("world_screamer_weapon_hits_and_player_binding", _screamer_hits)
	_add("snowborn_temperature_before_after_and_reset", _temperature_perk.bind(false))
	_add("warm_zone_temperature_before_after_and_reset", _temperature_perk.bind(true))
	_add("world_hunter_night_and_ammunition_effects_rebinding", _world_effects)
	_add("sharpshooter_actual_hitscan_and_nonprecise_pellets", _perk_hitscan)

func _add(name: String, callback: Callable) -> void:
	_cases.append({"name": "progression_" + name, "callback": callback})

func _check(condition: bool, message: String) -> void:
	if not condition:
		_case_failed = true
		print("FAIL %s %s" % [_case_name, message])

func _near(actual: float, expected: float, message: String) -> void:
	_check(absf(actual - expected) < 0.000001, "%s actual=%.9f expected=%.9f" % [message, actual, expected])

func _catalog() -> void:
	var ids: Array[StringName] = [&"header", &"spotter", &"runner", &"camel", &"hamster", &"snowborn", &"farmer", &"regen",
		&"meleedef", &"meleeatk", &"trunkster", &"hunter", &"sweethome", &"metabolism", &"eye", &"agronom"]
	_check(_progression.catalog.entries.size() == 16, "16 entries")
	_check(_progression.catalog.layout.size() == 16, "16 panel positions")
	for frame in range(ids.size()):
		var perk := _progression.catalog.perk(ids[frame])
		_check(perk != null and perk.id == ids[frame] and perk.icon_frame == frame and not perk.display_name.is_empty() and not perk.description.is_empty(), "named perk and icon " + str(ids[frame]))
	var positions: Array[StringName] = []
	for id in _progression.catalog.layout:
		_check(id in ids and not id in positions, "unique known layout id")
		positions.append(id)

func _passive_level(level: int) -> void:
	GameConfig.level = level
	_progression.tick(10.0)
	_check(_progression.display_experience() == [1, 2, 3, 3][level], "independent level rate")

func _passive_boundaries() -> void:
	_progression.tick(9.99)
	_check(_progression.display_experience() == 0, "no early experience")
	_progression.tick(0.01)
	_check(_progression.display_experience() == 1, "full ten seconds")
	_progression.reset()
	for index in range(600):
		_progression.tick(1.0 / 60.0)
	_check(_progression.display_experience() == 1, "600 physical steps")
	_progression.reset()
	_progression.tick(25.0)
	_check(_progression.display_experience() == 2, "large step crosses two boundaries")
	_progression.tick(5.0)
	_check(_progression.display_experience() == 3, "large step keeps remainder")
	_status.health = 0.0
	_progression.tick(20.0)
	_check(_progression.display_experience() == 3, "dead player earns nothing")

func _purchases() -> void:
	_progression.add_xp(1100)
	var thresholds := [200, 516, 816, 1116]
	var ids: Array[StringName] = [&"runner", &"camel", &"hamster", &"regen"]
	for index in range(4):
		_check(_progression.next_perk_cost() == thresholds[index], "independent price sequence")
		_check(_progression.buy_perk(ids[index]), "purchase succeeds")
		_check(_progression.experience == 1116, "purchase preserves cumulative score")
	_check(_progression.learned_perks().size() == 4, "four learned perks")

func _rejections() -> void:
	var notifications := [0]
	var learned := [0]
	_progression.notification_requested.connect(func(): notifications[0] += 1)
	_progression.perk_learned.connect(func(_id): learned[0] += 1)
	_check(not _progression.buy_perk(&"runner"), "insufficient score rejected")
	_check(not _progression.buy_perk(&"unknown"), "unknown perk rejected")
	_check(learned[0] == 0, "rejected purchase emits no learn")
	_check(not _progression.add_xp(NAN) and not _progression.add_xp(INF) and not _progression.add_xp(-1) and not _progression.add_xp(0.5), "invalid experience rejected")
	_check(_progression.grant_perk(&"runner"), "character grants perk")
	_check(_progression.next_perk_cost() == 200, "character grant leaves first price")
	_check(not _progression.grant_perk(&"runner"), "duplicate grant rejected")
	_progression.add_xp(184)
	_check(not _progression.buy_perk(&"runner"), "duplicate purchase rejected")
	_progression.add_xp(100)
	_check(notifications[0] == 1 and learned[0] == 1, "threshold notification once")

func _notification_boundaries() -> void:
	var notifications := [0]
	_progression.notification_requested.connect(func(): notifications[0] += 1)
	for step in [[83, 99, 0], [1, 100, 0], [99, 199, 0], [1, 200, 1]]:
		_progression.add_xp(step[0])
		_check(_progression.experience == step[1] and notifications[0] == step[2], "notification at internal score %d" % step[1])
		_check(_progression.to_dict().notification_shown == (step[2] == 1), "notification state at internal score %d" % step[1])
	_check(_progression.can_buy(&"runner"), "first notification coincides with affordable perk")
	_progression.buy_perk(&"runner")
	_progression.add_xp(316)
	_check(notifications[0] == 1, "later affordability does not repeat notification")
	_progression.reset()
	for perk in _progression.catalog.entries:
		_progression.grant_perk(perk.id)
	_progression.add_xp(184)
	_check(notifications[0] == 1 and not _progression.to_dict().notification_shown, "fully learned catalog has no purchase notification")

func _restore() -> void:
	var expected := {"experience": 816, "learned": ["runner", "metabolism", "eye", "farmer"],
		"bought_count": 2, "passive_elapsed": 9.5, "energy_remaining": 4.25, "notification_shown": true}
	_progression.add_xp(800)
	_progression.buy_perk(&"runner")
	_progression.buy_perk(&"metabolism")
	_progression.grant_perk(&"eye")
	_progression.grant_perk(&"farmer")
	_progression.tick(1.75)
	var drink := ItemCreator.get_resource(ENERGY_DRINK_PROJECT_ID) as NumberItemResource
	_status.begin_item_use(drink, PlayerStatus.ItemUseKind.CONSUME)
	_status.tick(2.0)
	_status.tick(5.75)
	_check(_progression.to_dict() == expected, "save matches independent six nondefault fields")
	var record: Dictionary = JSON.parse_string('{"experience":816,"learned":["runner","metabolism","eye","farmer"],"bought_count":2,"passive_elapsed":9.5,"energy_remaining":4.25,"notification_shown":true}')
	_progression.reset()
	_near(_player.movement_speed(), 100.0, "reset baseline")
	_check(_progression.from_dict(record), "JSON record restored")
	_near(_player.movement_speed(), 135.0, "restoration replays runner and active Energy Drink")
	_check(_progression.experience == 816 and _progression.display_experience() == 800, "restored internal and displayed score")
	_check(_progression.learned_perks() == [&"runner", &"metabolism", &"eye", &"farmer"] and _progression.next_perk_cost() == 816, "restoration separates four learned perks from two purchases")
	_near(_progression.energy_boost_remaining, 4.25, "restored active boost remainder")
	_check(_progression.to_dict() == expected, "JSON record preserves independent six field values")
	var bad := record.duplicate(true)
	bad.learned.append("unknown")
	_check(not _progression.from_dict(bad) and _progression.to_dict() == expected, "unknown id rejected atomically")
	bad = record.duplicate(true)
	bad.learned.append("runner")
	_check(not _progression.from_dict(bad) and _progression.to_dict() == expected, "duplicate id rejected atomically")
	bad = record.duplicate(true)
	bad.bought_count = 5
	_check(not _progression.from_dict(bad) and _progression.to_dict() == expected, "invalid purchase count rejected")
	bad = record.duplicate(true)
	bad.experience = 16.5
	_check(not _progression.from_dict(bad) and _progression.to_dict() == expected, "fractional score rejected")
	for key in expected:
		bad = record.duplicate(true)
		bad.erase(key)
		_check(not _progression.from_dict(bad) and _progression.to_dict() == expected, "missing field rejected atomically " + key)
	var recursive := [true]
	_progression.perks_reset.connect(func(): recursive[0] = _progression.buy_perk(&"camel"))
	_check(_progression.from_dict(record) and not recursive[0], "restoration notifications cannot reenter")
	var notifications := [0]
	_progression.notification_requested.connect(func(): notifications[0] += 1)
	_status.tick(4.249)
	_near(_player.movement_speed(), 135.0, "restored boost remains until its final millisecond")
	_near(_progression.energy_boost_remaining, 0.001, "restored boost final millisecond")
	_check(_progression.experience == 817, "restored passive remainder crosses one interval")
	_status.tick(0.001)
	_near(_player.movement_speed(), 110.0, "restored boost expires to runner speed")
	_near(_progression.energy_boost_remaining, 0.0, "restored boost expires exactly")
	_check(notifications[0] == 0, "restored notification state suppresses another request")

func _reset() -> void:
	var other := RefCounted.new()
	_player.set_speed_modifier(other, -20.0)
	_progression.grant_perk(&"runner")
	_near(_player.movement_speed(), 90.0, "runner is additive")
	_progression.reset()
	_check(_progression.experience == 16 and _progression.learned_perks().is_empty() and _progression.next_perk_cost() == 200, "new run baseline")
	_near(_player.movement_speed(), 80.0, "reset keeps other sources")

func _cola() -> void:
	var cola := ItemCreator.get_resource(NUKO_COLA_PROJECT_ID) as NumberItemResource
	_check(_status.begin_item_use(cola, PlayerStatus.ItemUseKind.CONSUME), "Nuko Cola begins")
	_status.tick(1.99)
	_check(_progression.display_experience() == 0, "Nuko Cola wait earns nothing")
	_status.tick(0.01)
	_check(_progression.display_experience() == 50, "Nuko Cola completion earns fifty")
	_status.tick(1.0)
	_check(_progression.display_experience() == 50, "completion counted once")
	_status.begin_item_use(cola, PlayerStatus.ItemUseKind.CONSUME)
	_status.cancel_item_use()
	_status.tick(2.0)
	_check(_progression.display_experience() == 50, "cancel earns nothing")
	var other: Player = load("res://character/player/player.tscn").instantiate()
	_host.add_child(other)
	other.status.set_physics_process(false)
	other.status.begin_item_use(cola, PlayerStatus.ItemUseKind.CONSUME)
	other.status.tick(2.0)
	_check(other.progression.display_experience() == 50 and _progression.display_experience() == 50, "two players isolated")
	_status.begin_item_use(cola, PlayerStatus.ItemUseKind.CONSUME)
	_status.health = 0.0
	_status.tick(2.0)
	_check(_progression.display_experience() == 50, "death cancels experience")

func _energy() -> void:
	var notifications := [0]
	_progression.speed_effects_changed.connect(func():
		notifications[0] += 1
		var before := _progression.to_dict()
		_check(not _progression.add_xp(1) and not _progression.grant_perk(&"snowborn"), "speed notifications reject nested score and perk writes")
		_check(not _progression.from_dict(before), "speed notifications reject nested restore")
		_progression.tick(10.0)
		_progression.reset()
		_progression.setup_status(null)
		_check(_progression.to_dict() == before and _progression.status == _status, "speed notifications preserve data clock and binding")
	)
	var drink := ItemCreator.get_resource(ENERGY_DRINK_PROJECT_ID) as NumberItemResource
	_status.begin_item_use(drink, PlayerStatus.ItemUseKind.CONSUME)
	_status.tick(1.99)
	_near(_player.movement_speed(), 100.0, "no speed before Energy Drink completes")
	_status.tick(0.01)
	_near(_player.movement_speed(), 125.0, "Energy Drink adds twenty five")
	_near(_progression.energy_boost_remaining, 10.0, "completion starts full ten seconds")
	_progression.grant_perk(&"runner")
	_near(_player.movement_speed(), 135.0, "runner stacks with Energy Drink")
	_status.tick(9.99)
	_near(_player.movement_speed(), 135.0, "boost lasts through 9.99 seconds")
	_status.tick(0.01)
	_near(_player.movement_speed(), 110.0, "expiry restores runner speed")
	_status.begin_item_use(drink, PlayerStatus.ItemUseKind.CONSUME)
	_status.tick(2.0)
	_status.tick(3.0)
	_status.begin_item_use(drink, PlayerStatus.ItemUseKind.CONSUME)
	_status.tick(2.0)
	_near(_progression.energy_boost_remaining, 10.0, "repeat refreshes duration")
	_near(_player.movement_speed(), 135.0, "repeat does not stack sources")
	for index in range(600):
		_status.tick(1.0 / 60.0)
	_near(_player.movement_speed(), 110.0, "fractional duration ends at ten seconds")
	_check(notifications[0] >= 6, "completion learning and expiry all notify speed effects")

func _energy_cancel() -> void:
	var drink := ItemCreator.get_resource(ENERGY_DRINK_PROJECT_ID) as NumberItemResource
	_status.begin_item_use(drink, PlayerStatus.ItemUseKind.CONSUME)
	_status.cancel_item_use()
	_status.tick(2.0)
	_near(_player.movement_speed(), 100.0, "cancel prevents boost")
	_status.begin_item_use(drink, PlayerStatus.ItemUseKind.CONSUME)
	_status.health = 0.0
	_status.tick(2.0)
	_near(_player.movement_speed(), 100.0, "death during consumption prevents boost")

func _decay() -> void:
	_status.hunger_decrease_rate = 0.4
	_status.thirst_decrease_rate = 0.4
	_status.tick(5.0)
	_near(_status.hunger, 78.0, "baseline hunger decay")
	_near(_status.thirst, 78.0, "baseline thirst decay")
	_progression.grant_perk(&"hamster")
	_progression.grant_perk(&"camel")
	_status.hunger = 80.0
	_status.thirst = 80.0
	_status.tick(5.0)
	_near(_status.hunger, 78.3, "hamster returns 0.3 in five seconds")
	_near(_status.thirst, 78.3, "camel returns 0.3 in five seconds")
	_status.health = 100.0
	_status.hunger = 0.0
	_status.thirst = 0.0
	_status.hunger_decrease_rate = 0.03
	_status.thirst_decrease_rate = 0.03
	_status.tick(1.0)
	_near(_status.health, 100.0, "perk return precedes starvation check")

func _regen() -> void:
	_status._natural_restore_rate = 1.0
	_status.health = 40.0
	_status.tick(1.0)
	_near(_status.health, 41.0, "baseline natural restore")
	_progression.grant_perk(&"regen")
	_status.health = 40.0
	_status.tick(1.0)
	_near(_status.health, 42.0, "low health additional restore")
	_status.health = 60.0
	_status.tick(1.0)
	_near(_status.health, 61.0, "high health unchanged")
	_status.health = 49.5
	_status.tick(1.0)
	_near(_status.health, 50.5, "threshold checked after normal restore")
	_status.health = 40.0
	_status.start_vitamins(10.0)
	_status.tick(1.0)
	_near(_status.health, 43.0, "vitamins and regen stack")
	_status.hunger = 40.0
	_status.tick(1.0)
	_near(_status.health, 43.0, "unhealthy conditions prevent restore")

func _bleeding() -> void:
	_status.start_bleeding()
	_status.tick(5.0)
	_near(_status.health, 97.5, "baseline five second bleeding")
	_progression.grant_perk(&"metabolism")
	_status.health = 100.0
	_status.tick(5.0)
	_near(_status.health, 98.75, "metabolism five second bleeding")
	var record := _progression.to_dict()
	_progression.from_dict(record)
	_progression.from_dict(record)
	_status.health = 100.0
	_status.tick(5.0)
	_near(_status.health, 98.75, "restoration does not halve repeatedly")
	_progression.reset()
	_status.health = 100.0
	_status.tick(5.0)
	_near(_status.health, 97.5, "reset removes bleed effect")

func _bindings() -> void:
	_progression.setup_status(_status)
	_progression.setup_status(_status)
	_status.tick(10.0)
	_check(_progression.display_experience() == 1, "idempotent clock subscription")
	_host.remove_child(_player)
	_host.add_child(_player)
	_status.tick(10.0)
	_check(_progression.display_experience() == 2, "reentry retains state and single clock")

func _melee_perks() -> void:
	_near(_player.melee_attacker.critical_percent(), 10.0, "fists base critical")
	_progression.grant_perk(&"meleeatk")
	_near(_player.melee_attacker.critical_percent(), 20.0, "fists perk critical")
	_near(_player.damage_receiver.block_percent(), 0.0, "fists base block")
	_progression.grant_perk(&"meleedef")
	_near(_player.damage_receiver.block_percent(), 0.0, "fists do not gain block")
	_progression.reset()
	for learned in [false, true]:
		if learned:
			_progression.grant_perk(&"meleeatk")
			_progression.grant_perk(&"meleedef")
		var checked := 0
		for type in ItemDatabase.get_default().items:
			if not type is MeleeWeaponResource:
				continue
			_check(EXPECTED_PROJECT_MELEE.has(type.id), "melee project item has an independent expectation " + type.item_name)
			if not EXPECTED_PROJECT_MELEE.has(type.id):
				continue
			checked += 1
			var expected: Array = EXPECTED_PROJECT_MELEE[type.id]
			var label := "project item id %d %s" % [type.id, expected[0]]
			var weapon := ItemCreator.create_from_resource(type)
			var ground := WorldItem.create(weapon)
			_host.add_child(ground)
			_check(_player.inventory.equip(ItemSlotRef.ground(ground), weapon, PlayerInventory.EquipmentType.MELEE_WEAPON), label + " melee fixture equipped")
			_near(_player.melee_attacker.critical_percent(), expected[2 if learned else 1], label + " independent critical")
			_near(_player.damage_receiver.block_percent(), expected[4 if learned else 3], label + " independent block")
			_player.inventory.consume_item(weapon)
		_check(checked == 14, "all fourteen melee project items checked before and after learning")
	_progression.reset()
	_near(_player.melee_attacker.critical_percent(), 10.0, "critical reset")

func _sharpshooter() -> void:
	for learned in [false, true]:
		if learned:
			_progression.grant_perk(&"header")
		var checked := 0
		for type in ItemDatabase.get_default().items:
			if not type is RangedWeaponResource:
				continue
			_check(EXPECTED_PROJECT_RANGED.has(type.id), "ranged project item has an independent expectation " + type.item_name)
			if not EXPECTED_PROJECT_RANGED.has(type.id):
				continue
			checked += 1
			var expected: Array = EXPECTED_PROJECT_RANGED[type.id]
			_near(_player.ranged_firer.headshot_chance_bonus(type), expected[2 if learned else 1], "project item id %d %s independent headshot bonus" % [type.id, expected[0]])
		_check(checked == 37, "all thirty seven ranged project items checked before and after learning")
	var weapon := ItemCreator.create_from_resource(ItemCreator.get_resource(ItemTestIds.PROJECT_IMPROVISED_BOW)) as RangedWeapon
	_check(weapon != null, "bow available")
	if weapon == null:
		return
	_player.inventory.put_to_inventory(weapon)
	_player.weapon_hands.set_held(PlayerInventory.EquipmentType.MAIN_WEAPON)
	var ammo := weapon.get_resource().ammo_types[0]
	var arrow: ArrowProjectile = load("res://combat/arrow.tscn").instantiate()
	_host.add_child(arrow)
	arrow.set_physics_process(false)
	arrow.launch(_player.ranged_firer, Vector2.ZERO, 0.0, ammo, ammo.ammo.damage, ammo.ammo.speed, 0.0, true)
	_near(arrow.headshot_chance_bonus, 10.0, "Improvised Bow arrow snapshots ten percentage points")
	_progression.reset()
	_near(arrow.headshot_chance_bonus, 10.0, "in flight Improvised Bow arrow keeps ten percentage points")
	_check(arrow.attacker == _player, "arrow damage attacker is player")
	arrow.queue_free()
	_player.inventory.consume_item(weapon)
	var dummy: CombatDummy = load("res://combat/dummy.tscn").instantiate()
	_host.add_child(dummy)
	dummy.global_position = _player.global_position + Vector2(60, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	for type in ItemDatabase.get_default().items:
		if not type is RangedWeaponResource or type.fire_mode != RangedWeaponResource.FireMode.BOW:
			continue
		weapon = ItemCreator.create_from_resource(type) as RangedWeapon
		_check(_player.inventory.put_to_inventory(weapon), type.item_name + " arrow fixture equipped")
		_check(_player.weapon_hands.set_held(PlayerInventory.EquipmentType.MAIN_WEAPON), type.item_name + " arrow fixture held")
		var rates: Array[float] = []
		for learned in [false, true]:
			_progression.reset()
			if learned:
				_progression.grant_perk(&"header")
			dummy.clear()
			_player.ranged_firer.rng.seed = 63371
			for shot in range(500):
				var projectile: ArrowProjectile = load("res://combat/arrow.tscn").instantiate()
				_host.add_child(projectile)
				projectile.set_physics_process(false)
				ammo = type.ammo_types[0]
				projectile.launch(_player.ranged_firer, _player.global_position, 0.0, ammo, ammo.ammo.damage, ammo.ammo.speed, 0.0, true)
				projectile.step(0.5)
			_check(dummy.received.size() == 500, type.item_name + " all physical arrows hit target")
			_check(dummy.received.all(func(info: DamageInfo): return info.attacker == _player), "arrow impacts retain player attribution")
			var rate := float(dummy.received.filter(func(info: DamageInfo): return info.is_crit).size()) / maxi(1, dummy.received.size())
			rates.append(rate)
			_check(absf(rate - (0.295 if learned else 0.195)) < 0.06, type.item_name + " actual arrow headshot probability")
		_check(rates[1] > rates[0] + 0.04, type.item_name + " learning increases observed arrow headshots")
		print("ARROW_HEADSHOTS weapon=%s before=%.3f after=%.3f" % [type.item_name, rates[0], rates[1]])
		_player.inventory.consume_item(weapon)
	await get_tree().process_frame

func _creature_rewards() -> void:
	var rewards: CreatureRewards = load("res://progression/creature_rewards.tres")
	var expected := {&"zed_normal": 8, &"zed_army": 8, &"zed_fast": 8, &"zed_buried": 8,
		&"zed_shooter": 8, &"zed_shooter_puncher": 8, &"zed_screamer": 0, &"zed_tank": 20,
		&"wolf": 5, &"deer": 0, &"rabbit": 0, &"crow": 0}
	_check(rewards.experience_by_type.size() == 12, "all twelve creature types registered")
	for id in expected:
		var type: CreatureResource = load("res://creature/resources/%s.tres" % id)
		_check(rewards.experience_for(type) == expected[id], "independent reward " + str(id))
		_check(rewards.hit_experience_for(type) == (6 if id == &"zed_screamer" else 0), "independent weapon hit reward " + str(id))
	_check(rewards.hit_experience_by_type.size() == 1, "only screamer has a weapon hit reward")

func _lethal_ownership() -> void:
	for path in ["player", "environment", "kill_null", "direct_status", "other_actor"]:
		var type: CreatureResource = load("res://creature/resources/zed_normal.tres")
		var creature: CreatureBody = type.scene.instantiate()
		var random_source := RandomNumberGenerator.new()
		random_source.seed = 42
		creature.setup(type, random_source)
		_host.add_child(creature)
		creature.set_physics_process(false)
		var killers: Array[Node] = []
		creature.died.connect(func(_creature: CreatureBody, killer: Node): killers.append(killer))
		creature.take_damage(DamageInfo.new(1.0, DamageInfo.Source.BULLET, _player))
		_check(killers.is_empty(), "nonlethal damage emits no death")
		match path:
			"player": creature.take_damage(DamageInfo.new(100.0, DamageInfo.Source.BULLET, _player))
			"environment": creature.take_damage(DamageInfo.new(100.0, DamageInfo.Source.ACID, null))
			"kill_null": creature.kill(null)
			"direct_status": creature.status.health = 0.0
			"other_actor": creature.take_damage(DamageInfo.new(100.0, DamageInfo.Source.BULLET, _host))
		var expected: Node = _player if path == "player" else (_host if path == "other_actor" else null)
		_check(killers.size() == 1 and killers[0] == expected, "lethal ownership " + path)
		creature.kill(_player)
		_check(killers.size() == 1, "death emits once " + path)

func _panel_fixture() -> PerkPanel:
	var canvas := CanvasLayer.new()
	_host.add_child(canvas)
	var panel: PerkPanel = load("res://gui/perks/perk_panel.tscn").instantiate()
	canvas.add_child(panel)
	panel.setup(_player)
	return panel

func _panel_states() -> void:
	var panel := _panel_fixture()
	var hud: ExperienceHUD = load("res://gui/perks/experience_hud.tscn").instantiate()
	panel.get_parent().add_child(hud)
	hud.setup(_player)
	var notifications: Array[bool] = []
	_progression.notification_requested.connect(func(): notifications.append(true))
	_check(panel.grid.columns == 8 and panel.buttons.size() == 16, "eight columns and sixteen named perk buttons")
	_check(panel.state_for(&"metabolism") == &"locked" and panel.buy_button.disabled, "initially unaffordable")
	_check(hud.experience_label.text == "XP 0", "constant HUD subtracts baseline")
	panel.toggle()
	_check(panel.is_open and panel.selected == &"metabolism", "opens with default selection")
	_progression.add_xp(183)
	_check(panel.buy_button.disabled and panel.cost_label.text == "Score to unlock: 184", "first purchase threshold shown without baseline")
	_progression.add_xp(1)
	_check(panel.state_for(&"metabolism") == &"affordable" and not panel.buy_button.disabled, "exact threshold unlocks selected purchase")
	panel.buy_button.pressed.emit()
	_check(_progression.has_perk(&"metabolism") and _progression.experience == 200, "button buys once without spending experience")
	_check(panel.state_for(&"metabolism") == &"learned" and panel.buy_button.disabled, "learned state cannot be bought again")
	_check(panel.cost_label.text == "Score to unlock: 500", "next purchase threshold shown without baseline")
	_progression.add_xp(316)
	_check(panel.state_for(&"runner") == &"affordable" and panel.state_for(&"metabolism") == &"learned", "all unlearned entries refresh on experience change")
	_check(hud.experience_label.text == "XP 500" and hud.notification_icon.visible, "HUD updates and shows affordable perk hint")
	_check(notifications.size() == 1, "experience notification is emitted once")
	for button in panel.buttons.values():
		var icon := button.icon as AtlasTexture
		_check(icon != null and icon.region.size == Vector2(90, 90) and Rect2(Vector2.ZERO, Vector2(512, 512)).encloses(icon.region), "icon region lies within sheet")
	_progression.reset()
	_check(hud.experience_label.text == "XP 0" and panel.state_for(&"metabolism") == &"locked", "reset refreshes panel and HUD")
	var input := InputEventKey.new()
	input.physical_keycode = KEY_P
	input.pressed = true
	_check(input.is_action_pressed(&"toggle_perks"), "P binding is registered")
	panel._input(input)
	_check(not panel.is_open, "P closes the open panel")
	panel._input(input)
	_check(panel.is_open, "P opens the panel")
	input.echo = true
	panel._input(input)
	_check(panel.is_open, "key repeat does not retoggle")

func _panel_lifecycle() -> void:
	var panel := _panel_fixture()
	var events: Array[Dictionary] = []
	panel.opened_changed.connect(func(value: bool): events.append({"player": panel.player, "open": value}))
	panel.toggle()
	var second: Player = load("res://character/player/player.tscn").instantiate()
	_host.add_child(second)
	second.status.set_physics_process(false)
	second.set_physics_process(false)
	panel.setup(second)
	_check(events.size() == 3 and events[0].player == _player and events[0].open \
		and events[1].player == _player and not events[1].open and events[2].player == second and events[2].open,
		"old binding closes before new binding opens")
	_progression.add_xp(1000)
	_check(panel.experience_label.text == "Experience: 0", "old player's experience is disconnected")
	second.progression.add_xp(184)
	_check(panel.experience_label.text == "Experience: 184", "new player's experience drives panel")
	var canvas := panel.get_parent()
	canvas.remove_child(panel)
	_check(not panel.is_open and not events[-1].open, "exit releases open state")
	canvas.add_child(panel)
	await get_tree().process_frame
	_check(panel.is_open and events[-1].open, "reentry restores visible binding")
	second.status.health = 0.0
	_check(not panel.visible and not panel.is_open, "death closes panel")
	panel.buy_selected()
	_check(not second.progression.has_perk(&"metabolism"), "death prevents UI purchase")
	panel.setup(null)
	_check(panel.buttons.is_empty() and panel.player == null and not panel.visible, "explicit unbinding clears buttons and closes")

func _load_world() -> GameWorld:
	GameConfig.map_seed = 1
	var world: GameWorld = load("res://world.tscn").instantiate()
	_host.add_child(world)
	for frame in range(60):
		if world.is_world_ready:
			break
		await get_tree().physics_frame
		await get_tree().create_timer(0.0, true, true, true).timeout
	_check(world.is_world_ready, "world becomes ready")
	world.player.status.set_physics_process(false)
	world.player.set_physics_process(false)
	world.creature_spawner.set_physics_process(false)
	return world

func _world_panel() -> void:
	var world := await _load_world()
	var first := world.player
	world.experience_hud.perks_button.pressed.emit()
	_check(world.perk_panel.is_open and not first.locks.allows(ControlLocks.MOVE) and not first.locks.allows(ControlLocks.COMBAT), "HUD opens panel and locks movement and combat")
	_check(first.locks.allows(ControlLocks.ITEMS | ControlLocks.INTERACT), "panel lock only blocks its declared controls")
	var swings := [0]
	first.melee_attacker.swung.connect(func(_critical: bool): swings[0] += 1)
	var start := first.global_position
	Input.action_press(&"move_right")
	var attack := InputEventAction.new()
	attack.action = &"attack"
	attack.pressed = true
	first.state_machine._unhandled_input(attack)
	first.set_physics_process(true)
	for frame in range(8):
		await get_tree().physics_frame
	Input.action_release(&"move_right")
	first.set_physics_process(false)
	_check(first.global_position.is_equal_approx(start) and first.velocity == Vector2.ZERO, "open panel prevents actual movement input over physics frames")
	_check(swings[0] == 0 and not first.state_machine.attack_held, "open panel rejects actual attack input")
	world.inventory_ui.show()
	world.perk_panel.close()
	_check(first.locks.allows(ControlLocks.MOVE) and not first.locks.allows(ControlLocks.COMBAT), "closing panel preserves inventory combat lock")
	world.perk_panel.toggle()
	var second: Player = load("res://character/player/player.tscn").instantiate()
	world.entities.add_child(second)
	second.status.set_physics_process(false)
	second.set_physics_process(false)
	world.bind_player(second)
	_check(first.locks.allows(ControlLocks.MOVE | ControlLocks.COMBAT), "rebinding releases both old interface lock sources")
	_check(not second.locks.allows(ControlLocks.MOVE) and not second.locks.allows(ControlLocks.COMBAT) and world.perk_panel.player == second, "open panel locks replacement player")
	world.inventory_ui.hide()
	_check(not second.locks.allows(ControlLocks.COMBAT), "closing inventory leaves panel combat lock")
	_host.remove_child(world)
	_check(second.locks.allows(ControlLocks.MOVE | ControlLocks.COMBAT), "world exit releases interface locks")
	_host.add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(world.perk_panel.is_open and not second.locks.allows(ControlLocks.MOVE) and not second.locks.allows(ControlLocks.COMBAT), "world reentry reacquires visible panel lock")
	world.bind_player(null)
	_check(second.locks.allows(ControlLocks.MOVE | ControlLocks.COMBAT) and not world.perk_panel.visible, "null binding releases locks and closes backdrop")

func _world_rewards() -> void:
	var world := await _load_world()
	var first := world.player
	var expected := {&"zed_normal": 8, &"zed_army": 8, &"zed_fast": 8, &"zed_buried": 8,
		&"zed_shooter": 8, &"zed_shooter_puncher": 8, &"zed_screamer": 6, &"zed_tank": 20,
		&"wolf": 5, &"deer": 0, &"rabbit": 0, &"crow": 0}
	for id in expected:
		var type: CreatureResource = load("res://creature/resources/%s.tres" % id)
		var creature := world.creature_spawner.spawn(type, first.global_position)
		_check(creature != null, "spawn reward fixture " + String(id))
		if creature == null:
			continue
		creature.set_physics_process(false)
		if id == &"zed_buried":
			creature.state_machine.transition_to(&"Idle")
		var before := first.progression.experience
		creature.take_damage(DamageInfo.new(10000.0, DamageInfo.Source.BULLET, first))
		_check(first.progression.experience == before + expected[id], "actual player weapon damage reward " + String(id))
		creature.kill(first)
		_check(first.progression.experience == before + expected[id], "duplicate death gives no extra reward " + String(id))
	var normal: CreatureResource = load("res://creature/resources/zed_normal.tres")
	for path in ["acid", "null_clear", "direct_status", "other_player", "outside_world"]:
		var creature := world.creature_spawner.spawn(normal, first.global_position)
		_check(creature != null, "spawn damage path fixture " + path)
		if creature == null:
			continue
		creature.set_physics_process(false)
		var before := first.progression.experience
		creature.take_damage(DamageInfo.new(1.0, DamageInfo.Source.BULLET, first))
		match path:
			"acid": creature.take_damage(DamageInfo.new(10000.0, DamageInfo.Source.ACID, null))
			"null_clear": creature.kill(null)
			"direct_status": creature.status.health = 0.0
			"other_player": creature.take_damage(DamageInfo.new(10000.0, DamageInfo.Source.BULLET, _player))
			"outside_world":
				creature.global_position = Vector2(-100, -100)
				world.creature_spawner.run_check()
		_check(first.progression.experience == before, "nonowned death gives no experience " + path)
	var before := first.progression.experience
	first.status.health = 0.0
	var delayed := world.creature_spawner.spawn(normal, first.global_position)
	delayed.set_physics_process(false)
	delayed.take_damage(DamageInfo.new(10000.0, DamageInfo.Source.BULLET, first))
	_check(first.progression.experience == before + 8, "current player retains attribution after death")
	var second: Player = load("res://character/player/player.tscn").instantiate()
	world.entities.add_child(second)
	second.set_physics_process(false)
	second.status.set_physics_process(false)
	world.bind_player(second)
	var old_kill := world.creature_spawner.spawn(normal, second.global_position)
	old_kill.set_physics_process(false)
	old_kill.take_damage(DamageInfo.new(10000.0, DamageInfo.Source.BULLET, first))
	_check(first.progression.experience == before + 8 and second.progression.display_experience() == 0, "old player kill does not reward either binding")
	world.bind_player(null)
	var unbound_kill := world.creature_spawner.spawn(normal, second.global_position)
	unbound_kill.set_physics_process(false)
	unbound_kill.take_damage(DamageInfo.new(10000.0, DamageInfo.Source.BULLET, second))
	_check(second.progression.display_experience() == 0, "unbound world does not award experience")

func _screamer_hits() -> void:
	var world := await _load_world()
	var first := world.player
	var type: CreatureResource = load("res://creature/resources/zed_screamer.tres")
	for source in [DamageInfo.Source.BULLET, DamageInfo.Source.MELEE]:
		var creature := world.creature_spawner.spawn(type, first.global_position)
		_check(creature != null, "spawn screamer weapon fixture")
		if creature == null:
			continue
		creature.set_physics_process(false)
		var before := first.progression.experience
		var health := creature.status.health
		creature.take_damage(DamageInfo.new(1.0, source, first))
		_check(not creature.is_dead and creature.status.health == health - 1.0, "first weapon hit is nonlethal")
		_check(first.progression.experience == before + 6, "nonlethal screamer weapon hit grants six experience")
		creature.take_damage(DamageInfo.new(1.0, source, first))
		_check(first.progression.experience == before + 12, "second nonlethal weapon hit grants another six")
		creature.take_damage(DamageInfo.new(10000.0, source, first))
		_check(creature.is_dead and first.progression.experience == before + 18, "lethal weapon hit grants six without a kill bonus")
		creature.take_damage(DamageInfo.new(1.0, source, first))
		creature.kill(first)
		_check(first.progression.experience == before + 18, "dead screamer grants no further hit or kill reward")
	for path in ["acid", "null_clear", "direct_status", "other_player", "outside_world", "invalid_damage", "quiet_clear"]:
		var creature := world.creature_spawner.spawn(type, first.global_position)
		_check(creature != null, "spawn screamer exclusion " + path)
		if creature == null:
			continue
		creature.set_physics_process(false)
		creature.take_damage(DamageInfo.new(1.0, DamageInfo.Source.BULLET, first))
		var before := first.progression.experience
		match path:
			"acid": creature.take_damage(DamageInfo.new(10000.0, DamageInfo.Source.ACID, first))
			"null_clear": creature.kill(first)
			"direct_status": creature.status.health = 0.0
			"other_player":
				creature.take_damage(DamageInfo.new(1.0, DamageInfo.Source.BULLET, _player))
				creature.take_damage(DamageInfo.new(10000.0, DamageInfo.Source.MELEE, _player))
			"outside_world":
				creature.global_position = Vector2(-100, -100)
				world.creature_spawner.run_check()
			"invalid_damage":
				for amount in [0.0, -1.0, NAN, INF]:
					creature.take_damage(DamageInfo.new(amount, DamageInfo.Source.BULLET, first))
				creature.kill(null)
			"quiet_clear": creature.remove_quietly()
		_check(first.progression.experience == before and _progression.display_experience() == 0, "excluded screamer path adds no reward " + path)
	var second: Player = load("res://character/player/player.tscn").instantiate()
	world.entities.add_child(second)
	second.set_physics_process(false)
	second.status.set_physics_process(false)
	world.bind_player(second)
	var creature := world.creature_spawner.spawn(type, second.global_position)
	creature.set_physics_process(false)
	var before := first.progression.experience
	creature.take_damage(DamageInfo.new(1.0, DamageInfo.Source.BULLET, first))
	_check(first.progression.experience == before and second.progression.display_experience() == 0, "old player hit rewards neither binding")
	creature.take_damage(DamageInfo.new(1.0, DamageInfo.Source.BULLET, second))
	_check(second.progression.display_experience() == 6, "replacement player receives own hit reward")
	world.bind_player(null)
	creature.take_damage(DamageInfo.new(10000.0, DamageInfo.Source.BULLET, second))
	_check(second.progression.display_experience() == 6, "unbound lethal hit grants no reward")

func _temperature_perk(warm: bool) -> void:
	var clock := GameClock.new()
	var weather := GameWeather.new()
	_host.add_child(clock)
	_host.add_child(weather)
	clock.set_physics_process(false)
	weather.set_physics_process(false)
	clock.reset_run(720)
	_status.setup_environment(clock, weather)
	if warm:
		var source := HeatSource.new()
		source.heat_value = 4.0
		source.is_warm_zone = true
		var collision := CollisionShape2D.new()
		var shape := CircleShape2D.new()
		shape.radius = 100.0
		collision.shape = shape
		source.add_child(collision)
		_host.add_child(source)
		await get_tree().physics_frame
		await get_tree().physics_frame
		_check(source in _status.heat_probe.heating_sources(), "real warm area overlaps player probe")
	var before := _status.compute_temperature_delta()
	var id := &"sweethome" if warm else &"snowborn"
	_progression.grant_perk(id)
	_near(_status.compute_temperature_delta(), before + 2.0, "learning changes temperature formula")
	_progression.reset()
	_near(_status.compute_temperature_delta(), before, "reset removes temperature bonus")

func _world_effects() -> void:
	var world := await _load_world()
	var first := world.player
	var base_radii := {}
	for id in [&"wolf", &"deer", &"rabbit"]:
		var type: CreatureResource = load("res://creature/resources/%s.tres" % id)
		var creature := world.creature_spawner.spawn(type, first.global_position)
		_check(creature != null, "spawn hunter fixture " + String(id))
		if creature != null:
			creature.set_physics_process(false)
			base_radii[id] = {"body": creature, "radius": world.creature_spawner.perception_radius_for(creature, first)}
	first.progression.grant_perk(&"hunter")
	for id in base_radii:
		var body: CreatureBody = base_radii[id].body
		_near(world.creature_spawner.perception_radius_for(body, first), 250.0, "hunter radius for " + String(id))
		_near(world.creature_spawner.perception_radius_for(body, _player), base_radii[id].radius, "other player retains type radius " + String(id))
	var old_minutes := TimeSystem.total_minutes
	TimeSystem.reset_run(120)
	world.atmosphere.set_night_strength(1.0)
	var before := world.atmosphere.tint.color
	first.progression.grant_perk(&"eye")
	_near(world.atmosphere.night_strength, 0.9, "night perk updates world strength")
	_check(world.atmosphere.tint.color.r > before.r and world.atmosphere.tint.color.g > before.g, "night vision changes actual tint")
	var resources: Array[NumberItemResource] = []
	for name in ["5.45x39_ammo", "5.56x45_ammo", ".45_acp_ammo", "7.62_ammo", "7.62x39_ammo", ".357_ammo", "12cal_ammo", ".22lr_ammo", "9mm_ammo"]:
		resources.append(load("res://item/res/number_item/%s.tres" % name))
	var plain_counts: Array[int] = []
	for type in resources:
		var random := RandomNumberGenerator.new()
		random.seed = 17017
		var item := ItemCreator.create_from_resource(type) as NumberItem
		world.loot_service.apply_spawn_values(item, random)
		plain_counts.append(item.number)
	first.progression.grant_perk(&"farmer")
	_check(world.loot_service.farmer_perk_active, "farmer learning enables world loot bonus")
	for index in range(resources.size()):
		var random := RandomNumberGenerator.new()
		random.seed = 17017
		var item := ItemCreator.create_from_resource(resources[index]) as NumberItem
		world.loot_service.apply_spawn_values(item, random)
		_check(item.number == plain_counts[index] + 3, "learning changes real ammunition count " + resources[index].item_name)
	var record := first.progression.to_dict()
	var second: Player = load("res://character/player/player.tscn").instantiate()
	world.entities.add_child(second)
	second.set_physics_process(false)
	second.status.set_physics_process(false)
	world.bind_player(second)
	_check(not world.loot_service.farmer_perk_active and world.atmosphere.night_strength == 1.0, "replacement clears previous world effects")
	first.progression.reset()
	first.progression.grant_perk(&"eye")
	_check(world.atmosphere.night_strength == 1.0, "old player signals are disconnected")
	_check(second.progression.from_dict(record), "replacement restores progression snapshot")
	_check(world.loot_service.farmer_perk_active and world.atmosphere.night_strength == 0.9, "restore replays world effects")
	_host.remove_child(world)
	_host.add_child(world)
	await get_tree().process_frame
	_check(world.loot_service.farmer_perk_active and world.atmosphere.night_strength == 0.9, "world reentry retains learned effects")
	second.progression.reset()
	_check(not world.loot_service.farmer_perk_active and world.atmosphere.night_strength == 1.0, "reset clears world effects")
	world.bind_player(null)
	_check(not world.loot_service.farmer_perk_active and world.atmosphere.night_strength == 1.0, "null binding clears world effects")
	TimeSystem.reset_run(old_minutes)

func _perk_hitscan() -> void:
	var dummy: CombatDummy = load("res://combat/dummy.tscn").instantiate()
	_host.add_child(dummy)
	dummy.global_position = _player.global_position + Vector2(40, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var weapon := ItemCreator.create_from_resource(ItemCreator.get_resource(PROJECT_AK_74)) as RangedWeapon
	_check(_player.inventory.put_to_inventory(weapon), "AK-74 fixture equipped")
	_check(_player.weapon_hands.set_held(PlayerInventory.EquipmentType.MAIN_WEAPON), "AK-74 fixture held")
	var firer := _player.ranged_firer
	var rates: Array[float] = []
	for learned in [false, true]:
		if learned:
			_progression.grant_perk(&"header")
		dummy.clear()
		firer.rng.seed = 63371
		for shot in range(500):
			if weapon.get_round_count() == 0:
				var ammo := ItemCreator.create_from_resource(weapon.get_resource().ammo_types[0]) as NumberItem
				ammo.number = weapon.get_resource().mag_size
				weapon.reload(ammo)
			weapon.durability = 100.0
			firer.cooldown_remaining = 0.0
			firer.dispersion = weapon.get_resource().basic_spread
			firer.fire(weapon, Vector2.RIGHT)
		_check(dummy.received.size() > 450, "actual precise bullets hit target")
		var heads := dummy.received.filter(func(info: DamageInfo): return info.is_crit).size()
		var rate := float(heads) / maxi(1, dummy.received.size())
		rates.append(rate)
		_check(absf(rate - (0.295 if learned else 0.195)) < 0.06, "actual headshot probability before and after perk")
	_check(rates[1] > rates[0] + 0.04, "learning increases observed hitscan headshots")
	for type_id in [PROJECT_AK_74, PROJECT_REMINGTON_870]:
		if type_id != PROJECT_AK_74:
			weapon = ItemCreator.create_from_resource(ItemCreator.get_resource(type_id)) as RangedWeapon
			_check(_player.inventory.put_to_inventory(weapon), "Remington 870 fixture equipped")
			_player.weapon_hands.set_held(PlayerInventory.EquipmentType.MAIN_WEAPON)
		dummy.clear()
		for shot in range(40):
			if weapon.get_round_count() == 0:
				var ammo := ItemCreator.create_from_resource(weapon.get_resource().ammo_types[0]) as NumberItem
				ammo.number = weapon.get_resource().mag_size
				weapon.reload(ammo)
			weapon.durability = 100.0
			firer.cooldown_remaining = 0.0
			firer.dispersion = weapon.get_resource().basic_spread + (1.0 if type_id == PROJECT_AK_74 else 0.0)
			firer.fire(weapon, Vector2.RIGHT)
		_check(not dummy.received.is_empty() and not dummy.received.any(func(info: DamageInfo): return info.is_crit), "nonprecise bullets and shotgun pellets receive no perk headshots")
	print("HEADSHOT_PERK before=%.3f after=%.3f" % [rates[0], rates[1]])
	firer.get_node("Sound").stop()
	for frame in range(3):
		await get_tree().physics_frame
		await get_tree().create_timer(0.0, true, true, true).timeout
