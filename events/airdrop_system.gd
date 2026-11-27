class_name AirdropSystem
extends Node

signal crates_changed
signal crate_landed(crate: AirdropCrate)

const CRATE_SCENE := preload("res://events/airdrop_crate.tscn")
const DEFAULT_TABLE := preload("res://loot/airdrop_table.tres")
const RANDOM_SALT := "airdrop"
const RECLAIM_DRIFT_SECONDS := 0.04

var service: LootService
var rng := RandomNumberGenerator.new()
var tables: Dictionary[int, AirdropTable] = {AirdropTable.DropGroup.NORMAL: DEFAULT_TABLE}
var crates: Array[AirdropCrate] = []
var _next_id := 1
var _elapsed := 0.0
var _elapsed_error := 0.0
var _last_reclaim := 0.0
var _restoring := false
var _restore_waiting := false
var _resume_physics := false
var _dropping := false

func setup(loot_service: LootService, map_seed: int) -> void:
	if _restoring or _restore_waiting or _dropping:
		return
	service = loot_service
	rng.seed = hash([map_seed, RANDOM_SALT])

func register_table(group: AirdropTable.DropGroup, table: AirdropTable) -> bool:
	if _restoring or _dropping or table == null or not table.validation_errors().is_empty():
		return false
	tables[group] = table
	return true

func _active() -> bool:
	return not _restoring and not _restore_waiting and not _dropping and WorldActionContext.is_live(self) and can_process() \
		and is_instance_valid(service) and WorldActionContext.is_live(service) and service.can_process() \
		and service.can_spawn_for(self)

func can_save() -> bool:
	return not _restoring and not _dropping

func can_mutate_crates() -> bool:
	return not _restoring and not _restore_waiting and not _dropping

func drop(position: Vector2, group: AirdropTable.DropGroup = AirdropTable.DropGroup.NORMAL) -> AirdropCrate:
	if GameConfig.mode_profile.breach_enabled and group == AirdropTable.DropGroup.NORMAL:
		return null
	var prepared := _prepare_crates([position], [group])
	if prepared.is_empty():
		return null
	var crate: AirdropCrate = prepared[0]
	_dropping = true
	_attach_crates(prepared, [position])
	crates_changed.emit()
	_dropping = false
	return crate

func drop_batch(positions: Array[Vector2], groups: Array[int]) -> bool:
	if positions.size() != groups.size() or positions.is_empty():
		return false
	var prepared := _prepare_crates(positions, groups)
	if prepared.size() != positions.size():
		return false
	_dropping = true
	_attach_crates(prepared, positions)
	crates_changed.emit()
	_dropping = false
	return true

func _prepare_crates(positions: Array[Vector2], groups: Array[int]) -> Array[AirdropCrate]:
	if not _active() or positions.size() != groups.size() or positions.is_empty() \
			or positions.size() > AirdropCrate.MAX_CRATE_ID - _next_id + 1:
		return []
	for index in positions.size():
		var position: Vector2 = positions[index]
		var group: int = groups[index]
		if (GameConfig.mode_profile.breach_enabled and group == AirdropTable.DropGroup.NORMAL) \
				or not position.is_finite() or not tables.has(group) or tables[group] == null \
				or not tables[group].validation_errors().is_empty():
			return []
	var prepared: Array[AirdropCrate] = []
	for index in positions.size():
		var crate := CRATE_SCENE.instantiate() as AirdropCrate
		crate.group = groups[index]
		crate.crate_id = _next_id + index
		crate.system = self
		prepared.append(crate)
	return prepared

func _attach_crates(prepared: Array[AirdropCrate], positions: Array[Vector2]) -> void:
	_next_id += prepared.size()
	for index in prepared.size():
		var crate: AirdropCrate = prepared[index]
		service.entities_root.add_child(crate)
		crate.global_position = positions[index]
		_track(crate)

func _track(crate: AirdropCrate) -> void:
	crates.append(crate)
	crate.landed.connect(_on_landed.bind(crate))
	crate.opened_changed.connect(crates_changed.emit)
	crate.expired.connect(crates_changed.emit)
	crate.tree_exiting.connect(_on_crate_exiting.bind(crate))

func _on_landed(crate: AirdropCrate) -> void:
	crate_landed.emit(crate)
	crates_changed.emit()

func _on_crate_exiting(crate: AirdropCrate) -> void:
	if not WorldActionContext.is_retained(crate):
		crates.erase(crate)
	crates_changed.emit()

func open_crate(crate: AirdropCrate, actor: Player) -> bool:
	if not _active() or not WorldActionContext.is_live(crate) or not crates.has(crate) \
			or not crate.is_active() or not crate.is_landed() or not WorldActionContext.belongs_to(crate, actor) \
			or not actor.can_process() or actor.status.health <= 0.0 or not service.players.has(actor) \
			or not crate.overlaps_area(actor.status.heat_probe) or not tables.has(crate.group):
		return false
	var state := rng.state
	var deliveries := tables[crate.group].roll_deliveries(GameConfig.difficulty, rng)
	if deliveries.is_empty():
		rng.state = state
		return false
	var spawned: Array[WorldItem] = []
	var peak := service.peak_ground_items
	for record in deliveries:
		var item := service.spawn_item_at(crate.global_position, record.project_item_id, crate, rng)
		if item == null:
			for partial in spawned:
				service.unregister_ground_item(partial)
				partial.get_parent().remove_child(partial)
				partial.queue_free()
			service.peak_ground_items = peak
			rng.state = state
			return false
		spawned.append(item)
		if record.has("number") and item.instance is NumberItem:
			item.instance.number = record.number
		if record.has("durability") and item.instance is DurabilityItem:
			item.instance.durability = record.durability
		if record.has("loaded") and item.instance is RangedWeapon:
			item.instance.round = null
			if record.loaded > 0:
				var ammo := ItemCreator.create_from_resource(item.instance.get_resource().ammo_types[0]) as NumberItem
				ammo.number = record.loaded
				item.instance.round = ammo
	crate.begin_fade(true)
	return true

func _physics_process(delta: float) -> void:
	tick(delta)

func tick(seconds: float) -> void:
	if not _active() or not is_finite(seconds) or seconds <= 0.0:
		return
	var increment := seconds - _elapsed_error
	var end := _elapsed + increment
	_elapsed_error = (end - _elapsed) - increment
	while _elapsed < end:
		var check := _next_reclaim_check(end)
		if check.is_empty():
			_advance_crates(end - _elapsed)
			_elapsed = end
			break
		var check_time: float = check.time
		_advance_crates(check_time - _elapsed)
		_elapsed = check_time
		_last_reclaim += AirdropCrate.RECLAIM_INTERVAL
		if _elapsed >= _last_reclaim + RECLAIM_DRIFT_SECONDS:
			_last_reclaim = _elapsed
		var players: Array[Player] = []
		for actor in get_tree().get_nodes_in_group(&"player"):
			if actor is Player and WorldActionContext.is_live(actor) \
					and service.entities_root.is_ancestor_of(actor):
				players.append(actor)
		if WorldActionContext.is_live(check.crate):
			check.crate.reclaim(players)

func _next_reclaim_check(end: float) -> Dictionary:
	var result := {}
	for crate in active_crates():
		var eligible_time := _elapsed + maxf(0.0, AirdropCrate.DESCENT_SECONDS + AirdropCrate.LIFETIME_SECONDS - crate.age)
		# The lifetime event runs after reclaim evaluation; eligibility at this step's end waits for the next step.
		if eligible_time >= end and not crate.is_reclaim_eligible():
			continue
		var check_time := maxf(eligible_time, _last_reclaim + AirdropCrate.RECLAIM_INTERVAL)
		if check_time <= _elapsed:
			check_time = end
		if check_time <= end and (result.is_empty() or check_time < result.time):
			result = {"time": check_time, "crate": crate}
	return result

func _advance_crates(seconds: float) -> void:
	for crate in crates.duplicate():
		if WorldActionContext.is_live(crate) and service.entities_root.is_ancestor_of(crate):
			crate.advance(seconds)
		elif not WorldActionContext.is_retained(crate) or not service.entities_root.is_ancestor_of(crate):
			crates.erase(crate)

func active_crates() -> Array[AirdropCrate]:
	var result: Array[AirdropCrate] = []
	for crate in crates:
		if WorldActionContext.is_live(crate) and crate.is_active() \
				and WorldActionContext.belongs_to(self, crate):
			result.append(crate)
	return result

func to_dict() -> Dictionary:
	var records: Array[Dictionary] = []
	for crate in crates:
		if WorldActionContext.is_retained(crate) and service.entities_root.is_ancestor_of(crate):
			records.append(crate.to_dict())
	return {"next_id": _next_id, "rng_seed": str(rng.seed), "rng_state": str(rng.state), "crates": records,
		"elapsed": _elapsed, "elapsed_error": _elapsed_error, "last_reclaim": _last_reclaim}

func valid_record(data: Dictionary) -> bool:
	if not SaveRecord.json_value(data) or not SaveRecord.integer(data.get("next_id"), 1, AirdropCrate.MAX_CRATE_ID + 1) \
			or not SaveRecord.integer_text(data.get("rng_seed")) or not SaveRecord.integer_text(data.get("rng_state")) \
			or not data.get("crates") is Array:
		return false
	for key in ["elapsed", "elapsed_error", "last_reclaim"]:
		if not SaveRecord.number(data.get(key)):
			return false
	if data.elapsed < 0.0 or data.last_reclaim < 0.0 or data.last_reclaim > data.elapsed \
			or absf(data.elapsed_error) > maxf(AirdropCrate.CLOCK_ABSOLUTE_TOLERANCE, data.elapsed * AirdropCrate.CLOCK_RELATIVE_TOLERANCE):
		return false
	var ids: Array[int] = []
	for record in data.crates:
		if not record is Dictionary or not AirdropCrate.valid_record(record) \
				or not tables.has(int(record.group)) or tables[int(record.group)] == null \
				or not tables[int(record.group)].validation_errors().is_empty() \
				or int(record.crate_id) in ids or record.crate_id >= data.next_id \
				or record.age > data.elapsed + AirdropCrate.CLOCK_ABSOLUTE_TOLERANCE:
			return false
		ids.append(int(record.crate_id))
	return true

func can_restore(data: Dictionary) -> bool:
	return not _restoring and not _dropping and WorldActionContext.is_live(self) and WorldActionContext.is_live(service) \
		and WorldActionContext.is_live(service.entities_root) and service.owns_context(self) and valid_record(data)

func from_dict(data: Dictionary, defer_activation := false) -> bool:
	if not can_restore(data):
		return false
	_restoring = true
	var prepared: Array[AirdropCrate] = []
	for record in data.crates:
		var crate := CRATE_SCENE.instantiate() as AirdropCrate
		prepared.append(crate)
		crate.system = self
		crate.name = "Airdrop_%d" % int(record.crate_id)
		if not crate.from_dict(record):
			for partial in prepared:
				partial.free()
			_restoring = false
			return false
	for crate in crates.duplicate():
		if is_instance_valid(crate) and crate.system == self:
			if crate.tree_exiting.is_connected(_on_crate_exiting.bind(crate)):
				crate.tree_exiting.disconnect(_on_crate_exiting.bind(crate))
			if crate.get_parent() != null:
				crate.get_parent().remove_child(crate)
			crate.queue_free()
	crates.clear()
	_next_id = int(data.next_id)
	rng.seed = data.rng_seed.to_int()
	rng.state = data.rng_state.to_int()
	_elapsed = data.elapsed
	_elapsed_error = data.elapsed_error
	_last_reclaim = data.last_reclaim
	for crate in prepared:
		service.entities_root.add_child(crate)
		_track(crate)
	if defer_activation and not _restore_waiting:
		_resume_physics = is_physics_processing()
		set_physics_process(false)
	elif _restore_waiting and not defer_activation:
		set_physics_process(_resume_physics)
	_restore_waiting = defer_activation
	crates_changed.emit()
	_restoring = false
	return true

func resume_ticks() -> bool:
	if _restoring or _dropping or not WorldActionContext.is_live(self) or not WorldActionContext.is_live(service) \
			or not service.can_spawn_for(self):
		return false
	if _restore_waiting:
		_restore_waiting = false
		set_physics_process(_resume_physics)
		# Loading may have synchronized contacts while opening was suspended.
		for crate in active_crates():
			if crate.is_landed():
				for sensor in crate.get_overlapping_areas():
					crate._on_sensor_entered(sensor)
	return true
