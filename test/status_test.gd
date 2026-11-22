extends Node

@onready var status: PlayerStatus = $Status

func _ready() -> void:
	status.hunger = 0
	status.thirst = 0
	$CanvasLayer/StatusUI.setup(status)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_pressed():
		status.start_vitamins(2)
