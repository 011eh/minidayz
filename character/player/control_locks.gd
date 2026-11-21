class_name ControlLocks
extends Node

signal changed

const MOVE := 1
const COMBAT := 2
const INTERACT := 4
const ITEMS := 8
const ALL := MOVE | COMBAT | INTERACT | ITEMS

class Lock:
	extends RefCounted
	var source: WeakRef
	var flags: int
	var exempt_context: StringName

var _locks: Array[Lock] = []
var _blocked := 0

func set_locked(source: Object, flags: int, locked: bool, exempt_context: StringName = &"") -> void:
	if not is_instance_valid(source):
		return
	for index in range(_locks.size() - 1, -1, -1):
		if _locks[index].source.get_ref() == source:
			_locks.remove_at(index)
	if locked and (flags & ALL) != 0:
		var entry := Lock.new()
		entry.source = weakref(source)
		entry.flags = flags & ALL
		entry.exempt_context = exempt_context
		_locks.append(entry)
	_refresh()

func remove_lock(source: Object) -> void:
	set_locked(source, 0, false)

func allows(flags: int) -> bool:
	_refresh()
	return (_blocked & flags) == 0

func allows_except(source: Object, flags: int, context: StringName = &"") -> bool:
	_refresh()
	for entry in _locks:
		if context != &"" and entry.exempt_context == context:
			continue
		if entry.source.get_ref() != source and (entry.flags & flags) != 0:
			return false
	return true

func _refresh() -> void:
	var blocked := 0
	for index in range(_locks.size() - 1, -1, -1):
		if _locks[index].source.get_ref() == null:
			_locks.remove_at(index)
		else:
			blocked |= _locks[index].flags
	if blocked != _blocked:
		_blocked = blocked
		changed.emit()
