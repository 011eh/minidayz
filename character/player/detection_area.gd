class_name PlayerDetectionArea
extends Area2D

signal interaction_target_changed(target: InteractionArea)

const INTERACT_DEBOUNCE_MSEC := 100

var detectable_list: Array[InteractionArea] = []
var _last_interact_msec := -INTERACT_DEBOUNCE_MSEC
var _interaction_target: InteractionArea
@onready var reach_area := $ReachArea as Area2D
@onready var _player := owner as Player

func _ready() -> void:
	area_entered.connect(_on_area_entered)
	area_exited.connect(_on_area_exited)
	reach_area.area_entered.connect(_on_reach_entered)

func _process(_delta: float) -> void:
	_refresh_interaction_target()

func _exit_tree() -> void:
	_set_interaction_target(null)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_DISABLED:
		_set_interaction_target(null)

func _refresh_interaction_target() -> void:
	var target: InteractionArea
	if is_instance_valid(_player) and _player.is_inside_tree() and not _player.is_queued_for_deletion() \
			and _player.input_enabled and _player.status.health > 0.0 \
			and not _player.is_driving() and _player.locks.allows(ControlLocks.INTERACT):
		target = get_interaction_target()
	_set_interaction_target(target)

func _set_interaction_target(target: InteractionArea) -> void:
	if target == _interaction_target:
		return
	if is_instance_valid(_interaction_target):
		_interaction_target.set_targeted_by_player(_player, false)
	_interaction_target = target
	if is_instance_valid(_interaction_target):
		_interaction_target.set_targeted_by_player(_player, true)
	interaction_target_changed.emit(_interaction_target)

func get_interaction_target() -> InteractionArea:
	var reachable := get_interactable_list()
	if not reachable.is_empty():
		return reachable.front() as InteractionArea
	var closest: InteractionArea
	var closest_distance := INF
	for area in detectable_list:
		if _is_live_interaction_area(area) and area.can_interact():
			var distance := global_position.distance_squared_to(area.global_position)
			if distance < closest_distance:
				closest = area
				closest_distance = distance
	return closest

func _on_area_entered(area: Variant) -> void:
	if _is_live_interaction_area(area) and not detectable_list.has(area):
		detectable_list.append(area)

func _on_area_exited(area: Variant) -> void:
	if is_instance_valid(area) and area is InteractionArea:
		detectable_list.erase(area)

func _sort_detectable() -> void:
	detectable_list = detectable_list.filter(_is_live_interaction_area)
	detectable_list.sort_custom(_closer)

func _closer(first: InteractionArea, second: InteractionArea) -> bool:
	return global_position.distance_squared_to(first.global_position) < global_position.distance_squared_to(second.global_position)

func _on_reach_entered(area: Variant) -> void:
	if is_instance_valid(_player) and _is_live_interaction_area(area) and area == _player.approach_target:
		_player.clear_approach()
		# Removing a picked-up node must wait until physics queries finish.
		_interact_deferred.call_deferred(area, _player.approach_revision)

func _interact_deferred(area: Variant, revision: int) -> void:
	if is_instance_valid(_player) and _player.approach_revision == revision:
		_interact(area)

func _interact(area: Variant) -> void:
	if is_instance_valid(_player) and _player.locks.allows(ControlLocks.INTERACT) \
			and _is_live_interaction_area(area) and area.can_interact():
		area.interact(_player)

func get_interactable_list() -> Array[Area2D]:
	return reach_area.get_overlapping_areas().filter(func(area: Variant) -> bool:
		return _is_live_interaction_area(area) and area.can_interact()
	)

func _is_live_interaction_area(area: Variant) -> bool:
	return is_instance_valid(area) and area is InteractionArea and area.is_live()

func request_interaction() -> void:
	if not is_instance_valid(_player) or not _player.locks.allows(ControlLocks.INTERACT):
		return
	var areas := get_interactable_list()
	if not areas.is_empty():
		_player.clear_approach()
		_interact(areas.front())
	else:
		_sort_detectable()
		var target := get_interaction_target()
		if target != null:
			_player.approach(target)

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"interact"):
		return
	if is_instance_valid(_player) and _player.is_driving():
		return
	var now := Time.get_ticks_msec()
	if now - _last_interact_msec >= INTERACT_DEBOUNCE_MSEC:
		_last_interact_msec = now
		request_interaction()
	get_viewport().set_input_as_handled()
