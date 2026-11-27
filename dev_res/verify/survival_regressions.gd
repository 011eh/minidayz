extends RefCounted

const Support = preload("res://dev_res/verify/verify_support.gd")
const BUILDINGS := {
	"bus": [2, [Rect2(13, 38, 186, 41)]],
	"castle": [3, [Rect2(63, 91, 260, 96)]],
	"church": [5, [Rect2(10, 67, 271, 108), Rect2(61, 169, 171, 79)]],
	"city_house_1": [5, [Rect2(9, 64, 207, 98)]],
	"city_house_2": [5, [Rect2(8, 64, 212, 97)]],
	"city_house_3": [5, [Rect2(7, 66, 291, 94)]],
	"city_house_4": [5, [Rect2(6, 58, 216, 102)]],
	"dot": [3, [Rect2(5, 21, 72, 56)]],
	"fire_station": [5, [Rect2(178, 71, 303, 76), Rect2(6, 61, 187, 80)]],
	"garage_blue": [2, [Rect2(8, 52, 103, 45)]],
	"garage_brown": [2, [Rect2(8, 51, 104, 48)]],
	"garage_green": [2, [Rect2(7, 50, 106, 48)]],
	"gas_station": [2, [Rect2(5, 50, 71, 47)]],
	"gunshop": [2, [Rect2(6, 35, 195, 78)]],
	"hospital": [3, [Rect2(9, 100, 506, 99)]],
	"hostel": [4, [Rect2(7, 46, 148, 47)]],
	"hunter_shelter": [3, [Rect2(4, 26, 53, 28)]],
	"military_barrack_1": [4, [Rect2(4, 48, 262, 84)]],
	"military_barrack_2": [5, [Rect2(3, 45, 128, 108)]],
	"military_shtab": [5, [Rect2(7, 60, 338, 78)]],
	"militay_tent_east": [1, [Rect2(4, 39, 129, 33)]],
	"militay_tent_nato": [1, [Rect2(3, 38, 112, 33)]],
	"piano_house": [5, [Rect2(8, 66, 220, 108)]],
	"police_station": [5, [Rect2(8, 47, 192, 90)]],
	"red_brick": [5, [Rect2(42, 43, 243, 83)]],
	"school": [4, [Rect2(3, 47, 567, 115)]],
	"shed": [3, [Rect2(5, 47, 230, 70)]],
	"small_shed": [3, [Rect2(6, 55, 83, 97)]],
	"supermarket": [3, [Rect2(7, 53, 227, 99)]],
	"village_brown": [4, [Rect2(7, 43, 150, 67)]],
	"village_green": [4, [Rect2(6, 46, 116, 65)]],
	"village_red": [4, [Rect2(4, 46, 137, 55)]],
	"village_red_2": [4, [Rect2(7, 49, 188, 52)]],
	"village_yard": [4, [Rect2(8, 41, 185, 72)]],
	"village_yellow": [4, [Rect2(7, 45, 162, 60)]],
}
var s: Node

func register(suite: Node) -> void:
	s = suite
	s._add("vitamin_expiry_preserves_status_cadence_and_contribution", _vitamin_cadence)
	s._add("vitamin_expiry_preserves_lifesaving_consumption", _vitamin_medical)
	for path in ["raw_steak", "rabbit_meat"]:
		for vitamin in [false, true]:
			for success in [false, true]:
				s._add("raw_food_%s_vitamins_%s_infection_%s" % [path, vitamin, success], _raw_food.bind(path, vitamin, success))
	s._add("cold_infection_neutral_zero_probability_and_cadence", _neutral_infection)
	s._add("weather_wet_dry_transitions_consecutive_windows_and_rng", _weather_process)
	s._add("heat_source_category_aggregation_selection_and_lifetime", _heat_categories)
	for field in ["hunger", "thirst"]:
		s._add("infection_%s_base_damage_before_extra_decay" % field, _decay_order.bind(field))
	s._add("loop_same_stream_volume_duration_and_interrupted_crossfade", _same_audio)
	s._add("day_hint_entry_delay_segments_clicks_and_fade", _day_hint)
	s._add("day_hint_translated_segments_keep_cadence", _day_hint_translation)
	s._add("vitamins_menu_plays_use_sound_once_at_start", _vitamin_sound)
	s._add("world_observer_unbind_free_and_rebind_clears_weather", _world_unbind)
	s._add("weather_complete_envelopes_ground_lifetimes_and_cleanup", _weather_visual)
	s._add("weather_roof_rain_and_indoor_blizzard_silence", _roof_sound)
	s._add("sprite_pixel_intersection_transforms_frames_and_padding", _pixel_overlap)
	s._add("survival_density_named_milestones_are_shared", _milestones)
	for family in ["zed_normal", "zed_army", "zed_fast", "zed_buried", "zed_shooter", "zed_screamer", "zed_tank", "wolf", "deer", "rabbit"]:
		s._add("night_perception_family_%s" % family, _night_family.bind(family))
	for name in BUILDINGS:
		s._add("building_heat_geometry_%s" % name, _building_geometry.bind(name))
	s._add("gas_island_has_no_shelter_or_warmth", _gas_island)

func _vitamin_cadence() -> void:
	var status: PlayerStatus = s._status
	s._neutral()
	status.health = 50.0
	status.hunger = 100.0
	status.thirst = 100.0
	status.temperature = 100.0
	status.hunger_decrease_rate = 0.22
	status.thirst_decrease_rate = 0.22
	var updates: Array[float] = []
	status.settled.connect(func() -> void: updates.append(status.clock_time))
	status.start_vitamins(1.5)
	status._physics_process(1.5)
	s._check(updates == [1.0] and not status.vitamins_active, "分数到期不插入结算")
	s._near(status.status_update_remaining, 0.5, "原周期余量")
	s._near(status.health, 50.7, "首秒基本与维生素恢复")
	status._physics_process(0.5)
	s._near(status.health, 51.225, "后半秒维生素贡献留到原边界")
	s._near(status.hunger, 99.56, "损耗仍恰好每秒")
	status._physics_process(1.0)
	s._check(updates == [1.0, 2.0, 3.0], "到期后周期不移位")
	status.start_vitamins(30.0)
	status._physics_process(10.0)
	status.start_vitamins(60.0)
	status._physics_process(20.0)
	s._near(status.vitamin_remaining, 40.0, "新消费覆盖旧期限")
	print("VITAMIN_CADENCE first_updates=%s replacement_remaining=%.1f" % [updates.slice(0, 3), status.vitamin_remaining])

func _vitamin_medical() -> void:
	var status: PlayerStatus = s._status
	status.health = 0.32
	status.temperature = 0.0
	status.start_vitamins(6.5)
	var completions: Array = []
	status.consumption_finished.connect(func(id: int, result: ItemUseResult) -> void: completions.append([id, result]))
	status._physics_process(0.6)
	var blood: NumberItemResource = load("res://item/res/status_item/blood_bag.tres")
	s._check(status.begin_item_use(blood, PlayerStatus.ItemUseKind.CONSUME), "真实血袋消费开始")
	status._physics_process(5.9)
	s._check(status.health > 0.0 and completions.is_empty(), "维生素到期不多扣半秒冷伤")
	s._near(status.status_update_remaining, 0.5, "救命等待保留状态周期")
	status._physics_process(0.1)
	s._near(status.health, 50.02, "血袋在完整六秒后生效")
	s._check(completions.size() == 1 and completions[0][0] == blood.id, "正确身份且完成一次")
	print("VITAMIN_MEDICAL health=%.5f clock=%.3f completions=%d" % [status.health, status.clock_time, completions.size()])

func _raw_food(path: String, vitamin: bool, success: bool) -> void:
	var status: PlayerStatus = s._status
	s._neutral()
	if vitamin: status.start_vitamins(30.0)
	status.survival_rng.seed = s._seed_for(0.5, success)
	var before := status.survival_rng.state
	var resource: StatusItemResource = load("res://item/res/status_item/%s.tres" % path)
	var notices: Array = []
	status.consumption_finished.connect(func(id: int, result: ItemUseResult) -> void: notices.append([id, result]))
	status.begin_item_use(resource, PlayerStatus.ItemUseKind.CONSUME)
	status._physics_process(2.99)
	s._check(not status.is_sick and notices.is_empty() and status.survival_rng.state == before, "等待前不掷骰")
	status._physics_process(0.01)
	s._check(status.is_sick == success and status.survival_rng.state != before, "维生素不影响感染抽样")
	s._check(notices.size() == 1 and notices[0][0] == resource.id and notices[0][1].infection_applied == success, "感染结果与消费身份一致")

func _neutral_infection() -> void:
	var status: PlayerStatus = s._status
	s._source(7.0)
	await s._frames(3)
	status.temperature = 0.0
	status.start_vitamins(100000.0)
	status.survival_rng.seed = 51733
	var control := RandomNumberGenerator.new()
	control.seed = 51733
	var hits := 0
	for trial in range(10000):
		status.is_sick = false
		var expected := control.randf() < 0.44
		status._physics_process(5.0)
		s._check(status.is_sick == expected and status.survival_rng.state == control.state, "每个零温周期只抽一次且无免疫")
		hits += int(status.is_sick)
	s._check(hits > 4250 and hits < 4550, "中性零温感染概率")
	s._near(status.health, 100.0, "中性零温不受冷伤")
	status.is_sick = false
	var before := status.survival_rng.state
	status._physics_process(4.9)
	s._check(status.survival_rng.state == before, "五秒前无随机抽样")
	status._physics_process(0.1)
	control.randf()
	s._check(status.survival_rng.state == control.state, "下一边界恰好一次")
	print("NEUTRAL_COLD_TRIALS=10000 HITS=%d HEALTH=%.1f" % [hits, status.health])

func _weather_process() -> void:
	var weather: GameWeather = s._weather
	for wet in [false, true]:
		for success in [false, true]:
			weather.set_weather(wet, GameWeather.Precipitation.RAIN)
			weather.rng.seed = s._seed_for(0.25, success)
			var control := RandomNumberGenerator.new()
			control.state = weather.rng.state
			control.randf()
			weather.check_remaining = 360.0
			var checks: Array[bool] = []
			var callback := func(started: bool) -> void: checks.append(started)
			weather.weather_checked.connect(callback)
			weather.advance(361.25)
			s._check(weather.is_raining == success and checks == [success] and weather.rng.state == control.state, "晴雨初态均重新抽一次")
			s._near(weather.check_remaining, 358.75, "检查越界量")
			weather.weather_checked.disconnect(callback)
	weather.reset_weather(12077)
	var control := RandomNumberGenerator.new()
	control.seed = 12077
	var starts := 0
	var consecutive := 0
	var previous := false
	for trial in range(10000):
		var expected := control.randf() < 0.25
		weather.advance(360.0)
		s._check(weather.is_raining == expected and weather.rng.state == control.state, "完整天气序列独立期望")
		starts += int(weather.is_raining)
		consecutive += int(previous and weather.is_raining)
		previous = weather.is_raining
	s._check(starts > 2350 and starts < 2650 and consecutive > 500, "长期雨态25%且可连续降水")
	print("WEATHER_WINDOWS=10000 WET=%d CONSECUTIVE_PAIRS=%d" % [starts, consecutive])

func _decay_order(field: String) -> void:
	var status: PlayerStatus = s._status
	s._neutral()
	status.is_sick = true
	status.set(field, 0.32)
	status.set(field + "_decrease_rate", 0.22)
	status._physics_process(1.0)
	s._near(status.health, 100.0, "感染附加耗尽不提前伤害")
	s._near(status.get(field), 0.0, "附加损耗仍夹零")
	status._physics_process(1.0)
	s._near(status.health, 99.8, "下一轮基础跌负才扣血")
	status.health = 100.0
	status.set(field, 0.22)
	status._physics_process(1.0)
	s._near(status.health, 100.0, "基础恰好到零不跌负")

func _heat_categories() -> void:
	var status: PlayerStatus = s._status
	var fire_scene: PackedScene = load("res://test/heat_source_test.tscn")
	var fires: Array[Node2D] = []
	for index in range(2):
		var fire: Node2D = fire_scene.instantiate()
		fire.position = s._player.position
		s._host.add_child(fire)
		fires.append(fire)
	await s._frames(3)
	s._near(status.compute_temperature_delta(), 8.0, "两份真实篝火只加一次15热量")
	var indoor: HeatSource = s._source(4.0, true)
	indoor.kind = HeatSource.Kind.INDOOR
	indoor.is_warm_zone = true
	var overlapping: HeatSource = s._source(5.0, true)
	overlapping.is_warm_zone = true
	var vehicle: HeatSource = s._source(4.0)
	vehicle.kind = HeatSource.Kind.VEHICLE
	var bunker: HeatSource = s._source(5.0)
	bunker.kind = HeatSource.Kind.BUNKER
	await s._frames(3)
	s._near(status.compute_temperature_delta(), 21.0, "室内按树序选一个与不同类别组合")
	overlapping.selection_priority = 1
	s._near(status.compute_temperature_delta(), 22.0, "暖区优先级确定选取")
	overlapping.active = false
	s._near(status.compute_temperature_delta(), 21.0, "关闭优先暖区立即回落")
	indoor.queue_free()
	s._near(status.compute_temperature_delta(), 17.0, "删除暖区不保留供暖")
	for fire in fires: fire.queue_free()
	await s._frames(3)
	s._near(status.compute_temperature_delta(), 2.0, "篝火退出后其类别消失")

func _same_audio() -> void:
	var audio := LoopCrossfade.new()
	s._host.add_child(audio)
	audio.select(WorldAtmosphere.RAIN_SOUND, -5.0, 0.0)
	var index := audio._selected
	var channel := audio.players[index]
	var stream := channel.stream
	audio.select(WorldAtmosphere.RAIN_SOUND, -20.0, 0.0)
	s._near(channel.volume_db, -20.0, "同轨立即更新目标音量")
	s._check(audio._selected == index and channel.playing and channel.stream == stream, "同轨不换声道或资源")
	audio.select(WorldAtmosphere.RAIN_SOUND, -10.0, 2.0)
	audio.advance(1.0)
	s._near(channel.volume_db, -15.0, "同轨音量按新持续期补间")
	audio.select(WorldAtmosphere.RAIN_SOUND, -30.0, 0.5)
	audio.advance(0.25)
	s._near(channel.volume_db, -22.5, "中途重新指定音量与期限")
	audio.advance(0.25)
	s._near(channel.volume_db, -30.0, "新音量准确到期")
	audio.select(WorldAtmosphere.ROOF_SOUND, -5.0, 2.0)
	audio.select(WorldAtmosphere.ROOF_SOUND, -20.0, 1.0)
	audio.advance(1.0)
	s._check(not channel.playing, "同轨调整仍结束旧轨淡出")
	audio.stop()
	s._check(not audio.players[0].playing and not audio.players[1].playing, "停止全部声道")

func _day_hint_translation() -> void:
	var old_locale := TranslationServer.get_locale()
	var translation := Translation.new()
	translation.locale = "eo"
	translation.add_message("D|ay| |{day}", "DAY |{day}")
	TranslationServer.add_translation(translation)
	TranslationServer.set_locale("eo")
	var ui := TimeUI.new()
	s._host.add_child(ui)
	ui.setup(s._clock)
	ui._show_day(12)
	var segments: Array[int] = []
	ui.hint_segment_shown.connect(func(segment: int) -> void: segments.append(segment))
	s._clock.advance(0.3)
	s._check(ui.day_label.text == "DAY " and segments == [1], "完整模板翻译保留首段节奏")
	s._clock.advance(0.3)
	s._check(ui.day_label.text == "DAY 12" and segments == [1, 2], "翻译按实际段数替换天数")
	s._clock.advance(1.0)
	s._near(ui.day_label.modulate.a, 1.0, "最后一段后保持一秒")
	s._clock.advance(1.0)
	s._near(ui.day_label.modulate.a, 0.5, "淡出中点保持两秒节奏")
	s._clock.advance(1.0)
	s._check(not ui.day_label.visible, "翻译段数变化后仍准确结束")
	ui.setup(null)
	TranslationServer.remove_translation(translation)
	TranslationServer.set_locale(old_locale)

func _day_hint() -> void:
	var previous_locale := TranslationServer.get_locale()
	TranslationServer.set_locale("zh")
	var ui := TimeUI.new()
	s._host.add_child(ui)
	ui.setup(s._clock)
	ui.schedule_entry_hint()
	var segments: Array[int] = []
	ui.hint_segment_shown.connect(func(segment: int) -> void:
		segments.append(segment)
		s._check(ui.click_audio.playing, "每段同步发起点击声"))
	s._clock.advance(1.99)
	s._check(not ui.day_label.visible, "进图两秒前无提示")
	s._clock.advance(0.01)
	s._check(ui.day_label.visible and ui.day_label.text.is_empty(), "进图两秒开始写字")
	for text in ["第", "第 ", "第 1", "第 1 天"]:
		s._clock.advance(0.3)
		s._check(ui.day_label.text == text, "每0.3秒一段文本")
	s._check(segments == [1, 2, 3, 4], "四段恰好四次声音")
	s._clock.advance(1.0)
	s._near(ui.day_label.modulate.a, 1.0, "完整文字保持一秒")
	s._clock.advance(1.0)
	s._near(ui.day_label.modulate.a, 0.5, "淡出中点透明度")
	s._clock.advance(1.0)
	s._check(not ui.day_label.visible and ui.day_label.modulate.a < 0.0001, "4.2秒渐隐完成")
	ui.schedule_entry_hint()
	ui.setup(null)
	s._clock.advance(5.0)
	s._check(not ui.visible and not ui.day_label.visible and not ui.click_audio.playing, "解绑取消提示与声音")
	TranslationServer.set_locale(previous_locale)

func _vitamin_sound() -> void:
	var player: Player = s._player
	var status: PlayerStatus = s._status
	s._neutral()
	player.set_input_enabled(true)
	var resource: NumberItemResource = load("res://item/res/number_item/vitamins.tres")
	var item := ItemCreator.create_from_resource(resource)
	s._check(player.inventory.store_item(item), "存入真实维生素")
	var actions := player.inventory.item_actions
	actions._consume(item)
	s._check((s._player.get_node("ItemUseAudio") as AudioStreamPlayer2D) != null and (s._player.get_node("ItemUseAudio") as AudioStreamPlayer2D).stream != resource.consumable.use_sound and not (s._player.get_node("ItemUseAudio") as AudioStreamPlayer2D).stream.loop and (s._player.get_node("ItemUseAudio") as AudioStreamPlayer2D).playing, "菜单开始时立即播放非循环使用声副本")
	s._near((s._player.get_node("ItemUseAudio") as AudioStreamPlayer2D).volume_db, -10.0, "使用声响度")
	await s.get_tree().create_timer(resource.consumable.use_sound.get_length() * 2.0 + 0.1, true, false, true).timeout
	s._check(not (s._player.get_node("ItemUseAudio") as AudioStreamPlayer2D).playing, "使用声自然结束")
	status._physics_process(2.0)
	s._check(status.vitamins_active and not (s._player.get_node("ItemUseAudio") as AudioStreamPlayer2D).playing, "完成事件不重复播放开始声")

func _milestones() -> void:
	s._check(GameClock.SURVIVAL_MILESTONES == [GameClock.EARLY_DENSITY_SECONDS, GameClock.MID_DENSITY_SECONDS, GameClock.LATE_DENSITY_SECONDS], "时间使用共同里程碑")
	s._check(GameWeather.BLIZZARD_SURVIVAL_SECONDS == GameClock.LATE_DENSITY_SECONDS, "天气共享后期里程碑")
	for milestone in GameClock.SURVIVAL_MILESTONES:
		GameConfig.reset_survival_density()
		GameConfig.apply_survival_milestone(milestone)
		s._check(GameConfig._density == (GameConfig.SurvivalDensity.LATE if milestone == GameClock.LATE_DENSITY_SECONDS else GameConfig.SurvivalDensity.MID), "配置消费具名里程碑")

func _building_geometry(name: String) -> void:
	var building: Building = load("res://environment/building/%s.tscn" % name).instantiate()
	building.position = s._player.position
	s._host.add_child(building)
	var inside: Sprite2D = building.get_node("Inside")
	var source: HeatSource = building.heat_source
	var expected: Array = BUILDINGS[name]
	s._near(source.heat_value, expected[0], "独立供暖配置表")
	s._check(source.is_eave and source.is_warm_zone and source.kind == HeatSource.Kind.INDOOR, "暖区和屋檐类别")
	s._check(source.get_child_count() == expected[1].size(), "完整热区矩形数量")
	var probe: CollisionShape2D = s._player.get_node("HeatProbe/Shape")
	s._check(probe.shape is RectangleShape2D and probe.shape.size == Vector2(2, 2) and probe.position == Vector2(-1, -1), "脚部检测范围")
	s._weather.set_weather(true, GameWeather.Precipitation.RAIN)
	for index in range(expected[1].size()):
		var rect: Rect2 = expected[1][index]
		var shape: CollisionShape2D = source.get_child(index)
		s._check(shape.shape.size == rect.size and shape.position.is_equal_approx(inside.transform * (inside.get_rect().position + rect.get_center())), "热区角点位置及尺寸")
		var center := rect.get_center()
		var points: Array[Vector2] = [center, Vector2(center.x, rect.end.y - 0.25), Vector2(center.x, rect.end.y + 2.25)]
		for axis in [Vector2.RIGHT, Vector2.DOWN]:
			for boundary in [rect.position, rect.end]:
				var edge := Vector2(boundary.x, center.y) if axis == Vector2.RIGHT else Vector2(center.x, boundary.y)
				for distance in [-0.25, 0.25, 1.75, 2.25]:
					points.append(edge + axis * distance)
		for foot in points:
			var under := false
			for zone: Rect2 in expected[1]:
				under = under or zone.intersects(Rect2(foot - Vector2(2, 2), Vector2(2, 2)))
			s._player.global_position = inside.to_global(inside.get_rect().position + foot)
			await s._frames(3)
			s._check(s._status.is_under_eave() == under, "脚部门口和边缘挡雨 foot=%s" % foot)
			s._near(s._status.compute_temperature_delta(), -7.0 + expected[0] if under else -9.0, "门口与边缘完整即时体温")
	if name == "village_yellow":
		s._player.global_position = building.to_global(Vector2(50, 2))
		await s._frames(3)
		s._check(not s._status.is_under_eave(), "黄色村屋复现门外不挡雨")
		s._near(s._status.compute_temperature_delta(), -9.0, "黄色村屋门外不供暖")

func _gas_island() -> void:
	var building: Building = load("res://environment/building/gas_fuelling_island.tscn").instantiate()
	building.position = s._player.position
	s._host.add_child(building)
	var source: HeatSource = building.heat_source
	s._weather.set_weather(true, GameWeather.Precipitation.RAIN)
	await s._frames(3)
	s._check(source.get_child_count() == 0 and not source.is_warm_zone and not s._status.is_under_eave(), "加油岛不供暖不挡雨")
	s._near(s._status.compute_temperature_delta(), -9.0, "加油岛完整室外体温")

func _night_family(family: String) -> void:
	var resource: CreatureResource = load("res://creature/resources/%s.tres" % family)
	var creature: CreatureBody = resource.scene.instantiate()
	creature.setup(resource)
	creature.position = s._player.position + Vector2(200, 0)
	s._host.add_child(creature)
	creature.target = s._player
	creature.set_physics_process(false)
	if family == "zed_buried":
		creature.state_machine.set_state(&"Emerge")
		await s._frames(120)
		s._check(creature.current_state_name() == &"Idle" and creature.collision_layer == PhysicsLayers.ENEMY, "出土动画完成后恢复实际行动与碰撞")
	creature.state_machine.set_state(&"Idle")
	var restricted := family in ["zed_normal", "zed_army", "zed_fast", "zed_buried", "zed_shooter"]
	TimeSystem.total_minutes = 120
	await s._frames(3)
	_perception(creature, not restricted, "夜间家族门控")
	s._check((creature.current_state_name() == &"Idle") == restricted, "夜间查询对应实际状态获取")
	creature.position = s._player.position + Vector2(175, 0)
	_perception(creature, true, "175像素边界")
	creature.position = s._player.position + Vector2(200, 0)
	var light: HeatSource = s._source(0.0, false, true)
	await s._frames(3)
	_perception(creature, true, "光照下正常感知")
	light.active = false
	_perception(creature, not restricted, "关闭光源")
	TimeSystem.total_minutes = 720
	_perception(creature, true, "白天正常感知")
	light.active = true
	creature.position = s._player.position + Vector2(resource.detection_radius + 1, 0)
	_perception(creature, false, "光照不绕过正常距离")
	creature.position = s._player.position + Vector2(150, 0)
	var wall := StaticBody2D.new()
	wall.collision_layer = PhysicsLayers.WORLD
	var collision := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(10, 100)
	collision.shape = shape
	wall.add_child(collision)
	wall.position = s._player.position + Vector2(75, 0)
	s._host.add_child(wall)
	await s._frames(3)
	_perception(creature, false, "白天墙体挡视线")
	TimeSystem.total_minutes = 120
	_perception(creature, false, "夜间光源不绕过墙体")

func _perception(creature: CreatureBody, expected: bool, label: String) -> void:
	s._check(creature.can_see_target(creature.resource.detection_radius) == expected, label + "查询")
	creature.state_machine.set_state(&"Idle")
	creature._think()
	s._check(creature.target_visible == expected, label + "行动")

func _world_unbind() -> void:
	var world: GameWorld = load("res://world.tscn").instantiate()
	s._host.add_child(world)
	while not world.is_world_ready: await s._frames(1)
	world.creature_spawner.set_process(false)
	world.creature_spawner.set_physics_process(false)
	for creature in world.entities.get_children():
		if creature is CreatureBody: creature.set_physics_process(false)
	var player: Player = world.player
	player.set_physics_process(false)
	player.status.set_physics_process(false)
	WeatherSystem.set_weather(true, GameWeather.Precipitation.RAIN)
	world.atmosphere.advance(10.0)
	world.bind_player(null)
	var before := TimeSystem.survival_seconds
	TimeSystem.set_physics_process(true)
	await s._frames(180)
	s._near(TimeSystem.survival_seconds, before, "无观察者世界时钟停止")
	_cleared(world.atmosphere)
	world.bind_player(player)
	await s._frames(3)
	s._check(world.atmosphere.particles.emitting and world.atmosphere.player == player, "重绑恢复天气")
	player.queue_free()
	await s._frames(3)
	_cleared(world.atmosphere)
	TimeSystem.reset_run(120)
	WeatherSystem.set_weather(true, GameWeather.Precipitation.RAIN)
	_cleared(world.atmosphere)
	before = TimeSystem.survival_seconds
	await s._frames(3)
	s._near(TimeSystem.survival_seconds, before, "已释放观察者时钟停止")
	var replacement: Player = load("res://character/player/player.tscn").instantiate()
	world.entities.add_child(replacement)
	replacement.set_physics_process(false)
	replacement.status.set_physics_process(false)
	world.bind_player(replacement)
	await s._frames(3)
	s._check(world.atmosphere.particles.emitting and TimeSystem.survival_seconds > before, "新观察者恢复天气与时钟")
	TimeSystem.set_physics_process(false)
	WeatherSystem.set_weather(false, GameWeather.Precipitation.RAIN)

func _cleared(view: WorldAtmosphere) -> void:
	s._check(not view.particles.emitting and not view.particles.visible and view.overlay.modulate.a == 0.0 and view.ground_effects.get_child_count() == 0, "完整天气表现清理")
	for audio: LoopCrossfade in [view.ambient, view.precipitation_audio]:
		for channel: AudioStreamPlayer in audio.players:
			s._check(not channel.playing, "无观察者所有声道停止")

func _weather_visual() -> void:
	var view := WorldAtmosphere.new()
	s._host.add_child(view)
	view.setup(s._clock, s._weather, s._player, 0)
	for kind in [GameWeather.Precipitation.RAIN, GameWeather.Precipitation.BLIZZARD]:
		s._weather.set_weather(true, kind)
		view._ground_remaining = 0.4
		var snow: bool = kind == GameWeather.Precipitation.BLIZZARD
		s._near(view.particles.lifetime, 2.0, "共同下落寿命")
		s._near(view.particles.amount / view.particles.lifetime, 5.0 if snow else 10.0, "有效下落创建率")
		var gradient: Gradient = view._material.color_ramp.gradient
		for pair in [[0.0, 0.0], [0.125, 0.5], [0.25, 1.0], [0.5, 1.0], [0.75, 1.0], [0.875, 0.5], [1.0, 0.0]]:
			s._near(gradient.sample(pair[0]).a, pair[1], "完整下落透明度包络")
		s._check(view.overlay.color == (WorldAtmosphere.SNOW_OVERLAY if snow else WorldAtmosphere.RAIN_OVERLAY), "天气叠层RGBA")
		var game_rng: int = s._weather.rng.state
		view.advance(0.39)
		s._check(view.ground_effects.get_child_count() == 0, "不足0.4秒不生成地面效果")
		view.advance(0.01)
		s._check(view.ground_effects.get_child_count() == 1, "每0.4秒生成一次")
		var effect: WeatherGroundEffect = view.ground_effects.get_child(0)
		var offset: Vector2 = effect.global_position - s._player.global_position
		s._check(absf(offset.x) <= 300.0 and absf(offset.y) <= 300.0 and game_rng == s._weather.rng.state, "地面范围且不消费玩法随机")
		view.advance(4.6)
		s._near(view.overlay.modulate.a, 0.5, "叠层淡入五秒")
		view.advance(5.0)
		s._near(view.overlay.modulate.a, 1.0, "叠层淡入十秒完成")
		s._check(view.ground_effects.get_child_count() <= (11 if snow else 3), "地面对象数受寿命限制")
		s._weather.set_weather(false, kind)
		view.advance(5.0)
		s._near(view.overlay.modulate.a, 0.5, "叠层淡出五秒")
		s._check(view.ground_effects.get_child_count() == 0, "停雨后地面效果按寿命消失")
		view.advance(5.0)
		s._near(view.overlay.modulate.a, 0.0, "叠层淡出十秒完成")
		var standalone := WeatherGroundEffect.new()
		standalone.setup(view._ground_frames[1 if snow else 0], snow)
		s._host.add_child(standalone)
		s._near(standalone.modulate.a, 0.0 if snow else 1.0, "地面初始透明度")
		standalone.advance(0.25)
		s._check(standalone.frame == (0 if snow else 4), "地面动画速度")
		standalone.advance(0.25)
		s._near(standalone.modulate.a, 0.25 if snow else 1.0, "地面保持或淡入")
		standalone.advance(0.25)
		s._near(standalone.modulate.a, 0.375 if snow else 0.5, "地面中途alpha")
		if snow:
			standalone.advance(1.25)
			s._near(standalone.modulate.a, 1.0, "地面雪两秒最高alpha")
			standalone.advance(1.0)
			s._near(standalone.modulate.a, 0.5, "地面雪三秒淡出中点")
		s._check(not standalone.advance(1.0 if snow else 0.25) and standalone.modulate.a == 0.0, "地面完整寿命结束")
	s._weather.set_weather(true, GameWeather.Precipitation.RAIN)
	view.advance(1.0)
	s._host.remove_child(view)
	s._check(not view.particles.emitting and view.ground_effects.get_child_count() == 0 and view.overlay.modulate.a == 0.0, "离树清理全部效果")
	s._host.add_child(view)
	await s._frames(3)
	s._check(view.particles.emitting and view.particles.visible, "重入恢复下落粒子")
	view.setup(s._clock, s._weather, null, 0)
	_cleared(view)

func _roof_sound() -> void:
	var view := WorldAtmosphere.new()
	s._host.add_child(view)
	view.setup(s._clock, s._weather, s._player, 0)
	var roof: HeatSource = s._source(4.0, true)
	await s._frames(3)
	s._weather.set_weather(true, GameWeather.Precipitation.RAIN)
	view.advance(2.0)
	s._check(view.precipitation_audio._stream == WorldAtmosphere.ROOF_SOUND, "屋内选屋顶雨声")
	s._weather.set_weather(true, GameWeather.Precipitation.BLIZZARD)
	view.advance(2.0)
	for channel: AudioStreamPlayer in view.precipitation_audio.players:
		s._check(not channel.playing, "室内暴风雪所有声道静音")
	roof.active = false
	await s._frames(3)
	view.advance(2.0)
	s._check(view.precipitation_audio._stream == WorldAtmosphere.BLIZZARD_SOUND, "室外恢复暴风雪声")
	s._weather.set_weather(true, GameWeather.Precipitation.RAIN)
	view.advance(2.0)
	s._check(view.precipitation_audio._stream == WorldAtmosphere.RAIN_SOUND, "室外恢复普通雨声")

func _pixel_overlap() -> void:
	var first := Sprite2D.new()
	var second := Sprite2D.new()
	s._host.add_child(first)
	s._host.add_child(second)
	first.texture = _texture(Vector2i(8, 8), Vector2i.ZERO)
	second.texture = _texture(Vector2i(9, 9), Vector2i.ZERO)
	_overlap(first, second, true, "奇偶尺寸同原点半像素")
	first.texture = _texture(Vector2i.ONE, Vector2i.ZERO)
	second.texture = first.texture
	second.position = Vector2(0.75, 0)
	_overlap(first, second, true, "四分之一像素交集")
	second.position = Vector2(1, 0)
	_overlap(first, second, false, "仅边界相触无面积")
	second.position = Vector2(0.1, 0.1)
	second.scale = Vector2(0.25, 0.25)
	second.rotation = PI / 4.0
	_overlap(first, second, true, "缩小旋转后的交集")
	second.scale.x = -0.25
	_overlap(first, second, true, "负缩放的交集")
	first.texture = _texture(Vector2i(4, 4), Vector2i(2, 2))
	first.hframes = 2
	first.vframes = 2
	first.frame = 3
	first.offset = Vector2(3, 4)
	first.flip_h = true
	first.flip_v = true
	second.rotation = 0.0
	second.scale = Vector2.ONE
	second.position = Vector2(3.5, 4.5)
	_overlap(first, second, true, "帧偏移与翻转")
	second.position = Vector2(2.5, 3.5)
	_overlap(first, second, false, "帧内透明单元")
	var atlas := AtlasTexture.new()
	atlas.atlas = _texture(Vector2i(4, 4), Vector2i(2, 2))
	atlas.region = Rect2(2, 2, 2, 2)
	first.texture = atlas
	first.hframes = 1
	first.vframes = 1
	first.frame = 0
	first.flip_h = false
	first.flip_v = false
	second.position = Vector2(2.5, 3.5)
	_overlap(first, second, true, "图集区域的可见单元")
	second.position = Vector2(30, 30)
	_overlap(first, second, false, "宽阶段不相交")

func _texture(size: Vector2i, pixel: Vector2i) -> ImageTexture:
	var bitmap := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	bitmap.fill(Color.TRANSPARENT)
	bitmap.set_pixelv(pixel, Color.WHITE)
	return ImageTexture.create_from_image(bitmap)

func _overlap(first: Sprite2D, second: Sprite2D, expected: bool, label: String) -> void:
	s._check(Support.sprites_overlap(first, second) == expected and Support.sprites_overlap(second, first) == expected, label + "且交换参数等价")
