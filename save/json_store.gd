class_name JsonStore
extends RefCounted

const FLOAT_BITS_KEY := "__float_bits"
const DOUBLE_BYTES := 8

static func write_record(path: String, record: Dictionary) -> Error:
	if not SaveRecord.json_value(record) or record.has(FLOAT_BITS_KEY):
		return ERR_INVALID_DATA
	var normalized := _normalized_numbers(record)
	var encoded := JSON.stringify(normalized, "\t", true, true)
	var parser := JSON.new()
	if parser.parse(encoded) != OK:
		return ERR_INVALID_DATA
	# Preserve exact bits only where the engine decimal parser fails to round-trip a finite double.
	var precision := _precision_entries(normalized, parser.data)
	if not precision.is_empty():
		var with_precision := normalized.duplicate()
		with_precision[FLOAT_BITS_KEY] = precision
		encoded = JSON.stringify(with_precision, "\t", true, true)
		if parser.parse(encoded) != OK or not _restore_precision(parser.data):
			return ERR_INVALID_DATA
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var written := file.store_string(encoded)
	file.flush()
	var result := file.get_error()
	file.close()
	if not written or result != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
		return result if result != OK else ERR_FILE_CANT_WRITE
	result = DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), ProjectSettings.globalize_path(path))
	if result != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
	return result

static func read_record(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"error": FileAccess.get_open_error(), "message": "The save file could not be read."}
	var encoded := file.get_as_text()
	file.close()
	var parser := JSON.new()
	if parser.parse(encoded) != OK:
		return {"error": ERR_PARSE_ERROR, "message": "The save file is corrupt (line %s)." % parser.get_error_line(),
			"display_message": InterfaceMessage.new("The save file is corrupt (line %s).", [parser.get_error_line()])}
	if not parser.data is Dictionary or not SaveRecord.json_value(parser.data) or not _restore_precision(parser.data):
		return {"error": ERR_INVALID_DATA, "message": "The save contents are invalid."}
	return {"error": OK, "data": parser.data, "message": ""}

static func _normalized_numbers(record: Dictionary) -> Dictionary:
	# JSON decodes numbers as floats; copy into untyped containers so even typed integer fields encode consistently.
	var normalized: Dictionary = {}
	var pending: Array[Dictionary] = [{"source": record, "target": normalized}]
	while not pending.is_empty():
		var entry: Dictionary = pending.pop_back()
		var source: Variant = entry.source
		var target: Variant = entry.target
		var keys: Array = source.keys() if source is Dictionary else range(source.size())
		for key in keys:
			var value: Variant = source[key]
			var child: Variant = value
			if value is int:
				child = float(value)
			elif value is Dictionary:
				child = {}
			elif value is Array:
				child = []
			if target is Dictionary:
				target[key] = child
			else:
				target.append(child)
			if value is Dictionary or value is Array:
				pending.append({"source": value, "target": child})
	return normalized

static func _double_hex(value: float) -> String:
	var bytes := PackedByteArray()
	bytes.resize(DOUBLE_BYTES)
	bytes.encode_double(0, value)
	return bytes.hex_encode()

static func _precision_entries(record: Dictionary, decoded: Dictionary) -> Array:
	var entries: Array = []
	var pending: Array = [{"original": record, "decoded": decoded, "path": []}]
	while not pending.is_empty():
		var pair: Dictionary = pending.pop_back()
		if pair.original is float:
			var bits := _double_hex(pair.original)
			if bits != _double_hex(pair.decoded):
				entries.append({"path": pair.path, "bits": bits})
		elif pair.original is Dictionary or pair.original is Array:
			var keys: Array = pair.original.keys() if pair.original is Dictionary else range(pair.original.size())
			keys.sort()
			for key in keys:
				var path: Array = pair.path.duplicate()
				path.append(key)
				pending.append({"original": pair.original[key], "decoded": pair.decoded[key], "path": path})
	return entries

static func _restore_precision(record: Dictionary) -> bool:
	if not record.has(FLOAT_BITS_KEY):
		return true
	var entries: Variant = record[FLOAT_BITS_KEY]
	if not entries is Array or entries.is_empty():
		return false
	record.erase(FLOAT_BITS_KEY)
	var seen: Dictionary = {}
	for entry in entries:
		if not entry is Dictionary or entry.size() != 2 or not entry.get("path") is Array or entry.path.is_empty() \
				or not entry.get("bits") is String or entry.bits.length() != DOUBLE_BYTES * 2:
			return false
		for digit in entry.bits:
			if not digit in "0123456789abcdef":
				return false
		var bytes: PackedByteArray = entry.bits.hex_decode()
		var value := bytes.decode_double(0)
		if not SaveRecord.number(value):
			return false
		var identity := JSON.stringify(entry.path)
		if seen.has(identity):
			return false
		seen[identity] = true
		var parent: Variant = record
		for index in range(entry.path.size()):
			var key: Variant = entry.path[index]
			if parent is Dictionary:
				if not key is String or not parent.has(key):
					return false
			elif parent is Array:
				if not SaveRecord.integer(key, 0, parent.size() - 1):
					return false
				key = int(key)
			else:
				return false
			if index == entry.path.size() - 1:
				if not parent[key] is float or JSON.parse_string(JSON.stringify(value, "", true, true)) != parent[key]:
					return false
				parent[key] = value
			else:
				parent = parent[key]
	return true
