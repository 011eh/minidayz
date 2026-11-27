class_name ActionProgress
extends ProgressBar

const ACTOR_OFFSET := Vector2(-20.0, -37.0)

@export var status: PlayerStatus

var duration := 0.0
var _bindings := SignalBindings.new()

@onready var _canvas: CanvasLayer = $Canvas
@onready var layout: InterfaceLayout = $Canvas/Layout
@onready var bar: ProgressBar = $Canvas/Layout/SafeArea/Bounds/Content/Bar

func _enter_tree() -> void:
	if is_node_ready():
		_bind_status.call_deferred()

func _ready() -> void:
	layout.layout_changed.connect(_update_position)
	_bind_status()

func _bind_status() -> void:
	_bindings.clear()
	if not is_inside_tree():
		return
	if is_instance_valid(status):
		_bindings.bind(status.item_use_state_changed, _sync_action)
	_sync_action(is_instance_valid(status) and status.action_runner.active)

func _exit_tree() -> void:
	_bindings.clear()

func _process(_delta: float) -> void:
	if is_instance_valid(status) and status.action_runner.active:
		_update_progress()
	else:
		_sync_action(false)

func _sync_action(active: bool) -> void:
	visible = active
	_canvas.visible = active
	set_process(active)
	duration = 0.0
	if not active:
		set_value_no_signal(0.0)
		bar.set_value_no_signal(0.0)
		return
	var action: Dictionary = status.to_dict().action
	var saved_duration: Variant = action.get("duration")
	if saved_duration is float or saved_duration is int:
		if is_finite(float(saved_duration)) and float(saved_duration) >= 0.0:
			duration = float(saved_duration)
	elif action.get("kind") == "item":
		var resource := ItemCreator.get_resource(int(action.get("id", -1))) as NumberItemResource
		if resource != null:
			if action.get("intent") == PlayerStatus.ItemUseKind.BANDAGE:
				duration = resource.bandage_seconds
			elif resource.consumable != null:
				duration = resource.consumable.use_seconds
	duration = maxf(duration, status.item_use_remaining)
	_update_progress()

func _update_progress() -> void:
	set_value_no_signal(clampf(1.0 - status.item_use_remaining / duration, 0.0, 1.0) if duration > 0.0 else 1.0)
	bar.set_value_no_signal(value)
	_update_position()

func _update_position() -> void:
	if not is_inside_tree() or not is_instance_valid(status):
		return
	var actor := status.get_parent() as Node2D
	if actor == null or not actor.is_inside_tree():
		return
	var actor_position := actor.get_global_transform_with_canvas().origin
	var anchor := layout.content.get_global_transform_with_canvas().affine_inverse() * actor_position
	bar.position = (anchor + ACTOR_OFFSET).floor().clamp(Vector2.ZERO, (layout.content.size - bar.size).floor())
