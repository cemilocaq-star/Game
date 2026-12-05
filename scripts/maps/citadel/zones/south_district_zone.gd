extends RefCounted
## South alley district with balconies (per side). Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const CART_MODEL := preload("res://scripts/maps/citadel/models/cart_model.gd")
const K := preload("res://scripts/maps/citadel/citadel_kit.gd")
const CRATE_MODEL := preload("res://scripts/maps/citadel/models/crate_model.gd")
const HOARDING_MODEL := preload("res://scripts/maps/citadel/models/hoarding_model.gd")
const HOUSE_MODEL := preload("res://scripts/maps/citadel/models/house_model.gd")
const LAMP_MODEL := preload("res://scripts/maps/citadel/models/lamp_model.gd")

static func build() -> void:
	K._outer()
	HOUSE_MODEL.build("SHouseA", -53.0, 24.5, 6.0, 8.0, 1.0, K.HOUSE_COLORS[1], K.C_TERRA, false)
	HOUSE_MODEL.build("SHouseB", -40.0, 24.5, 6.0, 8.0, 1.0, K.HOUSE_COLORS[3], K.C_SLATE, true)
	HOUSE_MODEL.build("SHouseC", -52.0, 39.5, 6.0, 7.0, -1.0, K.HOUSE_COLORS[4], K.C_TERRA, true)
	HOUSE_MODEL.build("SHouseD", -38.0, 39.5, 6.0, 7.0, -1.0, K.HOUSE_COLORS[5], K.C_SLATE, false)
	# Alley (z 34..38): sight-breakers, cover and lamps.
	HOARDING_MODEL.build("AlleyH0", -45.0, 36.0, false, 2.2, K.C_WOOD_D)
	K._plain()
	HOARDING_MODEL.build("AlleyH1", -33.0, 36.0, false, 2.2, K.C_WOOD_D)
	K._outer()
	CRATE_MODEL.crate("AlleyCr0", -56.0, 35.4)
	CRATE_MODEL.crate("AlleyCr1", -54.8, 35.0, Vector3(0.9, 0.9, 0.9))
	CRATE_MODEL.barrel("AlleyBr0", -50.5, 35.0)
	CRATE_MODEL.barrel("AlleyBr1", -41.0, 37.0)
	CART_MODEL.build("AlleyCart", -55.0, 36.8, true)
	LAMP_MODEL.build("AlleyL0", -39.0, 36.0)
	LAMP_MODEL.build("AlleyL1", -49.0, 36.0)
	K._plain()
	LAMP_MODEL.build("AlleyL2", -29.0, 36.0)
	# South yard west of the inn.
	CRATE_MODEL.crate("SYardW0", -28.0, 26.0)
	CRATE_MODEL.crate("SYardW1", -26.8, 26.6, Vector3(0.9, 0.9, 0.9))
	CRATE_MODEL.barrel("SYardWB", -29.0, 31.0)
	CART_MODEL.build("SYardWC", -30.0, 40.0, false)
	HOARDING_MODEL.build("SYardWH", -22.0, 29.0, true, 3.2, K.C_WOOD_D)
