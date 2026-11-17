class_name Tent
extends DestructibleStructure

const DAMAGED_HEALTH := 150.0
const OCCUPIED_OPACITY := 0.25
const NOISE_INTERVAL := 5.0
const NEARBY_PLAYER_DISTANCE := 300.0
const NOISE_RADIUS := 1000.0

@onready var base: Sprite2D = $Base
@onready var roof: Sprite2D = $Roof
@onready var ruins: Sprite2D = $Ruins
@onready var heat_source: HeatSource = $HeatSource
@onready var shelter: Area2D = $LootShelter
@onready var roof_area: Area2D = $RoofArea

var noise_remaining := NOISE_INTERVAL
var _advancing := false

func _enter_tree() -> void:
	if not _destroyed:
		super._enter_tree()

func _ready() -> void:
	super._ready()

func _sync_health(remaining: float) -> void:
	if remaining <= 0.0:
		_on_destroyed()
	elif not _destroyed:
		roof.frame = int(remaining < DAMAGED_HEALTH)

func take_creature_contact(amount: float, attacker: Node, charging := false) -> void:
	if attacker is CreatureBody and attacker.resource != null \
			and attacker.resource.behavior == CreatureResource.Behavior.TANK:
		return
	super.take_creature_contact(amount, attacker, charging)

func _on_destroyed() -> void:
	if _destroyed:
		return
	_destroyed = true
	remove_from_group(&"structure")
	set_deferred(&"collision_layer", 0)
	set_deferred(&"collision_mask", 0)
	base.hide()
	roof.hide()
	ruins.show()
	heat_source.active = false
	shelter.remove_from_group(&"loot_cull_shelter")
	shelter.set_deferred(&"monitoring", false)
	roof_area.set_deferred(&"monitoring", false)
	set_physics_process(false)

func refresh_occupants() -> void:
	if _destroyed or not WorldActionContext.is_live(self):
		return
	var occupied := false
	var region := roof_area.get_node(^"Shape") as CollisionShape2D
	# Overlap lists can retain moved bodies for a physics step; use current shapes.
	for actor in get_tree().get_nodes_in_group(&"player"):
		if not _is_player_here(actor):
			continue
		for child in actor.get_children():
			if child is CollisionShape2D and not child.disabled and child.shape != null \
					and region.shape.collide(region.global_transform, child.shape, child.global_transform):
				occupied = true
				break
		if occupied:
			break
	roof.modulate.a = OCCUPIED_OPACITY if occupied else 1.0

func advance(seconds: float) -> void:
	if _advancing or _destroyed or not WorldActionContext.is_live(self) \
			or not is_finite(seconds) or seconds <= 0.0:
		return
	_advancing = true
	refresh_occupants()
	noise_remaining -= seconds
	if noise_remaining <= 0.0:
		# Coalesce overdue noise pulses after a large simulation step.
		noise_remaining = NOISE_INTERVAL - fposmod(-noise_remaining, NOISE_INTERVAL)
		for actor in get_tree().get_nodes_in_group(&"player"):
			if _is_player_here(actor) and global_position.distance_to(actor.global_position) < NEARBY_PLAYER_DISTANCE:
				var bus := NoiseBus.find_for(self)
				if WorldActionContext.is_live(bus):
					bus.emit_noise(global_position, NOISE_RADIUS)
				break
	_advancing = false

func _is_player_here(actor: Node) -> bool:
	return actor is Player and WorldActionContext.belongs_to(self, actor) \
		and actor.can_process() and actor.status.health > 0.0

func to_dict() -> Dictionary:
	var result := super.to_dict()
	result["noise_remaining"] = noise_remaining
	return result

func valid_record(data: Dictionary) -> bool:
	return not _advancing and super.valid_record(data) \
		and data.cleanup_remaining == 0.0 \
		and SaveRecord.number(data.get("noise_remaining"), 0.0, NOISE_INTERVAL) \
		and data.noise_remaining > 0.0

func from_dict(data: Dictionary) -> bool:
	if not valid_record(data):
		return false
	noise_remaining = float(data.noise_remaining)
	return super.from_dict(data)

func _sync_restored_state() -> void:
	super._sync_restored_state()
	modulate.a = 1.0
	base.visible = not _destroyed
	roof.visible = not _destroyed
	roof.frame = int(structure_health.health < DAMAGED_HEALTH)
	roof.modulate.a = 1.0
	ruins.visible = _destroyed
	heat_source.active = not _destroyed
	if _destroyed:
		remove_from_group(&"structure")
		shelter.remove_from_group(&"loot_cull_shelter")
	else:
		add_to_group(&"structure")
		shelter.add_to_group(&"loot_cull_shelter")
	shelter.set_deferred(&"monitoring", not _destroyed)
	roof_area.set_deferred(&"monitoring", not _destroyed)
	set_physics_process(not _destroyed)
