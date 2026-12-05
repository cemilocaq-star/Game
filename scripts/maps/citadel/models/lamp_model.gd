extends RefCounted
## Street lamp. Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const K := preload("res://scripts/maps/citadel/citadel_kit.gd")

static func build(nm: String, x: float, z: float) -> void:
	if not K._full:
		return
	K._b(nm + "P", Vector3(0.14, 3.6, 0.14), Vector3(x, 1.8, z), K.C_IRON, false)
	if K._glow == null:
		K._glow = K._new_material(K.C_GLOW)
		K._glow.emission_enabled = true
		K._glow.emission = K.C_GLOW
		K._glow.emission_energy_multiplier = 1.4
	var lantern := K._b(nm + "L", Vector3(0.42, 0.5, 0.42), Vector3(x, 3.75, z), K.C_GLOW, false)
	(lantern.get_child(0) as MeshInstance3D).material_override = K._glow
