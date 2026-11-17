extends Node


const Support = preload("res://dev_res/verify/verify_support.gd")
const PLAYER_SCENE := "res://character/player/player.tscn"
const RES := "res://creature/resources/%s.tres"
const SEED := 5505
const ORIGIN := Vector2(2000, 2000)
const AUDIO_DRAIN_SECONDS := 0.25
const NOVICE := GameConfig.Difficulty.NOVICE
const REGULAR := GameConfig.Difficulty.REGULAR
const VETERAN := GameConfig.Difficulty.VETERAN
const MILITARY_SPAWN_FRAME := 1
const MILITARY_CAMP_SUBTYPE := 1
const MILITARY_CAMP_SHOOTER_CHANCE := 0.1
const MILITARY_CAMP_TANK_CHANCE := 0.9 / 30.0

const EXPECTED := {
	&"zed_normal": [[60, 60, 60, 60, 60, 60, 80], 90.0, 100.0, 335.0, [6.0, 9.0, 10.0], 1.0],
	&"zed_army": [[100, 100, 100], 90.0, 100.0, 335.0, [9.0, 13.0, 15.0], 1.0],
	&"zed_fast": [[80, 80, 80, 120], 120.0, 140.0, 335.0, [6.0, 6.0, 6.0], 1.0],
	&"zed_buried": [[60], 90.0, 110.0, 335.0, [6.0, 9.0, 10.0], 1.0],
	&"zed_shooter": [[125, 175], 20.0, 30.0, 350.0, [], 0.0],
	&"zed_shooter_puncher": [[100], 20.0, 30.0, 350.0, [], 0.0],
	&"zed_screamer": [[50], 30.0, 40.0, 400.0, [], 0.0],
	&"zed_tank": [[1000], 110.0, 110.0, 400.0, [12.0, 18.0, 20.0], 1.0],
	&"wolf": [[50], 90.0, 110.0, 335.0, [6.0, 8.0, 10.0], 1.5],
	&"deer": [[75], 110.0, 130.0, 300.0, [], 0.0],
	&"rabbit": [[15], 180.0, 200.0, 250.0, [], 0.0],
}

var _log: Support.EngineLog
var _cases: Array[Dictionary] = []
var _case_count := 0
var _failed := 0
var _case_failed := false
var _case_name := ""
var _host: Node2D
var _bus: NoiseBus
var _player: Player
var _spawner: CreatureSpawner
var _voices: CreatureVoices
var _noises: Array[Vector3] = []

func run(args: Dictionary, engine_log: Support.EngineLog) -> Dictionary:
	_log = engine_log
	_register_cases()
	var saved_difficulty := GameConfig.difficulty
	var saved_level := GameConfig.level
	var saved_time := [TimeSystem.total_minutes, TimeSystem.day_count, TimeSystem.survival_seconds,
		TimeSystem._minute_elapsed, TimeSystem._milestone_index]
	var saved_processing := TimeSystem.is_physics_processing()
	TimeSystem.set_physics_process(false)
	var selected := 0
	for entry in _cases:
		if args.has("--case") and not args["--case"] in entry.name:
			continue
		selected += 1
		_case_count += 1
		_case_name = entry.name
		_case_failed = false
		GameConfig.difficulty = REGULAR
		GameConfig.level = 0
		TimeSystem.reset_run()
		_setup_fixture()
		await _frames(2)
		await entry.callback.call()
		_host.queue_free()
		await _frames(2)
		_take_engine_errors()
		if _case_failed:
			_failed += 1
		print("CASE=%s RESULT=%s" % [_case_name, "FAIL" if _case_failed else "PASS"])
	GameConfig.difficulty = saved_difficulty
	GameConfig.level = saved_level
	TimeSystem.total_minutes = saved_time[0]
	TimeSystem.day_count = saved_time[1]
	TimeSystem.survival_seconds = saved_time[2]
	TimeSystem._minute_elapsed = saved_time[3]
	TimeSystem._milestone_index = saved_time[4]
	TimeSystem.set_physics_process(saved_processing)
	if selected == 0:
		_failed += 1
		print("FAIL 没有匹配的生物用例")
	# The audio server releases stopped mixer entries asynchronously after the nodes and child streams are gone.
	await get_tree().create_timer(AUDIO_DRAIN_SECONDS, true, false, true).timeout
	return {"cases": _case_count, "failed": _failed}

func _register_cases() -> void:
	for id in EXPECTED:
		_add_case("creature/data_%s" % id, _case_data.bind(id))
	_add_case("creature/normal_full_cycle", _case_full_cycle)
	_add_case("creature/lose_target_wall_and_range", _case_lose_target)
	_add_case("creature/idle_walk_timer", _case_idle_walk)
	_add_case("creature/noise_attraction_radius_plus_200", _case_noise)
	_add_case("creature/hit_while_idle_staggers", _case_hit_stagger)
	_add_case("creature/screamer_broadcast", _case_screamer)
	_add_case("creature/shooter_bullets_and_wall", _case_shooter)
	_add_case("creature/shooter_pistol_bullet_18", _case_shooter_pistol)
	_add_case("creature/headshot_only_for_zombies", _case_headshot_receivers)
	_add_case("creature/deer_and_rabbit_flee", _case_prey)
	_add_case("creature/wolf_bites_wolf_damage_every_1_5s", _case_wolf)
	for entry in [[NOVICE, 6.0, 6.0], [REGULAR, 8.0, 9.0], [VETERAN, 10.0, 10.0]]:
		_add_case("creature/damage_spawn_wolf_and_zombie_bite_difficulty_%d" % entry[0], _case_bite_difficulty.bind(entry[0], entry[1], entry[2]))
	_add_case("creature/crow_scared_and_unhittable", _case_crow)
	_add_case("creature/buried_emerges_within_200", _case_buried)
	_add_case("creature/tank_windup_charge_stun", _case_tank)
	_add_case("creature/acid_puddle_one_cadence", _case_acid)
	_add_case("creature/death_drops_chance_and_distance", _case_drop_rates)
	_add_case("creature/shooter_drops_weapon", _case_shooter_drop)
	_add_case("creature/drop_items_exist", _case_drop_items_exist)
	_add_case("creature/spawn_table_frame0_distribution", _case_table_distribution)
	_add_case("creature/spawn_table_frames", _case_table_frames)
	for level in range(4):
		_add_case("creature/damage_spawn_military_tank_branch_level_%d" % level, _case_military_tank_branch.bind(level))
	_add_case("creature/spawner_window_cap_recycle", _case_spawner_window)
	_add_case("creature/spawner_milestones_and_level", _case_spawner_milestones)
	_add_case("creature/spawner_move_trigger_and_edge", _case_spawner_trigger)
	_add_case("creature/kill_event_once", _case_kill_event)
	for reason in ["environment", "kill_null", "direct_status"]:
		_add_case("creature/lethal_attribution_%s" % reason, _case_lethal_attribution.bind(reason))
	_add_case("creature/creature_world_rules_far_zombie_follows_scream", _case_world_far_noise)
	_add_case("creature/creature_world_rules_noise_after_world_reentry", _case_world_reentry)
	_add_case("creature/creature_world_rules_bind_player_retargets", _case_world_retarget)
	_add_case("creature/creature_world_rules_shooter_drop_beyond_500", _case_world_shooter_far_drop)
	_add_case("creature/creature_world_rules_forest_crows_on_each_load", _case_world_forest_crows)
	_add_case("creature/creature_world_rules_horde_does_not_wander", _case_world_horde_still)
	_add_case("creature/creature_world_rules_frame8_subtype4", _case_world_frame8)
	_add_case("creature/creature_lifecycle_family_state_sets_and_sounds", _case_lifecycle_families)
	_add_case("creature/creature_lifecycle_tank_contact_and_timed_hit_sounds", _case_lifecycle_tank_hit_sounds)
	_add_case("creature/creature_lifecycle_emerge_waits_for_animation", _case_lifecycle_emerge)
	_add_case("creature/creature_lifecycle_tweens_custom_step", _case_lifecycle_tweens)
	_add_case("creature/creature_lifecycle_acid_enter_exit_shared_receiver", _case_lifecycle_acid_receiver)
	_add_case("creature/creature_lifecycle_injected_services_outside_ancestors", _case_lifecycle_services)
	_add_case("creature/creature_lifecycle_family_reaction_matrix", _case_lifecycle_reactions)
	_add_case("creature/creature_lifecycle_recycle_distance_independent_of_collision", _case_lifecycle_recycle)
	_add_case("creature/creature_lifecycle_emerge_invalid_animation_recovers", _case_lifecycle_invalid_emerge)
	_add_case("creature/creature_lifecycle_death_sound_survives_sender", _case_lifecycle_death_sound)
	_add_case("creature/creature_lifecycle_voices_same_frame_ten_spotted", _case_lifecycle_voices_same_frame)
	_add_case("creature/creature_lifecycle_voices_tier_caps", _case_lifecycle_voices_caps)
	_add_case("creature/creature_lifecycle_voices_attack_steals_far_voice", _case_lifecycle_voices_attack)
	_add_case("creature/creature_lifecycle_voices_reject_lower_priority_when_full", _case_lifecycle_voices_reject_lower_priority)
	_add_case("creature/creature_lifecycle_voices_crowd_fade_timer_centroid", _case_lifecycle_voices_crowd)
	_add_case("creature/creature_lifecycle_voices_engagement_radius_and_lifecycle", _case_lifecycle_voices_lifecycle)
	_add_case("creature/creature_lifecycle_voices_world_isolation", _case_lifecycle_voices_worlds)
	_add_case("creature/creature_lifecycle_voices_profile_and_bus", _case_lifecycle_voices_profile)
	_add_case("creature/creature_lifecycle_voices_invalid_crowd_interval", _case_lifecycle_voices_invalid_interval)
	_add_case("creature/creature_lifecycle_voices_large_step_matches_small_steps", _case_lifecycle_voices_steps)
	_add_case("creature/creature_lifecycle_voices_crowd_world_reentry", _case_lifecycle_voices_reentry)
	_add_case("creature/creature_lifecycle_voices_pending_playback_exit", _case_voices_pending_exit)

func _add_case(case_name: String, callback: Callable) -> void:
	_cases.append({"name": case_name, "callback": callback})

func _setup_fixture() -> void:
	_host = Node2D.new()
	_host.name = "CreatureFixture"
	_host.add_to_group(&"entities_root")
	get_tree().root.add_child(_host)
	_bus = NoiseBus.new()
	_host.add_child(_bus)
	_noises.clear()
	_bus.noise_emitted.connect(func(position: Vector2, radius: float) -> void: _noises.append(Vector3(position.x, position.y, radius)))
	_player = load(PLAYER_SCENE).instantiate() as Player
	_player.position = ORIGIN
	_host.add_child(_player)
	_player.set_physics_process(false)
	_player.status.process_mode = Node.PROCESS_MODE_DISABLED
	_player.get_node("Camera2D").enabled = false
	_player.status.damage_receiver.rng.seed = SEED
	_player.inventory.world_root = _host
	_spawner = CreatureSpawner.new()
	_spawner.noise_bus = _bus
	_host.add_child(_spawner)
	_spawner.set_physics_process(false)
	_spawner.bind(_host, _player, Rect2(), SEED)
	_voices = _spawner.voices
	_voices.set_physics_process(false)
	var loot := LootService.new()
	_host.add_child(loot)
	loot.bind_world(_host, _host, [_player] as Array[Node2D], SEED)

# ---------- helpers ----------

func _frames(count: int = 3) -> void:
	for frame in range(count):
		await get_tree().physics_frame
		await get_tree().create_timer(0.0, true, true, true).timeout

func _seconds(seconds: float) -> void:
	for frame in range(roundi(seconds * Engine.physics_ticks_per_second)):
		await get_tree().physics_frame

func _check(condition: bool, message: String) -> void:
	if not condition:
		_case_failed = true
		print("FAIL case=%s %s" % [_case_name, message])

func _near(actual: float, expected: float, message: String, tolerance: float = 0.0001) -> void:
	_check(absf(actual - expected) <= tolerance, "%s actual=%.4f expected=%.4f" % [message, actual, expected])

func _take_engine_errors() -> void:
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING:
			_check(false, "ENGINE %s:%d %s" % [event.source, event.line, event.message])

func _res(id: StringName) -> CreatureResource:
	return load(RES % id) as CreatureResource

func _creature(id: StringName, at: Vector2, seed_value: int = SEED, resource: CreatureResource = null) -> CreatureBody:
	resource = resource if resource != null else _res(id)
	var creature := resource.scene.instantiate() as CreatureBody
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	creature.setup(resource, rng)
	creature.bind_services(_spawner, _bus)
	creature.target = _player
	creature.position = at
	_host.add_child(creature)
	return creature

func _wall(at: Vector2, size: Vector2) -> StaticBody2D:
	var wall := StaticBody2D.new()
	wall.collision_layer = 1 << 1
	wall.collision_mask = 0
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = size
	shape.shape = rectangle
	wall.add_child(shape)
	wall.position = at
	_host.add_child(wall)
	return wall

func _hits() -> Array[DamageInfo]:
	var hits: Array[DamageInfo] = []
	_player.damage_receiver.hit_taken.connect(func(info: DamageInfo, _lost: float) -> void: hits.append(info))
	return hits

func _items() -> Array[Item]:
	var result: Array[Item] = []
	for child in _host.get_children():
		if child is WorldItem and not child.is_queued_for_deletion():
			result.append(child.instance)
	return result

func _binomial_ok(successes: int, trials: int, p: float) -> bool:
	var sigma := sqrt(trials * p * (1.0 - p))
	return absf(successes - trials * p) <= 4.0 * sigma + 0.5

# ---------- data ----------

func _case_data(id: StringName) -> void:
	var expected: Array = EXPECTED[id]
	var resource := _res(id)
	_check(resource != null, "资源存在")
	if resource == null:
		return
	var health: Array = []
	for skin in resource.skins:
		health.append(skin.max_health if skin.max_health > 0 else resource.max_health)
	health.sort()
	var expected_health: Array = expected[0].duplicate()
	expected_health.sort()
	_check(health == expected_health, "各皮肤生命 %s，应为 %s" % [health, expected_health])
	_near(resource.chase_speed.x, expected[1], "速度下限")
	_near(resource.chase_speed.y, expected[2], "速度上限")
	_near(resource.detection_radius, expected[3], "视线范围")
	var damage: Array = expected[4]
	_check(resource.has_melee() == not damage.is_empty(), "是否有近战")
	for index in range(damage.size()):
		GameConfig.difficulty = [NOVICE, REGULAR, VETERAN][index]
		_near(resource.contact_damage(), damage[index], "难度 %d 接触伤害" % index)
	if not damage.is_empty():
		_near(resource.attack_interval, expected[5], "攻击间隔")
	GameConfig.difficulty = REGULAR
	var creature := _creature(id, ORIGIN + Vector2(800, 0))
	var rolled := creature.chase_speed
	_check(rolled >= expected[1] and rolled <= expected[2], "实例速度在区间内：%.1f" % rolled)
	_check(creature.status.max_health in expected[0], "实例生命 %d 在皮肤生命内" % creature.status.max_health)
	_check(creature.is_in_group(&"zombies") == (resource.faction == CreatureResource.Faction.ZOMBIE), "分组")
	var body_layer := 0 if resource.starts_hidden or resource.behavior == CreatureResource.Behavior.CROW else 1 << 3
	_check(creature.collision_layer == body_layer and creature.collision_mask == 1 << 1, "层 4（埋着时为空）、mask 层 2")

# ---------- single zombie ----------

func _case_full_cycle() -> void:
	var hits := _hits()
	var sounds := _voice_events()
	var zombie := _creature(&"zed_normal", ORIGIN + Vector2(300, 0))
	var kills: Array = []
	_spawner.creature_killed.connect(func(creature: CreatureBody, killer: Node) -> void: kills.append([creature, killer]))
	_check(zombie.current_state_name() == &"Idle", "生成后待机")
	await _seconds(0.1)
	_check(zombie.current_state_name() == &"Chase", "看到 300 px 内的玩家后追击：%s" % zombie.current_state_name())
	_check(_noises.size() == 1 and Vector2(_noises[0].x, _noises[0].y) == ORIGIN and _noises[0].z == 400.0,
		"发现时在玩家位置发 400 px 噪声：%s" % [_noises])
	_check(sounds.any(func(event: Dictionary) -> bool: return event.source == zombie \
		and event.group == zombie.resource.spotted_sound) and _voices.voice_sources().has(zombie), "发现时由实际语音池启动发现音效")
	_check_sound_group(zombie.resource.spotted_sound, CreatureSounds.ZOMBIE_SPOTTED, "发现声音的独立集合")
	var start := zombie.global_position.distance_to(ORIGIN)
	await _seconds(1.0)
	var travelled := start - zombie.global_position.distance_to(ORIGIN)
	_check(travelled >= 88.0 and travelled <= 101.0, "追击 1 秒约 90–100 px：%.1f" % travelled)
	await _seconds(2.5)
	_check(zombie.current_state_name() == &"Attack", "接触后攻击：%s" % zombie.current_state_name())
	var before := hits.size()
	await _seconds(5.0)
	var landed := hits.size() - before
	_check(landed >= 4 and landed <= 6, "5 秒内每秒一击：%d" % landed)
	var normal_hit := func(info: DamageInfo) -> bool:
		return info.source == DamageInfo.Source.ZOMBIE and info.amount == 9.0 \
			and info.creature == DamageInfo.Creature.ZED_NORMAL and info.attacker == zombie
	_check(not hits.is_empty() and hits.all(normal_hit), "普通僵尸伤害 Zed_dmg（普通难度 9）")
	_check(sounds.any(func(event: Dictionary) -> bool: return event.source == zombie \
		and event.group == zombie.resource.attack_sound and event.priority == CreatureVoices.Priority.ATTACK_HIT), "实际命中启动攻击音效且优先级最高")
	_check_sound_group(zombie.resource.attack_sound, CreatureSounds.ZOMBIE_ATTACK, "命中声音的独立集合")
	var knife := DamageInfo.new(70.0, DamageInfo.Source.MELEE, _player)
	zombie.take_damage(knife)
	await _frames(2)
	_check(not is_instance_valid(zombie), "击杀后移除")
	_check(kills.size() == 1 and kills[0][1] == _player, "击杀事件一次，凶手为玩家")
	_check(get_tree().get_nodes_in_group(&"creature_corpse").any(func(node: Node) -> bool: return _host.is_ancestor_of(node)), "留下尸体")

func _case_lose_target() -> void:
	var zombie := _creature(&"zed_normal", ORIGIN + Vector2(300, 0))
	await _seconds(0.1)
	_check(zombie.current_state_name() == &"Chase", "先追击")
	_wall(ORIGIN + Vector2(120, 0), Vector2(10, 400))
	await _seconds(1.2)
	_check(zombie.current_state_name() != &"Chase" and zombie.current_state_name() != &"Attack",
		"墙挡住视线后在下一次每秒检查时放弃：%s" % zombie.current_state_name())
	var far := _creature(&"zed_army", ORIGIN + Vector2(0, -330))
	await _seconds(0.1)
	_check(far.current_state_name() == &"Chase", "330 px 处看到")
	_player.global_position = ORIGIN + Vector2(0, 500)
	await _seconds(1.1)
	_check(far.current_state_name() != &"Chase", "超出 335 px 后放弃：%s" % far.current_state_name())
	var beyond := _creature(&"zed_normal", ORIGIN + Vector2(-345, 500))
	await _seconds(1.1)
	_check(beyond.current_state_name() != &"Chase", "345 px 外不发现")

func _case_idle_walk() -> void:
	var walks := 0
	var samples := 60
	var walkers: Array[CreatureBody] = []
	var starts: Array[Vector2] = []
	for index in range(samples):
		var zombie := _creature(&"zed_normal", ORIGIN + Vector2(3000 + index * 50, 0), SEED + index)
		zombie.set_physics_process(false)
		var idle := zombie.state_machine.get_state(&"Idle") as CreatureIdleState
		zombie.step(0.001)
		_check(idle._period in [4.0, 7.0, 9.0], "走动计时器 choose(4, 7, 9)：%.1f" % idle._period)
		zombie.step(idle._period)
		if zombie.current_state_name() == &"Wander":
			walks += 1
			walkers.append(zombie)
			starts.append(zombie.global_position)
			zombie.set_physics_process(true)
		else:
			zombie.queue_free()
	await _seconds(1.0)
	for index in range(walkers.size()):
		var speed := walkers[index].global_position.distance_to(starts[index])
		_check(speed > 15.0 and speed < 25.0, "游荡 1 秒约 20 px：%.1f" % speed)
	await _seconds(2.5)
	for zombie in walkers:
		_check(zombie.current_state_name() == &"Idle", "走 3 秒后停下")
		zombie.queue_free()
	_check(_binomial_ok(walks, samples, 0.5), "计时器到点时 1/2 概率走动：%d/%d" % [walks, samples])

func _case_noise() -> void:
	var near := _creature(&"zed_normal", ORIGIN + Vector2(-1000, -500))
	var far := _creature(&"zed_normal", ORIGIN + Vector2(-1000, 560))
	await _seconds(0.1)
	var point := ORIGIN + Vector2(-1000, 0)
	_bus.emit_noise(point, 350.0)
	_check(near.current_state_name() == &"Investigate", "距噪声 500 ≤ 350 + 200 时循声：%s" % near.current_state_name())
	_check(far.current_state_name() == &"Idle", "距噪声 560 > 550 时不理会")
	var before := near.global_position.distance_to(point)
	await _seconds(1.0)
	var closer := before - near.global_position.distance_to(point)
	_check(closer >= 70.0 and closer <= 92.0, "以 80–90 px/s 走向噪声：%.1f" % closer)
	await _seconds(1.1)
	_check(near.current_state_name() == &"Idle", "2 秒后停下")

func _case_hit_stagger() -> void:
	var zombie := _creature(&"zed_normal", ORIGIN + Vector2(1500, 0))
	await _seconds(0.1)
	zombie.take_damage(DamageInfo.new(5.0, DamageInfo.Source.BULLET, _player))
	_check(zombie.current_state_name() == &"Investigate", "待机中被打中时乱走：%s" % zombie.current_state_name())
	_near(zombie.status.health, 55.0, "扣血")
	await _seconds(1.1)
	_check(zombie.current_state_name() == &"Idle", "1 秒后停下")

func _case_screamer() -> void:
	var screamer := _creature(&"zed_screamer", ORIGIN + Vector2(300, 0))
	var listener := _creature(&"zed_normal", ORIGIN + Vector2(-1800, 0))
	var hits := _hits()
	var start := screamer.global_position
	await _seconds(2.05)
	_check(screamer.current_state_name() == &"Scream", "看到玩家后尖叫")
	var screams := _noises.filter(func(noise: Vector3) -> bool: return noise.z == 1700.0)
	_check(screams.size() >= 4 and screams.size() <= 5, "每 0.5 秒一次 1700 px 噪声：%d" % screams.size())
	_check(screams.all(func(noise: Vector3) -> bool: return Vector2(noise.x, noise.y) == ORIGIN), "噪声在玩家位置")
	_check(screamer.global_position.distance_to(start) < 0.5, "尖叫时不移动")
	_check(hits.is_empty(), "尖叫者无近战")
	var drawn := 1800.0 - listener.global_position.distance_to(ORIGIN)
	_check(drawn > 100.0, "1800 px 外的僵尸被招向玩家：靠近 %.1f px" % drawn)

func _case_shooter() -> void:
	var resource := (_res(&"zed_shooter") as ShooterResource).duplicate(true) as ShooterResource
	resource.skins = [resource.skins[1]]
	resource.skins[0].weapons = [resource.skins[0].weapons[0]]
	var shooter := _creature(&"zed_shooter", ORIGIN + Vector2(150, 0), SEED, resource)
	shooter.firer.rng.seed = SEED
	var hits := _hits()
	await _seconds(2.2)
	_check(shooter.current_state_name() == &"Chase", "射手发现后接近")
	_check(hits.size() >= 1, "射手命中玩家：%d" % hits.size())
	_check(hits.all(func(info: DamageInfo) -> bool: return info.source == DamageInfo.Source.BULLET and info.amount == 15.0 and info.attacker == shooter),
		"AK-74 射手子弹 20 − 5 = 15，来源子弹")
	_check(_noises.size() == 1, "开火不发噪声（只有发现时的 400 px）：%d" % _noises.size())
	var travelled := 150.0 - shooter.global_position.distance_to(ORIGIN)
	_check(travelled > 30.0 and travelled < 70.0, "以 20–30 px/s 慢速接近：%.1f" % travelled)
	_wall(ORIGIN + Vector2(40, 0), Vector2(8, 300))
	await _frames(2)
	var health := _player.status.health
	shooter.firer.cooldown_remaining = 0.0
	shooter.shoot_at_target()
	_near(_player.status.health, health, "墙后不受伤")

func _case_shooter_pistol() -> void:
	var resource := (_res(&"zed_shooter") as ShooterResource).duplicate(true) as ShooterResource
	resource.skins = [resource.skins[0]]
	var shooter := _creature(&"zed_shooter", ORIGIN + Vector2(100, 0), SEED, resource)
	_check(shooter.status.max_health == 125, "手枪射手 125 HP")
	var infos: Array[DamageInfo] = []
	_player.damage_receiver.hit_taken.connect(func(info: DamageInfo, _lost: float) -> void: infos.append(info))
	_check(shooter.firer != null and shooter.weapon != null, "射手带射击组件与武器")
	await _frames(2)
	for shot in range(20):
		shooter.shoot_at_target()
	_check(not infos.is_empty() and infos.all(func(info: DamageInfo) -> bool: return info.amount == 13.0), "手枪子弹默认 18 − 5 = 13")
	_check(infos.size() < 20, "±20° 散布会打偏：%d/20" % infos.size())

func _case_headshot_receivers() -> void:
	for id in [&"zed_normal", &"zed_tank", &"wolf", &"deer", &"zed_screamer"]:
		var creature := _creature(id, ORIGIN + Vector2(1600, 0))
		var info := DamageInfo.new(10.0, DamageInfo.Source.BULLET, _player, true)
		info.headshot_bonus = 30.0
		var before := creature.status.health
		creature.take_damage(info)
		var expected := 40.0 if id in [&"zed_normal", &"zed_tank"] else 10.0
		_near(before - creature.status.health, expected, "%s 受爆头" % id)

func _case_prey() -> void:
	var deer := _creature(&"deer", ORIGIN + Vector2(200, 0))
	var rabbit := _creature(&"rabbit", ORIGIN + Vector2(0, -200))
	var calm := _creature(&"deer", ORIGIN + Vector2(-310, 0))
	var hits := _hits()
	await _seconds(0.1)
	_check(deer.current_state_name() == &"Flee" and rabbit.current_state_name() == &"Flee", "鹿、兔看到玩家后逃跑")
	_check(calm.current_state_name() == &"Idle", "310 px 外的鹿看不到（视线 300）")
	var deer_start := deer.global_position.distance_to(ORIGIN)
	var rabbit_start := rabbit.global_position.distance_to(ORIGIN)
	await _seconds(1.0)
	var deer_gain := deer.global_position.distance_to(ORIGIN) - deer_start
	var rabbit_gain := rabbit.global_position.distance_to(ORIGIN) - rabbit_start
	_check(deer_gain >= 105.0 and deer_gain <= 131.0, "鹿 110–130 px/s 背离玩家：%.1f" % deer_gain)
	_check(rabbit_gain >= 175.0 and rabbit_gain <= 201.0, "兔 180–200 px/s：%.1f" % rabbit_gain)
	await _seconds(1.1)
	_check(deer.current_state_name() == &"Idle", "跑 2 秒后停下")
	_check(hits.is_empty(), "鹿兔不攻击")
	var flee_point := calm.global_position + Vector2(-100, 0)
	_bus.emit_noise(flee_point, 50.0)
	_check(calm.current_state_name() == &"Flee", "噪声半径 + 200 内也逃")
	await _seconds(0.5)
	_check(calm.global_position.x > ORIGIN.x - 310.0, "背离噪声方向")

func _case_wolf() -> void:
	var hits := _hits()
	var amounts: Array[DamageInfo] = []
	var wolf := _creature(&"wolf", ORIGIN + Vector2(200, 0))
	wolf.player_hit.connect(func(info: DamageInfo) -> void: amounts.append(info))
	await _seconds(3.0)
	_check(wolf.current_state_name() == &"Attack", "狼追上后撕咬：%s" % wolf.current_state_name())
	var before := amounts.size()
	await _seconds(6.0)
	var bites := amounts.size() - before
	_check(bites == 4, "6 秒 4 口（1.5 秒一次）：%d" % bites)
	_check(not amounts.is_empty() and amounts.all(func(info: DamageInfo) -> bool: return info.amount == 8.0 and info.creature == DamageInfo.Creature.WOLF),
		"狼咬使用狼伤害（普通难度 8）")
	_check(hits.size() == amounts.size(), "每口都落到玩家")

func _case_bite_difficulty(difficulty: int, wolf_damage: float, zombie_damage: float) -> void:
	GameConfig.difficulty = difficulty
	var pistol := ItemCreator.create_item_from_id(ItemTestIds.PROJECT_PM)
	_check(_player.inventory.put_to_inventory(pistol), "夹具装备 PM 手枪（本项目物品 id 197）")
	_check(_player.weapon_hands.set_held(PlayerInventory.EquipmentType.PISTOL) and _player.weapon_hands.held_item() == pistol \
		and not _player.weapon_hands.is_melee(), "夹具实际持有手枪，受击走持枪分支")
	var wolf := _creature(&"wolf", ORIGIN + Vector2(10, 0))
	var zombie := _creature(&"zed_normal", ORIGIN + Vector2(-10, 0))
	wolf.set_physics_process(false)
	zombie.set_physics_process(false)
	_near(GameConfig.scale(&"wolf_dmg"), wolf_damage, "狼伤害难度表")
	_near(GameConfig.scale(&"zed_dmg"), zombie_damage, "普通僵尸伤害难度表")
	var before := _player.status.health
	var wolf_hit := wolf.hit_target(wolf.resource.damage_multiplier)
	_check(wolf_hit != null, "狼实际咬中玩家")
	if wolf_hit != null:
		_near(wolf_hit.amount, wolf_damage, "狼咬载荷伤害")
		_check(wolf_hit.source == DamageInfo.Source.ZOMBIE and wolf_hit.creature == DamageInfo.Creature.WOLF and wolf_hit.attacker == wolf,
			"狼咬保留受击来源、狼细分与攻击者")
	_near(before - _player.status.health, wolf_damage, "狼咬玩家实际扣血（无护甲、持枪）")
	before = _player.status.health
	var zombie_hit := zombie.hit_target(zombie.resource.damage_multiplier)
	_check(zombie_hit != null, "普通僵尸实际咬中玩家")
	if zombie_hit != null:
		_near(zombie_hit.amount, zombie_damage, "普通僵尸仍使用僵尸伤害")
		_check(zombie_hit.creature == DamageInfo.Creature.ZED_NORMAL and zombie_hit.attacker == zombie, "僵尸咬保留普通僵尸细分与攻击者")
	_near(before - _player.status.health, zombie_damage, "僵尸咬玩家实际扣血（无护甲、持枪）")
	print("BITE_DIFFICULTY difficulty=%s wolf=%.0f zombie=%.0f" % [GameConfig.Difficulty.keys()[difficulty], wolf_damage, zombie_damage])

func _case_crow() -> void:
	var sounds := _voice_events()
	var crow := _creature(&"crow", ORIGIN + Vector2(250, 0))
	_check(crow.collision_layer == 0, "乌鸦不在敌人身体层")
	crow.take_damage(DamageInfo.new(100.0, DamageInfo.Source.BULLET, _player))
	_near(crow.status.health, crow.status.max_health, "乌鸦不可击杀")
	await _seconds(0.1)
	_check(crow.current_state_name() == &"Fly", "300 px 内起飞：%s" % crow.current_state_name())
	_check(sounds.any(func(event: Dictionary) -> bool: return event.source == crow \
		and event.group == crow.resource.takeoff_sound) and _voices.voice_sources().has(crow), "实际起飞由语音池启动乌鸦叫")
	_check_sound_group(crow.resource.takeoff_sound, CreatureSounds.CROW, "乌鸦叫声的独立集合")
	var start := crow.global_position
	await _seconds(1.0)
	_check(crow.global_position.y < start.y and crow.global_position.distance_to(start) > 195.0, "向上方以 200+ px/s 飞走")
	await _seconds(2.2)
	_check(not is_instance_valid(crow), "淡出后消失")
	var far := _creature(&"crow", ORIGIN + Vector2(310, 0))
	await _seconds(4.1)
	_check(far.current_state_name() == &"Perch", "310 px 外不惊飞")
	_bus.emit_noise(ORIGIN + Vector2(-90, 0), 100.0)
	_check(far.current_state_name() == &"Fly", "噪声半径 + 300 内惊飞")

func _case_buried() -> void:
	var buried := _creature(&"zed_buried", ORIGIN + Vector2(150, 0))
	await _seconds(0.1)
	_check(buried.current_state_name() == &"Hidden" or buried.current_state_name() == &"Emerge", "埋在地下")
	_check(buried.collision_layer == 0, "埋着时不可被命中")
	var health := buried.status.health
	buried.take_damage(DamageInfo.new(10.0, DamageInfo.Source.BULLET, _player))
	_near(buried.status.health, health, "埋着时不受伤")
	var far := _creature(&"zed_buried", ORIGIN + Vector2(0, 260))
	await _seconds(3.1)
	_check(far.current_state_name() == &"Hidden", "200 px 外不出土")
	_check(buried.current_state_name() == &"Chase" or buried.current_state_name() == &"Attack", "出土后追击：%s" % buried.current_state_name())
	_check(buried.collision_layer == 1 << 3, "出土后可被命中")

func _case_tank() -> void:
	var resource := _res(&"zed_tank").duplicate(true) as CreatureResource
	resource.charge_chance = 1.0
	var tank := _creature(&"zed_tank", ORIGIN + Vector2(300, 0), SEED, resource)
	await _seconds(0.1)
	_check(tank.current_state_name() == &"Chase", "看到后追击")
	var start := tank.global_position.x
	await _seconds(0.9)
	_near(start - tank.global_position.x, 110.0 * 0.9, "追击 110 px/s", 4.0)
	await _seconds(0.2)
	_check(tank.current_state_name() == &"Windup", "每秒判定后进入蓄力：%s" % tank.current_state_name())
	var windup_start := tank.global_position
	await _seconds(1.1)
	_check(tank.global_position.distance_to(windup_start) < 0.5, "蓄力 1.5 秒不动")
	_wall(tank.global_position + Vector2(-150, 0), Vector2(10, 300))
	await _seconds(0.5)
	_check(tank.current_state_name() == &"Charge", "蓄力后冲锋：%s" % tank.current_state_name())
	await _seconds(1.0)
	_check(tank.current_state_name() == &"Stun", "冲锋撞墙后眩晕：%s" % tank.current_state_name())
	await _seconds(3.1)
	_check(tank.current_state_name() != &"Stun", "3 秒后恢复")
	var punches: Array[DamageInfo] = []
	var puncher := _creature(&"zed_tank", ORIGIN + Vector2(0, 10))
	puncher.player_hit.connect(func(info: DamageInfo) -> void: punches.append(info))
	puncher.state_machine.set_state(&"Attack")
	await _seconds(3.05)
	var heavy := punches.filter(func(info: DamageInfo) -> bool: return info.amount == 18.0)
	_check(heavy.size() == 3, "每秒一拳 Zed_dmg × 2 = 18：%d" % heavy.size())

func _case_acid() -> void:
	var scene := load("res://creature/acid_puddle.tscn") as PackedScene
	for index in range(2):
		var puddle := scene.instantiate() as AcidPuddle
		puddle.configure(1.0, AcidPuddle.DEATH_SECONDS, 0.0, SEED + index)
		_host.add_child(puddle)
		puddle.global_position = ORIGIN + Vector2(index * 5, 0)
	await _frames(3)
	_check(_player.get_node_or_null("AcidExposure") is AcidExposure, "物理重叠已建立接收方")
	_player.status.health = 100.0
	await _seconds(3.02)
	_near(_player.status.health, 85.0, "两滩重叠仍每秒 5 点", 0.01)
	var away := scene.instantiate() as AcidPuddle
	away.configure(AcidPuddle.TRAIL_SCALE, AcidPuddle.TRAIL_SECONDS, 0.0, SEED)
	_host.add_child(away)
	away.global_position = ORIGIN + Vector2(500, 0)
	await _seconds(2.1)
	_check(not is_instance_valid(away), "小酸液 2 秒后消失")
	var fast := (_res(&"zed_fast").duplicate(true)) as CreatureResource
	fast.skins = [fast.skins[3]]
	var acid_zombie := _creature(&"zed_fast", ORIGIN + Vector2(1200, 0), SEED, fast)
	_check(acid_zombie.status.max_health == 120, "酸液快速僵尸 120 HP")
	await _seconds(1.05)
	var trails := get_tree().get_nodes_in_group(&"acid_puddle").filter(func(node: Node) -> bool: return node.global_position.distance_to(ORIGIN) > 600.0)
	_check(trails.size() == 2, "每 0.5 秒留一滩小酸液：%d" % trails.size())

func _case_drop_rates() -> void:
	var dropped := 0
	var trials := 400
	for index in range(trials):
		var zombie := _creature(&"zed_normal", ORIGIN + Vector2(100, 400), SEED + index)
		zombie.set_physics_process(false)
		var before := _items().size()
		zombie.kill(_player)
		if _items().size() > before:
			dropped += 1
		if index % 50 == 49:
			for item in _items():
				ItemTestWorld.world(item).queue_free()
			await _frames(1)
	_check(_binomial_ok(dropped, trials, 2.0 / 7.0), "普通僵尸 2/7 掉落：%d/%d" % [dropped, trials])
	var army_dropped := 0
	for index in range(trials):
		var army := _creature(&"zed_army", ORIGIN + Vector2(100, 400), SEED + index)
		army.set_physics_process(false)
		var before := _items().size()
		army.kill(_player)
		if _items().size() > before:
			army_dropped += 1
	_check(_binomial_ok(army_dropped, trials, 1.0 / 7.0), "军队僵尸 1/7 掉落：%d/%d" % [army_dropped, trials])
	var far_drops := 0
	for index in range(60):
		var distant := _creature(&"zed_normal", ORIGIN + Vector2(510, 0), SEED + index)
		distant.set_physics_process(false)
		var before := _items().size()
		distant.kill(_player)
		if _items().size() > before:
			far_drops += 1
	_check(far_drops == 0, "玩家在 500 px 外不掉落")
	var tank := _creature(&"zed_tank", ORIGIN + Vector2(900, 0))
	tank.set_physics_process(false)
	var before_tank := _items().size()
	tank.kill(_player)
	var tank_items := _items().slice(before_tank)
	_check(tank_items.size() == 1 and tank_items[0].get_item_id() in [1, 3, 0, 6], "坦克必掉一种弹药（无距离限制）")

func _case_shooter_drop() -> void:
	var durabilities: Array[float] = []
	for index in range(30):
		var shooter := _creature(&"zed_shooter", ORIGIN + Vector2(100, 300), SEED + index)
		shooter.set_physics_process(false)
		var weapon_id := shooter.weapon.weapon_item_id
		var before := _items().size()
		shooter.kill(_player)
		var dropped := _items().slice(before)
		var guns := dropped.filter(func(item: Item) -> bool: return item is RangedWeapon)
		_check(guns.size() == 1 and guns[0].get_item_id() == weapon_id, "射手必掉所持武器")
		if not guns.is_empty():
			durabilities.append(guns[0].durability)
			var rounds: int = guns[0].get_round_count()
			_check(rounds <= shooter.weapon.mag_drop_max, "弹匣不超过 round(random(N))")
	_check(durabilities.all(func(value: float) -> bool: return value >= 10.0 and value <= 30.0), "耐久 round(random(10, 30))")

func _case_drop_items_exist() -> void:
	var map := load("res://item/res/origin_item_map.tres")
	for id in EXPECTED:
		var resource := _res(id)
		for item_id in resource.drop_items:
			_check(ItemCreator.get_resource(item_id) != null and item_id in map.project_ids, "%s 掉落的本项目物品 id %d 在对照表内" % [id, item_id])
		for skin in resource.skins:
			for weapon in skin.weapons:
				var gun := ItemCreator.create_item_from_id(weapon.weapon_item_id)
				_check(gun is RangedWeapon and weapon.weapon_item_id in map.project_ids, "射手武器 %d 是远程武器" % weapon.weapon_item_id)
				if gun != null:
					ItemTestWorld.dispose(gun)
				if weapon.bonus_ammo_item_id >= 0:
					_check(weapon.bonus_ammo_item_id in map.project_ids, "附加弹药 %d 在对照表内" % weapon.bonus_ammo_item_id)
	await _frames(1)

# ---------- spawn table and spawner ----------

func _case_table_distribution() -> void:
	var table := load("res://creature/spawn_tables.tres") as SpawnTable
	var rule := table.find(0, 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var counts := {}
	var trials := 30000
	for index in range(trials):
		var picked := rule.pick(rng, 0)
		counts[picked.id] = counts.get(picked.id, 0) + 1
	_check(_binomial_ok(counts.get(&"zed_normal", 0), trials, 14.0 / 15.0 * 0.75), "帧 0 普通 0.7：%s" % counts)
	_check(_binomial_ok(counts.get(&"zed_screamer", 0), trials, 1.0 / 30.0), "帧 0 尖叫者 1/30")
	_check(_binomial_ok(counts.get(&"zed_shooter_puncher", 0), trials, 1.0 / 30.0), "帧 0 射手 1/30")
	_check(_binomial_ok(counts.get(&"zed_fast", 0), trials, 14.0 / 15.0 * 0.25), "关卡 0 坦克分支退回快速")
	_check(not counts.has(&"zed_tank"), "关卡 0 无坦克")
	counts.clear()
	for index in range(trials):
		var picked := rule.pick(rng, 2)
		counts[picked.id] = counts.get(picked.id, 0) + 1
	_check(_binomial_ok(counts.get(&"zed_tank", 0), trials, 14.0 / 15.0 * 0.25 / 50.0), "关卡 2 坦克 1/50 × 1/4 × 14/15：%s" % counts)

func _case_table_frames() -> void:
	var table := load("res://creature/spawn_tables.tres") as SpawnTable
	_check(table.find(2, 0) == null, "帧 2 不刷任何东西")
	_check(table.find(3, 0).target_count(4) == 5 and table.find(3, 0).options[0].creature.id == &"wolf", "帧 3 五只狼")
	_check(table.find(4, 0).target_count(4) == 1 and table.find(4, 0).options[0].creature.id == &"deer", "帧 4 一只鹿")
	_check(table.find(6, 0).target_count(4) == 1 and table.find(6, 0).options[0].creature.id == &"rabbit", "帧 6 一只兔")
	_check(table.find(5, 0).target_count(4) == 10 and table.find(5, 0).requires_hordes, "帧 5 尸群 10 只")
	_check(table.find(1, 2).target_count(4) == 7, "军队点子类 2：Zed_per_base + 3")
	var rng := RandomNumberGenerator.new()
	for level in [0, 1]:
		rng.seed = SEED
		var army := 0
		for index in range(3000):
			var picked := table.find(MILITARY_SPAWN_FRAME, MILITARY_CAMP_SUBTYPE).pick(rng, level)
			_check(picked != null and picked.id in [&"zed_army", &"zed_shooter"], "军营子类 1 关卡 %d 每格均有军队僵尸或射手" % level)
			if picked != null and picked.id == &"zed_army":
				army += 1
		_check(_binomial_ok(army, 3000, 0.9), "军营子类 1 关卡 %d 军队僵尸概率 0.9：%d" % [level, army])

func _case_military_tank_branch(level: int) -> void:
	var probe := RandomNumberGenerator.new()
	var tank_seed := -1
	for seed_value in range(10000):
		probe.seed = seed_value
		var roll := probe.randf()
		if roll >= MILITARY_CAMP_SHOOTER_CHANCE and roll < MILITARY_CAMP_SHOOTER_CHANCE + MILITARY_CAMP_TANK_CHANCE:
			tank_seed = seed_value
			break
	_check(tank_seed >= 0, "找到命中军营射手概率 0.1 之后、坦克概率 0.9 × 1/30 以内的独立随机种子")
	if tank_seed < 0:
		return
	var rule := _spawner.table.find(MILITARY_SPAWN_FRAME, MILITARY_CAMP_SUBTYPE)
	probe.seed = tank_seed
	var picked := rule.pick(probe, level)
	var expected_id: StringName = &"zed_army" if level < 2 else &"zed_tank"
	_check(picked != null and picked.id == expected_id, "军营坦克分支关卡 %d 应选 %s" % [level, expected_id])
	GameConfig.level = level
	var camp := _point(ORIGIN + Vector2(1800, 0), MILITARY_SPAWN_FRAME, MILITARY_CAMP_SUBTYPE)
	_spawner.refresh_points()
	_spawner.rng.seed = tank_seed
	var spawned: Array[CreatureBody] = []
	_spawner.creature_spawned.connect(func(creature: CreatureBody) -> void: spawned.append(creature))
	_spawner.run_check()
	_check(not spawned.is_empty() and spawned[0].resource.id == expected_id, "实际刷新器首次命中坦克分支时生成 %s" % expected_id)
	_check(_spawner.alive_at(camp) == GameConfig.zed_per_base(), "无阻挡军营刷新达到目标数量，不留空格")
	print("MILITARY_TANK_BRANCH level=%d seed=%d first=%s alive=%d" % [level, tank_seed,
		spawned[0].resource.id if not spawned.is_empty() else &"none", _spawner.alive_at(camp)])

func _point(at: Vector2, frame: int, subtype := 0) -> ZombieSpawnPoint:
	var point := load("res://environment/markers/zombie_spawn_point.tscn").instantiate() as ZombieSpawnPoint
	point.frame = frame
	point.subtype = subtype
	point.position = at
	_host.add_child(point)
	return point

func _case_spawner_window() -> void:
	var near := _point(ORIGIN + Vector2(1000, 0), 0)
	var ring := _point(ORIGIN + Vector2(0, 1700), 0)
	var far := _point(ORIGIN + Vector2(-2500, 0), 0)
	var wolves := _point(ORIGIN + Vector2(-1800, 0), 3)
	_spawner.refresh_points()
	_spawner.run_check()
	_check(_spawner.alive_at(near) == 0, "1500 px 内不刷")
	_check(_spawner.alive_at(far) == 0, "2000 px 外不刷")
	_check(_spawner.alive_at(ring) == 4, "1500–2000 px 刷满 Zed_per_base（普通难度起始 4）：%d" % _spawner.alive_at(ring))
	_check(_spawner.alive_at(wolves) == 5, "狼点 5 只：%d" % _spawner.alive_at(wolves))
	_spawner.run_check()
	_check(_spawner.alive_at(ring) == 4, "已满不再刷")
	var victims: Array = _spawner.creatures().filter(func(creature: CreatureBody) -> bool: return creature.home == ring)
	(victims[0] as CreatureBody).kill(_player)
	await _frames(1)
	_check(_spawner.alive_at(ring) == 3, "死亡后腾出名额")
	_spawner.run_check()
	_check(_spawner.alive_at(ring) == 4, "下次检查补足")
	_player.global_position = ORIGIN + Vector2(0, -2600)
	_spawner.run_check()
	_check(_spawner.alive_at(wolves) == 0, "离玩家 2000 px 外回收")
	var remaining: Array = _spawner.creatures().filter(func(creature: CreatureBody) -> bool: return creature.home == ring)
	_check(remaining.size() == _spawner.alive_at(ring), "回收与名额一致")

func _case_spawner_milestones() -> void:
	var expected := {NOVICE: [3, 4, 5], REGULAR: [4, 5, 5], VETERAN: [5, 5, 6]}
	for difficulty in expected:
		GameConfig.difficulty = difficulty
		GameConfig.level = 0
		TimeSystem.reset_run()
		_check(GameConfig.zed_per_base() == expected[difficulty][0], "难度 %d 起始" % difficulty)
		TimeSystem.advance(179.0)
		_check(GameConfig.zed_per_base() == expected[difficulty][0], "难度 %d 179 秒仍为起始" % difficulty)
		TimeSystem.advance(1.0)
		_check(GameConfig.zed_per_base() == expected[difficulty][1], "难度 %d 180 秒" % difficulty)
		TimeSystem.advance(4819.0)
		_check(GameConfig.zed_per_base() == expected[difficulty][1], "难度 %d 4999 秒" % difficulty)
		TimeSystem.advance(1.0)
		_check(GameConfig.zed_per_base() == expected[difficulty][2], "难度 %d 5000 秒" % difficulty)
		GameConfig.level = 1
		_check(GameConfig.zed_per_base() == expected[difficulty][1], "难度 %d 关卡 1 起始" % difficulty)
		GameConfig.level = 2
		_check(GameConfig.zed_per_base() == expected[difficulty][2], "难度 %d 关卡 2 起始" % difficulty)
	GameConfig.difficulty = REGULAR
	GameConfig.level = 0
	_check(not GameConfig.hordes_enabled(), "关卡 0 无尸群")
	var horde := _point(ORIGIN + Vector2(1700, 0), 5)
	_spawner.refresh_points()
	_spawner.run_check()
	_check(_spawner.alive_at(horde) == 0, "关卡 0 尸群点不刷")
	GameConfig.level = 2
	_spawner.run_check()
	_check(_spawner.alive_at(horde) == 10, "关卡 2 尸群 10 只")
	var members: Array = _spawner.creatures().filter(func(creature: CreatureBody) -> bool: return creature.home == horde)
	_check(members.all(func(creature: CreatureBody) -> bool: return creature.persistent), "尸群不按距离回收")
	GameConfig.level = 0
	TimeSystem.reset_run()
	TimeSystem.advance(179.5)
	var ring := _point(ORIGIN + Vector2(-1700, 0), 0)
	_spawner.refresh_points()
	_spawner.set_physics_process(true)
	await _seconds(1.0)
	_spawner.set_physics_process(false)
	_near(TimeSystem.survival_seconds, 179.5, "刷新器不再推进全局存活时间")
	TimeSystem.advance(0.5)
	_check(TimeSystem.survival_seconds >= 180.0, "时钟推进存活时间")
	_spawner.run_check()
	_check(_spawner.alive_at(ring) == 5, "存活 180 秒后每点 5 只：%d" % _spawner.alive_at(ring))

func _case_spawner_trigger() -> void:
	var point := _point(ORIGIN + Vector2(1700, 0), 4)
	_spawner.refresh_points()
	_spawner.tick(1.0)
	_check(_spawner.checks_run == 1, "开始时检查一次")
	_check(_spawner.alive_at(point) == 1, "鹿点 1 只")
	_spawner.tick(1.0)
	_check(_spawner.checks_run == 1, "玩家未移动不再检查")
	_player.global_position = ORIGIN + Vector2(0, 390)
	_spawner.tick(1.0)
	_check(_spawner.checks_run == 1, "移动 390 px 不检查")
	_player.global_position = ORIGIN + Vector2(0, 410)
	_spawner.tick(1.0)
	_check(_spawner.checks_run == 2, "移动超过 400 px 后检查")
	_spawner.world_bounds = Rect2(ORIGIN - Vector2(3000, 3000), Vector2(6000, 6000))
	var outside := _creature(&"zed_normal", ORIGIN + Vector2(3100, 0))
	outside.persistent = true
	_spawner.run_check()
	await _frames(1)
	_check(not is_instance_valid(outside), "地图外的生物被清除")
	var blocked := _wall(ORIGIN + Vector2(-1000, 0), Vector2(60, 60))
	await _frames(2)
	_check(_spawner.spawn(_res(&"zed_normal"), ORIGIN + Vector2(-1000, 0)) == null, "落在世界实体上的生成被丢弃")
	_check(_spawner.spawn(_res(&"zed_normal"), ORIGIN + Vector2(-1100, 0)) != null, "空地正常生成")
	blocked.queue_free()

func _case_kill_event() -> void:
	var events: Array = []
	_spawner.creature_killed.connect(func(creature: CreatureBody, killer: Node) -> void: events.append(killer))
	var wolf := _creature(&"wolf", ORIGIN + Vector2(1500, 0))
	wolf.take_damage(DamageInfo.new(30.0, DamageInfo.Source.BULLET, _player))
	wolf.take_damage(DamageInfo.new(30.0, DamageInfo.Source.BULLET, _player))
	wolf.take_damage(DamageInfo.new(30.0, DamageInfo.Source.BULLET, _player))
	await _frames(1)
	_check(events.size() == 1 and events[0] == _player, "击杀事件只发一次")

func _case_lethal_attribution(reason: String) -> void:
	var creature := _creature(&"zed_normal", ORIGIN + Vector2(100, 0))
	creature.set_physics_process(false)
	var killers: Array[Node] = []
	_spawner.creature_killed.connect(func(_creature: CreatureBody, killer: Node) -> void: killers.append(killer))
	var before := creature.status.health
	creature.take_damage(DamageInfo.new(1.0, DamageInfo.Source.BULLET, _player))
	_check(creature.status.health == before - 1.0 and killers.is_empty(), "玩家非致死命中真实扣血，不产生击杀")
	match reason:
		"environment": creature.take_damage(DamageInfo.new(1000.0, DamageInfo.Source.ACID, null))
		"kill_null": creature.kill(null)
		"direct_status": creature.status.health = 0.0
	_check(killers.size() == 1 and killers[0] == null, "之后非玩家致死不归属早先玩家：" + reason)
	creature.kill(_player)
	_check(killers.size() == 1, "重复致死不重复通知刷新器")
	await _frames(2)
	_check(not is_instance_valid(creature), "非玩家致死仍完成释放")

# ---------- World interaction and spawn rules ----------

func _case_world_far_noise() -> void:
	var far := _spawner.spawn(_res(&"zed_normal"), ORIGIN + Vector2(1800, 0))
	_check(far != null, "刷新器生成 1800 px 处的僵尸")
	if far == null:
		return
	await _frames(2)
	_check(far.process_mode == Node.PROCESS_MODE_INHERIT and far.can_process(), "远处生物不被冻结")
	var start := far.global_position.distance_to(ORIGIN)
	for pulse in range(4):
		_bus.emit_noise(ORIGIN, 1700.0)
		await _seconds(0.5)
	var closer := start - far.global_position.distance_to(ORIGIN)
	_check(closer > 100.0, "1700 px 噪声把 1800 px 外的僵尸拉近：%.1f" % closer)
	far.global_position = ORIGIN + Vector2(1550, 0)
	_check(not far.can_see_target(INF), "1500 px 外不做视线检查（ npc_blinder）")
	far.global_position = ORIGIN + Vector2(300, 0)
	_check(far.can_see_target(335.0), "近处照常看见")

func _case_world_reentry() -> void:
	var zombie := _creature(&"zed_normal", ORIGIN + Vector2(-1200, 0))
	await _seconds(0.1)
	var root := _host.get_parent()
	root.remove_child(_host)
	await _frames(1)
	root.add_child(_host)
	await _frames(2)
	_bus.emit_noise(ORIGIN + Vector2(-1200, 300), 200.0)
	_check(zombie.current_state_name() == &"Investigate", "World 离树再入树后仍听到噪声：%s" % zombie.current_state_name())

func _case_world_retarget() -> void:
	var zombie := _spawner.spawn(_res(&"zed_normal"), ORIGIN + Vector2(600, 0))
	var second := load(PLAYER_SCENE).instantiate() as Player
	second.position = ORIGIN + Vector2(620, 0)
	_host.add_child(second)
	second.set_physics_process(false)
	second.get_node("Camera2D").enabled = false
	await _frames(2)
	_spawner.set_player(second)
	_check(zombie.target == second, "set_player 让在场生物换目标")
	_player.queue_free()
	_player = second
	await _seconds(1.2)
	_check(zombie.target == second and zombie.current_state_name() != &"Idle", "旧玩家释放后仍追新玩家：%s" % zombie.current_state_name())
	var orphan := _creature(&"zed_normal", ORIGIN + Vector2(900, 0))
	orphan.target = null
	await _seconds(1.1)
	_check(orphan.target == second, "目标为空时取本 World 的玩家")
	var other := Node2D.new()
	other.name = "OtherWorld"
	get_tree().root.add_child(other)
	var other_bus := NoiseBus.new()
	other.add_child(other_bus)
	var other_player := load(PLAYER_SCENE).instantiate() as Player
	other_player.position = ORIGIN + Vector2(800, 0)
	other.add_child(other_player)
	other_player.set_physics_process(false)
	other_player.status.process_mode = Node.PROCESS_MODE_DISABLED
	other_player.get_node("Camera2D").enabled = false
	var other_spawner := CreatureSpawner.new()
	other_spawner.noise_bus = other_bus
	other.add_child(other_spawner)
	other_spawner.set_physics_process(false)
	other_spawner.bind(other, other_player, Rect2(), SEED)
	var stranger := _res(&"zed_normal").scene.instantiate() as CreatureBody
	stranger.setup(_res(&"zed_normal"))
	stranger.bind_services(other_spawner, other_bus)
	stranger.position = ORIGIN + Vector2(610, 0)
	other.add_child(stranger)
	stranger.set_physics_process(false)
	stranger.target = null
	stranger.step(0.01)
	_check(stranger.target == other_player and stranger.target != _player, "跨 World 的空目标只恢复为注入刷新器的玩家")
	other.queue_free()

func _case_world_shooter_far_drop() -> void:
	var shooter := _creature(&"zed_shooter", ORIGIN + Vector2(600, 0))
	shooter.set_physics_process(false)
	var before := _items().size()
	shooter.kill(_player)
	var guns := _items().slice(before).filter(func(item: Item) -> bool: return item is RangedWeapon)
	_check(guns.size() == 1, "玩家在 600 px 外射手仍掉枪")

func _case_world_forest_crows() -> void:
	var locations := Node2D.new()
	_host.add_child(locations)
	var count := 90
	for index in range(count):
		var forest := LocationTemplate.new()
		forest.scene_file_path = "res://environment/location_template/wild/forest_1.tscn"
		forest.position = ORIGIN + Vector2(800, 0) - Vector2.ONE * WorldGrid.BLOCK_PX * 0.5
		locations.add_child(forest)
	_spawner.bind(_host, _player, Rect2(), SEED, null, locations)
	var crows := func() -> int:
		return _spawner.creatures().filter(func(creature: CreatureBody) -> bool: return creature.resource.id == &"crow").size()
	_spawner.run_check()
	var first: int = crows.call()
	# Expected crows per load: 1/3 × (1 + 1/2) = 0.5 per forest.
	_check(first >= 30 and first <= 60, "首次载入约 0.5 只 / 森林：%d" % first)
	_player.global_position = ORIGIN + Vector2(-2000, 0)
	_spawner.run_check()
	await _frames(1)
	_check(crows.call() == 0, "离开 1500 px 后乌鸦消失")
	_player.global_position = ORIGIN
	_spawner.run_check()
	var second: int = crows.call()
	_check(second >= 30 and second <= 60, "再次载入森林重新生成乌鸦：%d" % second)
	_spawner.run_check()
	_check(crows.call() == second, "已载入期间不重复生成")

func _case_world_horde_still() -> void:
	GameConfig.level = 2
	var horde := _point(ORIGIN + Vector2(1700, 0), 5)
	var ring := _point(ORIGIN + Vector2(-1700, 0), 0)
	_spawner.refresh_points()
	_spawner.run_check()
	var members: Array = _spawner.creatures().filter(func(creature: CreatureBody) -> bool: return creature.home == horde)
	var others: Array = _spawner.creatures().filter(func(creature: CreatureBody) -> bool: return creature.home == ring)
	_check(members.size() == 10 and members.all(func(creature: CreatureBody) -> bool: return not creature.can_wander), "尸群不走动")
	_check(not others.is_empty() and others.all(func(creature: CreatureBody) -> bool: return creature.can_wander), "普通点照常走动")
	var walked := false
	for second in range(20):
		await _seconds(1.0)
		for creature in members:
			if is_instance_valid(creature) and creature.current_state_name() == &"Wander":
				walked = true
	var states := members.map(func(creature) -> String: return String(creature.current_state_name()) if is_instance_valid(creature) else "freed")
	_check(not walked, "尸群 20 秒内没有走动：%s" % [states])

func _case_world_frame8() -> void:
	var table := load("res://creature/spawn_tables.tres") as SpawnTable
	for subtype in [4, 5]:
		var rule := table.find(8, subtype)
		_check(rule != null and rule.target_count(4) == 10 and rule.options[0].creature.id == &"zed_normal"
			and rule.one_shot and rule.persistent and not rule.idle_walk, "帧 8 子类 %d：10 只普通、一次性、不回收、不走动" % subtype)
	_check(table.find(8, 3).idle_walk, "帧 8 快速僵尸照常走动（快速控制器的走动不查 iv[6]）")

func _case_lifecycle_families() -> void:
	var expected := {
		&"zed_normal": ["Attack", "Chase", "Dead", "Idle", "Investigate", "Wander"],
		&"zed_buried": ["Attack", "Chase", "Dead", "Emerge", "Hidden", "Idle", "Investigate", "Wander"],
		&"zed_shooter": ["Chase", "Dead", "Idle", "Investigate", "Wander"],
		&"zed_screamer": ["Dead", "Idle", "Scream", "Wander"],
		&"zed_tank": ["Attack", "Charge", "Chase", "Dead", "Idle", "Stun", "Windup"],
		&"wolf": ["Attack", "Chase", "Dead", "Idle", "Investigate"],
		&"deer": ["Dead", "Flee", "Idle"],
		&"crow": ["Dead", "Fly", "Perch"],
	}
	for id in expected:
		var creature := _creature(id, ORIGIN + Vector2(900, 0))
		creature.set_physics_process(false)
		var names: Array[String] = []
		for state in creature.state_machine.get_children():
			names.append(String(state.name))
		names.sort()
		_check(names == expected[id], "%s 只挂家族所需状态：%s" % [id, names])
	for id in [&"zed_normal", &"zed_army", &"zed_fast", &"zed_buried", &"zed_shooter", &"zed_shooter_puncher"]:
		_check_sound_group(_res(id).spotted_sound, CreatureSounds.ZOMBIE_SPOTTED, "%s 发现音效列表" % id)
	for id in [&"zed_normal", &"zed_army", &"zed_fast", &"zed_buried"]:
		_check_sound_group(_res(id).attack_sound, CreatureSounds.ZOMBIE_ATTACK, "%s 命中音效列表" % id)
	_check_sound_group(_res(&"zed_tank").attack_sound, CreatureSounds.ZOMBIE_ATTACK, "坦克定时拳击音效列表")
	_check_sound_group(_res(&"zed_tank").contact_hit_sound, CreatureSounds.TANK, "坦克首次接触音效列表")
	_check(_res(&"zed_tank").death_sound == _res(&"zed_tank").contact_hit_sound, "坦克死亡复用首次接触的坦克音效组")
	_check_sound_group(_res(&"wolf").spotted_sound, CreatureSounds.WOLF_SPOTTED, "狼发现音效列表")
	_check_sound_group(_res(&"wolf").attack_sound, CreatureSounds.WOLF_ATTACK, "狼命中音效列表")
	_check_sound_group(_res(&"crow").takeoff_sound, CreatureSounds.CROW, "乌鸦起飞音效列表")
	_check(_res(&"zed_screamer").spotted_sound == null and _res(&"deer").attack_sound == null, "没有原有音效的类型保持空资源")

func _case_lifecycle_tank_hit_sounds() -> void:
	var resource := _res(&"zed_tank").duplicate() as CreatureResource
	resource.contact_hit_chance = 1.0
	var tank := _creature(&"zed_tank", ORIGIN + Vector2(10, 0), SEED, resource)
	tank.set_physics_process(false)
	var hits: Array[DamageInfo] = []
	tank.player_hit.connect(func(info: DamageInfo) -> void: hits.append(info))
	var voices := _voice_events()
	tank.state_machine.set_state(&"Attack")
	_check(hits.size() == 1 and hits[0].amount == 9.0, "坦克首次接触实际造成一倍伤害")
	_check(voices.size() == 1 and voices[0].source == tank and voices[0].group == resource.contact_hit_sound \
		and voices[0].priority == CreatureVoices.Priority.ATTACK_HIT, "首次接触实际播放坦克组且优先级最高")
	_check_sound_group(resource.contact_hit_sound, CreatureSounds.TANK, "首次接触的独立声音期望")
	tank.step(0.999)
	_check(hits.size() == 1, "定时拳击在完整一秒前不触发")
	tank.step(0.002)
	_check(hits.size() == 2 and hits[1].amount == 18.0, "坦克定时拳击实际造成二倍伤害")
	_check(voices.size() == 2 and voices[1].source == tank and voices[1].group == resource.attack_sound \
		and voices[1].priority == CreatureVoices.Priority.ATTACK_HIT, "定时拳击实际播放僵尸攻击组且优先级最高")
	_check_sound_group(resource.attack_sound, CreatureSounds.ZOMBIE_ATTACK, "定时拳击的独立声音期望")
	_voices.tick(0.301)
	tank.state_machine.set_state(&"Charge")
	tank.set_physics_process(true)
	await _frames(1)
	tank.set_physics_process(false)
	_check(hits.size() == 3 and hits[2].amount == 9.0, "冲锋接触在真实物理帧造成一倍伤害")
	_check(voices.size() == 3 and voices[2].group == resource.contact_hit_sound, "冲锋接触同样播放坦克组")
	_voices.tick(0.301)
	resource.contact_hit_sound = null
	tank.state_machine.set_state(&"Attack")
	_check(hits.size() == 4 and hits[3].amount == 9.0, "空接触音效字段不改变接触伤害")
	_check(voices.size() == 4 and voices[3].group == resource.attack_sound, "空接触音效字段回退到攻击组")
	print("TANK_HIT_SOUNDS contact_damage=9 timed_damage=18 contact_group=tank timed_group=zombie_attack charge_group=tank fallback_group=zombie_attack")
	hits.clear()
	voices.clear()

func _check_sound_group(stream: AudioStream, expected: Array, message: String) -> void:
	_check(stream is AudioStreamRandomizer, message + "使用随机资源")
	if not stream is AudioStreamRandomizer:
		return
	var paths: Array[String] = []
	for index in range(stream.streams_count):
		paths.append(stream.get_stream(index).resource_path)
	_check(paths == expected, message + "保持独立期望的完整集合")
	_check(stream.playback_mode == AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS, message + "不连续重复")
	_check(stream.random_pitch > 1.0 and stream.random_pitch <= 1.1 \
		and stream.random_volume_offset_db > 0.0 and stream.random_volume_offset_db <= 2.0, message + "小幅随机音高和音量")

func _voice_events() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	_voices.voice_started.connect(func(source: CreatureBody, group: AudioStream, priority: int) -> void:
		events.append({"source": source, "group": group, "priority": priority}))
	return events

func _case_lifecycle_emerge() -> void:
	var buried := _creature(&"zed_buried", ORIGIN + Vector2(100, 0))
	buried.set_physics_process(false)
	buried.step(0.01)
	_check(buried.current_state_name() == &"Emerge", "进入出土动画")
	buried.sprite.pause()
	buried.step(100.0)
	_check(buried.current_state_name() == &"Emerge" and buried.collision_layer == 0, "计时步进不能提前结束暂停的出土动画")
	buried.sprite.play()
	await _seconds(3.0)
	_check(buried.current_state_name() == &"Idle" and buried.collision_layer == PhysicsLayers.ENEMY, "实际动画完成后恢复身体与待机")
	var emerge := buried.state_machine.get_state(&"Emerge") as CreatureEmergeState
	_check(not buried.sprite.animation_finished.is_connected(emerge._on_animation_finished), "退出出土状态后解绑动画信号")

func _case_lifecycle_tweens() -> void:
	var crow := _creature(&"crow", ORIGIN + Vector2(900, 0))
	crow.set_physics_process(false)
	crow.state_machine.set_state(&"Fly")
	crow.step(2.5)
	_near(crow.modulate.a, 0.5, "乌鸦 Tween 可直接步进到淡出中点", 0.001)
	crow.step(0.51)
	_check(crow.is_queued_for_deletion(), "乌鸦 Tween 完成后回收")
	var puddle := load("res://creature/acid_puddle.tscn").instantiate() as AcidPuddle
	puddle.configure(1.0, 2.0, 1.0, SEED)
	puddle.position = ORIGIN + Vector2(800, 0)
	_host.add_child(puddle)
	puddle.set_physics_process(false)
	puddle.step(0.75)
	_check(not puddle.visible and not puddle.is_active(), "延迟期间酸液不可见且不伤人")
	puddle.step(0.5)
	_near(puddle.modulate.a, 0.5, "酸液 Tween 淡入中点", 0.001)
	puddle.step(1.5)
	_near(puddle.modulate.a, 0.5, "酸液 Tween 淡出中点", 0.001)
	puddle.step(0.26)
	_check(puddle.is_queued_for_deletion(), "酸液 Tween 完成后回收")
	await _frames(2)

func _case_lifecycle_acid_receiver() -> void:
	var puddles: Array[AcidPuddle] = []
	for index in range(2):
		var puddle := load("res://creature/acid_puddle.tscn").instantiate() as AcidPuddle
		puddle.configure(1.0, AcidPuddle.DEATH_SECONDS, 0.0, SEED + index)
		puddle.position = ORIGIN + Vector2(index * 5, 0)
		_host.add_child(puddle)
		puddles.append(puddle)
	await _frames(3)
	var receiver := _player.get_node_or_null("AcidExposure") as AcidExposure
	_check(receiver != null, "body_entered 创建接收方")
	if receiver == null:
		return
	receiver.set_physics_process(false)
	receiver._elapsed = 0.0
	_check(receiver._puddles.size() == 2, "两块区域登记在同一接收方")
	_player.status.health = 100.0
	receiver.tick(0.6)
	_near(_player.status.health, 100.0, "不足一秒不扣血")
	_player.global_position += Vector2(500, 0)
	await _frames(3)
	_check(receiver._puddles.is_empty(), "body_exited 移除两块区域")
	receiver.tick(1.0)
	_near(_player.status.health, 100.0, "离开酸液后停止累积")
	_player.global_position = ORIGIN
	await _frames(3)
	receiver.tick(0.4)
	_near(_player.status.health, 95.0, "返回后接续之前的 0.6 秒，只结算一次")
	puddles[0].queue_free()
	await _frames(3)
	_check(receiver._puddles.size() == 1, "区域释放时取消登记")
	receiver.tick(1.0)
	_near(_player.status.health, 90.0, "余下区域保持每秒 5 点")
	puddles[1].queue_free()
	await _frames(3)
	receiver.tick(2.0)
	_near(_player.status.health, 90.0, "所有区域释放后停止伤害")
	_check(not _player.has_meta(&"acid_exposure") and not _player.has_meta(&"acid_frame"), "玩家不再保存酸液元数据")

func _case_lifecycle_services() -> void:
	var services := Node.new()
	get_tree().root.add_child(services)
	var external_bus := NoiseBus.new()
	services.add_child(external_bus)
	_spawner.noise_bus = external_bus
	var zombie := _spawner.spawn(_res(&"zed_normal"), ORIGIN + Vector2(900, 0))
	zombie.set_physics_process(false)
	_bus.emit_noise(zombie.global_position, 100.0)
	_check(zombie.current_state_name() == &"Idle", "更换依赖后原总线不再通知")
	external_bus.emit_noise(zombie.global_position + Vector2(0, 200), 100.0)
	_check(zombie.current_state_name() == &"Investigate", "生物可使用祖先链以外注入的总线")
	zombie.target = null
	zombie.step(0.01)
	_check(zombie.target == _player, "目标为空时通过注入的刷新器恢复")
	zombie.bind_services(_spawner, _bus)
	_check(not external_bus.noise_emitted.is_connected(zombie._on_noise) and _bus.noise_emitted.is_connected(zombie._on_noise), "入树后重绑只替换总线订阅")
	services.queue_free()
	await _frames(2)

func _case_lifecycle_reactions() -> void:
	var matrix := [
		[&"zed_normal", &"Investigate", &"Investigate", &"Chase"],
		[&"zed_shooter", &"Investigate", &"Investigate", &"Chase"],
		[&"zed_tank", &"Idle", &"Idle", &"Chase"],
		[&"zed_screamer", &"Idle", &"Idle", &"Scream"],
		[&"wolf", &"Investigate", &"Idle", &"Chase"],
		[&"deer", &"Flee", &"Idle", &"Flee"],
	]
	for row in matrix:
		var creature := _creature(row[0], ORIGIN + Vector2(900, 0))
		creature.set_physics_process(false)
		var at := creature.global_position
		var noise := at + Vector2(100, 0)
		_bus.emit_noise(noise, 300.0)
		_check(creature.current_state_name() == row[1], "%s 待机噪声反应为 %s" % [row[0], row[1]])
		if row[1] == &"Investigate":
			var investigate := creature.state_machine.get_state(&"Investigate") as CreatureInvestigateState
			var expected_speed := creature.chase_speed if row[0] == &"wolf" else creature.alert_speed
			_near(investigate.speed, expected_speed, "%s 循声使用家族速度" % row[0])
			_near(investigate.seconds, creature.resource.alert_seconds, "%s 循声持续时间" % row[0])
			if row[0] == &"wolf":
				_check(creature.chase_speed != creature.alert_speed, "狼夹具区分追击速度与普通循声速度")
		if row[0] == &"zed_screamer":
			creature.step(0.01)
			_check(creature.global_position == at and creature.facing.dot(Vector2.RIGHT) > 0.0, "尖叫者只朝噪声转向，不移动")
		creature.state_machine.set_state(&"Idle", true)
		var health := creature.status.health
		creature.take_damage(DamageInfo.new(1.0, DamageInfo.Source.MELEE, _player))
		_near(creature.status.health, health - 1.0, "%s 实际受击" % row[0])
		_check(creature.current_state_name() == row[2], "%s 受击反应为 %s" % [row[0], row[2]])
		creature.state_machine.set_state(&"Idle", true)
		creature.target_visible = true
		creature.state_machine.on_think()
		_check(creature.current_state_name() == row[3], "%s 看见目标时转为 %s" % [row[0], row[3]])
		creature.queue_free()
	var zombie := _creature(&"zed_normal", ORIGIN + Vector2(900, 0))
	zombie.set_physics_process(false)
	for state_name in [&"Chase", &"Investigate", &"Attack"]:
		zombie.state_machine.transition_to(state_name, {"direction": Vector2.UP, "speed": 85.0, "seconds": 2.0}, true)
		var investigate := zombie.state_machine.get_state(&"Investigate") as CreatureInvestigateState
		var direction := investigate.direction
		_bus.emit_noise(zombie.global_position + Vector2(100, 0), 300.0)
		_check(zombie.current_state_name() == state_name and investigate.direction == direction, "%s 不响应新噪声，也不改写循声方向" % state_name)

func _case_lifecycle_recycle() -> void:
	var collision_free := _res(&"zed_normal").duplicate() as CreatureResource
	collision_free.collides_at_spawn = false
	var regular := _spawner.spawn(collision_free, ORIGIN + Vector2(1600, 0))
	var persistent := _spawner.spawn(collision_free, ORIGIN + Vector2(2100, 0), true)
	var crow := _spawner.spawn(_res(&"crow"), ORIGIN + Vector2(1600, 0), true)
	for creature in [regular, persistent, crow]:
		creature.set_physics_process(false)
	_near(crow.resource.recycle_distance, 1500.0, "乌鸦资源持有专用回收距离")
	_spawner.run_check()
	_check(not regular.is_queued_for_deletion(), "不检查落点碰撞的普通生物仍使用默认回收距离")
	_check(not persistent.is_queued_for_deletion(), "不检查落点碰撞不影响持久生物约束")
	_check(crow.is_queued_for_deletion(), "乌鸦仍在专用距离外回收")
	regular.global_position = ORIGIN + Vector2(2100, 0)
	_spawner.run_check()
	_check(regular.is_queued_for_deletion(), "普通非持久生物在默认距离外回收")

func _case_lifecycle_invalid_emerge() -> void:
	for defect in ["missing", "looping", "pingpong", "zero_fps", "empty"]:
		var buried := _creature(&"zed_buried", ORIGIN + Vector2(100, 0))
		buried.set_physics_process(false)
		var frames := buried.sprite.sprite_frames.duplicate() as SpriteFrames
		var hidden := buried.state_machine.get_state(&"Hidden") as CreatureHiddenState
		var anim := "jump" + hidden.variant
		match defect:
			"missing": frames.remove_animation(anim)
			"looping": frames.set_animation_loop_mode(anim, SpriteFrames.LOOP_LINEAR)
			"pingpong": frames.set_animation_loop_mode(anim, SpriteFrames.LOOP_PINGPONG)
			"zero_fps": frames.set_animation_speed(anim, 0.0)
			"empty": frames.clear(anim)
		buried.sprite.sprite_frames = frames
		buried.step(0.01)
		_check(buried.current_state_name() == &"Emerge", "%s 先进入出土状态" % defect)
		await _frames(1)
		_check(buried.current_state_name() == &"Idle" and buried.collision_layer == PhysicsLayers.ENEMY, "%s 动画配置退化后恢复行动与碰撞" % defect)
		buried.queue_free()

func _case_lifecycle_death_sound() -> void:
	var resource := _res(&"deer").duplicate() as CreatureResource
	resource.death_sound = load("res://asset/media/environment/crow_1.ogg") as AudioStream
	var creature := _creature(&"deer", ORIGIN + Vector2(900, 0), SEED, resource)
	creature.set_physics_process(false)
	var at := creature.global_position
	creature.kill()
	var voice: AudioStreamPlayer2D
	for child in _voices.get_children():
		if child is AudioStreamPlayer2D and child != _voices.crowd_player and child.playing:
			voice = child
	_check(voice != null and voice.global_position == at, "死亡声音由所属世界的固定池承接")
	if voice == null:
		return
	var imported := resource.death_sound as AudioStreamOggVorbis
	_check(imported.loop and voice.stream != imported and not (voice.stream as AudioStreamOggVorbis).loop, "死亡声音关闭自身循环，保留导入资源的配置")
	var seconds := voice.stream.get_length()
	await _frames(2)
	_check(not is_instance_valid(creature) and is_instance_valid(voice) and voice.playing, "生物释放后死亡声音继续播放")
	_voices.tick(seconds + 0.2)
	_check(is_instance_valid(voice) and not voice.playing and _voices.active_voice_count() == 0, "声音完成后固定池声道停止并可复用")

func _voice_zombies(count: int) -> Array[CreatureBody]:
	var creatures: Array[CreatureBody] = []
	for index in range(count):
		var creature := _creature(&"zed_normal", ORIGIN + Vector2(100 + index * 20, 0), SEED + index)
		creature.set_physics_process(false)
		creatures.append(creature)
	return creatures

func _case_lifecycle_voices_same_frame() -> void:
	var creatures := _voice_zombies(10)
	var spotted := [0]
	_voices.voice_started.connect(func(_source: CreatureBody, group: AudioStream, _priority: int) -> void:
		if group == _res(&"zed_normal").spotted_sound:
			spotted[0] += 1)
	for creature in creatures:
		creature._think()
	_check(creatures.all(func(creature: CreatureBody) -> bool: return creature.is_engaged), "十只僵尸同帧实际感知并接敌")
	_check(spotted[0] == 1 and _voices.active_voice_count() == 1, "同帧十次发现恰好启动一条发现语音")
	_check(_voices.engaged_count == 10 and _voices.tier == 2, "同帧更新到第 3 档")
	_voices.tick(0.149)
	_check(not _voices.play(creatures[0], creatures[0].resource.spotted_sound), "第 1 档开始的冷却在 149 ms 仍有效")
	_voices.tick(0.002)
	_check(_voices.play(creatures[0], creatures[0].resource.spotted_sound), "步进至冷却后可再次发现发声")
	_check(not _voices.play(creatures[0], creatures[0].resource.spotted_sound), "第 3 档新播放执行 300 ms 同组冷却")
	_voices.tick(0.299)
	_check(not _voices.play(creatures[0], creatures[0].resource.spotted_sound), "第 3 档 299 ms 仍拒绝同组请求")
	_voices.tick(0.002)
	_check(_voices.play(creatures[0], creatures[0].resource.spotted_sound), "第 3 档 301 ms 后解除同组冷却")

func _case_lifecycle_voices_caps() -> void:
	var creatures := _voice_zombies(6)
	for index in range(5):
		creatures[index].state_machine.set_state(&"Chase")
	var groups: Array[AudioStream] = [creatures[0].resource.spotted_sound, creatures[0].resource.attack_sound,
		_res(&"wolf").spotted_sound, _res(&"wolf").attack_sound, _res(&"crow").takeoff_sound, _res(&"zed_tank").contact_hit_sound]
	for group in groups:
		_voices.play(creatures[0], group)
		_check(_voices.active_voice_count() <= 3, "第 2 档每次请求后不超过三声道")
	_check(_voices.tier == 1 and _voices.active_voice_count() == 3, "第 2 档实际占满三声道")
	creatures[5].state_machine.set_state(&"Chase")
	_check(_voices.tier == 2 and _voices.active_voice_count() == 2, "进入第 3 档立即裁剪现有声道到两条")
	for turn in range(8):
		_voices.tick(0.301)
		for group in groups:
			_voices.play(creatures[0], group)
			_check(_voices.active_voice_count() <= 2, "第 3 档连续请求仍不超过两声道")
	var playing := 0
	for child in _voices.get_children():
		if child is AudioStreamPlayer2D and child != _voices.crowd_player and child.playing:
			playing += 1
	_check(playing == 2, "实际单体播放器也只播放两条")

func _case_lifecycle_voices_attack() -> void:
	var creatures := _voice_zombies(6)
	for creature in creatures:
		creature.state_machine.set_state(&"Chase")
	var near := creatures[0]
	var middle := creatures[1]
	var far := creatures[2]
	near.global_position = ORIGIN + Vector2(10, 0)
	middle.global_position = ORIGIN + Vector2(300, 0)
	far.global_position = ORIGIN + Vector2(700, 0)
	_check(_voices.play(far, far.resource.spotted_sound, CreatureVoices.Priority.SPOTTED), "远处发现声音占声道")
	_check(_voices.play(middle, _res(&"wolf").spotted_sound, CreatureVoices.Priority.SPOTTED), "中距声音占另一声道")
	var stolen: Array[CreatureBody] = []
	_voices.voice_stolen.connect(func(previous: CreatureBody, _replacement: CreatureBody) -> void: stolen.append(previous))
	_check(near.hit_target(1.0) != null, "实际攻击命中玩家")
	_check(stolen == [far], "攻击命中抢占最远低优先声道")
	_check(_voices.voice_sources().has(near) and _voices.voice_sources().has(middle) \
		and not _voices.voice_sources().has(far), "保留攻击与较近的单体声音")
	_voices.tick(0.301)
	_check(not _voices.play(far, far.resource.spotted_sound, CreatureVoices.Priority.SPOTTED), "远处发现不能抢占攻击或更近声音")
	_check(_voices.active_voice_count() == 2 and _voices.voice_sources().has(near), "攻击后仍遵守两声道上限")

func _case_lifecycle_voices_reject_lower_priority() -> void:
	var creatures := _voice_zombies(6)
	for creature in creatures:
		creature.state_machine.set_state(&"Chase")
	var first := creatures[1]
	var second := creatures[2]
	var incoming := creatures[0]
	first.global_position = ORIGIN + Vector2(300, 0)
	second.global_position = ORIGIN + Vector2(700, 0)
	incoming.global_position = ORIGIN + Vector2(10, 0)
	_check(_voices.play(first, first.resource.attack_sound, CreatureVoices.Priority.ATTACK_HIT), "攻击命中声占第一条声道")
	_check(_voices.play(second, _res(&"wolf").attack_sound, CreatureVoices.Priority.ATTACK_HIT), "攻击命中声占第二条声道")
	_check(_voices.tier == 2 and _voices.active_voice_count() == 2 and _voices.voice_cap() == 2, "第 3 档可用声道全部由最高优先级占满")
	var sources := _voices.voice_sources()
	var stolen := [0]
	var started := [0]
	_voices.voice_stolen.connect(func(_previous: CreatureBody, _replacement: CreatureBody) -> void: stolen[0] += 1)
	_voices.voice_started.connect(func(_source: CreatureBody, _group: AudioStream, _priority: int) -> void: started[0] += 1)
	var accepted := _voices.play(incoming, incoming.resource.spotted_sound, CreatureVoices.Priority.SPOTTED)
	_check(not accepted, "更近的发现声仍不能抢占任何攻击命中声")
	_check(stolen[0] == 0 and started[0] == 0, "拒绝时不发抢占或播放信号")
	_check(_voices.active_voice_count() == 2 and _voices.voice_sources() == sources, "两条原攻击声道保持不变")
	print("VOICE_PRIORITY_REJECT accepted=%s stolen=%d started=%d active=%d unchanged=%s" % [accepted, stolen[0], started[0], _voices.active_voice_count(), _voices.voice_sources() == sources])

func _case_lifecycle_voices_crowd() -> void:
	var creatures := _voice_zombies(6)
	for index in range(5):
		creatures[index].state_machine.set_state(&"Chase")
	_check(not _voices.crowd_player.playing and _voices.crowd_player.volume_db == -60.0, "第 2 档群体层静默")
	creatures[5].state_machine.set_state(&"Chase")
	_check(_voices.crowd_player.playing and _voices.crowd_player.stream is AudioStreamPolyphonic, "第 3 档启动真实复音流")
	_check(_voices.crowd_player.volume_db == -60.0, "入档先保持静默，等待可步进 Tween")
	var clips: Array[AudioStream] = []
	_voices.crowd_clip_started.connect(func(clip: AudioStream, pitch: float) -> void:
		clips.append(clip)
		_check(pitch >= 0.94 and pitch <= 1.06 and not (clip as AudioStreamOggVorbis).loop, "群体片段随机音高且不循环"))
	_voices.tick(0.25)
	_near(_voices.crowd_player.volume_db, -33.0, "入第 3 档半程淡入", 0.01)
	_near(_voices.crowd_player.global_position.x, ORIGIN.x + 150.0, "群体层位于接敌僵尸中心", 0.01)
	_voices.tick(0.251)
	_near(_voices.crowd_player.volume_db, -6.0, "第 3 档完成淡入", 0.01)
	_check(clips.size() == 1, "Timer 到期实际调用复音 play_stream 一次")
	_check(_voices.crowd_timer.wait_time == 0.5, "六只时群体片段间隔为半秒")
	var extra := _voice_zombies(4)
	for creature in extra:
		creature.state_machine.set_state(&"Chase")
	_voices.tick(0.36)
	_check(clips.size() == 2 and _voices.crowd_timer.wait_time < 0.5, "十只时 Timer 间隔缩短并启动下一片段")
	for creature in extra:
		creature.state_machine.set_state(&"Idle")
	creatures[5].state_machine.set_state(&"Idle")
	_voices.tick(0.25)
	_near(_voices.crowd_player.volume_db, -33.0, "离第 3 档半程淡出", 0.01)
	_voices.tick(0.251)
	_near(_voices.crowd_player.volume_db, -60.0, "离第 3 档完成淡出", 0.01)
	_check(not _voices.crowd_player.playing and _voices.crowd_timer.is_stopped() and clips.size() == 2, "淡出后停止群体播放器且不再产生片段")

func _case_lifecycle_voices_lifecycle() -> void:
	var creatures := _voice_zombies(6)
	for creature in creatures:
		creature.state_machine.set_state(&"Chase")
	_check(_voices.engaged_count == 6, "状态进入通过信号登记接敌")
	creatures[0].global_position = ORIGIN + Vector2(1001, 0)
	_voices.tick(0.01)
	_check(_voices.engaged_count == 5 and _voices.tier == 1, "仍追击但超过 1000 px 不计分档")
	_check(not _voices.play(creatures[0], creatures[0].resource.spotted_sound), "超过听觉半径拒绝单体声音")
	creatures[0].global_position = ORIGIN + Vector2(1000, 0)
	_voices.tick(0.01)
	_check(_voices.engaged_count == 6, "听觉边界本身计入分档")
	creatures[0].state_machine.set_state(&"Idle")
	_check(_voices.engaged_count == 5, "丢失目标退出通过信号立即减计数")
	creatures[1].remove_quietly()
	_check(_voices.engaged_count == 4, "静默回收立即退出接敌计数")
	creatures[2].kill()
	_check(_voices.engaged_count == 3, "死亡立即退出接敌计数")
	_host.remove_child(creatures[3])
	_check(_voices.engaged_count == 2, "离树解绑接敌订阅")
	_host.add_child(creatures[3])
	_check(_voices.engaged_count == 3, "重入恢重建有接敌状态")
	var wolf := _creature(&"wolf", ORIGIN + Vector2(200, 0))
	wolf.set_physics_process(false)
	wolf.state_machine.set_state(&"Chase")
	_check(_voices.engaged_count == 3, "狼接敌不增加僵尸数")
	_voices.set_listener(null)
	_check(_voices.engaged_count == 0 and not _voices.play(wolf, wolf.resource.spotted_sound), "玩家解绑后没有分档计数或新语音")

func _case_lifecycle_voices_worlds() -> void:
	var second := Node2D.new()
	_host.add_child(second)
	var player := Node2D.new()
	player.position = ORIGIN
	second.add_child(player)
	var spawner := CreatureSpawner.new()
	second.add_child(spawner)
	spawner.set_physics_process(false)
	spawner.bind(second, player, Rect2(), SEED)
	spawner.voices.set_physics_process(false)
	var first := _spawner.spawn(_res(&"zed_normal"), ORIGIN + Vector2(100, 0), false)
	var other := spawner.spawn(_res(&"zed_normal"), ORIGIN + Vector2(100, 0), false)
	first.set_physics_process(false)
	other.set_physics_process(false)
	first._think()
	other._think()
	_check(_voices != spawner.voices and _voices.active_voice_count() == 1 \
		and spawner.voices.active_voice_count() == 1, "不同 World 互不抑制同组同帧声音")
	_check(_voices.engaged_count == 1 and spawner.voices.engaged_count == 1, "刷新器注入各自语音服务")
	first.bind_services(spawner, null, spawner.voices)
	_check(_voices.engaged_count == 0 and spawner.voices.engaged_count == 2, "重绑服务迁移接敌订阅")
	first.state_machine.set_state(&"Idle")
	_check(spawner.voices.engaged_count == 1, "重绑后退出只通知新服务")

func _case_lifecycle_voices_profile() -> void:
	var profile := _voices.profile
	_check(profile.has_valid_crowd_timing(), "默认语音配置的群体计时有效")
	_check(Array(profile.tier_thresholds) == [1, 3, 6] and Array(profile.voice_caps) == [12, 3, 2], "默认分档与并发上限")
	for entry in [[0, 0], [1, 0], [2, 0], [3, 1], [5, 1], [6, 2], [10, 2]]:
		_check(profile.tier_for(entry[0]) == entry[1], "默认分档边界 %d" % entry[0])
	_near(profile.group_cooldowns[0], 0.15, "第 1 档冷却", 0.00001)
	_near(profile.group_cooldowns[1], 0.3, "第 2 档冷却", 0.00001)
	_near(profile.group_cooldowns[2], 0.3, "第 3 档冷却", 0.00001)
	_check(profile.interval_for(10) < profile.interval_for(6), "群体间隔随数量缩短")
	_near(profile.interval_for(150), 0.16, "大量僵尸时群体间隔保持下限", 0.00001)
	var bus := AudioServer.get_bus_index(&"Creatures")
	_check(bus >= 0, "默认总线布局实际注册 Creatures")
	if bus >= 0:
		_check(AudioServer.get_bus_effect_count(bus) == 1 \
			and AudioServer.get_bus_effect(bus, 0) is AudioEffectHardLimiter, "Creatures 总线挂硬限幅器")
	var players := 0
	for child in _voices.get_children():
		if child is AudioStreamPlayer2D:
			players += 1
			_check(child.bus == &"Creatures" and child.max_distance == 1000.0 and child.max_polyphony == 1, "固定池与群体层的总线、距离和单声道配置")
	_check(players == 13, "固定十二条单体声道和一条群体播放器")

func _case_lifecycle_voices_invalid_interval() -> void:
	var creatures := _voice_zombies(6)
	for creature in creatures:
		creature.state_machine.set_state(&"Chase")
	var profile := _voices.profile.duplicate() as CreatureVoiceProfile
	profile.crowd_groups = []
	profile.crowd_interval = Vector2(0.01, 0.5)
	_check(profile.has_valid_crowd_timing(), "配置恰好为正下限时不受 Vector2 浮点精度影响")
	profile.crowd_interval = Vector2.ZERO
	var comparison := CreatureVoices.new()
	comparison.profile = profile
	_host.add_child(comparison)
	comparison.set_physics_process(false)
	comparison.bind(_player, SEED)
	for creature in creatures:
		comparison.register(creature)
	var timeouts := [0]
	comparison.crowd_timer.timeout.connect(func() -> void: timeouts[0] += 1)
	for interval in [Vector2.ZERO, Vector2(-1, -0.5), Vector2(0, 0.5), Vector2(0.001, 0.001), Vector2(0.5, 0.16), Vector2(INF, INF), Vector2(NAN, NAN)]:
		profile.crowd_interval = interval
		_check(not profile.has_valid_crowd_timing(), "识别非法群体间隔 %s" % interval)
		var actual := profile.interval_for(150)
		_check(is_finite(actual) and actual >= 0.01, "非法配置仍返回有限且至少 0.01 秒的间隔：%s" % actual)
		if not is_finite(actual) or actual < 0.01:
			return
		var before: int = timeouts[0]
		comparison.tick(actual * 3.1)
		_check(timeouts[0] > before and comparison.crowd_timer.wait_time >= 0.01, "非法配置的大步进可结束并继续调度")
	for step in [-1.0, INF, NAN]:
		profile.crowd_interval = Vector2(0.16, 0.5)
		profile.crowd_density_step = step
		_check(not profile.has_valid_crowd_timing(), "识别非法群体密度步长 %s" % step)
		var actual := profile.interval_for(150)
		_check(is_finite(actual) and actual >= 0.01, "非法密度步长仍返回有限正间隔")
	print("CROWD_INTERVAL_VALIDATION invalid_intervals=7 invalid_density_steps=3 min_seconds=0.01 timeouts=%d" % timeouts[0])

func _case_lifecycle_voices_steps() -> void:
	var creatures := _voice_zombies(6)
	_voices.bind(_player, SEED)
	for creature in creatures:
		creature.state_machine.set_state(&"Chase")
	var comparison := CreatureVoices.new()
	_host.add_child(comparison)
	comparison.set_physics_process(false)
	comparison.bind(_player, SEED)
	for creature in creatures:
		comparison.register(creature)
	var large: Array[float] = []
	var small: Array[float] = []
	_voices.crowd_clip_started.connect(func(_clip: AudioStream, pitch: float) -> void: large.append(pitch))
	comparison.crowd_clip_started.connect(func(_clip: AudioStream, pitch: float) -> void: small.append(pitch))
	_voices.tick(3.01)
	for frame in range(30):
		comparison.tick(0.1)
	comparison.tick(0.01)
	_check(large.size() == 6 and small == large, "同种子的大步进与小步进产生相同六个群体片段和音高")
	_near(_voices.crowd_player.volume_db, comparison.crowd_player.volume_db, "群体淡入不依赖步长", 0.0001)

func _case_lifecycle_voices_reentry() -> void:
	var creatures := _voice_zombies(6)
	for creature in creatures:
		creature.state_machine.set_state(&"Chase")
	_voices.tick(0.501)
	_check(_voices.crowd_player.playing, "离树前群体声层已播放")
	var playback := _voices.crowd_player.get_stream_playback() as AudioStreamPlaybackPolyphonic
	var clip_ids: Array[int] = []
	for slot in _voices._crowd_slots:
		clip_ids.append(slot.id)
	_check(not clip_ids.is_empty(), "离树前已分配实际群体片段")
	get_tree().root.remove_child(_host)
	_check(_voices.engaged_count == 0 and not _voices.crowd_player.playing, "离树停止群体层并清空活动计数")
	_check(not playback.is_playing(), "离树直接停止复音播放实例")
	for id in clip_ids:
		_check(not playback.is_stream_playing(id), "离树释放每个已分配的群体片段")
	_check(_voices._crowd_playback == null and _voices._crowd_slots.is_empty(), "离树清空服务播放引用")
	playback = null
	get_tree().root.add_child(_host)
	await _frames(2)
	_voices.tick(0.501)
	_check(_voices.engaged_count == 6 and _voices.crowd_player.playing, "世界重入恢复六只接敌与群体层")
	_near(_voices.crowd_player.volume_db, -6.0, "重入后群体层重新淡入", 0.01)

func _case_voices_pending_exit() -> void:
	var creatures := _voice_zombies(6)
	for creature in creatures:
		creature.state_machine.set_state(&"Chase")
	_voices.tick(0.501)
	var playback := _voices.crowd_player.get_stream_playback() as AudioStreamPlaybackPolyphonic
	_check(not playback.is_playing() and _voices.crowd_player.playing, "同帧群体播放器尚未执行引擎的物理启动")
	var extra_id := playback.play_stream(_voices._crowd_clips[0], 0.0, -14.0, 1.0, AudioServer.PLAYBACK_TYPE_STREAM)
	_check(extra_id != AudioStreamPlaybackPolyphonic.INVALID_ID, "退出夹具分配第二条并发片段")
	_voices._crowd_slots.append({"id": extra_id, "remaining": 10.0})
	var ids: Array[int] = []
	for slot in _voices._crowd_slots:
		ids.append(slot.id)
	_check(ids.size() == 2, "尚未启动的复音实例已持有两条并发片段")
	var individual: Array[AudioStreamPlayer2D] = []
	for child in _voices.get_children():
		if child is AudioStreamPlayer2D and child != _voices.crowd_player:
			individual.append(child)
	_check(_voices.play(creatures[0], creatures[0].resource.attack_sound, CreatureVoices.Priority.ATTACK_HIT), "退出前启动一条单体攻击语音")
	_check(_voices.active_voice_count() > 0, "退出前单体语音池也占有声道")
	_host.remove_child(_voices)
	for id in ids:
		_check(not playback.is_stream_playing(id), "服务退出立即释放尚未混音的群体片段")
	for player in individual:
		_check(not player.playing and player.stream == null, "服务退出停止单体播放器并解除音频资源引用")
	_check(_voices.active_voice_count() == 0 and _voices._crowd_playback == null, "退出后无活动声道或服务播放引用")
	print("VOICE_EXIT pending_clips=%d released=true individual_players=%d stopped=true" % [ids.size(), individual.size()])
	playback = null
	_host.add_child(_voices)
	await _frames(2)
	_voices.tick(0.501)
	_check(_voices.crowd_player.playing and not _voices._crowd_slots.is_empty(), "服务单独重入后重新分配群体片段")
	_voices.tick(0.301)
	_check(_voices.play(creatures[0], creatures[0].resource.attack_sound, CreatureVoices.Priority.ATTACK_HIT), "重入后单体语音仍可播放")
