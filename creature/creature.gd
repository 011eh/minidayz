class_name CreatureBody
extends CharacterBody2D

## Creature resources supply numbers; family scenes and their states own behavior decisions.

signal died(creature: CreatureBody, killer: Node)
signal damaged(info: DamageInfo, health_lost: float)
signal player_hit(info: DamageInfo)
signal noise_heard(position: Vector2)
signal engaged(creature: CreatureBody)
signal disengaged(creature: CreatureBody)

const THINK_INTERVAL := 1.0
const HIDDEN_CHECK_INTERVAL := 3.0
const CROW_CHECK_INTERVAL := 4.0
## Contact = the 30×30 skin overlapping the player body; 22 px between centres approximates that.
const CONTACT_DISTANCE := 22.0
const HIT_STAGGER_SECONDS := 1.0
## Unstuck rule: when moving below a quarter of the intended speed for 1 s, follow the wall tangent for 0.5 s.
const STUCK_PROGRESS := 0.25
const STUCK_SECONDS := 1.0
const UNSTUCK_SECONDS := 0.5
const SIGHT_ACTIVE_RADIUS := 1500.0
const NIGHT_DETECTION_RADIUS := 175.0
const DROP_OFFSET := Vector2(0, 15)
## Shooters aim at the centre of the target's BulletHitbox (the player's sprite centre).
const TARGET_BODY_OFFSET := Vector2(0, -14)
const EYE_OFFSET := Vector2(0, -10)
const CORPSE_SCENE := preload("res://creature/creature_corpse.tscn")
const ACID_SCENE := preload("res://creature/acid_puddle.tscn")

@export var resource: CreatureResource
@export var can_wander := true

@onready var status: CharacterStatus = $Status
@onready var sprite: AnimatedSprite2D = $Sprite
@onready var state_machine: CreatureStateMachine = $StateMachine
@onready var body_shape: CollisionShape2D = $CollisionShape2D

var rng := RandomNumberGenerator.new()
var skin: CreatureSkin
var target: Node2D
## Spawn bookkeeping set by CreatureSpawner: home marker and whether distance recycling skips it.
var home: ZombieSpawnPoint
var persistent := false
var chase_speed := 0.0
var walk_speed := 0.0
var alert_speed := 0.0
var facing := Vector2.DOWN
var is_dead := false
var target_visible := false
var is_engaged := false
var weapon: ShooterWeapon
var firer: RangedFirer
## Seconds spent below the stuck threshold while chasing (pathing statistics).
var stuck_seconds_total := 0.0
var unstuck_count := 0

var _think_left := 0.0
var _acid_trail_left := 0.0
var _blocked_for := 0.0
var _unstuck_left := 0.0
var _unstuck_direction := Vector2.ZERO
var _bus: NoiseBus
var spawner: CreatureSpawner
var _held_item: RangedWeapon
var _lethal_attacker: Node
var lethal_hit: DamageInfo
var _voices: CreatureVoices
var _structure_contacts: Dictionary = {}
var speed_modifiers: SpeedModifiers

## Call before adding to the tree: picks the skin, speeds and shooter weapon with `seed_rng`.
func setup(creature_resource: CreatureResource, seed_rng: RandomNumberGenerator = null) -> void:
	resource = creature_resource
	if seed_rng != null:
		rng.seed = seed_rng.randi()
	skin = resource.pick_skin(rng)
	chase_speed = resource.roll_speed(resource.chase_speed, rng)
	walk_speed = resource.roll_speed(resource.walk_speed, rng)
	alert_speed = resource.roll_speed(resource.alert_speed, rng)
	if resource is ShooterResource:
		weapon = (resource as ShooterResource).pick_weapon(skin, rng)
	facing = Vector2.RIGHT.rotated(rng.randf() * TAU)

func _ready() -> void:
	if resource == null:
		push_error("Creature 缺少 CreatureResource")
		return
	speed_modifiers = SpeedModifiers.new()
	speed_modifiers.name = &"SpeedModifiers"
	add_child(speed_modifiers)
	if skin == null and chase_speed == 0.0:
		setup(resource)
	add_to_group(&"creatures")
	add_to_group(&"zombies" if resource.faction == CreatureResource.Faction.ZOMBIE else &"animals")
	status.max_health = skin.max_health if skin != null and skin.max_health > 0 else resource.max_health
	status.health = status.max_health
	status.speed = int(chase_speed)
	status.died.connect(_on_status_died)
	collision_mask = PhysicsLayers.WORLD
	if skin != null and skin.frames != null:
		sprite.sprite_frames = skin.frames
	_acid_trail_left = skin.acid_trail_interval if skin != null else 0.0
	if weapon != null:
		_attach_firer()
	if target == null:
		target = find_player()
	state_machine.set_state(state_machine.initial_state)
	update_animation()

## Connected on every tree entry: a World that leaves and re-enters the tree keeps its creatures hearing.
func _enter_tree() -> void:
	_connect_bus()
	if is_instance_valid(_voices):
		_voices.register(self)

func _connect_bus() -> void:
	if is_instance_valid(_bus) and not _bus.noise_emitted.is_connected(_on_noise):
		_bus.noise_emitted.connect(_on_noise)

func _exit_tree() -> void:
	_structure_contacts.clear()
	_disconnect_bus()
	if is_instance_valid(_voices):
		_voices.unregister(self)

func _disconnect_bus() -> void:
	if is_instance_valid(_bus) and _bus.noise_emitted.is_connected(_on_noise):
		_bus.noise_emitted.disconnect(_on_noise)

func bind_services(owner_spawner: CreatureSpawner, noise_bus: NoiseBus, voices: CreatureVoices = null) -> void:
	_disconnect_bus()
	if is_instance_valid(_voices):
		_voices.unregister(self)
	spawner = owner_spawner
	_bus = noise_bus
	_voices = voices if voices != null else owner_spawner.voices if is_instance_valid(owner_spawner) else null
	if is_inside_tree():
		_connect_bus()
		if is_instance_valid(_voices):
			_voices.register(self)


func _physics_process(delta: float) -> void:
	step(delta)

## Advances perception, the current state and timers by `delta`; tests call it directly.
func step(delta: float) -> void:
	if is_dead or resource == null or not is_finite(delta) or delta <= 0.0:
		return
	speed_modifiers.advance(delta)
	if target != null and not is_instance_valid(target):
		target = null
	_think_left -= delta
	if target == null and _think_left <= 0.0:
		target = find_player()
	if _think_left <= 0.0:
		_think_left += (state_machine.current as CreatureState).think_interval()
		_think()
	state_machine.tick(delta)
	if is_dead:
		return
	if skin != null and skin.acid_trail_interval > 0.0:
		_acid_trail_left -= delta
		if _acid_trail_left <= 0.0:
			_acid_trail_left += skin.acid_trail_interval
			_spawn_acid(global_position + DROP_OFFSET, AcidPuddle.TRAIL_SCALE, AcidPuddle.TRAIL_SECONDS)
	update_animation()

func current_state_name() -> StringName:
	return state_machine.current_name()

# ---------- perception ----------

func _think() -> void:
	var radius := spawner.perception_radius_for(self, target) if is_instance_valid(spawner) else resource.detection_radius
	target_visible = can_see_target(radius)
	state_machine.on_think()

func announce_target() -> void:
	play_sound(resource.spotted_sound, CreatureVoices.Priority.SPOTTED)
	if resource.spot_noise_radius > 0.0 and target != null and _bus != null:
		_bus.emit_noise(target.global_position, resource.spot_noise_radius)

## Runs the next perception check on the following step (after emerging from the ground).
func reset_think() -> void:
	_think_left = 0.0

func set_engaged(value: bool) -> void:
	if is_engaged == value:
		return
	is_engaged = value
	if value:
		engaged.emit(self)
	else:
		disengaged.emit(self)

func distance_to_target() -> float:
	return global_position.distance_to(target.global_position) if target != null else INF

func touching_target() -> bool:
	return target != null and distance_to_target() <= CONTACT_DISTANCE

## Family perception inside `range_px`, blocked by world entities (layer 2).
func can_see_target(range_px: float) -> bool:
	if target == null or not is_inside_tree() or not target.is_inside_tree():
		return false
	if distance_to_target() > minf(range_px, SIGHT_ACTIVE_RADIUS):
		return false
	if resource.behavior in [CreatureResource.Behavior.ZOMBIE_MELEE, CreatureResource.Behavior.SHOOTER] \
			and TimeSystem.is_night() and distance_to_target() > NIGHT_DETECTION_RADIUS:
		var probe: HeatProbe = target.status.heat_probe if target is Player else null
		if probe == null or not probe.is_illuminated():
			return false
	return has_clear_line_to(target.global_position)

func has_clear_line_to(point: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(global_position + EYE_OFFSET, point + EYE_OFFSET, PhysicsLayers.WORLD, [get_rid()])
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()

func _on_noise(position: Vector2, radius: float) -> void:
	if is_dead or not is_inside_tree() or global_position.distance_to(position) > radius + resource.hearing_margin:
		return
	noise_heard.emit(position)
	state_machine.on_noise(position)

func emit_noise(position: Vector2, radius: float) -> void:
	if is_instance_valid(_bus):
		_bus.emit_noise(position, radius)

func jitter(amount: float) -> Vector2:
	return Vector2(rng.randf_range(-amount, amount), rng.randf_range(-amount, amount))

# ---------- actions used by states ----------

func face(direction: Vector2) -> void:
	if direction != Vector2.ZERO:
		facing = direction.normalized()

func stop() -> void:
	velocity = Vector2.ZERO

## Moves along `direction` with collision sliding and the unstuck rule. Returns true if a world
## entity was hit this step.
func move_along(direction: Vector2, speed: float, delta: float, track_stuck := false) -> bool:
	speed = speed_modifiers.apply(speed)
	if direction == Vector2.ZERO or speed <= 0.0:
		stop()
		return false
	face(direction)
	var heading := direction.normalized()
	if _unstuck_left > 0.0:
		_unstuck_left -= delta
		heading = _unstuck_direction
	var before := global_position
	velocity = heading * speed
	move_and_slide()
	_damage_new_structure_contacts()
	velocity = heading * speed
	var collided := get_slide_collision_count() > 0
	var progress := before.distance_to(global_position)
	if progress < speed * delta * STUCK_PROGRESS:
		_blocked_for += delta
		if track_stuck:
			stuck_seconds_total += delta
		if _blocked_for >= STUCK_SECONDS and collided:
			var normal := get_slide_collision(0).get_normal()
			var tangent := normal.orthogonal()
			_unstuck_direction = tangent if tangent.dot(direction) >= 0.0 else -tangent
			_unstuck_left = UNSTUCK_SECONDS
			_blocked_for = 0.0
			unstuck_count += 1
	else:
		_blocked_for = 0.0
	return collided

func _damage_new_structure_contacts() -> void:
	var contacts: Dictionary = {}
	for index in range(get_slide_collision_count()):
		var body := get_slide_collision(index).get_collider() as Node
		if not WorldActionContext.is_live(body) or not body.is_in_group(&"structure"):
			continue
		var key := body.get_instance_id()
		if contacts.has(key):
			continue
		contacts[key] = true
		if not _structure_contacts.has(key) and resource.structure_damage > 0.0:
			if body.has_method(&"take_creature_contact"):
				body.take_creature_contact(resource.structure_damage, self, state_machine.current is CreatureChargeState)
			elif body.has_method(&"take_damage"):
				body.take_damage(DamageInfo.new(resource.structure_damage, DamageInfo.Source.ZOMBIE, self))
	_structure_contacts = contacts

## Contact hit on the player: difficulty damage × multiplier, needs contact and a clear line.
func hit_target(multiplier: float, sound: AudioStream = null) -> DamageInfo:
	if target == null or not target.has_method(&"take_damage") or not touching_target() \
			or not has_clear_line_to(target.global_position):
		return null
	var info := DamageInfo.new(GameConfig.scale(resource.damage_key) * multiplier, DamageInfo.Source.ZOMBIE, self,
		false, resource.damage_creature)
	target.take_damage(info)
	play_sound(sound if sound != null else resource.attack_sound, CreatureVoices.Priority.ATTACK_HIT)
	player_hit.emit(info)
	return info

func play_sound(stream: AudioStream, priority := CreatureVoices.Priority.GENERAL) -> void:
	if is_inside_tree() and is_instance_valid(_voices):
		_voices.play(self, stream, priority)

# ---------- shooter ----------

func _attach_firer() -> void:
	var shooter := resource as ShooterResource
	firer = load("res://combat/ranged_firer.tscn").instantiate() as RangedFirer
	firer.target_layers = shooter.target_layers
	firer.roll_damage_spread = false
	firer.damage_offset = shooter.player_damage_offset
	firer.emits_noise = false
	firer.rng.seed = rng.randi()
	_held_item = ItemCreator.create_item_from_id(weapon.weapon_item_id) as RangedWeapon
	firer.held_weapon = _held_item
	add_child(firer)
	firer.set_physics_process(false)

## One burst element: `pellets` bullets toward the target. Returns pellets that hit.
func shoot_at_target() -> int:
	if firer == null or target == null:
		return 0
	var aim := target.global_position + TARGET_BODY_OFFSET - firer.muzzle.global_position
	face(target.global_position - global_position)
	return firer.fire_fixed(aim, weapon.bullet_damage, weapon.spread_degrees, weapon.pellets)

# ---------- damage and death ----------

func bear_trap_damage() -> float:
	if is_dead or not (state_machine.current as CreatureState).can_take_damage():
		return 0.0
	return resource.bear_trap_damage

func barbed_wire_slow_seconds() -> float:
	if is_dead or not (state_machine.current as CreatureState).can_take_damage():
		return 0.0
	return resource.barbed_wire_slow_seconds

func apply_slow(source: Node, factor: float, seconds: float) -> bool:
	if is_dead or speed_modifiers == null:
		return false
	var previous := speed_modifiers.slow_factor()
	if not speed_modifiers.set_slow(source, factor, seconds):
		return false
	velocity *= minf(1.0, speed_modifiers.slow_factor() / previous)
	return true

func take_damage(info: DamageInfo) -> void:
	if info == null or is_dead or not (state_machine.current as CreatureState).can_take_damage():
		return
	var amount := info.zombie_damage() if resource.takes_headshots else info.amount
	if amount <= 0.0 or not is_finite(amount):
		return
	var before := status.health
	lethal_hit = info if amount >= before else null
	_lethal_attacker = info.attacker if amount >= before and is_instance_valid(info.attacker) else null
	status.health -= amount
	damaged.emit(info, before - status.health)
	if not is_dead:
		play_sound(resource.damaged_sound)
		state_machine.on_damaged()

func kill(killer: Node = null) -> void:
	lethal_hit = null
	_lethal_attacker = killer if is_instance_valid(killer) else null
	status.health = 0.0

func _on_status_died() -> void:
	if is_dead:
		return
	is_dead = true
	state_machine.set_state(&"Dead")
	stop()
	collision_layer = 0
	collision_mask = 0
	_leave_remains()
	var killer := _lethal_attacker if is_instance_valid(_lethal_attacker) else null
	died.emit(self, killer)
	play_sound(resource.death_sound)
	if is_instance_valid(spawner):
		spawner.report_kill(self, killer)
	queue_free()

## Leaves the world without dying (distance recycling, map edge, crow gone): no corpse, drop or kill.
func remove_quietly() -> void:
	if is_dead:
		return
	is_dead = true
	set_engaged(false)
	stop()
	collision_layer = 0
	if is_instance_valid(spawner):
		spawner.forget(self)
	queue_free()

func _leave_remains() -> void:
	var host := get_parent()
	if host == null or not is_inside_tree():
		return
	if skin != null and skin.corpse_frames != null:
		var corpse := CORPSE_SCENE.instantiate() as CreatureCorpse
		corpse.setup(skin.corpse_frames, rng)
		host.add_child(corpse)
		corpse.global_position = global_position
	if skin != null and skin.death_acid_puddles > 0:
		for index in range(skin.death_acid_puddles):
			var offset := Vector2.ZERO if skin.death_acid_puddles == 1 else jitter(AcidPuddle.DEATH_SPREAD)
			_spawn_acid(global_position + DROP_OFFSET + offset, 1.0, AcidPuddle.DEATH_SECONDS, skin.death_acid_delay)
	_drop_loot()

func _spawn_acid(at: Vector2, scale_factor: float, seconds: float, delay := 0.0) -> void:
	var host := get_parent()
	if host == null:
		return
	var puddle := ACID_SCENE.instantiate() as AcidPuddle
	puddle.configure(scale_factor, seconds, delay, rng.randi())
	host.add_child(puddle)
	puddle.global_position = at

func _drop_loot() -> Array[Item]:
	var dropped: Array[Item] = []
	var service := LootProvider.service_for(self)
	if service == null:
		return dropped
	if is_finite(resource.drop_max_distance) and (target == null or distance_to_target() > resource.drop_max_distance):
		return dropped
	var at := global_position + DROP_OFFSET
	if weapon != null and weapon.weapon_item_id >= 0:
		var durability := roundf(rng.randf_range(10.0, 30.0))
		var rounds := 0
		if rng.randi_range(0, 2) == 1 and weapon.mag_drop_max > 0:
			rounds = roundi(rng.randf() * weapon.mag_drop_max)
		var gun := WorldItem.data_of(service.spawn_item_at(at, weapon.weapon_item_id, self, rng, false)) as RangedWeapon if service != null else null
		if gun != null:
			gun.durability = durability
			if rounds > 0:
				var ammo := ItemCreator.create_from_resource(gun.get_resource().ammo_types[0]) as NumberItem
				ammo.number = rounds
				gun.reload(ammo)
			dropped.append(gun)
		if rng.randi_range(0, 2) == 1 and weapon.bonus_ammo_item_id >= 0:
			var bonus := WorldItem.data_of(service.spawn_item_at(at, weapon.bonus_ammo_item_id, self, rng, false)) if service != null else null
			if bonus != null:
				dropped.append(bonus)
	if not GameConfig.mode_profile.breach_enabled and not resource.drop_items.is_empty() and rng.randf() < resource.drop_chance:
		var item_id := resource.drop_items[rng.randi_range(0, resource.drop_items.size() - 1)]
		var item := WorldItem.data_of(service.spawn_item_at(at, item_id, self, rng, false)) if service != null else null
		if item != null:
			dropped.append(item)
	return dropped

# ---------- presentation ----------

func update_animation() -> void:
	if sprite == null or sprite.sprite_frames == null:
		return
	var wanted := state_machine.animation_for(self)
	if wanted.is_empty() or not sprite.sprite_frames.has_animation(wanted):
		return
	if sprite.animation != wanted or not sprite.is_playing():
		sprite.play(wanted)

func direction_suffix() -> String:
	var degrees := fposmod(rad_to_deg(facing.angle()), 360.0)
	if degrees >= 45.0 and degrees < 135.0:
		return "down"
	if degrees >= 135.0 and degrees < 225.0:
		return "left"
	if degrees >= 225.0 and degrees < 315.0:
		return "up"
	return "right"

func find_player() -> Node2D:
	if is_instance_valid(spawner) and is_instance_valid(spawner.player) and spawner.player.is_inside_tree():
		return spawner.player
	return null
