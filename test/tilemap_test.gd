extends Node2D


@onready var ground: Ground = $Ground
@onready var terrain: TileMapLayer = $Ground/GroundLayer
@onready
var player := $Player

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	var cell := terrain.local_to_map(terrain.to_local(player.global_position))
	var block := Vector2i(floori(float(cell.x) / WorldGrid.BLOCK_SIZE_IN_TILE),
		floori(float(cell.y) / WorldGrid.BLOCK_SIZE_IN_TILE))
	if ground.grid != null and ground.grid.is_in_grid(block):
		var origin := to_local(ground.to_global(WorldGrid.block_origin_px(block)))
		draw_rect(Rect2(origin, Vector2.ONE * WorldGrid.BLOCK_PX), Color.RED, false)
