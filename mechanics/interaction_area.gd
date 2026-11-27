class_name InteractionArea
extends Area2D

signal interaction_inputted

@export var enabled := true
@export var one_shot := false
var _used := false

func _init() -> void:
	monitoring = false
	collision_mask = 0

func can_interact() -> bool:
	return is_live() and enabled and not (one_shot and _used)

func is_live() -> bool:
	if not is_inside_tree():
		return false
	var node: Node = self
	while node != null:
		if node.is_queued_for_deletion():
			return false
		node = node.get_parent()
	return true

func interact(actor: Node) -> void:
	if not is_instance_valid(actor) or not can_interact():
		return
	var controls := actor.get("locks") as ControlLocks
	if controls == null or not controls.allows(ControlLocks.INTERACT):
		return
	_used = true
	interaction_inputted.emit()
	# Listeners run synchronously and may free the actor; the typed hook must not receive a freed reference.
	if not is_instance_valid(actor):
		return
	_on_interact(actor)

func _on_interact(_actor: Node) -> void:
	pass

func set_targeted_by_player(_player: Node, _targeted: bool) -> void:
	pass
