extends Node

const Support = preload("res://dev_res/verify/verify_support.gd")
const Regressions = preload("res://dev_res/verify/survival_regressions.gd")
const LifecycleRegressions = preload("res://dev_res/verify/survival_lifecycle_regressions.gd")
const CLOTHING_PATHS := ["down_jacket", "warm_hat", "hunter_pants"]
const COLD := [[6.0, 1.0, 1.0], [7.0, 2.0, 2.0], [8.0, 3.0, 3.0]]
var _regressions = Regressions.new()
var _lifecycle_regressions = LifecycleRegressions.new()
var _cases: Array[Dictionary] = []
var _log: Support.EngineLog
var _failed := 0
var _case_failed := false
var _host: Node2D
var _clock: GameClock
var _weather: GameWeather
var _player: Player
var _status: PlayerStatus
var _case_name := ""

func run(args: Dictionary, engine_log: Support.EngineLog) -> Dictionary:
	_log = engine_log
	_register()
	var saved := [GameConfig.difficulty, GameConfig.level, GameConfig.game_mode, GameConfig._density,
		TimeSystem.total_minutes, TimeSystem.day_count, TimeSystem.survival_seconds, TimeSystem.is_physics_processing()]
	TimeSystem.set_physics_process(false)
	var count := 0
	for entry in _cases:
		if args.has("--case") and not args["--case"] in entry.name:
			continue
		count += 1
		_case_name = entry.name
		_case_failed = false
		GameConfig.difficulty = GameConfig.Difficulty.REGULAR
		GameConfig.game_mode = GameConfig.GameMode.NORMAL
		_host = Node2D.new()
		_host.add_to_group(&"game_world")
		add_child(_host)
		_clock = GameClock.new()
		_host.add_child(_clock)
		_clock.set_physics_process(false)
		_clock.reset_run()
		_weather = GameWeather.new()
		_weather.setup(_clock)
		_host.add_child(_weather)
		_player = load("res://character/player/player.tscn").instantiate()
		_player.position = Vector2(2000, 2000)
		_host.add_child(_player)
		_player.set_physics_process(false)
		_player.set_input_enabled(false)
		_status = _player.status
		_status.set_physics_process(false)
		_status.setup_environment(_clock, _weather)
		_quiet(_status)
		await _frames(3)
		await entry.callback.call()
		_host.queue_free()
		await _frames(3)
		for event in _log.take_events():
			if event.type != Logger.ERROR_TYPE_WARNING:
				_check(false, "ENGINE " + event.message)
		_failed += int(_case_failed)
		print("CASE=%s RESULT=%s" % [_case_name, "FAIL" if _case_failed else "PASS"])
	GameConfig.difficulty = saved[0]
	GameConfig.level = saved[1]
	GameConfig.game_mode = saved[2]
	GameConfig._density = saved[3]
	TimeSystem.total_minutes = saved[4]
	TimeSystem.day_count = saved[5]
	TimeSystem.survival_seconds = saved[6]
	TimeSystem.set_physics_process(saved[7])
	return {"cases": count, "failed": _failed + int(count == 0)}

func _register() -> void:
	_add("clock_full_day_signals", _clock_day)
	_add("clock_phase_boundaries_and_remainder", _clock_boundaries)
	_add("clock_automatic_pause_scale_death_and_multiple_worlds", _clock_automatic)
	_add("clock_density_last_write_and_level_preserves_survival", _density)
	_add("weather_probability_stop_and_remainder", _weather_probability)
	_add("weather_large_step_and_milestone", _weather_steps)
	_add("weather_injection_exit_and_reentry", _weather_lifecycle)
	for difficulty in range(3):
		for night in range(2):
			for rain in range(2):
				for eave in range(2):
					for heat in range(2):
						for clothing in range(3):
							_add("temperature_%d_%d_%d_%d_%d_%d" % [difficulty,night,rain,eave,heat,clothing],
								_temperature.bind(difficulty, bool(night), bool(rain), bool(eave), bool(heat), clothing))
	_add("heat_overlap_addition_lifetime_and_light", _heat_lifecycle)
	_add("cold_damage_continuing_neutral_and_rewarming", _cold_damage)
	_add("heatstroke_instant_threshold_and_health", _heatstroke)
	_add("cold_infection_probability_and_fixed_cadence", _cold_infection)
	for field in ["hunger", "thirst", "temperature"]:
		_add("infection_recovery_%s_79" % field, _recovery_low.bind(field))
	_add("infection_recovery_bleeding_and_injected_success_failure", _recovery)
	_add("infection_continuous_decay", _infection_decay)
	for path in ["rabbit_meat", "raw_steak", "cooked_rabbit_meat", "cooked_steak"]:
		_add("food_completion_%s" % path, _food.bind(path))
	for path in ["cloudberry", "nuko_cola", "vitamins"]:
		_add("vitamins_wait_duration_%s" % path, _vitamin_item.bind(path))
	_add("vitamins_health_gate_infection_and_replacement", _vitamin_gate)
	_add("tetracycline_wait_cure_cancel_death_and_healthy", _tetracycline)
	_add("consumption_result_identity_cancellation_and_reentry", _consumption)
	_add("building_roof_indoor_and_observer_rebind", _building)
	_add("night_detection_radius_light_and_wall", _night_detection)
	_add("atmosphere_tint_audio_particles_and_reentry", _atmosphere)
	_add("time_ui_dawn_expiry_and_rebind", _time_ui)
	_add("empty_magazine_trigger_only_without_reserve", _empty_magazine)
	_add("sprite_overlap_visible_pixels_and_transparent_padding", _sprite_overlap)
	_add("consumption_depleted_identity_and_clamped_result", _depleted_consumption)
	_regressions.register(self)
	_lifecycle_regressions.register(self)

func _add(label: String, callback: Callable) -> void:
	_cases.append({"name": "survival/" + label, "callback": callback})

func _check(value: bool, message: String) -> void:
	if not value:
		_case_failed = true
		print("FAIL %s %s" % [_case_name, message])

func _near(actual: float, expected: float, message: String) -> void:
	_check(absf(actual - expected) < 0.0001, "%s expected=%f actual=%f" % [message, expected, actual])

func _frames(count: int) -> void:
	for index in range(count):
		await get_tree().physics_frame
		await get_tree().create_timer(0.0, true, true, true).timeout

func _quiet(status: PlayerStatus) -> void:
	status.hunger_decrease_rate = 0.0
	status.thirst_decrease_rate = 0.0
	status.health = 100.0
	status.hunger = 40.0
	status.thirst = 40.0
	status.temperature = 50.0

func _clothe(configuration: int) -> void:
	for path in CLOTHING_PATHS:
		var resource: GearResource = load("res://item/res/gear/%s.tres" % path)
		var slot := PlayerInventory.get_equipment_type(ItemCreator.create_from_resource(resource))
		_player.inventory.equipment_slots[slot] = null
		if configuration > 0:
			var item := ItemCreator.create_item_from_id(resource.id) as Gear
			item.durability = 100.0 if configuration == 1 else 50.0
			_check(_player.inventory.put_to_inventory(item), "衣物装备")

func _source(heat: float, eave: bool = false, light: bool = false) -> HeatSource:
	var source := HeatSource.new()
	source.heat_value = heat
	source.is_eave = eave
	source.provides_light = light
	source.position = _player.position
	var collision := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(100, 100)
	collision.shape = shape
	source.add_child(collision)
	_host.add_child(source)
	return source

func _neutral() -> void:
	_status.setup_environment(null, null)

func _clock_day() -> void:
	var signals := [0,0,0,0,0]
	_clock.minute_changed.connect(func(_m: int) -> void: signals[0] += 1)
	_clock.hour_changed.connect(func(_h: int) -> void: signals[1] += 1)
	_clock.day_changed.connect(func(_d: int) -> void: signals[2] += 1)
	_clock.day_phase_changed.connect(func(_n: bool) -> void: signals[3] += 1)
	_clock.dawn_reached.connect(func(_d: int) -> void: signals[4] += 1)
	_check(_clock.total_minutes == 361 and _clock.day_count == 1, "新游戏 06:01 第一天")
	_clock.advance(2160.0)
	_check(signals == [1440,24,1,2,1], "整日信号 %s" % [signals])
	_check(_clock.total_minutes == 361 and _clock.day_count == 2, "整日时刻")
	_near(_clock.survival_seconds, 2160.0, "连续存活")
	print("CLOCK_DAY minutes=%d hours=%d days=%d phases=%d dawns=%d" % signals)

func _clock_boundaries() -> void:
	_clock.reset_run(1439)
	_clock.advance(1.49)
	_check(not _clock.is_night(), "午夜前")
	_clock.advance(0.01)
	_check(_clock.total_minutes == 0 and _clock.is_night(), "午夜翻转")
	_clock.reset_run(359)
	_clock.advance(1.5)
	_check(not _clock.is_night() and _clock.total_minutes == 360, "06:00 翻转")
	_clock.advance(0.7)
	_near(_clock.minute_remaining, 0.8, "分钟余量")
	var before := _clock.survival_seconds
	for delta in [0.0,-1.0,INF,NAN]: _clock.advance(delta)
	_near(_clock.survival_seconds, before, "非法时间拒绝")

func _clock_automatic() -> void:
	_clock.track_world(_host, _player)
	_clock.track_world(self, _player)
	_clock.set_physics_process(true)
	var start := _clock.survival_seconds
	await _frames(60)
	_near(_clock.survival_seconds - start, 1.0, "多登记每帧只推进一次")
	get_tree().paused = true
	start = _clock.survival_seconds
	await _frames(4)
	_near(_clock.survival_seconds, start, "全树暂停")
	get_tree().paused = false
	Engine.time_scale = 2.0
	start = _clock.survival_seconds
	await _frames(30)
	_near(_clock.survival_seconds - start, 1.0, "时间倍率")
	Engine.time_scale = 1.0
	_player.status.health = 0.0
	start = _clock.survival_seconds
	await _frames(4)
	_near(_clock.survival_seconds, start, "死亡停止自动时间")
	_clock.set_physics_process(false)

func _density() -> void:
	GameConfig.difficulty = GameConfig.Difficulty.VETERAN
	_clock.initialize_level(2)
	_check(GameConfig.zed_per_base() == 6, "高关卡覆盖")
	_clock.advance(180)
	_check(GameConfig.zed_per_base() == 5, "180 秒覆盖中档")
	_clock.initialize_level(3)
	_near(_clock.survival_seconds, 180, "换关不清零")
	_clock.advance(2820)
	_check(GameConfig.zed_per_base() == 5, "3000 秒覆盖中档")
	_clock.advance(2000)
	_check(GameConfig.zed_per_base() == 6, "5000 秒覆盖高档")
	_clock.initialize_level(0)
	_check(GameConfig.zed_per_base() == 5, "换关最后写入")

func _weather_probability() -> void:
	_weather.rng.seed = 12077
	var starts := 0
	for trial in range(10000):
		_weather.set_weather(false, GameWeather.Precipitation.RAIN)
		_weather.check_remaining = 360.0
		_weather.advance(360.0)
		starts += int(_weather.is_raining)
	_check(starts > 2350 and starts < 2650, "固定种子 25% 统计")
	_weather.set_weather(true, GameWeather.Precipitation.RAIN)
	_weather.rng.seed = _seed_for(0.25, true)
	var state := _weather.rng.state
	_weather.advance(361.25)
	_check(_weather.is_raining and state != _weather.rng.state, "下雨检查同次重新起雨")
	_near(_weather.check_remaining, 358.75, "检查余量")
	print("WEATHER_TRIALS=10000 STARTS=%d" % starts)

func _weather_steps() -> void:
	_weather.reset_weather(877)
	_weather.advance(10000.75)
	var expected := [_weather.is_raining, _weather.check_remaining, _weather.rng.state]
	_weather.reset_weather(877)
	for step in range(10000): _weather.advance(1.0)
	_weather.advance(0.75)
	_check(expected == [_weather.is_raining, _weather.check_remaining, _weather.rng.state], "大小步长随机一致")
	for level in range(4):
		_clock.initialize_level(level)
		_check(_weather.rains_level == (GameWeather.Precipitation.BLIZZARD if level >= 2 else GameWeather.Precipitation.RAIN), "关卡初值")
	_clock.initialize_level(0)
	_clock.advance(5000.0)
	_check(_weather.rains_level == GameWeather.Precipitation.BLIZZARD, "5000 秒升级")
	_clock.reset_run()
	GameConfig.game_mode = GameConfig.GameMode.MORE_ZEDS
	_clock.advance(5000.0)
	_check(_weather.rains_level == GameWeather.Precipitation.RAIN, "特殊模式不升级")

func _weather_lifecycle() -> void:
	_check(_weather.clock == _clock, "入树保留显式时钟")
	_host.remove_child(_weather)
	_clock.advance(2.0)
	_near(_weather.check_remaining, 360.0, "离树解绑")
	_host.add_child(_weather)
	_clock.advance(2.0)
	_near(_weather.check_remaining, 358.0, "重入恢复一次订阅")

func _temperature(difficulty: int, night: bool, rain: bool, eave: bool, heat: bool, clothing: int) -> void:
	GameConfig.difficulty = difficulty
	_quiet(_status)
	_clock.reset_run(120 if night else 720)
	_weather.set_weather(rain, GameWeather.Precipitation.RAIN)
	_clothe(clothing)
	if eave: _source(0.0, true)
	if heat: _source(15.0)
	await _frames(3)
	var expected: float = [0.0,16.0,8.0][clothing] - COLD[difficulty][0]
	if night: expected -= COLD[difficulty][1]
	if rain and not eave: expected -= COLD[difficulty][2]
	if heat: expected += 15.0
	_near(_status.compute_temperature_delta(), expected, "即时体温独立公式")
	_status.tick(1.0)
	_near(_status.temperature, 50.0 + expected / 10.0, "体温条每秒量")
	_near(_status.clothing_heat_sum(), [0.0,16.0,8.0][clothing], "衣物有效保暖")

func _heat_lifecycle() -> void:
	var a := _source(15.0, true, true)
	var b := _source(5.0)
	await _frames(3)
	_near(_status.compute_temperature_delta(), 13.0, "热源相加")
	_check(_status.is_under_eave() and _status.heat_probe.is_illuminated(), "屋檐与光照")
	a.active = false
	_near(_status.compute_temperature_delta(), -2.0, "停用立即过滤")
	_check(not _status.is_under_eave() and not _status.heat_probe.is_illuminated(), "停用标记立即过滤")
	b.position += Vector2(300,0)
	await _frames(3)
	_near(_status.compute_temperature_delta(), -7.0, "移出源区域")
	a.active = true
	a.queue_free()
	_near(_status.compute_temperature_delta(), -7.0, "排队删除立即过滤")

func _cold_damage() -> void:
	_status.temperature = 0.0
	_status.tick(5.0)
	_near(_status.health, 99.75, "持续降温独立冷伤")
	_neutral()
	_status.health = 100.0
	_status.tick(5.0)
	_near(_status.health, 100.0, "零温中性环境无冷伤")
	_status.cure_infection()
	_status.setup_environment(_clock, _weather)
	_source(15.0)
	await _frames(3)
	_status.tick(5.0)
	_near(_status.health, 100.0, "回暖无冷伤")
	_check(_status.temperature > 0.0, "回暖条增长")

func _heatstroke() -> void:
	_status.temperature = 100.0
	_status.tick()
	_check(not _status.is_bleeding and _status.health == 100.0, "条满不触发中暑")
	var source := _source(107.0)
	await _frames(3)
	_status.tick()
	_check(not _status.is_bleeding, "即时体温恰好阈值")
	source.heat_value = 108.0
	_status.tick()
	_check(_status.is_bleeding and _status.health == 5.0, "超过即时阈值生命与出血")
	_status.health = 3.0
	_status.tick()
	_check(_status.health < 3.0, "中暑不增加低生命")

func _cold_infection() -> void:
	_status.survival_rng.seed = 51733
	var hits := 0
	for trial in range(10000):
		_status.health = 100.0
		_status.temperature = 0.0
		_status.is_sick = false
		_status.tick(5.0)
		hits += int(_status.is_sick)
	_check(hits > 4250 and hits < 4550, "44% 冷感染统计")
	_status.is_sick = false
	var state := _status.survival_rng.state
	for step in range(49): _status.tick(0.1)
	_check(state == _status.survival_rng.state, "不足五秒不重复掷骰")
	_status.tick(0.1)
	_check(state != _status.survival_rng.state, "五秒边界一次抽样")
	print("COLD_INFECTION_TRIALS=10000 HITS=%d" % hits)

func _recovery_low(field: String) -> void:
	_neutral()
	_status.hunger = 80.0
	_status.thirst = 80.0
	_status.temperature = 80.0
	_status.set(field, 79.0)
	_status.is_sick = true
	var state := _status.survival_rng.state
	_status._check_infection()
	_check(_status.is_sick and state == _status.survival_rng.state, "79 无恢复抽样")

func _seed_for(chance: float, success: bool) -> int:
	var rng := RandomNumberGenerator.new()
	for value in range(100):
		rng.seed = value
		if (rng.randf() < chance) == success: return value
	return -1

func _recovery() -> void:
	_neutral()
	_status.hunger = 81.0
	_status.thirst = 81.0
	_status.temperature = 80.0
	_status.is_sick = true
	_status.is_bleeding = true
	_status.survival_rng.seed = _seed_for(0.5,true)
	var state := _status.survival_rng.state
	_status._check_infection()
	_check(_status.is_sick and state == _status.survival_rng.state, "出血禁止恢复")
	_status.stop_bleeding()
	_status.survival_rng.seed = _seed_for(0.5,false)
	_status._check_infection()
	_check(_status.is_sick, "恢复掷骰失败")
	_status.survival_rng.seed = _seed_for(0.5,true)
	_status.tick(4.9)
	_check(_status.is_sick, "恢复不随每次步进抽样")
	_status.tick(0.1)
	_check(not _status.is_sick, "五秒符合阈值抽样成功")

func _infection_decay() -> void:
	_neutral()
	_status.is_sick = true
	_status.tick(5.0)
	_near(_status.hunger,39.0,"感染五秒饥饿附加掉一")
	_near(_status.thirst,39.0,"感染五秒口渴附加掉一")

func _food(path: String) -> void:
	_neutral()
	var resource: StatusItemResource = load("res://item/res/status_item/%s.tres" % path)
	var raw := not path.begins_with("cooked")
	_near(resource.consumable.use_seconds,3.0,"肉类等待")
	_near(resource.consumable.infection_chance,0.5 if raw else 0.0,"熟生感染数据")
	var signals: Array = []
	_status.consumption_finished.connect(func(id: int, result: ItemUseResult) -> void: signals.append([id,result]))
	_status.survival_rng.seed = _seed_for(0.5,true)
	_check(_status.begin_item_use(resource,PlayerStatus.ItemUseKind.CONSUME),"消费开始")
	_status.tick(2.99)
	_check(not _status.is_sick and signals.is_empty(),"等待未满无效果")
	_status.tick(0.01)
	_check(_status.is_sick == raw and signals.size() == 1,"完成后感染与一次通知")
	_check(signals[0][0] == resource.id and signals[0][1].infection_applied == raw,"消费结果")

func _vitamin_item(path: String) -> void:
	_neutral()
	var resource: NumberItemResource = load("res://item/res/number_item/vitamins.tres") if path == "vitamins" \
		else load("res://item/res/status_item/%s.tres" % path)
	var duration := 30.0 if path == "cloudberry" else 60.0
	_status.begin_item_use(resource,PlayerStatus.ItemUseKind.CONSUME)
	_status.tick(1.99)
	_check(not _status.vitamins_active,"两秒等待前无维生素")
	_status.tick(0.01)
	_near(_status.vitamin_remaining,duration,"完成持续期")
	_status.tick(duration - 0.01)
	_check(_status.vitamins_active,"期限前仍生效")
	_status.tick(0.01)
	_check(not _status.vitamins_active,"准确到期")

func _vitamin_gate() -> void:
	_neutral()
	_status.health = 50.0
	_status.start_vitamins(60.0)
	_status.tick(5.0)
	_near(_status.health,50.0,"非健康不能回血")
	_status.hunger = 100.0
	_status.thirst = 100.0
	_status.temperature = 100.0
	_status.tick(5.0)
	_near(_status.health,53.5,"健康基础回血与维生素同量加成")
	_check(_status.request_infection(1.0),"维生素期间仍可感染")
	_status.cure_infection()
	_status.start_vitamins(30.0)
	_near(_status.vitamin_remaining,30.0,"新效果覆盖期限")
	_status.tick(30.0)
	_status.cure_infection()
	_check(_status.request_infection(1.0),"到期公共感染入口")

func _tetracycline() -> void:
	_neutral()
	var resource: NumberItemResource = load("res://item/res/number_item/tetracycline.tres")
	_check(not _status.begin_item_use(resource,PlayerStatus.ItemUseKind.CONSUME),"健康拒绝抗生素")
	_status.is_sick = true
	_status.begin_item_use(resource,PlayerStatus.ItemUseKind.CONSUME)
	_status.tick(2.99)
	_check(_status.is_sick,"三秒前不治愈")
	_status.tick(0.01)
	_check(not _status.is_sick,"三秒治疗完成")
	_status.is_sick = true
	_status.begin_item_use(resource,PlayerStatus.ItemUseKind.CONSUME)
	_status.cancel_item_use()
	_status.tick(4.0)
	_check(_status.is_sick,"取消无治疗")
	_status.begin_item_use(resource,PlayerStatus.ItemUseKind.CONSUME)
	_status.health = 0.0
	_check(_status.pending_consumption_id == -1,"死亡清待完成身份")

func _consumption() -> void:
	_neutral()
	var resource: NumberItemResource = load("res://item/res/status_item/cloudberry.tres")
	var signals: Array = []
	_status.consumption_finished.connect(func(id: int, result: ItemUseResult) -> void:
		signals.append([id,result])
		if signals.size() == 1: _status.begin_item_use(resource,PlayerStatus.ItemUseKind.CONSUME,0.5))
	_status.begin_item_use(resource,PlayerStatus.ItemUseKind.CONSUME,0.25)
	_check(_status.pending_consumption_id == resource.id,"稳定项目身份")
	_status.tick(2.0)
	_check(signals.size() == 1 and not _status.can_use_item(),"完成订阅方可重入消费")
	_near(signals[0][1].portion,0.25,"份量结果")
	_near(signals[0][1].hunger_gain,resource.consumable.hunger*0.25,"实际营养结果")
	_check(_player.state_machine.combat_input_enabled == false,"新等待保留输入锁")
	_status.cancel_item_use()
	_status.tick(3.0)
	_check(signals.size() == 1,"取消不通知")
	_status.begin_item_use(resource,PlayerStatus.ItemUseKind.CONSUME)
	_status.health = 0.0
	_status.tick(3.0)
	_check(signals.size() == 1,"死亡不通知")

func _building() -> void:
	var building: Building = load("res://environment/building/village_yellow.tscn").instantiate()
	building.position = _player.position
	_host.add_child(building)
	_player.position += Vector2(0,-200)
	await _frames(3)
	_check(not _status.is_under_eave(),"屋后不挡雨")
	_near(building.get_node("Inside").self_modulate.a,1.0,"屋后地板")
	_player.global_position = building.interior_zone.get_child(0).global_position
	await _frames(4)
	_check(_status.is_under_eave(),"室内挡雨")
	_near(_status.compute_temperature_delta(),-3.0,"室内暖区四点")
	_near(building.get_node("Outside").self_modulate.a,0.0,"室内屋顶")
	_near(building.get_node("Door").self_modulate.a,0.25,"室内门")
	_player.position += Vector2(500,0)
	await _frames(3)
	_check(not _status.is_under_eave(),"玩家移出立即同步探针")
	var observer: Player = load("res://character/player/player.tscn").instantiate()
	observer.position = building.interior_zone.get_child(0).global_position
	_host.add_child(observer)
	observer.set_physics_process(false)
	observer.status.set_physics_process(false)
	observer.status.setup_environment(_clock,_weather)
	await _frames(3)
	_check(observer.status.is_under_eave() and not _status.is_under_eave(),"更换观察者各自探针")
	_near(building.get_node("Door").self_modulate.a,0.25,"新观察者室内门")

func _night_detection() -> void:
	var resource: CreatureResource = load("res://creature/resources/zed_normal.tres")
	var creature := resource.scene.instantiate() as CreatureBody
	creature.setup(resource)
	creature.position = _player.position + Vector2(176,0)
	_host.add_child(creature)
	creature.target = _player
	creature.set_physics_process(false)
	TimeSystem.total_minutes = 120
	await _frames(3)
	creature._think()
	_check(not creature.target_visible,"夜间 176 无光照")
	creature.position.x -= 1.0
	creature._think()
	_check(creature.target_visible,"夜间 175 可见")
	creature.position.x += 100.0
	var light := _source(0.0,false,true)
	await _frames(3)
	creature._think()
	_check(creature.target_visible,"夜间有光照仍受正常范围约束")
	light.active = false
	creature._think()
	_check(not creature.target_visible,"停用光源")
	TimeSystem.total_minutes = 720
	creature._think()
	_check(creature.target_visible,"白天正常范围")
	var wall := StaticBody2D.new()
	wall.collision_layer = PhysicsLayers.WORLD
	var collision := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(10,100)
	collision.shape = shape
	wall.add_child(collision)
	wall.position = (_player.position + creature.position) / 2.0
	_host.add_child(wall)
	await _frames(3)
	creature._think()
	_check(not creature.target_visible,"白天墙体挡视线")
	TimeSystem.total_minutes = 120
	light.active = true
	creature._think()
	_check(not creature.target_visible,"光照不绕过墙体")

func _atmosphere() -> void:
	var tint := CanvasModulate.new()
	_host.add_child(tint)
	var view := WorldAtmosphere.new()
	view.tint = tint
	_host.add_child(view)
	_clock.reset_run(0)
	view.setup(_clock,_weather,_player,0)
	_near(tint.color.r,1.0,"午夜开始渐暗")
	_clock.advance(90.0)
	_near(tint.color.r,25.0/255.0,"一小时夜幕暗度")
	_clock.reset_run(300)
	_clock.advance(90.0)
	_near(tint.color.r,1.0,"黎明一小时变亮")
	_weather.set_weather(true,GameWeather.Precipitation.RAIN)
	_check(view.particles.emitting and not view.particles.local_coords,"世界粒子")
	_near(view._material.initial_velocity_min,700,"雨速")
	_near(view._material.angle_min,80.0,"雨条旋转下界")
	_near(view._material.angle_max,110.0,"雨条旋转上界")
	_check(view._material.particle_flag_disable_z,"平面粒子旋转生效")
	_weather.set_weather(true,GameWeather.Precipitation.BLIZZARD)
	_near(view._material.initial_velocity_max,150,"雪速")
	_near(view._material.scale_max,3.0,"雪缩放")
	view.precipitation_audio.advance(2.0)
	var channel := view.precipitation_audio.players[view.precipitation_audio._selected]
	_near(channel.volume_db,-5.0,"天气声音淡入")
	_host.remove_child(view)
	_check(not channel.playing,"离树停止声音")
	_host.add_child(view)
	await _frames(3)
	_check(view.particles.emitting,"重入恢复天气")

func _time_ui() -> void:
	var previous_locale := TranslationServer.get_locale()
	TranslationServer.set_locale("zh")
	var ui := TimeUI.new()
	_host.add_child(ui)
	ui.setup(_clock)
	_check(ui.time_label.text == "06:01","当前时刻")
	_clock.reset_run(359)
	_clock.advance(1.5)
	_check(ui.day_label.visible and ui.day_label.text.is_empty(),"黎明提示从空文本开始")
	_clock.advance(1.2)
	_check(ui.day_label.text == "第 1 天","逐段完成提示")
	_clock.advance(3.0)
	_check(not ui.day_label.visible,"提示到期")
	ui.setup(null)
	_check(not ui.visible,"解绑隐藏")
	TranslationServer.set_locale(previous_locale)

func _empty_magazine() -> void:
	var weapon: RangedWeapon = ItemCreator.create_item_from_id(load("res://item/res/ranged_weapon/pm.tres").id)
	_check(_player.inventory.put_to_inventory(weapon),"装备空枪")
	_player.weapon_hands.set_held(PlayerInventory.EquipmentType.PISTOL)
	_player.set_input_enabled(true)
	var hud: WeaponHUD = load("res://gui/combat/weapon_hud.tscn").instantiate()
	_host.add_child(hud)
	hud.setup(_player)
	_check(not hud.ammo_label.visible and hud.ammo_label.text.is_empty(),"空仓无常驻弹药读数")
	_player.ranged_firer.trigger(true,Vector2.RIGHT)
	_check(hud.ammo_label.visible and hud.ammo_label.text == hud.tr("EMPTY MAGAZINE"),"扣扳机临时提示")
	await _frames(126)
	_check(not hud.ammo_label.visible and hud.ammo_label.text.is_empty(),"两秒后隐藏临时提示")
	hud.setup(null)
	_check(not hud.ammo_label.visible,"解绑清提示")

func _sprite_overlap() -> void:
	var first := Sprite2D.new()
	var second := Sprite2D.new()
	var pixels := Image.create(8,8,false,Image.FORMAT_RGBA8)
	pixels.fill(Color.TRANSPARENT)
	pixels.set_pixel(0,0,Color.WHITE)
	first.texture = ImageTexture.create_from_image(pixels)
	second.texture = first.texture
	_host.add_child(first)
	_host.add_child(second)
	second.position.x = 1.0
	_check(not Support.sprites_overlap(first,second),"透明矩形边缘不误报")
	second.position.x = 0.0
	_check(Support.sprites_overlap(first,second),"可见像素重叠必报")

func _depleted_consumption() -> void:
	_neutral()
	_player.set_input_enabled(true)
	_status.hunger = 99.0
	_status.thirst = 99.0
	var resource: StatusItemResource = load("res://item/res/status_item/cloudberry.tres")
	var item := ItemCreator.create_from_resource(resource)
	_check(_player.inventory.put_to_inventory(item),"实际消费库存")
	var notices: Array = []
	_status.consumption_finished.connect(func(id: int, result: ItemUseResult) -> void: notices.append([id,result]))
	var actions := _player.inventory.item_actions
	actions._consume(item)
	_check(item.is_depleted() and not _player.inventory._get_items().has(item),"开始消费整件移出")
	_status.tick(2.0)
	_check(notices.size() == 1 and notices[0][0] == resource.id,"耗尽后稳定消费身份")
	if not notices.is_empty():
		_near(notices[0][1].hunger_gain,1.0,"结果为夹取后增量")
