class_name NoiseBus
extends Node

## World-level noise broadcast. Listeners (creatures) connect to `noise_emitted`.

const GROUP := &"noise_bus"

signal noise_emitted(position: Vector2, radius: float)

func _enter_tree() -> void:
	add_to_group(GROUP)

func emit_noise(position: Vector2, radius: float) -> void:
	if radius > 0.0 and is_finite(radius) and position.is_finite():
		noise_emitted.emit(position, radius)

## The bus of the nearest ancestor that owns one, so two worlds in one tree stay separate.
static func find_for(node: Node) -> NoiseBus:
	var ancestor := node
	while ancestor != null:
		for child in ancestor.get_children():
			if child is NoiseBus and not child.is_queued_for_deletion():
				return child
		ancestor = ancestor.get_parent()
	return null
