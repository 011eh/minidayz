extends SceneTree

const Support = preload("res://dev_res/verify/verify_support.gd")
const OUTPUT_DIRECTORY := "res://dev_res/verify/out/interaction_hint"

var _errors := 0
var _checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := Support.parse_args(OS.get_cmdline_user_args(), ["--out"], ["--capture"])
	if args.has("error"):
		_check(false, args.error)
		_finish()
		return
	var output: String = args.get("--out", OUTPUT_DIRECTORY)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	root.position = Vector2i(-20000, -20000)
	root.get_node("GameConfig").map_seed = 1
	root.get_node("GameConfig").level = 0
	var world = load("res://world.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	await world.world_ready
	var actor = world.player
	actor.status.process_mode = Node.PROCESS_MODE_DISABLED
	actor.state_machine.process_mode = Node.PROCESS_MODE_DISABLED
	var hint = world.interaction_hint
	var far = _add_area(world.entities, actor.global_position + Vector2(35, 0))
	var near = _add_area(world.entities, actor.global_position + Vector2(20, 0))
	await _settle()
	_check(hint.target == near, "nearest discovered candidate")
	var before = actor.detection_area.detectable_list.duplicate()
	hint.refresh()
	_check(actor.detection_area.detectable_list == before, "presentation preserves detection order")
	_check(not near._used and actor.approach_target == null, "presentation does not start interaction or approach")
	near.enabled = false
	hint.refresh()
	_check(hint.target == far, "disabled nearest candidate falls back")
	near.enabled = true
	near.global_position = actor.global_position
	far.global_position = actor.global_position + Vector2(2, 0)
	await _settle()
	var reachable = actor.detection_area.get_interactable_list()
	_check(not reachable.is_empty() and hint.target == reachable.front(), "reachable physical overlap order")
	var chosen: Array = []
	near.interaction_inputted.connect(func(): chosen.append(near))
	far.interaction_inputted.connect(func(): chosen.append(far))
	var expected = hint.target
	actor.detection_area.request_interaction()
	_check(chosen.size() == 1 and chosen.front() == expected, "actual entry uses displayed candidate")
	far.queue_free()
	near.queue_free()
	hint.refresh()
	_check(hint.target == null and not hint.visible, "queued targets disappear before physics catches up")
	await _settle()
	var pump = load("res://environment/objects/waterpump.tscn").instantiate()
	world.entities.add_child(pump)
	pump.global_position = actor.global_position + Vector2(25, 0)
	await _settle()
	_check(hint.visible, "live environmental object has prompt")
	for dimensions in [Vector2i(1280,720), Vector2i(2340,1080), Vector2i(1024,768), Vector2i(2560,1080), Vector2i(960,540)]:
		root.size = dimensions
		await _settle()
		_check_layout(hint)
		if args.has("--capture") and dimensions in [Vector2i(1280,720), Vector2i(960,540)]:
			await RenderingServer.frame_post_draw
			var path := output.path_join("interaction-hint-%dx%d.png" % [dimensions.x, dimensions.y])
			_check(root.get_texture().get_image().save_png(path) == OK, "capture environmental prompt")
	root.size = Vector2i(2340,1080)
	hint.layout.safe_area_override = Rect2(100,30,2160,1000)
	await _settle()
	var saved_position: Vector2 = pump.global_position
	for point in [Vector2.ZERO, root.get_visible_rect().size, root.get_visible_rect().get_center()]:
		pump.global_position = pump.get_canvas_transform().affine_inverse() * point
		hint.refresh()
		_check_layout(hint)
	pump.global_position = saved_position
	actor.locks.set_locked(hint, ControlLocks.INTERACT, true)
	_check(not hint.visible and hint.target == null, "interaction lock hides prompt")
	actor.locks.remove_lock(hint)
	actor.set_input_enabled(false)
	hint.refresh()
	_check(not hint.visible, "disabled input hides prompt")
	actor.set_input_enabled(true)
	world.run_menu.open_pause()
	_check(paused and not hint.visible, "pause hides prompt before process callbacks stop")
	world.run_menu.close()
	await _settle()
	_check(not paused and hint.visible, "resume restores current candidate")
	hint.setup(null)
	_check(not hint.visible and hint.target == null, "null binding hides prompt")
	hint.setup(actor)
	_check(hint.visible, "player rebind restores prompt")
	var parent: Node = hint.get_parent()
	parent.remove_child(hint)
	parent.add_child(hint)
	await _settle()
	_check(hint.visible, "tree reentry restores prompt")
	world.free()
	await process_frame
	_finish()

func _add_area(parent: Node, position: Vector2) -> Area2D:
	var area = load("res://mechanics/interaction_area.gd").new()
	var shape := CircleShape2D.new()
	shape.radius = 1.0
	var collision := CollisionShape2D.new()
	collision.shape = shape
	area.add_child(collision)
	parent.add_child(area)
	area.global_position = position
	return area

func _check_layout(hint) -> void:
	_check(hint.visible, "candidate remains available")
	var transform: Transform2D = root.get_screen_transform() * hint.label.get_global_transform_with_canvas()
	_check(transform.get_scale().is_equal_approx(Vector2.ONE * hint.layout.art_scale), "shared integer physical scale")
	_check(transform.origin.is_equal_approx(transform.origin.round()), "physical pixel alignment")
	var rect := transform * Rect2(Vector2.ZERO, hint.label.size).grow(1.0)
	var content: Control = hint.layout.content
	var bounds := root.get_screen_transform() * content.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, content.size)
	_check(bounds.encloses(rect), "glyphs and outline inside safe content")
	_check(hint.label.mouse_filter == Control.MOUSE_FILTER_IGNORE, "prompt passes input through")
	if hint.layout.safe_area_override.has_area():
		var safe := Rect2(root.get_screen_transform().origin + hint.layout.safe_area_override.position, hint.layout.safe_area_override.size)
		_check(safe.encloses(rect), "simulated display cutout")

func _settle() -> void:
	for frame in range(8):
		await process_frame

func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_errors += 1
		print("FAIL ", message)

func _finish() -> void:
	print("INTERACTION_HINT checks=%d errors=%d" % [_checks, _errors])
	quit(0 if _errors == 0 else 1)
