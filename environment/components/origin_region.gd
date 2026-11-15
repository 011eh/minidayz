class_name OriginRegion
extends PlayerRegion

const SENSOR_EXTENT := Vector2(2, 2)

var _authored_bounds := Rect2()

func _ready() -> void:
	var collision := $Shape as CollisionShape2D
	var rectangle := collision.shape as RectangleShape2D
	_authored_bounds = (collision.transform * Rect2(-rectangle.size * 0.5, rectangle.size)).abs()
	var bounds := (global_transform * _authored_bounds).abs()
	# 探测器从玩家原点向左上延伸；在全局坐标收缩区域，保持缩放和镜像后的原点边界。
	bounds.size -= SENSOR_EXTENT
	var adjusted := RectangleShape2D.new()
	adjusted.size = bounds.size
	collision.shape = adjusted
	collision.transform = global_transform.affine_inverse() * Transform2D(0.0, bounds.get_center())
	super._ready()

func bounds_rect() -> Rect2:
	if is_node_ready():
		return _authored_bounds
	var collision := $Shape as CollisionShape2D
	var rectangle := collision.shape as RectangleShape2D
	return (collision.transform * Rect2(-rectangle.size * 0.5, rectangle.size)).abs()
