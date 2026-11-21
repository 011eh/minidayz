class_name StateMachine
extends Node

signal transitioned(previous: StringName, current: StringName)

@export var initial_state: StringName = &"Idle"
var current: State

func setup(context: Node) -> void:
	for child in get_children():
		if child is State:
			child.setup(context)
			var callback := _on_finished.bind(child)
			if not child.finished.is_connected(callback):
				child.finished.connect(callback)

func transition_to(state_name: StringName, params: Dictionary = {}, restart := false) -> bool:
	var next := get_state(state_name)
	assert(next != null, "状态机没有 %s 状态" % state_name)
	if next == null or (next == current and not restart) or not next.can_enter():
		return false
	var previous := current
	if previous != null:
		previous.exit()
	current = next
	_on_state_selected(next)
	next.enter(params)
	transitioned.emit(previous.name if previous != null else &"", next.name)
	return true

func get_state(state_name: StringName) -> State:
	return get_node_or_null(NodePath(state_name)) as State

func current_name() -> StringName:
	return current.name if current != null else &""

func physics_update(delta: float) -> void:
	if current != null:
		current.physics_update(delta)

func handle_input(event: InputEvent) -> void:
	if current != null:
		current.handle_input(event)

func _on_state_selected(_state: State) -> void:
	pass

func _on_finished(next_state: StringName, source: State) -> void:
	if source == current:
		transition_to(next_state)
