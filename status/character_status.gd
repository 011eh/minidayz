extends Node

class_name CharacterStatus


signal died


@export
var speed: int
@export
var max_health := 100
var health: float: get = get_health, set = set_health

func get_health() -> float:
	return health

func set_health(value: float) -> void:
	var was_alive := health > 0
	health = clamp(value, 0, max_health)
	if was_alive and health == 0:
		died.emit()

func _ready():
	health = max_health
