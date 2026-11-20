class_name ItemDropHighlight
extends Control

var target: Control
var region: Control

static func attach(control: Control, area: Control = null) -> void:
	var highlight := ItemDropHighlight.new()
	highlight.target = control
	highlight.region = area if area != null else control
	highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	control.add_child(highlight)

func _ready() -> void:
	visible = false
	set_process(false)

func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN:
		set_process(true)
	elif what == NOTIFICATION_DRAG_END:
		visible = false
		set_process(false)

func _process(_delta: float) -> void:
	var area := Rect2(Vector2.ZERO, target.size) if region == target else region.get_rect()
	visible = target._can_drop_data(area.get_center(), get_viewport().gui_get_drag_data())
	position = area.position
	size = area.size
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ONE, size - Vector2(2, 2)), Color(0.5, 0.9, 0.5, 0.85), false, 1.0)
