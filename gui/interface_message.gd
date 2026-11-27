class_name InterfaceMessage
extends RefCounted

var source: String
var arguments: Array = []

func _init(value: String, values: Array = []) -> void:
	source = value
	arguments = values.duplicate()

func source_text() -> String:
	return _render(false)

func translated() -> String:
	return _render(true)

func _render(translate: bool) -> String:
	if source.contains("\n") and arguments.is_empty():
		var lines: PackedStringArray = []
		for line in source.split("\n"):
			lines.append(tr(line) if translate else line)
		return "\n".join(lines)
	var text := tr(source) if translate else source
	if arguments.is_empty():
		return text
	var values: Array = []
	for argument in arguments:
		if argument is InterfaceMessage:
			values.append(argument._render(translate))
		elif argument is String and translate:
			values.append(tr(argument))
		else:
			values.append(argument)
	return text % values
