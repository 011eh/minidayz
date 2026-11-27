class_name LanguageSettings
extends RefCounted

const PATH := "user://language.json"
const VERSION := 1
const LANGUAGES := ["en", "zh"]

static func system_language(locale: String) -> String:
	return "zh" if locale.replace("-", "_").get_slice("_", 0).to_lower() == "zh" else "en"

static func apply_saved() -> String:
	var language := system_language(OS.get_locale_language())
	var message := ""
	if FileAccess.file_exists(PATH):
		var result := JsonStore.read_record(PATH)
		if result.error == OK and valid_record(result.get("data", {})):
			language = result.data.language
		else:
			message = "Language settings could not be read. The original file was preserved."
	TranslationServer.set_locale(language)
	return message

static func valid_record(record: Dictionary) -> bool:
	return record.size() == 2 and SaveRecord.integer(record.get("version"), VERSION, VERSION) \
		and record.get("language") is String and record.language in LANGUAGES

static func set_language(language: String) -> Error:
	if language not in LANGUAGES:
		return ERR_INVALID_PARAMETER
	if FileAccess.file_exists(PATH):
		var current := JsonStore.read_record(PATH)
		if current.error != OK or not valid_record(current.get("data", {})):
			return ERR_INVALID_DATA
	var result := JsonStore.write_record(PATH, {"version": VERSION, "language": language})
	if result == OK:
		TranslationServer.set_locale(language)
	return result
