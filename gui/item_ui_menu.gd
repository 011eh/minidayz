extends TextureRect
class_name ItemUIMenu

var active_card: InventoryCard
var option_buttons: Array[BaseButton] = []
var _viewport: Viewport
@onready var options_ui := %Options
@onready var button := %Button as BaseButton

func _enter_tree() -> void:
	_viewport = get_viewport()
	_viewport.size_changed.connect(_keep_on_screen)

func _exit_tree() -> void:
	_viewport.size_changed.disconnect(_keep_on_screen)
	_viewport = null

func set_active(card: InventoryCard, title: StringName, options: Array[ItemActions.ItemAction]) -> void:
	for option_button in option_buttons:
		options_ui.remove_child(option_button)
		option_button.queue_free()
	option_buttons.clear()
	%Label.text = tr(title)
	for option in options:
		var option_button := button.duplicate() as BaseButton
		option_button.pressed.connect(_choose_option.bind(option.action))
		option_button.get_child(0).text = tr(option.name)
		option_button.visible = true
		options_ui.add_child(option_button)
		option_buttons.append(option_button)
	visible = true
	active_card = card
	global_position = card.global_position
	options_ui.size = Vector2(size.x, options_ui.get_combined_minimum_size().y)
	_keep_on_screen()
	_keep_on_screen.call_deferred()
	if not option_buttons.is_empty():
		option_buttons[0].grab_focus()

func close() -> void:
	visible = false
	active_card = null

func get_menu_rect() -> Rect2:
	return get_global_transform_with_canvas() * _local_bounds()

func _local_bounds() -> Rect2:
	return Rect2(Vector2.ZERO, size).merge(Rect2(options_ui.position, options_ui.size))

func _keep_on_screen() -> void:
	if not is_visible_in_tree():
		return
	if not is_instance_valid(active_card):
		close()
		return
	var area := get_viewport().get_visible_rect()
	var bounds := get_menu_rect()
	var correction := bounds.position.clamp(area.position, (area.end - bounds.size).max(area.position)) - bounds.position
	global_position += get_canvas_transform().affine_inverse().basis_xform(correction)

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index != MOUSE_BUTTON_RIGHT \
			and not _local_bounds().has_point((make_input_local(event) as InputEventMouseButton).position):
		close()
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event is InputEventMouseButton and event.pressed \
			and not _local_bounds().has_point((make_input_local(event) as InputEventMouseButton).position):
		close()
		get_viewport().set_input_as_handled()

func _choose_option(action: Callable) -> void:
	close()
	if action.is_valid():
		action.call()
