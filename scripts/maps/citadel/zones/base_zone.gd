extends RefCounted
## A team's keep and gate (built once per side). Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const BANNER_MODEL := preload("res://scripts/maps/citadel/models/banner_model.gd")
const CART_MODEL := preload("res://scripts/maps/citadel/models/cart_model.gd")
const K := preload("res://scripts/maps/citadel/citadel_kit.gd")
const CRATE_MODEL := preload("res://scripts/maps/citadel/models/crate_model.gd")
const HOARDING_MODEL := preload("res://scripts/maps/citadel/models/hoarding_model.gd")
const LAMP_MODEL := preload("res://scripts/maps/citadel/models/lamp_model.gd")
const TREE_MODEL := preload("res://scripts/maps/citadel/models/tree_model.gd")

static func build() -> void:
	K._outer()
	var team := K._team_stone()
	var acc := K._accent()
	K._b("SpawnPad", Vector3(9.0, 0.05, 13.0), Vector3(-46.0, 0.025, 0.0), acc, false)
	# Compound walls (3.4 m, not jumpable) with a door each to the north and south lanes.
	K._wall("CmpN", true, -17.0, -60.0, -34.5, 0.8, 0.0, 3.4, K.C_STONE, [Vector3(-44.0, 3.0, 2.8)])
	K._wall("CmpS", true, 17.0, -60.0, -34.5, 0.8, 0.0, 3.4, K.C_STONE, [Vector3(-44.0, 3.0, 2.8)])
	# Gatehouse wall: 3 m thick, walkable top at y 5, main gate plus two posterns.
	var gate_doors: Array = [Vector3(-9.5, 2.4, 2.6), Vector3(0.0, 6.0, 3.4), Vector3(9.5, 2.4, 2.6)]
	K._wall("Gate", false, -36.0, -17.4, 17.4, 3.0, 0.0, 5.0, team, gate_doors)
	K._b("GateParE", Vector3(0.4, 1.0, 34.0), Vector3(-34.9, 5.5, 0.0), K.C_STONE_D)
	K._b("GateParW", Vector3(0.4, 0.5, 34.0), Vector3(-37.3, 5.25, 0.0), K.C_STONE_D, false)
	K._steps("GateStN", Vector3(-44.7, 0.0, -13.0), Vector3(1.0, 0.0, 0.0), 12, 0.4167, 0.6, 2.0, K.C_STONE_D)
	K._steps("GateStS", Vector3(-44.7, 0.0, 13.0), Vector3(1.0, 0.0, 0.0), 12, 0.4167, 0.6, 2.0, K.C_STONE_D)
	HOARDING_MODEL.build("GateScreen", -32.0, 0.0, false, 3.2, K.C_WOOD_D)
	BANNER_MODEL.build("GateBanN", -34.4, 3.8, -6.0, acc, true)
	BANNER_MODEL.build("GateBanS", -34.4, 3.8, 6.0, acc, true)
	# West wall-walk (y 5) joins the keep roof.
	K._b("WallWalk", Vector3(2.5, 5.0, 34.8), Vector3(-58.75, 2.5, 0.0), K.C_STONE_D)
	K._b("WalkRail", Vector3(0.3, 0.9, 34.8), Vector3(-57.65, 5.45, 0.0), K.C_STONE_D, false)
	# Keep: two rooms joined by a door, two doors to the courtyard, roof at y 5.
	var keep_doors: Array = [Vector3(-4.0, 1.9, 2.5), Vector3(4.0, 1.9, 2.5)]
	K._room("Keep", -56.5, -50.5, -9.0, 9.0, 4.6, 0.6, team, [], [], [], keep_doors)
	K._wall("KeepMid", true, 0.0, -56.2, -50.8, 0.4, 0.0, 4.6, K.C_STONE_D, [Vector3(-53.5, 1.8, 2.4)])
	K._b("KeepRoof", Vector3(7.5, 0.4, 19.0), Vector3(-53.75, 4.8, 0.0), team)
	K._b("KeepParE", Vector3(0.4, 1.0, 19.0), Vector3(-50.2, 5.5, 0.0), K.C_STONE_D)
	K._b("KeepParN", Vector3(7.5, 0.7, 0.3), Vector3(-53.75, 5.35, -9.4), K.C_STONE_D, false)
	K._b("KeepParS", Vector3(7.5, 0.7, 0.3), Vector3(-53.75, 5.35, 9.4), K.C_STONE_D, false)
	K._steps("KeepStN", Vector3(-54.0, 0.0, -16.3), Vector3(0.0, 0.0, 1.0), 12, 0.4167, 0.6, 2.4, K.C_STONE_D)
	K._steps("KeepStS", Vector3(-54.0, 0.0, 16.3), Vector3(0.0, 0.0, -1.0), 12, 0.4167, 0.6, 2.4, K.C_STONE_D)
	BANNER_MODEL.build("KeepBan", -50.35, 3.0, 0.0, acc, true)
	K._cyl("FlagPole", 0.1, 5.0, Vector3(-54.0, 7.5, 0.0), K.C_IRON, false)
	K._b("Flag", Vector3(0.05, 1.4, 2.2), Vector3(-54.0, 9.2, -1.2), acc, false)
	CRATE_MODEL.crate("KeepCr0", -55.0, -5.0)
	CRATE_MODEL.crate("KeepCr1", -52.0, 5.5)
	K._b("KeepTable", Vector3(1.8, 0.8, 1.0), Vector3(-53.5, 0.4, -6.5), K.C_WOOD)
	K._b("KeepCot", Vector3(2.0, 0.5, 0.9), Vector3(-54.5, 0.25, 7.5), K.C_WOOD_D)
	# Courtyard cover (spawn grid x -49..-43, z -6..6 stays clear).
	HOARDING_MODEL.build("CyHoardN", -40.5, -7.5, false, 3.4, K.C_WOOD_D)
	HOARDING_MODEL.build("CyHoardS", -40.5, 7.5, false, 3.4, K.C_WOOD_D)
	CRATE_MODEL.crate("CyCr0", -48.6, -9.6)
	CRATE_MODEL.crate("CyCr1", -47.3, -10.2, Vector3(0.9, 0.9, 0.9))
	CRATE_MODEL.barrel("CyBr0", -49.2, 10.0)
	CRATE_MODEL.barrel("CyBr1", -48.1, 10.6)
	CART_MODEL.build("CyCart", -42.0, 10.8, true)
	LAMP_MODEL.build("CyLamp0", -44.0, -8.0)
	LAMP_MODEL.build("CyLamp1", -44.0, 8.0)
	TREE_MODEL.tree("CyTree0", -39.0, -15.0)
	TREE_MODEL.tree("CyTree1", -39.0, 15.0)
