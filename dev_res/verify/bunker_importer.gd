extends Node

const Source := preload("res://dev_res/verify/loot_source_data.gd")
const SOURCE_PATH := "res://dev_res/verify/bunker_source.json"
const SHELL_PATH := "res://bunker/bunker_shell.tscn"
const SCENE_PATHS := ["res://bunker/bunker_world.tscn", "res://bunker/bunker_depth_2.tscn", "res://bunker/bunker_depth_3.tscn"]
const FLOOR_TEXTURE := "res://asset/images/environment/bunker/tilemap_bunker.png"
const WALL_TEXTURE := "res://asset/images/environment/tilemap_bunker_collision.png"
const DOOR_TEXTURE := "res://asset/images/environment/bunker/bunker_door-sheet0.png"
const CRATE_TEXTURE := "res://asset/images/environment/bunker/bunker_crates-sheet0.png"
const BOX_TEXTURE := "res://asset/images/environment/bunker/bunker_lootbox.png"
const EXIT_TEXTURE := "res://asset/images/environment/bunker/bunker_exit-sheet0.png"
const ATLAS_COLUMNS := 5

var _errors := 0

func run() -> int:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SOURCE_PATH))
	if data.is_empty():
		return 1
	_import_pool()
	var shell := Node2D.new()
	shell.name = "Shell"
	_add(shell, _tile_layer("Floor", data.floor, FLOOR_TEXTURE, []))
	_add(shell, _tile_layer("Walls", data.walls, WALL_TEXTURE, data.wall_polygons))
	var heat := HeatSource.new()
	heat.name = "Heat"
	heat.kind = HeatSource.Kind.BUNKER
	heat.heat_value = 5.0
	heat.is_eave = true
	heat.provides_light = true
	var heat_shape := CollisionShape2D.new()
	heat_shape.name = "Shape"
	var rect := RectangleShape2D.new()
	rect.size = Vector2(data.floor.width * data.floor.tile_size[0], data.floor.height * data.floor.tile_size[1])
	heat_shape.shape = rect
	heat_shape.position = rect.size * 0.5
	_add(heat, heat_shape)
	_add(shell, heat)
	_save_scene(shell, SHELL_PATH)
	shell.free()
	for layout: Dictionary in data.layouts:
		var scene := _layout_scene(layout, data)
		_save_scene(scene, SCENE_PATHS[layout.depth - 1])
		scene.free()
	print("BUNKER_IMPORTED scenes=%d tile_bounds=%dx%d errors=%d" % [SCENE_PATHS.size() + 1, data.floor.width, data.floor.height, _errors])
	return 0 if _errors == 0 else 1

func _import_pool() -> void:
	var mapping := Source.read_mapping()
	var diagnostics := {}
	var generated := Source.build_table(mapping, diagnostics)
	if not diagnostics.errors.is_empty():
		for error in diagnostics.errors:
			push_error(error)
		_errors += diagnostics.errors.size()
		return
	var pool: LootPool = generated.pools[LootTable.BUNKER_SPECIAL]
	var path := "res://loot/pools/bunker_special.tres"
	if Source.save_generated(pool, path) != OK or Source.annotate_item_lists(path, mapping) != OK:
		_errors += 1
		return
	pool.take_over_path(path)
	var table := load("res://loot/loot_tables.tres") as LootTable
	table.pools[LootTable.BUNKER_SPECIAL] = pool
	if Source.save_generated(table, "res://loot/loot_tables.tres") != OK:
		_errors += 1
	print("BUNKER_SPECIAL_POOL bundles=%d choices=%d item_entries=%d existing_pools_retained=true" % [pool.bundles.size(), pool.bundle_choices.size(), pool.weighted_item_ids.size()])

func _tile_layer(node_name: String, data: Dictionary, texture_path: String, polygons: Array) -> TileMapLayer:
	var layer := TileMapLayer.new()
	layer.name = node_name
	layer.visible = polygons.is_empty()
	layer.tile_set = TileSet.new()
	var tile_size := Vector2i(data.tile_size[0], data.tile_size[1])
	layer.tile_set.tile_size = tile_size
	if not polygons.is_empty():
		layer.tile_set.add_physics_layer()
		layer.tile_set.set_physics_layer_collision_layer(0, PhysicsLayers.WORLD)
		layer.tile_set.set_physics_layer_collision_mask(0, 0)
	var source := TileSetAtlasSource.new()
	source.texture = load(texture_path)
	source.texture_region_size = tile_size
	layer.tile_set.add_source(source, 0)
	var size := source.get_atlas_grid_size()
	for y in size.y:
		for x in size.x:
			var coord := Vector2i(x, y)
			source.create_tile(coord)
			if polygons.is_empty():
				continue
			var polygon := PackedVector2Array()
			var raw: Variant = polygons[y * ATLAS_COLUMNS + x]
			if raw == null:
				polygon = _rectangle(Vector2(tile_size), -Vector2(tile_size) * 0.5)
			else:
				for index in range(0, raw.size(), 2):
					polygon.append((Vector2(raw[index], raw[index + 1]) - Vector2.ONE * 0.5) * Vector2(tile_size))
			var tile := source.get_tile_data(coord, 0)
			tile.set_collision_polygons_count(0, 1)
			tile.set_collision_polygon_points(0, 0, polygon)
	for index in data.cells.size():
		var tile: int = data.cells[index]
		if tile < 0:
			continue
		if tile >= size.x * size.y:
			push_error("地堡瓦片索引超出当前图集")
			_errors += 1
			continue
		layer.set_cell(Vector2i(index % int(data.width), index / int(data.width)), 0, Vector2i(tile % ATLAS_COLUMNS, tile / ATLAS_COLUMNS))
	return layer

func _layout_scene(layout: Dictionary, data: Dictionary) -> Node2D:
	var scene := Node2D.new()
	scene.name = "BunkerWorld"
	scene.y_sort_enabled = true
	scene.set_script(load("res://bunker/bunker_world.gd"))
	scene.set("depth", int(layout.depth))
	var shell := load(SHELL_PATH).instantiate() as Node2D
	_add(scene, shell)
	for node_name in ["Entities", "Doors", "Crates", "Boxes", "ZedPoints"]:
		var branch := Node2D.new()
		branch.name = node_name
		branch.y_sort_enabled = node_name != "ZedPoints"
		_add(scene, branch)
	var entities := scene.get_node("Entities") as Node2D
	entities.add_to_group(&"entities_root", true)
	var loot := LootService.new()
	loot.name = "LootSystem"
	_add(scene, loot)
	var spawner := CreatureSpawner.new()
	spawner.name = "CreatureSpawner"
	_add(scene, spawner)
	for index in layout.doors.size():
		var entry: Dictionary = layout.doors[index]
		var door := StaticBody2D.new()
		door.name = "Door%d" % index
		door.collision_layer = PhysicsLayers.WORLD
		door.collision_mask = 0
		door.set_script(load("res://bunker/bunker_door.gd"))
		door.set("locked", entry.locked)
		var frame: Dictionary = data.sprites.doors[entry.frame]
		_add(door, _sprite(frame, DOOR_TEXTURE))
		var shape := CollisionPolygon2D.new()
		shape.name = "Shape"
		shape.polygon = _polygon(frame)
		_add(door, shape)
		var contact := Area2D.new()
		contact.name = "Contact"
		contact.collision_layer = 0
		contact.collision_mask = PhysicsLayers.PLAYER_SENSOR
		contact.monitorable = false
		var contact_shape := CollisionPolygon2D.new()
		contact_shape.name = "Shape"
		contact_shape.polygon = shape.polygon
		_add(contact, contact_shape)
		_add(door, contact)
		var sound := AudioStreamPlayer2D.new()
		sound.name = "Sound"
		sound.stream = load("res://asset/media/environment/bunker_door.ogg")
		_add(door, sound)
		_add(scene.get_node("Doors"), door)
		door.position = Vector2(entry.position[0], entry.position[1])
	for index in layout.crates.size():
		var entry: Dictionary = layout.crates[index]
		var crate := StaticBody2D.new()
		crate.name = "Crate%d" % index
		crate.collision_layer = PhysicsLayers.WORLD
		crate.collision_mask = 0
		var frames: Array[Texture2D] = []
		var offsets: Array[Vector2] = []
		var polygons: Array[PackedVector2Array] = []
		for frame: Dictionary in data.sprites.crates:
			frames.append(_texture(frame, CRATE_TEXTURE))
			offsets.append(Vector2(frame.offset[0], frame.offset[1]))
			polygons.append(_polygon(frame))
		crate.set_meta(&"frames", frames)
		crate.set_meta(&"offsets", offsets)
		crate.set_meta(&"polygons", polygons)
		_add(crate, _sprite(data.sprites.crates[0], CRATE_TEXTURE))
		var shape := CollisionPolygon2D.new()
		shape.name = "Shape"
		shape.polygon = polygons[0]
		_add(crate, shape)
		_add(scene.get_node("Crates"), crate)
		crate.position = Vector2(entry.position[0], entry.position[1])
	for index in layout.boxes.size():
		var entry: Dictionary = layout.boxes[index]
		var box := Area2D.new()
		box.name = "Box%d" % index
		box.set_script(load("res://bunker/bunker_lootbox.gd"))
		box.collision_layer = 0
		box.collision_mask = PhysicsLayers.PLAYER_SENSOR
		box.monitorable = false
		box.set("pool_key", StringName(entry.pool))
		box.set("closed_texture", _texture(data.sprites.boxes[0], BOX_TEXTURE))
		box.set("opened_texture", _texture(data.sprites.boxes[1], BOX_TEXTURE))
		var sprite := Sprite2D.new()
		sprite.name = "Sprite"
		sprite.texture = box.get("closed_texture")
		_add(box, sprite)
		var shape := CollisionShape2D.new()
		shape.name = "Shape"
		var rect := RectangleShape2D.new()
		rect.size = Vector2(24, 16)
		shape.shape = rect
		_add(box, shape)
		_add(scene.get_node("Boxes"), box)
		box.position = Vector2(entry.position[0], entry.position[1])
	for index in layout.spawn_points.size():
		var point := Marker2D.new()
		point.name = "Point%d" % index
		_add(scene.get_node("ZedPoints"), point)
		var pos: Array = layout.spawn_points[index].position
		point.position = Vector2(pos[0], pos[1])
	var spawn := Marker2D.new()
	spawn.name = "PlayerSpawn"
	spawn.position = Vector2(data.spawn_position[0], data.spawn_position[1])
	_add(scene, spawn)
	var exit := Node2D.new()
	exit.name = "Exit"
	exit.position = Vector2(data.exit_position[0], data.exit_position[1])
	_add(exit, _sprite(data.sprites.exit[0], EXIT_TEXTURE))
	_add(scene, exit)
	return scene

func _sprite(frame: Dictionary, path: String) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.name = "Sprite"
	sprite.centered = false
	sprite.texture = _texture(frame, path)
	sprite.position = Vector2(frame.offset[0], frame.offset[1])
	return sprite

func _texture(frame: Dictionary, path: String) -> AtlasTexture:
	var texture := AtlasTexture.new()
	texture.atlas = load(path)
	texture.region = Rect2(frame.region[0], frame.region[1], frame.region[2], frame.region[3])
	return texture

func _polygon(frame: Dictionary) -> PackedVector2Array:
	var size := Vector2(frame.region[2], frame.region[3])
	if frame.polygon.is_empty():
		return _rectangle(size, Vector2(frame.offset[0], frame.offset[1]))
	var result := PackedVector2Array()
	for index in range(0, frame.polygon.size(), 2):
		result.append(Vector2(frame.polygon[index], frame.polygon[index + 1]) * size)
	return result

func _rectangle(size: Vector2, offset: Vector2) -> PackedVector2Array:
	return PackedVector2Array([offset, offset + Vector2(size.x, 0), offset + size, offset + Vector2(0, size.y)])

func _add(parent: Node, child: Node) -> void:
	parent.add_child(child)

func _own(parent: Node, scene: Node) -> void:
	for child in parent.get_children():
		child.owner = scene
		if child.scene_file_path.is_empty() and not child is LootService:
			_own(child, scene)

func _save_scene(root: Node, path: String) -> void:
	_own(root, root)
	if FileAccess.file_exists(path):
		var old_root := (load(path) as PackedScene).instantiate()
		_preserve_node_resources(root, old_root)
		old_root.free()
	var packed := PackedScene.new()
	if packed.pack(root) != OK:
		_errors += 1
		return
	var previous := FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	if Source.save_generated(packed, path, false) != OK:
		_errors += 1
		return
	# Node identities are assigned during packing; regenerated nodes retain identities by scene path.
	var headers := RegEx.new()
	headers.compile("(?m)^\\[node [^\\n]*\\]$")
	var identities := RegEx.new()
	identities.compile("unique_id=([0-9]+)")
	var old_ids: Dictionary[String, String] = {}
	for header in headers.search_all(previous):
		var identity := identities.search(header.get_string())
		if identity != null:
			old_ids[_node_path(header.get_string())] = identity.get_string()
	var text := FileAccess.get_file_as_string(path)
	for header in headers.search_all(text):
		var node_path := _node_path(header.get_string())
		var identity := identities.search(header.get_string())
		if identity != null and old_ids.has(node_path):
			text = text.replace(header.get_string(), header.get_string().replace(identity.get_string(), old_ids[node_path]))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null or not file.store_string(text):
		_errors += 1

func _preserve_node_resources(node: Node, previous: Node) -> void:
	for property in node.get_property_list():
		if property.usage & PROPERTY_USAGE_STORAGE and property.name != "script":
			Source._preserve_resource_ids(node.get(property.name), previous.get(property.name))
	for child in node.get_children():
		var old_child := previous.get_node_or_null(NodePath(child.name))
		if old_child != null:
			_preserve_node_resources(child, old_child)

func _node_path(header: String) -> String:
	var names := RegEx.new()
	names.compile("name=\"([^\"]+)\"")
	var parents := RegEx.new()
	parents.compile("parent=\"([^\"]+)\"")
	var parent := parents.search(header)
	if parent == null:
		return "."
	var node_name := names.search(header).get_string(1)
	return node_name if parent.get_string(1) == "." else parent.get_string(1) + "/" + node_name
