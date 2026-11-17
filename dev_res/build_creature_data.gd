extends RefCounted


const StableSave = preload("res://dev_res/stable_save.gd")
const FRAMES := "res://creature/frames/%s.tres"
const RES_DIR := "res://creature/resources/"

const DROP_NORMAL := [55, 58, 60, 51, 52, 49, 23, 27, 55, 58, 60, 51, 52, 49, 22, 27, 2, 8, 10, 7]
const DROP_FAST := [55, 58, 60, 51, 52, 49, 22, 27, 55, 58, 60, 51, 52, 49, 23, 27, 2, 8, 10, 7]
const DROP_ARMY := [57, 1, 9, 3, 0, 4, 28, 27, 162, 84, 8]
const DROP_TANK := [1, 3, 0, 6]

var _saved := 0
var _errors := 0

func build() -> int:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(RES_DIR))
	var types := _build_resources()
	_build_spawn_table(types)
	print("CREATURE_DATA saved=%d errors=%d" % [_saved, _errors])
	return _errors

func _save(resource: Resource, path: String) -> void:
	if ResourceLoader.exists(path):
		resource.take_over_path(path)
	if StableSave.save(resource, path) != OK:
		_errors += 1
		push_error("保存失败 " + path)
	else:
		_saved += 1

# ---------- resources ----------

func _skin(skin_name: String, corpse_name: String, weight: float, health := 0) -> CreatureSkin:
	var skin := CreatureSkin.new()
	skin.frames = load(FRAMES % skin_name)
	skin.corpse_frames = load(FRAMES % corpse_name) if not corpse_name.is_empty() else null
	skin.weight = weight
	skin.max_health = health
	return skin

func _weapon(item_id: int, interval: float, burst: int, gap: float, pellets: int, damage: float, spread: float,
		mag_max: int, bonus_ammo: int) -> ShooterWeapon:
	var weapon := ShooterWeapon.new()
	weapon.weapon_item_id = item_id
	weapon.interval = interval
	weapon.burst = burst
	weapon.burst_gap = gap
	weapon.pellets = pellets
	weapon.bullet_damage = damage
	weapon.spread_degrees = spread
	weapon.mag_drop_max = mag_max
	weapon.bonus_ammo_item_id = bonus_ammo
	return weapon

func _zombie(id: StringName, health: int, chase: Vector2, alert: Vector2, damage_key: StringName,
		creature_kind: DamageInfo.Creature) -> CreatureResource:
	var resource := CreatureResource.new()
	resource.id = id
	resource.max_health = health
	resource.chase_speed = chase
	resource.alert_speed = alert
	resource.damage_key = damage_key
	resource.damage_creature = creature_kind
	return resource

func _build_resources() -> Dictionary:
	var types := {}
	var normal := _zombie(&"zed_normal", 60, Vector2(90, 100), Vector2(80, 90), &"zed_dmg", DamageInfo.Creature.ZED_NORMAL)
	normal.skins = [_skin("zed_normal_skin_6", "zed_normal_dead_6", 1.0), _skin("zed_normal_skin_1", "zed_normal_dead_1", 1.0),
		_skin("zed_normal_skin_2", "zed_normal_dead_2", 1.0), _skin("zed_normal_skin_3", "zed_normal_dead_3", 1.0),
		_skin("zed_normal_skin_4", "zed_normal_dead_4", 1.0), _skin("zed_normal_skin_5", "zed_normal_dead_5", 1.0)]
	var normal_acid := _skin("zed_normal_skin_acid", "zed_normal_dead_acid", 1.0, 80)
	normal_acid.death_acid_puddles = 1
	normal_acid.death_acid_delay = 1.0
	normal.skins.append(normal_acid)
	normal.drop_items = PackedInt32Array(DROP_NORMAL)
	normal.drop_chance = 2.0 / 7.0
	types[&"zed_normal"] = normal

	var army := _zombie(&"zed_army", 100, Vector2(90, 100), Vector2(90, 100), &"zed_army_dmg", DamageInfo.Creature.ZED_ARMY)
	army.skins = [_skin("zed_army_skin_1", "zed_army_dead_1", 1.0), _skin("zed_army_skin_2", "zed_army_dead_2", 1.0),
		_skin("zed_army_skin_3", "zed_army_dead_3", 1.0)]
	army.drop_items = PackedInt32Array(DROP_ARMY)
	army.drop_chance = 1.0 / 7.0
	types[&"zed_army"] = army

	var fast := _zombie(&"zed_fast", 80, Vector2(120, 140), Vector2(100, 110), &"zed_fast_dmg", DamageInfo.Creature.ZED_FAST)
	var fast_acid := _skin("zed_fast_skin_acid", "zed_fast_dead_acid", 1.0 / 9.0, 120)
	fast_acid.death_acid_puddles = 3
	fast_acid.death_acid_delay = 0.2
	fast_acid.acid_trail_interval = 0.5
	fast.skins = [_skin("zed_fast_skin_1", "zed_fast_dead_1", 1.0 / 3.0), _skin("zed_fast_skin_2", "zed_fast_dead_2", 1.0 / 3.0),
		_skin("zed_fast_skin_3", "zed_fast_dead_3", 2.0 / 9.0), fast_acid]
	fast.drop_items = PackedInt32Array(DROP_FAST)
	fast.drop_chance = 2.0 / 7.0
	types[&"zed_fast"] = fast

	var buried := _zombie(&"zed_buried", 60, Vector2(90, 110), Vector2(90, 110), &"zed_dmg", DamageInfo.Creature.ZED_NORMAL)
	buried.skins = [_skin("zed_buried_skin", "zed_buried_dead", 1.0)]
	buried.starts_hidden = true
	buried.hidden_frames = load(FRAMES % "zed_buried_hidden")
	buried.drop_items = PackedInt32Array(DROP_NORMAL)
	buried.drop_chance = 2.0 / 7.0
	types[&"zed_buried"] = buried

	var shooter := _shooter(&"zed_shooter")
	var pistol := _skin("zed_shooter_skin_pistol", "zed_shooter_dead_pistol", 3.0, 125)
	pistol.weapons = [_weapon(192, 1.2, 1, 0.0, 1, 18.0, 20.0, 7, 9), _weapon(191, 1.2, 1, 0.0, 1, 18.0, 20.0, 3, 9),
		_weapon(193, 1.2, 1, 0.0, 1, 18.0, 20.0, 9, 4)]
	var rifle := _skin("zed_shooter_skin_rifle", "zed_shooter_dead_rifle", 1.0, 175)
	rifle.weapons = [_weapon(167, 2.0, 3, 0.1, 1, 20.0, 30.0, 15, 0), _weapon(169, 2.0, 3, 0.1, 1, 22.0, 30.0, 15, 0),
		_weapon(168, 2.5, 3, 0.12, 1, 22.0, 30.0, 15, 3), _weapon(176, 2.0, 3, 0.12, 1, 22.0, 30.0, 15, 1),
		_weapon(179, 2.0, 3, 0.09, 1, 18.0, 30.0, 15, 4), _weapon(188, 2.0, 3, 0.1, 1, 18.0, 30.0, 15, 9),
		_weapon(180, 2.0, 1, 0.0, 5, 18.0, 30.0, 3, 7)]
	shooter.skins = [pistol, rifle]
	types[&"zed_shooter"] = shooter
	var puncher := _shooter(&"zed_shooter_puncher")
	var puncher_skin := _skin("zed_shooter_skin_puncher", "zed_shooter_dead_puncher", 1.0, 100)
	puncher_skin.weapons = [_weapon(197, 1.2, 1, 0.0, 1, 18.0, 20.0, 8, 5)]
	puncher.skins = [puncher_skin]
	types[&"zed_shooter_puncher"] = puncher

	var screamer := CreatureResource.new()
	screamer.id = &"zed_screamer"
	screamer.behavior = CreatureResource.Behavior.SCREAMER
	screamer.max_health = 50
	screamer.chase_speed = Vector2(30, 40)
	screamer.walk_speed = Vector2(30, 40)
	screamer.walk_seconds = 1.0
	screamer.walk_timer_choices = PackedFloat32Array([4.0, 5.0, 6.0])
	screamer.walk_chance = 1.0
	screamer.detection_radius = 400.0
	screamer.spot_noise_radius = 0.0
	screamer.damage_key = &""
	screamer.takes_headshots = false
	screamer.scream_noise_radius = 1700.0
	screamer.counts_as_zombie_kill = false
	screamer.skins = [_skin("zed_screamer_skin", "zed_screamer_dead", 1.0)]
	types[&"zed_screamer"] = screamer

	var tank := CreatureResource.new()
	tank.id = &"zed_tank"
	tank.behavior = CreatureResource.Behavior.TANK
	tank.max_health = 1000
	tank.chase_speed = Vector2(110, 110)
	tank.walk_timer_choices = PackedFloat32Array()
	tank.detection_radius = 400.0
	tank.spot_noise_radius = 0.0
	tank.damage_key = &"zed_dmg"
	tank.damage_multiplier = 2.0
	tank.contact_damage_multiplier = 1.0
	tank.damage_creature = DamageInfo.Creature.ZED_NORMAL
	tank.charge_speed = 200.0
	tank.charge_seconds = 2.0
	tank.charge_windup = 1.5
	tank.stun_seconds = 3.0
	tank.charge_chance = 0.1
	tank.counts_as_zombie_kill = false
	tank.skins = [_skin("zed_tank_skin", "zed_tank_dead", 1.0)]
	tank.drop_items = PackedInt32Array(DROP_TANK)
	tank.drop_chance = 1.0
	tank.drop_max_distance = INF
	types[&"zed_tank"] = tank

	var wolf := CreatureResource.new()
	wolf.id = &"wolf"
	wolf.faction = CreatureResource.Faction.ANIMAL
	wolf.behavior = CreatureResource.Behavior.WOLF
	wolf.max_health = 50
	wolf.chase_speed = Vector2(90, 110)
	wolf.walk_timer_choices = PackedFloat32Array()
	wolf.alert_jitter = 100.0
	wolf.detection_radius = 335.0
	wolf.spot_noise_radius = 0.0
	wolf.damage_key = &"wolf_dmg"
	wolf.damage_creature = DamageInfo.Creature.WOLF
	wolf.attack_interval = 1.5
	wolf.takes_headshots = false
	wolf.counts_as_zombie_kill = false
	wolf.skins = [_skin("wolf_skin", "wolf_dead", 1.0)]
	types[&"wolf"] = wolf

	types[&"deer"] = _prey(&"deer", 75, Vector2(110, 130), 300.0, "deer_skin", "deer_dead")
	types[&"rabbit"] = _prey(&"rabbit", 15, Vector2(180, 200), 250.0, "rabbit_skin", "rabbit_dead")

	var crow := CreatureResource.new()
	crow.id = &"crow"
	crow.faction = CreatureResource.Faction.ANIMAL
	crow.behavior = CreatureResource.Behavior.CROW
	crow.max_health = 1
	crow.walk_timer_choices = PackedFloat32Array()
	crow.hearing_margin = 300.0
	crow.spot_noise_radius = 0.0
	crow.damage_key = &""
	crow.takes_headshots = false
	crow.counts_as_zombie_kill = false
	crow.skins = [_skin("crow_skin", "", 1.0)]
	types[&"crow"] = crow

	for id in types:
		var path := RES_DIR + String(id) + ".tres"
		var authored := load(path) as CreatureResource
		if authored == null or authored.scene == null:
			_errors += 1
			push_error("缺少生物场景配置 " + path)
			continue
		for property in [&"scene", &"collides_at_spawn", &"distance_recyclable", &"recycle_distance",
				&"spotted_sound", &"attack_sound", &"contact_hit_sound", &"damaged_sound", &"death_sound", &"takeoff_sound"]:
			types[id].set(property, authored.get(property))
		_save(types[id], path)
		types[id] = load(RES_DIR + String(id) + ".tres")
	return types

func _shooter(id: StringName) -> ShooterResource:
	var shooter := ShooterResource.new()
	shooter.id = id
	shooter.behavior = CreatureResource.Behavior.SHOOTER
	shooter.max_health = 125
	shooter.chase_speed = Vector2(20, 30)
	shooter.alert_speed = Vector2(20, 30)
	shooter.detection_radius = 350.0
	shooter.damage_key = &""
	shooter.drop_max_distance = INF
	return shooter

func _prey(id: StringName, health: int, speed: Vector2, sight: float, skin_name: String, corpse_name: String) -> CreatureResource:
	var prey := CreatureResource.new()
	prey.id = id
	prey.faction = CreatureResource.Faction.ANIMAL
	prey.behavior = CreatureResource.Behavior.PREY
	prey.max_health = health
	prey.chase_speed = speed
	prey.walk_timer_choices = PackedFloat32Array()
	prey.detection_radius = sight
	prey.spot_noise_radius = 0.0
	prey.damage_key = &""
	prey.takes_headshots = false
	prey.counts_as_zombie_kill = false
	prey.flee_seconds = 2.0
	prey.skins = [_skin(skin_name, corpse_name, 1.0)]
	return prey


func _option(creature: CreatureResource, weight: float, min_level := 0, fallback: CreatureResource = null) -> SpawnOption:
	var option := SpawnOption.new()
	option.creature = creature
	option.weight = weight
	option.min_level = min_level
	option.fallback = fallback
	return option

func _rule(frame: int, subtype: int, mode: SpawnRule.Count, count: int, options: Array) -> SpawnRule:
	var rule := SpawnRule.new()
	rule.frame = frame
	rule.subtype = subtype
	rule.count_mode = mode
	rule.count = count
	rule.options.assign(options)
	return rule

func _build_spawn_table(t: Dictionary) -> void:
	var table := SpawnTable.new()
	var per_base := SpawnRule.Count.ZED_PER_BASE
	var fixed := SpawnRule.Count.FIXED
	table.rules.append(_rule(0, 0, per_base, 0, [
		_option(t[&"zed_screamer"], 1.0 / 30.0), _option(t[&"zed_shooter_puncher"], 1.0 / 30.0),
		_option(t[&"zed_normal"], 14.0 / 15.0 * 0.75),
		_option(t[&"zed_tank"], 14.0 / 15.0 * 0.25 / 50.0, 2, t[&"zed_fast"]),
		_option(t[&"zed_fast"], 14.0 / 15.0 * 0.25 * 49.0 / 50.0)]))
	table.rules.append(_rule(1, 0, per_base, 0, [_option(t[&"zed_shooter"], 1.0 / 15.0), _option(t[&"zed_army"], 14.0 / 15.0)]))
	table.rules.append(_rule(1, 1, per_base, 0, [_option(t[&"zed_shooter"], 0.1),
		_option(t[&"zed_tank"], 0.9 / 30.0, 2, t[&"zed_army"]), _option(t[&"zed_army"], 0.9 * 29.0 / 30.0)]))
	table.rules.append(_rule(1, 2, per_base, 3, [_option(t[&"zed_shooter"], 0.2), _option(t[&"zed_army"], 0.8)]))
	table.rules.append(_rule(3, 0, fixed, 5, [_option(t[&"wolf"], 1.0)]))
	table.rules.append(_rule(4, 0, fixed, 1, [_option(t[&"deer"], 1.0)]))
	table.rules.append(_rule(6, 0, fixed, 1, [_option(t[&"rabbit"], 1.0)]))
	var horde := _rule(5, 0, fixed, 10, [_option(t[&"zed_normal"], 1.0)])
	horde.requires_hordes = true
	horde.persistent = true
	horde.idle_walk = false
	table.rules.append(horde)
	for entry in [[1, 3, &"zed_shooter", 300.0], [2, 5, &"zed_army", 300.0], [3, 1, &"zed_tank", 50.0]]:
		var rule := _rule(7, entry[0], fixed, entry[1], [_option(t[entry[2]], 1.0)])
		rule.spread = entry[3]
		rule.one_shot = true
		rule.persistent = true
		table.rules.append(rule)
	for entry in [[1, 3, &"zed_shooter"], [2, 5, &"zed_army"], [3, 7, &"zed_fast"], [4, 10, &"zed_normal"], [5, 10, &"zed_normal"]]:
		var rule := _rule(8, entry[0], fixed, entry[1], [_option(t[entry[2]], 1.0)])
		rule.spread_mode = SpawnRule.Spread.CORNERS
		rule.spread = 750.0
		rule.one_shot = true
		rule.persistent = true
		rule.idle_walk = entry[2] != &"zed_normal"
		table.rules.append(rule)
	table.rules.append(_rule(9, 0, per_base, 0, [_option(t[&"zed_shooter"], 1.0)]))
	_save(table, "res://creature/spawn_tables.tres")
