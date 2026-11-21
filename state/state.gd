class_name State
extends Node

signal finished(next_state: StringName)

func setup(_context: Node) -> void:
	pass

func can_enter() -> bool:
	return true

func enter(_params: Dictionary) -> void:
	pass

func exit() -> void:
	pass

func physics_update(_delta: float) -> void:
	pass

func handle_input(_event: InputEvent) -> void:
	pass
