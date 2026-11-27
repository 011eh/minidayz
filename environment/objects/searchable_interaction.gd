class_name SearchableInteraction
extends InteractionArea

signal search_finished(found_any: bool)

@export var search_root: Node
var _searched := false
var _targeting_players: Array[Node] = []

func _ready() -> void:
	call_deferred("_bind_points")

func get_container() -> Node:
	return search_root if is_instance_valid(search_root) else get_parent()

func _bind_points() -> void:
	for point in loot_points():
		point.bind_search(self)
	_select_vehicle_appearance()
	_update_highlight()

func _select_vehicle_appearance() -> void:
	var container := get_container()
	var vehicle := container as Vehicle
	if vehicle == null:
		return
	var variant := vehicle.get_variant()
	var collision := get_node_or_null(^"CollisionShape2D") as CollisionShape2D
	var highlight := vehicle.get_node_or_null(^"Sprite/LootHighlight") as Sprite2D
	if variant != null:
		if highlight != null:
			highlight.position = highlight.get_parent().to_local(vehicle.to_global(variant.highlight_position))
			highlight.region_rect = variant.highlight_region
		if collision != null and variant.search_size.x > 0.0 and variant.search_size.y > 0.0:
			var rectangle := collision.shape as RectangleShape2D
			if rectangle != null:
				rectangle.size = variant.search_size
	if variant != null and not variant.search_offset.is_zero_approx() and collision != null:
		# 变体偏移定位交互中心，场景预览的子节点偏移不能再次叠加。
		collision.position = Vector2.ZERO
	for point in loot_points():
		point.select_appearance(variant)
		if variant != null:
			global_position = point.to_global(variant.search_offset)
		else:
			global_position = point.global_position
		var service := point.get_service()
		if is_instance_valid(service) and (variant == null or variant.search_offset.is_zero_approx()):
			global_position = service.find_drop_position(global_position, self)
	_update_highlight()

func set_targeted_by_player(player: Node, targeted: bool) -> void:
	if targeted:
		if not _targeting_players.has(player):
			_targeting_players.append(player)
	else:
		_targeting_players.erase(player)
	_update_highlight()

func _update_highlight() -> void:
	var highlight := get_node_or_null(^"../Sprite/LootHighlight") as Sprite2D
	if highlight == null:
		return
	highlight.visible = can_interact() and not _targeting_players.is_empty()

func is_searched() -> bool:
	return _searched

func to_dict() -> Dictionary:
	return {"searched": _searched, "used": _used}

static func valid_record(data: Dictionary) -> bool:
	return data.get("searched") is bool and data.get("used") is bool

func from_dict(data: Dictionary) -> bool:
	if not valid_record(data):
		return false
	restore_searched(data.searched)
	_used = data.used
	return true

func restore_searched(value: bool) -> void:
	_searched = value
	_used = value
	var vehicle := get_container() as Vehicle
	if vehicle != null:
		if value:
			vehicle.open()
		else:
			vehicle.close()
	_update_highlight()

func reset_search() -> void:
	_searched = false
	_used = false
	for point in loot_points():
		point.reset_reveal()
	var vehicle := get_container() as Vehicle
	if vehicle != null:
		vehicle.close()
	_update_highlight()

func can_interact() -> bool:
	return super.can_interact() and not _searched

func loot_points() -> Array[LootPoint]:
	var result: Array[LootPoint] = []
	var container := get_container()
	if not is_instance_valid(container):
		return result
	for node in container.find_children("*", "", true, false):
		if node is LootPoint:
			result.append(node)
	return result

func _on_interact(_actor: Node) -> void:
	if _searched:
		return
	var points := loot_points()
	if points.is_empty():
		return
	var service := points[0].get_service()
	if not is_instance_valid(service) or not service.can_spawn_for(points[0]):
		return
	var container := get_container()
	var vehicle := container as Vehicle
	if vehicle:
		_select_vehicle_appearance()
		vehicle.open()
	var found_any := false
	for point in points:
		point.bind_search(self)
		if vehicle:
			point.select_appearance(vehicle.get_variant())
		found_any = point.respawn(service.rng_for(point)) != null or found_any
	_searched = true
	_update_highlight()
	search_finished.emit(found_any)
