extends RefCounted
## Stone rock. Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const K := preload("res://scripts/maps/citadel/citadel_kit.gd")

## A stone rock (flat-shaded blob).
static func build(nm: String, pos: Vector3, size: Vector3) -> void:
	K._blob(nm, size, pos + Vector3(0.0, size.y * 0.3, 0.0), K.C_STONE_D)
