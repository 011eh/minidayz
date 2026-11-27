class_name PlayerStatus
extends CharacterStatus

signal status_changed
signal bleeding_state_changed(value: bool)
signal sick_state_changed(value: bool)
signal restore_state_changed(state: int)
signal item_use_state_changed(using_item: bool)
signal item_use_started(type: NumberItemResource, kind: ItemUseKind)
signal consumption_finished(project_item_id: int, result: ItemUseResult)
signal bandage_finished(project_item_id: int, stopped_bleeding: bool)
signal vitamins_state_changed(active: bool)
signal clock_advanced(seconds: float)
signal radiation_sampled(intensity: float)

enum { NOT_RESTORING, RESTORING, FAST_RESTORING }
enum ItemUseKind { CONSUME, BANDAGE }

const STATUS_UPDATE_INTERVAL := 1.0
const STARVATION_DAMAGE_PER_SECOND := 1.0 / 5.0
const COLD_DAMAGE_PER_SECOND := 0.25 / 5.0
const BASE_BLEED_RATE := 0.5
const BLEED_SECONDS := 60.0
const MAX_STATUS_VALUE := 100.0
const INFECTION_CHECK_SECONDS := 5.0
const INFECTION_DECAY_PER_SECOND := 1.0 / 5.0
const COLD_INFECTION_CHANCE := 0.44
const INFECTION_RECOVERY_CHANCE := 0.5
const HEATSTROKE_THRESHOLD := 100.0
const HEATSTROKE_HEALTH := 5.0
const CAMEL_THIRST_PER_SECOND := 0.3 / 5.0
const HAMSTER_HUNGER_PER_SECOND := 0.3 / 5.0
const REGEN_PERK_HEALTH_LIMIT := 50.0
const METABOLISM_BLEED_FACTOR := 0.5
const RADIATION_EXPOSURE_SECONDS := 1.0
const RADIATION_DAMAGE_SECONDS := 5.0
const RADIATION_DAMAGE_DIVISOR := 25.0
const RADIATION_DECAY := 0.5
const EFFECT_CLOCK_EPSILON := 1.0e-12
var values := SurvivalStats.new()
var _last_values := {}
var _last_restore_state := NOT_RESTORING
var _restored := false
var _restoring_state := false
var is_sick: bool:
	get: return values.is_sick
	set(value):
		if values.is_sick != value:
			values.is_sick = value
			sick_state_changed.emit(value)
			_notify_changed()
var is_bleeding: bool:
	get: return values.is_bleeding
	set(value):
		if values.is_bleeding != value:
			values.is_bleeding = value
			bleed_remaining = BLEED_SECONDS if value else 0.0
			bleeding_state_changed.emit(value)
			_notify_changed()
var bleed_remaining: float:
	get: return values.bleed_remaining
	set(value): values.bleed_remaining = value
@export var damage_receiver: PlayerDamageReceiver
@export var inventory: PlayerInventory
@export var heat_probe: HeatProbe
var time_system: GameClock
var weather_system: GameWeather
var survival_rng := RandomNumberGenerator.new()
var perk_query: Callable
var instantaneous_temperature := 0.0
var radiation_query: Callable
var radiation_active_query: Callable
var preserve_vitamins_on_death := false
var radiation: float:
	get: return values.radiation
	set(value):
		if is_finite(value):
			values.radiation = clampf(value, 0.0, MAX_STATUS_VALUE)
			_notify_changed()
var vitamins_active: bool:
	get: return _vitamin_deadline > _time and is_finite(_vitamin_deadline)
var vitamin_remaining: float:
	get: return maxf(0.0, _vitamin_deadline - _time) if vitamins_active else 0.0
var pending_consumption_id: int:
	get: return _item_resource.id if _item_resource != null else -1
var hunger_decrease_rate: float
var thirst_decrease_rate: float
var health_restore_rate: float
var bleed_rate := BASE_BLEED_RATE
var hunger: float:
	get: return values.hunger
	set(value):
		values.hunger = clampf(value, 0.0, MAX_STATUS_VALUE)
		_notify_changed()
var thirst: float:
	get: return values.thirst
	set(value):
		values.thirst = clampf(value, 0.0, MAX_STATUS_VALUE)
		_notify_changed()
var temperature: float:
	get: return values.temperature
	set(value):
		values.temperature = clampf(value, 0.0, MAX_STATUS_VALUE)
		_notify_changed()

var item_use_remaining: float:
	get: return maxf(0.0, action_runner.deadline - _time) if action_runner.active else 0.0
var status_update_remaining: float:
	get: return maxf(0.0, _next_status_at - _time)
var clock_time: float:
	get: return _time
var _item_resource: NumberItemResource
var action_runner := TimedActionRunner.new()
var _action_save := {}
var _natural_restore_rate := 0.0
var _time := 0.0
var _next_status_at := STATUS_UPDATE_INTERVAL
var _clock_error := 0.0
var _status_elapsed := 0.0
var _next_infection_at := INFECTION_CHECK_SECONDS
var _next_radiation_exposure_at := RADIATION_EXPOSURE_SECONDS
var _next_radiation_damage_at := RADIATION_DAMAGE_SECONDS
var _radiation_clock_running := false
var _frozen_exposure_remaining := RADIATION_EXPOSURE_SECONDS
var _frozen_damage_remaining := RADIATION_DAMAGE_SECONDS
var _vitamin_deadline := INF
var _vitamin_seconds := 0.0

signal settled

func _init() -> void:
	died.connect(_on_status_died)
	action_runner.active_changed.connect(_on_action_changed)

func _ready() -> void:
	if not _restored:
		super._ready()
	if is_instance_valid(damage_receiver) and not damage_receiver.hit_taken.is_connected(_on_hit):
		damage_receiver.hit_taken.connect(_on_hit)
	speed = 100
	_apply_difficulty(GameConfig.difficulty)
	GameConfig.difficulty_changed.connect(_apply_difficulty)

func _physics_process(delta: float) -> void:
	if health > 0.0:
		_advance_clock(delta)

func _apply_difficulty(_difficulty: int) -> void:
	hunger_decrease_rate = GameConfig.scale(&"starving_5s") / GameConfig.ORIGINAL_STATUS_INTERVAL
	thirst_decrease_rate = GameConfig.scale(&"thirsty_5s") / GameConfig.ORIGINAL_STATUS_INTERVAL
	_natural_restore_rate = GameConfig.scale(&"regen_5s") / GameConfig.ORIGINAL_STATUS_INTERVAL
	health_restore_rate = _natural_restore_rate

func tick(delta: float = STATUS_UPDATE_INTERVAL) -> void:
	if _restoring_state or delta <= 0.0 or not is_finite(delta) or health <= 0.0:
		return
	_advance_clock(delta, true)

func _advance_clock(delta: float, settle_end: bool = false) -> void:
	# 补偿浮点累加误差，使 60 个物理步长仍在一秒边界结算；事件拆分不丢帧末余量。
	var adjusted_delta := delta - _clock_error
	var end := _time + adjusted_delta
	_clock_error = (end - _time) - adjusted_delta
	while _time < end and health > 0.0:
		var radiation_active := _radiation_can_advance()
		_sync_radiation_clock(radiation_active)
		var boundary := minf(end, minf(_next_status_at, minf(_next_infection_at, \
			minf(_vitamin_deadline, action_runner.deadline))))
		if radiation_active:
			boundary = minf(boundary, minf(_next_radiation_exposure_at, _next_radiation_damage_at))
		var elapsed := boundary - _time
		_status_elapsed += elapsed
		if vitamins_active:
			_vitamin_seconds += elapsed
		_time = boundary
		if radiation_active and _time >= _next_radiation_exposure_at:
			_next_radiation_exposure_at += RADIATION_EXPOSURE_SECONDS
			_sample_radiation()
		if radiation_active and _time >= _next_radiation_damage_at:
			_next_radiation_damage_at += RADIATION_DAMAGE_SECONDS
			if health > 0.0 and _radiation_can_advance():
				health -= radiation / RADIATION_DAMAGE_DIVISOR
				radiation -= RADIATION_DECAY
		# 同时到期时先结算状态损耗，死亡不能被待生效物品或回血复活。
		# 手动步进结算末尾不足一个周期的状态量，且仍先于末尾物品效果生效。
		if _time >= _next_status_at or (settle_end and _time >= end):
			_settle_status()
			_next_status_at = _time + STATUS_UPDATE_INTERVAL
		if _time >= _next_infection_at:
			_next_infection_at += INFECTION_CHECK_SECONDS
			_check_infection()
		if _time >= _vitamin_deadline:
			_vitamin_deadline = INF
			vitamins_state_changed.emit(false)
			_notify_changed()
		if elapsed > 0.0:
			clock_advanced.emit(elapsed)
		if _time >= action_runner.deadline:
			action_runner.finish()

func _radiation_can_advance() -> bool:
	return radiation_query.is_valid() and (not radiation_active_query.is_valid() or bool(radiation_active_query.call()))

func _sync_radiation_clock(active: bool) -> void:
	if active == _radiation_clock_running:
		return
	if active:
		_next_radiation_exposure_at = _time + _frozen_exposure_remaining
		_next_radiation_damage_at = _time + _frozen_damage_remaining
	else:
		# Frozen fractions must not drift as unrelated status clocks advance.
		_frozen_exposure_remaining = _radiation_exposure_remaining()
		_frozen_damage_remaining = _radiation_damage_remaining()
	_radiation_clock_running = active

func _radiation_exposure_remaining() -> float:
	return clampf(_next_radiation_exposure_at - _time, 0.0, RADIATION_EXPOSURE_SECONDS) \
		if _radiation_clock_running else _frozen_exposure_remaining

func _radiation_damage_remaining() -> float:
	return clampf(_next_radiation_damage_at - _time, 0.0, RADIATION_DAMAGE_SECONDS) \
		if _radiation_clock_running else _frozen_damage_remaining

func _sample_radiation() -> void:
	if health <= 0.0 or not _radiation_can_advance():
		return
	var intensity := float(radiation_query.call())
	if not is_finite(intensity):
		return
	if intensity >= 0.0:
		var exposure := intensity - compute_temperature_delta()
		if exposure >= 0.0 and exposure <= 3.0:
			radiation += 0.5
		elif exposure >= 4.0 and exposure <= 7.0:
			radiation += 1.0
		elif exposure >= 8.0:
			radiation += 2.0
	radiation_sampled.emit(maxf(0.0, intensity))

func _settle_status() -> void:
	var elapsed := _status_elapsed
	_status_elapsed = 0.0
	var hunger_next := hunger
	var thirst_next := thirst
	if not GameConfig.mode_profile.disables_survival:
		hunger_next -= hunger_decrease_rate * elapsed
		thirst_next -= thirst_decrease_rate * elapsed
	if has_survival_perk(&"hamster"):
		hunger_next += HAMSTER_HUNGER_PER_SECOND * elapsed
	if has_survival_perk(&"camel"):
		thirst_next += CAMEL_THIRST_PER_SECOND * elapsed
	hunger = hunger_next
	thirst = thirst_next
	instantaneous_temperature = compute_temperature_delta()
	var temperature_next := temperature + instantaneous_temperature / 2.0 / INFECTION_CHECK_SECONDS * elapsed
	var bleeding_time := 0.0
	if is_bleeding:
		bleeding_time = elapsed if bleed_remaining == SurvivalStats.NO_BLEED_TIMEOUT else minf(elapsed, bleed_remaining)
	var decrease := STARVATION_DAMAGE_PER_SECOND * (int(hunger_next < 0.0) + int(thirst_next < 0.0)) \
		+ COLD_DAMAGE_PER_SECOND * int(temperature_next < 0.0 and instantaneous_temperature < 0.0)
	temperature = temperature_next
	var bleeding_rate := bleed_rate * (METABOLISM_BLEED_FACTOR if has_survival_perk(&"metabolism") else 1.0)
	health -= decrease * elapsed + bleeding_rate * bleeding_time
	if is_bleeding and bleed_remaining != SurvivalStats.NO_BLEED_TIMEOUT:
		bleed_remaining = maxf(0.0, bleed_remaining - elapsed)
		if bleed_remaining == 0.0:
			is_bleeding = false
	if health > 0.0 and instantaneous_temperature > HEATSTROKE_THRESHOLD:
		health = minf(health, HEATSTROKE_HEALTH)
		if not is_bleeding:
			start_bleeding()
	if health > 0.0 and is_health():
		health += _natural_restore_rate * elapsed
		health += _natural_restore_rate * _vitamin_seconds
		if has_survival_perk(&"regen") and health < REGEN_PERK_HEALTH_LIMIT:
			health += _natural_restore_rate * elapsed
	if is_sick:
		hunger -= INFECTION_DECAY_PER_SECOND * elapsed
		thirst -= INFECTION_DECAY_PER_SECOND * elapsed
	_vitamin_seconds = 0.0
	_notify_changed()
	settled.emit()

func get_restore_state() -> int:
	if not is_health():
		return NOT_RESTORING
	return FAST_RESTORING if vitamins_active or (has_survival_perk(&"regen") and health < REGEN_PERK_HEALTH_LIMIT) else RESTORING

func can_use_item() -> bool:
	return not _restoring_state and health > 0.0 and not action_runner.active

func can_consume_item(resource: NumberItemResource) -> bool:
	return resource != null and resource.is_consumable() and (not resource.consumable.cures_infection or is_sick)

func begin_item_use(resource: NumberItemResource, kind: ItemUseKind, portion: float = 1.0) -> bool:
	if resource == null or not is_finite(portion) or portion <= 0.0 or not can_use_item():
		return false
	var duration: float
	match kind:
		ItemUseKind.CONSUME:
			if not can_consume_item(resource):
				return false
			duration = resource.consumable.use_seconds
		ItemUseKind.BANDAGE:
			if resource.bandage_seconds <= 0.0 or not is_bleeding:
				return false
			duration = resource.bandage_seconds
		_:
			return false
	if not is_finite(duration):
		return false
	_item_resource = resource
	var save := {"kind": "item", "id": resource.id, "intent": int(kind), "portion": portion}
	if not begin_action(maxf(0.0, duration), _finish_item_use.bind(resource, kind, portion), Callable(), false, save):
		_item_resource = null
		return false
	item_use_started.emit(resource, kind)
	if duration <= 0.0:
		action_runner.finish()
	return true

func begin_action(duration: float, on_complete: Callable, on_cancel: Callable = Callable(), interrupt_on_hit: bool = false, save_data: Dictionary = {}) -> bool:
	if not can_use_item():
		return false
	_action_save = save_data.duplicate(true)
	if not action_runner.begin(_time, duration, on_complete, on_cancel, interrupt_on_hit):
		_action_save = {}
		return false
	return true

func cancel_action() -> void:
	if not _restoring_state:
		action_runner.cancel()

func cancel_item_use() -> void:
	cancel_action()

func _on_action_changed(active: bool) -> void:
	if not active:
		_item_resource = null
		_action_save = {}
	item_use_state_changed.emit(active)

func _on_hit(_info: DamageInfo, _lost: float) -> void:
	if not _restoring_state:
		action_runner.on_hit()

func _finish_item_use(resource: NumberItemResource, kind: ItemUseKind, portion: float) -> void:
	if health <= 0.0:
		return
	if kind == ItemUseKind.BANDAGE:
		var was_bleeding := is_bleeding
		stop_bleeding()
		bandage_finished.emit(resource.id, was_bleeding)
	else:
		var result := apply_item_effect(resource, portion)
		if health > 0.0:
			consumption_finished.emit(resource.id, result)

func apply_item_effect(resource: NumberItemResource, portion: float = 1.0) -> ItemUseResult:
	var result := ItemUseResult.new()
	result.action = &"consume"
	result.portion = portion
	if health <= 0.0 or resource == null or not is_finite(portion) or portion <= 0.0:
		return result
	var before := Vector4(health, hunger, thirst, temperature)
	var effect := resource.consumable
	if effect == null:
		return result
	radiation -= GameModeProfile.radiation_reduction_for(resource) * portion
	health += effect.health * portion
	hunger += effect.hunger * portion
	thirst = MAX_STATUS_VALUE if effect.fills_thirst else thirst + effect.drink * portion
	temperature += effect.heat * portion
	if effect.infection_chance > 0.0:
		result.infection_applied = request_infection(effect.infection_chance)
	if effect.cures_infection:
		result.infection_cured = is_sick
		cure_infection()
	if effect.vitamin_seconds > 0.0:
		start_vitamins(effect.vitamin_seconds)
		result.vitamin_seconds = vitamin_remaining
	result.health_gain = health - before.x
	result.hunger_gain = hunger - before.y
	result.thirst_gain = thirst - before.z
	result.temperature_gain = temperature - before.w
	_notify_changed()
	return result

func _on_status_died() -> void:
	cancel_action()
	var was_active := vitamins_active
	if not preserve_vitamins_on_death:
		_vitamin_deadline = INF
	_vitamin_seconds = 0.0
	if was_active and not vitamins_active:
		vitamins_state_changed.emit(false)
	_notify_changed()

func advance_dead_effects(seconds: float) -> void:
	if _restoring_state or health > 0.0 or not preserve_vitamins_on_death \
			or not is_finite(seconds) or seconds <= 0.0 or not vitamins_active:
		return
	var remaining := vitamin_remaining - seconds
	# Subtracting two clock values can leave a tiny positive remainder at the expiry boundary.
	_vitamin_deadline = _time + remaining if remaining > EFFECT_CLOCK_EPSILON else INF
	if not vitamins_active:
		vitamins_state_changed.emit(false)
	_notify_changed()

func take_damage(info: DamageInfo) -> void:
	if is_instance_valid(damage_receiver):
		damage_receiver.take_damage(info)

func start_bleeding() -> void:
	is_bleeding = true
	bleed_remaining = BLEED_SECONDS

func stop_bleeding() -> void:
	is_bleeding = false

func is_health() -> bool:
	return hunger >= 50.0 and thirst >= 50.0 and temperature >= 50.0 and not (is_bleeding or is_sick)

func is_good_status() -> bool:
	for value in [hunger, thirst, temperature]:
		if value < 80.0 and not is_equal_approx(value, 80.0):
			return false
	return not is_bleeding

func setup_environment(clock: GameClock, weather: GameWeather) -> void:
	time_system = clock
	weather_system = weather

func has_survival_perk(key: StringName) -> bool:
	return bool(perk_query.call(key)) if perk_query.is_valid() else false

func clothing_heat_sum() -> float:
	return TemperatureModel.clothing_heat(inventory)

func compute_temperature_delta() -> float:
	return TemperatureModel.query(inventory, time_system, weather_system, heat_probe, GameConfig.profile, perk_query)

func is_under_eave() -> bool:
	return is_instance_valid(heat_probe) and heat_probe.is_under_eave()

func request_infection(chance: float = 1.0, random_source: RandomNumberGenerator = null) -> bool:
	if health <= 0.0 or is_sick or not is_finite(chance) or chance <= 0.0:
		return false
	var source := random_source if random_source != null else survival_rng
	if source == null:
		survival_rng = RandomNumberGenerator.new()
		source = survival_rng
	if source.randf() >= minf(chance, 1.0):
		return false
	is_sick = true
	return true

func cure_infection() -> void:
	is_sick = false

func start_vitamins(seconds: float) -> void:
	if health <= 0.0 or seconds <= 0.0 or not is_finite(seconds):
		return
	_vitamin_deadline = _time + seconds
	vitamins_state_changed.emit(true)
	_notify_changed()

func _check_infection() -> void:
	if health <= 0.0:
		return
	if temperature <= 0.0:
		request_infection(COLD_INFECTION_CHANCE)
	if is_sick and is_good_status() and survival_rng.randf() < INFECTION_RECOVERY_CHANCE:
		cure_infection()

func get_health() -> float:
	return values.health

func set_health(value: float) -> void:
	var was_alive := values.health > 0.0
	values.health = clampf(value, 0.0, max_health)
	if was_alive and values.health == 0.0:
		died.emit()
	_notify_changed()

func _notify_changed() -> void:
	var snapshot := values.to_dict()
	var state := get_restore_state()
	if snapshot != _last_values:
		_last_values = snapshot
		values.emit_changed()
		status_changed.emit()
	if state != _last_restore_state:
		_last_restore_state = state
		restore_state_changed.emit(state)

func infect() -> bool:
	if health <= 0.0 or is_sick:
		return false
	is_sick = true
	return true

func to_dict() -> Dictionary:
	var action := _action_save.duplicate(true) if action_runner.active else {}
	if action_runner.active:
		action["remaining"] = item_use_remaining
		action["interrupt_on_hit"] = action_runner.interrupt_on_hit
	return {"values": values.to_dict(), "status_remaining": status_update_remaining,
		"radiation_exposure_remaining": _radiation_exposure_remaining(),
		"radiation_damage_remaining": _radiation_damage_remaining(),
		"infection_remaining": maxf(0.0, _next_infection_at - _time), "vitamin_remaining": vitamin_remaining,
		"status_elapsed": _status_elapsed, "vitamin_elapsed": _vitamin_seconds,
		"clock_error": _clock_error, "survival_rng_state": str(survival_rng.state),
		"survival_rng_seed": str(survival_rng.seed), "action": action}

func can_restore() -> bool:
	return not _restoring_state

func from_dict(data: Dictionary, resolve_action: Callable = Callable()) -> bool:
	if not can_restore():
		return false
	_restoring_state = true
	var success := _restore_dict(data.duplicate(true), resolve_action)
	_restoring_state = false
	return success

func _restore_dict(data: Dictionary, resolve_action: Callable) -> bool:
	if not data.get("values") is Dictionary:
		return false
	var restored := SurvivalStats.from_dict(data.values)
	if restored == null:
		return false
	if not Item.valid_number(data.get("radiation_exposure_remaining"), 0.0, RADIATION_EXPOSURE_SECONDS) \
			or not Item.valid_number(data.get("radiation_damage_remaining"), 0.0, RADIATION_DAMAGE_SECONDS):
		return false
	for key in ["status_remaining", "infection_remaining", "vitamin_remaining", "status_elapsed", "vitamin_elapsed"]:
		if not Item.valid_number(data.get(key), 0.0, 1.0e12):
			return false
	if not Item.valid_number(data.get("clock_error"), -1.0, 1.0) or not data.get("action") is Dictionary:
		return false
	for key in ["survival_rng_state", "survival_rng_seed"]:
		if not data.get(key) is String or not data[key].is_valid_int():
			return false
	var action: Dictionary = data.action
	var complete: Callable
	var cancel: Callable
	var type: NumberItemResource
	if not action.is_empty():
		if restored.health <= 0.0 or not Item.valid_number(action.get("remaining"), 0.0, 1.0e12) or not action.get("interrupt_on_hit") is bool:
			return false
		if action.get("kind") == "item":
			if not Item.valid_number(action.get("id"), 0.0, 2147483647.0) or not Item.valid_number(action.get("portion"), 0.0, 1.0e6):
				return false
			if float(action.id) != floor(float(action.id)):
				return false
			var intent_value: Variant = action.get("intent")
			if not (intent_value is int or intent_value is float) or not is_finite(float(intent_value)):
				return false
			var intent: int
			var intent_found := false
			for candidate in ItemUseKind.values():
				if float(intent_value) == float(candidate):
					intent = candidate
					intent_found = true
					break
			if not intent_found:
				return false
			type = ItemCreator.get_resource(int(action.id)) as NumberItemResource
			if type == null:
				return false
			if (intent == ItemUseKind.CONSUME and not type.is_consumable()) or (intent == ItemUseKind.BANDAGE and type.bandage_seconds <= 0.0):
				return false
			complete = _finish_item_use.bind(type, intent, float(action.portion))
			action["id"] = type.id
			action["intent"] = intent
		else:
			if not resolve_action.is_valid():
				return false
			var callbacks: Variant = resolve_action.call(action.duplicate(true))
			if not callbacks is Dictionary or not callbacks.get("complete") is Callable:
				return false
			complete = callbacks.complete
			var cancel_value: Variant = callbacks.get("cancel", Callable())
			if not cancel_value is Callable:
				return false
			cancel = cancel_value
		if not complete.is_valid():
			return false
	var prepared := TimedActionRunner.new()
	if not action.is_empty() and not prepared.begin(0.0, float(action.remaining), complete, cancel, action.interrupt_on_hit):
		return false
	# 先提交完整状态，再通知并清理旧动作；清理回调可能释放新回调目标，不能成为提交后的失败分支。
	var was_active := action_runner.active
	var old_cancel := action_runner.replace_with(prepared)
	values = restored
	_time = 0.0
	_clock_error = float(data.clock_error)
	_next_status_at = float(data.status_remaining)
	_next_infection_at = float(data.infection_remaining)
	_next_radiation_exposure_at = float(data.radiation_exposure_remaining)
	_next_radiation_damage_at = float(data.radiation_damage_remaining)
	_frozen_exposure_remaining = float(data.radiation_exposure_remaining)
	_frozen_damage_remaining = float(data.radiation_damage_remaining)
	_radiation_clock_running = false
	_status_elapsed = float(data.status_elapsed)
	_vitamin_seconds = float(data.vitamin_elapsed)
	_vitamin_deadline = float(data.vitamin_remaining) if float(data.vitamin_remaining) > 0.0 else INF
	survival_rng.seed = data.survival_rng_seed.to_int()
	survival_rng.state = data.survival_rng_state.to_int()
	_restored = true
	_item_resource = type
	_action_save = action.duplicate(true)
	_action_save.erase("remaining")
	_action_save.erase("interrupt_on_hit")
	_notify_changed()
	bleeding_state_changed.emit(is_bleeding)
	sick_state_changed.emit(is_sick)
	vitamins_state_changed.emit(vitamins_active)
	if was_active or action_runner.active:
		action_runner.active_changed.emit(action_runner.active)
	if old_cancel.is_valid():
		old_cancel.call()
	return true
