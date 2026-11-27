class_name HUDNavigation
extends Control

signal inventory_requested
signal notebook_requested
signal pause_requested

var player: Player
var _bindings := SignalBindings.new()

@onready var inventory_button: TextureButton = %Inventory
@onready var notebook_button: TextureButton = %Notebook
@onready var pause_button: TextureButton = %Pause

func _ready() -> void:
	inventory_button.pressed.connect(func(): inventory_requested.emit())
	notebook_button.pressed.connect(func(): notebook_requested.emit())
	pause_button.pressed.connect(func(): pause_requested.emit())
	setup(player)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		refresh()

func setup(value: Player) -> void:
	_bindings.clear()
	player = value if WorldActionContext.is_live(value) else null
	if is_node_ready():
		_connect_player()
		refresh()

func _enter_tree() -> void:
	if is_node_ready():
		_connect_player()
		refresh()

func _exit_tree() -> void:
	_bindings.clear()

func _connect_player() -> void:
	if not WorldActionContext.is_live(player):
		return
	_bindings.bind(player.control_permission_changed, refresh)
	_bindings.bind(player.died, refresh)
	_bindings.bind(player.tree_exiting, _on_player_exiting)

func refresh() -> void:
	if not is_node_ready():
		return
	var valid := WorldActionContext.is_live(player) and player.is_inside_tree()
	var enabled := valid and player.input_enabled and player.status.health > 0.0
	for button in [inventory_button, notebook_button, pause_button]:
		button.disabled = not enabled
	inventory_button.tooltip_text = tr("Inventory [Tab]")
	notebook_button.tooltip_text = tr("Notebook [M]")
	pause_button.tooltip_text = tr("Pause [Esc]")
	visible = valid

func _on_player_exiting() -> void:
	setup(null)
