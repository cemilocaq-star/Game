extends RefCounted
## North canal street buildings (per side). Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const BRIDGE_MODEL := preload("res://scripts/maps/citadel/models/bridge_model.gd")
const CART_MODEL := preload("res://scripts/maps/citadel/models/cart_model.gd")
const K := preload("res://scripts/maps/citadel/citadel_kit.gd")
const CRATE_MODEL := preload("res://scripts/maps/citadel/models/crate_model.gd")
const HOARDING_MODEL := preload("res://scripts/maps/citadel/models/hoarding_model.gd")
const HOUSE_MODEL := preload("res://scripts/maps/citadel/models/house_model.gd")
const LAMP_MODEL := preload("res://scripts/maps/citadel/models/lamp_model.gd")

static func build() -> void:
	K._plain()
	BRIDGE_MODEL.build("SpanW", -30.0)
	# Narrow ramps against the north canal lining lead from the sewer bed up to the bank.
	K._outer()
	K._ramp("SewA", Vector3(-46.0, -2.0, -41.0), Vector3(-40.0, 0.0, -41.0), 2.0, 1.0, K.C_STONE_D)
	K._plain()
	K._ramp("SewB", Vector3(-20.0, -2.0, -41.0), Vector3(-26.0, 0.0, -41.0), 2.0, 1.0, K.C_STONE_D)
	K._ramp("SewC", Vector3(-12.0, -2.0, -41.0), Vector3(-6.0, 0.0, -41.0), 2.0, 1.0, K.C_STONE_D)
	# Houses on the south bank face the canal; their balconies are reached by west ramps.
	K._outer()
	HOUSE_MODEL.build("NHouseA", -52.0, -35.5, 6.0, 8.0, -1.0, K.HOUSE_COLORS[0], K.C_TERRA, false)
	HOUSE_MODEL.build("NHouseB", -40.0, -35.5, 6.0, 8.0, -1.0, K.HOUSE_COLORS[2], K.C_SLATE, true)
	K._plain()
	# Storage shed in the town-hall yard.
	K._room("Shed", -24.0, -17.0, -33.0, -28.0, 2.8, 0.5, K.C_BRICK, [], [Vector3(-20.5, 1.8, 2.4)])
	K._b("ShedRoof", Vector3(7.5, 0.3, 5.5), Vector3(-20.5, 2.95, -30.5), K.C_SLATE)
	# North bank: quay cover.
	K._outer()
	HOARDING_MODEL.build("NBankH0", -36.0, -44.8, true, 3.2, K.C_WOOD_D)
	K._plain()
	CRATE_MODEL.crate("NBankCr0", -23.0, -44.6)
	CRATE_MODEL.crate("NBankCr1", -22.0, -45.8, Vector3(0.9, 0.9, 0.9))
	CRATE_MODEL.barrel("NBankBr0", -25.0, -45.0)
	CART_MODEL.build("NBankCart", -14.0, -44.5, true)
	LAMP_MODEL.build("QuayL0", -26.0, -33.5)
	LAMP_MODEL.build("QuayL1", -18.0, -35.5)
	LAMP_MODEL.build("QuayL2", -10.0, -35.5)
	LAMP_MODEL.build("NBankL0", -20.0, -43.0)
	K._outer()
	LAMP_MODEL.build("NBankL1", -36.0, -43.0)
