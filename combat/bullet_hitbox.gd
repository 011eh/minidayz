class_name BulletHitbox
extends Area2D


const SIZE := Vector2(30, 30)
const LAYER := 1 << 2

var body: Node

func _init(owner_body: Node = null, centre := Vector2.ZERO) -> void:
	body = owner_body
	name = "BulletHitbox"
	position = centre
	collision_layer = LAYER
	collision_mask = 0
	monitoring = false
	monitorable = true
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = SIZE
	shape.shape = rectangle
	add_child(shape)

func take_damage(info: DamageInfo) -> void:
	if is_instance_valid(body) and body.has_method(&"take_damage"):
		body.take_damage(info)
