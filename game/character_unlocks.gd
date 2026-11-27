class_name CharacterUnlocks
extends Node

signal changed
signal character_unlocked(character_id: int)
signal storage_failed(message: String)

enum Character { WHITE = 1, YELLOW, BLACK, REDNECK, DOC, BOXER, MANIAC, BIKER,
	BANDIT, HANZO, SURVIVALIST, VETERAN, KATE, JASMINE, AIKA }

const PROFILE_PATH := "user://profile.json"
const VERSION := 1
const CHARACTER_NAMES := ["White", "Yellow", "Black", "Redneck", "Doc", "Boxer", "Maniac", "Biker",
	"Bandit", "Hanzo", "Survivalist", "Veteran", "Kate", "Jasmine", "Aika"]
const UNAVAILABLE := [Character.MANIAC, Character.BANDIT, Character.HANZO, Character.JASMINE, Character.AIKA]
const SHOTGUN_KILLS_REQUIRED := 5
const BANDAGES_REQUIRED := 6
const FIST_KILLS_REQUIRED := 10
const MAGNUM_BANDITS_REQUIRED := 3
const ARMED_BANDITS_REQUIRED := 5
const SURVIVAL_DAYS_REQUIRED := 8
const SURVIVAL_DAWN_MINUTE := 360
const PROJECT_BANDAGE := 23
const TASKS_REQUIRED := 3
const KARMA_PATH_COMPLETE := 2
const VEHICLE_UNLOCK_LEVEL := 3
const PROJECT_PIPE_WRENCH := 157
const PROJECT_JACKET := 102
const PROJECT_MOTO_HELMET := 130
const PROJECT_MOTO_HELMET_RED := 131
const PROJECT_GORKA_PANTS := 112
const PROJECT_GORKA_JACKET := 98
const PROJECT_GORKA_HELMET := 127

var display_message := InterfaceMessage.new("")
var last_message: String:
	get:
		return display_message.source_text()
	set(value):
		display_message = InterfaceMessage.new(value)
var _unlocked: Array[int] = []
var _preferred_character := Character.WHITE
var _profile_path := PROFILE_PATH
var _storage_blocked := false
var _busy := false
var _stats: RunStats
var _bindings := SignalBindings.new()

func _ready() -> void:
	if get_parent() == get_tree().root and name == &"CharacterRoster":
		load_profile()
		bind_stats(Stats)

func _exit_tree() -> void:
	_bindings.clear()
	_stats = null

static func character_name(character_id: int) -> String:
	return CHARACTER_NAMES[character_id - Character.WHITE] if character_id >= Character.WHITE and character_id <= Character.AIKA else ""

static func is_open(character_id: int) -> bool:
	return character_id >= Character.WHITE and character_id <= Character.AIKA and character_id not in UNAVAILABLE

func is_unlocked(character_id: int) -> bool:
	return (character_id >= Character.WHITE and character_id <= Character.BLACK) or character_id in _unlocked

func can_select(character_id: int) -> bool:
	return is_open(character_id) and is_unlocked(character_id)

func preferred_character() -> int:
	return _preferred_character if can_select(_preferred_character) else Character.WHITE

func remember_character(character_id: int) -> Error:
	if _busy:
		return ERR_BUSY
	if not can_select(character_id):
		return ERR_UNAVAILABLE
	_busy = true
	var record := to_dict()
	if character_id == Character.WHITE:
		record.erase("preferred_character")
	else:
		record["preferred_character"] = character_id
	var result := _write_profile(record)
	if result == OK:
		_replace_record(record)
		changed.emit()
	_busy = false
	return result

static func unavailable_reason(character_id: int) -> String:
	if character_id in UNAVAILABLE:
		return "Unavailable: requires human survivors and tasks."
	return "" if is_open(character_id) else "This character does not exist."

static func unlock_requirement(character_id: int) -> String:
	return requirement_message(character_id).source_text()

static func requirement_message(character_id: int) -> InterfaceMessage:
	var requirement: InterfaceMessage
	match character_id:
		Character.WHITE, Character.YELLOW, Character.BLACK:
			return InterfaceMessage.new("Available by default.")
		Character.REDNECK:
			requirement = InterfaceMessage.new("On any difficulty, kill %s regular zombies with any shotgun.", [SHOTGUN_KILLS_REQUIRED])
		Character.DOC:
			requirement = InterfaceMessage.new("On any difficulty, start bandaging while bleeding and complete %s bandages.", [BANDAGES_REQUIRED])
		Character.BOXER:
			requirement = InterfaceMessage.new("On any difficulty, kill %s zombies with your fists.", [FIST_KILLS_REQUIRED])
		Character.MANIAC:
			requirement = InterfaceMessage.new("On Regular or Veteran, the bandit kill requirement is awaiting confirmation.")
		Character.BIKER:
			requirement = InterfaceMessage.new("On Regular or Veteran, equip a Pipe Wrench, a Jacket and a Moto Helmet or Moto Helmet Red together.")
		Character.BANDIT:
			requirement = InterfaceMessage.new("On Regular or Veteran, kill %s bandits with a Magnum.", [MAGNUM_BANDITS_REQUIRED])
		Character.HANZO:
			requirement = InterfaceMessage.new("On Veteran, kill %s armed bandits.", [ARMED_BANDITS_REQUIRED])
		Character.SURVIVALIST:
			requirement = InterfaceMessage.new("On Veteran, survive until 06:00 on day %s.", [SURVIVAL_DAYS_REQUIRED])
		Character.VETERAN:
			requirement = InterfaceMessage.new("On Veteran, equip Gorka Pants, a Gorka Jacket and a Gorka Helmet together.")
		Character.KATE:
			requirement = InterfaceMessage.new("On Veteran, drive both a UAZ and a Volga on island %s.", [VEHICLE_UNLOCK_LEVEL + 1])
		Character.JASMINE:
			requirement = InterfaceMessage.new("On Veteran, reach the lowest karma and then the highest karma in one run.")
		Character.AIKA:
			requirement = InterfaceMessage.new("On Veteran, complete %s friendly survivor tasks.", [TASKS_REQUIRED])
		_:
			return InterfaceMessage.new("This character does not exist.")
	return InterfaceMessage.new("Normal survival: %s", [requirement])

func to_dict() -> Dictionary:
	var record := {"version": VERSION, "unlocked": _unlocked.duplicate()}
	if _preferred_character != Character.WHITE:
		record["preferred_character"] = _preferred_character
	return record

static func valid_record(record: Dictionary) -> bool:
	if not SaveRecord.json_value(record) or record.size() != (3 if record.has("preferred_character") else 2) \
			or not SaveRecord.integer(record.get("version"), VERSION, VERSION) or not record.get("unlocked") is Array:
		return false
	if record.has("preferred_character") and not SaveRecord.integer(record.preferred_character, Character.WHITE, Character.AIKA):
		return false
	var seen := {}
	for character_id in record.unlocked:
		if not SaveRecord.integer(character_id, Character.REDNECK, Character.AIKA) or seen.has(int(character_id)):
			return false
		seen[int(character_id)] = true
	return true

func from_dict(record: Dictionary) -> bool:
	if _busy or not valid_record(record):
		return false
	_busy = true
	_replace_record(record)
	changed.emit()
	_busy = false
	return true

func _replace_record(record: Dictionary) -> void:
	_preferred_character = int(record.get("preferred_character", Character.WHITE))
	_unlocked = []
	for character_id in record.unlocked:
		_unlocked.append(int(character_id))
	_unlocked.sort()

func load_profile(path: String = PROFILE_PATH) -> Error:
	if _busy:
		return ERR_BUSY
	if path.is_empty():
		return ERR_INVALID_PARAMETER
	_busy = true
	_profile_path = path
	var result: Dictionary = JsonStore.read_record(path) if FileAccess.file_exists(path) \
		else {"error": OK, "data": {"version": VERSION, "unlocked": []}}
	if result.error == OK and not valid_record(result.data):
		var incompatible: bool = SaveRecord.integer(result.data.get("version")) and int(result.data.version) != VERSION
		result = {"error": ERR_FILE_UNRECOGNIZED if incompatible else ERR_INVALID_DATA,
			"message": "The character profile version is incompatible." if incompatible else "The character profile contents are invalid."}
	_storage_blocked = result.error != OK
	if result.error == OK:
		_replace_record(result.data)
		last_message = ""
		changed.emit()
	else:
		var text := InterfaceMessage.new("%s %s", [InterfaceMessage.new("The character profile could not be read. The original file was preserved."),
			result.get("display_message", InterfaceMessage.new(result.get("message", "")))])
		_fail(text.source_text(), text)
	_busy = false
	return result.error

func save_profile() -> Error:
	if _busy:
		return ERR_BUSY
	_busy = true
	var result := _write_profile(to_dict())
	_busy = false
	return result

func _write_profile(record: Dictionary) -> Error:
	if _storage_blocked:
		return ERR_FILE_UNRECOGNIZED
	var result := JsonStore.write_record(_profile_path, record)
	if result != OK:
		var text := InterfaceMessage.new("Could not write the character profile (error %s). Please try again.", [result])
		_fail(text.source_text(), text)
	else:
		last_message = ""
	return result

func _fail(message: String, text: InterfaceMessage = null) -> void:
	if last_message != message:
		display_message = text if text != null else InterfaceMessage.new(message)
		storage_failed.emit(message)

func bind_stats(stats: RunStats) -> bool:
	if _busy:
		return false
	_bindings.clear()
	_stats = stats if is_instance_valid(stats) else null
	if _stats != null:
		_bindings.bind(_stats.changed, check_unlocks)
		_bindings.bind(_stats.tree_exiting, bind_stats.bind(null))
	check_unlocks()
	return true

func check_unlocks() -> void:
	if _busy or _storage_blocked or not is_instance_valid(_stats):
		return
	var earned := qualifying_ids(_stats.unlock_context())
	var added: Array[int] = []
	var record := to_dict()
	for character_id in earned:
		if not is_unlocked(character_id):
			record.unlocked.append(character_id)
			added.append(character_id)
	if added.is_empty():
		return
	record.unlocked.sort()
	_busy = true
	if _write_profile(record) == OK:
		_replace_record(record)
		changed.emit()
		for character_id in added:
			character_unlocked.emit(character_id)
	_busy = false

static func qualifying_ids(context: Dictionary) -> Array[int]:
	var earned: Array[int] = []
	if not context.get("stats") is Dictionary or not RunStats.valid_record(context.stats) \
			or not context.get("equipment") is Dictionary \
			or not SaveRecord.integer(context.get("days"), GameClock.START_DAY) \
			or not SaveRecord.integer(context.get("minute_of_day"), 0, GameClock.MINUTES_PER_DAY - 1) \
			or not SaveRecord.integer(context.get("difficulty"), GameConfig.Difficulty.NOVICE, GameConfig.Difficulty.VETERAN) \
			or not SaveRecord.integer(context.get("game_mode"), GameConfig.GameMode.NORMAL, GameConfig.GameMode.TARGET_DROP) \
			or not SaveRecord.integer(context.get("level"), 0, VEHICLE_UNLOCK_LEVEL) \
			or int(context.game_mode) != GameConfig.GameMode.NORMAL:
		return earned
	for slot in context.equipment:
		if not slot is int or slot < 0 or slot >= PlayerInventory.EQUIPMENT_SLOT_NUMBER \
				or not SaveRecord.integer(context.equipment[slot]) or ItemCreator.get_resource(int(context.equipment[slot])) == null:
			return earned
	var stats: Dictionary = context.stats
	var equipment: Dictionary = context.equipment
	if RunStats.shotgun_zombie_kills(stats) >= SHOTGUN_KILLS_REQUIRED:
		earned.append(Character.REDNECK)
	if stats.consumptions_by_item.get(str(PROJECT_BANDAGE), 0) >= BANDAGES_REQUIRED:
		earned.append(Character.DOC)
	if stats.zeds_killed_fist >= FIST_KILLS_REQUIRED:
		earned.append(Character.BOXER)
	if context.difficulty >= GameConfig.Difficulty.REGULAR:
		if equipment.get(PlayerInventory.EquipmentType.MELEE_WEAPON) == PROJECT_PIPE_WRENCH \
				and equipment.get(PlayerInventory.EquipmentType.CLOTHES) == PROJECT_JACKET \
				and equipment.get(PlayerInventory.EquipmentType.HELMET) in [PROJECT_MOTO_HELMET, PROJECT_MOTO_HELMET_RED]:
			earned.append(Character.BIKER)
		if stats.bandits_killed_magnum >= MAGNUM_BANDITS_REQUIRED:
			earned.append(Character.BANDIT)
	if context.difficulty == GameConfig.Difficulty.VETERAN:
		if stats.armed_bandits_killed >= ARMED_BANDITS_REQUIRED:
			earned.append(Character.HANZO)
		if context.days > SURVIVAL_DAYS_REQUIRED or (context.days == SURVIVAL_DAYS_REQUIRED and context.minute_of_day >= SURVIVAL_DAWN_MINUTE):
			earned.append(Character.SURVIVALIST)
		if equipment.get(PlayerInventory.EquipmentType.PANTS) == PROJECT_GORKA_PANTS \
				and equipment.get(PlayerInventory.EquipmentType.CLOTHES) == PROJECT_GORKA_JACKET \
				and equipment.get(PlayerInventory.EquipmentType.HELMET) == PROJECT_GORKA_HELMET:
			earned.append(Character.VETERAN)
		var vehicles: Array = stats.vehicles_by_level.get(str(VEHICLE_UNLOCK_LEVEL), [])
		if context.level == VEHICLE_UNLOCK_LEVEL and "uaz" in vehicles and "volga" in vehicles:
			earned.append(Character.KATE)
		if stats.karma_path == KARMA_PATH_COMPLETE:
			earned.append(Character.JASMINE)
		if stats.tasks_completed >= TASKS_REQUIRED:
			earned.append(Character.AIKA)
	return earned
