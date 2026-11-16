class_name VehicleSpawner
extends Node

signal vehicle_spawned(vehicle: DrivableVehicle)
signal vehicle_destroyed(spawn_id: StringName, type: VehicleResource)
signal driven(type: VehicleResource)

const VEHICLE_SCENE := "res://vehicle/drivable_vehicle.tscn"
const SPAWN_ATTEMPTS_PER_BLOCK := 24
const ROAD_FRONT_MARGIN := 100.0
const ROAD_BACK_MARGIN := 120.0
const SPAWN_CLEARANCE := 2.0
const BLOCKED_RETRY_SECONDS := 1.0
const CLOCK_EPSILON_SECONDS := 1e-9
const PHYSICS_AFTER_VEHICLES := 1
const STRAIGHT_ROADS: Array[WorldGrid.BlockType] = [WorldGrid.BlockType.ROAD_H, WorldGrid.BlockType.ROAD_V]

@export var types: Array[VehicleResource] = [preload("res://vehicle/res/uaz.tres"), preload("res://vehicle/res/volga.tres")]

var _entities: Node2D
var _grid: WorldGrid
var _origin := Vector2.ZERO
var _player: Player
var _rng := RandomNumberGenerator.new()
var _records := {}
var _bound := false
var _updating := false
var _noise_clock := VehicleNoiseClock.new()
var _speed_clock := VehicleSpeedClock.new()
var _restore_suspended := false
var _pending_driver_id := ""

func _enter_tree() -> void:
	process_physics_priority = PHYSICS_AFTER_VEHICLES
	if _bound:
		call_deferred("set_player", _player)

func _exit_tree() -> void:
	for vehicle in vehicles():
		vehicle.input_player = null

func bind(entities: Node2D, grid: WorldGrid, origin: Vector2, world_seed: int) -> bool:
	if _bound or not WorldActionContext.is_live(self) or not WorldActionContext.is_live(entities) \
			or grid == null or not origin.is_finite() or types.is_empty():
		return false
	if entities != get_parent() and not get_parent().is_ancestor_of(entities):
		return false
	var keys := {}
	for type in types:
		if type == null or not type.is_valid() or keys.has(type.key):
			return false
		keys[type.key] = true
	_entities = entities
	_grid = grid
	_origin = origin
	_rng.seed = hash([world_seed, "vehicles"])
	for type in types:
		_records[type.key] = {"type": type, "vehicle": null, "waiting": false,
			"remaining": 0.0, "retry": 0.0, "position": Vector2.ZERO, "rotation": 0.0}
	_bound = true
	return true

func set_player(value: Player) -> void:
	_player = value if WorldActionContext.belongs_to(_entities, value) else null
	for vehicle in vehicles():
		vehicle.input_player = _player

func spawn_initial() -> bool:
	if not _can_update():
		return false
	_updating = true
	for key in _records:
		if not _surface_active():
			break
		var record: Dictionary = _records[key]
		if record.vehicle == null and not record.waiting:
			record.waiting = true
			_spawn(key)
	_updating = false
	return vehicles().size() == _records.size()

func _physics_process(seconds: float) -> void:
	advance(seconds)

func advance(seconds: float) -> void:
	if not _can_update() or not is_finite(seconds) or seconds <= 0.0:
		return
	_updating = true
	_noise_clock.advance(seconds)
	_speed_clock.advance(seconds)
	for key in _records:
		if not _surface_active():
			break
		var record: Dictionary = _records[key]
		if not record.waiting:
			continue
		record.remaining = maxf(0.0, record.remaining - seconds)
		record.retry = maxf(0.0, record.retry - seconds)
		if record.remaining < CLOCK_EPSILON_SECONDS:
			record.remaining = 0.0
		if record.retry < CLOCK_EPSILON_SECONDS:
			record.retry = 0.0
		if record.remaining == 0.0 and record.retry == 0.0:
			_spawn(key)
	_emit_driving_noise()
	_sample_driving_speeds()
	_updating = false

func _sample_driving_speeds() -> void:
	if not _surface_active():
		return
	var eligible: Array[DrivableVehicle] = []
	for vehicle in vehicles():
		if vehicle.can_process() and vehicle.driver != null:
			eligible.append(vehicle)
	if eligible.is_empty() or not _speed_clock.consume_if_due():
		return
	for vehicle in eligible:
		if not _surface_active():
			return
		if WorldActionContext.belongs_to(vehicle, _entities):
			vehicle.sample_driving_speed()

func _emit_driving_noise() -> void:
	if not _surface_active():
		return
	var eligible: Array[DrivableVehicle] = []
	for vehicle in vehicles():
		if vehicle.can_process() and vehicle.motion.speed > DrivableVehicle.NOISE_SPEED:
			eligible.append(vehicle)
	if eligible.is_empty() or not _noise_clock.consume_if_due():
		return
	for vehicle in eligible:
		if not _surface_active():
			return
		if WorldActionContext.belongs_to(vehicle, _entities):
			vehicle.emit_driving_noise()

func vehicles() -> Array[DrivableVehicle]:
	var result: Array[DrivableVehicle] = []
	for record in _records.values():
		var vehicle: DrivableVehicle = record.vehicle if is_instance_valid(record.vehicle) else null
		if WorldActionContext.is_live(vehicle) and not vehicle.is_destroyed():
			result.append(vehicle)
	return result

func to_dict() -> Dictionary:
	if not can_save():
		return {}
	var entries: Array[Dictionary] = []
	var driver_id := _pending_driver_id
	for key in _records:
		var record: Dictionary = _records[key]
		var vehicle: DrivableVehicle = record.vehicle if is_instance_valid(record.vehicle) else null
		if WorldActionContext.is_live(vehicle) and vehicle.driver != null:
			driver_id = String(key)
		entries.append({"spawn_id": String(key), "type": String(record.type.key),
			"spawn_position": [record.position.x, record.position.y], "spawn_rotation": record.rotation,
			"waiting": record.waiting, "respawn_remaining": record.remaining,
			"retry_remaining": record.retry,
			"vehicle": vehicle.to_dict() if WorldActionContext.is_live(vehicle) and not vehicle.is_destroyed() else {}})
	return {"random_seed": str(_rng.seed), "random_state": str(_rng.state),
		"driver_spawn_id": driver_id, "entries": entries}

func can_save() -> bool:
	if _updating or not _bound or not WorldActionContext.is_live(self) or not WorldActionContext.is_live(_entities):
		return false
	for record in _records.values():
		var vehicle: DrivableVehicle = record.vehicle if is_instance_valid(record.vehicle) else null
		if vehicle != null and (not vehicle.can_save() \
				or (vehicle.driver != null and vehicle.driver != _player)):
			return false
		if vehicle == null and not record.waiting and record.position != Vector2.ZERO:
			return false
	return true

static func valid_record(data: Variant, available_types: Array[VehicleResource]) -> bool:
	if not data is Dictionary or not SaveRecord.json_value(data) \
			or not SaveRecord.integer_text(data.get("random_seed")) or not SaveRecord.integer_text(data.get("random_state")) \
			or not data.get("driver_spawn_id") is String or not data.get("entries") is Array \
			or available_types.is_empty() or data.entries.size() != available_types.size():
		return false
	var remaining_types := {}
	for type in available_types:
		if type == null or not type.is_valid() or remaining_types.has(String(type.key)):
			return false
		remaining_types[String(type.key)] = type
	var driver_found: bool = data.driver_spawn_id.is_empty()
	for entry in data.entries:
		if not entry is Dictionary or not entry.get("type") is String or not remaining_types.has(entry.type) \
				or entry.get("spawn_id") != entry.type or not SaveRecord.vector(entry.get("spawn_position")) \
				or not SaveRecord.number(entry.get("spawn_rotation")) or not entry.get("waiting") is bool \
				or not entry.get("vehicle") is Dictionary:
			return false
		if not Vector2(entry.spawn_rotation, 0.0).is_finite():
			return false
		var type: VehicleResource = remaining_types[entry.type]
		remaining_types.erase(entry.type)
		if not SaveRecord.number(entry.get("respawn_remaining"), 0.0, type.respawn_seconds) \
				or not SaveRecord.number(entry.get("retry_remaining"), 0.0, BLOCKED_RETRY_SECONDS):
			return false
		if entry.vehicle.is_empty():
			if not entry.waiting and (entry.respawn_remaining != 0.0 or entry.retry_remaining != 0.0 \
					or entry.spawn_position != [0.0, 0.0] or entry.spawn_rotation != 0.0):
				return false
		elif entry.waiting or entry.respawn_remaining != 0.0 or entry.retry_remaining != 0.0 \
				or not DrivableVehicle.valid_record(entry.vehicle, type) or entry.vehicle.spawn_id != entry.spawn_id:
			return false
		if data.driver_spawn_id == entry.spawn_id:
			if entry.vehicle.is_empty():
				return false
			driver_found = true
	return driver_found

func from_dict(data: Dictionary) -> bool:
	if not can_save() or not vehicles().is_empty() or not valid_record(data, types):
		return false
	var prepared := {}
	for type in types:
		var entry: Dictionary
		for candidate in data.entries:
			if candidate.type == String(type.key):
				entry = candidate
				break
		var vehicle: DrivableVehicle
		if not entry.vehicle.is_empty():
			vehicle = load(VEHICLE_SCENE).instantiate() as DrivableVehicle
			vehicle.configure(type)
			if not vehicle.from_dict(entry.vehicle):
				vehicle.free()
				for record in prepared.values():
					if record.vehicle != null: record.vehicle.free()
				return false
		prepared[type.key] = {"type": type, "vehicle": vehicle, "waiting": entry.waiting,
			"remaining": float(entry.respawn_remaining), "retry": float(entry.retry_remaining),
			"position": Vector2(entry.spawn_position[0], entry.spawn_position[1]), "rotation": float(entry.spawn_rotation)}
	_updating = true
	_restore_suspended = true
	_pending_driver_id = data.driver_spawn_id
	_records = prepared
	_rng.seed = data.random_seed.to_int()
	_rng.state = data.random_state.to_int()
	_noise_clock = VehicleNoiseClock.new()
	_speed_clock = VehicleSpeedClock.new()
	for key in _records:
		var vehicle: DrivableVehicle = _records[key].vehicle
		if vehicle == null: continue
		vehicle.input_player = _player
		vehicle.set_noise_service(self)
		vehicle.destroyed.connect(_on_destroyed.bind(key))
		vehicle.driven.connect(_on_driven)
		_entities.add_child(vehicle)
		vehicle.set_physics_process(false)
	_updating = false
	return true

func restore_driver(actor: Player) -> bool:
	if _updating or not WorldActionContext.belongs_to(_entities, actor):
		return false
	if _pending_driver_id.is_empty():
		return not actor.is_driving()
	var vehicle := vehicle_for(StringName(_pending_driver_id))
	if vehicle == null or not vehicle.restore_driver(actor):
		return false
	_pending_driver_id = ""
	set_player(actor)
	return true

func vehicle_for(spawn_id: StringName) -> DrivableVehicle:
	for vehicle in vehicles():
		if vehicle.spawn_id == spawn_id:
			return vehicle
	return null

func resume_ticks() -> void:
	if _updating or not _pending_driver_id.is_empty() or not _restore_suspended:
		return
	_restore_suspended = false
	for vehicle in vehicles():
		vehicle.set_physics_process(true)

func _can_update() -> bool:
	return not _updating and not _restore_suspended and _surface_active()

func _surface_active() -> bool:
	return _bound and WorldActionContext.is_live(self) and WorldActionContext.is_live(_entities) \
		and can_process() and _entities.can_process()

func _spawn(key: StringName) -> void:
	if not _surface_active():
		return
	var record: Dictionary = _records[key]
	var type := record.type as VehicleResource
	var placement := _find_placement(type)
	if placement.is_empty():
		record.retry = BLOCKED_RETRY_SECONDS
		return
	var vehicle := load(VEHICLE_SCENE).instantiate() as DrivableVehicle
	vehicle.configure(type, type.initial_values(_rng))
	vehicle.spawn_id = key
	vehicle.position = _entities.to_local(placement.position)
	vehicle.rotation = placement.rotation - _entities.global_rotation
	vehicle.input_player = _player if WorldActionContext.belongs_to(_entities, _player) else null
	vehicle.set_noise_service(self)
	record.vehicle = vehicle
	record.position = placement.position
	record.rotation = placement.rotation
	record.waiting = false
	record.remaining = 0.0
	record.retry = 0.0
	vehicle.destroyed.connect(_on_destroyed.bind(key))
	vehicle.driven.connect(_on_driven)
	_entities.add_child(vehicle)
	vehicle_spawned.emit(vehicle)

func _find_placement(type: VehicleResource) -> Dictionary:
	var blocks := _grid.blocks_of(STRAIGHT_ROADS)
	if blocks.is_empty():
		return {}
	var first := _rng.randi_range(0, blocks.size() - 1)
	var road_start := float(WorldGrid.ROAD_START_IN_BLOCK * WorldGrid.TILE_PX)
	var road_end := float(WorldGrid.ROAD_END_IN_BLOCK * WorldGrid.TILE_PX)
	var shape := RectangleShape2D.new()
	shape.size = type.body_size
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.margin = SPAWN_CLEARANCE
	query.collision_mask = PhysicsLayers.WORLD | PhysicsLayers.ENEMY | PhysicsLayers.PLAYER
	for index in range(blocks.size()):
		var block := blocks[(first + index) % blocks.size()]
		var horizontal := _grid.get_block(block) == WorldGrid.BlockType.ROAD_H
		for attempt in range(SPAWN_ATTEMPTS_PER_BLOCK):
			var along := _rng.randf_range(ROAD_FRONT_MARGIN, WorldGrid.BLOCK_PX - ROAD_BACK_MARGIN)
			var cross_fraction := _rng.randf()
			var angle := (0.0 if horizontal else PI * 0.5) + PI * _rng.randi_range(0, 1)
			var centre_offset := type.body_offset.rotated(angle)
			var across_offset := centre_offset.y if horizontal else centre_offset.x
			var across := lerpf(road_start + type.body_size.y * 0.5 + SPAWN_CLEARANCE,
				road_end - type.body_size.y * 0.5 - SPAWN_CLEARANCE, cross_fraction) - across_offset
			var position := _origin + WorldGrid.block_origin_px(block) + (Vector2(along, across) if horizontal else Vector2(across, along))
			query.transform = Transform2D(angle, position + centre_offset)
			if _entities.get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty() \
					and _clear_of_vehicles(position, angle, type.body_size, type.body_offset):
				return {"position": position, "rotation": angle}
	return {}

func _clear_of_vehicles(position: Vector2, angle: float, size: Vector2, offset: Vector2) -> bool:
	var bounds := _body_bounds(position, angle, size, offset).grow(SPAWN_CLEARANCE)
	# Newly added bodies may not be visible to the physics server in this same tick.
	for vehicle in vehicles():
		if bounds.intersects(_body_bounds(vehicle.global_position, vehicle.global_rotation,
				vehicle.resource.body_size, vehicle.resource.body_offset)):
			return false
	return true

func _body_bounds(position: Vector2, angle: float, size: Vector2, offset: Vector2) -> Rect2:
	var extent := Vector2.from_angle(angle).abs() * size.x + Vector2.from_angle(angle + PI * 0.5).abs() * size.y
	return Rect2(position + offset.rotated(angle) - extent * 0.5, extent)

func _on_destroyed(vehicle: DrivableVehicle, key: StringName) -> void:
	var record: Dictionary = _records[key]
	if record.vehicle != vehicle:
		return
	record.vehicle = null
	record.waiting = true
	record.remaining = record.type.respawn_seconds
	record.retry = 0.0
	vehicle_destroyed.emit(key, record.type)

func _on_driven(type: VehicleResource) -> void:
	driven.emit(type)
