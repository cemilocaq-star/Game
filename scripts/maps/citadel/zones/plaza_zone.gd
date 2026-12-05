extends RefCounted
## Central plaza: fountain, well, stall ring. Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const CART_MODEL := preload("res://scripts/maps/citadel/models/cart_model.gd")
const K := preload("res://scripts/maps/citadel/citadel_kit.gd")
const CRATE_MODEL := preload("res://scripts/maps/citadel/models/crate_model.gd")
const LAMP_MODEL := preload("res://scripts/maps/citadel/models/lamp_model.gd")
const STALL_MODEL := preload("res://scripts/maps/citadel/models/stall_model.gd")
const TREE_MODEL := preload("res://scripts/maps/citadel/models/tree_model.gd")

static func build() -> void:
	K._side(1.0, "C")
	K._b("PlazaInlay", Vector3(30.0, 0.05, 28.0), Vector3(0.0, 0.025, 0.0), K.C_PAVE, false)
	K._b("PlazaRing", Vector3(14.0, 0.06, 14.0), Vector3(0.0, 0.03, 0.0), K.C_SAND, false)
	K._cyl("FountBasin", 3.4, 0.9, Vector3(0.0, 0.45, 0.0), K.C_STONE)
	K._cyl("FountWater", 3.0, 0.1, Vector3(0.0, 0.92, 0.0), K.C_WATER, false)
	K._cyl("FountPillar", 0.55, 3.4, Vector3(0.0, 1.7, 0.0), K.C_STONE_D)
	K._blob("FountCrown", Vector3(1.4, 1.0, 1.4), Vector3(0.0, 3.6, 0.0), K.C_TEAL)
	var stall_colors: Array[Color] = [K.C_TERRA, K.C_TEAL, K.C_OCHRE, K.C_BRICK]
	var k := 0
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			STALL_MODEL.stall("Stall%d" % k, sx * 8.0, sz * 9.5, PI * 0.25 * sx * sz, stall_colors[k])
			CRATE_MODEL.crate("StallCr%d" % k, sx * 11.2, sz * 8.2)
			CRATE_MODEL.barrel("StallBr%d" % k, sx * 11.4, sz * 9.6)
			K._b("Bench%d" % k, Vector3(0.6, 0.5, 2.4), Vector3(sx * 13.6, 0.25, sz * 5.0), K.C_WOOD_D)
			K._b("Planter%d" % k, Vector3(2.4, 0.8, 1.0), Vector3(sx * 5.5, 0.4, sz * 3.4), K.C_STONE_D)
			TREE_MODEL.tree("PlzTree%d" % k, sx * 11.5, sz * 13.0)
			LAMP_MODEL.build("PlzLamp%d" % k, sx * 12.5, sz * 11.0)
			LAMP_MODEL.build("PlzLampIn%d" % k, sx * 4.5, sz * 6.8)
			k += 1
	CART_MODEL.build("PlzCartN", -5.5, -12.0)
	CART_MODEL.build("PlzCartS", 5.5, 12.0)
	K._b("PlzRubbleA", Vector3(1.4, 0.5, 1.0), Vector3(-3.0, 0.25, 11.5), K.C_STONE_D)
	K._b("PlzRubbleB", Vector3(1.0, 0.4, 1.2), Vector3(3.5, 0.2, -11.0), K.C_STONE_D)
