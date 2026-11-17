extends Node

const STRUCTURES := ["res://deploy/fence_h.tscn", "res://deploy/fence_v.tscn",
	"res://environment/objects/barricade_h.tscn", "res://environment/objects/barricade_v.tscn",
	"res://deploy/tent.tscn"]
const DAMAGE_SEEDS := [104729, 1, 99991]
const NEAR_HEADSHOT_PERCENT := 20.0
const HEADSHOT_DAMAGE_MULTIPLIER := 3.0
const BODY_HIT_EFFECT_FRAMES := 9
# Named player weapons: [ammo resource, raw pellet damage, pellet count, hands slot].
const PLAYER_GUNS := {
	"ak-74": ["5.45x39_ammo", 25.0, 1, PlayerInventory.EquipmentType.MAIN_WEAPON],
	"fnx-45": [".45_acp_ammo", 20.0, 1, PlayerInventory.EquipmentType.PISTOL],
	"remington_870": ["12cal_ammo", 20.0, 5, PlayerInventory.EquipmentType.MAIN_WEAPON],
}
# Each named weapon maps to [project item id, raw pellet damage, pellet count].
const SHOOTER_WEAPONS := {
	"FNX45": [192, 18.0, 1], "Kolt1911": [191, 18.0, 1], "Glock": [193, 18.0, 1],
	"AK74": [167, 20.0, 1], "AKS74U": [169, 22.0, 1], "AKM": [168, 22.0, 1],
	"M4_Carbine": [176, 22.0, 1], "MP5K": [179, 18.0, 1], "UMP45": [188, 18.0, 1],
	"Remington870": [180, 18.0, 5],
}

var _suite: Node
var _host: Node2D:
	get: return _suite._host

class MovingStructure:
	extends CharacterBody2D
	var structure_health := StructureHealth.new()
	func take_damage(info: DamageInfo) -> void:
		structure_health.take_damage(info)

func register(suite: Node) -> void:
	_suite = suite
	for bow in ["improvised_bow", "crossbow"]:
		for ammo in ["crafted_arrow", "composite_arrow"]:
			for path in STRUCTURES + ["moving_structure"]:
				for seed_value in DAMAGE_SEEDS:
					for lethal in [false, true]:
						_suite._add("projectile_arrow_%s_%s_%s_%s_%s" % [bow, ammo, path.get_file().get_basename(), lethal, seed_value],
							_arrow.bind(bow, ammo, path, lethal, seed_value))
			_suite._add("projectile_arrow_obstacle_%s_%s" % [bow, ammo], _arrow_obstacle.bind(bow, ammo))
			for seed_value in DAMAGE_SEEDS:
				_suite._add("projectile_arrow_random_%s_%s_%s" % [bow, ammo, seed_value],
					_arrow_random.bind(bow, ammo, seed_value))
	for gun in PLAYER_GUNS:
		for path in STRUCTURES + ["moving_structure", "npc"]:
			for seed_value in DAMAGE_SEEDS:
				_suite._add("projectile_gun_%s_%s_%s" % [gun, path.get_file().get_basename(), seed_value],
					_gun.bind(gun, path, seed_value))
	for weapon in SHOOTER_WEAPONS:
		for path in STRUCTURES:
			_suite._add("projectile_shooter_%s_%s" % [weapon, path.get_file().get_basename()], _shooter_hit.bind(weapon, path))
		for receiver in ["player", "player_hitbox", "npc", "dummy"]:
			_suite._add("projectile_shooter_%s_%s" % [weapon, receiver], _shooter_hit.bind(weapon, receiver))

func _check(value: bool, message: String) -> void:
	_suite._check(value, message)

func _bow(bow_name: String, ammo_name: String, seed_value := 104729) -> RangedFirer:
	var actor: Player = _suite._deployment_player()
	var bow := ItemCreator.create_from_resource(load("res://item/res/ranged_weapon/%s.tres" % bow_name)) as RangedWeapon
	_check(actor.inventory.put_to_inventory(bow), "equip the named bow in the real player inventory")
	actor.weapon_hands.set_held(PlayerInventory.EquipmentType.MAIN_WEAPON)
	var ammo := ItemCreator.create_from_resource(load("res://item/res/number_item/%s.tres" % ammo_name)) as NumberItem
	_check(bow.reload(ammo) == 1, "load one named arrow")
	var firer := actor.ranged_firer
	firer.set_physics_process(false)
	firer.muzzle.position = Vector2.ZERO
	firer.emits_noise = false
	firer.dispersion = 1.0
	firer.rng.seed = seed_value
	return firer

func _structure_target(path: String) -> Node2D:
	if path != "moving_structure":
		return _suite._structure(path)
	var target := MovingStructure.new()
	target.collision_layer = PhysicsLayers.WORLD
	target.collision_mask = 0
	target.position = Vector2(100, 0)
	target.add_to_group(&"structure")
	target.add_child(target.structure_health)
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	target.add_child(shape)
	_host.add_child(target)
	target.set_physics_process(false)
	return target

func _launch(firer: RangedFirer) -> ArrowProjectile:
	var arrows: Array[ArrowProjectile] = []
	firer.arrow_launched.connect(func(arrow): arrow.set_physics_process(false); arrows.append(arrow))
	_check(firer.fire(firer.current_weapon(), Vector2.RIGHT), "fire through the real equipped weapon")
	_check(arrows.size() == 1 and firer.current_weapon().get_round_count() == 0, "one real projectile consumes one loaded round")
	return arrows[0] if not arrows.is_empty() else null

func _arrow(bow_name: String, ammo_name: String, path: String, lethal: bool, seed_value: int) -> void:
	var target: Variant = _structure_target(path)
	var tent := path.ends_with("tent.tscn")
	var before := 300.0 if tent else 100.0
	if lethal:
		before = 1.0
		_check(target.structure_health.from_dict({"health": before}), "prepare a nearly broken structure")
	var destroyed := [0]
	target.structure_health.destroyed.connect(func(): destroyed[0] += 1)
	var firer := _bow(bow_name, ammo_name, seed_value)
	await _suite._frames(2)
	var arrow := _launch(firer)
	if arrow == null: return
	var base := 50.0 if ammo_name == "crafted_arrow" else 75.0
	arrow.step(0.4)
	_check(arrow.is_queued_for_deletion() and arrow.global_position.x < 120.0, "arrow terminates on the actual structure surface")
	var multiplier := 1.0 if tent or path == "moving_structure" else 0.5
	_check(target.structure_health.health == maxf(0.0, before - base * multiplier), "structure arrow damage uses the fixed named ammo base before structure scaling")
	_check(destroyed[0] == int(lethal), "lethal arrow destroys the structure exactly once")
	if lethal and path != "moving_structure":
		await _suite._frames(2)
		_check(target.collision_layer == 0 and target.collision_mask == 0, "arrow destruction removes physical blocking")

func _arrow_random(bow_name: String, ammo_name: String, seed_value: int) -> void:
	var target: Variant = _suite._npc(Vector2(100, 0))
	var firer := _bow(bow_name, ammo_name, seed_value)
	await _suite._frames(2)
	var arrow := _launch(firer)
	if arrow == null: return
	var expected_rng := RandomNumberGenerator.new()
	expected_rng.state = firer.rng.state
	var base := 50.0 if ammo_name == "crafted_arrow" else 75.0
	var expected := roundf(base + expected_rng.randf_range(-base / 4.0, base / 4.0))
	arrow.step(0.4)
	_check(target.infos.size() == 1, "arrow hits the nonstructure receiver")
	if target.infos.size() == 1:
		_check(target.infos[0].amount == expected, "nonstructure arrows retain their independent random damage")

func _gun(gun_name: String, path: String, seed_value: int) -> void:
	var target: Variant = _suite._npc(Vector2(100, 0)) if path == "npc" else _structure_target(path)
	var actor: Player = _suite._deployment_player()
	var weapon := ItemCreator.create_from_resource(load("res://item/res/ranged_weapon/%s.tres" % gun_name)) as RangedWeapon
	var data: Array = PLAYER_GUNS[gun_name]
	_check(actor.inventory.put_to_inventory(weapon), "equip the named gun in the real player inventory")
	actor.weapon_hands.set_held(data[3])
	var ammo := ItemCreator.create_from_resource(load("res://item/res/number_item/%s.tres" % data[0])) as NumberItem
	ammo.number = 1
	_check(weapon.reload(ammo) == 1, "load one named firearm round")
	var firer := actor.ranged_firer
	firer.set_physics_process(false)
	firer.muzzle.position = Vector2.ZERO
	firer.emits_noise = false
	firer.dispersion = 0.0
	firer.rng.seed = seed_value
	_check(firer.roll_damage_spread, "real player firer keeps its normal random damage setting")
	var infos: Array[DamageInfo] = []
	firer.target_hit.connect(func(receiver, info):
		_check(receiver == target, "gun resolves the actual damage receiver")
		infos.append(info))
	await _suite._frames(2)
	var expected_rng := RandomNumberGenerator.new()
	expected_rng.state = firer.rng.state
	var amounts: Array[float] = []
	var headshots: Array[bool] = []
	var bonuses: Array[float] = []
	for pellet in range(data[2]):
		expected_rng.randf_range(0.0, 0.0)
		amounts.append(roundf(data[1] + expected_rng.randf_range(-data[1] / 4.0, data[1] / 4.0)) if path == "npc" else data[1])
		var headshot: bool = path == "npc" and data[2] == 1 and roundi(expected_rng.randf() * 100.0) < NEAR_HEADSHOT_PERCENT
		headshots.append(headshot)
		bonuses.append((data[1] + expected_rng.randf_range(-data[1] / 4.0, data[1] / 4.0)) * HEADSHOT_DAMAGE_MULTIPLIER if headshot else 0.0)
		# Each hitscan also selects a body-hit frame before the next pellet rolls damage.
		expected_rng.randi_range(0, BODY_HIT_EFFECT_FRAMES - 1)
	_check(firer.fire(firer.current_weapon(), Vector2.RIGHT), "fire the real equipped firearm")
	_check(weapon.get_round_count() == 0 and infos.size() == data[2], "one round produces every expected real pellet")
	for pellet in range(mini(infos.size(), amounts.size())):
		_check(infos[pellet].amount == amounts[pellet], "gun target classification preserves fixed structure and random nonstructure damage")
		_check(infos[pellet].is_crit == headshots[pellet] and infos[pellet].headshot_bonus == bonuses[pellet],
			"structures skip headshot rolls while nonstructure precise shots retain their independent headshot rolls")
	if path != "npc":
		var tent := path.ends_with("tent.tscn")
		var multiplier := 1.0 if tent or path == "moving_structure" else 0.5
		_check(target.structure_health.health == (300.0 if tent else 100.0) - data[1] * data[2] * multiplier,
			"all structures apply only their multiplier to fixed player pellet damage")

func _arrow_obstacle(bow_name: String, ammo_name: String) -> void:
	var obstacle: StaticBody2D = _suite.WorldObstacle.new()
	obstacle.collision_layer = PhysicsLayers.WORLD
	obstacle.position = Vector2(100, 0)
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	obstacle.add_child(shape)
	_host.add_child(obstacle)
	var firer := _bow(bow_name, ammo_name)
	await _suite._frames(2)
	var arrow := _launch(firer)
	if arrow == null: return
	arrow.step(0.4)
	_check(arrow.is_queued_for_deletion() and obstacle.hit_count == 0, "ordinary world obstacle stops arrows without accepting damage")

func _shooter(weapon_name: String) -> CreatureBody:
	var data := load("res://creature/resources/zed_shooter.tres") as ShooterResource
	var expected: Array = SHOOTER_WEAPONS[weapon_name]
	var actor: CreatureBody
	for seed_value in range(1, 512):
		var candidate := data.scene.instantiate() as CreatureBody
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		candidate.setup(data, rng)
		if candidate.weapon.weapon_item_id == expected[0]:
			actor = candidate
			break
		candidate.free()
	_check(actor != null, "real shooter setup selects the named project weapon")
	if actor == null: return null
	_host.add_child(actor)
	actor.can_wander = false
	actor.set_physics_process(false)
	actor.firer.muzzle.position = Vector2.ZERO
	_check(actor.weapon.bullet_damage == expected[1] and actor.weapon.pellets == expected[2], "real shooter weapon matches independent raw damage and pellet count")
	_check(actor.firer.damage_offset == -5.0, "real shooter configures the player-only reduction")
	return actor

func _shooter_hit(weapon_name: String, receiver_kind: String) -> void:
	var actor := _shooter(weapon_name)
	if actor == null: return
	var receiver: Node2D
	var target: DestructibleStructure
	var infos: Array[DamageInfo] = []
	if receiver_kind.begins_with("res://"):
		target = _suite._structure(receiver_kind)
		receiver = target
	elif receiver_kind in ["player", "player_hitbox"]:
		receiver = _suite._deployment_player()
		receiver.position = Vector2(100, 0)
		if receiver_kind == "player_hitbox":
			receiver.collision_layer = 0
			receiver.add_child(BulletHitbox.new(receiver))
	elif receiver_kind == "npc":
		receiver = _suite._npc(Vector2(100, 0))
		receiver.collision_layer = PhysicsLayers.PLAYER
	else:
		receiver = load("res://combat/dummy.tscn").instantiate()
		receiver.position = Vector2(100, 0)
		receiver.collision_layer = PhysicsLayers.PLAYER
		_host.add_child(receiver)
	actor.firer.target_hit.connect(func(_target, info): infos.append(info))
	await _suite._frames(2)
	var expected: Array = SHOOTER_WEAPONS[weapon_name]
	_check(actor.firer.fire_fixed(Vector2.RIGHT, actor.weapon.bullet_damage, 0.0, actor.weapon.pellets) == expected[2], "every actual shooter pellet reaches its damage receiver")
	_check(infos.size() == expected[2], "all pellets publish hit information")
	for info in infos:
		_check(info.amount == expected[1] - (5.0 if receiver is Player else 0.0), "only a player receiver gets the shooter damage reduction")
	if target != null:
		var tent := receiver_kind.ends_with("tent.tscn")
		_check(target.structure_health.health == (300.0 if tent else 100.0) - expected[1] * expected[2] * (1.0 if tent else 0.5), "real shooter damages all structures with full raw pellet damage before structure scaling")
