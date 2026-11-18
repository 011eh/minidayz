class_name Minimap
extends Control

signal opened_changed(is_open: bool)

const UPDATE_INTERVAL := 0.1

@export var icons: MinimapIconSet
var state: MinimapState
var player: Player
var frames: PackedInt32Array
var markers: Dictionary[String, TextureRect] = {}
var is_open: bool:
	get: return _is_open
var _is_open := false
var _remaining := 0.0
var _bindings := SignalBindings.new()

@onready var canvas: Control = $Window/Map
@onready var marker_root: Control = $Window/Map/Markers
@onready var player_marker: TextureRect = $Window/Map/Player
@onready var radio_audio: AudioStreamPlayer = $RadioAudio

func _ready() -> void:
	radio_audio.stream = AudioStreams.one_shot(radio_audio.stream)
	canvas.draw.connect(_draw_map)
	visibility_changed.connect(_sync_open_state)
	$Window/Close.pressed.connect(close)
	_setup_connections()
	refresh_grid()
	_sync_open_state()

func _enter_tree() -> void:
	if is_node_ready():
		_setup_connections()
		call_deferred("_sync_open_state")

func _exit_tree() -> void:
	_release_open_state()
	_bindings.clear()

func setup(value: MinimapState, actor: Player) -> void:
	_release_open_state()
	_bindings.clear()
	state = value if WorldActionContext.is_retained(value) else null
	player = actor if WorldActionContext.is_retained(actor) else null
	if player == null:
		hide()
	if is_node_ready():
		_setup_connections()
		refresh_grid()
		refresh_markers()
		_sync_open_state()

func _setup_connections() -> void:
	if WorldActionContext.is_live(state):
		_bindings.bind(state.markers_changed, refresh_markers)
		_bindings.bind(state.scan_finished, _on_scan_finished)
		_bindings.bind(state.world.world_state.environment_changed, refresh_markers)
		_bindings.bind(state.world.airdrop_system.crates_changed, refresh_markers)
	if WorldActionContext.is_live(player):
		_bindings.bind(player.died, close)
		_bindings.bind(player.tree_exiting, _on_player_exiting)

func refresh_grid() -> void:
	frames.clear()
	if not is_node_ready():
		return
	if WorldActionContext.is_live(state) and icons != null and icons.is_valid():
		for y in WorldGrid.SIZE_IN_BLOCKS:
			for x in WorldGrid.SIZE_IN_BLOCKS:
				var block := Vector2i(x, y)
				var template := state.world.ground.locations_root.get_node_or_null("Block_%d_%d" % [x, y]) as LocationTemplate
				frames.append(icons.frame_for(state.world.ground.grid.get_block(block), template.minimap_icon if template != null else &""))
	canvas.queue_redraw()

func _draw_map() -> void:
	if icons == null:
		return
	for index in frames.size():
		var point := Vector2(index % WorldGrid.SIZE_IN_BLOCKS, index / WorldGrid.SIZE_IN_BLOCKS) * MinimapIconSet.CELL_SIZE
		canvas.draw_texture_rect_region(icons.atlas, Rect2(point, Vector2.ONE * MinimapIconSet.CELL_SIZE), icons.region(frames[index]))

func refresh_markers() -> void:
	if not is_node_ready():
		return
	var desired: Dictionary[String, bool] = {}
	if WorldActionContext.is_live(state) and icons != null:
		for entry in state.marker_snapshot():
			desired[entry.id] = true
			var marker: TextureRect = markers.get(entry.id)
			if marker == null:
				marker = TextureRect.new()
				marker.name = entry.id.validate_node_name()
				marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
				marker_root.add_child(marker)
				markers[entry.id] = marker
			marker.texture = icons.marker_textures[entry.kind]
			marker.position = entry.position - icons.marker_hotspots[entry.kind]
			marker.size = marker.texture.get_size()
	for id in markers.keys():
		if not desired.has(id):
			marker_root.remove_child(markers[id])
			markers[id].queue_free()
			markers.erase(id)
	player_marker.visible = WorldActionContext.is_live(player) and WorldActionContext.is_live(state) \
		and not state.world.world_state.in_bunker and player.status.health > 0.0
	if player_marker.visible:
		player_marker.texture = icons.marker_textures[&"PLAYER"]
		player_marker.position = state.map_position(player.global_position) - icons.marker_hotspots[&"PLAYER"]

func toggle() -> void:
	if visible:
		close()
	elif _can_open():
		refresh_grid()
		refresh_markers()
		show()

func close() -> void:
	hide()

func _can_open() -> bool:
	return WorldActionContext.is_live(state) and WorldActionContext.is_live(player) \
		and state.world.player == player and player.input_enabled and player.status.health > 0.0 \
		and player.locks.allows(ControlLocks.ITEMS)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_map") and (is_open or _can_open()):
		toggle()
		get_viewport().set_input_as_handled()
	elif is_open and event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not is_open:
		return
	_remaining -= delta
	if _remaining <= 0.0:
		_remaining = UPDATE_INTERVAL
		refresh_markers()

func _sync_open_state() -> void:
	var value := is_visible_in_tree() and WorldActionContext.is_live(player) and player.status.health > 0.0
	if _is_open != value:
		_is_open = value
		opened_changed.emit(value)

func _release_open_state() -> void:
	if _is_open:
		_is_open = false
		opened_changed.emit(false)

func _on_player_exiting() -> void:
	close()
	setup(state, null)

func _on_scan_finished(actor: Player, _count: int) -> void:
	if actor == player:
		radio_audio.play()
