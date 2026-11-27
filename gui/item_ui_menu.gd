extends Control
class_name ItemUIMenu

var active_card: InventoryCard
var option_buttons: Array[BaseButton] = []
var _title_source: StringName
var _options: Array[ItemActions.ItemAction] = []
@onready var layout: InterfaceLayout = $InterfaceLayout
@onready var surface: TextureRect = %Surface
@onready var options_ui := %Options
@onready var button := %Button as BaseButton

func _ready() -> void:
	layout.layout_changed.connect(_keep_on_screen)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_text()

func _refresh_text() -> void:
	%Label.text = tr(_title_source)
	for index in _options.size():
		option_buttons[index].get_child(0).text = _options[index].translated_name()

func set_active(card: InventoryCard, title: StringName, options: Array[ItemActions.ItemAction]) -> void:
	for option_button in option_buttons:
		options_ui.remove_child(option_button)
		option_button.queue_free()
	option_buttons.clear()
	_title_source = title
	_options = options.duplicate()
	for option in options:
		var option_button := button.duplicate() as BaseButton
		option_button.pressed.connect(_choose_option.bind(option.action))
		option_button.get_child(0).text = option.translated_name()
		option_button.visible = true
		options_ui.add_child(option_button)
		option_buttons.append(option_button)
	_refresh_text()
	visible = true
	active_card = card
	options_ui.position = Vector2(0, -24 * option_buttons.size())
	options_ui.size = Vector2(122, 24 * option_buttons.size() + 2)
	for index in option_buttons.size():
		option_buttons[index].position = Vector2(0, 24 * (option_buttons.size() - index - 1))
	_keep_on_screen()
	_keep_on_screen.call_deferred()
	if surface.visible and not option_buttons.is_empty():
		option_buttons[0].grab_focus()

func close() -> void:
	visible = false
	active_card = null
	_options.clear()
	_title_source = &""

func get_menu_rect() -> Rect2:
	return surface.get_global_transform_with_canvas() * _local_bounds()

func _local_bounds() -> Rect2:
	return Rect2(Vector2.ZERO, surface.size).merge(Rect2(options_ui.position, options_ui.size))

func _keep_on_screen() -> void:
	if not is_visible_in_tree():
		return
	if not layout.content.size.x > 0 or not layout.content.size.y > 0:
		surface.visible = false
		return
	var first_layout := not surface.visible
	surface.visible = true
	if first_layout and not option_buttons.is_empty():
		option_buttons[0].grab_focus()
	if not is_instance_valid(active_card):
		close()
		return
	var anchor := layout.content.get_global_transform_with_canvas().affine_inverse() * active_card.get_global_transform_with_canvas().origin
	surface.position = anchor.round()
	var bounds := _local_bounds()
	var origin := surface.position + bounds.position
	var maximum := (layout.content.size - bounds.size).max(Vector2.ZERO)
	surface.position += origin.clamp(Vector2.ZERO, maximum) - origin

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index != MOUSE_BUTTON_RIGHT \
			and not _local_bounds().has_point((surface.make_input_local(event) as InputEventMouseButton).position):
		close()
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event is InputEventMouseButton and event.pressed \
			and not _local_bounds().has_point((surface.make_input_local(event) as InputEventMouseButton).position):
		close()
		get_viewport().set_input_as_handled()

func _choose_option(action: Callable) -> void:
	close()
	if action.is_valid():
		action.call()
