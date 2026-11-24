class_name PlayerProgression
extends Node

signal experience_changed(display_value: int)
signal perk_learned(id: StringName)
signal perks_reset
signal speed_effects_changed
signal notification_requested

const FIRST_PERK_COST := 200
const LATER_PERK_BASE_COST := 216
const PERK_COST_STEP := 300
const PASSIVE_INTERVAL := 10.0
const PASSIVE_BY_LEVEL: Array[int] = [1, 2, 3, 3]
const MAX_EXPERIENCE := 2147483647
const NOTIFICATION_EXPERIENCE := 100
## 本项目物品 id 50：Nuko Cola。
const NUKO_COLA_PROJECT_ID := 50
const NUKO_COLA_EXPERIENCE := 50
## 本项目物品 id 47：Energy Drink。
const ENERGY_DRINK_PROJECT_ID := 47
const ENERGY_BOOST_SECONDS := 10.0
const RUNNER_SPEED_BONUS := 10.0
const ENERGY_SPEED_BONUS := 25.0

@export var catalog: PerkCatalog = preload("res://progression/perk_catalog.tres")
@export var status: PlayerStatus
var energy_boost_source := RefCounted.new()
var _data := ProgressionData.new()
var _bound_status: PlayerStatus
var _mutating := false
var _passive_error := 0.0
var _energy_error := 0.0
var _energy_start := 0.0
var _energy_elapsed := 0.0
var _last_energy_remaining := 0.0
var experience: int:
	get: return _data.experience
var energy_boost_remaining: float:
	get: return _data.energy_remaining

func _ready() -> void:
	setup_status(status)

func _enter_tree() -> void:
	if is_node_ready():
		setup_status(status)

func _exit_tree() -> void:
	_unbind_status()

func setup_status(value: PlayerStatus) -> void:
	if _mutating:
		return
	_unbind_status()
	status = value
	if not is_instance_valid(status):
		return
	_bound_status = status
	status.perk_query = has_perk
	status.clock_advanced.connect(tick)
	status.consumption_finished.connect(_on_consumption_finished)
	status.died.connect(_on_died)
	if status.health <= 0.0:
		_on_died()

func _unbind_status() -> void:
	if not is_instance_valid(_bound_status):
		_bound_status = null
		return
	if _bound_status.perk_query == has_perk:
		_bound_status.perk_query = Callable()
	for pair in [[_bound_status.clock_advanced, tick],
		[_bound_status.consumption_finished, _on_consumption_finished], [_bound_status.died, _on_died]]:
		if pair[0].is_connected(pair[1]):
			pair[0].disconnect(pair[1])
	_bound_status = null

func display_experience() -> int:
	return experience - ProgressionData.EXPERIENCE_BASELINE

func next_perk_cost() -> int:
	return FIRST_PERK_COST if _data.bought_count == 0 else LATER_PERK_BASE_COST + PERK_COST_STEP * _data.bought_count

func learned_perks() -> Array[StringName]:
	return _data.learned.duplicate()

func has_perk(id: StringName) -> bool:
	return id in _data.learned

func can_buy(id: StringName) -> bool:
	return catalog != null and catalog.has(id) and not has_perk(id) and experience >= next_perk_cost()

func add_xp(amount: float) -> bool:
	if _mutating or not is_finite(amount) or amount < 1.0 or amount != floor(amount) or amount > MAX_EXPERIENCE - experience:
		return false
	_mutating = true
	_data.experience += int(amount)
	_data.emit_changed()
	experience_changed.emit(display_experience())
	_notify_experience()
	_mutating = false
	return true

func buy_perk(id: StringName) -> bool:
	if _mutating or not can_buy(id):
		return false
	_mutating = true
	_data.bought_count += 1
	_learn(id)
	_mutating = false
	return true

func grant_perk(id: StringName) -> bool:
	if _mutating or catalog == null or not catalog.has(id) or has_perk(id):
		return false
	_mutating = true
	_learn(id)
	_mutating = false
	return true

func _learn(id: StringName) -> void:
	_data.learned.append(id)
	_data.emit_changed()
	perk_learned.emit(id)
	_notify_speed_effects()

func reset() -> void:
	if _mutating:
		return
	_mutating = true
	_data = ProgressionData.new()
	_passive_error = 0.0
	_energy_error = 0.0
	_replay_effects()
	_mutating = false

func tick(delta: float) -> void:
	if _mutating or not is_finite(delta) or delta <= 0.0:
		return
	if not is_instance_valid(status) or status.health <= 0.0:
		_on_died()
		return
	var boosted := _data.energy_remaining > 0.0
	if boosted:
		if _data.energy_remaining != _last_energy_remaining:
			_energy_start = _data.energy_remaining
			_energy_elapsed = 0.0
			_energy_error = 0.0
		# Accumulate elapsed time before subtracting so split steps expire at the same deadline.
		var corrected_energy := delta - _energy_error
		var elapsed_energy := _energy_elapsed + corrected_energy
		_energy_error = (elapsed_energy - _energy_elapsed) - corrected_energy
		_energy_elapsed = elapsed_energy
		_data.energy_remaining = maxf(0.0, _energy_start - _energy_elapsed)
		_last_energy_remaining = _data.energy_remaining
	if boosted and _data.energy_remaining == 0.0:
		_notify_speed_effects()
	# 补偿物理步长累加，避免完整十秒仍停在经验边界之前。
	var corrected := delta - _passive_error
	var elapsed := _data.passive_elapsed + corrected
	_passive_error = (elapsed - _data.passive_elapsed) - corrected
	var intervals := floori(elapsed / PASSIVE_INTERVAL)
	_data.passive_elapsed = elapsed - intervals * PASSIVE_INTERVAL
	if intervals > 0:
		add_xp(intervals * PASSIVE_BY_LEVEL[clampi(GameConfig.level, 0, PASSIVE_BY_LEVEL.size() - 1)])

func _on_consumption_finished(project_item_id: int, _result: ItemUseResult) -> void:
	if _mutating or not is_instance_valid(status) or status.health <= 0.0:
		return
	match project_item_id:
		NUKO_COLA_PROJECT_ID:
			add_xp(NUKO_COLA_EXPERIENCE)
		ENERGY_DRINK_PROJECT_ID:
			_data.energy_remaining = ENERGY_BOOST_SECONDS
			_energy_error = 0.0
			_notify_speed_effects()

func _on_died() -> void:
	if _data.energy_remaining > 0.0:
		_data.energy_remaining = 0.0
		_notify_speed_effects()

func _notify_speed_effects() -> void:
	var was_mutating := _mutating
	_mutating = true
	speed_effects_changed.emit()
	_mutating = was_mutating

func _notify_experience() -> void:
	if not _data.notification_shown and experience >= NOTIFICATION_EXPERIENCE \
			and experience >= next_perk_cost() and catalog != null and _data.learned.size() < catalog.entries.size():
		_data.notification_shown = true
		notification_requested.emit()

func to_dict() -> Dictionary:
	return _data.to_dict()

func can_restore() -> bool:
	return not _mutating and catalog != null

func from_dict(record: Dictionary) -> bool:
	if not can_restore():
		return false
	for key in ["experience", "bought_count"]:
		var value: Variant = record.get(key)
		if not (value is int or value is float) or not is_finite(float(value)) or float(value) != floor(float(value)):
			return false
	if record.experience < ProgressionData.EXPERIENCE_BASELINE or record.experience > MAX_EXPERIENCE:
		return false
	if not record.get("learned") is Array or not record.get("notification_shown") is bool:
		return false
	for key in ["passive_elapsed", "energy_remaining"]:
		var value: Variant = record.get(key)
		if not (value is int or value is float) or not is_finite(float(value)) or float(value) < 0.0:
			return false
	if record.passive_elapsed >= PASSIVE_INTERVAL or record.energy_remaining > ENERGY_BOOST_SECONDS:
		return false
	var prepared := ProgressionData.new()
	for value in record.learned:
		if not (value is String or value is StringName):
			return false
		var id := StringName(value)
		if not catalog.has(id) or id in prepared.learned:
			return false
		prepared.learned.append(id)
	if record.bought_count < 0 or record.bought_count > prepared.learned.size():
		return false
	prepared.experience = int(record.experience)
	prepared.bought_count = int(record.bought_count)
	prepared.passive_elapsed = float(record.passive_elapsed)
	prepared.energy_remaining = float(record.energy_remaining)
	prepared.notification_shown = record.notification_shown
	if is_instance_valid(status) and status.health <= 0.0:
		prepared.energy_remaining = 0.0
	_mutating = true
	_data = prepared
	_passive_error = 0.0
	_energy_error = 0.0
	_energy_start = prepared.energy_remaining
	_energy_elapsed = 0.0
	_last_energy_remaining = prepared.energy_remaining
	_replay_effects()
	_mutating = false
	return true

func _replay_effects() -> void:
	perks_reset.emit()
	for id in _data.learned:
		perk_learned.emit(id)
	_notify_speed_effects()
	experience_changed.emit(display_experience())
