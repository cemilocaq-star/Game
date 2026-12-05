extends RefCounted
## North canal street and the sunken sewer bed. Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const K := preload("res://scripts/maps/citadel/citadel_kit.gd")

static func build() -> void:
	K._side(1.0, "C")
	K._b("CanalWater", Vector3(K.SIZE.x - 1.0, 0.1, 4.6), Vector3(0.0, -1.65, -39.5), K.C_WATER, false)
	K._b("LiningS", Vector3(K.SIZE.x - 1.0, 1.9, 0.1), Vector3(0.0, -1.0, -37.05), K.C_STONE_D, false)
	K._b("LiningN", Vector3(K.SIZE.x - 1.0, 1.9, 0.1), Vector3(0.0, -1.0, -41.95), K.C_STONE_D, false)
	K._b("Weir", Vector3(1.4, 0.6, 5.0), Vector3(0.0, -1.7, -39.5), K.C_STONE, false)
	for sx: float in [1.0, -1.0]:
		K._side(sx, "CB" if sx > 0.0 else "CR")
		K._outer()
		K._b("Grate", Vector3(0.2, 2.2, 4.6), Vector3(-59.5, -0.9, -39.5), K.C_IRON, false)
		K._plain()
		K._b("WeirPost", Vector3(0.5, 1.6, 0.5), Vector3(-1.2, -1.2, -37.4), K.C_STONE_D, false)
	K._side(1.0, "C")
