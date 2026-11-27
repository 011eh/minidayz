extends SceneTree

const Source = preload("res://dev_res/verify/loot_source_data.gd")
const Support = preload("res://dev_res/verify/verify_support.gd")
const POINT_SCENE := "res://loot/loot_point.tscn"
const POINT_SCRIPT := "res://loot/loot_point.gd"
const SEARCH_SCRIPT := "res://environment/objects/searchable_interaction.gd"
const BUILDING_ROOT := "res://environment/building/"
const OBJECT_ROOT := "res://environment/objects/"
const ORIGINAL_MAP := Source.ORIGINAL_ROOT + "map_generation.decoded.txt"
const ORIGINAL_MAP_FILENAME := "map_generation.decoded.txt"
const ORIGINAL_EVENTS_FILENAME := "game_events.decoded.txt"
const ORIGINAL_OBJECT_ANIMATIONS := 7
const ORIGINAL_ANIMATION_FRAMES := 7
const ORIGINAL_FRAME_IMAGE_PATH := 0
const ORIGINAL_FRAME_WIDTH := 4
const ORIGINAL_FRAME_HEIGHT := 5
const ORIGINAL_FRAME_ORIGIN_X := 7
const ORIGINAL_FRAME_ORIGIN_Y := 8
const ORIGINAL_FRAME_IMAGE_POINTS := 9
const ORIGINAL_IMAGE_POINT_NAME := 0
const ORIGINAL_IMAGE_POINT_X := 1
const ORIGINAL_IMAGE_POINT_Y := 2
const ORIGINAL_PRIMARY_FRAME := 0
const ORIGINAL_ORIGIN_POINT_INDEX := 0
const ORIGINAL_BUILDING_POINTS_START_LINE := 5198
const ORIGINAL_BUILDING_POINTS_END_LINE := 6119
const HELICOPTER_IMAGE_TOP_LEFT := Vector2(-103, -113)
const ORIGINAL_HUNTER_INTERIOR := 696
const ORIGINAL_DEER_STAND := 298
const ORIGINAL_HELICOPTER_WRECK := 237
const ORIGINAL_ARMORED_WRECK := 434
const ORIGINAL_CAR_SEARCH_AREA := 232
const ORIGINAL_RED_CAR := 203
const ORIGINAL_BLUE_CAR := 204
const ORIGINAL_GRAY_CAR := 205
const ORIGINAL_POLICE_CAR := 181
const ORIGINAL_RED_VERTICAL_CAR := 476
const ORIGINAL_BLUE_VERTICAL_CAR := 480
const ORIGINAL_GRAY_VERTICAL_CAR := 478
const ORIGINAL_GREEN_VERTICAL_CAR := 479
const ORIGINAL_VERTICAL_POLICE_CAR := 477
const ORIGINAL_RED_VAN := 228
const ORIGINAL_BLUE_VAN := 230
const ORIGINAL_BLACK_VAN := 229
const ORIGINAL_RED_HATCHBACK := 858
const ORIGINAL_GRAY_HATCHBACK := 857
const ORIGINAL_WHITE_HATCHBACK := 859
const ORIGINAL_CAR_SEARCH_ANCHOR := "1"
const ORIGINAL_DEER_STAND_DROP_POINT := "1"
const ORIGINAL_ARMORED_DROP_POINTS := ["1", "2", "3"]
const ORIGINAL_HELICOPTER_DROP_POINTS := ["3", "4", "5"]
const ORIGINAL_HUNTER_WEAPON_POINT := "spawn1"
const ORIGINAL_HUNTER_SUPPLIES_POINT := "spawn2"
const ORIGINAL_HUNTER_MEAT_POINT := "spawn3"
const DEER_STAND_DROP_Y_OFFSET := 15.0
enum OriginalWreckFrame { HORIZONTAL, VERTICAL }

var _manifest: PackedStringArray = ["scene,point_name,x,y,pool_id,pool_name,requires_search,original_object,source_line,source_file,periodic_respawn"]
var _errors := 0
var _point_uid := ""
var _log := Support.EngineLog.new()
var _new_node_ids: PackedInt64Array = []
var _source_lines: Dictionary[String, PackedStringArray] = {}

func _initialize() -> void:
	OS.add_logger(_log)
	call_deferred("_run")

func _run() -> void:
	_new_node_ids = _generate_node_ids(300)
	if not FileAccess.file_exists(POINT_SCENE):
		var point := LootPoint.new()
		point.name = "LootPoint"
		var scene := PackedScene.new()
		if scene.pack(point) != OK or Source.save_generated(scene, POINT_SCENE) != OK:
			_errors += 1
		point.free()
	_point_uid = Source._regex("uid=\"([^\"]+)\"").search(FileAccess.get_file_as_string(POINT_SCENE)).get_string(1)
	var entries := _building_entries()
	for file in DirAccess.get_files_at(BUILDING_ROOT):
		if not file.ends_with(".tscn") or file in ["building.tscn", "door.tscn", "door_double.tscn"]:
			continue
		_building(BUILDING_ROOT + file, entries)
	_vehicle_base()
	_vehicles()
	_outdoor_points()
	_tree_yields()
	var manifest := FileAccess.open("res://dev_res/data/loot_anchors.csv", FileAccess.WRITE)
	manifest.store_string("\n".join(_manifest) + "\n")
	for event in _log.take_events():
		print("ERROR ENGINE " + event.message)
		_errors += 1
	print("LOOT_SCENES points=%d errors=%d manifest=res://dev_res/data/loot_anchors.csv" % [_manifest.size() - 1, _errors])
	OS.remove_logger(_log)
	quit(1 if _errors > 0 else 0)

func _building_entries() -> Dictionary:
	var entries := {}
	var lines := FileAccess.get_file_as_string(ORIGINAL_MAP).split("\n")
	var spawn_regex := Source._regex("(t[0-9]+).Sprite:act.Spawn\\(" + Source.ORIGINAL_LOOT_POINT + ", \"[^\"]+\", (.+)\\)")
	var pool_regex := Source._regex("SetInstanceVar\\(iv\\[%d\\], ([0-9]+)\\)" % Source.ORIGINAL_LOOT_POOL_VARIABLE)
	for index in range(ORIGINAL_BUILDING_POINTS_START_LINE - 1, ORIGINAL_BUILDING_POINTS_END_LINE):
		var spawn := spawn_regex.search(lines[index])
		if spawn == null:
			continue
		var object_id := spawn.get_string(1).trim_prefix("t").to_int()
		var pool := pool_regex.search(lines[index + 1])
		if pool == null:
			pool = pool_regex.search(lines[index + 2])
		if pool == null:
			_errors += 1
			continue
		if not entries.has(object_id):
			entries[object_id] = []
		entries[object_id].append({"point": spawn.get_string(2).replace("\"", ""), "pool": pool.get_string(1).to_int(), "line": index + 1,
			"source_file": ORIGINAL_MAP_FILENAME})
	entries[ORIGINAL_HUNTER_INTERIOR] = [
		{"point": ORIGINAL_HUNTER_WEAPON_POINT, "pool": Source.LegacyPool.HUNTER_WEAPONS, "line": 8187, "source_file": ORIGINAL_EVENTS_FILENAME},
		{"point": ORIGINAL_HUNTER_SUPPLIES_POINT, "pool": Source.LegacyPool.HUNTER_SUPPLIES, "line": 8188, "source_file": ORIGINAL_EVENTS_FILENAME},
		{"point": ORIGINAL_HUNTER_MEAT_POINT, "pool": Source.LegacyPool.HUNTER_MEAT, "line": 8189, "source_file": ORIGINAL_EVENTS_FILENAME}]
	return entries

func _spawn_source_line(path: String, original_object_id: int, target_identifier: String, selector: String, object_name: String) -> int:
	if not _source_lines.has(path):
		_source_lines[path] = FileAccess.get_file_as_string(path).split("\n")
	var lines := _source_lines[path]
	var marker := "t%d.Sprite:act.Spawn(%s," % [original_object_id, target_identifier]
	for index in range(lines.size()):
		if marker in lines[index] and lines[index].strip_edges().ends_with(", %s)" % selector):
			return index + 1
	_errors += 1
	var target_name := "战利品点" if target_identifier == Source.ORIGINAL_LOOT_POINT else "车辆搜索区域" if target_identifier == "t%d" % ORIGINAL_CAR_SEARCH_AREA else "含义尚未识别的对象"
	print("ERROR 找不到锚点创建来源：%s，%s（数据对象 t%d），目标%s（导入标识 %s），掉落图像点选择器 %s" % [path, object_name, original_object_id, target_name, target_identifier, selector])
	return 0

func _frames(object_id: int) -> Array:
	var object: Array = JSON.parse_string(FileAccess.get_file_as_string(Source.ORIGINAL_ROOT + "objects/object_%03d.json" % object_id))
	var result := []
	for animation in object[ORIGINAL_OBJECT_ANIMATIONS]:
		for frame in animation[ORIGINAL_ANIMATION_FRAMES]:
			result.append(frame)
	return result

func _point_pixel(frame: Array, selector: String) -> Vector2:
	var point: Array = []
	if selector.is_valid_int():
		if selector.to_int() <= ORIGINAL_ORIGIN_POINT_INDEX or selector.to_int() > frame[ORIGINAL_FRAME_IMAGE_POINTS].size():
			return Vector2(float(frame[ORIGINAL_FRAME_WIDTH]) * float(frame[ORIGINAL_FRAME_ORIGIN_X]), float(frame[ORIGINAL_FRAME_HEIGHT]) * float(frame[ORIGINAL_FRAME_ORIGIN_Y])).round()
		point = frame[ORIGINAL_FRAME_IMAGE_POINTS][selector.to_int() - 1]
	else:
		for entry in frame[ORIGINAL_FRAME_IMAGE_POINTS]:
			if entry[ORIGINAL_IMAGE_POINT_NAME] == selector:
				point = entry
				break
	if point.is_empty():
		_errors += 1
		return Vector2.ZERO
	return Vector2(float(frame[ORIGINAL_FRAME_WIDTH]) * float(point[ORIGINAL_IMAGE_POINT_X]), float(frame[ORIGINAL_FRAME_HEIGHT]) * float(point[ORIGINAL_IMAGE_POINT_Y])).round()

func _sprite_point(sprite: Sprite2D, frame: Array, selector: String) -> Vector2:
	return sprite.transform * (sprite.get_rect().position + _point_pixel(frame, selector))

func _building(path: String, entries: Dictionary) -> void:
	var scene := load(path) as PackedScene
	var instance := scene.instantiate()
	var inside := instance.get_node_or_null(^"Inside") as Sprite2D
	var found := false
	var points: Array[Dictionary] = []
	if inside != null and inside.texture != null:
		var inside_path := inside.texture.resource_path
		var atlas_offset := Vector2.ZERO
		if inside.texture is AtlasTexture:
			inside_path = inside.texture.atlas.resource_path
			atlas_offset = inside.texture.region.position
		for object_id in entries:
			for frame in _frames(object_id):
				if String(frame[ORIGINAL_FRAME_IMAGE_PATH]).get_file() != inside_path.get_file():
					continue
				for entry in entries[object_id]:
					points.append({"position": _sprite_point(inside, frame, entry.point) - inside.transform.basis_xform(atlas_offset), "pool": entry.pool,
						"original": "%s室内（数据对象 t%d）" % [path.get_file().get_basename(), object_id], "line": entry.line, "source_file": entry.source_file})
				found = true
				break
			if found:
				break
	if found:
		_write_points(path, points, false, 0.0)
	else:
		print("NO_ORIGINAL_POINTS scene=" + path)
	instance.free()

func _add_external(text: String, path: String, type: String, id: String, uid: String = "") -> String:
	if ("path=\"" + path + "\"") in text:
		return text
	if uid.is_empty():
		uid = ResourceUID.id_to_text(ResourceLoader.get_resource_uid(path))
	var definition := "[ext_resource type=\"%s\" uid=\"%s\" path=\"%s\" id=\"%s\"]\n" % [type, uid, path, id]
	var insert_at := text.find("[sub_resource")
	if insert_at < 0:
		insert_at = text.find("[node ")
	return text.insert(insert_at, definition + "\n")

func _append_nodes(text: String, nodes: String) -> String:
	for header in Source._regex("(?m)^\\[node [^\\n]+\\]$").search_all(nodes):
		if not "unique_id=" in header.get_string() and ("type=" in header.get_string() or "instance=" in header.get_string()):
			var with_id := header.get_string().trim_suffix("]") + " unique_id=%d]" % _new_node_ids[-1]
			_new_node_ids.resize(_new_node_ids.size() - 1)
			nodes = nodes.replace(header.get_string(), with_id)
	var editables := text.find("[editable path=")
	return text.insert(editables, nodes + "\n") if editables >= 0 else text.strip_edges(false, true) + "\n\n" + nodes

func _generate_node_ids(count: int) -> PackedInt64Array:
	DirAccess.make_dir_recursive_absolute("res://dev_res/verify/out/loot")
	var holder := Node2D.new()
	for index in range(count):
		var child := Node2D.new()
		child.name = "GeneratedNode%d" % index
		holder.add_child(child)
		child.owner = holder
	var packed := PackedScene.new()
	packed.pack(holder)
	var path := "res://dev_res/verify/out/loot/generated_node_ids.tscn"
	ResourceSaver.save(packed, path)
	holder.free()
	var ids := PackedInt64Array()
	for value in Source._regex("unique_id=([0-9]+)").search_all(FileAccess.get_file_as_string(path)):
		ids.append(value.get_string(1).to_int())
	var file := FileAccess.open("res://dev_res/verify/out/loot/generated_node_ids.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(Array(ids)))
	return ids

func _write_points(path: String, points: Array[Dictionary], searched: bool, radius: float) -> void:
	var text := FileAccess.get_file_as_string(path).replace("\r\n", "\n")
	var changed := false
	if not "path=\"res://loot/loot_point.tscn\"" in text:
		text = _add_external(text, POINT_SCENE, "PackedScene", "loot_point", _point_uid)
		var nodes := "[node name=\"LootAnchors\" type=\"Node2D\" parent=\".\"]\n\n"
		for index in range(points.size()):
			var point: Dictionary = points[index]
			text = _pool_external(text, point.pool)
			nodes += "[node name=\"LootPoint%d\" parent=\"LootAnchors\" node_paths=PackedStringArray(\"container\") instance=ExtResource(\"loot_point\")]\n" % (index + 1)
			nodes += "container = NodePath(\"../..\")\nposition = Vector2(%s, %s)\npool = ExtResource(\"loot_pool_%s\")\nspawn_radius = %s\nrequires_search = %s\n\n" % [
				point.position.x, point.position.y, Source.key_for_legacy_pool(point.pool), radius, "true" if searched else "false"]
		text = _append_nodes(text, nodes)
		changed = true
	for index in range(points.size()):
		var point: Dictionary = points[index]
		var periodic: bool = point.pool not in [Source.LegacyPool.HUNTER_WEAPONS, Source.LegacyPool.HUNTER_SUPPLIES, Source.LegacyPool.HUNTER_MEAT]
		if not periodic:
			var header := Source._regex("(?m)^\\[node name=\"LootPoint%d\" parent=\"LootAnchors\"[^\\n]*\\]$" % (index + 1)).search(text)
			if header == null:
				_errors += 1
			else:
				var next_node := text.find("[node ", header.get_end())
				var block := text.substr(header.get_start(), (next_node if next_node >= 0 else text.length()) - header.get_start())
				if not "periodic_respawn = false" in block:
					text = text.insert(header.get_end(), "\nperiodic_respawn = false")
					changed = true
		_manifest.append("%s,LootPoint%d,%s,%s,%d,%s,%s,%s,%s,%s,%s" % [path, index + 1, point.position.x, point.position.y,
			point.pool, Source.LegacyPool.find_key(point.pool), searched, point.original, point.line, point.source_file, periodic])
	if changed:
		_save_text(path, text)
	print("LOOT_ANCHORS scene=%s points=%d" % [path, points.size()])

func _save_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file.store_string(text.strip_edges(false, true) + "\n"):
		_errors += 1
	file.close()

func _vehicle_base() -> void:
	var path := OBJECT_ROOT + "vehicle.tscn"
	var text := FileAccess.get_file_as_string(path).replace("\r\n", "\n")
	if not "path=\"res://loot/loot_point.tscn\"" in text:
		text = _add_external(text, POINT_SCENE, "PackedScene", "loot_point", _point_uid)
		text = _add_external(text, SEARCH_SCRIPT, "Script", "loot_search")
		text = text.insert(text.find("[node "), "[sub_resource type=\"CircleShape2D\" id=\"loot_search_shape\"]\nradius = 20.0\n\n")
		text = _pool_external(text, Source.LegacyPool.VEHICLE_CIVILIAN)
		text = _append_nodes(text, "[node name=\"LootPoint\" parent=\"LootAnchors\" node_paths=PackedStringArray(\"container\") instance=ExtResource(\"loot_point\")]\ncontainer = NodePath(\"../..\")\nrequires_search = true\nspawn_radius = 4.0\npool = ExtResource(\"loot_pool_vehicle_civilian\")\n\n" +
			"[node name=\"InteractionArea\" type=\"Area2D\" parent=\".\"]\ncollision_layer = 1\ncollision_mask = 0\nscript = ExtResource(\"loot_search\")\n\n" +
			"[node name=\"CollisionShape2D\" type=\"CollisionShape2D\" parent=\"InteractionArea\"]\nshape = SubResource(\"loot_search_shape\")\n")
		_save_text(path, text)

func _vehicles() -> void:
	var loot_positions := {
		"car_regular": [Vector2(-64.5, 2), Vector2(-64.5, 2), Vector2(-63.5, 1), Vector2(-64.5, 6)],
		"car_regular_vert": [Vector2(-5.5, -47.7), Vector2(-5.5, -47.2), Vector2(-5.5, -46.7), Vector2(-5.5, -46.2)],
		"car_police_vert": [Vector2(1.5, -49)],
		"car_van": [Vector2(-58, 16.5), Vector2(-58, 16.5), Vector2(-58, 17.5)],
		"car_hatch": [Vector2(-50.5, 2.5), Vector2(-50.5, 2.5), Vector2(-50.5, 2.5)],
	}
	var search_offsets := {
		"car_regular": [Vector2(28, -9.5), Vector2(28, -9.5), Vector2(28, -9.5), Vector2(28, -14.5)],
		"car_regular_vert": [Vector2(0, 16.5), Vector2(0, 16.5), Vector2(0, 16.5), Vector2(0, 16.5)],
		"car_police_vert": [Vector2(0, 16.5)],
		"car_van": [Vector2(21.5, -19.5), Vector2(21.5, -19.5), Vector2(21.5, -19.5)],
		"car_hatch": [Vector2(25.5, -11), Vector2(25.5, -11), Vector2(25.5, -11)],
	}
	var search_sizes := {
		"car_regular": [Vector2(32, 32), Vector2(32, 32), Vector2(32, 32), Vector2(26, 29)],
		"car_regular_vert": [Vector2(34, 22), Vector2(34, 22), Vector2(34, 22), Vector2(34, 22)],
		"car_police_vert": [Vector2(34, 22)],
		"car_van": [Vector2(16, 44), Vector2(16, 44), Vector2(16, 44)],
		"car_hatch": [Vector2(23, 34), Vector2(23, 34), Vector2(23, 34)],
	}
	var highlight_positions := {
		"car_regular": [Vector2(-48.5, -21), Vector2(-48.5, -21), Vector2(-47.5, -22), Vector2(-48.5, -22)],
		"car_regular_vert": [Vector2(-21.5, -37.7), Vector2(-21.5, -37.2), Vector2(-21.5, -36.7), Vector2(-21.5, -36.2)],
		"car_police_vert": [Vector2(-14.5, -39)],
		"car_van": [Vector2(-40, -23.5), Vector2(-40, -23.5), Vector2(-40, -22.5)],
		"car_hatch": [Vector2(-35.5, -22.5), Vector2(-35.5, -22.5), Vector2(-35.5, -22.5)],
	}
	var highlight_regions := {
		"car_regular": Rect2(8, 7, 24, 27), "car_regular_vert": Rect2(46, 14, 32, 13),
		"car_police_vert": Rect2(46, 14, 32, 13), "car_van": Rect2(17, 41, 7, 41),
		"car_hatch": Rect2(51, 48, 21, 28),
	}
	var vector_properties := {
		"search_offset": search_offsets, "search_size": search_sizes, "highlight_position": highlight_positions,
	}
	var definitions := [
		["car_regular", [ORIGINAL_RED_CAR, ORIGINAL_BLUE_CAR, ORIGINAL_GRAY_CAR, ORIGINAL_POLICE_CAR],
			Source.LegacyPool.VEHICLE_CIVILIAN],
		["car_regular_vert", [ORIGINAL_RED_VERTICAL_CAR, ORIGINAL_BLUE_VERTICAL_CAR, ORIGINAL_GRAY_VERTICAL_CAR, ORIGINAL_GREEN_VERTICAL_CAR],
			Source.LegacyPool.VEHICLE_CIVILIAN],
		["car_police_vert", [ORIGINAL_VERTICAL_POLICE_CAR], Source.LegacyPool.VEHICLE_POLICE],
		["car_van", [ORIGINAL_RED_VAN, ORIGINAL_BLUE_VAN, ORIGINAL_BLACK_VAN], Source.LegacyPool.VEHICLE_UTILITY],
		["car_hatch", [ORIGINAL_RED_HATCHBACK, ORIGINAL_GRAY_HATCHBACK, ORIGINAL_WHITE_HATCHBACK], Source.LegacyPool.VEHICLE_CIVILIAN],
	]
	for definition in definitions:
		var path: String = OBJECT_ROOT + definition[0] + ".tscn"
		var instance := (load(path) as PackedScene).instantiate()
		var anchors := instance.get_node(^"LootAnchors") as Node2D
		var positions := PackedVector2Array()
		var pools := PackedInt32Array()
		for index in range(definition[1].size()):
			positions.append(loot_positions[definition[0]][index] - anchors.position)
			pools.append(Source.LegacyPool.VEHICLE_POLICE if definition[0] == "car_regular" and index == 3 else definition[2])
		var text := FileAccess.get_file_as_string(path).replace("\r\n", "\n")
		if not "variants =" in text:
			text = _add_external(text, "res://environment/objects/vehicle_variant.gd", "Script", "vehicle_variant")
			var variants := PackedStringArray()
			for index in range(positions.size()):
				text = _pool_external(text, pools[index])
				var id := "Resource_" + Resource.generate_scene_unique_id()
				var sub := "[sub_resource type=\"Resource\" id=\"%s\"]\nscript = ExtResource(\"vehicle_variant\")\ndisplay_name = \"%s variant %d\"\nsprite_row = %d\nloot_position = Vector2(%s, %s)\nloot_pool = ExtResource(\"loot_pool_%s\")\n\n" % [
					id, definition[0], index + 1, index, positions[index].x, positions[index].y, Source.key_for_legacy_pool(pools[index])]
				for property in vector_properties:
					var value: Vector2 = vector_properties[property][definition[0]][index]
					sub += "%s = Vector2(%s, %s)\n" % [property, value.x, value.y]
				var region: Rect2 = highlight_regions[definition[0]]
				sub += "highlight_region = Rect2(%s, %s, %s, %s)\n\n" % [region.position.x, region.position.y, region.size.x, region.size.y]
				text = text.insert(text.find("[node "), sub)
				variants.append("SubResource(\"%s\")" % id)
			var header_end := text.find("\n", text.find("[node "))
			text = text.insert(header_end, "\nvariants = Array[ExtResource(\"vehicle_variant\")]([%s])" % ", ".join(variants))
			_save_text(path, text)
		for index in range(positions.size()):
			var source_line := _spawn_source_line(ORIGINAL_MAP, definition[1][index], "t%d" % ORIGINAL_CAR_SEARCH_AREA, ORIGINAL_CAR_SEARCH_ANCHOR, "车体")
			_manifest.append("%s,LootPoint_color_%d,%s,%s,%d,%s,true,车体（数据对象 t%d）与车辆搜索区域（数据对象 t%d）,%d,%s,true" % [
				path, index, positions[index].x, positions[index].y, pools[index], Source.LegacyPool.find_key(pools[index]), definition[1][index], ORIGINAL_CAR_SEARCH_AREA,
				source_line, ORIGINAL_MAP_FILENAME])
		instance.free()
	for file in ["car_truck.tscn", "car_btr.tscn"]:
		var path: String = OBJECT_ROOT + file
		var text := FileAccess.get_file_as_string(path).replace("\r\n", "\n")
		if not "auto_register = false" in text:
			text = _append_nodes(text, "[node name=\"LootPoint\" parent=\"LootAnchors\"]\nauto_register = false\n\n[node name=\"InteractionArea\" parent=\".\"]\nenabled = false\n\n")
			_save_text(path, text)

func _outdoor_points() -> void:
	for definition in [["hammer_crash_h", ORIGINAL_ARMORED_WRECK, OriginalWreckFrame.HORIZONTAL, ORIGINAL_ARMORED_DROP_POINTS, Source.LegacyPool.ARMORY],
			["hammer_crash_v", ORIGINAL_ARMORED_WRECK, OriginalWreckFrame.VERTICAL, ORIGINAL_ARMORED_DROP_POINTS, Source.LegacyPool.ARMORY],
			["deer_stand", ORIGINAL_DEER_STAND, ORIGINAL_PRIMARY_FRAME, [ORIGINAL_DEER_STAND_DROP_POINT], Source.LegacyPool.HOUSEHOLD]]:
		var path: String = OBJECT_ROOT + definition[0] + ".tscn"
		var instance := (load(path) as PackedScene).instantiate()
		var sprite := instance.get_node(^"Sprite") as Sprite2D
		var frame: Array = _frames(definition[1])[definition[2]]
		var points: Array[Dictionary] = []
		for selector in definition[3]:
			var pos := _sprite_point(sprite, frame, selector)
			if definition[0] == "deer_stand":
				pos.y += float(frame[ORIGINAL_FRAME_HEIGHT]) / 2.0 + DEER_STAND_DROP_Y_OFFSET
			var object_name := "瞭望台" if definition[0] == "deer_stand" else "水平装甲车残骸" if definition[0] == "hammer_crash_h" else "竖直装甲车残骸"
			var source_file := ORIGINAL_MAP_FILENAME if definition[0] == "deer_stand" else ORIGINAL_EVENTS_FILENAME
			points.append({"position": pos.round(), "pool": definition[4], "original": "%s（数据对象 t%d）" % [object_name, definition[1]],
				"line": _spawn_source_line(Source.ORIGINAL_ROOT + source_file, definition[1], Source.ORIGINAL_LOOT_POINT, selector, object_name), "source_file": source_file})
		_write_points(path, points, false, 4.0)
		instance.free()
	var heli_frame: Array = _frames(ORIGINAL_HELICOPTER_WRECK)[ORIGINAL_PRIMARY_FRAME]
	var heli_points: Array[Dictionary] = []
	# 残骸贴图拆成两块，完整原图的左上角仍为 (-103, -113)。
	for selector in ORIGINAL_HELICOPTER_DROP_POINTS:
		heli_points.append({"position": HELICOPTER_IMAGE_TOP_LEFT + _point_pixel(heli_frame, selector), "pool": Source.LegacyPool.RARE_MILITARY,
			"original": "直升机残骸（数据对象 t%d）" % ORIGINAL_HELICOPTER_WRECK,
			"line": _spawn_source_line(Source.ORIGINAL_EVENTS, ORIGINAL_HELICOPTER_WRECK, Source.ORIGINAL_LOOT_POINT, selector, "直升机残骸"), "source_file": ORIGINAL_EVENTS_FILENAME})
	_write_points(OBJECT_ROOT + "heli_crash.tscn", heli_points, false, 4.0)

func _tree_yields() -> void:
	for definition in [["tree_leaves_1", 1, 2, 0], ["tree_leaves_2", 1, 2, 1], ["tree_leaves_3", 2, 1, 0],
			["tree_leaves_4", 2, 2, 0], ["tree_pine_1", 2, 0, 0], ["tree_pine_2", 2, 0, 0]]:
		var path: String = OBJECT_ROOT + definition[0] + ".tscn"
		var text := FileAccess.get_file_as_string(path).replace("\r\n", "\n")
		if not "wood_piles =" in text:
			var root_header := Source._regex("(?m)^\\[node [^\\n]+instance=ExtResource\\([^\\n]+\\)\\]$").search(text)
			if root_header != null:
				text = text.insert(root_header.get_end(), "\nwood_piles = %d\nwood_stick_stacks = %d\nashwood_sticks = %d" % [definition[1], definition[2], definition[3]])
				_save_text(path, text)

func _pool_external(text: String, legacy_pool_id: int) -> String:
	var key := Source.key_for_legacy_pool(legacy_pool_id)
	return _add_external(text, "res://loot/pools/%s.tres" % key, "Resource", "loot_pool_%s" % key)
