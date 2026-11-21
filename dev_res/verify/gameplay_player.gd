extends Node

const Support = preload("res://dev_res/verify/verify_support.gd")
const SLOTS := PlayerInventory.EquipmentType
const PROJECT_GUNS := {SLOTS.MAIN_WEAPON: ItemTestIds.PROJECT_M4_CARBINE, SLOTS.PISTOL: ItemTestIds.PROJECT_PM}

class TraceState:
	extends State
	var trace: Array
	var allowed := true
	func setup(context: Node) -> void:
		trace = context.get_meta(&"trace")
	func can_enter() -> bool:
		return allowed
	func enter(params: Dictionary) -> void:
		trace.append([str(name), "enter", params.duplicate()])
	func exit() -> void:
		trace.append([str(name), "exit"])

class FreedActorArea:
	extends InteractionArea
	var hook_calls := 0
	func _on_interact(actor: Node) -> void:
		hook_calls += 1
		super(actor)

class FreedActorChop:
	extends ChopInteraction
	var hook_calls := 0
	func _on_interact(actor: Node) -> void:
		hook_calls += 1
		super(actor)

class FreedActorPump:
	extends PumpInteraction
	var hook_calls := 0
	func _on_interact(actor: Node) -> void:
		hook_calls += 1
		super(actor)

class FreedActorSearch:
	extends SearchableInteraction
	var hook_calls := 0
	func _on_interact(actor: Node) -> void:
		hook_calls += 1
		super(actor)

var _host: Node2D
var _player: Player
var _failed := false
var _created: Array[Item] = []

func run(args: Dictionary, engine_log: Support.EngineLog) -> Dictionary:
	var cases := {
		"shared_state_transitions": _state_transitions,
		"player_state_setup_idempotent": _state_setup,
		"player_state_rebind_actions": _state_rebind,
		"control_categories_sources": _control_sources,
		"control_weak_sources": _weak_sources,
		"speed_modifier_sources": _speed_sources,
		"control_category_physics": _category_physics,
		"control_interact_lock_manual_motion": _interact_lock_motion,
		"speed_zero_displacement": _zero_displacement,
		"inventory_weapon_switch_lock": _inventory_switch,
		"weapon_ground_rifle": _ground_weapon.bind(SLOTS.MAIN_WEAPON),
		"weapon_ground_pistol": _ground_weapon.bind(SLOTS.PISTOL),
		"weapon_ground_melee": _ground_melee,
		"weapon_invalid_ground_melee": _invalid_ground_melee,
		"weapon_ground_pickup_rebind": _pickup_rebind,
		"interaction_actor_freed_by_listener": _actor_freed_by_listener,
		"inventory_ground_card_combat_lock": _locked_ground_card,
		"inventory_interaction_pickup_combat_lock": _locked_interaction_pickup,
		"inventory_held_drop_combat_lock": _locked_held_drop,
		"weapon_empty_and_cooldown": _weapon_switch,
		"weapon_replaced_inventory_data": _inventory_data,
		"approach_selected_target": _selected_target,
		"approach_moving_and_origin_target": _moving_target,
		"approach_invalid_target": _invalid_target,
		"approach_stuck_timeout": _stuck_target,
		"approach_stuck_progress_boundary": _stuck_progress,
		"interaction_immediate_and_approach_order": _interaction_order,
		"approach_deferred_cancellation": _deferred_cancel,
		"interaction_input_debounce": _debounce,
		"player_death_state": _death,
		"paper_doll_and_scene_components": _paper_doll,
		"camera_shake_progress_and_cleanup": _camera_shake,
		"block_popup_motion_and_cleanup": _block_popup,
	}
	var count := 0
	var failures := 0
	for case_name in cases:
		if args.has("--case") and not args["--case"] in case_name:
			continue
		_failed = false
		_host = Node2D.new()
		_host.add_to_group(&"entities_root")
		get_tree().root.add_child(_host)
		_player = load("res://character/player/player.tscn").instantiate()
		_host.add_child(_player)
		_player.global_position = Vector2(500, 500)
		_player.set_physics_process(false)
		_player.status.set_physics_process(false)
		await cases[case_name].call()
		_host.queue_free()
		await _frames(4)
		_created.clear()
		for event in engine_log.take_events():
			if event.type != Logger.ERROR_TYPE_WARNING:
				_check(false, "ENGINE " + event.message)
		count += 1
		failures += int(_failed)
		print("CASE=player/%s RESULT=%s" % [case_name, "FAIL" if _failed else "PASS"])
	if count == 0:
		failures += 1
	return {"cases": count, "failed": failures}

func _first_melee_id() -> int:
	return ItemTestCatalog.table(&"melee").keys().min()

func _item(id: int) -> Item:
	var item := ItemCreator.create_item_from_id(id)
	_created.append(item)
	return item

func _area(position: Vector2) -> InteractionArea:
	var area := InteractionArea.new()
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 1.0
	shape.shape = circle
	area.add_child(shape)
	_host.add_child(area)
	area.global_position = position
	return area

func _state_transitions() -> void:
	var trace := []
	_host.set_meta(&"trace", trace)
	var machine := StateMachine.new()
	var first := TraceState.new()
	first.name = "First"
	var second := TraceState.new()
	second.name = "Second"
	machine.add_child(first)
	machine.add_child(second)
	_host.add_child(machine)
	machine.setup(_host)
	machine.setup(_host)
	_check(machine.transition_to(&"First", {"direction": Vector2.RIGHT}), "进入首状态")
	second.allowed = false
	_check(not machine.transition_to(&"Second") and trace.size() == 1, "拒绝切换没有退出副作用")
	second.allowed = true
	_check(machine.transition_to(&"Second", {"speed": 20.0}), "允许带参数切换")
	_check(trace == [["First", "enter", {"direction": Vector2.RIGHT}], ["First", "exit"], ["Second", "enter", {"speed": 20.0}]], "先退出再进入且参数保留")
	first.finished.emit(&"First")
	_check(machine.current == second, "旧状态完成信号不能触发切换")
	second.finished.emit(&"First")
	_check(machine.current == first and trace.size() == 5, "重复组装没有重复订阅")
	_check(not machine.transition_to(&"First"), "同状态默认不重启")
	_check(machine.transition_to(&"First", {}, true) and trace.size() == 7, "显式重启先退出再进入")

func _state_setup() -> void:
	var machine := _player.state_machine
	var current := machine.current
	machine.setup(_player)
	machine.setup(_player)
	_check(machine.current == current, "重复组装保留当前状态")
	machine.aim_held = true
	_player.locks.set_locked(_host, ControlLocks.COMBAT, true)
	_check(not machine.aim_held, "重复组装后状态机仍响应控制锁")
	_player.locks.remove_lock(_host)
	var replacement := load("res://character/player/player.tscn").instantiate() as Player
	_host.add_child(replacement)
	replacement.set_physics_process(false)
	replacement.status.set_physics_process(false)
	machine.setup(replacement)
	machine.aim_held = true
	_player.locks.set_locked(_host, ControlLocks.COMBAT, true)
	_check(machine.aim_held, "重新绑定后忽略旧玩家的锁")
	replacement.locks.set_locked(replacement, ControlLocks.COMBAT, true)
	_check(not machine.aim_held, "重新绑定后接收新玩家的锁")

func _control_sources() -> void:
	var first := Node.new()
	var second := Node.new()
	_host.add_child(first)
	_host.add_child(second)
	var locks := _player.locks
	locks.set_locked(first, ControlLocks.MOVE, true)
	locks.set_locked(second, ControlLocks.COMBAT | ControlLocks.INTERACT, true)
	_check(not locks.allows(ControlLocks.MOVE) and not locks.allows(ControlLocks.COMBAT) and locks.allows(ControlLocks.ITEMS), "分类互相独立")
	locks.remove_lock(first)
	_check(locks.allows(ControlLocks.MOVE) and not locks.allows(ControlLocks.COMBAT), "解锁一个来源保留其它来源")
	locks.set_locked(second, ControlLocks.ITEMS, true)
	_check(locks.allows(ControlLocks.COMBAT | ControlLocks.INTERACT) and not locks.allows(ControlLocks.ITEMS), "同来源替换分类")
	_player.set_input_enabled(false)
	locks.remove_lock(second)
	_check(not locks.allows(ControlLocks.ALL), "其它来源不能解除玩家总锁")
	_player.set_input_enabled(true)
	_check(locks.allows(ControlLocks.ALL), "全部来源释放恢复控制")

func _weak_sources() -> void:
	var source := Node.new()
	var changes := [0]
	_player.locks.changed.connect(func() -> void: changes[0] += 1)
	_player.state_machine.attack_held = true
	_player.locks.set_locked(source, ControlLocks.COMBAT, true)
	_check(not _player.state_machine.attack_held and changes[0] == 1, "锁变化清除持续输入且只发一次变化")
	_player.locks.set_locked(source, ControlLocks.COMBAT, true)
	_check(changes[0] == 1, "相同权限不重复通知")
	source.free()
	_check(_player.locks.allows(ControlLocks.COMBAT) and changes[0] == 2, "销毁来源自动释放且通知权限变化")
	_check(not _player.state_machine.attack_held, "恢复权限仍需新按下事件")

func _speed_sources() -> void:
	var first := Node.new()
	var second := Node.new()
	_host.add_child(first)
	_host.add_child(second)
	_player.set_speed_modifier(first, 10.0)
	_player.set_speed_modifier(second, -5.0)
	_check(is_equal_approx(_player.movement_speed(), 105.0), "不同来源加成按基础每秒100像素叠加")
	_player.set_speed_modifier(first, 20.0)
	_check(is_equal_approx(_player.movement_speed(), 115.0), "同来源替换而非重复叠加")
	first.free()
	_check(is_equal_approx(_player.movement_speed(), 95.0), "销毁来源不残留加成")
	_player.remove_speed_modifier(second)
	_check(is_equal_approx(_player.movement_speed(), 100.0), "解除全部来源恢复基础速度")

func _category_physics() -> void:
	var swings := [0]
	var shots := [0]
	_player.melee_attacker.swung.connect(func(_critical: bool) -> void: swings[0] += 1)
	_player.ranged_firer.fired.connect(func(_weapon: RangedWeapon, _pellets: int) -> void: shots[0] += 1)
	for initial in [PlayerState.IDLE, PlayerState.RUN, PlayerState.AIM]:
		_player.set_physics_process(false)
		_player.halt()
		_player.state_machine.attack_held = false
		_player.state_machine.aim_held = false
		if initial == PlayerState.AIM:
			var gun := _item(ItemTestIds.PROJECT_PM) as RangedWeapon
			_player.inventory.put_to_inventory(gun)
			_player.weapon_hands.set_held(SLOTS.PISTOL)
			var ammo := _item(ItemTestIds.PROJECT_9X18_AMMO) as NumberItem
			ammo.number = gun.get_resource().mag_size
			gun.reload(ammo)
			_player.state_machine.aim_held = true
		_player.state_machine.transition_to(initial, {}, true)
		_player.locks.set_locked(_host, ControlLocks.MOVE, true)
		var start := _player.global_position
		var before_swings: int = swings[0]
		var before_shots: int = shots[0]
		if initial != PlayerState.RUN:
			_player.state_machine._unhandled_input(_action(&"attack"))
		_player.set_physics_process(true)
		await _frames(8)
		_check(_player.global_position.is_equal_approx(start) and _player.velocity == Vector2.ZERO,
			"仅锁移动时 %s 没有实际位移" % initial)
		if initial == PlayerState.IDLE:
			_check(swings[0] > before_swings, "仅锁移动时 Idle 在真实物理帧挥击")
		elif initial == PlayerState.RUN:
			_check(_player.state_machine.current_name() == PlayerState.IDLE, "仅锁移动时 Run 在真实物理帧回 Idle")
		else:
			_check(shots[0] > before_shots, "仅锁移动时 Aim 在真实物理帧开火")
		print("LOCK_PHYSICS state=%s swings=%d shots=%d displacement=%.2f" %
			[initial, swings[0] - before_swings, shots[0] - before_shots, _player.global_position.distance_to(start)])
		_player.locks.remove_lock(_host)
	_player.locks.set_locked(_host, ControlLocks.COMBAT, true)
	var combat_events: int = swings[0] + shots[0]
	var start := _player.global_position
	Input.action_press(&"move_right")
	_player.state_machine._unhandled_input(_action(&"attack"))
	await _frames(24)
	_check(_player.global_position.x > start.x + 10.0 and _player.velocity.x > 0.0, "仅锁战斗仍能通过真实输入移动")
	_check(swings[0] + shots[0] == combat_events, "仅锁战斗拒绝挥击和开火")
	Input.action_release(&"move_right")
	_player.set_physics_process(false)

func _zero_displacement() -> void:
	for moving in [false, true]:
		for held in [false, true]:
			_player.remove_speed_modifier(_host)
			_player.halt()
			_player.state_machine.transition_to(PlayerState.IDLE, {}, true)
			_player.set_physics_process(true)
			if moving:
				Input.action_press(&"move_right")
				await _frames(24)
				_check(is_equal_approx(_player.velocity.x, 100.0), "零速前由真实物理输入达到基础速度")
			var prior := _player.velocity.length()
			_player.set_speed_modifier(_host, -_player.status.speed)
			if held:
				Input.action_press(&"move_right")
			else:
				Input.action_release(&"move_right")
			var start := _player.global_position
			await _frames(24)
			_check(_player.movement_speed() == 0.0 and _player.velocity == Vector2.ZERO,
				"有效零速清除存量速度：运动=%s 保持输入=%s" % [moving, held])
			_check(_player.global_position.is_equal_approx(start),
				"有效零速不产生真实位移：运动=%s 保持输入=%s" % [moving, held])
			_check(_player.state_machine.current_name() == PlayerState.IDLE, "零速状态机仍步进并回到 Idle")
			print("ZERO_SPEED_PHYSICS moving=%s held=%s prior=%.2f velocity=%.2f displacement=%.2f" %
				[moving, held, prior, _player.velocity.length(), _player.global_position.distance_to(start)])
			Input.action_release(&"move_right")
			_player.set_physics_process(false)

func _inventory_switch() -> void:
	_player.inventory.put_to_inventory(_item(PROJECT_GUNS[SLOTS.PISTOL]))
	var ui := _open_inventory()
	_player.state_machine._unhandled_input(_action(&"with_pistol"))
	_check(_player.weapon_hands.is_melee(), "打开真实背包后武器键被锁拒绝")
	ui.visible = false
	_player.state_machine._unhandled_input(_action(&"with_pistol"))
	_check(_player.weapon_hands.held_slot == SLOTS.PISTOL, "关闭背包后新的武器键生效")

func _open_inventory() -> InventoryUI:
	var ui := load("res://gui/inventory_ui.tscn").instantiate() as InventoryUI
	_host.add_child(ui)
	InventoryTestInput.bind_open_lock(ui)
	ui.setup(_player)
	ui.visible = true
	_check(ui.is_open and not _player.locks.allows(ControlLocks.COMBAT), "打开的背包对所示玩家施加战斗锁")
	return ui

func _ground_item(item: Item) -> WorldItem:
	var world_item := WorldItem.create(item)
	_host.add_child(world_item)
	world_item.global_position = _player.global_position
	return world_item

func _ground_weapon(slot: PlayerInventory.EquipmentType) -> void:
	var item := _item(PROJECT_GUNS[slot])
	_ground_item(item)
	await _frames(3)
	_player.detection_area.request_interaction()
	_check(_player.weapon_hands.held_slot == slot and _player.weapon_hands.held_item() == item, "从地面装备枪立即持有该枪")
	_player.state_machine.aim_held = true
	_player.state_machine.transition_to(PlayerState.AIM)
	_player.inventory.drop_item(slot)
	_check(_player.weapon_hands.is_melee() and _player.state_machine.current_name() == PlayerState.IDLE, "移出持有枪回近战并退出瞄准")
	_check(_player.ranged_firer.current_weapon() == null and _player.damage_receiver.block_percent() == 0.0, "射击与受击兼容读口同步回退")

func _ground_melee() -> void:
	_player.inventory.put_to_inventory(_item(ItemTestIds.PROJECT_PM))
	_player.weapon_hands.set_held(SLOTS.PISTOL)
	var previous: Item
	for item_id in ItemTestCatalog.table(&"melee"):
		_player.weapon_hands.set_held(SLOTS.PISTOL)
		var item := _item(item_id)
		_check(item.resource is MeleeWeaponResource and item.resource.category == &"melee", "项目物品 id %d（%s）创建为近战武器" %
			[item_id, item.get_item_name()])
		_ground_item(item)
		await _frames(3)
		_player.detection_area.request_interaction()
		_check(_player.weapon_hands.is_melee() and _player.weapon_hands.held_item() == item,
			"拾取 %s 后持有近战槽" % item.get_item_name())
		if previous != null:
			var dropped := false
			for child in _host.get_children():
				if child is WorldItem and child.instance == previous:
					dropped = true
			_check(dropped, "拾取 %s 时将替换的 %s 近战武器落地" %
				[item.get_item_name(), previous.get_item_name()])
		previous = item
		for child in _host.get_children():
			if child is WorldItem and child.instance != item:
				child.global_position = _player.global_position + Vector2(500, 0)
	for item_id in ItemTestCatalog.table(&"knife"):
		_player.weapon_hands.set_held(SLOTS.PISTOL)
		var knife := _item(item_id)
		_ground_item(knife)
		_check(InventoryTestInput.equip(_player.inventory, knife, SLOTS.MELEE_WEAPON),
			"项目物品 id %d（%s）的地面装备命令成功" % [item_id, knife.get_item_name()])
		_check(_player.inventory.equipment_slots[SLOTS.MELEE_WEAPON] == knife,
			"项目物品 id %d（%s）仍可从地面装备到近战槽" % [item_id, knife.get_item_name()])
		_check(_player.weapon_hands.held_slot == SLOTS.PISTOL,
			"项目物品 id %d（%s）的显式装备保持原持有槽" % [item_id, knife.get_item_name()])

func _invalid_ground_melee() -> void:
	var previous := _item(_first_melee_id())
	_player.inventory.put_to_inventory(previous)
	var other := load("res://character/player/player.tscn").instantiate() as Player
	_host.add_child(other)
	other.position = _player.position + Vector2(1000, 0)
	other.set_physics_process(false)
	other.status.set_physics_process(false)
	var dropped: Array[Item] = []
	_player.inventory.item_dropped.connect(func(item: Item, _position: Vector2) -> void: dropped.append(item))
	var variants := 0
	for item_id in ItemTestCatalog.table(&"melee"):
		for invalidation in ["depleted", "taken", "queued_item", "queued_ancestor", "foreign_owned"]:
			if _player.inventory.equipment_slots[SLOTS.MELEE_WEAPON] != previous:
				_player.inventory.put_to_inventory(previous)
			_check(_player.inventory.equipment_slots[SLOTS.MELEE_WEAPON] == previous, "每个失效变体从同一旧近战装备独立开始")
			dropped.clear()
			for child in _host.get_children():
				if child is WorldItem:
					child.global_position = _player.global_position + Vector2(5000, 0)
			var incoming := _item(item_id)
			if invalidation == "foreign_owned":
				_check(other.inventory.put_to_inventory(incoming), "另一持有者接收近战物品")
			var ground := _ground_item(incoming)
			var container := Node2D.new()
			_host.add_child(container)
			if invalidation == "queued_ancestor":
				ground.reparent(container)
			var area := ground.get_node("InteractionArea") as InteractionArea
			var notifications := [0]
			area.interaction_inputted.connect(func() -> void: notifications[0] += 1)
			await _frames(3)
			_check(_player.detection_area.reach_area.get_overlapping_areas().has(area), "失效前建立真实物理重叠")
			match invalidation:
				"depleted": incoming.consumed = true
				"taken": _check(other.inventory.put_to_inventory(incoming), "重叠期间被另一持有者取走")
				"queued_item": ground.queue_free()
				"queued_ancestor": container.queue_free()
			var diagnostic := "项目物品 id %d（%s），%s" % [item_id, incoming.get_item_name(), invalidation]
			_check(not _player.inventory.can_accept_item(incoming) or invalidation.begins_with("queued_"), diagnostic + " 夹具已失效")
			_player.detection_area.request_interaction()
			area.interact(_player)
			_check(_player.inventory.equipment_slots[SLOTS.MELEE_WEAPON] == previous and dropped.is_empty(), diagnostic + " 拒绝拾取不预丢旧武器")
			_check(notifications[0] == 0 and not area._used, diagnostic + " 拒绝拾取无交互信号或使用副作用")
			_check(not _player.detection_area.get_interactable_list().has(area), diagnostic + " 不返回失效即时候选")
			_player.detection_area._sort_detectable()
			if invalidation == "foreign_owned":
				_check(not area.can_interact() and _player.approach_target != area, diagnostic + " 在树但不可接收的目标不会被选中")
			else:
				_check(not _player.detection_area.detectable_list.has(area), diagnostic + " 不返回失效接近候选")
			print("INVALID_GROUND_MELEE %s preserved=%s drops=%d" %
				[diagnostic, _player.inventory.equipment_slots[SLOTS.MELEE_WEAPON] == previous, dropped.size()])
			variants += 1
			if is_instance_valid(ground) and not ground.is_queued_for_deletion():
				ground.queue_free()
			container.queue_free()
			await _frames(3)
	print("INVALID_GROUND_MELEE_VARIANTS=%d" % variants)

func _locked_ground_card() -> void:
	_player.inventory.put_to_inventory(_item(ItemTestIds.PROJECT_PM))
	var hands := _player.weapon_hands
	hands.set_held(SLOTS.PISTOL)
	var ui := _open_inventory()
	var events: Array[int] = []
	hands.held_weapon_changed.connect(func(slot: int) -> void: events.append(slot))
	for id in [ItemTestIds.PROJECT_M4_CARBINE, ItemTestIds.PROJECT_PM]:
		var item := _item(id)
		var world_item := _ground_item(item)
		var area := world_item.get_node("InteractionArea")
		await _frames(3)
		var card := ui.pick_pile_ui_dict.get(area) as PickPileItemUI
		_check(card != null, "真实探测区域为装备创建地面卡片")
		if card == null:
			return
		var drag := card.make_drag_data()
		_check(drag != null and ui.equip_area._can_drop_data(Vector2.ZERO, drag), "锁内地面卡片仍可拖入装备区")
		ui.equip_area._drop_data(Vector2.ZERO, drag)
		var slot := PlayerInventory.get_equipment_type(item)
		_check(_player.inventory.equipment_slots[slot] == item, "战斗锁不阻止地面卡片入装备槽")
		_check(hands.held_slot == SLOTS.PISTOL and events.is_empty(), "地面卡装备其他槽或替换当前槽都不发布切换")
	_check(hands.held_item() == null and _player.ranged_firer.current_weapon() == null, "锁内替换不暴露新枪或旧枪")
	ui.visible = false
	_check(events == [SLOTS.PISTOL] and hands.held_item() == _player.inventory.equipment_slots[SLOTS.PISTOL], "解锁只同步原选中槽的新枪")

func _locked_interaction_pickup() -> void:
	var rifle := _item(ItemTestIds.PROJECT_M4_CARBINE)
	_ground_item(rifle)
	var ui := _open_inventory()
	var events: Array[int] = []
	var hands := _player.weapon_hands
	hands.held_weapon_changed.connect(func(slot: int) -> void: events.append(slot))
	await _frames(3)
	_player.detection_area.request_interaction()
	_check(_player.inventory.equipment_slots[SLOTS.MAIN_WEAPON] == rifle, "背包打开仍可实际交互拾取")
	hands.equip_ground_item(rifle)
	_check(hands.is_melee() and events.is_empty(), "锁定期间的地面拾取不改持有槽")
	ui.visible = false
	_check(hands.is_melee() and events.is_empty(), "解锁不补做被拒绝的自动切换")

func _locked_held_drop() -> void:
	var item := _item(ItemTestIds.PROJECT_PM)
	_player.inventory.put_to_inventory(item)
	var hands := _player.weapon_hands
	hands.set_held(SLOTS.PISTOL)
	var ui := _open_inventory()
	var events: Array[int] = []
	hands.held_weapon_changed.connect(func(slot: int) -> void: events.append(slot))
	_player.locks.set_locked(_host, ControlLocks.COMBAT, true)
	var drag := ui.pistol_card.make_drag_data()
	_check(drag != null and ui._can_drop_data(Vector2.ZERO, drag), "锁内手枪卡片仍可拖到背包外丢弃")
	ui._drop_data(Vector2.ZERO, drag)
	_check(_player.inventory.equipment_slots[SLOTS.PISTOL] == null, "背包丢弃清空手枪槽")
	_check(hands.held_item() == null and _player.ranged_firer.current_weapon() == null, "空枪槽不暴露已掉落的武器")
	_check(hands.held_slot == SLOTS.PISTOL and events.is_empty(), "战斗锁期间不切回近战")
	ui.visible = false
	_check(hands.held_slot == SLOTS.PISTOL and events.is_empty(), "尚有另一战斗锁时不回退")
	_player.locks.remove_lock(_host)
	_check(hands.is_melee() and events == [SLOTS.MELEE_WEAPON], "最后一把锁解除后空枪槽只回退一次")

func _weapon_switch() -> void:
	var rejected := [0]
	_player.weapon_hands.switch_rejected.connect(func(_slot: int) -> void: rejected[0] += 1)
	_check(not _player.weapon_hands.request(SLOTS.PISTOL) and rejected[0] == 1, "空枪槽拒绝并通知调用方")
	_player.inventory.put_to_inventory(_item(PROJECT_GUNS[SLOTS.PISTOL]))
	var timer := _player.weapon_hands.switch_timer
	_check(is_equal_approx(timer.wait_time, 0.1), "场景配置的冷却为0.1秒")
	timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	_check(_player.weapon_hands.request(SLOTS.PISTOL), "有效槽位可切换")
	_check(not _player.weapon_hands.request(SLOTS.MELEE_WEAPON), "换武器冷却期间拒绝")
	await _frames(5)
	_check(not _player.weapon_hands.request(SLOTS.MELEE_WEAPON), "0.1秒前一帧仍拒绝切换")
	await _frames(2)
	_check(_player.weapon_hands.request(SLOTS.MELEE_WEAPON), "0.1秒后一帧允许切换")

func _inventory_data() -> void:
	var hands := _player.weapon_hands
	var first := _item(PROJECT_GUNS[SLOTS.PISTOL])
	_player.inventory.put_to_inventory(first)
	_check(hands.set_held(SLOTS.PISTOL) and hands.held_item() == first, "替换前持有旧手枪")
	var replacement := _item(PROJECT_GUNS[SLOTS.MAIN_WEAPON])
	var data := InventoryData.new()
	data.equipment_slots[SLOTS.MAIN_WEAPON] = replacement
	_check(_player.inventory.replace_data(data), "整体替换库存数据")
	_check(hands.is_melee() and _player.ranged_firer.current_weapon() == null, "替换移走持有的旧枪后回近战")
	_check(not hands.set_held(SLOTS.PISTOL), "库存数据替换后不能读旧槽数组")
	_check(hands.set_held(SLOTS.MAIN_WEAPON) and _player.ranged_firer.current_weapon() == replacement, "持有与射击读取新库存数据")
	var events: Array[int] = []
	hands.held_weapon_changed.connect(func(slot: int) -> void: events.append(slot))
	var locked_gun := _item(PROJECT_GUNS[SLOTS.MAIN_WEAPON])
	var locked_data := InventoryData.new()
	locked_data.equipment_slots[SLOTS.MAIN_WEAPON] = locked_gun
	_player.locks.set_locked(_host, ControlLocks.COMBAT, true)
	_check(_player.inventory.replace_data(locked_data), "战斗锁不阻止整体替换")
	_check(hands.held_slot == SLOTS.MAIN_WEAPON and events.is_empty(), "锁内整体替换保留选中槽且不发布切换")
	_check(hands.held_item() == null and _player.ranged_firer.current_weapon() == null, "锁内整体替换不暴露新枪或旧枪")
	_player.locks.remove_lock(_host)
	_check(events == [SLOTS.MAIN_WEAPON] and hands.held_item() == locked_gun
		and _player.ranged_firer.current_weapon() == locked_gun, "解锁只同步原选中槽的新枪")

func _selected_target() -> void:
	var incidental := _area(_player.global_position + Vector2(6, 0))
	var target := _area(_player.global_position + Vector2(24, 0))
	var interactions := [0, 0]
	incidental.interaction_inputted.connect(func() -> void: interactions[0] += 1)
	target.interaction_inputted.connect(func() -> void: interactions[1] += 1)
	_player.approach(target)
	_player.detection_area.reach_area.area_entered.emit(incidental)
	_check(_player.approach_target == target, "擦过其它对象不改变选中目标")
	_player.detection_area.reach_area.area_entered.emit(target)
	await _frames(3)
	_check(interactions == [0, 1], "只与选中目标交互一次")

func _moving_target() -> void:
	var target := _area(Vector2.ZERO)
	_player.approach(target)
	_check(_player.approach_target == target, "世界原点可作为有效目标")
	_player._physics_process(1.0 / 60.0)
	_check(_player.direction.x < 0.0 and _player.direction.y < 0.0, "走向原点")
	target.global_position = _player.global_position + Vector2(30, 0)
	_player._physics_process(1.0 / 60.0)
	_check(_player.approach_target == target and _player.direction.is_equal_approx(Vector2.RIGHT), "持续跟随目标当前位置")
	Input.action_press(&"move_up")
	_player._physics_process(1.0 / 60.0)
	Input.action_release(&"move_up")
	_check(_player.approach_target == null, "手动移动取消接近")

func _invalid_target() -> void:
	var target := _area(_player.global_position + Vector2(24, 0))
	_player.approach(target)
	target.enabled = false
	_player._physics_process(1.0 / 60.0)
	_check(_player.approach_target == null, "禁用目标取消接近")
	target.enabled = true
	_player.approach(target)
	target.free()
	_player._physics_process(1.0 / 60.0)
	_check(_player.approach_target == null, "已实际释放目标安全取消")

func _stuck_target() -> void:
	var wall := StaticBody2D.new()
	wall.collision_layer = PhysicsLayers.WORLD
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(4, 100)
	shape.shape = rectangle
	wall.add_child(shape)
	_host.add_child(wall)
	wall.global_position = _player.global_position + Vector2(10, 0)
	var target := _area(_player.global_position + Vector2(30, 0))
	_player.approach(target)
	_player.set_physics_process(true)
	await _frames(45)
	_check(_player.approach_target == target, "碰墙不到一秒时仍尝试接近")
	await _frames(45)
	_player.set_physics_process(false)
	_check(_player.approach_target == null and _player.velocity == Vector2.ZERO, "持续低进度一秒后停止推墙")

func _stuck_progress() -> void:
	var target := _area(_player.global_position + Vector2(80, 0))
	_player.approach(target)
	_player._track_approach_progress(1.01, 26.0, 100.0)
	_check(_player.approach_target == target, "26%速度维持超过一秒不取消")
	_player._track_approach_progress(1.01, 25.0, 100.0)
	_check(_player.approach_target == target, "恰好25%速度不计入卡住")
	_player._track_approach_progress(0.99, 24.0, 100.0)
	_check(_player.approach_target == target, "24%速度持续0.99秒尚未取消")
	_player._track_approach_progress(0.01, 26.0, 100.0)
	_player._track_approach_progress(0.99, 24.0, 100.0)
	_check(_player.approach_target == target, "恢复速度后须重新累计完整一秒")
	_player._track_approach_progress(0.02, 24.0, 100.0)
	_check(_player.approach_target == null, "24%速度连续1.01秒即取消")

func _interaction_order() -> void:
	var origin := _player.global_position
	var first := _area(origin + Vector2(7, 0))
	await _frames(3)
	var second := _area(origin + Vector2(2, 0))
	await _frames(3)
	var hits: Array[InteractionArea] = []
	first.interaction_inputted.connect(func() -> void: hits.append(first))
	second.interaction_inputted.connect(func() -> void: hits.append(second))
	_check(_player.detection_area.reach_area.get_overlapping_areas() == [first, second], "夹具中的物理重叠顺序为先远后近")
	_player.detection_area.request_interaction()
	_check(hits == [first], "直接交互保留物理重叠顺序")
	first.position = origin + Vector2(70, 0)
	second.position = origin + Vector2(45, 0)
	await _frames(3)
	_player.detection_area.request_interaction()
	_check(_player.approach_target == second and hits == [first], "只有接近目标时才按距离选择")

func _deferred_cancel() -> void:
	var target := _area(_player.global_position + Vector2(24, 0))
	var interactions := [0]
	target.interaction_inputted.connect(func() -> void: interactions[0] += 1)
	_player.approach(target)
	_player.detection_area.reach_area.area_entered.emit(target)
	_player.locks.set_locked(self, ControlLocks.INTERACT, true)
	_player.locks.remove_lock(self)
	await _frames(3)
	_check(interactions[0] == 0, "安排延迟交互后锁定再解锁仍取消旧请求")

func _debounce() -> void:
	var target := _area(_player.global_position)
	var interactions := [0]
	target.interaction_inputted.connect(func() -> void: interactions[0] += 1)
	await _frames(3)
	var probe := _player.detection_area
	probe._unhandled_input(_action(&"interact"))
	probe._unhandled_input(_action(&"interact"))
	_check(interactions[0] == 1, "连续按下事件在100毫秒内只交互一次")
	probe._last_interact_msec = Time.get_ticks_msec() - 100
	var release := _action(&"interact")
	release.pressed = false
	probe._unhandled_input(release)
	probe._unhandled_input(_action(&"interact"))
	_check(interactions[0] == 2, "释放事件不重新计去抖时间")

func _death() -> void:
	_player.state_machine.transition_to(PlayerState.MELEE_ATTACK)
	var deaths := [0]
	_player.died.connect(func() -> void: deaths[0] += 1)
	_player.status.health = 0.0
	_player.set_input_enabled(true)
	_check(_player.state_machine.current_name() == PlayerState.DEAD and not _player.locks.allows(ControlLocks.ALL), "死亡进入状态且总输入开关不能解死亡锁")
	_check(_player.state_machine.get_node("MeleeAttack").swing_timer.is_stopped(), "死亡停止攻击窗口")
	_player.animator.tree.advance(0.0)
	_player.animator.tree.advance(0.6)
	_check(_player.get_node("Sprites/Skin").frame == 43, "死亡动画停在已有最终帧")
	_player.status.health = 0.0
	_check(deaths[0] == 1 and not _player.state_machine.transition_to(PlayerState.IDLE), "死亡信号只一次且不能返回存活状态")

func _paper_doll() -> void:
	var sprites := _player.get_node("Sprites")
	var skin := _player.get_node("Sprites/Skin") as Sprite2D
	var texture := skin.texture
	var item := _item(ItemTestIds.PROJECT_ROPE)
	sprites.set_texture(SLOTS.PLAYER_SLOT, item)
	_check(skin.texture == texture, "玩家自带槽不覆盖皮肤")
	var clothes := sprites.layers[SLOTS.CLOTHES] as Sprite2D
	sprites.move_child(clothes, 0)
	sprites.set_texture(SLOTS.CLOTHES, item)
	_check(clothes.texture == item.resource.texture and skin.texture == texture, "节点顺序变化不改变槽位贴图映射")
	_check(_player.item_drop_target.get_parent() == _player and _player.get_node("BulletHitbox").get_child_count() == 1, "场景持有掉落组件与唯一子弹碰撞形状")

func _block_popup() -> void:
	_player._on_hit_blocked(DamageInfo.new(0.0))
	var popup := _host.get_child(_host.get_child_count() - 1) as Sprite2D
	var start := popup.position
	_check(popup.global_position.is_equal_approx(_player.global_position + Vector2(0, -32)), "护盾在远离原点的玩家头顶生成")
	await _frames(12)
	_check(is_instance_valid(popup) and popup.position.y < start.y and popup.position.y > start.y - 20.0, "护盾从生成位置平滑上升20像素")
	await _frames(30)
	_check(not is_instance_valid(popup), "护盾淡出后释放")

func _camera_shake() -> void:
	var camera := _player.get_node("Camera2D") as CameraShake
	var targets: Array[Vector2] = [Vector2.ZERO]
	seed(2701)
	for segment in 4:
		targets.append(Vector2(randf_range(-3.0, 3.0), randf_range(-3.0, 3.0)))
	seed(2701)
	camera.shake()
	var shake := camera._shake
	shake.pause()
	for segment in 4:
		shake.custom_step(0.05)
		var midpoint := targets[segment].lerp(targets[segment + 1], 0.5)
		_check(camera.offset.is_equal_approx(midpoint), "抖动段 %d 从上段终点插值" % segment)
		shake.custom_step(0.05)
		if segment < 3:
			_check(camera.offset.is_equal_approx(targets[segment + 1]), "抖动段 %d 的终点不归零" % segment)
	shake.custom_step(0.0001)
	_check(camera.offset == Vector2.ZERO, "四段抖动完成后回到零偏移")
	camera.shake()
	shake = camera._shake
	shake.pause()
	shake.custom_step(0.05)
	camera.get_parent().remove_child(camera)
	_check(not shake.is_valid() and camera.offset == Vector2.ZERO, "离树中止正在抖动的镜头并归零")
	camera.free()

func _extra_player() -> Player:
	var player := load("res://character/player/player.tscn").instantiate() as Player
	_host.add_child(player)
	player.set_physics_process(false)
	player.status.set_physics_process(false)
	(player.get_node("Camera2D") as Camera2D).enabled = false
	return player

func _actor_freed_by_listener() -> void:
	var ground_item := _item(_first_melee_id())
	var ground := _ground_item(ground_item)
	var variants := [["InteractionArea", FreedActorArea.new()], ["ChopInteraction", FreedActorChop.new()],
		["PumpInteraction", FreedActorPump.new()], ["SearchableInteraction", FreedActorSearch.new()],
		["ItemPickupInteraction", ground.get_node("InteractionArea")]]
	for variant in variants:
		var label: String = variant[0]
		var area: InteractionArea = variant[1]
		if area.get_parent() == null:
			if area is PumpInteraction:
				var pump := WaterPump.new()
				pump.add_child(area)
				_host.add_child(pump)
			else:
				_host.add_child(area)
		var actor := _extra_player()
		var notifications := [0]
		area.interaction_inputted.connect(func() -> void:
			notifications[0] += 1
			actor.free())
		_check(area.can_interact(), "%s 释放前可交互" % label)
		area.interact(actor)
		_check(notifications[0] == 1 and not is_instance_valid(actor), "%s 监听者在同步信号中释放交互者" % label)
		if area.get("hook_calls") != null:
			_check(area.get("hook_calls") == 0, "%s 交互者失效后不调用动作钩子" % label)
		else:
			_check(is_instance_valid(ground) and ground.is_inside_tree() and PlayerInventory.get_inventory_owner(ground_item) == null,
				"%s 交互者失效后不拾取地面物品" % label)
		print("ACTOR_FREED class=%s notifications=%d actor_valid=%s" % [label, notifications[0], is_instance_valid(actor)])
	print("ACTOR_FREED_VARIANTS=%d" % variants.size())

func _interact_lock_motion() -> void:
	var source := Node.new()
	_host.add_child(source)
	var unlocked_distance := -1.0
	_player.set_physics_process(true)
	for flags in range(ControlLocks.ALL + 1):
		_player.locks.remove_lock(source)
		_player.halt()
		Input.action_press(&"move_right")
		await _frames(24)
		var before := _player.velocity.length()
		var start := _player.global_position
		_player.locks.set_locked(source, flags, true)
		var immediate := _player.velocity.length()
		await _frames(1)
		var first := _player.velocity.length()
		await _frames(23)
		var distance := _player.global_position.distance_to(start)
		Input.action_release(&"move_right")
		var label := _flag_names(flags)
		if flags & ControlLocks.MOVE == 0:
			if flags == 0:
				unlocked_distance = distance
			_check(is_equal_approx(before, 100.0) and is_equal_approx(immediate, before) and is_equal_approx(first, before),
				"%s 允许移动时保持手动速度" % label)
			_check(absf(distance - unlocked_distance) < 0.01, "%s 允许移动时位移与无锁相同" % label)
		else:
			_check(immediate == 0.0 and first == 0.0 and distance == 0.0, "%s 禁止移动时立即停止" % label)
		print("LOCK_MANUAL_MOTION flags=%s before=%.2f immediate=%.2f first=%.2f displacement24=%.2f" %
			[label, before, immediate, first, distance])
	_player.locks.remove_lock(source)
	_player.halt()
	await _frames(2)
	var target := _area(_player.global_position + Vector2(200, 0))
	_player.approach(target)
	await _frames(12)
	_check(_player.approach_target == target and _player.velocity.x > 0.0, "自动接近已建立运动")
	_player.locks.set_locked(source, ControlLocks.INTERACT, true)
	_check(_player.approach_target == null and _player.velocity == Vector2.ZERO, "仅锁交互时取消自动接近并停止接近运动")
	_player.set_physics_process(false)

func _flag_names(flags: int) -> String:
	var names: Array[String] = []
	for pair in [[ControlLocks.MOVE, "MOVE"], [ControlLocks.COMBAT, "COMBAT"], [ControlLocks.INTERACT, "INTERACT"], [ControlLocks.ITEMS, "ITEMS"]]:
		if flags & pair[0] != 0:
			names.append(pair[1])
	return "|".join(names) if not names.is_empty() else "NONE"

func _state_rebind() -> void:
	for state_name in [PlayerState.IDLE, PlayerState.RUN, PlayerState.AIM, PlayerState.MELEE_ATTACK, PlayerState.DEAD]:
		var original := _extra_player()
		var replacement := _extra_player()
		var machine := original.state_machine
		machine.setup(replacement)
		for child in machine.get_children():
			if child is PlayerState:
				_check(child.player == replacement and child.get("machine") == machine, "%s 改绑后读取新玩家与所属状态机" % child.name)
		match state_name:
			PlayerState.IDLE, PlayerState.RUN:
				replacement.velocity = Vector2.RIGHT * 130.0 if state_name == PlayerState.RUN else Vector2.ZERO
				machine.transition_to(state_name)
				machine._unhandled_input(_action(&"attack"))
				machine.physics_update(0.0)
				_check(machine.current_name() == PlayerState.MELEE_ATTACK, "改绑后 %s 读取本机攻击输入" % state_name)
			PlayerState.AIM:
				var pistol := _item(ItemTestIds.PROJECT_PM)
				_check(replacement.inventory.put_to_inventory(pistol) and replacement.weapon_hands.set_held(SLOTS.PISTOL),
					"改绑后的玩家持有 PM 手枪（本项目物品 id 197）")
				machine._unhandled_input(_action(&"aim"))
				machine.transition_to(PlayerState.AIM)
				machine.physics_update(0.0)
				_check(machine.current_name() == PlayerState.AIM, "改绑后 Aim 读取本机瞄准保持")
			PlayerState.MELEE_ATTACK:
				_check(machine.transition_to(PlayerState.MELEE_ATTACK), "改绑后进入近战")
				var timer := (machine.get_state(PlayerState.MELEE_ATTACK) as PlayerMeleeAttackState).swing_timer
				await get_tree().create_timer(timer.wait_time + 0.15).timeout
				_check(timer.is_stopped() and machine.current_name() == PlayerState.IDLE, "改绑后真实挥击时限结束本机近战")
			PlayerState.DEAD:
				_check(machine.transition_to(PlayerState.MELEE_ATTACK), "改绑后死亡前进入近战")
				var timer := (machine.get_state(PlayerState.MELEE_ATTACK) as PlayerMeleeAttackState).swing_timer
				replacement.status.health = 0.0
				_check(machine.transition_to(PlayerState.DEAD), "改绑后进入死亡")
				_check(timer.is_stopped(), "改绑后死亡停止本机挥击计时")
		print("STATE_REBIND state=%s current=%s" % [state_name, machine.current_name()])
		original.queue_free()
		replacement.queue_free()
		await _frames(2)

func _pickup_rebind() -> void:
	var variants := 0
	for category in [&"main", &"pistol", &"melee"]:
		for resource in ItemTestCatalog.table(category).values():
			for mode in ["initial", "same_kind", "other_kind", "initial_null", "obsolete"]:
				var player := _extra_player()
				var incoming: Item = resource.create_instance()
				_created.append(incoming)
				var slot := PlayerInventory.get_equipment_type(incoming)
				var prior := _item(ItemTestIds.PROJECT_M4_CARBINE if slot == SLOTS.PISTOL else ItemTestIds.PROJECT_PM)
				player.inventory.put_to_inventory(prior)
				_check(player.weapon_hands.set_held(PlayerInventory.get_equipment_type(prior)), "夹具先持有另一把枪")
				var initial: Item = null
				match mode:
					"initial", "obsolete": initial = incoming
					"same_kind": initial = _item(incoming.get_item_id())
					"other_kind": initial = _item(ItemTestIds.PROJECT_ROPE)
				var world_item := WorldItem.create(initial)
				_host.add_child(world_item)
				world_item.global_position = player.global_position
				var area := world_item.get_node("InteractionArea") as ItemPickupInteraction
				var diagnostic := "项目物品 id %d（%s），%s" % [incoming.get_item_id(), incoming.get_item_name(), mode]
				if mode == "obsolete":
					var current := _item(ItemTestIds.PROJECT_ROPE)
					world_item.instance = current
					_check(player.inventory.store_item(incoming), diagnostic + " 程序化存放离开地面的旧实例")
					_check(player.weapon_hands.held_item() == prior, diagnostic + " 旧实例不再驱动自动持有")
					_check(world_item.is_inside_tree() and not world_item.is_queued_for_deletion() and world_item.instance == current,
						diagnostic + " 重绑后的地面节点保留")
				else:
					if mode != "initial":
						world_item.instance = incoming
					area.interact(player)
					_check(PlayerInventory.get_inventory_owner(incoming) == player.inventory, diagnostic + " 被交互玩家接收")
					_check(player.weapon_hands.held_slot == slot and player.weapon_hands.held_item() == incoming,
						diagnostic + " 拾取后自动持有")
				variants += 1
				player.free()
				if is_instance_valid(world_item):
					world_item.free()
	print("PICKUP_REBIND_VARIANTS=%d" % variants)

func _action(action: StringName) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	return event

func _frames(count: int) -> void:
	for frame in count:
		await get_tree().physics_frame
		await get_tree().create_timer(0.0, true, true, true).timeout

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		print("FAIL " + message)
