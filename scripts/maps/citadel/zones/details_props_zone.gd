extends RefCounted
## Small props: rocks, bushes, goods. Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const K := preload("res://scripts/maps/citadel/citadel_kit.gd")
const CRATE_MODEL := preload("res://scripts/maps/citadel/models/crate_model.gd")
const ROCK_MODEL := preload("res://scripts/maps/citadel/models/rock_model.gd")
const TREE_MODEL := preload("res://scripts/maps/citadel/models/tree_model.gd")

static func build_center() -> void:
	if not K._full:
		return
	K._side(1.0, "C")
	# Textured skins over the plain floor and inner wall faces (the base boxes only carry a flat colour).
	var floor_color := Color("#8E8573")
	var wall_color := Color("#8A8478")
	K._b("SkinFloorS", Vector3(K.SIZE.x - 0.1, 0.04, 85.0), Vector3(0.0, 0.02, 5.5), floor_color, false)
	K._b("SkinFloorN", Vector3(K.SIZE.x - 0.1, 0.04, 6.0), Vector3(0.0, 0.02, -45.0), floor_color, false)
	K._b("SkinBed", Vector3(K.SIZE.x - 0.1, 0.04, 5.0), Vector3(0.0, -1.98, -39.5), K.C_STONE_D, false)
	K._b("SkinWallN", Vector3(K.SIZE.x - 0.1, 10.0, 0.06), Vector3(0.0, 5.0, -47.97), wall_color, false)
	K._b("SkinWallS", Vector3(K.SIZE.x - 0.1, 10.0, 0.06), Vector3(0.0, 5.0, 47.97), wall_color, false)
	for sx: float in [-1.0, 1.0]:
		K._b("SkinWallEW%d" % int(sx), Vector3(0.06, 10.0, 5.0), Vector3(sx * (K.SIZE.x * 0.5 - 0.03), 5.0, -45.5), wall_color, false)
		K._b("SkinWallEE%d" % int(sx), Vector3(0.06, 10.0, 84.0), Vector3(sx * (K.SIZE.x * 0.5 - 0.03), 5.0, 6.0), wall_color, false)
	var k := 0
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			TREE_MODEL.bush("FountBush%d" % k, sx * 2.6, sz * 5.6, 0.9)
			CRATE_MODEL.goods("StallGoods%d" % k, sx * 8.0, sz * 12.6, 0.3 * sx * sz)
			k += 1
	# North and south walls: stone buttresses between the torches.
	for x: float in [-70.0, -52.0, -34.0, -14.0, 14.0, 34.0, 52.0, 70.0]:
		for z: float in [-47.4, 47.4]:
			K._b("NSPil%d_%d" % [int(x), int(z)], Vector3(1.6, 10.0, 1.2), Vector3(x, 5.0, z), K.C_STONE_D, false)
	# Moss patches on the north and south walls.
	for x: float in [-72.0, -50.0, -30.0, 4.0, 26.0, 50.0, 70.0]:
		K._b("MossN%d" % int(x), Vector3(1.8, 1.3, 0.06), Vector3(x, 0.7, -47.96), K.C_MOSS, false)
		K._b("MossS%d" % int(x), Vector3(1.8, 1.3, 0.06), Vector3(x + 3.0, 0.7, 47.96), K.C_MOSS, false)
	# Wooden benches beside the town hall.
	K._b("HallBench", Vector3(2.6, 0.5, 0.7), Vector3(-6.0, 0.25, -14.9), K.C_WOOD, false)
	K._b("HallBenchR", Vector3(2.6, 0.5, 0.7), Vector3(6.0, 0.25, -14.9), K.C_WOOD, false)

static func build_side() -> void:
	K._by_x()
	# Courtyard well: the stone ring is solid (also on the server); the rest is decoration.
	K._cyl("WellRing", 1.0, 0.9, Vector3(-47.0, 0.45, 13.0), K.C_STONE, true)
	if not K._full:
		return
	K._cyl("WellWater", 0.75, 0.05, Vector3(-47.0, 0.92, 13.0), K.C_WATER, false)
	for sx: float in [-0.85, 0.85]:
		K._b("WellPost%d" % int(sx * 10.0), Vector3(0.14, 2.2, 0.14), Vector3(-47.0 + sx, 2.0, 13.0), K.C_WOOD_D, false)
	K._prism("WellRoof", Vector3(2.4, 0.9, 1.8), Vector3(-47.0, 3.55, 13.0), K.C_TERRA)
	K._b("WellBeam", Vector3(1.8, 0.12, 0.12), Vector3(-47.0, 2.8, 13.0), K.C_IRON, false)
	K._b("WellBucket", Vector3(0.3, 0.3, 0.3), Vector3(-47.0, 2.2, 13.0), K.C_WOOD, false)
	# The bucket hangs from the beam on a rope (it floated 0.4 m below the beam).
	K._b("WellRope", Vector3(0.04, 0.42, 0.04), Vector3(-47.0, 2.55, 13.0), K.C_WOOD_D, false)
	# Bushes along the west wall, rocks on the canal bank.
	for z: float in [-30.0, -18.0, 18.0, 30.0]:
		TREE_MODEL.bush("WestBush%d" % int(z), -58.7, z, 0.8)
	for x: float in [-52.0, -44.0, -26.0]:
		ROCK_MODEL.build("BankRock%d" % int(x), Vector3(x, 0.0, -36.5), Vector3(1.3, 0.8, 1.0))
	for z: float in [-40.0, -6.0, 22.0, 40.0]:
		K._b("MossW%d" % int(z), Vector3(0.06, 1.4, 1.6), Vector3(-59.96, 0.75, z), K.C_MOSS, false)
	# Keep: a stone step in front of each door.
	for dz: float in [-4.0, 4.0]:
		K._b("KeepStep%d" % int(dz), Vector3(1.0, 0.2, 2.6), Vector3(-49.6, 0.1, dz), K.C_STONE_D, false)
	# Barrels and crates against the gatehouse inside the courtyard.
	CRATE_MODEL.goods("GateGoods", -40.0, -12.0, 0.2)
	CRATE_MODEL.goods("GateGoods2", -40.0, 12.0, -0.2)
	for k in range(3):
		K._cyl("GateBarrel%d" % k, 0.42, 0.9, Vector3(-40.0 - 0.9 * float(k), 0.45, -14.6), K.C_WOOD_D, false)
