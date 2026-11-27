extends SceneTree

const BUILDINGS := [
	"church.tscn", "city_house_1.tscn", "city_house_2.tscn", "city_house_3.tscn", "city_house_4.tscn",
	"fire_station.tscn", "garage_blue.tscn", "garage_brown.tscn", "hostel.tscn", "military_barrack_2.tscn",
	"military_shtab.tscn",
	"piano_house.tscn", "police_station.tscn", "red_brick.tscn", "village_brown.tscn", "village_green.tscn",
	"village_red.tscn", "village_red_2.tscn", "village_yard.tscn", "village_yellow.tscn"
]
const PLAYER_PATH := "res://character/player/player.tscn"
const TOWER_SCENE := preload("res://environment/objects/easter_egg/ee_radiotower.tscn")
const TOWER_TOP_SCENE := preload("res://environment/objects/easter_egg/ee_radiotower_part2.tscn")
const OUTPUT_DIR := "res://dev_res/verify/out/draw_order"
const CANVAS_SIZE := Vector2i(800, 600)
const VISUAL_COLOR := Color(0, 1, 1, 1)
const ACTOR_COLOR := Color(1, 0, 1, 1)
const PROBE_POINT := Vector2(400, 300)

var _errors := 0
var _checks := 0
var _render_checks := 0
var _rendering := false
var _capture := false
var _args := PackedStringArray()

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_args = OS.get_cmdline_user_args()
	_capture = _args.has("--capture")
	_rendering = DisplayServer.get_name() != "headless"
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = CANVAS_SIZE
	if _capture:
		_check(_rendering, "screenshots require a windowed renderer")
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	if _args.has("--front-walls-only"):
		for file in BUILDINGS:
			await _check_front_walls(file)
		print("DRAW_ORDER checks=%d render_checks=%d errors=%d display=%s" % [
			_checks, _render_checks, _errors, DisplayServer.get_name()])
		quit(1 if _errors > 0 else 0)
		return
	if _args.has("--tower-only"):
		await _check_tower()
		print("DRAW_ORDER checks=%d render_checks=%d errors=%d display=%s" % [
			_checks, _render_checks, _errors, DisplayServer.get_name()])
		quit(1 if _errors > 0 else 0)
		return
	if _args.has("--side-wall-only"):
		await _check_side_wall_fixture(_capture)
		print("DRAW_ORDER checks=%d render_checks=%d errors=%d display=%s" % [
			_checks, _render_checks, _errors, DisplayServer.get_name()])
		quit(1 if _errors > 0 else 0)
		return
	if _args.has("--high-sprite-only"):
		await _check_high_sprite_sorting()
		print("DRAW_ORDER checks=%d render_checks=%d errors=%d display=%s" % [
			_checks, _render_checks, _errors, DisplayServer.get_name()])
		quit(1 if _errors > 0 else 0)
		return
	await _check_floor_items()
	if _args.has("--floor-items-only"):
		print("DRAW_ORDER checks=%d render_checks=%d errors=%d display=%s" % [
			_checks, _render_checks, _errors, DisplayServer.get_name()])
		quit(1 if _errors > 0 else 0)
		return
	await _check_side_wall_fixture(_capture)
	for file in BUILDINGS:
		await _check_front_walls(file)
		await _check_building(file)
	await _check_tower()
	if _capture and _rendering:
		await _capture_samples()
	print("DRAW_ORDER checks=%d render_checks=%d errors=%d display=%s" % [
		_checks, _render_checks, _errors, DisplayServer.get_name()])
	quit(1 if _errors > 0 else 0)

func _host() -> Node2D:
	var host := Node2D.new()
	host.y_sort_enabled = true
	root.add_child(host)
	return host

func _player(host: Node2D) -> Node2D:
	var player := load(PLAYER_PATH).instantiate() as Node2D
	player.process_mode = Node.PROCESS_MODE_DISABLED
	(player.get_node("Camera2D") as Camera2D).enabled = false
	host.add_child(player)
	return player

func _zombie(host: Node2D) -> Node2D:
	var zombie := load("res://creature/zombie.tscn").instantiate() as Node2D
	zombie.process_mode = Node.PROCESS_MODE_DISABLED
	var rng := RandomNumberGenerator.new()
	rng.seed = 417
	zombie.setup(load("res://creature/resources/zed_normal.tres"), rng)
	host.add_child(zombie)
	return zombie

func _check_front_walls(file: String) -> void:
	var host := _host()
	var building := load("res://environment/building/" + file).instantiate() as Building
	host.add_child(building)
	var outside := building.get_node("Outside") as Sprite2D
	if _args.has("--front-wall-counterexample"):
		outside.region_enabled = false
		for segment in outside.get_children():
			if segment is SortSegment:
				segment.visible = false
	_check_front_wall_structure(building, outside, file)
	if not _rendering:
		host.free()
		return
	var player := _player(host) as CharacterBody2D
	player.disable_mode = CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE
	await physics_frame
	await physics_frame
	for child in building.get_children():
		if child is not Door:
			continue
		var door := child as Door
		building.position = PROBE_POINT - door.position - door.interaction_offset
		var left := door.leaf_offset.x
		var right := left + door.leaf_length
		if door.double_leaf:
			left = minf(left, door.second_leaf_offset.x -
				(door.second_leaf_length if door.second_leaf_length > 0.0 else door.leaf_length))
			right = maxf(right, door.second_leaf_offset.x)
		for side in [-1, 1]:
			var samples := 0
			for distance in [6.0, 10.0, 14.0, 18.0]:
				for x in [left + 4.0, right - 4.0, left - 4.0, right + 4.0,
					left - 8.0, right + 8.0, door.interaction_offset.x]:
					player.global_position = door.global_position + Vector2(x,
						door.leaf_offset.y + side * distance)
					await physics_frame
					var from := player.global_transform
					from.origin.y += side * 12.0
					if player.test_move(from, Vector2(0, -side * 12.0), null, 0.08, true):
						continue
					var label := "%s_%s_%s_%d" % [file.get_basename(), door.name,
						"inside" if side < 0 else "outside", samples]
					if await _check_front_wall_pixels(building, outside, player, side < 0, label):
						samples += 1
					if samples == 2:
						break
				if samples == 2:
					break
			_check(samples > 0, "%s/%s side=%d has a reachable real wall overlap" % [file, door.name, side])
	host.queue_free()
	await process_frame

func _check_side_wall_fixture(save_images: bool) -> void:
	var host := _host()
	var building := load("res://environment/building/village_yellow.tscn").instantiate() as Building
	building.rotation_degrees = 90.0
	host.add_child(building)
	var door := building.get_node("Door") as Door
	building.position = Vector2(400, 300) - building.transform.basis_xform(door.position)
	var player := _player(host) as CharacterBody2D
	player.disable_mode = CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE
	await physics_frame
	var leaf_axis := door.global_transform.basis_xform(Vector2.RIGHT).normalized()
	var wall_normal := door.global_transform.basis_xform(Vector2.DOWN).normalized()
	_check(absf(leaf_axis.x) < 0.001 and absf(leaf_axis.y) > 0.999,
		"rotated wall fixture has a vertical door leaf")
	_check(absf(wall_normal.x) > 0.999 and absf(wall_normal.y) < 0.001,
		"rotated wall fixture has horizontal inside and outside sides")
	var reachable := {"inside": false, "outside": false}
	var positions := {}
	for side in [-1, 1]:
		var side_name := "inside" if side < 0 else "outside"
		for distance in [10.0, 14.0, 18.0, 22.0, 26.0, 30.0]:
			var point := building.to_global(door.position + Vector2(door.interaction_offset.x,
				door.leaf_offset.y + side * distance))
			player.global_position = point
			await physics_frame
			if not player.test_move(player.global_transform, wall_normal * side * 8.0):
				reachable[side_name] = true
				positions[side_name] = point
				break
		_check(reachable[side_name], "rotated wall fixture has a reachable %s side" % side_name)
	if reachable.inside and reachable.outside:
		var inside: Vector2 = positions.inside
		var outside: Vector2 = positions.outside
		var visual := door.get_node("SortVisual") as Node2D
		_check(is_equal_approx(inside.y, outside.y),
			"rotated wall fixture exposes equal Y sort keys across its wall")
		print("DIRECTION_FIXTURE inside=%s outside=%s door_sort_y=%.2f player_sort_y=%.2f inside_reachable=%s outside_reachable=%s" % [
			inside, outside, visual.global_position.y, inside.y, reachable.inside, reachable.outside])
		if save_images and _rendering:
			for side_name in ["inside", "outside"]:
				player.global_position = positions[side_name]
				await _save_screenshot("side_wall_fixture_%s" % side_name)
	host.queue_free()
	await process_frame

func _check_high_sprite_sorting() -> void:
	var candidates := [
		{"name": "radar_vehicle", "scene": "res://environment/objects/easter_egg/ee_radar.tscn"},
		{"name": "castle_tower", "scene": "res://environment/objects/easter_egg/ee_castle_tower.tscn"},
		{"name": "drone_wreck", "scene": "res://environment/objects/easter_egg/ee_bpla.tscn"},
		{"name": "pillar_tower", "scene": "res://environment/objects/tower.tscn"},
		{"name": "pole", "scene": "res://environment/objects/pole.tscn"},
		{"name": "pine_tree", "scene": "res://environment/objects/tree_pine_1.tscn"},
		{"name": "leaf_tree", "scene": "res://environment/objects/tree_leaves_1.tscn"},
		{"name": "horizontal_car", "scene": "res://environment/objects/car_regular.tscn"},
		{"name": "vertical_car", "scene": "res://environment/objects/car_regular_vert.tscn"}
	]
	for candidate in candidates:
		var host := _host()
		if _args.has("--high-sprite-counterexample"):
			host.y_sort_enabled = false
		var visual_root := (load(candidate.scene) as PackedScene).instantiate() as Node2D
		if _args.has("--high-sprite-counterexample"):
			visual_root.y_sort_enabled = false
		visual_root.position = Vector2(400, 320)
		host.add_child(visual_root)
		var sprite := visual_root.get_node("Sprite") as Sprite2D
		var sort_item: Node2D = sprite
		while sort_item.get_parent() is Node2D:
			var parent := sort_item.get_parent() as Node2D
			if parent.y_sort_enabled:
				break
			sort_item = parent
		_check(sort_item.y_sort_enabled, candidate.name + " has a Y-sort anchor")
		_check(sprite.texture != null and sprite.get_rect().size.y >= 40.0,
			candidate.name + " has a tall authored sprite")
		var actor := _player(host)
		var visual_key := sort_item.global_position.y
		var visual_point := sprite.global_transform * sprite.get_rect().get_center()
		actor.position = Vector2(visual_point.x, visual_key - 1.0)
		if _rendering:
			await _assert_pixels(sprite, actor, true, candidate.name + "/upper_end")
			if _capture:
				await _save_screenshot("high_sprite_%s_upper" % candidate.name)
		actor.position = Vector2(visual_point.x, visual_key + 1.0)
		if _rendering:
			await _assert_pixels(sprite, actor, false, candidate.name + "/lower_end")
			if _capture:
				await _save_screenshot("high_sprite_%s_lower" % candidate.name)
		print("HIGH_SPRITE %s sort_y=%.2f upper_y=%.2f lower_y=%.2f visual=%s" % [
			candidate.name, visual_key, visual_key - 1.0, visual_key + 1.0, sprite.get_rect()])
		host.queue_free()
		await process_frame

func _check_front_wall_structure(building: Building, outside: Sprite2D, file: String) -> void:
	var size := outside.texture.get_size()
	var top := outside.region_rect
	_check(outside.y_sort_enabled and outside.region_enabled and top.position == Vector2.ZERO
		and top.size.x == size.x and top.size.y > 0.0 and top.size.y < size.y,
		file + " exterior upper region shares the wall sorting chain")
	var regions: Array[Rect2] = []
	var doors := 0
	for child in building.get_children():
		if child is not Door:
			continue
		doors += 1
		var door := child as Door
		var segment := outside.get_node_or_null("FrontWall" + str(door.name)) as SortSegment
		_check(segment != null, file + "/" + str(door.name) + " has a front wall segment")
		if segment == null:
			continue
		var region := segment.region_rect
		_check(segment.visible and segment.y_sort_enabled and segment.texture == outside.texture
			and is_equal_approx(segment.global_position.y, door.global_position.y + door.sort_offset_y),
			file + "/" + str(door.name) + " visible wall uses the door sort line")
		_check((segment.position + segment.draw_offset).is_equal_approx(outside.offset + region.position)
			and region.position.y == top.end.y and region.end.y == size.y,
			file + "/" + str(door.name) + " wall preserves texture placement and vertical coverage")
		regions.append(region)
	_check(doors > 0 and regions.size() == doors, file + " covers every authored door")
	regions.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.x < b.position.x)
	var end := 0.0
	for region in regions:
		_check(region.position.x == end and region.size.x > 0.0,
			file + " front wall regions join without overlap or gap")
		end = region.end.x
	_check(end == size.x, file + " front wall spans the complete texture width")

func _check_front_wall_pixels(building: Building, outside: Sprite2D, player: CharacterBody2D,
	inside: bool, label: String) -> bool:
	if not _rendering:
		return false
	var actual := await _render_image()
	player.visible = false
	var empty := await _render_image()
	outside.visible = false
	var no_wall := await _render_image()
	outside.visible = true
	player.visible = true
	player.z_index = -1
	var behind := await _render_image()
	player.z_index = 1
	var in_front := await _render_image()
	player.z_index = 0
	var expected := behind if inside else in_front
	var rect := Rect2i(player.global_position - Vector2(24, 40), Vector2(48, 48))
	var overlap := 0
	var mismatches := 0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			if empty.get_pixel(x, y) == no_wall.get_pixel(x, y) \
				or behind.get_pixel(x, y) == in_front.get_pixel(x, y):
				continue
			overlap += 1
			if actual.get_pixel(x, y) != expected.get_pixel(x, y):
				mismatches += 1
	if overlap < 5:
		return false
	_render_checks += 1
	_check(mismatches == 0, "%s real wall overlap=%d wrong_pixels=%d" % [label, overlap, mismatches])
	print("FRONT_WALL %s foot=%s overlap=%d wrong_pixels=%d" % [label,
		player.global_position - building.global_position, overlap, mismatches])
	if _capture:
		for state in [["actual", actual], ["reference", expected], ["empty", empty]]:
			_check(state[1].save_png("%s/front_wall_%s_%s.png" % [OUTPUT_DIR, label, state[0]]) == OK,
				label + " front wall screenshot saved")
	return true

func _check_building(file: String) -> void:
	var host := _host()
	var building := load("res://environment/building/" + file).instantiate() as Building
	building.position = Vector2(400, 350)
	host.add_child(building)
	await process_frame
	var player := _player(host)
	_check(not building.find_children("*", "Door", true, false).is_empty(), file + " has its authored doors")
	for child in building.get_children():
		if child is not Door:
			continue
		var door := child as Door
		if _args.has("--door-root-counterexample"):
			door.y_sort_enabled = false
		if _args.has("--door-offset-counterexample"):
			door.sort_offset_y = 0.0
		var anchor := door.get_node("SortVisual") as Node2D
		var sprite := anchor.get_node("Sprite") as Sprite2D
		var label := "%s/%s" % [file, door.name]
		var wall_y := door.global_position.y + door.leaf_offset.y
		var ancestor: Node2D = anchor
		while ancestor != host:
			_check(ancestor.y_sort_enabled, label + " sorting ancestor " + str(ancestor.name))
			ancestor = ancestor.get_parent() as Node2D
		_check(wall_y + 2.0 < anchor.global_position.y
			and anchor.global_position.y < wall_y + 6.0,
			label + " anchor separates the reachable sides of the front wall")
		_check(sprite.global_position.y == anchor.global_position.y,
			label + " sprite uses the actual sorting anchor")
		print("KEYS %s door=%.2f anchor=%.2f inside=%.2f outside=%.2f" % [label,
			door.global_position.y, anchor.global_position.y,
			building.get_node("Inside").global_position.y, building.get_node("Outside").global_position.y])
		if _rendering:
			_hide_building_visuals(building)
			door.visible = true
			for sample in [{"name": "indoor_near", "y": 2.0}, {"name": "doorway", "y": 0.0},
				{"name": "outdoor_near", "y": 6.0}, {"name": "indoor_deep", "y": -24.0},
				{"name": "behind", "y": -160.0}]:
				player.position = Vector2(400, wall_y + sample.y)
				await _assert_pixels(sprite, player, sample.name != "outdoor_near", label + "/" + sample.name)
	if _rendering:
		await _check_building_surfaces(building, player, file)
		if file == "military_shtab.tscn":
			await _check_shtab_pixels(building, player)
	host.queue_free()
	await process_frame

func _check_shtab_pixels(building: Building, player: Node2D) -> void:
	_hide_building_visuals(building)
	player.visible = false
	var atlas := load("res://asset/images/building/door.png") as Texture2D
	for door_name in ["DoorLeft", "DoorRight"]:
		var door := building.get_node(door_name) as Door
		var expected_position := Vector2(-92, -52) if door_name == "DoorLeft" else Vector2(-34, -43)
		for state in [false, true]:
			door.restore_opened(state)
			door.set_fade(1.0)
			if _args.has("--shtab-frame-counterexample"):
				(door.get_node("SortVisual/Sprite") as Sprite2D).hframes = 2
			door.visible = true
			var actual := await _render_image()
			if _capture:
				_check(actual.save_png("%s/shtab_%s_%s_actual.png" % [OUTPUT_DIR, door_name, str(state)]) == OK,
					"door pixel screenshot saved")
			door.visible = false
			var reference := Sprite2D.new()
			reference.texture = atlas
			reference.centered = false
			reference.region_enabled = true
			reference.region_rect = Rect2(117, 142, 20, 47) if state else Rect2(93, 166, 20, 35)
			reference.position = expected_position + Vector2(-1, -1)
			building.add_child(reference)
			var expected := await _render_image()
			_render_checks += 1
			_check(actual.get_data() == expected.get_data(), "%s/%s complete door pixels" % [door_name, str(state)])
			if _capture:
				_check(expected.save_png("%s/shtab_%s_%s_expected.png" % [OUTPUT_DIR, door_name, str(state)]) == OK,
					"door reference screenshot saved")
			reference.free()
			door.restore_opened(false)

func _render_image() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func _hide_building_visuals(building: Building) -> void:
	for child in building.get_children():
		if child is Door or child.name in [&"Inside", &"Outside"]:
			child.visible = false

func _check_building_surfaces(building: Building, player: Node2D, file: String) -> void:
	for name in [&"Inside", &"Outside"]:
		_hide_building_visuals(building)
		var visual := building.get_node(NodePath(name)) as Sprite2D
		visual.visible = true
		var sample_point := visual.global_transform * (visual.get_rect().get_center())
		player.position = Vector2(sample_point.x, visual.global_position.y - 8.0)
		await _assert_pixels(visual, player, name != &"Inside", file + "/" + str(name) + "/behind")
		player.position.y = visual.global_position.y + 8.0
		await _assert_pixels(visual, player, false, file + "/" + str(name) + "/in_front")

func _check_floor_items() -> void:
	var count := 0
	for file in DirAccess.get_files_at("res://environment/building"):
		if not file.ends_with(".tscn") or file in ["building.tscn", "door.tscn"]:
			continue
		var host := _host()
		var instance: Node = load("res://environment/building/" + file).instantiate()
		if instance is not Building:
			instance.free()
			host.free()
			continue
		var building := instance as Building
		host.add_child(building)
		var floor := building.get_node_or_null("Inside") as Sprite2D
		if floor == null or floor.texture == null or building.indoor_heat <= 0.0:
			host.queue_free()
			await process_frame
			continue
		count += 1
		building.position = Vector2(400, 300) - building.footprint_rect().get_center()
		var item := WorldItem.create(ItemCreator.create_item_from_id(ItemTestIds.PROJECT_556_AMMO))
		host.add_child(item)
		if _args.has("--floor-layer-counterexample"):
			floor.z_index = 0
		_check(floor.z_index < item.z_index, file + " floor is below ground items")
		for child in floor.get_children():
			if child is Sprite2D:
				_check(floor.z_index + child.z_index == 0, file + "/" + str(child.name) + " retains the entity layer")
		if _rendering:
			await _check_floor_item_pixels(building, item, file)
		host.queue_free()
		await process_frame
	_check(count == 35, "all 35 indoor building floors are checked")

func _check_floor_item_pixels(building: Building, item: WorldItem, file: String) -> void:
	var floor := building.get_node("Inside") as Sprite2D
	building.get_node("Outside").visible = false
	await physics_frame
	await physics_frame
	var query := PhysicsShapeQueryParameters2D.new()
	var shape := CircleShape2D.new()
	shape.radius = 7.0
	query.shape = shape
	query.collision_mask = 2
	var candidates: Array[Vector2] = []
	var anchors := building.get_node_or_null("LootAnchors")
	if anchors != null:
		for anchor in anchors.get_children():
			candidates.append(anchor.global_position)
	for zone in building.interior_zone.get_children():
		if zone is CollisionShape2D:
			for y in [0.0, -0.25, 0.25]:
				for x in [0.0, -0.25, 0.25]:
					candidates.append(zone.global_transform * (zone.shape.get_rect().get_center()
						+ zone.shape.get_rect().size * Vector2(x, y)))
	if candidates.is_empty():
		candidates.append(floor.global_transform * floor.get_rect().get_center())
	var sampled := false
	for point in candidates:
		query.transform = Transform2D(0.0, point)
		if not floor.get_world_2d().direct_space_state.intersect_shape(query).is_empty():
			continue
		var texture_point := Vector2i(floor.to_local(point) - floor.get_rect().position)
		if floor.texture.get_image().get_pixelv(texture_point).a < 1.0:
			continue
		item.global_position = point.round()
		item.visible = false
		var empty := await _render_image()
		item.visible = true
		var normal := await _render_image()
		item.z_index = 0
		var reference := await _render_image()
		item.z_index = -1
		var rect := Rect2i(item.global_transform * item.get_rect()).grow(1)
		var expected_pixels := _different_pixels(empty, reference, rect)
		if expected_pixels < 20:
			continue
		sampled = true
		var visible_pixels := _different_pixels(empty, normal, rect)
		_render_checks += 1
		_check(normal.get_data() == reference.get_data() and visible_pixels == expected_pixels,
			"%s real ground item visible=%d reference=%d at=%s" % [file, visible_pixels, expected_pixels, point])
		print("FLOOR_ITEM %s project_item_id=%d name=%s visible=%d reference=%d at=%s" % [
			file, item.get_item_id(), item.get_item_name(), visible_pixels, expected_pixels, point])
		if _capture:
			for image_state in [["empty", empty], ["item", normal], ["reference", reference]]:
				_check(image_state[1].save_png("%s/floor_%s_%s.png" % [OUTPUT_DIR,
					file.get_basename(), image_state[0]]) == OK, file + " floor screenshot saved")
		break
	_check(sampled, file + " has an unobstructed opaque floor sample")

func _different_pixels(first: Image, second: Image, rect: Rect2i) -> int:
	var result := 0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			if first.get_pixel(x, y) != second.get_pixel(x, y):
				result += 1
	return result

func _probe(parent: Node2D, color: Color, sample_point: Vector2) -> Node2D:
	# Keep the color patch in the visual's sorting group, including when the visual enables Y-sort.
	var group := Node2D.new()
	group.name = &"DrawOrderProbe"
	parent.add_child(group)
	var patch := Polygon2D.new()
	patch.polygon = PackedVector2Array([Vector2(-4, -4), Vector2(4, -4), Vector2(4, 4), Vector2(-4, 4)])
	patch.color = color
	group.add_child(patch)
	patch.global_position = sample_point
	return group

func _assert_pixels(visual: Node2D, actor: Node2D, visual_in_front: bool, label: String) -> void:
	var sample_point := PROBE_POINT
	if visual is Sprite2D:
		sample_point = visual.global_transform * (visual as Sprite2D).get_rect().get_center()
	var visual_probe := _probe(visual, VISUAL_COLOR, sample_point)
	var actor_probe := _probe(actor, ACTOR_COLOR, sample_point)
	await RenderingServer.frame_post_draw
	var screenshot := root.get_texture().get_image()
	var pixel := screenshot.get_pixelv(Vector2i(sample_point))
	var expected := VISUAL_COLOR if visual_in_front else ACTOR_COLOR
	_render_checks += 1
	_check(pixel.is_equal_approx(expected), "%s actual pixel=%s expected=%s" % [label, pixel, expected])
	visual_probe.queue_free()
	actor_probe.queue_free()
	await process_frame

func _check_tower() -> void:
	var host := _host()
	var tower := TOWER_SCENE.instantiate() as Node2D
	var top := TOWER_TOP_SCENE.instantiate() as Node2D
	tower.position = Vector2(400, 430)
	top.position = Vector2(400, 377)
	host.add_child(tower)
	host.add_child(top)
	await process_frame
	var base_segment := tower.get_node("BaseSegment") as Node2D
	var top_segment := top.get_node("TopSegment") as Node2D
	if _args.has("--tower-layer-counterexample"):
		top.z_index = 0
	if _args.has("--tower-collapse-counterexample"):
		top_segment.reparent(base_segment, true)
		base_segment.y_sort_enabled = false
	if _args.has("--tower-ground-counterexample"):
		base_segment.z_index = 0
	_check(tower.y_sort_enabled and base_segment.y_sort_enabled, "tower base retains a reusable sorting segment")
	_check(top.y_sort_enabled and top_segment.y_sort_enabled, "tower top retains a reusable sorting segment")
	_check(tower.z_index == 0 and base_segment.z_index == -1 and top.z_index == 1,
		"tower base is in the ground-item layer and the top retains the canopy layer")
	_check(top_segment.get_parent() == top, "tower top has its own layer parent")
	_check(base_segment.global_position.y != top_segment.global_position.y, "tower segments have separate sorting lines")
	if _rendering:
		var player := _player(host)
		top.visible = false
		for y in [tower.global_position.y - 88.0, tower.global_position.y + 17.0]:
			player.position = Vector2(400, y)
			await _assert_pixels(base_segment.get_node("Sprite"), player, false,
				"tower_base/end_%.0f" % y)
		for actor_name in [&"player", &"zombie"]:
			var actor: Node2D = player if actor_name == &"player" else _zombie(host)
			player.visible = actor == player
			for point in [Vector2(70, -33), Vector2(124, -20), Vector2(118, 30)]:
				actor.position = tower.position + point
				await _check_tower_actor(tower, top, actor,
					"%s_%.0f_%.0f" % [actor_name, point.x, point.y], point.y < 0)
			if actor_name == &"zombie":
				actor.free()
		player.visible = true
		tower.visible = false
		top.visible = true
		for y in [top.global_position.y - 324.0, top.global_position.y + 43.0]:
			player.position = Vector2(400, y)
			await _assert_pixels(top_segment.get_node("Sprite"), player, true, "tower_top/end_%.0f" % y)
		player.visible = false
		var tree := load("res://environment/objects/tree_pine_1.tscn").instantiate() as Node2D
		host.add_child(tree)
		for y in [top.global_position.y - 60.0, top.global_position.y + 60.0]:
			tree.position = Vector2(400, y)
			await _assert_pixels(top_segment.get_node("Sprite"), tree, true, "tower_top/tree_%.0f" % y)
		tree.visible = false
		var building := load("res://environment/building/village_yellow.tscn").instantiate() as Building
		host.add_child(building)
		_hide_building_visuals(building)
		var outside := building.get_node("Outside") as Sprite2D
		outside.visible = true
		for y in [top.global_position.y - 60.0, top.global_position.y + 60.0]:
			outside.global_position = Vector2(400, y)
			await _assert_pixels(top_segment.get_node("Sprite"), outside, true, "tower_top/building_%.0f" % y)
	host.queue_free()
	await process_frame

func _check_tower_actor(tower: Node2D, top: Node2D, actor: Node2D, label: String, overlaps: bool) -> void:
	var body := actor as PhysicsBody2D
	body.disable_mode = CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE
	await physics_frame
	await physics_frame
	var shape := body.get_node("CollisionShape2D") as CollisionShape2D
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape.shape
	query.transform = shape.global_transform
	query.collision_mask = PhysicsLayers.WORLD
	var contact := not body.get_world_2d().direct_space_state.intersect_shape(query).is_empty()
	var from_right := body.global_transform
	from_right.origin += Vector2(40, 0)
	var blocked := body.test_move(from_right, Vector2(-40, 0))
	_check(not contact and not blocked, "tower/" + label + " is reachable from the right")
	var segment := tower.get_node("BaseSegment") as Node2D
	var authored_z := segment.z_index
	top.visible = false
	tower.visible = false
	var actor_only := await _render_image()
	actor.visible = false
	var background := await _render_image()
	actor.visible = true
	tower.visible = true
	top.visible = true
	var actual := await _render_image()
	segment.z_index = -1
	var reference := await _render_image()
	segment.z_index = 0
	var entity_layer := await _render_image()
	segment.z_index = authored_z
	var rect := Rect2i(actor.global_position - Vector2(20, 30), Vector2(40, 40))
	var actor_pixels := 0
	var covered_pixels := 0
	var reference_mismatches := 0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			if actor_only.get_pixel(x, y) == background.get_pixel(x, y):
				continue
			actor_pixels += 1
			if entity_layer.get_pixel(x, y) != actor_only.get_pixel(x, y):
				covered_pixels += 1
			if reference.get_pixel(x, y) != actor_only.get_pixel(x, y):
				reference_mismatches += 1
	_render_checks += 1
	_check(actor_pixels - reference_mismatches > 100,
		"tower/" + label + " reference retains real actor colors")
	_check(covered_pixels > 50 if overlaps else covered_pixels == 0,
		"tower/" + label + " samples the intended ground overlap")
	_check(actual.get_data() == reference.get_data(), "tower/" + label + " real actor is above the ground base")
	print("TOWER_ACTOR %s contact=%s blocked=%s pixels=%d entity_layer_covered=%d reference_mismatches=%d" % [
		label, contact, blocked, actor_pixels, covered_pixels, reference_mismatches])
	if _capture:
		for state in [["actual", actual], ["reference", reference], ["entity_layer", entity_layer]]:
			_check(state[1].save_png("%s/tower_ground_%s_%s.png" % [OUTPUT_DIR, label, state[0]]) == OK,
				"tower/" + label + " screenshot saved")

func _capture_samples() -> void:
	for sample in [{"file": "village_yellow.tscn", "name": "door_front"},
		{"file": "fire_station.tscn", "name": "door_fire_front_double"},
		{"file": "church.tscn", "name": "door_church_front_double"},
		{"file": "garage_blue.tscn", "name": "door_garage_front_small"},
		{"file": "military_shtab.tscn", "name": "door_shtab_left"},
		{"file": "military_shtab.tscn", "name": "door_shtab_right"},
		{"file": "village_yellow.tscn", "name": "door_front_wall_rotated_180_fixture", "rotation_degrees": 180.0},
		{"file": "village_yellow.tscn", "name": "door_front_wall_rotated_90_fixture", "rotation_degrees": 90.0}]:
		for point in [{"name": "inside", "y": -6.0}, {"name": "door", "y": 0.0},
			{"name": "outside", "y": 6.0}]:
			for counterexample in [true, false]:
				var label := "%s_%s_%s" % [sample.name, point.name, "counterexample" if counterexample else "current"]
				await _capture_building(sample.file, label, point.y, counterexample,
					float(sample.get("rotation_degrees", 0.0)))
	for sample in [{"name": "base_upper", "point": Vector2(35, -88)},
		{"name": "base_lower", "point": Vector2(35, 17)},
		{"name": "top_upper", "point": Vector2(35, -377)},
		{"name": "top_lower", "point": Vector2(35, -10)}]:
		for counterexample in [true, false]:
			await _capture_tower("radio_tower_%s_%s" % [sample.name, "counterexample" if counterexample else "current"],
				sample.point, counterexample)

func _capture_building(file: String, label: String, y: float, counterexample: bool,
		rotation_degrees: float = 0.0) -> void:
	var host := _host()
	host.position = Vector2(400, 330)
	host.scale = Vector2(2, 2)
	var building := load("res://environment/building/" + file).instantiate() as Building
	building.rotation_degrees = rotation_degrees
	host.add_child(building)
	var door: Door
	if file == "military_shtab.tscn":
		door = building.get_node("DoorLeft" if label.contains("left") else "DoorRight") as Door
	else:
		door = building.get_node("Door") as Door
	building.position = -building.transform.basis_xform(door.position)
	if counterexample:
		door.y_sort_enabled = false
		door.sort_offset_y = 0.0
	var player := _player(host)
	player.position = host.to_local(building.to_global(door.position
		+ Vector2(door.interaction_offset.x, door.leaf_offset.y + y)))
	print("CAPTURE_SAMPLE label=%s file=%s rotation=%.1f door_y=%.2f visual_y=%.2f player_y=%.2f inside_y=%.2f outside_y=%.2f" % [
		label, file, rotation_degrees, door.global_position.y, door.get_node("SortVisual").global_position.y,
		player.global_position.y, building.get_node("Inside").global_position.y,
		building.get_node("Outside").global_position.y])
	await _save_screenshot(label)
	(building.get_node("Outside") as Sprite2D).visible = false
	await _save_screenshot(label + "_door_leaf")
	door.opened = true
	await process_frame
	await _save_screenshot(label + "_opened_door_leaf")
	(building.get_node("Outside") as Sprite2D).visible = true
	await _save_screenshot(label + "_opened")
	door.opened = false
	host.queue_free()
	await process_frame

func _capture_tower(label: String, point: Vector2, counterexample: bool) -> void:
	var host := _host()
	var tower := TOWER_SCENE.instantiate() as Node2D
	var top := TOWER_TOP_SCENE.instantiate() as Node2D
	tower.position = Vector2(400, 480)
	top.position = Vector2(400, 427)
	host.add_child(tower)
	host.add_child(top)
	if counterexample:
		top.z_index = 0
	var player := _player(host)
	player.position = tower.position + point
	await _save_screenshot(label)
	host.queue_free()
	await process_frame

func _save_screenshot(label: String) -> void:
	var screenshot := await _render_image()
	_check(screenshot.save_png("%s/%s.png" % [OUTPUT_DIR, label]) == OK, label + " screenshot saved")

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_errors += 1
		print("ERROR ", message)
