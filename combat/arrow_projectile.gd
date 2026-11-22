class_name ArrowProjectile
extends Sprite2D


signal finished(position: Vector2, recovered: Item)

const ENEMY_LAYER := 1 << 3
const WORLD_LAYER := 1 << 1

var attacker: Node
var weapon_id := DamageInfo.NO_WEAPON_ID
var target_layers := ENEMY_LAYER
var travelled := 0.0
var item_type: NumberItemResource
var base_damage := 0.0
var speed := 0.0
var recover_chance := 0.0
var precise := false
var headshot_chance_bonus := 0.0
var rng: RandomNumberGenerator
var _direction := Vector2.RIGHT
var _done := false

func launch(firer: RangedFirer, origin: Vector2, angle: float, arrow_type: NumberItemResource, base: float,
		arrow_speed: float, recover: float, is_precise: bool, firing_weapon_id: int = DamageInfo.NO_WEAPON_ID) -> void:
	attacker = firer.get_parent()
	target_layers = firer.target_layers
	rng = firer.rng
	item_type = arrow_type
	base_damage = base
	speed = arrow_speed
	recover_chance = recover
	precise = is_precise
	var weapon := firer.current_weapon()
	weapon_id = weapon.get_item_id() if weapon != null else DamageInfo.NO_WEAPON_ID
	if firing_weapon_id != DamageInfo.NO_WEAPON_ID:
		weapon_id = firing_weapon_id
	headshot_chance_bonus = firer.headshot_chance_bonus(weapon.get_resource() if weapon != null else null)
	texture = item_type.ammo.texture
	global_position = origin
	rotation = angle
	_direction = Vector2.RIGHT.rotated(angle)

func _physics_process(delta: float) -> void:
	step(delta)

func step(delta: float) -> void:
	if _done or delta <= 0.0 or not is_inside_tree():
		return
	var distance := minf(speed * delta, CombatRules.PROJECTILE_RANGE - travelled)
	var target := global_position + _direction * distance
	var query := PhysicsRayQueryParameters2D.create(global_position, target, target_layers | WORLD_LAYER)
	query.collide_with_areas = true
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		global_position = target
		travelled += distance
		if travelled >= CombatRules.PROJECTILE_RANGE - 0.001:
			_finish()
		return
	travelled += global_position.distance_to(hit.position)
	global_position = hit.position
	var collider: Object = hit.collider
	var receiver := ProjectileHit.resolve(collider, target_layers)
	if receiver != null:
		var structure := receiver.is_in_group(&"structure")
		var amount := base_damage if structure else float(CombatRules.roll_hit_damage(base_damage, rng))
		var headshot := not structure and precise and CombatRules.roll_percent_below(CombatRules.headshot_chance(travelled, headshot_chance_bonus), rng)
		var info := DamageInfo.new(amount, DamageInfo.Source.BULLET, attacker if is_instance_valid(attacker) else null, headshot)
		info.weapon_id = weapon_id
		if headshot:
			info.headshot_bonus = CombatRules.roll_headshot_bonus(base_damage, rng)
		ProjectileHit.deliver(receiver, info)
	_finish()

func _finish() -> void:
	_done = true
	var recovered: Item = null
	var service := LootProvider.service_for(self)
	if rng.randf() < recover_chance and service != null:
		recovered = WorldItem.data_of(service.spawn_item_at(global_position, item_type.id, self, rng, false))
	finished.emit(global_position, recovered)
	queue_free()
