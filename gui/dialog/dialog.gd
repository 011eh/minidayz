extends Control

class_name Dialog

signal confirmed(value: Variant)
signal canceled

var _dialog_title_source := ""
var _dialog_button_source := ""
@onready var layout: InterfaceLayout = $InterfaceLayout
@onready var background: NinePatchRect = %Background

func _ready() -> void:
	layout.layout_changed.connect(_layout_panel)
	_layout_panel()
	%Button.pressed.connect(button_action)
	visibility_changed.connect(_focus_default)
	_focus_default()

func set_text(title: String, button_text: String) -> void:
	_dialog_title_source = title
	_dialog_button_source = button_text
	%Title.text = tr(title)
	%ButtonLabel.text = tr(button_text)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		if not _dialog_title_source.is_empty():
			%Title.text = tr(_dialog_title_source)
		if not _dialog_button_source.is_empty():
			%ButtonLabel.text = tr(_dialog_button_source)

func _layout_panel() -> void:
	background.position = ((layout.content.size - background.size) / 2).floor()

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
