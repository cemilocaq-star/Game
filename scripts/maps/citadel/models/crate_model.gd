extends RefCounted
## Crates, barrels and stacked goods. Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const K := preload("res://scripts/maps/citadel/citadel_kit.gd")

static func crate(nm: String, x: float, z: float, size: Vector3 = Vector3(1.1, 1.1, 1.1), color: Color = K.C_WOOD) -> void:
	K._b(nm, size, Vector3(x, size.y * 0.5, z), color)

static func barrel(nm: String, x: float, z: float) -> void:
	K._cyl(nm, 0.42, 1.05, Vector3(x, 0.525, z), K.C_WOOD_D)

## Two stacked crates plus a sack (decoration only).
static func goods(nm: String, x: float, z: float, rot: float) -> void:
	var low := K._b(nm + "Cr0", Vector3(0.9, 0.7, 0.9), Vector3(x, 0.35, z), K.C_WOOD, false)
	var top := K._b(nm + "Cr1", Vector3(0.65, 0.55, 0.65), Vector3(x + 0.05, 0.97, z), K.C_WOOD_D, false)
	if low != null:
		low.rotation.y = rot
	if top != null:
		top.rotation.y = rot + 0.4
	K._blob(nm + "Sack", Vector3(0.6, 0.7, 0.5), Vector3(x + 0.95, 0.35, z + 0.3), K.C_SAND)
