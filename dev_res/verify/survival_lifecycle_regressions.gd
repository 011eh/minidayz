extends RefCounted

var s: Node

func register(suite: Node) -> void:
	s = suite
	s._add("survival_lifecycle_vitamin_sound_natural_completion", _vitamin_sound)
	s._add("survival_lifecycle_hint_click_natural_completion", _hint_sound)
	s._add("survival_lifecycle_use_audio_transform_and_cleanup", _use_position)
	s._add("survival_lifecycle_time_ui_playerless_reentry", _time_reentry)
	s._add("survival_lifecycle_world_suspended_player_rebind", _suspended_rebind)
	for source in ["clock", "weather"]:
		s._add("survival_lifecycle_atmosphere_released_%s_while_disabled" % source, _released_source.bind(source))
	s._add("survival_lifecycle_atmosphere_setup_before_tree", _setup_before_tree)
	s._add("survival_lifecycle_weather_boundary_step_equivalence", _weather_boundaries)
	s._add("survival_lifecycle_weather_decimal_step_equivalence", _decimal_weather_steps)
	s._add("survival_lifecycle_weather_fractional_boundary", _fractional_boundary)
	s._add("survival_lifecycle_weather_immediate_silence", _immediate_silence)
	s._add("survival_lifecycle_death_stops_all_atmosphere_loops", _death_audio)
	for scope in ["tree", "world", "observer"]:
		s._add("survival_lifecycle_pause_stops_audio_%s" % scope, _pause_audio.bind(scope))
	s._add("survival_lifecycle_loop_player_pause_and_disable", _loop_pause)

func _consume_vitamins() -> NumberItemResource:
	s._neutral()
	s._player.set_input_enabled(true)
	var resource: NumberItemResource = load("res://item/res/number_item/vitamins.tres")
	var item := ItemCreator.create_from_resource(resource)
	s._check(s._player.inventory.store_item(item), "存入维生素 Vitamins（本项目物品 id 24）")
	var actions: ItemActions = s._player.inventory.item_actions
	actions._consume(item)
	return resource

func _vitamin_sound() -> void:
	var resource := _consume_vitamins()
	var shared_loop: bool = resource.consumable.use_sound.loop
	var audio: AudioStreamPlayer2D = (s._player.get_node("ItemUseAudio") as AudioStreamPlayer2D)
	s._check(audio != null and audio.playing, "菜单开始声已启动")
	var finished := [0]
	audio.finished.connect(func() -> void: finished[0] += 1)
	s._status.tick(resource.consumable.use_seconds)
	s._check(s._status.vitamins_active, "完整等待完成消费")
	await s.get_tree().create_timer(resource.consumable.use_sound.get_length() * 3.0 + 0.1, true, false, true).timeout
	s._check(not audio.playing and finished[0] == 1, "停钟后使用声仍自然结束一次")
	s._check(resource.consumable.use_sound.loop == shared_loop, "共享导入流循环标记不变")
	print("ONE_SHOT_USE finished=%d playing=%s shared_loop=%s" % [finished[0], audio.playing, shared_loop])

func _hint_sound() -> void:
	var ui := TimeUI.new()
	s._host.add_child(ui)
	ui.setup(s._clock)
	ui.schedule_entry_hint()
	var finished := [0]
	ui.click_audio.finished.connect(func() -> void: finished[0] += 1)
	var shared_stream := load("res://asset/media/effect/empty_click.ogg") as AudioStreamOggVorbis
	var shared_loop: bool = shared_stream.loop
	s._clock.advance(2.0)
	for index in range(4):
		s._clock.advance(0.3)
		s._check(ui.click_audio.playing, "每段点击声启动")
		await s.get_tree().create_timer(shared_stream.get_length() * 2.0 + 0.1, true, false, true).timeout
		s._check(not ui.click_audio.playing and finished[0] == index + 1, "每次点击自然结束且不循环")
	s._clock.advance(3.0)
	s._check(not ui.day_label.visible and not ui.click_audio.playing, "提示结束后无残留点击声")
	s._check(shared_stream.loop == shared_loop, "共享点击流循环标记不变")
	print("ONE_SHOT_HINT finished=%d playing=%s" % [finished[0], ui.click_audio.playing])

func _use_position() -> void:
	s._player.global_position = Vector2(600, 4000)
	_consume_vitamins()
	var audio: AudioStreamPlayer2D = (s._player.get_node("ItemUseAudio") as AudioStreamPlayer2D)
	s._check(audio.global_position.is_equal_approx(s._player.global_position), "远离原点仍位于玩家脚下")
	s._player.global_position += Vector2(2000, 300)
	s._check(audio.global_position.is_equal_approx(s._player.global_position), "移动后使用声立即跟随")
	var camera: Camera2D = s._player.get_node("Camera2D")
	camera.force_update_scroll()
	s._check(audio.global_position.distance_to(camera.get_screen_center_position()) < audio.max_distance, "使用声在玩家相机听距内")
	var reference: WeakRef = weakref(audio)
	s._player.remove_child(s._status)
	await s._frames(2)
	s._check(reference.get_ref() == audio and not audio.playing, "状态组件离树停止场景中的音频节点")
	s._player.add_child(s._status)
	s._status.cancel_item_use()
	_consume_vitamins()
	s._check((s._player.get_node("ItemUseAudio") as AudioStreamPlayer2D).global_position.is_equal_approx(s._player.global_position), "组件重入创建跟随声音")
	s._status.health = 0.0
	s._check(not (s._player.get_node("ItemUseAudio") as AudioStreamPlayer2D).playing, "死亡停止正在使用的声音")

func _world() -> GameWorld:
	var world: GameWorld = load("res://world.tscn").instantiate()
	s._host.add_child(world)
	while not world.is_world_ready:
		await s._frames(1)
	world.creature_spawner.set_process(false)
	world.creature_spawner.set_physics_process(false)
	for creature in world.entities.get_children():
		if creature is CreatureBody:
			creature.set_physics_process(false)
	world.player.set_physics_process(false)
	world.player.status.set_physics_process(false)
	return world

func _time_reentry() -> void:
	var world := await _world()
	world.bind_player(null)
	world.entities.get_node("Player").queue_free()
	await s._frames(3)
	s._host.remove_child(world)
	s._host.add_child(world)
	await s._frames(3)
	var replacement: Player = load("res://character/player/player.tscn").instantiate()
	world.entities.add_child(replacement)
	replacement.set_physics_process(false)
	replacement.status.set_physics_process(false)
	world.bind_player(replacement)
	s._check(world.time_ui.clock == TimeSystem and world.time_ui.visible, "无玩家重入后晚绑定恢复时间 UI")
	TimeSystem.advance(2.3)
	var first_segment := world.time_ui.tr("D|ay| |{day}").split("|")[0]
	s._check(world.time_ui.day_label.visible and world.time_ui.day_label.text == first_segment, "重入提示仍从两秒等待开始")
	var elapsed: float = world.time_ui._hint_elapsed
	world.bind_player(replacement)
	s._near(world.time_ui._hint_elapsed, elapsed, "普通重复绑定不重置播放中的提示")
	TimeSystem.advance(1.5)
	s._check(world.time_ui.time_label.text == "%02d:%02d" % [TimeSystem.hour(), TimeSystem.minute()], "恢复后的分钟订阅更新显示")

func _view(clock: GameClock = null, weather: GameWeather = null) -> WorldAtmosphere:
	var view := WorldAtmosphere.new()
	s._host.add_child(view)
	view.setup(s._clock if clock == null else clock, s._weather if weather == null else weather, s._player, 0)
	view.visual_rng.seed = 37
	return view

func _subscriptions(view: WorldAtmosphere) -> void:
	for pair in [[view.clock.hour_changed, view._on_hour], [view.clock.day_phase_changed, view._on_phase],
			[view.clock.run_reset, view._on_reset], [view.weather.weather_changed, view._refresh_weather],
			[view.weather.advanced, view.advance], [view.player.tree_exiting, view._on_observer_unavailable],
			[view.player.status.died, view._on_observer_unavailable],
			[view.player.status.heat_probe.environment_changed, view._refresh_precipitation_audio]]:
		var source: Signal = pair[0]
		var callback: Callable = pair[1]
		var matches := 0
		for connection in source.get_connections():
			matches += int(connection.callable == callback)
		s._check(matches == 1, "每项氛围订阅恰有一个连接")

func _suspended_rebind() -> void:
	var world := await _world()
	var view := world.atmosphere
	TimeSystem.reset_run(1439)
	WeatherSystem.set_weather(true, GameWeather.Precipitation.RAIN)
	TimeSystem.advance(1.0)
	s._check(view.particles.emitting and view.overlay.modulate.a > 0.0, "停用前降水已显示")
	world.entities.process_mode = Node.PROCESS_MODE_DISABLED
	world.bind_player(world.player)
	s._check(not world.player.can_process(), "绑定玩家仍有效但已停用")
	_subscriptions(view)
	_silent(view.ambient, "停用期间重绑不播放环境音")
	_silent(view.precipitation_audio, "停用期间重绑不播放天气音")
	s._check(not view.particles.emitting and not view.particles.visible, "停用期间重绑不启动粒子")
	TimeSystem.advance(0.25)
	s._near(view.overlay.modulate.a, 0.0, "挂起期间天气段不推进叠层")
	world.entities.process_mode = Node.PROCESS_MODE_INHERIT
	await s._frames(3)
	await s.get_tree().create_timer(0.0, true, false, true).timeout
	_subscriptions(view)
	s._check(view.ambient._stream == WorldAtmosphere.DAY_WINTER and view.ambient.players[view.ambient._selected].playing, "恢复后白天环境音播放")
	s._check(view.precipitation_audio._stream == WorldAtmosphere.RAIN_SOUND and view.precipitation_audio.players[view.precipitation_audio._selected].playing, "恢复后雨声播放")
	s._check(view.particles.emitting and view.particles.visible, "恢复后雨粒子显示")
	TimeSystem.advance(0.25)
	s._check(TimeSystem.is_night() and view.ambient._stream == WorldAtmosphere.NIGHT_WINTER, "跨午夜信号选择夜间音轨")
	TimeSystem.advance(10.0)
	s._near(view.overlay.modulate.a, 1.0, "恢复后叠层按天气段完成淡入")
	s._check(view.tint.color != Color.WHITE, "跨午夜后夜幕随时钟推进")
	WeatherSystem.set_weather(false, GameWeather.Precipitation.RAIN)
	_silent(view.precipitation_audio, "恢复后停雨立即停止全部天气声道")
	s._check(not view.particles.emitting, "恢复后停雨停止粒子发射")
	TimeSystem.advance(20.0)
	s._near(view.overlay.modulate.a, 0.0, "恢复后停雨叠层完成淡出")
	s._check(view.ground_effects.get_child_count() == 0, "恢复后旧地面雨效果全部结束")
	TimeSystem.day_phase_changed.disconnect(view._on_phase)
	WeatherSystem.advanced.disconnect(view.advance)
	world.player.status.heat_probe.environment_changed.disconnect(view._refresh_precipitation_audio)
	view._resume()
	view._resume()
	_subscriptions(view)
	print("SUSPENDED_REBIND subscriptions=8 rain_stopped=%s overlay=%.6f night=%s" % [not view.particles.emitting, view.overlay.modulate.a, TimeSystem.is_night()])

func _setup_before_tree() -> void:
	var view := WorldAtmosphere.new()
	view.setup(s._clock, s._weather, s._player, 0)
	s._host.add_child(view)
	await s._frames(2)
	_subscriptions(view)
	s._weather.set_weather(true, GameWeather.Precipitation.RAIN)
	s._check(view.ambient._selected >= 0 and view.ambient.players[view.ambient._selected].playing, "入树前绑定后首次入树播放环境音")
	s._check(view.particles.emitting and view.particles.visible, "入树前绑定后首次入树响应降水")

func _released_source(kind: String) -> void:
	var clock := GameClock.new()
	s._host.add_child(clock)
	clock.set_physics_process(false)
	clock.reset_run(120)
	var weather := GameWeather.new()
	weather.setup(clock)
	s._host.add_child(weather)
	var tint := CanvasModulate.new()
	s._host.add_child(tint)
	var view := WorldAtmosphere.new()
	view.tint = tint
	s._host.add_child(view)
	view.setup(clock, weather, s._player, 0)
	weather.set_weather(true, GameWeather.Precipitation.RAIN)
	await s._frames(2)
	s._check(view.particles.emitting and view.ambient.players[view.ambient._selected].playing, "释放前降水与环境音已显示")
	view.process_mode = Node.PROCESS_MODE_DISABLED
	if kind == "clock": clock.free()
	else: weather.free()
	view.process_mode = Node.PROCESS_MODE_INHERIT
	await s._frames(3)
	await s.get_tree().create_timer(0.0, true, false, true).timeout
	if kind == "weather":
		s._player.status.heat_probe.environment_changed.emit()
		clock.reset_run(300)
		view.advance(1.0)
	var errors: Array = s._log.take_events().filter(func(event: Dictionary) -> bool: return event.type != Logger.ERROR_TYPE_WARNING)
	s._check(errors.is_empty(), "恢复处理不访问已释放的注入来源 %s" % [errors.map(func(event: Dictionary) -> String: return event.message)])
	s._check(is_same(view.clock if kind == "clock" else view.weather, null), "恢复处理丢弃已释放来源的引用")
	_silent(view.ambient, "来源失效后环境音保持停止")
	_silent(view.precipitation_audio, "来源失效后天气音保持停止")
	s._check(not view.particles.emitting and not view.particles.visible, "来源失效后粒子停止且隐藏")
	s._near(view.overlay.modulate.a, 0.0, "来源失效后叠层清除")
	if kind == "clock":
		clock = GameClock.new()
		s._host.add_child(clock)
		clock.set_physics_process(false)
		clock.reset_run(120)
		weather.setup(clock)
	else:
		weather = GameWeather.new()
		weather.setup(clock)
		s._host.add_child(weather)
		weather.set_weather(true, GameWeather.Precipitation.RAIN)
	view.setup(clock, weather, s._player, 0)
	await s._frames(2)
	_subscriptions(view)
	s._check(view.ambient._stream == WorldAtmosphere.NIGHT_WINTER and view.ambient.players[view.ambient._selected].playing, "注入替代来源后恢复夜间环境音")
	s._check(view.particles.emitting and view.particles.visible, "注入替代来源后恢复降水粒子")
	s._check(tint.color != Color.WHITE, "注入替代来源后恢复夜幕")
	clock.advance(10.0)
	s._near(view.overlay.modulate.a, 1.0, "替代来源推进叠层淡入")
	print("RELEASED_SOURCE kind=%s errors=%d overlay=%.6f night=%s" % [kind, errors.size(), view.overlay.modulate.a, clock.is_night()])

func _decimal_weather_state(step: float, count: int, use_clock: bool) -> Array:
	var clock := GameClock.new()
	s._host.add_child(clock)
	clock.set_physics_process(false)
	var weather := GameWeather.new()
	weather.setup(clock)
	s._host.add_child(weather)
	if not use_clock:
		weather.setup(null)
	var view := _view(clock, weather)
	weather.reset_weather(0)
	var checked := [0]
	weather.weather_checked.connect(func(_started: bool) -> void: checked[0] += 1)
	for index in range(count):
		if use_clock: clock.advance(step)
		else: weather.advance(step)
	s._near(view.overlay.modulate.a, 0.0, "精确起雨边界不预推进叠层")
	s._check(view.ground_effects.get_child_count() == 0, "精确起雨边界不预生成地面效果")
	if use_clock:
		s._check(clock.survival_seconds == 360.0, "时钟分数步长精确到达检查边界")
	var state := [weather.is_raining, weather.rains_level, checked[0], weather.rng.state, weather.check_remaining]
	view.free()
	weather.free()
	clock.free()
	await s._frames(4)
	return state

func _decimal_weather_steps() -> void:
	var expected_rng := RandomNumberGenerator.new()
	expected_rng.seed = 0
	var wet := expected_rng.randf() < 0.25
	var expected := [wet, GameWeather.Precipitation.RAIN, 1, expected_rng.state, 360.0]
	for use_clock in [false, true]:
		for sample in [[360.0, 1], [1.0 / 60.0, 21600], [1.0 / 120.0, 43200], [0.01, 36000]]:
			var state := await _decimal_weather_state(sample[0], sample[1], use_clock)
			s._check(state == expected, "360 秒处晴雨、类别、检查次数、玩法随机状态与余量严格一致")
			print("WEATHER_DECIMAL source=%s step=%.12f checks=%d raining=%s remaining=%.12f rng_equal=%s" % ["clock" if use_clock else "manual", sample[0], state[2], state[0], state[4], state[3] == expected[3]])

func _weather_state(view: WorldAtmosphere) -> Array:
	var effects: Array = []
	for effect: WeatherGroundEffect in view.ground_effects.get_children():
		effects.append([effect.age, effect.global_position, effect.modulate.a, effect.frame])
	return [view.overlay.modulate.a, effects, view.visual_rng.state]

func _equivalent(large: WorldAtmosphere, small: WorldAtmosphere) -> void:
	var first := _weather_state(large)
	var second := _weather_state(small)
	s._near(first[0], second[0], "叠层透明度大小步长一致")
	s._check(first[2] == second[2], "视觉随机状态大小步长一致")
	s._check(first[1].size() == second[1].size(), "地面数量大小步长一致")
	for index in range(mini(first[1].size(), second[1].size())):
		s._near(first[1][index][0], second[1][index][0], "地面年龄大小步长一致")
		s._check(first[1][index][1] == second[1][index][1], "地面位置大小步长一致")
		s._near(first[1][index][2], second[1][index][2], "地面透明度大小步长一致")
		s._check(first[1][index][3] == second[1][index][3], "地面动画帧大小步长一致")

func _weather_boundaries() -> void:
	var second_clock := GameClock.new()
	s._host.add_child(second_clock)
	second_clock.set_physics_process(false)
	var second_weather := GameWeather.new()
	second_weather.setup(second_clock)
	s._host.add_child(second_weather)
	var large := _view()
	var small := _view(second_clock, second_weather)
	s._weather.reset_weather(0)
	second_weather.reset_weather(0)
	s._clock.advance(360.0)
	for index in range(23040): second_clock.advance(1.0 / 64.0)
	await s._frames(4)
	s._check(s._weather.is_raining and second_weather.is_raining, "固定随机源边界起雨")
	s._near(large.overlay.modulate.a, 0.0, "起雨边界不预推进叠层")
	var start_alpha: float = large.overlay.modulate.a
	s._check(large.ground_effects.get_child_count() == 0 and small.ground_effects.get_child_count() == 0, "起雨边界未消费晴天时间生成地面效果")
	_equivalent(large, small)
	s._clock.advance(5.0)
	for index in range(320): second_clock.advance(1.0 / 64.0)
	s._near(large.overlay.modulate.a, 0.5, "起雨后五秒叠层中点")
	var midpoint_alpha: float = large.overlay.modulate.a
	_equivalent(large, small)
	s._near(small.overlay.modulate.a, large.overlay.modulate.a, "起雨后透明度步长一致")
	var dry_rng := RandomNumberGenerator.new()
	var dry_seed := 0
	while true:
		dry_rng.seed = dry_seed
		if dry_rng.randf() >= 0.25: break
		dry_seed += 1
	s._weather.rng.seed = dry_seed
	second_weather.rng.seed = dry_seed
	s._clock.advance(355.0)
	for index in range(22720): second_clock.advance(1.0 / 64.0)
	s._check(not s._weather.is_raining and not second_weather.is_raining, "下一边界停止降水")
	s._near(large.overlay.modulate.a, 1.0, "停雨边界保留已过去雨窗的叠层")
	s._check(large.ground_effects.get_child_count() == small.ground_effects.get_child_count(), "停雨边界原有地面效果数量相同")
	s._clock.advance(5.0)
	for index in range(320): second_clock.advance(1.0 / 64.0)
	s._near(large.overlay.modulate.a, 0.5, "停雨后五秒叠层中点")
	s._check(large.ground_effects.get_child_count() == 0 and small.ground_effects.get_child_count() == 0, "停雨后旧地面寿命完成")
	s._check(large.visual_rng.state == small.visual_rng.state, "完整雨窗大小步长消费相同视觉随机数")
	print("WEATHER_BOUNDARY start_alpha=%.6f five_seconds_alpha=%.6f rng_equal=%s" % [start_alpha, midpoint_alpha, large.visual_rng.state == small.visual_rng.state])

func _fractional_boundary() -> void:
	var view := _view()
	s._weather.reset_weather(0)
	s._weather.check_remaining = 0.25
	s._clock.advance(0.25)
	s._near(view.overlay.modulate.a, 0.0, "分钟内天气边界不预推进")
	s._check(view.ground_effects.get_child_count() == 0, "分钟内起雨边界不预生成")
	s._clock.advance(0.5)
	s._near(view.overlay.modulate.a, 0.05, "仅推进边界后的半秒")
	s._check(view.ground_effects.get_child_count() == 1, "边界前后的地面周期正确拆分")
	var clock := GameClock.new()
	s._host.add_child(clock)
	clock.set_physics_process(false)
	var weather := GameWeather.new()
	weather.setup(clock)
	s._host.add_child(weather)
	var combined := _view(clock, weather)
	weather.reset_weather(0)
	weather.check_remaining = 0.25
	clock.advance(0.75)
	s._near(combined.overlay.modulate.a, 0.05, "一次推进同时跨过天气边界只使用新段余量")
	_equivalent(view, combined)
	await s._frames(4)

func _silent(audio: LoopCrossfade, message: String) -> void:
	for channel: AudioStreamPlayer in audio.players:
		s._check(not channel.playing, message)
		s._check(not channel.has_stream_playback(), message + "且无暂停中的播放实例")
	s._check(audio._fade == null or not audio._fade.is_valid(), message + "且无冻结淡出")

func _immediate_silence() -> void:
	var view := _view()
	s._weather.set_weather(true, GameWeather.Precipitation.RAIN)
	view.advance(2.0)
	s._weather.set_weather(false, GameWeather.Precipitation.RAIN)
	_silent(view.precipitation_audio, "停雨当刻全部天气声停止")
	s._weather.set_weather(true, GameWeather.Precipitation.BLIZZARD)
	var roof: HeatSource = s._source(4.0, true)
	await s._frames(3)
	s._check(s._status.is_under_eave(), "实际屋檐区域已重叠")
	_silent(view.precipitation_audio, "屋檐内暴风雪立即静音，无手动推进")
	s._weather.set_weather(true, GameWeather.Precipitation.RAIN)
	s._check(view.precipitation_audio._stream == WorldAtmosphere.ROOF_SOUND, "屋内雨声即时切换")
	for channel: AudioStreamPlayer in view.precipitation_audio.players:
		if channel.stream != null and channel.stream != view.precipitation_audio.players[view.precipitation_audio._selected].stream:
			s._check(not channel.playing, "切屋顶雨声无旧天气声残留")
	roof.active = false
	await s._frames(2)
	s._check(view.precipitation_audio._stream == WorldAtmosphere.RAIN_SOUND, "离开屋檐切回雨声不依赖时钟")

func _death_audio() -> void:
	var world := await _world()
	WeatherSystem.set_weather(true, GameWeather.Precipitation.RAIN)
	world.atmosphere.advance(2.0)
	WeatherSystem.set_weather(false, GameWeather.Precipitation.RAIN)
	TimeSystem.total_minutes = 120
	world.atmosphere._on_phase(true)
	world.player.status.health = 0.0
	_silent(world.atmosphere.precipitation_audio, "死亡当刻天气声停止")
	_silent(world.atmosphere.ambient, "死亡当刻昼夜环境音两声道停止")
	var before := TimeSystem.survival_seconds
	TimeSystem.set_physics_process(true)
	await s._frames(180)
	s._near(TimeSystem.survival_seconds, before, "唯一玩家死亡后真实自动时钟停止")
	var clock_delta := TimeSystem.survival_seconds - before
	_silent(world.atmosphere.precipitation_audio, "停钟后天气声无残留")
	_silent(world.atmosphere.ambient, "停钟后环境音无残留")
	WeatherSystem.set_weather(true, GameWeather.Precipitation.BLIZZARD)
	TimeSystem.reset_run()
	_silent(world.atmosphere.precipitation_audio, "死玩家的天气修改不重启声音")
	_silent(world.atmosphere.ambient, "死玩家的重设时钟不重启声音")
	TimeSystem.set_physics_process(false)
	print("DEATH_AUDIO clock_delta=%.6f weather_playing=%s ambient_playing=%s" % [clock_delta,
		world.atmosphere.precipitation_audio.players.any(func(channel: AudioStreamPlayer) -> bool: return channel.playing),
		world.atmosphere.ambient.players.any(func(channel: AudioStreamPlayer) -> bool: return channel.playing)])

func _pause_audio(scope: String) -> void:
	var view := _view()
	s._weather.set_weather(true, GameWeather.Precipitation.RAIN)
	view.advance(2.0)
	if scope == "tree": s.get_tree().paused = true
	elif scope == "world": s._host.process_mode = Node.PROCESS_MODE_DISABLED
	else: s._player.process_mode = Node.PROCESS_MODE_DISABLED
	if scope == "observer": await _process_frames(2)
	_silent(view.ambient, "挂起后环境音无需时钟推进即停止")
	_silent(view.precipitation_audio, "挂起后天气声无需时钟推进即停止")
	s._clock.reset_run(120)
	s._weather.set_weather(true, GameWeather.Precipitation.BLIZZARD)
	_silent(view.ambient, "挂起期间时钟修改不重启声音")
	_silent(view.precipitation_audio, "挂起期间天气修改不重启声音")
	if scope == "tree": s.get_tree().paused = false
	elif scope == "world": s._host.process_mode = Node.PROCESS_MODE_INHERIT
	else: s._player.process_mode = Node.PROCESS_MODE_INHERIT
	await _process_frames(3)
	s._check(view.ambient.players[view.ambient._selected].playing, "恢复后环境音恢复")
	s._check(view.precipitation_audio._stream == WorldAtmosphere.BLIZZARD_SOUND, "恢复后使用当前天气音")

func _process_frames(count: int) -> void:
	for index in range(count):
		await s.get_tree().process_frame
		await s.get_tree().create_timer(0.0, true, false, true).timeout

func _loop_pause() -> void:
	var audio := LoopCrossfade.new()
	s._host.add_child(audio)
	for scope in ["tree", "node"]:
		audio.select(WorldAtmosphere.RAIN_SOUND, -5.0, 2.0)
		if scope == "tree": s.get_tree().paused = true
		else: audio.process_mode = Node.PROCESS_MODE_DISABLED
		_silent(audio, "独立循环组件挂起直接清理")
		if scope == "tree": s.get_tree().paused = false
		else: audio.process_mode = Node.PROCESS_MODE_INHERIT
