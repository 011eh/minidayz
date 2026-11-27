extends Node

const Support = preload("res://dev_res/verify/verify_support.gd")

class DamageableMeleeArea extends Area2D:
	var hits := 0

	func take_damage(_info: DamageInfo) -> void:
		hits += 1

const PLAYER_SCENE := "res://character/player/player.tscn"
const DUMMY_SCENE := "res://combat/dummy.tscn"
const HUD_SCENE := "res://gui/combat/weapon_hud.tscn"
const SEED := 4404
const AUTO := RangedWeaponResource.FireMode.AUTOMATIC
const SEMI := RangedWeaponResource.FireMode.SEMI_AUTOMATIC
const SHOTGUN := RangedWeaponResource.FireMode.SHOTGUN
const BOW := RangedWeaponResource.FireMode.BOW
const PROJECT_ARMY_HELMET := 119
const PROJECT_GORKA_HELMET := 127
const PROJECT_TSHIRT := 111
const PROJECT_JEANS := 114
const PROJECT_ASSAULT_VEST := 137
const PROJECT_KEVLAR_VEST := 140
const PROJECT_SLEDGEHAMMER := 160
const PROJECT_AK_74 := 167
const PROJECT_AUG := 170
const PROJECT_CROSSBOW := 166
const PROJECT_VSS := 189

const EXPECTED_MELEE := {
	151: [50.0, 25.0, 25.0, 0.5], 152: [35.0, 25.0, 15.0, 1.0], 153: [25.0, 25.0, 15.0, 0.2],
	154: [60.0, 25.0, 25.0, 0.2], 155: [33.0, 40.0, 35.0, 0.2], 156: [44.0, 15.0, 35.0, 0.5],
	157: [30.0, 25.0, 15.0, 0.2], 158: [44.0, 15.0, 35.0, 0.5], 159: [25.0, 15.0, 35.0, 0.5],
	160: [40.0, 15.0, 35.0, 0.5], 161: [75.0, 35.0, 25.0, 0.5],
	162: [19.0, 10.0, 5.0, 0.0], 163: [21.0, 20.0, 5.0, 0.0], 164: [20.0, 15.0, 5.0, 0.0],
}
const EXPECTED_RANGED := {
	165: [BOW, 1, 0.0, 0.0, 6.0, 25.0, 20.0, 2.0, 3.0, 1.0, 1, 2.0, -1.0, 0.0],
	166: [BOW, 1, 0.0, 0.0, 3.0, 25.0, 20.0, 2.0, 3.0, 0.8, 1, 2.0, -1.0, 0.0],
	167: [AUTO, 1, 0.1, 350.0, 5.0, 25.0, 4.0, 1.5, 2.0, 0.3, 30, 2.5, 25.0, 0.0],
	168: [AUTO, 1, 0.13, 400.0, 5.0, 25.0, 5.0, 1.5, 2.0, 0.3, 30, 2.5, 35.0, 0.0],
	169: [AUTO, 1, 0.08, 350.0, 6.0, 25.0, 4.0, 2.0, 1.5, 0.3, 30, 2.5, 25.0, 0.0],
	170: [AUTO, 1, 0.09, 350.0, 3.0, 25.0, 3.0, 1.75, 2.5, 0.4, 30, 3.0, 24.0, 5.0],
	171: [AUTO, 1, 0.11, 350.0, 6.0, 20.0, 4.0, 2.0, 1.0, 0.3, 40, 3.5, 16.0, 0.0],
	172: [SHOTGUN, 5, 0.0, 400.0, 13.0, 30.0, 20.0, 1.0, 2.0, 1.0, 2, 3.0, 20.0, 0.0],
	173: [AUTO, 1, 0.11, 350.0, 3.0, 25.0, 3.0, 1.5, 2.0, 0.3, 20, 2.5, 30.0, 0.0],
	174: [AUTO, 1, 0.1, 350.0, 5.0, 25.0, 3.5, 1.75, 2.5, 0.4, 30, 3.0, 40.0, 0.0],
	175: [AUTO, 1, 0.12, 350.0, 3.0, 25.0, 3.0, 1.5, 2.0, 0.4, 30, 3.0, 24.0, 0.0],
	176: [AUTO, 1, 0.1, 350.0, 4.0, 25.0, 3.0, 1.5, 2.0, 0.4, 30, 2.5, 24.0, 0.0],
	177: [AUTO, 1, 0.12, 350.0, 6.0, 25.0, 6.0, 2.0, 2.0, 0.5, 20, 3.0, 70.0, 5.0],
	178: [SEMI, 1, -1.0, 450.0, 3.0, 25.0, 20.0, 1.0, 5.0, 0.8, 5, 4.0, 90.0, 0.0],
	179: [AUTO, 1, 0.07, 350.0, 6.0, 20.0, 4.0, 2.0, 1.0, 0.3, 30, 2.0, 18.0, 0.0],
	180: [SHOTGUN, 5, 0.65, 400.0, 15.0, 30.0, 20.0, 1.0, 2.0, 0.5, 6, 3.0, 20.0, 0.0],
	181: [SEMI, 1, 0.0, 350.0, 5.0, 25.0, 10.0, 2.0, 3.0, 0.4, 7, 3.0, 40.0, 0.0],
	182: [AUTO, 1, 0.1, 350.0, 5.0, 25.0, 6.0, 2.0, 2.0, 0.3, 40, 3.0, 35.0, 0.0],
	183: [AUTO, 5, 0.3, 400.0, 17.0, 30.0, 38.0, 1.0, 2.0, 0.5, 8, 3.0, 20.0, 0.0],
	184: [SEMI, 1, 0.0, 400.0, 4.0, 25.0, 10.0, 1.5, 4.0, 0.5, 10, 3.0, 45.0, 0.0],
	185: [SEMI, 1, 0.0, 100.0, 4.0, 25.0, 8.0, 2.0, 3.0, 0.4, 30, 2.5, 20.0, 0.0],
	186: [SEMI, 1, -1.0, 450.0, 3.0, 25.0, 9.0, 1.5, 5.0, 0.6, 10, 3.0, 85.0, 0.0],
	187: [SEMI, 1, -1.0, 450.0, 3.0, 25.0, 13.0, 1.0, 5.0, 0.8, 10, 3.0, 80.0, 0.0],
	188: [AUTO, 1, 0.09, 350.0, 7.0, 20.0, 3.0, 2.0, 1.0, 0.3, 30, 2.0, 18.0, 0.0],
	189: [AUTO, 1, 0.1, 0.0, 2.0, 25.0, 4.0, 1.5, 2.0, 0.4, 20, 3.0, 50.0, 0.0],
	190: [SEMI, 1, 0.0, 0.0, 4.0, 20.0, 9.0, 4.0, 3.0, 1.0, 10, 2.0, 15.0, 0.0],
	191: [SEMI, 1, 0.0, 300.0, 6.0, 20.0, 10.0, 4.0, 2.0, 1.0, 7, 2.0, 25.0, 0.0],
	192: [SEMI, 1, 0.0, 300.0, 7.0, 20.0, 9.0, 4.0, 2.0, 1.0, 15, 2.0, 20.0, 0.0],
	193: [SEMI, 1, 0.0, 300.0, 5.0, 20.0, 10.0, 4.0, 2.0, 1.0, 18, 2.0, 19.0, 0.0],
	194: [AUTO, 1, 0.08, 350.0, 10.0, 20.0, 5.0, 2.5, 1.0, 0.4, 30, 2.0, 20.0, 0.0],
	195: [SEMI, 1, 0.0, 350.0, 6.0, 25.0, 15.0, 2.0, 3.0, 1.0, 6, 3.0, 45.0, 0.0],
	196: [SEMI, 1, 0.0, 0.0, 9.0, 20.0, 8.0, 4.0, 2.0, 1.0, 8, 2.0, 23.0, 0.0],
	197: [SEMI, 1, 0.0, 300.0, 8.0, 20.0, 10.0, 4.0, 2.0, 0.5, 8, 2.0, 23.0, 0.0],
	198: [SEMI, 1, 0.0, 300.0, 5.0, 20.0, 10.0, 4.0, 2.0, 1.0, 12, 2.0, 25.0, 0.0],
	199: [SHOTGUN, 5, 0.0, 400.0, 13.0, 30.0, 20.0, 3.0, 2.0, 1.0, 2, 3.0, 20.0, 0.0],
	200: [SEMI, 1, -1.0, 400.0, 11.0, 25.0, 17.0, 3.0, 2.0, 1.0, 7, 3.0, 40.0, 0.0],
	201: [SEMI, 1, -1.0, 400.0, 12.0, 25.0, 25.0, 3.0, 1.0, 1.0, 5, 3.0, 90.0, 0.0],
}
const PLAYER_ORIGIN := Vector2(400, 300)

var _log: Support.EngineLog
var _cases: Array[Dictionary] = []
var _case_count := 0
var _failed := 0
var _case_failed := false
var _case_name := ""
var _host: Node2D
var _bus: NoiseBus
var _player: Player
var _inventory: PlayerInventory
var _firer: RangedFirer
var _melee: MeleeAttacker
var _created: Array[Item] = []

func run(args: Dictionary, engine_log: Support.EngineLog) -> Dictionary:
	_log = engine_log
	_register_cases()
	var saved_difficulty := GameConfig.difficulty
	var selected := 0
	for entry in _cases:
		if args.has("--case") and not args["--case"] in entry.name:
			continue
		selected += 1
		_case_count += 1
		_case_name = entry.name
		_case_failed = false
		_created.clear()
		GameConfig.difficulty = GameConfig.Difficulty.REGULAR
		_setup_fixture()
		await _frames(2)
		await entry.callback.call()
		_host.queue_free()
		await _frames(2)
		ItemTestWorld.clear_created(_created)
		_take_engine_errors()
		if _case_failed:
			_failed += 1
		print("CASE=%s RESULT=%s" % [_case_name, "FAIL" if _case_failed else "PASS"])
	GameConfig.difficulty = saved_difficulty
	if selected == 0:
		_failed += 1
		print("FAIL 没有匹配的战斗用例")
	return {"cases": _case_count, "failed": _failed}

func _register_cases() -> void:
	for project_item_id in EXPECTED_MELEE:
		_add_case("combat/data_melee_%d" % project_item_id, _case_melee_data.bind(project_item_id))
	for project_item_id in EXPECTED_RANGED:
		_add_case("combat/data_ranged_%d" % project_item_id, _case_ranged_data.bind(project_item_id))
	for project_item_id in EXPECTED_MELEE:
		_add_case("combat/melee_damage_%d" % project_item_id, _case_melee_damage.bind(project_item_id))
	_add_case("combat/melee_damage_fists", _case_melee_damage.bind(-1))
	_add_case("combat/melee_broken_weapon_deals_15", _case_melee_broken)
	_add_case("combat/melee_physical_hit_one_target_per_swing", _case_melee_physical)
	_add_case("combat/melee_obstacle_wears_weapon", _case_melee_obstacle)
	_add_case("combat/melee_cooldown_and_state_machine", _case_melee_cooldown)
	for project_item_id in EXPECTED_RANGED:
		if EXPECTED_RANGED[project_item_id][0] != BOW:
			_add_case("combat/ranged_damage_%d" % project_item_id, _case_ranged_damage.bind(project_item_id))
	_add_case("combat/headshot_rate_precise_tiers", _case_headshot_tiers)
	_add_case("combat/headshot_hitscan_precise_only", _case_headshot_hitscan)
	_add_case("combat/fire_rate_automatic_m4", _case_fire_rate_auto)
	_add_case("combat/fire_rate_semi_hold_and_cooldown", _case_fire_rate_semi)
	_add_case("combat/shotgun_pellets", _case_pellets)
	_add_case("combat/wall_blocks_shot", _case_wall_blocks)
	_add_case("combat/ammo_reload_lock_and_search_order", _case_reload)
	for state_name in ["Idle", "Run", "Aim"]:
		_add_case("combat/reload_input_reload_r_in_%s" % state_name.to_lower(), _case_reload_key_state.bind(state_name))
	_add_case("combat/reload_input_reload_r_respects_reload_lock", _case_reload_key_lock)
	_add_case("combat/reload_input_reload_r_respects_control_locks", _case_reload_key_permissions)
	_add_case("combat/reload_input_reload_r_broken_weapon", _case_reload_key_broken)
	_add_case("combat/reload_input_reload_r_empty_reserve_full_mag_and_echo", _case_reload_key_unavailable)
	for project_item_id in [ItemTestIds.PROJECT_PM, ItemTestIds.PROJECT_M4_CARBINE]:
		_add_case("combat/reload_input_empty_trigger_no_reload_%s" % ("pm" if project_item_id == ItemTestIds.PROJECT_PM else "m4"), _case_empty_trigger.bind(project_item_id))
	_add_case("combat/same_frame_reload_after_last_round", _case_same_frame_reload)
	_add_case("combat/dispersion_moving_static_shot_and_clamp", _case_dispersion)
	_add_case("combat/bow_arrow_flight_damage_and_recovery", _case_bow)
	_add_case("combat/weapon_wear_and_zero_durability", _case_weapon_wear)
	_add_case("combat/noise_on_fire_only", _case_noise)
	for difficulty in [GameConfig.Difficulty.NOVICE, GameConfig.Difficulty.REGULAR, GameConfig.Difficulty.VETERAN]:
		_add_case("combat/player_hit_table_difficulty_%d" % difficulty, _case_hit_table.bind(difficulty))
	_add_case("combat/player_block_by_held_weapon", _case_block)
	_add_case("combat/player_bleed_probability", _case_bleed_probability)
	_add_case("combat/player_bleed_duration_and_drain", _case_bleed_duration)
	_add_case("combat/bandage_and_rag_stop_bleeding", _case_bandage)
	_add_case("combat/clothing_wear_on_every_landed_hit", _case_clothing_wear)
	_add_case("combat/ranged_receivers_shooter_reuses_ranged_firer", _case_shooter_firer)
	_add_case("combat/ranged_receivers_headshot_bonus_only_for_zombie_receivers", _case_headshot_receivers)
	_add_case("combat/ranged_layers_target_layers_sync_after_ready", _case_target_layers_after_ready)
	_add_case("combat/clothing_zero_durability_drops_cargo", _case_clothing_break)
	_add_case("combat/player_death_signal", _case_death)
	_add_case("combat/hud_reload_and_crosshair", _case_hud)
	_add_case("combat/combat_components_hud_signals_rebind_and_hint", _case_components_hud)
	_add_case("combat/combat_components_melee_cast_hits_static_and_rejects_areas", _case_components_melee_cast)

func _add_case(case_name: String, callback: Callable) -> void:
	_cases.append({"name": case_name, "callback": callback})

func _setup_fixture() -> void:
	_host = Node2D.new()
	_host.name = "CombatFixture"
	_host.add_to_group(&"entities_root")
	get_tree().root.add_child(_host)
	_bus = NoiseBus.new()
	_host.add_child(_bus)
	_player = load(PLAYER_SCENE).instantiate() as Player
	_player.position = PLAYER_ORIGIN
	_host.add_child(_player)
	_player.set_physics_process(false)
	_player.status.process_mode = Node.PROCESS_MODE_DISABLED
	_player.get_node("Camera2D").enabled = false
	_inventory = _player.inventory
	_inventory.world_root = _host
	_firer = _player.ranged_firer
	_firer.set_physics_process(false)
	_firer.rng.seed = SEED
	_melee = _player.melee_attacker
	_melee.set_physics_process(false)
	_melee.rng.seed = SEED
	_player.status.damage_receiver.rng.seed = SEED

# ---------- helpers ----------

func _create(project_item_id: int, quantity: int = 1) -> Item:
	var item := ItemCreator.create_item_from_id(project_item_id) as Item
	_check(item != null, "无法创建本项目物品 id %d" % project_item_id)
	if item != null:
		_created.append(item)
		if item is NumberItem:
			item.number = quantity
	return item

func _equip(project_item_id: int) -> Item:
	var item := _create(project_item_id)
	if item.resource.category == &"knife":
		InventoryTestInput.equip(_inventory, item)
	else:
		_inventory.put_to_inventory(item)
	_check(_inventory.equipment_slots[PlayerInventory.get_equipment_type(item)] == item, "无法装备本项目物品 id %d" % project_item_id)
	return item

func _store(project_item_id: int, quantity: int) -> NumberItem:
	var item := _create(project_item_id, quantity) as NumberItem
	_check(_inventory.store_item(item), "无法存放本项目物品 id %d ×%d" % [project_item_id, quantity])
	return item

func _hold_ranged(project_item_id: int) -> RangedWeapon:
	var weapon := _equip(project_item_id) as RangedWeapon
	var slot := PlayerInventory.EquipmentType.MAIN_WEAPON if weapon.can_equip_in(PlayerInventory.EquipmentType.MAIN_WEAPON) else PlayerInventory.EquipmentType.PISTOL
	_check(_player.weapon_hands.set_held(slot) and _player.weapon_hands.held_item() == weapon and not _player.weapon_hands.is_melee(),
		"实际持有本项目物品 id %d" % project_item_id)
	return weapon

func _load_full(weapon: RangedWeapon, ammo_id: int = -1) -> void:
	var stack := _create(ammo_id if ammo_id >= 0 else weapon.get_resource().ammo_types[0].id, weapon.get_resource().mag_size) as NumberItem
	weapon.reload(stack)

func _reload_key(echo := false) -> void:
	var pressed := InputEventKey.new()
	pressed.physical_keycode = KEY_R
	pressed.pressed = true
	pressed.echo = echo
	Input.parse_input_event(pressed)
	Input.flush_buffered_events()
	var released := InputEventKey.new()
	released.physical_keycode = KEY_R
	Input.parse_input_event(released)
	Input.flush_buffered_events()

func _dummy(at: Vector2) -> CombatDummy:
	var dummy := load(DUMMY_SCENE).instantiate() as CombatDummy
	dummy.position = at
	_host.add_child(dummy)
	return dummy

func _wall(at: Vector2, size: Vector2) -> StaticBody2D:
	var wall := StaticBody2D.new()
	wall.collision_layer = 2
	wall.collision_mask = 0
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = size
	shape.shape = rectangle
	wall.add_child(shape)
	wall.position = at
	_host.add_child(wall)
	return wall

func _frames(count: int = 3) -> void:
	for frame in range(count):
		await get_tree().physics_frame
		await get_tree().create_timer(0.0, true, true, true).timeout

func _check(condition: bool, message: String) -> void:
	if not condition:
		_case_failed = true
		print("FAIL case=%s %s" % [_case_name, message])

func _near(actual: float, expected: float, message: String, tolerance: float = 0.0001) -> void:
	_check(absf(actual - expected) <= tolerance, "%s actual=%.6f expected=%.6f" % [message, actual, expected])

func _take_engine_errors() -> void:
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING:
			_check(false, "ENGINE %s:%d %s" % [event.source, event.line, event.message])

func _range_for(base: float) -> Vector2i:
	return Vector2i(roundi(base * 0.75), roundi(base * 1.25))

func _quiet(status: PlayerStatus) -> void:
	status.hunger_decrease_rate = 0.0
	status.thirst_decrease_rate = 0.0
	status.hunger = 40.0
	status.thirst = 40.0

# ---------- data ----------

func _case_melee_data(project_item_id: int) -> void:
	var expected: Array = EXPECTED_MELEE[project_item_id]
	var resource := (_create(project_item_id) as DurabilityItem).resource as MeleeWeaponResource
	_near(resource.base_damage(), expected[0], "近战基础伤害")
	_near(resource.crit_chance * 100.0, expected[1], "近战暴击率")
	_near(resource.block_chance * 100.0, expected[2], "近战格挡率")
	if expected[3] >= 0.0:
		_near(resource.wear_per_use, expected[3], "近战每次命中磨损")
	_check(resource.min_damage <= roundi(expected[0] * 0.75) and resource.max_damage >= roundi(expected[0] * 1.25),
		"资源伤害区间覆盖 round(基础 ± 基础/4)")

func _case_ranged_data(project_item_id: int) -> void:
	var expected: Array = EXPECTED_RANGED[project_item_id]
	var resource := (_create(project_item_id) as RangedWeapon).get_resource()
	_check(resource.fire_mode == expected[0], "射击模式 %d / %d" % [resource.fire_mode, expected[0]])
	_check(resource.pellets == expected[1], "弹丸数 %d / %d" % [resource.pellets, expected[1]])
	if expected[2] >= 0.0:
		_near(resource.attack_rate, expected[2], "开火间隔")
	_near(resource.noise_radius, expected[3], "噪声半径")
	_near(resource.basic_spread, expected[4], "基础散布")
	_near(resource.max_spread, expected[5], "最大散布")
	_near(resource.spread_per_shot, expected[6], "每发散布增量")
	_near(resource.spread_recovery, expected[7], "静止散布恢复")
	_near(resource.run_penalty, expected[8], "移动散布惩罚")
	_near(resource.wear_per_use, expected[9], "每发磨损")
	_check(resource.mag_size == expected[10], "弹匣容量")
	_near(resource.reload_time, expected[11], "换弹秒数")
	if expected[12] > 0.0:
		_near(resource.base_damage(), expected[12], "子弹基础伤害")
	_near(resource.headshot_chance_bonus, expected[13], "爆头概率加成")

# ---------- melee ----------

func _case_melee_damage(project_item_id: int) -> void:
	var dummy := _dummy(PLAYER_ORIGIN + Vector2(14, 0))
	var base: float = EXPECTED_MELEE[project_item_id][0] if project_item_id >= 0 else 10.0
	var crit_percent: float = EXPECTED_MELEE[project_item_id][1] if project_item_id >= 0 else 10.0
	var weapon: DurabilityItem = _equip(project_item_id) if project_item_id >= 0 else null
	var samples := 600
	var crits := 0
	for sample in range(samples):
		if weapon != null:
			weapon.durability = 100.0
		_melee.cooldown_remaining = 0.0
		_check(_melee.swing(Vector2.RIGHT), "可以挥击")
		var info := _melee.strike(dummy)
		if info == null:
			_check(false, "挥击未结算")
			return
		if weapon != null and sample == 0:
			_near(weapon.durability, 100.0 - EXPECTED_MELEE[project_item_id][3], "一次命中敌人的磨损（刀不磨损）")
		var amount := roundi(info.amount)
		if project_item_id < 0:
			var low := roundi(5.0 * 0.75) * (2 if info.is_crit else 1)
			var high := roundi(15.0 * 1.25) * (2 if info.is_crit else 1)
			_check(amount >= low and amount <= high + 1, "空手伤害 %d 在 [%d, %d]" % [amount, low, high])
		else:
			var span := _range_for(base * (2.0 if info.is_crit else 1.0))
			_check(amount >= span.x and amount <= span.y, "伤害 %d 在 %s 内（暴击=%s）" % [amount, span, info.is_crit])
		crits += int(info.is_crit)
		_check(info.source == DamageInfo.Source.MELEE and info.attacker == _player, "近战载荷来源与攻击者")
	var rate := float(crits) / samples
	var expected_rate := (crit_percent + 0.5) / 100.0
	_near(rate, expected_rate, "暴击率（round(random(100)) ≤ N）", 0.04)
	print("MELEE_STATS id=%d base=%.1f crit_rate=%.3f expected=%.3f" % [project_item_id, base, rate, expected_rate])

func _case_melee_broken() -> void:
	var weapon := _equip(ItemTestIds.PROJECT_CROWBAR) as DurabilityItem
	weapon.durability = 0.0
	var dummy := _dummy(PLAYER_ORIGIN + Vector2(14, 0))
	for sample in range(200):
		_melee.cooldown_remaining = 0.0
		_melee.swing(Vector2.RIGHT)
		var info := _melee.strike(dummy)
		_check(info != null and info.amount >= 11 and info.amount <= 19, "耐久归零后按 15 ±25%% 结算：%s" % (info.amount if info != null else -1.0))
	_check(is_instance_valid(weapon) and _inventory.equipment_slots[PlayerInventory.EquipmentType.MELEE_WEAPON] == weapon \
		and weapon.durability == 0.0, "归零武器仍在近战槽、不消失")

func _case_melee_physical() -> void:
	var weapon := _equip(ItemTestIds.PROJECT_CROWBAR) as DurabilityItem
	var first := _dummy(PLAYER_ORIGIN + Vector2(12, 0))
	var second := _dummy(PLAYER_ORIGIN + Vector2(13, 2))
	var far := _dummy(PLAYER_ORIGIN + Vector2(80, 0))
	await _frames(2)
	_melee.set_physics_process(true)
	_check(_melee.swing(Vector2.RIGHT), "挥击开始")
	await _frames(15)
	var hits := first.received.size() + second.received.size()
	_check(hits == 1, "一次挥击只命中一个目标：%d" % hits)
	_check(far.received.is_empty(), "挥击射程外的目标不受伤")
	_near(weapon.durability, 100.0 - 0.2, "命中后撬棍扣一次磨损")
	_check(not _melee.is_swinging(), "挥击结束后不再检测")
	print("MELEE_PHYSICAL hits=%d durability=%.1f" % [hits, weapon.durability])

func _case_melee_obstacle() -> void:
	var weapon := _equip(ItemTestIds.PROJECT_CROWBAR) as DurabilityItem
	_wall(PLAYER_ORIGIN + Vector2(12, -14), Vector2(4, 40))
	await _frames(2)
	_melee.set_physics_process(true)
	_melee.swing(Vector2.RIGHT)
	await _frames(15)
	_near(weapon.durability, 99.0, "挥击打到障碍扣 1 点耐久")
	_melee.swing(Vector2.LEFT)
	_check(not _melee.can_swing(), "冷却期间不能再次挥击")

func _case_melee_cooldown() -> void:
	_equip(ItemTestIds.PROJECT_CROWBAR)
	var machine := _player.state_machine
	_player.weapon_hands.set_held(PlayerInventory.EquipmentType.MELEE_WEAPON)
	var swings := [0]
	_melee.swung.connect(func(_critical: bool) -> void: swings[0] += 1)
	machine.transition_to("MeleeAttack")
	_check(swings[0] == 1, "进入近战状态时挥击一次")
	_near(_melee.cooldown_remaining, 1.2, "冷却取武器攻速（撬棍 1.2 秒）")
	machine.get_node("MeleeAttack").swing_timer.stop()
	machine.transition_to("Idle")
	machine.transition_to("MeleeAttack")
	_check(swings[0] == 1, "冷却内状态机不再挥击")
	_melee.step(1.2)
	_melee.step(0.25)
	machine.get_node("MeleeAttack").swing_timer.stop()
	machine.transition_to("Idle")
	machine.transition_to("MeleeAttack")
	_check(swings[0] == 2, "冷却结束后可再次挥击")
	_inventory.drop_item(PlayerInventory.EquipmentType.MELEE_WEAPON)
	_melee.step(5.0)
	_melee.swing(Vector2.RIGHT)
	_near(_melee.cooldown_remaining, 0.5, "空手冷却 0.5 秒")

# ---------- ranged ----------

func _case_ranged_damage(project_item_id: int) -> void:
	var expected: Array = EXPECTED_RANGED[project_item_id]
	var weapon := _hold_ranged(project_item_id)
	var dummy := _dummy(PLAYER_ORIGIN + Vector2(30, 0))
	await _frames(2)
	var resource := weapon.get_resource()
	var span := _range_for(expected[12])
	var shots := 40
	for shot in range(shots):
		if weapon.get_round_count() == 0:
			_load_full(weapon)
		_firer.cooldown_remaining = 0.0
		_firer.dispersion = resource.basic_spread + 0.5
		_check(_firer.fire(weapon, Vector2.RIGHT), "可以开火")
	var pellets: int = expected[1]
	_check(dummy.received.size() >= shots * pellets * 0.9, "测试靶收到命中 %d / %d" % [dummy.received.size(), shots * pellets])
	for info in dummy.received:
		_check(not info.is_crit and info.headshot_bonus == 0.0 and info.source == DamageInfo.Source.BULLET \
			and info.attacker == _player, "非精准射击不爆头")
		_check(roundi(info.amount) >= span.x and roundi(info.amount) <= span.y, "伤害 %.1f 在 %s 内" % [info.amount, span])

func _case_headshot_tiers() -> void:
	for entry in [[50.0, 0.0, 0.20], [150.0, 0.0, 0.10], [300.0, 0.0, 0.05], [50.0, 5.0, 0.25]]:
		var heads := 0
		var samples := 2000
		for sample in range(samples):
			var info := _firer.roll_damage(25.0, entry[0], true, entry[1], DamageInfo.Source.BULLET)
			_check(info.amount >= roundi(25.0 * 0.75) and info.amount <= roundi(25.0 * 1.25), "普通伤害不含爆头附加：%.2f" % info.amount)
			if info.is_crit:
				heads += 1
				_check(info.headshot_bonus >= 25.0 * 0.75 * 3.0 - 0.001 and info.headshot_bonus <= 25.0 * 1.25 * 3.0 + 0.001,
					"爆头附加 = (基础±1/4)×3：%.2f" % info.headshot_bonus)
				_near(info.zombie_damage(), info.amount + info.headshot_bonus, "僵尸承受普通 + 爆头附加")
			else:
				_check(info.headshot_bonus == 0.0, "未爆头时附加为 0")
		var rate := float(heads) / samples
		# round(random(100)) < N 的概率约为 (N - 0.5) / 100。
		_near(rate, (CombatRules.headshot_chance(entry[0], entry[1]) - 0.5) / 100.0, "距离 %.0f 加成 %.0f 的爆头率" % [entry[0], entry[1]], 0.03)
		print("HEADSHOT distance=%.0f bonus=%.0f rate=%.3f" % [entry[0], entry[1], rate])
	var never := 0
	for sample in range(300):
		never += int(_firer.roll_damage(25.0, 50.0, false, 0.0, DamageInfo.Source.BULLET).is_crit)
	_check(never == 0, "非精准子弹从不爆头")

func _case_headshot_hitscan() -> void:
	var weapon := _hold_ranged(PROJECT_AK_74)
	var dummy := _dummy(PLAYER_ORIGIN + Vector2(40, 0))
	await _frames(2)
	for shot in range(300):
		if weapon.get_round_count() == 0:
			_load_full(weapon)
		_firer.cooldown_remaining = 0.0
		_firer.dispersion = weapon.get_resource().basic_spread
		_firer.fire(weapon, Vector2.RIGHT)
	var heads := dummy.received.filter(func(info: DamageInfo) -> bool: return info.is_crit).size()
	var rate := float(heads) / maxi(1, dummy.received.size())
	_near(rate, 0.195, "精准射击在 100 像素内约 20% 爆头", 0.06)
	var shotgun := _hold_ranged(ItemTestIds.PROJECT_REMINGTON_870)
	dummy.clear()
	for shot in range(60):
		if shotgun.get_round_count() == 0:
			_load_full(shotgun)
		_firer.cooldown_remaining = 0.0
		_firer.dispersion = shotgun.get_resource().basic_spread
		_firer.fire(shotgun, Vector2.RIGHT)
	_check(not dummy.received.any(func(info: DamageInfo) -> bool: return info.is_crit), "霰弹弹丸不带精准标志、不爆头")
	print("HITSCAN_HEADSHOT rate=%.3f hits=%d" % [rate, dummy.received.size()])

func _case_fire_rate_auto() -> void:
	var weapon := _hold_ranged(ItemTestIds.PROJECT_M4_CARBINE)
	_load_full(weapon)
	var shots := [0]
	_firer.fired.connect(func(_weapon: RangedWeapon, _pellets: int) -> void: shots[0] += 1)
	var step := 1.0 / 60.0
	for frame in range(120):
		_firer.trigger(true, Vector2.RIGHT)
		_firer.tick(step, false)
	_check(shots[0] >= 19 and shots[0] <= 21, "M4 按住 2 秒约 20 发（每 0.1 秒）：%d" % shots[0])
	_check(weapon.get_round_count() == 30 - shots[0], "每发扣一颗弹药")
	print("AUTO_RATE shots=%d" % shots[0])

func _case_fire_rate_semi() -> void:
	var weapon := _hold_ranged(ItemTestIds.PROJECT_REMINGTON_870)
	_load_full(weapon)
	var shots := [0]
	_firer.fired.connect(func(_weapon: RangedWeapon, _pellets: int) -> void: shots[0] += 1)
	var step := 1.0 / 60.0
	for frame in range(60):
		_firer.trigger(true, Vector2.RIGHT)
		_firer.tick(step, false)
	_check(shots[0] == 1, "半自动按住只发一枪：%d" % shots[0])
	_firer.trigger(false, Vector2.ZERO)
	shots[0] = 0
	for frame in range(120):
		_firer.trigger(frame % 2 == 0, Vector2.RIGHT)
		_firer.tick(step, false)
	_check(shots[0] >= 3 and shots[0] <= 4, "雷明顿连点 2 秒受 0.65 秒冷却限制：%d" % shots[0])

func _case_pellets() -> void:
	var weapon := _hold_ranged(ItemTestIds.PROJECT_REMINGTON_870)
	_load_full(weapon)
	var dummy := _dummy(PLAYER_ORIGIN + Vector2(24, 0))
	await _frames(2)
	_firer.dispersion = 0.0
	_check(_firer.fire(weapon, Vector2.RIGHT), "霰弹开火")
	_check(dummy.received.size() == 5, "一发霰弹 5 颗弹丸各自结算：%d" % dummy.received.size())
	_check(weapon.get_round_count() == 5, "霰弹一次只扣 1 发")

func _case_wall_blocks() -> void:
	var weapon := _hold_ranged(ItemTestIds.PROJECT_M4_CARBINE)
	_load_full(weapon)
	_wall(PLAYER_ORIGIN + Vector2(40, -14), Vector2(6, 60))
	var dummy := _dummy(PLAYER_ORIGIN + Vector2(80, 0))
	var open := _dummy(PLAYER_ORIGIN + Vector2(-80, 0))
	await _frames(2)
	var blocked := [0]
	_firer.shot_blocked.connect(func(_at: Vector2) -> void: blocked[0] += 1)
	for shot in range(10):
		_firer.cooldown_remaining = 0.0
		_firer.dispersion = 0.0
		_firer.fire(weapon, Vector2.RIGHT)
	_check(dummy.received.is_empty() and blocked[0] == 10, "墙后目标不被命中，子弹被层 2 挡住")
	_firer.cooldown_remaining = 0.0
	_firer.fire(weapon, Vector2.LEFT)
	_check(open.received.size() == 1, "无遮挡方向正常命中")

func _case_reload() -> void:
	_equip(PROJECT_JEANS)
	_equip(PROJECT_TSHIRT)
	_equip(ItemTestIds.PROJECT_MOUNTAIN_BACKPACK)
	var pistol := _hold_ranged(ItemTestIds.PROJECT_PM)
	var in_backpack := _create(ItemTestIds.PROJECT_9X18_AMMO, 4) as NumberItem
	var backpack := _inventory.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] as Gear
	_check(_inventory.put_to_slot(in_backpack, [backpack]), "背包放入 4 发")
	var pants := _inventory.equipment_slots[PlayerInventory.EquipmentType.PANTS] as Gear
	var in_pants := _create(ItemTestIds.PROJECT_9X18_AMMO, 20) as NumberItem
	_check(_inventory.put_to_slot(in_pants, [pants]), "裤子放入 20 发")
	var total := func() -> int: return pistol.get_round_count() + _inventory.count_item(ItemTestIds.PROJECT_9X18_AMMO)
	var initial: int = total.call()
	var clicks := [0]
	_firer.empty_clicked.connect(func(_weapon: RangedWeapon) -> void: clicks[0] += 1)
	_firer.trigger(true, Vector2.RIGHT)
	_firer.trigger(false, Vector2.ZERO)
	_check(clicks[0] == 1 and not _firer.is_reloading(), "空仓扣扳机只空响")
	_check(pistol.get_round_count() == 0 and in_pants.number == 20 and in_backpack.number == 4, "空响不消耗备弹")
	_reload_key()
	_check(_firer.is_reloading(), "R 键开始换弹")
	_check(pistol.get_round_count() == 8 and in_pants.number == 12 and in_backpack.number == 4, "弹药立即入仓，先取裤子里的弹药")
	_near(_firer.reload_remaining, 2.0, "PM 换弹 2 秒")
	_check(not _firer.fire(pistol, Vector2.RIGHT), "换弹期间不能开火")
	_player.weapon_hands.switch_timer.stop()
	_player.weapon_hands.request(PlayerInventory.EquipmentType.MELEE_WEAPON)
	_check(_player.weapon_hands.held_slot == PlayerInventory.EquipmentType.PISTOL, "换弹期间不能切换武器")
	_check(not _firer.start_reload(pistol), "换弹期间不能再次换弹")
	_firer.tick(1.99, true)
	_check(_firer.is_reloading(), "未满 2 秒仍在换弹（移动不打断）")
	_firer.tick(0.02, false)
	_check(not _firer.is_reloading(), "满 2 秒结束换弹")
	for shot in range(8):
		_firer.cooldown_remaining = 0.0
		_check(_firer.fire(pistol, Vector2.RIGHT), "第 %d 发" % shot)
	_check(pistol.get_round_count() == 0 and total.call() == initial - 8, "8 发后弹仓空，弹药守恒")
	_firer.trigger(true, Vector2.RIGHT)
	_check(not _firer.is_reloading(), "打空后扣扳机仍不自动换弹")
	_reload_key()
	_firer.tick(2.0, false)
	_check(pistol.get_round_count() == 8 and in_pants.number == 4, "第二次换弹仍从裤子取")
	print("RELOAD total_before=%d total_after=%d" % [initial, total.call()])

func _case_reload_key_state(state_name: String) -> void:
	var events := InputMap.action_get_events(&"reload")
	_check(events.size() == 1 and events[0] is InputEventKey and events[0].physical_keycode == KEY_R,
		"reload 动作只绑定 R 键")
	var main_weapon := state_name == "Aim"
	var weapon := _hold_ranged(ItemTestIds.PROJECT_M4_CARBINE if main_weapon else ItemTestIds.PROJECT_PM)
	_store(ItemTestIds.PROJECT_556_AMMO if main_weapon else ItemTestIds.PROJECT_9X18_AMMO, 30)
	var machine := _player.state_machine
	_player.velocity = Vector2.RIGHT * 130.0 if state_name != "Idle" else Vector2.ZERO
	machine.aim_held = state_name == "Aim"
	machine.transition_to(state_name)
	_reload_key()
	_check(_firer.is_reloading() and _firer.reloading_weapon == weapon, "%s 状态按 R 给当前手持武器换弹" % state_name)
	_check(weapon.get_round_count() == (30 if main_weapon else 8), "弹药立即装入主武器 / 手枪")
	_near(_firer.reload_remaining, 2.5 if main_weapon else 2.0, "R 沿用 M4 的 2.5 秒 / PM 的 2 秒换弹锁")
	_check(machine.current == machine.get_node(state_name), "换弹保留当前状态")
	_check(_player.is_moving() == (state_name != "Idle"), "移动与瞄准不阻止换弹")

func _case_reload_key_lock() -> void:
	_equip(PROJECT_JEANS)
	var pistol := _hold_ranged(ItemTestIds.PROJECT_PM)
	var hands := _inventory.equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT] as Gear
	var pants := _inventory.equipment_slots[PlayerInventory.EquipmentType.PANTS] as Gear
	var first_stack := _create(ItemTestIds.PROJECT_9X18_AMMO, 4) as NumberItem
	var reserve := _create(ItemTestIds.PROJECT_9X18_AMMO, 20) as NumberItem
	_check(_inventory.put_to_slot(first_stack, [hands]) and _inventory.put_to_slot(reserve, [pants]), "自带槽放 4 发，裤子放 20 发")
	var starts := [0]
	_firer.reload_started.connect(func(_weapon: RangedWeapon, _seconds: float) -> void: starts[0] += 1)
	_reload_key()
	_check(pistol.get_round_count() == 4 and reserve.number == 20, "先取自带槽的第一堆，弹仓尚未满")
	_reload_key()
	_check(starts[0] == 1 and pistol.get_round_count() == 4 and reserve.number == 20, "换弹锁阻止 R 再装入第二堆")
	_near(_firer.reload_remaining, 2.0, "重复按 R 不重启锁计时")
	_check(not _firer.fire(pistol, Vector2.RIGHT), "R 换弹期间禁止开火")
	_player.weapon_hands.switch_timer.stop()
	_player.weapon_hands.request(PlayerInventory.EquipmentType.MELEE_WEAPON)
	_check(_player.weapon_hands.held_slot == PlayerInventory.EquipmentType.PISTOL, "R 换弹期间禁止切枪")
	_player.velocity = Vector2.RIGHT * 130.0
	_player.state_machine.aim_held = true
	_player.state_machine.transition_to("Aim")
	_firer.tick(1.0, true)
	_reload_key()
	_near(_firer.reload_remaining, 1.0, "移动与瞄准不打断换弹，再按 R 不延长锁")
	_check(pistol.get_round_count() == 4 and reserve.number == 20, "锁未结束不再扣备弹")
	_firer.tick(1.01, false)
	_reload_key()
	_check(starts[0] == 2 and pistol.get_round_count() == 8 and reserve.number == 16, "锁结束后新按 R 可补满弹仓")
	print("MANUAL_RELOAD starts=%d magazine=%d reserve=%d" % [starts[0], pistol.get_round_count(), reserve.number])

func _case_reload_key_permissions() -> void:
	var pistol := _hold_ranged(ItemTestIds.PROJECT_PM)
	_store(ItemTestIds.PROJECT_9X18_AMMO, 20)
	var machine := _player.state_machine
	_player.weapon_hands.set_held(PlayerInventory.EquipmentType.MELEE_WEAPON)
	_reload_key()
	_check(not _firer.is_reloading(), "手持近战武器时 R 不换弹")
	_player.weapon_hands.set_held(PlayerInventory.EquipmentType.PISTOL)
	_player.locks.set_locked(_host, ControlLocks.COMBAT, true)
	_reload_key()
	_check(not _firer.is_reloading(), "界面来源的战斗输入锁阻止 R 换弹")
	_player.locks.set_locked(_host, ControlLocks.COMBAT, false)
	_player.set_input_enabled(false)
	_reload_key()
	_check(not _firer.is_reloading(), "禁用玩家输入时 R 不换弹")
	_player.set_input_enabled(true)
	var effect := NumberItemResource.new()
	effect.consumable = ConsumableEffect.new()
	effect.consumable.use_seconds = 2.0
	_check(_player.status.begin_item_use(effect, PlayerStatus.ItemUseKind.CONSUME), "开始使用物品等待")
	_reload_key()
	_check(not _firer.is_reloading(), "使用等待期间 R 不换弹")
	_player.status.cancel_item_use()
	_player.status.health = 0.0
	_reload_key()
	_check(not _firer.is_reloading(), "死亡后 R 不换弹")
	_check(pistol.get_round_count() == 0 and _inventory.count_item(ItemTestIds.PROJECT_9X18_AMMO) == 20, "所有被拒绝的输入都不改变弹药")

func _case_reload_key_broken() -> void:
	var pistol := _hold_ranged(ItemTestIds.PROJECT_PM)
	_store(ItemTestIds.PROJECT_9X18_AMMO, 20)
	pistol.durability = 0.0
	_reload_key()
	_check(_firer.is_reloading() and pistol.get_round_count() == 8, "换弹按钮不检查耐久：损坏武器仍可手动装弹")
	_check(not _firer.fire(pistol, Vector2.RIGHT), "损坏武器装弹后仍不能开火")
	_firer.tick(2.0, false)
	var clicks := [0]
	_firer.empty_clicked.connect(func(_weapon: RangedWeapon) -> void: clicks[0] += 1)
	_firer.trigger(true, Vector2.RIGHT)
	_check(clicks[0] == 1 and not _firer.is_reloading() and pistol.get_round_count() == 8, "损坏武器扣扳机只空响，不耗弹、不换弹")
	_check(pistol.durability == 0.0 and _inventory.equipment_slots[PlayerInventory.EquipmentType.PISTOL] == pistol, "手动换弹不修复或销毁损坏武器")

func _case_reload_key_unavailable() -> void:
	var pistol := _hold_ranged(ItemTestIds.PROJECT_PM)
	_reload_key()
	_check(not _firer.is_reloading() and pistol.get_round_count() == 0, "没有兼容备弹时 R 不启动换弹锁")
	var reserve := _store(ItemTestIds.PROJECT_9X18_AMMO, 20)
	_reload_key(true)
	_check(not _firer.is_reloading() and reserve.number == 20, "键盘长按回声不触发换弹")
	_load_full(pistol)
	_reload_key()
	_check(not _firer.is_reloading() and reserve.number == 20, "弹仓满时 R 不耗备弹、不启动锁")
	pistol.consume_round()
	_reload_key()
	_check(_firer.is_reloading() and pistol.get_round_count() == 8 and reserve.number == 19, "下一次正常按 R 可给非空弹仓补弹")

func _case_empty_trigger(project_item_id: int) -> void:
	var weapon := _hold_ranged(project_item_id)
	var ammo_id := ItemTestIds.PROJECT_9X18_AMMO if project_item_id == ItemTestIds.PROJECT_PM else ItemTestIds.PROJECT_556_AMMO
	_store(ammo_id, 30)
	var clicks := [0]
	var starts := [0]
	_firer.empty_clicked.connect(func(_weapon: RangedWeapon) -> void: clicks[0] += 1)
	_firer.reload_started.connect(func(_weapon: RangedWeapon, _seconds: float) -> void: starts[0] += 1)
	_check(_firer.trigger(true, Vector2.RIGHT) == 0, "空仓按扳机没有射击")
	_check(clicks[0] == 1 and _firer.sound.playing and _firer.sound.stream.resource_path == WeaponSounds.EMPTY_CLICK, "空仓按扳机播放空响")
	_firer.trigger(true, Vector2.RIGHT)
	_firer.tick(10.0, false)
	_firer.trigger(true, Vector2.RIGHT)
	_check(clicks[0] == 1 and starts[0] == 0 and not _firer.is_reloading(), "半自动 / 全自动空仓长按均不自动换弹")
	_firer.trigger(false, Vector2.ZERO)
	_firer.trigger(true, Vector2.RIGHT)
	_check(clicks[0] == 2 and starts[0] == 0, "再次按下只再播放一次空响")
	_check(weapon.get_round_count() == 0 and _inventory.count_item(ammo_id) == 30, "空响不消耗任何弹药")
	var hud := load(HUD_SCENE).instantiate() as WeaponHUD
	_host.add_child(hud)
	hud.setup(_player)
	_check(not hud.ammo_label.visible and hud.ammo_label.text.is_empty(), "空仓未扣扳机时无常驻弹药文字")
	_firer.trigger(false, Vector2.ZERO)
	_firer.trigger(true, Vector2.RIGHT)
	_check(hud.ammo_label.visible and hud.ammo_label.text == "EMPTY MAGAZINE", "空仓扣扳机才临时提示")
	print("EMPTY_TRIGGER weapon=%s clicks=%d reloads=%d hint=%s" % [weapon.get_item_name(), clicks[0], starts[0], hud.ammo_label.text])
	await _frames(roundi(2.1 * Engine.physics_ticks_per_second))
	_check(not hud.ammo_label.visible and hud.ammo_label.text.is_empty(), "约 2 秒后清除空仓提示")

func _case_same_frame_reload() -> void:
	var pistol := _hold_ranged(ItemTestIds.PROJECT_PM)
	var one := _create(ItemTestIds.PROJECT_9X18_AMMO, 1) as NumberItem
	pistol.reload(one)
	_store(ItemTestIds.PROJECT_9X18_AMMO, 30)
	var spent := pistol.round
	var initial := pistol.get_round_count() + _inventory.count_item(ItemTestIds.PROJECT_9X18_AMMO)
	_check(_firer.fire(pistol, Vector2.RIGHT), "打出最后一发")
	_check(_firer.start_reload(pistol), "同一帧立即换弹")
	var reloaded := pistol.round
	await _frames(3)
	_check(ItemTestWorld.removed(spent), "最后一发的旧弹药实例已耗尽")
	_check(reloaded != null and pistol.round == reloaded and not ItemTestWorld.removed(reloaded),
		"新弹匣实例有效且未耗尽")
	_check(pistol.get_round_count() == 8, "新弹匣装满 8 发：%d" % pistol.get_round_count())
	var after := pistol.get_round_count() + _inventory.count_item(ItemTestIds.PROJECT_9X18_AMMO)
	_check(after == initial - 1, "释放帧后弹药总量守恒：%d → %d" % [initial, after])
	_check(not _inventory._get_items(true).any(func(item: Item) -> bool: return not (item != null and not ItemTestWorld.removed(item))), "库存没有失效引用")

func _case_dispersion() -> void:
	var weapon := _hold_ranged(ItemTestIds.PROJECT_M4_CARBINE)
	_load_full(weapon)
	_firer.dispersion = 10.0
	_firer.tick(0.1, false)
	_near(_firer.dispersion, 8.5, "静止每 0.1 秒恢复 1.5")
	_firer.tick(0.5, false)
	_near(_firer.dispersion, 4.0, "恢复下限为基础散布 4")
	_firer.tick(0.1, true)
	_near(_firer.dispersion, 6.0, "移动每 0.1 秒加 2")
	_firer.dispersion = 24.5
	_firer.tick(0.1, true)
	_near(_firer.dispersion, 25.0, "移动叠加后在 0.2 秒检查点夹到最大 25")
	_firer.dispersion = 4.0
	_firer.cooldown_remaining = 0.0
	_firer.fire(weapon, Vector2.RIGHT)
	_near(_firer.dispersion, 7.0, "每发加 3")
	_firer.dispersion = 24.0
	_firer.cooldown_remaining = 0.0
	_firer.fire(weapon, Vector2.RIGHT)
	_near(_firer.dispersion, 27.0, "开火时不夹取")
	_firer.tick(0.2, true)
	_near(_firer.dispersion, 25.0, "0.2 秒检查点夹回最大值")
	for entry in [[25.0, 0], [18.0, 1], [9.0, 2], [5.0, 3], [4.0, 4]]:
		_check(CombatRules.crosshair_frame(entry[0], 4.0, 25.0) == entry[1], "准星档位 %.0f → %d" % [entry[0], entry[1]])

func _case_bow() -> void:
	var loot := LootService.new()
	_host.add_child(loot)
	loot.bind_world(_host, _host, [_player], SEED)
	var bow := _hold_ranged(PROJECT_CROSSBOW)
	var dummy := _dummy(PLAYER_ORIGIN + Vector2(100, 0))
	await _frames(2)
	var arrows: Array[ArrowProjectile] = []
	_firer.arrow_launched.connect(func(arrow: ArrowProjectile) -> void:
		arrow.set_physics_process(false)
		arrows.append(arrow))
	var composite := _create(ItemTestIds.PROJECT_COMPOSITE_ARROW, 1) as NumberItem
	bow.reload(composite)
	_firer.dispersion = 0.0
	_check(_firer.fire(bow, Vector2.RIGHT) and arrows.size() == 1, "弩射出一支复合箭")
	var arrow := arrows[0]
	var start := arrow.global_position
	for step in range(6):
		arrow.step(0.1 / 6.0)
	_near(arrow.global_position.distance_to(start), 55.0, "复合箭速度 550 像素 / 秒", 0.01)
	for step in range(30):
		if is_instance_valid(arrow):
			arrow.step(1.0 / 60.0)
	_check(dummy.received.size() == 1, "箭命中测试靶")
	if dummy.received.size() == 1:
		var span := _range_for(75.0)
		var amount := dummy.received[0].amount
		_check(roundi(amount) >= span.x and roundi(amount) <= span.y, "复合箭普通伤害 75 ±25%%：%.1f" % amount)
	_near(bow.durability, 100.0 - 0.8, "弩每发磨损 0.8")
	_check(bow.get_round_count() == 0, "弩弹匣 1 发")
	dummy.queue_free()
	await _frames(2)
	for entry in [[ItemTestIds.PROJECT_CRAFTED_ARROW, 0.25, 500.0], [ItemTestIds.PROJECT_COMPOSITE_ARROW, 0.5, 550.0]]:
		var recovered := [0]
		var samples := 160
		arrows.clear()
		for sample in range(samples):
			var stack := _create(entry[0], 1) as NumberItem
			bow.durability = 100.0
			bow.reload(stack)
			_firer.cooldown_remaining = 0.0
			_firer.dispersion = 0.0
			_firer.fire(bow, Vector2.UP)
		for launched in arrows:
			_near(launched.speed, entry[2], "箭速度", 0.001)
			launched.finished.connect(func(_at: Vector2, item: Item) -> void: recovered[0] += int(item != null))
			for step in range(60):
				if is_instance_valid(launched) and not launched.is_queued_for_deletion():
					launched.step(1.0 / 60.0)
		var rate := float(recovered[0]) / samples
		_near(rate, entry[1], "箭矢回收概率（本项目物品 id %d）" % entry[0], 0.09)
		print("ARROW_RECOVERY id=%d rate=%.3f" % [entry[0], rate])
		await _frames(1)

func _case_weapon_wear() -> void:
	var weapon := _hold_ranged(ItemTestIds.PROJECT_M4_CARBINE)
	_load_full(weapon)
	for shot in range(10):
		_firer.cooldown_remaining = 0.0
		_firer.fire(weapon, Vector2.RIGHT)
	_near(weapon.durability, 96.0, "M4 每发磨损 0.4")
	weapon.durability = 0.2
	_firer.cooldown_remaining = 0.0
	_check(_firer.fire(weapon, Vector2.RIGHT), "最后一点耐久仍能开火")
	_check(weapon.durability == 0.0 and not weapon.can_fire(), "耐久归零后不能开火")
	var clicks := [0]
	_firer.empty_clicked.connect(func(_weapon: RangedWeapon) -> void: clicks[0] += 1)
	_store(ItemTestIds.PROJECT_556_AMMO, 30)
	_firer.trigger(false, Vector2.ZERO)
	_firer.trigger(true, Vector2.RIGHT)
	_check(clicks[0] == 1 and not _firer.is_reloading(), "损坏武器扣扳机只空响，不换弹")
	_check(_inventory.equipment_slots[PlayerInventory.EquipmentType.MAIN_WEAPON] == weapon, "损坏武器不消失")
	var crowbar := _equip(ItemTestIds.PROJECT_CROWBAR) as DurabilityItem
	var dummy := _dummy(PLAYER_ORIGIN + Vector2(14, 0))
	for hit in range(10):
		_melee.cooldown_remaining = 0.0
		_melee.swing(Vector2.RIGHT)
		_melee.strike(dummy)
	_near(crowbar.durability, 98.0, "撬棍每次命中磨损 0.2")

func _case_noise() -> void:
	var heard: Array[Array] = []
	_bus.noise_emitted.connect(func(at: Vector2, radius: float) -> void: heard.append([at, radius]))
	var weapon := _hold_ranged(ItemTestIds.PROJECT_M4_CARBINE)
	_load_full(weapon)
	_firer.fire(weapon, Vector2.RIGHT)
	_check(heard.size() == 1 and heard[0][1] == 350.0 and (heard[0][0] as Vector2).distance_to(_player.global_position) < 0.01,
		"M4 开火在玩家位置发出半径 350 的噪声")
	var vss := _hold_ranged(PROJECT_VSS)
	_load_full(vss)
	_firer.cooldown_remaining = 0.0
	_firer.fire(vss, Vector2.RIGHT)
	_check(heard.size() == 1, "VSS 开火不发噪声")
	_melee.swing(Vector2.RIGHT)
	_check(heard.size() == 1, "近战挥击不发噪声")

# ---------- player hit ----------

func _case_hit_table(difficulty: int) -> void:
	GameConfig.difficulty = difficulty
	var status := _player.status
	var zed := GameConfig.scale(&"zed_dmg")
	var army := GameConfig.scale(&"zed_army_dmg")
	var gun := _equip(ItemTestIds.PROJECT_M4_CARBINE)
	for config in [[], [PROJECT_ARMY_HELMET], [PROJECT_ARMY_HELMET, PROJECT_KEVLAR_VEST], [PROJECT_GORKA_HELMET, PROJECT_ASSAULT_VEST]]:
		for type in [PlayerInventory.EquipmentType.HELMET, PlayerInventory.EquipmentType.VEST]:
			_inventory.drop_item(type)
		for project_item_id in config:
			_equip(project_item_id)
		var armor := 0.0
		if PROJECT_ARMY_HELMET in config:
			armor = 3.0
		elif PROJECT_GORKA_HELMET in config:
			armor = 4.0
		_near(status.damage_receiver.worn_armor(), armor, "护甲只计头盔与上衣，背心不计")
		_player.weapon_hands.set_held(PlayerInventory.EquipmentType.MELEE_WEAPON)
		var melee_normal := _hit(DamageInfo.new(zed, DamageInfo.Source.ZOMBIE, null, false, DamageInfo.Creature.ZED_NORMAL))
		_near(melee_normal, maxf(0.0, zed - armor), "近战模式普通僵尸：伤害 − 护甲，无随机")
		var melee_army := _hit(DamageInfo.new(army, DamageInfo.Source.ZOMBIE, null, false, DamageInfo.Creature.ZED_ARMY))
		_check(absf(melee_army - (army - armor)) <= 1.0001, "近战模式军队僵尸：伤害 ±1 − 护甲")
		_player.weapon_hands.set_held(PlayerInventory.EquipmentType.MAIN_WEAPON)
		var gun_normal := _hit(DamageInfo.new(zed, DamageInfo.Source.ZOMBIE, null, false, DamageInfo.Creature.ZED_NORMAL))
		_near(gun_normal, maxf(5.0, zed - roundf(armor) / 2.0), "持枪模式僵尸：max(5, 伤害 − 护甲/2)")
		var bullet := _hit(DamageInfo.new(30.0, DamageInfo.Source.BULLET))
		_check(absf(bullet - (30.0 - armor)) <= 1.0001, "子弹：伤害 ±1 − 护甲")
		var npc_bullet := CombatRules.npc_bullet_damage(30.0)
		_near(npc_bullet, 30.0 - [7.0, 5.0, 3.0][difficulty], "人类 NPC 子弹在调用前减去难度减伤因子")
		print("HIT_TABLE difficulty=%d armor=%.0f zed=%.0f melee_mode_normal=%.1f melee_mode_army=%.1f gun_mode_normal=%.1f bullet30=%.1f npc_bullet30=%.1f" % [
			difficulty, armor, zed, melee_normal, melee_army, gun_normal, bullet, npc_bullet])
	_check(is_instance_valid(gun), "持枪夹具")

func _hit(info: DamageInfo) -> float:
	var status := _player.status
	status.health = 100.0
	status.is_bleeding = false
	var before := status.health
	_player.take_damage(info)
	return before - status.health

func _case_block() -> void:
	var status := _player.status
	var blocked := [0]
	status.damage_receiver.hit_blocked.connect(func(_info: DamageInfo) -> void: blocked[0] += 1)
	var samples := 1500
	_equip(PROJECT_SLEDGEHAMMER)
	_player.weapon_hands.set_held(PlayerInventory.EquipmentType.MELEE_WEAPON)
	for sample in range(samples):
		_hit(DamageInfo.new(9.0, DamageInfo.Source.ZOMBIE))
	_near(float(blocked[0]) / samples, 0.35, "近战模式手持大锤格挡 35%", 0.04)
	blocked[0] = 0
	for sample in range(300):
		var lost := _hit(DamageInfo.new(20.0, DamageInfo.Source.BULLET))
		_check(lost > 0.0, "子弹不可格挡")
	_check(blocked[0] == 0, "子弹不触发格挡")
	_equip(ItemTestIds.PROJECT_M4_CARBINE)
	_player.weapon_hands.set_held(PlayerInventory.EquipmentType.MAIN_WEAPON)
	for sample in range(300):
		_hit(DamageInfo.new(9.0, DamageInfo.Source.ZOMBIE))
	_check(blocked[0] == 0, "持枪模式没有格挡")
	_inventory.drop_item(PlayerInventory.EquipmentType.MELEE_WEAPON)
	_player.weapon_hands.set_held(PlayerInventory.EquipmentType.MELEE_WEAPON)
	for sample in range(300):
		_hit(DamageInfo.new(9.0, DamageInfo.Source.ZOMBIE))
	_check(blocked[0] == 0, "空手不格挡")

func _case_bleed_probability() -> void:
	var status := _player.status
	_hold_ranged(ItemTestIds.PROJECT_M4_CARBINE)
	for entry in [[DamageInfo.Source.BULLET, 0.5], [DamageInfo.Source.MELEE, 0.25], [DamageInfo.Source.ZOMBIE, 1.0 / 6.0]]:
		var bleeds := 0
		var samples := 1500
		for sample in range(samples):
			_hit(DamageInfo.new(10.0, entry[0]))
			bleeds += int(status.is_bleeding)
		var rate := float(bleeds) / samples
		_near(rate, entry[1], "来源 %d 的出血概率" % entry[0], 0.04)
		print("BLEED source=%d rate=%.3f expected=%.3f" % [entry[0], rate, entry[1]])
	_hit(DamageInfo.new(10.0, DamageInfo.Source.FIRE))
	_check(not status.is_bleeding, "火焰等非 Player_get_hit 来源不掷出血")

func _case_bleed_duration() -> void:
	var status := _player.status
	_quiet(status)
	status.health = 90.0
	status.start_bleeding()
	status.tick(5.0)
	_near(status.health, 87.5, "出血 5 秒耗血 2.5")
	status.tick(55.0)
	_near(status.health, 60.0, "出血共 60 秒，耗血 30")
	_check(not status.is_bleeding, "60 秒后自行止血")
	status.tick(5.0)
	_near(status.health, 60.0, "止血后不再耗血")
	status.start_bleeding()
	status.tick(30.0)
	status.start_bleeding()
	_near(status.bleed_remaining, 60.0, "再次出血重置为 60 秒")

func _case_bandage() -> void:
	var status := _player.status
	_quiet(status)
	_equip(ItemTestIds.PROJECT_MOUNTAIN_BACKPACK)
	var bandage := _store(ItemTestIds.PROJECT_BANDAGE, 2)
	var rag := _store(ItemTestIds.PROJECT_RAG, 1)
	var actions := _inventory.item_actions
	var names := func(item: Item) -> Array: return actions.create_options(item).map(func(option: ItemActions.ItemAction) -> StringName: return option.name)
	_check(not &"Bandage" in names.call(bandage), "不出血时没有包扎动作")
	for entry in [[bandage, 3.0], [rag, 5.0]]:
		status.start_bleeding()
		var option: ItemActions.ItemAction = null
		for candidate in actions.create_options(entry[0]):
			if candidate.name == &"Bandage":
				option = candidate
		_check(option != null, "出血时有包扎动作")
		if option == null:
			continue
		var before := _inventory.count_item(entry[0].get_item_id()) if is_instance_valid(entry[0]) else 0
		option.action.call()
		_near(status.item_use_remaining, entry[1], "包扎等待秒数")
		_check(_inventory.count_item(ItemTestIds.PROJECT_BANDAGE if entry[1] == 3.0 else ItemTestIds.PROJECT_RAG) == before - 1, "包扎消耗一件")
		status.tick(entry[1] - 0.01)
		_check(status.is_bleeding, "等待结束前仍在出血")
		status.tick(0.02)
		_check(not status.is_bleeding and status.can_use_item(), "等待结束止血并解除锁定")

func _case_clothing_wear() -> void:
	var status := _player.status
	_hold_ranged(ItemTestIds.PROJECT_M4_CARBINE)
	var worn: Array[Gear] = []
	for project_item_id in [PROJECT_ARMY_HELMET, ItemTestIds.PROJECT_MOUNTAIN_BACKPACK, PROJECT_TSHIRT, PROJECT_ASSAULT_VEST, PROJECT_JEANS]:
		worn.append(_equip(project_item_id) as Gear)
	for entry in [[DamageInfo.Source.BULLET, DamageInfo.Creature.ANY, Vector2(10, 15)],
			[DamageInfo.Source.MELEE, DamageInfo.Creature.ANY, Vector2(5, 15)],
			[DamageInfo.Source.ZOMBIE, DamageInfo.Creature.ZED_ARMY, Vector2(10, 15)],
			[DamageInfo.Source.ZOMBIE, DamageInfo.Creature.WOLF, Vector2(10, 25)]]:
		var worn_slots := {}
		var samples := 1400
		var wears := 0
		var wear_without_bleed := 0
		for sample in range(samples):
			for gear in worn:
				gear.durability = 100.0
			status.health = 100.0
			status.is_bleeding = false
			_player.take_damage(DamageInfo.new(10.0, entry[0], null, false, entry[1]))
			var changed: Array[float] = []
			for index in range(worn.size()):
				var lost := 100.0 - worn[index].durability
				if lost > 0.0:
					changed.append(lost)
					worn_slots[index] = true
			_check(changed.size() <= 1, "每次最多磨损一件衣物")
			wears += int(not changed.is_empty())
			wear_without_bleed += int(not changed.is_empty() and not status.is_bleeding)
			for lost in changed:
				_check(lost >= entry[2].x and lost <= entry[2].y and lost == roundf(lost), "磨损量 %.0f 在 %s" % [lost, entry[2]])
		var rate := float(wears) / samples
		_near(rate, 5.0 / 7.0, "来源 %d 每次命中的衣物磨损率" % entry[0], 0.04)
		_check(wear_without_bleed > 0, "未出血的命中也会磨损衣物")
		_check(worn_slots.size() == 5, "五个穿戴部位都可能被磨损：%s" % [worn_slots.keys()])
		print("CLOTHING_WEAR source=%d creature=%d rate=%.3f without_bleed=%d" % [entry[0], entry[1], rate, wear_without_bleed])
	_inventory.drop_item(PlayerInventory.EquipmentType.BACKPACK)
	var tent := _equip(ItemTestIds.PROJECT_CIVILIAN_TENT) as Gear
	for sample in range(300):
		status.health = 100.0
		status.is_bleeding = false
		_player.take_damage(DamageInfo.new(10.0, DamageInfo.Source.ZOMBIE))
	_near(tent.durability, 100.0, "僵尸命中不磨损背包槽的民用帐篷")

func _case_shooter_firer() -> void:
	var shooter := CharacterBody2D.new()
	shooter.collision_layer = 1 << 3
	shooter.collision_mask = 1 << 1
	shooter.position = PLAYER_ORIGIN + Vector2(-60, 0)
	var firer := load("res://combat/ranged_firer.tscn").instantiate() as RangedFirer
	firer.target_layers = 1 << 2
	firer.roll_damage_spread = false
	firer.damage_offset = -5.0
	shooter.add_child(firer)
	_host.add_child(shooter)
	_dummy(PLAYER_ORIGIN + Vector2(-30, 10))
	var rifle := _create(PROJECT_AK_74) as RangedWeapon
	_load_full(rifle)
	firer.held_weapon = rifle
	firer.rng.seed = SEED
	await _frames(2)
	_check(firer.shot_ray.collision_mask == (1 << 2 | 1 << 1), "射线 mask = 目标层 + 层 2")
	_check(firer.current_weapon() == rifle, "非玩家射手使用 held_weapon")
	var target := _player.global_position + Vector2(0, -4)
	var hits: Array[DamageInfo] = []
	_player.damage_receiver.hit_taken.connect(func(info: DamageInfo, _lost: float) -> void: hits.append(info))
	for shot in range(5):
		_player.status.health = 100.0
		firer.cooldown_remaining = 0.0
		firer.dispersion = 0.0
		_check(firer.fire(rifle, firer.muzzle.global_position.direction_to(target)), "射手开火")
		var lost := 100.0 - _player.status.health
		_check(lost >= 19.0 and lost <= 21.0, "射手子弹伤害 25 − 5 ± 1：%.1f" % lost)
	_check(hits.size() == 5 and hits.all(func(info: DamageInfo) -> bool: return info.attacker == shooter and info.source == DamageInfo.Source.BULLET),
		"载荷的攻击者是射手、来源为子弹")
	_wall(PLAYER_ORIGIN + Vector2(-25, -10), Vector2(6, 40))
	await _frames(2)
	_player.status.health = 100.0
	firer.cooldown_remaining = 0.0
	firer.fire(rifle, firer.muzzle.global_position.direction_to(target))
	_near(_player.status.health, 100.0, "墙后玩家不受射手子弹伤害")
	print("SHOOTER hits=%d" % hits.size())

func _case_target_layers_after_ready() -> void:
	var shooter := CharacterBody2D.new()
	shooter.collision_layer = 1 << 3
	shooter.collision_mask = 1 << 1
	shooter.position = PLAYER_ORIGIN + Vector2(-60, 0)
	var firer := load("res://combat/ranged_firer.tscn").instantiate() as RangedFirer
	shooter.add_child(firer)
	_host.add_child(shooter)
	_check(_firer.scene_file_path == "res://combat/ranged_firer.tscn", "玩家的射击组件是 ranged_firer.tscn 的实例")
	_check(firer.shot_ray.collision_mask == (1 << 3 | 1 << 1), "默认目标层 4 + 层 2")
	var rifle := _create(PROJECT_AK_74) as RangedWeapon
	_load_full(rifle)
	firer.held_weapon = rifle
	firer.rng.seed = SEED
	await _frames(2)
	var target := _player.global_position + Vector2(0, -4)
	_player.status.health = 100.0
	firer.dispersion = 0.0
	firer.fire(rifle, firer.muzzle.global_position.direction_to(target))
	_near(_player.status.health, 100.0, "目标层不含层 3 时打不到玩家")
	firer.target_layers = 1 << 2
	_check(firer.shot_ray.collision_mask == (1 << 2 | 1 << 1), "入树后改目标层同步到射线：%d" % firer.shot_ray.collision_mask)
	firer.cooldown_remaining = 0.0
	firer.dispersion = 0.0
	firer.fire(rifle, firer.muzzle.global_position.direction_to(target))
	_check(_player.status.health < 100.0, "入树后改为层 3 即可命中玩家")

func _case_headshot_receivers() -> void:
	var info := DamageInfo.new(20.0, DamageInfo.Source.BULLET, null, true)
	info.headshot_bonus = 100.0
	var dummy := _dummy(PLAYER_ORIGIN + Vector2(60, 0))
	dummy.take_damage(info)
	_near(dummy.total_damage, 120.0, "代表僵尸的测试靶计入爆头附加")
	_player.status.health = 100.0
	_player.take_damage(info)
	var lost := 100.0 - _player.status.health
	_check(lost >= 19.0 and lost <= 21.0, "玩家受击不计爆头附加：%.1f" % lost)

func _case_clothing_break() -> void:
	var status := _player.status
	_hold_ranged(ItemTestIds.PROJECT_M4_CARBINE)
	var helmet := _equip(PROJECT_ARMY_HELMET) as Gear
	var backpack := _equip(ItemTestIds.PROJECT_MOUNTAIN_BACKPACK) as Gear
	var cargo := _create(ItemTestIds.PROJECT_BANDAGE, 2) as NumberItem
	_check(_inventory.put_to_slot(cargo, [backpack]), "背包里放绷带")
	helmet.durability = 1.0
	backpack.durability = 1.0
	for sample in range(600):
		if backpack.durability <= 0.0 and helmet.durability <= 0.0:
			break
		status.health = 100.0
		status.is_bleeding = false
		_player.take_damage(DamageInfo.new(10.0, DamageInfo.Source.BULLET))
	_check(backpack.durability == 0.0 and helmet.durability == 0.0, "磨到零")
	_check(_inventory.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] == backpack, "归零的背包仍穿在身上")
	_check(ItemTestWorld.parent(cargo) == _host and not backpack.slots.has(cargo), "归零背包的内容物掉到地上")
	var extra := _create(ItemTestIds.PROJECT_RAG, 1)
	_check(not _inventory.put_to_slot(extra, [backpack]) and not _inventory.get_gear_sort_by_durability().has(backpack), "归零背包不再有容量")
	_near(status.damage_receiver.worn_armor(), 0.0, "归零头盔不再提供护甲")

func _case_death() -> void:
	var deaths := [0]
	_player.died.connect(func() -> void: deaths[0] += 1)
	_player.take_damage(DamageInfo.new(500.0, DamageInfo.Source.BULLET))
	_player.take_damage(DamageInfo.new(500.0, DamageInfo.Source.ZOMBIE))
	_check(deaths[0] == 1 and _player.status.health == 0.0, "致命伤只发一次 died")
	_check(not _player.can_control() and not _player.state_machine.combat_input_enabled, "死亡停止输入与战斗")
	var before := _player.status.hunger
	_player.status.tick(10.0)
	_near(_player.status.hunger, before, "死亡后状态不再更新")

func _case_hud() -> void:
	var canvas := CanvasLayer.new()
	_host.add_child(canvas)
	var hud := load(HUD_SCENE).instantiate() as WeaponHUD
	canvas.add_child(hud)
	hud.setup(_player)
	_check(not hud.ammo_label.visible, "近战时不显示弹药")
	var pistol := _hold_ranged(ItemTestIds.PROJECT_PM)
	_load_full(pistol)
	_store(ItemTestIds.PROJECT_9X18_AMMO, 20)
	hud.refresh()
	_check(not hud.ammo_label.visible and hud.ammo_label.text.is_empty() and pistol.get_round_count() == 8 and _firer.reserve_count(pistol) == 20, "持枪保留实际弹药且无常驻计数")
	_firer.dispersion = pistol.get_resource().max_spread
	hud.refresh()
	_check(hud.crosshair_frame == 0, "最大散布时准星最宽")
	_firer.dispersion = pistol.get_resource().basic_spread
	hud.refresh()
	_check(hud.crosshair_frame == 4, "基础散布时准星最紧")
	_firer.reload_remaining = 1.0
	hud.refresh()
	_check(hud.reload_indicator.visible and not hud.ammo_label.visible, "换弹时显示图形并隐藏空仓提示")
	var initial_region := (hud.reload_spinner.texture as AtlasTexture).region
	_firer.reload_remaining = 0.01
	hud._process(0.0)
	_check((hud.reload_spinner.texture as AtlasTexture).region == Rect2(148, 148, 47, 47) and initial_region != (hud.reload_spinner.texture as AtlasTexture).region, "换弹末尾显示完整进度环的最后一帧")
	await _frames(2)
	var viewport_center := hud.layout.content.get_global_transform_with_canvas() * (hud.layout.content.size / 2.0)
	_player.global_position = _player.get_canvas_transform().affine_inverse() * viewport_center
	hud._process(0.0)
	var initial_position := hud.reload_indicator.position
	_player.position.x += 20.0
	hud._process(0.0)
	_check(hud.reload_indicator.position.x > initial_position.x, "换弹图跟随角色屏幕位置")
	hud.setup(null)
	_check(not hud.reload_indicator.visible and not hud.crosshair.visible and not hud.ammo_label.visible, "空绑定立即清理所有武器图文")

func _case_components_hud() -> void:
	var canvas := CanvasLayer.new()
	_host.add_child(canvas)
	var hud := load(HUD_SCENE).instantiate() as WeaponHUD
	canvas.add_child(hud)
	hud.setup(_player)
	var pistol := _hold_ranged(ItemTestIds.PROJECT_PM)
	_load_full(pistol)
	var reserve := _store(ItemTestIds.PROJECT_9X18_AMMO, 20)
	await _frames(3)
	_check(not hud.ammo_label.visible and pistol.get_round_count() == 8 and _firer.reserve_count(pistol) == 20, "库存通知后无常驻计数且弹药正确")
	reserve.number += 1
	await _frames(2)
	_check(not hud.ammo_label.visible and _firer.reserve_count(pistol) == 21, "备弹实例变化后仍无常驻计数")
	reserve.number -= 1
	await _frames(2)
	_check(not hud.ammo_label.visible and _firer.reserve_count(pistol) == 20, "备弹恢复后仍无常驻计数")
	_firer.dispersion = pistol.get_resource().basic_spread
	_check(_firer.fire(pistol, Vector2.RIGHT), "实际开火")
	_check(not hud.ammo_label.visible and pistol.get_round_count() == 7, "开火后弹仓正确且清除提示")
	_check(_firer.start_reload(), "实际补弹")
	_check(hud.reload_indicator.visible and not hud.ammo_label.visible, "换弹开始信号立即显示图形")
	_firer.tick(pistol.get_resource().reload_time, false)
	_check(not hud.reload_indicator.visible and not hud.ammo_label.visible and pistol.get_round_count() == 8 and _firer.reserve_count(pistol) == 19, "换弹结束立即隐藏图形且弹药正确")
	_player.weapon_hands.request(PlayerInventory.EquipmentType.MELEE_WEAPON)
	await _frames(9)
	_check(not hud.ammo_label.visible, "切换冷却结束后自动隐藏弹药")
	_player.weapon_hands.request(PlayerInventory.EquipmentType.PISTOL)
	await _frames(9)
	_check(not hud.ammo_label.visible and pistol.get_round_count() == 8 and _firer.reserve_count(pistol) == 19, "切回手枪无常驻计数且弹药正确")
	_player.state_machine.transition_to("Aim")
	hud._process(0.0)
	_check(hud.crosshair.visible, "进入瞄准后的同一显示帧立即显示准星")
	_player.state_machine.transition_to("Idle")
	hud._process(0.0)
	_check(not hud.crosshair.visible, "退出瞄准后的同一显示帧立即隐藏准星")
	var second := load(PLAYER_SCENE).instantiate() as Player
	second.position = _player.position + Vector2(500, 0)
	_host.add_child(second)
	second.set_physics_process(false)
	second.status.process_mode = Node.PROCESS_MODE_DISABLED
	second.get_node("Camera2D").enabled = false
	hud.setup(second)
	_check(not _firer.fired.is_connected(hud._on_fired), "重绑时断开原玩家开火信号")
	_check(not pistol.changed.is_connected(hud._on_item_changed) and not reserve.changed.is_connected(hud._on_item_changed), "重绑时断开原玩家物品实例信号")
	_check(second.ranged_firer.fired.is_connected(hud._on_fired), "绑定新玩家开火信号")
	second.queue_free()
	await _frames(2)
	hud._process(0.0)
	_check(not hud.crosshair.visible, "绑定对象释放后准星立即隐藏")
	hud.setup(_player)
	_check(_firer.fired.is_connected(hud._on_fired), "绑定对象释放后可安全重绑")
	_check(pistol.changed.is_connected(hud._on_item_changed) and reserve.changed.is_connected(hud._on_item_changed), "重绑恢复武器与备弹实例订阅")
	hud.setup(_player)
	_check(_firer.fired.get_connections().filter(func(connection: Dictionary) -> bool: return connection.callable == hud._on_fired).size() == 1, "重复绑定不重复订阅")
	for round_index in range(pistol.get_round_count()):
		pistol.consume_round()
	await _frames(2)
	_check(not hud.ammo_label.visible and pistol.get_round_count() == 0 and _firer.reserve_count(pistol) == 19, "自然空仓无常驻计数且备弹不变")
	_firer.trigger(false, Vector2.ZERO)
	_firer.trigger(true, Vector2.RIGHT)
	_check(hud.ammo_label.visible and hud.ammo_label.text == "EMPTY MAGAZINE", "空响信号显示临时提示")
	if DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute("res://dev_res/verify/out/combat_hud")
		_player.global_position = Vector2(540, 360)
		_player.state_machine.transition_to("Aim")
		await _frames(9)
		await RenderingServer.frame_post_draw
		var screenshot := get_viewport().get_texture().get_image()
		_check(screenshot != null and screenshot.save_png("res://dev_res/verify/out/combat_hud/hud_empty.png") == OK, "保存实际 HUD 截图")
	await _frames(roundi(2.1 * Engine.physics_ticks_per_second))
	_check(not hud.ammo_label.visible and hud.ammo_label.text.is_empty() and _firer.reserve_count(pistol) == 19, "提示结束后自动清除且备弹不变")

func _case_components_melee_cast() -> void:
	_equip(ItemTestIds.PROJECT_CROWBAR)
	_check(_melee.hit_cast is ShapeCast2D and _melee.hit_cast.target_position == Vector2.ZERO, "零长度 ShapeCast 检测即时重叠")
	var area := DamageableMeleeArea.new()
	area.collision_layer = PhysicsLayers.ENEMY
	var area_shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(10, 20)
	area_shape.shape = rectangle
	area.add_child(area_shape)
	area.position = _melee.global_position
	_host.add_child(area)
	await _frames(3)
	_melee.swing(Vector2.RIGHT)
	_melee.step(0.01)
	_check(_melee.is_swinging(), "敌人层区域不截断身体近战检测")
	_check(area.hits == 0, "敌人层可受击区域不接收近战伤害")
	_melee.strike_obstacle()
	_melee.cooldown_remaining = 0.0
	_wall(_melee.global_position, Vector2(10, 20))
	await _frames(3)
	var collisions := [0]
	_melee.obstacle_hit.connect(func(_position: Vector2) -> void: collisions[0] += 1)
	_melee.swing(Vector2.RIGHT)
	_melee.step(0.01)
	_check(collisions[0] == 1 and not _melee.is_swinging(), "即时检测可命中静态障碍")
