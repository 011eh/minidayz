@tool
class_name Door
extends Sprite2D

signal toggled(opened: bool)

const OPEN_SOUND: AudioStream = preload("res://asset/media/action/open_door.ogg")
const CLOSE_SOUND: AudioStream = preload("res://asset/media/action/close_door.ogg")
const OPEN_METAL_SOUND: AudioStream = preload("res://asset/media/action/open_door_metal.ogg")
const CLOSE_METAL_SOUND: AudioStream = preload("res://asset/media/action/close_door_metal.ogg")

@export var double_leaf := false:
	set(value):
		double_leaf = value
		_schedule_geometry()
@export var leaf_length := 19.0:
	set(value):
		leaf_length = value
		_schedule_geometry()
@export var leaf_rise := 0.0:
	set(value):
		leaf_rise = value
		_schedule_geometry()
@export var second_leaf_length := 0.0:
	set(value):
		second_leaf_length = value
		_schedule_geometry()
@export var leaf_offset := Vector2.ZERO:
	set(value):
		leaf_offset = value
		_schedule_geometry()
@export var second_leaf_offset := Vector2.ZERO:
	set(value):
		second_leaf_offset = value
		_schedule_geometry()
@export var interaction_offset := Vector2(8, 0):
	set(value):
		interaction_offset = value
		_schedule_geometry()
@export var interaction_radius := 3.0:
	set(value):
		interaction_radius = value
		_schedule_geometry()
@export var interaction_length := 16.0:
	set(value):
		interaction_length = value
		_schedule_geometry()
@export var interaction_rotation := 1.5708:
	set(value):
		interaction_rotation = value
		_schedule_geometry()
@export var sort_offset_y := 4.0:
	set(value):
		sort_offset_y = value
		if is_instance_valid(_sort_visual):
			_update_sort_visual_offset()
@export var opened_texture: Texture2D:
	set(value):
		opened_texture = value
		if value != null:
			hframes = 1
			vframes = 1
@export var opened_offset := Vector2.ZERO
@export var metal_sound := false
@export var opened := false:
	get:
		return _opened
	set(value):
		if _opened == value:
			return
		restore_opened(value)
		if not Engine.is_editor_hint():
			if is_inside_tree() and is_node_ready():
				_play_sound()
			toggled.emit(opened)

var _opened := false
var _leaves: Array[CollisionShape2D] = []
var _geometry_pending := false
var _sound: AudioStreamPlayer2D
var _sort_visual: Node2D
var _sort_sprite: Sprite2D
var _visual_rect := Rect2()
var _closed_texture: Texture2D

func _ready() -> void:
	if opened_texture != null:
		hframes = 1
		vframes = 1
	y_sort_enabled = true
	_setup_sort_visual()
	_rebuild_geometry()
	if not Engine.is_editor_hint():
		$InteractionArea.interaction_inputted.connect(func() -> void: opened = not opened)

func _exit_tree() -> void:
	if is_instance_valid(_sound):
		_sound.stop()

func _draw() -> void:
	if is_instance_valid(_sort_sprite):
		# Retain the authored texture for scene saving, but draw only the sorting child.
		RenderingServer.canvas_item_clear(get_canvas_item())

func set_fade(alpha: float) -> void:
	self_modulate.a = alpha
	if is_instance_valid(_sort_sprite):
		_sort_sprite.self_modulate.a = alpha

func visual_rect() -> Rect2:
	if _visual_rect.has_area():
		return _visual_rect
	return super.get_rect()

func restore_opened(value: bool) -> void:
	_opened = value
	_apply_state()

func _schedule_geometry() -> void:
	if not is_node_ready() or _geometry_pending:
		return
	_geometry_pending = true
	call_deferred("_rebuild_geometry")

func _setup_sort_visual() -> void:
	if _sort_visual != null or texture == null:
		return
	_closed_texture = texture
	_visual_rect = super.get_rect()
	_sort_visual = Node2D.new()
	_sort_visual.name = &"SortVisual"
	_sort_visual.y_sort_enabled = true
	_sort_sprite = Sprite2D.new()
	_sort_sprite.name = &"Sprite"
	_sort_sprite.texture = texture
	_sort_sprite.centered = centered
	_sort_sprite.hframes = 1 if opened_texture != null else hframes
	_sort_sprite.vframes = 1 if opened_texture != null else vframes
	_sort_sprite.frame = 0 if opened_texture != null else frame
	_sort_sprite.self_modulate = self_modulate
	_update_sort_visual_offset()
	_sort_visual.add_child(_sort_sprite)
	add_child(_sort_visual, false, Node.INTERNAL_MODE_BACK)

func _update_sort_visual_offset() -> void:
	_sort_visual.position.y = sort_offset_y
	var draw_offset := opened_offset if _opened and opened_texture != null else offset
	_sort_sprite.offset = draw_offset - _sort_visual.position

func _rebuild_geometry() -> void:
	_geometry_pending = false
	_leaves.clear()
	for parent in [$StaticBody2D, $InteractionArea]:
		for child in parent.get_children(true):
			parent.remove_child(child)
			child.queue_free()
	var offsets: Array[Vector2] = [leaf_offset]
	if double_leaf:
		offsets.append(second_leaf_offset)
	for index in range(offsets.size()):
		var leaf := CollisionShape2D.new()
		leaf.name = "Leaf%d" % (index + 1)
		var segment := SegmentShape2D.new()
		var length := leaf_length if index == 0 or second_leaf_length <= 0.0 else second_leaf_length
		segment.b = Vector2(length if index == 0 else -length, leaf_rise if index == 0 else 0.0)
		leaf.shape = segment
		leaf.position = offsets[index]
		$StaticBody2D.add_child(leaf, false, Node.INTERNAL_MODE_BACK)
		_leaves.append(leaf)
	var interaction_shape := CollisionShape2D.new()
	interaction_shape.name = &"Shape"
	var capsule := CapsuleShape2D.new()
	capsule.radius = interaction_radius
	capsule.height = interaction_length
	interaction_shape.shape = capsule
	interaction_shape.rotation = interaction_rotation
	$InteractionArea.position = interaction_offset
	$InteractionArea.add_child(interaction_shape, false, Node.INTERNAL_MODE_BACK)
	_apply_state()

func _apply_state() -> void:
	frame = 0 if opened_texture != null else int(opened)
	if is_instance_valid(_sort_sprite):
		_sort_sprite.texture = opened_texture if opened and opened_texture != null else _closed_texture
		_sort_sprite.frame = 0 if opened_texture != null else frame
		_update_sort_visual_offset()
	for leaf in _leaves:
		leaf.set_deferred("disabled", opened)

func _play_sound() -> void:
	if not is_instance_valid(_sound):
		_sound = AudioStreamPlayer2D.new()
		_sound.name = &"DoorSound"
		add_child(_sound, false, Node.INTERNAL_MODE_BACK)
	_sound.stream = AudioStreams.one_shot((OPEN_METAL_SOUND if opened else CLOSE_METAL_SOUND) if metal_sound else (OPEN_SOUND if opened else CLOSE_SOUND))
	_sound.volume_db = -5.0 if metal_sound else 0.0
	_sound.play()
