extends SceneTree

const MIN_TALL_HEIGHT := 40.0
const CANDIDATES := [
	{"name": "radar vehicle", "scene": "res://environment/objects/easter_egg/ee_radar.tscn", "sprite": "Sprite", "collision": "Shape"},
	{"name": "castle tower", "scene": "res://environment/objects/easter_egg/ee_castle_tower.tscn", "sprite": "Sprite", "collision": "Shape"},
	{"name": "drone wreck", "scene": "res://environment/objects/easter_egg/ee_bpla.tscn", "sprite": "Sprite", "collision": "Shape"},
	{"name": "pillar tower", "scene": "res://environment/objects/tower.tscn", "sprite": "Sprite", "collision": "Shape"},
	{"name": "pole", "scene": "res://environment/objects/pole.tscn", "sprite": "Sprite", "collision": "Shape"},
	{"name": "pine tree", "scene": "res://environment/objects/tree_pine_1.tscn", "sprite": "Sprite", "collision": "Trunk/TrunkShape", "sort_via_parent": true},
	{"name": "leaf tree", "scene": "res://environment/objects/tree_leaves_1.tscn", "sprite": "Sprite", "collision": "Trunk/TrunkShape", "sort_via_parent": true},
	{"name": "horizontal car", "scene": "res://environment/objects/car_regular.tscn", "sprite": "Sprite", "collision": "Shape"},
	{"name": "vertical car", "scene": "res://environment/objects/car_regular_vert.tscn", "sprite": "Sprite", "collision": "Shape"}
]

var _checks := 0
var _errors := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for candidate in CANDIDATES:
		await _check_candidate(candidate)
	print("HIGH_SPRITE_AUDIT candidates=%d checks=%d errors=%d" % [CANDIDATES.size(), _checks, _errors])
	quit(1 if _errors > 0 else 0)

func _check_candidate(candidate: Dictionary) -> void:
	var scene := load(candidate.scene) as PackedScene
	var object := scene.instantiate() as Node2D
	root.add_child(object)
	await process_frame
	var sprite := object.get_node(NodePath(candidate.sprite)) as Sprite2D
	var collision := object.get_node_or_null(NodePath(candidate.collision)) as CollisionShape2D
	var visual_rect := sprite.global_transform * sprite.get_rect()
	_check(object.y_sort_enabled or sprite.y_sort_enabled or candidate.get("sort_via_parent", false),
		candidate.name + " is in a Y-sort chain")
	_check(sprite.texture != null and visual_rect.size.y >= MIN_TALL_HEIGHT,
		candidate.name + " has a tall authored visual")
	_check(collision != null and collision.shape != null,
		candidate.name + " has a collision footprint")
	if collision != null and collision.shape != null:
		var collision_rect := collision.global_transform * collision.shape.get_rect()
		_check(visual_rect.intersects(collision_rect),
			candidate.name + " collision footprint overlaps its visual")
	print("HIGH_SPRITE name=%s visual=%s collision=%s" % [candidate.name, visual_rect,
		collision.shape.get_rect() if collision != null and collision.shape != null else Rect2()])
	object.free()
	await process_frame

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_errors += 1
		print("ERROR ", message)
