class_name PumpInteraction
extends InteractionArea


func can_interact() -> bool:
	var pump := get_parent() as WaterPump
	return super.can_interact() and pump != null and pump.available()

func _on_interact(actor: Node) -> void:
	var pump := get_parent() as WaterPump
	if pump != null:
		pump.drink(actor)
