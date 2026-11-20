extends Node

const Support = preload("res://dev_res/verify/verify_support.gd")
const GALLERY := "res://dev_res/item_gallery/item_gallery.tscn"
const PICK_UI := "res://gui/pick_pile_item_ui.tscn"
const SLOT_UI := "res://gui/item_ui.tscn"
const TEMP_ROOT := "res://dev_res/verify/out/items_generated"
const VISUAL_BASELINE_PATH := "res://dev_res/verify/baseline/item_visuals.json"
const EXPECTED_CATEGORY_COUNTS := {&"number": 85, &"tool": 10, &"gear": 56, &"melee": 11, &"knife": 3, &"main": 25, &"pistol": 12}
const INTENTIONAL_NAMES := {
	"res://item/res/number_item/.22lr_ammo.tres": ["a.22lr Ammo", ".22lr Ammo"],
	"res://item/res/status_item/mre_ration_2.tres": ["MRE Ration", "MRE Ration 2"],
}
const EXPECTED_RECIPES := [
	["Bag", ItemTestIds.PROJECT_BAG, &"gear"], ["Improvised Bag", ItemTestIds.PROJECT_IMPROVISED_BAG, &"gear"],
	["Campfire Kit", ItemTestIds.PROJECT_CAMPFIRE_KIT, &"number"],
	["Campfire Kit", ItemTestIds.PROJECT_CAMPFIRE_KIT, &"number"],
	["Campfire Kit", ItemTestIds.PROJECT_CAMPFIRE_KIT, &"number"],
	["Crafted Arrow", ItemTestIds.PROJECT_CRAFTED_ARROW, &"number"],
	["Crafted Arrow", ItemTestIds.PROJECT_CRAFTED_ARROW, &"number"],
	["Crafted Arrow", ItemTestIds.PROJECT_CRAFTED_ARROW, &"number"],
	["Improvised Bow", ItemTestIds.PROJECT_IMPROVISED_BOW, &"main"],
	["Basic Fishing Rod", ItemTestIds.PROJECT_BASIC_FISHING_ROD, &"tool"],
]
const EXPECTED_CRAFT_SECONDS := [5.0, 5.0, 3.0, 3.0, 3.0, 5.0, 5.0, 5.0, 5.0, 4.0]
const EXPECTED_CRAFT_DROP_AT_FEET := [true, true, false, false, false, false, false, false, true, true]

var _log: Support.EngineLog
var _errors := 0
var _warnings := 0
var _resources := {}
var _visual_baseline := {}
var _host: Node2D

func run(engine_log: Support.EngineLog) -> void:
	_log = engine_log
	_host = Node2D.new()
	get_tree().root.add_child(_host)
	var args := Support.parse_args(OS.get_cmdline_user_args(), ["--capture-baseline", "--compare-baseline"])
	if args.has("error"):
		_error(args.error)
		_finish()
		return
	var baseline_data: Variant = JSON.parse_string(FileAccess.get_file_as_string(VISUAL_BASELINE_PATH))
	if not baseline_data is Dictionary:
		_error("V4 全物品视觉基线无效：" + VISUAL_BASELINE_PATH)
	else:
		_visual_baseline = baseline_data
	_check_tables()
	if args.has("--capture-baseline"):
		_write_baseline(args["--capture-baseline"])
	_check_items()
	_check_icon_negative_case()
	_check_equipment_icons()
	_check_gallery()
	_check_recipes()
	_check_generation()
	_check_origin_loot()
	if args.has("--compare-baseline"):
		_compare_baseline(args["--compare-baseline"])
	_finish()

func _check_origin_loot() -> void:
	var mapping := load("res://item/res/origin_item_map.tres") as OriginItemMap
	var table := load("res://loot/loot_tables.tres") as LootTable
	if mapping == null or table == null:
		_error("V9 无法加载物品对照表或战利品表")
		return
	var count := mapping.original_ids.size()
	if mapping.original_names.size() != count or mapping.project_ids.size() != count or mapping.project_names.size() != count:
		_error("V9 对照表列长度不一致")
		return
	var seen := {}
	var original_names: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LootSourceData.ORIGINAL_NAMES))
	for index in range(count):
		var original_item_id := mapping.original_ids[index]
		var project_item_id := mapping.project_ids[index]
		var source_label := "导入物品 id %d（%s）" % [original_item_id, mapping.original_names[index]]
		if seen.has(original_item_id):
			_error("V9 源编号重复：" + source_label)
		seen[original_item_id] = true
		if original_names.get(str(original_item_id), "") != mapping.original_names[index]:
			_error("V9 导入名称不匹配：" + source_label)
		if not _resources.has(project_item_id):
			_error("V9 不存在的目标：%s → 本项目物品 id %d（%s）" % [source_label, project_item_id, mapping.project_names[index]])
		elif _resources[project_item_id].item_name != mapping.project_names[index]:
			_error("V9 目标名称不匹配：" + _describe(project_item_id, _resources[project_item_id]))
	var csv_mapping := LootSourceData.read_mapping()
	for error in table.validation_errors():
		_error("V9 " + error)
	for field in ["original_ids", "original_names", "project_ids", "project_names"]:
		if mapping.get(field) != csv_mapping.get(field):
			_error("V9 对照表与 CSV 不同：" + field)
	var mapping_examples := [
		{"original_item_id": 252, "original_item_name": "Moto helmet", "project_item_id": 130, "project_item_name": "Moto Helmet"},
		{"original_item_id": 253, "original_item_name": "Moto helmet", "project_item_id": 131, "project_item_name": "Moto Helmet Red"},
		{"original_item_id": 454, "original_item_name": "Improvised bag", "project_item_id": 143, "project_item_name": "Bag"},
		{"original_item_id": 455, "original_item_name": "Improvised backpack", "project_item_id": 146, "project_item_name": "Improvised Bag"},
	]
	for example in mapping_examples:
		if mapping.project_id(example.original_item_id) != example.project_item_id:
			_error("V9 独立映射期望不符：导入物品 id %d（%s）应对应本项目物品 id %d（%s）" % [
				example.original_item_id, example.original_item_name, example.project_item_id, example.project_item_name])
	var unmapped := FileAccess.open("res://dev_res/data/origin_item_unmapped.csv", FileAccess.READ)
	if unmapped == null:
		_error("V9 未对应清单不存在")
	else:
		unmapped.get_csv_line()
		while not unmapped.eof_reached():
			var row := unmapped.get_csv_line()
			if row.size() < 3 or not row[0].is_valid_int():
				continue
			var original_item_id := row[0].to_int()
			if seen.has(original_item_id) or row[2].is_empty() or original_names.get(row[0], "") != row[1]:
				_error("V9 未对应清单无效：导入物品 id %d（%s）" % [original_item_id, row[1]])
			seen[original_item_id] = true
	if seen.size() != original_names.size():
		_error("V9 导入编号覆盖不完整")
	if table.pools.size() != LootSourceData.POOL_KEYS.size():
		_error("V9 战利品池集合不完整")
	for key in LootSourceData.POOL_KEYS:
		var pool: LootPool = table.pools.get(key)
		if pool == null or pool.key != key or pool.display_name.is_empty() or pool.source_description.is_empty():
			_error("V9 缺少类型化池或命名来源：" + key)
			continue
		if pool.weighted_item_ids.is_empty():
			_error("V9 战利品池为空：" + pool.display_name)
		if not is_finite(pool.spawn_chance) or pool.spawn_chance < 0.0 or pool.spawn_chance > 1.0:
			_error("V9 战利品池出货概率无效：" + pool.display_name)
		for project_item_id in pool.weighted_item_ids:
			if not _resources.has(project_item_id):
				_error("V9 %s 含不存在的本项目物品 id %d（名称尚未确认）" % [pool.display_name, project_item_id])
		var source_text := FileAccess.get_file_as_string(pool.resource_path)
		for line in source_text.split("\n"):
			if not line.begins_with("weighted_item_ids = ") and not line.begins_with("project_item_ids = "):
				continue
			var values := line.get_slice("(", 1).get_slice(")", 0).split(",")
			var labels := PackedStringArray()
			for value in values:
				var project_item_id := value.strip_edges().to_int()
				if _resources.has(project_item_id):
					labels.append("本项目物品 id %d（%s）" % [project_item_id, _resources[project_item_id].item_name])
			if line.get_slice(" ; ", 1).strip_edges() != "、".join(labels):
				_error("V9 池 / 套装列表缺少逐项物品命名：" + pool.display_name)
	var rule_ids := {}
	for rule in table.item_rules:
		if rule_ids.has(rule.project_item_id) or not _resources.has(rule.project_item_id):
			_error("V9 初始值规则目标无效或重复：本项目物品 id %d（%s）" % [rule.project_item_id, rule.project_item_name])
		rule_ids[rule.project_item_id] = true
	var diagnostics := {}
	var regenerated := LootSourceData.build_table(csv_mapping, diagnostics)
	for key in regenerated.pools:
		var actual: LootPool = table.pools.get(key)
		var expected: LootPool = regenerated.pools[key]
		if actual == null:
			continue
		# 概率经文本往返可有末位差异，其余类型化字段（包括整组与权重）必须完全相同。
		var actual_data: Dictionary = LootSourceData.comparable(actual)
		var expected_data: Dictionary = LootSourceData.comparable(expected)
		actual_data.erase("spawn_chance")
		expected_data.erase("spawn_chance")
		if actual_data != expected_data or not is_equal_approx(actual.spawn_chance, expected.spawn_chance):
			_error("V9 战利品池与完整数据重新导入不一致：" + key)
	if LootSourceData.comparable(table.item_rules) != LootSourceData.comparable(regenerated.item_rules):
		_error("V9 类型化初始值规则与完整数据重新导入不一致")
	for error in diagnostics.errors:
		_error("V9 " + error)
	print("V9 origin_items=%d mapped=%d unmapped=%d pools=%d spawn_chances=%d dropped_entries=%d mapping_examples=%d source_unique=true targets_exist=true" % [
		original_names.size(), count, original_names.size() - count, table.pools.size(), table.pools.size(), diagnostics.dropped_entries, mapping_examples.size()])

func _check_tables() -> void:
	var database := ItemDatabase.get_default()
	if database == null:
		_error("V1 无法加载物品注册表")
		return
	if database.items.size() != 202:
		_error("V1 注册表物品数量不是 202")
	var category_counts := {}
	var paths := {}
	for resource in database.items:
		if resource == null:
			_error("V1 注册表含空类型资源")
			continue
		var project_item_id := resource.id
		var label := _describe(project_item_id, resource)
		if _resources.has(project_item_id):
			_error("V1 项目物品 id 重复：" + label)
			continue
		_resources[project_item_id] = resource
		paths[resource.resource_path] = true
		category_counts[resource.category] = category_counts.get(resource.category, 0) + 1
		if resource.category not in ItemTestCatalog.CATEGORIES:
			_error("V1 未知物品类别：" + label)
		var expected: Dictionary = _visual_baseline.get(resource.resource_path, {})
		if expected.is_empty():
			_error("V1 视觉基线缺少类型资源：" + resource.resource_path)
		else:
			if int(expected.get("project_item_id", -1)) != project_item_id:
				_error("V1 项目物品 id 与独立基线不符：" + label)
			var expected_name: String = expected.get("item_name", "")
			var actual_name := String(resource.item_name)
			if expected_name != actual_name:
				var allowed_names: Array = INTENTIONAL_NAMES.get(resource.resource_path, [])
				if allowed_names.size() != 2 or expected_name not in allowed_names or actual_name not in allowed_names:
					_error("V1 物品名称与独立基线不符：" + label)
	for resource_path in _visual_baseline:
		if not paths.has(resource_path):
			_error("V1 注册表缺少基线类型资源：" + resource_path)
	var item_ids: Array = _resources.keys()
	item_ids.sort()
	for index in range(item_ids.size()):
		var project_item_id: int = item_ids[index]
		if project_item_id != index:
			_error("V1 本项目物品 id 不连续：" + _describe(project_item_id, _resources[project_item_id]))
	for category in EXPECTED_CATEGORY_COUNTS:
		var actual_count: int = category_counts.get(category, 0)
		if actual_count != EXPECTED_CATEGORY_COUNTS[category]:
			_error("V1 类别资源数量不符 category=%s actual=%d" % [category, actual_count])
		print("ID_AUDIT category=%s resources=%d" % [category, actual_count])
	print("ID_AUDIT total=%d categories=%d" % [_resources.size(), category_counts.size()])
	var types := {}
	for resource in ItemTestCatalog.table(&"gear").values():
		types[resource.equip_slot] = types.get(resource.equip_slot, 0) + 1
	print("GEAR_TYPE_AUDIT %s" % JSON.stringify(types))

func _check_items() -> void:
	var loaded_scripts := 0
	for item_id in _resources:
		var resource: ItemResource = _resources[item_id]
		var label := _describe(item_id, resource)
		var instance_script := resource.instance_script
		if not instance_script is Script or not instance_script.can_instantiate():
			_error("V3 实例脚本无法加载或实例化 " + label)
			continue
		var probe: Variant = instance_script.new()
		if not probe is Item:
			_error("V3 实例脚本没有创建 Item " + label)
			continue
		loaded_scripts += 1
		var expected_visual: Dictionary = _visual_baseline.get(resource.resource_path, {})
		_check_type_fields(resource, expected_visual, label)
		var item := ItemCreator.create_item_from_id(item_id)
		if item == null:
			_error("V3 无法创建 " + label)
			continue
		if item.get_script() != resource.instance_script or item.resource != resource:
			_error("V3 对象类型或资源不符 " + label)
		if not _supports_instance_state(resource, item):
			_error("V3 类型资源与实例状态不兼容 " + label)
			continue
		ItemTestWorld.add(_host, item)
		if not resource.texture is Texture2D:
			_error("V4 缺少二维贴图 " + label)
		else:
			var ground := ItemTestWorld.world(item) as WorldItem
			if ground == null:
				_error("V4 无法创建地面表现 " + label)
			else:
				_check_world_visual(ground, expected_visual, label)
			_check_icon(resource.icon, expected_visual.get("icon", {}), label, "类型图标")
			_check_icon(resource.slot_icon, expected_visual.get("slot_icon", {}), label, "容器图标")
			_check_ui(item_id, item, load(PICK_UI), false)
			if item.fits_in_container():
				_check_ui(item_id, item, load(SLOT_UI), not item.is_equipment())
		if resource is GearResource:
			if int(resource.equip_slot) != int(PlayerInventory.EquipmentType.get(ItemResource.EquipSlot.find_key(resource.equip_slot))):
				_error("V5 护具枚举与库存槽位不一致 " + label)
			for property in resource.get_property_list():
				if property.name == "type":
					_error("V5 护具保留失真的旧槽位字段 " + label)
		if resource is RangedWeaponResource:
			if resource.ammo_types.is_empty():
				_error("V7 弹药类型为空 " + label)
			for ammo_type in resource.ammo_types:
				if ammo_type == null or not ammo_type is NumberItemResource or not _resources.has(ammo_type.id) \
						or _resources[ammo_type.id] != ammo_type or ammo_type.ammo == null:
					var ammo_label := "空弹药类型" if ammo_type == null else _describe(ammo_type.id, ammo_type)
					_error("V7 非法弹药 %s 用于 %s" % [ammo_label, label])
			_check_combat_fields(resource, label)
		if resource is MeleeWeaponResource:
			if resource.base_damage() <= 0.0 or resource.min_damage > resource.max_damage:
				_error("V10 近战伤害区间非法 " + label)
			if resource.crit_chance < 0.0 or resource.crit_chance > 1.0 or resource.block_chance < 0.0 or resource.block_chance > 1.0:
				_error("V10 近战暴击 / 格挡率越界 " + label)
		ItemTestWorld.dispose(item)
	_check_instance_script_negative_cases()
	print("ITEM_TYPES checked=%d valid_instance_scripts=%d" % [_resources.size(), loaded_scripts])

static func _supports_instance_state(resource: ItemResource, item: Item) -> bool:
	if resource is RangedWeaponResource:
		return item is RangedWeapon
	if resource is GearResource:
		return item is Gear
	if resource is NumberItemResource:
		return item is NumberItem
	if resource is DurabilityItemResource:
		return item is DurabilityItem
	return item is Item

func _check_instance_script_negative_cases() -> void:
	var source: ItemResource = ItemCreator.get_resource(ItemTestIds.PROJECT_ROPE)
	var missing := source.duplicate() as ItemResource
	missing.instance_script = null
	if missing.create_instance() != null:
		_error("V3 缺失实例脚本反例未被拒绝")
	var wrong := source.duplicate() as ItemResource
	wrong.instance_script = load("res://status/survival_stats.gd") as Script
	if wrong.create_instance() != null:
		_error("V3 非 Item 实例脚本反例未被拒绝")
	var incompatible_cases := 0
	for resource_class in [RangedWeaponResource, GearResource, NumberItemResource, StatusItemResource,
			DurabilityItemResource, MeleeWeaponResource]:
		var incompatible: ItemResource = resource_class.new()
		incompatible.instance_script = load("res://item/item.gd") as Script
		if _supports_instance_state(incompatible, incompatible.create_instance()):
			_error("V3 缺失实例状态的反例未被拒绝 " + str(incompatible.get_script().resource_path))
		incompatible_cases += 1
	var ranged := RangedWeaponResource.new()
	ranged.instance_script = load("res://item/durability_item.gd") as Script
	if _supports_instance_state(ranged, ranged.create_instance()):
		_error("V3 远程武器缺少弹仓的反例未被拒绝")
	print("INSTANCE_STATE_NEGATIVES classes=%d ranged_without_magazine=true" % incompatible_cases)

# V10：每把枪都有射击模式；霰弹（12 号弹药，本项目物品 id 7）每发多颗弹丸，弓弩只用箭，其余单弹丸。
func _check_combat_fields(resource: RangedWeaponResource, label: String) -> void:
	var arrows := resource.ammo_types.has(ItemCreator.get_resource(ItemTestIds.PROJECT_CRAFTED_ARROW)) or resource.ammo_types.has(ItemCreator.get_resource(ItemTestIds.PROJECT_COMPOSITE_ARROW))
	var shells := resource.ammo_types.has(ItemCreator.get_resource(ItemTestIds.PROJECT_12CAL_AMMO))
	if not resource.fire_mode in RangedWeaponResource.FireMode.values():
		_error("V10 射击模式非法 " + label)
	if (resource.fire_mode == RangedWeaponResource.FireMode.BOW) != arrows:
		_error("V10 弓弩模式与箭矢弹药不一致 " + label)
	if shells != (resource.pellets > 1):
		_error("V10 霰弹弹丸数应大于 1、其余为 1：%d %s" % [resource.pellets, label])
	if resource.fire_mode == RangedWeaponResource.FireMode.SHOTGUN and resource.pellets <= 1:
		_error("V10 霰弹模式缺少弹丸数 " + label)
	if resource.fire_mode == RangedWeaponResource.FireMode.AUTOMATIC and resource.attack_rate <= 0.0:
		_error("V10 全自动武器缺少连发间隔 " + label)
	if resource.spread_recovery <= 0.0 or resource.basic_spread <= 0.0 or resource.max_spread < resource.basic_spread \
			or resource.spread_per_shot <= 0.0 or resource.run_penalty <= 0.0:
		_error("V10 散布五参数非法 " + label)
	if resource.noise_radius < 0.0 or resource.headshot_chance_bonus < 0.0 or resource.reload_time <= 0.0 or resource.mag_size <= 0:
		_error("V10 噪声 / 爆头加成 / 换弹 / 弹匣非法 " + label)
	if resource.base_damage() <= 0.0 or resource.min_damage > resource.max_damage:
		_error("V10 枪械伤害区间非法 " + label)

func _check_type_fields(resource: ItemResource, expected: Dictionary, label: String) -> void:
	if expected.is_empty():
		return
	var slot_name := "NONE" if int(resource.equip_slot) == ItemResource.EquipSlot.NONE \
		else String(ItemResource.EquipSlot.find_key(resource.equip_slot))
	if slot_name != expected.get("equip_slot", ""):
		_error("V5 类型装备槽与独立基线不符 " + label)
	if resource.equip_on_pickup != bool(expected.get("equip_on_pickup", false)):
		_error("V5 拾取装备规则与独立基线不符 " + label)
	if resource.fits_in_container != bool(expected.get("fits_in_container", false)):
		_error("V5 容器放置规则与独立基线不符 " + label)
	var consumable: bool = resource.is_consumable() if resource is NumberItemResource else false
	if consumable != bool(expected.get("consumable", false)):
		_error("V5 消耗效果存在性与独立基线不符 " + label)

func _check_world_visual(ground: WorldItem, expected: Dictionary, label: String) -> void:
	if ground.hframes <= 0 or ground.vframes <= 0 or ground.frame < 0 or ground.frame >= ground.hframes * ground.vframes:
		_error("V4 地面贴图帧越界 " + label)
	if ground.hframes != int(expected.get("world_hframes", -1)) \
			or ground.vframes != int(expected.get("world_vframes", -1)) \
			or ground.frame != int(expected.get("world_frame", -1)):
		_error("V4 地面贴图布局与独立基线不符 " + label)
	var image := ground.texture.get_image()
	if image == null:
		_error("V4 无法读取地面贴图 " + label)
		return
	var frame_size := image.get_size() / Vector2i(ground.hframes, ground.vframes)
	var frame_rect := Rect2i(Vector2i(ground.frame % ground.hframes, ground.frame / ground.hframes) * frame_size, frame_size)
	var pixels := image.get_region(frame_rect).get_data().hex_encode().sha256_text()
	if pixels != expected.get("world_pixels", ""):
		_error("V4 地面贴图像素与独立基线不符 " + label)

func _check_icon_negative_case() -> void:
	var type := ItemCreator.get_resource(ItemTestIds.PROJECT_ARMY_KNIFE)
	var wrong := AtlasTexture.new()
	wrong.atlas = type.slot_icon.atlas
	wrong.region = type.slot_icon.region
	var wrong_region := wrong.region
	wrong_region.position.x += 1.0
	wrong.region = wrong_region
	var expected: Dictionary = _visual_baseline[type.resource_path].slot_icon
	if _icon_matches(wrong, expected):
		_error("V4 区域偏移反例未被拒绝")
	else:
		print("ICON_NEGATIVE wrong_region_rejected=true")

func _check_ui(item_id: int, item: Item, scene: PackedScene, slot: bool) -> void:
	var ui := scene.instantiate()
	_host.add_child(ui)
	ui.update_item_ui(item)
	var expected: Dictionary = _visual_baseline.get(item.resource.resource_path, {})
	var icon_record: Dictionary = expected.get("slot_icon" if slot else "icon", {})
	_check_icon(ui.get_node("Icon").texture, icon_record, _describe(item_id, item.resource), "V4 " + scene.resource_path)
	ui.free()

func _check_icon(icon: Texture2D, expected: Dictionary, label: String, context: String) -> void:
	if not _icon_matches(icon, expected):
		_error("%s 图标与独立基线不符 %s" % [context, label])

func _icon_matches(icon: Texture2D, expected: Dictionary) -> bool:
	if not icon is AtlasTexture or expected.is_empty() or icon.atlas == null:
		return false
	var region_data: Array = expected.get("region", [])
	if region_data.size() != 4:
		return false
	var region := Rect2(float(region_data[0]), float(region_data[1]), float(region_data[2]), float(region_data[3]))
	if icon.atlas.resource_path != expected.get("path", "") or icon.region != region:
		return false
	if not Rect2(Vector2.ZERO, icon.atlas.get_size()).encloses(icon.region) \
			or icon.region.position.x < 0.0 or icon.region.position.y < 0.0:
		return false
	var image := icon.get_image()
	return image != null and image.get_data().hex_encode().sha256_text() == expected.get("pixels", "")

func _check_gallery() -> void:
	var gallery: Node = load(GALLERY).instantiate()
	_host.add_child(gallery)
	var seen := {}
	for container in gallery.get_node("TabContainer").get_children():
		var table: Dictionary = ItemTestCatalog.table(container.category)
		var keys := table.keys()
		keys.sort()
		var list: ItemList = container.get_node("ItemList")
		if list.item_count != keys.size():
			_error("V4 浏览器条目数量不符 %s" % container.name)
		for index in range(mini(list.item_count, keys.size())):
			var item_id: int = keys[index]
			seen[item_id] = true
			var resource: ItemResource = table[item_id]
			var record: Dictionary = _visual_baseline.get(resource.resource_path, {})
			var icon_key := "slot_icon" if container.category == &"knife" else "icon"
			_check_icon(list.get_item_icon(index), record.get(icon_key, {}), _describe(item_id, resource), "V4 gallery")
	for item_id in _resources:
		if not seen.has(item_id):
			_error("V4 浏览器未展示 " + _describe(item_id, _resources[item_id]))
	gallery.free()

func _check_equipment_icons() -> void:
	var scene: Node = load("res://gui/inventory_ui.tscn").instantiate()
	_host.add_child(scene)
	var cards := {"Panel/Equipment/MainWeaponCard": ItemTestIds.PROJECT_M4_CARBINE,
		"Panel/Equipment/PistolCard": ItemTestIds.PROJECT_PM, "Panel/Equipment/MeleeWeaponCard": ItemTestIds.PROJECT_CROWBAR}
	for card_path in cards:
		var card := scene.find_child(String(card_path).get_file(), true, false) as ItemUI
		if card == null:
			_error("V4 缺装备卡 " + card_path)
			continue
		var item := ItemCreator.create_item_from_id(cards[card_path])
		card.update_item_ui(item)
		var record: Dictionary = _visual_baseline.get(item.resource.resource_path, {})
		_check_icon(card.icon.texture, record.get("slot_icon", {}), _describe(item.get_item_id(), item.resource), "V4 equipment")
	scene.free()

func _check_recipes() -> void:
	var book := load("res://item/res/recipes.tres") as RecipeBook
	if book == null:
		_error("V6 无法加载配方资源")
		return
	var recipes := book.recipes
	if recipes.size() != EXPECTED_RECIPES.size():
		_error("V6 配方数量不符")
	var knife_recipes := 0
	for index in range(mini(recipes.size(), EXPECTED_RECIPES.size())):
		var recipe = recipes[index]
		if recipe == null or recipe.components.size() != 2:
			_error("V6 配方 %d 必须有两种原料" % (index + 1))
			continue
		for component in recipe.components:
			if component == null or component.item == null or component.quantity <= 0:
				_error("V6 配方 %d 原料或数量无效" % (index + 1))
			elif not _resources.has(component.item.id):
				_error("V6 配方 %d 缺少原料本项目物品 id %d（名称尚未确认）" % [index + 1, component.item.id])
			elif component.item.id in [ItemTestIds.PROJECT_ARMY_KNIFE, ItemTestIds.PROJECT_CLEAVER, ItemTestIds.PROJECT_HUNTING_KNIFE]:
				knife_recipes += 1
				if component.consumed or component.requires_equipped or not component.requires_usable_tool_when_equipped \
						or not is_equal_approx(component.durability_per_result, 3.0):
					_error("V6 制箭仅在刀已装备时要求正耐久，每支扣三点耐久：" + _describe(component.item.id, _resources[component.item.id]))
		var expected: Array = EXPECTED_RECIPES[index]
		if recipe.craft_seconds != EXPECTED_CRAFT_SECONDS[index] or recipe.drop_at_feet != EXPECTED_CRAFT_DROP_AT_FEET[index]:
			_error("V6 配方 %d 等待时间或产物落点不符" % (index + 1))
		var result: ItemResource = recipe.result
		if result == null or not _resources.has(result.id) or _resources[result.id] != result:
			_error("V6 配方 %d 产物资源与编号不符" % (index + 1))
			continue
		if result.id != expected[1] or result.item_name != expected[0] or result.category != expected[2]:
			_error("V6 配方 %d 产物项目物品 id、名称或类别不符" % (index + 1))
		var item := ItemCreator.create_item_from_id(result.id)
		if item == null or item.resource != result or item.get_item_name() != expected[0]:
			_error("V6 配方 %d 产物实例与类型资源不符" % (index + 1))
		if item != null:
			ItemTestWorld.dispose(item)
	if knife_recipes != 3:
		_error("V6 三把刀各有一条制箭工具成本配方")
	print("RECIPES=%d mode=data_only equipped_knife_costs=%d" % [recipes.size(), knife_recipes])

func _check_generation() -> void:
	var generator: Node = load("res://dev_res/item_res_util.gd").new()
	if not generator.has_method("generate_all"):
		_error("V8 现有生成器尚无可供校验的 generate_all 接口")
		generator.free()
		return
	var generated: Dictionary = generator.call("generate_all", TEMP_ROOT)
	if generated.errors.size() > 0:
		for message in generated.errors:
			_error("V8 " + message)
		generator.free()
		return
	if generated.paths.size() != _resources.size():
		_error("V8 CSV 资源数量与表不符")
	var hashes := {}
	var fields_equal := true
	for path in generated.paths:
		hashes[path] = FileAccess.get_sha256(path)
		var resource: ItemResource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
		if not _resources.has(resource.id) or _fields(resource) != _fields(_resources[resource.id]):
			fields_equal = false
			_error("V8 CSV 与仓库资源字段不符 " + _describe(resource.id, resource))
	var repeated: Dictionary = generator.call("generate_all", TEMP_ROOT)
	if not repeated.errors.is_empty() or repeated.paths != generated.paths:
		_error("V8 第二次生成失败或文件集合变化")
	var bytes_stable: bool = repeated.errors.is_empty() and repeated.paths == generated.paths
	for path in hashes:
		if hashes[path] != FileAccess.get_sha256(path):
			bytes_stable = false
			_error("V8 同样输入重复生成字节不一致 " + path)
	print("GENERATION resources=%d fields_equal=%s bytes_stable=%s" % [generated.paths.size(), fields_equal, bytes_stable])
	generator.free()

func _fields(resource: ItemResource) -> Dictionary:
	return _comparable(resource)

func _comparable(value: Variant) -> Variant:
	if value is ItemResource:
		var fields := {"resource_class": value.get_script().resource_path}
		for property in value.get_property_list():
			if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and property.usage & PROPERTY_USAGE_STORAGE:
				fields[property.name] = _comparable(value.get(property.name))
		return fields
	if value is AtlasTexture:
		return {"atlas": value.atlas.resource_path, "region": value.region}
	if value is ConsumableEffect or value is AmmoData or value is PortionData:
		var fields := {}
		for property in value.get_property_list():
			if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and property.usage & PROPERTY_USAGE_STORAGE:
				fields[property.name] = _comparable(value.get(property.name))
		return fields
	if value is Array:
		return value.map(_comparable)
	if value is Resource:
		return value.resource_path
	if value is StringName:
		return String(value)
	return value

func _write_baseline(path: String) -> void:
	var baseline := {}
	for item_id in _resources:
		var resource: ItemResource = _resources[item_id]
		baseline[resource.resource_path] = {"fields": _fields(resource), "uid": str(ResourceLoader.get_resource_uid(resource.resource_path))}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_error("无法写入字段基线 " + path)
		return
	file.store_string(JSON.stringify(baseline, "\t"))
	print("FIELD_BASELINE resources=%d path=%s" % [baseline.size(), path])

func _compare_baseline(path: String) -> void:
	var baseline = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not baseline is Dictionary:
		_error("字段基线无效")
		return
	var counts := {}
	var changed := 0
	var added := 0
	var current_paths := {}
	for item_id in _resources:
		var resource: ItemResource = _resources[item_id]
		current_paths[resource.resource_path] = true
		if not baseline.has(resource.resource_path):
			if item_id == ItemTestIds.PROJECT_PAN and resource.resource_path == "res://item/res/melee_weapon/pan.tres":
				added += 1
			else:
				_error("字段基线缺少 " + resource.resource_path)
			continue
		var previous: Dictionary = baseline[resource.resource_path]
		if int(previous.uid) != ResourceLoader.get_resource_uid(resource.resource_path):
			_error("资源 UID 变化 " + resource.resource_path)
		var fields := _fields(resource)
		var has_changes := false
		for field in fields:
			var old_value = previous.fields.get(field)
			if fields[field] is Array and old_value is Array:
				old_value = Array(PackedInt32Array(old_value))
			if fields[field] == old_value:
				continue
			has_changes = true
			counts[field] = counts.get(field, 0) + 1
			var allowed: bool = field == "id" or (field == "type" and resource is GearResource) or (field == "texture" and resource.item_name in [&"Hatchet", &"Baseball bat"])
			if field == "item_name" and INTENTIONAL_NAMES.has(resource.resource_path):
				var names: Array = INTENTIONAL_NAMES[resource.resource_path]
				allowed = (old_value == names[0] or old_value == names[1]) and fields[field] == names[1]
			if not allowed:
				_error("非预期字段变化 %s %s: %s -> %s" % [resource.resource_path, field, previous.fields.get(field), fields[field]])
		if has_changes:
			changed += 1
	for previous_path in baseline:
		if not current_paths.has(previous_path):
			_error("字段基线资源被删除 " + previous_path)
	if baseline.size() + added != _resources.size():
		_error("字段基线资源集合非预期变化")
	print("FIELD_DIFF resources=%d changed=%d added=%d fields=%s uid_changes_checked=true" % [_resources.size(), changed, added, JSON.stringify(counts)])

func _describe(item_id: int, resource: ItemResource) -> String:
	return "本项目物品 id %d（%s）" % [item_id, resource.item_name]

func _error(message: String) -> void:
	_errors += 1
	print("ERROR " + message)

func _warning(message: String) -> void:
	_warnings += 1
	print("WARNING " + message)

func _finish() -> void:
	_host.free()
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING:
			_error("ENGINE " + event.message)
	print("ITEMS=%d ERRORS=%d WARNINGS=%d" % [_resources.size(), _errors, _warnings])
	OS.remove_logger(_log)
	get_tree().quit(1 if _errors > 0 else 0)
