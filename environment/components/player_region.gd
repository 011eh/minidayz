class_name PlayerRegion
extends Area2D

signal presence_changed

var _sensor_shapes: Dictionary[HeatProbe, Dictionary] = {}

func _init() -> void:
	collision_layer = 0
	collision_mask = PhysicsLayers.PLAYER_SENSOR
	monitorable = false

func _ready() -> void:
	area_shape_entered.connect(_shape_entered)
	area_shape_exited.connect(_shape_exited)

func _exit_tree() -> void:
	for sensor in _sensor_shapes.keys():
		_remove_sensor(sensor)

func has_players() -> bool:
	return not _sensor_shapes.is_empty()

func occupied_shapes() -> Array[CollisionShape2D]:
	var shapes: Array[CollisionShape2D] = []
	for pairs in _sensor_shapes.values():
		for shape in pairs.values():
			if is_instance_valid(shape) and not shapes.has(shape):
				shapes.append(shape)
	return shapes

func _shape_entered(_rid: RID, area: Area2D, sensor_index: int, local_index: int) -> void:
	var sensor := area as HeatProbe
	if sensor == null:
		return
	var player := sensor.get_parent()
	if player == null or not player.is_in_group(&"player"):
		return
	var player_world := _world_of(player)
	if player_world == null or player_world != _world_of(self):
		return
	var shape := shape_owner_get_owner(shape_find_owner(local_index)) as CollisionShape2D
	if shape == null:
		return
	if not _sensor_shapes.has(sensor):
		_sensor_shapes[sensor] = {}
		sensor.tree_exiting.connect(_remove_sensor.bind(sensor), CONNECT_ONE_SHOT)
	_sensor_shapes[sensor][Vector2i(sensor_index, local_index)] = shape
	presence_changed.emit()

func _shape_exited(_rid: RID, area: Area2D, sensor_index: int, local_index: int) -> void:
	if not _sensor_shapes.has(area):
		return
	var sensor := area as HeatProbe
	if sensor == null:
		return
	var pairs: Dictionary = _sensor_shapes[sensor]
	if not pairs.erase(Vector2i(sensor_index, local_index)):
		return
	if pairs.is_empty():
		_remove_sensor(sensor)
	else:
		presence_changed.emit()

func _remove_sensor(sensor: HeatProbe) -> void:
	if not _sensor_shapes.erase(sensor):
		return
	var callback := _remove_sensor.bind(sensor)
	if is_instance_valid(sensor) and sensor.tree_exiting.is_connected(callback):
		sensor.tree_exiting.disconnect(callback)
	presence_changed.emit()

static func _world_of(node: Node) -> Node:
	while node != null and not node.is_in_group(&"game_world"):
		node = node.get_parent()
	return node
