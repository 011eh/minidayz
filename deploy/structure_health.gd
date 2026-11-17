class_name StructureHealth
extends Node

signal health_changed(remaining: float)
signal destroyed

@export var max_health := 100.0
@export var bullet_multiplier := 1.0
@export var trap_multiplier := 1.0

var health: float:
	get:
		return _health if _initialized else max_health

var _health := 0.0
var _initialized := false
var _notifying := false
var synchronize: Callable

func _ready() -> void:
	if not _initialized:
		_health = max_health
		_initialized = true

func is_destroyed() -> bool:
	return health <= 0.0

func take_damage(info: DamageInfo) -> bool:
	if _notifying or not WorldActionContext.is_live(self) or is_destroyed() or info == null \
			or not is_finite(info.amount) or info.amount <= 0.0:
		return false
	if info.attacker != null and not WorldActionContext.belongs_to(info.attacker, get_parent()):
		return false
	var multiplier := 1.0
	if info.source == DamageInfo.Source.BULLET:
		multiplier = bullet_multiplier
	elif info.source == DamageInfo.Source.TRAP:
		multiplier = trap_multiplier
	if not is_finite(multiplier) or multiplier <= 0.0:
		return false
	_health = maxf(0.0, health - info.amount * multiplier)
	_initialized = true
	_notify()
	return true

func to_dict() -> Dictionary:
	return {"health": health}

func valid_record(data: Dictionary) -> bool:
	return not _notifying and WorldActionContext.is_retained(self) \
		and SaveRecord.number(data.get("health"), 0.0, max_health)

func from_dict(data: Dictionary, notify := true) -> bool:
	if not valid_record(data):
		return false
	_health = float(data.health)
	_initialized = true
	if notify:
		_notify()
	return true

func _notify() -> void:
	_notifying = true
	if synchronize.is_valid():
		synchronize.call(health)
	health_changed.emit(health)
	if is_destroyed():
		destroyed.emit()
	_notifying = false
