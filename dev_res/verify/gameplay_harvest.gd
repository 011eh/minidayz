extends Node

const Support = preload("res://dev_res/verify/verify_support.gd")
const BERRIES := [
	["red", ItemTestIds.PROJECT_CRANBERRY, Rect2(30, 0, 30, 30), Rect2(0, 0, 30, 30)],
	["blue", ItemTestIds.PROJECT_BILBERRY, Rect2(0, 30, 30, 30), Rect2(60, 0, 30, 30)],
	["yellow", ItemTestIds.PROJECT_CLOUDBERRY, Rect2(60, 30, 30, 30), Rect2(30, 30, 30, 30)],
]
const CROPS := [["pepper", ItemTestIds.PROJECT_BELL_PEPPER], ["squash", ItemTestIds.PROJECT_ZUCCHINI], ["tomato", ItemTestIds.PROJECT_TOMATO]]
const PUMP_REFILL_VALUES := [0.0, 25.0, 0.0, 25.0, 50.0, 75.0, 100.0, 150.0, 200.0]
const RAW_FOODS := [
	[ItemTestIds.PROJECT_RABBIT_MEAT, ItemTestIds.PROJECT_COOKED_RABBIT_MEAT, 25.0, 10.0],
	[ItemTestIds.PROJECT_RAW_STEAK, ItemTestIds.PROJECT_COOKED_STEAK, 25.0, 10.0],
	[ItemTestIds.PROJECT_HERRING, ItemTestIds.PROJECT_SMALL_FISH_FILLET, 20.0, 10.0],
	[ItemTestIds.PROJECT_PERCH, ItemTestIds.PROJECT_BIG_FISH_FILLET, 30.0, 15.0],
	[ItemTestIds.PROJECT_RUFFE, ItemTestIds.PROJECT_SMALL_FISH_FILLET, 20.0, 10.0],
	[ItemTestIds.PROJECT_SALMON, ItemTestIds.PROJECT_BIG_FISH_FILLET, 30.0, 15.0],
]
const RECIPES := [
	[ItemTestIds.PROJECT_ROPE, 1, ItemTestIds.PROJECT_BURLAP_SACK, 1, ItemTestIds.PROJECT_BAG, 5.0, true],
	[ItemTestIds.PROJECT_WOOD_STICKS, 3, ItemTestIds.PROJECT_BAG, 1, ItemTestIds.PROJECT_IMPROVISED_BAG, 5.0, true],
	[ItemTestIds.PROJECT_WOOD_PILES, 1, ItemTestIds.PROJECT_RAG, 1, ItemTestIds.PROJECT_CAMPFIRE_KIT, 3.0, false],
	[ItemTestIds.PROJECT_WOOD_PILES, 1, ItemTestIds.PROJECT_PAPERS, 1, ItemTestIds.PROJECT_CAMPFIRE_KIT, 3.0, false],
	[ItemTestIds.PROJECT_WOOD_PILES, 1, ItemTestIds.PROJECT_WOOD_STICKS, 3, ItemTestIds.PROJECT_CAMPFIRE_KIT, 3.0, false],
	[ItemTestIds.PROJECT_WOOD_STICKS, 4, ItemTestIds.PROJECT_ARMY_KNIFE, 1, ItemTestIds.PROJECT_CRAFTED_ARROW, 5.0, false],
	[ItemTestIds.PROJECT_WOOD_STICKS, 4, ItemTestIds.PROJECT_CLEAVER, 1, ItemTestIds.PROJECT_CRAFTED_ARROW, 5.0, false],
	[ItemTestIds.PROJECT_WOOD_STICKS, 4, ItemTestIds.PROJECT_HUNTING_KNIFE, 1, ItemTestIds.PROJECT_CRAFTED_ARROW, 5.0, false],
	[ItemTestIds.PROJECT_ASHWOOD_STICK, 1, ItemTestIds.PROJECT_ROPE, 1, ItemTestIds.PROJECT_IMPROVISED_BOW, 5.0, true],
	[ItemTestIds.PROJECT_ASHWOOD_STICK, 1, ItemTestIds.PROJECT_ROPE, 1, ItemTestIds.PROJECT_BASIC_FISHING_ROD, 4.0, true],
]

var _log: Support.EngineLog
var _host: Node2D
var _player: Player
var _cases: Array[Dictionary] = []
var _case_name := ""
var _case_failed := false

class FireplaceQuery extends Node:
	var target: Node2D
	func find(_actor: Node) -> Node2D:
		return target if is_instance_valid(target) else null

func run(args: Dictionary, engine_log: Support.EngineLog) -> Dictionary:
	_log = engine_log
	for index in range(9):
		for condition in ["none", "remote", "disabled_before", "disabled_after", "moved_after", "area_queued", "area_replaced", "reach_queued"]:
			_cases.append({"name": "harvest/plant_access_%s_%s" % [index, condition],
				"run": _case_plant_access.bind(index, condition)})
	for subject in ["object", "actor"]:
		for removal in ["none", "self", "parent", "ancestor"]:
			_cases.append({"name": "harvest/refresh_lifetime_%s_%s" % [subject, removal],
				"run": _case_refresh_lifetime.bind(subject, removal)})
	for kind in ["berry", "pump", "crop", "ripple", "pond", "pond_initialize", "refresh", "refresh_lookup", "coast", "coast_lookup"]:
		for removal in ["none", "self", "parent", "ancestor"]:
			_cases.append({"name": "harvest/environment_entry_lifetime_%s_%s" % [kind, removal],
				"run": _case_environment_entry_lifetime.bind(kind, removal)})
	for kind in ["fish", "fill"]:
		for condition in ["arguments", "depleted", "foreign", "locked", "actor_parent"]:
			_cases.append({"name": "harvest/provider_entry_%s_%s" % [kind, condition],
				"run": _case_provider_entry.bind(kind, condition)})
	for kind in ["drink", "fill", "pond", "coast"]:
		for condition in ["none", "queued_before", "queued_after"]:
			_cases.append({"name": "harvest/environment_sensor_access_%s_%s" % [kind, condition],
				"run": _case_environment_sensor_access.bind(kind, condition)})
	for payment in ["amount", "wear_zero", "wear_overdrawn", "wear_kept", "wear_exact_kept"]:
		for removal in ["none", "parent", "foreign", "callback"]:
			_cases.append({"name": "harvest/gear_cost_contents_%s_%s" % [payment, removal],
				"run": _case_gear_cost_contents.bind(payment, removal)})
	for index in range(9):
		for bound in [false, true]:
			for removal in ["none", "parent", "ancestor", "actor_parent"]:
				_cases.append({"name": "harvest/plant_parent_lifetime_%s_%s_%s" % [index, bound, removal],
					"run": _case_plant_parent_lifetime.bind(index, bound, removal)})
	for bound in [false, true]:
		for foreign in [false, true]:
			for kind in ["pump_drink", "water_fill", "pond", "coast", "cook"]:
				for restore in [false, true]:
					_cases.append({"name": "harvest/environment_world_scope_%s_%s_%s_%s" % [kind, bound, foreign, restore],
						"run": _case_environment_world_scope.bind(kind, bound, foreign, restore)})
			for index in range(9):
				_cases.append({"name": "harvest/plant_world_scope_%s_%s_%s" % [index, bound, foreign],
					"run": _case_plant_world_scope.bind(index, bound, foreign)})
			for coast in [false, true]:
				_cases.append({"name": "harvest/fish_visibility_world_scope_%s_%s_%s" % [coast, bound, foreign],
					"run": _case_fish_visibility_world_scope.bind(coast, bound, foreign)})
			_cases.append({"name": "harvest/pond_reentry_world_scope_%s_%s" % [bound, foreign],
				"run": _case_pond_reentry_world_scope.bind(bound, foreign)})
	for index in [0, 1, 8, 9]:
		for removal in ["none", "self", "parent", "ancestor", "detached", "unbound", "rebound", "foreign"]:
			_cases.append({"name": "harvest/craft_drop_lifetime_%s_%s" % [index, removal],
				"run": _case_craft_drop_lifetime.bind(index, removal)})
	for removal in ["none", "parent", "ancestor", "detached", "target", "scene_root"]:
		_cases.append({"name": "harvest/drop_fallback_lifetime_" + removal,
			"run": _case_drop_fallback_lifetime.bind(removal)})
	for attack in [false, true]:
		for index in range(RAW_FOODS.size()):
			for cooking in [false, true]:
				_cases.append({"name": "harvest/food_notification_commit_%s_%s_%s" % [index, cooking, attack],
					"run": _case_food_notification_commit.bind(index, cooking, attack)})
		for project_item_id in [ItemTestIds.PROJECT_HERRING, ItemTestIds.PROJECT_PERCH, ItemTestIds.PROJECT_RUFFE, ItemTestIds.PROJECT_SALMON]:
			for rod_id in [ItemTestIds.PROJECT_BASIC_FISHING_ROD, ItemTestIds.PROJECT_SPINNING_FISHING_ROD]:
				_cases.append({"name": "harvest/fish_notification_commit_%s_%s_%s" % [_describe(project_item_id), _describe(rod_id), attack],
					"run": _case_fish_notification_commit.bind(project_item_id, rod_id, attack)})
	for kind in ["raw_food", "craft", "water_fill", "fishing"]:
		for scenario in ["restore_foreign", "actor_moved", "item_moved", "foreign_duplicate", "detached", "ancestor_queued", "unbound_world"]:
			_cases.append({"name": "harvest/action_world_source_%s_%s" % [kind, scenario],
				"run": _case_action_world_source.bind(kind, scenario)})
		_cases.append({"name": "harvest/action_live_sources_" + kind, "run": _case_live_action_sources.bind(kind)})
		for invalid in ["missing", "same_id_replacement", "ground_ambiguous"]:
			_cases.append({"name": "harvest/action_source_reject_%s_%s" % [kind, invalid],
				"run": _case_action_source_reject.bind(kind, invalid)})
		for location in ["stored", "nested", "ground"]:
			for cancel in [false, true]:
				_cases.append({"name": "harvest/action_identity_%s_%s_cancel_%s" % [kind, location, cancel],
					"run": _case_action_identity.bind(kind, location, cancel)})
	for cancel in [false, true]:
		_cases.append({"name": "harvest/action_identity_craft_equipped_cancel_%s" % cancel,
			"run": _case_action_identity.bind("craft", "equipped", cancel)})
	for intent in ["cook", "pump_drink"]:
		for cancel in [false, true]:
			_cases.append({"name": "harvest/action_restore_%s_cancel_%s" % [intent, cancel],
				"run": _case_restore_target_action.bind(intent, cancel)})
	_cases.append({"name": "harvest/assertion_vocabulary", "run": _case_assertion_vocabulary})
	_cases.append({"name": "harvest/refresh_rebind_berry", "run": _case_refresh_rebind.bind("berry")})
	for index in range(PUMP_REFILL_VALUES.size()):
		_cases.append({"name": "harvest/refresh_rebind_pump_index_%s" % index, "run": _case_refresh_rebind.bind("pump", index)})
	for invalid_sand in [false, true]:
		_cases.append({"name": "harvest/coastal_deferred_restore_invalid_%s" % invalid_sand,
			"run": _case_coastal_deferred_restore.bind(invalid_sand)})
	for project_item_id in [ItemTestIds.PROJECT_HERRING, ItemTestIds.PROJECT_PERCH, ItemTestIds.PROJECT_RUFFE, ItemTestIds.PROJECT_SALMON]:
		_cases.append({"name": "harvest/ground_quantity_%s" % _describe(project_item_id), "run": _case_ground_quantity.bind(project_item_id)})
	for index in range(RECIPES.size()):
		_cases.append({"name": "harvest/crafting_wait_cancel_hit_recipe_%d" % index, "run": _case_recipe.bind(index)})
		for attack in ["deplete", "free_source", "replace_data"]:
			_cases.append({"name": "harvest/crafting_transaction_%d_%s" % [index, attack],
				"run": _case_craft_transaction.bind(index, attack)})
	for kind in ["data_replaced", "source_freed", "source_rebound", "source_reparented", "source_transferred", "stack_changed", "equipped_broken", "external_lock"]:
		_cases.append({"name": "harvest/crafting_completion_" + kind, "run": _case_unavailable.bind(kind)})
	for project_item_id in [ItemTestIds.PROJECT_ARMY_KNIFE, ItemTestIds.PROJECT_CLEAVER, ItemTestIds.PROJECT_HUNTING_KNIFE]:
		for location in ["stored", "ground", "equipped"]:
			for durability in [0.0, 5.0, 12.0, 37.0]:
				_cases.append({"name": "harvest/crafting_cancel_%s_%s_%s" % [_describe(project_item_id), location, durability],
					"run": _case_knife_cancel.bind(project_item_id, location, durability)})
	for entry in [
		["shared_clock_progress", _case_action_progress],
		["cancel_key_other_locks", _case_action_cancel],
		["restored_progress", _case_action_restore],
		["local_instances_death", _case_action_local],
		["completion_unlock_pose", _case_action_complete],
	]:
		_cases.append({"name": "harvest/timed_action_" + entry[0], "run": entry[1]})
	for intent in [PlayerStatus.ItemUseKind.CONSUME, PlayerStatus.ItemUseKind.BANDAGE]:
		_cases.append({"name": "harvest/timed_action_item_cancel_%s" % intent, "run": _case_item_cancel.bind(intent)})
		_cases.append({"name": "harvest/timed_action_item_restore_%s" % intent, "run": _case_item_restore.bind(intent)})
	for kind in ["saved_menu", "split_dialog", "active_drag"]:
		_cases.append({"name": "harvest/timed_action_inventory_" + kind, "run": _case_action_inventory.bind(kind)})
	for index in range(BERRIES.size()):
		for perk in ["none", "agronom", "farmer"]:
			for full_inventory in [false, true]:
				_cases.append({"name": "harvest/berry_%s_%s_full_%s" % [BERRIES[index][0], perk, full_inventory],
					"run": _case_berry_harvest.bind(index, perk, full_inventory)})
		_cases.append({"name": "harvest/berry_empty_" + BERRIES[index][0], "run": _case_berry_empty.bind(index)})
	for kind in ["death", "actor_freed", "target_freed", "target_reparented", "data_replaced", "external_lock", "second_actor", "synchronous_cancel", "variety_changed", "world_changed"]:
		_cases.append({"name": "harvest/berry_completion_" + kind, "run": _case_berry_unavailable.bind(kind)})
	for kind in ["distance", "distribution", "multiple_cycles", "two_worlds", "timer", "reentry"]:
		_cases.append({"name": "harvest/berry_refresh_" + kind, "run": _case_berry_refresh.bind(kind)})
	for index in range(CROPS.size()):
		for harvested in [false, true]:
			for kind in ["boundaries", "steps", "restore", "pause"]:
				_cases.append({"name": "harvest/crop_cleanup_%s_harvested_%s_%s" % [CROPS[index][0], harvested, kind],
					"run": _case_crop_cleanup.bind(index, harvested, kind)})
		for kind in ["stages", "wither_distribution", "restore"]:
			_cases.append({"name": "harvest/crop_%s_%s" % [CROPS[index][0], kind], "run": _case_crop_growth.bind(index, kind)})
		for perk in ["none", "agronom", "farmer"]:
			for full_inventory in [false, true]:
				_cases.append({"name": "harvest/crop_%s_%s_full_%s" % [CROPS[index][0], perk, full_inventory],
					"run": _case_crop_harvest.bind(index, perk, full_inventory)})
	_cases.append({"name": "harvest/crop_invalid_restore", "run": _case_crop_bad_restore})
	_cases.append({"name": "harvest/crop_planter_callable_lifetime", "run": _case_crop_planter})
	for amounts in [[100.0, 40.0, 75.0, 65.0], [100.0, 90.0, 90.0, 100.0],
		[100.0, 99.6, 100.0, 100.0], [25.0, 40.0, 0.0, 65.0], [10.0, 40.0, 0.0, 50.0],
		[10.0, 95.0, 0.0, 100.0], [0.0, 40.0, 0.0, 40.0], [100.0, 100.0, 100.0, 100.0]]:
		_cases.append({"name": "harvest/pump_drink_water_%s_thirst_%s" % [amounts[0], amounts[1]],
			"run": _case_pump_drink.bind(amounts)})
	for project_item_id in [ItemTestIds.PROJECT_WATER_BOTTLE, ItemTestIds.PROJECT_CANTEEN]:
		for kind in ["plentiful", "limited", "exact", "fractional", "full", "empty", "no_pump", "ground"]:
			_cases.append({"name": "harvest/pump_fill_%s_%s" % [_describe(project_item_id), kind],
				"run": _case_pump_fill.bind(project_item_id, kind)})
	for kind in ["target_freed", "target_reparented", "actor_freed", "death", "data_replaced", "moved_away",
		"source_transferred", "source_rebound", "source_reparented", "resource_changed", "emptied", "filled",
		"external_lock", "interaction_disabled", "world_changed", "synchronous_cancel", "second_actor"]:
		_cases.append({"name": "harvest/pump_completion_" + kind, "run": _case_pump_unavailable.bind(kind)})
	for kind in ["distribution", "distance", "timer", "restore", "spawn", "two_worlds"]:
		_cases.append({"name": "harvest/pump_refresh_" + kind, "run": _case_pump_refresh.bind(kind)})
	for kind in ["tones", "limit", "inventory", "consumption", "craft", "harvest", "lifetime", "reentry"]:
		_cases.append({"name": "harvest/floating_message_" + kind, "run": _case_floating_message.bind(kind)})
	for kind in ["world", "inventory", "replace_fade_in", "replace_wait", "replace_fade_out", "close_inventory"]:
		_cases.append({"name": "harvest/floating_timing_" + kind, "run": _case_floating_timing.bind(kind)})
	for coast in [false, true]:
		_cases.append({"name": "harvest/fish_distribution_coast_%s" % coast, "run": _case_fish_distribution.bind(coast)})
		for rod_id in [ItemTestIds.PROJECT_BASIC_FISHING_ROD, ItemTestIds.PROJECT_SPINNING_FISHING_ROD]:
			for location in ["stored", "ground"]:
				_cases.append({"name": "harvest/fish_wait_cancel_hit_coast_%s_%s_%s" % [coast, _describe(rod_id), location],
					"run": _case_fish_wait.bind(coast, rod_id, location)})
	for rod_id in [ItemTestIds.PROJECT_BASIC_FISHING_ROD, ItemTestIds.PROJECT_SPINNING_FISHING_ROD]:
		for durability in [0.0, 5.0, 100.0]:
			_cases.append({"name": "harvest/fish_rod_%s_remaining_%s" % [_describe(rod_id), durability],
				"run": _case_fish_rod.bind(rod_id, durability)})
	for result in ["failure", "common", "rare"]:
		for coast in [false, true]:
			for full_inventory in [false, true]:
				_cases.append({"name": "harvest/fish_result_%s_coast_%s_full_%s" % [result, coast, full_inventory],
					"run": _case_fish_result.bind(result, coast, full_inventory)})
	for kind in ["target_freed", "target_reparented", "actor_freed", "death", "data_replaced", "moved_away",
		"source_transferred", "source_rebound", "source_reparented", "resource_changed", "rod_broken", "nest_consumed",
		"external_lock", "target_disabled", "world_changed", "synchronous_cancel", "second_actor", "catch_table_changed"]:
		_cases.append({"name": "harvest/fish_completion_" + kind, "run": _case_fish_unavailable.bind(kind)})
	for kind in ["no_nest", "absent_nest", "restore", "bad_table", "ripples"]:
		_cases.append({"name": "harvest/fish_entry_" + kind, "run": _case_fish_entry.bind(kind)})
	for kind in ["reentry", "boundary", "multiple_players", "restore", "spawn_stream", "reparent", "no_players", "freed_player"]:
		_cases.append({"name": "harvest/pond_fish_" + kind, "run": _case_pond_fish.bind(kind)})
	for kind in ["period", "east", "boundary", "vertical_boundaries", "distribution", "multiple_players", "pause_world",
		"pause_player", "pause_service", "no_players", "dead_player", "freed_player", "two_worlds", "restore", "rebind", "reentry",
		"cancel_on_rebuild", "missing_sand", "late_bind", "pause_tree", "large_steps", "stream_replaced", "different_world_bind", "reserved_service_freed"]:
		_cases.append({"name": "harvest/coastal_fish_" + kind, "run": _case_coastal_fish.bind(kind)})
	for index in range(RAW_FOODS.size()):
		for location in ["stored", "ground"]:
			for infection in [false, true]:
				_cases.append({"name": "harvest/raw_food_%s_%s_infection_%s" % [_describe(RAW_FOODS[index][0]), location, infection],
					"run": _case_raw_food.bind(index, location, infection)})
		for location in ["stored", "ground", "full"]:
			_cases.append({"name": "harvest/raw_food_cook_%s_%s" % [_describe(RAW_FOODS[index][0]), location],
				"run": _case_cook_food.bind(index, location)})
		_cases.append({"name": "harvest/raw_food_no_fireplace_%s" % _describe(RAW_FOODS[index][0]),
			"run": _case_no_fireplace.bind(index)})
	for project_item_id in [ItemTestIds.PROJECT_SMALL_FISH_FILLET, ItemTestIds.PROJECT_BIG_FISH_FILLET]:
		_cases.append({"name": "harvest/raw_food_fillet_%s" % _describe(project_item_id), "run": _case_fish_fillet.bind(project_item_id)})
	for project_item_id in [ItemTestIds.PROJECT_COOKED_RABBIT_MEAT, ItemTestIds.PROJECT_COOKED_STEAK]:
		_cases.append({"name": "harvest/food_confirmation_%s" % _describe(project_item_id), "run": _case_cooked_meat.bind(project_item_id)})
	for cooking in [false, true]:
		for kind in ["source_freed", "source_rebound", "source_reparented", "source_transferred", "data_replaced",
			"resource_changed", "stack_changed", "external_lock", "death", "actor_reparented", "actor_freed",
			"provider_removed", "synchronous_cancel"]:
			_cases.append({"name": "harvest/raw_food_completion_%s_cooking_%s" % [kind, cooking],
				"run": _case_raw_food_unavailable.bind(kind, cooking)})
	for kind in ["extinguished", "out_of_reach", "target_freed", "target_reparented", "query_replaced", "query_owner_freed", "different_world", "target_disabled", "invalid_result", "freed_query_result"]:
		_cases.append({"name": "harvest/raw_food_fireplace_" + kind, "run": _case_cook_unavailable.bind(kind)})
	_cases.append({"name": "harvest/raw_food_infection_distribution", "run": _case_raw_infection_distribution})
	var result := {"cases": 0, "failed": 0}
	for entry in _cases:
		if args.has("--case") and not args["--case"] in entry.name:
			continue
		_case_name = entry.name
		_case_failed = false
		_new_fixture()
		await entry.run.call()
		_host.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
		for event in _log.take_events():
			if event.type != Logger.ERROR_TYPE_WARNING:
				_check(false, "ENGINE " + event.message)
		result.cases += 1
		if _case_failed:
			result.failed += 1
		print("CASE=%s RESULT=%s" % [_case_name, "FAIL" if _case_failed else "PASS"])
	if result.cases == 0:
		print("FAIL 没有匹配的采集用例")
		result.failed = 1
	return result

func _parent_fixture(parent: Node) -> Node2D:
	var node := Node2D.new()
	parent.add_child(node)
	return node

func _plant_fixture(index: int, parent: Node) -> HarvestablePlant:
	if index < 6:
		var plant := _berry(index % 3, index >= 3, parent)
		plant.has_berries = true
		return plant
	var crop := _crop(index - 6)
	crop.reparent(parent)
	crop.perk_query = Callable()
	crop.progress = 1440.0
	crop.mature = true
	return crop

func _plant_expected(index: int) -> Array:
	return [BERRIES[index % 3][1], 1] if index < 6 else [CROPS[index - 6][1], 3]

func _case_plant_access(index: int, condition: String) -> void:
	var plant := _plant_fixture(index, _host)
	var area := plant.get_node("InteractionArea") as HarvestInteraction
	var reach := _player.get_node("DetectionArea/ReachArea") as Area2D
	var expected := _plant_expected(index)
	var events := {"harvested": 0, "messages": 0}
	plant.harvested.connect(func(_actor: Node, _id: int, _quantity: int): events.harvested += 1)
	_player.message_requested.connect(func(_message: String, _tone: StringName): events.messages += 1)
	if condition == "remote": plant.position = Vector2(600, 0)
	if condition == "disabled_before": area.enabled = false
	await _wait_overlap()
	_check(reach.overlaps_area(area) == (condition != "remote"), "真实物理重叠与独立远距设置一致")
	var started := plant.harvest(_player)
	_check(started == (condition not in ["remote", "disabled_before"]), "公开采集入口拒绝远距和禁用原交互区")
	match condition:
		"disabled_after": area.enabled = false
		"moved_after":
			plant.position = Vector2(600, 0)
			await _wait_overlap()
			_check(not reach.overlaps_area(area), "完成前目标已实际离开触及范围")
		"area_queued": area.queue_free()
		"reach_queued": reach.queue_free()
		"area_replaced":
			var replacement := area.duplicate() as HarvestInteraction
			plant.remove_child(area)
			area.queue_free()
			plant.add_child(replacement)
			await _wait_overlap()
			_check(reach.overlaps_area(replacement), "同位置替代交互区确实重叠，但不是原区")
	_player.status.tick(3.0)
	var success := condition == "none"
	_check(_player.inventory.count_item(expected[0]) + _quantity_under(_host, expected[0]) == (expected[1] if success else 0),
		"正常完整收获，原区失效/远距/禁用零库存及地面收益")
	_check(events.harvested == (1 if success else 0) and events.messages == (1 if success else 0), "失效采集不发布完成事件或成功提示")
	_check(not plant._has_harvest() if success else plant._has_harvest(), "失败保留全部植株资源")
	_check(plant._harvester == null and not _player.status.action_runner.active, "全部路径释放预留及动作锁")

func _case_refresh_lifetime(subject: String, removal: String) -> void:
	var service := _refill_service(_host, [_player])
	var ancestor := _parent_fixture(_host)
	var parent := _parent_fixture(ancestor)
	if subject == "actor": _player.reparent(parent)
	var bush := _berry(0, true, parent if subject == "object" else _host)
	bush.position = Vector2(600, 0)
	var pump := _pump(123.0)
	pump.position = Vector2(900, 0)
	await _wait_overlap()
	var refresh := EnvironmentRefresh.for_context(pump)
	_check(refresh != null and bush._refresh == refresh, "实际绑定同一个环境刷新服务")
	refresh.rng.seed = 730413
	var expected := RandomNumberGenerator.new()
	expected.state = refresh.rng.state
	var expected_water := 123.0
	var removed := bush as Node if subject == "object" else _player as Node
	match removal:
		"self": removed.queue_free()
		"parent": parent.queue_free()
		"ancestor": ancestor.queue_free()
	if removal == "none" or subject == "object":
		if removal == "none": expected.randi_range(0, 1)
		expected_water = PUMP_REFILL_VALUES[expected.randi_range(0, PUMP_REFILL_VALUES.size() - 1)]
	service.tick(1480.0)
	refresh.sync()
	_check(pump.water == expected_water, "无效对象不抢占存活泵的首个随机候选，无有效玩家则保留全部水量")
	_check(refresh.rng.state == expected.state, "父/祖父排删后环境随机流只由实际存活对象推进")
	print("REFRESH_LIFETIME subject=%s removal=%s survivor_water=%s expected_water=%s rng_matches=%s" % [subject, removal, pump.water, expected_water, refresh.rng.state == expected.state])

func _case_gear_cost_contents(payment: String, removal: String) -> void:
	var gear := _create(ItemTestIds.PROJECT_BAG) as Gear
	gear.durability = 5.0
	var child := _create(ItemTestIds.PROJECT_CRANBERRY, 2) as NumberItem
	gear.slots[0] = child
	_check(_player.inventory.store_item(gear), "布袋及两份蔓越莓原实例进入库存")
	var ancestor := _parent_fixture(_host)
	var parent := _parent_fixture(ancestor)
	_player.item_drop_target.container = parent
	var foreign := _parent_fixture(_host)
	if removal == "parent": ancestor.queue_free()
	if removal == "foreign":
		_player.reparent(_parent_fixture(_host))
		_player.item_drop_target.container = foreign
	if removal == "callback": _player.inventory.world_drop = Callable()
	var before := _player.inventory.data.to_dict()
	var destroys := payment in ["amount", "wear_zero", "wear_overdrawn"]
	var cost := {"item": gear}
	match payment:
		"amount": cost.amount = 1
		"wear_zero": cost.merge({"wear": 5.0, "destroy_at_zero": true})
		"wear_overdrawn": cost.merge({"wear": 6.0, "destroy_if_overdrawn": true})
		"wear_kept": cost.merge({"wear": 4.0, "destroy_at_zero": true})
		"wear_exact_kept": cost.merge({"wear": 5.0, "destroy_if_overdrawn": true})
	var events := {"count": 0, "complete": true}
	gear.changed.connect(func():
		events.count += 1
		var nodes := _world_items_under(_host, ItemTestIds.PROJECT_CRANBERRY)
		events.complete = events.complete and (nodes.size() == 1 and nodes[0].instance == child and child.number == 2 if destroys else gear.slots[0] == child))
	var accepted := not _player.inventory.commit_action([cost]).is_empty()
	var success := removal == "none" or not destroys
	_check(accepted == success, "销毁成本预测包含整件/归零/严格超支，内容需要有效落点")
	if not success:
		_check(_player.inventory.data.to_dict() == before and gear.durability == 5.0 and not gear.consumed
			and gear.slots[0] == child and child.number == 2 and _world_items_under(_host, ItemTestIds.PROJECT_CRANBERRY).is_empty()
			and events.count == 0, "拒绝事务保留完整库存/耐久/原内容且不通知")
	elif destroys:
		var nodes := _world_items_under(_host, ItemTestIds.PROJECT_CRANBERRY)
		_check(gear.consumed and not _player.inventory.contains_instance(gear) and nodes.size() == 1
			and nodes[0].instance == child and child.number == 2 and events.complete and events.count == 1, "成功先物化原内容整两份再发一次成本通知")
	else:
		_check(not gear.consumed and gear.slots[0] == child and child.number == 2 and gear.durability == (1.0 if payment == "wear_kept" else 0.0)
			and _world_items_under(_host, ItemTestIds.PROJECT_CRANBERRY).is_empty() and events.complete and events.count == 1, "不销毁成本无需落点，严格超支恰零保留内容并通知一次")

func _case_environment_entry_lifetime(kind: String, removal: String) -> void:
	var service := _refill_service(_host, [_player])
	var ancestor := _parent_fixture(_host)
	var parent := _parent_fixture(ancestor)
	var target: Node
	var context: Node = parent
	match kind:
		"berry": target = _berry(0, true, parent)
		"pump": target = _pump(123.0)
		"crop":
			target = _crop(0)
			target.progress = 520.0
			target.rng.seed = 3
		"ripple": target = _fish_nest(false)
		"pond", "pond_initialize":
			target = FishNestSlot.new()
			parent.add_child(target)
			target.rng = RandomNumberGenerator.new()
			target.rng.seed = 1730
			if kind == "pond":
				target._initialize()
				target.nest.present = false
				target._outside = true
				_player.position = Vector2(480, 480)
		"refresh", "refresh_lookup":
			target = EnvironmentRefresh.for_context(parent)
		"coast", "coast_lookup":
			_coastal_ground(_host)
			target = CoastalFishing.for_context(_host)
			_player.position = Vector2(100, 800)
	if target.get_parent() != parent and kind not in ["refresh_lookup", "coast_lookup"]:
		target.reparent(parent)
	target.set_physics_process(false)
	var random := RandomNumberGenerator.new()
	random.seed = 730413
	var oracle := RandomNumberGenerator.new()
	oracle.seed = 730413
	var before := {}
	match kind:
		"berry": before = {"full": target.has_berries, "rng": random.state}
		"pump": before = {"water": target.water, "rng": random.state}
		"crop": before = target.to_dict()
		"ripple": before = {"remaining": target._ripple_remaining, "age": target._ripple_age}
		"pond": before = target.to_dict()
		"pond_initialize": before = {"rng": target.rng.state}
		"refresh": before = {"cycles": service.metrics().cycles, "rng": target.rng.state}
		"coast": before = target.to_dict()
	var doomed := context if kind.ends_with("lookup") else target
	match removal:
		"self": doomed.queue_free()
		"parent": parent.queue_free()
		"ancestor": ancestor.queue_free()
	var invalid := removal != "none"
	match kind:
		"berry":
			target.refill(random)
			if invalid:
				_check({"full": target.has_berries, "rng": random.state} == before, "已删除祖先的莓丛直接refill不改状态或随机流")
			else:
				_check(target.has_berries == (oracle.randi_range(0, 1) == 1) and random.state == oracle.state, "正常莓丛直接refill按独立二态候选抽一次")
		"pump":
			target.refill(random)
			if invalid:
				_check({"water": target.water, "rng": random.state} == before, "已删除祖先的水泵直接refill不改水量或随机流")
			else:
				_check(target.water == PUMP_REFILL_VALUES[oracle.randi_range(0, 8)] and random.state == oracle.state, "正常泵按独立九水量候选抽一次")
		"crop":
			target.tick(20.0)
			_check(target.to_dict() == before if invalid else target.progress == 540.0, "作物本地时钟遇待删祖先不推进进度或枯萎骰")
		"ripple":
			target.tick(1.0)
			_check({"remaining": target._ripple_remaining, "age": target._ripple_age} == before if invalid else target._ripple_remaining == 2.0, "鱼影时钟在无效目标树冻结，正常对象推进钟")
		"pond":
			target.tick(2.5)
			_check(target.to_dict() == before if invalid else target.nest.present, "池塘重入入口在无效祖先下不重生或抽位置")
		"pond_initialize":
			var saved: Dictionary = target.to_dict()
			_check(saved.is_empty() and target.nest == null and target.rng.state == before.rng if invalid else target.nest != null,
				"保存查询不能在待删池塘树初始化鱼窝或推进随机流")
		"refresh":
			target.tick(1480.0)
			_check(service.metrics().cycles == before.cycles and target.rng.state == before.rng if invalid else service.metrics().cycles == 1,
				"刷新入口拒绝无效自身树，不能代理推进存活战利品服务")
		"coast":
			target.tick(20.0)
			_check(target.to_dict() == before if invalid else target.nests.size() == 1, "海岸入口拒绝自身待删祖先，保留窝/余量/随机流")
		"refresh_lookup": _check((EnvironmentRefresh.for_context(context) == null) == invalid, "刷新查询在失效context树拒绝复用或创建服务")
		"coast_lookup": _check((CoastalFishing.for_context(context) == null) == invalid, "海岸查询在失效context树拒绝复用或创建服务")

func _case_provider_entry(kind: String, condition: String) -> void:
	var item := _create(ItemTestIds.PROJECT_BASIC_FISHING_ROD if kind == "fish" else ItemTestIds.PROJECT_WATER_BOTTLE)
	if kind == "fish": item.durability = 37.0
	else: item.water_remaining = 25.0
	_player.inventory.store_item(item)
	var target: Node = _fish_nest(false) if kind == "fish" else _pump(100.0)
	await _wait_overlap()
	var provider: ItemActions.ActionProvider = _fishing_provider() if kind == "fish" else _player.inventory.item_actions._find_provider(&"water_fill")
	var arguments: Array = [&"invalid"] if condition == "arguments" else []
	if condition == "depleted": item.consumed = true
	if condition == "foreign":
		_player.inventory.replace_data(InventoryData.new())
		var other := load("res://character/player/player.tscn").instantiate() as Player
		_host.add_child(other)
		other.set_physics_process(false)
		other.status.process_mode = Node.PROCESS_MODE_DISABLED
		_check(other.inventory.store_item(item), "非法来源确实属于另一玩家库存")
	if condition == "locked": _player.locks.set_locked(self, ControlLocks.ITEMS, true)
	if condition == "actor_parent": _host.queue_free()
	var before := _player.inventory.data.to_dict()
	var random := (provider as FishingProvider).rng if kind == "fish" else null
	var stream: int = random.state if random != null else 0
	provider.execute(item, _player.inventory.item_actions, arguments)
	_check(not _player.status.action_runner.active and _player.inventory.data.to_dict() == before, "直接provider.execute复查参数/来源/权限/actor寿命，拒绝无副作用")
	if kind == "fish":
		_check((provider as FishingProvider).rng == random and (random == null or random.state == stream) and target.present,
			"非法钓鱼直接入口不创建随机流、不抽目标或消费窝")
	else: _check(target.water == 100.0, "非法灌装直接入口不扣泵水")

func _case_environment_sensor_access(kind: String, condition: String) -> void:
	var pump_action := kind in ["drink", "fill"]
	var target: Node2D = _pump(100.0) if pump_action else _fish_nest(kind == "coast")
	var item: Item
	if kind != "drink":
		item = _create(ItemTestIds.PROJECT_WATER_BOTTLE if kind == "fill" else ItemTestIds.PROJECT_BASIC_FISHING_ROD)
		if kind == "fill": item.water_remaining = 25.0
		else: item.durability = 37.0
		_player.inventory.store_item(item)
	_player.status.thirst = 40.0
	var random := RandomNumberGenerator.new()
	random.seed = 78013
	var stream := random.state
	var probe := _player.get_node("DetectionArea/ReachArea" if pump_action else "HeatProbe") as Area2D
	await _wait_overlap()
	_check(probe.overlaps_area(target.get_node("InteractionArea")) if pump_action else target.overlaps_area(probe), "正常物理重叠已成立再排删探针")
	if condition == "queued_before": probe.queue_free()
	var started: bool = target.drink(_player) if kind == "drink" else (target.fill(_player, item) if kind == "fill" else target.fish(_player, item, random))
	_check(started == (condition != "queued_before"), "环境公开入口拒绝玩家待删除的实际检测区域")
	if condition == "queued_after": probe.queue_free()
	_player.status.tick(2.0 if pump_action else 4.0)
	if condition == "none":
		_check(target.water == (75.0 if kind == "drink" else 62.5) if pump_action else not target.present, "正常检测区域保留完整环境完成对照")
	else:
		_check(not _player.status.action_runner.active and (target.water == 100.0 and target._user == null if pump_action else target.present and not target.in_use()), "探针失效完成保留环境资源且释放预留")
		_check(_player.status.thirst == 40.0 and (item == null or (item.water_remaining == 25.0 if kind == "fill" else item.durability == 37.0)), "失效探针不扣物品或改变营养")
		_check(random.state == stream and _quantity_under(_host, ItemTestIds.PROJECT_RUFFE) + _player.inventory.count_item(ItemTestIds.PROJECT_RUFFE) == 0
			and _quantity_under(_host, ItemTestIds.PROJECT_PERCH) + _player.inventory.count_item(ItemTestIds.PROJECT_PERCH) == 0
			and _quantity_under(_host, ItemTestIds.PROJECT_HERRING) + _player.inventory.count_item(ItemTestIds.PROJECT_HERRING) == 0
			and _quantity_under(_host, ItemTestIds.PROJECT_SALMON) + _player.inventory.count_item(ItemTestIds.PROJECT_SALMON) == 0, "失效探针零鱼种产物、完整捕获随机流不推进")

func _quantity_under(root: Node, project_item_id: int) -> int:
	var quantity := 0
	for node in root.get_children():
		if node is WorldItem and Item.is_live(node.instance) and node.get_item_id() == project_item_id:
			quantity += node.instance.number if node.instance is NumberItem else 1
		quantity += _quantity_under(node, project_item_id)
	return quantity

func _world_items_under(root: Node, project_item_id: int) -> Array[WorldItem]:
	var result: Array[WorldItem] = []
	for node in root.get_children():
		if node is WorldItem and Item.is_live(node.instance) and node.get_item_id() == project_item_id:
			result.append(node)
		result.append_array(_world_items_under(node, project_item_id))
	return result

func _case_plant_parent_lifetime(index: int, bound: bool, removal: String) -> void:
	if bound: _refill_service(_host, [_player])
	var ancestor := _parent_fixture(_host)
	var parent := _parent_fixture(ancestor)
	var plant := _plant_fixture(index, parent)
	var expected := _plant_expected(index)
	var events := {"harvested": 0, "messages": 0}
	plant.harvested.connect(func(_actor: Node, _id: int, _quantity: int): events.harvested += 1)
	_player.message_requested.connect(func(_message: String, _tone: StringName): events.messages += 1)
	await _wait_overlap()
	_check(plant.harvest(_player), "正常对象启动采集，随后才使祖先失效")
	match removal:
		"parent": parent.queue_free()
		"ancestor": ancestor.queue_free()
		"actor_parent": _host.queue_free()
	_player.status.tick(3.0)
	var success := removal == "none"
	_check(_player.inventory.count_item(expected[0]) + _quantity_under(_host, expected[0]) == (expected[1] if success else 0),
		"完整祖先失效不发库存或地面产物，正常对照完整发放")
	_check(events.harvested == (1 if success else 0) and events.messages == (1 if success else 0),
		"失效完成无成功消息或收获事件")
	_check(not plant._has_harvest() if success else plant._has_harvest(), "失效完成保留植株，正常完成才消耗")
	_check(plant._harvester == null, "所有完成路径释放预留")

func _world_scope_fixture(bound: bool, foreign: bool) -> Node2D:
	var actor_world := _parent_fixture(_host)
	var target_world := _parent_fixture(_host) if foreign else actor_world
	_player.reparent(actor_world)
	_player.item_drop_target.container = actor_world
	if bound:
		_refill_service(actor_world, [_player])
		if foreign: _refill_service(target_world, [])
	return target_world

func _case_environment_world_scope(kind: String, bound: bool, foreign: bool, restore: bool) -> void:
	var target_world := _world_scope_fixture(bound, foreign)
	_player.status.hunger = 40.0
	_player.status.thirst = 40.0
	var target: Node2D
	var item: Item
	var seconds := 2.0
	if kind in ["pump_drink", "water_fill"]:
		target = _pump(100.0)
		if kind == "water_fill":
			item = _create(ItemTestIds.PROJECT_WATER_BOTTLE)
			item.water_remaining = 25.0
	elif kind in ["pond", "coast"]:
		target = _fish_nest(kind == "coast")
		_fishing_provider()
		item = _create(ItemTestIds.PROJECT_BASIC_FISHING_ROD)
		item.durability = 37.0
		seconds = 4.0
	else:
		target = _parent_fixture(_host)
		var provider := _raw_food_provider()
		provider.fireplace_query = _fixture_fireplace.bind({"target": target, "active": true})
		item = _create(ItemTestIds.PROJECT_HERRING)
		seconds = 5.0
	if item != null: _check(_player.inventory.store_item(item), "本玩家成本在本世界库存")
	target.reparent(_player.get_parent() if restore else target_world)
	await _wait_overlap()
	if not restore:
		var query := WaterPump.find_for(_player) == target if kind in ["pump_drink", "water_fill"] else \
			(FishNest.overlapping(_player).has(target) if kind in ["pond", "coast"] else _raw_food_provider()._find_fireplace(_player) == target)
		_check(query == not foreign, "查询拒绝另一世界，包括双方均未绑定服务")
	var started := false
	match kind:
		"pump_drink": started = (target as WaterPump).drink(_player)
		"water_fill": started = (target as WaterPump).fill(_player, item)
		"pond", "coast": started = (target as FishNest).fish(_player, item, RandomNumberGenerator.new())
		"cook":
			_food_option(item, &"Cook").action.call()
			started = _player.status.action_runner.active
	_check(started == (restore or not foreign), "直接动作的世界归属与查询一致")
	if restore and started:
		var saved := _player.status.to_dict().action as Dictionary
		_player.status.cancel_action()
		target.reparent(target_world)
		await _wait_overlap()
		var callbacks := _player.inventory.item_actions.resolve_action(saved, func(_path: String): return target)
		_check(not callbacks.is_empty() == not foreign, "自定义resolver不能扩大环境目标世界范围")
		if not callbacks.is_empty(): _player.status.begin_action(seconds, callbacks.complete, callbacks.cancel, false, saved)
	_player.status.tick(seconds)
	if foreign:
		_check(_player.status.hunger == 40.0 and _player.status.thirst == 40.0, "异世界目标不结算营养")
		if target is WaterPump: _check(target.water == 100.0, "异世界水泵不扣水")
		if kind == "water_fill": _check(item.water_remaining == 25.0, "异世界灌装保留瓶水")
		if target is FishNest: _check(target.present and item.durability == 37.0, "异世界钓鱼保留窝和竿")
		if kind == "cook": _check(item.number == 1 and _player.inventory.count_item(ItemTestIds.PROJECT_SMALL_FISH_FILLET) == 0, "异世界烹饪保留原料且零产物")
	else:
		if target is WaterPump: _check(target.water == (62.5 if item != null else 75.0), "本世界水泵正常结算")
		if target is FishNest: _check(not target.present and item.durability == 12.0, "本世界钓鱼正常结算")
		if kind == "cook": _check(item.number == 0 and _player.inventory.count_item(ItemTestIds.PROJECT_SMALL_FISH_FILLET) == 1, "本世界烹饪完整产一份小鱼片")

func _case_plant_world_scope(index: int, bound: bool, foreign: bool) -> void:
	var world := _world_scope_fixture(bound, foreign)
	var plant := _plant_fixture(index, world)
	var expected := _plant_expected(index)
	await _wait_overlap()
	_check(plant.harvest(_player) == not foreign, "全部植物拒绝异世界采集，正常同世界可收")
	_player.status.tick(3.0)
	_check(_player.inventory.count_item(expected[0]) + _quantity_under(_host, expected[0]) == (0 if foreign else expected[1]), "采集世界隔离包含完整地面数量")

func _case_fish_visibility_world_scope(coast: bool, bound: bool, foreign: bool) -> void:
	var world := _world_scope_fixture(bound, foreign)
	var nest := _fish_nest(coast)
	nest.reparent(world)
	nest.tick(3.0)
	_check((nest.get_node("Ripple") as Sprite2D).visible == not foreign, "鱼影仅由本世界玩家触发")

func _case_pond_reentry_world_scope(bound: bool, foreign: bool) -> void:
	var world := _world_scope_fixture(bound, foreign)
	var slot := FishNestSlot.new()
	world.add_child(slot)
	slot.set_physics_process(false)
	slot._initialize()
	slot.nest.present = false
	_player.global_position = slot.to_global(slot.pond_center) + Vector2(2100, 0)
	slot.tick(1.0)
	_player.global_position = slot.to_global(slot.pond_center)
	slot.tick(1.0)
	_check(slot.nest.present == not foreign, "池塘重入只枚举本世界玩家")

func _case_craft_drop_lifetime(index: int, removal: String) -> void:
	var expected: Array = RECIPES[index]
	var first := _create(expected[0], expected[1])
	var second := _create(expected[2], expected[3])
	_player.inventory.put_to_inventory(first)
	_player.inventory.put_to_inventory(second)
	var ancestor := _parent_fixture(_host)
	var parent := _parent_fixture(ancestor)
	var container := _parent_fixture(parent)
	_player.item_drop_target.container = container
	var results: Array[bool] = []
	_player.inventory.item_actions.craft_finished.connect(func(_recipe: Recipe, success: bool): results.append(success))
	_option(first, second, expected[4]).action.call()
	match removal:
		"self": container.queue_free()
		"parent": parent.queue_free()
		"ancestor": ancestor.queue_free()
		"detached": parent.remove_child(container)
		"unbound": _player.item_drop_target.container = null
		"rebound": _player.item_drop_target.container = _host
		"foreign":
			var world := _parent_fixture(_host)
			_refill_service(world, [])
			_player.item_drop_target.container = world
	var success := removal in ["none", "rebound"]
	_check(_player.item_drop_target.can_drop_items() == success, "掉落查询与完整父链及世界归属一致")
	_player.status.tick(expected[5])
	_check(results == [success], "制作仅在活动掉落挂点可用时成功")
	_check((not Item.is_live(first) and not Item.is_live(second)) if success else (Item.is_live(first) and Item.is_live(second)), "失效落点零成本，成功完整扣除两成本")
	await get_tree().process_frame
	_check(_quantity_under(_host, expected[4]) == (1 if success else 0), "帧末后产物仍在，失效挂点没有暂存后销毁的产物")
	if removal == "detached": container.free()

func _case_food_notification_commit(index: int, cooking: bool, attack: bool) -> void:
	var expected: Array = RAW_FOODS[index]
	var item := _food_source(expected[0], "stored")
	if cooking: _fireplace_state(_raw_food_provider())
	_player.status.hunger = 40.0
	_player.status.thirst = 40.0
	_player.status.survival_rng.seed = _infection_seed(false)
	var observe_status := {"active": false, "notifications": 0}
	_player.status.values.changed.connect(func():
		if not observe_status.active or item.number != 0: return
		observe_status.notifications += 1
		_check(_player.status.hunger == 40.0 + expected[2] and _player.status.thirst == 40.0 + expected[3], "状态资源changed只发布完整营养")
		_check(not _player.inventory.replace_data(InventoryData.from_dict(_player.inventory.data.to_dict())), "状态资源通知同样处于完成提交门禁")
	)
	var snapshots: Array[Dictionary] = []
	item.changed.connect(func():
		var snapshot := {"inventory": _player.inventory.data.to_dict(), "status": _player.status.to_dict()}
		snapshots.append(snapshot)
		_check(item.number == 0 and snapshot.status.action.is_empty(), "成本通知看到成本耗尽且动作结束")
		if cooking:
			_check(_player.inventory.count_item(expected[1]) == 1, "烹饪成本通知前完整熟食已存在")
		else:
			_check(snapshot.status.values.hunger == 40.0 + expected[2] and snapshot.status.values.thirst == 40.0 + expected[3], "生食成本通知前营养已完整提交")
		if attack: _check(not _player.inventory.replace_data(InventoryData.from_dict(snapshot.inventory)), "完成通知期间拒绝整体替换库存")
	)
	_food_option(item, &"Cook" if cooking else &"Eat raw").action.call()
	observe_status.active = not cooking
	_player.status.tick(5.0 if cooking else 3.0)
	observe_status.active = false
	if not cooking: _check(observe_status.notifications == 1, "生食状态资源只发布一次完整变化")
	_check(not snapshots.is_empty(), "成本changed监听实际执行")
	if snapshots.is_empty(): return
	var saved: Dictionary = snapshots[0]
	_check(_player.inventory.replace_data(InventoryData.from_dict(saved.inventory)), "完成边界后可重建快照库存")
	_check(_player.status.from_dict(saved.status), "完成快照状态可以真实恢复")
	_check(_player.inventory.count_item(expected[0]) == 0 and not _player.status.action_runner.active, "恢复无原成本或待重放动作")
	if cooking: _check(_player.inventory.count_item(expected[1]) == 1, "恢复完整熟食收益")
	else: _check(_player.status.hunger == 40.0 + expected[2] and _player.status.thirst == 40.0 + expected[3], "恢复完整生食营养收益")

func _case_fish_notification_commit(project_item_id: int, rod_id: int, attack: bool) -> void:
	var coast := project_item_id in [ItemTestIds.PROJECT_HERRING, ItemTestIds.PROJECT_SALMON]
	var nest := _fish_nest(coast)
	nest.catch_table = nest.catch_table.duplicate() as FishCatchTable
	nest.catch_table.fail_chance = 0.0
	nest.catch_table.weights = PackedFloat32Array([0, 1] if project_item_id in [ItemTestIds.PROJECT_PERCH, ItemTestIds.PROJECT_SALMON] else [1, 0])
	var rod := _create(rod_id) as DurabilityItem
	rod.durability = 37.0
	_player.inventory.store_item(rod)
	var expected_durability := 12.0 if rod_id == ItemTestIds.PROJECT_BASIC_FISHING_ROD else 27.0
	var snapshots: Array[Dictionary] = []
	rod.changed.connect(func():
		var snapshot := {"inventory": _player.inventory.data.to_dict(), "status": _player.status.to_dict(), "nest": nest.to_dict()}
		snapshots.append(snapshot)
		_check(rod.durability == expected_durability and not snapshot.nest.present and snapshot.status.action.is_empty(), "鱼竿成本通知看到完整竿与窝成本")
		_check(_player.inventory.count_item(project_item_id) == 1 and _fish_total() == 1, "成本通知前捕获完整一条具名鱼")
		if attack: _check(not _player.inventory.replace_data(InventoryData.from_dict(snapshot.inventory)), "鱼竿成本通知期间拒绝替换库存")
	)
	await _wait_overlap()
	_check(nest.fish(_player, rod, RandomNumberGenerator.new()), "真实鱼窝重叠启动钓鱼")
	_player.status.tick(4.0)
	_check(not snapshots.is_empty(), "鱼竿changed监听实际执行")
	if snapshots.is_empty(): return
	var saved: Dictionary = snapshots[0]
	_check(_player.inventory.replace_data(InventoryData.from_dict(saved.inventory)) and _player.status.from_dict(saved.status) and nest.from_dict(saved.nest), "真实重建全部完成快照")
	_check(_player.inventory.find_item(rod_id).durability == expected_durability and not nest.present and not _player.status.action_runner.active, "恢复完整钓鱼成本及已结束动作")
	_check(_player.inventory.count_item(project_item_id) == 1 and _fish_total() == 1, "恢复完整一条捕获鱼收益")

func _case_drop_fallback_lifetime(removal: String) -> void:
	var ancestor := _parent_fixture(_host)
	var parent := _parent_fixture(ancestor)
	_player.reparent(parent)
	var target := ItemDropTarget.new()
	target.player = _player
	_player.add_child(target)
	match removal:
		"parent": parent.queue_free()
		"ancestor": ancestor.queue_free()
		"detached": parent.remove_child(_player)
		"target": target.queue_free()
		"scene_root": _player.reparent(get_tree().root)
	var success := removal == "none"
	_check(target.can_drop_items() == success, "未注入目标的fallback也要求完整父链及明确世界")
	_check(_log.take_events().is_empty(), "掉落可用性查询无诊断副作用")
	var item := _create(ItemTestIds.PROJECT_RAG)
	_check(target.drop_items([item], Vector2.ZERO) == success, "实际掉落与查询相同，无有效世界则返回失败")
	var events := _log.take_events()
	_check(events.size() == (1 if success else 0), "正常fallback只在实际掉落发一次警告")
	_check(_quantity_under(_host, ItemTestIds.PROJECT_RAG) == (1 if success else 0), "fallback完整产物只进入存活玩家父节点")
	if removal in ["detached", "scene_root"]:
		if _player.get_parent() != null: _player.get_parent().remove_child(_player)
		_host.add_child(_player)

func _new_fixture() -> void:
	_host = Node2D.new()
	_host.name = "HarvestFixture"
	get_tree().root.add_child(_host)
	_player = load("res://character/player/player.tscn").instantiate() as Player
	_host.add_child(_player)
	_player.set_physics_process(false)
	_player.get_node("Camera2D").enabled = false
	_player.status.process_mode = Node.PROCESS_MODE_DISABLED
	_player.status.hunger_decrease_rate = 0.0
	_player.status.thirst_decrease_rate = 0.0
	_player.item_drop_target.container = _host
	_player.inventory.put_to_inventory(ItemCreator.create_item_from_id(ItemTestIds.PROJECT_MOUNTAIN_BACKPACK))

func _create(project_item_id: int, number := 1) -> Item:
	var item := ItemCreator.create_item_from_id(project_item_id)
	if item is NumberItem:
		item.number = number
	return item

func _identity_start(kind: String, item: Item, material: Item) -> void:
	var option: ItemActions.ItemAction
	match kind:
		"raw_food": option = _food_option(item, &"Eat raw")
		"craft": option = _option(material, item, ItemTestIds.PROJECT_CRAFTED_ARROW)
		"water_fill": option = _pump_option(item)
		"fishing": option = _fish_option(item)
	_check(option != null, "所选实例有预期动作")
	if option != null:
		option.action.call()

func _case_action_identity(kind: String, location: String, cancel: bool) -> void:
	_player.status.hunger = 40.0
	var project_item_id: int = {"raw_food": ItemTestIds.PROJECT_HERRING, "craft": ItemTestIds.PROJECT_ARMY_KNIFE,
		"water_fill": ItemTestIds.PROJECT_WATER_BOTTLE, "fishing": ItemTestIds.PROJECT_BASIC_FISHING_ROD}[kind]
	var first := _create(project_item_id)
	var selected := _create(project_item_id)
	for item in [first, selected]:
		if item is DurabilityItem: item.durability = 37.0
		if kind == "water_fill": item.water_remaining = 25.0
	var container := _player.inventory.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] as Gear
	var ground_ids: Array = []
	if location == "nested":
		var bag := _create(ItemTestIds.PROJECT_BAG) as Gear
		container.set_slot(0, bag)
		container = bag
	if location == "ground":
		for item in [first, selected]:
			var ground := WorldItem.create(item)
			_host.add_child(ground)
	elif location == "equipped":
		container.set_slot(0, first)
		_player.inventory.equipment_slots[PlayerInventory.EquipmentType.MELEE_WEAPON] = selected
		selected.emit_changed()
	else:
		container.set_slot(0, first)
		container.set_slot(1, selected)
	var material: Item
	if kind == "craft":
		material = _create(ItemTestIds.PROJECT_WOOD_STICKS, 4)
		_player.inventory.store_item(material)
	var pump: WaterPump
	var nest: FishNest
	if kind == "water_fill": pump = _pump(100.0)
	if kind == "fishing": nest = _fish_nest()
	await _wait_overlap()
	_identity_start(kind, first, material)
	var first_action: Dictionary = _player.status.to_dict().action
	_player.status.cancel_action()
	_identity_start(kind, selected, material)
	var selected_action: Dictionary = _player.status.to_dict().action
	_check(not first_action.is_empty() and not selected_action.is_empty() and first_action != selected_action,
		"同编号且数值相同的两个实例具有不同的动作来源记录")
	_player.status.tick(1.0)
	var status_record: Dictionary = JSON.parse_string(JSON.stringify(_player.status.to_dict(), "", true, true))
	var inventory_record := _player.inventory.data.to_dict()
	var service: Variant = _player.inventory.item_actions
	_check(service.has_method("resolve_action") and service.has_method("resolve_item_source"), "公开提供来源解析和回调重建入口")
	if not service.has_method("resolve_action"):
		return
	var source: Dictionary = status_record.action.sources["second" if kind == "craft" else "item"]
	_check(service.resolve_item_source(source) == selected, "JSON往返后定位所选实例而非同编号第一份")
	for ground in _host.get_children():
		if ground is WorldItem and ground.instance in [first, selected]:
			ground_ids.append([ground.get("persistent_id"), ground.instance.to_dict()])
	var target_name := String(pump.name) if pump != null else (String(nest.name) if nest != null else "")
	var saved_pump := pump.to_dict() if pump != null else {}
	var saved_nest := nest.to_dict() if nest != null else {}
	var saved_random := str(_fishing_provider().rng.state) if nest != null else ""
	_player.status.cancel_action()
	var old_player := _player
	old_player.free()
	for child in _host.get_children():
		if child is WorldItem or child is WaterPump or child is FishNest: child.free()
	_player = load("res://character/player/player.tscn").instantiate() as Player
	_host.add_child(_player)
	_player.set_physics_process(false)
	_player.get_node("Camera2D").enabled = false
	_player.status.process_mode = Node.PROCESS_MODE_DISABLED
	_player.status.hunger_decrease_rate = 0.0
	_player.status.thirst_decrease_rate = 0.0
	_player.item_drop_target.container = _host
	_check(_player.inventory.replace_data(InventoryData.from_dict(inventory_record)), "清空场景后重建库存数据")
	for ground_record in ground_ids:
		var ground := WorldItem.create(ItemCreator.from_dict(ground_record[1]))
		ground.set("persistent_id", ground_record[0])
		_host.add_child(ground)
	if kind == "water_fill":
		pump = load("res://environment/objects/waterpump.tscn").instantiate() as WaterPump
		pump.name = target_name
		pump.from_dict(saved_pump)
		_host.add_child(pump)
	if kind == "fishing":
		nest = load("res://environment/objects/fishing/fish_nest.tscn").instantiate() as FishNest
		nest.name = target_name
		nest.from_dict(saved_nest)
		_host.add_child(nest)
		nest.set_physics_process(false)
		_fishing_provider().rng.state = saved_random.to_int()
	await _wait_overlap()
	service = _player.inventory.item_actions
	var restored: Variant = service.resolve_item_source(source)
	var first_source: Dictionary = first_action.sources["second" if kind == "craft" else "item"]
	var restored_first: Item = service.resolve_item_source(first_source)
	_check(restored != null and restored != selected, "恢复实例是清场景后重建的对象")
	_check(restored_first != null and restored_first != restored, "清场景后仍能区分未选择的同编号实例")
	if restored == null:
		return
	var before := _player.inventory.data.to_dict()
	_check(_player.status.from_dict(status_record, service.resolve_action), "使用公开resolver恢复完整等待")
	_check(is_equal_approx(_player.status.item_use_remaining, {"raw_food": 2.0, "craft": 4.0, "water_fill": 1.0, "fishing": 3.0}[kind]),
		"续等保存的余量而非重新计完整等待")
	if cancel:
		_player.cancel_current_action()
		_player.status.tick(8.0)
		_check(_player.inventory.data.to_dict() == before and JSON.parse_string(JSON.stringify(restored.to_dict())) == source.item_state, "恢复后的取消不扣原料或工具")
		if pump != null: _check(pump.water == 100.0 and pump.available(), "取消释放水泵且水量保持")
		if nest != null: _check(nest.present and nest.available(), "取消释放鱼窝且保留鱼源")
	else:
		_player.status.tick(_player.status.item_use_remaining - 0.25)
		_check(JSON.parse_string(JSON.stringify(restored.to_dict())) == source.item_state, "恢复动作在完成边界之前零成本")
		_player.status.tick(0.25)
		match kind:
			"raw_food": _check(restored.number == 0 and _player.status.hunger == status_record.values.hunger + 20.0, "只食用所选鲱鱼并生效一次")
			"craft": _check(restored.durability == 25.0 and _player.inventory.count_item(ItemTestIds.PROJECT_CRAFTED_ARROW) == 4, "只磨损所选刀并产出四支箭")
			"water_fill": _check(restored.water_remaining == 100.0 and pump.water == 62.5, "只灌满所选水瓶并扣半量成本")
			"fishing": _check(restored.durability == 12.0 and not nest.present, "只磨损所选鱼竿并消耗一次鱼窝")
		var completed := _player.inventory.data.to_dict()
		_player.status.tick(8.0)
		_check(_player.inventory.data.to_dict() == completed, "恢复后的完成只结算一次")
	_check(restored_first != null and restored_first.to_dict() == first_source.item_state, "未选择的同编号实例数量水量耐久保持")

func _case_action_world_source(kind: String, scenario: String) -> void:
	var old_world := Node2D.new()
	var new_world := Node2D.new()
	_host.add_child(old_world)
	_host.add_child(new_world)
	_player.reparent(old_world)
	_player.item_drop_target.container = old_world
	var old_service := _refill_service(old_world, [_player]) if scenario != "unbound_world" else null
	var new_service := _refill_service(new_world, []) if scenario != "unbound_world" else null
	var project_item_id: int = {"raw_food": ItemTestIds.PROJECT_HERRING, "craft": ItemTestIds.PROJECT_ARMY_KNIFE,
		"water_fill": ItemTestIds.PROJECT_WATER_BOTTLE, "fishing": ItemTestIds.PROJECT_BASIC_FISHING_ROD}[kind]
	var item := _create(project_item_id)
	if item is DurabilityItem: item.durability = 37.0
	if kind == "water_fill": item.water_remaining = 25.0
	var branch := Node2D.new()
	old_world.add_child(branch)
	var ground := WorldItem.create(item)
	branch.add_child(ground)
	var material: Item
	if kind == "craft":
		material = _create(ItemTestIds.PROJECT_WOOD_STICKS, 4)
		_player.inventory.store_item(material)
	var pump := _pump(100.0) if kind == "water_fill" else null
	var nest := _fish_nest() if kind == "fishing" else null
	if pump != null: pump.reparent(old_world)
	if nest != null: nest.reparent(old_world)
	await _wait_overlap()
	_identity_start(kind, item, material)
	_check(_player.status.action_runner.active, "本世界地面来源正常开始等待")
	var service := _player.inventory.item_actions
	var runtime_source := service.capture_item_source(item)
	_player.status.tick(0.5)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_player.status.to_dict()))
	if not saved.has("action"): return
	var source: Dictionary = saved.action.sources["second" if kind == "craft" else "item"]
	if scenario != "actor_moved": _player.status.cancel_action()
	match scenario:
		"restore_foreign", "actor_moved", "unbound_world":
			_player.reparent(new_world)
			_player.item_drop_target.container = new_world
			if old_service != null: old_service.set_players([])
			if new_service != null: new_service.set_players([_player])
			if pump != null: pump.reparent(new_world)
			if nest != null: nest.reparent(new_world)
		"item_moved": branch.reparent(new_world)
		"foreign_duplicate":
			var duplicate := WorldItem.create(ItemCreator.from_dict(item.to_dict()))
			duplicate.persistent_id = ground.persistent_id
			new_world.add_child(duplicate)
		"detached": branch.remove_child(ground)
		"ancestor_queued": branch.queue_free()
	var before := item.to_dict()
	var inventory_before := _player.inventory.data.to_dict()
	var values_before: Dictionary = _player.status.to_dict().values
	if scenario == "actor_moved":
		await _wait_overlap()
		_player.status.tick(8.0)
		_check(item.to_dict() == before and _player.inventory.data.to_dict() == inventory_before,
			"运行期切换世界后不消费旧世界成本或产出")
		_check(_player.status.to_dict().values == values_before, "切换世界不应用旧等待的营养与感染")
		_player.status.cancel_action()
	var same_world := scenario == "foreign_duplicate"
	_check(service.is_item_source_current(item, runtime_source) == same_world,
		"来源验证拒绝异世界、离树及父链待销毁节点")
	_check(service.describe_item_source(item).is_empty() != same_world,
		"持久来源描述仅接受本世界有效地面节点")
	_check(service.resolve_item_source(source) == (item if same_world else null),
		"解析只在当前世界定位标识，异世界同标识不造成歧义")
	var target: Node = pump if pump != null else nest
	var resolver := service.resolve_action.bind(func(_path: String) -> Node: return target)
	_check(_player.status.from_dict(saved, resolver) == same_world, "完整等待按所属世界接受或原子拒绝恢复")
	if same_world: _player.cancel_current_action()
	_player.status.tick(8.0)
	_check(item.to_dict() == before and _player.inventory.data.to_dict() == inventory_before,
		"拒绝或取消恢复后原地面成本与库存保持")
	_check(_player.status.to_dict().values == values_before, "拒绝或取消恢复不应用状态效果")
	if pump != null: _check(pump.available() and pump.water == 100.0, "恢复拒绝不留下水泵预留或水量成本")
	if nest != null: _check(nest.available() and nest.present, "恢复拒绝不留下鱼窝预留或鱼源成本")
	if scenario == "detached": ground.free()

func _case_action_source_reject(kind: String, invalid: String) -> void:
	var project_item_id: int = {"raw_food": ItemTestIds.PROJECT_HERRING, "craft": ItemTestIds.PROJECT_ARMY_KNIFE,
		"water_fill": ItemTestIds.PROJECT_WATER_BOTTLE, "fishing": ItemTestIds.PROJECT_BASIC_FISHING_ROD}[kind]
	var item := _create(project_item_id)
	if item is DurabilityItem: item.durability = 37.0
	if kind == "water_fill": item.water_remaining = 25.0
	var container := _player.inventory.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] as Gear
	var ground: WorldItem
	if invalid == "ground_ambiguous":
		ground = WorldItem.create(item)
		_host.add_child(ground)
	else: container.set_slot(0, item)
	var material: Item
	if kind == "craft":
		material = _create(ItemTestIds.PROJECT_WOOD_STICKS, 4)
		container.set_slot(2, material)
	var pump := _pump(100.0) if kind == "water_fill" else null
	var nest := _fish_nest() if kind == "fishing" else null
	await _wait_overlap()
	_identity_start(kind, item, material)
	var status_record := _player.status.to_dict()
	_player.status.cancel_action()
	var service: Variant = _player.inventory.item_actions
	_check(service.has_method("resolve_action"), "公开提供恢复拒绝入口")
	if not service.has_method("resolve_action"): return
	match invalid:
		"missing": container.set_slot(0, null)
		"same_id_replacement":
			var replacement := _create(project_item_id)
			if replacement is DurabilityItem: replacement.durability = 36.0
			if replacement is NumberItem: replacement.number = 2
			container.set_slot(0, replacement)
		"ground_ambiguous":
			var duplicate := WorldItem.create(ItemCreator.from_dict(item.to_dict()))
			duplicate.set("persistent_id", ground.get("persistent_id"))
			_host.add_child(duplicate)
	var before := _player.inventory.data.to_dict()
	var status_before := _player.status.to_dict()
	_check(not _player.status.from_dict(status_record, service.resolve_action), "缺失、不同状态的同编号替代或歧义来源拒绝恢复")
	_check(_player.inventory.data.to_dict() == before and _player.status.to_dict() == status_before,
		"恢复失败不改变库存或玩家状态")
	if pump != null: _check(pump.available() and pump.water == 100.0, "失败不留下水泵预留")
	if nest != null: _check(nest.available() and nest.present, "失败不留下鱼窝预留")

func _case_restore_target_action(intent: String, cancel: bool) -> void:
	var item := _food_source(ItemTestIds.PROJECT_SALMON, "stored", 2)
	var provider := _raw_food_provider()
	var fireplace := _fireplace_state(provider) if intent == "cook" else {}
	var pump := _pump(100.0) if intent == "pump_drink" else null
	_player.status.thirst = 40.0
	await _wait_overlap()
	if intent == "cook": _food_option(item, &"Cook").action.call()
	else: pump.drink(_player)
	_player.status.tick(1.0)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_player.status.to_dict()))
	_player.status.cancel_action()
	var service: Variant = _player.inventory.item_actions
	_check(service.has_method("resolve_action"), "目标动作有公开恢复入口")
	if not service.has_method("resolve_action"): return
	_check(_player.status.from_dict(saved, service.resolve_action), "Cook与直接饮水共享回调重建入口")
	if cancel: _player.cancel_current_action()
	_player.status.tick(8.0)
	if intent == "cook":
		_check(item.number == (2 if cancel else 1) and _player.inventory.count_item(ItemTestIds.PROJECT_BIG_FISH_FILLET) == (0 if cancel else 1),
			"恢复Cook取消无成本，完成只产出一份大鱼片")
		_check(is_instance_valid(fireplace.target), "恢复期间篝火目标保持")
	else:
		_check(pump.water == (100.0 if cancel else 75.0) and _player.status.thirst == (40.0 if cancel else 65.0) and pump.available(),
			"恢复饮水正确续等和结算，取消释放水泵")

func _case_live_action_sources(kind: String) -> void:
	var project_item_id: int = {"raw_food": ItemTestIds.PROJECT_HERRING, "craft": ItemTestIds.PROJECT_ARMY_KNIFE,
		"water_fill": ItemTestIds.PROJECT_WATER_BOTTLE, "fishing": ItemTestIds.PROJECT_BASIC_FISHING_ROD}[kind]
	var item := _create(project_item_id)
	if item is DurabilityItem: item.durability = 37.0
	if kind == "water_fill": item.water_remaining = 25.0
	var container := _player.inventory.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] as Gear
	container.set_slot(0, item)
	var material: Item
	if kind == "craft":
		material = _create(ItemTestIds.PROJECT_WOOD_STICKS, 4)
		container.set_slot(3, material)
	if kind == "water_fill": _pump(100.0)
	if kind == "fishing": _fish_nest()
	await _wait_overlap()
	_identity_start(kind, item, material)
	var service: Variant = _player.inventory.item_actions
	_check(service.has_method("pending_action_sources"), "公开提供活动动作当前来源查询")
	if not service.has_method("pending_action_sources"): return
	var initial: Dictionary = service.pending_action_sources()
	container.set_slot(0, null)
	container.set_slot(2, item)
	if material != null:
		container.set_slot(3, null)
		container.set_slot(4, material)
	var current: Dictionary = service.pending_action_sources()
	var role := "second" if kind == "craft" else "item"
	_check(initial[role].slots == [0] and current[role].slots == [2], "活动中原实例换槽后的保存查询返回当前路径")
	_check(service.resolve_item_source(current[role]) == item, "当前来源仍定位原实例")
	if material != null:
		_check(current.first.slots == [4] and service.resolve_item_source(current.first) == material, "两份制作成本分别跟踪当前路径")
	var saved := _player.status.to_dict()
	saved.action.sources = current
	_player.status.cancel_action()
	_check(service.pending_action_sources().is_empty(), "取消后清空待动作引用")
	_check(_player.status.from_dict(saved, service.resolve_action), "聚合方刷新来源描述后能够续等同一原料")
	_player.status.tick(8.0)
	_check(service.pending_action_sources().is_empty(), "完成后清空待动作引用")
	match kind:
		"raw_food": _check(item.number == 0, "换槽后仍只食用原实例")
		"craft": _check(item.durability == 25.0 and material.number == 0, "两份原成本换槽后一次完整结算")
		"water_fill": _check(item.water_remaining == 100.0, "换槽后灌满原水瓶")
		"fishing": _check(item.durability == 12.0, "换槽后只磨损原鱼竿")

func _option(first: Item, second: Item, result_id: int) -> ItemActions.ItemAction:
	var name := "Craft " + ItemCreator.get_resource(result_id).item_name
	for option in _player.inventory.item_actions.create_crafting_options(first, second):
		if option.name == name:
			return option
	_check(false, "没有预期制作选项：" + name)
	return null

func _ground_items(project_item_id: int) -> Array[WorldItem]:
	var result: Array[WorldItem] = []
	for node in _host.get_children():
		if node is WorldItem and not node.is_queued_for_deletion() and node.get_item_id() == project_item_id:
			result.append(node)
	return result

func _case_recipe(index: int) -> void:
	var expected: Array = RECIPES[index]
	var first := _create(expected[0], expected[1])
	var second := _create(expected[2], expected[3])
	if second is DurabilityItem:
		second.durability = 37.0
	_player.inventory.put_to_inventory(first)
	_player.inventory.put_to_inventory(second)
	var before := _player.inventory.data.to_dict()
	var option := _option(first, second, expected[4])
	if option == null:
		return
	option.action.call()
	_check(_player.status.item_use_remaining == expected[5], "完整等待符合独立秒数")
	_player.status.tick(1.0)
	_check(_player.inventory.data.to_dict() == before, "等待期间原料与耐久保持")
	_player.status.cancel_action()
	_player.status.tick(expected[5])
	_check(_player.inventory.data.to_dict() == before and _ground_items(expected[4]).is_empty(), "取消不扣原料或工具，不产出")
	option.action.call()
	_player.take_damage(DamageInfo.new(1.0, DamageInfo.Source.ACID))
	_check(not _player.status.can_use_item(), "受击后制作继续等待")
	_player.status.tick(expected[5] - 0.25)
	_check(_player.inventory.data.to_dict() == before, "最后四分之一秒之前也不扣成本")
	_player.status.tick(0.25)
	var ground := _ground_items(expected[4])
	var quantity := 4 if index in [5, 6, 7] else 1
	if expected[6]:
		_check(ground.size() == 1 and _player.inventory.count_item(expected[4]) == 0, "指定产物落在脚下，不自动入库")
		if ground.size() == 1:
			_check(ground[0].global_position == _player.global_position, "落点是玩家实际全局坐标")
			if index == 9:
				_check(ground[0].instance.durability == 100.0, "基础鱼竿为满耐久")
	else:
		_check(ground.is_empty() and _player.inventory.count_item(expected[4]) == quantity, "箭与套件存入库存")
	if index in [5, 6, 7]:
		_check(second.durability == 25.0 and _player.inventory.find_item(expected[2]) == second, "四箭只扣十二耐久且保留同一刀")
	option.action.call()
	_player.status.tick(expected[5])
	_check(_ground_items(expected[4]).size() == ground.size() and _player.inventory.count_item(expected[4]) == (0 if expected[6] else quantity), "旧选项不重复产出")

func _case_craft_transaction(index: int, attack: String) -> void:
	var expected: Array = RECIPES[index]
	var first := _create(expected[0], expected[1])
	var second := _create(expected[2], expected[3])
	if second is DurabilityItem:
		second.durability = 37.0
	var contents: Item
	if second is Gear:
		contents = _create(ItemTestIds.PROJECT_RAG, 3)
		second.set_slot(0, contents)
	var source: WorldItem
	if second is Gear:
		_player.inventory.put_to_inventory(second)
		if attack == "free_source":
			source = WorldItem.create(first)
			_host.add_child(source)
		else:
			_player.inventory.store_item(first)
	elif attack == "free_source":
		_player.inventory.store_item(first)
		source = WorldItem.create(second)
		_host.add_child(source)
	else:
		_player.inventory.store_item(first)
		_player.inventory.store_item(second)
	var option := _option(first, second, expected[4])
	if option == null:
		return
	var results: Array[bool] = []
	_player.inventory.item_actions.craft_finished.connect(func(_recipe: Recipe, success: bool): results.append(success))
	option.action.call()
	_player.cancel_current_action()
	_check(results.is_empty() and Item.is_live(first) and Item.is_live(second), "取消没有完成结果或成本")
	option.action.call()
	var events := {"observed": 0, "attacked": false}
	var quantity := 4 if index in [5, 6, 7] else 1
	var observe := func():
		events.observed += 1
		_check(not Item.is_live(first), "首份成本通知前原料已经完整扣除")
		_check(second.durability == 25.0 if second is DurabilityItem and not second is Gear else not Item.is_live(second),
			"首份成本通知前另一材料或工具已经完整提交")
		var drops := _ground_items(expected[4])
		var stored := _player.inventory.count_item(expected[4])
		_check((drops.size() == 1 and stored == 0) if expected[6] else (drops.is_empty() and stored == quantity),
			"成本和槽位通知看到完整产物及指定落点")
		if contents != null:
			var spilled := _ground_items(ItemTestIds.PROJECT_RAG)
			_check(spilled.size() == 1 and spilled[0].instance == contents and contents.number == 3,
				"升级包的原内容与完整数量在通知前已落地")
		_check(not _player.inventory.consume_item(second) and not _player.inventory.store_item(_create(ItemTestIds.PROJECT_HERRING)),
			"通知重入不能执行另一库存命令")
	var attack_once := func():
		observe.call()
		if events.attacked:
			return
		events.attacked = true
		match attack:
			"deplete":
				if second is NumberItem:
					second.number = 0
				elif not Item.is_live(first) and _player.inventory.count_item(expected[4]) == 0 and _ground_items(expected[4]).is_empty():
					second.consumed = true
			"free_source":
				if is_instance_valid(source):
					source.free()
			"replace_data":
				_check(not _player.inventory.replace_data(InventoryData.from_dict(_player.inventory.data.to_dict())),
					"发布通知期间整体替换库存被拒绝")
	first.changed.connect(attack_once if attack == "deplete" else observe)
	first.taken.connect(attack_once if attack == "free_source" else observe)
	_player.inventory.slot_item_changed.connect(func(_type: int, _item: Item):
		(attack_once if attack == "replace_data" else observe).call())
	_player.inventory.item_dropped.connect(func(_item: Item, _position: Vector2): observe.call())
	_player.status.tick(expected[5])
	_check(events.observed > 0 and events.attacked, "通知重入夹具实际执行")
	_check(results == [true], "成功完成只发布一次结果")
	var equipped := _player.inventory.equipment_slots[PlayerInventory.EquipmentType.BACKPACK]
	_check(equipped == null if second is Gear else equipped.get_item_id() == ItemTestIds.PROJECT_MOUNTAIN_BACKPACK,
		"升级只消耗原装备，产物不自动替换其它装备")

func _case_unavailable(kind: String) -> void:
	var sticks := _create(ItemTestIds.PROJECT_WOOD_STICKS, 4) as NumberItem
	var knife := _create(ItemTestIds.PROJECT_ARMY_KNIFE) as DurabilityItem
	knife.durability = 37.0
	_player.inventory.store_item(sticks)
	var ground: WorldItem
	if kind in ["source_freed", "source_rebound", "source_reparented"]:
		ground = WorldItem.create(knife)
		_host.add_child(ground)
	else:
		_player.inventory.store_item(knife)
	if kind == "equipped_broken":
		_check(InventoryTestInput.equip(_player.inventory, knife), "开始前装备可用工具")
	var option := _option(sticks, knife, ItemTestIds.PROJECT_CRAFTED_ARROW)
	if option == null:
		return
	var results: Array[bool] = []
	_player.inventory.item_actions.craft_finished.connect(func(_recipe: Recipe, success: bool): results.append(success))
	option.action.call()
	var lock_source := RefCounted.new()
	match kind:
		"data_replaced":
			_check(_player.inventory.replace_data(InventoryData.from_dict(_player.inventory.data.to_dict())), "等待中整体恢复可提交")
		"source_freed": ground.free()
		"source_rebound": ground.instance = _create(ItemTestIds.PROJECT_ARMY_KNIFE)
		"source_reparented":
			var other := Node2D.new()
			_host.add_child(other)
			ground.reparent(other)
		"source_transferred":
			_player.inventory.drop_to_world(knife)
			var other := load("res://character/player/player.tscn").instantiate() as Player
			_host.add_child(other)
			other.set_physics_process(false)
			other.status.process_mode = Node.PROCESS_MODE_DISABLED
			_check(other.inventory.store_item(knife), "另一库存接收工具")
		"stack_changed": sticks.number = 3
		"equipped_broken":
			knife.durability = 0.0
		"external_lock": _player.locks.set_locked(lock_source, ControlLocks.ITEMS, true)
	var before := _player.inventory.data.to_dict()
	var durability := knife.durability
	var amount := sticks.number
	_player.status.tick(5.0)
	_check(results == [false], "失效完成只发布一次失败结果")
	_check(_player.inventory.data.to_dict() == before and sticks.number == amount and knife.durability == durability, "完成时拒绝失效来源，不扣其它成本")
	_check(_player.inventory.count_item(ItemTestIds.PROJECT_CRAFTED_ARROW) == 0 and _ground_items(ItemTestIds.PROJECT_CRAFTED_ARROW).is_empty(), "失效动作没有产物")
	if kind == "external_lock":
		_check(not _player.locks.allows(ControlLocks.ITEMS), "动作结束保留其它来源的锁")

func _case_knife_cancel(project_item_id: int, location: String, durability: float) -> void:
	var sticks := _create(ItemTestIds.PROJECT_WOOD_STICKS, 4) as NumberItem
	var knife := _create(project_item_id) as DurabilityItem
	knife.durability = durability
	_player.inventory.store_item(sticks)
	_player.inventory.store_item(knife)
	if location == "ground":
		_player.inventory.drop_to_world(knife)
	elif location == "equipped":
		InventoryTestInput.equip(_player.inventory, knife)
	var options := _player.inventory.item_actions.create_crafting_options(sticks, knife)
	var allowed := location != "equipped" or durability > 0.0
	_check(options.size() == (1 if allowed else 0), "只有已装备断刀拒绝启动")
	var before := _player.inventory.data.to_dict()
	if not options.is_empty():
		options[0].action.call()
		_player.status.tick(2.0)
		_player.status.cancel_action()
		_player.status.tick(5.0)
	_check(_player.inventory.data.to_dict() == before and sticks.number == 4 and knife.durability == durability and Item.is_live(knife), "取消保留原料、刀耐久与寿命")
	_check(_player.inventory.count_item(ItemTestIds.PROJECT_CRAFTED_ARROW) == 0, "取消不产箭")

func _start_action(counters: Dictionary, seconds := 4.0) -> bool:
	return _player.status.begin_action(seconds, func(): counters.completed += 1,
		func(): counters.canceled += 1, false,
		{"kind": "gather", "duration": seconds, "cancellable": true})

func _action_key(action: StringName = &"ui_cancel", pressed := true) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	get_viewport().push_input(event)

func _current_pose() -> StringName:
	(_player.get_node("AnimationTree") as AnimationTree).advance(0.0)
	return _player.animator.playback.get_current_node()

func _case_action_progress() -> void:
	var counters := {"completed": 0, "canceled": 0}
	var bar := _player.action_progress
	_check(not bar.visible and _start_action(counters), "空闲隐藏，启动使用唯一状态时钟")
	_check(bar.visible and bar.duration == 4.0 and bar.value == 0.0, "开始时读取完整四秒")
	bar._process(100.0)
	_check(bar.value == 0.0 and _player.status.item_use_remaining == 4.0, "界面帧不推进动作")
	_player.status.tick(1.25)
	bar._process(0.0)
	_check(is_equal_approx(bar.value, 0.3125), "进度严格由状态剩余时间计算")
	_player.animator.show_pose(PlayerState.RUN, PlayerInventory.EquipmentType.MAIN_WEAPON, Vector2.LEFT, true)
	_player.animator.play_action(PlayerState.IDLE)
	await get_tree().process_frame
	_check(_current_pose() == &"Work", "移动与空闲姿态不会覆盖工作动画")
	_player.take_damage(DamageInfo.new(1.0, DamageInfo.Source.ACID))
	_check(bar.visible and _player.status.action_runner.active, "受击不隐藏或中断采集等待")
	_player.status.tick(2.75)
	_check(counters.completed == 1 and counters.canceled == 0 and not bar.visible, "仅到期完成并隐藏")
	var cancel_on_lock := func():
		if _player.status.action_runner.active:
			_player.status.cancel_action()
	_player.control_permission_changed.connect(cancel_on_lock)
	_start_action(counters)
	_player.control_permission_changed.disconnect(cancel_on_lock)
	await get_tree().process_frame
	_check(counters.canceled == 1 and not bar.visible and _current_pose() == &"Idle", "锁通知中的同步取消不留下过时工作姿态")

func _case_action_cancel() -> void:
	var counters := {"completed": 0, "canceled": 0}
	_start_action(counters)
	_check(not _player.locks.allows(ControlLocks.ALL) and _player.can_cancel_action(), "状态全锁仍允许取消")
	_action_key(&"ui_cancel", false)
	_action_key(&"reload")
	_check(counters.canceled == 0 and _player.status.action_runner.active, "释放或其它按键不取消")
	var source := RefCounted.new()
	_player.locks.set_locked(source, ControlLocks.COMBAT | ControlLocks.ITEMS, true)
	_action_key()
	_check(get_viewport().is_input_handled() and counters.canceled == 1 and counters.completed == 0, "取消输入路由执行且消费事件")
	_check(not _player.status.action_runner.active and not _player.action_progress.visible, "取消清理时钟与进度")
	_check(_player.locks.allows(ControlLocks.MOVE | ControlLocks.INTERACT) and not _player.locks.allows(ControlLocks.COMBAT | ControlLocks.ITEMS), "只释放动作自己的锁")
	_player.status.tick(10.0)
	_action_key()
	_check(counters.completed == 0 and counters.canceled == 1, "取消回调一次，无晚完成")
	_player.locks.remove_lock(source)
	_start_action(counters)
	_player.set_input_enabled(false)
	_action_key()
	_check(_player.status.action_runner.active, "外部禁用输入时取消键不执行")
	_player.set_input_enabled(true)
	_action_key()
	_check(counters.canceled == 2 and _player.locks.allows(ControlLocks.ALL), "恢复输入后可正常取消解锁")

func _case_action_restore() -> void:
	var counters := {"completed": 0, "canceled": 0}
	_start_action(counters)
	_player.status.tick(1.0)
	var saved := _player.status.to_dict()
	var resolver := func(_action: Dictionary) -> Dictionary:
		return {"complete": func(): counters.completed += 1, "cancel": func(): counters.canceled += 1}
	_check(_player.status.from_dict(saved, resolver), "恢复通用动作成功")
	_check(_player.action_progress.duration == 4.0 and is_equal_approx(_player.action_progress.value, 0.25), "恢复保留完整时长与已完成比例")
	var late_bar := load("res://gui/action_progress.tscn").instantiate() as ActionProgress
	late_bar.status = _player.status
	_player.add_child(late_bar)
	_check(late_bar.visible and late_bar.value == _player.action_progress.value, "迟到界面立即同步进行中的动作")
	late_bar.free()
	_action_key()
	_player.status.tick(4.0)
	_check(counters.canceled == 2 and counters.completed == 0, "旧恢复清理与新取消各一次，没有晚完成")
	_check(not _player.action_progress.visible and _player.locks.allows(ControlLocks.ALL), "恢复后的动作取消正常隐藏解锁")

func _case_action_local() -> void:
	var counters := {"completed": 0, "canceled": 0}
	var other := load("res://character/player/player.tscn").instantiate() as Player
	_host.add_child(other)
	other.set_physics_process(false)
	other.status.process_mode = Node.PROCESS_MODE_DISABLED
	other.get_node("Camera2D").enabled = false
	_start_action(counters)
	_check(not other.action_progress.visible and other.locks.allows(ControlLocks.ALL), "另一玩家的进度和权限独立")
	_player.take_damage(DamageInfo.new(500.0, DamageInfo.Source.ACID))
	await get_tree().process_frame
	_check(counters.canceled == 1 and not _player.action_progress.visible and not _player.can_cancel_action(), "死亡取消并隐藏工作进度")
	_check(_current_pose() == &"dead", "死亡动画不会被工作姿态覆盖")
	_check(other.status.health > 0.0 and not other.action_progress.visible, "死亡不会影响其它玩家")
	_player.status.tick(10.0)
	_check(counters.completed == 0, "死亡没有晚完成")

func _case_action_complete() -> void:
	var rope := _create(ItemTestIds.PROJECT_ROPE)
	var sack := _create(ItemTestIds.PROJECT_BURLAP_SACK)
	_player.inventory.store_item(rope)
	_player.inventory.store_item(sack)
	var option := _option(rope, sack, ItemTestIds.PROJECT_BAG)
	if option == null:
		return
	option.action.call()
	_player._physics_process(0.0)
	await get_tree().process_frame
	_check(_player.action_progress.visible and _current_pose() == &"Work", "真实制作与物理状态切换保留工作姿态")
	_player.status.tick(5.0)
	await get_tree().process_frame
	_check(_ground_items(ItemTestIds.PROJECT_BAG).size() == 1 and _player.locks.allows(ControlLocks.ALL), "真实制作仅到期扣成本并正常解锁")
	_check(not _player.action_progress.visible and _current_pose() == &"Idle", "完成恢复空闲姿态与隐藏进度")

func _item_action_resource(intent: PlayerStatus.ItemUseKind) -> NumberItemResource:
	var project_item_id := ItemTestIds.PROJECT_WATER_BOTTLE if intent == PlayerStatus.ItemUseKind.CONSUME else ItemTestIds.PROJECT_BANDAGE
	return ItemCreator.get_resource(project_item_id) as NumberItemResource

func _case_item_cancel(intent: PlayerStatus.ItemUseKind) -> void:
	var resource := _item_action_resource(intent)
	var seconds := 2.0 if intent == PlayerStatus.ItemUseKind.CONSUME else 3.0
	if intent == PlayerStatus.ItemUseKind.BANDAGE:
		_player.status.start_bleeding()
	_check(_player.status.begin_item_use(resource, intent), "开始既有消费或包扎")
	_check(_player.action_progress.visible and _player.action_progress.duration == seconds, "消费与包扎从资源获取完整时长")
	_action_key()
	_check(_player.status.action_runner.active and not _player.can_cancel_action(), "消费与包扎不可按键取消")
	_player.status.tick(seconds)
	_check(not _player.action_progress.visible and _player.locks.allows(ControlLocks.ALL), "消费与包扎正常到期隐藏解锁")

func _case_item_restore(intent: PlayerStatus.ItemUseKind) -> void:
	var resource := _item_action_resource(intent)
	var seconds := 2.0 if intent == PlayerStatus.ItemUseKind.CONSUME else 3.0
	if intent == PlayerStatus.ItemUseKind.BANDAGE:
		_player.status.start_bleeding()
	_check(_player.status.begin_item_use(resource, intent), "开始用于恢复的既有消费或包扎")
	_player.status.tick(0.5)
	_check(_player.status.from_dict(_player.status.to_dict()), "按本项目物品类型恢复消费与包扎")
	_check(_player.action_progress.duration == seconds and is_equal_approx(_player.action_progress.value, 0.5 / seconds), "恢复不把剩余时间当完整时间")
	_action_key()
	_check(_player.status.action_runner.active, "恢复后的消费与包扎仍不可按键取消")
	_player.status.tick(seconds - 0.5)
	_check(not _player.action_progress.visible, "恢复后按余量准时隐藏")

func _case_action_inventory(kind: String) -> void:
	var ammo := _create(ItemTestIds.PROJECT_545_AMMO, 10)
	var water := _create(ItemTestIds.PROJECT_WATER_BOTTLE)
	_player.inventory.store_item(ammo)
	_player.inventory.store_item(water)
	var ui := load("res://gui/inventory_ui.tscn").instantiate() as InventoryUI
	_host.add_child(ui)
	ui.setup(_player)
	ui.visible = true
	var source: InventoryCard
	for gear_ui in [ui.player_slot, ui.backpack_card]:
		for card in gear_ui.item_uis:
			if card.item == ammo:
				source = card
	_check(source != null, "找到明确绑定弹药的槽")
	if source == null:
		return
	var saved := ui.item_actions.create_options(water)
	var menu: ItemUIMenu = ui.get(&"item_menu")
	menu.set_active(source, &"Item", saved)
	var drag := source.make_drag_data()
	var dialog := ui.get_node("SplitItemDialog") as SplitItemDialog
	if kind == "split_dialog":
		ui.show_spin_box(ammo)
		_check(dialog.visible, "开始前已打开拆分")
	if kind == "active_drag":
		source.force_drag(drag, Control.new())
		_check(get_viewport().gui_get_drag_data() == drag, "开始前真实活动拖放")
	var before := _player.inventory.data.to_dict()
	var counters := {"completed": 0, "canceled": 0}
	_start_action(counters)
	_check(not menu.visible and not dialog.visible and dialog.item == null and get_viewport().gui_get_drag_data() == null, "同步关闭旧菜单拆分并取消活动拖动")
	_check(ui.item_actions.create_options(water).is_empty() and not source.can_drag_item(), "动作中菜单查询和新拖动被权限拒绝")
	for option in saved:
		option.action.call()
	dialog.confirmed.emit(3)
	ui._drop_data(Vector2.ZERO, drag)
	_check(_player.inventory.data.to_dict() == before, "保存菜单、确认拆分与旧载荷都不变库存")
	_action_key()
	_check(counters.canceled == 1 and not ui.item_actions.create_options(water).is_empty() and source.can_drag_item(), "取消后查询与拖放正常解锁")
	_check(_player.inventory.data.to_dict() == before and water is NumberItem and water.water_remaining == 100.0, "取消期间没有隐式消费")

func _describe(project_item_id: int) -> String:
	return "本项目物品 id %d（%s）" % [project_item_id, ItemCreator.get_resource(project_item_id).item_name]

func _check(condition: bool, message: String) -> void:
	if not condition:
		_case_failed = true
		print("FAIL case=%s %s" % [_case_name, message])

func _berry(index: int, empty := false, parent: Node = null) -> BerryBush:
	var plant := load("res://environment/objects/berry_bush_%s%s.tscn" % [BERRIES[index][0], "_empty" if empty else ""]).instantiate() as BerryBush
	(parent if parent != null else _host).add_child(plant)
	return plant

func _fill_inventory() -> void:
	for slot in range(100):
		if not _player.inventory.store_item(_create(ItemTestIds.PROJECT_ARMY_KNIFE)):
			return
	_check(false, "库存夹具未能填满")

func _case_berry_harvest(index: int, perk: String, full_inventory: bool) -> void:
	if perk != "none":
		_player.progression.grant_perk(StringName(perk))
	if full_inventory:
		_fill_inventory()
	var plant := _berry(index)
	var area := plant.get_node("InteractionArea") as HarvestInteraction
	var sprite := plant.get_node("Sprite") as Sprite2D
	var events := {"count": 0}
	plant.harvested.connect(func(_actor: Node, _project_id: int, _quantity: int): events.count += 1)
	_check(sprite.texture.region == BERRIES[index][2] and not sprite.centered, "初始有果Atlas和原Sprite原点保留")
	var sprite_offset := Vector2(-15, -27) if index == 2 else Vector2(-14, -27)
	_check(sprite.offset == sprite_offset, "用户调整的Sprite偏移保留")
	await _wait_overlap()
	area.interact(_player)
	_check(_player.status.item_use_remaining == 3.0 and plant.has_berries and not area.can_interact(), "等待三秒且预留资源，完成前仍有果，不可重入")
	_player.status.tick(1.0)
	_player.cancel_current_action()
	_check(plant.has_berries and area.can_interact() and events.count == 0, "按键取消释放预留，无成本和物品")
	await _wait_overlap()
	area.interact(_player)
	_player.take_damage(DamageInfo.new(1.0, DamageInfo.Source.ACID))
	_player.status.tick(2.75)
	_check(plant.has_berries and _player.inventory.count_item(BERRIES[index][1]) == 0 and _ground_items(BERRIES[index][1]).is_empty(), "受击不中断，最后四分之一秒前不发浆果")
	_player.status.tick(0.25)
	var quantity := 2 if perk == "agronom" else 1
	_check(not plant.has_berries and not area.can_interact() and sprite.texture.region == BERRIES[index][3], "完成变为同色无果Atlas")
	if full_inventory:
		var drops := _ground_items(BERRIES[index][1])
		_check(drops.size() == 1 and drops[0].instance.number == quantity and drops[0].global_position == _player.global_position, "满库存整份产物落脚下，农夫不加收获量")
	else:
		_check(_player.inventory.count_item(BERRIES[index][1]) == quantity and _ground_items(BERRIES[index][1]).is_empty(), "产出对应本项目浆果，只有农艺翻倍")
	await _wait_overlap()
	area.interact(_player)
	_player.status.tick(3.0)
	_check(events.count == 1 and not _player.status.action_runner.active, "空丛不能重复收获")
	var saved := plant.to_dict()
	plant.has_berries = true
	_check(plant.from_dict(saved) and not plant.has_berries, "二态持久记录可恢复")
	_check(not plant.from_dict({"has_berries": 1}) and not plant.has_berries, "坏记录拒绝且不改变状态")

func _case_berry_empty(index: int) -> void:
	var plant := _berry(index, true)
	var area := plant.get_node("InteractionArea") as HarvestInteraction
	_check(not plant.has_berries and not area.can_interact(), "无果变体不可采")
	await _wait_overlap()
	area.interact(_player)
	await _wait_overlap()
	_check(not _player.status.action_runner.active and not plant.harvest(_player), "无果交互不启动动作")
	_check((plant.get_node("Sprite") as Sprite2D).texture.region == BERRIES[index][3], "无果变体原始Atlas保留")
	plant.has_berries = true
	_check(area.can_interact() and (plant.get_node("Sprite") as Sprite2D).texture.region == BERRIES[index][2], "同一无果场景也能原地再生")
	await _wait_overlap()
	area.interact(_player)
	_player.status.tick(3.0)
	_check(_player.inventory.count_item(BERRIES[index][1]) == 1 and not plant.has_berries, "无果变体再生后可采同色浆果")

func _case_berry_unavailable(kind: String) -> void:
	var plant := _berry(0)
	var source := RefCounted.new()
	var other: Player
	var cancel_on_lock := func():
		if _player.status.action_runner.active:
			_player.status.cancel_action()
	if kind == "synchronous_cancel":
		_player.control_permission_changed.connect(cancel_on_lock)
	await _wait_overlap()
	_check(plant.harvest(_player), "开始采集")
	match kind:
		"death": _player.take_damage(DamageInfo.new(500.0, DamageInfo.Source.ACID))
		"actor_freed": _player.free()
		"target_freed": plant.free()
		"target_reparented":
			var folder := Node2D.new()
			_host.add_child(folder)
			plant.reparent(folder)
		"data_replaced": _player.inventory.replace_data(InventoryData.from_dict(_player.inventory.data.to_dict()))
		"variety_changed": plant.berry_type = load("res://environment/objects/berry_variety_blue.tres")
		"world_changed":
			_refill_service(_host, [_player])
			var world := Node2D.new()
			_host.add_child(world)
			_player.reparent(world)
			_refill_service(world, [_player])
		"external_lock": _player.locks.set_locked(source, ControlLocks.ITEMS, true)
		"second_actor":
			other = load("res://character/player/player.tscn").instantiate() as Player
			_host.add_child(other)
			other.set_physics_process(false)
			other.status.process_mode = Node.PROCESS_MODE_DISABLED
			_check(not plant.harvest(other) and not other.status.action_runner.active, "预留期间另一玩家不能采同一丛")
	if is_instance_valid(_player):
		_player.status.tick(3.0)
		_check(_player.inventory.count_item(ItemTestIds.PROJECT_CRANBERRY) == (1 if kind == "second_actor" else 0), "失效来源不产物，唯一合法采集者只得一份")
	_check(_ground_items(ItemTestIds.PROJECT_CRANBERRY).is_empty(), "失效完成不丢物品")
	if is_instance_valid(plant):
		_check(plant.has_berries == (kind != "second_actor"), "失效完成保持资源点")
		if kind in ["actor_freed", "synchronous_cancel"]:
			_check(plant.can_harvest(), "玩家释放或同步取消不遗留永久预留")

func _refill_service(parent: Node2D, actors: Array[Node2D]) -> LootService:
	var service := LootService.new()
	parent.add_child(service)
	service.bind_world(parent, parent, actors, 7304)
	return service

func _case_refresh_rebind(object_kind: String, pump_index := -1) -> void:
	var old_service := _refill_service(_host, [_player])
	var target: Node2D = _berry(0, true) if object_kind == "berry" else _pump(37.0)
	target.position = Vector2(600, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var old_refresh := EnvironmentRefresh.for_context(target)
	var other_world := Node2D.new()
	_host.add_child(other_world)
	var observer := Node2D.new()
	other_world.add_child(observer)
	var new_service := _refill_service(other_world, [observer])
	target.reparent(other_world)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var refresh := EnvironmentRefresh.for_context(target)
	_check(target.get("_refresh") == refresh, "移入新世界后绑定所属刷新服务")
	_check(not old_refresh.tree_exiting.is_connected(target._on_refresh_exiting), "旧服务退出连接已解除")
	if object_kind == "berry": target.has_berries = false
	else: target.water = 37.0
	refresh.rng.seed = 730413
	var expected := RandomNumberGenerator.new()
	if object_kind == "pump":
		var found := false
		for seed_value in range(1, 1000):
			expected.seed = seed_value
			if expected.randi_range(0, PUMP_REFILL_VALUES.size() - 1) == pump_index:
				refresh.rng.seed = seed_value
				found = true
				break
		_check(found, "独立随机源找到覆盖指定水量候选的种子")
	expected.state = refresh.rng.state
	var berry_result := expected.randi_range(0, 1) == 1 if object_kind == "berry" else false
	var pump_result: float = PUMP_REFILL_VALUES[expected.randi_range(0, PUMP_REFILL_VALUES.size() - 1)] if object_kind == "pump" else 0.0
	old_service.free()
	_check(target.get("_refresh") == refresh, "释放旧服务不清除新世界绑定")
	new_service.tick(1480.0)
	var saved: Dictionary = target.to_dict()
	_check(refresh.rng.state == expected.state, "立即存档同步新服务周期并且只抽一次")
	_check(saved == ({"has_berries": berry_result} if object_kind == "berry" else {"water": pump_result}),
		"无需等待下一物理帧，公开查询与存档包含本周期状态")
	_check(target.has_berries == berry_result if object_kind == "berry" else target.water == pump_result,
		"重复公开查询不重复刷新")

func _case_berry_refresh(kind: String) -> void:
	var service := _refill_service(_host, [_player])
	var plant := _berry(0, true)
	plant.position = Vector2(600, 0)
	await get_tree().process_frame
	var refresh := EnvironmentRefresh.for_context(plant)
	_check(refresh != null and refresh.get_children().is_empty(), "每世界复用无独立计时器的周期适配器")
	match kind:
		"distance":
			var nearby := _berry(1, true)
			nearby.position = Vector2(499, 0)
			plant.position = Vector2(500, 0)
			var second := _berry(2)
			second.position = Vector2(900, 0)
			var rng_state := service.rng.state
			refresh.tick(1480.0)
			_check(not nearby.has_berries, "小于500像素不刷新")
			_check(service.rng.state == rng_state, "环境刷新不改变战利品或布局随机流")
			var seen := {"full": false, "empty": false}
			for cycle in range(20):
				refresh.tick(1480.0)
				seen["full" if plant.has_berries else "empty"] = true
			_check(seen.full and seen.empty, "恰好500像素参与随机二态刷新")
		"distribution":
			var full := 0
			for cycle in range(1000):
				service.tick(1480.0)
				full += 1 if plant.has_berries else 0
			_check(absf(full - 500.0) < 64.0, "固定种子1000周期有果概率符合50%四倍标准差")
			print("BERRY_REFILL samples=1000 full=%d" % full)
		"multiple_cycles":
			var saved_rng := refresh.rng.state
			var expected := RandomNumberGenerator.new()
			expected.state = saved_rng
			var final_state := false
			for cycle in range(3):
				final_state = expected.randi_range(0, 1) == 1
			refresh.tick(1480.0 * 3.0 + 10.0)
			_check(plant.has_berries == final_state and refresh.rng.state == expected.state, "大步进执行每一完整周期，随机调用次序不重入")
			_check(is_equal_approx(service.respawn_timer.time_left, 1470.0), "剩余刷新时间仍由战利品时钟持有")
		"two_worlds":
			var world := Node2D.new()
			_host.add_child(world)
			var actor := Node2D.new()
			world.add_child(actor)
			var second := _refill_service(world, [actor])
			var foreign := _berry(1, true, world)
			foreign.position = Vector2(600, 0)
			await get_tree().process_frame
			var other_refresh := EnvironmentRefresh.for_context(foreign)
			var state := other_refresh.rng.state
			refresh.tick(1480.0 * 3.0)
			_check(not foreign.has_berries and other_refresh.rng.state == state and second.metrics().cycles == 0, "另一个世界状态和随机流完全隔离")
			service.set_players([])
			var cycles: int = service.metrics().cycles
			refresh.tick(1480.0)
			_check(service.metrics().cycles == cycles, "无所属玩家不推进周期")
		"timer":
			service.tick(1479.96)
			var state := refresh.rng.state
			for frame in range(8):
				await get_tree().physics_frame
			_check(service.metrics().cycles == 1 and refresh.rng.state != state, "自动物理Timer到期也刷新，不另建计时器")
		"reentry":
			refresh.tick(500.0)
			var state := refresh.rng.state
			var remaining := service.respawn_timer.time_left
			var source_state := service.rng.state
			get_tree().root.remove_child(_host)
			get_tree().root.add_child(_host)
			await get_tree().process_frame
			_check(EnvironmentRefresh.for_context(plant) == refresh and refresh.rng.state == state and service.rng.state == source_state, "重入复用适配和随机状态")
			_check(service.respawn_timer.time_left <= remaining and service.respawn_timer.time_left > remaining - 1.0, "重入保留剩余刷新时间")

func _crop(index: int) -> Crop:
	var crop := load("res://environment/objects/crop_%s.tscn" % CROPS[index][0]).instantiate() as Crop
	crop.perk_query = _player.progression.has_perk
	crop.rng.seed = 7304
	_host.add_child(crop)
	crop.set_physics_process(false)
	return crop

func _case_crop_growth(index: int, kind: String) -> void:
	var crop := _crop(index)
	match kind:
		"stages":
			_player.progression.grant_perk(&"agronom")
			var area := crop.get_node("InteractionArea") as HarvestInteraction
			await _wait_overlap()
			_check(not area.can_interact() and not crop.harvest(_player), "初始生长阶段不可收获")
			crop.tick(19.0)
			_check(crop.progress == 0.0 and crop.frame_index() == 0, "每20秒才推进生长")
			crop.tick(1.0)
			_check(crop.progress == 20.0 and crop.frame_index() == 0, "首次20秒进度，第一阶段保持")
			crop.tick(219.5)
			_check(crop.progress == 220.0 and crop.frame_index() == 0, "240秒前不会提前换阶段")
			crop.tick(0.5)
			for stage in range(1, 6):
				_check(crop.progress == stage * 240.0 and crop.frame_index() == stage and not area.can_interact(), "每240秒推进下一生长帧，仍不可收")
				_check((crop.get_node("Sprite") as Sprite2D).texture == crop.crop_kind.frames[stage], "所有生长阶段实际更新Sprite")
				if stage < 5:
					crop.tick(240.0)
			crop.tick(239.0)
			_check(not crop.mature and crop.frame_index() == 5, "1439秒尚未成熟")
			crop.tick(1.0)
			_check(crop.progress == 1440.0 and crop.mature and crop.frame_index() == 6 and area.can_interact(), "1440秒成熟帧并开放收获")
			var state := crop.rng.state
			crop.tick(1440.0)
			_check(crop.progress == 1440.0 and crop.rng.state == state, "成熟后不再生长或掷枯萎骰")
			var columns := 4 if index != 2 else 3
			var cell := 16 if index == 1 else 26
			for frame in range(8):
				var texture := crop.crop_kind.frames[frame] as AtlasTexture
				var sheet_index := frame - 2 if index == 2 and frame >= 2 else frame
				var cols := 4 if index == 2 and frame < 2 else columns
				var expected_region := Rect2((sheet_index % cols) * cell, floori(float(sheet_index) / cols) * cell, cell, cell)
				var sheet: String = "pepper" if index == 2 and frame < 2 else CROPS[index][0]
				_check(texture != null and texture.region == expected_region and texture.atlas.resource_path == "res://asset/images/environment/plant_%s.png" % sheet, "八帧逐项图集映射包括番茄共享幼苗")
		"wither_distribution":
			crop.free()
			var random := RandomNumberGenerator.new()
			random.seed = 7304
			var failures := 0
			for sample in range(1000):
				var plant := _crop(index)
				plant.rng = random
				plant.tick(539.0)
				_check(not plant.withered and plant.frame_index() == 2, "539秒不能提前枯萎")
				plant.tick(1.0)
				failures += 1 if plant.withered else 0
				if plant.withered:
					_check(not plant.can_harvest() and plant.frame_index() == 7, "枯萎后不可收并切枯萎帧")
					plant.tick(305.0)
					_check(plant.progress == 540.0 and is_equal_approx(plant.modulate.a, 0.5), "枯萎停止生长，等待300秒后十秒淡出")
					plant.tick(5.0)
					_check(plant.is_queued_for_deletion(), "枯萎淡出结束消失")
				plant.free()
			_check(absf(failures - 250.0) < 55.0, "固定种子1000株25%枯萎概率符合四倍标准差")
			print("CROP_WITHER kind=%s samples=1000 withered=%d" % [CROPS[index][0], failures])
			_player.progression.grant_perk(&"agronom")
			random.seed = 7304
			for sample in range(1000):
				var plant := _crop(index)
				plant.rng = random
				plant.tick(1440.0)
				_check(not plant.withered and plant.mature, "同一随机序列农艺使全部作物免枯萎")
				plant.free()
		"restore":
			_player.progression.grant_perk(&"agronom")
			crop.tick(539.5)
			var saved := crop.to_dict()
			var restored := _crop(index)
			_check(restored.from_dict(saved) and restored.to_dict() == saved, "作物阶段/小步余量/状态/RNG原样恢复")
			crop.tick(900.5)
			restored.tick(0.5)
			restored.tick(900.0)
			_check(crop.to_dict() == restored.to_dict() and crop.mature, "跨枯萎检查点拆分步进等价，不重复或遗漏掷骰")
			await _wait_overlap()
			crop.harvest(_player)
			_player.status.tick(3.0)
			crop.tick(302.5)
			saved = crop.to_dict()
			_check(restored.from_dict(saved) and restored.frame_index() == 7 and is_equal_approx(restored.modulate.a, 0.75), "一次性收获后的淡出余量可恢复")
			restored.tick(7.5)
			_check(restored.is_queued_for_deletion(), "恢复已收作物继续淡出并消失，不重长")

func _case_crop_harvest(index: int, perk: String, full_inventory: bool) -> void:
	if perk != "none":
		_player.progression.grant_perk(StringName(perk))
	if full_inventory:
		_fill_inventory()
	var crop := _crop(index)
	# Select a reproducible non-withered plant; yield tests cover all perk and inventory cases.
	var probe := RandomNumberGenerator.new()
	for seed_value in range(1, 20):
		probe.seed = seed_value
		if probe.randi_range(1, 4) != 1:
			crop.rng.seed = seed_value
			break
	crop.tick(1440.0)
	_check(crop.mature and crop.can_harvest(), "准备正常成熟作物")
	var area := crop.get_node("InteractionArea") as HarvestInteraction
	await _wait_overlap()
	area.interact(_player)
	_player.status.tick(1.0)
	_player.cancel_current_action()
	_check(crop.mature and not crop.withered and crop.can_harvest() and _player.inventory.count_item(CROPS[index][1]) == 0, "取消收获无成本，成熟作物保留可重试")
	await _wait_overlap()
	area.interact(_player)
	_player.take_damage(DamageInfo.new(1.0, DamageInfo.Source.ACID))
	_player.status.tick(2.75)
	_check(crop.mature and not crop.withered, "受击不中断，完成前三秒仍保留作物")
	_player.status.tick(0.25)
	_check(crop.withered and not crop.mature and not area.can_interact() and crop.frame_index() == 7, "完成收获后一次性消耗并切枯萎帧")
	if full_inventory:
		var drops := _ground_items(CROPS[index][1])
		_check(drops.size() == 1 and drops[0].instance.number == 3 and drops[0].global_position == _player.global_position, "三种作物满包都是三份落脚下，农艺和农夫不加产量")
	else:
		_check(_player.inventory.count_item(CROPS[index][1]) == 3, "三种作物各三份，农艺和农夫不加作物产量")
	crop.tick(1.0)
	_check(not crop.is_queued_for_deletion() and crop.modulate.a == 1.0, "完成收获一秒后仍在不透明等待段")
	crop.tick(309.0)
	_check(crop.is_queued_for_deletion(), "完成收获300秒等待及十秒淡出后消失")

func _case_crop_bad_restore() -> void:
	var crop := _crop(0)
	crop.tick(100.0)
	var saved := crop.to_dict()
	for patch in [{"progress": -20}, {"progress": 541}, {"progress": NAN}, {"progress": 1440},
		{"tick_elapsed": 20}, {"mature": true}, {"withered": true}, {"withered": 1},
		{"fade_remaining": 2}, {"fade_remaining": 11}, {"fade_remaining": INF},
		{"cleanup_wait_remaining": 299}, {"cleanup_wait_remaining": 301}, {"rng_state": "bad"}]:
		var invalid := saved.duplicate(true)
		invalid.merge(patch, true)
		_check(not crop.from_dict(invalid) and crop.to_dict() == saved, "非法生长/阶段/余量/状态/RNG记录原子拒绝")

func _expired_crop(index: int, harvested: bool) -> Crop:
	var crop := _crop(index)
	if harvested:
		_player.progression.grant_perk(&"agronom")
		crop.tick(1440.0)
		await _wait_overlap()
		_check(crop.harvest(_player), "成熟作物启动共享收获动作")
		_player.status.tick(3.0)
	else:
		crop.rng.seed = 3
		crop.tick(540.0)
	_check(crop.withered and not crop.mature and not crop.can_harvest(), "枯萎与完成收获均停止生长且不可重收")
	return crop

func _case_crop_cleanup(index: int, harvested: bool, kind: String) -> void:
	var crop := await _expired_crop(index, harvested)
	var random_state := crop.rng.state
	var progress := crop.progress
	match kind:
		"boundaries":
			_check(crop.modulate.a == 1.0 and not crop.is_queued_for_deletion(), "移除时钟开始时植株完整保留")
			crop.tick(299.9)
			_check(crop.modulate.a == 1.0 and not crop.is_queued_for_deletion(), "299.9秒仍在不透明等待段")
			crop.tick(0.1)
			_check(crop.modulate.a == 1.0 and not crop.is_queued_for_deletion(), "300秒才进入十秒淡出段")
			crop.tick(5.0)
			_check(is_equal_approx(crop.modulate.a, 0.5) and not crop.is_queued_for_deletion(), "305秒半透明且占位仍保留")
			crop.tick(4.9)
			_check(not crop.is_queued_for_deletion(), "310秒之前不可提前移除")
			crop.tick(0.1)
			_check(crop.is_queued_for_deletion() and is_zero_approx(crop.modulate.a), "310秒完成淡出并移除")
		"steps":
			var split := await _expired_crop(index, harvested)
			crop.tick(305.0)
			for step in range(1220):
				split.tick(0.25)
			_check(crop.to_dict() == split.to_dict() and is_equal_approx(crop.modulate.a, 0.5), "大小步长跨等待与淡出边界得到相同状态")
			crop.tick(5.0)
			split.tick(4.75)
			_check(not split.is_queued_for_deletion(), "拆分步进到移除前仍保留植株")
			split.tick(0.25)
			_check(crop.is_queued_for_deletion() and split.is_queued_for_deletion(), "大小步长均在310秒移除")
		"restore":
			var saved := crop.to_dict()
			_check(saved.get("cleanup_wait_remaining", -1.0) == 300.0 and saved.get("fade_remaining", -1.0) == 10.0,
				"存档独立记录完整300秒等待与10秒淡出")
			for state in [[150.0, 10.0, 1.0], [0.0, 5.0, 0.5]]:
				var literal := {"progress": progress, "tick_elapsed": 0.0, "mature": false, "withered": true,
					"cleanup_wait_remaining": state[0], "fade_remaining": state[1], "rng_seed": "3", "rng_state": str(random_state)}
				var restored := _crop(index)
				_check(restored.from_dict(literal) and restored.to_dict() == literal and is_equal_approx(restored.modulate.a, state[2]),
					"字面记录恢复等待与淡出阶段及透明度")
				if restored.to_dict() != literal:
					restored.free()
					continue
				for patch in [{"cleanup_wait_remaining": -1}, {"cleanup_wait_remaining": 301},
					{"cleanup_wait_remaining": NAN}, {"fade_remaining": 11}, {"fade_remaining": -1},
					{"cleanup_wait_remaining": 1.0, "fade_remaining": 5.0}]:
					var invalid := literal.duplicate(true)
					invalid.merge(patch, true)
					_check(not restored.from_dict(invalid) and restored.to_dict() == literal, "非法寿命余量或重叠阶段原子拒绝")
				var remaining: float = state[0] + state[1]
				restored.tick(remaining - 0.25)
				_check(not restored.is_queued_for_deletion(), "恢复后移除前四分之一秒仍保留占位")
				restored.tick(0.25)
				_check(restored.is_queued_for_deletion(), "恢复后按两段实际余量移除")
				restored.free()
		"pause":
			crop.set_physics_process(true)
			get_tree().paused = true
			var saved := crop.to_dict()
			await get_tree().physics_frame
			await get_tree().physics_frame
			get_tree().paused = false
			crop.set_physics_process(false)
			_check(crop.to_dict() == saved and crop.modulate.a == 1.0, "树暂停期间物理处理不推进作物寿命")
			crop.tick(305.0)
			_check(is_equal_approx(crop.modulate.a, 0.5) and not crop.is_queued_for_deletion(), "恢复步进仍遵循300秒等待及十秒淡出")
	_check(crop.progress == progress and crop.rng.state == random_state, "等待与淡出不生长或重复抽枯萎随机数")

func _case_crop_planter() -> void:
	var progression := PlayerProgression.new()
	_host.add_child(progression)
	progression.grant_perk(&"agronom")
	var crop := _crop(0)
	crop.perk_query = progression.has_perk
	var random := RandomNumberGenerator.new()
	random.seed = 7304
	var expected := RandomNumberGenerator.new()
	expected.seed = 7304
	crop.apply_spawn_rng(random)
	_check(crop.rng.seed == expected.randi() and random.state == expected.state, "种植随机入口从调用方随机流派生一次")
	progression.free()
	var probe := RandomNumberGenerator.new()
	for seed_value in range(1, 20):
		probe.seed = seed_value
		if probe.randi_range(1, 4) == 1:
			crop.rng.seed = seed_value
			break
	crop.tick(540.0)
	_check(crop.withered, "种植者释放后无效天赋Callable安全回退，无永久免疫")

func _pump(amount: float) -> WaterPump:
	var pump := load("res://environment/objects/waterpump.tscn").instantiate() as WaterPump
	pump.water = amount
	_host.add_child(pump)
	return pump

func _pump_option(item: NumberItem) -> ItemActions.ItemAction:
	for option in _player.inventory.item_actions.create_options(item):
		if option.name == &"Fill":
			return option
	_check(false, "水容器缺少Fill选项")
	return null

func _wait_overlap() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().create_timer(0.0, true, true, true).timeout

func _case_pump_drink(amounts: Array) -> void:
	var pump := _pump(amounts[0])
	_player.status.thirst = amounts[1]
	var messages: Array = []
	_player.message_requested.connect(func(message: String, tone: StringName): messages.append([message, tone]))
	await _wait_overlap()
	_check(WaterPump.find_for(_player) == pump, "原交互胶囊与玩家伸手区域真实重叠")
	var area := pump.get_node("InteractionArea") as PumpInteraction
	var rejected: bool = amounts[0] == 0.0 or amounts[1] == 100.0
	await _wait_overlap()
	area.interact(_player)
	if rejected:
		_check(not _player.status.action_runner.active and pump.water == amounts[2] and _player.status.thirst == amounts[3], "空泵或满水分不消耗、不等待")
		var expected := ["There's no water in this pump.", &"failure"] if amounts[0] == 0.0 else ["I don't want to drink.", &"neutral"]
		_check(messages == [expected], "拒绝反馈原英文与颜色")
		return
	_check(_player.status.item_use_remaining == 2.0 and not area.can_interact() and pump.water == amounts[0], "饮水共用两秒动作并预留，尚不扣水")
	_player.status.tick(1.0)
	_check(_player.cancel_current_action(), "取消饮水")
	_check(pump.water == amounts[0] and _player.status.thirst == amounts[1] and area.can_interact() and messages.is_empty(), "取消零成本、释放预留、无完成反馈")
	await _wait_overlap()
	area.interact(_player)
	_player.take_damage(DamageInfo.new(1.0, DamageInfo.Source.ACID))
	_player.status.tick(1.75)
	_check(pump.water == amounts[0] and _player.status.thirst == amounts[1], "受击继续，完成前未扣水或补水")
	_player.status.tick(0.25)
	_check(pump.water == amounts[2] and _player.status.thirst == amounts[3], "饮水大小水量分支与舍入符合独立期望")
	_check(messages == [["I've drunk from the water pump.", &"neutral"]] and area.can_interact(), "成功完成只发一次白字并释放预留")
	_player.status.tick(3.0)
	_check(pump.water == amounts[2] and messages.size() == 1, "无重复扣水或反馈")
	_check((pump.get_node("Shape") as CollisionShape2D).shape.radius == 4.0 \
		and (area.get_node("CollisionShape2D") as CollisionShape2D).shape.radius == 8.0, "原两个胶囊半径保持")

func _case_pump_fill(project_item_id: int, kind: String) -> void:
	var bottle := _create(project_item_id) as NumberItem
	bottle.water_remaining = 25.0
	var initial := 100.0
	var expected_water := 62.5 if project_item_id == ItemTestIds.PROJECT_WATER_BOTTLE else 25.0
	var expected_bottle := 100.0
	match kind:
		"limited":
			initial = 10.0
			expected_water = 0.0
			expected_bottle = 45.0 if project_item_id == ItemTestIds.PROJECT_WATER_BOTTLE else 35.0
		"exact":
			initial = 37.5 if project_item_id == ItemTestIds.PROJECT_WATER_BOTTLE else 75.0
			expected_water = 0.0
		"fractional":
			bottle.water_remaining = 87.5
			expected_water = 93.75 if project_item_id == ItemTestIds.PROJECT_WATER_BOTTLE else 87.5
		"full": bottle.water_remaining = 100.0
		"empty": initial = 0.0
	var before := bottle.water_remaining
	var pump := _pump(initial)
	if kind == "no_pump": pump.position = Vector2(300, 0)
	if kind == "ground":
		var node := WorldItem.create(bottle)
		_host.add_child(node)
	else:
		_player.inventory.put_to_inventory(bottle)
	var messages: Array = []
	_player.message_requested.connect(func(message: String, tone: StringName): messages.append([message, tone]))
	await _wait_overlap()
	var option := _pump_option(bottle)
	if option == null: return
	option.action.call()
	if kind in ["full", "empty", "no_pump"]:
		_check(not _player.status.action_runner.active and pump.water == initial and bottle.water_remaining == before, "满容器/空泵/无重叠不消耗")
		var expected: String = {"full": "It's already full.", "empty": "There's no water in this pump.", "no_pump": "I need a water pump for that."}[kind]
		_check(messages == [[expected, &"failure"]], "灌装拒绝有原英文红字")
		return
	_check(_player.status.item_use_remaining == 2.0 and pump.water == initial and bottle.water_remaining == before, "Fill是两秒共享时钟，开始零成本")
	_player.status.tick(1.0)
	_player.cancel_current_action()
	_check(pump.water == initial and bottle.water_remaining == before and messages.is_empty(), "取消灌装保留全部水量")
	option.action.call()
	_player.take_damage(DamageInfo.new(1.0, DamageInfo.Source.ACID))
	_check(not _player.status.can_use_item(), "受击不中断Fill")
	_player.status.tick(1.75)
	_check(pump.water == initial and bottle.water_remaining == before, "即使接近完成也没有提前扣成本")
	_player.status.tick(0.25)
	_check(pump.water == expected_water and bottle.water_remaining == expected_bottle, "两容器倍率与余量符合独立预期，保留小数泵水")
	_check(messages == [["I've filled it with a waterpump.", &"info"]], "成功灌装一次黄字")
	_check(pump.available() and Item.is_live(bottle), "灌装保留原容器并解预留")

func _case_pump_unavailable(kind: String) -> void:
	var pump := _pump(100.0)
	var bottle := _create(ItemTestIds.PROJECT_WATER_BOTTLE) as NumberItem
	bottle.water_remaining = 25.0
	var ground: WorldItem
	if kind in ["source_rebound", "source_reparented"]:
		ground = WorldItem.create(bottle)
		_host.add_child(ground)
	else:
		_player.inventory.put_to_inventory(bottle)
	var source := RefCounted.new()
	var cancel_on_lock := func():
		if _player.status.action_runner.active: _player.status.cancel_action()
	if kind == "synchronous_cancel": _player.control_permission_changed.connect(cancel_on_lock)
	await _wait_overlap()
	_check(pump.fill(_player, bottle), "开始灌装")
	match kind:
		"target_freed": pump.free()
		"actor_freed": _player.free()
		"death": _player.take_damage(DamageInfo.new(500.0, DamageInfo.Source.ACID))
		"target_reparented":
			var parent := Node2D.new()
			_host.add_child(parent)
			pump.reparent(parent)
		"data_replaced": _player.inventory.replace_data(InventoryData.from_dict(_player.inventory.data.to_dict()))
		"moved_away":
			_player.position = Vector2(300, 0)
			await _wait_overlap()
		"source_transferred":
			_player.inventory.drop_to_world(bottle)
			var other := load("res://character/player/player.tscn").instantiate() as Player
			_host.add_child(other)
			other.set_physics_process(false)
			other.status.process_mode = Node.PROCESS_MODE_DISABLED
			_check(other.inventory.store_item(bottle), "另一库存实际接收原容器")
		"source_rebound": ground.instance = _create(ItemTestIds.PROJECT_WATER_BOTTLE)
		"source_reparented":
			var parent := Node2D.new()
			_host.add_child(parent)
			ground.reparent(parent)
		"resource_changed": bottle.resource = ItemCreator.get_resource(ItemTestIds.PROJECT_CANTEEN)
		"emptied": pump.water = 0.0
		"filled": bottle.water_remaining = 100.0
		"external_lock": _player.locks.set_locked(source, ControlLocks.ITEMS, true)
		"interaction_disabled": (pump.get_node("InteractionArea") as InteractionArea).enabled = false
		"world_changed":
			_refill_service(_host, [_player])
			var world := Node2D.new()
			_host.add_child(world)
			_player.reparent(world)
			_refill_service(world, [_player])
		"second_actor":
			var other := load("res://character/player/player.tscn").instantiate() as Player
			_host.add_child(other)
			other.set_physics_process(false)
			other.status.process_mode = Node.PROCESS_MODE_DISABLED
			other.status.thirst = 50.0
			await _wait_overlap()
			_check(not pump.drink(other) and not other.status.action_runner.active, "另一玩家不可消耗预留水泵")
	if is_instance_valid(_player): _player.status.tick(2.0)
	var valid := kind == "second_actor"
	_check(bottle.water_remaining == (100.0 if valid or kind == "filled" else 25.0), "失效完成不改原容器，唯一合法动作正常灌装")
	if is_instance_valid(pump):
		_check(pump.water == (62.5 if valid else (0.0 if kind == "emptied" else 100.0)), "所有失效完成不扣原水泵")
		if kind in ["actor_freed", "synchronous_cancel"]:
			_check(pump.available(), "释放玩家或同步取消不遗留永久预留")
	if kind == "external_lock":
		_check(not _player.locks.allows(ControlLocks.ITEMS), "完成拒绝不清除其它锁来源")

func _case_pump_refresh(kind: String) -> void:
	var service := _refill_service(_host, [_player])
	var pump := _pump(100.0)
	pump.position = Vector2(600, 0)
	await get_tree().process_frame
	var refresh := EnvironmentRefresh.for_context(pump)
	_check(refresh != null, "水泵绑定相同LootService周期")
	match kind:
		"distribution":
			var counts := {0.0: 0, 25.0: 0, 50.0: 0, 75.0: 0, 100.0: 0, 150.0: 0, 200.0: 0}
			var random := RandomNumberGenerator.new()
			random.seed = 19067
			for index in range(9000):
				pump.refill(random)
				counts[pump.water] += 1
			for amount in counts:
				var expected := 2000 if amount in [0.0, 25.0] else 1000
				_check(absi(counts[amount] - expected) < 150, "刷新九选项权重分布：" + str(amount))
			print("PUMP_REFILL samples=9000 amounts=" + str(counts))
		"distance":
			pump.position = Vector2(500, 0)
			var nearby := _pump(123.0)
			nearby.position = Vector2(499, 0)
			var state := service.rng.state
			refresh.tick(1480.0)
			_check(nearby.water == 123.0 and pump.water in [0.0, 25.0, 50.0, 75.0, 100.0, 150.0, 200.0], "500像素边界远处刷新，近处保持")
			_check(service.rng.state == state, "泵刷新不推进战利品流")
		"timer":
			pump.water = 123.0
			service.tick(1480.0 - 0.05)
			for frame in range(8):
				await get_tree().physics_frame
			_check(pump.water in [0.0, 25.0, 50.0, 75.0, 100.0, 150.0, 200.0], "真实服务Timer也刷新水泵")
		"restore":
			pump.water = 93.75
			var saved := pump.to_dict()
			pump.water = 0.0
			_check(pump.from_dict(saved) and pump.water == 93.75, "泵水小数状态往返")
			for value in [-1.0, 201.0, NAN, INF, "bad", true]:
				_check(not pump.from_dict({"water": value}) and pump.water == 93.75, "非法水量原子拒绝")
		"spawn":
			var random := RandomNumberGenerator.new()
			var counts := {100.0: 0, 200.0: 0}
			for seed_value in range(1000):
				random.seed = seed_value
				var state := random.state
				pump.apply_spawn_rng(random)
				counts[pump.water] += 1
				_check(random.state == state, "初始泵水不推进布局流")
				var amount := pump.water
				pump.apply_spawn_rng(random)
				_check(pump.water == amount, "同种子/流位置/泵位置生成相同水量")
			_check(counts[100.0] > 450 and counts[100.0] < 550, "初始水量二选一约各半")
		"two_worlds":
			var other_world := Node2D.new()
			_host.add_child(other_world)
			var other := _pump(123.0)
			other.reparent(other_world)
			_refill_service(other_world, [])
			refresh.tick(1480.0)
			_check(other.water == 123.0, "其它世界的水泵不受本世界周期刷新")

func _visible_messages(log: FloatingLog) -> Array[Label]:
	var labels: Array[Label] = []
	for wrapper in log.layout.content.get_children():
		if not wrapper.is_queued_for_deletion():
			labels.append(wrapper.get_child(0).get_child(0) as Label)
	return labels

func _message_labels(log: FloatingLog, central: bool) -> Array[Label]:
	var labels: Array[Label] = []
	for label in _visible_messages(log):
		if (label.theme_type_variation == &"CentralFloatingText") == central:
			labels.append(label)
	return labels

func _step_messages(log: FloatingLog, seconds: float) -> void:
	for entry in log.get("_messages").duplicate():
		var tween := entry.tween as Tween
		if tween.is_valid():
			tween.pause()
			tween.custom_step(seconds)

func _case_floating_timing(kind: String) -> void:
	get_window().size = Vector2i(1280, 672)
	await get_tree().process_frame
	await get_tree().process_frame
	var log := _player.floating_log as FloatingLog
	var shown: Array = []
	log.message_shown.connect(func(message: String, tone: StringName): shown.append([message, tone]))
	log.set_inventory_open(kind != "world")
	_player.show_message("First", &"success")
	var world := _message_labels(log, false)
	var central := _message_labels(log, true)
	_check(world.size() == 1 and central.size() == (0 if kind == "world" else 1), "每条消息创建头顶文字，库存打开时另建中央文字")
	_check(shown == [["First", &"success"]], "双显示仍只发一次消息通知")
	if world.size() != 1 or (kind != "world" and central.size() != 1):
		return
	var head := world[0]
	var center: Label = central[0] if not central.is_empty() else null
	match kind:
		"world", "inventory":
			_check(is_zero_approx(head.modulate.a) and (center == null or is_zero_approx(center.modulate.a)), "新文字从透明开始半秒淡入")
			_step_messages(log, 0.25)
			_check(is_equal_approx(head.modulate.a, 0.5) and is_zero_approx(head.get_parent().position.y), "头顶淡入中点半透明且不连续移动")
			if center != null:
				_check(is_equal_approx(center.modulate.a, 0.5) and is_equal_approx(center.get_parent().position.y, -6.0), "中央淡入中点以24像素每秒上移")
			_step_messages(log, 2.75)
			_check(head.modulate.a == 1.0 and is_zero_approx(head.get_parent().position.y), "三秒时头顶仍在五秒停留段")
			if center != null:
				_check(is_equal_approx(center.modulate.a, 0.5) and is_equal_approx(center.get_parent().position.y, -72.0), "中央三秒时处于淡出中点且持续24像素每秒，实际=%s/%s" % [center.modulate.a, center.get_parent().position.y])
			_step_messages(log, 0.5)
			_check(not head.get_parent().get_parent().is_queued_for_deletion(), "中央寿命结束时头顶仍可读")
			if center != null:
				_check(center.get_parent().get_parent().is_queued_for_deletion(), "中央半秒淡入加两秒停留加一秒淡出后移除")
			_step_messages(log, 2.5)
			_check(is_equal_approx(head.modulate.a, 0.5), "头顶六秒处于淡出中点")
			_step_messages(log, 0.5)
			_check(head.get_parent().get_parent().is_queued_for_deletion(), "头顶六点五秒才完成生命周期")
		"replace_fade_in", "replace_wait", "replace_fade_out", "close_inventory":
			var age: float = {"replace_fade_in": 0.25, "replace_wait": 1.0, "replace_fade_out": 3.0, "close_inventory": 1.0}[kind]
			_step_messages(log, age)
			if kind == "close_inventory": log.set_inventory_open(false)
			_player.show_message("Second")
			_check(_message_labels(log, false).size() == 2 and _message_labels(log, true).size() == (1 if kind == "close_inventory" else 2),
				"新消息保留旧头顶，中央文字按各自寿命保留")
			var before: float = center.get_parent().position.y
			_step_messages(log, 0.25)
			_check(is_equal_approx(center.get_parent().position.y - before, -12.0), "所有已有中央文字改为48像素每秒，无位置跳变，实际=%s" % [center.get_parent().position.y - before])
			var expected_alpha := 1.0 if kind == "replace_fade_in" else 0.25 if kind == "replace_fade_out" else 0.75
			_check(is_equal_approx(center.modulate.a, expected_alpha), "清等待保留未完成淡入或淡出，只跳过停留段")
			var remaining := 1.0 if kind == "replace_fade_in" else 0.25 if kind == "replace_fade_out" else 0.75
			_step_messages(log, remaining)
			_check(center.get_parent().get_parent().is_queued_for_deletion(), "旧中央按剩余淡入淡出时间移除")
			_check(not head.get_parent().get_parent().is_queued_for_deletion(), "更新中央生命周期不提前移除头顶文字")

func _case_floating_message(kind: String) -> void:
	get_window().size = Vector2i(1280, 672)
	var log := _player.floating_log as FloatingLog
	var shown: Array = []
	log.message_shown.connect(func(message: String, tone: StringName): shown.append([message, tone]))
	await get_tree().process_frame
	await get_tree().process_frame
	match kind:
		"tones":
			for tone in [&"success", &"failure", &"info", &"neutral"]:
				_player.show_message("Message " + tone, tone)
				var labels := _visible_messages(log)
				var label := labels.back() as Label
				var expected: Color = {&"success": Color.GREEN, &"failure": Color.RED, &"info": Color.YELLOW, &"neutral": Color.WHITE}[tone]
				_check(label.label_settings.font_color == expected and label.mouse_filter == Control.MOUSE_FILTER_IGNORE, "四色与鼠标穿透符合独立期望")
			_check((load("res://gui/theme/compact_text.tres") as LabelSettings).font_color == Color.WHITE, "消息不改共享LabelSettings")
			_player.show_message("Fallback", &"unknown")
			_check(shown.back() == ["Fallback", &"neutral"], "未知语气回落白色")
		"limit":
			_player.show_message("First")
			_player.show_message("Second")
			var old := _visible_messages(log)[0]
			var labels := _visible_messages(log)
			_check(labels.size() == 2 and labels[0].get_parent().get_parent().position.y == labels[1].get_parent().get_parent().position.y - 14.0, "两行间距十四像素")
			_player.show_message("Third")
			labels = _visible_messages(log)
			_check(labels.size() == 2 and labels[0].text == "Second" and labels[1].text == "Third", "第三条淘汰最旧消息")
			await get_tree().process_frame
			_check(not is_instance_valid(old), "被替换Label真实释放")
		"inventory":
			var ui := load("res://gui/inventory_ui.tscn").instantiate() as InventoryUI
			_host.add_child(ui)
			ui.setup(_player)
			ui.show()
			await get_tree().process_frame
			_player.show_message("Central")
			var label := _visible_messages(log).back() as Label
			_check(label.get_parent().get_parent().position.is_equal_approx((log.layout.content.size / 2.0).floor()) \
				and label.label_settings.font_size == 2 * log.layout.content.get_theme_font_size(&"font_size", &"FloatingText"), "真实库存opened_changed使新消息在安全区中央字号加倍")
			ui.hide()
			_player.global_position = _player.get_canvas_transform().affine_inverse() * get_viewport().get_visible_rect().get_center()
			_player.show_message("Head")
			label = _visible_messages(log).back() as Label
			var actor_anchor := log.layout.content.get_global_transform_with_canvas().affine_inverse() * _player.get_global_transform_with_canvas().origin
			var expected_anchor := (actor_anchor - Vector2(0, 25)).floor()
			_check(label.get_parent().get_parent().position.is_equal_approx(expected_anchor) \
				and label.theme_type_variation == &"FloatingText", "关闭库存恢复头顶锚点、统一倍率与安全区约束，实际=%s，期望=%s，内容=%s" % [label.get_parent().get_parent().position, expected_anchor, log.layout.content.size])
			var other := load("res://character/player/player.tscn").instantiate() as Player
			_host.add_child(other)
			other.set_physics_process(false)
			other.status.process_mode = Node.PROCESS_MODE_DISABLED
			ui.setup(other)
			ui.show()
			_player.show_message("Old player")
			label = _visible_messages(log).back() as Label
			_check(label.theme_type_variation == &"FloatingText", "界面重绑不再改变旧玩家浮字锚点")
			ui.free()
		"consumption":
			for entry in [["apple", ItemTestIds.PROJECT_APPLE, "I've eaten Apple."],
				["water", ItemTestIds.PROJECT_WATER_BOTTLE, "I've drunk Water Bottle."],
				["medical", ItemTestIds.PROJECT_SALINE_BAG, "I've used Saline Bag."]]:
				var item := _create(entry[1]) as NumberItem
				_player.inventory.store_item(item)
				var found := false
				for option in _player.inventory.item_actions.create_options(item):
					if option.name == &"Consume":
						option.action.call()
						found = true
						break
				_check(found, "真实Consume启动")
				var before := shown.size()
				_player.status.tick(item.resource.consumable.use_seconds)
				_check(shown.size() == before + 1 and shown.back() == [entry[2], &"info"], "完成按事件本项目物品id查类型名称，原实例耗尽也反馈一次")
				_player.status.tick(1.0)
				_check(shown.size() == before + 1, "延后步进不重复反馈消费")
		"craft":
			var first := _create(ItemTestIds.PROJECT_ASHWOOD_STICK)
			var second := _create(ItemTestIds.PROJECT_ROPE)
			_player.inventory.store_item(first)
			_player.inventory.store_item(second)
			var option := _option(first, second, ItemTestIds.PROJECT_BASIC_FISHING_ROD)
			if option == null: return
			option.action.call()
			_player.status.cancel_action()
			_check(shown.is_empty(), "取消制作无成功消息")
			option.action.call()
			_player.status.tick(4.0)
			_check(shown == [["Crafted Basic Fishing Rod.", &"success"]], "制作成功绿字一次")
			first = _create(ItemTestIds.PROJECT_ASHWOOD_STICK)
			second = _create(ItemTestIds.PROJECT_ROPE)
			_player.inventory.store_item(first)
			_player.inventory.store_item(second)
			option = _option(first, second, ItemTestIds.PROJECT_BASIC_FISHING_ROD)
			if option == null: return
			option.action.call()
			first.number = 0
			_player.status.tick(4.0)
			_check(shown.back() == ["I can't craft that right now.", &"failure"] and shown.size() == 2, "来源失效制作红字一次")
		"harvest":
			_fill_inventory()
			var bush := _berry(0)
			await _wait_overlap()
			_check(bush.harvest(_player), "开始满库存采集")
			_player.status.cancel_action()
			_check(shown.is_empty(), "取消采集无反馈")
			await _wait_overlap()
			bush.harvest(_player)
			_player.status.tick(3.0)
			_check(shown == [["My inventory is full. Dropped at my feet.", &"failure"], ["Collected Cranberry.", &"success"]], "采集成功与满库存落地都用通用组件")
			_check(_ground_items(ItemTestIds.PROJECT_CRANBERRY).size() == 1, "反馈对应真实落地")
		"lifetime":
			_player.show_message("Transient")
			var label: Label = _visible_messages(log).front()
			for tween in get_tree().get_processed_tweens():
				tween.custom_step(6.6)
			await get_tree().process_frame
			_check(not is_instance_valid(label) and _visible_messages(log).is_empty(), "时间到消息真实释放且Tween清理")
		"reentry":
			_player.show_message("Before exit")
			var label: Label = _visible_messages(log).front()
			_host.remove_child(_player)
			await get_tree().process_frame
			_check(not is_instance_valid(label), "离树时清消息")
			_host.add_child(_player)
			_player.set_physics_process(false)
			_player.status.process_mode = Node.PROCESS_MODE_DISABLED
			await get_tree().process_frame
			await get_tree().process_frame
			_player.show_message("After reentry")
			_check(shown.back() == ["After reentry", &"neutral"] and _visible_messages(log).size() == 1, "重入恢复消息订阅且不重复")

func _fish_nest(coast := false) -> FishNest:
	var nest := load("res://environment/objects/fishing/fish_nest.tscn").instantiate() as FishNest
	if coast:
		nest.kind = FishNest.Kind.COAST
		nest.catch_table = load("res://environment/objects/fishing/coast_catch.tres")
	_host.add_child(nest)
	nest.set_physics_process(false)
	return nest

func _fishing_provider() -> FishingProvider:
	for provider in _player.inventory.item_actions.providers:
		if provider is FishingProvider:
			provider.rng = RandomNumberGenerator.new()
			provider.rng.seed = 78013
			return provider
	_check(false, "玩家注册Fish物品动作")
	return null

func _fish_option(rod: DurabilityItem) -> ItemActions.ItemAction:
	for option in _player.inventory.item_actions.create_options(rod):
		if option.name == &"Fish": return option
	return null

func _fish_total() -> int:
	var total := 0
	for project_item_id in [ItemTestIds.PROJECT_HERRING, ItemTestIds.PROJECT_PERCH, ItemTestIds.PROJECT_RUFFE, ItemTestIds.PROJECT_SALMON]:
		total += _player.inventory.count_item(project_item_id) + _ground_quantity(project_item_id)
	return total

func _ground_quantity(project_item_id: int) -> int:
	var total := 0
	for ground in _ground_items(project_item_id):
		total += ground.instance.number
	return total

func _case_ground_quantity(project_item_id: int) -> void:
	var item := _create(project_item_id) as NumberItem
	item.number = 2
	var ground := WorldItem.create(item)
	_host.add_child(ground)
	_check(_fish_total() == 2, "地面堆数量监测计入每个实例的完整数量")

func _case_assertion_vocabulary() -> void:
	var script := load("res://dev_res/verify/gameplay_harvest.gd") as GDScript
	for expected in ["地图内沙格中心", "指定纵向偏移候选", "营养符合独立期望", "烹饪成功提示"]:
		_check(script.source_code.contains("\"" + expected + "\")"), "断言使用指定行为描述：" + expected)

func _case_fish_distribution(coast: bool) -> void:
	var table := load("res://environment/objects/fishing/coast_catch.tres" if coast else "res://environment/objects/fishing/pond_catch.tres") as FishCatchTable
	var random := RandomNumberGenerator.new()
	random.seed = 379137
	var common := ItemTestIds.PROJECT_HERRING if coast else ItemTestIds.PROJECT_RUFFE
	var rare := ItemTestIds.PROJECT_SALMON if coast else ItemTestIds.PROJECT_PERCH
	var samples := 5000
	var counts := {FishCatchTable.NO_CATCH: 0, common: 0, rare: 0}
	for index in range(samples):
		var result := table.roll(random)
		_check(counts.has(result), "捕获只包含独立具名本项目鱼种或空军")
		if counts.has(result): counts[result] += 1
	for result in counts:
		var expected: float = 0.2 if result == FishCatchTable.NO_CATCH else (0.64 if result == common else 0.16)
		_check(absf(float(counts[result]) / samples - expected) < 0.02, "空军20%、普通鱼64%、高级鱼16%的独立统计容差")
	var saved := random.state
	var first := table.roll(random)
	random.state = saved
	_check(table.roll(random) == first, "恢复随机流重现同一捕获")
	print("FISH_CATCH coast=%s samples=%d counts=%s" % [coast, samples, counts])

func _case_fish_wait(coast: bool, rod_id: int, location: String) -> void:
	var nest := _fish_nest(coast)
	var provider := _fishing_provider()
	var rod := _create(rod_id) as DurabilityItem
	rod.durability = 37.0
	var ground: WorldItem
	if location == "ground":
		ground = WorldItem.create(rod)
		_host.add_child(ground)
	else: _player.inventory.store_item(rod)
	await _wait_overlap()
	_check(nest.overlaps_area(_player.get_node("HeatProbe")) and FishNest.overlapping(_player) == [nest],
		"鱼窝监视玩家脚下探针真实重叠")
	var option := _fish_option(rod)
	_check(option != null, "正耐久鱼竿有Fish菜单")
	if option == null: return
	option.action.call()
	_check(_player.status.item_use_remaining == 4.0 and nest.present and not nest.available() and rod.durability == 37.0,
		"四秒等待预留鱼窝但开始零成本")
	_player.status.tick(1.0)
	var stream := provider.rng.state
	_player.cancel_current_action()
	_player.status.tick(4.0)
	_check(nest.present and nest.available() and rod.durability == 37.0 and _fish_total() == 0 and provider.rng.state == stream,
		"取消保留鱼窝与竿，不发鱼或掷捕获骰")
	option.action.call()
	_player.take_damage(DamageInfo.new(1.0, DamageInfo.Source.ACID))
	_check(_player.status.action_runner.active, "受击不中断钓鱼")
	_player.status.tick(3.9)
	_check(rod.durability == 37.0 and nest.present and _fish_total() == 0, "完成之前零成本与零产出")
	_player.status.tick(0.1)
	var cost := 25.0 if rod_id == ItemTestIds.PROJECT_BASIC_FISHING_ROD else 10.0
	_check(rod.durability == 37.0 - cost and not nest.present and not nest.available(), "基础25 / 旋转10只扣一次且鱼窝消失")
	if ground != null: _check(ground.instance == rod, "地面鱼竿仍由原节点持有")
	var count := _fish_total()
	_check(count in [0, 1], "每次完整钓鱼只允许空军或一条鱼")
	option.action.call()
	_player.status.tick(4.0)
	_check(rod.durability == 37.0 - cost and _fish_total() == count, "没有鱼窝时保存选项不能重复扣耐久或发鱼")

func _case_fish_rod(rod_id: int, durability: float) -> void:
	var nest := _fish_nest()
	var rod := _create(rod_id) as DurabilityItem
	var cost := 25.0 if rod_id == ItemTestIds.PROJECT_BASIC_FISHING_ROD else 10.0
	if durability == 100.0: durability = cost
	rod.durability = durability
	_player.inventory.store_item(rod)
	_fishing_provider()
	await _wait_overlap()
	var option := _fish_option(rod)
	if durability == 0.0:
		_check(option == null and not nest.fish(_player, rod, RandomNumberGenerator.new()) and nest.present,
			"零耐久鱼竿拒绝且不耗鱼窝")
		return
	_check(option != null, "不足一次但正耐久仍允许最后一次")
	if option == null: return
	option.action.call()
	_player.status.tick(4.0)
	_check(rod.durability == 0.0 and rod.consumed and _player.inventory.find_item(rod_id) == null and not nest.present,
		"不足额或恰好归零均移除鱼竿，仍完成钓鱼")

func _case_fish_result(result: String, coast: bool, full_inventory: bool) -> void:
	var nest := _fish_nest(coast)
	nest.catch_table = nest.catch_table.duplicate() as FishCatchTable
	nest.catch_table.fail_chance = 1.0 if result == "failure" else 0.0
	nest.catch_table.weights = PackedFloat32Array([0, 1] if result == "rare" else [1, 0])
	var rod := _create(ItemTestIds.PROJECT_BASIC_FISHING_ROD) as DurabilityItem
	_player.inventory.store_item(rod)
	if full_inventory: _fill_inventory()
	_fishing_provider()
	var notifications: Array = []
	nest.fished.connect(func(actor: Node, project_item_id: int): notifications.append([actor, project_item_id]))
	var shown: Array = []
	_player.message_requested.connect(func(message: String, tone: StringName): shown.append([message, tone]))
	await _wait_overlap()
	var option := _fish_option(rod)
	if option == null:
		_check(false, "结果用例必须可启动")
		return
	option.action.call()
	_player.status.tick(4.0)
	var expected := FishCatchTable.NO_CATCH
	if result != "failure":
		expected = (ItemTestIds.PROJECT_SALMON if result == "rare" else ItemTestIds.PROJECT_HERRING) if coast \
			else (ItemTestIds.PROJECT_PERCH if result == "rare" else ItemTestIds.PROJECT_RUFFE)
		if full_inventory:
			_check(_ground_items(expected).size() == 1 and _player.inventory.count_item(expected) == 0, "满库存对应鱼种落在脚下")
			if _ground_items(expected).size() == 1:
				_check(_ground_items(expected)[0].instance.number == 1, "地面捕获实例数量恰好一条")
				_check(_ground_items(expected)[0].global_position == _player.global_position, "捕获产物落点为实际玩家脚下")
		else:
			_check(_player.inventory.count_item(expected) == 1 and _ground_items(expected).is_empty(), "有空间时对应鱼种恰好一条存入库存")
	_check(_fish_total() == (0 if result == "failure" else 1), "所有鱼种库存与地面总量：空军零条，捕获一条")
	_check(notifications == [[_player, expected]], "三种结果只通知一次并携带具名本项目物品id")
	_check(shown.back() == (["Damn, slipped away.", &"failure"] if result == "failure" else ["Gotcha!", &"success"]),
		"空军红字，成功绿字")
	_check(rod.durability == 75.0 and not nest.present, "无论三种结果都完成成本")
	_player.status.tick(4.0)
	_check(notifications.size() == 1, "迟到步进不重复结果")

func _case_fish_unavailable(kind: String) -> void:
	var nest := _fish_nest()
	var rod := _create(ItemTestIds.PROJECT_BASIC_FISHING_ROD) as DurabilityItem
	var ground: WorldItem
	if kind in ["source_rebound", "source_reparented"]:
		ground = WorldItem.create(rod)
		_host.add_child(ground)
	else: _player.inventory.store_item(rod)
	var provider := _fishing_provider()
	await _wait_overlap()
	var option := _fish_option(rod)
	if option == null:
		_check(false, "来源失效用例必须开始")
		return
	var shown: Array = []
	_player.message_requested.connect(func(message: String, tone: StringName): shown.append([message, tone]))
	if kind == "synchronous_cancel":
		_player.status.item_use_state_changed.connect(func(active: bool):
			if active: _player.status.cancel_action())
	option.action.call()
	var lock_source := RefCounted.new()
	match kind:
		"target_freed": nest.free()
		"target_reparented":
			var parent := Node2D.new()
			_host.add_child(parent)
			nest.reparent(parent)
		"actor_freed":
			_player.free()
			_check(nest.available() and rod.durability == 100.0, "玩家释放清理预留且不扣成本")
			return
		"death": _player.status.health = 0.0
		"data_replaced": _player.inventory.replace_data(InventoryData.from_dict(_player.inventory.data.to_dict()))
		"moved_away":
			_player.position.x = 500.0
			await _wait_overlap()
		"source_transferred":
			_player.inventory.drop_to_world(rod)
			var other := load("res://character/player/player.tscn").instantiate() as Player
			_host.add_child(other)
			other.set_physics_process(false)
			other.status.process_mode = Node.PROCESS_MODE_DISABLED
			_check(other.inventory.store_item(rod), "另一库存真实接收原鱼竿")
		"source_rebound": ground.instance = _create(ItemTestIds.PROJECT_BASIC_FISHING_ROD)
		"source_reparented":
			var parent := Node2D.new()
			_host.add_child(parent)
			ground.reparent(parent)
		"resource_changed": rod.resource = ItemCreator.get_resource(ItemTestIds.PROJECT_SPINNING_FISHING_ROD)
		"rod_broken": rod.durability = 0.0
		"nest_consumed": nest.present = false
		"external_lock": _player.locks.set_locked(lock_source, ControlLocks.ITEMS, true)
		"target_disabled": nest.process_mode = Node.PROCESS_MODE_DISABLED
		"world_changed":
			_refill_service(_host, [_player])
			var other_world := Node2D.new()
			_host.add_child(other_world)
			_refill_service(other_world, [_player])
			_player.reparent(other_world)
			await _wait_overlap()
		"second_actor":
			var other := load("res://character/player/player.tscn").instantiate() as Player
			_host.add_child(other)
			other.set_physics_process(false)
			other.status.process_mode = Node.PROCESS_MODE_DISABLED
			var second_rod := _create(ItemTestIds.PROJECT_BASIC_FISHING_ROD) as DurabilityItem
			other.inventory.store_item(second_rod)
			await _wait_overlap()
			_check(not nest.fish(other, second_rod, provider.rng) and second_rod.durability == 100.0,
				"等待预留防止第二玩家争抢")
			_player.status.cancel_action()
		"catch_table_changed": nest.catch_table = load("res://environment/objects/fishing/coast_catch.tres")
	var stream := provider.rng.state
	_player.status.tick(4.0)
	_check(_fish_total() == 0 and shown.is_empty() and provider.rng.state == stream,
		"完成复查失败或取消不发鱼 / 结果提示，不掷捕获骰")
	_check(rod.durability == (0.0 if kind == "rod_broken" else 100.0), "失效来源不扣原鱼竿成本")
	if is_instance_valid(nest): _check(nest.present == (kind != "nest_consumed"), "失败完成保留原鱼窝状态")
	if kind == "external_lock":
		_check(not _player.locks.allows(ControlLocks.ITEMS), "结束不解除其他来源的物品锁")
		_player.locks.set_locked(lock_source, ControlLocks.ITEMS, false)

func _case_fish_entry(kind: String) -> void:
	var nest := _fish_nest()
	var rod := _create(ItemTestIds.PROJECT_BASIC_FISHING_ROD) as DurabilityItem
	_player.inventory.store_item(rod)
	var provider := _fishing_provider()
	await _wait_overlap()
	match kind:
		"no_nest", "absent_nest":
			if kind == "no_nest":
				nest.position.x = 500.0
				await _wait_overlap()
			else: nest.present = false
			var shown: Array = []
			_player.message_requested.connect(func(message: String, tone: StringName): shown.append([message, tone]))
			var option := _fish_option(rod)
			_check(option != null, "无鱼窝仍有Fish入口并提供失败提示")
			if option != null: option.action.call()
			_check(rod.durability == 100.0 and not _player.status.action_runner.active and _fish_total() == 0 \
				and shown == [["I don't see any fish nearby.", &"failure"]], "无重叠 / 无鱼鱼窝时零成本")
		"restore":
			nest.present = false
			var state := nest.to_dict()
			nest.present = true
			_check(nest.from_dict(state) and not nest.present, "鱼窝存在状态原子恢复")
			for invalid in [{}, {"present": 1, "kind": 0}, {"present": true, "kind": 1}]:
				_check(not nest.from_dict(invalid) and nest.to_dict() == state, "坏类型或异种状态拒绝且现场不变")
			nest.present = true
			_check(nest.fish(_player, rod, provider.rng), "恢复后鱼窝可再开始")
			_check(not nest.from_dict(state) and nest.present, "活动预留拒绝恢复")
			_player.status.cancel_action()
		"bad_table":
			var table := FishCatchTable.new()
			_check(not table.is_valid() and table.roll(provider.rng) == FishCatchTable.NO_CATCH, "空表安全拒绝")
			table.fish.assign([ItemCreator.get_resource(ItemTestIds.PROJECT_RUFFE)])
			table.weights = PackedFloat32Array([0.0])
			_check(not table.is_valid(), "零权重表拒绝")
			table.weights = PackedFloat32Array([1.0])
			table.fail_chance = NAN
			_check(not table.is_valid(), "非有限失败概率拒绝")
			nest.catch_table = table
			_check(not nest.available() and not nest.fish(_player, rod, provider.rng), "坏表不开始动作或扣成本")
		"ripples":
			nest.tick(3.0)
			_check((nest.get_node("Ripple") as Sprite2D).visible and not (nest.get_node("Marker") as Sprite2D).visible,
				"玩家400像素内每三秒播放鱼影，原标识贴图不作为游戏视觉")
			nest.tick(1.0)
			_check(not (nest.get_node("Ripple") as Sprite2D).visible, "鱼影播完隐藏")
			_player.position.x = 500.0
			nest.tick(3.0)
			_check(not (nest.get_node("Ripple") as Sprite2D).visible, "远距鱼窝不播放鱼影")

func _case_pond_fish(kind: String) -> void:
	var slot := FishNestSlot.new()
	var random := RandomNumberGenerator.new()
	random.seed = 154119
	var stream := random.state
	slot.apply_spawn_rng(random)
	_check(random.state == stream, "池塘鱼源不推进布局随机流")
	_host.add_child(slot)
	slot.set_physics_process(false)
	await get_tree().process_frame
	_check(slot.nest != null and slot.nest.present and slot.get_child_count() == 1, "每个池塘槽位只创建一个有鱼窝")
	var nest := slot.nest
	var shores := [Vector2(150, 480), Vector2(810, 480), Vector2(480, 150), Vector2(480, 810)]
	_check(slot.pond_center == Vector2(480, 480) and shores.has(nest.position), "实际窝位置符合独立池塘中心与四方向岸点")
	match kind:
		"reentry":
			slot.tick(1.0)
			nest.present = false
			slot.tick(60.0)
			_check(not nest.present, "停留不计时再生池塘鱼窝")
			_player.position = slot.pond_center + Vector2(2001, 0)
			slot.tick(1.0)
			_check(not nest.present, "离开后仍无鱼")
			_player.position = slot.pond_center
			slot.tick(1.0)
			_check(nest.present and slot.get_child_count() == 1 and shores.has(nest.position),
				"离开2000再进入重建且不重复节点")
			var old := nest.position
			slot.tick(1.0)
			_check(nest.position == old, "未消费窝不重复选位")
		"boundary":
			_player.position = slot.pond_center
			slot.tick(1.0)
			nest.present = false
			_player.position.x += 2000.0
			slot.tick(1.0)
			_player.position = slot.pond_center
			slot.tick(1.0)
			_check(not nest.present, "恰好2000属于近区，不触发重入")
			_player.position.x += 2000.1
			slot.tick(1.0)
			_player.position = slot.pond_center
			slot.tick(1.0)
			_check(nest.present, "严格超过2000才重新进入")
		"multiple_players":
			var other := load("res://character/player/player.tscn").instantiate() as Player
			_host.add_child(other)
			other.set_physics_process(false)
			other.status.process_mode = Node.PROCESS_MODE_DISABLED
			slot.tick(1.0)
			nest.present = false
			_player.position.x = 5000.0
			slot.tick(1.0)
			_player.position = slot.pond_center
			slot.tick(1.0)
			_check(not nest.present, "有另一所属玩家留在近区不重生")
			other.position.x = 5000.0
			_player.position.x = 5000.0
			slot.tick(1.0)
			_player.position = slot.pond_center
			slot.tick(1.0)
			_check(nest.present, "全部所属玩家离开后允许重入")
		"restore":
			slot.tick(0.4)
			nest.present = false
			var saved := slot.to_dict()
			nest.present = true
			_check(slot.from_dict(saved) and slot.to_dict() == saved, "窝/位置/检查余量/重入状态与随机流全部恢复")
			for bad in [{}, {"present": true}, saved.merged({"position_index": 4}, true), saved.merged({"remaining": NAN}, true)]:
				_check(not slot.from_dict(bad) and slot.to_dict() == saved, "坏恢复记录原子拒绝")
			var detached := FishNestSlot.new()
			_check(detached.from_dict(saved) and detached.to_dict() == saved, "入树前同样可恢复")
			detached.free()
		"spawn_stream":
			var counts := [0, 0, 0, 0]
			for index in range(1000):
				var sample := FishNestSlot.new()
				random.seed = index + 100
				var before := random.state
				sample.apply_spawn_rng(random)
				sample.to_dict()
				_check(random.state == before, "派生始终不改变原流")
				_check(shores.has(sample.nest.position), "每次实际窝位置位于独立四方向水岸")
				var offset := sample.nest.position - Vector2(480, 480)
				var side := (0 if offset.x < 0.0 else 1) if absf(offset.x) > absf(offset.y) else (2 if offset.y < 0.0 else 3)
				counts[side] += 1
				sample.free()
			for count in counts:
				_check(absf(float(count) / 1000 - 0.25) < 0.06, "四岸独立均分统计")
			print("POND_FISH_POSITIONS samples=1000 counts=", counts)
		"reparent":
			nest.present = false
			var saved := slot.to_dict()
			_host.remove_child(slot)
			_host.add_child(slot)
			_check(slot.nest == nest and slot.to_dict() == saved and slot.get_child_count() == 1,
				"离树重入保持状态与唯一鱼窝")
		"freed_player":
			var service := _refill_service(_host, [_player])
			_player.position = slot.pond_center
			slot.tick(1.0)
			nest.present = false
			var saved_stream := slot.rng.state
			_player.free()
			slot.tick(20.0)
			_check(not nest.present and slot.rng.state == saved_stream, "池塘忽略服务中已释放玩家，不重生或推进随机流")
			var replacement := load("res://character/player/player.tscn").instantiate() as Player
			_host.add_child(replacement)
			replacement.position = slot.pond_center + Vector2(2001, 0)
			replacement.set_physics_process(false)
			replacement.status.process_mode = Node.PROCESS_MODE_DISABLED
			service.set_players([replacement])
			slot.tick(1.0)
			replacement.position = slot.pond_center
			slot.tick(1.0)
			_check(nest.present, "替换池塘观察者后正常离开再入重生")
		"no_players":
			_player.set_input_enabled(false)
			var other_world := Node2D.new()
			_host.add_child(other_world)
			var service := _refill_service(other_world, [])
			slot.reparent(other_world)
			slot.tick(1.0)
			nest.present = false
			slot.tick(1000.0)
			_check(not nest.present and service.get("players").is_empty(), "无所属玩家的世界不重生鱼窝")

func _coastal_ground(parent: Node2D) -> Node2D:
	var ground := Node2D.new()
	ground.name = "Ground"
	var source: Node = load("res://environment/ground.tscn").instantiate()
	var sand := source.get_node("SandLayer") as TileMapLayer
	# The fixture keeps only SandLayer, so invoke the same boundary renderer that
	# populates the runtime coastal cells before detaching that layer.
	source.sand_layer = sand
	source.water_layer = source.get_node("WaterLayer") as TileMapLayer
	source._render_boundary()
	sand.owner = null
	source.remove_child(sand)
	ground.add_child(sand)
	source.free()
	parent.add_child(ground)
	return ground

func _case_coastal_deferred_restore(invalid_sand: bool) -> void:
	var surface := _coastal_ground(_host)
	var service := _refill_service(_host, [_player])
	service.set_physics_process(false)
	var control := CoastalFishing.new()
	control.service = service
	service.add_child(control)
	control.set_physics_process(false)
	var unchanged := control.to_dict()
	var sand := surface.get_node("SandLayer") as TileMapLayer
	var missing_cell := sand.local_to_map(Vector2(16290, 9000))
	var tile_source := sand.get_cell_source_id(missing_cell)
	var tile_atlas := sand.get_cell_atlas_coords(missing_cell)
	var tile_alternative := sand.get_cell_alternative_tile(missing_cell)
	_check(tile_source >= 0, "恢复样本的两岸位置最初均为实际沙格")
	if invalid_sand: sand.erase_cell(missing_cell)
	var random := RandomNumberGenerator.new()
	random.seed = 741325
	var saved := {"remaining": 19.5, "rng_seed": str(random.seed), "rng_state": str(random.state),
		"nests": [{"position": [30.0, 4000.0], "present": false}, {"position": [16290.0, 9000.0], "present": true}]}
	var restored := CoastalFishing.new()
	restored.service = service
	var results: Array = []
	if restored.has_signal("restore_finished"):
		restored.connect("restore_finished", func(succeeded: bool): results.append(succeeded))
	_check(restored.from_dict(saved), "入树前接受结构有效的待验证记录")
	_check(restored.get("restore_status") == &"pending", "入树前明确为待验证状态")
	service.add_child(restored)
	restored.set_physics_process(false)
	if invalid_sand:
		_check(results == [false] and restored.get("restore_status") == &"failed", "绑定后不适用记录发布一次失败结果")
		_check(restored.to_dict() == unchanged, "任一沙格缺失时余量、随机源与全部鱼窝均不部分应用")
		if restored.has_method("pending_restore_data"):
			_check(restored.pending_restore_data() == saved, "失败保留完整待恢复记录")
			sand.set_cell(missing_cell, tile_source, tile_atlas, tile_alternative)
			_check(restored.retry_pending_restore() and results == [false, true], "目标地图就绪后显式重试完整应用并发布成功")
	else:
		_check(results == [true] and restored.get("restore_status") == &"applied", "绑定后有效记录发布一次成功结果")
	if not invalid_sand or restored.get("restore_status") == &"applied":
		_check(restored.to_dict() == saved and restored.nests.size() == 2, "成功恢复两岸全部状态而非子集")

func _case_coastal_fish(kind: String) -> void:
	_player.position = Vector2(100, 4000)
	var surface := _coastal_ground(_host)
	var service := _refill_service(_host, [_player])
	service.set_physics_process(false)
	var source_state := service.rng.state
	var coastal := CoastalFishing.for_context(_player)
	_check(coastal != null and coastal.get_parent() == service and coastal.get_child_count() == 0,
		"海岸鱼源属于当前世界战利品服务，首次完整等待才创建鱼窝")
	if coastal == null: return
	coastal.set_physics_process(false)
	_check(CoastalFishing.for_context(_player) == coastal and service.rng.state == source_state,
		"同世界复用唯一服务，初始化不推进战利品流")
	match kind:
		"period":
			coastal.tick(19.75)
			_check(coastal.nests.is_empty() and coastal.remaining == 0.25, "完整二十秒之前无鱼窝")
			coastal.tick(0.25)
			_check(coastal.nests.size() == 1 and coastal.remaining == 20.0, "恰二十秒重建西岸鱼窝")
			var nest := coastal.nests[0]
			_check(nest.global_position.x == 30.0 and absf(nest.global_position.y - 4000.0) <= 100.0,
				"西岸鱼窝处在地图内实际沙带且相对玩家纵向偏移")
			coastal.tick(20.0)
			_check(not nest.is_inside_tree() and coastal.nests.size() == 1 and coastal.nests[0] != nest,
				"下一周期销毁旧窝并重建，不保留叠加鱼窝")
			_player.position.x = 8160.0
			coastal.tick(20.0)
			_check(coastal.nests.is_empty() and coastal.get_child_count() == 0, "玩家远离两岸时到期仅移除旧窝")
		"east":
			_player.position.x = 16220.0
			coastal.tick(20.0)
			_check(coastal.nests.size() == 1 and coastal.nests[0].global_position.x == 16290.0,
				"地图内沙格中心")
			if coastal.nests.size() == 1:
				_check(coastal.nests[0].kind == FishNest.Kind.COAST and coastal.nests[0].catch_table == load("res://environment/objects/fishing/coast_catch.tres"),
					"海岸只采用鲱鱼与鲑鱼的捕获表")
		"boundary":
			for x in [1000.0, 15320.0, -0.1, 16320.0]:
				_player.position.x = x
				coastal.tick(20.0)
				_check(coastal.nests.is_empty(), "恰距边缘1000或地图外不创建鱼窝")
			for x in [999.9, 15320.1, 0.0, 16319.9]:
				_player.position.x = x
				coastal.tick(20.0)
				_check(coastal.nests.size() == 1, "严格距边缘小于1000且地图内有鱼窝")
		"vertical_boundaries":
			for y in [0.0, 16319.9]:
				_player.position.y = y
				for index in range(20):
					coastal.tick(20.0)
					_check(coastal.nests.size() == 1, "地图上下边界仍生成海岸窝")
					if coastal.nests.size() == 1:
						var nest := coastal.nests[0]
						var position := surface.to_local(nest.global_position)
						_check(position.y >= 30.0 and position.y <= 16290.0, "纵坐标夹至地图内沙格半宽")
						var sand := surface.get_node("SandLayer") as TileMapLayer
						_check(sand.get_cell_tile_data(sand.local_to_map(sand.to_local(nest.global_position))) != null,
							"鱼窝实际位于现有SandLayer格子")
		"distribution":
			coastal.rng.seed = 40157
			var counts := {-100.0: 0, 0.0: 0, 100.0: 0}
			for index in range(1000):
				coastal.tick(20.0)
				if coastal.nests.size() != 1:
					_check(false, "每轮仅一海岸窝")
					break
				var offset := coastal.nests[0].global_position.y - 4000.0
				_check(counts.has(offset), "指定纵向偏移候选")
				if counts.has(offset): counts[offset] += 1
			for count in counts.values():
				_check(absf(float(count) / 1000.0 - 1.0 / 3.0) < 0.06, "三个纵向偏移统计等概率")
			_check(service.rng.state == source_state, "千次重建仍不推进战利品流")
			print("COASTAL_FISH_OFFSETS samples=1000 counts=", counts)
		"multiple_players":
			var other := load("res://character/player/player.tscn").instantiate() as Player
			_host.add_child(other)
			other.set_physics_process(false)
			other.status.process_mode = Node.PROCESS_MODE_DISABLED
			other.position = Vector2(16220, 9000)
			service.set_players([_player, other])
			coastal.tick(20.0)
			_check(coastal.nests.size() == 2 and CoastalFishing.for_context(other) == coastal,
				"两岸玩家各一鱼窝且复用一个世界服务")
			other.position = Vector2(50, 9000)
			coastal.tick(20.0)
			_check(coastal.nests.size() == 1 and absf(coastal.nests[0].global_position.y - 9000) <= 100.0,
				"同岸选距边缘最近玩家，无重复海岸鱼窝")
		"freed_player":
			coastal.tick(19.0)
			var saved := coastal.to_dict()
			_player.free()
			coastal.tick(100.0)
			_check(coastal.to_dict() == saved, "忽略服务列表中已释放玩家，冻结余量与随机流")
			var replacement := load("res://character/player/player.tscn").instantiate() as Player
			_host.add_child(replacement)
			replacement.position = Vector2(100, 4000)
			replacement.set_physics_process(false)
			replacement.status.process_mode = Node.PROCESS_MODE_DISABLED
			service.set_players([replacement])
			coastal.tick(1.0)
			_check(coastal.nests.size() == 1, "替换观察者后继续原余量并生成海岸窝")
		"pause_world", "pause_player", "pause_service", "no_players", "dead_player":
			coastal.tick(19.0)
			var saved := coastal.to_dict()
			match kind:
				"pause_world": _host.process_mode = Node.PROCESS_MODE_DISABLED
				"pause_player": _player.process_mode = Node.PROCESS_MODE_DISABLED
				"pause_service": service.process_mode = Node.PROCESS_MODE_DISABLED
				"no_players": service.set_players([])
				"dead_player": _player.status.health = 0.0
			coastal.tick(100.0)
			_check(coastal.to_dict() == saved, "世界/玩家/服务停用或无存活所属玩家冻结海岸周期与随机流")
			_host.process_mode = Node.PROCESS_MODE_INHERIT
			_player.process_mode = Node.PROCESS_MODE_INHERIT
			service.process_mode = Node.PROCESS_MODE_INHERIT
			if kind != "dead_player":
				service.set_players([_player])
				coastal.tick(1.0)
				_check(coastal.nests.size() == 1, "恢复继续原先一秒余量")
		"two_worlds":
			var other_world := Node2D.new()
			other_world.position = Vector2(20000, 0)
			_host.add_child(other_world)
			var other_surface := _coastal_ground(other_world)
			var other := load("res://character/player/player.tscn").instantiate() as Player
			other_world.add_child(other)
			other.position = Vector2(100, 9000)
			other.set_physics_process(false)
			other.status.process_mode = Node.PROCESS_MODE_DISABLED
			var other_service := _refill_service(other_world, [other])
			other_service.set_physics_process(false)
			var second := CoastalFishing.for_context(other)
			second.set_physics_process(false)
			coastal.tick(20.0)
			second.tick(20.0)
			_check(coastal.nests.size() == 1 and second.nests.size() == 1 and second != coastal,
				"嵌套世界各有自己的鱼源，不串玩家")
			_check(second.nests[0].global_position.x == 20030 and other_surface.to_local(second.nests[0].global_position).x == 30.0,
				"非原点世界以Ground局部沙带定位")
			_check(LootProvider.service_for(coastal.nests[0]) == service and LootProvider.service_for(second.nests[0]) == other_service,
				"海岸鱼窝归属正确世界服务")
			_player.position.x = 8160.0
			coastal.tick(20.0)
			_check(coastal.nests.is_empty() and second.nests.size() == 1, "第一世界重建不删除第二世界窝")
		"restore":
			coastal.tick(20.0)
			coastal.nests[0].present = false
			coastal.tick(0.4)
			var saved := coastal.to_dict()
			coastal.tick(20.0)
			_check(coastal.from_dict(saved) and coastal.to_dict() == saved,
				"恢复鱼窝是否有鱼/局部位置/周期余量/随机流")
			for bad in [{}, saved.merged({"remaining": NAN}, true), saved.merged({"remaining": 21.0}, true),
				saved.merged({"nests": [{"position": [8160, 4000], "present": true}]}, true),
				saved.merged({"nests": [saved.nests[0], saved.nests[0]]}, true)]:
				_check(not coastal.from_dict(bad) and coastal.to_dict() == saved, "错误恢复记录原子拒绝")
			var detached := CoastalFishing.new()
			_check(detached.from_dict(saved) and detached.to_dict() == saved, "入树前可保存待恢复记录")
			detached.service = service
			coastal.queue_free()
			await get_tree().process_frame
			service.add_child(detached)
			detached.set_physics_process(false)
			_check(detached.to_dict() == saved, "绑定后应用入树前的原记录，无默认重抽")
		"rebind":
			coastal.tick(20.0)
			var nest := coastal.nests[0]
			service.unbind_world()
			coastal.tick(1.0)
			_check(coastal.nests.is_empty() and not nest.is_inside_tree(), "服务解绑移除旧世界鱼窝")
			service.bind_world(_host, _host, [_player], 9020)
			coastal.tick(19.0)
			_check(coastal.nests.is_empty() and coastal.remaining == 1.0, "重新绑定从完整二十秒周期开始")
			coastal.tick(1.0)
			_check(coastal.nests.size() == 1, "重新绑定后正常创建")
		"reentry":
			coastal.tick(20.0)
			coastal.tick(3.0)
			var saved := coastal.to_dict()
			var nest := coastal.nests[0]
			get_tree().root.remove_child(_host)
			_check(coastal.to_dict() == saved, "暂离树仍保留完整可序列化状态")
			get_tree().root.add_child(_host)
			_check(CoastalFishing.for_context(_player) == coastal and coastal.nests == [nest] and coastal.to_dict() == saved,
				"原世界离树重入保持唯一服务、鱼窝和周期随机状态")
		"cancel_on_rebuild":
			coastal.tick(20.0)
			var nest := coastal.nests[0]
			_player.global_position = nest.global_position
			var rod := _create(ItemTestIds.PROJECT_BASIC_FISHING_ROD) as DurabilityItem
			rod.durability = 37.0
			_player.inventory.store_item(rod)
			var provider := _fishing_provider()
			await _wait_overlap()
			_check(nest.fish(_player, rod, provider.rng), "海岸鱼窝开始真实重叠钓鱼")
			var before := provider.rng.state
			var saved := coastal.to_dict()
			_check(not coastal.from_dict(saved) and _player.status.action_runner.active, "活动预留期间拒绝覆盖存档")
			coastal.tick(20.0)
			_check(not _player.status.action_runner.active and rod.durability == 37.0 and _fish_total() == 0 and provider.rng.state == before,
				"重建销毁预留鱼窝，取消动作并且不扣耐久、不发鱼、不掷捕获骰")
			_player.status.tick(4.0)
			_check(rod.durability == 37.0 and _fish_total() == 0 and coastal.nests.size() == 1,
				"旧动作不可在新鱼窝上完成或重复产出")
		"missing_sand":
			surface.remove_child(surface.get_node("SandLayer"))
			coastal.sand_layer.queue_free()
			coastal.tick(20.0)
			_check(coastal.nests.is_empty(), "缺少实际沙带时保守不生成无来源魚窝")
		"late_bind":
			coastal.queue_free()
			await get_tree().process_frame
			_player._bind_coastal_fishing()
			var rebound := CoastalFishing.for_context(_player)
			_check(rebound != null and rebound != coastal, "玩家可在晚到服务存在后重新绑定")
			rebound.set_physics_process(false)
		"pause_tree":
			coastal.tick(19.0)
			var saved := coastal.to_dict()
			get_tree().paused = true
			coastal.tick(1.0)
			_check(coastal.to_dict() == saved, "全树暂停不会推进海岸周期")
			get_tree().paused = false
			coastal.tick(1.0)
			_check(coastal.nests.size() == 1, "全树恢复保留余量")
		"large_steps":
			var second := CoastalFishing.new()
			second.service = service
			service.add_child(second)
			second.set_physics_process(false)
			coastal.tick(60.5)
			for index in range(3): second.tick(20.0)
			second.tick(0.5)
			_check(coastal.to_dict() == second.to_dict() and coastal.get_child_count() == 1 and second.get_child_count() == 1,
				"大步进和三次完整周期保留相同窝、余量与随机流")
		"stream_replaced":
			coastal.tick(20.0)
			var previous := coastal.nests[0]
			var random := RandomNumberGenerator.new()
			random.seed = service.rng.seed
			service.rng = random
			coastal.tick(1.0)
			_check(coastal.nests.is_empty() and not previous.is_inside_tree() and coastal.remaining == 19.0,
				"随机服务替换即使seed相同也重置原世界鱼源")
			coastal.tick(19.0)
			_check(coastal.nests.size() == 1, "替换后新周期生成鱼窝")
		"different_world_bind":
			coastal.tick(20.0)
			var previous := coastal.nests[0]
			var other_world := Node2D.new()
			other_world.position = Vector2(25000, 0)
			_host.add_child(other_world)
			_coastal_ground(other_world)
			_player.reparent(other_world, false)
			service.reparent(other_world)
			service.bind_world(other_world, other_world, [_player], 9020)
			coastal.tick(20.0)
			_check(not previous.is_inside_tree() and coastal.nests.size() == 1 and coastal.nests[0].global_position.x == 25030.0,
				"服务和玩家换世界后清旧窝并按新地图局部坐标生成")
			_check(LootProvider.service_for(coastal.nests[0]) == service, "重绑后窝仍归属新世界")
		"reserved_service_freed":
			coastal.tick(20.0)
			var nest := coastal.nests[0]
			_player.global_position = nest.global_position
			var rod := _create(ItemTestIds.PROJECT_SPINNING_FISHING_ROD) as DurabilityItem
			rod.durability = 37.0
			_player.inventory.store_item(rod)
			var provider := _fishing_provider()
			await _wait_overlap()
			_check(nest.fish(_player, rod, provider.rng), "旋转鱼竿在海岸窝开始等待")
			var before := provider.rng.state
			service.queue_free()
			await get_tree().process_frame
			_player.status.tick(4.0)
			_check(not _player.status.action_runner.active and rod.durability == 37.0 and _fish_total() == 0 and provider.rng.state == before,
				"所属服务释放取消海岸预留，旋转鱼竿与捕获流无成本")

func _raw_food_provider() -> RawFoodProvider:
	for provider in _player.inventory.item_actions.providers:
		if provider is RawFoodProvider:
			return provider
	_check(false, "玩家注册生食动作提供者")
	return null

func _food_option(item: NumberItem, title: StringName) -> ItemActions.ItemAction:
	for option in _player.inventory.item_actions.create_options(item):
		if option.name == title:
			return option
	return null

func _food_source(project_item_id: int, location: String, quantity := 1) -> NumberItem:
	var item := _create(project_item_id, quantity) as NumberItem
	if location in ["ground", "full"]:
		_host.add_child(WorldItem.create(item))
	else:
		_check(_player.inventory.store_item(item), "存入具名本项目食物")
	return item

func _fixture_fireplace(actor: Node, state: Dictionary) -> Variant:
	return state.target if state.active and actor is Node2D \
		and is_instance_valid(state.target) and actor.global_position.distance_to(state.target.global_position) <= 40.0 else null

func _fireplace_state(provider: RawFoodProvider) -> Dictionary:
	var target := Node2D.new()
	_host.add_child(target)
	var state := {"target": target, "active": true}
	provider.fireplace_query = _fixture_fireplace.bind(state)
	return state

func _infection_seed(infected: bool) -> int:
	var random := RandomNumberGenerator.new()
	for value in range(1, 1000):
		random.seed = value
		if (random.randf() < 0.5) == infected:
			return value
	_check(false, "找到固定种子覆盖感染成功与失败")
	return 0

func _case_raw_food(index: int, location: String, infected: bool) -> void:
	await get_tree().process_frame
	var expected: Array = RAW_FOODS[index]
	var item := _food_source(expected[0], location)
	if location == "ground": await _wait_overlap()
	_player.status.hunger = 40.0
	_player.status.thirst = 40.0
	var notifications: Array = []
	var messages: Array = []
	var log := _player.floating_log as FloatingLog
	log.message_shown.connect(func(message: String, tone: StringName): messages.append([message, tone]))
	_player.status.consumption_finished.connect(func(project_item_id: int, result: ItemUseResult): notifications.append([project_item_id, result]))
	var starts := {"count": 0}
	_player.status.item_use_started.connect(func(_resource: NumberItemResource, _kind: PlayerStatus.ItemUseKind): starts.count += 1)
	var option := _food_option(item, &"Eat raw")
	_check(option != null and _food_option(item, &"Cook") != null and _food_option(item, &"Consume") == null,
		"六种原料有Cook和Eat raw，默认Consume被替换")
	if option == null: return
	var stream := _player.status.survival_rng.state
	option.action.call()
	_check(_player.status.item_use_remaining == 3.0 and item.number == 1, "生吃共享三秒等待，开始不扣物品")
	_check(_player.can_cancel_action(), "生吃允许取消键")
	_player.status.tick(1.0)
	var cancel_event := InputEventAction.new()
	cancel_event.action = &"ui_cancel"
	cancel_event.pressed = true
	_player._unhandled_input(cancel_event)
	_check(not _player.status.action_runner.active, "实际取消键结束生吃等待")
	_player.status.tick(3.0)
	_check(item.number == 1 and notifications.is_empty() and not _player.status.is_sick \
		and _player.status.hunger == 40.0 and _player.status.thirst == 40.0 and _player.status.survival_rng.state == stream,
		"取消键不扣物品、不生效、不感染或推进随机流")
	_player.status.survival_rng.seed = _infection_seed(infected)
	option.action.call()
	_player.take_damage(DamageInfo.new(1.0, DamageInfo.Source.ACID))
	_check(_player.status.action_runner.active, "生吃受击继续等待")
	_player.status.tick(2.75)
	_check(item.number == 1 and notifications.is_empty() and _player.status.hunger == 40.0, "完成前无成本与效果")
	_player.status.tick(0.25)
	_check(item.number == 0 and notifications.size() == 1 and _player.status.is_sick == infected,
		"完成只消费一份、感染按固定源、通知一次")
	_check(_player.status.hunger == 40.0 + expected[2] and _player.status.thirst == 40.0 + expected[3], "营养符合独立期望")
	_check(messages == [["I've eaten Raw steak.", &"info"]], "六种生食完成使用完整固定确认句子")
	_check(not log._messages.is_empty() and log._messages.back().label.label_settings.font_color == Color.YELLOW,
		"生食消费确认使用纯黄")
	if notifications.size() == 1:
		var result := notifications[0][1] as ItemUseResult
		_check(notifications[0][0] == expected[0] and result.hunger_gain == expected[2] \
			and result.thirst_gain == expected[3] and result.infection_applied == infected,
			"消费通知只含具名本项目编号及独立效果")
	option.action.call()
	_player.status.tick(3.0)
	_check(notifications.size() == 1 and starts.count == 2, "耗尽原料的旧选项拒绝，开始音效只随实际开始")

func _case_cook_food(index: int, location: String) -> void:
	var expected: Array = RAW_FOODS[index]
	var provider := _raw_food_provider()
	_fireplace_state(provider)
	if location == "full": _fill_inventory()
	var item := _food_source(expected[0], location)
	if location != "stored": await _wait_overlap()
	var messages: Array = []
	_player.message_requested.connect(func(message: String, tone: StringName): messages.append([message, tone]))
	var notifications := {"count": 0}
	_player.status.consumption_finished.connect(func(_project_item_id: int, _result: ItemUseResult): notifications.count += 1)
	var option := _food_option(item, &"Cook")
	_check(option != null, "原料提供烹饪动作")
	if option == null: return
	option.action.call()
	_check(_player.status.item_use_remaining == 5.0 and item.number == 1 and _player.can_cancel_action(), "五秒烹饪开始零成本且允许取消键")
	_player.status.tick(2.0)
	_check(_player.cancel_current_action(), "烹饪取消键成功")
	_player.status.tick(5.0)
	_check(item.number == 1 and _player.inventory.count_item(expected[1]) == 0 and _ground_items(expected[1]).is_empty(), "取消不损失原料或产出")
	option.action.call()
	_player.take_damage(DamageInfo.new(1.0, DamageInfo.Source.ACID))
	_player.status.tick(4.75)
	_check(_player.status.action_runner.active and item.number == 1, "烹饪受击不取消、最后四分之一秒仍无成本")
	_player.status.tick(0.25)
	_check(item.number == 0 and notifications.count == 0, "烹饪扣一份原料，不发食用统计事件")
	var ground := _ground_items(expected[1])
	_check(_player.inventory.count_item(expected[1]) + _ground_quantity(expected[1]) == 1, "所有鱼与肉的产出符合独立映射且只发一次")
	if location == "full":
		_check(ground.size() == 1 and ground[0].global_position == _player.global_position, "满库存产物落在脚下")
	else:
		_check(ground.is_empty(), "有空间烹饪产物存入库存")
	_check(not messages.is_empty() and messages[-1] == ["I've cooked a steak.", &"success"], "烹饪成功提示")
	option.action.call()
	_player.status.tick(5.0)
	_check(_player.inventory.count_item(expected[1]) + _ground_quantity(expected[1]) == 1, "耗尽原料的旧选项不重复产出")

func _case_no_fireplace(index: int) -> void:
	var item := _food_source(RAW_FOODS[index][0], "stored")
	var messages: Array = []
	_player.message_requested.connect(func(message: String, tone: StringName): messages.append([message, tone]))
	var option := _food_option(item, &"Cook")
	_check(option != null, "缺篝火仍可选择Cook查看失败原因")
	if option == null: return
	option.action.call()
	_check(item.number == 1 and not _player.status.action_runner.active and messages == [["I need an active fireplace for that.", &"failure"]],
		"未注册点燃篝火查询时零成本失败提示")
	_player.inventory.item_actions._consume(item)
	_check(item.number == 1 and not _player.status.action_runner.active, "直接普通消费入口不能绕过专用动作")

func _case_fish_fillet(project_item_id: int) -> void:
	await get_tree().process_frame
	var item := _food_source(project_item_id, "stored")
	_player.status.health = 40.0
	_player.status.hunger = 40.0
	_player.status.thirst = 40.0
	var notifications: Array = []
	_player.status.consumption_finished.connect(func(id: int, result: ItemUseResult): notifications.append([id, result]))
	var messages: Array = []
	var log := _player.floating_log as FloatingLog
	log.message_shown.connect(func(message: String, tone: StringName): messages.append([message, tone]))
	var option := _food_option(item, &"Consume")
	_check(option != null and _food_option(item, &"Cook") == null and _food_option(item, &"Eat raw") == null, "两种熟鱼片沿用普通消费")
	if option == null: return
	option.action.call()
	_check(_player.status.item_use_remaining == 3.0, "熟鱼片等待三秒")
	_player.status.tick(3.0)
	_check(notifications.size() == 1 and not _player.status.is_sick, "熟鱼片不感染且一次通知")
	_check(messages == [["I've used Cooked steak.", &"info"]], "两种熟鱼片消费确认使用完整指定句子")
	if not log._messages.is_empty():
		_check(log._messages.back().label.label_settings.font_color == Color.YELLOW, "熟鱼片消费提示为纯黄")
	if notifications.size() == 1:
		var result := notifications[0][1] as ItemUseResult
		_check(notifications[0][0] == project_item_id and result.health_gain == 15.0 and result.hunger_gain == 50.0 and result.thirst_gain == 10.0,
			"大小鱼片独立期望同为生命15、饥饿50、口渴10")

func _case_cooked_meat(project_item_id: int) -> void:
	await get_tree().process_frame
	var item := _food_source(project_item_id, "stored")
	_player.status.health = 40.0
	_player.status.hunger = 40.0
	_player.status.thirst = 40.0
	var messages: Array = []
	var notifications: Array = []
	var log := _player.floating_log as FloatingLog
	log.message_shown.connect(func(message: String, tone: StringName): messages.append([message, tone]))
	_player.status.consumption_finished.connect(func(id: int, result: ItemUseResult): notifications.append([id, result]))
	var option := _food_option(item, &"Consume")
	_check(option != null, "熟肉提供普通消费")
	if option == null: return
	option.action.call()
	_check(_player.status.item_use_remaining == 3.0 and not _player.can_cancel_action(), "熟肉使用三秒普通消费权限")
	_player.status.tick(3.0)
	_check(item.number == 0 and notifications.size() == 1 and notifications[0][0] == project_item_id,
		"熟肉消费一份并仅通知实际项目物品编号")
	_check(messages == [["I've used Cooked steak.", &"info"]], "两种熟肉完成使用完整固定确认句子")
	_check(not log._messages.is_empty() and log._messages.back().label.label_settings.font_color == Color.YELLOW,
		"熟肉消费确认使用纯黄")

func _case_raw_food_unavailable(kind: String, cooking: bool) -> void:
	var provider := _raw_food_provider()
	if cooking: _fireplace_state(provider)
	var location := "ground" if kind.begins_with("source_") else "stored"
	var item := _food_source(ItemTestIds.PROJECT_HERRING, location, 2)
	var ground := _ground_items(ItemTestIds.PROJECT_HERRING)[0] if location == "ground" else null
	if location == "ground": await _wait_overlap()
	var notifications := {"count": 0}
	_player.status.consumption_finished.connect(func(_id: int, _result: ItemUseResult): notifications.count += 1)
	var option := _food_option(item, &"Cook" if cooking else &"Eat raw")
	_check(option != null, "失效夹具开始前有动作")
	if option == null: return
	if kind == "synchronous_cancel":
		_player.control_permission_changed.connect(func():
			if _player.status.action_runner.active: _player.status.cancel_action())
	option.action.call()
	var lock_source := RefCounted.new()
	match kind:
		"source_freed":
			ground.queue_free()
			await get_tree().process_frame
		"source_rebound": ground.instance = _create(ItemTestIds.PROJECT_HERRING)
		"source_reparented":
			var parent := Node2D.new()
			_host.add_child(parent)
			ground.reparent(parent)
		"source_transferred":
			var other := load("res://character/player/player.tscn").instantiate() as Player
			_host.add_child(other)
			other.set_physics_process(false)
			other.status.process_mode = Node.PROCESS_MODE_DISABLED
			_check(other.inventory.store_item(item), "另一玩家接收原料")
		"data_replaced": _player.inventory.replace_data(InventoryData.from_dict(_player.inventory.data.to_dict()))
		"resource_changed": item.resource = ItemCreator.get_resource(ItemTestIds.PROJECT_SALMON)
		"stack_changed": item.number = 1
		"external_lock": _player.locks.set_locked(lock_source, ControlLocks.ITEMS, true)
		"death": _player.status.health = 0.0
		"actor_reparented":
			var parent := Node2D.new()
			_host.add_child(parent)
			_player.reparent(parent)
		"actor_freed":
			_player.free()
			_check(item.number == 2 and notifications.count == 0, "玩家释放取消等待、原料保留且无通知")
			return
		"provider_removed": _player.inventory.item_actions.unregister_provider(&"raw_food")
	var stream := _player.status.survival_rng.state
	_player.status.tick(5.0)
	_check(item.number == (1 if kind == "stack_changed" else 2) and notifications.count == 0 and not _player.status.is_sick \
		and _player.status.survival_rng.state == stream and _player.inventory.count_item(ItemTestIds.PROJECT_SMALL_FISH_FILLET) == 0,
		"失效完成不消费原料、发效果、感染或烹饪产物")
	if kind == "external_lock":
		_check(not _player.locks.allows(ControlLocks.ITEMS), "结束保留其它来源锁")
		_player.locks.set_locked(lock_source, ControlLocks.ITEMS, false)

func _case_cook_unavailable(kind: String) -> void:
	var provider := _raw_food_provider()
	var state := _fireplace_state(provider)
	var item := _food_source(ItemTestIds.PROJECT_SALMON, "stored")
	var option := _food_option(item, &"Cook")
	if kind in ["different_world", "invalid_result", "freed_query_result"]:
		if kind == "invalid_result": provider.fireplace_query = func(_actor: Node): return &"invalid_fireplace"
		elif kind == "freed_query_result":
			state.target.free()
			provider.fireplace_query = func(_actor: Node): return state.target
		else:
			_refill_service(_host, [_player])
			var other_world := Node2D.new()
			_host.add_child(other_world)
			_refill_service(other_world, [])
			state.target.reparent(other_world)
		option.action.call()
		_check(not _player.status.action_runner.active and item.number == 1, "无效查询或其它世界目标不启动")
		return
	var query_owner := FireplaceQuery.new()
	if kind == "query_owner_freed":
		_host.add_child(query_owner)
		query_owner.target = state.target
		provider.fireplace_query = query_owner.find
	else: query_owner.free()
	option.action.call()
	_check(_player.status.action_runner.active, "篝火条件满足时开始五秒等待")
	match kind:
		"extinguished": state.active = false
		"out_of_reach": _player.position.x = 100.0
		"target_freed":
			state.target.queue_free()
			await get_tree().process_frame
		"target_reparented":
			var parent := Node2D.new()
			_host.add_child(parent)
			state.target.reparent(parent)
		"query_replaced": provider.fireplace_query = func(_actor: Node): return state.target
		"query_owner_freed": query_owner.free()
		"target_disabled": state.target.process_mode = Node.PROCESS_MODE_DISABLED
	_player.status.tick(5.0)
	_check(item.number == 1 and _player.inventory.count_item(ItemTestIds.PROJECT_BIG_FISH_FILLET) == 0,
		"篝火查询和原目标完成复查失败不扣成本")

func _case_raw_infection_distribution() -> void:
	_player.status.survival_rng.seed = 882367
	var infected := 0
	for index in range(1000):
		_player.status.cure_infection()
		var item := _food_source(ItemTestIds.PROJECT_RUFFE, "stored")
		_player.status.hunger = 40.0
		_player.status.thirst = 40.0
		_food_option(item, &"Eat raw").action.call()
		_player.status.tick(3.0)
		if _player.status.is_sick: infected += 1
	_check(absf(float(infected) / 1000.0 - 0.5) < 0.05, "真实生吃完成感染率50%的固定种子统计")
	print("RAW_FOOD_INFECTION samples=1000 infected=%d" % infected)


