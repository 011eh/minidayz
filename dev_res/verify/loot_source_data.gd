class_name LootSourceData
extends RefCounted

const ORIGINAL_ROOT := "res://origin/others/文档/datajs_export/"
const NORMAL_POOLS := ORIGINAL_ROOT + "parsed/loot_tables.json"
const ORIGINAL_NAMES := ORIGINAL_ROOT + "parsed/item_names.json"
const ORIGINAL_EVENTS := ORIGINAL_ROOT + "game_events.decoded.txt"
const MAP_CSV := "res://dev_res/data/origin_item_map.csv"

const ORIGINAL_FUNCTION_ROUTER := "t180"
const ORIGINAL_LOOT_POINT := "t209"
const ORIGINAL_BUNKER_CONTAINER := "t793"
const ORIGINAL_AMOUNT_VARIABLE := 1
const ORIGINAL_WEAPON_DURABILITY_VARIABLE := 6
const ORIGINAL_LOADED_AMMO_VARIABLE := 3
const ORIGINAL_BUNKER_POOL_VARIABLE := 0
const ORIGINAL_ITEM_ID_PARAMETER := 0
const ORIGINAL_LOOT_POOL_VARIABLE := 0
const ORIGINAL_FARMER_PERK_VARIABLE := "perk_farmer"

enum LegacyPool {
	FOOD = 1,
	HOUSEHOLD = 2,
	CLOTHING = 3,
	GENERAL = 4,
	TOOLS = 5,
	MEDICAL = 6,
	LARGE_GENERAL = 7,
	POLICE_AMMO = 8,
	ADVANCED_MILITARY = 9,
	FARM = 10,
	MILITARY = 11,
	POLICE_EQUIPMENT = 12,
	LARGE_HOUSEHOLD = 13,
	SUPERMARKET = 14,
	RARE_MILITARY = 15,
	SMALL_MISC = 16,
	VENDING = 17,
	ARMORY = 18,
	GUN_RACK = 19,
	HOUSEHOLD_VARIANT = 20,
	ELITE_MILITARY = 21,
	BUNKER_SUPPLIES = 51,
	BUNKER_EQUIPMENT = 52,
	BUNKER_SPECIAL = 53,
	VEHICLE_CIVILIAN = 101,
	VEHICLE_UTILITY = 102,
	VEHICLE_POLICE = 103,
	HUNTER_WEAPONS = 111,
	HUNTER_SUPPLIES = 112,
	HUNTER_MEAT = 113
}
const POOL_KEYS: Array[StringName] = [
	LootTable.FOOD,
	LootTable.HOUSEHOLD,
	LootTable.CLOTHING,
	LootTable.GENERAL,
	LootTable.TOOLS,
	LootTable.MEDICAL,
	LootTable.LARGE_GENERAL,
	LootTable.POLICE_AMMO,
	LootTable.ADVANCED_MILITARY,
	LootTable.FARM,
	LootTable.MILITARY,
	LootTable.POLICE_EQUIPMENT,
	LootTable.LARGE_HOUSEHOLD,
	LootTable.SUPERMARKET,
	LootTable.RARE_MILITARY,
	LootTable.SMALL_MISC,
	LootTable.VENDING,
	LootTable.ARMORY,
	LootTable.GUN_RACK,
	LootTable.HOUSEHOLD_VARIANT,
	LootTable.ELITE_MILITARY,
	LootTable.BUNKER_SUPPLIES,
	LootTable.BUNKER_EQUIPMENT,
	LootTable.BUNKER_SPECIAL,
	LootTable.VEHICLE_CIVILIAN,
	LootTable.VEHICLE_UTILITY,
	LootTable.VEHICLE_POLICE,
	LootTable.HUNTER_WEAPONS,
	LootTable.HUNTER_SUPPLIES,
	LootTable.HUNTER_MEAT
]

const NORMAL_NAMES := ["食物饮料", "民居杂物", "衣物", "综合", "工具手枪", "医疗",
	"大型综合", "警用弹药", "高级军事", "农舍园艺", "军营", "警局装备", "大型民居",
	"超市", "稀有军事", "小型杂物", "售货机", "军械", "武器架", "民居变体", "精锐军事"]

static func read_mapping() -> OriginItemMap:
	var result := OriginItemMap.new()
	var file := FileAccess.open(MAP_CSV, FileAccess.READ)
	if file == null:
		return result
	file.get_csv_line()
	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.size() < 4 or not row[0].is_valid_int():
			continue
		result.original_ids.append(row[0].to_int())
		result.original_names.append(row[1])
		result.project_ids.append(row[2].to_int())
		result.project_names.append(row[3])
	return result

static func save_generated(resource: Resource, path: String, preserve_subresource_ids := true) -> Error:
	var previous := _regex("uid=\"([^\"]+)\"").search(FileAccess.get_file_as_string(path).get_slice("\n", 0)) if FileAccess.file_exists(path) else null
	var uid := ResourceUID.text_to_id(previous.get_string(1)) if previous != null else ResourceUID.create_id()
	if previous != null and preserve_subresource_ids:
		_preserve_resource_ids(resource, load(path))
	var error := ResourceSaver.save(resource, path)
	if error != OK:
		return error
	# headless ResourceSaver 省略 UID；通过引擎生成 / 设置资源身份，并保留脚本的外部 UID。
	error = ResourceSaver.set_uid(path, uid)
	var text := FileAccess.get_file_as_string(path)
	var references := _regex("(?m)^\\[ext_resource type=\"([^\"]+)\" path=\"([^\"]+)\" id=\"([^\"]+)\"\\]$")
	for reference in references.search_all(text):
		var target := reference.get_string(2)
		var target_uid := FileAccess.get_file_as_string(target + ".uid").strip_edges() if target.ends_with(".gd") \
			else ResourceUID.id_to_text(ResourceLoader.get_resource_uid(target))
		if target_uid == "uid://<invalid>" and FileAccess.file_exists(target):
			# Newly saved resources have not reached the editor's UID index yet.
			var header := _regex("uid=\"([^\"]+)\"").search(FileAccess.get_file_as_string(target).get_slice("\n", 0))
			if header != null:
				target_uid = header.get_string(1)
		text = text.replace(reference.get_string(), "[ext_resource type=\"%s\" uid=\"%s\" path=\"%s\" id=\"%s\"]" % [reference.get_string(1), target_uid, target, reference.get_string(3)])
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file.store_string(text):
		return ERR_CANT_CREATE
	return error

static func _preserve_resource_ids(value: Variant, previous: Variant) -> void:
	if value == previous:
		return
	if value is Resource and previous is Resource:
		value.resource_scene_unique_id = previous.resource_scene_unique_id
		for property in value.get_property_list():
			var key: String = property.name
			if property.usage & PROPERTY_USAGE_STORAGE and key != "script" and not key.begins_with("resource_"):
				_preserve_resource_ids(value.get(key), previous.get(key))
	elif value is Array and previous is Array:
		for index in range(mini(value.size(), previous.size())):
			_preserve_resource_ids(value[index], previous[index])
	elif value is Dictionary and previous is Dictionary:
		for key in value:
			if previous.has(key):
				_preserve_resource_ids(value[key], previous[key])

static func build_table(mapping: OriginItemMap, diagnostics: Dictionary, events_path: String = ORIGINAL_EVENTS) -> LootTable:
	diagnostics.dropped_entries = 0
	diagnostics.errors = []
	var table := LootTable.new()
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(NORMAL_POOLS))
	var events := FileAccess.get_file_as_string(events_path).split("\n")
	for pool_id in range(LegacyPool.FOOD, LegacyPool.ELITE_MILITARY + 1):
		var raw_pool: Dictionary = source.loot_point_types[str(pool_id)]
		var imported := PackedInt32Array()
		for raw_id in raw_pool.pool:
			var original_item_id := int(raw_id)
			var weight := int(raw_pool.weights.get(str(original_item_id), 1))
			for repeat in range(weight):
				_append_mapped(imported, original_item_id, mapping, diagnostics)
		var pool := LootPool.new()
		pool.key = key_for_legacy_pool(pool_id)
		pool.display_name = NORMAL_NAMES[pool_id - LegacyPool.FOOD]
		pool.source_description = "%s池（导入池号 %d）" % [pool.display_name, pool_id]
		pool.weighted_item_ids = imported
		pool.rare_military = pool.key == LootTable.RARE_MILITARY
		table.pools[pool.key] = pool
		if imported.size() + _missing_weight(raw_pool, mapping) != int(raw_pool.weighted_count):
			diagnostics.errors.append("普通池 %s 的原始权重计数不一致" % table.pools[key_for_legacy_pool(pool_id)].display_name)
	_import_normal_spawn_chances(events, table, diagnostics)
	for pool_id in [LegacyPool.BUNKER_SUPPLIES, LegacyPool.BUNKER_EQUIPMENT, LegacyPool.BUNKER_SPECIAL]:
		_import_bunker(events, pool_id, mapping, table, diagnostics)
	_import_extra_pools(events, mapping, table, diagnostics)
	table.item_rules = _spawn_rules(events, mapping)
	return table

static func _import_normal_spawn_chances(events: PackedStringArray, table: LootTable, diagnostics: Dictionary) -> void:
	var branch_regex := _regex("^          - IF " + ORIGINAL_LOOT_POINT + ".Sprite:cnd.CompareInstanceVar\\(iv\\[%d\\], =, ([0-9]+)\\)" % ORIGINAL_LOOT_POOL_VARIABLE)
	var in_trigger := false
	var in_normal := false
	var pool_id := -1
	var found_branches: Dictionary[StringName, bool] = {}
	for index in range(NORMAL_NAMES.size()):
		table.pools[POOL_KEYS[index]].spawn_chance = -1.0
	for raw_line in events:
		var line := raw_line.strip_edges(false, true)
		if line.begins_with("    - IF " + ORIGINAL_FUNCTION_ROUTER + ".Function:cnd.OnFunction("):
			in_trigger = "OnFunction(\"Trigger_spawn\")" in line
			in_normal = false
		if not in_trigger:
			continue
		if line == "      - IF System.System:cnd.Else()":
			in_normal = true
		if not in_normal:
			continue
		var branch := branch_regex.search(line)
		if branch != null:
			pool_id = branch.get_string(1).to_int()
			var key := key_for_legacy_pool(pool_id)
			if not table.pools.has(key):
				diagnostics.errors.append("普通分支没有对应的具名池：" + LegacyPool.find_key(pool_id))
				pool_id = -1
				continue
			found_branches[key] = true
			table.pools[key].spawn_chance = 1.0
		elif line.begins_with("            - IF System.System:cnd.Compare(") and pool_id >= 0:
			table.pools[key_for_legacy_pool(pool_id)].spawn_chance = _gate_chance(line, diagnostics, table.pools[key_for_legacy_pool(pool_id)].display_name)
	for index in range(NORMAL_NAMES.size()):
		if not found_branches.has(POOL_KEYS[index]):
			diagnostics.errors.append("普通分支缺少概率来源：" + NORMAL_NAMES[index])

static func annotate_item_lists(path: String, mapping: OriginItemMap) -> Error:
	var text := FileAccess.get_file_as_string(path)
	var lists := _regex("(?m)^((?:weighted_item_ids|project_item_ids) = PackedInt32Array\\(([^)]*)\\))[^\\n]*")
	for list in lists.search_all(text):
		var labels := PackedStringArray()
		for project_item_id in _integers(list.get_string(2)):
			var index := mapping.project_ids.find(project_item_id)
			if index < 0:
				return ERR_INVALID_DATA
			labels.append("本项目物品 id %d（%s）" % [project_item_id, mapping.project_names[index]])
		text = text.replace(list.get_string(), list.get_string(1) + " ; " + "、".join(labels))
	var file := FileAccess.open(path, FileAccess.WRITE)
	return OK if file != null and file.store_string(text) else ERR_CANT_CREATE

static func _gate_chance(line: String, diagnostics: Dictionary, label: String) -> float:
	var choice := _regex("Compare\\(System:exp.choose\\(([0-9, ]+)\\), (=|≠), ([0-9]+)\\)").search(line)
	if choice != null:
		var values := _integers(choice.get_string(1))
		var matches := 0
		for value in values:
			if value == choice.get_string(3).to_int():
				matches += 1
		var chance := float(matches) / values.size()
		return chance if choice.get_string(2) == "=" else 1.0 - chance
	var rounded := _regex("Compare\\(System:exp.round\\(System:exp.random\\(([0-9]+), ([0-9]+)\\)\\), (=|≠), ([0-9]+)\\)").search(line)
	if rounded != null:
		var lower := rounded.get_string(1).to_int()
		var upper := rounded.get_string(2).to_int()
		var target := rounded.get_string(4).to_int()
		if upper > lower and target >= lower and target <= upper:
			var chance := (0.5 if target in [lower, upper] else 1.0) / float(upper - lower)
			return chance if rounded.get_string(3) == "=" else 1.0 - chance
	diagnostics.errors.append("无法解析出货概率门：" + label)
	return -1.0

static func _append_mapped(into: PackedInt32Array, original_item_id: int, mapping: OriginItemMap, diagnostics: Dictionary) -> void:
	var project_item_id := mapping.project_id(original_item_id)
	if project_item_id < 0:
		diagnostics.dropped_entries += 1
	else:
		into.append(project_item_id)

static func _missing_weight(pool: Dictionary, mapping: OriginItemMap) -> int:
	var result := 0
	for raw_id in pool.pool:
		if mapping.project_id(int(raw_id)) < 0:
			result += int(pool.weights.get(str(int(raw_id)), 1))
	return result

static func _regex(pattern: String) -> RegEx:
	var regex := RegEx.new()
	regex.compile(pattern)
	return regex

static func _integers(text: String) -> PackedInt32Array:
	var result := PackedInt32Array()
	for value in text.split(","):
		result.append(value.strip_edges().to_int())
	return result

static func _import_bunker(events: PackedStringArray, pool_id: int, mapping: OriginItemMap, table: LootTable, diagnostics: Dictionary) -> void:
	var header := "%s.Sprite:cnd.CompareInstanceVar(iv[%d], =, %d)" % [ORIGINAL_BUNKER_CONTAINER, ORIGINAL_BUNKER_POOL_VARIABLE, pool_id]
	var start := -1
	for index in range(events.size()):
		if header in events[index]:
			start = index
			break
	if start < 0:
		diagnostics.errors.append("找不到地堡池 %s" % LegacyPool.find_key(pool_id))
		return
	var choice_regex := _regex("SetVar\\(randy, System:exp.choose\\(([0-9, ]+)\\)\\)")
	var bundle_regex := _regex("CompareVar\\(randy, =, ([0-9]+)\\)")
	var item_regex := _regex("CallFunction\\(\"Spawn_drop\", ([0-9]+),")
	var offset_regex := _regex('%s\\.Sprite:exp\\.X\\(\\)(?: ([+-]) ([0-9]+))?\\)?, \\(%s\\.Sprite:exp\\.Y\\(\\) ([+-]) ([0-9]+)\\)' % [ORIGINAL_BUNKER_CONTAINER, ORIGINAL_BUNKER_CONTAINER])
	var choices := PackedInt32Array()
	var bundles := {}
	var offsets := {}
	var current_bundle := -1
	for index in range(start + 1, events.size()):
		var line := events[index]
		if line.begins_with("      - IF " + ORIGINAL_BUNKER_CONTAINER + ".Sprite:cnd.CompareInstanceVar(iv[%d], =," % ORIGINAL_BUNKER_POOL_VARIABLE):
			break
		var choice_match := choice_regex.search(line)
		if choices.is_empty() and choice_match != null:
			choices = _integers(choice_match.get_string(1))
		var bundle_match := bundle_regex.search(line)
		if bundle_match != null and line.begins_with("        - IF"):
			current_bundle = bundle_match.get_string(1).to_int()
		var item_match := item_regex.search(line)
		if item_match != null and current_bundle > 0:
			if not bundles.has(current_bundle):
				bundles[current_bundle] = PackedInt32Array()
			_append_mapped(bundles[current_bundle], item_match.get_string(1).to_int(), mapping, diagnostics)
			if pool_id == LegacyPool.BUNKER_SPECIAL:
				var position_match := offset_regex.search(line)
				if position_match == null:
					diagnostics.errors.append("地堡特殊装备组合掉落坐标无法解析")
					continue
				if not offsets.has(current_bundle):
					offsets[current_bundle] = PackedVector2Array()
				var x := position_match.get_string(2).to_float() * (-1.0 if position_match.get_string(1) == "-" else 1.0)
				var y := position_match.get_string(4).to_float() * (-1.0 if position_match.get_string(3) == "-" else 1.0)
				offsets[current_bundle].append(Vector2(x, y))
	var pool := LootPool.new()
	pool.key = key_for_legacy_pool(pool_id)
	pool.display_name = {
		LegacyPool.BUNKER_SUPPLIES: "地堡补给组合的物品投影",
		LegacyPool.BUNKER_EQUIPMENT: "地堡装备组合的物品投影",
		LegacyPool.BUNKER_SPECIAL: "地堡特殊装备组合的物品投影",
	}[pool_id]
	pool.source_description = "%s（导入池号 %d）" % [pool.display_name, pool_id]
	var indices := bundles.keys()
	indices.sort()
	var imported_bundles: Dictionary[int, LootBundle] = {}
	for index in indices:
		var bundle := LootBundle.new()
		bundle.source_description = "%s的套装选择分支 %d" % [pool.display_name, index]
		bundle.project_item_ids = bundles[index]
		if pool_id == LegacyPool.BUNKER_SPECIAL:
			bundle.drop_offsets = offsets.get(index, PackedVector2Array())
		pool.bundles.append(bundle)
		imported_bundles[index] = bundle
	for index in choices:
		if not imported_bundles.has(index):
			diagnostics.errors.append("地堡套装选择缺少对应组合：" + pool.display_name)
			continue
		pool.bundle_choices.append(imported_bundles[index])
		pool.weighted_item_ids.append_array(imported_bundles[index].project_item_ids)
	table.pools[pool.key] = pool

static func _import_extra_pools(events: PackedStringArray, mapping: OriginItemMap, table: LootTable, diagnostics: Dictionary) -> void:
	var definitions := [
		[LegacyPool.VEHICLE_CIVILIAN, "车辆民用", 33319],
		[LegacyPool.VEHICLE_UTILITY, "车辆厢式", 33333],
		[LegacyPool.VEHICLE_POLICE, "车辆警用", 33348],
		[LegacyPool.HUNTER_WEAPONS, "猎人棚武器", 8187],
		[LegacyPool.HUNTER_SUPPLIES, "猎人棚补给", 8188],
		[LegacyPool.HUNTER_MEAT, "猎人棚生肉", 8189],
	]
	var regex := _regex("CallFunction\\(\"Spawn_drop\", System:exp.choose\\(([0-9, ]+)\\),")
	for definition in definitions:
		var found := regex.search(events[definition[2] - 1])
		var imported := PackedInt32Array()
		if found == null:
			diagnostics.errors.append("直接掉落表行已改变：%s" % definition[1])
		else:
			for original_item_id in _integers(found.get_string(1)):
				_append_mapped(imported, original_item_id, mapping, diagnostics)
		var pool := LootPool.new()
		pool.key = key_for_legacy_pool(definition[0])
		pool.display_name = definition[1]
		pool.source_description = "%s的直接掉落调用（数据行 %d）" % [pool.display_name, definition[2]]
		pool.weighted_item_ids = imported
		table.pools[pool.key] = pool
		var is_vehicle: bool = definition[0] in [LegacyPool.VEHICLE_CIVILIAN, LegacyPool.VEHICLE_UTILITY, LegacyPool.VEHICLE_POLICE]
		pool.spawn_chance = _gate_chance(events[definition[2] - 2], diagnostics, definition[1]) if is_vehicle else 1.0

static func _random_spec(expression: String) -> LootSample:
	var spec := LootSample.new()
	var choice := _regex("^System:exp.choose\\(([0-9, ]+)\\)$").search(expression)
	if choice != null:
		spec.choices = _integers(choice.get_string(1))
		return spec
	var random := _regex("^System:exp.round\\(System:exp.random\\(([0-9, ]+)\\)\\)$").search(expression)
	if random != null:
		var limits := _integers(random.get_string(1))
		spec.mode = LootSample.Mode.ROUNDED_RANGE
		spec.limits = Vector2i(limits[0] if limits.size() > 1 else 0, limits[-1])
		return spec
	if expression.is_valid_int():
		spec.choices = PackedInt32Array([expression.to_int()])
		return spec
	return null

static func _spawn_rules(events: PackedStringArray, mapping: OriginItemMap) -> Array[LootSpawnRule]:
	var rules: Dictionary[int, LootSpawnRule] = {}
	var branch_regex := _regex("^    - IF " + ORIGINAL_FUNCTION_ROUTER + ".Function:cnd.CompareParam\\(%d, =, ([0-9]+)\\)" % ORIGINAL_ITEM_ID_PARAMETER)
	var create_regex := _regex("CreateObject\\((t[0-9]+), \"items_on_ground\",")
	var variable_regex := _regex("SetInstanceVar\\(iv\\[([0-9]+)\\], (.+)\\)$")
	var bonus_regex := _regex("AddInstanceVar\\(iv\\[%d\\], ([0-9]+)\\)$" % ORIGINAL_AMOUNT_VARIABLE)
	var in_spawn_drop := false
	var project_item_id := -1
	var item_object := ""
	var farmer_condition := false
	for raw_line in events:
		var line := raw_line.strip_edges(false, true)
		if line.begins_with("  - IF " + ORIGINAL_FUNCTION_ROUTER + ".Function:cnd.OnFunction("):
			in_spawn_drop = "OnFunction(\"Spawn_drop\")" in line
		if not in_spawn_drop:
			continue
		var branch := branch_regex.search(line)
		if branch != null:
			project_item_id = mapping.project_id(branch.get_string(1).to_int())
			item_object = ""
			farmer_condition = false
		if project_item_id < 0:
			continue
		var created := create_regex.search(line)
		if created != null:
			item_object = created.get_string(1)
		if ("CompareVar(%s, =, 1)" % ORIGINAL_FARMER_PERK_VARIABLE) in line:
			farmer_condition = true
			continue
		if farmer_condition:
			farmer_condition = false
			var bonus := bonus_regex.search(line)
			if bonus != null and not item_object.is_empty() and (item_object + ".Sprite:act.AddInstanceVar") in line:
				if not rules.has(project_item_id):
					rules[project_item_id] = _new_rule(project_item_id, mapping)
				rules[project_item_id].farmer_bonus = bonus.get_string(1).to_int()
			continue
		if item_object.is_empty() or not (item_object + ".Sprite:act.SetInstanceVar") in line:
			continue
		var variable := variable_regex.search(line)
		if variable == null:
			continue
		var variable_id := variable.get_string(1).to_int()
		var spec := _random_spec(variable.get_string(2))
		if spec == null:
			continue
		var category := ItemCreator.get_resource(project_item_id)
		var field := ""
		if variable_id == ORIGINAL_WEAPON_DURABILITY_VARIABLE and line.begins_with("    >"):
			field = "durability"
		elif variable_id == ORIGINAL_AMOUNT_VARIABLE and line.begins_with("    >"):
			field = "durability" if category is DurabilityItemResource else "number"
			if category is NumberItemResource and category.portions != null and category.portions.water_per_use > 0.0:
				field = "water"
			var status_resource := ItemCreator.get_resource(project_item_id) as StatusItemResource if category is NumberItemResource else null
			if status_resource != null and status_resource.portions != null and status_resource.portions.food_per_use > 0.0:
				field = "food"
		elif variable_id == ORIGINAL_LOADED_AMMO_VARIABLE and category is RangedWeaponResource:
			field = "loaded"
		if field.is_empty():
			continue
		if not rules.has(project_item_id):
			rules[project_item_id] = _new_rule(project_item_id, mapping)
		rules[project_item_id].set(field, spec)
		if field == "loaded":
			rules[project_item_id].loaded_chance = 0.5 if line.begins_with("      >") else 1.0
	var result: Array[LootSpawnRule] = []
	result.assign(rules.values())
	return result

static func _new_rule(project_item_id: int, mapping: OriginItemMap) -> LootSpawnRule:
	var rule := LootSpawnRule.new()
	rule.project_item_id = project_item_id
	rule.project_item_name = mapping.project_names[mapping.project_ids.find(project_item_id)]
	return rule

static func key_for_legacy_pool(original_pool_id: int) -> StringName:
	var index := LegacyPool.values().find(original_pool_id)
	return POOL_KEYS[index] if index >= 0 else &""

static func comparable(value: Variant) -> Variant:
	if value is Resource:
		var result := {}
		for property in value.get_property_list():
			var key: String = property.name
			if property.usage & PROPERTY_USAGE_STORAGE and key != "script" and not key.begins_with("resource_"):
				result[key] = comparable(value.get(key))
		return result
	if value is Dictionary:
		var result := {}
		for key in value:
			result[key] = comparable(value[key])
		return result
	if value is Array:
		var result: Array = []
		for entry in value:
			result.append(comparable(entry))
		return result
	return value
