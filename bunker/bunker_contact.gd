class_name BunkerContact
extends RefCounted

static func overlaps_current_shapes(first: Area2D, second: Area2D) -> bool:
	for probe in first.get_children():
		if probe is CollisionShape2D and not probe.disabled and probe.shape != null:
			for target in second.get_children():
				if target is CollisionShape2D and not target.disabled and target.shape != null \
						and probe.shape.collide(probe.global_transform, target.shape, target.global_transform):
					return true
	return false
