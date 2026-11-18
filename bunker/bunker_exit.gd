class_name BunkerExit
extends InteractionArea

signal exit_requested(actor: Player)
var _contacts: Dictionary[int, bool] = {}

func _ready() -> void:
	monitoring = true
	collision_mask = PhysicsLayers.PLAYER_SENSOR
	area_entered.connect(_on_sensor_entered)
	area_exited.connect(_on_sensor_exited)

func _on_sensor_entered(sensor: Area2D) -> void:
	if sensor is HeatProbe:
		var contact_id := sensor.get_instance_id()
		if not _contacts.has(contact_id):
			_contacts[contact_id] = true
			call_deferred("_request_contact", contact_id)

func _on_sensor_exited(sensor: Area2D) -> void:
	call_deferred("_release_contact", sensor.get_instance_id())

func _release_contact(contact_id: int) -> void:
	var sensor := instance_from_id(contact_id) as Area2D
	if not is_instance_valid(sensor) or (can_process() and WorldActionContext.is_live(sensor) \
			and not BunkerContact.overlaps_current_shapes(self, sensor)):
		_contacts.erase(contact_id)

func _request_contact(contact_id: int) -> void:
	var sensor := instance_from_id(contact_id) as Area2D
	if WorldActionContext.is_live(sensor) and overlaps_area(sensor):
		interact(sensor.get_parent())

func _on_interact(actor: Node) -> void:
	if not actor is Player or not WorldActionContext.belongs_to(self, actor) or not can_process() or not actor.can_process() \
			or actor.status.health <= 0.0 or not actor.detection_area.reach_area.overlaps_area(self):
		return
	exit_requested.emit(actor)
