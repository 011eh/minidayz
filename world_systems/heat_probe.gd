class_name HeatProbe
extends Area2D

signal environment_changed

func _init() -> void:
	collision_layer = PhysicsLayers.PLAYER_SENSOR
	collision_mask = PhysicsLayers.ENVIRONMENT
	monitorable = true

func _ready() -> void:
	area_entered.connect(_on_area_changed)
	area_exited.connect(_on_area_changed)

func sources() -> Array[HeatSource]:
	var result: Array[HeatSource] = []
	if not is_inside_tree():
		return result
	for area in get_overlapping_areas():
		if is_instance_valid(area) and area is HeatSource and area.is_available():
			result.append(area)
	return result

func heating_sources() -> Array[HeatSource]:
	var result: Array[HeatSource] = []
	var selected: Dictionary[int, HeatSource] = {}
	for source in sources():
		var kind := HeatSource.Kind.INDOOR if source.is_warm_zone else source.kind
		if kind == HeatSource.Kind.CUSTOM:
			result.append(source)
		elif not selected.has(kind) or source.selection_priority > selected[kind].selection_priority \
				or (source.selection_priority == selected[kind].selection_priority and _precedes(source, selected[kind])):
			selected[kind] = source
	for source in selected.values():
		result.append(source)
	return result

func _precedes(first: Node, second: Node) -> bool:
	var paths: Array[Array] = []
	for node: Node in [first, second]:
		var indices: Array[int] = []
		while node != null:
			indices.push_front(node.get_index())
			node = node.get_parent()
		paths.append(indices)
	for index in range(mini(paths[0].size(), paths[1].size())):
		if paths[0][index] != paths[1][index]:
			return paths[0][index] < paths[1][index]
	return paths[0].size() < paths[1].size()

func is_under_eave() -> bool:
	for source in sources():
		if source.is_eave:
			return true
	return false

func is_illuminated() -> bool:
	for source in sources():
		if source.provides_light:
			return true
	return false

func _on_area_changed(_area: Area2D) -> void:
	environment_changed.emit()
