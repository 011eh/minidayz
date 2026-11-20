extends Control

class_name Dialog

signal confirmed(value: Variant)
signal canceled

func _ready() -> void:
	%Button.pressed.connect(button_action)
	visibility_changed.connect(_focus_default)
	_focus_default()

func _focus_default() -> void:
	if is_visible_in_tree():
		%Button.grab_focus()

func button_action() -> void:
	if not is_visible_in_tree():
		return
	visible = false
	confirmed.emit(null)

func cancel() -> void:
	if not visible:
		return
	visible = false
	canceled.emit()

func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed(&"ui_cancel"):
		cancel()
		get_viewport().set_input_as_handled()

func _gui_input(event: InputEvent) -> void:
	if visible and event is InputEventMouseButton and event.pressed \
			and not %Background.get_global_rect().has_point(get_global_transform() * event.position):
		cancel()
		accept_event()
