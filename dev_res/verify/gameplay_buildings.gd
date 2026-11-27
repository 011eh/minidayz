extends Node

const Validation = preload("res://dev_res/verify/building_validation.gd")
const Support = preload("res://dev_res/verify/verify_support.gd")
const FIXTURE := "res://dev_res/verify/fixtures/building_geometry.json"

var _log: Support.EngineLog
var _host: Node2D
var _failed := false
var _name := ""
var _records: Dictionary

func run(args: Dictionary, engine_log: Support.EngineLog) -> Dictionary:
	_log = engine_log
	_records = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	var cases: Array[Dictionary] = []
	for file in _records:
		cases.append({"name": "geometry_" + file.get_basename(), "callback": _geometry.bind(file)})
		if _records[file].heat > 0:
			cases.append({"name": "foot_boundaries_" + file.get_basename(), "callback": _boundaries.bind(file)})
		for door in _records[file].doors:
			cases.append({"name": "door_" + file.get_basename() + "_" + door.name, "callback": _door.bind(file, door)})
	for variant in ["missing_interior", "disabled_interior", "missing_heat", "disabled_roof", "displaced_heat", "displaced_roof"]:
		cases.append({"name": "reject_" + variant, "callback": _reject.bind(variant)})
	cases.append({"name": "reject_same_bounds_non_rectangular_zones", "callback": _reject_diamonds})
	cases.append({"name": "reject_roof_in_polygon_wall_void", "callback": _reject_roof_in_wall_gap.bind("shed.tscn", Vector2(0, -46))})
	cases.append({"name": "reject_roof_between_separate_wall_shapes", "callback": _reject_roof_in_wall_gap.bind("militay_tent_east.tscn", Vector2(8.5, -22.5))})
	cases.append({"name": "multiple_sensors_and_reentry", "callback": _presence})
	cases.append({"name": "coincident_worlds_and_dynamic_wreck", "callback": _world_sensor_scope})
	cases.append({"name": "unscoped_players_are_ignored", "callback": _unscoped_player})
	cases.append({"name": "fire_station_doors_follow_occupied_rooms", "callback": _fire_station})
	cases.append({"name": "door_state_restore_is_silent", "callback": _door_restore})
	cases.append({"name": "template_paths_follow_authored_slot_names", "callback": _slot_paths})
	cases.append({"name": "template_paths_repeatable", "callback": _template_paths})
	cases.append({"name": "world_paths_repeatable", "callback": _world_paths})
	cases.append({"name": "door_editor_geometry_and_shared_resources", "callback": _door_geometry})
	var count := 0
	var failures := 0
	for entry in cases:
		if args.has("--case") and not args["--case"] in entry.name:
			continue
		_name = "buildings/" + entry.name
		_failed = false
		_host = Node2D.new()
		_host.name = &"BuildingFixture"
		_host.add_to_group(&"game_world")
		get_tree().root.add_child(_host)
		await entry.callback.call()
		_host.queue_free()
		await _frames(3)
		for event in _log.take_events():
			if event.type != Logger.ERROR_TYPE_WARNING:
				_check(false, "ENGINE " + event.message)
		count += 1
		failures += int(_failed)
		print("CASE=%s RESULT=%s" % [_name, "FAIL" if _failed else "PASS"])
	if count == 0:
		return {"cases": 0, "failed": 1}
	return {"cases": count, "failed": failures}

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		print("FAIL %s %s" % [_name, message])

func _frames(count: int = 3) -> void:
	for index in count:
		await get_tree().physics_frame
		await get_tree().create_timer(0.0, true, true, true).timeout

func _building(file: String) -> Building:
	var building: Building = load("res://environment/building/" + file).instantiate()
	building.position = Vector2(500, 500)
	_host.add_child(building)
	return building

func _player() -> Player:
	var player: Player = load("res://character/player/player.tscn").instantiate()
	_host.add_child(player)
	player.set_physics_process(false)
	player.status.set_physics_process(false)
	player.get_node("Camera2D").enabled = false
	return player

func _rect(data: Array) -> Rect2:
	return Rect2(data[0], data[1], data[2], data[3])

func _geometry(file: String) -> void:
	var building := _building(file)
	var record: Dictionary = _records[file]
	var errors := Validation.errors(building)
	_check(errors.is_empty(), "; ".join(errors))
	_check(building.footprint_rect().is_equal_approx(_rect(record.footprint)), "占地与独立几何表一致")
	_check(building.roof_zone.bounds_rect().is_equal_approx(_rect(record.roof)), "屋顶检测带与独立几何表一致")
	var roof_shape: CollisionShape2D = building.roof_zone.get_child(0)
	var roof_bounds: Rect2 = roof_shape.global_transform * roof_shape.shape.get_rect()
	roof_bounds.size += OriginRegion.SENSOR_EXTENT
	_check(roof_bounds.is_equal_approx(building.global_transform * _rect(record.roof)), "屋顶物理形状经脚下偏移修正后保持几何")
	_check(is_equal_approx(building.indoor_heat, record.heat), "热值与独立配置一致")
	_check(building.interior_zone.get_child_count() == record.interior.size(), "全部室内矩形均迁移")
	for index in record.interior.size():
		var interior: CollisionShape2D = building.interior_zone.get_child(index)
		var heat: CollisionShape2D = building.heat_source.get_child(index)
		var expected := building.global_transform * _rect(record.interior[index])
		_check((interior.global_transform * interior.shape.get_rect()).is_equal_approx(expected), "室内矩形准确")
		_check((heat.global_transform * heat.shape.get_rect()).is_equal_approx(expected), "暖区矩形准确")
		_check(interior.shape == heat.shape, "室内和热源共享编辑几何")
	_check(building.get_node("Inside/StaticBody2D").collision_mask == 0, "墙体无无用检测 mask")
	_check(building.y_sort_enabled, "建筑排序由场景配置")
	for point in [Vector2.ZERO, _rect(record.footprint).position, _rect(record.footprint).end + Vector2(5, 5)]:
		_check(building.footprint_contains(building.to_global(point), 4.0) == _rect(record.footprint).grow(4).has_point(point), "出生排除占地边界")

func _boundaries(file: String) -> void:
	var building := _building(file)
	var player := _player()
	var rects: Array = _records[file].interior
	_check(player.status.heat_probe.collision_layer == PhysicsLayers.PLAYER_SENSOR and player.status.heat_probe.monitorable,
		"实际玩家探测器可被建筑区域检测")
	for data in rects:
		var rect := _rect(data)
		var points: Array[Vector2] = [rect.get_center()]
		for axis in [Vector2.RIGHT, Vector2.DOWN]:
			for boundary in [rect.position, rect.end]:
				var edge := Vector2(boundary.x, rect.get_center().y) if axis == Vector2.RIGHT else Vector2(rect.get_center().x, boundary.y)
				for distance in [-0.25, 0.25, 1.75, 2.25]:
					points.append(edge + axis * distance)
		for point in points:
			var expected := false
			for other in rects:
				expected = expected or _rect(other).intersects(Rect2(point - Vector2(2, 2), Vector2(2, 2)))
			player.global_position = building.to_global(point)
			await _frames()
			_check(building.has_players_inside() == expected, "脚部门口 / 门外 / 四边室内判断 " + str(point))
			_check(player.status.heat_probe.is_under_eave() == expected, "脚下屋檐与室内使用同一几何 " + str(point))
			_check(is_equal_approx(building.get_node("Outside").self_modulate.a, 0.0) == expected, "室内屋顶隐藏与位置一致")
			for child in building.get_children():
				if child is Door:
					var faded := false
					for index in rects.size():
						var room_occupied := _rect(rects[index]).intersects(Rect2(point - Vector2(2, 2), Vector2(2, 2)))
						faded = faded or (room_occupied and _door_overlaps_room(building, child, index))
					var sprite := child.get_node("SortVisual/Sprite") as Sprite2D
					_check(is_equal_approx(sprite.self_modulate.a, 0.25 if faded else 1.0), "门贴图透明度与其暖区占用一致")

func _door_overlaps_room(building: Building, door: Door, index: int) -> bool:
	var room: CollisionShape2D = building.interior_zone.get_child(index)
	var room_rect: Rect2 = room.global_transform * room.shape.get_rect()
	var door_rect: Rect2 = door.global_transform * door.visual_rect()
	return room_rect.intersects(door_rect)

func _door(file: String, data: Dictionary) -> void:
	var building := _building(file)
	var door: Door = building.get_node(data.name)
	var doorway_player: Player
	if file == "military_shtab.tscn":
		doorway_player = _player()
		await _frames()
		_check(_shtab_crossing_blocked(building, door, doorway_player), "关闭门阻挡真实门洞")
		var authored_offset := door.leaf_offset
		door.leaf_offset = Vector2.ZERO
		await _frames()
		_check(not _shtab_crossing_blocked(building, door, doorway_player), "门扇移回图像锚点会漏掉真实门洞")
		door.leaf_offset = authored_offset
		await _frames()
	var leaves := door.get_node("StaticBody2D").get_children(true)
	_check(leaves.size() == data.leaves.size(), "门扇数保持")
	for index in leaves.size():
		var expected: Dictionary = data.leaves[index]
		_check(leaves[index].position.is_equal_approx(Vector2(expected.position[0], expected.position[1])) \
			and leaves[index].shape.a.is_equal_approx(Vector2(expected.a[0], expected.a[1])) \
			and leaves[index].shape.b.is_equal_approx(Vector2(expected.b[0], expected.b[1])), "门扇有效几何保持")
	var area: Area2D = door.get_node("InteractionArea")
	var capsule: CollisionShape2D = area.get_child(0, true)
	_check(area.position.is_equal_approx(Vector2(data.interaction_offset[0], data.interaction_offset[1])) \
		and is_equal_approx(capsule.shape.radius, data.interaction_radius) \
		and is_equal_approx(capsule.shape.height, data.interaction_length) \
		and is_equal_approx(capsule.rotation, data.interaction_rotation), "交互几何保持")
	var events: Array[bool] = []
	door.toggled.connect(func(value: bool) -> void: events.append(value))
	door.opened = true
	await _frames()
	var open_frame := 0 if door.opened_texture != null else 1
	_check(door.frame == open_frame and leaves.all(func(leaf: CollisionShape2D) -> bool: return leaf.disabled), "打开的门完全无碰撞")
	if doorway_player != null:
		_check(not _shtab_crossing_blocked(building, door, doorway_player), "打开门后真实门洞可通行")
	var sound := door.get_node_or_null("DoorSound") as AudioStreamPlayer2D
	var metal := file in ["fire_station.tscn", "garage_blue.tscn", "garage_brown.tscn"]
	_check(door.metal_sound == metal, "消防站和车库用金属音效")
	_check_door_sound(sound, "open_door_metal.ogg" if metal else "open_door.ogg", -5.0 if metal else 0.0)
	door.opened = true
	_check(events == [true], "重复赋值不重复通知")
	door.opened = false
	await _frames()
	_check(door.frame == 0 and leaves.all(func(leaf: CollisionShape2D) -> bool: return not leaf.disabled), "关闭恢复全部阻挡")
	_check(events == [true, false], "关闭通知一次")
	_check_door_sound(sound, "close_door_metal.ogg" if metal else "close_door.ogg", -5.0 if metal else 0.0)
	if doorway_player != null:
		_check(_shtab_crossing_blocked(building, door, doorway_player), "再次关闭阻挡真实门洞")

func _shtab_crossing_blocked(building: Building, door: Door, player: Player) -> bool:
	var from := player.global_transform
	var x := -83.0 if door.name == &"DoorLeft" else -25.0
	from.origin = building.to_global(Vector2(x, -26))
	return player.test_move(from, Vector2(0, 36), null, 0.08, true)

func _check_door_sound(sound: AudioStreamPlayer2D, file: String, db: float) -> void:
	var expected := load("res://asset/media/action/" + file) as AudioStreamOggVorbis
	var stream := sound.stream as AudioStreamOggVorbis if sound != null else null
	var packets_match := stream != null and stream.packet_sequence.get_packet_data() == expected.packet_sequence.get_packet_data()
	_check(packets_match, "实际播放资源为 " + file + " (path=%s, packets=%s)" % [
		stream.resource_path if stream != null else "<missing>", packets_match])
	_check(stream != null and sound.playing and not stream.loop, "单次播放 " + file)
	_check(sound != null and is_equal_approx(sound.volume_db, db), "音量匹配 " + file)

func _door_restore() -> void:
	var door: Door = load("res://environment/building/door_double.tscn").instantiate()
	var events: Array[bool] = []
	door.toggled.connect(func(value: bool) -> void: events.append(value))
	door.restore_opened(true)
	_host.add_child(door)
	await _frames()
	var leaves := door.get_node("StaticBody2D").get_children(true)
	_check(door.opened and door.frame == 1 and leaves.size() == 2 \
		and leaves.all(func(leaf: CollisionShape2D) -> bool: return leaf.disabled), "入树前恢复开门帧与无阻挡")
	_check(events.is_empty() and not door.has_node("DoorSound"), "入树前恢复无动作事件与声音")
	for opened in [false, true, true, false]:
		door.restore_opened(opened)
		await _frames()
		_check(door.opened == opened and door.frame == int(opened) \
			and leaves.all(func(leaf: CollisionShape2D) -> bool: return leaf.disabled == opened), "就绪后恢复开关帧和阻挡")
		_check(events.is_empty() and not door.has_node("DoorSound"), "就绪后恢复无动作事件与声音")
	door.opened = true
	await _frames()
	_check(events == [true], "恢复之后仍可正常开门")
	_check_door_sound(door.get_node_or_null("DoorSound") as AudioStreamPlayer2D, "open_door.ogg", 0.0)

func _reject(variant: String) -> void:
	var building := _building("village_yellow.tscn")
	match variant:
		"missing_interior": building.interior_zone.get_child(0).free()
		"disabled_interior": building.interior_zone.get_child(0).disabled = true
		"missing_heat": building.heat_source.get_child(0).free()
		"disabled_roof": building.roof_zone.get_child(0).disabled = true
		"displaced_heat": building.heat_source.get_child(0).position += Vector2(1000, 1000)
		"displaced_roof": building.roof_zone.get_child(0).position += Vector2(1000, 1000)
	_check(not Validation.errors(building).is_empty(), "实际缺失 / 错位区域反例必须失败")

func _reject_diamonds() -> void:
	var building := _building("village_yellow.tscn")
	var interior: CollisionShape2D = building.interior_zone.get_child(0)
	var heat: CollisionShape2D = building.heat_source.get_child(0)
	var roof: CollisionShape2D = building.roof_zone.get_child(0)
	var player := _player()
	var corner := _rect(_records["village_yellow.tscn"].interior[0]).position + Vector2(3, 3)
	player.global_position = building.to_global(corner)
	await _frames()
	_check(building.has_players_inside() and player.status.heat_probe.is_under_eave(), "有效矩形的角点检测到脚部")
	var diamond := _diamond(interior.shape.get_rect())
	interior.shape = diamond
	heat.shape = diamond
	roof.shape = _diamond(roof.shape.get_rect())
	await _frames()
	var errors := "; ".join(Validation.errors(building))
	for zone in ["InteriorZone", "HeatSource", "RoofZone"]:
		_check(errors.contains(zone + "/") and errors.contains("RectangleShape2D"), "拒绝该区域同外接矩形的菱形：" + zone)
	_check(not building.has_players_inside() and not player.status.heat_probe.is_under_eave(), "同外接矩形的菱形遗漏真实角点")

func _diamond(bounds: Rect2) -> ConvexPolygonShape2D:
	var center := bounds.get_center()
	var shape := ConvexPolygonShape2D.new()
	shape.points = PackedVector2Array([Vector2(center.x, bounds.position.y), Vector2(bounds.end.x, center.y), \
		Vector2(center.x, bounds.end.y), Vector2(bounds.position.x, center.y)])
	return shape

func _reject_roof_in_wall_gap(file: String, point: Vector2) -> void:
	var building := _building(file)
	var roof: CollisionShape2D = building.roof_zone.get_child(0)
	_check(Validation.errors(building).is_empty(), "未变更的建筑通过验证")
	var small_roof := RectangleShape2D.new()
	small_roof.size = Vector2(4, 4)
	roof.shape = small_roof
	roof.global_position = building.to_global(point)
	var errors := Validation.errors(building)
	_check(errors.size() == 1 and errors[0].contains("屋顶区域与全部墙体碰撞形状均不重叠"), "整体外接矩形之内的墙体空隙不能通过：" + str(errors))

func _presence() -> void:
	var building := _building("village_yellow.tscn")
	var first := _player()
	var second := _player()
	first.global_position = building.to_global(Vector2(0, -30))
	second.global_position = first.global_position
	await _frames()
	_check(building.has_players_inside(), "多个脚下探测器进入")
	first.free()
	_check(building.has_players_inside(), "一个玩家释放仍保留其他玩家")
	_host.remove_child(second)
	_check(not building.has_players_inside(), "最后探测器离树立即恢复")
	_host.add_child(second)
	await _frames()
	_check(building.has_players_inside(), "玩家重入恢复检测")
	_host.remove_child(building)
	_check(not building.has_players_inside(), "建筑离树清理成员")
	_host.add_child(building)
	await _frames()
	_check(building.has_players_inside(), "建筑重入重新检测出生重叠")

func _fire_station() -> void:
	var building := _building("fire_station.tscn")
	var player := _player()
	var rooms: Array = _records["fire_station.tscn"].interior
	var outside := building.to_global(Vector2(0, 200))
	for index in rooms.size():
		player.global_position = building.to_global(_rect(rooms[index]).get_center())
		await _frames()
		_check(building.has_players_inside(), "暖区内隐藏屋顶")
		_check_fire_doors(building, [index])
	var second := _player()
	second.global_position = building.to_global(_rect(rooms[0]).get_center())
	await _frames()
	_check_fire_doors(building, [0, 1])
	player.global_position = outside
	await _frames()
	_check_fire_doors(building, [0])
	second.global_position = building.to_global(_rect(_records["fire_station.tscn"].roof).get_center())
	await _frames()
	_check(building.roof_zone.has_players() and not building.has_players_inside(), "最后一名室内玩家移至屋后")
	_check(is_equal_approx(building.get_node("Outside").self_modulate.a, 0.25), "屋后只淡出屋顶")
	_check_fire_doors(building, [])

func _check_fire_doors(building: Building, occupied_rooms: Array) -> void:
	for label in [&"Door", &"Door2", &"Door3", &"Door4"]:
		var door := building.get_node(NodePath(label)) as Door
		var faded := false
		for index in occupied_rooms:
			faded = faded or _door_overlaps_room(building, door, index)
		var sprite := door.get_node("SortVisual/Sprite") as Sprite2D
		_check(is_equal_approx(sprite.self_modulate.a, 0.25 if faded else 1.0), "门贴图按占用暖区淡出：" + str(label))

func _world_sensor_scope() -> void:
	var worlds: Array[GameWorld] = []
	var buildings: Array[Building] = []
	var position := Vector2(-5000, 5000)
	for index in 2:
		var world: GameWorld = load("res://world.tscn").instantiate()
		_host.add_child(world)
		await world.world_ready
		world.player.set_physics_process(false)
		world.player.status.set_physics_process(false)
		world.player.get_node("Camera2D").enabled = false
		world.player.global_position = position + Vector2(0, 500)
		worlds.append(world)
		var building: Building = load("res://environment/building/village_yellow.tscn").instantiate()
		building.position = position
		world.add_child(building)
		buildings.append(building)
	var first := worlds[0]
	var second := worlds[1]
	_check(first.get_world_2d() == second.get_world_2d(), "两个 World 共用物理空间")
	var point := position + Vector2(0, -30)
	first.player.global_position = point
	second.player.global_position = point
	await _frames()
	_check(buildings[0].has_players_inside() and buildings[1].has_players_inside(), "重合坐标各自检测本世界玩家")
	first.player.global_position = position + Vector2(0, 500)
	await _frames()
	_check(buildings[0].interior_zone.get_overlapping_areas().has(second.player.status.heat_probe), "外世界探测器确实物理重叠")
	_check(not buildings[0].has_players_inside() and buildings[1].has_players_inside(), "外世界探测器不能维持第一栋室内淡出")
	second.player.global_position = position + Vector2(0, 500)
	var faders: Array[BehindFader] = []
	for world in worlds:
		var wreck: Node2D = load("res://environment/objects/heli_crash.tscn").instantiate()
		wreck.position = position + Vector2(600, 0)
		world.entities.add_child(wreck)
		faders.append(wreck.get_node("BehindFader") as BehindFader)
	second.player.global_position = position + Vector2(600, -50)
	await _frames()
	_check(not faders[0].has_players() and faders[1].has_players(), "动态残骸自动检测所属世界，无需重新绑定")
	var active_player := second.player
	second.bind_player(null)
	_check(faders[1].has_players(), "解绑界面不移除仍在区域中的玩家")
	active_player.reparent(first.entities)
	await _frames()
	_check(faders[0].has_players() and not faders[1].has_players(), "同坐标迁移后按新所属 World 检测")

func _unscoped_player() -> void:
	_host.remove_from_group(&"game_world")
	var building := _building("village_yellow.tscn")
	var player := _player()
	player.global_position = building.to_global(Vector2(0, -30))
	await _frames()
	_check(building.interior_zone.get_overlapping_areas().has(player.status.heat_probe), "无世界归属玩家与区域实际重叠")
	_check(not building.has_players_inside(), "无 GameWorld 归属时不计入区域")

func _slot_paths() -> void:
	var template := LocationTemplate.new()
	var slots := Node2D.new()
	slots.name = &"Slots"
	template.add_child(slots)
	_host.add_child(template)
	var candidate := load("res://environment/objects/waterpump.tscn") as PackedScene
	var pool := SlotPool.new()
	pool.entries = [candidate]
	var slot := TemplateSlot.new()
	slot.name = &"CourtyardPump"
	slot.pool = pool
	slots.add_child(slot)
	var line := RepeatLine.new()
	line.name = &"ServiceRow"
	line.pool = pool
	line.count = 3
	slots.add_child(line)
	for label in [&"NorthGrid", &"SouthGrid"]:
		var grid := ScatterGrid.new()
		grid.name = label
		grid.columns = 2
		grid.rows = 3
		grid.primary_chance = 1.0 if label == &"NorthGrid" else 0.0
		grid.primary_pool = pool
		grid.fallback_pool = pool
		slots.add_child(grid)
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	template.build(rng)
	var expected := PackedStringArray([
		"Slots/CourtyardPump", "Slots/ServiceRow_0", "Slots/ServiceRow_1", "Slots/ServiceRow_2",
		"Slots/NorthGrid_0_0", "Slots/NorthGrid_0_1", "Slots/NorthGrid_0_2", "Slots/NorthGrid_1_0", "Slots/NorthGrid_1_1", "Slots/NorthGrid_1_2",
		"Slots/SouthGrid_0_0", "Slots/SouthGrid_0_1", "Slots/SouthGrid_0_2", "Slots/SouthGrid_1_0", "Slots/SouthGrid_1_1", "Slots/SouthGrid_1_2",
	])
	var actual := PackedStringArray()
	for instance in slots.get_children():
		_check(instance.scene_file_path == candidate.resource_path, "稳定路径指向展开后的物件")
		actual.append(str(template.get_path_to(instance)))
	expected.sort()
	actual.sort()
	_check(actual == expected, "模板对象路径与独立槽位期望一致：" + str(actual))

func _paths(root: Node) -> PackedStringArray:
	var result: PackedStringArray = []
	for node in root.find_children("*", "", true, false):
		if not node.is_queued_for_deletion():
			var path := str(root.get_path_to(node))
			_check(not "@" in path, "生成节点路径必须是显式名称 " + path)
			result.append(path)
	result.sort()
	return result

func _template_paths() -> void:
	var templates: BlockTemplateSet = load("res://environment/world/world_templates.tres")
	var paths: Dictionary[String, bool] = {}
	for pool in templates.pools.values():
		for scene in pool.entries:
			if scene != null:
				paths[scene.resource_path] = true
	paths[templates.road_checkpoint.resource_path] = true
	var tested := 0
	for path in paths:
		for seed_value in range(1, 6):
			var results: Array[PackedStringArray] = []
			for index in 2:
				var template: LocationTemplate = load(path).instantiate()
				_host.add_child(template)
				var rng := RandomNumberGenerator.new()
				rng.seed = seed_value
				template.build(rng)
				results.append(_paths(template))
				template.free()
			_check(results[0] == results[1], "同模板同种子路径一致 " + path)
			tested += 1
	_check(paths.size() == 44 and tested == 220, "完整模板及五个种子")
	print("TEMPLATE_PATH_COMPARISONS=%d" % tested)

func _world_paths() -> void:
	for seed_value in [1, 2]:
		var paths: Array[PackedStringArray] = []
		for index in 2:
			var ground: Ground = load("res://environment/ground.tscn").instantiate()
			ground.map_seed = seed_value
			ground.level = 0
			_host.add_child(ground)
			paths.append(_paths(ground.locations_root))
			ground.free()
		_check(paths[0] == paths[1] and not paths[0].is_empty(), "整图同种子路径完全一致")
		print("WORLD_PATH_COMPARISON seed=%d nodes=%d equal=%s" % [seed_value, paths[0].size(), paths[0] == paths[1]])

func _door_geometry() -> void:
	var door := _building("village_yellow.tscn").get_node("Door") as Door
	var anchor := door.get_node("SortVisual") as Node2D
	var sprite := anchor.get_node("Sprite") as Sprite2D
	var bounds := sprite.global_transform * sprite.get_rect()
	var old_y := anchor.global_position.y
	_check(door.y_sort_enabled and anchor.y_sort_enabled, "门与排序段贯通 Y 排序链")
	_check(bounds.is_equal_approx(door.global_transform * door.visual_rect()), "排序偏移保持门贴图的原位置")
	door.sort_offset_y += 5.0
	_check(is_equal_approx(anchor.global_position.y, old_y + 5.0), "入树后可移动实际门排序锚点")
	_check(bounds.is_equal_approx(sprite.global_transform * sprite.get_rect()), "移动排序锚点保持门贴图原位置")
	var first: Door = load("res://environment/building/door_double.tscn").instantiate()
	var second: Door = load("res://environment/building/door_double.tscn").instantiate()
	_host.add_child(first)
	_host.add_child(second)
	first.leaf_length = 40.0
	first.interaction_radius = 6.0
	first.interaction_length = 30.0
	first.double_leaf = false
	await _frames()
	_check(first.get_node("StaticBody2D").get_child_count(true) == 1, "属性修改重建单扇几何")
	_check(first.get_node("StaticBody2D").get_child(0, true).shape.b == Vector2(40, 0), "导出长度生效")
	_check(second.get_node("StaticBody2D").get_child_count(true) == 2 \
		and second.get_node("StaticBody2D").get_child(0, true).shape.b == Vector2(14, 0), "门实例形状互不污染")
	for file in _records:
		if _records[file].doors.is_empty():
			continue
		var building: Building = load("res://environment/building/" + file).instantiate()
		var textures := {}
		var rectangles := {}
		for data in _records[file].doors:
			var authored := building.get_node(NodePath(data.name)) as Door
			textures[data.name] = authored.texture
			rectangles[data.name] = authored.get_rect()
		_host.add_child(building)
		var packed := PackedScene.new()
		_check(packed.pack(building) == OK, file + " 入树后整栋建筑可打包")
		var restored := packed.instantiate()
		_host.add_child(restored)
		for data in _records[file].doors:
			var original := building.get_node(NodePath(data.name)) as Door
			var copy := restored.get_node(NodePath(data.name)) as Door
			_check(original.texture == textures[data.name], file + " 就绪后保留可序列化门纹理")
			_check(original.get_rect().is_equal_approx(rectangles[data.name]), file + " 就绪后保留门根局部矩形")
			_check(copy.texture == textures[data.name], file + " 打包往返保留门纹理")
			_check(copy.has_node("SortVisual/Sprite"), file + " 打包往返重建实际门图")
		var directory := "res://dev_res/verify/out/door_scene_roundtrip"
		_check(DirAccess.make_dir_recursive_absolute(directory) == OK, "可创建建筑保存目录")
		var saved_path := directory.path_join(file)
		_check(ResourceSaver.save(packed, saved_path) == OK, file + " 整栋建筑保存到磁盘")
		var disk_scene := ResourceLoader.load(saved_path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
		var reopened := disk_scene.instantiate()
		_host.add_child(reopened)
		for data in _records[file].doors:
			var copy := reopened.get_node(NodePath(data.name)) as Door
			_check(copy.texture != null, file + " 磁盘重开保留门纹理")
			_check(copy.get_rect().is_equal_approx(rectangles[data.name]), file + " 磁盘重开保留门矩形")
			_check(copy.has_node("SortVisual/Sprite"), file + " 磁盘重开重建实际门图")
			if copy.texture != null:
				_check(copy.texture.get_image().get_data() == textures[data.name].get_image().get_data(), file + " 磁盘重开保留门纹理像素")
		building.free()
		restored.free()
		reopened.free()
