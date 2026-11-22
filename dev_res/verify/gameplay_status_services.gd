extends "res://dev_res/verify/gameplay_core.gd"

class PhysicsObserver extends Node:
	signal frame_elapsed(delta: float)
	var frames := 0
	var elapsed := 0.0

	func _physics_process(delta: float) -> void:
		frames += 1
		elapsed += delta
		frame_elapsed.emit(delta)

class ActionTarget extends Node:
	var calls: Dictionary

	func complete() -> void:
		calls.completed += 1

class InjectedLootService extends LootService:
	var spawn_calls := 0

	func can_spawn_for(context: Node) -> bool:
		return world_root.is_ancestor_of(context)

	func passes_spawn_gate(_pool: LootPool, _random: RandomNumberGenerator) -> bool:
		return true

	func spawn_at(pos: Vector2, _pool: LootPool, _context: Node = null, _random: RandomNumberGenerator = null) -> WorldItem:
		spawn_calls += 1
		var item := WorldItem.create(ItemCreator.create_item_from_id(ItemTestIds.PROJECT_ROPE))
		entities_root.add_child(item)
		item.global_position = pos
		return item

class OrderedLootPoint extends LootPoint:
	var visits: Array[StringName] = []

	func respawn(_random: RandomNumberGenerator) -> WorldItem:
		visits.append(name)
		return null

func _register_cases() -> void:
	_add_case("status_services/single_clock_cancel_and_replace", _case_clock_cancel)
	_add_case("status_services/death_and_reuse_resume_physics_clock", _case_clock_revives)
	_add_case("status_services/repeated_water_physics_clock_300_seconds", _case_repeated_water)
	_add_case("status_services/status_clock_pause_and_time_scale", _case_clock_pause_scale)
	_add_case("status_services/resource_effect_and_portion", _case_resource_effect)
	_add_case("status_services/status_dictionary_roundtrip_and_change_signal", _case_status_dictionary_roundtrip)
	_add_case("status_services/status_restore_rejects_reentrant_actions", _case_status_restore_reentry)
	_add_case("status_services/status_restore_atomic_callback_lifetime", _case_status_restore_callback_lifetime)
	_add_case("status_services/consume_and_bandage_keep_action_intent", _case_action_intent)
	_add_case("status_services/simultaneous_expiry_cannot_revive", _case_expiry_death)
	_add_case("status_services/damage_inventory_is_injected", _case_injected_damage)
	_add_case("status_services/missing_player_receiver_reports_error", _case_missing_receiver)
	_add_case("status_services/consumed_equipped_container_drops_contents", _case_consumed_container)
	_add_case("status_services/melee_component_scene", _case_melee_scene)
	_add_case("status_services/icon_resources_and_independent_animation", _case_icons)
	_add_case("status_services/ground_group_lifecycle_and_world_isolation", _case_ground_group)
	_add_case("status_services/loot_service_injection_cache_and_exit", _case_service_injection)
	_add_case("status_services/anchor_registry_respawns_in_tree_order", _case_anchor_order)
	_add_case("status_services/ground_counter_tracks_all_sources", _case_ground_counter)
	_add_case("status_services/respawn_timer_and_pause", _case_loot_timer)
	_add_case("status_services/respawn_timer_carries_overshoot", _case_loot_overshoot)
	_add_case("status_services/world_reentry_keeps_rng_and_timer", _case_loot_reentry)
	_add_case("status_services/creature_loot_rng_without_service", _case_creature_rng)
	_add_case("status_services/combat_test_recovers_and_culls_arrows", _case_combat_test_loot)
	for scale_value in [Vector2(2.0, 1.5), Vector2(-1.5, 2.0), Vector2(2.0, -1.5)]:
		_add_case("status_services/global_region_edges_scale_%s" % scale_value, _case_scaled_regions.bind(scale_value))

func _loot(root: Node2D, values: Array[Node2D]) -> LootService:
	var service := LootService.new()
	root.add_child(service)
	service.bind_world(root, root, values, 7304)
	return service

func _case_clock_cancel() -> void:
	var status := _player.status
	_quiet_status(status)
	status.health = 10.0
	_check(status.is_physics_processing(), "状态由组件物理帧回调推进")
	_check(status.get_children().filter(func(child: Node) -> bool: return child is Timer).is_empty(), "状态没有另一个 Timer 时钟")
	var resource := NumberItemResource.new()
	resource.consumable = ConsumableEffect.new()
	resource.consumable.health = 20.0
	resource.consumable.use_seconds = 2.0
	_check(status.begin_item_use(resource, PlayerStatus.ItemUseKind.CONSUME), "开始延时资源效果")
	status.tick(0.75)
	status.cancel_item_use()
	status.tick(4.0)
	_near(status.health, 10.0, "取消后旧到期事件不应用效果")
	var events := {"done": 0, "cancel": 0}
	status.begin_action(2.0, func() -> void: events.done += 1, func() -> void: events.cancel += 1)
	status.tick(0.5)
	status.cancel_action()
	status.begin_action(1.0, func() -> void: events.done += 1)
	status.tick(2.0)
	_check(events.done == 1 and events.cancel == 1, "取消与替换动作各回调一次")
	_near(status.health, 10.0, "通用动作自身不增加生命")
	print("STATUS_SERVICES_SINGLE_CLOCK timers=0 physics_process=true health=%.2f" % status.health)

func _case_clock_revives() -> void:
	var status := PlayerStatus.new()
	_host.add_child(status)
	_quiet_status(status)
	status.hunger_decrease_rate = 1.0
	status.thirst_decrease_rate = 2.0
	status.health = 10.0
	var resource := StatusItemResource.new()
	resource.consumable = ConsumableEffect.new()
	resource.consumable.health = 5.0
	resource.consumable.use_seconds = 0.25
	_check(status.begin_item_use(resource, PlayerStatus.ItemUseKind.CONSUME), "死亡前开始延时效果")
	await _frames(5)
	status.health = 0.0
	var death_time := status.clock_time
	var hunger_at_death := status.hunger
	var thirst_at_death := status.thirst
	await _frames(30)
	_near(status.clock_time, death_time, "零生命期间时钟不前进")
	_check(status.is_physics_processing(), "死亡保留状态组件的自动物理处理")
	status.health = 10.0
	await _frames(65)
	_check(status.clock_time >= death_time + 1.0, "同一组件恢复生命后自动时钟继续")
	_near(status.hunger, hunger_at_death - 1.0, "复用后首个周期继续扣饥饿")
	_near(status.thirst, thirst_at_death - 2.0, "复用后首个周期继续扣口渴")
	_near(status.health, 10.0, "死亡取消的旧物品效果不在复用后生效")
	_check(status.begin_item_use(resource, PlayerStatus.ItemUseKind.CONSUME), "复用后可开始新的物品等待")
	await _frames(20)
	_near(status.health, 15.0, "复用后的新物品等待由自动时钟完成")
	_check(status.can_use_item(), "复用后的消费等待正常解锁")
	print("STATUS_SERVICES_REVIVE clock_resumed=true hunger=%.2f thirst=%.2f health=%.2f" % [status.hunger, status.thirst, status.health])

func _case_repeated_water() -> void:
	GameConfig.difficulty = GameConfig.Difficulty.REGULAR
	var saved_scale := Engine.time_scale
	var saved_tick_rate := Engine.physics_ticks_per_second
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	var status := _player.status
	status.hunger = 90.0
	status.thirst = 80.0
	var water := _create(ItemTestIds.PROJECT_WATER_BOTTLE) as NumberItem
	_check(_inventory.store_item(water), "水瓶（本项目物品 id 82，Water Bottle）进入库存")
	_near((water.resource as StatusItemResource).consumable.use_seconds, 2.0, "真实水瓶类型等待为两秒")
	var observer := PhysicsObserver.new()
	observer.process_physics_priority = 1
	_host.add_child(observer)
	var observed := {"updates": 0, "uses": 0, "completions": 0, "use_frame": 0, "first_update": -1,
		"expected_hunger": 90.0, "expected_thirst": 80.0}
	status.settled.connect(func() -> void:
		observed.updates += 1
		var update_frame := observer.frames + 1
		if observed.first_update < 0:
			observed.first_update = update_frame
		_check(update_frame == observed.updates * 60, "状态每 60 帧更新一次 actual_frame=%d" % update_frame))
	status.item_use_state_changed.connect(func(using_item: bool) -> void:
		if not using_item:
			observed.completions += 1
			var wait_frames: int = observer.frames + 1 - observed.use_frame
			_check(wait_frames >= 120 and wait_frames <= 121, "每次消费保持完整两秒等待")
			# 独立期望为水瓶每口恢复 12.5 与一秒衰减 0.22；不读候选组件速率。
			observed.expected_thirst = minf(100.0, observed.expected_thirst + 12.5))
	observer.frame_elapsed.connect(func(_delta: float) -> void:
		if observer.frames % 60 == 0:
			observed.expected_hunger -= 0.22
			observed.expected_thirst = maxf(0.0, observed.expected_thirst - 0.22)
		if observer.frames % 150 == 7:
			# 夹具补水后继续走真实菜单和份量扣减，每 2.5 秒开始一次两秒消费。
			water.water_remaining = 100.0
			observed.use_frame = observer.frames
			observed.uses += 1
			var option := _option(_ui, water, &"Consume")
			if option != null:
				option.action.call()
		if observer.frames == 18000:
			status.process_mode = Node.PROCESS_MODE_DISABLED
			observer.set_physics_process(false))
	status.process_mode = Node.PROCESS_MODE_INHERIT
	while observer.frames < 18000:
		await get_tree().process_frame
	_near(observer.elapsed, 300.0, "独立物理观察节点累计 300 秒")
	_near(status.clock_time, observer.elapsed, "状态时钟与实际物理累计时间一致")
	_check(observed.updates == 300 and observed.first_update == 60, "300 秒有 300 次状态更新，首周期在第 60 帧")
	_check(observed.uses == 120 and observed.completions == 120 and status.can_use_item(), "120 次真实消费均完成并释放使用锁")
	_near(status.hunger, observed.expected_hunger, "周期饥饿衰减与独立期望一致")
	_near(status.hunger, 24.0, "300 秒饥饿从 90 降至 24")
	_near(status.thirst, observed.expected_thirst, "饮水与周期口渴衰减按独立期望交错结算")
	_near(status.thirst, 99.78, "最后一口饮水后仍执行第 300 次口渴衰减")
	print("STATUS_SERVICES_REPEATED_WATER physical_seconds=%.6f frames=%d status_updates=%d uses=%d completions=%d hunger=%.6f thirst=%.6f" % [
		observer.elapsed, observer.frames, observed.updates, observed.uses, observed.completions, status.hunger, status.thirst])
	Engine.time_scale = saved_scale
	Engine.physics_ticks_per_second = saved_tick_rate

func _case_clock_pause_scale() -> void:
	var status := _player.status
	_quiet_status(status)
	status.health = 10.0
	var resource := ItemCreator.get_resource(ItemTestIds.PROJECT_WATER_BOTTLE) as StatusItemResource
	var observer := PhysicsObserver.new()
	observer.process_mode = Node.PROCESS_MODE_ALWAYS
	observer.process_physics_priority = 1
	_host.add_child(observer)
	var elapsed := {"active": 0.0, "paused": true, "updates": 0, "completion": -1.0, "restore_end": -1.0}
	observer.frame_elapsed.connect(func(delta: float) -> void:
		if not elapsed.paused:
			elapsed.active += delta)
	status.settled.connect(func() -> void: elapsed.updates += 1)
	status.item_use_state_changed.connect(func(using_item: bool) -> void:
		if not using_item:
			elapsed.completion = elapsed.active + status.get_physics_process_delta_time())
	status.vitamins_state_changed.connect(func(active: bool) -> void:
		if not active and elapsed.restore_end < 0.0:
			elapsed.restore_end = elapsed.active + status.get_physics_process_delta_time())
	status.start_vitamins(2.0)
	_check(status.begin_item_use(resource, PlayerStatus.ItemUseKind.CONSUME), "暂停前开始真实水瓶消费与两秒回血")
	status.process_mode = Node.PROCESS_MODE_INHERIT
	get_tree().paused = true
	var paused_start := observer.frames
	while observer.frames < paused_start + 30:
		await get_tree().process_frame
	_near(status.clock_time, 0.0, "暂停期间状态时钟不前进")
	_near(status.health, 10.0, "暂停期间不回血")
	_near(status.thirst, 40.0, "暂停期间不应用消费增益")
	_check(elapsed.updates == 0 and elapsed.completion < 0.0 and elapsed.restore_end < 0.0, "暂停期间周期与两种期限都不触发")
	var saved_scale := Engine.time_scale
	Engine.time_scale = 0.5
	elapsed.paused = false
	get_tree().paused = false
	while elapsed.active < 0.5:
		await get_tree().process_frame
	Engine.time_scale = 2.0
	while elapsed.active < 3.0:
		await get_tree().process_frame
	status.process_mode = Node.PROCESS_MODE_DISABLED
	observer.set_physics_process(false)
	Engine.time_scale = saved_scale
	_near(status.clock_time, elapsed.active, "倍率变化后仍使用同一物理累积时间")
	_check(elapsed.completion >= 2.0 - 0.000001 and elapsed.completion <= 2.0 + 2.0 / Engine.physics_ticks_per_second,
		"消费绝对期限随物理时间倍率到期")
	_check(elapsed.restore_end >= 2.0 - 0.000001 and elapsed.restore_end <= 2.0 + 2.0 / Engine.physics_ticks_per_second,
		"回血绝对期限随物理时间倍率到期")
	_near(status.health, 10.0, "倍率切换不遗漏或重复两秒增强回血")
	_near(status.thirst, 52.5, "消费只生效一次")
	_check(elapsed.updates == floori(elapsed.active), "倍率切换后按累计秒数更新周期")
	print("STATUS_SERVICES_PAUSE_SCALE paused_frames=30 physical_seconds=%.6f updates=%d item_end=%.6f restore_end=%.6f health=%.6f" % [
		elapsed.active, elapsed.updates, elapsed.completion, elapsed.restore_end, status.health])

func _case_resource_effect() -> void:
	var status := _player.status
	_quiet_status(status)
	status.health = 10.0
	status.temperature = 30.0
	var resource := StatusItemResource.new()
	resource.consumable = ConsumableEffect.new()
	resource.consumable.health = 20.0
	resource.consumable.hunger = 40.0
	resource.consumable.drink = 60.0
	resource.consumable.heat = 80.0
	resource.consumable.use_seconds = 2.0
	_check(status.begin_item_use(resource, PlayerStatus.ItemUseKind.CONSUME, 0.25), "接受类型资源和剩余一口比例")
	status.tick(1.75)
	_near(status.health, 10.0, "结束前不应用资源效果")
	status.tick(0.25)
	_near(status.health, 15.0, "生命读取类型字段并按份量缩放")
	_near(status.hunger, 50.0, "饥饿读取类型字段")
	_near(status.thirst, 55.0, "口渴读取类型字段")
	_near(status.temperature, 50.0, "体温读取类型字段")
	var bandage := ItemCreator.get_resource(ItemTestIds.PROJECT_BANDAGE) as NumberItemResource
	status.start_bleeding()
	_check(status.begin_item_use(bandage, PlayerStatus.ItemUseKind.BANDAGE), "绷带（本项目物品 id 23）直接读取包扎时长")
	status.tick(bandage.bandage_seconds - 0.25)
	_check(status.is_bleeding, "完整包扎时长前仍出血")
	status.tick(0.25)
	_check(not status.is_bleeding, "完整包扎时长后止血")

func _case_status_dictionary_roundtrip() -> void:
	var source := PlayerStatus.new()
	_host.add_child(source)
	_quiet_status(source)
	source.health = 73.0
	source.temperature = 61.0
	source.is_sick = true
	source.start_bleeding()
	source.bleed_remaining = 31.5
	source.start_vitamins(9.0)
	var water := ItemCreator.get_resource(ItemTestIds.PROJECT_WATER_BOTTLE) as NumberItemResource
	_check(source.begin_item_use(water, PlayerStatus.ItemUseKind.CONSUME, 0.5), "保存前开始进行中的水瓶消费")
	await _frames(45)
	var elapsed := source.clock_time
	var saved := source.to_dict()
	var decoded: Variant = JSON.parse_string(JSON.stringify(saved))
	_check(decoded is Dictionary, "状态字典可经 JSON 往返")
	_check(not saved.has("time") and not saved.has("_time") and not saved.has("deadline") \
		and not saved.action.has("deadline"), "状态存档不含绝对时钟期限")
	var restored := PlayerStatus.new()
	_host.add_child(restored)
	_check(restored.from_dict(decoded), "状态字典恢复成功")
	_near(restored.health, 73.0, "恢复生命值")
	_near(restored.hunger, 40.0, "恢复饥饿值")
	_near(restored.thirst, 40.0, "恢复口渴值")
	_near(restored.temperature, 61.0, "恢复体温")
	_check(restored.is_sick and restored.is_bleeding, "恢复感染与出血状态")
	_near(restored.bleed_remaining, 31.5, "恢复出血剩余时间")
	_near(restored.vitamin_remaining, 9.0 - elapsed, "恢复维生素剩余时间")
	_near(restored.status_update_remaining, PlayerStatus.STATUS_UPDATE_INTERVAL - elapsed, "恢复状态结算剩余时间")
	_near(restored.item_use_remaining, water.consumable.use_seconds - elapsed, "恢复进行中消费剩余时间")
	_check(restored.pending_consumption_id == ItemTestIds.PROJECT_WATER_BOTTLE, "恢复动作仍绑定水瓶类型")
	var remaining := restored.item_use_remaining
	restored.tick(remaining + 0.001)
	_check(not restored.action_runner.active and restored.can_use_item(), "恢复后的消费到期并释放动作")

	var unchanged := PlayerStatus.new()
	unchanged.hunger = 40.0
	unchanged.health = 10.0
	var notifications := {"changed": 0, "settled": 0}
	unchanged.status_changed.connect(func() -> void: notifications.changed += 1)
	unchanged.settled.connect(func() -> void: notifications.settled += 1)
	unchanged.hunger = unchanged.hunger
	unchanged.cure_infection()
	unchanged.tick(1.0)
	_check(notifications.changed == 0 and notifications.settled == 1, "无数值变化仅发送结算信号")
	unchanged.hunger = 39.0
	_check(notifications.changed == 1, "状态值变化时只发送一次变化信号")
	unchanged.free()
	print("STATUS_DICTIONARY values=true bleeding_remaining=%.2f vitamin_remaining=%.2f action_remaining=%.2f absolute_deadlines=false changed_only_on_difference=true" % [
		saved.values.bleed_remaining, saved.vitamin_remaining, saved.action.remaining])

func _case_status_restore_reentry() -> void:
	var status := _player.status
	_quiet_status(status)
	var calls := {"cancelled": 0, "restored": 0, "intruder": 0, "began": false, "nested": false, "item_began": false}
	_check(status.begin_action(10.0, func() -> void: calls.restored += 1,
		func() -> void: calls.cancelled += 1, false, {"kind": "test_action"}), "保存前开始通用动作")
	var saved := status.to_dict()
	var resolve := func(_action: Dictionary) -> Dictionary:
		return {"complete": func() -> void: calls.restored += 1}
	var invalid := saved.duplicate(true)
	invalid.status_remaining = -1.0
	_check(not status.from_dict(invalid, resolve) and status.to_dict() == saved and calls.cancelled == 0,
		"拒绝坏记录不改变当前动作或状态")
	var attempted := {"inactive": false}
	var listener := func(active: bool) -> void:
		if not active and not attempted.inactive:
			attempted.inactive = true
			calls.began = status.begin_action(5.0, func() -> void: calls.intruder += 1)
			calls.nested = status.from_dict(saved, resolve)
			calls.item_began = status.begin_item_use(ItemCreator.get_resource(ItemTestIds.PROJECT_WATER_BOTTLE), PlayerStatus.ItemUseKind.CONSUME)
		elif active:
			status.cancel_action()
			status._on_hit(DamageInfo.new(1.0, DamageInfo.Source.ACID), 1.0)
			status.tick(1.0)
	status.item_use_state_changed.connect(listener)
	_check(status.from_dict(saved, resolve), "活动状态恢复成功")
	status.item_use_state_changed.disconnect(listener)
	_check(not calls.began and not calls.nested and not calls.item_began and calls.cancelled == 1,
		"恢复期间拒绝监听器重开 / 消费 / 嵌套恢复且只取消一次旧动作")
	_near(status.item_use_remaining, 10.0, "恢复保存的完整剩余时长而非重入动作")
	_check(status.to_dict().action == saved.action, "恢复动作描述与保存记录一致")
	status.tick(5.0)
	_check(status.action_runner.active and calls.intruder == 0 and calls.restored == 0, "重入动作不能提前完成")
	status.tick(5.0)
	_check(not status.action_runner.active and calls.restored == 1 and calls.intruder == 0, "保存动作在期限执行一次")
	var idle := status.to_dict()
	_check(status.begin_action(10.0, func() -> void: calls.intruder += 1), "空动作恢复前有活动动作")
	attempted.inactive = false
	status.item_use_state_changed.connect(listener)
	_check(status.from_dict(idle), "空动作记录恢复成功")
	status.item_use_state_changed.disconnect(listener)
	_check(not status.action_runner.active and not calls.began and not calls.nested and not calls.item_began,
		"空动作恢复清理旧动作并拒绝同步重入")
	print("STATUS_RESTORE_REENTRY rejected=%s cancelled=%d restored=%d intruder=%d" % [
		not calls.began, calls.cancelled, calls.restored, calls.intruder])

func _case_status_restore_callback_lifetime() -> void:
	for lifetime in ["shared", "independent", "invalid"]:
		var status := PlayerStatus.new()
		var calls := {"completed": 0, "cancelled": 0, "changed": 0, "notified": {}, "valid_at_notification": false,
			"cleanup_saw_commit": false, "reentry_rejected": false, "events": []}
		var old_target := ActionTarget.new()
		old_target.calls = calls
		var new_target := old_target if lifetime == "shared" else ActionTarget.new()
		new_target.calls = calls
		var complete := Callable(new_target, "complete")
		status.health = 73.0
		status.hunger = 40.0
		status.start_bleeding()
		status.bleed_remaining = 31.5
		status.start_vitamins(9.0)
		_check(status.begin_action(10.0, complete, Callable(), true, {"kind": "gather"}), "准备待恢复动作")
		status.tick(0.25)
		var saved := status.to_dict()
		status.cancel_action()
		status.health = 100.0
		status.survival_rng.seed = 12345
		_check(status.begin_action(20.0, func() -> void: calls.completed += 1,
			func() -> void:
				calls.cancelled += 1
				calls.cleanup_saw_commit = status.to_dict() == saved
				calls.reentry_rejected = not status.begin_action(1.0, complete) and not status.from_dict(saved)
				status.cancel_action()
				status._on_hit(DamageInfo.new(1.0, DamageInfo.Source.ACID), 1.0)
				status.tick(100.0)
				old_target.free(), false, {"kind": "previous"}), "替换前保留旧动作及清理回调")
		var runner := status.action_runner
		var before := status.to_dict()
		status.status_changed.connect(func() -> void:
			calls.changed += 1
			calls.notified = status.to_dict()
			calls.valid_at_notification = complete.is_valid())
		status.item_use_state_changed.connect(func(active: bool) -> void: calls.events.append(active))
		if lifetime == "invalid":
			new_target.free()
		var accepted := status.from_dict(saved, func(action: Dictionary) -> Dictionary:
			action.kind = "modified"
			return {"complete": complete})
		var changed_at_restore: int = calls.changed
		if lifetime == "invalid":
			_check(not accepted and status.to_dict() == before and calls.cancelled == 0 and calls.changed == 0,
				"预先失效回调拒绝恢复且保留全部状态与旧动作，不通知或取消")
		else:
			_check(accepted and status.to_dict() == saved and status.action_runner == runner,
				"有效回调先完整提交值、期限、随机状态、动作及查询对象")
			_check(calls.changed == 1 and calls.notified == saved and calls.valid_at_notification,
				"完整变化通知先于旧取消清理，通知时新回调仍有效")
			_check(calls.cancelled == 1 and status.action_runner.active, "完整提交后旧动作清理一次且新动作活动")
			_check(calls.cleanup_saw_commit and calls.reentry_rejected and calls.events == [true],
				"旧取消清理看到完整提交、拒绝同步重入，活动通知只描述最终状态")
			status.tick(float(saved.action.remaining))
			_check(not status.action_runner.active and status.to_dict().action.is_empty(), "恢复动作到期清空描述及活动状态")
			_check(calls.completed == (1 if lifetime == "independent" else 0),
				"独立恢复目标完成一次，提交后释放的共享目标安全跳过")
		print("STATUS_RESTORE_ATOMIC lifetime=%s accepted=%s changed=%d cancelled=%d completed=%d" % [
			lifetime, accepted, changed_at_restore, calls.cancelled, calls.completed])
		status.free()
		if is_instance_valid(old_target):
			old_target.free()
		if is_instance_valid(new_target):
			new_target.free()

func _case_expiry_death() -> void:
	var status := _player.status
	_quiet_status(status)
	status.health = 0.1
	status.hunger = 0.0
	status.hunger_decrease_rate = 0.22
	var resource := StatusItemResource.new()
	resource.consumable = ConsumableEffect.new()
	resource.consumable.health = 50.0
	resource.consumable.use_seconds = 1.0
	_check(status.begin_item_use(resource, PlayerStatus.ItemUseKind.CONSUME), "可在存活时开始医疗等待")
	status.tick(1.0)
	_near(status.health, 0.0, "同一边界先结算致命损耗，医疗与回血不能复活")
	_check(status.can_use_item() == false and status.item_use_remaining == 0.0 and not status.action_runner.active,
		"死亡清理单次效果与控制锁")

func _case_action_intent() -> void:
	var status := _player.status
	_quiet_status(status)
	status.health = 10.0
	status.bleed_rate = 0.0
	status.is_sick = true
	status.start_bleeding()
	var item := _create(ItemTestIds.PROJECT_ROPE, 2) as NumberItem
	var resource := StatusItemResource.new()
	resource.id = ItemTestIds.PROJECT_ROPE
	resource.item_name = item.resource.item_name
	resource.texture = item.resource.texture
	resource.stackable = true
	resource.stack_limit = item.number
	resource.consumable = ConsumableEffect.new()
	resource.consumable.health = 20.0
	resource.consumable.hunger = 30.0
	resource.consumable.drink = 40.0
	resource.consumable.use_seconds = 0.5
	resource.bandage_seconds = 3.0
	item.resource = resource
	_check(_inventory.store_item(item), "双动作绳子类型夹具（本项目物品 id 17，Rope）进入库存")
	_option(_ui, item, &"Consume").action.call()
	_near(status.item_use_remaining, 0.5, "Consume 使用消费时长，忽略包扎时长")
	status.tick(0.5)
	_near(status.health, 30.0, "Consume 应用消费生命增益")
	_near(status.hunger, 69.9, "Consume 应用营养并保留半秒感染衰减")
	_near(status.thirst, 79.9, "Consume 应用水分并保留半秒感染衰减")
	_check(status.is_bleeding and item.number == 1, "Consume 不止血，且只消耗一件")
	_option(_ui, item, &"Bandage").action.call()
	_near(status.item_use_remaining, 3.0, "Bandage 使用包扎时长，忽略消费时长")
	status.tick(2.75)
	_check(status.is_bleeding, "Bandage 在完整包扎时长前不止血")
	status.tick(0.25)
	_check(not status.is_bleeding and item.is_depleted(), "Bandage 到期止血并只消耗一件")
	_near(status.health, 30.0, "Bandage 不叠加消费生命增益")
	_near(status.hunger, 69.3, "Bandage 只结算三秒感染衰减，不叠加消费营养")
	_near(status.thirst, 79.3, "Bandage 只结算三秒感染衰减，不叠加消费水分")
	var plain := ItemCreator.get_resource(ItemTestIds.PROJECT_BANDAGE) as NumberItemResource
	_check(not status.begin_item_use(plain, PlayerStatus.ItemUseKind.CONSUME), "绷带（本项目物品 id 23，Bandage）不能作为消费类型使用")
	print("STATUS_SERVICES_ACTION_INTENT consume_seconds=0.5 bandage_seconds=3 effects_separate=true")

func _case_missing_receiver() -> void:
	var receiver := _player.damage_receiver
	_check(receiver.status == _player.status and receiver.player == _player and receiver.inventory == _inventory, "真实玩家受击接线完整")
	_check(_player.status.damage_receiver == receiver, "状态显式订阅受击中断入口")
	receiver.rng.seed = 7304
	var original_rng := receiver.rng
	var status := PlayerStatus.new()
	_check(status.damage_receiver == null and status.get_child_count() == 0, "独立状态不创建受击降级组件")
	status.free()
	_check(receiver.rng == original_rng and receiver.rng.seed == 7304, "受击组件独立保存随机源")
	for field in [&"status", &"player", &"inventory"]:
		var broken := load(PLAYER_SCENE).instantiate() as Player
		var damage := broken.get_node("DamageReceiver") as PlayerDamageReceiver
		damage.set(field, null)
		_host.add_child(broken)
		broken.set_physics_process(false)
		broken.status.process_mode = Node.PROCESS_MODE_DISABLED
		var errors := _log.take_events()
		_check(errors.size() == 1 and "PlayerDamageReceiver 未接到所属" in errors[0].message, "实际场景诊断 %s 接线" % field)
		broken.free()
	var broken := load(PLAYER_SCENE).instantiate() as Player
	var missing_status := broken.get_node("Status") as PlayerStatus
	var damage := broken.get_node("DamageReceiver") as PlayerDamageReceiver
	missing_status.damage_receiver = null
	_host.add_child(broken)
	broken.set_physics_process(false)
	missing_status.process_mode = Node.PROCESS_MODE_DISABLED
	var errors := _log.take_events()
	_check(errors.size() == 1 and "PlayerDamageReceiver 未接到所属" in errors[0].message,
		"真实玩家场景诊断状态到接收器的缺失回指")
	var before := missing_status.health
	damage.take_damage(DamageInfo.new(5.0, DamageInfo.Source.ACID))
	missing_status.take_damage(DamageInfo.new(5.0, DamageInfo.Source.ACID))
	_near(missing_status.health, before, "缺失回指拒绝直接受击与状态受击入口")
	_check(missing_status.damage_receiver == null and broken.get_node("DamageReceiver") == damage
		and missing_status.get_child_count() == 0, "坏接线不创建或替换受击降级组件")
	broken.free()
	var calls := {"cancelled": 0, "completed": 0}
	var complete := func() -> void: calls.completed += 1
	var cancel := func() -> void: calls.cancelled += 1
	_check(_player.status.begin_action(10.0, complete, cancel, true), "正确场景开始允许受击中断的动作")
	receiver.take_damage(DamageInfo.new(1.0, DamageInfo.Source.ACID))
	_check(not _player.status.action_runner.active and calls.cancelled == 1 and calls.completed == 0,
		"正确场景受击只取消允许中断的动作")
	_check(_player.status.begin_action(10.0, complete, cancel, false), "正确场景开始不受击中断的动作")
	receiver.take_damage(DamageInfo.new(1.0, DamageInfo.Source.ACID))
	_check(_player.status.action_runner.active and calls.cancelled == 1, "受击保留不允许中断的动作")
	_player.status.cancel_action()
	print("RECEIVER_WIRING_NEGATIVES fields=4 fallback=false hit_interrupt=true noninterrupt_kept=true")


func _case_injected_damage() -> void:
	var other := _add_player(Vector2(300, 0))
	var helmet := ItemCreator.create_from_resource(load("res://item/res/gear/gorka_helmet.tres")) as Gear
	if helmet == null:
		return
	_check(other.inventory.store_item(helmet), "第二库存穿戴护甲")
	var receiver := _player.status.damage_receiver
	receiver.inventory = other.inventory
	receiver.reparent(_host)
	_near(receiver.worn_armor(), helmet.get_resource().armor, "受击组件从导出库存取护甲，父节点不是 Player 也有效")
	receiver.rng.seed = 7304
	var expected_rng := RandomNumberGenerator.new()
	expected_rng.seed = 7304
	var expected := maxf(0.0, 20.0 + expected_rng.randi_range(-1, 1) - helmet.get_resource().armor)
	var before := _player.status.health
	_player.take_damage(DamageInfo.new(20.0, DamageInfo.Source.BULLET))
	_near(before - _player.status.health, expected, "显式注入的库存参与受击扣血")
	_near(other.status.health, 100.0, "库存注入不改变另一个状态实例")

func _case_consumed_container() -> void:
	var service := _loot(_host, [_player])
	_player.inventory.world_root = _host
	var bag := _create(ItemTestIds.PROJECT_BAG) as Gear
	_check(_inventory.store_item(bag), "穿戴布袋（本项目物品 id 143）")
	var rope := _create(ItemTestIds.PROJECT_ROPE)
	bag.set_slot(0, rope)
	bag.consumed = true
	_check(_inventory.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] == null, "整件消耗立即解除装备引用")
	var node := ItemTestWorld.find(rope)
	_check(node != null and node.instance == rope and bag.slots[0] == null, "整件消耗复用内容物落地逻辑，不吞掉绳子（本项目物品 id 17）")
	_check(service.metrics(_host).ground_items == 1 and PlayerInventory.get_inventory_owner(rope) == null, "内容物保持原实例并加入地面分组")

func _case_melee_scene() -> void:
	var melee: Node2D = _player.melee_attacker
	_check(melee.scene_file_path == "res://combat/melee_attacker.tscn" and melee is Node2D and not melee is Area2D,
		"玩家实例化完整近战组件场景")
	_check(melee.get_child_count() == 1 and melee.get_node_or_null("CollisionShape2D") == null, "组件只有一个即时形状检测子节点，不删除旧形状")
	_check(melee.hit_cast.shape is RectangleShape2D and melee.hit_cast.shape.size == Vector2(10, 21), "挥击形状保持既有尺寸")

func _case_icons() -> void:
	var ui := load(STATUS_UI_SCENE).instantiate() as StatusUI
	var second := load(STATUS_UI_SCENE).instantiate() as StatusUI
	_ui.get_parent().add_child(ui)
	_ui.get_parent().add_child(second)
	ui.setup(_player.status)
	second.setup(_player.status)
	_player.status.is_sick = true
	ui.sick_tween.pause()
	second.sick_tween.pause()
	var old_sick := ui.sick_tween
	ui.sick_tween.custom_step(2.01)
	_check(ui.get_node("HealthPanel/SickIcon").texture == ui.SICK_SECOND_ICON, "疾病第二帧切换资源引用")
	_check(second.get_node("HealthPanel/SickIcon").texture == second.SICK_FIRST_ICON, "另一个界面的图集资源不被动画修改")
	_check(ui.NORMAL_RESTORE_ICON.region == Rect2(73, 0, 17, 15) and ui.FAST_RESTORE_ICON.region == Rect2(90, 0, 17, 15),
		"普通 / 快速回血图集裁剪保持原有像素位置")
	_check(ui.SICK_FIRST_ICON.region == Rect2(108, 1, 13, 15) and ui.SICK_SECOND_ICON.region == Rect2(123, 1, 13, 15),
		"疾病两帧图集裁剪保持原有像素位置")
	_player.status.is_sick = false
	_check(ui.sick_tween == null and not old_sick.is_valid(), "疾病停用释放旧动画")
	_player.status.is_sick = true
	_check(ui.sick_tween != old_sick and ui.get_node("HealthPanel/SickIcon").texture == ui.SICK_FIRST_ICON,
		"疾病重新启用从第一帧开始独立动画")
	ui.sick_tween.pause()
	second.sick_tween.pause()
	ui.sick_tween.custom_step(1.01)
	_check(ui.get_node("HealthPanel/SickIcon").texture == ui.SICK_FIRST_ICON, "疾病首秒保持第一帧")
	ui.sick_tween.custom_step(1.0)
	_check(ui.get_node("HealthPanel/SickIcon").texture == ui.SICK_SECOND_ICON, "疾病第二秒切至第二帧")
	_player.status.start_bleeding()
	ui.bleeding_tween.pause()
	second.bleeding_tween.pause()
	var old_bleeding := ui.bleeding_tween
	ui.bleeding_tween.custom_step(2.01)
	_check(not ui.get_node("HealthPanel/BleedingIcon").visible, "出血第二秒隐藏")
	_player.status.stop_bleeding()
	_check(ui.bleeding_tween == null and not old_bleeding.is_valid(), "出血停用释放旧动画")
	_player.status.start_bleeding()
	_check(ui.bleeding_tween != old_bleeding and ui.get_node("HealthPanel/BleedingIcon").visible,
		"出血重新启用立即可见并新建动画")
	ui.bleeding_tween.pause()
	second.bleeding_tween.pause()
	ui.bleeding_tween.custom_step(1.01)
	_check(ui.get_node("HealthPanel/BleedingIcon").visible, "出血首秒保持可见")
	ui.bleeding_tween.custom_step(1.0)
	_check(not ui.get_node("HealthPanel/BleedingIcon").visible, "出血第二秒隐藏节奏不变")
	ui.setup(null)
	_check(not ui.get_node("HealthPanel/SickIcon").visible and ui.sick_tween == null, "解绑关闭疾病动画")

func _case_ground_group() -> void:
	var service := _loot(_host, [_player])
	var loose := WorldItem.create(_create(ItemTestIds.PROJECT_ROPE))
	_host.add_child(loose)
	_check(loose.is_in_group(WorldItem.GROUND_GROUP) and service.metrics(_host).ground_items == 1, "未由服务创建的地面物立即参与统计")
	var nested := Node2D.new()
	nested.add_to_group(&"entities_root")
	_host.add_child(nested)
	var other := _add_player()
	other.reparent(nested)
	var secondary := _loot(nested, [other])
	var nested_item := secondary.spawn_item_at(Vector2(3000, 0), ItemTestIds.PROJECT_ROPE, nested, null, false)
	_check(service.metrics(_host).ground_items == 1 and secondary.metrics(nested).ground_items == 1, "嵌套世界的分组结果按最近边界隔离")
	_check(LootProvider.service_for(other) == secondary and LootProvider.service_for(_player) == service, "分组查找选择所属世界")
	service.tick(LootService.RESPAWN_TIME)
	_check(not nested_item.is_queued_for_deletion(), "父世界周期不回收子世界物品")
	_check(loose.collect(_inventory), "拾取未显式登记的物品")
	_check(service.metrics(_host).ground_items == 0, "taken 使节点离树，立即退出分组统计")
	await _frames(2)
	_check(not is_instance_valid(loose), "拾取节点实际释放")

func _case_loot_timer() -> void:
	var service := _loot(_host, [_player])
	_check(service.respawn_timer.process_callback == Timer.TIMER_PROCESS_PHYSICS and service.respawn_timer.wait_time == LootService.RESPAWN_TIME,
		"周期刷新由所属物理 Timer 驱动")
	var far := service.spawn_item_at(Vector2(3000, 0), ItemTestIds.PROJECT_ROPE, _host, null, false)
	service.set_players([])
	await _frames(2)
	_check(service.respawn_timer.paused, "无活动玩家时暂停周期 Timer")
	var remaining := service.respawn_timer.time_left
	await _frames(5)
	_near(service.respawn_timer.time_left, remaining, "暂停期间不累计周期时间")
	service.set_players([_player])
	await _frames(2)
	_check(not service.respawn_timer.paused, "重新绑定玩家后恢复周期")
	service.respawn_timer.start(0.05)
	await _frames(8)
	_check(service.metrics(_host).cycles == 1 and not is_instance_valid(far), "真实 Timer 到期执行回收并实际释放远处节点")
	print("STATUS_SERVICES_LOOT_TIMER cycles=%d ground=%d" % [service.metrics(_host).cycles, service.metrics(_host).ground_items])

func _case_service_injection() -> void:
	var service := _loot(_host, [_player])
	var point := LootPoint.new()
	point.auto_register = false
	point.pool = service.table.pools[LootTable.GENERAL]
	_host.add_child(point)
	_check(point.get_service() == service and point._service.get_ref() == service, "未绑定锚点查找并缓存所属服务")
	var injected := InjectedLootService.new()
	injected.bind_world(_host, _host, [_player], 7304)
	point.bind_service(injected)
	_check(LootProvider.service_for(point) == service and point.get_service() == injected, "显式替身优先于分组服务")
	var item := point.respawn(injected.rng)
	_check(item != null and injected.spawn_calls == 1, "respawn 真正调用注入替身生成入口")
	injected.free()
	_check(point.get_service() == service, "已释放替身触发查找并重新缓存")
	var conflict := LootService.new()
	_host.add_child(conflict)
	conflict.bind_world(_host, _host, [_player], 7304)
	_check(LootProvider.service_for(point) == null and point.get_service() == service, "已缓存服务仍优先，避免每次重新查找")
	conflict.unbind_world()
	conflict.queue_free()
	_host.remove_child(point)
	_check(point._service == null, "锚点离树使服务缓存失效")
	_host.add_child(point)
	_check(point.get_service() == service, "重入后重新解析所属服务")
	var nested := Node2D.new()
	_host.add_child(nested)
	var secondary := _loot(nested, [])
	point.reparent(nested)
	_check(point.get_service() == secondary, "跨世界移入后不沿用原服务缓存")
	print("STATUS_SERVICES_LOOT_INJECTION injected_spawn_calls=1 cache_invalidated=true")

func _case_anchor_order() -> void:
	var service := _loot(_host, [_player])
	var visits: Array[StringName] = []
	var points: Array[LootPoint] = []
	for label in [&"First", &"Second", &"Third"]:
		var point := OrderedLootPoint.new()
		point.name = label
		point.visits = visits
		point.pool = service.table.pools[LootTable.GENERAL]
		point.spawn_on_ready = false
		point.position = Vector2(3000, 0)
		_host.add_child(point)
		points.append(point)
	for index in [2, 0, 1]:
		service.register_point(points[index])
		service.register_point(points[index])
	_check(service._points is Dictionary and service._points.size() == 3, "锚点字典按节点去重，登记与查找为常数开销")
	service.tick(LootService.RESPAWN_TIME)
	_check(visits == [&"First", &"Second", &"Third"], "周期按树序刷新，不按逆序登记分配随机流")
	visits.clear()
	get_tree().root.remove_child(_host)
	_check(service._points.is_empty(), "世界离树注销全部锚点")
	get_tree().root.add_child(_host)
	await _frames(2)
	service.tick(LootService.RESPAWN_TIME)
	_check(service._points.size() == 3 and visits == [&"First", &"Second", &"Third"], "重入重新登记后继续按树序刷新")
	print("STATUS_SERVICES_ANCHOR_ORDER registered=3 visits=%s" % [visits])

func _case_ground_counter() -> void:
	var service := _loot(_host, [_player])
	var loose := WorldItem.create(_create(ItemTestIds.PROJECT_ROPE))
	_host.add_child(loose)
	_check(service._ground_count == 1 and service.peak_ground_items == 1, "无登记回调的地面物入树立即更新计数和峰值")
	service.register_ground_item(loose)
	service.register_ground_item(loose)
	_check(service._ground_count == 1, "重复登记不重复计数")
	var second := service.spawn_item_at(Vector2(20, 0), ItemTestIds.PROJECT_ROPE, _host, null, false)
	_check(service._ground_count == 2 and service.peak_ground_items == 2, "服务生成与自动入树只计一次")
	_check(loose.collect(_inventory), "计数夹具拾取绳子（本项目物品 id 17，Rope）")
	_check(service._ground_count == 1 and service.peak_ground_items == 2, "拾取离树立即减计数并保留峰值")
	service.unregister_ground_item(second)
	service.unregister_ground_item(second)
	_check(service._ground_count == 0, "显式移组重复注销只减一次")
	service.register_ground_item(second)
	get_tree().root.remove_child(_host)
	_check(service._ground_count == 0, "整个世界离树清空活动计数")
	get_tree().root.add_child(_host)
	_check(service._ground_count == 1 and service.peak_ground_items == 2, "世界重入恢复地面计数且不重置峰值")
	second.global_position = Vector2(3000, 0)
	service.tick(LootService.RESPAWN_TIME)
	_check(service._ground_count == 0 and service.metrics().ground_items == 0, "回收排队前移组减计数")
	await _frames(2)
	_check(not is_instance_valid(second) and service._ground_count == 0, "回收实际离树不重复减计数")
	print("STATUS_SERVICES_GROUND_COUNTER peak=2 count=0 duplicates_ignored=true")

func _case_loot_overshoot() -> void:
	var service := _loot(_host, [_player])
	await _frames(2)
	var observer := PhysicsObserver.new()
	observer.process_physics_priority = 1
	_host.add_child(observer)
	var result := {"overshoot": -1.0, "remaining": -1.0}
	service.respawn_timer.timeout.connect(func() -> void:
		result.overshoot = observer.elapsed + service.respawn_timer.get_physics_process_delta_time() - 0.045
		result.remaining = service.respawn_timer.time_left)
	service.tick(LootService.RESPAWN_TIME - 0.045)
	await _frames(5)
	_check(result.overshoot > 0.0 and service.metrics().cycles == 1, "非整帧周期确实跨过到期边界")
	_near(service._elapsed, result.overshoot, "Timer 越界量保留在下一周期余量中")
	_near(result.remaining, LootService.RESPAWN_TIME - result.overshoot, "下一次计划期限扣除越界量")
	print("STATUS_SERVICES_LOOT_OVERSHOOT seconds=%.6f carried=%.6f" % [result.overshoot, service._elapsed])

func _case_creature_rng() -> void:
	var root := Node2D.new()
	_host.add_child(root)
	var resource := load("res://creature/resources/zed_shooter.tres").duplicate(true) as CreatureResource
	resource.drop_max_distance = INF
	resource.drop_chance = 0.5
	resource.drop_items = PackedInt32Array([ItemTestIds.PROJECT_ROPE, ItemTestIds.PROJECT_BANDAGE])
	var creature := resource.scene.instantiate() as CreatureBody
	creature.setup(resource)
	root.add_child(creature)
	creature.set_physics_process(false)
	creature.weapon = ShooterWeapon.new()
	creature.weapon.weapon_item_id = ItemTestIds.PROJECT_PM
	creature.weapon.mag_drop_max = 8
	creature.weapon.bonus_ammo_item_id = ItemTestIds.PROJECT_9X18_AMMO
	var service := _loot(_host, [_player])
	var states: Array[int] = []
	for seed_value in range(32):
		creature.rng.seed = seed_value
		creature._drop_loot()
		states.append(creature.rng.state)
	service.unbind_world()
	for seed_value in range(32):
		creature.rng.seed = seed_value
		var initial := creature.rng.state
		var dropped := creature._drop_loot()
		_check(dropped.is_empty() and creature.rng.state != initial and creature.rng.state == states[seed_value],
			"无服务也保留枪耐久、弹仓、额外弹药和普通掉落抽签 seed=%d" % seed_value)
	print("STATUS_SERVICES_CREATURE_RNG seeds=32 with_without_service_equal=true")

func _case_combat_test_loot() -> void:
	var scene := load("res://test/combat_test.tscn").instantiate() as Node2D
	_host.add_child(scene)
	var player := scene.get_node("Entities/Player") as Player
	var service := scene.get_node("LootSystem") as LootService
	player.set_physics_process(false)
	player.status.process_mode = Node.PROCESS_MODE_DISABLED
	service.set_physics_process(false)
	service.respawn_timer.stop()
	_check(LootProvider.service_for(player) == service and service.entities_root == scene.get_node("Entities"), "调试靶场绑定自己的服务与实体容器")
	var arrow := load("res://combat/arrow.tscn").instantiate() as ArrowProjectile
	service.entities_root.add_child(arrow)
	arrow.set_physics_process(false)
	arrow.launch(player.ranged_firer, player.global_position + Vector2(2500, 0), 0.0,
		ItemCreator.get_resource(ItemTestIds.PROJECT_CRAFTED_ARROW), 50.0, 500.0, 1.0, false)
	var recovered := {"item": null}
	arrow.finished.connect(func(_pos: Vector2, item: Item) -> void: recovered.item = item)
	arrow.step(1.0)
	_check(recovered.item != null and recovered.item.get_item_id() == ItemTestIds.PROJECT_CRAFTED_ARROW,
		"靶场中自制箭（本项目物品 id 11，Crafted Arrow）实际飞完后可回收")
	var ground := ItemTestWorld.world(recovered.item)
	_check(ground != null and ground.get_parent() == service.entities_root, "回收箭挂在靶场实体容器")
	service.tick(LootService.RESPAWN_TIME)
	await _frames(2)
	_check(not is_instance_valid(arrow) and not is_instance_valid(ground), "靶场弹道节点和远处回收箭均实际释放")
	print("STATUS_SERVICES_COMBAT_TEST arrow_recovered=true arrow_culled=true")

func _case_loot_reentry() -> void:
	var service := _loot(_host, [_player])
	var initial_state := service.rng.state
	var pool := service.table.pools[LootTable.GENERAL]
	var first := service.spawn_at(Vector2(100, 0), pool, _host)
	_check(first != null and service.rng.state != initial_state, "重入前实际生成物品并推进随机状态")
	service.tick(LootService.RESPAWN_TIME - 7.0)
	var state := service.rng.state
	var expected_rng := RandomNumberGenerator.new()
	expected_rng.seed = service.rng.seed
	expected_rng.state = state
	var expected_sequence: Array[int] = []
	for draw in range(8):
		expected_sequence.append(service.roll(pool, expected_rng))
	var timer_left := service.respawn_timer.time_left
	get_tree().root.remove_child(_host)
	await _frames(2)
	get_tree().root.add_child(_host)
	_check(service.rng.state == state, "世界重入保留随机状态")
	var actual_sequence: Array[int] = []
	for draw in range(8):
		actual_sequence.append(service.roll(pool))
	_check(actual_sequence == expected_sequence and service.rng.state == expected_rng.state, "世界重入后下一段抽取序列和最终随机状态均连续")
	print("STATUS_SERVICES_REENTRY rng_advanced=%s state_preserved=%s next_draws_match=%s" % [state != initial_state,
		service.rng.state == expected_rng.state, actual_sequence == expected_sequence])
	_near(service.respawn_timer.time_left, timer_left, "世界重入保留周期余量")
	service.tick(7.0)
	_check(service.metrics(_host).cycles == 1, "重入后余量累计为一个完整周期")

func _case_scaled_regions(scale_value: Vector2) -> void:
	var building := load(BUILDING_SCENE).instantiate() as Building
	building.position = Vector2(500, 500)
	building.scale = scale_value
	_host.add_child(building)
	building.interior_zone.set_deferred("monitoring", false)
	await _frames()
	var bounds := building.roof_zone.global_transform * building.roof_zone.bounds_rect()
	var points := [Vector2(bounds.get_center().x, bounds.position.y - 1), Vector2(bounds.get_center().x, bounds.position.y + 1),
		Vector2(bounds.get_center().x, bounds.end.y - 1), Vector2(bounds.get_center().x, bounds.end.y + 1),
		Vector2(bounds.position.x - 1, bounds.get_center().y), Vector2(bounds.position.x + 1, bounds.get_center().y),
		Vector2(bounds.end.x - 1, bounds.get_center().y), Vector2(bounds.end.x + 1, bounds.get_center().y)]
	for point in points:
		_player.global_position = point
		await _frames()
		_near(building.get_node("Outside").self_modulate.a, 0.25 if bounds.has_point(point) else 1.0, "缩放 / 镜像屋顶全局边缘内外 1 px：%s" % point)
	var heli := load(HELI_CRASH_SCENE).instantiate() as Node2D
	heli.position = Vector2(2000, 2000)
	heli.scale = scale_value
	_host.add_child(heli)
	var fader := heli.get_node("BehindFader") as BehindFader
	var main_sprite := heli.get_node("Sprite") as Sprite2D
	var tail_sprite := heli.get_node("Sprite2D") as Sprite2D
	var wreck_bounds := (main_sprite.global_transform * main_sprite.get_rect()).merge(tail_sprite.global_transform * tail_sprite.get_rect())
	var left := wreck_bounds.position.x
	var right := wreck_bounds.end.x
	var threshold := heli.global_position.y
	var center := wreck_bounds.get_center().x
	for point in [Vector2(center, threshold - 1), Vector2(center, threshold + 1),
		Vector2(left - 1, threshold - 10), Vector2(left + 1, threshold - 10),
		Vector2(right - 1, threshold - 10), Vector2(right + 1, threshold - 10)]:
		_player.global_position = point
		await _frames()
		var inside: bool = point.x >= left and point.x <= right and point.y < threshold
		_fader_alpha(fader, 0.4 if inside else 1.0, "缩放 / 镜像残骸全局边缘内外 1 px：%s" % point)
	print("STATUS_SERVICES_GLOBAL_REGION scale=%s roof_edges=8 fader_edges=6" % scale_value)
