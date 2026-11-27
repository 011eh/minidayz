extends Node

const OUTPUT_DIR := "res://dev_res/verify/out/vehicle_search"
const HIGHLIGHT_TEXTURE := preload("res://asset/images/environment/car/car_loot_point.png")
const EXPECTED := {
	"car_regular": {
		"loot": [Vector2(-64.5, 2), Vector2(-64.5, 2), Vector2(-63.5, 1), Vector2(-64.5, 6)],
		"offset": [Vector2(28, -9.5), Vector2(28, -9.5), Vector2(28, -9.5), Vector2(28, -14.5)],
		"size": [Vector2(32, 32), Vector2(32, 32), Vector2(32, 32), Vector2(26, 29)],
		"highlight": [Vector2(-48.5, -21), Vector2(-48.5, -21), Vector2(-47.5, -22), Vector2(-48.5, -22)],
		"region": Rect2(8, 7, 24, 27), "tail": Vector2(-54, -7),
	},
	"car_regular_vert": {
		"loot": [Vector2(-5.5, -47.7), Vector2(-5.5, -47.2), Vector2(-5.5, -46.7), Vector2(-5.5, -46.2)],
		"offset": [Vector2(0, 16.5), Vector2(0, 16.5), Vector2(0, 16.5), Vector2(0, 16.5)],
		"size": [Vector2(34, 22), Vector2(34, 22), Vector2(34, 22), Vector2(34, 22)],
		"highlight": [Vector2(-21.5, -37.7), Vector2(-21.5, -37.2), Vector2(-21.5, -36.7), Vector2(-21.5, -36.2)],
		"region": Rect2(46, 14, 32, 13), "tail": Vector2(-5.5, -46),
	},
	"car_police_vert": {
		"loot": [Vector2(1.5, -49)], "offset": [Vector2(0, 16.5)], "size": [Vector2(34, 22)],
		"highlight": [Vector2(-14.5, -39)], "region": Rect2(46, 14, 32, 13), "tail": Vector2(1.5, -46),
	},
	"car_van": {
		"loot": [Vector2(-58, 16.5), Vector2(-58, 16.5), Vector2(-58, 17.5)],
		"offset": [Vector2(21.5, -19.5), Vector2(21.5, -19.5), Vector2(21.5, -19.5)],
		"size": [Vector2(16, 44), Vector2(16, 44), Vector2(16, 44)],
		"highlight": [Vector2(-40, -23.5), Vector2(-40, -23.5), Vector2(-40, -22.5)],
		"region": Rect2(17, 41, 7, 41), "tail": Vector2(-49, -3),
	},
	"car_hatch": {
		"loot": [Vector2(-50.5, 2.5), Vector2(-50.5, 2.5), Vector2(-50.5, 2.5)],
		"offset": [Vector2(25.5, -11), Vector2(25.5, -11), Vector2(25.5, -11)],
		"size": [Vector2(23, 34), Vector2(23, 34), Vector2(23, 34)],
		"highlight": [Vector2(-35.5, -22.5), Vector2(-35.5, -22.5), Vector2(-35.5, -22.5)],
		"region": Rect2(51, 48, 21, 28), "tail": Vector2(-45, -8.5),
	},
}

var _checks := 0
var _errors := 0
var _render_checks := 0
var _host: Node2D
var _service: LootService
var _player: Player
var _rendering := false
var _args := PackedStringArray()
var _window: Window

func run() -> Dictionary:
	_window = get_tree().root
	_args = OS.get_cmdline_user_args()
	_rendering = DisplayServer.get_name() != "headless"
	_window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	_window.size = Vector2i(800, 600)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	_host = Node2D.new()
	_host.y_sort_enabled = true
	_host.add_to_group(&"entities_root")
	_window.add_child(_host)
	_service = LootService.new()
	_service.table = load("res://loot/loot_tables.tres").duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	for pool in _service.table.pools.values():
		pool.spawn_chance = 0.0
	_host.add_child(_service)
	_service.process_mode = Node.PROCESS_MODE_DISABLED
	_player = _add_player()
	_service.bind_world(_host, _host, [_player], 73)
	for vehicle_name in EXPECTED:
		await _check_variants(vehicle_name)
	await _check_target_lifecycle()
	_host.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	print("VEHICLE_SEARCH checks=%d render_checks=%d errors=%d" % [_checks, _render_checks, _errors])
	return {"checks": _checks, "render_checks": _render_checks, "errors": _errors}

func _add_player() -> Player:
	var player := load("res://character/player/player.tscn").instantiate() as Player
	player.position = Vector2(-1000, -1000)
	_host.add_child(player)
	player.inventory.world_root = _host
	player.set_physics_process(false)
	player.status.process_mode = Node.PROCESS_MODE_DISABLED
	player.get_node("Camera2D").enabled = false
	player.get_node("AnimationTree").active = false
	return player

func _vehicle(vehicle_name: String, row := 0) -> Vehicle:
	var vehicle := load("res://environment/objects/%s.tscn" % vehicle_name).instantiate() as Vehicle
	vehicle.position = Vector2(400, 300)
	vehicle._spawn_rng_applied = true
	vehicle._color_row = row
	var point := vehicle.get_node("LootAnchors/LootPoint") as LootPoint
	point.auto_register = false
	point.bind_service(_service)
	_host.add_child(vehicle)
	_service.register_point(point)
	await _frames()
	return vehicle

func _check_variants(vehicle_name: String) -> void:
	var expected: Dictionary = EXPECTED[vehicle_name]
	for row in range(expected.loot.size()):
		var label := "%s_%d" % [vehicle_name, row]
		var vehicle := await _vehicle(vehicle_name, row)
		var search := vehicle.get_node("InteractionArea") as SearchableInteraction
		var point := vehicle.get_node("LootAnchors/LootPoint") as LootPoint
		var collision := search.get_node("CollisionShape2D") as CollisionShape2D
		var highlight := vehicle.get_node_or_null("Sprite/LootHighlight") as Sprite2D
		_check(vehicle.variants.size() == expected.loot.size(), label + " variant count")
		_check(vehicle.to_local(point.global_position).is_equal_approx(expected.loot[row]), label + " drop anchor")
		_check(vehicle.get_variant().search_offset == expected.offset[row], label + " search offset")
		_check(collision.shape is RectangleShape2D, label + " rectangular search shape")
		if collision.shape is RectangleShape2D:
			_check(collision.shape.size == expected.size[row], label + " search size")
		_check(vehicle.to_local(collision.global_position).is_equal_approx(expected.loot[row] + expected.offset[row]),
			label + " search center")
		_check(highlight != null, label + " highlight exists")
		if highlight == null:
			vehicle.queue_free()
			await _frames()
			continue
		_check(highlight.texture == HIGHLIGHT_TEXTURE and highlight.region_enabled
			and highlight.region_rect == expected.region, label + " highlight atlas region")
		_check(vehicle.to_local(highlight.global_position).is_equal_approx(expected.highlight[row])
			and highlight.get_rect() == Rect2(Vector2.ZERO, expected.region.size), label + " highlight bounds")
		_player.global_position = vehicle.to_global(-expected.tail)
		await _frames()
		_check(not _player.detection_area.get_interactable_list().has(search), label + " nose cannot search immediately")
		_check(not highlight.visible, label + " nose has no highlight")
		if _rendering:
			await _snapshot(label + "_nose")
		_player.global_position = vehicle.to_global(expected.tail)
		await _frames()
		_check(not _player.test_move(_player.global_transform, Vector2.ZERO), label + " tail is walkable")
		_check(_player.detection_area.get_interactable_list().has(search), label + " tail reaches trunk")
		_check(highlight.visible, label + " selected trunk is highlighted")
		if _rendering:
			await _check_highlight_pixels(vehicle, highlight, expected, row, label)
		_player.detection_area.request_interaction()
		await _frames()
		_check(vehicle.is_opened() and search.is_searched() and not highlight.visible, label + " searched trunk hides highlight")
		if _rendering:
			var opened := await _snapshot(label + "_opened")
			highlight.visible = false
			var reference := await _snapshot(label + "_opened_reference")
			_check(_difference(opened, reference) == 0, label + " opened pixels contain no highlight")
			_render_checks += 1
		_player.global_position = Vector2(-1000, -1000)
		vehicle.queue_free()
		await _frames()

func _check_highlight_pixels(vehicle: Vehicle, highlight: Sprite2D, expected: Dictionary, row: int, label: String) -> void:
	if _args.has("--missing-highlight-counterexample"):
		highlight.visible = false
	var actual := await _snapshot(label + "_selected")
	highlight.visible = false
	var plain := await _snapshot(label + "_plain")
	var reference := Sprite2D.new()
	reference.centered = false
	reference.texture = HIGHLIGHT_TEXTURE
	reference.region_enabled = true
	reference.region_filter_clip_enabled = true
	reference.region_rect = expected.region
	vehicle.get_node("Sprite").add_child(reference)
	reference.global_position = vehicle.to_global(expected.highlight[row])
	var expected_image := await _snapshot(label + "_reference")
	var changed := _difference(expected_image, plain)
	_check(changed > 0, label + " reference highlight changes visible pixels")
	_check(_difference(actual, expected_image) == 0, label + " actual highlight matches independent pixels")
	print("TRUNK_PIXELS variant=%s visible=%d mismatched=%d" % [label, changed, _difference(actual, expected_image)])
	_render_checks += 1
	reference.free()
	highlight.visible = true

func _check_target_lifecycle() -> void:
	var first := await _vehicle("car_regular")
	var second := await _vehicle("car_regular", 3)
	second.position.y += 70
	var first_search := first.get_node("InteractionArea") as SearchableInteraction
	var second_search := second.get_node("InteractionArea") as SearchableInteraction
	var first_highlight := first.get_node("Sprite/LootHighlight") as Sprite2D
	var second_highlight := second.get_node("Sprite/LootHighlight") as Sprite2D
	var first_shape := first_search.get_node("CollisionShape2D").shape as RectangleShape2D
	var second_shape := second_search.get_node("CollisionShape2D").shape as RectangleShape2D
	_check(first_shape != second_shape and first_shape.size == Vector2(32, 32)
		and second_shape.size == Vector2(26, 29), "vehicle instances keep independent search shapes")
	_player.position = first.position + Vector2(-60, 15)
	await _frames()
	_check(first_highlight.visible and not second_highlight.visible, "nearest detectable target is highlighted")
	var before := _player.detection_area.detectable_list.duplicate()
	for index in range(3):
		_player.detection_area.get_interaction_target()
	_check(before == _player.detection_area.detectable_list, "target query preserves candidate order")
	_player.position.y += 30
	await _frames()
	_check(second_highlight.visible and not first_highlight.visible, "movement switches nearest target")
	_player.locks.set_locked(self, ControlLocks.INTERACT, true)
	await _frames()
	_check(not first_highlight.visible and not second_highlight.visible, "interaction lock clears highlight")
	_player.locks.remove_lock(self)
	await _frames()
	_check(second_highlight.visible, "unlock restores highlight")
	_player.set_input_enabled(false)
	await _frames()
	_check(not second_highlight.visible, "disabled player input clears highlight")
	_player.set_input_enabled(true)
	await _frames()
	get_tree().paused = true
	await get_tree().process_frame
	_check(not second_highlight.visible, "paused tree clears highlight")
	get_tree().paused = false
	await _frames()
	_check(second_highlight.visible, "unpaused tree restores highlight")
	var other := _add_player()
	other.position = _player.position
	await _frames()
	_player.position = Vector2(-1000, -1000)
	await _frames()
	_check(second_highlight.visible, "second player retains shared highlight")
	_host.remove_child(other)
	await _frames()
	_check(not second_highlight.visible, "exiting last player clears highlight")
	_host.add_child(other)
	await _frames()
	_check(second_highlight.visible, "reentering player restores highlight")
	second_search.enabled = false
	await _frames()
	_check(not second_highlight.visible, "disabled search area clears highlight")
	second_search.enabled = true
	await _frames()
	_check(second_highlight.visible, "reenabled search area restores highlight")
	second_search.restore_searched(true)
	_check(not second_highlight.visible, "restoring searched state hides highlight immediately")
	await _frames()
	second_search.reset_search()
	await _frames()
	_check(second_highlight.visible, "reset search restores selected highlight")
	other.position = Vector2(-1000, -1000)
	await _frames()
	_check(not second_highlight.visible, "leaving detection range clears highlight")
	other.queue_free()
	first.queue_free()
	second.queue_free()
	await _frames()

func _snapshot(label: String) -> Image:
	await RenderingServer.frame_post_draw
	var result := _window.get_texture().get_image()
	_check(result.save_png(OUTPUT_DIR.path_join(label + ".png")) == OK, label + " PNG saved")
	return result

func _difference(first: Image, second: Image) -> int:
	var changed := 0
	for y in range(first.get_height()):
		for x in range(first.get_width()):
			if first.get_pixel(x, y) != second.get_pixel(x, y):
				changed += 1
	return changed

func _frames() -> void:
	for frame in range(3):
		await get_tree().physics_frame
		await get_tree().process_frame

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_errors += 1
		print("FAIL " + message)

