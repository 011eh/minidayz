extends Node

const Support = preload("res://dev_res/verify/verify_support.gd")
const PLAYER_SCENE := "res://character/player/player.tscn"
const INVENTORY_SCENE := "res://gui/inventory_ui.tscn"
const STATUS_UI_SCENE := "res://gui/status/status_ui.tscn"
const BUILDING_SCENE := "res://environment/building/village_yellow.tscn"
const HELI_CRASH_SCENE := "res://environment/objects/heli_crash.tscn"
const PROJECT_AK_74 := 167
const EXPECTED_DECAY := [0.15, 0.22, 0.28]
const EXPECTED_REGEN := [0.4, 0.35, 0.3]
const CONSUME_START_TIME_LEFT := 0.1
const EXPECTED_CONSUMPTION := {
	"energy_drink": [2.0, Vector4(0, 0, 20, 0)],
	"kvas": [2.0, Vector4(0, 0, 50, 0)],
	"nota_cola": [2.0, Vector4(0, 0, 30, 0)],
	"nuko_cola": [2.0, Vector4(0, 0, 0, 0)],
	"pipsi": [2.0, Vector4(0, 0, 30, 0)],
	"spite": [2.0, Vector4(0, 0, 30, 0)],
	"whiskey": [2.0, Vector4(0, 0, 20, 40)],
	"canned_bean": [2.0, Vector4(0, 30, 5, 0)],
	"canned_tuna": [2.0, Vector4(0, 20, 0, 0)],
	"rice": [2.0, Vector4(0, 65, 0, 0)],
	"tactical_bacon": [2.0, Vector4(0, 35, 0, 0)],
	"apple": [2.0, Vector4(0, 15, 5, 0)],
	"banana": [2.0, Vector4(0, 15, 5, 0)],
	"orange": [2.0, Vector4(0, 15, 15, 0)],
	"bell_pepper": [2.0, Vector4(0, 20, 5, 0)],
	"zucchini": [2.0, Vector4(0, 20, 20, 0)],
	"tomato": [2.0, Vector4(0, 15, 5, 0)],
	"bilberry": [2.0, Vector4(0, 10, 20, 0)],
	"cranberry": [2.0, Vector4(0, 15, 15, 0)],
	"cloudberry": [2.0, Vector4(0, 10, 10, 0)],
	"rabbit_meat": [3.0, Vector4(0, 25, 10, 0)],
	"cooked_rabbit_meat": [3.0, Vector4(30, 35, 10, 0)],
	"raw_steak": [3.0, Vector4(0, 25, 10, 0)],
	"cooked_steak": [3.0, Vector4(15, 50, 10, 0)],
	"mre_ration_1": [3.0, Vector4(0, 40, 40, 0)],
	"saline_bag": [6.0, Vector4(25, 0, 0, 0)],
	"blood_bag": [6.0, Vector4(50, 0, 0, 0)],
	"water_bottle": [2.0, Vector4(0, 0, 12.5, 0)],
	"canteen": [2.0, Vector4(0, 0, 25, 0)],
	"heat_pack": [3.0, Vector4(0, 0, 0, 25)],
}

var _log: Support.EngineLog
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

func run(args: Dictionary, engine_log: Support.EngineLog) -> Dictionary:
	_log = engine_log
	_register_cases()
	var saved_config := [GameConfig.difficulty, GameConfig.game_mode, GameConfig.map_seed, GameConfig.level]
	var selected := 0
	for entry in _cases:
		if args.has("--case") and not args["--case"] in entry.name:
			continue
		selected += 1
		_case_count += 1
		_case_name = entry.name
		_case_failed = false
		_created.clear()
		_host = Node2D.new()
		_host.name = "CoreFixture"
		_host.add_to_group(&"entities_root")
		_host.add_to_group(&"game_world")
		get_tree().root.add_child(_host)
		if not entry.world:
			_player = _add_player()
			_inventory = _player.inventory
			_ui = _add_inventory_ui(_player)
		await entry.callback.call()
		_release_inputs()
		_host.queue_free()
		await _frames(2)
		ItemTestWorld.clear_created(_created)
		_take_engine_errors()
		if _case_failed:
			_failed += 1
		print("CASE=%s RESULT=%s" % [_case_name, "FAIL" if _case_failed else "PASS"])
	GameConfig.difficulty = saved_config[0]
	GameConfig.game_mode = saved_config[1]
	GameConfig.map_seed = saved_config[2]
	GameConfig.level = saved_config[3]
	if selected == 0:
		_failed += 1
		print("FAIL 没有匹配的核心用例")
	return {"cases": _case_count, "failed": _failed}

func _register_cases() -> void:
	for difficulty in range(EXPECTED_DECAY.size()):
		_add_case("core/status_difficulty_%d" % difficulty, _case_difficulty.bind(difficulty))
	_add_case("core/status_vitamins_and_action_cancellation", _case_vitamins_and_action_cancellation)
	for healthy in [false, true]:
		_add_case("core/status_timing_lifecycle_vitamin_expiry_%s" % ("healthy" if healthy else "unhealthy"), _case_vitamin_timer_phase.bind(healthy))
	_add_case("core/status_timing_lifecycle_status_unentered_component_is_freed", _case_unentered_status)
	_add_case("core/status_timing_lifecycle_status_unentered_player_is_freed", _case_unentered_player)
	_add_case("core/status_instances_and_ui_rebind", _case_status_ui)
	_add_case("core/inventory_open_signals_and_rebinding", _case_open_signals)
	_add_case("core/interface_signal_binding_ownership", _case_signal_bindings)
	_add_case("core/damage_sources_and_invalid_amounts", _case_damage)
	_add_case("core/death_once_and_input_stops", _case_death)
	for project_item_id in [ItemTestIds.PROJECT_WATER_BOTTLE, ItemTestIds.PROJECT_BLOOD_BAG, ItemTestIds.PROJECT_SALINE_BAG]:
		_add_case("core/consume_wait_" + _describe(project_item_id), _case_consume_wait.bind(project_item_id))
	for project_item_id in [ItemTestIds.PROJECT_WATER_BOTTLE, ItemTestIds.PROJECT_CANTEEN, ItemTestIds.PROJECT_BLOOD_BAG, ItemTestIds.PROJECT_SALINE_BAG]:
		_add_case("core/consume_timer_phase_" + _describe(project_item_id), _case_consume_timer_phase.bind(project_item_id))
	_add_case("core/consume_pending_cannot_revive", _case_pending_death)
	_add_case("core/two_ui_split_actions_execute_locally", _case_two_ui_split)
	_add_case("core/old_eject_action_keeps_inventory_context", _case_old_eject)
	_add_case("core/inventory_rejects_cross_owner_and_self_container", _case_ownership)
	_add_case("core/inventory_drop_then_handoff_survives_sender", _case_handoff)
	for project_item_id in [ItemTestIds.PROJECT_ARMY_KNIFE, ItemTestIds.PROJECT_CLEAVER, ItemTestIds.PROJECT_HUNTING_KNIFE]:
		_add_case("core/craft_selected_stack_" + _describe(project_item_id), _case_arrows.bind(project_item_id))
	_add_case("core/craft_bag_requires_equipped_input", _case_bag_upgrade)
	_add_case("core/freed_combat_lock_source_is_pruned", _case_freed_lock)
	_add_case("core/building_walk_enter_exit_and_door", _case_building)
	_add_case("core/building_spawn_inside_without_rectangle_fallback", _case_spawn_inside)
	_add_case("core/environment_physics_layers", _case_layers)
	for map_seed in [1, 2, 3]:
		_add_case("core/world_spawn_seed_%d" % map_seed, _case_world_spawn.bind(map_seed, 1 if map_seed == 3 else 0), true)
	for level in [2, 3]:
		_add_case("core/world_interaction_spawn_world_spawn_level_%d" % level, _case_world_spawn.bind(1, level), true)
	_add_case("core/world_interaction_spawn_first_island_spawn_varies", _case_first_island_spawn_varies, true)
	_add_case("core/world_move_pickup_and_inventory_input", _case_world_pickup, true)
	for resource_name in EXPECTED_CONSUMPTION:
		_add_case("core/gameplay_contract_consumption_consume_" + resource_name, _case_contract_consume.bind(resource_name))
	for project_item_id in [ItemTestIds.PROJECT_WATER_BOTTLE, ItemTestIds.PROJECT_CANTEEN]:
		_add_case("core/gameplay_contract_consumption_partial_water_" + _describe(project_item_id), _case_contract_partial_water.bind(project_item_id))
	for resource_name in ["mre_ration_1", "mre_ration_2"]:
		_add_case("core/gameplay_contract_consumption_portions_" + resource_name, _case_contract_portions.bind(resource_name))
	for condition in ["hunger", "thirst", "both", "neutral_zero_temperature", "bleeding", "infection_below_recovery_threshold"]:
		_add_case("core/gameplay_contract_status_status_" + condition, _case_contract_status.bind(condition))
	for lock_kind in ["consume", "death", "interaction"]:
		_add_case("core/gameplay_contract_permissions_inventory_lock_" + lock_kind, _case_contract_lock.bind(lock_kind))
	_add_case("core/gameplay_contract_permissions_active_drag_is_cancelled", _case_contract_drag_cancel)
	for same_player in [false, true]:
		_add_case("core/gameplay_contract_card_sources_cross_card_same_player_%s" % same_player, _case_contract_cross_card.bind(same_player))
	for extract_child in [false, true]:
		_add_case("core/gameplay_contract_ownership_nested_extract_%s" % extract_child, _case_contract_nested.bind(extract_child))
	_add_case("core/gameplay_contract_ownership_invalid_container_tree_is_atomic", _case_contract_invalid_tree)
	_add_case("core/gameplay_contract_ownership_loaded_ammo_membership_and_detach", _case_contract_loaded_ammo)
	_add_case("core/gameplay_contract_ownership_builtin_slot_detach", _case_contract_builtin_slot)
	for project_item_id in [ItemTestIds.PROJECT_ARMY_KNIFE, ItemTestIds.PROJECT_CLEAVER, ItemTestIds.PROJECT_HUNTING_KNIFE]:
		for durability in [0.0, 37.0, 1.0, 12.0]:
			for location in ["stored", "ground", "equipped"]:
				_add_case("core/gameplay_contract_craft_tools_knife_%s_wear_%s_location_%s" % [_describe(project_item_id), durability, location],
					_case_contract_knife.bind(project_item_id, durability, location))
		_add_case("core/world_interaction_craft_saved_knife_action_" + _describe(project_item_id), _case_saved_knife_location.bind(project_item_id))
	_add_case("core/gameplay_contract_observers_observer_replacement", _case_contract_observer)
	_add_case("core/gameplay_contract_building_visibility_roof_floor_and_door_branches", _case_contract_opacity)
	_add_case("core/gameplay_contract_observers_two_worlds_and_bind_player", _case_contract_world_binding, true)
	_add_case("core/gameplay_contract_observers_debug_world_observer", _case_contract_debug_world, true)
	_add_case("core/spatial_bounds_player_body_bounds", _case_spatial_player_body_bounds)
	_add_case("core/spatial_bounds_roof_origin_edges", _case_spatial_roof_origin_edges)
	_add_case("core/spatial_bounds_fader_origin_edges", _case_spatial_fader_origin_edges)
	_add_case("core/gameplay_contract_world_reentry_world_reentry_preserves_state", _case_contract_world_reentry, true)
	_add_case("core/gameplay_contract_unbinding_freed_status", _case_contract_unbind)
	_add_case("core/world_interaction_fader_fader_observer_lifecycle", _case_fader_observer)
	_add_case("core/world_interaction_fader_world_fader_binding", _case_world_fader_binding, true)
	_add_case("core/world_interaction_binding_world_rejects_foreign_player", _case_world_rejects_player, true)
	_add_case("core/world_interaction_binding_world_child_scene_binding", _case_world_child_scene_binding, true)

func _add_case(case_name: String, callback: Callable, world: bool = false) -> void:
	_cases.append({"name": case_name, "callback": callback, "world": world})

func _add_player(at_position := Vector2.ZERO) -> Player:
	var player := load(PLAYER_SCENE).instantiate() as Player
	player.position = at_position
	_host.add_child(player)
	player.set_physics_process(false)
	player.status.process_mode = Node.PROCESS_MODE_DISABLED
	player.get_node("Camera2D").enabled = false
	return player

func _add_inventory_ui(player: Player) -> InventoryUI:
	var canvas := CanvasLayer.new()
	_host.add_child(canvas)
	var ui := load(INVENTORY_SCENE).instantiate() as InventoryUI
	ui.visible = false
	canvas.add_child(ui)
	InventoryTestInput.bind_open_lock(ui)
	ui.setup(player)
	return ui

func _case_open_signals() -> void:
	var states: Array[bool] = []
	_ui.opened_changed.connect(func(value: bool) -> void: states.append(value))
	var canvas := _ui.get_parent() as CanvasLayer
	_ui.show()
	_ui.show()
	_check(states == [true] and _ui.is_open and not _player.state_machine.combat_input_enabled,
		"打开只通知一次，组装方收到信号后锁定战斗")
	canvas.hide()
	_check(states == [true, false] and not _ui.is_open and _player.state_machine.combat_input_enabled,
		"祖先隐藏同步关闭信号")
	canvas.show()
	var other := _add_player()
	_ui.setup(other)
	_check(states == [true, false, true, false, true] and _player.state_machine.combat_input_enabled \
		and not other.state_machine.combat_input_enabled, "可见界面换人先释放旧绑定再通知新绑定")
	_ui.setup(other)
	_check(states.size() == 5, "重复绑定不重复广播开关")
	_ui.setup(null)
	_check(not _ui.is_open and states.back() == false and other.state_machine.combat_input_enabled,
		"空绑定关闭并释放原玩家")
	_ui.setup(_player)
	canvas.remove_child(_ui)
	_check(not _ui.is_open and _player.state_machine.combat_input_enabled, "离树发关闭信号")
	canvas.add_child(_ui)
	await _frames(2)
	_check(_ui.is_open and states.back() == true and not _player.state_machine.combat_input_enabled,
		"可见界面重入重新通知组装方")
	_ui.hide()
	_check(not _ui.is_open and _player.state_machine.combat_input_enabled, "隐藏释放本界面锁")

func _case_signal_bindings() -> void:
	var source := _add_player()
	var counts := [0, 0]
	var external := func() -> void: counts[0] += 1
	var owned := func() -> void: counts[1] += 1
	source.control_permission_changed.connect(external)
	var bindings := SignalBindings.new()
	bindings.bind(source.control_permission_changed, external)
	bindings.bind(source.control_permission_changed, owned)
	bindings.bind(source.control_permission_changed, owned)
	source.control_permission_changed.emit()
	_check(counts == [1, 1], "重复绑定只执行一次")
	bindings.clear()
	bindings.clear()
	source.control_permission_changed.emit()
	_check(counts == [2, 1], "清理仅解绑工具自己建立的连接")
	bindings.bind(source.control_permission_changed, owned)
	source.free()
	bindings.clear()
	_check(counts == [2, 1], "源节点实际释放后安全清理")

func _create(project_item_id: int, quantity: int = 1) -> Item:
	var item := ItemCreator.create_item_from_id(project_item_id) as Item
	_check(item != null, "无法创建 " + _describe(project_item_id))
	if item != null:
		_created.append(item)
		if item is NumberItem:
			item.number = quantity
	return item

func _option(ui: InventoryUI, item: Item, option_name: StringName) -> ItemActions.ItemAction:
	for option in ui.item_actions.create_options(item):
		if option.name == option_name:
			return option
	_check(false, "缺少动作 %s：%s" % [option_name, item.get_item_name()])
	return null

func _quiet_status(status: PlayerStatus) -> void:
	status.hunger_decrease_rate = 0.0
	status.thirst_decrease_rate = 0.0
	status.hunger = 40.0
	status.thirst = 40.0

func _frames(count: int = 3) -> void:
	for frame in range(count):
		await get_tree().physics_frame
		await get_tree().create_timer(0.0, true, true, true).timeout

func _action(action: StringName, pressed := true) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	return event

func _walk(player: Player, action: StringName, frames: int) -> void:
	player.set_physics_process(true)
	Input.action_press(action)
	await _frames(frames)
	Input.action_release(action)
	player.set_physics_process(false)
	player.velocity = Vector2.ZERO

func _release_inputs() -> void:
	for action in [&"attack", &"aim", &"interact", &"toggle_inventory", &"move_left", &"move_right", &"move_up", &"move_down"]:
		Input.action_release(action)

func _check(condition: bool, message: String) -> void:
	if not condition:
		_case_failed = true
		print("FAIL case=%s %s" % [_case_name, message])

func _near(actual: float, expected: float, message: String) -> void:
	_check(absf(actual - expected) < 0.0001, "%s actual=%.6f expected=%.6f" % [message, actual, expected])

func _take_engine_errors() -> void:
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING:
			_check(false, "ENGINE %s:%d %s" % [event.source, event.line, event.message])

func _describe(project_item_id: int) -> String:
	var resource := ItemCreator.get_resource(project_item_id)
	return "本项目物品 id %d（%s）" % [project_item_id, resource.item_name]

func _case_difficulty(difficulty: int) -> void:
	GameConfig.difficulty = difficulty
	var status := _player.status
	status.health = 50.0
	status.hunger = 90.0
	status.thirst = 80.0
	status.tick()
	_near(status.hunger, 90.0 - EXPECTED_DECAY[difficulty], "饥饿按每秒速率衰减")
	_near(status.thirst, 80.0 - EXPECTED_DECAY[difficulty], "口渴按每秒速率衰减")
	_near(status.health, 50.0 + EXPECTED_REGEN[difficulty], "自然回血按每秒速率增长")
	status.tick(4.0)
	_near(status.hunger, 90.0 - 5.0 * EXPECTED_DECAY[difficulty], "5 秒步进保持衰减折算")
	_near(status.health, 50.0 + 5.0 * EXPECTED_REGEN[difficulty], "5 秒步进保持回血折算")
	var before := status.hunger
	for invalid_delta in [0.0, -1.0, INF, NAN]:
		status.tick(invalid_delta)
	_near(status.hunger, before, "非法步长不修改状态")
	_check(status.is_physics_processing() and status.get_children().filter(func(child: Node) -> bool: return child is Timer).is_empty(),
		"状态由组件唯一的物理帧时钟驱动，没有独立 Timer")
	print("DIFFICULTY=%d decay_per_second=%.2f regen_per_second=%.2f" % [difficulty, EXPECTED_DECAY[difficulty], EXPECTED_REGEN[difficulty]])

func _case_vitamins_and_action_cancellation() -> void:
	GameConfig.difficulty = GameConfig.Difficulty.REGULAR
	var status := _player.status
	status.health = 20.0
	status.hunger = 90.0
	status.thirst = 90.0
	status.start_vitamins(2.0)
	status.tick(0.5)
	_near(status.health, 20.35, "维生素在健康时加倍自然恢复")
	status.tick(2.5)
	_near(status.health, 21.75, "两秒维生素与剩余一秒自然恢复不重复")
	_check(not status.vitamins_active, "持续期结束清除维生素状态")
	GameConfig.difficulty = GameConfig.Difficulty.NOVICE
	_near(status.health_restore_rate, 0.4, "切换难度立即更新自然速率")
	var calls := {"complete": 0, "cancel": 0}
	_check(status.begin_action(2.0, func() -> void: calls.complete += 1, func() -> void: calls.cancel += 1), "通用动作可开始")
	status.tick(0.5)
	status.cancel_action()
	status.tick(4.0)
	_check(calls.cancel == 1 and calls.complete == 0 and status.can_use_item(), "取消只通知一次且旧完成回调不运行")


func _case_vitamin_timer_phase(healthy: bool) -> void:
	var status := _player.status
	_quiet_status(status)
	status.health = 10.0
	status.hunger_decrease_rate = 0.22
	status._natural_restore_rate = 0.35
	if healthy:
		status.hunger = 90.0
		status.thirst = 90.0
	status.process_mode = Node.PROCESS_MODE_INHERIT
	for frame in range(Engine.physics_ticks_per_second + 2):
		if status.status_update_remaining <= CONSUME_START_TIME_LEFT:
			break
		await _frames(1)
	_check(status.status_update_remaining <= CONSUME_START_TIME_LEFT, "有限帧内进入维生素启动周期相位；状态时钟可能停止")
	if _case_failed:
		return
	var remaining := status.status_update_remaining
	var initial_health := status.health
	var initial_hunger := status.hunger
	var start := status.clock_time
	var updates: Array[float] = []
	status.settled.connect(func() -> void: updates.append(status.clock_time))
	var completion := {"time": -1.0}
	status.vitamins_state_changed.connect(func(active: bool) -> void:
		if not active: completion.time = status.clock_time)
	status.start_vitamins(2.0)
	_near(status.status_update_remaining, remaining, "开始维生素不重启周期")
	var ui := load(STATUS_UI_SCENE).instantiate() as StatusUI
	_host.add_child(ui)
	ui.setup(status)
	var icon := ui.get_node("HealthPanel/RestoreIcon") as TextureRect
	for frame in range(Engine.physics_ticks_per_second * 2 + 2):
		if status.clock_time - start >= 2.0 - 0.000001:
			break
		_check(status.vitamins_active and icon.visible == healthy, "完整期限前保留维生素与健康门控图标")
		if healthy: _check(icon.texture == ui.FAST_RESTORE_ICON, "健康维生素图标")
		await _frames(1)
	_check(not status.vitamins_active and completion.time >= start, "有限帧内维生素期限结束并发送到期信号；状态时钟可能停止")
	if _case_failed:
		return
	_near(completion.time - start, 2.0, "维生素按完整时钟期限到期")
	_check(updates.size() == 2, "维生素到期不插入第三次结算")
	if updates.size() != 2:
		return
	_near(updates[0] - start, remaining, "原周期没有被推迟")
	_near(status.health, initial_health + (0.35 * (2.0 + 1.0 + remaining) if healthy else 0.0), "到期不提前结算最后分数贡献")
	for frame in range(Engine.physics_ticks_per_second + 2):
		if updates.size() >= 3:
			break
		await _frames(1)
	_check(updates.size() == 3, "有限帧内发生第三次状态结算；结算信号可能丢失")
	if _case_failed:
		return
	_near(status.health, initial_health + (0.35 * (3.0 + 2.0) if healthy else 0.0), "下一周期结算保存的分数贡献且不重复")
	_near(status.hunger, initial_hunger - 0.22 * 3.0, "维生素不改变周期饥饿衰减")
	_check(icon.visible == healthy, "到期恢复自然图标或隐藏")
	if healthy:
		_check(icon.texture == ui.NORMAL_RESTORE_ICON, "维生素到期切回自然恢复纹理")


func _case_unentered_status() -> void:
	var status := PlayerStatus.new()
	_check(status.damage_receiver == null and status.get_child_count() == 0, "独立状态不懒创建受击节点")
	var weak: WeakRef = weakref(status.action_runner)
	status.free()
	_check(not is_instance_valid(status) and weak.get_ref() == null, "未入树状态与限时组件实际释放")


func _case_unentered_player() -> void:
	var player := load(PLAYER_SCENE).instantiate() as Player
	var status := player.get_node("Status") as PlayerStatus
	var receiver := player.get_node("DamageReceiver") as PlayerDamageReceiver
	_check(status.get_parent() == player and receiver.get_parent() == player, "未入树玩家持有状态与受击组件")
	player.free()
	_check(not is_instance_valid(status) and not is_instance_valid(receiver), "未入树玩家释放时状态与受击组件同时实际释放")
	print("UNENTERED_PLAYER status_survives_owner_free=%s" % is_instance_valid(status))

func _case_status_ui() -> void:
	var other := _add_player(Vector2(300, 300))
	var status := _player.status
	status.health = 35.0
	status.hunger = 65.0
	status.thirst = 75.0
	status.temperature = 85.0
	other.status.health = 72.0
	other.status.hunger = 45.0
	other.status.thirst = 55.0
	other.status.temperature = 95.0
	var ui := load(STATUS_UI_SCENE).instantiate() as StatusUI
	_ui.get_parent().add_child(ui)
	ui.setup(status)
	ui.setup(status)
	var thirst_panel := ui.get_node("ThirstPanel") as StatusPanel
	thirst_panel.set_value(0.000001)
	_check(thirst_panel.get_node("AlertIcon").visible, "近零状态条显示警示")
	thirst_panel.set_value(0.1)
	_check(not thirst_panel.get_node("AlertIcon").visible, "非零状态条关闭警示")
	ui.update_status_ui()
	_near(ui.get_node("HealthPanel/Bar").value, 35.0, "初次绑定刷新生命")
	_near(ui.get_node("ThirstPanel/Bar").value, 75.0, "初次绑定刷新口渴")
	_near(ui.get_node("HungerPanel/Bar").value, 65.0, "初次绑定刷新饥饿")
	_near(ui.get_node("TemperaturePanel/Bar").value, 85.0, "初次绑定刷新体温")
	status.take_damage(DamageInfo.new(5.0))
	_near(other.status.health, 72.0, "两个玩家状态互不共享")
	other.status.hunger = 90
	other.status.start_vitamins(10.0)
	ui.setup(other.status)
	_near(ui.get_node("HealthPanel/Bar").value, 72.0, "重绑立即刷新新实例初值")
	_check(ui.get_node("HealthPanel/RestoreIcon").texture == ui.FAST_RESTORE_ICON,
		"重绑初始显示正在生效的快速回血图标")
	status.health = 5.0
	status.status_changed.emit()
	status.is_bleeding = true
	status.is_sick = true
	_near(ui.get_node("HealthPanel/Bar").value, 72.0, "旧实例信号不得修改重绑界面")
	_check(not ui.get_node("HealthPanel/BleedingIcon").visible and not ui.get_node("HealthPanel/SickIcon").visible,
		"旧实例异常状态不泄漏到新界面")
	ui.setup(null)
	other.status.status_changed.emit()
	_check(ui.status == null and not ui.get_node("HealthPanel/RestoreIcon").visible, "显式解除状态绑定")

func _case_damage() -> void:
	var status := _player.status
	status.health = 100.0
	var jittered := [DamageInfo.Source.BULLET, DamageInfo.Source.MELEE, DamageInfo.Source.ZOMBIE]
	for source in DamageInfo.Source.values():
		var info := DamageInfo.new(7.0, source, _player, true)
		_check(info.attacker == _player and info.is_crit and info.source == source, "伤害契约保留来源、攻击者和暴击字段")
		var before := status.health
		_player.take_damage(info)
		var lost := before - status.health
		if source in jittered:
			_check(lost >= 6.0 and lost <= 8.0, "来源 %d 扣血在 7±1 之内：%.1f" % [source, lost])
		else:
			_near(lost, 7.0, "来源 %d 只扣指定生命" % source)
	var settled := status.health
	for invalid_amount in [0.0, -5.0, INF, NAN]:
		_player.take_damage(DamageInfo.new(invalid_amount))
	_player.take_damage(null)
	_near(status.health, settled, "非法或空伤害不修改生命")

func _case_death() -> void:
	var deaths := [0]
	_player.status.died.connect(func() -> void: deaths[0] += 1)
	_player.direction = Vector2.RIGHT
	_player.velocity = Vector2(100, 0)
	var target := InteractionArea.new()
	_host.add_child(target)
	_player.approach(target)
	_player.state_machine.transition_to("MeleeAttack")
	_player.take_damage(DamageInfo.new(150.0, DamageInfo.Source.COLLISION))
	_player.take_damage(DamageInfo.new(1.0))
	_player.status.tick(50.0)
	_check(deaths[0] == 1 and _player.status.health == 0.0, "生命归零只发一次死亡信号")
	_check(not _player.can_control() and not _player.input_enabled, "死亡停止玩家输入")
	_check(_player.velocity == Vector2.ZERO and _player.approach_target == null, "死亡立即清除移动和接近目标")
	_check(_player.state_machine.get_node("MeleeAttack").swing_timer.is_stopped() and not _player.state_machine.combat_input_enabled,
		"死亡停止攻击计时和战斗输入")
	_player.state_machine._unhandled_input(_action(&"attack"))
	_player.state_machine._unhandled_input(_action(&"aim"))
	_check(not _player.state_machine.attack_held and not _player.state_machine.aim_held, "死亡后拒绝攻击和瞄准事件")
	var item := _create(ItemTestIds.PROJECT_ROPE)
	ItemTestWorld.add(_host, item)
	await _frames()
	_player.detection_area.request_interaction()
	_check(ItemTestWorld.parent(item) == _host, "死亡后拒绝拾取")
	Input.action_press(&"move_right")
	var previous := _player.global_position
	_player._physics_process(1.0 / 60.0)
	_check(_player.global_position == previous, "死亡后移动输入不改变位置")

func _case_consume_wait(project_item_id: int) -> void:
	var status := _player.status
	_quiet_status(status)
	status.health = 10.0
	var item := _create(project_item_id) as NumberItem
	_check(_inventory.put_to_inventory(item), "消耗品进入本实例库存")
	var resource := item.resource as StatusItemResource
	var expected_health := resource.consumable.health
	var expected_thirst := resource.consumable.drink
	var duration := 2.0 if item.is_water_container() else 6.0
	var option := _option(_ui, item, &"Consume")
	if option == null:
		return
	option.action.call()
	_near(status.item_use_remaining, duration, "使用等待采用时长")
	_near(status.health, 10.0, "使用开始尚未应用增益")
	_near(status.thirst, 40.0, "饮用增益等待完成再应用")
	_check(not _player.can_control() and not _player.state_machine.combat_input_enabled, "等待期间锁定移动与战斗")
	status.tick(duration - 0.25)
	_near(status.health, 10.0, "结束前保持生命")
	_near(status.thirst, 40.0, "结束前保持口渴")
	status.tick(0.25)
	_near(status.health, minf(100.0, 10.0 + expected_health), "完成后应用现有资源的生命值")
	_near(status.thirst, 40.0 + expected_thirst, "完成后应用现有资源的口渴值")
	_check(_player.can_control() and _player.state_machine.combat_input_enabled, "使用完成解除本来源输入锁")

func _case_consume_timer_phase(project_item_id: int) -> void:
	GameConfig.difficulty = GameConfig.Difficulty.REGULAR
	var status := _player.status
	_quiet_status(status)
	status.health = 10.0
	status.hunger_decrease_rate = EXPECTED_DECAY[GameConfig.Difficulty.REGULAR]
	status.process_mode = Node.PROCESS_MODE_INHERIT
	var item := _create(project_item_id) as NumberItem
	_check(_inventory.put_to_inventory(item), "自动计时回归的消耗品进入库存")
	var resource := item.resource as StatusItemResource
	var duration := 2.0 if item.is_water_container() else 6.0
	var physics_step := 1.0 / Engine.physics_ticks_per_second
	for frame in range(Engine.physics_ticks_per_second + 2):
		if status.status_update_remaining <= CONSUME_START_TIME_LEFT:
			break
		await _frames(1)
	var start_time_left := status.status_update_remaining
	_check(start_time_left > 0.0 and start_time_left <= CONSUME_START_TIME_LEFT,
		"消费在状态周期末尾开始，保留自动物理处理")
	var completion := {"frame": -1, "ticks_usec": 0}
	var periodic_updates := {"count": 0, "first_frame": -1}
	status.item_use_state_changed.connect(func(using_item: bool) -> void:
		if not using_item:
			completion.frame = Engine.get_physics_frames()
			completion.ticks_usec = Time.get_ticks_usec())
	status.settled.connect(func() -> void:
		periodic_updates.count += 1
		if periodic_updates.first_frame < 0:
			periodic_updates.first_frame = Engine.get_physics_frames())
	var option := _option(_ui, item, &"Consume")
	if option == null:
		return
	var start_frame := Engine.get_physics_frames()
	var start_ticks := Time.get_ticks_usec()
	var initial_hunger := status.hunger
	option.action.call()
	_near(status.status_update_remaining, start_time_left, "开始消费不重启或推迟周期状态时钟")
	_near(status.item_use_remaining, duration, "消费初始记录完整等待时间")
	var required_frames := roundi(duration / physics_step)
	var early_effect := false
	var early_input := false
	for frame in range(required_frames + 3):
		await _frames(1)
		if Engine.get_physics_frames() - start_frame < required_frames:
			early_effect = early_effect or status.health != 10.0 or status.thirst != 40.0
			early_input = early_input or _player.can_control() or _player.state_machine.combat_input_enabled
		if completion.frame >= 0:
			break
	_check(not early_effect, "完整等待之前自动状态周期不能应用增益")
	_check(not early_input, "完整等待之前自动状态周期不能解除输入锁")
	var elapsed_frames: int = completion.frame - start_frame
	_check(completion.frame >= 0 and elapsed_frames >= required_frames and elapsed_frames <= required_frames + 1,
		"自动消费按完整物理时长完成 actual_frames=%d expected_frames=%d" % [elapsed_frames, required_frames])
	_check(periodic_updates.count > 0 and periodic_updates.first_frame - start_frame <= ceili(start_time_left / physics_step) + 1,
		"消费等待不推迟原定饥渴更新")
	_near(status.hunger, initial_hunger - status.hunger_decrease_rate * periodic_updates.count, "等待期间周期饥饿衰减照常步进")
	_near(status.health, minf(100.0, 10.0 + resource.consumable.health), "自动完成后应用资源生命增益")
	_near(status.thirst, 40.0 + resource.consumable.drink, "自动完成后应用资源口渴增益")
	_check(_player.can_control() and _player.state_machine.combat_input_enabled, "自动完成后释放消费来源输入锁")
	print("CONSUME_TIMER=%s requested_seconds=%.1f start_time_left=%.3f physics_seconds=%.3f wall_seconds=%.3f status_updates=%d" % [
		_describe(project_item_id), duration, start_time_left, elapsed_frames * physics_step,
		float(completion.ticks_usec - start_ticks) / 1000000.0, periodic_updates.count])

func _case_pending_death() -> void:
	var effect := NumberItemResource.new()
	effect.consumable = ConsumableEffect.new()
	effect.consumable.health = 70.0
	effect.consumable.use_seconds = 6.0
	var status := _player.status
	_quiet_status(status)
	status.health = 1.0
	_check(status.begin_item_use(effect, PlayerStatus.ItemUseKind.CONSUME), "可开始延迟医疗效果")
	_player.take_damage(DamageInfo.new(2.0))
	status.tick(10.0)
	_check(status.health == 0.0 and status.item_use_remaining == 0.0, "死亡取消待生效效果且不得复活")
	effect.consumable.use_seconds = 0.0
	_check(not status.begin_item_use(effect, PlayerStatus.ItemUseKind.CONSUME), "死亡后拒绝新的消费效果")

func _case_two_ui_split() -> void:
	_check(_inventory.put_to_inventory(_create(ItemTestIds.PROJECT_BAG)), "装备布袋提供独立拆分槽位")
	var item := _create(ItemTestIds.PROJECT_545_AMMO, 10) as NumberItem
	_check(_inventory.put_to_inventory(item), "弹药进入第一个玩家库存")
	var old_split := _option(_ui, item, &"Split")
	var other := _add_player(Vector2(300, 300))
	var second := _add_inventory_ui(other)
	old_split.action.call()
	var first_dialog := _ui.get_node("SplitItemDialog") as SplitItemDialog
	var second_dialog := second.get_node("SplitItemDialog") as SplitItemDialog
	_check(first_dialog.visible and not second_dialog.visible, "创建第二界面不劫持旧拆分回调")
	var submissions := [0]
	first_dialog.confirmed.connect(func(_amount: int) -> void: submissions[0] += 1)
	first_dialog.get_node("Background/SpinBox").value = 3
	first_dialog.button_action()
	_check(submissions[0] == 1 and item.number == 7 and _inventory.count_item(ItemTestIds.PROJECT_545_AMMO) == 10,
		"第一个对话框确认仍将拆分结果送回第一个库存")
	_check(other.inventory.count_item(ItemTestIds.PROJECT_545_AMMO) == 0, "第二玩家未收到第一玩家拆分结果")
	_ui.setup(other)
	old_split.action.call()
	_check(not first_dialog.visible, "界面重绑使原动作失效")
	var second_item := _create(ItemTestIds.PROJECT_545_AMMO, 6) as NumberItem
	_check(other.inventory.put_to_inventory(second_item), "第二玩家接收自身弹药")
	var action := _option(second, second_item, &"Split")
	second.free()
	action.action.call()
	_check(second_item.number == 6, "已释放界面的旧动作无副作用")

func _case_old_eject() -> void:
	var weapon := _create(PROJECT_AK_74) as RangedWeapon
	_check(_inventory.put_to_inventory(weapon), "第一玩家装备远程武器")
	var ammo := _create(weapon.get_resource().ammo_types[0].id, 5) as NumberItem
	_check(_inventory.put_to_inventory(ammo), "第一玩家接收弹药")
	weapon.reload(ammo)
	var eject := _option(_ui, weapon, &"Eject")
	var other := _add_player(Vector2(300, 300))
	_add_inventory_ui(other)
	eject.action.call()
	_check(weapon.get_round_count() == 0 and _inventory.count_item(weapon.get_resource().ammo_types[0].id) == 5,
		"旧退弹动作仍写入构造时的库存")
	_check(other.inventory.count_item(weapon.get_resource().ammo_types[0].id) == 0, "后来创建的界面不接收旧动作产物")

func _case_ownership() -> void:
	var other := _add_player(Vector2(300, 300))
	var item := _create(ItemTestIds.PROJECT_ROPE)
	_check(_inventory.put_to_inventory(item), "原库存接收物品")
	_check(not other.inventory.put_to_inventory(item) and not other.inventory.store_item(item), "拒绝跨库存双重持有")
	_check(_inventory.find_item(ItemTestIds.PROJECT_ROPE) == item and other.inventory.find_item(ItemTestIds.PROJECT_ROPE) == null,
		"拒绝后两库存归属保持原状")
	var bag := _create(ItemTestIds.PROJECT_BAG) as Gear
	_check(_inventory.put_to_inventory(bag), "装备布袋")
	_check(not _inventory.put_to_slot(bag, [bag]), "拒绝把已装备背包装进其自身")
	_check(not bag.slots.has(bag), "容器树保持无自引用")
	_check(not other.inventory.put_to_inventory(bag), "拒绝跨库存转移携带子槽的装备")

func _case_handoff() -> void:
	var sender := _add_player(Vector2(300, 300))
	var bag := _create(ItemTestIds.PROJECT_BAG) as Gear
	var rope := _create(ItemTestIds.PROJECT_ROPE)
	_check(sender.inventory.put_to_inventory(bag), "发送方装备布袋")
	_check(sender.inventory.put_to_slot(rope, [bag]), "布袋携带物品")
	sender.inventory.drop_item(PlayerInventory.EquipmentType.BACKPACK)
	_check(PlayerInventory.get_inventory_owner(bag) == null and PlayerInventory.get_inventory_owner(rope) == null,
		"显式掉落释放容器及内容物归属")
	_check(_inventory.put_to_inventory(bag), "接收方可接收已落地的布袋")
	sender.free()
	_check((bag != null and not ItemTestWorld.removed(bag)) and (rope != null and not ItemTestWorld.removed(rope)) and bag.slots.has(rope), "发送方销毁不删接收方的容器和内容物")
	_check(PlayerInventory.get_inventory_owner(bag) == _inventory and PlayerInventory.get_inventory_owner(rope) == _inventory,
		"交接后容器树归属接收方")

func _case_arrows(project_item_id: int) -> void:
	_check(_inventory.put_to_inventory(_create(ItemTestIds.PROJECT_BAG)), "装备布袋提供制箭原料容量")
	var sticks := _create(ItemTestIds.PROJECT_WOOD_STICKS, 4) as NumberItem
	var knife := _create(project_item_id) as DurabilityItem
	_check(_inventory.put_to_inventory(sticks), "所选整堆木棍入库")
	_check(_inventory.put_to_inventory(knife), "刀入库")
	var recipes := _ui.item_actions.create_crafting_options(knife, sticks)
	_check(recipes.size() == 1, "每把支持的刀提供制箭配方")
	if recipes.size() != 1:
		return
	recipes[0].action.call()
	_player.status.tick(5.0)
	_check(_inventory.count_item(ItemTestIds.PROJECT_WOOD_STICKS) == 0 and _inventory.count_item(ItemTestIds.PROJECT_CRAFTED_ARROW) == 4,
		"所选整堆木棍消耗并产出等量自制箭")
	_check(_inventory.find_item(project_item_id) == knife and knife.durability == 88.0, "制四支箭保留刀并扣十二点耐久")

func _case_bag_upgrade() -> void:
	var sticks := _create(ItemTestIds.PROJECT_WOOD_STICKS, 3)
	var bag := _create(ItemTestIds.PROJECT_BAG) as Gear
	ItemTestWorld.add(_host, bag)
	_check(_inventory.put_to_inventory(sticks), "升级原料木棍入库")
	_check(_ui.item_actions.create_crafting_options(sticks, bag).is_empty(), "地面布袋不能作为已装备升级目标")
	_check(_inventory.put_to_inventory(bag), "装备布袋后可升级")
	var rope := _create(ItemTestIds.PROJECT_ROPE)
	_check(_inventory.put_to_slot(rope, [bag]), "布袋内容物入槽")
	var recipes := _ui.item_actions.create_crafting_options(sticks, bag)
	_check(recipes.size() == 1, "已装备布袋提供升级菜单")
	if recipes.size() != 1:
		return
	recipes[0].action.call()
	_player.status.tick(5.0)
	_check(_inventory.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] == null, "升级消耗原装备并清空原槽")
	_check(_inventory.count_item(ItemTestIds.PROJECT_WOOD_STICKS) == 0, "升级消耗三根木棍")
	_check(ItemTestWorld.parent(rope) == _host, "原布袋内容物安全落地")
	var result: Item
	for child in _host.get_children():
		if child is WorldItem and child.get_item_id() == ItemTestIds.PROJECT_IMPROVISED_BAG:
			result = child.instance
	_check(result != null and ItemTestWorld.position(result, true).is_equal_approx(_player.global_position), "简易背包产物落在玩家脚下")

func _case_freed_lock() -> void:
	var blocker := Node.new()
	_host.add_child(blocker)
	_player.locks.set_locked(blocker, ControlLocks.COMBAT, true)
	_check(not _player.state_machine.combat_input_enabled, "活来源可锁定战斗输入")
	blocker.free()
	_check(_player.state_machine.combat_input_enabled, "已销毁来源的锁立即被读取清理")
	_player.state_machine._unhandled_input(_action(&"attack"))
	_check(_player.state_machine.attack_held, "已销毁锁来源不阻塞后续攻击输入")

func _add_building() -> Building:
	var building := load(BUILDING_SCENE).instantiate() as Building
	building.position = Vector2(500, 500)
	_host.add_child(building)
	building.set_process(false)
	return building

func _case_building() -> void:
	var building := _add_building()
	var area := building.interior_zone
	var entered := [0]
	var exited := [0]
	area.area_entered.connect(func(sensor: Area2D) -> void:
		if sensor == _player.status.heat_probe: entered[0] += 1)
	area.area_exited.connect(func(sensor: Area2D) -> void:
		if sensor == _player.status.heat_probe: exited[0] += 1)
	_player.global_position = building.to_global(Vector2(51, 25))
	await _frames()
	_check(building.get_node("Outside").self_modulate.a == 1.0, "室外初始屋顶可见")
	await _walk(_player, &"move_up", 30)
	await _frames()
	_check(entered[0] == 1 and area.get_overlapping_areas().has(_player.status.heat_probe), "玩家通过入口行走触发 area_entered")
	_check(building.get_node("Outside").self_modulate.a == 0.0, "关闭矩形处理时室内事件仍隐藏屋顶")
	_check(building.get_node("Inside").self_modulate.a == 1.0, "室内地板保持可见")
	var door := building.get_node("Door") as Door
	_player.global_position = building.to_global(Vector2(51, -29))
	await _frames()
	_check(_player.test_move(_player.global_transform, Vector2(0, -30)), "关闭门的世界实体碰撞阻挡玩家")
	_check(_player.detection_area.get_interactable_list().has(door.get_node("InteractionArea")), "层一探针发现门")
	_player.detection_area.request_interaction()
	await _frames()
	_check(door.opened and not _player.test_move(_player.global_transform, Vector2(0, -24)), "玩家交互开门后路径解除阻挡")
	await _walk(_player, &"move_down", 46)
	_check(exited[0] == 1 and not area.get_overlapping_areas().has(_player.status.heat_probe), "玩家走出触发 area_exited")
	_check(building.get_node("Outside").self_modulate.a == 1.0, "离室外遮挡范围后屋顶恢复")
	_player.global_position = building.to_global(Vector2(0, -90))
	await _frames()
	_check(not area.get_overlapping_areas().has(_player.status.heat_probe), "屋顶北侧覆盖区不属于室内区域")
	_near(building.get_node("Outside").self_modulate.a, 0.25, "保留室外屋顶覆盖区的淡出")

func _case_spawn_inside() -> void:
	_player.global_position = Vector2(510, 480)
	var building := _add_building()
	await _frames()
	_check(building.interior_zone.get_overlapping_areas().has(_player.status.heat_probe), "已有玩家出生在室内可被区域检测")
	_check(building.get_node("Outside").self_modulate.a == 0.0, "室内初始重叠无需每帧矩形兜底")

func _case_layers() -> void:
	_check(_player.is_in_group(&"player") and _player.collision_layer == PhysicsLayers.PLAYER and _player.collision_mask == PhysicsLayers.WORLD,
		"玩家场景自带分组与层三身体、层二阻挡")
	for probe in [_player.detection_area, _player.detection_area.reach_area]:
		_check(probe.collision_layer == 0 and probe.collision_mask == PhysicsLayers.INTERACTION and not probe.monitorable, "玩家两级探针只监视交互层且不被其它区域检测")
	var paths: Array[String] = []
	_collect_scenes("res://environment", paths)
	var bodies := 0
	var areas := 0
	for path in paths:
		var scene := load(path).instantiate() as Node
		var nodes: Array[Node] = [scene]
		nodes.append_array(scene.find_children("*", "", true, false))
		for node in nodes:
			if node is StaticBody2D:
				bodies += 1
				if node.get_parent() is ShootingTarget:
					_check(node.collision_layer == (PhysicsLayers.PLAYER | PhysicsLayers.ENEMY) and node.collision_mask == 0
						and node.get_node("Shape").disabled and not node.has_method("take_damage"),
						"收起的射击靶仅登记投射物目标层，无移动阻挡或伤害接收：" + path)
				else:
					_check(node.collision_layer == PhysicsLayers.WORLD, "环境障碍必须在世界实体层：%s/%s" % [path, node.name])
			elif node is Area2D:
				areas += 1
				if node is PlayerRegion:
					_check(node.collision_layer == 0 and node.collision_mask == PhysicsLayers.PLAYER_SENSOR, "建筑区域仅检测玩家位置探测器：" + path)
				elif node is InteractionArea:
					_check(node.collision_layer == PhysicsLayers.INTERACTION, "环境交互区域属于层一：" + path)
		scene.free()
	print("ENVIRONMENT_SCENES=%d STATIC_BODIES=%d AREAS=%d" % [paths.size(), bodies, areas])

func _collect_scenes(directory: String, paths: Array[String]) -> void:
	for file in DirAccess.get_files_at(directory):
		if file.ends_with(".tscn"):
			paths.append(directory.path_join(file))
	for child in DirAccess.get_directories_at(directory):
		if not child.begins_with("."):
			_collect_scenes(directory.path_join(child), paths)

func _load_world(map_seed: int, level: int = 0, with_fader: bool = false) -> GameWorld:
	GameConfig.map_seed = map_seed
	GameConfig.level = level
	var world := load("res://world.tscn").instantiate() as GameWorld
	if with_fader:
		_add_heli(world.get_node("Entities"), Vector2(500, 500))
	_host.remove_from_group(&"entities_root")
	_host.add_child(world)
	InventoryTestInput.bind_open_lock(world.inventory_ui)
	for frame in range(60):
		if world.is_world_ready:
			break
		await _frames(1)
	_check(world.is_world_ready, "主场景应在限定物理帧内就绪")
	world.player.status.process_mode = Node.PROCESS_MODE_DISABLED
	world.player.set_physics_process(false)
	return world

func _expected_map_spawn(world: GameWorld, map_seed: int) -> Vector2:
	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed
	return world.ground.to_global(Vector2(600.0, rng.randf_range(1500.0, 16320.0 - 3500.0)))

func _case_world_spawn(map_seed: int, level: int) -> void:
	var world := await _load_world(map_seed, level)
	_check(world.ground.world_seed == map_seed and GameConfig.map_seed == map_seed, "世界使用配置种子")
	var preferred := _expected_map_spawn(world, map_seed)
	var preferred_valid := world.is_spawn_position_valid(preferred)
	var local_spawn := world.ground.to_local(world.player.global_position)
	if preferred_valid:
		_near(local_spawn.x, 600.0, "合法首选出生点在 Map 西侧")
		_check(local_spawn.y >= 1500.0 and local_spawn.y <= 16320.0 - 3500.0, "所有关卡的合法首选纵坐标遵循 Map 范围")
		_check(world.player.global_position.is_equal_approx(preferred), "合法首选点使用独立可重建的随机流")
	_check(world.is_spawn_position_valid(world.player.global_position), "玩家出生点不是水面、建筑或障碍")
	print("CONTRACT_SPAWN seed=%d level=%d preferred_valid=%s local_spawn=%s preferred=%s" % [
		world.ground.world_seed, world.ground.level, preferred_valid, local_spawn, world.ground.to_local(preferred)])
	_check(world.player.can_control() and world.inventory_ui.player == world.player and world.status_ui.status == world.player.status,
		"玩家可操作且两个界面绑定主场景实例")
	var camera := world.player.get_node("Camera2D") as Camera2D
	_check(camera.limit_left == 0 and camera.limit_top == 0 and camera.limit_right == 16320 and camera.limit_bottom == 16320,
		"相机限制在十六乘十六地块的像素边界")
	_check(world.y_sort_enabled and world.entities.y_sort_enabled and world.ground.y_sort_enabled and world.ground.locations_root.y_sort_enabled,
		"玩家实体与地点共享从 World 开始的 y-sort 链")
	_check(not world.is_spawn_position_valid(Vector2(-1, -1)), "出生合法性拒绝地图外坐标")
	var water := world.ground.grid.blocks_of([WorldGrid.BlockType.WATER])
	_check(not water.is_empty(), "固定种子提供水面反例")
	if not water.is_empty():
		_check(not world.is_spawn_position_valid(WorldGrid.block_origin_px(water[0]) + Vector2.ONE * WorldGrid.BLOCK_PX * 0.5),
			"出生合法性拒绝水面地块")
	var building: Building
	for node in world.ground.locations_root.find_children("*", "", true, false):
		if node is Building:
			building = node
			break
	_check(building != null, "世界提供建筑反例")
	if building != null:
		_check(not world.is_spawn_position_valid(building.get_node("Inside").global_position), "出生合法性拒绝建筑")
	var blocker := StaticBody2D.new()
	blocker.collision_layer = 2
	blocker.collision_mask = 0
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(50, 50)
	shape.shape = rectangle
	blocker.add_child(shape)
	blocker.position = world.player.global_position
	world.entities.add_child(blocker)
	await _frames()
	_check(not world.is_spawn_position_valid(world.player.global_position), "出生合法性拒绝新增实体碰撞")

func _case_first_island_spawn_varies() -> void:
	var seeds: Array[int] = []
	var spawns: Array[Vector2] = []
	for map_seed in range(1, 21):
		var world := await _load_world(map_seed)
		var preferred := _expected_map_spawn(world, map_seed)
		if world.is_spawn_position_valid(preferred):
			seeds.append(map_seed)
			spawns.append(world.ground.to_local(world.player.global_position))
			_check(world.player.global_position.is_equal_approx(preferred), "第一岛合法首选点不能回退为固定出生")
		world.queue_free()
		await _frames(2)
		if seeds.size() == 2:
			break
	_check(seeds.size() == 2, "前二十个种子中须找到两个合法 Map 首选点，回归非空")
	if spawns.size() == 2:
		_check(not is_equal_approx(spawns[0].y, spawns[1].y), "不同种子的第一岛出生纵坐标不同")
	print("CONTRACT_FIRST_ISLAND seeds=%s local_spawns=%s" % [seeds, spawns])

func _case_world_pickup() -> void:
	var world := await _load_world(1)
	var player := world.player
	var original := player.global_position
	await _walk(player, &"move_right", 8)
	_check(player.global_position.x > original.x, "主场景可通过移动输入行走")
	var item := _create(ItemTestIds.PROJECT_ROPE)
	ItemTestWorld.add(world.entities, item)
	ItemTestWorld.set_position(item, player.global_position, true)
	await _frames()
	_check(world.inventory_ui.pick_pile_ui_dict.size() == 1, "主场景检测地面物品并刷新列表")
	player.detection_area.request_interaction()
	await _frames()
	_check(player.inventory.find_item(ItemTestIds.PROJECT_ROPE) == item and ItemTestWorld.parent(item) == null, "主场景 interact 拾取绳子进包")
	_check(world.inventory_ui.pick_pile_ui_dict.is_empty(), "拾取后地面列表移除")
	var found := false
	for card in world.inventory_ui.player_slot.item_uis:
		found = found or card.item == item
	_check(found, "拾取后的背包卡片绑定实际物品")
	world.inventory_ui._input(_action(&"toggle_inventory"))
	_check(world.inventory_ui.visible and not player.state_machine.combat_input_enabled, "Tab 打开背包并锁定战斗输入")
	world.inventory_ui._input(_action(&"toggle_inventory"))
	_check(not world.inventory_ui.visible and player.state_machine.combat_input_enabled, "Tab 关闭背包并释放本界面输入锁")

func _status_vector(status: PlayerStatus) -> Vector4:
	return Vector4(status.health, status.hunger, status.thirst, status.temperature)

func _case_contract_consume(resource_name: String) -> void:
	var resource := load("res://item/res/status_item/%s.tres" % resource_name) as StatusItemResource
	var expected: Array = EXPECTED_CONSUMPTION[resource_name]
	var duration: float = expected[0]
	var gain: Vector4 = expected[1]
	_near(resource.consumable.use_seconds, duration, "资源时长使用独立期望")
	_check(Vector4(resource.consumable.health, resource.consumable.hunger, resource.consumable.drink, resource.consumable.heat) == gain,
		"资源增益使用独立期望：" + _describe(resource.id))
	var status := _player.status
	_quiet_status(status)
	status.health = 10.0
	status.hunger = 10.0
	status.thirst = 10.0
	status.temperature = 10.0
	var before := _status_vector(status)
	var item := _create(resource.id) as NumberItem
	_check(_inventory.store_item(item), "实际消耗品存入所属库存")
	var consume := _option(_ui, item, &"Eat raw" if resource_name in ["rabbit_meat", "raw_steak"] else &"Consume")
	if consume == null:
		return
	consume.action.call()
	consume.action.call()
	var observed_duration := status.item_use_remaining
	_near(status.item_use_remaining, duration, "开始消费记录完整独立时长")
	_check(_status_vector(status) == before and not _player.can_control(), "增益等待且旧动作不能重复消费")
	status.tick(duration - 0.25)
	_check(_status_vector(status) == before and not _player.can_control(), "完整等待前增益与权限保持锁定")
	status.tick(0.25)
	var result := before + gain
	if resource_name == "nuko_cola":
		result.z = 100.0
	_check(_status_vector(status).is_equal_approx(result), "等待完成后与独立效果相同：" + _describe(resource.id))
	_check(_player.can_control() and _ui.item_actions.can_act(), "完成释放消费动作权限")
	if item.is_water_container():
		_check(item.water_remaining == 75.0 and _inventory.find_item(resource.id) == item, "完整一口水扣四分之一并留容器")
	elif item.is_portioned_food():
		_check(item.food_remaining == 50.0 and _inventory.find_item(resource.id) == item, "完整口粮第一口后保留半份")
	else:
		_check(_inventory.count_item(resource.id) == 0 and ItemTestWorld.removed(item), "普通整件消费仅消耗一次")
	print("CONTRACT_CONSUME=%s duration=%.1f after=%s" % [_describe(resource.id), observed_duration, _status_vector(status)])

func _case_contract_partial_water(project_item_id: int) -> void:
	_quiet_status(_player.status)
	_player.status.temperature = 10.0
	_player.status.thirst = 10.0
	var item := _create(project_item_id) as NumberItem
	item.water_remaining = 10.0
	_check(_inventory.store_item(item), "不足一口的水容器可存放")
	_option(_ui, item, &"Consume").action.call()
	_player.status.tick(2.0)
	var expected := 5.0 if project_item_id == ItemTestIds.PROJECT_WATER_BOTTLE else 10.0
	_near(_player.status.thirst, 10.0 + expected, "水瓶恢复余量的一半，军用水壶恢复全部余量")
	_check(item.water_remaining == 0.0 and _inventory.find_item(project_item_id) == item, "部分饮用耗尽水量后仍保留容器")
	var titles: Array[StringName] = []
	for option in _ui.item_actions.create_options(item): titles.append(option.name)
	_check(titles == [&"Fill"], "空容器仅有灌装选项，没有饮水选项")

func _case_contract_portions(resource_name: String) -> void:
	var resource := load("res://item/res/status_item/%s.tres" % resource_name) as StatusItemResource
	_quiet_status(_player.status)
	_player.status.health = 10.0
	_player.status.temperature = 10.0
	var item := _create(resource.id) as NumberItem
	_check(not resource.stackable and _inventory.store_item(item), "份量物品独占实例，不与不同剩余份量合并")
	_option(_ui, item, &"Consume").action.call()
	_player.status.tick(3.0)
	_near(item.food_remaining, 50.0, "第一口后剩余半份口粮")
	_near(_player.status.hunger, 80.0, "第一口独立饥饿增量为四十")
	var copy := item.duplicate() as NumberItem
	_near(copy.food_remaining, 50.0, "复制物品保留实例份量")
	ItemTestWorld.dispose(copy)
	_inventory.drop_to_world(item)
	_check(ItemTestWorld.parent(item) == _host and item.food_remaining == 50.0, "落地保留半份量")
	_check(_inventory.store_item(item), "重新拾取保留半份量")
	_player.status.hunger = 10.0
	_player.status.thirst = 10.0
	_option(_ui, item, &"Consume").action.call()
	_player.status.tick(3.0)
	_near(_player.status.hunger, 50.0, "第二口仍恢复四十点饥饿")
	_near(_player.status.thirst, 50.0, "第二口仍恢复四十点口渴")
	_check(ItemTestWorld.removed(item) and _inventory.count_item(resource.id) == 0, "第二口耗尽后才删除口粮")
	var partial := _create(resource.id) as NumberItem
	partial.food_remaining = 25.0
	_check(_inventory.store_item(partial), "不足一份的口粮可存放")
	_player.status.hunger = 10.0
	_player.status.thirst = 10.0
	_option(_ui, partial, &"Consume").action.call()
	_player.status.tick(3.0)
	_near(_player.status.hunger, 30.0, "不足一口按实际份量恢复饥饿")
	_near(_player.status.thirst, 30.0, "不足一口按实际份量恢复口渴")
	_check(ItemTestWorld.removed(partial), "最后部分份量消耗后删除实例")

func _case_contract_status(condition: String) -> void:
	GameConfig.difficulty = GameConfig.Difficulty.REGULAR
	var status := _player.status
	status.health = 100.0
	status.hunger = 90.0
	status.thirst = 90.0
	status.temperature = 100.0
	var expected_health := 100.0
	match condition:
		"hunger":
			status.hunger = 0.0
			expected_health = 99.0
		"thirst":
			status.thirst = 0.0
			expected_health = 99.0
		"both":
			status.hunger = 0.0
			status.thirst = 0.0
			expected_health = 98.0
		"neutral_zero_temperature":
			status.temperature = 0.0
			expected_health = 100.0
		"bleeding":
			status.is_bleeding = true
			expected_health = 97.5
		"infection_below_recovery_threshold":
			status.hunger = 79.0
			status.thirst = 79.0
			status.temperature = 79.0
			status.is_sick = true
	status.tick(5.0)
	_near(status.health, expected_health, "五秒基础耗血独立期望")
	if condition == "infection_below_recovery_threshold":
		_check(status.is_sick and not status.is_good_status(), "三项低于恢复阈值时感染不会自愈")
	print("CONTRACT_STATUS=%s health=%.2f sick=%s" % [condition, status.health, status.is_sick])

func _find_real_card(ui: InventoryUI, item: Item) -> InventoryCard:
	for gear_ui in [ui.player_slot, ui.clothes_card, ui.pants_card, ui.vest_card, ui.backpack_card]:
		if gear_ui.item == item:
			return gear_ui
		for card in gear_ui.item_uis:
			if card.item == item:
				return card
	for card in [ui.helmet_card, ui.main_weapon_card, ui.pistol_card, ui.melee_weapon_card]:
		if card.item == item:
			return card
	return null

func _case_contract_lock(lock_kind: String) -> void:
	_check(_inventory.put_to_inventory(_create(load("res://item/res/gear/mountain_backpack.tres").id)), "建立实际库存容量")
	var weapon := _create(PROJECT_AK_74) as RangedWeapon
	var ammo := _create(ItemTestIds.PROJECT_545_AMMO, 5) as NumberItem
	var sticks := _create(ItemTestIds.PROJECT_WOOD_STICKS, 4) as NumberItem
	var knife := _create(ItemTestIds.PROJECT_ARMY_KNIFE) as DurabilityItem
	var rope := _create(ItemTestIds.PROJECT_ROPE)
	for item in [weapon, ammo, sticks, knife, rope]:
		_check(_inventory.store_item(item), "锁回归原料入库")
	weapon.round = _create(ItemTestIds.PROJECT_545_AMMO, 5) as NumberItem
	var split := _option(_ui, ammo, &"Split")
	var reload := _option(_ui, ammo, &"Load into main")
	var eject := _option(_ui, weapon, &"Eject")
	var craft := _ui.item_actions.create_crafting_options(knife, sticks)[0]
	split.action.call()
	var dialog := _ui.get_node("SplitItemDialog") as SplitItemDialog
	_check(dialog.visible, "锁前真实拆分对话框已打开")
	var rope_card := _find_real_card(_ui, rope)
	_check(rope_card != null, "锁前实际卡片已绑定")
	match lock_kind:
		"consume":
			var medical := _create(ItemTestIds.PROJECT_BLOOD_BAG)
			_check(_inventory.store_item(medical), "使用锁的医疗袋入库")
			_option(_ui, medical, &"Consume").action.call()
		"death":
			_player.take_damage(DamageInfo.new(200.0))
		"interaction":
			_player.set_input_enabled(false)
	_check(not _ui.item_actions.can_act() and _ui.item_actions.create_options(ammo).is_empty() \
		and _ui.item_actions.create_reload_options(ammo).is_empty() \
		and _ui.item_actions.create_crafting_options(knife, sticks).is_empty(), "共同权限拒绝所有新动作查询")
	for option in [split, reload, eject, craft]:
		option.action.call()
	dialog.button_action()
	var outside := _ui.get_global_transform().affine_inverse() * (_ui.equip_area.get_global_rect().end + Vector2(100, 100))
	_check(not _ui._can_drop_data(outside, rope_card.make_drag_data()), "锁定期间拒绝实际库存卡片丢弃")
	_ui._drop_data(outside, rope_card.make_drag_data())
	_check(rope_card._get_drag_data(Vector2.ZERO) == null, "锁定期间不能开始拖动")
	var before_visible := _ui.visible
	_ui._input(_action(&"toggle_inventory"))
	_check(_ui.visible == before_visible, "锁定期间 Tab 不能开关背包")
	_check(not dialog.visible and not _ui.item_menu.visible, "锁开始关闭已经打开的菜单和对话框")
	_check(ammo.number == 5 and weapon.get_round_count() == 5 and sticks.number == 4 \
		and knife.durability == 100.0 and ItemTestWorld.parent(rope) == null \
		and _inventory.count_item(ItemTestIds.PROJECT_CRAFTED_ARROW) == 0, "保存动作和已打开对话框确认均无库存副作用")
	print("CONTRACT_LOCK=%s new_options=%d ammo=%d rounds=%d sticks=%d arrows=%d rope_owned=%s" % [
		lock_kind, _ui.item_actions.create_options(ammo).size(), ammo.number, weapon.get_round_count(), sticks.number,
		_inventory.count_item(ItemTestIds.PROJECT_CRAFTED_ARROW), PlayerInventory.get_inventory_owner(rope) == _inventory])

func _case_contract_drag_cancel() -> void:
	var ammo := _create(ItemTestIds.PROJECT_545_AMMO, 10)
	_check(_inventory.store_item(ammo), "拖动原料入库")
	var medical := _create(ItemTestIds.PROJECT_BLOOD_BAG)
	ItemTestWorld.add(_host, medical)
	_ui.visible = true
	var card := _find_real_card(_ui, ammo)
	card.force_drag(card.make_drag_data(), Control.new())
	_check(_ui.get_viewport().gui_is_dragging(), "开始真实视口拖动")
	_option(_ui, medical, &"Consume").action.call()
	_check(not _ui.get_viewport().gui_is_dragging(), "使用锁自动结束已有拖动")
	_check(ammo.number == 10 and ItemTestWorld.parent(ammo) == null, "取消拖动不改变原物品")

func _case_contract_cross_card(same_player: bool) -> void:
	var clothes_id: int = load("res://item/res/gear/gorka_jacket.tres").id
	var apple_id: int = load("res://item/res/status_item/apple.tres").id
	var clothes := _create(clothes_id) as Gear
	_check(_inventory.put_to_inventory(clothes), "目标玩家装备实际上衣")
	var apple := _create(apple_id)
	InventoryTestInput.place(_inventory, PlayerInventory.EquipmentType.CLOTHES, 0, apple)
	var other := _player if same_player else _add_player(Vector2(300, 300))
	var second := _add_inventory_ui(other)
	var foreign: Item = apple
	if not same_player:
		_check(other.inventory.put_to_inventory(_create(clothes_id)), "来源玩家装备相同上衣")
		foreign = _create(ItemTestIds.PROJECT_ROPE)
		InventoryTestInput.place(other.inventory, PlayerInventory.EquipmentType.CLOTHES, 0, foreign)
	var source := second.clothes_card.item_uis[0]
	var target := _ui.clothes_card.item_uis[1]
	_check(source.item == foreign and _ui.clothes_card.item_uis[0].item == apple, "两个真实界面的同下标来源成立")
	_check(not target._can_drop_data(Vector2.ZERO, source.make_drag_data()), "不同动作上下文的卡片不能跨界面放入子槽")
	target._drop_data(Vector2.ZERO, source.make_drag_data())
	_ui.handle_item_ui_dropped(target, source.make_drag_data())
	var outside := _ui.get_global_transform().affine_inverse() * (_ui.equip_area.get_global_rect().end + Vector2(100, 100))
	_check(not _ui._can_drop_data(outside, source.make_drag_data()), "不同上下文来源不能触发目标玩家丢弃")
	_ui._drop_data(outside, source.make_drag_data())
	_check(clothes.slots[0] == apple and clothes.slots[1] == null and ItemTestWorld.parent(apple) == null \
		and source.item == foreign and ItemTestWorld.parent(foreign) == null, "拒绝后双方物品身份、位置和槽位保持")
	var own_source := _ui.clothes_card.item_uis[0]
	_check(target._can_drop_data(Vector2.ZERO, own_source.make_drag_data()), "同一上下文内真实卡片仍可移动")
	target._drop_data(Vector2.ZERO, own_source.make_drag_data())
	_check(clothes.slots[0] == null and clothes.slots[1] == apple, "允许的移动仍操作原物品对象")

func _case_contract_nested(extract_child: bool) -> void:
	var backpack := _create(load("res://item/res/gear/mountain_backpack.tres").id) as Gear
	var bag := _create(ItemTestIds.PROJECT_BAG) as Gear
	var rope := _create(ItemTestIds.PROJECT_ROPE)
	bag.set_slot(0, rope)
	_check(_inventory.put_to_inventory(backpack) and _inventory.put_to_slot(bag, [backpack]), "嵌套备用袋完整入库")
	_check(_inventory.has_space_for(rope) and _inventory.store_item(rope) and _inventory.put_to_inventory(rope), "已持有的嵌套内容重复存放幂等")
	_check(bag.slots[0] == rope and not backpack.slots.has(rope) \
		and _inventory.count_item(ItemTestIds.PROJECT_ROPE) == 1, "同一内容物只在容器树中出现一次")
	var receiver := _add_player(Vector2(300, 300))
	var transferred: Item = rope if extract_child else bag
	_inventory.drop_to_world(transferred)
	_check(PlayerInventory.get_inventory_owner(transferred) == null, "递归脱离后释放转出物归属")
	if extract_child:
		_check(bag.slots[0] == null and _inventory.count_item(ItemTestIds.PROJECT_ROPE) == 0, "显式取出解除嵌套来源引用")
	else:
		_check(PlayerInventory.get_inventory_owner(rope) == null and _inventory.find_item(ItemTestIds.PROJECT_ROPE) == null,
			"整袋落地同时释放全部嵌套内容")
	var receiver_store := receiver.inventory.store_item(transferred)
	_check(receiver_store, "接收方可接收完整合法转出树")
	_player.free()
	_check((transferred != null and not ItemTestWorld.removed(transferred)) and (rope != null and not ItemTestWorld.removed(rope)) \
		and PlayerInventory.get_inventory_owner(rope) == receiver.inventory, "发送方释放不破坏接收方内容物")
	if not extract_child:
		_check(bag.slots[0] == rope, "合法交接保留嵌套内容身份")
	print("CONTRACT_NESTED extract_child=%s receiver_store=%s rope_alive=%s" % [extract_child, receiver_store, (rope != null and not ItemTestWorld.removed(rope))])

func _case_contract_invalid_tree() -> void:
	var bag := _create(ItemTestIds.PROJECT_BAG) as Gear
	var rope := _create(ItemTestIds.PROJECT_ROPE)
	bag.slots[0] = bag
	_check(not _inventory.store_item(bag) and PlayerInventory.get_inventory_owner(bag) == null, "循环容器原子拒绝且不登记部分归属")
	bag.slots[0] = rope
	bag.slots[1] = rope
	_check(not _inventory.store_item(bag) and PlayerInventory.get_inventory_owner(rope) == null, "重复内容引用原子拒绝")
	bag.slots[1] = null
	var other := _add_player(Vector2(300, 300))
	_check(other.inventory.store_item(rope), "建立外部库存内容归属")
	_check(not _inventory.store_item(bag) and PlayerInventory.get_inventory_owner(bag) == null \
		and PlayerInventory.get_inventory_owner(rope) == other.inventory, "异主内容不会留下部分恢复树")
	bag.slots.fill(null)

func _case_contract_loaded_ammo() -> void:
	var weapon := _create(PROJECT_AK_74) as RangedWeapon
	var ammo := _create(ItemTestIds.PROJECT_545_AMMO, 5) as NumberItem
	_check(_inventory.store_item(weapon) and _inventory.store_item(ammo), "弹仓归属回归入库")
	weapon.round = _create(ItemTestIds.PROJECT_545_AMMO, 5) as NumberItem
	var round := weapon.round
	_check(_inventory.has_space_for(round) and _inventory.store_item(round) and weapon.round == round,
		"已装弹药属于同一树，重复存放不复制或取出")
	_check(_inventory.count_item(ItemTestIds.PROJECT_545_AMMO) == 5, "数量查询仍不包含弹仓")
	_inventory.drop_to_world(round)
	_check(weapon.round == null and ItemTestWorld.parent(round) == _host \
		and PlayerInventory.get_inventory_owner(round) == null, "显式脱离弹仓清除原引用及归属")

func _case_contract_builtin_slot() -> void:
	var built_in := _inventory.equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT] as Gear
	var rag := _create(ItemTestIds.PROJECT_RAG)
	_check(_inventory.store_item(rag) and built_in.slots[0] == rag, "物品进入玩家自带槽")
	_inventory.drop_to_world(rag)
	_check(built_in.slots[0] == null and _inventory.find_item(ItemTestIds.PROJECT_RAG) == null \
		and PlayerInventory.get_inventory_owner(rag) == null and ItemTestWorld.parent(rag) == _host,
		"自带槽与其它容器同样完整脱离引用和归属")
	var knife := _create(ItemTestIds.PROJECT_ARMY_KNIFE)
	_check(_inventory.store_item(knife) and built_in.slots[0] == knife, "自带槽可重新存放刀")
	InventoryTestInput.equip(_inventory, knife)
	_check(built_in.slots[0] == null and _inventory.equipment_slots[PlayerInventory.EquipmentType.MELEE_WEAPON] == knife,
		"从自带槽装备刀只保留一份引用")
	_check(_inventory.put_to_inventory(_create(load("res://item/res/melee_weapon/hatchet.tres").id)), "换用手斧")
	_check(built_in.slots[0] == knife and ItemTestWorld.parent(knife) == null \
		and _inventory.count_item(ItemTestIds.PROJECT_ARMY_KNIFE) == 1, "替换近战装备后刀仍回到唯一自带槽")

func _case_contract_knife(project_item_id: int, durability: float, location: String) -> void:
	_check(_inventory.put_to_inventory(_create(ItemTestIds.PROJECT_BAG)), "建立制箭库存容量")
	var sticks := _create(ItemTestIds.PROJECT_WOOD_STICKS, 4) as NumberItem
	var knife := _create(project_item_id) as DurabilityItem
	_check(_inventory.store_item(sticks) and _inventory.store_item(knife), "制箭原料和刀进入实际库存")
	if location == "equipped":
		InventoryTestInput.equip(_inventory, knife)
	elif location == "ground":
		_inventory.drop_to_world(knife)
	var old_options := _ui.item_actions.create_crafting_options(sticks, knife) if location == "ground" \
		else _ui.item_actions.create_crafting_options(knife, sticks)
	_check(old_options.size() == 1, "健康刀先产生实际配方动作")
	if old_options.is_empty():
		return
	knife.durability = durability
	var ground_knife := ItemTestWorld.find(knife) if location == "ground" else null
	if location == "ground":
		_check(ground_knife != null, "地面制箭夹具必须具有真实刀节点")
	var before_durability := knife.durability
	var allowed := location != "equipped" or durability > 0.0
	var expected_recipes := 1 if allowed else 0
	_check(_ui.item_actions.get_recipes(knife, sticks).size() == expected_recipes \
		and _ui.item_actions.get_recipes(sticks, knife).size() == expected_recipes,
		"两种原料顺序均仅在刀已装备时检查正耐久")
	old_options[0].action.call()
	_player.status.tick(5.0)
	await _frames(2)
	if not allowed:
		_check(sticks.number == 4 and _inventory.count_item(ItemTestIds.PROJECT_CRAFTED_ARROW) == 0, "保存动作执行时拒绝断刀且不消费木棍")
	else:
		_check(_inventory.count_item(ItemTestIds.PROJECT_WOOD_STICKS) == 0 \
			and _inventory.count_item(ItemTestIds.PROJECT_CRAFTED_ARROW) == 4, "未装备断刀或已装备健康刀处理选中整堆")
	var expected_alive := location != "ground" or durability >= 12.0
	_check((knife != null and not ItemTestWorld.removed(knife)) == expected_alive, "地面刀只有扣减量大于原耐久才销毁，恰好归零保留")
	if not expected_alive:
		_check(ItemTestWorld.parent(knife) == null and not is_instance_valid(ground_knife), "耗尽地面刀节点离开原容器并实际释放")
	if (knife != null and not ItemTestWorld.removed(knife)):
		_near(knife.durability, maxf(0.0, durability - 12.0) if allowed else durability, "每支自制箭扣三点刀耐久并夹到零")
		if location == "ground":
			_check(ItemTestWorld.parent(knife) == _host and PlayerInventory.get_inventory_owner(knife) == null, "保留的地面刀仍在原物品容器")
		else:
			_check(_inventory.find_item(project_item_id) == knife and PlayerInventory.get_inventory_owner(knife) == _inventory,
				"库存刀和已装备刀保留原工具身份与归属")
	old_options[0].action.call()
	_check(_inventory.count_item(ItemTestIds.PROJECT_CRAFTED_ARROW) == (4 if allowed else 0), "完成或刀释放后重复旧动作不重复产箭")
	print("CONTRACT_KNIFE=%s location=%s before=%.1f after=%s alive=%s arrows=%d" % [
		_describe(project_item_id), location, before_durability, str(knife.durability) if (knife != null and not ItemTestWorld.removed(knife)) else "freed",
		(knife != null and not ItemTestWorld.removed(knife)), _inventory.count_item(ItemTestIds.PROJECT_CRAFTED_ARROW)])

func _case_saved_knife_location(project_item_id: int) -> void:
	_check(_inventory.put_to_inventory(_create(ItemTestIds.PROJECT_BAG)), "保存制箭动作回归建立容量")
	var sticks := _create(ItemTestIds.PROJECT_WOOD_STICKS, 4) as NumberItem
	var knife := _create(project_item_id) as DurabilityItem
	_check(_inventory.store_item(sticks) and _inventory.store_item(knife), "保存动作的原料入库")
	knife.durability = 0.0
	var stored_options := _ui.item_actions.create_crafting_options(knife, sticks)
	_check(stored_options.size() == 1, "未装备的零耐久刀可查询制箭动作")
	if stored_options.is_empty():
		return
	InventoryTestInput.equip(_inventory, knife)
	stored_options[0].action.call()
	var equipped_rejected := sticks.number == 4 and _inventory.count_item(ItemTestIds.PROJECT_CRAFTED_ARROW) == 0
	_check(equipped_rejected, "动作保存后装备断刀，执行按当前位置拒绝")
	knife.durability = 37.0
	var equipped_options := _ui.item_actions.create_crafting_options(sticks, knife)
	_check(equipped_options.size() == 1, "已装备健康刀可查询动作")
	if equipped_options.is_empty():
		return
	knife.durability = 0.0
	_inventory.drop_to_world(knife)
	_check(_inventory.put_to_slot(knife), "保存动作后把断刀收回库存子槽")
	equipped_options[0].action.call()
	_player.status.tick(5.0)
	_check(_inventory.count_item(ItemTestIds.PROJECT_CRAFTED_ARROW) == 4 \
		and _inventory.find_item(project_item_id) == knife and knife.durability == 0.0,
		"执行时已回到库存的断刀允许整堆制作且保留工具")
	print("CONTRACT_SAVED_KNIFE=%s equipped_rejected=%s stored_arrows=%d durability=%.1f" % [
		_describe(project_item_id), equipped_rejected, _inventory.count_item(ItemTestIds.PROJECT_CRAFTED_ARROW), knife.durability])

func _case_contract_observer() -> void:
	var building := _add_building()
	var second := _add_player(building.to_global(Vector2(0, -90)))
	await _frames()
	_near(building.get_node("Outside").self_modulate.a, 0.25, "第二个玩家进入屋后区域，无需注入观察者")
	_player.global_position = building.to_global(Vector2(10, -20))
	await _frames()
	_near(building.get_node("Outside").self_modulate.a, 0.0, "任一玩家在室内时隐藏屋顶")
	_player.free()
	_near(building.get_node("Outside").self_modulate.a, 0.25, "室内玩家释放后保留屋后玩家的淡出")
	second.free()
	_near(building.get_node("Outside").self_modulate.a, 1.0, "最后一个区域玩家释放后恢复屋顶")
	var replacement := _add_player(building.to_global(Vector2(10, -20)))
	await _frames()
	_near(building.get_node("Outside").self_modulate.a, 0.0, "运行期新增玩家仍触发区域信号")
	_host.remove_child(replacement)
	_near(building.get_node("Outside").self_modulate.a, 1.0, "玩家离树立即恢复屋顶")
	_host.add_child(replacement)
	await _frames()
	_near(building.get_node("Outside").self_modulate.a, 0.0, "玩家重入恢复室内状态")


func _case_contract_opacity() -> void:
	var building := _add_building()
	var roof := building.get_node("Outside") as Sprite2D
	var floor := building.get_node("Inside") as Sprite2D
	var door := building.get_node("Door") as Door
	_player.global_position = building.to_global(Vector2(51, 25))
	await _frames()
	_check(roof.self_modulate.a == 1.0 and floor.self_modulate.a == 1.0 and door.self_modulate.a == 1.0, "屋前全部可见")
	var exterior_door := door.self_modulate.a
	_player.global_position = building.to_global(Vector2(0, -90))
	await _frames()
	_check(roof.self_modulate.a == 0.25 and floor.self_modulate.a == 1.0 and door.self_modulate.a == 1.0, "屋后仅屋顶四分之一透明度，地板和门完全可见")
	var behind_roof := roof.self_modulate.a
	_player.global_position = building.to_global(Vector2(10, -20))
	await _frames()
	_check(roof.self_modulate.a == 0.0 and floor.self_modulate.a == 1.0 and door.self_modulate.a == 0.25, "室内屋顶隐藏，地板完全可见，门四分之一透明度")
	var interior_roof := roof.self_modulate.a
	var interior_door := door.self_modulate.a
	var interior_floor := floor.self_modulate.a
	_player.global_position = building.to_global(Vector2(51, 25))
	await _frames()
	_check(roof.self_modulate.a == 1.0 and floor.self_modulate.a == 1.0 and door.self_modulate.a == 1.0, "退出全部恢复")
	print("CONTRACT_OPACITY exterior_door=%.2f behind_roof=%.2f interior_roof=%.2f interior_door=%.2f floor=%.2f" % [
		exterior_door, behind_roof, interior_roof, interior_door, interior_floor])

func _case_contract_world_binding() -> void:
	var first := await _load_world(1)
	var second := await _load_world(2)
	second.position = Vector2(40000, 0)
	var first_building: Building = first._buildings[0]
	var second_building: Building = second._buildings[0]
	first.player.global_position = _roof_position(first_building, false)
	second.player.global_position = second.to_global(first.to_local(_roof_position(first_building, true)))
	await _frames()
	_near(first_building.get_node("Outside").self_modulate.a, 1.0, "远处第二世界的玩家不影响第一世界屋顶")
	first.player.global_position = _roof_position(first_building, true)
	second.player.global_position = _roof_position(second_building, false)
	await _frames()
	_near(first_building.get_node("Outside").self_modulate.a, 0.25, "第一世界玩家进入屋后实际淡出")
	_near(second_building.get_node("Outside").self_modulate.a, 1.0, "第一世界淡出不影响第二世界屋顶")
	second.player.global_position = _roof_position(second_building, true)
	first.player.global_position = _roof_position(first_building, false)
	await _frames()
	_near(first_building.get_node("Outside").self_modulate.a, 1.0, "第一世界玩家离开恢复屋顶")
	_near(second_building.get_node("Outside").self_modulate.a, 0.25, "第二世界玩家独立触发实际淡出")
	second.player.global_position = _roof_position(second_building, false)
	first.player.free()
	var replacement := load(PLAYER_SCENE).instantiate() as Player
	first.entities.add_child(replacement)
	replacement.set_physics_process(false)
	replacement.status.process_mode = Node.PROCESS_MODE_DISABLED
	var camera := replacement.get_node("Camera2D") as Camera2D
	camera.enabled = false
	camera.limit_right = 50
	camera.limit_bottom = 50
	replacement.global_position = _roof_position(first_building, true)
	first.bind_player(replacement)
	await _frames()
	_check(first.player == replacement and first.status_ui.status == replacement.status and first.inventory_ui.player == replacement,
		"重建玩家后公开绑定同步状态、库存界面和世界观察者")
	_check(first_building.roof_zone.has_players() and not second_building.roof_zone.has_players(), "新增玩家进入所属世界区域，不影响远处世界")
	_near(first_building.get_node("Outside").self_modulate.a, 0.25, "替换玩家实际淡出所属屋顶")
	_near(second_building.get_node("Outside").self_modulate.a, 1.0, "替换玩家不改变远处世界透明度")
	var map_pixels := WorldGrid.SIZE_IN_BLOCKS * WorldGrid.BLOCK_PX
	_check(camera.limit_left == 0 and camera.limit_top == 0 and camera.limit_right == map_pixels and camera.limit_bottom == map_pixels,
		"重建玩家同时配置所属地图相机边界")
	first.bind_player(null)
	_check(first.status_ui.status == null and first.inventory_ui.player == null , "世界解绑清理状态与库存界面入口")

func _case_contract_debug_world() -> void:
	var debug_world := load("res://test/tilemap_test.tscn").instantiate() as Node2D
	debug_world.get_node("Ground").map_seed = 1
	_host.add_child(debug_world)
	await _frames()
	var observer := debug_world.get_node("Player") as Player
	observer.set_physics_process(false)
	observer.status.process_mode = Node.PROCESS_MODE_DISABLED
	var ground := debug_world.get_node("Ground") as Ground
	var buildings := 0
	var target: Building
	for node in ground.locations_root.find_children("*", "", true, false):
		if node is Building:
			buildings += 1
			if target == null:
				target = node
			_check(not node.is_processing(), "无界面调试场景建筑无持续处理")
	_check(buildings > 0, "调试场景实际生成建筑，观察者回归非空")
	if target != null:
		observer.global_position = _roof_position(target, true)
		await _frames()
		_near(target.get_node("Outside").self_modulate.a, 0.25, "实际调试玩家进入屋后使屋顶淡出")
		observer.global_position = _roof_position(target, false)
		await _frames()
		_near(target.get_node("Outside").self_modulate.a, 1.0, "实际调试玩家离开恢复屋顶")

func _roof_position(building: Building, inside: bool) -> Vector2:
	var bounds := building.roof_zone.bounds_rect()
	return building.roof_zone.to_global(Vector2(bounds.get_center().x, bounds.position.y + (10.0 if inside else -10.0)))

func _case_spatial_player_body_bounds() -> void:
	var collision := _player.get_node("HeatProbe/Shape") as CollisionShape2D
	var rectangle := collision.shape as RectangleShape2D
	_check(rectangle != null and rectangle.size == Vector2(2, 2), "位置探测器为脚下 2×2 矩形")
	var bounds := collision.transform * Rect2(-rectangle.size * 0.5, rectangle.size)
	_check(bounds.is_equal_approx(Rect2(-2, -2, 2, 2)), "脚下探测器位于玩家原点左上")
	print("SPATIAL_PLAYER_SENSOR_BOUNDS=%s" % bounds)

func _case_spatial_roof_origin_edges() -> void:
	var building := _add_building()
	# 南缘落在室内范围；此例隔离屋顶检测，室内真实行为另由 gameplay_contract_observers_roof_floor_door_opacity 验证。
	building.interior_zone.set_deferred("monitoring", false)
	await _frames()
	var bounds := building.roof_zone.transform * building.roof_zone.bounds_rect()
	var positions := [Vector2(bounds.get_center().x, bounds.position.y - 1), Vector2(bounds.get_center().x, bounds.position.y + 1),
		Vector2(bounds.get_center().x, bounds.end.y - 1), Vector2(bounds.get_center().x, bounds.end.y + 1),
		Vector2(bounds.position.x - 1, bounds.get_center().y), Vector2(bounds.position.x + 1, bounds.get_center().y),
		Vector2(bounds.end.x - 1, bounds.get_center().y), Vector2(bounds.end.x + 1, bounds.get_center().y),
		bounds.position + Vector2.ONE, bounds.end - Vector2.ONE]
	for point in positions:
		_player.global_position = building.to_global(point)
		await _frames()
		var expected := 0.25 if bounds.has_point(point) else 1.0
		_near(building.get_node("Outside").self_modulate.a, expected, "屋顶旧原点矩形边界内外 1 px：%s" % point)
		print("SPATIAL_ROOF_EDGE point=%s expected=%.2f actual=%.2f" % [point, expected, building.get_node("Outside").self_modulate.a])

func _case_spatial_fader_origin_edges() -> void:
	var fader := _add_heli(_host, Vector2(500, 500))
	var center := (fader._left + fader._right) * 0.5
	var positions := [Vector2(center, fader._threshold_y - 1), Vector2(center, fader._threshold_y + 1),
		Vector2(fader._left - 1, fader._threshold_y - 10), Vector2(fader._left + 1, fader._threshold_y - 10),
		Vector2(fader._right - 1, fader._threshold_y - 10), Vector2(fader._right + 1, fader._threshold_y - 10)]
	for point in positions:
		_player.global_position = point
		await _frames()
		var expected := 0.4 if point.x >= fader._left and point.x <= fader._right and point.y < fader._threshold_y else 1.0
		_fader_alpha(fader, expected, "残骸旧原点边界内外 1 px：%s" % point)
		print("SPATIAL_FADER_EDGE point=%s expected=%.2f actual=%.2f" % [point, expected, fader._sprites[0].self_modulate.a])

func _case_contract_world_reentry() -> void:
	var world := await _load_world(1)
	var item := _create(ItemTestIds.PROJECT_ROPE)
	_check(world.player.inventory.store_item(item), "重入回归持有实际物品")
	var original_position := world.player.global_position
	var ground := world.ground
	var first_building: Building = world._buildings[0]
	var startup := world.startup_ms
	var ready_events := [0]
	world.world_ready.connect(func() -> void: ready_events[0] += 1)
	world.inventory_ui.visible = true
	_host.remove_child(world)
	await _frames(2)
	_host.add_child(world)
	await _frames()
	_check(world.is_world_ready and world.player.can_control(), "就绪主场景重新入树仍可操作")
	_check(world.player.global_position == original_position and world.player.inventory.find_item(ItemTestIds.PROJECT_ROPE) == item,
		"重入保留位置和库存对象")
	_check(world.ground == ground and world._buildings[0] == first_building and world.startup_ms == startup and ready_events[0] == 0,
		"重入不重新生成、不重复首次就绪、不重置启动记录")
	_check(world.inventory_ui.visible and not world.player.state_machine.combat_input_enabled, "回树重新建立可见库存界面的锁")
	world.inventory_ui._input(_action(&"toggle_inventory"))
	_check(world.player.state_machine.combat_input_enabled, "关闭回树界面可正常释放战斗锁")
	print("CONTRACT_WORLD_REENTRY ready=%s can_control=%s inventory_preserved=%s ready_events=%d" % [
		world.is_world_ready, world.player.can_control(), world.player.inventory.find_item(ItemTestIds.PROJECT_ROPE) == item, ready_events[0]])

func _add_heli(parent: Node2D, at_position: Vector2) -> BehindFader:
	var heli := load(HELI_CRASH_SCENE).instantiate() as Node2D
	heli.position = at_position
	parent.add_child(heli)
	return heli.get_node("BehindFader") as BehindFader

func _fader_alpha(fader: BehindFader, expected: float, message: String) -> void:
	for sprite_path in fader.targets:
		_near(fader.get_node(sprite_path).self_modulate.a, expected, message)

func _behind_fader(fader: BehindFader) -> Vector2:
	return Vector2((fader._left + fader._right) * 0.5, fader._threshold_y - 10.0)

func _case_fader_observer() -> void:
	var fader := _add_heli(_host, Vector2(500, 500))
	await _frames(2)
	_check(not fader.has_players() and not fader.is_processing(), "无人进入的残骸区域保持不透明且无逐帧处理")
	var observer := _add_player(_behind_fader(fader))
	await _frames()
	_fader_alpha(fader, 0.4, "第二个玩家进入区域后两个残骸贴图同时淡出")
	observer.global_position.y = fader._threshold_y + 10.0
	await _frames()
	_fader_alpha(fader, 1.0, "玩家到前方恢复贴图")
	_player.global_position = _behind_fader(fader)
	observer.global_position = _behind_fader(fader)
	await _frames()
	_fader_alpha(fader, 0.4, "两个区域玩家同时在后方")
	_player.global_position.y = fader._threshold_y + 10.0
	await _frames()
	_fader_alpha(fader, 0.4, "一个玩家离开时另一个仍保持淡出")
	_host.remove_child(observer)
	_fader_alpha(fader, 1.0, "最后一个区域玩家离树立即恢复贴图")
	_host.add_child(observer)
	await _frames()
	_fader_alpha(fader, 0.4, "玩家重入自动恢复淡出")
	observer.free()
	_fader_alpha(fader, 1.0, "实际释放最后一个玩家立即恢复贴图")
	_player.global_position = _behind_fader(fader) - Vector2(0, 1000)
	await _frames()
	_fader_alpha(fader, 0.4, "远处北侧也保留原有水平带淡出范围")
	var pending_heli := load(HELI_CRASH_SCENE).instantiate() as Node2D
	pending_heli.position = Vector2(800, 800)
	_host.add_child(pending_heli)
	var pending_fader := pending_heli.get_node("BehindFader") as BehindFader
	_player.global_position = _behind_fader(pending_fader)
	await _frames()
	_fader_alpha(pending_fader, 0.4, "运行期新增组件无需世界遍历即可处理重叠玩家")
	_check(not fader.is_processing() and not pending_fader.is_processing(), "组件不运行逐帧坐标判断")


func _case_world_fader_binding() -> void:
	var first := await _load_world(1, 0, true)
	var first_fader := first.entities.get_node("HeliCrash/BehindFader") as BehindFader
	var second := await _load_world(2)
	second.position = Vector2(40000, 0)
	var second_fader := _add_heli(second.ground.locations_root, Vector2(500, 500))
	first.player.global_position = _behind_fader(first_fader)
	second.player.global_position = _behind_fader(second_fader) + Vector2(0, 20)
	await _frames()
	_fader_alpha(first_fader, 0.4, "第一世界玩家在残骸后方")
	_fader_alpha(second_fader, 1.0, "第二世界玩家在残骸前方")
	first.player.free()
	_fader_alpha(first_fader, 1.0, "所属区域玩家销毁时恢复")
	var replacement := load(PLAYER_SCENE).instantiate() as Player
	first.entities.add_child(replacement)
	replacement.set_physics_process(false)
	replacement.status.process_mode = Node.PROCESS_MODE_DISABLED
	replacement.get_node("Camera2D").enabled = false
	replacement.global_position = _behind_fader(first_fader)
	first.bind_player(replacement)
	await _frames()
	_fader_alpha(first_fader, 0.4, "替换玩家进入区域无需重新注入组件")
	_fader_alpha(second_fader, 1.0, "替换玩家不影响远处世界区域")
	_host.remove_child(first)
	await _frames(2)
	_host.add_child(first)
	await _frames()
	_fader_alpha(first_fader, 0.4, "整个世界重入自动重建区域重叠状态")
	replacement.global_position.y = first_fader._threshold_y + 20.0
	await _frames()
	_fader_alpha(first_fader, 1.0, "重入后的玩家离开区域恢复外观")
	first.bind_player(null)
	_check(first.player == null and second.player != null, "世界解绑界面不影响另一世界")


func _case_world_rejects_player() -> void:
	var world := await _load_world(1)
	var original := world.player
	var building: Building = world._buildings[0]
	original.global_position = _roof_position(building, true)
	await _frames()
	_near(building.get_node("Outside").self_modulate.a, 0.25, "拒绝绑定前原玩家在屋后实际淡出")
	var foreign := _add_player(Vector2(100, 100))
	var queued := _add_player(Vector2(200, 200))
	queued.reparent(world.entities)
	queued.queue_free()
	_take_engine_errors()
	var warning_count := 0
	for candidate in [foreign, queued]:
		world.bind_player(candidate)
		for event in _log.take_events():
			if event.type == Logger.ERROR_TYPE_WARNING and "bind_player" in event.message:
				warning_count += 1
			elif event.type != Logger.ERROR_TYPE_WARNING:
				_check(false, "非法绑定探针产生引擎错误：" + event.message)
	_check(warning_count == 2, "跨世界和排队删除玩家的绑定拒绝都给出可诊断警告")
	var preserved := world.player == original and world.inventory_ui.player == original \
		and world.status_ui.status == original.status and original.inventory.world_root == world
	_check(preserved, "拒绝绑定不改变已有玩家、两个界面或库存边界")
	await _frames()
	_near(building.get_node("Outside").self_modulate.a, 0.25, "拒绝非法绑定后原玩家仍使屋顶淡出")
	original.global_position = _roof_position(building, false)
	await _frames()
	_near(building.get_node("Outside").self_modulate.a, 1.0, "拒绝绑定后原玩家离开仍恢复屋顶")
	world.bind_player(null)
	_check(world.player == null and world.inventory_ui.player == null and world.status_ui.status == null, "显式 null 解绑仍可接受")
	print("CONTRACT_BIND_REJECT warnings=%d bindings_preserved=%s null_unbound=%s" % [warning_count, preserved, world.player == null])

func _case_world_child_scene_binding() -> void:
	var world := await _load_world(1)
	var player := world.player
	var original_position := player.global_position
	player.status.health = 47.0
	var item := _create(ItemTestIds.PROJECT_ROPE)
	_check(player.inventory.store_item(item), "同 World 子场景回归持有实际物品")
	var child_scene := Node2D.new()
	child_scene.name = "ActiveChildSceneFixture"
	world.add_child(child_scene)
	var child_entities := Node2D.new()
	child_entities.add_to_group(&"entities_root")
	child_scene.add_child(child_entities)
	player.reparent(child_entities)
	world.ground.process_mode = Node.PROCESS_MODE_DISABLED
	world.entities.process_mode = Node.PROCESS_MODE_DISABLED
	world.ground.hide()
	world.entities.hide()
	world.bind_player(player)
	player.inventory.world_root = child_scene
	player.item_drop_target.container = child_entities
	var camera := player.get_node("Camera2D") as Camera2D
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = 960
	camera.limit_bottom = 720
	camera.reset_smoothing()
	camera.force_update_scroll()
	var child_bounds := Vector4(camera.limit_left, camera.limit_top, camera.limit_right, camera.limit_bottom)
	var ui_processing := world.inventory_ui.can_process() and world.status_ui.can_process()
	_check(world.player == player and world.is_ancestor_of(player) and ui_processing \
		and world.status_ui.is_visible_in_tree(), "只暂停地表时，同 World 子场景玩家与两个 UI 仍有效")
	_check(not world.ground.can_process() and not world.entities.can_process() and player.can_process(), "处理停用仅覆盖地表分支")
	_check(child_bounds == Vector4(0, 0, 960, 720), "子场景绑定完成后配置自身像素相机边界")
	world.inventory_ui._input(_action(&"toggle_inventory"))
	_check(world.inventory_ui.visible and not player.state_machine.combat_input_enabled, "地表暂停期间仍可打开背包")
	world.inventory_ui._input(_action(&"toggle_inventory"))
	_check(not world.inventory_ui.visible and player.state_machine.combat_input_enabled, "子场景背包可以关闭并释放 UI 锁")
	player.inventory.drop_to_world(item)
	var child_drop := ItemTestWorld.parent(item) == child_entities
	_check(child_drop, "子场景的物品挂点接收掉落，不投到暂停的地表")
	_check(player.inventory.store_item(item), "子场景物品可收回原库存")
	player.reparent(world.entities)
	player.global_position = original_position
	world.ground.process_mode = Node.PROCESS_MODE_INHERIT
	world.entities.process_mode = Node.PROCESS_MODE_INHERIT
	world.ground.show()
	world.entities.show()
	world.bind_player(player)
	_check(player.inventory.world_root == world and player.inventory.find_item(ItemTestIds.PROJECT_ROPE) == item \
		and player.status.health == 47.0 and player.global_position == original_position, "返回地表保留状态、库存身份和返回位置")
	_check(camera.limit_left == 0 and camera.limit_top == 0 and camera.limit_right == 16320 and camera.limit_bottom == 16320,
		"返回地表显式重绑恢复地图相机边界")
	print("CONTRACT_CHILD_SCENE ui_processing=%s drop_in_child=%s child_bounds=%s return_world_root=%s" % [
		ui_processing, child_drop, child_bounds, player.inventory.world_root == world])

func _case_contract_unbind() -> void:
	var ui := load(STATUS_UI_SCENE).instantiate() as StatusUI
	_ui.get_parent().add_child(ui)
	_player.status.health = 12.0
	_player.status.is_bleeding = true
	_player.status.is_sick = true
	_player.status.start_vitamins(10.0)
	ui.setup(_player.status)
	_check(ui.get_node("HealthPanel/BleedingIcon").visible and ui.get_node("HealthPanel/SickIcon").visible \
		and not ui.get_node("HealthPanel/RestoreIcon").visible, "异常状态图标显示且健康门控禁止恢复")
	var old_status := _player.status
	_player.free()
	_check(not is_instance_valid(old_status), "旧状态已实际释放")
	ui.setup(null)
	ui.setup(null)
	_check(ui.status == null and not ui.get_node("HealthPanel/BleedingIcon").visible \
		and not ui.get_node("HealthPanel/SickIcon").visible and not ui.get_node("HealthPanel/RestoreIcon").visible,
		"实际释放后空绑定清除全部图标")
	for panel_name in ["HealthPanel", "ThirstPanel", "HungerPanel", "TemperaturePanel"]:
		var panel := ui.get_node(panel_name)
		_check(not panel.visible and panel.get_node("Bar").value == 0.0, "无绑定面板采用明确空展示")
	var replacement := _add_player(Vector2(300, 300))
	ui.setup(replacement.status)
	_check(ui.get_node("HealthPanel").visible and ui.get_node("HealthPanel/Bar").value == 100.0,
		"空绑定之后可恢复新玩家展示")
