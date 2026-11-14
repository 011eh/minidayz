@tool
class_name RepeatLine
extends TemplateSlot


@export_range(1, 256) var count := 2:
	set(value):
		count = value
		queue_redraw()
		update_configuration_warnings()
@export var spacing := Vector2(60, 0):
	set(value):
		spacing = value
		queue_redraw()
		update_configuration_warnings()


func expand(rng: RandomNumberGenerator, into: Node2D) -> void:
	for index in range(count):
		var choice := pick(rng)
		if choice == null:
			continue
		var spawned := choice.scene.instantiate()
		var instance := spawned as Node2D
		if instance == null:
			spawned.free()
			push_error("RepeatLine 候选根节点必须是 Node2D：%s" % choice.scene.resource_path)
			return
		instance.position = into.to_local(to_global(spacing * index + choice.position - position))
		instance.name = "%s_%d" % [name, index]
		instance.y_sort_enabled = true
		if instance.has_method("apply_spawn_rng"):
			instance.call("apply_spawn_rng", rng)
		into.add_child(instance)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := super._get_configuration_warnings()
	if count <= 0 or (count > 1 and spacing == Vector2.ZERO):
		warnings.append("重复数量必须大于零，多次重复的间距不能为零。")
	return warnings


func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	for index in range(count):
		draw_set_transform(spacing * index)
		super._draw()
	draw_set_transform(Vector2.ZERO)
