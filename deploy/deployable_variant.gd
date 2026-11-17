class_name DeployableVariant
extends Resource

@export var scene: PackedScene
@export var ghost_texture: Texture2D
@export var ghost_hframes := 1
@export var ghost_vframes := 1
@export var ghost_frame := 0
@export var ghost_centered := true
@export var ghost_offset := Vector2.ZERO
@export var footprint: Shape2D
@export var footprint_transform := Transform2D.IDENTITY

func is_valid() -> bool:
	return scene != null and ghost_texture != null and footprint != null \
		and footprint_transform.is_finite() and ghost_offset.is_finite() \
		and ghost_hframes > 0 and ghost_vframes > 0 \
		and ghost_frame >= 0 and ghost_frame < ghost_hframes * ghost_vframes

func configuration() -> Dictionary:
	return {"scene": scene, "texture": ghost_texture, "frames": Vector2i(ghost_hframes, ghost_vframes),
		"frame": ghost_frame, "centered": ghost_centered, "offset": ghost_offset,
		"shape": footprint, "bounds": footprint.get_rect() if footprint != null else Rect2(),
		"transform": footprint_transform}
