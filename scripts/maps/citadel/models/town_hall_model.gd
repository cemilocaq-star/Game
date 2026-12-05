extends RefCounted
## Town Hall with roof access. Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const BANNER_MODEL := preload("res://scripts/maps/citadel/models/banner_model.gd")
const CART_MODEL := preload("res://scripts/maps/citadel/models/cart_model.gd")
const K := preload("res://scripts/maps/citadel/citadel_kit.gd")
const CRATE_MODEL := preload("res://scripts/maps/citadel/models/crate_model.gd")
const HOARDING_MODEL := preload("res://scripts/maps/citadel/models/hoarding_model.gd")
const LAMP_MODEL := preload("res://scripts/maps/citadel/models/lamp_model.gd")

static func build() -> void:
	K._side(1.0, "C")
	var doors: Array = [Vector3(-3.5, 2.2, 2.5), Vector3(3.5, 2.2, 2.5)]
	K._room("Hall", -9.0, 9.0, -23.0, -16.0, 2.8, 0.6, K.C_STONE, doors, doors)
	K._b("HallRoof", Vector3(19.0, 0.4, 8.0), Vector3(0.0, 3.0, -19.5), K.C_SLATE)
	for i in range(3):
		K._b("HallPil%d" % i, Vector3(0.8, 2.8, 0.8), Vector3(-6.0 + 6.0 * float(i), 1.4, -19.5), K.C_STONE_D)
	K._b("HallParN", Vector3(19.0, 0.9, 0.4), Vector3(0.0, 3.65, -23.2), K.C_STONE_D)
	K._b("HallParS", Vector3(19.0, 0.9, 0.4), Vector3(0.0, 3.65, -15.8), K.C_STONE_D)
	K._steps("HallStE", Vector3(13.8, 0.0, -19.5), Vector3(-1.0, 0.0, 0.0), 8, 0.4, 0.6, 2.0, K.C_STONE_D)
	K._steps("HallStW", Vector3(-13.8, 0.0, -19.5), Vector3(1.0, 0.0, 0.0), 8, 0.4, 0.6, 2.0, K.C_STONE_D)
	K._b("ClockShaft", Vector3(4.0, 11.0, 4.0), Vector3(0.0, 8.7, -19.5), K.C_STONE)
	K._b("ClockBand", Vector3(4.8, 0.6, 4.8), Vector3(0.0, 14.5, -19.5), K.C_SLATE, false)
	K._b("ClockRoof", Vector3(3.4, 2.4, 3.4), Vector3(0.0, 16.0, -19.5), K.C_TERRA, false)
	K._b("ClockSpire", Vector3(0.3, 2.2, 0.3), Vector3(0.0, 18.2, -19.5), K.C_IRON, false)
	for f in range(2):
		var off := (float(f) - 0.5) * 4.2
		K._b("ClockFaceZ%d" % f, Vector3(2.2, 2.2, 0.12), Vector3(0.0, 11.5, -19.5 + off), K.C_CREAM, false)
		K._b("ClockFaceX%d" % f, Vector3(0.12, 2.2, 2.2), Vector3(off, 11.5, -19.5), K.C_CREAM, false)
	BANNER_MODEL.build("HallBanB", -7.0, 2.0, -15.65, Color("#3F6FD6"), false)
	BANNER_MODEL.build("HallBanR", 7.0, 2.0, -15.65, Color("#D2483A"), false)
	for sx: float in [-1.0, 1.0]:
		var n := 0 if sx < 0.0 else 1
		CRATE_MODEL.crate("NYardCr%d" % n, sx * 5.2, -31.0)
		CRATE_MODEL.crate("NYardCrB%d" % n, sx * 6.4, -26.2, Vector3(1.0, 0.8, 1.6))
		CRATE_MODEL.barrel("NYardBr%d" % n, sx * 5.4, -32.2)
		HOARDING_MODEL.build("NYardHoard%d" % n, sx * 4.6, -26.0, true, 3.0, K.C_WOOD_D)
		CART_MODEL.build("NYardCart%d" % n, sx * 8.0, -34.2)
		LAMP_MODEL.build("NYardLamp%d" % n, sx * 7.0, -28.5)
