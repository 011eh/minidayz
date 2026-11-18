class_name ShootingRangeButton
extends InteractionArea

func can_interact() -> bool:
	var panel := get_parent() as ShootingRangePanel
	return super.can_interact() and panel != null and panel.available()

func _on_interact(actor: Node) -> void:
	if actor is Player:
		(get_parent() as ShootingRangePanel).press(actor)
