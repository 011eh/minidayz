class_name SpeedModifiers
extends Node

class Modifier:
	extends RefCounted
	var source: WeakRef
	var amount: float

var _modifiers: Array[Modifier] = []
var _slows: Dictionary = {}
var _slow_parent: WeakRef
var _slow_world: WeakRef
var _slow_serial := 0

func _exit_tree() -> void:
	clear_slows()

func set_slow(source: Node, factor: float, seconds: float) -> bool:
	var actor := get_parent()
	if not is_finite(factor) or factor <= 0.0 or factor >= 1.0 \
			or not is_finite(seconds) or seconds <= 0.0 \
			or not WorldActionContext.belongs_to(source, actor) \
			or WorldActionContext.world_owner(source) != WorldActionContext.world_owner(actor):
		return false
	_validate_slow_context()
	_slow_parent = weakref(actor.get_parent())
	_slow_world = weakref(WorldActionContext.world_owner(actor))
	# The actor owns the duration so consuming the source does not end its effect.
	_slow_serial += 1
	_slows[_slow_serial] = {"factor": factor, "remaining": seconds}
	return true

func advance(seconds: float) -> void:
	if not is_finite(seconds) or seconds <= 0.0:
		return
	_validate_slow_context()
	for source_id in _slows.keys():
		_slows[source_id].remaining -= seconds
		if _slows[source_id].remaining <= 0.0:
			_slows.erase(source_id)

func clear_slows() -> void:
	_slows.clear()
	_slow_parent = null
	_slow_world = null

func slow_factor() -> float:
	_validate_slow_context()
	var factor := 1.0
	for effect in _slows.values():
		factor *= effect.factor
	return factor

func _validate_slow_context() -> void:
	if _slows.is_empty():
		return
	var actor := get_parent()
	if not WorldActionContext.is_live(actor) or _slow_parent == null or _slow_world == null \
			or actor.get_parent() != _slow_parent.get_ref() \
			or WorldActionContext.world_owner(actor) != _slow_world.get_ref():
		clear_slows()

func set_modifier(source: Object, amount: float) -> void:
	if not is_instance_valid(source) or not is_finite(amount):
		return
	remove_modifier(source)
	if amount != 0.0:
		var modifier := Modifier.new()
		modifier.source = weakref(source)
		modifier.amount = amount
		_modifiers.append(modifier)

func remove_modifier(source: Object) -> void:
	for index in range(_modifiers.size() - 1, -1, -1):
		if _modifiers[index].source.get_ref() == null or _modifiers[index].source.get_ref() == source:
			_modifiers.remove_at(index)

func apply(base_speed: float) -> float:
	var speed := base_speed
	for index in range(_modifiers.size() - 1, -1, -1):
		if _modifiers[index].source.get_ref() == null:
			_modifiers.remove_at(index)
		else:
			speed += _modifiers[index].amount
	return maxf(speed, 0.0) * slow_factor()
