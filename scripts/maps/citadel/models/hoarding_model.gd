extends RefCounted
## Tall sight-breaker board wall. Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const K := preload("res://scripts/maps/citadel/citadel_kit.gd")

## Tall sight-breaker board wall (3 m, not jumpable).
static func build(nm: String, x: float, z: float, along_x: bool, length: float, color: Color = K.C_WOOD) -> void:
	var size := Vector3(length, 3.0, 0.5) if along_x else Vector3(0.5, 3.0, length)
	K._b(nm, size, Vector3(x, 1.5, z), color)
