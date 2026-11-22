class_name CameraShake
extends Camera2D

var _shake: Tween

func shake(strength := 3.0, steps := 4, step_seconds := 0.1) -> void:
	if not is_inside_tree():
		return
	if _shake != null and _shake.is_valid():
		_shake.kill()
	_shake = create_tween()
	for step in range(steps):
		_shake.tween_property(self, ^"offset", Vector2(randf_range(-strength, strength), randf_range(-strength, strength)), step_seconds)
	_shake.tween_property(self, ^"offset", Vector2.ZERO, 0.0)

func _exit_tree() -> void:
	if _shake != null and _shake.is_valid():
		_shake.kill()
	offset = Vector2.ZERO
