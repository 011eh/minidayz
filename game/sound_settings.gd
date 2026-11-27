class_name SoundSettings
extends RefCounted

const PATH := "user://settings.json"
const VERSION := 1

static func apply_saved() -> String:
	if not FileAccess.file_exists(PATH):
		return ""
	var result := JsonStore.read_record(PATH)
	if result.error != OK or not valid_record(result.get("data", {})):
		return "Sound settings could not be read. The original file was preserved."
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), not result.data.sound_enabled)
	return ""

static func valid_record(record: Dictionary) -> bool:
	return record.size() == 2 and SaveRecord.integer(record.get("version"), VERSION, VERSION) \
		and record.get("sound_enabled") is bool

static func is_enabled() -> bool:
	return not AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Master"))

static func set_enabled(enabled: bool) -> Error:
	if FileAccess.file_exists(PATH):
		var current := JsonStore.read_record(PATH)
		if current.error != OK or not valid_record(current.get("data", {})):
			return ERR_INVALID_DATA
	var result := JsonStore.write_record(PATH, {"version": VERSION, "sound_enabled": enabled})
	if result == OK:
		AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), not enabled)
	return result
