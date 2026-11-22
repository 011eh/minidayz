class_name StatusPanel
extends TextureRect
var alert_icon: TextureRect


func _ready() -> void:
	if has_node('AlertIcon'):
		alert_icon = $AlertIcon
		alert_icon.visible = false

func set_value(value: float) -> void:
	%Bar.value = value
	if is_instance_valid(alert_icon):
		alert_icon.visible = is_zero_approx(value)
