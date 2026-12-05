extends RefCounted
## Arched stone bridge over the canal. Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const K := preload("res://scripts/maps/citadel/citadel_kit.gd")

## Arched stone bridge over the canal (deck top y 1.2 so the sewer bed stays walkable underneath).
static func build(nm: String, x: float) -> void:
	K._b(nm + "Deck", Vector3(4.4, 0.5, 5.0), Vector3(x, 0.95, -39.5), K.C_STONE)
	K._ramp(nm + "RpS", Vector3(x, 0.0, -33.0), Vector3(x, 1.2, -37.0), 4.4, 1.0, K.C_STONE)
	K._ramp(nm + "RpN", Vector3(x, 1.2, -42.0), Vector3(x, 0.0, -46.0), 4.4, 1.0, K.C_STONE)
	for k in range(2):
		var off := (float(k) - 0.5) * 4.0
		K._b("%sPar%d" % [nm, k], Vector3(0.4, 0.9, 5.0), Vector3(x + off, 1.65, -39.5), K.C_STONE_D)
	K._b(nm + "Arch", Vector3(4.2, 0.5, 5.3), Vector3(x, 0.4, -39.5), K.C_STONE_D, false)
