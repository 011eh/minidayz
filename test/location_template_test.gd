@tool
extends Node2D


@export var template_scenes: Array[PackedScene] = []
@export var fixed_seed: int = 0
@export var draw_block_bounds := true:
	set(value):
		draw_block_bounds = value
		queue_redraw()

var _index := 0
var _seed_value: int
var _template: LocationTemplate
var _label: Label


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	for child in get_children():
		if child is LocationTemplate:
			child.free()
	var layer := CanvasLayer.new()
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(12, 8)
	scroll.size = Vector2(560, 680)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 16)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 6)
	scroll.add_child(_label)
	layer.add_child(scroll)
	add_child(layer)
	_rebuild(fixed_seed if fixed_seed != 0 else randi())


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or template_scenes.is_empty():
		return
	match key.keycode:
		KEY_LEFT:
			_index = posmod(_index - 1, template_scenes.size())
		KEY_RIGHT:
			_index = posmod(_index + 1, template_scenes.size())
		KEY_R:
			_seed_value = randi()
		_:
			return
	_rebuild(_seed_value)
	get_viewport().set_input_as_handled()


func _rebuild(seed_value: int) -> void:
	if is_instance_valid(_template):
		_template.free()
	_seed_value = seed_value
	if template_scenes.is_empty() or template_scenes[_index] == null:
		_label.text = "未配置可预览的模板。"
		return
	var instance := template_scenes[_index].instantiate()
	_template = instance as LocationTemplate
	if _template == null:
		instance.free()
		_label.text = "所选场景的根节点必须是 LocationTemplate。"
		return
	add_child(_template)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_template.build(rng)
	_label.text = "\n".join(_report())
	queue_redraw()


func _report() -> PackedStringArray:
	var lines: PackedStringArray = [
		"%d / %d  %s" % [_index + 1, template_scenes.size(), _template.scene_file_path.get_file()],
		"seed = %d    (← / → 切换，R 重掷，滚轮查看清单)" % _seed_value,
	]
	if _template.slots == null:
		return lines
	for child in _template.slots.get_children():
		if child is TemplateSlot or child.is_queued_for_deletion():
			continue
		var spawned := child as Node2D
		if spawned == null or spawned.scene_file_path.is_empty():
			continue
		var frame_text := ""
		if spawned is Vehicle:
			var sprite := spawned.get_node_or_null("Sprite") as Sprite2D
			if sprite != null:
				frame_text = "  颜色及开闭状态帧=%d" % sprite.frame
		lines.append("%s  @ (%.2f, %.2f)%s" % [
			spawned.scene_file_path.get_file().get_basename(),
			spawned.position.x, spawned.position.y, frame_text])
	return lines


func _draw() -> void:
	if not draw_block_bounds:
		return
	for child in get_children():
		var template := child as LocationTemplate
		if template != null:
			draw_rect(Rect2(template.position, Vector2.ONE * WorldGrid.BLOCK_PX),
				Color(1, 1, 1, 0.35), false, 2.0)
