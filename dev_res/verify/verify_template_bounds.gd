extends "res://dev_res/verify/verify_templates.gd"


const POLE_SCENE := preload("res://environment/objects/pole.tscn")


func _run() -> void:
	_host = Node2D.new()
	root.add_child(_host)
	var cases := [
		{"name": "identity", "position": Vector2(500, 500),
			"jitter": Vector2(20, 20), "warnings": 0},
		{"name": "scaled_offset", "position": Vector2(500, 500),
			"scale": Vector2(2, 2), "offset": Vector2(250, 0), "warnings": 1,
			"positions": [Vector2(1000, 500), Vector2(1120, 500)]},
		{"name": "scaled_jitter", "position": Vector2(500, 500),
			"scale": Vector2(2, 2), "jitter": Vector2(260, 0), "warnings": 1},
		{"name": "rotated_offset", "position": Vector2(980, 500),
			"rotation": PI / 2.0, "spacing": Vector2(0, -40),
			"offset": Vector2(0, -50), "warnings": 1,
			"positions": [Vector2(1030, 500), Vector2(1070, 500)]},
		{"name": "rotated_jitter", "position": Vector2(980, 500),
			"rotation": PI / 2.0, "spacing": Vector2(0, -40),
			"jitter": Vector2(0, 25), "warnings": 1},
		{"name": "reflected_offset", "position": Vector2(40, 500),
			"scale": Vector2(-2, 1), "spacing": Vector2(20, 0),
			"offset": Vector2(15, 0), "warnings": 1,
			"positions": [Vector2(10, 500), Vector2(-30, 500)]},
		{"name": "allowed_boundary", "position": Vector2(1000, 500),
			"spacing": Vector2(20, 0), "offset": Vector2(20, 0), "warnings": 0},
	]
	for test_case in cases:
		await _verify_case(test_case)
	_collect_engine_errors("边界回归")
	print("BOUND_CASES=%d ERRORS=%d" % [cases.size(), _errors])
	_finish(1 if _errors > 0 else 0)


func _verify_case(test_case: Dictionary) -> void:
	var into := Node2D.new()
	_host.add_child(into)
	var line := RepeatLine.new()
	line.name = test_case.name
	line.position = test_case.position
	line.scale = test_case.get("scale", Vector2.ONE)
	line.rotation = test_case.get("rotation", 0.0)
	line.spacing = test_case.get("spacing", Vector2(60, 0))
	line.position_jitter = test_case.get("jitter", Vector2.ZERO)
	line.pool = SlotPool.new()
	line.pool.entries = [POLE_SCENE]
	var offset := SlotEntryOffset.new()
	offset.scene = POLE_SCENE
	offset.offset = test_case.get("offset", Vector2.ZERO)
	line.entry_offsets = [offset]
	into.add_child(line)
	var before_warnings := _warnings
	_verify_slot(line, "bounds_regression")
	var warnings := _warnings - before_warnings
	if warnings != test_case.warnings:
		_error("%s 边界告警数错误：expected=%d actual=%d" % [
			test_case.name, test_case.warnings, warnings])
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	line.expand(rng, into)
	var positions: Array[Vector2] = []
	for child in into.get_children():
		if child != line:
			positions.append(child.position)
	if test_case.has("positions"):
		if positions.size() != test_case.positions.size():
			_error("%s 展开数量错误" % test_case.name)
		else:
			for index in range(positions.size()):
				if not positions[index].is_equal_approx(test_case.positions[index]):
					_error("%s 实际落点错误：%s" % [test_case.name, positions])
	print("CASE=%s WARNINGS=%d EXPECTED=%d ACTUAL_POSITIONS=%s" % [
		test_case.name, warnings, test_case.warnings, positions])
	into.queue_free()
	await process_frame
