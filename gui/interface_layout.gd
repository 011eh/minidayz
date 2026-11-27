class_name InterfaceLayout
extends Control

signal layout_changed

const DEFAULT_ART_SCALE := 2
const DESIGN_HEIGHT := 672.0
const ORIGINAL_SHORT_SCREEN_HEIGHT := 590.0
const ORIGINAL_SHRINK_PER_PIXEL := 0.00185
const SCALE_ROUNDING_TOLERANCE := 0.00001

@export_range(0, 32) var design_margin := 4

# Optional client-pixel rectangle for previews on devices without display cutouts.
var safe_area_override := Rect2():
	set(value):
		safe_area_override = value
		_queue_layout()

var art_scale := DEFAULT_ART_SCALE
var _layout_queued := false

@onready var safe_area: MarginContainer = $SafeArea
@onready var bounds: Control = $SafeArea/Bounds
@onready var content: Control = $SafeArea/Bounds/Content

static func art_scale_for_height(available_height: float) -> int:
	var original_height := available_height * ORIGINAL_SHORT_SCREEN_HEIGHT / DESIGN_HEIGHT
	var shrink := 1.0 - maxf(ORIGINAL_SHORT_SCREEN_HEIGHT - original_height, 0.0) * ORIGINAL_SHRINK_PER_PIXEL
	return maxi(1, floori(DEFAULT_ART_SCALE * shrink + SCALE_ROUNDING_TOLERANCE))

func _enter_tree() -> void:
	get_viewport().size_changed.connect(_queue_layout)
	set_notify_transform(true)
	_queue_layout.call_deferred()

func _ready() -> void:
	resized.connect(_queue_layout)
	bounds.resized.connect(_update_content)
	refresh_layout()

func _exit_tree() -> void:
	get_viewport().size_changed.disconnect(_queue_layout)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		_queue_layout()

func _queue_layout() -> void:
	if not is_node_ready() or not is_inside_tree() or _layout_queued:
		return
	_layout_queued = true
	refresh_layout.call_deferred()

func refresh_layout() -> void:
	_layout_queued = false
	if not is_node_ready() or not is_inside_tree():
		return
	var screen_transform := get_viewport().get_screen_transform() * get_global_transform_with_canvas()
	var screen_rect := screen_transform * Rect2(Vector2.ZERO, size)
	var unobscured := screen_rect
	if safe_area_override.has_area():
		var client_origin := get_viewport().get_screen_transform().origin
		unobscured = screen_rect.intersection(Rect2(client_origin + safe_area_override.position, safe_area_override.size))
	elif OS.has_feature("android") or OS.has_feature("ios"):
		var device_safe_area := Rect2(DisplayServer.get_display_safe_area())
		if device_safe_area.has_area():
			unobscured = screen_rect.intersection(device_safe_area)
	art_scale = art_scale_for_height(unobscured.size.y)
	var physical_margin := float(design_margin * art_scale)
	var screen_scale := screen_transform.get_scale().abs()
	safe_area.add_theme_constant_override(&"margin_left", ceili(maxf(physical_margin, unobscured.position.x - screen_rect.position.x) / screen_scale.x))
	safe_area.add_theme_constant_override(&"margin_top", ceili(maxf(physical_margin, unobscured.position.y - screen_rect.position.y) / screen_scale.y))
	safe_area.add_theme_constant_override(&"margin_right", ceili(maxf(physical_margin, screen_rect.end.x - unobscured.end.x) / screen_scale.x))
	safe_area.add_theme_constant_override(&"margin_bottom", ceili(maxf(physical_margin, screen_rect.end.y - unobscured.end.y) / screen_scale.y))
	_update_content()

func _update_content() -> void:
	if not is_node_ready() or not is_inside_tree():
		return
	# Cancel inherited canvas stretching so art pixels keep an integer screen size.
	var screen_transform := get_viewport().get_screen_transform() * bounds.get_global_transform_with_canvas()
	var screen_scale := screen_transform.get_scale().abs()
	var physical_origin := screen_transform.origin.ceil()
	content.position = (physical_origin - screen_transform.origin) / screen_scale
	content.scale = Vector2.ONE * art_scale / screen_scale
	content.size = ((bounds.size - content.position) * screen_scale).floor() / art_scale
	layout_changed.emit()
