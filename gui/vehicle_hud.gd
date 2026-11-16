class_name VehicleHUD
extends Control

const LOW_FUEL_FRACTION := 15.0 / 70.0

var player: Player
var vehicle: DrivableVehicle
var _player_bindings := SignalBindings.new()
var _vehicle_bindings := SignalBindings.new()
@onready var fuel_bar := $Panel/FuelBar as ProgressBar
@onready var health_bar := $Panel/HealthBar as ProgressBar
@onready var fuel_label := $Panel/Fuel as Label
@onready var health_label := $Panel/Health as Label
@onready var title_label := $Panel/Title as Label
@onready var warnings := $Panel/Warnings as Label

func _ready() -> void:
	setup(player)

func _enter_tree() -> void:
	if is_node_ready():
		_connect_player()
		_on_vehicle_changed(player.vehicle if WorldActionContext.is_live(player) else null)

func _exit_tree() -> void:
	_player_bindings.clear()
	_vehicle_bindings.clear()

func setup(value: Player) -> void:
	_player_bindings.clear()
	player = value if WorldActionContext.belongs_to(self, value) else null
	if is_node_ready():
		_connect_player()
		_on_vehicle_changed(player.vehicle if player != null else null)

func _connect_player() -> void:
	if not WorldActionContext.is_live(player):
		return
	_player_bindings.bind(player.vehicle_changed, _on_vehicle_changed)
	_player_bindings.bind(player.tree_exiting, _on_player_exiting)
	_player_bindings.bind(player.died, _on_player_died)

func _on_vehicle_changed(value: Node) -> void:
	_vehicle_bindings.clear()
	vehicle = value as DrivableVehicle if WorldActionContext.belongs_to(self, value) else null
	if vehicle != null:
		_vehicle_bindings.bind(vehicle.health_changed, _on_value_changed)
		_vehicle_bindings.bind(vehicle.fuel_changed, _on_value_changed)
		_vehicle_bindings.bind(vehicle.wrecked_changed, _on_wrecked_changed)
		_vehicle_bindings.bind(vehicle.driver_changed, _on_driver_changed)
		_vehicle_bindings.bind(vehicle.tree_exiting, _on_vehicle_exiting)
	refresh()

func refresh() -> void:
	if not is_node_ready():
		return
	var active := WorldActionContext.belongs_to(self, player) and WorldActionContext.belongs_to(self, vehicle) \
		and player.vehicle == vehicle and vehicle.driver == player and not vehicle.is_destroyed()
	visible = active
	if not active:
		fuel_bar.value = 0.0
		health_bar.value = 0.0
		title_label.text = ""
		fuel_label.text = ""
		health_label.text = ""
		warnings.text = ""
		return
	title_label.text = tr(String(vehicle.resource.display_name))
	fuel_bar.max_value = vehicle.resource.max_fuel
	fuel_bar.value = vehicle.fuel
	health_bar.max_value = vehicle.resource.max_health
	health_bar.value = vehicle.health
	fuel_label.text = "%s %.1f / %.0f" % [tr("Fuel"), vehicle.fuel, vehicle.resource.max_fuel]
	health_label.text = "%s %.0f / %.0f" % [tr("Condition"), vehicle.health, vehicle.resource.max_health]
	var messages: Array[String] = []
	if vehicle.fuel <= 0.0:
		messages.append(tr("No fuel"))
	elif vehicle.fuel / vehicle.resource.max_fuel < LOW_FUEL_FRACTION:
		messages.append(tr("Low fuel"))
	if vehicle.wrecked:
		messages.append(tr("Disabled"))
	warnings.text = " · ".join(messages)

func _on_value_changed(_value: float) -> void:
	refresh()

func _on_wrecked_changed(_value: bool) -> void:
	refresh()

func _on_driver_changed(_value: Player) -> void:
	refresh()

func _on_vehicle_exiting() -> void:
	_on_vehicle_changed(null)

func _on_player_exiting() -> void:
	setup(null)

func _on_player_died() -> void:
	_on_vehicle_changed(null)
