@tool
class_name LocationTemplate
extends Node2D


const TILE_PX := WorldGrid.TILE_PX
const BLOCK_SIZE_IN_TILE := WorldGrid.BLOCK_SIZE_IN_TILE
const BLOCK_PX := WorldGrid.BLOCK_PX

@export var requires_footprint := true:
	set(value):
		requires_footprint = value
		update_configuration_warnings()
@export var crossroad_camp_neighbor := false
@export var minimap_icon: StringName = &""

var _footprint_cells: Array[Vector2i] = []
var _footprint_cached := false
var _built := false

var footprint: TileMapLayer:
	get: return get_node_or_null(^"Footprint") as TileMapLayer

var slots: Node2D:
	get: return get_node_or_null(^"Slots") as Node2D


func _ready() -> void:
	if Engine.is_editor_hint() or get_parent() != get_tree().root:
		return
	var rng := RandomNumberGenerator.new()
	build(rng)

func build(rng: RandomNumberGenerator) -> void:
	if _built:
		return
	_built = true
	footprint_cells()
	_build_slots(rng)
	_build_markers(rng)
	var footprint := self.footprint
	if footprint != null:
		remove_child(footprint)
		footprint.queue_free()

func footprint_cells() -> Array[Vector2i]:
	if not _footprint_cached:
		var footprint := self.footprint
		if footprint != null:
			_footprint_cells = footprint.get_used_cells()
		_footprint_cached = true
	return _footprint_cells.duplicate()

func _build_slots(rng: RandomNumberGenerator) -> void:
	var slots := self.slots
	if slots == null:
		return
	for child in slots.get_children():
		if child is RepeatLine:
			child.expand(rng, slots)
			slots.remove_child(child)
			child.queue_free()
			continue
		if child is ScatterGrid:
			child.scatter(rng, slots)
			slots.remove_child(child)
			child.queue_free()
			continue
		var t_slot := child as TemplateSlot
		if t_slot == null:
			continue
		var choice := t_slot.pick(rng)
		var slot_name := t_slot.name
		slots.remove_child(t_slot)
		if choice != null:
			var inst := choice.scene.instantiate()
			inst.name = slot_name
			var inst_2d := inst as Node2D
			if inst_2d != null:
				inst_2d.position = choice.position
				inst_2d.y_sort_enabled = true
			if inst.has_method("apply_spawn_rng"):
				inst.call("apply_spawn_rng", rng)
			slots.add_child(inst)
		t_slot.queue_free()


func _build_markers(rng: RandomNumberGenerator) -> void:
	var markers := get_node_or_null("Markers") as Node2D
	if markers == null:
		return
	markers.y_sort_enabled = true
	for child in markers.get_children():
		if child.has_method("apply_spawn_rng"):
			child.call("apply_spawn_rng", rng)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings: PackedStringArray = []
	if requires_footprint and footprint == null:
		warnings.append("缺少 Footprint (TileMapLayer) 子节点。")
	if get_node_or_null("Slots") == null:
		warnings.append("缺少 Slots (Node2D) 子节点。")
	return warnings


@export_group("Editor Preview", "preview_")
@export var preview_bounds: bool = true:
	set(value):
		preview_bounds = value
		queue_redraw()

@export_group("", "")
func _draw() -> void:
	if not Engine.is_editor_hint() or not preview_bounds:
		return
	draw_rect(Rect2(Vector2.ZERO, Vector2(BLOCK_PX, BLOCK_PX)), _editor_grid_color(), false, 1.0)


## 取编辑器 2D 网格线的颜色，让地块框与画布网格视觉一致。
## 导出版本不存在 EditorInterface 这个标识符，故走 get_singleton 动态取，避免解析期报错。
func _editor_grid_color() -> Color:
	return Engine.get_singleton(&"EditorInterface") \
		.get_editor_settings() \
		.get_setting("editors/3d/primary_grid_color")
