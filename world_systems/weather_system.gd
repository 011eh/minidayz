class_name GameWeather
extends Node

signal weather_changed(is_raining: bool, rains_level: int)
signal weather_checked(started: bool)
signal advanced(seconds: float)

enum Precipitation { NONE, RAIN, BLIZZARD }
const CHECK_SECONDS := 360.0
const RAIN_CHANCE := 0.25
const BLIZZARD_SURVIVAL_SECONDS := GameClock.LATE_DENSITY_SECONDS

var is_raining := false
var rains_level := Precipitation.RAIN
var check_remaining: float:
	get: return maxf(0.0, _next_check_at - _time)
	set(value):
		if not _restoring:
			_next_check_at = _time + value
var rng := RandomNumberGenerator.new()
var clock: GameClock
var _time := 0.0
var _clock_error := 0.0
var _next_check_at := CHECK_SECONDS
var _restoring := false

func _ready() -> void:
	if clock == null:
		setup(TimeSystem)

func _enter_tree() -> void:
	if is_node_ready() and is_instance_valid(clock):
		setup(clock)

func setup(value: GameClock) -> void:
	if is_instance_valid(clock):
		_disconnect_clock()
	clock = value
	if is_instance_valid(clock):
		clock.advanced.connect(advance)
		clock.survival_milestone.connect(_on_milestone)
		clock.run_reset.connect(_on_run_reset)
		clock.level_initialized.connect(initialize_level)

func _exit_tree() -> void:
	_disconnect_clock()

func _disconnect_clock() -> void:
	if not is_instance_valid(clock) or not clock.advanced.is_connected(advance):
		return
	clock.advanced.disconnect(advance)
	clock.survival_milestone.disconnect(_on_milestone)
	clock.run_reset.disconnect(_on_run_reset)
	clock.level_initialized.disconnect(initialize_level)

func initialize_level(level: int) -> void:
	if _restoring:
		return
	set_weather(is_raining, Precipitation.BLIZZARD if level >= 2 else Precipitation.RAIN)

func reset_weather(seed_value: int = 0) -> void:
	if _restoring:
		return
	rng.seed = seed_value
	_time = 0.0
	_clock_error = 0.0
	check_remaining = CHECK_SECONDS
	set_weather(false, Precipitation.RAIN)

func _on_run_reset() -> void:
	reset_weather(rng.seed)

func _on_milestone(seconds: int) -> void:
	if seconds == BLIZZARD_SURVIVAL_SECONDS and not GameConfig.mode_profile.skip_survival_milestones:
		set_weather(is_raining, Precipitation.BLIZZARD)

func set_weather(raining: bool, level: int) -> void:
	if _restoring:
		return
	var next_level := clampi(level, Precipitation.NONE, Precipitation.BLIZZARD)
	var next_rain := raining and next_level != Precipitation.NONE
	if next_rain == is_raining and next_level == rains_level:
		return
	is_raining = next_rain
	rains_level = next_level
	weather_changed.emit(is_raining, rains_level)

func advance(seconds: float) -> void:
	if _restoring or seconds <= 0.0 or not is_finite(seconds):
		return
	# Compensated elapsed time keeps fractional steps on the same absolute check boundary.
	var adjusted := seconds - _clock_error
	var end := _time + adjusted
	_clock_error = (end - _time) - adjusted
	while _time < end:
		var elapsed := minf(end - _time, check_remaining)
		_time += elapsed
		advanced.emit(elapsed)
		if _time >= _next_check_at:
			_next_check_at += CHECK_SECONDS
			var started := rains_level > Precipitation.NONE and rng.randf() < RAIN_CHANCE
			set_weather(started, rains_level)
			weather_checked.emit(started)

func to_dict() -> Dictionary:
	return {"is_raining": is_raining, "rains_level": rains_level, "time": _time,
		"clock_error": _clock_error, "next_check_at": _next_check_at, "rng": SaveRecord.rng_to_dict(rng)}

func from_dict(record: Dictionary) -> bool:
	if _restoring or not record.get("is_raining") is bool \
			or not SaveRecord.integer(record.get("rains_level"), Precipitation.NONE, Precipitation.BLIZZARD) \
			or (record.is_raining and int(record.rains_level) == Precipitation.NONE) \
			or not SaveRecord.number(record.get("time"), 0.0) \
			or not SaveRecord.number(record.get("next_check_at"), 0.0) \
			or not SaveRecord.number(record.get("clock_error")) \
			or not SaveRecord.valid_rng(record.get("rng")):
		return false
	var remaining := float(record.next_check_at) - float(record.time)
	if remaining < 0.0 or remaining > CHECK_SECONDS:
		return false
	_restoring = true
	is_raining = record.is_raining
	rains_level = int(record.rains_level)
	_time = float(record.time)
	_clock_error = float(record.clock_error)
	_next_check_at = float(record.next_check_at)
	SaveRecord.restore_rng(rng, record.rng)
	weather_changed.emit(is_raining, rains_level)
	_restoring = false
	return true
