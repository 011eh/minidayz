extends Node2D

const SOURCES := [
	["背包物品.CSV", "number_item", preload("res://item/res/script/number_item_resource.gd")],
	["状态物品.CSV", "status_item", preload("res://item/res/script/status_item_resource.gd")],
	["工具.CSV", "craft", preload("res://item/res/script/durability_item_resource.gd")],
	["近战武器.CSV", "melee_weapon", preload("res://item/res/script/melee_weapon_resource.gd")],
	["远程武器.CSV", "ranged_weapon", preload("res://item/res/script/ranged_weapon_resource.gd")],
	["穿戴物品.CSV", "gear", preload("res://item/res/script/gear_resource.gd")],
]

func _ready() -> void:
	for index in range(SOURCES.size()):
		$Control/ResGenerate.get_child(index).pressed.connect(create_res_file_by_csv.bind(index))
		$Control/ResFileInfoPrinter.get_child(index).pressed.connect(print_res_dictionary.bind(index))

static func read_resources(item_type: int) -> Dictionary:
	var result := {"resources": [], "errors": [], "skipped": []}
	var csv_path := "res://dev_res/data/" + String(SOURCES[item_type][0])
	var file := FileAccess.open(csv_path, FileAccess.READ)
	if file == null:
		result.errors.append("无法打开 " + csv_path)
		return result
	var headers := file.get_csv_line()
	var seen := {}
	while not file.eof_reached():
		var values := file.get_csv_line()
		if values.size() == 1 and values[0].is_empty():
			continue
		if values.size() != headers.size() or not values[0].is_valid_int():
			result.errors.append("列数或本项目物品 id 无效：" + csv_path)
			continue
		var row := {}
		for index in range(headers.size()):
			if not headers[index].is_empty():
				row[headers[index]] = values[index]
		var type: ItemResource = SOURCES[item_type][2].new()
		if seen.has(int(row.id)):
			result.errors.append("重复物品：" + row.item_name)
		seen[int(row.id)] = true
		type.set_meta("source_path", row.source_path)
		if type is NumberItemResource:
			if row.get("consumable_enabled", "0") == "1":
				type.consumable = ConsumableEffect.new()
				type.consumable.resource_scene_unique_id = "consumable"
			if row.get("is_ammo", "0") == "1":
				type.ammo = AmmoData.new()
				type.ammo.resource_scene_unique_id = "ammo"
			if float(row.get("water_per_use", "0")) > 0.0 or float(row.get("food_per_use", "0")) > 0.0:
				type.portions = PortionData.new()
				type.portions.resource_scene_unique_id = "portions"
		for field in row:
			if field in ["source_path", "consumable_enabled", "is_ammo", "icon_atlas", "icon_region", "slot_icon_atlas", "slot_icon_region"]:
				continue
			if field == "ammo_types":
				type.set_meta("ammo_ids", JSON.parse_string(row[field]))
				continue
			var target: Resource = type
			var property_name: String = field
			if field in ["health", "hunger", "drink", "heat", "fills_thirst", "infection_chance", "vitamin_seconds", "cures_infection", "use_seconds", "use_sound", "use_sound_db"] and type is NumberItemResource:
				target = type.consumable
			elif field.begins_with("projectile_"):
				target = type.ammo
				property_name = field.trim_prefix("projectile_")
			elif field in ["water_per_use", "food_per_use"]:
				target = type.portions
			if target == null:
				continue
			_set_csv_property(target, property_name, row[field], result.errors)
		type.icon = _icon(row.icon_atlas, row.icon_region, "icon", result.errors)
		type.slot_icon = _icon(row.slot_icon_atlas, row.slot_icon_region, "slot_icon", result.errors)
		result.resources.append(type)
	return result

static func _set_csv_property(target: Resource, name: String, value: String, errors: Array) -> void:
	var kind := -1
	for property in target.get_property_list():
		if property.name == name and property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			kind = property.type
			break
	if kind == -1:
		errors.append("未知字段 " + name)
		return
	if value.is_empty():
		return
	match kind:
		TYPE_INT, TYPE_FLOAT:
			if not value.is_valid_float() or not is_finite(value.to_float()):
				errors.append("非法数值 " + name)
			else:
				target.set(name, int(value.to_float()) if kind == TYPE_INT else value.to_float())
		TYPE_BOOL:
			if value not in ["0", "1", "false", "true"]:
				errors.append("非法布尔值 " + name)
			else:
				target.set(name, value in ["1", "true"])
		TYPE_STRING, TYPE_STRING_NAME:
			target.set(name, value)
		TYPE_OBJECT:
			var loaded: Resource = load(value)
			if loaded == null:
				errors.append("资源不存在 " + value)
			else:
				target.set(name, loaded)
		_:
			errors.append("不支持的字段 " + name)

static func _icon(path: String, rect: String, local_id: String, errors: Array) -> AtlasTexture:
	var coordinates: Variant = JSON.parse_string(rect)
	if not coordinates is Array or coordinates.size() != 4:
		errors.append("非法图标区域 " + rect)
		return null
	var icon := AtlasTexture.new()
	icon.resource_scene_unique_id = local_id
	icon.atlas = load(path)
	icon.region = Rect2(float(coordinates[0]), float(coordinates[1]), float(coordinates[2]), float(coordinates[3]))
	return icon

static func generate_all(output_root := "res://item/res") -> Dictionary:
	return _generate(range(SOURCES.size()), output_root)

static func _generate(types: Array, output_root: String) -> Dictionary:
	var result := {"paths": [], "errors": [], "skipped": []}
	var pending := {}
	for item_type in types:
		var rows := read_resources(item_type)
		result.errors.append_array(rows.errors)
		result.skipped.append_array(rows.skipped)
		var directory := output_root.path_join(SOURCES[item_type][1])
		for resource in rows.resources:
			var source_path := _resource_source_path(item_type, resource)
			if source_path.is_empty():
				result.errors.append("缺少资源路径：本项目物品 id %d（%s）" % [resource.id, resource.item_name])
				continue
			var path := directory.path_join(source_path.get_file())
			if pending.has(path):
				result.errors.append("输出路径重复 " + path)
			pending[path] = {"resource": resource, "source_path": source_path}
	if not result.errors.is_empty():
		return result
	var by_id := {}
	for entry in pending.values():
		by_id[entry.resource.id] = entry.resource
	for entry in pending.values():
		var type: ItemResource = entry.resource
		if type is RangedWeaponResource:
			var ids: Variant = type.get_meta("ammo_ids", [])
			if not ids is Array:
				result.errors.append("非法弹药数组 " + type.item_name)
				continue
			for id in ids:
				var ammo: NumberItemResource = by_id.get(int(id)) as NumberItemResource
				if ammo == null:
					ammo = load(_csv_path_for(int(id))) as NumberItemResource
				if ammo == null or ammo.ammo == null:
					result.errors.append("不兼容的弹药类型 " + type.item_name)
				else:
					type.ammo_types.append(ammo)
	if not result.errors.is_empty():
		return result
	for path in pending:
		pending[path].resource.resource_path = path
	for path in pending:
		var directory_error := DirAccess.make_dir_recursive_absolute(String(path).get_base_dir())
		if directory_error != OK:
			result.errors.append("无法创建输出目录 " + path)
			continue
		var existing_path: String = path if FileAccess.file_exists(path) else pending[path].source_path
		var existing_text := FileAccess.get_file_as_string(existing_path) if FileAccess.file_exists(existing_path) else ""
		var uid := _saved_uid(path) if FileAccess.file_exists(path) else ResourceUID.create_id()
		var save_error := ResourceSaver.save(pending[path].resource, path)
		if save_error == OK and uid != ResourceUID.INVALID_ID:
			save_error = ResourceSaver.set_uid(path, uid)
		if save_error != OK:
			result.errors.append("保存失败 %s: %s" % [path, error_string(save_error)])
		else:
			_stabilize_external_references(path, existing_text)
			result.paths.append(path)
	if types.size() == SOURCES.size() and result.errors.is_empty():
		var database := ItemDatabase.new()
		for path in pending:
			database.items.append(load(path))
		database.items.sort_custom(func(a: ItemResource, b: ItemResource) -> bool: return a.id < b.id)
		var registry_path := "res://item/item_database.tres" if output_root == "res://item/res" else output_root.path_join("item_database.tres")
		var text := FileAccess.get_file_as_string(registry_path) if FileAccess.file_exists(registry_path) else ""
		var uid := _saved_uid(registry_path)
		if ResourceSaver.save(database, registry_path) != OK or ResourceSaver.set_uid(registry_path, uid) != OK:
			result.errors.append("注册表保存失败")
		else:
			_stabilize_external_references(registry_path, text)
			result.database_path = registry_path
	result.paths.sort()
	return result

static func _resource_source_path(item_type: int, resource: ItemResource) -> String:
	if resource.has_meta("source_path"):
		return resource.get_meta("source_path")
	var file_name := String(resource.item_name).to_snake_case().validate_filename()
	if file_name.is_empty():
		return ""
	return "res://item/res".path_join(SOURCES[item_type][1]).path_join(file_name + ".tres")

static func _saved_uid(path: String) -> int:
	var pattern := RegEx.create_from_string('uid="([^"]+)"')
	var header := FileAccess.get_file_as_string(path).get_slice("\n", 0)
	var match := pattern.search(header)
	return ResourceUID.text_to_id(match.get_string(1)) if match != null else ResourceUID.create_id()

static func _stabilize_external_references(path: String, existing_text: String) -> void:
	# Runtime ResourceSaver omits external UIDs and randomizes their local IDs for fresh resources.
	var pattern := RegEx.create_from_string('\\[ext_resource type="([^"]+)"(?: uid="[^"]+")? path="([^"]+)" id="([^"]+)"\\]')
	var existing_ids := {}
	for match in pattern.search_all(existing_text):
		existing_ids[match.get_string(2)] = match.get_string(3)
	var text := FileAccess.get_file_as_string(path)
	for match in pattern.search_all(text):
		var resource_path := match.get_string(2)
		var previous_id := match.get_string(3)
		var stable_id: String = existing_ids.get(resource_path, previous_id)
		var uid := ResourceLoader.get_resource_uid(resource_path)
		var uid_text := ' uid="%s"' % ResourceUID.id_to_text(uid) if uid != ResourceUID.INVALID_ID else ""
		var declaration := '[ext_resource type="%s"%s path="%s" id="%s"]' % [match.get_string(1), uid_text, resource_path, stable_id]
		text = text.replace(match.get_string(), declaration).replace('ExtResource("%s")' % previous_id, 'ExtResource("%s")' % stable_id)
	# ResourceSaver sorts fresh external IDs before they are restored; preserve declaration order too.
	var declarations := {}
	for match in pattern.search_all(text):
		declarations[match.get_string(2)] = match.get_string()
	var paths: Array = declarations.keys()
	var existing_paths: Array = existing_ids.keys()
	paths.sort_custom(func(first: String, second: String) -> bool:
		var first_rank := existing_paths.find(first)
		var second_rank := existing_paths.find(second)
		if first_rank == -1 and second_rank == -1:
			return first < second
		if first_rank == -1:
			return false
		if second_rank == -1:
			return true
		return first_rank < second_rank
	)
	var lines := text.split("\n")
	var declaration_index := 0
	for index in range(lines.size()):
		if pattern.search(lines[index]) != null:
			lines[index] = declarations[paths[declaration_index]]
			declaration_index += 1
	text = "\n".join(lines)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)

func create_res_file_by_csv(item_type: int) -> void:
	var result := _generate([item_type], "res://item/res")
	for message in result.errors:
		push_error(message)
	print("GENERATED=%d ERRORS=%d SKIPPED=%d" % [result.paths.size(), result.errors.size(), result.skipped.size()])

func print_res_dictionary(item_type: int) -> void:
	var rows := read_resources(item_type)
	for resource in rows.resources:
		var path := _resource_source_path(item_type, resource)
		print("\t%d: preload('%s')," % [resource.id, path])

static func _csv_path_for(id: int) -> String:
	for source in SOURCES:
		var file := FileAccess.open("res://dev_res/data/" + String(source[0]), FileAccess.READ)
		var headers := file.get_csv_line()
		while not file.eof_reached():
			var row := file.get_csv_line()
			if row.size() == headers.size() and row[0].is_valid_int() and row[0].to_int() == id:
				return row[headers.find("source_path")]
	return ""
