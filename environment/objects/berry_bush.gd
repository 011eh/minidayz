class_name BerryBush
extends HarvestablePlant

const AGRONOM_YIELD := 2

@export var berry_type: BerryVariety
@export var has_berries := true:
	get:
		if is_instance_valid(_refresh):
			_refresh.sync()
		return has_berries
	set(value):
		has_berries = value
		_update_sprite()

var _refresh: EnvironmentRefresh

func _enter_tree() -> void:
	add_to_group(EnvironmentRefresh.REFILL_GROUP)
	set_physics_process(true)

func _ready() -> void:
	_update_sprite()
	_bind_refresh.call_deferred()

func _physics_process(_delta: float) -> void:
	_bind_refresh()

func _bind_refresh() -> void:
	if not is_inside_tree():
		return
	var refresh := EnvironmentRefresh.for_context(self)
	if refresh != _refresh:
		_unbind_refresh()
		_refresh = refresh
	if _refresh != null:
		if not _refresh.tree_exiting.is_connected(_on_refresh_exiting):
			_refresh.tree_exiting.connect(_on_refresh_exiting)
		set_physics_process(false)

func _on_refresh_exiting() -> void:
	_unbind_refresh()
	set_physics_process(true)

func _unbind_refresh() -> void:
	if is_instance_valid(_refresh) and _refresh.tree_exiting.is_connected(_on_refresh_exiting):
		_refresh.tree_exiting.disconnect(_on_refresh_exiting)
	_refresh = null

func _exit_tree() -> void:
	_unbind_refresh()
	super._exit_tree()

func refill(random: RandomNumberGenerator) -> void:
	if random != null and _harvester == null and WorldActionContext.is_retained(self):
		has_berries = random.randi_range(0, 1) == 1

func to_dict() -> Dictionary:
	if is_instance_valid(_refresh):
		_refresh.sync()
	return {"has_berries": has_berries}

func valid_record(data: Dictionary) -> bool:
	return data.get("has_berries") is bool and _harvester == null

func from_dict(data: Dictionary) -> bool:
	if not valid_record(data):
		return false
	has_berries = data.has_berries
	return true

func _has_harvest() -> bool:
	if is_instance_valid(_refresh):
		_refresh.sync()
	return has_berries

func _harvest_resource() -> NumberItemResource:
	return berry_type.item if berry_type != null else null

func _harvest_quantity(actor: Node) -> int:
	var progression := actor.get("progression") as Node
	return AGRONOM_YIELD if progression != null and progression.call("has_perk", &"agronom") else 1

func _consume_harvest() -> void:
	has_berries = false

func _update_sprite() -> void:
	var sprite := get_node_or_null(^"Sprite") as Sprite2D
	if sprite == null or berry_type == null:
		return
	var texture := AtlasTexture.new()
	texture.atlas = sprite.texture.atlas if sprite.texture is AtlasTexture else sprite.texture
	texture.region = berry_type.full_region if has_berries else berry_type.empty_region
	sprite.texture = texture
