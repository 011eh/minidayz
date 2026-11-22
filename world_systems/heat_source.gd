class_name HeatSource
extends Area2D

enum Kind { CUSTOM, CAMPFIRE, INDOOR, VEHICLE, BUNKER }
@export var kind := Kind.CUSTOM
@export var selection_priority := 0
@export var heat_value := 4.0
@export var active := true
@export var is_eave := false
@export var is_warm_zone := false
@export var provides_light := false

func _init() -> void:
	collision_layer = PhysicsLayers.ENVIRONMENT
	collision_mask = 0
	monitoring = false

func _enter_tree() -> void:
	add_to_group(&"heat_source")

func is_available() -> bool:
	return active and is_inside_tree() and not is_queued_for_deletion() and is_finite(heat_value)
