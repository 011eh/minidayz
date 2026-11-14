class_name DecorationProfile
extends Resource

@export var display_name: String
@export var atlas_source_id: int
@export_range(0.0, 100.0, 0.1, "suffix:%") var scattering := 20.0
@export var excludes_pavement := false
