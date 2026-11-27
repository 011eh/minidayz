extends SceneTree


const Support = preload("res://dev_res/verify/verify_support.gd")
const WORLD_PATH := "res://environment/ground.tscn"
const BASELINE_PATH := "res://dev_res/verify/baseline/world_digest.json"
const SECTIONS: PackedStringArray = ["grid", "ground", "water", "pavement", "decoration", "objects"]
const CHECK_W5_Y_SORT := true
const CHECK_W6_REPEAT := true
const CHECK_W7_GAS_STATIONS := true
const LOCATION_NAMES := {
	WorldGrid.BlockType.VILLAGE: "village",
	WorldGrid.BlockType.CITY: "city",
	WorldGrid.BlockType.MILITARY: "military",
	WorldGrid.BlockType.MILITARY_UPGRADED: "military",
	WorldGrid.BlockType.HOSPITAL: "hospital",
	WorldGrid.BlockType.FIRESTATION: "firestation",
	WorldGrid.BlockType.SECRET: "secret",
}
const WORLD_MARGIN_PX := float(WorldGrid.TILE_PX)
const CAMP_NEIGHBOR_SCENES: PackedStringArray = [
	"res://environment/location_template/village/village_4.tscn",
	"res://environment/location_template/village/village_9.tscn",
	"res://environment/location_template/city/city_6.tscn",
	"res://environment/location_template/military/military_5.tscn",
	"res://environment/location_template/hospital/hospital_11.tscn",
	"res://environment/location_template/fire_station/fire_station_15.tscn",
]

var _log := Support.EngineLog.new()
var _errors := 0
var _warnings := 0
var _dev_events := 0
var _max_gen_ms := 0.0
var _max_nodes := 0


func _initialize() -> void:
	OS.add_logger(_log)
	call_deferred("_run")


func _run() -> void:
	create_timer(600.0).timeout.connect(func() -> void:
		_error("验证超时")
		_finish(1))
	var args := Support.parse_args(OS.get_cmdline_user_args(),
		["--sections", "--seeds", "--levels"], ["--write-baseline"])
	if args.has("error"):
		_error(args.error)
		_finish(1)
		return
	var seeds := Support.integer_list(args.get("--seeds", "1,2,3,4,5"), -9223372036854775808, 9223372036854775807)
	var levels := Support.integer_list(args.get("--levels", "0,1,2,3"), 0, 3)
	var sections: PackedStringArray = args.get("--sections", ",".join(SECTIONS)).split(",", true)
	if seeds.is_empty() or 0 in seeds or levels.is_empty():
		_error("--seeds 必须是非零整数列表；--levels 必须是关卡 0–3 的列表，均不可重复")
	for section in sections:
		if section not in SECTIONS or sections.count(section) != 1:
			_error("未知或重复的摘要段：%s" % section)
	if _errors > 0:
		_finish(1)
		return
	var write_baseline: bool = args.get("--write-baseline", false)
	var baseline := {}
	if not write_baseline:
		if not FileAccess.file_exists(BASELINE_PATH):
			print("BASELINE_MISSING ", BASELINE_PATH)
			_finish(2)
			return
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(BASELINE_PATH)) != OK or not json.data is Dictionary:
			_error("基线不是有效的 JSON 对象")
			_finish(1)
			return
		baseline = json.data
	var scene := load(WORLD_PATH) as PackedScene
	if scene == null:
		_error("W1 整图场景无法加载")
		_finish(1)
		return
	var digests := {}
	var started := Time.get_ticks_usec()
	for seed_value in seeds:
		for level_value in levels:
			var key := "%d:%d" % [seed_value, level_value]
			var digest: Dictionary = await _generate_digest(scene, seed_value, level_value, key)
			if CHECK_W6_REPEAT:
				var repeated: Dictionary = await _generate_digest(scene, seed_value, level_value, key + " repeat")
				for section in SECTIONS:
					if digest[section] != repeated[section]:
						_error("W6 同进程重复生成不同：%s:%s" % [key, section])
				if digest.event_sites != repeated.event_sites:
					_error("Special location layout changed during repeated generation: " + key)
			digests[key] = digest
			if not write_baseline:
				_compare(key, digest, baseline, sections)
	_collect_engine_errors("整图校验结束")
	var total_ms := (Time.get_ticks_usec() - started) / 1000.0
	print("WORLDS=%d ERRORS=%d WARNINGS=%d DEV_EVENTS=%d total_ms=%.2f max_gen_ms=%.2f max_nodes=%d" % [
		digests.size(), _errors, _warnings, _dev_events, total_ms, _max_gen_ms, _max_nodes])
	if _errors == 0 and write_baseline:
		if DirAccess.make_dir_recursive_absolute(BASELINE_PATH.get_base_dir()) != OK:
			_error("无法创建基线目录")
		else:
			var file := FileAccess.open(BASELINE_PATH, FileAccess.WRITE)
			if file == null or not file.store_string(JSON.stringify(digests, "\t") + "\n"):
				_error("无法写入基线")
			else:
				print("BASELINE_WRITTEN ", BASELINE_PATH)
	_finish(1 if _errors > 0 else 0)


func _generate_digest(scene: PackedScene, seed_value: int, level_value: int, key: String) -> Dictionary:
	var started := Time.get_ticks_usec()
	var ground = scene.instantiate()
	ground.map_seed = seed_value
	ground.level = level_value
	root.add_child(ground)
	await process_frame
	await process_frame
	var gen_ms := (Time.get_ticks_usec() - started) / 1000.0
	var nodes := Support.node_count(ground)
	_max_gen_ms = maxf(_max_gen_ms, gen_ms)
	_max_nodes = maxi(_max_nodes, nodes)
	print("WORLD %s gen_ms=%.2f nodes=%d" % [key, gen_ms, nodes])
	_check_invariants(ground, level_value, key)
	var result := {
		"grid": _grid_digest(ground),
		"ground": _layer_digest(ground.get_node_or_null("GroundLayer"), key + ":ground"),
		"water": _layer_digest(ground.get_node_or_null("WaterLayer"), key + ":water", true),
		"pavement": _pavement_digest(ground.pavement_cells),
		"decoration": _layer_digest(ground.get_node_or_null("DecorationLayer"), key + ":decoration"),
		"objects": _objects_digest(ground),
		"event_sites": _feature_digest(ground.grid),
	}
	ground.queue_free()
	await process_frame
	_collect_engine_errors(key)
	return result


func _check_invariants(ground: Ground, level_value: int, key: String) -> void:
	_check_pavement(ground, key)
	var grid := ground.grid
	if grid == null:
		_error("W2 %s 缺少 WorldGrid" % key)
		return
	_check_event_sites(grid, level_value, key)
	var all_types: Array[WorldGrid.BlockType] = []
	all_types.assign(WorldGrid.BlockType.values())
	if grid.blocks_of(all_types).size() != WorldGrid.SIZE_IN_BLOCKS * WorldGrid.SIZE_IN_BLOCKS:
		_error("W2 %s 网格格数或类型不符" % key)
		return
	var counts := {}
	var expected_blocks := {}
	for y in range(WorldGrid.SIZE_IN_BLOCKS):
		for x in range(WorldGrid.SIZE_IN_BLOCKS):
			var type := grid.get_block(Vector2i(x, y))
			if LOCATION_NAMES.has(type):
				var location_name: String = LOCATION_NAMES[type]
				counts[location_name] = counts.get(location_name, 0) + 1
			expected_blocks[Vector2i(x, y)] = true
	var profile := WorldGenerator.profile_for(level_value)
	var expected_counts := {"village": profile.village_count, "city": profile.city_count,
		"military": profile.military_count, "hospital": profile.hospital_count,
		"firestation": profile.firestation_count, "secret": profile.secret_count, "gas": profile.gas_station_total}
	var upgraded_count := grid.blocks_of([WorldGrid.BlockType.MILITARY_UPGRADED]).size()
	print("MILITARY_UPGRADED %s expected=%d actual=%d" % [key, level_value, upgraded_count])
	if upgraded_count != level_value:
		_error("W2 %s 升级军营数量不符" % key)
	var range_count := grid.blocks_of([WorldGrid.BlockType.SHOOTING_RANGE]).size()
	var expected_ranges := 1 if level_value >= 1 else 0
	print("SHOOTING_RANGE %s expected=%d actual=%d" % [key, expected_ranges, range_count])
	if range_count != expected_ranges:
		_error("W2 %s 射击场数量不符" % key)
	if CHECK_W7_GAS_STATIONS:
		_check_gas_stations(grid, expected_counts["gas"], key)
	for location_name in expected_counts:
		if location_name == "gas":
			continue
		if counts.get(location_name, 0) != expected_counts[location_name]:
			if location_name == "secret" and counts.get(location_name, 0) == 0 and not _has_secret_candidate(grid):
				_warnings += 1
				print("WARNING W2 SECRET_UNAVAILABLE %s target=%d eligible=0 actual=0" % [
					key, expected_counts[location_name]])
				continue
			_error("W2 %s %s expected=%d actual=%d" % [key, location_name,
				expected_counts[location_name], counts.get(location_name, 0)])
	var locations := ground.get_node_or_null("Locations")
	if locations == null:
		_error("W3 %s 缺少 Locations" % key)
		return
	var actual_blocks := {}
	var arm_cells := {}
	for cell in ground.connection_arm_cells:
		arm_cells[cell] = true
	var arm_occupants := 0
	if CHECK_W5_Y_SORT:
		_check_y_sort(locations, ground, key)
		for layer_name in ["GroundLayer", "SandLayer", "DecorationLayer", "WaterLayer"]:
			var layer := ground.get_node_or_null(NodePath(layer_name)) as TileMapLayer
			if layer == null or layer.z_index >= 0:
				_error("W5 %s 地面层未置于生成物下方：%s" % [key, layer_name])
	for child in locations.get_children():
		var template := child as LocationTemplate
		if template == null:
			_error("W3 %s Locations 下不是 LocationTemplate：%s" % [key, child.name])
			continue
		var block := _template_block(template)
		if CHECK_W5_Y_SORT:
			_check_y_sort(template.slots, ground, key)
		actual_blocks[block] = actual_blocks.get(block, 0) + 1
		if not expected_blocks.has(block):
			_error("W3 %s 未开放模板的地块存在模板：%s" % [key, block])
		if template.position != WorldGrid.block_origin_px(block):
			_error("W3 %s 模板不在地块原点：%s" % [key, block])
		var lower := template.global_position - Vector2.ONE * WORLD_MARGIN_PX
		var upper := template.global_position + Vector2.ONE * (WorldGrid.BLOCK_PX + WORLD_MARGIN_PX)
		for spawned in Support.spawned_nodes(template):
			if CHECK_W5_Y_SORT:
				_check_y_sort(spawned, ground, key)
			var point := spawned.global_position
			var cell := ground.ground_layer.local_to_map(ground.ground_layer.to_local(point))
			if not spawned is ZombieSpawnPoint and arm_cells.has(cell):
				arm_occupants += 1
				var violation := "CONNECTION_ARM_BUILDING" if spawned is Building or spawned.has_meta(&"scatter_building_rect") else "CONNECTION_ARM_OCCUPIED"
				_error("W9 %s %s block=%s cell=%s object=%s" % [violation, key, block, cell, spawned.scene_file_path])
			if point.x < lower.x or point.y < lower.y or point.x > upper.x or point.y > upper.y:
				_warnings += 1
				print("WARNING W4 %s block=%s %s position=%s" % [key, block, spawned.scene_file_path, point])
	for block in expected_blocks:
		if actual_blocks.get(block, 0) != 1:
			_error("W3 %s 地块模板数量不符：block=%s expected=1 actual=%d" % [
				key, block, actual_blocks.get(block, 0)])
	print("TEMPLATE_COVERAGE %s expected=%d actual=%d empty=%d water=%d shooting_range=%d" % [
		key, expected_blocks.size(), actual_blocks.size(),
		grid.blocks_of([WorldGrid.BlockType.EMPTY]).size(), grid.blocks_of([WorldGrid.BlockType.WATER]).size(), range_count])
	print("CONNECTION_ARM_COVERAGE %s cells=%d occupants=%d" % [key, arm_cells.size(), arm_occupants])
	_check_shooting_range_decoration(ground, key)
	_check_road_layouts(ground, key)


func _check_road_layouts(ground: Ground, key: String) -> void:
	var selected: Dictionary[Vector2i, LocationTemplate] = {}
	var checkpoints := 0
	var camps := 0
	var empty_crossroads := 0
	var trees := 0
	var paved := {}
	for cell in ground.pavement_cells:
		paved[cell] = true
	for child in ground.locations_root.get_children():
		if child is LocationTemplate:
			selected[_template_block(child)] = child
	for block in selected:
		var template := selected[block]
		var type := ground.grid.get_block(block)
		if ground.templates.road_checkpoint != null and template.scene_file_path == ground.templates.road_checkpoint.resource_path:
			checkpoints += 1
			if type not in [WorldGrid.BlockType.ROAD_H, WorldGrid.BlockType.ROAD_H_UP, WorldGrid.BlockType.ROAD_H_DOWN]:
				_error("W11 CHECKPOINT_ON_INVALID_ROAD %s block=%s" % [key, block])
		if type == WorldGrid.BlockType.ROAD_CROSS:
			var expected := true
			for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var neighbor: Vector2i = block + direction
				var neighbor_type := ground.grid.get_block(neighbor)
				var road_neighbor := WorldGrid.is_road(neighbor_type) and neighbor_type not in [WorldGrid.BlockType.GAS_STATION_H, WorldGrid.BlockType.GAS_STATION_V]
				if not road_neighbor and (not selected.has(neighbor) or selected[neighbor].scene_file_path not in CAMP_NEIGHBOR_SCENES):
					expected = false
			if not template is CrossroadTemplate or template.camp_enabled != expected:
				_error("W12 CROSSROAD_CAMP_CONDITION %s block=%s expected=%s" % [key, block, expected])
			var markers := template.get_node_or_null("Markers")
			var occupants := template.slots.get_child_count() + (markers.get_child_count() if markers != null else 0)
			if (occupants > 0) != expected:
				_error("W12 CROSSROAD_CAMP_CONTENT %s block=%s expected=%s occupants=%d" % [key, block, expected, occupants])
			if expected:
				camps += 1
			else:
				empty_crossroads += 1
		if type not in [WorldGrid.BlockType.ROAD_H, WorldGrid.BlockType.ROAD_V,
				WorldGrid.BlockType.ROAD_H_UP, WorldGrid.BlockType.ROAD_H_DOWN,
				WorldGrid.BlockType.ROAD_V_LEFT, WorldGrid.BlockType.ROAD_V_RIGHT]:
			continue
		var poles: Array[Node2D] = []
		for spawned in template.slots.get_children():
			if spawned.scene_file_path == "res://environment/objects/pole.tscn":
				poles.append(spawned)
		for spawned in template.slots.get_children():
			if not spawned is ChoppableTree:
				continue
			trees += 1
			var cell := ground.ground_layer.local_to_map(ground.ground_layer.to_local(spawned.global_position))
			if paved.has(cell):
				_error("W13 ROAD_TREE_ON_PAVEMENT %s block=%s position=%s" % [key, block, spawned.position])
			for pole in poles:
				if Support.sprites_overlap(spawned.get_node("Sprite"), pole.get_node("Sprite")):
					_error("W13 ROAD_TREE_POLE_OVERLAP %s block=%s position=%s" % [key, block, spawned.position])
	if checkpoints > 1:
		_error("W11 TOO_MANY_CHECKPOINTS %s actual=%d" % [key, checkpoints])
	print("ROAD_LAYOUTS %s checkpoints=%d camps=%d empty_crossroads=%d trees=%d" % [
		key, checkpoints, camps, empty_crossroads, trees])


func _sprite_bounds(node: Node2D) -> Rect2:
	var sprite := node.get_node_or_null("Sprite") as Sprite2D
	return node.transform * sprite.transform * sprite.get_rect() if sprite != null else Rect2()


func _check_gas_stations(grid: WorldGrid, target: int, key: String) -> void:
	var gas_count := grid.blocks_of([WorldGrid.BlockType.GAS_STATION_H, WorldGrid.BlockType.GAS_STATION_V]).size()
	var eligible := gas_count + grid.blocks_of([WorldGrid.BlockType.ROAD_H, WorldGrid.BlockType.ROAD_V]).size()
	var expected := mini(target, eligible)
	print("GAS_STATIONS %s target=%d eligible=%d expected=%d actual=%d" % [key, target, eligible, expected, gas_count])
	if gas_count != expected:
		_error("W7 %s 加油站数量不符" % key)
	elif eligible < target:
		_warnings += 1
		print("WARNING W7 GAS_UNAVAILABLE %s target=%d eligible=%d actual=%d" % [key, target, eligible, gas_count])


func _check_shooting_range_decoration(ground: Ground, key: String) -> void:
	var paved := {}
	for cell in ground.pavement_cells:
		paved[cell] = true
	for cell in ground.decoration_layer.get_used_cells():
		var ground_cell := Vector2i(cell / DecorationScatterer.DECO_TILES_PER_GROUND_TILE)
		var block := Vector2i(ground_cell / WorldGrid.BLOCK_SIZE_IN_TILE)
		if ground.grid.get_block(block) == WorldGrid.BlockType.SHOOTING_RANGE and paved.has(ground_cell) and ground.decoration_layer.get_cell_source_id(cell) == ground.templates.decoration_for(WorldGrid.BlockType.EMPTY).atlas_source_id:
			_error("W10 SHOOTING_RANGE_GRASS_ON_PAVEMENT %s cell=%s" % [key, cell])


func _check_pavement(ground: Ground, key: String) -> void:
	var layer := ground.get_node_or_null("GroundLayer") as TileMapLayer
	if layer == null:
		_error("W8 %s 缺少路面所在的 GroundLayer" % key)
		return
	var cells := ground.pavement_cells
	var invalid := 0
	for cell in cells:
		var data := layer.get_cell_tile_data(cell)
		if not _is_pavement_tile(data):
			invalid += 1
			_error("W8 PAVEMENT_TILE_MISSING %s cell=%s source=%d atlas=%s" % [
				key, cell, layer.get_cell_source_id(cell), layer.get_cell_atlas_coords(cell)])
	print("PAVEMENT_COVERAGE %s cells=%d invalid=%d" % [key, cells.size(), invalid])


func _is_pavement_tile(data: TileData) -> bool:
	if data == null or data.terrain_set != Ground.PAVEMENT_TERRAIN_SET:
		return false
	# 当前 TileSet 只匹配角，未标中心地形；路面过渡 tile 也必须按角判断。
	for corner in [TileSet.CELL_NEIGHBOR_TOP_LEFT_CORNER, TileSet.CELL_NEIGHBOR_TOP_RIGHT_CORNER,
		TileSet.CELL_NEIGHBOR_BOTTOM_LEFT_CORNER, TileSet.CELL_NEIGHBOR_BOTTOM_RIGHT_CORNER]:
		if data.get_terrain_peering_bit(corner) == Ground.PAVEMENT_TERRAIN:
			return true
	return false


func _has_secret_candidate(grid: WorldGrid) -> bool:
	# 当前生成器要求候选中心位于内圈，且整个邻域为空；无候选时正常跳过秘密地点。
	for y in range(1, WorldGrid.SIZE_IN_BLOCKS - 1):
		for x in range(1, WorldGrid.SIZE_IN_BLOCKS - 1):
			var clear := true
			for neighbor_y in range(y - 1, y + 2):
				for neighbor_x in range(x - 1, x + 2):
					if grid.get_block(Vector2i(neighbor_x, neighbor_y)) != WorldGrid.BlockType.EMPTY:
						clear = false
			if clear:
				return true
	return false


func _check_event_sites(grid: WorldGrid, level: int, key: String) -> void:
	var counts := [[0, 1, 0], [2, 3, 1], [3, 5, 1], [4, 6, 1]][level] as Array
	var armored_types: Array[WorldGrid.BlockType] = [WorldGrid.BlockType.MILITARY_UPGRADED,
		WorldGrid.BlockType.FIRESTATION, WorldGrid.BlockType.ROAD_V,
		WorldGrid.BlockType.ROAD_V_LEFT, WorldGrid.BlockType.ROAD_V_RIGHT]
	var forest_available := grid.blocks_of([WorldGrid.BlockType.EMPTY]).size()
	var expected := [mini(counts[0], forest_available), mini(counts[1], grid.blocks_of(armored_types).size()),
		mini(counts[2], maxi(0, forest_available - counts[0]))]
	for feature in [WorldGrid.Feature.HELI_WRECK, WorldGrid.Feature.HAMMER_WRECK, WorldGrid.Feature.BUNKER_ENTRANCE]:
		var blocks := grid.blocks_with_feature(feature)
		if blocks.size() != expected[feature - 1]:
			_error("Special location count mismatch: %s %s expected=%d actual=%d" % [key,
				WorldGrid.Feature.keys()[feature], expected[feature - 1], blocks.size()])
		for block in blocks:
			var valid := grid.get_block(block) in armored_types if feature == WorldGrid.Feature.HAMMER_WRECK \
				else grid.get_block(block) == WorldGrid.BlockType.EMPTY
			if not valid:
				_error("Special location has an invalid block type: %s %s" % [key, block])
	print("EVENT_SITE_DIGEST %s %s" % [key, _feature_digest(grid)])

func _feature_digest(grid: WorldGrid) -> String:
	var records: PackedStringArray = []
	for entry in grid.feature_snapshot():
		records.append("%d,%d|%s" % [entry.block.x, entry.block.y, entry.feature])
	return "\n".join(records).sha256_text()

func _grid_digest(ground: Ground) -> String:
	var values: PackedStringArray = []
	for y in range(WorldGrid.SIZE_IN_BLOCKS):
		for x in range(WorldGrid.SIZE_IN_BLOCKS):
			values.append(str(ground.grid.get_block(Vector2i(x, y))))
	return ",".join(values).sha256_text()


func _layer_digest(layer: TileMapLayer, context: String, content_only := false) -> String:
	var lines: PackedStringArray = []
	if layer == null:
		_error("W1 缺少 TileMapLayer：%s" % context)
		return ""
	for cell: Vector2i in Support.sorted_cells(layer.get_used_cells()):
		# 世界基线覆盖内容网格，外围水带由地图边界用例逐格检查。
		if content_only and not Rect2i(0, 0, WorldGrid.TOTAL_SIZE_IN_TILE, WorldGrid.TOTAL_SIZE_IN_TILE).has_point(cell):
			continue
		var atlas := layer.get_cell_atlas_coords(cell)
		lines.append("%d,%d,%d,%d,%d,%d" % [cell.x, cell.y, layer.get_cell_source_id(cell),
			atlas.x, atlas.y, layer.get_cell_alternative_tile(cell)])
	return "\n".join(lines).sha256_text()


func _pavement_digest(cells: Array[Vector2i]) -> String:
	var lines: PackedStringArray = []
	for cell: Vector2i in Support.sorted_cells(cells):
		lines.append("%d,%d" % [cell.x, cell.y])
	return "\n".join(lines).sha256_text()


func _objects_digest(ground: Node2D) -> String:
	var lines: PackedStringArray = []
	var locations := ground.get_node_or_null("Locations")
	if locations != null:
		for child in locations.get_children():
			var template := child as LocationTemplate
			if template == null:
				continue
			var block := _template_block(template)
			for spawned in Support.spawned_nodes(template):
				if spawned is LootPoint:
					continue
				lines.append("%d,%d|%s|%s" % [block.x, block.y, spawned.scene_file_path,
					Support.position_text(template.to_local(spawned.global_position))] + Support.spawn_frame_text(spawned))
	lines.sort()
	return "\n".join(lines).sha256_text()


func _template_block(template: LocationTemplate) -> Vector2i:
	return Vector2i(roundi(template.position.x / WorldGrid.BLOCK_PX),
		roundi(template.position.y / WorldGrid.BLOCK_PX))


func _check_y_sort(node: Node, ground: Ground, key: String) -> void:
	var current := node
	while current != null:
		if current is Node2D and not current.y_sort_enabled:
			_error("W5 %s y-sort 未开启：%s" % [key, ground.get_path_to(current)])
		if current == ground:
			return
		current = current.get_parent()
	_error("W5 %s 父链未到达 Ground" % key)


func _compare(key: String, digest: Dictionary, baseline: Dictionary, sections: PackedStringArray) -> void:
	if not baseline.has(key) or not baseline[key] is Dictionary:
		_error("BASELINE_ENTRY_MISSING %s" % key)
		return
	for section in sections:
		if baseline[key].get(section, "") != digest.get(section, ""):
			_error("DIGEST_MISMATCH %s:%s expected=%s actual=%s" % [key, section,
				baseline[key].get(section, "<missing>"), digest.get(section, "<missing>")])


func _collect_engine_errors(context: String) -> void:
	for event in _log.take_events():
		if Support.is_dev_event(event):
			_dev_events += 1
			print("DEV_LOG %s %s" % [context, Support.event_text(event)])
		else:
			_error("W1 %s 引擎日志：%s" % [context, Support.event_text(event)])


func _error(message: String) -> void:
	_errors += 1
	print("ERROR ", message)


func _finish(code: int) -> void:
	OS.remove_logger(_log)
	quit(code)
