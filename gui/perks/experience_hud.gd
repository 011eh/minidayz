class_name ExperienceHUD
extends HBoxContainer

signal toggle_requested

var player: Player
var _bindings := SignalBindings.new()
@onready var experience_label: Label = $Experience
@onready var perks_button: Button = $Perks
@onready var notification_audio: AudioStreamPlayer = $NotificationAudio

func _ready() -> void:
	perks_button.pressed.connect(func(): toggle_requested.emit())
	notification_audio.stream = AudioStreams.one_shot(notification_audio.stream)
	setup(player)

func _enter_tree() -> void:
	if is_node_ready():
		_connect_player()
		refresh()

func _exit_tree() -> void:
	_bindings.clear()

func setup(value: Player) -> void:
	_bindings.clear()
	player = value if is_instance_valid(value) and not value.is_queued_for_deletion() else null
	if is_node_ready():
		_connect_player()
		refresh()

func _connect_player() -> void:
	if not is_instance_valid(player):
		return
	_bindings.bind(player.progression.experience_changed, _on_experience_changed)
	_bindings.bind(player.progression.perk_learned, _on_perk_learned)
	_bindings.bind(player.progression.perks_reset, refresh)
	_bindings.bind(player.progression.notification_requested, _notify)
	_bindings.bind(player.control_permission_changed, refresh)
	_bindings.bind(player.died, refresh)
	_bindings.bind(player.tree_exiting, _on_player_exiting)

func refresh() -> void:
	if not is_node_ready():
		return
	var valid := is_instance_valid(player) and player.is_inside_tree() and not player.is_queued_for_deletion()
	experience_label.text = "XP %d" % (player.progression.display_experience() if valid else 0)
	perks_button.disabled = not valid or not player.input_enabled or player.status.health <= 0.0
	var affordable := false
	if valid and player.progression.catalog != null:
		for perk in player.progression.catalog.entries:
			if player.progression.can_buy(perk.id):
				affordable = true
				break
	perks_button.text = "Perks + [P]" if affordable else "Perks [P]"

func _notify() -> void:
	if is_inside_tree():
		notification_audio.play()

func _on_experience_changed(_value: int) -> void:
	refresh()

func _on_perk_learned(_id: StringName) -> void:
	refresh()

func _on_player_exiting() -> void:
	setup(null)
