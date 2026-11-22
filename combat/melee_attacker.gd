class_name MeleeAttacker
extends Node2D


signal swung(critical: bool)
signal target_hit(target: Node, info: DamageInfo)
signal obstacle_hit(position: Vector2)

const FIST_BASE := 10.0
const SWING_SPEED := 100.0
const SWING_LIFETIME := 0.2
const FIST_JITTER := 5
const FIST_CRIT_PERCENT := 10.0
const FIST_COOLDOWN := 0.5
const BROKEN_WEAPON_BASE := 15.0
const OBSTACLE_WEAR := 1.0
const PUNCHER_CRIT_BONUS := 10.0

var rng := RandomNumberGenerator.new()
var cooldown_remaining := 0.0
var _swing_time := -1.0
var _direction := Vector2.RIGHT
var _origin := Vector2.ZERO
var _base := 0.0
var _critical := false
var _weapon: DurabilityItem
var _weapon_id := DamageInfo.NO_WEAPON_ID
@onready var hit_cast: ShapeCast2D = $HitCast

func _ready() -> void:
	_origin = position
	hit_cast.collision_mask = PhysicsLayers.ENEMY | PhysicsLayers.WORLD
	if get_parent() is CollisionObject2D:
		hit_cast.add_exception(get_parent())

func is_swinging() -> bool:
	return _swing_time >= 0.0

func can_swing() -> bool:
	return cooldown_remaining <= 0.0 and not is_swinging()

## The equipped melee weapon or knife; null means fists.
func held_weapon() -> DurabilityItem:
	var player := get_parent() as Player
	if player == null or not is_instance_valid(player.inventory):
		return null
	var item := player.inventory.equipment_slots[PlayerInventory.EquipmentType.MELEE_WEAPON]
	if Item.is_live(item) and item.resource is MeleeWeaponResource:
		return item
	return null

func swing(direction: Vector2) -> bool:
	if not can_swing():
		return false
	_weapon = held_weapon()
	_weapon_id = _weapon.get_item_id() if _weapon != null else DamageInfo.NO_WEAPON_ID
	var crit_percent := critical_percent()
	var cooldown := FIST_COOLDOWN
	if _weapon != null:
		var resource := _weapon.resource as MeleeWeaponResource
		_base = resource.base_damage()
		cooldown = resource.attack_rate
	else:
		_base = FIST_BASE + rng.randi_range(-FIST_JITTER, FIST_JITTER)
	_critical = CombatRules.roll_percent_at_most(crit_percent, rng)
	if _critical:
		_base *= 2.0
	if _weapon != null and _weapon.durability <= 0.0:
		_base = BROKEN_WEAPON_BASE
	cooldown_remaining = cooldown
	_direction = direction.normalized() if direction != Vector2.ZERO else Vector2.RIGHT
	rotation = _direction.angle()
	position = _origin
	_swing_time = 0.0
	swung.emit(_critical)
	return true

func critical_percent() -> float:
	var weapon := held_weapon()
	var percent: float = weapon.resource.crit_chance * 100.0 if weapon != null else FIST_CRIT_PERCENT
	var player := get_parent() as Player
	if player != null and player.progression.has_perk(&"meleeatk"):
		percent += PUNCHER_CRIT_BONUS
	return percent

func _physics_process(delta: float) -> void:
	step(delta)

func step(delta: float) -> void:
	cooldown_remaining = maxf(0.0, cooldown_remaining - delta)
	if not is_swinging():
		return
	_resolve_overlaps()
	if not is_swinging():
		return
	_swing_time += delta
	if _swing_time > SWING_LIFETIME:
		_end_swing()
	else:
		position = _origin + _direction * SWING_SPEED * _swing_time

## Force an immediate cast because Area2D overlap information updates only on physics steps.
func _resolve_overlaps() -> void:
	if not is_inside_tree():
		return
	hit_cast.force_shapecast_update()
	var enemies: Array[Node2D] = []
	var obstacle: Node2D = null
	for index in range(hit_cast.get_collision_count()):
		var body := hit_cast.get_collider(index)
		if not body is CollisionObject2D or body.is_queued_for_deletion():
			continue
		if (body.collision_layer & PhysicsLayers.ENEMY or (body.collision_layer & PhysicsLayers.WORLD \
				and body.is_in_group(&"drivable_vehicle"))) and body.has_method(&"take_damage"):
			enemies.append(body)
		elif body.collision_layer & PhysicsLayers.WORLD and obstacle == null:
			obstacle = body
	if not enemies.is_empty():
		strike(enemies[rng.randi_range(0, enemies.size() - 1)])
	elif obstacle != null:
		strike_obstacle()

## Resolves the active swing against one enemy and ends it.
func strike(target: Node) -> DamageInfo:
	if not is_swinging() or not is_instance_valid(target):
		return null
	var info := DamageInfo.new(CombatRules.roll_hit_damage(_base, rng), DamageInfo.Source.MELEE, get_parent(), _critical)
	info.weapon_id = _weapon_id
	target.take_damage(info)
	if is_instance_valid(_weapon):
		_weapon.wear_once()
	target_hit.emit(target, info)
	_end_swing()
	return info

func strike_obstacle() -> void:
	if not is_swinging():
		return
	if is_instance_valid(_weapon):
		_weapon.wear(OBSTACLE_WEAR)
	obstacle_hit.emit(global_position)
	_end_swing()

func _end_swing() -> void:
	_swing_time = -1.0
	_weapon = null
	position = _origin
