class_name BreachWaveController
extends Node

signal state_changed
signal wave_started(wave: int, multiplier: int, enemy_count: int)
signal wave_cleared(wave: int)
signal supplies_requested(first_group: int, second_group: int)
signal noise_requested(position: Vector2, radius: float)

const WAVE_COUNT := 6
const NOISE_RADIUS := 4000.0
const SPAWN_RADIUS := 900.0
const SPAWN_MIN_DISTANCE := -50.0
const SPAWN_ANGLE_SPREAD := PI / 6.0
const SPAWN_POSITION_ATTEMPTS := 32
const STATUS_MAX := 100.0
const BUTTON_DISABLED := 0
const BUTTON_INITIAL := 1
const NEXT_WAVE_BUTTON_OFFSET := 2
const NORMAL := preload("res://creature/resources/zed_normal.tres")
const FAST := preload("res://creature/resources/zed_fast.tres")
const ARMY := preload("res://creature/resources/zed_army.tres")
const SHOOTER := preload("res://creature/resources/zed_shooter.tres")
const TABLE: BreachWaveTable = preload("res://game/breach_wave_table.tres")

var world: GameWorld
var spawner: CreatureSpawner
var player: Player
var center := Vector2.ZERO
var wave_number := 0
var multiplier := 1
var preparing := true
var active_wave := 0
var button_type := BUTTON_INITIAL
var spawn_positions: Array[Vector2] = []
var _tracked: Dictionary = {}
var _noise_left := 0.0
var _noise_bus: NoiseBus
var _completing := false

static func _resource_for_id(resource_id: StringName) -> CreatureResource:
	for resource in [NORMAL, FAST, ARMY, SHOOTER]:
		if resource.id == resource_id:
			return resource
	return null

func _physics_process(delta: float) -> void:
	tick(delta)

func setup(owner_world: GameWorld, owner_spawner: CreatureSpawner, owner_player: Player, center_position: Vector2) -> bool:
	if _completing or (is_instance_valid(world) and world != owner_world and not preparing):
		return false
	if is_instance_valid(spawner) and spawner.creature_spawned.is_connected(_on_creature_spawned):
		spawner.creature_spawned.disconnect(_on_creature_spawned)
	if is_instance_valid(world) and world.creature_killed.is_connected(_on_world_creature_killed):
		world.creature_killed.disconnect(_on_world_creature_killed)
	if is_instance_valid(_noise_bus) and noise_requested.is_connected(_noise_bus.emit_noise):
		noise_requested.disconnect(_noise_bus.emit_noise)
	world = owner_world
	spawner = owner_spawner
	set_player(owner_player)
	center = center_position
	if is_instance_valid(spawner) and not spawner.creature_spawned.is_connected(_on_creature_spawned):
		spawner.creature_spawned.connect(_on_creature_spawned)
	if is_instance_valid(world) and not world.creature_killed.is_connected(_on_world_creature_killed):
		world.creature_killed.connect(_on_world_creature_killed)
	_noise_bus = world.get_node_or_null("NoiseBus") as NoiseBus if is_instance_valid(world) else null
	if _noise_bus != null and not noise_requested.is_connected(_noise_bus.emit_noise):
		noise_requested.connect(_noise_bus.emit_noise)
	return true

func set_spawn_positions(values: Array[Vector2]) -> void:
	spawn_positions = values.duplicate()

func set_player(value: Player) -> void:
	player = value if is_instance_valid(value) and is_instance_valid(world) and world.is_ancestor_of(value) else null

func refresh_tracked_members() -> void:
	_prune_tracked()

func press_button() -> bool:
	if _completing or not _world_active() or not preparing or not is_instance_valid(spawner) \
			or not is_instance_valid(player) or player != world.player or not player.is_inside_tree() \
			or player.status.health <= 0.0:
		return false
	var next := (active_wave % WAVE_COUNT) + 1
	if not TABLE.validation_errors().is_empty():
		return false
	var entry: BreachWave = TABLE.waves[next - 1]
	_prune_tracked()
	if not _tracked.is_empty():
		return false
	var random_state := spawner.rng.state
	var positions_rng := _spawn_rng(wave_number + 1)
	var count := 0
	count += _spawn_many(NORMAL, entry.normal_count * multiplier, positions_rng)
	count += _spawn_many(FAST, entry.fast_count * multiplier, positions_rng)
	count += _spawn_many(ARMY, entry.army_count * multiplier, positions_rng)
	count += _spawn_many(SHOOTER, entry.shooter_count * multiplier, positions_rng)
	if count != entry.total(multiplier) or count <= 0:
		for reference in _tracked.values():
			var creature := reference.get_ref() as CreatureBody
			if is_instance_valid(creature):
				creature.remove_quietly()
		tracked_clear()
		spawner.rng.state = random_state
		return false
	_restore_status()
	active_wave = next
	wave_number += 1
	preparing = false
	button_type = BUTTON_DISABLED
	wave_started.emit(active_wave, multiplier, count)
	state_changed.emit()
	return true

func tick(delta: float) -> void:
	if not _world_active() or not is_finite(delta) or delta <= 0.0:
		return
	_noise_left -= delta
	if _noise_left <= 0.0:
		_noise_left += 1.0
		noise_requested.emit(center, NOISE_RADIUS)
	if not preparing:
		_prune_tracked()
		if _tracked.is_empty():
			_complete_wave()

func _world_active() -> bool:
	return is_instance_valid(world) and world.is_inside_tree() and world.is_world_ready \
		and world.can_process() and can_process() and not get_tree().paused

func _spawn_rng(cumulative_wave: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	var world_seed := world.ground.world_seed if is_instance_valid(world) and world.ground != null else 0
	rng.seed = hash([world_seed, cumulative_wave, "breach_spawn_positions"])
	return rng

func _spawn_many(resource: CreatureResource, count: int, positions_rng: RandomNumberGenerator) -> int:
	var spawned := 0
	for index in count:
		var edge := center + Vector2.RIGHT.rotated(positions_rng.randf_range(0.0, TAU)) * SPAWN_RADIUS
		if not spawn_positions.is_empty():
			edge = spawn_positions[positions_rng.randi_range(0, spawn_positions.size() - 1)]
		if not edge.is_finite() or (spawner.world_bounds.has_area() and not spawner.world_bounds.has_point(edge)):
			continue
		var offset := edge - center
		var outward := Vector2(signf(offset.x), 0) if absf(offset.x) > absf(offset.y) else Vector2(0, signf(offset.y))
		for attempt in SPAWN_POSITION_ATTEMPTS:
			var direction := outward.rotated(positions_rng.randf_range(-SPAWN_ANGLE_SPREAD, SPAWN_ANGLE_SPREAD))
			var at := edge + direction * positions_rng.randf_range(SPAWN_MIN_DISTANCE, SPAWN_RADIUS)
			var creature := spawner.spawn(resource, at, true)
			if creature != null:
				_track_creature(creature)
				spawned += 1
				break
	return spawned

func _track_creature(creature: CreatureBody) -> void:
	_tracked[creature.get_instance_id()] = weakref(creature)
	if not creature.tree_exiting.is_connected(_on_tracked_exiting.bind(creature)):
		creature.tree_exiting.connect(_on_tracked_exiting.bind(creature))

func _on_creature_spawned(creature: CreatureBody) -> void:
	if not preparing and creature.get_instance_id() in _tracked:
		_track_creature(creature)

func _on_world_creature_killed(creature: CreatureBody, _killer: Node) -> void:
	_tracked.erase(creature.get_instance_id())

func _on_tracked_exiting(creature: CreatureBody) -> void:
	if not is_instance_valid(world) or world.is_queued_for_deletion() or not world.is_ancestor_of(creature) \
			or creature.is_queued_for_deletion():
		_tracked.erase(creature.get_instance_id())

func _prune_tracked() -> void:
	for id in _tracked.keys():
		var creature := _tracked[id].get_ref() as CreatureBody
		if creature == null or creature.is_dead or creature.is_queued_for_deletion() \
				or not is_instance_valid(world) or not world.is_ancestor_of(creature):
			_tracked.erase(id)

func _complete_wave() -> void:
	if preparing or _completing:
		return
	var completed := active_wave
	var groups := _supply_groups(completed)
	_completing = true
	if not is_instance_valid(world) or not world.commit_breach_supplies(groups[0], groups[1]):
		_completing = false
		return
	preparing = true
	button_type = completed + NEXT_WAVE_BUTTON_OFFSET
	if completed == WAVE_COUNT:
		multiplier += 1
	supplies_requested.emit(groups[0], groups[1])
	wave_cleared.emit(completed)
	state_changed.emit()
	_completing = false

func _supply_groups(completed: int) -> Array[int]:
	match completed:
		1: return [AirdropTable.DropGroup.WEAPONS_AMMO, AirdropTable.DropGroup.ELITE_WEAPONS]
		2: return [AirdropTable.DropGroup.MEDICAL, AirdropTable.DropGroup.ADVANCED_WEAPONS]
		3: return [AirdropTable.DropGroup.DEFENSE_SUPPLIES, AirdropTable.DropGroup.ADVANCED_WEAPONS]
		4: return [AirdropTable.DropGroup.MAINTENANCE, AirdropTable.DropGroup.ADVANCED_WEAPONS]
		5, 6:
			var first_options: Array[int] = [AirdropTable.DropGroup.ELITE_WEAPONS,
				AirdropTable.DropGroup.DEFENSE_SUPPLIES, AirdropTable.DropGroup.MEDICAL,
				AirdropTable.DropGroup.MAINTENANCE]
			var second_options: Array[int] = [AirdropTable.DropGroup.WEAPONS_AMMO,
				AirdropTable.DropGroup.ADVANCED_WEAPONS]
			var world_seed := world.ground.world_seed if is_instance_valid(world) and world.ground != null else 0
			var reward_multiplier := multiplier + 1 if completed == WAVE_COUNT else multiplier
			var seed := hash([world_seed, wave_number, reward_multiplier, "breach_supplies"])
			var first_index := absi(seed) % first_options.size()
			var second_index := absi(seed / first_options.size()) % second_options.size()
			return [first_options[first_index], second_options[second_index]]
		_: return [AirdropTable.DropGroup.WEAPONS_AMMO, AirdropTable.DropGroup.ADVANCED_WEAPONS]

func _restore_status() -> void:
	if not is_instance_valid(player) or player.status == null:
		return
	player.status.hunger = STATUS_MAX
	player.status.thirst = STATUS_MAX
	player.status.temperature = STATUS_MAX
	player.status.cure_infection()

func tracked_clear() -> void:
	_tracked.clear()

func to_dict() -> Dictionary:
	var active_creatures: Array[Dictionary] = []
	if not preparing:
		_prune_tracked()
		for id in _tracked.keys():
			var creature := _tracked[id].get_ref() as CreatureBody
			if creature == null or creature.is_dead or not creature.is_inside_tree():
				continue
			active_creatures.append({
				"resource_id": str(creature.resource.id),
				"position": [creature.global_position.x, creature.global_position.y],
				"health": creature.status.health,
				"facing": [creature.facing.x, creature.facing.y],
				"rng": SaveRecord.rng_to_dict(creature.rng),
			})
	return {"wave_number": wave_number, "multiplier": multiplier, "preparing": preparing,
		"active_wave": active_wave, "button_type": button_type, "active_creatures": active_creatures}

static func valid_record(data: Dictionary) -> bool:
	if not ((data.size() == 5 or data.size() == 6) and SaveRecord.integer(data.get("wave_number"), 0, 2147483647) \
		and SaveRecord.integer(data.get("multiplier"), 1, 2147483647) \
		and data.get("preparing") is bool and SaveRecord.integer(data.get("active_wave"), 0, WAVE_COUNT) \
		and SaveRecord.integer(data.get("button_type"), BUTTON_DISABLED, WAVE_COUNT + NEXT_WAVE_BUTTON_OFFSET)):
		return false
	var cumulative := int(data.wave_number)
	var cycle_wave := 0 if cumulative == 0 else (cumulative - 1) % WAVE_COUNT + 1
	var cycle_multiplier := 1 if cumulative == 0 else floori(float(cumulative - 1) / WAVE_COUNT) + 1
	if data.preparing and cycle_wave == WAVE_COUNT:
		cycle_multiplier += 1
	var expected_button := BUTTON_DISABLED
	if data.preparing:
		expected_button = BUTTON_INITIAL if cumulative == 0 else cycle_wave + NEXT_WAVE_BUTTON_OFFSET
	if int(data.active_wave) != cycle_wave or int(data.multiplier) != cycle_multiplier \
			or int(data.button_type) != expected_button or (cumulative == 0 and not data.preparing):
		return false
	if data.size() == 5:
		return true
	if not data.get("active_creatures") is Array or (data.preparing and not data.active_creatures.is_empty()):
		return false
	var available: Dictionary = {}
	if int(data.active_wave) > 0:
		var entry: BreachWave = TABLE.waves[int(data.active_wave) - 1]
		available = {NORMAL.id: entry.normal_count * int(data.multiplier), FAST.id: entry.fast_count * int(data.multiplier),
			ARMY.id: entry.army_count * int(data.multiplier), SHOOTER.id: entry.shooter_count * int(data.multiplier)}
	for record in data.active_creatures:
		if not record is Dictionary or record.size() != 5 or not record.get("resource_id") is String \
				or not SaveRecord.vector(record.get("position")) or not SaveRecord.vector(record.get("facing")) \
				or not SaveRecord.valid_rng(record.get("rng")):
			return false
		var resource := _resource_for_id(StringName(record.resource_id))
		if resource == null or int(available.get(resource.id, 0)) <= 0 \
				or not SaveRecord.integer(record.rng.seed.to_int(), 0, 4294967295):
			return false
		available[resource.id] -= 1
		var rng := RandomNumberGenerator.new()
		rng.seed = record.rng.seed.to_int()
		var skin := resource.pick_skin(rng)
		var max_health := skin.max_health if skin != null and skin.max_health > 0 else resource.max_health
		if not SaveRecord.number(record.get("health"), 0.0, float(max_health)) or float(record.health) <= 0.0:
			return false
	return true

func from_dict(data: Dictionary) -> bool:
	if _completing or not valid_record(data):
		return false
	_prune_tracked()
	if not _tracked.is_empty():
		return false
	var created: Array[CreatureBody] = []
	if not data.preparing:
		if not is_instance_valid(spawner):
			return false
		var entry: BreachWave = TABLE.waves[int(data.active_wave) - 1]
		if data.has("active_creatures"):
			for record in data.active_creatures:
				var resource := _resource_for_id(StringName(record.resource_id))
				var creature := spawner.restore(resource, Vector2(record.position[0], record.position[1]), record.rng.seed.to_int())
				if creature == null:
					for previous in created:
						previous.remove_quietly()
					return false
				creature.facing = Vector2(record.facing[0], record.facing[1])
				creature.status.health = float(record.health)
				SaveRecord.restore_rng(creature.rng, record.rng)
				created.append(creature)
		else:
			var expected := entry.total(int(data.multiplier))
			var positions_rng := _spawn_rng(int(data.wave_number))
			var restored := 0
			restored += _spawn_many(NORMAL, entry.normal_count * int(data.multiplier), positions_rng)
			restored += _spawn_many(FAST, entry.fast_count * int(data.multiplier), positions_rng)
			restored += _spawn_many(ARMY, entry.army_count * int(data.multiplier), positions_rng)
			restored += _spawn_many(SHOOTER, entry.shooter_count * int(data.multiplier), positions_rng)
			if restored != expected:
				for reference in _tracked.values():
					var creature := reference.get_ref() as CreatureBody
					if creature != null:
						creature.remove_quietly()
				tracked_clear()
				return false
	wave_number = int(data.wave_number)
	multiplier = int(data.multiplier)
	preparing = data.preparing
	active_wave = int(data.active_wave)
	button_type = int(data.button_type)
	for creature in created:
		_track_creature(creature)
	state_changed.emit()
	return true
