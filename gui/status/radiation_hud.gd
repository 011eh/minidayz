class_name RadiationHUD
extends HBoxContainer

var actor: Player
var _label := Label.new()
var _bar := ProgressBar.new()
var _bindings := SignalBindings.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override(&"font_size", 12)
	_label.add_theme_color_override(&"font_color", Color(0.8, 0.9, 0.35))
	add_child(_label)
	_bar.custom_minimum_size = Vector2(72, 12)
	_bar.show_percentage = false
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar)
	visible = false

func setup(value: Player) -> void:
	_bindings.clear()
	actor = value if WorldActionContext.is_live(value) else null
	if actor != null:
		_bindings.bind(actor.status.status_changed, refresh)
		_bindings.bind(actor.status.radiation_sampled, _on_sample)
	refresh()

func _on_sample(_intensity: float) -> void:
	refresh()

func refresh() -> void:
	visible = WorldActionContext.is_live(actor) and actor.status.radiation_query.is_valid()
	if not visible:
		_label.text = ""
		_bar.value = 0.0
		return
	var intensity := maxf(0.0, float(actor.status.radiation_query.call()))
	_label.text = "☢ %.1f%s" % [actor.status.radiation, "  +%d" % roundi(intensity) if intensity > 0.0 else ""]
	_bar.value = actor.status.radiation
