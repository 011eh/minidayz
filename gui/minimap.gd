class_name Minimap
extends Control

signal opened_changed(is_open: bool)

const UPDATE_INTERVAL := 0.1
const PAPER_SIZE := Vector2(202, 246)
const PAPER_HOTSPOT := Vector2(94, 125)
const TAB_OVERHANG := 64.0
const GUIDES := [
	["PLAYER STATS: BLOOD", "If blood drops to zero, you die. You can lose blood from being attacked in melee or from being hit by bullets. You'll also start losing blood if your heat/water/food drops to zero.", "You can stop bleeding with bandages or rags (some clothes can be torn into rags).", "Use blood bags and saline bags to restore blood."],
	["PLAYER STATS: HUNGER/THIRST", "Eat food and drink water to keep your hunger and thirst above zero.", "If your water, food and heat are all over 50%, you will start regenerating blood."],
	["PLAYER STATS: HEAT", "Hide inside buildings to warm up.", "Find warm clothing in a good condition to warm up.", "Start a campfire to warm up.", "Find a tent and deploy it to hide inside from the rain and to warm up a little."],
	["LOOTING", "Most of the loot can be found in buildings.", "Loot can also be found in car trunks.", "You can find edible berries on some bushes."],
	["RESOURCES", "You can chop down trees with an axe. Different types of trees provide different resources.\nAll other useful items can be found in the world."],
	["NIGHT", "Find a headlamp or night vision goggles to illuminate the night (requires batteries).", "Flares can illuminate a small area for a brief period after they’re thrown.", "The fireplace can also illuminate an area for a longer period during the night."],
	["WATER PUMPS", "Water pumps may contain water for drinking. You can drink from them, but keep in mind water is limited.", "You can also fill bottles and canteens from water pumps."],
	["REPAIRS", "Duct tape adds 15% condition to some gear.", "Select an item in your inventory to see the available repair actions."],
	["INVENTORY", "Select an item to open its action menu. Drag items between equipment, storage and the ground.", "Crafting actions appear when you carry the required materials."],
	["MAP", "The map shows the current island. Scroll to explore the whole map.", "Use a radio to scan for nearby wrecks. Scanning requires battery power."],
]
const TAB_NAMES := ["Tasks", "Guides", "Crafting", "Map"]

@export var icons: MinimapIconSet
var state: MinimapState
var player: Player
var _grid_size := WorldGrid.SIZE_IN_BLOCKS
var frames: PackedInt32Array
var markers: Dictionary[String, TextureRect] = {}
var is_open: bool:
	get: return _is_open
var _is_open := false
var _remaining := 0.0
var _bindings := SignalBindings.new()
var selected_tab := 3
var page_index := 0
var _recipe_book: RecipeBook
var tab_buttons: Array[Button] = []

@onready var layout: InterfaceLayout = $Layout
@onready var paper: Control = %Paper
@onready var map_scroll: ScrollContainer = %MapScroll
@onready var canvas: Control = %Map
@onready var marker_root: Control = %Markers
@onready var player_marker: TextureRect = %Player
@onready var page_title: Label = %PageTitle
@onready var page_text: Label = %PageText
@onready var page_number: Label = %PageNumber
@onready var previous_button: TextureButton = %Previous
@onready var next_button: TextureButton = %Next
@onready var close_button: TextureButton = %Close
@onready var radio_audio: AudioStreamPlayer = $RadioAudio

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_show_page()

func _ready() -> void:
	radio_audio.stream = AudioStreams.one_shot(radio_audio.stream)
	canvas.draw.connect(_draw_map)
	visibility_changed.connect(_sync_open_state)
	close_button.pressed.connect(close)
	layout.layout_changed.connect(_arrange_paper)
	previous_button.pressed.connect(_turn_page.bind(-1))
	next_button.pressed.connect(_turn_page.bind(1))
	map_scroll.get_h_scroll_bar().theme_type_variation = &"NotebookHScrollBar"
	map_scroll.get_v_scroll_bar().theme_type_variation = &"NotebookVScrollBar"
	for index in TAB_NAMES.size():
		var button := paper.get_node("Tabs/" + TAB_NAMES[index]) as Button
		tab_buttons.append(button)
		button.pressed.connect(select_tab.bind(index))
	_recipe_book = load("res://item/res/recipes.tres")
	_arrange_paper()
	_show_page()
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
		_grid_size = state.world.ground.grid.size_in_blocks
		for y in _grid_size:
			for x in _grid_size:
				var block := Vector2i(x, y)
				var template := state.world.ground.locations_root.get_node_or_null("Block_%d_%d" % [x, y]) as LocationTemplate
				frames.append(icons.frame_for(state.world.ground.grid.get_block(block), template.minimap_icon if template != null else &""))
	canvas.queue_redraw()

func _draw_map() -> void:
	if icons == null:
		return
	for index in frames.size():
		var point := Vector2(index % _grid_size, index / _grid_size) * MinimapIconSet.CELL_SIZE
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
		_center_map.call_deferred()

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

func _arrange_paper() -> void:
	var desired := (layout.content.size / 2.0 - PAPER_HOTSPOT).floor()
	paper.position = Vector2(clampf(desired.x, TAB_OVERHANG, maxf(TAB_OVERHANG, layout.content.size.x - PAPER_SIZE.x)),
		clampf(desired.y, 0.0, maxf(0.0, layout.content.size.y - PAPER_SIZE.y)))

func select_tab(index: int) -> void:
	if index < 0 or index >= TAB_NAMES.size():
		return
	selected_tab = index
	page_index = 0
	_show_page()
	if selected_tab == 3:
		_center_map.call_deferred()

func _page_count() -> int:
	if selected_tab == 1:
		return GUIDES.size()
	if selected_tab == 2 and _recipe_book != null:
		return _recipe_book.recipes.size()
	return 1

func _turn_page(direction: int) -> void:
	page_index = clampi(page_index + direction, 0, _page_count() - 1)
	_show_page()

func _show_page() -> void:
	for index in tab_buttons.size():
		tab_buttons[index].text = tr(TAB_NAMES[index])
		tab_buttons[index].button_pressed = index == selected_tab
	close_button.tooltip_text = tr("Close (M)")
	previous_button.tooltip_text = tr("Previous page")
	next_button.tooltip_text = tr("Next page")
	map_scroll.visible = selected_tab == 3
	page_text.visible = selected_tab != 3
	page_title.text = tr(TAB_NAMES[selected_tab])
	page_text.text = ""
	if selected_tab == 1:
		var entry: Array = GUIDES[page_index]
		page_title.text = tr(entry[0])
		var paragraphs := PackedStringArray()
		for index in range(1, entry.size()):
			paragraphs.append(tr(entry[index]))
		page_text.text = "\n\n".join(paragraphs)
	elif selected_tab == 2 and _recipe_book != null:
		var recipe: Recipe = _recipe_book.recipes[page_index]
		page_title.text = tr(recipe.result.item_name)
		var ingredients := PackedStringArray()
		for component in recipe.components:
			var quantity := tr("Selected stack") if component.quantity_rule == RecipeIngredient.QuantityRule.SELECTED_STACK else str(component.quantity)
			var line := tr("%s × %s") % [tr(component.item.item_name), quantity]
			if not component.consumed:
				line += " " + tr("(tool)")
			if component.requires_equipped:
				line += " " + tr("(equipped)")
			ingredients.append(line)
		var output := tr("Selected stack") if recipe.result_quantity_rule != Recipe.ResultQuantity.FIXED else str(recipe.result_quantity)
		page_text.text = tr("Materials") + "\n" + "\n".join(ingredients)
		page_text.text += "\n\n" + tr("Result") + "\n" + tr("%s × %s") % [tr(recipe.result.item_name), output]
		page_text.text += "\n\n" + tr("Craft time: %s seconds") % str(recipe.craft_seconds)
		page_text.text += "\n\n" + tr("Craft from an item's action menu in your inventory.")
	var count := _page_count()
	previous_button.visible = page_index > 0
	next_button.visible = page_index + 1 < count
	page_number.visible = selected_tab in [1, 2]
	page_number.text = tr("%d / %d") % [page_index + 1, count]

func _center_map() -> void:
	if player_marker.visible:
		map_scroll.scroll_horizontal = roundi(player_marker.position.x - map_scroll.size.x / 2.0)
		map_scroll.scroll_vertical = roundi(player_marker.position.y - map_scroll.size.y / 2.0)
