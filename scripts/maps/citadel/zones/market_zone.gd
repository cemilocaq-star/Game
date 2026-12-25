extends RefCounted
## The two market quarters that fill the widened middle of each half (blue x -54..-35, mirrored for red).
## Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd). Built with no outward push: the keep,
## gate and the west houses were pushed OUT metres towards the wall, this zone fills the ground they left.
## Lanes, west to east: canal quay (north), warehouse yard, avenue stalls, south stalls, south alley.

const CART_MODEL := preload("res://scripts/maps/citadel/models/cart_model.gd")
const CRATE_MODEL := preload("res://scripts/maps/citadel/models/crate_model.gd")
const HOARDING_MODEL := preload("res://scripts/maps/citadel/models/hoarding_model.gd")
const HOUSE_MODEL := preload("res://scripts/maps/citadel/models/house_model.gd")
const K := preload("res://scripts/maps/citadel/citadel_kit.gd")
const LAMP_MODEL := preload("res://scripts/maps/citadel/models/lamp_model.gd")
const STALL_MODEL := preload("res://scripts/maps/citadel/models/stall_model.gd")
const TREE_MODEL := preload("res://scripts/maps/citadel/models/tree_model.gd")


static func build() -> void:
	K._plain()
	_north_bank()
	_warehouse_yard()
	_avenue()
	_south_market()
	_south_alley()
	_paving()


## Canal houses, a third sewer exit and quay cover.
static func _north_bank() -> void:
	HOUSE_MODEL.build("MkNHouse", -46.0, -35.5, 6.0, 8.0, -1.0, K.HOUSE_COLORS[1], K.C_SLATE, true)
	K._ramp("MkSewG", Vector3(-51.0, -2.0, -41.0), Vector3(-45.0, 0.0, -41.0), 2.0, 1.0, K.C_STONE_D)
	HOARDING_MODEL.build("MkQuayH", -44.0, -44.8, true, 3.2, K.C_WOOD_D)
	CRATE_MODEL.crate("MkQuayCr0", -50.5, -44.6)
	CRATE_MODEL.crate("MkQuayCr1", -49.4, -45.8, Vector3(0.9, 0.9, 0.9))
	CRATE_MODEL.barrel("MkQuayBr", -38.0, -45.0)
	CART_MODEL.build("MkQuayCart", -40.5, -43.6, true)
	LAMP_MODEL.build("MkQuayL0", -48.0, -43.0)
	LAMP_MODEL.build("MkQuayL1", -37.0, -35.5)
	CRATE_MODEL.crate("MkBankCr", -38.5, -31.0)
	CRATE_MODEL.barrel("MkBankBr", -37.6, -30.4)


## Brick warehouse with two doors and a staircase to its flat roof (a mid-lane perch, y 3.5).
static func _warehouse_yard() -> void:
	K._room("MkWare", -52.0, -44.0, -24.0, -17.0, 3.2, 0.5, K.C_BRICK, [Vector3(-48.0, 2.4, 2.4)], [Vector3(-48.0, 2.4, 2.4)], [], [Vector3(-18.6, 2.2, 2.4)])
	K._b("MkWareRoof", Vector3(8.8, 0.3, 7.8), Vector3(-48.0, 3.35, -20.5), K.C_SLATE)
	K._steps("MkWareSt", Vector3(-38.6, 0.0, -22.6), Vector3(-1.0, 0.0, 0.0), 9, 0.3889, 0.6, 2.0, K.C_STONE_D)
	K._b("MkWareParN", Vector3(8.8, 0.7, 0.3), Vector3(-48.0, 3.85, -24.0), K.C_STONE_D, false)
	K._b("MkWareParS", Vector3(8.8, 0.7, 0.3), Vector3(-48.0, 3.85, -17.0), K.C_STONE_D, false)
	K._b("MkWareParW", Vector3(0.3, 0.7, 7.8), Vector3(-52.0, 3.85, -20.5), K.C_STONE_D, false)
	CRATE_MODEL.crate("MkYardCr0", -40.0, -26.5)
	CRATE_MODEL.crate("MkYardCr1", -38.8, -26.2, Vector3(0.9, 0.9, 0.9))
	CRATE_MODEL.barrel("MkYardBr0", -42.0, -15.5)
	CART_MODEL.build("MkYardCart", -40.5, -19.5, false)
	TREE_MODEL.tree("MkYardTree", -36.0, -25.0)
	LAMP_MODEL.build("MkYardL", -42.5, -22.5)


## Stalls and tall boards that break the long sight line down the avenue.
static func _avenue() -> void:
	STALL_MODEL.stall("MkStallA", -51.0, 5.2, 0.0, K.C_TERRA)
	STALL_MODEL.stall("MkStallB", -41.0, -5.3, PI, K.C_TEAL)
	# Posts under the canopies (the audit found these canopies floating 1.4 m above their counters).
	STALL_MODEL.stall_extras("MkStallA", -51.0, 5.2, 0.0, K.C_TERRA)
	STALL_MODEL.stall_extras("MkStallB", -41.0, -5.3, PI, K.C_TEAL)
	HOARDING_MODEL.build("MkAveH0", -46.0, 3.4, true, 4.0, K.C_WOOD_D)
	HOARDING_MODEL.build("MkAveH1", -37.5, -2.8, true, 3.6, K.C_WOOD_D)
	CRATE_MODEL.crate("MkAveCr0", -44.0, -5.6)
	CRATE_MODEL.crate("MkAveCr1", -43.0, -5.8, Vector3(0.9, 0.9, 0.9))
	CRATE_MODEL.barrel("MkAveBr", -49.0, -5.0)
	LAMP_MODEL.build("MkAveL0", -45.0, 6.0)
	LAMP_MODEL.build("MkAveL1", -39.0, -6.0)


## Open stall yard south of the avenue: a stall pair, trees and a tall board.
static func _south_market() -> void:
	STALL_MODEL.stall("MkStallC", -50.0, 18.0, 0.0, K.C_OCHRE)
	STALL_MODEL.stall("MkStallD", -43.5, 20.5, PI, K.C_BRICK)
	STALL_MODEL.stall_extras("MkStallC", -50.0, 18.0, 0.0, K.C_OCHRE)
	STALL_MODEL.stall_extras("MkStallD", -43.5, 20.5, PI, K.C_BRICK)
	HOARDING_MODEL.build("MkSouthH", -38.5, 17.0, false, 4.0, K.C_WOOD_D)
	CRATE_MODEL.crate("MkSouthCr0", -47.0, 13.5)
	CRATE_MODEL.crate("MkSouthCr1", -46.0, 13.0, Vector3(0.9, 0.9, 0.9))
	CART_MODEL.build("MkSouthCart", -41.0, 14.5, true)
	TREE_MODEL.tree("MkSouthTree0", -53.0, 14.0)
	TREE_MODEL.tree("MkSouthTree1", -53.0, 21.5)
	LAMP_MODEL.build("MkSouthL", -46.5, 17.5)


## Two more houses of the south rows and cover inside the alley (z 34..38).
static func _south_alley() -> void:
	HOUSE_MODEL.build("MkSHouseA", -47.0, 24.5, 6.0, 8.0, 1.0, K.HOUSE_COLORS[2], K.C_TERRA, true)
	HOUSE_MODEL.build("MkSHouseB", -44.0, 39.5, 6.0, 7.0, -1.0, K.HOUSE_COLORS[0], K.C_SLATE, false)
	HOARDING_MODEL.build("MkAlleyH0", -48.0, 36.0, false, 2.2, K.C_WOOD_D)
	HOARDING_MODEL.build("MkAlleyH1", -39.5, 36.0, false, 2.2, K.C_WOOD_D)
	CRATE_MODEL.crate("MkAlleyCr", -42.0, 34.8)
	CRATE_MODEL.barrel("MkAlleyBr", -36.5, 37.2)
	CART_MODEL.build("MkAlleyCart", -52.0, 36.8, true)
	LAMP_MODEL.build("MkAlleyL0", -44.0, 36.0)
	TREE_MODEL.tree("MkAlleyTree", -35.5, 45.5)


## Paving that matches the neighbouring zones (decoration only).
static func _paving() -> void:
	if not K._full:
		return
	K._b("MkAvePave", Vector3(21.0, 0.06, 12.0), Vector3(-44.5, 0.03, 0.0), K.C_PAVE.darkened(0.08), false)
	K._b("MkAlleyPave", Vector3(18.0, 0.06, 3.4), Vector3(-44.0, 0.03, 36.0), K.C_STONE_D.lightened(0.1), false)
	K._b("MkYardPave", Vector3(21.0, 0.06, 14.0), Vector3(-44.5, 0.03, -20.5), K.C_PAVE.darkened(0.14), false)
	K._b("MkSouthPave", Vector3(21.0, 0.06, 10.0), Vector3(-44.5, 0.03, 18.0), K.C_PAVE.darkened(0.14), false)
