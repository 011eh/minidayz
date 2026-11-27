@tool
class_name SortSegment
extends Node2D

@export var texture: Texture2D:
	set(value):
		texture = value
		_apply()
@export var region_rect := Rect2():
	set(value):
		region_rect = value
		_apply()
@export var draw_offset := Vector2.ZERO:
	set(value):
		draw_offset = value
		_apply()

@onready var _sprite := $Sprite as Sprite2D

func _ready() -> void:
	_apply()

func _apply() -> void:
	if not is_node_ready():
		return
	_sprite.texture = texture
	_sprite.centered = false
	_sprite.region_enabled = region_rect.size.x > 0.0 and region_rect.size.y > 0.0
	_sprite.region_rect = region_rect
	_sprite.offset = draw_offset
