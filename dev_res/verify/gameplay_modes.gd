extends Node

const Support = preload("res://dev_res/verify/verify_support.gd")
const OUTPUT := "res://dev_res/verify/out/modes/"
var _failed := false
var _name := ""

func run(args: Dictionary, engine_log: Support.EngineLog) -> Dictionary:
	var entries := {}
	var roster_cases: Node = load("res://dev_res/verify/gameplay_roster.gd").new()
	add_child(roster_cases)
	roster_cases.register(self, entries)
	var character_cases: Node = load("res://dev_res/verify/gameplay_characters.gd").new()
	add_child(character_cases)
	character_cases.register(self, entries)
	var spawn_cases: Node = load("res://dev_res/verify/gameplay_spawn_modes.gd").new()
	add_child(spawn_cases)
	spawn_cases.register(self, entries)
	var radiation_cases: Node = load("res://dev_res/verify/gameplay_radiation.gd").new()
	add_child(radiation_cases)
	radiation_cases.register(self, entries)
	var casual_cases: Node = load("res://dev_res/verify/gameplay_casual.gd").new()
	add_child(casual_cases)
	casual_cases.register(self, entries)
	var menu_cases: Node = load("res://dev_res/verify/gameplay_menu.gd").new()
	add_child(menu_cases)
	menu_cases.register(self, entries)
	if args.has("--list"):
		var listed := 0
		for name in entries:
			if args.has("--case") and not args["--case"] in name:
				continue
			print("REGISTERED_CASE=" + name)
			listed += 1
		roster_cases.free()
		character_cases.free()
		spawn_cases.free()
		radiation_cases.free()
		casual_cases.free()
		menu_cases.free()
		return {"cases": listed, "failed": 0}
	var config_before := GameConfig.to_dict()
	var clock_before := TimeSystem.to_dict()
	var weather_before := WeatherSystem.to_dict()
	var clock_processing_before := TimeSystem.is_physics_processing()
	var account_before := CharacterRoster.to_dict()
	var account_path_before := CharacterRoster._profile_path
	var account_blocked_before := CharacterRoster._storage_blocked
	var account_message_before := CharacterRoster.last_message
	var count := 0
	var failed := 0
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	var account_path := OUTPUT + "menu_account.json"
	if JsonStore.write_record(account_path, {"version": CharacterUnlocks.VERSION, "unlocked": []}) != OK \
			or CharacterRoster.load_profile(account_path) != OK:
		return {"cases": 0, "failed": 1}
	TimeSystem.set_physics_process(false)
	for name in entries:
		if args.has("--case") and not args["--case"] in name:
			continue
		count += 1
		_name = name
		_failed = false
		await entries[name].call()
		for event in engine_log.take_events():
			if event.type != Logger.ERROR_TYPE_WARNING:
				_check(false, "ENGINE " + event.message)
		failed += int(_failed)
		print("CASE=%s RESULT=%s" % [name, "FAIL" if _failed else "PASS"])
	GameConfig.from_dict(config_before)
	TimeSystem.from_dict(clock_before)
	WeatherSystem.from_dict(weather_before)
	TimeSystem.set_physics_process(clock_processing_before)
	CharacterRoster.from_dict(account_before)
	CharacterRoster._profile_path = account_path_before
	CharacterRoster._storage_blocked = account_blocked_before
	CharacterRoster.last_message = account_message_before
	roster_cases.free()
	character_cases.free()
	spawn_cases.free()
	radiation_cases.free()
	casual_cases.free()
	menu_cases.free()
	return {"cases": count, "failed": failed + int(count == 0)}

func _check(value: bool, message: String) -> void:
	if not value:
		_failed = true
		print("FAIL %s %s" % [_name, message])
