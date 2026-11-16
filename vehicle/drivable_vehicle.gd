class_name DrivableVehicle
extends CharacterBody2D

signal health_changed(remaining: float)
signal fuel_changed(remaining: float)
signal wrecked_changed(wrecked: bool)
signal driver_changed(driver: Player)
signal driven(type: VehicleResource)
signal destroyed(vehicle: DrivableVehicle)
signal impact_occurred(position: Vector2, target: Node)

const EXIT_CLEARANCE := 8.0
const DRIVER_INPUT := ControlLocks.MOVE | ControlLocks.COMBAT | ControlLocks.INTERACT
const CRUSH_SPEED := 50.0
const CRUSH_DAMAGE := 15.0
const HARD_IMPACT_SPEED := 100.0
const HARD_IMPACT_DAMAGE := 30.0
const CREATURE_IMPACT_SPEED := 75.0
const CREATURE_IMPACT_DAMAGE := 40.0
const CREATURE_VEHICLE_DAMAGE := 5.0
const TANK_CONTACT_DAMAGE := 25.0
const CREATURE_SPEED_LOSS := 125.0
const RABBIT_SPEED_LOSS := 50.0
const MAX_CONTACT_QUERY := 64
const CONTACT_CLEARANCE := 2.0
const NOISE_SPEED := 50.0
const NOISE_RADIUS := 300.0
const RAMMABLE_CREATURES := [&"zed_normal", &"zed_army", &"zed_fast", &"zed_buried",
	&"zed_shooter", &"zed_shooter_puncher", &"zed_screamer", &"wolf", &"deer", &"rabbit"]

@export var resource: VehicleResource
var spawn_id: StringName
var input_player: Player
var motion := VehicleMotion.new()
var driver: Player:
	get: return _driver if is_instance_valid(_driver) else null
var health: float:
	get: return _structure.health
var fuel: float:
	get: return _fuel
var wrecked: bool:
	get: return health < resource.max_health * resource.wreck_fraction

@onready var _structure := $StructureHealth as StructureHealth
@onready var _body := $Body as CollisionShape2D
@onready var _sprite := $Sprite as Sprite2D
@onready var _heat := $CabinHeat as HeatSource
@onready var _engine := $Engine as AudioStreamPlayer2D
@onready var _transition := $EngineTransition as AudioStreamPlayer2D
@onready var _presentation := $Presentation as VehiclePresentation

var _driver: Player
var _fuel := 0.0
var _initial_state := {}
var _changing_driver := false
var _destroyed := false
var _engine_running := false
var _wrecked := false
var _contacts := {}
var _tank_contacts := {}
var _pass_through := {}
var _noise_clock := VehicleNoiseClock.new()
var _noise_service: WeakRef
var _speed_clock := VehicleSpeedClock.new()
var _impact_speed_sample := 0.0
var _restoring_record := false
var _pending_record := {}

func set_noise_service(service: VehicleSpawner) -> void:
	_noise_service = weakref(service) if is_instance_valid(service) else null

func configure(type: VehicleResource, initial_state: Dictionary = {}) -> bool:
	if is_inside_tree() or type == null or not type.is_valid():
		return false
	resource = type
	_initial_state = initial_state.duplicate()
	return true

func _ready() -> void:
	if resource == null or not resource.is_valid():
		push_error("DrivableVehicle requires a complete vehicle resource.")
		set_physics_process(false)
		return
	if not _pending_record.is_empty():
		global_position = Vector2(_pending_record.position[0], _pending_record.position[1])
		global_rotation = _pending_record.rotation
		_pending_record.clear()
	motion.resource = resource
	motion.reset(global_rotation)
	_structure.max_health = resource.max_health
	_structure.from_dict({"health": _initial_state.get("health", resource.max_health)})
	_fuel = clampf(float(_initial_state.get("fuel", 0.0)), 0.0, resource.max_fuel)
	var rectangle := RectangleShape2D.new()
	rectangle.size = resource.body_size
	_body.shape = rectangle
	_body.position = resource.body_offset
	_sprite.texture = resource.direction_texture
	_sprite.hframes = resource.direction_columns
	_sprite.vframes = resource.direction_rows
	_engine.stream = resource.engine_idle
	_structure.health_changed.connect(_on_health_changed)
	_structure.destroyed.connect(_explode)
	_wrecked = wrecked
	_sync_presentation()

func _exit_tree() -> void:
	exit()
	for reference in _pass_through.values():
		var body: Node = reference.get_ref()
		if is_instance_valid(body):
			remove_collision_exception_with(body)
	_pass_through.clear()
	_contacts.clear()
	_tank_contacts.clear()
	_noise_clock = VehicleNoiseClock.new()
	_speed_clock = VehicleSpeedClock.new()
	_impact_speed_sample = 0.0
	if is_instance_valid(_engine):
		_engine.stop()
	if is_instance_valid(_heat):
		_heat.active = false

func enter(actor: Player) -> bool:
	if _changing_driver or _restoring_record or is_destroyed() or driver != null or not WorldActionContext.belongs_to(self, actor) \
			or not actor.input_enabled or not actor.can_process() or actor.status.health <= 0.0 \
			or not actor.locks.allows(ControlLocks.ALL) or actor.is_driving() \
			or actor.deploy_controller.state != DeployController.State.IDLE or actor.plant_controller.active \
			or global_position.distance_to(actor.global_position) >= ($Interaction/Shape.shape as CircleShape2D).radius:
		return false
	return _attach_driver(actor, true)

func restore_driver(actor: Player) -> bool:
	if _changing_driver or _restoring_record or is_destroyed() or not is_node_ready() or driver != null \
			or not WorldActionContext.belongs_to(self, actor) or actor.status.health <= 0.0 or actor.is_driving():
		return false
	var action: Dictionary = actor.status.to_dict().action
	if action.get("kind") in VehicleActionPolicy.OUTSIDE_ACTIONS \
			or (action.get("kind") == "raw_food" and action.get("intent") == "cook"):
		return false
	return _attach_driver(actor, false)

func _attach_driver(actor: Player, report_drive: bool) -> bool:
	_changing_driver = true
	_driver = actor
	actor.died.connect(_on_driver_died)
	actor.tree_exiting.connect(_on_driver_exiting)
	if not actor.attach_vehicle(self):
		actor.died.disconnect(_on_driver_died)
		actor.tree_exiting.disconnect(_on_driver_exiting)
		_driver = null
		_changing_driver = false
		return false
	if not WorldActionContext.is_live(self) or not WorldActionContext.is_live(actor) or actor.status.health <= 0.0:
		_changing_driver = false
		exit()
		return false
	actor.global_position = global_position
	_sync_presentation(not report_drive)
	driver_changed.emit(actor)
	if report_drive and WorldActionContext.is_live(self) and driver == actor and WorldActionContext.is_live(actor):
		driven.emit(resource)
	_changing_driver = false
	if driver != null and (not WorldActionContext.is_live(self) or not WorldActionContext.is_live(driver) \
			or driver.status.health <= 0.0):
		exit()
	return driver == actor

func exit() -> bool:
	if _changing_driver or driver == null:
		return false
	_changing_driver = true
	var actor := driver
	_driver = null
	if actor.died.is_connected(_on_driver_died):
		actor.died.disconnect(_on_driver_died)
	if actor.tree_exiting.is_connected(_on_driver_exiting):
		actor.tree_exiting.disconnect(_on_driver_exiting)
	if is_inside_tree() and actor.is_inside_tree():
		actor.global_position = exit_position(actor)
	actor.detach_vehicle(self)
	_sync_presentation()
	driver_changed.emit(null)
	_changing_driver = false
	return true

func exit_position(actor: Player) -> Vector2:
	var collision := actor.get_node(^"CollisionShape2D") as CollisionShape2D
	var side := Vector2.from_angle(global_rotation + PI * 0.5)
	var distance := resource.body_size.y * 0.5 + EXIT_CLEARANCE
	var centre := _body.global_position
	for candidate in [centre + side * distance, centre - side * distance]:
		var query := PhysicsShapeQueryParameters2D.new()
		query.shape = collision.shape
		query.transform = collision.global_transform
		query.transform.origin = candidate
		query.collision_mask = PhysicsLayers.WORLD | PhysicsLayers.PLAYER | PhysicsLayers.ENEMY
		query.exclude = [get_rid(), actor.get_rid()]
		if get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty():
			return candidate
	return global_position

func _driver_input_live() -> bool:
	return not _changing_driver and not is_destroyed() and driver != null and driver == input_player \
		and WorldActionContext.belongs_to(driver, self) and can_process() and driver.can_process() \
		and driver.input_enabled and driver.status.health > 0.0

func accepts_driving_input() -> bool:
	return _driver_input_live() and driver.locks.allows_except(self, DRIVER_INPUT)

func accepts_braking_input() -> bool:
	return _driver_input_live() and driver.locks.allows_except(self, DRIVER_INPUT, &"vehicle_braking")

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"interact") and not event.is_echo() and accepts_driving_input():
		exit()
		get_viewport().set_input_as_handled()

func _physics_process(delta: float) -> void:
	if driver != null and (not WorldActionContext.belongs_to(driver, self) or driver.status.health <= 0.0):
		exit()
	var forward_input := 0.0
	var reverse_input := 0.0
	var steer := 0.0
	var forward_allowed := accepts_driving_input()
	if forward_allowed:
		forward_input = Input.get_action_strength(&"move_up")
		steer = Input.get_axis(&"move_left", &"move_right")
	if accepts_braking_input():
		reverse_input = Input.get_action_strength(&"move_down")
	advance_controls(delta, forward_input, reverse_input, steer, forward_allowed)
	if is_destroyed():
		return
	velocity = motion.velocity
	global_rotation = motion.heading
	_clear_pass_through()
	_clear_tank_contacts()
	move_and_slide()
	_resolve_collisions()
	if is_destroyed():
		return
	if driver != null:
		driver.global_position = global_position
	_sync_presentation()
	_advance_speed_sample(delta)

func _advance_speed_sample(seconds: float) -> void:
	if not can_process():
		return
	if _noise_service != null and is_instance_valid(_noise_service.get_ref()):
		return
	_speed_clock.advance(seconds)
	if driver != null and _speed_clock.consume_if_due():
		sample_driving_speed()

func sample_driving_speed() -> void:
	if driver != null and can_process() and not is_destroyed():
		_impact_speed_sample = motion.speed

func advance(seconds: float, throttle: float, steer: float) -> void:
	if not is_finite(throttle):
		return
	advance_controls(seconds, maxf(throttle, 0.0), maxf(-throttle, 0.0), steer)

func advance_controls(seconds: float, forward_input: float, reverse_input: float, steer: float,
		forward_allowed := true) -> void:
	if _restoring_record or is_destroyed() or not is_finite(seconds) or seconds <= 0.0 \
			or not is_finite(forward_input) or not is_finite(reverse_input) or not is_finite(steer):
		return
	forward_input = clampf(forward_input, 0.0, 1.0) if forward_allowed else 0.0
	reverse_input = clampf(reverse_input, 0.0, 1.0)
	if driver == null:
		forward_input = 0.0
		reverse_input = 0.0
		steer = 0.0
	var powered_seconds := 0.0
	if engine_ok() and (forward_input > 0.0 or reverse_input > 0.0):
		var rate := (resource.fuel_per_second_forward if forward_input > 0.0 else 0.0) \
			+ (resource.fuel_per_second_reverse if reverse_input > 0.0 else 0.0)
		powered_seconds = minf(seconds, fuel / rate)
	if powered_seconds > 0.0:
		var used := motion.advance_controls(powered_seconds, forward_input, reverse_input, steer, true, not wrecked)
		_set_fuel(fuel - used)
	if seconds > powered_seconds:
		if driver == null:
			motion.coast(seconds - powered_seconds)
		else:
			motion.advance_controls(seconds - powered_seconds, forward_input, reverse_input, steer, false, not wrecked)
	_advance_noise(seconds)
	_sync_presentation()

func _advance_noise(seconds: float) -> void:
	if not can_process() or is_destroyed():
		return
	if _noise_service != null and is_instance_valid(_noise_service.get_ref()):
		return
	_noise_clock.advance(seconds)
	if motion.speed > NOISE_SPEED and _noise_clock.consume_if_due():
		emit_driving_noise()

func emit_driving_noise() -> void:
	if is_destroyed() or not can_process() or motion.speed <= NOISE_SPEED:
		return
	var bus := NoiseBus.find_for(self)
	if bus != null and bus.can_process():
		bus.emit_noise(global_position, NOISE_RADIUS)

func engine_ok() -> bool:
	return driver != null and fuel > 0.0 and not wrecked and not is_destroyed()

func to_dict() -> Dictionary:
	return {"type": String(resource.key), "spawn_id": String(spawn_id),
		"position": [global_position.x, global_position.y], "rotation": global_rotation, "health": health, "fuel": fuel}

func can_save() -> bool:
	return is_node_ready() and not is_destroyed() and not _changing_driver and not _restoring_record

static func valid_record(data: Variant, type: VehicleResource) -> bool:
	return type != null and type.is_valid() and data is Dictionary and SaveRecord.json_value(data) \
		and data.get("type") == String(type.key) and data.get("spawn_id") is String and not data.spawn_id.is_empty() \
		and SaveRecord.vector(data.get("position")) and SaveRecord.number(data.get("rotation")) \
		and Vector2(data.rotation, 0.0).is_finite() \
		and SaveRecord.number(data.get("health"), 0.0, type.max_health) and data.health > 0.0 \
		and SaveRecord.number(data.get("fuel"), 0.0, type.max_fuel)

func from_dict(data: Dictionary) -> bool:
	if _restoring_record or _changing_driver or driver != null or not valid_record(data, resource) \
			or (is_inside_tree() and (not is_node_ready() or is_destroyed())):
		return false
	_restoring_record = true
	spawn_id = StringName(data.spawn_id)
	if not is_inside_tree():
		_initial_state = {"health": float(data.health), "fuel": float(data.fuel)}
		_pending_record = data.duplicate(true)
	else:
		global_position = Vector2(data.position[0], data.position[1])
		global_rotation = data.rotation
		_structure.from_dict({"health": float(data.health)}, false)
		_fuel = float(data.fuel)
		_wrecked = wrecked
		motion.reset(global_rotation)
		velocity = Vector2.ZERO
		_contacts.clear()
		_tank_contacts.clear()
		for reference in _pass_through.values():
			var body: Node = reference.get_ref()
			if is_instance_valid(body):
				remove_collision_exception_with(body)
		_pass_through.clear()
		_noise_clock = VehicleNoiseClock.new()
		_speed_clock = VehicleSpeedClock.new()
		_impact_speed_sample = 0.0
		_sync_presentation()
		health_changed.emit(health)
		fuel_changed.emit(fuel)
		wrecked_changed.emit(wrecked)
	_restoring_record = false
	return true

func is_destroyed() -> bool:
	return _destroyed or not WorldActionContext.is_live(self)

func refuel(amount: float) -> bool:
	if _restoring_record or is_destroyed() or not is_finite(amount) or amount <= 0.0 or fuel >= resource.max_fuel:
		return false
	_set_fuel(fuel + amount)
	_sync_presentation()
	return true

func repair(amount: float) -> bool:
	if _restoring_record or is_destroyed() or not is_finite(amount) or amount <= 0.0 or health >= resource.max_health:
		return false
	return _structure.from_dict({"health": minf(health + amount, resource.max_health)})

func take_damage(info: DamageInfo) -> void:
	if not _restoring_record and not is_destroyed() and info != null and info.source in [DamageInfo.Source.BULLET,
			DamageInfo.Source.MELEE, DamageInfo.Source.COLLISION]:
		_structure.take_damage(info)

func take_creature_contact(_amount: float, attacker: CreatureBody, _charging := false) -> void:
	if is_destroyed() or not WorldActionContext.belongs_to(attacker, self) or attacker.is_dead \
			or attacker.resource.id != &"zed_tank":
		return
	_clear_tank_contacts()
	var key := attacker.get_instance_id()
	if _tank_contacts.has(key) and _tank_contacts[key].get_ref() == attacker:
		return
	_tank_contacts[key] = weakref(attacker)
	take_damage(DamageInfo.new(TANK_CONTACT_DAMAGE, DamageInfo.Source.COLLISION, attacker))
	impact_occurred.emit(global_position, attacker)

func _resolve_collisions() -> void:
	var current := {}
	var cleared_targets := {}
	var blocking_normals: Array[Vector2] = []
	var speed := motion.speed
	for index in range(get_slide_collision_count()):
		var collision := get_slide_collision(index)
		var body := collision.get_collider() as Node
		if not WorldActionContext.is_live(body):
			continue
		var key := body.get_instance_id()
		if not current.has(key):
			current[key] = weakref(body)
			if not _contacts.has(key) or _contacts[key].get_ref() != body:
				if _impact(body, speed):
					cleared_targets[key] = true
		if is_destroyed():
			return
		if not cleared_targets.has(key):
			blocking_normals.append(collision.get_normal())
	_contacts = current
	for normal in blocking_normals:
		if motion.velocity.dot(normal) < 0.0:
			motion.bounce(normal)
			break
	velocity = motion.velocity

func _impact(body: Node, speed: float) -> bool:
	if VehicleObstacle.is_crushable(body):
		if speed > CRUSH_SPEED:
			body.take_damage(DamageInfo.new(body.structure_health.health, DamageInfo.Source.COLLISION, self))
			take_damage(DamageInfo.new(CRUSH_DAMAGE, DamageInfo.Source.COLLISION, self))
			if body.structure_health.is_destroyed():
				body.hide()
				body.queue_free()
				impact_occurred.emit(global_position, body)
				return true
	if body is CreatureBody:
		if body.resource.id == &"zed_tank":
			take_creature_contact(TANK_CONTACT_DAMAGE, body)
			return false
		if driver == null or body.is_dead or body.resource.id not in RAMMABLE_CREATURES \
				or absf(speed) <= CREATURE_IMPACT_SPEED:
			return false
		var rabbit: bool = body.resource.id == &"rabbit"
		body.take_damage(DamageInfo.new(CREATURE_IMPACT_DAMAGE, DamageInfo.Source.COLLISION, driver))
		motion.set_speed(motion.speed - (RABBIT_SPEED_LOSS if rabbit else CREATURE_SPEED_LOSS))
		if not rabbit:
			take_damage(DamageInfo.new(CREATURE_VEHICLE_DAMAGE, DamageInfo.Source.COLLISION, self))
		if WorldActionContext.is_live(body):
			add_collision_exception_with(body)
			_pass_through[body.get_instance_id()] = weakref(body)
		impact_occurred.emit(global_position, body)
		return true
	if body is DrivableVehicle:
		if driver == null or absf(speed) <= HARD_IMPACT_SPEED:
			return false
	elif _impact_speed_sample <= HARD_IMPACT_SPEED:
		return false
	take_damage(DamageInfo.new(HARD_IMPACT_DAMAGE, DamageInfo.Source.COLLISION, self))
	impact_occurred.emit(global_position, body)
	return false

func _clear_pass_through() -> void:
	if _pass_through.is_empty():
		return
	var overlapping := _contact_body_ids()
	for key in _pass_through.keys():
		var body: Node = _pass_through[key].get_ref()
		if not WorldActionContext.is_live(body) or not overlapping.has(key):
			if is_instance_valid(body):
				remove_collision_exception_with(body)
			_pass_through.erase(key)

func _clear_tank_contacts() -> void:
	if _tank_contacts.is_empty():
		return
	var overlapping := _contact_body_ids()
	for key in _tank_contacts.keys():
		var body: Node = _tank_contacts[key].get_ref()
		if not WorldActionContext.is_live(body) or not overlapping.has(key):
			_tank_contacts.erase(key)

func _contact_body_ids() -> Dictionary:
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = _body.shape
	query.transform = _body.global_transform
	query.collision_mask = PhysicsLayers.WORLD | PhysicsLayers.ENEMY
	query.margin = CONTACT_CLEARANCE
	query.exclude = [get_rid()]
	var overlapping := {}
	for hit in get_world_2d().direct_space_state.intersect_shape(query, MAX_CONTACT_QUERY):
		overlapping[hit.collider_id] = true
	return overlapping

func _set_fuel(value: float) -> void:
	var remaining := clampf(value, 0.0, resource.max_fuel)
	if remaining != _fuel:
		_fuel = remaining
		fuel_changed.emit(fuel)

func _on_health_changed(remaining: float) -> void:
	_sync_presentation()
	health_changed.emit(remaining)

func _sync_presentation(silent_transition := false) -> void:
	if not is_node_ready() or resource == null:
		return
	var running := engine_ok()
	_heat.active = running
	var now_wrecked := wrecked
	if now_wrecked != _wrecked:
		_wrecked = now_wrecked
		wrecked_changed.emit(now_wrecked)
	if running != _engine_running:
		_engine_running = running
		_engine.stop()
		if not silent_transition and WorldActionContext.is_live(_transition):
			_transition.stream = AudioStreams.one_shot(resource.engine_start if running else resource.engine_stop)
			_transition.play()
		if running and WorldActionContext.is_live(_engine):
			_engine.play()
	_engine.pitch_scale = 1.0 + absf(motion.speed) / motion.active_max_speed
	var frames := resource.direction_columns * resource.direction_rows
	_sprite.frame = posmod(roundi((rad_to_deg(global_rotation) - resource.direction_first_degrees) * frames / 360.0), frames)
	_sprite.global_rotation = 0.0
	_presentation.refresh()

func _on_driver_died() -> void:
	exit()

func _on_driver_exiting() -> void:
	exit()

func _explode() -> void:
	if _destroyed:
		return
	_destroyed = true
	var actor := driver
	exit()
	if is_instance_valid(actor) and actor.status.health > 0.0:
		actor.take_damage(DamageInfo.new(actor.status.health, DamageInfo.Source.COLLISION, self))
	if WorldActionContext.is_live(get_parent()):
		var effect := VehicleExplosion.new()
		effect.position = get_parent().to_local(global_position) if get_parent() is Node2D else global_position
		get_parent().add_child(effect)
		effect.global_position = global_position
	destroyed.emit(self)
	queue_free()
