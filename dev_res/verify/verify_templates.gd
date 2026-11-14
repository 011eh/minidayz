extends SceneTree


const Support = preload("res://dev_res/verify/verify_support.gd")
const TEMPLATE_ROOT := "res://environment/location_template"
const CHECK_T9_Y_SORT := true
const REFERENCE_EXCEPTIONS := {}
const TEMPLATE_SET_PATH := "res://environment/world/world_templates.tres"
const BOUNDS_MIN := -20.0
const BOUNDS_MAX := WorldGrid.BLOCK_PX - BOUNDS_MIN

var _log := Support.EngineLog.new()
var _errors := 0
var _warnings := 0
var _placeholders := 0
var _allow_placeholders := 0
var _only := ""
var _host: Node2D


func _initialize() -> void:
	OS.add_logger(_log)
	call_deferred("_run")


func _run() -> void:
	create_timer(600.0).timeout.connect(func() -> void:
		_error("验证超时")
		_finish(1))
	var args := Support.parse_args(OS.get_cmdline_user_args(), ["--allow-placeholders", "--only"])
	if args.has("error"):
		_error(args.error)
		_finish(1)
		return
	var allowance: String = args.get("--allow-placeholders", "0")
	if not allowance.is_valid_int() or allowance.to_int() < 0:
		_error("--allow-placeholders 必须是非负整数")
		_finish(1)
		return
	_allow_placeholders = allowance.to_int()
	_only = args.get("--only", "")
	_host = Node2D.new()
	root.add_child(_host)
	var references := _template_references()
	var paths: PackedStringArray = []
	for directory in DirAccess.get_directories_at(TEMPLATE_ROOT):
		if directory != "pool":
			_scan(TEMPLATE_ROOT.path_join(directory), paths)
	paths.sort()
	if paths.is_empty():
		_error("没有找到匹配的模板：%s" % _only)
	for path in paths:
		await _verify_template(path, references)
	_collect_engine_errors("模板扫描")
	print("TEMPLATES=%d ERRORS=%d WARNINGS=%d PLACEHOLDERS=%d" % [
		paths.size(), _errors, _warnings, _placeholders])
	_finish(1 if _errors > 0 or _placeholders > _allow_placeholders else 0)


func _scan(directory: String, paths: PackedStringArray) -> void:
	for file in DirAccess.get_files_at(directory):
		var path := directory.path_join(file)
		if file.ends_with(".tscn") and (_only.is_empty() or path.contains(_only)):
			paths.append(path)
	for child in DirAccess.get_directories_at(directory):
		if child != "pool":
			_scan(directory.path_join(child), paths)


func _template_references() -> Dictionary:
	var references := {}
	var templates := load(TEMPLATE_SET_PATH) as BlockTemplateSet
	if templates == null:
		_error("T7 模板注册表无法加载：%s" % TEMPLATE_SET_PATH)
		return references
	if templates.road_checkpoint != null:
		references[templates.road_checkpoint.resource_path] = true
	for error in templates.validation_errors():
		_error("T7 " + error)
	for key in templates.pools:
		var pool := templates.pools[key]
		if pool == null:
			_error("T7 模板注册表存在空池：%s" % key)
			continue
		for entry in pool.entries:
			if entry != null:
				references[entry.resource_path] = true
	return references


func _verify_template(path: String, references: Dictionary) -> void:
	var before_warnings := _warnings
	var before_placeholders := _placeholders
	var slot_count := 0
	var scene := load(path) as PackedScene
	if scene == null:
		_error("T1 无法加载：%s" % path)
	else:
		var instance := scene.instantiate()
		var template := instance as LocationTemplate
		if template == null:
			_error("T1 根节点不是 LocationTemplate：%s" % path)
			instance.free()
		else:
			for warning in template._get_configuration_warnings():
				_error("T11 模板配置无效：%s %s" % [path, warning])
			_verify_fishing(template, path)
			if template.slots == null:
				_error("T2 缺少 Slots：%s" % path)
			else:
				var names := {}
				for child in template.slots.get_children():
					if names.has(child.name):
						_error("T6 Slots 下重名：%s/%s" % [path, child.name])
					names[child.name] = true
					if child is RepeatLine:
						slot_count += child.count
						_verify_slot(child, path)
						for warning in child._get_configuration_warnings():
							_error("T2 RepeatLine 配置无效：%s/%s %s" % [path, child.name, warning])
						continue
					if child is ScatterGrid:
						_verify_scatter(child, path)
						continue
					if not child is TemplateSlot:
						_error("T2 Slots 下不是 TemplateSlot、RepeatLine 或 ScatterGrid：%s/%s" % [path, child.name])
						continue
					slot_count += 1
					_verify_slot(child, path)
				if CHECK_T9_Y_SORT and (not template.y_sort_enabled or not template.slots.y_sort_enabled):
					_error("T9 y-sort 未开启：%s" % path)
			var markers := template.get_node_or_null("Markers")
			if markers == null:
				_error("T10 缺少 Markers：%s" % path)
			else:
				for child in markers.get_children():
					if not child is ZombieSpawnPoint:
						_error("T10 Markers 下不是 ZombieSpawnPoint：%s/%s" % [path, child.name])
					elif child.frame_candidates.is_empty() or child.spawn_chance < 0.0 or child.spawn_chance > 1.0:
						_error("T10 标记候选或概率无效：%s/%s" % [path, child.name])
			template.free()
			if not references.has(path):
				if REFERENCE_EXCEPTIONS.has(path):
					print("T7 EXEMPT %s：%s" % [path, REFERENCE_EXCEPTIONS[path]])
				else:
					_warning("T7 未被模板池引用：%s" % path)
			for seed_value in range(1, 6):
				var first: Array = await _build_list(scene, path, seed_value)
				var second: Array = await _build_list(scene, path, seed_value)
				if first != second:
					_error("T8 同种子生成物不同：%s seed=%d" % [path, seed_value])
	_collect_engine_errors(path)
	print("%s SLOTS=%d PLACEHOLDERS=%d WARNINGS=%d" % [path, slot_count,
		_placeholders - before_placeholders, _warnings - before_warnings])


func _verify_fishing(template: LocationTemplate, path: String) -> void:
	if path.get_file() not in ["water_3.tscn", "water_south_3.tscn", "water_west_3.tscn", "water_east_3.tscn"]:
		return
	# Gameplay scripts are loaded after autoload registration, during scene instantiation.
	var fishing := template.get_node_or_null(^"Fishing") as Node2D
	var candidates: PackedVector2Array = fishing.get("candidate_positions") if fishing != null else PackedVector2Array()
	if fishing == null or fishing.get_script() == null \
			or fishing.get_script().resource_path != "res://environment/objects/fishing/fish_nest_slot.gd" or candidates.size() != 4:
		_error("POND_FISHING_SLOT 四岸候选缺失：" + path)
		return
	var expected := [Vector2(150, 480), Vector2(810, 480), Vector2(480, 150), Vector2(480, 810)]
	if fishing.get("pond_center") != Vector2(480, 480):
		_error("POND_FISHING_CENTER 池塘中心不符合水图案：" + path)
	for point in candidates:
		var local := template.to_local(fishing.to_global(point))
		if not expected.has(local):
			_error("POND_FISHING_CARDINAL 候选未覆盖独立四方向水岸：%s %s" % [path, local])
		else:
			expected.erase(local)
	if not expected.is_empty():
		_error("POND_FISHING_CARDINAL 缺少水岸方向：%s %s" % [path, expected])
	var ground := load("res://environment/ground.tscn").instantiate() as Node2D
	var pattern := (ground.get_node("WaterLayer") as TileMapLayer).tile_set.get_pattern(Ground.WATER_PATTERN_ID)
	var cells := pattern.get_used_cells()
	var seen := {}
	for point in candidates:
		var local := template.to_local(fishing.to_global(point))
		var cell := Vector2i(floori(local.x / WorldGrid.TILE_PX), floori(local.y / WorldGrid.TILE_PX)) - Ground.WATER_PATTERN_OFFSET
		var shore := false
		for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			shore = shore or not cells.has(cell + direction)
		if not local.is_finite() or local.x < 0.0 or local.y < 0.0 \
				or local.x >= WorldGrid.BLOCK_PX or local.y >= WorldGrid.BLOCK_PX \
				or not cells.has(cell) or not shore or seen.has(point):
			_error("POND_FISHING_SHORE 候选不在独立水图案岸格或重复：%s %s" % [path, point])
		seen[point] = true
	ground.free()

func _verify_slot(slot: TemplateSlot, path: String) -> void:
	var label := "%s/%s" % [path, slot.name]
	var placeholder := slot.pool == null or slot.pool.entries.is_empty()
	if slot.pool != null:
		placeholder = slot.pool.entries.all(func(entry: PackedScene) -> bool: return entry == null)
		if not placeholder and slot.pool.entries.has(null):
			print("T3 EMPTY_PICK %s：null 候选表示留空。" % label)
	if placeholder:
		_placeholders += 1
	for entry in slot.entry_offsets:
		if entry == null or entry.scene == null or slot.pool == null or not slot.pool.entries.has(entry.scene):
			_error("T4 候选偏移不属于槽位池：%s" % label)
	var offsets: Array[Vector2] = []
	if slot.pool != null:
		for entry in slot.pool.entries:
			if entry != null:
				offsets.append(slot.entry_offset(entry))
	if offsets.is_empty():
		offsets.append(Vector2.ZERO)
	for offset in offsets:
		var lower := slot.position + offset - slot.position_jitter.abs()
		var upper := slot.position + offset + slot.position_jitter.abs()
		if slot is RepeatLine:
			var jitter := slot.position_jitter.abs()
			var local_bounds := Rect2(offset - jitter, jitter * 2.0)
			var first_bounds := slot.transform * local_bounds
			local_bounds.position += slot.spacing * (slot.count - 1)
			var bounds := first_bounds.merge(slot.transform * local_bounds)
			lower = bounds.position
			upper = bounds.end
		if lower.x < BOUNDS_MIN or lower.y < BOUNDS_MIN or upper.x > BOUNDS_MAX or upper.y > BOUNDS_MAX:
			_warning("T5 标称落点越界：%s min=%s max=%s" % [label, lower, upper])
			break


func _verify_scatter(scatter: ScatterGrid, path: String) -> void:
	var label := "%s/%s" % [path, scatter.name]
	for warning in scatter._get_configuration_warnings():
		_error("T2 ScatterGrid 配置无效：%s %s" % [label, warning])
	var last_cell := Vector2(scatter.columns - 1, scatter.rows - 1) * scatter.cell_size
	var bounds := scatter.transform * Rect2(scatter.primary_inset, last_cell + scatter.primary_range)
	if scatter.fallback_pool != null:
		bounds = bounds.merge(scatter.transform * Rect2(Vector2.ZERO, last_cell + scatter.fallback_range))
	if bounds.position.x < BOUNDS_MIN or bounds.position.y < BOUNDS_MIN or bounds.end.x > BOUNDS_MAX or bounds.end.y > BOUNDS_MAX:
		_warning("T5 散布范围越界：%s bounds=%s" % [label, bounds])


func _build_list(scene: PackedScene, path: String, seed_value: int) -> Array:
	var instance := scene.instantiate()
	var template := instance as LocationTemplate
	if template == null:
		_error("T8 构建实例不是 LocationTemplate：%s" % path)
		instance.free()
		return []
	_host.add_child(template)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	template.build(rng)
	await process_frame
	await process_frame
	var result: Array = []
	if template.slots == null:
		_error("T8 build 后缺少 Slots：%s" % path)
	else:
		for child in template.slots.get_children():
			if child is TemplateSlot or child is ScatterGrid:
				_error("T8 build 后仍有未展开节点：%s/%s" % [path, child.name])
		for spawned in Support.spawned_nodes(template):
			var loot_error := Support.loot_coverage_error(spawned)
			if not loot_error.is_empty():
				_error("T12 " + loot_error)
			result.append([spawned.scene_file_path, template.to_local(spawned.global_position),
				Support.spawn_frame_text(spawned)])
	result.sort_custom(func(a: Array, b: Array) -> bool:
		if a[0] != b[0]:
			return a[0] < b[0]
		if a[1] == b[1]:
			return a[2] < b[2]
		return a[1].y < b[1].y or (a[1].y == b[1].y and a[1].x < b[1].x))
	template.queue_free()
	await process_frame
	_collect_engine_errors("T8 %s seed=%d" % [path, seed_value])
	return result


func _collect_engine_errors(context: String) -> void:
	for event in _log.take_events():
		_error("%s 引擎日志：%s" % [context, Support.event_text(event)])


func _error(message: String) -> void:
	_errors += 1
	print("ERROR ", message)


func _warning(message: String) -> void:
	_warnings += 1
	print("WARNING ", message)


func _finish(code: int) -> void:
	OS.remove_logger(_log)
	quit(code)
