extends SceneTree

var _errors := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var source_dir := "res://environment"
	var arguments := OS.get_cmdline_user_args()
	if arguments.size() == 2 and arguments[0] == "--sources":
		source_dir = arguments[1]
	var source := FileAccess.get_file_as_string(source_dir.path_join("ground.gd"))
	var body := "extends RefCounted\n"
	for line in source.split("\n"):
		for constant in ["GROUND_SOURCE_ID", "WEST_SAND", "EAST_SAND", "WEST_WATER", "EAST_WATER"]:
			if line.begins_with("const " + constant + " "):
				body += line + "\n"
	var method := source.substr(source.find("func _fill_boundary("))
	var next_method := method.find("\nfunc ", 1)
	if next_method >= 0:
		method = method.left(next_method)
	var filler_script := GDScript.new()
	filler_script.source_code = body + method
	if filler_script.reload() != OK:
		quit(1)
		return
	var filler: RefCounted = filler_script.new()
	var tile_set := load("res://environment/ground_terrain.tres") as TileSet
	for entry in [["WEST_SAND", Vector2i(10, 5), false], ["EAST_SAND", Vector2i(10, 5), true],
		["WEST_WATER", Vector2i(10, 0), false], ["EAST_WATER", Vector2i(10, 0), true]]:
		var layer := TileMapLayer.new()
		layer.tile_set = tile_set
		var call_arguments: Array = [layer, filler.get(entry[0]), entry[1]]
		if method.contains("east: bool"):
			call_arguments.append(entry[2])
		filler.callv("_fill_boundary", call_arguments)
		var rect := layer.get_used_rect()
		_check(rect.position.y * 60 <= -445 and rect.end.y * 60 >= 16806,
			"exterior vertical coverage " + entry[0])
		if entry[0] == "WEST_WATER":
			_check(rect.position.x * 60 <= -795, "west sea reaches camera exterior")
		if entry[0] == "EAST_WATER":
			_check(rect.end.x * 60 >= 17325, "east sea reaches camera exterior")
		var outer_x := rect.end.x - 1 if entry[2] else rect.position.x
		_check(layer.get_cell_atlas_coords(Vector2i(outer_x, 130)) == entry[1] + Vector2i.ONE,
			"outer coast uses continuous fill " + entry[0])
		var inner_x := rect.position.x if entry[2] else rect.end.x - 1
		var atlas_x := 0 if entry[2] else 2
		_check(layer.get_cell_atlas_coords(Vector2i(inner_x, rect.position.y)) == entry[1] + Vector2i(atlas_x, 1),
			"shore continues through corners " + entry[0])
		layer.free()
	var forest_script := GDScript.new()
	forest_script.source_code = FileAccess.get_file_as_string(source_dir.path_join("map_boundary_forest.gd")) \
		.replace("class_name MapBoundaryForest", "")
	if forest_script.reload() != OK:
		quit(1)
		return
	for north in [true, false]:
		var forest: Node2D = forest_script.new()
		if forest is TileMapLayer:
			forest.tile_set = load("res://environment/map_boundary_forest_tileset.tres")
			forest.set("faces_south", north)
		else:
			var sprite := Sprite2D.new()
			sprite.name = "Sprite2D"
			forest.add_child(sprite)
			var collision := CollisionShape2D.new()
			collision.name = "CollisionShape2D"
			forest.add_child(collision)
		forest.position = Vector2(-216, -359) if north else Vector2(-224, 16184)
		root.add_child(forest)
		_check(forest is TileMapLayer, "forest preserves individual crowns and trunks")
		if forest is TileMapLayer:
			_check(forest.get_cell_atlas_coords(Vector2i(40, 2 if north else 0)) == Vector2i(1, 2 if north else 0),
				"forest inward edge selects its trunk or crown")
			_check(forest.get_cell_source_id(Vector2i(40, -1 if north else 4)) >= 0,
				"forest extends beyond camera")
		forest.queue_free()
	await process_frame
	print("BOUNDARY_LAYOUT errors=%d sources=%s" % [_errors, source_dir])
	quit(1 if _errors else 0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors += 1
		print("FAIL " + message)
