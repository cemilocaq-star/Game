extends RefCounted
## Middle blocks with underpasses (per side). Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const BANNER_MODEL := preload("res://scripts/maps/citadel/models/banner_model.gd")
const CART_MODEL := preload("res://scripts/maps/citadel/models/cart_model.gd")
const K := preload("res://scripts/maps/citadel/citadel_kit.gd")
const CRATE_MODEL := preload("res://scripts/maps/citadel/models/crate_model.gd")
const HOARDING_MODEL := preload("res://scripts/maps/citadel/models/hoarding_model.gd")
const LAMP_MODEL := preload("res://scripts/maps/citadel/models/lamp_model.gd")

static func build() -> void:
	K._plain()
	# Landing + ramp that feed the bell-tower stairs (they start at y 3.2).
	K._b("BellLand", Vector3(3.0, 3.2, 2.0), Vector3(-32.5, 1.6, 12.5), K.C_STONE)
	K._ramp("BellRp", Vector3(-32.5, 0.0, 19.4), Vector3(-32.5, 3.2, 13.5), 2.0, 0.5, K.C_STONE_D)
	# Underpass block: a 3.2 m tunnel runs north-south through it, the roof (y 4.2) is a sniper perch.
	K._b("UbWest", Vector3(3.9, 4.2, 9.0), Vector3(-18.05, 2.1, 21.5), K.C_BRICK)
	K._b("UbEast", Vector3(3.9, 4.2, 9.0), Vector3(-10.95, 2.1, 21.5), K.C_BRICK)
	K._b("UbLintel", Vector3(3.2, 1.4, 9.0), Vector3(-14.5, 3.5, 21.5), K.C_BRICK)
	K._steps("UbSt", Vector3(-26.0, 0.0, 21.5), Vector3(1.0, 0.0, 0.0), 10, 0.42, 0.6, 2.2, K.C_STONE_D)
	K._b("UbParS", Vector3(11.0, 0.9, 0.4), Vector3(-14.5, 4.65, 25.8), K.C_STONE_D)
	K._b("UbParE", Vector3(0.4, 0.9, 9.0), Vector3(-9.2, 4.65, 21.5), K.C_STONE_D)
	K._b("UbParN", Vector3(11.0, 0.6, 0.3), Vector3(-14.5, 4.5, 17.2), K.C_STONE_D, false)
	BANNER_MODEL.build("UbBan", -14.5, 2.6, 17.0, K._accent(), false)
	LAMP_MODEL.build("UbLamp0", -17.5, 16.5)
	LAMP_MODEL.build("UbLamp1", -11.5, 16.5)
	# Arcade north of the avenue: pillars, roof and a back wall with two doors.
	for i in range(4):
		var px := -31.0 + 4.0 * float(i)
		K._b("ArcP%dA" % i, Vector3(0.8, 2.8, 0.8), Vector3(px, 1.4, -12.0), K.C_STONE_D)
		K._b("ArcP%dB" % i, Vector3(0.8, 2.8, 0.8), Vector3(px, 1.4, -8.0), K.C_STONE_D)
	K._b("ArcRoof", Vector3(13.6, 0.3, 5.4), Vector3(-25.0, 2.95, -10.0), K.C_SLATE)
	K._wall("ArcBack", true, -13.2, -31.8, -18.2, 0.4, 0.0, 2.8, K.C_STONE, [Vector3(-28.0, 1.8, 2.2), Vector3(-22.0, 1.8, 2.2)])
	CRATE_MODEL.crate("ArcCr0", -29.0, -10.0)
	CRATE_MODEL.barrel("ArcBr0", -20.0, -11.0)
	# Avenue sight-breakers and cover.
	HOARDING_MODEL.build("AveH0", -27.0, 2.5, false, 4.0, K.C_WOOD_D)
	HOARDING_MODEL.build("AveH1", -21.0, -3.0, false, 4.0, K.C_WOOD_D)
	CRATE_MODEL.crate("AveCr0", -29.5, -4.4)
	CRATE_MODEL.crate("AveCr1", -28.3, -4.4, Vector3(0.9, 0.9, 0.9))
	CART_MODEL.build("AveCart", -23.5, 4.5, true)
	CRATE_MODEL.barrel("AveBr0", -19.0, 4.8)
	CRATE_MODEL.barrel("AveBr1", -18.0, 4.4)
