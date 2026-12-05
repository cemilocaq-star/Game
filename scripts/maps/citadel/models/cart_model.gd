extends RefCounted
## Hand cart. Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const K := preload("res://scripts/maps/citadel/citadel_kit.gd")

static func build(nm: String, x: float, z: float, along_x: bool = true) -> void:
	var size := Vector3(2.4, 1.0, 1.3) if along_x else Vector3(1.3, 1.0, 2.4)
	K._b(nm, size, Vector3(x, 0.5, z), K.C_WOOD)
	for side_index in range(2):
		var off := (float(side_index) - 0.5) * 1.5
		if along_x:
			K._b("%sW%d" % [nm, side_index], Vector3(0.95, 0.95, 0.12), Vector3(x, 0.48, z + off), K.C_WOOD_D, false)
		else:
			K._b("%sW%d" % [nm, side_index], Vector3(0.12, 0.95, 0.95), Vector3(x + off, 0.48, z), K.C_WOOD_D, false)
