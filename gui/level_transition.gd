class_name LevelTransition
extends Control

const ENTRY_SECONDS := 0.8
const PRESENTATION_SECONDS := 3.0

@onready var message: Label = %Message
@onready var sky: TextureRect = $Sky
@onready var logo: TextureRect = $Logo
var _sky_destination := 0.0
var _logo_destination := 0.0
var _source_message := ""

func _ready() -> void:
	_sky_destination = sky.position.y
	_logo_destination = logo.position.y
	sky.position.y = -sky.size.y
	logo.position.y = -logo.size.y

func play_entry() -> void:
	var animation := create_tween().set_parallel()
	animation.tween_property(sky, "position:y", _sky_destination, ENTRY_SECONDS)
	animation.tween_property(logo, "position:y", _logo_destination, ENTRY_SECONDS)
	animation.chain().tween_interval(PRESENTATION_SECONDS - ENTRY_SECONDS)
	await animation.finished

func set_message(value: String) -> void:
	_source_message = value
	message.text = tr(value)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		message.text = tr(_source_message)
