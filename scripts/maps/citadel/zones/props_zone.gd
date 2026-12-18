extends RefCounted
## Street furniture of one side. Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const BANNER_MODEL := preload("res://scripts/maps/citadel/models/banner_model.gd")
const K := preload("res://scripts/maps/citadel/citadel_kit.gd")
const CRATE_MODEL := preload("res://scripts/maps/citadel/models/crate_model.gd")
const HOARDING_MODEL := preload("res://scripts/maps/citadel/models/hoarding_model.gd")
const LAMP_MODEL := preload("res://scripts/maps/citadel/models/lamp_model.gd")
const TREE_MODEL := preload("res://scripts/maps/citadel/models/tree_model.gd")

static func build() -> void:
	K._by_x()
	LAMP_MODEL.build("AveLamp0", -30.0, 5.2)
	LAMP_MODEL.build("AveLamp1", -22.0, 5.2)
	LAMP_MODEL.build("AveLamp2", -16.5, -5.2)
	LAMP_MODEL.build("AveLamp3", -30.0, -5.2)
	TREE_MODEL.tree("PTree0", -27.0, 31.0)
	TREE_MODEL.tree("PTree1", -24.0, 41.0)
	TREE_MODEL.tree("PTree2", -19.0, 33.0)
	TREE_MODEL.tree("PTree3", -29.0, 46.0)
	TREE_MODEL.tree("PTreeN0", -28.0, -24.0)
	TREE_MODEL.tree("PTreeN1", -22.0, -22.0)
	CRATE_MODEL.crate("PCrN0", -12.0, -31.0)
	CRATE_MODEL.barrel("PBrN0", -13.0, -31.5)
	HOARDING_MODEL.build("PHoardN", -14.0, -27.0, true, 3.0, K.C_WOOD_D)
	K._b("PRubA", Vector3(1.4, 0.6, 1.1), Vector3(-33.0, 0.3, -21.0), K.C_STONE_D)
	K._b("PRubB", Vector3(1.0, 0.45, 1.3), Vector3(-31.8, 0.22, -20.4), K.C_STONE_D)
	K._b("PRubC", Vector3(1.2, 0.5, 1.0), Vector3(-8.0, 0.25, 19.5), K.C_STONE_D)
	K._b("PFenceA", Vector3(5.0, 0.9, 0.12), Vector3(-26.0, 0.45, 20.0), K.C_WOOD_D)
	K._b("PFenceB", Vector3(5.0, 0.9, 0.12), Vector3(-26.0, 0.45, -18.0), K.C_WOOD_D)
	for i in range(3):
		# Flush with the wall skin (face at x = 59.94); it used to hang 0.5 m in front of the wall.
		BANNER_MODEL.build("PWallBan%d" % i, -59.9, 7.0, -30.0 + 20.0 * float(i), K._accent(), true)
