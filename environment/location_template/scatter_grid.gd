@tool
class_name ScatterGrid
extends Node2D


@export var columns := 4:
	set(value):
		columns = value
		_refresh_preview()
@export var rows := 4:
	set(value):
		rows = value
		_refresh_preview()
@export var cell_size := Vector2(250, 250):
	set(value):
		cell_size = value
		_refresh_preview()
@export var primary_pool: SlotPool:
	set(value):
		primary_pool = value
		_refresh_preview()
@export_range(0.0, 1.0, 0.01) var primary_chance := 1.0:
	set(value):
		primary_chance = value
		_refresh_preview()
@export var primary_inset := Vector2(50, 50):
	set(value):
		primary_inset = value
		_refresh_preview()
@export var primary_range := Vector2(150, 150):
	set(value):
		primary_range = value
		_refresh_preview()
@export var fallback_pool: SlotPool:
	set(value):
		fallback_pool = value
		_refresh_preview()
@export var fallback_range := Vector2(250, 250):
	set(value):
		fallback_range = value
		_refresh_preview()


func scatter(rng: RandomNumberGenerator, into: Node2D) -> void:
	var occupied: Array[Rect2] = []
	for child in into.get_children():
		var bounds := _building_rect(child)
		if bounds.has_area():
			occupied.append(bounds)
	var placement_transform := into.global_transform.affine_inverse() * global_transform
	for row in range(rows):
		for column in range(columns):
			var primary := primary_chance >= 1.0 or (primary_chance > 0.0 and rng.randf() < primary_chance)
			var pool := primary_pool if primary else fallback_pool
			if pool == null:
				continue
			var scene := pool.pick(rng)
			if scene == null:
				continue
			var spread := primary_range if primary else fallback_range
			var point := Vector2(column, row) * cell_size
			if primary:
				point += primary_inset
			point += Vector2(rng.randf_range(0.0, spread.x), rng.randf_range(0.0, spread.y))
			point = placement_transform * point
			if primary and occupied.any(func(bounds: Rect2) -> bool: return bounds.has_point(point)):
				continue
			var spawned := scene.instantiate()
			var instance := spawned as Node2D
			if instance == null:
				spawned.free()
				push_error("ScatterGrid 候选根节点必须是 Node2D：%s" % scene.resource_path)
				return
			instance.position = point
			instance.name = "%s_%d_%d" % [name, column, row]
			instance.y_sort_enabled = true
			if instance.has_method("apply_spawn_rng"):
				instance.call("apply_spawn_rng", rng)
			into.add_child(instance)
			var bounds := _building_rect(instance)
			if bounds.has_area():
				occupied.append(bounds)


func _building_rect(node: Node) -> Rect2:
	if node is Building:
		return node.transform * node.footprint_rect()
	# 瞭望台沿用静态障碍基座，通过占地元数据参与建筑剔除，不把树或车辆当成建筑。
	if node is Node2D and node.has_meta(&"scatter_building_rect"):
		var bounds: Rect2 = node.get_meta(&"scatter_building_rect")
		return node.transform * bounds
	return Rect2()


func _get_configuration_warnings() -> PackedStringArray:
	var warnings: PackedStringArray = []
	if columns <= 0 or rows <= 0 or cell_size.x <= 0.0 or cell_size.y <= 0.0:
		warnings.append("行列数和子格尺寸必须大于零。")
	if primary_chance < 0.0 or primary_chance > 1.0:
		warnings.append("primary_chance 必须在 0 到 1 之间。")
	if primary_range.x < 0.0 or primary_range.y < 0.0 or fallback_range.x < 0.0 or fallback_range.y < 0.0:
		warnings.append("落点范围不能为负。")
	if primary_pool == null or primary_pool.entries.is_empty() or primary_pool.entries.all(func(entry: PackedScene) -> bool: return entry == null):
		warnings.append("primary_pool 必须包含有效候选。")
	if fallback_pool != null and (fallback_pool.entries.is_empty() or fallback_pool.entries.all(func(entry: PackedScene) -> bool: return entry == null)):
		warnings.append("fallback_pool 必须包含有效候选，或留空表示不生成。")
	return warnings


func _refresh_preview() -> void:
	queue_redraw()
	update_configuration_warnings()


func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	var size := Vector2(columns, rows) * cell_size
	var grid_color := Color(0.5, 0.7, 0.5, 0.6)
	for column in range(columns + 1):
		var x := column * cell_size.x
		draw_line(Vector2(x, 0), Vector2(x, size.y), grid_color)
	for row in range(rows + 1):
		var y := row * cell_size.y
		draw_line(Vector2(0, y), Vector2(size.x, y), grid_color)
	for row in range(rows):
		for column in range(columns):
			var origin := Vector2(column, row) * cell_size
			draw_rect(Rect2(origin + primary_inset, primary_range), Color(0.3, 0.9, 0.3, 0.15))
			if fallback_pool != null:
				draw_rect(Rect2(origin, fallback_range), Color(0.9, 0.6, 0.2, 0.4), false)
