class_name ExperienceHUD
extends Control

signal toggle_requested

const PORTRAITS: SpriteFrames = preload("res://gui/perks/portrait_frames.tres")

var player: Player
var _bindings := SignalBindings.new()
@onready var experience_label: Label = %Experience
@onready var perks_button: TextureButton = %Perks
@onready var notification_icon: TextureRect = %Notification
@onready var portrait_layers: Array[TextureRect] = [%Outerwear, %Vest, %Backpack, %Helmet]
@onready var notification_audio: AudioStreamPlayer = $NotificationAudio

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		refresh()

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
	_bindings.bind(player.inventory.equipment_changed, _on_equipment_changed)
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
	experience_label.text = tr("XP %d") % (player.progression.display_experience() if valid else 0)
	perks_button.disabled = not valid or not player.input_enabled or player.status.health <= 0.0
	var affordable := false
	if valid and player.progression.catalog != null:
		for perk in player.progression.catalog.entries:
			if player.progression.can_buy(perk.id):
				affordable = true
				break
	notification_icon.visible = affordable
	perks_button.tooltip_text = tr("Perks [P]")
	visible = valid
	if valid:
		var character_name: StringName = CharacterProfile.PROFILE_NAMES[player.character_id - CharacterProfile.WHITE_ID]
		perks_button.texture_normal = PORTRAITS.get_frame_texture(character_name, 0)
		_refresh_equipment()

func _on_equipment_changed(_type: int, _item: Item) -> void:
	_refresh_equipment()

func _refresh_equipment() -> void:
	var slots := [PlayerInventory.EquipmentType.CLOTHES, PlayerInventory.EquipmentType.VEST,
		PlayerInventory.EquipmentType.BACKPACK, PlayerInventory.EquipmentType.HELMET]
	for index in range(slots.size()):
		var item: Item = player.inventory.equipment_slots[slots[index]]
		var portrait_name := StringName(item.resource.resource_path.get_file().get_basename()) if is_instance_valid(item) else &""
		portrait_layers[index].texture = PORTRAITS.get_frame_texture(portrait_name, 0) if PORTRAITS.has_animation(portrait_name) else null

func _notify() -> void:
	if is_inside_tree():
		notification_audio.play()

func _on_experience_changed(_value: int) -> void:
	refresh()

func _on_perk_learned(_id: StringName) -> void:
	refresh()

func _on_player_exiting() -> void:
	setup(null)
