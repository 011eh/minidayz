extends Node

const Support = preload("res://dev_res/verify/verify_support.gd")
const TABLE = preload("res://loot/loot_tables.tres")
const PLAYER_SCENE := "res://character/player/player.tscn"
const UI_SCENE := "res://gui/inventory_ui.tscn"
const ANCHOR_SOURCE_ROOT := "res://origin/others/文档/datajs_export/"
const SAMPLE_COUNT := 1000
const PROJECT_PROTECTIVE_CASE := 21 # 本项目物品 id 21：防护箱（Protective Case）。
const FIXTURE_POOL := &"fixture"
const EXPECTED_SPAWN_CHANCES := {
	LootTable.FOOD: 4.0 / 5.0, LootTable.HOUSEHOLD: 1.0 / 3.0,
	LootTable.CLOTHING: 0.5, LootTable.GENERAL: 0.5,
	LootTable.TOOLS: 0.75, LootTable.MEDICAL: 2.0 / 3.0,
	LootTable.LARGE_GENERAL: 0.75, LootTable.POLICE_AMMO: 1.0 / 3.0,
	LootTable.ADVANCED_MILITARY: 0.5, LootTable.FARM: 0.75,
	LootTable.MILITARY: 0.8, LootTable.POLICE_EQUIPMENT: 0.8,
	LootTable.LARGE_HOUSEHOLD: 0.5, LootTable.SUPERMARKET: 0.8,
	LootTable.RARE_MILITARY: 0.8, LootTable.SMALL_MISC: 0.75,
	LootTable.VENDING: 1.0 / 99.0, LootTable.ARMORY: 0.5,
	LootTable.GUN_RACK: 1.0, LootTable.HOUSEHOLD_VARIANT: 1.0 / 3.0,
	LootTable.ELITE_MILITARY: 0.5, LootTable.BUNKER_SUPPLIES: 1.0,
	LootTable.BUNKER_EQUIPMENT: 1.0, LootTable.BUNKER_SPECIAL: 1.0, LootTable.VEHICLE_CIVILIAN: 0.5,
	LootTable.VEHICLE_UTILITY: 0.5, LootTable.VEHICLE_POLICE: 0.5,
	LootTable.HUNTER_WEAPONS: 1.0, LootTable.HUNTER_SUPPLIES: 1.0,
	LootTable.HUNTER_MEAT: 1.0,
}
const EXPECTED_AMMO := {
	"5.45x39_ammo": Vector2i(15, 20), "5.56x45_ammo": Vector2i(15, 20),
	"7.62_ammo": Vector2i(5, 15), "7.62x39_ammo": Vector2i(10, 20),
	"9mm_ammo": Vector2i(10, 25), "9x18_ammo": [10, 15, 20],
	"9x39_ammo": [15, 20, 25], "12cal_ammo": Vector2i(8, 12),
	".22lr_ammo": [10, 15, 20, 25], ".45_acp_ammo": Vector2i(10, 20),
	".357_ammo": Vector2i(10, 17), "crafted_arrow": [1, 2, 3, 4, 5],
	"composite_arrow": [2, 3, 4, 5],
}
const EXPECTED_MAGAZINES := {
	"improvised_bow": 0, "crossbow": 1, "ak-74": 30, "akm": 30, "aks74u": 30,
	"aug": 30, "bizon": 30, "izh-43": 2, "fn_cal": 20, "groza": 30, "l85": 30,
	"m4_carbine": 30, "madsen": 20, "mosin": 5, "mp5k": 30, "remington_870": 6,
	"repeater": 7, "rpk": 40, "saiga-12": 8, "sks": 10, "sporter_22": 30,
	"sv-98": 10, "svd": 10, "ump-45": 30, "vss": 20, "amphibia": 10,
	"kolt_1911": 7, "fnx-45": 15, "glock": 15, "mac-10": 20, "magnum": 6,
	"pb": 8, "pm": 8, "rare_kolt_1911": 7, "sawed_izh-43": 2,
	"sawed_repeater": 7, "sawed_mosin": 5,
}
const TREE_YIELDS := {
	"tree_leaves_1": [1, 2, 0], "tree_leaves_2": [1, 2, 1],
	"tree_leaves_3": [2, 1, 0], "tree_leaves_4": [2, 2, 0],
	"tree_pine_1": [2, 0, 0], "tree_pine_2": [2, 0, 0],
}

var _log: Support.EngineLog
var _cases: Array[Dictionary] = []
var _case_name := ""
var _case_failed := false
var _host: Node2D
var _service: LootService
var _player: Player
var _created: Array[Item] = []

func run(args: Dictionary, engine_log: Support.EngineLog) -> Dictionary:
	_log = engine_log
	_register_cases()
	var config := [GameConfig.map_seed, GameConfig.level]
	var cases := 0
	var failed := 0
	for entry in _cases:
		if args.has("--case") and not args["--case"] in entry.name:
			continue
		cases += 1
		_case_name = entry.name
		_case_failed = false
		_created.clear()
		_host = Node2D.new()
		_host.name = "LootFixture"
		_host.add_to_group(&"entities_root")
		get_tree().root.add_child(_host)
		_service = LootService.new()
		_service.table = TABLE.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as LootTable
		var fixture := TABLE.pools[LootTable.VENDING].duplicate(true) as LootPool
		fixture.key = FIXTURE_POOL
		fixture.spawn_chance = 1.0
		_service.table.pools[FIXTURE_POOL] = fixture
		_host.add_child(_service)
		_service.process_mode = Node.PROCESS_MODE_DISABLED
		_player = _add_player(_host)
		_service.bind_world(_host, _host, [_player], 73)
		await entry.callback.call()
		_release_inputs()
		_host.queue_free()
		await _frames(2)
		if is_instance_valid(_service):
			_service.queue_free()
		await _frames(2)
		ItemTestWorld.clear_created(_created)
		for event in _log.take_events():
			if event.type != Logger.ERROR_TYPE_WARNING:
				_check(false, "ENGINE " + event.message)
		if _case_failed:
			failed += 1
		print("CASE=%s RESULT=%s" % [_case_name, "FAIL" if _case_failed else "PASS"])
	GameConfig.map_seed = config[0]
	GameConfig.level = config[1]
	if cases == 0:
		print("FAIL 没有匹配的战利品用例")
		failed += 1
	return {"cases": cases, "failed": failed}

func _register_cases() -> void:
	for pool_id in TABLE.pools:
		_add("loot/pool_" + String(pool_id).to_upper(), _case_pool.bind(pool_id))
	for name in EXPECTED_AMMO:
		_add("loot/ammo_" + name, _case_ammo.bind(name))
	for name in EXPECTED_MAGAZINES:
		_add("loot/weapon_" + name, _case_weapon.bind(name))
	for pool_id in [LootTable.BUNKER_SUPPLIES, LootTable.BUNKER_EQUIPMENT, LootTable.BUNKER_SPECIAL]:
		_add("loot/bundle_" + String(pool_id).to_upper(), _case_bundle.bind(pool_id))
	_add("loot/portioned_food_and_water", _case_portions)
	_add("loot/search_once_and_closed_refresh", _case_search)
	_add("loot/refresh_distance_period_and_nearest_player", _case_refresh)
	_add("loot/cull_inclusive_boundary_and_nearest_player", _case_cull)
	_add("loot/pickup_redrop_reentry_and_weak_cleanup", _case_lifecycle)
	_add("loot/two_worlds_and_active_child_scene", _case_world_scopes)
	_add("loot/service_handoff_keeps_single_tracker", _case_service_handoff)
	_add("loot/collision_clearance_preserves_random_stream", _case_clearance)
	_add("loot/anchor_manifest_and_negative_coverage", _case_anchors)
	for name in TREE_YIELDS:
		_add("loot/tree_" + name, _case_tree.bind(name))
	for vehicle_name in ["car_regular", "car_regular_vert", "car_police_vert", "car_van", "car_hatch"]:
		_add("loot/vehicle_appearance_" + vehicle_name, _case_vehicle_appearance.bind(vehicle_name))
	_add("loot/vehicle_search_shapes", _case_vehicle_search_shapes)
	for same_player in [false, true]:
		_add("loot/card_context_same_player_%s" % same_player, _case_card_context.bind(same_player))
	for lock_kind in ["consume", "death", "disabled"]:
		_add("loot/saved_action_lock_" + lock_kind, _case_action_lock.bind(lock_kind))
	_add("loot/main_world_search_walk_and_pickup", _case_main)
	for pool_id in EXPECTED_SPAWN_CHANCES:
		_add("loot/loot_rules_spawn_gate_gate_" + String(pool_id).to_upper(), _case_gate.bind(pool_id))
	for vehicle_name in ["car_regular", "car_van", "car_police_vert"]:
		_add("loot/loot_rules_spawn_gate_vehicle_gate_" + vehicle_name, _case_vehicle_gate.bind(vehicle_name))
	_add("loot/loot_rules_spawn_gate_failed_gate_preserves_previous", _case_gate_miss)
	_add("loot/loot_rules_spawn_gate_direct_spawning_ignores_gate", _case_direct_spawn)
	_add("loot/loot_rules_spawn_gate_empty_initial_spawn_is_processed", _case_empty_initial_spawn)
	_add("loot/loot_rules_search_reset_hunter_once_across_three_cycles", _case_hunter_once)
	for vehicle_name in ["car_regular", "car_regular_vert", "car_police_vert", "car_van", "car_hatch"]:
		_add("loot/loot_rules_search_reset_vehicle_requires_search_after_reset_" + vehicle_name, _case_vehicle_reset.bind(vehicle_name))
	for source in ["untracked_number", "untracked_weapon", "untracked_gear", "inventory_drop"]:
		_add("loot/loot_rules_ground_cull_cull_" + source, _case_untracked_cull.bind(source))
	_add("loot/loot_rules_ground_cull_protective_case_exemption", _case_protective_case)
	_add("loot/loot_rules_ground_cull_shelter_overlap_and_scope", _case_cull_shelter)
	for state in ["intact", "damaged", "roof_overhang", "destroyed", "removed", "foreign", "ungrouped"]:
		_add("loot/ground_cull_real_tent_" + state, _case_tent_cull.bind(state))
	_add("loot/loot_rules_initial_values_skip_loot_initialization", _case_skip_loot_values)
	_add("loot/loot_rules_initial_values_default_matches_explicit_initialization", _case_default_loot_values)
	_add("loot/loot_rules_farmer_bonus_farmer_ammo_bonus_entry", _case_farmer_bonus)
	_add("loot/loot_rules_region_distance_rare_and_region_distance_boundaries", _case_region_distance)

func _add(name: String, callback: Callable) -> void:
	_cases.append({"name": name, "callback": callback})

func _frames(count := 3) -> void:
	for frame in range(count):
		await get_tree().physics_frame
		await get_tree().create_timer(0.0, true, true, true).timeout

func _check(condition: bool, message: String) -> void:
	if not condition:
		_case_failed = true
		print("FAIL case=%s %s" % [_case_name, message])

func _rng(seed_value: int) -> RandomNumberGenerator:
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	return random

func _create(project_item_id: int) -> Item:
	var item := ItemCreator.create_item_from_id(project_item_id)
	_created.append(item)
	return item

func _add_player(parent: Node2D, at_position := Vector2.ZERO) -> Player:
	var player := load(PLAYER_SCENE).instantiate() as Player
	player.position = at_position
	parent.add_child(player)
	player.inventory.world_root = parent
	player.item_drop_target.register_ground_item = _service.register_ground_item
	player.set_physics_process(false)
	player.status.process_mode = Node.PROCESS_MODE_DISABLED
	player.get_node("Camera2D").enabled = false
	return player

func _ui_for(player: Player) -> InventoryUI:
	var canvas := CanvasLayer.new()
	_host.add_child(canvas)
	var ui := load(UI_SCENE).instantiate() as InventoryUI
	canvas.add_child(ui)
	ui.setup(player)
	ui.hide()
	return ui

func _point(parent: Node2D, pos: Vector2, searched := false, pool_id := FIXTURE_POOL) -> LootPoint:
	var point := LootPoint.new()
	point.auto_register = false
	point.spawn_on_ready = false
	point.requires_search = searched
	point.pool = _service.table.pools[pool_id]
	point.spawn_radius = 0.0
	point.position = pos
	parent.add_child(point)
	_service.register_point(point)
	return point

func _probabilities(spec: Variant) -> Dictionary:
	var probabilities := {}
	if spec is Vector2i:
		for value in range(spec.x, spec.y + 1):
			probabilities[value] = (0.5 if value in [spec.x, spec.y] else 1.0) / float(spec.y - spec.x)
	else:
		for value in spec:
			probabilities[value] = probabilities.get(value, 0.0) + 1.0 / spec.size()
	return probabilities

func _distribution(observed: Dictionary, probabilities: Dictionary, count: int, label: String) -> void:
	var chi_squared := 0.0
	for value in observed:
		_check(probabilities.has(value), label + " 出现期望集合外的值：" + str(value))
	for value in probabilities:
		var expected: float = probabilities[value] * count
		var difference := float(observed.get(value, 0)) - expected
		chi_squared += difference * difference / expected
	var degrees := probabilities.size() - 1
	var limit := maxf(16.0, degrees + 6.0 * sqrt(2.0 * degrees))
	_check(chi_squared <= limit, "%s 分布 chi2=%.3f limit=%.3f" % [label, chi_squared, limit])
	print("DISTRIBUTION=%s samples=%d chi2=%.3f limit=%.3f" % [label, count, chi_squared, limit])

func _case_pool(pool_id: StringName) -> void:
	var first := _rng(1307 + _sample_seed_offset(pool_id))
	var second := _rng(1307 + _sample_seed_offset(pool_id))
	var observed := {}
	for sample in range(SAMPLE_COUNT):
		var project_item_id := TABLE.roll(TABLE.pools[pool_id], first)
		_check(project_item_id == TABLE.roll(TABLE.pools[pool_id], second), "固定种子重复抽取必须逐次一致")
		_check(project_item_id in TABLE.pools[pool_id].weighted_item_ids, "抽取必须属于池")
		observed[project_item_id] = observed.get(project_item_id, 0) + 1
	_distribution(observed, _probabilities(Array(TABLE.pools[pool_id].weighted_item_ids)), SAMPLE_COUNT, String(pool_id).to_upper())
	_check(TABLE.roll(TABLE.pools[pool_id], null) == -1 and TABLE.roll(null, first) == -1, "缺少随机源 / 无效池返回空结果")

func _case_ammo(name: String) -> void:
	var resource := load("res://item/res/number_item/%s.tres" % name) as NumberItemResource
	var random := _rng(2307 + resource.id)
	var observed := {}
	for sample in range(SAMPLE_COUNT):
		var item := _create(resource.id) as NumberItem
		_service.apply_spawn_values(item, random)
		observed[item.number] = observed.get(item.number, 0) + 1
		ItemTestWorld.dispose(item)
	_distribution(observed, _probabilities(EXPECTED_AMMO[name]), SAMPLE_COUNT, "本项目物品 id %d（%s）数量" % [resource.id, resource.item_name])

func _case_weapon(name: String) -> void:
	var resource := load("res://item/res/ranged_weapon/%s.tres" % name) as RangedWeaponResource
	var random := _rng(3307 + resource.id)
	var wear_counts := {}
	var round_counts := {}
	for sample in range(SAMPLE_COUNT):
		var item := _create(resource.id) as RangedWeapon
		_service.apply_spawn_values(item, random)
		wear_counts[int(item.durability)] = wear_counts.get(int(item.durability), 0) + 1
		var rounds := item.get_round_count()
		round_counts[rounds] = round_counts.get(rounds, 0) + 1
		_check(rounds <= resource.mag_size, "生成弹仓不得超过本项目弹匣容量")
		if item.round != null:
			_check(item.round.get_item_id() == resource.ammo_types[0].id and ItemTestWorld.parent(item.round) == null, "已装弹药属于弹仓而非地面")
		ItemTestWorld.dispose(item)
	var durability_choices := [25, 25, 50, 50, 75, 100]
	if name in ["improvised_bow", "madsen"]:
		durability_choices = [100]
	elif name in ["rare_kolt_1911", "mac-10"]:
		durability_choices = [50, 50, 75, 100]
	_distribution(wear_counts, _probabilities(durability_choices), SAMPLE_COUNT, resource.item_name + "耐久")
	var loaded := {0: 1.0}
	if name == "crossbow":
		loaded = {0: 0.5, 1: 0.5}
	elif name != "improvised_bow":
		loaded = {0: 0.5}
		var limit: int = EXPECTED_MAGAZINES[name]
		for value in range(limit + 1):
			var clamped := mini(value, resource.mag_size)
			loaded[clamped] = loaded.get(clamped, 0.0) + (0.5 if value in [0, limit] else 1.0) / float(limit) * 0.5
	_distribution(round_counts, loaded, SAMPLE_COUNT, resource.item_name + "弹仓")

func _case_bundle(pool_id: StringName) -> void:
	var random := _rng(4307 + _sample_seed_offset(pool_id))
	var reference := _rng(4307 + _sample_seed_offset(pool_id))
	for sample in range(SAMPLE_COUNT):
		var choices: Array[LootBundle] = TABLE.pools[pool_id].bundle_choices
		var expected_index := choices[reference.randi_range(0, choices.size() - 1)]
		var expected := PackedInt32Array()
		for bundle in TABLE.pools[pool_id].bundles:
			if bundle == expected_index:
				expected = bundle.project_item_ids
		_check(TABLE.roll_bundle(TABLE.pools[pool_id], random) == expected and not expected.is_empty(), "组合抽取保留组合与选择权重")
	if pool_id == LootTable.BUNKER_EQUIPMENT:
		_check(TABLE.pools[pool_id].bundles.size() == 22 and TABLE.pools[pool_id].bundle_choices.size() == 21, "不可达装备组合保留数据但不进入选择集合")

func _case_portions() -> void:
	var mre_resource := load("res://item/res/status_item/mre_ration_1.tres") as StatusItemResource
	var mre := WorldItem.data_of(_service.spawn_item_at(Vector2(20, 0), mre_resource.id, _host)) as NumberItem
	_check(mre.number == 1 and mre.food_remaining == 100.0, "口粮份量初值不能变成一百件口粮")
	for project_item_id in [ItemTestIds.PROJECT_WATER_BOTTLE, ItemTestIds.PROJECT_CANTEEN]:
		var observed := {}
		var random := _rng(5307 + project_item_id)
		for sample in range(SAMPLE_COUNT):
			var item := _create(project_item_id) as NumberItem
			_service.apply_spawn_values(item, random)
			_check(item.number == 1, "水容器水量不能变成物品数量")
			observed[int(item.water_remaining)] = observed.get(int(item.water_remaining), 0) + 1
			ItemTestWorld.dispose(item)
		_distribution(observed, _probabilities([0, 25, 50, 75, 100]), SAMPLE_COUNT, "水容器剩余水量")

func _case_search() -> void:
	var container := Node2D.new()
	_host.add_child(container)
	var first := _point(container, Vector2(2200, 0), true)
	var second := _point(container, Vector2(2220, 0), true)
	var search := SearchableInteraction.new()
	container.add_child(search)
	_service.tick(LootService.RESPAWN_TIME * 2.0)
	_check(_service.metrics(_host).ground_items == 0 and not first.revealed, "未搜容器跨周期仍不揭示")
	search.interact(_player)
	var first_item := WorldItem.data_of(first.get_spawned_item())
	var second_item := WorldItem.data_of(second.get_spawned_item())
	_check(first_item != null and second_item != null and search.is_searched(), "首次搜索触发全部锚点")
	search.interact(_player)
	_check(WorldItem.data_of(first.get_spawned_item()) == first_item and WorldItem.data_of(second.get_spawned_item()) == second_item \
		and _service.metrics(_host).ground_items == 2, "重复交互不重复出货")
	_check(not search.can_interact(), "已搜交互区域退出拾取目标集合")
	_service.tick(LootService.RESPAWN_TIME)
	_check(WorldItem.data_of(first.get_spawned_item()) != first_item and WorldItem.data_of(second.get_spawned_item()) != second_item, "已揭示锚点远离玩家后周期重刷")
	await _frames()
	_check(_service.metrics(_host).ground_items == 2, "替换旧掉落后保留每点一件")

func _case_refresh() -> void:
	_service.table.pools[LootTable.RARE_MILITARY].spawn_chance = 1.0
	var point := _point(_host, Vector2(1000, 0), false, LootTable.RARE_MILITARY)
	var initial := WorldItem.data_of(point.respawn(_service.rng_for(point)))
	_service.tick(1479.5)
	_check(WorldItem.data_of(point.get_spawned_item()) == initial and _service.metrics(_host).cycles == 0, "完整周期前不刷新")
	_service.tick(0.5)
	_check(WorldItem.data_of(point.get_spawned_item()) == initial and _service.metrics(_host).cycles == 1, "恰好一千像素不重刷")
	point.position.x = 1000.1
	var near_player := _add_player(_host, Vector2(1000.1, 0))
	_service.bind_world(_host, _host, [_player, near_player], 73)
	_service.tick(1480.0)
	_check(WorldItem.data_of(point.get_spawned_item()) == initial, "最近的所属玩家保护刷新点")
	near_player.position.x = 3000
	_service.tick(1480.0)
	_check(WorldItem.data_of(point.get_spawned_item()) != initial, "超过一千像素后允许重刷")
	_service.tick(1480.0 * 2.0 + 7.0)
	_check(_service.metrics(_host).cycles == 4, "大步进处理每个完整周期并保留余量")
	_service.tick(1473.0)
	_check(_service.metrics(_host).cycles == 5, "累计周期余量正确")
	var before: int = _service.metrics(_host).cycles
	_service.tick(NAN)
	_service.tick(-1.0)
	_check(_service.metrics(_host).cycles == before, "非有限或负步长无副作用")
	await _frames()
	_check(_service.metrics(_host).ground_items == 1, "连续刷新不积累同点旧物")

func _case_cull() -> void:
	var inside := _service.spawn_item_at(Vector2(1499.9, 0), ItemTestIds.PROJECT_ROPE, _host)
	var boundary := _service.spawn_item_at(Vector2(1500, 0), ItemTestIds.PROJECT_ROPE, _host)
	var protected := _service.spawn_item_at(Vector2(3000, 0), ItemTestIds.PROJECT_ROPE, _host)
	var other := _add_player(_host, Vector2(3000, 0))
	_service.bind_world(_host, _host, [_player, other], 73)
	_service.tick(1480.0)
	_check(not inside.is_queued_for_deletion() and boundary.is_queued_for_deletion() \
		and not protected.is_queued_for_deletion(), "回收包含一千五百像素边界并使用最近玩家")
	await _frames()
	_check(not is_instance_valid(boundary) and _service.metrics(_host).ground_items == 2, "回收真正释放节点并解除登记")

func _case_lifecycle() -> void:
	var point := _point(_host, Vector2(2200, 0))
	var first := WorldItem.data_of(point.respawn(_service.rng_for(point)))
	_check(_player.inventory.store_item(first), "生成物品可进入实际库存")
	await _frames()
	_check(WorldItem.data_of(point.get_spawned_item()) == null and _service.metrics(_host).ground_items == 0, "拾取解除锚点和地面登记")
	_service.tick(1480.0)
	_check((first != null and not ItemTestWorld.removed(first)) and PlayerInventory.get_inventory_owner(first) == _player.inventory, "重刷不删除已拾物品")
	_player.inventory.drop_to_world(first)
	await _frames()
	var dropped_node := ItemTestWorld.find(first)
	_check(dropped_node != null, "重丢必须创建真实地面节点")
	_check(_service.metrics(_host).ground_items == 2, "拾取后的再次掉落恢复地面登记")
	ItemTestWorld.set_position(first, Vector2(2000, 0), true)
	_service.tick(1480.0)
	await _frames()
	_check(not is_instance_valid(dropped_node), "重丢的地面物也按距离回收并实际释放")
	var current := WorldItem.data_of(point.get_spawned_item())
	var current_node := point.get_spawned_item()
	get_tree().root.remove_child(_host)
	await _frames()
	_service.tick(1480.0)
	get_tree().root.add_child(_host)
	await _frames()
	_service.register_point(point)
	_check(WorldItem.data_of(point.get_spawned_item()) == current, "整个世界离树重入保留锚点与旧物关联")
	_service.tick(1480.0)
	await _frames()
	_check(not is_instance_valid(current_node) and _service.metrics(_host).ground_items == 1, "重入后远处重刷释放原节点，不留下双份旧物")
	point.free()
	var last := _host.find_children("*", "WorldItem", false, false)
	for item in last:
		item.free()
	_check(_service.metrics(_host).points == 0 and _service.metrics(_host).ground_items == 0, "实际释放后锚点登记与地面分组统计全部清理")

func _case_world_scopes() -> void:
	var primary := _service
	var first_point := _point(_host, Vector2(2200, 0))
	var first_item := WorldItem.data_of(first_point.respawn(primary.rng_for(first_point)))
	var second := Node2D.new()
	second.position = Vector2(6000, 0)
	second.add_to_group(&"entities_root")
	_host.add_child(second)
	var secondary := LootService.new()
	secondary.table = primary.table
	second.add_child(secondary)
	secondary.process_mode = Node.PROCESS_MODE_DISABLED
	_service = secondary
	var other := _add_player(second)
	secondary.bind_world(second, second, [other], 74)
	var second_point := _point(second, Vector2(2200, 0))
	var second_item := WorldItem.data_of(second_point.respawn(secondary.rng_for(second_point)))
	other.global_position = first_point.global_position
	second.process_mode = Node.PROCESS_MODE_DISABLED
	primary.tick(1480.0)
	secondary.tick(1480.0)
	_check(WorldItem.data_of(first_point.get_spawned_item()) != first_item and WorldItem.data_of(second_point.get_spawned_item()) == second_item,
		"外世界玩家不保护本世界，停用世界不刷新")
	_check(secondary.spawn_at(Vector2.ZERO, secondary.table.pools[LootTable.VENDING], second_point) == null, "停用子世界拒绝生成")
	second.process_mode = Node.PROCESS_MODE_INHERIT
	other.global_position = second.global_position
	_check(primary.spawn_at(Vector2.ZERO, primary.table.pools[LootTable.VENDING], second_point) == null
		and secondary.spawn_at(Vector2.ZERO, secondary.table.pools[LootTable.VENDING], first_point) == null, "两个服务拒绝跨世界上下文")
	var local_drop := primary.spawn_at(Vector2.ZERO, primary.table.pools[LootTable.VENDING])
	var second_drop := secondary.spawn_at(Vector2.ZERO, secondary.table.pools[LootTable.VENDING])
	_check(local_drop != null and local_drop.get_parent() == _host and second_drop != null and second_drop.get_parent() == second,
		"每世界服务的双参数入口只使用自己的物品挂点")
	var child := Node2D.new()
	_host.add_child(child)
	var child_entities := Node2D.new()
	child_entities.add_to_group(&"entities_root")
	child.add_child(child_entities)
	_player.reparent(child_entities)
	_player.inventory.world_root = child
	_service = LootService.new()
	_service.table = primary.table
	child.add_child(_service)
	_service.process_mode = Node.PROCESS_MODE_DISABLED
	_service.bind_world(child, child_entities, [_player], 75)
	var child_point := _point(child, Vector2(100, 0))
	var child_item := WorldItem.data_of(child_point.respawn(_service.rng_for(child_point)))
	_check(child_item != null and ItemTestWorld.parent(child_item) == child_entities, "活动子场景的物品只挂在本子场景实体容器")
	var other_ui := _ui_for(_player)
	_check(other_ui.item_actions.can_access_item(child_item), "活动子场景地面卡片使用当前玩家上下文")
	_check(primary.metrics(_host).points == 1 and secondary.metrics(second).points == 1 and _service.metrics(child).points == 1,
		"三个世界的锚点统计相互隔离")
	await _frames()

func _case_service_handoff() -> void:
	var item := WorldItem.data_of(_service.spawn_item_at(Vector2(20, 0), ItemTestIds.PROJECT_ROPE, _host))
	var replacement := LootService.new()
	_host.add_child(replacement)
	replacement.set_physics_process(false)
	_service.unbind_world()
	replacement.bind_world(_host, _host, [_player], 74)
	_player.item_drop_target.register_ground_item = replacement.register_ground_item
	replacement.register_ground_item(ItemTestWorld.world(item))
	_check(_service.metrics(_host).ground_items == 0 and replacement.metrics(_host).ground_items == 1, "换调度器时旧服务清理自己的登记")
	_check(_player.inventory.store_item(item), "交接物品可拾取")
	_player.inventory.drop_to_world(item)
	await _frames()
	_check(_service.metrics(_host).ground_items == 0 and replacement.metrics(_host).ground_items == 1, "重入信号只恢复当前服务的登记")

func _case_clearance() -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	var collision := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(40, 40)
	collision.shape = shape
	body.add_child(collision)
	body.position = Vector2(100, 100)
	_host.add_child(body)
	await _frames()
	var random := _rng(6307)
	var untouched := _rng(6307)
	var item := WorldItem.data_of(_service.spawn_item_at(body.global_position, ItemTestIds.PROJECT_ROPE, _host, random))
	_check(ItemTestWorld.position(item, true).distance_to(body.global_position) > 20.0, "碰撞内掉落移动到车体外")
	_check(random.state == untouched.state, "寻找空位不改变战利品随机序列")
	var query := PhysicsShapeQueryParameters2D.new()
	var clearance := CircleShape2D.new()
	clearance.radius = 12.0
	query.shape = clearance
	query.collision_mask = 2
	query.transform.origin = ItemTestWorld.position(item, true)
	_check(_host.get_world_2d().direct_space_state.intersect_shape(query).is_empty(), "落点的交互半径不重叠世界实体")

func _case_anchors() -> void:
	var csv := FileAccess.open("res://dev_res/data/loot_anchors.csv", FileAccess.READ)
	_check(csv != null, "锚点来源清单可读取")
	if csv == null:
		return
	var header := csv.get_csv_line()
	var source_line_column := header.find("source_line")
	var source_file_column := header.find("source_file")
	var periodic_column := header.find("periodic_respawn")
	_check(header.size() == 11 and source_line_column >= 0 and source_file_column >= 0 and periodic_column >= 0, "锚点清单包含来源与周期刷新列")
	if source_line_column < 0 or source_file_column < 0 or periodic_column < 0:
		csv.close()
		return
	var instances := {}
	var source_lines: Dictionary[String, PackedStringArray] = {}
	var checked := 0
	var source_checked := 0
	while not csv.eof_reached():
		var row := csv.get_csv_line()
		if row.size() == 1 and row[0].is_empty() and csv.eof_reached():
			continue
		_check(row.size() == header.size(), "锚点清单行列数完整")
		if row.size() != header.size():
			continue
		if not instances.has(row[0]):
			var scene := load(row[0]) as PackedScene
			_check(scene != null, "锚点清单场景可加载：" + row[0])
			if scene == null:
				continue
			instances[row[0]] = scene.instantiate()
		var instance: Node2D = instances[row[0]]
		var point: LootPoint
		if "_color_" in row[1]:
			point = instance.get_node_or_null("LootAnchors/LootPoint") as LootPoint
			_check(point != null, "车辆锚点存在：" + row[0])
			if point == null:
				continue
			var index := row[1].get_slice("_color_", 1).to_int()
			_check(index >= 0 and index < instance.variants.size(), "车辆颜色锚点索引有效：" + row[0])
			if index < 0 or index >= instance.variants.size():
				continue
			_check(instance.variants[index].loot_position.is_equal_approx(Vector2(row[2].to_float(), row[3].to_float())) \
				and instance.variants[index].loot_pool.key == LootSourceData.key_for_legacy_pool(row[4].to_int()), "车辆各色锚点符合坐标清单：" + row[0])
		else:
			point = instance.get_node_or_null("LootAnchors/" + row[1]) as LootPoint
			_check(point != null, "场景锚点存在：" + row[0])
			if point == null:
				continue
			_check(point.position.is_equal_approx(Vector2(row[2].to_float(), row[3].to_float())) \
				and point.pool.key == LootSourceData.key_for_legacy_pool(row[4].to_int()), "场景锚点符合坐标清单：" + row[0])
		_check(point.requires_search == (row[6] == "true") and row[5] == String(LootSourceData.key_for_legacy_pool(row[4].to_int())).to_upper(), "锚点搜索要求和池名称符合清单：" + row[0])
		var expected_periodic := LootSourceData.key_for_legacy_pool(row[4].to_int()) not in [LootTable.HUNTER_WEAPONS, LootTable.HUNTER_SUPPLIES, LootTable.HUNTER_MEAT]
		_check(row[periodic_column] in ["true", "false"] and point.periodic_respawn == (row[periodic_column] == "true") \
			and point.periodic_respawn == expected_periodic, "猎人棚一次性与其它点周期配置符合清单及独立期望：" + row[0])
		checked += 1
		var source_file := row[source_file_column]
		_check(source_file in ["map_generation.decoded.txt", "game_events.decoded.txt"], "锚点来源为已核对的文件：" + row[0])
		if source_file not in ["map_generation.decoded.txt", "game_events.decoded.txt"]:
			continue
		if not source_lines.has(source_file):
			source_lines[source_file] = FileAccess.get_file_as_string(ANCHOR_SOURCE_ROOT + source_file).split("\n")
		var lines := source_lines[source_file]
		var line_index := row[source_line_column].to_int() - 1
		_check(row[source_line_column].is_valid_int() and line_index >= 0 and line_index < lines.size(), "锚点来源行号有效：" + row[0])
		if not row[source_line_column].is_valid_int() or line_index < 0 or line_index >= lines.size():
			continue
		var original_line := lines[line_index]
		var identifiers := row[7].split("数据对象 ")
		var source_matches := identifiers.size() > 1 and ("Sprite:act.Spawn(" in original_line or "CallFunction(\"Spawn_drop\"," in original_line)
		for index in range(1, identifiers.size()):
			var identifier := identifiers[index].get_slice("）", 0)
			source_matches = source_matches and identifier.begins_with("t") and identifier.trim_prefix("t").is_valid_int() \
				and (identifier + "." in original_line or "(" + identifier + "," in original_line)
		_check(source_matches, "锚点来源行包含清单中全部已命名数据对象及创建调用：%s:%s" % [source_file, row[source_line_column]])
		if source_matches:
			source_checked += 1
	csv.close()
	_check(checked == 110 and source_checked == checked and source_lines.size() == 2, "110 行锚点坐标和来源均逐项验证")
	for instance in instances.values():
		_check(Support.loot_coverage_error(instance).is_empty(), "真实场景通过战利品覆盖校验")
		instance.free()
	var broken := load("res://environment/objects/car_regular.tscn").instantiate() as Vehicle
	broken.get_node("LootAnchors").free()
	_check(not Support.loot_coverage_error(broken).is_empty(), "删掉真实车辆锚点必须触发 T12 反例")
	broken.free()
	for path in ["res://environment/objects/trash_container_h.tscn", "res://environment/objects/trash_container_v.tscn"]:
		var trash: Node = load(path).instantiate()
		_check(trash.find_children("*", "LootPoint", true, false).is_empty(), "无依据的垃圾箱保持原先纯障碍行为")
		trash.free()
	print("LOOT_ANCHOR_ROWS=%d SOURCE_ROWS=%d SOURCE_FILES=%d" % [checked, source_checked, source_lines.size()])

func _case_tree(name: String) -> void:
	var tree := load("res://environment/objects/%s.tscn" % name).instantiate() as ChoppableTree
	tree.loot_service = _service
	tree.fall_sound = null
	tree.position = Vector2(200, 200)
	_host.add_child(tree)
	for chop in range(tree.chops_to_fell - 1):
		tree.chop()
	_check(_service.metrics(_host).ground_items == 0, "砍倒前无木材")
	tree.chop()
	var counts := [0, 0, 0]
	for item in _host.get_children():
		if item is WorldItem and item.instance is NumberItem:
			var index := [ItemTestIds.PROJECT_WOOD_PILES, ItemTestIds.PROJECT_WOOD_STICKS, ItemTestIds.PROJECT_ASHWOOD_STICK].find(item.get_item_id())
			_check(index >= 0, "树只产出确认的木材")
			if index >= 0:
				counts[index] += 1
			if item.get_item_id() == ItemTestIds.PROJECT_WOOD_STICKS:
				_check(item.instance.number >= 1 and item.instance.number <= 5, "木棍堆采用数量抽样")
	_check(counts == TREE_YIELDS[name], "树种掉落件数与独立期望相符")
	var total: int = _service.metrics(_host).ground_items
	for chop in range(10):
		tree.chop()
	_check(tree.is_felled() and _service.metrics(_host).ground_items == total, "倒树只掉落一次")

func _case_vehicle_appearance(name: String) -> void:
	for pool_id in [LootTable.VEHICLE_CIVILIAN, LootTable.VEHICLE_UTILITY, LootTable.VEHICLE_POLICE]:
		_service.table.pools[pool_id].spawn_chance = 1.0
	var scene := load("res://environment/objects/%s.tscn" % name) as PackedScene
	var probe := scene.instantiate() as Vehicle
	var color_count := probe.color_count
	probe.free()
	for row in range(color_count):
		var vehicle := scene.instantiate() as Vehicle
		vehicle._spawn_rng_applied = true
		vehicle._color_row = row
		var point := vehicle.get_node("LootAnchors/LootPoint") as LootPoint
		point.auto_register = false
		point.bind_service(_service)
		_host.add_child(vehicle)
		_service.register_point(point)
		await _frames()
		var search := vehicle.get_node("InteractionArea") as SearchableInteraction
		_check(point.position == vehicle.variants[row].loot_position \
			and point.pool == vehicle.variants[row].loot_pool, "车色绑定对应落点和搜索池")
		var tail_positions := {
			"car_regular": Vector2(-54, -7),
			"car_regular_vert": Vector2(-5.5, -46),
			"car_police_vert": Vector2(1.5, -46),
			"car_van": Vector2(-49, -3),
			"car_hatch": Vector2(-45, -8.5),
		}
		_player.global_position = vehicle.to_global(-tail_positions[name])
		await _frames(3)
		_check(not _player.detection_area.get_interactable_list().has(search), "车头不能立即搜索后备箱")
		_player.global_position = vehicle.to_global(tail_positions[name])
		await _frames(3)
		_check(not _player.test_move(_player.global_transform, Vector2.ZERO), "车尾搜索站位无实体接触")
		_check(_player.detection_area.get_interactable_list().has(search), "车尾真实伸手区触及后备箱")
		_player.detection_area.request_interaction()
		_check(vehicle.is_opened() and point.pool == vehicle.variants[row].loot_pool \
			and WorldItem.data_of(point.get_spawned_item()) != null, "车色与开启状态不改变对应搜索池")
		point.get_spawned_item().queue_free()
		vehicle.queue_free()
		await _frames(2)

func _case_vehicle_search_shapes() -> void:
	var expected_shapes := {
		"car_police_vert": [Vector2(34, 22)],
		"car_regular": [Vector2(32, 32), Vector2(32, 32), Vector2(32, 32), Vector2(26, 29)],
		"car_regular_vert": [Vector2(34, 22), Vector2(34, 22), Vector2(34, 22), Vector2(34, 22)],
		"car_van": [Vector2(16, 44), Vector2(16, 44), Vector2(16, 44)],
		"car_hatch": [Vector2(23, 34), Vector2(23, 34), Vector2(23, 34)],
	}
	var expected_offsets := {
		"car_police_vert": [Vector2(0, 16.5)],
		"car_regular": [Vector2(28, -9.5), Vector2(28, -9.5), Vector2(28, -9.5), Vector2(28, -14.5)],
		"car_regular_vert": [Vector2(0, 16.5), Vector2(0, 16.5), Vector2(0, 16.5), Vector2(0, 16.5)],
		"car_van": [Vector2(21.5, -19.5), Vector2(21.5, -19.5), Vector2(21.5, -19.5)],
		"car_hatch": [Vector2(25.5, -11), Vector2(25.5, -11), Vector2(25.5, -11)],
	}
	var vehicle_index := 0
	for vehicle_name in expected_shapes:
		var vehicle := await _vehicle_fixture(vehicle_name, Vector2(600 + vehicle_index * 200, 0))
		vehicle_index += 1
		var search := vehicle.get_node("InteractionArea") as SearchableInteraction
		var point := vehicle.get_node("LootAnchors/LootPoint") as LootPoint
		var collision := search.get_node("CollisionShape2D") as CollisionShape2D
		var rectangle := collision.shape as RectangleShape2D
		_check(rectangle != null and is_zero_approx(collision.rotation),
			"%s 使用与后备箱盖对齐的矩形交互区" % vehicle_name)
		for row in range(vehicle.variants.size()):
			vehicle._color_row = row
			var variant := vehicle.get_variant()
			_check(variant.search_offset == expected_offsets[vehicle_name][row],
				"%s 车色 %d 保留配置的车尾偏移" % [vehicle_name, row])
			for transformed in [false, true]:
				vehicle.rotation = 0.4 if transformed else 0.0
				vehicle.scale = Vector2(-1.25, 0.75) if transformed else Vector2.ONE
				search._select_vehicle_appearance()
				_check(rectangle != null and rectangle.size.is_equal_approx(expected_shapes[vehicle_name][row]),
					"%s 车色 %d 的矩形尺寸覆盖车尾" % [vehicle_name, row])
				_check(point.position == variant.loot_position and point.pool == variant.loot_pool,
					"%s 车色 %d 保留掉落锚点和池" % [vehicle_name, row])
				_check(collision.position.is_zero_approx(), "%s 矩形中心不叠加场景预览偏移" % vehicle_name)
				if not variant.search_offset.is_zero_approx():
					_check(collision.global_position.distance_to(point.to_global(expected_offsets[vehicle_name][row])) < 0.01,
						"%s 车色 %d 的矩形中心按完整变换对齐车尾" % [vehicle_name, row])
			vehicle.rotation = 0.0
			vehicle.scale = Vector2.ONE
			search._select_vehicle_appearance()
			await _frames(2)
			var query := PhysicsShapeQueryParameters2D.new()
			query.shape = rectangle
			query.transform = collision.global_transform
			query.collision_mask = 1
			query.collide_with_areas = true
			query.collide_with_bodies = false
			_check(_host.get_world_2d().direct_space_state.intersect_shape(query).any(
				func(hit: Dictionary) -> bool: return hit.collider == search),
				"%s 车色 %d 的矩形参与实际交互查询" % [vehicle_name, row])
			_check(search.can_interact(), "%s 车色 %d 保留未搜索交互能力" % [vehicle_name, row])
		vehicle.queue_free()
		await _frames(2)

func _case_card_context(same_player: bool) -> void:
	var ui := _ui_for(_player)
	var second_player := _player if same_player else _add_player(_host, Vector2(300, 0))
	var second_ui := _ui_for(second_player)
	var clothes_resource := load("res://item/res/gear/gorka_jacket.tres") as GearResource
	var clothes := _create(clothes_resource.id) as Gear
	_player.inventory.store_item(clothes)
	var first := WorldItem.data_of(_service.spawn_item_at(Vector2(20, 0), ItemTestIds.PROJECT_545_AMMO, _host)) as NumberItem
	first.number = 7
	InventoryTestInput.place(_player.inventory, PlayerInventory.EquipmentType.CLOTHES, 0, first)
	var foreign: NumberItem = first
	if not same_player:
		second_player.inventory.store_item(_create(clothes_resource.id))
		foreign = WorldItem.data_of(_service.spawn_item_at(Vector2(25, 0), ItemTestIds.PROJECT_WOOD_STICKS, _host)) as NumberItem
		foreign.number = 4
		InventoryTestInput.place(second_player.inventory, PlayerInventory.EquipmentType.CLOTHES, 0, foreign)
	var source := second_ui.clothes_card.item_uis[0]
	var target := ui.clothes_card.item_uis[1]
	var first_position := ItemTestWorld.position(first)
	var foreign_position := ItemTestWorld.position(foreign)
	var foreign_count := foreign.number
	_check(source.item == foreign and ui.clothes_card.item_uis[0].item == first, "两个实际界面在同下标绑定实际物品")
	_check(not target._can_drop_data(Vector2.ZERO, source.make_drag_data()), "异上下文拖入空槽拒绝")
	target._drop_data(Vector2.ZERO, source.make_drag_data())
	ui.handle_item_ui_dropped(target, source.make_drag_data())
	var outside := ui.get_global_transform().affine_inverse() * (ui.equip_area.get_global_rect().end + Vector2(100, 100))
	_check(not ui._can_drop_data(outside, source.make_drag_data()), "异上下文拖入丢弃区拒绝")
	ui._drop_data(outside, source.make_drag_data())
	_check(clothes.slots[0] == first and clothes.slots[1] == null and ItemTestWorld.parent(first) == null \
		and source.item == foreign and ItemTestWorld.parent(foreign) == null and ItemTestWorld.position(first) == first_position \
		and ItemTestWorld.position(foreign) == foreign_position and first.number == 7 and foreign.number == foreign_count,
		"拒绝后双方身份、位置、数量保持")
	var own_source := ui.clothes_card.item_uis[0]
	_check(target._can_drop_data(Vector2.ZERO, own_source.make_drag_data()), "本上下文正常移动允许")
	target._drop_data(Vector2.ZERO, own_source.make_drag_data())
	_check(clothes.slots[0] == null and clothes.slots[1] == first and first.number == 7, "正常移动保留原对象和数量")

func _case_action_lock(lock_kind: String) -> void:
	var ui := _ui_for(_player)
	var item := WorldItem.data_of(_service.spawn_item_at(Vector2(20, 0), ItemTestIds.PROJECT_545_AMMO, _host)) as NumberItem
	item.number = 8
	_check(_player.inventory.store_item(item), "真实战利品入库")
	var saved := ui.item_actions.create_options(item)
	_check(not saved.is_empty(), "锁前有实际拆分动作")
	var position_before := ItemTestWorld.position(item)
	match lock_kind:
		"consume":
			var medical := WorldItem.data_of(_service.spawn_item_at(Vector2(15, 0), ItemTestIds.PROJECT_BLOOD_BAG, _host))
			for option in ui.item_actions.create_options(medical):
				if option.name == &"Consume":
					option.action.call()
		"death":
			_player.take_damage(DamageInfo.new(200.0))
		"disabled":
			_player.set_input_enabled(false)
	_check(not _player.can_control() and ui.item_actions.create_options(item).is_empty(), "锁期间新动作查询为空")
	for option in saved:
		option.action.call()
	_check(item.number == 8 and ItemTestWorld.position(item) == position_before and ItemTestWorld.parent(item) == null \
		and PlayerInventory.get_inventory_owner(item) == _player.inventory, "保存动作无库存变化")
	_check(not ui.get_node("SplitItemDialog").visible, "锁后保存拆分动作不开对话框")

func _case_main() -> void:
	await _main_world_body()

func _main_world_body() -> void:
	GameConfig.map_seed = 1
	GameConfig.level = 0
	_host.remove_from_group(&"entities_root")
	var world := load("res://world.tscn").instantiate() as GameWorld
	var system := world.get_node("LootSystem") as LootService
	system.table = system.table.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as LootTable
	for pool_id in [LootTable.VEHICLE_CIVILIAN, LootTable.VEHICLE_UTILITY, LootTable.VEHICLE_POLICE]:
		system.table.pools[pool_id].spawn_chance = 1.0
	_host.add_child(world)
	for frame in range(60):
		if world.is_world_ready:
			break
		await _frames(1)
	_check(world.is_world_ready, "主场景就绪")
	if not world.is_world_ready:
		return
	world.player.status.process_mode = Node.PROCESS_MODE_DISABLED
	world.player.set_physics_process(false)
	await _frames(4)
	var vehicle: Vehicle
	for node in world.ground.locations_root.find_children("*", "", true, false):
		if node is Vehicle and node.scene_file_path.ends_with("car_regular.tscn"):
			vehicle = node
			break
	_check(vehicle != null, "固定种子含可搜索车辆")
	if vehicle == null:
		return
	var search := vehicle.get_node("InteractionArea") as SearchableInteraction
	var point := vehicle.get_node("LootAnchors/LootPoint") as LootPoint
	const TRUNK_APPROACH_START := Vector2(-78, -7)
	world.player.global_position = vehicle.to_global(TRUNK_APPROACH_START)
	var start := world.player.global_position
	world.player.set_physics_process(true)
	Input.action_press(&"move_right")
	await _frames(24)
	Input.action_release(&"move_right")
	world.player.set_physics_process(false)
	world.player.velocity = Vector2.ZERO
	await _frames(3)
	print("LOOT_MAIN_APPROACH vehicle=%s player=%s search=%s search_bounds=%s interactable=%s" % [
		vehicle.scene_file_path, world.player.global_position, search.global_position,
		search.get_node("CollisionShape2D").shape.get_rect().size,
		world.player.detection_area.get_interactable_list()])
	_check(world.player.global_position.x > start.x, "使用移动输入走到实际车辆后备箱旁")
	_check(world.player.detection_area.get_interactable_list().has(search), "玩家实际交互探针检测车辆搜索区")
	world.player.detection_area.request_interaction()
	await _frames()
	var item := WorldItem.data_of(point.get_spawned_item())
	_check(vehicle.is_opened() and search.is_searched() and item != null, "实际交互输入打开车辆并产出物品")
	if item == null:
		return
	var project_item_id := item.get_item_id()
	var name := item.get_item_name()
	world.player.global_position = ItemTestWorld.position(item, true) + Vector2(0, 12)
	await _frames()
	var ground_card := world.inventory_ui.pick_pile_ui_dict.get(ItemTestWorld.world(item).get_node("InteractionArea")) as PickPileItemUI
	_check(ground_card != null and ground_card.item == item \
		and ground_card.item_actions == world.inventory_ui.item_actions, "真实地面列表注入当前玩家动作上下文")
	world.player.detection_area.request_interaction()
	await _frames()
	_check(PlayerInventory.get_inventory_owner(item) == world.player.inventory \
		and ItemTestWorld.parent(item) == null and WorldItem.data_of(point.get_spawned_item()) == null, "真实车辆战利品主动拾取且解除锚点关联")
	var all_points := 0
	for node in world.find_children("*", "", true, false):
		if node is LootPoint:
			all_points += 1
	var metrics: Dictionary = world.loot_service.metrics(world)
	_check(all_points == 624 and metrics.points == 618 and metrics.ground_items == 245 \
		and metrics.peak_ground_items == 246, "种子一、关卡零包含残骸锚点和掉落的点数与搜车拾取峰值符合记录")
	print("LOOT_MAIN seed=1 level=0 points_total=%d points_registered=%d ground_items=%d peak_ground_items=%d picked=本项目物品id:%d(%s)" % [
		all_points, metrics.points, metrics.ground_items, metrics.peak_ground_items, project_item_id, name])

func _binomial_check(hits: int, samples: int, chance: float, label: String) -> void:
	var expected := samples * chance
	var sigma := sqrt(samples * chance * (1.0 - chance))
	if sigma == 0.0:
		_check(hits == roundi(expected), "%s 命中 %d/%d，期望恒为 %.0f" % [label, hits, samples, expected])
	else:
		_check(absf(hits - expected) <= 4.0 * sigma, "%s 命中 %d/%d，期望 %.1f±%.1f" % [label, hits, samples, expected, 4.0 * sigma])
	print("SPAWN_GATE=%s samples=%d hits=%d expected=%.2f sigma=%.2f" % [label, samples, hits, expected, sigma])

func _vehicle_fixture(name: String, at_position: Vector2) -> Vehicle:
	var vehicle := load("res://environment/objects/%s.tscn" % name).instantiate() as Vehicle
	vehicle.position = at_position
	var point := vehicle.get_node("LootAnchors/LootPoint") as LootPoint
	point.auto_register = false
	point.bind_service(_service)
	_host.add_child(vehicle)
	_service.register_point(point)
	await _frames()
	return vehicle

func _loose_item(project_item_id: int, at_position: Vector2) -> Item:
	var item := _create(project_item_id)
	ItemTestWorld.add(_host, item)
	ItemTestWorld.set_position(item, at_position, true)
	return item

func _case_gate(pool_id: StringName) -> void:
	var expected: float = EXPECTED_SPAWN_CHANCES[pool_id]
	_check(is_equal_approx(TABLE.pools[pool_id].spawn_chance, expected), "导入的出货概率等于独立期望：%s=%s" % [String(pool_id).to_upper(), TABLE.pools[pool_id].spawn_chance])
	var point := _point(_host, Vector2(5000, 0), false, pool_id)
	var random := _rng(8307 + _sample_seed_offset(pool_id))
	var samples := SAMPLE_COUNT * 10 if pool_id == LootTable.VENDING else SAMPLE_COUNT
	var hits := 0
	for sample in range(samples):
		var before := WorldItem.data_of(point.get_spawned_item())
		var item := WorldItem.data_of(point.respawn(random))
		if item != null:
			hits += 1
			_check(item.get_item_id() in TABLE.pools[pool_id].weighted_item_ids, "通过门后的物品属于池")
		else:
			_check(WorldItem.data_of(point.get_spawned_item()) == before, "门失败不替换旧关联物")
		_check(point.revealed, "门失败也算本轮已处理")
	_binomial_check(hits, samples, expected, String(pool_id).to_upper())

func _case_vehicle_gate(name: String) -> void:
	var vehicle := await _vehicle_fixture(name, Vector2(200, 0))
	var search := vehicle.get_node("InteractionArea") as SearchableInteraction
	var point := vehicle.get_node("LootAnchors/LootPoint") as LootPoint
	var results: Array[bool] = []
	search.search_finished.connect(func(found_any: bool) -> void: results.append(found_any))
	for sample in range(SAMPLE_COUNT):
		var before := WorldItem.data_of(point.get_spawned_item())
		search.interact(_player)
		_check(search.is_searched() and not search.can_interact() and vehicle.is_opened(), "空搜索也打开车辆并记为已搜")
		_check(results.size() == sample + 1, "每次搜索发出一次结果信号")
		if results.size() == sample + 1 and not results[sample]:
			_check(WorldItem.data_of(point.get_spawned_item()) == before, "空搜索不产生物品")
		search.reset_search()
	var hits := results.count(true)
	_check(is_equal_approx(TABLE.pools[point.pool.key].spawn_chance, 0.5), "车辆池出货概率为一半")
	_binomial_check(hits, SAMPLE_COUNT, 0.5, "车辆搜索_" + name)

func _case_gate_miss() -> void:
	var point := _point(_host, Vector2(5000, 0))
	var first_node := point.respawn(_rng(9101))
	var first := WorldItem.data_of(first_node)
	_check(first != null, "概率为一时出货")
	_service.table.pools[FIXTURE_POOL].spawn_chance = 0.0
	for sample in range(20):
		_check(WorldItem.data_of(point.respawn(_rng(9102 + sample))) == null, "概率为零时不出货")
	await _frames()
	_check(point.get_spawned_item() == first_node and is_instance_valid(first_node) \
		and not first_node.is_queued_for_deletion() and not first.is_depleted(), "门失败保留原有地面节点及物品实例")
	_check(_service.metrics(_host).ground_items == 1, "门失败不增加地面物")

func _case_direct_spawn() -> void:
	_service.table.pools[LootTable.VENDING].spawn_chance = 0.0
	var random := _rng(9201)
	for sample in range(50):
		var item := WorldItem.data_of(_service.spawn_at(Vector2(40, 0), _service.table.pools[LootTable.VENDING], _host, random))
		_check(item != null and item.get_item_id() in TABLE.pools[LootTable.VENDING].weighted_item_ids, "spawn_at 不经过出货概率门，必出一件")
		_check(_service.roll(_service.table.pools[LootTable.VENDING], random) >= 0, "roll 不经过出货概率门")
	_check(not _service.passes_spawn_gate(_service.table.pools[LootTable.VENDING], random), "门本身仍按概率为零拒绝")

func _case_empty_initial_spawn() -> void:
	_service.table.pools[FIXTURE_POOL].spawn_chance = 0.0
	var point := LootPoint.new()
	point.auto_register = false
	point.pool = _service.table.pools[FIXTURE_POOL]
	point.spawn_radius = 0.0
	point.position = Vector2(2200, 0)
	_host.add_child(point)
	_service.register_point(point)
	await _frames()
	_check(point.revealed and point._initial_spawn_done and point.get_spawned_item() == null, "初始生成门失败视为已处理")
	_service.table.pools[FIXTURE_POOL].spawn_chance = 1.0
	_service._spawn_initial(point)
	_check(WorldItem.data_of(point.get_spawned_item()) == null, "已处理的点重入不再补初始生成")
	_service.tick(LootService.RESPAWN_TIME)
	_check(WorldItem.data_of(point.get_spawned_item()) != null, "空点仍参与周期重刷")

func _case_hunter_once() -> void:
	var shelter := load("res://environment/building/hunter_shelter.tscn").instantiate() as Node2D
	shelter.position = Vector2(2600, 0)
	var points: Array[LootPoint] = []
	for node in shelter.find_children("*", "", true, false):
		if node is LootPoint:
			node.auto_register = false
			node.bind_service(_service)
			points.append(node)
	_host.add_child(shelter)
	for point in points:
		_service.register_point(point)
	await _frames()
	_check(points.size() == 3, "猎人棚有三个直接掉落点")
	for point in points:
		_check(not point.periodic_respawn and WorldItem.data_of(point.get_spawned_item()) != null, "猎人棚入树直接掉落一次")
	for cycle in range(3):
		_service.tick(LootService.RESPAWN_TIME)
		await _frames()
		for point in points:
			_check(WorldItem.data_of(point.get_spawned_item()) == null, "第 %d 个周期猎人棚点不重刷" % (cycle + 1))
		_check(_service.metrics(_host).ground_items == 0, "第 %d 个周期回收远处掉落后没有新掉落" % (cycle + 1))

func _case_vehicle_reset(name: String) -> void:
	for pool_id in [LootTable.VEHICLE_CIVILIAN, LootTable.VEHICLE_UTILITY, LootTable.VEHICLE_POLICE]:
		_service.table.pools[pool_id].spawn_chance = 1.0
	var vehicle := await _vehicle_fixture(name, Vector2(200, 0))
	var search := vehicle.get_node("InteractionArea") as SearchableInteraction
	var point := vehicle.get_node("LootAnchors/LootPoint") as LootPoint
	search.interact(_player)
	var first := WorldItem.data_of(point.get_spawned_item())
	_check(first != null and vehicle.is_opened(), "首次搜车出货并打开")
	_player.global_position = search.global_position + Vector2(LootService.REGION_RESPAWN_DISTANCE, 0)
	_service.tick(LootService.RESPAWN_TIME)
	_check(search.is_searched() and vehicle.is_opened() and point.revealed, "恰好区域距离不重置车辆")
	_player.global_position = search.global_position + Vector2(LootService.REGION_RESPAWN_DISTANCE + 1.0, 0)
	_service.tick(LootService.RESPAWN_TIME)
	await _frames()
	_check(not search.is_searched() and search.can_interact() and not vehicle.is_opened() and not point.revealed, "超过区域距离后车辆恢复可搜并关闭")
	_check(_service.metrics(_host).ground_items == 0, "重置不在车旁自动生成物品")
	_service.tick(LootService.RESPAWN_TIME)
	_check(_service.metrics(_host).ground_items == 0 and not search.is_searched(), "未再搜索的车辆跨周期仍不出货")
	_player.global_position = Vector2.ZERO
	search.interact(_player)
	_check(search.is_searched() and vehicle.is_opened() and WorldItem.data_of(point.get_spawned_item()) != null, "重新搜索后才再次出货")

func _case_untracked_cull(source: String) -> void:
	var far := Vector2(3000, 0)
	var item: Item
	match source:
		"untracked_number":
			item = _loose_item(ItemTestIds.PROJECT_ROPE, far)
		"untracked_weapon":
			item = _loose_item((load("res://item/res/ranged_weapon/ak-74.tres") as RangedWeaponResource).id, far)
		"untracked_gear":
			item = _loose_item(ItemTestIds.PROJECT_BAG, far)
		"inventory_drop":
			item = _create(ItemTestIds.PROJECT_ROPE)
			_check(_player.inventory.store_item(item), "物品进入库存")
			_player.inventory.drop_to_world(item)
			await _frames()
			ItemTestWorld.set_position(item, far, true)
	var near := _loose_item(ItemTestIds.PROJECT_ROPE, Vector2(100, 0))
	var far_node := ItemTestWorld.find(item)
	var near_node := ItemTestWorld.find(near)
	_check(far_node != null and near_node != null, "回收前两件物品都有真实地面节点")
	_check(ItemTestWorld.world(item).is_in_group(WorldItem.GROUND_GROUP) and not ItemTestWorld.world(item).has_meta(&"loot_tracking_service"), "所有来源的地面物自动入组，不保存服务归属元数据")
	_service.tick(LootService.RESPAWN_TIME)
	await _frames()
	_check(not is_instance_valid(far_node), "远处的非生成地面节点实际释放：" + source)
	_check(is_instance_valid(near_node) and not near_node.is_queued_for_deletion() and not near.is_depleted(), "近处的非生成地面物保留原节点")

func _case_protective_case() -> void:
	var loose := _loose_item(PROJECT_PROTECTIVE_CASE, Vector2(3000, 0))
	var spawned := WorldItem.data_of(_service.spawn_item_at(Vector2(3100, 0), PROJECT_PROTECTIVE_CASE, _host))
	var control := _loose_item(ItemTestIds.PROJECT_ROPE, Vector2(3000, 50))
	var loose_node := ItemTestWorld.find(loose)
	var spawned_node := ItemTestWorld.find(spawned)
	var control_node := ItemTestWorld.find(control)
	_check(loose_node != null and spawned_node != null and control_node != null, "豁免对照必须具有真实地面节点")
	var protective_type := ItemCreator.get_resource(PROJECT_PROTECTIVE_CASE)
	_check(protective_type.item_name == "Protective Case" and protective_type.cull_exempt,
		"防护箱（本项目物品 id 21，Protective Case）由 cull_exempt 字段豁免")
	_check(not control.resource.cull_exempt, "普通对照绳子（本项目物品 id 17，Rope）没有回收豁免")
	_service.tick(LootService.RESPAWN_TIME * 3.0)
	await _frames()
	_check(is_instance_valid(loose_node) and is_instance_valid(spawned_node) \
		and not loose_node.is_queued_for_deletion() and not spawned_node.is_queued_for_deletion() \
		and not loose.is_depleted() and not spawned.is_depleted(), "防护箱（本项目物品 id 21，Protective Case）跨多个周期保留原节点")
	_check(not is_instance_valid(control_node), "同位置的普通物品节点实际释放")

func _shelter(at_position: Vector2, in_group: bool, parent: Node) -> Area2D:
	var area := Area2D.new()
	area.collision_layer = 0
	area.collision_mask = 1
	var collision := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = 40.0
	collision.shape = shape
	area.add_child(collision)
	parent.add_child(area)
	area.global_position = at_position
	if in_group:
		area.add_to_group(LootService.CULL_SHELTER_GROUP)
	return area

func _case_cull_shelter() -> void:
	var sheltered := _loose_item(ItemTestIds.PROJECT_ROPE, Vector2(3000, 0))
	var outside := _loose_item(ItemTestIds.PROJECT_ROPE, Vector2(3200, 0))
	var ungrouped := _loose_item(ItemTestIds.PROJECT_ROPE, Vector2(3400, 0))
	var foreign := _loose_item(ItemTestIds.PROJECT_ROPE, Vector2(3600, 0))
	_shelter(Vector2(3000, 0), true, _host)
	_shelter(Vector2(3400, 0), false, _host)
	var other_world := Node2D.new()
	other_world.add_to_group(&"entities_root")
	get_tree().root.add_child(other_world)
	var other_player := _add_player(other_world, Vector2(-9000, 0))
	var other_service := LootService.new()
	other_world.add_child(other_service)
	other_service.bind_world(other_world, other_world, [other_player], 74)
	_shelter(Vector2(3600, 0), true, other_world)
	var sheltered_node := ItemTestWorld.find(sheltered)
	var outside_node := ItemTestWorld.find(outside)
	var ungrouped_node := ItemTestWorld.find(ungrouped)
	var foreign_node := ItemTestWorld.find(foreign)
	_check(sheltered_node != null and outside_node != null and ungrouped_node != null and foreign_node != null,
		"庇护对照物品均有真实地面节点")
	await _frames()
	_service.tick(LootService.RESPAWN_TIME)
	await _frames()
	_check(is_instance_valid(sheltered_node) and not sheltered_node.is_queued_for_deletion() \
		and not sheltered.is_depleted(), "帐篷分组区域内的物品保留原节点")
	_check(not is_instance_valid(outside_node), "帐篷区域外的物品节点实际释放")
	_check(not is_instance_valid(ungrouped_node), "不在分组内的区域不豁免，节点实际释放")
	_check(not is_instance_valid(foreign_node), "其它世界的帐篷区域不豁免本世界物品，节点实际释放")
	other_world.queue_free()

func _case_tent_cull(state: String) -> void:
	var position := Vector2(3000, 0)
	var at_item := position + Vector2(-8, -25 if state == "roof_overhang" else 7)
	var item := _loose_item(ItemTestIds.PROJECT_ROPE, at_item)
	var outside := _loose_item(ItemTestIds.PROJECT_ROPE, position + Vector2(70, 0))
	var tent := load("res://deploy/tent.tscn").instantiate() as Tent
	tent.position = position
	var parent := _host
	if state == "foreign":
		parent = Node2D.new()
		get_tree().root.add_child(parent)
		var foreign_service := LootService.new()
		parent.add_child(foreign_service)
		var foreign_player := _add_player(parent, Vector2(-9000, 0))
		foreign_service.bind_world(parent, parent, [foreign_player], 74)
	parent.add_child(tent)
	tent.set_physics_process(false)
	if state == "damaged": tent.take_damage(DamageInfo.new(151.0, DamageInfo.Source.BULLET))
	elif state == "ungrouped": tent.shelter.remove_from_group(LootService.CULL_SHELTER_GROUP)
	await _frames()
	var item_node := ItemTestWorld.find(item)
	var outside_node := ItemTestWorld.find(outside)
	_check(item_node != null and outside_node != null, "actual ground nodes exist before tent cull")
	if state == "destroyed": tent.take_damage(DamageInfo.new(300.0, DamageInfo.Source.BULLET))
	elif state == "removed":
		tent.queue_free()
		await _frames()
		_check(not is_instance_valid(tent), "queued tent and its shelter complete deferred deletion before cull")
	_service.tick(LootService.RESPAWN_TIME)
	await _frames()
	var protected := state in ["intact", "damaged", "roof_overhang"]
	_check(is_instance_valid(item_node) == protected, "only live same-world tent roof preserves ground item node")
	_check(not is_instance_valid(outside_node), "actual tent does not protect outside ground item")
	if protected:
		_check(not item_node.is_queued_for_deletion() and not item.is_depleted(), "sheltered item keeps exact live instance")
	if state == "foreign": parent.queue_free()

func _case_skip_loot_values() -> void:
	var random := _rng(9301)
	var untouched := _rng(9301)
	var sticks := WorldItem.data_of(_service.spawn_item_at(Vector2(30, 0), ItemTestIds.PROJECT_WOOD_STICKS, _host, random, false)) as NumberItem
	var fresh_sticks := _create(ItemTestIds.PROJECT_WOOD_STICKS) as NumberItem
	var ak_id := (load("res://item/res/ranged_weapon/ak-74.tres") as RangedWeaponResource).id
	var weapon := WorldItem.data_of(_service.spawn_item_at(Vector2(60, 0), ak_id, _host, random, false)) as RangedWeapon
	var fresh_weapon := _create(ak_id) as RangedWeapon
	_check(sticks != null and sticks.number == fresh_sticks.number, "关闭初始值时木棍保持资源默认件数")
	_check(weapon != null and weapon.durability == fresh_weapon.durability and weapon.get_round_count() == fresh_weapon.get_round_count(),"关闭初始值时武器保持默认耐久且空仓")
	_check(random.state == untouched.state, "关闭初始值不消费随机数")
	_check(_service.metrics(_host).ground_items == 2, "关闭初始值仍登记为地面物")

func _case_default_loot_values() -> void:
	var ak_id := (load("res://item/res/ranged_weapon/ak-74.tres") as RangedWeaponResource).id
	for seed_value in range(20):
		var spawned := WorldItem.data_of(_service.spawn_item_at(Vector2(30, 0), ak_id, _host, _rng(9400 + seed_value))) as RangedWeapon
		var manual := _create(ak_id) as RangedWeapon
		_service.apply_spawn_values(manual, _rng(9400 + seed_value))
		_check(spawned.durability == manual.durability and spawned.get_round_count() == manual.get_round_count(), "默认参数等于显式应用初始值")
		ItemTestWorld.dispose(spawned)

func _case_farmer_bonus() -> void:
	var expected_ids := [ItemTestIds.PROJECT_545_AMMO]
	for name in ["5.56x45_ammo", ".45_acp_ammo", "7.62_ammo", "7.62x39_ammo", ".357_ammo", "12cal_ammo", ".22lr_ammo", "9mm_ammo"]:
		expected_ids.append((load("res://item/res/number_item/%s.tres" % name) as NumberItemResource).id)
	for rule in TABLE.item_rules:
		var project_item_id := rule.project_item_id
		_check(rule.farmer_bonus == (3 if project_item_id in expected_ids else 0), "农夫加成规则只属于九种弹药：本项目物品 id %d（%s）" % [project_item_id, rule.project_item_name])
	for project_item_id in expected_ids + [ItemTestIds.PROJECT_WOOD_STICKS]:
		for seed_value in range(10):
			var plain_rng := _rng(9500 + seed_value)
			var bonus_rng := _rng(9500 + seed_value)
			var plain := _create(project_item_id) as NumberItem
			var boosted := _create(project_item_id) as NumberItem
			_service.farmer_perk_active = false
			_service.apply_spawn_values(plain, plain_rng)
			_service.farmer_perk_active = true
			_service.apply_spawn_values(boosted, bonus_rng)
			var bonus := 3 if project_item_id in expected_ids else 0
			_check(boosted.number == plain.number + bonus and plain_rng.state == bonus_rng.state, "农夫入口只加数量不改随机序列：本项目物品 id %d" % project_item_id)
			ItemTestWorld.dispose(plain)
			ItemTestWorld.dispose(boosted)
	_service.farmer_perk_active = false

func _case_region_distance() -> void:
	_service.table.pools[LootTable.RARE_MILITARY].spawn_chance = 1.0
	var rare := _point(_host, Vector2(1500, 0), false, LootTable.RARE_MILITARY)
	var normal := _point(_host, Vector2(1500, 0))
	var edge := _point(_host, Vector2(LootService.REGION_RESPAWN_DISTANCE, 0))
	var beyond := _point(_host, Vector2(LootService.REGION_RESPAWN_DISTANCE + 0.5, 0))
	var near_building := Node2D.new()
	near_building.position = Vector2(1900, 0)
	var near_anchors := Node2D.new()
	near_anchors.name = "LootAnchors"
	near_building.add_child(near_anchors)
	_host.add_child(near_building)
	var far_anchor_near_building := _point(near_anchors, Vector2(200, 0))
	far_anchor_near_building.container = near_building
	var far_building := Node2D.new()
	far_building.position = Vector2(2100, 0)
	var far_anchors := Node2D.new()
	far_anchors.name = "LootAnchors"
	far_building.add_child(far_anchors)
	_host.add_child(far_building)
	var near_anchor_far_building := _point(far_anchors, Vector2(-200, 0))
	near_anchor_far_building.container = far_building
	for point in [rare, normal, edge, beyond, far_anchor_near_building, near_anchor_far_building]:
		WorldItem.data_of(point.respawn(_rng(9600)))
	_service.tick(LootService.RESPAWN_TIME)
	_check(WorldItem.data_of(rare.get_spawned_item()) != null, "稀有军事点 1500 px 处按一千像素规则重刷")
	_check(WorldItem.data_of(normal.get_spawned_item()) == null, "普通点 1500 px 处不重刷（旧物已回收）")
	_check(WorldItem.data_of(edge.get_spawned_item()) == null, "普通点恰好两千像素不重刷")
	_check(WorldItem.data_of(beyond.get_spawned_item()) != null, "普通点超过两千像素重刷")
	_check(WorldItem.data_of(far_anchor_near_building.get_spawned_item()) == null, "普通点按所属建筑而非锚点量距离：建筑在两千像素内")
	_check(WorldItem.data_of(near_anchor_far_building.get_spawned_item()) != null, "普通点按所属建筑而非锚点量距离：建筑在两千像素外")

func _action(action: StringName) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	return event

func _release_inputs() -> void:
	for action in [&"interact", &"move_up", &"move_down", &"move_left", &"move_right", &"attack", &"aim", &"toggle_inventory"]:
		Input.action_release(action)

func _sample_seed_offset(key: StringName) -> int:
	return LootSourceData.LegacyPool.get(String(key).to_upper(), 1000)
