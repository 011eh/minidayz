class_name RadiationHUD
extends StatusPanel

var actor: Player
var _bindings := SignalBindings.new()

@onready var _label: Label = %RadiationReading
@onready var _bar: TextureProgressBar = %Bar

func _enter_tree() -> void:
	_restore_binding.call_deferred()

func _ready() -> void:
	super._ready()
	refresh()

func _exit_tree() -> void:
	_bindings.clear()

func _restore_binding() -> void:
	if is_inside_tree():
		setup(actor)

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
	_label.text = "+%d" % roundi(intensity) if intensity > 0.0 else ""
	_bar.value = actor.status.radiation
