class_name DestructibleStructure
extends StaticBody2D

@export var structure_health: StructureHealth
@export var destroyed_by_charge := false
@export var cleanup_seconds := 1.0

var cleanup_remaining := 0.0
var _destroyed := false
var _restored := false
var _intact_layers: Array[int] = []

func _enter_tree() -> void:
	add_to_group(&"structure")

func _ready() -> void:
	if structure_health == null:
		push_error("Structure 缺少生命组件")
		return
	structure_health.synchronize = _sync_health
	_remember_collision()
	if _restored:
		_sync_restored_state()
	else:
		_sync_health(structure_health.health)

func _sync_health(remaining: float) -> void:
	if remaining <= 0.0:
		_on_destroyed()

func take_damage(info: DamageInfo) -> void:
	if info != null and info.attacker != null \
			and not WorldActionContext.belongs_to(self, info.attacker):
		return
	if is_instance_valid(structure_health):
		structure_health.take_damage(info)

func take_creature_contact(amount: float, attacker: Node, charging := false) -> void:
	if not is_instance_valid(structure_health) or not WorldActionContext.is_live(attacker):
		return
	if charging and destroyed_by_charge:
		amount = structure_health.max_health
	take_damage(DamageInfo.new(amount, DamageInfo.Source.COLLISION if charging else DamageInfo.Source.ZOMBIE, attacker))

func _on_destroyed() -> void:
	if _destroyed:
		return
	_destroyed = true
	cleanup_remaining = cleanup_seconds
	set_deferred(&"collision_layer", 0)
	set_deferred(&"collision_mask", 0)
	var sprite := get_node_or_null(^"Sprite") as Sprite2D
	if sprite != null and sprite.hframes * sprite.vframes > 1:
		sprite.frame = 1

func _physics_process(delta: float) -> void:
	advance(delta)

func advance(seconds: float) -> void:
	if not _destroyed or not WorldActionContext.is_live(self) or not is_finite(seconds) or seconds <= 0.0:
		return
	cleanup_remaining = maxf(0.0, cleanup_remaining - seconds)
	modulate.a = cleanup_remaining / cleanup_seconds if cleanup_seconds > 0.0 else 0.0
	if cleanup_remaining <= 0.0:
		queue_free()

func to_dict() -> Dictionary:
	return {"scene": scene_file_path, "position": [position.x, position.y], "rotation": rotation,
		"health": structure_health.to_dict() if is_instance_valid(structure_health) else {},
		"destroyed": _destroyed, "cleanup_remaining": cleanup_remaining}

func valid_record(data: Dictionary) -> bool:
	if not WorldActionContext.is_retained(self) or not is_instance_valid(structure_health) \
			or not data.get("health") is Dictionary or not structure_health.valid_record(data.health) \
			or not data.get("destroyed") is bool \
			or not SaveRecord.number(data.get("cleanup_remaining"), 0.0, cleanup_seconds):
		return false
	return data.destroyed == (data.health.health <= 0.0) \
		and (data.destroyed or data.cleanup_remaining == 0.0)

func from_dict(data: Dictionary) -> bool:
	if not valid_record(data):
		return false
	_remember_collision()
	# Restore the host first; replaying destruction would reset its saved cleanup deadline.
	_destroyed = data.destroyed
	cleanup_remaining = float(data.cleanup_remaining)
	_restored = true
	structure_health.from_dict(data.health, false)
	if is_node_ready():
		_sync_restored_state()
	return true

func _remember_collision() -> void:
	if _intact_layers.is_empty():
		_intact_layers.assign([collision_layer, collision_mask])

func _sync_restored_state() -> void:
	set_deferred(&"collision_layer", 0 if _destroyed else _intact_layers[0])
	set_deferred(&"collision_mask", 0 if _destroyed else _intact_layers[1])
	var sprite := get_node_or_null(^"Sprite") as Sprite2D
	if sprite != null and sprite.hframes * sprite.vframes > 1:
		sprite.frame = int(_destroyed)
	modulate.a = cleanup_remaining / cleanup_seconds if _destroyed and cleanup_seconds > 0.0 else 1.0
