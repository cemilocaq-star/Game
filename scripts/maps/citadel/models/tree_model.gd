extends RefCounted
## Trees and bushes. Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const K := preload("res://scripts/maps/citadel/citadel_kit.gd")

static func tree(nm: String, x: float, z: float, h: float = 3.2) -> void:
	K._cyl(nm + "T", 0.28, h, Vector3(x, h * 0.5, z), K.C_WOOD_D)
	K._blob(nm + "C", Vector3(3.4, 2.6, 3.4), Vector3(x, h + 0.7, z), K.C_LEAF)
	K._blob(nm + "C2", Vector3(2.3, 1.9, 2.3), Vector3(x + 0.75, h + 0.15, z + 0.4), K.C_LEAF.lightened(0.12))
	# a worn lawn patch, not a neon disc: muted moss with a bare-earth ring round the trunk (above every floor skin, or they flicker)
	K._cyl(nm + "Pad", 1.6, 0.06, Vector3(x, 0.058, z), K.C_MOSS.darkened(0.28), false)
	K._cyl(nm + "Dirt", 0.8, 0.06, Vector3(x, 0.064, z), K.C_WOOD_D.lerp(K.C_SAND, 0.35).darkened(0.12), false)

## A bush (flat-shaded blob) with a lighter top.
static func bush(nm: String, x: float, z: float, r: float) -> void:
	K._blob(nm, Vector3(r * 1.5, r, r * 1.5), Vector3(x, r * 0.45, z), K.C_LEAF.darkened(0.08))
	K._blob(nm + "T", Vector3(r, r * 0.7, r), Vector3(x + r * 0.2, r * 0.95, z - r * 0.1), K.C_LEAF.lightened(0.1))
