class_name BunkerEntranceInteraction
extends InteractionArea

func _on_interact(actor: Node) -> void:
	if actor is Player:
		(get_parent() as BunkerEntrance).request_entry(actor)
