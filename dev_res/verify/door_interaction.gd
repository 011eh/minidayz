extends SceneTree

const BUILDINGS := [
	"church.tscn", "city_house_1.tscn", "city_house_2.tscn", "city_house_3.tscn", "city_house_4.tscn",
	"fire_station.tscn", "garage_blue.tscn", "garage_brown.tscn", "hostel.tscn", "military_barrack_2.tscn",
	"military_shtab.tscn",
	"piano_house.tscn", "police_station.tscn", "red_brick.tscn", "village_brown.tscn", "village_green.tscn",
	"village_red.tscn", "village_red_2.tscn", "village_yard.tscn", "village_yellow.tscn"
]
const LEAF_ALIGNMENT := 0.98
const DOUBLE_LEAF_GAP_MARGIN := 2.0
const SHTAB_ANCHORS := [Vector2(-92, -52), Vector2(-34, -43)]
const DOOR_ATLAS := preload("res://asset/images/building/door.png")

var _errors := 0
var _checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for file in BUILDINGS:
		var building := load("res://environment/building/" + file).instantiate() as Building
		building.position = Vector2(100, 200)
		building.rotation = 0.3
		root.add_child(building)
		await process_frame
		if file == "military_shtab.tscn":
			var issues := await _shtab_issues(building)
			_check(issues.is_empty(), "军营指挥部门配置 " + "; ".join(issues))
		for child in building.get_children():
			if child is Door:
				var door := child as Door
				var issues := _door_issues(door)
				_check(issues.is_empty(), "%s/%s: %s" % [file, door.name, "; ".join(issues)])
		await _check_counterexamples(file, building)
		building.queue_free()
		await process_frame
	print("DOOR_INTERACTION checks=%d errors=%d" % [_checks, _errors])
	quit(1 if _errors > 0 else 0)

func _shtab_issues(building: Building) -> PackedStringArray:
	var issues := PackedStringArray()
	var doors := building.find_children("*", "Door", true, false)
	if doors.size() != SHTAB_ANCHORS.size():
		issues.append("两处门洞各需一扇门")
	for point in SHTAB_ANCHORS:
		var matches := doors.filter(func(door: Door) -> bool: return door.position.is_equal_approx(point))
		if matches.size() != 1:
			issues.append("门锚点必须唯一 " + str(point))
	for door: Door in doors:
		if not door.leaf_offset.is_equal_approx(Vector2(-4, 26)):
			issues.append("门扇碰撞必须位于实际门洞线 " + str(door.name))
		if not door.interaction_offset.is_equal_approx(Vector2(9, 26)):
			issues.append("交互区必须位于实际门洞线 " + str(door.name))
		var sprite := door.get_node("SortVisual/Sprite") as Sprite2D
		var anchor := door.get_node("SortVisual") as Node2D
		for state in [false, true]:
			door.restore_opened(state)
			var atlas := sprite.texture as AtlasTexture
			var region := Rect2(117, 142, 20, 47) if state else Rect2(93, 166, 20, 35)
			if atlas == null or atlas.atlas != DOOR_ATLAS or atlas.region != region:
				issues.append("门开关帧图集区域不匹配 " + str(door.name))
			var expected := Rect2(Vector2(-1, -1) - anchor.position, region.size)
			if not sprite.get_rect().is_equal_approx(expected):
				issues.append("门实际帧矩形不完整或偏移错误 " + str(door.name))
			if not door.visual_rect().is_equal_approx(Rect2(-1, -1, 20, 35)):
				issues.append("门关门范围不匹配 " + str(door.name))
		door.restore_opened(false)
	await process_frame
	return issues

func _door_issues(door: Door) -> PackedStringArray:
	var issues := PackedStringArray()
	var interaction := door.get_node("InteractionArea/Shape") as CollisionShape2D
	var capsule := interaction.shape as CapsuleShape2D
	var center := door.to_local(interaction.global_position)
	var sprite_bounds := door.visual_rect()
	if center.x < sprite_bounds.position.x or center.x > sprite_bounds.end.x:
		issues.append("interaction center is horizontally outside the door sprite")
	if capsule.height < 2.0 * capsule.radius or capsule.height > 64.0:
		issues.append("interaction capsule has an invalid size")
	var leaves := door.get_node("StaticBody2D").get_children(true)
	if leaves.size() != (2 if door.double_leaf else 1):
		issues.append("unexpected number of leaves")
	var contacts := 0
	var sides: Array[float] = []
	for child in leaves:
		var leaf := child as CollisionShape2D
		var segment := leaf.shape as SegmentShape2D
		var a := leaf.to_global(segment.a)
		var b := leaf.to_global(segment.b)
		var axis := interaction.global_transform.y.normalized()
		if absf((b - a).normalized().dot(axis)) < LEAF_ALIGNMENT:
			issues.append("capsule is not aligned with " + str(leaf.name))
		if capsule.collide(interaction.global_transform, segment, leaf.global_transform):
			contacts += 1
		var local_a := interaction.to_local(a)
		var local_b := interaction.to_local(b)
		var inner := local_a if absf(local_a.y) < absf(local_b.y) else local_b
		if absf(inner.x) <= capsule.radius and absf(inner.y) <= capsule.height * 0.5 + DOUBLE_LEAF_GAP_MARGIN:
			sides.append(inner.y)
	# An authored double doorway can have a center gap just wider than the capsule.
	var straddles_gap := sides.size() == 2 and sides[0] * sides[1] < 0.0
	if contacts < leaves.size() and not (contacts == 0 and straddles_gap):
		issues.append("capsule does not meet every leaf or span their center gap")
	return issues

func _check_counterexamples(file: String, building: Building) -> void:
	if file == "military_shtab.tscn":
		var left := building.get_node("DoorLeft") as Door
		var right := building.get_node("DoorRight") as Door
		var saved := right.position
		right.position = left.position
		_check(not (await _shtab_issues(building)).is_empty(), "重叠门锚点被拒绝")
		right.position = saved
		var leaf_offset := right.leaf_offset
		right.leaf_offset = Vector2.ZERO
		_check(not (await _shtab_issues(building)).is_empty(), "门扇偏离实际门洞被拒绝")
		right.leaf_offset = leaf_offset
		var original := right.opened_texture
		var wrong := AtlasTexture.new()
		wrong.atlas = DOOR_ATLAS
		wrong.region = Rect2(0, 0, 20, 47)
		right.opened_texture = wrong
		_check(not (await _shtab_issues(building)).is_empty(), "同尺寸错误门图集被拒绝")
		right.opened_texture = original
	if file == "garage_blue.tscn":
		var door := building.get_node("Door") as Door
		door.interaction_rotation = 0.0
		await process_frame
		_check("capsule is not aligned with Leaf1" in _door_issues(door), "rotated garage capsule is rejected")
	if file == "fire_station.tscn":
		var door := building.get_node("Door") as Door
		door.interaction_offset.x += 10.0
		await process_frame
		_check("capsule does not meet every leaf or span their center gap" in _door_issues(door),
			"double-door capsule that only reaches one leaf is rejected")
	if file == "village_red_2.tscn":
		var door := building.get_node("Door") as Door
		door.interaction_offset = Vector2(14, -3.8)
		await process_frame
		_check("capsule does not meet every leaf or span their center gap" in _door_issues(door),
			"red village house capsule displaced from its leaf is rejected")

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_errors += 1
		print("ERROR ", message)
