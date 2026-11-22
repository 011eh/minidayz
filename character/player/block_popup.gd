extends Sprite2D

func _ready() -> void:
	var rise := create_tween()
	rise.tween_property(self, ^"position:y", position.y - 20.0, 0.6)
	rise.parallel().tween_property(self, ^"modulate:a", 0.0, 0.6)
	rise.tween_callback(queue_free)
