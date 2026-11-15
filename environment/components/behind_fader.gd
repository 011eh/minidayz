class_name BehindFader
extends PlayerRegion

@export var targets: Array[NodePath] = []
@export var faded_alpha: float = 0.4
@export var threshold_offset: float = 0.0
@export var margin: float = 0.0

var _sprites: Array[Sprite2D] = []
var _left: float
var _right: float
var _threshold_y: float
var _is_faded := false

func _ready() -> void:
	super._ready()
	if targets.is_empty():
		_sprites.append(get_parent() as Sprite2D)
	else:
		for path in targets:
			_sprites.append(get_node(path) as Sprite2D)
	var bounds := Rect2()
	for sprite in _sprites:
		var sprite_bounds := sprite.global_transform * sprite.get_rect()
		bounds = sprite_bounds if bounds.size == Vector2.ZERO else bounds.merge(sprite_bounds)
	_left = bounds.position.x - margin
	_right = bounds.end.x + margin
	_threshold_y = get_parent().global_position.y + threshold_offset
	# 检测带向北延伸一个地图高度，覆盖独立相机仍可看见残骸的位置。
	var top := bounds.position.y - WorldGrid.SIZE_IN_BLOCKS * WorldGrid.BLOCK_PX
	var global_bounds := Rect2(Vector2(_left, top), Vector2(_right - _left, _threshold_y - top))
	global_bounds.size -= OriginRegion.SENSOR_EXTENT
	var collision := CollisionShape2D.new()
	collision.name = &"Shape"
	var rectangle := RectangleShape2D.new()
	rectangle.size = global_bounds.size
	collision.shape = rectangle
	add_child(collision)
	collision.transform = global_transform.affine_inverse() * Transform2D(0.0, global_bounds.get_center())
	presence_changed.connect(_refresh_fade)

func _refresh_fade() -> void:
	_set_faded(has_players())

func _set_faded(value: bool) -> void:
	if value == _is_faded:
		return
	_is_faded = value
	for sprite in _sprites:
		sprite.self_modulate.a = faded_alpha if value else 1.0
