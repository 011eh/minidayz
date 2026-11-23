extends SceneTree

const Support = preload("res://dev_res/verify/verify_support.gd")
const Source = preload("res://dev_res/verify/loot_source_data.gd")
const OUTPUT := "res://dev_res/verify/out/loot"
const EXPECTED_LEVEL_COUNTS := [[20, 3, 0, 1, 1, 1, 1], [15, 5, 2, 2, 2, 1, 2], [6, 10, 4, 3, 3, 1, 3], [3, 11, 6, 4, 2, 1, 4]]
const LEVEL_FIELDS := [&"village_count", &"city_count", &"military_count", &"hospital_count", &"firestation_count", &"secret_count", &"gas_station_total"]
const DIFFICULTY_FIELDS := [&"zed_dmg", &"zed_army_dmg", &"zed_fast_dmg", &"wolf_dmg", &"dmg_reducer", &"starving_5s", &"thirsty_5s", &"regen_5s",
	&"night_cold", &"rain_cold", &"day_cold", &"zed_per_base_start", &"zed_per_base_mid", &"zed_per_base_late"]
const EXPECTED_DIFFICULTIES := [[6, 9, 6, 6, 7, 0.75, 0.75, 2, 1, 1, 6, 3, 4, 5],
	[9, 13, 6, 8, 5, 1.1, 1.1, 1.75, 2, 2, 7, 4, 5, 5], [10, 15, 6, 10, 3, 1.4, 1.4, 1.5, 3, 3, 8, 5, 5, 6]]

var _log := Support.EngineLog.new()
var _errors := 0
var _checks := 0

func _initialize() -> void:
	OS.add_logger(_log)
	call_deferred("_run")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUTPUT)
	_check_profiles()
	_check_source_rejection()
	_check_vehicle_variants()
	var screenshot := "--screenshot" in OS.get_cmdline_user_args()
	if screenshot:
		root.size = Vector2i(1080, 720)
	var config := root.get_node("GameConfig")
	config.map_seed = 1
	config.level = 0
	var world := load("res://world.tscn").instantiate() as Node2D
	root.add_child(world)
	for frame in range(60):
		if world.is_world_ready:
			break
		await _frames(1)
	_check(world.is_world_ready, "主场景在限定帧内就绪")
	if world.is_world_ready:
		world.player.set_physics_process(false)
		world.player.status.process_mode = Node.PROCESS_MODE_DISABLED
		await _frames(4)
		await _search_vehicle_baseline(world)
		_check_world_loot(world)
		_check_anchor_containers(world)
		if screenshot:
			await _screenshots(world)
	world.queue_free()
	await _frames(2)
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING:
			_check(false, "ENGINE " + event.message)
	print("LOOT_WORLD_CHECKS=%d ERRORS=%d" % [_checks, _errors])
	OS.remove_logger(_log)
	quit(1 if _errors > 0 else 0)

func _check_profiles() -> void:
	var config := root.get_node("GameConfig")
	var original_difficulty: int = config.difficulty
	for difficulty in range(EXPECTED_DIFFICULTIES.size()):
		config.difficulty = difficulty
		_check(config.profile is DifficultyProfile, "难度使用类型化资源")
		for index in range(DIFFICULTY_FIELDS.size()):
			_check(is_equal_approx(config.scale(DIFFICULTY_FIELDS[index]), EXPECTED_DIFFICULTIES[difficulty][index]),
				"难度兼容接口保留既有数值：%s" % DIFFICULTY_FIELDS[index])
	config.difficulty = original_difficulty
	for level in range(EXPECTED_LEVEL_COUNTS.size()):
		var profile := WorldGenerator.profile_for(level)
		for index in range(LEVEL_FIELDS.size()):
			_check(profile.get(LEVEL_FIELDS[index]) == EXPECTED_LEVEL_COUNTS[level][index], "关卡地点数量保留既有值：" + LEVEL_FIELDS[index])
	var templates := load("res://environment/world/world_templates.tres") as BlockTemplateSet
	_check(templates.validation_errors().is_empty(), "全部地块模板与装饰资源齐全")
	var broken := templates.duplicate() as BlockTemplateSet
	broken.pools = templates.pools.duplicate()
	broken.pools.erase(&"CITY")
	_check("缺少地块模板池：CITY" in broken.validation_errors(), "删除城市池必须触发注册表反例")
	broken.pools[&"CITY"] = SlotPool.new()
	_check("地块模板池没有有效候选：CITY" in broken.validation_errors(), "空城市池必须触发注册表反例")
	broken.decorations = templates.decorations.duplicate()
	broken.decorations.erase(&"WATER")
	_check("缺少地块装饰配置：WATER" in broken.validation_errors(), "删除水边装饰必须触发注册表反例")
	var table := load("res://loot/loot_tables.tres") as LootTable
	_check(table.validation_errors().is_empty(), "战利品注册表键与资源登记完整")
	var broken_table := table.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as LootTable
	broken_table.pools[LootTable.FOOD].key = &"invalid_food_key"
	_check("战利品注册表键与池键不一致：food" in broken_table.validation_errors(), "池键错位必须失败")
	broken_table.pools.erase(LootTable.FOOD)
	_check("战利品池资源未登记：res://loot/pools/food.tres" in broken_table.validation_errors(), "删除已存在的池资源登记必须失败")
	var point := LootPoint.new()
	_check(not point._get_configuration_warnings().is_empty(), "未配置池的锚点必须提示")
	point.pool = LootPool.new()
	_check(not point._get_configuration_warnings().is_empty(), "空池锚点必须提示")
	point.pool = table.pools[LootTable.FOOD]
	_check(point._get_configuration_warnings().is_empty(), "有效池锚点没有配置警告")
	point.free()
	var isolated := table.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as LootTable
	isolated.pools[LootTable.VEHICLE_CIVILIAN].spawn_chance = 0.0
	_check(is_equal_approx(table.pools[LootTable.VEHICLE_CIVILIAN].spawn_chance, 0.5), "夹具修改概率不得污染外部共享资源")
	var scatterer := DecorationScatterer.new()
	_check(scatterer.profiles == null, "装饰散布器必须显式注入资源")
	var layer := TileMapLayer.new()
	scatterer.scatter(layer, WorldGrid.new(), 1)
	var missing_config_errors := _log.take_events()
	_check(missing_config_errors.size() == 1 and "缺少模板与装饰配置" in missing_config_errors[0].message,
		"未注入配置时散布必须明确报错")
	layer.free()
	scatterer.profiles = BlockTemplateSet.new()
	for key in templates.decorations:
		scatterer.profiles.decorations[key] = templates.decorations[key].duplicate()
	scatterer.profiles.road_debris = templates.road_debris.duplicate()
	var densities := [11.0, 22.0, 33.0, 44.0, 55.0, 66.0, 77.0, 88.0]
	var types := [WorldGrid.BlockType.EMPTY, WorldGrid.BlockType.VILLAGE, WorldGrid.BlockType.CITY, WorldGrid.BlockType.MILITARY,
		WorldGrid.BlockType.HOSPITAL, WorldGrid.BlockType.FIRESTATION, WorldGrid.BlockType.WATER]
	for index in range(types.size()):
		scatterer.profiles.decoration_for(types[index]).scattering = densities[index]
	scatterer.profiles.road_debris.scattering = densities[7]
	for test in [[WorldGrid.BlockType.EMPTY, 11.0], [WorldGrid.BlockType.VILLAGE, 22.0], [WorldGrid.BlockType.CITY, 33.0],
		[WorldGrid.BlockType.MILITARY, 44.0], [WorldGrid.BlockType.HOSPITAL, 55.0], [WorldGrid.BlockType.FIRESTATION, 66.0], [WorldGrid.BlockType.WATER, 77.0]]:
		_check(scatterer.scattering_for(test[0]) == test[1], "装饰密度从对应资源读取")
	_check(scatterer.road_debris_scattering == 88.0, "道路碎屑密度从独立配置读取")

func _check_source_rejection() -> void:
	var events := FileAccess.get_file_as_string(Source.ORIGINAL_EVENTS).split("\n")
	var table := load("res://loot/loot_tables.tres") as LootTable
	for index in range(Source.NORMAL_NAMES.size()):
		var corrupted := events.duplicate()
		var header := "          - IF %s.Sprite:cnd.CompareInstanceVar(iv[%d], =, %d)" % [
			Source.ORIGINAL_LOOT_POINT, Source.ORIGINAL_LOOT_POOL_VARIABLE, Source.LegacyPool.FOOD + index]
		var removed := 0
		var in_trigger := false
		var in_normal := false
		for line_index in range(corrupted.size()):
			var line := corrupted[line_index].strip_edges(false, true)
			if line.begins_with("    - IF " + Source.ORIGINAL_FUNCTION_ROUTER + ".Function:cnd.OnFunction("):
				in_trigger = "OnFunction(\"Trigger_spawn\")" in line
				in_normal = false
			if in_trigger and line == "      - IF System.System:cnd.Else()":
				in_normal = true
			if in_trigger and in_normal and line.begins_with(header):
				corrupted[line_index] = ""
				removed += 1
		_check(removed == 1, "缺分支反例实际移除一个标题：" + Source.NORMAL_NAMES[index])
		var candidate := table.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as LootTable
		var diagnostics := {"errors": []}
		Source._import_normal_spawn_chances(corrupted, candidate, diagnostics)
		_check("普通分支缺少概率来源：" + Source.NORMAL_NAMES[index] in diagnostics.errors, "缺少来源分支必须失败：" + Source.NORMAL_NAMES[index])
		_check(candidate.pools[Source.POOL_KEYS[index]].spawn_chance == -1.0, "缺来源的池不能保留 100% 概率")
		if Source.POOL_KEYS[index] in [LootTable.FOOD, LootTable.GUN_RACK]:
			var path := OUTPUT.path_join("missing_" + Source.POOL_KEYS[index] + ".txt")
			var file := FileAccess.open(path, FileAccess.WRITE)
			_check(file != null and file.store_string("\n".join(corrupted)), "保存生成器拒绝输入：" + path)
	print("LOOT_WORLD_MISSING_SOURCE_BRANCHES_REJECTED=%d" % Source.NORMAL_NAMES.size())

func _check_vehicle_variants() -> void:
	for name in ["car_regular", "car_regular_vert", "car_police_vert", "car_van", "car_hatch"]:
		var vehicle := load("res://environment/objects/" + name + ".tscn").instantiate() as Vehicle
		var sprite := vehicle.get_node("Sprite") as Sprite2D
		_check(vehicle.variants.size() == mini(vehicle.color_count, sprite.vframes), "车辆颜色数量与变体配置一致：" + name)
		for variant in vehicle.variants:
			_check(variant != null and variant.sprite_row >= 0 and variant.sprite_row < sprite.vframes and variant.loot_pool != null,
				"车辆变体贴图行与池有效：" + name)
		vehicle.free()

func _search_vehicle_baseline(world: Node2D) -> void:
	var service: Node = world.loot_service
	var initial: Dictionary = service.metrics(world)
	_check(initial.ground_items == 245, "种子一、关卡零包含残骸掉落的初始地面数量为 245 件")
	print("LOOT_WORLD_INITIAL_LOOT ground=%d peak=%d" % [initial.ground_items, initial.peak_ground_items])
	var vehicle: Vehicle
	for node in world.ground.locations_root.find_children("*", "", true, false):
		if node is Vehicle and node.scene_file_path.ends_with("car_regular.tscn"):
			vehicle = node
			break
	_check(vehicle != null, "固定种子有普通车辆供峰值复测")
	if vehicle == null:
		return
	var point := vehicle.get_node("LootAnchors/LootPoint") as LootPoint
	var original: LootTable = service.table
	var isolated := original.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as LootTable
	isolated.pools[point.pool.key].spawn_chance = 1.0
	service.table = isolated
	var search := vehicle.get_node("InteractionArea") as SearchableInteraction
	search.interact(world.player)
	await _frames(2)
	_check(vehicle.is_opened() and search.is_searched() and point.get_spawned_item() != null, "重建旧峰值测量的一次必出车辆搜索")
	service.table = original

func _check_world_loot(world: Node2D) -> void:
	var points := 0
	for node in world.find_children("*", "", true, false):
		points += int(node is LootPoint)
	var service: Node = world.loot_service
	var metrics: Dictionary = service.metrics(world)
	_check(points == 624, "种子一、关卡零包含三个残骸锚点，共 624 个战利品点")
	_check(metrics.points == 618, "种子一、关卡零包含三个残骸登记点，共 618 个登记点")
	_check(metrics.peak_ground_items == 246, "种子一、关卡零搜车后的地面峰值为 246 件")
	print("LOOT_WORLD_WORLD_LOOT seed=1 level=0 points=%d registered=%d peak=%d ground=%d" % [points, metrics.points, metrics.peak_ground_items, metrics.ground_items])

func _check_anchor_containers(world: Node2D) -> void:
	var checked := 0
	for node in world.find_children("*", "", true, false):
		if node is LootPoint:
			_check(node.pool != null and not node.pool.weighted_item_ids.is_empty(), "世界每个锚点都有有效池")
			_check(node.container == node.get_parent().get_parent(), "场景锚点的导出容器引用已解析")
			checked += 1
	_check(checked == 624, "所有世界锚点都验证容器引用，包括残骸锚点")
	print("LOOT_WORLD_ANCHOR_CONTAINERS=%d" % checked)

func _screenshots(world: Node2D) -> void:
	world.player.set_physics_process(false)
	world.player.status.process_mode = Node.PROCESS_MODE_DISABLED
	var house: Building
	for building in world._buildings:
		if building.scene_file_path.ends_with("village_yellow.tscn"):
			house = building
			break
	_check(house != null, "截图有实际黄色村屋")
	if house == null:
		return
	var positions := [Vector2(51, 25), Vector2(0, -90), Vector2(10, -20)]
	var names := ["outdoor", "behind", "indoor"]
	var expected := [1.0, 0.25, 0.0]
	for index in range(positions.size()):
		world.player.global_position = house.to_global(positions[index])
		var camera := world.player.get_node("Camera2D") as Camera2D
		camera.reset_smoothing()
		camera.force_update_scroll()
		await _frames(4)
		_check(is_equal_approx(house.get_node("Outside").self_modulate.a, expected[index]), "截图屋顶透明度：" + names[index])
		await RenderingServer.frame_post_draw
		var path := OUTPUT.path_join("roof_" + names[index] + ".png")
		_check(root.get_texture().get_image().save_png(path) == OK, "保存截图：" + names[index])
		print("LOOT_WORLD_SCREENSHOT=%s roof_alpha=%.2f door_alpha=%.2f" % [path, house.get_node("Outside").self_modulate.a, house.get_node("Door").self_modulate.a])
	var heli := load("res://environment/objects/heli_crash.tscn").instantiate() as Node2D
	heli.position = house.global_position + Vector2(500, 100)
	world.entities.add_child(heli)
	var fader := heli.get_node("BehindFader") as BehindFader
	world.player.global_position = Vector2((fader._left + fader._right) * 0.5, fader._threshold_y - WorldGrid.BLOCK_PX * 2)
	var camera := world.player.get_node("Camera2D") as Camera2D
	camera.position = world.player.to_local(heli.global_position)
	camera.reset_smoothing()
	camera.force_update_scroll()
	await _frames(4)
	_check(is_equal_approx(fader._sprites[0].self_modulate.a, 0.4), "独立相机显示残骸时，远处北侧玩家仍触发可见淡出")
	await RenderingServer.frame_post_draw
	var path := OUTPUT.path_join("fader_remote_north.png")
	_check(root.get_texture().get_image().save_png(path) == OK, "保存残骸远处北侧淡出截图")
	print("LOOT_WORLD_FADER_REMOTE_NORTH distance=%d alpha=%.2f screenshot=%s" % [WorldGrid.BLOCK_PX * 2, fader._sprites[0].self_modulate.a, path])

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_errors += 1
		print("FAIL " + message)

func _frames(count: int) -> void:
	for frame in range(count):
		await physics_frame
		await create_timer(0.0, true, true, true).timeout
