extends RefCounted
## Hanging banner. Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const K := preload("res://scripts/maps/citadel/citadel_kit.gd")

static func build(nm: String, x: float, y: float, z: float, color: Color, face_x: bool = true) -> void:
	var size := Vector3(0.08, 2.2, 1.0) if face_x else Vector3(1.0, 2.2, 0.08)
	K._b(nm, size, Vector3(x, y, z), color, false)
