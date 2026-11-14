@tool
class_name CrossroadTemplate
extends LocationTemplate


var camp_enabled := true


func build(rng: RandomNumberGenerator) -> void:
	if _built:
		return
	if not camp_enabled:
		for container in [slots, get_node_or_null("Markers")]:
			if container == null:
				continue
			for child in container.get_children():
				container.remove_child(child)
				child.queue_free()
	super.build(rng)
