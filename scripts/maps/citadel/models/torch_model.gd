extends RefCounted
## Wall torch. Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const K := preload("res://scripts/maps/citadel/citadel_kit.gd")

## Wall torch: an iron bracket and a flame.
static func build(nm: String, pos: Vector3, faces_z: bool) -> void:
	var bracket := Vector3(0.16, 0.5, 0.16)
	K._b(nm + "Br", bracket, pos, K.C_IRON, false)
	K._glow_box(nm + "Fl", Vector3(0.22, 0.3, 0.22), pos + Vector3(0.0, 0.38, 0.0))
