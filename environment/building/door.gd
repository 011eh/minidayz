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

func _ready() -> void:
	_rebuild_geometry()
	if not Engine.is_editor_hint():
		$InteractionArea.interaction_inputted.connect(func() -> void: opened = not opened)

func _exit_tree() -> void:
	if is_instance_valid(_sound):
		_sound.stop()

func set_fade(alpha: float) -> void:
	self_modulate.a = alpha

func restore_opened(value: bool) -> void:
	_opened = value
	_apply_state()

func _schedule_geometry() -> void:
	if not is_node_ready() or _geometry_pending:
		return
	_geometry_pending = true
	call_deferred("_rebuild_geometry")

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
	frame = 1 if opened else 0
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
