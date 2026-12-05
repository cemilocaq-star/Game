extends RefCounted
## The inn. Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const BANNER_MODEL := preload("res://scripts/maps/citadel/models/banner_model.gd")
const CART_MODEL := preload("res://scripts/maps/citadel/models/cart_model.gd")
const K := preload("res://scripts/maps/citadel/citadel_kit.gd")
const CRATE_MODEL := preload("res://scripts/maps/citadel/models/crate_model.gd")
const HOARDING_MODEL := preload("res://scripts/maps/citadel/models/hoarding_model.gd")
const LAMP_MODEL := preload("res://scripts/maps/citadel/models/lamp_model.gd")
const TREE_MODEL := preload("res://scripts/maps/citadel/models/tree_model.gd")

static func build() -> void:
	K._side(1.0, "C")
	var dn: Array = [Vector3(-3.5, 1.8, 2.4), Vector3(3.5, 1.8, 2.4)]
	var ds: Array = [Vector3(0.0, 1.8, 2.4)]
	K._room("Inn", -6.5, 6.5, 37.0, 43.0, 2.8, 0.6, K.C_PLASTER, dn, ds)
	K._b("InnRoof", Vector3(13.6, 0.4, 6.6), Vector3(0.0, 3.0, 40.0), K.C_TERRA)
	K._b("InnParN", Vector3(13.6, 0.9, 0.4), Vector3(0.0, 3.65, 37.2), K.C_WOOD_D)
	K._b("InnParS", Vector3(13.6, 0.9, 0.4), Vector3(0.0, 3.65, 42.8), K.C_WOOD_D)
	K._b("InnBar", Vector3(5.0, 1.0, 0.8), Vector3(-1.5, 0.5, 41.0), K.C_WOOD_D)
	K._b("InnTable", Vector3(1.6, 0.8, 1.6), Vector3(3.5, 0.4, 39.0), K.C_WOOD)
	K._b("InnChimney", Vector3(1.0, 2.6, 1.0), Vector3(5.0, 4.5, 42.2), K.C_STONE_D)
	K._steps("InnStW", Vector3(-11.3, 0.0, 40.0), Vector3(1.0, 0.0, 0.0), 8, 0.4, 0.6, 2.0, K.C_STONE_D)
	K._steps("InnStE", Vector3(11.3, 0.0, 40.0), Vector3(-1.0, 0.0, 0.0), 8, 0.4, 0.6, 2.0, K.C_STONE_D)
	K._b("InnSign", Vector3(1.6, 0.9, 0.1), Vector3(0.0, 2.9, 36.6), K.C_OCHRE, false)
	BANNER_MODEL.build("InnBanB", -5.5, 2.0, 36.65, Color("#3F6FD6"), false)
	BANNER_MODEL.build("InnBanR", 5.5, 2.0, 36.65, Color("#D2483A"), false)
	K._cyl("WellBase", 1.1, 0.9, Vector3(0.0, 0.45, 32.5), K.C_STONE)
	K._cyl("WellWater", 0.8, 0.1, Vector3(0.0, 0.92, 32.5), K.C_WATER, false)
	for sx: float in [-1.0, 1.0]:
		var n := 0 if sx < 0.0 else 1
		CRATE_MODEL.crate("SYardCr%d" % n, sx * 5.2, 25.2)
		CRATE_MODEL.crate("SYardCrB%d" % n, sx * 6.4, 31.0, Vector3(1.0, 0.8, 1.6))
		CRATE_MODEL.barrel("SYardBr%d" % n, sx * 5.4, 34.0)
		HOARDING_MODEL.build("SYardHoard%d" % n, sx * 4.6, 31.0, true, 3.0, K.C_WOOD_D)
		CART_MODEL.build("SYardCart%d" % n, sx * 8.0, 24.0, false)
		LAMP_MODEL.build("SYardLamp%d" % n, sx * 7.0, 28.5)
		TREE_MODEL.tree("SYardTree%d" % n, sx * 7.5, 34.5)
