class_name VehicleObstacle
extends DestructibleStructure

const SCENES := [
	"res://environment/objects/obst_fence_h.tscn", "res://environment/objects/obst_fence_v.tscn",
	"res://environment/objects/trash_container_h.tscn", "res://environment/objects/trash_container_v.tscn",
	"res://environment/objects/lavka_h.tscn", "res://environment/objects/lavka_v.tscn",
	"res://environment/objects/barricade_h.tscn", "res://environment/objects/barricade_v.tscn",
]

static func install(root: Node) -> int:
	var count := 0
	if root is StaticBody2D and root.scene_file_path in SCENES:
		if not root is DestructibleStructure and root.get_script() == null:
			# Attaching a script to a live body calls _init, but does not replay _ready.
			root.set_script(load("res://vehicle/vehicle_obstacle.gd"))
			var health := StructureHealth.new()
			health.name = "StructureHealth"
			root.structure_health = health
			root.destroyed_by_charge = true
			root.add_child(health)
			if root.is_inside_tree():
				root.add_to_group(&"structure")
				root._ready()
		if root is DestructibleStructure:
			count += 1
	for child in root.get_children():
		count += install(child)
	return count

static func is_crushable(body: Node) -> bool:
	return body is DestructibleStructure and body.scene_file_path in SCENES \
		and is_instance_valid(body.structure_health) and not body.structure_health.is_destroyed()
