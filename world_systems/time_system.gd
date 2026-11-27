class_name GameClock
extends Node

signal minute_changed(total_minutes: int)
signal hour_changed(hour: int)
signal day_changed(day_count: int)
signal day_phase_changed(is_night: bool)
signal dawn_reached(day_count: int)
signal advanced(seconds: float)
signal survival_milestone(seconds: int)
signal run_reset
signal level_initialized(level: int)

const REAL_SECONDS_PER_GAME_MINUTE := 1.5
const MINUTES_PER_DAY := 1440
const NIGHT_END_HOUR := 6
const START_MINUTE := 361
const START_DAY := 1
const EARLY_DENSITY_SECONDS := 180
const MID_DENSITY_SECONDS := 3000
const LATE_DENSITY_SECONDS := 5000
const SURVIVAL_MILESTONES := [EARLY_DENSITY_SECONDS, MID_DENSITY_SECONDS, LATE_DENSITY_SECONDS]

var total_minutes := START_MINUTE
var day_count := START_DAY
var survival_seconds := 0.0
var minute_remaining: float:
	get: return REAL_SECONDS_PER_GAME_MINUTE - _minute_elapsed
var _minute_elapsed := 0.0
var _milestone_index := 0
var _clock_error := 0.0
var _worlds: Dictionary[int, Dictionary] = {}
var _restoring := false

func _ready() -> void:
	process_physics_priority = -100
	survival_milestone.connect(GameConfig.apply_survival_milestone)

func track_world(world: Node, player: Node) -> void:
	if is_instance_valid(world):
		_worlds[world.get_instance_id()] = {"world": weakref(world), "player": weakref(player) if is_instance_valid(player) else null}

func untrack_world(world: Node) -> void:
	if is_instance_valid(world):
		_worlds.erase(world.get_instance_id())

func _physics_process(delta: float) -> void:
	for key in _worlds.keys():
		var world: Node = _worlds[key].world.get_ref()
		if not is_instance_valid(world):
			_worlds.erase(key)
			continue
		var reference: WeakRef = _worlds[key].player
		var player: Node = reference.get_ref() if reference != null else null
		if world.can_process() and is_instance_valid(player) and player.can_process() \
				and player.get("status") != null and player.status.health > 0.0:
			advance(delta)
			return

func reset_run(minutes: int = START_MINUTE, days: int = START_DAY) -> void:
	if _restoring:
		return
	total_minutes = posmod(minutes, MINUTES_PER_DAY)
	day_count = maxi(1, days)
	survival_seconds = 0.0
	_minute_elapsed = 0.0
	_milestone_index = 0
	_clock_error = 0.0
	GameConfig.reset_survival_density()
	run_reset.emit()

func initialize_level(level: int) -> void:
	if _restoring:
		return
	GameConfig.level = level
	level_initialized.emit(level)

func is_night() -> bool:
	return hour() < NIGHT_END_HOUR

func hour() -> int:
	return total_minutes / 60

func minute() -> int:
	return total_minutes % 60

func advance(seconds: float) -> void:
	if _restoring or seconds <= 0.0 or not is_finite(seconds):
		return
	var adjusted := seconds - _clock_error
	var end := survival_seconds + adjusted
	_clock_error = (end - survival_seconds) - adjusted
	while survival_seconds < end:
		var elapsed := minf(end - survival_seconds, minute_remaining)
		var density_deadline := GameConfig.mode_density_deadline()
		if survival_seconds < density_deadline and density_deadline < INF:
			elapsed = minf(elapsed, density_deadline - survival_seconds)
		else:
			GameConfig.apply_mode_density(survival_seconds)
		if _milestone_index < SURVIVAL_MILESTONES.size():
			elapsed = minf(elapsed, maxf(0.0, SURVIVAL_MILESTONES[_milestone_index] - survival_seconds))
		survival_seconds += elapsed
		_minute_elapsed += elapsed
		GameConfig.apply_mode_density(survival_seconds)
		if elapsed > 0.0:
			advanced.emit(elapsed)
		if _milestone_index < SURVIVAL_MILESTONES.size() and survival_seconds >= SURVIVAL_MILESTONES[_milestone_index]:
			var milestone: int = SURVIVAL_MILESTONES[_milestone_index]
			_milestone_index += 1
			survival_milestone.emit(milestone)
		if _minute_elapsed >= REAL_SECONDS_PER_GAME_MINUTE:
			_minute_elapsed = 0.0
			_step_minute()

func advance_game_minutes(minutes: int) -> void:
	if _restoring or minutes <= 0:
		return
	for _index in minutes:
		_step_minute()

func _step_minute() -> void:
	var previous_hour := hour()
	var previous_night := is_night()
	total_minutes = (total_minutes + 1) % MINUTES_PER_DAY
	if total_minutes == 0:
		day_count += 1
		day_changed.emit(day_count)
	minute_changed.emit(total_minutes)
	if hour() != previous_hour:
		hour_changed.emit(hour())
	if is_night() != previous_night:
		day_phase_changed.emit(is_night())
	if total_minutes == NIGHT_END_HOUR * 60:
		dawn_reached.emit(day_count)

func to_dict() -> Dictionary:
	return {"total_minutes": total_minutes, "day_count": day_count,
		"survival_seconds": survival_seconds, "minute_elapsed": _minute_elapsed,
		"milestone_index": _milestone_index, "clock_error": _clock_error}

func from_dict(record: Dictionary) -> bool:
	if _restoring or not SaveRecord.integer(record.get("total_minutes"), 0, MINUTES_PER_DAY - 1) \
			or not SaveRecord.integer(record.get("day_count"), START_DAY) \
			or not SaveRecord.number(record.get("survival_seconds"), 0.0) \
			or not SaveRecord.number(record.get("minute_elapsed"), 0.0, REAL_SECONDS_PER_GAME_MINUTE) \
			or float(record.minute_elapsed) >= REAL_SECONDS_PER_GAME_MINUTE \
			or not SaveRecord.integer(record.get("milestone_index"), 0, SURVIVAL_MILESTONES.size()) \
			or not SaveRecord.number(record.get("clock_error")):
		return false
	var expected_milestones := 0
	for threshold in SURVIVAL_MILESTONES:
		if float(record.survival_seconds) >= threshold:
			expected_milestones += 1
	if int(record.milestone_index) != expected_milestones:
		return false
	_restoring = true
	total_minutes = int(record.total_minutes)
	day_count = int(record.day_count)
	survival_seconds = float(record.survival_seconds)
	_minute_elapsed = float(record.minute_elapsed)
	_milestone_index = expected_milestones
	_clock_error = float(record.clock_error)
	minute_changed.emit(total_minutes)
	hour_changed.emit(hour())
	day_changed.emit(day_count)
	day_phase_changed.emit(is_night())
	_restoring = false
	return true
