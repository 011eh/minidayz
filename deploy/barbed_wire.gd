class_name BarbedWire
extends Area2D

signal touched(target: Node2D)

const SLOW_FACTOR := 0.25
const PLAYER_SLOW_SECONDS := 1.0
const CONTACT_WEAR := 1.0
const MAX_CONTACT_WAIT_SECONDS := 2.0

@onready var structure_health := $StructureHealth as StructureHealth
@onready var contact_shape := $Shape as CollisionShape2D

var _contacts: Dictionary = {}
var _busy := false
var _cleanup_remaining := 0.0

func _ready() -> void:
	body_entered.connect(try_contact)
	body_exited.connect(release_contact)
	structure_health.synchronize = _sync_health
	_sync_health(structure_health.health)

func _exit_tree() -> void:
	_contacts.clear()

func try_contact(target: Node2D) -> bool:
	if _busy or not WorldActionContext.belongs_to(target, self) \
			or WorldActionContext.world_owner(target) != WorldActionContext.world_owner(self) \
			or structure_health.is_destroyed() or _contacts.has(target.get_instance_id()) \
			or not _overlaps(target):
		return false
	var seconds := 0.0
	if target is Player:
		seconds = PLAYER_SLOW_SECONDS if target.status.health > 0.0 else 0.0
	elif target is CreatureBody:
		seconds = target.barbed_wire_slow_seconds()
	if not is_finite(seconds) or seconds <= 0.0:
		return false
	_busy = true
	var accepted: bool = target.apply_slow(self, SLOW_FACTOR, seconds)
	if accepted:
		_contacts[target.get_instance_id()] = true
		_cleanup_remaining = seconds
		structure_health.take_damage(DamageInfo.new(CONTACT_WEAR, DamageInfo.Source.COLLISION, target))
		touched.emit(target)
	_busy = false
	return accepted

func release_contact(target: Node2D) -> void:
	if not _busy and is_instance_valid(target):
		_contacts.erase(target.get_instance_id())

func _overlaps(target: Node2D) -> bool:
	if contact_shape.disabled or contact_shape.shape == null:
		return false
	for child in target.get_children():
		if child is CollisionShape2D and not child.disabled and child.shape != null \
				and contact_shape.shape.collide(contact_shape.global_transform, child.shape, child.global_transform):
			return true
	return false

func _sync_health(remaining: float) -> void:
	if remaining <= 0.0:
		set_deferred(&"monitoring", false)
		set_deferred(&"collision_mask", 0)
		if _cleanup_remaining <= 0.0:
			queue_free()

func _physics_process(delta: float) -> void:
	advance(delta)

func advance(seconds: float) -> void:
	if not structure_health.is_destroyed() or not WorldActionContext.is_live(self) \
			or not is_finite(seconds) or seconds <= 0.0:
		return
	_cleanup_remaining = maxf(0.0, _cleanup_remaining - seconds)
	if _cleanup_remaining <= 0.0:
		queue_free()

func to_dict() -> Dictionary:
	var health := get_node(^"StructureHealth") as StructureHealth
	return {"scene": scene_file_path, "position": [position.x, position.y], "rotation": rotation,
		"health": health.to_dict(), "cleanup_remaining": _cleanup_remaining}

func from_dict(data: Dictionary) -> bool:
	if not valid_record(data):
		return false
	(get_node(^"StructureHealth") as StructureHealth).from_dict(data.health, false)
	_cleanup_remaining = float(data.get("cleanup_remaining", 0.0))
	return true

func valid_record(data: Dictionary) -> bool:
	return not is_inside_tree() and not _busy and WorldActionContext.is_retained(self) \
		and data.get("health") is Dictionary \
		and (get_node(^"StructureHealth") as StructureHealth).valid_record(data.health) \
		and SaveRecord.number(data.get("cleanup_remaining", 0.0), 0.0, MAX_CONTACT_WAIT_SECONDS)
