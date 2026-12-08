extends RefCounted
## Fills the six biggest empty yards of the Citadel that tools/qa/measure_map_emptiness.gd found (no object within
## 6 to 7 m, on a flat tan floor), on both sides: a supply yard at x 37.5 / z 5, a planter court at x 24 / z 12.5,
## a wall nook at x 17.5 / z 39.5 and a quiet corner at x 34.5 / z 25.5. The team bases are left alone.
## Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).
##
## Authored for the blue (-X) half and mirrored like every other side zone. Solid pieces are low cover
## (crates, barrels, a cart, a planter ring) that leave a clear 3 m circle in the middle and never close a
## lane; patches are thin, quiet skins (cobble apron, dirt, moss) so the floor stays calm for the eyes.
## Cost: no new materials (palette colours shared with the map); round pieces (trees, lamps, barrels) are drawn only
## within DRAW_DISTANCE and there are no bushes or rocks, because they cost draw calls on phones.

const K := preload("res://scripts/maps/citadel/citadel_kit.gd")
const CRATE_MODEL := preload("res://scripts/maps/citadel/models/crate_model.gd")
const CART_MODEL := preload("res://scripts/maps/citadel/models/cart_model.gd")
const TREE_MODEL := preload("res://scripts/maps/citadel/models/tree_model.gd")
const LAMP_MODEL := preload("res://scripts/maps/citadel/models/lamp_model.gd")

## Floor skins sit just above the map's own floor skin (top at y 0.04) so nothing z-fights.
const SKIN_Y := 0.05
const SKIN_H := 0.02
const C_DIRT := Color("#9A8F78")


## Beyond this distance the pieces are not drawn: a yard is only worth its draw calls when it is near (phones).
const DRAW_DISTANCE := 48.0


static func build_side() -> void:
	K._plain()
	var first := K._root.get_child_count()
	_supply_yard(-37.5, 5.0)
	_planter_court(-24.0, 12.5)
	_wall_nook(-17.5, 39.5)
	_quiet_corner(-34.5, 25.5)
	if K._full:
		for index in range(first, K._root.get_child_count()):
			_limit_draw_distance(K._root.get_child(index))


static func _limit_draw_distance(node: Node) -> void:
	if node is GeometryInstance3D and not (node as MeshInstance3D).mesh is BoxMesh:
		# Boxes (crates, carts, skins) are merged by the static batcher; the round pieces are not.
		(node as GeometryInstance3D).visibility_range_end = DRAW_DISTANCE
	for child in node.get_children():
		_limit_draw_distance(child)


static func _skin(nm: String, x: float, z: float, width: float, depth: float, color: Color) -> void:
	K._b(nm, Vector3(width, SKIN_H, depth), Vector3(x, SKIN_Y, z), color, false)


## A walled-off corner of a market: crates stacked against the west, a handcart and barrels to the south, a tree.
static func _supply_yard(cx: float, cz: float) -> void:
	# Solid cover (also built on the server). The middle 3 m stay open.
	CRATE_MODEL.crate("YardCrateA", cx - 3.6, cz - 2.2)
	CRATE_MODEL.crate("YardCrateB", cx - 3.6, cz - 3.4, Vector3(1.1, 1.1, 1.1))
	CRATE_MODEL.crate("YardCrateC", cx - 2.4, cz - 2.9, Vector3(0.9, 0.9, 0.9))
	CART_MODEL.build("YardCart", cx + 2.6, cz + 3.0, true)
	CRATE_MODEL.barrel("YardBarrelA", cx - 0.6, cz + 3.8)
	CRATE_MODEL.barrel("YardBarrelB", cx + 0.4, cz + 4.3)
	TREE_MODEL.tree("YardTree", cx + 4.2, cz - 3.0, 3.0)
	LAMP_MODEL.build("YardLamp", cx - 4.8, cz + 0.8)
	if not K._full:
		return
	_skin("YardApron", cx, cz, 8.0, 6.4, K.C_PAVE)
	_skin("YardDirtA", cx + 4.6, cz - 3.2, 3.2, 2.4, C_DIRT)
	_skin("YardDirtB", cx - 4.4, cz + 3.6, 2.6, 2.0, C_DIRT)
	_skin("YardMossA", cx + 3.6, cz - 2.2, 2.0, 1.6, K.C_MOSS)
	CRATE_MODEL.goods("YardGoods", cx - 1.2, cz - 4.6, 0.2)


## A round planter with a tree and a lamp, two crates and a handcart at the edges, moss and dirt around it.
static func _planter_court(cx: float, cz: float) -> void:
	K._cyl("CourtPlanter", 1.15, 0.7, Vector3(cx, 0.35, cz), K.C_STONE, true)
	CRATE_MODEL.crate("CourtCrateA", cx - 3.4, cz - 2.6, Vector3(1.2, 1.0, 1.0))
	CRATE_MODEL.crate("CourtCrateB", cx + 3.2, cz + 2.8)
	CART_MODEL.build("CourtCart", cx + 3.0, cz - 3.2, false)
	TREE_MODEL.tree("CourtTree", cx, cz, 3.4)
	LAMP_MODEL.build("CourtLamp", cx - 3.6, cz + 3.4)
	if not K._full:
		return
	_skin("CourtApron", cx, cz, 7.2, 7.2, K.C_PAVE)
	_skin("CourtMossA", cx, cz, 3.0, 3.0, K.C_MOSS)
	_skin("CourtDirtA", cx - 4.8, cz + 3.4, 2.8, 2.2, C_DIRT)
	_skin("CourtDirtB", cx + 4.9, cz - 0.8, 2.2, 2.8, C_DIRT)
	K._cyl("CourtSoil", 0.95, 0.06, Vector3(cx, 0.73, cz), K.C_WOOD_D, false)
	CRATE_MODEL.goods("CourtGoods", cx + 0.6, cz + 4.2, -0.3)


## Against the south wall: a stack of crates and barrels with a tree, a cart in front.
static func _wall_nook(cx: float, cz: float) -> void:
	CRATE_MODEL.crate("NookCrateA", cx + 3.4, cz + 0.6)
	CRATE_MODEL.crate("NookCrateB", cx + 3.4, cz + 1.8, Vector3(1.0, 1.0, 1.0))
	CRATE_MODEL.barrel("NookBarrelA", cx - 3.6, cz + 2.6)
	CRATE_MODEL.barrel("NookBarrelB", cx - 2.7, cz + 3.1)
	CART_MODEL.build("NookCart", cx, cz + 4.6, true)
	TREE_MODEL.tree("NookTree", cx - 4.2, cz - 1.4, 3.0)
	LAMP_MODEL.build("NookLamp", cx - 3.6, cz - 0.4)
	if not K._full:
		return
	_skin("NookApron", cx, cz + 1.0, 7.0, 5.6, K.C_PAVE)
	_skin("NookMoss", cx - 4.2, cz - 1.6, 2.4, 1.8, K.C_MOSS)
	_skin("NookDirt", cx + 4.4, cz - 2.0, 2.6, 2.0, C_DIRT)
	CRATE_MODEL.goods("NookGoods", cx + 1.0, cz + 2.4, 0.4)


## A quiet corner between the market and the lanes: crates on one side, a cart on the other, a tree.
static func _quiet_corner(cx: float, cz: float) -> void:
	CRATE_MODEL.crate("CornerCrateA", cx + 3.2, cz - 2.4)
	CRATE_MODEL.crate("CornerCrateB", cx + 3.2, cz - 3.6, Vector3(1.0, 0.9, 1.0))
	CART_MODEL.build("CornerCart", cx - 3.3, cz + 2.8, false)
	TREE_MODEL.tree("CornerTree", cx + 3.8, cz + 3.2, 3.0)
	LAMP_MODEL.build("CornerLamp", cx + 4.4, cz - 0.8)
	if not K._full:
		return
	_skin("CornerApron", cx, cz, 6.4, 6.4, K.C_PAVE)
	_skin("CornerDirt", cx + 3.4, cz + 3.0, 2.6, 2.2, C_DIRT)
	_skin("CornerMoss", cx - 3.2, cz - 3.0, 2.2, 1.8, K.C_MOSS)
	CRATE_MODEL.goods("CornerGoods", cx - 1.0, cz - 4.2, -0.2)
