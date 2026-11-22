class_name ProjectileHit
extends RefCounted

static func resolve(collider: Object, target_layers: int) -> Node:
	if not is_instance_valid(collider) or not collider is CollisionObject2D:
		return null
	var receiver: Node = collider.body if collider is BulletHitbox else collider
	if not is_instance_valid(receiver) or not receiver.has_method(&"take_damage"):
		return null
	if collider.collision_layer & PhysicsLayers.WORLD:
		return receiver if collider.is_in_group(&"structure") else null
	return receiver if collider.collision_layer & target_layers else null

static func deliver(receiver: Node, info: DamageInfo) -> void:
	if is_instance_valid(receiver) and receiver.has_method(&"take_damage"):
		receiver.call(&"take_damage", info)
