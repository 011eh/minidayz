class_name ItemUseAudio
extends AudioStreamPlayer2D

@export var status: PlayerStatus

func _ready() -> void:
	status.item_use_started.connect(_on_started)
	status.died.connect(stop)
	status.tree_exiting.connect(stop)

func _on_started(type: NumberItemResource, kind: PlayerStatus.ItemUseKind) -> void:
	if kind == PlayerStatus.ItemUseKind.CONSUME and type.consumable != null and type.consumable.use_sound != null:
		stream = AudioStreams.one_shot(type.consumable.use_sound)
		volume_db = type.consumable.use_sound_db
		play()

func _exit_tree() -> void:
	stop()
