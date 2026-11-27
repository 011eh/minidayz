class_name InteractionHint
extends Control

const TARGET_OFFSET := Vector2(0.0, 16.0)
const TEXT_BORDER := 2.0

var player: Player
var target: InteractionArea
var _bindings := SignalBindings.new()

@onready var layout: InterfaceLayout = $Layout
@onready var label: Label = $Layout/SafeArea/Bounds/Content/Hint

func _ready() -> void:
	layout.layout_changed.connect(refresh)
	setup(player)

func _enter_tree() -> void:
	if is_node_ready():
		_connect_player()
		refresh()

func _exit_tree() -> void:
	_bindings.clear()

func setup(value: Player) -> void:
	_bindings.clear()
	player = value
	if is_node_ready():
		_connect_player()
		refresh()

func _connect_player() -> void:
	if not WorldActionContext.is_live(player):
		return
	_bindings.bind(player.control_permission_changed, refresh)
	_bindings.bind(player.died, refresh)
	_bindings.bind(player.tree_exiting, _on_player_exiting)

func _on_player_exiting() -> void:
	setup(null)

func _process(_delta: float) -> void:
	refresh()

func refresh() -> void:
	target = null
	if WorldActionContext.is_live(player) and player.is_inside_tree() \
			and player.input_enabled and player.status.health > 0.0 \
			and not player.is_driving() and player.locks.allows(ControlLocks.INTERACT):
		target = _find_target()
	visible = target != null
	if target == null:
		return
	label.text = tr("Interact [E]")
	var font := label.get_theme_font(&"font")
	var natural_size := font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, label.get_theme_font_size(&"font_size"))
	var available_size := (layout.content.size - Vector2.ONE * TEXT_BORDER * 2.0).floor().max(Vector2.ONE)
	var width := minf(ceilf(natural_size.x), available_size.x)
	label.custom_maximum_size = Vector2(width, -1.0)
	label.size = Vector2(width, 0.0)
	label.size.y = ceilf(label.get_minimum_size().y)
	var target_position := target.get_global_transform_with_canvas().origin
	var anchor := layout.content.get_global_transform_with_canvas().affine_inverse() * target_position
	var minimum := Vector2.ONE * TEXT_BORDER
	var maximum := (layout.content.size - label.size - minimum).floor().max(minimum)
	label.position = (anchor + TARGET_OFFSET - Vector2(label.size.x / 2.0, 0.0)).floor().clamp(minimum, maximum)

func _find_target() -> InteractionArea:
	var detection := player.detection_area
	var reachable := detection.get_interactable_list()
	if not reachable.is_empty():
		return reachable.front() as InteractionArea
	var closest: InteractionArea
	var closest_distance := INF
	for area in detection.detectable_list:
		if not is_instance_valid(area) or not area.can_interact():
			continue
		var distance := detection.global_position.distance_squared_to(area.global_position)
		if distance < closest_distance:
			closest = area
			closest_distance = distance
	return closest
