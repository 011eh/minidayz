extends SceneTree

const Source = preload("res://dev_res/verify/loot_source_data.gd")
const MAP_PATH := "res://item/res/origin_item_map.tres"
const TABLE_PATH := "res://loot/loot_tables.tres"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var mapping := Source.read_mapping()
	var diagnostics := {}
	var args := OS.get_cmdline_user_args()
	var events_path := Source.ORIGINAL_EVENTS
	var events_index := args.find("--events")
	if events_index >= 0:
		if events_index + 1 >= args.size():
			print("ERROR --events 缺少事件来源文件")
			quit(1)
			return
		events_path = args[events_index + 1]
	var table := Source.build_table(mapping, diagnostics, events_path)
	var original_names: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Source.ORIGINAL_NAMES))
	var seen := {}
	for index in range(mapping.original_ids.size()):
		var original_item_id := mapping.original_ids[index]
		var project_item_id := mapping.project_ids[index]
		if seen.has(original_item_id) or ItemCreator.get_resource(project_item_id) == null:
			diagnostics.errors.append("非法映射：导入物品 id %d（%s）→ 本项目物品 id %d（%s）" % [
				original_item_id, mapping.original_names[index], project_item_id, mapping.project_names[index]])
		seen[original_item_id] = true
	for error in diagnostics.errors:
		print("ERROR " + error)
	if not diagnostics.errors.is_empty():
		quit(1)
		return
	var map_error := OK
	var existing_map := load(MAP_PATH) as OriginItemMap
	if existing_map == null or existing_map.original_ids != mapping.original_ids or existing_map.project_ids != mapping.project_ids:
		print("ERROR 编号映射已变化；此工具仅生成战利品资源。")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute("res://loot/pools")
	for key in table.pools:
		var pool := table.pools[key]
		var path := "res://loot/pools/%s.tres" % key
		var error := Source.save_generated(pool, path)
		if error == OK:
			error = Source.annotate_item_lists(path, mapping)
		if error != OK:
			quit(1)
			return
		pool.take_over_path(path)
	var table_error := Source.save_generated(table, TABLE_PATH)
	for key in table.pools:
		var pool := table.pools[key]
		print("POOL=%s NAME=%s ENTRIES=%d SPAWN_CHANCE=%.8f" % [key, pool.display_name, pool.weighted_item_ids.size(), pool.spawn_chance])
	print("LOOT_GENERATED origin_items=%d mapped=%d unmapped=%d pools=%d dropped_entries=%d spawn_rules=%d map_save=%d table_save=%d" % [
		original_names.size(), mapping.original_ids.size(), original_names.size() - mapping.original_ids.size(),
		table.pools.size(), diagnostics.dropped_entries, table.item_rules.size(), map_error, table_error])
	quit(0 if map_error == OK and table_error == OK else 1)
