class_name RangedFirer
extends Node2D

## Firearm component: trigger handling, dispersion, hitscan / arrow launch, timed reload.
## The weapon item only stores ammo and durability; this node lives in the world under the shooter.
## Under a Player it uses the hands slot; any other shooter sets `held_weapon` and `target_layers`.

signal fired(weapon: RangedWeapon, pellets: int)
signal empty_clicked(weapon: RangedWeapon)
signal reload_started(weapon: RangedWeapon, seconds: float)
signal reload_finished(weapon: RangedWeapon)
signal target_hit(target: Node, info: DamageInfo)
signal shot_blocked(position: Vector2)
signal arrow_launched(arrow: ArrowProjectile)

const DISPERSION_STEP := 0.1
const DISPERSION_CLAMP_STEP := 0.2
const AMMO_SEARCH_ORDER := [
	PlayerInventory.EquipmentType.PLAYER_SLOT, PlayerInventory.EquipmentType.PANTS,
	PlayerInventory.EquipmentType.CLOTHES, PlayerInventory.EquipmentType.VEST,
	PlayerInventory.EquipmentType.BACKPACK,
]
const ARROW_SCENE := preload("res://combat/arrow.tscn")
const HIT_EFFECT_SECONDS := 0.15
# Six 1/60 s steps sum to slightly less than 0.1 s; without this an Every(0.1) gun fires every 7th frame.
const COOLDOWN_EPSILON := 0.0001
const TRACER_SECONDS := 0.05
const SHARPSHOOTER_CHANCE_BONUS := 10.0

## Bodies on these layers take bullet damage; world entities (layer 2) always stop shots.
## The player shoots enemy bodies (layer 4); a zombie shooter targets the player body (layer 3).
@export_flags_2d_physics var target_layers := PhysicsLayers.ENEMY:
	set(value):
		target_layers = value
		_sync_ray_mask()
@export var roll_damage_spread := true
@export var damage_offset := 0.0
@export var emits_noise := true

@onready var muzzle: Marker2D = $Muzzle
@onready var shot_ray: RayCast2D = $ShotRay
@onready var muzzle_flash: Sprite2D = $Muzzle/Flash
@onready var tracer: Line2D = $Tracer
@onready var sound: AudioStreamPlayer2D = $Sound

var rng := RandomNumberGenerator.new()
## Weapon used when the parent is not a Player (other shooters).
var held_weapon: RangedWeapon
var dispersion := 0.0
var cooldown_remaining := 0.0
var reload_remaining := 0.0
var reloading_weapon: RangedWeapon
var _step_time := 0.0
var _clamp_time := 0.0
var _trigger_down := false

func _ready() -> void:
	_sync_ray_mask()

func _sync_ray_mask() -> void:
	if shot_ray != null:
		shot_ray.collision_mask = target_layers | PhysicsLayers.WORLD

func _physics_process(delta: float) -> void:
	var shooter := get_parent()
	var moving := false
	if shooter is Player:
		moving = shooter.is_moving()
	elif shooter is CharacterBody2D:
		moving = shooter.velocity != Vector2.ZERO
	tick(delta, moving)

func current_weapon() -> RangedWeapon:
	var player := _player()
	if player == null:
		return held_weapon if Item.is_live(held_weapon) else null
	if not is_instance_valid(player.weapon_hands) or player.weapon_hands.is_melee():
		return null
	var item := player.weapon_hands.held_item()
	return item as RangedWeapon if Item.is_live(item) else null

func is_reloading() -> bool:
	return reload_remaining > 0.0

func tick(delta: float, moving: bool) -> void:
	if delta <= 0.0 or not is_finite(delta):
		return
	cooldown_remaining = maxf(0.0, cooldown_remaining - delta)
	if is_reloading():
		reload_remaining = maxf(0.0, reload_remaining - delta)
		if not is_reloading():
			_finish_reload()
	var weapon := current_weapon()
	if weapon == null:
		return
	var resource := weapon.get_resource()
	_step_time += delta
	while _step_time >= DISPERSION_STEP - 0.000001:
		_step_time -= DISPERSION_STEP
		if moving:
			if dispersion < resource.max_spread:
				dispersion += resource.run_penalty
		elif dispersion > resource.basic_spread:
			dispersion = maxf(resource.basic_spread, dispersion - resource.spread_recovery)
	_clamp_time += delta
	while _clamp_time >= DISPERSION_CLAMP_STEP - 0.000001:
		_clamp_time -= DISPERSION_CLAMP_STEP
		dispersion = clampf(dispersion, resource.basic_spread, resource.max_spread)

## Called every physics frame while aiming. Returns how many shots left the barrel.
func trigger(held: bool, direction: Vector2) -> int:
	var pressed := held and not _trigger_down
	_trigger_down = held
	if not held:
		return 0
	var weapon := current_weapon()
	if weapon == null:
		return 0
	if pressed and not weapon.can_fire() and not is_reloading():
		empty_clicked.emit(weapon)
		_play(WeaponSounds.EMPTY_CLICK)
		return 0
	if not pressed and weapon.get_resource().fire_mode != RangedWeaponResource.FireMode.AUTOMATIC:
		return 0
	return 1 if fire(weapon, direction) else 0

func fire(weapon: RangedWeapon, direction: Vector2) -> bool:
	if not is_instance_valid(weapon) or is_reloading() or cooldown_remaining > COOLDOWN_EPSILON or not weapon.can_fire() \
			or direction == Vector2.ZERO:
		return false
	var resource := weapon.get_resource()
	var origin := muzzle.global_position
	var aim_angle := direction.angle()
	var precise := dispersion <= resource.basic_spread + 0.0001
	var ammo_type := weapon.get_loaded_ammo_type()
	weapon.consume_round()
	for pellet in range(maxi(1, resource.pellets)):
		var angle := aim_angle + deg_to_rad(rng.randf_range(-dispersion, dispersion))
		if resource.fire_mode == RangedWeaponResource.FireMode.BOW:
			_launch_arrow(origin, angle, ammo_type, precise, resource.id)
		else:
			_hitscan(origin, angle, resource.base_damage(), precise and resource.pellets <= 1, headshot_chance_bonus(resource), resource.id)
	dispersion += resource.spread_per_shot
	weapon.wear_once()
	cooldown_remaining = resource.attack_rate
	if emits_noise and resource.noise_radius > 0.0:
		var bus := NoiseBus.find_for(self)
		if bus != null:
			bus.emit_noise(global_position, resource.noise_radius)
	_show_muzzle(aim_angle, resource.fire_mode != RangedWeaponResource.FireMode.BOW)
	_play(WeaponSounds.fire_path(resource.item_name))
	fired.emit(weapon, maxi(1, resource.pellets))
	return true

func fire_fixed(direction: Vector2, base_damage: float, spread_degrees: float, pellets: int = 1) -> int:
	if direction == Vector2.ZERO or not is_inside_tree():
		return 0
	shot_ray.collide_with_areas = true
	var origin := muzzle.global_position
	var aim_angle := direction.angle()
	var hits := [0]
	var count := func(_target: Node, _info: DamageInfo) -> void: hits[0] += 1
	var weapon := current_weapon()
	var weapon_id := weapon.get_item_id() if weapon != null else DamageInfo.NO_WEAPON_ID
	target_hit.connect(count)
	for pellet in range(maxi(1, pellets)):
		_hitscan(origin, aim_angle + deg_to_rad(rng.randf_range(-spread_degrees, spread_degrees)), base_damage, false, 0.0, weapon_id)
	target_hit.disconnect(count)
	shot_ray.collide_with_areas = false
	_show_muzzle(aim_angle, true)
	if weapon != null:
		_play(WeaponSounds.fire_path(weapon.get_resource().item_name))
	return hits[0]

func start_reload(weapon: RangedWeapon = null) -> bool:
	if weapon == null:
		weapon = current_weapon()
	if weapon == null or is_reloading():
		return false
	var ammo := find_reload_ammo(weapon)
	return ammo != null and reload_with(weapon, ammo)

func reload_with(weapon: RangedWeapon, ammo: NumberItem) -> bool:
	if not is_instance_valid(weapon) or is_reloading():
		return false
	if weapon.reload(ammo) <= 0:
		return false
	var resource := weapon.get_resource()
	reloading_weapon = weapon
	reload_remaining = resource.reload_time
	_play(WeaponSounds.BOW_RELOAD if resource.fire_mode == RangedWeaponResource.FireMode.BOW else WeaponSounds.RELOAD_START)
	reload_started.emit(weapon, resource.reload_time)
	if not is_reloading():
		_finish_reload()
	return true

func find_reload_ammo(weapon: RangedWeapon) -> NumberItem:
	var player := _player()
	if player == null or not is_instance_valid(player.inventory) or not is_instance_valid(weapon):
		return null
	var loaded_id := weapon.get_loaded_ammo_type()
	for ammo_type in weapon.get_resource().ammo_types:
		if loaded_id != null and ammo_type != loaded_id:
			continue
		for type in AMMO_SEARCH_ORDER:
			var gear := player.inventory.equipment_slots[type] as Gear
			if not Item.is_live(gear):
				continue
			for stored in gear.slots:
				if stored is NumberItem and Item.is_live(stored) and stored.resource == ammo_type:
					return stored
	return null

func reserve_count(weapon: RangedWeapon) -> int:
	var player := _player()
	if player == null or not is_instance_valid(weapon):
		return 0
	var total := 0
	for ammo_type in weapon.get_resource().ammo_types:
		total += player.inventory.count_item(ammo_type.id)
	return total

func _finish_reload() -> void:
	var weapon := reloading_weapon
	reloading_weapon = null
	if weapon != null and weapon.get_resource().fire_mode != RangedWeaponResource.FireMode.BOW:
		_play(WeaponSounds.RELOAD_END)
	reload_finished.emit(weapon)

func _hitscan(origin: Vector2, angle: float, base: float, can_headshot: bool, bonus: float, weapon_id: int = DamageInfo.NO_WEAPON_ID) -> void:
	var direction := Vector2.RIGHT.rotated(angle)
	shot_ray.global_position = origin
	shot_ray.global_rotation = 0.0
	shot_ray.target_position = direction * CombatRules.PROJECTILE_RANGE
	shot_ray.force_raycast_update()
	var end := origin + direction * CombatRules.PROJECTILE_RANGE
	var collider := shot_ray.get_collider() if shot_ray.is_colliding() else null
	if collider != null:
		end = shot_ray.get_collision_point()
		var receiver := ProjectileHit.resolve(collider, target_layers)
		if receiver != null:
			var info := roll_damage(base, origin.distance_to(end), can_headshot, bonus, DamageInfo.Source.BULLET, receiver)
			info.weapon_id = weapon_id if weapon_id != DamageInfo.NO_WEAPON_ID else info.weapon_id
			ProjectileHit.deliver(receiver, info)
			_spawn_effect(end, preload("res://asset/images/effect/body_hit.png"), 3, 3)
			target_hit.emit(receiver, info)
		else:
			_spawn_effect(end, preload("res://asset/images/effect/bullet_hit.png"), 3, 1)
			shot_blocked.emit(end)
	_show_tracer(origin, end)

func roll_damage(base: float, travelled: float, can_headshot: bool, bonus: float, source: DamageInfo.Source,
		target: Node = null) -> DamageInfo:
	var structure := is_instance_valid(target) and target.is_in_group(&"structure")
	var amount := float(CombatRules.roll_hit_damage(base, rng)) if roll_damage_spread and not structure else base
	var headshot := not structure and can_headshot and CombatRules.roll_percent_below(CombatRules.headshot_chance(travelled, bonus), rng)
	var info := DamageInfo.new(amount + (damage_offset if target is Player else 0.0), source, get_parent(), headshot)
	var weapon := current_weapon()
	info.weapon_id = weapon.get_item_id() if weapon != null else DamageInfo.NO_WEAPON_ID
	if headshot:
		info.headshot_bonus = CombatRules.roll_headshot_bonus(base, rng)
	return info

func headshot_chance_bonus(resource: RangedWeaponResource) -> float:
	var player := _player()
	var perk_bonus := SHARPSHOOTER_CHANCE_BONUS if player != null and player.progression.has_perk(&"header") else 0.0
	return (resource.headshot_chance_bonus if resource != null else 0.0) + perk_bonus

func _launch_arrow(origin: Vector2, angle: float, ammo_type: NumberItemResource, precise: bool, weapon_id: int = DamageInfo.NO_WEAPON_ID) -> void:
	var arrow_data := ammo_type.ammo
	if arrow_data == null or arrow_data.speed <= 0.0:
		return
	var arrow := ARROW_SCENE.instantiate() as ArrowProjectile
	var host := _world_host()
	if host == null:
		arrow.free()
		return
	host.add_child(arrow)
	arrow.launch(self, origin, angle, ammo_type,
		arrow_data.damage, arrow_data.speed, arrow_data.recover_chance, precise, weapon_id)
	arrow_launched.emit(arrow)

func _show_muzzle(angle: float, visible_flash: bool) -> void:
	if not is_inside_tree() or not visible_flash:
		return
	muzzle_flash.global_rotation = angle
	_blink(muzzle_flash)

func _show_tracer(from: Vector2, to: Vector2) -> void:
	if not is_inside_tree():
		return
	tracer.points = PackedVector2Array([from, to])
	_blink(tracer)

func _blink(item: CanvasItem) -> void:
	item.visible = true
	var hide := item.create_tween()
	hide.tween_interval(TRACER_SECONDS)
	hide.tween_property(item, ^"visible", false, 0.0)

func _spawn_effect(at: Vector2, texture: Texture2D, columns: int, rows: int) -> void:
	var host := _world_host()
	if host == null or not is_inside_tree():
		return
	var effect := Sprite2D.new()
	effect.texture = texture
	effect.hframes = columns
	effect.vframes = rows
	effect.frame = rng.randi_range(0, columns * rows - 1)
	host.add_child(effect)
	effect.global_position = at
	get_tree().create_timer(HIT_EFFECT_SECONDS, false, true).timeout.connect(effect.queue_free)

func _play(path: String) -> void:
	if path.is_empty() or not is_inside_tree():
		return
	sound.stream = load(path)
	sound.play()

func _player() -> Player:
	return get_parent() as Player

## Arrows and hit effects go next to the shooter, i.e. into its entities container.
func _world_host() -> Node:
	var shooter := get_parent()
	return shooter.get_parent() if shooter != null else null
