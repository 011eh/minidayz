extends Node

enum Difficulty { NOVICE, REGULAR, VETERAN }
enum GameMode { NORMAL, GUNNER_ZEDS, VIP, MORE_ZEDS, WILDLIFE, STALKER, PUBG, CASUAL, TARGET_DROP }

signal difficulty_changed(value: Difficulty)
signal game_mode_changed(value: GameMode)

const ORIGINAL_STATUS_INTERVAL := 5.0
const DIFFICULTY_PROFILES = [
	preload("res://game/difficulty/novice.tres"),
	preload("res://game/difficulty/regular.tres"),
	preload("res://game/difficulty/veteran.tres"),
]
const MODE_PROFILES = [
	preload("res://game/modes/normal.tres"),
	preload("res://game/modes/gunner_zeds.tres"),
	preload("res://game/modes/vip.tres"),
	preload("res://game/modes/more_zeds.tres"),
	preload("res://game/modes/wildlife.tres"),
	preload("res://game/modes/stalker.tres"),
	preload("res://game/modes/pubg.tres"),
	preload("res://game/modes/casual.tres"),
	preload("res://game/modes/target_drop.tres"),
]
enum SurvivalDensity { START, MID, LATE, MODE, MODE_PENDING }

var _difficulty := Difficulty.REGULAR
var _game_mode := GameMode.NORMAL
var _map_seed := 0
var _level := 0
var _character_id := CharacterProfile.WHITE_ID
var _restoring := false

var difficulty: Difficulty:
	get: return _difficulty
	set(value):
		if mode_profile.forced_difficulty >= 0:
			value = mode_profile.forced_difficulty
		if not _restoring and _difficulty != value:
			_difficulty = value
			difficulty_changed.emit(value)
var game_mode: GameMode:
	get: return _game_mode
	set(value):
		if not _restoring and _game_mode != value:
			_game_mode = value
			if mode_profile.forced_difficulty >= 0:
				difficulty = mode_profile.forced_difficulty
			if _density in [SurvivalDensity.MODE, SurvivalDensity.MODE_PENDING]:
				_density = SurvivalDensity.MODE_PENDING if mode_profile.density_count > 0 else SurvivalDensity.START
			game_mode_changed.emit(value)
var map_seed: int:
	get: return _map_seed
	set(value):
		if not _restoring:
			_map_seed = value
var level: int:
	get: return _level
	set(value):
		if _restoring:
			return
		_level = value
		_density = SurvivalDensity.MODE_PENDING if mode_profile.density_count > 0 else \
			(SurvivalDensity.LATE if value >= 2 else (SurvivalDensity.MID if value == 1 else SurvivalDensity.START))
var character_id: int:
	get: return _character_id
	set(value):
		if not _restoring and value >= CharacterProfile.WHITE_ID and value <= CharacterProfile.LAST_ID:
			_character_id = value
var _density := SurvivalDensity.START

var profile: DifficultyProfile:
	get: return DIFFICULTY_PROFILES[difficulty]
var mode_profile: GameModeProfile:
	get: return MODE_PROFILES[game_mode]

func is_mode_open(value: int) -> bool:
	return value >= GameMode.NORMAL and value <= GameMode.TARGET_DROP \
		and MODE_PROFILES[value].unavailable_reason.is_empty()

func scale(key: StringName) -> float:
	var value: Variant = profile.get(key)
	assert(value is float or value is int, "未知难度配置：%s" % key)
	return float(value)

func zed_per_base() -> int:
	if _density == SurvivalDensity.MODE:
		return mode_profile.density_count
	if _density == SurvivalDensity.MODE_PENDING:
		return profile.zed_per_base_late if level >= 2 else (profile.zed_per_base_mid if level == 1 else profile.zed_per_base_start)
	if _density == SurvivalDensity.LATE:
		return profile.zed_per_base_late
	if _density == SurvivalDensity.MID:
		return profile.zed_per_base_mid
	return profile.zed_per_base_start

func reset_survival_density() -> void:
	if _restoring:
		return
	_density = SurvivalDensity.MODE_PENDING if mode_profile.density_count > 0 else SurvivalDensity.START

func apply_survival_milestone(seconds: int) -> void:
	if _restoring or mode_profile.skip_survival_milestones:
		return
	if seconds == GameClock.EARLY_DENSITY_SECONDS or seconds == GameClock.MID_DENSITY_SECONDS:
		_density = SurvivalDensity.MID
	elif seconds == GameClock.LATE_DENSITY_SECONDS:
		_density = SurvivalDensity.LATE

func mode_density_deadline() -> float:
	if _density not in [SurvivalDensity.START, SurvivalDensity.MODE_PENDING] or mode_profile.density_count <= 0:
		return INF
	return mode_profile.density_delay_seconds

func apply_mode_density(survival_seconds: float) -> void:
	if not _restoring and is_finite(survival_seconds) and survival_seconds >= mode_density_deadline():
		_density = SurvivalDensity.MODE

func hordes_enabled() -> bool:
	if mode_profile.breach_enabled:
		return false
	return level >= 2

func is_seed_run() -> bool:
	return game_mode != GameMode.NORMAL

func to_dict() -> Dictionary:
	return {"difficulty": difficulty, "game_mode": game_mode, "map_seed": str(map_seed),
		"level": level, "density": _density, "character_id": character_id}

func from_dict(record: Dictionary) -> bool:
	if _restoring or not SaveRecord.integer(record.get("difficulty"), Difficulty.NOVICE, Difficulty.VETERAN) \
			or not SaveRecord.integer(record.get("game_mode"), GameMode.NORMAL, GameMode.TARGET_DROP) \
			or not SaveRecord.integer_text(record.get("map_seed")) \
			or not SaveRecord.integer(record.get("level"), 0, 3) \
			or not SaveRecord.integer(record.get("character_id"), CharacterProfile.WHITE_ID, CharacterProfile.LAST_ID) \
			or not SaveRecord.integer(record.get("density"), SurvivalDensity.START, SurvivalDensity.MODE_PENDING):
		return false
	if int(record.density) in [SurvivalDensity.MODE, SurvivalDensity.MODE_PENDING] \
			and MODE_PROFILES[int(record.game_mode)].density_count <= 0:
		return false
	var forced: int = MODE_PROFILES[int(record.game_mode)].forced_difficulty
	if forced >= 0 and int(record.difficulty) != forced:
		return false
	var previous_difficulty := difficulty
	var previous_mode := game_mode
	_restoring = true
	_difficulty = int(record.difficulty)
	_game_mode = int(record.game_mode)
	_map_seed = record.map_seed.to_int()
	_level = int(record.level)
	_character_id = int(record.character_id)
	_density = int(record.density)
	if difficulty != previous_difficulty:
		difficulty_changed.emit(difficulty)
	if game_mode != previous_mode:
		game_mode_changed.emit(game_mode)
	_restoring = false
	return true
