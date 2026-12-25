extends RefCounted
## Bell tower. Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const BANNER_MODEL := preload("res://scripts/maps/citadel/models/banner_model.gd")
const K := preload("res://scripts/maps/citadel/citadel_kit.gd")

static func build() -> void:
	for sx: float in [1.0, -1.0]:
		K._side(sx, "CB" if sx > 0.0 else "CR")
		K._b("BellBase", Vector3(5.0, 3.3, 5.0), Vector3(-23.7, 4.85, 12.5), K.C_STONE)
		K._steps("BellSt", Vector3(-31.0, 3.2, 12.5), Vector3(1.0, 0.0, 0.0), 8, 0.4125, 0.6, 2.0, K.C_STONE_D)
		K._b("BellParN", Vector3(5.0, 0.9, 0.3), Vector3(-23.7, 6.95, 10.15), K.C_STONE_D)
		K._b("BellParS", Vector3(5.0, 0.9, 0.3), Vector3(-23.7, 6.95, 14.85), K.C_STONE_D)
		K._b("BellParE", Vector3(0.3, 0.9, 5.0), Vector3(-21.35, 6.95, 12.5), K.C_STONE_D)
		K._b("BellParW0", Vector3(0.3, 0.9, 1.4), Vector3(-26.05, 6.95, 10.8), K.C_STONE_D)
		K._b("BellParW1", Vector3(0.3, 0.9, 1.4), Vector3(-26.05, 6.95, 14.2), K.C_STONE_D)
		for i in range(4):
			var px := -25.8 + 4.2 * float(i % 2)
			var pz := 10.2 + 4.6 * floorf(float(i) / 2.0)
			K._b("BellPost%d" % i, Vector3(0.4, 3.4, 0.4), Vector3(px, 8.2, pz), K.C_WOOD_D, false)
		K._b("BellRoof", Vector3(5.8, 0.4, 5.8), Vector3(-23.7, 10.1, 12.5), K.C_SLATE, false)
		K._b("BellCap", Vector3(3.2, 1.6, 3.2), Vector3(-23.7, 11.1, 12.5), K.C_TERRA, false)
		K._blob("BellBell", Vector3(1.2, 1.4, 1.2), Vector3(-23.7, 8.6, 12.5), K.C_OCHRE)
		# The bell hangs from the roof on a rope (the map audit found it floating 0.6 m below the roof).
		K._b("BellRope", Vector3(0.08, 0.62, 0.08), Vector3(-23.7, 9.6, 12.5), K.C_WOOD_D, false)
		BANNER_MODEL.build("BellBan", -23.7, 4.6, 9.95, K._accent(), false)
	K._side(1.0, "C")
