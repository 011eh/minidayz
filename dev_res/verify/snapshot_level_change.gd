extends SceneTree

const SLOT := 17016
const OUTPUT_DIR := "res://dev_res/verify/out/level_change"
const WOOD_PILES_PROJECT_ITEM_ID := 15
var _prepared_spawns := {}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var options := OS.get_cmdline_user_args()
	var reject_departure := "--reject-departure" in options
	var output_dir := OUTPUT_DIR
	var output_option := options.find("--out")
	if output_option >= 0 and output_option + 1 < options.size():
		output_dir = options[output_option + 1]
	DirAccess.make_dir_recursive_absolute(output_dir)
	var save: Node = root.get_node("SaveSystem")
	var observe_world := func(node: Node):
		if node.get_script() != null and node.get_script().resource_path == "res://world.gd":
			node.world_prepared.connect(func(): _prepared_spawns[node.get_instance_id()] = node.player.global_position)
	node_added.connect(observe_world)
	save.delete_slot(SLOT)
	var config := {"difficulty": 1, "game_mode": 0,
		"map_seed": "24680", "level": 0, "density": 0, "character_id": 1}
	var started: Error = await save.start_new_run(config, SLOT)
	if started != OK:
		print("LEVEL_CHANGE_CAPTURES=0 FAILED=1")
		quit(1)
		return
	var world: Node = save._world
	var actor: Node = world.player
	var boat: Node = world.island_boat
	var departure_world_id := world.get_instance_id()
	var departure_level: int = world.ground.level
	actor.global_position = boat.global_position
	await _frames(12)
	if world.level_change_controller.dialog.visible:
		world.level_change_controller._cancel()
	var wood = ItemCreator.create_item_from_id(WOOD_PILES_PROJECT_ITEM_ID)
	wood.number = 1
	actor.inventory.store_item(wood)
	actor.global_position = boat.global_position
	await _frames(6)
	var repaired_dialog_opened: bool = await world.level_change_controller.request(boat, actor)
	if world.level_change_controller.dialog.visible:
		repaired_dialog_opened = true
	print("SNAPSHOT_REPAIR opened=", repaired_dialog_opened, " repaired=", boat.repaired)
	if repaired_dialog_opened:
		world.level_change_controller._confirm(null)
	await _frames(2)
	actor.global_position = boat.global_position + Vector2(-500.0, 0.0)
	await _frames(3)
	world.minimap.toggle()
	await _frames(3)
	var marker: TextureRect = world.minimap.markers.get("island_boat")
	var map_saved: bool = world.minimap.visible and marker != null and marker.size == Vector2(13, 8) \
		and _capture(output_dir.path_join("east_map.png"))
	print("SNAPSHOT_BOAT_MARKER size=", marker.size if marker != null else Vector2.ZERO, " saved=", map_saved)
	world.minimap.close()
	actor.global_position = boat.global_position
	await _frames(6)
	var opened: bool = await world.level_change_controller.request(boat, actor)
	if not opened and world.level_change_controller.dialog.visible:
		opened = true
	print("SNAPSHOT_DEPART opened=", opened, " repaired=", boat.repaired, " overlap=", boat.contact.overlaps_area(actor.status.heat_probe), " paused=", paused, " input=", actor.input_enabled, " process=", actor.can_process())
	await _frames(2)
	var dialog_image := root.get_texture().get_image()
	var dialog_saved := opened and dialog_image.save_png(output_dir.path_join("departure_dialog.png")) == OK
	if reject_departure:
		save._quitting = true
	world.level_change_controller._confirm(null)
	var entry_saved := false
	var loading_saved := false
	if save._busy:
		await create_timer(0.2).timeout
		entry_saved = save._transition != null and _capture(output_dir.path_join("loading_entry.png"))
		await create_timer(1.0).timeout
		loading_saved = save._transition != null and _capture(output_dir.path_join("loading.png"))
	if reject_departure:
		save._quitting = false
	while save._busy:
		await process_frame
	var next_world: Node = save._world
	var arrived: bool = is_instance_valid(next_world) and next_world.get_instance_id() != departure_world_id \
		and next_world.ground.level == departure_level + 1 and next_world.is_world_ready \
		and is_instance_valid(next_world.arrival_boat) and save._transition == null
	if arrived:
		var expected_spawn: Vector2 = _prepared_spawns[next_world.get_instance_id()]
		arrived = next_world.player.global_position.is_equal_approx(expected_spawn) \
			and next_world.arrival_boat.global_position.is_equal_approx(expected_spawn + Vector2(-145.0, 0.0))
	print("SNAPSHOT_ARRIVAL accepted=", arrived, " level=", next_world.ground.level, " expected_level=", departure_level + 1)
	await _frames(5)
	var arrival_image := root.get_texture().get_image()
	var arrival_saved: bool = arrived and arrival_image.save_png(output_dir.path_join("arrival_boat.png")) == OK
	await save.return_to_menu(false)
	save.delete_slot(SLOT)
	node_added.disconnect(observe_world)
	var failures := 0
	if not dialog_saved:
		failures += 1
	if not arrival_saved:
		failures += 1
	if not entry_saved or not loading_saved:
		failures += 1
	if not map_saved:
		failures += 1
	print("LEVEL_CHANGE_CAPTURES=5 FAILED=%d" % failures)
	quit(1 if failures > 0 else 0)

func _capture(path: String) -> bool:
	RenderingServer.force_draw()
	return root.get_texture().get_image().save_png(path) == OK

func _frames(count: int) -> void:
	for _index in count:
		await physics_frame
		await process_frame
