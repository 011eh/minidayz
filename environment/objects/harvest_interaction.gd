class_name HarvestInteraction
extends InteractionArea

func can_interact() -> bool:
	var plant := get_parent() as HarvestablePlant
	return super.can_interact() and plant != null and plant.can_harvest()

func _on_interact(actor: Node) -> void:
	var plant := get_parent() as HarvestablePlant
	if plant != null:
		plant.harvest(actor)
