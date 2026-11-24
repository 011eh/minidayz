class_name MenuLayout
extends RefCounted

static func label(parent: Node, value: String, font_size := 18) -> Label:
	var control := Label.new()
	control.text = value
	control.add_theme_font_size_override(&"font_size", font_size)
	parent.add_child(control)
	return control

static func button(parent: Node, node_name: String, value: String, callback: Callable) -> Button:
	var control := Button.new()
	control.name = node_name
	control.text = value
	control.custom_minimum_size = Vector2(220, 42)
	control.pressed.connect(callback)
	parent.add_child(control)
	return control

static func window(parent: Control, minimum_size: Vector2) -> VBoxContainer:
	var center := CenterContainer.new()
	parent.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = minimum_size
	center.add_child(panel)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("192126")
	style.border_color = Color("667868")
	style.set_border_width_all(2)
	style.content_margin_left = 28
	style.content_margin_right = 28
	style.content_margin_top = 22
	style.content_margin_bottom = 22
	panel.add_theme_stylebox_override(&"panel", style)
	var content := VBoxContainer.new()
	content.add_theme_constant_override(&"separation", 12)
	panel.add_child(content)
	return content

static func backdrop(parent: Control, color: Color) -> void:
	var background := ColorRect.new()
	background.color = color
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
