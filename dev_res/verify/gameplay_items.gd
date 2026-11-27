extends Node

const Support = preload("res://dev_res/verify/verify_support.gd")
const PLAYER_SCENE := "res://character/player/player.tscn"
const INVENTORY_SCENE := "res://gui/inventory_ui.tscn"
const PROJECT_MOUNTAIN_BACKPACK := 147
const PROJECT_GORKA_PANTS := 112
const PROJECT_ARMY_HELMET := 119
const PROJECT_ASSAULT_VEST := 137
const PROJECT_HATCHET := 151
const PROJECT_AK_74 := 167
const PROJECT_AMPHIBIA := 190
const PROJECT_BANDAGE := 23
const PROJECT_MORPHINE := 26
const CAPACITY_GEAR_TYPES := 34
const NESTED_CONTAINER_DEPTH := 34
const DEEP_CONTAINER_DEPTH := 256
const STORE_EQUIPMENT := [ItemTestIds.PROJECT_DOWN_JACKET, PROJECT_GORKA_PANTS, PROJECT_ARMY_HELMET,
	PROJECT_ASSAULT_VEST, ItemTestIds.PROJECT_BAG, PROJECT_AK_74, PROJECT_AMPHIBIA, PROJECT_HATCHET]
const EXPECTED_RECIPES := [
	[ItemTestIds.PROJECT_ROPE, 1, true, ItemTestIds.PROJECT_BURLAP_SACK, 1, true, ItemTestIds.PROJECT_BAG],
	[ItemTestIds.PROJECT_WOOD_STICKS, 3, true, ItemTestIds.PROJECT_BAG, 1, true, ItemTestIds.PROJECT_IMPROVISED_BAG],
	[ItemTestIds.PROJECT_WOOD_PILES, 1, true, ItemTestIds.PROJECT_RAG, 1, true, ItemTestIds.PROJECT_CAMPFIRE_KIT],
	[ItemTestIds.PROJECT_WOOD_PILES, 1, true, ItemTestIds.PROJECT_PAPERS, 1, true, ItemTestIds.PROJECT_CAMPFIRE_KIT],
	[ItemTestIds.PROJECT_WOOD_PILES, 1, true, ItemTestIds.PROJECT_WOOD_STICKS, 3, true, ItemTestIds.PROJECT_CAMPFIRE_KIT],
	[ItemTestIds.PROJECT_WOOD_STICKS, 1, true, ItemTestIds.PROJECT_ARMY_KNIFE, 1, false, ItemTestIds.PROJECT_CRAFTED_ARROW],
	[ItemTestIds.PROJECT_WOOD_STICKS, 1, true, ItemTestIds.PROJECT_CLEAVER, 1, false, ItemTestIds.PROJECT_CRAFTED_ARROW],
	[ItemTestIds.PROJECT_WOOD_STICKS, 1, true, ItemTestIds.PROJECT_HUNTING_KNIFE, 1, false, ItemTestIds.PROJECT_CRAFTED_ARROW],
	[ItemTestIds.PROJECT_ASHWOOD_STICK, 1, true, ItemTestIds.PROJECT_ROPE, 1, true, ItemTestIds.PROJECT_IMPROVISED_BOW],
	[ItemTestIds.PROJECT_ASHWOOD_STICK, 1, true, ItemTestIds.PROJECT_ROPE, 1, true, ItemTestIds.PROJECT_BASIC_FISHING_ROD],
]
const EXPECTED_CRAFT_SECONDS := [5.0, 5.0, 3.0, 3.0, 3.0, 5.0, 5.0, 5.0, 5.0, 4.0]
const EXPECTED_CRAFT_DROP_AT_FEET := [true, true, false, false, false, false, false, false, true, true]

var _log := Support.EngineLog.new()
var _cases: Array[Dictionary] = []
var _case_count := 0
var _failed := 0
var _case_failed := false
var _case_name := ""
var _host: Node2D
var _player: Player
var _inventory: PlayerInventory
var _ui: InventoryUI
var _created: Array[Item] = []

class InspectProvider extends ItemActions.ActionProvider:
	var available := true
	var title: StringName
	var executions: Array[Item] = []

	func _init(key: StringName, label: StringName, priority: int) -> void:
		id = key
		title = label
		order = priority

	func collect(item: Item, _context: Object) -> Array[ItemActions.Choice]:
		return [ItemActions.Choice.new(title, [item])]

	func can_execute(item: Item, _context: Object, arguments: Array) -> bool:
		return available and arguments == [item]

	func execute(item: Item, _context: Object, _arguments: Array) -> void:
		executions.append(item)

func run(args: Dictionary, engine_log: Support.EngineLog) -> Dictionary:
	_log = engine_log
	_register_items()
	var selected: Array[Dictionary] = []
	for entry in _cases:
		if not args.has("--case") or args["--case"] in entry.name:
			selected.append(entry)
	if selected.is_empty():
		print("FAIL 没有匹配的玩法用例")
		_failed = 1
	for entry in selected:
		_case_count += 1
		_case_name = entry.name
		_case_failed = false
		_new_fixture()
		await entry.callback.call()
		_take_engine_errors()
		_host.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
		ItemTestWorld.clear_created(_created)
		_take_engine_errors()
		if _case_failed:
			_failed += 1
		print("CASE=%s RESULT=%s" % [_case_name, "FAIL" if _case_failed else "PASS"])
	return _finish()

func _register_items() -> void:
	_add_case("items/menu_anchor_and_bounds", _case_menu_bounds)
	_add_case("items/menu_input_and_toggle", _case_menu_input)
	for target in ["equipment", "equipped_area_reject", "melee", "melee_replace", "sub_slot", "occupied_slot", "gear_icon", "ground", "equipment_reject", "stored_knife"]:
		_add_case("items/inventory_drag_input_" + target, _case_drag_input.bind(target))
	_add_case("items/action_providers_registration_order", _case_provider_registration)
	_add_case("items/action_providers_saved_availability", _case_provider_availability)
	_add_case("items/action_providers_saved_binding", _case_provider_binding)
	_add_case("items/action_providers_builtin_order", _case_provider_builtin_order)
	_add_case("items/dialog_quantity_only", _case_dialog_quantity)
	_add_case("items/dialog_cancel_and_focus", _case_dialog_cancel)
	_add_case("items/dialog_default_focus_and_confirmation", _case_dialog_default)
	_add_case("items/inventory_commands_move_swap", _case_command_move)
	_add_case("items/inventory_commands_knife", _case_command_knife)
	_add_case("items/inventory_commands_ground", _case_command_ground)
	_add_case("items/inventory_commands_reject", _case_command_reject)
	_add_case("items/inventory_commands_split_atomic", _case_command_split.bind(false))
	_add_case("items/inventory_commands_split_full", _case_command_split.bind(true))
	_add_case("items/inventory_commands_split_reject", _case_command_split_reject)
	_add_case("items/inventory_resource_split_observers", _case_resource_split_observers)
	_add_case("items/inventory_resource_swap_observers", _case_resource_swap_observers)
	for ground_case in ["empty", "full", "changed", "freed", "foreign"]:
		_add_case("items/ground_menu_split_" + ground_case, _case_ground_menu_split.bind(ground_case))
	for writer in ["pickup", "store", "slot", "remove", "consume", "drop_slot", "drop_world", "release", "move", "equip", "drop", "split", "replace", "slots_setter", "action"]:
		_add_case("items/inventory_notification_writer_" + writer, _case_notification_writer.bind(writer))
	_add_case("items/inventory_commands_drag_lifetime", _case_drag_lifetime)
	for type in range(PlayerInventory.WEAPON_OFFSET):
		if type != PlayerInventory.EquipmentType.HELMET:
			_add_case("items/inventory_commands_container_" + PlayerInventory.EquipmentType.keys()[type].to_lower(), _case_command_container.bind(type))
			_add_case("items/inventory_container_slot_notifications_" + PlayerInventory.EquipmentType.keys()[type].to_lower(), _case_container_notifications.bind(type))
	_add_case("items/inventory_replace_data_roundtrip", _case_inventory_replace_data)
	for interaction in ["water", "food", "split", "eject", "craft", "dialog", "ground_drag"]:
		_add_case("items/inventory_restore_saved_" + interaction, _case_restore_saved_interaction.bind(interaction))
	_add_case("items/inventory_replace_data_bad_record", _case_inventory_replace_bad_record)
	for reason in ["missing_pocket", "wrong_slot", "duplicate", "foreign", "cycle", "empty_type", "container_shape"]:
		_add_case("items/inventory_replace_data_reject_" + reason, _case_inventory_replace_reject.bind(reason))
	_add_case("items/item_resource_resource_roundtrip", _case_resource_resource_roundtrip)
	_add_case("items/item_resource_nested_containers_roundtrip", _case_nested_containers_roundtrip)
	_add_case("items/item_resource_deep_container_chain_roundtrip", _case_deep_container_chain_roundtrip)
	_add_case("items/item_resource_rejects_cyclic_records", _case_rejects_cyclic_records)
	_add_case("items/item_resource_changed_slots_and_cards", _case_resource_changed_slots)
	_add_case("items/item_resource_behavior_fields", _case_resource_behavior_fields)
	_add_case("items/item_resource_recipe_resource_identity", _case_resource_recipe_identity)
	_add_case("items/item_lifecycle_immediate_depletion", _case_resource_immediate_depletion)
	_add_case("items/item_lifecycle_taken_binding", _case_resource_taken_binding)
	_add_case("items/random_gear_ranges", _case_random_gears)
	_add_case("items/pickup_stack_limits", _case_pickup_stack)
	_add_case("items/partial_stack_conservation", _case_partial_stack)
	_add_case("items/nonstackable_containers", _case_nonstackable)
	_add_case("items/query_remove_atomic", _case_queries)
	_add_case("items/inventory_rejects_invalid_slots", _case_invalid_slots)
	_add_case("items/swap_drop_transformed_parent", _case_swap_drop)
	_add_case("items/split_to_inventory", _case_split.bind(false))
	_add_case("items/split_full_inventory", _case_split.bind(true))
	_add_case("items/equipment_sprite_layers", _case_equipment)
	_add_case("items/knife_equip_and_store", _case_knife)
	_add_case("items/composite_arrow_reload", _case_composite_arrow)
	_add_case("items/main_and_sidearm_reload", _case_reload_firearms)
	_add_case("items/reload_rejects_invalid_ammo", _case_reload_rejects)
	_add_case("items/eject_full_inventory", _case_eject.bind(false))
	_add_case("items/eject_into_existing_stack", _case_eject.bind(true))
	for index in range(EXPECTED_RECIPES.size()):
		_add_case("items/recipe_%d" % (index + 1), _case_recipe.bind(index))
	_add_case("items/craft_full_inventory", _case_craft_full)
	_add_case("items/craft_preserves_bag_contents", _case_craft_bag_contents)
	_add_case("items/craft_rejects_same_or_stale_item", _case_craft_invalid)
	for project_item_id in ItemTestCatalog.table(&"number"):
		if ItemTestCatalog.table(&"number")[project_item_id] is StatusItemResource:
			_add_case("items/consume_" + _describe(project_item_id), _case_consume.bind(project_item_id))
	_add_case("items/water_depletion_partial_sip", _case_water)
	_add_case("items/nonitem_area_enter_exit", _case_nonitem_areas)
	_add_case("items/ground_item_list_lifecycle", _case_ground_list)
	_add_case("items/ground_partial_stack_display", _case_ground_partial_stack)
	_add_case("items/interact_only_pickup", _case_interact_pickup)
	_add_case("items/approach_pickup_deferred", _case_approach_pickup)
	_add_case("items/idle_returns_after_run", _case_idle_return)
	_add_case("items/stale_melee_timeout", _case_stale_melee)
	_add_case("items/gui_consumed_click", _case_consumed_click)
	_add_case("items/gui_consumed_aim", _case_consumed_click.bind(&"aim"))
	_add_case("items/combat_mouse_events", _case_combat_mouse_events)
	_add_case("items/inventory_blocks_combat", _case_inventory_blocks)
	_add_case("items/equip_rect_recomputed", _case_equip_rect)
	_add_case("items/local_ui_connections_and_menus", _case_local_ui)
	_add_case("items/wear_and_zero_durability", _case_wear)
	_add_case("items/item_scene_base_script", _case_item_scene)
	_add_case("items/owned_item_lifetimes", _case_owned_lifetimes)
	_add_case("items/inventory_survives_tree_detach", _case_inventory_detach)
	_add_case("items/item_references_ground_slot_stack_limit", _case_ground_slot_limit)
	_add_case("items/item_references_freed_inventory_references", _case_freed_inventory)
	for action_name in ["consume", "split", "reload_ammo", "reload_weapon", "eject", "craft"]:
		_add_case("items/item_references_freed_action_" + action_name, _case_freed_action.bind(action_name))
	_add_case("items/item_references_ui_rebind_player", _case_ui_rebind)
	_add_case("items/item_references_multiple_ui_visibility", _case_multiple_ui_visibility)
	_add_case("items/item_references_multiple_ui_exit", _case_multiple_ui_exit)
	for operation in ["close", "rebind", "free"]:
		_add_case("items/inventory_ui_lifecycle_detached_player_" + operation, _case_detached_player_ui.bind(operation, false))
		_add_case("items/inventory_ui_lifecycle_detached_player_" + operation + "_other_ui", _case_detached_player_ui.bind(operation, true))
	for index in [0, 1, 8]:
		_add_case("items/inventory_operations_craft_preserves_loadout_" + _describe(EXPECTED_RECIPES[index][6]), _case_craft_preserves_loadout.bind(index))
		_add_case("items/inventory_operations_craft_stored_inputs_" + _describe(EXPECTED_RECIPES[index][6]), _case_craft_preserves_loadout.bind(index, true))
	_add_case("items/inventory_operations_store_empty_equipment_slots", _case_store_empty_equipment)
	for project_item_id in STORE_EQUIPMENT:
		_add_case("items/inventory_operations_store_spare_" + _describe(project_item_id), _case_store_spare.bind(project_item_id))
	for project_item_id in [ItemTestIds.PROJECT_BAG, ItemTestIds.PROJECT_IMPROVISED_BOW, PROJECT_HATCHET]:
		_add_case("items/inventory_operations_store_full_" + _describe(project_item_id), _case_store_full.bind(project_item_id))
	_add_case("items/inventory_operations_store_stack_capacity", _case_store_stack_capacity)
	_add_case("items/inventory_operations_store_existing_stack", _case_store_existing_stack)
	_add_case("items/inventory_operations_store_containers_and_invalid", _case_store_containers)
	_add_case("items/inventory_operations_drop_container_ancestor", _case_drop_container.bind(true))
	_add_case("items/inventory_operations_drop_container_sibling", _case_drop_container.bind(false))
	_add_case("items/inventory_operations_drop_fallback_warning", _case_drop_fallback)
	_add_case("items/inventory_operations_shared_equipment_classification", _case_shared_equipment_type)
	_add_case("items/world_item_boundaries_drop_other_world_same_session", _case_drop_other_world)
	for boundary_kind in ["local", "foreign", "freed"]:
		_add_case("items/world_item_boundaries_drop_world_boundary_" + boundary_kind, _case_drop_other_world.bind(boundary_kind))
	_add_case("items/world_item_boundaries_detection_freed_record", _case_detection_freed_record)
	_add_case("items/world_item_boundaries_detection_freed_deferred_area", _case_detection_freed_deferred)
	for project_item_id in STORE_EQUIPMENT:
		_add_case("items/world_item_boundaries_spare_drag_" + _describe(project_item_id), _case_spare_drag.bind(project_item_id))
	_add_case("items/world_item_boundaries_spare_drag_empty_slot", _case_spare_drag.bind(PROJECT_AK_74, true))
	_add_case("items/world_item_boundaries_spare_drag_guards", _case_spare_drag_guards)

func _add_case(case_name: String, callback: Callable) -> void:
	_cases.append({"name": case_name, "callback": callback})

func _new_fixture() -> void:
	_created.clear()
	for action in [&"attack", &"aim", &"move_left", &"move_right", &"move_up", &"move_down"]:
		Input.action_release(action)
	_host = Node2D.new()
	_host.name = "ItemsFixture"
	_host.position = Vector2(70, 35)
	_host.scale = Vector2(1.25, 1.25)
	get_tree().root.add_child(_host)
	_host.add_to_group(&"entities_root")
	_player = load(PLAYER_SCENE).instantiate() as Player
	_player.position = Vector2(20, 30)
	_host.add_child(_player)
	_player.set_physics_process(false)
	_player.status.process_mode = Node.PROCESS_MODE_DISABLED
	_player.status.hunger_decrease_rate = 0.0
	_player.status.thirst_decrease_rate = 0.0
	_player.get_node("Camera2D").enabled = false
	_inventory = _player.inventory
	var canvas := CanvasLayer.new()
	_host.add_child(canvas)
	_ui = load(INVENTORY_SCENE).instantiate() as InventoryUI
	_ui.visible = false
	canvas.add_child(_ui)
	InventoryTestInput.bind_open_lock(_ui)
	_ui.setup(_player)

func _create(project_item_id: int, quantity: int = 1) -> Item:
	var item := ItemCreator.create_item_from_id(project_item_id) as Item
	_check(item != null, "无法创建 " + _describe(project_item_id))
	if item != null:
		_created.append(item)
	if item is NumberItem:
		item.number = quantity
	return item

func _equip_capacity() -> Gear:
	var gear := _create(PROJECT_MOUNTAIN_BACKPACK) as Gear
	_check(_inventory.put_to_inventory(gear), "背包应可直接入库")
	return gear

func _option(item: Item, option_name: StringName) -> ItemActions.ItemAction:
	for option in _ui.item_actions.create_options(item):
		if option.name == option_name:
			return option
	_check(false, "缺少动作 %s：%s" % [option_name, item.get_item_name()])
	return null

func _run_option(item: Item, option_name: StringName) -> void:
	var option := _option(item, option_name)
	if option != null:
		option.action.call()
		if option_name in [&"Consume", &"Eat raw"] and _player.status.item_use_remaining > 0.0:
			_player.status.tick(_player.status.item_use_remaining)

func _frames(count: int = 3) -> void:
	for frame in range(count):
		await get_tree().physics_frame
		await get_tree().create_timer(0.0, true, true, true).timeout

func _mouse(button: MouseButton, pressed: bool, at_position: Vector2, viewport: Viewport = null) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = at_position
	event.global_position = at_position
	var destination := get_tree().root if viewport == null else viewport
	destination.push_input(event, true)

func _action(action: StringName, pressed: bool) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	return event

func _snapshot_inventory() -> Array:
	var snapshot: Array = []
	for item in _inventory.equipment_slots:
		snapshot.append(item)
		if (item != null and not ItemTestWorld.removed(item)) and item is Gear:
			for stored in item.slots:
				snapshot.append([stored, stored.number if (stored != null and not ItemTestWorld.removed(stored)) and stored is NumberItem else 1])
	return snapshot

func _describe(project_item_id: int) -> String:
	var resource := ItemCreator.get_resource(project_item_id)
	return "本项目物品 id %d（%s）" % [project_item_id, resource.item_name if resource != null else "名称尚未确认"]

func _check(condition: bool, message: String) -> void:
	if not condition:
		_case_failed = true
		print("FAIL case=%s %s" % [_case_name, message])

func _take_engine_errors() -> void:
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING:
			_check(false, "ENGINE %s:%d %s" % [event.source, event.line, event.message])

func _finish() -> Dictionary:
	return {"cases": _case_count, "failed": _failed}

func _case_random_gears() -> void:
	seed(1701)
	for type in range(PlayerInventory.EquipmentType.CLOTHES, PlayerInventory.EquipmentType.BACKPACK + 1):
		for attempt in range(20):
			var gear := DevItems.create_gear_random(type) as Gear
			_check(gear != null, "随机护具不得为空")
			if gear != null:
				_check(gear.is_equipment() and gear.fits_in_container(), "随机护具应保留装备与容器放置能力")
				_check(int(gear.resource.equip_slot) == type, "随机护具类型应与槽位一致")
				ItemTestWorld.dispose(gear)

func _case_pickup_stack() -> void:
	_equip_capacity()
	var limit: int = ItemTestCatalog.table(&"number")[ItemTestIds.PROJECT_545_AMMO].stack_limit
	var pile := _create(ItemTestIds.PROJECT_545_AMMO, limit + 3) as NumberItem
	ItemTestWorld.add(_host, pile)
	_check(_inventory.has_space_for(pile), "背包应容纳完整弹药堆")
	_check(_inventory.put_to_inventory(pile), "地面物品应入库")
	_check(ItemTestWorld.parent(pile) == null, "入库后应从世界移除")
	_check(_inventory.count_item(ItemTestIds.PROJECT_545_AMMO) == limit + 3, "跨槽分堆应数量守恒")
	for gear in _inventory.get_gear_sort_by_durability():
		for item in gear.slots:
			if item is NumberItem:
				_check(item.number <= item.resource.stack_limit, "入库堆不得超出上限")
	_check(_inventory.put_to_inventory(pile), "重复入库应保持同一物品")
	_check(_inventory.count_item(ItemTestIds.PROJECT_545_AMMO) == limit + 3, "重复入库不得复制数量")
	_check(not _inventory.put_to_inventory(null), "空物品应拒绝入库")

func _case_partial_stack() -> void:
	var limit: int = ItemTestCatalog.table(&"number")[ItemTestIds.PROJECT_545_AMMO].stack_limit
	var stored := _create(ItemTestIds.PROJECT_545_AMMO, limit - 1) as NumberItem
	_inventory.put_to_inventory(stored)
	var incoming := _create(ItemTestIds.PROJECT_545_AMMO, 3) as NumberItem
	ItemTestWorld.add(_host, incoming)
	var before := _snapshot_inventory()
	_check(not _inventory.has_space_for(incoming), "只有一发堆叠余量应拒绝完整三发")
	_check(_snapshot_inventory() == before and incoming.number == 3, "容量查询不得修改物品")
	_check(not _inventory.put_to_inventory(incoming), "部分堆叠后仍放不下应返回 false")
	_check(stored.number == limit and incoming.number == 2, "部分堆叠应保留地面余量")
	_check(ItemTestWorld.parent(incoming) == _host, "剩余物品应留在世界")
	_check(_inventory.count_item(ItemTestIds.PROJECT_545_AMMO) + incoming.number == limit + 2, "部分堆叠应数量守恒")

func _case_nonstackable() -> void:
	var first := _create(ItemTestIds.PROJECT_WATER_BOTTLE) as NumberItem
	first.water_remaining = 50
	_inventory.put_to_inventory(first)
	var second := _create(ItemTestIds.PROJECT_WATER_BOTTLE) as NumberItem
	second.water_remaining = 75
	ItemTestWorld.add(_host, second)
	_check(not _inventory.has_space_for(second), "不可堆叠容器必须占独立空槽")
	_check(not _inventory.put_to_inventory(second), "满库存不得合并两个水瓶")
	_check(first.water_remaining == 50 and second.water_remaining == 75, "容器水量不得串改")
	_equip_capacity()
	_check(_inventory.put_to_inventory(second), "有空槽后第二个容器应入库")
	_check(_inventory.count_item(ItemTestIds.PROJECT_WATER_BOTTLE) == 2, "两个容器应分别计数")

func _case_queries() -> void:
	var gear := _equip_capacity()
	var limit: int = ItemTestCatalog.table(&"number")[ItemTestIds.PROJECT_545_AMMO].stack_limit
	var first := _create(ItemTestIds.PROJECT_545_AMMO, limit) as NumberItem
	var second := _create(ItemTestIds.PROJECT_545_AMMO, 5) as NumberItem
	InventoryTestInput.place(_inventory, PlayerInventory.EquipmentType.BACKPACK, 0, first)
	InventoryTestInput.place(_inventory, PlayerInventory.EquipmentType.BACKPACK, 1, second)
	_check(_inventory.find_item(ItemTestIds.PROJECT_545_AMMO) == first, "find_item 应找到实际子槽物品")
	_check(_inventory.find_item(PROJECT_MOUNTAIN_BACKPACK) == gear, "find_item 应找到已装备物品")
	_check(_inventory.count_item(PROJECT_MOUNTAIN_BACKPACK) == 1, "装备应按一个计数")
	_check(_inventory.count_item(ItemTestIds.PROJECT_545_AMMO) == limit + 5, "多个堆应累计数量")
	_check(_inventory.find_item(PROJECT_MORPHINE) == null, "缺失物品应返回 null")
	var before := _snapshot_inventory()
	_check(not _inventory.remove_item(ItemTestIds.PROJECT_545_AMMO, limit + 6), "数量不足应拒绝移除")
	_check(_snapshot_inventory() == before, "移除失败不得部分扣减")
	_check(_inventory.remove_item(ItemTestIds.PROJECT_545_AMMO, limit + 2), "足量物品应跨堆移除")
	_check(_inventory.count_item(ItemTestIds.PROJECT_545_AMMO) == 3, "移除后数量应正确")
	_check(_inventory.find_item(ItemTestIds.PROJECT_545_AMMO) == second, "查询应跳过已消耗堆")
	_check(_inventory.remove_item(ItemTestIds.PROJECT_545_AMMO, 3), "最后一个堆应能完全移除")
	_check(_inventory.find_item(ItemTestIds.PROJECT_545_AMMO) == null, "空堆应立即离开库存")
	_check(_inventory.remove_item(ItemTestIds.PROJECT_545_AMMO, 0), "移除零个应无副作用")
	_check(not _inventory.remove_item(ItemTestIds.PROJECT_545_AMMO, -1), "不得以负数增加库存")
	_check(not _inventory.remove_item(PROJECT_MORPHINE, 1), "缺失物品应拒绝移除")
	_check(_inventory.has_space_for(_create(PROJECT_BANDAGE)), "移除物品后应恢复容量")

func _case_invalid_slots() -> void:
	var item := _create(ItemTestIds.PROJECT_ROPE)
	ItemTestWorld.add(_host, item)
	var before := _snapshot_inventory()
	InventoryTestInput.place(_inventory, PlayerInventory.EquipmentType.SIMPLE_ITEM, 0, item)
	_inventory.move(InventoryTestInput.slot(_inventory, PlayerInventory.EquipmentType.PLAYER_SLOT, 0), InventoryTestInput.slot(_inventory, PlayerInventory.EquipmentType.MAIN_WEAPON, 0), _inventory.equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT].slots[0])
	InventoryTestInput.equip(_inventory, item, PlayerInventory.EquipmentType.PLAYER_SLOT)
	_check(_snapshot_inventory() == before and ItemTestWorld.parent(item) == _host, "无效槽位请求不得改变库存或地面物品")
	var built_in := _inventory.equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT]
	_check(not _inventory.consume_item(built_in), "玩家自带槽不得作为物品消耗")
	_check(not _inventory.put_to_slot(built_in), "玩家自带槽不得作为子槽物品存放")
	_inventory.drop_to_world(built_in)
	_check(_inventory.equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT] == built_in
		and ItemTestWorld.parent(built_in) == null, "玩家自带槽不得丢弃")

func _case_swap_drop() -> void:
	var gear := _equip_capacity()
	var first := _create(ItemTestIds.PROJECT_RAG)
	var second := _create(ItemTestIds.PROJECT_ROPE)
	InventoryTestInput.place(_inventory, PlayerInventory.EquipmentType.BACKPACK, 0, first)
	InventoryTestInput.place(_inventory, PlayerInventory.EquipmentType.BACKPACK, 1, second)
	_inventory.move(ItemSlotRef.in_gear(gear, 0), ItemSlotRef.in_gear(gear, 1), first)
	_check(gear.slots[0] == second and gear.slots[1] == first, "两个子槽应交换引用")
	_inventory.drop_item(PlayerInventory.EquipmentType.BACKPACK, 0, true)
	_check(gear.slots[0] == null and ItemTestWorld.parent(second) == _host, "丢弃应移出子槽并回到世界")
	_check(ItemTestWorld.position(second, true).is_equal_approx(_player.global_position), "有父节点变换时仍应落在玩家脚下")
	_check(_inventory.count_item(ItemTestIds.PROJECT_ROPE) == 0, "落地物品不得仍计入库存")

func _case_split(full: bool) -> void:
	if not full:
		_equip_capacity()
	var source := _create(ItemTestIds.PROJECT_545_AMMO, 10) as NumberItem
	_inventory.put_to_inventory(source)
	var dialog := _ui.get_node("SplitItemDialog") as SplitItemDialog
	_ui.show_spin_box(source)
	dialog.get_node("%SpinBox").value = 3
	dialog.button_action()
	_check(source.number == 7, "拆分应从源堆扣除所选数量")
	if full:
		var dropped: NumberItem
		for child in _host.get_children():
			if child is WorldItem and child.instance is NumberItem:
				dropped = child.instance
		_check(dropped != null and dropped.number == 3, "满库存拆分应把新堆落地")
		if dropped != null:
			_check(ItemTestWorld.position(dropped, true).is_equal_approx(_player.global_position), "拆分余量应落在玩家脚下")
	else:
		_check(_inventory.count_item(ItemTestIds.PROJECT_545_AMMO) == 10, "拆分入库应数量守恒")
		var stacks := 0
		for gear in _inventory.get_gear_sort_by_durability():
			for item in gear.slots:
				if item is NumberItem:
					stacks += 1
		_check(stacks == 2, "拆分后的两堆应保持分开")

func _case_provider_registration() -> void:
	var item := _create(ItemTestIds.PROJECT_545_AMMO, 2)
	_check(_inventory.store_item(item), "提供者夹具弹药入库")
	var service := _inventory.item_actions
	var first := InspectProvider.new(&"inspect", &"Inspect", -1)
	var second := InspectProvider.new(&"examine", &"Examine", -1)
	_check(service.register_provider(first) and service.register_provider(second), "注册同序动作提供者")
	_check(not service.register_provider(first) and not service.register_provider(null), "重复标识与空提供者拒绝")
	var names := service.create_options(item).map(func(option: ItemActions.ItemAction) -> StringName: return option.name)
	_check(names == [&"Inspect", &"Examine", &"Split"], "同序按注册顺序，内建拆分保持后续顺序")
	var saved := service.create_options(item)[0]
	saved.action.call()
	_check(first.executions == [item], "已注册提供者执行时收到原物品实例")
	_check(service.unregister_provider(&"inspect") and not service.unregister_provider(&"inspect"), "移除动作提供者结果明确")
	var replacement := InspectProvider.new(&"inspect", &"Inspect", -1)
	_check(service.register_provider(replacement), "移除后可注册同名新提供者")
	saved.action.call()
	_check(first.executions == [item] and replacement.executions.is_empty(), "同名新提供者不使旧选项恢复可执行")
	var exposed := service.providers
	exposed.clear()
	_check(not service.providers.is_empty(), "提供者列表返回副本")

func _case_provider_availability() -> void:
	var item := _create(ItemTestIds.PROJECT_545_AMMO, 2)
	_check(_inventory.store_item(item), "动作可用性夹具入库")
	var provider := InspectProvider.new(&"inspect", &"Inspect", -1)
	var service := _inventory.item_actions
	_check(service.register_provider(provider), "注册权限测试提供者")
	var saved := service.create_options(item)[0]
	provider.available = false
	saved.action.call()
	_check(provider.executions.is_empty() and service.create_options(item).size() == 1, "保存选项重新检查提供者可用性")
	provider.available = true
	_player.set_input_enabled(false)
	saved.action.call()
	_check(provider.executions.is_empty() and service.create_options(item).is_empty(), "扩展动作受玩家输入权限约束")
	_player.set_input_enabled(true)
	var other := load(PLAYER_SCENE).instantiate() as Player
	_host.add_child(other)
	other.set_physics_process(false)
	_inventory.drop_to_world(item)
	_check(other.inventory.store_item(item), "原物品转移到另一玩家库存")
	saved.action.call()
	_check(provider.executions.is_empty() and service.create_options(item).is_empty(), "扩展提供者无法绕过跨玩家归属校验")

func _case_provider_binding() -> void:
	var item := _create(ItemTestIds.PROJECT_545_AMMO, 2)
	_check(_inventory.store_item(item), "绑定寿命夹具入库")
	var service := _inventory.item_actions
	var provider := InspectProvider.new(&"inspect", &"Inspect", -1)
	_check(service.register_provider(provider), "绑定动作服务注册提供者")
	var context := _ui.item_actions
	var saved := context.create_options(item)[0]
	var other := load(PLAYER_SCENE).instantiate() as Player
	_host.add_child(other)
	other.set_physics_process(false)
	_ui.setup(other)
	_check(not context.can_act() and service.can_act(), "界面重绑释放上下文，原玩家服务仍可使用")
	saved.action.call()
	_check(provider.executions.is_empty(), "重绑后保存的扩展动作无副作用")
	_ui.setup(_player)
	_check(_inventory.item_actions == service and _ui.item_actions.service == service, "重新绑定复用玩家持有的服务")
	saved.action.call()
	_check(provider.executions.is_empty(), "重新绑定原玩家也不激活旧上下文")
	_ui.item_actions.create_options(item)[0].action.call()
	_check(provider.executions == [item], "新上下文可以执行原服务的扩展动作")
	var current := _ui.item_actions.create_options(item)[0]
	_ui.free()
	current.action.call()
	_check(provider.executions == [item], "界面实际释放后已保存扩展动作无副作用")

func _case_provider_builtin_order() -> void:
	_equip_capacity()
	var ammo_type := ItemTestCatalog.table(&"number")[ItemTestIds.PROJECT_545_AMMO].duplicate() as NumberItemResource
	ammo_type.consumable = ConsumableEffect.new()
	ammo_type.consumable.health = 1.0
	ammo_type.bandage_seconds = 1.0
	var ammo := ammo_type.create_instance() as NumberItem
	ammo.number = 4
	var main := _create(PROJECT_AK_74) as RangedWeapon
	var side := _create(PROJECT_AMPHIBIA) as RangedWeapon
	var main_type := main.resource.duplicate() as RangedWeaponResource
	main_type.ammo_types = [ammo_type]
	main.resource = main_type
	var side_type := side.resource.duplicate() as RangedWeaponResource
	side_type.ammo_types = [ammo_type]
	side.resource = side_type
	_check(_inventory.store_item(main) and _inventory.store_item(side) and _inventory.store_item(ammo), "全部菜单动作夹具入库")
	_player.status.health = 50.0
	_player.status.is_bleeding = true
	var names := _ui.item_actions.create_options(ammo).map(func(option: ItemActions.ItemAction) -> StringName: return option.name)
	_check(names == [&"Split", &"Load into main", &"Load into sidearm", &"Consume", &"Bandage"], "同时可用动作保持内建菜单顺序")
	_check(main.reload(ammo) > 0, "装弹后验证退弹菜单")
	var eject_names := _ui.item_actions.create_options(main).map(func(option: ItemActions.ItemAction) -> StringName: return option.name)
	_check(eject_names == [&"Eject"], "已装弹武器提供退弹动作")

func _case_dialog_quantity() -> void:
	var source := _create(ItemTestIds.PROJECT_545_AMMO, 10) as NumberItem
	var dialog := load("res://gui/dialog/split_item_dialog.tscn").instantiate() as SplitItemDialog
	_host.add_child(dialog)
	var quantities: Array[int] = []
	dialog.confirmed.connect(func(amount: int) -> void: quantities.append(amount))
	dialog.show_dialog(source)
	var spin := dialog.get_node("%SpinBox") as SpinBox
	_check(spin.value == 5 and spin.max_value == 9, "拆分数量默认一半，上限为原堆减一")
	spin.value = 3
	dialog.button_action()
	_check(quantities == [3] and source.number == 10 and not dialog.visible, "无模型接线的对话框只返回数量，不修改实例")
	dialog.show_dialog(source)
	spin.value = 999
	source.number = 4
	dialog.button_action()
	_check(quantities == [3, 3] and source.number == 4, "确认时按当前原堆数量夹取，仍不修改模型")
	dialog.show_dialog(source)
	spin.value = -1
	dialog.button_action()
	_check(quantities == [3, 3, 1], "拆分最小数量夹在一")
	dialog.show_dialog(source)
	spin.get_line_edit().text = "2"
	spin.get_line_edit().text_changed.emit("2")
	dialog.button_action()
	_check(quantities == [3, 3, 1, 2] and source.number == 4, "数量编辑提交先解析输入，再返回数量")

func _case_dialog_cancel() -> void:
	var source := _create(ItemTestIds.PROJECT_545_AMMO, 10) as NumberItem
	var dialog := load("res://gui/dialog/split_item_dialog.tscn").instantiate() as SplitItemDialog
	_host.add_child(dialog)
	var submissions := [0, 0]
	dialog.confirmed.connect(func(_amount: int) -> void: submissions[0] += 1)
	dialog.canceled.connect(func() -> void: submissions[1] += 1)
	dialog.show_dialog(source)
	var editor: LineEdit = dialog.get_node("%SpinBox").get_line_edit()
	_check(dialog.get_viewport().gui_get_focus_owner() == editor, "拆分打开时数量编辑框获得默认焦点")
	var event := InputEventAction.new()
	event.action = &"ui_cancel"
	event.pressed = true
	dialog._input(event)
	_check(not dialog.visible and dialog.item == null and submissions == [0, 1] and source.number == 10,
		"取消键只发取消信号并释放待拆分物品")

func _case_equipment() -> void:
	var ids := [ItemTestIds.PROJECT_DOWN_JACKET, PROJECT_GORKA_PANTS, PROJECT_ARMY_HELMET,
		PROJECT_ASSAULT_VEST, PROJECT_MOUNTAIN_BACKPACK, PROJECT_AK_74, PROJECT_AMPHIBIA, PROJECT_HATCHET]
	var sprites := _player.get_node("Sprites")
	var skin: Texture2D = sprites.get_child(PlayerInventory.EquipmentType.PLAYER_SLOT).texture
	for project_item_id in ids:
		var item := _create(project_item_id)
		var type := _inventory.get_equipment_type(item)
		_check(_inventory.put_to_inventory(item), "装备应支持离树造物入库：" + _describe(project_item_id))
		_check(_inventory.equipment_slots[type] == item, "物品应进入自己的装备槽：" + _describe(project_item_id))
		_check(sprites.get_child(type).texture == item.resource.texture, "对应玩家贴图层应使用装备贴图：" + _describe(project_item_id))
	_check(sprites.get_child(PlayerInventory.EquipmentType.PLAYER_SLOT).texture == skin, "穿装备不得改写皮肤层")
	_check(_inventory.equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT].resource.id == -1, "自带槽不是弹药物品")
	_check(_ui.main_weapon_card.item == _inventory.equipment_slots[PlayerInventory.EquipmentType.MAIN_WEAPON], "主武器卡片应持有对象引用")
	_check(_ui.pistol_card.item == _inventory.equipment_slots[PlayerInventory.EquipmentType.PISTOL], "手枪卡片应持有对象引用")
	var main_icon := _ui.main_weapon_card.icon.texture as AtlasTexture
	var expected_icon: AtlasTexture = ItemCreator.get_resource(PROJECT_AK_74).icon
	_check(main_icon.atlas == expected_icon.atlas and main_icon.region == expected_icon.region, "主武器卡片应使用物品类型图标")
	_inventory.drop_item(PlayerInventory.EquipmentType.PISTOL, -1, true)
	_check(sprites.get_child(PlayerInventory.EquipmentType.PISTOL).texture == null and not _ui.pistol_card.has_data, "卸下装备应同时清空贴图和卡片")

func _case_knife() -> void:
	var knife := _create(ItemTestIds.PROJECT_ARMY_KNIFE)
	_inventory.put_to_inventory(knife)
	InventoryTestInput.equip(_inventory, knife)
	_check(_inventory.equipment_slots[PlayerInventory.EquipmentType.MELEE_WEAPON] == knife, "刀应可装备到近战槽")
	_check(_inventory.equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT].slots[0] == null, "装备刀后应清空原子槽")
	var melee := _create(PROJECT_HATCHET)
	_inventory.put_to_inventory(melee)
	_check(_inventory.find_item(ItemTestIds.PROJECT_ARMY_KNIFE) == knife and ItemTestWorld.parent(knife) == null, "换近战武器应把刀收回空子槽")
	_check(_inventory.count_item(ItemTestIds.PROJECT_ARMY_KNIFE) == 1, "刀在不同槽位之间移动不得复制")

func _case_composite_arrow() -> void:
	var bow := _create(ItemTestIds.PROJECT_IMPROVISED_BOW) as RangedWeapon
	_inventory.put_to_inventory(bow)
	var arrows := _create(ItemTestIds.PROJECT_COMPOSITE_ARROW, 3) as NumberItem
	_inventory.put_to_inventory(arrows)
	_run_option(arrows, &"Load into main")
	_check(bow.get_round_count() == 1 and bow.round.get_item_id() == ItemTestIds.PROJECT_COMPOSITE_ARROW, "简易弓应装入复合箭")
	_check(_inventory.count_item(ItemTestIds.PROJECT_COMPOSITE_ARROW) == 2, "装弹应扣除对应箭堆数量")

func _case_reload_firearms() -> void:
	_equip_capacity()
	for project_item_id in [PROJECT_AK_74, PROJECT_AMPHIBIA]:
		var weapon := _create(project_item_id) as RangedWeapon
		_inventory.put_to_inventory(weapon)
		var ammo_id: int = weapon.resource.ammo_types[0].id
		var ammo := _create(ammo_id, 10) as NumberItem
		_inventory.put_to_inventory(ammo)
		var count := mini(10, weapon.resource.mag_size)
		_run_option(ammo, &"Load into main" if project_item_id == PROJECT_AK_74 else &"Load into sidearm")
		(_inventory.owner as Player).ranged_firer.tick(weapon.resource.reload_time, false)
		_check(weapon.get_round_count() == count, "装弹数量应受弹匣容量限制：" + _describe(project_item_id))
		_check(_inventory.count_item(ammo_id) == 10 - count, "库存数量不得包含已装弹药")
		_run_option(weapon, &"Eject")
		_check(weapon.get_round_count() == 0 and _inventory.count_item(ammo_id) == 10, "退弹后应恢复弹药总量")

func _case_reload_rejects() -> void:
	var bow := _create(ItemTestIds.PROJECT_IMPROVISED_BOW) as RangedWeapon
	_inventory.put_to_inventory(bow)
	var wrong := _create(ItemTestIds.PROJECT_RAG) as NumberItem
	ItemTestWorld.add(_host, wrong)
	bow.reload(wrong)
	_check(bow.get_round_count() == 0 and wrong.number == 1, "不兼容物品不得作为弹药")
	var arrows := _create(ItemTestIds.PROJECT_CRAFTED_ARROW, 2) as NumberItem
	ItemTestWorld.add(_host, arrows)
	bow.reload(arrows)
	var loaded := bow.round
	bow.reload(arrows)
	_check(bow.round == loaded and arrows.number == 1, "满弹匣不得消耗额外弹药或替换弹药对象")
	var other := _create(ItemTestIds.PROJECT_COMPOSITE_ARROW) as NumberItem
	ItemTestWorld.add(_host, other)
	bow.reload(other)
	_check(bow.round.get_item_id() == ItemTestIds.PROJECT_CRAFTED_ARROW and other.number == 1, "已有弹药时不得混合不同箭种")
	bow.reload(null)
	_check(bow.round == loaded, "空弹药应被忽略")

func _case_eject(stack_space: bool) -> void:
	var weapon := _create(PROJECT_AK_74) as RangedWeapon
	_inventory.put_to_inventory(weapon)
	var ammo_id: int = weapon.resource.ammo_types[0].id
	var ammo := _create(ammo_id) as NumberItem
	ItemTestWorld.add(_host, ammo)
	weapon.reload(ammo)
	var loaded := weapon.round
	if stack_space:
		var limit: int = ItemTestCatalog.table(&"number")[ammo_id].stack_limit
		_inventory.put_to_inventory(_create(ammo_id, limit - 1))
	else:
		_inventory.put_to_inventory(_create(ItemTestIds.PROJECT_BATTERY))
	_run_option(weapon, &"Eject")
	_check(weapon.get_round_count() == 0, "退弹应清空武器")
	if stack_space:
		_check(_inventory.count_item(ammo_id) == ItemTestCatalog.table(&"number")[ammo_id].stack_limit, "没有空槽时应仍可堆入剩余空间")
	else:
		_check(is_instance_valid(loaded) and ItemTestWorld.parent(loaded) == _host, "满背包退弹应落地")
		_check(ItemTestWorld.position(loaded, true).is_equal_approx(_player.global_position), "退弹应落在玩家脚下")
		_check(_inventory.count_item(ammo_id) == 0, "落地弹药不得仍在库存")

func _case_recipe(index: int) -> void:
	_equip_capacity()
	_check(index < _ui.item_actions.service.crafting_recipes.size(), "缺少指定配方")
	if index >= _ui.item_actions.service.crafting_recipes.size():
		return
	var recipe = _ui.item_actions.service.crafting_recipes[index]
	var expected: Array = EXPECTED_RECIPES[index]
	_check(recipe.result.id == expected[6], "配方产物应符合独立期望")
	var inputs: Array[Item] = []
	for component_index in range(2):
		var offset := component_index * 3
		var component = recipe.components[component_index]
		_check(component.item.id == expected[offset] and component.quantity == expected[offset + 1] and component.consumed == expected[offset + 2], "配方输入和消耗量应符合既有规则")
		var item := _create(expected[offset], expected[offset + 1])
		if item is DurabilityItem:
			item.durability = 37
		_check(_inventory.put_to_inventory(item), "配方输入应可入库")
		inputs.append(item)
	var options := _ui.item_actions.create_crafting_options(inputs[1], inputs[0])
	_check(options.size() == (2 if index >= 8 else 1), "反向拖放应匹配全部配方选项")
	if options.is_empty():
		return
	var selected := options[1] if index == 9 else options[0]
	var before := _inventory.data.to_dict()
	selected.action.call()
	_check(_player.status.item_use_remaining == EXPECTED_CRAFT_SECONDS[index], "制作完整等待时间应符合独立期望")
	_player.status.tick(EXPECTED_CRAFT_SECONDS[index] - 0.25)
	_check(_inventory.data.to_dict() == before and _world_items(expected[6]).is_empty(), "完成前原料、工具与产物均不改变")
	_player.status.tick(0.25)
	var result := _inventory.find_item(expected[6])
	if EXPECTED_CRAFT_DROP_AT_FEET[index]:
		_check(result == null, "装备合成产物不得自动入库：" + _describe(expected[6]))
		var results := _world_items(expected[6])
		_check(results.size() == 1, "装备合成产物应落地一件：" + _describe(expected[6]))
		if results.size() == 1:
			result = results[0]
			_check(ItemTestWorld.position(result, true).is_equal_approx(_player.global_position), "装备合成产物应落在玩家脚下")
	else:
		_check(result != null, "普通合成产物应进背包：" + _describe(expected[6]))
	if result != null:
		_check(result.get_item_id() == expected[6] and result.get_item_name() == recipe.result.item_name, "合成产物应有正确编号与名称")
	for component_index in range(2):
		var offset := component_index * 3
		if expected[offset + 2]:
			_check(_inventory.count_item(expected[offset]) == 0, "合成应完整消耗指定输入")
		else:
			_check(_inventory.find_item(expected[offset]) == inputs[component_index], "不消耗的刀应保留同一对象")
			_check(inputs[component_index].durability == 34, "制一支自制箭保留刀并扣三点耐久")

func _world_items(project_item_id: int) -> Array[Item]:
	var items: Array[Item] = []
	for child in _host.get_children():
		if is_instance_valid(child) and child is WorldItem and not child.is_queued_for_deletion() \
				and child.get_item_id() == project_item_id:
			items.append(child.instance)
	return items

func _store(item: Item) -> bool:
	if not _inventory.has_method(&"store_item"):
		_check(false, "库存应提供不替换装备的 store_item 接口")
		return false
	return _inventory.call(&"store_item", item)

func _case_craft_preserves_loadout(index: int, stored_inputs: bool = false) -> void:
	var backpack := _equip_capacity()
	var rag := _create(ItemTestIds.PROJECT_RAG, 2) as NumberItem
	var water := _create(ItemTestIds.PROJECT_WATER_BOTTLE) as NumberItem
	water.water_remaining = 50
	InventoryTestInput.place(_inventory, PlayerInventory.EquipmentType.BACKPACK, 0, rag)
	InventoryTestInput.place(_inventory, PlayerInventory.EquipmentType.BACKPACK, 1, water)
	var rifle := _create(PROJECT_AK_74) as RangedWeapon
	_inventory.put_to_inventory(rifle)
	rifle.durability = 61
	var ammo := _create(ItemTestIds.PROJECT_545_AMMO, 3) as NumberItem
	rifle.reload(ammo)
	var round := rifle.round
	var before := _snapshot_inventory()
	var expected: Array = EXPECTED_RECIPES[index]
	var first := _create(expected[0], expected[1])
	var second := _create(expected[3], expected[4])
	if stored_inputs:
		_check(_store(first) and _store(second), "合成原料应存入子槽且不替换已装备的登山背包")
	else:
		ItemTestWorld.add(_host, first)
		ItemTestWorld.add(_host, second)
	var inputs_before := _snapshot_inventory()
	var options := _ui.item_actions.create_crafting_options(first, second)
	if index == 1:
		_check(options.is_empty(), "未装备的布袋不得生成升级菜单")
		_check(_snapshot_inventory() == inputs_before, "拒绝升级备用布袋时库存和所有输入应保持")
		_check(_inventory.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] == backpack
			and rifle.round == round and rifle.get_round_count() == 3, "拒绝升级备用布袋不得更换原装备或弹药")
		return
	_check(options.size() == (2 if index == 8 else 1), "应匹配全部产物配方")
	if options.is_empty():
		return
	options[0].action.call()
	_player.status.tick(EXPECTED_CRAFT_SECONDS[index])
	_check(_snapshot_inventory() == before, "合成装备产物不得改变原装备和内容物：" + _describe(expected[6]))
	_check(_inventory.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] == backpack \
			and _inventory.equipment_slots[PlayerInventory.EquipmentType.MAIN_WEAPON] == rifle, "登山背包和 AK-74 应留在原槽")
	_check(ItemTestWorld.parent(backpack) == null and ItemTestWorld.parent(rifle) == null, "原装备不得被丢到地面")
	_check(backpack.slots[0] == rag and rag.number == 2 and backpack.slots[1] == water \
			and water.water_remaining == 50, "原背包内容物及水量不得变化")
	_check(rifle.durability == 61 and rifle.round == round and rifle.get_round_count() == 3, "原主武器的耐久和已装弹药不得变化")
	_check(_inventory.count_item(expected[6]) == 0, "装备合成产物不得自动入库")
	var results := _world_items(expected[6])
	_check(results.size() == 1, "装备合成产物应仅在地面生成一件：" + _describe(expected[6]))
	if results.size() == 1:
		_check(ItemTestWorld.position(results[0], true).is_equal_approx(_player.global_position), "装备合成产物应落在玩家脚下")
	_check(_inventory.count_item(expected[0]) == 0 and _inventory.count_item(expected[3]) == 0, "合成后库存不应残留两项原料")
	_check(ItemTestWorld.removed(first) and ItemTestWorld.removed(second), "装备配方应消耗两项原料")

func _case_store_empty_equipment() -> void:
	for project_item_id in STORE_EQUIPMENT:
		var item := _create(project_item_id)
		var type := _inventory.get_equipment_type(item)
		var before := _snapshot_inventory()
		_check(_inventory.has_space_for(item), "空装备槽应可存放：" + _describe(project_item_id))
		_check(_snapshot_inventory() == before, "容量查询不得修改库存")
		_check(_store(item), "空装备槽应接受 store_item：" + _describe(project_item_id))
		_check(_inventory.equipment_slots[type] == item and ItemTestWorld.parent(item) == null, "存放应使用对应空装备槽")
		before = _snapshot_inventory()
		_check(_inventory.has_space_for(item) and _store(item), "重复存放已持有对象应成功")
		_check(_snapshot_inventory() == before, "重复存放不得移动或复制已持有对象")

func _case_store_spare(project_item_id: int) -> void:
	var backpack := _equip_capacity()
	var incoming := _create(project_item_id)
	var type := _inventory.get_equipment_type(incoming)
	var equipped: Item = backpack if type == PlayerInventory.EquipmentType.BACKPACK else _create(project_item_id)
	if equipped != backpack:
		_inventory.put_to_inventory(equipped)
	var rag := _create(ItemTestIds.PROJECT_RAG, 2) as NumberItem
	InventoryTestInput.place(_inventory, PlayerInventory.EquipmentType.BACKPACK, 0, rag)
	ItemTestWorld.add(_host, incoming)
	var before := _snapshot_inventory()
	_check(_inventory.has_space_for(incoming), "已占装备槽之外有空子槽时应可存放备用装备")
	_check(_snapshot_inventory() == before and ItemTestWorld.parent(incoming) == _host, "容量查询不得装备或拾取物品")
	_check(_store(incoming), "备用装备应放进空子槽：" + _describe(project_item_id))
	_check(_inventory.equipment_slots[type] == equipped and ItemTestWorld.parent(equipped) == null, "store_item 不得替换原装备")
	_check(backpack.slots[0] == rag and rag.number == 2, "备用装备入库不得修改已有内容物")
	var stored := false
	for gear in _inventory.get_gear_sort_by_durability():
		if gear.slots.has(incoming):
			stored = true
	_check(stored and ItemTestWorld.parent(incoming) == null, "备用装备应由子槽持有同一对象")
	var gear_cards := {
		PlayerInventory.EquipmentType.PLAYER_SLOT: _ui.player_slot,
		PlayerInventory.EquipmentType.CLOTHES: _ui.clothes_card,
		PlayerInventory.EquipmentType.PANTS: _ui.pants_card,
		PlayerInventory.EquipmentType.VEST: _ui.vest_card,
		PlayerInventory.EquipmentType.BACKPACK: _ui.backpack_card,
	}
	var item_card: ItemUI
	for gear_type in gear_cards:
		var gear := _inventory.equipment_slots[gear_type] as Gear
		if (gear != null and not ItemTestWorld.removed(gear)):
			var index := gear.slots.find(incoming)
			if index >= 0:
				item_card = gear_cards[gear_type].item_uis[index]
	_check(item_card != null and item_card.item == incoming and item_card.has_data, "备用装备的子槽卡片应显示同一对象")
	if item_card != null:
		var atlas := item_card.icon.texture as AtlasTexture
		var expected_icon: AtlasTexture = incoming.resource.slot_icon
		_check(item_card.icon.rotation_degrees == 0 and item_card.get_node("Info/BulletNumber").text == "", "备用装备应沿用子槽图标方向和单一耐久文字，避免越界与重叠")
		_check(atlas.atlas == expected_icon.atlas and atlas.region == expected_icon.region, "备用物品卡片应使用类型槽位图标")
	before = _snapshot_inventory()
	_check(_inventory.has_space_for(incoming) and _store(incoming), "重复存放备用装备应成功")
	_check(_snapshot_inventory() == before, "重复存放备用装备不得挤占其它槽位")
	if item_card != null:
		_inventory.consume_item(incoming)
		var knife := _create(ItemTestIds.PROJECT_ARMY_KNIFE)
		_inventory.move(InventoryTestInput.source(_inventory, knife), item_card.slot_ref, knife)
		var atlas := item_card.icon.texture as AtlasTexture
		var expected_icon: AtlasTexture = knife.resource.slot_icon
		_check(atlas.atlas == expected_icon.atlas and atlas.region == expected_icon.region, "子槽改放刀时应使用刀具的类型槽位图标")

func _case_store_full(project_item_id: int) -> void:
	var backpack := _equip_capacity()
	var rifle := _create(PROJECT_AK_74)
	var melee := _create(PROJECT_HATCHET)
	_inventory.put_to_inventory(rifle)
	_inventory.put_to_inventory(melee)
	for gear in _inventory.get_gear_sort_by_durability():
		for index in range(gear.slots.size()):
			InventoryTestInput.place(_inventory, gear.resource.equip_slot as PlayerInventory.EquipmentType, index, _create(ItemTestIds.PROJECT_BATTERY))
	var incoming := _create(project_item_id)
	var type := _inventory.get_equipment_type(incoming)
	var equipped := _inventory.equipment_slots[type]
	ItemTestWorld.add(_host, incoming)
	ItemTestWorld.set_position(incoming, Vector2(240, 170))
	var position_before := ItemTestWorld.position(incoming, true)
	var before := _snapshot_inventory()
	_check(not _inventory.has_space_for(incoming), "对应装备槽与背包格都满时应返回无空间：" + _describe(project_item_id))
	_check(_snapshot_inventory() == before, "满库存容量查询不得修改装备或内容物")
	_check(not _store(incoming), "满库存 store_item 应拒绝备用装备")
	_check(_snapshot_inventory() == before and ItemTestWorld.parent(incoming) == _host \
			and ItemTestWorld.position(incoming, true).is_equal_approx(position_before), "存放失败不得修改库存或地面物品")
	_check(_inventory.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] == backpack \
			and _inventory.equipment_slots[PlayerInventory.EquipmentType.MAIN_WEAPON] == rifle, "存放失败不得改变背包和主武器")
	_check(_inventory.put_to_inventory(incoming), "显式拾取仍可装备并替换")
	_check(_inventory.equipment_slots[type] == incoming and ItemTestWorld.parent(equipped) == _host, "拾取的替换行为应保留")
	_check(ItemTestWorld.position(equipped, true).is_equal_approx(_player.global_position), "显式替换的旧装备应落在玩家脚下")

func _case_store_stack_capacity() -> void:
	var limit: int = ItemTestCatalog.table(&"number")[ItemTestIds.PROJECT_545_AMMO].stack_limit
	var incoming := _create(ItemTestIds.PROJECT_545_AMMO, limit + 3) as NumberItem
	ItemTestWorld.add(_host, incoming)
	var before := _snapshot_inventory()
	_check(not _inventory.has_space_for(incoming), "一个空槽应不足以存放超上限弹药堆")
	_check(not _store(incoming), "容量不足时 store_item 应拒绝整堆")
	_check(_snapshot_inventory() == before and incoming.number == limit + 3 \
			and ItemTestWorld.parent(incoming) == _host, "容量不足的存放不得部分扣减或分堆")
	_equip_capacity()
	_check(_inventory.has_space_for(incoming) and _store(incoming), "完整数量有空间时应分堆存放")
	_check(_inventory.count_item(ItemTestIds.PROJECT_545_AMMO) == limit + 3 and ItemTestWorld.parent(incoming) == null, "存放分堆应保持数量和归属")
	for gear in _inventory.get_gear_sort_by_durability():
		for item in gear.slots:
			if item is NumberItem:
				_check(item.number <= item.resource.stack_limit, "存放的每堆不得超出上限")

func _case_store_existing_stack() -> void:
	var limit: int = ItemTestCatalog.table(&"number")[ItemTestIds.PROJECT_545_AMMO].stack_limit
	var first := _create(ItemTestIds.PROJECT_545_AMMO, limit - 2) as NumberItem
	_inventory.put_to_inventory(first)
	var incoming := _create(ItemTestIds.PROJECT_545_AMMO, 2) as NumberItem
	ItemTestWorld.add(_host, incoming)
	var before := _snapshot_inventory()
	_check(_inventory.has_space_for(incoming), "没有空槽但同种弹药有堆叠余量时应可存放")
	_check(_snapshot_inventory() == before and incoming.number == 2, "堆叠容量查询不得先转移数量")
	_check(_store(incoming), "store_item 应使用已有堆叠余量")
	_check(first.number == limit and _inventory.count_item(ItemTestIds.PROJECT_545_AMMO) == limit, "存放堆叠应数量守恒")
	_check(incoming.number == 0 and ItemTestWorld.removed(incoming) and ItemTestWorld.parent(incoming) == null, "完整并堆应清理来源对象")
	var excess := _create(ItemTestIds.PROJECT_545_AMMO) as NumberItem
	ItemTestWorld.add(_host, excess)
	before = _snapshot_inventory()
	_check(not _inventory.has_space_for(excess) and not _store(excess), "满堆且无空槽应拒绝存放")
	_check(_snapshot_inventory() == before and excess.number == 1 and ItemTestWorld.parent(excess) == _host, "拒绝存放不得改变数量或归属")

func _case_store_containers() -> void:
	var first := _create(ItemTestIds.PROJECT_WATER_BOTTLE) as NumberItem
	first.water_remaining = 50
	_check(_inventory.has_space_for(first) and _store(first), "空子槽应接受不可堆叠容器")
	var second := _create(ItemTestIds.PROJECT_WATER_BOTTLE) as NumberItem
	second.water_remaining = 75
	ItemTestWorld.add(_host, second)
	var before := _snapshot_inventory()
	_check(not _inventory.has_space_for(second) and not _store(second), "不可堆叠容器不得并入已有水瓶")
	_check(first.water_remaining == 50 and second.water_remaining == 75 and ItemTestWorld.parent(second) == _host, "存放失败不得混合水量")
	_check(not _inventory.has_space_for(null) and not _store(null), "空物品不得存放")
	var built_in := _inventory.equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT]
	_check(not _inventory.has_space_for(built_in) and not _store(built_in), "自带槽不得当作物品再次存放")
	_check(_snapshot_inventory() == before, "无效存放请求不得改变库存")

func _case_drop_container(ancestor: bool) -> void:
	var world := _host
	var container := _host
	if not ancestor:
		_host.remove_from_group(&"entities_root")
		var foreign_world := Node2D.new()
		_host.add_child(foreign_world)
		foreign_world.add_to_group(&"entities_root")
		world = Node2D.new()
		_host.add_child(world)
		container = Node2D.new()
		world.add_child(container)
		container.add_to_group(&"entities_root")
		container.position = Vector2(90, 45)
		container.scale = Vector2(0.75, 0.75)
		_inventory.world_root = world
	var actors := Node2D.new()
	world.add_child(actors)
	actors.position = Vector2(50, 80)
	_host.remove_child(_player)
	actors.add_child(_player)
	var service := LootService.new()
	world.add_child(service)
	service.bind_world(world, container, [_player], 1)
	_player.item_drop_target.container = container
	var item := _create(ItemTestIds.PROJECT_RAG)
	_inventory.put_to_inventory(item)
	_inventory.drop_to_world(item)
	_check(ItemTestWorld.parent(item) == container, "掉落应进入玩家所在世界的 entities_root 容器")
	_check(ItemTestWorld.position(item, true).is_equal_approx(_player.global_position), "不同物品容器变换下仍应落在玩家脚下")
	_check(_inventory.find_item(ItemTestIds.PROJECT_RAG) == null, "落地物品应退出库存")

func _case_drop_fallback() -> void:
	_host.remove_from_group(&"entities_root")
	var foreign_world := Node2D.new()
	get_tree().root.add_child(foreign_world)
	foreign_world.add_to_group(&"entities_root")
	var item := _create(ItemTestIds.PROJECT_RAG)
	_inventory.put_to_inventory(item)
	_take_engine_errors()
	_inventory.drop_to_world(item)
	_check(ItemTestWorld.parent(item) == _host and ItemTestWorld.position(item, true).is_equal_approx(_player.global_position), "本世界缺少容器时应使用玩家父节点，不进入其它场景")
	var warnings := 0
	for event in _log.take_events():
		_check(event.type == Logger.ERROR_TYPE_WARNING and "entities_root" in event.message, "回退应只发出缺少物品容器的警告")
		if event.type == Logger.ERROR_TYPE_WARNING:
			warnings += 1
	_check(warnings == 1, "找不到物品容器时应发出一次警告")
	foreign_world.free()

func _case_shared_equipment_type() -> void:
	var card := load("res://gui/pick_pile_item_ui.tscn").instantiate() as PickPileItemUI
	_host.add_child(card)
	for project_item_id in STORE_EQUIPMENT + [ItemTestIds.PROJECT_ARMY_KNIFE, ItemTestIds.PROJECT_RAG]:
		var item := _create(project_item_id)
		ItemTestWorld.add(_host, item)
		var type := _inventory.get_equipment_type(item)
		card.update_item_ui(item)
		_check(card.equipment_type == (type if item.is_equipment() else PlayerInventory.EquipmentType.SIMPLE_ITEM), "地面卡片应使用共用分类并保留普通物品身份")
		if item.resource.category == &"knife":
			_check(type == PlayerInventory.EquipmentType.MELEE_WEAPON, "刀的兼容装备槽仍为近战槽")
		elif not item.is_equipment():
			_check(type == PlayerInventory.EquipmentType.SIMPLE_ITEM, "普通物品应归为子槽物品")

func _case_drop_other_world(boundary_kind: String = "none") -> void:
	_host.remove_from_group(&"entities_root")
	var foreign_world := Node2D.new()
	_host.add_child(foreign_world)
	var foreign_items := Node2D.new()
	foreign_world.add_child(foreign_items)
	foreign_items.add_to_group(&"entities_root")
	var foreign_item := _create(ItemTestIds.PROJECT_BATTERY)
	ItemTestWorld.add(foreign_items, foreign_item)
	var local_world := Node2D.new()
	_host.add_child(local_world)
	var actors := Node2D.new()
	local_world.add_child(actors)
	actors.position = Vector2(90, 60)
	actors.scale = Vector2(0.8, 0.8)
	_host.remove_child(_player)
	actors.add_child(_player)
	match boundary_kind:
		"local":
			_inventory.world_root = local_world
		"foreign":
			_inventory.world_root = foreign_world
		"freed":
			var freed_root := Node2D.new()
			_inventory.world_root = freed_root
			freed_root.free()
	var item := _create(ItemTestIds.PROJECT_RAG)
	_inventory.put_to_inventory(item)
	_take_engine_errors()
	_inventory.drop_to_world(item)
	_check(ItemTestWorld.parent(item) == actors and ItemTestWorld.position(item, true).is_equal_approx(_player.global_position), "同场景其它世界有容器时仍应回退到本玩家父节点及脚下")
	_check(foreign_items.get_children() == [ItemTestWorld.world(foreign_item)], "其它世界容器的内容不得改变")
	_check(_inventory.find_item(ItemTestIds.PROJECT_RAG) == null, "回退落地应解除库存引用")
	var warnings := 0
	for event in _log.take_events():
		_check(event.type == Logger.ERROR_TYPE_WARNING and "entities_root" in event.message, "回退只允许缺少本世界容器的警告")
		if event.type == Logger.ERROR_TYPE_WARNING:
			warnings += 1
	_check(warnings == 1, "本世界缺少容器应警告一次")

func _case_detection_freed_record() -> void:
	var detection := _player.detection_area
	var near := InteractionArea.new()
	_host.add_child(near)
	near.global_position = _player.global_position + Vector2(12, 0)
	var far := InteractionArea.new()
	_host.add_child(far)
	far.global_position = _player.global_position + Vector2(25, 0)
	var freed := InteractionArea.new()
	var queued := InteractionArea.new()
	_host.add_child(queued)
	detection.detectable_list.assign([far, freed, queued, near])
	freed.free()
	queued.queue_free()
	detection._sort_detectable()
	_check(detection.detectable_list == [near, far], "清除实际释放与排队删除的检测记录后仍应按距离排序")
	detection.request_interaction()
	_check(_player.approach_target == near, "清理后按交互键应选择有效的最近目标")

func _case_detection_freed_deferred() -> void:
	var detection := _player.detection_area
	var interactions := [0]
	var area := InteractionArea.new()
	_host.add_child(area)
	area.interaction_inputted.connect(func() -> void: interactions[0] += 1)
	_player.approach(area)
	detection.reach_area.area_entered.emit(area)
	_check(_player.approach_target == null, "抵达交互范围应清除接近目标并安排延迟交互")
	area.free()
	await _frames()
	_check(interactions[0] == 0, "延迟队列执行前实际释放区域应取消交互且不报引擎错误")
	var valid := InteractionArea.new()
	_host.add_child(valid)
	valid.interaction_inputted.connect(func() -> void: interactions[0] += 1)
	_player.approach(valid)
	detection.reach_area.area_entered.emit(valid)
	await _frames()
	_check(interactions[0] == 1, "有效区域的延迟交互仍应执行一次")

func _find_slot_card(item: Item) -> ItemUI:
	for card in [_ui.player_slot, _ui.clothes_card, _ui.pants_card, _ui.vest_card, _ui.backpack_card]:
		for item_ui in card.item_uis:
			if item_ui.item == item:
				return item_ui
	return null

func _case_spare_drag(project_item_id: int, empty_slot: bool = false) -> void:
	var backpack := _equip_capacity()
	var incoming := _create(project_item_id) as DurabilityItem
	incoming.durability = 41
	var type := PlayerInventory.get_equipment_type(incoming)
	var equipped: Item = backpack if type == PlayerInventory.EquipmentType.BACKPACK else _create(project_item_id)
	if equipped != backpack:
		_inventory.put_to_inventory(equipped)
		equipped.durability = 62
	var water := _create(ItemTestIds.PROJECT_WATER_BOTTLE) as NumberItem
	water.water_remaining = 50
	InventoryTestInput.place(_inventory, PlayerInventory.EquipmentType.PLAYER_SLOT, 0, water)
	var rag := _create(ItemTestIds.PROJECT_RAG, 2) as NumberItem
	InventoryTestInput.place(_inventory, PlayerInventory.EquipmentType.BACKPACK, 0, rag)
	var nested: Item
	if incoming is Gear and incoming.slots.size() > 0:
		nested = _create(ItemTestIds.PROJECT_BATTERY)
		incoming.add_to_slot(nested)
	if incoming is RangedWeapon:
		incoming.reload(_create(incoming.resource.ammo_types[0].id, 3))
	var rounds: NumberItem = incoming.round if incoming is RangedWeapon else null
	_check(_store(incoming), "备用装备应先存入子槽")
	var source := _find_slot_card(incoming)
	_check(source != null and source.has_data and not source is ItemCardUI, "必须从真实库存子槽拖出备用装备")
	if source == null:
		return
	if empty_slot:
		_inventory.drop_to_world(equipped)
	_ui.visible = true
	_ui.position = Vector2(130, 70)
	_ui.scale = Vector2(1.2, 1.2)
	var point := _ui.equip_area.get_global_rect().get_center()
	var local := _ui.get_global_transform().affine_inverse() * point
	var before := _snapshot_inventory()
	_check(_ui.equip_area._can_drop_data(local, source.make_drag_data()), "装备区应接受真实子槽中的备用装备：" + _describe(project_item_id))
	_check(_snapshot_inventory() == before, "拖放预检不得改变库存")
	_ui.equip_area._drop_data(local, source.make_drag_data())
	_check(_inventory.equipment_slots[type] == incoming and ItemTestWorld.parent(incoming) == null, "子槽备用装备应进入对应装备槽")
	_check(source.item != incoming, "装备后来源子槽卡片应刷新并解除原引用")
	_check(ItemTestWorld.parent(equipped) == _host and ItemTestWorld.position(equipped, true).is_equal_approx(_player.global_position), "替换的原装备应保留并落在玩家脚下")
	_check(incoming.durability == 41 and water.water_remaining == 50 and rag.number == 2, "拖放不得改变耐久、水量或内容物数量")
	_check(backpack.slots[0] == rag, "旧背包落地或保留时内容物应不变")
	if nested != null:
		_check(incoming.slots.has(nested) and ItemTestWorld.parent(nested) == null, "备用护具自身的内容物应随装备保留")
	if incoming is RangedWeapon:
		_check(incoming.round == rounds and incoming.get_round_count() == 3, "备用武器装备后应保留同一已装弹药堆")
	var occurrences := 0
	for item in _inventory.equipment_slots:
		if item == incoming:
			occurrences += 1
		elif (item != null and not ItemTestWorld.removed(item)) and item is Gear:
			occurrences += item.slots.count(incoming)
	_check(occurrences == 1, "装备不得在原子槽中留下重复库存引用")
	_check(_player.get_node("Sprites").get_child(type).texture == incoming.resource.texture, "装备后对应玩家贴图层应更新")

func _case_spare_drag_guards() -> void:
	_ui.visible = true
	var rag := _create(ItemTestIds.PROJECT_RAG)
	_inventory.put_to_inventory(rag)
	var source := _find_slot_card(rag)
	var point := _ui.equip_area.get_global_rect().position + Vector2(5, 5)
	var local := _ui.get_global_transform().affine_inverse() * point
	var before := _snapshot_inventory()
	_check(not _ui.equip_area._can_drop_data(local, source.make_drag_data()), "普通子槽物品不得拖到装备区")
	_ui.equip_area._drop_data(local, source.make_drag_data())
	_check(_snapshot_inventory() == before, "拒绝装备普通物品不得改变库存")
	_inventory.consume_item(rag)
	var knife := _create(ItemTestIds.PROJECT_ARMY_KNIFE)
	_inventory.put_to_inventory(knife)
	source = _find_slot_card(knife)
	_check(not _ui.equip_area._can_drop_data(local, source.make_drag_data()), "刀仍只能走近战槽专用路径")
	point = _ui.knife_equip_area.get_global_rect().get_center()
	local = _ui.get_global_transform().affine_inverse() * point
	_check(_ui.knife_equip_area._can_drop_data(local, source.make_drag_data()), "近战槽仍接受库存子槽中的刀")
	_ui.knife_equip_area._drop_data(local, source.make_drag_data())
	_check(_inventory.equipment_slots[PlayerInventory.EquipmentType.MELEE_WEAPON] == knife, "刀专用拖放应正常装备")

func _case_craft_full() -> void:
	var blocker := _create(ItemTestIds.PROJECT_BATTERY)
	_inventory.put_to_inventory(blocker)
	var wood := _create(ItemTestIds.PROJECT_WOOD_PILES)
	var rag := _create(ItemTestIds.PROJECT_RAG)
	ItemTestWorld.add(_host, wood)
	ItemTestWorld.add(_host, rag)
	var options := _ui.item_actions.create_crafting_options(wood, rag)
	_check(options.size() == 1, "应能用地面材料制作篝火套件")
	if not options.is_empty():
		options[0].action.call()
		_player.status.tick(3.0)
	var result: Item
	for child in _host.get_children():
		if child is WorldItem and child.get_item_id() == ItemTestIds.PROJECT_CAMPFIRE_KIT:
			result = child.instance
	_check(result != null, "满背包合成应把产物落地")
	if result != null:
		_check(ItemTestWorld.position(result, true).is_equal_approx(_player.global_position), "合成落点应使用玩家节点位置")
	_check(_inventory.find_item(ItemTestIds.PROJECT_BATTERY) == blocker, "合成不得挤掉普通库存占位物")

func _case_craft_bag_contents() -> void:
	var bag := _create(ItemTestIds.PROJECT_BAG) as Gear
	_inventory.put_to_inventory(bag)
	var rag := _create(ItemTestIds.PROJECT_RAG)
	InventoryTestInput.place(_inventory, PlayerInventory.EquipmentType.BACKPACK, 0, rag)
	var sticks := _create(ItemTestIds.PROJECT_WOOD_STICKS, 3)
	InventoryTestInput.place(_inventory, PlayerInventory.EquipmentType.PLAYER_SLOT, 0, sticks)
	var options := _ui.item_actions.create_crafting_options(bag, sticks)
	if not options.is_empty():
		options[0].action.call()
		_player.status.tick(5.0)
	var results := _world_items(ItemTestIds.PROJECT_IMPROVISED_BAG)
	_check(results.size() == 1 and _inventory.find_item(ItemTestIds.PROJECT_IMPROVISED_BAG) == null, "布袋升级应将简易背包产物落地")
	if results.size() == 1:
		_check(ItemTestWorld.position(results[0], true).is_equal_approx(_player.global_position), "升级后的背包应落在玩家脚下")
	_check(_inventory.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] == null, "消耗已装备布袋后不得自动装备产物")
	_check((rag != null and not ItemTestWorld.removed(rag)) and ItemTestWorld.parent(rag) == _host, "消耗非空护具时应保留内容物")
	_check(ItemTestWorld.position(rag, true).is_equal_approx(_player.global_position), "内容物应落在玩家脚下")

func _case_craft_invalid() -> void:
	_equip_capacity()
	var first := _create(ItemTestIds.PROJECT_ROPE)
	var second := _create(ItemTestIds.PROJECT_BURLAP_SACK)
	_inventory.put_to_inventory(first)
	_inventory.put_to_inventory(second)
	_check(_ui.item_actions.create_crafting_options(first, first).is_empty(), "同一对象不能占两个配方输入")
	_check(_ui.item_actions.create_crafting_options(first, _create(ItemTestIds.PROJECT_ROPE)).is_empty(), "同种物品不能替代另一种原料")
	var options := _ui.item_actions.create_crafting_options(first, second)
	if not options.is_empty():
		options[0].action.call()
		options[0].action.call()
		_player.status.tick(5.0)
		options[0].action.call()
	_check(_world_items(ItemTestIds.PROJECT_BAG).size() == 1 and _inventory.count_item(ItemTestIds.PROJECT_BAG) == 0, "失效菜单回调不得重复产出或自动装备")

func _case_consume(project_item_id: int) -> void:
	var item := _create(project_item_id, 2 if ItemTestCatalog.table(&"number")[project_item_id].stackable else 1) as NumberItem
	_inventory.put_to_inventory(item)
	_player.status.health = 10
	_player.status.hunger = 10
	_player.status.thirst = 10
	_player.status.temperature = 10
	var resource := item.resource as StatusItemResource
	var expected := Vector4(clampf(10 + resource.consumable.health, 0, 100), clampf(10 + resource.consumable.hunger, 0, 100),
		clampf(10 + resource.consumable.drink, 0, 100), clampf(10 + resource.consumable.heat, 0, 100))
	if resource.consumable.fills_thirst:
		expected.z = 100.0
	var raw_food := project_item_id in [ItemTestIds.PROJECT_RABBIT_MEAT, ItemTestIds.PROJECT_RAW_STEAK,
		ItemTestIds.PROJECT_HERRING, ItemTestIds.PROJECT_PERCH, ItemTestIds.PROJECT_RUFFE, ItemTestIds.PROJECT_SALMON]
	_run_option(item, &"Eat raw" if raw_food else &"Consume")
	var actual := Vector4(_player.status.health, _player.status.hunger, _player.status.thirst, _player.status.temperature)
	_check(actual.is_equal_approx(expected), "使用一次后的状态变化应等于资源字段：" + _describe(project_item_id))
	if item.is_water_container():
		_check(_inventory.find_item(project_item_id) == item and item.water_remaining == 75, "饮水应消耗水量并保留容器")
	elif item.is_portioned_food():
		_check(_inventory.find_item(project_item_id) == item and item.food_remaining == 50, "口粮一次只消耗半份，保留同一实例")
	elif resource.stackable:
		_check(_inventory.count_item(project_item_id) == 1, "可堆叠消耗品应只扣一个")
	else:
		_check(_inventory.count_item(project_item_id) == 0 and ItemTestWorld.removed(item), "一次性医疗袋应整件消耗")

func _case_water() -> void:
	var bottle := _create(ItemTestIds.PROJECT_WATER_BOTTLE) as NumberItem
	_inventory.put_to_inventory(bottle)
	_player.status.thirst = 0
	for sip in range(4):
		_run_option(bottle, &"Consume")
	_check(bottle.water_remaining == 0 and _inventory.find_item(ItemTestIds.PROJECT_WATER_BOTTLE) == bottle, "四次饮水后应保留空水瓶")
	_check(is_equal_approx(_player.status.thirst, bottle.resource.consumable.drink * 4), "每次完整饮水应采用资源数值")
	var titles: Array[StringName] = []
	for option in _ui.item_actions.create_options(bottle): titles.append(option.name)
	_check(titles == [&"Fill"], "空容器只有灌装选项，不得再次饮水")
	bottle.water_remaining = bottle.get_resource().portions.water_per_use / 2.0
	_player.status.thirst = 0
	_run_option(bottle, &"Consume")
	_check(is_equal_approx(_player.status.thirst, bottle.resource.consumable.drink / 2.0) and bottle.water_remaining == 0, "最后半口水应按剩余比例恢复口渴")
	_check(_ui.player_slot.item_uis[0].number_or_durability.text == "0%", "界面应显示剩余水量")

func _case_nonitem_areas() -> void:
	var plain := Area2D.new()
	var other := InteractionArea.new()
	_host.add_child(plain)
	_host.add_child(other)
	for area in [plain, other]:
		_player.detection_area.area_entered.emit(area)
		_player.detection_area.area_exited.emit(area)
	_check(_ui.pick_pile_ui_dict.is_empty(), "非物品区域进出不得创建或删除地面条目")

func _case_ground_list() -> void:
	var item := _create(ItemTestIds.PROJECT_ROPE)
	ItemTestWorld.set_position(item, _player.position + Vector2(14, 0))
	ItemTestWorld.add(_host, item)
	var area := ItemTestWorld.world(item).get_node("InteractionArea") as Area2D
	await _frames()
	_check(_ui.pick_pile_ui_dict.has(area), "物品进入发现范围应出现地面条目")
	if _ui.pick_pile_ui_dict.has(area):
		_check(_ui.pick_pile_ui_dict[area].item == item, "地面条目应持有物品对象")
	_check(ItemTestWorld.parent(item) == _host, "发现物品本身不得自动拾取")
	ItemTestWorld.set_position(item, ItemTestWorld.position(item) + Vector2(200, 0))
	await _frames()
	_check(not _ui.pick_pile_ui_dict.has(area), "物品离开发现范围应移除条目")

func _case_ground_partial_stack() -> void:
	var limit: int = ItemTestCatalog.table(&"number")[ItemTestIds.PROJECT_545_AMMO].stack_limit
	_inventory.put_to_inventory(_create(ItemTestIds.PROJECT_545_AMMO, limit - 1))
	var incoming := _create(ItemTestIds.PROJECT_545_AMMO, 3) as NumberItem
	ItemTestWorld.set_position(incoming, _player.position + Vector2(14, 0))
	ItemTestWorld.add(_host, incoming)
	await _frames()
	var area := ItemTestWorld.world(incoming).get_node("InteractionArea") as Area2D
	_check(_ui.pick_pile_ui_dict.has(area), "地面弹药应进入列表")
	if not _ui.pick_pile_ui_dict.has(area):
		return
	var card := _ui.pick_pile_ui_dict[area]
	_check(card.number_or_durability.text == "3", "拾取前应显示完整弹药堆数量")
	_check(not _inventory.put_to_inventory(incoming), "满库存应只拾取可堆叠的一发")
	_check(incoming.number == 2 and card.number_or_durability.text == "2", "部分拾取后地面条目应立即显示剩余数量")

func _case_interact_pickup() -> void:
	var item := _create(ItemTestIds.PROJECT_ROPE)
	ItemTestWorld.set_position(item, _player.position)
	ItemTestWorld.add(_host, item)
	await _frames()
	_check(ItemTestWorld.parent(item) == _host, "进入伸手范围不应自动拾取")
	_player.detection_area.request_interaction()
	_check(_inventory.find_item(ItemTestIds.PROJECT_ROPE) == item and ItemTestWorld.parent(item) == null, "按 interact 应拾取物品")
	await _frames()
	_check(_ui.pick_pile_ui_dict.is_empty(), "拾取后应清除地面条目")

func _case_approach_pickup() -> void:
	var item := _create(ItemTestIds.PROJECT_ROPE)
	ItemTestWorld.set_position(item, _player.position + Vector2(24, 0))
	ItemTestWorld.add(_host, item)
	await _frames()
	_player.detection_area.request_interaction()
	_check(_player.approach_target == ItemTestWorld.world(item).get_node("InteractionArea"), "够不着物品时应设置该物品的接近目标")
	_player.global_position = ItemTestWorld.position(item, true)
	await _frames()
	_check(_inventory.find_item(ItemTestIds.PROJECT_ROPE) == item and ItemTestWorld.parent(item) == null, "接近目标后应安全延迟拾取")
	_check(_player.approach_target == null, "完成接近交互后应清空目标")

func _case_idle_return() -> void:
	var state := _player.state_machine
	_player.velocity = Vector2.RIGHT
	state.attack_held = true
	Input.action_press(&"attack")
	var transitions: Array[String] = []
	state.get_node("Idle").finished.connect(func(next: String) -> void: transitions.append(next))
	state.get_node("Idle").physics_update(0.0)
	Input.action_release(&"attack")
	_check(transitions == ["Run"], "Idle 切 Run 后应立即返回，不能再发攻击切换")
	_check(state.current == state.get_node("Run"), "当前状态应为 Run")

func _case_stale_melee() -> void:
	var state := _player.state_machine
	state.transition_to("MeleeAttack")
	state.transition_to("Aim")
	state.get_node("MeleeAttack").swing_timer.timeout.emit()
	_check(state.current == state.get_node("Aim"), "旧近战计时回调不得改写新状态")
	state.get_node("MeleeAttack").finished.emit(PlayerState.IDLE)
	_check(state.current == state.get_node("Aim"), "已退出状态的完成信号不得改写新状态")

func _case_consumed_click(action: StringName = &"attack") -> void:
	if action == &"aim":
		_inventory.put_to_inventory(_create(PROJECT_AK_74))
		_player.weapon_hands.set_held(PlayerInventory.EquipmentType.MAIN_WEAPON)
	var blocker := Control.new()
	blocker.size = Vector2(64, 64)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	_ui.get_parent().add_child(blocker)
	var received := [0]
	blocker.gui_input.connect(func(event: InputEvent) -> void:
		received[0] += 1
		blocker.accept_event()
	)
	var mouse_button := MOUSE_BUTTON_RIGHT if action == &"aim" else MOUSE_BUTTON_LEFT
	Input.action_press(action)
	_mouse(mouse_button, true, Vector2(16, 16))
	_player.state_machine.physics_update(0.0)
	_check(received[0] > 0 and get_tree().root.is_input_handled(), "测试点击应确实被 GUI 消费")
	_check(not _player.state_machine.attack_held, "GUI 消费的点击不得写入攻击输入")
	_check(not _player.state_machine.aim_held, "GUI 消费的点击不得写入瞄准输入")
	_check(_player.state_machine.current == _player.state_machine.get_node("Idle"), "物理输入已按下时，消费的点击也不得攻击")
	Input.action_release(action)
	_mouse(mouse_button, false, Vector2(16, 16))

func _case_combat_mouse_events() -> void:
	var state := _player.state_machine
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(700, 600))
	state.physics_update(0.0)
	_check(state.current == state.get_node("MeleeAttack") and state.attack_held, "未被界面消费的左键应触发近战")
	_mouse(MOUSE_BUTTON_LEFT, false, Vector2(700, 600))
	_check(not state.attack_held, "左键释放应清除持续攻击输入")
	state.transition_to("Idle")
	_inventory.put_to_inventory(_create(PROJECT_AK_74))
	_player.weapon_hands.set_held(PlayerInventory.EquipmentType.MAIN_WEAPON)
	_mouse(MOUSE_BUTTON_RIGHT, true, Vector2(700, 600))
	state.physics_update(0.0)
	_check(state.current == state.get_node("Aim") and state.aim_held, "未被界面消费的右键应触发瞄准")
	_mouse(MOUSE_BUTTON_RIGHT, false, Vector2(700, 600))
	state.physics_update(0.0)
	_check(state.current == state.get_node("Idle") and not state.aim_held, "右键释放应结束瞄准")

func _case_inventory_blocks() -> void:
	var state := _player.state_machine
	_ui.visible = true
	_check(not state.combat_input_enabled, "背包显示时应关闭战斗输入")
	state._unhandled_input(_action(&"attack", true))
	state.physics_update(0.0)
	_check(state.current == state.get_node("Idle") and not state.attack_held, "背包显示时不得进入近战")
	_inventory.put_to_inventory(_create(PROJECT_AK_74))
	_player.weapon_hands.set_held(PlayerInventory.EquipmentType.MAIN_WEAPON)
	state._unhandled_input(_action(&"aim", true))
	state.physics_update(0.0)
	_check(state.current == state.get_node("Idle") and not state.aim_held, "背包显示时不得进入瞄准")
	_ui.visible = false
	state._unhandled_input(_action(&"aim", true))
	state.physics_update(0.0)
	_check(state.current == state.get_node("Aim"), "关闭背包后新的瞄准输入应正常生效")
	_ui.visible = true
	_check(state.current == state.get_node("Idle") and not state.aim_held, "打开背包应中止正在进行的瞄准")
	_ui.visible = false
	Input.action_press(&"aim")
	state.physics_update(0.0)
	_check(state.current == state.get_node("Idle"), "关闭背包不得继承旧的持续按键")
	Input.action_release(&"aim")
	state._unhandled_input(_action(&"aim", true))
	state.physics_update(0.0)
	state._input(_action(&"aim", false))
	state.physics_update(0.0)
	_check(state.current == state.get_node("Idle"), "释放事件应清除瞄准状态")

func _case_equip_rect() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1600, 1100)
	_host.add_child(viewport)
	var previous_parent := _ui.get_parent()
	previous_parent.remove_child(_ui)
	viewport.add_child(_ui)
	_ui.visible = true
	_ui.position = Vector2(170, 100)
	_ui.scale = Vector2(1.3, 1.3)
	await _frames(2)
	_ui.equip_area.size += Vector2(100, 60)
	var source := load("res://gui/pick_pile_item_ui.tscn").instantiate() as PickPileItemUI
	_ui.add_child(source)
	source.position = Vector2(100, 150)
	var weapon := _create(PROJECT_AK_74)
	source.item_actions = _ui.item_actions
	ItemTestWorld.add(_host, weapon)
	source.slot_ref = ItemSlotRef.ground(ItemTestWorld.find(weapon))
	source.update_item_ui(weapon)
	await _frames(2)
	var point := _ui.equip_area.get_global_transform_with_canvas() * (_ui.equip_area.size - Vector2(5, 5))
	await _drag_card_to(viewport, source, point)
	_check(_inventory.equipment_slots[PlayerInventory.EquipmentType.MAIN_WEAPON] == weapon, "变换和扩展后的装备区域应接受拖放")
	_check(_inventory.equipment_slots[PlayerInventory.EquipmentType.MAIN_WEAPON] == weapon, "拖放落点应使用实时矩形与局部坐标换算")
	var outside := _create(PROJECT_AK_74)
	ItemTestWorld.add(_host, outside)
	source.slot_ref = ItemSlotRef.ground(ItemTestWorld.find(outside))
	source.update_item_ui(outside)
	var outer_point := _ui.equip_area.get_global_transform_with_canvas() * (_ui.equip_area.size + Vector2(8, -5))
	await _drag_card_to(viewport, source, outer_point)
	_check(_inventory.equipment_slots[PlayerInventory.EquipmentType.MAIN_WEAPON] == weapon \
		and ItemTestWorld.parent(outside) == _host, "扩大区域外的真实落点不能装备")
	var rejected := _create(ItemTestIds.PROJECT_RAG)
	ItemTestWorld.add(_host, rejected)
	source.slot_ref = ItemSlotRef.ground(ItemTestWorld.find(rejected))
	source.update_item_ui(rejected)
	var before := _snapshot_inventory()
	await _drag_card_to(viewport, source, point)
	_check(_snapshot_inventory() == before and ItemTestWorld.parent(rejected) == _host,
		"变换后的装备区拒绝普通物品且不向丢弃区域穿透")
	_check(not _ui._can_drop_data(Vector2.ZERO, null), "无效拖放数据应被拒绝")
	print("INVENTORY_TRANSFORMED_DROP inside=%s outside=%s scale=%s size=%s" % [point, outer_point, _ui.scale, _ui.equip_area.size])
	_ui.position = Vector2.ZERO
	_ui.scale = Vector2.ONE
	_restore_drag_ui(viewport, previous_parent)

func _drag_card_to(viewport: Viewport, source: InventoryCard, point: Vector2) -> void:
	var start := source.get_global_transform_with_canvas() * (source.size * 0.5)
	_mouse(MOUSE_BUTTON_LEFT, true, start, viewport)
	_drag_motion(viewport, start + Vector2(24, 0), Vector2(24, 0))
	await _frames(1)
	var data: Variant = viewport.gui_get_drag_data()
	_check(data is ItemDragData and data.item == source.item and data.is_current(), "真实输入产生当前来源拖动载荷")
	_drag_motion(viewport, point, point - start)
	await _frames(1)
	_mouse(MOUSE_BUTTON_LEFT, false, point, viewport)
	await _frames(2)
	_check(viewport.gui_get_drag_data() == null, "真实释放结束拖动")

func _case_local_ui() -> void:
	var second := load(INVENTORY_SCENE).instantiate() as InventoryUI
	second.visible = false
	_ui.get_parent().add_child(second)
	InventoryTestInput.bind_open_lock(second)
	second.setup(_player)
	var first_slot := _ui.player_slot.item_uis[0]
	var second_slot := second.player_slot.item_uis[0]
	_check(first_slot.item_ui_dropped.is_connected(_ui.handle_item_ui_dropped), "子槽应连接自己的库存界面")
	_check(not first_slot.item_ui_dropped.is_connected(second.handle_item_ui_dropped), "第二个界面不得连接第一个界面的子槽")
	_check(second_slot.item_ui_dropped.is_connected(second.handle_item_ui_dropped), "第二个界面应连接自己的子槽")
	# Static access to InventoryUI.item_menu in this late-loaded suite leaks its autoload dependencies in Godot 4.7.
	var first_menu: ItemUIMenu = _ui.get(&"item_menu")
	var second_menu: ItemUIMenu = second.get(&"item_menu")
	var options := _ui.item_actions.create_options(_create(ItemTestIds.PROJECT_545_AMMO, 2))
	first_menu.set_active(_ui.player_slot, &"First", options)
	second_menu.set_active(second.player_slot, &"Second", options)
	_check(first_menu.option_buttons.size() == 1 and is_instance_valid(first_menu.option_buttons[0]), "更新第二个菜单不得清除第一个菜单")
	options.clear()
	second_menu.set_active(second.player_slot, &"Second", options)
	_check(first_menu.option_buttons.size() == 1 and not first_menu.option_buttons[0].is_queued_for_deletion(), "清空菜单应只操作本菜单")

func _case_wear() -> void:
	var resource := DurabilityItemResource.new()
	resource.wear_per_use = 30
	var item := DurabilityItem.new()
	item.resource = resource
	item.wear_once()
	_check(item.durability == 70, "默认磨损应使用资源字段")
	item.wear(100)
	_check(item.durability == 0, "耐久归零夹取，不销毁实例")
	item.wear(1)
	_check(item.durability == 0 and is_instance_valid(item) and not item.consumed, "磨损接口不得自行销毁物品")
	item.durability = 150
	item.wear(-2)
	_check(item.durability == 100, "耐久应夹取到上限并忽略负磨损")
	item = null

func _case_item_scene() -> void:
	var item := load("res://item/world_item.tscn").instantiate() as WorldItem
	item.position = Vector2(2000, 2000)
	_host.add_child(item)
	_check(item is WorldItem and item.get_script() == WorldItem, "通用物品场景应直接有 WorldItem 表现脚本")

func _case_owned_lifetimes() -> void:
	var gear := _equip_capacity()
	var pile := _create(ItemTestIds.PROJECT_ROPE)
	_inventory.put_to_inventory(pile)
	var weapon := _create(PROJECT_AK_74) as RangedWeapon
	_inventory.put_to_inventory(weapon)
	var ammo := _create(weapon.resource.ammo_types[0].id)
	ItemTestWorld.add(_host, ammo)
	weapon.reload(ammo)
	var loaded := weapon.round
	var references := [weakref(gear), weakref(pile), weakref(weapon), weakref(loaded)]
	_player.free()
	_ui.setup(null)
	ItemTestWorld.clear_created(_created)
	gear = null
	pile = null
	weapon = null
	loaded = null
	await _frames()
	_check(references.all(func(reference: WeakRef) -> bool: return reference.get_ref() == null),
		"玩家与界面释放全部引用后，装备、子槽物品和弹仓资源应自动释放")

func _case_inventory_detach() -> void:
	var gear := _equip_capacity()
	var pile := _create(ItemTestIds.PROJECT_ROPE)
	_inventory.put_to_inventory(pile)
	var weapon := _create(PROJECT_AK_74) as RangedWeapon
	_inventory.put_to_inventory(weapon)
	var ammo := _create(weapon.resource.ammo_types[0].id) as NumberItem
	ItemTestWorld.add(_host, ammo)
	weapon.reload(ammo)
	var loaded := weapon.round
	_host.remove_child(_player)
	_check(is_instance_valid(gear) and (pile != null and not ItemTestWorld.removed(pile)) and (weapon != null and not ItemTestWorld.removed(weapon))
		and is_instance_valid(loaded), "玩家暂时离树不得释放其库存和已装弹药")
	_host.add_child(_player)
	_check(_inventory.find_item(ItemTestIds.PROJECT_ROPE) == pile
		and _inventory.find_item(PROJECT_AK_74) == weapon, "玩家重新入树应保留原库存对象")

func _case_ground_slot_limit() -> void:
	var limit: int = ItemTestCatalog.table(&"number")[ItemTestIds.PROJECT_545_AMMO].stack_limit
	var incoming := _create(ItemTestIds.PROJECT_545_AMMO, limit + 1) as NumberItem
	ItemTestWorld.set_position(incoming, _player.position + Vector2(14, 0))
	ItemTestWorld.add(_host, incoming)
	await _frames()
	var area := ItemTestWorld.world(incoming).get_node("InteractionArea") as Area2D
	_check(_ui.pick_pile_ui_dict.has(area), "超上限地面弹药应先进入实际物品列表")
	if not _ui.pick_pile_ui_dict.has(area):
		return
	var source := _ui.pick_pile_ui_dict[area]
	var target := _ui.player_slot.item_uis[0]
	_check(target._can_drop_data(Vector2.ZERO, source.make_drag_data()), "实际空子槽应接受地面弹药拖入")
	target._drop_data(Vector2.ZERO, source.make_drag_data())
	_check(_inventory.count_item(ItemTestIds.PROJECT_545_AMMO) == limit, "指定子槽不得保存超出堆叠上限的数量")
	_check(ItemTestWorld.parent(incoming) == _host and incoming.number == 1, "超出指定子槽容量的弹药应保留在地面")
	_check(source.number_or_durability.text == "1", "部分拖入应立即刷新地面余量")
	_check(not target._can_drop_data(Vector2.ZERO, source.make_drag_data()), "已占用子槽应拒绝重复拖入")
	_inventory.remove_item(ItemTestIds.PROJECT_545_AMMO, limit)
	if ItemTestWorld.parent(incoming) == _host:
		target._drop_data(Vector2.ZERO, source.make_drag_data())
		_check(_inventory.count_item(ItemTestIds.PROJECT_545_AMMO) == 1 and ItemTestWorld.parent(incoming) == null,
			"再次拖入剩余弹药应转移原对象且数量守恒")
		_check(not _ui.pick_pile_ui_dict.has(area), "完整拖入后应移除地面条目")

func _case_freed_inventory() -> void:
	var gear := _equip_capacity()
	var first := _create(ItemTestIds.PROJECT_ROPE)
	var second := _create(ItemTestIds.PROJECT_RAG)
	InventoryTestInput.place(_inventory, PlayerInventory.EquipmentType.PLAYER_SLOT, 0, first)
	InventoryTestInput.place(_inventory, PlayerInventory.EquipmentType.BACKPACK, 0, second)
	var weapon := _create(PROJECT_AK_74)
	_inventory.put_to_inventory(weapon)
	ItemTestWorld.dispose(first)
	ItemTestWorld.dispose(second)
	ItemTestWorld.dispose(weapon)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not (first != null and not ItemTestWorld.removed(first)) and not (second != null and not ItemTestWorld.removed(second)) and not (weapon != null and not ItemTestWorld.removed(weapon)),
		"本用例必须在物品已消耗之后刷新库存")
	_check(_inventory.equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT].slots[0] == null
		and gear.slots[0] == null, "已消耗的子槽物品引用应清空")
	_check(_inventory.equipment_slots[PlayerInventory.EquipmentType.MAIN_WEAPON] == null
		and not _ui.main_weapon_card.has_data, "已消耗的装备应清空库存和卡片")
	_check(_player.get_node("Sprites").get_child(PlayerInventory.EquipmentType.MAIN_WEAPON).texture == null,
		"已消耗的装备应清空玩家贴图层")
	_check(_inventory.find_item(ItemTestIds.PROJECT_ROPE) == null and _inventory.count_item(ItemTestIds.PROJECT_RAG) == 0,
		"查询应跳过已消耗的物品")
	_check(_inventory.has_space_for(_create(ItemTestIds.PROJECT_ROPE)), "失效引用不应继续占用容量")
	var expired_card := load("res://gui/pick_pile_item_ui.tscn").instantiate() as PickPileItemUI
	_ui.add_child(expired_card)
	expired_card.free()
	_check(not _ui._can_drop_data(Vector2.ZERO, expired_card)
		and not _ui.player_slot.item_uis[0]._can_drop_data(Vector2.ZERO, expired_card)
		and not _ui.backpack_card._can_drop_data(Vector2.ZERO, expired_card),
		"拖放入口应在卡片实际释放后安全拒绝其引用")
	ItemTestWorld.dispose(gear)
	_check(_inventory.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] == null
		and not _ui.backpack_card.has_data, "已消耗的护具应清空装备引用和卡片")

func _case_freed_action(action_name: String) -> void:
	_equip_capacity()
	var action: Callable
	var expired: Item
	var weapon: RangedWeapon
	match action_name:
		"consume":
			expired = _create(ItemTestIds.PROJECT_SALINE_BAG)
			_inventory.put_to_inventory(expired)
			action = _option(expired, &"Consume").action
			action.call()
		"split":
			expired = _create(ItemTestIds.PROJECT_545_AMMO, 2)
			_inventory.put_to_inventory(expired)
			action = _option(expired, &"Split").action
			ItemTestWorld.dispose(expired)
		"reload_ammo", "reload_weapon", "eject":
			weapon = _create(PROJECT_AK_74) as RangedWeapon
			_inventory.put_to_inventory(weapon)
			var ammo := _create(ItemTestIds.PROJECT_545_AMMO, 2) as NumberItem
			_inventory.put_to_inventory(ammo)
			if action_name == "eject":
				weapon.reload(ammo)
				action = _option(weapon, &"Eject").action
			else:
				action = _option(ammo, &"Load into main").action
			expired = ammo if action_name == "reload_ammo" else weapon
			ItemTestWorld.dispose(expired)
		"craft":
			expired = _create(ItemTestIds.PROJECT_ROPE)
			var sack := _create(ItemTestIds.PROJECT_BURLAP_SACK)
			_inventory.put_to_inventory(expired)
			_inventory.put_to_inventory(sack)
			var options := _ui.item_actions.create_crafting_options(expired, sack)
			_check(not options.is_empty(), "失效合成回归必须先获得可执行配方")
			if options.is_empty():
				return
			action = options[0].action
			action.call()
			_player.status.tick(5.0)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not (expired != null and not ItemTestWorld.removed(expired)), "保存的动作参数必须已经消耗")
	_check(_ui.item_actions.create_options(expired).is_empty(), "已消耗的物品不得生成菜单动作")
	_check(_ui.item_actions.get_recipes(expired, _create(ItemTestIds.PROJECT_BURLAP_SACK)).is_empty(),
		"已消耗的原料不得生成配方")
	if action_name == "reload_weapon":
		var ammo_options := _ui.item_actions.create_options(_inventory.find_item(ItemTestIds.PROJECT_545_AMMO))
		_check(ammo_options.all(func(option: ItemActions.ItemAction) -> bool: return option.name != &"Load into main"),
			"装备槽尚未刷新时也不得为已释放武器生成装弹动作")
	var before := _snapshot_inventory()
	var status_before := Vector4(_player.status.health, _player.status.hunger, _player.status.thirst, _player.status.temperature)
	var ground_count := _host.get_child_count()
	_check(action.is_valid(), "失效参数回归仍应持有可调用的方法")
	action.call()
	_check(_snapshot_inventory() == before and _host.get_child_count() == ground_count,
		"已消耗后的动作不得再次消耗、造物或落地")
	_check(Vector4(_player.status.health, _player.status.hunger, _player.status.thirst, _player.status.temperature)
		.is_equal_approx(status_before), "已消耗后的动作不得改变状态数值")
	_check(not _ui.get_node("SplitItemDialog").visible, "失效拆分动作不得打开对话框")
	if action_name == "reload_ammo":
		_check(weapon.get_round_count() == 0, "已释放弹药的装弹回调不得修改弹匣")

func _case_ui_rebind() -> void:
	_inventory.put_to_inventory(_create(PROJECT_ARMY_HELMET))
	var ammunition := _create(ItemTestIds.PROJECT_545_AMMO, 2) as NumberItem
	_inventory.put_to_inventory(ammunition)
	var old_ground := _create(ItemTestIds.PROJECT_RAG)
	ItemTestWorld.set_position(old_ground, _player.position + Vector2(14, 0))
	ItemTestWorld.add(_host, old_ground)
	var second := load(PLAYER_SCENE).instantiate() as Player
	second.position = Vector2(600, 30)
	_host.add_child(second)
	second.set_physics_process(false)
	second.get_node("Camera2D").enabled = false
	var new_ground := _create(ItemTestIds.PROJECT_ROPE)
	ItemTestWorld.set_position(new_ground, second.position + Vector2(14, 0))
	ItemTestWorld.add(_host, new_ground)
	await _frames()
	var old_area := ItemTestWorld.world(old_ground).get_node("InteractionArea") as Area2D
	var new_area := ItemTestWorld.world(new_ground).get_node("InteractionArea") as Area2D
	_check(_ui.pick_pile_ui_dict.has(old_area), "重新绑定前应持有旧玩家的地面条目")
	_ui.visible = true
	_ui.show_spin_box(ammunition)
	var menu: ItemUIMenu = _ui.get(&"item_menu")
	menu.set_active(_ui.player_slot.item_uis[0], &"Old", _ui.item_actions.create_options(ammunition))
	_ui.setup(second)
	_ui.setup(second)
	_check(_ui.player == second, "库存界面应绑定到新玩家")
	_check(_player.state_machine.combat_input_enabled and not second.state_machine.combat_input_enabled,
		"可见界面重新绑定应释放旧玩家的锁并锁住新玩家")
	_check(not menu.visible and not _ui.get_node("SplitItemDialog").visible, "重新绑定应取消旧菜单与拆分对话框")
	_check(not _ui.helmet_card.has_data, "新玩家空装备槽不得保留旧玩家卡片")
	_check(not _ui.pick_pile_ui_dict.has(old_area) and _ui.pick_pile_ui_dict.has(new_area),
		"重新绑定应替换为新玩家的地面条目")
	_check(not _inventory.slot_item_changed.is_connected(_ui.update_inventory_ui)
		and second.inventory.slot_item_changed.is_connected(_ui.update_inventory_ui), "应断开旧库存连接并连接新库存")
	_player.detection_area.area_entered.emit(old_area)
	_player.detection_area.area_exited.emit(new_area)
	_inventory.slot_item_changed.emit(PlayerInventory.EquipmentType.HELMET,
		_inventory.equipment_slots[PlayerInventory.EquipmentType.HELMET])
	_check(not _ui.pick_pile_ui_dict.has(old_area) and _ui.pick_pile_ui_dict.has(new_area)
		and not _ui.helmet_card.has_data, "旧玩家的检测与库存信号不得再影响界面")
	var target := _ui.player_slot.item_uis[0]
	_check(target.item_ui_dropped.get_connections().size() == 1
		and target.item_clicked.get_connections().size() == 1, "重新绑定不得累积本地卡片连接")
	if not _ui.pick_pile_ui_dict.has(new_area):
		_ui._on_area_entered(new_area)
	if not _ui.pick_pile_ui_dict.has(new_area):
		_check(false, "新玩家的地面物品必须能够构造实际拖入路径")
		return
	target._drop_data(Vector2.ZERO, _ui.pick_pile_ui_dict[new_area].make_drag_data())
	_check(second.inventory.find_item(ItemTestIds.PROJECT_ROPE) == new_ground
		and _inventory.count_item(ItemTestIds.PROJECT_ROPE) == 0, "拖入物品应只归新玩家所有")
	_player.free()
	await get_tree().process_frame
	await get_tree().process_frame
	_check((new_ground != null and not ItemTestWorld.removed(new_ground)) and second.inventory.find_item(ItemTestIds.PROJECT_ROPE) == new_ground,
		"释放旧玩家不得销毁新玩家持有的物品")

func _case_multiple_ui_visibility() -> void:
	var state := _player.state_machine
	_ui.visible = true
	var second := load(INVENTORY_SCENE).instantiate() as InventoryUI
	second.visible = false
	_ui.get_parent().add_child(second)
	InventoryTestInput.bind_open_lock(second)
	second.setup(_player)
	_check(not state.combat_input_enabled, "隐藏界面 setup 不得解除已打开界面的战斗锁")
	state._unhandled_input(_action(&"attack", true))
	state.physics_update(0.0)
	_check(state.current == state.get_node("Idle") and not state.attack_held, "另一界面打开时仍应阻止近战")
	second.visible = true
	_ui.visible = false
	_check(not state.combat_input_enabled, "关闭第一份界面时第二份仍应阻止战斗")
	_ui.visible = true
	second.visible = false
	_check(not state.combat_input_enabled, "关闭第二份界面时第一份仍应阻止战斗")
	second.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not state.combat_input_enabled, "释放隐藏界面不得解除可见界面的锁")
	_ui.visible = false
	_check(state.combat_input_enabled, "最后一份界面关闭后应恢复战斗输入")
	state._unhandled_input(_action(&"attack", true))
	state.physics_update(0.0)
	_check(state.current == state.get_node("MeleeAttack"), "所有界面关闭后新的攻击应正常生效")

func _case_multiple_ui_exit() -> void:
	var state := _player.state_machine
	var parent := _ui.get_parent()
	_ui.visible = true
	var second := load(INVENTORY_SCENE).instantiate() as InventoryUI
	parent.add_child(second)
	InventoryTestInput.bind_open_lock(second)
	second.setup(_player)
	parent.remove_child(_ui)
	_check(not state.combat_input_enabled, "移除一份可见界面时另一份仍应阻止战斗")
	parent.add_child(_ui)
	await _frames()
	second.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not state.combat_input_enabled, "重新入树的可见界面应继续阻止战斗")
	parent.remove_child(_ui)
	_check(state.combat_input_enabled, "最后一份界面离树后应恢复战斗输入")
	parent.add_child(_ui)
	await _frames()
	_player.locks.set_locked(state, ControlLocks.COMBAT, true)
	_ui.visible = false
	_check(not state.combat_input_enabled, "关闭界面不得解除其他调用方设置的战斗锁")
	_player.locks.set_locked(state, ControlLocks.COMBAT, false)
	_check(state.combat_input_enabled, "全部调用方释放锁后才应恢复输入")

func _case_detached_player_ui(operation: String, other_ui: bool) -> void:
	var state := _player.state_machine
	_ui.visible = true
	var second_ui: InventoryUI
	if other_ui:
		second_ui = load(INVENTORY_SCENE).instantiate() as InventoryUI
		_ui.get_parent().add_child(second_ui)
		InventoryTestInput.bind_open_lock(second_ui)
		second_ui.setup(_player)
	await _frames()
	_check(not state.combat_input_enabled, "初始化回调结束后可见库存应阻止战斗")
	_host.remove_child(_player)
	_check(is_instance_valid(state) and not state.is_inside_tree(), "夹具应保留已经初始化的离树状态机")
	match operation:
		"close":
			_ui.visible = false
		"rebind":
			var new_player := load(PLAYER_SCENE).instantiate() as Player
			new_player.position = Vector2(600, 30)
			_host.add_child(new_player)
			new_player.set_physics_process(false)
			new_player.get_node("Camera2D").enabled = false
			_ui.setup(new_player)
			_check(not new_player.state_machine.combat_input_enabled, "重新绑定后可见库存应锁住新玩家")
			_check(not _inventory.slot_item_changed.is_connected(_ui.update_inventory_ui), "离树旧玩家的库存连接应被断开")
			_ui.visible = false
			_check(new_player.state_machine.combat_input_enabled, "关闭重新绑定的库存应释放新玩家的锁")
		"free":
			_ui.queue_free()
			await _frames()
			_check(not is_instance_valid(_ui), "夹具应实际释放库存界面")
	_check(state.combat_input_enabled == (not other_ui), "离树期间应仅释放本界面来源的锁")
	if other_ui:
		state._unhandled_input(_action(&"attack", true))
		state._unhandled_input(_action(&"aim", true))
		_check(not state.attack_held and not state.aim_held, "另一份库存可见时仍应拒绝攻击和瞄准")
		second_ui.visible = false
		_check(state.combat_input_enabled, "玩家仍离树时关闭最后一份库存应立即释放锁")
	_host.add_child(_player)
	await _frames()
	_check(state.combat_input_enabled, "玩家回树后不应遗留库存输入锁")
	_check(not state.attack_held and not state.aim_held, "玩家回树后不应继承旧的攻击或瞄准输入")
	Input.action_press(&"attack")
	state.physics_update(0.0)
	_check(state.current == state.get_node("Idle"), "回树后没有新按下事件时不应攻击")
	Input.action_release(&"attack")
	state._unhandled_input(_action(&"attack", true))
	state.physics_update(0.0)
	_check(state.current == state.get_node("MeleeAttack") and state.attack_held, "玩家回树后新的攻击输入应生效")
	state._input(_action(&"attack", false))
	state.transition_to("Idle")
	_check(not state.attack_held, "玩家回树后的攻击释放应清除持续输入")
	_check(_inventory.put_to_inventory(_create(PROJECT_AK_74)), "夹具应装备 " + _describe(PROJECT_AK_74))
	_player.weapon_hands.set_held(PlayerInventory.EquipmentType.MAIN_WEAPON)
	state._unhandled_input(_action(&"aim", true))
	state.physics_update(0.0)
	_check(state.current == state.get_node("Aim") and state.aim_held, "玩家回树后新的瞄准输入应生效")
	state._input(_action(&"aim", false))
	state.physics_update(0.0)
	_check(state.current == state.get_node("Idle") and not state.aim_held, "玩家回树后的瞄准释放应返回待机")

func _item_record(item: Item) -> Variant:
	if item == null:
		return null
	var type_fields := {}
	for property in item.resource.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and property.usage & PROPERTY_USAGE_STORAGE:
			var value: Variant = item.resource.get(property.name)
			type_fields[property.name] = value.resource_path if value is Resource else value
	var record := {"class": item.get_script().resource_path, "type": type_fields,
		"id": item.get_item_id(), "name": item.get_item_name(), "consumed": item.consumed}
	if item is NumberItem:
		record.merge({"number": item.number, "water": item.water_remaining, "food": item.food_remaining})
	if item is DurabilityItem:
		record["durability"] = item.durability
	if item is Gear:
		var children: Array = []
		for child in item.slots:
			children.append(_item_record(child))
		record["slots"] = children
	if item is RangedWeapon:
		record["round"] = _item_record(item.round)
	return record

func _case_resource_resource_roundtrip() -> void:
	for project_item_id in STORE_EQUIPMENT:
		_check(_inventory.put_to_inventory(_create(project_item_id)), "往返夹具填满全部装备槽")
	var backpack := _inventory.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] as Gear
	var nested := _create(ItemTestIds.PROJECT_BAG) as Gear
	backpack.set_slot(0, nested)
	for item in _inventory.equipment_slots:
		if item is DurabilityItem:
			item.durability = 61.5
		if item is Gear:
			for index in range(item.slots.size()):
				if item.slots[index] == null:
					item.set_slot(index, _create(ItemTestIds.PROJECT_545_AMMO, 29))
		if item is RangedWeapon:
			item.round = _create(item.resource.ammo_types[0].id, 3) as NumberItem
	nested.durability = 43.25
	var water := _create(ItemTestIds.PROJECT_WATER_BOTTLE) as NumberItem
	water.water_remaining = 37.5
	nested.set_slot(0, water)
	for index in range(1, nested.slots.size()):
		nested.set_slot(index, _create(ItemTestIds.PROJECT_545_AMMO, 7))
	var food := _create(preload("res://item/res/status_item/mre_ration_1.tres").id) as NumberItem
	food.food_remaining = 25.0
	var clothes := _inventory.equipment_slots[PlayerInventory.EquipmentType.CLOTHES] as Gear
	clothes.set_slot(0, food)
	_check(_inventory.equipment_slots.all(func(item: Item) -> bool: return item != null),
		"往返夹具没有空装备槽")
	for item in _inventory.equipment_slots + [nested]:
		if item is Gear:
			_check(item.slots.all(func(child: Item) -> bool: return child != null),
				"往返夹具的已装备与嵌套容器均装满")
	var expected: Array = []
	for item in _inventory.equipment_slots:
		expected.append(_item_record(item))
	var dictionary := _inventory.data.to_dict()
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(dictionary, "", true, true))
	var loaded := InventoryData.new()
	for index in range(loaded.equipment_slots.size()):
		loaded.equipment_slots[index] = ItemCreator.from_dict(parsed.equipment_slots[index])
	_check(loaded != _inventory.data and loaded.equipment_slots.all(func(item: Item) -> bool: return item != null), "字典重建独立且完整的库存树")
	var second: Dictionary = JSON.parse_string(JSON.stringify(loaded.to_dict(), "", true, true))
	_check(second == parsed, "再次保存没有补满水量、食物或弹仓")
	if loaded == null:
		return
	var actual: Array = []
	for item in loaded.equipment_slots:
		actual.append(_item_record(item))
	_check(actual == expected, "全部装备、嵌套容器、数量、水量、食物份量、耐久、弹仓逐项一致")
	for type in range(1, loaded.equipment_slots.size()):
		_check(loaded.equipment_slots[type] != _inventory.equipment_slots[type]
			and loaded.equipment_slots[type].resource == _inventory.equipment_slots[type].resource,
			"实例独立且共享只读类型资源")
	var loaded_bag := loaded.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] as Gear
	var loaded_nested := loaded_bag.slots[0] as Gear
	var loaded_water := loaded_nested.slots[0] as NumberItem
	loaded_water.water_remaining = 5.0
	_check(water.water_remaining == 37.5, "读回后的实例变化不修改原库存")
	print("ITEM_RESOURCE_ROUNDTRIP equipment=9 nested=true ammo=true water=37.5 food=25 durability=61.5 independent=true")

func _capacity_gear_types() -> Array[GearResource]:
	var types: Array[GearResource] = []
	for type in ItemDatabase.get_default().items:
		if type is GearResource and type.slot_number > 0:
			types.append(type)
	return types

func _fill_player_pocket() -> void:
	_player.item_drop_target.container = _host
	var pocket := _inventory.equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT] as Gear
	for _attempt in range(pocket.slots.size()):
		_inventory.store_item(_create(ItemTestIds.PROJECT_WATER_BOTTLE))
	_check(not pocket.has_empty_slot(), "自带槽占满后旧容器只能存入新穿戴的容器")

# Builds the chain only through public inventory calls: wearing a new container drops the old one,
# and storing the old one (with its contents) puts it into the new container.
func _build_container_chain(type: GearResource, depth: int) -> Gear:
	var worn := _create(type.id) as Gear
	_check(_inventory.put_to_inventory(worn), "穿戴 %s" % type.item_name)
	var slot := PlayerInventory.get_equipment_type(worn)
	var water := _create(ItemTestIds.PROJECT_WATER_BOTTLE) as NumberItem
	water.water_remaining = 37.5
	_check(_inventory.store_item(water) and worn.slots.has(water), "最内层容器存入水瓶")
	for level in range(1, depth):
		var outer := _create(type.id) as Gear
		outer.durability = 40.0 + level % 50
		if not _inventory.put_to_inventory(outer) or _inventory.equipment_slots[slot] != outer:
			_check(false, "%s 第 %d 层换穿新容器" % [type.item_name, level + 1])
			return null
		if not _inventory.store_item(worn) or not outer.slots.has(worn):
			_check(false, "%s 第 %d 层存入旧容器" % [type.item_name, level + 1])
			return null
		worn = outer
	return worn

func _container_depth(item: Item) -> int:
	var depth := 0
	while item is Gear:
		depth += 1
		var inner: Item = null
		for child in item.slots:
			if child is Gear:
				inner = child
		item = inner
	return depth

func _roundtrip_text(item: Item) -> Array:
	var text := JSON.stringify(item.to_dict(), "", true, true)
	var parsed: Variant = JSON.parse_string(text)
	var restored: Item = ItemCreator.from_dict(parsed) if parsed is Dictionary else null
	var restored_text := JSON.stringify(restored.to_dict(), "", true, true) if restored != null else ""
	return [restored, text, restored_text]

func _case_nested_containers_roundtrip() -> void:
	var types := _capacity_gear_types()
	_check(types.size() == CAPACITY_GEAR_TYPES, "目录中有容量的护具类型共 %d 种" % types.size())
	_fill_player_pocket()
	var restored_count := 0
	for type in types:
		var top := _build_container_chain(type, NESTED_CONTAINER_DEPTH)
		if top == null:
			continue
		_check(_inventory.can_accept_item(top) and PlayerInventory.get_inventory_owner(top) == _inventory,
			"%s 的 %d 层容器由本库存接收" % [type.item_name, NESTED_CONTAINER_DEPTH])
		var result := _roundtrip_text(top)
		var restored := result[0] as Item
		if restored == null:
			_check(false, "%s 的 %d 层合法库存树可由字典重建" % [type.item_name, NESTED_CONTAINER_DEPTH])
		else:
			restored_count += 1
			_check(_container_depth(restored) == NESTED_CONTAINER_DEPTH and result[2] == result[1]
				and JSON.stringify(_item_record(restored), "", true, true) == JSON.stringify(_item_record(top), "", true, true),
				"%s 的 %d 层容器、耐久与最内层水量逐项一致" % [type.item_name, NESTED_CONTAINER_DEPTH])
			_check(PlayerInventory.get_inventory_owner(restored) == null, "重建的树不属于任何库存")
		_inventory.drop_item(PlayerInventory.get_equipment_type(top))
	print("ITEM_NESTED_ROUNDTRIP capacity_types=%d depth=%d restored=%d" % [types.size(), NESTED_CONTAINER_DEPTH, restored_count])

func _case_deep_container_chain_roundtrip() -> void:
	_fill_player_pocket()
	var type := ItemCreator.get_resource(PROJECT_MOUNTAIN_BACKPACK) as GearResource
	var top := _build_container_chain(type, DEEP_CONTAINER_DEPTH)
	if top == null:
		return
	_check(_container_depth(top) == DEEP_CONTAINER_DEPTH and _inventory.count_item(type.id) == DEEP_CONTAINER_DEPTH,
		"库存接收 %d 层同类背包" % DEEP_CONTAINER_DEPTH)
	var result := _roundtrip_text(top)
	var restored := result[0] as Item
	_check(restored != null and _container_depth(restored) == DEEP_CONTAINER_DEPTH and result[2] == result[1],
		"%d 层容器经 JSON 文本往返后逐字一致" % DEEP_CONTAINER_DEPTH)
	print("ITEM_DEEP_CHAIN_ROUNDTRIP depth=%d restored=%s" % [DEEP_CONTAINER_DEPTH, restored != null])

func _case_rejects_cyclic_records() -> void:
	var record := (_create(ItemTestIds.PROJECT_BAG) as Gear).to_dict()
	record.slots[0] = record
	_check(ItemCreator.from_dict(record) == null, "子槽引用自身的记录被拒绝")
	record.slots[0] = null
	var shared := (_create(ItemTestIds.PROJECT_BAG) as Gear).to_dict()
	var outer := (_create(PROJECT_MOUNTAIN_BACKPACK) as Gear).to_dict()
	outer.slots[0] = shared
	outer.slots[1] = shared
	_check(ItemCreator.from_dict(outer) == null, "同一记录出现两次被拒绝")
	_check(ItemCreator.from_dict((_create(ItemTestIds.PROJECT_BAG) as Gear).to_dict()) != null, "普通记录仍可重建")

func _case_ground_menu_split(kind: String) -> void:
	if kind == "full":
		_check(_inventory.store_item(_create(ItemTestIds.PROJECT_RAG, 5)), "地面拆分满库存夹具占满自带槽")
	var item := _create(ItemTestIds.PROJECT_545_AMMO, 10) as NumberItem
	ItemTestWorld.add(_host, item)
	var world := ItemTestWorld.find(item)
	world.position = _player.position + Vector2(8, 0)
	_ui.visible = true
	await _frames(5)
	var area := world.get_node("InteractionArea") as Area2D
	var card := _ui.pick_pile_ui_dict.get(area) as PickPileItemUI
	_check(card != null and card.item == item, "实际重叠检测创建地面物品卡")
	if card == null:
		return
	var options := card.item_actions.create_options(item)
	var split: ItemActions.ItemAction
	for option in options:
		if option.name == &"Split":
			split = option
	_check(split != null, "地面可堆叠物品菜单提供拆分")
	if split == null:
		return
	split.action.call()
	var dialog := _ui.get_node("SplitItemDialog") as SplitItemDialog
	_check(dialog.visible and dialog.item == item, "地面菜单动作通过绑定接线打开数量对话框")
	dialog.get_node("%SpinBox").value = 3
	if kind == "changed":
		world.instance = _create(ItemTestIds.PROJECT_545_AMMO, 9)
	elif kind == "freed":
		world.queue_free()
	elif kind == "foreign":
		var other := load(PLAYER_SCENE).instantiate() as Player
		_host.add_child(other)
		other.status.process_mode = Node.PROCESS_MODE_DISABLED
		_check(other.inventory.store_item(item), "确认前来源被另一玩家接收")
	var observations: Array[bool] = []
	item.changed.connect(func() -> void:
		var total := _inventory.count_item(ItemTestIds.PROJECT_545_AMMO)
		for child in _host.get_children():
			if child is WorldItem and child.instance is NumberItem and child.instance.resource == item.resource:
				total += child.instance.number
		observations.append(total == 10))
	dialog.button_action()
	_check(not dialog.visible and dialog.item == null, "确认后拆分对话框关闭并清除引用")
	if kind in ["changed", "freed", "foreign"]:
		_check(item.number == 10 and _inventory.count_item(ItemTestIds.PROJECT_545_AMMO) == 0 \
			and observations.is_empty(), "失效世界节点、预期实例或跨玩家来源原子拒绝")
	else:
		_check(item.number == 7 and world.instance == item and world.get_parent() == _host, "地面原堆保留七发与原世界实例")
		_check(observations == [true], "地面原堆 changed 在新堆库存或落地完成后发出")
		if kind == "empty":
			_check(_inventory.count_item(ItemTestIds.PROJECT_545_AMMO) == 3, "空库存收到选定三发且不合回地面原堆")
		else:
			var part: NumberItem
			for child in _host.get_children():
				if child is WorldItem and child.instance is NumberItem and child.instance != item and child.instance.resource == item.resource:
					part = child.instance
			_check(_inventory.count_item(ItemTestIds.PROJECT_545_AMMO) == 0 and part != null and part.number == 3 \
				and ItemTestWorld.position(part, true).is_equal_approx(_player.global_position), "满库存新三发按基准落到玩家脚下")
	print("GROUND_MENU_SPLIT kind=%s source=%d inventory=%d" % [kind, item.number, _inventory.count_item(ItemTestIds.PROJECT_545_AMMO)])

func _case_resource_split_observers() -> void:
	_equip_capacity()
	var item := _create(ItemTestIds.PROJECT_545_AMMO, 10) as NumberItem
	_inventory.store_item(item)
	var totals: Array[int] = []
	var owned: Array[bool] = []
	item.changed.connect(func() -> void:
		totals.append(_inventory.count_item(ItemTestIds.PROJECT_545_AMMO))
		_inventory.drop_to_world(item)
		owned.append(_inventory.contains_instance(item)))
	_check(_inventory.split_stack(item, 3), "资源观察拆分成功")
	_check(totals == [10] and owned == [true] and item.number == 7 \
		and _inventory.count_item(ItemTestIds.PROJECT_545_AMMO) == 10 and ItemTestWorld.parent(item) == null,
		"Item.changed 仅看到提交后的完整总量且旧公开丢弃不能重入")
	print("INVENTORY_RESOURCE_SPLIT observed=%s owned=%s final=%d" % [totals, owned, _inventory.count_item(ItemTestIds.PROJECT_545_AMMO)])

func _case_resource_swap_observers() -> void:
	var gear := _equip_capacity()
	var pocket := _inventory.equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT] as Gear
	var ammo := _create(ItemTestIds.PROJECT_545_AMMO, 10)
	var rope := _create(ItemTestIds.PROJECT_ROPE)
	_inventory.put_to_slot(ammo, [pocket])
	_inventory.put_to_slot(rope, [gear])
	var observations: Array[bool] = []
	var observer := func() -> void:
		observations.append(pocket.slots[0] == rope and gear.slots[0] == ammo \
			and PlayerInventory.get_inventory_owner(ammo) == _inventory \
			and PlayerInventory.get_inventory_owner(rope) == _inventory)
	pocket.changed.connect(observer)
	gear.changed.connect(observer)
	_check(_inventory.move(ItemSlotRef.in_gear(pocket, 0), ItemSlotRef.in_gear(gear, 0), ammo), "双容器交换成功")
	_check(observations == [true, true], "两个 Gear.changed 均只见最终唯一来源及完整归属")
	print("INVENTORY_RESOURCE_SWAP observations=%s" % [observations])

func _case_notification_writer(kind: String) -> void:
	var gear := _equip_capacity()
	var item := _create(ItemTestIds.PROJECT_545_AMMO, 10) as NumberItem
	_inventory.store_item(item)
	var candidate := _create(ItemTestIds.PROJECT_RAG)
	if kind == "release":
		_check(_inventory.put_to_slot(candidate, [gear]), "待释放内容物进入已装备背包")
		gear.durability = 0.0
		_check(gear.slots.has(candidate), "破损背包仍持有待释放内容物")
	elif kind == "equip":
		_check(_inventory.put_to_inventory(_create(PROJECT_AK_74)), "当前主武器装备成功")
		candidate = _create(ItemTestIds.PROJECT_M4_CARBINE)
		_check(_inventory.store_item(candidate), "合法备用主武器进入容器")
	if kind in ["release", "equip", "consume"]:
		var baseline := _inventory.data.to_dict()
		match kind:
			"release":
				_inventory.release_broken_gear(gear)
				_check(not gear.slots.has(candidate) and not _inventory.contains_instance(candidate) \
					and ItemTestWorld.parent(candidate) == _host, "通知外破损背包释放原内容物到地面")
			"equip":
				var previous := _inventory.equipment_slots[PlayerInventory.EquipmentType.MAIN_WEAPON]
				_check(_inventory.equip(InventoryTestInput.source(_inventory, candidate), candidate), "通知外合法备用主武器可装备")
				_check(_inventory.equipment_slots[PlayerInventory.EquipmentType.MAIN_WEAPON] == candidate \
					and not _inventory.contains_instance(previous) and ItemTestWorld.parent(previous) == _host,
					"通知外备用武器替换当前主武器")
			"consume":
				_check(_inventory.consume_item(item) and item.number == 9, "通知外合法来源可扣减一发")
		_check(_inventory.data.to_dict() != baseline, "通知外写入口夹具确实改变库存：" + kind)
		print("INVENTORY_NOTIFICATION_FIXTURE kind=%s changed=%s" % [kind, _inventory.data.to_dict() != baseline])
		_check(_inventory.replace_data(InventoryData.from_dict(baseline)), "通知门禁夹具恢复到写入前状态")
		item = _inventory.find_item(ItemTestIds.PROJECT_545_AMMO) as NumberItem
		if kind != "consume":
			candidate = _inventory.find_item(candidate.get_item_id())
	var saved_action: ItemActions.ItemAction
	var water: NumberItem
	if kind == "action":
		water = _create(ItemTestIds.PROJECT_WATER_BOTTLE) as NumberItem
		_inventory.store_item(water)
		saved_action = _option(water, &"Consume")
	var states: Array[bool] = []
	var attempt := func() -> void:
		var before := _inventory.data.to_dict()
		var old_quantity := item.number
		var current := _inventory.find_item(ItemTestIds.PROJECT_545_AMMO) as NumberItem
		var current_quantity := current.number
		var current_gear := _inventory.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] as Gear
		var current_source := InventoryTestInput.source(_inventory, current)
		var target := ItemSlotRef.in_gear(current_gear, 2)
		var rejected := true
		match kind:
			"pickup": rejected = not _inventory.put_to_inventory(candidate)
			"store": rejected = not _inventory.store_item(candidate)
			"slot": rejected = not _inventory.put_to_slot(candidate)
			"remove": rejected = not _inventory.remove_item(ItemTestIds.PROJECT_545_AMMO, 1)
			"consume":
				rejected = not _inventory.consume_item(item)
				_check(item.number == old_quantity, "通知中消费旧弹药实例保持数量不变")
				if current != item:
					rejected = not _inventory.consume_item(current) and rejected
				print("INVENTORY_NOTIFICATION_CONSUME restored=%s rejected=%s old_before=%d old_after=%d current_before=%d current_after=%d" \
					% [current != item, rejected, old_quantity, item.number, current_quantity, current.number])
			"drop_slot": _inventory.drop_item(PlayerInventory.EquipmentType.PLAYER_SLOT, 0)
			"drop_world": _inventory.drop_to_world(current)
			"release": _inventory.release_broken_gear(current_gear)
			"move": rejected = not _inventory.move(current_source, target, current)
			"equip":
				var weapon := _inventory.find_item(ItemTestIds.PROJECT_M4_CARBINE)
				rejected = not _inventory.equip(InventoryTestInput.source(_inventory, weapon), weapon)
			"drop": rejected = not _inventory.drop(current_source, current)
			"split": rejected = not _inventory.split_stack(current, 1)
			"replace": rejected = not _inventory.replace_data(InventoryData.from_dict(before))
			"slots_setter": _inventory.equipment_slots = InventoryData.new().equipment_slots
			"action": saved_action.action.call()
		states.append(rejected and _inventory.data.to_dict() == before and item.number == old_quantity \
			and ItemTestWorld.parent(item) == null and ItemTestWorld.parent(current) == null \
			and (kind != "action" or (water.water_remaining == 100.0 and _player.status.item_use_remaining == 0.0)))
	var restore_baseline := _inventory.data.to_dict()
	item.changed.connect(attempt)
	_check(_inventory.split_stack(item, 3), "资源通知门禁夹具拆分成功")
	_check(states == [true], "资源通知中公开写入口拒绝重入：" + kind)
	item.changed.disconnect(attempt)
	states.clear()
	_check(_inventory.replace_data(InventoryData.from_dict(restore_baseline)), "恢复广播使用独立的合法写夹具")
	_inventory.equipment_changed.connect(func(_type: int, _item: Item) -> void:
		if states.is_empty():
			attempt.call())
	var saved := _inventory.data.to_dict()
	_check(_inventory.replace_data(InventoryData.from_dict(saved)), "恢复广播门禁夹具成功")
	_check(states == [true] and _inventory.data.to_dict() == saved, "恢复广播中公开写入口拒绝重入：" + kind)
	print("INVENTORY_NOTIFICATION_WRITER kind=%s protected=%s" % [kind, not _case_failed])

func _case_restore_saved_interaction(kind: String) -> void:
	_equip_capacity()
	var item: Item
	var options: Array[ItemActions.ItemAction]
	var service_options: Array[ItemActions.ItemAction]
	var service := _inventory.item_actions
	var provider := InspectProvider.new(&"inspect", &"Inspect", -1)
	service.register_provider(provider)
	match kind:
		"water": item = _create(ItemTestIds.PROJECT_WATER_BOTTLE)
		"food": item = _create(preload("res://item/res/status_item/tomato.tres").id)
		"eject":
			item = _create(PROJECT_AK_74)
			(item as RangedWeapon).reload(_create(ItemTestIds.PROJECT_545_AMMO, 10))
		"craft": item = _create(ItemTestIds.PROJECT_ROPE)
		_: item = _create(ItemTestIds.PROJECT_545_AMMO, 10)
	if kind != "ground_drag":
		_check(_inventory.store_item(item), "恢复交互夹具入库")
	var card: InventoryCard = _find_slot_card(item)
	if kind == "eject":
		card = _ui.main_weapon_card
	if kind == "ground_drag":
		var world := ItemTestWorld.world(item)
		_host.add_child(world)
		var area := world.get_node("InteractionArea") as InteractionArea
		_ui._on_area_entered(area)
		card = _ui.pick_pile_ui_dict[area]
	if kind == "craft":
		var second := _create(ItemTestIds.PROJECT_BURLAP_SACK)
		_inventory.store_item(second)
		options = _ui.item_actions.create_crafting_options(item, second)
		service_options = service.create_crafting_options(item, second)
	else:
		options = _ui.item_actions.create_options(item)
		service_options = service.create_options(item)
	_check(not options.is_empty() and not service_options.is_empty(), "保存界面与服务动作")
	_ui.visible = true
	var menu: ItemUIMenu = _ui.get(&"item_menu")
	menu.set_active(card, &"Item", options)
	var drag := card.make_drag_data()
	var dialog := _ui.get_node("SplitItemDialog") as SplitItemDialog
	if kind == "dialog":
		_ui.show_spin_box(item)
	var before := _inventory.data.to_dict()
	var old_record := item.to_dict()
	_check(not _inventory.replace_data(null) and _inventory.replace_data(_inventory.data), "失败与幂等恢复保持当前数据")
	_check(menu.visible and drag.is_current() and (kind != "dialog" or dialog.visible), "失败与幂等恢复保持现有交互")
	var viewport := _ui.get_viewport()
	if kind == "ground_drag":
		card.force_drag(drag, Control.new())
		_check(viewport.gui_get_drag_data() == drag, "地面来源启动真实活动拖动")
	_check(_inventory.replace_data(InventoryData.from_dict(before)), "成功恢复新数据树")
	_check(not menu.visible and not dialog.visible and dialog.item == null, "成功恢复关闭旧菜单与拆分对话框")
	_check(not drag.is_current() and viewport.gui_get_drag_data() == null, "成功恢复使库存及地面旧载荷失效并取消活动拖动")
	for option in options + service_options:
		option.action.call()
	if kind == "dialog":
		dialog.button_action()
	_check(item.to_dict() == old_record and _inventory.data.to_dict() == before \
		and _player.status.item_use_remaining == 0.0 and provider.executions.is_empty() and not dialog.visible,
		"旧 Consume、Split、Eject、Craft 与扩展动作不能操作恢复前的数据")
	_check(_inventory.item_actions == service and service.providers.has(provider), "恢复保留玩家动作服务与注册提供者")
	var current := item if kind == "ground_drag" else _inventory.find_item(item.get_item_id())
	var fresh := _ui.item_actions.create_options(current)
	_check(not fresh.is_empty(), "恢复后的新库存与正常地面动作仍可查询")
	if not fresh.is_empty():
		fresh[0].action.call()
	_check(provider.executions == [current], "新生成的动作凭证可执行")
	print("INVENTORY_RESTORE_INTERACTION kind=%s stale_rejected=%s" % [kind, not _case_failed])

func _case_inventory_replace_data() -> void:
	var previous_data := _inventory.data
	var previous_ammo := _create(ItemTestIds.PROJECT_545_AMMO, 4) as NumberItem
	_check(_inventory.store_item(previous_ammo), "整体替换夹具装入弹药")
	var backpack := _equip_capacity()
	var record := _inventory.data.to_dict()
	var restored := InventoryData.from_dict(record)
	_check(restored != null and restored.to_dict() == record, "整份库存由类型注册表重建")
	var equipment_notifications: Array[int] = []
	var slot_notifications: Array[int] = []
	var replacement_notifications: Array[InventoryData] = []
	var reentrant_results: Array[bool] = []
	_inventory.equipment_changed.connect(func(type: int, _item: Item) -> void: equipment_notifications.append(type))
	_inventory.slot_item_changed.connect(func(type: int, _item: Item) -> void: slot_notifications.append(type))
	_inventory.data_replaced.connect(func(value: InventoryData) -> void:
		replacement_notifications.append(value)
		reentrant_results.append(_inventory.replace_data(previous_data)))
	_check(_inventory.replace_data(restored), "合法整份数据整体提交")
	_check(_inventory.data == restored and _inventory.data != previous_data, "整体替换采用新资源")
	_check(equipment_notifications == range(PlayerInventory.EQUIPMENT_SLOT_NUMBER)
		and slot_notifications == range(PlayerInventory.EQUIPMENT_SLOT_NUMBER), "装备表现及全部卡片各同步通知一次")
	_check(replacement_notifications == [restored] and reentrant_results == [false], "整体替换通知一次并拒绝嵌套恢复")
	_check(_ui.backpack_card.item == restored.equipment_slots[PlayerInventory.EquipmentType.BACKPACK]
		and _ui.backpack_card.item != backpack, "绑定界面的护具卡片立即采用恢复实例")
	var restored_ammo := _inventory.find_item(ItemTestIds.PROJECT_545_AMMO) as NumberItem
	_check(restored_ammo != previous_ammo and _ui.player_slot.item_uis[0].item == restored_ammo,
		"绑定界面的子槽立即采用恢复实例")
	_check(PlayerInventory.get_inventory_owner(previous_ammo) == null
		and PlayerInventory.get_inventory_owner(backpack) == null, "旧资源树完整解除库存归属")
	equipment_notifications.clear()
	slot_notifications.clear()
	previous_ammo.number = 0
	_check(slot_notifications.is_empty() and restored_ammo.number == 4, "旧实例变化不再通知或影响恢复后的库存")
	_check(_inventory.replace_data(restored) and equipment_notifications.is_empty()
		and slot_notifications.is_empty() and replacement_notifications.size() == 1, "同一数据重复绑定不重新通知")
	restored_ammo.number = 0
	_check(slot_notifications == [PlayerInventory.EquipmentType.PLAYER_SLOT]
		and _ui.player_slot.item_uis[0].item == null, "恢复后的实例继续同帧清槽与更新卡片")
	print("INVENTORY_REPLACE slots=9 equipment=9 old_observers_removed=true new_observers_active=true reentrant_rejected=true")

func _case_command_move() -> void:
	var gear := _equip_capacity()
	var first := _create(ItemTestIds.PROJECT_ROPE)
	var second := _create(ItemTestIds.PROJECT_RAG)
	_check(_inventory.put_to_slot(first, [gear]) and _inventory.put_to_slot(second, [gear]), "交换夹具放入同一护具")
	var source := ItemSlotRef.in_gear(gear, 0)
	var target := ItemSlotRef.in_gear(gear, 1)
	var observed: Array[bool] = []
	_inventory.slot_item_changed.connect(func(_type: int, _item: Item) -> void:
		observed.append(gear.slots[0] == second and gear.slots[1] == first))
	_check(_inventory.move(source, target, first), "槽位命令交换两个占用子槽")
	_check(gear.slots[0] == second and gear.slots[1] == first and observed == [true], "观察者只收到交换完成后的一个容器通知")
	var before := _snapshot_inventory()
	_check(not _inventory.move(source, target, first), "来源已换实例时拒绝旧拖放")
	_check(not _inventory.move(target, ItemSlotRef.in_gear(gear, 1), first), "同一位置拒绝重复移动")
	_check(_snapshot_inventory() == before and observed == [true], "失败移动不改引用且不通知")
	_check(_inventory.drop(target, first), "丢弃命令接受准确槽位与实例")
	_check(gear.slots[1] == null and ItemTestWorld.parent(first) == _host \
		and ItemTestWorld.position(first, true).is_equal_approx(_player.global_position), "丢弃完整脱离并采用玩家全局位置")

func _case_command_knife() -> void:
	var gear := _equip_capacity()
	var knife := _create(ItemTestIds.PROJECT_ARMY_KNIFE)
	_check(_inventory.put_to_slot(knife, [gear]), "小刀夹具入子槽")
	var source := ItemSlotRef.in_gear(gear, 0)
	_check(_inventory.equip(source, knife, PlayerInventory.EquipmentType.MELEE_WEAPON), "子槽小刀由装备命令装入近战槽")
	var melee := ItemSlotRef.equipment(_inventory, PlayerInventory.EquipmentType.MELEE_WEAPON)
	_check(melee.get_item() == knife and source.get_item() == null, "装备小刀同时解除旧槽位")
	_check(_inventory.move(melee, source, knife), "近战槽小刀移动回空子槽")
	_check(melee.get_item() == null and source.get_item() == knife and not _ui.melee_weapon_card.has_data, "小刀卸下同步清理装备卡片")
	_check(_inventory.equip(source, knife), "小刀命令默认选择其近战槽")
	var replacement := _create(PROJECT_HATCHET)
	ItemTestWorld.add(_host, replacement)
	_check(_inventory.equip(ItemSlotRef.ground(ItemTestWorld.find(replacement)), replacement), "装备地面近战武器替换小刀")
	_check(melee.get_item() == replacement and _inventory.contains_instance(knife) \
		and not _inventory.equipment_slots.has(knife) and ItemTestWorld.parent(knife) == null, "替换小刀先收回空子槽且没有复制")

func _case_command_ground() -> void:
	var gear := _equip_capacity()
	var item := _create(ItemTestIds.PROJECT_545_AMMO) as NumberItem
	var limit := item.get_resource().stack_limit
	item.number = limit + 3
	ItemTestWorld.add(_host, item)
	var source := ItemSlotRef.ground(ItemTestWorld.find(item))
	var target := ItemSlotRef.in_gear(gear, 0)
	_check(_inventory.move(source, target, item), "地面大堆移动入一个空槽")
	_check((target.get_item() as NumberItem).number == limit and item.number == 3 \
		and source.get_item() == item, "单槽只接收堆叠上限，地面保留同一实例余量")
	var before := _snapshot_inventory()
	_check(not _inventory.move(source, target, item) and _snapshot_inventory() == before and item.number == 3, "地面物品不能交换或合并到占用槽")
	_check(_inventory.move(source, ItemSlotRef.in_gear(gear, 1), item), "地面余量移动到另一个空槽")
	_check(source.get_item() == null and gear.slots[1] == item, "完整拾取解除地面节点引用的可用性")
	var equipment := _create(PROJECT_AK_74)
	ItemTestWorld.add(_host, equipment)
	var weapon_source := ItemSlotRef.ground(ItemTestWorld.find(equipment))
	_check(not _inventory.move(weapon_source, ItemSlotRef.in_gear(gear, 2), equipment), "地面装备不能由拖放直接入子槽")
	_check(_inventory.equip(weapon_source, equipment) and _inventory.equipment_slots[PlayerInventory.EquipmentType.MAIN_WEAPON] == equipment, "地面装备仍可进入装备区")

func _case_command_reject() -> void:
	var gear := _equip_capacity()
	var item := _create(ItemTestIds.PROJECT_ROPE)
	_check(_inventory.put_to_slot(item, [gear]), "非法命令夹具入库")
	var other := load(PLAYER_SCENE).instantiate() as Player
	_host.add_child(other)
	other.status.process_mode = Node.PROCESS_MODE_DISABLED
	var foreign_gear := _create(ItemTestIds.PROJECT_BAG) as Gear
	_check(other.inventory.store_item(foreign_gear), "另一玩家持有目标护具")
	var source := ItemSlotRef.in_gear(gear, 0)
	var before := _snapshot_inventory()
	var notifications: Array[int] = []
	_inventory.slot_item_changed.connect(func(type: int, _item: Item) -> void: notifications.append(type))
	for target in [ItemSlotRef.in_gear(gear, -1), ItemSlotRef.in_gear(gear, gear.slots.size()), \
			ItemSlotRef.in_gear(foreign_gear, 0), ItemSlotRef.equipment(_inventory, PlayerInventory.EquipmentType.MAIN_WEAPON)]:
		_check(not _inventory.move(source, target, item), "拒绝非法或不属于本库存的目标槽")
	_check(not _inventory.move(null, ItemSlotRef.in_gear(gear, 1), item), "拒绝空来源")
	_check(not _inventory.drop(source, _create(ItemTestIds.PROJECT_RAG)), "拒绝同位置的错误预期实例")
	_check(not _inventory.equip(source, item), "拒绝把非装备装入装备槽")
	var built_in := _inventory.equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT]
	_check(not _inventory.drop(ItemSlotRef.equipment(_inventory, PlayerInventory.EquipmentType.PLAYER_SLOT), built_in), "固定自带槽不能丢弃")
	_check(_snapshot_inventory() == before and notifications.is_empty() and foreign_gear.slots[0] == null, "全部非法命令原子拒绝")
	_player.set_input_enabled(false)
	_check(not _inventory.move(source, ItemSlotRef.in_gear(gear, 1), item) \
		and not _inventory.drop(source, item) and not _inventory.equip(source, item), "控制锁拒绝全部槽位命令")
	_check(_snapshot_inventory() == before and notifications.is_empty(), "锁定时不改变库存或发通知")
	_player.set_input_enabled(true)

func _case_command_split(full: bool) -> void:
	if not full:
		_equip_capacity()
	var item := _create(ItemTestIds.PROJECT_545_AMMO, 10) as NumberItem
	_check(_inventory.store_item(item), "拆分夹具入库")
	var observed: Array[bool] = []
	var reentrant: Array[bool] = []
	if full:
		_inventory.item_dropped.connect(func(part: Item, _position: Vector2) -> void:
			observed.append(item.number == 7 and part is NumberItem and part.number == 3)
			reentrant.append(_inventory.split_stack(item, 1)))
	else:
		_inventory.slot_item_changed.connect(func(_type: int, _value: Item) -> void:
			observed.append(item.number == 7 and _inventory.count_item(ItemTestIds.PROJECT_545_AMMO) == 10)
			reentrant.append(_inventory.split_stack(item, 1)))
	_check(_inventory.split_stack(item, 3), "一次命令完成扣减与新堆去向")
	_check(item.number == 7 and observed == [true] and reentrant == [false], "通知只见完整拆分结果且拒绝通知中嵌套拆分")
	var quantities: Array[int] = []
	for gear in _inventory.get_gear_sort_by_durability():
		for stored in gear.slots:
			if stored is NumberItem and stored.resource == item.resource:
				quantities.append(stored.number)
	if full:
		var dropped: NumberItem
		for child in _host.get_children():
			if child is WorldItem and child.instance is NumberItem and child.instance.resource == item.resource:
				dropped = child.instance
		_check(quantities == [7] and dropped != null and dropped.number == 3 \
			and ItemTestWorld.position(dropped, true).is_equal_approx(_player.global_position), "满库存拆分守恒并落到玩家脚下")
	else:
		quantities.sort()
		_check(quantities == [3, 7], "空槽拆分保持两份独立，不与原堆合并")
	print("INVENTORY_SPLIT full=%s atomic_notification=true reentrant_rejected=true source=7 part=3" % full)

func _case_command_split_reject() -> void:
	_equip_capacity()
	var item := _create(ItemTestIds.PROJECT_545_AMMO, 10) as NumberItem
	_check(_inventory.store_item(item), "拆分反例夹具入库")
	var nonstackable := _create(ItemTestIds.PROJECT_WATER_BOTTLE, 3) as NumberItem
	_check(_inventory.store_item(nonstackable), "不可堆叠数量物品夹具入库")
	var before := _snapshot_inventory()
	var notifications: Array[int] = []
	_inventory.slot_item_changed.connect(func(type: int, _value: Item) -> void: notifications.append(type))
	for amount in [-1, 0, item.number, item.number + 1]:
		_check(not _inventory.split_stack(item, amount), "非法拆分数量拒绝")
	var ground := _create(ItemTestIds.PROJECT_545_AMMO, 4) as NumberItem
	ItemTestWorld.add(_host, ground)
	_check(not _inventory.split_stack(ground, 1) and ground.number == 4, "不由库存持有的实例拒绝拆分")
	_check(not _inventory.split_stack(null, 1), "空实例拒绝拆分")
	_check(not _inventory.split_stack(nonstackable, 1) and nonstackable.number == 3, "不可堆叠数量物品拒绝拆分")
	_player.set_input_enabled(false)
	_check(not _inventory.split_stack(item, 3), "控制锁拒绝拆分")
	_check(_snapshot_inventory() == before and notifications.is_empty() and item.number == 10, "拆分反例不扣数量、不建新堆、不通知")
	_player.set_input_enabled(true)
	var other := load(PLAYER_SCENE).instantiate() as Player
	_host.add_child(other)
	other.status.process_mode = Node.PROCESS_MODE_DISABLED
	_check(other.inventory.store_item(ground), "异主拆分夹具入库")
	_check(not _inventory.split_stack(ground, 1) and ground.number == 4, "另一库存持有的堆拒绝拆分")

func _case_dialog_default() -> void:
	var dialog := load("res://gui/dialog/dialog.tscn").instantiate() as Dialog
	_host.add_child(dialog)
	var events := {"confirmed": 0, "canceled": 0}
	dialog.confirmed.connect(func(_value: Variant) -> void: events.confirmed += 1)
	dialog.canceled.connect(func() -> void: events.canceled += 1)
	_check(get_viewport().gui_get_focus_owner() == dialog.get_node("%Button"), "基础对话框默认聚焦确认按钮")
	dialog.button_action()
	dialog.button_action()
	_check(events.confirmed == 1 and not dialog.visible, "确认只提交一次并关闭对话框")
	dialog.visible = true
	_check(get_viewport().gui_get_focus_owner() == dialog.get_node("%Button"), "重开基础对话框恢复默认焦点")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = dialog.get_global_transform().affine_inverse() * (dialog.get_node("%Background").get_global_rect().end + Vector2(20, 20))
	dialog._gui_input(click)
	_check(events.canceled == 1 and not dialog.visible, "基础对话框外部按下只发取消")
	dialog.cancel()
	_check(events.canceled == 1 and events.confirmed == 1, "关闭后再次取消不重复提交")
	dialog.queue_free()

func _case_menu_bounds() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1080, 720)
	_host.add_child(viewport)
	var previous_parent := _ui.get_parent()
	previous_parent.remove_child(_ui)
	viewport.add_child(_ui)
	_ui.visible = true
	var card := _ui.player_slot.item_uis[0]
	var menu: ItemUIMenu = _ui.get(&"item_menu")
	var options: Array[ItemActions.ItemAction] = []
	for index in range(6):
		options.append(ItemActions.ItemAction.new("Option %d" % index, Callable()))
	await _frames(2)
	var previous_position := card.position
	for point in [Vector2(400, 400), Vector2.ZERO, Vector2(1075, 0), Vector2(0, 715), Vector2(1075, 715)]:
		card.global_position = point
		menu.set_active(card, &"Menu", options)
		await _frames(2)
		_check(viewport.get_visible_rect().encloses(menu.get_menu_rect()), "标题和全部选项均钳在视口内：" + str(point))
		_check(menu.option_buttons.size() == 6 and viewport.gui_get_focus_owner() == menu.option_buttons[0],
			"完整菜单保留全部选项并默认聚焦第一项")
		if point == Vector2(400, 400):
			_check(menu.surface.get_global_transform_with_canvas().origin.is_equal_approx(card.get_global_transform_with_canvas().origin), "未触边时菜单锚定卡片")
	viewport.size = Vector2i(800, 600)
	await _frames(2)
	_check(viewport.get_visible_rect().encloses(menu.get_menu_rect()), "视口缩小时仍保留完整菜单")
	menu.close()
	card.position = previous_position
	viewport.remove_child(_ui)
	previous_parent.add_child(_ui)
	viewport.queue_free()

func _case_menu_input() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1080, 720)
	_host.add_child(viewport)
	var previous_parent := _ui.get_parent()
	previous_parent.remove_child(_ui)
	viewport.add_child(_ui)
	_ui.visible = true
	var gear := _equip_capacity()
	var first := _create(ItemTestIds.PROJECT_545_AMMO, 4) as NumberItem
	var second := _create(ItemTestIds.PROJECT_545_AMMO, 6) as NumberItem
	_inventory.put_to_slot(first, [_inventory.equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT] as Gear])
	_inventory.put_to_slot(second, [gear])
	await _frames(2)
	var first_card := _find_slot_card(first)
	var second_card := _find_slot_card(second)
	var menu: ItemUIMenu = _ui.get(&"item_menu")
	_ui.toggle_item_menu(first_card, Vector2.ZERO, &"Ammo", _ui.item_actions.create_options(first))
	await _frames(2)
	_check(menu.visible and menu.surface.get_global_transform_with_canvas().origin.is_equal_approx(first_card.get_global_transform_with_canvas().origin), "右键入口忽略鼠标锚点并使用卡片")
	_ui.toggle_item_menu(first_card, Vector2.ZERO, &"Ammo", _ui.item_actions.create_options(first))
	_check(not menu.visible and menu.active_card == null, "同一卡片再次打开会关闭菜单")
	_ui.toggle_item_menu(first_card, Vector2.ZERO, &"Ammo", _ui.item_actions.create_options(first))
	_ui.toggle_item_menu(second_card, Vector2.ZERO, &"Ammo", _ui.item_actions.create_options(second))
	_check(menu.visible and menu.active_card == second_card, "另一个卡片重新打开对应菜单")
	var cancel_event := InputEventAction.new()
	cancel_event.action = &"ui_cancel"
	cancel_event.pressed = true
	viewport.push_input(cancel_event, true)
	_check(not menu.visible and viewport.is_input_handled(), "取消键关闭菜单并消费事件")
	var first_point := first_card.get_global_transform_with_canvas() * (first_card.size / 2)
	var second_point := second_card.get_global_transform_with_canvas() * (second_card.size / 2)
	_mouse(MOUSE_BUTTON_RIGHT, true, first_point, viewport)
	_mouse(MOUSE_BUTTON_RIGHT, false, first_point, viewport)
	_check(menu.visible and menu.active_card == first_card, "真实右键打开来源卡片菜单")
	_mouse(MOUSE_BUTTON_RIGHT, true, second_point, viewport)
	_mouse(MOUSE_BUTTON_RIGHT, false, second_point, viewport)
	_check(menu.visible and menu.active_card == second_card, "真实右键切换到菜单外的另一张卡片")
	_mouse(MOUSE_BUTTON_RIGHT, true, Vector2(20, 20), viewport)
	_check(not menu.visible and viewport.is_input_handled(), "背景右键关闭菜单并消费事件")
	_mouse(MOUSE_BUTTON_RIGHT, false, Vector2(20, 20), viewport)
	_mouse(MOUSE_BUTTON_LEFT, true, first_point, viewport)
	_check(not menu.visible, "左键按下保持拖放入口")
	_mouse(MOUSE_BUTTON_LEFT, false, first_point, viewport)
	_check(menu.visible and menu.active_card == first_card, "真实左键释放打开物品动作菜单")
	menu.close()
	_mouse(MOUSE_BUTTON_LEFT, false, first_point, viewport)
	_check(not menu.visible, "未按下的释放不会打开菜单")
	_mouse(MOUSE_BUTTON_LEFT, true, first_point, viewport)
	_mouse(MOUSE_BUTTON_LEFT, false, Vector2(20, 20), viewport)
	_check(not menu.visible, "卡片外释放取消点按")
	_mouse(MOUSE_BUTTON_LEFT, true, first_point, viewport)
	_player.locks.set_locked(self, ControlLocks.ALL, true)
	_mouse(MOUSE_BUTTON_LEFT, false, first_point, viewport)
	_check(not menu.visible, "释放时控制锁拒绝打开菜单")
	_player.locks.set_locked(self, ControlLocks.ALL, false)
	var executions := {"count": 0}
	var options: Array[ItemActions.ItemAction] = [ItemActions.ItemAction.new("Inspect", func() -> void: executions.count += 1)]
	menu.set_active(first_card, &"Ammo", options)
	await _frames(2)
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(20, 20), viewport)
	_check(not menu.visible and viewport.is_input_handled() and executions.count == 0, "外部按下关闭并消费，不执行选项")
	_mouse(MOUSE_BUTTON_LEFT, false, Vector2(20, 20), viewport)
	_check(not viewport.gui_is_dragging() and first.number == 4 and second.number == 6, "关闭点击不启动拖动或改变库存")
	menu.set_active(first_card, &"Ammo", options)
	await _frames(2)
	var button := menu.option_buttons[0]
	var point := button.get_global_transform_with_canvas() * (button.size / 2)
	_mouse(MOUSE_BUTTON_LEFT, true, point, viewport)
	_mouse(MOUSE_BUTTON_LEFT, false, point, viewport)
	_check(executions.count == 1 and not menu.visible, "真实选项按钮点击执行一次并关闭")
	viewport.remove_child(_ui)
	previous_parent.add_child(_ui)
	viewport.queue_free()

func _case_container_notifications(type: int) -> void:
	var resource_ids := {
		PlayerInventory.EquipmentType.CLOTHES: ItemTestIds.PROJECT_DOWN_JACKET,
		PlayerInventory.EquipmentType.PANTS: PROJECT_GORKA_PANTS,
		PlayerInventory.EquipmentType.VEST: PROJECT_ASSAULT_VEST,
		PlayerInventory.EquipmentType.BACKPACK: ItemTestIds.PROJECT_BAG,
	}
	if type in resource_ids:
		_check(_inventory.store_item(_create(resource_ids[type])), "通知夹具装备有容量护具")
	var gear := _inventory.equipment_slots[type] as Gear
	var card: GearUI
	match type:
		PlayerInventory.EquipmentType.PLAYER_SLOT: card = _ui.player_slot
		PlayerInventory.EquipmentType.CLOTHES: card = _ui.clothes_card
		PlayerInventory.EquipmentType.PANTS: card = _ui.pants_card
		PlayerInventory.EquipmentType.VEST: card = _ui.vest_card
		PlayerInventory.EquipmentType.BACKPACK: card = _ui.backpack_card
	var changes: Array[int] = []
	_inventory.slot_item_changed.connect(func(changed_type: int, _item: Item) -> void: changes.append(changed_type))
	var item := _create(ItemTestIds.PROJECT_545_AMMO, 4) as NumberItem
	_check(gear.set_slot(0, item), "容器槽方法接受有效序号")
	_check(changes == [type] and card.item_uis[0].item == item and _inventory.contains_instance(item),
		"写入同帧通知对应卡片并更新实例观察")
	changes.clear()
	_check(gear.set_slot(0, item) and not gear.set_slot(-1, item) and not gear.set_slot(gear.slots.size(), item),
		"相同实例幂等，越界序号拒绝")
	_check(changes.is_empty() and card.item_uis[0].item == item, "幂等或越界写入不广播且不改卡片")
	var replacement := _create(ItemTestIds.PROJECT_RAG, 2) as NumberItem
	var slots: Array[Item] = gear.slots.duplicate()
	slots[0] = replacement
	gear.slots = slots
	_check(changes == [type] and card.item_uis[0].item == replacement
		and not _inventory.contains_instance(item) and _inventory.contains_instance(replacement),
		"整体槽数组替换也自动刷新并转移观察")
	changes.clear()
	item.number = 0
	_check(changes.is_empty() and card.item_uis[0].item == replacement, "已移出实例耗尽不再影响库存")
	replacement.number = 0
	_check(changes == [type] and gear.slots[0] == null and card.item_uis[0].item == null,
		"新实例耗尽同帧清空容器和卡片")
	print("INVENTORY_CONTAINER_NOTIFICATIONS type=%s automatic=true unchanged=0" % PlayerInventory.EquipmentType.keys()[type])

func _case_command_container(type: int) -> void:
	var resource_ids := {
		PlayerInventory.EquipmentType.CLOTHES: ItemTestIds.PROJECT_DOWN_JACKET,
		PlayerInventory.EquipmentType.PANTS: PROJECT_GORKA_PANTS,
		PlayerInventory.EquipmentType.VEST: PROJECT_ASSAULT_VEST,
		PlayerInventory.EquipmentType.BACKPACK: ItemTestIds.PROJECT_BAG,
	}
	var backpack := _equip_capacity()
	if type in resource_ids and type != PlayerInventory.EquipmentType.BACKPACK:
		_check(_inventory.store_item(_create(resource_ids[type])), "跨容器命令夹具装备对应护具")
	var target_gear := _inventory.equipment_slots[type] as Gear
	var source_gear := backpack if type == PlayerInventory.EquipmentType.PLAYER_SLOT \
		else _inventory.equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT] as Gear
	var item := _create(ItemTestIds.PROJECT_ROPE)
	_check(_inventory.put_to_slot(item, [source_gear]), "跨容器命令夹具在来源空槽存放物品")
	var source := ItemSlotRef.in_gear(source_gear, 0)
	var target := ItemSlotRef.in_gear(target_gear, 0)
	var notifications: Array[int] = []
	_inventory.slot_item_changed.connect(func(changed_type: int, _value: Item) -> void: notifications.append(changed_type))
	_check(_inventory.move(source, target, item), "每种有容量的穿戴容器均可作为命令目标")
	_check(source.get_item() == null and target.get_item() == item and notifications.size() == 2 \
		and notifications.has(type), "跨容器移动只通知来源和目标且保持一个实例")
	_check(_inventory.move(target, source, item), "每种有容量的穿戴容器均可作为命令来源")
	if type != PlayerInventory.EquipmentType.PLAYER_SLOT:
		target_gear.durability = 0.0
		var before := _snapshot_inventory()
		_check(not _inventory.move(source, target, item) and _snapshot_inventory() == before, "零耐久穿戴护具拒绝接收且不改变来源")

func _case_drag_lifetime() -> void:
	var gear := _equip_capacity()
	var item := _create(ItemTestIds.PROJECT_ROPE)
	_check(_inventory.put_to_slot(item, [gear]), "拖放寿命夹具入库")
	var drag := ItemDragData.new()
	drag.item = item
	drag.source = ItemSlotRef.in_gear(gear, 0)
	drag.context = _ui.item_actions
	_check(drag.is_current(), "数据载荷准确定位现存来源")
	_check(_inventory.move(drag.source, ItemSlotRef.in_gear(gear, 1), item) and not drag.is_current(), "来源槽换实例后旧载荷立即失效")
	drag.source = ItemSlotRef.in_gear(gear, 1)
	_check(drag.is_current(), "新引用不依赖卡片节点或界面子节点序号")
	var replacement := InventoryData.from_dict(_inventory.data.to_dict())
	_check(_inventory.replace_data(replacement) and not drag.is_current(), "整体替换后旧容器仍被引用也不能继续拖放")
	var ground := _create(ItemTestIds.PROJECT_RAG)
	ItemTestWorld.add(_host, ground)
	var node := ItemTestWorld.find(ground)
	drag = ItemDragData.new()
	drag.item = ground
	drag.source = ItemSlotRef.ground(node)
	drag.context = _ui.item_actions
	_check(drag.is_current(), "存活地面引用可作为数据载荷")
	node.free()
	_check(not drag.is_current() and drag.source.get_item() == null, "已释放地面引用安全返回空")
	drag.context = null
	_check(not drag.is_current(), "没有动作上下文的载荷拒绝")

func _case_drag_input(kind: String) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1080, 720)
	_host.add_child(viewport)
	var previous_parent := _ui.get_parent()
	previous_parent.remove_child(_ui)
	viewport.add_child(_ui)
	var gear := _equip_capacity()
	var item: Item
	var target: Control
	var point: Vector2
	match kind:
		"equipment":
			item = _create(PROJECT_AK_74)
			_inventory.put_to_inventory(_create(PROJECT_AK_74))
			_inventory.store_item(item)
			target = _ui.equip_area
		"equipped_area_reject":
			item = _create(PROJECT_AK_74)
			_inventory.put_to_inventory(item)
			target = _ui.equip_area
		"melee", "melee_replace":
			item = _create(ItemTestIds.PROJECT_ARMY_KNIFE)
			if kind == "melee_replace":
				InventoryTestInput.equip(_inventory, _create(ItemTestIds.PROJECT_CLEAVER))
			_inventory.put_to_slot(item, [gear])
			target = _ui.melee_weapon_card if kind == "melee_replace" else _ui.knife_equip_area
		"stored_knife":
			item = _create(ItemTestIds.PROJECT_ARMY_KNIFE)
			InventoryTestInput.equip(_inventory, item)
			target = _ui.backpack_card.item_uis[1]
		"occupied_slot":
			item = _create(ItemTestIds.PROJECT_ROPE)
			InventoryTestInput.place(_inventory, PlayerInventory.EquipmentType.BACKPACK, 0, item)
			InventoryTestInput.place(_inventory, PlayerInventory.EquipmentType.BACKPACK, 1, _create(ItemTestIds.PROJECT_BURLAP_SACK))
			target = _ui.backpack_card.item_uis[1]
		"gear_icon":
			_inventory.put_to_inventory(_create(ItemTestIds.PROJECT_BAG))
			item = _create(ItemTestIds.PROJECT_WOOD_STICKS, 3)
			InventoryTestInput.place(_inventory, PlayerInventory.EquipmentType.PLAYER_SLOT, 0, item)
			target = _ui.backpack_card
		_:
			item = _create(ItemTestIds.PROJECT_RAG)
			InventoryTestInput.place(_inventory, PlayerInventory.EquipmentType.BACKPACK, 0, item)
			target = _ui.equip_area if kind == "equipment_reject" else _ui.backpack_card.item_uis[1]
	_ui.visible = true
	await _frames(2)
	var source: InventoryCard = _ui.melee_weapon_card if kind == "stored_knife" else _find_slot_card(item)
	if kind == "equipped_area_reject":
		source = _ui.main_weapon_card
	_check(source != null and source.slot_ref.get_item() == item, "真实拖动来源明确绑定现存实例")
	if source == null:
		_restore_drag_ui(viewport, previous_parent)
		return
	var start := source.get_global_transform_with_canvas() * (source.size * 0.5)
	if kind == "gear_icon":
		point = target.get_global_transform_with_canvas() * target.get_node("Icon").get_rect().get_center()
	elif kind in ["equipment", "equipment_reject", "equipped_area_reject"]:
		point = target.get_global_transform_with_canvas() * Vector2(8, 4)
	elif kind == "ground":
		point = Vector2(10, 10)
	else:
		point = target.get_global_transform_with_canvas() * (target.size * 0.5)
	var before := _snapshot_inventory()
	_mouse(MOUSE_BUTTON_LEFT, true, start, viewport)
	_drag_motion(viewport, start + Vector2(18, 0), Vector2(18, 0))
	await _frames(1)
	await get_tree().create_timer(0.0, true, false, true).timeout
	var drag: Variant = viewport.gui_get_drag_data()
	_check(drag is ItemDragData and drag.item == item and drag.is_current(), "鼠标按下与移动产生独立数据载荷")
	var highlight: ItemDropHighlight
	for child in target.get_children():
		if child is ItemDropHighlight:
			highlight = child
	if kind != "ground":
		_check(highlight != null and highlight.visible == (kind not in ["equipment_reject", "equipped_area_reject"]), "真实拖动仅高亮可接受目标")
	_drag_motion(viewport, point, point - start)
	await _frames(1)
	await get_tree().create_timer(0.0, true, false, true).timeout
	_mouse(MOUSE_BUTTON_LEFT, false, point, viewport)
	await _frames(2)
	match kind:
		"equipment":
			_check(_inventory.equipment_slots[PlayerInventory.EquipmentType.MAIN_WEAPON] == item, "重叠装饰控件下实际装备区域收到放置")
		"melee", "melee_replace":
			_check(_inventory.equipment_slots[PlayerInventory.EquipmentType.MELEE_WEAPON] == item, "实际近战背景或已占卡片装备小刀")
			if kind == "melee_replace":
				_check(_inventory.find_item(ItemTestIds.PROJECT_CLEAVER) != null, "替换的小刀先收回容器")
		"occupied_slot", "gear_icon":
			var menu: ItemUIMenu = _ui.get(&"item_menu")
			_check(menu.visible and menu.active_card == target and menu.option_buttons.size() == 1, "占用子槽与护具图标真实拖放打开对应合成菜单")
			_check(_snapshot_inventory() == before, "打开合成菜单不改动物品")
		"ground":
			_check(ItemTestWorld.parent(item) == _host and not _inventory.contains_instance(item), "界面空白区域实际放置丢到玩家脚下")
		"equipment_reject", "equipped_area_reject":
			_check(_snapshot_inventory() == before and ItemTestWorld.parent(item) == null, "装备区域拒绝普通物品且不会向丢弃区域穿透")
		_:
			_check(target.slot_ref.get_item() == item and source.slot_ref.get_item() == null, "真实子槽移动与装备刀收回保持实例")
	if kind not in ["occupied_slot", "gear_icon"]:
		_check(not _ui.get(&"item_menu").visible, "拖放释放不会打开点按菜单")
	_check(viewport.gui_get_drag_data() == null and (highlight == null or not highlight.visible), "放置结束清除载荷与目标高亮")
	print("INVENTORY_DRAG_INPUT target=%s source=%s point=%s" % [kind, start, point])
	_restore_drag_ui(viewport, previous_parent)

func _restore_drag_ui(viewport: SubViewport, parent: Node) -> void:
	viewport.remove_child(_ui)
	parent.add_child(_ui)
	viewport.queue_free()

func _drag_motion(viewport: Viewport, point: Vector2, relative: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	event.relative = relative
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	viewport.push_input(event, true)

func _case_inventory_replace_bad_record() -> void:
	var record := _inventory.data.to_dict()
	_check(InventoryData.from_dict({}) == null, "缺少装备槽数组的字典拒绝")
	_check(InventoryData.from_dict({"equipment_slots": []}) == null, "错误装备槽数量的字典拒绝")
	var malformed := record.duplicate(true)
	malformed.equipment_slots[1] = "bad item"
	_check(InventoryData.from_dict(malformed) == null, "非物品字典的槽记录拒绝")
	malformed = record.duplicate(true)
	malformed.equipment_slots[1] = {"id": -1}
	_check(InventoryData.from_dict(malformed) == null, "未知物品记录拒绝")
	_check(_inventory.data.to_dict() == record, "反序列化失败不影响活动库存")

func _case_inventory_replace_reject(reason: String) -> void:
	var previous_data := _inventory.data
	var ammo := _create(ItemTestIds.PROJECT_545_AMMO, 4) as NumberItem
	_check(_inventory.store_item(ammo), "替换反例夹具存放弹药")
	_equip_capacity()
	var original_record := previous_data.to_dict()
	var candidate := InventoryData.from_dict(original_record)
	var other := PlayerInventory.new()
	get_tree().root.add_child(other)
	var pocket := candidate.equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT] as Gear
	var backpack := candidate.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] as Gear
	match reason:
		"missing_pocket": candidate.equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT] = null
		"wrong_slot": candidate.equipment_slots[PlayerInventory.EquipmentType.HELMET] = _create(ItemTestIds.PROJECT_ROPE)
		"duplicate": backpack.slots[0] = pocket.slots[0]
		"foreign":
			var foreign := _create(ItemTestIds.PROJECT_ROPE)
			_check(other.store_item(foreign), "另一库存持有反例物品")
			backpack.slots[0] = foreign
		"cycle": backpack.slots[0] = backpack
		"empty_type":
			var item := Item.new()
			backpack.slots[0] = item
		"container_shape": backpack.slots.resize(backpack.slots.size() + 1)
	var equipment_notifications: Array[int] = []
	var slot_notifications: Array[int] = []
	_inventory.equipment_changed.connect(func(type: int, _item: Item) -> void: equipment_notifications.append(type))
	_inventory.slot_item_changed.connect(func(type: int, _item: Item) -> void: slot_notifications.append(type))
	_check(not _inventory.replace_data(candidate), "错误数据在整体提交前拒绝：" + reason)
	_check(_inventory.data == previous_data and previous_data.to_dict() == original_record
		and _ui.player_slot.item_uis[0].item == ammo, "恢复失败保留原数据、数量、卡片与归属")
	_check(equipment_notifications.is_empty() and slot_notifications.is_empty(), "失败恢复不发任何装备或槽位通知")
	ammo.number = 0
	_check(slot_notifications == [PlayerInventory.EquipmentType.PLAYER_SLOT]
		and _ui.player_slot.item_uis[0].item == null, "失败恢复保留旧树的变化观察")
	if reason == "cycle":
		backpack.slots[0] = null
	other.free()

func _case_resource_changed_slots() -> void:
	var changes: Array[int] = []
	_inventory.slot_item_changed.connect(func(type: int, _item: Item) -> void: changes.append(type))
	var ammo := _create(ItemTestIds.PROJECT_545_AMMO, 4) as NumberItem
	_check(_inventory.store_item(ammo), "单槽变化夹具入库")
	_check(changes == [PlayerInventory.EquipmentType.PLAYER_SLOT], "只通知变化的自带槽")
	changes.clear()
	_inventory.store_item(ammo)
	_check(changes.is_empty(), "无变化刷新不通知任何槽")
	ammo.number = 2
	_check(_ui.player_slot.item_uis[0].number_or_durability.text == "2", "卡片通过实例 changed 更新数量")
	_check(changes.is_empty(), "数量变更不重绘其它装备槽")
	var water := _create(ItemTestIds.PROJECT_WATER_BOTTLE) as NumberItem
	ItemTestWorld.add(_host, water)
	await _frames()
	water.water_remaining = 42
	var area := ItemTestWorld.world(water).get_node("InteractionArea") as Area2D
	_check(_ui.pick_pile_ui_dict[area].number_or_durability.text == "42%", "地面卡片直接监听实例变化")
	print("ITEM_RESOURCE_SIGNALS changed_slots=1 unchanged_slots=0 card_number=2 ground_water=42")

func _case_resource_behavior_fields() -> void:
	var type := ItemTestCatalog.table(&"number")[ItemTestIds.PROJECT_ROPE].duplicate() as NumberItemResource
	type.portions = PortionData.new()
	type.portions.water_per_use = 10.0
	type.bandage_seconds = 7.0
	type.ammo = AmmoData.new()
	var instance := type.create_instance() as NumberItem
	_check(instance != null and instance.is_water_container(), "水容器行为只由资源字段决定")
	instance.drink_water()
	_check(instance.water_remaining == 90.0, "每口水量读取类型字段")
	_player.status.is_bleeding = true
	_check(_ui.item_actions.create_options(instance).any(func(option: ItemActions.ItemAction) -> bool:
		return option.name == &"Bandage"), "止血动作只由资源字段决定")
	_check(ItemTestCatalog.table(&"number")[ItemTestIds.PROJECT_ROPE].portions == null,
		"实例和测试类型变化不修改共享正式类型")

func _case_resource_recipe_identity() -> void:
	var rope := _create(ItemTestIds.PROJECT_ROPE)
	var sack := _create(ItemTestIds.PROJECT_BURLAP_SACK)
	_check(_ui.item_actions.get_recipes(rope, sack).size() == 1, "正式原料资源匹配配方")
	var other_type := rope.resource.duplicate() as ItemResource
	var other := other_type.create_instance() as Item
	_check(_ui.item_actions.get_recipes(other, sack).is_empty(), "相同稳定编号不能替代配方的类型资源引用")

func _case_resource_immediate_depletion() -> void:
	var gear := _equip_capacity()
	var ammo := _create(ItemTestIds.PROJECT_545_AMMO, 4) as NumberItem
	var weapon := _create(PROJECT_AK_74) as RangedWeapon
	_check(_inventory.put_to_slot(ammo, [gear]) and _inventory.store_item(weapon), "耗尽夹具弹药存入指定护具槽")
	var changes: Array[int] = []
	_inventory.slot_item_changed.connect(func(type: int, _item: Item) -> void: changes.append(type))
	_check(weapon.reload(ammo) == 4, "装弹使用全部库存弹药")
	_check(not gear.slots.has(ammo) and _inventory.find_item(ItemTestIds.PROJECT_545_AMMO) == null,
		"装弹令数量归零时同帧清理库存槽，无需显式刷新")
	_check(changes == [PlayerInventory.get_equipment_type(gear)], "耗尽只通知来源护具槽一次")
	var nested := _create(ItemTestIds.PROJECT_BAG) as Gear
	var child := _create(ItemTestIds.PROJECT_ROPE) as NumberItem
	nested.set_slot(0, child)
	_check(_inventory.put_to_slot(nested, [gear]), "嵌套容器进入库存")
	child.number = 0
	_check(nested.slots[0] == null and PlayerInventory.get_inventory_owner(child) == null, "嵌套内容归零同帧移除")
	var loaded := weapon.round
	loaded.number = 0
	_check(weapon.round == null, "直接扣空弹仓也同帧解除引用")
	nested.consumed = true
	_check(not gear.slots.has(nested), "整件消耗标记同帧移除")
	var saved := JSON.stringify(_inventory.data.to_dict())
	_check(not "consumed" in saved, "运行时消耗标志不进入存档字典")
	_check(not nested.get_property_list().any(func(property: Dictionary) -> bool:
		return property.name == "consumed" and property.usage & PROPERTY_USAGE_STORAGE),
		"消耗标志没有存储属性标记，保存器省略默认值也不能掩盖错误导出")
	print("ITEM_LIFECYCLE_DEPLETION slot_immediate=true nested_immediate=true round_immediate=true consumed_saved=false")

func _case_resource_taken_binding() -> void:
	var rope := _create(ItemTestIds.PROJECT_ROPE)
	var first := WorldItem.create(rope)
	var second := WorldItem.create(rope)
	_host.add_child(first)
	_host.add_child(second)
	_check(_inventory.store_item(rope), "同实例进入库存")
	await _frames()
	_check(not is_instance_valid(first) and not is_instance_valid(second), "每个地面节点监听自身实例的 taken 并实际释放")
	_inventory.drop_to_world(rope)
	var dropped := ItemTestWorld.find(rope)
	_check(dropped != null, "掉落不会发 taken，保留新地面节点")
	var other := _create(ItemTestIds.PROJECT_BANDAGE)
	var rebound := WorldItem.create(rope)
	_host.add_child(rebound)
	rebound.instance = other
	_check(_inventory.store_item(rope), "再次拾取原实例")
	await _frames()
	_check(not is_instance_valid(dropped) and is_instance_valid(rebound), "重绑节点断开旧实例 taken")
	other.taken.emit()
	await _frames()
	_check(not is_instance_valid(rebound), "重绑节点监听新实例并实际释放")
	print("ITEM_LIFECYCLE_TAKEN nodes_freed=true drop_preserved=true rebind=true")
